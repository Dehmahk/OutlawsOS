----------------------------------------------------------------------
-- OutlawOS - Movie Night
-- The guild's weekly movie night, run in Discord: this file keeps the part that lives in the game.
--   * This week's genre, movie and start time, the genres open for submissions, the movies submitted for each
--     genre and the genre rotation: one record officers set, synced to everyone like the Bounty Hunter and
--     raffle records ("movie").
--   * The vote: an officer starts a Guild Poll from the genre's submissions, members vote on the Movies tab,
--     and "End vote" takes the winner (Modules/Polls.lua does the voting, so it syncs as polls always do).
--   * The movies the guild has watched, with who said Going and how members rated them (a short poll, 1 to 5).
--   * A card on Gilded Feather > Movies, a block on the Now tab's Events card, a one-line reminder at
--     login on the day, a reminder 15 minutes before for anyone who asked, and a "Movie Night" calendar
--     template (no role asked) made once for officers.
-- Everything is read from GuildOS.EKO:GetShared("movie"); only an officer can change it.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local EKO = GuildOS and GuildOS.EKO
if not EKO then return end

local MN = {}
EKO.Movie = MN
local DAY = 86400
local BUFF_NIGHTS = 3   -- the Movie Buff seal: this many movie nights with a Going answer
local DISCORD_LINK = "discord.gg/AdD9kFnQWu"

local function now() return GetServerTime and GetServerTime() or time() end
local function trim(s) return ((tostring(s or ""):match("^%s*(.-)%s*$"))) end
local function short(n) return n and (tostring(n):match("^([^-]+)") or tostring(n)) or nil end
local function clean(s, n) return GuildOS:SanitizeUserText(trim(s), n or 60) end

----------------------------------------------------------------------
-- The record
----------------------------------------------------------------------
-- { genre, movie, at (a time stamp or nil), subs ("Comedy, Horror"), rotation ("Fantasy, Comedy, ..."),
--   cands ("Comedy: A, B\nHorror: C"), votePoll (a Guild Poll id), prev ({ genre, movie, at, nights } before the last
--   "Mark watched", for Undo), history = { { movie, genre, at, who = { names }, rate = poll id,
--   seen = poll id (who says they watched at least half: option 1, the honor system) }, ... },
--   nights (how many nights in a row, 1 when absent) }
-- A run of nights (the Holiday nights: Dec 24, 25 and 26) keeps one movie a night in `movie`, in night order with
-- "; " between them, each night at the same clock time from `at`. "Mark watched" takes the first night off the run.
-- MN.View gives the night that is on now or next, as a one-night record, for everything that shows the movie.
function MN.Get()
    local d = EKO.GetShared and EKO:GetShared("movie")
    if type(d) ~= "table" then d = {} end
    d.history = type(d.history) == "table" and d.history or {}
    return d
end

local function copyOf(d)
    local out = {}
    for k, v in pairs(d) do out[k] = v end
    out.history = {}
    for i, h in ipairs(d.history or {}) do out.history[i] = h end
    return out
end

-- A comma list as a table of cleaned words, at most `max`.
function MN.List(s, max, wide)
    local out = {}
    for part in tostring(s or ""):gmatch("[^,;\n]+") do
        local w = clean(part, wide or 24)
        if w ~= "" then out[#out + 1] = w end
        if #out >= (max or 20) then break end
    end
    return out
end

-- This week's genre, and the one after it in the rotation (nil when the rotation does not hold it).
-- A rotation entry may pin its own date: "Christmas @ 2026-12-24 x3" (8 PM unless a time is given, x3 for three
-- nights). `list` holds the genre names alone; `raw` the entries as typed, for edits that rewrite the rotation.
function MN.Rotation(d)
    d = d or MN.Get()
    local raw = MN.List(d.rotation, 20, 48)
    local list = {}
    for i, e in ipairs(raw) do list[i] = trim(e:match("^(.-)%s*@") or e) end
    local cur = trim(d.genre):lower()
    local idx
    for i, g in ipairs(list) do if g:lower() == cur then idx = i break end end
    local nxt = idx and list[(idx % #list) + 1] or nil
    if nxt and #list < 2 then nxt = nil end
    return list, idx, nxt, raw
end

----------------------------------------------------------------------
-- Genre looks: a colour and a small icon for each genre we know, gold for the rest
----------------------------------------------------------------------
local GENRE = {
    fantasy   = { 0.66, 0.50, 0.98, "Interface\\Icons\\INV_Misc_Book_09" },
    comedy    = { 1.00, 0.82, 0.25, "Interface\\Icons\\INV_Misc_Bell_01" },
    horror    = { 0.88, 0.22, 0.22, "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
    action    = { 1.00, 0.55, 0.20, "Interface\\Icons\\Ability_DualWield" },
    adventure = { 0.35, 0.80, 0.45, "Interface\\Icons\\INV_Misc_Map_01" },
    ["sci-fi"] = { 0.30, 0.75, 1.00, "Interface\\Icons\\INV_Misc_Gear_01" },
    scifi     = { 0.30, 0.75, 1.00, "Interface\\Icons\\INV_Misc_Gear_01" },
    animation = { 0.45, 0.90, 0.85, "Interface\\Icons\\INV_Misc_Toy_07" },
    romance   = { 1.00, 0.50, 0.70, "Interface\\Icons\\INV_ValentinesCandy" },
    drama     = { 0.80, 0.62, 0.45, "Interface\\Icons\\INV_Misc_Book_11" },
    thriller  = { 0.75, 0.35, 0.85, "Interface\\Icons\\INV_Misc_Note_01" },
    mystery   = { 0.60, 0.50, 0.85, "Interface\\Icons\\INV_Misc_Note_01" },
    christmas = { 0.35, 0.85, 0.45, "Interface\\Icons\\INV_Holiday_Christmas_Present_01" },
    anime     = { 1.00, 0.45, 0.65, "Interface\\Icons\\INV_Misc_Toy_07" },
    musical   = { 0.95, 0.60, 0.95, "Interface\\Icons\\INV_Misc_Drum_01" },
    holiday   = { 0.35, 0.85, 0.45, "Interface\\Icons\\INV_Holiday_Christmas_Present_01" },
}
local DEFAULT_LOOK = { 0.93, 0.72, 0.22, "Interface\\Icons\\INV_Misc_Note_01" }

function MN.GenreLook(g)
    local k = trim(g):lower()
    -- "Sci-Fi & Fantasy" takes the look of its first word.
    return GENRE[k] or GENRE[k:match("^[%w%-]+") or ""] or DEFAULT_LOOK
end

----------------------------------------------------------------------
-- Text forms for the officer's editors
----------------------------------------------------------------------
local function stamp(at)
    return at and date("%Y-%m-%d %H:%M", at) or ""
end

local function parseStamp(s)
    local y, m, d, hh, mm = tostring(s or ""):match("(%d%d%d%d)%-(%d%d?)%-(%d%d?)%s+(%d%d?):(%d%d)")
    if not y then
        y, m, d = tostring(s or ""):match("(%d%d%d%d)%-(%d%d?)%-(%d%d?)")
        hh, mm = 20, 0
    end
    if not y then return nil end
    local ts = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(hh), min = tonumber(mm) })
    return ts
end

----------------------------------------------------------------------
-- A run of nights
----------------------------------------------------------------------
local MAX_NIGHTS = 7
local NIGHT_LEN = 4 * 3600   -- a night counts as over this long after it starts

function MN.Nights(d)
    local n = math.floor(tonumber(d and d.nights) or 1)
    if n < 1 then n = 1 end
    if n > MAX_NIGHTS then n = MAX_NIGHTS end
    return n
end

-- Whether a run shows a different movie each night (`multi`, the Christmas nights) or one movie on every night
-- (the usual two-night genres).
function MN.Multi(d)
    return MN.Nights(d) > 1 and d.multi and true or false
end

-- The movies of a run, in night order ("Elf; Home Alone; Die Hard"). One movie for the whole run keeps the text as
-- one title, so a title with a ";" in it is never split.
function MN.Movies(d)
    local m = trim(d and d.movie)
    if not MN.Multi(d) then return m ~= "" and { m } or {} end
    local out = {}
    for part in m:gmatch("[^;]+") do
        local t = trim(part)
        if t ~= "" then out[#out + 1] = t end
    end
    return out
end

-- The movie on night i.
function MN.MovieFor(d, i)
    local list = MN.Movies(d)
    if MN.Multi(d) then return list[i] end
    return list[1]
end

-- The start of night i (1 is `at`): the same clock time, i - 1 days on.
function MN.NightAt(d, i)
    if not (d and d.at) then return nil end
    if (i or 1) <= 1 then return d.at end
    local t = date("*t", d.at)
    t.day = t.day + (i - 1)
    return time(t)
end

-- The night that is on now or comes next (the last one once all have passed).
function MN.NightIndex(d, at)
    local n = MN.Nights(d)
    if n <= 1 or not (d and d.at) then return 1 end
    local t = at or now()
    for i = 1, n do
        if t < MN.NightAt(d, i) + NIGHT_LEN then return i end
    end
    return n
end

-- The record as one night: `movie` and `at` are that night's, with `night` and `nights` to say where it sits.
function MN.View(d, at)
    d = d or MN.Get()
    if d._view then return d end
    local n = MN.Nights(d)
    if n <= 1 then return d end
    local v = {}
    for k, val in pairs(d) do v[k] = val end
    local i = MN.NightIndex(d, at)
    v.movies = MN.Movies(d)
    v.movie = MN.MovieFor(d, i) or ""
    v.at = MN.NightAt(d, i)
    v.night, v.nights, v._view, v.firstAt = i, n, true, d.at
    return v
end

-- A rotation entry: its genre, its pinned start (nil when it has none), nights (nil when not given), and whether each
-- night has its own movie ("Christmas @ 2026-12-24 x3 different"; without "different" one movie plays every night).
function MN.ParsePlan(e)
    e = trim(e)
    local g, rest = e:match("^(.-)%s*@%s*(.+)$")
    if not g then return e, nil, nil end
    local n = tonumber(rest:match("[xX]%s*(%d+)"))
    return trim(g), parseStamp(rest), n and math.max(1, math.min(MAX_NIGHTS, n)) or nil, rest:lower():find("diff", 1, true) and true or nil
end

-- The coming genres in rotation order, from this week's: { genre, at, nights, current }. This week's date is the
-- one set in Edit movie night; a later genre uses its pinned date, or a week after the one before it.
function MN.Upcoming(d, count)
    d = d or MN.Get()
    local names, idx, _, raw = MN.Rotation(d)
    local out = {}
    if #names == 0 then return out end
    local start = idx or 1
    local prevAt
    for k = 0, math.min(count or #names, #names) - 1 do
        local j = ((start - 1 + k) % #names) + 1
        local _, pat, pn, pm = MN.ParsePlan(raw[j])
        local at, n, multi
        if k == 0 and idx then
            at = d.firstAt or d.at or pat
            n = (d.firstAt or d.at) and MN.Nights(d) or (pn or 1)
            multi = (d.firstAt or d.at) and d.multi or pm
        elseif pat and (not prevAt or pat > prevAt) then
            at, n, multi = pat, pn or 1, pm
        else
            at, n, multi = prevAt and (prevAt + 7 * DAY) or nil, pn or 1, pm
        end
        out[#out + 1] = { genre = names[j], at = at, nights = n, multi = multi, current = (k == 0 and idx) and true or nil }
        prevAt = at
    end
    return out
end

-- "Dec 24", or "Dec 24-26" for a run of nights ("Dec 31-Jan 2" across a month).
function MN.DateSpan(at, n)
    if not at then return "\226\128\148" end
    local function md(t) return GuildOS:LocalDate("%b", t) .. " " .. (tonumber(GuildOS:LocalDate("%d", t)) or "") end
    local first = md(at)
    if not n or n <= 1 then return first end
    local last = MN.NightAt({ at = at }, n)
    if GuildOS:LocalDate("%b", last) == GuildOS:LocalDate("%b", at) then
        return first .. "\226\128\147" .. (tonumber(GuildOS:LocalDate("%d", last)) or "")
    end
    return first .. "\226\128\147" .. md(last)
end

-- "Night 2 of 3", or nil for a single night.
function MN.NightLabel(v)
    v = MN.View(v)
    if not v.night then return nil end
    return string.format("Night %d of %d", v.night, v.nights)
end

function MN.EditText()
    local d = MN.Get()
    return table.concat({
        "Genre: " .. (d.genre or ""),
        "Movie: " .. (d.movie or ""),
        "Starts: " .. stamp(d.at),
        "Nights: " .. tostring(MN.Nights(d)) .. (MN.Multi(d) and " different" or ""),
        "Submissions open: " .. (d.subs or ""),
        "Rotation: " .. (d.rotation or ""),
    }, "\n")
end

function MN.ParseEdit(text)
    local f = {}
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local k, v = line:match("^%s*([%a ]-)%s*:%s*(.-)%s*$")
        if k then f[k:lower()] = v end
    end
    local nights = math.floor(tonumber((tostring(f.nights or ""):match("%d+"))) or 1)
    nights = math.max(1, math.min(MAX_NIGHTS, nights))
    local multi = nights > 1 and tostring(f.nights or ""):lower():find("diff", 1, true) and true or nil
    local movie
    if multi then
        local list = {}
        for part in tostring(f.movie or ""):gmatch("[^;]+") do
            local t = clean(part, 60)
            if t ~= "" and #list < nights then list[#list + 1] = t end
        end
        movie = table.concat(list, "; ")
    else
        movie = clean(f.movie, 60)
    end
    return {
        genre = clean(f.genre, 24),
        movie = movie,
        nights = nights,
        multi = multi,
        at = parseStamp(f.starts),
        subs = table.concat(MN.List(f["submissions open"], 8), ", "),
        rotation = table.concat(MN.List(f.rotation, 20, 48), ", "),
    }
end

-- Each field carries the time it was last changed (d.fr[field]). A client that saves from an old copy only stamps
-- the fields it really changed, and every other client keeps its own newer fields (see MN.Merge), so one stale
-- copy can't wipe the date, the submissions or the running vote any more (1.52.8).
local function same(a, b, depth)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or (depth or 0) > 4 then return false end
    for k, v in pairs(a) do if not same(v, b[k], (depth or 0) + 1) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
MN.Same = same

function MN.Save(mut)
    local before = copyOf(MN.Get())
    local d = copyOf(before)
    mut(d)
    local t = now()
    local fr = {}
    for k, v in pairs(type(before.fr) == "table" and before.fr or {}) do fr[k] = v end
    local keys = {}
    for k in pairs(before) do keys[k] = true end
    for k in pairs(d) do keys[k] = true end
    for k in pairs(keys) do
        if k ~= "fr" and not same(before[k], d[k]) then fr[k] = t end
    end
    d.fr = fr
    return EKO:SetShared("movie", d, "NORMAL")
end

-- Fields an older OutlawOS can't be trusted to send (it doesn't know them, or saves them from an old copy).
local KEEP_FROM_OLD = { cands = true, votePoll = true, at = true, nights = true, multi = true, rotation = true,
    subs = true, genre = true, movie = true, history = true, prev = true }

local FIELD_NAME = { cands = "submissions", votePoll = "vote", at = "date", nights = "nights", rotation = "rotation",
    subs = "genres open", genre = "genre", movie = "movie", history = "watched list", prev = "last movie" }

-- A movie record from another officer, merged field by field with the one held here: the newer change wins.
function MN.Merge(mine, theirs, by)
    if type(mine) ~= "table" then return theirs end
    if type(theirs) ~= "table" then return mine end
    local mf = type(mine.fr) == "table" and mine.fr or nil
    local tf = type(theirs.fr) == "table" and theirs.fr or nil
    if not mf then return theirs end
    local out, fr, kept = {}, {}, {}
    local keys = {}
    for k in pairs(mine) do keys[k] = true end
    for k in pairs(theirs) do keys[k] = true end
    keys.fr = nil
    for k in pairs(keys) do
        local a, b = mf[k] or 0, tf and tf[k] or 0
        local takeMine
        if tf then
            takeMine = a > b
        else
            -- an older OutlawOS: it may add what's missing here, but not change or clear what's here
            takeMine = KEEP_FROM_OLD[k] and mine[k] ~= nil and a > 0
        end
        if takeMine then
            out[k] = mine[k]; fr[k] = mf[k]
            if not same(mine[k], theirs[k]) then kept[#kept + 1] = FIELD_NAME[k] or tostring(k) end
        else
            out[k] = theirs[k]; fr[k] = (tf and tf[k]) or mf[k]
        end
    end
    out.fr = fr
    if #kept > 0 and by and GuildOS:IsOfficer() then
        local who = tostring(by):match("^([^-]+)") or tostring(by)
        local key = who .. "|" .. table.concat(kept, ",")
        MN._warned = MN._warned or {}
        if not MN._warned[key] then
            MN._warned[key] = true
            GuildOS:Print("Movie Night: " .. who .. "'s OutlawOS sent an older copy of Movie Night; the newer "
                .. table.concat(kept, ", ") .. " stayed." .. (tf and "" or " Ask them to update OutlawOS."))
        end
    end
    return out
end
EKO.SharedMerge = EKO.SharedMerge or {}
EKO.SharedMerge.movie = function(mine, theirs, by) return MN.Merge(mine, theirs, by) end

function MN.HistoryText()
    local lines = {}
    for _, h in ipairs(MN.Get().history) do
        lines[#lines + 1] = string.format("%s | %s | %s | %s", date("%Y-%m-%d", h.at or 0), h.genre or "", h.movie or "",
            table.concat(h.who or {}, ", "))
    end
    return table.concat(lines, "\n")
end

-- The editor keeps each movie's rating poll: the text has no place for it, so it is carried over by date and movie.
function MN.ParseHistory(text, old)
    local out = {}
    local keep, keepSeen = {}, {}
    for _, h in ipairs(old or {}) do
        local k = date("%Y-%m-%d", h.at or 0) .. "|" .. tostring(h.movie):lower()
        if h.rate then keep[k] = h.rate end
        if h.seen then keepSeen[k] = h.seen end
    end
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local a, b, c, d = line:match("^%s*([^|]*)|([^|]*)|([^|]*)|?(.*)$")
        local at = a and parseStamp(trim(a))
        if at and trim(c) ~= "" then
            local who = {}
            for _, n in ipairs(MN.List(d, 60)) do who[#who + 1] = short(n) end
            local movie = clean(c, 60)
            out[#out + 1] = { movie = movie, genre = clean(b, 24), at = at, who = who,
                rate = keep[date("%Y-%m-%d", at) .. "|" .. movie:lower()],
                seen = keepSeen[date("%Y-%m-%d", at) .. "|" .. movie:lower()] }
        end
        if #out >= 80 then break end
    end
    table.sort(out, function(x, y) return x.at > y.at end)
    return out
end

-- The movies submitted for each genre: "Comedy: Superbad, Airplane" a line.
function MN.ParseCands(text)
    local lines, seen = {}, {}
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local g, rest = line:match("^%s*([^:]+):%s*(.-)%s*$")
        g = g and clean(g, 24)
        if g and g ~= "" and not seen[g:lower()] and #lines < 10 then
            local movies = MN.List(rest, 12, 60)
            if #movies > 0 then
                seen[g:lower()] = true
                lines[#lines + 1] = g .. ": " .. table.concat(movies, ", ")
            end
        end
    end
    return table.concat(lines, "\n")
end

-- { ["comedy"] = { genre = "Comedy", movies = { ... } } }
function MN.Cands(d)
    d = d or MN.Get()
    local out = {}
    for line in (tostring(d.cands or "") .. "\n"):gmatch("([^\n]*)\n") do
        local g, rest = line:match("^%s*([^:]+):%s*(.-)%s*$")
        if g and trim(g) ~= "" then
            out[trim(g):lower()] = { genre = trim(g), movies = MN.List(rest, 12, 60) }
        end
    end
    return out
end

----------------------------------------------------------------------
-- Who said Going to this night's calendar event, and the Movie Buff seal
----------------------------------------------------------------------
local function goingNames(around, win)
    local cal = GuildOS.Calendar
    local names, seen = {}, {}
    if not (cal and cal.GetEvents) then return names end
    for _, e in pairs(cal:GetEvents() or {}) do
        if type(e) == "table" and not e.canceled and tostring(e.title or ""):lower():find("movie night", 1, true)
            and math.abs((e.when or 0) - around) < (win or 36 * 3600) then
            for _, r in pairs(e.rsvps or {}) do
                local n = r.status == "yes" and short(r.name)
                if n and not seen[n] and #names < 60 then seen[n] = true; names[#names + 1] = n end
            end
        end
    end
    table.sort(names)
    return names
end

-- The calendar event for the coming movie night: its id and the event, nil when there is none.
function MN.FindEvent(d)
    d = MN.View(d or MN.Get())
    local win = d.night and 10 * 3600 or 36 * 3600   -- nights a day apart each have their own event
    local cal = GuildOS.Calendar
    if not (cal and cal.GetEvents) then return nil end
    local best, bestId, bestGap
    for id, e in pairs(cal:GetEvents() or {}) do
        if type(e) == "table" and not e.canceled and tostring(e.title or ""):lower():find("movie night", 1, true) then
            local gap
            if d.at then gap = math.abs((e.when or 0) - d.at) else gap = (e.when or 0) - now() end
            local fits = d.at and gap < win or (not d.at and gap > -3 * 3600)
            if fits and (not bestGap or gap < bestGap) then best, bestId, bestGap = e, id, gap end
        end
    end
    return bestId, best
end

-- Going and Tentative names for an event, sorted.
function MN.Answers(e)
    local yes, maybe = {}, {}
    for _, r in pairs(e and e.rsvps or {}) do
        local n = short(r.name)
        if n then
            if r.status == "yes" then yes[#yes + 1] = n elseif r.status == "tentative" then maybe[#maybe + 1] = n end
        end
    end
    table.sort(yes); table.sort(maybe)
    return yes, maybe
end

-- How many movie nights the member was down as Going.
function EKO:MovieNights(name)
    local key, n = tostring(short(name) or ""):lower(), 0
    if key == "" then return 0 end
    for _, h in ipairs(MN.Get().history) do
        local hit = false
        for _, w in ipairs(h.who or {}) do
            if tostring(w):lower() == key then hit = true break end
        end
        if not hit and MN.Attended then
            local _, set = MN.Attended(h)
            hit = set[key] and true or false
        end
        if hit then n = n + 1 end
    end
    return n
end
MN.BUFF_NIGHTS = BUFF_NIGHTS

----------------------------------------------------------------------
-- Countdown, vote and rating helpers
----------------------------------------------------------------------
-- "3d 4h", "5h 12m", "12m"
local function span(secs)
    secs = math.max(0, secs)
    local dd, hh, mm = math.floor(secs / DAY), math.floor(secs % DAY / 3600), math.floor(secs % 3600 / 60)
    if dd >= 1 then return string.format("%dd %dh", dd, hh) end
    if hh >= 1 then return string.format("%dh %dm", hh, mm) end
    return string.format("%dm", math.max(1, mm))
end
MN.Span = span

-- Text and state for the banner: "soon" (days away), "today" (later today), "live" (running now), "past".
function MN.Countdown(d, at)
    d = MN.View(d or MN.Get(), at)
    if not d.at then return nil, nil end
    local t = at or now()
    local delta = d.at - t
    if delta < -3 * 3600 then return "That night has passed. Waiting for the next date.", "past" end
    if delta <= 0 then return "Movie Night is on now", "live" end
    if date("%Y%m%d", d.at) == date("%Y%m%d", t) then return "Tonight, starts in " .. span(delta), "today" end
    return "Starts in " .. span(delta), "soon"
end

local function pollById(id)
    local P = GuildOS.Polls
    if not (P and id and P.GetList) then return nil end
    return P:GetList()[id]
end

-- The open vote poll, nil when none is running.
function MN.VotePoll(d)
    d = d or MN.Get()
    local p = pollById(d.votePoll)
    if p and not GuildOS.Polls:IsClosed(p) then return p end
    return nil
end

-- Votes for each option of a poll: counts, total, and the leading option (the first on a tie).
function MN.Tally(p)
    local counts, total = {}, 0
    for _, opt in pairs(p and p.votes or {}) do
        counts[opt] = (counts[opt] or 0) + 1
        total = total + 1
    end
    local best, bestN
    for i = 1, #(p and p.options or {}) do
        local n = counts[i] or 0
        if n > 0 and (not bestN or n > bestN) then best, bestN = i, n end
    end
    return counts, total, best
end

-- The options in vote order, most votes first, a tie in the poll's own order; only options with a vote.
function MN.Ranked(p)
    local counts = MN.Tally(p)
    local order = {}
    for i = 1, #(p and p.options or {}) do
        if (counts[i] or 0) > 0 then order[#order + 1] = i end
    end
    table.sort(order, function(a, b)
        if (counts[a] or 0) ~= (counts[b] or 0) then return (counts[a] or 0) > (counts[b] or 0) end
        return a < b
    end)
    return order, counts
end

-- Average rating (1 to 5) of a watched movie and how many rated it.
function MN.RateAvg(h)
    local p = pollById(h and h.rate)
    if not p then return nil, 0 end
    local sum, n = 0, 0
    for _, opt in pairs(p.votes or {}) do
        if type(opt) == "number" then sum = sum + opt; n = n + 1 end
    end
    if n == 0 then return nil, 0 end
    return sum / n, n
end

-- Makes a Guild Poll and hands back its id (Polls:Create does not return it).
-- The Outlaw look for Edit movie night (the Edit Movie Night mockup): the navy frame and close of the other Outlaw
-- boxes, the popcorn art, and for each of Genre, Movie, Starts, Submissions open and Rotation a gold medal, a framed
-- box and a line of what it is for. It reads and writes the same six fields as the plain box (MN.EditText and
-- MN.ParseEdit), so nothing else about the record changes. Save hands the same text to `onSave`.
local MOVIE_FIELDS = {
    { key = "genre",    label = "Genre:",            hint = "This week's genre. Used for the banner, vote and icons." },
    { key = "movie",    label = "Movie:",            hint = "The winning movie. Leave empty until the vote is done. Different movies a night: Elf; Home Alone" },
    { key = "starts",   label = "Starts:",           hint = "Date and time (YYYY-MM-DD HH:MM). Uses 8 PM if time is omitted." },
    { key = "nights",   label = "Nights:",           hint = "Nights in a row at the same time (1 to 7), one movie on each. \"3 different\": a movie a night, top 3 in the vote." },
    { key = "submissions open", label = "Submissions open:", hint = "Genres people can submit movies for. Separate with commas." },
    { key = "rotation", label = "Rotation:",         hint = "Genre order. Pin a date: Christmas @ 2026-12-24 x3 (8 PM, 3 nights)." },
}

function MN.EditorArt(text, onSave)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }
    local f = MN._editArt
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(fs, size, "", kind)
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function edgeBox(frame, a)
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
    end
    local function btn(par, label, w, h, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, 21, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        return b
    end
    -- The medal beside each field: a ready-made ring with its picture, or the empty ring with a glyph in it.
    local function medal(par, kind)
        local m = CreateFrame("Frame", nil, par); m:SetSize(54, 54)
        local function tex(name, size, layer)
            local t = m:CreateTexture(nil, "ARTWORK", nil, layer or 0); t:SetTexture(Art.Tex(name)); t:SetSize(size, size); t:SetPoint("CENTER")
            return t
        end
        if kind == "movie" then tex("ev_medal_reel", 54)
        elseif kind == "subs" then tex("ev_medal_group", 54)
        else
            tex("medal_events", 54)
            if kind == "genre" then tex("mv_star", 24, 1)
            elseif kind == "starts" then tex("ev_header_cal", 28, 1)
            else tex("ev_repeat", 28, 1) end
        end
        return m
    end
    local MEDALS = { genre = "genre", movie = "movie", starts = "starts", nights = "starts", ["submissions open"] = "subs", rotation = "rot" }

    if not f then
        f = CreateFrame("Frame", "OutlawOSMovieEditor", UIParent)
        f:SetSize(800, 730); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1); solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local pop = f:CreateTexture(nil, "OVERLAY", nil, 5); pop:SetTexture(Art.Tex("mv_popcorn")); pop:SetSize(50, 100); pop:SetPoint("TOPLEFT", 24, -10)
        local title = T(f, 34, GOLD, "capsBold", "CENTER"); title:SetPoint("TOP", 30, -30); title:SetText("EDIT MOVIE NIGHT")
        local sub = T(f, 17, CREAM, "italic"); sub:SetPoint("TOPLEFT", 112, -86); sub:SetWidth(640); sub:SetWordWrap(true); sub:SetJustifyV("TOP")
        sub:SetText("Set this week's movie night details. Changes are shared with Outlaws.")
        local x = CreateFrame("Button", nil, f); x:SetSize(38, 38); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)
        local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.45); rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", 26, -120); rule:SetPoint("TOPRIGHT", -26, -120)

        f.box = {}
        for i, fld in ipairs(MOVIE_FIELDS) do
            local top = -136 - (i - 1) * 80
            local m = medal(f, MEDALS[fld.key]); m:SetPoint("TOPLEFT", 28, top - 2)
            local lb = T(f, 22, GOLD, "serifBold"); lb:SetPoint("TOPLEFT", 92, top - 6); lb:SetWidth(150); lb:SetWordWrap(true); lb:SetJustifyV("TOP")
            lb:SetText(fld.label)
            local box = CreateFrame("Frame", nil, f); box:SetPoint("TOPLEFT", 250, top); box:SetSize(512, 40); edgeBox(box)
            local ed = CreateFrame("EditBox", nil, box); ed:SetAutoFocus(false); ed:SetMaxLetters((fld.key == "movie" or fld.key == "rotation") and 400 or 200)
            ed:SetPoint("TOPLEFT", 12, 0); ed:SetPoint("BOTTOMRIGHT", fld.key == "starts" and -52 or -12, 0)
            Art.SetSerif(ed, 20, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
            ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            box:EnableMouse(true); box:SetScript("OnMouseDown", function() ed:SetFocus() end)
            local ht = T(f, 15, CREAM, "serif"); ht:SetPoint("TOPLEFT", 252, top - 44); ht:SetWidth(510); ht:SetText(fld.hint)
            f.box[fld.key] = ed
            if fld.key == "starts" then
                -- Fills in the next 8 PM, the usual start.
                local clk = CreateFrame("Button", nil, box); clk:SetSize(36, 30); clk:SetPoint("RIGHT", -5, 0)
                local cbg = clk:CreateTexture(nil, "BACKGROUND"); cbg:SetAllPoints(); cbg:SetColorTexture(0.08, 0.12, 0.18, 1)
                local cg = T(clk, 15, GOLD, "serifBold", "CENTER"); cg:SetPoint("CENTER"); cg:SetText("8 PM")
                local chl = clk:CreateTexture(nil, "HIGHLIGHT"); chl:SetAllPoints(); chl:SetColorTexture(1, 0.9, 0.6, 0.15)
                clk:SetScript("OnClick", function()
                    local t = time()
                    local d = date("*t", t); d.hour, d.min, d.sec = 20, 0, 0
                    local at = time(d)
                    if at <= t then at = at + 86400 end
                    ed:SetText(date("%Y-%m-%d %H:%M", at))
                end)
                clk:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText("Next 8 PM", 1, 0.82, 0.3)
                    GameTooltip:AddLine("Fills in the next 8 PM on your clock.", 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                clk:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
        end
        -- Tab moves to the next box.
        for i, fld in ipairs(MOVIE_FIELDS) do
            local nextKey = MOVIE_FIELDS[(i % #MOVIE_FIELDS) + 1].key
            f.box[fld.key]:SetScript("OnTabPressed", function(self) self:ClearFocus(); f.box[nextKey]:SetFocus() end)
        end

        local rule2 = f:CreateTexture(nil, "ARTWORK"); rule2:SetColorTexture(0.85, 0.66, 0.30, 0.45); rule2:SetHeight(1)
        rule2:SetPoint("BOTTOMLEFT", 26, 84); rule2:SetPoint("BOTTOMRIGHT", -26, 84)
        local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("rp_info")); ic:SetSize(42, 42); ic:SetPoint("BOTTOMLEFT", 30, 22)
        local note = T(f, 16, CREAM, "serif"); note:SetPoint("LEFT", ic, "RIGHT", 12, 0); note:SetWidth(380); note:SetWordWrap(true)
        note:SetText("Saving updates only these fields. Submitted movies, ratings and other data are unchanged.")
        f.save = btn(f, "Save", 170, 46, "ld_btn_gold"); f.save:SetPoint("BOTTOMRIGHT", -212, 20)
        f.cancel = btn(f, "Cancel", 170, 46, "ld_btn_dark"); f.cancel:SetPoint("BOTTOMRIGHT", -28, 20)
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSMovieEditor") end
        MN._editArt = f
    end

    -- Fill the boxes from the record's text form.
    local vals = {}
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local k, v = line:match("^%s*([%a ]-)%s*:%s*(.-)%s*$")
        if k then vals[k:lower()] = v end
    end
    for _, fld in ipairs(MOVIE_FIELDS) do f.box[fld.key]:SetText(vals[fld.key] or ""); f.box[fld.key]:SetCursorPosition(0) end
    f.save:SetScript("OnClick", function()
        local function one(v) return (strtrim((((v or ""):gsub("[\r\n]", " "))))) end
        local out = {}
        for _, fld in ipairs(MOVIE_FIELDS) do
            local key = fld.key:gsub("^%l", string.upper)
            out[#out + 1] = key .. ": " .. one(f.box[fld.key]:GetText())
        end
        onSave(table.concat(out, "\n"))
        f:Hide()
    end)
    f:Show(); f:Raise()
    f.box.genre:SetFocus()
    return f
end

-- The Outlaw look for Edit submissions (the Movies Submitted mockup): the navy frame, popcorn art and close, a framed
-- list with gold scroll arrows (the same editor box as the raffle entries), what to type shown inside it while it is
-- empty, a note on what is ignored and that Save replaces the list, and Save / Cancel. Save hands the text to `onSave`,
-- which does what the plain box did (MN.ParseCands).
function MN.CandsEditorArt(text, onSave)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD, DIM = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }, { 0.62, 0.58, 0.48 }
    local f = MN._candsArt
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(fs, size, "", kind)
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function edgeBox(frame, a)
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
    end
    local function btn(par, label, w, h, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, 21, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        return b
    end
    local LINE, BOXH, THUMBH = 23, 378, 26
    local TRACKH = BOXH - 76
    if not f then
        f = CreateFrame("Frame", "OutlawOSMovieCandsEditor", UIParent)
        f:SetSize(800, 640); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1); solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local pop = f:CreateTexture(nil, "OVERLAY", nil, 5); pop:SetTexture(Art.Tex("mv_popcorn")); pop:SetSize(50, 100); pop:SetPoint("TOPLEFT", 24, -10)
        local title = T(f, 34, GOLD, "capsBold", "CENTER"); title:SetPoint("TOP", 30, -30); title:SetText("MOVIES SUBMITTED")
        local sub = T(f, 18, CREAM, "italic"); sub:SetPoint("TOPLEFT", 112, -84); sub:SetWidth(640); sub:SetWordWrap(true); sub:SetJustifyV("TOP")
        sub:SetText("Enter the movies people have submitted for each genre. This list will be used for the next vote.")
        local x = CreateFrame("Button", nil, f); x:SetSize(38, 38); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)
        local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.45); rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", 26, -122); rule:SetPoint("TOPRIGHT", -26, -122)

        -- The list.
        local box = CreateFrame("Frame", nil, f); box:SetPoint("TOPLEFT", 26, -136); box:SetSize(748, BOXH); edgeBox(box)
        local sf = CreateFrame("ScrollFrame", nil, box); sf:SetPoint("TOPLEFT", 12, -10); sf:SetPoint("BOTTOMRIGHT", -46, 10)
        local ch = CreateFrame("Frame", nil, sf); ch:SetSize(690, BOXH - 20); sf:SetScrollChild(ch)
        local ed = CreateFrame("EditBox", nil, ch); ed:SetMultiLine(true); ed:SetAutoFocus(false); ed:SetPoint("TOPLEFT", 4, 0); ed:SetWidth(680)
        Art.SetSerif(ed, 19, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); if ed.SetSpacing then ed:SetSpacing(LINE - 19) end
        ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:EnableMouse(true); box:SetScript("OnMouseDown", function() ed:SetFocus() end)
        -- What to type, shown while the box is empty.
        local ph1 = T(box, 19, CREAM, "serif"); ph1:SetPoint("TOPLEFT", 20, -12); ph1:SetWidth(670); ph1:SetWordWrap(true); ph1:SetJustifyV("TOP")
        ph1:SetText("One genre per line, then a colon and the movies, separated by commas.\nExample:  Comedy: Superbad, Airplane, Step Brothers")
        local ph2 = T(box, 18, DIM, "serif"); ph2:SetPoint("TOPLEFT", 20, -70); ph2:SetWidth(670)
        ph2:SetText("Up to 10 genres, with 12 movies per genre. Names are trimmed to 60 characters.")
        local track = box:CreateTexture(nil, "ARTWORK"); track:SetColorTexture(0.10, 0.14, 0.20, 0.9); track:SetWidth(18)
        track:SetPoint("TOPRIGHT", -12, -40); track:SetPoint("BOTTOMRIGHT", -12, 40)
        local thumb = box:CreateTexture(nil, "OVERLAY"); thumb:SetColorTexture(0.42, 0.44, 0.48, 1); thumb:SetSize(18, THUMBH)
        local function moveThumb()
            local max = math.max(0, ch:GetHeight() - (BOXH - 20))
            if max <= 0 then thumb:Hide() return end
            local off = (TRACKH - THUMBH) * (sf:GetVerticalScroll() / max)
            thumb:ClearAllPoints(); thumb:SetPoint("TOPRIGHT", box, "TOPRIGHT", -12, -(40 + off)); thumb:Show()
        end
        local function scrollBy(d)
            local max = math.max(0, ch:GetHeight() - (BOXH - 20))
            sf:SetVerticalScroll(math.min(max, math.max(0, sf:GetVerticalScroll() + d)))
            moveThumb()
        end
        sf:EnableMouseWheel(true); sf:SetScript("OnMouseWheel", function(_, d) scrollBy(-d * LINE * 2) end)
        for i, dir in ipairs({ -1, 1 }) do
            local a = CreateFrame("Button", nil, box); a:SetSize(28, 28)
            if i == 1 then a:SetPoint("TOPRIGHT", -7, -7) else a:SetPoint("BOTTOMRIGHT", -7, 7) end
            local t = a:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture(Art.Tex("rp_arrow"))
            if dir > 0 then t:SetTexCoord(0, 1, 1, 0) end
            local h = a:CreateTexture(nil, "HIGHLIGHT"); h:SetAllPoints(); h:SetColorTexture(1, 0.9, 0.6, 0.15)
            a:SetScript("OnClick", function() scrollBy(dir * LINE * 3) end)
        end
        ed:SetScript("OnCursorChanged", function(_, _, y, _, h)
            y = -(y or 0); h = h or LINE
            local top, vis = sf:GetVerticalScroll(), BOXH - 20
            if y < top then sf:SetVerticalScroll(y) elseif y + h > top + vis then sf:SetVerticalScroll(y + h - vis) end
            moveThumb()
        end)
        local function fit()
            local t = ed:GetText() or ""
            local n = 1
            for _ in t:gmatch("\n") do n = n + 1 end
            local h = math.max(BOXH - 20, n * LINE + 8)
            ch:SetHeight(h); ed:SetHeight(h)
            ph1:SetShown(t == ""); ph2:SetShown(t == "")
            moveThumb()
        end
        ed:SetScript("OnTextChanged", fit)
        f.ed, f.sf, f.fit, f.moveThumb = ed, sf, fit, moveThumb

        local rule2 = f:CreateTexture(nil, "ARTWORK"); rule2:SetColorTexture(0.85, 0.66, 0.30, 0.45); rule2:SetHeight(1)
        rule2:SetPoint("BOTTOMLEFT", 26, 92); rule2:SetPoint("BOTTOMRIGHT", -26, 92)
        local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("rp_info")); ic:SetSize(42, 42); ic:SetPoint("BOTTOMLEFT", 30, 24)
        local note = T(f, 16, CREAM, "serif"); note:SetPoint("LEFT", ic, "RIGHT", 12, 0); note:SetWidth(400); note:SetWordWrap(true)
        note:SetText("A genre with no movies, or a line without a colon, will be ignored.\nSaving replaces the entire submissions list.")
        f.save = btn(f, "Save", 170, 46, "ld_btn_gold"); f.save:SetPoint("BOTTOMRIGHT", -212, 22)
        f.cancel = btn(f, "Cancel", 170, 46, "ld_btn_dark"); f.cancel:SetPoint("BOTTOMRIGHT", -28, 22)
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSMovieCandsEditor") end
        MN._candsArt = f
    end

    f.ed:SetText(text or "")
    f.fit()
    f.ed:SetCursorPosition(0)
    f.sf:SetVerticalScroll(0); f.moveThumb()
    f.save:SetScript("OnClick", function()
        onSave(f.ed:GetText() or "")
        f:Hide()
    end)
    f:Show(); f:Raise()
    return f
end

-- The Outlaw look for Edit movie list (the Movies Watched mockup): the navy frame, film-reel medal and close, the list in
-- a framed editor with gold scroll arrows, a "How this works" panel (Mark watched adds lines by itself; Save replaces
-- the list, sorts it newest first and keeps 80), and Save / Cancel. Save hands the text to `onSave`
-- (MN.ParseHistory), as the plain box did.
function MN.WatchedEditorArt(text, onSave)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }
    local f = MN._watchedArt
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(fs, size, "", kind)
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function edgeBox(frame, a)
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
    end
    local function btn(par, label, w, h, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, 21, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        return b
    end
    local LINE, BOXH, THUMBH = 23, 270, 26
    local TRACKH = BOXH - 76
    if not f then
        f = CreateFrame("Frame", "OutlawOSMovieWatchedEditor", UIParent)
        f:SetSize(820, 510); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1); solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local reel = f:CreateTexture(nil, "OVERLAY", nil, 5); reel:SetTexture(Art.Tex("ev_medal_reel")); reel:SetSize(78, 78); reel:SetPoint("TOPLEFT", 22, -16)
        local title = T(f, 36, GOLD, "serifBold"); title:SetPoint("TOPLEFT", 118, -20); title:SetText("Movies Watched")
        local sub = T(f, 17, CREAM, "serif"); sub:SetPoint("TOPLEFT", 120, -66); sub:SetWidth(650); sub:SetWordWrap(true); sub:SetJustifyV("TOP")
        sub:SetText("One movie per line: date | genre | movie | who was Going (comma list). Newest first. Delete a line to remove it.")
        local x = CreateFrame("Button", nil, f); x:SetSize(38, 38); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)
        local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.45); rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", 26, -112); rule:SetPoint("TOPRIGHT", -26, -112)

        local box = CreateFrame("Frame", nil, f); box:SetPoint("TOPLEFT", 26, -126); box:SetSize(768, BOXH); edgeBox(box)
        local sf = CreateFrame("ScrollFrame", nil, box); sf:SetPoint("TOPLEFT", 12, -10); sf:SetPoint("BOTTOMRIGHT", -46, 10)
        local ch = CreateFrame("Frame", nil, sf); ch:SetSize(710, BOXH - 20); sf:SetScrollChild(ch)
        local ed = CreateFrame("EditBox", nil, ch); ed:SetMultiLine(true); ed:SetAutoFocus(false); ed:SetPoint("TOPLEFT", 4, 0); ed:SetWidth(700)
        Art.SetSerif(ed, 19, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); if ed.SetSpacing then ed:SetSpacing(LINE - 19) end
        ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:EnableMouse(true); box:SetScript("OnMouseDown", function() ed:SetFocus() end)
        local track = box:CreateTexture(nil, "ARTWORK"); track:SetColorTexture(0.10, 0.14, 0.20, 0.9); track:SetWidth(18)
        track:SetPoint("TOPRIGHT", -12, -40); track:SetPoint("BOTTOMRIGHT", -12, 40)
        local thumb = box:CreateTexture(nil, "OVERLAY"); thumb:SetColorTexture(0.42, 0.44, 0.48, 1); thumb:SetSize(18, THUMBH)
        local function moveThumb()
            local max = math.max(0, ch:GetHeight() - (BOXH - 20))
            if max <= 0 then thumb:Hide() return end
            local off = (TRACKH - THUMBH) * (sf:GetVerticalScroll() / max)
            thumb:ClearAllPoints(); thumb:SetPoint("TOPRIGHT", box, "TOPRIGHT", -12, -(40 + off)); thumb:Show()
        end
        local function scrollBy(d)
            local max = math.max(0, ch:GetHeight() - (BOXH - 20))
            sf:SetVerticalScroll(math.min(max, math.max(0, sf:GetVerticalScroll() + d)))
            moveThumb()
        end
        sf:EnableMouseWheel(true); sf:SetScript("OnMouseWheel", function(_, d) scrollBy(-d * LINE * 2) end)
        for i, dir in ipairs({ -1, 1 }) do
            local a = CreateFrame("Button", nil, box); a:SetSize(28, 28)
            if i == 1 then a:SetPoint("TOPRIGHT", -7, -7) else a:SetPoint("BOTTOMRIGHT", -7, 7) end
            local t = a:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture(Art.Tex("rp_arrow"))
            if dir > 0 then t:SetTexCoord(0, 1, 1, 0) end
            local h = a:CreateTexture(nil, "HIGHLIGHT"); h:SetAllPoints(); h:SetColorTexture(1, 0.9, 0.6, 0.15)
            a:SetScript("OnClick", function() scrollBy(dir * LINE * 3) end)
        end
        ed:SetScript("OnCursorChanged", function(_, _, y, _, h)
            y = -(y or 0); h = h or LINE
            local top, vis = sf:GetVerticalScroll(), BOXH - 20
            if y < top then sf:SetVerticalScroll(y) elseif y + h > top + vis then sf:SetVerticalScroll(y + h - vis) end
            moveThumb()
        end)
        local function fit()
            local t = ed:GetText() or ""
            local n = 1
            for _ in t:gmatch("\n") do n = n + 1 end
            local h = math.max(BOXH - 20, n * LINE + 8)
            ch:SetHeight(h); ed:SetHeight(h)
            moveThumb()
        end
        ed:SetScript("OnTextChanged", fit)
        f.ed, f.sf, f.fit, f.moveThumb = ed, sf, fit, moveThumb

        -- How this works.
        local nb = CreateFrame("Frame", nil, f); nb:SetPoint("BOTTOMLEFT", 26, 24); nb:SetSize(560, 86); edgeBox(nb, 0.6)
        local ic = nb:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("status_warn")); ic:SetSize(34, 34); ic:SetPoint("LEFT", 14, 0)
        local nh = T(nb, 19, GOLD, "serifBold"); nh:SetPoint("TOPLEFT", 60, -10); nh:SetText("How this works:")
        local nt = T(nb, 15, CREAM, "serif"); nt:SetPoint("TOPLEFT", 60, -34); nt:SetWidth(484); nt:SetWordWrap(true); nt:SetJustifyV("TOP")
        nt:SetText("Mark watched on the Movies page to add a line automatically. Save will replace the list, sort it newest first, and keep at most 80 entries.")
        f.save = btn(f, "Save", 100, 46, "ld_btn_gold"); f.save:SetPoint("BOTTOMRIGHT", -146, 44)
        f.cancel = btn(f, "Cancel", 100, 46, "ld_btn_dark"); f.cancel:SetPoint("BOTTOMRIGHT", -26, 44)
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSMovieWatchedEditor") end
        MN._watchedArt = f
    end

    f.ed:SetText(text or "")
    f.fit()
    f.ed:SetCursorPosition(0)
    f.sf:SetVerticalScroll(0); f.moveThumb()
    f.save:SetScript("OnClick", function()
        onSave(f.ed:GetText() or "")
        f:Hide()
    end)
    f:Show(); f:Raise()
    return f
end

local makePoll
-- A vote nobody has voted in yet starts over with every submission of the genre (12 at most). True when it did.
function MN.RestartUnvoted(loud)
    local cur = MN.Get()
    local P = GuildOS.Polls
    local p = cur.votePoll and P and P.GetList and P:GetList()[cur.votePoll]
    if not (p and not P:IsClosed(p)) then return false end
    local _, total = MN.Tally(p)
    local g = trim(cur.genre)
    local cc = MN.Cands(cur)[g:lower()]
    if total > 0 then
        if loud then GuildOS:Print("Movie Night: the vote already has votes, so its list stays as it is.") end
        return false
    end
    if not (cc and #cc.movies >= 2) then
        if loud then GuildOS:Print("Movie Night: no submissions for " .. (g ~= "" and g or "this genre") .. " to put in the vote.") end
        return false
    end
    local opts = {}
    for i = 1, math.min(12, #cc.movies) do opts[i] = cc.movies[i] end
    local nn = MN.Multi(cur) and MN.Nights(cur) or 1
    local id = makePoll("Movie Night vote: " .. g .. (nn > 1 and (" (top " .. nn .. " win, one a night)") or ""), opts, 7)
    if not id then return false end
    pcall(P.Delete, P, p.id)
    MN.Save(function(m) m.votePoll = id end)
    GuildOS:Print(string.format("Movie Night: nobody had voted yet, so the vote starts over with all %d %s movies.", #opts, g))
    return true
end

function makePoll(question, options, days)
    local P = GuildOS.Polls
    if not (P and P.Create and P.GetList) then return nil end
    local before = {}
    for id in pairs(P:GetList()) do before[id] = true end
    P:Create(question, options, { days = days })
    for id, p in pairs(P:GetList()) do
        if not before[id] and p.question == question then return id end
    end
    return nil
end

----------------------------------------------------------------------
-- Attendance, on the honor system: a two-option poll on each watched movie ("seen"). Option 1 is "I watched at
-- least half"; option 2 takes it back. Polls already let any member vote and sync it, so nothing new is sent.
----------------------------------------------------------------------
local SEEN_DAYS = 14
MN.SEEN_YES = "Yes, I watched at least half"
MN.SEEN_NO = "No, I didn't make it"

function MN.MakeSeen(movie)
    return makePoll("Did you watch " .. tostring(movie) .. " with us? (at least half, honor system)", { MN.SEEN_YES, MN.SEEN_NO }, SEEN_DAYS)
end

-- The names (short, sorted) who said they watched at least half, and the same as a lower-case set.
function MN.Attended(h)
    local p = pollById(h and h.seen)
    local names, set = {}, {}
    for key, opt in pairs(p and p.votes or {}) do
        if opt == 1 then
            local n = short(key)
            if n and not set[n:lower()] then set[n:lower()] = true; names[#names + 1] = n end
        end
    end
    table.sort(names)
    return names, set
end

-- This player's poll key, the way Polls stores a vote.
function MN.MyKey()
    local me = GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player")
    local short1 = tostring(me):match("^([^-]+)") or me
    return GuildOS.GetPlayerKey and GuildOS:GetPlayerKey(short1, GetRealmName()) or me
end

-- "yes", "no", "closed" (too late), "none" (no poll yet) or "open" for the player and a watched movie.
function MN.MyAttendance(h)
    local p = pollById(h and h.seen)
    local mine = p and p.votes and p.votes[MN.MyKey()]
    if mine == 1 then return "yes", p end
    if not p then return "none", nil end
    if GuildOS.Polls:IsClosed(p) then return "closed", p end
    if mine == 2 then return "no", p end
    return "open", p
end

-- I was there / take it back.
function MN.ToggleAttended(h)
    local state, p = MN.MyAttendance(h)
    if not p then
        GuildOS:Print("Movie Night: attendance for " .. tostring(h and h.movie) .. " isn't open yet. It opens when an officer visits the Movies tab.")
        return
    end
    if GuildOS.Polls:IsClosed(p) then
        GuildOS:Print("Movie Night: attendance for " .. tostring(h and h.movie) .. " is closed (it stays open " .. SEEN_DAYS .. " days).")
        return
    end
    GuildOS.Polls:Vote(p.id, state == "yes" and 2 or 1)
    GuildOS:Print(state == "yes" and ("Movie Night: you're off the attended list for " .. tostring(h.movie) .. ".")
        or ("Movie Night: marked as attended for " .. tostring(h.movie) .. ". Thanks for coming!"))
end

-- An officer's client gives the latest watched movie its attendance poll when it has none (movies marked watched
-- before attendance existed, or by an officer on an older OutlawOS). Once a movie, within 14 days of it.
local seenAsked = {}
function MN.EnsureSeen()
    if not GuildOS:IsOfficer() then return end
    -- not in the first two minutes after login: this client may still hold an old copy until the catch-up lands
    if GetTime and MN._loginAt and GetTime() - MN._loginAt < 120 then return end
    local d = MN.Get()
    local h = d.history[1]
    if not h or h.seen or (h.at or 0) < now() - SEEN_DAYS * DAY then return end
    local key = tostring(h.at) .. "|" .. tostring(h.movie)
    if seenAsked[key] then return end
    seenAsked[key] = true
    local id = MN.MakeSeen(h.movie)
    if not id then return end
    MN.Save(function(m)
        local top = m.history[1]
        if top and top.at == h.at and top.movie == h.movie and not top.seen then
            local copy = {}
            for k, v in pairs(top) do copy[k] = v end
            copy.seen = id
            m.history[1] = copy
        end
    end)
end

----------------------------------------------------------------------
-- Numbers about the movies watched
----------------------------------------------------------------------
function MN.Stats(d)
    d = d or MN.Get()
    local h = d.history
    if #h == 0 then return nil end
    local s = { nights = #h, goingSum = 0 }
    local genres, people = {}, {}
    for _, e in ipairs(h) do
        local n = #(e.who or {})
        s.goingSum = s.goingSum + n
        if not s.top or n > s.top.n then s.top = { n = n, movie = e.movie } end
        local g = trim(e.genre)
        if g ~= "" then genres[g] = (genres[g] or 0) + 1 end
        for _, w in ipairs(e.who or {}) do people[w] = (people[w] or 0) + 1 end
    end
    s.avgGoing = s.goingSum / s.nights
    for g, c in pairs(genres) do
        if not s.fav or c > s.fav.n or (c == s.fav.n and g < s.fav.genre) then s.fav = { genre = g, n = c } end
    end
    for w, c in pairs(people) do
        if not s.regular or c > s.regular.n or (c == s.regular.n and w < s.regular.name) then s.regular = { name = w, n = c } end
    end
    return s
end

----------------------------------------------------------------------
-- A Discord post for the week, with timestamps Discord shows in each reader's own time zone
----------------------------------------------------------------------
function MN.DiscordPost(d)
    d = d or MN.Get()
    local n = MN.Nights(d)
    if n > 1 then
        local g = trim(d.genre)
        local movies = MN.Movies(d)
        local lines = {}
        lines[#lines + 1] = string.format("**Movie Night%s: %d nights**", g ~= "" and (": " .. g) or "", n)
        if not MN.Multi(d) and movies[1] then lines[#lines + 1] = "The movie: **" .. movies[1] .. "**, shown on every night. Come to whichever suits you." end
        for i = 1, n do
            local at = MN.NightAt(d, i)
            local mv = MN.MovieFor(d, i)
            lines[#lines + 1] = string.format("Night %d: %s  ·  %s", i, mv and ("**" .. mv .. "**") or "to be picked by vote",
                at and string.format("<t:%d:F> (<t:%d:R>)", at, at) or "time to be announced")
        end
        if MN.Multi(d) and #movies < n and g ~= "" then
            lines[#lines + 1] = "The top " .. n .. " " .. g .. " movies in the vote win, one a night. Submit yours in #submit-a-movie."
        elseif #movies == 0 and g ~= "" then
            lines[#lines + 1] = "The " .. g .. " movie is being picked, and it plays on every night. Submit yours in #submit-a-movie, then vote."
        end
        lines[#lines + 1] = "Where: the Discord voice channel. Mics are off during the movie and on at intermission. Come for one night or all of them."
        local subs = trim(d.subs)
        if subs ~= "" then lines[#lines + 1] = "Submissions are open for: " .. subs .. " in #submit-a-movie." end
        lines[#lines + 1] = "Sign up in OutlawOS (Gilded Feather > Movies) or on the calendar. Rules are in #movie-night-rules."
        return table.concat(lines, "\n")
    end
    local g, m = trim(d.genre), trim(d.movie)
    local lines = {}
    lines[#lines + 1] = "**Movie Night" .. (g ~= "" and (": " .. g .. " week") or "") .. "**"
    if m ~= "" then
        lines[#lines + 1] = "This week's movie: **" .. m .. "**"
    elseif g ~= "" then
        lines[#lines + 1] = "The " .. g .. " movie is being picked. Submit yours in #submit-a-movie, then vote."
    end
    if d.at then
        lines[#lines + 1] = string.format("When: <t:%d:F> (<t:%d:R>)", d.at, d.at)
    else
        lines[#lines + 1] = "When: date and time to be announced"
    end
    lines[#lines + 1] = "Where: the Discord voice channel. Mics are off during the movie and on at intermission."
    local subs = trim(d.subs)
    if subs ~= "" then lines[#lines + 1] = "Submissions are open for: " .. subs .. " in #submit-a-movie." end
    lines[#lines + 1] = "Sign up in OutlawOS (Gilded Feather > Movies) or on the calendar. Rules are in #movie-night-rules."
    return table.concat(lines, "\n")
end

-- For Quick Tools: this week's Discord post, and one line on the week.
function EKO:MovieNightPost() return MN.DiscordPost(MN.Get()) end
function EKO:MovieNightHeadline() return MN.Headline(MN.Get()) end

----------------------------------------------------------------------
-- One line of text for the Now card and the login reminder
----------------------------------------------------------------------
function MN.Headline(d)
    d = MN.View(d or MN.Get())
    local g, m = trim(d.genre), trim(d.movie)
    local nl = d.night and (", night " .. d.night .. " of " .. d.nights) or ""
    if m ~= "" then return m .. ((g ~= "" or nl ~= "") and (" (" .. g .. nl .. ")") or "") end
    if d.night and g ~= "" and d.multi then return "Picking " .. d.nights .. " " .. g .. " movies" end
    if g ~= "" then return "Picking a " .. g .. " movie" end
    return nil
end

function MN.WhenText(d)
    d = MN.View(d or MN.Get())
    if not d.at then return nil end
    return GuildOS:LocalDate("%a %d %b, %H:%M", d.at)
end

----------------------------------------------------------------------
-- Gilded Feather > Movies
----------------------------------------------------------------------
local RULES = {
    "Mics are off in the voice channel while the movie plays. Use text chat to react.",
    "There is an intermission halfway through: mics can be on, grab a drink.",
    "Once the movie starts it is not paused until intermission, unless there is a significant reason.",
    "Submit movies in #submit-a-movie for the week's genre. Guild vote, the highest vote wins.",
    "Full rules: #movie-night-rules on Discord.",
}

-- Every submission, read-only: a genre a heading, its movies numbered under it.
function MN.ShowAllSubs()
    local f = MN._allSubs
    if not f then
        f = CreateFrame("Frame", "OutlawOSMovieSubmissions", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(460, 520); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.02, 0.04, 0.07, 0.97)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = f:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetHeight(1) else t:SetWidth(1) end
        end
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 18, -16)
        f.title:SetText("Movies submitted")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -2, -2)
        local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 18, -48); sf:SetPoint("BOTTOMRIGHT", -34, 40)
        local body = CreateFrame("Frame", nil, sf); body:SetSize(400, 10); sf:SetScrollChild(body)
        f.text = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.text:SetPoint("TOPLEFT"); f.text:SetWidth(400); f.text:SetJustifyH("LEFT"); f.text:SetSpacing(3)
        f.body = body
        f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.hint:SetPoint("BOTTOMLEFT", 18, 16)
        f.hint:SetText("Submit yours in #submit-a-movie on Discord.")
        tinsert(UISpecialFrames, "OutlawOSMovieSubmissions")
        MN._allSubs = f
    end
    local d = MN.Get()
    local cands = MN.Cands(d)
    local list = MN.Rotation(d)
    local order, used = {}, {}
    local week = trim(d.genre):lower()
    if cands[week] then order[#order + 1] = cands[week]; used[week] = true end
    for _, g in ipairs(list or {}) do
        local k = g:lower()
        if cands[k] and not used[k] then order[#order + 1] = cands[k]; used[k] = true end
    end
    local rest = {}
    for k, c in pairs(cands) do if not used[k] then rest[#rest + 1] = c end end
    table.sort(rest, function(x, y) return x.genre < y.genre end)
    for _, c in ipairs(rest) do order[#order + 1] = c end
    local out = {}
    for _, c in ipairs(order) do
        out[#out + 1] = string.format("|cffeec680%s|r  |cff9a958a(%d%s)|r", c.genre, #c.movies, c.genre:lower() == week and ", this week" or "")
        for i, m in ipairs(c.movies) do out[#out + 1] = string.format("   |cff9a958a%d.|r  %s", i, m) end
        out[#out + 1] = " "
    end
    if #out == 0 then out[1] = "No submissions typed in yet." end
    f.text:SetText(table.concat(out, "\n"))
    f.body:SetHeight((f.text:GetStringHeight() or 100) + 10)
    f:Show(); f:Raise()
end

function EKO:BuildMoviesSub(panel)
    if GuildOS.Art and GuildOS.Art.FooterBannerFor then GuildOS.Art.FooterBannerFor(panel) end
    local H = EKO.UIH
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = H.makeList(panel, "GuildOSEKOMoviesScroll", 0)
    local GOLDC, GREY = H.GOLDC, H.GREY
    local refresh
    local selGenre            -- the genre whose submissions and past movies are shown
    local countFS, countD     -- the countdown line, kept so a timer can update it without a repaint
    local confirms = {}
    local me = GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player")

    local function hex(l) return string.format("|cff%02x%02x%02x", math.floor(l[1] * 255), math.floor(l[2] * 255), math.floor(l[3] * 255)) end

    -- A button that needs a second click within six seconds.
    local function twoClick(b, label, action)
        b:SetScript("OnClick", function()
            local t = GetTime()
            if t - (confirms[label] or 0) > 6 then
                confirms[label] = t
                b.label:SetText("Click again to confirm")
                C_Timer.After(6, function() if b.label then b.label:SetText(label) end end)
                return
            end
            confirms[label] = 0
            b.label:SetText(label)
            action()
        end)
    end

    ------------------------------------------------------------------
    -- The banner: genre pill, title, countdown, time and place
    ------------------------------------------------------------------
    local function card(y, width, d)
        d = MN.View(d)
        local look = MN.GenreLook(d.genre)
        local poll = MN.VotePoll(d)
        local hasMovie = trim(d.movie) ~= ""
        local picking = trim(d.genre) ~= ""
        local on = hasMovie or picking
        local cdText, cdState = MN.Countdown(d)
        local hot = hasMovie and (cdState == "today" or cdState == "live")

        local f = CreateFrame("Frame", nil, child, "BackdropTemplate")
        f:SetHeight(on and 138 or 96)
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetPoint("TOPRIGHT", 0, -y)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        f:SetBackdropColor(on and (0.08 + look[1] * 0.10) or 0.10, on and (0.06 + look[2] * 0.06) or 0.08, on and (0.08 + look[3] * 0.10) or 0.07, 0.96)
        f:SetBackdropBorderColor(on and look[1] or 0.40, on and look[2] or 0.33, on and look[3] or 0.20, 1)

        local glow = f:CreateTexture(nil, "BACKGROUND")
        glow:SetPoint("TOPLEFT", 2, -2); glow:SetPoint("BOTTOMRIGHT", -2, 2)
        glow:SetColorTexture(look[1], look[2], look[3], hot and 0.16 or (on and 0.06 or 0.02))
        if hot then
            pcall(function()
                local ag = glow:CreateAnimationGroup()
                ag:SetLooping("BOUNCE")
                local a = ag:CreateAnimation("Alpha")
                a:SetFromAlpha(1); a:SetToAlpha(0.2); a:SetDuration(1.8); a:SetSmoothing("IN_OUT")
                ag:Play()
            end)
        end

        local bar = f:CreateTexture(nil, "ARTWORK")
        bar:SetHeight(2)
        bar:SetPoint("TOPLEFT", 8, -7); bar:SetPoint("TOPRIGHT", -8, -7)
        bar:SetColorTexture(look[1], look[2], look[3], on and 0.9 or 0.25)

        if on then
            for _, side in ipairs({ "LEFT", "RIGHT" }) do
                local ic = f:CreateTexture(nil, "ARTWORK")
                ic:SetSize(52, 52)
                ic:SetPoint(side, side == "LEFT" and 22 or -22, 0)
                ic:SetTexture(look[4])
                pcall(ic.SetTexCoord, ic, 0.07, 0.93, 0.07, 0.93)
                if not hot then ic:SetAlpha(0.85) end
            end
        end

        local function line(s, yy, size, r, g, b, font)
            local fs = UI:CreateText(f, s, size, r, g, b)
            fs:SetPoint("TOP", 0, -yy)
            fs:SetWidth(math.max(150, width - 160))
            fs:SetJustifyH("CENTER")
            fs:SetWordWrap(false)
            if font and EKO.themeOn then pcall(fs.SetFont, fs, EKO.FONT_TITLE, size, "") end
            return fs
        end

        -- The genre pill, or the plain heading with no genre.
        if picking then
            local pill = CreateFrame("Frame", nil, f, "BackdropTemplate")
            local label = (hot and cdState == "today") and ("TONIGHT  ·  " .. trim(d.genre):upper()) or ("MOVIE NIGHT  ·  " .. trim(d.genre):upper())
            if d.night then label = label .. "  ·  NIGHT " .. d.night .. " OF " .. d.nights end
            local ps = UI:CreateText(pill, label, 10, look[1], look[2], look[3])
            ps:SetPoint("CENTER")
            pill:SetSize(math.ceil((ps:GetStringWidth() or 120)) + 26, 18)
            pill:SetPoint("TOP", 0, -14)
            pill:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            pill:SetBackdropColor(look[1] * 0.25, look[2] * 0.25, look[3] * 0.25, 0.9)
            pill:SetBackdropBorderColor(look[1], look[2], look[3], 0.9)
        else
            line("MOVIE NIGHT", 14, 10, 0.93, 0.72, 0.22)
        end

        if hasMovie then
            line(trim(d.movie), 38, 24, 1, 0.86, 0.35, true)
        elseif poll then
            line("The vote is open", 38, 22, 1, 0.86, 0.35, true)
        elseif picking then
            line("Picking a " .. trim(d.genre) .. " movie", 38, 20, 1, 0.86, 0.35, true)
        else
            line("Nothing picked yet", 34, 20, 0.72, 0.62, 0.42, true)
        end

        if on then
            if cdText then
                local r, g, b = 0.85, 0.78, 0.60
                if cdState == "live" then r, g, b = 0.55, 1, 0.55 elseif cdState == "today" then r, g, b = 1, 0.84, 0.32 end
                countFS = line(cdText, 74, 14, r, g, b)
                countD = d
            else
                line("Date and time to be announced. Watch Discord.", 74, 12, 0.85, 0.78, 0.60)
            end
            local when = MN.WhenText(d)
            line(when and (when .. "  ·  in Discord, voice channel. Mics off, on at intermission.") or "In Discord, voice channel. Mics off, on at intermission.", 96, 11, 0.85, 0.78, 0.60)
            local subs = trim(d.subs)
            if subs ~= "" then
                line("Submissions are open for: " .. subs .. "  ·  #submit-a-movie on Discord", 114, 10, 0.55, 0.85, 0.45)
            end
        else
            line("Genres are announced here. Submit your picks in #submit-a-movie on Discord.", 62, 11, 0.60, 0.55, 0.45)
        end
        return f, on and 138 or 96
    end

    ------------------------------------------------------------------
    -- The officer actions, shared by both layouts: `add(label, onClick, twoClickAction)` draws or collects each.
    ------------------------------------------------------------------
    local function officerActions(add, d, poll, list, idx)
            add("Edit movie night", function()
                local function save(t)
                    local p = MN.ParseEdit(t)
                    MN.Save(function(m)
                        m.genre, m.movie, m.at, m.subs, m.rotation = p.genre, p.movie, p.at, p.subs, p.rotation
                        m.nights = p.nights > 1 and p.nights or nil
                        m.multi = p.multi
                    end)
                end
                local Art = GuildOS.Art
                if Art and Art.Active and Art.Active() and Art.Panel and Art.SetSerif then
                    local ok, err = pcall(MN.EditorArt, MN.EditText(), save)
                    if ok then return end
                    GuildOS:Print("OutlawOS Movie Night editor (art): " .. tostring(err))
                end
                EKO:TextPopup("Movie Night",
                    "One line each. Starts is your clock, YYYY-MM-DD HH:MM. Submissions open and Rotation are comma lists, e.g.  Comedy, Horror. Leave Movie empty until the vote is done.",
                    MN.EditText(), save)
            end)
            add("Edit submissions", function()
                local function save(t)
                    local c = MN.ParseCands(t)
                    MN.Save(function(m) m.cands = c end)
                    -- A vote running with nobody voted yet starts over with the new list, so every submission is in it.
                    MN.RestartUnvoted(true)
                end
                local Art = GuildOS.Art
                if Art and Art.Active and Art.Active() and Art.Panel and Art.SetSerif then
                    local ok, err = pcall(MN.CandsEditorArt, tostring(MN.Get().cands or ""), save)
                    if ok then return end
                    GuildOS:Print("OutlawOS Movies submitted editor (art): " .. tostring(err))
                end
                EKO:TextPopup("Movies submitted",
                    "One genre a line, then its movies: Comedy: Superbad, Airplane, Step Brothers. Up to 12 a genre. These become the vote.",
                    tostring(MN.Get().cands or ""), save)
            end)
            if poll then
                add("End vote", nil, function()
                    local cur = MN.Get()
                    local p = MN.VotePoll(cur)
                    if not p then return end
                    local _, total, best = MN.Tally(p)
                    if not best then
                        -- nobody voted: put every submission in instead, so a short list can be fixed
                        if not MN.RestartUnvoted(true) then GuildOS:Print("Movie Night: nobody has voted yet.") end
                        return
                    end
                    local n = MN.Multi(cur) and MN.Nights(cur) or 1
                    if n > 1 then
                        local order, counts = MN.Ranked(p)
                        local wins, parts = {}, {}
                        for i = 1, math.min(n, #order) do
                            local t = clean(tostring(p.options[order[i]]):gsub(";", ","), 60)
                            wins[#wins + 1] = t
                            parts[#parts + 1] = string.format("night %d: %s (%d)", i, t, counts[order[i]] or 0)
                        end
                        GuildOS.Polls:Close(p.id)
                        MN.Save(function(m) m.movie = table.concat(wins, "; "); m.votePoll = nil end)
                        GuildOS:Print(string.format("Movie Night: the vote is closed (%d votes). %s.", total, table.concat(parts, ", ")))
                        if #wins < n then
                            GuildOS:Print(string.format("Movie Night: only %d movies got votes for %d nights. Add the rest in Edit movie night (Movie: A; B; C).", #wins, n))
                        end
                        return
                    end
                    local winner = p.options[best]
                    GuildOS.Polls:Close(p.id)
                    MN.Save(function(m) m.movie = clean(winner, 60); m.votePoll = nil end)
                    GuildOS:Print(string.format("Movie Night: the vote is closed. %s wins with %d of %d votes.", winner, (select(1, MN.Tally(p)))[best] or 0, total))
                end)
            else
                add("Start vote", function()
                    local cur = MN.Get()
                    local g = trim(cur.genre)
                    local c = MN.Cands(cur)[g:lower()]
                    local need = math.max(2, MN.Multi(cur) and MN.Nights(cur) or 2)
                    if g == "" or not c or #c.movies < need then
                        GuildOS:Print(string.format("Movie Night: set this week's genre and type in at least %d submitted movies first (Edit submissions).", need))
                        return
                    end
                    local opts = {}
                    for i = 1, math.min(12, #c.movies) do opts[i] = c.movies[i] end   -- every submission (12 at most a genre)
                    local nn = MN.Multi(cur) and MN.Nights(cur) or 1
                    local id = makePoll("Movie Night vote: " .. g .. (nn > 1 and (" (top " .. nn .. " win, one a night)") or ""), opts, 7)
                    if id then
                        MN.Save(function(m) m.votePoll = id; m.movie = "" end)
                        GuildOS:Print("Movie Night: the vote is open on the Movies tab and in Polls.")
                    end
                end)
            end
            add("Mark watched", nil, function()
                local cur = MN.Get()
                local total = MN.Nights(cur)
                -- A run with a movie a night: the first night left is the one watched; the rest move up a place.
                -- One movie on every night: the whole run is one watched movie, with Going from all its nights.
                local n = MN.Multi(cur) and total or 1
                local movies = MN.Movies(cur)
                local movie = movies[1] or ""
                if movie == "" then GuildOS:Print("Movie Night: set the movie first (Edit movie night, or End vote).") return end
                local at = cur.at or now()
                local who
                if total > 1 then
                    local seenN = {}
                    who = {}
                    for i = 1, (n > 1 and 1 or total) do
                        for _, nm in ipairs(goingNames(MN.NightAt(cur, i) or at, 10 * 3600)) do
                            if not seenN[nm] then seenN[nm] = true; who[#who + 1] = nm end
                        end
                    end
                    table.sort(who)
                else
                    who = goingNames(at)
                end
                local _, ci, nxt2, rawRot = MN.Rotation(cur)
                local nAt, nNights, nMulti
                if nxt2 and ci then
                    local _, pat, pn, pm = MN.ParsePlan(rawRot[(ci % #rawRot) + 1])
                    if pat and pat > now() then nAt, nNights, nMulti = pat, (pn and pn > 1) and pn or nil, (pn and pn > 1) and pm or nil end
                end
                local rate = makePoll("Rate " .. movie .. " (1 to 5)", { "1", "2", "3", "4", "5" }, 7)
                local seen = MN.MakeSeen(movie)
                MN.Save(function(m)
                    m.prev = { genre = cur.genre, movie = cur.movie, at = cur.at, nights = cur.nights, multi = cur.multi }
                    table.insert(m.history, 1, { movie = movie, genre = cur.genre, at = at, who = who, rate = rate, seen = seen })
                    while #m.history > 80 do table.remove(m.history) end
                    if n > 1 then
                        table.remove(movies, 1)
                        m.movie = table.concat(movies, "; ")
                        m.at = MN.NightAt(cur, 2)
                        m.nights = n - 1 > 1 and n - 1 or nil
                        if not m.nights then m.multi = nil end
                    else
                        m.movie, m.at, m.nights, m.multi = "", nAt, nNights, nMulti
                        if nxt2 then m.genre = nxt2 end
                    end
                end)
                GuildOS:Print(string.format("Movie Night: %s saved to the movie list with %d Going. Members can rate it on the Movies tab.%s",
                    movie, #who, n > 1 and (" " .. (n - 1) .. " night" .. (n - 1 == 1 and "" or "s") .. " to go.") or ""))
            end)
            if d.prev and d.history[1] then
                add("Undo mark watched", nil, function()
                    local cur = MN.Get()
                    if not cur.prev or not cur.history[1] then return end
                    local gone = cur.history[1]
                    if gone.rate and GuildOS.Polls and GuildOS.Polls.Delete then GuildOS.Polls:Delete(gone.rate) end
                    if gone.seen and GuildOS.Polls and GuildOS.Polls.Delete then GuildOS.Polls:Delete(gone.seen) end
                    MN.Save(function(m)
                        table.remove(m.history, 1)
                        m.genre, m.movie, m.at, m.nights, m.multi = m.prev.genre, m.prev.movie, m.prev.at, m.prev.nights, m.prev.multi
                        m.prev = nil
                    end)
                    GuildOS:Print("Movie Night: " .. tostring(gone.movie) .. " is back as this week's movie.")
                end)
            end
            if #list > 1 and idx then
                add("Push genre back a week", nil, function()
                    local cur = MN.Get()
                    local names, i, _, l = MN.Rotation(cur)
                    if not i or #l < 2 then return end
                    local this = table.remove(l, i)
                    table.remove(names, i)
                    local after = (i - 1) % #l + 1       -- the genre that was next, now at this slot
                    local nextGenre = names[after]
                    table.insert(l, math.min(after + 1, #l + 1), this)
                    MN.Save(function(m)
                        m.rotation = table.concat(l, ", ")
                        m.genre = nextGenre
                        m.movie = ""
                        m.votePoll = nil
                    end)
                end)
            end
            add("Make calendar event", function()
                local cur = MN.Get()
                if not cur.at then GuildOS:Print("Movie Night: set Starts first (Edit movie night).") return end
                if not GuildOS.Calendar then return end
                local n = MN.Nights(cur)
                if n > 1 then
                    -- One event a night, each named for its movie (or the genre until the vote is done).
                    local made, had = 0, 0
                    local cal2 = GuildOS.Calendar
                    for i = 1, n do
                        local v = { genre = cur.genre, movie = MN.MovieFor(cur, i) or "", at = MN.NightAt(cur, i), night = i, nights = n, _view = true }
                        if v.at > now() - 3 * 3600 then
                            if MN.FindEvent(v) then had = had + 1 else
                                local title = string.format("Movie Night: %s (Night %d of %d)", v.movie ~= "" and v.movie or (trim(cur.genre) ~= "" and trim(cur.genre) or "Movie"), i, n)
                                local ok, e = pcall(cal2.Create, cal2, title, v.at, nil,
                                    "Watching together in Discord. Mics are off during the movie and on at intermission. Come for one night or all of them. Check #movie-night-rules.",
                                    "SOCIAL", false, { noRole = true, remind = 3600, location = "Discord voice channel" })
                                if ok and e then made = made + 1 end
                            end
                        end
                    end
                    GuildOS:Print(string.format("Movie Night: %d calendar event%s made%s.", made, made == 1 and "" or "s",
                        had > 0 and (", " .. had .. " night" .. (had == 1 and "" or "s") .. " already had one") or ""))
                    if made > 0 then refresh() end
                    return
                end
                if MN.FindEvent(cur) then GuildOS:Print("Movie Night: there is already a calendar event for this night.") return end
                local title = "Movie Night" .. (trim(cur.movie) ~= "" and (": " .. cur.movie) or (trim(cur.genre) ~= "" and (": " .. cur.genre) or ""))
                local cal2 = GuildOS.Calendar
                local ok, e = pcall(cal2.Create, cal2, title, cur.at, nil,
                    "Watching together in Discord. Mics are off during the movie and on at intermission. Check #movie-night-rules.",
                    "SOCIAL", false, { noRole = true, remind = 3600, location = "Discord voice channel" })
                GuildOS:Print(ok and e and "Movie Night: calendar event made. Everyone sees it on the Now tab." or "Movie Night: the event was not made (your rank may not create this kind of event).")
                if ok and e then refresh() end
            end)
            add("Copy Discord post", function()
                EKO:TextPopup("Discord post",
                    "Select all and copy (Ctrl+A, Ctrl+C), then paste it in Discord. The times show in each reader's own time zone.",
                    MN.DiscordPost(MN.Get()), function() end)
            end)
            add("Edit movie list", function()
                local function save(t)
                    local h = MN.ParseHistory(t, MN.Get().history)
                    MN.Save(function(m) m.history = h end)
                end
                local Art = GuildOS.Art
                if Art and Art.Active and Art.Active() and Art.Panel and Art.SetSerif then
                    local ok, err = pcall(MN.WatchedEditorArt, MN.HistoryText(), save)
                    if ok then return end
                    GuildOS:Print("OutlawOS Movies watched editor (art): " .. tostring(err))
                end
                EKO:TextPopup("Movies watched",
                    "One movie a line: date | genre | movie | who was Going (comma list). Newest first. Delete a line to remove it.",
                    MN.HistoryText(), save)
            end)
    end

    ------------------------------------------------------------------
    -- The Outlaw style's Movies page (canonical reference): a banner with the Movie Buff plaque, genre, title,
    -- date, countdown, sign-up and reminder; The Vote, Submissions, the Rules and the Rotation under it;
    -- Recently Watched and the Officer Tools at the foot. Same data and actions as the plain page.
    ------------------------------------------------------------------
    local function refreshArt()
        local Art = GuildOS.Art
        H.clear(child)
        countFS, countD = nil, nil
        local W = math.max(900, ((child:GetWidth() or 0) > 1 and child:GetWidth() or 1200) - 6)
        local sc = W / 1620
        local function S(n) return math.floor(n * sc + 0.5) end
        -- Rows are sized to the tab's height, so the page and its closing banner fit on one screen.
        local avail = (panel:GetHeight() or 0) - 8
        local vs = (avail > 300) and math.min(sc, avail / 702) or sc
        local function V(n) return math.floor(n * vs + 0.5) end
        local d = MN.View(MN.Get())
        local isOfficer = GuildOS:IsOfficer()
        local cal = GuildOS.Calendar
        local poll = MN.VotePoll(d)
        local list, idx = MN.Rotation(d)
        local cands = MN.Cands(d)
        local WHITE = "Interface\\Buttons\\WHITE8X8"
        local IVORY, SOFT, GOLD, CREAM = { 0.92, 0.89, 0.82 }, { 0.68, 0.66, 0.60 }, { 0.93, 0.78, 0.50 }, { 0.96, 0.86, 0.62 }
        local function T(parent, txt, size, kind, col, justify)
            local f = parent:CreateFontString(nil, "OVERLAY")
            if kind == "plex" then Art.RefFont(f, size) else Art.SetSerif(f, size, "", kind) end
            f:SetTextColor(col[1], col[2], col[3]); f:SetJustifyH(justify or "LEFT"); f:SetText(txt or "")
            return f
        end
        local function fill(f, r, g, b, a)
            local t = f:CreateTexture(nil, "BACKGROUND"); t:SetTexture(WHITE); t:SetAllPoints(); t:SetVertexColor(r, g, b, a)
            return t
        end
        local function panelAt(x, y, w, h, title, icon)
            local f = CreateFrame("Frame", nil, child)
            f:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y); f:SetSize(w, h)
            fill(f, 0.02, 0.05, 0.09, 0.94)
            Art.Border(f)
            if title then
                local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex(icon)); ic:SetSize(S(40), S(40))
                ic:SetPoint("TOPLEFT", S(14), -S(10))
                local t = T(f, title, S(21), "caps", { 0.95, 0.91, 0.82 }); t:SetPoint("LEFT", ic, "RIGHT", S(10), 0)
                f.title = t
            end
            return f
        end
        local function button(parent, texName, label, size, col, onClick)
            local b = CreateFrame("Button", nil, parent)
            local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex(texName)); bg:SetAllPoints()
            local t = T(b, label, size, "plex", col or IVORY, "CENTER"); t:SetPoint("CENTER", 0, 0); b.label = t
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetAllPoints(); hl:SetVertexColor(1, 1, 1, 0.07)
            if onClick then b:SetScript("OnClick", onClick) end
            return b
        end
        local function tip(b, title, lines)
            b:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title)
                for _, l in ipairs(lines or {}) do GameTooltip:AddLine(l, 0.85, 0.82, 0.74, true) end
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
        local function myKey()
            local short1 = tostring(me):match("^([^-]+)") or me
            return GuildOS.GetPlayerKey and GuildOS:GetPlayerKey(short1, GetRealmName()) or me
        end

        ---------------- the banner ----------------
        local BH = V(156)
        local ban = CreateFrame("Frame", nil, child)
        ban:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -2); ban:SetSize(W, BH)
        local scene = ban:CreateTexture(nil, "BACKGROUND"); scene:SetTexture(Art.Tex("tavern_scene")); scene:SetAllPoints()
        scene:SetTexCoord(0, 0.60, 0.10, 0.62); scene:SetVertexColor(0.58, 0.58, 0.66)   -- the street, clear of the inn sign
        local shade = ban:CreateTexture(nil, "BACKGROUND", nil, 1); shade:SetTexture(WHITE); shade:SetAllPoints(); shade:SetVertexColor(0.02, 0.03, 0.05, 0.40)
        Art.Border(ban)

        -- the Movie Buff plaque
        local n = EKO.MovieNights and EKO:MovieNights(me) or 0
        local buff = CreateFrame("Frame", nil, ban); buff:SetPoint("LEFT", S(22), 0); buff:SetSize(S(276), math.min(S(86), BH - V(24)))
        fill(buff, 0.03, 0.05, 0.08, 0.88); Art.Border(buff)
        local bi = buff:CreateTexture(nil, "ARTWORK"); bi:SetTexture(Art.Tex("mv_buff")); bi:SetSize(S(60), S(60)); bi:SetPoint("LEFT", S(10), 0)
        local bt = T(buff, "Movie Buff", S(22), "caps", GOLD); bt:SetPoint("TOPLEFT", bi, "TOPRIGHT", S(10), -S(2))
        local bs = T(buff, n >= BUFF_NIGHTS and string.format("Seal earned: %d nights as Going.", n)
            or string.format("Attend %d movie nights to earn the seal.  %d of %d", BUFF_NIGHTS, n, BUFF_NIGHTS), S(13), "plex", IVORY)
        bs:SetPoint("TOPLEFT", bt, "BOTTOMLEFT", 0, -S(3)); bs:SetWidth(S(196)); bs:SetWordWrap(true)

        -- genre, title and date
        local cx = S(606)
        local gtxt = trim(d.genre) ~= "" and trim(d.genre):upper() or "MOVIE NIGHT"
        if d.night then gtxt = gtxt .. "  \194\183  NIGHT " .. d.night .. " OF " .. d.nights end
        local gt = T(ban, gtxt, S(24), "caps", GOLD, "CENTER"); gt:SetPoint("TOP", ban, "TOPLEFT", cx, -S(14))
        for side = -1, 1, 2 do
            local r = ban:CreateTexture(nil, "ARTWORK"); r:SetTexture(WHITE); r:SetVertexColor(0.85, 0.66, 0.36, 0.9); r:SetSize(S(64), 2)
            if side < 0 then r:SetPoint("RIGHT", gt, "LEFT", -S(14), 0) else r:SetPoint("LEFT", gt, "RIGHT", S(14), 0) end
        end
        local titleTxt = (trim(d.movie) ~= "" and trim(d.movie)) or (poll and "The vote is open")
            or (trim(d.genre) ~= "" and ("Picking a " .. trim(d.genre) .. " movie")) or "Nothing picked yet"
        local tt = T(ban, titleTxt, S(46), "serif", CREAM, "CENTER"); tt:SetPoint("TOP", ban, "TOPLEFT", cx, -V(44))
        tt:SetWidth(S(560)); tt:SetWordWrap(false); tt:SetShadowOffset(2, -2); tt:SetShadowColor(0, 0, 0, 0.9)
        local whenTxt = "Date and time to be announced"
        if d.at then
            local hr = tonumber(GuildOS:LocalDate("%I", d.at)) or 0
            whenTxt = string.format("%s, %s %d  \226\128\162  %d:%s %s", GuildOS:LocalDate("%a", d.at), GuildOS:LocalDate("%b", d.at),
                tonumber(GuildOS:LocalDate("%d", d.at)) or 0, hr, GuildOS:LocalDate("%M", d.at), GuildOS:LocalDate("%p", d.at))
        end
        local wt = T(ban, whenTxt, S(21), "plex", IVORY, "CENTER"); wt:SetPoint("BOTTOM", ban, "BOTTOMLEFT", cx + S(16), V(18))
        local wi = ban:CreateTexture(nil, "ARTWORK"); wi:SetTexture(Art.Tex("mv_ic_rot")); wi:SetSize(S(26), S(26)); wi:SetPoint("RIGHT", wt, "LEFT", -S(8), 0)

        -- the countdown box
        local sb = CreateFrame("Frame", nil, ban); sb:SetPoint("LEFT", S(892), 0); sb:SetSize(S(196), math.min(S(86), BH - V(24)))
        fill(sb, 0.03, 0.05, 0.08, 0.88); Art.Border(sb)
        local sl = T(sb, "Starts in:", S(17), "plex", IVORY, "CENTER"); sl:SetPoint("TOP", 0, -S(10))
        local function artCount(dd)
            local t, st = MN.Countdown(dd)
            if not t then return "TBA" end
            if st == "live" then return "On now" elseif st == "past" then return "Ended" end
            local left = math.max(0, (dd.at or 0) - now())
            local dd2, hh, mm = math.floor(left / DAY), math.floor(left % DAY / 3600), math.floor(left % 3600 / 60)
            if dd2 > 0 then return string.format("%dd %dh %dm", dd2, hh, mm) end
            if hh > 0 then return string.format("%dh %dm", hh, mm) end
            return string.format("%dm", math.max(1, mm))
        end
        local sv = T(sb, artCount(d), S(32), "serif", CREAM, "CENTER"); sv:SetPoint("TOP", sl, "BOTTOM", 0, -S(4))
        sv.artFmt = artCount
        countFS, countD = sv, d

        -- sign-up: Going, Tentative, Can't Make It
        local evId, ev = MN.FindEvent(d)
        local rx, rw = S(1160), S(200)
        local status, yes, maybe, comp
        if ev then
            local mine = cal and cal.MyRsvp and cal:MyRsvp(ev)
            status = mine and mine.status
            yes, maybe = MN.Answers(ev)
            comp = cal and cal.GetComposition and cal:GetComposition(ev)
        end
        yes, maybe = yes or {}, maybe or {}
        local noN = comp and comp.no or 0
        local defs = { { "Going", "yes", "mv_btn_going", #yes, yes }, { "Tentative", "tentative", "mv_btn_tent", #maybe, maybe },
                       { "Can't Make It", "no", "mv_btn_no", noN } }
        for i, df in ipairs(defs) do
            local b = button(ban, df[3], string.format("%s (%d)", df[1], df[4]), S(16), { 1, 1, 1 }, function()
                if not evId then
                    GuildOS:Print(isOfficer and "Movie Night: make the calendar event first (Officer Tools)." or "Movie Night: sign-up opens once an officer makes the calendar event.")
                    return
                end
                cal:Rsvp(evId, df[2], nil)
            end)
            b:SetSize(rw, V(28)); b:SetPoint("TOPLEFT", rx, -(V(12) + (i - 1) * V(34)))
            if status == df[2] then
                local sel = b:CreateTexture(nil, "OVERLAY"); sel:SetTexture(WHITE); sel:SetVertexColor(1, 0.93, 0.62, 0.95)
                sel:SetHeight(2); sel:SetPoint("BOTTOMLEFT", 6, 3); sel:SetPoint("BOTTOMRIGHT", -6, 3)
            end
            if not ev then b:SetAlpha(0.55) end
            if df[5] and #df[5] > 0 then tip(b, df[1], { table.concat(df[5], ", ") }) end
        end
        local signed = #yes + #maybe + noN
        local su = T(ban, ev and string.format("%d members signed up", signed) or "No calendar event yet", S(15), "plex", IVORY, "CENTER")
        su:SetPoint("TOP", ban, "TOPLEFT", rx + rw / 2, -V(118))

        -- the reminder, and the popcorn
        local db = EKO:DB()
        local reminding = db and d.at and db.movieRemind == d.at
        local rb = CreateFrame("Button", nil, ban); rb:SetPoint("LEFT", S(1378), 0); rb:SetSize(S(150), math.min(S(82), BH - V(28)))
        fill(rb, 0.03, 0.05, 0.08, 0.88); Art.Border(rb)
        local rhl = rb:CreateTexture(nil, "HIGHLIGHT"); rhl:SetTexture(WHITE); rhl:SetAllPoints(); rhl:SetVertexColor(1, 1, 1, 0.06)
        local bell = rb:CreateTexture(nil, "ARTWORK"); bell:SetTexture(Art.Tex("mv_ic_bell")); bell:SetSize(S(30), S(30)); bell:SetPoint("LEFT", S(8), 0)
        local rt = T(rb, reminding and "Reminder on\n15 min before" or "Remind me\n15 min before", S(16), "plex", reminding and GOLD or IVORY, "CENTER")
        rt:SetPoint("CENTER", S(16), 0)
        rb:SetScript("OnClick", function()
            local dbb = EKO:DB()
            if not (dbb and d.at) then GuildOS:Print("Movie Night: the start time is not set yet.") return end
            dbb.movieRemind = (dbb.movieRemind == d.at) and nil or d.at
            local mine = ev and cal and cal.MyRsvp and cal:MyRsvp(ev)
            if dbb.movieRemind and evId and not (mine and mine.status == "yes") and cal then cal:Rsvp(evId, "yes", nil) end
            refresh()
        end)
        local pop = ban:CreateTexture(nil, "ARTWORK"); pop:SetTexture(Art.Tex("mv_popcorn"))
        pop:SetSize(S(66), BH - S(10)); pop:SetPoint("TOPRIGHT", ban, "TOPRIGHT", -S(6), -S(5))

        ---------------- row 2: the vote, submissions, rules and rotation ----------------
        local y2, h2 = BH + V(14), V(324)
        local vote = panelAt(0, y2, S(440), h2, "THE VOTE", "mv_ic_vote")
        if poll then
            local q = T(vote, "Which movie should we watch?", S(17), "plex", IVORY); q:SetPoint("TOPLEFT", S(66), -S(54))
            local counts, total = MN.Tally(poll)
            local mineVote = poll.votes and poll.votes[myKey()]
            -- every movie, in a list that scrolls with the mouse wheel when there are more than fit
            local listTop, listBot = S(90), S(44)
            local sc = CreateFrame("ScrollFrame", nil, vote)
            sc:SetPoint("TOPLEFT", S(18), -listTop); sc:SetPoint("BOTTOMRIGHT", -S(18), listBot)
            local inner = CreateFrame("Frame", nil, sc); inner:SetSize(S(404), 10); sc:SetScrollChild(inner)
            local nOpt = #(poll.options or {})
            inner:SetHeight(math.max(1, nOpt * S(40)))
            sc:EnableMouseWheel(true)
            local moreT
            local function updMore()
                if not moreT then return end
                local max = math.max(0, inner:GetHeight() - (sc:GetHeight() or 0))
                local cur = sc:GetVerticalScroll()
                moreT:SetText(max > 1 and (cur < max - 1 and "Scroll for more" or "") or "")
            end
            sc:SetScript("OnMouseWheel", function(self, dlt)
                local max = math.max(0, inner:GetHeight() - self:GetHeight())
                self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - dlt * S(40))))
                updMore()
            end)
            local oy = 0
            for i, opt in ipairs(poll.options or {}) do
                local nn = counts[i] or 0
                local pct = total > 0 and math.floor(nn / total * 100 + 0.5) or 0
                local row = CreateFrame("Button", nil, inner); row:SetSize(S(404), S(34)); row:SetPoint("TOPLEFT", 0, -oy)
                row:SetScript("OnMouseWheel", function(_, dlt) sc:GetScript("OnMouseWheel")(sc, dlt) end)
                row:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(opt, 1, 1, 1, true)
                    GameTooltip:AddLine(string.format("%d vote(s), %d%%", nn, pct), 0.8, 0.8, 0.8); GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                fill(row, 0.05, 0.08, 0.13, 0.95)
                local barT = row:CreateTexture(nil, "ARTWORK"); barT:SetTexture(WHITE); barT:SetVertexColor(0.80, 0.62, 0.34, 0.35)
                barT:SetPoint("TOPLEFT"); barT:SetPoint("BOTTOMLEFT"); barT:SetWidth(math.max(1, math.floor(S(404) * pct / 100)))
                local l = T(row, opt, S(16), "plex", i == 1 and CREAM or IVORY); l:SetPoint("LEFT", S(12), 0); l:SetWidth(S(260)); l:SetWordWrap(false)
                local r = T(row, string.format("%d%% (%d)", pct, nn), S(16), "plex", IVORY, "RIGHT"); r:SetPoint("RIGHT", -S(10), 0)
                if mineVote == i then
                    local e = row:CreateTexture(nil, "OVERLAY"); e:SetTexture(WHITE); e:SetVertexColor(0.93, 0.78, 0.50, 1)
                    e:SetWidth(3); e:SetPoint("TOPLEFT"); e:SetPoint("BOTTOMLEFT")
                end
                local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetAllPoints(); hl:SetVertexColor(1, 1, 1, 0.06)
                row:SetScript("OnClick", function() GuildOS.Polls:Vote(poll.id, i) end)
                oy = oy + S(40)
            end
            local foot = T(vote, string.format("%d vote(s). Click a movie to vote, click another to change it.", total), S(14), "plex", SOFT)
            foot:SetPoint("BOTTOMLEFT", S(20), S(16)); foot:SetWidth(S(400))
            moreT = T(vote, "", S(13), "plex", GOLD, "RIGHT"); moreT:SetPoint("TOPRIGHT", -S(22), -S(60))
            C_Timer.After(0, updMore)
        else
            -- The movie record names a vote this client doesn't hold yet: ask for it instead of saying none is running.
            local waiting = trim(d.votePoll) ~= "" and not pollById(d.votePoll) and GuildOS.Polls and GuildOS.Polls.PullNow
                and not (GuildOS.db.polls and GuildOS.db.polls.gone and GuildOS.db.polls.gone[d.votePoll])
            if waiting then GuildOS.Polls:PullNow() end
            local q = T(vote, waiting and "Loading the vote..." or "No vote is running.", S(18), "plex", IVORY); q:SetPoint("TOPLEFT", S(66), -S(56))
            local q2 = T(vote, waiting and "Asking the guild for it. This fills in by itself in a few seconds, as long as an officer is online."
                or (trim(d.movie) ~= "" and ("This week's movie is " .. trim(d.movie) .. ".")
                or "An officer starts the vote from this week's submissions."), S(15), "plex", SOFT)
            q2:SetPoint("TOPLEFT", q, "BOTTOMLEFT", 0, -S(8)); q2:SetWidth(S(350)); q2:SetWordWrap(true)
        end

        local sub = panelAt(S(456), y2, S(560), h2, "SUBMISSIONS", "mv_ic_subs")
        local order = {}
        for _, g in ipairs(list) do if cands[g:lower()] then order[#order + 1] = cands[g:lower()] end end
        local extra = {}
        for _, c in pairs(cands) do
            local listed = false
            for _, o in ipairs(order) do if o == c then listed = true end end
            if not listed then extra[#extra + 1] = c end
        end
        table.sort(extra, function(x, y) return x.genre < y.genre end)
        for _, c in ipairs(extra) do order[#order + 1] = c end
        local weekG = trim(d.genre):lower()
        -- This week's genre comes first, so its list is the one open.
        for i, c in ipairs(order) do
            if c.genre:lower() == weekG and i > 1 then table.remove(order, i); table.insert(order, 1, c); break end
        end
        local total = 0
        for _, c in ipairs(order) do total = total + #c.movies end
        if sub.title then
            local cnt = T(sub, total > 0 and string.format("%d movie%s", total, total == 1 and "" or "s") or "", S(15), "plex", SOFT, "RIGHT")
            cnt:SetPoint("TOPRIGHT", -S(22), -S(24))
        end
        if #order == 0 then
            local e = T(sub, "No submissions typed in yet.", S(18), "plex", IVORY)
            e:SetPoint("TOPLEFT", S(30), -S(70))
            local e2 = T(sub, "Submit your pick in |cff7aa2f0#submit-a-movie|r on Discord. An officer adds them here, and they become the vote.", S(15), "plex", SOFT)
            e2:SetPoint("TOPLEFT", e, "BOTTOMLEFT", 0, -S(10)); e2:SetWidth(S(490)); e2:SetWordWrap(true)
        else
            -- which genre is open: kept across repaints, this week's genre by default
            local sel
            for _, c in ipairs(order) do if MN._subSel and c.genre:lower() == MN._subSel then sel = c end end
            sel = sel or order[1]
            -- the votes for this genre, when its vote is running
            local votesOf, voteTotal, bestIdx = nil, 0, nil
            if poll and sel.genre:lower() == weekG then
                local counts, tot, best = MN.Tally(poll)
                votesOf, voteTotal = {}, tot
                for i, o in ipairs(poll.options or {}) do votesOf[tostring(o):lower()] = counts[i] or 0 end
                if best then bestIdx = tostring(poll.options[best]):lower() end
            end
            -- genre chips
            local cx = S(24)
            for _, c in ipairs(order) do
                local on = c == sel
                local label = c.genre .. "  " .. #c.movies
                local chip = CreateFrame("Button", nil, sub)
                local fs = T(chip, label, S(15), "plex", on and { 0.10, 0.07, 0.03 } or IVORY, "CENTER")
                fs:SetPoint("CENTER", 0, 0)
                local w = math.max(S(70), (fs:GetStringWidth() or 60) + S(26))
                if cx + w > S(540) then break end
                chip:SetSize(w, S(28)); chip:SetPoint("TOPLEFT", cx, -S(60))
                local bg = chip:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(WHITE); bg:SetAllPoints()
                if on then bg:SetVertexColor(0.93, 0.78, 0.50, 0.95) else bg:SetVertexColor(1, 1, 1, 0.06) end
                if not on then
                    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
                        local ln = chip:CreateTexture(nil, "BORDER"); ln:SetTexture(WHITE); ln:SetVertexColor(0.85, 0.66, 0.30, 0.45)
                        ln:SetPoint(e[1]); ln:SetPoint(e[2]); ln:SetHeight(1)
                    end
                    local hl = chip:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetAllPoints(); hl:SetVertexColor(1, 1, 1, 0.08)
                end
                chip:SetScript("OnClick", function() MN._subSel = c.genre:lower(); refresh() end)
                tip(chip, c.genre, { c.genre:lower() == weekG and "This week's genre." or "Submitted for a later Movie Night.",
                    string.format("%d movie%s submitted.", #c.movies, #c.movies == 1 and "" or "s") })
                cx = cx + w + S(8)
            end
            -- the open genre's movies, numbered, in two columns
            local top = S(102)
            local rowH = S(25)
            local bottomRoom = S(58)
            local perCol = math.max(1, math.floor((h2 - top - bottomRoom) / rowH))
            -- columns sized to their titles: a column of short titles gives its room to the long ones
            local total = S(512)
            local rows = {}
            local shown = 0
            local colMax = { 0, 0 }
            for i, m in ipairs(sel.movies) do
                if i > perCol * 2 then break end
                local col = (i <= perCol) and 1 or 2
                local r = (col == 1) and (i - 1) or (i - 1 - perCol)
                local row = CreateFrame("Frame", nil, sub)
                local lead = bestIdx and m:lower() == bestIdx
                local num = T(row, tostring(i) .. ".", S(14), "plex", lead and GOLD or SOFT, "RIGHT")
                num:SetPoint("LEFT", 0, 0); num:SetWidth(S(24))
                local vn = votesOf and votesOf[m:lower()]
                local vt
                if vn and vn > 0 then
                    vt = T(row, tostring(vn), S(14), "plex", GOLD, "RIGHT"); vt:SetPoint("RIGHT", -S(4), 0)
                end
                local nm = T(row, m, S(16), "plex", lead and CREAM or IVORY)
                nm:SetPoint("LEFT", num, "RIGHT", S(8), 0)
                nm:SetPoint("RIGHT", vt or row, vt and "LEFT" or "RIGHT", -S(6), 0)
                nm:SetWordWrap(false)
                local need = S(24) + S(8) + (nm:GetStringWidth() or 0) + S(6) + (vt and (vt:GetStringWidth() or 0) + S(8) or 0) + S(14)
                if need > colMax[col] then colMax[col] = need end
                row:EnableMouse(true)
                local lines = { sel.genre .. " submission" }
                if vn then lines[#lines + 1] = string.format("%d of %d vote%s so far.", vn, voteTotal, voteTotal == 1 and "" or "s") end
                if lead then lines[#lines + 1] = "Leading the vote." end
                tip(row, m, lines)
                rows[#rows + 1] = { f = row, col = col, r = r }
                shown = i
            end
            local w1 = math.floor(total / 2)
            if colMax[2] == 0 then
                w1 = total
            elseif colMax[1] + colMax[2] <= total then
                w1 = colMax[1] + math.floor((total - colMax[1] - colMax[2]) / 2)
            elseif colMax[2] < total / 2 then
                w1 = total - colMax[2]
            elseif colMax[1] < total / 2 then
                w1 = colMax[1]
            end
            for _, e in ipairs(rows) do
                local x = (e.col == 1) and 0 or w1
                local w = (e.col == 1) and w1 or (total - w1)
                e.f:SetSize(w - S(6), rowH); e.f:SetPoint("TOPLEFT", S(26) + x, -(top + e.r * rowH))
            end
            local foot = (shown < #sel.movies) and string.format("+%d more in View all", #sel.movies - shown)
                or (votesOf and "Gold numbers are votes so far." or (sel.genre:lower() == weekG and "These become this week's vote." or "Waiting for its turn in the rotation."))
            local ft = T(sub, foot, S(14), "plex", SOFT); ft:SetPoint("BOTTOMLEFT", S(26), S(24))
        end
        local va = button(sub, "mv_btn_dark", "View all  >", S(15), IVORY, function() MN.ShowAllSubs() end)
        va:SetSize(S(130), S(30)); va:SetPoint("BOTTOMRIGHT", sub, "BOTTOMRIGHT", -S(18), S(14))

        local rules = panelAt(S(1032), y2, W - S(1032), V(146), "MOVIE NIGHT RULES", "mv_ic_rules")
        local ry = S(58)
        for _, r in ipairs({ "Mics off during the movie and on at intermission.", "No pausing without a good reason.", "Follow the rules in |cff7aa2f0#movie-night-rules|r." }) do
            local t = T(rules, "\226\128\162  " .. r, S(17), "plex", IVORY); t:SetPoint("TOPLEFT", S(22), -ry); ry = ry + S(26)
        end
        rules:EnableMouse(true)
        tip(rules, "Movie Night rules", RULES)

        local rot = panelAt(S(1032), y2 + V(156), W - S(1032), h2 - V(156), "MOVIE ROTATION", "mv_ic_rot")
        local reel = rot:CreateTexture(nil, "ARTWORK"); reel:SetTexture(Art.Tex("mv_reel")); reel:SetSize(math.min(S(140), h2 - V(170)), math.min(S(140), h2 - V(170)))
        reel:SetPoint("BOTTOMRIGHT", -S(8), S(10)); reel:SetAlpha(0.9)
        if #list == 0 then
            local e = T(rot, "No rotation set yet.", S(16), "plex", SOFT); e:SetPoint("TOPLEFT", S(26), -S(58))
        else
            local up = MN.Upcoming(d, 5)
            for k = 0, #up - 1 do
                local u = up[k + 1]
                local g = u.genre
                local yy = S(54) + k * S(22)
                if k == 0 and idx then
                    local hb = rot:CreateTexture(nil, "ARTWORK"); hb:SetTexture(WHITE)
                    hb:SetPoint("TOPLEFT", S(16), -(yy - S(2))); hb:SetSize(S(360), S(22))
                    if hb.SetGradient and CreateColor then
                        pcall(hb.SetGradient, hb, "HORIZONTAL", CreateColor(0.80, 0.62, 0.34, 0.60), CreateColor(0.80, 0.62, 0.34, 0))
                    else hb:SetVertexColor(0.80, 0.62, 0.34, 0.40) end
                end
                local dt = MN.DateSpan(u.at, u.nights)
                local t = T(rot, dt .. "   \226\128\147  " .. g, S(16), "plex", (k == 0 and idx) and CREAM or IVORY)
                t:SetPoint("TOPLEFT", S(24), -yy)
            end
        end

        ---------------- row 3: recently watched and the officer tools ----------------
        local y3, h3 = y2 + h2 + V(12), V(178)
        local rwW = isOfficer and S(522) or W
        local rec = panelAt(0, y3, rwW, h3, "RECENTLY WATCHED", "mv_ic_watch")
        local all = button(rec, "mv_btn_dark", string.format("All movies (%d)", #d.history), S(13), IVORY, function()
            EKO:TextPopup("Movies watched", "Every movie the guild has watched, newest first.", MN.HistoryText(), function() end)
        end)
        all:SetSize(S(130), S(24)); all:SetPoint("TOPRIGHT", -S(14), -S(14))
        local latest = d.history[1]
        if not latest then
            local e = T(rec, "Nothing watched yet. The first movie lands here once it has been watched.", S(16), "plex", SOFT)
            e:SetPoint("TOPLEFT", S(26), -S(64)); e:SetWidth(rwW - S(52)); e:SetWordWrap(true)
        else
            local still = rec:CreateTexture(nil, "ARTWORK"); still:SetTexture(Art.Tex("mv_still")); still:SetSize(S(156), S(100))
            still:SetPoint("TOPLEFT", S(20), -S(58))
            local mt = T(rec, latest.movie or "?", S(24), "serif", CREAM); mt:SetPoint("TOPLEFT", still, "TOPRIGHT", S(18), 0)
            mt:SetWidth(S(210)); mt:SetWordWrap(false)
            local md = T(rec, date("%b %d, %Y", latest.at or 0) .. (trim(latest.genre) ~= "" and ("  \226\128\162  " .. latest.genre) or ""), S(15), "plex", IVORY)
            md:SetPoint("TOPLEFT", mt, "BOTTOMLEFT", 0, -S(6))
            local avg, rn = MN.RateAvg(latest)
            local rp = pollById(latest.rate)
            local canRate = rp and not GuildOS.Polls:IsClosed(rp)
            local myRate = canRate and rp.votes and rp.votes[myKey()]
            for i = 1, 5 do
                local stb = CreateFrame("Button", nil, rec); stb:SetSize(S(24), S(24))
                stb:SetPoint("TOPLEFT", md, "BOTTOMLEFT", (i - 1) * S(26), -S(12))
                local st = stb:CreateTexture(nil, "ARTWORK"); st:SetTexture(Art.Tex("mv_star")); st:SetAllPoints()
                local lit = (myRate and i <= myRate) or (not myRate and avg and i <= math.floor(avg + 0.5))
                st:SetAlpha(lit and 1 or 0.25)
                if canRate then
                    stb:SetScript("OnClick", function() GuildOS.Polls:Vote(rp.id, i) end)
                    tip(stb, string.format("Rate it %d of 5", i))
                end
            end
            local rl = T(rec, avg and string.format("(%.1f / 5)", avg) or (canRate and "Rate it" or "No ratings"), S(15), "plex", SOFT)
            rl:SetPoint("LEFT", md, "BOTTOMLEFT", 5 * S(26) + S(8), -S(24))
            local names = MN.Attended(latest)
            local an = T(rec, tostring(#names), S(32), "serif", CREAM, "CENTER"); an:SetPoint("TOPRIGHT", rec, "TOPRIGHT", -S(52), -S(50))
            local al = T(rec, "Attended", S(16), "plex", IVORY, "CENTER"); al:SetPoint("TOP", an, "BOTTOM", 0, -S(2))
            local hov = CreateFrame("Button", nil, rec); hov:SetPoint("TOPLEFT", an, "TOPLEFT", -S(30), S(4)); hov:SetPoint("BOTTOMRIGHT", al, "BOTTOMRIGHT", S(30), -S(2))
            local tl = {}
            if #names > 0 then tl[1] = table.concat(names, ", ") else tl[1] = "Nobody has said yet." end
            tl[#tl + 1] = "Honor system: members mark it themselves if they watched at least half."
            tip(hov, "Attended " .. tostring(latest.movie), tl)
            local state = MN.MyAttendance(latest)
            local shut = state == "closed" or state == "none"
            local lbl = state == "yes" and "You were there" or (state == "closed" and "Closed" or (state == "none" and "Opening soon" or "I was there"))
            local ab = button(rec, state == "yes" and "mv_btn_going" or "mv_btn_dark", lbl, S(13), state == "yes" and CREAM or IVORY,
                not shut and function() MN.ToggleAttended(latest) end or nil)
            ab:SetSize(S(118), S(26)); ab:SetPoint("TOP", al, "BOTTOM", 0, -S(8))
            if shut then ab:SetAlpha(0.5) end
            tip(ab, state == "yes" and "You were there" or "I was there",
                state == "closed" and { "Attendance closes " .. SEEN_DAYS .. " days after the movie." }
                or (state == "none" and { "Attendance opens when an officer visits the Movies tab." })
                or (state == "yes" and { "Click to take it back." }
                or { "Honor system: only if you watched at least half of " .. tostring(latest.movie) .. ".", "Counts toward the Movie Buff seal." }))
        end

        if isOfficer then
            local tools = panelAt(S(538), y3, W - S(538), h3, "OFFICER TOOLS", "mv_ic_tools")
            local acts = {}
            officerActions(function(label, onClick, two) acts[#acts + 1] = { label, onClick, two } end, d, poll, list, idx)
            local ICON = { ["Edit movie night"] = 1, ["Edit submissions"] = 2, ["Start vote"] = 3, ["End vote"] = 3, ["Mark watched"] = 4,
                ["Undo mark watched"] = 4, ["Push genre back a week"] = 5, ["Make calendar event"] = 6, ["Copy Discord post"] = 7, ["Edit movie list"] = 8 }
            local tw = W - S(538)
            local gap = S(8)
            local tileW = math.floor((tw - S(28) - (#acts - 1) * gap) / math.max(1, #acts))
            for i, a in ipairs(acts) do
                local b = CreateFrame("Button", nil, tools); b:SetSize(tileW, h3 - V(64))
                b:SetPoint("TOPLEFT", S(14) + (i - 1) * (tileW + gap), -V(54))
                local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex("mv_tile")); bg:SetAllPoints()
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetAllPoints(); hl:SetVertexColor(1, 1, 1, 0.07)
                local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("mv_tool" .. (ICON[a[1]] or 1))); ic:SetSize(S(46), S(46))
                ic:SetPoint("TOP", 0, -S(10))
                local shown = a[1]:gsub("(%a)([%w']*)", function(f, r) return f:upper() .. r end):gsub(" A ", " a ")
                local lbl = T(b, shown, S(15), "plex", IVORY, "CENTER"); lbl:SetPoint("TOP", ic, "BOTTOM", 0, -S(4))
                lbl:SetWidth(tileW - S(10)); lbl:SetWordWrap(true)
                b.label = lbl
                if a[3] then twoClick(b, shown, a[3]) elseif a[2] then b:SetScript("OnClick", a[2]) end
            end
        end

        -- the closing banner is the window's footer while this page is open (Art.FooterBanner)
        child:SetHeight(y3 + h3 + V(6))
    end

    ------------------------------------------------------------------
    -- Refresh
    ------------------------------------------------------------------
    refresh = function()
        if not EKO:DB() then return end
        MN._refresh = refresh
        do  -- an officer's client gives the latest movie its attendance poll, after this paint
            local h = MN.Get().history[1]
            if h and not h.seen and GuildOS:IsOfficer() and C_Timer then C_Timer.After(1, function() GuildOS:SafeCall(MN.EnsureSeen) end) end
        end
        if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return refreshArt() end
        H.clear(child)
        countFS, countD = nil, nil
        local width = math.max(400, (child:GetWidth() or 0) > 1 and child:GetWidth() or 760)
        local d = MN.View(MN.Get())
        local isOfficer = GuildOS:IsOfficer()
        local cal = GuildOS.Calendar
        local poll = MN.VotePoll(d)
        local y = 4
        local _, cardH = card(y, width, d)
        y = y + cardH + 10

        -- Sign-up row: your answer, the buttons, and who is Going.
        local evId, ev = MN.FindEvent(d)
        if ev then
            local mine = cal and cal.MyRsvp and cal:MyRsvp(ev)
            local status = mine and mine.status
            local label = ({ yes = "You are going", tentative = "You said tentative", no = "You said you cannot make it" })[status or ""] or "You have not answered yet"
            H.txt(child, GOLDC .. label .. "|r", 0, y + 3, 200, 12)
            local x = 200
            local function answer(text, st)
                local b = H.btn(child, text, 0, function() cal:Rsvp(evId, st, nil) end)
                b:SetWidth(math.ceil(b.label:GetStringWidth() or 60) + 22)
                b:SetPoint("TOPLEFT", x, -y)
                UI:SetSelected(b, status == st)
                x = x + b:GetWidth() + 6
            end
            answer("Going", "yes"); answer("Tentative", "tentative"); answer("Can't make it", "no")
            local db = EKO:DB()
            local reminding = db and d.at and db.movieRemind == d.at
            local rb = H.btn(child, reminding and "Reminder on" or "Remind me 15 min before", 0, function()
                local dbb = EKO:DB()
                if not (dbb and d.at) then GuildOS:Print("Movie Night: the start time is not set yet.") return end
                dbb.movieRemind = (dbb.movieRemind == d.at) and nil or d.at
                if dbb.movieRemind and not (mine and mine.status == "yes") and cal then cal:Rsvp(evId, "yes", nil) end
                refresh()
            end)
            rb:SetWidth(math.ceil(rb.label:GetStringWidth() or 120) + 22)
            rb:SetPoint("TOPLEFT", x + 10, -y)
            UI:SetSelected(rb, reminding and true or false)
            y = y + 26
            local yes, maybe = MN.Answers(ev)
            local names = {}
            for i = 1, math.min(#yes, 40) do names[i] = yes[i] end
            local more = #yes > 40 and string.format(" and %d more", #yes - 40) or ""
            local t = H.txt(child, GREY .. string.format("Going (%d): |r", #yes) .. (#yes > 0 and (table.concat(names, ", ") .. more) or "nobody yet")
                .. (#maybe > 0 and (GREY .. string.format("   ·   Tentative (%d): |r", #maybe) .. table.concat(maybe, ", ")) or ""), 0, y, width - 8, 11)
            y = y + math.max(18, math.ceil((t:GetStringHeight() or 14)) + 6)
        else
            H.txt(child, GREY .. (isOfficer and "No calendar event for this night yet. Use Make calendar event below, then everyone can sign up here."
                or "Sign-up opens once an officer makes the calendar event.") .. "|r", 0, y + 2, width - 8, 11)
            y = y + 22
        end

        -- Your Movie Buff progress.
        do
            local n = EKO.MovieNights and EKO:MovieNights(me) or 0
            local msg
            if n >= BUFF_NIGHTS then
                msg = GOLDC .. "You have the Movie Buff seal.|r " .. GREY .. string.format("%d movie nights as Going.", n) .. "|r"
            else
                msg = GREY .. string.format("Movie Buff: %d of %d movie nights as Going.", n, BUFF_NIGHTS) .. "|r"
            end
            H.txt(child, msg, 0, y, width - 8, 11)
            y = y + 20
        end

        -- The vote.
        if poll then
            y = y + 4
            H.sectionAt(child, "VOTE  ·  " .. (trim(d.genre) ~= "" and trim(d.genre) or "movie"), y); y = y + 24
            local counts, total = MN.Tally(poll)
            local myKey = GuildOS.GetPlayerKey and (function()
                local short1 = tostring(me):match("^([^-]+)") or me
                return GuildOS:GetPlayerKey(short1, GetRealmName())
            end)() or me
            local mine = poll.votes and poll.votes[myKey]
            for i, opt in ipairs(poll.options or {}) do
                local n = counts[i] or 0
                local pct = total > 0 and math.floor(n / total * 100 + 0.5) or 0
                local b = H.btn(child, string.format("%s   (%d · %d%%)", opt, n, pct), 0, function() GuildOS.Polls:Vote(poll.id, i) end)
                b:SetPoint("TOPLEFT", 0, -y)
                b:SetPoint("TOPRIGHT", -8, -y)
                b.label:SetJustifyH("LEFT"); b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 8, 0)
                UI:SetSelected(b, mine == i)
                y = y + 24
            end
            H.txt(child, GREY .. string.format("%d vote(s). Click a movie to vote, click another to change it.", total) .. "|r", 0, y + 2, width - 8, 10)
            y = y + 22
        end

        -- Submissions per genre (an officer types them in from the Discord threads).
        local cands = MN.Cands(d)
        local list, idx = MN.Rotation(d)
        if next(cands) ~= nil then
            y = y + 4
            H.sectionAt(child, "SUBMITTED SO FAR", y); y = y + 24
            local order = {}
            for _, g in ipairs(list) do if cands[g:lower()] then order[#order + 1] = cands[g:lower()] end end
            for k, c in pairs(cands) do
                local listed = false
                for _, o in ipairs(order) do if o == c then listed = true end end
                if not listed then order[#order + 1] = c end
            end
            for _, c in ipairs(order) do
                local look = MN.GenreLook(c.genre)
                local t = H.txt(child, hex(look) .. c.genre .. "|r  " .. table.concat(c.movies, "  ·  "), 0, y, width - 8, 11)
                y = y + math.max(18, math.ceil(t:GetStringHeight() or 14) + 4)
            end
        end
        do
            local b = H.btn(child, "Copy Discord link", 0, function()
                EKO:TextPopup("Discord", "Select the link and copy it (Ctrl+A, Ctrl+C). Submit movies in #submit-a-movie.", DISCORD_LINK, function() end)
            end)
            b:SetWidth(math.ceil(b.label:GetStringWidth() or 100) + 22)
            b:SetPoint("TOPLEFT", 0, -(y + 2))
            y = y + 28
        end

        -- The rotation, with the date each genre lands on, and a click to look at one.
        if #list > 0 then
            y = y + 4
            H.sectionAt(child, "GENRE ROTATION", y); y = y + 24
            local start = idx or 1
            local x = 0
            if not selGenre or selGenre == "" then selGenre = trim(d.genre) ~= "" and trim(d.genre) or list[1] end
            local up = MN.Upcoming(d)
            for k = 0, #up - 1 do
                local g = up[k + 1].genre
                local stampText = up[k + 1].at and ("  " .. MN.DateSpan(up[k + 1].at, up[k + 1].nights)) or ""
                local b = H.btn(child, (k == 0 and idx and "This week: " or "") .. g .. stampText, 0, function() selGenre = g; refresh() end)
                b:SetWidth(math.ceil(b.label:GetStringWidth() or 80) + 22)
                if x + b:GetWidth() > width - 10 then x = 0; y = y + 26 end
                b:SetPoint("TOPLEFT", x, -y)
                UI:SetSelected(b, g:lower() == tostring(selGenre):lower())
                x = x + b:GetWidth() + 6
            end
            y = y + 28
            local c = cands[tostring(selGenre):lower()]
            local watched = {}
            for _, h in ipairs(d.history) do
                if trim(h.genre):lower() == tostring(selGenre):lower() then
                    watched[#watched + 1] = (h.movie or "?") .. " (" .. date("%b %d", h.at or 0) .. ")"
                end
            end
            local look = MN.GenreLook(selGenre)
            local t = H.txt(child, hex(look) .. tostring(selGenre) .. "|r"
                .. GREY .. "   Submitted: |r" .. (c and table.concat(c.movies, ", ") or GREY .. "none typed in yet|r")
                .. GREY .. "   ·   Watched: |r" .. (#watched > 0 and table.concat(watched, ", ") or GREY .. "none yet|r"), 0, y, width - 8, 11)
            y = y + math.max(18, math.ceil(t:GetStringHeight() or 14) + 6)
        end

        -- The rules, folded away until wanted.
        do
            local db = EKO:DB()
            local open = db and db.movieRulesOpen
            local rb = H.btn(child, open and "Hide the rules" or "Show the rules", 0, function()
                local dbb = EKO:DB()
                if dbb then dbb.movieRulesOpen = not dbb.movieRulesOpen end
                refresh()
            end)
            rb:SetWidth(math.ceil(rb.label:GetStringWidth() or 90) + 22)
            rb:SetPoint("TOPLEFT", 0, -y)
            y = y + 26
            if open then
                for _, r in ipairs(RULES) do
                    local t = H.txt(child, GOLDC .. "•|r " .. r, 6, y, width - 20, 11)
                    y = y + math.max(16, math.ceil(t:GetStringHeight() or 14) + 3)
                end
                y = y + 4
            end
        end

        -- Officer buttons
        if isOfficer then
            y = y + 4
            H.sectionAt(child, "FOR OFFICERS", y); y = y + 24
            local x = 0
            local function add(label, onClick, two)
                local b = H.btn(child, label, 0, onClick)
                b:SetWidth(math.ceil(b.label:GetStringWidth() or 100) + 22)
                if x + b:GetWidth() > width - 10 then x = 0; y = y + 26 end
                b:SetPoint("TOPLEFT", x, -y)
                x = x + b:GetWidth() + 6
                if two then twoClick(b, label, two) end
                return b
            end
            officerActions(add, d, poll, list, idx)
            y = y + 32
        end

        -- Say you were there (honor system), for the movie we just watched.
        local latest = d.history[1]
        if latest then
            local state = MN.MyAttendance(latest)
            if state ~= "closed" and state ~= "none" then
                y = y + 4
                local names = MN.Attended(latest)
                H.sectionAt(child, "ATTENDED  ·  " .. tostring(latest.movie) .. "  (" .. #names .. ")", y); y = y + 24
                H.txt(child, GREY .. "Watched at least half? Honor system.|r", 0, y + 3, 230, 11)
                local b = H.btn(child, state == "yes" and "I was there (click to undo)" or "I was there", 0, function() MN.ToggleAttended(latest) end)
                b:SetWidth(math.ceil(b.label:GetStringWidth() or 100) + 22)
                b:SetPoint("TOPLEFT", 236, -y)
                UI:SetSelected(b, state == "yes")
                y = y + 30
                if #names > 0 then
                    local t = H.txt(child, GREY .. table.concat(names, ", ") .. "|r", 0, y, width - 8, 11)
                    y = y + math.max(18, math.ceil(t:GetStringHeight() or 14) + 6)
                end
            end
        end

        -- Rate the movie we just watched.
        local latestPoll = latest and pollById(latest.rate)
        if latestPoll and not GuildOS.Polls:IsClosed(latestPoll) then
            y = y + 4
            H.sectionAt(child, "RATE  ·  " .. tostring(latest.movie), y); y = y + 24
            local myKey = (function()
                local short1 = tostring(me):match("^([^-]+)") or me
                return GuildOS.GetPlayerKey and GuildOS:GetPlayerKey(short1, GetRealmName()) or me
            end)()
            local mineVote = latestPoll.votes and latestPoll.votes[myKey]
            H.txt(child, GREY .. "How was it? 1 is poor, 5 is great.|r", 0, y + 3, 230, 11)
            for i = 1, 5 do
                local b = H.btn(child, tostring(i), 0, function() GuildOS.Polls:Vote(latestPoll.id, i) end)
                b:SetWidth(34)
                b:SetPoint("TOPLEFT", 236 + (i - 1) * 40, -y)
                UI:SetSelected(b, mineVote == i)
            end
            y = y + 30
        end

        -- Numbers.
        local st = MN.Stats(d)
        if st then
            y = y + 4
            H.sectionAt(child, "MOVIE NIGHT IN NUMBERS", y); y = y + 24
            local parts = {
                string.format("%d nights watched", st.nights),
                string.format("%.1f Going on average", st.avgGoing),
            }
            if st.top and st.top.n > 0 then parts[#parts + 1] = string.format("most attended: %s (%d)", st.top.movie or "?", st.top.n) end
            if st.fav then parts[#parts + 1] = string.format("favourite genre: %s (%d)", st.fav.genre, st.fav.n) end
            if st.regular and st.regular.n > 1 then parts[#parts + 1] = string.format("most nights: %s (%d)", st.regular.name, st.regular.n) end
            local t = H.txt(child, GREY .. table.concat(parts, "   ·   ") .. "|r", 0, y, width - 8, 11)
            y = y + math.max(18, math.ceil(t:GetStringHeight() or 14) + 6)
        end

        -- The movie list as a wall of cards.
        y = y + 6
        H.sectionAt(child, string.format("MOVIES WE'VE WATCHED  ·  %d", #d.history), y); y = y + 26
        if #d.history == 0 then
            H.txt(child, "Nothing here yet. The first movie lands here once it has been watched.", 0, y, width, 12, C.textSoft)
            y = y + 22
        else
            local gap, minW = 8, 200
            local cols = math.max(1, math.floor((width - 8 + gap) / (minW + gap)))
            local cw = math.floor((width - 8 - (cols - 1) * gap) / cols)
            local rows = 0
            for i, h in ipairs(d.history) do
                local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
                rows = row + 1
                local look = MN.GenreLook(h.genre)
                local f = CreateFrame("Frame", nil, child, "BackdropTemplate")
                f:SetSize(cw, 70)
                f:SetPoint("TOPLEFT", col * (cw + gap), -(y + row * 78))
                f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                f:SetBackdropColor(0.08 + look[1] * 0.08, 0.06 + look[2] * 0.05, 0.07 + look[3] * 0.08, 0.95)
                f:SetBackdropBorderColor(look[1] * 0.8, look[2] * 0.8, look[3] * 0.8, 0.9)
                local accent = f:CreateTexture(nil, "ARTWORK")
                accent:SetWidth(4)
                accent:SetPoint("TOPLEFT", 1, -1); accent:SetPoint("BOTTOMLEFT", 1, 1)
                accent:SetColorTexture(look[1], look[2], look[3], 1)
                local name = UI:CreateText(f, h.movie or "?", 12, 1, 0.86, 0.35)
                name:SetPoint("TOPLEFT", 12, -8)
                name:SetWidth(cw - 20)
                name:SetJustifyH("LEFT")
                name:SetWordWrap(false)
                local sub = UI:CreateText(f, trim(h.genre) ~= "" and (h.genre .. "  ·  " .. date("%b %d, %Y", h.at or 0)) or date("%b %d, %Y", h.at or 0), 10, look[1], look[2], look[3])
                sub:SetPoint("TOPLEFT", 12, -28)
                sub:SetWidth(cw - 20); sub:SetJustifyH("LEFT"); sub:SetWordWrap(false)
                local avg, n = MN.RateAvg(h)
                local extra = string.format("%d Going", #(h.who or {})) .. (avg and string.format("   ·   %.1f/5 (%d)", avg, n) or "")
                local foot = UI:CreateText(f, extra, 10, 0.70, 0.66, 0.58)
                foot:SetPoint("TOPLEFT", 12, -46)
                foot:SetWidth(cw - 20); foot:SetJustifyH("LEFT"); foot:SetWordWrap(false)
            end
            y = y + rows * 78 + 4
        end
        child:SetHeight(y + 20)
    end

    -- The countdown line only needs its text changed, not the whole page built again.
    local ticker
    panel:HookScript("OnShow", function()
        GuildOS:SafeCall(refresh)
        if ticker then ticker:Cancel() end
        ticker = C_Timer.NewTicker(20, function()
            if not panel:IsShown() then return end
            if countFS and countD then
                local text, state = MN.Countdown(countD)
                if text and countFS.SetText then countFS:SetText(countFS.artFmt and countFS.artFmt(countD) or text) end
                if state ~= "soon" then GuildOS:SafeCall(refresh) end
            end
        end)
    end)
    panel:HookScript("OnHide", function()
        if ticker then ticker:Cancel(); ticker = nil end
    end)
    EKO.moviesRefresh = function()
        if panel:IsShown() then refresh() end
    end
    -- Votes, ratings and sign-ups arrive through Polls and Calendar: repaint when this page is open.
    if GuildOS.Polls and GuildOS.Polls.Refresh then
        hooksecurefunc(GuildOS.Polls, "Refresh", function() EKO.moviesRefresh() end)
    end
    if GuildOS.Calendar and GuildOS.Calendar.Refresh then
        hooksecurefunc(GuildOS.Calendar, "Refresh", function() EKO.moviesRefresh() end)
    end
    refresh()
    return refresh
end

----------------------------------------------------------------------
-- A reminder at login on the day, 15 minutes before for anyone who asked, and the calendar template
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
-- The Winter 2026 schedule Victoria set (Dec 9): put in once, by the Guild Master's client, while the rotation still has
-- no pinned dates. Officers change it afterwards in Edit movie night as always.
MN.SCHEDULE_2026 = "Comedy @ 2026-12-11 x2, Christmas @ 2026-12-24 x3 different, Horror @ 2027-01-02 x2, "
    .. "Sci-Fi & Fantasy @ 2027-01-08 x2, Anime @ 2027-01-16 x2, Action @ 2027-01-22 x2, Mystery @ 2027-01-30 x2, "
    .. "Musical @ 2027-02-05 x2"
function MN.ApplySchedule2026(force)
    local cur = MN.Get()
    if not force and tostring(cur.rotation or ""):find("@", 1, true) then return false end
    local comedyAt = time({ year = 2026, month = 12, day = 11, hour = 20, min = 0 })
    MN.Save(function(m)
        m.rotation = MN.SCHEDULE_2026
        if trim(m.genre):lower() == "comedy" or trim(m.genre) == "" then
            m.genre = "Comedy"
            m.at, m.nights, m.multi = comedyAt, 2, nil
        end
        local subs = MN.List(m.subs, 8)
        local has = {}
        for _, g in ipairs(subs) do has[g:lower()] = true end
        if not has.christmas then subs[#subs + 1] = "Christmas" end
        m.subs = table.concat(subs, ", ")
    end)
    GuildOS:Print("Movie Night: the schedule is in. Comedy Dec 11-12, Christmas Dec 24-26 (a movie a night), Horror Jan 2-3, "
        .. "Sci-Fi & Fantasy Jan 8-9, Anime Jan 16-17, Action Jan 22-23, Mystery Jan 30-31, Musical Feb 5-6.")
    if MN._refresh then GuildOS:SafeCall(MN._refresh) end
    return true
end

-- 1.51.62: an officer on an older OutlawOS can save Movie Night from their old copy and wipe the dates (their
-- version doesn't know them). The GM's client checks every minute until the schedule ends and puts them back,
-- naming whose save it was.
local SCHEDULE_END = 1802300400   -- 2027-02-10
local function healSchedule()
    if not (IsGuildLeader and IsGuildLeader() and EKO.SetShared) then return end
    if (GetServerTime and GetServerTime() or time()) > SCHEDULE_END then return end
    local db = EKO:DB()
    local rec = db and db.shared and db.shared.movie
    local who = rec and rec.by
    if MN.ApplySchedule2026(false) and who and who ~= "" then
        GuildOS:Print("Movie Night: " .. who .. "'s OutlawOS saved Movie Night without the dates (an older version?), "
            .. "so they're back now. Ask them to update OutlawOS.")
    end
end
-- 1.52.8: on Dec 10 an officer's OutlawOS saved Movie Night from a copy older than the Comedy vote and wiped the
-- date, the submissions and the running vote. The Guild Master's client puts back what it held at 13:21 that day,
-- once, if the submissions are still gone, and then stamps every field so an older copy can't wipe them again.
MN.RECOVER_1210 = {
    at = 1797123600,
    cands = "Comedy: UHF, Talladega Nights: The Ballad of Ricky Bobby, Tucker and Dale vs Evil, I Now Pronounce You Chuck and Larry, Grown Ups 2, Kicking & Screaming, Tropic Thunder, The Mask, The Princess Bride\
Horror: The Backrooms, Threads, Razorback, The Cabin in the Woods, A Quiet Place, Obsession",
    genre = "Comedy",
    history = {
        [1] = {
            at = 1796518800,
            genre = "Fantasy",
            movie = "Warcraft",
            rate = "6B17B6B8FCFA",
            seen = "6B198F2924AE",
            who = {
            },
        },
    },
    movie = "",
    nights = 2,
    prev = {
        at = 1796518800,
        genre = "Fantasy",
        movie = "Warcraft",
    },
    rotation = "Comedy @ 2026-12-11 x2, Christmas @ 2026-12-24 x3 different, Horror @ 2027-01-02 x2, Sci-Fi & Fantasy @ 2027-01-08 x2, Anime @ 2027-01-16 x2, Action @ 2027-01-22 x2, Mystery @ 2027-01-30 x2, Musical @ 2027-02-05 x2",
    subs = "Comedy, Horror, Christmas",
    votePoll = "6B1AED9E4C7F",
}

local function recoverAndSeal()
    if not (IsGuildLeader and IsGuildLeader() and EKO.SetShared) then return end
    local db = EKO:DB()
    if not db then return end
    local cur = MN.Get()
    local t = now()
    local d = copyOf(cur)
    local changed = false
    if not db.movieRecovered1210 and t < MN.RECOVER_1210.at + 3 * DAY then
        db.movieRecovered1210 = true
        if trim(cur.cands) == "" then
            for k, v in pairs(MN.RECOVER_1210) do
                if k == "history" then
                    if #(d.history or {}) < #v then d.history = v end
                else
                    d[k] = v
                end
            end
            changed = true
            GuildOS:Print("Movie Night: the Comedy date, submissions and vote are back (an older copy had wiped them).")
        end
    end
    if changed or type(d.fr) ~= "table" then
        local fr = {}
        for k in pairs(d) do if k ~= "fr" then fr[k] = t end end
        d.fr = fr
        EKO:SetShared("movie", d, "NORMAL")
        if MN._refresh then GuildOS:SafeCall(MN._refresh) end
    end
end

ev:SetScript("OnEvent", function()
    MN._loginAt = GetTime and GetTime() or 0
    C_Timer.After(45, function() GuildOS:SafeCall(recoverAndSeal) end)
    C_Timer.After(12, function()
        GuildOS:SafeCall(healSchedule)
        if C_Timer.NewTicker then
            C_Timer.NewTicker(60, function() GuildOS:SafeCall(healSchedule) end)
        end
    end)
    -- The template: made once for anyone who can make events, never over one they changed.
    C_Timer.After(20, function()
        GuildOS:SafeCall(function()
            local cal = GuildOS.Calendar
            if not (cal and cal.Templates and cal.SaveTemplate and GuildOS.MayCreateEvents and GuildOS:MayCreateEvents()) then return end
            local db = EKO:DB()
            if not db or db.movieTemplateMade then return end
            db.movieTemplateMade = true
            if cal:Templates()["Movie Night"] then return end
            cal:SaveTemplate("Movie Night", {
                kind = "SOCIAL",
                note = "Watching together in Discord. Mics are off during the movie and on at intermission. Check #movie-night-rules.",
                extra = { noRole = true, remind = 3600, location = "Discord voice channel" },
            })
        end)
    end)
    -- The reminder: once for each start time, from a few hours before until the movie has run a while.
    C_Timer.After(50, function()
        GuildOS:SafeCall(function()
            local db = EKO:DB()
            if not db then return end
            local d = MN.View(MN.Get())
            if not d.at then return end
            local delta = d.at - now()
            if delta < -2 * 3600 or delta > 18 * 3600 then return end
            if db.movieToastFor == d.at then return end
            db.movieToastFor = d.at
            local head = MN.Headline(d) or "Movie Night"
            local msg = string.format("Movie Night %s: %s, %s. Join us in Discord!", delta < 0 and "has started" or "tonight", head, MN.WhenText(d) or "")
            GuildOS:Print(msg)
            if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(msg, 1, 0.84, 0.32) end
        end)
    end)
    -- "Remind me 15 min before": a light check twice a minute, once a start time.
    C_Timer.NewTicker(30, function()
        GuildOS:SafeCall(function()
            local db = EKO:DB()
            if not db or not db.movieRemind then return end
            local d = MN.View(MN.Get())
            if d.at ~= db.movieRemind then
                if d.at and d.at > db.movieRemind then db.movieRemind = nil end
                return
            end
            local delta = d.at - now()
            if delta > 15 * 60 or delta < -10 * 60 or db.movieRemindFired == d.at then return end
            db.movieRemindFired = d.at
            local msg = string.format("Movie Night %s: %s. Hop in the Discord voice channel!", delta <= 0 and "is starting" or ("starts in " .. span(delta)), MN.Headline(d) or "tonight")
            GuildOS:Print(msg)
            if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(msg, 1, 0.84, 0.32) end
            if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then pcall(PlaySound, SOUNDKIT.READY_CHECK) end
        end)
    end)
end)

----------------------------------------------------------------------
-- Self-tests (/outlawos test)
----------------------------------------------------------------------
if GuildOS.SelfTest and GuildOS.SelfTest.Register then
    GuildOS.SelfTest:Register("movie.rotation", function()
        local list, idx, nxt = MN.Rotation({ genre = "Comedy", rotation = "Fantasy, Comedy, Horror" })
        assert(#list == 3 and idx == 2 and nxt == "Horror", "rotation")
        local _, i2, n2 = MN.Rotation({ genre = "Horror", rotation = "Fantasy, Comedy, Horror" })
        assert(i2 == 3 and n2 == "Fantasy", "wraps")
    end)
    GuildOS.SelfTest:Register("movie.history_roundtrip", function()
        local h = MN.ParseHistory("2026-12-06 | Fantasy | Warcraft | Ann, Bob-X\n2026-12-13 | Comedy | Superbad |")
        assert(#h == 2 and h[1].movie == "Superbad" and h[2].who[2] == "Bob", "history")
    end)
    GuildOS.SelfTest:Register("movie.history_keeps_rating", function()
        local old = { { movie = "Warcraft", genre = "Fantasy", at = time({ year = 2026, month = 12, day = 6, hour = 20, min = 0 }), rate = "ABC" } }
        local h = MN.ParseHistory("2026-12-06 | Fantasy | Warcraft | Ann", old)
        assert(h[1].rate == "ABC", "rating poll kept when the list is edited")
    end)
    GuildOS.SelfTest:Register("movie.cands", function()
        local t = MN.ParseCands("Comedy: Superbad, Airplane\nHorror: \nComedy: Dup\nHorror: Alien")
        local c = MN.Cands({ cands = t })
        assert(#c.comedy.movies == 2 and #c.horror.movies == 1 and not t:find("Dup"), "cands")
    end)
    GuildOS.SelfTest:Register("movie.countdown", function()
        local at = 1000000
        assert(select(2, MN.Countdown({ at = at }, at - 3 * DAY)) == "soon", "soon")
        assert(select(2, MN.Countdown({ at = at }, at - 600)) == "today", "today")
        assert(select(2, MN.Countdown({ at = at }, at + 600)) == "live", "live")
        assert(select(2, MN.Countdown({ at = at }, at + 5 * 3600)) == "past", "past")
        assert(MN.Span(3 * DAY + 4 * 3600) == "3d 4h" and MN.Span(5 * 3600 + 720) == "5h 12m", "span")
    end)
    GuildOS.SelfTest:Register("movie.stats", function()
        local s = MN.Stats({ history = {
            { movie = "A", genre = "Comedy", who = { "Ann", "Bob" } },
            { movie = "B", genre = "Comedy", who = { "Ann" } },
            { movie = "C", genre = "Horror", who = { "Ann", "Bob", "Cy" } },
        } })
        assert(s.nights == 3 and s.top.movie == "C" and s.fav.genre == "Comedy" and s.regular.name == "Ann" and s.regular.n == 3, "stats")
    end)
    GuildOS.SelfTest:Register("movie.tally", function()
        local _, total, best = MN.Tally({ options = { "A", "B", "C" }, votes = { x = 2, y = 2, z = 3 } })
        assert(total == 3 and best == 2, "leader")
        assert(select(3, MN.Tally({ options = { "A" }, votes = {} })) == nil, "no votes, no leader")
    end)
    GuildOS.SelfTest:Register("movie.nights", function()
        local at = time({ year = 2026, month = 12, day = 24, hour = 20, min = 0 })
        local d = { genre = "Christmas", movie = "Elf; Home Alone; Die Hard", at = at, nights = 3, multi = true }
        assert(#MN.Movies(d) == 3 and MN.Movies(d)[3] == "Die Hard", "movies split")
        assert(#MN.Movies({ movie = "A; B" }) == 1, "one night keeps the whole title")
        assert(date("%d %H:%M", MN.NightAt(d, 2)) == "25 20:00" and date("%d %H:%M", MN.NightAt(d, 3)) == "26 20:00", "night times")
        local v = MN.View(d, at - DAY)
        assert(v.night == 1 and v.movie == "Elf" and v.at == at, "before night 1")
        v = MN.View(d, at + 5 * 3600)
        assert(v.night == 2 and v.movie == "Home Alone" and v.at == MN.NightAt(d, 2), "after night 1")
        v = MN.View(d, MN.NightAt(d, 3) + 600)
        assert(v.night == 3 and v.movie == "Die Hard" and select(2, MN.Countdown(v, MN.NightAt(d, 3) + 600)) == "live", "night 3 live")
        assert(MN.View(v) == v and MN.View({ movie = "X" }).night == nil, "view once, one night untouched")
        local p = MN.ParseEdit("Genre: Christmas\nMovie: Elf; Home Alone; Die Hard; Extra\nStarts: 2026-12-24 20:00\nNights: 3 different\nSubmissions open: Christmas\nRotation: Comedy, Christmas")
        assert(p.nights == 3 and p.multi and p.movie == "Elf; Home Alone; Die Hard" and p.at == at, "edit text")
        local same = { genre = "Comedy", movie = "Superbad", at = at, nights = 2 }
        assert(not MN.Multi(same) and MN.MovieFor(same, 2) == "Superbad" and MN.View(same, at + 5 * 3600).movie == "Superbad", "one movie both nights")
        assert(MN.View(same, at + 5 * 3600).night == 2 and MN.DiscordPost(same):find("shown on every night", 1, true), "same-movie post")
        local p2 = MN.ParseEdit("Movie: Superbad; the sequel\nNights: 2")
        assert(p2.nights == 2 and not p2.multi and p2.movie == "Superbad; the sequel", "one title kept whole")
        local _, pat, pn, pm = MN.ParsePlan("Christmas @ 2026-12-24 x3 different")
        assert(pat == at and pn == 3 and pm, "plan, different")
        assert(select(4, MN.ParsePlan("Comedy @ 2026-12-11 x2")) == nil, "plan, same movie")
        assert(MN.GenreLook("Sci-Fi & Fantasy") == MN.GenreLook("sci-fi"), "first word look")
        assert(MN.ParseEdit("Movie: A, B\nNights:").nights == 1, "nights default 1")
        local order = MN.Ranked({ options = { "A", "B", "C", "D" }, votes = { x = 2, y = 3, z = 3, w = 2, q = 4 } })
        assert(order[1] == 2 and order[2] == 3 and order[3] == 4 and #order == 3, "ranked")
        local post = MN.DiscordPost(d)
        assert(post:find("Night 3: **Die Hard**", 1, true) and post:find("3 nights", 1, true), "post")
        assert(MN.Headline(MN.View(d, at - DAY)) == "Elf (Christmas, night 1 of 3)", "headline")
    end)
    GuildOS.SelfTest:Register("movie.rotation_dates", function()
        local at = time({ year = 2026, month = 12, day = 12, hour = 20, min = 0 })
        local d = { genre = "Comedy", at = at, rotation = "Fantasy, Comedy, Christmas @ 2026-12-24 x3, Horror" }
        local names, idx, nxt, raw = MN.Rotation(d)
        assert(names[3] == "Christmas" and idx == 2 and nxt == "Christmas" and raw[3]:find("@", 1, true), "names without the date")
        local up = MN.Upcoming(d)
        assert(#up == 4 and up[1].genre == "Comedy" and up[1].at == at and up[1].current, "this week")
        assert(up[2].genre == "Christmas" and date("%Y-%m-%d %H:%M", up[2].at) == "2026-12-24 20:00" and up[2].nights == 3, "pinned")
        assert(up[3].genre == "Horror" and date("%Y-%m-%d", up[3].at) == "2026-12-31", "a week after the pinned one")
        assert(up[4].genre == "Fantasy" and date("%Y-%m-%d", up[4].at) == "2027-01-07", "and on")
        assert(MN.DateSpan(up[2].at, 3) == "Dec 24\226\128\14726", "span")
        local p = MN.ParseEdit("Rotation: Fantasy, Comedy, Christmas @ 2026-12-24 x3, Horror")
        assert(p.rotation == "Fantasy, Comedy, Christmas @ 2026-12-24 x3, Horror", "edit keeps the pin")
    end)
    GuildOS.SelfTest:Register("movie.attended", function()
        local old = GuildOS.Polls
        local list = { S1 = { id = "S1", options = { MN.SEEN_YES, MN.SEEN_NO }, votes = { ["Ann-Realm"] = 1, ["Bob-Realm"] = 2, ["Cid-Realm"] = 1 } } }
        GuildOS.Polls = { GetList = function() return list end, IsClosed = function() return false end }
        local ok, err = pcall(function()
            local names, set = MN.Attended({ seen = "S1" })
            assert(#names == 2 and names[1] == "Ann" and names[2] == "Cid" and set.cid and not set.bob, "attended names")
            assert(#MN.Attended({}) == 0, "no poll, nobody")
            local h = MN.ParseHistory("2026-12-05 | Fantasy | Warcraft | Ann", { { at = time({ year = 2026, month = 12, day = 5, hour = 20 }), movie = "Warcraft", seen = "S1", rate = "R1" } })
            assert(h[1].seen == "S1" and h[1].rate == "R1", "edit keeps the attendance poll")
        end)
        GuildOS.Polls = old
        assert(ok, err)
    end)
    GuildOS.SelfTest:Register("movie.discord_post", function()
        local p = MN.DiscordPost({ genre = "Comedy", movie = "Superbad", at = 1800000000, subs = "Horror" })
        assert(p:find("<t:1800000000:F>", 1, true) and p:find("Superbad", 1, true) and #p < 4000, "post")
    end)
end
