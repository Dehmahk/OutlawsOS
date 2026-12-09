----------------------------------------------------------------------
-- OutlawOS - Marketplace extras (1.45.15)
-- Everything the Marketplace tab gained on top of the base: price hints, post templates, posting from
-- the bags, relisting, category / service / level filters, saved searches with alerts, the "near me"
-- sort, a trade whisper with my zone, sale history and guild averages, reserving a post for a member,
-- service terms, thanks, officer pins, per-rank post limits, a shared do-not-trade list, a stale-post
-- filter and a Discord digest. The base is Modules/Market.lua; the buttons are in UI/MarketPanel.lua.
--
-- On the wire only four things are new, all optional fields that older versions ignore:
-- tm (service terms), rsv + rsu (reserved for, until), pin (officer pin) on a post, and th (thanks) on
-- an answer. The limits and the do-not-trade list ride in one officer-shared record, "marketrules".
----------------------------------------------------------------------
local Market = GuildOS.Market
local L = GuildOS.L
-- GuildOS.UI is made after the modules load, so it is looked up when used, not when this file loads.
local UI = setmetatable({}, { __index = function(_, k)
  local real = GuildOS.UI
  local v = real and real[k]
  if type(v) == "function" then return function(_, ...) return v(real, ...) end end
  return v
end })
local C = GuildOS.Colors

local Plus = {}
Market.Plus = Plus

local DAY = 86400
local STALE_DAYS = 14
local HISTORY_MAX, TEMPLATE_MAX, SALES_MAX, SAVED_MAX = 20, 12, 200, 10

local function Now() return (GetServerTime and GetServerTime()) or time() end
local function Me() return UnitName("player") end
local function Short(n) return Market.Short(n) end
local function P() return Market.Prefs() end
local function Say(t) GuildOS:Print(t) end

local GetInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

----------------------------------------------------------------------
-- Categories, service filter, level filter
----------------------------------------------------------------------
Plus.CATS = {
  { key = "all", label = "Type: all" },
  { key = "weapon", label = "Type: weapons", cls = { [2] = true } },
  { key = "armor", label = "Type: armor", cls = { [4] = true, [1] = false } },
  { key = "consumable", label = "Type: consumables", cls = { [0] = true } },
  { key = "trade", label = "Type: trade goods", cls = { [7] = true } },
  { key = "gem", label = "Type: gems", cls = { [3] = true } },
  { key = "recipe", label = "Type: recipes", cls = { [9] = true } },
  { key = "other", label = "Type: other" },
}
local CAT_BY_KEY = {}
for _, c in ipairs(Plus.CATS) do CAT_BY_KEY[c.key] = c end

local function ItemClass(id)
  if not GetInfoInstant or not id then return nil end
  local ok, _, _, _, _, _, cls = pcall(GetInfoInstant, id)
  return ok and cls or nil
end

-- true when the post belongs to the category (services count as "other")
function Plus.CatMatch(o, key)
  if not key or key == "all" then return true end
  local cat = CAT_BY_KEY[key]
  if not cat then return true end
  local cls = o.it and ItemClass(o.it)
  if key == "other" then
    if not o.it or not cls then return true end
    for _, c in ipairs(Plus.CATS) do
      if c.cls and c.cls[cls] then return false end
    end
    return true
  end
  return cls ~= nil and cat.cls and cat.cls[cls] == true
end

-- the service filter cycles through the known services, then "other services"
function Plus.SkillKeys()
  local out = { "all" }
  for _, s in ipairs(Market.SERVICES) do out[#out + 1] = s.key end
  out[#out + 1] = "other"
  return out
end

function Plus.SkillLabel(key)
  if key == "all" then return L["Service: all"] end
  if key == "other" then return L["Service: other"] end
  for _, s in ipairs(Market.SERVICES) do
    if s.key == key then return L["Service: %s"]:format(Market.ServiceName(s)) end
  end
  return L["Service: all"]
end

function Plus.SkillMatch(o, key)
  if not key or key == "all" then return true end
  if o.it then return false end
  local s = Market.ServiceOf(o.txt)
  if key == "other" then return s == nil end
  return s ~= nil and s.key == key
end

Plus.LEVELS = { "any", "now", "soon" }
Plus.LEVEL_LABEL = { any = "Level: any", now = "Level: usable now", soon = "Level: within 5" }

function Plus.LevelMatch(o, mode)
  if not mode or mode == "any" or not o.it then return true end
  local _, _, _, _, minLevel = GuildOS.Compat.GetItemInfo(o.it)
  if type(minLevel) ~= "number" then return true end
  local mine = UnitLevel("player") or 1
  return minLevel <= (mode == "soon" and mine + 5 or mine)
end

----------------------------------------------------------------------
-- Near me: the zone and online state of the poster
----------------------------------------------------------------------
-- 2 = online in my zone, 1 = online, 0 = away
function Plus.Near(name)
  if Short(name) == Me() then return 2 end
  local e = Market.RosterEntry(name)
  if not e or not e.online then return 0 end
  local zone = GetRealZoneText and GetRealZoneText() or nil
  if zone and zone ~= "" and e.zone == zone then return 2 end
  return 1
end

function Plus.ZoneOf(name)
  local e = Market.RosterEntry(name)
  return e and e.zone or nil
end

-- days a member has been away (nil when online or not known)
function Plus.AwayDays(name)
  local e = Market.RosterEntry(name)
  return e and not e.online and e.away or nil
end

function Plus.Stale(o)
  if o.by == Me() or P().staleShow then return false end
  local d = Plus.AwayDays(o.by)
  return d ~= nil and d >= STALE_DAYS
end

----------------------------------------------------------------------
-- History of my posts (relist), templates
----------------------------------------------------------------------
local function EntryOf(o)
  return { txt = o.txt, it = o.it, n = o.n, pr = o.pr, note = o.note, seek = Market.IsRequest(o) or nil, tm = o.tm, t = Now() }
end

function Plus.Remember(o)
  local h = P()
  h.history = h.history or {}
  local e = EntryOf(o)
  for i = #h.history, 1, -1 do
    local x = h.history[i]
    if x.txt == e.txt and (x.seek or false) == (e.seek or false) then table.remove(h.history, i) end
  end
  table.insert(h.history, 1, e)
  while #h.history > HISTORY_MAX do table.remove(h.history) end
end

function Plus.History() return P().history or {} end

function Plus.Templates() local p = P(); p.templates = p.templates or {}; return p.templates end

-- form = { txt, it, n, pr, note, tm }
function Plus.SaveTemplate(form, seek)
  local text = strtrim(form.txt or "")
  if text == "" then return nil, L["Fill in the form first, then save it as a template."] end
  local list = Plus.Templates()
  for i = #list, 1, -1 do
    if list[i].txt == text and (list[i].seek or false) == (seek or false) then table.remove(list, i) end
  end
  if #list >= TEMPLATE_MAX then return nil, L["You can keep %d templates. Remove one first."]:format(TEMPLATE_MAX) end
  table.insert(list, 1, { txt = text:sub(1, 100), it = form.it, n = form.n, pr = form.pr, note = form.note, tm = form.tm, seek = seek or nil })
  return true
end

function Plus.RemoveTemplate(i) table.remove(Plus.Templates(), i) end

----------------------------------------------------------------------
-- Sales, guild averages, price hints
----------------------------------------------------------------------
function Plus.RecordSale(o)
  if not o or o.by ~= Me() or not o.prc or o.prc <= 0 then return end
  local p = P()
  p.sales = p.sales or {}
  for _, s in ipairs(p.sales) do if s.id == o.id then return end end
  p.sales[#p.sales + 1] = { id = o.id, k = Market.ItemKey(o), prc = o.prc, n = o.n or 1, t = Now(), txt = o.txt, seek = Market.IsRequest(o) or nil }
  while #p.sales > SALES_MAX do table.remove(p.sales, 1) end
end

-- the middle price of the sold posts of one item (the guild's sold posts that I still hold, plus mine)
function Plus.GuildAverage(key)
  local list, seen = {}, {}
  local g = Market.G()
  for id, o in pairs(g and g.offers or {}) do
    if o.st == "sold" and o.prc and o.prc > 0 and not Market.IsRequest(o) and Market.ItemKey(o) == key then
      seen[id] = true
      list[#list + 1] = o.prc
    end
  end
  for _, s in ipairs(P().sales or {}) do
    if s.k == key and not s.seek and not seen[s.id] then list[#list + 1] = s.prc end
  end
  if #list == 0 then return nil, 0 end
  table.sort(list)
  local mid = list[math.ceil(#list / 2)]
  return mid, #list
end

local function AuctionPrice(id)
  if Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.GetAuctionPriceByItemID then
    local ok, v = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "OutlawOS", id)
    if ok and type(v) == "number" and v > 0 then return v, "Auctionator" end
  end
  if TSM_API and TSM_API.GetCustomPriceValue then
    local ok, v = pcall(TSM_API.GetCustomPriceValue, "DBMarket", "i:" .. id)
    if ok and type(v) == "number" and v > 0 then return v, "TSM" end
  end
  if Atr_GetAuctionBuyout then
    local ok, name = pcall(GetItemInfo, id)
    if ok and name then
      local ok2, v = pcall(Atr_GetAuctionBuyout, name)
      if ok2 and type(v) == "number" and v > 0 then return v, "Auctionator" end
    end
  end
end

-- { ah, ahFrom, vendor, guild, guildN, suggest, source } for an item number
function Plus.PriceInfo(id)
  if not id then return {} end
  local info = {}
  info.ah, info.ahFrom = AuctionPrice(id)
  local vendor = select(11, GuildOS.Compat.GetItemInfo(id))
  if type(vendor) == "number" and vendor > 0 then info.vendor = vendor end
  info.guild, info.guildN = Plus.GuildAverage("i" .. id)
  if info.guild then info.suggest, info.source = info.guild, L["guild average"]
  elseif info.ah then info.suggest, info.source = math.max(1, math.floor(info.ah * 0.95 / 100) * 100), L["auction house, 5% under"]
  elseif info.vendor then info.suggest, info.source = info.vendor * 2, L["twice the vendor price"] end
  return info
end

function Plus.PriceLine(id)
  local i = Plus.PriceInfo(id)
  local out = {}
  if i.ah then out[#out + 1] = L["AH %s"]:format(Market.FormatPrice(i.ah)) end
  if i.guild then out[#out + 1] = L["guild %s (%d sold)"]:format(Market.FormatPrice(i.guild), i.guildN) end
  if i.vendor then out[#out + 1] = L["vendor %s"]:format(Market.FormatPrice(i.vendor)) end
  return table.concat(out, "  ·  "), i
end

----------------------------------------------------------------------
-- Service terms
----------------------------------------------------------------------
Plus.TERMS = { L["per item"], L["you bring the materials"], L["I bring the materials"], L["per item, you bring the materials"] }
function Plus.TermText(o) return o and o.tm and Plus.TERMS[o.tm] or nil end

----------------------------------------------------------------------
-- Reserving a post for a member
----------------------------------------------------------------------
-- the name a post is reserved for, while the reservation runs; nil for the member it is reserved for
function Plus.ReservedFor(o)
  if o.rsv and (o.rsu or 0) > Now() and o.by ~= Me() and Short(o.rsv) ~= Me() then return o.rsv end
end

-- true when the post is reserved (for anyone, me included)
function Plus.IsReserved(o) return o.rsv ~= nil and (o.rsu or 0) > Now() end

function Plus.Reserve(o, name, days)
  if not o or o.by ~= Me() then return nil, L["That is not your post."] end
  name = Short(strtrim(name or ""))
  if not name or name == "" then return nil, L["Write a member's name."] end
  if name == Me() then return nil, L["That is you."] end
  if not Market.InGuild(name) then return nil, L["%s is not in the guild."]:format(name) end
  Market.Edit(o, { rsv = name, rsu = Now() + math.max(1, math.min(30, days or 2)) * DAY })
  return true
end

function Plus.ClearReserve(o) if o and o.by == Me() then Market.Edit(o, { rsv = false, rsu = false }) end end

----------------------------------------------------------------------
-- Officer pins
----------------------------------------------------------------------
function Plus.CanPin() return GuildOS:IsOfficer() end

function Plus.TogglePin(o)
  if not Plus.CanPin() or not o or o.by ~= Me() then return end
  if o.pin then Market.Edit(o, { pin = false }) return end
  local n = 0
  local g = Market.G()
  for _, x in pairs(g and g.offers or {}) do if x.by == Me() and x.pin and Market.Live(x) then n = n + 1 end end
  if n >= 3 then Say(L["You can pin three posts at a time."]) return end
  Market.Edit(o, { pin = 1 })
end

----------------------------------------------------------------------
-- Thanks
----------------------------------------------------------------------
function Plus.OnWant(w, old)
  if w.th ~= 1 or (old and old.th == 1) then return end
  local g = Market.G()
  local o = g and g.offers[w.o]
  if not o or o.by == w.who then return end
  local p = P()
  p.rep, p.repSeen = p.rep or {}, p.repSeen or {}
  if p.repSeen[w.id] then return end
  p.repSeen[w.id] = true
  p.repN = (p.repN or 0) + 1
  if p.repN > 800 then p.repSeen, p.repN = {}, 0 end
  p.rep[o.by] = (p.rep[o.by] or 0) + 1
  if o.by == Me() then Say(L["%s thanked you for %s."]:format(Market.ColorName(w.who), Market.Label(o))) end
end

-- how many members thanked a member: the tally I kept, or what the answers I hold show now
function Plus.Thanks(name)
  local who = Short(name)
  local n = (P().rep or {})[who] or 0
  local g, live = Market.G(), 0
  for _, w in pairs(g and g.wants or {}) do
    if w.th == 1 then
      local o = g.offers[w.o]
      if o and o.by == who then live = live + 1 end
    end
  end
  return math.max(n, live)
end

-- posts of others that I answered and that were sold since, which I have not thanked yet
function Plus.ToThank()
  local g, out = Market.G(), {}
  for _, o in pairs(g and g.offers or {}) do
    if o.by ~= Me() and o.st == "sold" and not Market.IsRequest(o) then
      local w = Market.WantRec(o, Me())
      if w and w.st == "in" and not w.th then out[#out + 1] = o end
    end
  end
  table.sort(out, function(a, b) return (a.u or 0) > (b.u or 0) end)
  return out
end

----------------------------------------------------------------------
-- The officers' rules: post limits per rank, the do-not-trade list
----------------------------------------------------------------------
local function Rules()
  local data = GuildOS.EKO and GuildOS.EKO.GetShared and GuildOS.EKO:GetShared("marketrules")
  return type(data) == "table" and data or {}
end

function Plus.CapFor(name)
  local base = Market.CAP or 50
  local caps = Rules().caps
  if type(caps) ~= "table" then return base end
  local e = Market.RosterEntry(name)
  local rank = e and e.rank
  if rank == nil and Short(name) == Me() and GuildOS.GetPlayerRankIndex then rank = GuildOS:GetPlayerRankIndex() end
  if rank == nil then return base end
  local v = tonumber(caps[tostring(rank)])
  if not v then return base end
  return math.max(1, math.min(base, math.floor(v)))
end
Market.CapFor = Plus.CapFor

function Plus.SetCap(rank, n)
  if not GuildOS:IsOfficer() then Say(L["Only officers can set post limits."]) return end
  local r = Rules()
  local caps = {}
  for k, v in pairs(r.caps or {}) do caps[k] = v end
  caps[tostring(rank)] = n
  local dnt = r.dnt
  GuildOS.EKO:SetShared("marketrules", { caps = caps, dnt = dnt })
end

function Plus.CapList()
  local out = {}
  local caps = Rules().caps or {}
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  for i = 1, n do
    local name = GuildControlGetRankName and GuildControlGetRankName(i) or ("Rank " .. i)
    out[#out + 1] = { rank = i - 1, name = name, cap = tonumber(caps[tostring(i - 1)]) or (Market.CAP or 50) }
  end
  return out
end

function Plus.DNT(name)
  local d = Rules().dnt
  return type(d) == "table" and d[Short(name or "")] or nil
end

function Plus.DNTList()
  local out = {}
  for who, why in pairs(Rules().dnt or {}) do out[#out + 1] = { who, why } end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  return out
end

function Plus.SetDNT(name, reason)
  if not GuildOS:IsOfficer() then Say(L["Only officers can change the do-not-trade list."]) return false end
  local who = Short(strtrim(name or ""))
  if not who or who == "" then return false end
  local r = Rules()
  local dnt = {}
  for k, v in pairs(r.dnt or {}) do dnt[k] = v end
  if reason == nil then dnt[who] = nil else dnt[who] = (strtrim(reason) ~= "" and strtrim(reason) or L["do not trade"]):sub(1, 80) end
  return GuildOS.EKO:SetShared("marketrules", { caps = r.caps, dnt = dnt })
end

----------------------------------------------------------------------
-- Trade whisper with my zone and meeting spot
----------------------------------------------------------------------
function Plus.WhisperText(o)
  local p = P()
  local base
  if Market.IsRequest(o) then base = L["Hi, I have %s, do you still need it?"]:format(o.txt)
  else base = L["Hi, is your %s still available?"]:format(o.txt) end
  local who = Plus.DNT(o.by)
  if who then Say(L["Officers marked %s as do not trade: %s"]:format(Short(o.by), who)) end
  if Plus.ReservedFor(o) then Say(L["%s is reserved for %s."]:format(Market.Label(o), Plus.ReservedFor(o))) end
  local add = {}
  local zone = GetRealZoneText and GetRealZoneText()
  if p.whisperZone ~= false and zone and zone ~= "" then add[#add + 1] = L["I'm in %s."]:format(zone) end
  if p.meet and p.meet ~= "" then add[#add + 1] = L["I can meet at %s."]:format(p.meet) end
  local text = base
  if #add > 0 then text = base .. " " .. table.concat(add, " ") end
  if #text > 255 then text = base end
  return text
end

----------------------------------------------------------------------
-- Saved searches with alerts
----------------------------------------------------------------------
function Plus.Saved() local p = P(); p.saved = p.saved or {}; return p.saved end

function Plus.SaveSearch(q)
  q = strtrim(q or ""):lower()
  if #q < 2 then return nil, L["Type a search first."] end
  local list = Plus.Saved()
  for _, s in ipairs(list) do if s == q then return nil, L["That search is already saved."] end end
  if #list >= SAVED_MAX then return nil, L["You can keep %d saved searches."]:format(SAVED_MAX) end
  list[#list + 1] = q
  return true
end

function Plus.RemoveSaved(i) table.remove(Plus.Saved(), i) end

function Plus.SavedHit(o)
  local list = P().saved
  if not list or #list == 0 then return false end
  local s = ((o.txt or "") .. " " .. (o.note or "")):lower()
  for _, q in ipairs(list) do
    if s:find(q, 1, true) then return true end
  end
  return false
end

----------------------------------------------------------------------
-- Discord digest
----------------------------------------------------------------------
function Plus.Digest()
  local g = Market.G()
  local items, services, seeks = {}, {}, {}
  for _, o in pairs(g and g.offers or {}) do
    if Market.Live(o) and not Market.IsMuted(o.by) then
      local line = "- " .. ((o.it and o.n and o.n > 1) and (o.n .. "x ") or "") .. o.txt
      if o.tm and Plus.TERMS[o.tm] then line = line .. " (" .. Plus.TERMS[o.tm] .. ")" end
      if o.pr then line = line .. " - " .. o.pr end
      line = line .. " (" .. (Short(o.by) or "?") .. ")"
      if Plus.IsReserved(o) then line = line .. " [reserved]" end
      local key = Market.IsRequest(o) and seeks or (o.it and items or services)
      key[#key + 1] = { line = line, pin = o.pin, c = o.c or 0 }
    end
  end
  local function sorted(t)
    table.sort(t, function(a, b)
      if (a.pin ~= nil) ~= (b.pin ~= nil) then return a.pin ~= nil end
      return a.c > b.c
    end)
  end
  sorted(items); sorted(services); sorted(seeks)
  local out = { "**" .. (GetGuildInfo and GetGuildInfo("player") or "Guild") .. " Marketplace** - " .. date("%b %d") }
  local size = #out[1]
  local function add(title, list)
    if #list == 0 then return end
    out[#out + 1] = ""
    out[#out + 1] = "**" .. title .. "** (" .. #list .. ")"
    size = size + #title + 12
    for i, e in ipairs(list) do
      if size + #e.line + 1 > 3850 then
        out[#out + 1] = "... and " .. (#list - i + 1) .. " more, see the Marketplace tab"
        break
      end
      out[#out + 1] = e.line
      size = size + #e.line + 1
    end
  end
  add(L["Offering: items"], items)
  add(L["Offering: services"], services)
  add(L["Looking for"], seeks)
  if #out == 1 then out[#out + 1] = L["Nothing is posted right now."] end
  return table.concat(out, "\n")
end

----------------------------------------------------------------------
-- Small UI pieces: a menu, a one-line prompt
----------------------------------------------------------------------
local BTN_H = 20

local function CloseMenu()
  if Plus.menu then Plus.menu:Hide() end
  if Plus.catcher then Plus.catcher:Hide() end
end
Plus.CloseMenu = CloseMenu

-- entries: { { text, fn, remove = fn, off = true, head = true, check = true|false }, ... }
function Plus.Menu(anchor, entries, width)
  width = width or 250
  if not Plus.menu then
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:SetFrameLevel(1)
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", CloseMenu)
    catcher:Hide()
    Plus.catcher = catcher
    local f = CreateFrame("Frame", "GuildOSMarketMenu", UIParent, "BackdropTemplate")
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(20)
    f:SetClampedToScreen(true)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.98)
    f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 1)
    f:EnableMouse(true)
    f:Hide()
    f.rows = {}
    Plus.menu = f
  end
  local f = Plus.menu
  for _, r in ipairs(f.rows) do r.main:Hide(); r.x:Hide(); r.head:Hide() end
  local y = -5
  for i, e in ipairs(entries) do
    local r = f.rows[i]
    if not r then
      r = {
        main = UI:CreateButton(f, "", width - 12, BTN_H),
        x = UI:CreateButton(f, "x", 20, BTN_H),
        head = UI:CreateText(f, "", 10, C.textDim.r, C.textDim.g, C.textDim.b),
      }
      f.rows[i] = r
    end
    if e.head then
      r.head:ClearAllPoints()
      r.head:SetPoint("TOPLEFT", 8, y - 3)
      r.head:SetText(e.text)
      r.head:Show()
      y = y - 16
    else
      local label = e.text
      if e.check ~= nil then label = (e.check and "[x]  " or "[  ]  ") .. label end
      r.main:ClearAllPoints()
      r.main:SetPoint("TOPLEFT", 6, y)
      r.main:SetWidth(e.remove and (width - 36) or (width - 12))
      r.main.label:SetText(label)
      r.main.label:SetTextColor(e.off and 0.5 or C.text.r, e.off and 0.5 or C.text.g, e.off and 0.5 or C.text.b)
      r.main:SetScript("OnClick", function()
        if e.off then return end
        CloseMenu()
        if e.fn then GuildOS:SafeCall(e.fn) end
      end)
      r.main:Show()
      if e.remove then
        r.x:ClearAllPoints()
        r.x:SetPoint("LEFT", r.main, "RIGHT", 2, 0)
        r.x:SetScript("OnClick", function() CloseMenu(); GuildOS:SafeCall(e.remove) end)
        r.x:Show()
      end
      y = y - (BTN_H + 2)
    end
  end
  f:SetSize(width, -y + 4)
  f:ClearAllPoints()
  if anchor then
    f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  else
    local x, yy = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, yy / s)
  end
  Plus.catcher:Show()
  f:Show()
end

-- a one-line question: onOk(text)
-- opts.names: a function returning the names to predict from (type a few letters, pick one or press Tab).
-- The Outlaw look for the same one-line question (the Link an Alt mockup): navy frame, gold title, the hint, a
-- gold-edged box, Cancel and a gold OK, and the red X. Same predictions, Tab, Enter and Escape as the plain one.
local function artPrompt(title, hint, default, onOk, max, opts)
  local Art = GuildOS.Art
  local CREAM, GOLD = { 0.98, 0.94, 0.85 }, { 0.98, 0.82, 0.45 }
  local function T(par, size, col, kind, justify)
    local fs = par:CreateFontString(nil, "OVERLAY")
    Art.SetSerif(fs, size, "", kind or "serif")
    fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
    fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    return fs
  end
  local f = Plus.artPrompt
  if not f then
    f = CreateFrame("Frame", "OutlawOSArtPrompt", UIParent)
    f:SetSize(560, 236); f:SetPoint("CENTER", 0, 120)
    f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSArtPrompt") end
    local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
    solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
    Art.Panel(f)
    f.title = T(f, 30, GOLD, "serifBold"); f.title:SetPoint("TOPLEFT", 30, -20); f.title:SetPoint("RIGHT", f, "RIGHT", -64, 0)
    f.hint = T(f, 17, CREAM); f.hint:SetPoint("TOPLEFT", 30, -62); f.hint:SetWidth(500); f.hint:SetWordWrap(true); f.hint:SetJustifyV("TOP")
    local x = CreateFrame("Button", nil, f); x:SetSize(34, 34); x:SetPoint("TOPRIGHT", -12, -12)
    local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
    local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
    x:SetScript("OnClick", function() f:Hide() end)
    f.well = CreateFrame("Frame", nil, f); f.well:SetSize(500, 40)
    local wbg = f.well:CreateTexture(nil, "BACKGROUND"); wbg:SetAllPoints(); wbg:SetColorTexture(0.02, 0.015, 0.01, 0.95)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
      local t = f.well:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.85); t:SetPoint(e[1]); t:SetPoint(e[2])
      if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
    end
    f.box = CreateFrame("EditBox", nil, f.well); f.box:SetAutoFocus(false)
    f.box:SetPoint("TOPLEFT", 12, 0); f.box:SetPoint("BOTTOMRIGHT", -12, 0)
    Art.SetSerif(f.box, 19, "", "serif"); f.box:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
    f.well:EnableMouse(true); f.well:SetScript("OnMouseDown", function() f.box:SetFocus() end)
    local function btn(label, face, col)
      local b = CreateFrame("Button", nil, f); b:SetSize(150, 44)
      b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
      local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
      b.label = T(b, 21, col, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
      return b
    end
    f.ok = btn(L["OK"], "ld_btn_gold", { 0.12, 0.08, 0.03 }); f.ok:SetPoint("BOTTOMRIGHT", -30, 22)
    f.cancel = btn(L["Cancel"], "ld_btn_dark", CREAM); f.cancel:SetPoint("RIGHT", f.ok, "LEFT", -16, 0)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- Predicted names under the box: type a few letters, click one or press Tab for the first.
    local sug = CreateFrame("Frame", nil, f)
    sug:SetFrameStrata("TOOLTIP"); sug:Hide(); sug.items = {}
    local sbg = sug:CreateTexture(nil, "BACKGROUND"); sbg:SetAllPoints(); sbg:SetColorTexture(0.03, 0.05, 0.08, 0.98)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
      local t = sug:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.85); t:SetPoint(e[1]); t:SetPoint(e[2])
      if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
    end
    f.sug = sug
    local function pick(name) f.box:SetText(name); f.box:SetCursorPosition(#name); sug:Hide() end
    local function matches()
      local q = strtrim(f.box:GetText() or ""):lower()
      if q == "" or not f.names then return {} end
      local hits = {}
      for _, nm in ipairs(f.names()) do
        local l = nm:lower()
        local at = l:find(q, 1, true)
        if at and l ~= q then hits[#hits + 1] = { nm = nm, rank = (at == 1) and 0 or 1 } end
      end
      table.sort(hits, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.nm < b.nm end)
      return hits
    end
    f.box:SetScript("OnTextChanged", function(_, userInput)
      if not userInput then return end
      local hits = matches()
      local n = math.min(#hits, 6)
      if n == 0 then sug:Hide() return end
      sug:ClearAllPoints(); sug:SetPoint("TOPLEFT", f.well, "BOTTOMLEFT", 0, -2)
      sug:SetWidth(f.well:GetWidth() or 500); sug:SetHeight(n * 26 + 4)
      sug:SetFrameLevel(f:GetFrameLevel() + 20)
      for i = 1, n do
        local it = sug.items[i]
        if not it then
          it = CreateFrame("Button", nil, sug); it:SetHeight(26)
          it.fs = T(it, 17, CREAM); it.fs:SetPoint("LEFT", 10, 0)
          local hl = it:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(0.85, 0.66, 0.30, 0.2)
          sug.items[i] = it
        end
        it:ClearAllPoints(); it:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 26); it:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 26)
        it.fs:SetText(hits[i].nm)
        it:SetScript("OnClick", function() pick(hits[i].nm) end)
        it:Show()
      end
      for i = n + 1, #sug.items do sug.items[i]:Hide() end
      sug.first = hits[1].nm
      sug:Show()
    end)
    f.box:SetScript("OnTabPressed", function() if sug:IsShown() and sug.first then pick(sug.first) end end)
    f:HookScript("OnHide", function() sug:Hide() end)
    local function go()
      local text = strtrim(f.box:GetText() or "")
      if f.names and text ~= "" then
        local l = text:lower()
        for _, nm in ipairs(f.names()) do if nm:lower() == l then text = nm break end end
      end
      local fn = f.onOk
      f:Hide()
      if fn then GuildOS:SafeCall(fn, text) end
    end
    f.ok:SetScript("OnClick", go)
    f.box:SetScript("OnEnterPressed", go)
    Plus.artPrompt = f
  end
  f.title:SetText(title or "")
  f.hint:SetText(hint or "")
  local hh = math.max(20, math.ceil(f.hint:GetStringHeight() or 20))
  f.well:ClearAllPoints(); f.well:SetPoint("TOPLEFT", 30, -(62 + hh + 14))
  f:SetHeight(62 + hh + 14 + 40 + 22 + 44 + 24)
  f.onOk = onOk
  f.names = opts and opts.names or nil
  f.sug:Hide()
  f.box:SetMaxLetters(max or 80)
  f.box:SetText(default or "")
  f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
  f:SetFrameLevel(math.min(9000, ((GuildOS.MemberDetailFrame and GuildOS.MemberDetailFrame.GetFrameLevel and GuildOS.MemberDetailFrame:GetFrameLevel()) or 100) + 50))
  f:Show(); f:Raise()
  f.box:SetFocus(); f.box:HighlightText()
  return true
end

function Plus.Prompt(title, hint, default, onOk, max, opts)
  local Art = GuildOS.Art
  if Art and Art.Active and Art.Active() and Art.SetSerif and Art.Tex and Art.Panel then
    if Plus.prompt then Plus.prompt:Hide() end
    local ok = pcall(artPrompt, title, hint, default, onOk, max, opts)
    if ok then return end
    if Plus.artPrompt then Plus.artPrompt:Hide() end
  end
  local f = Plus.prompt
  if not f then
    f = UI:CreateDialogFrame("GuildOSMarketPrompt", 360, 130)
    f:ClearAllPoints()
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f.title = UI:CreateTitle(f, "", 14)
    f.title:SetPoint("TOPLEFT", 16, -14)
    f.hint = UI:CreateText(f, "", 11, C.textDim.r, C.textDim.g, C.textDim.b)
    f.hint:SetPoint("TOPLEFT", 16, -40)
    f.hint:SetWidth(328)
    f.hint:SetJustifyH("LEFT")
    f.box = UI:CreateInput(f, 328, 24, { max = 80 })
    f.box:SetPoint("TOPLEFT", 16, -64)
    f.ok = UI:CreateButton(f, L["OK"], 90, 24)
    UI:SetButtonVariant(f.ok, "primary")
    f.ok:SetPoint("BOTTOMRIGHT", -16, 12)
    f.cancel = UI:CreateButton(f, L["Cancel"], 90, 24)
    f.cancel:SetPoint("RIGHT", f.ok, "LEFT", -6, 0)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- Predicted names: a list under the box. Type a few letters, click one or press Tab for the first.
    local sug = CreateFrame("Frame", nil, f, "BackdropTemplate")
    sug:SetFrameStrata("TOOLTIP")
    sug:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    sug:SetBackdropColor(0.07, 0.05, 0.04, 0.98)
    sug:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    sug:Hide()
    sug.items = {}
    f.sug = sug
    local function pick(name)
      f.box:SetText(name)
      f.box:SetCursorPosition(#name)
      sug:Hide()
    end
    local function matches()
      local q = strtrim(f.box:GetText() or ""):lower()
      local source = f.names
      if q == "" or not source then return {} end
      local hits = {}
      for _, nm in ipairs(source()) do
        local l = nm:lower()
        local at = l:find(q, 1, true)
        if at and l ~= q then hits[#hits + 1] = { nm = nm, rank = (at == 1) and 0 or 1 } end
      end
      table.sort(hits, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.nm < b.nm end)
      return hits
    end
    f.box:HookScript("OnTextChanged", function(_, userInput)
      if not userInput then return end
      local hits = matches()
      local n = math.min(#hits, 6)
      if n == 0 then sug:Hide() return end
      sug:ClearAllPoints()
      sug:SetPoint("TOPLEFT", f.box, "BOTTOMLEFT", 0, -2)
      sug:SetWidth(f.box:GetWidth() or 328)
      sug:SetHeight(n * 20 + 4)
      sug:SetFrameLevel(f:GetFrameLevel() + 20)
      for i = 1, n do
        local it = sug.items[i]
        if not it then
          it = CreateFrame("Button", nil, sug)
          it:SetHeight(20)
          it.fs = UI:CreateText(it, "", 11, C.text.r, C.text.g, C.text.b)
          it.fs:SetPoint("LEFT", 6, 0)
          local hl = it:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.12)
          sug.items[i] = it
        end
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20); it:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 20)
        it.fs:SetText(hits[i].nm)
        it:SetScript("OnClick", function() pick(hits[i].nm) end)
        it:Show()
      end
      for i = n + 1, #sug.items do sug.items[i]:Hide() end
      sug.first = hits[1].nm
      sug:Show()
    end)
    f.box:SetScript("OnTabPressed", function() if sug:IsShown() and sug.first then pick(sug.first) end end)
    f:HookScript("OnHide", function() sug:Hide() end)
    local function go()
      local text = strtrim(f.box:GetText() or "")
      -- a name typed in any case becomes the roster's own spelling
      if f.names and text ~= "" then
        local l = text:lower()
        for _, nm in ipairs(f.names()) do if nm:lower() == l then text = nm break end end
      end
      local fn = f.onOk
      f:Hide()
      if fn then GuildOS:SafeCall(fn, text) end
    end
    f.ok:SetScript("OnClick", go)
    f.box:SetScript("OnEnterPressed", go)
    Plus.prompt = f
  end
  f.title:SetText(title)
  f.hint:SetText(hint or "")
  f.onOk = onOk
  f.names = opts and opts.names or nil
  if f.sug then f.sug:Hide() end
  f.box:SetMaxLetters(max or 80)
  f.box:SetText(default or "")
  -- Open above whatever asked: the member card and other art windows sit on the same strata and keep
  -- themselves on top, so the prompt raises itself past them every time it opens.
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:SetFrameLevel(math.min(9000, ((GuildOS.MemberDetailFrame and GuildOS.MemberDetailFrame.GetFrameLevel and GuildOS.MemberDetailFrame:GetFrameLevel()) or 100) + 50))
  f:Show()
  f:Raise()
  f.box:SetFocus()
  f.box:HighlightText()
end

----------------------------------------------------------------------
-- Post from the bags
----------------------------------------------------------------------
local function BagSlots()
  local C_Cont = C_Container
  local num = (C_Cont and C_Cont.GetContainerNumSlots) or GetContainerNumSlots
  local get = (C_Cont and C_Cont.GetContainerItemInfo) or GetContainerItemInfo
  return num, get, C_Cont ~= nil
end

-- what can be traded from my bags: { id, count, link, name, quality, vendor }
function Plus.BagItems()
  local num, get, new = BagSlots()
  if not num or not get then return {} end
  local byId, out = {}, {}
  for bag = 0, 4 do
    for slot = 1, (num(bag) or 0) do
      local id, count, bound, link, quality
      if new then
        local info = get(bag, slot)
        if info then id, count, bound, link, quality = info.itemID, info.stackCount, info.isBound, info.hyperlink, info.quality end
      else
        local _, c, _, q, _, _, l, _, _, i = get(bag, slot)
        id, count, link, quality = i, c, l, q
      end
      if id and not bound and (quality or 1) >= 1 then
        local cls = ItemClass(id)
        if cls ~= 12 then
          local e = byId[id]
          if e then e.count = e.count + (count or 1)
          else
            local name = GuildOS.Compat.GetItemInfo(id)
            e = { id = id, count = count or 1, link = link, name = name or ("item:" .. id), quality = quality }
            e.vendor = select(11, GuildOS.Compat.GetItemInfo(id))
            byId[id] = e
            out[#out + 1] = e
          end
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
    return tostring(a.name) < tostring(b.name)
  end)
  return out
end

local BAG_ROWS = 14
function Plus.ShowBags(onDone)
  local f = Plus.bags
  if not f then
    f = UI:CreateDialogFrame("GuildOSMarketBags", 440, 440)
    f.title = UI:CreateTitle(f, L["Post from my bags"], 15)
    f.title:SetPoint("TOPLEFT", 16, -14)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() f:Hide() end)
    f.sub = UI:CreateText(f, L["Items that are not soulbound. Click to pick, then Post. Prices come from the price hint."], 10,
      C.textDim.r, C.textDim.g, C.textDim.b)
    f.sub:SetPoint("TOPLEFT", 16, -38)
    f.sub:SetWidth(408)
    f.sub:SetJustifyH("LEFT")
    f.scroll, f.content = UI:CreateScrollFrame(f, "GuildOSMarketBagScroll")
    f.scroll:SetPoint("TOPLEFT", 12, -68)
    f.scroll:SetPoint("BOTTOMRIGHT", -12, 50)
    UI:BindScrollChildWidth(f.scroll, f.content)
    f.rows = {}
    f.msg = UI:CreateText(f, "", 11, C.warn.r, C.warn.g, C.warn.b)
    f.msg:SetPoint("BOTTOMLEFT", 16, 18)
    f.msg:SetWidth(180)
    f.msg:SetJustifyH("LEFT")
    f.post = UI:CreateButton(f, L["Post"], 90, 24)
    UI:SetButtonVariant(f.post, "primary")
    f.post:SetPoint("BOTTOMRIGHT", -14, 12)
    f.all = UI:CreateButton(f, L["Pick all"], 80, 24)
    f.all:SetPoint("RIGHT", f.post, "LEFT", -6, 0)
    f.none = UI:CreateButton(f, L["Clear"], 70, 24)
    f.none:SetPoint("RIGHT", f.all, "LEFT", -6, 0)
    Plus.bags = f
  end
  f.items, f.pick = Plus.BagItems(), {}
  local function paint()
    local picked = 0
    for i, e in ipairs(f.items) do
      local row = f.rows[i]
      if not row then
        row = UI:CreateButton(f.content, "", 380, 22)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
        f.rows[i] = row
      end
      local on = f.pick[e.id]
      if on then picked = picked + 1 end
      row.label:SetText((on and "[x]  " or "[  ]  ") .. (e.link or e.name) .. (e.count > 1 and ("  x" .. e.count) or ""))
      row:SetScript("OnClick", function() f.pick[e.id] = (not f.pick[e.id]) or nil; paint() end)
      row:Show()
    end
    for i = #f.items + 1, #f.rows do f.rows[i]:Hide() end
    f.content:SetHeight(math.max(1, #f.items * 24))
    f.post.label:SetText(picked > 0 and (L["Post"] .. " " .. picked) or L["Post"])
  end
  f.all:SetScript("OnClick", function() for _, e in ipairs(f.items) do f.pick[e.id] = true end paint() end)
  f.none:SetScript("OnClick", function() wipe(f.pick) paint() end)
  f.post:SetScript("OnClick", function()
    local made, why = 0, nil
    for _, e in ipairs(f.items) do
      if f.pick[e.id] then
        local info = Plus.PriceInfo(e.id)
        local price = info.suggest and Market.FormatPrice(info.suggest) or ""
        local o, err = Market.Create(e.link or e.name, e.count, price, "", e.id, false)
        if o then made = made + 1 else why = err break end
      end
    end
    if why then f.msg:SetText(why) paint() return end
    Say(L["Posted %d items from your bags."]:format(made))
    f:Hide()
    if onDone then onDone() end
  end)
  f.msg:SetText(#f.items == 0 and L["Nothing tradeable in your bags."] or "")
  paint()
  f:Show()
end

----------------------------------------------------------------------
-- History window: my sales, and the posts I could thank
----------------------------------------------------------------------
function Plus.ShowHistory()
  local f = Plus.hist
  if not f then
    f = UI:CreateDialogFrame("GuildOSMarketHistory", 480, 420)
    f.title = UI:CreateTitle(f, L["Sales and thanks"], 15)
    f.title:SetPoint("TOPLEFT", 16, -14)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() f:Hide() end)
    f.scroll, f.content = UI:CreateScrollFrame(f, "GuildOSMarketHistScroll")
    f.scroll:SetPoint("TOPLEFT", 12, -44)
    f.scroll:SetPoint("BOTTOMRIGHT", -12, 12)
    UI:BindScrollChildWidth(f.scroll, f.content)
    f.lines = {}
    f.btns = {}
    Plus.hist = f
  end
  local function line(i)
    local fs = f.lines[i]
    if not fs then
      fs = UI:CreateText(f.content, "", 11, C.text.r, C.text.g, C.text.b)
      fs:SetJustifyH("LEFT")
      fs:SetWordWrap(false)
      f.lines[i] = fs
    end
    return fs
  end
  local function paint()
    for _, fs in ipairs(f.lines) do fs:Hide() end
    for _, b in ipairs(f.btns) do b:Hide() end
    local n, y = 0, 0
    local function add(text, thankFor)
      n = n + 1
      local fs = line(n)
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", 4, -y)
      fs:SetWidth(thankFor and 330 or 430)
      fs:SetText(text)
      fs:Show()
      if thankFor then
        local b = f.btns[n]
        if not b then b = UI:CreateButton(f.content, L["Thank"], 70, 20); f.btns[n] = b end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 346, -(y - 2))
        b:SetScript("OnClick", function() Market.Thank(thankFor); paint() end)
        b:Show()
      end
      y = y + 24
    end
    local thank = Plus.ToThank()
    add("|cffd9a84fPosts you answered that were sold|r")
    if #thank == 0 then add("|cff888888None waiting. Answer a post, and when it is sold you can thank the poster here.|r") end
    for _, o in ipairs(thank) do
      add(Market.ColorName(o.by) .. "  " .. (o.txt or "?") .. (o.pr and ("  " .. o.pr) or ""), o)
    end
    y = y + 8
    add("|cffd9a84fYour sales|r")
    local sales = P().sales or {}
    if #sales == 0 then add("|cff888888Sales you mark with a price are listed here.|r") end
    local total = 0
    for i = #sales, 1, -1 do
      local s = sales[i]
      if not s.seek then total = total + s.prc end
    end
    if #sales > 0 then add(L["%d sales, %s in all."]:format(#sales, Market.FormatPrice(total) or "0c")) end
    for i = #sales, math.max(1, #sales - 40), -1 do
      local s = sales[i]
      add(GuildOS:TimeAgo(s.t) .. "   " .. (s.txt or "?") .. "   |cffd9a84f" .. (Market.FormatPrice(s.prc) or "") .. "|r")
    end
    f.content:SetHeight(math.max(1, y))
  end
  f.refresh = paint
  paint()
  f:Show()
end

----------------------------------------------------------------------
-- Commands: /outlawos market ...
----------------------------------------------------------------------
function Plus.Command(rest)
  rest = strtrim(rest or "")
  local sub, args = rest:match("^(%S+)%s*(.-)$")
  sub = (sub or ""):lower()
  local p = P()
  if sub == "ally" then
    -- alliance sharing is always on; there is no switch to turn it off
    Say(L["Alliance Marketplace is on for every guild in the alliance."])
  elseif sub == "meet" then
    p.meet = args ~= "" and args:sub(1, 60) or nil
    Say(p.meet and L["Your whispers now say you can meet at %s."]:format(p.meet) or L["Meeting spot cleared."])
  elseif sub == "zone" then
    p.whisperZone = not (args:lower() == "off")
    Say(p.whisperZone and L["Whispers from the Marketplace now say what zone you are in."] or L["Whispers from the Marketplace no longer say your zone."])
  elseif sub == "stale" then
    p.staleShow = args:lower() == "show"
    Say(p.staleShow and L["Posts from members away 14+ days are shown."] or L["Posts from members away 14+ days are hidden."])
    Market.Changed()
  elseif sub == "digest" then
    GuildOS:ShowExportPopup(L["Marketplace summary"], Plus.Digest(), 400)
  elseif sub == "cap" then
    local r, n = args:match("^(%d+)%s+(%d+)$")
    if args:lower() == "list" or args == "" then
      for _, e in ipairs(Plus.CapList()) do Say(("%d  %s: %d posts"):format(e.rank, e.name, e.cap)) end
      Say(L["Set one with /outlawos market cap <rank number> <posts>."])
    elseif r then
      Plus.SetCap(tonumber(r), math.max(1, math.min(Market.CAP or 50, tonumber(n))))
    else
      Say(L["Usage: /outlawos market cap list, or cap <rank number> <posts>"])
    end
  elseif sub == "dnt" then
    local verb, who, why = args:match("^(%S+)%s*(%S*)%s*(.-)$")
    verb = (verb or ""):lower()
    if verb == "add" and who ~= "" then
      if Plus.SetDNT(who, why) then Say(L["%s is on the do-not-trade list."]:format(Short(who))) end
    elseif verb == "remove" and who ~= "" then
      if Plus.SetDNT(who, nil) then Say(L["%s is off the do-not-trade list."]:format(Short(who))) end
    else
      local list = Plus.DNTList()
      if #list == 0 then Say(L["The do-not-trade list is empty."]) end
      for _, e in ipairs(list) do Say(e[1] .. ": " .. e[2]) end
      if GuildOS:IsOfficer() then Say(L["Officers: /outlawos market dnt add <name> <reason>, or dnt remove <name>"]) end
    end
  else
    Say(L["Marketplace commands: meet <place>, zone on|off, stale show|hide, digest, cap list|<rank> <posts>, dnt [add|remove <name>]"])
  end
end
