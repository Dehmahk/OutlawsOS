----------------------------------------------------------------------
-- Guild OS - Dungeon log (issue #210, guildos.me #242)
--
-- A dungeon clear, written into my own journal. Entering a 5-player dungeon opens a run, a boss
-- killed inside it counts, and the clear is written once per run.
--
-- Two kinds of dungeon:
--   * The catalogued new ones (Data/ForeverDungeons.lua): matched by instance and encounter ids, and
--     cleared by killing the final boss, exactly as before.
--   * Every other dungeon (the classic ones, and the new ones the catalogue has no ids for yet:
--     The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, Shaper's Terrace).
--     Until 1.50.01 these were never logged at all, so Bounty Board clears, raffle entries, My Toon's
--     runs and Notoriety missed them. They are cleared by a known final boss's name, by every boss
--     the guide lists going down, or, when neither shows, by leaving with 3 or more bosses down.
--
-- Leaving for more than 15 minutes (a logout inside counts as leaving) or entering any other
-- instance ends the run; dying and running back before the clear keeps it. A run is one
-- character's: the saved variables are the account's, and an alt would otherwise inherit it.
--
-- Separate from RaidTracker, which leaves dungeons alone on purpose. Each client records only its
-- own character. Every clear also adds to a lifetime count per character (db.dungeonTally), because
-- the journal keeps only 30 days and My Toon's "all time" figures read it.
--
-- WoW: Forever only.
----------------------------------------------------------------------
if GuildOS.Client.isAnniversary or GuildOS.Client.isRetail then return end

local DungeonLog = {}
GuildOS.DungeonLog = DungeonLog

local Compat = GuildOS.Compat
local AWAY_S = 15 * 60
local MIN_KILLS = 3      -- bosses down, for a clear by leaving (a dungeon whose final boss went unseen)

-- Final bosses by name (English client), for the dungeons the catalogue has no ids for.
local FINAL_NAMES = {}
for _, n in ipairs({
    -- new Forever dungeons not yet in the catalogue
    "Min'loth the Serpent", "Overlord Mugg", "Zarla Ober", "Blazeroar", "Varrox Bleakhoof", "Nanaya",
    -- classic
    "Taragaman the Hungerer", "Mutanus the Devourer", "Edwin VanCleef", "Archmage Arugal", "Aku'mai",
    "Bazil Thredd", "Mekgineer Thermaplugg", "Charlga Razorflank", "Amnennar the Coldbringer",
    "Bloodmage Thalnos", "Arcanist Doan", "Herod", "High Inquisitor Whitemane", "Archaedas",
    "Chief Ukorz Sandscalp", "Princess Theradras", "Shade of Eranikus", "Emperor Dagran Thaurissan",
    "Overlord Wyrmthalak", "General Drakkisath", "King Gordok", "Prince Tortheldrin", "Immol'thar",
    "Alzzin the Wildshaper", "Baron Rivendare", "Balnazzar", "Darkmaster Gandling",
}) do FINAL_NAMES[n:lower()] = true end

local function dungeonOf(instanceID)
    local cat = GuildOS.ForeverDungeons
    return cat and cat.byInstance[instanceID] or nil
end

local function slug(name)
    local s = tostring(name or ""):lower():gsub("^the ", ""):gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
    return s
end

-- How many bosses the Groups tab's guide lists for a dungeon (rares left out), for "full clear".
local function guideCount(name)
    local guide = GuildOS.DungeonGuide
    if type(guide) ~= "table" then return nil end
    local key = slug(name)
    if key == "" then return nil end
    local e = guide[key]
    if not e then
        for k, v in pairs(guide) do
            if k:find(key, 1, true) or key:find(k, 1, true) then e = v break end
        end
    end
    if type(e) ~= "table" or type(e.bosses) ~= "table" then return nil end
    local n = 0
    for _, b in ipairs(e.bosses) do
        if not (type(b.note) == "string" and b.note:find("Rare")) then n = n + 1 end
    end
    return n > 0 and n or nil
end

function DungeonLog:Initialize()
    if not self.frame then
        self.frame = CreateFrame("Frame")
        Compat.RegisterEvent(self.frame, "PLAYER_ENTERING_WORLD")
        Compat.RegisterEvent(self.frame, "ZONE_CHANGED_NEW_AREA")
        Compat.RegisterEvent(self.frame, "ENCOUNTER_END")
        Compat.RegisterEvent(self.frame, "PLAYER_LOGOUT")
        self.frame:SetScript("OnEvent", function(_, event, ...)
            if event == "PLAYER_LOGOUT" then
                DungeonLog:OnLogout(GetServerTime())
            elseif event == "ENCOUNTER_END" then
                local encounterID, encounterName, _, _, success = ...
                DungeonLog:OnEncounterEnd(encounterID, success, encounterName)
            else
                DungeonLog:OnZone(GetServerTime())
            end
        end)
    end
    self:OnZone(GetServerTime())
end

-- Guild members in my party, me included, as the client can read them. A member it keeps secret is not
-- counted, so this can only come out low.
local function partyOutlaws()
    local members = Compat.GroupRoster()
    local outlaws = IsInGuild() and 1 or 0
    for key in pairs(members) do
        if GuildOS.db.members and GuildOS.db.members[key] then outlaws = outlaws + 1 end
    end
    return outlaws
end

local function killCount(run)
    local n = 0
    for _ in pairs(run.kills or {}) do n = n + 1 end
    return n
end

----------------------------------------------------------------------
-- 1.51.62: Scarlet Monastery counts for the Bounty Board only once all four wings are cleared (Victoria, Dec 9).
-- Each wing's last boss logs the wing as a run (not a bounty clear). The wing that completes the set in the same
-- board week (Monday to Sunday) is the one clear, with the fewest Outlaws any of the four wings had.
----------------------------------------------------------------------
local SM_WINGS = { ["bloodmage thalnos"] = "Graveyard", ["arcanist doan"] = "Library", ["herod"] = "Armory",
    ["high inquisitor whitemane"] = "Cathedral" }
DungeonLog.SM_WINGS = SM_WINGS
local function isSM(name) return tostring(name or ""):lower():find("scarlet monastery", 1, true) ~= nil end
DungeonLog.IsScarlet = isSM
local function boardWeek(t)
    local d = date("*t", t)
    local back = (d.wday + 5) % 7          -- days since Monday
    return time({ year = d.year, month = d.month, day = d.day - back, hour = 0, min = 0, sec = 0 })
end
DungeonLog.BoardWeek = boardWeek
-- My wings this week: { week, wings = { Graveyard = outlaws, ... }, done = true once the set counted }.
function DungeonLog:ScarletWeek(now)
    local wk = boardWeek(now or GetServerTime())
    local w = GuildOS.db.smWings
    if type(w) ~= "table" or w.week ~= wk then w = { week = wk, wings = {} }; GuildOS.db.smWings = w end
    return w
end

-- Write the clear once: the journal entry, and my lifetime count.
local function writeClear(run, wing)
    if run.cleared then return nil end
    run.cleared = true
    local n = killCount(run)
    local outlaws = math.max(run.outlaws or 0, partyOutlaws())
    local full = (run.total and n >= run.total) and true or false
    local onBoard = (GuildOS.EKO and GuildOS.EKO.BoardHas and GuildOS.EKO:BoardHas(run.name)) and true or false
    local dname = run.name
    if wing then
        -- One wing of Scarlet Monastery: a bounty clear only when it completes all four this week.
        local sw = DungeonLog:ScarletWeek()
        local prev = sw.wings[wing]
        sw.wings[wing] = prev and math.min(prev, outlaws) or outlaws
        local have, least = 0, outlaws
        for _, wn in pairs(SM_WINGS) do
            if sw.wings[wn] then have = have + 1; least = math.min(least, sw.wings[wn]) end
        end
        dname = "Scarlet Monastery: " .. wing
        if have >= 4 and not sw.done and onBoard then
            sw.done = true
            outlaws = least
            dname = "Scarlet Monastery (all 4 wings)"
            GuildOS:Print("|cffFFD700Scarlet Monastery:|r all 4 wings cleared this week. That's one Bounty Board clear!")
        else
            if onBoard and not sw.done then
                local left = {}
                for _, wn in ipairs({ "Graveyard", "Library", "Armory", "Cathedral" }) do if not sw.wings[wn] then left[#left + 1] = wn end end
                GuildOS:Print(string.format("|cffFFD700Scarlet Monastery:|r %s cleared (%d of 4 wings this week). The Bounty Board counts it once all 4 are done%s.",
                    wing, have, #left > 0 and (": still " .. table.concat(left, ", ")) or ""))
            end
            onBoard = false
        end
        run.cleared = false                 -- the next wing in the same instance logs too
        run.smDone = run.smDone or {}
        run.smDone[wing] = true
        run.kills = {}
        run.outlaws = 0                     -- each wing counts its own party
    end
    local e = GuildOS.Journal and GuildOS.Journal:Add("dungeon.clear", {
        dungeonId = run.dungeonId, dungeonName = dname, bosses = math.min(n, 20), fullClear = full,
        runId = run.runId .. (wing and (":" .. wing) or ""), outlaws = outlaws, onBoard = onBoard,
    })
    run.entry = e and e.id
    local tally = GuildOS.db.dungeonTally or {}
    GuildOS.db.dungeonTally = tally
    local t = tally[run.who] or { clears = 0, pts = 0 }
    tally[run.who] = t
    t.clears = t.clears + 1
    if onBoard and outlaws >= 3 then t.pts = t.pts + ((outlaws >= 5) and 2 or 1) end
    return e
end

local function clearByLeaving(run)
    if isSM(run.name) then return end      -- a wing counts by its last boss only
    if run.catalogued == false and not run.cleared and killCount(run) >= MIN_KILLS then writeClear(run) end
end

-- Where I am now: a run opens in any 5-player dungeon, carries on after a short trip out, and ends after
-- a long one, after the clear or in any other instance. Kept in the guild's db, so a /reload inside keeps it.
function DungeonLog:OnZone(now)
    local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local me = GuildOS:GetPlayerKey(Compat.PlayerName())
    local run = GuildOS.db.dungeonRun
    if run and (run.who ~= me or run.leftAt and now - run.leftAt > AWAY_S) then run, GuildOS.db.dungeonRun = nil, nil end
    if instanceType == "party" and instanceID and not Compat.IsSecret(instanceID) then
        if run and run.instanceID == instanceID then
            run.leftAt = nil
        else
            if run then clearByLeaving(run) end
            local d = dungeonOf(instanceID)
            local nm = d and d.name
            if not nm then
                nm = (type(name) == "string" and name ~= "" and not Compat.IsSecret(name)) and name or ("Dungeon " .. tostring(instanceID))
            end
            local id = d and d.id or slug(nm)
            if id == "" then id = "instance-" .. tostring(instanceID) end
            GuildOS.db.dungeonRun = {
                who = me, instanceID = instanceID, runId = instanceID .. ":" .. now, kills = {}, cleared = false,
                name = nm, dungeonId = id, catalogued = d and true or false,
                total = d and #d.bosses or guideCount(nm), outlaws = 0,
            }
        end
    elseif run and (run.cleared or instanceType ~= "none") then
        clearByLeaving(run)
        GuildOS.db.dungeonRun = nil
    elseif run and not run.leftAt then
        run.leftAt = now
        -- A dungeon whose final boss went unseen: leaving with enough bosses down is the clear.
        clearByLeaving(run)
    end
end

-- Logging out inside is leaving: tomorrow's run of the same dungeon is another run.
function DungeonLog:OnLogout(now)
    local run = GuildOS.db.dungeonRun
    if run and not run.leftAt then
        run.leftAt = now
        clearByLeaving(run)
    end
end

-- A boss down in my run; its final boss down is the clear, written once into my journal.
function DungeonLog:OnEncounterEnd(encounterID, success, encounterName)
    local run = GuildOS.db.dungeonRun
    if not run or run.leftAt or Compat.IsSecret(encounterID) or not (success == 1 or success == true) then return end
    run.kills = run.kills or {}
    run.outlaws = math.max(run.outlaws or 0, partyOutlaws())
    local e
    if run.catalogued or (run.catalogued == nil and dungeonOf(run.instanceID)) then
        -- a run opened by an older build has no `catalogued`: it was a catalogued one
        local d = dungeonOf(run.instanceID)
        if not d or not d.final then return end
        run.name, run.dungeonId, run.catalogued = run.name or d.name, run.dungeonId or d.id, true
        local known = false
        for _, id in ipairs(d.bosses) do
            if id == encounterID then known = true break end
        end
        if not known then return end
        run.kills[encounterID] = true
        local n = killCount(run)
        if run.cleared then
            if n == #d.bosses and run.entry and GuildOS.Journal then GuildOS.Journal:Complete(run.entry, n) end
            return
        end
        if encounterID ~= d.final then return end
        e = writeClear(run)
    else
        run.kills[encounterID] = true
        local n = killCount(run)
        if run.cleared then
            if run.total and n >= run.total and run.entry and GuildOS.Journal then GuildOS.Journal:Complete(run.entry, n) end
            return
        end
        local nm = (type(encounterName) == "string" and not Compat.IsSecret(encounterName)) and encounterName:lower() or nil
        if isSM(run.name) then
            -- Scarlet Monastery: each wing's last boss is that wing done (once a run).
            local wing = nm and SM_WINGS[nm]
            if not wing or (run.smDone and run.smDone[wing]) then return end
            e = writeClear(run, wing)
        else
            if not (nm and FINAL_NAMES[nm]) and not (run.total and n >= run.total) then return end
            e = writeClear(run)
        end
    end
    -- The first this client knows of, said to whoever was in it (issue #211): hopeful, local.
    if e and GuildOS.Journal:IsFirstClear(e) then
        GuildOS:Print(string.format(GuildOS.L["First clear of %s for %s!"], run.name or "?", GetGuildInfo("player") or ""))
    end
    return true
end

-- A character's lifetime clears and bounty points ({ clears, pts }), or nil.
function DungeonLog:Tally(key)
    local t = GuildOS.db and GuildOS.db.dungeonTally
    return t and key and t[key] or nil
end
