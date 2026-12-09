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
--   }
-- Alliance-only events and deleted ones are left out; a canceled one stays, with canceled = true, so a tool can
-- take it down.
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

function OE:Build()
    local guild, _, _, realm = GetGuildInfo and GetGuildInfo("player")
    if not guild then return end   -- out of a guild (or not loaded): keep the last export
    OutlawOSExport = {
        v = self.VERSION, at = GetServerTime(), addon = GuildOS.VERSION,
        guild = guild, realm = realm or (GetRealmName and GetRealmName()) or nil,
        by = GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player"),
        calendar = self:Calendar(),
    }
end

function OE:Initialize()
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function() pcall(OE.Build, OE) end)
end
