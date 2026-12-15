----------------------------------------------------------------------
-- OutlawOS - Festivals: the seasonal events and where they show
--
-- Each festival (Winter Veil, Outlaws' New Year, Lunar New Year, Love Is in the Air) has its own module and screen. When one is
-- running it has its own tab. When two or more run at once, they share one Festivals tab instead, with a
-- sub-tab each, so the bar does not grow a tab per holiday. The tabs change over by themselves when a
-- festival starts or ends (checked every 30 seconds), and a preview changes them at once.
----------------------------------------------------------------------
local F = {}
GuildOS.Festivals = F

-- In date order through the year's end: the first running one is the Festivals tab's first sub-tab.
F.LIST = {
    { id = "love",       label = "Love Is in the Air", icon = "navicon_love",
      mod = function() return GuildOS.LoveIsInTheAir end, panel = function() return GuildOS.LoveIsInTheAirPanel end },
    { id = "lunar",      label = "Lunar New Year",     icon = "navicon_lunar",
      mod = function() return GuildOS.LunarNewYear end, panel = function() return GuildOS.LunarNewYearPanel end },
    { id = "egghunt",    label = "Egg Hunt",           icon = "navicon_egg",
      mod = function() return GuildOS.EggHunt end, panel = function() return GuildOS.EggHuntPanel end },
    { id = "childrensweek", label = "Children's Week", icon = "navicon_cw",
      mod = function() return GuildOS.ChildrensWeek end, panel = function() return GuildOS.ChildrensWeekPanel end },
    { id = "midsummer",  label = "Midsummer",          icon = "navicon_ms",
      mod = function() return GuildOS.Midsummer end, panel = function() return GuildOS.MidsummerPanel end },
    { id = "winterveil", label = "Winter Veil",        icon = "navicon_veil",
      mod = function() return GuildOS.WinterVeil end, panel = function() return GuildOS.WinterVeilPanel end },
    { id = "newyear",    label = "New Year",           icon = "navicon_newyear",
      mod = function() return GuildOS.NewYear end, panel = function() return GuildOS.NewYearPanel end },
}
F.BY_ID = {}
for _, d in ipairs(F.LIST) do F.BY_ID[d.id] = d end

function F:IsRunning(id)
    local d = self.BY_ID[id]
    local m = d and d.mod()
    if not m or not m.Visible then return false end
    local ok, v = pcall(m.Visible, m)
    return ok and v and true or false
end

function F:Active()
    local out = {}
    for _, d in ipairs(self.LIST) do if self:IsRunning(d.id) then out[#out + 1] = d end end
    return out
end
function F:Count() return #self:Active() end
-- Shared: more than one running.
function F:Shared() return self:Count() >= 2 end

-- The officers' event health view (/outlawos event): each running festival's progress, and which OutlawOS
-- versions the guild is on, since a festival fix only helps the players who have it.
local function sizeOf(t) local n = 0; for _ in pairs(type(t) == "table" and t or {}) do n = n + 1 end; return n end
function F:HealthLines()
    local L = {}
    local active = self:Active()
    if #active == 0 then L[#L + 1] = "No festival is running right now." end
    for _, d in ipairs(active) do
        L[#L + 1] = "== " .. d.label .. " =="
        local m = d.mod()
        local ok, lines = false, nil
        if m and m.Health then ok, lines = pcall(m.Health, m) end
        if ok and type(lines) == "table" then
            for _, l in ipairs(lines) do L[#L + 1] = l end
        elseif m and m.Store then
            -- no view of its own: how much of each kind this client holds
            local okS, s = pcall(m.Store, m)
            local parts = {}
            if okS and type(s) == "table" then
                for k, v in pairs(s) do if type(v) == "table" and k:sub(1, 1) ~= "_" then parts[#parts + 1] = k .. " " .. sizeOf(v) end end
            end
            table.sort(parts)
            L[#L + 1] = #parts > 0 and ("Held here: " .. table.concat(parts, ", ")) or "Nothing held yet."
        end
        L[#L + 1] = ""
    end
    -- versions, from the check-ins of the last two weeks
    local EKO = GuildOS.EKO
    local db = EKO and EKO.DB and EKO:DB()
    local parse = EKO and EKO.ParseVersion
    if db and parse then
        local recent = ((GetServerTime and GetServerTime()) or time()) - (EKO.PATCH_RECENT_DAYS or 14) * 86400
        local byV, newest, newestNum, total = {}, nil, -1, 0
        for name, rec in pairs(db.patchUsers or {}) do
            if type(rec) == "table" and (rec.at or 0) >= recent then
                total = total + 1
                local v = tostring(rec.v or "?")
                byV[v] = byV[v] or {}
                table.insert(byV[v], name)
                local n = parse(v)
                if n and n > newestNum then newestNum, newest = n, v end
            end
        end
        L[#L + 1] = "== OutlawOS versions (checked in within 2 weeks: " .. total .. ") =="
        local vs = {}
        for v in pairs(byV) do vs[#vs + 1] = v end
        table.sort(vs, function(a, b) return (parse(a) or 0) > (parse(b) or 0) end)
        for _, v in ipairs(vs) do L[#L + 1] = string.format("%s: %d", v, #byV[v]) end
        if newest then
            local behind = {}
            for _, v in ipairs(vs) do if v ~= newest then for _, n in ipairs(byV[v]) do behind[#behind + 1] = n end end end
            table.sort(behind)
            if #behind > 0 then
                L[#L + 1] = string.format("Not on %s (%d): %s", newest, #behind, table.concat(behind, ", ", 1, math.min(#behind, 60)) .. (#behind > 60 and ", ..." or ""))
            end
        end
        L[#L + 1] = "Your own client: " .. tostring(GuildOS.VERSION)
    end
    return L
end

-- Open a festival's screen, in its own tab or under Festivals.
function F:Open(id)
    local UI = GuildOS.UI
    if not (UI and UI.OpenWindow) then return false end
    if self:Shared() then return UI:OpenWindow("festivals", id) end
    return UI:OpenWindow(id)
end

-- The bar follows the running set; a reader of a festival's own tab follows it into Festivals and back.
local lastSig
function F:Check()
    local ids = {}
    for _, d in ipairs(self:Active()) do ids[#ids + 1] = d.id end
    local sig = table.concat(ids, ",")
    if sig == lastSig then return end
    local was = lastSig
    lastSig = sig
    if was == nil then return end
    local UI = GuildOS.UI
    local win = GuildOS.RosterFrame
    local open = win and win:IsShown() and win.activeTab
    if UI and UI.OnFeatureToggled then pcall(UI.OnFeatureToggled, UI) end
    if open and win:IsShown() then
        if self.BY_ID[open] and self:Shared() and self:IsRunning(open) then pcall(UI.OpenWindow, UI, "festivals", open)
        elseif open == "festivals" and not self:Shared() then
            local only = self:Active()[1]
            if only then pcall(UI.OpenWindow, UI, only.id) end
        end
    end
end
if C_Timer and C_Timer.NewTicker then
    GuildOS.Compat.NewIdleTicker(30, function() pcall(F.Check, F) end)
end

----------------------------------------------------------------------
-- The Festivals tab: a sub-tab per running festival, each screen built the first time it is shown
----------------------------------------------------------------------
local P = {}
GuildOS.FestivalsPanel = P

function P:Build(panel)
    local UI = GuildOS.UI
    local SUB_H = 32
    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", 0, 0); bar:SetPoint("TOPRIGHT", 0, 0); bar:SetHeight(SUB_H)
    UI:StyleSubTabBar(bar)
    local hosts, btns, built, current = {}, {}, {}, nil

    for _, d in ipairs(F.LIST) do
        local host = CreateFrame("Frame", nil, panel)
        host:SetPoint("TOPLEFT", 0, -SUB_H - 4); host:SetPoint("BOTTOMRIGHT", 0, 0)
        host:Hide()
        hosts[d.id] = host
        local icon = GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and ("Interface\\AddOns\\OutlawOS\\Media\\" .. d.icon) or nil
        local b = UI:CreateTab(bar, d.label, 150, true, icon)
        b.key = d.id
        b:SetScript("OnClick", function() P.Select(d.id) end)
        b:Hide()
        btns[#btns + 1] = b
    end

    local function layout()
        local prev
        for _, b in ipairs(btns) do
            local on = F:IsRunning(b.key)
            b:SetShown(on)
            if on then
                b:ClearAllPoints()
                -- The Outlaw look's crest hangs over the bar's left end: the first sub-tab starts clear of it.
                local x0 = (GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active()) and 172 or 4
                if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", bar, "LEFT", x0, 0) end
                prev = b
            end
        end
    end

    function P.Select(id)
        if not (id and F:IsRunning(id)) then
            local first = F:Active()[1]
            id = first and first.id
        end
        if not id then return end
        current = id
        if not built[id] then
            local mp = F.BY_ID[id].panel()
            if mp and mp.Build then
                local ok, err = pcall(mp.Build, mp, hosts[id])
                if not ok then GuildOS:Print("Festivals: " .. tostring(err)) end
            end
            built[id] = true
        else
            local mp = F.BY_ID[id].panel()
            if mp and mp.Refresh then pcall(mp.Refresh, mp) end
        end
        for k, h in pairs(hosts) do h:SetShown(k == id) end
        for _, b in ipairs(btns) do b:SetActive(b.key == id) end
    end
    panel.SelectSub = function(sub) layout(); P.Select(sub) end
    panel:HookScript("OnShow", function() layout(); P.Select(current) end)
    layout()
    P.Select(current)
    return panel
end

----------------------------------------------------------------------
-- Guildmate names as you type: a list under a name box, best matches first (a name that starts with the
-- text, then any of its words; online before offline). Up and Down pick, Tab or Enter takes the picked one,
-- a click takes any. `opts.source` can give the names instead of the roster (a preview's made-up Outlaws).
----------------------------------------------------------------------
function F.AttachNameSuggest(box, opts)
    opts = opts or {}
    local ROWS, ROW_H = 6, 24
    local pop = CreateFrame("Frame", nil, box, "BackdropTemplate")
    pop:SetFrameStrata(opts.strata or "DIALOG")
    pop:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2); pop:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2)
    pop:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    pop:SetBackdropColor(0.04, 0.05, 0.08, 0.97); pop:SetBackdropBorderColor(0.85, 0.66, 0.31, 0.9)
    pop:Hide()
    local rows, list, sel = {}, {}, 1
    local function me() return (GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or ""):lower() end
    local function names()
        if opts.source then local ok, l = pcall(opts.source); if ok and type(l) == "table" then return l end end
        local out = {}
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local full, _, _, _, _, _, _, _, online, _, cls = GetGuildRosterInfo(i)
            if full then out[#out + 1] = { name = full:match("^([^-]+)") or full, cls = cls, online = online and true or false } end
        end
        return out
    end
    local function paint()
        for i, r in ipairs(rows) do r.hl:SetShown(i == sel) end
    end
    local function take(i)
        local e = list[i]
        if not e then return end
        box:SetText(e.name); box:SetCursorPosition(#e.name)
        pop:Hide()
        if opts.onPick then pcall(opts.onPick, e) end
    end
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, pop)
        r:SetHeight(ROW_H); r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW_H); r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * ROW_H)
        r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetTexture("Interface\\Buttons\\WHITE8x8"); r.hl:SetVertexColor(0.85, 0.66, 0.31, 0.25)
        r.txt = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); r.txt:SetPoint("LEFT", 8, 0); r.txt:SetJustifyH("LEFT")
        r.note = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); r.note:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnEnter", function() sel = i; paint() end)
        r:SetScript("OnMouseDown", function() take(i) end)
        rows[i] = r
    end
    local function refresh(text)
        text = (text or ""):lower():gsub("^%s+", "")
        list = {}
        if text == "" then pop:Hide(); return end
        local mine = me()
        local starts, words = {}, {}
        for _, e in ipairs(names()) do
            local n = e.name:lower()
            if (opts.includeMe or n ~= mine) and n ~= text then
                if n:sub(1, #text) == text then starts[#starts + 1] = e
                elseif n:find("%s" .. text:gsub("%p", "%%%0"), 1) then words[#words + 1] = e end
            end
        end
        local function order(a, b)
            if (a.online and true or false) ~= (b.online and true or false) then return a.online and true or false end
            return a.name < b.name
        end
        table.sort(starts, order); table.sort(words, order)
        for _, e in ipairs(starts) do if #list < ROWS then list[#list + 1] = e end end
        for _, e in ipairs(words) do if #list < ROWS then list[#list + 1] = e end end
        if #list == 0 then pop:Hide(); return end
        sel = 1
        for i, r in ipairs(rows) do
            local e = list[i]
            r:SetShown(e ~= nil)
            if e then
                local cc = e.cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.cls]
                r.txt:SetText(cc and string.format("|cff%02x%02x%02x%s|r", cc.r * 255, cc.g * 255, cc.b * 255, e.name) or e.name)
                r.note:SetText(e.online and "|cff73d973online|r" or "")
            end
        end
        pop:SetHeight(#list * ROW_H + 2)
        paint(); pop:Show()
    end
    box:HookScript("OnTextChanged", function(self_, user) if user then refresh(self_:GetText()) end end)
    box:HookScript("OnEditFocusLost", function() C_Timer.After(0.15, function() pop:Hide() end) end)
    box:HookScript("OnTabPressed", function() if pop:IsShown() then take(sel) end end)
    box:HookScript("OnEnterPressed", function() if pop:IsShown() then take(sel) end end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not pop:IsShown() then return end
        if key == "DOWN" then sel = math.min(#list, sel + 1) elseif key == "UP" then sel = math.max(1, sel - 1) end
        paint()
    end)
    box:HookScript("OnEscapePressed", function() pop:Hide() end)
    return pop
end
