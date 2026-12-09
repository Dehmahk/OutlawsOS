----------------------------------------------------------------------
-- OutlawOS - Alliance raid sign-ups
-- A member of one guild in the alliance asks to raid with the alliance. Their own client whispers the entry
-- (op "RSU", over the alliance's own channel) to an online member of EVERY other guild in the pact and files it
-- with their own guild too. Each receiving guild files it in the same raid sign-up list it already uses
-- (Modules/RaidSignup.lua), marked with the guild it came from, and tells the rest of its guild. So the
-- officers and raid leaders of every guild see it, and put the person on a core with the same "Add to core"
-- button as for their own members.
--
-- The name on an entry is always the sender's, taken from the whisper and never from what it says, so nobody
-- can sign somebody else up. A sign-up that cannot be sent yet (nobody from that guild is online) is kept and
-- tried again each minute; the Raids tab says whether it arrived.
----------------------------------------------------------------------
local AR = {}
GuildOS.AllianceRaids = AR

AR.RETRY      = 60      -- seconds between tries for a sign-up that was not delivered
AR.MAX_TRIES  = 10
AR.RECV_GAP   = 5       -- seconds before the same sender is heard again

local function now() return GetServerTime and GetServerTime() or time() end
local function short(n) return (tostring(n or ""):match("^([^-]+)")) or "" end
local function RS() return GuildOS.RaidSignup end
local function ALLY() return GuildOS.Alliance end
local function myGuild() local a = ALLY(); return a and a:MyGuildName() or nil end

local function store()
    local db = GuildOS.db
    if not db then return { sent = {} } end
    db.allyRaid = db.allyRaid or {}
    db.allyRaid.sent = db.allyRaid.sent or {}
    return db.allyRaid
end

local listeners = {}
function AR:Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    for _, fn in ipairs(listeners) do pcall(fn) end
end

-- The other guilds in the pact, name order, with whether one of their members is online to hear us.
function AR:Hosts()
    local ally = ALLY()
    local pact = ally and ally:Get()
    local out = {}
    if not pact then return out end
    local mine = ally:MyGuildName()
    for name in pairs(pact.guilds or {}) do
        if name ~= mine and not (pact.blocked and pact.blocked[name]) then
            out[#out + 1] = { name = name, online = ally:PeerTarget(name) ~= nil }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- This character's current alliance sign-up (the entry), or nil. One entry goes to every guild in the alliance
-- and to this character's own guild, so every guild's officers and raid leaders see it.
function AR:Entry()
    local e = store().entry
    if e and not e.removed then return e end
    return nil
end

-- Where it stands with each guild: { { guild, state, by } }, state "received", "sent", "waiting".
function AR:Status()
    local out = {}
    local st = store()
    for _, h in ipairs(self:Hosts()) do
        local rec = st.sent[h.name]
        local state = "waiting"
        if rec then
            if rec.acked then state = "received" elseif not rec.pending then state = "sent" end
        end
        out[#out + 1] = { guild = h.name, state = state, by = rec and rec.ackBy, online = h.online }
    end
    return out
end

function AR:Withdrawing()
    local e = store().entry
    return e and e.removed or false
end

function AR:Build(form)
    local rs = RS()
    if not rs then return nil end
    local cls, level, ilvl, spec = rs:Me()
    return rs._clean({
        rev = now(), role = form.role, class = cls, spec = spec, note = form.note or "",
        days = form.days or 0, times = form.times or 0, ilvl = ilvl, level = level, ally = true,
    }, short(UnitName("player")))
end

local ticker
local function ensureTicker()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker = C_Timer.NewTicker(AR.RETRY, function()
        GuildOS:SafeCall(function()
            if not AR:Tick() and ticker then ticker:Cancel(); ticker = nil end
        end)
    end)
end

-- One round: every guild in the alliance that has not confirmed this entry gets it again (a guild that joined
-- after the sign-up is new to the list). Returns whether anything is still outstanding.
function AR:Tick()
    local st = store()
    local e = st.entry
    if not e then return false end
    local open = false
    for _, h in ipairs(self:Hosts()) do
        local rec = st.sent[h.name]
        if not rec or rec.rev ~= e.rev then
            rec = { rev = e.rev, pending = true, tries = 0 }
            st.sent[h.name] = rec
        end
        if not rec.acked and (rec.tries or 0) < AR.MAX_TRIES and (rec.pending or (rec.sentAt or 0) + AR.RETRY <= now()) then
            self:_Try(h.name)
        end
        if not rec.acked and (rec.tries or 0) < AR.MAX_TRIES then open = true end
    end
    if e.removed and not open then
        st.entry, st.sent = nil, {}
    end
    return open
end

function AR:_Try(guild)
    local ally = ALLY()
    local st = store()
    local rec, e = st.sent[guild], st.entry
    if not (ally and rec and e) then return false end
    local target = ally:PeerTarget(guild)
    if not target then rec.pending = true; ensureTicker(); changed(); return false end
    local ok = ally:Send("RSU", { kind = e.removed and "remove" or "set", e = e }, target)
    if ok then
        rec.pending, rec.sentAt, rec.tries = false, now(), (rec.tries or 0) + 1
    else
        rec.pending = true
    end
    ensureTicker()
    changed()
    return ok
end

-- This character's own guild hears it the way it hears any member's sign-up.
local function ownGuild(e)
    local rs = RS()
    if not (rs and rs._put) then return end
    rs._put(e)
    rs._publish("set", { e = e })
    rs._changed()
end

-- Sign up. form = { role, days, times, note }. Goes to every other guild in the alliance and to our own.
function AR:Submit(form)
    local ally = ALLY()
    local pact = ally and ally:Get()
    if not pact then return false, "This guild is not in an alliance." end
    if (form.days or 0) == 0 or (form.times or 0) == 0 then return false, "Pick at least one day and one time first." end
    local e = self:Build(form)
    if not e then return false, "Could not read your character." end
    local st = store()
    st.entry, st.sent = e, {}
    ownGuild(e)
    self:Tick()
    ensureTicker()
    changed()
    return true
end

function AR:Withdraw()
    local st = store()
    if not st.entry then return false end
    local e = RS()._clean({ rev = now(), removed = true }, short(UnitName("player")))
    st.entry, st.sent = e, {}
    ownGuild(e)
    self:Tick()
    ensureTicker()
    changed()
    return true
end

----------------------------------------------------------------------
-- Receiving. `sender` and `senderGuild` come from the whisper, never from the payload.
----------------------------------------------------------------------
local heard = {}
function AR:OnOp(data, sender, senderGuild)
    local rs, ally = RS(), ALLY()
    if type(data) ~= "table" or not rs or not ally or not senderGuild then return end
    local kind = data.kind
    if kind == "ack" then
        local st = store()
        local rec = st.sent[senderGuild]
        if rec then
            rec.acked, rec.pending, rec.ackBy = true, false, short(sender)
            AR:Tick()   -- closes a withdrawn entry once every guild has it
            changed()
        end
        return
    end
    if kind ~= "set" and kind ~= "remove" then return end
    if senderGuild == ally:MyGuildName() then return end
    local who = short(sender)
    if who == "" then return end
    local t = GetTime and GetTime() or 0
    if heard[who] and t - heard[who] < AR.RECV_GAP then return end
    heard[who] = t

    local e = rs._clean(type(data.e) == "table" and data.e or {}, who, true)
    if e then
        if kind == "remove" then
            e = { name = who, rev = e.rev, removed = true }
        end
        e.guild = senderGuild:gsub("[|%c]", ""):sub(1, 40)
        if rs._put(e) then
            rs._changed()
            -- The rest of this guild, officers first, hears it over the guild channel.
            rs._publish("ans", { list = { e } }, "NORMAL")
        end
        ally:Send("RSU", { kind = "ack" }, sender)
    end
end

if GuildOS.Alliance and GuildOS.Alliance.RegisterOp then
    GuildOS.Alliance:RegisterOp("RSU", function(data, sender, guild)
        AR:OnOp(data, sender, guild)
    end)
end

-- Sign-ups from other guilds, as the sign-up list holds them.
function AR:Inbox()
    local rs = RS()
    local out = {}
    if not rs then return out end
    -- 1.51.62: our own guild's alliance sign-ups too (yours included), so they can go on a core from here.
    local mine = myGuild()
    for _, e in ipairs(rs:List()) do
        if e.guild then
            out[#out + 1] = e
        elseif e.ally or (AR:Entry() and AR:Entry().name == e.name) then
            local c = {}
            for k, v in pairs(e) do c[k] = v end
            c.guild = mine
            out[#out + 1] = c
        end
    end
    return out
end

----------------------------------------------------------------------
-- 1.51.52: Alliance cores. Raid cores shared by every guild of the alliance: any officer or raid leader of any
-- member guild sees the same cores and can make, rename, resize or delete one and put people on it or take them
-- off. Each guild keeps the same list:
--   * a change goes at once to one online member of every other guild (op "ACOR"), who files it and tells the
--     rest of that guild over the guild channel; and it goes to our own guild the same way;
--   * every guild also publishes the whole list as an alliance sync domain ("acores"), so a guild that was
--     offline catches up from whichever guild it next syncs with.
-- Two copies are merged, never replaced: a core's name, size and deletion by the newest change (`at`), and each
-- person on it by their own newest change, so two officers adding people at once both keep theirs. A deleted
-- core and a person taken off stay as a marker for 30 days, so an old copy cannot bring them back.
----------------------------------------------------------------------
local AC = {}
GuildOS.AllianceCores = AC

AC.MAX_CORES   = 40
AC.MAX_MEMBERS = 60
AC.KEEP_DEAD   = 30 * 86400
AC.SIZES       = { 10, 20, 40 }
local ROLES = { tank = true, healer = true, mdps = true, rdps = true }
local ROLE_WORD = { tank = "Tank", healer = "Healer", mdps = "Melee", rdps = "Ranged" }

local function clip(s, n)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[|%c]", "")
    if s == "" then return nil end
    return GuildOS.Utf8Cut and GuildOS:Utf8Cut(s, n) or s:sub(1, n)
end
local function num(v) return GuildOS.Finite and GuildOS.Finite(v) or tonumber(v) end

local function acStore()
    local db = GuildOS.db
    if not db then return { cores = {} } end
    db.allianceCores = db.allianceCores or {}
    db.allianceCores.cores = db.allianceCores.cores or {}
    return db.allianceCores
end

local acListeners = {}
function AC:Listen(fn) acListeners[#acListeners + 1] = fn end
local function acChanged() for _, fn in ipairs(acListeners) do pcall(fn) end end

local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) end

function AC.Ilvl(v)
    v = num(v)
    if not v or v <= 0 then return nil end
    return math.min(999, math.floor(v))
end

-- Pure. A core as it may be kept, from what anybody sent; nil when it is not one.
function AC.Clean(c)
    if type(c) ~= "table" then return nil end
    local id = clip(c.id, 24)
    local at = num(c.at)
    if not id or not at then return nil end
    local out = {
        id = id, at = at,
        name = clip(c.name, 32) or "Core",
        size = (num(c.size) == 10 or num(c.size) == 20 or num(c.size) == 40) and num(c.size) or 20,
        owner = clip(c.owner, 40), by = clip(c.by, 48),
        dead = c.dead and true or nil,
        members = {},
    }
    local n = 0
    for k, m in pairs(type(c.members) == "table" and c.members or {}) do
        if n >= AC.MAX_MEMBERS * 2 then break end
        local name = type(m) == "table" and clip(m.n, 48)
        local mat = type(m) == "table" and num(m.at)
        -- A snapshot sends the people as a list (a stable order, so its fingerprint only moves on a real change);
        -- a stored core keeps them by lowercased name.
        if name and mat and (type(k) == "number" or k == name:lower()) then
            k = name:lower()
            out.members[k] = {
                n = name, at = mat,
                g = clip(m.g, 40), c = clip(m.c, 16),
                r = ROLES[m.r] and m.r or nil,
                by = clip(m.by, 48),
                gone = m.gone and true or nil,
                -- 1.51.64: spec, item level and reserve ("b") of a person on the core
                s = clip(m.s, 20), i = AC.Ilvl(m.i), b = m.b and true or nil,
            }
            n = n + 1
        end
    end
    -- 1.51.64: loot rule, who may edit, and the requests for a spot (each by its own newest change).
    out.loot = clip(c.loot, 60)
    out.edit = c.edit == "officer" and "officer" or nil
    out.reqs = {}
    local rn = 0
    for k, q in pairs(type(c.reqs) == "table" and c.reqs or {}) do
        if rn >= AC.MAX_MEMBERS * 2 then break end
        local name = type(q) == "table" and clip(q.n, 48)
        local qat = type(q) == "table" and num(q.at)
        if name and qat and (type(k) == "number" or k == name:lower()) then
            out.reqs[name:lower()] = {
                n = name, at = qat, g = clip(q.g, 40), c = clip(q.c, 16),
                r = ROLES[q.r] and q.r or nil, s = clip(q.s, 20), i = AC.Ilvl(q.i),
                note = clip(q.note, 80), gone = q.gone and true or nil,
            }
            rn = rn + 1
        end
    end
    return out
end

-- Pure. Merges `inc` into `cur` (both clean), in place. Returns whether `cur` changed. `note(text, by, at)`, when
-- given, hears each change in words (the Recent changes list).
function AC.Merge(cur, inc, note)
    local changed = false
    local function say(text, by, at) if note then note(text, by, at) end end
    if inc.at > cur.at then
        if inc.dead and not cur.dead then say("Core deleted", inc.by, inc.at)
        else
            if inc.name ~= cur.name then say("Renamed to " .. inc.name, inc.by, inc.at) end
            if inc.size ~= cur.size then say("Resized to " .. inc.size, inc.by, inc.at) end
            if inc.loot ~= cur.loot then say(inc.loot and ("Loot rule: " .. inc.loot) or "Loot rule cleared", inc.by, inc.at) end
            if inc.edit ~= cur.edit then say(inc.edit == "officer" and "Editing: officers only" or "Editing: officers and raid leaders", inc.by, inc.at) end
        end
        cur.at, cur.name, cur.size, cur.by, cur.dead = inc.at, inc.name, inc.size, inc.by, inc.dead
        cur.loot, cur.edit = inc.loot, inc.edit
        cur.owner = cur.owner or inc.owner
        changed = true
    end
    for k, m in pairs(inc.members) do
        local have = cur.members[k]
        if not have or m.at > have.at then
            if m.gone then if have and not have.gone then say(m.n .. " taken off", m.by, m.at) end
            elseif not have or have.gone then say(m.n .. " added", m.by, m.at)
            elseif have.r ~= m.r then say(m.n .. " is now " .. (ROLE_WORD[m.r or ""] or "unassigned"), m.by, m.at)
            elseif (have.b and true or false) ~= (m.b and true or false) then say(m.n .. (m.b and " moved to reserve" or " is a starter"), m.by, m.at) end
            cur.members[k] = m
            changed = true
        end
    end
    cur.reqs = cur.reqs or {}
    for k, q in pairs(inc.reqs or {}) do
        local have = cur.reqs[k]
        if not have or q.at > have.at then
            if not q.gone and (not have or have.gone) then say(q.n .. " asked for a spot", q.n, q.at) end
            cur.reqs[k] = q
            changed = true
        end
    end
    return changed
end

-- Recent changes: a short list kept on this client for each core (not sent anywhere).
AC.LOG_MAX = 25
function AC:Log(id, text, by, at)
    local st = acStore()
    st.log = st.log or {}
    local l = st.log[id]
    if not l then l = {}; st.log[id] = l end
    at = at or now()
    for _, e in ipairs(l) do if e.t == text and e.at == at then return end end   -- the same change heard twice
    table.insert(l, 1, { at = at, by = by, t = text })
    while #l > AC.LOG_MAX do table.remove(l) end
end
function AC:Changes(id)
    local st = acStore()
    return (st.log and st.log[id]) or {}
end

-- Files a core that came from somebody else. Returns whether anything changed.
function AC:Take(raw)
    local inc = AC.Clean(raw)
    if not inc then return false end
    local st = acStore()
    local cur = st.cores[inc.id]
    if not cur then
        local live = 0
        for _, c in pairs(st.cores) do if not c.dead then live = live + 1 end end
        if live >= AC.MAX_CORES and not inc.dead then return false end
        st.cores[inc.id] = inc
        return true
    end
    return AC.Merge(cur, inc, function(text, by, at) AC:Log(inc.id, text, by, at) end)
end

-- The live cores, by name.
function AC:List()
    local out = {}
    for _, c in pairs(acStore().cores) do if not c.dead then out[#out + 1] = c end end
    table.sort(out, function(a, b)
        if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
        return a.id < b.id
    end)
    return out
end

function AC:Get(id)
    local c = acStore().cores[id or ""]
    if c and not c.dead then return c end
    return nil
end

-- The people on a core (not taken off), role order then name.
local ROLE_RANK = { tank = 1, healer = 2, mdps = 3, rdps = 4 }
function AC:Members(id)
    local c, out = self:Get(id), {}
    if not c then return out end
    for _, m in pairs(c.members) do if not m.gone then out[#out + 1] = m end end
    table.sort(out, function(a, b)
        local ra, rb = ROLE_RANK[a.r or ""] or 9, ROLE_RANK[b.r or ""] or 9
        if ra ~= rb then return ra < rb end
        return a.n:lower() < b.n:lower()
    end)
    return out
end

-- How many of each role a core holds.
function AC:Counts(id)
    local t = { tank = 0, healer = 0, mdps = 0, rdps = 0, total = 0, reserve = 0 }
    for _, m in ipairs(self:Members(id)) do
        if m.b then t.reserve = t.reserve + 1
        else
            if m.r then t[m.r] = t[m.r] + 1 end
            t.total = t.total + 1
        end
    end
    return t
end

-- Whether this character may change cores (or this core: it can be set to officers only).
function AC:CanEdit(c)
    local rs = RS()
    if not ((rs and rs.CanManage and rs:CanManage()) and (ALLY() and ALLY():Get())) then return false end
    if type(c) == "table" and c.edit == "officer" then return GuildOS:IsOfficer() and true or false end
    return true
end

-- A time newer than every change this core has seen, so ours always wins over what came before it.
local function stamp(c)
    local t = now()
    local hi = c and c.at or 0
    for _, m in pairs(c and c.members or {}) do if m.at > hi then hi = m.at end end
    for _, q in pairs(c and c.reqs or {}) do if q.at > hi then hi = q.at end end
    return math.max(t, hi + 1)
end

-- Sends a changed core everywhere: our guild over the guild channel, every other guild by a whisper to one of
-- its online members, and the alliance sync snapshot.
function AC:_Spread(c)
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("acores", "core", { c = c }, { priority = "NORMAL" })
    end
    local ally = ALLY()
    if ally then
        for _, h in ipairs(AR:Hosts()) do
            local target = ally:PeerTarget(h.name)
            if target then ally:Send("ACOR", { c = c }, target) end
        end
    end
    local sync = GuildOS.AllianceSync
    if sync and sync.RefreshLocal then GuildOS:SafeCall(sync.RefreshLocal, sync, "acores") end
    acChanged()
end

function AC:Create(name, size)
    if not self:CanEdit() then return nil, "Only officers and raid leaders can make alliance cores." end
    name = clip(name, 32)
    if not name then return nil, "Give the core a name." end
    if #self:List() >= AC.MAX_CORES then return nil, "The alliance has " .. AC.MAX_CORES .. " cores already." end
    local id = string.format("%x%04x", now(), math.random(0, 65535))
    local c = AC.Clean({ id = id, at = now(), name = name, size = size or 20, owner = myGuild(), by = me(), members = {} })
    acStore().cores[id] = c
    self:_Spread(c)
    return c
end

-- Every change below stamps the core, spreads it and writes it in Recent changes.
local function done(self, c, text)
    self:Log(c.id, text, me(), now())
    self:_Spread(c)
    return true
end

function AC:Rename(id, name)
    local c = self:Get(id)
    name = clip(name, 32)
    if not (c and name and self:CanEdit(c)) then return false end
    c.at, c.name, c.by = stamp(c), name, me()
    return done(self, c, "Renamed to " .. name)
end

function AC:SetSize(id, size)
    local c = self:Get(id)
    if not (c and self:CanEdit(c)) then return false end
    size = num(size)
    if size ~= 10 and size ~= 20 and size ~= 40 then return false end
    c.at, c.size, c.by = stamp(c), size, me()
    return done(self, c, "Resized to " .. size)
end

function AC:Delete(id)
    local c = self:Get(id)
    if not (c and self:CanEdit(c)) then return false end
    c.at, c.dead, c.by = stamp(c), true, me()
    return done(self, c, "Core deleted")
end

-- The loot rule, a line of text ("" clears it).
function AC:SetLoot(id, text)
    local c = self:Get(id)
    if not (c and self:CanEdit(c)) then return false end
    c.at, c.loot, c.by = stamp(c), clip(text, 60), me()
    return done(self, c, c.loot and ("Loot rule: " .. c.loot) or "Loot rule cleared")
end

-- Who may change this core: "raid" (officers and raid leaders, the default) or "officer" (officers only).
function AC:SetEdit(id, mode)
    local c = self:Get(id)
    if not (c and GuildOS:IsOfficer() and self:CanEdit(c)) then return false end
    c.at, c.edit, c.by = stamp(c), (mode == "officer") and "officer" or nil, me()
    return done(self, c, c.edit and "Editing: officers only" or "Editing: officers and raid leaders")
end

local function put(c, p, t)
    local name = clip(p.name and short(p.name), 48)
    if not name then return nil end
    c.members[name:lower()] = { n = name, g = clip(p.guild, 40), c = clip(p.class, 16),
        r = ROLES[p.role] and p.role or nil, at = t, by = me(),
        s = clip(p.spec, 20), i = AC.Ilvl(p.ilvl), b = p.bench and true or nil }
    return name
end
local function onCount(c)
    local on = 0
    for _, m in pairs(c.members) do if not m.gone then on = on + 1 end end
    return on
end

-- Puts people on a core. list = { { name, guild, class, role, spec, ilvl }, ... }. Returns how many went on.
function AC:Add(id, list)
    local c = self:Get(id)
    if not (c and self:CanEdit(c)) then return 0 end
    local n, t, first = 0, stamp(c), nil
    for _, p in ipairs(list or {}) do
        if onCount(c) >= AC.MAX_MEMBERS then break end
        local name = put(c, p, t)
        if name then
            n = n + 1; first = first or name
            -- a request from them is answered by being put on the core
            local q = c.reqs and c.reqs[name:lower()]
            if q and not q.gone then c.reqs[name:lower()] = { n = q.n, g = q.g, c = q.c, r = q.r, s = q.s, i = q.i, note = q.note, at = t, gone = true } end
        end
    end
    if n > 0 then
        self:Log(c.id, n == 1 and (first .. " added") or (n .. " people added"), me(), now())
        self:_Spread(c)
    end
    return n
end

function AC:Remove(id, name)
    local c = self:Get(id)
    local k = type(name) == "string" and short(name):lower()
    if not (c and k and c.members[k] and self:CanEdit(c)) then return false end
    local m = c.members[k]
    c.members[k] = { n = m.n, g = m.g, c = m.c, r = m.r, s = m.s, i = m.i, b = m.b, at = stamp(c), by = me(), gone = true }
    return done(self, c, m.n .. " taken off")
end

function AC:SetRole(id, name, role)
    local c = self:Get(id)
    local k = type(name) == "string" and short(name):lower()
    local m = c and k and c.members[k]
    if not (m and not m.gone and ROLES[role] and self:CanEdit(c)) then return false end
    c.members[k] = { n = m.n, g = m.g, c = m.c, r = role, s = m.s, i = m.i, b = m.b, at = stamp(c), by = me() }
    return done(self, c, m.n .. " is now " .. ROLE_WORD[role])
end

-- Starter or reserve (the bench).
function AC:SetReserve(id, name, on)
    local c = self:Get(id)
    local k = type(name) == "string" and short(name):lower()
    local m = c and k and c.members[k]
    if not (m and not m.gone and self:CanEdit(c)) then return false end
    c.members[k] = { n = m.n, g = m.g, c = m.c, r = m.r, s = m.s, i = m.i, b = on and true or nil, at = stamp(c), by = me() }
    return done(self, c, m.n .. (on and " moved to reserve" or " is a starter"))
end

-- Everyone on another alliance core who is not on this one yet. Returns how many came over.
function AC:CopyFrom(id, srcId)
    local c, src = self:Get(id), self:Get(srcId)
    if not (c and src and id ~= srcId and self:CanEdit(c)) then return 0 end
    local list = {}
    for _, m in ipairs(self:Members(srcId)) do
        local mine = c.members[m.n:lower()]
        if not (mine and not mine.gone) then
            list[#list + 1] = { name = m.n, guild = m.g, class = m.c, role = m.r, spec = m.s, ilvl = m.i, bench = m.b }
        end
    end
    return self:Add(id, list)
end

----------------------------------------------------------------------
-- Requests: anyone of the alliance asks for a spot; officers and raid leaders accept or decline.
----------------------------------------------------------------------
local function myReq(c)
    return c and c.reqs and c.reqs[me():lower()]
end

-- Whether I have a request in on this core that is still open.
function AC:MyRequest(id)
    local q = myReq(self:Get(id))
    return q and not q.gone and q or nil
end

-- The open requests, oldest first.
function AC:Requests(id)
    local c, out = self:Get(id), {}
    for _, q in pairs(c and c.reqs or {}) do if not q.gone then out[#out + 1] = q end end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.n:lower() < b.n:lower() end)
    return out
end

-- I ask for a spot, as `role`, with a short note. Needs no editing rights; only my own name is ever used.
function AC:Ask(id, role, note)
    local c = self:Get(id)
    if not (c and ALLY() and ALLY():Get()) then return false, "That core is gone." end
    local mine = c.members[me():lower()]
    if mine and not mine.gone then return false, "You are on this core already." end
    if not ROLES[role] then role = "rdps" end
    local live = 0
    for _, q in pairs(c.reqs or {}) do if not q.gone then live = live + 1 end end
    if live >= AC.MAX_MEMBERS then return false, "This core has a lot of requests waiting already." end
    local rs = RS()
    local cls, _, ilvl, spec
    if rs and rs.Me then cls, _, ilvl, spec = rs:Me() end
    c.reqs = c.reqs or {}
    c.reqs[me():lower()] = { n = me(), g = myGuild(), c = cls, r = role, s = spec, i = ilvl, note = clip(note, 80), at = stamp(c) }
    self:Log(c.id, me() .. " asked for a spot", me(), now())
    self:_Spread(c)
    return true
end

function AC:CancelRequest(id)
    local c = self:Get(id)
    local q = myReq(c)
    if not (q and not q.gone) then return false end
    c.reqs[me():lower()] = { n = q.n, g = q.g, c = q.c, r = q.r, s = q.s, i = q.i, note = q.note, at = stamp(c), gone = true }
    self:_Spread(c)
    return true
end

function AC:Accept(id, name)
    local c = self:Get(id)
    local k = type(name) == "string" and name:lower()
    local q = c and k and c.reqs and c.reqs[k]
    if not (q and not q.gone and self:CanEdit(c)) then return false end
    return self:Add(id, { { name = q.n, guild = q.g, class = q.c, role = q.r, spec = q.s, ilvl = q.i } }) > 0
end

function AC:Decline(id, name)
    local c = self:Get(id)
    local k = type(name) == "string" and name:lower()
    local q = c and k and c.reqs and c.reqs[k]
    if not (q and not q.gone and self:CanEdit(c)) then return false end
    c.reqs[k] = { n = q.n, g = q.g, c = q.c, r = q.r, s = q.s, i = q.i, note = q.note, at = stamp(c), gone = true }
    return done(self, c, q.n .. "'s request declined")
end

-- Who `name` is, for adding by name: their guild, class, level and, from our own guild, spec and item level.
function AC:Lookup(name)
    local s = short(name or ""):lower()
    if s == "" then return nil end
    local function mine(full, cls)
        local db = GuildOS.db and GuildOS.db.members
        local key = GuildOS.KeyOfRosterName and GuildOS:KeyOfRosterName(full)
        local d = db and key and db[key]
        local spec = d and type(d.spec) == "string" and d.spec ~= "" and d.spec or nil
        return { name = short(full), guild = myGuild(), class = cls, spec = spec, ilvl = d and AC.Ilvl(d.avgIlvl) }
    end
    local EKO = GuildOS.EKO
    local own = EKO and EKO.Roster and EKO:Roster()
    for k, m in pairs(own or {}) do
        if k:lower() == s then return mine(m.name, m.class) end
    end
    local n = type(GetNumGuildMembers) == "function" and GetNumGuildMembers() or 0
    for i = 1, n do
        local full, _, _, _, _, _, _, _, _, _, cls = GetGuildRosterInfo(i)
        if full and short(full):lower() == s then return mine(full, cls) end
    end
    local sync = GuildOS.AllianceSync
    local hit = sync and sync.MemberIndex and sync:MemberIndex()[s]
    if hit then return { name = hit.row.n, guild = hit.guild, class = hit.row.c } end
    return nil
end

-- Adds raid sign-ups (from the sign-up list) to an alliance core, in the role they signed up for.
function AC:AddSignups(id, names)
    local rs = RS()
    if not rs then return 0 end
    local byName = {}
    for _, e in ipairs(rs:List()) do byName[e.name] = e end
    local list = {}
    for _, name in ipairs(names or {}) do
        local e = byName[name]
        if e and not e.removed then
            list[#list + 1] = { name = e.name, guild = e.guild or myGuild(), class = e.class, role = e.role,
                spec = e.spec ~= "" and e.spec or nil, ilvl = e.ilvl }
        end
    end
    return self:Add(id, list)
end

-- The snapshot every guild publishes: every core it holds, the dead ones still in their 30 days.
function AC:Snapshot()
    local out, cut = {}, now() - AC.KEEP_DEAD
    for id, c in pairs(acStore().cores) do
        if not (c.dead and c.at < cut) then
            local copy = { id = c.id, at = c.at, name = c.name, size = c.size, owner = c.owner, by = c.by, dead = c.dead,
                loot = c.loot, edit = c.edit, members = {}, reqs = {} }
            local keys = {}
            for k, m in pairs(c.members) do
                if not (m.gone and m.at < cut) then keys[#keys + 1] = k end
            end
            table.sort(keys)
            for _, k in ipairs(keys) do copy.members[#copy.members + 1] = c.members[k] end
            local rk = {}
            for k, q in pairs(c.reqs or {}) do
                if not (q.gone and q.at < cut) then rk[#rk + 1] = k end
            end
            table.sort(rk)
            for _, k in ipairs(rk) do copy.reqs[#copy.reqs + 1] = c.reqs[k] end
            out[#out + 1] = copy
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- Takes a list of cores from anywhere (a snapshot, a whisper, the guild channel). Returns the cores that changed.
function AC:TakeAll(list)
    local changed = {}
    for _, raw in ipairs(type(list) == "table" and list or {}) do
        if AC:Take(raw) then
            local c = AC.Clean(raw)
            changed[#changed + 1] = acStore().cores[c.id]
        end
    end
    return changed
end

-- From another guild, by whisper: filed, then handed on to the rest of our guild.
if GuildOS.Alliance and GuildOS.Alliance.RegisterOp then
    GuildOS.Alliance:RegisterOp("ACOR", function(data, sender, guild)
        if type(data) ~= "table" or not guild or guild == myGuild() then return end
        if AC:Take(data.c) then
            local c = acStore().cores[AC.Clean(data.c).id]
            if GuildOS.SyncService then GuildOS.SyncService:Publish("acores", "core", { c = c }, { priority = "NORMAL" }) end
            local sync = GuildOS.AllianceSync
            if sync and sync.RefreshLocal then GuildOS:SafeCall(sync.RefreshLocal, sync, "acores") end
            acChanged()
        end
    end)
end

-- From our own guild: filed. Only guild members reach this (GUILD_ONLY_DOMAINS).
if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.acores = true
    GuildOS.SyncService:On("acores", function(env)
        local d = env and env.data
        if env and env.act == "core" and type(d) == "table" and AC:Take(d.c) then acChanged() end
    end)
end

-- The alliance sync domain: what each guild holds, merged into ours wherever it comes from.
if GuildOS.AllianceSync and GuildOS.AllianceSync.Register then
    GuildOS.AllianceSync:Register("acores", {
        priority = "NORMAL",
        cap = AC.MAX_CORES,
        build = function() return AC:Snapshot() end,
        apply = function(_, data)
            if #AC:TakeAll(data) > 0 then
                local sync = GuildOS.AllianceSync
                if sync and sync.RefreshLocal then GuildOS:SafeCall(sync.RefreshLocal, sync, "acores") end
                acChanged()
            end
        end,
    })
end
