----------------------------------------------------------------------
-- OutlawOS - the export for outside tools (1.51.61)
--
-- A small, versioned table of what tools outside the game read: OutlawBot (the guild's Discord bot) and the
-- OutlawOS Companion. It is its own saved variable, OutlawOSExport, so it sits at the top of the account's
-- SavedVariables\OutlawOS.lua and a tool reads it without parsing the whole guild database.
--
-- The game writes saved variables only on /reload and logout, so the export is rebuilt then (PLAYER_LOGOUT runs
-- before the save). Its shape is the contract: fields are added, never renamed or removed, while `v` is 1.
--
--   OutlawOSExport = {
--     v = 1,                  -- the format; a tool refuses one it does not know
--     at = 1797000000,        -- when it was written (Unix seconds, UTC)
--     addon = "1.51.61",      -- the OutlawOS that wrote it
--     guild = "Eastern Kingdoms Outlaws", realm = "...", by = "Vyctoria Windwhisper",
--     calendar = {            -- the guild's events from a day ago to 60 days ahead, by start, at most 100
--       { id = "...", title = "...", start = 1797123456,   -- start: Unix seconds, UTC
--         kind = "SOCIAL",    -- RAID, DUNGEON, PVP, FARM, SOCIAL or OTHER
--         size = 40, note = "...", location = "...", author = "...",
--         level = "...", lead = "...", repeats = true|false,
--         canceled = true|false, going = 12, alliance = true|false },
--     },
--     roster = {              -- the guild roster for the Outlaws app; only with the web companion switched on
--       complete = true|nil,  -- true when `members` is the whole guild, so a name missing from it has left
--       officerMax = 3,       -- ranks 0..officerMax are officers, absent until the officers chose
--       members = {           -- the web companion's line for each, without gear, crafting or looks
--         { key = "Name", name = "Name", class = "MAGE", race = "Gnome", level = 60, rank = "Officer",
--           rankIndex = 3, avgIlvl = 66, spec = "Frost", prefRoles = { "RANGED" },
--           professions = { { name = "Tailoring", skill = 300 } }, att25 = 88, main = "Key of the main",
--           joinedAt = 1797000000, lastUpdate = 1797000000 },
--       },
--     },
--   }
-- Alliance-only events and deleted ones are left out; a canceled one stays, with canceled = true, so a tool can
-- take it down. Names the Web tab keeps off the site are kept off the roster too.
----------------------------------------------------------------------
local OE = {}
GuildOS.OutlawExport = OE

OE.VERSION = 1
OE.BACK, OE.AHEAD, OE.MAX = 86400, 60 * 86400, 100

local function str(v, n)
    if type(v) ~= "string" then return nil end
    v = v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%c]", " ")
    if v == "" then return nil end
    return v:sub(1, n or 500)
end

function OE:Calendar()
    local cal = GuildOS.Calendar
    local out = {}
    if not (cal and cal.GetEvents and GuildOS.db and GuildOS.db.calendar) then return out end
    local now = GetServerTime()
    for id, e in pairs(cal:GetEvents() or {}) do
        local when = type(e) == "table" and tonumber(e.when)
        if when and when >= now - self.BACK and when <= now + self.AHEAD and not e.allianceOnly
            and not (cal.IsDeleted and cal:IsDeleted(id)) then
            local going = 0
            for _, r in pairs(type(e.rsvps) == "table" and e.rsvps or {}) do
                if type(r) == "table" and r.status == "yes" then going = going + 1 end
            end
            out[#out + 1] = {
                id = tostring(id), title = str(e.title, 100) or "Event", start = math.floor(when),
                kind = str(e.kind, 12) or "OTHER", size = tonumber(e.size), note = str(e.note, 1000),
                location = str(e.location, 100), author = str(e.author, 48), level = str(tostring(e.level or ""), 20),
                lead = str(e.lead, 48), repeats = type(e.series) == "table", canceled = e.canceled and true or false,
                going = going, alliance = e.shareAlliance and true or false,
            }
        end
    end
    table.sort(out, function(a, b) if a.start ~= b.start then return a.start < b.start end return a.id < b.id end)
    while #out > self.MAX do table.remove(out) end
    return out
end

-- The fields the app shows of each person. Gear, crafting, looks and the rest stay in the web companion's string.
OE.ROSTER_FIELDS = { "key", "name", "class", "race", "level", "rank", "rankIndex", "avgIlvl", "spec", "prefRoles",
    "professions", "att25", "main", "joinedAt", "lastUpdate" }

function OE:Roster()
    local companion = GuildOS.Companion
    if not (companion and companion.MemberLine and companion:IsEnabled() and GuildOS.db and GuildOS.db.members) then
        return nil
    end
    if companion:Refused() then return nil end
    local realm = GuildOS:GetClientRealm()
    local hidden = (GuildOS.db.web or {}).hidden
    local members = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local fullName, rankName, rankIndex, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        if fullName then
            local short = fullName:match("^([^-]+)") or fullName
            if not (hidden and hidden[short]) then
                local key = GuildOS:GetPlayerKey(short, fullName:match("-(.+)$") or realm)
                local line = companion.MemberLine(key, short, classFile, level, rankName, rankIndex)
                local out = {}
                for _, f in ipairs(self.ROSTER_FIELDS) do out[f] = line[f] end
                members[#members + 1] = out
            end
        end
    end
    if #members == 0 then return nil end
    local s = GuildOS.db.settings
    local max = s and s.officerMaxRank
    return {
        complete = GuildOS:WholeRoster() and true or nil,
        officerMax = type(max) == "number" and max >= 0 and max <= 9 and max == math.floor(max) and max or nil,
        members = members,
    }
end

function OE:Build()
    local guild, _, _, realm = GetGuildInfo and GetGuildInfo("player")
    if not guild then return end   -- out of a guild (or not loaded): keep the last export
    OutlawOSExport = {
        v = self.VERSION, at = GetServerTime(), addon = GuildOS.VERSION,
        guild = guild, realm = realm or (GetRealmName and GetRealmName()) or nil,
        by = GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player"),
        calendar = self:Calendar(),
    }
    -- Its own pcall: a roster that cannot be built must never cost the calendar.
    local ok, roster = pcall(self.Roster, self)
    if ok then OutlawOSExport.roster = roster
    elseif GuildOS.RecordError then GuildOS:RecordError("export roster: " .. tostring(roster)) end
end

function OE:Initialize()
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function() pcall(OE.Build, OE) end)
end
