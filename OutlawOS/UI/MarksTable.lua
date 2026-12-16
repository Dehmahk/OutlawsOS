-- UI/MarksTable.lua: tavern tables. Right-click a guildmate > "OutlawOS: Sit down at a table" (or "Invite to my table" when you
-- already host one), while everyone is resting (inn or city). Up to 4 sit at a table. They vote on a game and a stake:
--   Dice (2): a d100 each, higher wins.            Coin flip (2): one of you calls Skull or Chest.
--   Blades and Cloaks (2): dagger, cloak, lockpick. Hidden Number (2-4): closest guess to a hidden 1-100 wins.
--   High Roll (3-4): a d100 each, highest takes the pot.
-- Nobody can choose the outcome: every player commits to a secret first (hash), then all reveal, and the dice, the
-- coin and the hidden number come from everyone's secrets together. A loser's own client writes one "gamble" entry
-- (Modules/Marks.lua) paying the winner, capped at M.GAMBLE.lossWeek lost per Marks week. The host relays messages.
local GuildOS = _G.GuildOS
if not GuildOS then return end
local T = {}
GuildOS.MarksTable = T

local PREFIX = "OOSTBL"
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local IVORY, GOLD, SOFT = { 0.93, 0.90, 0.83 }, { 0.98, 0.80, 0.42 }, { 0.70, 0.66, 0.58 }
local IDLE_SEC, MAXSEATS = 180, 4

-- min players, max players, button label
T.GAMES = {
    dice     = { 2, 2, "Dice" },
    coin     = { 2, 2, "Coin flip" },
    rps      = { 2, 2, "Blades" },
    guess    = { 2, 4, "Number" },
    highroll = { 3, 4, "High Roll" },
    wolf     = { 3, 4, "Lone Wolf" },
    team     = { 4, 4, "Team Dice" },
}
T.ORDER = { "dice", "coin", "rps", "guess", "highroll", "wolf", "team" }
-- Team Dice: seats 1 and 3 are Team A, seats 2 and 4 are Team B. Each loser pays the opposite seat on the winning team.
local function teamOf(i) return (i % 2 == 1) and "A" or "B" end
local function teamPayee(i) local idx = math.ceil(i / 2); return (i % 2 == 1) and (2 * idx) or (2 * idx - 1) end
local function isWin(r, i) if r.winners then return r.winners[i] and true or false end return r.winner == i end
-- Winnings and losses at this table so far, per player name.
local function addNet(s, r)
    s.net = s.net or {}
    if not r.winner then return end
    local n, st = #s.players, s.myStake
    for i = 1, n do
        local d
        if isWin(r, i) then d = (s.myGame == "team") and st or st * (n - 1) else d = -st end
        s.net[s.players[i]] = (s.net[s.players[i]] or 0) + d
    end
end
local function netText(s, name)
    local v = s.net and s.net[name]
    if v == nil then return "" end
    if v == 0 then return "even" end
    return (v > 0 and "+" or "") .. v
end
local function isBox(g) return g == "guess" or g == "wolf" end
local function isCup(g) return g == "dice" or g == "highroll" or g == "team" end
T.RPS = { "Dagger", "Cloak", "Lockpick" }      -- 1 beats 2, 2 beats 3, 3 beats 1
T.SIDES = { "Skull", "Chest" }

local function MK() return GuildOS.Marks end
-- WoW: Forever names carry a surname ("Celestria Astralis"); a sender can arrive as "Celestria-Astralis" or with a realm after
-- it, and UnitName gives only "Celestria". Everything here is keyed by the whole "First Surname"; elsewhere a hyphen is a realm.
local function surnames() return GuildOS.Client and GuildOS.Client.has and GuildOS.Client.has.surnames end
local function short(n)
    if type(n) ~= "string" then return nil end
    if surnames() then
        local first, sur = n:match("^([^%s%-]+)[%s%-]([^%s%-]+)")
        if first then return first .. " " .. sur end
    end
    return n:match("^([^-]+)") or n
end
-- A unit's whole name: UnitFullName returns the first name and the surname on Forever, the realm elsewhere.
local function unitWhole(u)
    if not (UnitName and u) then return nil end
    if surnames() and UnitFullName then
        local first, sur = UnitFullName(u)
        if type(first) == "string" and type(sur) == "string" and sur ~= "" then return first .. " " .. sur end
    end
    return (UnitName(u))
end
-- The name an addon whisper takes: the spelling the guild whisper test kept, else the hyphen Forever's whispers want.
local function whisperTo(n)
    if not surnames() then return n end
    local G = GuildOS.ChehulGossip
    if G and G.CanWhisper and G.WhisperName and G:CanWhisper() then return G:WhisperName(n) end
    return (n:gsub(" ", "-"))
end
local function say(m) if GuildOS.Print then GuildOS:Print(m) end end
local function myName() return short(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player")) end
local function tnow() return (GetServerTime and GetServerTime()) or time() end
local function snd(n) local M = GuildOS.Marks; if M and M.Snd then M:Snd(n) end end
local function once(s, k, n) s.snd = s.snd or {}; if not s.snd[k] then s.snd[k] = true; snd(n) end end
local function resting() if T and T.s and T.s.practice then return true end return IsResting and IsResting() and true or false end

----------------------------------------------------------------------
-- The rules, pure so they can be tested
----------------------------------------------------------------------
-- A hash small enough that every product stays exact in a Lua number (all under 2^53), squared a few times so that
-- near-identical inputs give unrelated outputs.
local HP = 67108859   -- a prime just under 2^26
function T.Hash(str)
    local h = 5381
    for i = 1, #str do h = (h * 33 + str:byte(i)) % HP end
    for r = 1, 4 do h = (h * h + 12345 + r) % HP end
    return h
end
function T.CommitOf(g, n, salt) return tostring(T.Hash(tostring(g) .. ":" .. tostring(n) .. ":" .. tostring(salt))) end

-- vals[i] = { g = the player's choice (0 when the game has none), n = their secret number }, in seat order.
-- chooser: the seat calling Skull or Chest (coin). Returns { winner = seat or nil (a draw), rolls = {...}, face =, target =, rounds = }.
function T.Result(game, vals, chooser)
    local seed, n = 0, #vals
    for i = 1, n do seed = (seed + vals[i].n) % 2147483647 end
    if game == "coin" then
        local face = (T.Hash(seed .. "C") % 2 == 0) and 1 or 2
        local c = chooser or 1
        return { face = face, winner = (vals[c].g == face) and c or (3 - c) }
    elseif game == "rps" then
        local a, b = vals[1].g, vals[2].g
        local r = { rolls = { a, b } }
        if a == b then return r end
        r.winner = ((a % 3) + 1 == b) and 1 or 2
        return r
    elseif game == "guess" then
        local target = T.Hash(seed .. "G") % 100 + 1
        local best, who, tie = 1000, nil, false
        local r = { target = target, rolls = {} }
        for i = 1, n do
            r.rolls[i] = vals[i].g
            local d = math.abs(vals[i].g - target)
            if d < best then best, who, tie = d, i, false elseif d == best then tie = true end
        end
        if not tie then r.winner = who end
        return r
    end
    if game == "wolf" then
        local r, cnt, best = { rolls = {} }, {}, nil
        for i = 1, n do r.rolls[i] = vals[i].g; cnt[vals[i].g] = (cnt[vals[i].g] or 0) + 1 end
        for i = 1, n do if cnt[r.rolls[i]] == 1 and (not best or r.rolls[i] < r.rolls[best]) then best = i end end
        r.winner = best
        return r
    elseif game == "team" then
        local r
        for round = 1, 5 do
            r = { rolls = {}, rounds = round, sums = { 0, 0 } }
            for i = 1, n do
                local v = T.Hash(seed .. "R" .. i .. "." .. round) % 100 + 1
                r.rolls[i] = v
                local k = (i % 2 == 1) and 1 or 2
                r.sums[k] = r.sums[k] + v
            end
            if r.sums[1] ~= r.sums[2] then
                local k = r.sums[1] > r.sums[2] and 1 or 2
                r.winners = (k == 1) and { [1] = true, [3] = true } or { [2] = true, [4] = true }
                r.winner = k
                return r
            end
        end
        return r
    end
    -- dice and high roll: everyone rolls d100; the top roll wins; a tie for the top rolls again (5 times), then it is a draw
    local r
    for round = 1, 5 do
        r = { rolls = {}, rounds = round }
        local top, who, tie = 0, nil, false
        for i = 1, n do
            local v = T.Hash(seed .. "R" .. i .. "." .. round) % 100 + 1
            r.rolls[i] = v
            if v > top then top, who, tie = v, i, false elseif v == top then tie = true end
        end
        if not tie then r.winner = who; return r end
    end
    return r
end

local function validG(game, g, seat, chooser)
    if game == "rps" then return g >= 1 and g <= 3 end
    if game == "guess" then return g >= 1 and g <= 100 end
    if game == "wolf" then return g >= 1 and g <= 10 end
    if game == "coin" then if seat == chooser then return g == 1 or g == 2 end return g == 0 end
    return g == 0
end

----------------------------------------------------------------------
-- The table state. T.s = { id, host, players = { names, host first }, me (my seat), phase, ... }
-- phases: wait (host, nobody seated yet), invited (guest, not yet accepted), lobby (voting), choose, play, anim, done
----------------------------------------------------------------------
local function seatOf(s, name)
    for i, n in ipairs(s.players) do if n == name then return i end end
end

local botReact
local function raw(to, msg)
    local ps = T.s and T.s.practice
    if ps then
        if ps[to] then
            local function go() if T.s and T.s.practice == ps then botReact(to, msg) end end
            if C_Timer and C_Timer.After then C_Timer.After(0.25, go) else go() end
        end
        return
    end
    local C = GuildOS.Compat
    if C and C.SendAddonMessage and to then
        local target = whisperTo(to)
        if GuildOS.NoteWhisper then pcall(GuildOS.NoteWhisper, GuildOS, target) end   -- a guildmate gone answers "No player named": hidden
        pcall(C.SendAddonMessage, PREFIX, msg, "WHISPER", target, "ALERT")
    end
end
-- Tell everyone else at the table (host: every guest. Guest: the host, who relays).
local function tell(s, msg)
    if s.host then for i = 2, #s.players do raw(s.players[i], msg) end
    else raw(s.players[1], msg) end
end

function T:Close(tellOthers)
    local s = self.s
    if s and tellOthers then
        if s.host then for i = 2, #s.players do raw(s.players[i], "N|" .. s.id .. "|" .. s.players[1]) end
        else raw(s.players[1], "N|" .. s.id .. "|" .. (s.myName or "")) end
    end
    self.s = nil
    if self.frame then self.frame:Hide(); self.frame:SetScript("OnUpdate", nil) end
end

local function stakeLimit()
    local M = MK()
    if T.s and T.s.practice then return 100 end
    if not M then return 0 end
    return math.min(M:Balance(myName()), M:GambleLeft())
end
local function newId() return string.format("%x%x", tnow() % 0xffffff, math.random(0, 0xffff)) end

local function broadcastRoster(s)
    local list = table.concat(s.players, ",")
    for i = 2, #s.players do raw(s.players[i], "T|" .. s.id .. "|" .. s.players[1] .. "|" .. s.round .. "|" .. list) end
end

local function resetRound(s)
    s.votes = {}
    s.myG, s.myN, s.mySalt, s.committed, s.revealed, s.result = nil, nil, nil, nil, nil, nil
    s.t, s.tick, s.line = nil, nil, nil
    s.snd, s.wantAgain, s.pendingBack, s.td, s.note = nil, nil, nil, nil, nil
end

-- Someone joined or left: back to voting for everybody.
local function rosterChanged(s)
    s.round = 1; s.phase = "lobby"; resetRound(s); s.com, s.rev = {}, {}
    s.chooser = 2
    if s.host then broadcastRoster(s) end
end

-- Ask someone to sit down (opens my table if I have none, or adds them to the one I host).
-- A name as typed or as a menu gave it ("Celestria") to the full name the whisper needs ("Celestria Astralis"): a group
-- member or the target first, then the guild roster. Names here can hold a space, and a whisper to half of one goes
-- nowhere ("No player named 'Celestria' is currently playing"). An exact name, or none that fits, comes back as given.
local function fullName(name)
    local low = name:lower()
    local function fits(n)
        if type(n) ~= "string" then return nil end
        local sn = short(n); local l = sn:lower()
        if l == low then return sn, true end
        if l:sub(1, #low + 1) == low .. " " then return sn, false end
    end
    local units = { "target", "party1", "party2", "party3", "party4" }
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
    for _, u in ipairs(units) do
        if UnitExists and UnitExists(u) and UnitIsPlayer and UnitIsPlayer(u) then
            local sn, exact = fits(unitWhole(u))
            if sn then return sn end
        end
    end
    local found, count = nil, 0
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local sn, exact = fits((GetGuildRosterInfo(i)))
        if exact then return sn end
        if sn then found, count = sn, count + 1 end
    end
    return count == 1 and found or name
end

-- The name helpers, for the debug line and the tests.
T.Names = { short = short, unitWhole = unitWhole, whisperTo = whisperTo, fullName = fullName, surnames = surnames }
-- /table debug <name>: what the table would do with a name, so a failed invite can be reported with real values.
function T:Debug(name)
    name = (name and name ~= "") and name or (UnitExists and UnitExists("target") and (unitWhole("target") or UnitName("target"))) or ""
    local P = function(m) GuildOS:Print("|cffffd070Table debug:|r " .. m) end
    P("my name: " .. tostring(myName()) .. "   surnames client: " .. tostring(surnames() and true or false))
    if name == "" then P("type /table debug <name> or target a guildmate") return end
    local full = fullName(name)
    local G = GuildOS.ChehulGossip
    local mode = G and G.CanWhisper and G:CanWhisper()
    P("typed: " .. name .. "   full name: " .. tostring(full) .. "   short: " .. tostring(short(full)))
    P("whisper spelling test: " .. tostring(mode) .. "   whisper target: " .. tostring(whisperTo(full)))
    local M = MK()
    P("guild member: " .. tostring(M and M:Fam(full) and true or false) .. "   has the table: unknown until they answer")
end

function T:Invite(name)
    local M = MK()
    if not M then return end
    name = fullName(short(name) or "")
    local s = self.s
    if s and not (s.host and (s.phase == "lobby" or s.phase == "wait")) then say("You already have a table open. Close it, or wait until the game is over."); return end
    if not resting() then say("Tables are for inns and cities. Rest in an inn or a capital city and try again."); return end
    local f, mine = M:Fam(name), M:MyFam()
    if not f or f == mine then say("You can only sit down with another guildmate, not your own characters."); return end
    if s then
        if #s.players >= MAXSEATS then say("The table is full (" .. MAXSEATS .. " seats)."); return end
        if seatOf(s, name) then say(name .. " is already at your table."); return end
        for _, n in ipairs(s.players) do if M:Fam(n) == f then say(name .. " is on the same account as someone already seated."); return end end
    else
        if M:GambleLeft() < M.GAMBLE.stakes[1] then say("You have reached this week's table loss limit (" .. M.GAMBLE.lossWeek .. " Marks). It resets with the Marks week."); return end
        if stakeLimit() < M.GAMBLE.stakes[1] then say("You need at least " .. M.GAMBLE.stakes[1] .. " Marks to sit at a table."); return end
        self.s = { id = newId(), host = true, players = { myName() }, myName = myName(), phase = "wait", at = tnow(), round = 1, chooser = 2, votes = {}, com = {}, rev = {} }
        s = self.s
    end
    s.at = tnow()
    raw(name, "I|" .. s.id .. "|" .. s.players[1])
    s.invited = s.invited or {}; s.invited[name] = tnow()
    self:Show()
end

function T:Accept()
    local s = self.s
    if s and s.phase == "invited" then
        if not resting() then say("You need to be in an inn or city."); return end
        s.phase = "lobby"; s.at = tnow()
        raw(s.players[1], "A|" .. s.id .. "|" .. s.myName)
        self:Paint()
    end
end

local function allVotesMatch(s)
    local g, st
    for i, n in ipairs(s.players) do
        local v = s.votes[n]
        if not (v and v.g and v.st) then return nil end
        if i == 1 then g, st = v.g, v.st elseif v.g ~= g or v.st ~= st then return nil end
    end
    return g, st
end

function T:Vote(game, stake)
    local s, M = self.s, MK()
    if not (s and s.phase == "lobby") then return end
    if not resting() then say("You are not in an inn or city any more."); return end
    if stake and stake > stakeLimit() then
        say(stake > M:GambleLeft() and ("That is over what you can lose this week (" .. M:GambleLeft() .. " left).") or "You do not have that many Marks.")
        return
    end
    local v = s.votes[s.myName] or {}
    v.g = game or v.g; v.st = stake or v.st
    s.votes[s.myName] = v; s.at = tnow()
    if v.g and v.st then tell(s, "V|" .. s.id .. "|" .. s.myName .. "|" .. v.g .. "|" .. v.st) end
    self:Check()
end

local function needsChoice(s)
    return s.myGame == "rps" or isBox(s.myGame) or (s.myGame == "coin" and s.chooser == s.me)
end

-- Everyone's votes match and the game fits the number of players: start the round.
function T:Check()
    local s = self.s
    if s and s.phase == "lobby" then
        local g, st = allVotesMatch(s)
        if g then
            local def = T.GAMES[g]
            local n = #s.players
            if def and n >= def[1] and n <= def[2] then
                s.myGame, s.myStake, s.me = g, st, seatOf(s, s.myName)
                s.myN, s.mySalt = math.random(1, 2147483000), math.random(1, 2147483000)
                if needsChoice(s) then s.phase = "choose"
                else s.myG = 0; s.phase = "play"; self:Commit() end
            end
        end
    end
    self:MaybeReveal()
    self:Paint()
end

function T:Choose(g)
    local s = self.s
    if not (s and s.phase == "choose") then return end
    g = tonumber(g)
    if not g or not validG(s.myGame, g, s.me, s.chooser) then say("That is not a valid choice."); return end
    s.myG = g; s.phase = "play"; s.at = tnow()
    self:Commit()
    self:Paint()
end

function T:Commit()
    local s = self.s
    local rid = s.id .. "r" .. s.round
    s.committed = T.CommitOf(s.myG, s.myN, s.mySalt)
    s.com[rid] = s.com[rid] or {}; s.com[rid][s.myName] = s.committed
    tell(s, "C|" .. rid .. "|" .. s.myName .. "|" .. s.committed)
end

function T:MaybeReveal()
    local s = self.s
    if not (s and s.phase == "play" and s.committed) then return end
    local rid = s.id .. "r" .. s.round
    local com, rev = s.com[rid] or {}, s.rev[rid] or {}
    local n = #s.players
    local c = 0
    for _, nm in ipairs(s.players) do if com[nm] then c = c + 1 end end
    if c == n and not s.revealed then
        s.revealed = true
        rev[s.myName] = { g = s.myG, n = s.myN, salt = s.mySalt }; s.rev[rid] = rev
        tell(s, "R|" .. rid .. "|" .. s.myName .. "|" .. s.myG .. "|" .. s.myN .. "|" .. s.mySalt)
    end
    local r = 0
    for _, nm in ipairs(s.players) do if rev[nm] then r = r + 1 end end
    if s.revealed and r == n and not s.result then
        local vals = {}
        for i, nm in ipairs(s.players) do
            local v = rev[nm]
            if T.CommitOf(v.g, v.n, v.salt) ~= com[nm] or not validG(s.myGame, v.g, i, s.chooser) then
                say(nm .. "'s roll did not check out. The game was cancelled."); self:Close(true); return
            end
            vals[i] = v
        end
        s.result = T.Result(s.myGame, vals, s.chooser)
        s.vals = vals
        s.phase = "anim"; s.t = 0
        self:Paint()
    end
end

-- The animation is over: say who won, and if I lost, pay.
function T:Finish()
    local s, M = self.s, MK()
    if not (s and s.result and s.phase == "anim") then return end
    s.phase = "done"
    local r = s.result
    addNet(s, r)
    local gname = M.GAMBLE.games[s.myGame]
    local team = s.myGame == "team"
    if not r.winner then
        s.line = "A draw. Nobody pays."
    elseif isWin(r, s.me) then
        local pot = team and s.myStake or s.myStake * (#s.players - 1)
        s.line = (team and "Your team wins! You collect " or "You win ") .. pot .. " Marks!"
        if not s.practice then say("Table: you won " .. pot .. " Marks at " .. gname .. ".") end
    else
        local wname = s.players[team and teamPayee(s.me) or r.winner]
        local ok, err
        if s.practice then ok = true else ok, err = M:GambleLose(wname, s.myGame, s.id .. s.round, s.myStake) end
        s.line = ok and ((team and ("Your team loses. You pay " .. wname .. " ") or (wname .. " wins. You lose ")) .. s.myStake .. " Marks.") or ("You lose, but the payment failed: " .. tostring(err))
        if not s.practice then say("Table: you lost " .. s.myStake .. " Marks at " .. gname .. " to " .. wname .. ".") end
    end
    if team and r.sums then s.note = "Team A " .. r.sums[1] .. "   Team B " .. r.sums[2] end
    if s.myGame == "wolf" and not r.winner then s.line = "No lone number. " .. s.line end
    s.at = tnow(); s.td = 0
    if s.practice and r.winner then s.line = s.line .. " (Practice: no Marks changed.)" elseif s.practice then s.line = s.line .. " (Practice)" end
    if s.myGame == "coin" then s.line = (r.face == 1 and "Skull" or "Chest") .. "! " .. s.line
    elseif (s.myGame == "dice" or s.myGame == "highroll" or team) and (r.rounds or 1) > 1 then s.line = "Tie, rolled again. " .. s.line end
    self:Paint()
    if s.pendingBack then self:Again(true, true) end
end

-- Play again (the same game and stake) or Back to Games (the vote screen). The caller of the coin swaps.
-- Play again is each player's own choice: pressing it votes for the same game, and the game starts once everyone has.
function T:Again(fromRemote, back)
    local s = self.s
    if not (s and s.phase == "done") then return end
    local g, st = s.myGame, s.myStake
    s.round = s.round + 1; s.chooser = 3 - (s.chooser or 2)
    s.phase = "lobby"; resetRound(s)
    s.pendingAgain = nil
    for k, v in pairs(s.pendV or {}) do s.votes[k] = v end
    s.pendV = nil
    s.at = tnow()
    if not fromRemote then tell(s, "L|" .. s.id .. "|" .. s.myName .. "|" .. (back and "B" or "A")) end
    self:Paint()
    if not back and not fromRemote and g and st then
        if st <= stakeLimit() and resting() then self:Vote(g, st)
        else say("You can not cover that stake any more. Pick another.") end
    end
end

----------------------------------------------------------------------
-- Messages: K|id|origin|a|b|c (guests send to the host, who relays)
----------------------------------------------------------------------
local function split(text)
    local out = {}
    for part in (text .. "|"):gmatch("([^|]*)|") do out[#out + 1] = part end
    return out
end

function T:OnMessage(text, sender)
    local M = MK()
    if not M then return end
    local p = split(text)
    local kind, id = p[1], p[2]
    local who = short(sender)
    local s = self.s
    if not (kind and id and #kind == 1) then return end
    if kind == "I" then
        local f = M:Fam(who)
        if s or not resting() or not f or f == M:MyFam() or M:GambleLeft() < M.GAMBLE.stakes[1] or stakeLimit() < M.GAMBLE.stakes[1] then
            raw(who, "N|" .. id .. "|" .. (myName() or "")); return
        end
        self.s = { id = id, host = false, players = { who }, myName = myName(), phase = "invited", at = tnow(), round = 1, chooser = 2, votes = {}, com = {}, rev = {} }
        say(who .. " asks you to sit down at a table. Open it from the window that just appeared.")
        self:Show(); return
    end
    if not s then return end
    local base = id:match("^(%x+)r%d+$") or id
    if base ~= s.id then return end
    s.at = tnow()
    if s.host then
        -- a guest speaking: the origin is the sender, whatever the text says
        local seat = seatOf(s, who)
        if kind == "A" then
            if not seat and s.invited and s.invited[who] and #s.players < MAXSEATS and (s.phase == "lobby" or s.phase == "wait") then
                s.players[#s.players + 1] = who; s.invited[who] = nil
                s.phase = "lobby"
                rosterChanged(s); self:Paint()
            end
            return
        end
        if not seat then
            if kind == "N" and s.invited then s.invited[who] = nil end
            return
        end
        if kind == "N" then
            table.remove(s.players, seat)
            say(who .. " left the table.")
            rosterChanged(s)
            if #s.players < 2 then s.phase = "wait" end
            self:Paint(); return
        end
        -- relay to the others, stamped with the real origin
        local fwd = { kind, id, who }
        for i = 4, #p do fwd[#fwd + 1] = p[i] end
        local msg = table.concat(fwd, "|")
        for i = 2, #s.players do if s.players[i] ~= who then raw(s.players[i], msg) end end
        p[3] = who
    elseif who ~= s.players[1] then return
    end
    local origin = p[3]
    if kind == "N" then
        if s.host then return end
        say("The table was closed."); self:Close(false); return
    elseif kind == "T" and not s.host then
        local list = {}
        for nm in (p[5] or ""):gmatch("[^,]+") do list[#list + 1] = nm end
        if #list >= 1 and #list <= MAXSEATS and list[1] == s.players[1] and seatOf({ players = list }, s.myName) then
            s.players = list; s.round = tonumber(p[4]) or 1
            s.phase = "lobby"; resetRound(s); s.com, s.rev = {}, {}; s.chooser = 2
            self:Paint()
        end
    elseif kind == "V" then
        if M.GAMBLE.games[p[4]] and seatOf(s, origin) then
            local st, okst = tonumber(p[5]), false
            for _, sv in ipairs(M.GAMBLE.stakes) do if sv == st then okst = true end end
            if okst then
                if s.phase == "lobby" then s.votes[origin] = { g = p[4], st = st }; self:Check()
                elseif s.phase == "anim" or s.phase == "done" then s.pendV = s.pendV or {}; s.pendV[origin] = { g = p[4], st = st }; if s.phase == "done" then self:Paint() end end
            end
        end
    elseif kind == "L" then
        if p[4] == "B" then
            if s.phase == "done" then self:Again(true, true) else s.pendingBack = true end
        elseif seatOf(s, origin) then
            s.wantAgain = s.wantAgain or {}; s.wantAgain[origin] = true
            if s.phase == "done" then self:Paint() end
        end
    elseif kind == "C" and seatOf(s, origin) then
        s.com[id] = s.com[id] or {}
        if not s.com[id][origin] then s.com[id][origin] = p[4] end
        self:MaybeReveal()
    elseif kind == "R" and seatOf(s, origin) then
        s.rev[id] = s.rev[id] or {}
        if not s.rev[id][origin] then s.rev[id][origin] = { g = tonumber(p[4]) or -1, n = tonumber(p[5]) or 0, salt = p[6] } end
        self:MaybeReveal()
    end
end

----------------------------------------------------------------------
-- Practice: sit down with pretend outlaws to try every game and screen alone.
-- No addon messages leave the computer and no Marks move.
----------------------------------------------------------------------
T.BOTS = { "Practice Rogue", "Practice Bard", "Practice Mage" }

local function botSend(bot, msg) if T.s and T.s.practice then T:OnMessage(msg, bot) end end

botReact = function(bot, msg)
    local s = T.s
    if not s then return end
    local p = split(msg)
    local kind, id = p[1], p[2]
    local st = s.practice[bot]
    if kind == "V" and p[3] == s.players[1] then
        st.game, st.stake = p[4], tonumber(p[5])
        botSend(bot, "V|" .. s.id .. "|" .. bot .. "|" .. p[4] .. "|" .. p[5])
    elseif kind == "C" and p[3] == s.players[1] then
        if st.rid ~= id then
            local seat, g = seatOf(s, bot), 0
            local game = s.myGame or st.game
            if game == "coin" and s.chooser == seat then g = math.random(1, 2)
            elseif game == "rps" then g = math.random(1, 3)
            elseif game == "guess" then g = math.random(1, 100)
            elseif game == "wolf" then g = math.random(1, 10) end
            st.rid, st.g, st.n, st.salt = id, g, math.random(1, 2147483000), math.random(1, 2147483000)
            botSend(bot, "C|" .. id .. "|" .. bot .. "|" .. T.CommitOf(st.g, st.n, st.salt))
        end
    elseif kind == "R" and p[3] == s.players[1] and st.rid == id and st.rev ~= id then
        st.rev = id
        botSend(bot, "R|" .. id .. "|" .. bot .. "|" .. st.g .. "|" .. st.n .. "|" .. st.salt)
    elseif kind == "L" and p[3] == s.players[1] then
        -- the host chose Play again: nothing to do, the bot votes when the host does
    end
end

-- /outlawos table [1-3]: a table for me and that many pretend outlaws (3-4 players are needed for High Roll).
function T:Practice(bots)
    if self.s then self:Close(true) end
    bots = math.max(1, math.min(3, tonumber(bots) or 1))
    local players, ps = { myName() }, {}
    for i = 1, bots do players[#players + 1] = T.BOTS[i]; ps[T.BOTS[i]] = {} end
    self.s = { id = newId(), host = true, players = players, myName = myName(), phase = "lobby", at = tnow(), round = 1,
        chooser = 2, votes = {}, com = {}, rev = {}, practice = ps }
    say("Practice table: you and " .. bots .. " pretend outlaw" .. (bots > 1 and "s" or "") .. ". Nothing is sent to anyone and no Marks move. Pick a game and a stake; they will match you. /outlawos marks table 2 or 3 adds more seats.")
    self:Show()
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local function label(parent, size, col, just)
    local P = GuildOS.MarksPanel
    if P and P.txt then return P.txt(parent, size, col, just, true) end
    local f = parent:CreateFontString(nil, "OVERLAY"); f:SetFont("Fonts\\FRIZQT__.TTF", size, ""); f:SetJustifyH(just or "LEFT")
    return f
end
local function button(parent, text, w, h, style)
    return GuildOS.MarksPanel.mkBtn(parent, text, w, h, style or "dark", 14)
end

local WW, WH = 690, 460

function T:Build()
    local f = CreateFrame("Frame", "OutlawOSTable", UIParent)
    f:SetSize(WW, WH); f:SetPoint("CENTER", 0, 60); f:SetFrameStrata("DIALOG"); f:SetMovable(true); f:EnableMouse(true)
    f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetTexture(MEDIA .. "mk_tb_table.tga")
    f.dim = f:CreateTexture(nil, "BACKGROUND", nil, 1); f.dim:SetAllPoints(); f.dim:SetColorTexture(0, 0, 0, 0.22)
    f.title = label(f, 24, GOLD, "CENTER"); f.title:SetPoint("TOP", 0, -26); f.title:SetWidth(520)
    f.status = label(f, 14, IVORY, "CENTER"); f.status:SetPoint("TOP", f.title, "BOTTOM", 0, -6); f.status:SetWidth(520); f.status:SetWordWrap(true)
    f.close = button(f, "Leave Table", 140, 34, "dark"); f.close:SetPoint("BOTTOM", 0, 42)
    f.lamp = f:CreateTexture(nil, "ARTWORK", nil, 3); f.lamp:SetTexture(MEDIA .. "mk_tb_glow.tga"); f.lamp:SetBlendMode("ADD")
    f.lamp:SetPoint("CENTER", f, "TOPLEFT", 47, -56); f.lamp:SetSize(120, 120)
    f.flame = f:CreateTexture(nil, "ARTWORK", nil, 4); f.flame:SetTexture(MEDIA .. "mk_tb_flame.tga"); f.flame:SetBlendMode("ADD")
    f.flame:SetPoint("CENTER", f, "TOPLEFT", 47, -54); f.flame:SetSize(92, 92); f.flame:SetTexCoord(0, 0.25, 0, 0.5)
    f.close:SetScript("OnClick", function() T:Close(true) end)
    f.accept = button(f, "Sit down", 150, 38, "gold"); f.accept:SetPoint("CENTER", -90, -40)
    f.decline = button(f, "No thanks", 150, 38, "dark"); f.decline:SetPoint("CENTER", 90, -40)
    f.accept:SetScript("OnClick", function() T:Accept() end)
    f.decline:SetScript("OnClick", function() T:Close(true) end)
    local M = MK()
    f.gameL = label(f, 15, GOLD, "LEFT"); f.gameL:SetPoint("TOPLEFT", 62, -112); f.gameL:SetText("Pick a game")
    f.games = {}
    for i, key in ipairs(T.ORDER) do
        local b = button(f, T.GAMES[key][3], 128, 34, "dark"); b:SetPoint("TOPLEFT", 62 + ((i - 1) % 4) * 138, -134 - (i > 4 and 54 or 0))
        b:SetScript("OnClick", function() T:Vote(key, nil) end); f.games[key] = b
        local hb = button(f, "?", 22, 22, "gold"); hb:SetPoint("TOPRIGHT", b, "TOPRIGHT", 8, 8)
        hb:SetScript("OnClick", function() T:ShowHelp(key) end)
        T.helpBtns = T.helpBtns or {}; T.helpBtns[key] = hb
        local d = T.GAMES[key]
        local c = label(f, 12, SOFT, "CENTER"); c:SetPoint("TOP", b, "BOTTOM", 0, -3); c:SetWidth(128)
        c:SetText(d[1] == d[2] and (d[1] .. " players") or (d[1] .. "-" .. d[2] .. " players"))
        T.gcnt = T.gcnt or {}; T.gcnt[key] = c
    end
    f.rule = label(f, 13, SOFT, "LEFT"); f.rule:SetPoint("TOPLEFT", 62, -248); f.rule:SetWidth(560); f.rule:SetWordWrap(true)
    f.stakeL = label(f, 15, GOLD, "LEFT"); f.stakeL:SetPoint("TOPLEFT", 62, -290); f.stakeL:SetText("Pick a stake (every loser pays it to the winner)")
    f.stakes = {}
    for i, v in ipairs(M.GAMBLE.stakes) do
        local b = button(f, tostring(v), 72, 34, "dark"); b:SetPoint("TOPLEFT", 62 + (i - 1) * 80, -312)
        b:SetScript("OnClick", function() T:Vote(nil, v) end); f.stakes[v] = b
    end
    f.seats = {}
    for i = 1, MAXSEATS do
        local fs = label(f, 13, SOFT, "LEFT"); fs:SetPoint("TOPLEFT", 62 + ((i - 1) % 2) * 290, -356 - math.floor((i - 1) / 2) * 18); fs:SetWidth(280)
        f.seats[i] = fs
    end
    f.limit = label(f, 12, SOFT, "LEFT"); f.limit:SetPoint("BOTTOMLEFT", 62, 34); f.limit:SetWidth(215); f.limit:SetWordWrap(true)
    f.choiceL = label(f, 16, GOLD, "CENTER"); f.choiceL:SetPoint("TOP", 0, -136); f.choiceL:SetWidth(520)
    f.choices = {}
    for i = 1, 3 do
        local b = button(f, "", 130, 40, "gold"); b:SetPoint("CENTER", (i - 2) * 150, -20)
        b:SetScript("OnClick", function() T:Choose(b.value) end); f.choices[i] = b
    end
    f.guessBox = CreateFrame("EditBox", nil, f)
    f.guessBox:SetSize(90, 34); f.guessBox:SetPoint("CENTER", -60, -20); f.guessBox:SetAutoFocus(false); f.guessBox:SetNumeric(true); f.guessBox:SetMaxLetters(3)
    if f.guessBox.SetFontObject and _G.ChatFontNormal then f.guessBox:SetFontObject(_G.ChatFontNormal) end
    f.guessBg = f:CreateTexture(nil, "ARTWORK"); f.guessBg:SetColorTexture(0.05, 0.04, 0.03, 0.85); f.guessBg:SetAllPoints(f.guessBox)
    f.guessGo = button(f, "Lock in", 110, 34, "gold"); f.guessGo:SetPoint("CENTER", 70, -20)
    f.guessGo:SetScript("OnClick", function() T:Choose(f.guessBox:GetText()) end)
    f.area = CreateFrame("Frame", nil, f); f.area:SetAllPoints()
    f.tiles = {}
    for i = 1, MAXSEATS do
        local t = { tex = f.area:CreateTexture(nil, "ARTWORK"), ico = f.area:CreateTexture(nil, "ARTWORK", nil, 1),
            v = label(f.area, 26, { 0.12, 0.06, 0.02 }, "CENTER"), nm = label(f.area, 14, GOLD, "CENTER"), net = label(f.area, 12, SOFT, "CENTER"),
            ring = f.area:CreateTexture(nil, "OVERLAY"), smoke = f.area:CreateTexture(nil, "OVERLAY") }
        t.tex:SetTexture(MEDIA .. "mk_tb_dsheet.tga")
        t.ring:SetTexture(MEDIA .. "mk_tb_ring.tga"); t.ring:SetBlendMode("ADD")
        t.smoke:SetTexture(MEDIA .. "mk_tb_smoke.tga")
        f.tiles[i] = t
    end
    f.banA = f.area:CreateTexture(nil, "ARTWORK"); f.banA:SetTexture(MEDIA .. "mk_tb_banA.tga")
    f.banB = f.area:CreateTexture(nil, "ARTWORK"); f.banB:SetTexture(MEDIA .. "mk_tb_banB.tga")
    f.chainA = f.area:CreateTexture(nil, "ARTWORK", nil, -1); f.chainA:SetTexture(MEDIA .. "mk_tb_chain.tga")
    f.chainB = f.area:CreateTexture(nil, "ARTWORK", nil, -1); f.chainB:SetTexture(MEDIA .. "mk_tb_chain.tga")
    f.pot = f.area:CreateTexture(nil, "ARTWORK"); f.pot:SetTexture(MEDIA .. "mk_tb_pot.tga")
    f.boxc = f.area:CreateTexture(nil, "ARTWORK"); f.boxc:SetTexture(MEDIA .. "mk_tb_box_c.tga")
    f.boxo = f.area:CreateTexture(nil, "ARTWORK"); f.boxo:SetTexture(MEDIA .. "mk_tb_box_o.tga")
    f.rays = f.area:CreateTexture(nil, "BORDER"); f.rays:SetTexture(MEDIA .. "mk_tb_rays.tga"); f.rays:SetBlendMode("ADD")
    f.target = label(f.area, 24, { 0.20, 0.10, 0.03 }, "CENTER")
    f.burst = f.area:CreateTexture(nil, "OVERLAY", nil, 2); f.burst:SetTexture(MEDIA .. "mk_tb_i_burst.tga"); f.burst:SetBlendMode("ADD")
    f.confetti = f.area:CreateTexture(nil, "OVERLAY", nil, 3); f.confetti:SetTexture(MEDIA .. "mk_tb_confetti.tga")
    f.fly = {}
    for i = 1, 5 do local c = f.area:CreateTexture(nil, "OVERLAY", nil, 2); c:SetTexture(MEDIA .. "mk_tb_star.tga"); f.fly[i] = c end
    f.sparks = {}
    for i = 1, 3 do local c = f.area:CreateTexture(nil, "OVERLAY", nil, 3); c:SetTexture(MEDIA .. "mk_tb_spark.tga"); c:SetBlendMode("ADD"); f.sparks[i] = c end
    f.chIcons = {}
    for i = 1, 3 do f.chIcons[i] = f:CreateTexture(nil, "ARTWORK") end
    f.coin = f.area:CreateTexture(nil, "ARTWORK"); f.coin:SetTexture(MEDIA .. "mk_tb_coin_h.tga"); f.coin:SetSize(130, 130)
    f.cup = f.area:CreateTexture(nil, "OVERLAY"); f.cup:SetTexture(MEDIA .. "mk_tb_cupsheet.tga"); f.cup:SetSize(210, 210)
    f.center = label(f.area, 18, GOLD, "CENTER"); f.center:SetWidth(520)
    f.result = label(f.area, 22, GOLD, "CENTER"); f.result:SetPoint("BOTTOM", 0, 88); f.result:SetWidth(560)
    f.want = label(f.area, 13, SOFT, "CENTER"); f.want:SetPoint("BOTTOM", 0, 124); f.want:SetWidth(560)
    f.again = button(f, "Play again", 140, 34, "gold"); f.again:SetPoint("BOTTOM", -156, 42)
    f.again:SetScript("OnClick", function() T:Again() end)
    f.back = button(f, "Back to Games", 150, 34, "dark"); f.back:SetPoint("BOTTOM", 156, 42)
    f.back:SetScript("OnClick", function() T:Again(false, true) end)
    f:Hide()
    self.frame = f
    return f
end

function T:Show()
    local f = self.frame or self:Build()
    f:Show(); f:Raise()
    f:SetScript("OnUpdate", function(_, el)
        -- the lantern in the corner flickers like a real flame
        local c = (GetTime and GetTime()) or 0
        local fl = 0.62 + 0.18 * math.sin(c * 9.3) + 0.12 * math.sin(c * 23.1 + 1.7) + 0.08 * math.sin(c * 51 + 0.4)
        f.lamp:SetAlpha(math.max(0.15, math.min(1, fl)) * 0.6)
        local ff = math.floor(c * 11 + math.sin(c * 3.1) * 2.5) % 8
        f.flame:SetTexCoord((ff % 4) / 4, (ff % 4 + 1) / 4, math.floor(ff / 4) / 2, (math.floor(ff / 4) + 1) / 2)
        f.flame:SetAlpha(0.75 + 0.25 * math.sin(c * 17))
        local sz = 112 + 10 * math.sin(c * 7.7) + 5 * math.sin(c * 19)
        f.lamp:SetSize(sz, sz)
        T:Tick(el)
    end)
    self:Paint()
end

-- "How to play" texts: a few short lines for each game.
T.HOW = {
    dice = { "Dice (2 players)", "Each player rolls a d100. Nobody can pick or fake a roll: everyone locks in a secret first, then the secrets are revealed and the rolls are worked out from all of them together.", "The higher roll wins the stake. A tie is rolled again.", "Stakes are 5 to 500 Marks with no house cut: the loser pays the winner." },
    coin = { "Coin flip (2 players)", "One of you calls Skull or Chest. The guest calls first, and the caller swaps every game you play again.", "The coin is flipped from both players' secrets together, so neither of you can rig it.", "Call it right and the loser pays you the stake." },
    rps = { "Blades and Cloaks (2 players)", "Both of you pick Dagger, Cloak or Lockpick in secret, then they are revealed together.", "Dagger beats Cloak, Cloak beats Lockpick, Lockpick beats Dagger.", "The same pick is a draw and nobody pays. Otherwise the loser pays the stake." },
    guess = { "Hidden Number (2-4 players)", "Everyone secretly guesses a number from 1 to 100. Then the lockbox opens on the hidden number.", "The closest guess wins, and every other player pays them the stake. A tie for closest is a draw.", "The hidden number is made from everyone's secrets together, so it cannot be known in advance." },
    highroll = { "High Roll (3-4 players)", "Everyone rolls a d100. The highest roll takes the whole pot: every other player pays the winner the stake.", "With 4 players a win is worth 3 times the stake. A tie for the top is rolled again.", "A game for a bigger table: more players, bigger pot." },
    wolf = { "Lone Wolf (3-4 players)", "Everyone secretly picks a number from 1 to 10. The lowest number that nobody else picked wins.", "If you pick the same number as someone else, neither of you can win with it. If no number is unique, nobody wins and nobody pays.", "Picking 1 is tempting, which is exactly why everybody does." },
    team = { "Team Dice (4 players)", "Two teams of two. Seats 1 and 3 are Team A (red daggers) and seats 2 and 4 are Team B (teal keys). Your partner sits across from you; the golden chain links each pair.", "Everyone rolls a d100. The higher team total wins; a tie is rolled again.", "Each losing player pays the stake to the winning player in their own position, so you win or lose one stake each." },
}
T.HOW_FOOT = "Fair play: everyone locks in a secret first, then all are revealed. Tables are for inns and cities. Weekly loss limit 1000 Marks. Try it alone any time: /outlawos marks table."

function T:ShowHelp(key)
    local f = self.frame or self:Build()
    local h = T.HOW[key]
    if not h then return end
    local d = self.helpf
    if not d then
        d = CreateFrame("Frame", nil, f); d:SetSize(540, 320); d:SetPoint("CENTER", 0, 4)
        if d.SetFrameStrata then d:SetFrameStrata("DIALOG") end
        d:EnableMouse(true)
        d.edge = d:CreateTexture(nil, "BACKGROUND"); d.edge:SetPoint("TOPLEFT", -2, 2); d.edge:SetPoint("BOTTOMRIGHT", 2, -2); d.edge:SetColorTexture(0.80, 0.60, 0.25, 0.9)
        d.bg = d:CreateTexture(nil, "BACKGROUND", nil, 1); d.bg:SetAllPoints(); d.bg:SetColorTexture(0.06, 0.05, 0.04, 0.97)
        d.title = label(d, 20, GOLD, "CENTER"); d.title:SetPoint("TOP", 0, -16); d.title:SetWidth(500)
        d.sub = label(d, 12, SOFT, "CENTER"); d.sub:SetPoint("TOP", d.title, "BOTTOM", 0, -2); d.sub:SetText("How to play")
        d.lines = {}
        for i = 1, 3 do
            local l = label(d, 14, IVORY, "LEFT"); l:SetWidth(490); l:SetWordWrap(true)
            if i == 1 then l:SetPoint("TOPLEFT", 25, -62) else l:SetPoint("TOPLEFT", d.lines[i - 1], "BOTTOMLEFT", 0, -9) end
            d.lines[i] = l
        end
        d.foot = label(d, 12, SOFT, "LEFT"); d.foot:SetWidth(490); d.foot:SetWordWrap(true); d.foot:SetPoint("BOTTOMLEFT", 25, 58)
        d.ok = button(d, "Got it", 130, 32, "gold"); d.ok:SetPoint("BOTTOM", 0, 16)
        d.ok:SetScript("OnClick", function() d:Hide() end)
        self.helpf = d
    end
    d.title:SetText(h[1])
    for i = 1, 3 do d.lines[i]:SetText(h[i + 1] or "") end
    d.foot:SetText(T.HOW_FOOT)
    d:Show(); d:Raise()
end

local RULES = {
    dice = "Dice (2 players): each rolls a d100. The higher roll wins.",
    coin = "Coin flip (2 players): one of you calls Skull or Chest. The caller swaps each game.",
    rps = "Blades and Cloaks (2 players): pick in secret. Dagger beats Cloak, Cloak beats Lockpick, Lockpick beats Dagger.",
    guess = "Hidden Number (2-4 players): guess 1 to 100 in secret. The closest guess wins.",
    highroll = "High Roll (3-4 players): each rolls a d100. Highest takes the pot.",
    wolf = "Lone Wolf (3-4 players): pick 1 to 10 in secret. The lowest number nobody else picked wins. No lone number, no winner.",
    team = "Team Dice (4 players): you and the player across from you are a team (seats 1+3 vs 2+4). Each rolls a d100; the higher team total wins.",
}

function T:Paint()
    local f, s, M = self.frame, self.s, MK()
    if not (f and s) then return end
    local host = s.players[1]
    local n = #s.players
    f.title:SetText(n > 1 and ("Table of " .. n) or ("A table with " .. host))
    local lobby = s.phase == "lobby"
    local choosing = s.phase == "choose"
    f.accept:SetShown(s.phase == "invited"); f.decline:SetShown(s.phase == "invited")
    f.close:SetShown(s.phase ~= "invited")
    for _, o in ipairs({ f.gameL, f.stakeL, f.rule, f.limit }) do o:SetShown(lobby) end
    for _, b in pairs(f.games) do b:SetShown(lobby) end
    for _, c in pairs(T.gcnt or {}) do c:SetShown(lobby) end
    for _, hb in pairs(T.helpBtns or {}) do hb:SetShown(lobby) end
    if not lobby and T.helpf then T.helpf:Hide() end
    for _, b in pairs(f.stakes) do b:SetShown(lobby) end
    for i, fs in ipairs(f.seats) do fs:SetShown(lobby and i <= n) end
    f.again:SetShown(s.phase == "done"); f.back:SetShown(s.phase == "done"); f.want:SetText("")
    f.choiceL:SetShown(choosing)
    for _, b in ipairs(f.choices) do b:Hide() end
    f.guessBox:Hide(); f.guessBg:Hide(); f.guessGo:Hide()
    f.coin:Hide(); f.cup:Hide(); f.center:SetText("")
    f.boxc:SetTexture(MEDIA .. (s.myGame == "wolf" and "mk_tb_wolfsheet.tga" or "mk_tb_box_c.tga"))
    if s.myGame == "wolf" then f.boxc:SetTexCoord(0, 0.25, 0, 0.5) else f.boxc:SetTexCoord(0, 1, 0, 1) end
    for _, o in ipairs({ f.banA, f.banB, f.chainA, f.chainB }) do o:Hide() end
    for _, o in ipairs({ f.pot, f.boxc, f.boxo, f.rays, f.target, f.burst, f.confetti }) do o:Hide() end
    for _, o in ipairs(f.fly) do o:Hide() end
    for _, o in ipairs(f.sparks) do o:Hide() end
    for _, o in ipairs(f.chIcons) do o:Hide() end
    if s.phase ~= "done" then f.result:SetText("") end
    for _, t in ipairs(f.tiles) do t.tex:Hide(); t.ico:Hide(); t.v:Hide(); t.nm:Hide(); t.net:Hide(); t.ring:Hide(); t.smoke:Hide(); t.tex:SetAlpha(1); t.ico:SetAlpha(1) end
    if s.phase == "wait" then
        f.status:SetText("Waiting for guildmates. Right-click them and choose \"Invite to my table\" (up to " .. MAXSEATS .. " at a table).")
    elseif s.phase == "invited" then
        f.status:SetText(host .. " asks you to sit down at a table, to play for Marks. You must be resting in an inn or city.")
    elseif lobby then
        f.status:SetText("Everyone votes. The game starts when all votes match.")
        local mv = s.votes[s.myName]
        for key, b in pairs(f.games) do b:SetStyle(mv and mv.g == key and "gold" or "dark") end
        for v, b in pairs(f.stakes) do b:SetStyle(mv and mv.st == v and "gold" or "dark") end
        local mine = mv and mv.g
        local d = mine and T.GAMES[mine]
        for key, c in pairs(T.gcnt or {}) do
            local gd = T.GAMES[key]
            if n >= gd[1] and n <= gd[2] then c:SetTextColor(0.55, 0.85, 0.45) else c:SetTextColor(0.85, 0.45, 0.40) end
        end
        local need = (d and (n < d[1] or n > d[2])) and ("  Needs " .. d[1] .. (d[2] > d[1] and ("-" .. d[2]) or "") .. " players; you have " .. n .. ".") or ""
        f.rule:SetText(mine and (RULES[mine] .. need) or "Pick a game above (the counts are how many players it needs). Right-click a guildmate to invite them.")
        for i, fs in ipairs(f.seats) do
            local nm = s.players[i]
            if nm then
                local v = s.votes[nm]
                local nt = netText(s, nm)
                fs:SetText(nm .. ": " .. ((v and v.g) and (M.GAMBLE.games[v.g] .. ", " .. v.st) or "not voted") .. (nt ~= "" and ("   (" .. nt .. ")") or ""))
            end
        end
        f.limit:SetText("Stake up to " .. stakeLimit() .. ". Weekly loss room: " .. M:GambleLeft() .. "/" .. M.GAMBLE.lossWeek .. ".")
    elseif choosing then
        f.status:SetText(M.GAMBLE.games[s.myGame] .. " for " .. s.myStake .. " Marks")
        if s.myGame == "coin" then
            f.choiceL:SetText("Call it!")
            for i = 1, 2 do
                local b = f.choices[i]; b:Show(); b.value = i; b.label:SetText(T.SIDES[i]); b:ClearAllPoints(); b:SetPoint("CENTER", (i - 1.5) * 150, -50)
                local ic = f.chIcons[i]; ic:SetTexture(MEDIA .. (i == 1 and "mk_tb_coin_h.tga" or "mk_tb_coin_t.tga")); ic:SetSize(96, 96); ic:ClearAllPoints(); ic:SetPoint("CENTER", f, "CENTER", (i - 1.5) * 150, 30); ic:Show()
            end
        elseif s.myGame == "rps" then
            f.choiceL:SetText("Choose in secret")
            local icons = { "mk_tb_i_dagger.tga", "mk_tb_i_cloak.tga", "mk_tb_i_pick.tga" }
            for i = 1, 3 do
                local b = f.choices[i]; b:Show(); b.value = i; b.label:SetText(T.RPS[i]); b:ClearAllPoints(); b:SetPoint("CENTER", (i - 2) * 150, -50)
                local ic = f.chIcons[i]; ic:SetTexture(MEDIA .. icons[i]); ic:SetSize(96, 96); ic:ClearAllPoints(); ic:SetPoint("CENTER", f, "CENTER", (i - 2) * 150, 30); ic:Show()
            end
        else
            f.choiceL:SetText(s.myGame == "wolf" and "Pick a number, 1 to 10. Lowest one nobody else picks wins." or "Guess the hidden number, 1 to 100")
            f.guessBox:Show(); f.guessBg:Show(); f.guessGo:Show()
            f.boxc:Show(); f.boxc:ClearAllPoints(); f.boxc:SetPoint("CENTER", f, "CENTER", 0, 118); f.boxc:SetSize(96, 96)
        end
    elseif s.phase == "play" then
        f.status:SetText(M.GAMBLE.games[s.myGame] .. " for " .. s.myStake .. " Marks")
        f.center:ClearAllPoints(); f.center:SetPoint("CENTER", 0, 0)
        f.center:SetText(s.myGame == "coin" and s.chooser ~= s.me and (s.players[s.chooser] .. " is calling it...") or "Locked in. Waiting for everyone...")
        f.center:ClearAllPoints(); f.center:SetPoint("CENTER", 0, -110)
        if isBox(s.myGame) then f.boxc:Show(); f.boxc:ClearAllPoints(); f.boxc:SetPoint("CENTER", f, "CENTER", 0, 20); f.boxc:SetSize(170, 170)
        elseif isCup(s.myGame) then f.cup:Show(); f.cup:ClearAllPoints(); f.cup:SetPoint("CENTER", f, "CENTER", 0, 10) end
    elseif s.phase == "anim" or s.phase == "done" then
        f.status:SetText(M.GAMBLE.games[s.myGame] .. " for " .. s.myStake .. " Marks")
        if s.phase == "done" then
            f.result:SetText(s.line or "")
            f.again:SetEnabled(s.myStake <= stakeLimit() and resting())
            local who = {}
            for nm in pairs(s.wantAgain or {}) do who[#who + 1] = nm end
            table.sort(who)
            if s.myGame == "coin" and s.net then
                local parts = {}
                for _, nm in ipairs(s.players) do parts[#parts + 1] = (nm == s.myName and "You" or nm) .. " " .. netText(s, nm) end
                f.want:SetText("So far:  " .. table.concat(parts, "   "))
            end
            if s.note then f.want:SetText(s.note) end
            if #who > 0 then f.want:SetText(table.concat(who, ", ") .. " want" .. (#who == 1 and "s" or "") .. " to play again. Press Play again to join.") end
        end
        self:Layout()
    end
end

local ICONS = { "mk_tb_i_dagger.tga", "mk_tb_i_cloak.tga", "mk_tb_i_pick.tga" }
local floor, sin, cos, abs, min, max = math.floor, math.sin, math.cos, math.abs, math.min, math.max

local function cell(tex, cols, rows, i)
    local c, r = i % cols, floor(i / cols)
    tex:SetTexCoord(c / cols, (c + 1) / cols, r / rows, (r + 1) / rows)
end
local function plain(tex) tex:SetTexCoord(0, 1, 0, 1) end

local function slotText(s, i)
    local r = s.result
    if s.myGame == "rps" then return "" end
    return tostring(r.rolls[i])
end

-- Where each tile sits: a row across the middle, lower for High Roll (the pot is above) and Hidden Number (the box is above).
local function tileY(s) return (s.myGame == "highroll" and -22) or (isBox(s.myGame) and -24) or 6 end
local function tileX(s, i)
    local n = #s.players
    if s.myGame == "team" and n == 4 then
        local slot = ({ 1, 3, 2, 4 })[i]          -- Team A (seats 1 and 3) on the left, Team B (2 and 4) on the right
        return (slot - 2.5) * 140
    end
    return (i - (n + 1) / 2) * math.min(150, 560 / n)
end

function T:Layout()
    local f, s = self.frame, self.s
    local n = #s.players
    f.center:ClearAllPoints(); f.center:SetPoint("TOP", f, "TOP", 0, -126)
    if s.myGame == "coin" then
        f.coin:Show(); f.coin:ClearAllPoints(); f.coin:SetPoint("CENTER", f, "CENTER", 0, 10)
        f.center:ClearAllPoints(); f.center:SetPoint("CENTER", 0, -80)
        local c = s.players[s.chooser]
        f.center:SetText((c == s.myName and "You" or c) .. " called " .. T.SIDES[s.vals[s.chooser].g])
        return
    end
    for i = 1, n do
        local t = f.tiles[i]
        local x, y = tileX(s, i), tileY(s)
        t.tex:ClearAllPoints(); t.tex:SetPoint("CENTER", f, "CENTER", x, y); t.tex:SetSize(104, 104)
        t.ico:ClearAllPoints(); t.ico:SetPoint("CENTER", f, "CENTER", x, y); t.ico:SetSize(110, 110)
        t.v:Show(); t.v:ClearAllPoints(); t.v:SetPoint("CENTER", t.tex, "CENTER", 0, 0)
        t.net:ClearAllPoints(); t.net:SetPoint("TOP", t.nm, "BOTTOM", 0, -1)
        do
            local nv = s.net and s.net[s.players[i]]
            if s.phase == "done" and nv ~= nil then
                t.net:Show(); t.net:SetText(netText(s, s.players[i]) .. " so far")
                if nv > 0 then t.net:SetTextColor(0.55, 0.88, 0.45) elseif nv < 0 then t.net:SetTextColor(0.92, 0.45, 0.40) else t.net:SetTextColor(0.70, 0.66, 0.58) end
            end
        end
        t.nm:Show(); t.nm:ClearAllPoints(); t.nm:SetPoint("TOP", t.tex, "BOTTOM", 0, -4); t.nm:SetText((s.players[i] == s.myName and "You" or s.players[i]) .. (s.myGame == "team" and (" (" .. teamOf(i) .. ")") or ""))
        if s.myGame == "rps" then t.tex:Hide(); t.ico:Show() else t.tex:Show(); t.ico:Hide(); cell(t.tex, 4, 4, 15) end
        t.v:SetText(s.phase == "done" and slotText(s, i) or "")
        if s.myGame == "rps" and s.phase == "done" then t.ico:SetTexture(MEDIA .. ICONS[s.result.rolls[i]]) end
        t.ring:ClearAllPoints(); t.ring:SetPoint("CENTER", f, "CENTER", x, y); t.ring:SetSize(170, 170)
        t.smoke:ClearAllPoints(); t.smoke:SetPoint("CENTER", f, "CENTER", x, y); t.smoke:SetSize(150, 150)
    end
    if s.myGame == "highroll" then f.pot:Show(); f.pot:ClearAllPoints(); f.pot:SetPoint("CENTER", f, "CENTER", 0, 112); f.pot:SetSize(120, 120) end
    if s.myGame == "team" and n == 4 then
        for k, ban in ipairs({ f.banA, f.banB }) do
            local cx = (k == 1) and -140 or 140
            ban:Show(); ban:ClearAllPoints(); ban:SetPoint("CENTER", f, "CENTER", cx, tileY(s) + 118); ban:SetSize(56, 112)
            local ch = (k == 1) and f.chainA or f.chainB
            ch:Show(); ch:ClearAllPoints(); ch:SetPoint("CENTER", f, "CENTER", cx, tileY(s)); ch:SetSize(190, 48)
        end
    end
    if s.myGame == "wolf" then
        f.boxc:Show(); f.boxc:ClearAllPoints(); f.boxc:SetPoint("CENTER", f, "CENTER", 0, 94); f.boxc:SetSize(104, 104)
        if s.phase == "done" then f.boxc:SetTexCoord(0, 0.25, 0, 0.5) end
    elseif s.myGame == "guess" then
        f.boxc:ClearAllPoints(); f.boxc:SetPoint("CENTER", f, "CENTER", 0, 98); f.boxc:SetSize(112, 112)
        f.boxo:ClearAllPoints(); f.boxo:SetPoint("CENTER", f, "CENTER", 0, 98); f.boxo:SetSize(112, 112)
        f.rays:ClearAllPoints(); f.rays:SetPoint("BOTTOM", f.boxo, "CENTER", 0, 10); f.rays:SetSize(300, 150)
        f.target:ClearAllPoints(); f.target:SetPoint("CENTER", f.boxo, "CENTER", 2, 12)
        if s.phase == "done" then f.boxc:Hide(); f.boxo:Show(); f.rays:Show(); f.target:Show(); f.target:SetText(tostring(s.result.target)) else f.boxc:Show() end
    end
end

-- The winning seat (nil for a draw), and whether the coin is mine.
local function winnerSeat(s) return s.result and s.result.winner end

-- Animation while the round plays out.
function T:Tick(el)
    local s, f = self.s, self.frame
    if not s then return end
    el = el or 0.016
    if tnow() - (s.at or 0) > IDLE_SEC and s.phase ~= "anim" and s.phase ~= "done" then
        say("The table timed out."); self:Close(true); return
    end
    local clock = (GetTime and GetTime()) or 0
    -- waiting for the others to lock in: the cup shakes, the lockbox rattles
    if s.phase == "play" then
        if isCup(s.myGame) then
            local fr = ({ 0, 1, 2, 3, 2, 1, 0, 4, 5, 6, 5, 4 })[floor(clock * 12) % 12 + 1]
            f.cup:Show(); cell(f.cup, 4, 2, fr)
        elseif isBox(s.myGame) then
            if s.myGame == "wolf" then
                local fr = floor(clock * 9) % 8
                f.boxc:SetTexCoord((fr % 4) / 4, (fr % 4 + 1) / 4, floor(fr / 4) / 2, (floor(fr / 4) + 1) / 2)
            else f.boxc:ClearAllPoints(); f.boxc:SetPoint("CENTER", f, "CENTER", sin(clock * 40) * 3, 20) end
        end
        return
    end
    if s.phase == "done" then return self:DoneFx(el) end
    if s.phase ~= "anim" then return end
    s.t = (s.t or 0) + el
    local t, r, n = s.t, s.result, #s.players
    local g = s.myGame
    if g == "coin" then
        once(s, "toss", "coin_toss")
        local k = min(1, t / 2.6)
        local c = f.coin; c:Show(); c:ClearAllPoints()
        local arc = 80 * 4 * k * (1 - k)
        c:SetPoint("CENTER", f, "CENTER", 0, 10 + arc)
        if k < 0.72 then
            c:SetTexture(MEDIA .. "mk_tb_csheet.tga"); cell(c, 4, 2, floor(k * 30) % 8); c:SetSize(150, 150)
        else
            -- landing: the real face turns up out of the spin
            once(s, "land", "coin_land")
            c:SetTexture(MEDIA .. (r.face == 1 and "mk_tb_coin_h.tga" or "mk_tb_coin_t.tga")); plain(c)
            local u = min(1, (k - 0.72) / 0.22)
            c:SetSize(max(8, 130 * u), 130)
        end
        if t >= 2.6 then s.t = nil; self:Finish() end
        return
    end
    if g == "rps" then
        local tumble, clash, total = 1.5, 1.5, 2.3
        once(s, "sw", "swish")
        if t >= tumble then once(s, "cl", "clash") end
        for i = 1, n do
            local tl = f.tiles[i]
            tl.ico:Show()
            if t < tumble then
                tl.ico:SetTexture(MEDIA .. ICONS[floor(t * 9 + i) % 3 + 1])
                tl.ico:ClearAllPoints(); tl.ico:SetPoint("CENTER", f, "CENTER", tileX(s, i) + sin(t * 30 + i) * 4, 6 + abs(sin(t * 9 + i)) * 10)
            else
                tl.ico:SetTexture(MEDIA .. ICONS[r.rolls[i]])
                local slam = min(1, (t - tumble) / 0.3)          -- the two rush together, then settle back
                local back = max(0, (t - clash) / 0.6)
                local x = tileX(s, i) * (1 - 0.55 * sin(min(1, slam) * math.pi / 2) * (1 - min(1, back)))
                tl.ico:ClearAllPoints(); tl.ico:SetPoint("CENTER", f, "CENTER", x, 6)
            end
        end
        if t >= tumble then
            local b = min(1, (t - tumble) / 0.5)
            f.burst:Show(); f.burst:ClearAllPoints(); f.burst:SetPoint("CENTER", f, "CENTER", 0, 6)
            f.burst:SetSize(80 + 220 * b, 80 + 220 * b); f.burst:SetAlpha((1 - b) * 0.9)
        end
        if t >= total then s.t = nil; f.burst:Hide(); self:Finish() end
        return
    end
    -- dice, high roll and hidden number
    local useCup = isCup(g)
    local t0 = useCup and 1.5 or 0.4          -- the cup shakes first; the lockbox opens at t0
    local dur = t0 + 1.5
    if useCup then once(s, "sh", "dice_shake"); if t >= t0 then once(s, "ro", "dice_roll") end
    elseif g == "guess" then once(s, "bx", "box_rattle"); if t >= t0 then once(s, "bo", "box_open") end end
    if g == "wolf" then
        f.boxc:Show()
        local fr = (t < dur) and (floor(t * 9) % 8) or 0
        f.boxc:SetTexCoord((fr % 4) / 4, (fr % 4 + 1) / 4, floor(fr / 4) / 2, (floor(fr / 4) + 1) / 2)
    elseif g == "guess" then
        f.boxc:SetShown(t < t0); f.boxo:SetShown(t >= t0)
        if t < t0 then f.boxc:ClearAllPoints(); f.boxc:SetPoint("CENTER", f, "CENTER", sin(t * 50) * 3, 98)
        else
            local pulse = 0.55 + 0.35 * sin(t * 6)
            f.rays:Show(); f.rays:SetAlpha(min(1, (t - t0) * 2) * pulse)
        end
    end
    if useCup then
        if t < t0 then
            f.cup:Show(); f.cup:SetAlpha(1); f.cup:ClearAllPoints(); f.cup:SetPoint("CENTER", f, "CENTER", sin(t * 44) * 5, 8)
            cell(f.cup, 4, 2, ({ 0, 1, 2, 3, 2, 1, 0, 4, 5, 6, 5, 4 })[floor(t * 14) % 12 + 1])
        else
            local lift = min(1, (t - t0) / 0.4)
            f.cup:Show(); cell(f.cup, 4, 2, 7); f.cup:ClearAllPoints(); f.cup:SetPoint("CENTER", f, "CENTER", 0, 8 + 170 * lift); f.cup:SetAlpha(1 - lift)
        end
    end
    for i = 1, n do
        local tl = f.tiles[i]
        tl.tex:SetShown(t >= (useCup and t0 - 0.1 or 0)); tl.v:SetText("")
        if t >= (useCup and t0 - 0.1 or 0) then
            if t < dur then
                cell(tl.tex, 4, 4, floor((t - t0) * 16 + i * 3) % 15)
                local hop = abs(sin((t - t0) * 7 + i)) * 14 * (1 - min(1, (t - t0) / 1.5))
                tl.tex:ClearAllPoints(); tl.tex:SetPoint("CENTER", f, "CENTER", tileX(s, i), tileY(s) + hop)
            else cell(tl.tex, 4, 4, 15); tl.tex:ClearAllPoints(); tl.tex:SetPoint("CENTER", f, "CENTER", tileX(s, i), tileY(s)) end
        end
        if t >= dur then tl.v:SetText(slotText(s, i)) end
    end
    if g == "guess" and t >= dur - 0.4 then f.target:Show(); f.target:SetText(tostring(r.target)) end
    if t >= dur then s.t = nil; self:Finish() end
end

-- After the result: winner ring and sparkles, loser smoke, coins flying out of the pot, confetti when I win.
function T:DoneFx(el)
    local s, f = self.s, self.frame
    s.td = (s.td or 0) + el
    local td, n = s.td, #s.players
    local w = winnerSeat(s)
    local mineWin = w and isWin(s.result, s.me)
    local g = s.myGame
    once(s, "res", w and (mineWin and "win" or "lose") or "draw")
    if g == "highroll" and w then once(s, "cn", "coins") end
    if g == "coin" then
        local c = f.coin
        if w then
            local seat = s.players[w]
            f.tiles[1].ring:Show(); f.tiles[1].ring:ClearAllPoints(); f.tiles[1].ring:SetPoint("CENTER", f.coin, "CENTER", 0, 0); f.tiles[1].ring:SetSize(210, 210)
            f.tiles[1].ring:SetAlpha(0.7 + 0.3 * sin(td * 4))
        end
        if w and not mineWin then
            local sm = f.tiles[1].smoke; sm:Show(); sm:ClearAllPoints(); sm:SetPoint("CENTER", f.coin, "CENTER", 0, min(60, td * 40)); sm:SetSize(170, 170)
            sm:SetAlpha(td < 0.5 and td * 1.4 or max(0, 0.7 - (td - 0.5) * 0.5))
        end
    else
        for i = 1, n do
            local tl = f.tiles[i]
            if w and isWin(s.result, i) then
                tl.ring:Show(); tl.ring:SetAlpha(0.65 + 0.35 * sin(td * 4 + i))
                local sz = 170 + 8 * sin(td * 3); tl.ring:SetSize(sz, sz)
            elseif w then
                local a = td < 0.5 and td * 1.6 or max(0, 0.8 - (td - 0.5) * 0.55)
                tl.smoke:Show(); tl.smoke:SetAlpha(a); tl.smoke:ClearAllPoints(); tl.smoke:SetPoint("CENTER", f, "CENTER", tileX(s, i), tileY(s) + min(50, td * 36))
                tl.tex:SetAlpha(0.6); tl.ico:SetAlpha(0.6)
            end
        end
    end
    -- sparkles near the winner
    if w then
        local wx, wy
        if g == "coin" then wx, wy = 0, 10 else wx, wy = tileX(s, w), tileY(s) end
        for i, sp in ipairs(f.sparks) do
            local ph = td * 2.2 + i * 2.1
            local life = ph % 3
            sp:Show(); cell(sp, 3, 2, (floor(ph / 3) + i) % 6)
            local a = max(0, sin(min(life, 1) * math.pi))
            sp:SetAlpha(a); sp:SetSize(46, 46)
            sp:ClearAllPoints(); sp:SetPoint("CENTER", f, "CENTER", wx + cos(i * 2.4 + floor(ph / 3)) * 62, wy + sin(i * 2.4 + floor(ph / 3)) * 56)
        end
    end
    -- High Roll: coins fly from the pot to the winner
    if g == "highroll" and w then
        f.pot:Show()
        local wx, wy = tileX(s, w), tileY(s) + 40
        for i, cn in ipairs(f.fly) do
            local u = (td - 0.15 * i) / 0.9
            if u > 0 and u < 1 then
                cn:Show(); cn:ClearAllPoints()
                cn:SetPoint("CENTER", f, "CENTER", wx * u, 112 + (wy - 112) * u + 50 * sin(u * math.pi))
                cn:SetSize(max(6, abs(cos(u * 14 + i)) * 38), 38)
            else cn:Hide() end
        end
    end
    -- confetti when I win
    if mineWin and td < 2.2 then
        local u = td / 2.2
        local cx, cy
        if g == "coin" then cx, cy = 0, 10 else cx, cy = tileX(s, w), tileY(s) end
        f.confetti:Show(); f.confetti:ClearAllPoints(); f.confetti:SetPoint("CENTER", f, "CENTER", cx, cy)
        local sz = 200 + 260 * min(1, u * 1.6)
        f.confetti:SetSize(sz * 1.6, sz * 0.8); f.confetti:SetAlpha(u < 0.7 and 1 or max(0, (1 - u) / 0.3))
    else f.confetti:Hide() end
    if g == "guess" then f.rays:Show(); f.rays:SetAlpha(0.55 + 0.35 * sin(td * 6)) end
end

----------------------------------------------------------------------
-- Events and the right-click line
----------------------------------------------------------------------
do
    local C = GuildOS.Compat
    if C and C.RegisterAddonMessagePrefix then pcall(C.RegisterAddonMessagePrefix, PREFIX) end
    local ev = CreateFrame("Frame")
    if C and C.RegisterEvent then C.RegisterEvent(ev, "CHAT_MSG_ADDON") end
    ev:SetScript("OnEvent", function(_, _, prefix, msg, channel, sender)
        if prefix ~= PREFIX or channel ~= "WHISPER" or type(msg) ~= "string" or #msg > 200 then return end
        pcall(T.OnMessage, T, msg, sender)
    end)
    local MENU_TAGS = { "MENU_UNIT_PLAYER", "MENU_UNIT_FRIEND", "MENU_UNIT_GUILD", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID", "MENU_UNIT_SELF", "MENU_UNIT_OTHERPLAYER", "MENU_UNIT_TARGET",
        "MENU_UNIT_COMMUNITIES_GUILD_MEMBER", "MENU_UNIT_COMMUNITIES_MEMBER", "MENU_UNIT_CHAT_ROSTER", "MENU_UNIT_FOCUS",
        "MENU_UNIT_FRIEND_OFFLINE", "MENU_UNIT_GUILD_OFFLINE", "MENU_UNIT_BN_FRIEND", "MENU_UNIT_BN_FRIEND_OFFLINE", "MENU_UNIT_RAID_TARGET", "MENU_UNIT_PARTY_ASSIGNED" }
    -- A guildmate: by the unit when the menu has one (a party or raid portrait), else by the roster under the name as the menu
    -- gives it, with its realm and without. The menu from a party portrait gave no roster match before, so no line showed.
    local function guildmate(ctx, name)
        local unit = ctx and ctx.unit
        if unit and UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit) and UnitIsInMyGuild and UnitIsInMyGuild(unit) then return true end
        if not (GuildOS.GetMemberRecord and name) then return false end
        local server = ctx and ctx.server
        if server == "" then server = nil end
        if GuildOS:GetMemberRecord(name, server) or GuildOS:GetMemberRecord(name) then return true end
        local base = name:match("^([^-]+)")
        return base and base ~= name and GuildOS:GetMemberRecord(base) and true or false
    end
    local function addLine(_, root, ctx)
        pcall(function()
            local name = ctx and ((ctx.unit and unitWhole(ctx.unit)) or ctx.name)
            if type(name) ~= "string" or name == "" or short(name) == myName() then return end
            local M = MK()
            if not (M and M:Fam(name) and guildmate(ctx, name)) then return end
            local s = T.s
            local mine = s and s.host and (s.phase == "lobby" or s.phase == "wait")
            root:CreateButton(mine and "OutlawOS: Invite to my table" or "OutlawOS: Sit down at a table", function() T:Invite(name) end)
        end)
    end
    if Menu and Menu.ModifyMenu then for _, tag in ipairs(MENU_TAGS) do pcall(Menu.ModifyMenu, tag, addLine) end end
end

-- Short commands: /table (or /tavern) opens a practice table, /table 3 with three practice players,
-- and /table <name> sits a guildmate down (the same as the right-click line).
SLASH_OUTLAWOSTABLE1, SLASH_OUTLAWOSTABLE2 = "/table", "/tavern"
SlashCmdList["OUTLAWOSTABLE"] = function(msg)
    local arg = (msg or ""):match("^%s*(.-)%s*$")
    if arg:lower() == "debug" or arg:lower():match("^debug%s") then T:Debug((arg:gsub("^%a+%s*", ""))) return end
    if arg == "" or arg:lower() == "practice" then T:Practice(1) return end
    if arg:match("^%d$") then T:Practice(arg) return end
    T:Invite(arg)
end
