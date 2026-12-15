----------------------------------------------------------------------
-- Guild OS - Now (agora; issue #14)
-- The first tab, and what the hub used to be: a live column that answers
-- when the next raid is, what needs this player and what just happened.
-- Every row opens the screen that owns it. Laid out as the approved sketch
-- (#377): the column's sections have no box and a 1px rule between them,
-- the countdown is big in Mono, and the home cards (UI/Dashboard.lua) are
-- a grid of equal cards beside the column, or under it once the tab is
-- narrow. The data half is frame-free, so tools/window-shell.lua tests it;
-- tools/dashboard-layout.lua checks the layout in both styles.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local Agora = {}
UI.Agora = Agora

local WHITE         = "Interface\\Buttons\\WHITE8x8"
-- The sketch's grid (Main.dc.html): a 12px gutter, UI.GAP once the window is under 620px.
local GUTTER        = 12
local NARROW_W      = 604        -- a 620px window's content, inside its 8px padding
local SIDE_MIN      = 780        -- from this content width the cards sit beside the column (UI.LADDER "wide")
local LINE_GAP      = 6          -- between the next raid's lines
local SECTION_GAP   = 16         -- from a section's last line down to the next one's rule
local RULE_GAP      = 12         -- CreateSectionTitle draws the rule this far over a title
local TITLE_GAP     = 4          -- under a section title, before its rows
local ROW_H         = 24         -- a list row, as a table row (Componentes.dc.html)
local MARK          = 6
local TIME_W        = 44
local ARROW_W       = 10
local STACKED_FEED  = 5          -- activity rows while the cards follow the column down
local RECENT        = 48 * 3600  -- how far back the activity goes
local ANSWER_WITHIN = 7 * 86400  -- a raid this close asks for an answer
local MAX_NEEDS     = 5
local MAX_FEED      = 12
local UPCOMING_SHOWN = 2         -- two, each with your answer (three left Activity only two rows)

-- 6: Promote next: the Ready-for-Outlaw candidates one at a time. The game lets only its own guild panel change a
-- rank, so this opens that panel on the next one and adds them to the promotion wave; one click per Outlaw.
-- The guild's week in one line: who joined this week and the bank goal. nil when there is nothing to say.
function Agora:GuildLine()
    local parts = {}
    local joined, seenJ = 0, {}
    for _, e in ipairs((GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events) or {}) do
        local k = tostring(e.target or ""):lower()
        if e.action == "join" and not seenJ[k] and (tonumber(e.timestamp) or 0) >= ((GetServerTime and GetServerTime()) or time()) - 7 * 86400 then
            seenJ[k] = true; joined = joined + 1
        end
    end
    if joined > 0 then parts[#parts + 1] = string.format("|cffece3cf+%d|r signed the Ledger this week", joined) end
    local E = GuildOS.EKO
    local g = E and E.BankGoal and E:BankGoal()
    if g then
        local money = E.BankMoney and E:BankMoney()
        local goal = (tonumber(g.gold) or 0) * 10000
        parts[#parts + 1] = money and goal > 0 and string.format("%s %d%%", g.name or "Bank goal", math.min(100, math.floor(100 * money / goal)))
            or (g.name or "Bank goal") .. ": open the bank once to read it"
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "   \194\183   ")
end

-- You, in one line: Notoriety, your next bounty, your raffle chance.
function Agora:YouLine()
    local E = GuildOS.EKO
    if not E then return nil end
    local me = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player")
    local main = (E.MainOf and E:MainOf(me)) or me
    local parts = {}
    if E.Notoriety and E.NotorietyLevel then
        local ok, score = pcall(E.Notoriety, E, main, UnitLevel("player") or 0)
        if ok and score then parts[#parts + 1] = "|cfffacc6bYou|r  Notoriety " .. score end
    end
    local bt = E.Bounties and E:Bounties()
    if bt and E.ParseBounties then
        local mine = (E.MyBoardClears and select(2, pcall(E.MyBoardClears, E, main))) or {}
        if type(mine) ~= "table" then mine = {} end
        local lv = UnitLevel("player") or 0
        for _, b in ipairs(E:ParseBounties(bt.text)) do
            local key = tostring(b.name):lower():gsub("^the%s+", ""):gsub("%s*%b()%s*$", ""):gsub("[^%w]", "")
            local done = false
            for k in pairs(mine) do if k == key or k:find(key, 1, true) or key:find(k, 1, true) then done = true break end end
            local lo, hi = tostring((E.BountyLevels and E:BountyLevels(b.name)) or ""):match("^(%d+)%-(%d+)$")
            if not done and lo and lv >= tonumber(lo) - 2 and lv <= tonumber(hi) + 5 then parts[#parts + 1] = "next: " .. b.name; break end
        end
    end
    -- The Gazette's live Breaking News.
    do
        local BU = GuildOS.Newsroom and GuildOS.Newsroom.BlocksUI
        local ok, line = pcall(function() return BU and BU.NowLine() end)
        if ok and line then parts[#parts + 1] = line end
    end
    -- A new Gazette this member has not read.
    local NR = GuildOS.Newsroom
    if NR and NR.DB then
        local d = NR:DB()
        local wk = NR.WeekKey and NR.WeekKey()
        if d and wk and d.issues[wk] and not (d.reads[wk] and d.reads[wk][NR.key(me)]) then
            parts[#parts + 1] = "|cfffacc6bNew Gazette! Read it on the Newsroom tab|r"
        end
    end
    -- A Recruit with no Mentor: one is a click away.
    local MS = GuildOS.Mentorship
    local mrec = E.Roster and E:Roster()[me]
    if MS and mrec and mrec.rank == "Recruit" and not MS:ActivePairOf(me) and not MS:MyRequest() then
        parts[#parts + 1] = "|cff8fd07aNew? Ask for a Mentor (Mentorship tab)|r"
    end
    if E.IsLeadershipName and E:IsLeadershipName(main) then
        -- Leadership isn't in the draw: nothing to say here.
    elseif E.WeekTickets then
        local t = E:WeekTickets()[main]
        parts[#parts + 1] = t and string.format("%d raffle entr%s", t.n, t.n == 1 and "y" or "ies") or "no raffle entries yet"
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "  \194\183  ")
end

local function promoteNext()
    local E = GuildOS.EKO
    if not (E and E.Candidates and E.DB) then return end
    local ok, list = pcall(E.Candidates, E)
    local db = E:DB()
    local r0 = db and db.ready
    local inWave = {}
    for _, n in ipairs((r0 and r0.wave) or {}) do inWave[n] = true end
    local left = {}
    for _, c in ipairs(ok and list or {}) do if c.m and c.m.name and not inWave[c.m.name] then left[#left + 1] = c end end
    if #left == 0 then GuildOS:Print("Nobody left to promote: everyone ready is in this wave. Copy the announcement on Ready for Review.") return end
    local c = left[1]
    if r0 and r0.wave then table.insert(r0.wave, c.m.name) end
    GuildOS:Print(string.format("Promote next (%d left): |cffffd100%s|r (+%d levels, %d days). The guild panel opens on them: set their rank to Outlaw there, then click Promote next again.",
        #left, c.m.name, c.gained or 0, c.days or 0))
    if GuildOS.GuildManager and GuildOS.GuildManager.OpenNativeGuild then GuildOS.GuildManager:OpenNativeGuild(c.m.full or c.m.name) end
end
local RAFFLE_SHOWN   = 4         -- the summary line and the top three, EKO builds only
local LOADING_BARS  = { 180, 130, 160 }
local DASH          = "\226\128\148"
local DOT           = " \194\183 "

local function now() return (GetServerTime and GetServerTime()) or time() end
local function allowed(id) return UI:IsFeatureAllowed(UI:GetFeature(id)) end

----------------------------------------------------------------------
-- Data
----------------------------------------------------------------------

-- In a guild, but the roster has not arrived: counts would read zero.
function Agora:RosterLoading()
    return IsInGuild() and (GetNumGuildMembers() or 0) == 0
end

function Agora:OnlineCount()
    local n = 0
    for i = 1, GetNumGuildMembers() or 0 do
        local _, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
        if isOnline then n = n + 1 end
    end
    return n
end

-- The newest time any member's data arrived over sync, or nil.
function Agora:LastSync()
    local newest
    for _, m in pairs((GuildOS.db and GuildOS.db.members) or {}) do
        local t = type(m) == "table" and m.lastSync
        if t and (not newest or t > newest) then newest = t end
    end
    return newest
end

-- The next raid still to start. Events made before kinds existed are raids.
function Agora:NextRaid()
    local cal = GuildOS.Calendar
    -- Its saved table exists only once Calendar has started.
    if not (cal and cal.GetUpcoming and GuildOS.db and GuildOS.db.calendar) then return nil end
    local t = now()
    for _, e in ipairs(cal:GetUpcoming(false)) do
        if (e.kind == nil or e.kind == "RAID") and (e.when or 0) > t then return e end
    end
    return nil
end

-- "4:12:38" under a day, "2d 4h" from a day out.
function Agora.Clock(dt)
    if dt <= 0 then return L["now"] end
    local d = math.floor(dt / 86400)
    if d > 0 then return string.format("%dd %dh", d, math.floor((dt % 86400) / 3600)) end
    return string.format("%d:%02d:%02d", math.floor(dt / 3600), math.floor((dt % 3600) / 60), math.floor(dt % 60))
end

-- "4h12" for the bar.
function Agora.Short(dt)
    if dt <= 0 then return L["now"] end
    local d = math.floor(dt / 86400)
    local h = math.floor((dt % 86400) / 3600)
    local m = math.floor((dt % 3600) / 60)
    if d > 0 then return string.format("%dd%dh", d, h) end
    if h > 0 then return string.format("%dh%02d", h, m) end
    return string.format("%dm", math.max(1, m))
end

-- What needs this player, urgent first: { text, urgent, id, sub, filter } each. Only
-- items whose screen this player can open, so every row is a way in.
function Agora:NeedsMe()
    local urgent, normal = {}, {}
    local function add(list, text, id, sub, filter)
        if allowed(id) then
            list[#list + 1] = { text = text, urgent = list == urgent, id = id, sub = sub, filter = filter }
        end
    end

    local cal, raid = GuildOS.Calendar, self:NextRaid()
    -- A raid planned on the site is answered there: asked here, nobody could ever clear it (#146).
    local inGame = raid and not (cal.IsWebEvent and cal:IsWebEvent(raid))
    if inGame and cal.MyRsvp and not cal:MyRsvp(raid) and raid.when - now() <= ANSWER_WITHIN then
        local title = raid.title or "?"   -- a member's or the site's text (#377)
        add(urgent, string.format(L["You have not answered: %s"],
            GuildOS.SanitizeUserText and GuildOS:SanitizeUserText(title) or title), "guild", "calendar", raid.when)
    end

    if GuildOS:IsOfficer() then
        local tt = GuildOS.TrialTracker
        -- The trials ready to review, the count the login line and the digest give (#249).
        if tt and tt.CountReady then
            local n = tt:CountReady()
            if n > 0 then
                -- The reference's wording: "Trials ready to review", the count at the right.
                add(urgent, n == 1 and "1 trial ready to review" or string.format("%d trials ready to review", n), "trials")
            end
        end

        local gm = GuildOS.GuildManager
        if gm and gm.GetInactiveMembers then
            local days = gm.DEFAULT_INACTIVE_DAYS or 30
            local n = #gm:GetInactiveMembers(days)
            if n > 0 then add(normal, string.format(L["%d inactive over %dd"], n, days), "management", "tk:inactive") end
        end
        -- EKO patch: the Suggestions page's to-dos (UI/EKO.lua), in place of raid-attendance promotions.
        local eko = GuildOS.EKO and GuildOS.EKO.SuggestCached and GuildOS.EKO:SuggestCached()
        if eko then
            if (eko.joinOpen or 0) > 0 then add(urgent, string.format("%d open join request(s)", eko.joinOpen), "management", "suggest") end
            local soon = #(eko.soon or {}) - (eko.ready or 0)
            -- Trials about to run out are the most urgent thing here: they go to the top.
            if soon > 0 then
                add(urgent, string.format("%d trial(s) ending in the next %d days", soon, GuildOS.EKO.SOON_DAYS), "management", "suggest")
                local last = table.remove(urgent)
                if last then table.insert(urgent, 1, last) end
            end
            if #(eko.candidates or {}) > 0 then add(normal, string.format("%d Recruit(s) ready for Outlaw", #eko.candidates), "management", "ready") end
            if #(eko.leadersAway or {}) > 0 then add(normal, string.format("%d leader(s) not seen in %d+ days", #eko.leadersAway, GuildOS.EKO.LEADER_AWAY_DAYS), "management", "suggest") end
            if #(eko.cleanup or {}) > 0 then add(normal, string.format("%d Recruit(s) to clean up", #eko.cleanup), "management", "suggest") end
        end
        if not eko and gm and gm.GetSuggestions then
            local s = gm:GetSuggestions()
            -- Promotions only: its ready trials are the ones the trials row counts.
            local n = #(s.promoteCandidates or {})
            if n > 0 then add(normal, string.format(L["%d promotions to review"], n), "management", "suggest") end
        end

        local rs = GuildOS.RecruitScanner
        if rs and rs.GetInbox then
            -- Only replies newer than the last look at the inbox are waiting: counting every one
            -- ever stored, the row never went away (issue #311).
            local readAt = tonumber(GuildOS.db and GuildOS.db.recruitScanner
                and GuildOS.db.recruitScanner.inboxReadAt) or 0
            local n = 0
            for _, e in ipairs(rs:GetInbox()) do
                if type(e) == "table" and (tonumber(e.ts) or 0) > readAt then n = n + 1 end
            end
            if n > 0 then add(normal, string.format(L["%d applicants waiting"], n), "recruitment", "scanner") end
        end
    end

    -- 1.51.28: Mentorship, for whoever can act on it.
    local MS = GuildOS.Mentorship
    if MS then
        local okA, apps = pcall(MS.OpenApplications, MS)
        if okA and MS:IsGM() and #apps > 0 then add(normal, string.format("%d Mentor application(s) waiting", #apps), "mentorship") end
        local okR, reqs = pcall(MS.OpenRequests, MS)
        local meN = UnitName("player")
        if okR and MS:IsMentor(meN) and #reqs > 0 then add(normal, string.format("%d asking for a Mentor", #reqs), "mentorship") end
    end

    for _, item in ipairs(normal) do urgent[#urgent + 1] = item end
    return urgent
end

local ROSTER_ACTION = {
    join    = "%s signed the Ledger",            -- EKO patch (lore)
    leave   = "%s rode off into the sunset",     -- EKO patch (lore)
    kick    = L["%s was removed from the guild"],
    promote = L["%s was promoted to %s"],
    demote  = L["%s was demoted to %s"],
}

-- The saved key for a short name, when exactly one member has it.
local function memberKey(short)
    if not short then return nil end
    -- A roster name can carry its realm ("Name-Realm"); the saved key is matched on the name alone.
    short = tostring(short):match("^([^-]+)") or short
    local found
    for key in pairs((GuildOS.db and GuildOS.db.members) or {}) do
        if (key:match("^([^-]+)") or key) == short then
            if found then return nil end
            found = key
        end
    end
    return found
end

-- The saved class of a short name (the sprite on a row), or nil when it is not known.
-- The live roster's class for a short name, for members the saved list does not hold yet.
local function rosterClassOf(short)
    if not short or not GetNumGuildMembers or not GetGuildRosterInfo then return nil end
    short = tostring(short):match("^([^-]+)") or short
    for i = 1, GetNumGuildMembers() or 0 do
        local name, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        if name and (name:match("^([^-]+)") or name) == short then return classFile end
    end
    return nil
end

local function classOf(short)
    local key = memberKey(short)
    local m = key and GuildOS.db and GuildOS.db.members and GuildOS.db.members[key]
    return (m and m.class) or rosterClassOf(short) or nil
end

-- The last 48 hours in the guild, newest first: { ts, text, id, sub, key }
-- each. `id` is the screen that owns the entry when this player can open
-- it, the roster otherwise; `key` names a member whose detail opens too.
function Agora:Activity(limit)
    local since, db, out = now() - RECENT, GuildOS.db or {}, {}
    -- 1.51.27: each line has a kind (members / progress / loot), a filter picks which show, and joins, leaves and
    -- removals are coloured so a kick never reads like a welcome.
    local filter = GuildOS.db and GuildOS.db.nowFeedFilter
    local COLOR = { join = "8fd07a", leave = "b9ab8e", kick = "ff8a6a", promote = "f0c040", demote = "d0a060" }
    local function add(ts, text, id, sub, key, target, who, kind, action)
        if (ts or 0) <= since then return end
        if filter and kind and filter ~= kind then return end
        if not allowed(id) then id, sub = "roster", nil end
        if action and COLOR[action] then text = "|cff" .. COLOR[action] .. text .. "|r" end
        out[#out + 1] = { ts = ts, text = text, id = id, sub = sub, key = key, target = target, who = who or target }
    end

    -- EKO patch: the same change logged twice (two officers' copies merged) shows once.
    local seenAt = {}
    for _, e in ipairs((db.rosterLog and db.rosterLog.events) or {}) do
        local fmt = ROSTER_ACTION[e.action]
        -- EKO patch: lore wording, and a farewell line of its own for each leaver.
        local EKO = GuildOS.EKO
        if fmt and EKO then
            if e.action == "leave" and EKO.FarewellFormat then fmt = EKO:FarewellFormat(e.target or "?")
            elseif EKO.ROSTER_LORE and EKO.ROSTER_LORE[e.action] then fmt = EKO.ROSTER_LORE[e.action] end
        end
        local k = tostring(e.action) .. "|" .. tostring(e.target) .. "|" .. tostring(e.detail)
        local prev = seenAt[k]
        if fmt and prev and math.abs((e.timestamp or 0) - prev) < 1800 then fmt = nil end
        if fmt then seenAt[k] = e.timestamp or 0 end
        if fmt then
            add(e.timestamp, string.format(fmt, e.target or "?", e.detail or ""), "management", "log", nil, e.target, nil, "members", e.action)
        end
    end
    for _, e in ipairs(db.lootHistory or {}) do
        add(e.timestamp, string.format(L["%s received %s"], e.player or "?", e.itemLink or e.itemName or "?"), "loot",
            "history", e.playerKey, nil, e.player, "progress")
    end
    for _, e in ipairs((db.milestones and db.milestones.events) or {}) do
        if e.type == "ding" then
            add(e.ts, string.format(L["%s reached level %s!"], e.name or "?", e.detail or "70"), "roster", nil, e.key, nil, e.name, "progress")
        elseif e.type == "attune" then
            add(e.ts, string.format(L["%s completed a new attunement"], e.name or "?"), "roster", nil, e.key, nil, e.name, "progress")
        end
    end
    -- A session is saved when it ends, so the row is a raid that was tracked.
    for _, s in pairs((db.raidTracker and db.raidTracker.sessions) or {}) do
        add(s.endTime or s.startTime, string.format(L["Raid tracked: %s"], s.name or "?"), "raids", "sessions", nil, nil, nil, "progress")
    end

    table.sort(out, function(a, b) return a.ts > b.ts end)
    for i = #out, (limit or MAX_FEED) + 1, -1 do out[i] = nil end
    -- A name becomes a member only on the rows kept: the lookup walks every saved member.
    for _, item in ipairs(out) do
        if item.target then item.key = memberKey(item.target) end
        if not item.key and item.who then item.key = memberKey(item.who) end
        item.target = nil
    end
    return out
end

-- The 28px bar: online · time to the next raid · what needs me. Unlabelled,
-- always in that order; a dash when no raid is scheduled, gold when something
-- needs this player.
function Agora:BarText()
    local raid = self:NextRaid()
    local raidIn = raid and self.Short(raid.when - now()) or DASH
    -- Until the roster arrives, dashes rather than counts that read zero.
    if self:RosterLoading() then return DASH .. DOT .. raidIn .. DOT .. DASH end
    local pending = #self:NeedsMe()
    local p = tostring(pending)
    if pending > 0 then
        p = string.format("|cff%02x%02x%02x%d|r", math.floor(C.gold.r * 255 + 0.5),
            math.floor(C.gold.g * 255 + 0.5), math.floor(C.gold.b * 255 + 0.5), pending)
    end
    return self:OnlineCount() .. DOT .. raidIn .. DOT .. p
end

----------------------------------------------------------------------
-- The column
----------------------------------------------------------------------

-- The gutter between the column and the cards, and between the cards (Main.dc.html).
function Agora.Gutter(width)
    return (width or 0) < NARROW_W and UI.GAP or GUTTER
end

local function newText(parent, size, role, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(fs, size, role)
    fs:SetShadowOffset(0, 0)
    fs:SetTextColor(color.r, color.g, color.b)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- A single line's height, never under its font's size: the stubs and a font still loading read less.
local function lineH(fs, least)
    return math.max(least, math.ceil(fs:GetStringHeight() or 0))
end

-- A list of rows straight on the tab, no box (#377): a 1px line between rows does the separating.
local function newList(parent)
    local list = CreateFrame("Frame", nil, parent)
    list.rows = {}
    return list
end

local function stamp(ts)
    if now() - ts < 86400 then return date("%H:%M", ts) end
    return GuildOS:LocalDate("%a", ts)
end

local function acquireRow(list, i)
    local r = list.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, list)
    local rh = list.rowH or ROW_H
    r:SetHeight(rh)
    r:SetPoint("TOPLEFT", 0, (1 - i) * rh)
    r:SetPoint("TOPRIGHT", 0, (1 - i) * rh)

    r.hover = r:CreateTexture(nil, "BACKGROUND")
    r.hover:SetTexture(WHITE)
    r.hover:SetAllPoints()
    r.hover:SetVertexColor(C.panel.r, C.panel.g, C.panel.b, 1)
    r.hover:Hide()

    r.line = UI:CreateSeparator(r)
    r.line:SetPoint("BOTTOMLEFT", 0, 0)
    r.line:SetPoint("BOTTOMRIGHT", 0, 0)

    r.mark = r:CreateTexture(nil, "ARTWORK")
    r.mark:SetTexture(WHITE)
    r.mark:SetSize(MARK, MARK)
    r.mark:SetPoint("LEFT", 0, 0)

    -- An activity line's feature icon, at the left (the Outlaws art).
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize((GuildOS.Art and GuildOS.Art.Active()) and 18 or 14, (GuildOS.Art and GuildOS.Art.Active()) and 18 or 14)
    r.icon:SetPoint("LEFT", 0, 0)
    r.icon:Hide()

    -- The Outlaw rows' parts: a gold medallion behind the icon, a class sprite, a raffle place (01-05) and a count.
    r.medal = r:CreateTexture(nil, "BACKGROUND")
    r.medal:SetSize(22, 22)
    r.medal:SetPoint("LEFT", 6, 0)
    r.medal:Hide()
    -- The navy disk with a gold rim, behind the glyph (the reference's circle).
    -- Sub-level -1: the disk must sit below the glyph, which is created first on the same layer.
    r.disk = r:CreateTexture(nil, "BACKGROUND", nil, -1)
    r.disk:SetSize(22, 22)
    r.disk:SetPoint("LEFT", 6, 0)
    r.disk:Hide()
    r.cls = r:CreateTexture(nil, "OVERLAY")
    r.cls:SetSize(16, 16)
    r.cls:Hide()
    r.num = newText(r, 12, "caption", (GuildOS.Art and GuildOS.Art.Active()) and C.gold or C.text)
    r.num:SetPoint("LEFT", 2, 0)
    r.num:Hide()
    r.count = newText(r, 13, "memberName", C.text)
    r.count:SetJustifyH("RIGHT")
    r.count:Hide()

    -- On the right, as in the sketch: a row's time, or the ">" that says it opens something.
    local artRow = GuildOS.Art and GuildOS.Art.Active()
    r.time = newText(r, artRow and 11 or nil, "caption", C.label)
    r.time:SetPoint("RIGHT", 0, 0)
    r.time:SetWidth(TIME_W)
    r.time:SetJustifyH("RIGHT")
    r.arrow = newText(r, artRow and 12 or nil, "caption", C.label)
    r.arrow:SetPoint("RIGHT", 0, 0)
    r.arrow:SetText(">")

    r.text = newText(r, artRow and 13 or 12, nil, C.text)
    if artRow then
        -- The reference's row text: the light sans, counts and times too.
        GuildOS.Art.RefFont(r.text, 14)
        GuildOS.Art.RefFont(r.count, 14)
        GuildOS.Art.RefFont(r.time, 12)
    end

    -- The loading state: a static bar where the text will be.
    r.bar = r:CreateTexture(nil, "ARTWORK")
    r.bar:SetTexture(WHITE)
    r.bar:SetHeight(8)
    r.bar:SetPoint("LEFT", 0, 0)
    r.bar:SetVertexColor(C.line.r, C.line.g, C.line.b, 1)

    r:SetScript("OnEnter", function(self) if self.go then self.hover:Show() end end)
    r:SetScript("OnLeave", function(self) self.hover:Hide() end)
    r:SetScript("OnClick", function(self) if self.go then self.go() end end)
    list.rows[i] = r
    return r
end

-- The class sprite on a row, at x; false when the class is not known (the sprite table is the game's own).
local CLASS_SPRITE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes"
local function showClass(r, classFile, x)
    local coords = classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
    if not coords then return false end
    r.cls:SetTexture(CLASS_SPRITE)
    r.cls:SetTexCoord(unpack(coords))
    r.cls:ClearAllPoints()
    r.cls:SetPoint("LEFT", r, "LEFT", x, 0)
    r.cls:Show()
    return true
end

-- The custom medallion for each kind of row: its glyph drawn in white, tinted gold (red when urgent).
local GLYPH_FOR = { trials = "shield", management = "scroll", recruitment = "quill", guild = "calendar", loot = "scroll", roster = "quill" }
local GOLD_TINT, RED_TINT = { 0.90, 0.74, 0.30 }, { 0.85, 0.35, 0.30 }
-- The glyph for a need: unanswered bounties a skull, cleanups a broom, trials a person, the rest by screen.
local function needGlyph(value)
    local t = tostring(value.text):lower()
    if t:find("not answered", 1, true) then return "skull" end
    if t:find("clean up", 1, true) then return "broom" end
    if t:find("trial", 1, true) then return "person" end
    return GLYPH_FOR[value.id] or "quill"
end
local function showMedal(r, glyph, urgent)
    r.medal:SetTexture(GuildOS.Art.Tex("row_glyph_" .. (glyph or "quill")))
    local t = urgent and RED_TINT or GOLD_TINT
    r.medal:SetVertexColor(t[1], t[2], t[3], 1)
    r.medal:Show()
    r.disk:SetTexture(GuildOS.Art.Tex("row_medal_navy"))
    r.disk:SetVertexColor(urgent and 0.55 or 1, urgent and 0.25 or 1, urgent and 0.25 or 1, 1)
    r.disk:Show()
    r.icon:Hide()
end

-- Paint a row as "need", "feed", "empty" (value: the line) or "loading"
-- (value: the bar's width). Items open their screen, filtered. The last row
-- has no line under it: the next section's rule, or the tab's end, follows.
local function paintRow(r, kind, value, last)
    r.go = nil
    r.hover:Hide()
    r.mark:Hide()
    r.icon:Hide()
    r.time:Hide()
    r.arrow:Hide()
    r.bar:Hide()
    r.text:Hide()
    r.medal:Hide(); r.disk:Hide(); r.cls:Hide(); r.num:Hide(); r.count:Hide()
    r.line:SetShown(not last and not (GuildOS.Art and GuildOS.Art.Active()))
    r.text:ClearAllPoints()
    local art = GuildOS.Art and GuildOS.Art.Active()
    local shown, right = nil, 0
    if kind == "loading" then
        r.bar:SetWidth(value)
        r.bar:Show()
    elseif kind == "empty" then
        r.text:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.text:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.text:SetTextColor(C.label.r, C.label.g, C.label.b)
        r.text:SetText(value)
        r.text:Show()
    else
        if kind == "need" then
            if art then
                -- The reference row: a medallion (red when urgent), the text, its count, then the arrow.
                showMedal(r, needGlyph(value), value.urgent)
                shown = tostring(value.text)
                right = ARROW_W + 8
                local n, rest = shown:match("^(%d+)%s+(.+)$")
                if n then
                    shown = (rest:gsub("^%l", string.upper))
                    r.count:SetText(n)
                    r.count:ClearAllPoints()
                    r.count:SetPoint("RIGHT", r, "RIGHT", -(ARROW_W + 10), 0)
                    r.count:Show()
                    right = right + math.ceil(r.count:GetStringWidth() or 0) + 10
                end
                r.arrow:Show()
                r.text:SetPoint("LEFT", r, "LEFT", 36, 0)
            else
                -- The flat look keeps its own mark and text.
                r.mark:SetTexture(WHITE)
                r.mark:SetSize(MARK, MARK)
                local col = value.urgent and C.danger or C.label
                r.mark:SetVertexColor(col.r, col.g, col.b, 1)
                r.mark:Show()
                r.arrow:Show()
                r.text:SetPoint("LEFT", r, "LEFT", MARK + 8, 0)
                right = ARROW_W + 8
            end
        else
            r.time:SetText(value.label or stamp(value.ts))
            r.time:Show()
            -- Reset the time's place: an upcoming row with an arrow moves its time in beside it.
            r.time:ClearAllPoints()
            r.time:SetPoint("RIGHT", r, "RIGHT", 0, 0)
            r.time:SetWidth(TIME_W)
            if art then
                if value.num then
                    -- A raffle place (01-05), the entrant's class sprite, the name, the tickets.
                    r.num:SetText(value.num)
                    r.num:ClearAllPoints()
                    r.num:SetPoint("LEFT", r, "LEFT", 10, 0)
                    r.num:Show()
                    showClass(r, value.classFile, 34)
                    r.text:SetPoint("LEFT", r, "LEFT", 58, 0)
                else
                    -- A class sprite when the member is known, else the feature's medallion.
                    if not showClass(r, value.classFile, 7) then showMedal(r, GLYPH_FOR[value.id] or (value.sub == "calendar" and "calendar") or "quill", false) end
                    r.text:SetPoint("LEFT", r, "LEFT", 36, 0)
                    -- Activity lines (no arrow) read at the reference's smaller size.
                    if not value.arrow then if GuildOS.Art and GuildOS.Art.Active() then GuildOS.Art.RefFont(r.text, 13) else GuildOS:ApplyFont(r.text, 12, nil) end end
                end
                if value.arrow then
                    r.arrow:Show()
                    GuildOS:ApplyFont(r.time, 12, "memberName")
                    -- The reference's times read dimmer than the event title beside them.
                    local dim = C.textSoft or C.label
                    r.time:SetTextColor(dim.r, dim.g, dim.b)
                    r.time:ClearAllPoints()
                    r.time:SetPoint("RIGHT", r, "RIGHT", -(ARROW_W + 8), 0)
                    r.time:SetWidth(124)
                    right = ARROW_W + 8 + 124 + 8
                else
                    GuildOS:ApplyFont(r.time, 11, "caption")
                    right = TIME_W + 8
                    -- A raffle row's tickets are a bright gold figure, as the reference's count.
                    local tc = value.num and C.gold or (C.textDim or C.textSoft or C.label)
                    if value.num then GuildOS:ApplyFont(r.time, 13, "memberName") end
                    r.time:SetTextColor(tc.r, tc.g, tc.b)
                end
            else
                r.text:SetPoint("LEFT", r, "LEFT", 0, 0)
                right = TIME_W + 8
            end
        end
        r.text:SetPoint("RIGHT", r, "RIGHT", -right, 0)
        r.text:SetTextColor(C.text.r, C.text.g, C.text.b)
        r.text:SetText(shown or value.text)
        r.text:Show()
        r.go = function()
            UI:OpenWindow(value.id, value.sub, value.filter)
            local data = value.key and GuildOS.db and GuildOS.db.members and GuildOS.db.members[value.key]
            if data and GuildOS.ShowMemberDetail then GuildOS:ShowMemberDetail(data) end
        end
    end
    r:Show()
end

local function fill(list, rows)
    for i, row in ipairs(rows) do paintRow(acquireRow(list, i), row[1], row[2], i == #rows) end
    for i = #rows + 1, #list.rows do list.rows[i]:Hide() end
    list:SetHeight(#rows * (list.rowH or ROW_H))
end

local function place(region, y, across)
    region:ClearAllPoints()
    local inset = (GuildOS.Art and GuildOS.Art.Active() and region.__outlawInset) or 0
    local titleOffset = inset > 0 and 4 or 0
    region:SetPoint("TOPLEFT", inset, -(y + titleOffset))
    if across then region:SetPoint("TOPRIGHT", 0, -(y + titleOffset)) end
end

function GuildOS:CreateNowPanel(panel, win)
    if GuildOS.Art and GuildOS.Art.Active() then ROW_H = 26 end
    -- One scroll area: narrow, the cards follow the column down (#377).
    local scroll, content = UI:CreateScrollFrame(panel, "GuildOSNowScroll")
    scroll:SetAllPoints(panel)
    UI:BindScrollChildWidth(scroll, content)
    panel.scroll, panel.content = scroll, content

    local column = CreateFrame("Frame", nil, content)
    column:SetPoint("TOPLEFT", 0, 0)
    panel.column = column

    -- Guild identity (the brief's "Your Guild"): the crest, the name and the creed, compact, above the column.
    local OUT = GuildOS.Style.OUTLAW
    local idCrest = column:CreateTexture(nil, "ARTWORK")
    idCrest:SetSize((GuildOS.Art and GuildOS.Art.Active()) and 84 or 40, (GuildOS.Art and GuildOS.Art.Active()) and 76 or 40)
    idCrest:SetTexture((GuildOS.Art and GuildOS.Art.Active()) and "Interface\\AddOns\\OutlawOS\\Media\\header_crest.tga" or "Interface\\AddOns\\OutlawOS\\Media\\crest_master.tga")
    local idPlank = column:CreateTexture(nil, "BACKGROUND")
    idPlank:SetTexture(GuildOS.Art.Plank())
    idPlank:Hide()
    local idName = newText(column, nil, "memberName", C.text)
    local idCreed = newText(column, nil, "caption", OUT.gold)
    idCreed:SetText("Free by choice, bound by bond.")
    -- The online count on the plank, with the status jewel beside it.
    local idOnline = newText(column, nil, "caption", C.text)
    local idOnlineDot = column:CreateTexture(nil, "ARTWORK")
    idOnlineDot:SetSize(10, 10)
    idOnlineDot:SetTexture(GuildOS.Art.Tex("status_ok"))
    -- The guild's line under the creed, on the outlaw theme (the mockup's Your Guild panel).
    local idTag = newText(column, nil, "caption", C.label)
    idTag:SetText("NO CROWN. NO CHAINS. NO OUTLAW LEFT BEHIND.")
    if GuildOS.Art and GuildOS.Art.Active() then
        -- The reference's name is a white serif and its creed a gold serif (the game's own serif face).
        GuildOS.Art.SetSerif(idName, 22, "", "serif")
        GuildOS.Art.SetSerif(idCreed, 16, "", "italic")
        idName:SetTextColor(0.96, 0.94, 0.90)
        GuildOS:ApplyFont(idOnline, 12, "caption")
        GuildOS:ApplyFont(idTag, 11, "caption")
    end
    local idHeading = newText(column, nil, "sectionTitle", C.gold)
    idHeading:SetText("YOUR GUILD")
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SectionTitle then
        GuildOS.Art.SectionTitle(idHeading, "medal_guild", "icon_home")
    end
    idHeading:Hide()
    local idDivider = column:CreateTexture(nil, "ARTWORK")
    idDivider:SetHeight(16)
    idDivider:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\divider.tga")
    panel.idCrest, panel.idName, panel.idCreed, panel.idDivider, panel.idPlank = idCrest, idName, idCreed, idDivider, idPlank

    local home = CreateFrame("Frame", nil, content)
    home:SetPoint("TOPLEFT", column, "TOPRIGHT", GUTTER, 0)
    panel.home = home
    -- The rule over the cards once they are under the column.
    local gridRule = UI:CreateSeparator(content)
    gridRule:Hide()
    panel.gridRule = gridRule

    local raid, tabW, width, height = nil, 0, 0, 0

    -- OutlawOS update (EKO): above the next raid while a guildmate checks in with a newer version.
    local updVersion, updNotes
    local updTitle = UI:CreateSectionTitle(column, "OutlawOS update")
    local updText = newText(column, nil, "memberName", C.text)
    local updBtn = UI:SetButtonVariant(UI:CreateButton(column, "View changelog", 40, 26), "ghost")
    updBtn:SetWidth(math.ceil(updBtn.label:GetStringWidth() or 0) + 8)
    updBtn:SetScript("OnClick", function()
        if GuildOS.EKO then GuildOS.EKO:ShowGazettePopup(updNotes, "OutlawOS " .. tostring(updVersion) .. " changelog") end
    end)
    updTitle:Hide(); updText:Hide(); updBtn:Hide()
    local updBg = column:CreateTexture(nil, "BACKGROUND", nil, 1)
    updBg:SetTexture(GuildOS.Art.Tex("parchment_tile"))
    updBg:Hide()
    local updSeal = column:CreateTexture(nil, "ARTWORK")
    updSeal:SetTexture(GuildOS.Art.Tex("wax_seal"))
    updSeal:SetSize(36, 36)
    updSeal:Hide()
    panel.updBg, panel.updSeal = updBg, updSeal

    -- Next event (any calendar event, not only raids): its name, when and who is going, the countdown, the way to the calendar.
    local raidTitle = UI:CreateSectionTitle(column, L["Next event"], true)
    raidTitle:SetPoint("TOPLEFT", 0, 0)
    local raidName = newText(column, nil, "memberName", C.text)
    local raidMeta = newText(column, nil, "caption", C.label)
    local clock = newText(column, nil, "countdown", C.text)
    -- A link, as in the sketch: the screen's one primary is the answer to the next event (Dashboard).
    local openCal = UI:SetButtonVariant(UI:CreateButton(column, L["Open calendar"], 40, 26), "ghost")
    -- Its mono label and 4px either side (the sketch's "b g"): CreateButton grows only a label that spills.
    openCal:SetWidth(math.ceil(openCal.label:GetStringWidth() or 0) + 8)
    openCal:SetScript("OnClick", function() UI:OpenWindow("guild", "calendar", raid and raid.when) end)
    panel.raidTitle, panel.raidName, panel.raidMeta = raidTitle, raidName, raidMeta
    panel.clock, panel.openCalendar = clock, openCal

    -- The Discord invite: the link as text, and a Copy button that opens it in a copy box (as Settings > Links does).
    local DISCORD_INVITE = "discord.gg/AdD9kFnQWu"
    local discordTitle = UI:CreateSectionTitle(column, L["Discord"])
    local discordLink = newText(column, nil, "memberName", C.text)
    -- In the Outlaw theme, align the invite and Copy control with the inset section title.
    -- place() applies this inset only while the Outlaw art theme is active.
    discordLink.__outlawInset = 40
    local discordCopy = UI:SetButtonVariant(UI:CreateButton(column, L["Copy"], 40, 26), "ghost")
    discordCopy.__outlawInset = 40
    discordCopy:SetWidth(math.ceil(discordCopy.label:GetStringWidth() or 0) + 8)
    discordCopy:SetScript("OnClick", function() GuildOS:ShowExportPopup(L["Discord invite"], "https://" .. DISCORD_INVITE) end)
    panel.discordTitle, panel.discordLink, panel.discordCopy = discordTitle, discordLink, discordCopy

    local needsTitle = UI:CreateSectionTitle(column, L["Needs me"])
    local needsList = newList(column)
    local needsChip = column:CreateTexture(nil, "ARTWORK")
    needsChip:SetSize(88, 24)
    needsChip:SetTexture(GuildOS.Art.Tex("count_plate_navy"))
    needsChip:Hide()
    local needsChipText = newText(column, 10, "caption", C.gold)
    if GuildOS.Art and GuildOS.Art.Active() then GuildOS.Art.RefFont(needsChipText, 12) end
    needsChipText:SetJustifyH("CENTER")
    needsChipText:SetWidth(88)
    needsChipText:Hide()
    local upTitle = UI:CreateSectionTitle(column, L["Upcoming"])
    local upList = newList(column)
    local raffleTitle = UI:CreateSectionTitle(column, L["Raffle leaders"])
    local raffleList = newList(column)
    local feedTitle = UI:CreateSectionTitle(column, L["Activity"])
    local feedList = newList(column)
    -- The reference packs the activity feed tighter than the other lists.
    if GuildOS.Art and GuildOS.Art.Active() then feedList.rowH = 21 end
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SectionTitle then
        GuildOS.Art.SectionTitle(updTitle, "medal_guild", "icon_home")
        GuildOS.Art.SectionTitle(raidTitle, "medal_upcoming", "icon_calendar")
        GuildOS.Art.SectionTitle(discordTitle, "medal_guild", "row_glyph_bubble")
        if discordTitle.artUnder then discordTitle.artUnder:SetAlpha(0) end
        GuildOS.Art.SectionTitle(needsTitle, "medal_needs", "icon_activity")
        GuildOS.Art.SectionTitle(upTitle, "medal_upcoming", "icon_calendar")
        GuildOS.Art.SectionTitle(raffleTitle, "medal_raffle", "icon_trophy")
        GuildOS.Art.SectionTitle(feedTitle, "medal_activity", "icon_activity")
    end
    panel.needsTitle, panel.needsList = needsTitle, needsList
    panel.feedTitle, panel.feedList = feedTitle, feedList

    -- The outlaw theme's column (the mockup): one ornate frame around the whole column, and inside it a
    -- rounded, gold-edged card per section (Media/lc_card, drawn as nine pieces so its corners stay round).
    local LC = { outer = nil }
    local rcards = {}
    local RC = 12
    local RCQ = RC / 64
    local RC_TC = { { 0, RCQ, 0, RCQ }, { RCQ, 1 - RCQ, 0, RCQ }, { 1 - RCQ, 1, 0, RCQ },
        { 0, RCQ, RCQ, 1 - RCQ }, { RCQ, 1 - RCQ, RCQ, 1 - RCQ }, { 1 - RCQ, 1, RCQ, 1 - RCQ },
        { 0, RCQ, 1 - RCQ, 1 }, { RCQ, 1 - RCQ, 1 - RCQ, 1 }, { 1 - RCQ, 1, 1 - RCQ, 1 } }
    function LC.box(key, t, b, on)
        local c = rcards[key]
        if not on or not LC.outer then if c then for _, tx in ipairs(c) do tx:Hide() end end return end
        if not c then
            c = {}
            for k = 1, 9 do
                local tx = LC.outer:CreateTexture(nil, "ARTWORK", nil, 1)
                tx:SetTexture(GuildOS.Art.Tex("lc_card")); tx:SetTexCoord(RC_TC[k][1], RC_TC[k][2], RC_TC[k][3], RC_TC[k][4])
                c[k] = tx
            end
            rcards[key] = c
        end
        local L, R = -14, 8
        for _, tx in ipairs(c) do tx:ClearAllPoints() end
        c[1]:SetSize(RC, RC); c[1]:SetPoint("TOPLEFT", column, "TOPLEFT", L, -t)
        c[3]:SetSize(RC, RC); c[3]:SetPoint("TOPRIGHT", column, "TOPRIGHT", R, -t)
        c[7]:SetSize(RC, RC); c[7]:SetPoint("BOTTOMLEFT", column, "TOPLEFT", L, -b)
        c[9]:SetSize(RC, RC); c[9]:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", R, -b)
        c[2]:SetPoint("TOPLEFT", c[1], "TOPRIGHT"); c[2]:SetPoint("BOTTOMRIGHT", c[3], "BOTTOMLEFT")
        c[8]:SetPoint("TOPLEFT", c[7], "TOPRIGHT"); c[8]:SetPoint("BOTTOMRIGHT", c[9], "BOTTOMLEFT")
        c[4]:SetPoint("TOPLEFT", c[1], "BOTTOMLEFT"); c[4]:SetPoint("BOTTOMRIGHT", c[7], "TOPRIGHT")
        c[6]:SetPoint("TOPLEFT", c[3], "BOTTOMLEFT"); c[6]:SetPoint("BOTTOMRIGHT", c[9], "TOPRIGHT")
        c[5]:SetPoint("TOPLEFT", c[1], "BOTTOMRIGHT"); c[5]:SetPoint("BOTTOMRIGHT", c[9], "TOPLEFT")
        for _, tx in ipairs(c) do tx:Show() end
    end

    local function tickClock()
        clock:SetText(raid and Agora.Clock(raid.when - now()) or DASH)
    end

    -- Data is fetched on show, on the ticker and on roster events. A resize
    -- only repaints what was fetched: officer work walks the whole roster.
    local needs, feed, loading = {}, {}, false

    -- The identity band and the update notice, laid out in their own functions so the paint pass
    -- stays under Lua's upvalue limit. Each returns the y it leaves off at.
    local function layoutIdentity(y, art)
        local showId = GuildOS.EKO ~= nil
        idPlank:Hide() -- Art.Panel supplies the correctly sized title plank and navy surface.
        idCrest:SetShown(showId); idName:SetShown(showId); idCreed:SetShown(showId)
        -- The reference's Your Guild card has no online count and no ornament divider.
        idOnline:SetShown(showId and not art); idOnlineDot:SetShown(false); idTag:SetShown(showId and art)
        idDivider:SetShown(showId and not art)
        idHeading:SetShown(showId and art)
        if panel.discordBox then
            local bx = panel.discordBox
            for _, t in ipairs({ bx.fill, bx[1], bx[2], bx[3], bx[4] }) do t:Hide() end
        end
        if showId then
            idName:SetText((GetGuildInfo and GetGuildInfo("player")) or "Eastern Kingdoms Outlaws")
            local bandH = art and 180 or 40
            if art then
                -- Positions match the reference "Your Guild" card: heading, crest and name line, creed, the
                -- tagline, a gold divider, then Discord with its link and Copy on the right.
                idHeading:ClearAllPoints(); idHeading:SetPoint("TOPLEFT", 36, -(y + 17))
                -- Sized to the reference shield: its foot just reaches the divider and clears the Discord ring.
                idCrest:SetSize(74, 80)
                idCrest:ClearAllPoints(); idCrest:SetPoint("TOPLEFT", 14, -(y + 40))
                idName:ClearAllPoints(); idName:SetPoint("TOPLEFT", 100, -(y + 48))
                idCreed:ClearAllPoints(); idCreed:SetPoint("TOPLEFT", 100, -(y + 74))
                idTag:ClearAllPoints(); idTag:SetPoint("TOPLEFT", 100, -(y + 96))
                idDivider:ClearAllPoints()
                idDivider:SetPoint("TOPLEFT", 30, -(y + 98))
                idDivider:SetPoint("TOPRIGHT", column, "TOPRIGHT", -6, -(y + 98))

                -- The Discord row sits in a gold-edged navy button, as the reference's invite link does.
                if not panel.discordBox then
                    local bx = {}
                    local fill = column:CreateTexture(nil, "BACKGROUND")
                    fill:SetTexture("Interface\\Buttons\\WHITE8X8")
                    fill:SetVertexColor(0.02, 0.05, 0.10, 0.85)
                    bx.fill = fill
                    for k = 1, 4 do
                        local e = column:CreateTexture(nil, "ARTWORK")
                        e:SetTexture("Interface\\Buttons\\WHITE8X8")
                        e:SetVertexColor(OUT.gold.r, OUT.gold.g, OUT.gold.b, 0.8)
                        bx[k] = e
                    end
                    panel.discordBox = bx
                end
                do
                    -- The reference's Discord row runs nearly the card's whole width, just inside its frame.
                    local bx, top, bottom, ins = panel.discordBox, y + 124, y + 172, 12
                    bx.fill:ClearAllPoints(); bx.fill:SetPoint("TOPLEFT", column, "TOPLEFT", ins, -top)
                    bx.fill:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", -ins, -bottom)
                    bx[1]:ClearAllPoints(); bx[1]:SetPoint("TOPLEFT", column, "TOPLEFT", ins, -top); bx[1]:SetPoint("TOPRIGHT", column, "TOPRIGHT", -ins, -top); bx[1]:SetHeight(1)
                    bx[2]:ClearAllPoints(); bx[2]:SetPoint("BOTTOMLEFT", column, "TOPLEFT", ins, -bottom); bx[2]:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", -ins, -bottom); bx[2]:SetHeight(1)
                    bx[3]:ClearAllPoints(); bx[3]:SetPoint("TOPLEFT", column, "TOPLEFT", ins, -top); bx[3]:SetPoint("BOTTOMLEFT", column, "TOPLEFT", ins, -bottom); bx[3]:SetWidth(1)
                    bx[4]:ClearAllPoints(); bx[4]:SetPoint("TOPRIGHT", column, "TOPRIGHT", -ins, -top); bx[4]:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", -ins, -bottom); bx[4]:SetWidth(1)
                    for _, t in ipairs({ bx.fill, bx[1], bx[2], bx[3], bx[4] }) do t:Hide() end
                end
                LC.box("id", y + 36, y + 116, true)
                LC.box("dc", y + 122, y + 174, true)
                -- The approved composition keeps Discord inside the Your Guild panel.
                -- Preserve the existing copy action; only move its controls into this identity block.
                discordTitle:SetShown(true); discordLink:SetShown(true); discordCopy:SetShown(true)
                -- The Discord logo leads the row, as in the reference; the title and invite sit beside it.
                if not panel.discordLogo then
                    panel.discordLogo = column:CreateTexture(nil, "OVERLAY")
                    panel.discordLogo:SetTexture(GuildOS.Art.Tex("discord_logo"))
                    panel.discordLogo:SetSize(16, 16)
                end
                -- The logo on a Discord-blue rounded badge, as in the reference.
                if not panel.discordBadge then
                    local bd = column:CreateTexture(nil, "ARTWORK")
                    bd:SetTexture("Interface\\Buttons\\WHITE8X8")
                    bd:SetVertexColor(0.345, 0.396, 0.949, 1)
                    bd:SetSize(30, 30)
                    if bd.SetMask then pcall(bd.SetMask, bd, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
                    panel.discordBadge = bd
                end
                panel.discordBadge:ClearAllPoints(); panel.discordBadge:SetPoint("TOPLEFT", 22, -(y + 133)); panel.discordBadge:Hide()
                panel.discordLogo:SetSize(30, 30)
                panel.discordLogo:SetVertexColor(1, 1, 1)
                panel.discordLogo:ClearAllPoints()
                panel.discordLogo:SetPoint("CENTER", panel.discordBadge, "CENTER", 0, 0)
                panel.discordLogo:Show()
                -- The logo replaces the bubble medallion, which sat over it.
                if discordTitle.artMedal then discordTitle.artMedal:Hide(); discordTitle.artIcon:Hide() end
                discordTitle:ClearAllPoints()
                discordTitle:SetPoint("TOPLEFT", 62, -(y + 133))
                GuildOS.Art.RefFont(discordTitle, 11)
                discordTitle:SetTextColor(0.66, 0.69, 0.74)
                GuildOS.Art.RefFont(discordLink, 13)
                discordLink:SetTextColor(0.93, 0.91, 0.86)
                discordTitle:SetWidth(math.max(1, (column:GetWidth() or 1) - 76))
                discordLink:SetText(DISCORD_INVITE)
                discordLink:ClearAllPoints()
                discordLink:SetPoint("TOPLEFT", 62, -(y + 149))
                discordCopy:ClearAllPoints()
                discordCopy:SetSize(52, 20)
                discordCopy:SetPoint("TOPRIGHT", column, "TOPRIGHT", -18, -(y + 138))
                -- The reference's Copy: a gold label with no underline.
                if discordCopy.underline then discordCopy.underline:Hide() end
                discordCopy.baseLabelColor = { OUT.gold.r, OUT.gold.g, OUT.gold.b }
                pcall(discordCopy.label.SetFont, discordCopy.label, "Fonts\\FRIZQT__.TTF", 13, "")
                discordCopy.label:SetTextColor(OUT.gold.r, OUT.gold.g, OUT.gold.b)
                -- The reference's row ends in an external-link glyph: the same button, drawn as that icon.
                discordCopy.label:Hide()
                if not panel.discordCopyIcon then
                    local ic = discordCopy:CreateTexture(nil, "OVERLAY")
                    ic:SetTexture(GuildOS.Art.Tex("link_gold"))
                    ic:SetSize(14, 14)
                    ic:SetPoint("CENTER", discordCopy, "CENTER", 0, 0)
                    panel.discordCopyIcon = ic
                end
                panel.discordCopyIcon:Show()
                discordLink:SetPoint("RIGHT", discordCopy, "LEFT", -8, 0)
            else
                LC.box("id", 0, 0, false); LC.box("dc", 0, 0, false)
                discordTitle:Hide(); discordLink:Hide(); discordCopy:Hide()
                if panel.discordLogo then panel.discordLogo:Hide() end
                if panel.discordBadge then panel.discordBadge:Hide() end
                if discordTitle.artMedal then discordTitle.artMedal:Hide(); discordTitle.artIcon:Hide() end
                if panel.discordCopyIcon then panel.discordCopyIcon:Hide() end
                discordCopy.label:Show()
                idCrest:SetSize(40, 40)
                idCrest:ClearAllPoints(); idCrest:SetPoint("TOPLEFT", 0, -y)
                idName:ClearAllPoints(); idName:SetPoint("TOPLEFT", 48, -(y + 2))
                idCreed:ClearAllPoints(); idCreed:SetPoint("TOPLEFT", 48, -(y + 18))
            end
            local count = Agora:RosterLoading() and "-" or tostring(Agora:OnlineCount())
            idOnline:SetText(count .. " online")
            -- On the outlaw theme the count sits under the header rule, right-aligned, clear of the Discord row.
            idOnline:ClearAllPoints(); idOnline:SetPoint("TOPRIGHT", column, "TOPRIGHT", art and -30 or -6, -(y + (art and 103 or 18)))
            idOnlineDot:ClearAllPoints(); idOnlineDot:SetPoint("RIGHT", idOnline, "LEFT", -4, 0)
            if art then
                -- The divider is part of the compact identity composition on other themes only.
                y = y + bandH + SECTION_GAP
            else
                y = y + bandH + LINE_GAP
                idDivider:ClearAllPoints(); idDivider:SetPoint("TOPLEFT", 0, -y); idDivider:SetPoint("TOPRIGHT", 0, -y)
                y = y + 16 + SECTION_GAP
            end
        end
        return y
    end

    local function layoutUpdate(y, art)
        local showUpd = updVersion ~= nil and not art   -- on the outlaw theme the update is its own card
        updTitle:SetShown(showUpd); updText:SetShown(showUpd); updBtn:SetShown(showUpd)
        if updTitle.artMedal then updTitle.artMedal:SetShown(showUpd); updTitle.artIcon:SetShown(showUpd) end
        updBg:SetShown(showUpd and art); updSeal:SetShown(showUpd and art)
        if showUpd then
            -- On parchment the notice's text takes the ink colour; the flat look keeps its own.
            local ink = art and GuildOS.Style.OUTLAW.leather or C.text
            updTitle:SetTextColor(ink.r, ink.g, ink.b)
            updText:SetTextColor(ink.r, ink.g, ink.b)
            local top = y
            y = y + 8
            place(updTitle, y)
            y = y + lineH(updTitle, 14) + TITLE_GAP
            local mine = GuildOS.EKO and GuildOS.EKO.PATCH_VERSION or "?"
            updText:SetText(string.format("OutlawOS %s is out. You have %s.", tostring(updVersion), tostring(mine)))
            place(updText, y, true)
            y = y + lineH(updText, 12) + LINE_GAP
            place(updBtn, y)
            local bottom = y + updBtn:GetHeight() + 8
            if art then
                updBg:ClearAllPoints()
                updBg:SetPoint("TOPLEFT", column, "TOPLEFT", -8, -top)
                updBg:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", 8, -bottom)
                updSeal:ClearAllPoints()
                updSeal:SetPoint("TOPRIGHT", column, "TOPRIGHT", -6, -(top + 6))
            end
            y = bottom + SECTION_GAP + RULE_GAP
        end
        return y
    end

    -- The outlaw theme's left-column sections: one framed panel per block, drawn behind the column.
    local PANEL_PAD = 10
    local boxes = {}
    local function box(i, t, b, on)
        local f = boxes[i]
        if not on then if f then f:Hide() end return end
        if not f then
            f = CreateFrame("Frame", nil, content)
            f:SetFrameLevel(math.max(1, column:GetFrameLevel() - 1))   -- behind the column's text
            GuildOS.Art.Panel(f)
            boxes[i] = f
            if GuildOS.NowFestive then GuildOS.NowFestive:Register(f, "panel") end
        end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", column, "TOPLEFT", -PANEL_PAD, -t)
        f:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", PANEL_PAD, -b)
        f:Show()
    end

    local function paint()
        if width < 1 then return end
        -- Both read the tab's own width, as the ladder does: the scroll child is a gutter narrower.
        local g = Agora.Gutter(tabW)
        local side = tabW >= SIDE_MIN
        -- Beside the cards the column is one of three equal columns: span 4 of 12 (Agora.dc.html).
        -- The outlaw layout's left column is a quarter of the width (the mockup); the cards take the rest.
        local colW = side and (GuildOS.Art.Active() and math.floor(width * 0.25) or math.floor((width - 2 * g) / 3)) or width
        -- The outlaw theme's column sits inside its framed panels. The left inset (30px) lets a section
        -- title clear the panel's 36px corner ornament; the right (6px) keeps the total at 36px narrower,
        -- so the 25/38/37 split still holds. The cards' gap is unchanged: they start at the same x.
        local onArt = GuildOS.Art.Active()
        local padL = onArt and 30 or 0
        local padR = onArt and 18 or 0
        column:SetWidth(colW - padL - padR)
        column:ClearAllPoints(); column:SetPoint("TOPLEFT", padL, 0)
        -- The outlaw theme has no separator rules: each section's panel plank and frame divide them.
        -- The rules are shown again on the other themes. (Set here, at paint, when the theme is known.)
        for _, t in ipairs({ updTitle, raidTitle, discordTitle, needsTitle, upTitle, raffleTitle, feedTitle }) do
            if t and t.rule then t.rule:SetShown(not onArt) end
        end

        local y = 0
        local art = GuildOS.Art.Active()
        y = layoutIdentity(y, art)
        if art and not LC.outer then
            local outer = CreateFrame("Frame", nil, content)
            outer:SetFrameLevel(math.max(1, column:GetFrameLevel() - 1))
            GuildOS.Art.Panel(outer)
            LC.outer = outer
            if GuildOS.NowFestive then GuildOS.NowFestive:Register(outer, "guild") end
            y = layoutIdentity(0, art)   -- now with its cards
        end
        y = layoutUpdate(y, art)
        -- Under Your Guild (the gap the reference left): the guild's week and the bank goal, then yours.
        do
            local E = GuildOS.EKO
            if art and E then
                if not panel.extraLines then
                    panel.extraLines = { newText(column, 12, "caption", C.label), newText(column, 12, "caption", C.label) }
                    for _, fs in ipairs(panel.extraLines) do if GuildOS.Art.RefFont then GuildOS.Art.RefFont(fs, 13) end end
                end
                local ok1, l1 = pcall(Agora.GuildLine, Agora)
                local ok2, l2 = pcall(Agora.YouLine, Agora)
                if not ok1 then l1 = nil end
                if not ok2 then l2 = nil end
                for i, txt in ipairs({ l1, l2 }) do
                    local fs = panel.extraLines[i]
                    fs:SetShown(txt ~= nil)
                    if txt then fs:SetText(txt); place(fs, y + 2, true); y = y + 18 end
                end
                y = y + 2
            elseif panel.extraLines then
                for _, fs in ipairs(panel.extraLines) do fs:Hide() end
            end
        end
        if not art then
            -- Other themes retain the original compact Next Event preview and calendar button.
            place(raidTitle, y)
            y = y + lineH(raidTitle, 14) + LINE_GAP
            raidName:SetShown(raid ~= nil)
            if raid then
                local comp = GuildOS.Calendar:GetComposition(raid)
                -- An event title is a member's or the site's text: no textures or links on the tab (#377).
                local title = raid.title or "?"
                raidName:SetText(GuildOS.SanitizeUserText and GuildOS:SanitizeUserText(title) or title)
                place(raidName, y, true)
                y = y + lineH(raidName, 12) + LINE_GAP
                raidMeta:SetText(GuildOS:LocalDate(L["%a %d %b, %H:%M"], raid.when) .. DOT
                    .. string.format(L["%d going"], comp.yes))
            else
                raidMeta:SetText(L["No event scheduled."])
            end
            place(raidMeta, y, true)
            y = y + lineH(raidMeta, 10) + LINE_GAP + 4
            tickClock()
            place(clock, y)
            y = y + lineH(clock, 40)
            local cal = allowed("guild")
            openCal:SetShown(cal)
            if cal then
                place(openCal, y + LINE_GAP + 2)
                y = y + LINE_GAP + 2 + openCal:GetHeight()
            end
        else
            -- The approved Outlaw layout has one prominent Next Event card in the centre column.
            -- Hide the duplicate mini-countdown here; the main card retains the same calendar route.
            raidTitle:Hide(); raidName:Hide(); raidMeta:Hide(); clock:Hide(); openCal:Hide()
            if raidTitle.artMedal then raidTitle.artMedal:Hide(); raidTitle.artIcon:Hide() end
        end

        local t2 = y
        if not art then
            discordTitle:Show(); discordLink:Show(); discordCopy:Show()
            y = y + SECTION_GAP + RULE_GAP
            place(discordTitle, y)
            y = y + lineH(discordTitle, 14) + TITLE_GAP
            discordLink:SetText(DISCORD_INVITE)
            place(discordLink, y)
            y = y + lineH(discordLink, 12) + LINE_GAP
            place(discordCopy, y)
            y = y + discordCopy:GetHeight()
        end

        local t3 = y
        y = y + SECTION_GAP + RULE_GAP + (art and 4 or 0)
        place(needsTitle, y)
        -- The pending chip: the first row's count (the trials to review, as the reference shows), else the row total.
        local total = needs[1] and tonumber(tostring(needs[1].text):match("^(%d+)")) or 0
        if total == 0 then total = #needs end
        local chipOn = art and not loading and total > 0
        needsChip:SetShown(chipOn)
        needsChipText:SetShown(chipOn)
        if chipOn then
            if not panel.needsNum then
                panel.needsNum = newText(column, 12, "caption", C.text)
                GuildOS.Art.RefFont(panel.needsNum, 12)
                panel.needsPlate = column:CreateTexture(nil, "OVERLAY")
                panel.needsPlate:SetColorTexture(0.60, 0.35, 0.10, 1)
            end
            needsChipText:SetText("pending"); needsChipText:SetTextColor(0.91, 0.76, 0.50)
            needsChipText:SetWidth(math.ceil(needsChipText:GetStringWidth() or 50) + 2)
            panel.needsNum:SetText(tostring(total)); panel.needsNum:SetTextColor(1, 0.95, 0.85)
            local nw = math.ceil(panel.needsNum:GetStringWidth() or 12) + 10
            local pw = nw + (needsChipText:GetWidth() or 50) + 16
            needsChip:SetSize(pw, 22)
            needsChip:ClearAllPoints(); needsChip:SetPoint("TOPRIGHT", column, "TOPRIGHT", -2, -(y - 2))
            panel.needsPlate:SetSize(nw, 16)
            panel.needsPlate:ClearAllPoints(); panel.needsPlate:SetPoint("LEFT", needsChip, "LEFT", 4, 0)
            panel.needsNum:ClearAllPoints(); panel.needsNum:SetPoint("CENTER", panel.needsPlate, "CENTER", 0, 0)
            needsChipText:ClearAllPoints(); needsChipText:SetPoint("LEFT", panel.needsPlate, "RIGHT", 5, 0)
            panel.needsNum:Show(); panel.needsPlate:Show()
        elseif panel.needsNum then
            panel.needsNum:Hide(); panel.needsPlate:Hide()
        end
        y = y + lineH(needsTitle, 14) + (art and 8 or TITLE_GAP)
        local rows = {}
        if loading then
            for _, bw in ipairs(LOADING_BARS) do rows[#rows + 1] = { "loading", bw } end
        else
            for i, item in ipairs(needs) do
                if i > MAX_NEEDS then break end
                rows[#rows + 1] = { "need", item }
            end
            if #rows == 0 then rows[1] = { "empty", L["All caught up"] } end
        end
        fill(needsList, rows)
        place(needsList, y, true)
        y = y + needsList:GetHeight()
        -- Officers: work the two big queues from here, one at a time.
        if not panel.queueBtns then
            local b1 = UI:CreateButton(column, "Promote next", 120, 22)
            b1:SetScript("OnClick", function() promoteNext() end)
            b1:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Promote next", 1, 0.82, 0.2)
                GameTooltip:AddLine("The next Recruit ready for Outlaw: opens the guild panel on them and adds them to this week's promotion wave. The game only lets its own panel change ranks, so it is one click there each.", 1, 1, 1, true); GameTooltip:Show() end)
            b1:SetScript("OnLeave", function() GameTooltip:Hide() end)
            local b2 = UI:CreateButton(column, "Review trials", 120, 22)
            b2:SetScript("OnClick", function() UI:OpenWindow("recruitment", "trials") end)
            panel.queueBtns = { b1, b2 }
        end
        local showQ = GuildOS:IsOfficer() and not loading
        for _, b in ipairs(panel.queueBtns) do b:SetShown(showQ) end
        if showQ then
            y = y + 6
            panel.queueBtns[1]:ClearAllPoints(); panel.queueBtns[1]:SetPoint("TOPLEFT", column, "TOPLEFT", 0, -y)
            panel.queueBtns[2]:ClearAllPoints(); panel.queueBtns[2]:SetPoint("LEFT", panel.queueBtns[1], "RIGHT", 8, 0)
            y = y + 24
        end
        LC.box(3, t3 + 8, y + 4, art)

        -- Upcoming: the next few calendar items; a row opens the calendar on that day.
        local t4 = y
        y = y + SECTION_GAP + RULE_GAP + (art and 4 or 0)
        place(upTitle, y)
        y = y + lineH(upTitle, 14) + (art and 8 or TITLE_GAP)
        rows = {}
        local upcoming = GuildOS.Calendar and GuildOS.Calendar:GetUpcoming(false) or {}
        for i, e in ipairs(upcoming) do
            if i > UPCOMING_SHOWN then break end
            local when = GuildOS:LocalDate("%a %d", e.when)
            if art then
                -- The reference's "Fri 04   6:00 PM", the clock without a leading zero.
                when = when .. "  " .. (GuildOS:LocalDate("%I:%M %p", e.when):gsub("^0", ""))
            end
            local st = GuildOS.Calendar.MyRsvp and GuildOS.Calendar:MyRsvp(e)
            st = type(st) == "table" and st.status or nil
            local mark = (st == "yes" and "  |cff66dd66going|r") or (st == "tentative" and "  |cffffbb44maybe|r") or (st == "no" and "  |cff8f8a80no|r") or "  |cffd0b070answer?|r"
            rows[#rows + 1] = { "feed", {
                text = (GuildOS.SanitizeUserText and GuildOS:SanitizeUserText(e.title or "?") or (e.title or "?")) .. mark,
                label = when, id = "guild", sub = "calendar", filter = e.when, arrow = art or nil,
            } }
        end
        if #rows == 0 then rows[1] = { "empty", L["No upcoming events scheduled."] } end
        fill(upList, rows)
        place(upList, y, true)
        y = y + upList:GetHeight()
        if art then y = y + 6 end
        LC.box(4, t4 + 8, y + 4, art)

        -- Raffle leaders (EKO): the most tickets this week; a row opens the Gilded Feather raffle.
        local eko = GuildOS.EKO
        raffleTitle:SetShown(eko ~= nil)
        raffleList:SetShown(eko ~= nil)
        if eko then
            local t5 = y
            y = y + SECTION_GAP + RULE_GAP + (art and 4 or 0)
            place(raffleTitle, y)
            y = y + lineH(raffleTitle, 14) + (art and 8 or TITLE_GAP)
            local entries = eko:ParseRaffle(eko:Raffle().text)
            table.sort(entries, function(a, b)
                if a.n ~= b.n then return a.n > b.n end
                return a.name < b.name
            end)
            rows = {}
            local tot = 0
            for _, e in ipairs(entries) do tot = tot + e.n end
            if #entries > 0 then
                rows[1] = { "feed", { text = string.format("%d entr%s  \194\183  %d Outlaw%s", tot, tot == 1 and "y" or "ies", #entries, #entries == 1 and "" or "s"),
                    label = (eko.NextDrawAt and eko.Until) and (eko.Until(eko:NextDrawAt()):gsub(" %d+h$", "")) or "", id = "guild", sub = "raffle" } }
            end
            for i, e in ipairs(entries) do
                if i > RAFFLE_SHOWN - 1 then break end
                rows[#rows + 1] = { "feed", { text = e.name, label = tostring(e.n), id = "guild", sub = "raffle",
                    num = string.format("%02d", i), classFile = classOf(e.name) } }
            end
            if #rows == 0 then rows[1] = { "empty", L["No raffle entries yet"] } end
            fill(raffleList, rows)
            place(raffleList, y, true)
            y = y + raffleList:GetHeight()
            -- The reference leaves room under the last place (05) for the panel's bottom ornament.
            if art then y = y + 8 end
            LC.box(5, t5 + 8, y + 10, art)
        end

        local t6 = y
        y = y + SECTION_GAP + RULE_GAP + (art and 4 or 0)
        place(feedTitle, y)
        local feedY = y
        y = y + lineH(feedTitle, 14) + (art and 8 or TITLE_GAP)
        -- Beside the cards, activity runs to the bottom of the tab; under them, a few rows.
        local fit = side and math.max(1, UI:ResolveRows(height - y - (art and 24 or 0), feedList.rowH or ROW_H, 0)) or STACKED_FEED
        rows = {}
        for i, item in ipairs(feed) do
            if i > math.min(fit, MAX_FEED) then break end
            local row = {}
            for k, v in pairs(item) do row[k] = v end
            local m = item.key and GuildOS.db and GuildOS.db.members and GuildOS.db.members[item.key]
            row.classFile = (m and m.class) or (item.who and classOf(item.who)) or nil
            rows[#rows + 1] = { "feed", row }
        end
        if #rows == 0 then rows[1] = { "empty", L["Nothing in the last 48 hours."] } end
        -- The filter: All, Members (joins, leaves, ranks) or Progress (levels, loot, raids).
        if not panel.feedFilterBtn then
            local fb = CreateFrame("Button", nil, column); fb:SetSize(110, 16)
            fb.t = newText(fb, 11, "caption", C.label); fb.t:SetPoint("RIGHT"); fb.t:SetJustifyH("RIGHT")
            if GuildOS.Art and GuildOS.Art.Active() then GuildOS.Art.RefFont(fb.t, 12) end
            fb:SetScript("OnClick", function()
                local cur = GuildOS.db.nowFeedFilter
                GuildOS.db.nowFeedFilter = (cur == nil and "members") or (cur == "members" and "progress") or nil
                if panel.Refresh then panel.Refresh() end
            end)
            fb:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Activity filter", 1, 0.82, 0.2)
                GameTooltip:AddLine("Click to show all, members only (joins, leaves, ranks) or progress (levels, loot, raids).", 1, 1, 1, true); GameTooltip:Show() end)
            fb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            panel.feedFilterBtn = fb
        end
        do
            local cur = GuildOS.db and GuildOS.db.nowFeedFilter
            panel.feedFilterBtn.t:SetText("Show: " .. ((cur == "members" and "Members") or (cur == "progress" and "Progress") or "All") .. "  >")
            panel.feedFilterBtn:ClearAllPoints()
            panel.feedFilterBtn:SetPoint("TOPRIGHT", column, "TOPRIGHT", -2, -feedY)
        end
        fill(feedList, rows)
        place(feedList, y, true)
        y = y + feedList:GetHeight()
        LC.box(6, t6 + 8, y + 4, art)
        column:SetHeight(y)
        local outer = LC.outer
        if outer then
            outer:ClearAllPoints()
            outer:SetPoint("TOPLEFT", column, "TOPLEFT", -26, 0)
            outer:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", 18, -(y + 16))
            outer:SetShown(art and true or false)
        end

        -- The cards: beside the column sharing the tab's height, or under it below a rule.
        home:ClearAllPoints()
        local gridW, gridY
        if side then
            home:SetPoint("TOPLEFT", column, "TOPRIGHT", g + padR, 0)
            gridW = width - colW - g
            gridRule:Hide()
        else
            gridRule:ClearAllPoints()
            gridRule:SetPoint("TOPLEFT", 0, -(y + SECTION_GAP))
            gridRule:SetPoint("TOPRIGHT", 0, -(y + SECTION_GAP))
            gridRule:Show()
            gridY = y + SECTION_GAP + RULE_GAP
            home:SetPoint("TOPLEFT", 0, -gridY)
            gridW = width
        end
        home:SetWidth(gridW)
        local gridH = home.Layout and home.Layout(gridW, side and height or nil, side, g) or 0
        home:SetHeight(math.max(1, gridH))
        content:SetHeight(math.max(1, side and math.max(height, y, gridH) or (gridY + gridH)))
    end

    local function refresh()
        local t = GuildOS.Perf:Start()
        GuildOS:SafeCall(function()
            -- each step timed on its own (1.53.00), to find which one makes the garbage
            local P = GuildOS.Perf
            local s = P:Start(); raid = Agora:NextRaid(); P:Stop("now tab: next raid", s)
            local nv, nn = nil, nil
            s = P:Start()
            if GuildOS.EKO and GuildOS.EKO.NewerRelease then nv, nn = GuildOS.EKO:NewerRelease() end
            P:Stop("now tab: newer release", s)
            updVersion, updNotes = nv, nn
            s = P:Start(); loading = Agora:RosterLoading(); P:Stop("now tab: roster loading", s)
            s = P:Start(); needs = loading and {} or Agora:NeedsMe(); P:Stop("now tab: needs me", s)
            s = P:Start(); feed = Agora:Activity(MAX_FEED); P:Stop("now tab: activity", s)
            s = P:Start(); paint(); P:Stop("now tab: paint", s)
        end)
        GuildOS.Perf:Stop("window now tab", t)
    end
    panel.Refresh = refresh

    -- The cards are built with the column: they are on the tab at every width now.
    GuildOS:SafeCall(function() GuildOS:CreateDashboardPanel(home, win) end)
    -- A card that comes or goes (the guild's setup) changes the grid's height.
    home.relayout = function() UI:Relayout(panel) end

    UI:MakeResponsive(panel, function(_, w, h)
        -- The scroll child stops short of the scroll bar (BindScrollChildWidth sets the same).
        tabW, width, height = w, math.max(0, w - UI.SCROLL_GUTTER), h
        content:SetWidth(math.max(1, width))
        paint()
    end)

    -- The clock ticks every second while the tab is on screen; the lists
    -- every thirty (ten before 1.53.00: each pass made about 2.5 MB of garbage), and whenever the roster changes.
    local ticks = 0
    panel:HookScript("OnShow", function()
        refresh()
        if panel.ticker then return end
        panel.ticker = C_Timer.NewTicker(1, function()
            ticks = ticks + 1
            if ticks % 30 == 0 then refresh() else
                local t = GuildOS.Perf:Start(); tickClock(); GuildOS.Perf:Stop("now tab clock", t)
            end
        end)
    end)
    panel:HookScript("OnHide", function()
        if panel.ticker then
            panel.ticker:Cancel()
            panel.ticker = nil
        end
    end)
    GuildOS.Compat.RegisterEvent(panel, "GUILD_ROSTER_UPDATE")
    -- At most once every ROSTER_GAP seconds on a roster update (issue #324).
    local function visibleRefresh()
        if panel:IsVisible() then refresh() end
    end
    panel:SetScript("OnEvent", function() GuildOS:Coalesce("agora", GuildOS.ROSTER_GAP, visibleRefresh) end)
end
