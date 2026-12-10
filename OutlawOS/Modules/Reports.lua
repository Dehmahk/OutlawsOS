----------------------------------------------------------------------
-- OutlawOS - Member reports
-- Right-click a guildmate (chat, friends list, unit frame) > "OutlawOS: Report member": the reporter picks what
-- happened, adds a note, and the report goes to the officers with the last lines of guild chat as the proof.
-- Officers read, track and close reports in Inner Circle > Admin > Reports.
--
-- Reports are never put on the guild channel. They are whispered to each officer who is online (the addon
-- channel, invisible in chat), and the reporter's client keeps resending until an officer's client confirms it
-- has the report. Officers also ask one another for what they missed. A member's client drops any report that is
-- not addressed to an officer, so only officers ever keep one.
----------------------------------------------------------------------
local R = {}
GuildOS.Reports = R

R.NOTE_MAX     = 200
R.LINE_MAX     = 200
R.CONTEXT_LINES = 12    -- the last lines of guild chat sent with a report
R.TARGET_LINES  = 5     -- and at least this many of the reported member's own
R.WINDOW        = 900   -- guild chat from the last 15 minutes
R.COOLDOWN      = 1800  -- the same person again: not for 30 minutes
R.DAILY_MAX     = 5     -- reports one member may send a day
R.KEEP_DAYS     = 90    -- closed reports are dropped after this long

R.CATEGORIES = {
    { key = "rude",    text = "Rude or insulting" },
    { key = "harass",  text = "Harassment or bullying" },
    { key = "hate",    text = "Hate speech or slurs" },
    { key = "spam",    text = "Spam or advertising" },
    { key = "drama",   text = "Drama, trolling or politics" },
    { key = "other",   text = "Something else" },
}
R.CAT_TEXT = {}
for _, c in ipairs(R.CATEGORIES) do R.CAT_TEXT[c.key] = c.text end

R.STATUS = { new = "New", open = "Reviewing", actioned = "Actioned", dismissed = "Dismissed" }

local function short(n)
    if type(n) ~= "string" then return nil end
    if GuildOS.Compat and GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(n) then return nil end   -- chat in lockdown
    return n:match("^([^%-]+)") or n
end
R.short = short
local function key(n) return n and short(n):lower() end
local function now() return (GetServerTime and GetServerTime()) or time() end
local seq = 0
local function newRev() seq = (seq + 1) % 100; return now() * 100 + seq end
local function me() return short((UnitName and UnitName("player")) or "") end

local function clean(s, max)
    if type(s) ~= "string" then return "" end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("[%c|]", " "):gsub("%s+", " ")
    s = s:match("^%s*(.-)%s*$") or ""
    if #s > max then s = s:sub(1, max) end
    return s
end
R.Clean = clean

function R:DB()
    local db = GuildOS.db
    if not db then return nil end
    db.reports = db.reports or {}
    local d = db.reports
    d.list = d.list or {}      -- officers: [id] = report
    d.pending = d.pending or {}   -- reporter: reports not yet confirmed by an officer
    d.sent = d.sent or {}      -- reporter: { at, target } of what this member sent (the limits)
    d.lastRev = d.lastRev or 0
    return d
end

local function isOfficer() return GuildOS.IsOfficer and GuildOS:IsOfficer() or false end
local function isOfficerName(n) return GuildOS.IsOfficerByName and GuildOS:IsOfficerByName(n) or false end
local function inGuild(n)
    return GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(short(n)) ~= nil
end

----------------------------------------------------------------------
-- Guild chat, remembered for a few minutes so a report carries what was said
----------------------------------------------------------------------
local ring = {}
local RING_MAX = 60

function R:Remember(author, msg, at)
    -- Guild chat read in combat or an encounter arrives as a secret value: it cannot be matched or stored.
    if GuildOS.Compat and GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(author, msg) then return end
    local a = short(author)
    if not a or type(msg) ~= "string" then return end
    ring[#ring + 1] = { a = a, m = clean(msg, R.LINE_MAX), t = at or now() }
    while #ring > RING_MAX do table.remove(ring, 1) end
end

-- The lines to send about `target`: the last CONTEXT_LINES of chat plus the member's own last lines, in order.
function R:ContextFor(target)
    local cutoff = now() - R.WINDOW
    local pool = {}
    for _, l in ipairs(ring) do if l.t >= cutoff then pool[#pool + 1] = l end end
    local take = {}
    for i = math.max(1, #pool - R.CONTEXT_LINES + 1), #pool do take[pool[i]] = true end
    local n = 0
    for i = #pool, 1, -1 do
        if key(pool[i].a) == key(target) then
            n = n + 1
            if n <= R.TARGET_LINES then take[pool[i]] = true end
        end
    end
    local out = {}
    for _, l in ipairs(pool) do if take[l] then out[#out + 1] = { a = l.a, m = l.m, t = l.t } end end
    return out
end

function R:HasContextFor(target)
    local n = 0
    for _, l in ipairs(self:ContextFor(target)) do if key(l.a) == key(target) then n = n + 1 end end
    return n
end

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
local function onlineOfficers()
    local out = {}
    local maxRank = (GuildOS.db and GuildOS.db.settings and GuildOS.db.settings.officerMaxRank) or 1
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name, _, rankIndex, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if name and online and rankIndex and rankIndex <= maxRank and short(name) ~= me() then out[#out + 1] = name end
    end
    return out
end

local function whisper(act, data, target)
    if GuildOS.SyncService and GuildOS.SyncService.Publish then
        GuildOS.SyncService:Publish("report", act, data, { target = target, priority = "NORMAL" })
    end
end

local function toOfficers(act, data, limit)
    local list = onlineOfficers()
    local sentTo = {}
    for i = 1, math.min(#list, limit or 8) do whisper(act, data, list[i]); sentTo[#sentTo + 1] = short(list[i]) end
    return #list, sentTo
end

local function changed()
    for _, fn in pairs(R.onChange) do GuildOS:SafeCall(fn) end
end
R.onChange = {}

-- Why this member may not report `target` now, or nil.
function R:WhyNot(target)
    local d = self:DB()
    if not d then return "Not ready yet." end
    if not (IsInGuild and IsInGuild()) then return "You are not in a guild." end
    if key(target) == key(me()) then return "You cannot report yourself." end
    local t = now()
    local today, last = 0, 0
    for _, s in ipairs(d.sent) do
        if t - s.at < 86400 then today = today + 1 end
        if key(s.target) == key(target) and s.at > last then last = s.at end
    end
    if today >= R.DAILY_MAX then return "You have sent " .. R.DAILY_MAX .. " reports today. Talk to an officer if there is more." end
    if last > 0 and t - last < R.COOLDOWN then return "You already reported " .. short(target) .. " a little while ago." end
    return nil
end

function R:Submit(target, cat, note)
    local d = self:DB()
    local why = self:WhyNot(target)
    if why then return false, why end
    if not R.CAT_TEXT[cat] then cat = "other" end
    local t = now()
    local rev = newRev()
    local rec = {
        id = string.format("%s%d%02d", key(me()):sub(1, 5), t, math.random(0, 99)),
        target = short(target), reporter = me(), cat = cat, note = clean(note, R.NOTE_MAX),
        lines = self:ContextFor(target), at = t, status = "new", rev = rev,
    }
    d.sent[#d.sent + 1] = { at = t, target = rec.target }
    while #d.sent > 30 do table.remove(d.sent, 1) end
    if isOfficer() then
        -- An officer's own report is theirs to read: kept, and sent to the other officers.
        d.list[rec.id] = rec
        if rev > d.lastRev then d.lastRev = rev end
        toOfficers("rep", rec)
        changed()
        return true, "Reported. The other officers have it."
    end
    d.pending[rec.id] = rec
    local n, sentTo = toOfficers("rep", rec)
    if n == 0 then return true, "Reported. No officer is online, so it will go to them as soon as one is." end
    return true, "Reported. Sent to " .. table.concat(sentTo, ", ") .. "; you will see a line here when an officer confirms they have it. Thank you."
end

-- The reporter's client sends again what no officer has confirmed.
function R:Resend()
    local d = self:DB()
    if not d or next(d.pending) == nil then return end
    local t = now()
    local n = 0
    for id, rec in pairs(d.pending) do
        if t - (rec.at or 0) > 14 * 86400 then d.pending[id] = nil
        else n = n + 1 end
    end
    if n == 0 then return end
    local list = onlineOfficers()
    if #list == 0 then return end
    for _, rec in pairs(d.pending) do
        for i = 1, math.min(#list, 8) do whisper("rep", rec, list[i]) end
    end
end

----------------------------------------------------------------------
-- Officers: reading and closing
----------------------------------------------------------------------
function R:List(filter)
    local d, out = self:DB(), {}
    if not d then return out end
    for _, r in pairs(d.list) do
        if filter == "all" or (filter == "active" and (r.status == "new" or r.status == "open"))
            or filter == r.status then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

function R:NewCount()
    local d, n = self:DB(), 0
    if not d or not isOfficer() then return 0 end
    for _, r in pairs(d.list) do if r.status == "new" then n = n + 1 end end
    return n
end

-- How many reports there have been about the same member (any status, including this one).
function R:CountAbout(target)
    local d, n = self:DB(), 0
    if not d then return 0 end
    for _, r in pairs(d.list) do if key(r.target) == key(target) then n = n + 1 end end
    return n
end

function R:SetStatus(id, status, onote)
    local d = self:DB()
    local r = d and d.list[id]
    if not r or not isOfficer() or not R.STATUS[status] then return false end
    r.status = status
    r.by = me()
    r.decidedAt = now()
    if onote ~= nil then r.onote = clean(onote, 120) end
    r.rev = newRev()
    if r.rev > d.lastRev then d.lastRev = r.rev end
    toOfficers("rupd", { id = id, status = status, by = r.by, onote = r.onote, decidedAt = r.decidedAt, rev = r.rev })
    changed()
    return true
end

function R:Delete(id)
    local d = self:DB()
    if not d or not d.list[id] or not isOfficer() then return false end
    d.list[id] = nil
    changed()
    return true
end

function R:Prune()
    local d = self:DB()
    if not d then return end
    local cutoff = now() - R.KEEP_DAYS * 86400
    for id, r in pairs(d.list) do
        if (r.status == "actioned" or r.status == "dismissed") and (r.decidedAt or r.at or 0) < cutoff then d.list[id] = nil end
    end
end

----------------------------------------------------------------------
-- Receiving
----------------------------------------------------------------------
local function sanitize(rec)
    if type(rec) ~= "table" or type(rec.id) ~= "string" or #rec.id > 40 then return nil end
    if type(rec.target) ~= "string" or type(rec.reporter) ~= "string" then return nil end
    local out = {
        id = rec.id, target = short(rec.target):sub(1, 40), reporter = short(rec.reporter):sub(1, 40),
        cat = R.CAT_TEXT[rec.cat] and rec.cat or "other", note = clean(rec.note, R.NOTE_MAX),
        at = tonumber(rec.at) or now(), status = R.STATUS[rec.status] and rec.status or "new",
        rev = tonumber(rec.rev) or 0, lines = {},
        by = type(rec.by) == "string" and short(rec.by):sub(1, 40) or nil,
        onote = type(rec.onote) == "string" and clean(rec.onote, 120) or nil,
        decidedAt = tonumber(rec.decidedAt),
    }
    if type(rec.lines) == "table" then
        for i, l in ipairs(rec.lines) do
            if i > 20 then break end
            if type(l) == "table" and type(l.a) == "string" and type(l.m) == "string" then
                out.lines[#out.lines + 1] = { a = short(l.a):sub(1, 40), m = clean(l.m, R.LINE_MAX), t = tonumber(l.t) or out.at }
            end
        end
    end
    return out
end

local askedAt, ackedIds = {}, {}

local function handle(env, sender)
    local d = R:DB()
    if not d or type(env) ~= "table" then return end
    local act, who = env.act, short(sender)
    if not who or who == me() then return end

    if act == "rep" then
        if not isOfficer() then return end                       -- only officers keep reports
        if not inGuild(sender) then return end
        local rec = sanitize(env.data)
        if not rec or key(rec.reporter) ~= key(who) then return end
        rec.status, rec.by, rec.onote, rec.decidedAt = "new", nil, nil, nil
        if not d.list[rec.id] then
            -- A member who floods the queue: no more than a day's limit, newest dropped.
            local n, t = 0, now()
            for _, r in pairs(d.list) do if key(r.reporter) == key(who) and t - (r.at or 0) < 86400 then n = n + 1 end end
            if n >= R.DAILY_MAX + 3 then return end
            d.list[rec.id] = rec
            if rec.rev > d.lastRev then d.lastRev = rec.rev end
            if GuildOS.Print then
                GuildOS:Print(string.format("|cffffb347Member report:|r %s reported %s (%s). Inner Circle > Admin > Reports.",
                    rec.reporter, rec.target, R.CAT_TEXT[rec.cat] or "other"))
            end
            changed()
            -- Tell the reporter an officer has it, so their client stops resending (once per report).
            if not ackedIds[rec.id] then
                ackedIds[rec.id] = true
                C_Timer.After(math.random() * 2, function() whisper("rack", { id = rec.id }, sender) end)
            end
        end
        return
    end

    if act == "rack" then
        if not isOfficerName(sender) then return end
        local id = type(env.data) == "table" and env.data.id
        if type(id) == "string" and d.pending[id] then
            d.pending[id] = nil
            if GuildOS.Print then GuildOS:Print("|cff66dd66Report received:|r " .. short(sender) .. " has your report.") end
        end
        return
    end

    -- Everything else passes between officers only.
    if not isOfficer() or not isOfficerName(sender) then return end

    if act == "rupd" then
        local u = env.data
        if type(u) ~= "table" or type(u.id) ~= "string" or not R.STATUS[u.status] then return end
        local r = d.list[u.id]
        if not r or (tonumber(u.rev) or 0) <= (r.rev or 0) then return end
        r.status = u.status
        r.by = type(u.by) == "string" and short(u.by):sub(1, 40) or who
        r.onote = type(u.onote) == "string" and clean(u.onote, 120) or r.onote
        r.decidedAt = tonumber(u.decidedAt) or now()
        r.rev = tonumber(u.rev)
        if r.rev > d.lastRev then d.lastRev = r.rev end
        changed()
    elseif act == "ask" then
        local since = tonumber(env.data and env.data.since) or 0
        local t = GetTime and GetTime() or 0
        if askedAt[who] and t - askedAt[who] < 60 then return end
        askedAt[who] = t
        C_Timer.After(1 + math.random() * 6, function()
            GuildOS:SafeCall(function()
                local list = {}
                for _, r in pairs(d.list) do
                    if (r.rev or 0) > since and #list < 40 then list[#list + 1] = r end
                end
                if #list > 0 then whisper("snap", { list = list }, sender) end
            end)
        end)
    elseif act == "snap" then
        local any = false
        for _, raw in ipairs(type(env.data) == "table" and env.data.list or {}) do
            local rec = sanitize(raw)
            if rec then
                local cur = d.list[rec.id]
                if not cur or (cur.rev or 0) < rec.rev then
                    d.list[rec.id] = rec
                    if rec.rev > d.lastRev then d.lastRev = rec.rev end
                    any = true
                end
            end
        end
        if any then changed() end
    end
end
R._handle = handle

if GuildOS.SyncService then
    GuildOS.SyncService:On("report", function(env, sender) GuildOS:SafeCall(handle, env, sender) end)

    local f = CreateFrame("Frame")
    if GuildOS.Compat and GuildOS.Compat.RegisterEvent then
        GuildOS.Compat.RegisterEvent(f, "CHAT_MSG_GUILD")
        GuildOS.Compat.RegisterEvent(f, "PLAYER_LOGIN")
    else
        f:RegisterEvent("CHAT_MSG_GUILD"); f:RegisterEvent("PLAYER_LOGIN")
    end
    f:SetScript("OnEvent", function(_, event, msg, author)
        if event == "CHAT_MSG_GUILD" then
            if GuildOS.Compat and GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(msg, author) then return end
            R:Remember(author, msg)
        elseif event == "PLAYER_LOGIN" then
            C_Timer.After(60, function()
                GuildOS:SafeCall(function()
                    if not (IsInGuild and IsInGuild()) then return end
                    local d = R:DB()
                    if not d then return end
                    R:Prune()
                    if isOfficer() then
                        local list = onlineOfficers()
                        for i = 1, math.min(#list, 3) do whisper("ask", { since = d.lastRev or 0 }, list[i]) end
                    else
                        R:Resend()
                    end
                end)
            end)
            -- A report not yet confirmed goes again every few minutes, while an officer is online.
            C_Timer.NewTicker(300, function() GuildOS:SafeCall(function() if not isOfficer() then R:Resend() end end) end)
        end
    end)
end
