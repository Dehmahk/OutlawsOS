----------------------------------------------------------------------
-- OutlawOS - Marks (Dec 2026): a spendable balance that grows with Notoriety.
--
--   Notoriety is the rank and never goes down. Marks are what you do with it: you earn one for every Notoriety point,
--   plus a few extras (mentor graduations, streak milestones, event attendance, officer grants, gifts), and spend them
--   in the shop (keepsakes, Showcase slots, flair), on gifts, group gifts, bounties and shout-outs.
--
--   Nothing is stored as a balance. Every member keeps a ledger of what they did (bought, gave, claimed), sends it to
--   the guild, and every client works the same total out of the same records:
--       balance = Notoriety + extras + grants + gifts received + boost bonuses - what was spent
--   Officers can void any ledger entry (a refund) and grant Marks, in two small shared records.
--   Everything here is cosmetic, so a member who edits their own saved data only fools their own screen.
----------------------------------------------------------------------
local M = {}
GuildOS.Marks = M

local SYNC = "marks"
local DAY, WEEK = 86400, 7 * 86400

M.RATE = 1                      -- Marks per Notoriety point
M.ALLOWANCE = 10                -- free thank-you Marks a week, to give away only
M.GIFT_MAX, M.PAID_PER_DAY = 50, 100
M.MENTOR_BONUS = 40
M.STREAK_CLAIMS = { streak4 = { weeks = 4, amt = 30 }, streak8 = { weeks = 8, amt = 60 }, streak12 = { weeks = 12, amt = 100 } }
M.EVENT_MARKS, M.EVENT_WEEK_MAX = 5, 15
M.BOUNTY_PAY, M.BOUNTY_SLOTS = 10, 10      -- the first ten members to clear it get 10 Marks each, from the 100 paid
M.BOUNTY_DAYS = 7
M.POOL_DAYS = 21
M.LEDGER_MAX = 500

M.FRAMES = {
    { "gilded", "Gilded", { 0.98, 0.80, 0.42 } }, { "frost", "Frost", { 0.55, 0.80, 1.00 } },
    { "ember", "Ember", { 1.00, 0.45, 0.20 } }, { "moss", "Moss", { 0.45, 0.85, 0.45 } },
    { "royal", "Royal", { 0.70, 0.45, 1.00 } }, { "shadow", "Shadow", { 0.55, 0.55, 0.62 } },
}
M.FRAME_BY = {}
for _, f in ipairs(M.FRAMES) do M.FRAME_BY[f[1]] = f end

M.KEEP_PRICE = { common = 40, uncommon = 80, rare = 180, epic = 450 }
M.FEST_PRICE = 250

-- Fixed-price items: name, price, what it is, and a limit.
M.ITEMS = {
    pin4   = { name = "4th Showcase slot",   price = 150, kind = "once",  info = "A fourth pedestal in your Keepsakes Showcase." },
    pin5   = { name = "5th Showcase slot",   price = 300, kind = "once",  info = "A fifth pedestal. Needs the 4th first." },
    frame  = { name = "Showcase frame",      price = 120, kind = "multi", info = "A coloured frame for your Showcase and profile. Pick it again any time." },
    line   = { name = "Line under your name", price = 100, kind = "once", info = "A short line (40 characters) shown under your name on your profile and in the roster tooltip." },
    tag    = { name = "Roster tag",          price = 150, kind = "once",  info = "A tag of up to 8 characters shown beside your name in the roster tooltip." },
    wish   = { name = "Wishlist slot",       price = 60,  kind = "multi", info = "You start with 3 wishlist slots; this adds one, up to 5." },
    shout  = { name = "Newsroom shout-out",  price = 75,  kind = "week",  info = "One line the whole guild sees. One a week." },
    bounty = { name = "Post a bounty",       price = 100, kind = "week",  info = "Pick a dungeon: the first ten members to clear it this week get 10 Marks each from your 100. One a week." },
    boost  = { name = "Thank-you boost",     price = 50,  kind = "multi", info = "Your next 3 gifts of 5 Marks or more each carry 5 extra Marks from the guild pot." },
    swap   = { name = "Keepsake swap",       price = 50,  kind = "multi", info = "Trade a keepsake you bought here for another of the same rarity." },
}
M.ITEM_ORDER = { "pin4", "pin5", "frame", "line", "tag", "wish", "boost", "swap", "shout", "bounty" }

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------
local function short(n) return type(n) == "string" and (n:match("^([^-]+)") or n) or nil end
local function low(n) local s = short(n); return s and s:lower() or nil end
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player")) end
local function E() return GuildOS.EKO end
local function now() return (GetServerTime and GetServerTime()) or time() end
local function wk(t) return math.floor(((t or now()) + 3 * DAY) / WEEK) end
local function dy(t) return math.floor((t or now()) / DAY) end
local function clip(s, n) if type(s) ~= "string" then return nil end s = s:gsub("[|%c]", ""):gsub("^%s+", ""):gsub("%s+$", ""); if s == "" then return nil end return s:sub(1, n) end
local function int(v, lo, hi) v = tonumber(v); if not v then return nil end v = math.floor(v); if v < lo or v > hi then return nil end return v end
M.short, M.me = short, me

-- A whole alt family shares one balance, filed under the main's lower-case name.
function M:Fam(name)
    local s = short(name); if not s then return nil end
    local e = E()
    local main = e and e.MainOf and e:MainOf(s) or s
    return low(main) or s:lower()
end
function M:MyFam() return self:Fam(me()) end

function M:Member(name)
    local Mt = GuildOS.Mentorship
    return Mt and Mt.Member and Mt:Member(name) or nil
end
function M:Proper(famKey)
    local m = self:Member(famKey)
    return (m and m.name) or (famKey and (famKey:gsub("^%l", string.upper))) or "?"
end

function M:DB()
    local e = E()
    local db = e and e.DB and e:DB()
    if not db then return nil end
    db.marks = type(db.marks) == "table" and db.marks or {}
    local d = db.marks
    d.led = type(d.led) == "table" and d.led or {}     -- [fam] = { [id] = entry }
    d.seen = type(d.seen) == "table" and d.seen or {}  -- what I have already told the player about
    return d
end

function M:Voids() local e = E(); local r = e and e.GetShared and e:GetShared("marksvoid"); return type(r) == "table" and r or {} end
function M:Grants() local e = E(); local r = e and e.GetShared and e:GetShared("marksgrant"); return type(r) == "table" and r or {} end

----------------------------------------------------------------------
-- The shop's rotating keepsakes
----------------------------------------------------------------------
local function eligible()
    local K = GuildOS.Keepsakes
    local skip = {}
    for _, s in ipairs(K and K.SETS or {}) do skip[s.id] = true end
    local out = {}
    for _, c in ipairs(K and K.CATALOG or {}) do
        if not (c.egg or c.give or c.rarity == "legendary" or c.cat == "general" or c.src == "Guild" or c.src == "Lore" or skip[c.id]
            or c.name == "???" or not M.KEEP_PRICE[c.rarity]) then
            out[#out + 1] = c
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

local function lcg(seed)
    local x = (seed * 1103515245 + 12345) % 2147483648
    return function(n) x = (x * 1103515245 + 12345) % 2147483648; return (x % n) + 1 end
end

-- The keepsakes on sale in week w: { { id, price, fest }, ... }, the same on every client.
function M:Rotation(w)
    w = w or wk()
    self._rot = self._rot or {}
    local cached = self._rot[w]
    if cached and cached.n == #((GuildOS.Keepsakes or {}).CATALOG or {}) then return cached.list end
    local rnd = lcg(w)
    local by = { common = {}, uncommon = {}, rare = {}, epic = {}, seasonal = {} }
    for _, c in ipairs(eligible()) do
        by[c.rarity][#by[c.rarity] + 1] = c
        if c.cat == "seasonal" then by.seasonal[#by.seasonal + 1] = c end
    end
    local list, taken = {}, {}
    local function pick(bucket, n, fest)
        local pool = {}
        for _, c in ipairs(by[bucket]) do if not taken[c.id] then pool[#pool + 1] = c end end
        for _ = 1, n do
            if #pool == 0 then break end
            local i = rnd(#pool)
            local c = table.remove(pool, i)
            taken[c.id] = true
            list[#list + 1] = { id = c.id, price = fest and M.FEST_PRICE or M.KEEP_PRICE[c.rarity], fest = fest or nil }
        end
    end
    pick("seasonal", 1, true)
    pick("epic", 1); pick("rare", 2); pick("uncommon", 1); pick("common", 1)
    self._rot[w] = { n = #((GuildOS.Keepsakes or {}).CATALOG or {}), list = list }
    return list
end
function M:RotationEnds(w) return ((w or wk()) + 1) * WEEK - 3 * DAY end
local function inRotation(id, price, at)
    local w = wk(at)
    for _, ww in ipairs({ w, w - 1 }) do
        for _, r in ipairs(M:Rotation(ww)) do if r.id == id and r.price == price then return true end end
    end
    return false
end

----------------------------------------------------------------------
-- Entries
----------------------------------------------------------------------
local KINDS = { buy = true, gift = true, claim = true, shout = true, bounty = true, bclaim = true, poolnew = true, set = true, wish = true, swap = true }

-- A clean copy of an entry from the wire or the saved data, or nil.
local function clean(e)
    if type(e) ~= "table" then return nil end
    local id, at, k = int(e.id, 1, 1000000), tonumber(e.at), e.k
    if not (id and at and type(k) == "string" and KINDS[k]) then return nil end
    local t = now()
    if at < t - 400 * DAY or at > t + DAY then return nil end
    local o = { id = id, at = math.floor(at), k = k, amt = int(e.amt, 0, 500) or 0 }
    o.it, o.arg = clip(e.it, 24), clip(e.arg, 40)
    o.to, o.note, o.pool = clip(e.to, 24), clip(e.note, 40), clip(e.pool, 40)
    o.c, o.dg, o.text, o.b = clip(e.c, 32), clip(e.dg, 40), clip(e.text, 60), clip(e.b, 48)
    o.pid, o.fr, o.from, o.sw = clip(e.pid, 40), clip(e.fr, 24), clip(e.from, 24), clip(e.sw, 24)
    o.tgt = int(e.tgt, 1, 5000)
    if e.al then o.al = true end
    if type(e.list) == "table" then
        o.list = {}
        for i = 1, 5 do local s = clip(e.list[i], 24); if s then o.list[#o.list + 1] = s end end
    end
    if type(e.fx) == "table" then
        o.fx = {}
        for _, key in ipairs({ "frame", "line", "tag" }) do local s = clip(e.fx[key], key == "frame" and 24 or (key == "tag" and 8 or 40)); if s then o.fx[key] = s end end
    end
    return o
end

----------------------------------------------------------------------
-- Working everything out: the same answer on every client
----------------------------------------------------------------------
local function mentorGrads(fam)
    local Mt = GuildOS.Mentorship
    if not (Mt and Mt.DB and Mt.MainOf and Mt.key) then return 0 end
    local ok, n = pcall(function()
        local d, c = Mt:DB(), 0
        for _, p in pairs(d and d.pairs or {}) do
            if p.st == "graduated" and p.mentor and low(Mt:MainOf(p.mentor)) == fam then c = c + 1 end
        end
        return c
    end)
    return ok and n or 0
end

local function notoriety(fam)
    local e = E()
    if not (e and e.Notoriety) then return 0 end
    local m = M:Member(fam)
    local ok, score = pcall(e.Notoriety, e, (m and m.name) or fam, (m and m.level) or 0)
    return ok and tonumber(score) or 0
end

local function sortedEntries(map)
    local list = {}
    for _, e in pairs(map) do list[#list + 1] = e end
    table.sort(list, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.id < b.id end)
    return list
end

local function blank()
    return { spent = 0, gifts = 0, bonus = 0, claims = 0, owned = {}, keep = {}, slots = 0, wishSlots = 0, boost = 0, fx = {}, wish = {},
        hasLine = false, hasTag = false, frames = {}, boughtItems = {}, allowUsed = {}, paidUsed = {}, shoutUsed = {}, bountyUsed = {}, evUsed = {},
        history = {}, given = 0, wishAt = 0, incoming = {}, grantList = {} }
end

-- Everything derived from every ledger. Rebuilt when something changed (at most once a second).
function M:Calc()
    if self._calc and not self._dirty and now() - (self._calcAt or 0) < 30 then return self._calc end
    local d = self:DB()
    local A = { fam = {}, pools = {}, bounties = {}, feed = {} }
    local voids = self:Voids()
    local function get(f) local a = A.fam[f]; if not a then a = blank(); A.fam[f] = a end return a end
    local t0 = now()
    local famCache = {}
    local function famOf(name) local s = low(name); if not s then return nil end if famCache[s] == nil then famCache[s] = M:Fam(s) or false end return famCache[s] or nil end

    for f, map in pairs(d and d.led or {}) do
        local a = get(f)
        for _, e in ipairs(sortedEntries(map)) do
            if not voids[f .. ":" .. e.id] then
                local w, day = wk(e.at), dy(e.at)
                local ok, kind = true, e.k
                if kind == "buy" then
                    local it = e.it
                    if it == "keep" then
                        local c = GuildOS.Keepsakes and GuildOS.Keepsakes.BY_ID[e.arg or ""]
                        if c and inRotation(e.arg, e.amt, e.at) and not a.keep[e.arg] then
                            a.spent = a.spent + e.amt; a.keep[e.arg] = e.at
                            a.history[#a.history + 1] = e
                            A.feed[#A.feed + 1] = { at = e.at, fam = f, text = "bought [Keepsake: " .. c.name .. "]", rare = c.rarity == "epic" or c.rarity == "rare" }
                        end
                    elseif it == "pin4" or it == "pin5" or it == "line" or it == "tag" then
                        local def = M.ITEMS[it]
                        if def and e.amt == def.price and not a.boughtItems[it] and (it ~= "pin5" or a.boughtItems.pin4) then
                            a.boughtItems[it] = e.at; a.spent = a.spent + e.amt; a.history[#a.history + 1] = e
                            if it == "pin4" or it == "pin5" then a.slots = a.slots + 1 end
                        end
                    elseif it == "frame" then
                        if e.amt == M.ITEMS.frame.price and M.FRAME_BY[e.arg or ""] and not a.frames[e.arg] then
                            a.frames[e.arg] = e.at; a.spent = a.spent + e.amt; a.history[#a.history + 1] = e
                        end
                    elseif it == "wish" then
                        if e.amt == M.ITEMS.wish.price and a.wishSlots < 2 then a.wishSlots = a.wishSlots + 1; a.spent = a.spent + e.amt; a.history[#a.history + 1] = e end
                    elseif it == "boost" then
                        if e.amt == M.ITEMS.boost.price then a.boost = a.boost + 3; a.spent = a.spent + e.amt; a.history[#a.history + 1] = e end
                    elseif it == "swap" then
                        local c1, c2 = GuildOS.Keepsakes and GuildOS.Keepsakes.BY_ID[e.arg or ""], GuildOS.Keepsakes and GuildOS.Keepsakes.BY_ID[e.sw or ""]
                        if e.amt == M.ITEMS.swap.price and c1 and c2 and a.keep[e.arg] and not a.keep[e.sw] and c1.rarity == c2.rarity and M.KEEP_PRICE[c2.rarity]
                           and not c2.egg and not c2.give and c2.cat ~= "general" then
                            a.keep[e.arg] = nil; a.keep[e.sw] = e.at; a.spent = a.spent + e.amt; a.history[#a.history + 1] = e
                        end
                    end
                elseif kind == "gift" then
                    local rf = famOf(e.to)
                    local amt = e.amt
                    if rf and rf ~= f and amt >= 1 and amt <= M.GIFT_MAX then
                        if e.al then
                            local used = a.allowUsed[w] or 0
                            if used + amt <= M.ALLOWANCE then
                                a.allowUsed[w] = used + amt
                                get(rf).gifts = get(rf).gifts + amt; a.given = a.given + amt
                                local inc = get(rf).incoming; inc[#inc + 1] = { at = e.at, from = f, amt = amt, note = e.note }
                                a.history[#a.history + 1] = e
                                if e.pool then A.pools[e.pool] = (A.pools[e.pool] or 0) + amt end
                            end
                        else
                            local used = a.paidUsed[day] or 0
                            if used + amt <= M.PAID_PER_DAY then
                                a.paidUsed[day] = used + amt; a.spent = a.spent + amt; a.given = a.given + amt
                                get(rf).gifts = get(rf).gifts + amt
                                local inc = get(rf).incoming; inc[#inc + 1] = { at = e.at, from = f, amt = amt, note = e.note }
                                if a.boost > 0 and amt >= 5 then a.boost = a.boost - 1; get(rf).bonus = get(rf).bonus + 5 end
                                a.history[#a.history + 1] = e
                                if e.pool then A.pools[e.pool] = (A.pools[e.pool] or 0) + amt end
                            end
                        end
                    end
                elseif kind == "claim" then
                    local cl = M.STREAK_CLAIMS[e.c or ""]
                    if cl and e.amt == cl.amt and not a["c_" .. e.c] then a["c_" .. e.c] = true; a.claims = a.claims + cl.amt; a.history[#a.history + 1] = e
                    elseif e.c and e.c:match("^ev:") and e.amt == M.EVENT_MARKS and not a["c_" .. e.c] then
                        local used = a.evUsed[w] or 0
                        if used + e.amt <= M.EVENT_WEEK_MAX then a.evUsed[w] = used + e.amt; a["c_" .. e.c] = true; a.claims = a.claims + e.amt; a.history[#a.history + 1] = e end
                    end
                elseif kind == "shout" then
                    if e.amt == M.ITEMS.shout.price and e.text and not a.shoutUsed[w] then
                        a.shoutUsed[w] = true; a.spent = a.spent + e.amt; a.history[#a.history + 1] = e
                        A.feed[#A.feed + 1] = { at = e.at, fam = f, text = "shouts: " .. e.text, shout = true }
                    end
                elseif kind == "bounty" then
                    if e.amt == M.ITEMS.bounty.price and e.dg and not a.bountyUsed[w] then
                        a.bountyUsed[w] = true; a.spent = a.spent + e.amt; a.history[#a.history + 1] = e
                        A.bounties[f .. ":" .. e.id] = { poster = f, id = e.id, at = e.at, dg = e.dg, claims = {} }
                        A.feed[#A.feed + 1] = { at = e.at, fam = f, text = "posted a bounty on " .. e.dg }
                    end
                elseif kind == "poolnew" then
                    if e.to and e.tgt and famOf(e.to) and famOf(e.to) ~= f then
                        A.pools[f .. ":" .. e.id] = A.pools[f .. ":" .. e.id] or 0
                        a.pool = a.pool or {}
                        a.pool[#a.pool + 1] = { pid = f .. ":" .. e.id, to = e.to, tgt = e.tgt, note = e.note, at = e.at }
                    end
                elseif kind == "set" then
                    if e.fx then
                        if e.fx.frame and a.frames[e.fx.frame] then a.fx.frame = e.fx.frame end
                        if e.fx.line and a.boughtItems.line then a.fx.line = e.fx.line end
                        if e.fx.tag and a.boughtItems.tag then a.fx.tag = e.fx.tag end
                        if e.fx.frame == "none" then a.fx.frame = nil end
                    end
                elseif kind == "wish" then
                    if e.list and e.at >= a.wishAt then
                        local cap = 3 + a.wishSlots
                        local list = {}
                        for _, id in ipairs(e.list) do if GuildOS.Keepsakes and GuildOS.Keepsakes.BY_ID[id] and #list < cap then list[#list + 1] = id end end
                        a.wish, a.wishAt = list, e.at
                    end
                end
            end
        end
    end
    -- bounty claims: the first ten members to claim, in order, each once
    local claims = {}
    for f, map in pairs(d and d.led or {}) do
        for _, e in pairs(map) do
            if e.k == "bclaim" and e.b and not voids[f .. ":" .. e.id] then claims[#claims + 1] = { fam = f, e = e } end
        end
    end
    table.sort(claims, function(x, y) if x.e.at ~= y.e.at then return x.e.at < y.e.at end if x.fam ~= y.fam then return x.fam < y.fam end return x.e.id < y.e.id end)
    for _, c in ipairs(claims) do
        local b = A.bounties[c.e.b]
        if b and c.fam ~= b.poster and c.e.at >= b.at and c.e.at <= b.at + M.BOUNTY_DAYS * DAY and #b.claims < M.BOUNTY_SLOTS and not b.claims[c.fam] then
            b.claims[c.fam] = true; b.claims[#b.claims + 1] = c.fam
            get(c.fam).bonus = get(c.fam).bonus + M.BOUNTY_PAY
        end
    end
    -- officer grants
    for f, list in pairs(self:Grants()) do
        if type(list) == "table" then
            local g = 0
            for _, x in ipairs(list) do
                if type(x) == "table" and not voids["grant:" .. tostring(x.id)] then
                    g = g + (int(x.amt, 1, 500) or 0)
                    local gl = get(f).grantList; gl[#gl + 1] = { at = tonumber(x.at) or 0, amt = int(x.amt, 1, 500) or 0, why = x.why }
                end
            end
            get(f).granted = g
        end
    end
    table.sort(A.feed, function(x, y) return x.at > y.at end)
    self._calc, self._calcAt, self._dirty = A, t0, false
    return A
end
function M:Dirty() self._dirty = true; self._bal = nil end

-- What a family has earned by itself (Notoriety and the extras that come from the guild's own records).
function M:Earned(fam)
    return math.floor(notoriety(fam) * M.RATE) + mentorGrads(fam) * M.MENTOR_BONUS
end

function M:Breakdown(name)
    local f = self:Fam(name)
    local a = self:Calc().fam[f] or blank()
    local earned = self:Earned(f)
    local total = earned + (a.granted or 0) + a.claims + a.gifts + a.bonus - a.spent
    return { fam = f, notoriety = math.floor(notoriety(f) * M.RATE), mentor = mentorGrads(f) * M.MENTOR_BONUS, claims = a.claims, granted = a.granted or 0,
        gifts = a.gifts, bonus = a.bonus, spent = a.spent, balance = math.max(0, total), given = a.given, a = a }
end
function M:Balance(name)
    self._bal = self._bal or {}
    local f = self:Fam(name)
    local t = GetTime and GetTime() or 0
    local c = self._bal[f or ""]
    if c and t - c.t < 5 then return c.v end
    local v = self:Breakdown(name).balance
    self._bal[f or ""] = { v = v, t = t }
    return v
end

function M:AllowanceLeft()
    local a = self:Calc().fam[self:MyFam() or ""]
    return math.max(0, M.ALLOWANCE - ((a and a.allowUsed[wk()]) or 0))
end

-- Showcase slots: 3 free, one more for each slot bought (up to 5).
function M:PinLimit(name)
    local a = self:Calc().fam[self:Fam(name or me()) or ""]
    return math.min(5, 3 + (a and a.slots or 0))
end
function M:FlairOf(name) local a = self:Calc().fam[self:Fam(name) or ""]; return a and a.fx or {} end
function M:Bought(name) local a = self:Calc().fam[self:Fam(name) or ""]; return a and a.keep or {} end
function M:Wishlist(name) local a = self:Calc().fam[self:Fam(name) or ""]; return a and a.wish or {} end
function M:Owns(item, arg)
    local a = self:Calc().fam[self:MyFam() or ""]
    if not a then return false end
    if item == "frame" then return a.frames[arg] ~= nil end
    return a.boughtItems[item] ~= nil
end

----------------------------------------------------------------------
-- Writing my own entries
----------------------------------------------------------------------
function M:Append(e)
    local d, f = self:DB(), self:MyFam()
    if not (d and f) then return false, "Not ready yet." end
    local map = d.led[f]
    if not map then map = {}; d.led[f] = map end
    local top, n = 0, 0
    for id in pairs(map) do n = n + 1; if id > top then top = id end end
    if n >= M.LEDGER_MAX then return false, "Your ledger is full." end
    e.id, e.at = top + 1, now()
    local c = clean(e)
    if not c then return false, "That entry was not valid." end
    map[c.id] = c
    self:Dirty()
    self:Publish("e", { e = c })
    return true, c
end

function M:Publish(act, data, prio)
    local S = GuildOS.SyncService
    if S and S.Publish then pcall(S.Publish, S, SYNC, act, data, { priority = prio or "NORMAL" }) end
end

function M:PublishLedger()
    local d, f = self:DB(), self:MyFam()
    local map = d and f and d.led[f]
    if not map then return end
    local list = sortedEntries(map)
    if #list == 0 then return end
    local i, step = 1, 12
    local function sendNext()
        local chunk = {}
        for j = i, math.min(#list, i + step - 1) do chunk[#chunk + 1] = list[j] end
        if #chunk == 0 then return end
        self:Publish("led", { list = chunk, first = i == 1 }, "BULK")
        i = i + step
        if i <= #list and C_Timer and C_Timer.After then C_Timer.After(3, sendNext) end
    end
    sendNext()
end

function M:Spend(price)
    if self:Balance(me()) < price then return false, "Not enough Marks (" .. self:Balance(me()) .. ", needs " .. price .. ")." end
    return true
end

local function enough(price)
    local ok, why = M:Spend(price)
    return ok, why
end

function M:BuyKeepsake(id)
    local K = GuildOS.Keepsakes
    local c = K and K.BY_ID[id]
    local price
    for _, r in ipairs(self:Rotation()) do if r.id == id then price = r.price end end
    if not (c and price) then return false, "That one is not on sale this week." end
    if K:Owned(me())[id] then return false, "You already have that one." end
    local ok, why = enough(price); if not ok then return false, why end
    local done, res = self:Append({ k = "buy", it = "keep", arg = id, amt = price })
    if not done then return false, res end
    K:Forget()
    return true, c.name
end

function M:BuyItem(it, arg)
    local def = M.ITEMS[it]
    if not def then return false, "Unknown item." end
    if def.kind == "week" or it == "swap" then return false, "That one has its own button." end
    local a = self:Calc().fam[self:MyFam() or ""] or blank()
    if it == "pin5" and not a.boughtItems.pin4 then return false, "Buy the 4th slot first." end
    if def.kind == "once" and a.boughtItems[it] then return false, "You already have that." end
    if it == "frame" then
        if not (arg and M.FRAME_BY[arg]) then return false, "Pick a frame." end
        if a.frames[arg] then return false, "You already own that frame." end
    end
    if it == "wish" and a.wishSlots >= 2 then return false, "You already have all five wishlist slots." end
    local ok, why = enough(def.price); if not ok then return false, why end
    local done, res = self:Append({ k = "buy", it = it, arg = arg, amt = def.price })
    if not done then return false, res end
    if it == "pin4" or it == "pin5" then
        local K = GuildOS.Keepsakes
        if K and K.PublishPinsSoon then K:PublishPinsSoon() end
    end
    return true, def.name
end

function M:SwapKeepsake(fromId, toId)
    local K = GuildOS.Keepsakes
    local c1, c2 = K and K.BY_ID[fromId or ""], K and K.BY_ID[toId or ""]
    if not (c1 and c2) then return false, "Pick two keepsakes." end
    if not self:Bought(me())[fromId] then return false, "You can only swap a keepsake you bought here." end
    if c1.rarity ~= c2.rarity then return false, "A swap needs the same rarity." end
    if c2.egg or c2.give or c2.cat == "general" or c2.src == "Guild" or c2.src == "Lore" or not M.KEEP_PRICE[c2.rarity] then return false, "That one cannot be swapped for." end
    if K:Owned(me())[toId] then return false, "You already have that one." end
    local ok, why = enough(M.ITEMS.swap.price); if not ok then return false, why end
    local done, res = self:Append({ k = "buy", it = "swap", arg = fromId, sw = toId, amt = M.ITEMS.swap.price })
    if not done then return false, res end
    K:Forget()
    return true
end

-- Set what shows: frame ("none" to remove), line, tag. Free once bought.
function M:SetFlair(fx)
    local a = self:Calc().fam[self:MyFam() or ""] or blank()
    local out = {}
    if fx.frame and (fx.frame == "none" or a.frames[fx.frame]) then out.frame = fx.frame end
    if fx.line and a.boughtItems.line then out.line = clip(fx.line, 40) end
    if fx.tag and a.boughtItems.tag then out.tag = clip(fx.tag, 8) end
    if not next(out) then return false, "Nothing to change." end
    return self:Append({ k = "set", fx = out })
end

function M:SetWishlist(list)
    local ok, res = self:Append({ k = "wish", list = list })
    return ok, res
end

function M:Shout(text)
    text = clip(text, 60)
    if not text then return false, "Write a line first." end
    local a = self:Calc().fam[self:MyFam() or ""] or blank()
    if a.shoutUsed[wk()] then return false, "You already used this week's shout-out." end
    local ok, why = enough(M.ITEMS.shout.price); if not ok then return false, why end
    return self:Append({ k = "shout", text = text, amt = M.ITEMS.shout.price })
end

function M:PostBounty(dungeon)
    dungeon = clip(dungeon, 40)
    if not dungeon then return false, "Pick a dungeon." end
    local a = self:Calc().fam[self:MyFam() or ""] or blank()
    if a.bountyUsed[wk()] then return false, "You already posted a bounty this week." end
    local ok, why = enough(M.ITEMS.bounty.price); if not ok then return false, why end
    return self:Append({ k = "bounty", dg = dungeon, amt = M.ITEMS.bounty.price })
end

-- A gift. `useAllowance` spends the free thank-you Marks first.
function M:Gift(to, amt, note, poolId)
    amt = int(amt, 1, M.GIFT_MAX)
    if not amt then return false, "Give between 1 and " .. M.GIFT_MAX .. " Marks." end
    local m = self:Member(to)
    if not m then return false, "Not on the guild roster." end
    local rf = self:Fam(m.name)
    if rf == self:MyFam() then return false, "You can't send Marks to your own characters." end
    local left = self:AllowanceLeft()
    local fromAllow = math.min(amt, left)
    local paid = amt - fromAllow
    if paid > 0 then
        local ok, why = enough(paid); if not ok then return false, why end
    end
    local gave = 0
    if fromAllow > 0 then
        local ok, res = self:Append({ k = "gift", to = m.name, amt = fromAllow, al = true, note = note, pool = poolId })
        if not ok then return false, res end
        gave = gave + fromAllow
    end
    if paid > 0 then
        local ok, res = self:Append({ k = "gift", to = m.name, amt = paid, note = note, pool = poolId })
        if not ok then return gave > 0, res end
        gave = gave + paid
    end
    return true, m.name, gave, fromAllow
end

function M:StartPool(to, target, why)
    local m = self:Member(to)
    if not m then return false, "Not on the guild roster." end
    if self:Fam(m.name) == self:MyFam() then return false, "Pick a guildmate." end
    target = int(target, 10, 1000)
    if not target then return false, "Set a goal between 10 and 1000 Marks." end
    return self:Append({ k = "poolnew", to = m.name, tgt = target, note = clip(why, 40) })
end

function M:Pools()
    local A, out = self:Calc(), {}
    local t = now()
    for _, a in pairs(A.fam) do
        for _, p in ipairs(a.pool or {}) do
            if t - p.at <= M.POOL_DAYS * DAY then out[#out + 1] = { pid = p.pid, to = p.to, target = p.tgt, note = p.note, got = A.pools[p.pid] or 0, at = p.at, by = p.pid:match("^([^:]+)") } end
        end
    end
    table.sort(out, function(x, y) return x.at > y.at end)
    return out
end

function M:Bounties()
    local A, out, t = self:Calc(), {}, now()
    for key, b in pairs(A.bounties) do
        if t - b.at <= M.BOUNTY_DAYS * DAY then out[#out + 1] = { key = key, poster = b.poster, dg = b.dg, at = b.at, left = M.BOUNTY_SLOTS - #b.claims, mine = b.claims[self:MyFam() or ""] } end
    end
    table.sort(out, function(x, y) return x.at > y.at end)
    return out
end

-- I cleared the bounty's dungeon since it was posted: claim my 10 Marks.
function M:ClaimBounty(key)
    local A = self:Calc()
    local b = A.bounties[key]
    if not b then return false, "That bounty has ended." end
    if b.poster == self:MyFam() then return false, "You can't claim your own bounty." end
    if b.claims[self:MyFam() or ""] then return false, "You already claimed it." end
    if #b.claims >= M.BOUNTY_SLOTS then return false, "All ten rewards are taken." end
    local found = false
    local j = GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries
    for _, e in ipairs(j or {}) do
        if e.type == "dungeon.clear" and (tonumber(e.at) or 0) >= b.at then
            local nm = e.dungeonName or (e.data and e.data.dungeonName) or (e.payload and e.payload.dungeonName)
            if type(nm) == "string" and nm:lower() == b.dg:lower() then found = true; break end
        end
    end
    if not found then return false, "OutlawOS has not logged a clear of " .. b.dg .. " from you since it was posted." end
    return self:Append({ k = "bclaim", b = key })
end

-- Free Marks that come from what I did: streak milestones and events I said yes to.
function M:AutoClaims()
    local e, f = E(), self:MyFam()
    if not (e and f) then return end
    local a = self:Calc().fam[f] or blank()
    local stats = e.MemberStats and e:MemberStats() or {}
    local m = self:Member(f)
    local s = stats[m and m.name or f] or stats[f] or {}
    local weeks = tonumber(s.streakWeeks) or 0
    for key, cl in pairs(M.STREAK_CLAIMS) do
        if weeks >= cl.weeks and not a["c_" .. key] then self:Append({ k = "claim", c = key, amt = cl.amt }) end
    end
    local Cal = GuildOS.Calendar
    local pk = GuildOS.GetPlayerKey and GuildOS:GetPlayerKey(me())
    local events = Cal and Cal.GetEvents and Cal:GetEvents()
    if type(events) == "table" and pk then
        local t = now()
        local made = 0
        for id, ev in pairs(events) do
            local when = tonumber(ev and ev.when)
            if when and when < t and t - when < 14 * DAY and type(ev.rsvps) == "table" then
                local r = ev.rsvps[pk] or ev.rsvps[pk and pk:lower()]
                local key = "ev:" .. tostring(id):sub(1, 20)
                if r and r.status == "yes" and not a["c_" .. key] and made < 3 then
                    made = made + 1
                    self:Append({ k = "claim", c = key, amt = M.EVENT_MARKS })
                    a["c_" .. key] = true
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- Officers: grants and voids
----------------------------------------------------------------------
function M:Grant(name, amt, why)
    if not GuildOS:IsOfficer() then return false, "Officers only." end
    local m = self:Member(name)
    if not m then return false, "Not on the guild roster." end
    amt = int(amt, 1, 500)
    if not amt then return false, "Grant between 1 and 500 Marks." end
    local f = self:Fam(m.name)
    local all = {}
    for k, v in pairs(self:Grants()) do all[k] = v end
    local list = {}
    for _, x in ipairs(all[f] or {}) do list[#list + 1] = x end
    local top = 0
    for _, v in pairs(all) do for _, x in ipairs(type(v) == "table" and v or {}) do if (tonumber(x.id) or 0) > top then top = tonumber(x.id) end end end
    list[#list + 1] = { id = top + 1, at = now(), amt = amt, why = clip(why, 40) or "Officer grant", by = me() }
    all[f] = list
    local e = E()
    if not (e and e:SetShared("marksgrant", all)) then return false, "Could not save." end
    self:Dirty()
    pcall(SendChatMessage, "You were granted " .. amt .. " Marks in OutlawOS" .. (why and why ~= "" and (": " .. why) or "") .. ".", "WHISPER", nil, m.name)
    return true, m.name
end

-- Void one ledger entry (a refund and an undo): "fam:id" for ledger entries, "grant:id" for grants.
function M:Void(name, id)
    if not GuildOS:IsOfficer() then return false, "Officers only." end
    local m = self:Member(name)
    local f = m and self:Fam(m.name)
    id = tonumber(id)
    if not (f and id) then return false, "Use a member name and an entry number." end
    local all = {}
    for k, v in pairs(self:Voids()) do all[k] = v end
    all[f .. ":" .. id] = true
    local e = E()
    if not (e and e:SetShared("marksvoid", all)) then return false, "Could not save." end
    self:Dirty()
    if GuildOS.Keepsakes then GuildOS.Keepsakes:Forget() end
    return true, m.name
end

----------------------------------------------------------------------
-- What the guild is doing
----------------------------------------------------------------------
function M:Feed(limit)
    local A, out = self:Calc(), {}
    local t = now()
    for _, x in ipairs(A.feed) do
        if t - x.at <= 14 * DAY and #out < (limit or 12) then out[#out + 1] = x end
    end
    return out
end

-- Most generous Outlaws this month: { { name, given }, ... }
function M:Generous(n)
    local A, out = self:Calc(), {}
    local cut = now() - 30 * DAY
    for f, a in pairs(A.fam) do
        local g = 0
        for _, e in ipairs(a.history) do if e.k == "gift" and e.at >= cut then g = g + e.amt end end
        if g > 0 then out[#out + 1] = { name = self:Proper(f), given = g } end
    end
    table.sort(out, function(x, y) if x.given ~= y.given then return x.given > y.given end return x.name < y.name end)
    local r = {}
    for i = 1, math.min(n or 5, #out) do r[i] = out[i] end
    return r
end

-- Every entry of one member, newest first, for the history window.
function M:History(name)
    local f = self:Fam(name)
    local d = self:DB()
    local map = d and d.led[f or ""] or {}
    local voids, list = self:Voids(), {}
    for _, e in pairs(map) do list[#list + 1] = { e = e, void = voids[f .. ":" .. e.id] and true or false } end
    table.sort(list, function(x, y) return x.e.at > y.e.at end)
    return list, f
end

local function describe(e)
    local K = GuildOS.Keepsakes
    if e.k == "buy" then
        local what = M.ITEMS[e.it] and M.ITEMS[e.it].name or e.it
        if e.it == "keep" then local c = K and K.BY_ID[e.arg or ""]; what = "keepsake " .. (c and c.name or tostring(e.arg)) end
        if e.it == "frame" then what = "frame " .. tostring(e.arg) end
        if e.it == "swap" then what = "swap " .. tostring(e.arg) .. " for " .. tostring(e.sw) end
        return "Bought " .. tostring(what) .. " (" .. e.amt .. ")"
    elseif e.k == "gift" then return "Gave " .. e.amt .. " to " .. tostring(e.to) .. (e.al and " (thank-you Marks)" or "") .. (e.pool and " (group gift)" or "")
    elseif e.k == "claim" then return "Claimed " .. tostring(e.c) .. " (+" .. e.amt .. ")"
    elseif e.k == "shout" then return "Shout-out: " .. tostring(e.text) .. " (" .. e.amt .. ")"
    elseif e.k == "bounty" then return "Posted a bounty on " .. tostring(e.dg) .. " (" .. e.amt .. ")"
    elseif e.k == "bclaim" then return "Claimed a bounty reward"
    elseif e.k == "poolnew" then return "Started a group gift for " .. tostring(e.to) .. " (goal " .. tostring(e.tgt) .. ")"
    elseif e.k == "set" then return "Changed flair"
    elseif e.k == "wish" then return "Updated wishlist" end
    return e.k
end
M.Describe = describe

-- The history as table rows, newest first: { id, at, text, delta, void, kind }. Entries I sent, Marks that came to me
-- (gifts, grants), and what I claimed.
function M:HistoryRows(name)
    local f = self:Fam(name)
    local A = self:Calc()
    local a = A.fam[f or ""] or blank()
    local list = self:History(name)
    local rows = {}
    for _, x in ipairs(list) do
        local e = x.e
        local delta = 0
        if e.k == "buy" or e.k == "shout" or e.k == "bounty" then delta = -e.amt
        elseif e.k == "gift" then delta = e.al and 0 or -e.amt
        elseif e.k == "claim" then delta = e.amt
        elseif e.k == "bclaim" then delta = M.BOUNTY_PAY end
        rows[#rows + 1] = { id = e.id, at = e.at, text = describe(e):gsub("%s*%(%d+%)$", ""), delta = delta, void = x.void, kind = e.k }
    end
    for _, g in ipairs(a.incoming or {}) do
        rows[#rows + 1] = { at = g.at, text = "Received: gift from " .. self:Proper(g.from) .. (g.note and (" - " .. g.note) or ""), delta = g.amt, kind = "in" }
    end
    for _, g in ipairs(a.grantList or {}) do
        rows[#rows + 1] = { at = g.at, text = "Received: " .. (g.why or "Officer grant"), delta = g.amt, kind = "grant" }
    end
    table.sort(rows, function(x, y) return x.at > y.at end)
    return rows, f
end

function M:HistoryLines(name)
    local list, f = self:History(name)
    local out = {}
    for _, x in ipairs(list) do
        out[#out + 1] = string.format("#%d  %s  %s%s", x.e.id, date("%b %d", x.e.at), describe(x.e), x.void and "  [VOIDED]" or "")
    end
    return out, f
end

----------------------------------------------------------------------
-- Keepsakes I bought are mine: they join the collection like any other
----------------------------------------------------------------------
local function wireKeepsakes()
    local K = GuildOS.Keepsakes
    if not (K and K.Extend) or M._wired then return end
    M._wired = true
    K:Extend({}, function(fam, out)
        local f = fam and fam.main and low(fam.main) or nil
        local bought = f and M:Bought(f)
        for id, at in pairs(bought or {}) do
            if K.BY_ID[id] and not out[id] then out[id] = { from = "Marks shop", at = at, bought = true } end
        end
    end)
    -- the Showcase holds as many as I have slots for
    local limit = K.TogglePin
    function K:TogglePin(id)
        local pins = self:Pins()
        local on = true
        for i, p in ipairs(pins) do if p == id then table.remove(pins, i); on = false; break end end
        if on then
            local cap = M:PinLimit(me())
            while #pins >= cap do table.remove(pins, 1) end
            pins[#pins + 1] = id
        end
        self:PublishPinsSoon()
        return on
    end
end

----------------------------------------------------------------------
-- Sync
----------------------------------------------------------------------
function M:Take(sender, e, live)
    local f = self:Fam(sender)
    local c = clean(e)
    local d = self:DB()
    if not (f and c and d) then return false end
    local map = d.led[f]
    if not map then map = {}; d.led[f] = map end
    if map[c.id] then return false end
    local n = 0
    for _ in pairs(map) do n = n + 1 end
    if n >= M.LEDGER_MAX then return false end
    map[c.id] = c
    self:Dirty()
    if live and now() - c.at < 180 then self:Announce(f, c) end
    return true
end

-- A line in chat about something that just happened (never about my own doing).
function M:Announce(f, c)
    local who = self:Proper(f)
    if c.k == "gift" and c.to and self:Fam(c.to) == self:MyFam() then
        GuildOS:Print("|cffFFD700Marks:|r " .. who .. " sent you " .. c.amt .. " Marks" .. (c.note and (": " .. c.note) or "") .. ".")
    elseif c.k == "shout" and c.text then
        GuildOS:Print("|cffFFD700Marks shout-out from " .. who .. ":|r " .. c.text)
    elseif c.k == "bounty" and c.dg then
        GuildOS:Print("|cffFFD700Marks bounty:|r " .. who .. " posted a bounty on " .. c.dg .. ". The first ten members to clear it get " .. M.BOUNTY_PAY .. " Marks. (/outlawos marks)")
    elseif c.k == "poolnew" and c.to and self:Fam(c.to) == self:MyFam() then
        GuildOS:Print("|cffFFD700Marks:|r " .. who .. " started a group gift for you.")
    end
end

function M:OnSync(env, sender)
    local who = low(sender)
    if not who or type(env) ~= "table" then return end
    if env.act == "pull" then
        if who == low(me()) then return end
        local t = GetTime and GetTime() or 0
        if self._pulledAt and t - self._pulledAt < 120 then return end
        self._pulledAt = t
        if C_Timer and C_Timer.After then C_Timer.After(5 + math.random() * 40, function() pcall(self.PublishLedger, self) end) end
        return
    end
    if who == low(me()) then return end
    local d = env.data
    if type(d) ~= "table" then return end
    local any = false
    if env.act == "e" then
        any = self:Take(sender, d.e, true)
    elseif env.act == "led" and type(d.list) == "table" then
        for i, e in ipairs(d.list) do
            if i > 40 then break end
            any = self:Take(sender, e, false) or any
        end
    end
    if any then
        if GuildOS.Keepsakes then GuildOS.Keepsakes:Forget() end
        if M.onChange then pcall(M.onChange) end
    end
end

function M:Init()
    wireKeepsakes()
    local S = GuildOS.SyncService
    if S and S.On then
        if S.GUILD_ONLY_DOMAINS then S.GUILD_ONLY_DOMAINS[SYNC] = true end
        S:On(SYNC, function(env, sender) pcall(M.OnSync, M, env, sender) end)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(40 + math.random() * 20, function()
            pcall(M.AutoClaims, M)
            pcall(M.PublishLedger, M)
            M:Publish("pull", {}, "BULK")
        end)
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() C_Timer.After(6, function() pcall(M.Init, M) end) end)
