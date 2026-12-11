----------------------------------------------------------------------
-- Guild OS - Login Digest
-- "Since your last login: N new members, X items looted, ..." — a quick
-- catch-up shown once on login (and on demand via /outlawos digest).
-- Build() is pure data; the popup uses the UI factories at runtime.
----------------------------------------------------------------------
local Digest = {}
GuildOS.Digest = Digest
local L = GuildOS.L

local FEED_LINES = 5             -- lines from guildos.me in one digest
local FEED_SEEN_S = 14 * 86400   -- how long a line shown is remembered: the site sends a week of them

function Digest:Initialize()
    GuildOS.db.digest = GuildOS.db.digest or {}
    if GuildOS.db.digest.enabled == nil then GuildOS.db.digest.enabled = true end
    if GuildOS.db.digest.lastSeen == nil then GuildOS.db.digest.lastSeen = 0 end
    GuildOS.db.digest.feedSeen = GuildOS.db.digest.feedSeen or {}
end

-- What guildos.me said that this client has not shown yet (guildos-web #259), the newest first, and
-- what the block as a whole tells: an event the site says is not said again by this client's own lines.
local function fromSite()
    local seen = GuildOS.db.digest and GuildOS.db.digest.feedSeen or {}
    local unseen, told = {}, {}
    for _, item in ipairs(GuildOS.CompanionImport and GuildOS.CompanionImport:FeedLines() or {}) do
        told[item.type] = true
        told[item.type .. "|" .. item.at] = true
        if item.key then told[item.type .. "|" .. item.key] = true end
        if not seen[item.id] and #unseen < FEED_LINES then unseen[#unseen + 1] = item end
    end
    return unseen, told
end

local function myKey()
    return GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
end

----------------------------------------------------------------------
-- Build the digest lines for everything that changed since `since`
-- (a server timestamp). Returns an array of strings.
----------------------------------------------------------------------
local function plainText(s)
    s = tostring(s or "")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
    return s
end

-- The popup's sections, in the order they show. Each line says which one it belongs to.
local SECTION_ORDER = { "officer", "guild", "play", "you", "site" }

function Digest:Build(since)
    since = since or GuildOS.db.digest.lastSeen or 0
    local feed, told = fromSite()
    local now = GetServerTime()
    local bySection = { officer = {}, guild = {}, play = {}, you = {}, site = {} }
    -- `tab` is what a click opens (as UI:OpenWindow takes it); `names` are the people behind a count.
    local function add(section, text, tab, names)
        table.insert(bySection[section], { text = text, tab = tab, names = names })
    end
    local function anyAdded()
        for _, list in pairs(bySection) do if #list > 0 then return true end end
        return false
    end

    -- New members (first observed by Guild OS since last login, after its first look at the guild)
    local newCount, newNames = 0, {}
    local newSince = math.max(since, GuildOS.db.firstSeenSince or 0)
    for key, ts in pairs(GuildOS.db.firstSeen or {}) do
        if ts and ts > newSince then
            newCount = newCount + 1
            newNames[#newNames + 1] = key:match("^([^-]+)") or key
        end
    end
    if newCount > 0 then
        table.sort(newNames)
        add("guild", string.format(L["%d new member(s) signed the Ledger"], newCount), { "roster" }, newNames)
    end

    -- Roster changes since last login (from the audit log)
    if GuildOS.RosterLog then
        local c = GuildOS.RosterLog:CountsSince(since)
        if c.kick > 0 then add("guild", string.format(L["%d member(s) removed"], c.kick), { "roster" }) end
        if c.leave > 0 then add("guild", string.format(L["%d member(s) left"], c.leave), { "roster" }) end
    end

    -- Raid sessions tracked since last login
    local raidCount = 0
    if GuildOS.db.raidTracker and GuildOS.db.raidTracker.sessions then
        for _, s in pairs(GuildOS.db.raidTracker.sessions) do
            if s.startTime and s.startTime > since then raidCount = raidCount + 1 end
        end
    end
    if raidCount > 0 then
        add("play", string.format(L["%d raid session(s) tracked"], raidCount), { "raids" })
    end

    -- Loot recorded since last login
    local lootCount = 0
    for _, e in ipairs(GuildOS.db.lootHistory or {}) do
        if (e.timestamp or 0) > since then lootCount = lootCount + 1 end
    end
    if lootCount > 0 then
        add("play", string.format(L["%d item(s) looted"], lootCount), { "loot" })
    end

    -- Your own points change since last login
    if GuildOS.Points and GuildOS.db.points and GuildOS.db.points.log then
        local mk = myKey()
        local delta = 0
        for _, e in ipairs(GuildOS.db.points.log) do
            if e.key == mk and (e.ts or 0) > since then delta = delta + (e.delta or 0) end
        end
        if delta ~= 0 then
            add("you", string.format(L["Your points changed by %+d (now %d)"], delta, GuildOS.Points:Get(mk)))
        end
    end

    -- Milestones: dungeon clears are counted into one line, level-ups stay on their own lines.
    if GuildOS.Milestones then
        local cleared = {}
        for _, line in ipairs(GuildOS.Milestones:GetDigestLines(since, told)) do
            local dungeon = plainText(line):match("^Dungeon cleared — (.-):")
            if dungeon then
                cleared[#cleared + 1] = dungeon
            else
                add("play", line)
            end
        end
        if #cleared == 1 then
            add("play", "Dungeon cleared: " .. cleared[1])
        elseif #cleared > 1 then
            add("play", string.format(L["%d dungeons cleared: %s"], #cleared, table.concat(cleared, ", ")))
        end
    end
    -- WoW: Forever's founding: who joined as a founder, the window, the guild's anniversaries (#209)
    if GuildOS.Founding then
        for _, line in ipairs(GuildOS.Founding:GetDigestLines(since, now, told)) do
            add("guild", line)
        end
    end

    -- Upcoming event within the next 24h, with the time left rather than a clock time
    if GuildOS.Calendar then
        local ev = GuildOS.Calendar:NextEvent()
        local dt = ev and ev.when and (ev.when - now) or 0
        if dt > 0 and dt < 86400 then
            add("play", string.format(L["%s in %dh %dm: %s"], GuildOS.Calendar:KindLabel(ev.kind),
                math.floor(dt / 3600), math.floor((dt % 3600) / 60), plainText(ev.title)), { "guild", "calendar" })
        end
    end

    -- Alliance: how many allied raids are coming up in the next week. One line,
    -- and only when this guild is federated and something is actually scheduled.
    if GuildOS.Alliance and GuildOS.Alliance:Get() and GuildOS.Calendar
        and GuildOS.Calendar.AllianceEvents then
        local horizon = now + (7 * 86400)
        local count = 0
        for _, e in ipairs(GuildOS.Calendar:AllianceEvents()) do
            if (tonumber(e.when) or 0) <= horizon then count = count + 1 end
        end
        if count > 0 then
            add("play", string.format(L["%d allied event(s) this week"], count), { "guild", "calendar" })
        end
    end

    -- New bulletin notices (most recent few)
    if GuildOS.Bulletin then
        local shown = 0
        for _, m in ipairs(GuildOS.Bulletin:GetMessages()) do
            if (m.ts or 0) > since and shown < 3 then
                add("guild", L["Notice:"] .. " " .. plainText(m.text or ""), { "guild", "bulletin" })
                shown = shown + 1
            end
        end
    end

    -- New polls opened since last login
    if GuildOS.Polls then
        local newPolls = 0
        for _, p in pairs(GuildOS.Polls:GetList()) do
            if not p.closed and (p.ts or 0) > since then newPolls = newPolls + 1 end
        end
        if newPolls > 0 then
            add("guild", string.format(L["%d new poll(s) — cast your vote"], newPolls), { "guild", "polls" })
        end
    end

    -- Officer-only catch-up
    if GuildOS:IsOfficer() then
        if GuildOS.TrialTracker then
            -- Ready to review: their end, from the guild's length, has passed with no decision (#249).
            local due = GuildOS.TrialTracker:CountReady()
            if due > 0 then
                add("officer", string.format(L["%d trial(s) past their end, waiting for a decision"], due), { "recruitment", "trials" })
            end
        end
        if GuildOS.GuildManager and GuildOS.GuildManager.GetInactiveMembers then
            local inactive = GuildOS.GuildManager:GetInactiveMembers(GuildOS.GuildManager.DEFAULT_INACTIVE_DAYS)
            if inactive and #inactive > 0 then
                add("officer", string.format(L["%d inactive member(s)"], #inactive), { "management" })
            end
        end
        local setup = GuildOS.Activation and GuildOS.Activation:GetDigestLine(now)
        if setup then add("officer", plainText(setup)) end
    end

    -- Achievements earned since the last login, then the one nearest to done. The nearest only goes
    -- in beside other news, never on its own.
    if GuildOS.Achievements then
        for _, line in ipairs(GuildOS.Achievements:GetDigestLines(told)) do
            add("play", line, { "guild", "achievements" })
        end
        local nearest = GuildOS.Achievements:Next()[1]
        if nearest and anyAdded() then
            add("play", string.format(L["Closest to done: %s, %d of %d"], nearest.title, nearest.current, nearest.target),
                { "guild", "achievements" })
        end
    end

    -- What guildos.me said that this client has not shown yet
    for _, item in ipairs(feed) do
        add("site", item.text)
    end

    local lines, meta = {}, {}
    for _, section in ipairs(SECTION_ORDER) do
        for _, it in ipairs(bySection[section]) do
            lines[#lines + 1] = it.text
            meta[#lines] = { section = section, tab = it.tab, names = it.names }
        end
    end
    lines.meta = meta
    return lines
end

----------------------------------------------------------------------
-- The Activity sub-tab's feed (the Gilded Feather). The same happenings as Build, kept as entries:
-- a time, a kind, the people behind them and the tab a click can go to. Build, which the login popup
-- uses, is unchanged. Every text here is plain (no colour codes), so the copy button can use it too.
----------------------------------------------------------------------
local DAY = 86400
local NEW_CAP = 30 * DAY     -- "New" reaches back this far at most
local NAMES_SHOWN = 3        -- a line names up to this many people; more are counted


local function shortName(full)
    full = tostring(full or "?")
    return full:match("^(.-)%-[^-]*$") or full
end

-- A label used inside a format string: its % signs are doubled, so it prints as it reads.
local function fmtSafe(s)
    return (tostring(s):gsub("%%", "%%%%"))
end

local function addPerson(list, name, ts, first)
    for _, p in ipairs(list) do
        if p.name == name then
            if (ts or 0) > p.ts then p.ts = ts end
            if first then p.first = true end
            return
        end
    end
    list[#list + 1] = { name = name, ts = ts or 0, first = first and true or false }
end

-- One line for a group of people: the names when there are few, the count when there are many.
-- `fmtNames` takes the names, `fmtCount` the count; `first` puts "First:" in front and gold on it.
local function groupLine(list, fmtNames, fmtCount)
    local names, ts, first = {}, 0, false
    for _, p in ipairs(list) do
        names[#names + 1] = p.name
        if p.ts > ts then ts = p.ts end
        if p.first then first = true end
    end
    local text
    if #names <= NAMES_SHOWN then
        text = string.format(fmtNames, table.concat(names, ", "))
    else
        text = string.format(fmtCount, #names)
    end
    if first then text = "First: " .. text end
    return text, ts, names, first
end

-- The Activity feed for everything since `since` (a server timestamp). Returns:
--   entries  - newest first, each { cat, text, ts, n, names, tone, tab, kind, first }
--   summary  - counts for the window's card, the welcome and the pinned lines
function Digest:Activity(since)
    local now = GetServerTime()
    since = since or (now - 7 * DAY)
    local out = {}
    local sum = { joins = 0, leaves = 0, raids = 0, loot = 0, clears = 0, levels = 0, notices = 0,
        welcome = {}, upcoming = nil, next = nil }

    local function emit(cat, text, ts, o)
        o = o or {}
        out[#out + 1] = { cat = cat, text = text, ts = ts or 0, n = o.n or 1, names = o.names,
            tone = o.tone, tab = o.tab, kind = o.kind, first = o.first }
    end

    -- Lines the website sent (guildos.me). `told` is what it says, so this client does not say it twice.
    local told = {}
    for _, item in ipairs(GuildOS.CompanionImport and GuildOS.CompanionImport:FeedLines() or {}) do
        told[item.type] = true
        told[item.type .. "|" .. item.at] = true
        if item.key then told[item.type .. "|" .. item.key] = true end
        if item.at > since then emit("site", plainText(item.text), item.at, { kind = "site" }) end
    end

    -- New members, as Build counts them: first seen by this client after its first look at the guild.
    local newSince = math.max(since, GuildOS.db.firstSeenSince or 0)
    local joins = {}
    for key, ts in pairs(GuildOS.db.firstSeen or {}) do
        if ts and ts > newSince then
            local nm = shortName(key)
            addPerson(joins, nm, ts)
            if ts > now - 2 * DAY then sum.welcome[#sum.welcome + 1] = nm end
        end
    end
    if #joins > 0 then
        sum.joins = #joins
        local text, ts, names = groupLine(joins, L["Joined: %s"], L["%d members joined"])
        emit("members", text, ts, { n = #joins, names = names, tone = "good", tab = { "roster" }, kind = "join" })
    end

    -- Leaves and removals, from the audit log.
    local left, kicked = {}, {}
    for _, e in ipairs((GuildOS.db.rosterLog and GuildOS.db.rosterLog.events) or {}) do
        if (e.timestamp or 0) > since and e.target then
            if e.action == "leave" then addPerson(left, shortName(e.target), e.timestamp)
            elseif e.action == "kick" then addPerson(kicked, shortName(e.target), e.timestamp) end
        end
    end
    if #left > 0 then
        sum.leaves = sum.leaves + #left
        local text, ts, names = groupLine(left, L["Left: %s"], L["%d members left"])
        emit("members", text, ts, { n = #left, names = names, tone = "bad", tab = { "roster" }, kind = "leave" })
    end
    if #kicked > 0 then
        sum.leaves = sum.leaves + #kicked
        local text, ts, names = groupLine(kicked, L["Removed: %s"], L["%d members removed"])
        emit("members", text, ts, { n = #kicked, names = names, tone = "bad", tab = { "roster" }, kind = "kick" })
    end

    -- Level milestones and dungeon clears, from the journal (it keeps a month of them).
    local levels, clears = {}, {}
    local journal = GuildOS.Journal
    for _, e in ipairs(journal and journal:GetSince(since) or {}) do
        local d = e.data or {}
        local nm = shortName(GuildOS:LocalMemberKey(e.subjectKey) or e.subjectKey)
        if e.type == "member.level" and d.level then
            levels[d.level] = levels[d.level] or {}
            addPerson(levels[d.level], nm, e.at)
        elseif e.type == "dungeon.clear" then
            local key = tostring(d.dungeonName or d.dungeonId or "?")
            clears[key] = clears[key] or {}
            addPerson(clears[key], nm, e.at, journal:IsFirstClear(e))
        end
    end
    for lvl, list in pairs(levels) do
        sum.levels = sum.levels + #list
        local text, ts, names, first = groupLine(list,
            "Reached level " .. lvl .. ": %s", "%d members reached level " .. lvl)
        emit("leveling", text, ts, { n = #list, names = names, tone = first and "gold" or nil, kind = "level", first = first })
    end
    for key, list in pairs(clears) do
        sum.clears = sum.clears + #list
        local text, ts, names, first = groupLine(list,
            "Dungeon cleared: " .. fmtSafe(key) .. " (%s)", "Dungeon cleared: " .. fmtSafe(key) .. " (%d members)")
        emit("clears", text, ts, { n = #list, names = names, tone = first and "gold" or nil, kind = "clear", first = first })
    end

    -- Single level dings, the first one ever for each level gold (the milestones' own events).
    local events = (GuildOS.db.milestones and GuildOS.db.milestones.events) or {}
    local firstDing = {}
    for _, ev in ipairs(events) do
        local lv = ev.type == "ding" and tonumber(ev.detail)
        if lv and (firstDing[lv] == nil or (ev.ts or 0) < firstDing[lv]) then firstDing[lv] = ev.ts or 0 end
    end
    for _, ev in ipairs(events) do
        if (ev.ts or 0) > since then
            if ev.type == "ding" and not told["member.level60|" .. tostring(ev.key)] then
                local lv = tonumber(ev.detail)
                local first = lv ~= nil and firstDing[lv] == ev.ts
                local text = string.format(L["%s reached level %s!"], ev.name or "?",
                    ev.detail or tostring(GuildOS.Client.maxLevel))
                if first then text = "First: " .. text end
                sum.levels = sum.levels + 1
                emit("leveling", text, ev.ts, { names = { ev.name or "?" }, tone = first and "gold" or nil,
                    kind = "ding", first = first })
            elseif ev.type == "attune" then
                emit("leveling", string.format(L["%s completed a new attunement"], ev.name or "?"), ev.ts, { kind = "attune" })
            end
        end
    end

    -- Raid sessions tracked since `since`: the raid, its date and how many were there.
    for _, s in pairs((GuildOS.db.raidTracker and GuildOS.db.raidTracker.sessions) or {}) do
        if s.startTime and s.startTime > since then
            local att = 0
            for _ in pairs(s.players or {}) do att = att + 1 end
            sum.raids = sum.raids + 1
            emit("raids", string.format(L["Raid: %s (%d attended)"], plainText(s.name or "?"), att), s.startTime,
                { tab = { "raids" }, kind = "raid" })
        end
    end

    -- Loot: the newest item and who got it, the rest counted; its list is the line's tooltip.
    local loot, units, newest = {}, 0, nil
    for _, e in ipairs(GuildOS.db.lootHistory or {}) do
        if (e.timestamp or 0) > since then
            loot[#loot + 1] = e
            units = units + (tonumber(e.count) or 1)
            if not newest or e.timestamp > newest.timestamp then newest = e end
        end
    end
    if newest then
        sum.loot = units
        local list = {}
        for _, e in ipairs(loot) do
            list[#list + 1] = plainText(e.itemName or "item") .. " to " .. shortName(e.player or "?")
        end
        local text = string.format(L["Looted: %s to %s"], plainText(newest.itemName or "item"), shortName(newest.player or "?"))
        if #loot > 1 then text = text .. string.format(L[" (+%d more)"], #loot - 1) end
        emit("loot", text, newest.timestamp, { n = #loot, names = list, tab = { "loot" }, kind = "loot" })
    end

    -- Your own points since `since`.
    if GuildOS.Points and GuildOS.db.points and GuildOS.db.points.log then
        local mk = myKey()
        local delta, last = 0, 0
        for _, e in ipairs(GuildOS.db.points.log) do
            if e.key == mk and (e.ts or 0) > since then
                delta = delta + (e.delta or 0)
                if e.ts > last then last = e.ts end
            end
        end
        if delta ~= 0 then
            emit("you", string.format(L["Your points changed by %+d (now %d)"], delta, GuildOS.Points:Get(mk)), last, { kind = "points" })
        end
    end

    -- Achievements earned in the window, and the one nearest to done (pinned, not in the timeline).
    if GuildOS.Achievements then
        for _, e in ipairs(GuildOS.Achievements:Earned()) do
            if e.at > since and not told["achievement.earned|" .. e.at] then
                emit("achievements", string.format(L["Achievement: %s"], plainText(e.title)), e.at,
                    { tab = { "guild", "achievements" }, kind = "achv" })
            end
        end
        sum.next = GuildOS.Achievements:Next()[1]
    end

    -- Polls opened in the window.
    if GuildOS.Polls then
        for _, p in pairs(GuildOS.Polls:GetList()) do
            if not p.closed and (p.ts or 0) > since then
                emit("polls", string.format(L["New poll: %s"], plainText(p.question or "?")), p.ts,
                    { tab = { "guild", "polls" }, kind = "poll" })
            end
        end
    end

    -- Notices stay in the Bulletin tab: the feed only counts them.
    if GuildOS.Bulletin then
        for _, m in ipairs(GuildOS.Bulletin:GetMessages()) do
            if (m.ts or 0) > since then sum.notices = sum.notices + 1 end
        end
    end

    -- The next event within a day, with a countdown (pinned).
    if GuildOS.Calendar then
        local ev = GuildOS.Calendar:NextEvent()
        local dt = ev and ev.when and (ev.when - now) or 0
        if dt > 0 and dt < DAY then
            sum.upcoming = string.format(L["%s soon: %s, in %dh %dm"], GuildOS.Calendar:KindLabel(ev.kind),
                plainText(ev.title), math.floor(dt / 3600), math.floor((dt % 3600) / 60))
        end
    end

    -- Lines with no time of their own: the founders, the officers' reminders, the allied events.
    if GuildOS.Founding then
        for _, line in ipairs(GuildOS.Founding:GetDigestLines(since, now, told)) do
            emit("system", plainText(line), 0, { kind = "founding" })
        end
    end
    if GuildOS:IsOfficer() then
        if GuildOS.TrialTracker then
            local due = GuildOS.TrialTracker:CountReady()
            if due > 0 then emit("system", string.format(L["%d trial(s) ready for decision"], due), 0, { kind = "officer", tab = { "management" } }) end
        end
        if GuildOS.GuildManager and GuildOS.GuildManager.GetInactiveMembers then
            local inactive = GuildOS.GuildManager:GetInactiveMembers(GuildOS.GuildManager.DEFAULT_INACTIVE_DAYS)
            if inactive and #inactive > 0 then
                emit("system", string.format(L["%d inactive member(s)"], #inactive), 0, { kind = "officer", tab = { "management" } })
            end
        end
    end
    local setup = GuildOS.Activation and GuildOS.Activation:GetDigestLine(now)
    if setup then emit("system", plainText(setup), 0, { kind = "setup" }) end

    table.sort(out, function(a, b)
        if a.ts ~= b.ts then return a.ts > b.ts end
        return a.text < b.text
    end)
    return { entries = out, summary = sum, since = since }
end

-- The window the Activity tab reads: "new" is since it was last looked at (7 days if never, or 30
-- days at most); "7" and "30" are fixed.
function Digest:ActivitySince(window)
    local now = GetServerTime()
    if window == "30" then return now - 30 * DAY end
    if window == "7" then return now - 7 * DAY end
    local seen = GuildOS.db.digest and GuildOS.db.digest.activitySeen or 0
    if seen <= 0 or seen < now - NEW_CAP then return now - 7 * DAY end
    return seen
end

-- How many lines are new since the Activity tab was last marked read (its badge).
function Digest:UnreadCount()
    local seen = GuildOS.db.digest and GuildOS.db.digest.activitySeen or 0
    local since = self:ActivitySince("new")
    local a = self:Activity(since)
    local n = a.summary.notices
    for _, e in ipairs(a.entries) do
        if e.ts > since then n = n + 1 end
    end
    return n
end

function Digest:MarkActivitySeen()
    GuildOS.db.digest = GuildOS.db.digest or {}
    GuildOS.db.digest.activitySeen = GetServerTime()
end

-- The login digest showed these: they are not shown again, and what is too old to come back is forgotten.
function Digest:MarkFeedSeen(now)
    local seen = GuildOS.db.digest.feedSeen
    for _, item in ipairs((fromSite())) do seen[item.id] = now end
    for id, at in pairs(seen) do
        if now - at > FEED_SEEN_S then seen[id] = nil end
    end
end

----------------------------------------------------------------------
-- The popup window.
----------------------------------------------------------------------
-- The gilded look, on every theme: leather under the panel, a brass frame, a wood-plank
-- banner with the emblem for the greeting, and each section on a parchment card.
local MEDIA_DIR = "Interface\\AddOns\\OutlawOS\\Media\\"
local INK = { 0.20, 0.13, 0.06 }

local function gildedSkin(f, on)
    if not f.origTitle then
        f.origTitle = { f.title:GetTextColor() }
        f.origSub = { f.subtitle:GetTextColor() }
    end
    if on and not f.gild then
        local g = {}
        g.grain = f:CreateTexture(nil, "BACKGROUND", nil, 2)
        g.grain:SetPoint("TOPLEFT", 0, 0)
        g.grain:SetPoint("BOTTOMRIGHT", 0, 0)
        g.grain:SetTexture(MEDIA_DIR .. "leather.tga", "REPEAT", "REPEAT")
        if g.grain.SetHorizTile then g.grain:SetHorizTile(true); g.grain:SetVertTile(true) end
        g.grain:SetVertexColor(1, 1, 1)
        g.grain:SetAlpha(0.55)
        g.plank = f:CreateTexture(nil, "BACKGROUND", nil, 3)
        g.plank:SetPoint("TOPLEFT", 0, 0)
        g.plank:SetPoint("TOPRIGHT", 0, 0)
        g.plank:SetHeight(62)
        g.plank:SetTexture(MEDIA_DIR .. "titlebar2.tga")
        g.emblem = f:CreateTexture(nil, "ARTWORK")
        g.emblem:SetSize(34, 34)
        g.emblem:SetPoint("TOPLEFT", 10, -12)
        g.emblem:SetTexture(MEDIA_DIR .. "emblem.tga")
        g.rule = f:CreateTexture(nil, "ARTWORK")
        g.rule:SetColorTexture(0.95, 0.78, 0.50, 0.85)
        g.rule:SetHeight(1)
        g.rule:SetPoint("TOPLEFT", 16, -66)
        g.rule:SetPoint("TOPRIGHT", -16, -66)
        -- The brass sits on the popup's own layers, so it stacks with the popup and goes behind other windows with it.
        local B = 3
        local function bar(a1, a2, w, h)
            local t = f:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(0.95, 0.78, 0.50, 1)
            t:SetPoint(a1)
            t:SetPoint(a2)
            if w then t:SetWidth(w) end
            if h then t:SetHeight(h) end
            return t
        end
        g.barTop = bar("TOPLEFT", "TOPRIGHT", nil, B)
        g.barBottom = bar("BOTTOMLEFT", "BOTTOMRIGHT", nil, B)
        g.barLeft = bar("TOPLEFT", "BOTTOMLEFT", B, nil)
        g.barRight = bar("TOPRIGHT", "BOTTOMRIGHT", B, nil)
        f.gild = g
    end
    for _, part in pairs(f.gild or {}) do part:SetShown(on) end
    local bg = GuildOS.Colors.bg
    if on then f:SetBackdropColor(0.14, 0.09, 0.05, 0.97) else f:SetBackdropColor(bg.r, bg.g, bg.b, 0.98) end
    f.title:ClearAllPoints()
    f.title:SetPoint("TOPLEFT", on and 52 or 16, on and -12 or -14)
    f.subtitle:ClearAllPoints()
    f.subtitle:SetPoint("TOPLEFT", on and 52 or 16, on and -38 or -36)
    if on then
        f.title:SetTextColor(1, 0.86, 0.50)
        f.subtitle:SetTextColor(0.92, 0.85, 0.70)
    else
        f.title:SetTextColor(f.origTitle[1], f.origTitle[2], f.origTitle[3])
        f.subtitle:SetTextColor(f.origSub[1], f.origSub[2], f.origSub[3])
    end
    f.body:ClearAllPoints()
    f.body:SetPoint("TOPLEFT", 16, on and -74 or -62)
    f.body:SetPoint("BOTTOMRIGHT", -16, 48)
end

-- One section's parchment card: a paper texture with a thin brown edge. It runs out to the brass border
-- (13px past the body on each side, so the 3px brass stays visible).
local function paperCard(f, top, h)
    local body = f.body
    local OUT = 13
    local function edge()
        local t = body:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0.40, 0.27, 0.12, 1)
        return t
    end
    local paper = body:CreateTexture(nil, "BACKGROUND", nil, 1)
    paper:SetTexture(MEDIA_DIR .. "parchment.tga")
    paper:SetPoint("TOPLEFT", body, "TOPLEFT", -OUT, -top)
    paper:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", OUT, -(top + h))
    local t1 = edge()
    t1:SetPoint("TOPLEFT", body, "TOPLEFT", -OUT, -top)
    t1:SetPoint("TOPRIGHT", body, "TOPRIGHT", OUT, -top)
    t1:SetHeight(1)
    local t2 = edge()
    t2:SetPoint("BOTTOMLEFT", body, "TOPLEFT", -OUT, -(top + h))
    t2:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", OUT, -(top + h))
    t2:SetHeight(1)
end

----------------------------------------------------------------------
-- The outlaw art (the reference): a dark gilded window with the quill emblem and the greeting on its
-- header, each section on its own coloured parchment card with its badge and an arrow, and the three
-- buttons on the cut footer. The same lines, tooltips and clicks as the plain popup.
----------------------------------------------------------------------
local DG_SECTIONS = {
    officer = { "For Officers", { 0.46, 0.12, 0.03 }, "dg_ic_officer", 1 },
    guild   = { "Guild",        { 0.22, 0.13, 0.03 }, "dg_ic_guild", 1 },
    play    = { "Dungeons and Events", { 0.05, 0.13, 0.30 }, "dg_ic_play", 1 },
    you     = { "You",          { 0.09, 0.17, 0.04 }, "dg_ic_you", 0.5 },
    site    = { "Outlaw Bulletin", { 0.13, 0.10, 0.07 }, "dg_ic_site", 1 },
}
local DG_ORDER = { "officer", "guild", "play", "you", "site" }
-- The Alliance Digest names its two cards for what they hold.
local DG_ALLY_LABELS = { guild = "Alliance", play = "Allied Events" }

function Digest:ShowArt(lines)
    local UI, Art = GuildOS.UI, GuildOS.Art
    local W = 624
    local HEAD, FOOT = 82, 61
    local INKC = { 0.16, 0.10, 0.05 }
    local f = self.artFrame
    local function T(parent, size, kind, col)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(fs, size, "", kind or "serif")
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH("LEFT")
        return fs
    end
    local function tx(parent, name, layer, sub)
        local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
        t:SetTexture(MEDIA_DIR .. name .. ".tga")
        return t
    end
    if not f then
        f = CreateFrame("Frame", "GuildOSDigestArtFrame", UIParent)
        f:SetSize(W, 400)
        f:SetPoint("TOP", UIParent, "TOP", 0, -120)
        f:SetFrameStrata("HIGH")
        f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(s2) s2:StartMoving() end)
        f:SetScript("OnDragStop", function(s2) s2:StopMovingOrSizing() end)
        if UISpecialFrames then table.insert(UISpecialFrames, "GuildOSDigestArtFrame") end

        local mid = f:CreateTexture(nil, "BACKGROUND", nil, 0); mid:SetColorTexture(0.06, 0.04, 0.03, 0.98)
        mid:SetPoint("TOPLEFT", 4, -HEAD + 4); mid:SetPoint("BOTTOMRIGHT", -4, FOOT - 4)
        local sl = tx(f, "dg_side_l", "BORDER"); sl:SetWidth(16); sl:SetPoint("TOPLEFT", 0, -HEAD + 2); sl:SetPoint("BOTTOMLEFT", 0, FOOT - 2)
        local sr = tx(f, "dg_side_r", "BORDER"); sr:SetWidth(16); sr:SetPoint("TOPRIGHT", 0, -HEAD + 2); sr:SetPoint("BOTTOMRIGHT", 0, FOOT - 2)
        local hd = tx(f, "dg_head", "ARTWORK", 1); hd:SetPoint("TOPLEFT"); hd:SetPoint("TOPRIGHT"); hd:SetHeight(HEAD)
        local ft = tx(f, "dg_foot", "ARTWORK", 1); ft:SetPoint("BOTTOMLEFT"); ft:SetPoint("BOTTOMRIGHT"); ft:SetHeight(FOOT)

        f.title = T(f, 23, "serifBold", { 1, 0.84, 0.45 })
        f.title:SetPoint("TOPLEFT", 134, -14); f.title:SetShadowOffset(2, -2); f.title:SetShadowColor(0, 0, 0, 0.95)
        f.subtitle = T(f, 17, "italic", { 0.95, 0.90, 0.80 })
        f.subtitle:SetPoint("TOPLEFT", 134, -46); f.subtitle:SetShadowOffset(1, -1); f.subtitle:SetShadowColor(0, 0, 0, 0.95)
        f.subtitle:SetText("Here are your updates since you last logged in.")

        local close = CreateFrame("Button", nil, f); close:SetSize(30, 28); close:SetPoint("TOPRIGHT", -6, -6)
        local chl = close:CreateTexture(nil, "HIGHLIGHT"); chl:SetColorTexture(1, 0.9, 0.7, 0.18); chl:SetAllPoints()
        close:SetScript("OnClick", function() f:Hide() end)

        local function footBtn(label, x, w, fn)
            local b = CreateFrame("Button", nil, f); b:SetSize(w, 26); b:SetPoint("BOTTOMLEFT", x, 15)
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.92, 0.75, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
            local fs = T(b, 16, "serif", { 0.98, 0.94, 0.85 }); fs:SetPoint("CENTER"); fs:SetJustifyH("CENTER"); fs:SetText(label)
            fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 1)
            b:SetScript("OnClick", fn)
            b.fs = fs
            return b
        end
        footBtn("Dismiss", 25, 168, function() f:Hide() end)
        f.openFs = footBtn("Open Roster", 213, 198, function()
            f:Hide()
            if f.allianceMode then GuildOS.UI:OpenWindow("alliance") else GuildOS:ToggleRoster() end
        end).fs
        footBtn("Don't Show at Login", 430, 168, function()
            GuildOS.db.digest.enabled = false
            f:Hide()
            GuildOS:Print(L["The digest won't show at login. Turn it back on in Settings, or use /outlawos digest."])
        end)

        f.body = CreateFrame("Frame", nil, f)
        f.body:SetPoint("TOPLEFT", 16, -HEAD)
        f.body:SetSize(W - 32, 10)
        self.artFrame = f
    end

    -- The greeting: by rank, the Guild Master is the Matriarch (of Eastern Kingdoms Outlaws only). The Alliance
    -- Digest is headed as such and its button opens the Alliance tab.
    local ally = lines.alliance and true or false
    f.allianceMode = ally
    if f.openFs then f.openFs:SetText(ally and "Open Alliance" or "Open Roster") end
    f.subtitle:SetText(ally and "Here is what is new in the Alliance." or "Here are your updates since you last logged in.")
    if ally then
        f.title:SetText("Alliance Digest")
    else
        local first = (UnitName("player") or ""):match("^(%S+)") or ""
        local _, rankName, rankIndex = GetGuildInfo("player")
        local title = (rankIndex == 0 and "Matriarch") or GuildOS:ShownRank(UnitName("player"), rankName)
        f.title:SetText((title and title ~= "") and string.format("Welcome Back, %s %s!", title, first)
            or string.format("Welcome Back, %s!", first))
    end

    -- The cards are made again on every show.
    for _, c in pairs({ f.body:GetChildren() }) do c:Hide(); c:SetParent(nil) end
    local meta = lines.meta or {}
    local bySec = {}
    for i, line in ipairs(lines) do
        local m = meta[i] or {}
        local sec = DG_SECTIONS[m.section] and m.section or "guild"
        bySec[sec] = bySec[sec] or {}
        table.insert(bySec[sec], { text = line, m = m })
    end
    if #lines == 0 then
        bySec.guild = { { text = ally and "Nothing new in the Alliance." or L["Nothing new since your last login."], m = {} } }
    end

    local cardW = W - 32
    local textX, textW = 128, cardW - 128 - 40
    f.lineStrings = {}
    local y = 2
    for _, sec in ipairs(DG_ORDER) do
        local items = bySec[sec]
        if items and #items > 0 then
            local spec = DG_SECTIONS[sec]
            local card = CreateFrame("Frame", nil, f.body)
            card:SetPoint("TOPLEFT", 0, -y); card:SetWidth(cardW)
            local bg = card:CreateTexture(nil, "BACKGROUND")
            bg:SetTexture(MEDIA_DIR .. "dg_card_" .. sec .. ".tga")
            -- Nine-cut: the gilded corners keep their size, the paper stretches with the lines.
            do
                local fx, fy = 22 / 1024, 18 / 128
                local cw, ch = 12, 14
                local function mk(l, r, t, b)
                    local x = card:CreateTexture(nil, "BACKGROUND"); x:SetTexture(MEDIA_DIR .. "dg_card_" .. sec .. ".tga"); x:SetTexCoord(l, r, t, b); return x
                end
                bg:Hide()
                local TL, TR, BL, BR = mk(0, fx, 0, fy), mk(1 - fx, 1, 0, fy), mk(0, fx, 1 - fy, 1), mk(1 - fx, 1, 1 - fy, 1)
                local Tt, Bb, Lf, Rt, M = mk(fx, 1 - fx, 0, fy), mk(fx, 1 - fx, 1 - fy, 1), mk(0, fx, fy, 1 - fy), mk(1 - fx, 1, fy, 1 - fy), mk(fx, 1 - fx, fy, 1 - fy)
                TL:SetPoint("TOPLEFT"); TL:SetSize(cw, ch); TR:SetPoint("TOPRIGHT"); TR:SetSize(cw, ch)
                BL:SetPoint("BOTTOMLEFT"); BL:SetSize(cw, ch); BR:SetPoint("BOTTOMRIGHT"); BR:SetSize(cw, ch)
                Tt:SetPoint("TOPLEFT", TL, "TOPRIGHT"); Tt:SetPoint("BOTTOMRIGHT", TR, "BOTTOMLEFT")
                Bb:SetPoint("TOPLEFT", BL, "TOPRIGHT"); Bb:SetPoint("BOTTOMRIGHT", BR, "BOTTOMLEFT")
                Lf:SetPoint("TOPLEFT", TL, "BOTTOMLEFT"); Lf:SetPoint("BOTTOMRIGHT", BL, "TOPRIGHT")
                Rt:SetPoint("TOPLEFT", TR, "BOTTOMLEFT"); Rt:SetPoint("BOTTOMRIGHT", BR, "TOPRIGHT")
                M:SetPoint("TOPLEFT", TL, "BOTTOMRIGHT"); M:SetPoint("BOTTOMRIGHT", BR, "TOPLEFT")
            end
            local label = (ally and DG_ALLY_LABELS[sec]) or spec[1]
            local head = T(card, 21, "serifBold", spec[2]); head:SetPoint("TOPLEFT", 112, -10); head:SetText(label)
            local ly = 38
            local firstTab
            for _, it in ipairs(items) do
                local m = it.m
                firstTab = firstTab or m.tab
                -- The line's text and bullet live on its own button, so nothing of the card's can draw over them.
                local row = CreateFrame("Button", nil, card)
                local dot = row:CreateTexture(nil, "ARTWORK"); dot:SetTexture(MEDIA_DIR .. "dg_bullet.tga"); dot:SetSize(10, 10)
                local fs = T(row, 15, "serif", INKC); fs:SetWidth(textW); fs:SetWordWrap(true)
                if fs.SetMaxLines then fs:SetMaxLines(2) end
                local shown = plainText(it.text):gsub("%.?$", ".", 1)
                fs:SetText(shown)
                fs:SetPoint("TOPLEFT", row, "TOPLEFT", 18, -1)
                dot:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -5)
                local hgt = math.max(17, (fs:GetStringHeight() or 15) + 2)
                row:SetPoint("TOPLEFT", textX - 18, -(ly - 1)); row:SetSize(textW + 20, hgt + 1)
                f.lineStrings[#f.lineStrings + 1] = fs
                local hl = row:CreateTexture(nil, "BACKGROUND"); hl:SetColorTexture(1, 1, 1, 0.12); hl:SetAllPoints(); hl:SetAlpha(0)
                row:SetScript("OnEnter", function(self2)
                    hl:SetAlpha(1)
                    GameTooltip:SetOwner(self2, "ANCHOR_RIGHT")
                    GameTooltip:ClearLines(); GameTooltip:AddLine(plainText(it.text), 1, 1, 1, true)
                    for _, nm in ipairs(m.names or {}) do GameTooltip:AddLine(nm, 0.8, 0.8, 0.8) end
                    if m.tab then GameTooltip:AddLine(L["Click to open"], 1, 0.82, 0.2) end
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() hl:SetAlpha(0); GameTooltip:Hide() end)
                row:SetScript("OnClick", function()
                    if m.tab then f:Hide(); UI:OpenWindow(m.tab[1], m.tab[2]) end
                end)
                ly = ly + hgt
            end
            local cardH = math.max(ly + 12, 78)
            card:SetHeight(cardH)
            local ic = card:CreateTexture(nil, "ARTWORK"); ic:SetTexture(MEDIA_DIR .. spec[3] .. ".tga")
            local isz = math.min(cardH - 14, 72)
            ic:SetSize(spec[4] == 0.5 and math.floor(isz * 1.6) or isz, spec[4] == 0.5 and math.floor(isz * 0.85) or isz)
            ic:SetPoint("CENTER", card, "LEFT", 56, 0)
            if firstTab then
                local ar = CreateFrame("Button", nil, card); ar:SetSize(20, 36); ar:SetPoint("RIGHT", -12, 0)
                local at = ar:CreateTexture(nil, "ARTWORK"); at:SetTexture(MEDIA_DIR .. "dg_arrow.tga"); at:SetAllPoints()
                local ahl = ar:CreateTexture(nil, "HIGHLIGHT"); ahl:SetTexture(MEDIA_DIR .. "dg_arrow.tga"); ahl:SetAllPoints(); ahl:SetBlendMode("ADD"); ahl:SetAlpha(0.5)
                ar:SetScript("OnClick", function() f:Hide(); UI:OpenWindow(firstTab[1], firstTab[2]) end)
                ar:SetScript("OnEnter", function(self2)
                    GameTooltip:SetOwner(self2, "ANCHOR_RIGHT"); GameTooltip:SetText(label, 1, 0.82, 0.2)
                    GameTooltip:AddLine(L["Click to open"], 1, 1, 1); GameTooltip:Show()
                end)
                ar:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            y = y + cardH + 4
        end
    end
    f.body:SetHeight(y)
    f:SetHeight(HEAD + y + 2 + FOOT)
    f:Show()
    -- WoW can leave new strings at a face and size it has not drawn yet blank: set them once more.
    local strings = f.lineStrings
    local function redraw()
        for _, fs in ipairs(strings) do
            local t = fs:GetText()
            if t and t ~= "" then fs:SetText(""); fs:SetText(t) end
        end
    end
    C_Timer.After(0.05, redraw)
    C_Timer.After(0.5, redraw)
    return f
end

function Digest:Show(lines)
    local UI = GuildOS.UI
    local C = GuildOS.Colors
    -- Eastern Kingdoms Outlaws' digest is theirs alone: a member of an allied guild is shown the Alliance Digest.
    if not lines and not GuildOS:InEKO() then
        if not self:IsAllianceMember() then return end
        lines = self:BuildAlliance(0)
    end
    lines = lines or self:Build()
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return self:ShowArt(lines) end

    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "GuildOSDigestFrame", UIParent, "BackdropTemplate")
        f:SetSize(440, 280)  -- EKO patch: room for the greeting
        f:SetPoint("TOP", UIParent, "TOP", 0, -140)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(f) })
        f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        UI:StylePopup(f, { shadowSize = 16 })
        f:SetFrameStrata("HIGH")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self2) self2:StartMoving() end)
        f:SetScript("OnDragStop", function(self2) self2:StopMovingOrSizing() end)

        f.title = UI:CreateTitle(f, L["Since your last login"], 15)
        f.title:SetPoint("TOPLEFT", 16, -14)
        -- EKO patch: the line under the greeting
        f.subtitle = UI:CreateText(f, "Here are your updates since you last logged in.", 11, C.silver.r, C.silver.g, C.silver.b)
        f.subtitle:SetPoint("TOPLEFT", 16, -36)

        f.close = UI:CreateCloseButton(f)
        f.close:SetPoint("TOPRIGHT", -8, -8)
        f.close:SetScript("OnClick", function() f:Hide() end)

        f.body = CreateFrame("Frame", nil, f)
        f.body:SetPoint("TOPLEFT", 16, -62)  -- EKO patch: under the subtitle
        f.body:SetPoint("BOTTOMRIGHT", -16, 48)

        f.openBtn = UI:CreateButton(f, L["Open roster"], 130, 26)  -- EKO patch
        f.openBtn:SetPoint("BOTTOM", 0, 14)
        f.openBtn:SetScript("OnClick", function()
            f:Hide()
            GuildOS:ToggleRoster()
        end)
        f.dismissBtn = UI:CreateButton(f, L["Dismiss"], 90, 26)
        f.dismissBtn:SetPoint("BOTTOMLEFT", 16, 14)
        f.dismissBtn:SetScript("OnClick", function() f:Hide() end)
        f.noShowBtn = UI:CreateButton(f, L["Don't show at login"], 130, 26)
        f.noShowBtn:SetPoint("BOTTOMRIGHT", -16, 14)
        f.noShowBtn:SetScript("OnClick", function()
            GuildOS.db.digest.enabled = false
            f:Hide()
            GuildOS:Print(L["The digest won't show at login. Turn it back on in Settings, or use /outlawos digest."])
        end)
        self.frame = f
    end

    -- The Alliance Digest is headed as such and its button opens the Alliance tab.
    local ally = lines.alliance and true or false
    f.subtitle:SetText(ally and "Here is what is new in the Alliance." or "Here are your updates since you last logged in.")
    f.openBtn.label:SetText(ally and "Open Alliance" or L["Open roster"])
    f.openBtn:SetScript("OnClick", function()
        f:Hide()
        if ally then GuildOS.UI:OpenWindow("alliance") else GuildOS:ToggleRoster() end
    end)
    -- EKO patch: greet by rank, "Welcome back, Officer Raistlin" (the Guild Master is the Matriarch)
    if ally then
        f.title:SetText("Alliance Digest")
    else
        local first = (UnitName("player") or ""):match("^(%S+)") or ""
        local _, rankName, rankIndex = GetGuildInfo("player")
        local title = (rankIndex == 0 and "Matriarch") or GuildOS:ShownRank(UnitName("player"), rankName)
        if title and title ~= "" then
            f.title:SetText(string.format("Welcome back, %s %s!", title, first))
        else
            f.title:SetText(string.format("Welcome back, %s!", first))
        end
    end

    local gilded = true   -- the gilded look is used on every theme
    gildedSkin(f, gilded)

    -- (Re)populate the body
    for _, c in pairs({ f.body:GetChildren() }) do c:Hide() end
    for _, r in pairs({ f.body:GetRegions() }) do r:Hide() end

    local y = 0
    -- Text width from the window itself: f.body can report 0 width on the first show of a session.
    local bodyW = f:GetWidth() - 32
    local meta = lines.meta or {}
    local gold, text = C.gold, C.text
    if #lines == 0 then
        local empty = UI:CreateText(f.body, ally and "Nothing new in the Alliance." or L["Nothing new since your last login."], 11, C.silver.r, C.silver.g, C.silver.b)
        empty:SetPoint("TOPLEFT", 2, -y)
        empty:SetWidth(bodyW - 4)
    else
        -- One accent colour per section: its heading, its bar and its bullets.
        local headings = {
            officer = { L["For officers"], 1.00, 0.55, 0.15 },
            guild   = { ally and "Alliance" or L["Guild"], 0.93, 0.80, 0.48 },
            play    = { ally and "Allied events" or L["Dungeons and events"], 0.30, 0.72, 1.00 },
            you     = { L["You"], 0.45, 0.85, 0.45 },
            site    = { L["Outlaw bulletin"], 0.72, 0.72, 0.72 },
        }
        local lastSection
        -- On parchment the headings and counts take darker shades, so they stay readable.
        local inkHeads = {
            officer = { 0.48, 0.18, 0.00 }, guild = { 0.34, 0.20, 0.02 },
            play = { 0.04, 0.22, 0.46 }, you = { 0.12, 0.34, 0.10 }, site = { 0.24, 0.24, 0.24 },
        }
        local lineR, lineG, lineB = text.r, text.g, text.b
        if gilded then lineR, lineG, lineB = INK[1], INK[2], INK[3] end
        local card, cardTop
        local function closeCard(endY)
            if not card then return endY end
            card = nil
            paperCard(f, cardTop, endY + 6 - cardTop)
            return endY + 6
        end
        for i, line in ipairs(lines) do
            local m = meta[i] or {}
            local head = headings[m.section]
            local accent = head or { "", gold.r, gold.g, gold.b }
            if gilded and head and inkHeads[m.section] then
                local ik = inkHeads[m.section]
                accent = { "", ik[1], ik[2], ik[3] }
            end
            if m.section ~= lastSection then
                lastSection = m.section
                if gilded then y = closeCard(y) end
                if head then
                    if y > 0 then y = y + 10 end   -- air between sections
                    if gilded then cardTop = y; y = y + 6; card = true end
                    local hr, hg, hb = head[2], head[3], head[4]
                    if gilded and inkHeads[m.section] then hr, hg, hb = inkHeads[m.section][1], inkHeads[m.section][2], inkHeads[m.section][3] end
                    local bar = f.body:CreateTexture(nil, "ARTWORK")
                    bar:SetColorTexture(hr, hg, hb, 1)
                    bar:SetSize(3, 12)
                    bar:SetPoint("TOPLEFT", 0, -(y + 2))
                    local h = UI:CreateText(f.body, string.upper(head[1]), 10, hr, hg, hb)
                    h:SetPoint("TOPLEFT", 10, -y)
                    y = y + 18
                end
            end
            local dot = UI:CreateText(f.body, "*", 13, accent[2], accent[3], accent[4])
            dot:SetPoint("TOPLEFT", 2, -y)
            -- Counts in gold, so the numbers catch the eye.
            local countCol = gilded and "|cff6b4413%1|r" or "|cffEDCC7B%1|r"
            local shown = line:gsub("^(%d+)", countCol, 1)
            local fs = UI:CreateText(f.body, shown, 12, lineR, lineG, lineB)
            fs:SetPoint("TOPLEFT", 18, -y)
            fs:SetWidth(bodyW - 22)
            fs:SetJustifyH("LEFT")
            local rowH = math.max(20, (fs:GetStringHeight() or 14) + 8)
            -- A clickable row over the line: opens its tab, and lists the names behind a count.
            local row = CreateFrame("Button", nil, f.body)
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetSize(bodyW, rowH)
            -- A soft band behind the line while the pointer is on a clickable or detailed row.
            local hl = row:CreateTexture(nil, "BACKGROUND")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.07)
            hl:SetAlpha(0)
            row:SetScript("OnEnter", function(self)
                if not m.tab and not (m.names and #m.names > 0) then return end
                hl:SetAlpha(1)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:ClearLines(); GameTooltip:AddLine(plainText(line), 1, 1, 1, true)
                if m.names then
                    for _, nm in ipairs(m.names) do GameTooltip:AddLine(nm, 0.8, 0.8, 0.8) end
                end
                if m.tab then GameTooltip:AddLine(L["Click to open"], gold.r, gold.g, gold.b) end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() hl:SetAlpha(0); GameTooltip:Hide() end)
            row:SetScript("OnClick", function()
                if m.tab then
                    f:Hide()
                    UI:OpenWindow(m.tab[1], m.tab[2])
                end
            end)
            y = y + rowH
        end
        y = closeCard(y)
    end
    -- The title above and the button below: a long digest grows, never runs under the button.
    f:SetHeight(math.max(280, (gilded and 74 or 62) + y + 48))

    f:Show()
    return f
end

----------------------------------------------------------------------
-- The Alliance Digest: what an allied guild's member reads in place of the guild digest. Only the alliance's
-- own news: the pinned notice, the allied events coming up this week, and the alliance's own changes.
----------------------------------------------------------------------
-- True for a character in a guild that is not Eastern Kingdoms Outlaws, in an alliance.
function Digest:IsAllianceMember()
    -- Eastern Kingdoms Outlaws never gets the Alliance Digest, whatever alliance it is in.
    if GuildOS:InEKO() then return false end
    return GuildOS.NarrowMode and GuildOS:NarrowMode() == "pact" or false
end

-- The same shape Build returns: lines, with `meta` saying each one's section and what a click opens.
-- `since` is the server time of the last Alliance Digest; the pinned notice counts only when newer.
function Digest:BuildAlliance(since)
    if GuildOS:InEKO() then return {} end
    local now = GetServerTime()
    if not since or since <= 0 then since = now - 7 * 86400 end   -- never seen: the last week
    local lines, meta = {}, {}
    local function add(section, text, tab)
        lines[#lines + 1] = text
        meta[#lines] = { section = section, tab = tab }
    end
    local ally = GuildOS.Alliance
    local pact = ally and ally:Get()
    if pact then
        local pin = ally:Pin()
        if type(pin) == "table" and pin.text and pin.text ~= "" and (tonumber(pin.ts) or 0) > since then
            add("guild", "Pinned: " .. plainText(pin.text):sub(1, 140), { "alliance" })
        end
        for _, c in ipairs(ally:ChangeLog()) do
            if (tonumber(c.at) or 0) > since and #lines < 6 then
                add("guild", plainText(c.text or ""):sub(1, 140), { "alliance" })
            end
        end
    end
    local cal = GuildOS.Calendar
    if pact and cal and cal.AllianceEvents then
        local horizon, shown, total = now + 7 * 86400, 0, 0
        for _, e in ipairs(cal:AllianceEvents()) do
            if (tonumber(e.when) or 0) <= horizon then
                total = total + 1
                if shown < 4 then
                    shown = shown + 1
                    add("play", string.format("%s: %s, %s", e.guild or "Ally", plainText(e.title or "Event"),
                        GuildOS:LocalDate("%a %b %d, %H:%M", e.when)), { "calendar" })
                end
            end
        end
        if total > shown then
            add("play", string.format("and %d more allied event(s) this week", total - shown), { "calendar" })
        end
    end
    lines.meta = meta
    lines.alliance = true
    return lines
end

-- Shown once a login to a member of an allied guild; nothing to say, nothing shown.
function Digest:ShowAllianceOnLogin()
    if not self:IsAllianceMember() then return end
    local d = GuildOS.db.digest
    local since = d.allianceSeen or 0
    local lines = self:BuildAlliance(since)
    d.allianceSeen = GetServerTime()
    self.shownThisSession = true
    if #lines > 0 then self:Show(lines) end
end

----------------------------------------------------------------------
-- Auto-show once on login (skipped on first run and when disabled).
----------------------------------------------------------------------
function Digest:ShowOnLogin()
    if not GuildOS.db.digest or not GuildOS.db.digest.enabled then return end
    if self.shownThisSession then return end
    -- The digest is the guild's news: a character with no guild has none to read.
    if not (IsInGuild and IsInGuild()) then return end
    -- Eastern Kingdoms Outlaws' digest is theirs alone. A member of an allied guild gets the Alliance Digest
    -- instead; anyone else gets none.
    if not GuildOS:InEKO() then return self:ShowAllianceOnLogin() end

    local since = GuildOS.db.digest.lastSeen or 0
    -- First ever run: nothing to compare against — just start the clock.
    if since == 0 then
        GuildOS.db.digest.lastSeen = GetServerTime()
        return
    end

    local lines = self:Build(since)
    self:MarkFeedSeen(GetServerTime())
    if GuildOS.Achievements then GuildOS.Achievements:MarkSeen() end
    if GuildOS.Activation then
        if GuildOS.Activation:GetDigestLine(GetServerTime()) then GuildOS.Activation:Reminded(GetServerTime()) end
    end
    GuildOS.db.digest.lastSeen = GetServerTime()
    self.shownThisSession = true
    if #lines > 0 then
        self:Show(lines)
    end
end
