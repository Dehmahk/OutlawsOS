----------------------------------------------------------------------
-- Guild OS - Communication System
-- Handles addon-to-addon communication for syncing member data
----------------------------------------------------------------------
local CommSystem = {}
GuildOS.CommSystem = CommSystem
local L = GuildOS.L

local LibSerialize = LibStub("GuildOS-LibSerialize")
local LibDeflate = LibStub("LibDeflate")

-- Trial batches are small, frequent guild messages. A lower compression level avoids the
-- expensive high-level search LibDeflate selects for short payloads; the wire format is unchanged.
local TR_COMPRESSION = { level = 3 }

-- Message types
CommSystem.MSG_TYPES = {
    BROADCAST = "BC",    -- Full data broadcast
    REQUEST   = "RQ",    -- Request data from someone
    RESPONSE  = "RS",    -- Response to a request
    PING      = "PI",    -- Presence ping
    PONG      = "PO",    -- Presence response
    SYNC_NOW  = "SY",    -- the owner's sync button: every client refreshes its who's-online ping and sends its member data (owner only, GUILD)
    VERSION   = "VR",    -- Version check
    ALT_LINK  = "AL",    -- Alt/main link table sync (officer-authored; all members store)
    ALT_LINK2 = "A2",    -- the same table with the time each link last changed; merged, never replaced
    SELF_ALT  = "SA",    -- member self-claim of own alts (officers replay via LinkAlt)
    RAID_DATA = "RD",    -- Raid attendance + session sync (officer only)
    RAID_DELETE = "RX",  -- Delete a raid session (officer only; sender verified)
    NOTES_ALL = "OA",    -- Bulk officer notes sync (officer only)
    WELCOME_INTENT = "WI",-- Officer declares intent to welcome a member (race coordination)
    WELCOME_CLAIM = "WC",-- Welcome message sent (suppresses remaining timers)
    SYNC_V2   = "SV",    -- SyncService v2 versioned envelope (points/events/bank/polls)
    RECRUIT_INFO = "RI", -- Recruitment status broadcast (officer → all members)
    LFG       = "LG",    -- member self-declared LFG availability (sender bound)
    -- NOT "LP": that code is the wishlist's loot prio, matched by its literal further down.
    LFG_GROUP = "GF",    -- a group being formed (sender bound; GUILD only; issue #341)
    LFG_JOIN  = "GJ",    -- a request for a spot and its answer (WHISPER only; issue #341)
    RECRUIT_STATS = "RE",-- self-reported recruitment engagement (sender bound; officers aggregate).
                         -- NOT "RS": that code is already RESPONSE above; "RE" is the free code.
    JOIN_RELAY = "JR",   -- joins a member saw and an officer may have missed, handed over (GUILD; sender bound)
    JOIN_ACK  = "JK",    -- an officer's confirmation of those joins (WHISPER only)
    INVITE_CLAIM = "IC", -- "I invited X": any member's own invite, told to the guild (sender bound; GUILD only)
    MAP_POS   = "MP",    -- live guild-map position (sender bound; GUILD-only; clamped)
}

-- Throttle settings
CommSystem.THROTTLE_INTERVAL = 5  -- seconds between broadcasts
CommSystem.lastBroadcast = 0

function CommSystem:Initialize()
    -- Addon messages on Guild OS's prefix.
    local frame = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(frame, "CHAT_MSG_ADDON")
    frame:SetScript("OnEvent", function(_, _, prefix, msg, channel, sender)
        if prefix == GuildOS.PREFIX then
            -- Timed by the type it carried (issue #324); a chunk still waiting for the rest says "chunk".
            local st, t = GuildOS.State.comm, GuildOS.Perf:Start()
            st.recvKind = nil
            -- A packet that breaks a handler is dropped, not raised: anyone can whisper this prefix.
            local ok, err = pcall(CommSystem.OnMessageReceived, CommSystem, msg, channel, sender)
            if not ok then
                st.recvErrors = (st.recvErrors or 0) + 1
                st.lastRecvError = tostring(err)
            end
            GuildOS.Perf:Stop("guild sync in " .. (st.recvKind or "chunk"), t, #msg)
        end
    end)

    -- Periodic sync timer (every 5 minutes): PUSH our own data.
    C_Timer.NewTicker(600, function()
        if IsInGuild() then
            CommSystem:BroadcastMyData(false, true)
        -- Keep members' copy of the recruitment ad fresh while enabled. Officers and Recruiters (EKO
        -- patch) both send it; BroadcastStatus checks which one this client is.
        if GuildOS.Recruitment and GuildOS:CanRecruit() and GuildOS.db.recruitment and GuildOS.db.recruitment.enabled then
            C_Timer.After(13, function()
                -- reassert: re-send the ad with its own stamp, so a periodic send can never be newer than an edit
                GuildOS.Recruitment:BroadcastStatus(true, true)
            end)
        end
            if GuildOS:IsOfficer() then
                if GuildOS.TrialTracker then
                    C_Timer.After(5, function()
                        GuildOS.TrialTracker:BroadcastTrials(2 * 86400)   -- only what changed in two days; the rest went at login
                    end)
                end
                if GuildOS.RaidTracker then
                    C_Timer.After(10, function()
                        GuildOS.RaidTracker:BroadcastRaidData()
                    end)
                end
                -- And the guild's officer threshold, for a client that missed the change (issue #81),
                -- and on retail its loot system (issue #185).
                C_Timer.After(15, function()
                    GuildOS:PublishOfficerMaxRank()
                    GuildOS:PublishEventMaxRank()   -- who creates events (issue #283)
                    if GuildOS.Calendar then GuildOS.Calendar:PublishMemberKinds() end   -- and which kinds (issue #308)
                    GuildOS:PublishLootSystem()
                    if GuildOS.CoreManager then GuildOS.CoreManager:PublishAllLoot() end   -- each core's own (issue #338)
                    if GuildOS.Readiness then GuildOS.Readiness:PublishMinIlvl() end  -- Forever (issue #206)
                    if GuildOS.Founding and GuildOS:IsFeatureEnabled("founding") then GuildOS.Founding:Publish() end  -- Forever (issue #208)
                    if GuildOS.TrialTracker then GuildOS.TrialTracker:PublishConfig() end  -- the trials' length and switch (#249)
                end)
            end
        end
    end)

    -- Periodic re-REQUEST (self-healing PULL) on a slower, jittered cadence.
    -- The 300s ticker above only broadcasts our own data; without this a client
    -- that missed a peer's one broadcast would never re-pull it within the
    -- session. Kept on a separate 10-min timer; the 0-15s jitter spreads the
    -- guild-wide REQUEST fan-out across clients. Only a peer's own data was throttled
    -- (THROTTLE_INTERVAL), and an officer's backfills went out on every request until
    -- each peer answered once per ANSWER_GAP (issue #324).
    C_Timer.NewTicker(600, function()
        if IsInGuild() then
            C_Timer.After(math.random() * 15, function()
                if IsInGuild() then CommSystem:RequestAllData() end
            end)
        end
    end)

    -- Reliable startup sync (first-open PUSH). Initialize() only runs AFTER the
    -- guild DB is resolved (via InitModules), so this fires even on a COLD login
    -- where OnEnterWorld bailed out before self.db existed. This is what makes a
    -- freshly-installed member's data reach the guild promptly instead of waiting
    -- up to 5 minutes for the first periodic tick.
    C_Timer.After(3, function()
        if not IsInGuild() then return end
        if GuildOS.DataCollector then GuildOS.DataCollector:CollectMyData() end
        if GuildOS.AttunementTracker then GuildOS.AttunementTracker:ScanAttunements() end
        C_Timer.After(2, function()
            if IsInGuild() then CommSystem:BroadcastMyData() end
        end)
    end)

    -- First-open PULL: a small staggered burst (not a single shot) so a newly
    -- installed member reliably pulls existing members' data even if the first
    -- request is dropped or peers are still loading when it goes out.
    for _, delay in ipairs({ 8, 25, 60 }) do
        C_Timer.After(delay, function()
            if IsInGuild() then CommSystem:RequestAllData() end
        end)
    end
end

-- Chunking settings
CommSystem.CHUNK_SIZE = 230  -- Leave room for chunk header + "M:xxxx:nn:nn:"
CommSystem.pendingMessages = {}  -- [sender] = { chunks = {}, total = 0, received = 0 }

----------------------------------------------------------------------
-- Member-data counters (issue #312). Every drop on the way from a guildmate's broadcast to
-- db.members was silent, so "sync does nothing" could not be told apart from "nobody sent".
-- Per sender, this session only: what arrived, what was stored, what was dropped and why.
-- A message lost before its type is known (it would not decode, decompress or reassemble)
-- counts as dropped too, whatever it carried, so the Audit line says "messages", not member data.
----------------------------------------------------------------------
CommSystem.MAX_STAT_SENDERS = 200   -- a busy guild's worth; past it only the totals grow
CommSystem.syncStats = { senders = {}, nSenders = 0, received = 0, stored = 0, dropped = 0, reasons = {} }

function CommSystem:_CountPayload(sender, outcome, reason)
    local st = self.syncStats
    local s = st.senders[sender or "?"]
    if not s and st.nSenders < self.MAX_STAT_SENDERS then
        s = { received = 0, stored = 0, dropped = 0, reasons = {} }
        st.senders[sender or "?"] = s
        st.nSenders = st.nSenders + 1
    end
    st.received = st.received + 1
    if s then s.received = s.received + 1 end
    if outcome == "stored" then
        st.stored = st.stored + 1
        if s then s.stored = s.stored + 1 end
        -- The sync the player asked for counts members, not messages.
        if self._syncWindow and sender then self._syncWindow[sender] = true end
    else
        reason = reason or "rejected"
        st.dropped = st.dropped + 1
        st.reasons[reason] = (st.reasons[reason] or 0) + 1
        if s then
            s.dropped = s.dropped + 1
            s.reasons[reason] = (s.reasons[reason] or 0) + 1
        end
    end
end

-- The session's counters: totals, the reason most drops had (or nil), and the per-sender table.
function CommSystem:SyncCounters()
    local st = self.syncStats
    local top, topN = nil, 0
    for r, n in pairs(st.reasons) do
        if n > topN or (n == topN and top and r < top) then top, topN = r, n end
    end
    return { received = st.received, stored = st.stored, dropped = st.dropped,
             topReason = top, topCount = topN, senders = st.senders }
end

-- How a drop reason reads to the player (Audit > Sync).
CommSystem.DROP_REASON_TEXT = {
    decode = L["could not decode"], decompress = L["could not decompress"], chunks = L["chunks lost"],
    rejected = L["missing name or class"], stale = L["older than stored"],
}

----------------------------------------------------------------------
-- Send a message to guild (with chunking for large payloads)
----------------------------------------------------------------------
-- `kind`, optional, names it in /outlawos perf (SyncService passes its domain); else the type does.
function CommSystem:SendMessage(msgType, data, target, priority, kind, now)
    local payload = msgType .. ":" .. (data or "")

    -- Keep the existing whole-send allocation measurement. For TR, add nested
    -- time-only measurements to separate compression from addon-channel encoding.
    local perf = GuildOS.Perf
    local t = perf:Start()
    local compressStart = msgType == "TR" and perf:Start(true)
    local compressed = LibDeflate:CompressDeflate(payload, msgType == "TR" and TR_COMPRESSION or nil)
    if compressStart then perf:Stop("trial sync out compress", compressStart, #payload, true) end
    local encodeStart = msgType == "TR" and perf:Start(true)
    local encoded = LibDeflate:EncodeForWoWAddonChannel(compressed)
    perf:Stop("guild sync out " .. (kind or msgType), t, #encoded)
    if encodeStart then perf:Stop("trial sync out encode", encodeStart, #encoded, true) end

    local len = #encoded
    if len <= 250 then
        -- Single message, no chunking needed (prefix with "S:").
        -- Cap at 250 so "S:" + payload stays safely under the 255-byte addon-message limit.
        local msg = "S:" .. encoded
        self:SendRaw(msg, target, priority, now)
    else
        -- Multi-chunk: prefix each with "M:msgId:chunkIndex:totalChunks:"
        local msgId = string.format("%X", math.random(0, 0xFFFF))
        local totalChunks = math.ceil(len / self.CHUNK_SIZE)
        for i = 1, totalChunks do
            local startPos = (i - 1) * self.CHUNK_SIZE + 1
            local endPos = math.min(i * self.CHUNK_SIZE, len)
            local chunk = encoded:sub(startPos, endPos)
            local header = string.format("M:%s:%d:%d:", msgId, i, totalChunks)
            C_Timer.After((i - 1) * 0.1, function()
                self:SendRaw(header .. chunk, target, priority)
            end)
        end
    end
end

-- The fast lane: a small, one-part message a player just made (a snowball, a valentine, a keepsake gift) goes out
-- at once instead of waiting behind the big syncs in ChatThrottleLib's queue. It has its own budget, FAST_BURST
-- messages with one more every FAST_REFILL seconds; past it, the message takes the ALERT queue as before, so a
-- burst can never add to the game's throttle.
CommSystem.FAST_BURST, CommSystem.FAST_REFILL = 4, 2.5
function CommSystem:_FastToken()
    local t = GetTime and GetTime() or 0
    local b = self._fast
    if not b then b = { tokens = self.FAST_BURST, at = t }; self._fast = b end
    b.tokens = math.min(self.FAST_BURST, b.tokens + (t - b.at) / self.FAST_REFILL)
    b.at = t
    if b.tokens >= 1 then
        b.tokens = b.tokens - 1
        self.fastSent = (self.fastSent or 0) + 1
        return true
    end
    self.fastQueued = (self.fastQueued or 0) + 1
    return false
end

function CommSystem:SendRaw(msg, target, priority, now)
    if target then
        GuildOS:NoteWhisper(target) -- a guildmate gone since they asked answers "No player named" (issue #326)
        GuildOS.Compat.SendAddonMessage(GuildOS.PREFIX, msg, "WHISPER", target, "NORMAL")
    elseif now and GuildOS.Compat.SendAddonMessageNow and self:_FastToken() then
        GuildOS.Compat.SendAddonMessageNow(GuildOS.PREFIX, msg, "GUILD", nil)
    else
        GuildOS.Compat.SendAddonMessage(GuildOS.PREFIX, msg, "GUILD", nil, now and "ALERT" or priority or "BULK")
    end
end

----------------------------------------------------------------------
-- Limits on what can arrive (a whisper can come from anyone)
----------------------------------------------------------------------
-- Only a guildmate can send on GUILD, so its limits are wide: real syncs (trials, professions, the guild
-- bank, alliance data) run to hundreds of parts, and a client sends several at once at login. A whisper can
-- come from anyone, so it is held tight.
CommSystem.MAX_PARTS         = 4096        -- parts in one message, over GUILD
CommSystem.MAX_PARTS_WHISPER = 256         -- ... and over a whisper
CommSystem.MAX_OPEN          = 64          -- messages one sender can have half-received, over GUILD
CommSystem.MAX_OPEN_WHISPER  = 4           -- ... and over a whisper
CommSystem.MAX_INFLATE       = 16 * 1024 * 1024  -- bytes a GUILD message may expand to
CommSystem.MAX_INFLATE_WHISPER = 2 * 1024 * 1024 -- ... and a whisper
CommSystem.openBySender      = CommSystem.openBySender or {}

CommSystem.REPEAT_WINDOW, CommSystem.REPEAT_MAX = 300, 512
function CommSystem:_SeenRecently(sender, encoded)
    local seen = self._rxSeenRaw
    if not seen or (self._rxSeenRawN or 0) >= self.REPEAT_MAX then seen = {}; self._rxSeenRaw = seen; self._rxSeenRawN = 0 end
    local sum = sender .. ":" .. #encoded .. ":" .. LibDeflate:Adler32(encoded)
    local t = GetTime and GetTime() or 0
    local at = seen[sum]
    if at and t - at <= self.REPEAT_WINDOW then return true end
    if not at then self._rxSeenRawN = (self._rxSeenRawN or 0) + 1 end
    seen[sum] = t
    return false
end

function CommSystem:_MaxInflate(channel)
    return (channel == "GUILD") and self.MAX_INFLATE or self.MAX_INFLATE_WHISPER
end

function CommSystem:_ReleaseOpen(slot)
    if not slot then return end
    local n = (self.openBySender[slot] or 0) - 1
    self.openBySender[slot] = n > 0 and n or nil
end

----------------------------------------------------------------------
-- Receive a message
----------------------------------------------------------------------
-- channel is the addon-message distribution ("GUILD", "WHISPER", "PARTY", ...)
-- from CHAT_MSG_ADDON. Threaded to the type dispatch so handlers can bind trust
-- to how a message arrived, not just to who claims to have authored the body.
-- For a reassembled multi-chunk message this is the channel of the arriving
-- chunk; every chunk of one message travels over the same distribution.
function CommSystem:OnMessageReceived(msg, channel, sender)
    -- Don't process our own messages
    local myName = GuildOS.Compat.PlayerName()
    if sender == myName or sender == GuildOS:GetPlayerKey(myName) then
        return
    end

    local encoded
    local prefix = msg:sub(1, 2)

    if prefix == "S:" then
        -- Single (non-chunked) message
        encoded = msg:sub(3)
    elseif prefix == "M:" then
        -- Multi-chunk message: "M:msgId:chunkIndex:totalChunks:data"
        local msgId, idx, total, chunkData = msg:match("^M:(%x+):(%d+):(%d+):(.+)$")
        if not msgId then return end
        idx = tonumber(idx)
        total = tonumber(total)
        -- A message is at most MAX_PARTS parts and a part is one of them. A whisper, which anyone can send,
        -- gets fewer, and each sender has one message open per kind of channel, so a stranger can
        -- not fill the table (the 30s timeout frees each).
        local guild = (channel == "GUILD")
        local maxParts = guild and self.MAX_PARTS or self.MAX_PARTS_WHISPER
        if not idx or not total or total < 1 or total > maxParts or idx < 1 or idx > total then return end

        local key = sender .. ":" .. msgId
        if not self.pendingMessages[key] then
            local slot = sender .. (guild and "|g" or "|w")
            local open = self.openBySender[slot] or 0
            if open >= (guild and self.MAX_OPEN or self.MAX_OPEN_WHISPER) then return end
            self.openBySender[slot] = open + 1
            local started = { chunks = {}, total = total, received = 0, bytes = 0, slot = slot }
            self.pendingMessages[key] = started
            -- Timeout: clean up after 30s. Still waiting then, a chunk was lost: counted, not
            -- silent (issue #312). A finished message has left the table already.
            C_Timer.After(30, function()
                if self.pendingMessages[key] == started then
                    self.pendingMessages[key] = nil
                    self:_ReleaseOpen(started.slot)
                    self:_CountPayload(sender, "dropped", "chunks")
                end
            end)
        end

        local pending = self.pendingMessages[key]
        if pending.total ~= total then return end   -- a part that disagrees about the size is not part of it
        if not pending.chunks[idx] then
            pending.bytes = pending.bytes + #chunkData
            if pending.bytes > pending.total * 255 then   -- a part is at most one addon message
                self.pendingMessages[key] = nil
                self:_ReleaseOpen(pending.slot)
                self:_CountPayload(sender, "dropped", "size")
                return
            end
            pending.chunks[idx] = chunkData
            pending.received = pending.received + 1
        end

        if pending.received < pending.total then
            return  -- Still waiting for more chunks
        end

        -- All chunks received, reassemble
        local parts = {}
        for i = 1, pending.total do
            parts[i] = pending.chunks[i] or ""
        end
        encoded = table.concat(parts)
        self.pendingMessages[key] = nil
        self:_ReleaseOpen(pending.slot)
        -- The same large message from the same guildmate again within five minutes (a sync answered twice, a
        -- broadcast repeated unchanged) is dropped here, before it is decoded, inflated and unpacked: the
        -- first copy was already taken. Only multi-part GUILD messages: small ones (pings, requests) must
        -- each be answered, and a whisper is an answer to this client.
        if guild and self:_SeenRecently(sender, encoded) then
            self.repeatsSkipped = (self.repeatsSkipped or 0) + 1   -- not a drop: the first copy was taken
            if GuildOS.Perf and GuildOS.Perf.Count then GuildOS.Perf:Count("guild sync repeat skipped before inflate") end
            return
        end
    else
        -- Legacy (untagged) message — treat as single
        encoded = msg
    end

    -- Decode and decompress. The outer per-message timer retains total allocation
    -- accounting; these nested timers split the CPU time without double-counting garbage.
    -- A message that fails here is lost with its type unknown: counted (issue #312).
    local perf = GuildOS.Perf
    local decodeStart = perf and perf:Start(true)
    local decoded = LibDeflate:DecodeForWoWAddonChannel(encoded)
    if perf then perf:Stop("guild sync decode", decodeStart, #encoded, true) end
    if not decoded then self:_CountPayload(sender, "dropped", "decode"); return end

    -- A packet that expands past the limit is not read: 255 bytes can inflate to many megabytes.
    local decompressStart = perf and perf:Start(true)
    local decompressed = LibDeflate:DecompressDeflate(decoded, self:_MaxInflate(channel))
    if perf then perf:Stop("guild sync decompress", decompressStart, #decoded, true) end
    if not decompressed then self:_CountPayload(sender, "dropped", "decompress"); return end

    -- Parse message type
    local msgType, data = decompressed:match("^(%w+):(.*)$")
    if not msgType then return end
    GuildOS.State.comm.recvKind = msgType   -- for /outlawos perf; SyncService narrows SV to its domain

    if msgType == CommSystem.MSG_TYPES.BROADCAST then
        self:HandleBroadcast(sender, data, channel)
    elseif msgType == CommSystem.MSG_TYPES.REQUEST then
        self:HandleRequest(sender, data)
    elseif msgType == CommSystem.MSG_TYPES.RESPONSE then
        self:HandleResponse(sender, data, channel)
    elseif msgType == CommSystem.MSG_TYPES.PING then
        self:HandlePing(sender)
    elseif msgType == CommSystem.MSG_TYPES.SYNC_NOW then
        self:HandleSyncNow(sender, channel)
    elseif msgType == "WL" then
        if GuildOS.Wishlist then
            GuildOS.Wishlist:HandleWishlistBroadcast(sender, data, channel)
        end
    elseif msgType == "LP" then
        -- Officer-set priorities, stored by everyone: only an officer's, over GUILD, replace them.
        -- The channel matters as much as the name: IsOfficerByName drops the realm, so a
        -- namesake on another realm could whisper as the officer (issue #78).
        if GuildOS.Wishlist and channel == "GUILD" and GuildOS:IsOfficerByName(sender) then
            GuildOS.Wishlist:HandleLootPriosBroadcast(sender, data)
        end
    elseif msgType == "ON" then
        -- Only an officer writes officer notes, and only an officer keeps them (issue #78).
        if GuildOS.OfficerNotes and GuildOS:IsOfficer() and channel == "GUILD" and GuildOS:IsOfficerByName(sender) then
            GuildOS.OfficerNotes:HandleIncoming(data)
        end
    elseif msgType == "RC" then
        if GuildOS.RecipeTracker then
            GuildOS.RecipeTracker:HandleIncoming(sender, data)
        end
    elseif msgType == "TR" then
        if GuildOS.TrialTracker and GuildOS:IsOfficer() and channel == "GUILD" and GuildOS:IsOfficerByName(sender) then
            -- 1.53.12: a batch this client already merged in the last ten minutes (an officer re-sending the same
            -- open trials) is not unpacked and merged again: unpacking one made about 35 KB of garbage.
            local seen, n = self._trSeen, self._trSeenN or 0
            if not seen or n >= 256 then seen, n = {}, 0; self._trSeen = seen end
            local now = GetTime()
            local sum = #data .. ":" .. LibDeflate:Adler32(data)   -- its length and checksum stand for it
            local at = seen[sum]
            if not at or now - at > 600 then
                if not at then n = n + 1 end
                seen[sum] = now
                self._trSeenN = n
                GuildOS.TrialTracker:HandleIncoming(data)
            end
        end
    elseif msgType == "RR" then
        -- Raider roster: everyone stores it (members view); HandleIncoming
        -- trusts it only when the sender is a verified officer, and only over GUILD (issue #81).
        if GuildOS.RaiderRoster and channel == "GUILD" then
            GuildOS.RaiderRoster:HandleIncoming(sender, data)
        end
    elseif msgType == CommSystem.MSG_TYPES.ALT_LINK then
        -- Officer-authored, everyone stores: members need altLinks to see
        -- alt/main grouping (True Roster, chat tags, inspector). Over GUILD only (issue #81).
        -- A plain copy has no times, so it counts as time 0: it can add a link we lack, but it
        -- cannot remove or replace one we have stamped. Newer officers also send ALT_LINK2.
        if channel == "GUILD" and GuildOS:IsOfficerByName(sender) then
            local ok, links = LibSerialize:Deserialize(data)
            if ok and type(links) == "table" then
                local stamps = {}
                for alt in pairs(links) do stamps[alt] = 0 end
                CommSystem.MergeAltSnapshot(links, stamps)
            end
        end
    elseif msgType == CommSystem.MSG_TYPES.ALT_LINK2 then
        -- Officer-authored snapshot with the time each link last changed. Merged per link, so a
        -- stale officer copy cannot undo a newer change (GuildOS:MergeAltLinks).
        if channel == "GUILD" and GuildOS:IsOfficerByName(sender) then
            local ok, snap = LibSerialize:Deserialize(data)
            if ok and type(snap) == "table" and type(snap.links) == "table" and type(snap.stamps) == "table" then
                CommSystem.MergeAltSnapshot(snap.links, snap.stamps)
            end
        end
    elseif msgType == CommSystem.MSG_TYPES.SELF_ALT then
        if GuildOS.AltAutoDetect then GuildOS.AltAutoDetect:HandleSelfClaim(sender, data) end
    elseif msgType == CommSystem.MSG_TYPES.LFG then
        if GuildOS.LFGBoard then GuildOS.LFGBoard:HandleEntry(sender, data, channel) end
    elseif msgType == CommSystem.MSG_TYPES.LFG_GROUP then
        if GuildOS.Groups then GuildOS.Groups:HandleGroup(sender, data, channel) end
    elseif msgType == CommSystem.MSG_TYPES.LFG_JOIN then
        if GuildOS.Groups then GuildOS.Groups:HandleJoin(sender, data, channel) end
    elseif msgType == CommSystem.MSG_TYPES.RAID_DATA then
        if GuildOS:IsOfficer() and channel == "GUILD" and GuildOS:IsOfficerByName(sender) and GuildOS.RaidTracker then
            GuildOS.RaidTracker:HandleIncoming(data)
        end
    elseif msgType == CommSystem.MSG_TYPES.RAID_DELETE then
        -- Only apply if the sender is a verified officer in the guild roster, over GUILD (issue #81)
        if channel == "GUILD" and GuildOS:IsOfficerByName(sender) and GuildOS.RaidTracker then
            GuildOS.RaidTracker:HandleDeleteIncoming(data)
        end
    elseif msgType == CommSystem.MSG_TYPES.NOTES_ALL then
        if GuildOS:IsOfficer() and channel == "GUILD" and GuildOS:IsOfficerByName(sender) and GuildOS.OfficerNotes then
            GuildOS.OfficerNotes:HandleAllIncoming(data)
        end
    elseif msgType == CommSystem.MSG_TYPES.SYNC_V2 then
        -- Versioned envelope (protocol v2): dedup/validation/dispatch is
        -- handled entirely by SyncService.
        if GuildOS.SyncService then
            GuildOS.SyncService:OnEnvelope(sender, data, channel)
        end
    elseif msgType == CommSystem.MSG_TYPES.WELCOME_INTENT then
        -- Another officer is also considering welcoming this member; record their intent. The
        -- welcome race is the officers', over GUILD: anybody else could win the tie-break with a
        -- low-sorting name, or suppress a welcome with a claim (issue #78).
        if GuildOS.Recruitment and data and data ~= "" and channel == "GUILD" and GuildOS:IsOfficerByName(sender) then
            GuildOS.Recruitment._welcomeIntents = GuildOS.Recruitment._welcomeIntents or {}
            GuildOS.Recruitment._welcomeIntents[data] = GuildOS.Recruitment._welcomeIntents[data] or {}
            GuildOS.Recruitment._welcomeIntents[data][sender] = true
        end
    elseif msgType == CommSystem.MSG_TYPES.WELCOME_CLAIM then
        -- Another officer already sent the welcome — suppress ours. Every client gets this, and
        -- only an officer's Recruitment:Initialize creates the table (issue #77).
        if GuildOS.Recruitment and data and data ~= "" and channel == "GUILD" and GuildOS:IsOfficerByName(sender) then
            GuildOS.Recruitment._welcomedRecently = GuildOS.Recruitment._welcomedRecently or {}
            GuildOS.Recruitment._welcomedRecently[data] = true
            GuildOS.Recruitment._welcomedRecently[data .. "_sent"] = true
            GuildOS.Recruitment:OnWelcomeClaim(data, sender)
        end
    elseif msgType == CommSystem.MSG_TYPES.RECRUIT_INFO then
        -- Direct officer broadcast OR a member relay. Trust is bound to the
        -- envelope (sender + channel) in Recruitment:ApplyIncoming: it must
        -- arrive over GUILD, name a current officer as author, and be sent by a
        -- current guildmate. Passing channel is what kills the whisper-injection.
        local ok, info = LibSerialize:Deserialize(data)
        if ok and GuildOS.Recruitment then
            GuildOS.Recruitment:ApplyIncoming(info, sender, channel)
        end
    elseif msgType == CommSystem.MSG_TYPES.RECRUIT_STATS then
        -- Self-reported engagement stats. Identity is the envelope sender and it
        -- must arrive over GUILD; HandleStats keys the entry by that sender and
        -- clamps every number, so a member can only file under their own name and
        -- a hostile packet cannot break the officer UI.
        if GuildOS.RecruitEngagement then
            GuildOS.RecruitEngagement:HandleStats(sender, data, channel)
        end
    elseif msgType == CommSystem.MSG_TYPES.JOIN_RELAY then
        if GuildOS.JoinRelay then GuildOS.JoinRelay:HandleRelay(sender, data, channel) end
    elseif msgType == CommSystem.MSG_TYPES.JOIN_ACK then
        if GuildOS.JoinRelay then GuildOS.JoinRelay:HandleAck(sender, data, channel) end
    elseif msgType == CommSystem.MSG_TYPES.INVITE_CLAIM then
        -- An invite a guildmate made, told by their own client. Identity is the envelope sender and it must
        -- arrive over GUILD; only officers' clients keep it, to credit the join in the log.
        if GuildOS.RosterLog and GuildOS.RosterLog.HandleInviteClaim then
            GuildOS.RosterLog:HandleInviteClaim(sender, data, channel)
        end
    elseif msgType == CommSystem.MSG_TYPES.MAP_POS then
        -- Live guild-map position. Identity is the envelope sender and it must
        -- arrive over GUILD; HandlePosition keys the entry by that sender and
        -- clamps every number, so a peer can only ever place its OWN pin and a
        -- hostile packet cannot break the map UI. channel is threaded exactly
        -- like RECRUIT_STATS so the GUILD-only rule can be enforced.
        if GuildOS.GuildMap then
            GuildOS.GuildMap:HandlePosition(sender, data, channel)
        end
    end
end

----------------------------------------------------------------------
-- Broadcast own data
----------------------------------------------------------------------
-- force=true bypasses the throttle (used for corrective re-broadcasts once a
-- cold-cache snapshot finally resolves, which would otherwise be swallowed by
-- the 5s window right after the startup broadcast).
-- periodic=true (the ten-minute ticker): nothing is sent if the data is the same as the last send and that was
-- under BODY_REPEAT seconds ago. Everyone else already holds it, and each copy costs every guildmate a decode and
-- merge. An answer to a request (periodic nil) always sends, since the asker may have nothing of ours.
CommSystem.BODY_REPEAT = 1800
function CommSystem:BroadcastMyData(force, periodic)
    if not IsInGuild() then return end

    -- Throttle
    local now = GetTime()
    if not force and now - self.lastBroadcast < self.THROTTLE_INTERVAL then return end
    self.lastBroadcast = now

    -- Collect fresh data
    if GuildOS.DataCollector then
        GuildOS.DataCollector:CollectMyData()
    end
    if GuildOS.AttunementTracker then
        GuildOS.AttunementTracker:ScanAttunements()
    end

    local data = GuildOS.DataCollector:GetBroadcastData()
    if periodic then
        local stamp = data.lastUpdate
        data.lastUpdate = nil
        local body = LibSerialize:Serialize(data)
        data.lastUpdate = stamp
        if body == self.lastBody and self.lastBodyAt and now - self.lastBodyAt < self.BODY_REPEAT then
            GuildOS.Perf:Count("guild sync BC skipped, unchanged")
            return
        end
        self.lastBody = body
    end
    self.lastBodyAt = now
    local serialized = LibSerialize:Serialize(data)

    self:SendMessage(self.MSG_TYPES.BROADCAST, serialized)
end

----------------------------------------------------------------------
-- Handle incoming broadcast
----------------------------------------------------------------------
function CommSystem:HandleBroadcast(sender, data, channel)
    local ok, playerData = LibSerialize:Deserialize(data)
    if not ok or type(playerData) ~= "table" then self:_CountPayload(sender, "dropped", "decode"); return end

    -- Only a guildmate's data is taken. A GUILD message can come from nobody else; a whisper (the answer to a
    -- request) can come from anyone, so its sender has to be on the roster.
    if type(sender) ~= "string" or sender == "" then self:_CountPayload(sender, "dropped", "rejected"); return end
    if channel ~= "GUILD" and not GuildOS:IsGuildmate(GuildOS:KeyOfRosterName(sender)) then
        self:_CountPayload(sender, "dropped", "rejected")
        return
    end
    if type(playerData.realm) ~= "string" then playerData.realm = nil end

    -- Build player key: the payload's realm, else the client's, as in 0.53.0. Only a client with no
    -- realm at all takes the sender's own suffix, so it agrees with a roster that suffixes names (issue #8).
    -- On WoW: Forever GetPlayerKey takes this client's realm whatever is passed (issue #95).
    local realm = playerData.realm
    if (not realm or realm == "") and not GuildOS:GetClientRealm() then realm = sender:match("^[^-]+%-(.+)$") end
    -- The name is the sender's: a broadcast is always its own author's data, and on WoW: Forever
    -- 0.56.0 sends only the first name while the sender carries the surname (issue #26).
    local name = sender:match("^([^-]+)") or playerData.name
    playerData.name = name
    local key = GuildOS:GetPlayerKey(name, realm)

    -- Store the data, and count what became of it (issue #312).
    local stored, why = GuildOS.DataCollector:StoreReceivedData(key, playerData)
    self:_CountPayload(sender, stored and "stored" or "dropped", why)
    -- A guildmate's own version, over GUILD only: a whisper can come from anyone (#377).
    if channel == "GUILD" then self:HandleVersionCheck(sender, playerData.addonVersion) end
end

----------------------------------------------------------------------
-- Request data from all online guildies
----------------------------------------------------------------------
-- `now` (a /outlawos sync) asks to be answered within NOW_GAP rather than ANSWER_GAP.
function CommSystem:RequestAllData(now)
    if not IsInGuild() then return end
    self:SendMessage(self.MSG_TYPES.REQUEST, now and "NOW" or "ALL")
end

----------------------------------------------------------------------
-- Handle data request
----------------------------------------------------------------------
-- How often this client answers (issue #324). Every client answered every request and every officer
-- re-sent its ~36 backfills each time, with three requests a login and one a client every ten minutes,
-- all decoded by the whole guild, and an officer of a 700-member guild reported high CPU. A request inside
-- the window gets one answer at its end, so nothing asked goes unanswered. A /outlawos sync (NOW) waits
-- NOW_GAP at most, so its report still counts who answered. A client before #324 sends ALL for
-- everything, and answers NOW as it answers ALL.
CommSystem.ANSWER_GAP = 120
CommSystem.NOW_GAP = 15
CommSystem.TRIAL_FULL_GAP = 1800   -- seconds before the same officer's request brings every trial again

local function answer(self)
    local st = GuildOS.State.comm
    st.answeredAt, st.answerDue = GetTime(), nil
    GuildOS.Perf:Count("guild sync request answered")
    local officerAsked, trialFull = st.officerAsked, st.trialFull
    st.officerAsked, st.trialFull = nil, nil
    self:_Answer(officerAsked, trialFull)
end

function CommSystem:HandleRequest(_sender, data)
    local st = GuildOS.State.comm
    -- Trials and raid attendance are kept by officers only, so they go out only when an officer asked.
    -- Every member's login used to bring both from every officer, and the whole guild unpacked them
    -- only to drop them: the largest share of OutlawOS's garbage.
    local now = GetTime()
    if _sender and GuildOS:IsOfficerByName(_sender) then
        st.officerAsked = true
        -- A full trial re-send goes out only for an officer not served in the last TRIAL_FULL_GAP;
        -- an officer already served gets just the trials that changed since this client last sent them.
        local served = st.trialServed
        if not served then served = {}; st.trialServed = served end
        local at = served[_sender]
        if not at or now - at >= self.TRIAL_FULL_GAP then
            served[_sender] = now
            st.trialFull = true
        end
    end
    GuildOS.Perf:Count("guild sync request")
    local gap = data == "NOW" and self.NOW_GAP or self.ANSWER_GAP
    if not st.answeredAt or now - st.answeredAt >= gap then return answer(self) end
    GuildOS.Perf:Count("guild sync request held")
    local at = st.answeredAt + gap
    if st.answerDue and st.answerDue <= at then return end   -- an answer comes by then already
    st.answerDue = at
    GuildOS.Compat.After(at - now, function()
        if st.answerDue == at then answer(self) end   -- else answered meanwhile, or brought forward
    end)
end

function CommSystem:_Answer(officerAsked, trialFull)
    -- Respond with a broadcast to the GUILD channel instead of a direct
    -- WHISPER to the sender.  Using WHISPER caused "No player named X"
    -- spam whenever the requester logged off between their REQUEST and our
    -- staggered response — ChatThrottleLib would keep sending each queued
    -- chunk even after the player went offline.  Broadcasting to GUILD is
    -- safe and already happens every 5 minutes anyway.
    C_Timer.After(math.random() * 3, function()  -- Stagger responses
        self:BroadcastMyData()

        -- Everyone also re-sends its own My Toon record, so a member who logged in after it was saved gets it.
        if GuildOS.MySpecs then GuildOS:SafeCall(GuildOS.MySpecs.PublishOwn) end

        -- Officers hand each other the leave reports they hold, so one who was offline still gets them.
        if GuildOS:IsOfficer() and GuildOS.Leave and GuildOS.Leave.Relay then
            C_Timer.After(4 + math.random() * 4, function() pcall(GuildOS.Leave.Relay) end)
        end

        -- OutlawOS: the leaders' shared records and the check-in lists (UI/EKO.lua).
        if GuildOS.EKO and GuildOS.EKO.AnswerRequest then GuildOS:SafeCall(GuildOS.EKO.AnswerRequest, GuildOS.EKO) end

        -- Officers also send the alt/main link table. This REQUEST handler
        -- is what a member's automatic login-time pull (and the periodic
        -- re-REQUEST ticker) lands on, so this is what lets a member who
        -- logs in later actually converge on altLinks without an officer
        -- having to run a manual /outlawos sync.
        if GuildOS:IsOfficer() then
            C_Timer.After(0.5, function()
                self:BroadcastAltLinks()
            end)
        end

        -- Officers also send trial data
        if officerAsked and GuildOS:IsOfficer() and GuildOS.TrialTracker then
            if not trialFull then GuildOS.Perf:Count("trial sync full skipped") end
            C_Timer.After(1, function()
                GuildOS.TrialTracker:BroadcastTrials(nil, trialFull and true or nil)
            end)
        end

        -- Officers also send raid attendance data
        if officerAsked and GuildOS:IsOfficer() and GuildOS.RaidTracker then
            C_Timer.After(2, function()
                GuildOS.RaidTracker:BroadcastRaidData()
            end)
        end

        -- And the guild's officer threshold (issue #81), and on retail its loot system (issue #185)
        if GuildOS:IsOfficer() then
            C_Timer.After(3, function()
                GuildOS:PublishOfficerMaxRank()
                GuildOS:PublishEventMaxRank()   -- who creates events (issue #283)
                if GuildOS.Calendar then GuildOS.Calendar:PublishMemberKinds() end   -- and which kinds (issue #308)
                GuildOS:PublishLootSystem()
                if GuildOS.CoreManager then GuildOS.CoreManager:PublishAllLoot() end   -- each core's own (issue #338)
                if GuildOS.Readiness then GuildOS.Readiness:PublishMinIlvl() end  -- Forever (issue #206)
                if GuildOS.Founding and GuildOS:IsFeatureEnabled("founding") then GuildOS.Founding:Publish() end  -- Forever (issue #208)
                if GuildOS.TrialTracker then GuildOS.TrialTracker:PublishConfig() end  -- the trials' length and switch (#249)
            end)
        end

        -- Share the guild recruitment config so alts/late-loggers reliably get
        -- it: officers push their own, members relay the cached copy.
        if GuildOS.Recruitment then
            C_Timer.After(2.5, function()
                GuildOS.Recruitment:RespondToSync()
            end)
        end

        -- Officers answer with the curated raider roster (login backfill).
        if GuildOS:IsOfficer() and GuildOS.RaiderRoster then
            C_Timer.After(3, function()
                GuildOS.RaiderRoster:RespondToSync()
            end)
        end

        -- Every member answers with their own live LFG listing. Availability
        -- is otherwise only ever sent once, so a guildmate who logged in after
        -- the post would see an empty board until it was posted again.
        -- Rebroadcast carries the age of the entry, not a fresh timestamp, so
        -- answering requests can never extend a listing.
        if GuildOS.LFGBoard and GuildOS.LFGBoard:AmAvailable() then
            C_Timer.After(3.5, function()
                GuildOS.LFGBoard:Rebroadcast()
            end)
        end
        -- And a leader with the group they are forming (issue #341), for the same reason.
        if GuildOS.Groups and GuildOS.Groups:Mine() then
            C_Timer.After(4, function()
                GuildOS.Groups:Rebroadcast()
            end)
        end

        -- Every member answers with its own recruitment engagement self-report,
        -- so an officer logging in converges on a fresh picture of who is active.
        if GuildOS.RecruitEngagement then
            C_Timer.After(4, function()
                GuildOS.RecruitEngagement:BroadcastStats()
            end)
        end

        -- Every member answers with its own current map position (forced past
        -- the throttle), so a guildmate logging in converges on where everyone
        -- is instead of waiting for each peer's next zone change.
        if GuildOS.GuildMap then
            C_Timer.After(4.5, function()
                GuildOS.GuildMap:Broadcast(true)
            end)
        end

        -- Officers re-broadcast their authoritative shared state (blacklist,
        -- audit trail, bulletin board) so a peer who was offline when it last
        -- changed converges on login instead of waiting for the next mutation.
        -- Each backfill preserves its stored revision and never bumps it, so
        -- the SyncService revision check (or audit id-dedup) drops it for a
        -- peer already current and applies it only for one that missed the
        -- change. Members must never re-broadcast these, hence the gate.
        if GuildOS:IsOfficer() and GuildOS.BanList then
            C_Timer.After(5, function()
                GuildOS.BanList:Backfill()
            end)
        end

        if GuildOS:IsOfficer() and GuildOS.RosterLog then
            C_Timer.After(5.5, function()
                GuildOS.RosterLog:Backfill()
            end)
        end

        if GuildOS:IsOfficer() and GuildOS.Bulletin then
            C_Timer.After(6, function()
                GuildOS.Bulletin:Backfill()
            end)
        end

        -- And the upcoming calendar events, for a member who was offline when they were made.
        if GuildOS:IsOfficer() and GuildOS.Calendar then
            C_Timer.After(6.5, function()
                GuildOS.Calendar:Backfill()
            end)
        end
        -- 1.51.53: and a member who makes events (not an officer) sends their own, which no officer may hold.
        -- At most every 5 minutes, however many log in.
        local cal = GuildOS.Calendar
        local tNow = GetTime and GetTime() or 0
        if not GuildOS:IsOfficer() and cal and cal.ResendOwn and GuildOS:MayCreateEvents()
            and tNow - (cal._ownAt or -1e9) >= 300 then
            cal._ownAt = tNow
            C_Timer.After(7 + math.random() * 3, function()
                GuildOS:SafeCall(GuildOS.Calendar.ResendOwn, GuildOS.Calendar)
            end)
        end
    end)
end

----------------------------------------------------------------------
-- Handle data response
----------------------------------------------------------------------
function CommSystem:HandleResponse(sender, data, channel)
    -- Same as broadcast handling
    self:HandleBroadcast(sender, data, channel)
end

----------------------------------------------------------------------
-- Handle ping (presence check)
----------------------------------------------------------------------
function CommSystem:HandlePing(sender)
    self:SendMessage(self.MSG_TYPES.PONG, GuildOS.VERSION, sender)
end

----------------------------------------------------------------------
-- Sync everyone now (the owner's button)
----------------------------------------------------------------------
-- A button only the owner's character sees: every Guild OS client refreshes its who's-online ping and
-- sends its member data, as a /outlawos sync asks. Only a GUILD message from her character does this, and
-- only once a minute, so a double press costs nothing. Each client waits a random moment within
-- SYNC_SPREAD, so a big guild does not send all at once.
CommSystem.SYNC_OWNER    = "Vyctoria Windwhisper"
CommSystem.SYNC_SPREAD   = 45   -- seconds: each client answers somewhere in this window
CommSystem.SYNC_COOLDOWN = 60   -- seconds: a press this soon after the last one is ignored

-- Is this name her character? A realm suffix is ignored, as the other owner checks ignore it.
function CommSystem:IsSyncOwner(name)
    name = name or (GuildOS.Compat.PlayerName() or "")
    return (name:match("^(.-)%-") or name) == self.SYNC_OWNER
end

-- This client's part: its ping (only a guild master, recruiter or officer pings) and its member data.
-- Returns false inside the cooldown.
function CommSystem:RunSyncNow()
    local st = GuildOS.State.comm
    local now = GetTime()
    if st.syncAt and now - st.syncAt < self.SYNC_COOLDOWN then return false end
    st.syncAt = now
    C_Timer.After(math.random() * self.SYNC_SPREAD, function()
        if GuildOS.OnlineLeaders then GuildOS:SafeCall(GuildOS.OnlineLeaders.Ping, GuildOS.OnlineLeaders) end
        self:BroadcastMyData(true)
    end)
    return true
end

-- The owner's button. Her own client runs its part directly, since it never hears its own message.
function CommSystem:SyncEveryone()
    if not self:IsSyncOwner() or not IsInGuild() then return false end
    if not self:RunSyncNow() then
        GuildOS:Print(L["A sync was sent a moment ago. Wait a minute before another."])
        return false
    end
    self:SendMessage(self.MSG_TYPES.SYNC_NOW, "", nil, "NORMAL")
    GuildOS:Print(L["Sync sent. Every client answers within about a minute."])
    return true
end

-- A sync from the owner: over GUILD only, and from her character. The channel and the name both count.
function CommSystem:HandleSyncNow(sender, channel)
    if channel ~= "GUILD" or not self:IsSyncOwner(sender) then return end
    self:RunSyncNow()
end

----------------------------------------------------------------------
-- A newer Guild OS in the guild (#377)
----------------------------------------------------------------------
-- Every member's broadcast carries its addon version, and the newest one above this client's is said in
-- chat: NOTICE_WAIT seconds after the first, so a login's wave of broadcasts says only its newest, and
-- again only if a newer one still comes. The addon cannot see CurseForge: the newest is the newest some
-- guildmate runs. Only a plain x.y.z on both sides counts, so a beta, a dev build or junk off the network
-- warns nobody.
-- At most NOTICE_MAX lines a session, and each part at most three digits: a guildmate stepping
-- 1.29.1, 1.29.2... earns a few lines, not one every 10s.
-- ponytail: one guildmate can still claim a version; ask for two senders if that is ever abused.
CommSystem.NOTICE_WAIT, CommSystem.NOTICE_MAX = 10, 3
local PLAIN = "^%d%d?%d?%.%d%d?%d?%.%d%d?%d?$"
function CommSystem:HandleVersionCheck(_sender, ver)
    -- EKO patch: no chat notice for newer versions. Updates come from Victoria.
    if true then return end
    local cur, M = GuildOS.VERSION, GuildOS.Mesh
    if not (M and M.CompareVersions) then return end
    if type(ver) ~= "string" or not ver:match(PLAIN) or type(cur) ~= "string" or not cur:match(PLAIN) then return end
    if M.CompareVersions(ver, self.newestSeen or cur) <= 0 then return end
    self.newestSeen = ver
    if self.noticeDue or (self.noticesSaid or 0) >= self.NOTICE_MAX then return end
    self.noticeDue = true
    C_Timer.After(self.NOTICE_WAIT, function()
        self.noticeDue = nil
        self.noticesSaid = (self.noticesSaid or 0) + 1
        GuildOS:Print(string.format(L["OutlawOS %s is out, you have %s. Update it on CurseForge."], self.newestSeen, cur))
    end)
end

----------------------------------------------------------------------
-- Broadcast alt link table to all officers in guild
----------------------------------------------------------------------
function CommSystem:BroadcastAltLinks()
    if not GuildOS:IsOfficer() then return end
    if not IsInGuild() then return end
    local links = GuildOS.db.altLinks or {}
    -- Older clients read the plain table; newer clients read the stamped one below.
    self:SendMessage(self.MSG_TYPES.ALT_LINK, LibSerialize:Serialize(links))
    local stamps = {}
    for k, t in pairs(GuildOS.db.altStamps or {}) do stamps[k] = t end
    for k in pairs(links) do stamps[k] = stamps[k] or 0 end   -- a link from before stamps: time 0
    self:SendMessage(self.MSG_TYPES.ALT_LINK2, LibSerialize:Serialize({ links = links, stamps = stamps }))
end

-- Merge a snapshot from an officer into our link table, keyed our way (#97). A link whose two
-- ends are one person is not kept (one split person is not their own alt); its time still is.
-- Then a member's own claim the list lacks goes back on top of it (#353).
function CommSystem.MergeAltSnapshot(links, stamps)
    local inL, inS = {}, {}
    for alt, main in pairs(links) do
        local la, lm = GuildOS:LocalMemberKey(alt), GuildOS:LocalMemberKey(main)
        if la ~= lm then inL[la] = lm end
    end
    for k, t in pairs(stamps) do inS[GuildOS:LocalMemberKey(k)] = t end
    GuildOS.db.altLinks, GuildOS.db.altStamps =
        GuildOS:MergeAltLinks(GuildOS.db.altLinks or {}, GuildOS.db.altStamps or {}, inL, inS)
    if GuildOS.AltAutoDetect then GuildOS.AltAutoDetect:OnOfficerLinks() end
end

----------------------------------------------------------------------
-- Full sync: broadcast all data types in one staggered sequence
-- Everyone: own data + request from peers
-- Officers: alt links, trials, raid data, officer notes
----------------------------------------------------------------------
function CommSystem:FullSync()
    if not IsInGuild() then
        GuildOS:Print(L["Not in a guild."])
        return
    end

    -- Broadcast own member data (gear, professions, attunements, recipes)
    self:BroadcastMyData()

    -- Request fresh data from all online guild members, answered within NOW_GAP (issue #324)
    self:RequestAllData(true)

    if not GuildOS:IsOfficer() then
        GuildOS:Print(L["Syncing data with guild..."])
        self:_ReportSyncLater()
        return
    end

    -- Officer-only staggered broadcasts
    GuildOS:Print(L["Syncing all guild data (officer mode)..."])
    self:_ReportSyncLater()

    C_Timer.After(1, function()
        self:BroadcastAltLinks()
    end)

    C_Timer.After(2, function()
        if GuildOS.TrialTracker then
            GuildOS.TrialTracker:BroadcastTrials(nil, "now")   -- the Sync button: always the whole list
        end
    end)

    C_Timer.After(3, function()
        if GuildOS.RaidTracker then
            GuildOS.RaidTracker:BroadcastRaidData()
        end
    end)

    C_Timer.After(4, function()
        if GuildOS.OfficerNotes then
            GuildOS.OfficerNotes:BroadcastAllNotes()
        end
    end)
end

-- A sync that only ever said "Syncing..." left the player guessing (issue #312): once the guild
-- has had time to answer, say how many members' data came in and how many have the addon. 20 s:
-- peers wait up to 3 s to answer and a big guild's chunked replies are throttled after that.
CommSystem.SYNC_REPORT_DELAY = 20

function CommSystem:_ReportSyncLater()
    self._syncWindow = {}
    local window = self._syncWindow
    GuildOS.Compat.After(self.SYNC_REPORT_DELAY, function()
        -- A later sync started meanwhile has its own window and reports instead.
        if self._syncWindow ~= window then return end
        self._syncWindow = nil
        self:ReportSync(window)
    end)
end

function CommSystem:ReportSync(window)
    local arrived = 0
    for _ in pairs(window or {}) do arrived = arrived + 1 end
    local _, withAddon = self:GetSyncHealth()
    GuildOS:Print(string.format(L["Sync: data from %d member(s) arrived; %d member(s) have OutlawOS."],
        arrived, withAddon or 0))
    if arrived == 0 then
        GuildOS:Print(L["No member data arrived. Check that guildmates with OutlawOS are online, then type /outlawos errors to see what failed."])
    end
    return arrived, withAddon
end

----------------------------------------------------------------------
-- Sync health: who is running Guild OS, who is on an outdated version,
-- and when each member last synced data. Drives the Audit > Sync view.
-- Returns (rows, withAddonCount, outdatedCount). Each row:
-- { name, key, class, online, hasAddon, version, outdated, lastUpdate }
----------------------------------------------------------------------
function CommSystem:GetSyncHealth()
    local rows, withAddon, outdated = {}, 0, 0
    local cur = GuildOS.VERSION
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local name, _, _, _, _, _, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
        if name then
            local short = name:match("^([^-]+)") or name
            local realm = name:match("-(.+)$") or GetRealmName()
            local key = GuildOS:GetPlayerKey(short, realm)
            local d = GuildOS.db.members[key]
            local has = (d and d.lastUpdate and d.lastUpdate > 0) and true or false
            local ver = d and d.addonVersion or nil
            local isOld = (has and ver and GuildOS.Mesh.CompareVersions(ver, cur) < 0) and true or false
            if has then withAddon = withAddon + 1 end
            if isOld then outdated = outdated + 1 end
            rows[#rows + 1] = {
                name = short, key = key, class = classFile or "", online = isOnline,
                hasAddon = has, version = ver, outdated = isOld,
                lastUpdate = (d and d.lastUpdate) or 0,
            }
        end
    end
    table.sort(rows, function(a, b)
        -- Members WITHOUT the addon first (those are the actionable ones).
        if a.hasAddon ~= b.hasAddon then return not a.hasAddon end
        return a.name:lower() < b.name:lower()
    end)
    return rows, withAddon, outdated
end
