----------------------------------------------------------------------
-- OutlawOS - Location of the Week, queued ahead (2.01.00)
-- An officer pastes the next weeks' Location of the Week text now; it is shared with the other officers, and the
-- first officer client online in a new week with nothing posted posts that week's text by itself (the same save
-- the Location of the Week page does). For when the Guild Master is away.
--   /outlawos lotw queue          paste a week ahead
--   /outlawos lotw queue list     what is queued
--   /outlawos lotw queue clear N  take week N out (N from the list)
----------------------------------------------------------------------
local Q = {}
GuildOS.LotwQueue = Q
local DAY = 86400
local KIND = "lotwq"
Q.MAX_WEEKS, Q.MAX_CHARS = 8, 4000

local function EKO() return GuildOS.EKO end
local function now() return (GetServerTime and GetServerTime()) or time() end

-- { [weekStart as text] = text }, as the officers share it.
function Q:Map()
    local E = EKO()
    local d = E and E.GetShared and E:GetShared(KIND)
    return type(d) == "table" and d or {}
end

function Q:List()
    local out = {}
    for ws, text in pairs(self:Map()) do
        local t = tonumber(ws)
        if t and type(text) == "string" and text ~= "" then out[#out + 1] = { ws = t, text = text } end
    end
    table.sort(out, function(a, b) return a.ws < b.ws end)
    return out
end

-- The start of the Location of the Week `n` weeks from the current one.
function Q:WeekStart(n)
    local E = EKO()
    return E:LotwWeekStart() + (n or 0) * 7 * DAY
end

function Q:Set(n, text)
    local E = EKO()
    if not (E and E.SetShared and E.LotwWeekStart) then return false, "OutlawOS is still loading." end
    if not GuildOS:IsOfficer() then return false, "Only officers can queue a week." end
    n = math.floor(tonumber(n) or 0)
    if n < 1 or n > self.MAX_WEEKS then return false, "Pick 1 to " .. self.MAX_WEEKS .. " weeks ahead." end
    text = strtrim(text or "")
    if text == "" then return false, "Paste the week's text first." end
    if #text > self.MAX_CHARS then return false, "That is too long (" .. self.MAX_CHARS .. " characters at most)." end
    local map = {}
    for k, v in pairs(self:Map()) do map[k] = v end
    local ws = self:WeekStart(n)
    for k in pairs(map) do if math.abs((tonumber(k) or 0) - ws) < 3.5 * DAY then map[k] = nil end end   -- one per week
    map[tostring(ws)] = text
    local list = {}
    for k in pairs(map) do list[#list + 1] = tonumber(k) end
    table.sort(list)
    while #list > self.MAX_WEEKS do map[tostring(list[1])] = nil; table.remove(list, 1) end
    return E:SetShared(KIND, map, "NORMAL"), "Queued for the week starting " .. date("%a %d %b", ws) .. "."
end

function Q:Clear(i)
    local list = self:List()
    local e = list[tonumber(i) or 0]
    if not e then return false, "No such week in the list." end
    local map = {}
    for k, v in pairs(self:Map()) do if tonumber(k) ~= e.ws then map[k] = v end end
    return EKO():SetShared(KIND, map, "NORMAL"), "Removed the week starting " .. date("%a %d %b", e.ws) .. "."
end

-- An officer client, a new week, nothing posted: post the queued text for this week.
function Q:Tick()
    local E = EKO()
    if not (E and E.Lotw and E.SaveLotw and E.LotwWeekStart and GuildOS:IsOfficer()) then return end
    local cur = E:LotwWeekStart()
    local l = E:Lotw()
    if l and l.text and strtrim(l.text) ~= "" then return end          -- this week is already posted
    for _, e in ipairs(self:List()) do
        if math.abs(e.ws - cur) < 3.5 * DAY then
            local ok = pcall(E.SaveLotw, E, e.text)
            if ok then
                local map = {}
                for k, v in pairs(self:Map()) do if tonumber(k) ~= e.ws then map[k] = v end end
                E:SetShared(KIND, map, "NORMAL")
                GuildOS:Print("Location of the Week: posted this week's queued text.")
            end
            return
        end
    end
end

function Q:Describe()
    local list = self:List()
    if #list == 0 then GuildOS:Print("Nothing queued. /outlawos lotw queue to add a week.") return end
    for i, e in ipairs(list) do
        local first = e.text:match("[^\n]+") or ""
        GuildOS:Print(i .. ". Week of " .. date("%a %d %b", e.ws) .. ": " .. first:sub(1, 60))
    end
end

function Q:ShowEditor()
    local UI, C = GuildOS.UI, GuildOS.Colors
    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "OutlawOSLotwQueue", UIParent, "BackdropTemplate")
        f:SetSize(520, 380); f:SetPoint("CENTER")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(f) })
        f:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        UI:StylePopup(f, { closeOnEscape = true })
        f:SetFrameStrata("DIALOG"); f:SetMovable(true); f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(s) s:StartMoving() end)
        f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
        local title = UI:CreateTitle(f, "Queue a Location of the Week", 15); title:SetPoint("TOPLEFT", 16, -14)
        local close = UI:CreateCloseButton(f); close:SetPoint("TOPRIGHT", -8, -8); close:SetScript("OnClick", function() f:Hide() end)
        local note = UI:CreateText(f, "Paste the week's post, in the same format as on the Location of the Week page. It goes up by itself when the week starts, the first time an officer is online.", 10, C.silver.r, C.silver.g, C.silver.b)
        note:SetPoint("TOPLEFT", 16, -40); note:SetPoint("TOPRIGHT", -16, -40); note:SetJustifyH("LEFT")
        local wl = UI:CreateText(f, "Weeks from now (1 = next week):", 11, C.text.r, C.text.g, C.text.b); wl:SetPoint("TOPLEFT", 16, -82)
        local wk = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        wk:SetSize(40, 20); wk:SetPoint("LEFT", wl, "RIGHT", 12, 0); wk:SetAutoFocus(false); wk:SetNumeric(true); wk:SetMaxLetters(1); wk:SetText("1")
        f.weeks = wk
        local box = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        box:SetPoint("TOPLEFT", 16, -108); box:SetPoint("BOTTOMRIGHT", -16, 52)
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(box) })
        box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
        box:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.5)
        box:SetMultiLine(true); GuildOS:ApplyFont(box, 10)
        box:SetTextColor(C.text.r, C.text.g, C.text.b); box:SetTextInsets(6, 6, 6, 6); box:SetAutoFocus(false)
        box:SetMaxLetters(Q.MAX_CHARS)
        box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
        f.box = box
        local go = UI:CreateButton(f, "Queue this week", 160, 26); go:SetPoint("BOTTOM", 0, 14)
        go:SetScript("OnClick", function()
            local ok, msg = Q:Set(tonumber(wk:GetText()), box:GetText())
            GuildOS:Print(ok and msg or ("|cffFF4444" .. tostring(msg) .. "|r"))
            if ok then box:SetText(""); f:Hide() end
        end)
        self.frame = f
    end
    f.box:SetText(""); f:Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(120, function() pcall(Q.Tick, Q) end)
        if C_Timer.NewTicker then C_Timer.NewTicker(900, function() pcall(Q.Tick, Q) end) end
    end
end)
