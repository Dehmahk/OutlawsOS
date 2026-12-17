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
-- My whole name as the guild roster, the journal and the trackers have it ("Fallen Toius"). On WoW: Forever
-- UnitName("player") gives only the first name, so every guild lookup by name has to use this one.
local function MeFull()
  local n = (GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player") or ""
  return (n:match("^([^-]+)") or n)
end
local function Now() return GetServerTime and GetServerTime() or time() end
local function eko() return GuildOS.EKO end

-- When I joined: the earliest date for me and every alt linked to me (Founding claims, the guild join log,
-- the day OutlawOS first saw each). The whole alt family shares the oldest date.
function GuildOS:MyEarliestJoin()
  local me = GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()
  if not me then return nil end
  local key = GuildOS:GetPlayerKey(me)
  local best
  local function take(t) if type(t) == "number" and t > 0 and (not best or t < best) then best = t end end
  local keys = { key }
  local ok, fam = pcall(GuildOS.GetLinkedChars, GuildOS, key)
  if ok and type(fam) == "table" then for _, k in ipairs(fam) do keys[#keys + 1] = k end end
  for _, k in ipairs(keys) do
    if GuildOS.Founding then take(GuildOS.Founding:JoinedAtOf(k)) end
    take(GuildOS:GetFirstSeen(k))
    local E = GuildOS.EKO
    if E and E.JoinedAt then
      local okJ, t = pcall(E.JoinedAt, E, (tostring(k):match("^([^-]+)") or tostring(k)))
      if okJ then take(t) end
    end
  end
  return best
end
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
  local missSet, sockSet = {}, {}
  local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
  for slot = 1, 19 do
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    if link then
      equipped = equipped + 1
      if wants[slot] then
        local id = tonumber(link:match("item:%d+:(%d*)"))
        if not id or id == 0 then missing[#missing + 1] = (GuildOS.SlotNames and GuildOS.SlotNames[slot]) or ("slot " .. slot); missSet[slot] = true end
      end
      if getStats then
        local ok, stats = pcall(getStats, link)
        if ok and type(stats) == "table" then
          for k, v in pairs(stats) do
            if type(k) == "string" and k:find("^EMPTY_SOCKET") then empty = empty + (tonumber(v) or 1); sockSet[slot] = (sockSet[slot] or 0) + (tonumber(v) or 1) end
          end
        end
      end
    end
  end
  local avg, all
  if GetAverageItemLevel then
    local ov, eq = GetAverageItemLevel()
    avg = tonumber(eq); all = tonumber(ov)
  end
  return { avg = avg, all = all, missing = missing, empty = empty, equipped = equipped, missSet = missSet, sockSet = sockSet }
end

-- Active flask or elixir and food buff names on you, and the flasks and potions in your bags.
local function consumables()
  local names, icons, exps = {}, {}, {}
  for i = 1, 40 do
    local name, icon, exp
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
      local d = C_UnitAuras.GetBuffDataByIndex("player", i)
      name = d and d.name; icon = d and d.icon; exp = d and d.expirationTime
    elseif UnitBuff then
      local n2, ic2, _, _, _, e2 = UnitBuff("player", i)
      name, icon, exp = n2, ic2, e2
    end
    if not name then break end
    names[#names + 1] = name; icons[#names] = icon; exps[#names] = exp
  end
  local flask, fed, flaskIcon, flaskExp, fedIcon, fedExp
  for i, n in ipairs(names) do
    if type(n) == "string" then
      if not flask and (n:find("Flask") or n:find("Elixir")) then flask, flaskIcon, flaskExp = n, icons[i], exps[i] end
      if not fed and n:find("Well Fed") then fed, fedIcon, fedExp = n, icons[i], exps[i] end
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
  return { flask = flask, fed = fed, flasks = flasks, potions = potions, flaskIcon = flaskIcon, flaskExp = flaskExp, fedIcon = fedIcon, fedExp = fedExp }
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
  local me = MeFull()
  local out = {}
  out[#out + 1] = { "Has OutlawOS", true }
  local joined = GuildOS:MyEarliestJoin()
  if not joined and eko() and eko().JoinedAt then joined = eko():JoinedAt(me) end
  local days = joined and math.floor((Now() - joined) / DAY) or nil
  out[#out + 1] = { "7 days in the guild" .. (days and (" (" .. days .. " so far)") or ""), days and days >= 7 or nil }
  out[#out + 1] = { "Not offline more than 2 days", true }
  local dOn = eko() and eko().MyDiscord and eko():MyDiscord()
  out[#out + 1] = { "Joined the Discord" .. (dOn == nil and " (mark it in the Discord card)" or ""), dOn }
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

  local function art(b) return UI:SetButtonVariant(b, "secondary") end
  local host = ctx.view or panel   -- the Overview view; its widgets hide with it

  -- The scroll list ------------------------------------------------
  local scroll, content = UI:CreateScrollFrame(host, "OutlawOSMyToonScroll")
  scroll:SetPoint("TOPLEFT", 10, -212)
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
    local avail = (scroll:GetWidth() or 0) - 20      -- the scroll bar takes the right edge
    if avail < 300 then avail = 560 end
    local two = avail >= 980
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
  local sDisc    = section("discord", "Guild Discord")
  local sCheck   = section("check", "Promotion checklist")
  local sRenown  = section("renown", "Guild renown")
  local sNot     = section("notoriety", "Notoriety")
  group("This week")
  local sBoard   = section("board", "Bounty Board")
  local sRaffle  = section("raffle", "Raffle")
  local sLotw    = section("lotw", "Location of the Week")
  group("Guild")
  local sAlts    = section("alts", "Your alts")
  local sPicture = section("picture", "Roles in the guild")
  -- Recruiters and officers only (hidden for everyone else, see refreshRecruit).
  group("Recruiting")
  local sRecruit = section("recruit", "Recruitment stats")

  -- Spec banner: a button to take the spec you are playing as the main ----------
  local banner = CreateFrame("Frame", nil, host, "BackdropTemplate")
  banner:SetPoint("TOPLEFT", 10, -178)
  banner:SetPoint("TOPRIGHT", -128, -178)
  banner:SetHeight(28)
  banner:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  banner:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.95)
  banner:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
  banner.text = UI:CreateText(banner, "", 11, C.text.r, C.text.g, C.text.b)
  banner.text:SetPoint("LEFT", 10, 0)
  banner.btn = art(UI:CreateButton(banner, "Use it", 90, 22))
  banner.btn:SetPoint("RIGHT", -4, 0)
  banner:Hide()

  -- Compact switch ------------------------------------------------
  local compactBtn = art(UI:CreateButton(host, "Compact", 98, 24))
  compactBtn:SetPoint("TOPRIGHT", -20, -180)
  local rowLabel = UI:CreateText(host, "Details", 12, C.gold.r, C.gold.g, C.gold.b)
  rowLabel:SetPoint("TOPLEFT", 12, -184)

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

  -- Discord: the member marks that they joined. It syncs to everyone (EKO:SetMyDiscord): officers see it on
  -- Ready for Outlaw and the Trials page, and it ticks the promotion checklist.
  local discYes = art(UI:CreateButton(sDisc.extra, "I joined the Discord", 170, 24))
  discYes:SetPoint("TOPLEFT", 0, 0)
  local discNo = art(UI:CreateButton(sDisc.extra, "Not yet", 90, 24))
  discNo:SetPoint("LEFT", discYes, "RIGHT", 8, 0)
  local discCopy = art(UI:CreateButton(sDisc.extra, "Copy invite link", 140, 24))
  discCopy:SetPoint("LEFT", discNo, "RIGHT", 8, 0)
  discCopy:SetScript("OnClick", function()
    if GuildOS.ShowExportPopup then GuildOS:ShowExportPopup("Discord invite", "https://discord.gg/AdD9kFnQWu") end
  end)
  sDisc.extraH = 28
  local refreshDiscord
  discYes:SetScript("OnClick", function()
    if eko() and eko().SetMyDiscord then eko():SetMyDiscord(true) end
    GuildOS:Print("Marked: you joined the Discord. Officers see it now.")
    if refreshDiscord then refreshDiscord() end
  end)
  discNo:SetScript("OnClick", function()
    if eko() and eko().SetMyDiscord then eko():SetMyDiscord(false) end
    if refreshDiscord then refreshDiscord() end
  end)
  refreshDiscord = function()
    local e = eko()
    if not (e and e.MyDiscord and IsInGuild and IsInGuild()) then sDisc.hidden = true return end
    sDisc.hidden = false
    local on = e:MyDiscord()
    local status = (on == true and (GREEN .. "Joined|r")) or (on == false and (RED .. "Not joined yet|r")) or (GREY .. "Not marked yet|r")
    setBody(sDisc, "Status: " .. status .. "\nJoined the guild Discord? Mark it here and it updates for everyone, so officers can see it for your promotion. Once you're in, /register your character in Discord.")
    UI:SetSelected(discYes, on == true)
    UI:SetSelected(discNo, on == false)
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

  -- Notoriety: your level, a bar to the next one, and a way into the full tab ------------------
  local notBar = CreateFrame("Frame", nil, sNot.extra, "BackdropTemplate")
  notBar:SetPoint("TOPLEFT", 0, 0)
  notBar:SetSize(IW(), 14)
  notBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  notBar:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
  notBar:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
  notBar.fill = notBar:CreateTexture(nil, "ARTWORK")
  notBar.fill:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.85)
  notBar.fill:SetPoint("TOPLEFT", 1, -1)
  notBar.fill:SetPoint("BOTTOMLEFT", 1, 1)
  notBar.text = UI:CreateText(notBar, "", 10, 1, 1, 1)
  notBar.text:SetPoint("CENTER")
  local notMore = UI:SetButtonVariant(UI:CreateButton(sNot.extra, "How it works", 120, 22), "secondary")
  notMore:SetPoint("TOPLEFT", notBar, "BOTTOMLEFT", 0, -8)
  notMore:SetScript("OnClick", function() if ctx.showView then ctx.showView("notoriety") end end)

  local function refreshNotoriety()
    local E = eko()
    if not (E and E.Notoriety and E.NotorietyLevel) then
      setBody(sNot, "Notoriety shows once the guild's module has started.")
      notBar:Hide(); notMore:Hide(); sNot.extraH = 0
      return
    end
    local score = E:Notoriety(MeFull(), UnitLevel("player") or 0)
    local lvl, cur, nxt, frac = E:NotorietyLevel(score)
    local lines = { ("|cffffffff%s|r, %d points."):format(E:LevelLabel(score), score) }
    if nxt then
      lines[#lines + 1] = ("%d more points to Level %d."):format(nxt - score, lvl + 1)
      notBar.fill:SetWidth(math.max(1, (IW() - 2) * frac))
      notBar.text:SetText(("%d / %d"):format(score, nxt))
    else
      lines[#lines + 1] = "You are at the top."
      notBar.fill:SetWidth(math.max(1, IW() - 2))
      notBar.text:SetText(tostring(score))
    end
    notBar:Show(); notMore:Show()
    sNot.extraH = 14 + 8 + 22
    setBody(sNot, table.concat(lines, "\n"))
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
    local me = MeFull()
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
    local me = MeFull()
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
    notBar:SetWidth(iw)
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
    -- The spec page has its own tab now, so its text never has to stop short of this column.
    if ctx.setWideRight then ctx.setWideRight(nil) end
  end

  -- Recruitment stats: your own last 7 days (the numbers the Recruiting screen shows for you) and a
  -- button into Recruitment > Unclaimed recruits. Hidden unless GuildOS:CanRecruit() is true.
  local claimBtn = art(UI:CreateButton(sRecruit.extra, "Open unclaimed recruits", 200, 24))
  claimBtn:SetPoint("TOPLEFT", 0, 0)
  claimBtn:SetScript("OnClick", function() UI:OpenWindow("recruitment", "claim") end)

  local function refreshRecruit()
    local can = (GuildOS.CanRecruit and GuildOS:CanRecruit()) or false
    sRecruit.hidden = not can
    sRecruit.extraH = 30
    claimBtn:SetShown(can)
    if not can then return end
    local lines = {}
    local GE = GuildOS.RecruitEngagement
    if GE and GE._OwnPacket then
      local p = GE:_OwnPacket(Now())
      local function sum(a)
        local s = 0
        for i = 1, 7 do s = s + (tonumber(a and a[i]) or 0) end
        return s
      end
      local posts, invites, joins = sum(p.daily.posts), sum(p.daily.invites), sum(p.daily.joins)
      local conv = (invites > 0) and math.floor(100 * joins / invites + 0.5) or 0
      lines[#lines + 1] = ("Last 7 days: %d posts, %d invites, %d joined (%d%% conversion)."):format(posts, invites, joins, conv)
      lines[#lines + 1] = ("The 7 days before: %d invites, %d joined."):format(tonumber(p.prev.invites) or 0, tonumber(p.prev.joins) or 0)
      if GE.Lifetime then
        local t = GE:Lifetime()
        local tConv = (t.invites > 0) and math.floor(100 * t.joins / t.invites + 0.5) or 0
        lines[#lines + 1] = ("All time (counted since this version): %d posts, %d invites, %d joined (%d%% conversion)."):format(t.posts, t.invites, t.joins, tConv)
      end
    else
      lines[#lines + 1] = "Recruitment stats are not available yet."
    end
    local n = (GuildOS.TrialClaims and GuildOS.TrialClaims:Count()) or 0
    lines[#lines + 1] = (n > 0) and (n .. " unclaimed recruit(s) waiting for a sponsor.") or "No unclaimed recruits right now."
    setBody(sRecruit, table.concat(lines, "\n"))
    claimBtn.label:SetText((n > 0) and ("Open unclaimed recruits (" .. n .. ")") or "Open unclaimed recruits")
  end

  local compactLine = UI:CreateText(host, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  compactLine:SetPoint("TOPLEFT", 12, -216)
  compactLine:SetPoint("RIGHT", host, "RIGHT", -26, 0)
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
    guard(refreshRank); guard(refreshDiscord); guard(refreshRenown); guard(refreshNotoriety); guard(refreshBoard); guard(refreshLotw); guard(refreshRecruit)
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
  if eko() then eko().myToonRefresh = refresh end   -- a Discord mark arriving repaints this page
  narrow(not isCompact())
  local origPaint = MySpecs.Paint
  MySpecs.Paint = function(...)
    if origPaint then origPaint(...) end
    refresh()
  end
  local ticker
  host:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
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


----------------------------------------------------------------------
-- The outlaw art (the My Toon reference): one page. A hero card (portrait, name and rank, the four
-- bounty figures, when first seen, alts and leave, Notoriety and this week's bounties), Readiness
-- (spec, gear, consumables, lockouts), Standing (rank, renown, Notoriety), This Week (Bounty Board,
-- raffle, Location of the Week) and the guild (alts, roles online, recruiting). Spec, Notoriety and
-- On leave open in a popup over it, with the views MySpecs built for them.
----------------------------------------------------------------------
local ROLE_ICON_ART = { T = "Interface\\Icons\\Ability_Defend", H = "Interface\\Icons\\Spell_Holy_FlashHeal", D = "Interface\\Icons\\Ability_DualWield" }
local TIER_ART = { Low = { 0.45, 0.90, 0.45 }, Mid = { 1, 0.78, 0.30 }, High = { 1, 0.42, 0.36 } }


-- This week, for the art page: the board, my clears and the raffle (the builder's own myWeek, at file level).
local function artWeek()
  local E = eko()
  local out = { entries = 0, points = 0, cleared = {}, board = {}, total = 0, entrants = 0 }
  if not E then return out end
  local me = MeFull()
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
  -- My board clears this week: what OutlawOS logged, plus the clears officers typed in or pasted from the tracker.
  if E.MyBoardClears then
    local ok, set = pcall(E.MyBoardClears, E, me)
    if ok and type(set) == "table" then
      for k in pairs(set) do out.cleared[tostring(k):lower():gsub("^the ", "")] = true end
    end
  elseif E.VerifiedClears then
    local ok, vc = pcall(E.VerifiedClears, E)
    if ok and vc then
      for _, c in ipairs(vc) do
        for _, who in ipairs(c.who or {}) do
          if tostring(who):lower() == me:lower() then out.cleared[tostring(c.d or ""):lower():gsub("^the ", "")] = true break end
        end
      end
    end
  end
  return out
end
----------------------------------------------------------------------
-- My Toon, third pass (1.51.25): the whole Bounty Board (all four tiers, ticks that match, click to group up),
-- the raffle in the Raffle tab's words, a line for your week, a suggested next bounty, raids and your next
-- event, quieter consumables, the missing enchants named, a nudge to re-confirm your spec, the next rank's
-- checklist, the way to the next Notoriety level, the recent list merged by day, the join date in days, your
-- alts by name, recruits for members, and professions. Built at file level so BuildArtPage keeps under Lua 5.1's
-- 60-upvalue limit; it wraps that page's layout and paint and hands them back.
----------------------------------------------------------------------
local TIER_ART2 = { Low = { 0.45, 0.90, 0.45 }, Mid = { 1, 0.78, 0.30 }, High = { 1, 0.42, 0.36 }, Max = { 0.70, 0.48, 1 } }
local function alnum(s) return (tostring(s or ""):lower():gsub("^the%s+", ""):gsub("%s*%b()%s*$", ""):gsub("[^%w]", "")) end

local function nextEvents()
  local Cal = GuildOS.Calendar
  local raid, other
  if Cal and Cal.GetUpcoming then
    local ok, list = pcall(Cal.GetUpcoming, Cal, false)
    for _, e in ipairs(ok and list or {}) do
      if (e.when or 0) > Now() - 3600 then
        if e.kind == "RAID" then raid = raid or e else other = other or e end
      end
      if raid and other then break end
    end
  end
  return raid, other
end

local function rsvpOf(e)
  local Cal = GuildOS.Calendar
  local r = Cal and Cal.MyRsvp and e and Cal:MyRsvp(e)
  local st = type(r) == "table" and r.status or nil
  return st
end

local function whenText(t)
  if not t then return "" end
  local d = math.floor((t - Now()) / DAY)
  local day = (d <= 0 and date("%d", t) == date("%d", Now())) and "today" or date("%a", t)
  return day .. " " .. (date("%I:%M %p", t):gsub("^0", ""))
end

-- Your professions and their skill, from whichever API the client has: { { name, rank, max } }.
local PROF_NAMES = { Alchemy = 1, Blacksmithing = 1, Enchanting = 1, Engineering = 1, Herbalism = 1, Inscription = 1, Jewelcrafting = 1,
  Leatherworking = 1, Mining = 1, Skinning = 1, Tailoring = 1, Cooking = 1, Fishing = 1, ["First Aid"] = 1 }
local function professions()
  local out = {}
  if GetProfessions and GetProfessionInfo then
    local ok, a, b, c2, d, e = pcall(GetProfessions)
    if ok then
      for _, idx in ipairs({ a, b, c2, d, e }) do
        if idx then
          local ok2, name, _, rank, max = pcall(GetProfessionInfo, idx)
          if ok2 and name then out[#out + 1] = { name = name, rank = rank or 0, max = max or 0 } end
        end
      end
    end
  end
  if #out == 0 and GetNumSkillLines and GetSkillLineInfo then
    for i = 1, (GetNumSkillLines() or 0) do
      local ok, name, header, _, rank, _, _, max = pcall(GetSkillLineInfo, i)
      if ok and name and not header and PROF_NAMES[name] then out[#out + 1] = { name = name, rank = rank or 0, max = max or 0 } end
    end
  end
  table.sort(out, function(p, q) return (p.max or 0) > (q.max or 0) end)
  return out
end

local function buildArtExtras2(c)
  local panel, x, Wd, L2, N = c.panel, c.x, c.Wd, c.L2, c.N
  local T, btn, tip = c.T, c.btn, c.tip
  local IVORY, SOFT, CREAM = c.IVORY, c.SOFT, c.CREAM
  local M = {}

  -- 1, 5: eight rows for the board, each a button (group up), the tick matched the way the clears are keyed
  for i = 1, 8 do
    local sk = Wd.skulls[i]
    if not sk then
      local ic = c.weekC:CreateTexture(nil, "ARTWORK"); ic:SetTexture("Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"); ic:SetSize(22, 22)
      local ck = c.weekC:CreateTexture(nil, "OVERLAY"); ck:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); ck:SetSize(18, 18); ck:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 6, -4)
      local nm = T(c.weekC, 16, IVORY)
      sk = { icon = ic, check = ck, name = nm }
      Wd.skulls[i] = sk
    end
    local b = CreateFrame("Button", nil, c.weekC)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.95, 0.8, 0.07)
    sk.btn = b
  end
  -- 6: your week, in the card's title row
  M.weekLine = T(c.weekC, 15, SOFT, nil, "RIGHT")
  -- 8: the next bounty for you, under the raffle
  M.sugH = T(c.weekC, 16, CREAM)
  M.sugV = T(c.weekC, 15, IVORY); M.sugV:SetWordWrap(true)
  M.sugBtn = btn(c.weekC, 110, 26, "ld_btn_dark", "Find group", 14)
  -- 9, 20: raids and the next event, in the old lockouts column
  M.raidBtn = btn(c.ready, 110, 26, "ld_btn_dark", "Sign up", 14)
  M.raidBtn:SetScript("OnClick", function() UI:OpenWindow("calendar") end)
  tip(M.raidBtn, "Raid sign-ups", "Opens the Calendar, where you sign up for the raid.")
  -- 11: the missing enchants, named on hover; a click finds an enchanter
  M.enchHit = CreateFrame("Button", nil, c.ready)
  M.enchHit:SetScript("OnClick", function() UI:OpenWindow("recipes") end)
  M.enchHit:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Missing enchants", 1, 0.82, 0.2)
    for _, s in ipairs(M.enchList or {}) do GameTooltip:AddLine(s, 1, 1, 1) end
    if not M.enchList or #M.enchList == 0 then GameTooltip:AddLine("Every slot that takes an enchant has one.", 1, 1, 1) end
    GameTooltip:AddLine("Click to find an enchanter in Crafts.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  M.enchHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- 13: the next rank's checklist, in Your Rank
  M.check = {}
  for i = 1, 5 do M.check[i] = T(c.stand, 14, IVORY) end
  -- 19: professions, under Guild Renown
  M.profH = T(c.stand, 16, CREAM)
  M.profV = T(c.stand, 14, IVORY); M.profV:SetWordWrap(true)
  M.profHit = CreateFrame("Button", nil, c.stand)
  M.profHit:SetScript("OnClick", function() UI:OpenWindow("recipes") end)
  tip(M.profHit, "Professions", "Your professions and skill. Click to open Crafts: your recipes and the guild's crafters.")
  -- 4: what the roles count
  M.rolesNote = T(c.guildC, 13, SOFT); M.rolesNote:SetWordWrap(true)
  -- 18: for members, the recruits you sponsored
  M.myRecH = T(c.guildC, 18, CREAM); M.myRecH:SetText("Your Recruits")
  M.myRecV = T(c.guildC, 15, IVORY); M.myRecV:SetWordWrap(true)

  local baseLayout = c.layout
  local function layout()
    baseLayout()
    local ok, err = pcall(function()
      local W = panel:GetWidth() or 1600
      local leftW = math.floor((W - 36) * 0.565)
      local gw = (W - 36 - leftW) - 36
      local c1 = L2.wCols[1]
      local step = 26
      for i, sk in ipairs(Wd.skulls) do
        sk.icon:ClearAllPoints(); sk.icon:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", c1.x, -90 - (i - 1) * step)
        sk.name:ClearAllPoints(); sk.name:SetPoint("LEFT", sk.icon, "RIGHT", 12, 0); sk.name:SetWidth(c1.w - 40)
        sk.btn:ClearAllPoints(); sk.btn:SetPoint("TOPLEFT", sk.icon, "TOPLEFT", -4, 3); sk.btn:SetSize(c1.w, step - 2)
      end
      L2.boardRule:ClearAllPoints(); L2.boardRule:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", c1.x, -90 - 8 * step - 4); L2.boardRule:SetWidth(c1.w)
      M.weekLine:ClearAllPoints(); M.weekLine:SetPoint("TOPRIGHT", L2.weekC, "TOPRIGHT", -22, -22); M.weekLine:SetWidth(math.max(120, leftW - 230))
      local c2 = L2.wCols[2]
      M.sugH:ClearAllPoints(); M.sugH:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", c2.x, -278); M.sugH:SetWidth(c2.w)
      M.sugV:ClearAllPoints(); M.sugV:SetPoint("TOPLEFT", M.sugH, "BOTTOMLEFT", 0, -6); M.sugV:SetWidth(c2.w)
      M.sugBtn:ClearAllPoints(); M.sugBtn:SetPoint("TOPLEFT", M.sugV, "BOTTOMLEFT", 0, -8)
      local c4 = L2.rCols[4]
      for i, l in ipairs(L2.lockLines) do l:ClearAllPoints(); l:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c4.x, -88 - (i - 1) * 22); l:SetWidth(c4.w); l:SetWordWrap(false) end
      M.raidBtn:ClearAllPoints(); M.raidBtn:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c4.x, -88 - 4 * 22 - 4)
      M.enchHit:ClearAllPoints(); M.enchHit:SetPoint("TOPLEFT", L2.gearMiss, "TOPLEFT", -2, 2); M.enchHit:SetSize(L2.rCols[2].w, 20)
      local s1 = L2.sCols[1]
      for i, l in ipairs(M.check) do l:ClearAllPoints(); l:SetPoint("TOPLEFT", L2.stand, "TOPLEFT", s1.x, -160 - (i - 1) * 18); l:SetWidth(s1.w); l:SetWordWrap(false) end
      local s2 = L2.sCols[2]
      M.profH:ClearAllPoints(); M.profH:SetPoint("TOPLEFT", L2.stand, "TOPLEFT", s2.x, -192)
      M.profV:ClearAllPoints(); M.profV:SetPoint("TOPLEFT", M.profH, "BOTTOMLEFT", 0, -4); M.profV:SetWidth(s2.w)
      M.profHit:ClearAllPoints(); M.profHit:SetPoint("TOPLEFT", M.profH, "TOPLEFT", -2, 2); M.profHit:SetSize(s2.w, 46)
      L2.altsN:SetWidth(math.max(80, math.floor(gw * 0.30) - 14)); L2.altsN:SetWordWrap(true)
      local gx = 20 + math.floor(gw * 0.30)
      M.rolesNote:ClearAllPoints(); M.rolesNote:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", gx, -130); M.rolesNote:SetWidth(gw - gx + 10)
      M.myRecH:ClearAllPoints(); M.myRecH:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", 20, -194)
      M.myRecV:ClearAllPoints(); M.myRecV:SetPoint("TOPLEFT", M.myRecH, "BOTTOMLEFT", 0, -8); M.myRecV:SetWidth(gw - 20)
    end)
    if not ok and not M.warnL then M.warnL = true; GuildOS:Print("My Toon layout (3): " .. tostring(err)) end
  end

  local function paint()
    if not panel:IsVisible() then return end
    local E = eko()
    if not E then return end
    local me = MeFull()
    local main = (E.MainOf and E:MainOf(me)) or me
    local w = artWeek()
    local isLeader = E and E.IsLeadershipName and E:IsLeadershipName(main) or false

    -- 1, 5: the board, every tier
    local cleared = 0
    local doneSet = {}
    for k in pairs(w.cleared) do doneSet[alnum(k)] = true end
    local unc = {}
    for i, sk in ipairs(Wd.skulls) do
      local b = w.board[i]
      sk.icon:SetShown(b ~= nil); sk.name:SetShown(b ~= nil); sk.check:Hide(); sk.btn:SetShown(b ~= nil)
      if b then
        local key = alnum(b.name)
        local done = doneSet[key] or false
        if not done then for k in pairs(doneSet) do if key ~= "" and (k:find(key, 1, true) or key:find(k, 1, true)) then done = true break end end end
        if done then cleared = cleared + 1 else unc[#unc + 1] = b end
        local rgb = TIER_ART2[b.tier or ""] or { 1, 1, 1 }
        sk.icon:SetVertexColor(rgb[1], rgb[2], rgb[3]); sk.icon:SetDesaturated(not done); sk.icon:SetAlpha(done and 1 or 0.75)
        sk.check:SetShown(done)
        local lvl = E and E.BountyLevels and E:BountyLevels(b.name)
        sk.name:SetText(b.name .. (lvl and ("  |cff8f8a80" .. lvl .. "|r") or ""))
        local act = E and E.BountyActId and E:BountyActId(b.name)
        sk.btn:SetScript("OnClick", function()
          if act and GuildOS.OpenGroupComposer then GuildOS.OpenGroupComposer(act, "seek")
          else ChatFrame_OpenChat(("/g Riding out for %s (%sbounty)! Need a crew of Outlaws, whisper me for an invite."):format(b.name, b.tier and (b.tier .. " ") or "")) end
        end)
        sk.btn:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(b.name, 1, 0.82, 0.2)
          if b.tier then GameTooltip:AddLine(b.tier .. " tier" .. (lvl and (", levels " .. lvl) or ""), 1, 1, 1) end
          local boss = E and E.BountyBoss and E:BountyBoss(b.name)
          if boss then GameTooltip:AddLine("Final boss: " .. boss, 1, 1, 1) end
          GameTooltip:AddLine(done and "You cleared it this week." or "Not cleared yet this week.", done and 0.4 or 1, done and 0.87 or 0.73, done and 0.4 or 0.27)
          GameTooltip:AddLine("Click to find a group.", 0.6, 0.6, 0.6)
          GameTooltip:Show()
        end)
        sk.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
      end
    end
    Wd.bountyV:SetText(#w.board > 0 and ("|TInterface\\Buttons\\UI-CheckBox-Check:18:18|t %d / %d cleared"):format(cleared, #w.board) or "No board posted yet")
    Wd.boardRule:SetText(#w.board > 0 and "3+ Outlaws. Full party = 2x points. Click one to group up." or "No Bounty Board posted this week yet.")

    -- 3, 7: the raffle, as the Raffle tab says it
    local okRaf, raf = false, nil
    if E.Raffle then okRaf, raf = pcall(E.Raffle, E) end
    if not okRaf or type(raf) ~= "table" then raf = nil end
    local entries = (raf and E.ParseRaffle) and E:ParseRaffle(raf.text) or {}
    local open = 0
    for i = 1, #((raf and raf.prizes) or {}) do if #entries >= ((E.RAFFLE_MIN_ENTRANTS or {})[i] or 0) then open = i end end
    local drawn = raf and #(raf.winners or {}) or 0
    if isLeader then
      Wd.rafLines[3]:SetText("|cff8f8a80Leadership: not in the draw|r")
    else
      local pool, won = {}, {}
      for _, wn in ipairs((raf and raf.winners) or {}) do if type(wn) == "table" and wn.name then won[wn.name] = true end end
      for _, e in ipairs(entries) do if not won[e.name] then pool[#pool + 1] = e end end
      local odds = (E.RaffleAnyPrizeOdds and select(2, pcall(E.RaffleAnyPrizeOdds, E, pool, math.max(0, open - drawn)))) or {}
      local mine = type(odds) == "table" and odds[main] or nil
      Wd.rafLines[3]:SetText(w.entries > 0 and ("Prize chance: %d%%"):format(math.floor((mine or 0) * 100 + 0.5)) or "Prize chance: clear a bounty to enter")
    end
    if E.RaffleNextUnlock then
      local nxt, more = E:RaffleNextUnlock(w.entrants)
      local pz = nxt and raf and raf.prizes and raf.prizes[nxt]
      Wd.rafLines[4]:SetText(nxt and ("|cfffacc6bMore Outlaws = more places|r\n%d more open %s%s"):format(more, ({ "1st", "2nd", "3rd" })[nxt] or (nxt .. "th"),
        pz and (" (" .. (pz >= 1 and (math.floor(pz) .. "g") or (math.floor(pz * 100 + 0.5) .. "s")) .. ")") or "") or "|cfffacc6bAll places unlocked|r")
    end
    if E.NextDrawAt and E.Until then
      local wins = (E.RaffleWins and E:RaffleWins(main)) or 0
      local at = E:NextDrawAt()
      N.raf6:SetText(("Your wins: %d   Draw in %s"):format(wins, E.Until(at)))
    end

    -- 6: your week
    local lotw = E and E.Lotw and E:Lotw()
    local spots = (lotw and E.ParseLotw) and E:ParseLotw(lotw.text) or {}
    local found = 0
    for _, t in ipairs({ "easy", "medium", "hard" }) do
      for _, n in ipairs((spots[t] and spots[t].finders) or {}) do if n:lower() == main:lower() or n:lower() == me:lower() then found = found + 1 end end
    end
    M.weekLine:SetText(("Your week:  |cffece3cf%d/%d|r bounties  \194\183  |cffece3cf%d|r raffle entr%s  \194\183  |cffece3cf%d/3|r LotW spots"):format(
      cleared, #w.board, w.entries, w.entries == 1 and "y" or "ies", found))

    -- 8: a suggested next bounty: one not cleared, in your level range, most Outlaws online for it
    local lvlMe = UnitLevel("player") or 0
    local best, bestOn, bestFit
    for _, b in ipairs(unc) do
      local lo, hi = tostring((E.BountyLevels and E:BountyLevels(b.name)) or ""):match("^(%d+)%-(%d+)$")
      lo, hi = tonumber(lo), tonumber(hi)
      local fit = lo and (lvlMe >= lo - 2 and lvlMe <= hi + 5) or false
      local on = (E.OnlineInRange and E:OnlineInRange(b.name)) or 0
      if (fit and not bestFit) or (fit == bestFit and on > (bestOn or -1)) then best, bestOn, bestFit = b, on, fit end
    end
    if best then
      M.sugH:SetText("Your next bounty"); M.sugH:Show(); M.sugV:Show(); M.sugBtn:Show()
      local lvl = E.BountyLevels and E:BountyLevels(best.name)
      M.sugV:SetText(("|cfffacc6b%s|r%s\n%d Outlaws online in range%s"):format(best.name, lvl and ("  (Lv " .. lvl .. ")") or "", bestOn or 0,
        bestFit and "" or "\n|cff8f8a80Nothing on the board fits your level yet.|r"))
      local act = E.BountyActId and E:BountyActId(best.name)
      M.sugBtn:SetScript("OnClick", function()
        if act and GuildOS.OpenGroupComposer then GuildOS.OpenGroupComposer(act, "seek")
        else ChatFrame_OpenChat(("/g Riding out for %s! Need a crew of Outlaws, whisper me for an invite."):format(best.name)) end
      end)
    elseif #w.board > 0 then
      M.sugH:SetText("Your next bounty"); M.sugH:Show(); M.sugV:Show(); M.sugBtn:Hide()
      M.sugV:SetText("|cff66dd66Every bounty cleared this week. Nice work!|r")
    else
      M.sugH:Hide(); M.sugV:Hide(); M.sugBtn:Hide()
    end

    -- 2: Location of the Week in the Wanted page's words (Easy, Medium, Hard)
    if lotw then
      for i, t in ipairs({ "easy", "medium", "hard" }) do
        local sp = spots[t]
        local label = ({ "Easy", "Medium", "Hard" })[i]
        if sp then
          local mineF = false
          for _, n in ipairs(sp.finders or {}) do if n:lower() == main:lower() or n:lower() == me:lower() then mineF = true end end
          local nF = #(sp.finders or {})
          Wd.lotwTiers[i]:SetText(label .. ": " .. (mineF and "|cff66dd66you found it|r" or (nF > 0 and ("|cff66dd66found|r (" .. nF .. ")") or "open")))
        end
      end
    end

    -- 9, 20, 10: raids, the next event, and how loud the consumables are
    local raid, other = nextEvents()
    local lo = lockouts()
    local ln = L2.lockLines
    L2.rCols[4].head:SetText("Raids & Events")
    local raidSoon = raid and raid.when and (raid.when - Now()) < 6 * 3600
    if raid then
      local st = rsvpOf(raid)
      ln[1]:SetText("|cfffacc6b" .. (raid.title or "Raid") .. "|r")
      ln[2]:SetText(whenText(raid.when) .. "  " .. ((st == "yes" and "|cff66dd66signed up|r") or (st == "tentative" and "|cffffbb44tentative|r") or (st == "no" and "|cff8f8a80not going|r") or "|cffff6655not signed up|r"))
      M.raidBtn:SetShown(st ~= "yes"); M.raidBtn.label:SetText(st and "Change" or "Sign up")
    else
      ln[1]:SetText("|cff8f8a80No raid planned yet|r"); ln[2]:SetText(#lo > 0 and ("%s (%d/%d)"):format(lo[1].name, lo[1].progress, lo[1].total) or "")
      M.raidBtn:Hide()
    end
    if other then
      local st = rsvpOf(other)
      ln[3]:SetText("Next: " .. (other.title or "Event"))
      ln[4]:SetText(whenText(other.when) .. (st == "yes" and "  |cff66dd66going|r" or ""))
    else
      ln[3]:SetText(""); ln[4]:SetText(raid and #lo > 0 and ("Saved: %s (%d/%d)"):format(lo[1].name, lo[1].progress, lo[1].total) or "")
    end
    local inRaid = IsInInstance and select(2, IsInInstance()) == "raid"
    if not (raidSoon or inRaid) then
      local c = consumables()
      if not c.flask then Wd.consFlask:SetText("Flask  |cff8f8a80none (not needed now)|r") end
      if not c.fed then Wd.consFed:SetText("Well Fed  |cff8f8a80none (not needed now)|r") end
    end

    -- 11: the enchants, named
    local g = gearReport()
    M.enchList = g.missing
    M.enchHit:SetShown(#g.missing > 0)
    if #g.missing > 0 then
      Wd.gearMiss:SetText("|cffff6655" .. #g.missing .. " missing enchant" .. (#g.missing == 1 and "" or "s") .. "|r  |cff8f8a80(hover)|r")
    end

    -- 12: the spec, its offspec, and a nudge when it has not been confirmed for two weeks
    local r = x.RecordOf(Me())
    local SPECS, labelOf = x.SPECS, x.labelOf
    if r and r.ms and SPECS[r.ms] then
      local old = r.u and (Now() - r.u) > 14 * DAY
      local os_ = r.os and SPECS[r.os] and labelOf(SPECS[r.os])
      Wd.specSub:SetText((r.u and ((old and "|cffffbb44" or "") .. "Confirmed " .. date("%m/%d", r.u) .. (old and ", still right?|r" or "")) or "")
        .. (os_ and ("  |cff8f8a80\194\183 Off: " .. os_ .. "|r") or ""))
      Wd.specSub:SetWordWrap(false); Wd.specSub:SetWidth(math.max(80, (L2.rCols[1].w or 200) - 52))
    end

    -- 13: the next rank's checklist (members only), 14: the way to the next Notoriety level
    local rn, ri = rankInfo()
    for _, l in ipairs(M.check) do l:SetText("") end
    if rn and ri ~= 0 and not isLeader then
      local nx = NEXT_RANK[rn]
      if rn == "Recruit" or (nx and nx[1] == "Outlaw") then
        local items = {}
        for _, it in ipairs(checklist()) do if it[1] ~= "Has OutlawOS" then items[#items + 1] = it end end
        for i, it in ipairs(items) do
          if M.check[i] then
            M.check[i]:SetText((it[2] == true and "|cff66dd66[x]|r " or (it[2] == false and "|cffff6655[ ]|r " or "|cff8f8a80[?]|r ")) .. it[1])
          end
        end
      end
    end
    if E and E.Notoriety and E.NotorietyLevel then
      local roster = E.Roster and E:Roster() or {}
      local lv = (main ~= me) and ((roster[main] or {}).level) or UnitLevel("player")
      local score = E:Notoriety(main, lv or 0)
      local lvl, _, nxt = E:NotorietyLevel(score)
      if nxt then
        local need = nxt - score
        local runs = math.ceil(need / 5)
        N.notNext:SetText(("%d to Level %d: %s  |cff8f8a80(about %d new-dungeon run%s or LotW finds)|r"):format(need, lvl + 1, E.TitleOf and E:TitleOf(lvl + 1) or "", runs, runs == 1 and "" or "s"))
      end
    end

    -- 15: the recent list with points, level-ups on one day as one line
    local items = {}
    local v2 = (E and E.NOTORIETY_V2_AT) or 0
    for _, e in ipairs(GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries or {}) do
      local d = e.data
      if e.type == "dungeon.clear" and type(d) == "table" and (e.subjectKey or ""):match("^([^-]+)") == me then
        local pts = 3
        if (e.at or 0) >= v2 then
          if d.onBoard then pts = pts + 1 end
          if (d.outlaws or 0) >= 5 then pts = pts + 1 end
        end
        items[#items + 1] = { at = e.at or 0, text = ("|cff66dd66+%d|r  %s%s"):format(pts, d.dungeonName or "Dungeon clear", d.onBoard and "  |cff8f8a80(bounty)|r" or "") }
      end
    end
    if E and E.LevelUps then
      local byDay = {}
      for _, ev in ipairs(E:LevelUps(30 * DAY)) do
        if ev.name == main or ev.name == me then
          local day = date("%Y-%m-%d", ev.ts or 0)
          local d = byDay[day]
          if not d then d = { at = ev.ts or 0, lo = ev.level or 0, hi = ev.level or 0, title = ev.title or "" }; byDay[day] = d
          else
            if (ev.level or 0) < d.lo then d.lo = ev.level end
            if (ev.level or 0) > d.hi then d.hi = ev.level; d.title = ev.title or d.title end
            if (ev.ts or 0) > d.at then d.at = ev.ts end
          end
        end
      end
      for _, d in pairs(byDay) do
        items[#items + 1] = { at = d.at, text = (d.lo == d.hi) and ("|cfffacc6bReached Level %d: %s|r"):format(d.hi, d.title)
          or ("|cfffacc6bReached Levels %d to %d: %s|r"):format(d.lo, d.hi, d.title) }
      end
    end
    table.sort(items, function(p, q) return p.at > q.at end)
    local n = N.feedN or 0
    if n >= 2 then
      for i, fs in ipairs(N.feed) do
        local it = items[i]
        if i <= n then fs:SetText(it and (("|cff8f8a80" .. date("%b %d", it.at) .. "|r  ") .. it.text) or (i == 1 and "|cff8f8a80Nothing yet: clear a dungeon to start the list.|r" or "")) end
      end
    end

    -- 16: the join date, in days
    local joined = GuildOS:MyEarliestJoin()
    if joined then
      local days = math.max(0, math.floor((Now() - joined) / DAY))
      Wd.seenV:SetText(date("%b ", joined) .. tonumber(date("%d", joined)) .. ", " .. date("%Y", joined) .. "  |cff8f8a80\194\183  " .. days .. " day" .. (days == 1 and "" or "s") .. " an Outlaw|r")
    end

    -- 17: alts by name
    local alts = x.MyAltList()
    if #alts > 0 then
      local roster = E and E.Roster and E:Roster() or {}
      local names = {}
      for i = 1, math.min(3, #alts) do
        local nm = x.firstName(alts[i])
        local m = roster[nm]
        names[#names + 1] = x.displayName(alts[i]) .. (m and ("  |cff8f8a80L" .. (m.level or 0) .. "|r") or "")
      end
      Wd.altsN:SetText(table.concat(names, "\n") .. (#alts > 3 and ("\n|cff8f8a80+" .. (#alts - 3) .. " more|r") or ""))
    end

    -- 4: what the role counts are
    local total, on = 0, 0
    if GetNumGuildMembers then local t0, o0 = GetNumGuildMembers(); total, on = t0 or 0, o0 or 0 end
    local set = 0
    for _, b in ipairs(Wd.roleBtns) do set = set + (tonumber((b.label:GetText() or ""):match("(%d+)$")) or 0) end
    M.rolesNote:SetText(("Counts who set a main spec: %d of %d online. Set yours under Your Spec."):format(set, on))
    L2.rolesH:SetText("Roles Online")

    -- 18: members see their own recruits; recruiters keep the stats
    local can = (GuildOS.CanRecruit and GuildOS:CanRecruit()) or false
    M.myRecH:SetShown(not can); M.myRecV:SetShown(not can)
    if not can then
      local nRec = (E and E.RecruitCount and E:RecruitCount(main)) or 0
      M.myRecV:SetText(nRec > 0 and ("You've sponsored %d recruit%s who made it in. Thank you!"):format(nRec, nRec == 1 and "" or "s")
        or "Bring a friend: sponsor a recruit and it counts toward your Notoriety once they're approved.")
    end

    -- 19: professions
    local pr = professions()
    M.profH:SetText("Professions")
    local parts = {}
    for i = 1, math.min(4, #pr) do parts[#parts + 1] = ("%s %d/%d"):format(pr[i].name, pr[i].rank, pr[i].max) end
    M.profV:SetText(#parts > 0 and table.concat(parts, "  \194\183  ") or "|cff8f8a80None learned yet|r")
  end

  return { layout = layout, paint = paint }
end

function MySpecs.BuildArtPage(panel, x)
  local Art = GuildOS.Art
  local IVORY, GOLD, SOFT, CREAM = { 0.93, 0.90, 0.83 }, { 0.98, 0.80, 0.42 }, { 0.66, 0.63, 0.57 }, { 0.98, 0.94, 0.85 }
  local SPECS, labelOf, RecordOf = x.SPECS, x.labelOf, x.RecordOf
  local function T(p, size, col, kind, justify)
    local f = p:CreateFontString(nil, "OVERLAY")
    if kind then Art.SetSerif(f, size, "", kind) else Art.RefFont(f, size) end
    if col then f:SetTextColor(col[1], col[2], col[3]) end
    f:SetJustifyH(justify or "LEFT"); f:SetWordWrap(false)
    f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.9)
    return f
  end
  local function btn(p, w, h, tex, label, size)
    local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
    b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
    b.label = T(b, size or 16, CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
    return b
  end
  local function tip(f, title, body)
    f:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
      if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    f:HookScript("OnLeave", function() GameTooltip:Hide() end)
  end
  local function bar(p, h)
    local b = CreateFrame("Frame", nil, p); b:SetHeight(h or 18)
    local tr = b:CreateTexture(nil, "BACKGROUND"); tr:SetColorTexture(0.06, 0.05, 0.04, 0.95); tr:SetAllPoints()
    for _, sd in ipairs({ "TOP", "BOTTOM" }) do
      local ln = b:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.8); ln:SetHeight(1)
      ln:SetPoint(sd .. "LEFT"); ln:SetPoint(sd .. "RIGHT")
    end
    for _, sd in ipairs({ "LEFT", "RIGHT" }) do
      local ln = b:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.8); ln:SetWidth(1)
      ln:SetPoint("TOP" .. sd); ln:SetPoint("BOTTOM" .. sd)
    end
    b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetTexture(Art.Tex("tv_bar")); b.fill:SetPoint("TOPLEFT", 1, -1); b.fill:SetPoint("BOTTOMLEFT", 1, 1)
    b.text = T(b, 14, CREAM, nil, "CENTER"); b.text:SetPoint("CENTER")
    function b:Set(frac, text)
      local w = (self:GetWidth() or 100) - 2
      self.fill:SetWidth(math.max(1, w * math.max(0, math.min(1, frac or 0))))
      self.text:SetText(text or "")
    end
    return b
  end
  local ACC = {}   -- rules and dividers that take the class colour
  local function card(title, iconTex)
    local f = Art.Ornate(panel, 28)
    f:SetFrameLevel(panel:GetFrameLevel() + 2)
    if title then
      local ic
      if iconTex then
        ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(iconTex); ic:SetSize(30, 30); ic:SetPoint("TOPLEFT", 16, -10)
      end
      local t = T(f, 22, CREAM, "serifBold"); t:SetPoint("TOPLEFT", iconTex and 54 or 18, -14); t:SetText(title)
      local ln = f:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.55); ln:SetHeight(1)
      ln:SetPoint("TOPLEFT", 14, -46); ln:SetPoint("TOPRIGHT", -14, -46)
      ln.accA = 0.6; ACC[#ACC + 1] = ln
    end
    return f
  end
  local function colHead(p, text, xFrac, y)
    local h = T(p, 18, CREAM); h:SetText(text)
    local ln = p:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.35); ln:SetHeight(1)
    return h, ln
  end
  local function vdiv(p)
    local d = p:CreateTexture(nil, "ARTWORK"); d:SetColorTexture(0.75, 0.58, 0.32, 0.35); d:SetWidth(1)
    d.accA = 0.4; ACC[#ACC + 1] = d
    return d
  end

  ---------------- The popup that holds Spec, Notoriety and On leave ----------------
  local POP_TITLE = { spec = "Main and Offspec", notoriety = "Notoriety", leave = "Time Away" }
  local pop = CreateFrame("Frame", "OutlawOSMyToonPopup", UIParent)
  pop:SetSize(1000, 700); pop:SetPoint("CENTER"); pop:SetFrameStrata("DIALOG"); pop:Hide()
  pop:SetMovable(true); pop:EnableMouse(true); pop:RegisterForDrag("LeftButton")
  pop:SetScript("OnDragStart", pop.StartMoving); pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
  pop:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSMyToonPopup") end
  -- Solid behind the frame, so the page underneath does not show through.
  local popBg = pop:CreateTexture(nil, "BACKGROUND"); popBg:SetColorTexture(0.02, 0.04, 0.07, 1); popBg:SetPoint("TOPLEFT", 6, -6); popBg:SetPoint("BOTTOMRIGHT", -6, 6)
  local popFrame = Art.Ornate(pop, 30); popFrame:SetAllPoints(); popFrame:SetFrameLevel(pop:GetFrameLevel())
  local popTitle = T(pop, 24, { 0.98, 0.86, 0.58 }, "serifBold"); popTitle:SetPoint("TOPLEFT", 22, -18)
  local popClose = CreateFrame("Button", nil, pop, "UIPanelCloseButton"); popClose:SetPoint("TOPRIGHT", -8, -8)
  local popBody = CreateFrame("Frame", nil, pop); popBody:SetPoint("TOPLEFT", 14, -56); popBody:SetPoint("BOTTOMRIGHT", -14, 14)
  local shownView
  pop:SetScript("OnHide", function() if shownView then shownView:Hide() end end)
  panel:HookScript("OnHide", function() pop:Hide() end)
  MySpecs.ArtPopup = function(name)
    local v = x.views[name]
    if not v then return end
    if shownView and shownView ~= v then shownView:Hide() end
    -- A view with its own header (Time Away) takes the whole frame; the others sit under the title.
    -- A view can ask for its own size (Notoriety is tall); the frame shrinks to fit a small screen.
    local pw, ph = v.popW or 1000, v.popH or 700
    pop:SetSize(pw, ph)
    local fit = 1
    pcall(function()
      local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
      if sw and sh and sw > 0 and sh > 0 then fit = math.min(1, (sw - 20) / pw, (sh - 20) / ph) end
    end)
    pop:SetScale(fit)
    popBody:ClearAllPoints(); popBody:SetPoint("BOTTOMRIGHT", -14, 14)
    popBody:SetPoint("TOPLEFT", 14, v.ownHeader and -14 or -56)
    popTitle:SetShown(not v.ownHeader)
    popClose:SetFrameLevel(popBody:GetFrameLevel() + 30)
    v:SetParent(popBody); v:ClearAllPoints(); v:SetAllPoints(popBody); v:Show()
    shownView = v
    popTitle:SetText(POP_TITLE[name] or "")
    pop:Show(); pop:Raise()
    for _, fn in ipairs(x.refreshers or {}) do pcall(fn) end
    if v.Paint then pcall(v.Paint) end
  end
  local function open(name) MySpecs.ArtPopup(name) end

  ---------------- Your alts (the window the alt count opens) ----------------
  -- rows: { name, level, spec, status, online, class } per alt. Same facts as the plain list, in the Outlaw look.
  local altsPop
  local function showAltsArt(rows)
    local function edgeBox(frame, al)
      local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, al or 0.92)
      for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
        if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
      end
    end
    local f = altsPop
    if not f then
      f = CreateFrame("Frame", "OutlawOSAltsPopup", UIParent)
      f:SetSize(800, 540); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
      f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
      f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
      if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSAltsPopup") end
      local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
      solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
      Art.Panel(f)
      local ring = f:CreateTexture(nil, "ARTWORK"); ring:SetTexture(Art.Tex("ev_medal_group")); ring:SetSize(96, 96); ring:SetPoint("TOPLEFT", 24, -14)
      f.title = T(f, 36, GOLD, "serifBold"); f.title:SetPoint("TOPLEFT", 136, -24)
      local sub = T(f, 17, CREAM, "serif"); sub:SetPoint("TOPLEFT", 136, -70); sub:SetWidth(560); sub:SetWordWrap(true); sub:SetJustifyV("TOP")
      sub:SetText("Characters linked to your main. Their current status and main spec are shown, if known.")
      local xb = CreateFrame("Button", nil, f); xb:SetSize(38, 38); xb:SetPoint("TOPRIGHT", -12, -12)
      local xt = xb:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
      local xh = xb:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
      xb:SetScript("OnClick", function() f:Hide() end)
      local well = CreateFrame("Frame", nil, f); well:SetPoint("TOPLEFT", 22, -126); well:SetPoint("BOTTOMRIGHT", -22, 84); edgeBox(well)
      f.well = well
      local close = btn(f, 170, 50, "ld_btn_dark", "Close", 22); close:SetPoint("BOTTOMRIGHT", -26, 22)
      close:SetScript("OnClick", function() f:Hide() end)
      f.rows = {}
      altsPop = f
    end
    f.title:SetText("Your alts (" .. #rows .. ")")
    for i = 1, math.max(#rows, #f.rows) do
      local r, d = f.rows[i], rows[i]
      if d and not r then
        r = CreateFrame("Frame", nil, f.well); r:SetHeight(64)
        r:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 70); r:SetPoint("TOPRIGHT", -8, -8 - (i - 1) * 70)
        local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.07, 0.10, 0.9)
        local fr = r:CreateTexture(nil, "BORDER"); fr:SetColorTexture(0.85, 0.66, 0.30, 0.9); fr:SetSize(54, 54); fr:SetPoint("LEFT", 8, 0)
        r.portrait = r:CreateTexture(nil, "ARTWORK"); r.portrait:SetSize(50, 50); r.portrait:SetPoint("CENTER", fr)
        r.name = T(r, 22, CREAM, "serifBold"); r.name:SetPoint("LEFT", 76, 0); r.name:SetWidth(250)
        for j, dx in ipairs({ 340, 420, 586 }) do
          local dv = r:CreateTexture(nil, "ARTWORK"); dv:SetColorTexture(0.85, 0.66, 0.30, 0.7); dv:SetSize(2, 36); dv:SetPoint("LEFT", dx - 14, 0)
        end
        r.level = T(r, 22, CREAM, "serifBold"); r.level:SetPoint("LEFT", 340, 0); r.level:SetWidth(66); r.level:SetJustifyH("CENTER")
        r.spec = T(r, 20, GOLD, "serif"); r.spec:SetPoint("LEFT", 426, 0); r.spec:SetWidth(150)
        r.status = T(r, 20, GOLD, "serif"); r.status:SetPoint("LEFT", 600, 0); r.status:SetWidth(150)
        f.rows[i] = r
      end
      if r then
        r:SetShown(d ~= nil)
        if d then
          r.name:SetText(d.name); r.level:SetText(d.level ~= "" and d.level or "-")
          r.spec:SetText(d.spec); r.status:SetText("(" .. d.status .. ")")
          if d.online then r.status:SetTextColor(0.45, 0.86, 0.45) else r.status:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
          local tc = d.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[tostring(d.class):upper()]
          if tc then
            r.portrait:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"); r.portrait:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
          else
            r.portrait:SetTexture(Art.Tex("raidglyph_person")); r.portrait:SetTexCoord(0, 1, 0, 1)
          end
        end
      end
    end
    f:Show(); f:Raise()
  end

  ---------------- Hero card ----------------
  local hero = card(nil)
  hero:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -8); hero:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -8); hero:SetHeight(196)
  local pfr = hero:CreateTexture(nil, "ARTWORK"); pfr:SetColorTexture(0.75, 0.58, 0.32, 1); pfr:SetSize(138, 138); pfr:SetPoint("LEFT", 22, 0)
  local portrait = hero:CreateTexture(nil, "ARTWORK", nil, 1); portrait:SetSize(132, 132); portrait:SetPoint("CENTER", pfr)
  -- Your live model, head and shoulders, in a slim gold frame over a dark well (the flat picture and the gold
  -- block behind it stay as the fallback where the model frame cannot be made).
  local bust
  do
    local ok, m = pcall(CreateFrame, "PlayerModel", nil, hero)
    if ok and m then
      local well = hero:CreateTexture(nil, "ARTWORK", nil, 1)
      well:SetColorTexture(0.02, 0.05, 0.09, 1); well:SetSize(134, 134); well:SetPoint("CENTER", pfr)
      local edges = {}
      for i, pt in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = hero:CreateTexture(nil, "ARTWORK", nil, 3)
        e:SetColorTexture(0.85, 0.66, 0.36, 1)
        e:SetPoint(pt[1], well, pt[1]); e:SetPoint(pt[2], well, pt[2])
        if pt[3] then e:SetHeight(2) else e:SetWidth(2) end
        edges[i] = e
      end
      m:SetSize(130, 130); m:SetPoint("CENTER", pfr)
      m:SetFrameLevel(hero:GetFrameLevel() + 2)
      m.well, m.edges = well, edges
      bust = m
      pfr:Hide(); portrait:Hide()
    end
  end
  local name = T(hero, 40, nil, "serifBold"); name:SetPoint("TOPLEFT", 186, -18)
  local crown = hero:CreateTexture(nil, "ARTWORK"); crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon"); crown:SetSize(20, 20)
  crown:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 2, -6)
  local rank = T(hero, 21, IVORY, "serif"); rank:SetPoint("LEFT", crown, "RIGHT", 8, 0)
  -- Marks profile styles (UI/MarksFX.lua): frame and its animation, backdrop, banner, name colour and glow,
  -- title, roster tag, line under the name, cheers and the collector badge.
  do
    local FX = GuildOS.MarksFX
    local tagFS = T(hero, 20, { 0.98, 0.86, 0.58 }, "serifBold")
    local lineFS = T(hero, 17, IVORY, "serif"); lineFS:SetPoint("TOPLEFT", crown, "BOTTOMLEFT", 0, -8)
    local set = FX and FX.New(hero, pfr, 130, 130, { fs = function(size, col) return T(hero, size, col, "serif") end })
    if set then
      set.cheers:SetPoint("TOPLEFT", lineFS, "BOTTOMLEFT", 0, -6)
      set.badgeTex:SetPoint("LEFT", rank, "RIGHT", 18, 0); set.badgeFS:SetPoint("LEFT", set.badgeTex, "RIGHT", 6, 0)
    end
    name.fx = { set = set, tag = tagFS, line = lineFS, title = set and set.title }
  end
  local stats = {}
  local STAT_DEF = { { "ld_k6", "Bounty Points\nthis week" }, { "wt_trophy", "Clears this week" }, { "ld_k6", "Bounty Points all time" }, { "wt_trophy", "Clears all time" } }
  for i, d in ipairs(STAT_DEF) do
    local ic = hero:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex(d[1])); ic:SetSize(32, 32)
    local v = T(hero, 28, CREAM)
    local l = T(hero, 16, IVORY); l:SetWordWrap(true); l:SetText(d[2])
    stats[i] = { icon = ic, value = v, label = l }
  end
  local seenL = T(hero, 17, IVORY); seenL:SetText("First seen in the guild:")
  local seenV = T(hero, 17, IVORY)
  local altsL = T(hero, 17, IVORY)
  local altsBtn = btn(hero, 70, 24, "ld_btn_dark", "View", 14)
  local leaveL = T(hero, 15, SOFT)
  local leaveBtn = btn(hero, 150, 28, "ld_btn_dark", "Request leave", 15)
  leaveBtn:SetScript("OnClick", function() open("leave") end)
  tip(leaveBtn, "Time away", "Tell the officers you will be away: a return date and a note. Always approved; you are not listed as inactive until then.")
  -- Discord and playtimes: the member says they joined the guild Discord (EKO:SetMyDiscord, synced to everyone,
  -- ticks the promotion checklist), and sets a time zone and usual playtimes the Member Details card shows.
  local discBtn = btn(hero, 124, 28, "ld_btn_dark", "Mark Discord", 14)
  local playBtn = btn(hero, 124, 28, "ld_btn_dark", "Playtimes", 14)
  local profL = T(hero, 15, SOFT)
  local refreshProfile
  discBtn:SetScript("OnClick", function()
    local E = eko()
    if not (E and E.SetMyDiscord and E.MyDiscord) then return end
    if E:MyDiscord() == true then
      E:SetMyDiscord(false)
      GuildOS:Print("Unmarked: you are shown as not in the Discord yet.")
    else
      E:SetMyDiscord(true)
      GuildOS:Print("Marked: you joined the Discord. Officers see it now. Once you're in, /register your character in Discord.")
    end
    if refreshProfile then refreshProfile() end
  end)
  tip(discBtn, "Discord", "Joined the guild Discord? Click to mark it. It updates your Discord mark for everyone, shows on your Member Details card and counts toward promotion. Click again to undo.")
  tip(playBtn, "Time zone and playtimes", "Set your time zone and when you usually play. The guild sees it on your Member Details card, which helps with groups and raid planning.")

  ---------------- The Time Zone and Playtimes popup ----------------
  local pt = CreateFrame("Frame", "OutlawOSPlaytimes", UIParent)
  pt:SetSize(600, 560); pt:SetPoint("CENTER"); pt:SetFrameStrata("DIALOG"); pt:Hide()
  pt:SetMovable(true); pt:EnableMouse(true); pt:RegisterForDrag("LeftButton")
  pt:SetScript("OnDragStart", pt.StartMoving); pt:SetScript("OnDragStop", pt.StopMovingOrSizing)
  pt:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSPlaytimes") end
  local ptBg = pt:CreateTexture(nil, "BACKGROUND"); ptBg:SetColorTexture(0.02, 0.04, 0.07, 1); ptBg:SetPoint("TOPLEFT", 6, -6); ptBg:SetPoint("BOTTOMRIGHT", -6, 6)
  local ptFrame = Art.Ornate(pt, 30); ptFrame:SetAllPoints(); ptFrame:SetFrameLevel(pt:GetFrameLevel())
  local ptTitle = T(pt, 24, { 0.98, 0.86, 0.58 }, "serifBold"); ptTitle:SetPoint("TOPLEFT", 24, -20); ptTitle:SetText("Time Zone & Playtimes")
  local ptClose = CreateFrame("Button", nil, pt, "UIPanelCloseButton"); ptClose:SetPoint("TOPRIGHT", -8, -8)
  panel:HookScript("OnHide", function() pt:Hide() end)
  local draft = { d = {}, s = {} }
  local ptBtns = { tz = {}, d = {}, s = {} }
  local function paint()
    for code, b in pairs(ptBtns.tz) do b.face:SetTexture(Art.Tex(draft.tz == code and "ld_btn_gold" or "ld_btn_dark")) end
    for code, b in pairs(ptBtns.d) do b.face:SetTexture(Art.Tex(draft.d[code] and "ld_btn_gold" or "ld_btn_dark")) end
    for code, b in pairs(ptBtns.s) do b.face:SetTexture(Art.Tex(draft.s[code] and "ld_btn_gold" or "ld_btn_dark")) end
  end
  local function head(text, y)
    local h = T(pt, 17, CREAM); h:SetPoint("TOPLEFT", 26, y); h:SetText(text)
    return h
  end
  local E0 = eko()
  local y = -62
  local tzHead = head("Time zone", y)
  local tzHint = T(pt, 13, SOFT); tzHint:SetPoint("LEFT", tzHead, "RIGHT", 10, 0)
  y = y - 26
  for i, z in ipairs((E0 and E0.TIMEZONES) or {}) do
    local b = btn(pt, 130, 28, "ld_btn_dark", z[2], 13)
    b:SetPoint("TOPLEFT", 26 + ((i - 1) % 4) * 138, y - math.floor((i - 1) / 4) * 34)
    b:SetScript("OnClick", function() draft.tz = (draft.tz ~= z[1]) and z[1] or nil; paint() end)
    ptBtns.tz[z[1]] = b
  end
  y = y - 4 * 34 - 12
  head("Days I usually play", y); y = y - 26
  for i, z in ipairs((E0 and E0.PLAY_DAYS) or {}) do
    local b = btn(pt, 130, 28, "ld_btn_dark", z[2], 13); b:SetPoint("TOPLEFT", 26 + (i - 1) * 138, y)
    b:SetScript("OnClick", function() draft.d[z[1]] = not draft.d[z[1]] or nil; paint() end)
    ptBtns.d[z[1]] = b
  end
  y = y - 34 - 12
  head("Usual times (your local time)", y); y = y - 26
  for i, z in ipairs((E0 and E0.PLAY_SLOTS) or {}) do
    local b = btn(pt, 130, 28, "ld_btn_dark", z[2], 13); b:SetPoint("TOPLEFT", 26 + (i - 1) * 138, y)
    b:SetScript("OnClick", function() draft.s[z[1]] = not draft.s[z[1]] or nil; paint() end)
    ptBtns.s[z[1]] = b
  end
  y = y - 34 - 12
  head("Note (optional)", y); y = y - 26
  local noteBox = CreateFrame("EditBox", nil, pt, "InputBoxTemplate")
  noteBox:SetSize(540, 28); noteBox:SetPoint("TOPLEFT", 32, y); noteBox:SetAutoFocus(false)
  noteBox:SetMaxLetters((E0 and E0.PLAY_NOTE_MAX) or 60)
  noteBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  noteBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  local noteHint = T(pt, 13, SOFT); noteHint:SetPoint("TOPLEFT", noteBox, "BOTTOMLEFT", -4, -4)
  noteHint:SetText("e.g. \"Usually on after 9pm\" or \"Can raid any night but Tuesday\"")
  local saveBtn = btn(pt, 150, 34, "ld_btn_gold", "Save", 16); saveBtn:SetPoint("BOTTOMRIGHT", -24, 22)
  local clearBtn = btn(pt, 150, 34, "ld_btn_dark", "Clear", 16); clearBtn:SetPoint("RIGHT", saveBtn, "LEFT", -10, 0)
  saveBtn:SetScript("OnClick", function()
    local E = eko()
    if not (E and E.SetMyPlay) then return end
    draft.note = noteBox:GetText()
    E:SetMyPlay(draft)
    GuildOS:Print("Saved your time zone and playtimes. The guild sees them on your Member Details card.")
    pt:Hide()
    if refreshProfile then refreshProfile() end
  end)
  clearBtn:SetScript("OnClick", function()
    draft = { d = {}, s = {} }
    noteBox:SetText("")
    paint()
  end)
  local function openPlaytimes()
    local E = eko()
    local cur = E and E.MyPlay and E:MyPlay()
    draft = { d = {}, s = {} }
    if type(cur) == "table" then
      draft.tz = cur.tz
      for k in pairs(cur.d or {}) do draft.d[k] = true end
      for k in pairs(cur.s or {}) do draft.s[k] = true end
    end
    local guess = E and E.GuessTimezone and E.GuessTimezone()
    if not draft.tz and guess and guess ~= "OTH" then draft.tz = guess end
    tzHint:SetText(guess and guess ~= "OTH" and ("Your clock says " .. (E.TimezoneName(guess) or guess)) or "")
    noteBox:SetText((type(cur) == "table" and cur.note) or "")
    paint()
    pt:Show(); pt:Raise()
  end
  playBtn:SetScript("OnClick", openPlaytimes)
  refreshProfile = function()
    local E = eko()
    if not E then return end
    local on = E.MyDiscord and E:MyDiscord()
    discBtn.label:SetText(on == true and "|cff5fd35fDiscord: Joined|r" or "Mark Discord")
    local rec = E.MyPlay and E:MyPlay()
    local tz = type(rec) == "table" and E.TimezoneName and E.TimezoneName(rec.tz)
    local txt = type(rec) == "table" and E.PlayText and E.PlayText(rec) or ""
    if tz or txt ~= "" then
      profL:SetText((tz and (tz .. " time") or "") .. ((tz and txt ~= "") and " \226\128\162 " or "") .. txt)
    else
      profL:SetText("Set your time zone and playtimes")
    end
  end
  local hdiv = vdiv(hero)
  local notTitle = T(hero, 19, IVORY)
  local notBar = bar(hero, 22)
  if GuildOS.ToonFlair and GuildOS.ToonFlair.Sheen then pcall(GuildOS.ToonFlair.Sheen, notBar) end
  local bountyL = T(hero, 19, IVORY); bountyL:SetText("This week's bounties:")
  local bountyV = T(hero, 17, IVORY)
  local howBtn = btn(hero, 168, 32, "ld_btn_dark", "How it works", 17)
  howBtn:SetScript("OnClick", function() open("notoriety") end)
  tip(howBtn, "Notoriety", "How every point is earned, the ladder of levels, and the guild's top ten.")
  -- Keepsakes Collection: swaps the four cards below for the keepsake shelves (UI/KeepsakesPanel.lua)
  local colBtn = btn(hero, 220, 30, "ld_btn_gold", "Keepsakes Collection", 16)
  colBtn:SetPoint("LEFT", rank, "RIGHT", 28, 0)   -- beside the rank line: the bounties line under Notoriety needs its room
  tip(colBtn, "Keepsakes Collection", "Keepsakes you earned at guild events. Shift-click one to show it off in chat.")
  -- Customize Profile: opens the Marks Style tab with only the things you own
  local custBtn = btn(hero, 170, 30, "ld_btn_dark", "Customize Profile", 15)
  custBtn:SetScript("OnClick", function()
    local P = GuildOS.MarksPanel
    if P and P.OpenCustomize then GuildOS:SafeCall(function() P:OpenCustomize() end) else GuildOS:Print("The Marks window is not ready yet.") end
  end)
  tip(custBtn, "Customize Profile", "Change what you wear on your profile: effects, colours, titles, mascot and the rest. Shows only what you own.")

  ---------------- Readiness and Standing ----------------
  local ready = card("Readiness", "Interface\\Icons\\INV_Helmet_03")
  local stand = card("Standing", "Interface\\Icons\\INV_Shield_06")
  local weekC = card("This Week", "Interface\\Icons\\INV_Misc_Note_01")
  local guildC = card("Alts and Guild", "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend")

  -- Readiness columns
  local rCols = {}
  for i, t in ipairs({ "Your Spec", "Gear Check", "Consumables", "Raid Lockouts" }) do
    local h = T(ready, 18, CREAM); h:SetText(t)
    rCols[i] = { head = h, div = i > 1 and vdiv(ready) or nil }
  end
  local specIcon = ready:CreateTexture(nil, "ARTWORK"); specIcon:SetSize(42, 42); specIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local specName = T(ready, 21, CREAM, "serifBold")
  local specSub = T(ready, 14, IVORY)
  local useBtn = btn(ready, 176, 30, "ld_btn_dark", "Use current spec", 15)
  local changeBtn = btn(ready, 110, 30, "ld_btn_dark", "Change...", 15)
  changeBtn:SetScript("OnClick", function() open("spec") end)
  tip(changeBtn, "Main and offspec", "Pick your main and offspec, undo a change, or copy them to your alts.")
  local specHist = T(ready, 14, SOFT)
  local gearIlvl = T(ready, 24, CREAM, "serifBold")
  local gearMiss = T(ready, 15, IVORY); gearMiss:SetWordWrap(true)
  local gearSock = T(ready, 15, IVORY)
  local consFlask = T(ready, 16, IVORY)
  local consFed = T(ready, 16, IVORY)
  local consBags = T(ready, 15, IVORY)
  local lockLines = {}
  for i = 1, 4 do lockLines[i] = T(ready, 15, IVORY) end

  -- Standing columns
  local sCols = {}
  for i, t in ipairs({ "Your Rank", "Guild Renown" }) do
    local h = T(stand, 18, CREAM); h:SetText(t)
    sCols[i] = { head = h, div = i > 1 and vdiv(stand) or nil }
  end
  local rankName = T(stand, 17, CREAM)
  local rankDesc = T(stand, 15, IVORY); rankDesc:SetWordWrap(true)
  local renLevel = T(stand, 17, CREAM)
  local renClose = T(stand, 15, IVORY); renClose:SetWordWrap(true)
  local renBar = bar(stand, 16)

  -- This week columns
  local wCols = {}
  for i, t in ipairs({ "Bounty Board", "Raffle", "Location of the Week" }) do
    local h = T(weekC, 18, CREAM); h:SetText(t)
    wCols[i] = { head = h, div = i > 1 and vdiv(weekC) or nil }
  end
  local skulls = {}
  for i = 1, 6 do
    local ic = weekC:CreateTexture(nil, "ARTWORK"); ic:SetTexture("Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"); ic:SetSize(22, 22)
    local ck = weekC:CreateTexture(nil, "OVERLAY"); ck:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); ck:SetSize(18, 18); ck:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 6, -4)
    local nm = T(weekC, 16, IVORY)
    skulls[i] = { icon = ic, check = ck, name = nm }
  end
  local boardRule = T(weekC, 14, SOFT)
  local rafLines = {}
  for i = 1, 4 do rafLines[i] = T(weekC, 16, IVORY) end
  local lotwTheme = T(weekC, 17, CREAM)
  local lotwTiers = {}
  for i = 1, 3 do lotwTiers[i] = T(weekC, 16, IVORY) end
  local lotwNext = T(weekC, 16, IVORY); lotwNext:SetWordWrap(true)
  local chest = weekC:CreateTexture(nil, "ARTWORK"); chest:SetTexture("Interface\\Icons\\INV_Box_02"); chest:SetSize(48, 48)

  -- Alts and guild
  local gCols = {}
  local altsH = T(guildC, 18, CREAM); altsH:SetText("Your Alts")
  local altsN = T(guildC, 17, IVORY)
  local altsView = btn(guildC, 80, 26, "ld_btn_dark", "View", 14)
  local rolesH = T(guildC, 18, CREAM); rolesH:SetText("Guild Roles (Online)")
  local roleBtns = {}
  for i, role in ipairs({ "T", "H", "D" }) do
    local b = btn(guildC, 120, 30, "ld_btn_dark", "", 15)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(ROLE_ICON_ART[role]); b.icon:SetSize(20, 20); b.icon:SetPoint("LEFT", 8, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.label:ClearAllPoints(); b.label:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.role = role
    roleBtns[i] = b
  end
  local recH = T(guildC, 18, CREAM); recH:SetText("Recruiting Stats")
  local recV = T(guildC, 16, IVORY); recV:SetWordWrap(true)
  local recBtn = btn(guildC, 80, 26, "ld_btn_dark", "View", 14)
  recBtn:SetScript("OnClick", function() UI:OpenWindow("recruitment", "claim") end)
  tip(recBtn, "Unclaimed recruits", "Recruitment > Unclaimed recruits.")
  local gDiv = vdiv(guildC)
  local gRule = guildC:CreateTexture(nil, "ARTWORK"); gRule:SetColorTexture(0.75, 0.58, 0.32, 0.35); gRule:SetHeight(1)

  ---------------- Additions: gear strip, consumable icons, tooltips, Notoriety next level, raffle history, recent Notoriety ----------------
  local N = { slots = {}, hv = {}, tips = {}, feed = {}, GOLD = GOLD }
  local SLOT_IDS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17 }
  for i, id in ipairs(SLOT_IDS) do
    local b = CreateFrame("Button", nil, ready); b:SetSize(24, 24); b.slot = id
    b.bd = b:CreateTexture(nil, "BACKGROUND"); b.bd:SetAllPoints(); b.bd:SetColorTexture(0.3, 0.3, 0.3, 1)
    b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetPoint("TOPLEFT", 1, -1); b.ic:SetPoint("BOTTOMRIGHT", -1, 1); b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.flag = b:CreateTexture(nil, "OVERLAY"); b.flag:SetSize(8, 8); b.flag:SetPoint("TOPRIGHT", 2, 2); b.flag:SetColorTexture(1, 0.25, 0.2, 1)
    b.gem = b:CreateTexture(nil, "OVERLAY"); b.gem:SetSize(8, 8); b.gem:SetPoint("BOTTOMRIGHT", 2, -2); b.gem:SetColorTexture(0.3, 0.8, 1, 1)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GetInventoryItemLink("player", self.slot) then GameTooltip:SetInventoryItem("player", self.slot)
      else
        GameTooltip:SetText((GuildOS.SlotNames and GuildOS.SlotNames[self.slot]) or ("Slot " .. self.slot), 1, 1, 1)
        GameTooltip:AddLine("Nothing equipped", 1, 0.4, 0.3)
      end
      if self.noEnchant then GameTooltip:AddLine("Missing an enchant", 1, 0.4, 0.3) end
      if self.emptyGems then GameTooltip:AddLine(self.emptyGems .. " empty socket" .. (self.emptyGems == 1 and "" or "s"), 0.4, 0.8, 1) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    N.slots[i] = b
  end
  N.ilvlSub = T(ready, 13, SOFT)
  N.fIcon = ready:CreateTexture(nil, "ARTWORK"); N.fIcon:SetSize(24, 24); N.fIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  N.dIcon = ready:CreateTexture(nil, "ARTWORK"); N.dIcon:SetSize(24, 24); N.dIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  N.notNext = T(hero, 14, SOFT)
  N.altOf = T(hero, 16, SOFT)
  N.raf5 = T(weekC, 15, IVORY); N.raf6 = T(weekC, 15, IVORY)
  N.feedRule = guildC:CreateTexture(nil, "ARTWORK"); N.feedRule:SetColorTexture(0.75, 0.58, 0.32, 0.35); N.feedRule:SetHeight(1)
  N.feedH = T(guildC, 18, CREAM); N.feedH:SetText("Recent Notoriety")
  for i = 1, 6 do N.feed[i] = T(guildC, 15, IVORY) end
  local function hover(par, key)
    local f = CreateFrame("Frame", nil, par); f:EnableMouse(true); f:SetFrameLevel(par:GetFrameLevel() + 6)
    f:SetScript("OnEnter", function(self)
      local t = N.tips[key]
      if not t then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(t[1], 1, 0.82, 0.2); GameTooltip:AddLine(t[2], 1, 1, 1, true); GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    N.hv[key] = f
  end
  for i = 1, 4 do hover(hero, "stat" .. i) end
  hover(hero, "notor"); hover(hero, "bounty"); hover(ready, "ilvl"); hover(ready, "cons"); hover(weekC, "raf"); hover(weekC, "lotw"); hover(stand, "renown")
  N.tips.stat1 = { "Bounty Points this week", "A dungeon on this week's Bounty Board cleared with 3 or more Outlaws earns 1 point, or 2 with a full party of Outlaws. The week turns over with the new board." }
  N.tips.stat2 = { "Clears this week", "Every dungeon clear OutlawOS logged for you since the week began, on the Bounty Board or not." }
  N.tips.stat3 = { "Bounty Points all time", "Your total Bounty Board points, including the history from the old tracker." }
  N.tips.stat4 = { "Clears all time", "Every dungeon clear logged for you, including the old tracker's history." }
  N.tips.bounty = { "This week's bounties", "The dungeons on this week's Bounty Board that you have cleared. A bright skull is done; a grey one is still open." }
  N.tips.cons = { "Consumables", "Flask and Well Fed come from your active buffs, with the time left (amber under 10 minutes). The counts are the flasks and potions in your bags." }
  N.tips.raf = { "Raffle", "Your entries come from this week's Bounty Board clears. Prize chance is your chance of winning any place still to draw (more entries, better odds). Leadership isn't in the draw. More Outlaws entering unlocks more prize places." }
  N.tips.lotw = { "Location of the Week", "Easy, Medium and Hard riddles. 'found (n)' is how many Outlaws have found that spot; a place you found says so." }
  N.tips.renown = { "Guild Renown", "Points from guild achievements. The bar shows the achievement closest to done." }

  ---------------- Layout ----------------
  -- The widgets the layout places, in one table (the same 60-upvalue limit).
  local L2 = { hero = hero, stats = stats, seenL = seenL, seenV = seenV, altsL = altsL, altsBtn = altsBtn, leaveBtn = leaveBtn, leaveL = leaveL, hdiv = hdiv, notTitle = notTitle, notBar = notBar, bountyL = bountyL, bountyV = bountyV, howBtn = howBtn, colBtn = colBtn, ready = ready, stand = stand, weekC = weekC, guildC = guildC, rCols = rCols, specIcon = specIcon, specName = specName, specSub = specSub, useBtn = useBtn, changeBtn = changeBtn, specHist = specHist, gearIlvl = gearIlvl, gearMiss = gearMiss, gearSock = gearSock, consFlask = consFlask, consFed = consFed, consBags = consBags, lockLines = lockLines, sCols = sCols, rankName = rankName, rankDesc = rankDesc, renLevel = renLevel, renClose = renClose, renBar = renBar, wCols = wCols, skulls = skulls, boardRule = boardRule, rafLines = rafLines, lotwTheme = lotwTheme, lotwTiers = lotwTiers, lotwNext = lotwNext, chest = chest, altsH = altsH, altsN = altsN, altsView = altsView, gDiv = gDiv, rolesH = rolesH, roleBtns = roleBtns, gRule = gRule, recH = recH, recV = recV, recBtn = recBtn }
  local function layout()
    local W = panel:GetWidth() or 1600
    local H = panel:GetHeight() or 900
    local hw = W - 24
    -- L2.hero
    local sx = 186
    local statW = math.floor((hw * 0.56 - sx) / 4)
    for i, st in ipairs(L2.stats) do
      local x0 = sx + (i - 1) * statW
      st.icon:ClearAllPoints(); st.icon:SetPoint("TOPLEFT", L2.hero, "TOPLEFT", x0, -104)
      st.value:ClearAllPoints(); st.value:SetPoint("LEFT", st.icon, "RIGHT", 8, 0)
      st.label:ClearAllPoints(); st.label:SetPoint("TOPLEFT", st.icon, "TOPRIGHT", 8, -30); st.label:SetWidth(statW - 50)
    end
    local mx = math.floor(hw * 0.57)
    L2.seenL:ClearAllPoints(); L2.seenL:SetPoint("TOPLEFT", L2.hero, "TOPLEFT", mx, -26)
    L2.seenV:ClearAllPoints(); L2.seenV:SetPoint("TOPLEFT", L2.seenL, "BOTTOMLEFT", 0, -6)
    -- The alts line lives in the Alts and Guild panel; the header no longer repeats it.
    L2.altsL:ClearAllPoints(); L2.altsL:SetPoint("TOPLEFT", L2.seenV, "BOTTOMLEFT", 0, 0)
    L2.altsBtn:ClearAllPoints(); L2.altsBtn:SetPoint("LEFT", L2.altsL, "RIGHT", 12, 0)
    L2.leaveBtn:ClearAllPoints(); L2.leaveBtn:SetPoint("TOPLEFT", L2.seenV, "BOTTOMLEFT", 0, -18)
    L2.leaveL:ClearAllPoints(); L2.leaveL:SetPoint("LEFT", L2.leaveBtn, "RIGHT", 10, 0); L2.leaveL:SetWidth(math.max(60, hw * 0.71 - mx - 170))
    discBtn:ClearAllPoints(); discBtn:SetPoint("TOPLEFT", L2.leaveBtn, "BOTTOMLEFT", 0, -10)
    playBtn:ClearAllPoints(); playBtn:SetPoint("LEFT", discBtn, "RIGHT", 8, 0)
    profL:ClearAllPoints(); profL:SetPoint("TOPLEFT", discBtn, "BOTTOMLEFT", 2, -6); profL:SetWidth(math.max(120, hw * 0.71 - mx - 4))
    local rx = math.floor(hw * 0.72)
    L2.hdiv:ClearAllPoints(); L2.hdiv:SetPoint("TOPLEFT", L2.hero, "TOPLEFT", rx - 18, -22); L2.hdiv:SetHeight(150)
    L2.notTitle:ClearAllPoints(); L2.notTitle:SetPoint("TOPLEFT", L2.hero, "TOPLEFT", rx, -24); L2.notTitle:SetWidth(hw - rx - 20)
    L2.notBar:ClearAllPoints(); L2.notBar:SetPoint("TOPLEFT", L2.notTitle, "BOTTOMLEFT", 0, -12); L2.notBar:SetWidth(hw - rx - 30)
    L2.bountyL:ClearAllPoints(); L2.bountyL:SetPoint("TOPLEFT", L2.notBar, "BOTTOMLEFT", 0, -18)
    L2.bountyV:ClearAllPoints(); L2.bountyV:SetPoint("TOPLEFT", L2.bountyL, "BOTTOMLEFT", 0, -8)
    L2.howBtn:ClearAllPoints(); L2.howBtn:SetPoint("BOTTOMRIGHT", L2.hero, "BOTTOMRIGHT", -20, 18)
    custBtn:ClearAllPoints(); custBtn:SetPoint("RIGHT", L2.howBtn, "LEFT", -10, 0)
    if GuildOS.Keepsakes and not L2.colWired then
      L2.colWired = true
      L2.colBtn:SetScript("OnClick", function() GuildOS:SafeCall(function() GuildOS.Keepsakes:ToggleInMyToon(panel, L2) end) end)
      local okC, nC = pcall(GuildOS.Keepsakes.Count, GuildOS.Keepsakes)
      if okC and nC then L2.colBtn.label:SetText("Keepsakes Collection (" .. nC .. ")") end
    end

    -- rows
    local leftW = math.floor((W - 36) * 0.565)
    local rowH = 252
    L2.ready:ClearAllPoints(); L2.ready:SetPoint("TOPLEFT", L2.hero, "BOTTOMLEFT", 0, -10); L2.ready:SetSize(leftW, rowH)
    L2.stand:ClearAllPoints(); L2.stand:SetPoint("TOPLEFT", L2.ready, "TOPRIGHT", 12, 0); L2.stand:SetPoint("TOPRIGHT", L2.hero, "BOTTOMRIGHT", 0, -10); L2.stand:SetHeight(rowH)
    L2.weekC:ClearAllPoints(); L2.weekC:SetPoint("TOPLEFT", L2.ready, "BOTTOMLEFT", 0, -10); L2.weekC:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 10); L2.weekC:SetWidth(leftW)
    L2.guildC:ClearAllPoints(); L2.guildC:SetPoint("TOPLEFT", L2.weekC, "TOPRIGHT", 12, 0); L2.guildC:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)

    -- readiness columns: spec gets the most room
    local fr = { 0, 0.33, 0.56, 0.77 }
    local rw = leftW - 36
    for i, c in ipairs(L2.rCols) do
      local x0 = 20 + math.floor(rw * fr[i])
      c.head:ClearAllPoints(); c.head:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", x0, -58)
      c.x = x0; c.w = math.floor(rw * ((fr[i + 1] or 1) - fr[i])) - 16
      if c.div then c.div:ClearAllPoints(); c.div:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", x0 - 10, -58); c.div:SetHeight(176) end
    end
    local c1 = L2.rCols[1]
    L2.specIcon:ClearAllPoints(); L2.specIcon:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c1.x, -92)
    L2.specName:ClearAllPoints(); L2.specName:SetPoint("TOPLEFT", L2.specIcon, "TOPRIGHT", 10, -2); L2.specName:SetWidth(c1.w - 52)
    L2.specSub:ClearAllPoints(); L2.specSub:SetPoint("TOPLEFT", L2.specName, "BOTTOMLEFT", 0, -4)
    L2.useBtn:ClearAllPoints(); L2.useBtn:SetPoint("TOPLEFT", L2.specIcon, "BOTTOMLEFT", 0, -10)
    L2.changeBtn:ClearAllPoints(); L2.changeBtn:SetPoint("LEFT", L2.useBtn, "RIGHT", 6, 0)
    L2.specHist:ClearAllPoints(); L2.specHist:SetPoint("TOPLEFT", L2.useBtn, "BOTTOMLEFT", 0, -8); L2.specHist:SetWidth(c1.w)
    local c2 = L2.rCols[2]
    L2.gearIlvl:ClearAllPoints(); L2.gearIlvl:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c2.x, -88)
    L2.gearMiss:ClearAllPoints(); L2.gearMiss:SetPoint("TOPLEFT", L2.gearIlvl, "BOTTOMLEFT", 0, -8); L2.gearMiss:SetWidth(c2.w)
    L2.gearSock:ClearAllPoints(); L2.gearSock:SetPoint("TOPLEFT", L2.gearMiss, "BOTTOMLEFT", 0, -4)
    local c3 = L2.rCols[3]
    L2.consFlask:ClearAllPoints(); L2.consFlask:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c3.x, -92)
    L2.consFed:ClearAllPoints(); L2.consFed:SetPoint("TOPLEFT", L2.consFlask, "BOTTOMLEFT", 0, -10)
    L2.consBags:ClearAllPoints(); L2.consBags:SetPoint("TOPLEFT", L2.consFed, "BOTTOMLEFT", 0, -16)
    local c4 = L2.rCols[4]
    for i, l in ipairs(L2.lockLines) do
      l:ClearAllPoints(); l:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c4.x, -92 - (i - 1) * 24); l:SetWidth(c4.w)
    end

    -- standing columns
    local sw = (W - 36 - leftW) - 36
    local fs = { 0, 0.45 }
    for i, c in ipairs(L2.sCols) do
      local x0 = 20 + math.floor(sw * fs[i])
      c.head:ClearAllPoints(); c.head:SetPoint("TOPLEFT", L2.stand, "TOPLEFT", x0, -58)
      c.x = x0; c.w = math.floor(sw * ((fs[i + 1] or 1) - fs[i])) - 16
      if c.div then c.div:ClearAllPoints(); c.div:SetPoint("TOPLEFT", L2.stand, "TOPLEFT", x0 - 10, -58); c.div:SetHeight(140) end
    end
    L2.rankName:ClearAllPoints(); L2.rankName:SetPoint("TOPLEFT", L2.stand, "TOPLEFT", L2.sCols[1].x, -92); L2.rankName:SetWidth(L2.sCols[1].w)
    L2.rankDesc:ClearAllPoints(); L2.rankDesc:SetPoint("TOPLEFT", L2.rankName, "BOTTOMLEFT", 0, -6); L2.rankDesc:SetWidth(L2.sCols[1].w)
    L2.renLevel:ClearAllPoints(); L2.renLevel:SetPoint("TOPLEFT", L2.stand, "TOPLEFT", L2.sCols[2].x, -92)
    L2.renClose:ClearAllPoints(); L2.renClose:SetPoint("TOPLEFT", L2.renLevel, "BOTTOMLEFT", 0, -10); L2.renClose:SetWidth(L2.sCols[2].w)
    L2.renBar:ClearAllPoints(); L2.renBar:SetPoint("TOPLEFT", L2.renClose, "BOTTOMLEFT", 0, -10); L2.renBar:SetWidth(L2.sCols[2].w)

    -- this week columns
    local ww = leftW - 36
    local fw = { 0, 0.40, 0.66 }
    for i, c in ipairs(L2.wCols) do
      local x0 = 20 + math.floor(ww * fw[i])
      c.head:ClearAllPoints(); c.head:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", x0, -58)
      c.x = x0; c.w = math.floor(ww * ((fw[i + 1] or 1) - fw[i])) - 16
      if c.div then c.div:ClearAllPoints(); c.div:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", x0 - 10, -58); c.div:SetPoint("BOTTOMLEFT", L2.weekC, "BOTTOMLEFT", x0 - 10, 20) end
    end
    for i, sk in ipairs(L2.skulls) do
      sk.icon:ClearAllPoints(); sk.icon:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", L2.wCols[1].x, -92 - (i - 1) * 30)
      sk.name:ClearAllPoints(); sk.name:SetPoint("LEFT", sk.icon, "RIGHT", 12, 0); sk.name:SetWidth(L2.wCols[1].w - 40)
    end
    L2.boardRule:ClearAllPoints(); L2.boardRule:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", L2.wCols[1].x, -92 - 6 * 30 - 6); L2.boardRule:SetWidth(L2.wCols[1].w)
    for i, l in ipairs(L2.rafLines) do
      l:ClearAllPoints(); l:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", L2.wCols[2].x, -92 - (i - 1) * 26); l:SetWidth(L2.wCols[2].w)
    end
    L2.lotwTheme:ClearAllPoints(); L2.lotwTheme:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", L2.wCols[3].x, -92); L2.lotwTheme:SetWidth(L2.wCols[3].w)
    for i, l in ipairs(L2.lotwTiers) do
      l:ClearAllPoints(); l:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", L2.wCols[3].x, -128 - (i - 1) * 26); l:SetWidth(L2.wCols[3].w)
    end
    L2.lotwNext:ClearAllPoints(); L2.lotwNext:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", L2.wCols[3].x, -214); L2.lotwNext:SetWidth(L2.wCols[3].w - 56)
    L2.chest:ClearAllPoints(); L2.chest:SetPoint("TOPRIGHT", L2.weekC, "TOPLEFT", L2.wCols[3].x + L2.wCols[3].w, -214)

    -- alts and guild
    local gw = (W - 36 - leftW) - 36
    L2.altsH:ClearAllPoints(); L2.altsH:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", 20, -58)
    L2.altsN:ClearAllPoints(); L2.altsN:SetPoint("TOPLEFT", L2.altsH, "BOTTOMLEFT", 0, -12)
    L2.altsView:ClearAllPoints(); L2.altsView:SetPoint("TOPLEFT", L2.altsN, "BOTTOMLEFT", 0, -10)
    local gx = 20 + math.floor(gw * 0.30)
    L2.gDiv:ClearAllPoints(); L2.gDiv:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", gx - 10, -58); L2.gDiv:SetHeight(110)
    L2.rolesH:ClearAllPoints(); L2.rolesH:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", gx, -58)
    local bw = math.floor((gw - gx + 20 - 16) / 3)
    for i, b in ipairs(L2.roleBtns) do
      b:SetWidth(bw); b:ClearAllPoints(); b:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", gx + (i - 1) * (bw + 8), -92)
    end
    L2.gRule:ClearAllPoints(); L2.gRule:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", 16, -180); L2.gRule:SetPoint("TOPRIGHT", L2.guildC, "TOPRIGHT", -16, -180)
    L2.recH:ClearAllPoints(); L2.recH:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", 20, -194)
    L2.recV:ClearAllPoints(); L2.recV:SetPoint("TOPLEFT", L2.recH, "BOTTOMLEFT", 0, -10); L2.recV:SetWidth(gw - 120)
    L2.recBtn:ClearAllPoints(); L2.recBtn:SetPoint("TOPRIGHT", L2.guildC, "TOPRIGHT", -20, -196)
  end

  ---------------- Paint ----------------
  local function mark(ok) return ok and "|cff66dd66Yes|r" or "|cffff6655No|r" end
  -- The widgets the painter reads, in one table: Lua 5.1 lets a function reach 60 upvalues at most.
  local Wd = { portrait = portrait, name = name, rank = rank, crown = crown, stats = stats, seenV = seenV, altsL = altsL, altsBtn = altsBtn, altsView = altsView, altsN = altsN, leaveL = leaveL, leaveBtn = leaveBtn, notTitle = notTitle, notBar = notBar, skulls = skulls, boardRule = boardRule, bountyV = bountyV, rafLines = rafLines, lotwTheme = lotwTheme, lotwTiers = lotwTiers, lotwNext = lotwNext, specIcon = specIcon, specName = specName, specSub = specSub, useBtn = useBtn, changeBtn = changeBtn, specHist = specHist, gearIlvl = gearIlvl, gearMiss = gearMiss, gearSock = gearSock, consFlask = consFlask, consFed = consFed, consBags = consBags, lockLines = lockLines, rankName = rankName, rankDesc = rankDesc, renLevel = renLevel, renClose = renClose, renBar = renBar, roleBtns = roleBtns, recH = recH, recV = recV, recBtn = recBtn, gRule = gRule }
  local function paintArt()
    if not panel:IsVisible() then return end
    layout()
    local me = MeFull()
    local class = x.class
    local cr, cg, cb = GuildOS:GetClassColor(class)
    if bust then
      local okm = pcall(function()
        bust:SetUnit("player")
        if bust.SetPortraitZoom then bust:SetPortraitZoom(0.72) end
        if bust.SetCamDistanceScale then bust:SetCamDistanceScale(1) end
        if bust.SetPosition then bust:SetPosition(0, 0, 0) end
        if bust.SetFacing then bust:SetFacing(0.35) end
      end)
      if not okm then
        bust:Hide(); bust.well:Hide(); for _, e in ipairs(bust.edges) do e:Hide() end
        pfr:Show(); Wd.portrait:Show()
        if SetPortraitTexture then SetPortraitTexture(Wd.portrait, "player") end
      end
    elseif SetPortraitTexture then SetPortraitTexture(Wd.portrait, "player") end
    Wd.name:SetText(me); Wd.name:SetTextColor(cr, cg, cb)
    do   -- Marks styles
      local fxw = Wd.name.fx
      local MK, FX = GuildOS.Marks, GuildOS.MarksFX
      local okf, fx = pcall(function() return MK and MK.FlairOf and MK:FlairOf(me) or {} end)
      fx = okf and fx or {}
      if fxw and fxw.set and FX then
        pcall(FX.Paint, fxw.set, me, Wd.name, { cr, cg, cb })
      end
      if fxw then
        local hasTitle = fxw.title and (fxw.title:GetText() or "") ~= ""
        fxw.tag:ClearAllPoints()
        if hasTitle then fxw.tag:SetPoint("LEFT", fxw.title, "RIGHT", 10, 0) else fxw.tag:SetPoint("LEFT", Wd.name, "RIGHT", 12, -6) end
        fxw.tag:SetText(fx.tag and fx.tag ~= "" and ("[" .. fx.tag .. "]") or "")
        fxw.line:SetText(fx.line or "")
      end
    end
    do   -- 2.05.00 toon flair: effects, notoriety skin, scene, mascot and the rest (UI/ToonFlair.lua)
      local TF = GuildOS.ToonFlair
      if TF then
        local hero = Wd.portrait:GetParent()
        local fxw2 = Wd.name.fx
        local okT, eT = pcall(TF.Apply, TF, { host = hero, bg = hero, portrait = Wd.portrait, name = Wd.name, nameText = me, bar = Wd.notBar,
          line = fxw2 and fxw2.line, statusPoint = { hero, "BOTTOMLEFT", "BOTTOMLEFT", 22, 6 }, mascotAnchor = { hero, "BOTTOMRIGHT", "BOTTOMRIGHT", -330, 8 },
          posterPoint = { hero, "TOPRIGHT", -26, -12 }, posterW = 124, self = true, me = me, cover = panel })
        if not okT and not Wd.tfWarned then Wd.tfWarned = true; GuildOS:Print("My Toon flair: " .. tostring(eT)) end
      end
    end
    local rn, ri = rankInfo()
    Wd.rank:SetText(GuildOS:ShownRank(UnitName("player"), rn) or "Not in a guild")
    -- The rank's symbol, as guild chat shows it; the old crown only for a Guild Master with none.
    local sym = GuildOS.ChatTweaks and GuildOS.ChatTweaks:SymbolTexture(rn)
    if sym then Wd.crown:SetTexture(sym) else Wd.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon") end
    Wd.crown:SetShown(sym ~= nil or ri == 0)

    -- the four figures (the same rule as the old card: a board clear with 3+ Outlaws, a full party doubles)
    local E = eko()
    local weekStart = (E and E.WeekStart) and E:WeekStart() or 0
    local ptsWeek, ptsAll, clearsWeek, clearsAll = 0, 0, 0, 0
    for _, e in ipairs(GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries or {}) do
      local d = e.data
      if e.type == "dungeon.clear" and type(d) == "table" and (e.subjectKey or ""):match("^([^-]+)") == me then
        local week = (e.at or 0) >= weekStart
        clearsAll = clearsAll + 1
        if week then clearsWeek = clearsWeek + 1 end
        if d.onBoard and (d.outlaws or 0) >= 3 then
          local pt = (d.outlaws >= 5) and 2 or 1
          ptsAll = ptsAll + pt
          if week then ptsWeek = ptsWeek + pt end
        end
      end
    end

    -- All time: the Bounty Board tracker's history plus every clear logged since (the journal keeps 30 days).
    do
      local EK = GuildOS.EKO
      if EK and EK.AllTimeBounty and GuildOS.Compat then
        local c, p = EK:AllTimeBounty(me, GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName()))
        clearsAll = math.max(clearsAll, c or 0); ptsAll = math.max(ptsAll, p or 0)
      end
    end
    local vals = { ptsWeek, clearsWeek, ptsAll, clearsAll }
    for i, st in ipairs(Wd.stats) do st.value:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(vals[i]) or tostring(vals[i])) end

    local joined = GuildOS:MyEarliestJoin()
    Wd.seenV:SetText(joined and date("%Y-%m-%d", joined) or "not recorded yet")
    local alts = x.MyAltList()
    Wd.altsL:SetText("")
    Wd.altsBtn:Hide()
    local function altLines()
      local roster = E and E.Roster and E:Roster() or {}
      local out = {}
      for _, alt in ipairs(alts) do
        local nm = x.firstName(alt)
        local m = roster[nm]
        local rec = RecordOf(nm)
        local spec = rec and SPECS[rec.ms] and labelOf(SPECS[rec.ms]) or "no spec set"
        local when = (not m and "other account") or (m.online and "online") or "offline"
        out[#out + 1] = ("%s  %s  %s  (%s)"):format(x.displayName(alt), m and ("L" .. m.level) or "", spec, when)
      end
      return table.concat(out, "\n")
    end
    local function openAlts()
      local roster = E and E.Roster and E:Roster() or {}
      local data = {}
      for _, alt in ipairs(alts) do
        local nm = x.firstName(alt)
        local m = roster[nm]
        local rec = RecordOf(nm)
        data[#data + 1] = {
          name = x.displayName(alt), level = m and ("L" .. m.level) or "",
          spec = rec and SPECS[rec.ms] and labelOf(SPECS[rec.ms]) or "no spec set",
          status = (not m and "other account") or (m.online and "online") or "offline",
          online = m and m.online and true or false, class = m and m.class,
        }
      end
      local ok = pcall(showAltsArt, data)
      if not ok then x.showNames("Your alts (" .. #alts .. ")", altLines()) end
    end
    Wd.altsBtn:SetScript("OnClick", openAlts)
    Wd.altsView:SetScript("OnClick", openAlts)
    Wd.altsN:SetText(#alts == 0 and "No alts linked" or (#alts .. (#alts == 1 and " alt" or " alts")))
    Wd.altsView:SetShown(#alts > 0)
    local lv = GuildOS.Leave and GuildOS.Leave.Mine and GuildOS.Leave.Mine()
    if lv and lv.u then
      Wd.leaveL:SetText("|cff66dd66On leave until " .. date("%m/%d", lv.u) .. "|r")
      Wd.leaveBtn.label:SetText("My leave")
    else
      Wd.leaveL:SetText("")
      Wd.leaveBtn.label:SetText("Request leave")
    end
    if refreshProfile then pcall(refreshProfile) end

    -- Notoriety
    if E and E.Notoriety and E.NotorietyLevel then
      local score = E:Notoriety(me, UnitLevel("player") or 0)
      local lvl, _, nxt, frac = E:NotorietyLevel(score)
      Wd.notTitle:SetText(("|cfffacc6bNotoriety:|r %s |cff8f8a80(%d points)|r"):format(E:LevelLabel(score), score))
      Wd.notBar:Set(nxt and frac or 1, nxt and ("%d / %d"):format(score, nxt) or tostring(score))
    else
      Wd.notTitle:SetText("Notoriety: not started yet"); Wd.notBar:Set(0, "")
    end

    -- the board
    local w = artWeek()
    local cleared = 0
    for i, sk in ipairs(Wd.skulls) do
      local b = w.board[i]
      sk.icon:SetShown(b ~= nil); sk.name:SetShown(b ~= nil); sk.check:Hide()
      if b then
        local key = tostring(b.name or ""):lower():gsub("^the ", "")
        local done = w.cleared[key] or false
        for k in pairs(w.cleared) do if not done and (key:find(k, 1, true) or k:find(key, 1, true)) then done = true end end
        if done then cleared = cleared + 1 end
        local rgb = TIER_ART[b.tier or ""] or { 1, 1, 1 }
        sk.icon:SetVertexColor(rgb[1], rgb[2], rgb[3]); sk.icon:SetDesaturated(not done); sk.icon:SetAlpha(done and 1 or 0.75)
        sk.check:SetShown(done)
        sk.name:SetText(b.name)
      end
    end
    Wd.boardRule:SetText(#w.board > 0 and "3+ Outlaws. Full party = 2x points." or "No Bounty Board posted this week yet.")
    Wd.bountyV:SetText(#w.board > 0 and ("|TInterface\\Buttons\\UI-CheckBox-Check:18:18|t %d / %d cleared"):format(cleared, #w.board) or "No board posted yet")
    Wd.rafLines[1]:SetText("Your entries: " .. w.entries)
    Wd.rafLines[2]:SetText("Guild total: " .. w.total)
    Wd.rafLines[3]:SetText(("Chance: %.1f%%"):format(w.total > 0 and (100 * w.entries / w.total) or 0))
    local nextMin
    for _, m in ipairs({ 20, 30, 40 }) do if w.entrants < m then nextMin = m break end end
    Wd.rafLines[4]:SetWordWrap(true)
    Wd.rafLines[4]:SetText(nextMin and ("|cfffacc6bMore Outlaws = more places|r\n%d of %d entered"):format(w.entrants, nextMin) or "|cfffacc6bAll places unlocked|r")

    -- Location of the Week
    local l = E and E.Lotw and E:Lotw()
    if l then
      local spots = E.ParseLotw and E:ParseLotw(l.text) or {}
      Wd.lotwTheme:SetText("Theme: " .. (spots.theme or "?"))
      for i, tier in ipairs({ "easy", "medium", "hard" }) do
        local sp = spots[tier]
        local label = ({ "Easy", "Medium", "Hard" })[i]
        if sp then
          local found = #(sp.finders or {}) > 0
          local mine = false
          for _, n in ipairs(sp.finders or {}) do if n:lower() == me:lower() then mine = true end end
          Wd.lotwTiers[i]:SetText(label .. ": " .. (mine and "|cff66dd66you found it|r" or (found and ("|cff66dd66found|r (" .. #sp.finders .. ")") or "open")))
        else
          Wd.lotwTiers[i]:SetText(label .. ": -")
        end
      end
      local left = E.LotwWeekStart and ((E:LotwWeekStart() + 7 * DAY) - Now()) or 0
      Wd.lotwNext:SetText(left > 0 and ("Next location in:\n|cffffffff" .. ago(left) .. "|r") or "")
    else
      Wd.lotwTheme:SetText("Not posted yet")
      for i = 1, 3 do Wd.lotwTiers[i]:SetText("") end
      Wd.lotwNext:SetText("New ones go up Fridays at 8 PM EST.")
    end

    -- Readiness
    local r = RecordOf(Me())   -- spec records are kept by first name
    local ms = r and SPECS[r.ms]
    Wd.specIcon:SetTexture(ms and ROLE_ICON_ART[ms.role] or "Interface\\Icons\\INV_Misc_QuestionMark")
    Wd.specName:SetText(ms and labelOf(ms) or "Not set")
    Wd.specSub:SetText(r and r.u and ("Last confirmed: " .. date("%m/%d", r.u)) or "Pick your main spec")
    local now = MySpecs.Detect and MySpecs.Detect() or nil
    local differs = now and SPECS[now] and (not r or now ~= r.ms)
    Wd.useBtn:SetShown(differs and true or false)
    if differs then
      Wd.useBtn.label:SetText("Use " .. labelOf(SPECS[now]))
      Wd.useBtn:SetScript("OnClick", function()
        x.st.ms = now
        if x.st.os == now then x.st.os = nil end
        x.saveNow()
        if x.repaint then pcall(x.repaint) end
        paintArt()
      end)
    end
    Wd.changeBtn:ClearAllPoints()
    if differs then Wd.changeBtn:SetPoint("LEFT", Wd.useBtn, "RIGHT", 6, 0) else Wd.changeBtn:SetPoint("TOPLEFT", Wd.specIcon, "BOTTOMLEFT", 0, -10) end
    local hist = {}
    if r and r.h then
      for i = 1, math.min(2, #r.h) do
        local h = r.h[i]
        if type(h) == "table" and SPECS[h.ms] then
          hist[#hist + 1] = date("%m-%d", h.t or 0) .. " " .. ((h.from_ms and SPECS[h.from_ms]) and (labelOf(SPECS[h.from_ms]) .. " > ") or "first set: ") .. labelOf(SPECS[h.ms])
        end
      end
    end
    Wd.specHist:SetText(#hist > 0 and ("History: " .. table.concat(hist, ", ")) or "")
    local g = gearReport()
    Wd.gearIlvl:SetText(g.avg and ("iLvl " .. math.floor(g.avg)) or "iLvl ?")
    Wd.gearMiss:SetText(#g.missing > 0 and ("|cffff6655NO:|r " .. table.concat(g.missing, ", ")) or "|cff66dd66Every slot enchanted|r")
    Wd.gearSock:SetText(g.empty > 0 and ("Empty: " .. g.empty .. " socket" .. (g.empty == 1 and "" or "s")) or "No empty sockets")
    local c = consumables()
    Wd.consFlask:SetText("Flask: " .. mark(c.flask ~= nil))
    Wd.consFed:SetText("Well Fed: " .. mark(c.fed ~= nil))
    Wd.consBags:SetText(("Flasks: %d    Potions: %d"):format(c.flasks, c.potions))
    local lo = lockouts()
    for i, ln in ipairs(Wd.lockLines) do
      local e = lo[i]
      if i == 1 and #lo == 0 then ln:SetText("|cff8f8a80No raid lockouts|r")
      else ln:SetText(e and ("%s (%d/%d)"):format(e.name, e.progress, e.total) or "") end
    end

    -- Standing
    Wd.rankName:SetText(GuildOS:ShownRank(UnitName("player"), rn) or "-")
    local nxt = rn and NEXT_RANK[rn]
    Wd.rankDesc:SetText((ri == 0 and "Lead the Outlaws.") or (nxt and ((nxt[1] and ("Next: " .. nxt[1] .. ". ") or "") .. nxt[2])) or "Leadership ranks come with your role.")
    local A = GuildOS.Achievements
    local lvl, pts
    if A and A.Renown then local ok, l2, p2 = pcall(A.Renown, A); if ok then lvl, pts = l2, p2 end end
    if lvl then
      Wd.renLevel:SetText(("Level %d (%s points)"):format(lvl, tostring(pts or 0)))
      local n1 = A.Next and select(2, pcall(A.Next, A))
      n1 = type(n1) == "table" and n1[1] or nil
      if n1 then
        Wd.renClose:SetText("Closest to done:\n" .. n1.title .. ", " .. n1.current .. " / " .. n1.target)
        Wd.renBar:Show(); Wd.renBar:Set(n1.current / n1.target, "")
      else Wd.renClose:SetText(""); Wd.renBar:Hide() end
    else
      Wd.renLevel:SetText("Not in yet"); Wd.renClose:SetText("Renown shows once the guild's companion data is in."); Wd.renBar:Hide()
    end

    -- The guild's roles online
    local roster, n = x.Roster()
    local active = x.ActiveRecords(roster, n)
    local by, online = { T = {}, H = {}, D = {} }, { T = 0, H = 0, D = 0 }
    for who, rec in pairs(active) do
      local sp = SPECS[rec.ms]
      if sp and by[sp.role] then
        local isOn = roster[who] and roster[who].online
        by[sp.role][#by[sp.role] + 1] = { who = who, spec = labelOf(sp), online = isOn }
        if isOn then online[sp.role] = online[sp.role] + 1 end
      end
    end
    local WORD = { T = "Tanks", H = "Healers", D = "Damage" }
    for _, b in ipairs(Wd.roleBtns) do
      b.label:SetText(("%s %d"):format(WORD[b.role], online[b.role]))
      b:SetScript("OnClick", function()
        local list = by[b.role]
        table.sort(list, function(a, c2) if (a.online and true or false) ~= (c2.online and true or false) then return a.online and true or false end return a.who < c2.who end)
        local lines = {}
        for _, e in ipairs(list) do lines[#lines + 1] = ("%s - %s%s"):format(e.who, e.spec, e.online and "  (online)" or "") end
        x.showNames(WORD[b.role] .. " (" .. #list .. " mains, " .. online[b.role] .. " online)", #lines > 0 and table.concat(lines, "\n") or "Nobody has set this role yet.")
      end)
    end

    -- Recruiting (recruiters and officers)
    local can = (GuildOS.CanRecruit and GuildOS:CanRecruit()) or false
    Wd.recH:SetShown(can); Wd.recV:SetShown(can); Wd.recBtn:SetShown(can); Wd.gRule:SetShown(can)
    if can then
      local GE = GuildOS.RecruitEngagement
      local line = "Recruitment stats are not available yet."
      if GE and GE._OwnPacket then
        local pk = GE:_OwnPacket(Now())
        local function sum(a) local s2 = 0 for i = 1, 7 do s2 = s2 + (tonumber(a and a[i]) or 0) end return s2 end
        line = ("7 days: %d invites, %d joined"):format(sum(pk.daily.invites), sum(pk.daily.joins))
      end
      local un = (GuildOS.TrialClaims and GuildOS.TrialClaims:Count()) or 0
      Wd.recV:SetText(line .. (un > 0 and ("\n" .. un .. " unclaimed recruit(s) waiting") or ""))
    end
  end

  ---------------- Additions: layout and paint ----------------
  local baseLayout = layout
  layout = function()
    baseLayout()
    local ok, err = pcall(function()
      local W = panel:GetWidth() or 1600
      local hw = W - 24
      local leftW = math.floor((W - 36) * 0.565)
      -- the four figures: tooltips
      local statW = math.floor((hw * 0.56 - 186) / 4)
      for i, st in ipairs(L2.stats) do
        local f = N.hv["stat" .. i]; f:ClearAllPoints(); f:SetPoint("TOPLEFT", st.icon, "TOPLEFT", -4, 4); f:SetSize(math.max(40, statW - 14), 62)
      end
      -- Notoriety: the next level under the bar, the bounties below that
      local rx = math.floor(hw * 0.72)
      N.notNext:ClearAllPoints(); N.notNext:SetPoint("TOPLEFT", L2.notBar, "BOTTOMLEFT", 0, -5); N.notNext:SetWidth(hw - rx - 30)
      L2.bountyL:ClearAllPoints(); L2.bountyL:SetPoint("TOPLEFT", N.notNext, "BOTTOMLEFT", 0, -12)
      local f = N.hv.notor; f:ClearAllPoints(); f:SetPoint("TOPLEFT", L2.notTitle, "TOPLEFT", 0, 2); f:SetPoint("BOTTOMRIGHT", N.notNext, "BOTTOMRIGHT", 0, 0)
      f = N.hv.bounty; f:ClearAllPoints(); f:SetPoint("TOPLEFT", L2.bountyL, "TOPLEFT", 0, 2); f:SetSize(230, 52)
      N.altOf:ClearAllPoints(); N.altOf:SetPoint("LEFT", Wd.rank, "RIGHT", 18, 0)
      -- Gear Check: iLvl, what it is against the guild, the slot strip, the summary
      local c2 = L2.rCols[2]
      L2.gearIlvl:ClearAllPoints(); L2.gearIlvl:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c2.x, -90)
      N.ilvlSub:ClearAllPoints(); N.ilvlSub:SetPoint("TOPLEFT", L2.gearIlvl, "BOTTOMLEFT", 0, -2); N.ilvlSub:SetWidth(c2.w)
      local size = math.max(14, math.min(26, math.floor((c2.w - 21) / 8)))
      for i, b in ipairs(N.slots) do
        local r, ci = math.floor((i - 1) / 8), (i - 1) % 8
        b:SetSize(size, size); b:ClearAllPoints(); b:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c2.x + ci * (size + 3), -144 - r * (size + 3))
      end
      local sy = -144 - 2 * (size + 3) - 4
      L2.gearMiss:ClearAllPoints(); L2.gearMiss:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c2.x, sy); L2.gearMiss:SetWidth(c2.w)
      L2.gearSock:ClearAllPoints(); L2.gearSock:SetPoint("TOPLEFT", L2.gearMiss, "BOTTOMLEFT", 0, -3)
      f = N.hv.ilvl; f:ClearAllPoints(); f:SetPoint("TOPLEFT", L2.gearIlvl, "TOPLEFT", 0, 2); f:SetSize(c2.w, 48)
      -- Consumables: an icon and time left for each
      local c3 = L2.rCols[3]
      N.fIcon:ClearAllPoints(); N.fIcon:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c3.x, -90)
      L2.consFlask:ClearAllPoints(); L2.consFlask:SetPoint("LEFT", N.fIcon, "RIGHT", 8, 0); L2.consFlask:SetWidth(math.max(40, c3.w - 34))
      N.dIcon:ClearAllPoints(); N.dIcon:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c3.x, -128)
      L2.consFed:ClearAllPoints(); L2.consFed:SetPoint("LEFT", N.dIcon, "RIGHT", 8, 0); L2.consFed:SetWidth(math.max(40, c3.w - 34))
      L2.consBags:ClearAllPoints(); L2.consBags:SetPoint("TOPLEFT", L2.ready, "TOPLEFT", c3.x, -170)
      f = N.hv.cons; f:ClearAllPoints(); f:SetPoint("TOPLEFT", N.fIcon, "TOPLEFT", 0, 2); f:SetSize(c3.w, 66)
      -- Raffle history under the four lines
      local c = L2.wCols[2]
      N.raf5:ClearAllPoints(); N.raf5:SetPoint("TOPLEFT", L2.weekC, "TOPLEFT", c.x, -218); N.raf5:SetWidth(c.w)
      N.raf6:ClearAllPoints(); N.raf6:SetPoint("TOPLEFT", N.raf5, "BOTTOMLEFT", 0, -6); N.raf6:SetWidth(c.w)
      f = N.hv.raf; f:ClearAllPoints(); f:SetPoint("TOPLEFT", L2.rafLines[1], "TOPLEFT", 0, 2); f:SetSize(c.w, 112)
      f = N.hv.lotw; f:ClearAllPoints(); f:SetPoint("TOPLEFT", L2.lotwTheme, "TOPLEFT", 0, 2); f:SetSize(L2.wCols[3].w, 100)
      f = N.hv.renown; f:ClearAllPoints(); f:SetPoint("TOPLEFT", L2.renLevel, "TOPLEFT", 0, 2); f:SetSize(L2.sCols[2].w, 86)
      -- Recent Notoriety, in the lower part of Alts and Guild
      local gh = L2.guildC:GetHeight() or 0
      N.feedN = math.max(0, math.min(6, math.floor((gh - 340) / 24)))
      N.feedRule:ClearAllPoints(); N.feedRule:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", 16, -262); N.feedRule:SetPoint("TOPRIGHT", L2.guildC, "TOPRIGHT", -16, -262)
      N.feedH:ClearAllPoints(); N.feedH:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", 20, -276)
      for i, fs in ipairs(N.feed) do
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", L2.guildC, "TOPLEFT", 20, -308 - (i - 1) * 24); fs:SetWidth(math.max(100, (L2.guildC:GetWidth() or 400) - 40))
      end
    end)
    if not ok and not N.warned then N.warned = true; GuildOS:Print("My Toon layout: " .. tostring(err)) end
  end

  local function leftText(exp)
    if not exp or exp <= 0 or not GetTime then return nil, false end
    local sec = exp - GetTime()
    if sec <= 0 then return nil, false end
    if sec >= 3600 then return ("%dh %dm"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60)), false end
    return ("%dm"):format(math.max(1, math.ceil(sec / 60))), sec < 600
  end
  local function prizeFmt(p)
    p = tonumber(p) or 0
    if p >= 1 then return ("%dg"):format(p) end
    return ("%ds"):format(math.floor(p * 100 + 0.5))
  end
  local function rankOfName(nm)
    if not (nm and GetNumGuildMembers and GetGuildRosterInfo) then return nil end
    for i = 1, GetNumGuildMembers() or 0 do
      local full, rk = GetGuildRosterInfo(i)
      if full and (full:match("^([^-]+)") or full) == nm then return rk end
    end
  end
  local function extraPaint()
    if not panel:IsVisible() then return end
    local E = eko()
    local me = MeFull()
    local cr, cg, cb = GuildOS:GetClassColor(x.class)
    for _, t in ipairs(ACC) do t:SetColorTexture(cr, cg, cb, t.accA or 0.5) end
    pfr:SetColorTexture(cr, cg, cb, 1)

    -- main and alt
    local roster = E and E.Roster and E:Roster() or {}
    local main = (E and E.MainOf and E:MainOf(me)) or me
    local isAlt = main ~= me
    if isAlt then
      local mm = roster[main]
      local hex = mm and mm.class and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(mm.class)
      local mrank = rankOfName(main)
      N.altOf:SetText("|cff8f8a80Alt of|r " .. (hex and ("|cff" .. hex .. main .. "|r") or main) .. (mrank and ("  |cff8f8a80(" .. mrank .. ")|r") or ""))
    else
      N.altOf:SetText("")
    end

    -- Notoriety, credited to the main; the next level under the bar
    if E and E.Notoriety and E.NotorietyLevel then
      local lv = isAlt and ((roster[main] or {}).level) or UnitLevel("player")
      local score = E:Notoriety(main, lv or 0)
      local lvl, _, nxt = E:NotorietyLevel(score)
      if isAlt then
        local _, _, _, frac = E:NotorietyLevel(score)
        Wd.notTitle:SetText(("|cfffacc6bNotoriety:|r %s |cff8f8a80(%d points, %s)|r"):format(E:LevelLabel(score), score, main))
        Wd.notBar:Set(nxt and frac or 1, nxt and ("%d / %d"):format(score, nxt) or tostring(score))
      end
      if nxt then
        N.notNext:SetText(("%d points to Level %d: %s"):format(nxt - score, lvl + 1, E.TitleOf and E:TitleOf(lvl + 1) or ""))
      else
        N.notNext:SetText("Top of the ladder")
      end
      N.tips.notor = { "Notoriety", ("Points come from dungeon clears and different dungeons, Location of the Week finds, raffle wins, guild firsts, streaks, recruits and mentoring. You have %d; level %d needs %s.%s Click How it works for every source."):format(score, lvl, nxt and tostring(nxt) or "none (top level)", isAlt and (" Your alts' credit goes to your main, " .. main .. ".") or "") }
    else
      N.notNext:SetText("")
    end

    -- Gear: iLvl against the guild, the slot strip
    local g = gearReport()
    local gsum, gn = 0, 0
    if not N.gAt or (GetTime and GetTime() - N.gAt > 60) then
      N.gAt = GetTime and GetTime() or 0
      pcall(function()
        for _, r in ipairs(GuildOS.GearAudit:GetGuildEnchantAudit()) do
          if (r.avgIlvl or 0) > 0 then gsum = gsum + r.avgIlvl; gn = gn + 1 end
        end
      end)
      N.gAvg = gn >= 3 and math.floor(gsum / gn + 0.5) or nil
    end
    if g.avg and N.gAvg then
      local d = math.floor(g.avg + 0.5) - N.gAvg
      N.ilvlSub:SetText(("Guild avg %d  (%s)"):format(N.gAvg, d >= 0 and ("|cff66dd66+" .. d .. "|r") or ("|cffffbb44" .. d .. "|r")))
    else
      N.ilvlSub:SetText("")
    end
    local bagNote = (g.all and g.avg and g.all - g.avg >= 2) and (" Your bags hold gear that would lift you to about " .. math.floor(g.all) .. ".") or ""
    N.tips.ilvl = { "Item level", ("Your equipped average is %s.%s%s"):format(g.avg and math.floor(g.avg) or "unknown", N.gAvg and (" The guild average (members with synced gear) is " .. N.gAvg .. ".") or "", bagNote) }
    Wd.gearMiss:SetText(#g.missing > 0 and ("|cffff6655" .. #g.missing .. " missing enchant" .. (#g.missing == 1 and "" or "s") .. "|r") or "|cff66dd66Every slot enchanted|r")
    for _, b in ipairs(N.slots) do
      local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", b.slot)
      if tex then
        b.ic:SetTexture(tex); b.ic:SetDesaturated(false); b.ic:SetAlpha(1)
        local q = GetInventoryItemQuality and GetInventoryItemQuality("player", b.slot)
        local qr, qg, qb = 0.6, 0.6, 0.6
        if q and GetItemQualityColor then qr, qg, qb = GetItemQualityColor(q) end
        b.bd:SetColorTexture(qr, qg, qb, 1)
      else
        b.ic:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot"); b.ic:SetDesaturated(true); b.ic:SetAlpha(0.45)
        b.bd:SetColorTexture(0.25, 0.25, 0.25, 1)
      end
      b.noEnchant = g.missSet[b.slot] and true or false
      b.emptyGems = g.sockSet[b.slot]
      b.flag:SetShown(b.noEnchant); b.gem:SetShown(b.emptyGems ~= nil)
    end

    -- Consumables: icon and time left
    local c = consumables()
    local function paintBuff(icon, fs, label, name, ic, exp, fallback)
      if name then
        local left, low = leftText(exp)
        icon:SetTexture(ic or fallback); icon:SetDesaturated(false); icon:SetAlpha(1)
        fs:SetText(label .. "  |cff66dd66Active|r" .. (left and ("  " .. (low and "|cffffbb44" or "|cffcfcabd") .. left .. "|r") or ""))
      else
        icon:SetTexture(fallback); icon:SetDesaturated(true); icon:SetAlpha(0.5)
        fs:SetText(label .. "  |cffff6655Missing|r")
      end
    end
    paintBuff(N.fIcon, Wd.consFlask, "Flask", c.flask, c.flaskIcon, c.flaskExp, "Interface\\Icons\\INV_Potion_27")
    paintBuff(N.dIcon, Wd.consFed, "Well Fed", c.fed, c.fedIcon, c.fedExp, "Interface\\Icons\\INV_Misc_Food_15")

    -- Raffle: the last draw, your wins, the next draw
    local okR, raf = pcall(function() return E:Raffle() end)
    local who = isAlt and main or me
    local lastTxt = "No draw yet this week"
    -- This week's draw, or (from Monday) last week's.
    local lastD = okR and raf and (raf.last or ((type(raf.winners) == "table" and #raf.winners > 0) and { winners = raf.winners, drawnAt = raf.drawnAt }))
    if lastD and type(lastD.winners) == "table" and #lastD.winners > 0 then
      local won
      for _, w in ipairs(lastD.winners) do
        if type(w) == "table" then
          local wn = w.name and (w.name:match("^([^-]+)") or w.name)
          if wn == me or wn == main then won = prizeFmt(w.prize) end
        end
      end
      local when = type(lastD.drawnAt) == "number" and lastD.drawnAt > 1e9 and date("%b %d", lastD.drawnAt) or "this week"
      lastTxt = "Last draw: " .. when .. (won and ("  |cff66dd66You won " .. won .. "!|r") or "")
    end
    N.raf5:SetText(lastTxt)
    local wd = tonumber(date("%w", Now())) or 0
    local dd = (7 - wd) % 7
    local wins = (E and E.RaffleWins) and E:RaffleWins(who) or 0
    N.raf6:SetText(("Your wins: %d   Next draw: %s"):format(wins, dd == 0 and "today" or (dd .. "d")))

    -- Recent Notoriety: clears, level-ups
    local items = {}
    local v2 = (E and E.NOTORIETY_V2_AT) or 0
    for _, e in ipairs(GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries or {}) do
      local d = e.data
      if e.type == "dungeon.clear" and type(d) == "table" and (e.subjectKey or ""):match("^([^-]+)") == me then
        local pts = 3
        if (e.at or 0) >= v2 then
          if d.onBoard then pts = pts + 1 end
          if (d.outlaws or 0) >= 5 then pts = pts + 1 end
        end
        items[#items + 1] = { at = e.at or 0, text = ("|cff66dd66+%d|r  %s"):format(pts, d.dungeonName or "Dungeon clear") }
      end
    end
    if E and E.LevelUps then
      for _, ev in ipairs(E:LevelUps(30 * DAY)) do
        if ev.name == main or ev.name == me then
          items[#items + 1] = { at = ev.ts or 0, text = ("|cfffacc6bReached Level %d: %s|r"):format(ev.level or 0, ev.title or "") }
        end
      end
    end
    table.sort(items, function(a, b) return a.at > b.at end)
    local n = N.feedN or 0
    local showFeed = n >= 2
    N.feedH:SetShown(showFeed); N.feedRule:SetShown(showFeed)
    for i, fs in ipairs(N.feed) do
      local it = items[i]
      if showFeed and i <= n then
        fs:Show()
        fs:SetText(it and (("|cff8f8a80" .. date("%b %d", it.at) .. "|r  ") .. it.text) or (i == 1 and "|cff8f8a80Nothing yet: clear a dungeon to start the list.|r" or ""))
      else fs:Hide() end
    end
  end

  local basePaint = paintArt
  paintArt = function()
    basePaint()
    local ok, err = pcall(extraPaint)
    if not ok and not N.warnedP then N.warnedP = true; GuildOS:Print("My Toon: " .. tostring(err)) end
  end

  -- The third pass (buildArtExtras2): wraps the layout and the paint once more.
  do
    local ok3, ext = pcall(buildArtExtras2, { panel = panel, x = x, Wd = Wd, L2 = L2, N = N, T = T, btn = btn, tip = tip,
      IVORY = IVORY, SOFT = SOFT, CREAM = CREAM, weekC = weekC, ready = ready, stand = stand, guildC = guildC, layout = layout })
    if ok3 and ext then
      local lay2, paint2, paint1 = ext.layout, ext.paint, paintArt
      layout = lay2
      paintArt = function()
        lay2()
        paint1()
        local okP, errP = pcall(paint2)
        if not okP and not N.warnedP3 then N.warnedP3 = true; GuildOS:Print("My Toon (3): " .. tostring(errP)) end
      end
    elseif not ok3 then
      GuildOS:Print("My Toon (3) could not be set up: " .. tostring(ext))
    end
  end
  ---------------- Keepsakes strip (under the banner) ----------------
  do
    local okK, errK = pcall(function()
      local K = GuildOS.Keepsakes
      if not K then return end
      local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
      local keep = card(nil)
      keep:SetHeight(92)
      L2.keep = keep
      MySpecs.keepStrip = { frame = keep, slots = nil, L2 = L2 }
      local kic = keep:CreateTexture(nil, "ARTWORK"); kic:SetTexture(MEDIA .. "mt_icon_keepsakes"); kic:SetSize(32, 32); kic:SetPoint("TOPLEFT", 18, -12)
      local ktitle = T(keep, 24, CREAM, "serifBold"); ktitle:SetPoint("LEFT", kic, "RIGHT", 8, 0); ktitle:SetText("Keepsakes")
      -- collected counter: a thin bar with the count on top
      local kbar = CreateFrame("Frame", nil, keep); kbar:SetSize(260, 18); kbar:SetPoint("TOPLEFT", 20, -54)
      local kfill = kbar:CreateTexture(nil, "ARTWORK"); kfill:SetTexture(MEDIA .. "mt_prog_fill"); kfill:SetPoint("TOPLEFT", 3, -2); kfill:SetHeight(14)
      local kframe = kbar:CreateTexture(nil, "OVERLAY"); kframe:SetTexture(MEDIA .. "mt_prog_frame"); kframe:SetAllPoints()
      local kcount = T(kbar, 13, CREAM, nil, "CENTER"); kcount:SetPoint("CENTER", 0, 0)
      -- the showcase: three pinned slots and a locked one for the secrets
      local slots = {}
      for i = 1, 4 do
        local b = CreateFrame("Button", nil, keep); b:SetSize(66, 66)
        b.glow = b:CreateTexture(nil, "BACKGROUND"); b.glow:SetTexture(MEDIA .. "mt_slot_glow"); b.glow:SetPoint("TOPLEFT", -14, 14); b.glow:SetPoint("BOTTOMRIGHT", 14, -14); b.glow:SetAlpha(0)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(38, 38); b.icon:SetPoint("CENTER")
        b.frame = b:CreateTexture(nil, "OVERLAY"); b.frame:SetAllPoints()
        b:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_TOP")
          if self.id and self.rec then
            K:FillTooltip(GameTooltip, self.id, self.rec)
            GameTooltip:AddLine("Pinned to your Showcase", 0.25, 1, 0.25)
          elseif self.secret then
            GameTooltip:SetText("Secret keepsakes", 1, 0.82, 0.2)
            GameTooltip:AddLine("Hidden around OutlawOS. Keep looking.", 1, 1, 1, true)
          else
            GameTooltip:SetText("Showcase", 1, 0.82, 0.2)
            GameTooltip:AddLine("Open the collection and right-click a keepsake to pin it here (up to three).", 1, 1, 1, true)
          end
          GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function() if L2.colBtn then L2.colBtn:Click() end end)
        slots[i] = b
      end
      MySpecs.keepStrip.slots = slots
      local llabel = T(keep, 14, SOFT); llabel:SetText("Latest unlocked")
      local lname = T(keep, 21, CREAM, "serifBold")
      local ldate = T(keep, 14, SOFT)

      local function keepPaint()
        if not keep:IsShown() then return end
        local owned = K:Owned()
        local n, total, newest, newestAt = 0, 0, nil, -1
        for _, c in ipairs(K.CATALOG) do
          local rec = owned[c.id]
          if rec then n = n + 1 end
          if rec or not c.egg then total = total + 1 end
          if rec then
            local at = tonumber(type(rec) == "table" and rec.at) or 0
            if at > newestAt then newest, newestAt = c.id, at end
          end
        end
        kbar:SetWidth(260)
        kfill:SetWidth(math.max(1, (260 - 6) * math.min(1, n / math.max(1, total))))
        kfill:SetTexCoord(0, math.min(1, n / math.max(1, total)), 0, 1)
        kcount:SetText(n .. " of " .. total .. " collected")
        if L2.colBtn and L2.colBtn.label and not (K.view and K.view.root and K.view.root:IsShown()) then
          L2.colBtn.label:SetText("Keepsakes Collection (" .. n .. ")")
        end
        local pins = K:Pins()
        for i = 1, 3 do
          local b, id = slots[i], pins[i]
          local rec = id and owned[id]
          local c = id and K.BY_ID[id]
          b.secret, b.id, b.rec = nil, nil, nil
          if c and rec then
            local r = K:RarityOf(id, rec)
            local rc = K.RARITY[r] or K.RARITY.common
            b.id, b.rec = id, rec
            b.icon:SetTexture(K.IconTex(c)); b.icon:Show()
            b.frame:SetTexture(MEDIA .. "mt_slot_" .. (K.RARITY[r] and r or "common"))
            b.glow:SetVertexColor(rc[1], rc[2], rc[3]); b.glow:SetAlpha(0.55)
          else
            b.icon:Hide(); b.glow:SetAlpha(0)
            b.frame:SetTexture(MEDIA .. "mt_slot_empty")
          end
        end
        local sb = slots[4]
        sb.secret = true; sb.icon:Hide(); sb.glow:SetAlpha(0); sb.frame:SetTexture(MEDIA .. "mt_slot_locked")
        local c = newest and K.BY_ID[newest]
        if c then
          local r = K:RarityOf(newest, owned[newest])
          local rc = K.RARITY[r] or K.RARITY.common
          lname:SetText(c.name); lname:SetTextColor(rc[1], rc[2], rc[3])
          ldate:SetText(newestAt > 0 and date("%b %d, %Y", newestAt) or "")
        else
          lname:SetText("Nothing yet"); lname:SetTextColor(SOFT[1], SOFT[2], SOFT[3]); ldate:SetText("")
        end
      end

      local function keepLayout()
        local H = panel:GetHeight() or 900
        local W = panel:GetWidth() or 1600
        local hw = W - 24
        local on = H >= 860
        if K.view and K.view.root and K.view.root:IsShown() then keep:Hide() return end   -- the collection is open: it has its own count
        keep:SetShown(on)
        local colBtn = L2.colBtn
        if not on then
          if colBtn:GetParent() ~= hero then
            colBtn:SetParent(hero); colBtn:ClearAllPoints(); colBtn:SetPoint("LEFT", Wd.rank, "RIGHT", 28, 0); colBtn:SetSize(260, 30)
          end
          return
        end
        keep:ClearAllPoints()
        keep:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -10); keep:SetPoint("TOPRIGHT", hero, "BOTTOMRIGHT", 0, -10)
        L2.ready:ClearAllPoints(); L2.ready:SetPoint("TOPLEFT", keep, "BOTTOMLEFT", 0, -10); L2.ready:SetHeight(236)
        L2.stand:ClearAllPoints(); L2.stand:SetPoint("TOPLEFT", L2.ready, "TOPRIGHT", 12, 0); L2.stand:SetPoint("TOPRIGHT", keep, "BOTTOMRIGHT", 0, -10); L2.stand:SetHeight(236)
        if colBtn:GetParent() ~= keep then colBtn:SetParent(keep) end
        colBtn:SetSize(270, 34); colBtn:ClearAllPoints(); colBtn:SetPoint("RIGHT", keep, "RIGHT", -22, 0)
        colBtn:SetFrameLevel(keep:GetFrameLevel() + 3)
        local x0 = math.floor(hw * 0.25)
        for i, b in ipairs(slots) do
          b:ClearAllPoints(); b:SetPoint("LEFT", keep, "LEFT", x0 + (i - 1) * 82, 0)
          b:SetFrameLevel(keep:GetFrameLevel() + 2)
        end
        local lx = x0 + 4 * 82 + 36
        llabel:ClearAllPoints(); llabel:SetPoint("TOPLEFT", keep, "TOPLEFT", lx, -16)
        lname:ClearAllPoints(); lname:SetPoint("TOPLEFT", llabel, "BOTTOMLEFT", 0, -4); lname:SetWidth(math.max(120, hw - lx - 320))
        ldate:ClearAllPoints(); ldate:SetPoint("TOPLEFT", lname, "BOTTOMLEFT", 0, -4)
      end

      local p0 = paintArt
      paintArt = function()
        p0()
        pcall(keepLayout)
        pcall(keepPaint)
      end
    end)
    if not okK then GuildOS:Print("My Toon (keepsakes) could not be set up: " .. tostring(errK)) end
  end
  MySpecs.ArtPaint = paintArt
  table.insert(x.refreshers, function() pcall(paintArt) end)
  local ticker
  panel:HookScript("OnShow", function()
    pcall(paintArt)
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(5, function()
      if panel:IsVisible() then pcall(paintArt) elseif ticker then ticker:Cancel(); ticker = nil end
    end)
  end)
  panel:HookScript("OnHide", function() if ticker then ticker:Cancel(); ticker = nil end end)
  panel:HookScript("OnSizeChanged", function() pcall(paintArt) end)
  pcall(paintArt)
end
