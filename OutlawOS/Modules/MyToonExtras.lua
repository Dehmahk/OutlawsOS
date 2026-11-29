----------------------------------------------------------------------
-- My Toon extras (OutlawOS): the right-hand column of the My Toon page. One scrolling list of short
-- sections: spec, gear and readiness, guild standing, the week's Bounty Board and Location of the
-- Week, your alts, and the guild's spec picture. MySpecs builds the page and hands this file its context.
-- Everything here only reads; the one thing that writes is the spec banner's "Use it" (MySpecs' own save).
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local MySpecs = GuildOS.MySpecs
if not MySpecs then return end

local UI = GuildOS.UI
local L = GuildOS.L
local C = GuildOS.Colors
local DAY = 86400

local GREEN, RED, AMBER, GREY = "|cff66dd66", "|cffff6655", "|cffffbb44", "|cff999999"

local function Me() return UnitName("player") end
local function Now() return GetServerTime and GetServerTime() or time() end
local function eko() return GuildOS.EKO end
local function dbEko() local e = eko(); return e and e.DB and e:DB() or nil end
local function short(n) return type(n) == "string" and (n:match("^([^-]+)") or n) or nil end

local function ago(seconds)
  if seconds < 3600 then return math.max(1, math.floor(seconds / 60)) .. "m" end
  if seconds < 2 * DAY then return math.floor(seconds / 3600) .. "h" end
  return math.floor(seconds / DAY) .. "d"
end

local WHITE = "Interface\\Buttons\\WHITE8x8"
local DOT_TEXT = { [GREEN] = "OK", [AMBER] = "!!", [RED] = "NO" }
local function dot(color) return color .. (DOT_TEXT[color] or "..") .. "|r  " end   -- a short coloured status word

----------------------------------------------------------------------
-- Data readers. Each one is wrapped in pcall by its caller, and returns nil when this client cannot say.
----------------------------------------------------------------------
-- Points spent in each talent tree, e.g. { 31, 20, 0 } with the tree names.
local function talentSplit()
  if not (GetNumTalentTabs and GetTalentTabInfo) then return nil end
  local n = GetNumTalentTabs()
  if not n or n < 1 then return nil end
  local pts, names = {}, {}
  for i = 1, n do
    local ok, a, b, c, d, e = pcall(GetTalentTabInfo, i)
    if ok then
      local name, spent
      if type(a) == "number" then name, spent = b, e else name, spent = a, c end   -- retail: id, name, desc, icon, points
      pts[#pts + 1] = tonumber(spent) or 0
      names[#names + 1] = name or "?"
    end
  end
  if #pts == 0 then return nil end
  return pts, names
end

-- Equipped gear: average item level, slots that should carry an enchant and do not, empty gem sockets.
local function gearReport()
  local enchantSlots = (GuildOS.Client and GuildOS.Client.enchantSlots) or {}
  local wants = {}
  for _, s in ipairs(enchantSlots) do if s ~= 17 then wants[s] = true end end   -- an off hand is judged elsewhere
  local missing, empty, equipped = {}, 0, 0
  local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
  for slot = 1, 19 do
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    if link then
      equipped = equipped + 1
      if wants[slot] then
        local id = tonumber(link:match("item:%d+:(%d*)"))
        if not id or id == 0 then missing[#missing + 1] = (GuildOS.SlotNames and GuildOS.SlotNames[slot]) or ("slot " .. slot) end
      end
      if getStats then
        local ok, stats = pcall(getStats, link)
        if ok and type(stats) == "table" then
          for k, v in pairs(stats) do
            if type(k) == "string" and k:find("^EMPTY_SOCKET") then empty = empty + (tonumber(v) or 1) end
          end
        end
      end
    end
  end
  local avg
  if GetAverageItemLevel then
    local _, eq = GetAverageItemLevel()
    avg = tonumber(eq)
  end
  return { avg = avg, missing = missing, empty = empty, equipped = equipped }
end

-- Active flask or elixir and food buff names on you, and the flasks and potions in your bags.
local function consumables()
  local names = {}
  for i = 1, 40 do
    local name
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
      local d = C_UnitAuras.GetBuffDataByIndex("player", i)
      name = d and d.name
    elseif UnitBuff then
      name = UnitBuff("player", i)
    end
    if not name then break end
    names[#names + 1] = name
  end
  local flask, fed
  for _, n in ipairs(names) do
    if type(n) == "string" then
      if not flask and (n:find("Flask") or n:find("Elixir")) then flask = n end
      if not fed and n:find("Well Fed") then fed = n end
    end
  end
  local flasks, potions = 0, 0
  local getN = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getInfo = C_Container and C_Container.GetContainerItemInfo
  if getN then
    for bag = 0, 4 do
      for slot = 1, (getN(bag) or 0) do
        local name, count
        if getInfo then
          local d = getInfo(bag, slot)
          if d then name = d.itemName or (d.hyperlink and d.hyperlink:match("%[(.-)%]")); count = d.stackCount end
        elseif GetContainerItemLink then
          local link = GetContainerItemLink(bag, slot)
          if link then
            name = link:match("%[(.-)%]")
            local _, c = GetContainerItemInfo(bag, slot)
            count = c
          end
        end
        if type(name) == "string" then
          count = tonumber(count) or 1
          if name:find("Flask") or name:find("Elixir") then flasks = flasks + count
          elseif name:find("Potion") then potions = potions + count end
        end
      end
    end
  end
  return { flask = flask, fed = fed, flasks = flasks, potions = potions }
end

-- Raid lockouts the game knows about: { { name, progress, total, resetIn } }.
local function lockouts()
  local out = {}
  if not GetNumSavedInstances then return out end
  for i = 1, (GetNumSavedInstances() or 0) do
    local name, _, reset, _, locked, _, _, isRaid, _, diff, total, progress = GetSavedInstanceInfo(i)
    if name and locked and isRaid then
      out[#out + 1] = { name = name, diff = diff, progress = progress or 0, total = total or 0, resetIn = reset or 0 }
    end
  end
  return out
end

----------------------------------------------------------------------
-- Rank, checklist
----------------------------------------------------------------------
local RANKS = { "Guild Master", "GM Alt", "Co-Guild Master", "Officer", "Raid Marshal", "Herald",
  "Veteran Outlaw", "Outlaw", "Alter Ego", "Recruit" }
local NEXT_RANK = {
  ["Recruit"] = { "Outlaw", "7 days in the guild, then activity: events, groups and dungeons." },
  ["Outlaw"] = { "Veteran Outlaw", "Officers decide, from your activity and time in the guild." },
  ["Veteran Outlaw"] = { "Herald or Raid Marshal", "These come with a leadership role: Recruiter, Event Organizer or Raid Leader." },
  ["Alter Ego"] = { nil, "An alt: your main's rank is the one that counts." },
}

local function rankInfo()
  if not (IsInGuild and IsInGuild()) then return nil end
  local _, rankName, rankIndex = GetGuildInfo("player")
  if not rankName then return nil end
  return rankName, rankIndex or 0
end

-- The Recruit promotion checklist: { { text, state } } with state true, false or nil (unknown).
local function checklist()
  local me = Me()
  local out = {}
  out[#out + 1] = { "Has OutlawOS", true }
  local joined
  if GuildOS.Founding and GuildOS.Compat and GuildOS.GetPlayerKey then
    joined = GuildOS.Founding:JoinedAtOf(GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName()))
  end
  if not joined and eko() and eko().JoinedAt then joined = eko():JoinedAt(me) end
  local days = joined and math.floor((Now() - joined) / DAY) or nil
  out[#out + 1] = { "7 days in the guild" .. (days and (" (" .. days .. " so far)") or ""), days and days >= 7 or nil }
  out[#out + 1] = { "Not offline more than 2 days", true }
  out[#out + 1] = { "Joined the Discord (the bot confirms it)", nil }
  local gained
  local tt = GuildOS.TrialTracker
  if tt and tt.GetProgress and GuildOS.GetPlayerKey and GuildOS.Compat then
    local ok, p = pcall(tt.GetProgress, tt, GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName()))
    if ok and p and p.startLevel and p.currentLevel then gained = p.currentLevel - p.startLevel end
  end
  if gained == nil and eko() and eko().FirstLevel then
    local lv = UnitLevel("player")
    local ok, first = pcall(eko().FirstLevel, eko(), me, lv)
    if ok and first then gained = lv - first end
  end
  out[#out + 1] = { "Gained at least 3 levels" .. (gained and (" (+" .. gained .. ")") or ""), gained and gained >= 3 or nil }
  return out
end

----------------------------------------------------------------------
-- The builder
----------------------------------------------------------------------
function MySpecs.BuildExtras(panel, ctx)
  local W = 560               -- width of a section card (set again on every layout)
  local function IW() return W - 20 end
  local SPECS = ctx.SPECS
  local st = ctx.st
  local RecordOf, labelOf = ctx.RecordOf, ctx.labelOf

  local function art(b) return UI:SetButtonVariant(b, "primary") end

  -- The scroll list ------------------------------------------------
  local scroll, content = UI:CreateScrollFrame(panel, "OutlawOSMyToonScroll")
  scroll:SetPoint("TOPLEFT", 760, -252)
  scroll:SetPoint("BOTTOMRIGHT", -26, 8)
  UI:BindScrollChildWidth(scroll, content)

  local sections, order = {}, {}
  local relayout

  local function section(key, title)
    local s = { key = key }
    s.frame = CreateFrame("Frame", nil, content, "BackdropTemplate")
    s.frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    s.frame:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.55)
    s.frame:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.6)
    s.head = UI:CreateText(s.frame, title, 12, C.gold.r, C.gold.g, C.gold.b)
    s.head:SetPoint("TOPLEFT", 10, -8)
    s.body = UI:CreateText(s.frame, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    s.body:SetPoint("TOPLEFT", 10, -26)
    s.body:SetJustifyH("LEFT")
    s.body:SetWordWrap(true)
    s.extra = CreateFrame("Frame", nil, s.frame)
    s.extraH = 0
    s.hidden = false
    sections[key] = s
    order[#order + 1] = s
    return s
  end

  -- A group header spans the whole width and shows only when a card under it does.
  local function group(title)
    local g = { isHeader = true }
    g.frame = CreateFrame("Frame", nil, content)
    g.frame:SetHeight(24)
    g.text = UI:CreateText(g.frame, title, 14, C.text.r, C.text.g, C.text.b)
    g.text:SetPoint("TOPLEFT", 2, 0)
    g.rule = g.frame:CreateTexture(nil, "ARTWORK")
    g.rule:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.5)
    g.rule:SetPoint("BOTTOMLEFT", 0, 0)
    g.rule:SetPoint("BOTTOMRIGHT", 0, 0)
    g.rule:SetHeight(1)
    order[#order + 1] = g
    return g
  end

  local function setBody(s, text)
    s.body:SetText(text or "")
  end

  local sizeWidgets   -- set below, once the widgets exist

  relayout = function()
    local avail = scroll:GetWidth() or 0
    if avail < 300 then avail = 560 end
    local two = avail >= 1090
    local gap = 16
    W = two and math.floor((avail - gap) / 2) or math.min(avail, 640)
    if sizeWidgets then sizeWidgets() end
    local colY = { 0, 0 }
    local cols = two and 2 or 1
    for i, e in ipairs(order) do
      if e.isHeader then
        -- visible when a card before the next header is
        local any = false
        for j = i + 1, #order do
          if order[j].isHeader then break end
          if not order[j].hidden then any = true break end
        end
        e.hidden = not any
        if any then
          local y = math.max(colY[1], colY[2], 0)
          if y > 0 then y = y + 6 end
          e.frame:Show()
          e.frame:ClearAllPoints()
          e.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
          e.frame:SetWidth(avail)
          colY[1], colY[2] = y + 30, y + 30
        else
          e.frame:Hide()
        end
      elseif e.hidden then
        e.frame:Hide()
      else
        local c = 1
        if cols == 2 and colY[2] < colY[1] then c = 2 end
        e.frame:Show()
        e.frame:SetWidth(W)
        e.body:SetWidth(IW())
        local hasBody = e.body:GetText() and e.body:GetText() ~= ""
        local bodyH = hasBody and e.body:GetStringHeight() or 0
        local top = 26 + bodyH + (hasBody and 4 or 0)
        e.extra:ClearAllPoints()
        e.extra:SetPoint("TOPLEFT", e.frame, "TOPLEFT", 10, -top)
        e.extra:SetSize(IW(), math.max(1, e.extraH))
        local h = top + e.extraH + 10
        e.frame:SetHeight(h)
        e.frame:ClearAllPoints()
        e.frame:SetPoint("TOPLEFT", content, "TOPLEFT", (c - 1) * (W + gap), -colY[c])
        colY[c] = colY[c] + h + 10
      end
    end
    content:SetHeight(math.max(1, colY[1], colY[2]))
    content:SetWidth(avail)
  end

  -- Sections, in reading order. Each has a refresh function below.
  group("Readiness")
  local sSpec    = section("spec", "Your spec")
  local sGear    = section("gear", "Gear check")
  local sCons    = section("cons", "Consumables")
  local sLock    = section("lock", "Raid lockouts")
  group("Standing")
  local sRank    = section("rank", "Your rank")
  local sCheck   = section("check", "Promotion checklist")
  local sRenown  = section("renown", "Guild renown")
  group("This week")
  local sBoard   = section("board", "Bounty Board")
  local sRaffle  = section("raffle", "Raffle")
  local sLotw    = section("lotw", "Location of the Week")
  group("Guild")
  local sAlts    = section("alts", "Your alts")
  local sPicture = section("picture", "Roles in the guild")

  -- Spec banner: a button to take the spec you are playing as the main ----------
  local banner = CreateFrame("Frame", nil, panel, "BackdropTemplate")
  banner:SetPoint("TOPLEFT", 760, -216)
  banner:SetSize(452, 28)
  banner:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  banner:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.95)
  banner:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
  banner.text = UI:CreateText(banner, "", 11, C.text.r, C.text.g, C.text.b)
  banner.text:SetPoint("LEFT", 10, 0)
  banner.btn = art(UI:CreateButton(banner, "Use it", 90, 22))
  banner.btn:SetPoint("RIGHT", -4, 0)
  banner:Hide()

  -- Compact switch ------------------------------------------------
  local compactBtn = art(UI:CreateButton(panel, "Compact", 98, 24))
  compactBtn:SetPoint("TOPLEFT", 1222, -218)
  local rowLabel = UI:CreateText(panel, "Details", 12, C.gold.r, C.gold.g, C.gold.b)
  rowLabel:SetPoint("TOPLEFT", 762, -224)

  local function isCompact() local d = dbEko(); return d and d.myToonCompact and true or false end

  -- Spec section ------------------------------------------------
  local histBox = sSpec.extra
  local histLines = {}
  local function refreshSpec()
    local lines = {}
    local pts, names = talentSplit()
    if pts then
      local split = {}
      for i, p in ipairs(pts) do split[i] = tostring(p) end
      lines[#lines + 1] = "Talents spent: |cffffffff" .. table.concat(split, "/") .. "|r"
    end
    local r = RecordOf(Me())
    if r and r.u then
      local age = Now() - r.u
      local days = math.floor(age / DAY)
      if age > 30 * DAY then
        lines[#lines + 1] = dot(AMBER) .. "Last confirmed " .. days .. " days ago. Press Confirm still right if it is still your spec."
      else
        lines[#lines + 1] = dot(GREEN) .. "Last confirmed " .. (days == 0 and "today" or (days .. " days ago")) .. "."
      end
    end
    if r and r.h and #r.h > 0 then
      lines[#lines + 1] = "History, newest first:"
      for i = 1, math.min(6, #r.h) do
        local h = r.h[i]
        if type(h) == "table" and SPECS[h.ms] then
          local what
          if h.from_ms and SPECS[h.from_ms] then what = labelOf(SPECS[h.from_ms]) .. " -> " .. labelOf(SPECS[h.ms])
          else what = "first set: " .. labelOf(SPECS[h.ms]) end
          lines[#lines + 1] = ("  %s  %s%s"):format(date("%m-%d", h.t or 0), what, h.raid and "  (in raid)" or "")
        end
      end
    end
    setBody(sSpec, #lines > 0 and table.concat(lines, "\n") or "Pick your main spec on the left and press Save.")

    -- the banner
    local now = MySpecs.Detect and MySpecs.Detect() or nil
    if now and SPECS[now] and now ~= st.ms and now ~= st.os then
      banner.text:SetText(("You are playing |cffffffff%s|r. Make it your main?"):format(labelOf(SPECS[now])))
      banner.btn:SetScript("OnClick", function()
        st.ms = now
        if st.os == now then st.os = nil end
        if MySpecs.Paint then MySpecs.Paint() end
      end)
      banner:Show()
      rowLabel:Hide()
    else
      banner:Hide()
      rowLabel:Show()
    end
  end

  -- Gear ------------------------------------------------
  local function refreshGear()
    local g = gearReport()
    if g.equipped == 0 then setBody(sGear, "No gear read yet.") return end
    local lines = {}
    if g.avg then lines[#lines + 1] = ("Item level (equipped): |cffffffff%d|r"):format(g.avg) end
    local state = GREEN
    local bad = #g.missing + g.empty
    if bad > 0 then state = (bad <= 2) and AMBER or RED end
    if #g.missing > 0 then
      lines[#lines + 1] = dot(state) .. "Not enchanted: " .. table.concat(g.missing, ", ")
    else
      lines[#lines + 1] = dot(GREEN) .. "Every enchantable slot has an enchant."
    end
    if g.empty > 0 then
      lines[#lines + 1] = dot(state) .. g.empty .. " empty gem socket" .. (g.empty == 1 and "" or "s") .. "."
    else
      lines[#lines + 1] = dot(GREEN) .. "No empty gem sockets."
    end
    setBody(sGear, table.concat(lines, "\n"))
  end

  -- Consumables ------------------------------------------------
  local function refreshCons()
    local c = consumables()
    local lines = {}
    lines[#lines + 1] = (c.flask and (dot(GREEN) .. "Flask or elixir: " .. c.flask) or (dot(RED) .. "No flask or elixir on you."))
    lines[#lines + 1] = (c.fed and (dot(GREEN) .. "Food: Well Fed") or (dot(RED) .. "Not Well Fed."))
    lines[#lines + 1] = ("In your bags: |cffffffff%d|r flask/elixir, |cffffffff%d|r potion%s."):format(c.flasks, c.potions, c.potions == 1 and "" or "s")
    setBody(sCons, table.concat(lines, "\n"))
  end

  -- Lockouts ------------------------------------------------
  local function refreshLock()
    local lines = {}
    local list = lockouts()
    if #list > 0 then
      for _, l in ipairs(list) do
        lines[#lines + 1] = ("%s  %d/%d bosses  resets in %s"):format(l.name, l.progress, l.total, ago(l.resetIn))
      end
    end
    local at = GuildOS.AttunementTracker
    if at and at.GetAttunementSummary and GuildOS.GetPlayerKey and GuildOS.Compat then
      local ok, sum = pcall(at.GetAttunementSummary, at, GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName()))
      if ok and sum then lines[#lines + 1] = "Attunements: " .. tostring(sum) end
    end
    sLock.hidden = #lines == 0
    setBody(sLock, table.concat(lines, "\n"))
  end

  -- Rank ------------------------------------------------
  local function refreshRank()
    local rankName, rankIndex = rankInfo()
    if not rankName then sRank.hidden = true; sCheck.hidden = true return end
    sRank.hidden = false
    local nxt = NEXT_RANK[rankName]
    local lines = { "Rank: |cffffffff" .. rankName .. "|r" }
    if nxt then
      if nxt[1] then lines[#lines + 1] = "Next: |cffffffff" .. nxt[1] .. "|r" end
      lines[#lines + 1] = nxt[2]
    elseif rankIndex == 0 then
      lines[#lines + 1] = "The top of the Ledger."
    else
      lines[#lines + 1] = "Leadership ranks come with your role."
    end
    setBody(sRank, table.concat(lines, "\n"))
    -- the checklist, for Recruits
    sCheck.hidden = rankName ~= "Recruit"
    if not sCheck.hidden then
      local out = {}
      for _, it in ipairs(checklist()) do
        local mark = it[2] == true and (GREEN .. "[x]|r ") or (it[2] == false and (RED .. "[ ]|r ") or (GREY .. "[?]|r "))
        out[#out + 1] = mark .. it[1]
      end
      setBody(sCheck, table.concat(out, "\n"))
    end
  end

  -- Renown ------------------------------------------------
  local renownBar = CreateFrame("Frame", nil, sRenown.extra, "BackdropTemplate")
  renownBar:SetPoint("TOPLEFT", 0, 0)
  renownBar:SetSize(IW(), 14)
  renownBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  renownBar:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
  renownBar:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
  renownBar.fill = renownBar:CreateTexture(nil, "ARTWORK")
  renownBar.fill:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.85)
  renownBar.fill:SetPoint("TOPLEFT", 1, -1)
  renownBar.fill:SetPoint("BOTTOMLEFT", 1, 1)
  renownBar.text = UI:CreateText(renownBar, "", 10, 1, 1, 1)
  renownBar.text:SetPoint("CENTER")

  local function refreshRenown()
    local A = GuildOS.Achievements
    local level, pts = nil, 0
    if A and A.Renown then
      local ok, l, p = pcall(A.Renown, A)
      if ok then level, pts = l, p end
    end
    if not level then
      setBody(sRenown, "Renown shows once the guild's companion data is in.")
      sRenown.extraH = 0
      renownBar:Hide()
      return
    end
    local nextList = {}
    if A.Next then
      local ok, n = pcall(A.Next, A)
      if ok and type(n) == "table" then nextList = n end
    end
    local n1 = nextList[1]
    local lines = { ("Guild renown level |cffffffff%d|r (%s points)."):format(level, tostring(pts or 0)) }
    if n1 then
      lines[#lines + 1] = ("Closest to done: %s, %d of %d."):format(n1.title, n1.current, n1.target)
      renownBar:Show()
      sRenown.extraH = 16
      local frac = math.max(0, math.min(1, n1.current / n1.target))
      renownBar.fill:SetWidth(math.max(1, (IW() - 2) * frac))
      renownBar.text:SetText(("%d / %d"):format(n1.current, n1.target))
    else
      renownBar:Hide()
      sRenown.extraH = 0
    end
    setBody(sRenown, table.concat(lines, "\n"))
  end

  -- Bounty Board: six dungeon tiles ------------------------------------------------
  local TIER_RGB = { Low = { 0.4, 0.9, 0.4 }, Mid = { 1, 0.75, 0.25 }, High = { 1, 0.4, 0.35 } }
  local tiles = {}
  for i = 1, 6 do
    local t = CreateFrame("Frame", nil, sBoard.extra)
    t:SetSize(80, 74)
    t.tag = UI:CreateText(t, "", 9, 1, 1, 1)
    t.tag:SetPoint("TOP", 0, 0)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(30, 30)
    t.icon:SetPoint("TOP", 0, -13)
    t.icon:SetTexture("Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
    t.check = t:CreateTexture(nil, "OVERLAY")
    t.check:SetSize(20, 20)
    t.check:SetPoint("BOTTOMRIGHT", t.icon, "BOTTOMRIGHT", 6, -6)
    t.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    t.label = UI:CreateText(t, "", 9, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    t.label:SetPoint("TOP", t.icon, "BOTTOM", 0, -2)
    t.label:SetWidth(80)
    t.label:SetMaxLines(2)
    t.label:SetJustifyH("CENTER")
    t.label:SetWordWrap(true)
    t:EnableMouse(true)
    t:SetScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.tip, 1, 1, 1)
      GameTooltip:AddLine(self.done and "You cleared this one." or "Not cleared by you yet.", 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    t:Hide()
    tiles[i] = t
  end

  local function nameKey(n) return tostring(n or ""):lower():gsub("^the ", "") end

  local function myWeek()
    local E = eko()
    local out = { entries = 0, points = 0, cleared = {}, board = {}, total = 0, entrants = 0 }
    if not E then return out end
    local me = Me()
    local b = E.Bounties and E:Bounties()
    if b and b.text and E.ParseBounties then out.board = E:ParseBounties(b.text) end
    if E.WeekTickets then
      local ok, tk = pcall(E.WeekTickets, E)
      if ok and tk then
        local mine = tk[me]
        if mine then out.entries, out.points = mine.n, mine.pts end
        for _, t in pairs(tk) do out.total = out.total + (t.n or 0); out.entrants = out.entrants + 1 end
      end
    end
    if E.VerifiedClears then
      local ok, vc = pcall(E.VerifiedClears, E)
      if ok and vc then
        for _, c in ipairs(vc) do
          for _, who in ipairs(c.who or {}) do
            if tostring(who):lower() == me:lower() then out.cleared[nameKey(c.d)] = true break end
          end
        end
      end
    end
    return out
  end

  local function refreshBoard()
    local w = myWeek()
    if #w.board == 0 then
      setBody(sBoard, "No Bounty Board posted for this week yet.")
      for _, t in ipairs(tiles) do t:Hide() end
      sBoard.extraH = 0
      sRaffle.hidden = true
      return
    end
    sRaffle.hidden = false
    local open = {}
    for i = 1, 6 do
      local b, t = w.board[i], tiles[i]
      if b then
        local done = w.cleared[nameKey(b.name)] or false
        for key in pairs(w.cleared) do if not done and (nameKey(b.name):find(key, 1, true) or key:find(nameKey(b.name), 1, true)) then done = true end end
        local rgb = TIER_RGB[b.tier or ""] or { 1, 1, 1 }
        t.icon:SetVertexColor(rgb[1], rgb[2], rgb[3])
        t.icon:SetDesaturated(not done)
        t.icon:SetAlpha(done and 1 or 0.5)
        t.check:SetShown(done)
        t.label:SetText(b.name)
        t.tag:SetText(b.tier and b.tier:upper() or "")
        t.tag:SetTextColor(rgb[1], rgb[2], rgb[3])
        t.tip, t.done = b.name, done
        t:Show()
        if not done then open[#open + 1] = b.name end
      else
        t:Hide()
      end
    end
    sBoard.extraH = 76
    local lines = {}
    if w.points == 0 then
      lines[#lines + 1] = "No Bounty Points yet this week. Clear any board dungeon with 3 or more Outlaws."
    else
      lines[#lines + 1] = ("You have |cffffffff%d|r Bounty Point%s this week."):format(w.points, w.points == 1 and "" or "s")
    end
    lines[#lines + 1] = "A full party of 5 Outlaws doubles the points. Runs can be repeated."
    if #open > 0 and #open < 6 then
      lines[#lines + 1] = "Still to clear: " .. table.concat(open, ", ") .. "."
    end
    setBody(sBoard, table.concat(lines, "\n"))

    -- raffle
    local r = {}
    r[#r + 1] = ("Your entries: |cffffffff%d|r, one for every board clear with 3 or more Outlaws."):format(w.entries)
    if w.total > 0 then
      r[#r + 1] = ("Guild total: %d entries from %d Outlaws. Your chance at a draw: |cffffffff%.1f%%|r."):format(w.total, w.entrants, 100 * w.entries / w.total)
    end
    local mins = { 20, 30, 40 }
    local nextMin
    for _, m in ipairs(mins) do if w.entrants < m then nextMin = m break end end
    if nextMin then r[#r + 1] = ("More places are drawn at %d Outlaws entered; %d so far."):format(nextMin, w.entrants) end
    setBody(sRaffle, table.concat(r, "\n"))
  end

  -- Location of the Week ------------------------------------------------
  local function refreshLotw()
    local E = eko()
    local l = E and E.Lotw and E:Lotw()
    if not l then setBody(sLotw, "No Location of the Week posted yet. New ones go up Fridays at 8 PM EST.") return end
    local spots = E.ParseLotw and E:ParseLotw(l.text) or {}
    local me = Me()
    local lines = {}
    if spots.theme then lines[#lines + 1] = "Theme: |cffffffff" .. spots.theme .. "|r" end
    for _, tier in ipairs({ "easy", "medium", "hard" }) do
      local s = spots[tier]
      if s then
        local found = false
        for _, n in ipairs(s.finders or {}) do if n:lower() == me:lower() then found = true end end
        local nm = tier:sub(1, 1):upper() .. tier:sub(2)
        lines[#lines + 1] = ("%s%s: %s%s"):format(found and GREEN or "", nm, found and "you are listed as a finder" or "open", found and "|r" or "")
          .. ((s.prizes and s.prizes ~= "") and ("  (" .. s.prizes .. ")") or "")
      end
    end
    local left = (E:LotwWeekStart() + 7 * DAY) - Now()
    if left > 0 then lines[#lines + 1] = "Next location in " .. ago(left) .. ". One entry a week, for one location. Submit in #lotw-submissions." end
    setBody(sLotw, table.concat(lines, "\n"))
  end

  -- Alts ------------------------------------------------
  local altRows = {}
  local function altRow(i)
    if altRows[i] then return altRows[i] end
    local r = CreateFrame("Frame", nil, sAlts.extra)
    r:SetSize(IW(), 22)
    r.text = UI:CreateText(r, "", 11, C.text.r, C.text.g, C.text.b)
    r.text:SetPoint("LEFT", 0, 0)
    r.text:SetWidth(440)
    r.text:SetJustifyH("LEFT")
    r.btn = art(UI:CreateButton(r, "Whisper", 72, 20))
    r.btn:SetPoint("RIGHT", 0, 0)
    altRows[i] = r
    return r
  end

  local function refreshAlts()
    local E = eko()
    local alts = ctx.MyAltList()
    for _, r in ipairs(altRows) do r:Hide() end
    if #alts == 0 then
      sAlts.hidden = true
      sAlts.extraH = 0
      return
    end
    sAlts.hidden = false
    setBody(sAlts, "")
    local roster = E and E.Roster and E:Roster() or {}
    for i, alt in ipairs(alts) do
      local r = altRow(i)
      local nm = ctx.firstName(alt)
      local m = roster[nm]
      local rec = ctx.RecordOf(nm)
      local spec = rec and SPECS[rec.ms] and labelOf(SPECS[rec.ms]) or "no spec set"
      local when
      if not m then when = GREY .. "other account|r"
      elseif m.online then when = GREEN .. "online|r"
      else
        local h = m.hoursOff or 0
        when = GREY .. (h < 1 and "<1h ago" or (h < 48 and (h .. "h ago") or (math.floor(h / 24) .. "d ago"))) .. "|r"
      end
      local hex = (m and m.class and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(m.class)) or "ffffff"
      if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
      r.text:SetText(("|cff%s%s|r  %s  %s  %s"):format(hex, ctx.displayName(alt), m and ("L" .. m.level) or "", spec, when))
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", sAlts.extra, "TOPLEFT", 0, -(i - 1) * 24)
      r.btn:SetShown(m and m.online and true or false)
      r.btn:SetScript("OnClick", function() if ChatFrame_SendTell then ChatFrame_SendTell(nm) end end)
      r:Show()
    end
    sAlts.extraH = #alts * 24
  end

  -- The guild's roles: counts online, clickable name lists, and the spec-set bar ----------
  local picBtns = {}
  local ROLE_LABEL = { T = "Tanks", H = "Healers", D = "Damage" }
  for i, role in ipairs({ "T", "H", "D" }) do
    local b = art(UI:CreateButton(sPicture.extra, ROLE_LABEL[role], 120, 24))
    b:SetPoint("TOPLEFT", (i - 1) * 128, 0)
    b.role = role
    picBtns[role] = b
  end
  local specBar = CreateFrame("Frame", nil, sPicture.extra, "BackdropTemplate")
  specBar:SetPoint("TOPLEFT", 0, -32)
  specBar:SetSize(IW(), 16)
  specBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  specBar:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
  specBar:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
  specBar.fill = specBar:CreateTexture(nil, "ARTWORK")
  specBar.fill:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.85)
  specBar.fill:SetPoint("TOPLEFT", 1, -1)
  specBar.fill:SetPoint("BOTTOMLEFT", 1, 1)
  specBar.text = UI:CreateText(specBar, "", 10, 1, 1, 1)
  specBar.text:SetPoint("CENTER")
  local nudgeBtn = art(UI:CreateButton(sPicture.extra, "Nudge guild chat", 150, 24))
  nudgeBtn:SetPoint("TOPLEFT", 0, -56)
  nudgeBtn:SetScript("OnClick", function()
    local d = dbEko()
    if d and d.specNudgeAt and Now() - d.specNudgeAt < 6 * 3600 then
      GuildOS:Print("You nudged the guild less than 6 hours ago. Give it a little while.")
      return
    end
    if not (IsInGuild and IsInGuild()) then return end
    SendChatMessage("Quick one, Outlaws: type /mychar in game and pick your main spec. It takes ten seconds and helps fill dungeon and raid roles.", "GUILD")
    if d then d.specNudgeAt = Now() end
  end)

  local function refreshPicture()
    local roster, n = ctx.Roster()
    local active = ctx.ActiveRecords(roster, n)
    local by = { T = {}, H = {}, D = {} }
    local online = { T = 0, H = 0, D = 0 }
    local setCount = 0
    for who, r in pairs(active) do
      local sp = SPECS[r.ms]
      if sp and by[sp.role] then
        setCount = setCount + 1
        local isOn = roster[who] and roster[who].online
        by[sp.role][#by[sp.role] + 1] = { who = who, spec = labelOf(sp), online = isOn }
        if isOn then online[sp.role] = online[sp.role] + 1 end
      end
    end
    for role, b in pairs(picBtns) do
      b.label:SetText(("%s %d/%d"):format(ROLE_LABEL[role], online[role], #by[role]))
      b:SetScript("OnClick", function()
        local list = by[role]
        table.sort(list, function(a, c2) if (a.online and true or false) ~= (c2.online and true or false) then return a.online and true or false end return a.who < c2.who end)
        local lines = {}
        for _, e in ipairs(list) do lines[#lines + 1] = ("%s - %s%s"):format(e.who, e.spec, e.online and "  (online)" or "") end
        ctx.showNames(ROLE_LABEL[role] .. " (" .. #list .. " mains, " .. online[role] .. " online)", #lines > 0 and table.concat(lines, "\n") or "Nobody has set this role yet.")
      end)
    end
    -- the gap line
    local lines = { ("Online mains: %d tank%s, %d healer%s, %d damage."):format(online.T, online.T == 1 and "" or "s", online.H, online.H == 1 and "" or "s", online.D) }
    local mine = st.ms and SPECS[st.ms] and SPECS[st.ms].role
    if mine and online[mine] then
      lines[#lines + 1] = ("As a %s main you are one of %d online."):format((ROLE_LABEL[mine] or "?"):lower():gsub("s$", ""), math.max(1, online[mine]))
    end
    local gaps = {}
    for _, role in ipairs({ "T", "H", "D" }) do
      if online[role] == 0 then gaps[#gaps + 1] = ROLE_LABEL[role]:lower() end
    end
    if #gaps > 0 then lines[#lines + 1] = "Nobody online in: " .. table.concat(gaps, ", ") .. "." end
    setBody(sPicture, table.concat(lines, "\n"))
    -- the bar
    local total = math.max(n or 0, setCount, 1)
    specBar.fill:SetWidth(math.max(1, (IW() - 2) * setCount / total))
    specBar.text:SetText(("%d of %d members have set a spec (%d%%)"):format(setCount, total, math.floor(100 * setCount / total)))
    nudgeBtn:SetShown(GuildOS.IsOfficer and GuildOS:IsOfficer() and true or false)
    sPicture.extraH = (nudgeBtn:IsShown() and 84 or 56)
  end

  -- widths that follow the card width (called by relayout)
  sizeWidgets = function()
    local iw = IW()
    renownBar:SetWidth(iw)
    specBar:SetWidth(iw)
    local step = math.floor(iw / 6)
    for i, t in ipairs(tiles) do
      t:SetWidth(step - 4)
      t.label:SetWidth(step - 4)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", sBoard.extra, "TOPLEFT", (i - 1) * step, 0)
    end
    for _, r in ipairs(altRows) do r:SetWidth(iw) end
    local bw = math.floor((iw - 16) / 3)
    for i, role in ipairs({ "T", "H", "D" }) do
      picBtns[role]:SetWidth(bw)
      picBtns[role]:ClearAllPoints()
      picBtns[role]:SetPoint("TOPLEFT", sPicture.extra, "TOPLEFT", (i - 1) * (bw + 8), 0)
    end
    if renownBar.fill.SetWidth then end
  end

  -- Refresh and compact ------------------------------------------------
  -- Keep the page's bottom text out from under this column; compact gives it the room back.
  local function narrow(on)
    local right = on and 740 or nil
    for _, el in ipairs(ctx.wideElements) do
      el.frame:ClearAllPoints()
      el.frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, el.y)
      if right then el.frame:SetPoint("RIGHT", panel, "LEFT", right, 0)
      else el.frame:SetPoint("RIGHT", panel, "RIGHT", -20, 0) end
    end
  end

  local compactLine = UI:CreateText(panel, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  compactLine:SetPoint("TOPLEFT", 760, -254)
  compactLine:SetWidth(560)
  compactLine:SetJustifyH("LEFT")
  compactLine:SetWordWrap(true)

  local function guard(fn, ...)
    local ok, err = pcall(fn, ...)
    return ok
  end

  local refreshing = false
  local function refresh()
    if refreshing or not panel:IsVisible() then return end
    refreshing = true
    local compact = isCompact()
    scroll:SetShown(not compact)
    compactLine:SetShown(compact)
    compactBtn.label:SetText(compact and "Expand" or "Compact")
    narrow(not compact)
    guard(refreshSpec); guard(refreshGear); guard(refreshCons); guard(refreshLock)
    guard(refreshRank); guard(refreshRenown); guard(refreshBoard); guard(refreshLotw)
    guard(refreshAlts); guard(refreshPicture)
    relayout()
    if compact then
      local w = myWeek()
      local g = gearReport()
      compactLine:SetText(("Bounty Points this week: %d  |  Raffle entries: %d  |  Gear: %d not enchanted, %d empty sockets  |  Rank: %s")
        :format(w.points, w.entries, #g.missing, g.empty, (rankInfo()) or "none"))
    end
    refreshing = false
  end

  compactBtn:SetScript("OnClick", function()
    local d = dbEko()
    if d then d.myToonCompact = (not d.myToonCompact) or nil end
    refresh()
    if ctx.repaint then ctx.repaint() end
  end)

  -- redraw with the page, on show, and every few seconds while it is open (buffs and bags change)
  table.insert(ctx.refreshers, refresh)
  narrow(not isCompact())
  local origPaint = MySpecs.Paint
  MySpecs.Paint = function(...)
    if origPaint then origPaint(...) end
    refresh()
  end
  local ticker
  panel:HookScript("OnShow", function()
    refresh()
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(5, function()
      if panel:IsVisible() then GuildOS:SafeCall(refresh) elseif ticker then ticker:Cancel(); ticker = nil end
    end)
  end)
  panel:HookScript("OnHide", function() if ticker then ticker:Cancel(); ticker = nil end end)
  refresh()
end
