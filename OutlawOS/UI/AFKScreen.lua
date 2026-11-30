----------------------------------------------------------------------
-- OutlawOS - AFK screen
-- When you go AFK this covers the screen with the guild's banner, a clock and how long you have been
-- away, this week's Bounty Board and raffle, the guild chat you are missing and the latest guild news
-- (joins and promotions). Click, press a key or move to come back.
-- /eko afkscreen turns it off or on, /eko afkscreen test shows it without going AFK.
----------------------------------------------------------------------
local AFK = {}
GuildOS.AFKScreen = AFK

local UI = GuildOS.UI
local C  = GuildOS.Colors
local WHITE = "Interface\\Buttons\\WHITE8x8"
local EMBLEM = "Interface\\AddOns\\OutlawOS\\Media\\emblem.tga"

local CHAT_KEEP  = 40   -- guild chat lines remembered
local CHAT_SHOWN = 14   -- lines on the screen
local NEWS_SHOWN = 14
local PANEL_H = 330

local function now() return GetServerTime and GetServerTime() or time() end
local function short(name) if type(name) ~= "string" then return nil end return name:match("^([^-]+)") or name end

local function db()
    local E = GuildOS.EKO
    return E and E.DB and E:DB() or nil
end

----------------------------------------------------------------------
-- Eastern time, without a time zone library (the Bounty Board and raffle run on ET)
----------------------------------------------------------------------
local function daysFromCivil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

local function dow(days) return (days + 4) % 7 end   -- 0 = Sunday

local function etOffset(t)
    local y = date("!*t", t).year
    local d1 = dow(daysFromCivil(y, 3, 1))
    local second = 1 + (7 - d1) % 7 + 7
    local startUTC = daysFromCivil(y, 3, second) * 86400 + 7 * 3600     -- 2 AM EST
    local n1 = dow(daysFromCivil(y, 11, 1))
    local firstNov = 1 + (7 - n1) % 7
    local endUTC = daysFromCivil(y, 11, firstNov) * 86400 + 6 * 3600    -- 2 AM EDT
    if t >= startUTC and t < endUTC then return -4 * 3600 end
    return -5 * 3600
end

-- Sunday 8 PM ET of this week (the Bounty Board closes) as a server time, and whether it already passed.
local function boardClose(t)
    local off = etOffset(t)
    local et = t + off
    local td = date("!*t", et)
    local midnight = et - (td.hour * 3600 + td.min * 60 + td.sec)
    local toSun = (1 - td.wday) % 7
    local closeShifted = midnight + toSun * 86400 + 20 * 3600
    return closeShifted - off
end

local function dur(sec)
    sec = math.max(0, math.floor(sec))
    if sec >= 86400 then return string.format("%dd %dh", sec / 86400, (sec % 86400) / 3600) end
    if sec >= 3600 then return string.format("%dh %dm", sec / 3600, (sec % 3600) / 60) end
    if sec >= 60 then return string.format("%dm %ds", sec / 60, sec % 60) end
    return string.format("%ds", sec)
end

local function gold(p)
    p = tonumber(p) or 0
    if p >= 1 then return string.format("%gg", p) end
    return string.format("%ds", math.floor(p * 100 + 0.5))
end

----------------------------------------------------------------------
-- What the screen remembers: guild chat (kept while you play, shown while you are away)
----------------------------------------------------------------------
local chat = {}

local chatEv = CreateFrame("Frame")
chatEv:RegisterEvent("CHAT_MSG_GUILD")
chatEv:SetScript("OnEvent", function(_, _, msg, author)
    local ok = pcall(function()
        if GuildOS.Compat and GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(msg, author) then return end
        if type(msg) ~= "string" or msg == "" then return end
        chat[#chat + 1] = { t = now(), who = short(author) or "?", msg = msg }
        while #chat > CHAT_KEEP do table.remove(chat, 1) end
    end)
    if ok and AFK.frame and AFK.frame:IsShown() then AFK:RefreshChat() end
end)

----------------------------------------------------------------------
-- The screen
----------------------------------------------------------------------
local function panel(parent, title, w, h)
    local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    p:SetSize(w, h)
    p:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    p:SetBackdropColor(0.08, 0.06, 0.04, 0.82)
    p:SetBackdropBorderColor(C.gold.r * 0.6, C.gold.g * 0.6, C.gold.b * 0.6, 1)
    local t = UI:CreateText(p, title, 12, C.gold.r, C.gold.g, C.gold.b)
    t:SetPoint("TOPLEFT", 12, -10)
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetTexture(WHITE)
    line:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.35)
    line:SetPoint("TOPLEFT", 12, -28)
    line:SetPoint("TOPRIGHT", -12, -28)
    line:SetHeight(1)
    return p
end

local function lines(p, count, firstY, step, size)
    local out = {}
    for i = 1, count do
        local fs = UI:CreateText(p, "", size or 12, C.text.r, C.text.g, C.text.b)
        fs:SetPoint("TOPLEFT", 12, -(firstY + (i - 1) * step))
        fs:SetPoint("RIGHT", p, "RIGHT", -12, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        out[i] = fs
    end
    return out
end

local function build()
    local f = CreateFrame("Frame", "OutlawOSAFKFrame", UIParent, "BackdropTemplate")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetAllPoints(UIParent)
    f:EnableMouse(true)
    f:EnableKeyboard(true)
    f:SetFrameLevel(100)
    -- Fully solid: anything less lets chat, nameplates and popups show through and print over the screen.
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.02, 0.015, 0.01, 1)
    f.bg = bg
    f:Hide()

    local body = CreateFrame("Frame", nil, f)
    body:SetSize(1272, 640)
    body:SetPoint("CENTER", 0, 0)
    f.body = body

    -- Header: emblem, guild name, clock
    local em = body:CreateTexture(nil, "ARTWORK")
    em:SetSize(110, 110)
    em:SetPoint("TOP", 0, 0)
    em:SetTexture(EMBLEM)
    f.guild = UI:CreateText(body, "EASTERN KINGDOMS OUTLAWS", 26, C.gold.r, C.gold.g, C.gold.b)
    f.guild:SetPoint("TOP", em, "BOTTOM", 0, -4)
    f.me = UI:CreateText(body, "", 14, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.me:SetPoint("TOP", f.guild, "BOTTOM", 0, -4)
    f.clock = UI:CreateText(body, "", 54, C.text.r, C.text.g, C.text.b)
    f.clock:SetPoint("TOP", f.me, "BOTTOM", 0, -10)
    f.away = UI:CreateText(body, "", 15, C.gold.r, C.gold.g, C.gold.b)
    f.away:SetPoint("TOP", f.clock, "BOTTOM", 0, -2)

    -- Panels
    local left = panel(body, "THIS WEEK", 360, PANEL_H)
    left:SetPoint("BOTTOMLEFT", 0, 20)
    local mid = panel(body, "GUILD CHAT", 520, PANEL_H)
    mid:SetPoint("BOTTOM", 0, 20)
    local right = panel(body, "GUILD NEWS", 360, PANEL_H)
    right:SetPoint("BOTTOMRIGHT", 0, 20)

    -- Left: Bounty Board and raffle. The lines flow one under the other, so a line that wraps pushes the
    -- next one down instead of printing over it.
    local function flowText(size, r, g, b2)
        local fs = UI:CreateText(left, "", size, r, g, b2)
        fs:SetWidth(336)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        return fs
    end
    f.leftItems = {}
    local function add(fs, kind) f.leftItems[#f.leftItems + 1] = { fs = fs, kind = kind }; return fs end
    f.boardTitle = add(flowText(11, C.textSoft.r, C.textSoft.g, C.textSoft.b), "title")
    f.board = {}
    for i = 1, 3 do f.board[i] = add(flowText(12, C.text.r, C.text.g, C.text.b), "line") end
    f.raffleTitle = add(flowText(11, C.textSoft.r, C.textSoft.g, C.textSoft.b), "title")
    f.raffle = {}
    for i = 1, 8 do f.raffle[i] = add(flowText(12, C.text.r, C.text.g, C.text.b), "line") end
    f.boardTitle:SetText("BOUNTY BOARD")
    f.raffleTitle:SetText("SUNDAY RAFFLE")
    left:EnableMouse(true)
    right:EnableMouse(true)

    -- The guild chat is the real feed (the Now tab's), with its history and a box to answer in.
    mid:EnableMouse(true)   -- a click on the panel is not a click to leave
    local holder = CreateFrame("Frame", nil, mid)
    holder:SetPoint("TOPLEFT", 10, -36)
    holder:SetPoint("BOTTOMRIGHT", -10, 8)
    local okFeed, feedRefresh = false, nil
    if GuildOS.CreateGuildChatFeed then
        okFeed, feedRefresh = pcall(GuildOS.CreateGuildChatFeed, GuildOS, holder)
    end
    if okFeed and type(feedRefresh) == "function" then
        f.chatRefresh = feedRefresh
    else
        f.chat = lines(mid, CHAT_SHOWN, 40, 20, 12)   -- the plain read-only lines
    end
    f.news = lines(right, NEWS_SHOWN, 40, 20, 12)
    f.newsAge = {}
    for i = 1, NEWS_SHOWN do
        f.news[i]:ClearAllPoints()
        f.news[i]:SetPoint("TOPLEFT", 12, -(40 + (i - 1) * 20))
        f.news[i]:SetPoint("RIGHT", right, "RIGHT", -44, 0)
        local ag = UI:CreateText(right, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        ag:SetPoint("TOPRIGHT", right, "TOPRIGHT", -12, -(41 + (i - 1) * 20))
        ag:SetJustifyH("RIGHT")
        f.newsAge[i] = ag
    end
    f.online = UI:CreateText(body, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.online:SetPoint("BOTTOM", mid, "TOP", 0, 6)

    f.hint = UI:CreateText(body, "Type in the chat box to reply. Click outside the panels, press a key or move to come back  -  /eko afkscreen turns this off", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.hint:SetPoint("BOTTOM", 0, 0)

    f:SetScript("OnMouseDown", function() AFK:Dismiss() end)
    f:SetScript("OnKeyDown", function(self, key)
        -- Every key still reaches the game, so Print Screen takes its screenshot; it just does not close the screen.
        if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(true) end
        if key == "PRINTSCREEN" then return end
        AFK:Dismiss()
    end)
    f:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    return f
end

----------------------------------------------------------------------
-- Filling it in
----------------------------------------------------------------------
function AFK:RefreshChat()
    local f = self.frame
    if not f then return end
    if f.chatRefresh then
        local ok = pcall(f.chatRefresh)
        if ok then return end
    end
    if not f.chat then return end
    local first = math.max(1, #chat - CHAT_SHOWN + 1)
    local i = 1
    for n = first, #chat do
        local e = chat[n]
        local fs = f.chat[i]
        if fs then
            fs:SetText(string.format("|cff9a8a6a%s|r |cffe0b450%s|r: %s", date("%I:%M", e.t):gsub("^0", ""), e.who, (e.msg:gsub("|", "||"))))
        end
        i = i + 1
    end
    if #chat == 0 and f.chat[1] then
        f.chat[1]:SetText("|cff9a8a6aNo guild chat yet. New messages show up here while you are away.|r")
        i = 2
    end
    for k = i, #f.chat do f.chat[k]:SetText("") end
end

local function age(sec)
    sec = math.max(0, math.floor(sec))
    if sec < 60 then return "now" end
    if sec < 3600 then return string.format("%dm", sec / 60) end
    if sec < 86400 then return string.format("%dh", sec / 3600) end
    return string.format("%dd", sec / 86400)
end

function AFK:RefreshNews()
    local f = self.frame
    if not f then return end
    local out, ages = {}, {}
    local RL = GuildOS.RosterLog
    local ok, events = pcall(function() return RL and RL:_Recent(nil, 60) or {} end)
    if ok and events then
        local seen = {}   -- the roster log can record the same promotion twice; show each one once
        for i = #events, 1, -1 do
            local e = events[i]
            local key = type(e) == "table" and (tostring(e.action) .. "|" .. tostring(e.target) .. "|" .. tostring(e.detail)) or nil
            if key and seen[key] then
                -- duplicate, skip
            elseif type(e) == "table" and e.target then
                seen[key] = true
                if e.action == "promote" then
                    out[#out + 1] = string.format("|cffe0b450%s|r promoted%s", e.target, e.detail and (" to " .. tostring(e.detail)) or "")
                    ages[#out] = age(now() - (e.timestamp or now()))
                elseif e.action == "join" then
                    out[#out + 1] = string.format("|cffe0b450%s|r joined the guild", e.target)
                    ages[#out] = age(now() - (e.timestamp or now()))
                end
            end
            if #out >= NEWS_SHOWN then break end
        end
    end
    if #out == 0 then out[1] = "|cff9a8a6aNothing new yet.|r" end
    for i = 1, #f.news do
        f.news[i]:SetText(out[i] or "")
        f.newsAge[i]:SetText(ages[i] or "")
    end
end

function AFK:RefreshWeek()
    local f = self.frame
    if not f then return end
    local E = GuildOS.EKO
    local t = now()
    local me = short(UnitName("player") or "")

    -- Bounty Board
    local close = boardClose(t)
    local b = {}
    if t < close then
        b[1] = string.format("Closes in |cffe0b450%s|r (Sunday 8 PM ET)", dur(close - t))
    else
        b[1] = "Closed for this week. New bounties go up Monday."
    end
    local ok, mine = pcall(function() return E and E.WeekTickets and E:WeekTickets()[me] end)
    if ok and mine and (mine.n or 0) > 0 then
        b[2] = string.format("Your clears: |cffe0b450%d|r  -  points: |cffe0b450%d|r", mine.n, mine.pts or 0)
    else
        b[2] = "No clears from you yet this week. Do a Bounty Board dungeon with 3+ Outlaws."
    end
    b[3] = ""
    for i = 1, #f.board do f.board[i]:SetText(b[i] or "") end

    -- Raffle
    local r = {}
    local drawAt = close + 30 * 60
    local okR, raf = pcall(function() return E and E:Raffle() end)
    local entries, total = {}, 0
    if okR and raf then
        local okP, e, tt = pcall(function() return E:ParseRaffle(raf.text) end)
        if okP and e then entries, total = e, tt or 0 end
    end
    if okR and raf and raf.winners and #raf.winners > 0 then
        r[#r + 1] = "Drawn! Winners:"
        local words = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th" }
        for i = 1, math.min(3, #raf.winners) do
            local w = raf.winners[i]
            r[#r + 1] = string.format("|cffe0b450%s|r %s  %s", words[i] or (i .. "th"), w.name or "?", gold(w.prize))
        end
        if #raf.winners > 3 then r[#r + 1] = string.format("and %d more", #raf.winners - 3) end
    else
        if t < drawAt then
            r[#r + 1] = string.format("Draw in |cffe0b450%s|r (Sunday 8:30 PM ET)", dur(drawAt - t))
        else
            r[#r + 1] = "Waiting for the draw."
        end
    end
    local myEntry
    for _, e in ipairs(entries) do if short(e.name) == me then myEntry = e break end end
    if myEntry and total > 0 then
        r[#r + 1] = string.format("Your entries: |cffe0b450%d|r of %d (%.1f%% chance)", myEntry.n, total, myEntry.n / total * 100)
    elseif total > 0 then
        r[#r + 1] = "You have no entries. Clear a Bounty Board dungeon to get one."
    end
    if total > 0 then r[#r + 1] = string.format("%d entries from %d Outlaws", total, #entries) end
    for i = 1, #f.raffle do f.raffle[i]:SetText(r[i] or "") end
    -- Lay the left column out: each non-empty line under the last, with a little room between sections.
    local y = 40
    for _, it in ipairs(f.leftItems) do
        local fs = it.fs
        local txt = fs:GetText()
        if txt and txt ~= "" then
            if it.kind == "title" and y > 41 then y = y + 10 end
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", 12, -y)
            fs:Show()
            y = y + math.ceil(fs:GetStringHeight() or 14) + (it.kind == "title" and 6 or 4)
        else
            fs:Hide()
        end
    end

    -- Online count
    local okO, tot, on = pcall(GetNumGuildMembers)
    if okO and on then f.online:SetText(string.format("%d Outlaws online", on)) else f.online:SetText("") end
end

local function tick(f)
    local t = time()
    f.clock:SetText((date("%I:%M %p", t):gsub("^0", "")))
    f.away:SetText(string.format("%s  -  AFK for %s", date("%A, %B %d", t), dur(GetTime() - (AFK.since or GetTime()))))
end

----------------------------------------------------------------------
-- Show / hide
----------------------------------------------------------------------
function AFK:Show(test)
    local D = db()
    if D and D.noAFKScreen and not test then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local f = self.frame or build()
    self.frame = f
    if f:IsShown() then return end
    f.test = test and true or nil
    self.since = GetTime()
    -- Answering in the chat box can clear AFK; the screen stays up for a while after you send.
    if not self.hooked and GuildOS.GuildChat and hooksecurefunc then
        self.hooked = true
        pcall(hooksecurefunc, GuildOS.GuildChat, "Send", function() AFK.chatUntil = GetTime() + 900 end)
    end
    local w = UIParent:GetWidth() or 1920
    f.body:SetScale(math.min(1, (w - 40) / 1272))
    f.me:SetText(string.format("%s  -  %s", UnitName("player") or "", GetGuildInfo and (select(2, GetGuildInfo("player")) or "") or ""))
    self:RefreshChat(); self:RefreshNews(); self:RefreshWeek()
    tick(f)
    local acc, slow = 0, 0
    f:SetScript("OnUpdate", function(self_, dt)
        acc = acc + dt; slow = slow + dt
        if acc >= 1 then acc = 0; tick(self_); AFK:RefreshWeek() end
        if slow >= 20 then slow = 0; AFK:RefreshNews() end
    end)
    f:Show()
    f:Raise()
end

function AFK:Hide()
    if self.frame and self.frame:IsShown() then self.frame:Hide() end
end

-- You came back: close it and, if the game still has you marked AFK, clear that too.
function AFK:Dismiss()
    local test = self.frame and self.frame.test
    self:Hide()
    if not test and UnitIsAFK and UnitIsAFK("player") and SendChatMessage then
        pcall(SendChatMessage, "", "AFK")
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_FLAGS_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_STARTED_MOVING")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_FLAGS_CHANGED" then
        if unit ~= "player" then return end
        if UnitIsAFK and UnitIsAFK("player") then
            AFK:Show()
        elseif AFK.frame and AFK.frame:IsShown() and not AFK.frame.test
            and GetTime() >= (AFK.chatUntil or 0) then
            AFK:Hide()
        end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_STARTED_MOVING" then
        if AFK.frame and AFK.frame:IsShown() and not AFK.frame.test then AFK:Hide() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if AFK.frame and AFK.frame:IsShown() then AFK:Hide() end
    end
end)
