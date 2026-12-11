----------------------------------------------------------------------
-- OutlawOS - Lunar New Year: the Year of the Goat (Feb 6 to Feb 20, 2027)
--
-- Four things to do during the festival, each held by every member's OutlawOS and passed on, so nothing needs a
-- host online:
--   Red Envelopes   send an envelope with a short note to up to 8 guildmates (one each). It waits sealed for
--                   its receiver, who opens it when they like: the note, its sender and a handful of lucky coins.
--   Lantern Wishes  write one wish. Every lantern waits on the ground until RELEASE_AT (Feb 20), when they all
--                   rise together and the whole guild can read them.
--   Elder Passport  speak to the Lunar Festival elders in the game: each one stamps the passport by itself.
--   Zodiac Fortune  one fortune a day for the Year of the Goat; the days drawn count up.
-- Keepsakes (Modules/Keepsakes.lua): Red Envelope (send one), Sky Lantern (write a wish), Elder's Passport (8
-- elders), Jade Elder Seal (20 elders), Golden Goat (fortunes on 7 days), and the Lunar Festival Firecracker for
-- doing all four (an envelope, a wish, 8 elders, 7 fortunes).
--
-- Wire: SyncService domain "lunar", guild only. Every act is about its sender: "env" (an envelope they sent),
-- "open" (an envelope they opened), "wish", "prog" (their passport and fortune counts). "pull" asks for the event,
-- "snap" answers with all of it from one client.
----------------------------------------------------------------------
local LN = {}
GuildOS.LunarNewYear = LN

LN.YEAR        = 2027
-- All on the server's clock (Central, UTC-6): midnight server time is 1 AM Eastern.
LN.SHOW_FROM   = 1801893600   -- Sat Feb 6 2027 00:00 server: the festival starts, the tab appears
LN.RELEASE_AT  = 1803103200   -- Sat Feb 20 00:00 server: wishes close and the lanterns rise
LN.SHOW_UNTIL  = 1803189600   -- Sun Feb 21 00:00 server: the tab goes (keepsakes stay)
LN.DAYS        = 15
LN.MAX_SENT    = 8
LN.NOTE_MAX    = 60
LN.WISH_MAX    = 80
LN.ELDERS_GOAL = 8
LN.ELDERS_JADE = 20
LN.FORTUNE_GOAL = 7

LN.DESIGNS = { "goat", "coin", "lantern", "blossom" }
LN.DESIGN_NAME = { goat = "Golden Goat", coin = "Lucky Coin", lantern = "Red Lantern", blossom = "Plum Blossom" }
local DESIGN_SET = {}
for _, d in ipairs(LN.DESIGNS) do DESIGN_SET[d] = true end
LN.DESIGN_SET = DESIGN_SET

LN.FORTUNES = {
    "A stubborn goat climbs the highest cliff. Your patience reaches the top this year.",
    "The road through the Burning Steppes is long, but it ends at a warm hearth.",
    "Someone in the guild owes you a favor. Collect it kindly.",
    "A rare drop waits where you least expect it. Look twice before you vendor.",
    "Fire Goat years reward the bold. Pull the extra pack. Your healer agrees. Probably.",
    "An old friend logs in soon. Say hello first.",
    "Coins saved now become mounts later. The goat knows.",
    "Your next dungeon run goes smoothly. Mostly. Someone will still pull the patrol.",
    "Luck follows the generous. Send that envelope.",
    "A quiet night of fishing brings a loud surprise.",
    "The elders smile on travelers. Visit one more than you planned.",
    "A goat never looks down while climbing. Neither should you.",
    "Today is a good day to finish the quest you keep abandoning.",
    "Fortune hides in the auction house at odd hours.",
    "Your wish has already been heard. Keep it anyway.",
    "Red brings luck, gold brings wealth, and repairs bring humility.",
    "Laughter in guild chat tonight. Be the reason.",
    "An honest trade made today pays back twice.",
    "The lantern you light for others lights your road too.",
    "A clever plan beats a big axe. Today, at least.",
    "New faces bring new luck. Welcome the next recruit warmly.",
    "Your gear will improve before the moon is full again.",
    "Where the goat grazes, the grass grows back greener. Share your knowledge.",
    "A long wait ends well. The tank is on the way.",
    "Ten thousand gold starts with a single copper. And a lot of copper ore.",
    "The stars favor rogues today. Check behind you.",
    "Fireworks over Moonglade carry your name this year.",
    "The bravest Outlaw is the one who says 'one more run.'",
    "Good fortune is a group activity. Invite someone.",
    "The Fire Goat leaps over every wall. You will too.",
}
LN.LUCKY_COLOR = { "Crimson", "Gold", "Jade", "Ivory", "Plum", "Amber", "Ember Orange", "Midnight Blue" }
LN.LUCKY_PLACE = { "Moonglade", "Ironforge", "Stormwind", "Goldshire", "Booty Bay", "Stranglethorn", "Thunder Bluff",
    "Orgrimmar", "the Hinterlands", "Darnassus", "Gadgetzan", "Feralas", "Westfall", "Ashenvale", "Undercity", "Silithus" }

local listeners = {}
function LN:Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    if GuildOS.Keepsakes and GuildOS.Keepsakes.Forget then pcall(GuildOS.Keepsakes.Forget, GuildOS.Keepsakes) end
    for _, fn in ipairs(listeners) do pcall(fn) end
end
LN._changed = changed

----------------------------------------------------------------------
-- Clock, names, storage
----------------------------------------------------------------------
LN.clockShift = 0      -- the preview's pretend clock
function LN:Now() return ((GetServerTime and GetServerTime()) or time()) + (self.clockShift or 0) end

local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^-]+)") or n
end
local function keyOf(n) local s = short(n); return s and s:lower() or nil end
LN.KeyOf = keyOf
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) end
LN.Me = me
local function clip(s, n)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[|%c]", "")
    if s == "" then return nil end
    return s:sub(1, n)
end
local function num(v) v = tonumber(v); if v and v == v and v ~= math.huge and v ~= -math.huge then return v end end
local function okTime(at) return at and at > 1700000000 and at <= LN:Now() + 86400 end

function LN:Store()
    if self.demo then return self.demo end
    local db = GuildOS.db
    if not db then return { env = {}, opens = {}, wishes = {}, prog = {} } end
    db.lunar = db.lunar or {}
    local s = db.lunar[self.YEAR]
    if not s then s = {}; db.lunar[self.YEAR] = s end
    s.env, s.opens, s.wishes, s.prog = s.env or {}, s.opens or {}, s.wishes or {}, s.prog or {}
    return s
end

-- This character's own passport and fortunes (kept on this character, never taken from the wire).
function LN:Mine()
    if self.demo then self.demo.mine = self.demo.mine or { elders = {}, fortunes = {} }; return self.demo.mine end
    local p = GuildOS.db and GuildOS.db.profile
    if not p then return { elders = {}, fortunes = {} } end
    p.lunar = p.lunar or {}
    local m = p.lunar[self.YEAR]
    if not m then m = {}; p.lunar[self.YEAR] = m end
    m.elders, m.fortunes = m.elders or {}, m.fortunes or {}
    return m
end

----------------------------------------------------------------------
-- Text checks and the dice (FNV-1a 32, the same on every client)
----------------------------------------------------------------------
local function utf8len(s) local _, n = s:gsub("[^\128-\191]", ""); return n end
function LN.CleanText(raw, max)
    if raw == nil then return true, "" end
    if type(raw) ~= "string" then return false, "That text cannot be sent." end
    local s = raw:gsub("[\t\r\n]", " ")
    if s:find("[%z\1-\31\127]") then return false, "That text has a character it cannot carry." end
    s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if utf8len(s) > max then return false, "Keep it to " .. max .. " characters." end
    if s:find("[@`*_~<>%[%]|\\#]") then return false, "No @, links or formatting marks, please." end
    local low = s:lower()
    if low:find("https?:") or low:find("www%.") or low:find("%.com") or low:find("%.gg") or low:find("%.net") then
        return false, "Links can't be sent."
    end
    return true, s
end

-- 32-bit multiply without losing bits in a double: split a into 16-bit halves.
local function mul32(a, b)
    local ah, al = math.floor(a / 65536), a % 65536
    return ((ah * b) % 65536 * 65536 + al * b) % 4294967296
end
function LN.Fnv(s)
    local h = 2166136261
    for i = 1, #s do
        h = bit.bxor(h, s:byte(i)) % 4294967296
        h = mul32(h, 16777619)
    end
    return h
end
local function roll(what, n) return LN.Fnv(what) % n end

----------------------------------------------------------------------
-- Phases
----------------------------------------------------------------------
function LN:Visible()
    local t = self:Now()
    return self.demo ~= nil or (t >= self.SHOW_FROM and t < self.SHOW_UNTIL)
end
function LN:Running() local t = self:Now(); return t >= self.SHOW_FROM and t < self.SHOW_UNTIL end
function LN:Released() return self:Now() >= self.RELEASE_AT end
-- Day 1 to 15 of the festival (server midnights), or nil outside it.
function LN:Day()
    local t = self:Now()
    if t < self.SHOW_FROM then return nil end
    local d = math.floor((t - self.SHOW_FROM) / 86400) + 1
    if d > self.DAYS then return nil end
    return d
end

----------------------------------------------------------------------
-- Merges (idempotent; each is about its sender)
----------------------------------------------------------------------
local function takeEnv(from, to, e)
    if type(from) ~= "string" or type(to) ~= "string" or type(e) ~= "table" or from == to then return false end
    if #from > 48 or #to > 48 then return false end
    local at, d, n = num(e.at), e.d, e.n
    if not okTime(at) or not DESIGN_SET[d] then return false end
    local okN, note = LN.CleanText(n, LN.NOTE_MAX)
    if not okN then return false end
    local s = LN:Store()
    s.env[from] = s.env[from] or {}
    local mine = s.env[from]
    if mine[to] then return false end                      -- one envelope per receiver, never rewritten
    local count = 0
    for _ in pairs(mine) do count = count + 1 end
    if count >= LN.MAX_SENT then return false end
    mine[to] = { d = d, n = note, at = at, fn = clip(e.fn, 48), tn = clip(e.tn, 48), fc = clip(e.fc, 16) }
    return true
end
local function takeOpen(recv, from, at)
    if type(recv) ~= "string" or type(from) ~= "string" then return false end
    at = num(at)
    if not okTime(at) then return false end
    local s = LN:Store()
    s.opens[recv] = s.opens[recv] or {}
    if s.opens[recv][from] then return false end
    s.opens[recv][from] = at
    return true
end
local function takeWish(k, w)
    if type(k) ~= "string" or type(w) ~= "table" or #k > 48 then return false end
    local at = num(w.at)
    if not okTime(at) or at >= LN.RELEASE_AT then return false end
    local ok, text = LN.CleanText(w.w, LN.WISH_MAX)
    if not ok or text == "" then return false end
    local n = clip(w.n, 48)
    if not n or n:lower() ~= k then return false end
    local s = LN:Store()
    local cur = s.wishes[k]
    if cur and (cur.at or 0) >= at then return false end
    s.wishes[k] = { n = n, w = text, at = at, c = clip(w.c, 16), first = (cur and cur.first) or at }
    return true
end
local function takeProg(k, p)
    if type(k) ~= "string" or type(p) ~= "table" or #k > 48 then return false end
    local s = LN:Store()
    local cur = s.prog[k] or {}
    local out, any = {}, false
    local function count(f, max)
        local v = num(p[f]); v = v and math.max(0, math.min(max, math.floor(v))) or 0
        out[f] = math.max(cur[f] or 0, v); if out[f] ~= (cur[f] or 0) then any = true end
    end
    local function stamp(f)
        local v = num(p[f])
        if v and okTime(v) and (not cur[f] or v < cur[f]) then out[f] = v; any = true else out[f] = cur[f] end
    end
    count("el", 200); count("fd", LN.DAYS)
    stamp("e8"); stamp("e20"); stamp("f7")
    if not any then return false end
    s.prog[k] = out
    return true
end
LN._take = { env = takeEnv, open = takeOpen, wish = takeWish, prog = takeProg }

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
local function publish(act, data)
    if LN.demo or not GuildOS.SyncService then return end
    GuildOS.SyncService:Publish("lunar", act, data, { priority = "NORMAL" })
end

-- A guildmate by name: their roster name and class, or nil.
function LN:Guildmate(name)
    if self.demo then
        local k = keyOf(name)
        for _, n in ipairs(self.DEMO_NAMES) do if n:lower() == k or (n:match("^(%S+)") or ""):lower() == k then return n, "MAGE" end end
        return nil
    end
    name = short(name and name:gsub("^%s+", ""):gsub("%s+$", ""))
    if not name or name == "" then return nil end
    local idx = GuildOS.Compat.FindGuildRosterIndex and GuildOS.Compat.FindGuildRosterIndex(name)
    if not idx then
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local full = GetGuildRosterInfo(i)
            if full and (short(full) or ""):lower() == name:lower() then idx = i break end
        end
    end
    if not idx then return nil end
    local full, _, _, _, _, _, _, _, _, _, cls = GetGuildRosterInfo(idx)
    return short(full), cls
end

function LN:Sent()
    return self:Store().env[keyOf(me())] or {}
end
function LN:SentCount()
    local n = 0
    for _ in pairs(self:Sent()) do n = n + 1 end
    return n
end

-- Send an envelope. Returns true, or false and why.
function LN:SendEnvelope(to, design, note)
    if not self:Running() then return false, "The festival isn't running." end
    local name, cls = self:Guildmate(to)
    if not name then return false, "That name isn't in the guild." end
    local from, tk = keyOf(me()), keyOf(name)
    if tk == from then return false, "You can't send an envelope to yourself." end
    if not DESIGN_SET[design] then return false, "Pick an envelope." end
    local ok, text = LN.CleanText(note, self.NOTE_MAX)
    if not ok then return false, text end
    if self:Sent()[tk] then return false, "You already sent " .. name .. " an envelope." end
    if self:SentCount() >= self.MAX_SENT then return false, "You've sent all " .. self.MAX_SENT .. " envelopes." end
    local e = { d = design, n = text, at = self:Now(), fn = me(), tn = name, fc = select(2, UnitClass("player")) }
    if not takeEnv(from, tk, e) then return false, "That envelope couldn't be sent." end
    publish("env", { k = from, to = tk, e = e })
    changed()
    return true, name
end

-- Envelopes for this character: { { from, name, d, n, at, opened, coins } }, sealed ones first.
function LN:Inbox(k)
    k = k or keyOf(me())
    local s, out = self:Store(), {}
    local opens = s.opens[k] or {}
    for from, list in pairs(s.env) do
        local e = type(list) == "table" and list[k]
        if e then
            out[#out + 1] = { from = from, name = e.fn or from, cls = e.fc, d = e.d, n = e.n, at = e.at,
                opened = opens[from], coins = self.Coins(from, k) }
        end
    end
    table.sort(out, function(a, b)
        if (a.opened ~= nil) ~= (b.opened ~= nil) then return a.opened == nil end
        return (a.at or 0) > (b.at or 0)
    end)
    return out
end
function LN:SealedCount() local n = 0; for _, e in ipairs(self:Inbox()) do if not e.opened then n = n + 1 end end; return n end

-- Lucky coins in an envelope: 8 to 88, the same on every screen. An 8 in the number is extra lucky.
function LN.Coins(from, to) return 8 + roll("coins:" .. tostring(from) .. ">" .. tostring(to), 81) end

function LN:OpenEnvelope(from)
    local k = keyOf(me())
    local s = self:Store()
    local e = s.env[from] and s.env[from][k]
    if not e then return nil end
    local at = self:Now()
    if takeOpen(k, from, at) then publish("open", { k = k, from = from, at = at }) end
    changed()
    return e
end

-- Wishes
function LN:MyWish() return self:Store().wishes[keyOf(me())] end
function LN:SetWish(text)
    if not self:Running() then return false, "The festival isn't running." end
    if self:Released() then return false, "The lanterns have already risen." end
    local ok, w = LN.CleanText(text, self.WISH_MAX)
    if not ok then return false, w end
    if w == "" then return false, "Write a wish first." end
    local data = { n = me(), w = w, at = self:Now(), c = select(2, UnitClass("player")) }
    local k = keyOf(me())
    local cur = self:Store().wishes[k]
    if cur and cur.at >= data.at then data.at = cur.at + 1 end
    if not takeWish(k, data) then return false, "That wish couldn't be saved." end
    publish("wish", { k = k, w = data })
    changed()
    return true
end
function LN:Lanterns()
    local out = {}
    for k, w in pairs(self:Store().wishes) do out[#out + 1] = { k = k, n = w.n, w = w.w, c = w.c, at = w.at } end
    table.sort(out, function(a, b) return (a.at or 0) < (b.at or 0) end)
    return out
end

----------------------------------------------------------------------
-- Passport and fortunes (this character's own, published as counts for the keepsakes)
----------------------------------------------------------------------
function LN:ElderList()
    local out = {}
    for name, at in pairs(self:Mine().elders) do out[#out + 1] = { name = name, at = at } end
    table.sort(out, function(a, b) return a.at < b.at end)
    return out
end
function LN:ElderCount() return #self:ElderList() end

local function myProgress()
    local m = LN:Mine()
    local el = LN:ElderList()
    local fd = {}
    for d, at in pairs(m.fortunes) do fd[#fd + 1] = at end
    table.sort(fd)
    return { el = #el, e8 = el[LN.ELDERS_GOAL] and el[LN.ELDERS_GOAL].at or nil, e20 = el[LN.ELDERS_JADE] and el[LN.ELDERS_JADE].at or nil,
        fd = #fd, f7 = fd[LN.FORTUNE_GOAL] }
end
-- `force`: send even when nothing changed here (at login, for guildmates who were offline when it did).
function LN:PublishProgress(force)
    local k = keyOf(me())
    local p = myProgress()
    local any = takeProg(k, p)
    if any or (force and (p.el > 0 or p.fd > 0)) then publish("prog", { k = k, p = p }) end
    if any then changed() end
end

-- An NPC the player is speaking to. A Lunar Festival elder's name starts with "Elder".
function LN:NoteElder(unit)
    if not self:Running() or self:Now() >= self.SHOW_UNTIL then return false end
    unit = unit or "npc"
    if not (UnitExists and UnitExists(unit)) or (UnitIsPlayer and UnitIsPlayer(unit)) then return false end
    local name = UnitName(unit)
    if type(name) ~= "string" or not name:match("^Elder %a") or #name > 40 then return false end
    local m = self:Mine()
    if m.elders[name] then return false end
    m.elders[name] = self:Now()
    local n = self:ElderCount()
    GuildOS:Print(string.format("|cffff4040Elder Passport:|r stamped for %s (%d).", name, n))
    if n == self.ELDERS_GOAL then GuildOS:Print("|cffffd200Your Elder's Passport is complete!|r") end
    if n == self.ELDERS_JADE then GuildOS:Print("|cffffd200The elders grant you their Jade Seal!|r") end
    self:PublishProgress()
    changed()
    return true
end

-- Today's fortune for this character: { text, color, place, number, drawn }.
function LN:FortuneOf(name, day)
    local seed = tostring(keyOf(name) or "") .. ":" .. self.YEAR .. ":" .. tostring(day)
    return {
        text   = self.FORTUNES[roll("f:" .. seed, #self.FORTUNES) + 1],
        color  = self.LUCKY_COLOR[roll("c:" .. seed, #self.LUCKY_COLOR) + 1],
        place  = self.LUCKY_PLACE[roll("p:" .. seed, #self.LUCKY_PLACE) + 1],
        number = 1 + roll("n:" .. seed, 88),
        day    = day,
    }
end
function LN:TodayDrawn() local d = self:Day(); return d ~= nil and self:Mine().fortunes[d] ~= nil end
function LN:DrawFortune()
    local d = self:Day()
    if not d then return nil end
    local m = self:Mine()
    if not m.fortunes[d] then
        m.fortunes[d] = self:Now()
        self:PublishProgress()
        changed()
    end
    return self:FortuneOf(me(), d)
end
function LN:FortuneDays() local n = 0; for _ in pairs(self:Mine().fortunes) do n = n + 1 end; return n end

----------------------------------------------------------------------
-- The four goals for the Firecracker, for anyone: { env, wish, elders, fortunes, all, at }
----------------------------------------------------------------------
function LN:Goals(k)
    k = k or keyOf(me())
    local s = self:Store()
    local g = {}
    local first
    for _, e in pairs(s.env[k] or {}) do if not first or e.at < first then first = e.at end end
    g.env = first
    g.wish = s.wishes[k] and (s.wishes[k].first or s.wishes[k].at)
    local p = s.prog[k] or {}
    g.e8, g.e20, g.f7 = p.e8, p.e20, p.f7
    g.el, g.fd = p.el or 0, p.fd or 0
    if k == keyOf(me()) then
        local mp = myProgress()
        g.e8, g.e20, g.f7 = g.e8 or mp.e8, g.e20 or mp.e20, g.f7 or mp.f7
        g.el, g.fd = math.max(g.el, mp.el), math.max(g.fd, mp.fd)
    end
    if g.env and g.wish and g.e8 and g.f7 then g.all = math.max(g.env, g.wish, g.e8, g.f7) end
    return g
end

----------------------------------------------------------------------
-- Receiving and catching up
----------------------------------------------------------------------
function LN:Snapshot()
    local s = self:Store()
    return { y = self.YEAR, env = s.env, op = s.opens, wi = s.wishes, pr = s.prog }
end
function LN:TakeSnapshot(d)
    if type(d) ~= "table" or d.y ~= self.YEAR then return false end
    local any = false
    for from, list in pairs(type(d.env) == "table" and d.env or {}) do
        if type(list) == "table" then for to, e in pairs(list) do any = takeEnv(from, to, e) or any end end
    end
    for recv, list in pairs(type(d.op) == "table" and d.op or {}) do
        if type(list) == "table" then for from, at in pairs(list) do any = takeOpen(recv, from, at) or any end end
    end
    for k, w in pairs(type(d.wi) == "table" and d.wi or {}) do any = takeWish(k, w) or any end
    for k, p in pairs(type(d.pr) == "table" and d.pr or {}) do any = takeProg(k, p) or any end
    return any
end

function LN:OnSync(env, sender)
    local d = env and env.data
    if type(d) ~= "table" or self.demo then return end
    local act, sk = env.act, keyOf(sender)
    local any = false
    if act == "env" then
        if d.k == sk then any = takeEnv(d.k, d.to, d.e) end
    elseif act == "open" then
        if d.k == sk then any = takeOpen(d.k, d.from, d.at) end
    elseif act == "wish" then
        if d.k == sk then any = takeWish(d.k, d.w) end
    elseif act == "prog" then
        if d.k == sk then any = takeProg(d.k, d.p) end
    elseif act == "mine" then
        if d.k == sk then
            for to, e in pairs(type(d.env) == "table" and d.env or {}) do any = takeEnv(sk, to, e) or any end
            for from, at in pairs(type(d.op) == "table" and d.op or {}) do any = takeOpen(sk, from, at) or any end
            if type(d.wi) == "table" then any = takeWish(sk, d.wi) or any end
        end
    elseif act == "pull" then
        self:_AnswerPull()
    elseif act == "snap" then
        self._snapSeenAt = GetTime and GetTime() or 0
        any = self:TakeSnapshot(d)
    end
    if any then changed() end
end

function LN:_AnswerPull()
    local s = self:Store()
    if not (next(s.env) or next(s.wishes) or next(s.prog)) then return end
    local t = GetTime and GetTime() or 0
    if self._answeredAt and t - self._answeredAt < 120 then return end
    local asked = t
    GuildOS.Compat.After(2 + math.random() * 8, function()
        if (self._snapSeenAt or -1) >= asked then return end
        self._answeredAt = GetTime and GetTime() or 0
        publish("snap", self:Snapshot())
    end)
end
function LN:Pull() publish("pull", {}) end

-- This character's own envelopes, opens and wish, sent again at login: what it did while alone online
-- reaches the guild.
function LN:PushMine()
    local s, k = self:Store(), keyOf(me())
    local data = { k = k, env = s.env[k], op = s.opens[k], wi = s.wishes[k] }
    if not (data.env or data.op or data.wi) then return end
    publish("mine", data)
end

function LN:Initialize()
    if GuildOS.SyncService then
        GuildOS.SyncService.GUILD_ONLY_DOMAINS.lunar = true
        GuildOS.SyncService:On("lunar", function(env, sender) LN:OnSync(env, sender) end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("GOSSIP_SHOW")
    f:RegisterEvent("QUEST_GREETING")
    f:RegisterEvent("QUEST_DETAIL")
    f:RegisterEvent("QUEST_PROGRESS")
    f:RegisterEvent("QUEST_COMPLETE")
    f:SetScript("OnEvent", function(_, ev, isLogin, isReload)
        if ev == "PLAYER_ENTERING_WORLD" then
            if not LN:Visible() then return end
            if isLogin or isReload then
                GuildOS.Compat.After(25 + math.random() * 10, function() LN:Pull() end)
                GuildOS.Compat.After(40, function() pcall(LN.PublishProgress, LN, true) end)
                GuildOS.Compat.After(48 + math.random() * 15, function() pcall(LN.PushMine, LN) end)
                GuildOS.Compat.After(45, function()
                    local n = LN:SealedCount()
                    if n > 0 then GuildOS:Print(string.format("|cffff4040Lunar New Year:|r you have %d sealed red envelope%s waiting. /lunar", n, n == 1 and "" or "s")) end
                end)
            end
        else
            pcall(LN.NoteElder, LN, "npc")
        end
    end)    -- The tab appears at midnight Feb 6 and goes at midnight Feb 21 without a /reload.
    LN._wasVisible = LN:Visible()
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(60, function()
            local v = LN:Visible()
            if v ~= LN._wasVisible then LN._wasVisible = v; LN:_Tabs() end
        end)
    end
end

----------------------------------------------------------------------
-- The Guild Master's preview: a made-up festival on this client only. Nothing goes on the wire.
----------------------------------------------------------------------
LN.DEMO_NAMES = { "Genevieve Hunt", "Ryzen Moros", "Korgran Ironborne", "Healz Dawnbreaker", "Raistlin Danuz",
    "Wizzly Crusher", "Exadus Arrowstorm", "Donut Glitterblast", "Essanance Serilia", "Cid Elwynn" }
local DEMO_CLASSES = { "HUNTER", "ROGUE", "WARRIOR", "PRIEST", "MAGE", "WARLOCK", "HUNTER", "PALADIN", "DRUID", "PALADIN" }
local DEMO_WISHES = { "May every Outlaw find their mount this year.", "More dungeon nights with the whole crew!",
    "A legendary drop for our raid leader. She earned it.", "Good health to everyone and their families.",
    "That the auction house finally stops undercutting me.", "To reach level 60 before the next festival!",
    "Peace, gold and a tank who never pulls early.", "Another year under the feather with all of you." }
local DEMO_ELDERS = { "Elder Bronzebeard", "Elder Stormbrow", "Elder Ironband", "Elder Goldwell", "Elder Silvervein",
    "Elder Rumblerock", "Elder Starglade", "Elder Winterhoof", "Elder Highpeak", "Elder Morndeep", "Elder Obsidian" }

-- The tab shows or goes with the preview.
function LN:_Tabs()
    if GuildOS.UI and GuildOS.UI.OnFeatureToggled then pcall(GuildOS.UI.OnFeatureToggled, GuildOS.UI) end
end

function LN:MayPreview()
    if GuildOS.TEST_BUILD then return true end
    local ok, gm = pcall(GuildOS.Compat.IsGuildLeader)
    return ok and gm and true or false
end

function LN:Preview(phase)
    if not self:MayPreview() then GuildOS:Print("The Lunar New Year preview is for the Guild Master."); return end
    if phase == "off" then
        self.demo, self.clockShift = nil, 0
        changed(); self:_Tabs(); GuildOS:Print("Lunar New Year preview off."); return
    end
    local real = (GetServerTime and GetServerTime()) or time()
    local at = ({ start = self.SHOW_FROM + 3600 * 20, mid = self.SHOW_FROM + 86400 * 8 + 3600 * 20, release = self.RELEASE_AT + 3600 * 20 })[phase or ""]
    if not at then GuildOS:Print("/lunar preview start | mid | release | off"); return end
    self.clockShift = at - real
    local mine = me()
    local mk = keyOf(mine)
    local d = { env = {}, opens = {}, wishes = {}, prog = {}, mine = { elders = {}, fortunes = {} } }
    self.demo = d
    if phase ~= "start" then
        for i, n in ipairs(self.DEMO_NAMES) do
            local k = n:lower()
            if k ~= mk then
                if i <= 5 then
                    d.env[k] = { [mk] = { d = self.DESIGNS[(i % 4) + 1], n = DEMO_WISHES[i]:sub(1, 60), at = at - 3600 * (i * 7), fn = n, tn = mine, fc = DEMO_CLASSES[i] } }
                end
                if i <= 8 then d.wishes[k] = { n = n, w = DEMO_WISHES[i], at = at - 86400 * 2 - i * 600, c = DEMO_CLASSES[i] } end
            end
        end
        d.opens[mk] = { [self.DEMO_NAMES[1]:lower()] = at - 3600 }
        for i = 1, 6 do d.mine.elders[DEMO_ELDERS[i]] = at - 86400 * (7 - i) end
        for day = 1, 5 do d.mine.fortunes[day] = self.SHOW_FROM + 86400 * (day - 1) + 3600 * 20 end
        if phase == "release" then
            for i = 7, #DEMO_ELDERS do d.mine.elders[DEMO_ELDERS[i]] = at - 3600 * (12 - i) end
            for day = 6, 12 do d.mine.fortunes[day] = self.SHOW_FROM + 86400 * (day - 1) + 3600 * 20 end
            d.wishes[mk] = { n = mine, w = "Another year of adventures with the best guild on the realm.", at = at - 86400 * 3, c = select(2, UnitClass("player")) }
        end
    end
    changed()
    self:_Tabs()
    if LN.OpenTab then GuildOS.Compat.After(0.1, LN.OpenTab) end
    GuildOS:Print("Lunar New Year preview: " .. phase .. ". Nothing is sent to the guild. /lunar preview off to stop.")
end

local function openTab()
    if not LN:Visible() then GuildOS:Print("The Lunar New Year festival runs Feb 6 to Feb 20."); return end
    if GuildOS.Festivals then pcall(GuildOS.Festivals.Open, GuildOS.Festivals, "lunar") end
end
LN.OpenTab = openTab

SLASH_OUTLAWOSLUNAR1 = "/lunar"
SlashCmdList.OUTLAWOSLUNAR = function(msg)
    local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "preview" then LN:Preview((arg or ""):lower())
    elseif cmd == "pull" then LN:Pull(); GuildOS:Print("Asked the guild for the Lunar New Year event.")
    elseif cmd == "status" or not LN:Visible() then
        local g = LN:Goals()
        GuildOS:Print(string.format("Lunar New Year: %d envelope(s) sent, wish %s, %d elder(s), %d fortune day(s).",
            LN:SentCount(), LN:MyWish() and "written" or "not yet", LN:ElderCount(), LN:FortuneDays()))
        if not LN:Visible() then GuildOS:Print("The festival runs Feb 6 to Feb 20." .. (LN:MayPreview() and " /lunar preview start | mid | release" or "")) end
    else
        openTab()
    end
end

----------------------------------------------------------------------
-- Self-tests
----------------------------------------------------------------------
if GuildOS.SelfTest then
    GuildOS.SelfTest:Register("lunar.text", function()
        if LN.CleanText("hi @you", 60) then return false, "@ kept" end
        if LN.CleanText("see www.x.com", 60) then return false, "link kept" end
        if LN.CleanText(string.rep("a", 61), 60) then return false, "61 kept" end
        local ok, n = LN.CleanText("  Happy   New Year!  ", 60)
        if not ok or n ~= "Happy New Year!" then return false, "spaces" end
        return true
    end)
    GuildOS.SelfTest:Register("lunar.fortune", function()
        local a, b = LN:FortuneOf("Alice", 3), LN:FortuneOf("alice", 3)
        if a.text ~= b.text or a.number ~= b.number then return false, "not the same on every screen" end
        local c = LN.Coins("a", "b")
        if c < 8 or c > 88 then return false, "coins" end
        return true
    end)
end
