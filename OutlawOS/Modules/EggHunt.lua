----------------------------------------------------------------------
-- OutlawOS - Outlaws' Egg Hunt (Noblegarden, Mar 20 to Mar 29, 2027)
--
-- Four things to do, each held by every member's OutlawOS and passed on, so nothing needs a host online:
--   Golden Eggs     one riddle a day for 10 days. Go to the spot and press Claim Egg: OutlawOS checks the map
--                   position against the spot an officer recorded there (/egg spot <day>). The spots travel as
--                   hashes of small map cells, so the answer can't be read off the record. A riddle opens on its
--                   day and stays open until the event closes. Officers can hand out a find by hand
--                   (/egg award <name> <day>) for a spot that can't be checked.
--   Egg Basket      give up to 6 painted eggs to guildmates (one each, a 60-character note). They stay sealed
--                   until Easter Sunday (Mar 28), then crack open: the sender, the note and a prize inside. Every
--                   egg traded fills the Guild Egg Basket (150, 300, 500).
--   Spring Garden   water your plant once a day; 7 days of water and it blooms.
--   Bunny Ears Night  the guild photo in Goldshire on Easter Sunday (a calendar event; officers hand out its keepsake).
-- Closing raffle (5g / 3g / 1g; 7g / 4g / 2g at 300 eggs in the basket, plus a 4th place of 1g at 500): one entry per
-- golden egg, one for trading 3 eggs, one for a bloomed garden. Drawn by an officer's client after it closes.
-- Leadership takes part but can't win.
--
-- Wire: SyncService domain "egghunt", guild only. Every act is about its sender: "find", "egg", "open", "water",
-- "mine". "award" and "draw" are kept only from an officer. "pull" and "snap" as the other festivals.
-- The spots are the officers' shared record "eggspots" (UI/EKO.lua), caught up at login like the others.
----------------------------------------------------------------------
local EH = {}
GuildOS.EggHunt = EH

EH.YEAR = 2027
-- On the server's clock (Central). US summer time starts Mar 14, so these are 5 hours ahead of UTC midnights.
EH.SHOW_FROM  = 1805518800   -- Sat Mar 20 2027 00:00 server: the tab appears, day 1
EH.EASTER_AT  = 1806210000   -- Sun Mar 28 00:00 server: the eggs in the basket open
EH.BUNNY_AT   = 1806282000   -- Sun Mar 28, 8 PM server (9 PM Eastern): Bunny Ears Night in Goldshire
EH.CLOSE_AT   = 1806382800   -- Tue Mar 30 00:00 server: everything closes (the end of Mon Mar 29)
EH.SHOW_UNTIL = 1806987600   -- Tue Apr 6 00:00 server: the tab goes (keepsakes stay)
EH.DAYS = 10
EH.MAX_EGGS = 6
EH.NOTE_MAX = 60
EH.WATER_DAYS = 7
EH.CELL = 250          -- the map is cut into 250 x 250 cells for the spot check
EH.RADIUS = 3          -- cells around the spot that count (about 10 to 15 yards in a classic zone)
EH.TIERS = { 150, 300, 500 }
EH.BUNNY_PLACE = "Goldshire, Elwynn Forest"

-- The riddles: the text only. Where each one is lives in the officers' "eggspots" record.
EH.RIDDLES = {
    { tier = "Easy",   zone = "Elwynn Forest",
      text = "Orange and round, though it isn't fall, they grow on a farm east of the Stormwind wall. Search where the gourds sit fat in the sun. The pumpkins are hiding an egg, just one." },
    { tier = "Easy",   zone = "Loch Modan",
      text = "The dwarves built a wall to hold back a lake, taller than towers and too strong to break. Walk the gray stone where the waters stand still, and look for the egg on the top of the hill." },
    { tier = "Easy",   zone = "Teldrassil",
      text = "High in the branches of the World Tree's crown, a quiet lake shimmers where moonlight comes down. Follow the road from the village of stars, and look by the water where the night elves are." },
    { tier = "Easy",   zone = "Westfall",
      text = "A family stayed when the Defias came through, with scarecrows and pumpkins and a lot of work to do. Their farm feeds the hill where the People's Militia stands. Look in their fields for an egg in the sands." },
    { tier = "Medium", zone = "Redridge Mountains",
      text = "The orcs broke it in half and it was never made whole. It reaches out over the lake but can't finish its goal. Stand at the end where the stone road stops, by the town of fishermen and old lantern shops." },
    { tier = "Medium", zone = "Duskwood",
      text = "Where the ravens keep watch and the dead don't sleep, the gravestones are crooked and the shadows run deep. North of Darkshire, past the gate made of bone, an egg waits alone with the stones." },
    { tier = "Medium", zone = "Wetlands",
      text = "Two halves of a bridge over a canyon so wide, the dwarves built it to join the lands on each side. Half of it fell, but the stones still stand tall. Find the egg at the edge, and try not to fall." },
    { tier = "Medium", zone = "Arathi Highlands",
      text = "A kingdom of humans once ruled from these walls. Now ogres and bandits roam through its halls. Stand at the gates of the keep in the south, and the egg will be waiting right by its mouth." },
    { tier = "Hard",   zone = "Stranglethorn Vale",
      text = "Trolls built a ring where the bravest would fight. Every three hours a chest drops in the ring, day or night. Climb down to the sand where the gladiators stood, and claim what you find, if you're quick and you're good." },
    { tier = "Hard",   zone = "Un'Goro Crater",
      text = "Dinosaurs lay their eggs in this valley of steam, but the hottest one's hidden where the fire spirits gleam. Climb the burning mountain in the crater's heart, and stand on the top where the lava flows start." },
}

EH.DESIGNS = { "spring", "sunny", "starry", "outlaw", "bunny", "carrot", "heart", "swirl" }
EH.DESIGN_NAME = { spring = "Spring Bloom", sunny = "Sunny", starry = "Starry Night", outlaw = "Outlaw",
    bunny = "Bunny", carrot = "Carrot", heart = "Heart", swirl = "Gold Swirl" }
local DESIGN_SET = {}
for _, d in ipairs(EH.DESIGNS) do DESIGN_SET[d] = true end
EH.DESIGN_SET = DESIGN_SET
EH.PRIZES_INSIDE = { "a chocolate bunny", "a crunchy carrot", "a tiny chick that peeps", "a handful of confetti",
    "a shiny copper coin", "a spring flower", "a jellybean, slightly squished", "a note that says 'You're an Outlaw!'",
    "a lucky clover", "a sugar egg with a window", "a feather from a very proud rooster", "absolutely nothing. It was a decoy" }

local listeners = {}
function EH:Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    if GuildOS.Keepsakes and GuildOS.Keepsakes.Forget then pcall(GuildOS.Keepsakes.Forget, GuildOS.Keepsakes) end
    for _, fn in ipairs(listeners) do pcall(fn) end
end
EH.Changed = changed

EH.clockShift = 0
function EH:Now() return ((GetServerTime and GetServerTime()) or time()) + (self.clockShift or 0) end

local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^-]+)") or n
end
local function keyOf(n) local s = short(n); return s and s:lower() or nil end
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) end
EH.Me, EH.KeyOf = me, keyOf
local function clip(s, n)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[|%c]", "")
    if s == "" then return nil end
    return s:sub(1, n)
end
local function num(v) v = tonumber(v); if v and v == v and v ~= math.huge and v ~= -math.huge then return v end end
local function cleanText(raw, max)
    local LN = GuildOS.LunarNewYear
    if LN and LN.CleanText then return LN.CleanText(raw, max) end
    if type(raw) ~= "string" then return false, "That text cannot be sent." end
    return true, raw:sub(1, max)
end
local function fnv(s)
    local LN = GuildOS.LunarNewYear
    if LN and LN.Fnv then return LN.Fnv(s) end
    local h = 0
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end
    return h
end
local function myClass() return select(2, UnitClass("player")) end

function EH:Store()
    if self.demo then return self.demo end
    local db = GuildOS.db
    if not db then return { finds = {}, eggs = {}, opens = {}, water = {}, names = {} } end
    db.egghunt = db.egghunt or {}
    local s = db.egghunt[self.YEAR]
    if not s then s = {}; db.egghunt[self.YEAR] = s end
    s.finds, s.eggs, s.opens, s.water, s.names = s.finds or {}, s.eggs or {}, s.opens or {}, s.water or {}, s.names or {}
    return s
end

----------------------------------------------------------------------
-- Phases
----------------------------------------------------------------------
function EH:Visible()
    local t = self:Now()
    return self.demo ~= nil or (t >= self.SHOW_FROM and t < self.SHOW_UNTIL)
end
function EH:Open() local t = self:Now(); return t >= self.SHOW_FROM and t < self.CLOSE_AT end
function EH:Closed() return self:Now() >= self.CLOSE_AT end
function EH:Easter() return self:Now() >= self.EASTER_AT end
function EH:Day(t)
    t = t or self:Now()
    if t < self.SHOW_FROM or t >= self.CLOSE_AT then return nil end
    return math.floor((t - self.SHOW_FROM) / 86400) + 1
end
function EH:DayStart(d) return self.SHOW_FROM + (d - 1) * 86400 end
function EH:Unlocked(d) local today = self:Day(); return today ~= nil and d <= today end

----------------------------------------------------------------------
-- Merges (each about its sender)
----------------------------------------------------------------------
local SKEW = 180
local function takeName(k, fn, fc)
    fn, fc = clip(fn, 48), clip(fc, 16)
    if fn then EH:Store().names[k] = { fn = fn, fc = fc } end
end
local function takeFind(k, d, at, by)
    d, at = num(d), num(at)
    if type(k) ~= "string" or #k > 48 or not d or d ~= math.floor(d) or d < 1 or d > EH.DAYS or not at then return false end
    if at < EH:DayStart(d) - SKEW or at >= EH.CLOSE_AT + SKEW then return false end
    local s = EH:Store()
    s.finds[k] = s.finds[k] or {}
    local cur = s.finds[k][d]
    if cur and cur.at <= at then return false end
    s.finds[k][d] = { at = at, by = clip(by, 48) }
    return true
end
local function takeEgg(from, to, e)
    if type(from) ~= "string" or type(to) ~= "string" or type(e) ~= "table" or from == to or #from > 48 or #to > 48 then return false end
    local at = num(e.at)
    if not at or at < EH.SHOW_FROM - SKEW or at >= EH.CLOSE_AT + SKEW or not DESIGN_SET[e.d] then return false end
    local ok, note = cleanText(e.n, EH.NOTE_MAX)
    if not ok then return false end
    local s = EH:Store()
    s.eggs[from] = s.eggs[from] or {}
    local mine = s.eggs[from]
    if mine[to] then return false end
    local n = 0
    for _ in pairs(mine) do n = n + 1 end
    if n >= EH.MAX_EGGS then return false end
    mine[to] = { d = e.d, n = note, at = at, fn = clip(e.fn, 48), tn = clip(e.tn, 48), fc = clip(e.fc, 16) }
    return true
end
local function takeOpen(recv, from, at)
    at = num(at)
    if type(recv) ~= "string" or type(from) ~= "string" or not at or at < EH.EASTER_AT - SKEW then return false end
    local s = EH:Store()
    s.opens[recv] = s.opens[recv] or {}
    if s.opens[recv][from] then return false end
    s.opens[recv][from] = at
    return true
end
local function takeWater(k, d, at)
    d, at = num(d), num(at)
    if type(k) ~= "string" or #k > 48 or not d or d ~= math.floor(d) or d < 1 or d > EH.DAYS or not at then return false end
    if at < EH:DayStart(d) - SKEW or at >= EH:DayStart(d) + 86400 + SKEW then return false end
    local s = EH:Store()
    s.water[k] = s.water[k] or {}
    if s.water[k][d] then return false end
    s.water[k][d] = at
    return true
end
local function takeDraw(d)
    if type(d) ~= "table" then return false end
    local at, by = num(d.at), clip(d.by, 48)
    if not (at and by) or at < EH.CLOSE_AT or type(d.w) ~= "table" then return false end
    local w, wn, p = {}, {}, {}
    for i = 1, 4 do
        local k = clip(d.w[i], 48)
        if k then
            w[i] = k:lower(); wn[i] = clip(type(d.wn) == "table" and d.wn[i], 48) or k
            p[i] = num(type(d.p) == "table" and d.p[i]) or 0
        end
    end
    local s = EH:Store()
    if s.draw and s.draw.at <= at then return false end
    s.draw = { w = w, wn = wn, p = p, at = at, by = by, n = num(d.n) or 0 }
    return true
end
EH._take = { find = takeFind, egg = takeEgg, open = takeOpen, water = takeWater, draw = takeDraw }

local function publish(act, data)
    if EH.demo or not GuildOS.SyncService then return end
    GuildOS.SyncService:Publish("egghunt", act, data, { priority = "NORMAL" })
end

----------------------------------------------------------------------
-- The spots (officers' shared record "eggspots": { ["<day>"] = { z = zone, h = "hex,hex,...", at, by } })
----------------------------------------------------------------------
local function cellHash(d, zone, cx, cy)
    return string.format("%08x", fnv("egg|" .. EH.YEAR .. "|" .. d .. "|" .. tostring(zone):lower() .. "|" .. cx .. "|" .. cy))
end
function EH:Spots()
    if self.demo then return self.demo.spots or {} end
    local E = GuildOS.EKO
    local rec = E and E.GetShared and E:GetShared("eggspots")
    return type(rec) == "table" and rec or {}
end
function EH:SpotSet(d)
    local s = self:Spots()[tostring(d)]
    return type(s) == "table" and type(s.h) == "string" and type(s.z) == "string" and s or nil
end

-- Where the player stands: the zone's name and the cell, or nil.
function EH:Here()
    if self.demoHere then return self.demoHere.z, self.demoHere.x, self.demoHere.y end
    local C = GuildOS.Compat
    local map = C and C.GetBestMapForUnit and C.GetBestMapForUnit("player")
    if not map then return nil end
    local x, y = C.GetPlayerMapPosition(map, "player")
    x, y = tonumber(x), tonumber(y)
    if not x or not y or (x == 0 and y == 0) then return nil end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local zone = (info and info.name) or (GetZoneText and GetZoneText())
    if not zone then return nil end
    return zone, math.floor(x * self.CELL), math.floor(y * self.CELL)
end

-- An officer records day d's spot where they stand.
function EH:RecordSpot(d)
    d = tonumber(d)
    if not d or not self.RIDDLES[d] then return false, "Which day? /egg spot 1 to 10" end
    if not (GuildOS:IsOfficer() or self.demo) then return false, "Only officers can set the egg spots." end
    local zone, cx, cy = self:Here()
    if not zone then return false, "OutlawOS can't read your position here (inside a building or an instance?). Step outside, or hand out finds with /egg award." end
    local hs = {}
    for dx = -self.RADIUS, self.RADIUS do
        for dy = -self.RADIUS, self.RADIUS do
            if dx * dx + dy * dy <= self.RADIUS * self.RADIUS then hs[#hs + 1] = cellHash(d, zone, cx + dx, cy + dy) end
        end
    end
    local all = {}
    for k, v in pairs(self:Spots()) do all[k] = v end
    all[tostring(d)] = { z = zone, h = table.concat(hs, ","), at = self:Now(), by = me() }
    if self.demo then self.demo.spots = all
    else
        local E = GuildOS.EKO
        if not (E and E.SetShared and E:SetShared("eggspots", all, "NORMAL")) then return false, "Couldn't save the spot." end
    end
    changed()
    return true, zone
end

function EH:AtSpot(d)
    local spot = self:SpotSet(d)
    if not spot then return nil end
    local zone, cx, cy = self:Here()
    if not zone or zone:lower() ~= spot.z:lower() then return false end
    local h = cellHash(d, zone, cx, cy)
    return (("," .. spot.h .. ","):find("," .. h .. ",", 1, true)) ~= nil
end

----------------------------------------------------------------------
-- Doing things
----------------------------------------------------------------------
function EH:Found(k) return self:Store().finds[k or keyOf(me())] or {} end
function EH:FoundCount(k) local n = 0; for _ in pairs(self:Found(k)) do n = n + 1 end; return n end

function EH:Claim(d)
    if not self:Open() then return false, self:Closed() and "The Egg Hunt is over." or "The Egg Hunt starts Mar 20." end
    if not self:Unlocked(d) then return false, "That riddle isn't open yet." end
    if self:Found()[d] then return false, "You already found this egg!" end
    local at = self:AtSpot(d)
    if at == nil then return false, "This egg's spot hasn't been set yet. Check back soon!" end
    if not at then return false, "No egg here. Keep looking!" end
    local k, t = keyOf(me()), self:Now()
    takeName(k, me(), myClass())
    if not takeFind(k, d, t) then return false, "That egg couldn't be claimed." end
    publish("find", { k = k, d = d, at = t, fn = me(), fc = myClass() })
    changed()
    return true
end

-- An officer hands out a find by hand.
function EH:Award(name, d)
    d = tonumber(d)
    if not (GuildOS:IsOfficer() or self.demo) then return false, "Only officers can hand out eggs." end
    if not d or not self.RIDDLES[d] then return false, "/egg award <name> <day 1 to 10>" end
    local LN = GuildOS.LunarNewYear
    local full, cls = name, nil
    if LN and LN.Guildmate then full, cls = LN:Guildmate(name) end
    if not full then return false, "That name isn't in the guild." end
    local k, t = keyOf(full), math.max(self:Now(), self:DayStart(d))
    if t >= self.CLOSE_AT then t = self.CLOSE_AT - 1 end
    takeName(k, full, cls)
    if not takeFind(k, d, t, me()) then return false, full .. " already has that egg." end
    publish("award", { k = k, d = d, at = t, fn = full, fc = cls })
    changed()
    return true, full
end

function EH:Sent() return self:Store().eggs[keyOf(me())] or {} end
function EH:SentCount() local n = 0; for _ in pairs(self:Sent()) do n = n + 1 end; return n end
function EH:SendEgg(to, design, note)
    if not self:Open() then return false, self:Closed() and "The Egg Hunt is over." or "Eggs can be given from Mar 20." end
    local LN = GuildOS.LunarNewYear
    local name, cls
    if self.demo then name, cls = to, "MAGE"
    elseif LN and LN.Guildmate then name, cls = LN:Guildmate(to) end
    if not name or name == "" then return false, "That name isn't in the guild." end
    local from, tk = keyOf(me()), keyOf(name)
    if tk == from then return false, "Give this one to someone else!" end
    if not DESIGN_SET[design] then return false, "Pick an egg." end
    local ok, text = cleanText(note, self.NOTE_MAX)
    if not ok then return false, text end
    if self:Sent()[tk] then return false, "You already gave " .. name .. " an egg." end
    if self:SentCount() >= self.MAX_EGGS then return false, "You've given all " .. self.MAX_EGGS .. " eggs." end
    local e = { d = design, n = text, at = self:Now(), fn = me(), tn = name, fc = myClass() }
    if not takeEgg(from, tk, e) then return false, "That egg couldn't be given." end
    publish("egg", { k = from, to = tk, e = e })
    changed()
    return true, name
end

-- The eggs this character got: { from, name, cls, d, n, at, opened, prize }. Sealed until Easter: no name or note.
function EH:Basket(k)
    k = k or keyOf(me())
    local s, out = self:Store(), {}
    local opens = s.opens[k] or {}
    local easter = self:Easter()
    for from, list in pairs(s.eggs) do
        local e = type(list) == "table" and list[k]
        if e then
            out[#out + 1] = { from = from, d = e.d, at = e.at, opened = opens[from],
                name = easter and (e.fn or from) or nil, cls = easter and e.fc or nil, n = easter and e.n or nil,
                prize = self.PRIZES_INSIDE[(fnv(from .. ">" .. k) % #self.PRIZES_INSIDE) + 1] }
        end
    end
    table.sort(out, function(a, b)
        if (a.opened ~= nil) ~= (b.opened ~= nil) then return a.opened == nil end
        return (a.at or 0) < (b.at or 0)
    end)
    return out
end
function EH:SealedCount() local n = 0; for _, e in ipairs(self:Basket()) do if not e.opened then n = n + 1 end end; return n end
function EH:OpenEgg(from)
    if not self:Easter() then return nil end
    local k = keyOf(me())
    local e = self:Store().eggs[from] and self:Store().eggs[from][k]
    if not e then return nil end
    local t = self:Now()
    if takeOpen(k, from, t) then publish("open", { k = k, from = from, at = t }) end
    changed()
    return e
end
function EH:GuildEggs()
    local n = 0
    for _, list in pairs(self:Store().eggs) do for _ in pairs(list) do n = n + 1 end end
    return n
end
function EH:TierReached(i) return self:GuildEggs() >= self.TIERS[i] end

function EH:Watered(k) return self:Store().water[k or keyOf(me())] or {} end
function EH:WaterCount(k) local n = 0; for _ in pairs(self:Watered(k)) do n = n + 1 end; return n end
function EH:CanWater() local d = self:Day(); return d ~= nil and not self:Watered()[d] and self:WaterCount() < self.WATER_DAYS end
function EH:Water()
    local d = self:Day()
    if not d then return false, self:Closed() and "The garden closed with the Egg Hunt." or "The garden opens Mar 20." end
    if self:Watered()[d] then return false, "Already watered today. Come back tomorrow!" end
    if self:WaterCount() >= self.WATER_DAYS then return false, "Your plant is in full bloom!" end
    local k, t = keyOf(me()), self:Now()
    takeName(k, me(), myClass())
    if not takeWater(k, d, t) then return false, "Couldn't water it." end
    publish("water", { k = k, d = d, at = t, fn = me(), fc = myClass() })
    changed()
    return true
end
-- 0 seed, 1 sprout, 2 leaves, 3 bud, 4 bloom: the art's stage (1 to 5) for a count of waterings.
function EH:PlantStage(n)
    n = n or self:WaterCount()
    if n >= self.WATER_DAYS then return 5 elseif n >= 5 then return 4 elseif n >= 3 then return 3 elseif n >= 1 then return 2 end
    return 1
end

----------------------------------------------------------------------
-- Reading the event
----------------------------------------------------------------------
function EH:NameOf(k)
    local n = self:Store().names[k]
    return (n and n.fn) or k, n and n.fc
end
-- First finders of day d: { k, name, cls, at }, earliest first.
function EH:Finders(d)
    local out = {}
    for k, list in pairs(self:Store().finds) do
        local f = type(list) == "table" and list[d]
        if f then local n, c = self:NameOf(k); out[#out + 1] = { k = k, name = n, cls = c, at = f.at } end
    end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.k < b.k end)
    return out
end
function EH:Entries(k)
    k = k or keyOf(me())
    local n = self:FoundCount(k)
    local sent = 0
    for _ in pairs(self:Store().eggs[k] or {}) do sent = sent + 1 end
    if sent >= 3 then n = n + 1 end
    if self:WaterCount(k) >= self.WATER_DAYS then n = n + 1 end
    return n
end
function EH:Goals(k)
    k = k or keyOf(me())
    local sent = 0
    for _ in pairs(self:Store().eggs[k] or {}) do sent = sent + 1 end
    return { found = self:FoundCount(k), sent = sent, water = self:WaterCount(k), bunny = self:Now() >= self.BUNNY_AT }
end
function EH:Prizes()
    local p = self:TierReached(2) and { 700, 400, 200 } or { 500, 300, 100 }
    if self:TierReached(3) then p[4] = 100 end
    return p
end
-- When a keepsake was earned (for Modules/Keepsakes.lua).
function EH:FirstSent(k)
    local first
    for _, e in pairs(self:Store().eggs[k] or {}) do if not first or e.at < first then first = e.at end end
    return first
end
function EH:FindAt(k, n)   -- the time of this character's n-th egg
    local ts = {}
    for _, f in pairs(self:Found(k)) do ts[#ts + 1] = f.at end
    table.sort(ts)
    return ts[n]
end
function EH:BloomAt(k)
    local ts = {}
    for _, at in pairs(self:Watered(k)) do ts[#ts + 1] = at end
    table.sort(ts)
    return ts[self.WATER_DAYS]
end

----------------------------------------------------------------------
-- The closing raffle
----------------------------------------------------------------------
local function leaderSet()
    local set = {}
    local EKO = GuildOS.EKO
    if EKO and EKO.LeadersByRole then
        local ok, by = pcall(EKO.LeadersByRole, EKO)
        if ok and type(by) == "table" then
            for _, list in pairs(by) do for _, m in ipairs(list) do if m.name then set[m.name:lower()] = true end end end
        end
    end
    return set
end
local function isLeader(k, set)
    if set[k] then return true end
    local EKO = GuildOS.EKO
    if EKO and EKO.MainOf then
        local ok, main = pcall(EKO.MainOf, EKO, (EH:NameOf(k)))
        if ok and type(main) == "string" and set[main:lower()] then return true end
    end
    return false
end
function EH:Pool()
    local s, set = self:Store(), {}
    for k in pairs(s.finds) do set[k] = true end
    for k in pairs(s.eggs) do set[k] = true end
    for k in pairs(s.water) do set[k] = true end
    local leaders = self.demo and {} or leaderSet()
    local keys = {}
    for k in pairs(set) do if self:Entries(k) > 0 and not isLeader(k, leaders) then keys[#keys + 1] = k end end
    table.sort(keys)
    return keys
end
function EH:Draw() return self:Store().draw end
function EH:MayDraw() return not self:Store().draw and self:Closed() and (self.demo ~= nil or GuildOS:IsOfficer() == true) end
function EH:RunDraw()
    if not self:MayDraw() then return false end
    local keys, tickets = self:Pool(), {}
    for _, k in ipairs(keys) do for _ = 1, self:Entries(k) do tickets[#tickets + 1] = k end end
    if #tickets == 0 then return false end
    local prizes = self:Prizes()
    local w, wn, taken = {}, {}, {}
    for i = 1, #prizes do
        local left = {}
        for _, k in ipairs(tickets) do if not taken[k] then left[#left + 1] = k end end
        if #left == 0 then break end
        local k = left[math.random(#left)]
        taken[k] = true; w[i] = k; wn[i] = (self:NameOf(k))
    end
    local d = { w = w, wn = wn, p = prizes, at = self:Now(), by = me(), n = #keys }
    if takeDraw(d) then
        publish("draw", { d = d })
        changed()
        local parts = {}
        for i, n in ipairs(wn) do parts[#parts + 1] = n .. " (" .. (prizes[i] / 100) .. "g)" end
        GuildOS:Print("|cffffd200Egg Hunt raffle:|r " .. table.concat(parts, ", ") .. ". Mail the gold to the winners.")
    end
    return true
end
function EH:_AutoDraw()
    if self.demo or not self:MayDraw() then return end
    GuildOS.Compat.After(20 + math.random() * 60, function() if self:MayDraw() then self:RunDraw() end end)
end

----------------------------------------------------------------------
-- Receiving and catching up
----------------------------------------------------------------------
function EH:Snapshot()
    local s = self:Store()
    return { y = self.YEAR, f = s.finds, e = s.eggs, o = s.opens, w = s.water, n = s.names, dr = s.draw }
end
function EH:TakeSnapshot(d)
    if type(d) ~= "table" or d.y ~= self.YEAR then return false end
    local any = false
    for k, list in pairs(type(d.f) == "table" and d.f or {}) do
        if type(list) == "table" then
            for dd, f in pairs(list) do
                if type(f) == "table" and (not f.by or GuildOS:IsOfficerByName(f.by)) then any = takeFind(k, dd, f.at, f.by) or any end
            end
        end
    end
    for from, list in pairs(type(d.e) == "table" and d.e or {}) do
        if type(list) == "table" then for to, e in pairs(list) do any = takeEgg(from, to, e) or any end end
    end
    for recv, list in pairs(type(d.o) == "table" and d.o or {}) do
        if type(list) == "table" then for from, at in pairs(list) do any = takeOpen(recv, from, at) or any end end
    end
    for k, list in pairs(type(d.w) == "table" and d.w or {}) do
        if type(list) == "table" then for dd, at in pairs(list) do any = takeWater(k, dd, at) or any end end
    end
    for k, n in pairs(type(d.n) == "table" and d.n or {}) do
        if type(k) == "string" and type(n) == "table" and not self:Store().names[k] then takeName(k, n.fn, n.fc) end
    end
    if type(d.dr) == "table" and type(d.dr.by) == "string" and GuildOS:IsOfficerByName(d.dr.by) then any = takeDraw(d.dr) or any end
    return any
end

function EH:OnSync(env, sender)
    local d = env and env.data
    if type(d) ~= "table" or self.demo then return end
    local act, sk = env.act, keyOf(sender)
    local any = false
    if (act == "find" or act == "egg" or act == "water" or act == "mine") and d.k == sk then
        if d.fn or not self:Store().names[sk] then takeName(sk, d.fn or short(sender), d.fc) end
    end
    if act == "find" then
        if d.k == sk then any = takeFind(sk, d.d, d.at) end
    elseif act == "award" then
        if GuildOS:IsOfficerByName(sender) and type(d.k) == "string" then
            takeName(d.k, d.fn, d.fc)
            any = takeFind(d.k, d.d, d.at, short(sender))
        end
    elseif act == "egg" then
        if d.k == sk then any = takeEgg(sk, d.to, d.e) end
    elseif act == "open" then
        if d.k == sk then any = takeOpen(sk, d.from, d.at) end
    elseif act == "water" then
        if d.k == sk then any = takeWater(sk, d.d, d.at) end
    elseif act == "mine" then
        if d.k == sk then
            for dd, f in pairs(type(d.f) == "table" and d.f or {}) do if type(f) == "table" and not f.by then any = takeFind(sk, dd, f.at) or any end end
            for to, e in pairs(type(d.e) == "table" and d.e or {}) do any = takeEgg(sk, to, e) or any end
            for from, at in pairs(type(d.o) == "table" and d.o or {}) do any = takeOpen(sk, from, at) or any end
            for dd, at in pairs(type(d.w) == "table" and d.w or {}) do any = takeWater(sk, dd, at) or any end
        end
    elseif act == "draw" then
        if GuildOS:IsOfficerByName(sender) then any = takeDraw(d.d) end
    elseif act == "pull" then
        self:_AnswerPull()
    elseif act == "snap" then
        self._snapSeenAt = GetTime and GetTime() or 0
        any = self:TakeSnapshot(d)
    end
    if any then changed() end
end

function EH:_AnswerPull()
    local s = self:Store()
    if not next(s.finds) and not next(s.eggs) and not next(s.water) then return end
    local t = GetTime and GetTime() or 0
    if self._answeredAt and t - self._answeredAt < 120 then return end
    local asked = t
    GuildOS.Compat.After(2 + math.random() * 8, function()
        if (self._snapSeenAt or -1) >= asked then return end
        self._answeredAt = GetTime and GetTime() or 0
        publish("snap", self:Snapshot())
    end)
end
function EH:Pull() publish("pull", {}) end
function EH:PushMine()
    local s, k = self:Store(), keyOf(me())
    local f, e, o, w = s.finds[k], s.eggs[k], s.opens[k], s.water[k]
    if not (f and next(f)) and not (e and next(e)) and not (o and next(o)) and not (w and next(w)) then return end
    publish("mine", { k = k, f = f or {}, e = e or {}, o = o or {}, w = w or {}, fn = me(), fc = myClass() })
end

function EH:Initialize()
    if GuildOS.SyncService then
        GuildOS.SyncService.GUILD_ONLY_DOMAINS.egghunt = true
        GuildOS.SyncService:On("egghunt", function(env, sender) EH:OnSync(env, sender) end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", function(_, _, isLogin, isReload)
        if not EH:Visible() or not (isLogin or isReload) then return end
        GuildOS.Compat.After(32 + math.random() * 10, function() EH:Pull() end)
        GuildOS.Compat.After(50 + math.random() * 15, function() pcall(EH.PushMine, EH) end)
        GuildOS.Compat.After(55, function()
            if EH:Closed() then pcall(EH._AutoDraw, EH) return end
            local d = EH:Day()
            if d and not EH:Found()[d] then GuildOS:CatchUp("|cffffd200Egg Hunt:|r day " .. d .. "'s riddle is up (/egg)") end
            if EH:Easter() then
                local n = EH:SealedCount()
                if n > 0 then GuildOS:CatchUp(string.format("|cffffd200Happy Easter!|r %d egg%s to crack open (/egg)", n, n == 1 and "" or "s")) end
            end
        end)
    end)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60, function() if EH:Closed() and EH:Visible() then pcall(EH._AutoDraw, EH) end end) end
end

----------------------------------------------------------------------
-- The Guild Master's preview (this client only)
----------------------------------------------------------------------
function EH:MayPreview()
    if GuildOS.TEST_BUILD then return true end
    local ok, gm = pcall(GuildOS.Compat.IsGuildLeader)
    return ok and gm and true or false
end
local DEMO_CLASSES = { "HUNTER", "ROGUE", "WARRIOR", "PRIEST", "MAGE", "WARLOCK", "HUNTER", "PALADIN", "DRUID", "PALADIN" }
function EH:Preview(phase)
    if not self:MayPreview() then GuildOS:Print("The Egg Hunt preview is for the Guild Master."); return end
    local function tabs() if GuildOS.UI and GuildOS.UI.OnFeatureToggled then pcall(GuildOS.UI.OnFeatureToggled, GuildOS.UI) end end
    if phase == "off" then
        self.demo, self.demoHere, self.clockShift = nil, nil, 0
        changed(); tabs(); GuildOS:Print("Egg Hunt preview off."); return
    end
    local real = (GetServerTime and GetServerTime()) or time()
    local at = ({ start = self.SHOW_FROM + 3600 * 14, mid = self:DayStart(5) + 3600 * 15, easter = self.EASTER_AT + 3600 * 15,
        closed = self.CLOSE_AT + 3600 * 12 })[phase or ""]
    if not at then GuildOS:Print("/egg preview start | mid | easter | closed | off"); return end
    self.clockShift = at - real
    local d = { finds = {}, eggs = {}, opens = {}, water = {}, names = {}, spots = {} }
    self.demo = d
    if GuildOS.WakeFestival then GuildOS:WakeFestival(self) end
    local LN = GuildOS.LunarNewYear
    local names = LN and LN.DEMO_NAMES or { "Genevieve Hunt", "Ryzen Moros", "Korgran Ironborne" }
    local mk = keyOf(me())
    local today = self:Day(at) or self.DAYS
    for i, n in ipairs(names) do
        local k = n:lower()
        if k ~= mk then
            d.names[k] = { fn = n, fc = DEMO_CLASSES[i] }
            d.finds[k], d.water[k] = {}, {}
            for dd = 1, today do
                if (i + dd) % 3 ~= 0 then d.finds[k][dd] = { at = self:DayStart(dd) + 600 + i * 431 } end
                if (i + dd) % 4 ~= 0 then d.water[k][dd] = self:DayStart(dd) + 7200 end
            end
            if i <= 6 then
                d.eggs[k] = { [mk] = { d = self.DESIGNS[(i % #self.DESIGNS) + 1], n = "Happy Easter, Outlaw!", at = self.SHOW_FROM + i * 9000, fn = n, fc = DEMO_CLASSES[i] } }
            end
        end
    end
    d.finds[mk] = { [1] = { at = self:DayStart(1) + 5000 } }
    if today >= 3 then d.finds[mk][2] = { at = self:DayStart(2) + 5000 }; d.water[mk] = { [1] = self:DayStart(1) + 100, [2] = self:DayStart(2) + 100, [3] = self:DayStart(3) + 100 } end
    if phase == "closed" then
        d.draw = { w = { names[2]:lower(), names[4]:lower(), names[6]:lower() }, wn = { names[2], names[4], names[6] }, p = { 500, 300, 100 },
            at = self.CLOSE_AT + 1800, by = "Korgran Ironborne", n = #names }
    end
    changed(); tabs()
    if GuildOS.Festivals then GuildOS.Compat.After(0.1, function() GuildOS.Festivals:Open("egghunt") end) end
    GuildOS:Print("Egg Hunt preview: " .. phase .. ". Nothing is sent to the guild. /egg preview off to stop.")
end

SLASH_OUTLAWOSEGG1 = "/egg"
SLASH_OUTLAWOSEGG2 = "/egghunt"
SlashCmdList.OUTLAWOSEGG = function(msg)
    local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "preview" then EH:Preview((arg or ""):lower())
    elseif cmd == "spot" then
        local ok, why = EH:RecordSpot(arg)
        GuildOS:Print(ok and ("Egg spot for day " .. arg .. " saved here, in " .. why .. ". It goes out to the guild as a scrambled record.") or why)
    elseif cmd == "spots" then
        local out = {}
        for d = 1, EH.DAYS do out[#out + 1] = d .. (EH:SpotSet(d) and " set" or " |cffff6060not set|r") end
        GuildOS:Print("Egg spots: " .. table.concat(out, ", "))
    elseif cmd == "test" then
        local d = tonumber(arg)
        local r = d and EH:AtSpot(d)
        GuildOS:Print(d and (r == nil and "No spot set for that day." or (r and "|cff73d973You're on the spot.|r" or "Not on the spot.")) or "/egg test <day>")
    elseif cmd == "award" then
        local name, d = (arg or ""):match("^(.-)%s+(%d+)$")
        local ok, why = EH:Award(name or "", d)
        GuildOS:Print(ok and (why .. " gets day " .. d .. "'s golden egg.") or why)
    elseif cmd == "pull" then EH:Pull(); GuildOS:Print("Asked the guild for the Egg Hunt.")
    elseif cmd == "draw" then if not EH:RunDraw() then GuildOS:Print("The raffle can be drawn by an officer after Mar 29, once.") end
    elseif not EH:Visible() then
        GuildOS:Print("Outlaws' Egg Hunt runs Mar 20 to Mar 29." .. (EH:MayPreview() and " /egg preview start | mid | easter | closed" or ""))
    elseif GuildOS.Festivals then GuildOS.Festivals:Open("egghunt") end
end
