----------------------------------------------------------------------
-- OutlawOS - Officer Toolkit (the logic; UI/ToolkitPanel.lua draws it)
--
-- Small tools for the people who run the guild, each answering one question:
--   PromotionQueue   who is ready for the next rank, and the steps to promote them
--   Inactive         who has not been on in N days, with their notes (an away note is flagged)
--   Milestones       who reaches a month, three months, a year in the guild
--   Location of the Week: a checklist per entry, the winners post, what is still unmailed, a season board
--   BountyHistory    past Bounty Board weeks, from the journal
--   SyncReport       what the officer sync last sent and received, and who runs another version
-- Nothing here changes a rank (Blizzard blocks that); it reads what the addon already keeps.
----------------------------------------------------------------------
local Toolkit = {}
GuildOS.Toolkit = Toolkit
local L = GuildOS.L

local DAY = 86400
local DISCORD = "discord.gg/AdD9kFnQWu"

local function now() return (GetServerTime and GetServerTime()) or time() end
local function short(n) return n and tostring(n):match("^([^-]+)") or nil end
local function eko() return GuildOS.EKO end
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

function Toolkit:DB()
    local db = GuildOS.db
    if not db then return nil end
    db.toolkit = db.toolkit or {}
    local t = db.toolkit
    t.said = t.said or {}            -- the day a milestone notice was shown, so it comes once
    t.inactiveDays = t.inactiveDays or 14
    t.bountyBoards = t.bountyBoards or {}   -- the Bounty Board's text for each week, kept as it was
    return t
end

----------------------------------------------------------------------
-- The roster, read once into rows the views share
----------------------------------------------------------------------
function Toolkit:Roster()
    local out = {}
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    for i = 1, n do
        local name, rank, rankIndex, level, _, _, note, officerNote, online, _, classFile = GetGuildRosterInfo(i)
        local s = short(name)
        if s then
            local hours = 0
            if not online and GetGuildRosterLastOnline then
                local y, m, d, h = GetGuildRosterLastOnline(i)
                hours = ((y or 0) * 365 + (m or 0) * 30 + (d or 0)) * 24 + (h or 0)
            end
            out[#out + 1] = { name = s, full = name, rank = rank, rankIndex = rankIndex, level = level or 0,
                class = classFile, note = note or "", officerNote = officerNote or "",
                online = online and true or false, days = math.floor(hours / 24), index = i }
        end
    end
    return out
end

----------------------------------------------------------------------
-- Inactive members
----------------------------------------------------------------------
Toolkit.AWAY = { "away", "vacation", "hiatus", "afk", "break", "holiday", "busy", "irl", "travel", "deployed" }
Toolkit.INACTIVE_STEPS = { 7, 14, 21, 30, 60, 90 }

function Toolkit:IsAway(m)
    local text = ((m.note or "") .. " " .. (m.officerNote or "")):lower()
    for _, w in ipairs(self.AWAY) do
        if text:find(w, 1, true) then return true end
    end
    return false
end

-- Members off for `minDays` or more, longest first. `hideAway` leaves out those whose note says so.
function Toolkit:Inactive(minDays, hideAway)
    local out, heldN = {}, 0
    for _, m in ipairs(self:Roster()) do
        if not m.online and m.days >= (minDays or 14) then
            m.leave = GuildOS.Leave and GuildOS.Leave.Of(m.name) or nil
            m.away = m.leave ~= nil or self:IsAway(m)
            m.why = m.officerNote ~= "" and m.officerNote or m.note
            -- 1.51.62: held members (leave, an officer note, a note that says away, officers) are never listed.
            local held = GuildOS:CleanupHold(m.name, m.full)
            if held then heldN = heldN + 1 elseif not (hideAway and m.away) then out[#out + 1] = m end
        end
    end
    table.sort(out, function(a, b)
        if a.days ~= b.days then return a.days > b.days end
        return a.name < b.name
    end)
    return out, heldN
end

-- A friendly check-in, 255 characters at most, no emoji.
function Toolkit:CheckInText(name)
    return string.format("Hey %s! Haven't seen you around Eastern Kingdoms Outlaws in a while, hope all is good. " ..
        "Would love to have you back whenever you're free. Discord is %s", name, DISCORD)
end

function Toolkit:NamesText(list, label)
    local names = {}
    for _, e in ipairs(list) do names[#names + 1] = e.name end
    return (label and (label .. ": ") or "") .. table.concat(names, ", ")
end

----------------------------------------------------------------------
-- Milestones: a month, three months, six months, a year, two years in the guild
----------------------------------------------------------------------
Toolkit.MILESTONES = { { 30, "1 month" }, { 91, "3 months" }, { 182, "6 months" }, { 365, "1 year" }, { 730, "2 years" } }

-- Milestones that fall from `before` days ago to `after` days ahead. delta is days until it (0 today).
function Toolkit:Milestones(before, after)
    local E = eko()
    if not E or not E.JoinedAt then return {} end
    local t = now()
    local out = {}
    for _, m in ipairs(self:Roster()) do
        local joined = E:JoinedAt(m.name)
        if joined then
            local age = math.floor((t - joined) / DAY)
            for _, ms in ipairs(self.MILESTONES) do
                local delta = ms[1] - age
                if delta >= -(before or 3) and delta <= (after or 7) then
                    out[#out + 1] = { name = m.name, class = m.class, label = ms[2], delta = delta, online = m.online,
                        joined = joined }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.delta ~= b.delta then return a.delta < b.delta end
        return a.name < b.name
    end)
    return out
end

-- A guild chat line for those whose milestone is today or just passed: 255 characters at most.
function Toolkit:MilestoneText(list)
    local bits = {}
    for _, e in ipairs(list) do
        if e.delta <= 0 then bits[#bits + 1] = e.name .. " (" .. e.label .. ")" end
    end
    if #bits == 0 then return nil end
    local line = "Shoutout to " .. table.concat(bits, ", ") .. " for hitting a milestone with the Outlaws. Glad you're here!"
    while #line > 255 and #bits > 1 do
        table.remove(bits)
        line = "Shoutout to " .. table.concat(bits, ", ") .. " and more for hitting a milestone with the Outlaws!"
    end
    return line
end

-- Once a day, for an officer: say in chat whose milestone is today.
function Toolkit:AnnounceMilestones()
    if not GuildOS:IsOfficer() then return end
    local t = self:DB()
    if not t then return end
    local day = date("%Y-%m-%d", now())
    if t.said.day == day then return end
    local today = {}
    for _, e in ipairs(self:Milestones(0, 0)) do today[#today + 1] = e.name .. " (" .. e.label .. ")" end
    t.said.day = day
    if #today > 0 then
        GuildOS:Print(string.format(L["Guild milestones today: %s. See Toolkit > Milestones."], table.concat(today, ", ")))
    end
end

-- The reminder an officer whispers to someone on an older OutlawOS: one in-game message, 255 or less.
function Toolkit:UpdateReminder()
    return string.format("Hey! OutlawOS has a newer version (%s) out. Grab the update from the link pinned in Discord so you don't miss the new screens and features.", GuildOS.VERSION or "?")
end

-- Once a day, for an officer: say in chat how many guildmates are behind.
function Toolkit:AnnounceBehind()
    if not GuildOS:IsOfficer() then return end
    -- Not on the Guild Master's characters: she hands out the updates (her request, Dec 11).
    local E = GuildOS.EKO
    if E and E.IsGMAccount and E.IsGMAccount() then return end
    local t = self:DB()
    if not t then return end
    local day = date("%Y-%m-%d", now())
    if t.said.behindDay == day then return end
    local behind = 0
    for _, p in ipairs(self:SyncReport().people or {}) do if p.behind then behind = behind + 1 end end
    t.said.behindDay = day
    if behind > 0 then
        GuildOS:Print(string.format(L["%d guildmates run an older OutlawOS. Toolkit > Health lists them with a whisper button."], behind))
    end
end

----------------------------------------------------------------------
-- Promotion queue: the checklist EKO keeps, plus trials that reached their review
----------------------------------------------------------------------
function Toolkit:PromotionQueue()
    local E = eko()
    local out, byName = {}, {}
    local roster = {}
    for _, m in ipairs(self:Roster()) do roster[m.name] = m end
    if E and E.Candidates then
        for _, c in ipairs(E:Candidates()) do
            local m = c.m
            local e = { name = m.name, full = m.full, class = m.class, rank = m.rank, rankIndex = m.rankIndex,
                level = m.level, online = m.online, days = c.days, gained = c.gained, clears = c.clears,
                bounty = c.bounty, lotw = c.lotw, why = { L["Checklist met"] } }
            out[#out + 1] = e
            byName[m.name] = e
        end
    end
    local TT = GuildOS.TrialTracker
    local trials = GuildOS.db and GuildOS.db.trials
    if TT and type(trials) == "table" then
        for key, trial in pairs(trials) do
            local ok, state = pcall(TT.GetState, TT, key)
            if ok and state == "review" then
                local n = short(key)
                local m = roster[n]
                if m then
                    local e = byName[n]
                    if not e then
                        e = { name = n, full = m.full, class = m.class, rank = m.rank, rankIndex = m.rankIndex,
                            level = m.level, online = m.online, days = 0, gained = 0, clears = 0, bounty = 0, why = {} }
                        out[#out + 1] = e
                        byName[n] = e
                    end
                    e.why[#e.why + 1] = L["Trial ready"]
                    local s = trial.sponsor
                    if s and s ~= "" and s ~= TT.AUTO_SPONSOR then e.sponsor = s end
                end
            end
        end
    end
    -- Sponsors for the checklist ones too, when their trial names one.
    if type(trials) == "table" then
        for key, trial in pairs(trials) do
            local e = byName[short(key)]
            local s = trial.sponsor
            if e and not e.sponsor and s and s ~= "" and (not TT or s ~= TT.AUTO_SPONSOR) then e.sponsor = s end
        end
    end
    table.sort(out, function(a, b)
        if #a.why ~= #b.why then return #a.why > #b.why end
        if a.online ~= b.online then return a.online and true or false end
        return a.name < b.name
    end)
    return out
end

-- The rank above a member's own (a lower index is a higher rank; GuildControlGetRankName counts from 1).
function Toolkit:NextRank(e)
    if e.rankIndex and e.rankIndex > 0 and GuildControlGetRankName then
        local name = GuildControlGetRankName(e.rankIndex)
        if name and name ~= "" then return name end
    end
    return nil
end

-- What to do in the game, written out: the rank change itself cannot be done from an addon.
function Toolkit:Steps(e)
    local to = self:NextRank(e) or L["the next rank"]
    return string.format(
        L["Promote %s to %s\n\n1. Open the game's guild window.\n2. Find %s in the roster.\n3. Right-click the name and choose Promote.\n4. Check the rank now reads %s.\n\nBlizzard blocks addons from changing ranks, so this one is done by hand."],
        e.name, to, e.name, to)
end

----------------------------------------------------------------------
-- Location of the Week: entries, checklist, mail, winners post, season board
----------------------------------------------------------------------
Toolkit.TIERS = { "easy", "medium", "hard" }
Toolkit.TIER_POINTS = { easy = 1, medium = 2, hard = 3 }
Toolkit.CHECKS = { { "shot", "Screenshot" }, { "loc", "Location" }, { "diff", "Right tier" } }

local function splitPrizes(text)
    local out = {}
    for part in tostring(text or ""):gmatch("[^,]+") do out[#out + 1] = trim(part) end
    return out
end

-- "1g 35s", "40s", "2g" -> copper
function Toolkit.ParseMoney(text)
    local total = 0
    local s = tostring(text or ""):lower()
    for digits, unit in s:gmatch("(%d+)%s*([gsc])") do
        local n = tonumber(digits)
        total = total + n * (unit == "g" and 10000 or unit == "s" and 100 or 1)
    end
    return total
end

function Toolkit.MoneyText(copper)
    copper = copper or 0
    local g, s = math.floor(copper / 10000), math.floor((copper % 10000) / 100)
    if g > 0 and s > 0 then return string.format("%dg %ds", g, s) end
    if g > 0 then return g .. "g" end
    return s .. "s"
end

-- The shared record of what officers ticked: { flags = { [week|tier|name] = {shot,loc,diff,mailed,mailedAt} },
-- weeks = { [week] = text } } (the posted text of each week seen, for history and the season board).
function Toolkit:Log()
    local E = eko()
    local db = E and E.DB and E:DB()
    local rec = db and db.shared and db.shared.lotwlog
    local data = rec and rec.data
    if type(data) ~= "table" then data = {} end
    data.flags = type(data.flags) == "table" and data.flags or {}
    data.weeks = type(data.weeks) == "table" and data.weeks or {}
    return data
end

-- The entries of one posted week's text: { key, tier, place, name, prize, flags... }.
function Toolkit:EntriesOf(week, text)
    local E = eko()
    local out = {}
    if not E or not text then return out end
    local spots = E:ParseLotw(text)
    local flags = self:Log().flags
    for _, tier in ipairs(self.TIERS) do
        local s = spots[tier]
        if s then
            local prizes = splitPrizes(s.prizes)
            for i, name in ipairs(s.finders) do
                local key = week .. "|" .. tier .. "|" .. name:lower()
                local f = flags[key] or {}
                out[#out + 1] = { key = key, week = week, tier = tier, place = i, name = name, prize = prizes[i] or "",
                    shot = f.shot and true or false, loc = f.loc and true or false, diff = f.diff and true or false,
                    mailed = f.mailed and true or false, mailedAt = f.mailedAt }
            end
        end
    end
    return out
end

-- This week's entries, and the week's record (nil when none is posted).
function Toolkit:LotwEntries()
    local E = eko()
    local l = E and E.Lotw and E:Lotw()
    if not l then return {}, nil end
    return self:EntriesOf(l.week, l.text), l
end

function Toolkit:Missing(entry)
    local out = {}
    for _, c in ipairs(self.CHECKS) do
        if not entry[c[1]] then out[#out + 1] = c[2]:lower() end
    end
    return out
end

-- Save a tick (or the mail mark) and keep this week's text for the history. Officers only.
function Toolkit:SetFlag(key, flag, value)
    local E = eko()
    if not E or not E.SetShared then return false end
    local log = self:Log()
    local copy = { flags = {}, weeks = {} }
    for k, v in pairs(log.flags) do
        local f = {}
        for a, b in pairs(v) do f[a] = b end
        copy.flags[k] = f
    end
    for k, v in pairs(log.weeks) do copy.weeks[k] = v end
    local f = copy.flags[key] or {}
    f[flag] = value and true or nil
    if flag == "mailed" then f.mailedAt = value and now() or nil end
    copy.flags[key] = next(f) and f or nil
    local l = E:Lotw()
    if l then copy.weeks[l.week] = l.text end
    -- Keep half a year of weeks.
    local keep, weeks = {}, {}
    for w in pairs(copy.weeks) do weeks[#weeks + 1] = w end
    table.sort(weeks, function(a, b) return a > b end)
    for i = 1, math.min(#weeks, 26) do keep[weeks[i]] = copy.weeks[weeks[i]] end
    copy.weeks = keep
    return E:SetShared("lotwlog", copy)
end

-- Make sure this week's text is in the history even before anybody ticks anything (officers only).
function Toolkit:ArchiveWeek()
    local E = eko()
    local l = E and E.Lotw and E:Lotw()
    if not l or not GuildOS:IsOfficer() then return end
    if self:Log().weeks[l.week] == l.text then return end
    local copy = { flags = self:Log().flags, weeks = {} }
    for k, v in pairs(self:Log().weeks) do copy.weeks[k] = v end
    copy.weeks[l.week] = l.text
    E:SetShared("lotwlog", copy)
end

-- Prizes not yet mailed, over every week kept: the weeks' entries with a prize and no mail mark.
function Toolkit:Unmailed()
    local out, total = {}, 0
    local log = self:Log()
    local texts, weeks = {}, {}
    for w, text in pairs(log.weeks) do texts[w] = text end
    local E = eko()
    local cur = E and E.Lotw and E:Lotw()
    if cur then texts[cur.week] = cur.text end
    for w in pairs(texts) do weeks[#weeks + 1] = w end
    table.sort(weeks, function(a, b) return a > b end)
    for _, w in ipairs(weeks) do
        for _, e in ipairs(self:EntriesOf(w, texts[w])) do
            if e.prize ~= "" and not e.mailed then
                out[#out + 1] = e
                total = total + self.ParseMoney(e.prize)
            end
        end
    end
    return out, total
end

-- The winners as a Discord post and as one guild chat line of 255 characters at most.
function Toolkit:WinnersPost()
    local entries, l = self:LotwEntries()
    if not l or #entries == 0 then return nil end
    local E = eko()
    local spots = E:ParseLotw(l.text)
    local PLACES = { "1st", "2nd", "3rd" }
    local post = { "**Location of the Week" .. (spots.theme and (": " .. spots.theme) or "") .. "**", "" }
    local game = {}
    for _, tier in ipairs(self.TIERS) do
        local mine = {}
        for _, e in ipairs(entries) do if e.tier == tier then mine[#mine + 1] = e end end
        if #mine > 0 then
            post[#post + 1] = "**" .. tier:sub(1, 1):upper() .. tier:sub(2) .. "**"
            local names = {}
            for _, e in ipairs(mine) do
                post[#post + 1] = (PLACES[e.place] or (e.place .. "th")) .. ": " .. e.name .. (e.prize ~= "" and (" (" .. e.prize .. ")") or "")
                names[#names + 1] = e.name
            end
            post[#post + 1] = ""
            game[#game + 1] = tier:sub(1, 1):upper() .. tier:sub(2) .. ": " .. table.concat(names, ", ")
        end
    end
    post[#post + 1] = "Congrats to everyone who found a spot! Prizes go out by mail. New spots drop Friday."
    local line = "Location of the Week winners! " .. table.concat(game, ". ") .. ". Congrats, prizes are in the mail!"
    if #line > 255 then line = "Location of the Week winners are posted in Discord, congrats to every finder! " .. DISCORD end
    return table.concat(post, "\n"), line
end

-- Season board: finds and points per finder. `mode` "month" (this month's weeks), "last" (last month), "all".
function Toolkit:Leaderboard(mode)
    local log = self:Log()
    local E = eko()
    local cur = E and E.Lotw and E:Lotw()
    local weeks = {}
    for w, text in pairs(log.weeks) do weeks[w] = text end
    if cur then weeks[cur.week] = cur.text end
    local t = now()
    local thisMonth = date("%Y-%m", t)
    local lastMonth = date("%Y-%m", t - 31 * DAY)
    local rows = {}
    local function row(name)
        rows[name] = rows[name] or { name = name, finds = 0, points = 0, golds = 0 }
        return rows[name]
    end
    for w, text in pairs(weeks) do
        local month = date("%Y-%m", w)
        if mode == "all" or (mode == "last" and month == lastMonth) or (mode ~= "all" and mode ~= "last" and month == thisMonth) then
            for _, e in ipairs(self:EntriesOf(w, text)) do
                local r = row(e.name)
                r.finds = r.finds + 1
                r.points = r.points + (self.TIER_POINTS[e.tier] or 1)
                if e.place == 1 then r.golds = r.golds + 1 end
            end
        end
    end
    -- All time: the shared tally holds finds from before the history began.
    if mode == "all" and E and E.LotwFinds then
        local l = E:DB() and E:DB().shared and E:DB().shared.lotw
        -- The synced tally and the tracker's winners, the larger for each name (a week never typed in still counts).
        local tallies = { (l and l.data and l.data.tally) or (l and l.tally) or {}, E.LOTW_TALLY_SEED or {} }
        for _, tally in ipairs(tallies) do
            for name, n in pairs(tally) do
                if n > 0 then
                    local r = row(name)
                    if r.finds < n then r.finds = n end
                end
            end
        end
    end
    local out = {}
    for _, r in pairs(rows) do out[#out + 1] = r end
    table.sort(out, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        if a.finds ~= b.finds then return a.finds > b.finds end
        return a.name < b.name
    end)
    return out
end

----------------------------------------------------------------------
-- Bounty Board history: the weeks the guild cleared board dungeons, from the journal
----------------------------------------------------------------------
function Toolkit:RememberBoard()
    local E = eko()
    local t = self:DB()
    if not E or not t or not E.Bounties then return end
    local b = E:Bounties()
    if b and b.text and b.text ~= "" and b.week then t.bountyBoards[b.week] = b.text end
end

function Toolkit:BountyHistory(maxWeeks)
    local E = eko()
    local t = self:DB()
    if not E or not t or not E.Runs then return {} end
    self:RememberBoard()
    local byWeek = {}
    for _, r in ipairs(E:Runs(0, function(e) return e.data and e.data.onBoard end)) do
        local w = E:WeekStart(r.at)
        local rec = byWeek[w]
        if not rec then
            rec = { week = w, runs = 0, who = {}, dungeons = {}, board = t.bountyBoards[w] }
            byWeek[w] = rec
        end
        rec.runs = rec.runs + 1
        rec.dungeons[r.name] = (rec.dungeons[r.name] or 0) + 1
        for _, n in ipairs(r.who) do rec.who[n] = (rec.who[n] or 0) + 1 end
    end
    local out = {}
    for _, rec in pairs(byWeek) do
        local top, topN = nil, 0
        local people = 0
        for n, c in pairs(rec.who) do
            people = people + 1
            if c > topN or (c == topN and top and n < top) then top, topN = n, c end
        end
        rec.people, rec.top, rec.topCount = people, top, topN
        out[#out + 1] = rec
    end
    table.sort(out, function(a, b) return a.week > b.week end)
    while #out > (maxWeeks or 12) do table.remove(out) end
    return out
end

----------------------------------------------------------------------
-- Sync report: what the officer sync sent and received, and who runs which version
----------------------------------------------------------------------
local function versionNumber(v)
    local n = 0
    for part in tostring(v or ""):gmatch("%d+") do n = n * 1000 + tonumber(part) end
    return n
end
Toolkit.VersionNumber = versionNumber

function Toolkit:SyncReport()
    local S = GuildOS.SyncService
    local st = S and S.stats or { byDomain = {}, stale = 0 }
    local domains = {}
    for dom, d in pairs(st.byDomain or {}) do
        domains[#domains + 1] = { dom = dom, sent = d.sent or 0, recv = d.recv or 0, lastSend = d.lastSend,
            lastRecv = d.lastRecv, lastFrom = d.lastFrom, dropped = d.dropped or 0 }
    end
    table.sort(domains, function(a, b)
        local ta, tb = math.max(a.lastSend or 0, a.lastRecv or 0), math.max(b.lastSend or 0, b.lastRecv or 0)
        if ta ~= tb then return ta > tb end
        return a.dom < b.dom
    end)
    -- Who runs another version: officers first, those behind marked.
    local mine = versionNumber(GuildOS.VERSION)
    local people = {}
    for _, m in ipairs(self:Roster()) do
        local key = GuildOS.GetPlayerKey and GuildOS:GetPlayerKey(m.name, GetRealmName and GetRealmName() or "") or m.name
        local rec = GuildOS.db and GuildOS.db.members and (GuildOS.db.members[key] or GuildOS.db.members[m.name])
        local v = rec and rec.addonVersion
        if v and v ~= GuildOS.VERSION then
            people[#people + 1] = { name = m.name, version = v, behind = versionNumber(v) < mine, online = m.online,
                officer = GuildOS.IsOfficerByName and GuildOS:IsOfficerByName(m.name) or false }
        end
    end
    table.sort(people, function(a, b)
        if a.officer ~= b.officer then return a.officer end
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    return { lastSend = st.lastSend, lastRecv = st.lastRecv, stale = st.stale or 0, domains = domains,
        people = people, version = GuildOS.VERSION }
end

-- "12m ago", "3h ago", "never" for a server time.
function Toolkit.Ago(ts)
    if not ts then return L["never"] end
    local d = math.max(0, now() - ts)
    if d < 90 then return L["just now"] end
    if d < 5400 then return string.format("%dm ago", math.floor(d / 60 + 0.5)) end
    if d < 172800 then return string.format("%dh ago", math.floor(d / 3600 + 0.5)) end
    return string.format("%dd ago", math.floor(d / 86400 + 0.5))
end

----------------------------------------------------------------------
-- The Outlaw record on a member's card (#10): a few lines from what the guild tools already keep
----------------------------------------------------------------------
function Toolkit:Record(name, level)
    local E = eko()
    name = short(name)
    if not (E and name) then return nil end
    local lines = {}
    local joined = E.JoinedAt and E:JoinedAt(name)
    if joined then
        local days = math.floor((now() - joined) / DAY)
        lines[#lines + 1] = string.format(L["In the guild since %s (%d days)"], date("%b %d, %Y", joined), days)
    end
    local first = E.FirstLevel and level and E:FirstLevel(name, level)
    if first and level and level > first then
        lines[#lines + 1] = string.format(L["Level %d when first seen, %d now"], first, level)
    end
    local score, st = 0, nil
    if E.Notoriety then score, st = E:Notoriety(name, level or 0) end
    local clears = st and st.clears or (E.DungeonClears and E:DungeonClears(name)) or 0
    local finds = E.LotwFinds and E:LotwFinds(name) or 0
    local bounty = E.BountyDoneBy and E:BountyDoneBy(name) or 0
    lines[#lines + 1] = string.format(L["Dungeon clears: %d  |  Bounty clears this week: %d  |  Location of the Week finds: %d"], clears, bounty, finds)
    if score and score > 0 then
        lines[#lines + 1] = string.format(L["Notoriety %d"], score) .. (E.LevelLabel and ("  -  " .. E:LevelLabel(score)) or "")
    end
    local lo = GuildOS.db and GuildOS.db.ekoLastOnline and GuildOS.db.ekoLastOnline[name]
    if lo and lo.zone and lo.zone ~= "" then
        lines[#lines + 1] = string.format(L["Last seen in %s (%s)"], lo.zone, self.Ago(lo.zoneAt))
    end
    if GuildOS:IsOfficer() then
        for _, e in ipairs(self:PromotionQueue()) do
            if e.name == name then
                lines[#lines + 1] = "|cff66dd66" .. L["Ready for promotion: "] .. table.concat(e.why, ", ") .. "|r"
                break
            end
        end
    end
    return lines
end

----------------------------------------------------------------------
-- One player's characters side by side (#39): level, class and professions of a main and its alts
----------------------------------------------------------------------
function Toolkit:AltOverview(key)
    local keys = GuildOS.GetLinkedChars and GuildOS:GetLinkedChars(key) or {}
    if #keys < 2 then return nil end
    local out = {}
    for _, k in ipairs(keys) do
        local name = short(k)
        local rec = GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(name)
        local stored = GuildOS.db and GuildOS.db.members and GuildOS.db.members[k] or {}
        local profs = {}
        for _, p in ipairs((rec and rec.professions) or stored.professions or {}) do
            profs[#profs + 1] = p.rank and string.format("%s %d", L[p.name] or p.name, p.rank) or (L[p.name] or p.name)
        end
        out[#out + 1] = { key = k, name = name, class = (rec and rec.class) or stored.class,
            level = (rec and rec.level) or stored.level or 0, online = rec and rec.isOnline,
            here = rec ~= nil, profs = #profs > 0 and table.concat(profs, ", ") or "" }
    end
    table.sort(out, function(a, b) if a.level ~= b.level then return a.level > b.level end return a.name < b.name end)
    return out
end

----------------------------------------------------------------------
-- Login: milestones today, the board remembered, this week's LotW kept
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(45, function()
        GuildOS:SafeCall(function()
            Toolkit:AnnounceMilestones()
            Toolkit:AnnounceBehind()
            Toolkit:RememberBoard()
            Toolkit:ArchiveWeek()
        end)
    end)
end)
