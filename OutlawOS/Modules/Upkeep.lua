----------------------------------------------------------------------
-- Upkeep (1.53.36): three small things that keep the addon quiet and light.
--   * Catch-up: the festivals' login reminders, and what happened while the player was away, said as one chat
--     line instead of one line per festival.
--   * Data size: an estimate of how much each saved store holds, a warning when the saved data has grown
--     large, and /outlawos perf mem for the full list.
--   * Away clock: when the player was last in the game, for the first of those.
----------------------------------------------------------------------
local Up = {}
GuildOS.Upkeep = Up

local WINDOW = 75            -- seconds after login the notes are held, so they go out together
local AWAY_MIN = 4 * 3600    -- shorter than this, "since you were away" says nothing
local WARN_TOTAL = 12 * 1024 * 1024
local WARN_STORE = 4 * 1024 * 1024

local notes, flushed = {}, false

local function st() GuildOS.db.upkeep = GuildOS.db.upkeep or {}; return GuildOS.db.upkeep end
local function nowT() return (GetServerTime and GetServerTime()) or time() end

local function span(secs)
    local d, h = math.floor(secs / 86400), math.floor(secs % 86400 / 3600)
    if d > 0 then return string.format("%dd %dh", d, h) end
    return string.format("%dh", math.max(1, h))
end

-- A note from a module for this login's catch-up line. After the line is out, it goes straight to chat.
function GuildOS:CatchUp(text)
    if type(text) ~= "string" or text == "" then return end
    if flushed then self:Print(text) return end
    notes[#notes + 1] = text
end

local function awayParts(since)
    local parts = {}
    local RL = GuildOS.RosterLog
    if RL and RL.CountsSince then
        local ok, c = pcall(RL.CountsSince, RL, since)
        if ok and c then
            local gone = (c.leave or 0) + (c.kick or 0)
            if (c.join or 0) > 0 or gone > 0 then
                local bits = {}
                if c.join > 0 then bits[#bits + 1] = c.join .. " joined" end
                if gone > 0 then bits[#bits + 1] = gone .. " left" end
                parts[#parts + 1] = table.concat(bits, ", ")
            end
        end
    end
    local cal = GuildOS.Calendar
    if cal and cal.GetEvents then
        local ok, evs = pcall(cal.GetEvents, cal)
        if ok and type(evs) == "table" then
            local n = 0
            for _, e in pairs(evs) do if type(e) == "table" and (e.createdAt or 0) > since then n = n + 1 end end
            if n > 0 then parts[#parts + 1] = n .. " new calendar event" .. (n == 1 and "" or "s") end
        end
    end
    local EKO = GuildOS.EKO
    if EKO and EKO.NewerRelease then
        local ok, v = pcall(EKO.NewerRelease, EKO)
        if ok and v then parts[#parts + 1] = "OutlawOS " .. v .. " is out" end
    end
    return parts
end

local function flush()
    if flushed then return end
    flushed = true
    local s = st()
    local since = Up.since or 0
    local away = since > 0 and (nowT() - since) or 0
    local out = {}
    if away >= AWAY_MIN then
        for _, p in ipairs(awayParts(since)) do out[#out + 1] = p end
    end
    for _, n in ipairs(notes) do out[#out + 1] = n end
    notes = {}
    if #out == 0 then return end
    local head = away >= AWAY_MIN and ("|cffFFD700Since you were away (" .. span(away) .. "):|r ") or "|cffFFD700OutlawOS:|r "
    GuildOS:Print(head .. table.concat(out, " · "))
end

----------------------------------------------------------------------
-- Data size
----------------------------------------------------------------------
-- A rough byte count (what it would take to write out), taken in slices so a big store never stalls a frame.
local function measure(root)
    local bytes, nodes = 0, 0
    local stack, seen = { root }, { [root] = true }
    while #stack > 0 do
        local cur = table.remove(stack)
        bytes = bytes + 8
        for k, v in pairs(cur) do
            nodes = nodes + 1
            bytes = bytes + (type(k) == "string" and #k + 4 or 9)
            local tv = type(v)
            if tv == "string" then bytes = bytes + #v + 4
            elseif tv == "table" then
                bytes = bytes + 4
                if not seen[v] then seen[v] = true; stack[#stack + 1] = v end
            else bytes = bytes + 9 end
            if nodes % 15000 == 0 then coroutine.yield() end
        end
    end
    return bytes, nodes
end

-- Sizes of every top-level store of this guild's data, biggest first, handed to done(list, total).
function Up:Scan(done)
    local db = GuildOS.db
    if type(db) ~= "table" then return end
    if self.scanning then return end
    self.scanning = true
    local co = coroutine.create(function()
        local list, total = {}, 0
        for k, v in pairs(db) do
            if type(v) == "table" then
                local b, n = measure(v)
                list[#list + 1] = { key = tostring(k), bytes = b, nodes = n }
                total = total + b
            end
        end
        table.sort(list, function(a, b) if a.bytes ~= b.bytes then return a.bytes > b.bytes end return a.key < b.key end)
        return list, total
    end)
    local function step()
        local ok, list, total = coroutine.resume(co)
        if not ok then self.scanning = false; return end
        if coroutine.status(co) == "dead" then
            self.scanning = false
            self.last = { list = list, total = total, at = nowT() }
            if done then pcall(done, list, total) end
        else
            GuildOS.Compat.After(0.03, step)
        end
    end
    step()
end

local function mb(b) return string.format("%.2f MB", b / 1048576) end

function Up:Lines()
    local r = self.last
    if not r then return { "No size scan has finished yet." } end
    local out = { string.format("Saved data held by OutlawOS for this guild: about %s (an estimate of what is written to disk).", mb(r.total)),
        string.format("All of Lua right now: %.0f MB.", collectgarbage("count") / 1024), "Biggest stores:" }
    for i = 1, math.min(#r.list, 25) do
        local e = r.list[i]
        out[#out + 1] = string.format("  %s: %s (%d entries)", e.key, mb(e.bytes), e.nodes)
    end
    return out
end

local function quietNow()
    if InCombatLockdown and InCombatLockdown() then return false end
    local inInst = IsInInstance and IsInInstance()
    return not inInst
end

-- Three minutes after login, once the player is out of combat and instances: scan, and say so once a day if the
-- data has grown large. Settings.sizeWarnOff turns the message off; the scan itself is cheap and still runs.
local function maybeWarn(tries)
    if not (GuildOS.db and GuildOS.db.settings) then return end
    if not quietNow() then
        if (tries or 0) < 10 then GuildOS.Compat.After(60, function() maybeWarn((tries or 0) + 1) end) end
        return
    end
    Up:Scan(function(list, total)
        local big = list[1]
        if GuildOS.db.settings.sizeWarnOff then return end
        if total < WARN_TOTAL and not (big and big.bytes >= WARN_STORE) then return end
        local s = st()
        if s.sizeWarnedAt and nowT() - s.sizeWarnedAt < 86400 then return end
        s.sizeWarnedAt = nowT()
        local names = {}
        for i = 1, math.min(3, #list) do names[#names + 1] = string.format("%s %s", list[i].key, mb(list[i].bytes)) end
        GuildOS:Print(string.format("|cffFFD700OutlawOS saved data is large|r (about %s). Biggest: %s. /outlawos perf mem lists them all.",
            mb(total), table.concat(names, ", ")))
    end)
end

function Up:Initialize()
    local s = st()
    -- When the player was last in the game: written at logout and every five minutes, so a crash is covered.
    Up.since = s.activeAt or 0
    s.activeAt = nowT()
    if GuildOS.Compat.NewTicker then
        GuildOS.Compat.NewTicker(300, function() st().activeAt = nowT() end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function() pcall(function() st().activeAt = nowT() end) end)
    GuildOS.Compat.After(WINDOW, flush)
    GuildOS.Compat.After(180, function() maybeWarn(0) end)
end
