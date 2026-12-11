----------------------------------------------------------------------
-- OutlawOS - Web tab extras
--
-- A second column on the Web tab (under the first on a narrow window):
--   PUBLISH TOOLS   what the site has against what the game has, a preview of what the next
--                   publish changes, the companion's status and a stale warning, a schedule,
--                   a history of publishes, what goes on the site, and names kept off it.
--   RAID TOOLS      load a raid from the guild calendar, who is online and in the group,
--                   what the raid lacks (roles, buffs), invite in two waves, post the roster
--                   to guild chat, saved plans and a raid-day checklist.
--
-- It wraps GuildOS:CreateWebPanel, so UI/WebPanel.lua keeps its own layout. Everything it
-- keeps lives in GuildOS.db.web.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local WE = {}
GuildOS.WebExtras = WE

local SITE_URL   = "https://guildos.me"
local SECTION    = 18
local TITLE_H    = 24
local BTN_H      = 22
local ROW_H      = 16
local LEFT_W     = 520      -- the first column's width when the window is wide enough for two
local TWO_COL_AT = 1060     -- the window width that gets two columns
local PREVIEW_ROWS = 14
local HISTORY_ROWS = 6
local HIDDEN_ROWS  = 8
local CAL_ROWS     = 5
local PLAN_ROWS    = 5
local MAX_PLANS    = 5

local function setOn(btn, on)
    if on then btn:Enable() else btn:Disable() end
end

local function now() return (GetServerTime and GetServerTime()) or time() end

----------------------------------------------------------------------
-- What is kept (GuildOS.db.web)
----------------------------------------------------------------------
local function W()
    local db = GuildOS.db
    if not db then return nil end
    db.web = db.web or {}
    local w = db.web
    w.share   = w.share   or {}
    w.hidden  = w.hidden  or {}
    w.history = w.history or {}
    w.sched   = w.sched   or { hours = 0, mode = "ask" }
    w.plans   = w.plans   or {}
    w.checks  = w.checks  or {}
    if w.staleHours == nil then w.staleHours = 12 end
    return w
end
WE.Data = W

----------------------------------------------------------------------
-- What goes on the site, shared among officers (domain "webcfg"): the share switches and the hidden names
-- are the guild's, so whichever officer publishes sends the same roster. The newest change wins.
----------------------------------------------------------------------
function WE.PublishCfg()
    local w = W()
    if not w or not GuildOS.SyncService or not GuildOS:IsOfficer() then return end
    local hidden = {}
    for n in pairs(w.hidden) do hidden[#hidden + 1] = n end
    table.sort(hidden)
    local share = {}
    for k, v in pairs(w.share) do if v == false then share[#share + 1] = k end end   -- the ones left out
    table.sort(share)
    GuildOS.SyncService:Publish("webcfg", "set", { rev = w.cfgRev or 0, hidden = hidden, off = share }, { priority = "BULK" })
end

-- A change made here: stamp it and send it.
local function cfgChanged()
    local w = W()
    if not w then return end
    w.cfgRev = math.max(now(), (w.cfgRev or 0) + 1)
    WE.PublishCfg()
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.webcfg = true
    GuildOS.SyncService:On("webcfg", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.rev) ~= "number" or type(d.hidden) ~= "table" or type(d.off) ~= "table" then return end
        if not GuildOS:IsOfficerByName(sender) then return end
        local w = W()
        if not w or d.rev <= (w.cfgRev or 0) then return end
        w.cfgRev = d.rev
        w.hidden = {}
        for _, n in ipairs(d.hidden) do if type(n) == "string" and #n < 40 then w.hidden[n] = true end end
        for k in pairs(w.share) do w.share[k] = nil end
        for _, k in ipairs(d.off) do if type(k) == "string" and #k < 40 then w.share[k] = false end end
        if GuildOS.WebPanelRefresh then GuildOS:SafeCall(GuildOS.WebPanelRefresh) end
    end)
end

local function companionOn()
    local co = GuildOS.Companion
    return (co and co:IsEnabled()) and true or false
end

local function ago(t)
    if not t or t <= 0 then return L["never"] end
    local dt = now() - t
    if dt < 120 then return L["just now"] end
    if dt < 3600 then return string.format(L["%d min ago"], math.floor(dt / 60)) end
    if dt < 86400 then return string.format(L["%d h ago"], math.floor(dt / 3600)) end
    return string.format(L["%d d ago"], math.floor(dt / 86400))
end

local function clock(t)
    if not t or t <= 0 then return "-" end
    return GuildOS:LocalDate("%a %H:%M", t)
end

local function shortName(full)
    return (full and (full:match("^([^-]+)") or full)) or ""
end

----------------------------------------------------------------------
-- The guild as the game has it
----------------------------------------------------------------------
local function liveRoster()
    local t, n = {}, GetNumGuildMembers() or 0
    for i = 1, n do
        local full, rank, _, level, _, _, _, _, online = GetGuildRosterInfo(i)
        if full then
            t[shortName(full)] = { rank = rank or "", level = tonumber(level) or 0, online = online and true or false }
        end
    end
    return t, n
end

--- The roster the way the last publish saw it, so the next one can be compared with it.
function WE.Snapshot()
    local w = W()
    if not w then return end
    local live, n = liveRoster()
    if n == 0 then return end
    local members, count = {}, 0
    for name, v in pairs(live) do
        if not w.hidden[name] then
            members[name] = v.level .. "|" .. v.rank
            count = count + 1
        end
    end
    w.snap = { at = now(), count = count, members = members }
    w.lastPublishAt = now()
    table.insert(w.history, 1, { at = now(), count = count })
    while #w.history > 10 do table.remove(w.history) end
end

--- What would change if the roster were written now. Nil when there is nothing to compare with.
function WE.Diff()
    local w = W()
    local snap = w and w.snap
    if not snap or not snap.members then return nil end
    local live, n = liveRoster()
    if n == 0 then return nil end
    local d = { joined = {}, left = {}, ranks = {}, levelUps = 0, now = 0 }
    for name, v in pairs(live) do
        if not w.hidden[name] then
            d.now = d.now + 1
            local old = snap.members[name]
            if not old then
                d.joined[#d.joined + 1] = name
            else
                local lv, rk = old:match("^(%d+)|(.*)$")
                if rk and rk ~= v.rank then d.ranks[#d.ranks + 1] = { name, rk, v.rank } end
                if lv and (tonumber(lv) or 0) < v.level then d.levelUps = d.levelUps + 1 end
            end
        end
    end
    for name in pairs(snap.members) do
        if not live[name] or w.hidden[name] then d.left[#d.left + 1] = name end
    end
    table.sort(d.joined); table.sort(d.left)
    table.sort(d.ranks, function(a, b) return a[1] < b[1] end)
    return d
end

----------------------------------------------------------------------
-- Publishing: the click, the schedule, the confirmation after the reload
----------------------------------------------------------------------
function WE.MarkPublishing()
    local w = W()
    if not w then return end
    WE.Snapshot()
    w.pending = now()
end

-- The reload's other side: say that it worked.
local function confirmPublish()
    local w = W()
    if not w or not w.pending then return end
    local at, snap = w.pending, w.snap
    w.pending = nil
    if now() - at > 600 then return end
    GuildOS:Print(string.format(L["Published: %d members written at %s. The companion sends it on from your PC."],
        (snap and snap.count) or 0, clock(at)))
end

local function quietEnough()
    if InCombatLockdown and InCombatLockdown() then return false end
    if (GetNumGroupMembers() or 0) > 0 then return false end
    if IsInInstance and select(1, IsInInstance()) then return false end
    return true
end

StaticPopupDialogs["OUTLAWOS_WEB_PUBLISH"] = {
    text = "OutlawOS: it has been a while since the guild's data was written for the site. Publish now? This reloads the interface.",
    button1 = "Publish now",
    button2 = "Later",
    OnAccept = function()
        if InCombatLockdown and InCombatLockdown() then return end
        WE.MarkPublishing()
        ReloadUI()
    end,
    OnCancel = function()
        local w = W()
        if w then w.snoozeUntil = now() + 1800 end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function scheduleTick()
    local w = W()
    if not w or not companionOn() then return end
    local hours = tonumber(w.sched.hours) or 0
    if hours <= 0 then return end
    local last = w.lastPublishAt or (w.snap and w.snap.at) or 0
    if now() - last < hours * 3600 then return end
    if (w.snoozeUntil or 0) > now() then return end
    if not quietEnough() then return end
    if w.sched.mode == "auto" then
        WE.MarkPublishing()
        ReloadUI()
    else
        if not StaticPopup_Visible("OUTLAWOS_WEB_PUBLISH") then
            StaticPopup_Show("OUTLAWOS_WEB_PUBLISH")
        end
        w.snoozeUntil = now() + 1800
    end
end

local function staleCheck()
    local w = W()
    if not w or not companionOn() or (w.staleHours or 0) <= 0 then return end
    if not (GuildOS.IsOfficer and GuildOS:IsOfficer()) then return end
    local I = GuildOS.CompanionImport
    local at = I and I:Ack()
    if at and now() - at <= w.staleHours * 3600 then return end
    GuildOS:Print(at
        and string.format(L["The site was last updated %s. Open the Web tab and publish."], ago(at))
        or L["The site has not confirmed an update yet. Open the Web tab to check the companion."])
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        if companionOn() then WE.Snapshot() end
    else
        C_Timer.After(12, confirmPublish)
        C_Timer.After(30, staleCheck)
        if not WE.ticker then WE.ticker = C_Timer.NewTicker(60, scheduleTick) end
    end
end)

----------------------------------------------------------------------
-- A raid from the guild calendar
----------------------------------------------------------------------
local ROLE_SLOT = { TANK = "TANK", HEALER = "HEALER" }

local function rosterFromEvent(e)
    local Cal = GuildOS.Calendar
    local I = GuildOS.CompanionImport
    if not (Cal and I and e) then return nil end
    local answers = {}
    if Cal:IsWebEvent(e) then
        for _, s in ipairs(Cal:WebSignups(e)) do answers[#answers + 1] = s end
        for k, r in pairs(e.rsvps or {}) do
            if r.ally then answers[#answers + 1] = { name = r.name or k, class = r.class, role = r.role, status = r.status } end
        end
    else
        for k, r in pairs(e.rsvps or {}) do
            answers[#answers + 1] = { name = r.name or k, class = r.class, role = r.role, status = r.status }
        end
    end
    table.sort(answers, function(a, b) return tostring(a.name) < tostring(b.name) end)

    local members, signups, wait = {}, {}, 0
    for _, a in ipairs(answers) do
        local name = I.PlainName(tostring(a.name))
        local slot = ROLE_SLOT[a.role] or "RANGED"
        local why
        if a.status == "tentative" then why = "tentative"
        elseif a.status == "wait" then why = "wait"
        elseif a.status == "pending" then why = "pending"
        elseif a.status == "no" then why = "no" end
        local entry = {
            key = name, name = name, class = a.class or "", spec = "", slot = slot,
            status = a.status or "yes", group = 0, invite = (a.status == "yes"), why = why,
        }
        if a.status == "wait" then wait = wait + 1; entry.wait = wait end
        signups[#signups + 1] = entry
        if a.status == "yes" then
            members[#members + 1] = { key = name, name = name, class = a.class or "", spec = "", slot = slot, group = 0 }
        end
    end
    return {
        title = e.title or "", instance = e.title or "", size = (tonumber(e.size) or 0) > 0 and tonumber(e.size) or #members,
        startsAt = tonumber(e.when) or 0, members = members, signups = signups, fromCalendar = e.id,
    }
end

WE.RosterFromEvent = rosterFromEvent

local function upcomingRaids()
    local Cal = GuildOS.Calendar
    local out = {}
    if not Cal then return out end
    for _, e in ipairs(Cal:GetUpcoming(false)) do
        if tostring(e.kind or ""):upper() == "RAID" then
            out[#out + 1] = e
            if #out >= CAL_ROWS then break end
        end
    end
    return out
end

----------------------------------------------------------------------
-- What the loaded roster says about the raid
----------------------------------------------------------------------
local function currentRoster()
    local I = GuildOS.CompanionImport
    return I and I:Current() or nil
end

local function groupNames()
    local set = {}
    set[shortName(UnitName("player") or "")] = true
    local n = GetNumGroupMembers() or 0
    for i = 1, n do
        local u = (IsInRaid and IsInRaid()) and ("raid" .. i) or ("party" .. i)
        local name = UnitName(u)
        if name then set[shortName(name)] = true end
    end
    return set
end

-- Classes the raid wants somebody of, by the buff or job they bring. Only classes an Alliance
-- guild can have in WoW: Forever are listed; it is a nudge, not a rule.
local BUFF_CLASSES = {
    { "PALADIN", "Paladin (blessings)" },
    { "PRIEST",  "Priest (Fortitude)" },
    { "MAGE",    "Mage (Intellect)" },
    { "DRUID",   "Druid (Mark of the Wild)" },
    { "WARLOCK", "Warlock (summons, healthstones)" },
}

local function rosterFacts(roster)
    local f = { coming = {}, tentative = {}, standby = {}, classes = {}, tanks = 0, healers = 0, dps = 0 }
    if not roster then return f end
    local signups = roster.signups
    if type(signups) == "table" then
        for _, p in ipairs(signups) do
            if p.invite then
                f.coming[#f.coming + 1] = p
            elseif p.why == "tentative" then
                f.tentative[#f.tentative + 1] = p
            elseif p.why == "wait" then
                f.standby[#f.standby + 1] = p
            end
        end
    else
        for _, p in ipairs(roster.members or {}) do f.coming[#f.coming + 1] = p end
    end
    for _, p in ipairs(f.coming) do
        if p.slot == "TANK" then f.tanks = f.tanks + 1
        elseif p.slot == "HEALER" then f.healers = f.healers + 1
        else f.dps = f.dps + 1 end
        if p.class and p.class ~= "" then f.classes[p.class] = (f.classes[p.class] or 0) + 1 end
    end
    return f
end

local function className(token)
    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    return (names and names[token]) or token
end

-- A message the game will take: at most 250 characters, cut between names.
local function chunkLines(prefix, names)
    local out, cur = {}, prefix
    for i, n in ipairs(names) do
        local piece = (i == 1 and "" or ", ") .. n
        if #cur + #piece > 245 then
            out[#out + 1] = cur
            cur = "  " .. n
        else
            cur = cur .. piece
        end
    end
    if cur ~= "" then out[#out + 1] = cur end
    return out
end

local function rosterMessages(roster)
    local f = rosterFacts(roster)
    local title = (roster.title and roster.title ~= "") and roster.title or (roster.instance or "Raid")
    local when = (tonumber(roster.startsAt) or 0) > 0 and (" " .. clock(roster.startsAt)) or ""
    local by = { TANK = {}, HEALER = {}, DPS = {} }
    for _, p in ipairs(f.coming) do
        local key = (p.slot == "TANK" and "TANK") or (p.slot == "HEALER" and "HEALER") or "DPS"
        by[key][#by[key] + 1] = p.name
    end
    local msgs = { string.format("%s%s: %d coming (%d tanks, %d healers, %d dps)",
        title, when, #f.coming, f.tanks, f.healers, f.dps) }
    for _, key in ipairs({ "TANK", "HEALER", "DPS" }) do
        if #by[key] > 0 then
            table.sort(by[key])
            local label = (key == "TANK" and "Tanks: ") or (key == "HEALER" and "Healers: ") or "DPS: "
            for _, line in ipairs(chunkLines(label, by[key])) do msgs[#msgs + 1] = line end
        end
    end
    return msgs
end

WE.RosterMessages = rosterMessages
WE.RosterFacts = rosterFacts

----------------------------------------------------------------------
-- Build: the second column
----------------------------------------------------------------------
local CHECKLIST = {
    { "invites",  "Roster loaded and invites sent" },
    { "assist",   "Raid assistants set" },
    { "loot",     "Loot method and loot system set" },
    { "voice",    "Discord voice open" },
    { "ready",    "Ready check done" },
    { "consumes", "Consumables and repairs reminder posted" },
}

local SCHED_STEPS = { 0, 1, 2, 4, 12, 24 }
local STALE_STEPS = { 6, 12, 24, 72, 0 }

local SHARE_ITEMS = {
    { "loot",         "Loot history" },
    { "sessions",     "Raid nights and attendance" },
    { "journal",      "Journal" },
    { "joinRequests", "Join requests" },
    { "lootBook",     "Points and loot lists" },
}

function WE.Build(panel, parent)
    local ex = CreateFrame("Frame", nil, panel)
    ex:SetSize(400, 10)

    local items = {}
    local function add(it) items[#items + 1] = it; return it end

    ----------------------------------------------------------------
    -- Element makers. Each item has put(x, y, w) -> the height it took.
    ----------------------------------------------------------------
    local function titleItem(text, first)
        local fs = UI:CreateSectionTitle(ex, text, first)
        if fs.rule then fs.rule:SetPoint("RIGHT", ex, "RIGHT", 0, 0) end
        return add({
            put = function(_, x, y, w)
                local gap = first and 0 or SECTION
                fs:ClearAllPoints()
                fs:SetPoint("TOPLEFT", ex, "TOPLEFT", x, -(y + gap))
                return gap + TITLE_H
            end,
        })
    end

    local function textItem(size, r, g, b)
        local fs = UI:CreateText(ex, "", size or 10, r or C.textDim.r, g or C.textDim.g, b or C.textDim.b)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        local it = { fs = fs }
        function it.put(_, x, y, w)
            local t = fs:GetText()
            if not t or t == "" then fs:Hide(); return 0 end
            fs:Show()
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", ex, "TOPLEFT", x, -y)
            fs:SetWidth(w)
            return math.max(ROW_H, math.ceil(fs:GetStringHeight() or 0) + 2)
        end
        return add(it), fs
    end

    local function buttonRow(buttons)
        local it = { buttons = buttons }
        function it.put(_, x, y, w)
            local cx, cy, rows = 0, 0, 1
            for _, b in ipairs(buttons) do
                if b:IsShown() then
                    local bw = b:GetWidth()
                    if cx > 0 and cx + bw > w then cx = 0; cy = cy + BTN_H + 4; rows = rows + 1 end
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", ex, "TOPLEFT", x + cx, -(y + cy))
                    cx = cx + bw + 6
                end
            end
            return rows * (BTN_H + 4)
        end
        return add(it)
    end

    local function hint(btn, text)
        btn.hintText = text
        btn:HookScript("OnEnter", function(self)
            if not self.hintText or self.hintText == "" then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:ClearLines(); GameTooltip:AddLine(self.hintText, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    local function mkButton(text, width, tip, onClick)
        local b = UI:CreateButton(ex, text, width, BTN_H)
        if tip then hint(b, tip) end
        b:SetScript("OnClick", onClick)
        return b
    end

    -- A pool of rows: a text and up to two small buttons, shown up to `count`.
    local function poolItem(n, withButtons)
        local pool = { rows = {}, count = 0 }
        for i = 1, n do
            local fs = UI:CreateText(ex, "", 10, C.text.r, C.text.g, C.text.b)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            local row = { fs = fs }
            if withButtons then
                row.b1 = UI:CreateButton(ex, "", 60, 18)
                row.b2 = UI:CreateButton(ex, "", 24, 18)
                row.b1:Hide(); row.b2:Hide()
            end
            fs:Hide()
            pool.rows[i] = row
        end
        function pool.put(_, x, y, w)
            local used = 0
            for i, row in ipairs(pool.rows) do
                local on = i <= pool.count
                row.fs:SetShown(on)
                if row.b1 then row.b1:SetShown(on and row.b1.wanted ~= false) end
                if row.b2 then row.b2:SetShown(on and row.b2.wanted == true) end
                if on then
                    used = used + 1
                    local btnW = 0
                    if row.b2 and row.b2:IsShown() then
                        row.b2:ClearAllPoints()
                        row.b2:SetPoint("TOPRIGHT", ex, "TOPLEFT", x + w, -(y + (used - 1) * 20))
                        btnW = btnW + row.b2:GetWidth() + 4
                    end
                    if row.b1 and row.b1:IsShown() then
                        row.b1:ClearAllPoints()
                        row.b1:SetPoint("TOPRIGHT", ex, "TOPLEFT", x + w - btnW, -(y + (used - 1) * 20))
                        btnW = btnW + row.b1:GetWidth() + 4
                    end
                    row.fs:ClearAllPoints()
                    row.fs:SetPoint("TOPLEFT", ex, "TOPLEFT", x, -(y + (used - 1) * 20 + 3))
                    row.fs:SetWidth(math.max(60, w - btnW - 4))
                end
            end
            return used * 20
        end
        return add(pool), pool
    end

    ----------------------------------------------------------------
    -- PUBLISH TOOLS
    ----------------------------------------------------------------
    titleItem(L["PUBLISH TOOLS"], true)

    local _, syncFs = textItem(10, C.textDim.r, C.textDim.g, C.textDim.b)
    local _, diffFs = textItem(10, C.textDim.r, C.textDim.g, C.textDim.b)

    local previewBtn, siteBtn, staleBtn
    local previewOpen = false
    previewBtn = mkButton(L["Preview changes"], 130,
        L["Lists who joined, left or changed rank since the roster was last written."],
        function() previewOpen = not previewOpen; panel:Refresh() end)
    siteBtn = mkButton(L["Copy site link"], 120, L["Shows the website's address, ready to copy."],
        function() WE.showLink = not WE.showLink; panel:Refresh() end)
    staleBtn = mkButton("", 170, L["How long the site can go without an update before OutlawOS warns an officer."],
        function()
            local w = W(); if not w then return end
            local at = 1
            for i, v in ipairs(STALE_STEPS) do if v == w.staleHours then at = i end end
            w.staleHours = STALE_STEPS[(at % #STALE_STEPS) + 1]
            panel:Refresh()
        end)
    buttonRow({ previewBtn, siteBtn, staleBtn })

    local linkBox = UI:CreateInput(ex, 260, 20)
    linkBox:SetText(SITE_URL)
    linkBox:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    linkBox:HookScript("OnTextChanged", function(s)
        if s:GetText() ~= SITE_URL then s:SetText(SITE_URL); s:HighlightText() end
    end)
    linkBox:Hide()
    add({
        put = function(_, x, y, w)
            if not WE.showLink then linkBox:Hide(); return 0 end
            linkBox:Show()
            linkBox:ClearAllPoints()
            linkBox:SetPoint("TOPLEFT", ex, "TOPLEFT", x, -y)
            linkBox:SetWidth(math.min(w, 300))
            if not linkBox.__sel then linkBox.__sel = true; linkBox:HighlightText(); linkBox:SetFocus() end
            return 26
        end,
    })

    local _, previewPool = poolItem(PREVIEW_ROWS, false)

    -- Schedule
    titleItem(L["SCHEDULE"])
    local schedBtn, modeBtn
    schedBtn = mkButton("", 160, L["How often OutlawOS offers to write the data for the site."],
        function()
            local w = W(); if not w then return end
            local at = 1
            for i, v in ipairs(SCHED_STEPS) do if v == w.sched.hours then at = i end end
            w.sched.hours = SCHED_STEPS[(at % #SCHED_STEPS) + 1]
            panel:Refresh()
        end)
    modeBtn = mkButton("", 150, L["Ask: a prompt appears. Auto: it reloads by itself, only when you are solo and out of combat."],
        function()
            local w = W(); if not w then return end
            w.sched.mode = (w.sched.mode == "auto") and "ask" or "auto"
            panel:Refresh()
        end)
    buttonRow({ schedBtn, modeBtn })
    local _, schedFs = textItem(10)

    -- History
    titleItem(L["PUBLISH HISTORY"])
    local _, histPool = poolItem(HISTORY_ROWS, false)
    local _, histEmpty = textItem(10)

    -- What goes on the site
    titleItem(L["WHAT GOES ON THE SITE"])
    local shareBtns, shareToggles = {}, {}
    local rosterBtn = UI:CreateButton(ex, L["Roster: always"], 110, BTN_H)
    rosterBtn:Disable()
    shareBtns[#shareBtns + 1] = rosterBtn
    for _, spec in ipairs(SHARE_ITEMS) do
        local key, label = spec[1], spec[2]
        local b = mkButton("", 190, L["Click to include or leave out of what officers publish. The choice is shared between officers."], function()
            local w = W(); if not w then return end
            w.share[key] = (w.share[key] == false) and true or false
            cfgChanged()
            panel:Refresh()
        end)
        b.shareKey, b.shareLabel = key, label
        shareBtns[#shareBtns + 1] = b
        shareToggles[#shareToggles + 1] = b
    end
    buttonRow(shareBtns)

    -- Kept off the site
    titleItem(L["KEPT OFF THE SITE"])
    local hideBox = UI:CreateInput(ex, 160, 20)
    local hideBtn = mkButton(L["Hide name"], 90, L["Leaves this name out of the roster every officer publishes."], function()
        local w = W(); if not w then return end
        local name = strtrim(hideBox:GetText() or "")
        name = shortName(name)
        if name == "" then return end
        w.hidden[name] = true
        cfgChanged()
        hideBox:SetText("")
        panel:Refresh()
    end)
    add({
        put = function(_, x, y, w)
            hideBox:ClearAllPoints()
            hideBox:SetPoint("TOPLEFT", ex, "TOPLEFT", x, -y)
            hideBtn:ClearAllPoints()
            hideBtn:SetPoint("LEFT", hideBox, "RIGHT", 6, 0)
            return 26
        end,
    })
    local _, hiddenPool = poolItem(HIDDEN_ROWS, true)
    local _, hiddenNote = textItem(9)
    hiddenNote:SetText(L["Hides a name from the roster every officer sends. The list is shared between officers."])

    ----------------------------------------------------------------
    -- RAID TOOLS
    ----------------------------------------------------------------
    titleItem(L["UPCOMING RAIDS"])
    local _, calPool = poolItem(CAL_ROWS, true)
    local _, calEmpty = textItem(10)

    titleItem(L["THIS RAID"])
    local _, loadedFs = textItem(11, C.text.r, C.text.g, C.text.b)
    local _, mixFs    = textItem(10)
    local _, needFs   = textItem(10, C.warn.r, C.warn.g, C.warn.b)
    local _, hereFs   = textItem(10)
    local _, offFs    = textItem(10)

    local restBtn, postBtn, saveBtn
    restBtn = mkButton(L["Invite the rest"], 130,
        L["Invites the maybes and the standby list, after the confirmed raiders have been invited."],
        function()
            local I = GuildOS.CompanionImport
            local roster = currentRoster()
            if not (I and roster) then return end
            local ok, why = I:CanInvite()
            if not ok then GuildOS:Print(why or ""); return end
            local f = rosterFacts(roster)
            local here, n = groupNames(), 0
            for _, list in ipairs({ f.tentative, f.standby }) do
                for _, p in ipairs(list) do
                    if p.name and not here[shortName(p.name)] then
                        pcall(GuildOS.Compat.InviteUnit, p.name)
                        here[shortName(p.name)] = true
                        n = n + 1
                    end
                end
            end
            GuildOS:Print(string.format(L["Invited %d more."], n))
            panel:Refresh()
        end)
    postBtn = mkButton(L["Post roster to guild"], 160,
        L["Sends the raid's roles and names to guild chat."],
        function()
            local roster = currentRoster()
            if not roster then return end
            if not IsInGuild() then return end
            for _, line in ipairs(rosterMessages(roster)) do SendChatMessage(line, "GUILD") end
            GuildOS:Print(L["Roster posted to guild chat."])
        end)
    saveBtn = mkButton(L["Save as plan"], 110,
        L["Keeps this roster so it can be loaded again later."],
        function()
            local w, roster = W(), currentRoster()
            if not (w and roster) then return end
            local title = (roster.title and roster.title ~= "") and roster.title or (roster.instance or "Raid")
            local label = title .. " " .. GuildOS:LocalDate("%b %d", now())
            table.insert(w.plans, 1, { name = label, roster = GuildOS:DeepCopy(roster) })
            while #w.plans > MAX_PLANS do table.remove(w.plans) end
            GuildOS:Print(string.format(L["Saved plan: %s"], label))
            panel:Refresh()
        end)
    buttonRow({ restBtn, postBtn, saveBtn })

    titleItem(L["SAVED PLANS"])
    local _, planPool = poolItem(PLAN_ROWS, true)
    local _, planEmpty = textItem(10)

    titleItem(L["RAID-DAY CHECKLIST"])
    local checkBtns = {}
    for _, spec in ipairs(CHECKLIST) do
        local key, label = spec[1], spec[2]
        local b = mkButton("", 300, nil, function()
            local w = W(); if not w then return end
            w.checks[key] = not w.checks[key]
            panel:Refresh()
        end)
        b.checkKey, b.checkLabel = key, label
        checkBtns[#checkBtns + 1] = b
    end
    local resetBtn = mkButton(L["Reset checklist"], 130, L["Clears every tick, ready for the next raid."], function()
        local w = W(); if not w then return end
        wipe(w.checks)
        panel:Refresh()
    end)
    -- one per line: each is its own row
    for _, b in ipairs(checkBtns) do buttonRow({ b }) end
    buttonRow({ resetBtn })

    ----------------------------------------------------------------
    -- Fill from the current state
    ----------------------------------------------------------------
    local function tick(on) return on and "[x] " or "[  ] " end

    function ex:Update()
        local w = W()
        if not w then return end
        local I = GuildOS.CompanionImport
        local co = GuildOS.Companion
        local on = companionOn()

        -- Companion status and the counts that disagree
        local ackAt, ackCount
        if I then ackAt, ackCount = I:Ack() end
        local live, liveN = liveRoster()
        local d = WE.Diff()
        if on then
            if ackAt then
                local lateAfter = (w.staleHours or 0) > 0 and (now() - ackAt) > w.staleHours * 3600
                syncFs:SetText(string.format(L["Companion last sent %s (%s, %d members)."], clock(ackAt), ago(ackAt), ackCount or 0))
                if lateAfter then syncFs:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
                else syncFs:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b) end
            else
                syncFs:SetText(L["The companion has not confirmed an update yet."])
                syncFs:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
            end
        else
            syncFs:SetText(L["Publishing is off, so nothing is being sent to the site."])
            syncFs:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b)
        end

        if on and liveN > 0 then
            local line = string.format(L["In the game: %d members."], liveN)
            if ackAt then
                local gap = liveN - (ackCount or 0)
                if gap == 0 then
                    line = line .. " " .. L["The site has the same number."]
                else
                    line = line .. " " .. string.format(L["The site has %d, so it is %d %s."], ackCount or 0, math.abs(gap),
                        gap > 0 and L["behind"] or L["ahead"])
                end
            end
            if d then
                line = line .. " " .. string.format(L["Since the last write: %d joined, %d left, %d rank changes, %d level-ups."],
                    #d.joined, #d.left, #d.ranks, d.levelUps)
            end
            diffFs:SetText(line)
        else
            diffFs:SetText("")
        end

        staleBtn.label:SetText((w.staleHours or 0) > 0
            and string.format(L["Warn after: %dh"], w.staleHours) or L["Warn after: never"])
        siteBtn:SetShown(true)

        -- Preview
        previewBtn.label:SetText(previewOpen and L["Hide changes"] or L["Preview changes"])
        local lines = {}
        if previewOpen and d then
            for _, n in ipairs(d.joined) do lines[#lines + 1] = "|cff66dd66+|r " .. n .. " " .. L["joined"] end
            for _, n in ipairs(d.left)   do lines[#lines + 1] = "|cffdd6666-|r " .. n .. " " .. L["left"] end
            for _, r in ipairs(d.ranks)  do lines[#lines + 1] = "|cffddcc66*|r " .. r[1] .. ": " .. r[2] .. " > " .. r[3] end
            if #lines == 0 then lines[1] = L["Nothing has changed since the last write."] end
        elseif previewOpen then
            lines[1] = L["No earlier write to compare with yet. One is kept each time the data is written."]
        end
        local shown = math.min(#lines, PREVIEW_ROWS)
        for i = 1, PREVIEW_ROWS do previewPool.rows[i].fs:SetText(lines[i] or "") end
        if #lines > PREVIEW_ROWS then
            previewPool.rows[PREVIEW_ROWS].fs:SetText(string.format(L["+%d more"], #lines - PREVIEW_ROWS + 1))
        end
        previewPool.count = shown

        -- Schedule
        schedBtn.label:SetText((w.sched.hours or 0) > 0
            and string.format(L["Publish every: %dh"], w.sched.hours) or L["Publish every: off"])
        modeBtn.label:SetText(w.sched.mode == "auto" and L["Mode: auto"] or L["Mode: ask"])
        local nextAt = (w.sched.hours or 0) > 0 and ((w.lastPublishAt or 0) + w.sched.hours * 3600) or nil
        schedFs:SetText(nextAt and (string.format(L["Next one is due %s."], nextAt <= now() and L["now"] or clock(nextAt))
            .. " " .. L["It waits until you are solo, out of combat and not in an instance."]) or "")

        -- History
        local hist = w.history
        for i = 1, HISTORY_ROWS do
            local h = hist[i]
            local row = histPool.rows[i]
            if h then
                local confirmed = ackAt and ackAt >= h.at
                row.fs:SetText(string.format("%s  ·  %d  ·  %s", clock(h.at), h.count or 0,
                    confirmed and L["site has it"] or L["waiting for the companion"]))
            else
                row.fs:SetText("")
            end
        end
        histPool.count = math.min(#hist, HISTORY_ROWS)
        histEmpty:SetText(#hist == 0 and L["Nothing written yet. One entry is added each time the data is written."] or "")

        -- Sharing toggles
        for _, b in ipairs(shareToggles) do
            b.label:SetText(tick(w.share[b.shareKey] ~= false) .. b.shareLabel)
        end

        -- Hidden names
        local names = {}
        for n in pairs(w.hidden) do names[#names + 1] = n end
        table.sort(names)
        for i = 1, HIDDEN_ROWS do
            local row, n = hiddenPool.rows[i], names[i]
            if n then
                row.fs:SetText(n)
                row.b1.wanted = false
                row.b2.wanted = true
                row.b2.label:SetText("x")
                row.b2:SetScript("OnClick", function() w.hidden[n] = nil; cfgChanged(); panel:Refresh() end)
            else
                row.fs:SetText("")
            end
        end
        hiddenPool.count = math.min(#names, HIDDEN_ROWS)
        hiddenNote:SetShown(true)

        -- Calendar raids
        local raids = upcomingRaids()
        local Cal = GuildOS.Calendar
        for i = 1, CAL_ROWS do
            local row, e = calPool.rows[i], raids[i]
            if e then
                local comp = Cal:GetComposition(e)
                row.fs:SetText(string.format("%s  %s  (%d yes, %d maybe)", clock(e.when), e.title or "?", comp.yes or 0, comp.tentative or 0))
                row.b1.wanted = true
                row.b1.label:SetText(L["Load"])
                row.b2.wanted = false
                row.b1:SetScript("OnClick", function()
                    local roster = rosterFromEvent(e)
                    if not roster then return end
                    GuildOS.db.companionRoster = roster
                    GuildOS:Print(string.format(L["Loaded %s from the calendar: %d coming."], roster.title, #roster.members))
                    panel:Refresh()
                end)
            else
                row.fs:SetText("")
            end
        end
        calPool.count = math.min(#raids, CAL_ROWS)
        calEmpty:SetText(#raids == 0 and L["No raids on the guild calendar."] or "")

        -- The loaded raid
        local roster = currentRoster()
        local f = rosterFacts(roster)
        if roster then
            local title = (roster.title and roster.title ~= "") and roster.title or (roster.instance or "?")
            loadedFs:SetText(string.format("%s%s  -  %d %s", title,
                (tonumber(roster.startsAt) or 0) > 0 and ("  " .. clock(roster.startsAt)) or "", #f.coming,
                roster.fromCalendar and L["coming (from the calendar)"] or L["coming"]))

            local mix = {}
            for token, n in pairs(f.classes) do mix[#mix + 1] = { className(token), n } end
            table.sort(mix, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
            local parts = {}
            for _, m in ipairs(mix) do parts[#parts + 1] = m[2] .. " " .. m[1] end
            mixFs:SetText(#parts > 0 and (L["Classes: "] .. table.concat(parts, ", ")) or "")

            -- What the raid lacks: roles, and a class for each buff or job worth having.
            local lacks = {}
            if f.tanks == 0 then lacks[#lacks + 1] = L["no tank"] end
            if f.healers == 0 then lacks[#lacks + 1] = L["no healer"] end
            if next(f.classes) then
                for _, bc in ipairs(BUFF_CLASSES) do
                    if not f.classes[bc[1]] then lacks[#lacks + 1] = L["no "] .. bc[2] end
                end
            end
            needFs:SetText(#lacks > 0 and (L["Missing: "] .. table.concat(lacks, "; ")) or "")

            -- Who is online and in the group
            local here = groupNames()
            local online, offline, inGroup, offNames = 0, 0, 0, {}
            for _, p in ipairs(f.coming) do
                local n = shortName(p.name)
                if here[n] then inGroup = inGroup + 1 end
                local g = live[n]
                if g then
                    if g.online then online = online + 1 else offline = offline + 1; offNames[#offNames + 1] = n end
                end
            end
            hereFs:SetText(string.format(L["%d online · %d offline · %d already in your group"], online, offline, inGroup))
            table.sort(offNames)
            offFs:SetText(#offNames > 0 and (L["Offline: "] .. table.concat(offNames, ", ")) or "")
        else
            loadedFs:SetText(L["Nothing loaded. Load a raid above, or bring a roster from the website."])
            mixFs:SetText(""); needFs:SetText(""); hereFs:SetText(""); offFs:SetText("")
        end

        local ok = (roster ~= nil)
        setOn(postBtn, ok and IsInGuild())
        setOn(saveBtn, ok)
        local canInv = I and I:CanInvite()
        setOn(restBtn, ok and canInv and (#f.tentative + #f.standby) > 0)
        if not ok then
            restBtn.hintText = L["Load a raid first."]
            postBtn.hintText = L["Load a raid first."]
            saveBtn.hintText = L["Load a raid first."]
        elseif not canInv then
            restBtn.hintText = select(2, I:CanInvite()) or ""
        elseif (#f.tentative + #f.standby) == 0 then
            restBtn.hintText = L["Nobody is waiting on maybe or standby."]
        else
            restBtn.hintText = L["Invites the maybes and the standby list, after the confirmed raiders have been invited."]
            postBtn.hintText = L["Sends the raid's roles and names to guild chat."]
            saveBtn.hintText = L["Keeps this roster so it can be loaded again later."]
        end

        -- Saved plans
        for i = 1, PLAN_ROWS do
            local row, p = planPool.rows[i], w.plans[i]
            if p then
                row.fs:SetText(p.name)
                row.b1.wanted = true
                row.b1.label:SetText(L["Load"])
                row.b2.wanted = true
                row.b2.label:SetText("x")
                row.b1:SetScript("OnClick", function()
                    GuildOS.db.companionRoster = GuildOS:DeepCopy(p.roster)
                    GuildOS:Print(string.format(L["Loaded plan: %s"], p.name))
                    panel:Refresh()
                end)
                row.b2:SetScript("OnClick", function()
                    table.remove(w.plans, i)
                    panel:Refresh()
                end)
            else
                row.fs:SetText("")
            end
        end
        planPool.count = math.min(#w.plans, PLAN_ROWS)
        planEmpty:SetText(#w.plans == 0 and L["No saved plans yet."] or "")

        -- Checklist
        for _, b in ipairs(checkBtns) do
            b.label:SetText(tick(w.checks[b.checkKey]) .. b.checkLabel)
        end
    end

    ----------------------------------------------------------------
    -- Layout
    ----------------------------------------------------------------
    local function place(x, y, w)
        ex:ClearAllPoints()
        ex:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -y)
        ex:SetWidth(w)
        local cy = 0
        for _, it in ipairs(items) do
            cy = cy + (it:put(0, cy, w) or 0)
        end
        ex:SetHeight(math.max(10, cy))
        return cy
    end

    local origRelayout = panel.Relayout
    function panel:Relayout(w, h)
        w = w or parent:GetWidth()
        if not w or w < 1 then return origRelayout(self, w, h) end
        local pad = 10
        local wide = w >= TWO_COL_AT
        origRelayout(self, wide and (LEFT_W + pad + 22) or w, h)
        if wide then
            local width = math.max(320, w - LEFT_W - pad - 22 - pad - 12)
            local used = place(pad + LEFT_W + 22, 8, width)
            self.contentHeight = math.max(self.contentHeight or 0, used + 16)
        else
            local y = (self.contentHeight or 0) + 6
            local used = place(pad, y, math.max(280, w - pad * 2 - 12))
            self.contentHeight = y + used + 16
        end
    end

    local origRefresh = panel.Refresh
    function panel:Refresh()
        origRefresh(self)
        local ok, err = pcall(ex.Update, ex)
        if not ok and not WE.warned then
            WE.warned = true
            GuildOS:Print("Web tab: " .. tostring(err))
        end
        self:Relayout()
    end

    panel.webExtras = ex
    return ex
end

----------------------------------------------------------------------
-- The art version (OutlawOS look): one page. Site Sync (the switch, the site's last word, publish,
-- preview, schedule, the stale warning and the last three publishes), Raid Night (one roster from the
-- calendar, the website or a saved plan, its numbers and every raid button), what goes on the site and
-- the names kept off it, the raid-day checklist, the loaded raid's people and the latest raids.
----------------------------------------------------------------------
local function canPublishNow()
    local co = GuildOS.Companion
    if not (co and co:IsEnabled()) then return false, L["Turn publishing on first."] end
    if InCombatLockdown() then return false, L["Can't reload during combat."] end
    return true
end

local function buildWebArt(parent, win)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 }, RED = { 1, 0.42, 0.29 },
        AMBER = { 0.91, 0.66, 0.25 } }
    local S = { source = "calendar", rosterOff = 0 }
    local Wd, H = { prev = {}, hist = {}, rrRows = {}, share = {}, checks = {} }, {}
    local popups = {}
    local p = CreateFrame("Frame", nil, parent); p:SetAllPoints()

    function H.T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    function H.tip(f, text)
        f:HookScript("OnEnter", function(self)
            local t = type(text) == "function" and text() or text
            if not t or t == "" then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(t, 1, 1, 1, true); GameTooltip:Show()
        end)
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    function H.btn(par, w, h, tex, label, size, icon)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 16, K.CREAM, nil, "CENTER")
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(h - 14, h - 14)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); b.icon:SetPoint("LEFT", 12, 0)
            b.label:SetPoint("CENTER", (h - 14) / 2 + 4, 0)
        else
            b.label:SetPoint("CENTER")
        end
        b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 28 + (self.icon and (h - 6) or 0))) end
        function b:SetOn(on)
            if on then self:Enable(); self.label:SetAlpha(1); if self.icon then self.icon:SetDesaturated(false) end
            else self:Disable(); self.label:SetAlpha(0.4); if self.icon then self.icon:SetDesaturated(true) end end
        end
        b:SetMotionScriptsWhileDisabled(true)
        return b
    end
    function H.card(title)
        local c = Art.Ornate(p, 22)
        c.title = H.T(c, 24, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 18, -14); c.title:SetText(title)
        return c
    end
    function H.rule(par, y, x1, x2)
        local r = par:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.75, 0.58, 0.32, 0.35); r:SetHeight(1)
        r:SetPoint("TOPLEFT", x1 or 14, -y); r:SetPoint("TOPRIGHT", -(x2 or 14), -y)
        return r
    end
    function H.menu(anchor, title, list, width)
        local Plus = GuildOS.Market and GuildOS.Market.Plus
        if Plus and Plus.Menu then
            local out = { { text = title, head = true } }
            for _, e in ipairs(list) do
                if e.head then out[#out + 1] = { text = e[2], head = true }
                else out[#out + 1] = { text = e[2], check = e[3], fn = e[1] } end
            end
            Plus.Menu(anchor, out, width or 240)
        end
    end
    function H.check(par, label, size)
        local b = CreateFrame("CheckButton", nil, par); b:SetSize(24, 24)
        b:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up"); b:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        b:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD"); b:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
        b.text = H.T(par, size or 16, K.CREAM); b.text:SetPoint("LEFT", b, "RIGHT", 6, 0); b.text:SetText(label)
        local hit = CreateFrame("Button", nil, par); hit:SetPoint("TOPLEFT", b.text, "TOPLEFT", -2, 2); hit:SetPoint("BOTTOMRIGHT", b.text, "BOTTOMRIGHT", 2, -2)
        hit:SetScript("OnClick", function() b:Click() end)
        return b
    end
    local function nowT() return (GetServerTime and GetServerTime()) or time() end
    local function mil() return GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1" end
    local function hhmm(t)
        local d = date("*t", t)
        if mil() then return string.format("%02d:%02d", d.hour, d.min) end
        local h = d.hour % 12; if h == 0 then h = 12 end
        return string.format("%d:%02d%s", h, d.min, d.hour >= 12 and "pm" or "am")
    end
    local function dayT(t) return date("%b ", t) .. date("*t", t).day end
    local function classHex(cls)
        local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[(cls or ""):upper()]
        if not c then return "eee6d4" end
        return string.format("%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255))
    end
    local function classWord(token)
        local names = _G.LOCALIZED_CLASS_NAMES_MALE
        return (names and token and names[token:upper()]) or (token and token:sub(1, 1) .. token:sub(2):lower()) or ""
    end

    ------------------------------------------------------------------ the list windows
    function H.listPop(key, title, lines)
        local pop = popups[key]
        if not pop then
            local name = "OutlawOSWebWindow_" .. key
            pop = CreateFrame("Frame", name, UIParent)
            pop:SetSize(760, 620); pop:SetPoint("CENTER", 0, 20); pop:SetFrameStrata("DIALOG"); pop:SetToplevel(true)
            pop:EnableMouse(true); pop:SetMovable(true); pop:RegisterForDrag("LeftButton")
            pop:SetScript("OnDragStart", pop.StartMoving); pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
            local bg = pop:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.97); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
            local fr = Art.Ornate(pop, 28); fr:SetAllPoints(); fr:SetFrameLevel(pop:GetFrameLevel())
            pop.t = H.T(pop, 24, K.HEAD, "serifBold"); pop.t:SetPoint("TOPLEFT", 24, -18)
            local close = H.btn(pop, 34, 30, "ld_btn_dark", "\195\151", 18); close:SetPoint("TOPRIGHT", -18, -14)
            close:SetScript("OnClick", function() pop:Hide() end)
            if UISpecialFrames then table.insert(UISpecialFrames, name) end
            local scroll, content = UI:CreateScrollFrame(pop, "OutlawOSWebScroll_" .. key)
            scroll:SetPoint("TOPLEFT", 24, -62); scroll:SetPoint("BOTTOMRIGHT", -40, 22)
            UI:BindScrollChildWidth(scroll, content)
            pop.body = H.T(content, 16, K.CREAM); pop.body:SetPoint("TOPLEFT", 4, -4); pop.body:SetWordWrap(true)
            pop.body:SetJustifyV("TOP"); pop.body:SetSpacing(7)
            pop.content = content
            popups[key] = pop
        end
        pop.t:SetText(title)
        pop.body:SetWidth(680); pop.body:SetText(table.concat(lines, "\n"))
        pop.content:SetHeight((pop.body:GetStringHeight() or 100) + 20)
        pop:Show(); pop:Raise()
    end

    ------------------------------------------------------------------ Site Sync
    Wd.sync = H.card(L["Site Sync"])
    Wd.pill = CreateFrame("Button", nil, Wd.sync); Wd.pill:SetSize(84, 32)
    Wd.pill.bg = Wd.pill:CreateTexture(nil, "BACKGROUND"); Wd.pill.bg:SetAllPoints(); Wd.pill.bg:SetTexture(Art.Tex("ld_btn_dark"))
    Wd.pill.tint = Wd.pill:CreateTexture(nil, "BORDER"); Wd.pill.tint:SetPoint("TOPLEFT", 4, -4); Wd.pill.tint:SetPoint("BOTTOMRIGHT", -4, 4)
    Wd.pill.knob = Wd.pill:CreateTexture(nil, "ARTWORK"); Wd.pill.knob:SetSize(20, 20)
    Wd.pill.knob:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); Wd.pill.knob:SetVertexColor(0.95, 0.93, 0.86)
    Wd.pill.t = H.T(Wd.pill, 16, K.CREAM)
    Wd.pill:SetPoint("TOPLEFT", 18, -58)
    Wd.pill:SetScript("OnClick", function()
        local co = GuildOS.Companion
        if not co then return end
        co:SetEnabled(not co:IsEnabled()); H.Draw()
    end)
    H.tip(Wd.pill, function()
        local co = GuildOS.Companion
        return (co and co:IsEnabled()) and L["Stops publishing. The guild's data stays in the game."]
            or L["Starts publishing this guild's roster to the website through the companion."]
    end)
    Wd.status = H.T(Wd.sync, 17, K.CREAM); Wd.status:SetPoint("LEFT", Wd.pill, "RIGHT", 18, 0)
    Wd.written = H.T(Wd.sync, 15, K.SOFT); Wd.written:SetPoint("TOPLEFT", 18, -104)
    Wd.links = CreateFrame("Frame", nil, Wd.sync); Wd.links:SetSize(10, 20)
    Wd.warnB = H.btn(Wd.sync, 120, 34, "ld_btn_dark", "", 16); Wd.warnB:SetPoint("TOPRIGHT", -18, -57)
    Wd.schedB = H.btn(Wd.sync, 120, 34, "ld_btn_dark", L["Schedule"], 16); Wd.schedB:Fit(110); Wd.schedB:SetPoint("RIGHT", Wd.warnB, "LEFT", -10, 0)
    Wd.prevB = H.btn(Wd.sync, 120, 34, "ld_btn_dark", L["Preview"], 16); Wd.prevB:Fit(100); Wd.prevB:SetPoint("RIGHT", Wd.schedB, "LEFT", -10, 0)
    Wd.pubB = H.btn(Wd.sync, 140, 34, "ld_btn_dark", L["Publish now"], 16); Wd.pubB:Fit(130); Wd.pubB:SetPoint("RIGHT", Wd.prevB, "LEFT", -10, 0)
    H.tip(Wd.pubB, function()
        local ok, why = canPublishNow()
        return ok and L["Writes the data to disk now by reloading the interface. The companion sends it from your PC."] or why
    end)
    H.tip(Wd.prevB, L["Lists who joined, left or changed rank since the roster was last written."])
    H.tip(Wd.warnB, L["How long the site can go without an update before OutlawOS warns an officer."])
    H.tip(Wd.schedB, L["How often OutlawOS offers to write the data for the site, the paste text and the site's link."])
    Wd.pubB:SetScript("OnClick", function()
        if not canPublishNow() then return end
        WE.MarkPublishing(); ReloadUI()
    end)
    Wd.prevB:SetScript("OnClick", function()
        local d = WE.Diff()
        local lines = {}
        if not d then
            lines[1] = L["No earlier write to compare with yet. One is kept each time the data is written."]
        else
            for _, n in ipairs(d.joined) do lines[#lines + 1] = "|cff66dd66+|r  " .. n .. "  |cffb9ab8e" .. L["joined"] .. "|r" end
            for _, n in ipairs(d.left) do lines[#lines + 1] = "|cffdd6666-|r  " .. n .. "  |cffb9ab8e" .. L["left"] .. "|r" end
            for _, r in ipairs(d.ranks) do lines[#lines + 1] = "|cffe8c46a~|r  " .. r[1] .. "  |cffb9ab8e" .. r[2] .. " \226\134\146 " .. r[3] .. "|r" end
            if d.levelUps > 0 then lines[#lines + 1] = string.format(L["%d level-ups"], d.levelUps) end
            if #lines == 0 then lines[1] = L["Nothing has changed since the last write."] end
        end
        H.listPop("preview", L["Changes since the last write"], lines)
    end)
    local SCHED = { 0, 1, 2, 4, 12, 24 }
    local STALE = { 6, 12, 24, 72, 0 }
    Wd.schedB:SetScript("OnClick", function(self)
        local w = W(); if not w then return end
        local list = {}
        for _, h in ipairs(SCHED) do
            list[#list + 1] = { function() w.sched.hours = h; H.Draw() end,
                h == 0 and L["Publish every: off"] or string.format(L["Publish every: %dh"], h), w.sched.hours == h }
        end
        list[#list + 1] = { head = true, nil, L["When it is due"] }
        list[#list + 1] = { function() w.sched.mode = "ask"; H.Draw() end, L["Ask me first"], w.sched.mode ~= "auto" }
        list[#list + 1] = { function() w.sched.mode = "auto"; H.Draw() end, L["Reload by itself (solo, out of combat)"], w.sched.mode == "auto" }
        list[#list + 1] = { head = true, nil, L["Companion"] }
        list[#list + 1] = { function() GuildOS:ShowWebString() end, L["Show the paste text"] }
        list[#list + 1] = { function()
            local Plus = GuildOS.Market and GuildOS.Market.Plus
            if Plus and Plus.Prompt then Plus.Prompt(L["The website"], L["Press Ctrl+C to copy."], SITE_URL, function() end, 80) end
        end, L["Copy site link"] }
        H.menu(self, L["Schedule"], list, 300)
    end)
    Wd.warnB:SetScript("OnClick", function(self)
        local w = W(); if not w then return end
        local list = {}
        for _, h in ipairs(STALE) do
            list[#list + 1] = { function() w.staleHours = h; H.Draw() end,
                h == 0 and L["Never warn"] or string.format(L["After %dh"], h), w.staleHours == h }
        end
        H.menu(self, L["Warn when the site is older than"], list, 240)
    end)
    Wd.histT = H.T(Wd.sync, 20, K.HEAD, "serifBold"); Wd.histT:SetText(L["Publish History"])
    Wd.histN = H.T(Wd.sync, 15, K.SOFT); Wd.histN:SetText("(" .. L["last 3"] .. ")")
    Wd.histAll = H.btn(Wd.sync, 100, 32, "ld_btn_dark", L["View all"], 16); Wd.histAll:Fit(96)
    Wd.histAll:SetScript("OnClick", function()
        local w = W(); local I = GuildOS.CompanionImport
        local ackAt = I and I:Ack()
        local lines = {}
        for _, h in ipairs(w and w.history or {}) do
            lines[#lines + 1] = dayT(h.at) .. ", " .. hhmm(h.at) .. "     " .. (h.count or 0) .. " " .. L["members"] .. "     |cffb9ab8e" ..
                ((ackAt and ackAt >= h.at) and L["site has it"] or L["waiting for the companion"]) .. "|r"
        end
        if #lines == 0 then lines[1] = L["Nothing written yet. One entry is added each time the data is written."] end
        H.listPop("history", L["Publish History"], lines)
    end)
    Wd.histNone = H.T(Wd.sync, 15, K.SOFT)
    Wd.syncRule = H.rule(Wd.sync, 132)

    ------------------------------------------------------------------ Raid Night
    Wd.rn = H.card(L["Raid Night"])
    Wd.srcL = H.T(Wd.rn, 19, K.HEAD, "serifBold"); Wd.srcL:SetText(L["Source:"])
    Wd.srcSaved = H.btn(Wd.rn, 140, 34, "ld_btn_dark", L["Saved Plan"], 16); Wd.srcSaved:Fit(120); Wd.srcSaved:SetPoint("TOPRIGHT", -18, -14)
    Wd.srcWeb = H.btn(Wd.rn, 120, 34, "ld_btn_dark", L["Website"], 16); Wd.srcWeb:Fit(110); Wd.srcWeb:SetPoint("RIGHT", Wd.srcSaved, "LEFT", -10, 0)
    Wd.srcCal = H.btn(Wd.rn, 120, 34, "ld_btn_dark", L["Calendar"], 16); Wd.srcCal:Fit(110); Wd.srcCal:SetPoint("RIGHT", Wd.srcWeb, "LEFT", -10, 0)
    Wd.srcL:SetPoint("RIGHT", Wd.srcCal, "LEFT", -12, 0)
    H.tip(Wd.srcCal, L["Pick a raid from the guild calendar."])
    H.tip(Wd.srcWeb, L["Paste a roster string from the website to load a raid."])
    H.tip(Wd.srcSaved, L["Load a roster you saved earlier."])
    Wd.srcCal:SetScript("OnClick", function(self)
        local raids, list = upcomingRaids(), {}
        for _, e in ipairs(raids) do
            list[#list + 1] = { function()
                local roster = rosterFromEvent(e)
                if not roster then return end
                GuildOS.db.companionRoster = roster
                S.source = "calendar"
                GuildOS:Print(string.format(L["Loaded %s from the calendar: %d coming."], roster.title, #roster.members))
                H.Draw()
            end, dayT(e.when or 0) .. "  " .. hhmm(e.when or 0) .. "   " .. (e.title or "?") }
        end
        if #list == 0 then list[1] = { function() end, L["No raids on the guild calendar."] } end
        H.menu(self, L["Raids on the calendar"], list, 340)
    end)
    Wd.srcWeb:SetScript("OnClick", function()
        local co = GuildOS.Companion
        if not (co and co:IsEnabled()) then GuildOS:Print(L["Turn publishing on first, then paste a roster from the website."]); return end
        S.source = "web"; GuildOS:ShowImportPopup(); H.Draw()
    end)
    Wd.srcSaved:SetScript("OnClick", function(self)
        local w, list = W(), {}
        for i, pl in ipairs(w and w.plans or {}) do
            list[#list + 1] = { function()
                GuildOS.db.companionRoster = GuildOS:DeepCopy(pl.roster)
                S.source = "saved"
                GuildOS:Print(string.format(L["Loaded plan: %s"], pl.name)); H.Draw()
            end, pl.name }
        end
        if #list == 0 then list[1] = { function() end, L["No saved plans yet."] } end
        H.menu(self, L["Saved plans"], list, 300)
    end)
    Wd.calIc = Wd.rn:CreateTexture(nil, "ARTWORK"); Wd.calIc:SetTexture("Interface\\Icons\\INV_Misc_Note_01"); Wd.calIc:SetSize(24, 24)
    Wd.calIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); Wd.calIc:SetPoint("TOPLEFT", 18, -64)
    Wd.rnTitle = H.T(Wd.rn, 19, K.CREAM); Wd.rnTitle:SetPoint("LEFT", Wd.calIc, "RIGHT", 10, 0)
    Wd.stat = {}
    for i, lbl in ipairs({ L["Coming"], L["Tanks"], L["Healers"], L["DPS"] }) do
        local s = { n = H.T(Wd.rn, 32, K.CREAM, "serifBold", "CENTER"), l = H.T(Wd.rn, 16, K.IVORY, nil, "CENTER") }
        s.l:SetText(lbl)
        if i > 1 then s.sep = Wd.rn:CreateTexture(nil, "ARTWORK"); s.sep:SetColorTexture(0.75, 0.58, 0.32, 0.35); s.sep:SetSize(1, 56) end
        Wd.stat[i] = s
    end
    Wd.missSep = Wd.rn:CreateTexture(nil, "ARTWORK"); Wd.missSep:SetColorTexture(0.75, 0.58, 0.32, 0.35); Wd.missSep:SetSize(1, 56)
    Wd.missN = H.T(Wd.rn, 18, K.CREAM); Wd.miss = H.T(Wd.rn, 17, K.RED); Wd.miss:SetWordWrap(true); Wd.miss:SetJustifyV("TOP")
    Wd.online = H.T(Wd.rn, 14, K.SOFT)
    local function I() return GuildOS.CompanionImport end
    Wd.inviteB = H.btn(Wd.rn, 120, 34, "ld_btn_dark", L["Invite"], 16, "Interface\\Icons\\Spell_Holy_PrayerOfSpirit")
    Wd.planB = H.btn(Wd.rn, 130, 34, "ld_btn_dark", L["Raid Plan"], 16, "Interface\\Icons\\INV_Misc_Book_09")
    Wd.restB = H.btn(Wd.rn, 160, 34, "ld_btn_dark", L["Invite the rest"], 16, "Interface\\Icons\\Spell_Holy_PrayerOfFortitude")
    Wd.grpB = H.btn(Wd.rn, 130, 34, "ld_btn_dark", L["Groups"], 16, "Interface\\Icons\\INV_Misc_GroupLooking")
    Wd.fitB = H.btn(Wd.rn, 140, 34, "ld_btn_dark", L["Fit to plan"], 16, "Interface\\Icons\\Ability_Rogue_Sprint")
    Wd.postB = H.btn(Wd.rn, 170, 34, "ld_btn_dark", L["Post to guild"], 16, "Interface\\Icons\\INV_Letter_15")
    Wd.saveB = H.btn(Wd.rn, 110, 34, "ld_btn_dark", L["Save"], 16, "Interface\\Icons\\INV_Misc_Note_02")
    Wd.actRow = { Wd.inviteB, Wd.planB, Wd.restB, Wd.grpB, Wd.fitB, Wd.postB, Wd.saveB }
    for _, b in ipairs(Wd.actRow) do b:Fit(90) end
    Wd.inviteB:SetScript("OnClick", function()
        local im = I(); if not im then return end
        local n, skipped, err = im:InviteAll()
        if err then GuildOS:Print(err) else GuildOS:Print(string.format(L["Invited %d, already here %d."], n, skipped)) end
        H.Draw()
    end)
    Wd.planB:SetScript("OnClick", function() if GuildOS.RaidPlan then GuildOS.RaidPlan:Show() end end)
    Wd.restB:SetScript("OnClick", function()
        local im, roster = I(), currentRoster()
        if not (im and roster) then return end
        local ok, why = im:CanInvite()
        if not ok then GuildOS:Print(why or ""); return end
        local f = rosterFacts(roster)
        local here, n = groupNames(), 0
        for _, list in ipairs({ f.tentative, f.standby }) do
            for _, pp in ipairs(list) do
                if pp.name and not here[shortName(pp.name)] then
                    pcall(GuildOS.Compat.InviteUnit, pp.name); here[shortName(pp.name)] = true; n = n + 1
                end
            end
        end
        GuildOS:Print(string.format(L["Invited %d more."], n)); H.Draw()
    end)
    Wd.grpB:SetScript("OnClick", function()
        local im = I(); if not im then return end
        local moved, err = im:OrganizeGroups()
        if err then GuildOS:Print(err) else GuildOS:Print(string.format(L["Moved %d into their groups."], moved)) end
        H.Draw()
    end)
    Wd.fitB:SetScript("OnClick", function() local im = I(); if im then im:AskTrim() end; H.Draw() end)
    Wd.postB:SetScript("OnClick", function()
        local roster = currentRoster()
        if not roster or not IsInGuild() then return end
        for _, line in ipairs(rosterMessages(roster)) do SendChatMessage(line, "GUILD") end
        GuildOS:Print(L["Roster posted to guild chat."])
    end)
    Wd.saveB:SetScript("OnClick", function()
        local w, roster = W(), currentRoster()
        if not (w and roster) then return end
        local title = (roster.title and roster.title ~= "") and roster.title or (roster.instance or "Raid")
        local label = title .. " " .. GuildOS:LocalDate("%b %d", nowT())
        table.insert(w.plans, 1, { name = label, roster = GuildOS:DeepCopy(roster) })
        while #w.plans > MAX_PLANS do table.remove(w.plans) end
        GuildOS:Print(string.format(L["Saved plan: %s"], label)); H.Draw()
    end)

    ------------------------------------------------------------------ What goes on the site
    Wd.wg = H.card(L["What Goes on the Site"])
    for i, spec in ipairs(SHARE_ITEMS) do
        local key = spec[1]
        local cb = H.check(Wd.wg, L[spec[2]], 16)
        cb:SetScript("OnClick", function(self)
            local w = W(); if not w then return end
            w.share[key] = self:GetChecked() and true or false
            cfgChanged(); H.Draw()
        end)
        cb.key = key
        Wd.share[i] = cb
    end
    Wd.koT = H.T(Wd.wg, 20, K.HEAD, "serifBold"); Wd.koT:SetText(L["Kept Off the Site"])
    Wd.hideL = H.T(Wd.wg, 16, K.IVORY); Wd.hideL:SetText(L["Hide name:"])
    Wd.hideBox = CreateFrame("Frame", nil, Wd.wg); Wd.hideBox:SetSize(220, 30)
    local hb = Wd.hideBox:CreateTexture(nil, "BACKGROUND"); hb:SetTexture(Art.Tex("tv_input")); hb:SetAllPoints()
    Wd.hideEdit = CreateFrame("EditBox", nil, Wd.hideBox); Wd.hideEdit:SetAllPoints(); Wd.hideEdit:SetAutoFocus(false); Wd.hideEdit:SetTextInsets(10, 8, 0, 0)
    Art.RefFont(Wd.hideEdit, 15); Wd.hideEdit:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]); Wd.hideEdit:SetMaxLetters(40)
    Wd.hideEdit:SetScript("OnEscapePressed", Wd.hideEdit.ClearFocus)
    Wd.hideB = H.btn(Wd.wg, 130, 32, "ld_btn_dark", L["Hide name"], 16); Wd.hideB:Fit(120)
    H.tip(Wd.hideB, L["Hides a name from the roster every officer sends. The list is shared between officers."])
    local function hideIt()
        local w = W(); if not w then return end
        local name = shortName(strtrim(Wd.hideEdit:GetText() or ""))
        if name == "" then return end
        w.hidden[name] = true; cfgChanged()
        Wd.hideEdit:SetText(""); Wd.hideEdit:ClearFocus(); H.Draw()
    end
    Wd.hideB:SetScript("OnClick", hideIt); Wd.hideEdit:SetScript("OnEnterPressed", hideIt)
    Wd.hidden = CreateFrame("Button", nil, Wd.wg); Wd.hidden:SetSize(10, 20)
    Wd.hidden.t = H.T(Wd.hidden, 14, K.SOFT); Wd.hidden.t:SetPoint("LEFT")
    Wd.hidden:SetScript("OnClick", function(self)
        local w = W(); if not w then return end
        local list = {}
        local names = {}
        for n in pairs(w.hidden) do names[#names + 1] = n end
        table.sort(names)
        for _, n in ipairs(names) do list[#list + 1] = { function() w.hidden[n] = nil; cfgChanged(); H.Draw() end, n .. "   |cffff6a4a(" .. L["show again"] .. ")|r" } end
        if #list > 0 then H.menu(self, L["Kept off the site"], list, 260) end
    end)

    ------------------------------------------------------------------ Raid-day checklist
    Wd.cl = H.card(L["Raid-Day Checklist"])
    local SHORT = { invites = L["Roster and invites"], assist = L["Raid assistants"], loot = L["Loot method"],
        voice = L["Discord voice"], ready = L["Ready check"], consumes = L["Consumables reminder"] }
    for i, spec in ipairs(CHECKLIST) do
        local key = spec[1]
        local cb = H.check(Wd.cl, SHORT[key] or L[spec[2]], 16)
        cb:SetScript("OnClick", function(self) local w = W(); if not w then return end; w.checks[key] = self:GetChecked() and true or nil end)
        cb.key = key
        Wd.checks[i] = cb
    end
    Wd.resetB = H.btn(Wd.cl, 160, 34, "ld_btn_dark", L["Reset checklist"], 16); Wd.resetB:Fit(150); Wd.resetB:SetPoint("BOTTOMRIGHT", -18, 16)
    Wd.resetB:SetScript("OnClick", function() local w = W(); if w then wipe(w.checks) end; H.Draw() end)

    ------------------------------------------------------------------ Roster preview
    Wd.rp = H.card(L["Your Roster Preview"])
    Wd.rpAll = H.btn(Wd.rp, 170, 34, "ld_btn_dark", L["View Full Roster"], 16); Wd.rpAll:Fit(160); Wd.rpAll:SetPoint("TOPRIGHT", -18, -14)
    Wd.rpRule = H.rule(Wd.rp, 56)
    Wd.rpNone = H.T(Wd.rp, 15, K.SOFT); Wd.rpNone:SetPoint("TOPLEFT", 18, -72); Wd.rpNone:SetWordWrap(true); Wd.rpNone:SetSpacing(4)
    Wd.rpMore = H.T(Wd.rp, 13, K.SOFT, nil, "RIGHT"); Wd.rpMore:SetPoint("BOTTOMRIGHT", -20, 10)
    Wd.rpArea = CreateFrame("Frame", nil, Wd.rp); Wd.rpArea:SetPoint("TOPLEFT", 16, -64); Wd.rpArea:SetPoint("BOTTOMRIGHT", -16, 26)
    Wd.rpArea:EnableMouseWheel(true)
    Wd.rpArea:SetScript("OnMouseWheel", function(_, d) S.rosterOff = math.max(0, S.rosterOff - d * 2); H.Draw() end)

    function H.people()
        local roster = currentRoster()
        if not roster then return nil end
        local f = rosterFacts(roster)
        local RR = GuildOS.RaiderRoster
        local live = {}
        for i = 1, (GetNumGuildMembers() or 0) do
            local full, _, _, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
            if full then
                local short = shortName(full)
                live[short] = { online = online, class = classFile, key = GuildOS:GetPlayerKey(short, full:match("-(.+)$") or GetRealmName()) }
            end
        end
        local out = {}
        local function addList(list, tag)
            for _, pp in ipairs(list) do
                local n = shortName(pp.name or "")
                local g = live[n]
                local cls = (pp.class and pp.class ~= "" and pp.class) or (g and g.class) or ""
                local rr = g and RR and RR.Get and RR:Get(g.key)
                out[#out + 1] = { name = n, class = cls, slot = pp.slot, tag = tag, online = g and g.online, gear = rr and rr.gear or "",
                    ilvl = g and GuildOS.db.members and GuildOS.db.members[g.key] and GuildOS.db.members[g.key].avgIlvl or nil }
            end
        end
        addList(f.coming, "coming"); addList(f.tentative, "tentative"); addList(f.standby, "standby")
        return out, roster
    end
    local GEAR = { ready = { L["Ready"], K.GREEN }, gearing = { L["Gearing"], K.AMBER }, missing = { L["Missing"], K.RED } }
    local ROLE = { TANK = L["Tank"], HEALER = L["Healer"] }
    Wd.rpAll:SetScript("OnClick", function()
        local list = H.people()
        local lines = {}
        if not list then lines[1] = L["Nothing loaded. Pick a source in Raid Night first."]
        else
            for _, m in ipairs(list) do
                local g = GEAR[m.gear]
                lines[#lines + 1] = "|cff" .. classHex(m.class) .. m.name .. "|r   |cffb9ab8e" .. classWord(m.class) .. " \194\183 " .. (ROLE[m.slot] or L["DPS"]) ..
                    (m.tag ~= "coming" and (" \194\183 " .. (m.tag == "standby" and L["standby"] or L["maybe"])) or "") .. "|r" ..
                    (g and ("   " .. string.format("|cff%02x%02x%02x", g[2][1] * 255, g[2][2] * 255, g[2][3] * 255) .. g[1] .. "|r") or "") ..
                    (m.online and "   |cff5fd35f" .. L["online"] .. "|r" or "   |cff8a8a8a" .. L["offline"] .. "|r")
            end
            if #lines == 0 then lines[1] = L["Nobody on this roster yet."] end
        end
        H.listPop("roster", L["The Loaded Raid"], lines)
    end)

    ------------------------------------------------------------------ Recent raids
    Wd.rr = H.card(L["Recent Raids"])
    Wd.rrAll = H.btn(Wd.rr, 110, 34, "ld_btn_dark", L["View all"], 16); Wd.rrAll:Fit(100); Wd.rrAll:SetPoint("TOPRIGHT", -18, -14)
    Wd.rrAll:SetScript("OnClick", function()
        if win and win.SetActiveTab then pcall(win.SetActiveTab, win, "raids", true) end
    end)
    H.tip(Wd.rrAll, L["Opens the Raids tab."])
    Wd.rrRule = H.rule(Wd.rr, 56)
    Wd.rrHead = {}
    for i, t in ipairs({ L["Date"], L["Raid"], L["Bosses"], L["Attendance"] }) do Wd.rrHead[i] = H.T(Wd.rr, 17, K.HEAD, "serifBold", i >= 3 and "CENTER" or "LEFT"); Wd.rrHead[i]:SetText(t) end
    Wd.rrNone = H.T(Wd.rr, 15, K.SOFT); Wd.rrNone:SetPoint("TOPLEFT", 18, -104); Wd.rrNone:SetWordWrap(true)

    ------------------------------------------------------------------ paint
    function H.paintSync()
        local w = W(); if not w then return end
        local co = GuildOS.Companion
        local on = (co and co:IsEnabled()) and true or false
        local im = I()
        -- the switch
        Wd.pill.knob:ClearAllPoints(); Wd.pill.t:ClearAllPoints()
        if on then
            Wd.pill.tint:SetColorTexture(0.18, 0.55, 0.20, 0.85)
            Wd.pill.knob:SetPoint("LEFT", 10, 0); Wd.pill.t:SetPoint("LEFT", Wd.pill.knob, "RIGHT", 10, 0); Wd.pill.t:SetText(L["On"])
        else
            Wd.pill.tint:SetColorTexture(0.25, 0.25, 0.28, 0.85)
            Wd.pill.knob:SetPoint("RIGHT", -10, 0); Wd.pill.t:SetPoint("RIGHT", Wd.pill.knob, "LEFT", -10, 0); Wd.pill.t:SetText(L["Off"])
        end
        -- the site's last word
        local ackAt, ackCount
        if im then ackAt, ackCount = im:Ack() end
        local d = on and WE.Diff()
        if not on then
            Wd.status:SetText("|cffb9ab8e" .. L["Publishing is off. The guild's data stays in the game."] .. "|r")
        elseif not ackAt then
            Wd.status:SetText("|cffe8a840" .. ((im and im:InboxHasBlocks()) and L["The companion runs, but no guild link sends this guild here."]
                or L["No word from the companion yet."]) .. "|r")
        else
            local changes = d and (#d.joined + #d.left + #d.ranks) or 0
            local stale = (w.staleHours or 0) > 0 and (nowT() - ackAt) > w.staleHours * 3600
            local tail = changes == 0 and ("|cff5fd35f" .. L["in sync"] .. "  |TInterface\\RaidFrame\\ReadyCheck-Ready:16|t|r")
                or ("|cffe8c46a" .. string.format(L["%d changes waiting"], changes) .. "|r")
            Wd.status:SetText((stale and "|cffe8a840" or "") .. L["Site updated:"] .. " " .. (date("*t", ackAt).yday == date("*t", nowT()).yday and "" or (dayT(ackAt) .. ", ")) ..
                hhmm(ackAt) .. (stale and "|r" or "") .. "  \226\128\162  " .. (ackCount or 0) .. " " .. L["members"] .. "  \226\128\162  " .. tail)
        end
        local cnt = on and co:MemberCount()
        local wAt = GuildOSDB and GuildOSDB.__companionAt
        Wd.written:SetText(L["Last written:"] .. " " .. ((wAt and wAt > 0) and (dayT(wAt) .. " \226\128\162 " .. hhmm(wAt)) or L["never"]) ..
            (on and ("   \226\128\162   " .. (type(cnt) == "number" and string.format(L["%d members will go next time"], cnt) or (co:Refused() or ""))) or ""))
        local pubOk = canPublishNow()
        Wd.pubB:SetOn(pubOk and true or false)
        Wd.prevB:SetOn(on)
        Wd.warnB.label:SetText((w.staleHours or 0) > 0 and string.format(L["Warn after: %dh"], w.staleHours) or L["Warn after: never"]); Wd.warnB:Fit(140)
        -- the last three publishes
        for i = 1, 3 do
            local h = w.history[i]
            local r = Wd.hist[i]
            if not r then r = { a = H.T(Wd.sync, 16, K.CREAM), b = H.T(Wd.sync, 16, K.CREAM), c = H.T(Wd.sync, 16, K.IVORY) }; Wd.hist[i] = r end
            for _, x in pairs(r) do x:SetShown(h ~= nil) end
            if h then
                local y = 182 + (i - 1) * 26
                r.a:ClearAllPoints(); r.a:SetPoint("TOPLEFT", 18, -y); r.a:SetText(dayT(h.at) .. ", " .. hhmm(h.at))
                r.b:ClearAllPoints(); r.b:SetPoint("TOPLEFT", 170, -y); r.b:SetText((h.count or 0) .. " " .. L["members"])
                r.c:ClearAllPoints(); r.c:SetPoint("TOPLEFT", 310, -y)
                local ok = ackAt and ackAt >= h.at
                r.c:SetText("\226\128\147  " .. (ok and L["site has it"] or ("|cffe8c46a" .. L["waiting for companion"] .. "|r")))
            end
        end
        Wd.histNone:SetShown(#w.history == 0)
        Wd.histNone:SetText(L["Nothing written yet. One entry is added each time the data is written."])
    end

    function H.paintRaid()
        local roster = currentRoster()
        local f = rosterFacts(roster)
        for _, pair in ipairs({ { Wd.srcCal, "calendar" }, { Wd.srcWeb, "web" }, { Wd.srcSaved, "saved" } }) do
            local mine = roster and (pair[2] == "calendar" and roster.fromCalendar or pair[2] == S.source and not roster.fromCalendar)
            pair[1]:SetFace(mine and "ld_btn_gold" or "ld_btn_dark")
        end
        if roster then
            local title = (roster.title and roster.title ~= "") and roster.title or (roster.instance or "?")
            local at = tonumber(roster.startsAt) or 0
            Wd.rnTitle:SetText(title .. (at > 0 and ("   \226\128\162   " .. GuildOS:LocalDate("%a, ", at) .. dayT(at) .. "   \226\128\162   " .. hhmm(at)) or ""))
        else
            Wd.rnTitle:SetText("|cffb9ab8e" .. L["Nothing loaded. Pick a raid from the calendar, paste one from the website, or load a saved plan."] .. "|r")
        end
        local vals = { #f.coming, f.tanks, f.healers, f.dps }
        for i, s in ipairs(Wd.stat) do
            s.n:SetText(roster and tostring(vals[i]) or "\226\128\148")
            local zero = roster and vals[i] == 0 and i <= 3
            if zero then s.n:SetTextColor(K.SOFT[1], K.SOFT[2], K.SOFT[3]) elseif i == 3 and roster then s.n:SetTextColor(K.GREEN[1], K.GREEN[2], K.GREEN[3]) else s.n:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]) end
        end
        local lacks = {}
        if roster then
            if f.tanks == 0 then lacks[#lacks + 1] = L["Tank"] end
            if f.healers == 0 then lacks[#lacks + 1] = L["Healer"] end
            if next(f.classes) then
                for _, bc in ipairs(BUFF_CLASSES) do if not f.classes[bc[1]] then lacks[#lacks + 1] = classWord(bc[1]) end end
            end
        end
        Wd.missN:SetText(roster and (#lacks .. " " .. L["Missing:"]) or L["Missing:"])
        Wd.miss:SetText(roster and (#lacks > 0 and table.concat(lacks, ", ") or "|cff5fd35f" .. L["Nothing"] .. "|r") or "")
        if roster then
            local here, online, offline, inGroup = groupNames(), 0, 0, 0
            local live = liveRoster()
            for _, pp in ipairs(f.coming) do
                local n = shortName(pp.name)
                if here[n] then inGroup = inGroup + 1 end
                local g = live[n]
                if g then if g.online then online = online + 1 else offline = offline + 1 end end
            end
            Wd.online:SetText(string.format(L["%d online \194\183 %d offline \194\183 %d already in your group"], online, offline, inGroup))
        else
            Wd.online:SetText("")
        end
        local im = I()
        local invOk, invWhy, grpOk, grpWhy, trimOk, trimWhy = false, L["Load a raid first."], false, L["Load a raid first."], false, L["Load a raid first."]
        if im and roster then
            invOk, invWhy = im:CanInvite(); grpOk, grpWhy = im:CanOrganize(); trimOk, trimWhy = im:CanTrim()
        end
        Wd.inviteB:SetOn(invOk and true or false); Wd.inviteB.why = invOk and L["Invites everyone on the loaded roster who is not already in your group."] or invWhy
        Wd.grpB:SetOn(grpOk and true or false); Wd.grpB.why = grpOk and L["Moves each raider into the group the plan gives them."] or grpWhy
        Wd.fitB:SetOn(trimOk and true or false); Wd.fitB.why = trimOk and L["Removes whoever is in your raid but not in the plan, after asking."] or trimWhy
        local restN = #f.tentative + #f.standby
        Wd.restB:SetOn(roster and invOk and restN > 0 and true or false)
        Wd.restB.why = not roster and L["Load a raid first."] or (not invOk and invWhy) or (restN == 0 and L["Nobody is waiting on maybe or standby."])
            or L["Invites the maybes and the standby list, after the confirmed raiders have been invited."]
        Wd.postB:SetOn(roster and IsInGuild() and true or false); Wd.postB.why = roster and L["Sends the raid's roles and names to guild chat."] or L["Load a raid first."]
        Wd.saveB:SetOn(roster and true or false); Wd.saveB.why = roster and L["Keeps this roster so it can be loaded again later."] or L["Load a raid first."]
        Wd.planB.why = L["The night's notes, tasks and loot rules from the site."]
    end
    for _, b in ipairs(Wd.actRow) do H.tip(b, function() return b.why end) end

    function H.paintLists()
        local w = W(); if not w then return end
        for _, cb in ipairs(Wd.share) do cb:SetChecked(w.share[cb.key] ~= false) end
        for _, cb in ipairs(Wd.checks) do cb:SetChecked(w.checks[cb.key] and true or false) end
        local n = 0
        for _ in pairs(w.hidden) do n = n + 1 end
        Wd.hidden:SetShown(n > 0)
        Wd.hidden.t:SetText(string.format(L["%d kept off \226\128\148 click to show one again"], n))
        Wd.hidden:SetWidth((Wd.hidden.t:GetStringWidth() or 100) + 4)
        local officer = GuildOS:IsOfficer()
        for _, cb in ipairs(Wd.share) do cb:SetEnabled(officer) end
        Wd.hideB:SetOn(officer); if officer then Wd.hideEdit:Enable() else Wd.hideEdit:Disable() end
    end

    function H.paintRoster()
        local list = H.people()
        local cw = Wd.rpArea:GetWidth() or 400
        local per = math.max(1, math.floor((Wd.rpArea:GetHeight() or 300) / 50))
        list = list or {}
        S.rosterOff = math.max(0, math.min(S.rosterOff, #list - per))
        for i = 1, math.max(per, #Wd.prev) do
            local m = i <= per and list[S.rosterOff + i]
            local r = Wd.prev[i]
            if m and not r then
                r = CreateFrame("Frame", nil, Wd.rpArea); r:SetHeight(48)
                r:SetPoint("TOPLEFT", 0, -(i - 1) * 50); r:SetPoint("RIGHT", Wd.rpArea, "RIGHT")
                r.ib = r:CreateTexture(nil, "ARTWORK"); r.ib:SetColorTexture(0.75, 0.58, 0.32, 0.85); r.ib:SetSize(40, 40); r.ib:SetPoint("LEFT", 2, 0)
                r.ic = r:CreateTexture(nil, "ARTWORK", nil, 2); r.ic:SetSize(38, 38); r.ic:SetPoint("CENTER", r.ib)
                r.ic:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
                r.n = H.T(r, 18, K.CREAM); r.n:SetPoint("TOPLEFT", r.ib, "TOPRIGHT", 12, 0)
                r.c = H.T(r, 15, K.IVORY); r.c:SetPoint("BOTTOMLEFT", r.ib, "BOTTOMRIGHT", 12, 0)
                r.g = H.T(r, 18, K.GREEN)
                r.o = H.T(r, 14, K.SOFT, nil, "RIGHT"); r.o:SetPoint("RIGHT", -6, 0)
                r.line = r:CreateTexture(nil, "BACKGROUND"); r.line:SetColorTexture(0.75, 0.58, 0.32, 0.18); r.line:SetHeight(1)
                r.line:SetPoint("BOTTOMLEFT", 0, -1); r.line:SetPoint("BOTTOMRIGHT", 0, -1)
                Wd.prev[i] = r
            end
            if r then
                r:SetShown(m and true or false)
                if m then
                    local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[(m.class or ""):upper()]
                    if tc then r.ic:SetTexCoord(tc[1] + 0.015, tc[2] - 0.015, tc[3] + 0.015, tc[4] - 0.015); r.ic:Show() else r.ic:Hide() end
                    r.n:SetText("|cff" .. classHex(m.class) .. m.name .. "|r"); r.n:SetWidth(cw * 0.44)
                    r.c:SetText(classWord(m.class) .. "  |cffb9ab8e\194\183 " .. (ROLE[m.slot] or L["DPS"]) ..
                        (m.tag ~= "coming" and (" \194\183 " .. (m.tag == "standby" and L["standby"] or L["maybe"])) or "") .. "|r")
                    local g = GEAR[m.gear]
                    r.g:ClearAllPoints(); r.g:SetPoint("LEFT", r, "LEFT", math.floor(cw * 0.58), 0)
                    if g then r.g:SetText(g[1]); r.g:SetTextColor(g[2][1], g[2][2], g[2][3])
                    elseif m.ilvl and m.ilvl > 0 then r.g:SetText(string.format(L["ilvl %d"], m.ilvl)); r.g:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
                    else r.g:SetText("") end
                    r.o:SetText(m.online and "|cff5fd35f\226\151\143|r " .. L["online"] or "|cff6a6a6a\226\151\143|r " .. L["offline"])
                end
            end
        end
        Wd.rpNone:SetShown(#list == 0); Wd.rpNone:SetWidth(Wd.rp:GetWidth() - 36)
        Wd.rpNone:SetText(currentRoster() and L["Nobody on this roster yet."] or L["Nothing loaded. Pick a raid in Raid Night and its people show here, with how geared each one is."])
        Wd.rpMore:SetText(#list > per and string.format(L["%d-%d of %d (scroll)"], S.rosterOff + 1, math.min(#list, S.rosterOff + per), #list) or "")
    end

    function H.paintRaids()
        local RT = GuildOS.RaidTracker
        local list = {}
        if RT and GuildOS.db.raidTracker and RT.GetRecentSessions then local ok, l = pcall(RT.GetRecentSessions, RT, 6, false, true); if ok and type(l) == "table" then list = l end end
        local cw = Wd.rr:GetWidth()
        local xs = { 18, cw * 0.20, cw * 0.62, cw * 0.84 }
        for i, h in ipairs(Wd.rrHead) do
            h:ClearAllPoints()
            if i >= 3 then h:SetPoint("TOP", Wd.rr, "TOPLEFT", xs[i], -70) else h:SetPoint("TOPLEFT", xs[i], -70) end
        end
        local maxN = math.max(1, math.floor((Wd.rr:GetHeight() - 110) / 40))
        Wd.rrNone:SetShown(#list == 0); Wd.rrNone:SetWidth(cw - 36); Wd.rrNone:SetText(L["No raids tracked yet. A raid is logged when your group enters one."])
        for i = 1, math.max(maxN, #Wd.rrRows) do
            local s = i <= maxN and list[i] and list[i].data
            local r = Wd.rrRows[i]
            if s and not r then
                r = { d = H.T(Wd.rr, 17, K.CREAM), n = H.T(Wd.rr, 17, K.CREAM), b = H.T(Wd.rr, 17, K.CREAM, nil, "CENTER"), a = H.T(Wd.rr, 17, K.CREAM, nil, "CENTER"),
                    line = Wd.rr:CreateTexture(nil, "ARTWORK") }
                r.line:SetColorTexture(0.75, 0.58, 0.32, 0.18); r.line:SetHeight(1)
                Wd.rrRows[i] = r
            end
            if r then
                for _, x in pairs(r) do x:SetShown(s and true or false) end
                if s then
                    local y = 108 + (i - 1) * 40
                    local players, kills, seen, tries = 0, 0, {}, 0
                    for _ in pairs(s.players or {}) do players = players + 1 end
                    for _, e in ipairs(s.encounters or {}) do
                        if not seen[e.id or e.name] then seen[e.id or e.name] = true; tries = tries + 1 end
                        if e.success then kills = kills + 1 end
                    end
                    local size = tonumber(s.size) or 40
                    r.d:ClearAllPoints(); r.d:SetPoint("TOPLEFT", xs[1], -y); r.d:SetText(dayT(s.startTime or 0))
                    r.n:ClearAllPoints(); r.n:SetPoint("TOPLEFT", xs[2], -y); r.n:SetWidth(xs[3] - xs[2] - 50); r.n:SetText(s.name or "?")
                    r.b:ClearAllPoints(); r.b:SetPoint("TOP", Wd.rr, "TOPLEFT", xs[3], -y); r.b:SetText(tries > 0 and (kills .. "/" .. tries) or "\226\128\148")
                    r.a:ClearAllPoints(); r.a:SetPoint("TOP", Wd.rr, "TOPLEFT", xs[4], -y)
                    r.a:SetText(size > 0 and (math.min(100, math.floor(players / size * 100 + 0.5)) .. "%") or "\226\128\148")
                    r.line:ClearAllPoints(); r.line:SetPoint("TOPLEFT", 16, -(y + 28)); r.line:SetPoint("TOPRIGHT", Wd.rr, "TOPRIGHT", -16, -(y + 28))
                end
            end
        end
    end

    function H.layout()
        local total = (p:GetWidth() or 1800) - 24
        local rW = math.floor(total * 0.335)
        local lW = total - rW - 14
        local top = 10
        local Ht = (p:GetHeight() or 900) - top - 10
        -- Site Sync
        local syncH = 270
        Wd.sync:ClearAllPoints(); Wd.sync:SetPoint("TOPLEFT", 12, -top); Wd.sync:SetSize(lW, syncH)
        Wd.histT:ClearAllPoints(); Wd.histT:SetPoint("TOPLEFT", 18, -144)
        Wd.histN:ClearAllPoints(); Wd.histN:SetPoint("BOTTOMLEFT", Wd.histT, "BOTTOMRIGHT", 8, 1)
        Wd.histAll:ClearAllPoints(); Wd.histAll:SetPoint("TOPRIGHT", -18, -140)
        Wd.histNone:ClearAllPoints(); Wd.histNone:SetPoint("TOPLEFT", 18, -184)
        -- Raid Night
        local rnH = 236
        Wd.rn:ClearAllPoints(); Wd.rn:SetPoint("TOPLEFT", Wd.sync, "BOTTOMLEFT", 0, -12); Wd.rn:SetSize(lW, rnH)
        local colW = math.floor((lW - 36) / 5.2)
        for i, s in ipairs(Wd.stat) do
            local cx = 18 + colW * (i - 1) + colW / 2
            s.n:ClearAllPoints(); s.n:SetPoint("TOP", Wd.rn, "TOPLEFT", cx, -98)
            s.l:ClearAllPoints(); s.l:SetPoint("TOP", s.n, "BOTTOM", 0, -4)
            if s.sep then s.sep:ClearAllPoints(); s.sep:SetPoint("TOPLEFT", Wd.rn, "TOPLEFT", 18 + colW * (i - 1), -100) end
        end
        Wd.missSep:ClearAllPoints(); Wd.missSep:SetPoint("TOPLEFT", Wd.rn, "TOPLEFT", 18 + colW * 4, -100)
        Wd.missN:ClearAllPoints(); Wd.missN:SetPoint("TOPLEFT", Wd.rn, "TOPLEFT", 18 + colW * 4 + 24, -100)
        Wd.miss:ClearAllPoints(); Wd.miss:SetPoint("TOPLEFT", Wd.missN, "BOTTOMLEFT", 0, -6); Wd.miss:SetWidth(lW - (18 + colW * 4 + 24) - 18)
        Wd.online:ClearAllPoints(); Wd.online:SetPoint("TOPRIGHT", Wd.rn, "TOPRIGHT", -18, -70)
        local x = 18
        local need = 0
        for _, b in ipairs(Wd.actRow) do b:Fit(90); need = need + b:GetWidth() + 8 end
        local scale = math.min(1, (lW - 36) / need)
        for _, b in ipairs(Wd.actRow) do
            b:SetWidth(math.floor(b:GetWidth() * scale))
            b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", Wd.rn, "BOTTOMLEFT", x, 16)
            x = x + b:GetWidth() + 8
        end
        -- bottom row
        local botH = Ht - syncH - rnH - 24
        local half = math.floor((lW - 12) / 2)
        Wd.wg:ClearAllPoints(); Wd.wg:SetPoint("TOPLEFT", Wd.rn, "BOTTOMLEFT", 0, -12); Wd.wg:SetSize(half, botH)
        Wd.cl:ClearAllPoints(); Wd.cl:SetPoint("TOPLEFT", Wd.wg, "TOPRIGHT", 12, 0); Wd.cl:SetSize(lW - half - 12, botH)
        local colX = math.floor(half * 0.50)
        for i, cb in ipairs(Wd.share) do
            local col = (i <= 3) and 0 or 1
            local row = (i <= 3) and (i - 1) or (i - 4)
            cb:ClearAllPoints(); cb:SetPoint("TOPLEFT", Wd.wg, "TOPLEFT", 18 + col * colX, -(56 + row * 28))
        end
        Wd.koT:ClearAllPoints(); Wd.koT:SetPoint("TOPLEFT", 18, -146)
        Wd.hidden:ClearAllPoints(); Wd.hidden:SetPoint("LEFT", Wd.koT, "RIGHT", 14, -1)
        Wd.hideL:ClearAllPoints(); Wd.hideL:SetPoint("TOPLEFT", 18, -186)
        Wd.hideB:ClearAllPoints(); Wd.hideB:SetPoint("TOPRIGHT", Wd.wg, "TOPRIGHT", -18, -178)
        Wd.hideBox:ClearAllPoints(); Wd.hideBox:SetPoint("LEFT", Wd.hideL, "RIGHT", 10, 0); Wd.hideBox:SetPoint("RIGHT", Wd.hideB, "LEFT", -10, 0)
        local clW = lW - half - 12
        for i, cb in ipairs(Wd.checks) do
            local col = (i <= 3) and 0 or 1
            local row = (i <= 3) and (i - 1) or (i - 4)
            cb:ClearAllPoints(); cb:SetPoint("TOPLEFT", Wd.cl, "TOPLEFT", 18 + col * math.floor(clW * 0.48), -(56 + row * 30))
        end
        -- right
        local rx = 12 + lW + 14
        local rpH = math.floor(Ht * 0.56)
        Wd.rp:ClearAllPoints(); Wd.rp:SetPoint("TOPLEFT", p, "TOPLEFT", rx, -top); Wd.rp:SetSize(rW, rpH)
        Wd.rr:ClearAllPoints(); Wd.rr:SetPoint("TOPLEFT", Wd.rp, "BOTTOMLEFT", 0, -12); Wd.rr:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)
    end

    function H.Draw()
        if not p:IsVisible() then return end
        for _, fn in ipairs({ H.layout, H.paintSync, H.paintRaid, H.paintLists, H.paintRoster, H.paintRaids }) do
            local ok, err = pcall(fn)
            if not ok and not H.warned then H.warned = true; GuildOS:Print("Web tab: " .. tostring(err)) end
        end
    end
    GuildOS.WebPanelRefresh = function() H.Draw() end
    p:SetScript("OnShow", function() H.Draw(); C_Timer.After(0.05, H.Draw) end)
    p:SetScript("OnSizeChanged", function() H.Draw() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(p, function() H.Draw() end) end
    local since = 0
    p:SetScript("OnUpdate", function(_, el) since = since + el; if since >= 5 then since = 0; H.Draw() end end)
    function p:Refresh() H.Draw() end
    function p:Relayout() H.Draw() end
    C_Timer.After(0.05, H.Draw)
    return p
end

----------------------------------------------------------------------
-- Wrap the panel's builder
----------------------------------------------------------------------
do
    local original = GuildOS.CreateWebPanel
    function GuildOS:CreateWebPanel(parent, win)
        if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.SetSerif then
            local ok, res = pcall(buildWebArt, parent, win)
            if ok then return res end
            GuildOS:Print("Web tab art could not start: " .. tostring(res))
        end
        local panel = original(self, parent, win)
        local ok, err = pcall(WE.Build, panel, parent)
        if not ok then GuildOS:Print("Web tab extras could not start: " .. tostring(err)) end
        return panel
    end
end
