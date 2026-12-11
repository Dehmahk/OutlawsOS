----------------------------------------------------------------------
-- OutlawOS - Outlaws' Midsummer Fire Festival (Jun 21 to Jul 5, 2027), on FestKit (Modules/FestKit.lua)
--
--   Bonfire Tour     12 bonfires, open all festival long: stand by one and light it (an officer records each with
--                    /fire spot N at the bonfire).
--   Share the Flame  pass a torch to up to 5 guildmates (one each).
--   Bonfire Night    the guild's fire festival night (a calendar event; officers hand out the Flower Crown).
--   Torch Toss       did the in-game Torch Tossing daily? Tick it, once a day, 3 days counts.
-- The Guild Flame counts every bonfire lit and every flame shared (400, 700, 1000).
-- Raffle 5g / 3g / 1g (a 4th place of 1g at 1000 Guild Flame): one entry per bonfire lit, one for sharing 3 flames,
-- one for 3 days of Torch Toss.
----------------------------------------------------------------------
local K = GuildOS.FestKit
local MS

MS = K.New({
    id = "midsummer", domain = "midsummer", dbKey = "midsummer", cmd = "fire", cmd2 = "midsummer",
    label = "Outlaws' Midsummer Fire Festival", dates = "Jun 21 to Jul 5", YEAR = 2027,
    SHOW_FROM  = 1813554000,   -- Mon Jun 21 2027 00:00 server
    CLOSE_AT   = 1814850000,   -- Tue Jul 6 00:00 server (the end of Mon Jul 5)
    SHOW_UNTIL = 1815454800,   -- Tue Jul 13 00:00 server: the tab goes
    NIGHT_AT   = 1814058000,   -- Sat Jun 26, 8 PM server (9 PM Eastern): Bonfire Night
    NIGHT_PLACE = "the Elwynn Forest bonfire next to Goldshire",
    DAYS = 15,
    PRIZES = { 500, 300, 100 },
    TIERS = { 400, 700, 1000 },
    spots = { n = 12, record = "msspots", noun = "Bonfire", day = function() return 1 end,
        doneText = "This bonfire is already blazing for you!", missText = "No bonfire here. Follow the smoke!" },
    gifts = {
        flame = { max = 5, noteMax = 60, selfText = "Share it with a guildmate!", fullText = "You've shared all 5 flames!",
            dupText = function(n) return n .. " already carries your flame." end },
    },
    ticks = { toss = { n = 15, cap = 3, sameDay = true, day = function(i) return i end } },
})
GuildOS.Midsummer = MS

-- The Alliance bonfires of the tour, and where each sits on the map art (x, y on a 1024 x 512 map).
MS.BONFIRES = {
    { zone = "Elwynn Forest",       clue = "Where the lion's pride sleeps and the road meets the gate, the first fire of summer won't make you wait." },
    { zone = "Dun Morogh",          clue = "Snow on the mountains, ale in the halls: light this one where the cold wind calls." },
    { zone = "Westfall",            clue = "Past the farms and the scarecrows that sway, a bonfire burns by the Sentinel's way." },
    { zone = "Loch Modan",          clue = "By the dam and the lake where the dwarves love to fish, a fire is waiting to grant you a wish." },
    { zone = "Redridge Mountains",  clue = "Red stone hills and a town by the lake: warm your hands here before the orcs wake." },
    { zone = "Duskwood",            clue = "It's always night here, but this fire is bright. Darkshire's watchmen sleep easy tonight." },
    { zone = "Wetlands",            clue = "Rain on the marsh and a harbor of stone: this fire keeps sailors from feeling alone." },
    { zone = "Hillsbrad Foothills", clue = "Green rolling hills by a southern shore: light it and dance with the farmers once more." },
    { zone = "Teldrassil",          clue = "High in the branches where the night elves dwell, a fire burns warm by the moonlit well." },
    { zone = "Darkshore",           clue = "By the lighthouse that watches the sea, this bonfire burns for you and for me." },
    { zone = "Ashenvale",           clue = "Under the purple and silver-leafed trees, this fire flickers in the forest breeze." },
    { zone = "Stranglethorn Vale",  clue = "Jungle and pirates and tigers that roar: the hottest fire yet is on this southern shore." },
}
MS.MAP_POS = { { 177, 210 }, { 283, 168 }, { 443, 89 }, { 664, 86 }, { 867, 110 }, { 501, 217 }, { 722, 274 }, { 908, 251 },
    { 345, 345 }, { 92, 393 }, { 580, 381 }, { 853, 390 } }

function MS:entries(k)
    local n = self:FoundCount(k)
    if self:GiftCount("flame", k) >= 3 then n = n + 1 end
    if self:TickCount("toss", k) >= 3 then n = n + 1 end
    return n
end
function MS:score(k) return self:FoundCount(k) end
function MS:guildCount()
    local n = 0
    for _, list in pairs(self:Store().finds) do for _ in pairs(list) do n = n + 1 end end
    for _, list in pairs(self:Store().gifts.flame or {}) do for _ in pairs(list) do n = n + 1 end end
    return n
end
function MS:loginHint()
    local n = self:FoundCount()
    if n < self.spots.n then return string.format("|cffffd200Midsummer Fire Festival:|r %d of %d bonfires lit. /fire", n, self.spots.n) end
end
MS.previewOrder = { "start", "mid", "night", "closed" }
MS.previews = { start = MS.SHOW_FROM + 3600 * 14, mid = MS.SHOW_FROM + 86400 * 4 + 3600 * 15, night = MS.NIGHT_AT + 600, closed = MS.CLOSE_AT + 3600 * 12 }
function MS:demoSeed(d, k, n, i, mk, today)
    d.gifts.flame = d.gifts.flame or {}; d.ticks.toss = d.ticks.toss or {}
    if i <= 6 then d.gifts.flame[k] = { [mk] = { n = "Keep it burning!", at = self.SHOW_FROM + i * 8000, fn = n, fc = "MAGE" } } end
    d.ticks.toss[k] = {}
    for s = 1, math.min(today, 3) do if (i + s) % 2 == 0 then d.ticks.toss[k][s] = self:DayStart(s) + 3600 end end
end
