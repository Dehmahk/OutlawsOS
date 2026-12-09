----------------------------------------------------------------------
-- Guild OS - Alliance chat channel
--
-- The social half of the alliance: every member auto-joins one custom game
-- channel derived from the pact tag ("GOSBRCORE"), and Guild OS prefixes each
-- line with the speaker's guild so a 7-guild channel stays readable.
--
-- WHY A REAL GAME CHANNEL: it is cross-guild, cross-zone and cross-layer, it
-- costs the addon nothing, and it works for people who do not run Guild OS at
-- all. Automated posting is NOT possible (SendChatMessage to a channel needs a
-- hardware event), but a human pressing Enter IS one, which is all this needs.
--
-- SCOPE DECISION: the channel carries human chat only. It is deliberately NOT
-- used as a presence source: GetChannelRosterInfo only populates when the UI
-- lists the channel, and Alliance:PeerTarget already answers "who of guild X is
-- online" from the presence mesh. Using it would add a flaky dependency for
-- nothing.
--
-- HONEST LIMIT, surfaced in the UI: a custom channel is public. Anyone who
-- guesses the name can join. Nothing sensitive belongs here.
----------------------------------------------------------------------
local AllianceChat = {}
GuildOS.AllianceChat = AllianceChat
local L = GuildOS.L

AllianceChat.DEFAULTS = {
    chat        = true,   -- auto-join the channel
    tags        = true,   -- guild tag prefix on each line
    history     = true,   -- keep a rolling log in SavedVariables
    hideDefault = false,  -- suppress the channel from the default chat frame
    system      = true,   -- alliance events in the feed, not just conversation
    guildBridge = true,   -- show the allied guilds' /g in our guild chat (issue #344)
    -- The colour of an alliance line in the chat window. Red, so it reads apart from Guild's green.
    lineColor   = { r = 1, g = 0.2, b = 0.2 },
}

-- Capped on purpose: this is plain text on the player's disk, and an
-- unbounded log would grow the SavedVariables file forever.
AllianceChat.MAX_LOG = 200

local function accentHex()
    local c = GuildOS.Colors and GuildOS.Colors.accent
    if not c or not c.r then
        return "ffd700"
    end
    return string.format("%02x%02x%02x",
        math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255))
end

----------------------------------------------------------------------
-- Pure: the guild tag prefix. Kept separate from the filter so it is testable
-- without a live chat frame.
----------------------------------------------------------------------
local SKIP_WORDS = { ["of"] = true, ["the"] = true, ["and"] = true, ["for"] = true }

-- "Eastern Kingdoms Outlaws" -> "EKO". One word keeps its first four letters; capped at five.
function AllianceChat.ShortTag(guild)
    guild = tostring(guild or "")
    local out, all = "", ""
    for word in guild:gmatch("[%w]+") do
        all = all .. word:sub(1, 1):upper()
        if not SKIP_WORDS[word:lower()] then
            out = out .. word:sub(1, 1):upper()
        end
    end
    -- "And The Boys" would be left with one letter once the small words are skipped: all its words count then
    -- (ATB).
    if #out <= 1 and #all >= 2 then out = all end
    if #out <= 1 then
        out = guild:gsub("[^%w]", ""):sub(1, 4):upper()
    end
    return out:sub(1, 5)
end

AllianceChat.GM_ICON = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:14:14|t"

-- Our own guild's ranks, by short name, from the game roster. Rebuilt at most every 30 seconds: the chat
-- filter asks on every line.
local ownRanks, ownRankNames, ownRanksAt = {}, {}, 0
local function ownRankOf(short)
    local now = (GetTime and GetTime()) or 0
    if now - ownRanksAt > 30 then
        ownRanksAt = now
        ownRanks, ownRankNames = {}, {}
        if IsInGuild and IsInGuild() and GetNumGuildMembers then
            for i = 1, (GetNumGuildMembers() or 0) do
                local name, rankName, rankIndex = GetGuildRosterInfo(i)
                if name then
                    local sk = (name:match("^([^-]+)") or name):lower()
                    ownRanks[sk] = rankIndex or 99
                    ownRankNames[sk] = rankName
                end
            end
        end
    end
    return ownRanks[short]
end

-- A speaker's guild rank, by name: our own guild's from the game roster, an ally's from the pact's synced
-- roster. nil when it isn't known.
function AllianceChat.RankName(author)
    if not author then return nil end
    local short = (((Ambiguate and Ambiguate(author, "short")) or author):match("^[^-]+") or author):lower()
    ownRankOf(short)
    local r = ownRankNames[short]
    if type(r) == "string" and r ~= "" then return r end
    local sync = GuildOS.AllianceSync
    local hit = sync and sync.MemberIndex and sync:MemberIndex()[short]
    local rk = hit and hit.row and hit.row.rk
    if type(rk) == "string" and rk ~= "" then return rk end
    return nil
end

-- Who a speaker is: their guild (ours included) and whether they lead it. nil guild means a stranger.
function AllianceChat.Who(author)
    local ally = GuildOS.Alliance
    if not ally or not author then return nil, false end
    local short = ((Ambiguate and Ambiguate(author, "short")) or author):match("^[^-]+") or author
    local mine = ally:MyGuildName()
    local rank = ownRankOf(short:lower())
    if rank ~= nil and mine then
        return mine, rank == 0
    end
    local guild = ally:GuildOfMember(author)
    if not guild then
        -- No roster snapshot of their guild yet (it has just joined, or has not synced): an ambassador is still
        -- placed by the pact's own list, which names who speaks for each guild.
        local listed = ally.GuildOfSender and ally:GuildOfSender(short)
        if not listed and ally.GuildOfSender then
            -- A guild on the alliance code keeps the ambassadors of the invite-built pact it came from.
            local old = GuildOS.db and GuildOS.db.alliance
            if type(old) == "table" then listed = ally:GuildOfSender(short, old) end
            if listed == mine then listed = nil end
        end
        if listed then return listed, false end
        return nil, false
    end
    local sync = GuildOS.AllianceSync
    local hit = sync and sync.MemberIndex and sync:MemberIndex()[short:lower()]
    local rk = hit and hit.row and hit.row.rk
    return guild, (type(rk) == "string" and rk:lower() == "guild master") or false
end

function AllianceChat.Decorate(text, _sender, guild, isGM)
    local msg = tostring(text or "")
    local tag = (guild and guild ~= "" and AllianceChat.ShortTag(guild)) or "?"
    local out = "|cff" .. accentHex() .. "[" .. tag .. "]|r "
    if isGM then
        -- The Guild Master medallion Guild Chat uses (ChatTweaks.RANK_ICON), at the player's icon size.
        local ct = GuildOS.ChatTweaks
        local icon
        if ct and ct._RankIcon then
            icon = ct:_RankIcon("Guild Master", ct:_IconSize(GuildOS.db and GuildOS.db.chatTweaks))
        end
        if not icon or icon == "" then
            icon = "|TInterface\\AddOns\\OutlawOS\\Media\\rank_gm.tga:12:12:0:0|t"
        end
        out = out .. icon .. " "
    end
    return out .. msg
end

----------------------------------------------------------------------
-- Channel membership
----------------------------------------------------------------------
function AllianceChat:ChannelName()
    -- An alliance set in the guild info (issue #348) has its own, hidden,
    -- passworded channel.
    local link = GuildOS.AllianceLink
    if link and link:Active() then
        return link:ChannelName()
    end
    local ally = GuildOS.Alliance
    local pact = ally and ally:Get()
    if not pact then
        return nil
    end
    return GuildOS.Alliance.ChannelName(pact.tag)
end

function AllianceChat:IsConnected()
    local name = self:ChannelName()
    if not name or not GetChannelName then
        return false
    end
    return (GetChannelName(name) or 0) > 0
end

function AllianceChat:Prefs()
    GuildOS.db.alliancePrefs = GuildOS.db.alliancePrefs or {}
    for k, v in pairs(self.DEFAULTS) do
        if GuildOS.db.alliancePrefs[k] == nil then
            GuildOS.db.alliancePrefs[k] = v
        end
    end
    return GuildOS.db.alliancePrefs
end

-- Seconds between watchdog checks. GetChannelName is a trivial call, so this
-- is cheap enough to run forever.
AllianceChat.JOIN_RETRY = 20

-- Idempotent, and the ONLY thing that joins. Being out of the alliance channel
-- is never an acceptable resting state: the chat system is not ready for a
-- while after a reload, and a fixed pair of attempts could land entirely
-- inside that window and leave the player silently outside until next login.
-- So this keeps running instead of giving up.
--
-- It stops for exactly one reason: the player turned the channel off. A kick
-- WILL be undone by this, deliberately, since a kick is a warning and a ban is
-- what actually removes somebody (the server refuses the rejoin).
function AllianceChat:EnsureJoined()
    if not GuildOS.db or not GuildOS.db.alliancePrefs then
        return false
    end
    if not self:Prefs().chat then
        return false
    end
    local link = GuildOS.AllianceLink
    if link and link:Active() then
        return link:EnsureJoined()
    end
    local name = self:ChannelName()
    if not name then
        return false   -- no pact, nothing to join
    end
    -- Under its old name the pact's channel was "GOS<TAG>": leave that once the new one holds.
    local function leaveOld()
        local pact = GuildOS.Alliance:Get()
        local old = pact and GuildOS.Alliance.LegacyChannelName(pact.tag)
        if old and old:lower() ~= name:lower() and GetChannelName and (GetChannelName(old) or 0) > 0
            and LeaveChannelByName then
            LeaveChannelByName(old)
        end
    end
    if self:IsConnected() then
        leaveOld()
        return true
    end
    -- 1.51.43: a channel the alliance line keeps (with its key) is never joined without the key: the game would
    -- only ask the player for a password. Wait for the line to come up instead.
    local linked = link and link.CHANNEL_NAMES
    if linked then
        for _, nm in pairs(linked) do
            if nm:lower() == name:lower() then return false end
        end
    end
    if JoinChannelByName and GuildOS.Compat.MayJoin(name, nil) then
        pcall(JoinChannelByName, name)
    end
    local ok = self:IsConnected()
    if ok then leaveOld() end
    return ok
end

function AllianceChat:Join()
    return self:EnsureJoined()
end

function AllianceChat:Leave()
    local name = self:ChannelName()
    if name and LeaveChannelByName then
        LeaveChannelByName(name)
    end
end

function AllianceChat:SetEnabled(on)
    self:Prefs().chat = on and true or false
    if on then
        self:Join()
    else
        self:Leave()
    end
end

----------------------------------------------------------------------
-- Channel moderation.
--
-- This is the ONLY real moderation available. A custom channel message is
-- delivered by the server to everyone in the channel and cannot be retracted:
-- once it is printed it is printed, in the default chat frame and in our feed.
-- What CAN be done is stop the person continuing, which is kick and ban.
--
-- Ownership is the catch. WoW hands a custom channel to whoever joined it
-- first, which for an alliance channel is very often a regular member rather
-- than an ambassador, so the people who need to moderate usually cannot. That
-- is why PromoteAmbassadors exists: the owner hands moderator to the pact's
-- ambassadors in one action.
----------------------------------------------------------------------

-- Best effort. The channel roster is only populated while the client is
-- tracking it, so "unknown" is a real answer here and callers must treat it as
-- "try and let the server decide" rather than as a refusal.
function AllianceChat:ModeratorState()
    local name = self:ChannelName()
    local id = name and GetChannelName and GetChannelName(name)
    if not id or id == 0 or not GetChannelRosterInfo then
        return "unknown"
    end
    local me = GuildOS.Compat.PlayerName()
    for i = 1, 400 do
        local ok, who, owner, moderator = pcall(GetChannelRosterInfo, id, i)
        if not ok or not who then
            break
        end
        if who == me then
            if owner then return "owner" end
            if moderator then return "moderator" end
            return "member"
        end
    end
    return "unknown"
end

function AllianceChat:CanModerate()
    local state = self:ModeratorState()
    return state == "owner" or state == "moderator" or state == "unknown"
end

local function channelName()
    return GuildOS.AllianceChat:ChannelName()
end

function AllianceChat:Kick(playerName)
    local ch = channelName()
    if not ch or not playerName or playerName == "" or not ChannelKick then
        return false
    end
    ChannelKick(ch, playerName)
    return true
end

function AllianceChat:Ban(playerName)
    local ch = channelName()
    if not ch or not playerName or playerName == "" or not ChannelBan then
        return false
    end
    ChannelBan(ch, playerName)
    return true
end

-- Names currently in the channel, lowercased. Empty when the roster is not
-- populated, which the callers treat as "cannot tell" rather than "nobody".
function AllianceChat:_ChannelNames()
    local out = {}
    local name = self:ChannelName()
    local id = name and GetChannelName and GetChannelName(name)
    if not id or id == 0 or not GetChannelRosterInfo then
        return out
    end
    for i = 1, 400 do
        local ok, who = pcall(GetChannelRosterInfo, id, i)
        if not ok or not who then
            break
        end
        out[who:lower()] = who
    end
    return out
end

-- If WE own the channel and are NOT an ambassador, hand ownership to one.
--
-- WoW gives a custom channel to whoever joined first, which is usually a
-- regular member, so moderation lands on the wrong person by default. This
-- runs on the OWNER's client, which is the only client allowed to transfer,
-- and does nothing anywhere else. If the owner does not run Guild OS there is
-- nothing any of us can do about it, and the Manage tab says so.
function AllianceChat:EnsureAmbassadorOwnership()
    local ally = GuildOS.Alliance
    local pact = ally and ally:Get()
    if not pact or not SetChannelOwner then
        return false
    end
    if self:ModeratorState() ~= "owner" then
        return false   -- only the owner can pass it on
    end
    local me = GuildOS.Compat.PlayerName()
    if GuildOS.Alliance.IsAmbassadorAnywhere(pact, me) then
        return false   -- already in the right hands
    end

    -- Prefer somebody actually in the channel: transferring to an absent
    -- character is silently ignored by the server.
    local present = self:_ChannelNames()
    local ch = self:ChannelName()
    for _, entry in pairs(pact.guilds) do
        for _, amb in ipairs(entry.ambassadors or {}) do
            if present[tostring(amb):lower()] then
                SetChannelOwner(ch, amb)
                GuildOS.Logger.Debug("Alliance: handed channel ownership to " .. amb)
                self:PromoteAmbassadors()
                return true
            end
        end
    end
    return false
end

-- Hand channel moderator to every ambassador in the pact. Only the owner can
-- do this, and it is an explicit action rather than something that happens on
-- login: silently changing other people's channel permissions is not the kind
-- of thing an addon should decide on its own.
function AllianceChat:PromoteAmbassadors()
    local ch = channelName()
    local ally = GuildOS.Alliance
    local pact = ally and ally:Get()
    if not ch or not pact or not ChannelModerator then
        return 0
    end
    if self:ModeratorState() ~= "owner" then
        return 0
    end
    local n = 0
    for _, entry in pairs(pact.guilds) do
        for _, amb in ipairs(entry.ambassadors or {}) do
            ChannelModerator(ch, amb)
            n = n + 1
        end
    end
    return n
end

----------------------------------------------------------------------
-- The feed: conversation and alliance events on one timeline.
--
-- Capture rides a dedicated event frame, NOT the display filter, because a
-- filter runs once per chat frame showing the channel: a player with the
-- channel in two tabs would log every line twice.
----------------------------------------------------------------------
AllianceChat.unread = 0
AllianceChat.listeners = {}

function AllianceChat:Log()
    GuildOS.db.allianceChatLog = GuildOS.db.allianceChatLog or {}
    return GuildOS.db.allianceChatLog
end

function AllianceChat:OnRefresh(fn)
    if type(fn) == "function" then
        self.listeners[#self.listeners + 1] = fn
    end
end

function AllianceChat:_Notify()
    for _, fn in ipairs(self.listeners) do
        pcall(fn)
    end
end

function AllianceChat:Push(entry)
    if not self:Prefs().history then
        return
    end
    local log = self:Log()
    log[#log + 1] = entry
    while #log > self.MAX_LOG do
        table.remove(log, 1)
    end
    self.unread = self.unread + 1
    self:_Notify()
end

-- An alliance event, rendered inline with the conversation. `kind` is "info"
-- (something happened) or "warn" (something wants a decision).
function AllianceChat:AddSystem(text, kind)
    if not self:Prefs().system then
        return
    end
    local clean = GuildOS:SanitizeUserText(text, 180)
    if clean == "" then
        return
    end
    self:Push({ t = GetServerTime(), m = clean, sys = kind or "info" })
end

----------------------------------------------------------------------
-- Hiding a message.
--
-- Honest about what this is: the message was already delivered by the server
-- and already printed in the default chat frame, and people without the addon
-- still see it. This removes it from the Guild OS feed, alliance-wide, after
-- the fact. Ban is the tool that actually stops somebody.
--
-- Matched on speaker plus text rather than an id, because there is no id: each
-- client stamps its own arrival time, so any hash including the timestamp
-- would differ between clients. The failure mode of matching on text is that
-- an identical line from the same person also goes, which is harmless.
----------------------------------------------------------------------
AllianceChat.MAX_HIDDEN = 50

function AllianceChat:HiddenStore()
    GuildOS.db.allianceHidden = GuildOS.db.allianceHidden or {}
    return GuildOS.db.allianceHidden
end

-- Pure. The lookup the renderer uses, built from every guild's hide list.
function AllianceChat.BuildHiddenSet(lists)
    local set = {}
    if type(lists) ~= "table" then
        return set
    end
    for _, list in ipairs(lists) do
        if type(list) == "table" then
            for _, h in ipairs(list) do
                if type(h) == "table" and h.n and h.m then
                    set[tostring(h.n):lower() .. "\0" .. tostring(h.m)] = true
                end
            end
        end
    end
    return set
end

function AllianceChat.HiddenKey(name, text)
    return tostring(name or ""):lower() .. "\0" .. tostring(text or "")
end

-- Every hide anyone in the alliance published, ours included.
function AllianceChat:HiddenSet()
    local lists = { self:HiddenStore() }
    local sync = GuildOS.AllianceSync
    local store = (GuildOS.db and GuildOS.db.allianceData) or {}
    if sync then
        for _, domains in pairs(store) do
            local entry = domains.hidden
            if entry and type(entry.data) == "table" then
                lists[#lists + 1] = entry.data
            end
        end
    end
    return AllianceChat.BuildHiddenSet(lists)
end

function AllianceChat:HideMessage(name, text)
    local ally = GuildOS.Alliance
    if not ally or not ally:CanAdminister() then
        return false, GuildOS.L["Only an alliance ambassador can do that."]
    end
    local clean = GuildOS:SanitizeUserText(text, 240)
    if clean == "" or not name then
        return false
    end
    local store = self:HiddenStore()
    for _, h in ipairs(store) do
        if h.n == name and h.m == clean then
            return true   -- already hidden
        end
    end
    store[#store + 1] = { n = name, m = clean, ts = GetServerTime() }
    while #store > self.MAX_HIDDEN do
        table.remove(store, 1)
    end
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("allyhide", "add", { n = name, m = clean })
    end
    if GuildOS.AllianceSync then
        GuildOS.AllianceSync:RefreshLocal("hidden")
    end
    self:_Notify()
    return true
end

function AllianceChat:OnHideSync(env)
    local d = env and env.data
    if type(d) ~= "table" or not d.n or not d.m then
        return
    end
    local store = self:HiddenStore()
    for _, h in ipairs(store) do
        if h.n == d.n and h.m == d.m then
            return
        end
    end
    store[#store + 1] = { n = d.n, m = GuildOS:SanitizeUserText(d.m, 240), ts = GetServerTime() }
    while #store > self.MAX_HIDDEN do
        table.remove(store, 1)
    end
    if GuildOS.AllianceSync then
        GuildOS.AllianceSync:RefreshLocal("hidden")
    end
    self:_Notify()
end

function AllianceChat:Clear()
    GuildOS.db.allianceChatLog = {}
    self.unread = 0
    self:_Notify()
end

function AllianceChat:MarkRead()
    self.unread = 0
end

-- Seconds within which further lines from the same speaker fold into the
-- block above instead of repeating the header.
AllianceChat.GROUP_WINDOW = 300

-- Pure. Fold a flat log into render blocks. A block is one speaker talking
-- without interruption inside the window; a system line always stands alone
-- and always breaks the run, because "X entered the alliance" appearing under
-- somebody's name would read as if they said it.
function AllianceChat.GroupLog(log, window)
    local out = {}
    if type(log) ~= "table" then
        return out
    end
    window = tonumber(window) or AllianceChat.GROUP_WINDOW
    local last

    for _, e in ipairs(log) do
        if e.sys then
            out[#out + 1] = { sys = e.sys, t = e.t, lines = { e.m or "" } }
            last = nil
        else
            local sameRun = last
                and last.name == e.n
                and last.guild == e.g
                and ((tonumber(e.t) or 0) - (tonumber(last.lastT) or 0)) <= window
            if sameRun then
                last.lines[#last.lines + 1] = e.m or ""
                last.lastT = e.t
            else
                last = {
                    name = e.n, guild = e.g, t = e.t, lastT = e.t, lines = { e.m or "" },
                }
                out[#out + 1] = last
            end
        end
    end
    return out
end

-- Send to the alliance channel. Only ever called from a button click or an
-- EditBox Enter, which ARE hardware events, so the CHANNEL restriction noted
-- in Modules/RecruitmentSystem.lua does not apply here.
----------------------------------------------------------------------
-- A second road for alliance chat: a line also goes, by addon whisper, to the allied guilds' people who are
-- online and run OutlawOS (their ambassadors and anyone heard on the channel). The channel does not always
-- reach everyone: a client can be missing from another's member list and so never get its lines. A whisper
-- needs no channel. Whichever copy arrives first is shown; the second is recognised and dropped. Whoever gets
-- the whisper hands it to their own guild over GUILD (1.51.19), so one reachable person covers a whole guild.
----------------------------------------------------------------------
AllianceChat.RELAY_DOMAIN = "allychat"
AllianceChat.SEEN_WINDOW = 30      -- seconds in which the same speaker and text count as one line

local function shortOf(name)
    local s = (Ambiguate and Ambiguate(name or "", "short")) or name or ""
    return (s:match("^[^-]+") or s)
end

-- Has this speaker's line (by text) just been shown? Marks it as shown when not.
function AllianceChat:Seen(author, text)
    local seen = self._seen
    if not seen then seen = {}; self._seen = seen; self._seenN = 0 end
    local now = (GetTime and GetTime()) or 0
    local key = shortOf(author):lower() .. "|" .. GuildOS:SanitizeUserText(text, 240)
    local at = seen[key]
    if at and now - at < AllianceChat.SEEN_WINDOW then return true end
    if not at then self._seenN = (self._seenN or 0) + 1 end
    seen[key] = now
    if self._seenN > 200 then
        for k, t in pairs(seen) do
            if now - t >= AllianceChat.SEEN_WINDOW then seen[k] = nil; self._seenN = self._seenN - 1 end
        end
    end
    return false
end

AllianceChat.RELAY_PER_GUILD = 3    -- people of each allied guild one line is whispered to
AllianceChat.HEARD_FRESH = 900      -- seconds: someone heard on the channel this recently is online
AllianceChat.FWD_JITTER = 1.5       -- seconds a relay's receiver waits before handing it to its guild
AllianceChat.CHANNEL_GRACE = 15     -- seconds a line that came by relay waits for its channel copy

-- Is `name` of `guild` online as far as this client can tell: the mesh has heard them lately, or they spoke on
-- the alliance channel lately. The mesh alone is not enough on Forever: its realm-wide channel is refused there,
-- so most people of another guild are never mesh peers, and a relay gated on the mesh reached nobody.
function AllianceChat.LikelyOnline(name, guild)
    local ally, link = GuildOS.Alliance, GuildOS.AllianceLink
    if ally and ally.IsOnlineNow and ally:IsOnlineNow(name, guild) then return true end
    local at = link and link.HeardAt and link:HeardAt(name)
    local now = (GetServerTime and GetServerTime()) or time()
    return at ~= nil and now - at < AllianceChat.HEARD_FRESH
end

-- Who of `guild` a relayed line can go to, freshest first: the guild's contacts (ambassadors, people heard on the
-- channel) and the mesh's peers in that guild.
function AllianceChat:RelayTargets(guild)
    local sync, link = GuildOS.AllianceSync, GuildOS.AllianceLink
    local out, seen = {}, {}
    local me = shortOf(GuildOS.Compat.PlayerName()):lower()
    local function add(n)
        if type(n) ~= "string" or n == "" then return end
        local k = shortOf(n):lower()
        if k == "" or k == me or seen[k] then return end
        seen[k] = true
        out[#out + 1] = n
    end
    for _, n in ipairs((sync and sync.Contacts and sync:Contacts(guild)) or {}) do add(n) end
    local net, mesh = _G.ChehulNet, GuildOS.Mesh
    if net and net.Peers and mesh and mesh.GetPeerGuild then
        for short in pairs(net:Peers()) do
            if mesh:GetPeerGuild(short) == guild then add(short) end
        end
    end
    local function at(n) return (link and link.HeardAt and link:HeardAt(n)) or 0 end
    table.sort(out, function(a, b) return at(a) > at(b) end)
    return out
end

-- Whisper our own line to a few online OutlawOS users of each allied guild. Each one hands it to its own guild
-- (ForwardToGuild), so one reachable person is enough for the whole guild. Called from the player's key press.
function AllianceChat:RelayOut(text)
    local ally, svc = GuildOS.Alliance, GuildOS.SyncService
    if not (ally and svc) then return 0 end
    local pact, mine = ally:Get(), ally:MyGuildName()
    if not (pact and mine and type(pact.guilds) == "table") then return 0 end
    local clean = GuildOS:SanitizeUserText(text, 240)
    if clean == "" then return 0 end
    local sent = 0
    for guild in pairs(pact.guilds) do
        if guild ~= mine and not (pact.blocked and pact.blocked[guild]) then
            local n = 0
            for _, name in ipairs(self:RelayTargets(guild)) do
                if n >= AllianceChat.RELAY_PER_GUILD then break end
                if AllianceChat.LikelyOnline(name, guild) then
                    svc:Publish(AllianceChat.RELAY_DOMAIN, "say", { m = clean, g = mine },
                        { target = name, priority = "NORMAL" })
                    n, sent = n + 1, sent + 1
                end
            end
        end
    end
    self._relayStats = self._relayStats or { out = 0, lines = 0 }
    self._relayStats.out = self._relayStats.out + sent
    self._relayStats.lines = self._relayStats.lines + 1
    return sent
end

-- Hand an allied line that reached us by whisper to our whole guild over GUILD, so guildmates whose channel is
-- not delivering still get it. Whoever of the receivers goes first does it; the others see that and stay quiet.
function AllianceChat:ForwardToGuild(short, guild, clean)
    local key = short:lower() .. "|" .. clean
    local fwd = self._fwd
    if not fwd then fwd = {}; self._fwd = fwd end
    local now = (GetTime and GetTime()) or 0
    local rec = fwd[key]
    if rec and now - rec.at < AllianceChat.SEEN_WINDOW then return end
    fwd[key] = { at = now }
    local n = 0
    for k, r in pairs(fwd) do
        if now - r.at >= AllianceChat.SEEN_WINDOW then fwd[k] = nil else n = n + 1 end
    end
    GuildOS.Compat.After(math.random() * AllianceChat.FWD_JITTER, function()
        local r = self._fwd and self._fwd[key]
        if not r or r.done then return end
        r.done = true
        if GuildOS.SyncService and IsInGuild and IsInGuild() then
            GuildOS.SyncService:Publish(AllianceChat.RELAY_DOMAIN, "fwd", { m = clean, g = guild, a = short },
                { priority = "NORMAL" })
        end
    end)
end

-- A guildmate already handed this line to the guild: ours is not needed.
function AllianceChat:_MarkForwarded(short, clean)
    local key = short:lower() .. "|" .. clean
    self._fwd = self._fwd or {}
    local r = self._fwd[key]
    if r then r.done = true else self._fwd[key] = { at = (GetTime and GetTime()) or 0, done = true } end
end

-- A line that reached us by relay before the channel brought it: wait a little for the channel copy. None at
-- all means this client is in the channel but not receiving it (AllianceLink:ChannelMissed decides what to do).
function AllianceChat:AwaitChannel(author, clean)
    local link = GuildOS.AllianceLink
    if not (link and link.Active and link:Active() and link:ChannelIndex()) then return end
    local key = shortOf(author):lower() .. "|" .. clean
    self._await = self._await or {}
    self._await[key] = true
    GuildOS.Compat.After(AllianceChat.CHANNEL_GRACE, function()
        if self._await and self._await[key] then
            self._await[key] = nil
            if link.ChannelMissed then GuildOS:SafeCall(function() link:ChannelMissed(author) end) end
        end
    end)
end

-- The channel brought an allied line: whatever was waiting for it is satisfied.
function AllianceChat:ChannelArrived(author, text)
    if not self._await then return end
    self._await[shortOf(author):lower() .. "|" .. GuildOS:SanitizeUserText(text, 240)] = nil
end

-- An alliance line that came by whisper ("say", from its speaker) or from a guildmate ("fwd").
function AllianceChat:OnRelay(env, sender)
    local d = env and env.data
    if type(d) ~= "table" or type(d.m) ~= "string" or type(sender) ~= "string" then return end
    local ally = GuildOS.Alliance
    if not ally then return end
    local pact, mine = ally:Get(), ally:MyGuildName()
    if not (pact and mine and type(pact.guilds) == "table") then return end
    local author, guild, how
    if env.act == "fwd" then
        if shortOf(sender):lower() == shortOf(GuildOS.Compat.PlayerName()):lower() then return end
        if AllianceChat.Who(sender) ~= mine then return end      -- only a guildmate hands a line on
        if type(d.a) ~= "string" or d.a == "" then return end
        author = d.a
        guild = AllianceChat.Who(author)
        if not guild and type(d.g) == "string" then guild = d.g end
        how = "forwarded by " .. shortOf(sender)
    elseif env.act == "say" then
        author = sender
        guild = AllianceChat.Who(sender)
        how = "by whisper relay"
    else
        return
    end
    if not (guild and guild ~= mine and pact.guilds[guild]) then return end
    if pact.blocked and pact.blocked[guild] then return end
    if GuildOS.Compat.IsIgnored(author) then return end
    local clean = GuildOS:SanitizeUserText(d.m, 240)
    if clean == "" then return end
    local short = shortOf(author)
    -- The guild gets it whether or not our own channel already showed it: its job is the guildmates.
    if env.act == "say" then self:ForwardToGuild(short, guild, clean) else self:_MarkForwarded(short, clean) end
    if self:Seen(author, clean) then return end
    if self:HiddenSet()[AllianceChat.HiddenKey(short, clean)] then return end
    self:AwaitChannel(author, clean)
    self:PushLine(short, guild, clean)
    self:ShowInTab(author, guild, clean)
    local link = GuildOS.AllianceLink
    if link and link._Note then link:_Note(author, clean, "shown, " .. how .. " (" .. tostring(guild) .. ")") end
end

function AllianceChat:Send(text)
    -- "/me waves" goes out as "*waves*" (AlliancePlus), which the feed draws as an emote.
    if GuildOS.AlliancePlus and GuildOS.AlliancePlus.EmoteOut then text = GuildOS.AlliancePlus.EmoteOut(text) end
    local clean = GuildOS:SanitizeUserText(text, 240)
    if clean == "" then
        return false, "Nothing to send."
    end
    -- On the hidden channel the room's lines are framed like /g's (issue #348),
    -- and nothing prints them but the feed, so ours goes in here.
    local link = GuildOS.AllianceLink
    if link and link:Active() then
        if not link:Say("A", clean) then
            local why = "The game refused the line."
            if not link:ChannelIndex() then
                why = "You are not in the alliance channel yet. It is joining: try again in a few seconds."
            elseif GuildOS.Compat.InChatLockdown and GuildOS.Compat.InChatLockdown() then
                why = "The game blocks channel chat right now (combat or instance lockdown)."
            end
            return false, why
        end
        local ally = GuildOS.Alliance
        self:PushLine(GuildOS.Compat.PlayerName(), ally and ally:MyGuildName(), clean)
        self:ShowInTab(GuildOS.Compat.PlayerName(), ally and ally:MyGuildName(), clean, true)
        self:RelayOut(clean)
        return true
    end
    local name = self:ChannelName()
    local index = name and GetChannelName and GetChannelName(name)
    if not index or index == 0 then
        return false, "You are not in the alliance channel yet. Try again in a few seconds."
    end
    local ok, err = pcall(SendChatMessage, clean, "CHANNEL", nil, index)
    if not ok then
        GuildOS:Print("Alliance chat: the game would not send that line (" .. tostring(err) .. ").")
        return false
    end
    -- Our own line goes in the feed now, as on the hidden channel: the feed never waits on the channel's
    -- echo, which the game does not always deliver back to the sender. The echo, when it comes, is
    -- recognised and not logged twice. No echo at all within a while means the line may not have gone
    -- out, and the feed says so (once, until a line comes back).
    local ally = GuildOS.Alliance
    self:PushLine(GuildOS.Compat.PlayerName(), ally and ally:MyGuildName(), clean)
    self._pendingEcho = self._pendingEcho or {}
    local token = { text = GuildOS:SanitizeUserText(clean, 240) }
    table.insert(self._pendingEcho, token)
    if GuildOS.Compat.After then
        GuildOS.Compat.After(8, function()
            for i, t in ipairs(self._pendingEcho or {}) do
                if t == token then
                    table.remove(self._pendingEcho, i)
                    if not self._warnedNoEcho then
                        self._warnedNoEcho = true
                        self:AddSystem("Your line did not come back from the channel " .. (name or "?")
                            .. ". Others may not have seen it: check you are in the channel (/chatlist), then try again.", "warn")
                    end
                    return
                end
            end
        end)
    end
    self:RelayOut(clean)
    return true
end

-- Our own line coming back from the channel: already in the feed, so it is dropped (once per line sent).
function AllianceChat:_IsMyEcho(author, msg)
    local list = self._pendingEcho
    if not list or #list == 0 then return false end
    local me = (GuildOS.Compat.PlayerName() or ""):lower()
    local who = ((Ambiguate and Ambiguate(author or "", "short")) or author or ""):lower()
    if who ~= me and who ~= (me:match("^([^-]+)") or me) then return false end
    local clean = GuildOS:SanitizeUserText(msg, 240)
    for i, t in ipairs(list) do
        if t.text == clean then table.remove(list, i); self._warnedNoEcho = nil; return true end
    end
    return false
end

-- A line of the room, already decoded (Modules/AllianceLink.lua, issue #348).
-- Pure. Does this text name the player? A plain, case-insensitive find on their short name.
function AllianceChat.MentionsMe(text, short)
    if type(text) ~= "string" or type(short) ~= "string" or short == "" then
        return false
    end
    return text:lower():find(short:lower(), 1, true) ~= nil
end

-- Pure. Should this log entry show in the feed, given the guild it is filtered to (nil for all) and a
-- lower-case search query ("" for none)? System lines show only when nothing is filtered.
function AllianceChat.PassesFilter(e, guild, query)
    query = query or ""
    if e.sys then
        return guild == nil and query == ""
    end
    if guild and e.g ~= guild then
        return false
    end
    if query == "" then
        return true
    end
    return ((e.n or "") .. " " .. (e.m or "")):lower():find(query, 1, true) ~= nil
end

-- Pure. `text` with every case-insensitive match of `query` picked out in gold. Colour codes are
-- escaped, so a line that contains "|" still shows as typed.
function AllianceChat.Highlight(text, query)
    text = tostring(text or "")
    query = tostring(query or "")
    if query == "" then
        return (text:gsub("|", "||"))
    end
    local out, pos = {}, 1
    local lowText, lowQuery = text:lower(), query:lower()
    while true do
        local s, e = lowText:find(lowQuery, pos, true)
        if not s then break end
        out[#out + 1] = (text:sub(pos, s - 1):gsub("|", "||"))
        out[#out + 1] = "|cffffd100" .. (text:sub(s, e):gsub("|", "||")) .. "|r"
        pos = e + 1
    end
    out[#out + 1] = (text:sub(pos):gsub("|", "||"))
    return table.concat(out)
end

function AllianceChat:PushLine(name, guild, text)
    self:Push({ t = GetServerTime(), n = name, g = guild, m = GuildOS:SanitizeUserText(text, 240) })
end

-- Is this channel ours? The base name the event gives, or failing that its "5. Name" string; a trailing
-- " - Zone" part is ignored.
function AllianceChat.SameChannel(mine, chanBaseName, channelString)
    if not mine then return false end
    local function base(n)
        if type(n) ~= "string" or n == "" then return nil end
        n = n:gsub("^%d+%.%s*", ""):gsub("%s+%-%s+.*$", "")
        return n:lower()
    end
    local m = mine:lower()
    return base(chanBaseName) == m or base(channelString) == m
end

function AllianceChat:_OnChannelMessage(msg, author, chanBaseName, channelString)
    -- The hidden channel is read by AllianceLink, which decodes it.
    if GuildOS.AllianceLink and GuildOS.AllianceLink:Active() then
        return
    end
    local mine = self:ChannelName()
    if not AllianceChat.SameChannel(mine, chanBaseName, channelString) then
        return
    end
    -- The channel's name is never secret; its line and sender are, in lockdown.
    if GuildOS.Compat.IsSecret(msg, author) then return end
    if self:_IsMyEcho(author, msg) then return end
    local ally = GuildOS.Alliance
    local short = (Ambiguate and Ambiguate(author or "", "short")) or author
    -- The guild comes from Who: our own roster, the allied snapshots, the pact's ambassador lists. A speaker
    -- none of them places has no guild (tag "?"); it is never taken to be ours.
    local who = AllianceChat.Who(author)
    -- A guild already on the alliance code frames its lines ("A" + the guild's code + text). Read the alliance
    -- chat ones for the guild that code names; its /g relay is not ours to show.
    local link = GuildOS.AllianceLink
    local kind, code, body = link and link.Decode(msg)
    if kind then
        -- Only a code of a guild in the pact counts as framing; "Gold coins" is a plain line that happens to fit.
        local framed
        local pact = ally and ally:Get()
        for name in pairs((pact and pact.guilds) or {}) do
            if link.Code(name) == code then framed = name; break end
        end
        if framed then
            if kind ~= "A" then return end
            who, msg = framed, body
        end
    end
    if self:Seen(author, msg) then return end
    self:Push({
        t = GetServerTime(),
        n = short,
        g = who,
        m = GuildOS:SanitizeUserText(msg, 240),
    })
end

----------------------------------------------------------------------
-- Message decoration. A chat filter, exactly like ChatTweaks, so the author
-- link is never rewritten (only a prefix is added).
----------------------------------------------------------------------
-- One alliance line as the chat frame would print it, with [A] for the channel number.
function AllianceChat:_Draw(frame, msg, author, guid, lineID, chanIndex, guild, isGM)
    if type(msg) ~= "string" or type(author) ~= "string" or type(chanIndex) ~= "number" then
        return false
    end
    local info = ChatTypeInfo and ChatTypeInfo["CHANNEL" .. chanIndex]
    if not info then return false end
    local short = (Ambiguate and Ambiguate(author, "short")) or author
    local color = ""
    if guid and GetPlayerInfoByGUID and RAID_CLASS_COLORS then
        local _, classFile = GetPlayerInfoByGUID(guid)
        local c = classFile and RAID_CLASS_COLORS[classFile]
        if c then
            color = string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
        end
    end
    local ts = ""
    if CHAT_TIMESTAMP_FORMAT and BetterDate then
        ts = BetterDate(CHAT_TIMESTAMP_FORMAT, time())
    end
    local link = string.format("|Hplayer:%s:%s:CHANNEL:%d|h[%s%s%s]|h", author, tostring(lineID or 0), chanIndex,
        color, short, color ~= "" and "|r" or "")
    local line = ts .. "[A] " .. link .. ": " .. AllianceChat.Decorate(msg, author, guild, isGM)
    local lc = GuildOS.db and GuildOS.db.alliancePrefs and GuildOS.db.alliancePrefs.lineColor
    if type(lc) ~= "table" or not lc.r then lc = AllianceChat.DEFAULTS.lineColor end
    frame:AddMessage(line, lc.r, lc.g or 0, lc.b or 0, lineID)
    return true
end

-- The chat tab named "Alliance", if the player made one: the frame alliance lines are printed in when the
-- channel itself is hidden (the alliance code setup), and the one whose box opens on "/a ".
function AllianceChat:TabFrame()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local name = GetChatWindowInfo and GetChatWindowInfo(i)
        if type(name) == "string" and name:lower() == "alliance" then
            return _G["ChatFrame" .. i]
        end
    end
    return nil
end

-- Print one alliance line in the chat window, as the plain channel would: the Alliance tab when there is
-- one, otherwise the default window. Used on the hidden channel, where the game prints nothing itself.
-- Muted speakers and quiet hours keep the line out (your own lines always show).
function AllianceChat:ShowInTab(author, guild, text, isSelf)
    if type(text) ~= "string" or type(author) ~= "string" then return false end
    local plus = GuildOS.AlliancePlus
    if not isSelf and plus and plus.Silence and plus.Silence(author, guild) then return false end
    local frame = self:TabFrame() or DEFAULT_CHAT_FRAME
    if not (frame and frame.AddMessage) then return false end
    local short = (Ambiguate and Ambiguate(author, "short")) or author
    local ally = GuildOS.Alliance
    local info = ally and ally.SpeakerInfo and ally:SpeakerInfo(short)
    local color = ""
    if info and info.class then
        local r, g, b = GuildOS:GetClassColor(info.class)
        if r then color = string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) end
    end
    local ts = ""
    if CHAT_TIMESTAMP_FORMAT and BetterDate then ts = BetterDate(CHAT_TIMESTAMP_FORMAT, time()) end
    local link = string.format("|Hplayer:%s|h[%s%s%s]|h", author, color, short, color ~= "" and "|r" or "")
    local isGM = false
    local sync = GuildOS.AllianceSync
    local hit = sync and sync.MemberIndex and sync:MemberIndex()[short:lower()]
    if hit and hit.row and type(hit.row.rk) == "string" and hit.row.rk:lower() == "guild master" then isGM = true end
    local line = ts .. "[A] " .. link .. ": " .. AllianceChat.Decorate(text, author, guild, isGM)
    local lc = GuildOS.db and GuildOS.db.alliancePrefs and GuildOS.db.alliancePrefs.lineColor
    if type(lc) ~= "table" or not lc.r then lc = AllianceChat.DEFAULTS.lineColor end
    frame:AddMessage(line, lc.r, lc.g or 0, lc.b or 0)
    -- A tab that is not on screen lights up, like any chat tab with news.
    if frame ~= SELECTED_CHAT_FRAME and FCF_StartAlertFlash then pcall(FCF_StartAlertFlash, frame) end
    return true
end

function AllianceChat:_MakeFilter()
    return function(frame, _, msg, author, lang, channelString, target, flags,
                    zoneID, chanIndex, chanBaseName, languageID, lineID, guid, ...)
        if not GuildOS.db or not GuildOS.db.alliancePrefs then
            return false
        end
        if not GuildOS.db.alliancePrefs.tags then
            return false
        end
        if GuildOS.AllianceLink and GuildOS.AllianceLink:Active() then
            return false   -- AllianceLink hides the hidden channel itself
        end
        local mine = AllianceChat:ChannelName()
        if not mine or not chanBaseName or chanBaseName:lower() ~= mine:lower() then
            return false
        end
        -- Reading it in our own feed AND in the default frame means reading it
        -- twice. Off by default: hiding a channel the player joined is the kind
        -- of thing that must be asked for, never assumed.
        if GuildOS.db.alliancePrefs.hideDefault then
            return true
        end
        local guild, isGM = AllianceChat.Who(author)
        -- A muted speaker, or quiet hours: the line stays out of the chat frame; the panel still logs it.
        local plus = GuildOS.AlliancePlus
        if plus and plus.Silence and plus.Silence(author, guild) then
            return true
        end
        if not guild then
            return false   -- unknown speaker: leave the line untouched
        end
        -- The game prints the channel as "[9]"; the alliance's reads "[A]". That prefix is the game's, so the
        -- line is drawn here instead. Anything wrong in it, and the game's own line is shown as before.
        if frame and frame.AddMessage and not GuildOS.Compat.IsSecret(msg, author) then
            local ok, drawn = pcall(AllianceChat._Draw, AllianceChat, frame, msg, author, guid, lineID,
                chanIndex, guild, isGM)
            if ok and drawn then
                return true
            end
            if not ok and not AllianceChat._drawWarned then
                AllianceChat._drawWarned = true
                GuildOS:Print("Alliance chat could not redraw a line (" .. tostring(drawn) .. ").")
            end
        end
        return false, AllianceChat.Decorate(msg, author, guild, isGM), author, lang,
            channelString, target, flags, zoneID, chanIndex, chanBaseName, languageID, lineID, guid, ...
    end
end

function AllianceChat:_MakeWhisperFilter()
    return function(_, _, msg, author, ...)
        if not GuildOS.db or not GuildOS.db.alliancePrefs or not GuildOS.db.alliancePrefs.tags then
            return false
        end
        local guild, isGM = AllianceChat.Who(author)
        if not guild then
            return false
        end
        -- A guildmate needs no tag: it is for telling an allied stranger from one of ours.
        local ally = GuildOS.Alliance
        if ally and guild == ally:MyGuildName() then
            return false
        end
        return false, AllianceChat.Decorate(msg, author, guild, isGM), author, ...
    end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function AllianceChat:Initialize()
    self:Prefs()
    self:_RegisterTests()

    if GuildOS.SyncService then
        GuildOS.SyncService:On("allyhide", function(env) AllianceChat:OnHideSync(env) end)
        GuildOS.SyncService:On(AllianceChat.RELAY_DOMAIN, function(env, sender) AllianceChat:OnRelay(env, sender) end)
    end
    if GuildOS.AllianceSync then
        GuildOS.AllianceSync:Register("hidden", {
            priority = "NORMAL",
            cap = AllianceChat.MAX_HIDDEN,
            build = function()
                local out = {}
                for _, h in ipairs(AllianceChat:HiddenStore()) do
                    out[#out + 1] = { n = h.n, m = h.m }
                end
                table.sort(out, function(a, b)
                    return (tostring(a.n) .. tostring(a.m)) < (tostring(b.n) .. tostring(b.m))
                end)
                return out
            end,
        })
    end

    if ChatFrame_AddMessageEventFilter then
        ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL", self:_MakeFilter())
        -- Same tag on an incoming whisper: knowing a stranger is from an allied
        -- guild is exactly the moment you need it, and it costs no extra sync.
        ChatFrame_AddMessageEventFilter("CHAT_MSG_WHISPER", self:_MakeWhisperFilter())
    end

    -- Channels are not available the instant the world loads, so join on a
    -- delay and retry once. Joining is idempotent (IsConnected short-circuits).
    -- CHAT_MSG_CHANNEL is captured HERE rather than in the display filter, so
    -- the feed logs each line exactly once no matter how many chat tabs show
    -- the channel.
    local f = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(f, "PLAYER_ENTERING_WORLD")
    GuildOS.Compat.RegisterEvent(f, "CHAT_MSG_CHANNEL")
    -- Fires whenever the channel list changes, which after a reload is exactly
    -- the moment joining starts working.
    GuildOS.Compat.RegisterEvent(f, "CHANNEL_UI_UPDATE")
    f:SetScript("OnEvent", function(_, event, msg, author, _, channelString, _, _, _, _, chanBaseName)
        if event == "CHAT_MSG_CHANNEL" then
            GuildOS:SafeCall(function()
                AllianceChat:_OnChannelMessage(msg, author, chanBaseName, channelString)
            end)
            return
        end
        if event == "CHANNEL_UI_UPDATE" then
            AllianceChat:EnsureJoined()
            return
        end
        -- Staggered because the chat system comes up at an unpredictable time
        -- after a reload. The watchdog below is what actually guarantees it;
        -- these just make the common case fast.
        for _, delay in ipairs({ 3, 8, 15, 30 }) do
            GuildOS.Compat.After(delay, function() AllianceChat:EnsureJoined() end)
        end
        -- Late, so the channel roster has had time to populate: the transfer
        -- needs a target that is actually in the channel.
        GuildOS.Compat.After(75, function() AllianceChat:EnsureAmbassadorOwnership() end)
    end)

    if GuildOS.Compat and GuildOS.Compat.NewTicker then
        -- The watchdog. Never stops, because being outside the channel is not
        -- a state the player should ever be left sitting in.
        GuildOS.Compat.NewTicker(self.JOIN_RETRY, function()
            AllianceChat:EnsureJoined()
        end)
        -- Ownership can land on us at any time: WoW passes it on when the
        -- previous owner leaves.
        GuildOS.Compat.NewTicker(300, function()
            AllianceChat:EnsureAmbassadorOwnership()
        end)
    end
end

----------------------------------------------------------------------
-- Self tests (run with /outlawos selftest)
----------------------------------------------------------------------
function AllianceChat:_RegisterTests()
    if not GuildOS.SelfTest then
        return
    end

    GuildOS.SelfTest:Register("alliancechat.group_log", function()
        local G = AllianceChat.GroupLog
        local log = {
            { t = 100, n = "Ann", g = "GA", m = "oi" },
            { t = 120, n = "Ann", g = "GA", m = "alguem de kara" },   -- folds in
            { t = 130, n = "Bob", g = "GB", m = "eu vou" },           -- new speaker
            { t = 140, n = "Ann", g = "GA", m = "fechou" },           -- Ann again, new block
            { t = 150, sys = "info", m = "GC entrou" },
            { t = 160, n = "Ann", g = "GA", m = "bora" },
        }
        local out = G(log, 300)
        if #out ~= 5 then return false, "expected 5 blocks, got " .. #out end
        if #out[1].lines ~= 2 then return false, "same speaker in window must fold" end
        if out[1].lines[2] ~= "alguem de kara" then return false, "folded text lost" end
        if out[2].name ~= "Bob" then return false, "speaker change must break the run" end
        if out[3].name ~= "Ann" or #out[3].lines ~= 1 then return false, "return after Bob" end
        if out[4].sys ~= "info" then return false, "system line must stand alone" end
        -- A system line breaks the run even for the same speaker either side.
        if out[5].name ~= "Ann" or #out[5].lines ~= 1 then
            return false, "system line must break the run"
        end

        -- Outside the window the same speaker starts a fresh block.
        local far = G({
            { t = 100, n = "Ann", g = "GA", m = "a" },
            { t = 500, n = "Ann", g = "GA", m = "b" },
        }, 300)
        if #far ~= 2 then return false, "window not enforced" end

        -- Same name in a DIFFERENT guild is a different person.
        local twins = G({
            { t = 100, n = "Ann", g = "GA", m = "a" },
            { t = 110, n = "Ann", g = "GB", m = "b" },
        }, 300)
        if #twins ~= 2 then return false, "guild change must break the run" end

        if #G(nil, 300) ~= 0 then return false, "nil must not error" end
        return true
    end)

    GuildOS.SelfTest:Register("alliancechat.decorate", function()
        local out = AllianceChat.Decorate("hello", "Ann", "Guild B")
        if not out:find("[GB]", 1, true) then return false, "guild tag missing" end
        if not out:find("hello", 1, true) then return false, "message lost" end
        if not out:find("|r", 1, true) then return false, "colour never closed" end
        if not AllianceChat.Decorate("hi", "Ann", nil):find("|cff", 1, true) then
            return false, "unknown guild must still render"
        end
        if AllianceChat.Decorate(nil, nil, nil) == nil then return false, "nil must not error" end
        return true
    end)
end

-- /a <text> says <text> to the alliance, like /g does for the guild. A bare /a opens the chat box already
-- reading "/a ", so the next line you type goes to the alliance. "/a open" opens the Alliance tab. The slash
-- line is a key press, so the channel accepts it (the same rule as the panel's Send).
-- Typing "/a " switches the box to the alliance channel the way "/9 " does: the header reads the channel and
-- the rest of the line goes there on Enter. On the hidden channel the slash command frames the line itself,
-- so there the box is left alone. Hooked on each chat window's edit box, which every client version has.
local function switchBox(box)
    local rest = (box:GetText() or ""):match("^/[aA] (.*)$")
    if not rest then return end
    local link = GuildOS.AllianceLink
    if link and link:Active() then return end
    local name = AllianceChat:ChannelName()
    local index = name and GetChannelName and GetChannelName(name)
    if not index or index <= 0 then return end
    box:SetAttribute("chatType", "CHANNEL")
    box:SetAttribute("channelTarget", index)
    box:SetText(rest)
    if ChatEdit_UpdateHeader then ChatEdit_UpdateHeader(box) end
end
local function hookBoxes()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local box = _G["ChatFrame" .. i .. "EditBox"]
        if box and not box._outlawAlliance then
            box._outlawAlliance = true
            box:HookScript("OnTextChanged", function(self) pcall(switchBox, self) end)
            -- Pressing Enter on the Alliance tab opens the box already reading "/a ".
            box:HookScript("OnShow", function(self)
                pcall(function()
                    local tab = AllianceChat:TabFrame()
                    if tab and self.chatFrame == tab and (self:GetText() or "") == "" then
                        self:SetText("/a ")
                    end
                end)
            end)
        end
    end
end
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function()
        hookBoxes()
        if C_Timer and C_Timer.After then C_Timer.After(2, hookBoxes) end
    end)
end

SLASH_OUTLAWOSALLIANCE1 = "/a"
SlashCmdList.OUTLAWOSALLIANCE = function(msg)
    msg = strtrim(msg or "")
    if msg == "" then
        -- Like typing /9: the box opens set to the channel. On the hidden channel the line must be framed
        -- by us, so the box keeps "/a " and the slash sends it.
        local link = GuildOS.AllianceLink
        local name = GuildOS.AllianceChat and GuildOS.AllianceChat:ChannelName()
        local index = name and GetChannelName and GetChannelName(name)
        local text = (index and index > 0 and not (link and link:Active())) and ("/" .. index .. " ") or "/a "
        -- The game closes the chat box right after a slash command runs, which would shut the box we open
        -- here; so it opens a moment later.
        local function openBox()
            if ChatFrame_OpenChat then
                ChatFrame_OpenChat(text, DEFAULT_CHAT_FRAME)
            end
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, openBox)
        else
            openBox()
        end
        return
    end
    if msg:lower() == "open" then
        if GuildOS.UI and GuildOS.UI.OpenWindow then
            GuildOS.UI:OpenWindow("alliance")
        end
        return
    end
    local AC = GuildOS.AllianceChat
    if not AC then return end
    local ok, why = AC:Send(msg)
    if ok == false and why then
        GuildOS:Print(why)
    end
end
