----------------------------------------------------------------------
-- Guild OS - The alliance, the GreenWall way (issue #348)
--
-- Modelled on GreenWall (AIE-Guild/GreenWall, the base of Greenwall Forever),
-- because it works without anybody in particular being online:
--
--   * ONE CODE, THE SAME IN EVERY GUILD of the alliance:
--
--         GOS=TAG:key:Guilda A;Guilda B;Guilda C
--
--     An officer of each guild pastes it once in Alliance > Setup. It is NOT
--     sent between guilds: nobody has to be an ambassador. GreenWall keeps it
--     in the guild info; here it is the addon's own data (db.allianceLink),
--     handed to the guild over the GUILD channel (SyncService "allylink"):
--     an officer's "set" reaches whoever is online, and anybody who logs in
--     asks ("ask") and is answered by any guildmate that holds it ("have").
--     The newest revision wins, and a removal is kept as one, so an old copy
--     never brings the alliance back. Only an officer authors it: "set" is an
--     officer write, and a relayed copy counts only when the officer it names
--     is an officer on the roster.
--
--   * ONE HIDDEN CHANNEL WITH A PASSWORD ("GOSA" .. TAG, the key). Every
--     member joins it and it is taken out of every chat frame.
--
--   * EVERY MEMBER CARRIES THEIR OWN WORDS. When the player presses Enter on
--     a line of /g, their own client says it on the channel too, inside the
--     same key press (Compat.HookChatSend), which is the only moment the game
--     lets an addon say anything on a channel. No bridge, no whisper, no
--     route: whoever is online hears whoever is online.
--
--   * WHO RECEIVES IT DRAWS IT AS /g. The line goes through the chat frame's
--     own handler as CHAT_MSG_GUILD (Compat.ReplayChatEvent): same colour,
--     same timestamp, same name link and class colour, the speaker's guild as
--     a tag in front.
--
-- On the channel a line is "<kind><code> <text>": kind G for /g, A for the
-- alliance room (Modules/AllianceChat.lua), code the speaker's guild
-- (Code). The speaker is the channel's sender, which nobody can forge.
--
-- The data the alliance shares (rosters, calendars, crafters) still goes by
-- whisper, timers cannot speak on a channel. With this configuration it is
-- trusted by a proof only who read the key can make (Proof), never by a list
-- of names (Modules/Alliance.lua).
--
-- HONEST LIMITS, the same as GreenWall's: who does not run Guild OS does not
-- see the other guilds; the key is readable by every member of every guild in
-- it; a line sent by a macro does not cross, since no key was pressed.
----------------------------------------------------------------------
local Link = {}
GuildOS.AllianceLink = Link
local L = GuildOS.L

Link.DIRECTIVE  = "GOS="
Link.MAX_GUILDS = 16
Link.KEY_LEN    = 10
Link.MAX_LINE   = 255     -- what the game sends in one line of chat
Link.ASK_DELAY  = 12      -- seconds after login before asking the guild for the code
Link.ANSWER_MAX = 4       -- seconds a holder waits before answering, so one answers, not all

Link.stats = { sent = 0, heard = 0, shown = 0, dropped = 0 }

-- The last few lines seen on an alliance-looking channel and what became of each, newest last. Kept for
-- /outlawos ally gchat, so "I never saw his message" can be answered from the game, not guessed.
Link.recent = {}
function Link:_Note(author, msg, fate)
    local list = self.recent
    local who = tostring(author or "?"):match("^[^-]+") or "?"
    list[#list + 1] = string.format("%s  %s: %s  ->  %s", date and date("%H:%M:%S") or "", who,
        tostring(msg or ""):sub(1, 24), fate)
    while #list > 8 do table.remove(list, 1) end
end

local function shortName(name)
    local s = tostring(name or "")
    return (Ambiguate and Ambiguate(s, "short")) or s
end

local function trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

----------------------------------------------------------------------
-- Pure. Pinned by tools/alliance-link.lua
----------------------------------------------------------------------

-- A guild's three-character code on the channel. Every client computes the
-- same one from the name (Alliance.Hash is part of the protocol).
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
function Link.Code(guildName)
    local n = GuildOS.Alliance.Hash(tostring(guildName or "")) % 46656
    local out = ""
    for _ = 1, 3 do
        local d = n % 36
        out = B36:sub(d + 1, d + 1) .. out
        n = (n - d) / 36
    end
    return out
end

-- The configuration in a text, or nil. Only the first GOS= line
-- counts. A configuration with a repeated code (two names hashing alike) is
-- refused whole: the lines of one would show under the other.
function Link.Parse(text)
    if type(text) ~= "string" then
        return nil
    end
    for line in (text .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
        local tag, key, list = line:match("^%s*GOS=([%w]+):([%w]+):(.+)$")
        if tag then
            tag = GuildOS.Alliance.NormalizeTag(tag)
            if tag == "" or #key < 4 then
                return nil
            end
            local guilds, codes, order = {}, {}, {}
            for name in (list .. ";"):gmatch("([^;]*);") do
                name = trim(name)
                if name ~= "" and not guilds[name] and #order < Link.MAX_GUILDS then
                    local code = Link.Code(name)
                    if codes[code] then
                        return nil
                    end
                    guilds[name], codes[code] = code, name
                    order[#order + 1] = name
                end
            end
            if #order < 2 then
                return nil
            end
            return { tag = tag, key = key, guilds = guilds, codes = codes, order = order, line = trim(line) }
        end
    end
    return nil
end

-- The line for a configuration.
function Link.Build(tag, key, guilds)
    return Link.DIRECTIVE .. GuildOS.Alliance.NormalizeTag(tag) .. ":" .. tostring(key) .. ":"
        .. table.concat(guilds, ";")
end

function Link.NewKey()
    local out = {}
    for i = 1, Link.KEY_LEN do
        local d = math.random(1, 62)
        out[i] = ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"):sub(d, d)
    end
    return table.concat(out)
end

-- What only who read the key can say about `name`. Carried by the data ops.
function Link.Proof(key, name)
    return string.format("%08x", GuildOS.Alliance.Hash(tostring(key) .. "\0" .. shortName(name):lower()))
end

-- Checks what the Setup screen is about to save. Pure. `guilds` is a list of names; returns
-- { ok, errors, warnings, line, len, names, tag }. A line that fails is never offered to Save.
function Link.Validate(tag, key, guilds, myGuild)
    local res = { errors = {}, warnings = {}, names = {} }
    local function bad(t) res.errors[#res.errors + 1] = t end
    tag = GuildOS.Alliance.NormalizeTag(tag)
    res.tag = tag
    if tag == "" then bad("Give the alliance a tag: letters and numbers only.") end
    key = tostring(key or "")
    if #key < 4 then bad("The key is missing. Press Generate key.") end
    local seen, codes = {}, {}
    for _, raw in ipairs(guilds or {}) do
        local name = trim(raw)
        if name ~= "" and not seen[name] then
            if name:find("[;|]") then
                bad("A guild name cannot contain ; or |  (" .. name .. ").")
            else
                seen[name] = true
                res.names[#res.names + 1] = name
            end
        end
    end
    local n = #res.names
    if n > Link.MAX_GUILDS then bad("At most " .. Link.MAX_GUILDS .. " guilds.") end
    if n < 2 then bad("Name at least two guilds, this one included.") end
    if myGuild and myGuild ~= "" and not seen[myGuild] then
        bad("The code must name this guild (" .. myGuild .. ").")
    end
    for _, name in ipairs(res.names) do
        local code = Link.Code(name)
        if codes[code] then
            bad(name .. " and " .. codes[code] .. " come out with the same short code. Rename one, or the chat lines would mix.")
        end
        codes[code] = name
        -- Case and stray spaces are the usual way a guild fails to match.
        if myGuild and name ~= myGuild and name:lower() == myGuild:lower() then
            res.warnings[#res.warnings + 1] = name .. " differs from " .. myGuild .. " only in capitals: names must match exactly."
        end
    end
    if #res.errors == 0 or (tag ~= "" and #key >= 4) then
        res.line = Link.Build(tag, key, res.names)
        res.len = #res.line
        if res.len > Link.MAX_LINE then
            bad("The line is " .. res.len .. " characters; the game sends " .. Link.MAX_LINE .. " at most. Use fewer or shorter names.")
        elseif res.len > Link.MAX_LINE - 40 then
            res.warnings[#res.warnings + 1] = "The line is " .. res.len .. " of " .. Link.MAX_LINE .. " characters: close to the limit."
        end
    end
    res.ok = #res.errors == 0
    return res
end

-- Pure. What changes from the guild list `old` (or nil) to `new`: { added = {}, removed = {} }.
function Link.Diff(old, new)
    local o, n, out = {}, {}, { added = {}, removed = {} }
    for _, g in ipairs(old or {}) do o[g] = true end
    for _, g in ipairs(new or {}) do n[g] = true end
    for _, g in ipairs(new or {}) do if not o[g] then out.added[#out.added + 1] = g end end
    for _, g in ipairs(old or {}) do if not n[g] then out.removed[#out.removed + 1] = g end end
    return out
end

-- The key as the screen shows it: hidden until revealed.
function Link.MaskKey(key, reveal)
    key = tostring(key or "")
    if reveal or key == "" then return key end
    return string.rep("\226\128\162", math.min(#key, 10))
end

-- A line on the channel: kind, guild code, text.
function Link.Encode(kind, code, text)
    return GuildOS:CutBytes(kind .. code .. " " .. tostring(text or ""), Link.MAX_LINE)
end

function Link.Decode(msg)
    if type(msg) ~= "string" then
        return nil
    end
    local kind, code, text = msg:match("^([GA])(%w%w%w) (.+)$")
    return kind, code, text
end

----------------------------------------------------------------------
-- The configuration in force
----------------------------------------------------------------------
-- What this guild holds: { line, rev, by }. `line` nil is a removal, kept
-- with its revision.
function Link:Store()
    GuildOS.db.allianceLink = GuildOS.db.allianceLink or { rev = 0 }
    return GuildOS.db.allianceLink
end

-- The last few codes this guild held, newest first: { line, rev, by, at }.
function Link:History()
    local st = self:Store()
    st.history = st.history or {}
    return st.history
end

function Link:_Remember(held)
    if not held or not held.line then return end
    local h = self:History()
    for i = #h, 1, -1 do if h[i].line == held.line then table.remove(h, i) end end
    table.insert(h, 1, { line = held.line, rev = held.rev, by = held.by, at = (GetServerTime and GetServerTime()) or time() })
    while #h > 5 do table.remove(h) end
end

-- Who may save a code: the guild's officers, or only the guild master when the master has said so.
function Link:SaveMode()
    return self:Store().mode == "gm" and "gm" or "officer"
end

local function iAmGuildMaster()
    if not IsInGuild or not IsInGuild() then return false end
    local _, _, rankIndex = GetGuildInfo("player")
    return rankIndex == 0
end
Link.IAmGuildMaster = iAmGuildMaster

function Link:CanSave()
    if not GuildOS:IsOfficer() then return false, L["Only officers can do that."] end
    if self:SaveMode() == "gm" and not iAmGuildMaster() then
        return false, "Only the guild master can change the alliance code here."
    end
    return true
end

function Link:SetSaveMode(mode)
    if not iAmGuildMaster() then return false, "Only the guild master can choose who may save the code." end
    local held = self:Store()
    local rev = math.max(GetServerTime(), (tonumber(held.rev) or 0) + 1)
    held.mode, held.rev = (mode == "gm") and "gm" or nil, rev
    held.by = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("allylink", "set", { line = held.line, rev = rev, by = held.by, mode = held.mode }, { priority = "ALERT" })
    end
    return true
end

function Link:Config()
    local line = GuildOS.db and GuildOS.db.allianceLink and GuildOS.db.allianceLink.line
    if line ~= self._text then
        self._text = line
        self._config = line and Link.Parse(line) or nil
    end
    return self._config
end

-- A readable name for the pact's page: a known one, else the name an earlier invite-built pact with the same tag
-- carried, else the tag itself.
Link.DISPLAY_NAMES = { FKP = "Free Kingdoms Pact" }
function Link.DisplayName(tag)
    if Link.DISPLAY_NAMES[tag] then return Link.DISPLAY_NAMES[tag] end
    local old = GuildOS.db and GuildOS.db.alliance
    if type(old) == "table" and old.tag == tag and type(old.name) == "string" and old.name ~= "" then
        return old.name
    end
    return tag
end

-- The pact the rest of the alliance reads (Alliance:Get), or nil: only while
-- the guild holds a code that names this guild.
function Link:Pact()
    local cfg = self:Config()
    local mine = GuildOS.Alliance:MyGuildName()
    if not cfg or not mine or not cfg.guilds[mine] then
        return nil
    end
    local p = self._pact
    if not p or p.line ~= cfg.line then
        GuildOS.db.allianceLinkBlocked = GuildOS.db.allianceLinkBlocked or {}
        local guilds = {}
        for _, name in ipairs(cfg.order) do
            guilds[name] = { ambassadors = {}, joinedAt = 0 }
        end
        p = {
            source = "link", line = cfg.line,
            tag = cfg.tag, name = Link.DisplayName(cfg.tag), owner = cfg.order[1], revision = 0,
            guilds = guilds, key = cfg.key,
        }
        self._pact = p
    end
    p.blocked = GuildOS.db.allianceLinkBlocked
    return p
end

function Link:Active()
    return self:Pact() ~= nil
end

-- The channel's name is what the player sees in front of the chat box ("[1. FreeKingdomsPact]:"). A pact
-- may carry a readable name; anything else keeps the old "GOSA<TAG>". No spaces: the game's channel names
-- do not reliably take them.
Link.CHANNEL_NAMES = { FKP = "FreeKingdomsPact" }

function Link:LegacyChannelName()
    local cfg = self:Pact() and self:Config()
    return cfg and ("GOSA" .. cfg.tag) or nil
end

function Link:ChannelName()
    local cfg = self:Pact() and self:Config()
    return cfg and (Link.CHANNEL_NAMES[cfg.tag] or ("GOSA" .. cfg.tag)) or nil
end

function Link:ChannelIndex()
    local name = self:ChannelName()
    local id = name and GetChannelName and GetChannelName(name)
    return (id and id > 0) and id or nil
end

----------------------------------------------------------------------
-- Joining. Idempotent; AllianceChat's watchdog calls it.
----------------------------------------------------------------------
function Link:EnsureJoined()
    local name = self:ChannelName()
    if not name then
        return false
    end
    if not self:ChannelIndex() then
        GuildOS.Compat.JoinPrivateChannel(name, self:Config().key)
    end
    local ok = self:ChannelIndex() ~= nil
    if ok then
        GuildOS.Compat.RemoveChannelFromFrames(name)
    end
    -- The old pact's public channel (GOS<TAG>) is the client's saved channel:
    -- with the line in force nothing reads it, so it is left once.
    local legacy = GuildOS.db and GuildOS.db.alliance
    local old = legacy and GuildOS.Alliance.ChannelName(legacy.tag)
    local mid = self:LegacyChannelName()
    if mid and mid:lower() ~= name:lower() and GetChannelName and (GetChannelName(mid) or 0) > 0
        and LeaveChannelByName then
        LeaveChannelByName(mid)
    end
    if old and old:lower() ~= name:lower() and GetChannelName and (GetChannelName(old) or 0) > 0
        and LeaveChannelByName then
        LeaveChannelByName(old)
    end
    return ok
end

----------------------------------------------------------------------
-- Out: only ever inside the player's key press
----------------------------------------------------------------------
function Link:Say(kind, text)
    local pact = self:Pact()
    local index = self:ChannelIndex()
    local mine = GuildOS.Alliance:MyGuildName()
    if not pact or not index or not mine then
        return false
    end
    local ok = GuildOS.Compat.SendChannelMessage(Link.Encode(kind, Link.Code(mine), text), index)
    if ok then
        self.stats.sent = self.stats.sent + 1
    end
    return ok
end

-- A line of /g the player just sent. Officer chat and the guild's other
-- channels never come here.
function Link:OnPlayerChat(chatType, text)
    -- Our /g goes to the allied guilds only when an officer has chosen to share it (1.51.26: off by default).
    if chatType == "GUILD" and self:SharesGuildChat() then
        self:Say("G", text)
    end
end

-- Whether this guild shares its /g with the alliance: a guild choice, kept with the alliance code and sent to
-- the guild with it, so every member's client agrees.
function Link:SharesGuildChat()
    return self:Store().gshare == true
end

-- The guild's emblem on the Alliance page (an index into the page's list; 0 is the Outlaw emblem). Kept and sent
-- like the /g choice, so whichever member's client answers the other guilds sends the same one.
function Link:Emblem() return tonumber(self:Store().emblem) or 0 end
function Link:SetEmblem(i)
    if not GuildOS:IsOfficer() then return false, L["Only officers can do that."] end
    local held = self:Store()
    local rev = math.max(GetServerTime(), (tonumber(held.rev) or 0) + 1)
    held.emblem, held.rev = (tonumber(i) or 0) > 0 and tonumber(i) or nil, rev
    held.by = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("allylink", "set", { line = held.line, rev = rev, by = held.by, mode = held.mode, gshare = held.gshare or false, emblem = held.emblem or 0 }, { priority = "ALERT" })
    end
    return true
end

function Link:SetGuildChatShare(on)
    if not GuildOS:IsOfficer() then return false, L["Only officers can do that."] end
    local held = self:Store()
    local rev = math.max(GetServerTime(), (tonumber(held.rev) or 0) + 1)
    held.gshare, held.rev = on and true or nil, rev
    held.by = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("allylink", "set", { line = held.line, rev = rev, by = held.by, mode = held.mode, gshare = held.gshare or false, emblem = held.emblem or 0 }, { priority = "ALERT" })
    end
    return true
end

----------------------------------------------------------------------
-- In
----------------------------------------------------------------------
-- The allied guild a channel line came from, or nil. `author` is the
-- channel's sender.
function Link:GuildOfLine(code, author, kind)
    local pact = self:Pact()
    local cfg = pact and self:Config()
    local guild = cfg and cfg.codes[code]
    -- Our own guild's /g needs no relay (guildmates hear it), but the alliance room is the one place
    -- our own guild talks with the others, so its lines from our own guild count.
    local own = guild and guild == GuildOS.Alliance:MyGuildName()
    if not guild or (own and kind ~= "A") or pact.blocked[guild] then
        return nil
    end
    -- Somebody the synced rosters place in another guild is not believed.
    local sync = GuildOS.AllianceSync
    local hit = sync and sync.MemberIndex and sync:MemberIndex()[shortName(author):lower()]
    if hit and hit.guild ~= guild then
        return nil
    end
    return guild
end

function Link:_OnChannel(msg, author, lang, _, target, flags, _, _, chanBaseName,
                         _, lineID, guid)
    local name = self:ChannelName()
    if not name or type(chanBaseName) ~= "string" or chanBaseName:lower() ~= name:lower() then
        -- A line on some other channel that looks like the alliance's: noted, so a guild talking on a different
        -- channel than ours shows up.
        local lower = type(chanBaseName) == "string" and chanBaseName:lower() or ""
        if lower:find("kingdom", 1, true) or lower:find("^gos") then
            self:_Note(author, msg, "other channel " .. chanBaseName)
        end
        return
    end
    if GuildOS.Compat.IsSecret(msg, author) or not msg or not author then
        self:_Note("?", "", "dropped: the game hid the line (combat or instance lockdown)")
        return
    end
    if shortName(author):lower() == (GuildOS.Compat.PlayerName() or ""):lower() then
        return
    end
    local kind, code, text = Link.Decode(msg)
    -- Our own guild's /g relayed by a guildmate: nothing to show (guildmates hear it themselves), and not a
    -- dropped line worth noting.
    if kind == "G" then
        local cfg0 = self:Config()
        if cfg0 and cfg0.codes[code] == GuildOS.Alliance:MyGuildName() then return end
    end
    self.stats.heard = self.stats.heard + 1
    self:_Note(author, msg, "arrived on " .. tostring(chanBaseName))
    local guild = kind and self:GuildOfLine(code, author, kind)
    if not guild and type(msg) == "string" and msg ~= "" then
        -- A plain line: from a guild that joined by invitation and has not taken the code. Believed only for a
        -- speaker the pact places (an ambassador of the pact that guild kept, or a name on a synced roster),
        -- in a guild the code names, and shown as alliance chat only.
        local chat = GuildOS.AllianceChat
        local who = chat and chat.Who and chat.Who(author)
        local cfg = self:Config()
        local pact = self:Pact()
        if who and cfg and cfg.guilds[who] and who ~= GuildOS.Alliance:MyGuildName()
            and not (pact and pact.blocked and pact.blocked[who]) then
            kind, code, text, guild = "A", Link.Code(who), msg, who
        end
    end
    if kind then self:_Heard(code, guild, author) end
    if not guild then
        self.stats.dropped = self.stats.dropped + 1
        local who = GuildOS.AllianceChat and GuildOS.AllianceChat.Who and GuildOS.AllianceChat.Who(author)
        local why = "dropped: speaker not placed in a guild of the code"
        if who and who == GuildOS.Alliance:MyGuildName() then why = "dropped: placed in OUR guild" end
        if who and who ~= GuildOS.Alliance:MyGuildName() then why = "dropped: " .. who .. " is not named by the code" end
        self:_Note(author, msg, why)
        return
    end
    if kind == "A" and GuildOS.AllianceChat and GuildOS.AllianceChat.ChannelArrived then
        GuildOS.AllianceChat:ChannelArrived(author, text)
    end
    if GuildOS.Compat.IsIgnored(author) then
        self:_Note(author, msg, "dropped: on your ignore list")
        return
    end
    local chat = GuildOS.AllianceChat
    if chat and chat:HiddenSet()[chat.HiddenKey(shortName(author), text)] then
        self:_Note(author, msg, "dropped: hidden by an officer")
        return
    end
    if kind == "A" then
        if chat and chat.Seen and chat:Seen(author, text) then
            self:_Note(author, msg, "channel copy of a line already shown by whisper relay")
            return
        end
        if chat then
            chat:PushLine(shortName(author), guild, text)
            chat:ShowInTab(author, guild, text)
        end
        self:_Note(author, msg, "shown as alliance chat (" .. tostring(guild) .. ")")
        return
    end
    if chat and not chat:Prefs().guildBridge then
        self:_Note(author, msg, "allied /g, not shown (Allied /g is hidden)")
        return
    end
    self.stats.shown = self.stats.shown + 1
    local tagged = "|cff" .. GuildOS.Alliance.GuildColorHex(guild) .. "[" .. guild .. "]|r " .. text
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f and GuildOS.Compat.ChatFrameShows(f, "GUILD") then
            if not GuildOS.Compat.ReplayChatEvent(f, "CHAT_MSG_GUILD", tagged, author, lang, "", target, flags,
                                                  0, 0, "", 0, lineID, guid) and f.AddMessage then
                f:AddMessage(Link.FormatPlain(guild, author, text))
            end
        end
    end
    if GuildOS.GuildChat and GuildOS.GuildChat.AddAllied then
        local class
        if guid and GetPlayerInfoByGUID and not GuildOS.Compat.IsSecret(guid) then
            local _, c = GetPlayerInfoByGUID(guid)
            if not GuildOS.Compat.IsSecret(c) then class = c end
        end
        GuildOS.GuildChat:AddAllied(guild, { n = author, m = text, c = class })
    end
end

-- Where a frame has no handler to replay through: the line as /g reads.
function Link.FormatPlain(guild, author, text)
    local tag = "|cff" .. GuildOS.Alliance.GuildColorHex(guild) .. "[" .. guild .. "]|r"
    local who = tag .. " |Hplayer:" .. author .. "|h[" .. shortName(author) .. "]|h"
    local head = (type(CHAT_GUILD_GET) == "string" and CHAT_GUILD_GET:find("%s", 1, true))
        and CHAT_GUILD_GET:format(who) or ("[" .. L["Guild"] .. "] " .. who .. ": ")
    return head .. text
end

-- The channel's raw lines and its join/leave notices never print: the
-- channel is the addon's wire, not a room.
function Link:_Filter(chanBaseName)
    local name = self:ChannelName()
    return name ~= nil and type(chanBaseName) == "string" and chanBaseName:lower() == name:lower()
end

----------------------------------------------------------------------
-- The code, kept by the guild
----------------------------------------------------------------------
-- Pure. Does an incoming copy replace what is held? Only a newer revision.
function Link.Newer(held, rev)
    return (tonumber(rev) or 0) > (tonumber(held and held.rev) or 0)
end

function Link:_Changed()
    self._pact = nil
    if self:Pact() then
        self:EnsureJoined()
    end
    if GuildOS.AllianceChat then GuildOS.AllianceChat:_Notify() end
end

-- An officer saves `line` for the guild (nil turns the alliance off). A
-- button click; the guild gets it at once over GUILD.
function Link:SetCode(line)
    local can, why = self:CanSave()
    if not can then
        return false, why
    end
    if line then
        line = trim(line)
        local cfg = Link.Parse(line)
        local mine = GuildOS.Alliance:MyGuildName()
        if not cfg then
            return false, L["That is not an alliance code."]
        end
        if not mine or not cfg.guilds[mine] then
            return false, L["The code does not name this guild."]
        end
        line = cfg.line
    end
    local held = self:Store()
    self:_Remember(held)
    local rev = math.max(GetServerTime(), (tonumber(held.rev) or 0) + 1)
    local by = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    held.line, held.rev, held.by = line, rev, by
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("allylink", "set", { line = line, rev = rev, by = by, mode = held.mode, gshare = held.gshare or false, emblem = held.emblem or 0 }, { priority = "ALERT" })
    end
    self:_Changed()
    return true
end

-- A copy from the guild. `trusted` is an officer's own "set"; a relayed
-- "have" counts only when the officer it names is one on the roster.
function Link:_Take(d, sender, trusted)
    if type(d) ~= "table" or not Link.Newer(self:Store(), d.rev) then
        return false
    end
    local by = type(d.by) == "string" and d.by or nil
    if trusted then
        by = by or sender
    elseif not by or not GuildOS:IsOfficerByName(by) then
        return false
    end
    local line = type(d.line) == "string" and d.line or nil
    local mine = GuildOS.Alliance:MyGuildName()
    local cfg = line and Link.Parse(line)
    if line and (not cfg or not mine or not cfg.guilds[mine]) then
        return false
    end
    local held = self:Store()
    -- When the master has kept saving to themselves, a copy is believed only if the master saved it.
    if held.mode == "gm" and not GuildOS:HasRankUpToByName(by, 0) then return false end
    if held.line ~= (cfg and cfg.line or nil) then self:_Remember(held) end
    held.line, held.rev, held.by = cfg and cfg.line or nil, tonumber(d.rev), by
    if d.mode ~= nil or d.line == nil then held.mode = (d.mode == "gm") and "gm" or nil end
    if d.gshare ~= nil then held.gshare = (d.gshare == true) or nil end
    if d.emblem ~= nil then held.emblem = (tonumber(d.emblem) or 0) > 0 and tonumber(d.emblem) or nil end
    self:_Changed()
    return true
end

function Link:OnSync(env, sender)
    local d = env and env.data
    if type(d) ~= "table" then return end
    if env.act == "set" then
        self:_Take(d, sender, true)
    elseif env.act == "have" then
        self._answered = (tonumber(d.rev) or 0)
        self:_Take(d, sender, false)
    elseif env.act == "ask" then
        local held = self:Store()
        if not Link.Newer({ rev = d.rev }, held.rev) then
            return   -- nothing newer than what they hold
        end
        -- Wait a moment: whoever answers first saves everybody else the send.
        local want = tonumber(held.rev) or 0
        self._answered = nil
        GuildOS.Compat.After(math.random() * self.ANSWER_MAX, function()
            if (self._answered or -1) >= want then return end
            local now = self:Store()
            GuildOS.SyncService:Publish("allylink", "have", { line = now.line, rev = now.rev, by = now.by, mode = now.mode, gshare = now.gshare or false, emblem = now.emblem or 0 })
        end)
    end
end

-- A player asking for the code now (/outlawos ally rejoin with none in force): asks, then says how it went.
function Link:AskNow()
    self:Ask()
    GuildOS.Compat.After(8, function()
        GuildOS:SafeCall(function()
            if self:Config() then
                if self:Pact() then
                    GuildOS:Print("|cff6fdc6fGot the alliance code from the guild.|r Joining the alliance channel now.")
                else
                    GuildOS:Print("|cffff7a5aA code arrived, but it does not name your guild.|r Ask an officer to check the alliance code.")
                end
            else
                GuildOS:Print("|cffff7a5aNo answer:|r no guildmate with OutlawOS who holds the alliance code answered. One has to be online, "
                    .. "or an officer can paste the code in Alliance > Setup. Try again in a minute.")
            end
        end)
    end)
end

function Link:Ask()
    if GuildOS.SyncService and IsInGuild and IsInGuild() then
        GuildOS.SyncService:Publish("allylink", "ask", { rev = tonumber(self:Store().rev) or 0 })
    end
end

-- What the panel offers: the line in force, or one made from the old pact
-- (tag and guilds kept, a new key), or nil.
function Link:Suggest()
    local cfg = self:Config()
    if cfg then
        return cfg.line
    end
    local legacy = GuildOS.db and GuildOS.db.alliance
    if legacy and legacy.tag and type(legacy.guilds) == "table" then
        local names = {}
        for name in pairs(legacy.guilds) do names[#names + 1] = name end
        table.sort(names)
        return Link.Build(legacy.tag, Link.NewKey(), names)
    end
    return nil
end

function Link:RecentLines()
    return self.recent
end

function Link:StatusLine()
    local s = self.stats
    local h = self.health or {}
    local r = GuildOS.AllianceChat and GuildOS.AllianceChat._relayStats or {}
    return string.format("%s · sent %d · heard %d · shown %d · dropped %d · relayed to %d · channel missed %d · rejoins %d",
        tostring(self:ChannelName() or "-"), s.sent, s.heard, s.shown, s.dropped, r.out or 0, h.missed or 0, h.rejoins or 0)
end

----------------------------------------------------------------------
-- What the Setup screen shows: who is on the channel, which guilds have taken the code, and the actions
----------------------------------------------------------------------
Link.heardNames = {}      -- [code] = { [short] = time }  (this session)
Link.unknownCodes = {}    -- [code] = time: a line from a guild this code does not name

function Link:_Heard(code, guild, author)
    local now = (GetServerTime and GetServerTime()) or time()
    local who = shortName(author):lower()
    self.heardNames[code] = self.heardNames[code] or {}
    self.heardNames[code][who] = now
    if guild then
        local st = self:Store()
        st.heard = st.heard or {}
        st.heard[guild] = now
        -- Remember up to four characters of that guild, newest first: with no ambassador list under the
        -- code, they are who the alliance sync asks first.
        st.heardWho = st.heardWho or {}
        local list = st.heardWho[guild] or {}
        local short = shortName(author)
        for i = #list, 1, -1 do if list[i]:lower() == short:lower() then table.remove(list, i) end end
        table.insert(list, 1, short)
        while #list > 4 do table.remove(list) end
        st.heardWho[guild] = list
    else
        local cfg = self:Config()
        if not (cfg and cfg.codes[code]) then self.unknownCodes[code] = now end
    end
end

-- The channel: its name, whether this client is in it, and how many different people spoke on it lately.
function Link:ChannelState()
    local name = self:ChannelName()
    local out = { name = name, joined = false, people = 0 }
    if not name then return out end
    out.index = self:ChannelIndex()
    out.joined = out.index ~= nil
    local now = (GetServerTime and GetServerTime()) or time()
    for _, set in pairs(self.heardNames) do
        for _, at in pairs(set) do if now - at < 3600 then out.people = out.people + 1 end end
    end
    return out
end

-- A real rejoin: leave and join again. EnsureJoined alone does nothing while the client believes it is in the
-- channel, which is exactly the state a stale membership leaves it in.
function Link:Rejoin()
    if self:ChannelIndex() then return self:HardRejoin("you asked for a rejoin") end
    return self:EnsureJoined()
end

----------------------------------------------------------------------
-- Channel health. A client can sit "in" the channel and still not be sent some members' lines (seen on Forever:
-- two clients' /chatlist of the same channel disagreed). The relay is the test: a line that reached us by
-- relay but never on the channel means the channel is failing us, and after a couple of those we rejoin.
----------------------------------------------------------------------
Link.health = { missed = 0, rejoins = 0, window = 0 }
Link.MISS_LIMIT = 2         -- missed lines within MISS_WINDOW before a rejoin
Link.MISS_WINDOW = 1800
Link.REJOIN_GAP = 1800      -- at most one automatic rejoin per this many seconds

function Link:ChannelMissed(author)
    local h = self.health
    local now = (GetServerTime and GetServerTime()) or time()
    if not h.windowAt or now - h.windowAt > self.MISS_WINDOW then h.windowAt, h.window = now, 0 end
    h.missed, h.window, h.lastMiss = h.missed + 1, h.window + 1, now
    self:_Note(author, "", "relay brought it, the channel never did")
    if h.window >= self.MISS_LIMIT and (not h.lastRejoin or now - h.lastRejoin > self.REJOIN_GAP) then
        self:HardRejoin("lines from other guilds reached you by relay but not on the channel")
    end
end

function Link:HardRejoin(why)
    local name = self:ChannelName()
    if not name or not LeaveChannelByName then return false end
    local h = self.health
    h.rejoins, h.lastRejoin, h.window = h.rejoins + 1, (GetServerTime and GetServerTime()) or time(), 0
    self:_Note(nil, "", "left and rejoined " .. name)
    LeaveChannelByName(name)
    GuildOS.Compat.After(3, function() GuildOS:SafeCall(function() Link:EnsureJoined() end) end)
    local chat = GuildOS.AllianceChat
    if chat and chat.AddSystem then
        chat:AddSystem("Alliance chat: " .. tostring(why or "rejoining") .. ", so OutlawOS left and rejoined " .. name .. ".", "warn")
    end
    return true
end

-- The game's notices about our channel (wrong key, banned, kicked, throttled). The chat filter hides them from
-- the chat window, so without this a refused join was invisible. Kept for /outlawos ally gchat; the ones that
-- stop chat from working are also said in the alliance feed.
Link.NOTICE_WARN = {
    WRONG_PASSWORD = "the game refused the alliance channel's key. Ask an officer to re-save the alliance code",
    BANNED = "you are banned from the alliance channel. Ask its owner to unban you",
    THROTTLED = "the game is throttling the alliance channel, so some lines may not go out",
    INVALID_NAME = "the game refused the alliance channel's name",
}
function Link:_OnNotice(event, kind, target, _, _, _, _, _, _, chanBaseName)
    if not self:_Filter(chanBaseName) then return end
    kind = tostring(kind or "?")
    local me = (GuildOS.Compat.PlayerName() or ""):lower()
    local aboutMe = type(target) == "string" and shortName(target):lower() == me
    self:_Note(target, "", "notice " .. kind)
    local warn = self.NOTICE_WARN[kind]
    if not warn and aboutMe and (kind == "PLAYER_BANNED") then warn = self.NOTICE_WARN.BANNED end
    if not warn and aboutMe and kind == "PLAYER_KICKED" then warn = "you were kicked from the alliance channel; OutlawOS joins it again" end
    if warn then
        self._warned = self._warned or {}
        local now = (GetServerTime and GetServerTime()) or time()
        if (now - (self._warned[kind] or 0)) > 600 then
            self._warned[kind] = now
            local chat = GuildOS.AllianceChat
            if chat and chat.AddSystem then chat:AddSystem("Alliance chat: " .. warn .. ".", "warn") end
            GuildOS:Print("Alliance chat: " .. warn .. ".")
        end
    end
end

-- When this client last heard `name` on the channel (any guild), or nil.
function Link:HeardAt(name)
    local who = shortName(name):lower():match("^[^-]+") or ""
    local best
    for _, set in pairs(self.heardNames) do
        local at = set[who]
        if at and (not best or at > best) then best = at end
    end
    return best
end

-- One row per guild the code names: have its members been heard, is it reachable, is it in this alliance's data.
function Link:Report()
    local cfg = self:Config()
    local out = {}
    if not cfg then return out end
    local ally = GuildOS.Alliance
    local mine = ally and ally:MyGuildName()
    local sync = GuildOS.AllianceSync
    local store = (GuildOS.db and GuildOS.db.allianceData) or {}
    local heard = (GuildOS.db and GuildOS.db.allianceLink and GuildOS.db.allianceLink.heard) or {}
    local now = (GetServerTime and GetServerTime()) or time()
    for _, name in ipairs(cfg.order) do
        local row = { name = name, mine = (name == mine), code = cfg.guilds[name] }
        row.chatAt = heard[name]
        local seen = sync and sync.seen and sync.seen[name]
        row.syncAt = seen and math.max(seen.headIn or 0, seen.pushIn or 0) or nil
        if row.syncAt == 0 then row.syncAt = nil end
        local roster = store[name] and store[name].roster
        row.dataAt = roster and roster.ts or nil
        row.online = (ally and not row.mine and ally.SeenCount) and ally:SeenCount(name) or 0
        -- A guild is "in" when something from it reached us: a line, a sync, or data from the last 3 days.
        local last = math.max(row.chatAt or 0, row.syncAt or 0, row.dataAt or 0)
        row.last = last > 0 and last or nil
        row.state = row.mine and "mine" or ((row.last and now - row.last < 3 * 86400) and "ok" or (row.last and "stale" or "never"))
        out[#out + 1] = row
    end
    return out
end

-- A guild whose lines reached the channel with a code this alliance code does not name.
function Link:Strangers()
    local n = 0
    local now = (GetServerTime and GetServerTime()) or time()
    for _, at in pairs(self.unknownCodes) do if now - at < 86400 then n = n + 1 end end
    return n
end

-- Names the addon has already met: guilds in the mesh, in the data it holds, in the pact, in applications.
function Link:KnownGuilds()
    local set = {}
    local function add(n) if type(n) == "string" and n ~= "" then set[n] = true end end
    local ally = GuildOS.Alliance
    add(ally and ally:MyGuildName())
    local pact = ally and ally:Get()
    for g in pairs((pact and pact.guilds) or {}) do add(g) end
    for g in pairs((GuildOS.db and GuildOS.db.allianceData) or {}) do add(g) end
    local cfg = self:Config()
    for _, g in ipairs((cfg and cfg.order) or {}) do add(g) end
    local net, mesh = _G.ChehulNet, GuildOS.Mesh
    if net and net.Peers and mesh and mesh.GetPeerGuild then
        for short in pairs(net:Peers()) do add(mesh:GetPeerGuild(short)) end
    end
    for _, r in ipairs((GuildOS.db and GuildOS.db.allianceJoinReqs) or {}) do add(r.guild) end
    local JR = GuildOS.JoinRequests
    if JR and JR.List then
        for _, r in ipairs(JR:List("alliance")) do
            add(type(r.note) == "string" and r.note:match("^Guild:%s*(.+)$") or nil)
        end
    end
    local out = {}
    for g in pairs(set) do out[#out + 1] = g end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

-- Whether a guild name has been seen anywhere live (mesh peer, data, an application), for the "never seen" flag.
function Link:GuildSeen(name)
    local set = {}
    for _, g in ipairs(self:KnownGuilds()) do set[g] = true end
    return set[name] == true
end

-- Save a list of guilds as the code, keeping this alliance's tag and key. Returns ok, err, line.
function Link:SaveGuilds(tag, key, names)
    local mine = GuildOS.Alliance:MyGuildName()
    local v = Link.Validate(tag, key, names, mine)
    if not v.ok then return false, v.errors[1] end
    local ok, err = self:SetCode(v.line)
    return ok, err, v.line
end

-- Add one guild to the code in force (the guild's application was accepted), same tag and key.
function Link:AddGuild(name)
    local cfg = self:Config()
    if not cfg then return false, "No alliance code is saved yet." end
    for _, g in ipairs(cfg.order) do if g == name then return true, nil, cfg.line end end
    local names = {}
    for _, g in ipairs(cfg.order) do names[#names + 1] = g end
    names[#names + 1] = name
    return self:SaveGuilds(cfg.tag, cfg.key, names)
end

-- The same alliance on a fresh key. Whoever is not given the new line stops hearing the alliance.
function Link:RotateKey()
    local cfg = self:Config()
    if not cfg then return false, "No alliance code is saved yet." end
    return self:SaveGuilds(cfg.tag, Link.NewKey(), cfg.order)
end

-- Put an earlier code back (as a new save, so the guild takes it as the newest).
function Link:Restore(i)
    local h = self:History()[i]
    if not h then return false, "That entry is gone." end
    return self:SetCode(h.line)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function Link:Initialize()
    GuildOS.Compat.HookChatSend(function(chatType, text)
        GuildOS:SafeCall(function() Link:OnPlayerChat(chatType, text) end)
    end)
    local function hide(_, _, _, _, _, _, _, _, _, _, chanBaseName)
        return Link:_Filter(chanBaseName)
    end
    for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE",
                              "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER" }) do
        GuildOS.Compat.AddChatFilter(event, hide)
    end
    local f = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(f, "CHAT_MSG_CHANNEL")
    GuildOS.Compat.RegisterEvent(f, "PLAYER_ENTERING_WORLD")
    GuildOS.Compat.RegisterEvent(f, "CHAT_MSG_CHANNEL_NOTICE")
    GuildOS.Compat.RegisterEvent(f, "CHAT_MSG_CHANNEL_NOTICE_USER")
    f:SetScript("OnEvent", function(_, event, ...)
        if event == "CHAT_MSG_CHANNEL" then
            local args = { ... }
            GuildOS:SafeCall(function() Link:_OnChannel(unpack(args, 1, 12)) end)
        elseif event == "CHAT_MSG_CHANNEL_NOTICE" or event == "CHAT_MSG_CHANNEL_NOTICE_USER" then
            local args = { ... }
            GuildOS:SafeCall(function() Link:_OnNotice(event, unpack(args, 1, 9)) end)
        elseif event ~= "PLAYER_ENTERING_WORLD" then
            return
        elseif not Link._asked then
            -- Once a session: whatever the guild has newer than ours (a code saved
            -- while we were away, or ours lost with a reinstall) comes now.
            Link._asked = true
            GuildOS.Compat.After(Link.ASK_DELAY, function() GuildOS:SafeCall(function() Link:Ask() end) end)
            -- 1.51.47: the one ask can be lost (the guild channel was not ready, nobody holding the code was online yet),
            -- and the player then sat with no alliance until their next login. While no code is held it asks again,
            -- a few times, further and further apart; it stops for good once a code is in force.
            for _, wait in ipairs({ 45, 120, 300, 600 }) do
                GuildOS.Compat.After(Link.ASK_DELAY + wait, function()
                    GuildOS:SafeCall(function() if not Link:Config() then Link:Ask() end end)
                end)
            end
        end
    end)
    if GuildOS.SyncService then
        GuildOS.SyncService:On("allylink", function(env, sender) Link:OnSync(env, sender) end)
    end
end
