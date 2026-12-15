----------------------------------------------------------------------
-- Guild OS - Recruitment System
-- Automatic recruitment messages + right-click guild invite
-- Only officers (rank index <= 1) or configurable rank can use this
----------------------------------------------------------------------
local Recruitment = {}
GuildOS.Recruitment = Recruitment
local L = GuildOS.L

-- EKO patch: who runs recruiting. Officers, and the Recruiter role, which EKO names Herald in game
-- (EKO.ROLE_RANK). On a client without the EKO patch there is no Herald, so only officers.
local function recruiterRankName()
    local ekoRanks = GuildOS.EKO and GuildOS.EKO.ROLE_RANK
    return ekoRanks and ekoRanks["Recruiter"] or nil
end

-- The role an officer marked a member with ("Recruiter", "Event Organizer"), from the officers' shared
-- record (kind "roles", name -> role). Only officers can write it and only officers' copies are accepted,
-- so a member cannot mark themselves.
function GuildOS:AssignedRole(name)
    local E = self.EKO
    local db = E and E.DB and E:DB()
    local rec = db and db.shared and db.shared.roles
    local map = rec and rec.data
    if type(map) ~= "table" or type(name) ~= "string" then return nil end
    return map[(name:match("^([^%-]+)") or name):lower()]
end

-- The rank a member is shown with. A Herald shows their role instead: Mentor whenever they are marked Mentor
-- (over any other mark), else Recruiter or Event Organizer (an officer's mark, then the leaders list; a Herald
-- with neither counts as an Event Organizer). Every other rank shows as it is.
function GuildOS:ShownRank(name, rank)
    if type(rank) ~= "string" or rank:lower() ~= "herald" or type(name) ~= "string" then return rank end
    local short = name:match("^([^%-]+)") or name
    local a = self:AssignedRole(short)
    if a == "Mentor" or (self.Mentorship and self.Mentorship.IsMentor and self.Mentorship:IsMentor(short)) then return "Mentor" end
    if a == "Recruiter" or a == "Event Organizer" then return a end
    for _, l in ipairs((self.EKO and self.EKO.LEADERS) or {}) do
        if l.name == short and (l.role == "Recruiter" or l.role == "Event Organizer" or l.role == "Mentor") then return l.role end
    end
    if self.IsRecruiterPlayer and self:IsRecruiterPlayer(short) then return "Recruiter" end
    return "Event Organizer"
end

-- True when this character, or any character linked to it as the same player, is marked Recruiter (an officer's
-- mark, or the leaders list). The Herald rank is not used: it is also the Event Organizer's rank.
function GuildOS:IsRecruiterPlayer(name)
    if type(name) ~= "string" then return false end
    local function marked(n)
        local short = (n:match("^([^%-]+)") or n)
        if self:AssignedRole(short) == "Recruiter" then return true end
        for _, l in ipairs((self.EKO and self.EKO.LEADERS) or {}) do
            if l.role == "Recruiter" and l.name == short then return true end
        end
        return false
    end
    if marked(name) then return true end
    local ok, group = pcall(function()
        local key = self:KeyOfRosterName(name)
        return key and self:GetLinkedChars(key)
    end)
    if ok and type(group) == "table" then
        for _, k in ipairs(group) do
            if marked(k) then return true end
        end
    end
    return false
end

function GuildOS:CanRecruit()
    if self:IsOfficer() then return true end
    if not IsInGuild() then return false end
    local me = (self.Compat and self.Compat.PlayerName and self.Compat.PlayerName()) or UnitName("player")
    return self:IsRecruiterPlayer(me)
end

-- The same, for a named member, read off the roster (an author or a sender of a broadcast).
function GuildOS:CanRecruitByName(fullName)
    if self:IsOfficerByName(fullName) then return true end
    return fullName ~= nil and self:IsRecruiterPlayer(fullName)
end

-- This game's classes (used by UI and broadcast): nine, thirteen on retail.
Recruitment.CLASSES = GuildOS.Client.classes

-- Defaults
Recruitment.DEFAULT_SETTINGS = {
    enabled = false,
    interval = 120,           -- seconds between messages
    message = "",             -- recruitment message text
    channels = {},            -- list of channel names to post to (e.g. {"LookingForGroup", "Trade"})
    minRankIndex = 2,         -- max rank index allowed (0 = GM, 1 = first officer, 2 = second officer, etc.)
    welcomeEnabled = true,
    welcomeMessage = "",      -- auto-filled on init
    discord = "",
}

Recruitment.ticker       = nil   -- officer auto-send ticker
Recruitment.memberTicker = nil   -- member opt-in auto-send ticker
Recruitment.lastSend     = 0

-- Content policy for the auto-post (T2 hardening). These cap the rate and the
-- volume of what a member can be made to post under their own name, so a forged
-- or aggressive config cannot spam them into a Blizzard silence.
Recruitment.SEND_MIN_GAP     = 30   -- min seconds between two sends from this client
Recruitment.AUTO_SESSION_CAP = 40   -- max AUTO popups per session before self-pausing
Recruitment.MSG_MAX          = 255  -- SendChatMessage byte cap; the consent popup previews the SAME
                                    -- length that is sent, so what the member sees is what posts

-- A recruitment channel is listed once, whatever the case.
-- The preset channels as each client names them: the game's own ChatChannels table
-- (Anniversary 2.5.6 and Forever 1.60.1). The English names were all the addon knew, and
-- GetChannelName("LookingForGroup") is 0 on a French client (issue #112). A zone channel goes by
-- its shortcut ("Commerce" for "Commerce - Hurlevent"), LookingForGroup by its name: they differ
-- only on Forever in Russian. Forever has no GuildRecruitment channel, and its Spanish
-- LookingForGroup is BuscarGrupo. Retail's table (12.1.5.70448) names both as Forever does and has
-- no GuildRecruitment either (issue #177). Only retail is in Italian (`retail`): Commercio and
-- CercaGruppo; Forever's (1.60.1.70450, 70532) and Anniversary's (2.5.6.70006) itIT rows are the
-- English ones (issue #184).
Recruitment.CHANNELS = {
    { enUS = "Trade", deDE = "Handel", esES = "Comercio", esMX = "Comercio", frFR = "Commerce",
      ptBR = "Comércio", ruRU = "Торговля", koKR = "거래", zhCN = "交易", zhTW = "交易",
      retail = { itIT = "Commercio" } },
    { enUS = "LookingForGroup", deDE = "SucheNachGruppe", esES = "BuscandoGrupo", esMX = "BuscarGrupo",
      frFR = "RechercheDeGroupe", ptBR = "ProcurandoGrupo", ruRU = "ПоискСпутников", koKR = "파티찾기",
      zhCN = "寻求组队", zhTW = "尋求組隊", forever = { esES = "BuscarGrupo", ruRU = "Поиск спутников" },
      retail = { itIT = "CercaGruppo" } },
    { enUS = "GuildRecruitment", deDE = "Gildenrekrutierung", esES = "BuscaHermandad", esMX = "BuscaHermandad",
      frFR = "RecrutementDeGuilde", ptBR = "RecrutamentoDeGuilda", ruRU = "Гильдии", koKR = "길드모집",
      zhCN = "公会招募", zhTW = "公會招募", anniversaryOnly = true },
}

local function channelFor(c)
    local loc = GetLocale and GetLocale() or "enUS"
    return (GuildOS.Client.isRetail and c.retail and c.retail[loc])
        or (not GuildOS.Client.isAnniversary and c.forever and c.forever[loc]) or c[loc] or c.enUS
end

-- This client's preset channels, in order.
-- The Discord and OutlawOS info line for a recruit: casual, no emoji, one game message (255 or less).
function Recruitment:InfoMessage()
    local r = GuildOS.db and GuildOS.db.recruitment
    local discord = r and r.discord or ""
    if discord == "" then return nil end
    local guild = (GetGuildInfo and GetGuildInfo("player")) or "the guild"
    local msg = string.format("Welcome to %s! Our Discord is %s and it's where events and news go up. We also use an addon called OutlawOS for raffles, bounty board and the guild screens, the download is pinned in Discord.", guild, discord)
    if #msg > 255 then
        msg = string.format("Welcome to %s! Discord: %s (events and news go up there). We use an addon called OutlawOS too, the download is pinned in Discord.", guild, discord)
    end
    return msg:sub(1, 255)
end

function Recruitment:PresetChannels()
    local out = {}
    for _, c in ipairs(self.CHANNELS) do
        if GuildOS.Client.isAnniversary or not c.anniversaryOnly then out[#out + 1] = channelFor(c) end
    end
    return out
end

-- This client's name for a preset channel named in any language: saved before, typed, or sent
-- by an officer on a client in another. Any other channel comes back as it is, and so does a
-- preset this game does not have (on Forever a GuildRecruitment is a channel somebody made).
function Recruitment:ChannelName(name)
    local n = tostring(name or ""):lower()
    for _, c in ipairs(self.CHANNELS) do
        if GuildOS.Client.isAnniversary or not c.anniversaryOnly then
            for _, names in ipairs({ c, c.forever or {}, c.retail or {} }) do
                for _, v in pairs(names) do
                    if type(v) == "string" and v:lower() == n then return channelFor(c) end
                end
            end
        end
    end
    return name
end

local function sameChannel(a, b)
    return Recruitment:ChannelName(a):lower() == Recruitment:ChannelName(b):lower()
end

function Recruitment:HasChannel(list, name)
    for _, c in ipairs(list) do
        if sameChannel(c, name) then return true end
    end
    return false
end

-- A change saved in the Recruiting tab is this officer's newest ad. It is stamped now, so a copy from
-- the guild that is older than the save cannot overwrite it on the next login (ApplyIncoming keeps it).
function Recruitment:MarkEdited()
    local r = GuildOS.db and GuildOS.db.recruitment
    if not r then return end
    r.updatedAt = math.max(time(), (r.updatedAt or 0) + 1)
end

function Recruitment:AddChannel(list, name)
    name = strtrim(tostring(name or ""))
    if name == "" or self:HasChannel(list, name) then return false end
    list[#list + 1] = name
    self:MarkEdited()
    return true
end

function Recruitment:RemoveChannel(list, name)
    name = strtrim(tostring(name or ""))
    local removed = false
    for i = #list, 1, -1 do
        if sameChannel(list[i], name) then
            table.remove(list, i)
            removed = true
        end
    end
    if removed then self:MarkEdited() end
    return removed
end

----------------------------------------------------------------------
-- Recruitment sync: pure trust + rate decisions (deterministic; unit-tested)
----------------------------------------------------------------------

-- Pure trust decision for an incoming recruitment config. Identity comes from
-- the comm ENVELOPE, never the payload body: the config is applied only when it
-- arrives over GUILD, the CLAIMED author (info.updatedBy) is a current officer,
-- and the envelope SENDER is a current guildmate (either the officer's own
-- broadcast, or a member relaying it). Newest content edit wins, so an older
-- stamp is rejected and a relay can never roll the ad back. Kept pure so a self
-- test pins the rule with no comm/db in play.
function Recruitment:_AcceptConfig(channel, claimedAuthorIsOfficer, senderIsGuildmate, incomingAt, curAt)
    if channel ~= "GUILD" then return false end
    if not claimedAuthorIsOfficer then return false end
    if not senderIsGuildmate then return false end
    if curAt and incomingAt < curAt then return false end
    return true
end

-- Min-gap decision for an outgoing send. First send (lastAt nil) is allowed.
function Recruitment:_CanSendNow(lastAt, now, gap)
    if not lastAt then return true end
    return (now - lastAt) >= (gap or 0)
end

----------------------------------------------------------------------
-- Raid icons where the server hides them (issue #64). On WoW: Forever, Trade (and General,
-- LocalDefense, Services) shows "{rt8}" as text while LookingForGroup shows the skull
-- (Compat.ChannelHidesRaidIcons). The copy posted there leaves the codes out.
----------------------------------------------------------------------
-- `{rt1}`..`{rt8}` and the icon words the game knows (ICON_TAG_LIST, localized) come out; a
-- code between two words leaves a space, so "LFM{rt8}Heroic" stays two words. Braces that are
-- no icon stay.
function Recruitment:_StripRaidIcons(msg)
    local words = ICON_TAG_LIST or {}
    local out = tostring(msg or ""):gsub("%b{}", function(tag)
        local t = tag:sub(2, -2):lower()
        if t:match("^rt[1-8]$") or words[t] then return " " end
    end)
    return strtrim((out:gsub("%s%s+", " ")))
end

-- Should the member AUTO ticker keep firing given how many popups it has shown
-- this session? Pure so a self test pins the cap without a live ticker.
function Recruitment:_AutoShouldContinue(popupCount, cap)
    return (popupCount or 0) < (cap or 0)
end

-- Is a name resolvable on the current guild roster? The envelope sender must be
-- a real guildmate for a relayed ad to be trusted. Realm suffix is tolerated.
function Recruitment:_IsGuildmate(fullName)
    if not fullName or not IsInGuild() then return false end
    local short = fullName:match("^([^-]+)") or fullName
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local name = GetGuildRosterInfo(i)
        if name then
            local memberShort = name:match("^([^-]+)") or name
            if memberShort == short then return true end
        end
    end
    return false
end

function Recruitment:_RegisterRecruitTests()
    if not GuildOS.SelfTest then return end
    local S = GuildOS.SelfTest
    S:Register("recruit.participation_opt_in", function()
        -- Opt-in (#150): only an explicit true helps; the untouched default (nil) and false stay out.
        if Recruitment:_ParticipatingFrom(nil) then return false, "nil default must not participate" end
        if not Recruitment:_ParticipatingFrom(true) then return false, "true participates" end
        if Recruitment:_ParticipatingFrom(false) then return false, "false stays out" end
        return true
    end)
    S:Register("recruit.accept_config", function()
        local T = 100
        -- Happy path: GUILD + officer author + guildmate sender + newer stamp.
        if not Recruitment:_AcceptConfig("GUILD", true, true, T + 1, T) then return false, "valid should accept" end
        -- First receipt (no current stamp yet) accepts.
        if not Recruitment:_AcceptConfig("GUILD", true, true, T, nil) then return false, "first receipt" end
        -- External whisper injection: non-GUILD channel rejects.
        if Recruitment:_AcceptConfig("WHISPER", true, true, T + 1, T) then return false, "whisper must reject" end
        -- Payload attributed to a non-officer rejects.
        if Recruitment:_AcceptConfig("GUILD", false, true, T + 1, T) then return false, "non-officer author" end
        -- Envelope sender not on the roster rejects.
        if Recruitment:_AcceptConfig("GUILD", true, false, T + 1, T) then return false, "non-guildmate sender" end
        -- Stale stamp rejects (a relay cannot roll the ad back).
        if Recruitment:_AcceptConfig("GUILD", true, true, T - 1, T) then return false, "stale must reject" end
        return true
    end)
    S:Register("recruit.disable_convergence", function()
        -- A later disable (T_disable > T_enable) is accepted over a stale enable,
        -- so a member who was offline at disable time converges when they pull.
        local tEnable, tDisable = 100, 200
        if not Recruitment:_AcceptConfig("GUILD", true, true, tDisable, tEnable) then
            return false, "disable must win over stale enable"
        end
        return true
    end)
    S:Register("recruit.send_gap", function()
        if not Recruitment:_CanSendNow(nil, 0, 30) then return false, "first send allowed" end
        if Recruitment:_CanSendNow(100, 129, 30) then return false, "29s < 30s must block" end
        if not Recruitment:_CanSendNow(100, 130, 30) then return false, "exactly 30s allowed" end
        if not Recruitment:_CanSendNow(100, 200, 30) then return false, "well past gap allowed" end
        return true
    end)
    S:Register("recruit.auto_cap", function()
        if not Recruitment:_AutoShouldContinue(0, 40) then return false, "0 of 40 continues" end
        if not Recruitment:_AutoShouldContinue(39, 40) then return false, "39 of 40 continues" end
        if Recruitment:_AutoShouldContinue(40, 40) then return false, "40 of 40 stops" end
        if Recruitment:_AutoShouldContinue(41, 40) then return false, "over cap stops" end
        return true
    end)
end

----------------------------------------------------------------------
-- What waits for a click on WoW: Forever (issue #61): the welcome for whoever joined. A queue, so a
-- burst of joins is one popup.
----------------------------------------------------------------------
local function addOnce(list, name, entry)
    for _, n in ipairs(list) do
        if (type(n) == "table" and n.name or n) == name then return false end
    end
    list[#list + 1] = entry or name
    return true
end

function Recruitment:QueueWelcome(name)
    self._pendingWelcomes = self._pendingWelcomes or {}
    addOnce(self._pendingWelcomes, name)
    self:ShowWelcomePopup()
end

-- Why the game would refuse `msg` as a chat line, in the reader's words, or nil (#270). A "|" that is
-- not one of the game's own codes ("Welcome! | have fun") raises inside SendChatMessage, and the
-- welcome then never came, with nothing said.
function Recruitment.ChatTextProblem(msg)
    if type(msg) ~= "string" or strtrim(msg) == "" then return L["Nothing to send."] end
    if msg:find("|", 1, true) then return L["The game refuses the || character in a chat message. Use / or - instead."] end
    if msg:find("[\r\n]") then return L["A chat message has one line."] end
    if #msg > 255 then return L["The game sends at most 255 characters."] end
    return nil
end

-- The one way a welcome reaches guild chat, clicked (Forever) or on its own (Anniversary): the text
-- is checked first and a send the game raises on is said, never lost (#270). True when it went.
function Recruitment:SendWelcomeText(msg, who)
    local problem = Recruitment.ChatTextProblem(msg)
    if problem then
        GuildOS:Print(string.format(L["The welcome was not sent: %s"], problem))
        return false
    end
    local ok, err = pcall(SendChatMessage, msg, "GUILD")
    if not ok then
        GuildOS:Print(string.format(L["The welcome was not sent: %s"], tostring(err)))
        return false
    end
    if who then GuildOS:Print(L["Welcome message sent for |cffFFFFFF"] .. who .. L["|r in guild chat."]) end
    return true
end

-- The click: one welcome in guild chat for everyone waiting. False when nobody is, or when the
-- game would not take the text: whoever waits keeps waiting for the fixed one.
function Recruitment:SendPendingWelcome()
    local list = self._pendingWelcomes
    local msg = GuildOS.db.recruitment and GuildOS.db.recruitment.welcomeMessage
    if not list or #list == 0 or not msg or msg == "" then return false end
    if not self:SendWelcomeText(msg) then return false end
    GuildOS:Print(L["Welcome message sent for |cffFFFFFF"] .. table.concat(list, ", ") .. L["|r in guild chat."])
    self._pendingWelcomes = {}
    return true
end

-- Another officer claimed a welcome this one also has waiting for a click (issue #128). The
-- tie-break gives the officers 2 seconds to hear each other's intents, and an addon message can
-- take longer behind the guild's sync traffic, so two of them can each believe they won. The
-- claims they then exchange settle it the same way on both sides: the lower name keeps it.
function Recruitment:OnWelcomeClaim(member, sender)
    local list = self._pendingWelcomes
    if not list then return end
    local theirs = sender:match("^([^-]+)") or sender
    if theirs >= GuildOS.Compat.PlayerName() then return end
    for i = #list, 1, -1 do
        if list[i] == member then table.remove(list, i) end
    end
    self:ShowWelcomePopup()   -- redrawn without them, or hidden when nobody is left
end

function Recruitment:DismissPendingWelcome()
    self._pendingWelcomes = {}
end

----------------------------------------------------------------------
-- Initialize
----------------------------------------------------------------------
function Recruitment:Initialize()
    -- An officer whose rank arrived late may have started as a member: the member's popups stop
    -- here, or the officer's own would run beside them, twice the rate all session (issue #79).
    if self.memberTicker then self.memberTicker:Cancel(); self.memberTicker = nil end
    -- Ensure DB settings exist
    if not GuildOS.db.recruitment then
        GuildOS.db.recruitment = GuildOS:DeepCopy(self.DEFAULT_SETTINGS)
    end
    local r = GuildOS.db.recruitment
    -- Fill missing keys
    for k, v in pairs(self.DEFAULT_SETTINGS) do
        if r[k] == nil then
            if type(v) == "table" then
                r[k] = GuildOS:DeepCopy(v)
            else
                r[k] = v
            end
        end
    end

    self:_RegisterRecruitTests()

    -- Set default channels if empty
    if #r.channels == 0 then
        r.channels = { self:ChannelName("LookingForGroup") }
    end

    -- Set default message if empty
    if r.message == "" then
        local guildName = GetGuildInfo("player") or L["our guild"]
        r.message = guildName .. L[" is recruiting! All classes and roles welcome. Whisper me for info or invite!"]
    end

    -- Hook right-click menu for guild invite
    self:HookChatInvite()

    -- Set default welcome message if empty
    if r.welcomeMessage == "" then
        local guildName = GetGuildInfo("player") or L["our guild"]
        if r.discord ~= "" then
            r.welcomeMessage = string.format(L["Welcome to %s! Join our Discord: %s - Have fun!"], guildName, r.discord)
        else
            r.welcomeMessage = string.format(L["Welcome to %s - Have fun!"], guildName)
        end
    end

    -- Listen for new guild members joining
    self:RegisterWelcomeEvent()

    -- Resume if was enabled
    if r.enabled and self:CanUseRecruitment() then
        self:StartAutoRecruit()
    end
end

----------------------------------------------------------------------
-- Permission check: is the player officer or above?
----------------------------------------------------------------------
function Recruitment:CanUseRecruitment()
    if not IsInGuild() then return false end
    local _, _, rankIndex = GetGuildInfo("player")
    if not rankIndex then return false end
    return rankIndex <= (GuildOS.db.recruitment.minRankIndex or 2) or CanGuildInvite() or GuildOS:CanRecruit()
end

----------------------------------------------------------------------
-- Start automatic recruitment
----------------------------------------------------------------------
function Recruitment:StartAutoRecruit()
    if not self:CanUseRecruitment() then
        GuildOS:Print(L["|cffFF4444You don't have permission to use recruitment.|r"])
        return false
    end
    -- /outlawos recruit on reaches here with the module switched off and its tab hidden (issue #84).
    if not GuildOS:IsFeatureEnabled("recruitment") then
        GuildOS:Print(L["The Recruitment module is off. Turn it on in Settings > Modules."])
        return false
    end

    local settings = GuildOS.db.recruitment
    settings.enabled = true

    -- Stop existing ticker
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end

    local interval = math.max(settings.interval, 60) -- minimum 60s safety

    -- NOTE: SendChatMessage("CHANNEL") requires a hardware event (Blizzard restriction).
    -- We show a clickable popup instead of sending automatically.
    self.ticker = C_Timer.NewTicker(interval, function() self:_OfficerTick() end)

    -- Show first popup after a short delay
    C_Timer.After(2, function() self:_OfficerTick() end)

     GuildOS:Print(string.format(L["Recruitment |cff4CFF4Cstarted|r - popup every %ds. Click to send!"], interval))
    -- Push the (now enabled) config to guild members so they can help spread it.
    self:BroadcastStatus(true)
    return true
end

-- One officer popup. With the module switched off it shows nothing, and the ticker stays: the
-- switch has no hook to start it again, so a stopped ticker would leave the tab saying ACTIVE
-- with no popup ever coming. Running silent, the next tick after the module is back shows
-- one (issue #84).
function Recruitment:_OfficerTick()
    if not GuildOS:IsFeatureEnabled("recruitment") then return end
    self:ShowSendPopup()
end

----------------------------------------------------------------------
-- Stop automatic recruitment
----------------------------------------------------------------------
function Recruitment:StopAutoRecruit()
    GuildOS.db.recruitment.enabled = false
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
    if self.popupFrame then
        self.popupFrame:Hide()
    end
    -- Push the disabled state so members stop spreading it (newest wins).
    if GuildOS:CanRecruit() then self:BroadcastStatus(true) end   -- EKO patch: Recruiters too
    GuildOS:Print(L["Recruitment |cffFF4444stopped|r."])
end

----------------------------------------------------------------------
-- Toggle recruitment
----------------------------------------------------------------------
function Recruitment:Toggle()
    self:MarkEdited()
    if GuildOS.db.recruitment.enabled then
        self:StopAutoRecruit()
    else
        self:StartAutoRecruit()
    end
    return GuildOS.db.recruitment.enabled
end

----------------------------------------------------------------------
-- Broadcast recruitment status (class needs, discord, message) to all
-- guild members who have Guild OS installed.
----------------------------------------------------------------------
-- reassert=true re-pushes the CURRENT config with its EXISTING updatedAt (an
-- idempotent re-broadcast); reassert false/nil is a genuine edit and stamps
-- time() as the new "last content edit". Keeping the stamp on a re-push means
-- newest-wins never mistakes a re-broadcast for a newer edit, so a re-push can
-- refresh a stale member without ever clobbering a genuinely newer change.
function Recruitment:BroadcastStatus(quiet, reassert)
    if not GuildOS.CommSystem or not IsInGuild() then return end
    if not (GuildOS.CanRecruit and GuildOS:CanRecruit()) then return end   -- EKO patch: Recruiters too
    -- An officer who changed guild mid-session still has the old guild's db, ad and rank threshold
    -- loaded: none of it goes to the new guild (#150).
    if not GuildOS:IsOnGuildDB() then return end
    local r = GuildOS.db.recruitment
    if not (reassert and r.updatedAt) then
        -- Genuine edit: stamp "last content edit", always past the last one, so two edits in one
        -- second (a rank picked twice) are still told apart by newest-wins.
        r.updatedAt = math.max(time(), (r.updatedAt or 0) + 1)
    end
    local payload = LibStub("GuildOS-LibSerialize"):Serialize({
        enabled    = r.enabled,
        discord    = r.discord or "",
        message    = r.message or "",
        channels   = r.channels or {},
        interval   = r.interval or 120,
        -- The highest rank (0 = GM) whose members post it; false, every rank (#150). Sent as false
        -- rather than left out: a client from before #150 leaves it out, and that means "unknown".
        maxRank    = r.postMaxRank or false,
        updatedBy  = GuildOS.Compat.PlayerName(),
        updatedAt  = r.updatedAt,
    })
    GuildOS.CommSystem:SendMessage("RI", payload)
    -- Mirror into the guild-synced slot so this account's own member-rank alts
    -- (they share the per-guild DB) get the ad immediately, with no round-trip.
    GuildOS.db.guildRecruitment = {
        enabled = r.enabled, discord = r.discord or "", message = r.message or "",
        channels = r.channels or {}, interval = r.interval or 120, maxRank = r.postMaxRank,
        updatedAt = r.updatedAt, updatedBy = GuildOS.Compat.PlayerName(),
    }
    if not quiet then GuildOS:Print(L["Recruitment status broadcast to guild members."]) end
end

----------------------------------------------------------------------
-- Member auto-send: opt-in ticker using guild-broadcast config
----------------------------------------------------------------------
function Recruitment:StartMemberRecruit(quiet)
    local info = GuildOS.db.guildRecruitment
    if not info or not info.message or info.message == "" then
        if not quiet then
            GuildOS:Print(L["|cffFF4444No recruitment data received yet. Ask an officer to broadcast.|r"])
        end
        return false
    end
    if self.memberTicker then self.memberTicker:Cancel() end
    local interval = math.max(info.interval or 120, 60)
    self.memberTicker = C_Timer.NewTicker(interval, function() Recruitment:_AutoTick() end)
    C_Timer.After(2, function() Recruitment:_AutoTick() end)
    if not quiet then
        GuildOS:Print(string.format(L["Recruitment |cff4CFF4Cstarted|r - popup every %ds. Click to send!"], interval))
    end
    return true
end

-- One tick of the member AUTO popup. Enforces the per-session cap so a member
-- can never be nagged into a Blizzard silence: after AUTO_SESSION_CAP popups it
-- self-pauses the ticker and says so once. The manual "Send Now" button calls
-- ShowSendPopup directly and never routes through here, so it is never capped.
function Recruitment:_AutoTick()
    -- The module switched off while the popups ran: nothing more, and the ticker goes quietly.
    -- The switch only refreshes the tabs, so this is where it is heard (issue #79).
    if not GuildOS:IsFeatureEnabled("recruitment") then
        if self.memberTicker then self.memberTicker:Cancel(); self.memberTicker = nil end
        return
    end
    if not self:_AutoShouldContinue(self._autoPopups or 0, self.AUTO_SESSION_CAP) then
        self._autoCapReached = true
        if self.memberTicker then self.memberTicker:Cancel(); self.memberTicker = nil end
        if self.popupFrame then self.popupFrame:Hide() end
        GuildOS:Print(L["Auto recruit paused for this session (limit reached). Re-enable it from the Recruitment tab."])
        return
    end
    -- Out of the guild, or past the officers' rank, since the ticker started: nothing to show, and no
    -- popup counted toward the session's cap (#150).
    if not self:MemberMayPost() then
        -- The guild's name missing for a moment (around a loading screen) is not a guild change:
        -- skip this tick, uncounted, and keep the ticker.
        if IsInGuild() and not GetGuildInfo("player") then return end
        return self:SyncMemberParticipation()
    end
    self._autoPopups = (self._autoPopups or 0) + 1
    self:ShowSendPopup()
end

function Recruitment:StopMemberRecruit()
    if self.memberTicker then
        self.memberTicker:Cancel()
        self.memberTicker = nil
    end
    if self.popupFrame then self.popupFrame:Hide() end
    GuildOS:Print(L["Recruitment |cffFF4444stopped|r."])
end

function Recruitment:IsMemberRecruitActive()
    return self.memberTicker ~= nil
end

----------------------------------------------------------------------
-- Guild-wide sharing + opt-in participation
--
-- The officer's config is relayed member-to-member (not just pushed once by
-- the officer), so alts and late-loggers reliably end up with it. Helping is
-- opt-in (#150): db.recruitParticipate is nil when the member has never touched
-- it, true once they said they help, and false when they turned it off; only
-- true posts. It was opt-out, and a player was asked to post an ad they never
-- chose to. The choice is remembered across sessions; the member turns it on and
-- off with the Auto-Send toggle in the Recruitment tab or the Dashboard's card.
----------------------------------------------------------------------

-- Re-share the guild's recruitment config in response to a sync REQUEST.
-- Officers send their own authoritative copy; members relay the cached one so
-- the ad reaches newcomers even when no officer is online.
function Recruitment:RespondToSync()
    if not GuildOS.CommSystem or not IsInGuild() then return end
    if not GuildOS:IsOnGuildDB() then return end   -- another guild's db: nothing of it is shared (#150)
    if GuildOS:CanRecruit() then
        local r = GuildOS.db.recruitment
        -- Re-assert the current ad REGARDLESS of enabled, so a stale-enabled
        -- member who pulls converges onto a later disable. reassert=true keeps
        -- the existing stamp: idempotent, and it can never roll a newer edit back.
        if r and r.updatedAt then self:BroadcastStatus(true, true) end
        return
    end
    local info = GuildOS.db.guildRecruitment
    -- Members relay the cached ad REGARDLESS of enabled so a disabled state
    -- still spreads member-to-member with no officer online. Gate on it being a
    -- real received ad, and carry its EXISTING updatedBy/updatedAt unchanged.
    if info and info.updatedAt and info.updatedBy and info.message and info.message ~= "" then
        local payload = LibStub("GuildOS-LibSerialize"):Serialize({
            enabled = info.enabled, discord = info.discord or "", message = info.message or "",
            channels = info.channels or {}, interval = info.interval or 120, maxRank = info.maxRank or false,
            updatedBy = info.updatedBy, updatedAt = info.updatedAt,
        })
        GuildOS.CommSystem:SendMessage("RI", payload)
    end
end

-- Apply an incoming config (direct officer broadcast OR a member relay).
--
-- Identity is bound to the comm ENVELOPE, never the payload body (the bug class
-- already fixed for ALT_LINK and SELF_ALT). Trust rule, all four required:
--   1. the message arrived over GUILD (channel arg from the addon event),
--   2. the CLAIMED author (info.updatedBy) is a current officer (attribution),
--   3. the envelope SENDER is a current guildmate (the officer, or a relayer),
--   4. it is not older than what we hold (newest-wins; a relay can't roll back).
--
-- Residual risk, accepted on purpose because we keep the member-to-member relay:
-- a malicious CURRENT guildmate can still forge info.updatedBy to a real
-- officer's name and push arbitrary content over GUILD. We cannot distinguish a
-- genuine relay from a forged one without a signature, and dropping the relay
-- would break the "config stays alive with no officer online" requirement. That
-- residual is capped by the Task 3 content policy on the receiving side
-- (sanitize + 30s send gap + per-session popup cap + 60s interval floor + the
-- consent popup), so a forged ad cannot silently spam or inject chat escapes
-- under a member's name. updatedBy is stored as the CLAIMED author, for display.
-- One more axis the content policy does NOT cover: newest-wins trusts the
-- payload updatedAt, so a forged FUTURE stamp would pin the ad and freeze out a
-- real officer's later edit (their time() stamp being smaller). We clamp
-- incomingAt to now + a small slack so a far-future value cannot outlast a
-- genuine update.
local FUTURE_SLACK = 300   -- accept at most 5 min of clock skew ahead of us
-- A rank limit off the wire: a whole rank index, 0 (GM) to 9, or none.
local function rankLimit(v)
    v = tonumber(v)
    if not v or v ~= math.floor(v) or v < 0 or v > 9 then return nil end
    return v
end

function Recruitment:ApplyIncoming(info, sender, channel)
    if type(info) ~= "table" then return end
    -- Only into this guild's own db: never the guildless one (a character who joined mid-session),
    -- nor another guild's (one who changed guild mid-session) (#150).
    if not GuildOS:IsOnGuildDB() then return end
    local claimedAuthor = (info.updatedBy and info.updatedBy ~= "" and info.updatedBy) or sender
    -- EKO patch: an author may be an officer or a Recruiter (Herald), read off the roster.
    local claimedAuthorIsOfficer =
        (GuildOS.CanRecruitByName and GuildOS:CanRecruitByName(claimedAuthor)) or false
    local senderIsGuildmate = self:_IsGuildmate(sender)
    local incomingAt = math.min(tonumber(info.updatedAt) or 0, time() + FUTURE_SLACK)
    local cur = GuildOS.db.guildRecruitment
    local curAt = cur and cur.updatedAt or nil
    if not self:_AcceptConfig(channel, claimedAuthorIsOfficer, senderIsGuildmate, incomingAt, curAt) then
        return
    end
    GuildOS.db.guildRecruitment = {
        enabled   = info.enabled,
        discord   = info.discord or "",
        message   = info.message or "",
        channels  = info.channels or {},
        interval  = info.interval or 120,
        -- Left out, the relay came from a client before #150, which never kept it: the same ad (same
        -- stamp) keeps the limit it has; false is an officer's "every rank".
        maxRank   = (info.maxRank == nil and cur and incomingAt == curAt) and cur.maxRank or rankLimit(info.maxRank),
        updatedAt = incomingAt > 0 and incomingAt or time(),
        updatedBy = claimedAuthor,
    }
    -- EKO patch: an officer or Recruiter keeps the newest ad as its own, so its posts and its periodic
    -- re-send carry the latest edit, not an older copy of its own db.
    if GuildOS:CanRecruit() then
        local g, r = GuildOS.db.guildRecruitment, GuildOS.db.recruitment
        -- A change saved here after the copy that came in is newer: keep it, as the copy lost.
        if not (r.updatedAt and r.updatedAt > incomingAt) then
            r.enabled, r.discord, r.message = g.enabled, g.discord, g.message
            r.channels, r.interval, r.postMaxRank = g.channels, g.interval, g.maxRank or nil
            r.updatedAt, r.updatedBy = g.updatedAt, g.updatedBy
        end
    end
    if GuildOS.recruitmentPanelRefresh then GuildOS.recruitmentPanelRefresh() end
    self:SyncMemberParticipation()
end

-- The ranks that post the guild's ad. Fixed here, by the rank names the game gives them, so nobody can
-- change it by a click. A member of any other rank is never asked to post. Officers always can.
Recruitment.POST_RANKS = { "Guild Master", "Co-Guild Master", "Officer", "Raid Marshal", "Herald" }
local postRankSet = {}
for _, name in ipairs(Recruitment.POST_RANKS) do postRankSet[name] = true end

-- The "Who posts the ad" choice used to cycle; it is fixed now, so this does nothing.
function Recruitment:CyclePostMaxRank()
    return nil
end

-- Member opt-in choice (persisted). nil = never touched, true = helping,
-- false = turned off.
function Recruitment:SetParticipation(v)
    GuildOS.db.recruitParticipate = v
    if v ~= false then
        -- A manual re-enable clears any per-session auto-pause and popup count,
        -- so turning Auto-Send back on from the tab actually resumes popups.
        self._autoCapReached = false
        self._autoPopups = 0
    end
    self:SyncMemberParticipation()
end

-- Pure opt-in semantics for a stored choice: only an explicit true helps. It was
-- opt-out, and a player was asked to post an ad they never chose to (#150). Kept
-- separate so a self test pins the rule.
function Recruitment:_ParticipatingFrom(choice)
    return choice == true
end

-- Opt-in: a member helps once they said so.
function Recruitment:IsParticipating()
    return self:_ParticipatingFrom(GuildOS.db.recruitParticipate)
end

-- May this member post the guild's ad? In a guild, on its own db (a character with no guild
-- shares an account-wide fallback, where a guild's ad must never reach it), and within the rank
-- the officers chose (#150).
function Recruitment:MemberMayPost()
    if not GuildOS:IsOnGuildDB() then return false end
    if GuildOS:CanRecruit() then return true end
    local _, rankName = GetGuildInfo("player")
    return rankName ~= nil and postRankSet[rankName] == true
end

-- Reconcile the member popup ticker with the current guild config and the
-- stored choice. Safe to call repeatedly.
function Recruitment:SyncMemberParticipation()
    if GuildOS:CanRecruit() then return end   -- officers and Recruiters use their own flow (EKO patch)
    local info = GuildOS.db.guildRecruitment
    local active = info and info.enabled and info.message and info.message ~= ""
    -- The module switched off in Settings skips InitParticipation, but an officer's ad still
    -- arrives and lands here: the ad is kept and relayed, the popups stay off (issue #79).
    if not active or not self:IsParticipating() or not GuildOS:IsFeatureEnabled("recruitment")
        or not self:MemberMayPost() then
        if self:IsMemberRecruitActive() then self:StopMemberRecruit() end
        return
    end
    -- Self-paused for the session after hitting the popup cap: stay stopped
    -- until the member manually re-enables (SetParticipation clears the flag),
    -- so a routine re-sync never re-nags a member who was already capped.
    if self._autoCapReached then return end
    if not self:IsMemberRecruitActive() then
        self:StartMemberRecruit(true)   -- quiet: no per-login "started" spam
    end
end

----------------------------------------------------------------------
-- Member-side setup — runs for EVERY player (unlike the officer-only
-- Initialize). Reconciles participation against the persisted/synced config on
-- login. Opt-in (#150): a member who said they help gets the recruit popup once
-- the guild is recruiting, within the rank the officers chose.
----------------------------------------------------------------------
function Recruitment:InitParticipation()
    C_Timer.After(15, function()
        if GuildOS.Recruitment then GuildOS.Recruitment:SyncMemberParticipation() end
    end)
end

----------------------------------------------------------------------
-- Which config drives the popup/send: officers post their own configured ad,
-- members post the guild-broadcast (relayed) copy. Returns the settings table
-- or nil.
----------------------------------------------------------------------
function Recruitment:_ActiveConfig()
    return GuildOS:CanRecruit() and GuildOS.db.recruitment or GuildOS.db.guildRecruitment
end

-- The channel's number, 0 when not joined. A zone channel is named "General - Stormwind City", and
-- GetChannelName("General") can come back 0 for it: fall back to the joined channels whose name is the
-- saved one followed by " - zone" (or exactly it), so a General saved as "General" still counts as joined.
function Recruitment:_ChannelNum(name)
    local num = GetChannelName(name)
    if num and num > 0 then return num end
    local want = tostring(name or ""):lower()
    if want == "" then return 0 end
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local id, cname = list[i], list[i + 1]
        if type(cname) == "string" then
            local have = cname:lower()
            if have == want or have:sub(1, #want + 2) == want .. " -" then return id end
        end
    end
    return 0
end

-- Configured channel names, and how many of them the player has actually joined
-- right now. GetChannelName returns 0 for a channel the player is not in, so
-- with zero joined there is nothing to post to.
function Recruitment:_ResolveChannels(settings)
    local names, joined, seen = {}, 0, {}
    for _, ch in ipairs(settings and settings.channels or {}) do
        ch = self:ChannelName(ch)
        if not seen[ch:lower()] then   -- the same channel saved in two languages is one
            seen[ch:lower()] = true
            names[#names + 1] = ch
            local num = self:_ChannelNum(ch)
            if num and num > 0 then joined = joined + 1 end
        end
    end
    return names, joined
end

----------------------------------------------------------------------
-- Create the consent popup (one-time). Shows the actual target channel and the
-- message text so the member consents to real content, not a blind click.
----------------------------------------------------------------------
function Recruitment:CreatePopupFrame()
    if self.popupFrame then return end

    local C  = GuildOS.Colors
    local UI = GuildOS.UI
    local PAD, WIDTH = 14, 360
    local cw = WIDTH - PAD * 2

    local f = CreateFrame("Frame", "GuildOSRecruitPopup", UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, 150)
    f:SetPoint("TOP", UIParent, "TOP", 0, -80)
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = GuildOS.UI:Edge(f),
    })
    f:SetBackdropColor(GuildOS.Colors.popup.r, GuildOS.Colors.popup.g, GuildOS.Colors.popup.b, 0.97)
    f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
    f:SetFrameStrata("DIALOG")
    UI:StylePopup(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()

    -- Title: brand + localized subtitle ("Guild OS  ·  Recruitment"), in the text colour: gold is the
    -- selection's, the primary button's and the active tab's (#371).
    local title = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(title, 13)
    title:SetPoint("TOPLEFT", PAD, -12)
    title:SetTextColor(C.text.r, C.text.g, C.text.b)
    title:SetText("OutlawOS  |cff6c6c78" .. L["Recruitment"] .. "|r")

    local sep = UI:CreateSeparator(f)
    sep:SetPoint("TOPLEFT", PAD, -30)
    sep:SetPoint("TOPRIGHT", -PAD, -30)

    -- x dismiss (top-right).
    local dismiss = CreateFrame("Button", nil, f)
    dismiss:SetSize(20, 20)
    dismiss:SetPoint("TOPRIGHT", -4, -6)
    local dText = dismiss:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(dText, 14)
    dText:SetPoint("CENTER")
    dText:SetText("x")
    dText:SetTextColor(0.6, 0.6, 0.6)
    dismiss:SetScript("OnEnter", function() dText:SetTextColor(1, 0.3, 0.3) end)
    dismiss:SetScript("OnLeave", function() dText:SetTextColor(0.6, 0.6, 0.6) end)
    dismiss:SetScript("OnClick", function() f:Hide() end)

    -- The body (the channel line, the message and the hint) sits on its own child frame, raised above the
    -- popup's own regions. A child frame always draws over its parent's regions, so nothing the popup's
    -- skin lays on the frame itself can hide the text. (Members on some clients saw only the buttons; see 1.41.88.)
    local body = CreateFrame("Frame", nil, f)
    body:SetAllPoints(f)
    body:SetFrameLevel(f:GetFrameLevel() + 10)
    f.body = body

    -- Target channel line.
    local channelLine = body:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(channelLine, 11)
    channelLine:SetPoint("TOPLEFT", PAD, -38)
    channelLine:SetWidth(cw)
    channelLine:SetJustifyH("LEFT")
    channelLine:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
    f.channelLine = channelLine

    -- Message preview (wrapped; sized in ShowSendPopup).
    local msgText = body:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(msgText, 12)
    msgText:SetPoint("TOPLEFT", PAD, -58)
    msgText:SetWidth(cw)
    msgText:SetJustifyH("LEFT")
    msgText:SetTextColor(C.text.r, C.text.g, C.text.b)
    f.msgText = msgText

    -- "Join a channel" hint, shown instead of a dead Postar when nothing is joined.
    local hint = body:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(hint, 11)
    hint:SetWidth(cw)
    hint:SetJustifyH("LEFT")
    hint:SetTextColor(C.red.r, C.red.g, C.red.b)
    hint:Hide()
    f.hint = hint

    -- Postar (the send): a hardware OnClick so SendChatMessage to a channel works.
    -- The popup's one action is its primary button, not a green fill (#371).
    local postBtn = UI:CreateButton(f, L["Post"], 120, 26)
    postBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -5, 14)
    UI:SetButtonVariant(postBtn, "primary")
    postBtn:SetScript("OnClick", function()
        Recruitment:DoSendRecruitmentMessage()
        f:Hide()
    end)
    f.postBtn = postBtn

    -- "Agora nao" / dismiss.
    local laterBtn = UI:CreateButton(f, L["Not now"], 120, 26)
    laterBtn:SetPoint("BOTTOMLEFT", f, "BOTTOM", 5, 14)
    laterBtn:SetScript("OnClick", function() f:Hide() end)
    f.laterBtn = laterBtn

    self.popupFrame = f
end

----------------------------------------------------------------------
-- The popups that carry a click on WoW: Forever (issue #61), in the recruit popup's style:
-- a title, a line, a note, and two buttons whose OnClick is the hardware event the game wants.
----------------------------------------------------------------------
local function ActionPopup(title, y, okText, laterText)
    local C, UI = GuildOS.Colors, GuildOS.UI
    local PAD, WIDTH = 14, 360
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, 120)
    f:SetPoint("TOP", UIParent, "TOP", 0, y)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(f) })
    f:SetBackdropColor(GuildOS.Colors.popup.r, GuildOS.Colors.popup.g, GuildOS.Colors.popup.b, 0.97)
    f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
    f:SetFrameStrata("DIALOG")
    UI:StylePopup(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); self.moved = true end)
    f:Hide()

    local t = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(t, 13)
    t:SetPoint("TOPLEFT", PAD, -12)
    t:SetTextColor(C.text.r, C.text.g, C.text.b)   -- the text colour, as the recruit popup's (#371)
    t:SetText("OutlawOS  |cff6c6c78" .. title .. "|r")
    local sep = UI:CreateSeparator(f)
    sep:SetPoint("TOPLEFT", PAD, -30)
    sep:SetPoint("TOPRIGHT", -PAD, -30)

    f.line = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(f.line, 12)
    f.line:SetPoint("TOPLEFT", PAD, -38)
    f.line:SetWidth(WIDTH - PAD * 2)
    f.line:SetJustifyH("LEFT")
    f.line:SetTextColor(C.text.r, C.text.g, C.text.b)

    f.note = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(f.note, 10)
    f.note:SetPoint("TOPLEFT", f.line, "BOTTOMLEFT", 0, -4)
    f.note:SetWidth(WIDTH - PAD * 2)
    f.note:SetJustifyH("LEFT")
    f.note:SetTextColor(C.silver.r, C.silver.g, C.silver.b)

    f.okBtn = UI:CreateButton(f, okText, 140, 26)
    f.okBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -5, 12)
    UI:SetButtonVariant(f.okBtn, "primary")   -- the click the popup carries, not a green fill (#371)
    f.laterBtn = UI:CreateButton(f, laterText, 140, 26)
    f.laterBtn:SetPoint("BOTTOMLEFT", f, "BOTTOM", 5, 12)
    -- Grow to the text, like the recruit popup: the note is the line the click posts.
    function f:Fit()
        self:SetHeight(38 + self.line:GetStringHeight() + 4 + self.note:GetStringHeight() + 12 + 26 + 12)
    end
    return f
end

-- The Outlaw look for the welcome pop-up (reference mockup): the shield and laurel, "Welcome", who joined, the
-- message in a gold-edged well, Send welcome and Dismiss. The same two clicks as the plain pop-up; the X only
-- hides it (the names keep waiting, and the pop-up comes back with the next one).
function Recruitment:_ArtWelcomePopup(list)
    local Art = GuildOS.Art
    local CREAM, GOLD = { 0.98, 0.94, 0.85 }, { 0.98, 0.82, 0.45 }
    local f = self.artWelcome
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(fs, size, "", kind or "serif")
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    if not f then
        f = CreateFrame("Frame", "OutlawOSWelcomeArt", UIParent)
        f:SetSize(600, 360); f:SetScale(0.6); f:SetPoint("TOP", UIParent, "TOP", 0, -140)   -- 0.6: at full size it covered a third of the screen
        f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
        solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local ring = f:CreateTexture(nil, "ARTWORK"); ring:SetTexture(Art.Tex("lead_laurel")); ring:SetSize(104, 104); ring:SetPoint("TOPLEFT", 16, -10)
        local shield = f:CreateTexture(nil, "ARTWORK", nil, 1); shield:SetTexture(Art.Tex("lead_shield")); shield:SetSize(52, 52); shield:SetPoint("CENTER", ring, "CENTER", 0, -2)
        f.title = T(f, 38, GOLD, "serifBold"); f.title:SetPoint("TOPLEFT", 134, -16); f.title:SetText(L["Welcome"])
        f.who = T(f, 22, CREAM); f.who:SetPoint("TOPLEFT", 134, -64); f.who:SetWidth(400); f.who:SetWordWrap(true); f.who:SetJustifyV("TOP")
        local x = CreateFrame("Button", nil, f); x:SetSize(34, 34); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)
        f.rule = f:CreateTexture(nil, "ARTWORK"); f.rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); f.rule:SetHeight(1)
        f.rule:SetPoint("TOPLEFT", 24, -122); f.rule:SetPoint("TOPRIGHT", -24, -122)
        local gem = f:CreateTexture(nil, "OVERLAY"); gem:SetTexture(Art.Tex("bullet_gold")); gem:SetSize(14, 14); gem:SetPoint("CENTER", f.rule, "CENTER")
        f.well = CreateFrame("Frame", nil, f); f.well:SetPoint("TOPLEFT", 24, -134); f.well:SetPoint("TOPRIGHT", -24, -134)
        local wbg = f.well:CreateTexture(nil, "BACKGROUND"); wbg:SetAllPoints(); wbg:SetColorTexture(0.015, 0.02, 0.03, 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = f.well:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
        f.msg = T(f.well, 18, CREAM); f.msg:SetPoint("TOPLEFT", 16, -14); f.msg:SetPoint("TOPRIGHT", -16, -14)
        f.msg:SetWordWrap(true); f.msg:SetJustifyV("TOP")
        local function btn(label, face, col)
            local b = CreateFrame("Button", nil, f); b:SetSize(262, 52)
            b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
            b.label = T(b, 24, col, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
            return b
        end
        f.ok = btn(L["Send welcome"], "ld_btn_gold", { 0.12, 0.08, 0.03 }); f.ok:SetPoint("BOTTOMLEFT", 28, 24)
        f.later = btn(L["Dismiss"], "ld_btn_dark", CREAM); f.later:SetPoint("BOTTOMRIGHT", -28, 24)
        f.ok:SetScript("OnClick", function() Recruitment:SendPendingWelcome(); f:Hide() end)
        f.later:SetScript("OnClick", function() Recruitment:DismissPendingWelcome(); f:Hide() end)
        self.artWelcome = f
    end
    f.who:SetText(string.format(L["%s joined the guild."], table.concat(list, ", ")))
    f.msg:SetText((GuildOS.db.recruitment and GuildOS.db.recruitment.welcomeMessage) or "")
    local mh = math.max(44, math.ceil(f.msg:GetStringHeight() or 44))
    f.well:SetHeight(mh + 28)
    f:SetHeight(134 + (mh + 28) + 20 + 52 + 24 + 6)
    f:Show()
    return f
end

function Recruitment:ShowWelcomePopup()
    local list = self._pendingWelcomes or {}
    if #list == 0 then
        if self.welcomePopup then self.welcomePopup:Hide() end
        if self.artWelcome then self.artWelcome:Hide() end
        return
    end
    -- In a raid group, a dungeon or any instance the popup stays out of the way. The welcomes keep
    -- waiting, and the popup comes back when the player is out again.
    if (IsInRaid and IsInRaid()) or (IsInInstance and IsInInstance()) then
        if self.welcomePopup then self.welcomePopup:Hide() end
        if self.artWelcome then self.artWelcome:Hide() end
        if not self._welcomeRaidWatch then
            local w = CreateFrame("Frame")
            w:RegisterEvent("GROUP_ROSTER_UPDATE")
            w:RegisterEvent("PLAYER_ENTERING_WORLD")
            w:RegisterEvent("ZONE_CHANGED_NEW_AREA")
            w:SetScript("OnEvent", function()
                if self._pendingWelcomes and #self._pendingWelcomes > 0 then self:ShowWelcomePopup() end
            end)
            self._welcomeRaidWatch = w
        end
        return
    end
    local Art = GuildOS.Art
    if Art and Art.Active and Art.Active() and Art.SetSerif and Art.Tex and Art.Panel then
        if pcall(self._ArtWelcomePopup, self, list) then
            if self.welcomePopup then self.welcomePopup:Hide() end
            return
        end
        if self.artWelcome then self.artWelcome:Hide() end
    end
    local f = self.welcomePopup
    if not f then
        -- Below the recruit popup (TOP -80), which grows with a long ad.
        f = ActionPopup(L["Welcome"], -300, L["Send welcome"], L["Dismiss"])
        f.okBtn:SetScript("OnClick", function() Recruitment:SendPendingWelcome(); f:Hide() end)
        f.laterBtn:SetScript("OnClick", function() Recruitment:DismissPendingWelcome(); f:Hide() end)
        self.welcomePopup = f
    end
    f.line:SetText(string.format(L["|cffFFFFFF%s|r joined the guild."], table.concat(list, ", ")))
    f.note:SetText((GuildOS.db.recruitment and GuildOS.db.recruitment.welcomeMessage) or "")
    f:Fit()
    f:Show()
end

----------------------------------------------------------------------
-- Show the consent popup, populated from the active config.
----------------------------------------------------------------------
----------------------------------------------------------------------
-- The Outlaw look for the post popup (the Recruitment Post mockup): the navy frame, the guild's emblem in
-- gold on navy (Media/rp_emblem), "OutlawOS | Recruitment Post", a tick box per channel (an unticked one is
-- skipped for this post), the ad in a dark gold-edged well, and Post / Not now. Post is still the click the
-- game wants for a channel message.
----------------------------------------------------------------------
Recruitment._skipChannels = Recruitment._skipChannels or {}
local CHANNEL_ICON = {
    general = "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up", lookingforgroup = "Interface\\Icons\\INV_Misc_GroupNeedMore",
    trade = "Interface\\Icons\\INV_Misc_Coin_01", localdefense = "Interface\\Icons\\INV_Shield_06",
}
function Recruitment:_ArtPostPopup(names, full, joined)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }
    local f = self.artPopup
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function btn(par, label, w, h, face, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, size or 20, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        b:SetScript("OnDisable", function(s) s.face:SetAlpha(0.45); s.label:SetTextColor(0.5, 0.47, 0.42) end)
        b:SetScript("OnEnable", function(s) s.face:SetAlpha(1); s.label:SetTextColor(CREAM[1], CREAM[2], CREAM[3]) end)
        return b
    end
    if not f then
        f = CreateFrame("Frame", "OutlawOSRecruitPostArt", UIParent)
        f:SetSize(600, 300); f:SetPoint("TOP", UIParent, "TOP", 0, -80)
        f:SetScale(0.72)   -- a smaller popup: it sat over a third of the screen at full size
        f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
        solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        f.emblem = f:CreateTexture(nil, "OVERLAY", nil, 5); f.emblem:SetTexture(Art.Tex("rp_emblem")); f.emblem:SetSize(96, 96)
        f.emblem:SetPoint("TOPLEFT", -14, 18)
        f.title = T(f, 26, GOLD, "serifBold"); f.title:SetPoint("TOPLEFT", 104, -20); f.title:SetText("OutlawOS")
        f.bar = f:CreateTexture(nil, "ARTWORK"); f.bar:SetColorTexture(0.85, 0.66, 0.30, 0.9); f.bar:SetSize(2, 24)
        f.bar:SetPoint("LEFT", f.title, "RIGHT", 14, 0)
        f.sub = T(f, 22, HEAD, "serif"); f.sub:SetPoint("LEFT", f.bar, "RIGHT", 14, 0); f.sub:SetText(L["Recruitment Post"])
        f.rule = f:CreateTexture(nil, "ARTWORK"); f.rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); f.rule:SetHeight(1)
        f.rule:SetPoint("TOPLEFT", 100, -60); f.rule:SetPoint("TOPRIGHT", -16, -60)
        local x = CreateFrame("Button", nil, f); x:SetSize(34, 34); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)
        f.chLine = T(f, 17, CREAM, "serif"); f.chLine:SetPoint("TOPLEFT", 104, -74); f.chLine:SetPoint("RIGHT", f, "RIGHT", -20, 0)
        f.chips = {}
        f.well = CreateFrame("Frame", nil, f)
        local wbg = f.well:CreateTexture(nil, "BACKGROUND"); wbg:SetAllPoints(); wbg:SetColorTexture(0.015, 0.02, 0.03, 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = f.well:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.75); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
        f.msg = T(f.well, 16, CREAM, "serif"); f.msg:SetPoint("TOPLEFT", 14, -12); f.msg:SetPoint("RIGHT", f.well, "RIGHT", -14, 0)
        f.msg:SetWordWrap(true); f.msg:SetJustifyV("TOP"); if f.msg.SetSpacing then f.msg:SetSpacing(3) end
        f.hint = T(f, 15, { 1, 0.45, 0.40 }, "serif"); f.hint:SetPoint("RIGHT", f, "RIGHT", -24, 0)
        f.post = btn(f, L["Post"], 220, 46, "ld_btn_gold", 22)
        f.later = btn(f, L["Not now"], 220, 46, "ld_btn_dark", 22)
        f.post:SetScript("OnClick", function() Recruitment:DoSendRecruitmentMessage(); f:Hide() end)
        f.later:SetScript("OnClick", function() f:Hide() end)
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSRecruitPostArt") end
        self.artPopup = f
    end

    -- The channels: the line, then a tick box for each.
    -- The line names only the channels the post will reach: joined and ticked. It follows the ticks.
    local gold = "|cffefc66a"
    local function paintLine()
        local live = {}
        for i = 1, #names do
            local c = f.chips[i]
            if c and c.joined and not self._skipChannels[c.key] then live[#live + 1] = c.name end
        end
        if #live > 0 then
            f.chLine:SetText(L["Post to channel: "] .. gold .. table.concat(live, "|r, " .. gold) .. "|r:")
        else
            f.chLine:SetText(L["Post to channel: "] .. "|cff9a9080" .. L["none ticked"] .. "|r")
        end
    end
    for _, c in ipairs(f.chips) do c:Hide() end
    local x, y = 104, -104
    local paintPost
    for i, name in ipairs(names) do
        local c = f.chips[i]
        if not c then
            c = btn(f, "", 160, 40, "ld_btn_dark", 17)
            c.label:ClearAllPoints(); Art.SetSerif(c.label, 17, "", "serif")
            c.box = c:CreateTexture(nil, "ARTWORK"); c.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up"); c.box:SetSize(26, 26); c.box:SetPoint("LEFT", 10, 0)
            c.tick = c:CreateTexture(nil, "OVERLAY"); c.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); c.tick:SetSize(26, 26); c.tick:SetPoint("CENTER", c.box)
            c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetSize(20, 20); c.ic:SetPoint("LEFT", c.box, "RIGHT", 8, 0)
            c.label:SetPoint("LEFT", c.ic, "RIGHT", 8, 0)
            c:SetScript("OnClick", function(s)
                if not s.joined then return end   -- nothing posts to a channel you haven't joined
                local k = s.key
                Recruitment._skipChannels[k] = not Recruitment._skipChannels[k] or nil
                s.tick:SetShown(not Recruitment._skipChannels[k])
                if paintPost then paintPost() end
            end)
            c:SetScript("OnEnter", function(s)
                GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText(s.name or "", 1, 0.82, 0.2)
                GameTooltip:AddLine(s.joined and L["Untick to skip this channel for now. It comes back ticked after a /reload."] or L["You haven't joined this channel, so nothing is posted there."], 1, 1, 1, true)
                GameTooltip:Show()
            end)
            c:SetScript("OnLeave", function() GameTooltip:Hide() end)
            f.chips[i] = c
        end
        local key = name:lower()
        local num = self:_ChannelNum(name)
        c.key, c.name, c.joined = key, name, num and num > 0
        local icon = CHANNEL_ICON[key:gsub("%s", "")] or "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up"
        c.ic:SetTexture(icon)
        if icon:find("Icons") then c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) else c.ic:SetTexCoord(0, 1, 0, 1) end
        c.label:SetText(c.joined and name or (name .. " |cffb0a080" .. L["(not joined)"] .. "|r"))
        c:SetWidth(math.ceil(c.label:GetStringWidth() or 60) + 98)
        c.tick:SetShown(c.joined and not self._skipChannels[key])
        c:SetAlpha(c.joined and 1 or 0.5)
        if x + c:GetWidth() > 580 then x = 104; y = y - 48 end
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", x, y)
        x = x + c:GetWidth() + 14
        c:Show()
    end
    -- The ad, in its well.
    local top = -y + 54
    f.well:ClearAllPoints(); f.well:SetPoint("TOPLEFT", 22, -top); f.well:SetPoint("RIGHT", f, "RIGHT", -22, 0)
    f.msg:SetText(full)
    local mh = math.max(60, math.ceil(f.msg:GetStringHeight() or 40) + 26)
    f.well:SetHeight(mh)
    local by = top + mh + 22
    f.post:ClearAllPoints(); f.post:SetPoint("TOPRIGHT", f, "TOP", -10, -by)
    f.later:ClearAllPoints(); f.later:SetPoint("TOPLEFT", f, "TOP", 10, -by)
    f.hint:ClearAllPoints(); f.hint:SetPoint("TOPLEFT", 24, -(by + 10)); f.hint:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    paintPost = function()
        paintLine()
        local live = 0
        for i = 1, #names do
            local c = f.chips[i]
            if c and c.joined and not self._skipChannels[c.key] then live = live + 1 end
        end
        if joined == 0 then
            f.hint:SetText(L["Join a channel to post the recruitment message."]); f.hint:Show(); f.post:Hide(); f.later:Hide()
        else
            f.hint:Hide(); f.post:Show(); f.later:Show()
            f.post:SetEnabled(live > 0)
        end
    end
    paintPost()
    f:SetHeight(by + 46 + 24)
    f:Show(); f:Raise()
    return f
end

-- The popup never covers a fight: not in combat, and not inside any instance (a dungeon, a raid, a
-- scenario, a battleground or an arena).
function Recruitment:_PopupBlocked()
    if InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) then return true end
    if IsInInstance then
        local inside = IsInInstance()
        if inside then return true end
    end
    return false
end

-- One that is already up goes away when a fight starts or an instance is entered.
do
    local guard = CreateFrame("Frame")
    guard:RegisterEvent("PLAYER_REGEN_DISABLED")
    guard:RegisterEvent("PLAYER_ENTERING_WORLD")
    guard:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    guard:SetScript("OnEvent", function()
        if Recruitment:_PopupBlocked() then
            if Recruitment.artPopup then Recruitment.artPopup:Hide() end
            if Recruitment.popupFrame then Recruitment.popupFrame:Hide() end
        end
    end)
end

function Recruitment:ShowSendPopup()
    if self:_PopupBlocked() then return end
    -- Nobody is asked to post a guild's ad outside it, nor a member past the rank the officers chose (#150).
    if not GuildOS:IsOnGuildDB() then return end
    if not GuildOS:CanRecruit() and not self:MemberMayPost() then return end

    -- Officers use their own config; members use the guild-broadcast config.
    local settings = self:_ActiveConfig()
    if GuildOS:CanRecruit() then
        if not settings or not settings.enabled then return end
    else
        if not settings or not settings.enabled or not settings.message or settings.message == "" then return end
    end
    local raw = settings.message
    if not raw or raw == "" then return end

    self:CreatePopupFrame()
    local f = self.popupFrame
    local PAD = 14

    -- Channel line.
    local names, joined = self:_ResolveChannels(settings)
    local chLabel = (#names > 0) and table.concat(names, ", ") or "-"
    f.channelLine:SetText(string.format(L["Post to channel: %s"], chLabel))
    -- The popup's skin can lay a panel over the body on some clients, and a font that did not take leaves the
    -- text unmeasured: draw the two lines above everything, and re-font any that came out empty (a member
    -- saw the box with only its buttons).
    local function drawn(fs, text, px)
        fs:SetDrawLayer("OVERLAY", 7)
        if text ~= "" and (fs:GetStringHeight() or 0) < 1 then
            fs:SetFont(STANDARD_TEXT_FONT, px, "")
            fs:SetText(text)
        end
    end
    drawn(f.channelLine, f.channelLine:GetText() or "", 11)

    -- Message preview == exactly what DoSendRecruitmentMessage will post (same
    -- source, same sanitize, same MSG_MAX cap), so the member consents to the
    -- real content with no hidden tail (a channel that hides raid icons gets it without
    -- their codes, issue #64). The frame auto-sizes to the wrapped text.
    local full = GuildOS:SanitizeUserText(self:ExpandFields(raw), self.MSG_MAX)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Panel then
        local okA, art = pcall(self._ArtPostPopup, self, names, full, joined)
        if okA and art then
            f:Hide()
            C_Timer.After(30, function() if art:IsShown() then art:Hide() end end)
            return
        end
        if not okA then GuildOS:Print("OutlawOS recruitment popup (art): " .. tostring(art)) end
    end
    f.msgText:SetText("\"" .. full .. "\"")
    drawn(f.msgText, f.msgText:GetText() or "", 12)

    -- Layout: size the frame to the wrapped message, then the button row (or the
    -- join-channel hint if nothing is joined).
    local y = 58 + math.max(f.msgText:GetStringHeight() or 14, 14) + 12
    if joined == 0 then
        f.hint:ClearAllPoints()
        f.hint:SetPoint("TOPLEFT", PAD, -y)
        f.hint:SetText(L["Join a channel to post the recruitment message."])
        f.hint:Show()
        y = y + math.max(f.hint:GetStringHeight() or 14, 14) + 12
        f.postBtn:Hide()
    else
        f.hint:Hide()
        f.postBtn:Show()
    end
    f:SetHeight(y + 26 + 14)
    f:Show()

    -- Auto-hide after 30s if not acted on.
    C_Timer.After(30, function()
        if self.popupFrame and self.popupFrame:IsShown() then
            self.popupFrame:Hide()
        end
    end)
end

----------------------------------------------------------------------
-- The ad's fill-ins: {guild}, {members}, {online} and {discord} are filled in as the ad goes out, from
-- this client's own guild data, so the saved text never goes stale. A field it does not know stays as typed.
----------------------------------------------------------------------
function Recruitment:ExpandFields(text)
    text = text or ""
    if text == "" or not text:find("{", 1, true) then return text end
    local total, online = 0, 0
    if GetNumGuildMembers then total, online = GetNumGuildMembers() end
    local db = GuildOS.db and GuildOS.db.recruitment or {}
    local fields = {
        guild   = (GetGuildInfo and GetGuildInfo("player")) or "",
        members = tostring(total or 0),
        online  = tostring(online or 0),
        discord = db.discord or "",
    }
    return (text:gsub("{(%a+)}", function(key) return fields[key] end))
end

-- The ad checklist: what the officer's ad says, checked against the four things a reader looks for.
-- The words are hints, not rules, so each line says what it looked for.
function Recruitment:AdChecklist(text)
    local expanded = self:ExpandFields(text or "")
    local t = expanded:lower()
    local function has(pat) return t:find(pat) ~= nil end
    local function word(w) return t:find("%f[%a]" .. w) ~= nil end
    return {
        { ok = has("whisper") or has("pst") or has("invite") or has("discord") or has("message me") or has("/w "),
          label = L["How to join: says whisper, PST, invite or Discord"] },
        { ok = has("level") or has("lvl") or has("all levels") or has("%d+%s*%-%s*%d+") or has("%d+%+"),
          label = L["Levels: says which levels it is for"] },
        { ok = word("mon") or word("tue") or word("wed") or word("thu") or word("fri") or word("sat")
            or word("sun") or word("weekend") or word("raid") or word("daily") or word("nightly") or word("weekly"),
          label = L["Schedule: says which days or raids run"] },
        { ok = #expanded <= self.MSG_MAX, label = L["Length: fits in one chat line"] },
    }
end

-- Each post that went out: when, as whom, and the channels it reached. Kept to the last 60.
local POST_LOG_MAX = 60
function Recruitment:_LogPost(channelNames)
    local db = GuildOS.db
    db.recruitPostLog = db.recruitPostLog or {}
    local log = db.recruitPostLog
    log[#log + 1] = { at = time(), by = (GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or "",
                      channels = channelNames or {} }
    while #log > POST_LOG_MAX do table.remove(log, 1) end
end

-- The last week: posts and the channels they reached, join requests, and how many were invited.
-- A join is not counted per channel: WoW does not say which channel a player read the ad in.
function Recruitment:Summary(now)
    now = now or time()
    local week = 7 * 86400
    local posts, perChannel, last = 0, {}, nil
    for _, p in ipairs((GuildOS.db and GuildOS.db.recruitPostLog) or {}) do
        last = p
        if now - (p.at or 0) <= week then
            posts = posts + 1
            for _, ch in ipairs(p.channels or {}) do perChannel[ch] = (perChannel[ch] or 0) + 1 end
        end
    end
    local requests, invited = 0, 0
    for _, r in pairs((GuildOS.db and GuildOS.db.joinRequests) or {}) do
        if now - (r.at or 0) <= week then requests = requests + 1 end
        if r.status == "invited" and now - (r.decidedAt or 0) <= week then invited = invited + 1 end
    end
    return { posts = posts, perChannel = perChannel, requests = requests, invited = invited, last = last }
end

----------------------------------------------------------------------
-- Actually send the message (called from the Postar button = hardware event).
----------------------------------------------------------------------
function Recruitment:DoSendRecruitmentMessage()
    if not IsInGuild() then return end

    -- Min send gap: refuse a send too soon after the last one. Covers reflexive
    -- rapid clicking and any forged low interval. Silent no-op when throttled.
    if not self:_CanSendNow(self._lastSendAt, GetTime(), self.SEND_MIN_GAP) then return end

    -- Officers use their own config; members use the guild-broadcast config.
    local settings = self:_ActiveConfig()
    if not settings then
        GuildOS:Print(L["|cffFF4444No recruitment data. Ask an officer to broadcast.|r"])
        return
    end
    local msg = settings.message
    if not msg or msg == "" then
        GuildOS:Print(L["|cffFF4444No recruitment message set.|r"])
        return
    end
    -- Sanitize before it ever reaches a public channel under the player's name:
    -- strip chat escapes (textures / unterminated colour / fake links) and cap
    -- at the SendChatMessage limit. Officer and member paths alike. Same cap the
    -- consent popup previewed, so the member posts exactly what they saw (minus raid-icon
    -- codes where the channel would show them as text, issue #64).
    msg = GuildOS:SanitizeUserText(self:ExpandFields(msg), self.MSG_MAX)
    if msg == "" then
        GuildOS:Print(L["|cffFF4444No recruitment message set.|r"])
        return
    end

    local sent, iconsOnly, posted = false, false, {}
    local sentTo = {}
    for _, saved in ipairs(settings.channels or {}) do
        local channelName = self:ChannelName(saved)
        local channelNum = self:_ChannelNum(channelName)
        -- One post per channel: the same one saved in two languages resolves to one number.
        -- A channel unticked on the post popup is skipped for this session.
        if channelNum and channelNum > 0 and not posted[channelNum] and not (self._skipChannels and self._skipChannels[channelName:lower()]) then
            posted[channelNum] = true
            -- Where the server hides raid icons, the copy goes without their codes (issue #64).
            local text = GuildOS.Compat.ChannelHidesRaidIcons(channelName, channelNum) and self:_StripRaidIcons(msg) or msg
            if text ~= "" then
                SendChatMessage(text, "CHANNEL", nil, channelNum)
                sent = true
                table.insert(sentTo, channelName)
            else
                iconsOnly = true
            end
        end
    end

    if sent then
        self._lastSendAt = GetTime()
        self.lastSend = GetTime()
        GuildOS.db.recruitLastPosted = time()   -- EKO patch: shown under the Recruiting strip
        self:_LogPost(sentTo)
        if GuildOS.RecruitEngagement then GuildOS.RecruitEngagement:RecordPost() end
        GuildOS:Print(L["Recruitment message sent!"])
    elseif iconsOnly then
        GuildOS:Print(L["|cffFF4444The message is only raid icons, which this channel does not show: nothing posted.|r"])
    else
        GuildOS:Print(L["|cffFF4444No valid channels found. Join a channel first.|r"])
    end
end

----------------------------------------------------------------------
-- Right-click guild invite (slash command based - no dropdown hook to avoid taint)
-- Usage: /outlawos invite PlayerName
----------------------------------------------------------------------
function Recruitment:HookChatInvite()
    -- No dropdown hooks - they cause taint errors.
    -- Guild invite is available via /outlawos invite <name>
end

----------------------------------------------------------------------
-- Slash command handler
----------------------------------------------------------------------
function Recruitment:HandleCommand(args)
    local cmd = args[1]
    -- The settings exist once an officer's client has started recruitment; a member's never
    -- has, and every branch below but `invite` reads them.
    if not GuildOS.db.recruitment and cmd and cmd ~= "invite" then
        GuildOS:Print(GuildOS:IsFeatureEnabled("recruitment") and L["Recruitment settings are available to officers after login."]
            or L["The Recruitment module is off. Turn it on in Settings > Modules."])
        return
    end

    if cmd == "on" or cmd == "start" then
        self:StartAutoRecruit()
    elseif cmd == "off" or cmd == "stop" then
        self:StopAutoRecruit()
    elseif cmd == "msg" or cmd == "message" then
        table.remove(args, 1)
        local newMsg = table.concat(args, " ")
        local problem = newMsg ~= "" and Recruitment.ChatTextProblem(newMsg)
        if problem then
            GuildOS:Print(problem)
        elseif newMsg and newMsg ~= "" then
            GuildOS.db.recruitment.message = newMsg
            Recruitment:MarkEdited()
            GuildOS:Print(L["Recruitment message set to: |cffFFFFFF"] .. newMsg .. "|r")
        else
            GuildOS:Print(L["Current message: |cffFFFFFF"] .. (GuildOS.db.recruitment.message or L["(empty)"]) .. "|r")
        end
    elseif cmd == "interval" then
        local secs = tonumber(args[2])
        if secs and secs >= 60 then
            GuildOS.db.recruitment.interval = secs
            Recruitment:MarkEdited()
            GuildOS:Print(string.format(L["Recruitment interval set to |cffFFFFFF%ds|r."], secs))
            -- Restart if active. StartAutoRecruit replaces the ticker itself: going through
            -- StopAutoRecruit would switch the guild's recruitment off (enabled = false, a
            -- disabled ad broadcast) whenever the start then refused, as with the module off.
            if GuildOS.db.recruitment.enabled then
                -- With the module off the start refuses, so the silent ticker takes the new
                -- period here, or it would come back on at the old one.
                if self.ticker and not GuildOS:IsFeatureEnabled("recruitment") then
                    self.ticker:Cancel()
                    self.ticker = C_Timer.NewTicker(secs, function() self:_OfficerTick() end)
                end
                self:StartAutoRecruit()
            end
        else
            GuildOS:Print(L["Usage: /outlawos recruit interval <seconds> (min 60)"])
        end
    elseif cmd == "channel" then
        local action = args[2]
        local chName = args[3]
        if action == "add" and chName then
            if self:AddChannel(GuildOS.db.recruitment.channels, chName) then
                GuildOS:Print(L["Added channel: |cffFFFFFF"] .. chName .. "|r")
            else
                GuildOS:Print(L["Already posting to: |cffFFFFFF"] .. chName .. "|r")
            end
        elseif action == "remove" and chName then
            if self:RemoveChannel(GuildOS.db.recruitment.channels, chName) then
                GuildOS:Print(L["Removed channel: |cffFFFFFF"] .. chName .. "|r")
            else
                GuildOS:Print(L["Channel not found: "] .. chName)
            end
        elseif action == "list" then
            local list = table.concat(GuildOS.db.recruitment.channels, ", ")
            GuildOS:Print(L["Channels: |cffFFFFFF"] .. (list ~= "" and list or L["(none)"]) .. "|r")
        else
            GuildOS:Print(L["Usage: /outlawos recruit channel <add|remove|list> [name]"])
        end
    elseif cmd == "status" then
        local s = GuildOS.db.recruitment
        local status = s.enabled and L["|cff4CFF4CON|r"] or L["|cffFF4444OFF|r"]
        local wStatus = s.welcomeEnabled and L["|cff4CFF4CON|r"] or L["|cffFF4444OFF|r"]
        GuildOS:Print(L["--- Recruitment Status ---"])
        GuildOS:Print(L["Active: "] .. status)
        GuildOS:Print(string.format(L["Interval: |cffFFFFFF%ds|r"], s.interval))
        GuildOS:Print(L["Channels: |cffFFFFFF"] .. table.concat(s.channels, ", ") .. "|r")
        GuildOS:Print(L["Message: |cffFFFFFF"] .. s.message .. "|r")
        GuildOS:Print(L["Welcome: "] .. wStatus)
        GuildOS:Print(L["Welcome msg: |cffFFFFFF"] .. s.welcomeMessage .. "|r")
        GuildOS:Print(L["Discord: |cffFFFFFF"] .. s.discord .. "|r")
    elseif cmd == "welcome" then
        local sub = args[2]
        if sub == "on" then
            GuildOS.db.recruitment.welcomeEnabled = true
            GuildOS:Print(L["Welcome message |cff4CFF4Cenabled|r."])
        elseif sub == "off" then
            GuildOS.db.recruitment.welcomeEnabled = false
            GuildOS:Print(L["Welcome message |cffFF4444disabled|r."])
        elseif sub == "msg" then
            table.remove(args, 1)
            table.remove(args, 1)
            local newMsg = table.concat(args, " ")
            local problem = newMsg ~= "" and Recruitment.ChatTextProblem(newMsg)
            if problem then
                GuildOS:Print(problem)
            elseif newMsg and newMsg ~= "" then
                GuildOS.db.recruitment.welcomeMessage = newMsg
                GuildOS:Print(L["Welcome message set to: |cffFFFFFF"] .. newMsg .. "|r")
            else
                GuildOS:Print(L["Current: |cffFFFFFF"] .. GuildOS.db.recruitment.welcomeMessage .. "|r")
            end
        else
            GuildOS:Print(L["Usage: /outlawos recruit welcome <on|off|msg> [text]"])
        end
    elseif cmd == "discord" then
        local link = args[2]
        if link and link ~= "" then
            GuildOS.db.recruitment.discord = link
            GuildOS:Print(L["Discord link set to: |cffFFFFFF"] .. link .. "|r")
        else
            GuildOS:Print(L["Discord: |cffFFFFFF"] .. GuildOS.db.recruitment.discord .. "|r")
        end
    elseif cmd == "invite" then
        local target = args[2]
        if target and target ~= "" then
            if not CanGuildInvite() then
                GuildOS:Print(L["|cffFF4444You don't have permission to invite.|r"])
                return
            end
            if GuildOS.Compat.GuildInvite(target) then
                -- Counted by the GuildInvite hook in RosterLog (_RememberInvite), so not again here.
                GuildOS:Print(L["Guild invite sent to |cffFFFFFF"] .. target .. "|r.")
            end
        else
            GuildOS:Print(L["Usage: /outlawos recruit invite <PlayerName>"])
        end
    else
        GuildOS:Print(L["|cffFFD700Recruitment commands:|r"])
        GuildOS:Print("  /outlawos recruit on/off")
        GuildOS:Print("  /outlawos recruit status")
        GuildOS:Print("  /outlawos recruit msg <text>")
        GuildOS:Print("  /outlawos recruit interval <seconds>")
        GuildOS:Print("  /outlawos recruit channel add/remove/list <name>")
        GuildOS:Print("  /outlawos recruit welcome on/off/msg <text>")
        GuildOS:Print("  /outlawos recruit discord <link>")
        GuildOS:Print("  /outlawos recruit invite <PlayerName>")
    end
end

----------------------------------------------------------------------
-- Welcome message for new guild members
----------------------------------------------------------------------
function Recruitment:RegisterWelcomeEvent()
    -- Track guild roster to detect new joins
    self._knownMembers = {}
    self._rosterReady = false
    self._welcomedRecently = {}
    self._welcomeIntents   = {}  -- [memberName] = { [officerName] = true, ... }

    -- Build initial roster snapshot
    local function SnapshotRoster()
        local members = {}
        local numMembers = GetNumGuildMembers() or 0
        for i = 1, numMembers do
            local fullName = GetGuildRosterInfo(i)
            if fullName then
                local shortName = fullName:match("^([^-]+)") or fullName
                members[shortName] = true
            end
        end
        return members
    end

    -- Initialize roster snapshot after a delay (guild data needs to load)
    C_Timer.After(8, function()
        Recruitment._knownMembers = SnapshotRoster()
        Recruitment._rosterReady = true
    end)

    local frame = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(frame, "CHAT_MSG_SYSTEM")
    frame:SetScript("OnEvent", function(_, event, msg)
        if GuildOS.Compat.IsSecret(msg) then return end  -- chat in lockdown: nothing readable
        if event ~= "CHAT_MSG_SYSTEM" then return end
        if not IsInGuild() then return end
        if not Recruitment._rosterReady then return end

        -- Detect "%s has joined the guild." ("%s" or a numbered "%1$s", #160)
        local args = GuildOS:MatchFormat(msg, ERR_GUILD_JOIN_S)
        local newMember = args and args[1]

        -- Fallback patterns for PT/EN clients
        if not newMember then
            newMember = msg:match("(.+) entrou na guilda%.")
                     or msg:match("(.+) has joined the guild%.")
        end

        if not newMember then return end

        -- Don't act on our own join.
        local myName = GuildOS.Compat.PlayerName()
        if newMember == myName then return end

        -- Credit a recruitment join to whoever invited this player. This runs
        -- regardless of the welcome feature (engagement tracking is independent);
        -- RecordJoin only credits when THIS client has a matching pending invite.
        if GuildOS.RecruitEngagement then GuildOS.RecruitEngagement:RecordJoin(newMember) end

        -- The welcome message itself is opt-in and gated separately.
        if not GuildOS.db.recruitment.welcomeEnabled then return end

        -- Dedup: if already handled on this client, skip
        if Recruitment._welcomedRecently[newMember] then return end
        Recruitment._welcomedRecently[newMember] = true
        C_Timer.After(90, function()
            Recruitment._welcomedRecently[newMember] = nil
            Recruitment._welcomeIntents[newMember]  = nil
        end)

        -- Add to known members
        Recruitment._knownMembers[newMember] = true

        -- Phase 1: broadcast intent immediately so all online officers can collect intents.
        -- After 2 seconds the officer with the lexicographically lowest name wins and sends.
        -- This is deterministic across all clients — no race condition.
        Recruitment._welcomeIntents[newMember] = Recruitment._welcomeIntents[newMember] or {}
        Recruitment._welcomeIntents[newMember][myName] = true

        if GuildOS.CommSystem then
            GuildOS.CommSystem:SendMessage(
                GuildOS.CommSystem.MSG_TYPES.WELCOME_INTENT, newMember, nil, "NORMAL")
        end

        C_Timer.After(2, function()
            -- Already suppressed by a WC claim from another officer?
            if Recruitment._welcomedRecently[newMember .. "_sent"] then return end

            -- Tiebreak: lowest name alphabetically among intents wins
            local intents = Recruitment._welcomeIntents[newMember] or {}
            local winner = myName
            for name in pairs(intents) do
                if name < winner then winner = name end
            end
            if winner ~= myName then return end  -- someone else wins

            Recruitment._welcomedRecently[newMember .. "_sent"] = true

            if GuildOS.CommSystem then
                GuildOS.CommSystem:SendMessage(
                    GuildOS.CommSystem.MSG_TYPES.WELCOME_CLAIM, newMember, nil, "NORMAL")
            end

            local settings = GuildOS.db.recruitment
            local welcomeMsg = settings.welcomeMessage
            if welcomeMsg and welcomeMsg ~= "" then
                if GuildOS.Compat.NeedsClick() then
                    -- Forever drops a line sent from this timer: the officer's click sends it (#61).
                    -- The claim above already went out, so the other officers stand down: the
                    -- popup stays up until this officer sends or dismisses it.
                    Recruitment:QueueWelcome(newMember)
                else
                    Recruitment:SendWelcomeText(welcomeMsg, newMember)
                end
            end
        end)
    end)
end

----------------------------------------------------------------------
-- New-zone nudge (EKO): a recruiter who walks into a new zone gets a small popup offering to post
-- the recruitment message to General. The click is the send (Forever needs a click for channel
-- chat). Never in combat, instances, dead, or a vehicle; at most one every few minutes; off switch
-- in Settings and /eko zoneprompt.
----------------------------------------------------------------------
Recruitment.ZONE_PROMPT_GAP = 180   -- seconds between two nudges

local function zoneOff()
    local d = GuildOS.EKO and GuildOS.EKO.DB and GuildOS.EKO:DB()
    return d and d.noZonePrompt
end

-- The General channel's number: its name carries the zone ("General - Elwynn Forest").
function Recruitment:_GeneralChannel()
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local id, name = list[i], list[i + 1]
        if type(name) == "string" and name:lower():find("^general") then return id, name end
    end
end

function Recruitment:PostToGeneral()
    if not self:_CanSendNow(self._lastSendAt, GetTime(), self.SEND_MIN_GAP) then return end
    local settings = self:_ActiveConfig()
    local msg = settings and settings.message
    if not msg or msg == "" then
        GuildOS:Print(L["|cffFF4444No recruitment message set.|r"])
        return
    end
    msg = GuildOS:SanitizeUserText(self:ExpandFields(msg), self.MSG_MAX)
    msg = self:_StripRaidIcons(msg)   -- General shows icon codes as text
    if msg == "" then return end
    local id, cname = self:_GeneralChannel()
    if not id then
        GuildOS:Print("|cffFF4444You are not in the General channel here. Join it first.|r")
        return
    end
    SendChatMessage(msg, "CHANNEL", nil, id)
    self._lastSendAt = GetTime()
    self.lastSend = GetTime()
    GuildOS.db.recruitLastPosted = time()
    if self._LogPost then self:_LogPost({ "General" }) end
    if GuildOS.RecruitEngagement then GuildOS.RecruitEngagement:RecordPost() end
    GuildOS:Print(L["Recruitment message sent!"])
    self:_WatchEcho(id, cname)
end

-- The game shows your own channel message back to you a moment after it goes out. If it doesn't, the server
-- dropped it (a channel still moving to the new zone, chat throttle, a muted channel): say so instead of leaving
-- "sent" standing, and name the channel that was used.
function Recruitment:_WatchEcho(id, cname)
    if not (C_Timer and C_Timer.After and CreateFrame) then return end
    local me = (UnitName and UnitName("player") or ""):lower()
    local got = false
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_CHANNEL")
    f:SetScript("OnEvent", function(_, _, _, author, _, _, _, _, _, chanNum)
        local who = tostring(author or ""):match("^([^-]+)") or ""
        if who:lower() == me and (chanNum == nil or tonumber(chanNum) == id) then got = true end
    end)
    C_Timer.After(4, function()
        f:UnregisterAllEvents(); f:SetScript("OnEvent", nil)
        if not got then
            GuildOS:Print("|cffFFAA33I didn't see your message appear in " .. tostring(cname or "General") .. " (channel " .. tostring(id)
                .. "). The server may have dropped it. Wait a moment and try again, or check that the channel is on in your chat window settings.|r")
        end
    end)
end

function Recruitment:ShowZonePrompt(zone)
    local f = self.zoneFrame
    if not f then
        f = CreateFrame("Frame", "OutlawOSZonePrompt", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(300, 78)
        f:SetPoint("TOP", UIParent, "TOP", 0, -150)
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.08, 0.06, 0.04, 0.92)
        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.text:SetPoint("TOP", 0, -10)
        f.text:SetWidth(280)
        f.post = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        f.post:SetSize(130, 22)
        f.post:SetPoint("BOTTOMLEFT", 14, 10)
        f.post:SetText("Post to General")
        f.post:SetScript("OnClick", function() f:Hide(); Recruitment:PostToGeneral() end)
        f.skip = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        f.skip:SetSize(90, 22)
        f.skip:SetPoint("BOTTOMRIGHT", -14, 10)
        f.skip:SetText("Not now")
        f.skip:SetScript("OnClick", function() f:Hide() end)
        self.zoneFrame = f
    end
    f.text:SetText("New zone: " .. tostring(zone) .. "\nRecruit here?")
    f:Show()
    f._token = (f._token or 0) + 1
    local tok = f._token
    C_Timer.After(25, function() if f._token == tok then f:Hide() end end)
end

function Recruitment:ZoneChanged()
    if zoneOff() then return end
    if not IsInGuild() or not GuildOS:IsOnGuildDB() or not GuildOS:CanRecruit() then return end
    if InCombatLockdown() or UnitIsDeadOrGhost("player") or IsInInstance() then return end
    if UnitInVehicle and UnitInVehicle("player") then return end
    local settings = self:_ActiveConfig()
    if not settings or not settings.message or settings.message == "" then return end
    local zone = GetRealZoneText() or GetZoneText()
    if not zone or zone == "" or zone == self._lastZonePrompt then return end
    local now = GetTime()
    if self._lastZoneAt and (now - self._lastZoneAt) < self.ZONE_PROMPT_GAP then return end
    self._lastZonePrompt, self._lastZoneAt = zone, now
    self:ShowZonePrompt(zone)
end

local zoneEvt = CreateFrame("Frame")
zoneEvt:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zoneEvt:SetScript("OnEvent", function()
    C_Timer.After(4, function() Recruitment:ZoneChanged() end)   -- let the loading screen and channels settle
end)
