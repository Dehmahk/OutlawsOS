----------------------------------------------------------------------
-- OutlawOS - Substitute pool (2.04.00)
-- A friendly layer on the "available for a group" list (/outlawos avail): say you can fill in at short notice, and the raid leader
-- can see who. It uses the same list, so it syncs and expires like any listing.
--   /outlawos sub [tank|healer|dps|any] [note]    list yourself as a substitute for a day
--   /outlawos sub off                              take yourself off
--   /outlawos subs                                 who is listed as a substitute now
----------------------------------------------------------------------
local SP = {}
GuildOS.SubPool = SP
local TTL = 24 * 3600
local function now() return (GetServerTime and GetServerTime()) or time() end

function SP:Set(rest)
    local LFG = GuildOS.LFGBoard
    if not LFG then GuildOS:Print("The availability list is not available here."); return end
    rest = strtrim(rest or "")
    if rest:lower() == "off" then
        LFG:ClearAvailable()
        GuildOS:Print("You are no longer listed as a substitute.")
        return
    end
    local first, tail = rest:match("^(%S*)%s*(.-)$")
    local role = (first or ""):upper()
    local roles = ({ TANK = "T", HEALER = "H", HEAL = "H", DPS = "D", ANY = nil })[role]
    local note = tail
    if not ({ TANK = 1, HEALER = 1, HEAL = 1, DPS = 1, ANY = 1 })[role] then note = rest; role = "ANY" end
    local entry = LFG:SetAvailable(role == "HEAL" and "HEALER" or role, "Sub: " .. (note ~= "" and note or "can fill in"), TTL)
    GuildOS:Print("You are listed as a substitute for 24 hours: " .. tostring(entry and entry.note or ""))
end

function SP:List()
    local LFG = GuildOS.LFGBoard
    if not (LFG and GuildOS.db and GuildOS.db.lfgBoard) then GuildOS:Print("The availability list is not available here."); return end
    local n = 0
    for _, e in ipairs(LFG:ActiveList(GuildOS.db.lfgBoard, now())) do
        if e.note:lower():find("^sub") then
            n = n + 1
            local mins = math.max(0, math.floor((now() - (e.ts or now())) / 60))
            GuildOS:Print(string.format("  |cffFFD700%s|r  %s  %s  (listed %s ago)", e.name, e.role or "ANY", e.note, mins >= 60 and (math.floor(mins / 60) .. "h") or (mins .. "m")))
        end
    end
    if n == 0 then GuildOS:Print("Nobody is listed as a substitute. Members can use /outlawos sub.") end
end
