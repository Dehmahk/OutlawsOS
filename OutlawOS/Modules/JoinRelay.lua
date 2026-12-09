----------------------------------------------------------------------
-- OutlawOS - Join relay (1.43.1)
-- A join, and who invited the person, is seen by every member's game but filed only by officers' games.
-- When no officer is online, nobody files it. So a member who is not an officer keeps what they saw
-- (the joins, and their own invites) and hands it to officers as they come online. An officer who
-- files an item answers the member, who keeps holding it until every officer on the leadership roster
-- has confirmed, or 14 days pass. Officers share the log among themselves as before (audit sync).
--
-- Trust: items travel over GUILD from a current guildmate. An inviter's name on an item counts only if
-- it is the sender's own: nobody can credit a join to someone else. Times are clamped, names are
-- checked, and a client sends a bounded amount.
----------------------------------------------------------------------
local JoinRelay = {}
GuildOS.JoinRelay = JoinRelay

local DAY = 86400
local KEEP = 14 * DAY            -- an item is held this long at most
local ITEMS_MAX = 150            -- most items held at once
local PER_MSG = 4                -- items in one message
local MSGS_PER_TICK = 3          -- messages a client sends in one pass
local TICK = 180                 -- seconds between passes
local RESEND_GAP = 900           -- an item goes to the same online officers at most this often
local RECV_PER_MIN = 40          -- items an officer's client accepts from one sender in a minute

local function now() return GetServerTime() end
local function norm(n) return GuildOS.RosterLog and GuildOS.RosterLog:_NormShort(n) or n end
local function lib() return LibStub("GuildOS-LibSerialize") end

local function store()
    GuildOS.db.joinRelay = GuildOS.db.joinRelay or { items = {} }
    local r = GuildOS.db.joinRelay
    r.items = r.items or {}
    return r.items
end

function JoinRelay:Initialize()
    if self._started then return end
    self._started = true
    self:_RegisterTests()
    if C_Timer and C_Timer.NewTicker then
        -- The first pass waits for the roster to load after login.
        GuildOS.Compat.After(90, function() JoinRelay:Tick() end)
        C_Timer.NewTicker(TICK, function() GuildOS:SafeCall(function() JoinRelay:Tick() end) end)
    end
end

----------------------------------------------------------------------
-- Pure helpers (self-tested)
----------------------------------------------------------------------
-- A name an item may carry: two to 48 characters, no control or escape characters.
function JoinRelay:_ValidName(n)
    return type(n) == "string" and #n >= 2 and #n <= 48 and not n:find("[%c|]")
end

-- An item's time, clamped: never in the future, and nothing older than KEEP.
function JoinRelay:_ClampTime(t, at)
    t = tonumber(t)
    if not t then return nil end
    if t > at then t = at end
    if t < at - KEEP then return nil end
    return math.floor(t)
end

-- Every leader (rank at or above the officer threshold) of the guild, and which of them are online.
function JoinRelay:_Leaders()
    local maxRank = (GuildOS.db and GuildOS.db.settings and GuildOS.db.settings.officerMaxRank) or 1
    local all, online = {}, {}
    for i = 1, GetNumGuildMembers() or 0 do
        local name, _, rankIndex, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
        if name and rankIndex and rankIndex <= maxRank then
            local short = norm(name)
            all[#all + 1] = short
            if isOnline then online[short] = true end
        end
    end
    return all, online
end

----------------------------------------------------------------------
-- Holding (members who are not officers)
----------------------------------------------------------------------
-- A join this client saw. `author` is set only when it was this client's own invite.
function JoinRelay:Hold(target, author, at)
    if GuildOS:IsOfficer() then return end            -- officers file the log themselves
    if not self:_ValidName(target) then return end
    if not author then
        -- Someone else's invite. An officer who is online files it himself, so only a join nobody was
        -- there to file is kept, and by about one member in four, so the officers who come online later
        -- are not handed the same join by the whole guild.
        local _, online = self:_Leaders()
        if next(online) then return end
        local sum = 0
        local seed = (UnitName("player") or "") .. target
        for i = 1, #seed do sum = sum + seed:byte(i) end
        if sum % 4 ~= 0 then return end
    end
    local items = store()
    local key = target:lower()
    for _, it in ipairs(items) do
        if it.k == key and math.abs((it.t or 0) - at) < 600 then
            if author and not it.a then it.a = author; it.sent = nil; it.ack = {} end
            return
        end
    end
    items[#items + 1] = { k = key, n = target, a = author, t = at, ack = {} }
    while #items > ITEMS_MAX do table.remove(items, 1) end
end

function JoinRelay:Count()
    return #store()
end

-- One pass: drop what is done or old, then hand the rest to the officers who are online and have not
-- confirmed it. A member's wait before sending is random, so a hundred members do not answer at once.
function JoinRelay:Tick()
    if not IsInGuild() or GuildOS:IsOfficer() then return end
    local items = store()
    if #items == 0 then return end
    local t = now()
    local leaders, online = self:_Leaders()
    if #leaders == 0 then return end
    local keep, send = {}, {}
    for _, it in ipairs(items) do
        local done = true
        local pending = false
        for _, l in ipairs(leaders) do
            if not (it.ack and it.ack[l]) then
                done = false
                if online[l] then pending = true end
            end
        end
        if not done and t - (it.t or 0) < KEEP then
            keep[#keep + 1] = it
            if pending and (not it.sent or t - it.sent >= RESEND_GAP) then send[#send + 1] = it end
        end
    end
    GuildOS.db.joinRelay.items = keep
    if #send == 0 then return end
    local CS = GuildOS.CommSystem
    if not (CS and CS.MSG_TYPES and CS.MSG_TYPES.JOIN_RELAY) then return end
    local sent = 0
    local i = 1
    while i <= #send and sent < MSGS_PER_TICK do
        local batch = {}
        for j = i, math.min(i + PER_MSG - 1, #send) do
            local it = send[j]
            batch[#batch + 1] = { n = it.n, a = it.a, t = it.t }
            it.sent = t
        end
        local payload = lib():Serialize({ i = batch })
        local delay = math.random(0, 45) + sent * 5
        GuildOS.Compat.After(delay, function() CS:SendMessage(CS.MSG_TYPES.JOIN_RELAY, payload, nil, nil, "join relay") end)
        sent = sent + 1
        i = i + PER_MSG
    end
end

----------------------------------------------------------------------
-- An officer receives items
----------------------------------------------------------------------
function JoinRelay:HandleRelay(sender, data, channel)
    if channel ~= "GUILD" or type(sender) ~= "string" or type(data) ~= "string" then return end
    if not GuildOS:IsOfficer() then return end
    local RL = GuildOS.RosterLog
    if not RL then return end
    local who = RL:_CanonMember(sender) or norm(sender)
    if not RL:_IsGuildmate(who) then return end
    local ok, p = lib():Deserialize(data)
    if not ok or type(p) ~= "table" or type(p.i) ~= "table" then return end
    local t = now()
    self._recv = self._recv or {}
    local bucket = self._recv[who]
    if not bucket or t - bucket.start >= 60 then bucket = { start = t, n = 0 }; self._recv[who] = bucket end
    local acked = {}
    for idx, it in ipairs(p.i) do
        if idx > PER_MSG * 2 or bucket.n >= RECV_PER_MIN then break end
        if type(it) == "table" and self:_ValidName(it.n) then
            bucket.n = bucket.n + 1
            local at = self:_ClampTime(it.t, t)
            if at then
                local author
                -- Only the sender's own name counts as the inviter.
                if self:_ValidName(it.a) and (RL:_CanonMember(it.a) or norm(it.a)) == who then author = who end
                RL:Add({ action = "join", target = norm(it.n), author = author, timestamp = at })
                acked[#acked + 1] = it.n:lower()
            end
        end
    end
    if #acked > 0 then
        local CS = GuildOS.CommSystem
        if CS and CS.MSG_TYPES and CS.MSG_TYPES.JOIN_ACK then
            CS:SendMessage(CS.MSG_TYPES.JOIN_ACK, lib():Serialize({ k = acked }), sender, nil, "join ack")
        end
    end
end

----------------------------------------------------------------------
-- A member receives an officer's confirmation (WHISPER)
----------------------------------------------------------------------
function JoinRelay:HandleAck(sender, data, channel)
    if channel ~= "WHISPER" or type(sender) ~= "string" or type(data) ~= "string" then return end
    if GuildOS:IsOfficer() then return end
    if not GuildOS:IsOfficerByName(sender) then return end
    local ok, p = lib():Deserialize(data)
    if not ok or type(p) ~= "table" or type(p.k) ~= "table" then return end
    local who = norm(sender)
    local want = {}
    for idx, k in ipairs(p.k) do
        if idx > PER_MSG * 2 then break end
        if type(k) == "string" then want[k:lower()] = true end
    end
    for _, it in ipairs(store()) do
        if want[it.k] then
            it.ack = it.ack or {}
            it.ack[who] = true
        end
    end
end

----------------------------------------------------------------------
-- Self-tests
----------------------------------------------------------------------
function JoinRelay:_RegisterTests()
    if not GuildOS.SelfTest then return end
    local S = GuildOS.SelfTest
    S:Register("joinrelay.valid_name", function()
        if not JoinRelay:_ValidName("Ansian Nightbreeze") then return false, "good name" end
        if JoinRelay:_ValidName("A") or JoinRelay:_ValidName("x|cffff0000y") or JoinRelay:_ValidName(5) then return false, "bad name" end
        return true
    end)
    S:Register("joinrelay.clamp_time", function()
        if JoinRelay:_ClampTime(2000, 1000) ~= 1000 then return false, "future" end
        if JoinRelay:_ClampTime(1, 100 * DAY) ~= nil then return false, "too old" end
        if JoinRelay:_ClampTime(900, 1000) ~= 900 then return false, "normal" end
        return true
    end)
end
