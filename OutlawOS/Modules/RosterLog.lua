----------------------------------------------------------------------
-- Guild OS - Roster Log (guild audit trail)
-- Captures join/leave/kick/promote/demote (with actor) from system
-- messages; synced officer-authoritative (domain "audit"); absorbs the
-- old GuildManager action log. Cold-login backfill is a tracked follow-up.
----------------------------------------------------------------------
local RosterLog = {}
GuildOS.RosterLog = RosterLog

local CAP = 1000
local MAX_AGE = 90 * 86400
local BACKFILL_N = 25   -- cold-sync re-broadcast is capped to the last N events

function RosterLog:Initialize()
    GuildOS.db.rosterLog = GuildOS.db.rosterLog or { events = {} }
    GuildOS.db.rosterLog.events = GuildOS.db.rosterLog.events or {}
    if GuildOS.SyncService then
        GuildOS.SyncService:On("audit", function(env) RosterLog:OnSync(env) end)
        GuildOS.SyncService:On("joindates", function(env, sender) RosterLog:OnJoinDates(env, sender) end)
    end
    self:_StartJoinShare()
    self:_MigrateManagementLog()
    self:_SetupDetection()
    self:Prune()
    self:_DedupeJoins()   -- EKO patch
    self:_RegisterTests()
end

----------------------------------------------------------------------
-- Pure helpers (deterministic; unit-tested via /outlawos selftest)
----------------------------------------------------------------------
-- Who an event is about: the short name, except on retail, where a guild spans connected realms
-- and two members can share a name: there it is the whole key, a name without a realm on this
-- client's. Officers on different realms then file the same event under the same id (issue #184).
function RosterLog:_NormShort(name)
    if not name or name == "" then return name end
    if GuildOS.Client and GuildOS.Client.isRetail then return GuildOS:KeyOfRosterName(name) end
    return name:match("^([^-]+)") or name
end

function RosterLog:_EventId(action, target, author, ts)
    local bucket = math.floor((ts or 0) / 5)
    return string.format("%s|%s|%s|%d", tostring(action), tostring(target or ""),
        tostring(author or ""), bucket)
end

-- Each message read through GuildOS:MatchFormat, which takes "%s" and German's numbered
-- "%1$s" alike and hands the arguments back by number, whatever order the language says
-- them in (#160).
function RosterLog:_ParseSystem(msg)
    if not msg then return nil end
    msg = strtrim(msg)
    -- join: ERR_GUILD_JOIN_S = "%s has joined the guild."
    local a = GuildOS:MatchFormat(msg, ERR_GUILD_JOIN_S)
    if a and a[1] then return { action = "join", target = self:_NormShort(a[1]) } end
    -- leave: ERR_GUILD_LEAVE_S = "%s has left the guild."
    a = GuildOS:MatchFormat(msg, ERR_GUILD_LEAVE_S)
    if a and a[1] then return { action = "leave", target = self:_NormShort(a[1]) } end
    -- kick: ERR_GUILD_REMOVE_SS = "%s has been kicked out of the guild by %s."  (target, actor)
    a = GuildOS:MatchFormat(msg, ERR_GUILD_REMOVE_SS)
    if a and a[1] and a[2] then
        return { action = "kick", target = self:_NormShort(a[1]), author = self:_NormShort(a[2]) }
    end
    -- promote: ERR_GUILD_PROMOTE_SSS = "%s has promoted %s to %s."  (actor, target, rank)
    a = GuildOS:MatchFormat(msg, ERR_GUILD_PROMOTE_SSS)
    if a and a[1] and a[2] then
        return { action = "promote", target = self:_NormShort(a[2]), author = self:_NormShort(a[1]), detail = a[3] }
    end
    -- demote: ERR_GUILD_DEMOTE_SSS = "%s has demoted %s to %s."  (actor, target, rank)
    a = GuildOS:MatchFormat(msg, ERR_GUILD_DEMOTE_SSS)
    if a and a[1] and a[2] then
        return { action = "demote", target = self:_NormShort(a[2]), author = self:_NormShort(a[1]), detail = a[3] }
    end
    return nil
end

function RosterLog:_Insert(evt, store)
    store = store or (GuildOS.db.rosterLog and GuildOS.db.rosterLog.events)
    if not store or not evt then return false end
    evt.timestamp = evt.timestamp or GetServerTime()
    evt.id = evt.id or self:_EventId(evt.action, evt.target, evt.author, evt.timestamp)
    -- EKO patch: a join or leave has no author in the game's line, so two clients (or one client a
    -- second apart) filed it twice. The same join/leave of the same person within 10 minutes is one
    -- event; a copy that knows who invited them fills that in.
    if evt.action == "join" or evt.action == "leave" then
        for i = 1, #store do
            local e = store[i]
            if e.action == evt.action and e.target == evt.target and math.abs((e.timestamp or 0) - evt.timestamp) < 600 then
                if evt.author and not e.author then e.author = evt.author; return true end
                return false
            end
        end
    end
    for i = 1, #store do
        if store[i].id == evt.id then return false end   -- dedup
    end
    store[#store + 1] = evt
    while #store > CAP do table.remove(store, 1) end
    -- Somebody who left or was kicked is kept apart from the log, which is pruned: the Scanner skips them for good.
    if (evt.action == "leave" or evt.action == "kick") and GuildOS.RecruitScanner and GuildOS.RecruitScanner.NoteLeft then
        GuildOS.RecruitScanner:NoteLeft(evt.target, evt.timestamp)
    end
    return true
end

function RosterLog:Prune(now, store)
    store = store or (GuildOS.db.rosterLog and GuildOS.db.rosterLog.events)
    if not store then return 0 end
    now = now or GetServerTime()
    local removed = 0
    for i = #store, 1, -1 do
        if (store[i].timestamp or 0) < now - MAX_AGE then
            table.remove(store, i); removed = removed + 1
        end
    end
    return removed
end

-- EKO patch: fold the doubled joins/leaves (the same person within 10 minutes), keeping an author if
-- either copy had one. One pass, oldest first. Run at start-up and whenever the log is read, so a copy
-- that arrives later (another officer's sync) or a store switched after start-up is folded too.
function RosterLog:_DedupeJoins(store)
    store = store or (GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events)
    if not store then return 0 end
    local order = {}
    for i = 1, #store do order[i] = i end
    table.sort(order, function(a, b) return (store[a].timestamp or 0) < (store[b].timestamp or 0) end)
    local kept, drop, n = {}, {}, 0
    for _, i in ipairs(order) do
        local e = store[i]
        if e.action == "join" or e.action == "leave" then
            local k = tostring(e.action) .. "|" .. tostring(e.target)
            local o = kept[k]
            if o and (e.timestamp or 0) - (o.timestamp or 0) < 600 then
                o.author = o.author or e.author
                drop[i] = true
                n = n + 1
            else
                kept[k] = e
            end
        end
    end
    if n > 0 then
        for i = #store, 1, -1 do if drop[i] then table.remove(store, i) end end
    end
    return n
end

function RosterLog:GetLog(store)
    store = store or (GuildOS.db.rosterLog and GuildOS.db.rosterLog.events) or {}
    self:_DedupeJoins(store)   -- EKO patch
    local out = {}
    for i = #store, 1, -1 do out[#out + 1] = store[i] end
    -- EKO patch: newest first by time, so an older event that synced in late sits where it happened.
    table.sort(out, function(a, b) return (a.timestamp or 0) > (b.timestamp or 0) end)
    return out
end

-- Tally join/leave/kick events strictly after `since` (a server timestamp).
-- Used to feed the login digest with audit counts.
function RosterLog:CountsSince(since, store)
    store = store or (GuildOS.db.rosterLog and GuildOS.db.rosterLog.events) or {}
    local c = { join = 0, leave = 0, kick = 0 }
    for _, e in ipairs(store) do
        if (e.timestamp or 0) > (since or 0) and c[e.action] ~= nil then
            c[e.action] = c[e.action] + 1
        end
    end
    return c
end

-- Pure: the most recent up-to-N events (chronological order). Bounds the
-- cold-sync backfill so a late officer converges on the tail of the log
-- instead of us re-broadcasting the whole history every login.
function RosterLog:_Recent(store, n)
    store = store or (GuildOS.db.rosterLog and GuildOS.db.rosterLog.events) or {}
    n = n or BACKFILL_N
    local out = {}
    local first = math.max(1, #store - n + 1)
    for i = first, #store do
        out[#out + 1] = store[i]
    end
    return out
end

function RosterLog:_MigrateManagementLog()
    if GuildOS.db.rosterLog.migrated then return end
    GuildOS.db.rosterLog.migrated = true
    local old = GuildOS.db.managementLog
    if type(old) == "table" then
        for _, e in ipairs(old) do
            self:_Insert({
                action = e.action, target = e.target, author = e.author,
                detail = e.detail, timestamp = e.timestamp,
            })
        end
    end
end

function RosterLog:Clear()
    if not GuildOS:IsOfficer() then return end
    GuildOS.db.rosterLog.events = {}
    self:Refresh()
end

function RosterLog:OnSync(env)
    if env.act == "add" and env.data and env.data.evt then
        if self:_Insert(env.data.evt) then self:Refresh() end
    end
end

----------------------------------------------------------------------
-- Join dates, shared (1.53.01). A member's client learns join events only from the last 25 an officer re-sends, so
-- someone who installed the addon after joining read as new and missed the Seal, Medal and Year Banner (the day-30
-- Seal never came at day 33). An officer's client shares the join dates it knows; every client keeps the earliest it
-- hears, and EKO:JoinedAt reads them. A member whose own date is missing asks once, and an officer answers.
----------------------------------------------------------------------
local SHARE_EVERY = 6 * 3600      -- one officer's share covers the guild for this long
local SHARE_CHUNK = 60            -- names per message
local SHARE_CAP   = 3000          -- names kept
local ASK_EVERY   = 6 * 3600
local MIN_JOIN    = 1100000000    -- anything older is not a date

local function joinKey(name)
    if type(name) ~= "string" then return nil end
    local s = (name:match("^([^-]+)") or name):lower()
    if s == "" or #s > 24 then return nil end
    return s
end

-- Fold a list of { name, joinedAt } into the store, keeping the earliest date per name. Returns how many names changed.
function RosterLog:_MergeJoins(list, store, now)
    if type(list) ~= "table" or type(store) ~= "table" then return 0 end
    now = now or (GetServerTime and GetServerTime() or time())
    local n, size = 0, 0
    for _ in pairs(store) do size = size + 1 end
    for i = 1, math.min(#list, 200) do
        local e = list[i]
        local k = type(e) == "table" and joinKey(e[1]) or nil
        local t = type(e) == "table" and tonumber(e[2]) or nil
        if k and t and t >= MIN_JOIN and t <= now + 3600 then
            local old = store[k]
            if old == nil and size < SHARE_CAP then
                store[k] = t; n = n + 1; size = size + 1
            elseif old and t < old then
                store[k] = t; n = n + 1
            end
        end
    end
    return n
end

local function shareState()
    local db = GuildOS.db
    if not db then return nil end
    db.joinShare = db.joinShare or {}
    db.sharedJoins = db.sharedJoins or {}
    return db.joinShare, db.sharedJoins
end

function RosterLog:OnJoinDates(env, sender)
    local st, store = shareState()
    if not st or type(env) ~= "table" or type(env.data) ~= "table" then return end
    local now = GetServerTime and GetServerTime() or time()
    if env.act == "set" then
        st.heardAt = now
        self._answered = self._answered or {}
        for _, e in ipairs(env.data.j or {}) do
            local k = type(e) == "table" and joinKey(e[1]) or nil
            if k then self._answered[k] = GetTime and GetTime() or 0 end
        end
        if self:_MergeJoins(env.data.j, store, now) > 0 and GuildOS.EKO and GuildOS.EKO.ForgetJoined then
            GuildOS.EKO:ForgetJoined()
        end
    elseif env.act == "ask" then
        -- A member asks for their own date: answered by an officer who knows it, unless someone answers first.
        if not GuildOS:IsOfficer() then return end
        local k = joinKey(sender)
        local E = GuildOS.EKO
        if not k or not (E and E.OwnJoinedAtLocal) then return end
        local t = E.OwnJoinedAtLocal(sender:match("^([^-]+)") or sender)
        if not t or t < MIN_JOIN then return end
        self._answered = self._answered or {}
        local nowT = GetTime and GetTime() or 0
        if self._answered[k] and nowT - self._answered[k] < 600 then return end
        self._answered[k] = nowT
        local short = sender:match("^([^-]+)") or sender
        GuildOS.Compat.After(2 + math.random() * 6, function()
            if (self._answered[k] or 0) > nowT then return end   -- someone else got there first
            GuildOS.SyncService:Publish("joindates", "set", { j = { { short, t } } }, { priority = "BULK" })
        end)
    end
end

-- Officers: send every join date this client holds for the roster, a few names at a time. Skipped when an officer
-- shared within the last six hours (heardAt counts a share heard as well as one sent).
function RosterLog:ShareJoinDates()
    local st = shareState()
    if not st or not GuildOS.SyncService or not IsInGuild() or not GuildOS:IsOfficer() then return false end
    local E = GuildOS.EKO
    if not (E and E.OwnJoinedAtLocal) then return false end
    local now = GetServerTime and GetServerTime() or time()
    if now - (st.heardAt or 0) < SHARE_EVERY then return false end
    local roster = GuildOS:WholeRoster()
    if not roster then return false end
    local chunks, cur = {}, {}
    for _, full in ipairs(roster) do
        local short = full:match("^([^-]+)") or full
        local t = E.OwnJoinedAtLocal(short)
        if t and t >= MIN_JOIN and t <= now then
            cur[#cur + 1] = { short, t }
            if #cur >= SHARE_CHUNK then chunks[#chunks + 1] = cur; cur = {} end
        end
    end
    if #cur > 0 then chunks[#chunks + 1] = cur end
    if #chunks == 0 then return false end
    st.heardAt = now
    for i, list in ipairs(chunks) do
        GuildOS.Compat.After((i - 1) * 3, function()
            GuildOS.SyncService:Publish("joindates", "set", { j = list }, { priority = "BULK" })
        end)
    end
    return true
end

-- A member without their own date asks for it once every six hours.
function RosterLog:AskJoinDate()
    local st, store = shareState()
    if not st or not GuildOS.SyncService or not IsInGuild() then return false end
    local me = GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()
    local k = joinKey(me)
    if not k or store[k] then return false end
    local now = GetServerTime and GetServerTime() or time()
    if now - (st.askedAt or 0) < ASK_EVERY then return false end
    st.askedAt = now
    GuildOS.SyncService:Publish("joindates", "ask", { n = me }, { priority = "BULK" })
    return true
end

function RosterLog:_StartJoinShare()
    if not (GuildOS.Compat and GuildOS.Compat.After) then return end
    local function tick()
        pcall(self.ShareJoinDates, self)
        GuildOS.Compat.After(3600 + math.random() * 600, tick)
    end
    GuildOS.Compat.After(120 + math.random() * 120, tick)
    GuildOS.Compat.After(60 + math.random() * 60, function() pcall(self.AskJoinDate, self) end)
end

----------------------------------------------------------------------
-- Recording + detection
----------------------------------------------------------------------
function RosterLog:Add(evt)
    local inserted = self:_Insert(evt)
    if inserted then
        self:_Publish(evt)     -- broadcasts to officers if we are one; no-op for members
        self:Refresh()
    end
    return inserted
end

-- Credit a member's join to the player who recruited them, so recruiter counts include it. Fills the author of
-- the member's latest join, or files a join at the trial's start when the log has none, and shares it with the
-- officers. Returns true, or false and who the join is already credited to (it is never overwritten).
function RosterLog:CreditJoin(target, author, startedAt)
    if not target or target == "" or not author or author == "" then return false end
    local store = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    if not store then return false end
    target, author = self:_NormShort(target), self:_NormShort(author)
    local latest
    for i = #store, 1, -1 do
        local e = store[i]
        if e.action == "join" and e.target == target then
            if not latest or (e.timestamp or 0) > (latest.timestamp or 0) then latest = e end
        end
    end
    if latest then
        if type(latest.author) == "string" and latest.author ~= "" then
            return latest.author == author, latest.author
        end
        latest.author = author
        self:_Publish(latest)
        self:Refresh()
        return true
    end
    return self:Add({ action = "join", target = target, author = author, timestamp = startedAt or GetServerTime() }) and true or false
end

function RosterLog:Record(action, target, author, detail)
    return self:Add({
        action = action, target = target and self:_NormShort(target) or nil,
        author = author and self:_NormShort(author) or nil, detail = detail,
        timestamp = GetServerTime(),
    })
end

function RosterLog:Refresh()
    if self.uiRefresh then GuildOS:SafeCall(self.uiRefresh) end
end

function RosterLog:_SetupDetection()
    self._ready = false
    GuildOS.Compat.After(8, function() RosterLog._ready = true end)
    local f = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(f, "CHAT_MSG_SYSTEM")
    f:SetScript("OnEvent", function(_, _, msg)
        if GuildOS.Compat.IsSecret(msg) then return end  -- chat in lockdown: nothing readable
        if not RosterLog._ready then return end
        -- EKO patch: the game's "You have invited X..." line, as a second way to see an invite (the
        -- GuildInvite hook below is the first). Remembered 30 minutes, so their join is logged "by" this player.
        local text = strtrim(msg or "")
        local inv = ERR_GUILD_INVITE_S and GuildOS:MatchFormat(text, ERR_GUILD_INVITE_S)
        local invName = (inv and inv[1]) or text:match("^You have invited (.-) to join")
        if invName then
            RosterLog:_RememberInvite(invName)
            return
        end
        local evt = RosterLog:_ParseSystem(msg)
        if evt and evt.action == "join" then
            if RosterLog:_TakeOwnInvite(evt.target) then
                local me = GuildOS.Compat.PlayerName() or UnitName("player")
                evt.author = RosterLog:_CanonMember(me) or RosterLog:_NormShort(me)
            else
                -- Not this client's invite: a guildmate may have said theirs (an invite claim).
                evt.author = RosterLog:_TakeClaim(evt.target)
            end
        end
        if evt then RosterLog:Add(evt) end
        -- A member who is not an officer keeps the join, to hand to an officer later (JoinRelay).
        if evt and evt.action == "join" and GuildOS.JoinRelay then
            GuildOS:SafeCall(GuildOS.JoinRelay.Hold, GuildOS.JoinRelay, evt.target, evt.author, GetServerTime())
        end
        -- With the guild's switch for new members on, an officer's client asks for a fresh roster: the
        -- trial starts from the roster line, never from this one's name (#249).
        if evt and evt.action == "join" and GuildOS.TrialTracker then
            GuildOS:SafeCall(GuildOS.TrialTracker.OnJoin, GuildOS.TrialTracker, evt.target)
        end
        -- And whoever leaves or is removed leaves the roster it compares against: back, they are new.
        if evt and (evt.action == "leave" or evt.action == "kick") and GuildOS.TrialTracker then
            GuildOS:SafeCall(GuildOS.TrialTracker.OnLeave, GuildOS.TrialTracker, evt.target)
        end
    end)
end

-- EKO patch: who this player invited, by name, for 30 minutes. Fed by a hook on the game's own invite
-- (GuildInvite: /ginvite, the guild window, right-click Invite, any addon) and by the system line.
function RosterLog:_RememberInvite(name)
    if type(name) ~= "string" or name == "" then return end
    self._invited = self._invited or {}
    self._invited[self:_NormShort(name)] = GetServerTime()
    self:_BroadcastClaim(name)
    -- Engagement counts the same invite: every /ginvite this player types, whoever's addon sends it.
    if GuildOS.RecruitEngagement and GuildOS.RecruitEngagement.RecordInvite then
        GuildOS:SafeCall(GuildOS.RecruitEngagement.RecordInvite, GuildOS.RecruitEngagement, name)
    end
end

----------------------------------------------------------------------
-- Invite claims (1.43.0). Only the inviter's own client sees an invite, and only an officer's client may
-- share the join log, so a recruiter without officer rank was never credited. Now every client that sees
-- its own invite says so to the guild ("I invited X"); an officer's client files the claim and credits
-- the join to the sender, whether the join was logged first or last.
----------------------------------------------------------------------
local CLAIM_TTL = 1800          -- a claim waits this long for the join
local CLAIM_MAX = 200           -- claims kept at once
local CLAIM_SEND_GAP = 20       -- seconds before the same name is claimed again
local CLAIM_PER_MIN = 20        -- most claims a client sends in a minute

-- Does a claimed name stand for this joined player? The same name, or the first name the inviter typed
-- ("Ansian") for a player the game names in full ("Ansian Nightbreeze"). Never case-sensitive.
function RosterLog:_NameMatches(claimed, target)
    if type(claimed) ~= "string" or type(target) ~= "string" or claimed == "" or target == "" then return false end
    local c, t = claimed:lower(), target:lower()
    if c == t then return true end
    return t:sub(1, #c + 1) == c .. " "
end

-- The guild's own spelling of a member's name: exact, or the one member a first name stands for.
-- Nil when the roster does not hold it, or when two members share that first name.
function RosterLog:_CanonMember(name)
    if type(name) ~= "string" or name == "" then return nil end
    local want = self:_NormShort(name):lower()
    local found, n = nil, 0
    for i = 1, GetNumGuildMembers() or 0 do
        local full = GetGuildRosterInfo(i)
        if full then
            local short = self:_NormShort(full)
            local low = short:lower()
            if low == want then return short end
            if low:sub(1, #want + 1) == want .. " " then found, n = short, n + 1 end
        end
    end
    if n == 1 then return found end
    return nil
end

function RosterLog:_IsGuildmate(name)
    if type(name) ~= "string" or name == "" then return false end
    local want = self:_NormShort(name):lower()
    for i = 1, GetNumGuildMembers() or 0 do
        local full = GetGuildRosterInfo(i)
        if full and self:_NormShort(full):lower() == want then return true end
    end
    return false
end

-- Send "I invited X". Any member's client, officer or not. Throttled, so a stuck macro cannot flood.
function RosterLog:_BroadcastClaim(name)
    local CS = GuildOS.CommSystem
    if not (CS and CS.MSG_TYPES and CS.MSG_TYPES.INVITE_CLAIM and IsInGuild()) then return end
    local now = GetServerTime()
    self._claimSent = self._claimSent or {}
    local key = name:lower()
    if self._claimSent[key] and now - self._claimSent[key] < CLAIM_SEND_GAP then return end
    self._claimMinute = self._claimMinute or { start = now, n = 0 }
    if now - self._claimMinute.start >= 60 then self._claimMinute = { start = now, n = 0 } end
    if self._claimMinute.n >= CLAIM_PER_MIN then return end
    self._claimMinute.n = self._claimMinute.n + 1
    self._claimSent[key] = now
    local LibSerialize = LibStub("GuildOS-LibSerialize")
    CS:SendMessage(CS.MSG_TYPES.INVITE_CLAIM, LibSerialize:Serialize({ n = name:sub(1, 48) }), nil, nil, "invite claim")
end

-- A claim from a guildmate (CommSystem INVITE_CLAIM). The sender is the envelope's, never the payload's; it
-- must arrive over GUILD from a current guildmate, and only officers' clients keep it (they share the log).
function RosterLog:HandleInviteClaim(sender, data, channel)
    if channel ~= "GUILD" or type(sender) ~= "string" or type(data) ~= "string" then return end
    if not (GuildOS.IsOfficer and GuildOS:IsOfficer()) then return end
    local ok, p = pcall(function() return select(2, LibStub("GuildOS-LibSerialize"):Deserialize(data)) end)
    if not ok or type(p) ~= "table" or type(p.n) ~= "string" then return end
    local name = strtrim(p.n)
    if #name < 2 or #name > 48 or name:find("[%c|]") then return end
    local who = self:_CanonMember(sender) or self:_NormShort(sender)
    if not self:_IsGuildmate(who) then return end
    local now = GetServerTime()
    self._claims = self._claims or {}
    for k, c in pairs(self._claims) do if now - c.at > CLAIM_TTL then self._claims[k] = nil end end
    local count = 0
    for _ in pairs(self._claims) do count = count + 1 end
    if count >= CLAIM_MAX then return end
    local key = name:lower()
    if self._claims[key] then return end            -- the first claim stands; nobody takes it over
    self._claims[key] = { who = who, at = now, name = name }
    -- The join may already be in the log with nobody on it: fill it in.
    local store = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    if not store then return end
    for i = #store, 1, -1 do
        local e = store[i]
        if e.action == "join" and (not e.author or e.author == "") and now - (e.timestamp or 0) < CLAIM_TTL
            and self:_NameMatches(name, e.target) then
            self:CreditJoin(e.target, who)
            self._claims[key] = nil
            return
        end
    end
end

-- The claim waiting for this joined player, taken off the list. Nil when there is none.
function RosterLog:_TakeClaim(target)
    if not self._claims then return nil end
    local now = GetServerTime()
    for k, c in pairs(self._claims) do
        if now - c.at <= CLAIM_TTL and self:_NameMatches(c.name, target) then
            self._claims[k] = nil
            return c.who
        end
    end
    return nil
end

-- This client's own invite for the joined player (also by first name), taken off the list.
function RosterLog:_TakeOwnInvite(target)
    if not self._invited then return false end
    local now = GetServerTime()
    for k, at in pairs(self._invited) do
        if now - at < CLAIM_TTL and self:_NameMatches(k, target) then
            self._invited[k] = nil
            return true
        end
    end
    return false
end

if hooksecurefunc then
    if GuildInvite then
        hooksecurefunc("GuildInvite", function(name) RosterLog:_RememberInvite(name) end)
    end
    if C_GuildInfo and C_GuildInfo.Invite then
        hooksecurefunc(C_GuildInfo, "Invite", function(name) RosterLog:_RememberInvite(name) end)
    end
end

function RosterLog:_Publish(evt)
    if not GuildOS.SyncService or not GuildOS:IsOfficer() then return end
    -- broadcast; convergence is by id-dedup on receipt (no rev, no ACK).
    GuildOS.SyncService:Publish("audit", "add", { evt = evt })
end

-- Cold-sync backfill: re-broadcast the last BACKFILL_N audit events so an
-- officer offline when they were recorded fills the tail of the log on login.
-- The audit domain is append-only and id-deduped (no revision), so this is
-- idempotent: _Insert drops an event a peer already holds and inserts one it
-- missed. No revision is involved and none is bumped. Bounded by _Recent to
-- avoid dumping unbounded history. Officers only. Called from HandleRequest.
function RosterLog:Backfill()
    if not GuildOS.SyncService or not GuildOS:IsOfficer() then return end
    -- Every officer re-sent the whole tail on every answered request; once per ten minutes still reaches a new login.
    local t = GetTime and GetTime() or 0
    if self._backfillAt and t - self._backfillAt < 600 then return end
    self._backfillAt = t
    local recent = self:_Recent()
    for i = 1, #recent do
        self:_Publish(recent[i])
    end
end

----------------------------------------------------------------------
-- Self-tests
----------------------------------------------------------------------
function RosterLog:_RegisterTests()
    if not GuildOS.SelfTest then return end
    local S = GuildOS.SelfTest
    -- The names as this client files them: with the realm on retail (#184).
    local grefer, daniel = RosterLog:_NormShort("Grefer"), RosterLog:_NormShort("Daniel")
    S:Register("rosterlog.parse_join", function()
        local e = RosterLog:_ParseSystem("Grefer has joined the guild.")
        if not e or e.action ~= "join" or e.target ~= grefer then return false, "join" end
        return true
    end)
    S:Register("rosterlog.parse_kick", function()
        local e = RosterLog:_ParseSystem("Grefer has been kicked out of the guild by Daniel.")
        if not e or e.action ~= "kick" or e.target ~= grefer or e.author ~= daniel then return false, "kick" end
        return true
    end)
    S:Register("rosterlog.parse_promote", function()
        local e = RosterLog:_ParseSystem("Daniel has promoted Grefer to Officer.")
        if not e or e.action ~= "promote" or e.target ~= grefer or e.author ~= daniel then return false, "promote" end
        return true
    end)
    S:Register("rosterlog.claim_match", function()
        if not RosterLog:_NameMatches("ansian", "Ansian Nightbreeze") then return false, "first name" end
        if not RosterLog:_NameMatches("Ansian Nightbreeze", "ansian nightbreeze") then return false, "case" end
        if RosterLog:_NameMatches("Ans", "Ansian Nightbreeze") then return false, "partial word" end
        if RosterLog:_NameMatches("Bob", "Ansian Nightbreeze") then return false, "other" end
        return true
    end)
    S:Register("rosterlog.joinshare", function()
        local store = {}
        local n = RosterLog:_MergeJoins({ { "Toius", 1700000000 }, { "bad", "x" }, { "Toius-Realm", 1690000000 } }, store, 1800000000)
        if n ~= 2 or store.toius ~= 1690000000 then return false, "merge" end
        if RosterLog:_MergeJoins({ { "Toius", 1710000000 } }, store, 1800000000) ~= 0 then return false, "keeps earliest" end
        if RosterLog:_MergeJoins({ { "Future", 1900000000 } }, store, 1800000000) ~= 0 then return false, "future" end
        return true
    end)
    S:Register("rosterlog.dedup", function()
        local store = {}
        local a = RosterLog:_Insert({ action = "join", target = "X", timestamp = 100 }, store)
        local b = RosterLog:_Insert({ action = "join", target = "X", timestamp = 101 }, store)  -- same 5s bucket
        if not a or b or #store ~= 1 then return false, "dedup" end
        return true
    end)
    S:Register("rosterlog.prune", function()
        local store = { { action = "join", target = "Y", timestamp = 1, id = "y" } }
        local n = RosterLog:Prune(1 + MAX_AGE + 1, store)
        if n ~= 1 or #store ~= 0 then return false, "prune" end
        return true
    end)
    S:Register("rosterlog.counts", function()
        local store = { { action="join", timestamp=10 }, { action="kick", timestamp=20 }, { action="join", timestamp=5 } }
        local c = RosterLog:CountsSince(8, store)
        if c.join ~= 1 or c.kick ~= 1 then return false, "counts" end
        return true
    end)
    S:Register("rosterlog.recent_window", function()
        local store = {}
        for i = 1, 5 do store[i] = { action = "join", target = "P" .. i, timestamp = i, id = "e" .. i } end
        local out = RosterLog:_Recent(store, 3)
        if #out ~= 3 or out[1].id ~= "e3" or out[3].id ~= "e5" then
            return false, "should return the last 3 in order"
        end
        local few = RosterLog:_Recent({ { id = "z" } }, 3)
        if #few ~= 1 or few[1].id ~= "z" then return false, "fewer than N returns all" end
        if #RosterLog:_Recent({}, 3) ~= 0 then return false, "empty store" end
        return true
    end)
end
