----------------------------------------------------------------------
-- OutlawOS - Love Is in the Air: Secret Admirer valentines (Feb 1 to Feb 14, 2027)
--
-- Send an anonymous valentine to guildmates (one each, up to 10) from Feb 1 to the end of Feb 13. Every card
-- waits sealed: its receiver sees only how many admirers they have. On Sunday Feb 14 (REVEAL_AT) everyone
-- opens theirs, and each card shows its note and, at last, who sent it. Sending one earns the Love Is in the
-- Air Locket keepsake.
--
-- Like the Winter Veil seal, the secret is kept on screen, not against someone reading the addon's files.
-- Wire: SyncService domain "love", guild only. Every act is about its sender: "card" (a valentine they sent),
-- "open" (one they opened), "pull" and "snap" (one client answers with the whole event), "mine" (at login each
-- client sends again its own cards and opens, so a card sent while nobody else was online still gets out).
----------------------------------------------------------------------
local LV = {}
GuildOS.LoveIsInTheAir = LV

LV.YEAR       = 2027
-- All on the server's clock (Central, UTC-6): midnight server time is 1 AM Eastern.
LV.SHOW_FROM  = 1801461600   -- Mon Feb 1 2027 00:00 server: the tab appears, valentines can be sent
LV.REVEAL_AT  = 1802584800   -- Sun Feb 14 00:00 server: sending closes, every card opens, the admirers are named
LV.SHOW_UNTIL = 1802671200   -- Mon Feb 15 00:00 server: the tab goes (the keepsake stays)
LV.MAX_SENT   = 10
LV.NOTE_MAX   = 100

LV.DESIGNS = { "rose", "heart", "candy", "arrow", "letter", "chocolate", "lock", "hearts", "moon", "bouquet" }
LV.DESIGN_NAME = { rose = "Red Rose", heart = "Red Heart", candy = "Candy Hearts", arrow = "Cupid's Arrow", letter = "Love Letter",
    chocolate = "Chocolates", lock = "Heart Lock", hearts = "Three Hearts", moon = "Moonlit", bouquet = "Bouquet" }
-- the eight on the card picker (Heart Lock and Three Hearts still open on older valentines)
LV.PICK = { "rose", "bouquet", "chocolate", "candy", "letter", "moon", "arrow", "heart" }
local DESIGN_SET = {}
for _, d in ipairs(LV.DESIGNS) do DESIGN_SET[d] = true end
LV.DESIGN_SET = DESIGN_SET

local listeners = {}
function LV:Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    if GuildOS.Keepsakes and GuildOS.Keepsakes.Forget then pcall(GuildOS.Keepsakes.Forget, GuildOS.Keepsakes) end
    for _, fn in ipairs(listeners) do pcall(fn) end
end

LV.clockShift = 0
function LV:Now() return ((GetServerTime and GetServerTime()) or time()) + (self.clockShift or 0) end

local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^-]+)") or n
end
local function keyOf(n) local s = short(n); return s and s:lower() or nil end
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) end
LV.Me = me
local function clip(s, n)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[|%c]", "")
    if s == "" then return nil end
    return s:sub(1, n)
end
local function num(v) v = tonumber(v); if v and v == v and v ~= math.huge and v ~= -math.huge then return v end end
local function okTime(at) return at and at > 1700000000 and at <= LV:Now() + 86400 end

-- Shared text check (same rules as Lunar New Year's notes).
local function cleanText(raw, max)
    local LN = GuildOS.LunarNewYear
    if LN and LN.CleanText then return LN.CleanText(raw, max) end
    if type(raw) ~= "string" then return false, "That text cannot be sent." end
    return true, raw:sub(1, max)
end

function LV:Store()
    if self.demo then return self.demo end
    local db = GuildOS.db
    if not db then return { cards = {}, opens = {} } end
    db.love = db.love or {}
    local s = db.love[self.YEAR]
    if not s then s = {}; db.love[self.YEAR] = s end
    s.cards, s.opens = s.cards or {}, s.opens or {}
    return s
end

function LV:Visible()
    local t = self:Now()
    return self.demo ~= nil or (t >= self.SHOW_FROM and t < self.SHOW_UNTIL)
end
function LV:Revealed() return self:Now() >= self.REVEAL_AT end
function LV:CanSend() local t = self:Now(); return t >= self.SHOW_FROM and t < self.REVEAL_AT end

----------------------------------------------------------------------
-- Merges (each about its sender)
----------------------------------------------------------------------
local function takeCard(from, to, c)
    if type(from) ~= "string" or type(to) ~= "string" or type(c) ~= "table" or from == to then return false end
    if #from > 48 or #to > 48 then return false end
    local at = num(c.at)
    if not okTime(at) or at >= LV.REVEAL_AT or not DESIGN_SET[c.d] then return false end
    local ok, note = cleanText(c.n, LV.NOTE_MAX)
    if not ok then return false end
    local s = LV:Store()
    s.cards[from] = s.cards[from] or {}
    local mine = s.cards[from]
    if mine[to] then return false end
    local n = 0
    for _ in pairs(mine) do n = n + 1 end
    if n >= LV.MAX_SENT then return false end
    mine[to] = { d = c.d, n = note, at = at, fn = clip(c.fn, 48), tn = clip(c.tn, 48), fc = clip(c.fc, 16) }
    return true
end
local function takeOpen(recv, from, at)
    if type(recv) ~= "string" or type(from) ~= "string" then return false end
    at = num(at)
    if not okTime(at) then return false end
    local s = LV:Store()
    s.opens[recv] = s.opens[recv] or {}
    if s.opens[recv][from] then return false end
    s.opens[recv][from] = at
    return true
end

local function publish(act, data)
    if LV.demo or not GuildOS.SyncService then return end
    -- a player's own action goes by the fast lane; the catch-up traffic (pull, snap) waits its turn
    GuildOS.SyncService:Publish("love", act, data, { priority = "NORMAL", now = act ~= "snap" and act ~= "pull" })
end

----------------------------------------------------------------------
-- Sending and opening
----------------------------------------------------------------------
function LV:Sent() return self:Store().cards[keyOf(me())] or {} end
function LV:SentCount() local n = 0; for _ in pairs(self:Sent()) do n = n + 1 end; return n end

function LV:SendCard(to, design, note)
    if not self:CanSend() then return false, self:Revealed() and "Valentines closed at midnight. Happy Valentine's Day!" or "Valentines open Feb 1." end
    local LN = GuildOS.LunarNewYear
    local name, cls
    if self.demo then
        local k = keyOf(to)
        for _, n in ipairs(LN and LN.DEMO_NAMES or {}) do
            if n:lower() == k or (n:match("^(%S+)") or ""):lower() == k then name, cls = n, "MAGE" end
        end
    elseif LN and LN.Guildmate then
        name, cls = LN:Guildmate(to)
    end
    if not name then return false, "That name isn't in the guild." end
    local from, tk = keyOf(me()), keyOf(name)
    if tk == from then return false, "Self-love is great, but send this one to someone else." end
    if not DESIGN_SET[design] then return false, "Pick a card." end
    local ok, text = cleanText(note, self.NOTE_MAX)
    if not ok then return false, text end
    if self:Sent()[tk] then return false, "You already sent " .. name .. " a valentine." end
    if self:SentCount() >= self.MAX_SENT then return false, "You've sent all " .. self.MAX_SENT .. " valentines." end
    local c = { d = design, n = text, at = self:Now(), fn = me(), tn = name, fc = select(2, UnitClass("player")) }
    if not takeCard(from, tk, c) then return false, "That valentine couldn't be sent." end
    publish("card", { k = from, to = tk, c = c })
    changed()
    return true, name
end

-- Cards for this character: { from, name, cls, d, n, at, opened }. Before the reveal, name and note are hidden
-- (nil); only the count and the designs show.
function LV:Inbox(k)
    k = k or keyOf(me())
    local s, out = self:Store(), {}
    local opens = s.opens[k] or {}
    local revealed = self:Revealed()
    for from, list in pairs(s.cards) do
        local c = type(list) == "table" and list[k]
        if c then
            out[#out + 1] = { from = from, d = c.d, at = c.at, opened = opens[from],
                name = revealed and (c.fn or from) or nil, cls = revealed and c.fc or nil, n = revealed and c.n or nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.opened ~= nil) ~= (b.opened ~= nil) then return a.opened == nil end
        return (a.at or 0) < (b.at or 0)
    end)
    return out
end
function LV:AdmirerCount() return #self:Inbox() end
function LV:SealedCount() local n = 0; for _, c in ipairs(self:Inbox()) do if not c.opened then n = n + 1 end end; return n end

function LV:OpenCard(from)
    if not self:Revealed() then return nil end
    local k = keyOf(me())
    local c = self:Store().cards[from] and self:Store().cards[from][k]
    if not c then return nil end
    local at = self:Now()
    if takeOpen(k, from, at) then publish("open", { k = k, from = from, at = at }) end
    changed()
    return c
end
function LV:OpenAll()
    local n = 0
    for _, c in ipairs(self:Inbox()) do if not c.opened and self:OpenCard(c.from) then n = n + 1 end end
    return n
end

-- How many valentines the whole guild sent.
function LV:GuildTotal()
    local n = 0
    for _, list in pairs(self:Store().cards) do for _ in pairs(list) do n = n + 1 end end
    return n
end

-- The time this character (key) first sent a valentine, for the Locket.
function LV:FirstSent(k)
    local first
    for _, c in pairs(self:Store().cards[k] or {}) do if not first or c.at < first then first = c.at end end
    return first
end

----------------------------------------------------------------------
-- Receiving and catching up
----------------------------------------------------------------------
function LV:Snapshot() local s = self:Store(); return { y = self.YEAR, cards = s.cards, op = s.opens } end
function LV:TakeSnapshot(d)
    if type(d) ~= "table" or d.y ~= self.YEAR then return false end
    local any = false
    for from, list in pairs(type(d.cards) == "table" and d.cards or {}) do
        if type(list) == "table" then for to, c in pairs(list) do any = takeCard(from, to, c) or any end end
    end
    for recv, list in pairs(type(d.op) == "table" and d.op or {}) do
        if type(list) == "table" then for from, at in pairs(list) do any = takeOpen(recv, from, at) or any end end
    end
    return any
end

function LV:OnSync(env, sender)
    local d = env and env.data
    if type(d) ~= "table" or self.demo then return end
    local act, sk = env.act, keyOf(sender)
    local any = false
    if act == "card" then
        if d.k == sk then any = takeCard(d.k, d.to, d.c) end
    elseif act == "open" then
        if d.k == sk then any = takeOpen(d.k, d.from, d.at) end
    elseif act == "mine" then
        if d.k == sk then
            for to, c in pairs(type(d.cards) == "table" and d.cards or {}) do any = takeCard(sk, to, c) or any end
            for from, at in pairs(type(d.opens) == "table" and d.opens or {}) do any = takeOpen(sk, from, at) or any end
        end
    elseif act == "pull" then
        self:_AnswerPull()
    elseif act == "snap" then
        self._snapSeenAt = GetTime and GetTime() or 0
        any = self:TakeSnapshot(d)
    end
    if any then changed() end
end

function LV:_AnswerPull()
    if not next(self:Store().cards) then return end
    local t = GetTime and GetTime() or 0
    if self._answeredAt and t - self._answeredAt < 120 then return end
    local asked = t
    GuildOS.Compat.After(2 + math.random() * 8, function()
        if (self._snapSeenAt or -1) >= asked then return end
        self._answeredAt = GetTime and GetTime() or 0
        publish("snap", self:Snapshot())
    end)
end
function LV:Pull() publish("pull", {}) end

-- This character's own cards and opens, sent again: what it sent while alone online reaches the guild.
function LV:PushMine()
    local s, k = self:Store(), keyOf(me())
    local cards, opens = s.cards[k], s.opens[k]
    if not (cards and next(cards)) and not (opens and next(opens)) then return end
    publish("mine", { k = k, cards = cards or {}, opens = opens or {} })
end

function LV:Initialize()
    if GuildOS.SyncService then
        GuildOS.SyncService.GUILD_ONLY_DOMAINS.love = true
        GuildOS.SyncService:On("love", function(env, sender) LV:OnSync(env, sender) end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", function(_, _, isLogin, isReload)
        if not LV:Visible() or not (isLogin or isReload) then return end
        GuildOS.Compat.After(28 + math.random() * 10, function() LV:Pull() end)
        GuildOS.Compat.After(45 + math.random() * 15, function() pcall(LV.PushMine, LV) end)
        GuildOS.Compat.After(50, function()
            local n = LV:AdmirerCount()
            if n == 0 then return end
            if LV:Revealed() then
                local s = LV:SealedCount()
                if s > 0 then GuildOS:CatchUp(string.format("|cffff6699Happy Valentine's Day!|r %d valentine%s to open (/valentine)", s, s == 1 and "" or "s")) end
            else
                GuildOS:CatchUp(string.format("|cffff6699Love Is in the Air:|r %d secret admirer%s, cards open Sunday, Feb 14", n, n == 1 and "" or "s"))
            end
        end)
    end)
end

----------------------------------------------------------------------
-- The Guild Master's preview (this client only)
----------------------------------------------------------------------
function LV:MayPreview()
    if GuildOS.TEST_BUILD then return true end
    local ok, gm = pcall(GuildOS.Compat.IsGuildLeader)
    return ok and gm and true or false
end

function LV:Preview(phase)
    if not self:MayPreview() then GuildOS:Print("The Love Is in the Air preview is for the Guild Master."); return end
    local function tabs() if GuildOS.UI and GuildOS.UI.OnFeatureToggled then pcall(GuildOS.UI.OnFeatureToggled, GuildOS.UI) end end
    if phase == "off" then
        self.demo, self.clockShift = nil, 0
        changed(); tabs(); GuildOS:Print("Love Is in the Air preview off."); return
    end
    local real = (GetServerTime and GetServerTime()) or time()
    local at = ({ send = self.SHOW_FROM + 86400 * 5 + 3600 * 20, reveal = self.REVEAL_AT + 3600 * 19 })[phase or ""]
    if not at then GuildOS:Print("/valentine preview send | reveal | off"); return end
    self.clockShift = at - real
    local mk = keyOf(me())
    local d = { cards = {}, opens = {} }
    self.demo = d
    if GuildOS.WakeFestival then GuildOS:WakeFestival(self) end
    local LN = GuildOS.LunarNewYear
    local names = LN and LN.DEMO_NAMES or { "Genevieve Hunt", "Ryzen Moros", "Korgran Ironborne" }
    local notes = { "You make every dungeon run better. Happy Valentine's!", "Roses are red, my gear is blue, the guild's more fun because of you.",
        "Thanks for always having my back in raids.", "Your jokes in guild chat make my night." }
    for i = 1, 4 do
        local n = names[i]
        if n and n:lower() ~= mk then
            d.cards[n:lower()] = { [mk] = { d = self.DESIGNS[(i % 3) + 1], n = notes[i], at = self.SHOW_FROM + 86400 * i, fn = n, fc = ({ "MAGE", "DRUID", "WARRIOR", "PRIEST" })[i] } }
        end
    end
    changed(); tabs()
    if GuildOS.Festivals then GuildOS.Compat.After(0.1, function() GuildOS.Festivals:Open("love") end) end
    GuildOS:Print("Love Is in the Air preview: " .. phase .. ". Nothing is sent to the guild. /valentine preview off to stop.")
end

-- Not /love: that is the game's own emote, and an addon command by the same name takes it over.
SLASH_OUTLAWOSLOVE1 = "/valentine"
SLASH_OUTLAWOSLOVE2 = "/loveair"
SlashCmdList.OUTLAWOSLOVE = function(msg)
    local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "preview" then LV:Preview((arg or ""):lower())
    elseif cmd == "pull" then LV:Pull(); GuildOS:Print("Asked the guild for the valentines.")
    elseif not LV:Visible() then
        GuildOS:Print("Love Is in the Air runs Feb 1 to Feb 14." .. (LV:MayPreview() and " /valentine preview send | reveal" or ""))
    elseif GuildOS.Festivals then GuildOS.Festivals:Open("love") end
end
