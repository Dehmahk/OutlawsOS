----------------------------------------------------------------------
-- OutlawOS - Trials panel (Recruitment > Trials)
-- The officers' list of trial members: search, sort and filter, the promotion checklist on every row,
-- bulk actions, reasons on every decision, and an undo. Rows are pooled and built once, so a redraw of
-- hundreds of trials adds no frames.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

local GAP = type(UI.GAP) == "number" and UI.GAP or 8
local WHITE8 = "Interface\\Buttons\\WHITE8x8"
local DAY = 86400
local ROW_H, STEP = 26, 28
local PAGE = 50
local FIELD_H = 22
local DISCORD = "discord.gg/AdD9kFnQWu"

-- Column x positions (left edge, inside a row).
local X = {
    check = 4, name = 24, level = 156, last = 226, joined = 288, sponsor = 336, due = 428,
    marks = 476, act = 548, status = 580, promote = 672, extend = 742, decline = 806, claim = 874, notes = 936,
}

local function TT() return GuildOS.TrialTracker end

local function color(fs, c) fs:SetTextColor(c.r, c.g, c.b) end

----------------------------------------------------------------------
-- Dialogs (GuildOS's own: never Blizzard's StaticPopup)
----------------------------------------------------------------------
local function boxText(dialog)
    local box = GuildOS.Compat.PopupEditBox(dialog)
    return box and box:GetText() or ""
end

local function afterChange()
    local p = GuildOS.trialsPanel
    if p then GuildOS:RefreshTrialsPanel(p) end
    if GuildOS.PeopleDashRefresh then GuildOS:SafeCall(GuildOS.PeopleDashRefresh) end
end

local function reasonDialog(def)
    def.button2 = CANCEL
    def.hasEditBox = true
    def.maxLetters = 80
    def.OnShow = function(self)
        local box = GuildOS.Compat.PopupEditBox(self)
        if box then box:SetText(""); box:SetFocus() end
    end
    def.EditBoxOnEscapePressed = function(editBox) editBox:GetParent():Hide() end
    def.timeout, def.whileDead, def.hideOnEscape, def.preferredIndex = 0, true, true, 3
    return def
end

GuildOS.Dialogs["OUTLAWOS_TRIAL_DECLINE"] = reasonDialog({
    text = "Decline %s?\nA short reason is optional and goes in the audit log.",
    button1 = "Decline",
    OnAccept = function(self, data)
        local n = TT():UpdateMany(data.keys, TT().STATUS.DENIED, boxText(self))
        GuildOS:Print(string.format("Declined %d trial(s). Undo last brings them back.", n))
        if data.clear then data.clear() end
        afterChange()
    end,
})

GuildOS.Dialogs["OUTLAWOS_TRIAL_EXTEND"] = reasonDialog({
    text = "Give %s 7 more days?\nA short reason is optional and goes in the audit log.",
    button1 = "Extend 7 days",
    OnAccept = function(self, data)
        if TT():Extend(data.key, 7, boxText(self)) then
            GuildOS:Print(data.label .. " has 7 more days.")
        end
        afterChange()
    end,
})

GuildOS.Dialogs["OUTLAWOS_TRIAL_SPONSOR"] = reasonDialog({
    text = "Who recruited %s?\nType a name, or your own to claim them.",
    button1 = "Set sponsor",
    OnAccept = function(self, data)
        local ok, credited = TT():SetSponsor(data.key, boxText(self))
        if ok then GuildOS:Print("Sponsor set for " .. data.label .. ", and the recruit is credited to them.")
        elseif credited then GuildOS:Print(data.label .. " is already credited to " .. credited .. ", so nothing changed.") end
        afterChange()
    end,
})

GuildOS.Dialogs["OUTLAWOS_TRIAL_PROMOTE_MANY"] = {
    text = "Approve %s?\nRank changes are Blizzard-protected: the guild panel opens and you promote them there.",
    button1 = "Approve", button2 = CANCEL,
    OnAccept = function(self, data)
        local names = {}
        for _, key in ipairs(data.keys) do names[#names + 1] = key:match("^([^-]+)") or key end
        local n = TT():UpdateMany(data.keys, TT().STATUS.APPROVED, "bulk approve")
        GuildOS:Print(string.format("Approved %d trial(s). Promote in the guild panel: |cffFFD700%s|r", n, table.concat(names, ", ")))
        if GuildOS.GuildManager and GuildOS.GuildManager.OpenNativeGuild then GuildOS.GuildManager:OpenNativeGuild(names[1]) end
        if data.clear then data.clear() end
        afterChange()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

GuildOS.Dialogs["OUTLAWOS_TRIAL_CLOSE_STALE"] = {
    text = "Close %s?\nThey are closed without a decision and nobody's rank changes. Undo last brings them back.",
    button1 = "Close them", button2 = CANCEL,
    OnAccept = function(self, data)
        local n = TT():CloseStale(data.days, "stale")
        GuildOS:Print(string.format("Closed %d stale trial(s).", n))
        afterChange()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

----------------------------------------------------------------------
-- What the panel knows about each trial, read once per redraw
----------------------------------------------------------------------
local function eko() return GuildOS.EKO end

local function rules()
    local E = eko()
    local ok, db = pcall(function() return E and E:DB() end)
    local r = ok and db and db.ready or {}
    return { minDays = tonumber(r.minDays) or 7, minLevels = tonumber(r.minLevels) or 3, onlineDays = tonumber(r.onlineDays) or 2 }
end

local function gather(trials)
    local E = eko()
    local roster = {}
    if E then local ok, r = pcall(E.Roster, E); if ok and r then roster = r end end
    local lotwText = ""
    if E then local ok, l = pcall(E.Lotw, E); if ok and type(l) == "table" then lotwText = l.text or "" end end
    local rl = rules()
    local now = GetServerTime()
    local out = {}
    -- Built once for the whole list: the journal, bounty and LotW lookups, and the alt groups. Walking
    -- them per trial (1,100+ of them) was what made this page lag.
    local idx
    if E and E.ReadyIndex then local ok, i = pcall(E.ReadyIndex, E); if ok and type(i) == "table" then idx = i end end
    local links = (GuildOS.db and GuildOS.db.altLinks) or {}
    local groups
    if next(links) and GuildOS.AltRootOf then
        groups = {}
        for k in pairs(links) do
            local r = GuildOS.AltRootOf(links, k)
            if r then
                local g = groups[r]
                if not g then g = { r }; groups[r] = g end
                if k ~= r then g[#g + 1] = k end
            end
        end
    end
    for _, t in ipairs(trials) do
        local key, data = t.key, t.data
        local short = key:match("^([^-]+)") or key
        local m = roster[short]
        local mem = GuildOS.db.members[key] or (E and E:MemberRecord(short, m and m.full)) or nil
        local level = (m and m.level and m.level > 0 and m.level) or (mem and mem.level and mem.level > 0 and mem.level) or nil
        local first
        if E and level then local ok, f = pcall(E.FirstLevel, E, short, level); if ok then first = f end end
        local gained = (level and first) and (level - first) or nil
        local hoursOff = m and (m.online and 0 or m.hoursOff) or nil
        -- Last online is the freshest of the trial's whole family: if an alt linked to them was on more
        -- recently than this character, its time counts (and the row says "alt"), so nobody who has been
        -- playing their alt looks inactive. Only alts in the guild roster have a time to read.
        local viaAlt, altOnlineFull
        local okL, linked = true, nil
        if groups and GuildOS.AltRootOf then
            local r = GuildOS.AltRootOf(links, key)
            linked = r and groups[r] or nil
        end
        if okL and type(linked) == "table" and #linked > 1 then
            for _, ck in ipairs(linked) do
                local cs = ck:match("^([^-]+)") or ck
                local am = (cs ~= short) and roster[cs] or nil
                if am then
                    local ah = am.online and 0 or (am.hoursOff or 0)
                    if hoursOff == nil or ah < hoursOff or (am.online and not (m and m.online)) then
                        hoursOff, viaAlt = ah, cs
                        altOnlineFull = am.online and (am.full or cs) or nil
                    end
                end
            end
        end
        local anyOnline = (m and m.online) or altOnlineFull ~= nil
        local joinedAt = (E and select(2, pcall(E.JoinedAt, E, short))) or nil
        if type(joinedAt) ~= "number" then joinedAt = tonumber(data.startDate) or nil end
        local joinedDays = joinedAt and math.floor((now - joinedAt) / DAY) or nil
        local gos = (mem and mem.addonVersion) and true or false
        local discord = TT():HasDiscord(data)
        local active = (hoursOff ~= nil) and (anyOnline or hoursOff <= rl.onlineDays * 24) or false
        local need = (E and E.LevelNeed and E.NewRules and E.NewRules(joinedAt)) and E.LevelNeed(level) or rl.minLevels
        local levelsOk = gained ~= nil and gained >= need
        local clears, bounty, lotw = 0, 0, false
        if idx then
            local low = short:lower()
            clears, bounty, lotw = idx.clears[short] or 0, idx.bounty[low] or 0, idx.lotw[low] and true or false
        elseif E then
            local ok1, c = pcall(E.DungeonClears, E, short); if ok1 then clears = c or 0 end
            local ok2, b = pcall(E.BountyDoneBy, E, short); if ok2 then bounty = b or 0 end
            local ok3, w = pcall(E.LotwListed, E, lotwText, short); if ok3 then lotw = w and true or false end
        end
        local state = TT():GetState(key)
        local endAt = TT():EndOf(data)
        out[#out + 1] = {
            key = key, data = data, short = short, m = m, mem = mem, state = state, group = t.group,
            level = level, gained = gained, hoursOff = hoursOff, online = anyOnline and true or false,
            viaAlt = viaAlt, altOnlineFull = altOnlineFull,
            joinedDays = joinedDays, gos = gos, discord = discord, active = active, levelsOk = levelsOk,
            ready = gos and discord and active and levelsOk and (joinedDays or 0) >= rl.minDays,
            clears = clears, bounty = bounty, lotw = lotw, act = clears + bounty + (lotw and 1 or 0),
            dueIn = (endAt - now) / DAY, class = m and m.class or (mem and mem.class) or nil,
            notes = type(data.notes) == "table" and #data.notes or 0,
            start = tonumber(data.startDate) or 0,
        }
    end
    return out, rl
end

----------------------------------------------------------------------
-- Sorting and filtering
----------------------------------------------------------------------
local SORTS = {
    { "default", "Sort: Default" }, { "due", "Sort: Days left" }, { "gain", "Sort: Levels gained" },
    { "last", "Sort: Last online" }, { "joined", "Sort: Joined" }, { "act", "Sort: Activity" }, { "name", "Sort: Name" },
}
local BANDS = { { 0, 0, "Level: any" }, { 1, 19, "Level: 1-19" }, { 20, 39, "Level: 20-39" }, { 40, 60, "Level: 40-60" } }

local function sorter(mode)
    local function tie(a, b) return a.short < b.short end
    if mode == "due" then
        return function(a, b) if a.dueIn ~= b.dueIn then return a.dueIn < b.dueIn end return tie(a, b) end
    elseif mode == "gain" then
        return function(a, b)
            local x, y = a.gained or -999, b.gained or -999
            if x ~= y then return x > y end return tie(a, b)
        end
    elseif mode == "last" then
        return function(a, b)
            local x, y = a.hoursOff or 1e9, b.hoursOff or 1e9
            if x ~= y then return x < y end return tie(a, b)
        end
    elseif mode == "joined" then
        return function(a, b) if a.start ~= b.start then return a.start > b.start end return tie(a, b) end
    elseif mode == "act" then
        return function(a, b) if a.act ~= b.act then return a.act > b.act end return tie(a, b) end
    elseif mode == "name" then
        return tie
    end
    -- Default: those who meet the checklist first, then the newest start.
    return function(a, b)
        if a.ready ~= b.ready then return a.ready end
        if a.start ~= b.start then return a.start > b.start end
        return tie(a, b)
    end
end

local function passes(e, st)
    if st.query ~= "" and not e.short:lower():find(st.query, 1, true) then return false end
    if st.status == "ready" and e.state ~= "review" then return false end
    if st.status == "progress" and e.state ~= "trial" then return false end
    if st.status == "checked" and not e.ready then return false end
    -- Unclaimed is for trials still open: decided, closed and left ones have nobody left to credit.
    if st.status == "unclaimed" and (not TT().IsAutoSponsor(e.data and e.data.sponsor) or (e.state ~= "review" and e.state ~= "trial")) then return false end
    if st.class ~= "any" and e.class ~= st.class then return false end
    local band = BANDS[st.band]
    if band[2] > 0 and not (e.level and e.level >= band[1] and e.level <= band[2]) then return false end
    return true
end

----------------------------------------------------------------------
-- Display helpers
----------------------------------------------------------------------
local function lastOnlineText(e)
    if e.hoursOff == nil then return "no data", C.textDim or C.silver end
    local alt = e.viaAlt and " alt" or ""
    if e.online then return "online" .. alt, C.green end
    local h = e.hoursOff or 0
    local txt = h < 1 and "<1h" or (h < 48 and (math.floor(h) .. "h") or (math.floor(h / 24) .. "d"))
    return txt .. alt, (h >= 72 and C.red) or (h >= 48 and C.warn) or C.silver
end

local function levelText(e)
    if not e.level then
        return (e.m and not e.online) and "offline" or "no data", C.textDim or C.silver
    end
    if e.gained and e.gained ~= 0 then
        return string.format("%d (%s%d)", e.level, e.gained > 0 and "+" or "", e.gained), e.gained > 0 and C.green or C.red
    end
    return tostring(e.level), C.silver
end

local function dueText(e)
    if e.state == "trial" then
        return math.max(0, math.floor(e.dueIn)) .. "d", e.dueIn > 14 and C.green or (e.dueIn > 7 and C.warn or C.red)
    elseif e.state == "review" then
        return "+" .. math.max(0, math.floor(-e.dueIn)) .. "d", C.red
    end
    return "-", C.silver
end

local STATE_LABEL = {
    review = { "READY", "red" }, trial = { "IN PROGRESS", "textSoft" }, left = { "LEFT", "silver" },
    approved = { "APPROVED", "green" }, denied = { "DENIED", "red" }, closed = { "CLOSED", "silver" },
}

local function nudgeText(e)
    local parts = {}
    if not e.gos then parts[#parts + 1] = "install OutlawOS (ask in guild chat)" end
    if not e.discord then parts[#parts + 1] = "join our Discord " .. DISCORD .. " and /register" end
    if not e.levelsOk then parts[#parts + 1] = "level up a bit" end
    if not e.active then parts[#parts + 1] = "hop on when you can" end
    if #parts == 0 then return nil end
    local msg = "Hey! Quick check-in from Eastern Kingdoms Outlaws. For Outlaw rank you still need to: "
        .. table.concat(parts, "; ") .. ". Thanks!"
    if #msg > 255 then msg = msg:sub(1, 252) .. "..." end
    return msg
end

local function whisperTarget(e)
    -- The trial's own character when it is on, else the linked alt they are playing.
    return (e.m and e.m.online and (e.m.full or e.short)) or e.altOnlineFull or nil
end

local function tip(frame, fn)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        fn(self, GameTooltip)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

----------------------------------------------------------------------
-- Small controls
----------------------------------------------------------------------
local function chipBar(parent, opts, onPick, width)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(FIELD_H)
    local buttons, prev = {}, nil
    for _, o in ipairs(opts) do
        local b = UI:CreateButton(bar, o[2], width or 70, FIELD_H)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", 0, 0) end
        b.key = o[1]
        b:SetScript("OnClick", function() bar.Select(o[1]); onPick(o[1]) end)
        buttons[#buttons + 1] = b
        prev = b
    end
    function bar.Select(key)
        for _, b in ipairs(buttons) do UI:SetSelected(b, b.key == key) end
    end
    bar.last = prev
    bar:SetWidth((width or 70) * #opts + 4 * (#opts - 1))
    return bar
end

----------------------------------------------------------------------
-- A pooled row
----------------------------------------------------------------------
local MARKS = {
    { "A", "OutlawOS installed", "gos" },
    { "D", "Joined the Discord (click to set, officers only)", "discord" },
    { "L", "Gained enough levels", "levelsOk" },
    { "O", "Online recently", "active" },
}

local function newRow(panel, content)
    local row = CreateFrame("Button", nil, content, "BackdropTemplate")
    row:SetHeight(ROW_H)
    row:SetBackdrop({ bgFile = WHITE8 })
    local function fs(size, x, w, justify)
        local t = UI:CreateText(row, "", size or 10, 1, 1, 1)
        t:SetPoint("LEFT", x, 0)
        if w then t:SetWidth(w); t:SetJustifyH(justify or "LEFT"); t:SetWordWrap(false) end
        return t
    end

    row.pick = UI:CreateButton(row, "", 16, 16)
    row.pick:SetPoint("LEFT", X.check, 0)
    row.pick:SetScript("OnClick", function()
        local e = row.entry
        if not e then return end
        panel.selected[e.key] = (not panel.selected[e.key]) or nil
        GuildOS:RefreshTrialsPanel(panel)
    end)
    tip(row.pick, function(_, g) g:SetText("Select for a bulk action") end)

    row.arrow = fs(10, 12, 10)
    row.arrow:ClearAllPoints(); row.arrow:SetPoint("LEFT", X.check + 18, 0)
    row.name = fs(10, X.name + 8, 126)
    row.level = fs(9, X.level, 66)
    row.last = fs(9, X.last, 58)
    row.joined = fs(9, X.joined, 44)
    row.sponsor = fs(10, X.sponsor, 90)
    row.due = fs(10, X.due, 44)

    row.marks = {}
    for i, mk in ipairs(MARKS) do
        local b = CreateFrame("Button", nil, row)
        b:SetSize(16, 20)
        b:SetPoint("LEFT", X.marks + (i - 1) * 17, 0)
        b.t = UI:CreateText(b, mk[1], 10, 1, 1, 1)
        b.t:SetPoint("CENTER")
        b.field = mk[3]
        tip(b, function(self, g)
            local e = row.entry
            if not e then return end
            g:SetText(mk[2])
            g:AddLine(e[self.field] and "Yes" or "Not yet", e[self.field] and 0.4 or 1, e[self.field] and 1 or 0.4, 0.4)
        end)
        if mk[3] == "discord" then
            b:SetScript("OnClick", function()
                local e = row.entry
                if e and GuildOS:IsOfficer() then
                    TT():SetDiscord(e.key, not e.discord)
                    GuildOS:RefreshTrialsPanel(panel)
                end
            end)
        end
        row.marks[i] = b
    end

    row.act = fs(10, X.act, 30)
    local actHit = CreateFrame("Frame", nil, row)
    actHit:SetPoint("LEFT", X.act, 0); actHit:SetSize(30, ROW_H)
    actHit:EnableMouse(true)
    tip(actHit, function(_, g)
        local e = row.entry
        if not e then return end
        g:SetText("Activity")
        g:AddLine(string.format("Dungeon clears: %d", e.clears), 1, 1, 1)
        g:AddLine(string.format("Bounty Board clears: %d", e.bounty), 1, 1, 1)
        g:AddLine("Location of the Week entry: " .. (e.lotw and "yes" or "no"), 1, 1, 1)
    end)

    row.status = fs(10, X.status, 88)
    local statusHit = CreateFrame("Frame", nil, row)
    statusHit:SetPoint("LEFT", X.status, 0); statusHit:SetSize(88, ROW_H)
    statusHit:EnableMouse(true)
    tip(statusHit, function(_, g)
        local e = row.entry
        if not e then return end
        local d = e.data
        g:SetText(row.status:GetText() or "")
        if d.resolvedBy then
            g:AddLine(string.format("By %s, %s", d.resolvedBy, GuildOS:DateText(d.resolvedDate or 0, "/%y")), 1, 1, 1)
        end
        if d.resolveReason then g:AddLine("Reason: " .. d.resolveReason, 0.8, 0.8, 0.8, true) end
        if e.state == "review" or e.state == "trial" then
            g:AddLine(string.format("Started %s", GuildOS:DateText(e.start, "/%y")), 0.8, 0.8, 0.8)
            if (tonumber(d.extraDays) or 0) > 0 then g:AddLine(string.format("Extended %d days", d.extraDays), 0.8, 0.8, 0.8) end
        end
    end)

    row.promote = UI:CreateButton(row, "Promote", 66, 18)
    row.promote:SetPoint("LEFT", X.promote, 0)
    row.promote:SetScript("OnClick", function()
        local e = row.entry
        if not e then return end
        if TT():UpdateStatus(e.key, TT().STATUS.APPROVED, "approved") then
            GuildOS:Print(string.format("Approved %s. Rank changes are Blizzard-protected: promote them in the guild panel.", e.short))
            if GuildOS.GuildManager and GuildOS.GuildManager.OpenNativeGuild then GuildOS.GuildManager:OpenNativeGuild(e.short) end
        end
        GuildOS:RefreshTrialsPanel(panel)
    end)
    tip(row.promote, function(_, g) g:SetText("Approve for promotion"); g:AddLine("Undo last takes it back.", 0.8, 0.8, 0.8) end)

    row.extend = UI:CreateButton(row, "Extend", 58, 18)
    row.extend:SetPoint("LEFT", X.extend, 0)
    row.extend:SetScript("OnClick", function()
        local e = row.entry
        if e then GuildOS:ShowDialog("OUTLAWOS_TRIAL_EXTEND", e.short, nil, { key = e.key, label = e.short }) end
    end)
    tip(row.extend, function(_, g) g:SetText("Give 7 more days"); g:AddLine("For somebody who is close.", 0.8, 0.8, 0.8) end)

    row.decline = UI:CreateButton(row, "Decline", 62, 18)
    row.decline:SetPoint("LEFT", X.decline, 0)
    row.decline:SetScript("OnClick", function()
        local e = row.entry
        if e then GuildOS:ShowDialog("OUTLAWOS_TRIAL_DECLINE", e.short, nil, { keys = { e.key } }) end
    end)
    tip(row.decline, function(_, g) g:SetText("Decline the trial"); g:AddLine("A reason is optional.", 0.8, 0.8, 0.8) end)

    row.claim = UI:CreateButton(row, "Claim", 54, 18)
    row.claim:SetPoint("LEFT", X.claim, 0)
    row.claim:SetScript("OnClick", function()
        local e = row.entry
        if not e then return end
        local me = (GuildOS.Compat.PlayerName() or ""):match("^([^-]+)") or ""
        local ok, credited = TT():SetSponsor(e.key, me)
        if ok then GuildOS:Print("You are the sponsor of " .. e.short .. ", and the recruit is credited to you.")
        elseif credited then GuildOS:Print(e.short .. " is already credited to " .. credited .. ", so nothing changed.") end
        GuildOS:RefreshTrialsPanel(panel)
    end)
    tip(row.claim, function(_, g) g:SetText("Claim this recruit"); g:AddLine("Makes you their sponsor and credits the join to you.", 0.8, 0.8, 0.8) end)
    row.noteMark = fs(9, X.notes, 24)
    row:SetScript("OnClick", function()
        local e = row.entry
        if not e then return end
        panel.expanded[e.key] = (not panel.expanded[e.key]) or nil
        GuildOS:RefreshTrialsPanel(panel)
    end)
    row:SetScript("OnEnter", function(self)
        local c = C.rowHover
        self:SetBackdropColor(c.r, c.g, c.b, c.a)
    end)
    row:SetScript("OnLeave", function(self)
        local c = self.base
        if c then self:SetBackdropColor(c.r, c.g, c.b, c.a) end
    end)
    return row
end

local function fillRow(panel, row, e, zebra)
    row.entry = e
    local base = zebra and C.row2 or C.row1
    local a = base.a
    if e.ready and (e.state == "trial" or e.state == "review") then
        base = { r = 0.12, g = 0.28, b = 0.14, a = 0.55 }
    else
        base = { r = base.r, g = base.g, b = base.b, a = a }
    end
    row.base = base
    row:SetBackdropColor(base.r, base.g, base.b, base.a)

    local open = e.state == "trial" or e.state == "review"
    row.pick.label:SetText(panel.selected[e.key] and "x" or "")
    row.pick:SetShown(open)
    row.arrow:SetText(panel.expanded[e.key] and "v" or ">")

    local pr, pg, pb = 1, 1, 1
    if e.class then pr, pg, pb = GuildOS:GetClassColor(e.class) end
    row.name:SetText(e.short); row.name:SetTextColor(pr, pg, pb)

    local lt, lc = levelText(e); row.level:SetText(lt); color(row.level, lc)
    local ot, oc = lastOnlineText(e); row.last:SetText(ot); color(row.last, oc)
    row.joined:SetText(e.joinedDays and (e.joinedDays .. "d") or "-"); color(row.joined, C.silver)

    local sponsor = e.data.sponsor
    if TT().IsAutoSponsor(sponsor) then
        row.sponsor:SetText("Unclaimed"); color(row.sponsor, C.textDim or C.silver)
    else
        row.sponsor:SetText(sponsor); color(row.sponsor, C.silver)
    end

    local dt, dc = dueText(e); row.due:SetText(dt); color(row.due, dc)

    for _, b in ipairs(row.marks) do
        local on = e[b.field]
        b.t:SetTextColor(on and 0.4 or 0.55, on and 0.9 or 0.35, on and 0.4 or 0.35)
        b:SetShown(open)
    end
    row.act:SetText(tostring(e.act)); color(row.act, e.act > 0 and C.green or C.silver)

    local info = STATE_LABEL[e.state] or { tostring(e.data.status or "?"), "silver" }
    row.status:SetText(info[1]); color(row.status, C[info[2]] or C.silver)

    row.promote:SetShown(open); row.extend:SetShown(open); row.decline:SetShown(open)
    row.claim:SetShown(open and TT().IsAutoSponsor(e.data and e.data.sponsor))
    row.noteMark:SetText(e.notes > 0 and ("N" .. e.notes) or ""); color(row.noteMark, C.label)
end

----------------------------------------------------------------------
-- A pooled detail block under an expanded row: sponsor, nudge, notes, add a comment
----------------------------------------------------------------------
local function newDetail(panel, content)
    local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE8 })
    f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.8)

    f.info = UI:CreateText(f, "", 9, C.silver.r, C.silver.g, C.silver.b)
    f.info:SetPoint("TOPLEFT", 10, -6)

    f.claim = UI:CreateButton(f, "Set sponsor", 86, 20)
    f.claim:SetPoint("TOPRIGHT", -10, -4)
    f.claim:SetScript("OnClick", function()
        local e = f.entry
        if e then GuildOS:ShowDialog("OUTLAWOS_TRIAL_SPONSOR", e.short, nil, { key = e.key, label = e.short }) end
    end)
    tip(f.claim, function(_, g) g:SetText("Name who recruited them, or claim them yourself") end)

    f.mine = UI:CreateButton(f, "Claim", 56, 20)
    f.mine:SetPoint("RIGHT", f.claim, "LEFT", -4, 0)
    f.mine:SetScript("OnClick", function()
        local e = f.entry
        if not e then return end
        local me = (GuildOS.Compat.PlayerName() or ""):match("^([^-]+)") or ""
        local ok, credited = TT():SetSponsor(e.key, me)
        if ok then GuildOS:Print("You are the sponsor of " .. e.short .. ", and the recruit is credited to you.")
        elseif credited then GuildOS:Print(e.short .. " is already credited to " .. credited .. ", so nothing changed.") end
        GuildOS:RefreshTrialsPanel(panel)
    end)
    tip(f.mine, function(_, g) g:SetText("Make yourself their sponsor") end)

    f.nudge = UI:CreateButton(f, "Nudge", 56, 20)
    f.nudge:SetPoint("RIGHT", f.mine, "LEFT", -4, 0)
    f.nudge:SetScript("OnClick", function()
        local e = f.entry
        if not e then return end
        local to, msg = whisperTarget(e), nudgeText(e)
        if not msg then GuildOS:Print(e.short .. " meets everything on the checklist.") return end
        if not to then GuildOS:Print(e.short .. " is offline: nudge them when they are on.") return end
        SendChatMessage(msg, "WHISPER", nil, to)
        GuildOS:Print("Nudged " .. e.short .. ".")
    end)
    tip(f.nudge, function(_, g)
        local e = f.entry
        g:SetText("Whisper what is still missing")
        if e then g:AddLine(nudgeText(e) or "Nothing missing.", 0.8, 0.8, 0.8, true) end
    end)

    f.notes = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(f.notes, 9)
    f.notes:SetPoint("TOPLEFT", 14, -28)
    f.notes:SetJustifyH("LEFT"); f.notes:SetWordWrap(true)

    f.addBtn = UI:CreateButton(f, L["Add"], 50, 22)
    f.addBox = UI:CreateInput(f, 200, 22, { max = 200, placeholder = L["Add comment..."] })
    local function add()
        local e = f.entry
        local text = f.addBox:GetText()
        if e and text and strtrim(text) ~= "" then
            TT():AddTrialNote(e.key, strtrim(text))
            f.addBox:SetText(""); f.addBox:ClearFocus()
            GuildOS:RefreshTrialsPanel(panel)
        end
    end
    f.addBtn:SetScript("OnClick", add)
    f.addBox:SetScript("OnEnterPressed", add)
    return f
end

local function fillDetail(panel, f, e, content)
    f.entry = e
    local d = e.data
    local sponsor = TT().IsAutoSponsor(d.sponsor) and "unclaimed" or d.sponsor
    f.info:SetText(string.format("Started %s  |  Day %d  |  Sponsor: %s  |  Discord: %s",
        GuildOS:DateText(e.start, "/%y"), e.joinedDays or 0, sponsor, e.discord and "yes" or "not yet"))

    local open = e.state == "trial" or e.state == "review"
    f.claim:SetShown(open); f.mine:SetShown(open); f.nudge:SetShown(open)

    local lines = {}
    for _, n in ipairs(type(d.notes) == "table" and d.notes or {}) do
        local dateStr = n.timestamp and GuildOS:DateText(n.timestamp, " %H:%M") or ""
        lines[#lines + 1] = string.format("|cffAAAAAA[%s %s]|r %s", n.author or "?", dateStr, n.text or "")
    end
    f.notes:SetWidth(math.max(1, content:GetWidth() - 60))
    f.notes:SetText(#lines > 0 and table.concat(lines, "\n") or "|cff888888No comments yet.|r")
    local noteH = f.notes:GetStringHeight() + 4

    f.addBox:ClearAllPoints(); f.addBtn:ClearAllPoints()
    f.addBtn:SetPoint("TOPRIGHT", -10, -(28 + noteH + 4))
    f.addBox:SetPoint("TOPLEFT", 10, -(28 + noteH + 4))
    f.addBox:SetPoint("RIGHT", f.addBtn, "LEFT", -4, 0)
    local h = 28 + noteH + 4 + 22 + 8
    f:SetHeight(h)
    return h
end

----------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------
function GuildOS:CreateTrialsPanel(parent)
    local panel = parent
    GuildOS.trialsPanel = panel
    local scrollParent = CreateFrame("Frame", nil, parent)
    scrollParent:SetPoint("TOPLEFT", 0, -GAP)
    scrollParent:SetPoint("BOTTOMRIGHT", -GAP, GAP)
    panel.scrollParent = scrollParent

    panel.st = { query = "", status = "all", sort = 1, class = "any", band = 1 }
    panel.selected, panel.expanded = {}, {}
    panel.collapsed = { done = true }
    panel.limits = {}
    panel.rows, panel.headers, panel.details, panel.more = {}, {}, {}, {}

    local title = UI:CreateSectionTitle(scrollParent, L["Trial Members"], true)
    title:SetPoint("TOPLEFT", 0, 0)

    local statusText = UI:CreateText(scrollParent, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    statusText:SetPoint("TOPLEFT", 0, -22)
    panel.statusText = statusText

    -- The guild's length and the switch for new members (issue #249).
    local ROW_Y = -40
    local daysLabel = UI:CreateText(scrollParent, L["Trial length (days)"], 11, C.text.r, C.text.g, C.text.b)
    daysLabel:SetPoint("LEFT", scrollParent, "TOPLEFT", 0, ROW_Y - 11)
    local daysBox = UI:CreateInput(scrollParent, 48, 22, { numeric = true, max = 3 })
    daysBox:SetPoint("LEFT", daysLabel, "RIGHT", 8, 0)
    daysBox:HookScript("OnEscapePressed", function(self) self:SetText(tostring(TT() and TT():GetDays() or "")) end)
    UI:AttachSaveButton(daysBox, function(box)
        local ok, why = TT():SetDays(box:GetText())
        if ok then
            GuildOS:Print(string.format(L["Trials now last %d days, the running ones included."], TT():GetDays()))
        elseif why == "range" then
            GuildOS:Print(string.format(L["Trial length must be a whole number of days from %d to %d."], TT().MIN_DAYS, TT().MAX_DAYS))
        end
        box:SetText(tostring(TT():GetDays()))
        GuildOS:RefreshTrialsPanel(panel)
    end)
    local autoCb = UI:CreateCheckbox(scrollParent, L["Every new member starts as a trial"], 18)
    autoCb:SetPoint("LEFT", daysBox.saveButton, "RIGHT", 16, 0)
    autoCb.checkbox.onChanged = function(cb, checked)
        TT():SetAuto(checked)
        cb:SetChecked(TT():IsAutoOn())
    end
    local configHint = UI:CreateText(scrollParent,
        L["A new length moves the end of every running trial. Nobody already in the guild becomes a trial."],
        10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    configHint:SetPoint("TOPLEFT", 0, ROW_Y - 22 - 6)
    panel.trialDaysBox, panel.trialAutoCb = daysBox, autoCb.checkbox

    -- Search, status chips, sort, class and level filters.
    local R2 = ROW_Y - 22 - 6 - 14 - 4
    local search = UI:CreateInput(scrollParent, 150, FIELD_H, { max = 24, placeholder = "Search name..." })
    search:SetPoint("TOPLEFT", 0, R2)
    search:HookScript("OnTextChanged", function(self)
        panel.st.query = strtrim(self:GetText() or ""):lower()
        GuildOS:RefreshTrialsPanel(panel)
    end)
    panel.search = search

    local chips = chipBar(scrollParent, {
        { "all", "All" }, { "ready", "Ready" }, { "progress", "In progress" }, { "checked", "Checklist met" }, { "unclaimed", "Unclaimed" },
    }, function(key) panel.st.status = key; GuildOS:RefreshTrialsPanel(panel) end, 90)
    chips:SetPoint("LEFT", search, "RIGHT", 8, 0)
    chips.Select("all")

    local sortBtn = UI:CreateButton(scrollParent, SORTS[1][2], 150, FIELD_H)
    sortBtn:SetPoint("LEFT", chips, "RIGHT", 8, 0)
    sortBtn:SetScript("OnClick", function()
        panel.st.sort = panel.st.sort % #SORTS + 1
        sortBtn.label:SetText(SORTS[panel.st.sort][2])
        GuildOS:RefreshTrialsPanel(panel)
    end)
    local classBtn = UI:CreateButton(scrollParent, "Class: any", 120, FIELD_H)
    classBtn:SetPoint("LEFT", sortBtn, "RIGHT", 6, 0)
    classBtn:SetScript("OnClick", function()
        local list = panel.classList or { "any" }
        local at = 1
        for i, c in ipairs(list) do if c == panel.st.class then at = i end end
        panel.st.class = list[at % #list + 1]
        local nice = panel.st.class == "any" and "any" or ((LOCALIZED_CLASS_NAMES_MALE or {})[panel.st.class] or panel.st.class)
        classBtn.label:SetText("Class: " .. nice)
        GuildOS:RefreshTrialsPanel(panel)
    end)
    local bandBtn = UI:CreateButton(scrollParent, BANDS[1][3], 112, FIELD_H)
    bandBtn:SetPoint("LEFT", classBtn, "RIGHT", 6, 0)
    bandBtn:SetScript("OnClick", function()
        panel.st.band = panel.st.band % #BANDS + 1
        bandBtn.label:SetText(BANDS[panel.st.band][3])
        GuildOS:RefreshTrialsPanel(panel)
    end)

    -- Bulk and housekeeping actions.
    local R3 = R2 - FIELD_H - 6
    local function btn(text, w, anchor, dx)
        local b = UI:CreateButton(scrollParent, text, w, FIELD_H)
        if anchor then b:SetPoint("LEFT", anchor, "RIGHT", dx or 6, 0) else b:SetPoint("TOPLEFT", 0, R3) end
        return b
    end
    local selReady = btn("Select ready", 96)
    local selClear = btn("Clear", 54, selReady)
    local bulkPromote = btn("Promote selected", 120, selClear)
    local bulkDecline = btn("Decline selected", 116, bulkPromote)
    local bulkNudge = btn("Nudge selected", 108, bulkDecline)
    local staleBtn = btn("Close stale", 88, bulkNudge, 18)
    local staleBox = UI:CreateInput(scrollParent, 36, FIELD_H, { numeric = true, max = 3 })
    staleBox:SetPoint("LEFT", staleBtn, "RIGHT", 6, 0)
    staleBox:SetText("7")
    local staleLbl = UI:CreateText(scrollParent, "days overdue", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    staleLbl:SetPoint("LEFT", staleBox, "RIGHT", 6, 0)
    local undoBtn = btn("Undo last", 96, nil)
    undoBtn:ClearAllPoints()
    undoBtn:SetPoint("LEFT", staleLbl, "RIGHT", 18, 0)
    panel.bulkPromote, panel.bulkDecline, panel.bulkNudge, panel.undoBtn = bulkPromote, bulkDecline, bulkNudge, undoBtn

    local function selectedKeys()
        local keys = {}
        for key in pairs(panel.selected) do
            if TT():IsTrial(key) then keys[#keys + 1] = key end
        end
        table.sort(keys)
        return keys
    end
    local function clearSel() panel.selected = {}; GuildOS:RefreshTrialsPanel(panel) end

    selReady:SetScript("OnClick", function()
        for _, e in ipairs(panel.visible or {}) do
            if e.ready and (e.state == "trial" or e.state == "review") then panel.selected[e.key] = true end
        end
        GuildOS:RefreshTrialsPanel(panel)
    end)
    tip(selReady, function(_, g) g:SetText("Select everyone shown who meets the checklist") end)
    selClear:SetScript("OnClick", clearSel)
    bulkPromote:SetScript("OnClick", function()
        local keys = selectedKeys()
        if #keys == 0 then GuildOS:Print("Nothing selected.") return end
        GuildOS:ShowDialog("OUTLAWOS_TRIAL_PROMOTE_MANY", #keys .. " trial(s)", nil, { keys = keys, clear = function() panel.selected = {} end })
    end)
    bulkDecline:SetScript("OnClick", function()
        local keys = selectedKeys()
        if #keys == 0 then GuildOS:Print("Nothing selected.") return end
        GuildOS:ShowDialog("OUTLAWOS_TRIAL_DECLINE", #keys .. " trial(s)", nil, { keys = keys, clear = function() panel.selected = {} end })
    end)
    bulkNudge:SetScript("OnClick", function()
        local sent = 0
        local byKey = {}
        for _, e in ipairs(panel.all or {}) do byKey[e.key] = e end
        for _, key in ipairs(selectedKeys()) do
            local e = byKey[key]
            local to, msg = e and whisperTarget(e), e and nudgeText(e)
            if to and msg then SendChatMessage(msg, "WHISPER", nil, to); sent = sent + 1 end
        end
        GuildOS:Print(string.format("Nudged %d member(s). Offline ones and ones with nothing missing are skipped.", sent))
    end)
    staleBtn:SetScript("OnClick", function()
        local days = tonumber(staleBox:GetText()) or 7
        local n = #TT():StaleList(days)
        if n == 0 then GuildOS:Print(string.format("No trial has been waiting %d or more days past its end.", days)) return end
        GuildOS:ShowDialog("OUTLAWOS_TRIAL_CLOSE_STALE",
            string.format("%d trial(s) that have waited %d+ days past their end", n, days), nil, { days = days })
    end)
    tip(staleBtn, function(_, g)
        g:SetText("Close every trial that has waited this many days past its end")
        g:AddLine("You see the count first, and Undo last brings them back.", 0.8, 0.8, 0.8, true)
    end)
    undoBtn:SetScript("OnClick", function()
        local act = TT():Undo()
        if act then GuildOS:Print(string.format("Undid %s (%d trial(s)).", tostring(act.kind), #(act.items or {}))) end
        GuildOS:RefreshTrialsPanel(panel)
    end)
    tip(undoBtn, function(_, g)
        local act = TT():LastAction()
        if not act then g:SetText("Nothing to undo") return end
        g:SetText("Undo last action")
        g:AddLine(string.format("%s, %d trial(s), by %s%s", tostring(act.kind), #(act.items or {}), act.by or "?",
            act.reason and (" (" .. act.reason .. ")") or ""), 0.8, 0.8, 0.8, true)
    end)

    -- Column headers, always on screen: only the list scrolls.
    local HEADER_Y = R3 - FIELD_H - 8
    local colHeader = UI:CreateTableHeader(scrollParent)
    colHeader:SetPoint("TOPLEFT", 0, HEADER_Y)
    colHeader:SetPoint("TOPRIGHT", 0, HEADER_Y)
    local function head(text, x)
        local h = UI:CreateHeaderText(colHeader, text, 10)
        h:SetPoint("LEFT", x, 0)
        return h
    end
    head("MEMBER", X.name + 8); head("LEVEL", X.level); head("LAST ON", X.last); head("JOINED", X.joined)
    head("SPONSOR", X.sponsor); head("DUE", X.due); head("CHECK", X.marks); head("ACT", X.act); head("STATUS", X.status)

    local scroll = CreateFrame("ScrollFrame", "OutlawOSTrialScroll", scrollParent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    UI:SkinScrollBar(scroll, "OutlawOSTrialScroll")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    UI:BindScrollChildWidth(scroll, content)
    panel.trialContent = content

    panel.empty = UI:CreateText(content, L["No trial members tracked."], 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    panel.empty:SetPoint("TOPLEFT", 6, -6)

    parent:SetScript("OnShow", function() GuildOS:RefreshTrialsPanel(panel) end)
    if TT() then
        TT().uiRefresh = function()
            if parent:IsVisible() then GuildOS:RefreshTrialsPanel(panel) end
        end
    end
end

local SECTIONS = {
    { "review", "READY TO REVIEW" }, { "trial", "IN PROGRESS" }, { "done", "DECIDED, CLOSED AND LEFT" },
}

local function sectionOf(e)
    if e.state == "review" then return "review" end
    if e.state == "trial" then return "trial" end
    return "done"
end

local function newHeader(panel, content, id)
    local h = CreateFrame("Button", nil, content, "BackdropTemplate")
    h:SetHeight(22)
    h:SetBackdrop({ bgFile = WHITE8 })
    h:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.9)
    h.text = UI:CreateText(h, "", 11, C.label.r, C.label.g, C.label.b)
    h.text:SetPoint("LEFT", 6, 0)
    h:SetScript("OnClick", function()
        panel.collapsed[id] = (not panel.collapsed[id]) or nil
        GuildOS:RefreshTrialsPanel(panel)
    end)
    return h
end

function GuildOS:RefreshTrialsPanel(panel)
    local content = panel.trialContent
    if not content or not TT() then return end
    local tt = TT()

    if panel.trialDaysBox and not panel.trialDaysBox:HasFocus() then
        panel.trialDaysBox:SetText(tostring(tt:GetDays()))
    end
    if panel.trialAutoCb then panel.trialAutoCb:SetChecked(tt:IsAutoOn()) end
    if tt.ResolveSponsors then tt:ResolveSponsors() end

    local all = gather(tt:GetAllTrials())
    panel.all = all

    -- Class choices come from who is on the list.
    local seen, classes = {}, { "any" }
    for _, e in ipairs(all) do
        if e.class and not seen[e.class] then seen[e.class] = true; classes[#classes + 1] = e.class end
    end
    table.sort(classes, function(a, b) if a == "any" then return b ~= "any" end if b == "any" then return false end return a < b end)
    panel.classList = classes

    local st = panel.st
    local groups = { review = {}, trial = {}, done = {} }
    local shown, open = 0, 0
    for _, e in ipairs(all) do
        if e.state == "review" or e.state == "trial" then open = open + 1 end
        if passes(e, st) then
            local g = groups[sectionOf(e)]
            g[#g + 1] = e
            shown = shown + 1
        end
    end
    local cmp = sorter(SORTS[st.sort][1])
    for _, g in pairs(groups) do table.sort(g, cmp) end

    panel.statusText:SetText(string.format("Showing %d of %d trials  |  %d active", shown, #all, open))
    local picked = 0
    for key in pairs(panel.selected) do
        if tt:IsTrial(key) then picked = picked + 1 else panel.selected[key] = nil end
    end
    panel.bulkPromote.label:SetText(picked > 0 and string.format("Promote selected (%d)", picked) or "Promote selected")
    panel.bulkDecline.label:SetText(picked > 0 and string.format("Decline selected (%d)", picked) or "Decline selected")
    panel.undoBtn:SetAlpha(tt:LastAction() and 1 or 0.45)

    -- Hide everything pooled, then lay out what shows.
    for _, r in ipairs(panel.rows) do r:Hide() end
    for _, h in ipairs(panel.headers) do h:Hide() end
    for _, d in ipairs(panel.details) do d:Hide() end
    for _, m in ipairs(panel.more) do m:Hide() end

    local y, rowN, hdrN, detN, moreN = 0, 0, 0, 0, 0
    panel.visible = {}
    for _, sec in ipairs(SECTIONS) do
        local id, label = sec[1], sec[2]
        local list = groups[id]
        if #list > 0 then
            hdrN = hdrN + 1
            local h = panel.headers[hdrN]
            if not h then h = newHeader(panel, content, id); panel.headers[hdrN] = h end
            h.sectionId = id
            h:SetScript("OnClick", function()
                panel.collapsed[id] = (not panel.collapsed[id]) or nil
                GuildOS:RefreshTrialsPanel(panel)
            end)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("TOPRIGHT", 0, -y)
            h.text:SetText(string.format("%s %s (%d)", panel.collapsed[id] and "+" or "-", label, #list))
            h:Show()
            y = y + 24
            if not panel.collapsed[id] then
                local limit = panel.limits[id] or PAGE
                for i, e in ipairs(list) do
                    if i > limit then break end
                    rowN = rowN + 1
                    local row = panel.rows[rowN]
                    if not row then row = newRow(panel, content); panel.rows[rowN] = row end
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", 0, -y); row:SetPoint("TOPRIGHT", 0, -y)
                    fillRow(panel, row, e, rowN % 2 == 0)
                    row:Show()
                    panel.visible[#panel.visible + 1] = e
                    y = y + STEP
                    if panel.expanded[e.key] then
                        detN = detN + 1
                        local d = panel.details[detN]
                        if not d then d = newDetail(panel, content); panel.details[detN] = d end
                        d:ClearAllPoints()
                        d:SetPoint("TOPLEFT", 10, -y); d:SetPoint("TOPRIGHT", -10, -y)
                        local hgt = fillDetail(panel, d, e, content)
                        d:Show()
                        y = y + hgt + 4
                    end
                end
                if #list > limit then
                    moreN = moreN + 1
                    local b = panel.more[moreN]
                    if not b then b = UI:CreateButton(content, "", 200, 22); panel.more[moreN] = b end
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 6, -y)
                    b.label:SetText(string.format("Show %d more (%d left)", math.min(PAGE, #list - limit), #list - limit))
                    b:SetScript("OnClick", function()
                        panel.limits[id] = limit + PAGE
                        GuildOS:RefreshTrialsPanel(panel)
                    end)
                    b:Show()
                    y = y + 28
                end
            end
            y = y + 4
        end
    end

    panel.empty:SetShown(shown == 0)
    if shown == 0 then y = 30 end
    content:SetHeight(math.max(1, y))
end

-- EKO: the People dashboard (UI/RosterFrame.lua) lists trials from the same facts as this panel.
GuildOS.TrialsView = {
    gather = gather, lastOnlineText = lastOnlineText, dueText = dueText, STATE_LABEL = STATE_LABEL,
}
