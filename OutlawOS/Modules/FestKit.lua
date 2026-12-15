----------------------------------------------------------------------
-- OutlawOS - FestKit: the shared engine for the spot-and-gift festivals (Children's Week, Midsummer)
--
-- A festival made with FestKit.New(def) is held by every member's OutlawOS and passed on, like the other festivals.
-- It can have any of three kinds of thing to do:
--   spots   places to go: an officer stands on each one and records it (/<cmd> spot N); the spot travels as hashes
--           of small map cells in an officers' shared record, so nobody can read the answers. A player at the spot
--           presses the button and OutlawOS checks the map position. Officers can hand one out by hand.
--   gifts   things given to guildmates (toys, torches, mentor runs): one per guildmate per kind, up to a number.
--   ticks   things ticked off (a story read, a daily quest done), each opening on a day.
-- The engine keeps the names, the closing raffle (drawn by an officer's client, leadership plays but can't win),
-- the catch-up (pull, snap, mine), the Guild Master's preview and the slash commands. Each festival's file holds
-- its own text, rules and screen.
--
-- Wire: the festival's own SyncService domain, guild only. "spot" (a find, by its finder), "award" and "draw"
-- (kept only from an officer), "gift", "tick", "mine", "pull", "snap".
----------------------------------------------------------------------
local K = {}
GuildOS.FestKit = K
K.all = {}

local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^-]+)") or n
end
local function keyOf(n) local s = short(n); return s and s:lower() or nil end
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) end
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
K.short, K.keyOf, K.me, K.clip = short, keyOf, me, clip

local SKEW = 180

function K.New(def)
    local F = def
    K.all[#K.all + 1] = F
    F.CELL, F.RADIUS = F.CELL or 250, F.RADIUS or 3
    -- hunts: more sets of spots besides the main one (Children's Week's lost pages), each with its own record and
    -- slash word. A set is named; nil or "main" is F.spots.
    F.hunts = F.hunts or {}
    local function setDef(set)
        if set == nil or set == "main" then return F.spots end
        return type(set) == "string" and F.hunts[set] or nil
    end
    F.SetDef = function(_, set) return setDef(set) end
    F.Me, F.KeyOf = me, keyOf
    F.clockShift = 0
    local listeners = {}
    function F:Listen(fn) listeners[#listeners + 1] = fn end
    local function changed()
        if GuildOS.Keepsakes and GuildOS.Keepsakes.Forget then pcall(GuildOS.Keepsakes.Forget, GuildOS.Keepsakes) end
        for _, fn in ipairs(listeners) do pcall(fn) end
    end
    F.Changed = changed
    function F:Now() return ((GetServerTime and GetServerTime()) or time()) + (self.clockShift or 0) end

    function F:Store()
        if self.demo then return self.demo end
        local db = GuildOS.db
        if not db then return { names = {}, finds = {}, gifts = {}, ticks = {}, hunts = {} } end
        db[self.dbKey] = db[self.dbKey] or {}
        local s = db[self.dbKey][self.YEAR]
        if not s then s = {}; db[self.dbKey][self.YEAR] = s end
        s.names, s.finds, s.gifts, s.ticks = s.names or {}, s.finds or {}, s.gifts or {}, s.ticks or {}
        s.hunts = s.hunts or {}
        return s
    end

    -- phases
    function F:Visible() local t = self:Now(); return self.demo ~= nil or (t >= self.SHOW_FROM and t < self.SHOW_UNTIL) end
    function F:Open() local t = self:Now(); return t >= self.SHOW_FROM and t < self.CLOSE_AT end
    function F:Closed() return self:Now() >= self.CLOSE_AT end
    function F:Day(t)
        t = t or self:Now()
        if t < self.SHOW_FROM or t >= self.CLOSE_AT then return nil end
        return math.floor((t - self.SHOW_FROM) / 86400) + 1
    end
    function F:DayStart(d) return self.SHOW_FROM + (d - 1) * 86400 end
    function F:SpotDay(i, set) local sd = setDef(set); return sd and sd.day and sd.day(i) or 1 end
    function F:SpotOpen(i, set) local d = self:Day(); return d ~= nil and d >= self:SpotDay(i, set) end
    local function findStore(set, create)
        local s = F:Store()
        s.hunts = s.hunts or {}
        if set == nil or set == "main" then return s.finds end
        if create and not s.hunts[set] then s.hunts[set] = {} end
        return s.hunts[set] or {}
    end

    ------------------------------------------------------------------ merges (each about its sender)
    local function takeName(k, fn, fc)
        fn, fc = clip(fn, 48), clip(fc, 16)
        if fn then F:Store().names[k] = { fn = fn, fc = fc } end
    end
    local function takeFind(k, i, at, by, set)
        local sd = setDef(set)
        i, at = num(i), num(at)
        if not sd or type(k) ~= "string" or #k > 48 or not i or i ~= math.floor(i) or i < 1 or i > sd.n or not at then return false end
        if at < F:DayStart(F:SpotDay(i, set)) - SKEW or at >= F.CLOSE_AT + SKEW then return false end
        local fs = findStore(set, true)
        fs[k] = fs[k] or {}
        local cur = fs[k][i]
        if cur and cur.at <= at then return false end
        fs[k][i] = { at = at, by = clip(by, 48) }
        return true
    end
    local function takeGift(kind, from, to, g)
        local gd = F.gifts and F.gifts[kind]
        if not gd or type(from) ~= "string" or type(to) ~= "string" or type(g) ~= "table" or from == to or #from > 48 or #to > 48 then return false end
        local at = num(g.at)
        if not at or at < F.SHOW_FROM - SKEW or at >= F.CLOSE_AT + SKEW then return false end
        if gd.designs and not gd.designSet[g.d] then return false end
        local ok, note = cleanText(g.n, gd.noteMax or 60)
        if not ok then return false end
        local s = F:Store()
        s.gifts[kind] = s.gifts[kind] or {}
        s.gifts[kind][from] = s.gifts[kind][from] or {}
        local mine = s.gifts[kind][from]
        if mine[to] then return false end
        local n = 0
        for _ in pairs(mine) do n = n + 1 end
        if n >= gd.max then return false end
        mine[to] = { d = g.d, n = note, at = at, fn = clip(g.fn, 48), tn = clip(g.tn, 48), fc = clip(g.fc, 16), tc = clip(g.tc, 16) }
        return true
    end
    local function takeTick(kind, k, i, at)
        local td = F.ticks and F.ticks[kind]
        i, at = num(i), num(at)
        if not td or type(k) ~= "string" or #k > 48 or not i or i ~= math.floor(i) or i < 1 or i > td.n or not at then return false end
        local day = td.day and td.day(i) or i
        local openT = td.openAt and td.openAt(i) or F:DayStart(day)
        if at < openT - SKEW or at >= F.CLOSE_AT + SKEW then return false end
        if td.sameDay and at >= F:DayStart(day) + 86400 + SKEW then return false end
        local s = F:Store()
        s.ticks[kind] = s.ticks[kind] or {}
        s.ticks[kind][k] = s.ticks[kind][k] or {}
        if s.ticks[kind][k][i] then return false end
        s.ticks[kind][k][i] = at
        return true
    end
    local function takeDraw(d)
        if type(d) ~= "table" then return false end
        local at, by = num(d.at), clip(d.by, 48)
        if not (at and by) or at < F.CLOSE_AT or type(d.w) ~= "table" then return false end
        local w, wn, p = {}, {}, {}
        for i = 1, 4 do
            local k = clip(d.w[i], 48)
            if k then w[i] = k:lower(); wn[i] = clip(type(d.wn) == "table" and d.wn[i], 48) or k; p[i] = num(type(d.p) == "table" and d.p[i]) or 0 end
        end
        local s = F:Store()
        if s.draw and s.draw.at <= at then return false end
        s.draw = { w = w, wn = wn, p = p, at = at, by = by, n = num(d.n) or 0 }
        return true
    end
    F._take = { find = takeFind, gift = takeGift, tick = takeTick, draw = takeDraw, name = takeName }
    F.SKEW, F.Clean, F.Num, F.Clip, F.MyClass = SKEW, cleanText, num, clip, myClass
    if F.gifts then
        for _, gd in pairs(F.gifts) do
            if gd.designs then gd.designSet = {}; for _, d in ipairs(gd.designs) do gd.designSet[d] = true end end
        end
    end

    local function publish(act, data)
        if F.demo or not GuildOS.SyncService then return end
        GuildOS.SyncService:Publish(F.domain, act, data, { priority = "NORMAL", now = act ~= "snap" and act ~= "pull" })
    end
    F.Publish = function(_, act, data) publish(act, data) end

    ------------------------------------------------------------------ spots
    local function cellHash(i, zone, cx, cy, set)
        local pre = (set and set ~= "main") and (set .. "|") or ""
        return string.format("%08x", fnv(F.domain .. "|" .. F.YEAR .. "|" .. pre .. i .. "|" .. tostring(zone):lower() .. "|" .. cx .. "|" .. cy))
    end
    function F:Spots(set)
        local sd = setDef(set)
        if not sd then return {} end
        if self.demo then self.demo.rec = self.demo.rec or {}; return self.demo.rec[sd.record] or {} end
        local E = GuildOS.EKO
        local rec = E and E.GetShared and E:GetShared(sd.record)
        return type(rec) == "table" and rec or {}
    end
    function F:SpotSet(i, set)
        local s = self:Spots(set)[tostring(i)]
        return type(s) == "table" and type(s.h) == "string" and type(s.z) == "string" and s or nil
    end
    function F:Here()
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
    function F:RecordSpot(i, set)
        local sd = setDef(set)
        i = tonumber(i)
        if not sd or not i or i < 1 or i > sd.n then return false, "Which one? 1 to " .. (sd and sd.n or 0) end
        if not (GuildOS:IsOfficer() or self.demo) then return false, "Only officers can set the spots." end
        local zone, cx, cy = self:Here()
        if not zone then return false, "OutlawOS can't read your position here (inside a building or an instance?). Step outside, or hand it out with award." end
        local hs = {}
        for dx = -self.RADIUS, self.RADIUS do
            for dy = -self.RADIUS, self.RADIUS do
                if dx * dx + dy * dy <= self.RADIUS * self.RADIUS then hs[#hs + 1] = cellHash(i, zone, cx + dx, cy + dy, set) end
            end
        end
        local all = {}
        for k, v in pairs(self:Spots(set)) do all[k] = v end
        all[tostring(i)] = { z = zone, h = table.concat(hs, ","), at = self:Now(), by = me() }
        if self.demo then self.demo.rec = self.demo.rec or {}; self.demo.rec[sd.record] = all
        else
            local E = GuildOS.EKO
            if not (E and E.SetShared and E:SetShared(sd.record, all, "NORMAL")) then return false, "Couldn't save the spot." end
        end
        changed()
        return true, zone
    end
    function F:AtSpot(i, set)
        local spot = self:SpotSet(i, set)
        if not spot then return nil end
        local zone, cx, cy = self:Here()
        if not zone or zone:lower() ~= spot.z:lower() then return false end
        return (("," .. spot.h .. ","):find("," .. cellHash(i, zone, cx, cy, set) .. ",", 1, true)) ~= nil
    end
    function F:Found(k, set) return findStore(set)[k or keyOf(me())] or {} end
    function F:FoundCount(k, set) local n = 0; for _ in pairs(self:Found(k, set)) do n = n + 1 end; return n end
    function F:FindAt(k, n, set)
        local ts = {}
        for _, f in pairs(self:Found(k, set)) do ts[#ts + 1] = f.at end
        table.sort(ts)
        return ts[n]
    end
    function F:Claim(i, set)
        local sd = setDef(set)
        if not sd then return false, "Nothing to find." end
        if not self:Open() then return false, self:Closed() and (self.label .. " is over.") or (self.label .. " hasn't started yet.") end
        if not self:SpotOpen(i, set) then return false, "That one isn't open yet." end
        if self:Found(nil, set)[i] then return false, sd.doneText or "Already done!" end
        local at = self:AtSpot(i, set)
        if at == nil then return false, "This spot hasn't been set yet. Check back soon!" end
        if not at then return false, sd.missText or "Not here. Keep looking!" end
        local k, t = keyOf(me()), self:Now()
        takeName(k, me(), myClass())
        if not takeFind(k, i, t, nil, set) then return false, "That couldn't be saved." end
        publish("spot", { k = k, i = i, at = t, fn = me(), fc = myClass(), h = (set ~= "main") and set or nil })
        changed()
        return true
    end
    function F:Award(name, i, set)
        local sd = setDef(set)
        i = tonumber(i)
        if not (GuildOS:IsOfficer() or self.demo) then return false, "Only officers can hand these out." end
        if not sd or not i or i < 1 or i > sd.n then return false, "Which one? 1 to " .. (sd and sd.n or 0) end
        local full, cls = self:Guildmate(name)
        if not full then return false, "That name isn't in the guild." end
        local k = keyOf(full)
        local t = math.min(math.max(self:Now(), self:DayStart(self:SpotDay(i, set))), self.CLOSE_AT - 1)
        takeName(k, full, cls)
        if not takeFind(k, i, t, me(), set) then return false, full .. " already has that one." end
        publish("award", { k = k, i = i, at = t, fn = full, fc = cls, h = (set ~= "main") and set or nil })
        changed()
        return true, full
    end

    ------------------------------------------------------------------ gifts and ticks
    function F:Guildmate(name)
        if self.demo then
            local LN = GuildOS.LunarNewYear
            for _, n in ipairs(LN and LN.DEMO_NAMES or {}) do
                if n:lower() == tostring(name):lower() or (n:match("^(%S+)") or ""):lower() == tostring(name):lower() then return n, "MAGE" end
            end
            return clip(name, 48), "MAGE"
        end
        local LN = GuildOS.LunarNewYear
        if LN and LN.Guildmate then return LN:Guildmate(name) end
    end
    function F:GiftsFrom(kind, k) local g = self:Store().gifts[kind]; return (g and g[k or keyOf(me())]) or {} end
    function F:GiftCount(kind, k) local n = 0; for _ in pairs(self:GiftsFrom(kind, k)) do n = n + 1 end; return n end
    function F:GiftsTo(kind, k)
        k = k or keyOf(me())
        local out = {}
        for from, list in pairs(self:Store().gifts[kind] or {}) do
            local g = type(list) == "table" and list[k]
            if g then out[#out + 1] = { from = from, d = g.d, n = g.n, at = g.at, name = g.fn or from, cls = g.fc } end
        end
        table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
        return out
    end
    function F:FirstGift(kind, k)
        local first
        for _, g in pairs(self:GiftsFrom(kind, k)) do if not first or g.at < first then first = g.at end end
        return first
    end
    function F:GiftAt(kind, k, n)
        local ts = {}
        for _, g in pairs(self:GiftsFrom(kind, k)) do ts[#ts + 1] = g.at end
        table.sort(ts)
        return ts[n]
    end
    function F:Give(kind, to, design, note)
        local gd = self.gifts[kind]
        if not self:Open() then return false, self:Closed() and (self.label .. " is over.") or (self.label .. " hasn't started yet.") end
        local name, cls = self:Guildmate(to)
        if not name or name == "" then return false, "That name isn't in the guild." end
        local from, tk = keyOf(me()), keyOf(name)
        if tk == from then return false, gd.selfText or "Pick someone else!" end
        if gd.designs and not gd.designSet[design] then return false, "Pick one first." end
        if gd.check then local ok, why = gd.check(self, name, cls); if not ok then return false, why end end
        local ok, text = cleanText(note, gd.noteMax or 60)
        if not ok then return false, text end
        if self:GiftsFrom(kind)[tk] then return false, gd.dupText and gd.dupText(name) or ("Already done for " .. name .. ".") end
        if self:GiftCount(kind) >= gd.max then return false, gd.fullText or ("That's all " .. gd.max .. ".") end
        local g = { d = design, n = text, at = self:Now(), fn = me(), tn = name, fc = myClass(), tc = cls }
        takeName(from, me(), myClass())
        if not takeGift(kind, from, tk, g) then return false, "That couldn't be saved." end
        publish("gift", { kind = kind, k = from, to = tk, g = g })
        changed()
        return true, name
    end
    function F:Ticks(kind, k) local t = self:Store().ticks[kind]; return (t and t[k or keyOf(me())]) or {} end
    function F:TickCount(kind, k) local n = 0; for _ in pairs(self:Ticks(kind, k)) do n = n + 1 end; return n end
    function F:TickAt(kind, k, n)
        local ts = {}
        for _, at in pairs(self:Ticks(kind, k)) do ts[#ts + 1] = at end
        table.sort(ts)
        return ts[n]
    end
    function F:TickOpen(kind, i)
        local td = self.ticks[kind]
        local d = self:Day()
        local day = td.day and td.day(i) or i
        if not d then return false end
        if td.openAt then return self:Now() >= td.openAt(i) end
        if td.sameDay then return d == day end
        return d >= day
    end
    function F:Tick(kind, i)
        local td = self.ticks[kind]
        if not self:Open() then return false, self:Closed() and (self.label .. " is over.") or (self.label .. " hasn't started yet.") end
        if not self:TickOpen(kind, i) then return false, "That one isn't open right now." end
        if self:Ticks(kind)[i] then return false, "Already done!" end
        if td.cap and self:TickCount(kind) >= td.cap then return false, "You've done all " .. td.cap .. "!" end
        local k, t = keyOf(me()), self:Now()
        takeName(k, me(), myClass())
        if not takeTick(kind, k, i, t) then return false, "That couldn't be saved." end
        publish("tick", { kind = kind, k = k, i = i, at = t, fn = me(), fc = myClass() })
        changed()
        return true
    end

    ------------------------------------------------------------------ reading
    function F:NameOf(k)
        local n = self:Store().names[k]
        return (n and n.fn) or k, n and n.fc
    end
    function F:Everyone()
        local s, set = self:Store(), {}
        for k in pairs(s.finds) do set[k] = true end
        for _, kinds in pairs(s.gifts) do for k in pairs(kinds) do set[k] = true end end
        for _, kinds in pairs(s.ticks) do for k in pairs(kinds) do set[k] = true end end
        for _, ks in pairs(s.hunts or {}) do for k in pairs(ks) do set[k] = true end end
        if self.extEveryone then pcall(self.extEveryone, self, set) end
        return set
    end
    function F:Leaders(n)
        local out = {}
        for k in pairs(self:Everyone()) do
            local sc = self.score and self:score(k) or self:Entries(k)
            if sc > 0 then local nm, c = self:NameOf(k); out[#out + 1] = { k = k, name = nm, cls = c, score = sc } end
        end
        table.sort(out, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.k < b.k end)
        local top = {}
        for i = 1, math.min(n or 3, #out) do top[i] = out[i] end
        return top
    end
    function F:Entries(k) return self.entries and self:entries(k or keyOf(me())) or 0 end
    function F:GuildCount() return self.guildCount and self:guildCount() or 0 end
    function F:TierReached(i) return self.TIERS and self.TIERS[i] and self:GuildCount() >= self.TIERS[i] end
    function F:Prizes()
        local p = {}
        for i, v in ipairs(self.PRIZES) do p[i] = v end
        if self.TIERS and self:TierReached(#self.TIERS) then p[#p + 1] = 100 end
        return p
    end

    ------------------------------------------------------------------ raffle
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
            local ok, main = pcall(EKO.MainOf, EKO, (F:NameOf(k)))
            if ok and type(main) == "string" and set[main:lower()] then return true end
        end
        return false
    end
    function F:IsLeaderKey(k) if self.demo then return false end return isLeader(k, leaderSet()) end
    function F:Pool()
        local leaders = self.demo and {} or leaderSet()
        local keys = {}
        for k in pairs(self:Everyone()) do
            -- leadership plays but can't win; nor can anyone who has left the guild since
            if self:Entries(k) > 0 and not isLeader(k, leaders) and (self.demo or GuildOS:InGuildNow(self:NameOf(k) or k) ~= false) then keys[#keys + 1] = k end
        end
        table.sort(keys)
        return keys
    end
    function F:Draw() return self:Store().draw end
    function F:MayDraw() return not self:Store().draw and self:Closed() and (self.demo ~= nil or GuildOS:IsOfficer() == true) end
    function F:RunDraw()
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
            GuildOS:Print("|cffffd200" .. self.label .. " raffle:|r " .. table.concat(parts, ", ") .. ". Mail the gold to the winners.")
        end
        return true
    end
    function F:_AutoDraw()
        if self.demo or not self:MayDraw() then return end
        GuildOS.Compat.After(20 + math.random() * 60, function() if self:MayDraw() then self:RunDraw() end end)
    end

    ------------------------------------------------------------------ receiving and catching up
    function F:Snapshot()
        local s = self:Store()
        local x
        if self.extSnapshot then local ok, r = pcall(self.extSnapshot, self); if ok then x = r end end
        return { y = self.YEAR, f = s.finds, g = s.gifts, t = s.ticks, n = s.names, dr = s.draw, h = s.hunts, x = x }
    end
    function F:TakeSnapshot(d)
        if type(d) ~= "table" or d.y ~= self.YEAR then return false end
        local any = false
        for k, list in pairs(type(d.f) == "table" and d.f or {}) do
            if type(list) == "table" then
                for i, f in pairs(list) do
                    if type(f) == "table" and (not f.by or GuildOS:IsOfficerByName(f.by)) then any = takeFind(k, i, f.at, f.by) or any end
                end
            end
        end
        for kind, froms in pairs(type(d.g) == "table" and d.g or {}) do
            if type(froms) == "table" then
                for from, list in pairs(froms) do
                    if type(list) == "table" then for to, g in pairs(list) do any = takeGift(kind, from, to, g) or any end end
                end
            end
        end
        for kind, ks in pairs(type(d.t) == "table" and d.t or {}) do
            if type(ks) == "table" then
                for k, list in pairs(ks) do
                    if type(list) == "table" then for i, at in pairs(list) do any = takeTick(kind, k, i, at) or any end end
                end
            end
        end
        for k, n in pairs(type(d.n) == "table" and d.n or {}) do
            if type(k) == "string" and type(n) == "table" and not self:Store().names[k] then takeName(k, n.fn, n.fc) end
        end
        if type(d.dr) == "table" and type(d.dr.by) == "string" and GuildOS:IsOfficerByName(d.dr.by) then any = takeDraw(d.dr) or any end
        for set, ks in pairs(type(d.h) == "table" and d.h or {}) do
            if setDef(set) and type(ks) == "table" then
                for k, list in pairs(ks) do
                    if type(list) == "table" then
                        for i, f in pairs(list) do
                            if type(f) == "table" and (not f.by or GuildOS:IsOfficerByName(f.by)) then any = takeFind(k, i, f.at, f.by, set) or any end
                        end
                    end
                end
            end
        end
        if self.extTakeSnapshot and type(d.x) == "table" then local ok, r = pcall(self.extTakeSnapshot, self, d.x); any = (ok and r) or any end
        return any
    end
    function F:OnSync(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or self.demo then return end
        local act, sk = env.act, keyOf(sender)
        local any = false
        if (act == "spot" or act == "gift" or act == "tick" or act == "mine") and d.k == sk then
            if d.fn or not self:Store().names[sk] then takeName(sk, d.fn or short(sender), d.fc) end
        end
        local hset = type(d.h) == "string" and d.h or nil
        if act == "spot" then
            if d.k == sk then any = takeFind(sk, d.i, d.at, nil, hset) end
        elseif act == "award" then
            if GuildOS:IsOfficerByName(sender) and type(d.k) == "string" then takeName(d.k, d.fn, d.fc); any = takeFind(d.k, d.i, d.at, short(sender), hset) end
        elseif act == "gift" then
            if d.k == sk then any = takeGift(d.kind, sk, d.to, d.g) end
        elseif act == "tick" then
            if d.k == sk then any = takeTick(d.kind, sk, d.i, d.at) end
        elseif act == "mine" then
            if d.k == sk then
                for i, f in pairs(type(d.f) == "table" and d.f or {}) do if type(f) == "table" and not f.by then any = takeFind(sk, i, f.at) or any end end
                for kind, list in pairs(type(d.g) == "table" and d.g or {}) do
                    if type(list) == "table" then for to, g in pairs(list) do any = takeGift(kind, sk, to, g) or any end end
                end
                for kind, list in pairs(type(d.t) == "table" and d.t or {}) do
                    if type(list) == "table" then for i, at in pairs(list) do any = takeTick(kind, sk, i, at) or any end end
                end
                for set, list in pairs(type(d.h) == "table" and d.h or {}) do
                    if type(list) == "table" then
                        for i, f in pairs(list) do if type(f) == "table" and not f.by then any = takeFind(sk, i, f.at, nil, set) or any end end
                    end
                end
                if self.extTakeMine and d.x ~= nil then local ok, r = pcall(self.extTakeMine, self, sk, d.x); any = (ok and r) or any end
            end
        elseif act == "draw" then
            if GuildOS:IsOfficerByName(sender) then any = takeDraw(d.d) end
        elseif act == "pull" then
            self:_AnswerPull()
        elseif act == "snap" then
            self._snapSeenAt = GetTime and GetTime() or 0
            any = self:TakeSnapshot(d)
        elseif self.onAct then
            local ok, r = pcall(self.onAct, self, act, d, sender, sk)
            any = ok and r or false
        end
        if any then changed() end
    end
    function F:_AnswerPull()
        local s = self:Store()
        if not next(s.finds) and not next(s.gifts) and not next(s.ticks) and not next(s.hunts or {})
            and not (self.extHasData and self:extHasData()) then return end
        local t = GetTime and GetTime() or 0
        if self._answeredAt and t - self._answeredAt < 120 then return end
        local asked = t
        GuildOS.Compat.After(2 + math.random() * 8, function()
            if (self._snapSeenAt or -1) >= asked then return end
            self._answeredAt = GetTime and GetTime() or 0
            publish("snap", self:Snapshot())
        end)
    end
    function F:Pull() publish("pull", {}) end
    function F:PushMine()
        local s, k = self:Store(), keyOf(me())
        local f, g, t, h = s.finds[k], {}, {}, {}
        local any = f and next(f) ~= nil
        for kind, froms in pairs(s.gifts) do if froms[k] then g[kind] = froms[k]; any = true end end
        for kind, ks in pairs(s.ticks) do if ks[k] then t[kind] = ks[k]; any = true end end
        for set, ks in pairs(s.hunts or {}) do if ks[k] then h[set] = ks[k]; any = true end end
        local x
        if self.extMine then local ok, r = pcall(self.extMine, self, k); if ok and r ~= nil then x = r; any = true end end
        if not any then return end
        publish("mine", { k = k, f = f or {}, g = g, t = t, h = h, x = x, fn = me(), fc = myClass() })
    end

    function F:Initialize()
        if GuildOS.SyncService then
            GuildOS.SyncService.GUILD_ONLY_DOMAINS[self.domain] = true
            GuildOS.SyncService:On(self.domain, function(env, sender) F:OnSync(env, sender) end)
        end
        local fr = CreateFrame("Frame")
        fr:RegisterEvent("PLAYER_ENTERING_WORLD")
        fr:SetScript("OnEvent", function(_, _, isLogin, isReload)
            if not F:Visible() or not (isLogin or isReload) then return end
            GuildOS.Compat.After(34 + math.random() * 10, function() F:Pull() end)
            GuildOS.Compat.After(52 + math.random() * 15, function() pcall(F.PushMine, F) end)
            GuildOS.Compat.After(60, function()
                if F:Closed() then pcall(F._AutoDraw, F) return end
                if F.loginHint then local ok, msg = pcall(F.loginHint, F); if ok and msg then GuildOS:CatchUp(msg) end end
            end)
        end)
        if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60, function() if F:Closed() and F:Visible() then pcall(F._AutoDraw, F) end end) end
    end

    ------------------------------------------------------------------ the Guild Master's preview
    function F:MayPreview()
        if GuildOS.TEST_BUILD then return true end
        local ok, gm = pcall(GuildOS.Compat.IsGuildLeader)
        return ok and gm and true or false
    end
    local DEMO_CLASSES = { "HUNTER", "ROGUE", "WARRIOR", "PRIEST", "MAGE", "WARLOCK", "HUNTER", "PALADIN", "DRUID", "PALADIN" }
    function F:Preview(phase)
        if not self:MayPreview() then GuildOS:Print("The " .. self.label .. " preview is for the Guild Master."); return end
        local function tabs() if GuildOS.UI and GuildOS.UI.OnFeatureToggled then pcall(GuildOS.UI.OnFeatureToggled, GuildOS.UI) end end
        if phase == "off" then
            self.demo, self.demoHere, self.clockShift = nil, nil, 0
            changed(); tabs(); GuildOS:Print(self.label .. " preview off."); return
        end
        local at = self.previews and self.previews[phase or ""]
        if not at then
            local names = {}
            for _, p in ipairs(self.previewOrder or {}) do names[#names + 1] = p end
            GuildOS:Print("/" .. self.cmd .. " preview " .. table.concat(names, " | ") .. " | off"); return
        end
        if type(at) == "function" then at = at(self) end
        local real = (GetServerTime and GetServerTime()) or time()
        self.clockShift = at - real
        local d = { names = {}, finds = {}, gifts = {}, ticks = {}, hunts = {}, rec = {} }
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
                if self.spots then
                    d.finds[k] = {}
                    for s = 1, self.spots.n do
                        if self:SpotDay(s) <= today and (i + s) % 3 ~= 0 then d.finds[k][s] = { at = self:DayStart(self:SpotDay(s)) + 900 + i * 300 } end
                    end
                end
                for set, hd in pairs(self.hunts) do
                    d.hunts[set] = d.hunts[set] or {}
                    d.hunts[set][k] = {}
                    for s = 1, hd.n do
                        if self:SpotDay(s, set) <= today and (i + s) % 4 ~= 0 then d.hunts[set][k][s] = { at = self:DayStart(self:SpotDay(s, set)) + 2400 + i * 300 } end
                    end
                end
                if self.demoSeed then pcall(self.demoSeed, self, d, k, n, i, mk, today) end
            end
        end
        if phase == "closed" then
            d.draw = { w = { names[2]:lower(), names[4]:lower(), names[6]:lower() }, wn = { names[2], names[4], names[6] }, p = { 500, 300, 100 },
                at = self.CLOSE_AT + 1800, by = "Korgran Ironborne", n = #names }
        end
        changed(); tabs()
        if GuildOS.Festivals then GuildOS.Compat.After(0.1, function() GuildOS.Festivals:Open(self.id) end) end
        GuildOS:Print(self.label .. " preview: " .. phase .. ". Nothing is sent to the guild. /" .. self.cmd .. " preview off to stop.")
    end

    ------------------------------------------------------------------ slash commands
    -- Each hunt's word: "<w> N" records, "<w>s" lists, "test<w> N" checks, "award<w> Name N" hands one out.
    F.huntCmd = {}
    for set, hd in pairs(F.hunts) do
        hd.cmd = hd.cmd or set
        F.huntCmd[hd.cmd] = { set, "rec" }; F.huntCmd[hd.cmd .. "s"] = { set, "list" }
        F.huntCmd["test" .. hd.cmd] = { set, "test" }; F.huntCmd["award" .. hd.cmd] = { set, "award" }
    end
    _G["SLASH_OUTLAWOS" .. F.cmd:upper() .. "1"] = "/" .. F.cmd
    if F.cmd2 then _G["SLASH_OUTLAWOS" .. F.cmd:upper() .. "2"] = "/" .. F.cmd2 end
    SlashCmdList["OUTLAWOS" .. F.cmd:upper()] = function(msg)
        local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
        cmd = (cmd or ""):lower()
        if cmd == "preview" then F:Preview((arg or ""):lower())
        elseif cmd == "spot" and F.spots then
            local ok, why = F:RecordSpot(arg)
            GuildOS:Print(ok and (F.spots.noun .. " " .. arg .. " saved here, in " .. why .. ". It goes out to the guild as a scrambled record.") or why)
        elseif cmd == "spots" and F.spots then
            local out = {}
            for i = 1, F.spots.n do out[#out + 1] = i .. (F:SpotSet(i) and " set" or " |cffff6060not set|r") end
            GuildOS:Print(F.label .. " spots: " .. table.concat(out, ", "))
        elseif cmd == "test" and F.spots then
            local i = tonumber(arg)
            local r = i and F:AtSpot(i)
            GuildOS:Print(i and (r == nil and "No spot set for that one." or (r and "|cff73d973You're on the spot.|r" or "Not on the spot.")) or ("/" .. F.cmd .. " test <number>"))
        elseif cmd == "award" and F.spots then
            local name, i = (arg or ""):match("^(.-)%s+(%d+)$")
            local ok, why = F:Award(name or "", i)
            GuildOS:Print(ok and (why .. " gets " .. F.spots.noun:lower() .. " " .. i .. ".") or why)
        elseif F.huntCmd and F.huntCmd[cmd] then
            local set, how = F.huntCmd[cmd][1], F.huntCmd[cmd][2]
            local hd = F.hunts[set]
            if how == "rec" then
                local ok, why = F:RecordSpot(arg, set)
                GuildOS:Print(ok and (hd.noun .. " " .. arg .. " saved here, in " .. why .. ". It goes out to the guild as a scrambled record.") or why)
            elseif how == "list" then
                local out = {}
                for i = 1, hd.n do out[#out + 1] = i .. (F:SpotSet(i, set) and " set" or " |cffff6060not set|r") end
                GuildOS:Print(F.label .. " " .. hd.noun:lower() .. " spots: " .. table.concat(out, ", "))
            elseif how == "test" then
                local i = tonumber(arg)
                local r = i and F:AtSpot(i, set)
                GuildOS:Print(i and (r == nil and "No spot set for that one." or (r and "|cff73d973You're on the spot.|r" or "Not on the spot.")) or ("/" .. F.cmd .. " test" .. hd.cmd .. " <number>"))
            else
                local name, i = (arg or ""):match("^(.-)%s+(%d+)$")
                local ok, why = F:Award(name or "", i, set)
                GuildOS:Print(ok and (why .. " gets " .. hd.noun:lower() .. " " .. i .. ".") or why)
            end
        elseif F.slashExtra and F.slashExtra[cmd] then F.slashExtra[cmd](F, arg)
        elseif cmd == "pull" then F:Pull(); GuildOS:Print("Asked the guild for " .. F.label .. ".")
        elseif cmd == "draw" then if not F:RunDraw() then GuildOS:Print("The raffle can be drawn by an officer after the event closes, once.") end
        elseif not F:Visible() then
            GuildOS:Print(F.label .. " runs " .. F.dates .. "." .. (F:MayPreview() and (" /" .. F.cmd .. " preview " .. table.concat(F.previewOrder or {}, " | ")) or ""))
        elseif GuildOS.Festivals then GuildOS.Festivals:Open(F.id) end
    end
    return F
end
