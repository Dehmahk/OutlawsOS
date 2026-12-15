----------------------------------------------------------------------
-- Guild OS - Core
-- Global namespace bootstrap, database lifecycle, event handling.
-- Constants are defined in Core/Config.lua (loaded first).
----------------------------------------------------------------------
local ADDON_NAME, ns = ...

-- Safety net: Config.lua should have run first, but guard defensively.
_G.GuildOS = _G.GuildOS or {}

-- Attach the file-local namespace table (only accessible from this file)
GuildOS.ns = ns

local L = GuildOS.L

----------------------------------------------------------------------
-- Session state (runtime-only, never persisted)
----------------------------------------------------------------------
GuildOS.State = {
    comm        = { lastBroadcast = 0, pendingMessages = {} },
    lootMaster  = {},
    recruitment = {},
    raid        = {},
    consumables = {},
    raidCD      = { state = {}, members = {} },
    errors      = {},  -- session error ring (see GuildOS:RecordError / /outlawos errors)
    -- What failed to start (GuildOS:RunStartup) and what this client lacks
    -- (GuildOS:RecordMissing). Feeds /outlawos errors and the login line.
    startup     = { failed = {}, failedFeatures = {}, stacks = {} },
    missing     = {},
    perf        = { rows = {} },              -- GuildOS.Perf: calls and ms per label (issue #324)
    coalesce    = { at = {}, waiting = {} },  -- GuildOS:Coalesce: last run and the call held, per name
}

-- Confirmation dialogs, by name, in StaticPopup's own field names. Shown by GuildOS:ShowDialog
-- (UI/Helpers.lua) in GuildOS's own frame, never by StaticPopup (#315).
GuildOS.Dialogs = {}

----------------------------------------------------------------------
-- Database defaults
----------------------------------------------------------------------
local DB_DEFAULTS = {
    version = 1,
    members = {},    -- [name-realm] = { gear, professions, attunements, ... }
    settings = {
        sortBy = "level",
        sortAsc = false,
        showOffline = true,
        minimap = { hide = false },
        hijackGuildButton = true,  -- guild micro button / "J" opens Guild OS (opt-out in General)
        itemTooltip = "always",    -- guild lines on item tooltips: "always", "shift" or "off"
        officerMaxRank = 1,  -- rank indexes 0..officerMaxRank are officers (GM + rank 1 by default)
        -- Web companion. Off until someone turns it on: the export carries the
        -- whole guild's gear, attunements and attendance, and a guild that does
        -- not use the site should not have that one mistyped command away.
        companion = false,
        modules = {
            raidTracker = true,
            lootTracker = true,
            lootMaster = true,
            consumableChecker = true,
            recruitment = true,
            trialTracker = true,
            officerNotes = true,
            commSystem = true,
            guildManager = true,
        },
    },
    myData = {},
    lastSync = 0,
    guildWishlists = {},  -- [lowerName] = { name, class, wishlist = {} }
    lootPrios = {},       -- [itemId(num)] = { {name, class, order}, ... } officer-set priorities
    raidTracker = {
        sessions = {},
        attendance = {},
        currentGroupTag = "",
        deletedSessions = {},  -- [sessionID] = true; permanent tombstone set
        mergedSessions = {},   -- [sessionID] = id it was folded into here; never sent (issue #197)
    },
    lootHistory = {},
    lootMaster = {
        rollDuration = 30,
        autoAnnounce = true,
        wishlistOnlyMode = false,
        awardHistory = {},
        disenchanter = "",
    },
    officerNotes = {},
    managementLog = {},  -- leadership action log (ring buffer; capped in GuildManager)
    firstSeen = {},      -- [playerKey] = timestamp first observed by GuildOS
    trials = {},
    altLinks = {},  -- [altKey] = mainKey  (officer-maintained, for account-wide attunement propagation)
    altStamps = {}, -- [altKey] = time that link last changed; a removal keeps its time (see MergeAltLinks)
    consumableChecks = { lastResults = {} },
    wishlists = {},   -- [charKey] = [{ itemId, itemLink, order, isOffspec }] — per-character wishlists
    cores = {},       -- [coreName] = { lootMaster, attendance, points, members }
}

----------------------------------------------------------------------
-- Event frame
----------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
eventFrame:RegisterEvent("PLAYER_GUILD_UPDATE")
-- pcall: a client that lacks an event raises on it (Compat.RegisterEvent, which loads later), and this
-- frame drives the whole addon.
pcall(eventFrame.RegisterEvent, eventFrame, "UI_SCALE_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "DISPLAY_SIZE_CHANGED")

-- Borders and rules are one screen pixel at the scale they were drawn at (#369): size them again a
-- frame after a scale change, once UIParent has taken it in its own handler for the same event.
local function refreshHairlines()
    C_Timer.After(0, function() if GuildOS.UI then GuildOS.UI:RefreshHairlines() end end)
end

eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addon = ...
        if addon == ADDON_NAME then
            GuildOS:Initialize()
        end
    elseif event == "PLAYER_LOGIN" then
        GuildOS:OnLogin()
    elseif event == "PLAYER_ENTERING_WORLD" then
        local isInitialLogin, isReloadingUi = ...
        if isInitialLogin or isReloadingUi then refreshHairlines() end
        GuildOS:OnEnterWorld(isInitialLogin, isReloadingUi)
    elseif event == "GUILD_ROSTER_UPDATE" then
        GuildOS:OnGuildRosterUpdate()
    elseif event == "PLAYER_GUILD_UPDATE" then
        GuildOS:OnGuildRosterUpdate()
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        refreshHairlines()
    end
end)

----------------------------------------------------------------------
-- Initialization
----------------------------------------------------------------------
function GuildOS:Initialize()
    -- WoW leaves a SavedVariable nil until it is first written.
    -- A client that saves this as OutlawOS reads OutlawOS.lua, not the GuildOS.lua the old folder wrote.
    -- An empty database on the first run is how that shows, so say how to bring the old data over.
    if not GuildOSDB then
        GuildOSDB = {}
        self.freshDB = true
    end

    -- The interface style is the account's, and is settled before anything is drawn (#122).
    if self.Style then self.Style:Resolve() end

    self.Compat.RegisterAddonPrefix(self.PREFIX)

    -- The old folder next to this one: both would run on the same data.
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if ADDON_NAME == "OutlawOS" and type(isLoaded) == "function" and isLoaded("GuildOS") and not _G.GuildOSBridge then
        C_Timer.After(5, function()
            self:Print("|cffFF6060The old GuildOS folder is still installed next to OutlawOS.|r Log out, delete Interface\\AddOns\\GuildOS, and start the game again.")
        end)
    elseif self.freshDB then
        C_Timer.After(8, function()
            self:Print("OutlawOS starts with empty data. If you used GuildOS before: log out, copy WTF\\Account\\<your account>\\SavedVariables\\GuildOS.lua to OutlawOS.lua in the same folder, then delete the GuildOS addon folder and log back in.")
        end)
    end

    self:Print("v" .. self.VERSION .. " |cffFFD700by Chehul|r, rehauled by |cffFFD700Vyctoria|r" .. L[" loaded. Type |cffFFD700/outlawos|r to open."])
end

----------------------------------------------------------------------
-- Per-guild DB resolution
----------------------------------------------------------------------
-- The realm a db key is made with, and a guild's db key, "<guild>-<realm>": the one place each is built.
-- On retail a guild spans connected realms, so it is the guild's home realm (`GuildOS:GuildRealm`):
-- one guild, one database, whichever of its realms a character is on (ADR-0026).
local function dbRealm()
    -- EKO patch: on WoW: Forever the client sometimes reports a blank realm at login,
    -- which made GuildOS load an empty "Eastern Kingdoms Outlaws-" save. Fall back to our realm.
    local realm = GuildOS:GuildRealm()
    if not realm or realm == "" then
        realm = "CAMWOW US2 Realm 7 PvE"
        -- EKO patch: officers are told once, so a blank realm never goes unnoticed. Everyone else
        -- is left alone: the fallback is harmless and the red text only worried people.
        if not GuildOS._ekoRealmWarned then
            GuildOS._ekoRealmWarned = true
            GuildOS.Compat.After(10, function()
                if GuildOS:IsOfficer() then
                    GuildOS:Print("EKO: the game reported a blank realm name, so OutlawOS used the guild's normal save. Nothing to fix unless data looks missing.")
                end
            end)
        end
    end
    return realm
end
local function guildDBKey(guildName) return guildName .. "-" .. dbRealm() end

-- A WoW: Forever client that once reported a blank realm saved the guild under "<guild>-" (no realm).
-- dbRealm never loads that key any more, so it is dead weight (1.3 MB for Eastern Kingdoms Outlaws). Before
-- it goes, any crafter's recipes the real save lacks are copied over (a member may not have opened their
-- profession since). Everything else in it was checked to belong to people who have left the guild.
function GuildOS:DropBlankRealmCopy(dbKey)
    local guildName = GetGuildInfo("player")
    if type(guildName) ~= "string" or guildName == "" then return end
    local oldKey = guildName .. "-"
    if oldKey == dbKey then return end
    local old = GuildOSDB[oldKey]
    if type(old) ~= "table" then return end
    local db = GuildOSDB[dbKey]
    if type(db) ~= "table" then return end
    local copied = 0
    if type(old.recipes) == "table" then
        db.recipes = db.recipes or {}
        local byShort = {}
        for key in pairs(db.recipes) do byShort[(tostring(key):match("^([^-]+)") or tostring(key)):lower()] = key end
        for key, profs in pairs(old.recipes) do
            if type(profs) == "table" then
                local mineKey = byShort[(tostring(key):match("^([^-]+)") or tostring(key)):lower()]
                if not mineKey then
                    -- under the key the save uses for that member ("Name-Realm"), or the roster takes it for someone gone
                    local k2 = (self.LocalMemberKey and self:LocalMemberKey(key)) or key
                    db.recipes[k2] = profs; copied = copied + 1
                else
                    local mine = db.recipes[mineKey]
                    if type(mine) == "table" then
                        for prof, list in pairs(profs) do
                            if type(list) == "table" and #list > 0 and (type(mine[prof]) ~= "table" or #mine[prof] == 0) then
                                mine[prof] = list; copied = copied + 1
                            end
                        end
                    end
                end
            end
        end
    end
    GuildOSDB[oldKey] = nil
    if GuildOSDB._snapshots then GuildOSDB._snapshots[oldKey] = nil end
    self.Compat.After(12, function()
        if self:IsOfficer() then
            self:Print(string.format("Cleaned up an old copy of the guild's data saved under a blank realm name (%d recipe lists kept).", copied))
        end
    end)
end

function GuildOS:ResolveGuildDB()
    local realmName = dbRealm()
    local dbKey, guilded
    if IsInGuild() then
        local guildName = GetGuildInfo("player")
        if not guildName then return false end  -- in a guild but name not ready; caller retries
        dbKey = guildDBKey(guildName)
        guilded = true
    else
        -- Guildless: boot against a per-realm fallback DB so the mesh, recruitment
        -- finder, minimap and commands still work. Guild-scoped data just stays
        -- empty, and the player switches to the real guild DB once they join one.
        dbKey = "_noguild-" .. realmName
        guilded = false
    end

    -- Already resolved to this key
    if self.guildKey == dbKey and self.db then
        self.isGuilded = guilded
        return true
    end

    -- Migration from the pre-guild-keyed flat structure. Only meaningful when
    -- guilded, so legacy data lands under the real guild key (never _noguild);
    -- a guildless boot leaves _dbVersion untouched so a later guilded boot migrates.
    if guilded and not GuildOSDB._dbVersion then
        if GuildOSDB.version or GuildOSDB.members or GuildOSDB.settings then
            local oldData = {}
            for k, v in pairs(GuildOSDB) do
                oldData[k] = v
            end
            wipe(GuildOSDB)
            GuildOSDB[dbKey] = oldData
        end
        GuildOSDB._dbVersion = 2
    end

    if not GuildOSDB[dbKey] then
        GuildOSDB[dbKey] = {}
    end

    -- Apply defaults
    local guildDB = GuildOSDB[dbKey]
    for k, v in pairs(DB_DEFAULTS) do
        if guildDB[k] == nil then
            if type(v) == "table" then
                guildDB[k] = self:DeepCopy(v)
            else
                guildDB[k] = v
            end
        end
    end

    -- Every guildless character on the account and realm shares this db. A guild's recruitment ad
    -- that reached it (a character who joined mid-session stays on it until the next login) made the
    -- next character with no guild at all be asked to post it (#150): it never stays here.
    if not guilded then guildDB.guildRecruitment = nil end

    -- the recipes are packed on disk (Professions.PackRecipes, 1.53.00): opened back before anything reads them
    if self.Professions and self.Professions.UnpackRecipes then pcall(self.Professions.UnpackRecipes, guildDB) end
    self.db = guildDB
    self.guildKey = dbKey
    self.isGuilded = guilded
    if guilded then pcall(self.DropBlankRealmCopy, self, dbKey) end
    return true
end

-- True while this character is in the guild whose db is loaded. The db is resolved at login only:
-- a character who joins, leaves or changes guild mid-session keeps the old one until the next, and
-- one guild's data must not be written into another's, nor into the guildless db (#150).
function GuildOS:IsOnGuildDB()
    if not (IsInGuild() and self.isGuilded) then return false end
    local name = GetGuildInfo("player")
    return name ~= nil and guildDBKey(name) == self.guildKey
end

function GuildOS:OnLogin()
    -- Boots whether or not we're in a guild: ResolveGuildDB falls back to a
    -- guildless DB so the mesh + recruitment finder + minimap still work.
    -- A false return only means "in a guild but the name isn't ready yet".
    if not self:ResolveGuildDB() then
        local attempts = 0
        local function tryResolve()
            attempts = attempts + 1
            if GuildOS:ResolveGuildDB() then
                GuildOS:InitModules()
                return
            end
            if attempts < 5 then
                C_Timer.After(2, tryResolve)
            else
                GuildOS:Print(L["|cffFF4444Could not load guild info. Try /reload.|r"])
            end
        end
        C_Timer.After(2, tryResolve)
        return
    end

    self:InitModules()
end

----------------------------------------------------------------------
-- Module start-up list. Order matters (DataCollector before the sync that
-- reads it), so this is a list, not a set. Per entry:
--   [1]      module name under GuildOS
--   feature  Settings toggle that can switch the module off
--   ui       window the module backs: if the module fails to start, the
--            window refuses to open instead of erroring while it builds
--   method   start function, when it is not Initialize
--   after    second function, run only when the first one succeeded
----------------------------------------------------------------------
local MODULE_START = {
    { "DataCollector" },
    { "AttunementTracker" },
    { "SyncService" },
    { "Alliance", ui = "alliance" },
    { "AllianceSync" },
    { "AllianceChat" },
    -- The alliance set in the guild info, its hidden channel and the allied /g (issues #344, #348).
    { "AllianceLink" },
    { "AllianceObserver" },
    { "GuildChat" },
    -- Officers, Co-GM and GM: guild chat by speaker, for the Toolkit's Chat Lookup.
    { "ChatLookup" },
    { "RosterLog" },
    { "JoinRelay" },
    { "BanList" },
    { "CommSystem", feature = "commSystem" },
    { "Wishlist", ui = "wishlist" },
    { "SoftRes" },
    { "CoreManager" },
    { "RaidTracker", feature = "raidTracker", ui = "raids" },
    { "LootTracker", feature = "lootTracker" },
    { "LootMaster", feature = "lootMaster", ui = "loot" },
    -- The night's plan from the site, shown out of combat (issue #296).
    { "RaidPlan" },
    { "Points", feature = "points", ui = "dkp" },
    -- Retail only (issue #185): the loot council by trade; the module does not exist elsewhere.
    { "TradeCouncil" },
    { "Digest" },
    -- Catch-up line at login, saved-data size scan.
    { "Upkeep" },
    { "Bulletin" },
    -- The guild bank (issue #380): where the client has one.
    { "GuildBank", feature = "bank", ui = "bank" },
    { "GuildBankCleanup", feature = "bank" },
    { "CallToArms" },
    { "Polls" },
    { "Calendar" },
    -- Winter Veil Secret Santa (1.51.55): every member holds the event and passes it on.
    { "WinterVeil", season = true },
    -- Lunar New Year (2027): envelopes, lantern wishes, the elder passport and fortunes.
    { "LunarNewYear", season = true },
    -- Love Is in the Air (2027): Secret Admirer valentines.
    { "LoveIsInTheAir", season = true },
    -- Outlaws' New Year (Dec 27, 2026 to Jan 3, 2027): toasts, resolutions, the year in review and daily challenges.
    { "NewYear", season = true },
    -- Outlaws' Egg Hunt (Noblegarden, Mar 20 to 29, 2027): riddle eggs, painted egg trades, the garden.
    { "EggHunt", season = true },
    -- Children's Week (May 3 to 10, 2027) and the Midsummer Fire Festival (Jun 21 to Jul 5), on FestKit.
    { "ChildrensWeek", season = true },
    { "Midsummer", season = true },
    -- What OutlawBot and the Companion read (1.51.61): written at /reload and logout.
    { "OutlawExport" },
    { "Milestones" },
    -- WoW: Forever only (issue #205): what happened to me, for the guild's feed on guildos.me.
    { "Journal", feature = "journal" },
    -- WoW: Forever only (issue #208): the guild's founding and its founding members.
    { "Founding", feature = "founding" },
    -- WoW: Forever only (issue #217): the guild's setup, for its GM and officers.
    { "Activation" },
    -- WoW: Forever only (issue #210): a clear of a new dungeon, into my journal.
    { "DungeonLog", feature = "journal" },
    { "ConsumableChecker", feature = "consumableChecker" },
    { "SpecChecker" },
    -- Retail only (issue #187): my keystone, rating and vault, carried by the member broadcast.
    { "MythicPlus" },
    { "GuildAnalytics" },
    { "Mentions" },
    { "NoteCommand" },
    { "LevelQuery" },
    { "LFGBoard" },
    -- The groups being formed (issue #341). After the board, whose listings and cooldown line it shares.
    { "Groups" },
    { "GuildMap" },
    { "PugInspector" },
    { "RecipeTracker", ui = "recipes" },
    { "CraftNet" },
    -- Craft orders (issue #389): ask the guild's crafters to make an item, deliver by trade or mail.
    { "CraftOrders", ui = "recipes" },
    -- WoW: Forever only (issue #31); on Anniversary the module does not exist and is skipped.
    { "Professions" },
    { "ProfSync" },
    -- WoW: Forever only (issue #37): the look, read in the barber's chair.
    { "Look" },
    { "RecruitBeacon" },
    -- WoW: Forever and retail: the whisper gossip. After RecruitBeacon, whose handler feeds it.
    { "ChehulGossip" },
    -- WoW: Forever and retail: the request to join a guild, from both sides. After the gossip, whose prefix it rides.
    { "JoinRequests" },
    -- Recruiters and officers say they are online (ChehulOnline), for the guildless screen.
    { "OnlineLeaders" },
    -- Applicant tracker: the stage, claim, notes and checklist of each join request, shared by the officers.
    { "RecruitTracker" },
    -- The recruit info text at the bottom of the Recruiting tab, edited by rank and shared by the sync.
    { "RecruitInfo" },
    -- Who did not answer a ready check: the popup when the check ends.
    { "ReadyCheckWatch" },
    -- WoW: Forever and retail: lights the minimap button on the first guild a character with no guild hears.
    { "GuildFinder" },
    -- Leaves the channel of a /outlawos probe channel that a /reload cut short, a moment after login.
    { "Probe" },
    { "RecruitScanner" },
    -- Recruitment participation runs for EVERY player (the officer-only
    -- Initialize in OFFICER_START handles just the auto-post/welcome flow).
    { "Recruitment", feature = "recruitment", method = "InitParticipation" },
    -- Recruitment engagement stats: every client tracks its own activity and
    -- self-reports; officers aggregate for the Leadership dashboard.
    { "RecruitEngagement" },
    -- Raider roster (officer-curated, everyone stores/views it).
    { "RaiderRoster" },
    { "AltRoster" },
    { "AltAutoDetect" },
    { "ChatTweaks" },
    { "GuildManager", feature = "guildManager", ui = "management" },
    { "ModPresets" },
    -- The roster is not compared for new members' trials until the guild's settings have arrived (#249).
    { "TrialTracker", method = "Arm" },
}

-- Officer-only modules, started once guild info is available.
local OFFICER_START = {
    { "Recruitment", feature = "recruitment" },
    { "OfficerNotes", feature = "officerNotes" },
    { "TrialTracker", feature = "trialTracker", ui = "trials", after = "CheckReady" },
    -- What the Discord's cores changed at login, to the other officers (#135).
    { "CoreManager", method = "SendDiscordChanges" },
    -- A linked guild with no package from the site for 30 days hears it once (#339).
    { "CoreManager", method = "TellQuietLink" },
    -- The requests from the site: read at the start with no rank known, they reached no officer's notice.
    { "JoinRequests", method = "Refresh" },
    -- Repeating events: the next weeks of every series, filled in by an officer's client (#267).
    { "Calendar", method = "TopUpSeries" },
}

local OFFICER_START_DELAY = 5  -- seconds; the guild rank is not known at PLAYER_LOGIN
local OFFICER_START_TRIES = 12 -- asks, OFFICER_START_DELAY apart, before giving up on the rank

-- The rank IsOfficer reads, or no guild at all: either way there is an answer to act on.
local function rankKnown()
    if not IsInGuild() then return true end
    local _, _, rankIndex = GetGuildInfo("player")
    return rankIndex ~= nil
end

-- Asked once at five seconds, a rank the client had not loaded yet read as "not an officer",
-- and the officer's welcome, notes and trials stayed off all session, silently (issue #79).
-- It asks again until the rank is known; the start-up report waits for the answer.
local function startOfficerModules(try)
    if not rankKnown() and try < OFFICER_START_TRIES then
        GuildOS.Compat.After(OFFICER_START_DELAY, function() startOfficerModules(try + 1) end)
        return
    end
    if not rankKnown() then
        GuildOS.State.startup.failed.OfficerModules = "not started, the guild rank was still unknown after "
            .. (OFFICER_START_DELAY * OFFICER_START_TRIES) .. "s"
    elseif GuildOS:IsOfficer() then
        for _, entry in ipairs(OFFICER_START) do
            GuildOS:StartModule(entry)
        end
    end
    -- The site's raids wait for the same answer: an officer's client puts them on the calendar,
    -- and read before the rank was known they were skipped for the session (#146).
    if GuildOS.CompanionImport and GuildOS.CompanionImport.CalendarFromInbox then
        GuildOS.CompanionImport:CalendarFromInbox()
    end
    GuildOS:ReportStartup()
end

function GuildOS:InitModules()
    -- Core helper tests (Utils loads before SelfTest, so it cannot self-register).
    self:RunStartup("UtilTests", nil, self.RegisterUtilTests, self)

    -- What the companion left, as soon as the guild's db is known: the raid tracker stamps tonight's
    -- raid from it when the session starts. Its calendar half waits for the rank, below (#146).
    if GuildOS.CompanionImport and GuildOS.CompanionImport.ReadInbox then
        GuildOS.CompanionImport:ReadInbox()
    end

    for _, entry in ipairs(MODULE_START) do
        self:StartModule(entry)
    end
    if GuildOS.CreateMinimapButton then
        self:RunStartup("MinimapButton", nil, self.CreateMinimapButton, self)
    end
    -- First-run welcome (once); delayed so guild info + frames are ready.
    if GuildOS.MaybeShowOnboarding then
        GuildOS.Compat.After(6, function() GuildOS:MaybeShowOnboarding() end)
    end
    -- A guildless character chooses to join the guild or apply to an alliance; asked at each login until it does.
    GuildOS.Compat.After(8, function()
        if GuildOS.MaybeShowAllianceReapply then GuildOS:MaybeShowAllianceReapply() end
        if GuildOS.MaybeShowGuildlessChoice then GuildOS:MaybeShowGuildlessChoice() end
        if GuildOS.MaybeShowAllianceForGuilded then GuildOS:MaybeShowAllianceForGuilded() end
    end)
    -- WoW: Forever: the founding letter to a GM whose guild has none yet (issue #208).
    if GuildOS.MaybeShowFoundingLetter then
        GuildOS.Compat.After(12, function() GuildOS:MaybeShowFoundingLetter() end)
    end
    -- Login digest: shown a bit later so guild/roster data is ready and it
    -- doesn't collide with the first-run onboarding wizard.
    if GuildOS.Digest then
        GuildOS.Compat.After(9, function() GuildOS.Digest:ShowOnLogin() end)
    end

    -- Officer-only modules: defer init until guild info is available. The
    -- start-up report waits for them, so it counts every problem exactly once.
    GuildOS.Compat.After(OFFICER_START_DELAY, function() startOfficerModules(1) end)

    -- Hook chat player links for guild invite
    self:RunStartup("ChatInviteHook", nil, self.HookChatInvite, self)

    -- Request guild roster
    if IsInGuild() then
        GuildOS.Compat.GuildRoster()
    end

    -- EKO patch: ask for the roster every 5 minutes, so the Activity % card records everyone who logs in
    -- during the day instead of only at login or when someone opens the roster.
    if not self.ekoRosterTicker and GuildOS.Compat.NewTicker then
        self.ekoRosterTicker = GuildOS.Compat.NewIdleTicker(300, function()
            if IsInGuild() then GuildOS.Compat.GuildRoster() end
        end, true)
    end

    -- Hook into default guild frame so Guild OS opens instead
    self:RunStartup("GuildFrameHook", nil, self.HookGuildFrame, self)
end

----------------------------------------------------------------------
-- Start-up isolation. One API missing on a new client (WoW: Forever) is
-- enough to make a module raise while it starts, and every module after
-- it in the list used to stay unstarted: the addon was dead.
----------------------------------------------------------------------

-- xpcall handler: keeps the stack a bare pcall would throw away, so a real
-- bug in a module's start-up is still traceable.
local function withStack(err)
    return { msg = tostring(err), stack = debugstack and debugstack(2) or nil }
end

-- Run one start-up step. A failure is recorded against `name`, and against
-- the features `entry` names (their windows then refuse to open); the
-- caller carries on with the next step. Returns true when the step ran.
function GuildOS:RunStartup(name, entry, fn, ...)
    local ok, res
    if type(fn) == "function" then
        local args, n = { ... }, select("#", ...)
        local t0 = GuildOS.Perf and GuildOS.Perf:Start()
        ok, res = xpcall(function() return fn(unpack(args, 1, n)) end, withStack)
        -- Shown in /outlawos perf as "start <name>", so a slow login can be traced to the module behind it.
        if t0 then GuildOS.Perf:Stop("start " .. tostring(name), t0) end
        -- When the handler itself fails (out of memory, an error object whose
        -- __tostring raises), xpcall returns a plain value, not our table.
        if not ok and type(res) ~= "table" then
            local printable, text = pcall(tostring, res)
            res = { msg = printable and text or "start-up error" }
        end
    else
        ok, res = false, { msg = "no start-up function" }
    end
    if not ok then
        local startup = self.State.startup
        startup.failed[name] = res.msg
        startup.stacks[name] = res.stack
        if entry and entry.feature then startup.failedFeatures[entry.feature] = name end
        if entry and entry.ui then startup.failedFeatures[entry.ui] = name end
        self:RecordError(name .. ": " .. res.msg)
        -- Debug mode hands the whole error to the client's handler (BugSack,
        -- scriptErrors), the way an unguarded start-up always did.
        if self.Logger.debug and geterrorhandler then
            geterrorhandler()(name .. ": " .. res.msg .. (res.stack and ("\n" .. res.stack) or ""))
        end
    end
    return ok
end

-- Start one module from a start-list entry. A module that is not loaded or
-- is switched off in Settings is skipped, which is not a failure.
----------------------------------------------------------------------
-- Festivals start when their season does (1.53.36). A festival module (entry.season) listens, pulls and runs a
-- ticker; out of season there is nothing for it to do, so its start-up waits until 10 days before it shows and
-- stays on until 3 days after it goes. A 10-minute check starts it then, and a preview starts it at once.
----------------------------------------------------------------------
local SEASON_LEAD, SEASON_TAIL = 10 * 86400, 3 * 86400
local function inSeason(mod)
    if mod.demo ~= nil then return true end
    if not (mod.SHOW_FROM and mod.SHOW_UNTIL) then return true end
    local t = ((GetServerTime and GetServerTime()) or time()) + (mod.clockShift or 0)
    return t >= mod.SHOW_FROM - SEASON_LEAD and t < mod.SHOW_UNTIL + SEASON_TAIL
end

local function startLate(item, announce)
    local list = GuildOS._lazyFest
    for i = #list, 1, -1 do if list[i] == item then table.remove(list, i) end end
    GuildOS:StartModule(item.entry, true)
    if announce then
        -- A login pull and push happened already for a festival that was running; one that wakes mid-session asks now.
        local mod = item.mod
        GuildOS.Compat.After(10 + math.random() * 20, function()
            if mod.Visible and not mod:Visible() then return end
            if mod.Pull then pcall(mod.Pull, mod) end
            if mod.PushMine then GuildOS.Compat.After(20, function() pcall(mod.PushMine, mod) end) end
        end)
    end
end

function GuildOS:DeferFestival(entry, mod)
    self._lazyFest = self._lazyFest or {}
    self._lazyFest[#self._lazyFest + 1] = { entry = entry, mod = mod, name = entry[1] }
    self.Perf:Count("festival start deferred")
    if self._lazyTickerOn or not (self.Compat and self.Compat.NewTicker) then return end
    self._lazyTickerOn = true
    self.Compat.NewTicker(600, function()
        local list = GuildOS._lazyFest
        for i = #list, 1, -1 do
            if inSeason(list[i].mod) then startLate(list[i], true) end
        end
    end)
end

-- A preview (or anything that needs the festival's own start-up now) wakes it. Safe to call for a started one.
function GuildOS:WakeFestival(mod)
    local list = self._lazyFest
    if not list then return end
    for i = #list, 1, -1 do
        if list[i].mod == mod then startLate(list[i], false) end
    end
end

function GuildOS:FestivalsWaiting()
    local out = {}
    for _, item in ipairs(self._lazyFest or {}) do out[#out + 1] = item.name end
    return out
end

function GuildOS:StartModule(entry, now)
    local name = entry[1]
    local mod = self[name]
    if not mod then return false end
    if entry.feature and not self:IsFeatureEnabled(entry.feature) then return false end
    if entry.season and not now and not inSeason(mod) then
        self:DeferFestival(entry, mod)
        return false
    end
    local method = entry.method or "Initialize"
    -- "Module:Method" for anything but Initialize, so two stages of one
    -- module (Recruitment, TrialTracker) never overwrite each other's record.
    local label = method == "Initialize" and name or (name .. ":" .. method)
    local ok = self:RunStartup(label, entry, mod[method], mod)
    if ok and entry.after then
        ok = self:RunStartup(name .. ":" .. entry.after, entry, mod[entry.after], mod)
    end
    return ok
end

-- Name of the module whose failed start-up took feature `id` down, or nil.
function GuildOS:FeatureStartFailed(id)
    return self.State.startup.failedFeatures[id]
end

-- Record something this client does not have (an event, a tooltip script),
-- once per session, so /outlawos errors lists it without repeating it.
--
-- `expected` marks one only some clients ever had — the old craft window's
-- event on a client that never had a craft window. It is still remembered, so
-- the second caller is not recorded either, and left out of the start-up list:
-- a client being itself is not a problem with the addon. What exists on this
-- client is the probe's inventory to answer (Core/Probe.lua), not this one's.
function GuildOS:RecordMissing(what, expected)
    local seen = self.State.missing[what]
    if seen == true or (seen and expected) then return end  -- a real miss still wins over an expected one
    self.State.missing[what] = expected and "expected" or true
    if expected then return end
    self:RecordError(what .. " is not available on this client")
end

-- Every start-up failure and every missing capability, one line each,
-- sorted. /outlawos errors prints these before the error ring, which is
-- capped and shared with runtime errors and can already have lost them.
function GuildOS:ListStartupProblems()
    local lines = {}
    for name, err in pairs(self.State.startup.failed) do
        lines[#lines + 1] = name .. ": " .. err
    end
    for what, how in pairs(self.State.missing) do
        if how == true then lines[#lines + 1] = what .. " is not available on this client" end
    end
    table.sort(lines)
    return lines
end

-- One chat line when start-up hit problems; silent when everything started.
function GuildOS:ReportStartup()
    local n = #self:ListStartupProblems()
    if n > 0 then
        self:Print(string.format(L["%d start-up problem(s) on this client. Type /outlawos errors for details."], n))
    end
end

function GuildOS:OnEnterWorld(isInitialLogin, isReloadingUi)
    if not self.db or not self.guildKey then return end

    -- Only run the full startup sequence on the initial login or UI reload.
    -- PLAYER_ENTERING_WORLD also fires on every zone/instance transition —
    -- we don't want to re-collect, re-broadcast, or re-check professions then.
    if not isInitialLogin and not isReloadingUi then return end

    -- Collect own data after a short delay. This feeds the profession-freshness
    -- check and the officer wishlist broadcast. The member-data NETWORK broadcast
    -- is owned by CommSystem:Initialize (which runs after the guild DB resolves,
    -- so it fires reliably even on a cold login) — do NOT broadcast here too, or
    -- a /reload would double-send.
    C_Timer.After(3, function()
        if GuildOS.DataCollector then
            GuildOS.DataCollector:CollectMyData()
        end
        -- Broadcast our wishlist so guildies can see our priorities (officer-only while in testing)
        if GuildOS:IsOfficer() then
            C_Timer.After(5, function()
                if GuildOS.Wishlist then
                    GuildOS.Wishlist:BroadcastMyWishlist()
                end
            end)
        end
        -- Check profession freshness after data is collected
        C_Timer.After(4, function()
            GuildOS:CheckProfessionFreshness()
        end)
    end)
end

-- The passes over the whole roster, each a loop over every member (issue #324: on a 700-member guild the
-- event comes in bursts, and four passes ran on every one of them).
-- EKO patch: save each member's last-online time, rank, level and class into the guild's
-- saved data (db.ekoLastOnline), so it can be read from the file outside the game.
local lastEkoSnapshotAt = 0
local function ekoSnapshotLastOnline()
    local db = GuildOS.db
    if not db or not IsInGuild() then return end
    local now = GetServerTime()
    -- Roster events can arrive in bursts. Last-online and daily-activity data do not need
    -- a 15-second refresh; one minute preserves useful freshness while avoiding repeated
    -- full-roster scans and SavedVariables writes.
    if now - lastEkoSnapshotAt < 60 then return end
    lastEkoSnapshotAt = now
    local perf = GuildOS.Perf
    local perfStart = perf and perf:Start()
    local store = db.ekoLastOnline or {}
    db.ekoLastOnline = store
    local days = db.ekoDaily or {}
    db.ekoDaily = days
    local roster = GetNumGuildMembers() or 0
    for i = 1, roster do
        local name, rankName, rankIndex, level, _, zone, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
        if name then
            local short = name:match("^([^-]+)") or name
            local seen
            if isOnline then
                seen = now
            elseif GetGuildRosterLastOnline then
                local y, mo, d, h = GetGuildRosterLastOnline(i)
                if y or mo or d or h then
                    local hours = (((y or 0) * 365 + (mo or 0) * 30 + (d or 0)) * 24) + (h or 0)
                    seen = now - hours * 3600
                end
            end
            local e = store[short] or {}
            store[short] = e
            if seen then e.lastOnline = seen end
            e.rank, e.rankIndex, e.level, e.class = rankName, rankIndex, level, classFile
            -- Last known zone: only written while the member is online, so it holds the last place they were seen.
            if isOnline and zone and zone ~= "" then e.zone, e.zoneAt = zone, now end
            -- EKO patch: the day each member was last seen, for the Activity % card.
            if seen and seen >= now - 30 * 86400 then
                local key = date("!%Y-%m-%d", seen)
                local rec = days[key] or { active = 0, total = 0, who = {} }
                days[key] = rec
                if not rec.who[short] then rec.who[short] = true; rec.active = rec.active + 1 end
                rec.total = math.max(rec.total, roster)
            end
        end
    end
    -- Keep the last 30 days only.
    local cutoff = date("!%Y-%m-%d", now - 30 * 86400)
    for key in pairs(days) do
        if key < cutoff then days[key] = nil end
    end
    db.ekoLastOnlineAt = now
    if perfStart then perf:Stop("EKO last-online snapshot", perfStart) end
end

-- EKO patch: the average share of the guild that logged in on each of the last `count` days, as a percent
-- (nil when no day has been recorded yet). Days with no record are left out, not counted as zero.
function GuildOS:EKOActivityAverage(count)
    local days = self.db and self.db.ekoDaily or {}
    local now = GetServerTime()
    local sum, n = 0, 0
    for i = 0, (count or 7) - 1 do
        local rec = days[date("!%Y-%m-%d", now - i * 86400)]
        if rec and rec.total > 0 then
            -- `shared`: the most any guildmate's client counted that day (see EKO:ShareList), so a client that
            -- only started recording recently still reads the guild's real number for the days it missed.
            sum = sum + (math.min(rec.total, math.max(rec.active, rec.shared or 0)) / rec.total)
            n = n + 1
        end
    end
    if n == 0 then return nil, 0 end
    return sum / n * 100, n
end

-- The two walks over the whole roster (who left, who is new) cost about 0.7 s each on a 540-member guild (a
-- player's profile, 2026-12-15), and a roster update comes every 20 s. A join or a leave changes the head count,
-- so they run at once when it moves, and otherwise every few minutes; the trial scan follows half a second after
-- the departed pass so the two never land in one frame.
local HEAVY_GAP, heavyAt, heavyN = 180, -1e9, -1
local function heavyDue()
    local n = GetNumGuildMembers() or 0
    if n == 0 then return false end
    local t = GetTime()
    if n ~= heavyN or t - heavyAt >= HEAVY_GAP then heavyN, heavyAt = n, t return true end
    return false
end
-- Times the pieces of a walk over the roster, to see which one is slow on this client. Returns one line.
function GuildOS:RosterProbe()
    local n = GetNumGuildMembers() or 0
    local P = debugprofilestop
    if n == 0 or not P then return nil end
    local t0 = P(); for i = 1, n do GetGuildRosterInfo(i) end; local api = P() - t0
    t0 = P(); for i = 1, n do local f = GetGuildRosterInfo(i); if f then GuildOS:RosterKeyCached(f) end end; local warm = P() - t0 - api
    t0 = P(); for i = 1, n do local f = GetGuildRosterInfo(i); if f then GuildOS:KeyOfRosterName(f) end end; local cold = P() - t0 - api
    t0 = P(); local tmp = {}; for i = 1, n do tmp[i .. "x"] = true end; local tbl = P() - t0
    t0 = P(); local c = GetTime(); for _ = 1, n do GetTime() end; local clk = P() - t0
    return string.format("%d members: GetGuildRosterInfo x%d %.1f ms; RosterKey (cached) %.1f ms; KeyOfRosterName (no cache) %.1f ms; build a %d-entry table %.1f ms; %d GetTime calls %.1f ms; Lua memory %.0f MB.",
        n, n, api, math.max(0, warm), math.max(0, cold), n, tbl, n, clk, collectgarbage("count") / 1024)
end

function GuildOS:RosterHeavyNow() heavyAt = -1e9 end   -- the next pass walks the roster (used after a manual cleanup)

local function rosterPass()
    pcall(ekoSnapshotLastOnline)
    local perf = GuildOS.Perf
    local t = perf:Start()
    local t1 = perf:Start()
    if GuildOS.RecordFirstSeen then GuildOS:RecordFirstSeen() end
    perf:Stop("roster step first seen", t1)
    if heavyDue() then
        t1 = perf:Start()
        if GuildOS.DropDeparted then GuildOS:DropDeparted() end
        local took = (debugprofilestop and t1) and (debugprofilestop() - t1) or 0
        perf:Stop("roster step departed", t1)
        if took > 150 and not GuildOS.State.rosterProbe then
            local ok, line = pcall(GuildOS.RosterProbe, GuildOS)
            if ok and line then GuildOS.State.rosterProbe = line end
        end
        -- Who joined since this client last saw the whole roster: a trial each, with the guild's switch on (#249).
        C_Timer.After(0.5, function()
            local t2 = perf:Start()
            if GuildOS.TrialTracker then GuildOS:SafeCall(GuildOS.TrialTracker.ScanRoster, GuildOS.TrialTracker) end
            perf:Stop("roster step trial scan", t2)
        end)
    end
    perf:Stop("roster pass", t)
    t = GuildOS.Perf:Start()
    GuildOS:RefreshRosterUI()
    GuildOS.Perf:Stop("roster window", t)
end

-- At most one pass every ROSTER_GAP seconds: the first of a burst at once, the rest as one at its end.
GuildOS.ROSTER_GAP = 15

function GuildOS:OnGuildRosterUpdate()
    self.Perf:Count("roster event")
    self:NoteRosterEvent()
    self:Coalesce("roster", self.ROSTER_GAP, rosterPass)
end

----------------------------------------------------------------------
-- Hook into the default Blizzard guild frame
----------------------------------------------------------------------
function GuildOS:HookGuildFrame()
    -- CRITICAL: never overwrite ToggleGuildFrame / ToggleFriendsFrame with our own
    -- closures. Replacing those Blizzard globals TAINTS the shared social-frame
    -- code, and the Raid window is a FriendsFrame tab, so a raid leader could not
    -- open the raid frame or move a unit between subgroups DURING COMBAT (the
    -- protected action fails with "Interface action failed because of an addon").
    -- The taint is installed at load, which is why toggling the guild-button
    -- option off never cleared it. hooksecurefunc keeps Blizzard's functions
    -- secure; we only react AFTER they run, mirroring the native guild frame's
    -- open/close onto Guild OS. We deliberately do NOT touch ToggleFriendsFrame at
    -- all, so the Raid tab (and every other tab) stays completely untainted.
    if ToggleGuildFrame and not self._guildHookInstalled then
        self._guildHookInstalled = true
        hooksecurefunc("ToggleGuildFrame", function()
            if self._suppressGuildHijack then return end
            -- In combat the game will not let an addon hide Blizzard's guild frame, which holds protected
            -- pieces: hijacking then left both windows open side by side (#261). The key opens Blizzard's.
            if InCombatLockdown() then return end
            if not (IsInGuild() and self:IsGuildButtonHijacked()) then return end
            local blizShown = (GuildFrame and GuildFrame:IsShown())
                or (CommunitiesFrame and CommunitiesFrame:IsShown())
            if blizShown then
                -- Swap to Guild OS. The hide runs in the same frame as the native
                -- Show (hooksecurefunc is synchronous), so nothing actually renders.
                --
                -- CRITICAL: use HideUIPanel, never frame:Hide(). Both of these are
                -- UIPanels (registered in UIPanelWindows), and a bare :Hide() skips
                -- the panel manager, so the slot they occupy is never released. The
                -- panel stays "open" as far as GetUIPanel is concerned while being
                -- invisible, and HideUIPanel later early-returns on a frame that is
                -- already hidden, so the slot leaks for the rest of the session.
                -- CloseAllWindows() then reports "I closed something" on every call,
                -- and ToggleGameMenu never reaches ShowUIPanel(GameMenuFrame): ESC
                -- still closes windows but stops opening the game menu, with no Lua
                -- error, until /reload.
                if GuildFrame then HideUIPanel(GuildFrame) end
                if CommunitiesFrame then HideUIPanel(CommunitiesFrame) end
                -- With Guild OS already up this press is a close: we hid Blizzard's frame on
                -- the press that opened us, so its toggle shows it again instead of hiding
                -- it, and the key never closed anything (issue #66).
                if self:IsFrontDoorShown() then
                    self:HideFrontDoor()
                else
                    self:ToggleRoster()
                end
            elseif self:IsFrontDoorShown() then
                -- The toggle just closed the native frame: close ours to match.
                self:HideFrontDoor()
            end
        end)
    end

    -- Add a "Guild OS" button to Blizzard's own guild frames so you can jump from
    -- the native UI to Guild OS (and back via the "Blizzard" button in our header),
    -- rather than the addon fully replacing the guild pane.
    GuildOS:SetupNativeGuildButtons()
end

----------------------------------------------------------------------
-- Guild-button takeover (opt-out) + native <-> Guild OS toggle buttons
----------------------------------------------------------------------

-- Does the guild micro button / "J" open Guild OS? Default yes; opt-out in Settings
-- (General) or via /outlawos guildbutton, so players can keep the modern Blizzard
-- guild UI (chat history, news) as the guild button's target and use both.
function GuildOS:IsGuildButtonHijacked()
    return self:GetSetting("hijackGuildButton") ~= false
end

-- Open Blizzard's own guild UI (classic GuildFrame or the modern Communities frame,
-- whichever the client is set to) — the "Blizzard" button in our header calls this so
-- a Guild OS user can still reach guild chat history / the news feed.
function GuildOS:OpenBlizzardGuildUI()
    -- Open the native guild UI without our hijack redirect swapping it back to
    -- Guild OS. We call the real (unreplaced) ToggleGuildFrame with a guard flag
    -- our hooksecurefunc handler checks.
    if not ToggleGuildFrame then return end
    local function nativeShown()
        return (GuildFrame and GuildFrame:IsShown()) or (CommunitiesFrame and CommunitiesFrame:IsShown()) or false
    end
    -- It is a toggle: with the panel already up, calling it again CLOSES it, which read as "nothing opened".
    if not nativeShown() then
        self._suppressGuildHijack = true
        pcall(ToggleGuildFrame)
        self._suppressGuildHijack = false
        -- Another addon that took over the toggle can leave it closed: show the frame itself.
        if not nativeShown() then
            if LoadAddOn and not GuildFrame then pcall(LoadAddOn, "Blizzard_GuildUI") end
            if GuildFrame and ShowUIPanel then
                self._suppressGuildHijack = true
                pcall(ShowUIPanel, GuildFrame)
                self._suppressGuildHijack = false
            end
        end
    end
    -- Deliberately nothing more: selecting a row or opening a member's page from here runs Blizzard's own
    -- guild code from addon code, and the game then blocks the rank and remove buttons ("blocked from an
    -- action only available to the Blizzard UI"). The chat line names who to look for.
end

-- Attach a "Guild OS" button to a Blizzard guild frame ONCE (guarded — a shape change
-- in a future client never errors us). Attached state is tracked in a local table, NOT
-- as a field on the Blizzard global frame (which would trip luacheck's undefined-field).
local nativeGuildOSButtons = {}
local function AttachGuildOSButton(parent, point, xOff, yOff)
    if not parent or nativeGuildOSButtons[parent] then
        return
    end
    nativeGuildOSButtons[parent] = true
    local ok, btn = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
    if not ok or not btn then
        return
    end
    btn:SetSize(84, 22)
    btn:SetText("OutlawOS")
    btn:SetFrameLevel((parent:GetFrameLevel() or 0) + 10)
    -- Anchor is per-frame: the classic GuildFrame and the modern CommunitiesFrame have
    -- different top-bar layouts (the classic "Show Offline Members" checkbox and the
    -- Communities online counter each sit where a shared corner offset would overlap),
    -- so each caller picks its own corner + offset.
    point = point or "TOPRIGHT"
    btn:SetPoint(point, parent, point, xOff or -56, yOff or -32)
    btn:SetScript("OnClick", function() GuildOS:ToggleRoster() end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cffFFD700Guild|r |cffD4AC0DOS|r")
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Put the "Guild OS" button on BOTH the classic GuildFrame and the modern
-- CommunitiesFrame. Both are load-on-demand, so attach now if already present and again
-- when their addon loads. Runs once.
function GuildOS:SetupNativeGuildButtons()
    if self._nativeButtonsSetup then
        return
    end
    self._nativeButtonsSetup = true
    local function tryAttach()
        -- Classic GuildFrame: top-LEFT — the top-right there holds the "Show Offline
        -- Members" checkbox, so we sit on the empty left side under the title.
        if GuildFrame then AttachGuildOSButton(GuildFrame, "TOPLEFT", 16, -28) end
        -- Modern CommunitiesFrame: top-right, pushed in so it clears the "x/y Online"
        -- member counter in the top bar.
        if CommunitiesFrame then AttachGuildOSButton(CommunitiesFrame, "TOPRIGHT", -12, -32) end
    end
    tryAttach()
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("ADDON_LOADED")
    watcher:SetScript("OnEvent", function(_, _, name)
        if name == "Blizzard_GuildUI" or name == "Blizzard_Communities" then
            tryAttach()
        end
    end)
end

----------------------------------------------------------------------
-- Toggle the Guild OS window
----------------------------------------------------------------------
-- What a character with no guild looks at to find one: the guild finder on WoW: Forever and retail,
-- the old inbox on Anniversary, and the inbox again if the finder cannot be built (specs/071).
function GuildOS:OpenGuildFinder()
    if self.GuildFinder and self.GuildFinder:Available() and self.ShowGuildFinder then
        local ok, err = pcall(self.ShowGuildFinder, self)
        if ok then return end
        self:RecordError("GuildFinder: " .. tostring(err))
    end
    if self.ShowRecruitInbox then self:ShowRecruitInbox() end
end

function GuildOS:ToggleRoster()
    if not self.db then
        self:Print(L["|cff888888Not in a guild \226\128\148 addon inactive.|r"])
        return
    end
    if not IsInGuild() then
        -- Guildless: the roster is guild data — open the recruitment finder,
        -- which is exactly what a guildless player is here for.
        self:OpenGuildFinder()
        return
    end
    self.Compat.GuildRoster()
    if GuildOS.UI and GuildOS.UI.ToggleMain then
        GuildOS.UI:ToggleMain()
    end
end

----------------------------------------------------------------------
-- Is the Guild OS window on screen? The guild-frame hook mirrors
-- Blizzard's open and close onto it.
----------------------------------------------------------------------
function GuildOS:IsFrontDoorShown()
    return (self.RosterFrame and self.RosterFrame:IsShown()) and true or false
end

function GuildOS:HideFrontDoor()
    if self.RosterFrame then self.RosterFrame:Hide() end
end

-- Refresh the roster when the window is up and the roster tab has been built.
-- Many messages ask for a redraw within a second of each other; the redraw (50 ms or so) runs once for the lot.
local rosterRefreshPending
function GuildOS:RefreshRosterUI()
    local f = self.RosterFrame
    if not (f and f:IsShown() and f.RefreshRoster) then return end
    if rosterRefreshPending then return end
    rosterRefreshPending = true
    C_Timer.After(0.75, function()
        rosterRefreshPending = false
        local g = GuildOS.RosterFrame
        if g and g:IsShown() and g.RefreshRoster then g:RefreshRoster() end
    end)
end

----------------------------------------------------------------------
-- Utility — print
----------------------------------------------------------------------
function GuildOS:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffFFD700[OutlawOS]|r " .. tostring(msg))
end

----------------------------------------------------------------------
-- Structured logger + error resilience
-- Logger.debug gates verbose output (toggle via /outlawos debug).
-- SafeCall pcall-wraps risky callbacks so a single failure never breaks
-- the rest of the UI or spams the default error frame; failures land in a
-- session ring buffer viewable via /outlawos errors.
----------------------------------------------------------------------
GuildOS.Logger = { debug = false }

function GuildOS.Logger.Debug(msg)
    if GuildOS.Logger.debug then
        GuildOS:Print("|cff888888[debug]|r " .. tostring(msg))
    end
end

function GuildOS.Logger.Info(msg)
    GuildOS:Print(tostring(msg))
end

function GuildOS.Logger.Warn(msg)
    GuildOS:Print("|cffFF8800[warn]|r " .. tostring(msg))
end

local ERROR_RING_MAX = 50

-- Push one message into the session error ring shown by /outlawos errors.
function GuildOS:RecordError(msg)
    local ring = GuildOS.State.errors
    ring[#ring + 1] = { msg = tostring(msg), when = (GetServerTime and GetServerTime()) or 0 }
    while #ring > ERROR_RING_MAX do table.remove(ring, 1) end
    if GuildOS.Logger.debug then
        GuildOS:Print("|cffFF4444[error]|r " .. tostring(msg))
    end
end

-- pcall a function, capturing any error into GuildOS.State.errors.
-- Returns (ok, errOrResult). Use for event handlers and panel refreshes.
function GuildOS:SafeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, err = pcall(fn, ...)
    if not ok then GuildOS:RecordError(err) end
    return ok, err
end

----------------------------------------------------------------------
-- Coalesce (issue #324): runs `fn` now, or, when `name` ran less than `gap` seconds ago, once at the
-- end of that window, with the last `fn` it was handed. A burst of calls costs two runs and the last
-- call is never lost. True when it ran now.
----------------------------------------------------------------------
function GuildOS:Coalesce(name, gap, fn)
    local st = self.State.coalesce
    local now, last = GetTime(), st.at[name]
    if not last or now - last >= gap then
        st.at[name], st.waiting[name] = now, nil
        fn()
        return true
    end
    local held = st.waiting[name] ~= nil
    st.waiting[name] = fn
    if not held then
        self.Compat.After(last + gap - now, function()
            local w = st.waiting[name]
            if not w then return end
            st.at[name], st.waiting[name] = GetTime(), nil
            w()
        end)
    end
    return false
end

----------------------------------------------------------------------
-- Where the time goes (issue #324): calls, milliseconds and bytes per label since login or the last
-- reset, for /outlawos perf and Audit > Sync. A report of high CPU came with no logs, and nothing kept
-- how often the guild's traffic or the roster events arrive. Session only; two clock reads a call.
----------------------------------------------------------------------
local Perf = {}
GuildOS.Perf = Perf
local clock = debugprofilestop   -- the client's milliseconds; absent off the game, and only counts then

-- 1.53.00: and the Lua memory each call allocates (the garbage the game collects later), so a label that
-- churns shows up beside the ones that take time.
local kbAt = {}
local gcCount = collectgarbage
function Perf:Start(timeOnly)
    local t = clock and clock() or nil
    -- Nested pipeline timers use timeOnly so their allocations are not counted twice
    -- inside the enclosing per-message allocation measurement.
    if t and not timeOnly then kbAt[t] = gcCount("count") end
    return t
end

local function perfRow(label)
    local st = GuildOS.State.perf
    st.since = st.since or GetTime()
    local row = st.rows[label]
    if not row then
        row = { n = 0, ms = 0, max = 0, bytes = 0 }
        st.rows[label] = row
    end
    return row
end

function Perf:Count(label)
    local row = perfRow(label)
    row.n = row.n + 1
end

function Perf:Stop(label, t0, bytes, timeOnly)
    local row = perfRow(label)
    row.n = row.n + 1
    if t0 and clock then
        local ms = clock() - t0
        row.ms = row.ms + ms
        if ms > row.max then row.max = ms end
    end
    if bytes then row.bytes = row.bytes + bytes end
    local kb0 = not timeOnly and t0 and kbAt[t0]
    if kb0 then
        kbAt[t0] = nil
        local d = gcCount("count") - kb0
        if d > 0 then row.alloc = (row.alloc or 0) + d end   -- negative: a collection ran in between
    end
end

function Perf:Reset()
    GuildOS.State.perf = { rows = {}, since = GetTime() }
end

-- What /outlawos perf says: the game's own profiler when this client has one, then every label by time spent.
function Perf:Lines()
    local st = GuildOS.State.perf
    local mins = math.max(1, math.floor((GetTime() - (st.since or GetTime())) / 60 + 0.5))
    local lines = { string.format(L["OutlawOS performance, last %d min:"], mins) }
    local cpu = GuildOS.Compat.AddOnCPU("OutlawOS")
    if cpu then
        lines[#lines + 1] = string.format(L["Game profiler: OutlawOS %.2f ms a frame now, %.2f this session, peak %.1f ms; every addon %.2f ms a frame."],
            cpu.recent or 0, cpu.session or 0, cpu.peak or 0, cpu.all or 0)
    else
        lines[#lines + 1] = L["This client has no addon profiler; the times below are OutlawOS's own."]
    end
    if GuildOS.State.rosterProbe then lines[#lines + 1] = "Roster probe (taken after a slow roster pass): " .. GuildOS.State.rosterProbe end
    local waiting = GuildOS.FestivalsWaiting and GuildOS:FestivalsWaiting() or {}
    if #waiting > 0 then
        lines[#lines + 1] = "Festivals not started yet (out of season, no listening or timers): " .. table.concat(waiting, ", ")
    end
    local rows = {}
    for label, row in pairs(st.rows) do rows[#rows + 1] = { label = label, row = row } end
    local made = 0
    for _, r in ipairs(rows) do made = made + (r.row.alloc or 0) end
    local secs = math.max(1, GetTime() - (st.since or GetTime()))
    lines[#lines + 1] = string.format("Garbage made by the measured parts: %.1f MB (%.0f KB a second). All of Lua now: %.0f MB.",
        made / 1024, made / secs, gcCount("count") / 1024)
    if #rows == 0 then
        lines[#lines + 1] = L["Nothing measured yet."]
        return lines
    end
    table.sort(rows, function(a, b)
        if a.row.ms ~= b.row.ms then return a.row.ms > b.row.ms end
        if a.row.n ~= b.row.n then return a.row.n > b.row.n end
        return a.label < b.label
    end)
    for _, r in ipairs(rows) do
        local row = r.row
        local line = string.format("%s: %d (%.1f/min)", r.label, row.n, row.n / mins)
        if row.ms > 0 then line = line .. string.format(", %.0f ms, max %.1f", row.ms, row.max) end
        if row.bytes > 0 then line = line .. string.format(", %.1f KB", row.bytes / 1024) end
        if (row.alloc or 0) > 1024 then line = line .. string.format(", made %.1f MB of garbage", row.alloc / 1024)
        elseif (row.alloc or 0) > 0 then line = line .. string.format(", made %.0f KB of garbage", row.alloc) end
        lines[#lines + 1] = line
    end
    return lines
end

function Perf:Print()
    for _, line in ipairs(self:Lines()) do GuildOS:Print(line) end
end

----------------------------------------------------------------------
-- Automatic memory cleanup (1.53.00). Lua leaves garbage behind and the game only cleans up once memory has
-- about doubled, so OutlawOS (and every addon with it: the game has one cleanup for all of them) climbs and
-- drops in a saw-tooth. Two helpers, out of combat only, switched off with Settings > Automatic memory cleanup:
--   * a small cleanup step every second, sized so it never takes more than a couple of milliseconds;
--   * a full cleanup when memory has climbed well past its usual floor (half again, and 100 MB over) and the
--     player is idle: not in combat, not in a dungeon, raid or battleground, not moving, not typing, and not
--     within five minutes of the last one. That one can take a moment, so it waits for a quiet one.
----------------------------------------------------------------------
local GC = { stepKB = 256, floor = nil, lastFull = 0, fulls = 0, steps = 0 }
GuildOS.GarbageCare = GC
local function gcOn()
    local s = GuildOS.db and GuildOS.db.settings
    return not (s and s.autoGCOff)
end
GC.On = gcOn
local function idle()
    if InCombatLockdown and InCombatLockdown() then return false end
    local inInst, kind = IsInInstance()
    if inInst and (kind == "party" or kind == "raid" or kind == "pvp" or kind == "arena" or kind == "scenario") then return false end
    if GetUnitSpeed and (GetUnitSpeed("player") or 0) > 0 then return false end
    local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if eb and eb:IsShown() then return false end
    return true
end
-- OutlawOS's own share as the game counts it (garbage included). The game's figure costs a pass over every addon,
-- so it is read at most every 20 seconds and only in a quiet moment.
GC.LIMIT_MB = 150
local function addonMB()
    local upd = (C_AddOns and C_AddOns.UpdateAddOnMemoryUsage) or UpdateAddOnMemoryUsage
    local get = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
    if not (upd and get) then return nil end
    pcall(upd)
    local ok, kb = pcall(get, "OutlawOS")
    return ok and type(kb) == "number" and kb / 1024 or nil
end
local function fullCollect(kb)
    local t0 = debugprofilestop and debugprofilestop()
    pcall(collectgarbage, "collect")
    GC.fulls = GC.fulls + 1
    GC.lastFullMs = t0 and (debugprofilestop() - t0) or nil
    GC.lastFullFreed = (kb - collectgarbage("count")) / 1024
    GC.floor = collectgarbage("count")
end
do
    local f, acc = CreateFrame("Frame"), 0
    f:SetScript("OnUpdate", function(_, e)
        acc = acc + e
        if acc < 1 then return end
        acc = 0
        if not gcOn() or (InCombatLockdown and InCombatLockdown()) then return end
        local kb = collectgarbage("count")
        if not GC.floor or kb < GC.floor then GC.floor = kb end
        local t = GetTime()
        -- a full cleanup when OutlawOS itself is over its limit (150 MB). If that does not bring it under (it is
        -- real data, not garbage), try again only every half hour rather than stall the game for nothing.
        if t - (GC.lastMeasure or 0) >= 20 and t - GC.lastFull > (GC.backoff or 120) and idle() then
            GC.lastMeasure = t
            local mb = addonMB()
            GC.addonMB = mb
            local limit = tonumber(GuildOS.db and GuildOS.db.settings and GuildOS.db.settings.autoGCAddonMB) or GC.LIMIT_MB
            if mb and mb > limit then
                GC.lastFull = t
                fullCollect(kb)
                GC.afterMB = addonMB()
                GC.limitFulls = (GC.limitFulls or 0) + 1
                GC.backoff = (GC.afterMB and GC.afterMB > limit) and 1800 or 120
                return
            end
        end
        -- a full cleanup, in a quiet moment, once memory is well past its floor
        if kb > GC.floor * 1.5 and kb - GC.floor > 100 * 1024 and t - GC.lastFull > 300 and idle() then
            GC.lastFull = t
            fullCollect(kb)
            return
        end
        -- otherwise a small step, grown or shrunk to stay under about 2 ms
        local t0 = debugprofilestop and debugprofilestop()
        pcall(collectgarbage, "step", GC.stepKB)
        GC.steps = GC.steps + 1
        if t0 then
            local ms = debugprofilestop() - t0
            if ms > 2 then GC.stepKB = math.max(32, math.floor(GC.stepKB / 2))
            elseif ms < 0.5 then GC.stepKB = math.min(8192, GC.stepKB * 2) end
        end
        -- the floor creeps back up slowly, so a guild that grows doesn't set off full cleanups for nothing
        GC.floor = GC.floor + (kb - GC.floor) * 0.002
    end)
end
function GC:Lines()
    return {
        string.format("Automatic memory cleanup: %s.", gcOn() and "on" or "off (Settings > Automatic memory cleanup)"),
        string.format("All addons' Lua memory now: %.0f MB, usual floor about %.0f MB.", collectgarbage("count") / 1024, (self.floor or 0) / 1024),
        self.addonMB and string.format("OutlawOS now: %.0f MB (a full cleanup runs over %d MB%s).", self.addonMB, self.LIMIT_MB,
            self.afterMB and string.format("; the last one left it at %.0f MB", self.afterMB) or "") or "OutlawOS's own memory: not read yet.",
        string.format("Small steps this session: %d (size %d). Full cleanups: %d%s.", self.steps, self.stepKB, self.fulls,
            self.lastFullMs and string.format(", the last freed %.0f MB in %.0f ms", self.lastFullFreed or 0, self.lastFullMs) or ""),
    }
end

----------------------------------------------------------------------
-- 1.51.62: held from cleanup and inactivity. True (and why) for a member no inactivity or cleanup list should
-- offer: on leave, an officer note or trial note, a note in the game saying they are away, or an officer.
-- The rules live in UI/EKO.lua (EKO:HeldFromCleanup); without it, a leave request still holds.
----------------------------------------------------------------------
function GuildOS:CleanupHold(name, full)
    local short = name and (tostring(name):match("^([^-]+)") or name)
    if not short then return false end
    local E = self.EKO
    if E and E.HeldFromCleanup then
        local ok, held, why = pcall(E.HeldFromCleanup, E, short, full)
        if ok then return held and true or false, why end
    end
    if self.Leave and self.Leave.Of and self.Leave.Of(short) then return true, "on leave" end
    return false
end

----------------------------------------------------------------------
-- Permission checks
----------------------------------------------------------------------
function GuildOS:IsOfficer()
    if not IsInGuild() then return false end
    local _, _, rankIndex = GetGuildInfo("player")
    if not rankIndex then return false end
    local maxRank = (self.db and self.db.settings and self.db.settings.officerMaxRank) or 1
    return rankIndex <= maxRank
end

-- The officer threshold is the guild's, not each account's (issue #81). Stored per account, it
-- let an officer tick an "Officer Alt" rank that no other client knew of, and since #78 every
-- officer message from that alt was dropped everywhere else. An officer's change is stamped and
-- published; every client keeps the newest stamp an officer sent over GUILD (SyncService's
-- officer-domain check). Until somebody changes it, each client keeps the value it had.
local RANK_FUTURE_SLACK = 300   -- seconds a stamp may run ahead of this client's clock, as RI's
local MAX_RANK_INDEX = 9        -- guild ranks are 0..9

-- The stamp only moves forward, past the one this client holds: a clock a second behind, or
-- two clicks in one second, would otherwise stamp a change the rest of the guild rejects as
-- old, and the guild would stay split. Only an officer changes it, and the change goes out
-- even when it demotes that officer: the receivers judge the sender by their own threshold,
-- which still counts them.
function GuildOS:SetOfficerMaxRank(maxRank)
    if not self:IsOfficer() then return false end
    local s = self.db.settings
    s.officerMaxRank = maxRank
    local at = math.max(GetServerTime(), (s.officerMaxRankAt or 0) + 1)
    -- Never the stamp and ranks of an event limit: receivers would take it for an old client's copy (#331).
    while self:_IsEventLimitCopy(at, maxRank) do at = at + 1 end
    s.officerMaxRankAt = at
    self:PublishOfficerMaxRank(true)
    return true
end

-- Officers re-send it on the 5-minute sync and when asked, so a client that missed the change
-- still gets it. `justChanged` skips the officer check for the change SetOfficerMaxRank has
-- just made, which may have demoted the sender.
function GuildOS:PublishOfficerMaxRank(justChanged)
    local s = self.db and self.db.settings
    if not (s and s.officerMaxRankAt and self.SyncService and (justChanged or self:IsOfficer())) then return end
    self.SyncService:Publish("guildcfg", "officers", { max = s.officerMaxRank }, { rev = s.officerMaxRankAt })
end

function GuildOS:OnOfficerMaxRankSync(env)
    local data = env and env.data
    local at = env and tonumber(env.rev)
    local max = type(data) == "table" and type(data.max) == "number" and data.max
    -- `at > 0` also turns away NaN, which compares false to everything and would switch
    -- newest-wins off for good on the client that stored it.
    if not (at and at > 0 and at < math.huge and max) then return end
    if max < 0 or max > MAX_RANK_INDEX or max ~= math.floor(max) then return end
    at = math.min(at, GetServerTime() + RANK_FUTURE_SLACK)
    local s = self.db.settings
    -- Newest wins; two changes stamped in the same second settle on the lower threshold, the
    -- same answer on every client whatever order they arrive in.
    local held = s.officerMaxRankAt
    if held and (at < held or (at == held and max >= (s.officerMaxRank or 1))) then return end
    -- A client up to 1.12 read the event limit as this one and its officers re-send it as
    -- theirs, with the event limit's own stamp (#331): that copy is not an officer change.
    if GuildOS:_IsEventLimitCopy(at, max) then return end
    -- Kept so the event limit, arriving after such a copy, can put the officers back.
    s.officerMaxRankPrev, s.officerMaxRankPrevAt = s.officerMaxRank, s.officerMaxRankAt
    s.officerMaxRank, s.officerMaxRankAt = max, at
end

-- Every event limit an officer stamped, held a while (#331): an old client's officer copy carries one of
-- these exact (stamp, ranks) pairs, also of a limit that has since been replaced.
local EVENT_SEEN_KEEP = 8
function GuildOS:_SeeEventLimit(at, max)
    local s = self.db.settings
    s.eventMaxRankSeen = s.eventMaxRankSeen or {}
    s.eventMaxRankSeen[at] = max
    local stamps = {}
    for k in pairs(s.eventMaxRankSeen) do stamps[#stamps + 1] = k end
    if #stamps <= EVENT_SEEN_KEEP then return end
    table.sort(stamps)
    for i = 1, #stamps - EVENT_SEEN_KEEP do s.eventMaxRankSeen[stamps[i]] = nil end
end

function GuildOS:_IsEventLimitCopy(at, max)
    local s = self.db and self.db.settings
    if not (s and at and max) then return false end
    if s.eventMaxRankAt == at and s.eventMaxRank == max then return true end
    return s.eventMaxRankSeen ~= nil and s.eventMaxRankSeen[at] == max
end

-- Who creates calendar events (issue #283): ranks 0 to this. The guild's, stamped and published as the
-- officer threshold is, and never fewer ranks than the officers: unset, the officers alone.
function GuildOS:EventMaxRank()
    local s = self.db and self.db.settings
    local officers = (s and s.officerMaxRank) or 1
    return math.max(officers, (s and s.eventMaxRank) or officers)
end

function GuildOS:MayCreateEvents()
    if not IsInGuild() then return false end
    local _, _, rankIndex = GetGuildInfo("player")
    return rankIndex ~= nil and rankIndex <= self:EventMaxRank()
end

-- A named player whose rank lets them create events, read off the roster as IsOfficerByName reads it.
function GuildOS:MayCreateEventsByName(fullName)
    return self:HasRankUpToByName(fullName, self:EventMaxRank())
end

-- Only an officer changes it, as the officer threshold; the stamp only moves forward.
function GuildOS:SetEventMaxRank(maxRank)
    if not self:IsOfficer() then return false end
    if type(maxRank) ~= "number" or maxRank < 0 or maxRank > MAX_RANK_INDEX or maxRank ~= math.floor(maxRank) then return false end
    local s = self.db.settings
    s.eventMaxRank = maxRank
    local at = math.max(GetServerTime(), (s.eventMaxRankAt or 0) + 1)
    while s.officerMaxRankAt == at and s.officerMaxRank == maxRank do at = at + 1 end
    s.eventMaxRankAt = at
    self:_SeeEventLimit(s.eventMaxRankAt, maxRank)
    self:PublishEventMaxRank(true)
    return true
end

function GuildOS:PublishEventMaxRank(justChanged)
    local s = self.db and self.db.settings
    if not (s and s.eventMaxRankAt and self.SyncService and (justChanged or self:IsOfficer())) then return end
    self.SyncService:Publish("guildcfg", "events", { max = s.eventMaxRank }, { rev = s.eventMaxRankAt })
end

-- Newest wins, as OnOfficerMaxRankSync; two changes in the same second settle on the fewer ranks.
function GuildOS:OnEventMaxRankSync(env)
    local data = env and env.data
    local at = env and tonumber(env.rev)
    local max = type(data) == "table" and type(data.max) == "number" and data.max
    if not (at and at > 0 and at < math.huge and max) then return end
    if max < 0 or max > MAX_RANK_INDEX or max ~= math.floor(max) then return end
    at = math.min(at, GetServerTime() + RANK_FUTURE_SLACK)
    local s = self.db.settings
    self:_SeeEventLimit(at, max)
    -- The officer threshold we hold is an old client's copy of this change (#331), even of one
    -- older than the limit we keep: back to the one before it, unless that was a copy too.
    if s.officerMaxRankAt == at and s.officerMaxRank == max then
        local prev, prevAt = s.officerMaxRankPrev, s.officerMaxRankPrevAt
        if self:_IsEventLimitCopy(prevAt, prev) then prev, prevAt = nil, nil end
        s.officerMaxRank, s.officerMaxRankAt = prev, prevAt
    end
    local held = s.eventMaxRankAt
    if held and (at < held or (at == held and max >= (s.eventMaxRank or 0))) then return end
    s.eventMaxRank, s.eventMaxRankAt = max, at
    -- An open calendar shows the New Event button the moment the limit lets this rank in.
    if self.Calendar and self.Calendar.Refresh then self.Calendar:Refresh() end
end

-- Check whether a named player (may include realm, e.g. "Name-Realm") is an officer
-- by scanning the guild roster. Used to validate incoming officer-only messages.
function GuildOS:IsOfficerByName(fullName)
    local maxRank = (self.db and self.db.settings and self.db.settings.officerMaxRank) or 1
    return self:HasRankUpToByName(fullName, maxRank)
end

-- Whether a named player's guild rank is 0 to `maxRank`, by the roster: the officer check, with its
-- threshold as a parameter (issue #283).
function GuildOS:HasRankUpToByName(fullName, maxRank)
    if not IsInGuild() or not fullName then return false end
    -- Retail: connected realms put namesakes in one guild, so only the whole key is trusted: an
    -- officer's name on another realm carries no rank (ADR-0026). No realm means this client's.
    if GuildOS.Client and GuildOS.Client.isRetail then
        local key = self:KeyOfRosterName(fullName)
        local rank = self:RosterSnapshot().byKey[key]
        return rank ~= nil and rank ~= false and rank <= maxRank
    end
    -- Normalise: strip realm if present
    local shortName = fullName:match("^([^-]+)") or fullName
    local rank = self:RosterSnapshot().byShort[shortName]
    return rank ~= nil and rank <= maxRank
end

----------------------------------------------------------------------
-- Config accessors (Rule 8 — never read db.settings.* directly from UI)
----------------------------------------------------------------------
function GuildOS:GetSetting(key)
    return self.db and self.db.settings and self.db.settings[key]
end

function GuildOS:SetSetting(key, value)
    if self.db and self.db.settings then
        self.db.settings[key] = value
    end
end

-- Do the guild's lines (crafters, wishlist, soft reserves) go on this item tooltip?
-- "always", "shift" or "off" (issue #39). A link clicked in chat counts as asked for:
-- shift-clicking it pastes it into the chat box instead.
-- ponytail: pressing Shift mid-hover only shows up where the owner refreshes its
-- tooltip (bags, character, action bars, every 0.2s); elsewhere hover again.
function GuildOS:ShowsItemTooltipInfo(tooltip)
    local mode = self:GetSetting("itemTooltip")
    if mode == "off" then return false end
    return mode ~= "shift" or tooltip == ItemRefTooltip or IsShiftKeyDown()
end

----------------------------------------------------------------------
-- Dates in the client's language (issue #307)
----------------------------------------------------------------------
-- The game's date() names the weekday and the month (%a %A %b %B) in English on every client, so a
-- frFR calendar said "Monday, 09 Nov 2026". LocalDate takes date()'s own format and fills those four
-- from the translations; the rest (%d %H %M %Y, %%) is date()'s. A whole date's layout is the
-- translation's too: callers pass it as L["%A, %d %b %Y"], which a language may reorder, put the year
-- first or name the month in full (%B). tools/date-names.lua fails on a date() whose format names one.
-- "May" is the month's one key for both: every language's full name, short enough for either.
local dateNames   -- built at the first call, once every Locales file has filled L
local function namesOfDates()
    dateNames = dateNames or {
        a = { L["Sun"], L["Mon"], L["Tue"], L["Wed"], L["Thu"], L["Fri"], L["Sat"] },
        A = { L["Sunday"], L["Monday"], L["Tuesday"], L["Wednesday"], L["Thursday"], L["Friday"], L["Saturday"] },
        b = { L["Jan"], L["Feb"], L["Mar"], L["Apr"], L["May"], L["Jun"],
              L["Jul"], L["Aug"], L["Sep"], L["Oct"], L["Nov"], L["Dec"] },
        B = { L["January"], L["February"], L["March"], L["April"], L["May"], L["June"],
              L["July"], L["August"], L["September"], L["October"], L["November"], L["December"] },
    }
    return dateNames
end

function GuildOS:LocalDate(fmt, timestamp)
    local t = date("*t", timestamp)
    local names = namesOfDates()
    local localized = tostring(fmt or ""):gsub("%%(.)", function(c)
        local list = names[c]
        if not list then return "%" .. c end   -- date()'s own, %% included
        local name = list[(c == "a" or c == "A") and t.wday or t.month] or ""
        return (name:gsub("%%", "%%%%"))       -- a name is text to date(), never a format
    end)
    return date(localized, timestamp)
end

----------------------------------------------------------------------
-- Server time and the player's own. Guild events run on the server's clock (the minimap clock: Central,
-- UTC-6, on this realm); every time shown says it in server time and, when the player's computer runs on
-- another zone, in theirs too.
----------------------------------------------------------------------
GuildOS.SERVER_UTC_OFFSET = -360   -- minutes; the fallback before the game clock is read

local function wrapMinutes(d)
    if d > 720 then d = d - 1440 elseif d < -720 then d = d + 1440 end
    return math.floor(d / 30 + 0.5) * 30
end
-- US summer time at `ts` for a clock `stdOff` minutes from UTC in winter: second Sunday of March 2:00 to
-- first Sunday of November 2:00. The realm clock follows it, so a date in spring is not a date in winter.
local function usSummer(ts, stdOff)
    local t = date("!*t", ts + stdOff * 60)
    local function dow(y, m, d)   -- 0 = Sunday
        local tt = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
        if m < 3 then y = y - 1 end
        return (y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400) + tt[m] + d) % 7
    end
    local function nthSun(m, n) local first = 1 + (7 - dow(t.year, m, 1)) % 7; return first + 7 * (n - 1) end
    local mar, nov = nthSun(3, 2), nthSun(11, 1)
    local cur = t.month * 10000 + t.day * 100 + t.hour
    return cur >= (3 * 10000 + mar * 100 + 2) and cur < (11 * 10000 + nov * 100 + 1)
end
-- The server clock minus UTC, in minutes at `ts` (now when left out). Read from the game clock, so it is right on any
-- realm; for a US realm it is moved by summer time between today and `ts`.
function GuildOS:ServerUtcOffset(ts)
    if not (GetGameTime and GetServerTime) then return self.SERVER_UTC_OFFSET end
    local sh, sm = GetGameTime()
    if not sh or (sh == 0 and sm == 0) then return self.SERVER_UTC_OFFSET end
    local now = GetServerTime()
    local u = date("!*t", now)
    local off = wrapMinutes((sh * 60 + sm) - (u.hour * 60 + u.min))
    if ts and off >= -480 and off <= -240 then
        local std = off - (usSummer(now, off) and 60 or 0)
        off = std + (usSummer(ts, std) and 60 or 0)
    end
    return off
end
-- The player's computer clock minus UTC, in minutes, at `ts` (summer time included).
function GuildOS:LocalUtcOffset(ts)
    ts = ts or (GetServerTime and GetServerTime()) or time()
    local l, u = date("*t", ts), date("!*t", ts)
    local d = (l.hour * 60 + l.min) - (u.hour * 60 + u.min)
    if l.yday ~= u.yday then d = d + ((l.year > u.year or (l.year == u.year and l.yday > u.yday)) and 1440 or -1440) end
    return wrapMinutes(d)
end
local function clock12(t)
    local s = date("!%I:%M %p", t):gsub("^0", ""):gsub(":00 ", " ")
    return s
end
local function day(t) local s = date("!%b %d", t); return (s:gsub(" 0", " ")) end
-- "Feb 20, 12:00 AM server (1:00 AM yours)". `noDate`: the clock alone. Same zone: the server time alone.
function GuildOS:BothTimes(ts, noDate)
    local so, lo = self:ServerUtcOffset(ts) * 60, self:LocalUtcOffset(ts) * 60
    local st, lt = ts + so, ts + lo
    local server = (noDate and "" or (day(st) .. ", ")) .. clock12(st) .. " server"
    if so == lo then return server .. " time" end
    local mine = clock12(lt) .. " yours"
    if day(st) ~= day(lt) then
        if noDate then mine = mine .. (lt < st and ", the day before" or ", the next day")
        else mine = day(lt) .. ", " .. mine end
    end
    return server .. " (" .. mine .. ")"
end

----------------------------------------------------------------------
-- Feature toggles (Rule 8 — never read db.settings.modules directly).
-- Keys are the feature ids from UI/FeatureRegistry.lua. Default is ON:
-- an absent key means "never touched", not "off". `core` features can
-- never be turned off — that is how a user would lock themselves out of
-- the Settings window that would turn them back on.
----------------------------------------------------------------------
-- Off for whoever has not chosen, until a release takes the name off this list (issue #232): these
-- publish on the guild's channel or open a window, and they shipped with no client to try them on.
-- A list and not a default in db.settings.modules: a default is saved into every player's file, and a
-- later release could not turn it on for them. Somebody who chose keeps their choice either way.
-- Empty since the journal and the founding were tried on the live game (issue #289): left off, no
-- founding reached guildos.me and the site's founding achievements were never earned.
local OFF_UNTIL_TESTED = {}

function GuildOS:IsFeatureEnabled(id)
    if type(id) ~= "string" then return false end
    -- UI loads after Core, so the registry is resolved per call, not per load.
    local def = self.UI and self.UI.GetFeature and self.UI:GetFeature(id)
    if def and def.core then return true end
    local mods = self.db and self.db.settings and self.db.settings.modules
    if OFF_UNTIL_TESTED[id] and (not mods or mods[id] == nil) then return false end
    if not mods then return true end
    return mods[id] ~= false
end

function GuildOS:SetFeatureEnabled(id, enabled)
    if type(id) ~= "string" then return end
    local def = self.UI and self.UI.GetFeature and self.UI:GetFeature(id)
    if def and def.core then return end
    if not (self.db and self.db.settings) then return end
    self.db.settings.modules = self.db.settings.modules or {}
    -- GetChecked() returns true or nil (never false) in TBC, so store an
    -- explicit boolean — IsFeatureEnabled compares against false.
    enabled = enabled and true or false
    self.db.settings.modules[id] = enabled
    if self.UI and self.UI.OnFeatureToggled then self.UI:OnFeatureToggled(id, enabled) end
end

----------------------------------------------------------------------
-- Loot distribution system chosen by the guild (Settings, officer).
-- Drives the default Loot Master flow; read by features that present
-- loot UI. "rolls" = /roll MS/OS (default), "tmb"/"wishlist" = interest
-- lists, "dkp" = the Points economy.
----------------------------------------------------------------------
-- `retail = false`: not offered on retail. That's My BiS is Classic only (issue #185).
-- "plus1", "dkpbid" and "dkpsealed" (issue #334) are ready-made loot rules of the loot master
-- (LootRule:FromLegacy), which retail does not have: the +1 counter, and DKP won by an open bid or by
-- a sealed one that pays the second price. "sk" and "karma" (issue #337) are two more: Suicide Kings,
-- a list whose winner drops to the end, and karma, a bonus added to the roll of which the winner
-- loses half. "council" (issue #336): the guild's officers vote among whoever asked, and the master
-- looter confirms.
GuildOS.LOOT_SYSTEMS = {
    { key = "rolls",    label = "/roll (MS/OS)" },
    { key = "plus1",    label = "MS > OS +1", retail = false },
    { key = "tmb",      label = "TMB", retail = false },
    { key = "wishlist", label = "Wishlist" },
    { key = "dkp",      label = "DKP / Points" },
    { key = "dkpbid",   label = "DKP bidding", retail = false },
    { key = "dkpsealed", label = "DKP sealed second-price", retail = false },
    { key = "epgp",     label = "EPGP" },
    { key = "sk",       label = "Suicide Kings", retail = false },
    { key = "karma",    label = "Karma", retail = false },
    { key = "council",  label = "Loot council", retail = false },
    { key = "external", label = "External / Off" },
}

-- The loot systems this client offers, in order.
function GuildOS:LootSystemsHere()
    local out = {}
    for _, sys in ipairs(self.LOOT_SYSTEMS) do
        if not (sys.retail == false and self.Client.isRetail) then out[#out + 1] = sys end
    end
    return out
end

-- Whether `key` is a loot system this client offers.
local function lootSystemHere(key)
    for _, sys in ipairs(GuildOS:LootSystemsHere()) do
        if sys.key == key then return true end
    end
    return false
end
function GuildOS:IsLootSystemHere(key) return lootSystemHere(key) end

-- The loot system in force (issue #338): the one the raid's active core chose for itself, else the
-- guild's. `coreName` asks for another core; "" is the guild's own, whatever core is active.
-- With the raid night's own rule in force (the site's, guildos-web#516), the loot system of before
-- that rule reads closest to, so the announce and the screens follow the rule being played.
function GuildOS:GetLootSystem(coreName)
    if coreName == nil then
        local LR = self.LootRule
        local night = LR and LR.Night and self.db and LR:Night()
        if night then return LR:SystemOf(night) end
    end
    return self:BaseLootSystem(coreName)
end

-- The same without the night's rule: what the core, or the guild, chose.
function GuildOS:BaseLootSystem(coreName)
    local CM = self.CoreManager
    if coreName ~= "" and CM and CM.GetLootSystem and self.db and self.db.cores then
        local own = CM:GetLootSystem(coreName)
        if own and lootSystemHere(own) then return own end
    end
    return self:GetSetting("lootSystem") or "rolls"
end

-- A loot system's name on its button. On retail nobody /rolls: "rolls" is the free roll, where whoever
-- received a tradeable item awards it to the raid's best answer (TradeCouncil, issue #185).
function GuildOS:LootSystemLabel(sys)
    if sys.key == "rolls" and self.Client.isRetail then return L["Free roll"] end
    if sys.key == "dkpbid" then return L["DKP bidding"] end
    if sys.key == "dkpsealed" then return L["DKP sealed second-price"] end
    if sys.key == "sk" then return L["Suicide Kings"] end
    if sys.key == "karma" then return L["Karma"] end
    if sys.key == "council" then return L["Loot council"] end
    return sys.label
end

-- True unless the loot system in force has opted out of GuildOS loot handling entirely
-- ("external": loot is run by Gargul/RCLootCouncil/etc.).
function GuildOS:LootSystemActive()
    return self:GetLootSystem() ~= "external"
end

-- The guild's loot system, or with `coreName` that core's own (issue #338; nil for a core goes back to
-- following the guild). Returns false when a core's choice was not saved.
function GuildOS:SetLootSystem(sys, coreName)
    local ofCore = coreName ~= nil and coreName ~= ""
    if ofCore then
        if not (self.CoreManager and self.CoreManager:SetLootSystem(coreName, sys)) then return false end
    else
        self:SetSetting("lootSystem", sys)
    end
    -- EPGP is its own system (issue #319): choosing it puts the points in EPGP, and going back to DKP
    -- takes them out of it. The standings are the same rows either way: nothing is lost.
    -- A core's choice moves that core's own pool.
    local pool = ofCore and coreName or nil
    if self.Points and self.Points.GetMode and self.db and self.db.points and self:IsOfficer() then
        local mode = self.Points:GetMode(pool)
        if sys == "epgp" and mode ~= "epgp" then self.Points:SetMode("epgp", pool)
        elseif (sys == "dkp" or sys == "dkpbid" or sys == "dkpsealed") and mode == "epgp" then
            self.Points:SetMode("dkp", pool)
        end
    end
    -- A loot system is a ready-made loot rule: choosing one puts its rule in force again, over the
    -- changes an officer had made to the one before (issue #334). A core's own rule went with its
    -- choice (CoreManager:SetLootSystem).
    if not ofCore and self.LootRule and self.db and self.db.settings and self.db.settings.lootRule ~= nil
        and self:IsOfficer() then
        self.LootRule:Set(nil)
    end
    -- On retail the system decides who may award an offered item, on every member's client: an
    -- officer's choice is stamped and published, as the officer threshold is (issue #185).
    if not ofCore and self.Client.isRetail and self:IsOfficer() then
        local s = self.db.settings
        s.lootSystemAt = math.max(GetServerTime(), (s.lootSystemAt or 0) + 1)
        self:PublishLootSystem()
    end
    self:OnLootSystemChanged()
    return true
end

-- The loot system in force may be another one: the guild's or a core's changed, or another core is
-- now the raid's (issue #338).
function GuildOS:OnLootSystemChanged()
    -- Loot Master follows the system: "external" silences it entirely (no
    -- roll popups, ML window, council, or /roll capture — and with no awards
    -- the loot history stops growing too). SetEnabled hides any open frames
    -- immediately; the runtime gate keeps new ones from opening.
    if self.LootMaster and self.LootMaster.SetEnabled then
        self.LootMaster:SetEnabled(self.LootMaster:IsModuleEnabled())
    end
    -- Re-surface only the access points the new system needs (no reload).
    if self.UpdateLootSystemUI then self:UpdateLootSystemUI() end
end

-- An officer's loot system to the guild, on retail (issue #185): when it changes, and again on the
-- officers' regular sync, for a client that missed it. Forever keeps it each client's own, as before.
function GuildOS:PublishLootSystem()
    if not self.Client.isRetail then return end
    local s = self.db and self.db.settings
    if not (s and s.lootSystemAt and self.SyncService and self:IsOfficer()) then return end
    self.SyncService:Publish("guildcfg", "lootsys", { sys = self:GetLootSystem("") }, { rev = s.lootSystemAt })
end

-- The guild's loot system from an officer (SyncService has checked the officer and GUILD): the newest
-- stamp wins, and two in the same second settle on the same one on every client. Retail only.
function GuildOS:OnLootSystemSync(env)
    if not self.Client.isRetail then return end
    local data = env and env.data
    local at = env and tonumber(env.rev)
    local sys = type(data) == "table" and data.sys
    if self.Compat.IsSecret(sys) or type(sys) ~= "string" or not lootSystemHere(sys) then return end
    if not (at and at > 0 and at < math.huge) then return end
    at = math.min(at, GetServerTime() + RANK_FUTURE_SLACK)
    local s = self.db.settings
    local held = s.lootSystemAt
    if held and (at < held or (at == held and sys >= self:GetLootSystem(""))) then return end
    s.lootSystem, s.lootSystemAt = sys, at
    if self.UpdateLootSystemUI then self:UpdateLootSystemUI() end
end

-- Each loot system exposes only its own UI so players never see screens
-- that don't apply: wishlist/TMB -> wishlist access; DKP -> DKP access;
-- plain /roll -> neither. A system whose module is absent (retail, ADR-0026) shows nothing.
function GuildOS:LootSystemShowsWishlist()
    if not self.Wishlist then return false end
    local s = self:GetLootSystem()
    -- A loot council (issue #336) lists its candidates by the wishlist too.
    return s == "wishlist" or s == "tmb" or s == "council"
end

-- Whether the loot system in force (or `sys`, the one an item was announced under) runs on the points
-- economy: DKP, or EPGP (issue #319). And DKP by bids (issue #334), which spends the same points.
function GuildOS:LootSystemUsesPoints(sys)
    local s = sys or self:GetLootSystem()
    return s == "dkp" or s == "epgp" or s == "dkpbid" or s == "dkpsealed"
end

-- And where the rule in force keeps a queue or a bonus account (Suicide Kings, karma, issue #337): the
-- points window is where each one is looked at.
function GuildOS:LootSystemShowsDKP()
    if not self.Points then return false end
    if self:LootSystemUsesPoints() then return true end
    local LR = self.LootRule
    return (LR and LR.ShowsAccounts and self.db and self:LootSystemActive() and LR:ShowsAccounts()) and true or false
end

----------------------------------------------------------------------
-- Player self-service profile: the roles this character is willing to
-- play. Stored locally, mirrored into our own member row, and broadcast
-- so the Raider Roster + guildmates pick it up with no officer input.
----------------------------------------------------------------------
function GuildOS:GetMyRoles()
    return (self.db and self.db.profile and self.db.profile.prefRoles) or {}
end

function GuildOS:SetMyRoles(roles)
    self.db.profile = self.db.profile or {}
    self.db.profile.prefRoles = roles or {}
    local key = self:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    self.db.members = self.db.members or {}
    self.db.members[key] = self.db.members[key] or {}
    self.db.members[key].prefRoles = self.db.profile.prefRoles
    if self.CommSystem and self.CommSystem.BroadcastMyData then
        self.CommSystem:BroadcastMyData(true)
    end
    if self.RaiderRoster then self.RaiderRoster:Refresh() end
end

