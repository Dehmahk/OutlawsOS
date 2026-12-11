----------------------------------------------------------------------
-- OutlawOS - Festivals: the seasonal events and where they show
--
-- Each festival (Winter Veil, Lunar New Year, Love Is in the Air) has its own module and screen. When one is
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
    { id = "winterveil", label = "Winter Veil",        icon = "navicon_veil",
      mod = function() return GuildOS.WinterVeil end, panel = function() return GuildOS.WinterVeilPanel end },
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
    C_Timer.NewTicker(30, function() pcall(F.Check, F) end)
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
