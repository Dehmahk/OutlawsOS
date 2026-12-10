----------------------------------------------------------------------
-- OutlawOS - The Office (Inner Circle tab, guild master / GM Alt / Co-GM only)
-- A guild-master desk: an overview of the guild, a recruiter tracker, an officer tracker, weekly goals,
-- guild-wide controls and the danger-zone buttons. It only reports what this client has seen or what the
-- other officers synced to it (the audit log, the strike list, the calendar, the guild roster), so a
-- number can be lower than the truth if nobody with the addon was online when it happened.
-- The sums are pure functions (Office.Tally and friends) so they can be tested without the game.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

local Office = {}
GuildOS.Office = Office

local DAY = 86400
local STAY_DAYS = 7

-- The ranks that may open The Office (compared lower-case). The guild leader always may.
local GM_RANKS = {
    ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true,
    ["co guild master"] = true, ["co-gm"] = true, ["co gm"] = true, ["guildmaster"] = true,
}

Office.PERIODS = {
    { key = "all",   label = "All time" },
    { key = "week",  label = "This week" },
    { key = "month", label = "This month" },
    { key = "d7",    label = "Last 7 days" },
    { key = "d30",   label = "Last 30 days" },
}

local function short(name)
    name = tostring(name or "")
    return name:match("^([^-]+)") or name
end

local function store()
    GuildOS.db.office = GuildOS.db.office or {}
    local s = GuildOS.db.office
    s.goals = s.goals or {}       -- [shortName] = { recruits = n, events = n } per week
    s.pitches = s.pitches or {}   -- [shortName] = { [dayStart] = n }, this client's own whispers
    return s
end

local function nowTs() return GetServerTime and GetServerTime() or time() end

----------------------------------------------------------------------
-- Access
----------------------------------------------------------------------
function Office:CanAccess()
    if not (IsInGuild and IsInGuild()) then return false end
    if GuildOS.Compat and GuildOS.Compat.IsGuildLeader and GuildOS.Compat.IsGuildLeader() then return true end
    local _, rank = GetGuildInfo("player")
    return rank ~= nil and GM_RANKS[tostring(rank):lower()] == true
end

----------------------------------------------------------------------
-- Time periods
----------------------------------------------------------------------
local function weekStart(t)
    if GuildOS.EKO and GuildOS.EKO.WeekStart then return GuildOS.EKO:WeekStart(t) end
    local d = date("*t", t)
    local sinceMon = ((d.wday or 2) + 5) % 7
    return t - sinceMon * DAY - (d.hour or 0) * 3600 - (d.min or 0) * 60 - (d.sec or 0)
end

-- The start of a period (a server timestamp); 0 for all time.
function Office.Since(key, now)
    now = now or nowTs()
    if key == "week" then return weekStart(now) end
    if key == "month" then
        local d = date("*t", now)
        return now - (d.day - 1) * DAY - (d.hour or 0) * 3600 - (d.min or 0) * 60 - (d.sec or 0)
    end
    if key == "d7" then return now - 7 * DAY end
    if key == "d30" then return now - 30 * DAY end
    return 0
end

----------------------------------------------------------------------
-- Pure sums
----------------------------------------------------------------------
local function blank()
    return { joined = 0, stayed = 0, promoted = 0, still = 0, strikes = 0, kicks = 0, events = 0, raids = 0, pitches = 0 }
end

-- Whether a promote event's rank text is the Outlaw rank or above it ("Outlaw", "Veteran Outlaw").
local function isOutlawRank(txt)
    txt = tostring(txt or ""):lower()
    return txt:find("outlaw", 1, true) ~= nil and not txt:find("recruit", 1, true)
end

-- input = { log = {events}, strikes = { [name] = { {by, at}, ... } }, events = { {author, when, kind, canceled} },
--           pitches = { [name] = { [dayStart] = n } }, current = { [shortName] = true } or nil }
-- Returns { people = { [shortName] = counts }, unattributed = n } for the period starting at `since`.
function Office.Tally(input, since, now)
    since = since or 0
    now = now or nowTs()
    local people, unattributed = {}, 0
    local function P(name)
        name = short(name)
        people[name] = people[name] or blank()
        return people[name]
    end

    -- Everything that happened to each person, so a join can be followed to what came after it.
    local byTarget = {}
    for _, e in ipairs(input.log or {}) do
        if e.target then
            local t = short(e.target)
            byTarget[t] = byTarget[t] or {}
            table.insert(byTarget[t], e)
        end
    end

    for _, e in ipairs(input.log or {}) do
        local ts = e.timestamp or 0
        if e.action == "join" and ts >= since then
            if not e.author or e.author == "" then
                unattributed = unattributed + 1
            else
                local p = P(e.author)
                p.joined = p.joined + 1
                local target = short(e.target)
                local leftAt, promoted
                for _, f in ipairs(byTarget[target] or {}) do
                    local fts = f.timestamp or 0
                    if fts > ts then
                        if (f.action == "leave" or f.action == "kick") and (not leftAt or fts < leftAt) then leftAt = fts end
                        if f.action == "promote" and isOutlawRank(f.detail) then promoted = true end
                    end
                end
                if promoted then p.promoted = p.promoted + 1 end
                if leftAt then
                    if leftAt - ts >= STAY_DAYS * DAY then p.stayed = p.stayed + 1 end
                else
                    if now - ts >= STAY_DAYS * DAY then p.stayed = p.stayed + 1 end
                    -- Still here: the roster says so when it is known, otherwise no leave was logged.
                    if not input.current or input.current[target] then p.still = p.still + 1 end
                end
            end
        elseif e.action == "kick" and ts >= since and e.author and e.author ~= "" then
            P(e.author).kicks = P(e.author).kicks + 1
        end
    end

    for _, list in pairs(input.strikes or {}) do
        for _, s in ipairs(list) do
            if s.by and (s.at or 0) >= since then P(s.by).strikes = P(s.by).strikes + 1 end
        end
    end

    for _, ev in ipairs(input.events or {}) do
        local w = tonumber(ev.when) or 0
        if ev.author and not ev.canceled and w >= since and w <= now then
            local p = P(ev.author)
            p.events = p.events + 1
            if ev.kind == "RAID" then p.raids = p.raids + 1 end
        end
    end

    for name, days in pairs(input.pitches or {}) do
        for dayStart, n in pairs(days) do
            if (tonumber(dayStart) or 0) + DAY > since then P(name).pitches = P(name).pitches + (tonumber(n) or 0) end
        end
    end

    return { people = people, unattributed = unattributed }
end

-- Join conversion: of the people a recruiter pitched, how many joined. Nil when there were no pitches.
function Office.Conversion(c)
    if not c or (c.pitches or 0) <= 0 then return nil end
    return math.min(100, math.floor((c.joined or 0) / c.pitches * 100 + 0.5))
end

-- Goal progress for the current week: { recruits = {have, want}, events = {have, want}, met = bool } or nil.
function Office.GoalState(goal, weekCounts)
    if not goal or ((goal.recruits or 0) <= 0 and (goal.events or 0) <= 0) then return nil end
    weekCounts = weekCounts or blank()
    local r = { weekCounts.joined or 0, goal.recruits or 0 }
    local e = { weekCounts.events or 0, goal.events or 0 }
    return { recruits = r, events = e, met = (r[1] >= r[2]) and (e[1] >= e[2]) }
end

----------------------------------------------------------------------
-- Live data
----------------------------------------------------------------------
-- The guild roster: { [shortName] = { rank, rankIndex, online, lastOnline (seconds ago, nil = unknown) } }
function Office:ReadRoster()
    local out, count = {}, 0
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return out, 0 end
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local full, rank, rankIndex, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if full then
            local ago
            if online then ago = 0
            elseif GetGuildRosterLastOnline then
                local y, m, d, h = GetGuildRosterLastOnline(i)
                if y then ago = (((y * 12 + (m or 0)) * 30 + (d or 0)) * 24 + (h or 0)) * 3600 end
            end
            out[short(full)] = { rank = rank, rankIndex = rankIndex, online = online and true or false, lastOnline = ago }
            count = count + 1
        end
    end
    return out, count
end

local function agoText(sec)
    if sec == nil then return "?" end
    if sec < 600 then return L["online"] end
    local d = math.floor(sec / DAY)
    if d >= 1 then return d .. "d" end
    return math.floor(sec / 3600) .. "h"
end

function Office:CountPitch()
    local me = short(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player"))
    local days = store().pitches
    days[me] = days[me] or {}
    local d = date("*t", nowTs())
    local dayStart = nowTs() - (d.hour or 0) * 3600 - (d.min or 0) * 60 - (d.sec or 0)
    days[me][dayStart] = (days[me][dayStart] or 0) + 1
    -- A year of days is plenty.
    for k in pairs(days[me]) do if k < nowTs() - 400 * DAY then days[me][k] = nil end end
end

local function collect(roster)
    local cal = {}
    if GuildOS.Calendar and GuildOS.Calendar.GetEvents then
        for _, e in pairs(GuildOS.Calendar:GetEvents() or {}) do
            if type(e) == "table" then cal[#cal + 1] = { author = e.author, when = e.when, kind = e.kind, canceled = e.canceled } end
        end
    end
    local current
    if roster and next(roster) then
        current = {}
        for name in pairs(roster) do current[name] = true end
    end
    return {
        log = GuildOS.GuildManager and GuildOS.GuildManager:GetLog() or {},
        strikes = GuildOS.EKO and GuildOS.EKO.Strikes and GuildOS.EKO:Strikes() or {},
        events = cal,
        pitches = store().pitches,
        current = current,
    }
end

-- Everything the screen and the Discord export draw, for one period.
function Office:Snapshot(periodKey)
    local now = nowTs()
    local since = Office.Since(periodKey, now)
    local roster, memberCount = self:ReadRoster()
    local input = collect(roster)
    local tally = Office.Tally(input, since, now)
    local weekTally = Office.Tally(input, Office.Since("week", now), now)

    -- The officers: rank at or above the guild's officer line, plus the named leaders.
    local maxRank = (GuildOS.db.settings and GuildOS.db.settings.officerMaxRank) or 1
    local officers, recruiters = {}, {}
    -- The officer tracker: the Guild Master and Officer ranks, and the alts linked to them.
    local OFFICER_TRACK = { ["guild master"] = true, ["officer"] = true }
    for name, r in pairs(roster) do
        if r.rank and OFFICER_TRACK[tostring(r.rank):lower()] then officers[name] = true end
    end
    for key, main in pairs((GuildOS.db and GuildOS.db.altLinks) or {}) do
        if officers[short(main)] then officers[short(key)] = true end
    end
    -- The recruiter tracker: the members marked Recruiter (the assigned role, or the leader list), and their linked alts.
    for name in pairs(roster) do
        if GuildOS:IsRecruiterPlayer(name) then recruiters[name] = true end
    end
    for key, main in pairs((GuildOS.db and GuildOS.db.altLinks) or {}) do
        if recruiters[short(main)] then recruiters[short(key)] = true end
    end

    local function row(name)
        local c = tally.people[name] or blank()
        local wk = weekTally.people[name] or blank()
        local r = roster[name]
        return {
            name = name, c = c, week = wk, rank = r and r.rank or "?", lastOnline = r and r.lastOnline,
            online = r and r.online, goal = Office.GoalState(store().goals[name], wk),
            conv = Office.Conversion(c),
        }
    end
    local recRows, offRows = {}, {}
    for name in pairs(recruiters) do recRows[#recRows + 1] = row(name) end
    for name in pairs(officers) do offRows[#offRows + 1] = row(name) end
    table.sort(recRows, function(a, b)
        if a.c.joined ~= b.c.joined then return a.c.joined > b.c.joined end
        return a.name < b.name
    end)
    table.sort(offRows, function(a, b)
        local ai, bi = (roster[a.name] or {}).rankIndex or 99, (roster[b.name] or {}).rankIndex or 99
        if ai ~= bi then return ai < bi end
        return a.name < b.name
    end)

    -- Overview
    local online = 0
    for _, r in pairs(roster) do if r.online then online = online + 1 end end
    local counts = GuildOS.RosterLog and GuildOS.RosterLog.CountsSince and GuildOS.RosterLog:CountsSince(since) or {}
    local ready, promo = 0, 0
    if GuildOS.GuildManager and GuildOS.GuildManager.GetSuggestions then
        local ok, sug = pcall(GuildOS.GuildManager.GetSuggestions, GuildOS.GuildManager)
        if ok and sug then ready, promo = #(sug.trialsReady or {}), #(sug.promoteCandidates or {}) end
    end
    local bank = GuildOS.Compat and GuildOS.Compat.GuildBankMoney and GuildOS.Compat.GuildBankMoney()
    if not bank and GuildOS.GuildBank and GuildOS.GuildBank.Store then bank = GuildOS.GuildBank:Store().moneyNow end
    local bounty
    if GuildOS.EKO and GuildOS.EKO.VerifiedClears then
        local ok, list = pcall(GuildOS.EKO.VerifiedClears, GuildOS.EKO)
        if ok and type(list) == "table" then bounty = #list end
    end

    return {
        period = periodKey, since = since, now = now,
        members = memberCount, online = online,
        joins = counts.join or 0, leaves = counts.leave or 0, kicks = counts.kick or 0,
        trialsReady = ready, promoteCandidates = promo, bank = bank, bountyClears = bounty,
        unattributed = tally.unattributed,
        recruiters = recRows, officers = offRows,
    }
end

----------------------------------------------------------------------
-- Text for Discord
----------------------------------------------------------------------
local function periodLabel(key)
    for _, p in ipairs(Office.PERIODS) do if p.key == key then return p.label end end
    return key
end

local function goldText(copper)
    if not copper then return "?" end
    return string.format("%dg", math.floor(copper / 10000))
end

function Office.ExportText(s)
    local out = {}
    local function add(t) out[#out + 1] = t end
    add("**The Office - " .. periodLabel(s.period) .. "**")
    add(string.format("Members %d (%d online) | Joined %d, left %d, kicked %d", s.members, s.online, s.joins, s.leaves, s.kicks))
    add(string.format("Trials ready %d | Ready to promote %d | Bank %s%s", s.trialsReady, s.promoteCandidates, goldText(s.bank),
        s.bountyClears and (" | Bounty clears " .. s.bountyClears) or ""))
    add("")
    add("**Recruiters** (joined / stayed " .. STAY_DAYS .. "d+ / promoted / still in guild)")
    if #s.recruiters == 0 then add("Nobody credited yet.") end
    for _, r in ipairs(s.recruiters) do
        add(string.format("%s: %d / %d / %d / %d", r.name, r.c.joined, r.c.stayed, r.c.promoted, r.c.still))
    end
    if s.unattributed > 0 then add(string.format("(%d joins with no inviter on record)", s.unattributed)) end
    add("")
    add("**Officers** (recruits / strikes / kicks / events / raids / last on)")
    for _, r in ipairs(s.officers) do
        add(string.format("%s: %d / %d / %d / %d / %d / %s", r.name, r.c.joined, r.c.strikes, r.c.kicks, r.c.events, r.c.raids,
            agoText(r.lastOnline)))
    end
    return table.concat(out, "\n")
end

-- A line of at most 255 characters for officer chat.
function Office.ChatLine(s)
    local top, topN = nil, 0
    for _, r in ipairs(s.recruiters) do if r.c.joined > topN then top, topN = r.name, r.c.joined end end
    local line = string.format("Office (%s): %d members, %d joined, %d left, %d trials ready%s.", periodLabel(s.period),
        s.members, s.joins, s.leaves, s.trialsReady, top and (", top recruiter " .. top .. " (" .. topN .. ")") or "")
    return line:sub(1, 255)
end

----------------------------------------------------------------------
-- Dialogs
----------------------------------------------------------------------
GuildOS.Dialogs["OUTLAWOS_OFFICE_CONFIRM"] = {
    text = "%s",
    button1 = L["Yes"] or "Yes",
    button2 = L["Cancel"],
    OnAccept = function(_, data) if data and data.run then GuildOS:SafeCall(data.run) end end,
    timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
}

local function confirm(text, run)
    GuildOS:ShowDialog("OUTLAWOS_OFFICE_CONFIRM", text, nil, { run = run })
end

-- A small window with the text selected, to copy into Discord.
local exportFrame
local function showExport(text)
    if not exportFrame then
        local f = CreateFrame("Frame", "OutlawOSOfficeExport", UIParent, "BackdropTemplate")
        f:SetSize(520, 360)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(GuildOS.Colors.well.r, GuildOS.Colors.well.g, GuildOS.Colors.well.b, 0.97)
        f:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local title = UI:CreateText(f, L["Copy for Discord: press Ctrl+C, then close"], 11, C.text.r, C.text.g, C.text.b)
        title:SetPoint("TOPLEFT", 10, -10)
        local scroll = CreateFrame("ScrollFrame", "OutlawOSOfficeExportScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 10, -32)
        scroll:SetPoint("BOTTOMRIGHT", -30, 40)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetFontObject(ChatFontNormal or GameFontNormal)
        box:SetWidth(470)
        box:SetAutoFocus(false)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(box)
        local close = UI:CreateButton(f, L["Close"], 80, 22)
        close:SetPoint("BOTTOMRIGHT", -10, 10)
        close:SetScript("OnClick", function() f:Hide() end)
        f.box = box
        exportFrame = f
    end
    exportFrame.box:SetText(text)
    exportFrame:Show()
    exportFrame.box:SetFocus()
    exportFrame.box:HighlightText()
end

----------------------------------------------------------------------
-- The screen
----------------------------------------------------------------------
local OFFICER_RANK_STEPS = { 0, 1, 2, 3, 4 }

----------------------------------------------------------------------
-- The art version (OutlawOS look, the Office mockup): the header card with the period switch and the
-- exports, the Guild Overview tiles, the Officer tracker, the Recruiter tracker, Weekly Goals with
-- progress bars, Guild Settings, the Leadership Round summary and the Danger Zone strip. Every number
-- comes from the same Office:Snapshot as the plain screen; every button does what the plain one did.
----------------------------------------------------------------------
local function buildArt(panel)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 },
        RED = { 0.93, 0.27, 0.22 }, BLUE = { 0.45, 0.70, 0.98 }, DIM = { 0.55, 0.52, 0.47 } }
    local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
    local periodIdx = 2
    local snapshot
    local refresh

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function tip(f, title, body)
        f:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function btn(par, w, h, face, label, size, icon)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, size or 15, K.CREAM, nil, "CENTER")
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(h - 16, h - 16); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.icon:SetPoint("LEFT", 12, 0); b.label:SetPoint("LEFT", b.icon, "RIGHT", 8, 0); b.label:SetJustifyH("LEFT")
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 30 + (self.icon and (h - 6) or 0))) end
        return b
    end
    local function card(par, title, icon)
        local c = Art.Ornate(par, 22)
        if icon then
            c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetTexture(icon); c.ic:SetSize(30, 30); c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); c.ic:SetPoint("TOPLEFT", 18, -14)
        end
        c.title = T(c, 20, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", icon and 58 or 20, -18); c.title:SetText(title)
        return c
    end
    local function rule(par, y)
        local r = par:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.85, 0.66, 0.30, 0.25); r:SetHeight(1)
        r:SetPoint("TOPLEFT", 16, -y); r:SetPoint("TOPRIGHT", -16, -y)
        return r
    end

    -- A scrolling table inside a card: columns are { label, x (fraction of the width), justify }.
    local function table_(par, top, cols, rowH)
        local t = { rows = {}, cols = cols, rowH = rowH or 21 }
        t.head = CreateFrame("Frame", nil, par); t.head:SetPoint("TOPLEFT", 16, -top); t.head:SetPoint("TOPRIGHT", -16, -top); t.head:SetHeight(18)
        t.hl = {}
        for i, c in ipairs(cols) do t.hl[i] = T(t.head, 13, K.SOFT, nil, c[3] or "LEFT"); t.hl[i]:SetText(c[1]) end
        rule(par, top + 20)
        t.sf = CreateFrame("ScrollFrame", nil, par)
        t.sf:SetPoint("TOPLEFT", 16, -(top + 23)); t.sf:SetPoint("BOTTOMRIGHT", -16, 30)
        t.child = CreateFrame("Frame", nil, t.sf); t.child:SetSize(10, 10); t.sf:SetScrollChild(t.child)
        t.sf:EnableMouseWheel(true)
        t.sf:SetScript("OnMouseWheel", function(self, d)
            local max = math.max(0, t.child:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * t.rowH * 3)))
        end)
        t.foot = T(par, 12, K.DIM); t.foot:SetPoint("BOTTOMLEFT", 18, 12)
        t.footR = T(par, 12, K.DIM, nil, "RIGHT"); t.footR:SetPoint("BOTTOMRIGHT", -18, 12)
        function t:Layout()
            local w = math.max(100, self.head:GetWidth())
            for i, c in ipairs(self.cols) do
                local fs = self.hl[i]; fs:ClearAllPoints()
                local x2 = self.cols[i + 1] and self.cols[i + 1][2] or 1
                fs:SetPoint("LEFT", self.head, "LEFT", c[2] * w, 0); fs:SetWidth((x2 - c[2]) * w - 4)
            end
            self.child:SetWidth(w)
            for _, r in ipairs(self.rows) do
                for i, c in ipairs(self.cols) do
                    local fs = r.cells[i]; fs:ClearAllPoints()
                    local x2 = self.cols[i + 1] and self.cols[i + 1][2] or 1
                    fs:SetPoint("LEFT", r, "LEFT", c[2] * w, 0); fs:SetWidth((x2 - c[2]) * w - 4)
                end
                if r.span then r.cells[1]:SetWidth(w - 4) end
            end
        end
        function t:Fill(data)   -- data = { { texts = {...}, colors = { [i] = rgb } , icon = path } }
            for i, d in ipairs(data) do
                local r = self.rows[i]
                if not r then
                    r = CreateFrame("Frame", nil, self.child); r:SetHeight(self.rowH)
                    r:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowH); r:SetPoint("TOPRIGHT", 0, -(i - 1) * self.rowH)
                    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
                    r.cells = {}
                    for ci, c in ipairs(self.cols) do r.cells[ci] = T(r, 14, K.IVORY, nil, c[3] or "LEFT") end
                    self.rows[i] = r
                end
                r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0)
                for ci = 1, #self.cols do
                    local col = d.colors and d.colors[ci] or (ci == 1 and K.IVORY or K.CREAM)
                    r.cells[ci]:SetText(d.texts[ci] or ""); r.cells[ci]:SetTextColor(col[1], col[2], col[3])
                end
                r.span = d.span
                r:Show()
            end
            for i = #data + 1, #self.rows do self.rows[i]:Hide() end
            self.child:SetHeight(math.max(1, #data * self.rowH))
            self:Layout()
        end
        return t
    end

    local function agoTxt(r)
        if r.online then return L["Online"] or "Online", K.GREEN end
        if r.lastOnline ~= nil and r.lastOnline < 3600 then return L["Just now"], K.SOFT end
        return agoText(r.lastOnline), K.SOFT
    end
    local function n(v) return tostring(v or 0) end

    ------------------------------------------------------------ header
    local head = card(root, L["The Office"], "Interface\\Icons\\INV_Crown_01")
    Art.SetSerif(head.title, 28, "", "serifBold")
    local periodBtns, prev = {}, nil
    for _, key in ipairs({ "week", "month", "all" }) do
        local idx
        for i, p in ipairs(Office.PERIODS) do if p.key == key then idx = i end end
        local b = btn(head, 120, 34, "ld_btn_dark", L[Office.PERIODS[idx].label], 15); b:Fit(110)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", 22, -64) end
        b:SetScript("OnClick", function() periodIdx = idx; refresh() end)
        periodBtns[idx] = b; prev = b
    end
    local copyB = btn(head, 150, 34, "ld_btn_dark", L["Copy for Discord"], 15, "Interface\\Icons\\INV_Letter_15"); copyB:Fit(150)
    copyB:SetPoint("LEFT", prev, "RIGHT", 20, 0)
    local chatB = btn(head, 170, 34, "ld_btn_dark", L["Post to officer chat"], 15, "Interface\\Icons\\INV_Misc_Note_02"); chatB:Fit(160)
    chatB:SetPoint("LEFT", copyB, "RIGHT", 8, 0)
    local function doCopy() snapshot = Office:Snapshot(Office.PERIODS[periodIdx].key); showExport(Office.ExportText(snapshot)) end
    local function doChat() Office:PostChat(Office.PERIODS[periodIdx].key) end
    copyB:SetScript("OnClick", doCopy); chatB:SetScript("OnClick", doChat)
    tip(chatB, L["Post to officer chat"], L["Sends one short line with this period's numbers to officer chat."])
    local note = T(head, 13, K.SOFT); note:SetWordWrap(true); note:SetPoint("TOPLEFT", 24, -108); note:SetPoint("RIGHT", -22, 0)
    note:SetText(L["The Office only counts what this client and the other officers' addons saw. If nobody with OutlawOS was online when someone joined or got kicked, it's missing, so the numbers can come out low but never high."])

    ------------------------------------------------------------ guild overview
    local ov = card(root, L["GUILD OVERVIEW"], "Interface\\Icons\\INV_Misc_Book_09")
    local function tile(par, label, icon, isMedia)
        local t = CreateFrame("Frame", nil, par)
        t.bg = t:CreateTexture(nil, "BACKGROUND"); t.bg:SetAllPoints(); t.bg:SetColorTexture(0.04, 0.09, 0.14, 0.85)
        local e1 = t:CreateTexture(nil, "BORDER"); e1:SetColorTexture(0.85, 0.66, 0.30, 0.35); e1:SetPoint("TOPLEFT"); e1:SetPoint("TOPRIGHT"); e1:SetHeight(1)
        local e2 = t:CreateTexture(nil, "BORDER"); e2:SetColorTexture(0.85, 0.66, 0.30, 0.35); e2:SetPoint("BOTTOMLEFT"); e2:SetPoint("BOTTOMRIGHT"); e2:SetHeight(1)
        local e3 = t:CreateTexture(nil, "BORDER"); e3:SetColorTexture(0.85, 0.66, 0.30, 0.35); e3:SetPoint("TOPLEFT"); e3:SetPoint("BOTTOMLEFT"); e3:SetWidth(1)
        local e4 = t:CreateTexture(nil, "BORDER"); e4:SetColorTexture(0.85, 0.66, 0.30, 0.35); e4:SetPoint("TOPRIGHT"); e4:SetPoint("BOTTOMRIGHT"); e4:SetWidth(1)
        t.ic = t:CreateTexture(nil, "ARTWORK"); t.ic:SetTexture(isMedia and Art.Tex(icon) or icon); t.ic:SetSize(30, 30)
        if not isMedia then t.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        t.ic:SetPoint("LEFT", 9, 0)
        t.lab = T(t, 13, K.IVORY); t.lab:SetPoint("TOPLEFT", t, "TOPLEFT", 47, -9); t.lab:SetPoint("RIGHT", -5, 0)
        t.lab:SetWordWrap(true); t.lab:SetJustifyV("TOP"); t.lab:SetText(label)
        t.val = T(t, 20, K.CREAM, "serifBold"); t.val:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 47, 7)
        return t
    end
    local tiles = {
        members = tile(ov, L["Members"], "icon_members", true),
        online = tile(ov, L["Online"], "icon_online", true),
        joined = tile(ov, L["Joined"], "icon_recruit", true),
        left = tile(ov, L["Left"], "Interface\\Icons\\Ability_Rogue_Sprint"),
        kicked = tile(ov, L["Kicked"], "status_error", true),
        trials = tile(ov, L["Trials Ready"], "Interface\\Icons\\INV_Misc_Note_01"),
        promote = tile(ov, L["Ready for Promote"], "Interface\\Icons\\Spell_ChargePositive"),
        bank = tile(ov, L["Bank Gold"], "icon_bank", true),
        bounty = tile(ov, L["Bounty Board Clears (This Week)"], "icon_bounty", true),
    }
    local ROW1 = { "members", "online", "joined", "left", "kicked", "trials" }
    local ROW2 = { "promote", "bank", "bounty" }

    ------------------------------------------------------------ officer tracker
    local off = card(root, L["OFFICER TRACKER"], "Interface\\Icons\\INV_Shield_06")
    local offT = table_(off, 54, { { L["Name"], 0 }, { L["Rank"], 0.26 }, { L["Recruits"], 0.44, "CENTER" }, { L["Strikes"], 0.53, "CENTER" },
        { L["Kicks"], 0.62, "CENTER" }, { L["Events"], 0.70, "CENTER" }, { L["Raids"], 0.78, "CENTER" }, { L["Last On"], 0.86 }, { L["Goal"], 0.95 } })

    ------------------------------------------------------------ recruiter tracker
    local rec = card(root, L["RECRUITER TRACKER"], "Interface\\Icons\\INV_Misc_GroupNeedMore")
    local recT = table_(rec, 54, { { L["Name"], 0 }, { L["Joined"], 0.34, "CENTER" }, { L["Stayed 7d+"], 0.45, "CENTER" }, { L["Promoted"], 0.58, "CENTER" },
        { L["Still in"], 0.70, "CENTER" }, { L["Pitches"], 0.80, "CENTER" }, { L["Join %"], 0.90, "CENTER" } })
    recT.footR:SetText(L["Pitches and Join % are only from whispers sent from this PC."])

    ------------------------------------------------------------ weekly goals
    local goals = card(root, L["WEEKLY GOALS"], "Interface\\Icons\\INV_Misc_PocketWatch_01")
    local setGoal = btn(goals, 120, 30, "ld_btn_gold", L["Set Goal"], 14); setGoal:Fit(100); setGoal:SetPoint("TOPRIGHT", -18, -14)
    tip(setGoal, L["Set Goal"], L["Type a leader's name, then their weekly recruits and events, e.g. \"Kinnix Kx, 5, 3\". Zero for both clears the goal."])
    local goalT = table_(goals, 54, { { L["Leader"], 0 }, { L["Recruits"], 0.30, "CENTER" }, { L["Events"], 0.42, "CENTER" }, { L["Done"], 0.54, "CENTER" }, { L["Progress"], 0.64 } }, 22)
    goalT.foot:SetText("")
    local bars = {}
    setGoal:SetScript("OnClick", function()
        local Plus = GuildOS.Market and GuildOS.Market.Plus
        local function apply(txt)
            local name, r, e = tostring(txt or ""):match("^%s*([^,]-)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
            if not name or name == "" then GuildOS:Print(L["Type it as: Name, recruits, events"]) return end
            r, e = tonumber(r) or 0, tonumber(e) or 0
            store().goals[short(name)] = (r > 0 or e > 0) and { recruits = r, events = e } or nil
            refresh()
        end
        if Plus and Plus.Prompt then Plus.Prompt(L["Set a weekly goal"], L["Name, recruits, events"], "", apply, 60) end
    end)

    ------------------------------------------------------------ guild settings
    local gs = card(root, L["GUILD SETTINGS"], "Interface\\Icons\\INV_Misc_Gear_01")
    local function setRow(par, icon, y)
        local b = CreateFrame("Button", nil, par); b:SetHeight(48)
        b:SetPoint("TOPLEFT", 16, -y); b:SetPoint("TOPRIGHT", -16, -y)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.06); hl:SetAllPoints()
        b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetTexture(icon); b.ic:SetSize(26, 26); b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); b.ic:SetPoint("LEFT", 2, 0)
        b.k = T(b, 14, K.IVORY); b.k:SetPoint("TOPLEFT", b.ic, "TOPRIGHT", 10, 6)
        b.v = T(b, 12, K.SOFT); b.v:SetPoint("TOPLEFT", b.k, "BOTTOMLEFT", 0, -3); b.v:SetPoint("RIGHT", -2, 0)
        b.v:SetWordWrap(true); b.v:SetJustifyV("TOP"); if b.v.SetMaxLines then b.v:SetMaxLines(2) end
        return b
    end
    local sOff = setRow(gs, "Interface\\Icons\\INV_Shield_06", 50)
    local sTrial = setRow(gs, "Interface\\Icons\\INV_Misc_PocketWatch_02", 102)
    local sAuto = setRow(gs, "Interface\\Icons\\INV_Misc_Gear_01", 150)
    sOff:SetScript("OnClick", function()
        local maxRank = (GuildOS.db.settings and GuildOS.db.settings.officerMaxRank) or 1
        local nextRank = ((maxRank + 1) % (#OFFICER_RANK_STEPS))
        if GuildOS.SetOfficerMaxRank and GuildOS:SetOfficerMaxRank(nextRank) then refresh()
        else GuildOS:Print(L["Only an officer can change this."]) end
    end)
    tip(sOff, L["Officers"], L["Click to change which ranks count as officers for OutlawOS. Every officer's addon follows this."])
    sTrial:SetScript("OnClick", function()
        if not GuildOS.TrialTracker then return end
        local days = GuildOS.TrialTracker:GetDays() or 14
        local steps, at = { 7, 10, 14, 21, 28 }, 1
        for i, v in ipairs(steps) do if v == days then at = i end end
        GuildOS.TrialTracker:SetDays(steps[(at % #steps) + 1]); refresh()
    end)
    tip(sTrial, L["Trial Length"], L["Click to cycle 7, 10, 14, 21 and 28 days."])
    sAuto:SetScript("OnClick", function()
        if GuildOS.TrialTracker then GuildOS.TrialTracker:SetAuto(not GuildOS.TrialTracker:IsAutoOn()); refresh() end
    end)
    tip(sAuto, L["Auto Trial for New Members"], L["Click to turn it on or off."])

    ------------------------------------------------------------ leadership round
    local lr = card(root, L["LEADERSHIP ROUND"], "Interface\\Icons\\INV_Scroll_03")
    local lrL = T(lr, 14, K.IVORY); lrL:SetPoint("TOPLEFT", 20, -54); lrL:SetText(L["Your weekly summary:"])
    local box = CreateFrame("Frame", nil, lr)
    box:SetPoint("TOPLEFT", 18, -76); box:SetPoint("TOPRIGHT", -18, -76); box:SetHeight(62)
    local bbg = box:CreateTexture(nil, "BACKGROUND"); bbg:SetTexture(Art.Tex("tv_input")); bbg:SetAllPoints()
    local sum = T(box, 14, K.CREAM); sum:SetWordWrap(true); sum:SetPoint("TOPLEFT", 14, -10); sum:SetPoint("BOTTOMRIGHT", -14, 8); sum:SetJustifyV("TOP")
    local lrCopy = btn(lr, 160, 34, "ld_btn_dark", L["Copy for Discord"], 14, "Interface\\Icons\\INV_Letter_15"); lrCopy:Fit(140)
    local lrChat = btn(lr, 170, 34, "ld_btn_dark", L["Post to officer chat"], 14, "Interface\\Icons\\INV_Misc_Note_02"); lrChat:Fit(150)
    lrCopy:SetPoint("BOTTOMLEFT", 16, 14); lrChat:SetPoint("BOTTOMRIGHT", -16, 14)
    Art.RefFont(lrCopy.label, 13); Art.RefFont(lrChat.label, 13)
    lrCopy:SetScript("OnClick", doCopy); lrChat:SetScript("OnClick", doChat)

    ------------------------------------------------------------ danger zone
    local dz = Art.Ornate(root, 18)
    local dzI = dz:CreateTexture(nil, "ARTWORK"); dzI:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"); dzI:SetSize(34, 34); dzI:SetPoint("LEFT", 20, 0)
    local dzT = T(dz, 18, K.RED, "serifBold"); dzT:SetPoint("TOPLEFT", dzI, "TOPRIGHT", 12, 4); dzT:SetText(L["DANGER ZONE"])
    local dzS = T(dz, 13, K.SOFT); dzS:SetPoint("TOPLEFT", dzT, "BOTTOMLEFT", 0, -3); dzS:SetText(L["These actions are permanent and cannot be undone."])
    local function dzBtn(label, sub, run)
        local b = btn(dz, 240, 46, "ld_btn_dark", "", 15)
        b.label:ClearAllPoints(); b.label:SetPoint("TOP", 0, -7); b.label:SetText(label)
        b.sub = T(b, 12, K.SOFT, nil, "CENTER"); b.sub:SetPoint("TOP", b.label, "BOTTOM", 0, -3); b.sub:SetText(sub)
        b:SetScript("OnClick", run)
        return b
    end
    local dz1 = dzBtn(L["Clear Audit Log"], L["Resets recruiter counts on your PC"], function()
        confirm(L["Clear the whole audit log on this PC? Recruiter counts that come from it start over."], function()
            GuildOS.GuildManager:ClearLog(); refresh()
        end)
    end)
    local dz2 = dzBtn(L["Clear Weekly Goals"], L["Removes all weekly goals"], function()
        confirm(L["Remove every weekly goal?"], function() store().goals = {}; refresh() end)
    end)
    local dz3 = dzBtn(L["Reset Pitch Counts"], L["Sets all pitch counts to 0"], function()
        confirm(L["Reset the whisper counts kept on this PC?"], function() store().pitches = {}; refresh() end)
    end)

    ------------------------------------------------------------ layout
    local function layout()
        local W, Hh = root:GetWidth(), root:GetHeight()
        if not W or W < 200 or not Hh or Hh < 200 then return end
        local G = 12
        local dzH = 66
        local leftW = math.floor((W - G) * 0.54)
        local rightW = W - G - leftW
        local headH, ovH = 140, 228
        head:ClearAllPoints(); head:SetPoint("TOPLEFT", 0, 0); head:SetSize(leftW, headH)
        ov:ClearAllPoints(); ov:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -G); ov:SetSize(leftW, ovH)
        off:ClearAllPoints(); off:SetPoint("TOPLEFT", ov, "BOTTOMLEFT", 0, -G); off:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, dzH + G); off:SetWidth(leftW)
        local avail = Hh - dzH - G
        local bottomH = 210
        local goalsH = 190
        local recH = avail - bottomH - goalsH - 2 * G
        rec:ClearAllPoints(); rec:SetPoint("TOPRIGHT", 0, 0); rec:SetSize(rightW, math.max(160, recH))
        goals:ClearAllPoints(); goals:SetPoint("TOPRIGHT", rec, "BOTTOMRIGHT", 0, -G); goals:SetSize(rightW, goalsH)
        local half = math.floor((rightW - G) / 2)
        gs:ClearAllPoints(); gs:SetPoint("TOPLEFT", goals, "BOTTOMLEFT", 0, -G); gs:SetSize(half, bottomH)
        lr:ClearAllPoints(); lr:SetPoint("TOPRIGHT", goals, "BOTTOMRIGHT", 0, -G); lr:SetSize(rightW - G - half, bottomH)
        local lbw = math.floor((rightW - G - half - 32 - 8) / 2)
        lrCopy:SetWidth(lbw); lrChat:SetWidth(lbw)
        dz:ClearAllPoints(); dz:SetPoint("BOTTOMLEFT", 0, 0); dz:SetPoint("BOTTOMRIGHT", 0, 0); dz:SetHeight(dzH)
        local bw = math.min(300, math.floor((W - 420) / 3) - 16)
        dz3:ClearAllPoints(); dz3:SetPoint("RIGHT", -20, 0); dz3:SetWidth(bw)
        dz2:ClearAllPoints(); dz2:SetPoint("RIGHT", dz3, "LEFT", -16, 0); dz2:SetWidth(bw)
        dz1:ClearAllPoints(); dz1:SetPoint("RIGHT", dz2, "LEFT", -16, 0); dz1:SetWidth(bw)
        -- overview tiles: six on the first row, three on the second
        local inner = leftW - 40
        local tw = math.floor((inner - 5 * 8) / 6)
        for i, k in ipairs(ROW1) do
            local t = tiles[k]; t:ClearAllPoints(); t:SetPoint("TOPLEFT", ov, "TOPLEFT", 20 + (i - 1) * (tw + 8), -56); t:SetSize(tw, 74)
        end
        local tw2 = math.floor((inner - 2 * 8) / 3)
        for i, k in ipairs(ROW2) do
            local t = tiles[k]; t:ClearAllPoints(); t:SetPoint("TOPLEFT", ov, "TOPLEFT", 20 + (i - 1) * (tw2 + 8), -140); t:SetSize(tw2, 72)
        end
        offT:Layout(); recT:Layout(); goalT:Layout()
        for _, b in pairs(bars) do b:Place() end
    end
    root:SetScript("OnSizeChanged", function() layout() end)

    ------------------------------------------------------------ fill
    local function rankNames(maxRank)
        local out = {}
        for i = 1, (maxRank or 1) + 1 do
            local nm = GuildControlGetRankName and GuildControlGetRankName(i)
            if nm and nm ~= "" then out[#out + 1] = nm end
        end
        return #out > 0 and table.concat(out, ", ") or ("rank " .. tostring(maxRank) .. " and above")
    end

    refresh = function()
        local per = Office.PERIODS[periodIdx]
        for idx, b in pairs(periodBtns) do b:SetFace(idx == periodIdx and "ld_btn_gold" or "ld_btn_dark") end
        snapshot = Office:Snapshot(per.key)
        local s = snapshot
        tiles.members.val:SetText(n(s.members))
        tiles.online.val:SetText(n(s.online))
        tiles.joined.val:SetText(n(s.joins))
        tiles.left.val:SetText(n(s.leaves))
        tiles.kicked.val:SetText(n(s.kicks))
        tiles.trials.val:SetText(n(s.trialsReady))
        tiles.promote.val:SetText(n(s.promoteCandidates))
        local money = s.bank
        if money and GetCoinText then
            local g, sv = math.floor(money / 10000), math.floor((money % 10000) / 100)
            tiles.bank.val:SetText((BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. "g " .. sv .. "s")
        else tiles.bank.val:SetText(goldText(money)) end
        tiles.bounty.val:SetText(s.bountyClears and n(s.bountyClears) or "-")

        -- officers
        local od = {}
        for _, r in ipairs(s.officers) do
            local last, lc = agoTxt(r)
            local goalTxt, gc = "-", K.SOFT
            if r.goal then
                local g = r.goal
                goalTxt = string.format("%d/%d", g.recruits[1] + g.events[1], g.recruits[2] + g.events[2]); gc = g.met and K.GREEN or K.GOLD
            end
            od[#od + 1] = { texts = { r.name, tostring(r.rank), n(r.c.joined), n(r.c.strikes), n(r.c.kicks), n(r.c.events), n(r.c.raids), last, goalTxt },
                colors = { [1] = K.IVORY, [2] = K.SOFT, [8] = lc, [9] = gc } }
        end
        if #od == 0 then od[1] = { texts = { L["No officers found in the guild roster."] }, colors = { [1] = K.SOFT }, span = true } end
        offT:Fill(od)
        offT.foot:SetText(L["Goal = recruits plus events this week, against the weekly goal."])

        -- recruiters
        local rd = {}
        for _, r in ipairs(s.recruiters) do
            rd[#rd + 1] = { texts = { r.name, n(r.c.joined), n(r.c.stayed), n(r.c.promoted), n(r.c.still),
                r.c.pitches > 0 and n(r.c.pitches) or "-", r.conv and (r.conv .. "%") or "-" } }
        end
        if #rd == 0 then rd[1] = { texts = { L["Nobody is credited with a join yet."] }, colors = { [1] = K.SOFT }, span = true } end
        recT:Fill(rd)
        recT.foot:SetText(s.unattributed > 0 and string.format(L["%d joins have no inviter on record."], s.unattributed) or "")

        -- goals (this week, whatever the period)
        local week = Office:Snapshot("week")
        local byName = {}
        for _, r in ipairs(week.officers) do byName[r.name] = r end
        for _, r in ipairs(week.recruiters) do byName[r.name] = byName[r.name] or r end
        local names = {}
        for nm in pairs(store().goals) do names[#names + 1] = nm end
        table.sort(names)
        local gd, fracs = {}, {}
        for _, nm in ipairs(names) do
            local g = store().goals[nm]
            local r = byName[nm]
            local haveR = r and r.week and r.week.joined or 0
            local haveE = r and r.week and r.week.events or 0
            local want = (g.recruits or 0) + (g.events or 0)
            local done = math.min(haveR, g.recruits or 0) + math.min(haveE, g.events or 0)
            local frac = want > 0 and done / want or 0
            gd[#gd + 1] = { texts = { nm, n(g.recruits), n(g.events), n(haveR + haveE), "" } }
            fracs[#fracs + 1] = frac
        end
        if #gd == 0 then gd[1] = { texts = { L["No goals set. Use Set Goal to add one."] }, colors = { [1] = K.SOFT }, span = true } end
        goalT:Fill(gd)
        for i, r in ipairs(goalT.rows) do
            local b = bars[i]
            if not b then
                b = CreateFrame("Frame", nil, r)
                b.well = b:CreateTexture(nil, "ARTWORK"); b.well:SetAllPoints(); b.well:SetColorTexture(0.10, 0.14, 0.18, 1)
                b.fill = b:CreateTexture(nil, "ARTWORK", nil, 2); b.fill:SetPoint("TOPLEFT"); b.fill:SetPoint("BOTTOMLEFT"); b.fill:SetColorTexture(0.30, 0.72, 0.30, 1)
                b.pct = T(r, 13, K.IVORY, nil, "RIGHT")
                function b:Place()
                    local w = goalT.head:GetWidth()
                    self:ClearAllPoints(); self:SetPoint("LEFT", r, "LEFT", 0.64 * w, 0); self:SetSize(math.max(40, 0.26 * w), 9)
                    self.pct:ClearAllPoints(); self.pct:SetPoint("RIGHT", r, "RIGHT", -2, 0)
                    self.fill:SetWidth(math.max(0.001, (self:GetWidth() or 1) * (self.frac or 0)))
                end
                bars[i] = b
            end
            local f = fracs[i]
            b.frac = f or 0
            b:SetShown(f ~= nil and r:IsShown()); b.pct:SetShown(f ~= nil and r:IsShown())
            if f then b.pct:SetText(math.floor(f * 100 + 0.5) .. "%") end
            b:Place()
        end

        -- settings
        local maxRank = (GuildOS.db.settings and GuildOS.db.settings.officerMaxRank) or 1
        sOff.k:SetText(L["Officers"]); sOff.v:SetText(L["Ranks that count as officers:"] .. " " .. rankNames(maxRank))
        local days = GuildOS.TrialTracker and GuildOS.TrialTracker:GetDays() or 14
        sTrial.k:SetText(L["Trial Length"]); sTrial.v:SetText(string.format(L["%d days"], days))
        local auto = GuildOS.TrialTracker and GuildOS.TrialTracker:IsAutoOn()
        sAuto.k:SetText(L["Auto Trial for New Members"]); sAuto.v:SetText(auto and L["Enabled"] or L["Disabled"])
        sAuto.v:SetTextColor((auto and K.GREEN or K.RED)[1], (auto and K.GREEN or K.RED)[2], (auto and K.GREEN or K.RED)[3])

        -- leadership round
        sum:SetText(string.format(L["%d recruits, %d left, %d kicked.\n%d trials ready.  %s bounties cleared."],
            s.joins or 0, s.leaves or 0, s.kicks or 0, s.trialsReady or 0, s.bountyClears and tostring(s.bountyClears) or "?"))
        layout()
    end

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("GUILD_ROSTER_UPDATE")
    ev:SetScript("OnEvent", function() if panel:IsShown() then refresh() end end)
    return refresh
end

function Office:BuildSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.Art.Ornate then
        local ok, res = pcall(buildArt, panel)
        if ok and res then return res end
        GuildOS:Print("OutlawOS Office (art): " .. tostring(res))
        for _, k in ipairs({ panel:GetChildren() }) do k:Hide() end
    end
    local H = GuildOS.MgmtHelpers
    local GAP = tonumber(UI.GAP) or 8
    local periodIdx = 2
    local snapshot
    local refresh

    -- Top bar
    -- Period toggles (week / month / all time); the Last 7 and 30 days periods stay in Office.PERIODS for the exports.
    local periodBtns, lastToggle = {}, nil
    for _, key in ipairs({ "week", "month", "all" }) do
        local idx
        for i, p in ipairs(Office.PERIODS) do if p.key == key then idx = i end end
        local b = UI:CreateButton(panel, L[Office.PERIODS[idx].label], 96, 22)
        if lastToggle then b:SetPoint("LEFT", lastToggle, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 0, 0) end
        b:SetScript("OnClick", function() periodIdx = idx; refresh() end)
        periodBtns[idx] = b
        lastToggle = b
    end
    local copyBtn = UI:CreateButton(panel, L["Copy for Discord"], 130, 22)
    copyBtn:SetPoint("LEFT", lastToggle, "RIGHT", 12, 0)
    local chatBtn = UI:CreateButton(panel, L["Post to officer chat"], 140, 22)
    chatBtn:SetPoint("LEFT", copyBtn, "RIGHT", 6, 0)
    local note = UI:CreateText(panel, L["Counts only what this client and the other officers' addons saw."], 9, C.textDim.r, C.textDim.g, C.textDim.b)
    note:SetPoint("TOPLEFT", 0, -26)

    local holder = CreateFrame("Frame", nil, panel)
    holder:SetPoint("TOPLEFT", 0, -(22 + 16 + GAP))
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    local _, content = H.MakeScrollList(holder, "OutlawOSOfficeScroll")

    local body
    local function T(parent, text, size, col, x, y, justify, w)
        col = col or C.silver
        local fs = UI:CreateText(parent, text, size or 10, col.r, col.g, col.b)
        fs:SetPoint("TOPLEFT", x, -y)
        if w then fs:SetWidth(w); fs:SetWordWrap(false); fs:SetJustifyH(justify or "LEFT") end
        return fs
    end
    local function B(parent, label, w, x, y, onClick, tip)
        local b = UI:CreateButton(parent, label, w, 22)
        b:SetPoint("TOPLEFT", x, -y)
        b:SetScript("OnClick", onClick)
        if tip then
            b:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(tip, 1, 1, 1, true); GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end
    local function section(parent, text, y)
        local f = CreateFrame("Frame", nil, parent)
        f:SetHeight(18)
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetPoint("TOPRIGHT", 0, -y)
        local lbl = UI:CreateSectionTitle(f, text, false)
        lbl:SetPoint("TOPLEFT", 0, 0)
        return y + 24
    end
    local function numText(n) return tostring(n or 0) end

    local function draw()
        if body then body:Hide() end
        body = CreateFrame("Frame", nil, content)
        body:SetPoint("TOPLEFT", 0, 0)
        body:SetPoint("TOPRIGHT", 0, 0)
        local per = Office.PERIODS[periodIdx]
        local s = snapshot
        local y = 0
        local ROW = 20

        -- Overview
        y = section(body, L["Overview"], y)
        local line1 = string.format("%s: %d (%d %s)   %s: %d   %s: %d   %s: %d",
            L["Members"], s.members, s.online, L["online"], L["Joined"], s.joins, L["Left"], s.leaves, L["Kicked"], s.kicks)
        T(body, line1, 11, C.text, 0, y); y = y + 18
        local line2 = string.format("%s: %d   %s: %d   %s: %s%s", L["Trials ready"], s.trialsReady, L["Ready to promote"],
            s.promoteCandidates, L["Guild bank"], goldText(s.bank),
            s.bountyClears and string.format("   %s: %d", L["Bounty clears this week"], s.bountyClears) or "")
        T(body, line2, 11, C.text, 0, y); y = y + 26

        -- Recruiter tracker
        y = section(body, L["Recruiter tracker"] .. " - " .. L[per.label], y)
        local rc = { { L["Name"], 8 }, { L["Joined"], 150 }, { L["Stayed 7d+"], 215 }, { L["Promoted"], 290 },
                     { L["Still in"], 360 }, { L["Pitches"], 425 }, { L["Join %"], 490 } }
        for _, col in ipairs(rc) do T(body, col[1], 9, C.textDim, col[2], y) end
        y = y + 16
        if #s.recruiters == 0 then
            T(body, L["Nobody is credited with a join yet."], 10, C.silver, 8, y); y = y + ROW
        end
        for i, r in ipairs(s.recruiters) do
            local row = H.MakeRow(body, y, i, ROW)
            local function cell(text, x, col)
                local fs = UI:CreateText(row, text, 10, (col or C.silver).r, (col or C.silver).g, (col or C.silver).b)
                fs:SetPoint("LEFT", x, 0)
            end
            cell(r.name, 8, C.text)
            cell(numText(r.c.joined), 150, C.text)
            cell(numText(r.c.stayed), 215)
            cell(numText(r.c.promoted), 290)
            cell(numText(r.c.still), 360)
            cell(r.c.pitches > 0 and numText(r.c.pitches) or "-", 425)
            cell(r.conv and (r.conv .. "%") or "-", 490)
            y = y + ROW + 2
        end
        if s.unattributed > 0 then
            T(body, string.format(L["%d joins have no inviter on record."], s.unattributed), 9, C.textDim, 8, y); y = y + 16
        end
        T(body, L["Pitches and Join % are only known for whispers sent from this PC."], 9, C.textDim, 8, y); y = y + 24

        -- Officer tracker
        y = section(body, L["Officer tracker"] .. " - " .. L[per.label], y)
        local oc = { { L["Name"], 8 }, { L["Rank"], 130 }, { L["Recruits"], 235 }, { L["Strikes"], 290 }, { L["Kicks"], 345 },
                     { L["Events"], 395 }, { L["Raids"], 445 }, { L["Last on"], 495 }, { L["Weekly goal"], 555 } }
        for _, col in ipairs(oc) do T(body, col[1], 9, C.textDim, col[2], y) end
        y = y + 16
        if #s.officers == 0 then
            T(body, L["No officers found in the guild roster."], 10, C.silver, 8, y); y = y + ROW
        end
        for i, r in ipairs(s.officers) do
            local row = H.MakeRow(body, y, i, ROW)
            local function cell(text, x, col, w)
                local fs = UI:CreateText(row, text, 10, (col or C.silver).r, (col or C.silver).g, (col or C.silver).b)
                fs:SetPoint("LEFT", x, 0)
                if w then fs:SetWidth(w); fs:SetWordWrap(false); fs:SetJustifyH("LEFT") end
            end
            cell(r.name, 8, C.text, 118)
            cell(tostring(r.rank), 130, C.silver, 100)
            cell(numText(r.c.joined), 235)
            cell(numText(r.c.strikes), 290)
            cell(numText(r.c.kicks), 345)
            cell(numText(r.c.events), 395)
            cell(numText(r.c.raids), 445)
            cell(agoText(r.lastOnline), 495, r.online and C.online or C.silver)
            if r.goal then
                local g = r.goal
                local txt = string.format("%d/%d  %d/%d", g.recruits[1], g.recruits[2], g.events[1], g.events[2])
                cell(txt, 555, g.met and C.green or C.warn)
            else
                cell("-", 555)
            end
            y = y + ROW + 2
        end
        T(body, L["Weekly goal shows recruits and events this week against the goal set below."], 9, C.textDim, 8, y); y = y + 24

        -- Goals form
        y = section(body, L["Weekly goals"], y)
        T(body, L["Name"], 10, C.text, 0, y + 4)
        local nameBox = UI:CreateInput(body, 130, 22, { max = 40 })
        nameBox:SetPoint("TOPLEFT", 44, -y)
        T(body, L["Recruits"], 10, C.text, 190, y + 4)
        local recBox = UI:CreateInput(body, 36, 22, { numeric = true, max = 3, justify = "CENTER" })
        recBox:SetPoint("TOPLEFT", 250, -y)
        T(body, L["Events"], 10, C.text, 296, y + 4)
        local evBox = UI:CreateInput(body, 36, 22, { numeric = true, max = 3, justify = "CENTER" })
        evBox:SetPoint("TOPLEFT", 346, -y)
        B(body, L["Set goal"], 80, 394, y, function()
            local n = short(strtrim(nameBox:GetText() or ""))
            if n == "" then GuildOS:Print(L["Type a name first."]) return end
            local r, e = tonumber(recBox:GetText()) or 0, tonumber(evBox:GetText()) or 0
            store().goals[n] = (r > 0 or e > 0) and { recruits = r, events = e } or nil
            refresh()
        end, L["Zero for both clears the goal."])
        y = y + 30
        local gi = 0
        local names = {}
        for n in pairs(store().goals) do names[#names + 1] = n end
        table.sort(names)
        for _, n in ipairs(names) do
            local g = store().goals[n]
            T(body, string.format("%s: %d %s, %d %s", n, g.recruits or 0, L["recruits"], g.events or 0, L["events"]), 10, C.silver, 8, y)
            y = y + 16; gi = gi + 1
        end
        if gi == 0 then T(body, L["No goals set."], 10, C.silver, 8, y); y = y + 16 end
        y = y + 10

        -- Guild-wide controls
        y = section(body, L["Guild settings"], y)
        local maxRank = (GuildOS.db.settings and GuildOS.db.settings.officerMaxRank) or 1
        B(body, string.format(L["Officer line: rank %d and above"], maxRank), 230, 0, y, function()
            local nextRank = ((maxRank + 1) % (#OFFICER_RANK_STEPS))
            if GuildOS.SetOfficerMaxRank and GuildOS:SetOfficerMaxRank(nextRank) then refresh()
            else GuildOS:Print(L["Only an officer can change this."]) end
        end, L["Which ranks count as officers for OutlawOS. Every officer's addon follows this."])
        local days = GuildOS.TrialTracker and GuildOS.TrialTracker:GetDays() or 14
        B(body, string.format(L["Trial length: %d days"], days), 160, 240, y, function()
            if not GuildOS.TrialTracker then return end
            local steps = { 7, 10, 14, 21, 28 }
            local at = 1
            for i, v in ipairs(steps) do if v == days then at = i end end
            GuildOS.TrialTracker:SetDays(steps[(at % #steps) + 1])
            refresh()
        end, L["How long a recruit's trial runs before it is ready to review."])
        local auto = GuildOS.TrialTracker and GuildOS.TrialTracker:IsAutoOn()
        B(body, auto and L["Auto trials: on"] or L["Auto trials: off"], 140, 408, y, function()
            if GuildOS.TrialTracker then GuildOS.TrialTracker:SetAuto(not auto); refresh() end
        end, L["Start a trial automatically for every new member."])
        y = y + 30

        -- Leadership rounds
        y = section(body, L["Leadership round"], y)
        B(body, L["Post summary to officer chat"], 220, 0, y, function()
            if GuildOS.Office then Office:PostChat() end
        end, L["Sends one short line with this period's numbers to officer chat."])
        B(body, L["Copy for Discord"], 140, 230, y, function() showExport(Office.ExportText(snapshot)) end)
        y = y + 34

        -- Danger zone
        y = section(body, L["Danger zone"], y)
        B(body, L["Clear audit log"], 150, 0, y, function()
            confirm(L["Clear the whole audit log on this PC? Recruiter counts that come from it start over."], function()
                GuildOS.GuildManager:ClearLog(); refresh()
            end)
        end)
        B(body, L["Clear weekly goals"], 150, 160, y, function()
            confirm(L["Remove every weekly goal?"], function() store().goals = {}; refresh() end)
        end)
        B(body, L["Clear pitch counts"], 150, 320, y, function()
            confirm(L["Reset the whisper counts kept on this PC?"], function() store().pitches = {}; refresh() end)
        end)
        y = y + 34

        body:SetHeight(y)
        content:SetHeight(math.max(1, y))
    end

    refresh = function()
        local per = Office.PERIODS[periodIdx]
        for idx, b in pairs(periodBtns) do UI:SetSelected(b, idx == periodIdx) end
        snapshot = Office:Snapshot(per.key)
        draw()
    end

    copyBtn:SetScript("OnClick", function()
        snapshot = Office:Snapshot(Office.PERIODS[periodIdx].key)
        showExport(Office.ExportText(snapshot))
    end)
    chatBtn:SetScript("OnClick", function() Office:PostChat(Office.PERIODS[periodIdx].key) end)

    -- The roster arrives a moment after login: redraw when it does.
    local f = CreateFrame("Frame")
    f:RegisterEvent("GUILD_ROSTER_UPDATE")
    f:SetScript("OnEvent", function() if panel:IsShown() then refresh() end end)

    return refresh
end

function Office:PostChat(periodKey)
    if not self:CanAccess() then return end
    local s = self:Snapshot(periodKey or "week")
    SendChatMessage(Office.ChatLine(s), "OFFICER")
end
