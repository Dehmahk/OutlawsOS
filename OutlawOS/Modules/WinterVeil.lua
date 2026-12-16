----------------------------------------------------------------------
-- OutlawOS - Winter Veil Secret Santa: Snow Globes (1.51.55)
--
-- A guild Secret Santa run by the addons themselves, with no host and no website: every member's OutlawOS holds the
-- whole event and passes it on, so it keeps moving with nobody in particular online.
--
--   Join      a member joins (and may offer to give one more globe). Sign-ups close at JOIN_UNTIL.
--   Draw      after that, an officer's client posts a random seed and the frozen list of who joined. Every client
--             works out the same circle from them (each gives to the next), and shows each player only their own.
--   Wrap      until WRAP_UNTIL the giver picks a scene and writes a note (80 characters). The globe travels sealed
--             to everybody and shows only to its receiver, from OPEN_AT on.
--   Chimney   the share of pairs wrapped; full (100%) at WRAP_UNTIL doubles the odds of rare and up.
--   Open      from OPEN_AT the receiver opens their globe. Its rarity comes from the seed and the pair (the same on
--             every client, nobody can choose it); a note of 40+ characters lifts it one tier. A receiver nobody
--             wrapped for gets a globe from the workshop's host, Tinsel Cinderkettle, with one of his letters.
--   After     the guild sees who gave whom, for opened globes only. Each opened globe stays in the account's Collection.
--
-- Not secret against someone who digs through the addon's files: the seal hides the pairs and the notes on screen,
-- the same "obfuscation, not secrecy" the upstream website's version settles for.
--
-- Wire: SyncService domain "veil", guild only. Acts: "ent" (one entrant, by themselves), "draw", "wrap" (one globe,
-- by its giver), "open" (by its receiver), "pull" (a client asks for the event) and "snap" (the whole event, from
-- one client that holds it, the others holding back when they see it).
----------------------------------------------------------------------
local WV = {}
GuildOS.WinterVeil = WV

WV.YEAR       = 2026
-- All on the server's clock (Central, UTC-6): midnight server time is 1 AM Eastern.
WV.SHOW_FROM  = 1796104800   -- Dec 1 2026 00:00 server: the tab appears
WV.JOIN_UNTIL = 1797314400   -- Dec 15 00:00 server: sign-ups close, the draw may run
WV.WRAP_UNTIL = 1798005540   -- Dec 22 23:59 server: wrapping closes, the Chimney freezes
WV.OPEN_AT    = 1798178400   -- Dec 25 00:00 server: globes open
WV.CLAIM_UNTIL = 1798869600  -- Jan 2 2027 00:00 server: a globe can be opened until the end of Fri Jan 1
WV.SHOW_UNTIL = 1800079200   -- Jan 16 2027 00:00 server: the tab goes (the Collection stays in the account)
WV.DRAW_MIN   = 4
WV.NOTE_MAX   = 80
WV.CAPRICE    = 40
WV.HOST       = "Tinsel Cinderkettle"
WV.SCENES     = { "tree", "cabin", "snowman", "campfire", "mountain" }
WV.SCENE_NAME = { tree = "Pine Tree", cabin = "Cozy Cabin", snowman = "Snowman", campfire = "Campfire", mountain = "Mountain" }
WV.RARITIES   = { "common", "rare", "epic", "legendary" }
WV.RARITY_NAME = { common = "Common", rare = "Rare", epic = "Epic", legendary = "Legendary" }
WV.ODDS       = { 60, 25, 12, 3 }
WV.ODDS_FULL  = { 20, 50, 24, 6 }
WV.LETTERS = {
    "Wrapped this one myself. The bow is crooked. So am I. Merry Winter Veil!",
    "Found your name on a list under a cookie. Took the cookie. Kept the list.",
    "I shook it once to check. Just once. Okay, eleven times. Still perfect!",
    "Your Santa got lost in Duskwood. I came instead. Much better deal.",
    "The snow inside is real. Do not ask where I got it. Happy Veil, Outlaw!",
    "One globe, extra sparkle, zero receipts. Enjoy it, friend!",
    "I wrapped it before the paper ran out. Mostly before. Merry Veil!",
    "Every Outlaw gets a globe. Rule of the workshop. My rule. I made it up.",
}

local SCENE_SET = {}
for _, s in ipairs(WV.SCENES) do SCENE_SET[s] = true end
WV.SCENE_SET = SCENE_SET

local listeners = {}
function WV:Listen(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end
WV._changed = changed

----------------------------------------------------------------------
-- Clock, names, storage
----------------------------------------------------------------------
WV.clockShift = 0      -- the preview's pretend clock (TEST builds only)
function WV:Now() return ((GetServerTime and GetServerTime()) or time()) + (self.clockShift or 0) end

local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^-]+)") or n
end
local function keyOf(n) local s = short(n); return s and s:lower() or nil end
WV.KeyOf = keyOf
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) end
WV.Me = me
local function clip(s, n)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[|%c]", "")
    if s == "" then return nil end
    return s:sub(1, n)
end
local function countKeys(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
local function num(v) v = tonumber(v); if v and v == v and v ~= math.huge and v ~= -math.huge then return v end end

function WV:Store()
    local db = GuildOS.db
    if not db then return { entrants = {}, wraps = {}, opens = {} } end
    if self.demo then return self.demo end
    db.veil = db.veil or {}
    local s = db.veil[self.YEAR]
    if not s then s = { entrants = {}, wraps = {}, opens = {} }; db.veil[self.YEAR] = s end
    s.entrants, s.wraps, s.opens = s.entrants or {}, s.wraps or {}, s.opens or {}
    s.thanks, s.pubs = s.thanks or {}, s.pubs or {}
    return s
end

-- The account's Collection: every globe this account opened, any character, any year.
function WV:Collection()
    if type(GuildOSDB) ~= "table" then return {} end
    GuildOSDB.veilCollection = GuildOSDB.veilCollection or {}
    return GuildOSDB.veilCollection
end

----------------------------------------------------------------------
-- The seal and the dice: FNV-1a 32 over the bytes, seeding xorshift32 (the website's own, byte for byte).
----------------------------------------------------------------------
local band, bxor, lshift, rshift = bit.band, bit.bxor, bit.lshift, bit.rshift
local function u32(x) return x % 4294967296 end
local function mul32(a, b)
    local ah, al = math.floor(a / 65536), a % 65536
    return u32(((ah * b % 65536) * 65536) + al * b)
end
function WV.Fnv(s)
    local h = 2166136261
    for i = 1, #s do
        h = u32(bxor(h, s:byte(i)))
        if h < 0 then h = h + 4294967296 end
        h = mul32(h, 16777619)
    end
    return h
end
local function xorshift(x)
    x = u32(bxor(x, u32(lshift(x, 13)))); if x < 0 then x = x + 4294967296 end
    x = u32(bxor(x, rshift(x, 17))); if x < 0 then x = x + 4294967296 end
    x = u32(bxor(x, u32(lshift(x, 5)))); if x < 0 then x = x + 4294967296 end
    return x
end
function WV.Seal(text, key)
    local x = WV.Fnv(key); if x == 0 then x = 2654435769 end
    local out = {}
    for i = 1, #text do
        x = xorshift(x)
        out[i] = string.format("%02x", bxor(text:byte(i), band(x, 255)) % 256)
    end
    return table.concat(out)
end
function WV.Unseal(hex, key)
    if type(hex) ~= "string" or #hex % 2 == 1 or hex:find("[^0-9a-f]") then return nil end
    local x = WV.Fnv(key); if x == 0 then x = 2654435769 end
    local out = {}
    for i = 1, #hex / 2 do
        x = xorshift(x)
        out[i] = string.char(bxor(tonumber(hex:sub(2 * i - 1, 2 * i), 16), band(x, 255)) % 256)
    end
    return table.concat(out)
end
-- A die from the seed: an integer in [0, n).
local function roll(seed, what, n) return WV.Fnv(tostring(seed) .. ":" .. what) % n end
WV.Roll = roll

----------------------------------------------------------------------
-- The note (the website's rules): one line, up to 80 characters, no links, @ or markup.
----------------------------------------------------------------------
local function utf8len(s) local _, n = s:gsub("[^\128-\191]", ""); return n end
WV.Utf8Len = utf8len
function WV.CleanNote(raw)
    if raw == nil then return true, "" end
    if type(raw) ~= "string" then return false, "note" end
    local s = raw:gsub("[\t\r\n]", " ")
    if s:find("[%z\1-\31\127]") then return false, "That note has a character it cannot carry." end
    s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if utf8len(s) > WV.NOTE_MAX then return false, "Notes are up to 80 characters." end
    if s:find("[@`*_~<>%[%]|\\#]") then return false, "Notes cannot use @, links or formatting marks." end
    local low = s:lower()
    if low:find("https?:") or low:find("www%.") or low:find("%.com") or low:find("%.gg") or low:find("%.net") then
        return false, "Notes cannot hold links."
    end
    return true, s
end

----------------------------------------------------------------------
-- Phases and the draw
----------------------------------------------------------------------
function WV:Visible()
    local t = self:Now()
    return self.demo ~= nil or (t >= self.SHOW_FROM and t < self.SHOW_UNTIL) or (self.preview and self:MayPreview())
end

function WV:Phase()
    local t, s = self:Now(), self:Store()
    if t >= self.OPEN_AT then return "open" end
    if not s.draw then return t < self.JOIN_UNTIL and "joining" or "closed" end
    return t < self.WRAP_UNTIL and "wrapping" or "wrapped"
end

-- Live entrants (not left), sorted by key.
function WV:Entrants()
    local out = {}
    for k, e in pairs(self:Store().entrants) do if not e.gone then out[#out + 1] = k end end
    table.sort(out)
    return out
end

-- Pure: the circle from a seed and a list. Returns giverKey -> receiverKey.
function WV.Circle(seed, list)
    local order = {}
    for i, k in ipairs(list or {}) do order[i] = k end
    local x = WV.Fnv(tostring(seed)); if x == 0 then x = 2654435769 end
    for i = #order, 2, -1 do
        x = xorshift(x)
        local j = (x % i) + 1
        order[i], order[j] = order[j], order[i]
    end
    local pairs_ = {}
    for i, k in ipairs(order) do pairs_[k] = order[(i % #order) + 1] end
    return pairs_
end

function WV:Pairs()
    local s = self:Store()
    if not s.draw then return {} end
    if s._pairsFor ~= s.draw.seed then
        s._pairs = WV.Circle(s.draw.seed, s.draw.list)
        s._pairsFor = s.draw.seed
    end
    return s._pairs
end

-- Whom this character drew, as a key, or nil.
function WV:MyReceiver() return self:Pairs()[keyOf(me())] end
-- Who drew this character (only for the reveal and the receiver's own globe).
function WV:GiverOf(recv)
    for g, r in pairs(self:Pairs()) do if r == recv then return g end end
end

function WV:NameOf(k)
    local e = k and self:Store().entrants[k]
    return (e and e.n) or k
end
function WV:ClassOf(k)
    local e = k and self:Store().entrants[k]
    return e and e.c
end

----------------------------------------------------------------------
-- Merges (each is idempotent; a newer stamp wins)
----------------------------------------------------------------------
local function takeEntrant(k, e)
    if type(k) ~= "string" or type(e) ~= "table" then return false end
    local n, at = clip(e.n, 48), num(e.at)
    if not (n and at) or n:lower() ~= k then return false end
    local s = WV:Store()
    local cur = s.entrants[k]
    if cur and (cur.at or 0) >= at then return false end
    s.entrants[k] = { n = n, c = clip(e.c, 16), v = e.v and true or nil, at = at, gone = e.gone and true or nil }
    return true
end
local function takeDraw(d)
    if type(d) ~= "table" then return false end
    local seed, at = clip(d.seed, 32), num(d.at)
    if not (seed and at and type(d.list) == "table" and #d.list >= WV.DRAW_MIN and #d.list <= 1000) then return false end
    local list = {}
    for i, k in ipairs(d.list) do
        if type(k) ~= "string" or #k > 48 then return false end
        list[i] = k
    end
    local s = WV:Store()
    local cur = s.draw
    -- Two officers drew at once: the earlier wins, then the smaller seed, so every client keeps the same one.
    if cur and (cur.at < at or (cur.at == at and cur.seed <= seed)) then return false end
    if cur and cur.seed ~= seed then WV._circleFixed = true end   -- an earlier draw replaced a later one here
    s.draw = { seed = seed, at = at, by = clip(d.by, 48), list = list }
    s._pairsFor = nil
    return true
end
local function takeWrap(k, w)
    if type(k) ~= "string" or type(w) ~= "table" then return false end
    local at, to, sealed = num(w.at), clip(w.to, 48), w.s
    if not (at and to and type(sealed) == "string" and #sealed <= 600) then return false end
    local s = WV:Store()
    local cur = s.wraps[k]
    if cur and (cur.at or 0) >= at then return false end
    s.wraps[k] = { to = to, s = sealed, at = at }
    return true
end
local function takeOpen(k, o)
    if type(k) ~= "string" or type(o) ~= "table" then return false end
    local at = num(o.at)
    if not at then return false end
    local s = WV:Store()
    if s.opens[k] then return false end
    s.opens[k] = { at = at }
    return true
end

-- A receiver's thank-you to their Santa: { t = text, at }. Newer wins.
local function takeThanks(k, t)
    if type(k) ~= "string" or type(t) ~= "table" then return false end
    local at = num(t.at)
    local ok, text = WV.CleanNote(t.t)
    if not (at and ok and text ~= "") then return false end
    local s = WV:Store()
    s.thanks = s.thanks or {}
    local cur = s.thanks[k]
    if cur and (cur.at or 0) >= at then return false end
    s.thanks[k] = { t = text, at = at }
    return true
end
-- A receiver's choice to show their globe's note in the gallery: { on, at }. Newer wins.
local function takePub(k, p)
    if type(k) ~= "string" or type(p) ~= "table" then return false end
    local at = num(p.at)
    if not at then return false end
    local s = WV:Store()
    s.pubs = s.pubs or {}
    local cur = s.pubs[k]
    if cur and (cur.at or 0) >= at then return false end
    s.pubs[k] = { on = p.on and true or nil, at = at }
    return true
end

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
local function publish(act, data)
    if WV.demo or not GuildOS.SyncService then return end
    -- a player's own action (wrap, open, thank, gallery choice, sign-up) goes by the fast lane
    local fast = act == "wrap" or act == "open" or act == "thx" or act == "pub" or act == "ent"
    GuildOS.SyncService:Publish("veil", act, data, { priority = "NORMAL", now = fast })
end

function WV:IsIn()
    local e = self:Store().entrants[keyOf(me())]
    return e ~= nil and not e.gone
end

function WV:Join(volunteer)
    if self:Phase() ~= "joining" then return false, "Sign-ups are closed." end
    local k = keyOf(me())
    local e = { n = me(), c = select(2, UnitClass("player")), v = volunteer and true or nil, at = self:Now() }
    takeEntrant(k, e)
    publish("ent", { k = k, e = e })
    changed()
    return true
end

function WV:SetVolunteer(on)
    local k = keyOf(me())
    local cur = self:Store().entrants[k]
    if not cur or cur.gone then return false end
    local e = { n = cur.n, c = cur.c, v = on and true or nil, at = math.max(self:Now(), (cur.at or 0) + 1) }
    takeEntrant(k, e)
    publish("ent", { k = k, e = e })
    changed()
    return true
end

function WV:Leave()
    if self:Phase() ~= "joining" then return false, "Leaving closed with the sign-ups." end
    local k = keyOf(me())
    local cur = self:Store().entrants[k]
    if not cur or cur.gone then return false end
    local e = { n = cur.n, c = cur.c, at = math.max(self:Now(), (cur.at or 0) + 1), gone = true }
    takeEntrant(k, e)
    publish("ent", { k = k, e = e })
    changed()
    return true
end

function WV:MayDraw()
    return GuildOS:IsOfficer() and self:Phase() == "closed" and #self:Entrants() >= self.DRAW_MIN
end

function WV:Draw()
    if not self:MayDraw() then return false end
    local seed = string.format("%08x%08x", math.random(0, 2147483646), WV.Fnv(me() .. ":" .. tostring(self:Now()) .. ":" .. tostring(GetTime and GetTime() or 0)))
    -- Anyone who signed up and has since left the guild is left out of the circle.
    local list = {}
    for _, k in ipairs(self:Entrants()) do
        local e = self:Store().entrants[k]
        if GuildOS:InGuildNow(e and e.n or k) ~= false then list[#list + 1] = k end
    end
    if #list < self.DRAW_MIN then return false end
    local d = { seed = seed, at = self:Now(), by = me(), list = list }
    takeDraw(d)
    publish("draw", { d = d })
    changed()
    return true
end

-- The key a globe is sealed with: the draw's seed and its receiver.
local function sealKey(recv) local s = WV:Store(); return (s.draw and s.draw.seed or "") .. ":" .. recv end

function WV:Wrap(scene, note)
    if self:Phase() ~= "wrapping" then return false, "Wrapping is closed." end
    local k, to = keyOf(me()), self:MyReceiver()
    if not to then return false, "You are not in this year's draw." end
    if not SCENE_SET[scene] then return false, "Pick one of the five scenes." end
    local ok, clean = WV.CleanNote(note)
    if not ok then return false, clean end
    local prev = self:Store().wraps[k]
    local w = { to = to, s = WV.Seal(scene .. "|" .. clean, sealKey(to)), at = math.max(self:Now(), prev and (prev.at or 0) + 1 or 0) }
    takeWrap(k, w)
    publish("wrap", { k = k, w = w })
    changed()
    if GuildOS.Aux then pcall(GuildOS.Aux.Ox, GuildOS.Aux, "wrap") end
    return true
end

-- What a giver wrapped for `recv`, unsealed: scene, note, at; or nil.
function WV:GlobeFor(recv)
    local giver = self:GiverOf(recv)
    local w = giver and self:Store().wraps[giver]
    if not (w and w.to == recv and w.at <= self.WRAP_UNTIL) then return nil, giver end
    local plain = WV.Unseal(w.s, sealKey(recv))
    local scene, note = (plain or ""):match("^(%a+)|(.*)$")
    if not SCENE_SET[scene or ""] then return nil, giver end
    return { scene = scene, note = note or "", at = w.at, from = self:NameOf(giver) }, giver
end

-- What this character wrapped (for their own screen).
function WV:MyWrap()
    local to = self:MyReceiver()
    local w = self:Store().wraps[keyOf(me())]
    if not (to and w and w.to == to) then return nil end
    local plain = WV.Unseal(w.s, sealKey(to))
    local scene, note = (plain or ""):match("^(%a+)|(.*)$")
    if not SCENE_SET[scene or ""] then return nil end
    return { scene = scene, note = note or "", at = w.at }
end

-- The Chimney: { pairs, wrapped, share (0..1 or nil), full }. Frozen at WRAP_UNTIL.
function WV:Chimney()
    local p, s = self:Pairs(), self:Store()
    local n, w = 0, 0
    for g, r in pairs(p) do
        n = n + 1
        local x = s.wraps[g]
        if x and x.to == r and x.at <= self.WRAP_UNTIL then w = w + 1 end
    end
    if n == 0 then return { pairs = 0, wrapped = 0 } end
    local share = w / n
    return { pairs = n, wrapped = w, share = share, full = w == n }
end

-- Pure: the rarity from a roll in [0, 100), the Chimney and the note.
function WV.RarityOf(r, full, caprice)
    local cuts = full and { 20, 70, 94 } or { 60, 85, 97 }
    local level = (r < cuts[1] and 1) or (r < cuts[2] and 2) or (r < cuts[3] and 3) or 4
    if caprice then level = math.min(4, level + 1) end
    return WV.RARITIES[level]
end

-- The globe `recv` receives, whole: scene, note, from, rarity, caprice, host. Only from OPEN_AT on.
function WV:Received(recv)
    local s = self:Store()
    if not s.draw or self:Now() < self.OPEN_AT then return nil end
    recv = recv or keyOf(me())
    if not s.draw.list then return nil end
    local inDraw = false
    for _, k in ipairs(s.draw.list) do if k == recv then inDraw = true break end end
    if not inDraw then return nil end
    local g = self:GlobeFor(recv)
    local full = self:Chimney().full
    local r = roll(s.draw.seed, "rarity:" .. recv, 100)
    if g then
        local caprice = utf8len(g.note) >= self.CAPRICE
        g.rarity, g.caprice = WV.RarityOf(r, full, caprice), caprice
        return g
    end
    return {
        scene = self.SCENES[roll(s.draw.seed, "scene:" .. recv, #self.SCENES) + 1],
        note = self.LETTERS[roll(s.draw.seed, "letter:" .. recv, #self.LETTERS) + 1],
        from = self.HOST, host = true, rarity = WV.RarityOf(r, full, false),
    }
end

function WV:IsOpened(k) return self:Store().opens[k or keyOf(me())] ~= nil end

function WV:ClaimClosed() return self:Now() >= self.CLAIM_UNTIL end

function WV:Open()
    local k = keyOf(me())
    if self:ClaimClosed() and not self:IsOpened(k) then return nil end
    local g = self:Received(k)
    if not g then return nil end
    local o = { at = self:Now() }
    if takeOpen(k, o) then publish("open", { k = k, o = o }) end
    -- Into the account's Collection, once a year per character.
    local col = self:Collection()
    local id = self.YEAR .. ":" .. k
    local have = false
    for _, c in ipairs(col) do if c.id == id then have = true break end end
    if not have and not self.demo then
        table.insert(col, 1, { id = id, year = self.YEAR, scene = g.scene, rarity = g.rarity, from = g.from, note = g.note, at = o.at, char = me() })
    end
    changed()
    return g
end

-- Thank your Santa: a short note from the receiver (once opened), shown to the giver.
function WV:Thank(text)
    local k = keyOf(me())
    if not self:IsOpened(k) then return false, "Open your globe first." end
    local ok, clean = WV.CleanNote(text)
    if not ok then return false, clean end
    if clean == "" then return false, "Write a few words first." end
    local t = { t = clean, at = self:Now() }
    if takeThanks(k, t) then publish("thx", { k = k, t = t }) end
    changed()
    return true
end
function WV:ThanksFor(recv) local s = self:Store(); return s.thanks and s.thanks[recv or keyOf(me())] end
-- The thank-you this character's receiver sent them, if any.
function WV:MyThanks() local r = self:MyReceiver(); return r and self:ThanksFor(r), r end

-- The gallery: a receiver shows their globe's note to the guild (off unless they choose it).
function WV:SetPublic(on)
    local k = keyOf(me())
    local p = { on = on and true or nil, at = self:Now() }
    if takePub(k, p) then publish("pub", { k = k, p = p }) end
    changed()
    return true
end
function WV:IsPublic(recv) local s = self:Store(); local p = s.pubs and s.pubs[recv or keyOf(me())]; return p and p.on or false end
-- Every opened globe for the gallery: from, to, scene, rarity, and the note where its receiver shares it.
function WV:Gallery()
    local out = {}
    if self:Now() < self.OPEN_AT then return out end
    for recv, o in pairs(self:Store().opens) do
        local g = self:Received(recv)
        if g then
            out[#out + 1] = { from = g.from, to = self:NameOf(recv), scene = g.scene, rarity = g.rarity, at = o.at,
                note = (self:IsPublic(recv) or g.host) and g.note or nil, host = g.host, recv = recv }
        end
    end
    local rank = { legendary = 4, epic = 3, rare = 2, common = 1 }
    table.sort(out, function(a, b) if rank[a.rarity] ~= rank[b.rarity] then return rank[a.rarity] > rank[b.rarity] end return a.at < b.at end)
    return out
end

-- Clues about your Santa, one more on each of Dec 18, 21 and 24 (server time): their class, how many letters
-- their name has, its first letter. { at, text, open }.
WV.CLUE_AT = { 1797314400 + 86400 * 3, 1797314400 + 86400 * 6, 1797314400 + 86400 * 9 }
function WV:Clues()
    local out = {}
    local me_ = keyOf(me())
    local s = self:Store()
    if not s.draw then return out end
    local inDraw = false
    for _, k in ipairs(s.draw.list or {}) do if k == me_ then inDraw = true break end end
    if not inDraw then return out end
    local g = self:GiverOf(me_)
    if not g then return out end
    local name = self:NameOf(g) or g
    local cls = self:ClassOf(g)
    local clsName = cls and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or (cls:sub(1, 1) .. cls:sub(2):lower())) or nil
    local letters = select(2, tostring(name):gsub("%a", ""))
    local texts = {
        clsName and ("Your Santa plays " .. (clsName:match("^[AEIOU]") and "an " or "a ") .. clsName .. ".") or "Your Santa has been very busy in the workshop.",
        "Your Santa's name has " .. letters .. " letters.",
        "Your Santa's name starts with " .. tostring(name):sub(1, 1):upper() .. ".",
    }
    local now = self:Now()
    for i, at in ipairs(self.CLUE_AT) do out[i] = { at = at, text = texts[i], open = now >= at } end
    return out
end

-- Givers who have not wrapped yet (officers' list), by name.
function WV:Unwrapped()
    local out, s = {}, self:Store()
    for g, r in pairs(self:Pairs()) do
        local x = s.wraps[g]
        if not (x and x.to == r) then out[#out + 1] = self:NameOf(g) end
    end
    table.sort(out)
    return out
end

-- Givers whose globe was wrapped for somebody other than their match in this draw (they hold another circle).
function WV:Mismatched()
    local out, s = {}, self:Store()
    for g, w in pairs(s.wraps) do
        local want = self:Pairs()[g]
        if want and w.to ~= want then out[#out + 1] = self:NameOf(g) end
    end
    table.sort(out)
    return out
end

-- After OPEN_AT: who gave whom, for opened globes only.
function WV:Chain()
    local out = {}
    if self:Now() < self.OPEN_AT then return out end
    for recv in pairs(self:Store().opens) do
        local g = self:Received(recv)
        if g then
            out[#out + 1] = { from = g.from, to = self:NameOf(recv), scene = g.scene, rarity = g.rarity, at = self:Store().opens[recv].at }
        end
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    return out
end

----------------------------------------------------------------------
-- Receiving and catching up
----------------------------------------------------------------------
function WV:Snapshot()
    local s = self:Store()
    local ent, wr, op = {}, {}, {}
    for k, e in pairs(s.entrants) do ent[k] = e end
    for k, w in pairs(s.wraps) do wr[k] = w end
    for k, o in pairs(s.opens) do op[k] = o end
    local th, pb = {}, {}
    for k, t in pairs(s.thanks or {}) do th[k] = t end
    for k, p in pairs(s.pubs or {}) do pb[k] = p end
    return { y = self.YEAR, ent = ent, draw = s.draw, wr = wr, op = op, th = th, pb = pb }
end

function WV:TakeSnapshot(d)
    if type(d) ~= "table" or d.y ~= self.YEAR then return false end
    local any = false
    for k, e in pairs(type(d.ent) == "table" and d.ent or {}) do any = takeEntrant(k, e) or any end
    if d.draw then any = takeDraw(d.draw) or any end
    for k, w in pairs(type(d.wr) == "table" and d.wr or {}) do any = takeWrap(k, w) or any end
    for k, o in pairs(type(d.op) == "table" and d.op or {}) do any = takeOpen(k, o) or any end
    for k, t in pairs(type(d.th) == "table" and d.th or {}) do any = takeThanks(k, t) or any end
    for k, p in pairs(type(d.pb) == "table" and d.pb or {}) do any = takePub(k, p) or any end
    return any
end

function WV:OnSync(env, sender)
    local d = env and env.data
    if type(d) ~= "table" or self.demo then return end
    local act, sk = env.act, keyOf(sender)
    local any = false
    if act == "ent" then
        if d.k == sk then any = takeEntrant(d.k, d.e) end            -- each about themselves
    elseif act == "draw" then
        if GuildOS:IsOfficerByName(sender) then any = takeDraw(d.d) end
        local mine = self:Store().draw
        if not any and mine and type(d.d) == "table" and d.d.seed ~= mine.seed then self:_ResendDraw() end
    elseif act == "wrap" then
        if d.k == sk then any = takeWrap(d.k, d.w); self:_CheckCircle(d.k, d.w) end
    elseif act == "open" then
        if d.k == sk then any = takeOpen(d.k, d.o) end
    elseif act == "thx" then
        if d.k == sk then any = takeThanks(d.k, d.t) end
    elseif act == "pub" then
        if d.k == sk then any = takePub(d.k, d.p) end
    elseif act == "mine" then
        if d.k == sk then
            if d.e then any = takeEntrant(d.k, d.e) or any end
            if d.w then any = takeWrap(d.k, d.w) or any; self:_CheckCircle(d.k, d.w) end
            if d.o then any = takeOpen(d.k, d.o) or any end
            if d.t then any = takeThanks(d.k, d.t) or any end
            if d.p then any = takePub(d.k, d.p) or any end
        end
    elseif act == "pull" then
        self:_AnswerPull()
    elseif act == "snap" then
        self._snapSeenAt = GetTime and GetTime() or 0
        self._snapSeenWraps = type(d.wr) == "table" and countKeys(d.wr) or 0
        any = self:TakeSnapshot(d)
        local mine = self:Store().draw
        if type(d.draw) == "table" and mine and d.draw.seed ~= mine.seed then self:_ResendDraw() end
    end
    if WV._circleFixed then WV._circleFixed = nil; self:_AfterCircleFix() end
    if any then changed() end
end

-- Two circles (issue: the Chimney at 1 of 83). Every client keeps the earliest draw, but a client that never heard
-- it may hold a later one, and globes wrapped there go to the wrong Outlaw. A globe whose receiver is not its giver's
-- receiver here, or a later draw on the wire, shows that somebody holds another circle: an officer's client sends
-- the circle it holds again (at most every two minutes), and every client keeps the earlier one.
function WV:_CheckCircle(k, w)
    if type(w) ~= "table" or not self:Store().draw then return end
    local want = self:Pairs()[k]
    if want and w.to ~= want then self:_ResendDraw() end
end
function WV:_ResendDraw()
    local s = self:Store()
    if self.demo or not s.draw or not GuildOS:IsOfficer() then return end
    local t = GetTime and GetTime() or 0
    if self._drawResentAt and t - self._drawResentAt < 120 then return end
    self._drawResentAt = t
    GuildOS.Compat.After(3 + math.random() * 7, function() publish("draw", { d = s.draw }) end)
end
-- This client just took the earlier circle in place of the one it held: if this character's globe was wrapped for
-- the other circle, it no longer counts. Say so, once.
function WV:_AfterCircleFix()
    local s, k = self:Store(), keyOf(me())
    local w, to = s.wraps[k], self:MyReceiver()
    if w and to and w.to ~= to and self:Phase() == "wrapping" and self._toldRewrap ~= s.draw.seed then
        self._toldRewrap = s.draw.seed
        GuildOS:Print("|cffFFD700Winter Veil:|r your game had an old copy of the Secret Santa circle, so the globe you wrapped went to the wrong Outlaw. Your real Secret Santa match is |cffffffff" .. self:NameOf(to) .. "|r. Open the Winter Veil tab and wrap again.")
    end
end

-- Somebody asked for the event: one answer is enough, so wait a moment and stay quiet if another came first,
-- unless that answer carried fewer globes than this client holds (each client only hears the wraps sent while it
-- was online, so the first answer can be missing many; issue: the Chimney stuck at 1 of 83).
function WV:_AnswerPull()
    local s = self:Store()
    if not next(s.entrants) then return end
    local t = GetTime and GetTime() or 0
    if self._answeredAt and t - self._answeredAt < 120 then return end
    local asked = t
    GuildOS.Compat.After(2 + math.random() * 8, function()
        if (self._snapSeenAt or -1) >= asked and (self._snapSeenWraps or 0) >= countKeys(s.wraps) then return end
        self._answeredAt = GetTime and GetTime() or 0
        publish("snap", self:Snapshot())
    end)
end

function WV:Pull() publish("pull", {}) end

-- Once per login, re-send this character's own part (sign-up, globe, opening, thank-you, gallery choice). The live
-- message only reached guildmates online at the time; this lets everyone online now merge it (each merge keeps the
-- newer stamp, so a repeat changes nothing). One small message per login.
function WV:PushMine()
    if self.demo or not self:Visible() then return end
    local s, k = self:Store(), keyOf(me())
    if not k then return end
    local d = { k = k, e = s.entrants[k], w = s.wraps[k], o = s.opens[k], t = s.thanks and s.thanks[k], p = s.pubs and s.pubs[k] }
    if not (d.e or d.w or d.o or d.t or d.p) then return end
    publish("mine", d)
end

-- Lines for the officers' event health view (/outlawos event).
function WV:Health()
    local r, c = self:Status(), self:Chimney()
    local L = {}
    L[#L + 1] = string.format("Phase: %s. Signed up: %d. Draw: %s.", self:Phase(), r.entrants, r.draw)
    if c.pairs > 0 then
        L[#L + 1] = string.format("Wrapped: %d of %d (%d%%).", c.wrapped, c.pairs, math.floor((c.share or 0) * 100))
        L[#L + 1] = string.format("Gifts held here: %d. Wrapped for another circle: %d. From someone not in this draw: %d. After wrapping closed: %d.",
            r.wraps, r.otherDraw, r.noPair, r.late)
        if r.otherDraw > 0 then L[#L + 1] = "  Gifts for another circle: those players' games hold an old draw. They are told to wrap again once they hear this one (they need this build)." end
        local un = self:Unwrapped()
        if #un > 0 and #un <= 40 then L[#L + 1] = "Not wrapped yet (" .. #un .. "): " .. table.concat(un, ", ")
        elseif #un > 40 then L[#L + 1] = "Not wrapped yet: " .. #un .. " (/veil unwrapped lists them)" end
    end
    return L
end

-- What this client holds, to find out why the Chimney shows fewer globes than people say they wrapped.
function WV:Status()
    local s, p = self:Store(), self:Pairs()
    local r = { entrants = #self:Entrants(), pairs = 0, wraps = countKeys(s.wraps), counted = 0, otherDraw = 0, late = 0, noPair = 0,
        draw = s.draw and string.format("%s by %s", date("%b %d %H:%M", s.draw.at), tostring(s.draw.by or "?")) or "none" }
    for _ in pairs(p) do r.pairs = r.pairs + 1 end
    for g, w in pairs(s.wraps) do
        local want = p[g]
        if not want then r.noPair = r.noPair + 1
        elseif w.to ~= want then r.otherDraw = r.otherDraw + 1
        elseif (w.at or 0) > self.WRAP_UNTIL then r.late = r.late + 1
        else r.counted = r.counted + 1 end
    end
    return r
end

-- An officer online after sign-ups close draws on their own, unless somebody else already did.
function WV:_AutoDraw()
    if self.demo or not self:MayDraw() then return end
    -- Only right after sign-ups close. Later, a missing draw here means this client has not heard it yet (the
    -- catch-up answer is large and can take a while), not that nobody drew: a second circle splits the guild.
    -- An officer can still /veil draw by hand.
    if self:Now() > self.JOIN_UNTIL + 2 * 3600 then return end
    -- Ask the guild for the event first, then wait a few minutes (a different wait for every officer) so an
    -- answer that is already on its way lands before we draw. If anyone has drawn by then, we do not.
    self:Pull()
    GuildOS.Compat.After(120 + math.random() * 240, function()
        if self:MayDraw() then self:Pull(); GuildOS.Compat.After(20, function() if self:MayDraw() then self:Draw() end end) end
    end)
end

-- One line for the login catch-up: what this character still has to do, if anything.
function WV:LoginNote()
    if not self:IsIn() then return nil end
    local ph = self:Phase()
    if ph == "wrapping" and not self:MyWrap() then return "|cff66ccffWinter Veil:|r your gift is not wrapped yet (/veil)" end
    if ph == "open" and not self:IsOpened() and self:MyReceiver() then return "|cff66ccffWinter Veil:|r your globe is ready to open (/veil)" end
    return nil
end

function WV:Initialize()
    if GuildOS.SyncService then
        GuildOS.SyncService.GUILD_ONLY_DOMAINS.veil = true
        GuildOS.SyncService:On("veil", function(env, sender) WV:OnSync(env, sender) end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", function(self_, ev, isLogin, isReload)
        if not WV:Visible() then return end
        if isLogin or isReload then
            GuildOS.Compat.After(20 + math.random() * 10, function() WV:Pull() end)
            GuildOS.Compat.After(40 + math.random() * 30, function() WV:PushMine() end)
            GuildOS.Compat.After(150, function() WV:_AutoDraw() end)
            GuildOS.Compat.After(50, function()
                local ok, msg = pcall(WV.LoginNote, WV)
                if ok and msg then GuildOS:CatchUp(msg) end
            end)
        end
    end)
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(300, function() GuildOS:SafeCall(WV._AutoDraw, WV) end)
    end
end

----------------------------------------------------------------------
-- The preview (TEST builds): a made-up event on this client only, at any phase. Nothing goes on the wire.
----------------------------------------------------------------------
local DEMO_NAMES = { "Genevieve Hunt", "Ryzen Moros", "Korgran Ironborne", "Healz Dawnbreaker", "Raistlin Danuz",
    "Wizzly Crusher", "Exadus Arrowstorm", "Donut Glitterblast", "Essanance Serilia", "Cid Elwynn" }
-- Only the Guild Master (or a test build) may preview. It runs on this client alone.
function WV:MayPreview()
    if GuildOS.TEST_BUILD then return true end
    local ok, gm = pcall(GuildOS.Compat.IsGuildLeader)
    return ok and gm and true or false
end

function WV:Preview(phase)
    if not self:MayPreview() then GuildOS:Print("The Winter Veil preview is for the Guild Master."); return end
    if phase == "off" then
        self.demo, self.clockShift, self.preview = nil, 0, nil
        changed(); self:Pull(); GuildOS:Print("Winter Veil preview off."); return
    end
    local real = (GetServerTime and GetServerTime()) or time()
    local at = ({ join = self.JOIN_UNTIL - 86400 * 3, draw = self.JOIN_UNTIL + 600, wrap = self.JOIN_UNTIL + 86400 * 2, wrapped = self.JOIN_UNTIL + 86400 * 2,
        full = self.WRAP_UNTIL + 3600, open = self.OPEN_AT + 3600, opened = self.OPEN_AT + 3600 })[phase or ""]
    if not at then GuildOS:Print("/veil preview join | draw | wrap | wrapped | full | open | opened | off"); return end
    self.preview = true
    self.clockShift = at - real
    local mine = me()
    local d = { entrants = {}, wraps = {}, opens = {} }
    self.demo = d
    if GuildOS.WakeFestival then GuildOS:WakeFestival(self) end
    local list = { keyOf(mine) }
    d.entrants[keyOf(mine)] = { n = mine, c = select(2, UnitClass("player")), at = at - 86400 * 5 }
    local classes = { "HUNTER", "ROGUE", "WARRIOR", "PRIEST", "MAGE", "WARLOCK", "HUNTER", "PALADIN", "DRUID", "PALADIN" }
    for i, n in ipairs(DEMO_NAMES) do
        if n:lower() ~= mine:lower() then
            d.entrants[n:lower()] = { n = n, c = classes[i], at = at - 86400 * 4 }
            list[#list + 1] = n:lower()
        end
    end
    table.sort(list)
    if phase ~= "join" and phase ~= "draw" then
        d.draw = { seed = "demo1234", at = self.JOIN_UNTIL + 600, by = "Korgran Ironborne", list = list }
        local p = WV.Circle("demo1234", list)
        local i = 0
        for g, r in pairs(p) do
            i = i + 1
            local wrapIt = (phase == "full" or phase == "open" or phase == "opened") or (g ~= keyOf(mine) and i % 3 ~= 0)
            if phase == "wrapped" and g == keyOf(mine) then wrapIt = true end
            if wrapIt then
                local note = (g == keyOf(mine)) and "A little holiday cheer from your Outlaw family!" or "Keep climbing, Outlaw! May your adventures be legendary!"
                d.wraps[g] = { to = r, s = WV.Seal(self.SCENES[(i % 5) + 1] .. "|" .. note, "demo1234:" .. r), at = self.JOIN_UNTIL + 3600 * i }
            end
        end
        if phase == "opened" then
            for _, k in ipairs(list) do d.opens[k] = { at = at - 600 } end
        end
    end
    changed()
    GuildOS:Print("Winter Veil preview: " .. phase .. ". Nothing is sent to the guild. /veil preview off to stop.")
end

SLASH_OUTLAWOSVEIL1 = "/veil"
SlashCmdList.OUTLAWOSVEIL = function(msg)
    local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "preview" then WV:Preview((arg or ""):lower())
    elseif cmd == "ceremony" then
        -- The Guild Master rehearses an opening: /veil ceremony common | rare | epic | legendary
        local r = (arg or ""):lower()
        local P = GuildOS.WinterVeilPanel
        if not WV:MayPreview() then GuildOS:Print("The rehearsal is for the Guild Master.")
        elseif not (r == "common" or r == "rare" or r == "epic" or r == "legendary") then GuildOS:Print("/veil ceremony common | rare | epic | legendary")
        elseif not (P and P.ui and P.ui.c and P.ui.c:IsVisible()) then GuildOS:Print("Open the Winter Veil tab first.")
        else P:Ceremony(r) end
    elseif cmd == "pull" then WV:Pull(); GuildOS:Print("Asked the guild for the Winter Veil event.")
    elseif cmd == "status" then
        local r = WV:Status()
        GuildOS:Print(string.format("Winter Veil here: draw %s, %d joined, %d pairs. Globes held %d: %d counted, %d for another draw, %d from someone not in this draw, %d after wrapping closed.",
            r.draw, r.entrants, r.pairs, r.wraps, r.counted, r.otherDraw, r.noPair, r.late))
    elseif cmd == "draw" then
        if WV:Draw() then GuildOS:Print("Drew the Winter Veil circle.") else GuildOS:Print("The draw needs an officer, sign-ups closed and at least 4 Outlaws.") end
    elseif cmd == "clues" then
        local list, any = WV:Clues(), false
        for i, c in ipairs(list) do
            if c.open then any = true; GuildOS:Print("Clue " .. i .. ": " .. c.text)
            else GuildOS:Print("Clue " .. i .. ": unlocks " .. date("%b %d", c.at) .. ".") end
        end
        if #list == 0 then GuildOS:Print("No clues yet: they start after the draw, for Outlaws in it.") end
    elseif cmd == "unwrapped" then
        if not GuildOS:IsOfficer() then GuildOS:Print("Officers only.") return end
        local list = WV:Unwrapped()
        GuildOS:Print(#list == 0 and "Everyone has wrapped!" or ("Not wrapped yet (" .. #list .. "): " .. table.concat(list, ", ")))
    elseif cmd == "mismatch" then
        if not GuildOS:IsOfficer() then GuildOS:Print("Officers only.") return end
        local list = WV:Mismatched()
        GuildOS:Print(#list == 0 and "No globes are wrapped for another circle." or ("Wrapped for another circle (" .. #list .. "), they need to update, /reload and wrap again: " .. table.concat(list, ", ")))
    elseif cmd == "gallery" then
        local P = GuildOS.WinterVeilPanel
        if P and P.ShowGallery then P:ShowGallery("gallery") end
    else
        local c = WV:Chimney()
        GuildOS:Print(string.format("Winter Veil: %s, %d joined, %s.", WV:Phase(), #WV:Entrants(),
            c.pairs > 0 and string.format("Chimney %d%% (%d of %d)", math.floor((c.share or 0) * 100), c.wrapped, c.pairs) or "not drawn yet"))
        GuildOS:Print("/veil clues (hints about your Santa), /veil gallery, /snowball <name>")
        if GuildOS:IsOfficer() then GuildOS:Print("/veil draw (after sign-ups close), /veil unwrapped, /veil mismatch, /veil pull, /veil status" .. (WV:MayPreview() and ", /veil preview <phase>, /veil ceremony <rarity>" or "")) end
    end
end

----------------------------------------------------------------------
-- Self-tests
----------------------------------------------------------------------
if GuildOS.SelfTest then
    GuildOS.SelfTest:Register("winterveil.seal_roundtrip", function()
        local k = "seed:receiver"
        local s = WV.Seal("tree|Merry Veil!", k)
        if WV.Unseal(s, k) ~= "tree|Merry Veil!" then return false, "seal does not round-trip" end
        if WV.Unseal(s, "other") == "tree|Merry Veil!" then return false, "another key opened it" end
        return true
    end)
    GuildOS.SelfTest:Register("winterveil.circle", function()
        local list = { "a", "b", "c", "d", "e" }
        local p = WV.Circle("seed", list)
        local seen, n = {}, 0
        for g, r in pairs(p) do
            if g == r then return false, "drew themselves" end
            if seen[r] then return false, "received twice" end
            seen[r] = true; n = n + 1
        end
        if n ~= 5 then return false, "not everyone gives" end
        local q = WV.Circle("seed", list)
        for g, r in pairs(p) do if q[g] ~= r then return false, "not the same on every client" end end
        return true
    end)
    GuildOS.SelfTest:Register("winterveil.rarity", function()
        if WV.RarityOf(0, false, false) ~= "common" or WV.RarityOf(59, false, false) ~= "common" then return false, "common" end
        if WV.RarityOf(60, false, false) ~= "rare" or WV.RarityOf(97, false, false) ~= "legendary" then return false, "bands" end
        if WV.RarityOf(19, true, false) ~= "common" or WV.RarityOf(20, true, false) ~= "rare" then return false, "full" end
        if WV.RarityOf(97, false, true) ~= "legendary" or WV.RarityOf(0, false, true) ~= "rare" then return false, "caprice" end
        return true
    end)
    GuildOS.SelfTest:Register("winterveil.note", function()
        if WV.CleanNote("hi @you") then return false, "@ kept" end
        if WV.CleanNote("see www.x.com") then return false, "link kept" end
        if WV.CleanNote(string.rep("a", 81)) then return false, "81 kept" end
        local ok, n = WV.CleanNote("  Merry   Veil!  ")
        if not ok or n ~= "Merry Veil!" then return false, "spaces" end
        return true
    end)
end
