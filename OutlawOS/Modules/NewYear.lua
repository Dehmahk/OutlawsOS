----------------------------------------------------------------------
-- OutlawOS - Outlaws' New Year (Dec 27, 2026 to Jan 3, 2027)
--
-- Four things to do, each held by every member's OutlawOS and passed on, so nothing needs a host online:
--   Countdown         four toasts on New Year's Eve, one at each US midnight (Eastern, Central, Mountain,
--                     Pacific). Raise a Toast works from 10 minutes before a midnight to 15 minutes after it.
--   Resolutions       one WoW goal for 2027 each (80 characters). Written until the event closes, then kept to read.
--   2026 in Review    the guild's year from what OutlawOS already holds, and a card of your own.
--   Daily Challenges  one a day for the 8 days. A day's challenge opens on its day and can be done until the
--                     event closes. Each one done is one entry in the closing raffle (5g / 3g / 1g, drawn by an
--                     officer's client after Jan 3; leadership takes part but can't win).
-- Keepsakes (Modules/Keepsakes.lua): Midnight Toast, Resolution Scroll, Year of the Outlaw Medallion (all 8 days),
-- First Toast of 2027 (the first toast after Eastern midnight), and Kept My Word (handed out by officers).
--
-- Wire: SyncService domain "newyear", guild only. Every act is about its sender: "toast", "res", "day", "mine"
-- (at login each client sends its own again). "pull" asks for the event, "snap" answers with all of it from one
-- client, "draw" is the raffle, kept only from an officer.
----------------------------------------------------------------------
local NY = {}
GuildOS.NewYear = NY

NY.YEAR = 2027
-- All on the server's clock (Central, UTC-6): midnight server time is 1 AM Eastern.
NY.SHOW_FROM  = 1798351200   -- Sun Dec 27 2026 00:00 server: the tab appears, day 1
NY.CLOSE_AT   = 1799042400   -- Mon Jan 4 2027 00:00 server: everything closes (the end of Sun Jan 3)
NY.SHOW_UNTIL = 1799647200   -- Mon Jan 11 00:00 server: the tab goes (keepsakes stay)
NY.DAYS = 8
NY.RES_MAX = 80
NY.TOAST_BEFORE, NY.TOAST_AFTER = 600, 900
NY.MIDNIGHTS = {
    { zone = "Eastern",  at = 1798779600 },   -- Thu Dec 31 11 PM server
    { zone = "Central",  at = 1798783200 },   -- Fri Jan 1 12 AM server
    { zone = "Mountain", at = 1798786800 },   -- 1 AM server
    { zone = "Pacific",  at = 1798790400 },   -- 2 AM server
}
NY.PRIZES = { 500, 300, 100 }   -- silver: 5g, 3g, 1g

-- One per day, from Sun Dec 27. `auto` ones tick themselves.
NY.CHALLENGES = {
    { id = "res",     title = "Make a Resolution",   text = "Write your goal for 2027 on the Resolutions page.", auto = true },
    { id = "bounty",  title = "Bounty Hunter",       text = "Clear a dungeon on this week's Bounty Board with 3+ Outlaws." },
    { id = "lowbie",  title = "Lend a Hand",         text = "Help a guildmate under level 20: a quest, a dungeon or an escort." },
    { id = "shot",    title = "Favorite Spot",       text = "Take a screenshot at your favorite spot in Azeroth." },
    { id = "toast",   title = "Raise a Toast",       text = "Toast at one of the four midnights on New Year's Eve.", auto = true },
    { id = "level",   title = "New Year, New Level", text = "Gain a level. It ticks itself when you level up.", auto = true },
    { id = "gift",    title = "Send a Gift",         text = "Mail a guildmate something nice: a potion, some silver, a snack." },
    { id = "event",   title = "Join the Party",      text = "Join a guild event or a group from the guild." },
}

local listeners = {}
function NY:Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    if GuildOS.Keepsakes and GuildOS.Keepsakes.Forget then pcall(GuildOS.Keepsakes.Forget, GuildOS.Keepsakes) end
    NY._reviewAt = nil
    for _, fn in ipairs(listeners) do pcall(fn) end
end
NY.Changed = changed

NY.clockShift = 0
function NY:Now() return ((GetServerTime and GetServerTime()) or time()) + (self.clockShift or 0) end

local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^-]+)") or n
end
local function keyOf(n) local s = short(n); return s and s:lower() or nil end
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) end
NY.Me, NY.KeyOf = me, keyOf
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

function NY:Store()
    if self.demo then return self.demo end
    local db = GuildOS.db
    if not db then return { toasts = {}, names = {}, res = {}, days = {} } end
    db.newyear = db.newyear or {}
    local s = db.newyear[self.YEAR]
    if not s then s = {}; db.newyear[self.YEAR] = s end
    s.toasts, s.names, s.res, s.days = s.toasts or {}, s.names or {}, s.res or {}, s.days or {}
    return s
end

----------------------------------------------------------------------
-- Phases
----------------------------------------------------------------------
function NY:Visible()
    local t = self:Now()
    return self.demo ~= nil or (t >= self.SHOW_FROM and t < self.SHOW_UNTIL)
end
function NY:Open() local t = self:Now(); return t >= self.SHOW_FROM and t < self.CLOSE_AT end
function NY:Closed() return self:Now() >= self.CLOSE_AT end
-- Today's day of the event (1 to 8), or nil outside it.
function NY:Day(t)
    t = t or self:Now()
    if t < self.SHOW_FROM or t >= self.CLOSE_AT then return nil end
    return math.floor((t - self.SHOW_FROM) / 86400) + 1
end
function NY:DayStart(d) return self.SHOW_FROM + (d - 1) * 86400 end

-- The midnight a toast at time t belongs to (its window), or nil.
function NY:ToastWindow(t)
    t = t or self:Now()
    for i, m in ipairs(self.MIDNIGHTS) do
        if t >= m.at - self.TOAST_BEFORE and t < m.at + self.TOAST_AFTER then return i end
    end
end
-- The next midnight still to come (index), or nil when all four have passed.
function NY:NextMidnight(t)
    t = t or self:Now()
    for i, m in ipairs(self.MIDNIGHTS) do if t < m.at then return i end end
end

----------------------------------------------------------------------
-- Merges (each about its sender)
----------------------------------------------------------------------
local SKEW = 180
local function takeName(k, fn, fc)
    fn, fc = clip(fn, 48), clip(fc, 16)
    if not fn then return end
    local s = NY:Store()
    s.names[k] = { fn = fn, fc = fc }
end
local function takeToast(k, i, at)
    i, at = num(i), num(at)
    local m = i and NY.MIDNIGHTS[i]
    if type(k) ~= "string" or #k > 48 or not m or not at then return false end
    if at < m.at - NY.TOAST_BEFORE - SKEW or at > m.at + NY.TOAST_AFTER + SKEW then return false end
    local s = NY:Store()
    s.toasts[k] = s.toasts[k] or {}
    local cur = s.toasts[k][i]
    if cur and cur <= at then return false end
    s.toasts[k][i] = at
    return true
end
local function takeRes(k, t, at)
    at = num(at)
    if type(k) ~= "string" or #k > 48 or not at or at < NY.SHOW_FROM - SKEW or at >= NY.CLOSE_AT + SKEW then return false end
    local ok, text = cleanText(t, NY.RES_MAX)
    if not ok or text == "" then return false end
    local s = NY:Store()
    local cur = s.res[k]
    if cur and cur.at >= at then return false end
    s.res[k] = { t = text, at = at }
    return true
end
local function takeDay(k, d, at)
    d, at = num(d), num(at)
    if type(k) ~= "string" or #k > 48 or not d or d ~= math.floor(d) or d < 1 or d > NY.DAYS or not at then return false end
    if at < NY:DayStart(d) - SKEW or at >= NY.CLOSE_AT + SKEW then return false end
    local s = NY:Store()
    s.days[k] = s.days[k] or {}
    local cur = s.days[k][d]
    if cur and cur <= at then return false end
    s.days[k][d] = at
    return true
end
local function takeDraw(d)
    if type(d) ~= "table" then return false end
    local at, by = num(d.at), clip(d.by, 48)
    if not (at and by) or at < NY.CLOSE_AT or type(d.w) ~= "table" then return false end
    local w, wn = {}, {}
    for i = 1, #NY.PRIZES do
        local k = clip(d.w[i], 48)
        if k then w[i] = k:lower(); wn[i] = clip(type(d.wn) == "table" and d.wn[i], 48) or k end
    end
    local s = NY:Store()
    local cur = s.draw
    if cur and cur.at <= at then return false end
    s.draw = { w = w, wn = wn, at = at, by = by, n = num(d.n) or 0 }
    return true
end
NY._take = { toast = takeToast, res = takeRes, day = takeDay, draw = takeDraw, name = takeName }

local function publish(act, data)
    if NY.demo or not GuildOS.SyncService then return end
    GuildOS.SyncService:Publish("newyear", act, data, { priority = "NORMAL" })
end
local function myClass() return select(2, UnitClass("player")) end

----------------------------------------------------------------------
-- Doing things
----------------------------------------------------------------------
function NY:CanToast()
    local i = self:ToastWindow()
    if not i then return false end
    local t = self:Store().toasts[keyOf(me())]
    return not (t and t[i]), i
end

function NY:Toast()
    local i = self:ToastWindow()
    if not i then
        local n = self:NextMidnight()
        return false, n and ("Toasts open 10 minutes before " .. self.MIDNIGHTS[n].zone .. " midnight.") or "The toasts are over. Happy New Year!"
    end
    local k = keyOf(me())
    local at = self:Now()
    takeName(k, me(), myClass())
    if not takeToast(k, i, at) then return false, "You already toasted " .. self.MIDNIGHTS[i].zone .. " midnight." end
    publish("toast", { k = k, i = i, at = at, fn = me(), fc = myClass() })
    changed()
    return true, i
end

function NY:SetResolution(text)
    if not self:Open() then return false, self:Closed() and "Resolutions closed on Jan 3." or "Resolutions open Dec 27." end
    local ok, t = cleanText(text, self.RES_MAX)
    if not ok then return false, t end
    if t == "" then return false, "Write a goal first." end
    local k, at = keyOf(me()), self:Now()
    takeName(k, me(), myClass())
    if not takeRes(k, t, at) then return false, "That resolution couldn't be saved." end
    publish("res", { k = k, t = t, at = at, fn = me(), fc = myClass() })
    changed()
    return true
end

-- Mark a day's challenge done (the honor-system ones; the auto ones tick themselves).
function NY:MarkDay(d)
    local today = self:Day()
    if not today then return false, self:Closed() and "The challenges closed on Jan 3." or "The challenges start Dec 27." end
    if d > today then return false, "That one opens " .. (d - today == 1 and "tomorrow." or ("in " .. (d - today) .. " days.")) end
    local k, at = keyOf(me()), self:Now()
    takeName(k, me(), myClass())
    if not takeDay(k, d, at) then return false, "Already done." end
    publish("day", { k = k, d = d, at = at, fn = me(), fc = myClass() })
    changed()
    return true
end

----------------------------------------------------------------------
-- Reading the event
----------------------------------------------------------------------
function NY:NameOf(k)
    local n = self:Store().names[k]
    return (n and n.fn) or k, n and n.fc
end

-- The days this character finished: { [d] = at }, with the auto ones worked out.
function NY:DaysDone(k)
    k = k or keyOf(me())
    local s, out = self:Store(), {}
    for d, at in pairs(s.days[k] or {}) do out[d] = at end
    for d, c in ipairs(self.CHALLENGES) do
        if c.id == "res" and s.res[k] and not out[d] then out[d] = math.max(s.res[k].at, self:DayStart(d)) end
        if c.id == "toast" and not out[d] then
            local first
            for _, at in pairs(s.toasts[k] or {}) do if not first or at < first then first = at end end
            if first then out[d] = math.max(first, self:DayStart(d)) end
        end
    end
    return out
end
function NY:Entries(k) local n = 0; for _ in pairs(self:DaysDone(k)) do n = n + 1 end; return n end

-- The four header goals for this character.
function NY:Goals(k)
    k = k or keyOf(me())
    local s = self:Store()
    local toasts = 0
    for _ in pairs(s.toasts[k] or {}) do toasts = toasts + 1 end
    return { toasts = toasts, res = s.res[k] ~= nil, days = self:Entries(k), review = (GuildOS.db and GuildOS.db.newyearReviewed) and true or false }
end

-- Who toasted a midnight, newest first: { k, name, cls, at }.
function NY:ToastBoard(i)
    local out = {}
    for k, list in pairs(self:Store().toasts) do
        local at = type(list) == "table" and list[i]
        if at then local n, c = self:NameOf(k); out[#out + 1] = { k = k, name = n, cls = c, at = at } end
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    return out
end
function NY:ToastCount(i) return #self:ToastBoard(i) end
-- The first toast at or after Eastern midnight: the First Toast of 2027.
function NY:FirstToaster()
    local best, bk
    for k, list in pairs(self:Store().toasts) do
        local at = type(list) == "table" and list[1]
        if at and at >= self.MIDNIGHTS[1].at and (not best or at < best or (at == best and k < bk)) then best, bk = at, k end
    end
    return bk, best
end

function NY:Resolutions()
    local out = {}
    for k, r in pairs(self:Store().res) do
        local n, c = self:NameOf(k)
        out[#out + 1] = { k = k, name = n, cls = c, t = r.t, at = r.at }
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    return out
end
function NY:MyResolution() local r = self:Store().res[keyOf(me())]; return r and r.t end

function NY:Participants()
    local s, set = self:Store(), {}
    for k in pairs(s.toasts) do set[k] = true end
    for k in pairs(s.res) do set[k] = true end
    for k in pairs(s.days) do set[k] = true end
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n, set
end

----------------------------------------------------------------------
-- The closing raffle: 5g / 3g / 1g, one entry per challenge day done, no repeat winners, leadership can't win.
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
function NY:IsLeaderKey(k, set)
    set = set or leaderSet()
    if set[k] then return true end
    local EKO = GuildOS.EKO
    if EKO and EKO.MainOf then
        local n = self:NameOf(k)
        local ok, main = pcall(EKO.MainOf, EKO, n)
        if ok and type(main) == "string" and set[main:lower()] then return true end
    end
    return false
end

function NY:Pool()
    local _, set = self:Participants()
    local leaders = self.demo and {} or leaderSet()
    local keys = {}
    for k in pairs(set) do
        if self:Entries(k) > 0 and not self:IsLeaderKey(k, leaders) then keys[#keys + 1] = k end
    end
    table.sort(keys)
    return keys
end
function NY:Draw() return self:Store().draw end
function NY:MayDraw()
    return not self:Store().draw and self:Closed() and (self.demo ~= nil or GuildOS:IsOfficer() == true)
end
function NY:RunDraw()
    if not self:MayDraw() then return false end
    local keys = self:Pool()
    local tickets = {}
    for _, k in ipairs(keys) do for _ = 1, self:Entries(k) do tickets[#tickets + 1] = k end end
    if #tickets == 0 then return false end
    local w, wn, taken = {}, {}, {}
    for i = 1, #self.PRIZES do
        local left = {}
        for _, k in ipairs(tickets) do if not taken[k] then left[#left + 1] = k end end
        if #left == 0 then break end
        local k = left[math.random(#left)]
        taken[k] = true
        w[i] = k; wn[i] = (self:NameOf(k))
    end
    local d = { w = w, wn = wn, at = self:Now(), by = me(), n = #keys }
    if takeDraw(d) then
        publish("draw", { d = d })
        changed()
        local parts = {}
        for i, n in ipairs(wn) do parts[#parts + 1] = n .. " (" .. (self.PRIZES[i] / 100) .. "g)" end
        GuildOS:Print("|cffffd200Outlaws' New Year raffle:|r " .. table.concat(parts, ", ") .. ". Mail the gold to the winners.")
    end
    return true
end
function NY:_AutoDraw()
    if self.demo or not self:MayDraw() then return end
    GuildOS.Compat.After(20 + math.random() * 60, function() if self:MayDraw() then self:RunDraw() end end)
end

----------------------------------------------------------------------
-- 2026 in Review: built from what this client already holds
----------------------------------------------------------------------
function NY:Review()
    local t = GetTime and GetTime() or 0
    if self._review and self._reviewAt and t - self._reviewAt < 60 then return self._review end
    local r = { members = 0, joined = 0, max = 0, clears = 0, points = 0, hunters = {}, raffles = 0, rafflers = 0, toasts = 0, res = 0, me = {} }
    local EKO = GuildOS.EKO
    local roster = {}
    if EKO and EKO.Roster then local ok, ro = pcall(EKO.Roster, EKO); if ok and type(ro) == "table" then roster = ro end end
    for _, m in pairs(roster) do
        r.members = r.members + 1
        if (m.level or 0) >= 60 then r.max = r.max + 1 end
    end
    if EKO and EKO.ReadyIndex then
        local ok, idx = pcall(EKO.ReadyIndex, EKO)
        if ok and type(idx) == "table" then
            for _, at in pairs(idx.join or {}) do if date("%Y", at) == "2026" then r.joined = r.joined + 1 end end
            r.myJoin = idx.join and idx.join[me()]
        end
    end
    if EKO and EKO.AllTimeBounty and EKO.BOUNTY_ALLTIME_SEED then
        local names = {}
        for n in pairs(EKO.BOUNTY_ALLTIME_SEED) do names[n] = true end
        names[me() or ""] = true
        for n in pairs(names) do
            local ok, c, p = pcall(EKO.AllTimeBounty, EKO, n)
            if ok and c then
                r.clears = r.clears + c; r.points = r.points + (p or 0)
                if (p or 0) > 0 then r.hunters[#r.hunters + 1] = { name = n, pts = p, clears = c } end
                if n == me() then r.me.clears, r.me.points = c, p end
            end
        end
        table.sort(r.hunters, function(a, b) if a.pts ~= b.pts then return a.pts > b.pts end return a.clears > b.clears end)
    end
    local db = EKO and EKO.DB and EKO:DB()
    for n, weeks in pairs(db and db.raffleWins or {}) do
        local c = 0
        if type(weeks) == "table" then for _ in pairs(weeks) do c = c + 1 end end
        if c > 0 then r.raffles = r.raffles + c; r.rafflers = r.rafflers + 1 end
        if n == me() then r.me.raffles = c end
    end
    local mine = roster[me()]
    r.me.level = mine and mine.level or (UnitLevel and UnitLevel("player"))
    if GuildOS.Keepsakes and GuildOS.Keepsakes.Count then
        local ok, n = pcall(GuildOS.Keepsakes.Count, GuildOS.Keepsakes, me())
        if ok then r.me.keepsakes = n end
    end
    for i = 1, #self.MIDNIGHTS do r.toasts = r.toasts + self:ToastCount(i) end
    r.res = #self:Resolutions()
    self._review, self._reviewAt = r, t
    return r
end
function NY:MarkReviewed()
    if GuildOS.db and not GuildOS.db.newyearReviewed then GuildOS.db.newyearReviewed = self:Now(); changed() end
end

----------------------------------------------------------------------
-- Receiving and catching up
----------------------------------------------------------------------
function NY:Snapshot()
    local s = self:Store()
    return { y = self.YEAR, t = s.toasts, n = s.names, r = s.res, d = s.days, dr = s.draw }
end
function NY:TakeSnapshot(d)
    if type(d) ~= "table" or d.y ~= self.YEAR then return false end
    local any = false
    for k, list in pairs(type(d.t) == "table" and d.t or {}) do
        if type(list) == "table" then for i, at in pairs(list) do any = takeToast(k, i, at) or any end end
    end
    for k, r in pairs(type(d.r) == "table" and d.r or {}) do
        if type(r) == "table" then any = takeRes(k, r.t, r.at) or any end
    end
    for k, list in pairs(type(d.d) == "table" and d.d or {}) do
        if type(list) == "table" then for dd, at in pairs(list) do any = takeDay(k, dd, at) or any end end
    end
    for k, n in pairs(type(d.n) == "table" and d.n or {}) do
        if type(k) == "string" and type(n) == "table" and not self:Store().names[k] then takeName(k, n.fn, n.fc) end
    end
    if type(d.dr) == "table" and type(d.dr.by) == "string" and GuildOS:IsOfficerByName(d.dr.by) then any = takeDraw(d.dr) or any end
    return any
end

function NY:OnSync(env, sender)
    local d = env and env.data
    if type(d) ~= "table" or self.demo then return end
    local act, sk = env.act, keyOf(sender)
    local any = false
    if (act == "toast" or act == "res" or act == "day" or act == "mine") and d.k == sk then
        if d.fn or not NY:Store().names[sk] then takeName(sk, d.fn or short(sender), d.fc) end
    end
    if act == "toast" then
        if d.k == sk then any = takeToast(sk, d.i, d.at) end
    elseif act == "res" then
        if d.k == sk then any = takeRes(sk, d.t, d.at) end
    elseif act == "day" then
        if d.k == sk then any = takeDay(sk, d.d, d.at) end
    elseif act == "mine" then
        if d.k == sk then
            for i, at in pairs(type(d.t) == "table" and d.t or {}) do any = takeToast(sk, i, at) or any end
            if type(d.r) == "table" then any = takeRes(sk, d.r.t, d.r.at) or any end
            for dd, at in pairs(type(d.d) == "table" and d.d or {}) do any = takeDay(sk, dd, at) or any end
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

function NY:_AnswerPull()
    local s = self:Store()
    if not next(s.toasts) and not next(s.res) and not next(s.days) then return end
    local t = GetTime and GetTime() or 0
    if self._answeredAt and t - self._answeredAt < 120 then return end
    local asked = t
    GuildOS.Compat.After(2 + math.random() * 8, function()
        if (self._snapSeenAt or -1) >= asked then return end
        self._answeredAt = GetTime and GetTime() or 0
        publish("snap", self:Snapshot())
    end)
end
function NY:Pull() publish("pull", {}) end

function NY:PushMine()
    local s, k = self:Store(), keyOf(me())
    local t, r, d = s.toasts[k], s.res[k], s.days[k]
    if not (t and next(t)) and not r and not (d and next(d)) then return end
    publish("mine", { k = k, t = t or {}, r = r, d = d or {}, fn = me(), fc = myClass() })
end

-- Midnight in chat, and the level-up challenge.
local saidMidnight = {}
local function tick()
    if not NY:Visible() then return end
    local t = NY:Now()
    for i, m in ipairs(NY.MIDNIGHTS) do
        if not saidMidnight[i] and t >= m.at - NY.TOAST_BEFORE and t < m.at + NY.TOAST_AFTER then
            saidMidnight[i] = true
            if t < m.at then
                GuildOS:Print(string.format("|cffffd200Outlaws' New Year:|r %s midnight is in %d minutes. Raise a toast: /newyear", m.zone, math.max(1, math.ceil((m.at - t) / 60))))
            end
        end
        if not saidMidnight["h" .. i] and t >= m.at and t < m.at + 60 then
            saidMidnight["h" .. i] = true
            GuildOS:Print(string.format("|cffffd200Happy New Year, %s!|r Raise a toast in OutlawOS: /newyear", m.zone))
            if NY.OnMidnight then pcall(NY.OnMidnight, i) end
        end
    end
    if NY:Closed() then pcall(NY._AutoDraw, NY) end
end

function NY:Initialize()
    if GuildOS.SyncService then
        GuildOS.SyncService.GUILD_ONLY_DOMAINS.newyear = true
        GuildOS.SyncService:On("newyear", function(env, sender) NY:OnSync(env, sender) end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("PLAYER_LEVEL_UP")
    f:SetScript("OnEvent", function(_, ev, isLogin, isReload)
        if ev == "PLAYER_LEVEL_UP" then
            local day = NY:Day()
            for d, c in ipairs(NY.CHALLENGES) do
                if c.id == "level" and day and day >= d and not NY:DaysDone()[d] then pcall(NY.MarkDay, NY, d) end
            end
            return
        end
        if not NY:Visible() or not (isLogin or isReload) then return end
        GuildOS.Compat.After(30 + math.random() * 10, function() NY:Pull() end)
        GuildOS.Compat.After(48 + math.random() * 15, function() pcall(NY.PushMine, NY) end)
        GuildOS.Compat.After(90, function() if NY:Closed() then pcall(NY._AutoDraw, NY) end end)
    end)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(15, function() pcall(tick) end) end
end

----------------------------------------------------------------------
-- The Guild Master's preview (this client only)
----------------------------------------------------------------------
function NY:MayPreview()
    if GuildOS.TEST_BUILD then return true end
    local ok, gm = pcall(GuildOS.Compat.IsGuildLeader)
    return ok and gm and true or false
end

local DEMO_CLASSES = { "HUNTER", "ROGUE", "WARRIOR", "PRIEST", "MAGE", "WARLOCK", "HUNTER", "PALADIN", "DRUID", "PALADIN" }
local DEMO_RES = { "Hit 60 on my hunter before February.", "Clear Onyxia with the guild!", "Finally get my first mount.",
    "Max out cooking and feed the whole raid.", "Help ten new Outlaws through their first dungeon.", "Find every Location of the Week.",
    "Win a Bounty Board raffle, just once!", "Level an alt of every class.", "Get exalted with Stormwind.", "Stop dying to fall damage." }

function NY:Preview(phase)
    if not self:MayPreview() then GuildOS:Print("The Outlaws' New Year preview is for the Guild Master."); return end
    local function tabs() if GuildOS.UI and GuildOS.UI.OnFeatureToggled then pcall(GuildOS.UI.OnFeatureToggled, GuildOS.UI) end end
    if phase == "off" then
        self.demo, self.clockShift = nil, 0
        changed(); tabs(); GuildOS:Print("Outlaws' New Year preview off."); return
    end
    local real = (GetServerTime and GetServerTime()) or time()
    local at = ({ start = self.SHOW_FROM + 3600 * 20, eve = self.MIDNIGHTS[1].at - 300, midnight = self.MIDNIGHTS[1].at + 90,
        closed = self.CLOSE_AT + 3600 * 12 })[phase or ""]
    if not at then GuildOS:Print("/newyear preview start | eve | midnight | closed | off"); return end
    self.clockShift = at - real
    local d = { toasts = {}, names = {}, res = {}, days = {} }
    self.demo = d
    if GuildOS.WakeFestival then GuildOS:WakeFestival(self) end
    local LN = GuildOS.LunarNewYear
    local names = LN and LN.DEMO_NAMES or { "Genevieve Hunt", "Ryzen Moros", "Korgran Ironborne" }
    local mk = keyOf(me())
    for i, n in ipairs(names) do
        local k = n:lower()
        if k ~= mk then
            d.names[k] = { fn = n, fc = DEMO_CLASSES[i] }
            if phase ~= "start" or i <= 3 then d.res[k] = { t = DEMO_RES[i] or "Have fun!", at = self.SHOW_FROM + i * 4000 } end
            local today = self:Day(at) or self.DAYS
            d.days[k] = {}
            for dd = 1, today do if (i + dd) % 3 ~= 0 then d.days[k][dd] = self:DayStart(dd) + 3600 end end
            if phase == "midnight" or phase == "closed" then
                d.toasts[k] = { [1] = self.MIDNIGHTS[1].at - 200 + i * 23 }
                if phase == "closed" and i % 2 == 0 then d.toasts[k][2] = self.MIDNIGHTS[2].at + i * 11 end
            end
        end
    end
    if phase == "closed" then
        d.draw = { w = { names[2]:lower(), names[5]:lower(), names[7]:lower() }, wn = { names[2], names[5], names[7] },
            at = self.CLOSE_AT + 1800, by = "Korgran Ironborne", n = #names }
    end
    changed(); tabs()
    if GuildOS.Festivals then GuildOS.Compat.After(0.1, function() GuildOS.Festivals:Open("newyear") end) end
    GuildOS:Print("Outlaws' New Year preview: " .. phase .. ". Nothing is sent to the guild. /newyear preview off to stop.")
end

SLASH_OUTLAWOSNEWYEAR1 = "/newyear"
SLASH_OUTLAWOSNEWYEAR2 = "/ny"
SlashCmdList.OUTLAWOSNEWYEAR = function(msg)
    local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "preview" then NY:Preview((arg or ""):lower())
    elseif cmd == "pull" then NY:Pull(); GuildOS:Print("Asked the guild for the New Year's event.")
    elseif cmd == "toast" then local ok, why = NY:Toast(); GuildOS:Print(ok and ("Cheers! You toasted " .. NY.MIDNIGHTS[why].zone .. " midnight.") or why)
    elseif cmd == "draw" then if not NY:RunDraw() then GuildOS:Print("The raffle can be drawn by an officer after Jan 3, once.") end
    elseif not NY:Visible() then
        GuildOS:Print("Outlaws' New Year runs Dec 27 to Jan 3." .. (NY:MayPreview() and " /newyear preview start | eve | midnight | closed" or ""))
    elseif GuildOS.Festivals then GuildOS.Festivals:Open("newyear") end
end
