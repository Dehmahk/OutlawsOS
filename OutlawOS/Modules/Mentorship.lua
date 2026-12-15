----------------------------------------------------------------------
-- Guild OS - Mentorship
-- Members apply to be a Mentor; only the Guild Master approves (the mark is the officers' "roles" record, so
-- the chat badge, the Leadership page and the Online Leaders list pick it up). A newer member asks for a
-- Mentor; a Mentor takes the request and the two are paired. A pair keeps a checklist of what to teach and
-- a log of sessions. Mentors earn Mentor points (shown on the Mentorship tab) and the same points
-- count toward their Notoriety.
--
-- Everyone holds the same records. Members write only their own (a request, an application, their side of a
-- pair); each record carries a revision and the newest wins. A client that logs in late asks the guild and
-- whoever holds something newer answers (the same catch-up the other shared records use).
----------------------------------------------------------------------
local M = {}
GuildOS.Mentorship = M

M.MAX_MENTEES   = 5     -- a Mentor's active mentees
M.MAX_LOGS_DAY  = 1     -- sessions that count per pair per day
M.MAX_LOGS_PAIR = 10    -- sessions that count in all for one pair
M.LEVEL_CAP     = 30    -- levels gained that count toward a pair's points
M.GRADUATE_PTS  = 10    -- a pair that finishes
M.SESSION_PTS   = 2
M.CHECK_PTS     = 1
M.NOTE_MAX      = 140

-- What a Mentor teaches, in a sensible order: the checklist a pair ticks off.
M.CHECKLIST = {
    { key = "tour",    text = "Guild tour: OutlawOS, the Discord invite and /register, the guild bank", lvl = 1, title = "Guild Tour",
      how = "Learn where to find OutlawOS, the Discord invite and /register, and how to use the guild bank." },
    { key = "code",    text = "The Outlaw Code and chat rules", lvl = 1, title = "The Outlaw Code",
      how = "Walk through About the Outlaws: the Code, chat manners and who to ask for what." },
    { key = "prof",    text = "Picking two professions and crafting something together", lvl = 5, title = "Professions",
      how = "Help them pick two professions that suit their class and make something together." },
    { key = "quest",   text = "A good leveling route and the best quests", lvl = 5, title = "Questing",
      how = "Share a leveling route for their level and the quests worth doing." },
    { key = "gear",    text = "Gear basics: the stats that matter, cheap enchants, what to skip", lvl = 10, title = "Gear Basics",
      how = "What stats matter for their class, cheap enchants, and which upgrades to chase." },
    { key = "group",   text = "Finding groups: Group Up, the LFG channel, asking in guild chat", lvl = 10, title = "Finding Groups",
      how = "Group Up, the LFG channel, and how to ask in guild chat." },
    { key = "dungeon", text = "Running a first dungeon together. A Bounty Board dungeon also earns raffle entries.", lvl = 15, title = "A First Dungeon",
      how = "Run a dungeon at their level with them; a Bounty Board one earns raffle entries too." },
    { key = "roles",   text = "Their role, meaning what a tank, healer or damage dealer does", lvl = 20, title = "Their Role",
      how = "What their role does in a group, and how to set their main spec with /mychar." },
    { key = "raid",    text = "Raid basics and signing up on the Calendar", lvl = 50, title = "Raid Basics",
      how = "Raids Open on the Now tab, signing up on the Calendar, and what to bring." },
    { key = "trial",   text = "Finishing the trial and getting promoted to Outlaw", lvl = 1, title = "Becoming an Outlaw",
      how = "The trial's rules (Ready for Outlaw), and the promotion itself." },
}
-- Officers can add items of their own (shared record "mentorextra"): x1 .. x12, read whenever the list is.
M.EXTRA_MAX = 12
function M:Extras()
    local E = GuildOS.EKO
    local rec = E and E.GetShared and E:GetShared("mentorextra")
    local out = {}
    if type(rec) == "table" then
        for i = 1, M.EXTRA_MAX do
            local it = rec["x" .. i]
            if type(it) == "table" and type(it.text) == "string" and it.text ~= "" then
                out[#out + 1] = { key = "x" .. i, text = it.text:sub(1, 80), lvl = tonumber(it.lvl) or 1, custom = true }
            end
        end
    end
    return out
end
-- The whole list, base and officers', by level.
function M:Checklist()
    local out = {}
    for i, c in ipairs(M.CHECKLIST) do out[#out + 1] = c; c._o = i end
    for i, c in ipairs(self:Extras()) do c._o = 100 + i; out[#out + 1] = c end
    table.sort(out, function(a, b)
        if (a.lvl or 1) ~= (b.lvl or 1) then return (a.lvl or 1) < (b.lvl or 1) end
        return (a._o or 0) < (b._o or 0)
    end)
    return out
end
function M:SetExtra(i, text, lvl)
    local E = GuildOS.EKO
    if not (E and E.SetShared and GuildOS:IsOfficer()) then return false, "Officers only." end
    local cur = E:GetShared("mentorextra")
    local map = {}
    if type(cur) == "table" then for k, v in pairs(cur) do map[k] = v end end
    if not i then
        for n = 1, M.EXTRA_MAX do if not map["x" .. n] then i = n break end end
        if not i then return false, "The list is full (" .. M.EXTRA_MAX .. " extra items)." end
    end
    map["x" .. i] = (text and text ~= "") and { text = tostring(text):gsub("[%c|]", " "):sub(1, 80), lvl = tonumber(lvl) or 1 } or nil
    return E:SetShared("mentorextra", map)
end
M.CHECK_KEYS = setmetatable({}, { __index = function(_, k)
    if type(k) ~= "string" or not k:match("^x%d+$") then return nil end
    for _, c in ipairs(M:Extras()) do if c.key == k then return c.text end end
    return nil
end })
for _, c in ipairs(M.CHECKLIST) do rawset(M.CHECK_KEYS, c.key, c.text) end

-- What a member asks help with, and what a Mentor offers to teach.
M.NEEDS = {
    { key = "lvl",   text = "Leveling" },
    { key = "dng",   text = "Dungeons" },
    { key = "prof",  text = "Professions" },
    { key = "raid",  text = "Raid prep" },
    { key = "q",     text = "General questions" },
}
M.TAGS = {
    { key = "lvl",   text = "Leveling" },
    { key = "dng",   text = "Dungeons" },
    { key = "tank",  text = "Tanking" },
    { key = "heal",  text = "Healing" },
    { key = "prof",  text = "Professions" },
    { key = "raid",  text = "Raids" },
    { key = "gold",  text = "Gold" },
    -- 1.51.58: newbie questions and general WoW help (Yixil's ask), the Mentor side of the mentee's "General questions".
    { key = "q",     text = "General questions" },
}
local NEED_OK, TAG_OK = {}, {}
for _, n in ipairs(M.NEEDS) do NEED_OK[n.key] = n.text end
for _, n in ipairs(M.TAGS) do TAG_OK[n.key] = n.text end
M.NEED_TEXT, M.TAG_TEXT = NEED_OK, TAG_OK
-- "lvl,dng" kept to the known keys.
local function cleanList(s, ok)
    if type(s) ~= "string" then return nil end
    local out = {}
    for k in s:gmatch("[^,]+") do if ok[k] then out[#out + 1] = k end end
    return #out > 0 and table.concat(out, ",") or nil
end
M.CleanNeeds = function(s) return cleanList(s, NEED_OK) end
M.CleanTags = function(s) return cleanList(s, TAG_OK) end
function M.ListText(s, map)
    local out = {}
    for k in tostring(s or ""):gmatch("[^,]+") do if map[k] then out[#out + 1] = map[k] end end
    return table.concat(out, ", ")
end

-- The kinds of session a Mentor can log.
M.SESSION_KINDS = {
    { key = "chat",    text = "Talked it through" },
    { key = "dungeon", text = "Ran a dungeon" },
    { key = "quest",   text = "Quested together" },
    { key = "prof",    text = "Professions help" },
    { key = "gear",    text = "Gear help" },
    { key = "other",   text = "Something else" },
}
M.KIND_TEXT = {}
for _, k in ipairs(M.SESSION_KINDS) do M.KIND_TEXT[k.key] = k.text end

-- Mentor ranks by points.
M.LADDER = {
    { 0,   "Guide" },
    { 25,  "Trusted Guide" },
    { 75,  "Master Guide" },
    { 150, "Pathfinder" },
    { 250, "Mentor Legend" },
}

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------
local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^%-]+)") or n
end
M.short = short

local function now() return (GetServerTime and GetServerTime()) or time() end
local seq = 0
-- A revision: the time, then a counter, so two writes in one second still order.
local function newRev()
    seq = (seq + 1) % 100
    return now() * 100 + seq
end

local function me() return short((UnitName and UnitName("player")) or "") end

local function cleanNote(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("[%c|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
    if #s > M.NOTE_MAX then s = s:sub(1, M.NOTE_MAX) end
    return s
end
M.CleanNote = cleanNote

function M:DB()
    local db = GuildOS.db
    if not db then return nil end
    db.mentorship = db.mentorship or {}
    local d = db.mentorship
    d.reqs  = d.reqs  or {}   -- [mentee lower] = { mentee, note, st = "open"|"closed", rev }
    d.pairs = d.pairs or {}   -- [mentee lower] = { mentee, mentor, startLevel, at, st = "active"|"ended"|"graduated", endedAt, rev }
    d.logs  = d.logs  or {}   -- [id] = { id, mentor, mentee, kind, note, at, rev }
    d.checks = d.checks or {} -- [mentee lower] = { [key] = { on = bool, at, by, rev } }
    d.apps  = d.apps  or {}   -- [name lower] = { name, note, level, class, st = "open"|"declined"|"approved", at, rev }
    d.lastRev = d.lastRev or 0
    return d
end

local function key(n) return n and short(n):lower() end
M.key = key

-- The same character? Names with a space ("Invictus Dawnwalker") often come through as the first part alone
-- ("Invictus"): from the game's own name for the player and from the sender of a message. A pair an officer
-- made holds the whole names, so the first name alone has to match it too.
function M.Same(a, b)
    if not a or not b then return false end
    local ka, kb = key(a), key(b)
    if not ka or not kb then return false end
    if ka == kb then return true end
    if not ka:find(" ") and kb:match("^(%S+)") == ka then return true end
    if not kb:find(" ") and ka:match("^(%S+)") == kb then return true end
    return key(M:FullName(a)) == key(M:FullName(b))
end
local same = M.Same

----------------------------------------------------------------------
-- Who is who
----------------------------------------------------------------------
-- A Mentor: marked by an officer (the shared "roles" record).
function M:IsMentor(name)
    if not (GuildOS.AssignedRole and name) then return false end
    if GuildOS:AssignedRole(short(name)) == "Mentor" then return true end
    local full = self:FullName(name)
    return full ~= short(name) and GuildOS:AssignedRole(full) == "Mentor" or false
end

-- The Guild Master: rank 0. Only this rank approves applications.
function M:IsGM()
    if not (IsInGuild and IsInGuild()) then return false end
    local _, _, idx = GetGuildInfo("player")
    return idx == 0
end

function M:IsGMByName(name)
    return GuildOS.HasRankUpToByName and GuildOS:HasRankUpToByName(name, 0) or false
end

local function isOfficerName(name)
    return GuildOS.IsOfficerByName and GuildOS:IsOfficerByName(name) or false
end

-- The roster entry of a character: level, class, online.
function M:Member(name)
    local E = GuildOS.EKO
    local roster = E and E.Roster and E:Roster() or nil
    if not roster or not name then return nil end
    local n = short(name)
    if roster[n] then return roster[n] end
    -- The same name in other letter case: the shared roles record keeps its names in lower case
    -- ("ceto stormcaller"), the roster in the game's ("Ceto Stormcaller").
    local ln = n:lower()
    for rn, m in pairs(roster) do
        if type(rn) == "string" and rn:lower() == ln then return m end
    end
    -- A character known by its first name only ("Invictus") while the roster has the whole name
    -- ("Invictus Dawnwalker"): the one roster name that starts with it.
    local lo, hits = n:lower() .. " ", {}
    for rn, m in pairs(roster) do
        if type(rn) == "string" and rn:lower():sub(1, #lo) == lo then hits[#hits + 1] = m end
    end
    if #hits <= 1 then return hits[1] end
    -- Two characters share the first name ("Invictus Dawnwalker", "Invictus Gauge"): the one whose class and
    -- level match what that character sent with its application or request.
    local d = self:DB()
    local rec = d and (d.apps[n:lower()] or d.reqs[n:lower()])
    if not rec then return nil end
    local best, bestD
    for _, m in ipairs(hits) do
        if not rec.class or m.class == rec.class then
            local dl = math.abs((tonumber(m.level) or 0) - (tonumber(rec.level) or 0))
            if not bestD or dl < bestD then best, bestD = m, dl end
        end
    end
    return best
end
-- The roster's name for someone (the whole name when only the first was given).
function M:FullName(name)
    local m = self:Member(name)
    return (m and m.name) or short(name)
end

function M:LevelOf(name)
    local m = self:Member(name)
    return m and tonumber(m.level) or nil
end

function M:MainOf(name)
    local E = GuildOS.EKO
    if E and E.MainOf then
        local ok, main = pcall(E.MainOf, E, short(name))
        if ok and type(main) == "string" and main ~= "" then return main end
    end
    return short(name)
end

----------------------------------------------------------------------
-- Reading the records
----------------------------------------------------------------------
function M:PairOf(mentee)
    local d = self:DB()
    if not d or not mentee then return nil end
    local k = key(mentee)
    local p = d.pairs[k]
    -- Records are filed under the name the character's own client knows; that can be the first name only.
    if not p then local first = short(mentee):match("^(%S+)%s") if first then p = d.pairs[first:lower()] end end
    -- ...or the whole name (an officer's pairing) while this is the first name alone
    if not p then local full = key(self:FullName(mentee)); if full and full ~= k then p = d.pairs[full] end end
    if not p and k and not k:find(" ") then
        local found, act = {}, {}
        for kk, pp in pairs(d.pairs) do
            if type(kk) == "string" and kk:find(" ") and kk:match("^(%S+)") == k then
                found[#found + 1] = pp
                if pp.st == "active" then act[#act + 1] = pp end
            end
        end
        if #act == 1 then p = act[1] elseif #act == 0 and #found == 1 then p = found[1] end
    end
    return p
end

function M:ActivePairOf(mentee)
    local p = self:PairOf(mentee)
    return (p and p.st == "active") and p or nil
end

-- The active pairs a Mentor has, by mentee name.
function M:MenteesOf(mentor)
    local d, out = self:DB(), {}
    if not d then return out end
    local k = key(self:FullName(mentor))
    for _, p in pairs(d.pairs) do
        if p.st == "active" and key(self:FullName(p.mentor)) == k then out[#out + 1] = p end
    end
    table.sort(out, function(a, b) return (a.mentee or "") < (b.mentee or "") end)
    return out
end

function M:MyActivePair()
    local n = me()
    local p = self:ActivePairOf(n)
    if p then return p, "mentee" end
    local list = self:MenteesOf(n)
    if #list > 0 then return list[1], "mentor" end
    return nil
end

function M:OpenRequests()
    local d, out = self:DB(), {}
    if not d then return out end
    for _, r in pairs(d.reqs) do
        if r.st == "open" and not self:ActivePairOf(r.mentee) then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.rev or 0) < (b.rev or 0) end)
    return out
end

function M:MyRequest()
    local d = self:DB()
    local r = d and d.reqs[key(me())]
    return (r and r.st == "open") and r or nil
end

function M:OpenApplications()
    local d, out = self:DB(), {}
    if not d then return out end
    for _, a in pairs(d.apps) do
        if a.st == "open" and not self:IsMentor(a.name) then out[#out + 1] = a end
    end
    table.sort(out, function(a, b) return (a.rev or 0) < (b.rev or 0) end)
    return out
end

function M:MyApplication()
    local d = self:DB()
    return d and d.apps[key(me())] or nil
end

-- A pair's ticked steps. They can sit under the whole name and under the first name alone (each side filed them
-- under the name it knew): both are read, the newer tick of each step winning.
function M:Checks(mentee)
    local d = self:DB()
    if not d or not mentee then return {} end
    local keys, seen = {}, {}
    local function add(k) if k and not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    add(key(mentee))
    local p = self:PairOf(mentee)
    if p then add(key(p.mentee)); add((key(p.mentee) or ""):match("^(%S+)")) end
    add(key(self:FullName(mentee)))
    if #keys == 1 then return d.checks[keys[1]] or {} end
    local out = {}
    for _, k in ipairs(keys) do
        for ck, c in pairs(d.checks[k] or {}) do
            if not out[ck] or (c.rev or 0) > (out[ck].rev or 0) then out[ck] = c end
        end
    end
    return out
end

function M:CheckedCount(mentee)
    local n = 0
    for k, c in pairs(self:Checks(mentee)) do
        if c.on and M.CHECK_KEYS[k] then n = n + 1 end
    end
    return n
end

-- The sessions of a pair, newest first.
function M:LogsOf(mentee, mentor)
    local d, out = self:DB(), {}
    if not d then return out end
    local km, kr = key(mentee), key(mentor)
    for _, l in pairs(d.logs) do
        if not l.gone and (not km or same(l.mentee, mentee)) and (not kr or same(l.mentor, mentor)) then out[#out + 1] = l end
    end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

-- The newest things that happened across the guild's pairs, newest first: sessions, teach-list steps,
-- pairings and endings. Each row: { at, who (the mentee), action, detail }.
function M:Activity(limit)
    local d, out = self:DB(), {}
    if not d then return out end
    for _, l in pairs(d.logs) do
        if not l.gone then
            local note = (l.note and l.note ~= "") and (": " .. l.note) or ""
            out[#out + 1] = { at = l.at or 0, who = l.mentee, mentor = l.mentor, action = "Session", detail = (M.KIND_TEXT[l.kind] or "Session") .. note }
        end
    end
    for mk, cks in pairs(d.checks) do
        for ck, c in pairs(cks) do
            if c.on and M.CHECK_KEYS[ck] then
                local short = M.CHECK_KEYS[ck]:match("^[^:]+") or M.CHECK_KEYS[ck]
                local pr = d.pairs[mk]
                out[#out + 1] = { at = c.at or 0, who = c.mentee or mk, mentor = pr and pr.mentor, action = "Teach step", detail = "Completed: " .. short }
            end
        end
    end
    for _, p in pairs(d.pairs) do
        out[#out + 1] = { at = p.at or 0, who = p.mentee, mentor = p.mentor, action = "Paired", detail = "With " .. tostring(p.mentor) }
        if p.endedAt and (p.st == "graduated" or p.st == "ended") then
            out[#out + 1] = { at = p.endedAt, who = p.mentee, mentor = p.mentor, action = p.st == "graduated" and "Graduated" or "Ended",
                detail = p.st == "graduated" and "Completed mentorship" or "Mentorship ended" }
        end
    end
    -- 1.51.28: applications and requests too.
    for _, a in pairs(d.apps) do
        if a.at then
            out[#out + 1] = { at = a.at, who = a.name, mentor = a.name, action = "Applied", detail = "To be a Mentor" }
            if a.st ~= "open" and a.rev then
                out[#out + 1] = { at = math.floor(a.rev / 100), who = a.name, mentor = a.name,
                    action = a.st == "approved" and "Approved" or "Declined", detail = a.st == "approved" and "Now a Mentor" or "Application declined" }
            end
        end
    end
    for _, r in pairs(d.reqs) do
        if r.st == "open" and r.rev then
            out[#out + 1] = { at = math.floor(r.rev / 100), who = r.mentee, action = "Asked", detail = "For a Mentor"
                .. ((r.needs and r.needs ~= "") and (": " .. M.ListText(r.needs, M.NEED_TEXT)) or "") }
        end
    end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    if limit then for i = #out, limit + 1, -1 do out[i] = nil end end
    return out
end

-- Every Mentor: { name, class, online, level, mentees, tags, note }, online first.
function M:Mentors()
    local out, seen = {}, {}
    local E = GuildOS.EKO
    local roles = E and E.GetShared and E:GetShared("roles")
    local d = self:DB()
    if type(roles) ~= "table" then return out end
    for lname, role in pairs(roles) do
        local m = role == "Mentor" and self:Member(lname) or nil
        local name = (m and m.name) or lname
        if role == "Mentor" and not seen[name:lower()] then
            seen[name:lower()] = true
            local app = d and (d.apps[key(name)] or d.apps[key(lname)])
            out[#out + 1] = { name = name, class = m and m.class, online = m and m.online, level = m and tonumber(m.level),
                mentees = #self:MenteesOf(name), tags = app and app.tags, inGuild = m ~= nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online and true or false end
        return a.name < b.name
    end)
    return out
end

-- The guild's mentorship at a glance.
function M:Glance()
    local d = self:DB()
    local g = { pairs = 0, unmentored = 0, unmentoredOnline = {}, grads = 0, requests = #self:OpenRequests(), apps = #self:OpenApplications() }
    if not d then return g end
    local since = M.MonthStart and M.MonthStart() or 0
    for _, p in pairs(d.pairs) do
        if p.st == "active" then g.pairs = g.pairs + 1 end
        if p.st == "graduated" and (p.endedAt or 0) >= since then g.grads = g.grads + 1 end
    end
    local E = GuildOS.EKO
    local roster = E and E.Roster and E:Roster() or {}
    local alts = (GuildOS.db and GuildOS.db.altLinks) or {}
    for name, m in pairs(roster) do
        if m.rank == "Recruit" and not self:ActivePairOf(name) then
            local isAlt = false
            for k in pairs(alts) do if short(k) == name then isAlt = true break end end
            if not isAlt then
                g.unmentored = g.unmentored + 1
                if m.online then g.unmentoredOnline[#g.unmentoredOnline + 1] = name end
            end
        end
    end
    table.sort(g.unmentoredOnline)
    return g
end

-- The best Mentors for a request: online, room for one more, the same class, what they teach.
function M:Matches(req, n)
    local out = {}
    local needs = {}
    for k in tostring(req and req.needs or ""):gmatch("[^,]+") do needs[k] = true end
    for _, mt in ipairs(self:Mentors()) do
        if mt.inGuild and mt.mentees < M.MAX_MENTEES and key(mt.name) ~= key(req and req.mentee) then
            local score = (mt.online and 3 or 0) + ((req and req.class and mt.class == req.class) and 2 or 0)
            for k in tostring(mt.tags or ""):gmatch("[^,]+") do if needs[k] then score = score + 1 end end
            if needs.lvl or needs.q then score = score + 0.5 end
            score = score - mt.mentees * 0.25
            out[#out + 1] = { m = mt, score = score }
        end
    end
    table.sort(out, function(a, b) return a.score > b.score end)
    local res = {}
    for i = 1, math.min(n or 3, #out) do res[i] = out[i].m end
    return res
end

-- When a pair last did something (a session, a tick or the pairing itself).
function M:LastActive(p)
    local t = p.at or 0
    for _, l in ipairs(self:LogsOf(p.mentee, p.mentor)) do if (l.at or 0) > t then t = l.at end end
    for _, c in pairs(self:Checks(p.mentee)) do if (c.at or 0) > t then t = c.at end end
    return t
end

----------------------------------------------------------------------
-- Points
----------------------------------------------------------------------
-- Sessions that count: no more than MAX_LOGS_DAY a day for one pair.
local function countedLogs(list)
    local perDay, counted = {}, {}
    local sorted = {}
    for _, l in ipairs(list) do sorted[#sorted + 1] = l end
    table.sort(sorted, function(a, b) return (a.at or 0) < (b.at or 0) end)
    for _, l in ipairs(sorted) do
        local k = key(l.mentee) .. "|" .. date("%Y-%m-%d", l.at or 0)
        perDay[k] = (perDay[k] or 0) + 1
        if perDay[k] <= M.MAX_LOGS_DAY and #counted < M.MAX_LOGS_PAIR then counted[#counted + 1] = l end
    end
    return counted
end

-- The points of one pair: levels the mentee has gained, sessions, checklist items, and a bonus for finishing.
function M:PairPoints(p, sinceTs)
    local pts = 0
    local lv = self:LevelOf(p.mentee)
    local start = tonumber(p.startLevel)
    local gained = 0
    if lv and start and lv > start then gained = math.min(lv - start, M.LEVEL_CAP) end
    if not sinceTs then pts = pts + gained end
    local logs = countedLogs(self:LogsOf(p.mentee, p.mentor))
    for _, l in ipairs(logs) do
        if not sinceTs or (l.at or 0) >= sinceTs then pts = pts + M.SESSION_PTS end
    end
    for k, c in pairs(self:Checks(p.mentee)) do
        if c.on and M.CHECK_KEYS[k] and key(c.by or p.mentor) == key(p.mentor) and (not sinceTs or (c.at or 0) >= sinceTs) then
            pts = pts + M.CHECK_PTS
        end
    end
    if p.st == "graduated" and (not sinceTs or (p.endedAt or 0) >= sinceTs) then pts = pts + M.GRADUATE_PTS end
    return pts
end

-- A Mentor's points over every pair they have had (the main's: a linked alt's pairs count for its main).
function M:MentorPoints(name, sinceTs)
    local d = self:DB()
    if not d then return 0 end
    local main = key(self:MainOf(name))
    local total = 0
    for _, p in pairs(d.pairs) do
        if p.mentor and key(self:MainOf(p.mentor)) == main then total = total + self:PairPoints(p, sinceTs) end
    end
    return total
end

-- 1.51.56: each Mentor rank has its own object (the approved "lighting the way" set): Guide a lantern, Trusted
-- Guide an open book, Master Guide an hourglass, Pathfinder a compass, Mentor Legend the guiding star.
M.RANK_ICON = {
    ["Guide"] = "Interface\\AddOns\\OutlawOS\\Media\\mentor_guide.tga",
    ["Trusted Guide"] = "Interface\\AddOns\\OutlawOS\\Media\\mentor_trusted.tga",
    ["Master Guide"] = "Interface\\AddOns\\OutlawOS\\Media\\mentor_master.tga",
    ["Pathfinder"] = "Interface\\AddOns\\OutlawOS\\Media\\mentor_pathfinder.tga",
    ["Mentor Legend"] = "Interface\\AddOns\\OutlawOS\\Media\\mentor_legend.tga",
}
-- A Mentor's rank symbol, by name (their points over every pair), or nil.
-- 1.53.25: use the shared 20-second Notoriety points snapshot instead of rescanning every
-- mentorship pair for every Mentor during each roster chat-cache refresh.
function M:RankTexture(name)
    local ok, points = pcall(M.NotorietyPoints, M, name)
    if not ok then return nil end
    local rank = M:RankOf(points or 0)
    return M.RANK_ICON[rank]
end
-- The inline icon for a rank name, for any line of text.
function M:RankIconText(rank, size)
    local tex = M.RANK_ICON[rank or ""]
    if not tex then return "" end
    size = size or 14
    return string.format("|T%s:%d:%d:0:0|t", tex, size, size)
end

function M:RankOf(points)
    local rank = M.LADDER[1][2]
    local nextAt
    for i, step in ipairs(M.LADDER) do
        if points >= step[1] then rank = step[2]; nextAt = M.LADDER[i + 1] and M.LADDER[i + 1][1] or nil end
    end
    return rank, nextAt
end

-- The points Notoriety counts for this member.
-- Computed for every Mentor at once and kept for 20 seconds: Notoriety asks for each member of the guild.
function M:NotorietyPoints(name)
    local d = self:DB()
    if not d or next(d.pairs) == nil then return 0 end
    local t = GetTime and GetTime() or 0
    if not self._ptsCache or t - (self._ptsAt or 0) > 20 then
        local cache = {}
        local ok = pcall(function()
            for _, p in pairs(d.pairs) do
                if p.mentor then
                    local k = key(self:MainOf(p.mentor))
                    cache[k] = (cache[k] or 0) + self:PairPoints(p)
                end
            end
        end)
        self._ptsCache, self._ptsAt = ok and cache or {}, t
    end
    return self._ptsCache[key(name)] or 0
end

local function monthStart(ts)
    local t = date("*t", ts or now())
    return time({ year = t.year, month = t.month, day = 1, hour = 0 })
end
M.MonthStart = monthStart

-- Every Mentor with points: { name, points, month, mentees, rank }, best first. A Mentor is one the officers
-- marked, or anyone who has had a pair.
function M:Board()
    local d = self:DB()
    local out, seen = {}, {}
    if not d then return out end
    local since = monthStart()
    local function add(name)
        local main = self:MainOf(self:FullName(name))
        local k = key(main)
        if seen[k] then return end
        seen[k] = true
        local pts = self:MentorPoints(main)
        local active = 0
        for _, p in pairs(d.pairs) do
            if p.st == "active" and key(self:MainOf(p.mentor)) == k then active = active + 1 end
        end
        local rank = self:RankOf(pts)
        local grads = 0
        for _, p in pairs(d.pairs) do
            if p.st == "graduated" and p.mentor and key(self:MainOf(p.mentor)) == k then grads = grads + 1 end
        end
        out[#out + 1] = { name = main, points = pts, month = self:MentorPoints(main, since), mentees = active, rank = rank, grads = grads }
    end
    for _, p in pairs(d.pairs) do if p.mentor then add(p.mentor) end end
    local roles = GuildOS.EKO and GuildOS.EKO.GetShared and GuildOS.EKO:GetShared("roles")
    if type(roles) == "table" then
        for lname, role in pairs(roles) do
            if role == "Mentor" then
                local m = self:Member(lname)
                add((m and m.name) or lname)
            end
        end
    end
    table.sort(out, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        return a.name < b.name
    end)
    return out
end

-- The month's best: most points earned this month (at least 1).
function M:MentorOfTheMonth()
    -- An officer's pick for this month wins.
    local E = GuildOS.EKO
    local pick = E and E.GetShared and E:GetShared("mentormonth")
    if type(pick) == "table" and pick.month == date("%Y-%m") and type(pick.name) == "string" and pick.name ~= "" then
        for _, b in ipairs(self:Board()) do if key(b.name) == key(pick.name) then b.picked = true return b end end
        return { name = pick.name, month = 0, points = 0, picked = true }
    end
    local best
    for _, b in ipairs(self:Board()) do
        if b.month > 0 and (not best or b.month > best.month) then best = b end
    end
    return best
end

----------------------------------------------------------------------
-- Writing and sending
----------------------------------------------------------------------
local function publish(act, data, priority)
    if GuildOS.SyncService and GuildOS.SyncService.Publish then
        GuildOS.SyncService:Publish("mentor", act, data, { priority = priority or "NORMAL" })
    end
end

local function changed()
    M._ptsCache = nil
    if M.onChange then
        for _, fn in pairs(M.onChange) do GuildOS:SafeCall(fn) end
    end
end
M.onChange = {}

-- Applies a record if it is newer than the one held. Returns true when it changed anything.
local function put(tbl, k, rec)
    local cur = tbl[k]
    if cur and (cur.rev or 0) >= (rec.rev or 0) then return false end
    tbl[k] = rec
    local d = M:DB()
    if d and (rec.rev or 0) > d.lastRev then d.lastRev = rec.rev end
    return true
end

local function putCheck(d, mentee, ck, rec)
    d.checks[mentee] = d.checks[mentee] or {}
    local cur = d.checks[mentee][ck]
    if cur and (cur.rev or 0) >= (rec.rev or 0) then return false end
    d.checks[mentee][ck] = rec
    if (rec.rev or 0) > d.lastRev then d.lastRev = rec.rev end
    return true
end

-- An officer picks this month's Mentor of the Month (nil or "" clears the pick).
function M:PickMentorOfMonth(name)
    local E = GuildOS.EKO
    if not (E and E.SetShared and GuildOS:IsOfficer()) then return false, "Officers only." end
    name = short(name or "")
    return E:SetShared("mentormonth", (name and name ~= "") and { month = date("%Y-%m"), name = name } or nil)
end

-- A mentee asks for a Mentor.
function M:Request(note, needs)
    local d = self:DB()
    if not d then return false, "Not ready yet." end
    local n = me()
    if n == "" then return false, "Not ready yet." end
    if self:ActivePairOf(n) then return false, "You already have a Mentor." end
    local rec = { mentee = n, note = cleanNote(note), st = "open", rev = newRev(), class = select(2, UnitClass("player")), level = UnitLevel("player"),
        needs = M.CleanNeeds(needs) }
    put(d.reqs, key(n), rec)
    publish("req", rec)
    changed()
    return true
end

function M:CancelRequest()
    local d = self:DB()
    local r = d and d.reqs[key(me())]
    if not r or r.st ~= "open" then return false end
    local rec = { mentee = r.mentee, note = r.note, st = "closed", rev = newRev() }
    put(d.reqs, key(me()), rec)
    publish("req", rec)
    changed()
    return true
end

-- A Mentor takes a request: the pair is made.
function M:Accept(mentee)
    local d = self:DB()
    local n = me()
    if not d then return false, "Not ready yet." end
    if not self:IsMentor(n) then return false, "Only a Mentor can take a mentee." end
    if key(mentee) == key(n) then return false, "You cannot mentor yourself." end
    if self:ActivePairOf(mentee) then return false, "They already have a Mentor." end
    if #self:MenteesOf(n) >= M.MAX_MENTEES then return false, "You have " .. M.MAX_MENTEES .. " mentees already." end
    local req = d.reqs[key(mentee)]
    if not req or req.st ~= "open" then return false, "They are not asking for a Mentor now." end
    local rec = { mentee = short(mentee), mentor = n, startLevel = self:LevelOf(mentee) or tonumber(req.level) or 1,
        at = now(), st = "active", rev = newRev() }
    put(d.pairs, key(mentee), rec)
    put(d.reqs, key(mentee), { mentee = req.mentee, note = req.note, st = "closed", rev = rec.rev })
    publish("pair", rec, "ALERT")
    changed()
    -- Tell them, in a whisper, so they do not have to open the tab to find out.
    if SendChatMessage and short(mentee) then
        pcall(SendChatMessage, "I'm your Mentor now. Open the Mentorship tab in OutlawOS, and whisper me when you're ready.", "WHISPER", nil, short(mentee))
    end
    return true
end

-- An officer matches any member with a Mentor, whether or not the member asked. The member must be on the
-- guild roster; the Mentor must be an approved one with room. Both are whispered.
function M:Assign(mentee, mentor)
    local d = self:DB()
    if not d then return false, "Not ready yet." end
    if not GuildOS:IsOfficer() then return false, "Officers only." end
    mentee, mentor = strtrim(mentee or ""), strtrim(mentor or "")
    if mentee == "" then return false, "Type the member's name." end
    if mentor == "" then return false, "Pick a Mentor." end
    local m = self:Member(mentee)
    if not m then return false, mentee .. " is not on the guild roster." end
    mentee = m.name
    if not self:IsMentor(mentor) then return false, mentor .. " is not an approved Mentor." end
    mentor = self:FullName(mentor)
    if key(mentee) == key(mentor) then return false, "A Mentor cannot mentor themselves." end
    local cur = self:ActivePairOf(mentee)
    if cur then return false, mentee .. " already has " .. tostring(cur.mentor) .. " as a Mentor. End that pair first." end
    if #self:MenteesOf(mentor) >= M.MAX_MENTEES then return false, mentor .. " has " .. M.MAX_MENTEES .. " mentees already." end
    local rec = { mentee = short(mentee), mentor = short(mentor), startLevel = tonumber(m.level) or 1,
        at = now(), st = "active", rev = newRev(), by = me() }
    put(d.pairs, key(mentee), rec)
    local req = d.reqs[key(mentee)]
    if req and req.st == "open" then
        put(d.reqs, key(mentee), { mentee = req.mentee, note = req.note, st = "closed", rev = rec.rev })
    end
    publish("pair", rec, "ALERT")
    changed()
    if SendChatMessage then
        pcall(SendChatMessage, "I've matched you with " .. short(mentor) .. " as your Mentor. Open the Mentorship tab in OutlawOS, and say hi!", "WHISPER", nil, short(mentee))
        pcall(SendChatMessage, "I've matched you with " .. short(mentee) .. " as your mentee. Whisper them, and log sessions on the Mentorship tab in OutlawOS.", "WHISPER", nil, short(mentor))
    end
    return true, mentee
end

-- Ends a pair: `graduated` when it finished well.
function M:EndPair(mentee, graduated)
    local d = self:DB()
    local p = d and self:PairOf(mentee)
    if not p or p.st ~= "active" then return false end
    mentee = p.mentee
    local n = me()
    if not same(n, p.mentor) and not same(n, p.mentee) and not GuildOS:IsOfficer() then return false, "Only the pair or an officer can end it." end
    if graduated and not same(n, p.mentor) then graduated = false end
    local rec = {}
    for k, v in pairs(p) do rec[k] = v end
    rec.st = graduated and "graduated" or "ended"
    rec.endedAt = now()
    rec.rev = newRev()
    put(d.pairs, key(mentee), rec)
    publish("pair", rec, "ALERT")
    changed()
    return true
end

-- A session a Mentor held with a mentee.
function M:LogSession(mentee, kind, note)
    local d = self:DB()
    local p = d and self:ActivePairOf(mentee)
    if not p or not same(p.mentor, me()) then return false, "That is not your mentee." end
    if not M.KIND_TEXT[kind] then kind = "other" end
    local rev = newRev()
    local rec = { id = string.format("%s%d", key(me()):sub(1, 6), rev), mentor = p.mentor, mentee = p.mentee, kind = kind,
        note = cleanNote(note), at = now(), rev = rev }
    put(d.logs, rec.id, rec)
    publish("log", rec)
    changed()
    return true
end

function M:RemoveLog(id)
    local d = self:DB()
    local l = d and d.logs[id]
    if not l or not same(l.mentor, me()) then return false end
    local rec = { id = l.id, mentor = l.mentor, mentee = l.mentee, kind = l.kind, at = l.at, gone = true, rev = newRev() }
    put(d.logs, id, rec)
    publish("log", rec)
    changed()
    return true
end

-- A checklist item ticked or unticked, by the mentee or by their Mentor.
function M:SetCheck(mentee, ck, on)
    local d = self:DB()
    local p = d and self:ActivePairOf(mentee)
    if not p or not M.CHECK_KEYS[ck] then return false end
    local n = me()
    if not same(n, p.mentee) and not same(n, p.mentor) then return false, "Only the pair ticks their steps." end
    local rec = { mentee = p.mentee, key = ck, on = on and true or false, at = now(), by = n, rev = newRev() }
    putCheck(d, key(p.mentee), ck, rec)
    publish("chk", rec)
    changed()
    return true
end

-- A member applies to be a Mentor.
function M:Apply(note, tags)
    local d = self:DB()
    local n = me()
    if not d or n == "" then return false, "Not ready yet." end
    if self:IsMentor(n) then return false, "You are a Mentor already." end
    local rec = { name = n, note = cleanNote(note), level = UnitLevel("player"), class = select(2, UnitClass("player")),
        st = "open", at = now(), rev = newRev(), tags = M.CleanTags(tags) }
    put(d.apps, key(n), rec)
    publish("app", rec, "ALERT")
    changed()
    return true
end

-- 1.51.58: a Mentor changes what they teach. Until now it was fixed when they applied.
function M:SetMyTags(tags)
    local d = self:DB()
    local n = me()
    if not d or n == "" then return false, "Not ready yet." end
    if not self:IsMentor(n) then return false, "Only Mentors set what they teach." end
    local a = d.apps[key(n)] or { name = n, st = "approved", at = now() }
    local rec = { name = a.name or n, note = a.note, level = a.level, class = a.class, at = a.at, st = a.st or "approved",
        tags = M.CleanTags(tags), rev = newRev() }
    put(d.apps, key(n), rec)
    publish("tags", { name = n, tags = rec.tags, rev = rec.rev })
    changed()
    return true
end

-- The Guild Master's answer. Approving marks them Mentor in the officers' roles record.
function M:Decide(name, approve)
    local d = self:DB()
    if not d then return false end
    if not self:IsGM() then return false, "Only the Guild Master decides." end
    local a = d.apps[key(name)]
    if not a then return false, "No such application." end
    if approve then
        local E = GuildOS.EKO
        if not (E and E.SetShared) then return false, "Not ready yet." end
        local db = E:DB()
        local rec = db and db.shared and db.shared.roles
        local map = {}
        if rec and type(rec.data) == "table" then for k, v in pairs(rec.data) do map[k] = v end end
        map[key(name)] = "Mentor"
        -- Both names, so the chat badge, the Leadership page and this module all find them.
        map[key(self:FullName(name))] = "Mentor"
        if not E:SetShared("roles", map) then return false end
    end
    local rec = { name = a.name, note = a.note, level = a.level, class = a.class, at = a.at, tags = a.tags,
        st = approve and "approved" or "declined", rev = newRev() }
    put(d.apps, key(name), rec)
    publish("appst", rec, "ALERT")
    changed()
    return true
end

----------------------------------------------------------------------
-- Receiving
----------------------------------------------------------------------
local function validPair(d, rec, sender)
    local s = key(sender)
    if rec.st == "active" then
        -- A Mentor taking a mentee on, or an officer matching a member with a Mentor (M:Assign).
        local own = same(rec.mentor, sender) and M:IsMentor(sender)
        local assigned = (not own) and isOfficerName(sender) and M:IsMentor(rec.mentor)
        if not own and not assigned then return false end
        local cur = d.pairs[key(rec.mentee)]
        if cur and cur.st == "active" and key(cur.mentor) ~= key(rec.mentor) and (cur.rev or 0) < (rec.rev or 0) then return false end
        return true
    end
    -- An ending: by either side, or an officer.
    return same(rec.mentor, sender) or same(rec.mentee, sender) or isOfficerName(sender)
end

local function handle(env, sender)
    local d = M:DB()
    local rec = env and env.data
    if not d or type(rec) ~= "table" then return end
    local act, s = env.act, short(sender)
    if not s or s == me() then return end   -- our own echo
    if type(rec.rev) ~= "number" then return end
    local ok = false
    if act == "req" then
        if type(rec.mentee) ~= "string" or key(rec.mentee) ~= key(s) then return end
        rec.note = cleanNote(rec.note)
        rec.st = rec.st == "closed" and "closed" or "open"
        ok = put(d.reqs, key(s), { mentee = short(rec.mentee), note = rec.note, st = rec.st, rev = rec.rev,
            class = type(rec.class) == "string" and rec.class or nil, level = tonumber(rec.level), needs = M.CleanNeeds(rec.needs) })
        if ok and rec.st == "open" and M:IsMentor(me()) and GuildOS.Print then
            GuildOS:Print(short(rec.mentee) .. " is asking for a Mentor. the Mentorship tab > Requests.")
        end
    elseif act == "pair" then
        if type(rec.mentee) ~= "string" or type(rec.mentor) ~= "string" then return end
        if rec.st ~= "active" and rec.st ~= "ended" and rec.st ~= "graduated" then return end
        if not validPair(d, rec, sender) then return end
        ok = put(d.pairs, key(rec.mentee), { mentee = short(rec.mentee), mentor = short(rec.mentor), startLevel = tonumber(rec.startLevel),
            at = tonumber(rec.at) or now(), st = rec.st, endedAt = tonumber(rec.endedAt), rev = rec.rev,
            by = type(rec.by) == "string" and short(rec.by) or nil })
        if ok and rec.st == "active" and type(rec.by) == "string" and key(rec.by) == s and GuildOS.Print then
            -- An officer matched them: the two people hear it here, as well as in the whisper.
            if key(rec.mentor) == key(me()) then
                GuildOS:Print(s .. " matched you with " .. short(rec.mentee) .. " as your mentee. Whisper them, and log sessions on the Mentorship tab.")
            elseif key(rec.mentee) == key(me()) then
                GuildOS:Print(s .. " matched you with " .. short(rec.mentor) .. " as your Mentor. Open the Mentorship tab.")
            end
        end
        if ok and rec.st == "active" then
            local r = d.reqs[key(rec.mentee)]
            if r and r.st == "open" then d.reqs[key(rec.mentee)] = { mentee = r.mentee, note = r.note, st = "closed", rev = rec.rev } end
        end
    elseif act == "log" then
        if type(rec.id) ~= "string" or type(rec.mentee) ~= "string" then return end
        local p = M:PairOf(rec.mentee)
        if not p or not same(p.mentor, s) then return end
        ok = put(d.logs, rec.id, { id = rec.id, mentor = short(s), mentee = p.mentee, kind = M.KIND_TEXT[rec.kind] and rec.kind or "other",
            note = cleanNote(rec.note), at = tonumber(rec.at) or now(), gone = rec.gone and true or nil, rev = rec.rev })
    elseif act == "chk" then
        if type(rec.mentee) ~= "string" or not M.CHECK_KEYS[rec.key] then return end
        local p = M:PairOf(rec.mentee)
        if not p or (not same(s, p.mentee) and not same(s, p.mentor)) then return end
        ok = putCheck(d, key(p.mentee), rec.key, { mentee = p.mentee, key = rec.key, on = rec.on and true or false,
            at = tonumber(rec.at) or now(), by = short(s), rev = rec.rev })
    elseif act == "app" then
        if type(rec.name) ~= "string" or key(rec.name) ~= key(s) then return end
        local cur = d.apps[key(s)]
        if cur and cur.st == "approved" and M:IsMentor(s) then return end
        ok = put(d.apps, key(s), { name = short(rec.name), note = cleanNote(rec.note), level = tonumber(rec.level),
            class = type(rec.class) == "string" and rec.class or nil, st = "open", at = tonumber(rec.at) or now(), rev = rec.rev, tags = M.CleanTags(rec.tags) })
        if ok and M:IsGM() and GuildOS.Print then
            GuildOS:Print(short(rec.name) .. " applied to be a Mentor. the Mentorship tab shows the application.")
        end
    elseif act == "tags" then
        -- A Mentor's own teach list (1.51.58): from them, about them, while they are a Mentor.
        if type(rec.name) ~= "string" or key(rec.name) ~= key(s) or not M:IsMentor(s) then return end
        local a = d.apps[key(s)] or { name = short(s), st = "approved", at = now() }
        ok = put(d.apps, key(s), { name = a.name or short(s), note = a.note, level = a.level, class = a.class,
            st = a.st or "approved", at = a.at, rev = rec.rev, tags = M.CleanTags(rec.tags) })
    elseif act == "appst" then
        -- Only the Guild Master's word counts.
        if not M:IsGMByName(sender) then return end
        if type(rec.name) ~= "string" or (rec.st ~= "approved" and rec.st ~= "declined") then return end
        ok = put(d.apps, key(rec.name), { name = short(rec.name), note = cleanNote(rec.note), level = tonumber(rec.level),
            class = type(rec.class) == "string" and rec.class or nil, st = rec.st, at = tonumber(rec.at) or now(), rev = rec.rev, tags = M.CleanTags(rec.tags) })
        if ok and rec.st == "approved" and key(rec.name) == key(me()) and GuildOS.Print then
            GuildOS:Print("You are a Mentor now. the Mentorship tab has your mentee requests.")
        end
    end
    if ok then changed() end
end

----------------------------------------------------------------------
-- Catching up: a client that logs in late asks; whoever holds newer records answers
----------------------------------------------------------------------
local lastSnap = 0
local askedAt = {}

local function snapshotSince(d, since)
    local out, n = {}, 0
    local function take(list, tbl, ck)
        for k, r in pairs(tbl) do
            if (r.rev or 0) > since and n < 120 then n = n + 1; list[#list + 1] = { ck, k, r } end
        end
    end
    take(out, d.reqs, "req"); take(out, d.pairs, "pair"); take(out, d.logs, "log"); take(out, d.apps, "app")
    for m, items in pairs(d.checks) do
        for ck, r in pairs(items) do
            if (r.rev or 0) > since and n < 120 then n = n + 1; out[#out + 1] = { "chk", m .. "|" .. ck, r } end
        end
    end
    return out
end

local function applySnapshot(list)
    local d = M:DB()
    if not d or type(list) ~= "table" then return end
    local any = false
    for _, e in ipairs(list) do
        local kind, k, r = e[1], e[2], e[3]
        if type(r) == "table" and type(r.rev) == "number" then
            if kind == "req" and type(r.mentee) == "string" then
                r.note = cleanNote(r.note)
                if put(d.reqs, key(r.mentee), { mentee = short(r.mentee), note = r.note, st = r.st == "closed" and "closed" or "open", rev = r.rev, class = r.class, level = tonumber(r.level), needs = M.CleanNeeds(r.needs) }) then any = true end
            elseif kind == "pair" and type(r.mentee) == "string" and type(r.mentor) == "string"
                and (r.st == "active" or r.st == "ended" or r.st == "graduated") then
                if put(d.pairs, key(r.mentee), { mentee = short(r.mentee), mentor = short(r.mentor), startLevel = tonumber(r.startLevel), at = tonumber(r.at) or now(), st = r.st, endedAt = tonumber(r.endedAt), rev = r.rev, by = type(r.by) == "string" and short(r.by) or nil }) then any = true end
            elseif kind == "log" and type(r.id) == "string" and type(r.mentee) == "string" then
                if put(d.logs, r.id, { id = r.id, mentor = short(r.mentor), mentee = short(r.mentee), kind = M.KIND_TEXT[r.kind] and r.kind or "other", note = cleanNote(r.note), at = tonumber(r.at) or now(), gone = r.gone and true or nil, rev = r.rev }) then any = true end
            elseif kind == "app" and type(r.name) == "string" and (r.st == "open" or r.st == "approved" or r.st == "declined") then
                if put(d.apps, key(r.name), { name = short(r.name), note = cleanNote(r.note), level = tonumber(r.level), class = r.class, st = r.st, at = tonumber(r.at) or now(), rev = r.rev, tags = M.CleanTags(r.tags) }) then any = true end
            elseif kind == "chk" and type(r.mentee) == "string" and M.CHECK_KEYS[r.key] then
                if putCheck(d, key(r.mentee), r.key, { mentee = short(r.mentee), key = r.key, on = r.on and true or false, at = tonumber(r.at) or now(), by = short(r.by), rev = r.rev }) then any = true end
            end
        end
    end
    if any then changed() end
end
M._applySnapshot = applySnapshot

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.mentor = true
    GuildOS.SyncService:On("mentor", function(env, sender)
        if env and env.act == "ask" then
            local d = M:DB()
            local who = short(sender)
            if not d or not who or who == me() then return end
            local since = tonumber(env.data and env.data.since) or 0
            local t = GetTime and GetTime() or 0
            if askedAt[who] and t - askedAt[who] < 60 then return end
            askedAt[who] = t
            C_Timer.After(1 + math.random() * 8, function()
                GuildOS:SafeCall(function()
                    -- Somebody else answered first: stay quiet.
                    if (GetTime and GetTime() or 0) - lastSnap < 12 then return end
                    local list = snapshotSince(d, since)
                    if #list > 0 then publish("snap", { list = list }, "BULK") end
                end)
            end)
            return
        end
        if env and env.act == "snap" then
            lastSnap = GetTime and GetTime() or 0
            if short(sender) ~= me() then applySnapshot(env.data and env.data.list) end
            return
        end
        handle(env, sender)
    end)

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent", function()
        C_Timer.After(45, function()
            GuildOS:SafeCall(function()
                if not (IsInGuild and IsInGuild()) then return end
                local d = M:DB()
                if d then publish("ask", { since = d.lastRev or 0 }, "NORMAL") end
                -- A Mentor whose pair has gone quiet for a week hears about it once a login.
                for _, p in ipairs(M:MenteesOf(me())) do
                    local quiet = math.floor((now() - M:LastActive(p)) / 86400)
                    if quiet >= 7 then
                        GuildOS:Print(string.format("Mentorship: nothing logged with %s for %d days. Whisper them, or log a session on the Mentorship tab.", p.mentee, quiet))
                    end
                end
                if M:IsGM() and #M:OpenApplications() > 0 then
                    GuildOS:Print(#M:OpenApplications() .. " Mentor application(s) waiting: the Mentorship tab > Requests.")
                end
            end)
        end)
    end)
end
