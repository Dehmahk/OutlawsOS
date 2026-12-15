----------------------------------------------------------------------
-- OutlawOS - Keepsakes, the extras:
--   full-set keepsakes per festival, festival-year tiers, progress toward locked keepsakes, a share line for chat,
--   collection stats and guild standing, an award history for officers, and the roster hover line.
-- Everything here is worked out on this client from what the collection already records. Nothing new is sent, so
-- clients without this file see the same collection minus the extras.
----------------------------------------------------------------------
local K = GuildOS.Keepsakes
if not K then return end

local DAY = 86400
local function now() return (GetServerTime and GetServerTime()) or time() end
local function short(n) return K.short(n) end
local function low(n) local s = short(n); return s and s:lower() or nil end
local function E() return GuildOS.EKO end
local function db() return GuildOS.db end

----------------------------------------------------------------------
-- General keepsakes: raids, dungeons, polls, the calendar, alts, Discord, mentoring and the collection itself
----------------------------------------------------------------------
local function raidCount(fam)
    local att = db() and db().raidTracker and db().raidTracker.attendance
    local n = 0
    if type(att) ~= "table" then return 0 end
    for k, v in pairs(att) do
        if type(v) == "table" then
            if type(v.raids) == "number" then   -- the old layout: attendance[playerKey]
                if fam.shorts[low(k) or ""] then n = n + v.raids end
            else
                for key, rec in pairs(v) do
                    if type(rec) == "table" and fam.shorts[low(key) or ""] then n = n + (tonumber(rec.raids) or 0) end
                end
            end
        end
    end
    return n
end
local function clearCount(fam)
    local j = db() and db().journal
    local n = 0
    for _, e in pairs((j and j.entries) or {}) do
        if type(e) == "table" and e.type == "dungeon.clear" and fam.shorts[low(e.subjectKey) or ""] then n = n + 1 end
    end
    return n
end
local function pollCount(fam)
    local P = GuildOS.Polls
    local ok, list = false, nil
    if P and P.GetList then ok, list = pcall(P.GetList, P) end
    local n = 0
    if ok and type(list) == "table" then
        for _, p in pairs(list) do
            if type(p) == "table" and type(p.votes) == "table" then
                for voter in pairs(p.votes) do
                    if fam.shorts[low(voter) or ""] then n = n + 1 break end
                end
            end
        end
    end
    return n
end
local function rsvpCount(fam)
    local C = GuildOS.Calendar
    local ok, evs = false, nil
    if C and C.GetEvents then ok, evs = pcall(C.GetEvents, C) end
    local n = 0
    if ok and type(evs) == "table" then
        for _, e in pairs(evs) do
            if type(e) == "table" and type(e.rsvps) == "table" and (tonumber(e.when) or 0) <= now() then
                for key, r in pairs(e.rsvps) do
                    if type(r) == "table" and r.status == "yes" and fam.shorts[low(key) or ""] then n = n + 1 break end
                end
            end
        end
    end
    return n
end
local function mentored(fam)
    local M = GuildOS.Mentorship
    local d = M and M.DB and M:DB()
    local n = 0
    for _, p in pairs((d and d.pairs) or {}) do
        if type(p) == "table" and p.st == "graduated" and p.mentor and fam.shorts[low(p.mentor) or ""] then n = n + 1 end
    end
    return n
end
local function onDiscord(fam)
    local e = E()
    if not (e and e.DiscordOf) then return false end
    local names, seen = { fam.main, K.me() }, {}
    for _, k in ipairs(fam.keys) do names[#names + 1] = short(k) end
    for _, n in ipairs(names) do   -- proper-case names, as the Discord marks are kept
        if n and not seen[n] then
            seen[n] = true
            local ok, on = pcall(e.DiscordOf, e, n)
            if ok and on == true then return true end
        end
    end
    return false
end

local GENERAL = {
    { id = "gr1", name = "Raid Rookie's Ticket", rarity = "common", icon = "ks_ticket", src = "Raids",
      flavor = "Your name is on the list now.", how = "Be counted at one guild raid." },
    { id = "gr10", name = "Raid Regular's Stub", rarity = "uncommon", icon = "ks_stub", src = "Raids",
      flavor = "The bouncer knows you by face.", how = "Be counted at 10 guild raids." },
    { id = "gr25", name = "Raid Veteran's Banner", rarity = "rare", icon = "ks_banner", src = "Raids",
      flavor = "Hung in the hall between the others.", how = "Be counted at 25 guild raids." },
    { id = "gr50", name = "Raid Legend's Crown", rarity = "epic", icon = "ks_crown", src = "Raids",
      flavor = "Fifty nights, and you still showed up for the fifty-first.", how = "Be counted at 50 guild raids." },
    { id = "dc25", name = "Dungeon Delver's Spyglass", rarity = "uncommon", icon = "ks_spyglass", src = "Dungeon",
      flavor = "You have seen the inside of every wall.", how = "Clear 25 dungeons with OutlawOS running." },
    { id = "dc50", name = "Dungeon Warden's Lens", rarity = "epic", icon = "ks_goldspyglass", src = "Dungeon",
      flavor = "The dungeons ask you for directions now.", how = "Clear 50 dungeons with OutlawOS running." },
    { id = "voice", name = "Voice of the Guild", rarity = "uncommon", icon = "ks_quill", src = "Polls",
      flavor = "Counted, and heard.", how = "Vote in 5 guild polls." },
    { id = "calreg", name = "Calendar Regular's Stub", rarity = "uncommon", icon = "ks_stub", src = "Calendar",
      flavor = "Said yes, and then actually came.", how = "Answer yes to 10 guild events that have taken place." },
    { id = "hats", name = "Many Hats Cloak", rarity = "rare", icon = "ks_cloak", src = "Guild",
      flavor = "A different face for every occasion.", how = "Have a main and three alts linked: four characters, the most an Outlaw may keep." },
    { id = "disc", name = "Discord Dweller's Mug", rarity = "common", icon = "ks_mug", src = "Discord",
      flavor = "Always one more thread to read.", how = "Join the guild's Discord (an officer marks you as joined)." },
    { id = "mentorl", name = "Mentor's Lantern", rarity = "rare", icon = "ks_lantern", src = "Mentorship",
      flavor = "Held high so someone else could find the way.", how = "Finish a mentorship as the mentor." },
    { id = "col10", name = "Collector's Shelf", rarity = "uncommon", icon = "ks_shelf", src = "Guild",
      flavor = "Room for a few more.", how = "Collect 10 keepsakes." },
    { id = "col25", name = "Curator's Chest", rarity = "rare", icon = "ks_chest", src = "Guild",
      flavor = "Everything labelled, nothing dusty.", how = "Collect 25 keepsakes." },
    { id = "col50", name = "Grand Curator's Case", rarity = "epic", icon = "ks_case", src = "Guild",
      flavor = "A wing of the museum, all your own.", how = "Collect 50 keepsakes." },
}
for _, c in ipairs(GENERAL) do c.cat = "general" end
local META = { col10 = 10, col25 = 25, col50 = 50 }
local function give(out, id) if not out[id] then out[id] = {} end end
K:Extend(GENERAL, function(fam, out)
    local r = raidCount(fam)
    for _, t in ipairs({ { "gr1", 1 }, { "gr10", 10 }, { "gr25", 25 }, { "gr50", 50 } }) do if r >= t[2] then give(out, t[1]) end end
    local d = clearCount(fam)
    if d >= 25 then give(out, "dc25") end
    if d >= 50 then give(out, "dc50") end
    if pollCount(fam) >= 5 then give(out, "voice") end
    if rsvpCount(fam) >= 10 then give(out, "calreg") end
    if #fam.keys >= 4 then give(out, "hats") end
    if onDiscord(fam) then give(out, "disc") end
    if mentored(fam) >= 1 then give(out, "mentorl") end
end)

----------------------------------------------------------------------
-- Full sets: every everyday keepsake of one festival
----------------------------------------------------------------------
K.SETS = {}
local SKIP_FEST = { ["Guild events"] = true, Secrets = true }
local NOT_IN_SET = { wvshelf = true, wvearly = true, wvlate = true }   -- multi-year, or ones that rule each other out in a single year

function K:EnsureSets()
    if K._setsBuilt then return end
    K._setsBuilt = true
    local byFest = {}
    for _, c in ipairs(K.CATALOG) do
        if not c.isSet and not c.give and not c.egg and c.rarity ~= "legendary" and not NOT_IN_SET[c.id] then
            local f = K.festOf(c)
            if f and K.FEST_RANK[f] and not SKIP_FEST[f] then
                byFest[f] = byFest[f] or {}
                byFest[f][#byFest[f] + 1] = c.id
            end
        end
    end
    local add = {}
    for _, fest in ipairs(K.FESTS) do
        local ids = byFest[fest]
        if ids and #ids >= 3 then
            local sid = "set_" .. (fest:lower():gsub("[^%w]+", ""))
            local c = { id = sid, name = fest .. " Full Set", cat = "seasonal", rarity = "epic", icon = "ks_shelf", src = fest,
                flavor = "Every last one, and not a duplicate in sight.",
                how = "Collect all " .. #ids .. " everyday " .. fest .. " keepsakes (not the ones handed out, secret or legendary).",
                isSet = true, members = ids }
            add[#add + 1] = c
            K.SETS[#K.SETS + 1] = c
        end
    end
    K:Extend(add)
end

-- A set is owned once every member is (worked out after all the other sources, so none is missed).
local function applySets(out)
    -- the collection milestones count what is held after every other source has spoken
    local have, ats = 0, {}
    for id, rec in pairs(out) do
        if K.BY_ID[id] and not META[id] then have = have + 1; if rec.at then ats[#ats + 1] = rec.at end end
    end
    table.sort(ats)
    for id, need in pairs(META) do
        if not out[id] and have >= need then out[id] = { at = ats[need] } end
    end
    for _, st in ipairs(K.SETS) do
        if not out[st.id] then
            local at, all = 0, true
            for _, id in ipairs(st.members) do
                local rec = out[id]
                if not rec then all = false break end
                if (rec.at or 0) > at then at = rec.at end
            end
            if all then out[st.id] = { at = at > 0 and at or nil } end
        end
    end
end

-- Make sure the sets exist before anyone asks what is owned; note festival years for my own family now and then.
local baseOwned = K.Owned
local inNote, lastNote = false, -1e9
function K:Owned(name, ...)
    if not K._setsBuilt then pcall(K.EnsureSets, K) end
    local out = baseOwned(self, name, ...)
    applySets(out)
    if not inNote then
        local t = GetTime and GetTime() or 0
        if t - lastNote > 600 and (not name or low(name) == (low(K.me()) or "")) then
            lastNote = t
            inNote = true
            pcall(K.NoteYears, K, out)
            inNote = false
        end
    end
    return out
end

----------------------------------------------------------------------
-- Festival-year tiers: a seasonal keepsake you still hold when a festival comes round again goes up a tier
----------------------------------------------------------------------
local FEST_MONTHS = {
    ["Winter Veil"] = { [12] = true, [1] = true }, ["Outlaws' New Year"] = { [12] = true, [1] = true },
    ["Love Is in the Air"] = { [2] = true }, ["Lunar New Year"] = { [1] = true, [2] = true },
    ["Outlaws' Egg Hunt"] = { [3] = true, [4] = true }, ["Children's Week"] = { [5] = true },
    ["Midsummer"] = { [6] = true, [7] = true }, ["Brewfest"] = { [9] = true, [10] = true },
    ["Hallow's End"] = { [10] = true }, ["Pilgrim's Bounty"] = { [11] = true },
}
function K:NoteYears(owned)
    local d = db()
    local who = low(K.me())
    if not (d and who and owned) then return end
    local m, y = tonumber(date("%m")), tonumber(date("%Y"))
    d.keepsakeYears = d.keepsakeYears or {}
    local mine = d.keepsakeYears[who]
    for id, rec in pairs(owned) do
        local c = K.BY_ID[id]
        if c and rec and not c.give and not c.isSet and not c.egg then
            local months = FEST_MONTHS[K.festOf(c)]
            if months and months[m] then
                mine = mine or {}
                d.keepsakeYears[who] = mine
                mine[id] = mine[id] or {}
                mine[id][y] = true
            end
        end
    end
end
-- The number of festival years I have kept this one through (my own collection only).
function K:TierOf(id)
    local d = db()
    local t = d and d.keepsakeYears and d.keepsakeYears[low(K.me()) or ""]
    t = t and t[id]
    if type(t) ~= "table" then return 0, {} end
    local years = {}
    for y in pairs(t) do years[#years + 1] = y end
    table.sort(years)
    return #years, years
end

----------------------------------------------------------------------
-- Progress toward a locked keepsake: current, goal
----------------------------------------------------------------------
local function joinedAt(fam)
    local joined
    if fam.shorts[(K.me() or ""):lower()] and GuildOS.MyEarliestJoin then
        local ok, t = pcall(GuildOS.MyEarliestJoin, GuildOS); joined = ok and t or nil
    end
    local e = E()
    if not joined and e and e.JoinedAt then local ok, t = pcall(e.JoinedAt, e, fam.main); joined = ok and t or nil end
    return joined
end
local function days(fam)
    local j = joinedAt(fam)
    if not j then return nil end
    return math.max(0, math.floor((now() - j) / DAY))
end
local function snow(fam)
    local WV = GuildOS.WinterVeil
    local ok, s = false, nil
    if WV and WV.Store then ok, s = pcall(WV.Store, WV) end
    local thrown, hit = 0, 0
    if ok and type(s) == "table" then
        for k in pairs(fam.shorts) do
            local st = s.snowers and s.snowers[k]
            if st then thrown = thrown + (tonumber(st.t) or 0); hit = hit + (tonumber(st.h) or 0) end
        end
    end
    return thrown, hit
end
local function uniqueCount(tbl, fam)
    local seen, n = {}, 0
    for k in pairs(fam.shorts) do
        for id in pairs((tbl and tbl[k]) or {}) do if not seen[id] then seen[id] = true; n = n + 1 end end
    end
    return n
end
local function clears(fam)
    local j = GuildOS.db and GuildOS.db.journal
    local n = 0
    for _, e in pairs((j and j.entries) or {}) do
        if type(e) == "table" and e.type == "dungeon.clear" and fam.shorts[low(e.subjectKey) or ""] then n = n + 1 end
    end
    return n
end

K.PROGRESS = {
    seal = function(f) return days(f), 30 end, medal = function(f) return days(f), 90 end,
    ann100 = function(f) return days(f), 100 end, ann180 = function(f) return days(f), 180 end,
    yearbanner = function(f) return days(f), 365 end, ann2y = function(f) return days(f), 730 end,
    wvmitten = function(f) local t = snow(f); return t, 25 end,
    wvshield = function(f) local _, h = snow(f); return h, 15 end,
    map = function(f) return clears(f), 10 end,
    gr1 = function(f) return raidCount(f), 1 end, gr10 = function(f) return raidCount(f), 10 end,
    gr25 = function(f) return raidCount(f), 25 end, gr50 = function(f) return raidCount(f), 50 end,
    dc25 = function(f) return clearCount(f), 25 end, dc50 = function(f) return clearCount(f), 50 end,
    voice = function(f) return pollCount(f), 5 end, calreg = function(f) return rsvpCount(f), 10 end,
    hats = function(f) return #f.keys, 4 end,
    mentorl = function(f) return mentored(f), 1 end,
    monocle = function(f) local e = E(); local d = e and e.DB and e:DB(); return uniqueCount(d and d.keepsakeRated, f), 5 end,
    mnpop = function(f) local e = E(); local d = e and e.DB and e:DB(); return uniqueCount(d and d.keepsakeSeen, f), 1 end,
    mnreel = function(f) local e = E(); local d = e and e.DB and e:DB(); return uniqueCount(d and d.keepsakeSeen, f), 5 end,
    mngold = function(f) local e = E(); local d = e and e.DB and e:DB(); return uniqueCount(d and d.keepsakeSeen, f), 10 end,
    mnstar = function(f) local e = E(); local d = e and e.DB and e:DB(); return uniqueCount(d and d.keepsakeSeen, f), 20 end,
}

-- cur, goal for a keepsake the person does not have yet, or nil when there is nothing to count.
function K:ProgressOf(id, name)
    local c = K.BY_ID[id]
    if not c or c.egg then return nil end
    if c.isSet then
        local owned = self:Owned(name)
        local n = 0
        for _, m in ipairs(c.members) do if owned[m] then n = n + 1 end end
        return n, #c.members
    end
    if META[id] then
        local have = 0
        for oid in pairs(self:Owned(name)) do if K.BY_ID[oid] and not META[oid] then have = have + 1 end end
        return math.min(have, META[id]), META[id]
    end
    local fn = K.PROGRESS[id]
    if not fn then return nil end
    local ok, cur, goal = pcall(fn, self:Family(name))
    if not ok or not cur or not goal then return nil end
    return math.min(cur, goal), goal
end

-- Extra lines on a keepsake tooltip: progress when locked, the tier when I hold a seasonal one, the set's members.
local baseTip = K.FillTooltip
function K:FillTooltip(tt, id, rec, owner)
    local viewing = owner or K.tipWho
    K.tipWho = nil
    baseTip(self, tt, id, rec, owner)
    pcall(function()
        local c = K.BY_ID[id]
        if not c then return end
        local meL = low(K.me()) or ""
        local subject = viewing or K.me()
        local mine = low(subject) == meL
        if not rec then
            local cur, goal = self:ProgressOf(id, subject)
            if cur and goal then tt:AddLine("Progress: " .. cur .. " / " .. goal, 1, 0.82, 0.2) end
        end
        if rec and mine and not c.give and not c.isSet then
            local n, years = self:TierOf(id)
            if n >= 2 then tt:AddLine("Tier " .. n .. ": kept through " .. n .. " festival years (" .. table.concat(years, ", ") .. ")", 0.6, 0.9, 1, true) end
        end
        if c.isSet then
            local owned = self:Owned(subject)
            for _, m in ipairs(c.members) do
                local mc = K.BY_ID[m]
                if mc then
                    if owned[m] then tt:AddLine("  " .. mc.name, 0.4, 1, 0.4) else tt:AddLine("  " .. mc.name, 0.6, 0.6, 0.6) end
                end
            end
        end
    end)
end

----------------------------------------------------------------------
-- Numbers: owned, rare or better, sets, and the guild standing
----------------------------------------------------------------------
function K:Stats(name)
    local owned = self:Owned(name)
    local n, total = self:Count(name)
    local rare, setsDone = 0, 0
    for id, rec in pairs(owned) do
        local c = K.BY_ID[id]
        if c then
            if (K.RARITY_ORDER[self:RarityOf(id, rec)] or 1) >= 3 then rare = rare + 1 end
            if c.isSet then setsDone = setsDone + 1 end
        end
    end
    return n, total, rare, setsDone, #K.SETS
end

-- Where I stand among the guild's collections. Worked through in small steps so nothing hitches; kept ten minutes.
function K:GuildRank(cb)
    local c = K._rank
    local t = GetTime and GetTime() or 0
    if c and t - c.t < 600 then cb(c) return end
    K._rankCbs = K._rankCbs or {}
    K._rankCbs[#K._rankCbs + 1] = cb
    if K._ranking then return end
    local snap = GuildOS.RosterSnapshot and GuildOS:RosterSnapshot()
    local rows = snap and snap.rows or {}
    if #rows == 0 then K._rankCbs = {} return end
    K._ranking = true
    local fams, seen, myMain = {}, {}, nil
    local meFam = self:Family(K.me())
    myMain = (meFam.main or K.me() or ""):lower()
    for i = 1, #rows do
        local nm = short(rows[i].name)
        if nm then
            local f = self:Family(nm)
            local key = (f.main or nm):lower()
            if not seen[key] then seen[key] = true; fams[#fams + 1] = nm end
        end
    end
    local mine = self:Count(K.me())
    local idx, ahead = 1, 0
    local function step()
        local last = math.min(#fams, idx + 14)
        for i = idx, last do
            local ok, n = pcall(function() return (K:Count(fams[i])) end)
            if ok and n and n > mine then ahead = ahead + 1 end
        end
        idx = last + 1
        if idx <= #fams then C_Timer.After(0.05, step) return end
        K._ranking = false
        local res = { t = GetTime and GetTime() or 0, of = #fams, ahead = ahead, mine = mine }
        res.top = math.max(1, math.ceil(100 * (ahead + 1) / math.max(1, #fams)))
        K._rank = res
        local list = K._rankCbs; K._rankCbs = {}
        for _, f in ipairs(list) do pcall(f, res) end
    end
    C_Timer.After(0.1, step)
end

----------------------------------------------------------------------
-- Share line for chat
----------------------------------------------------------------------
function K:ShareText()
    local me = K.me()
    local n, total, rare, setsDone, setsTotal = self:Stats(me)
    local owned = self:Owned(me)
    local bestId, bestRec, bestO, bestAt = nil, nil, 0, 0
    for id, rec in pairs(owned) do
        if K.BY_ID[id] and not K.BY_ID[id].egg then
            local o = K.RARITY_ORDER[self:RarityOf(id, rec)] or 1
            local at = rec.at or 0
            if o > bestO or (o == bestO and at > bestAt) then bestId, bestRec, bestO, bestAt = id, rec, o, at end
        end
    end
    local s = "My OutlawOS keepsakes: " .. n .. "/" .. total
    if rare > 0 then s = s .. ", " .. rare .. " rare or better" end
    if setsTotal > 0 then s = s .. ", " .. setsDone .. "/" .. setsTotal .. " full sets" end
    if bestId then s = s .. ". Rarest: " .. self:LinkText(bestId, bestRec) end
    return s
end
function K:InsertText(text)
    local inserted = false
    if ChatFrameUtil and ChatFrameUtil.InsertLink then inserted = ChatFrameUtil.InsertLink(text) and true or false
    elseif ChatEdit_InsertLink then inserted = ChatEdit_InsertLink(text) and true or false end
    if not inserted and ChatFrame_OpenChat then ChatFrame_OpenChat(text) end
end
function K:Share() self:InsertText(self:ShareText()) end

----------------------------------------------------------------------
-- Roster hover line
----------------------------------------------------------------------
function K:TipLine(name)
    local n, total = self:Count(name)
    if n <= 0 then return nil end
    local line = "Keepsakes: " .. n .. " / " .. total
    local names = {}
    for _, it in ipairs(self:ShowcaseOf(name)) do
        local c = K.BY_ID[it.id]
        if c then names[#names + 1] = c.name end
    end
    if #names > 0 then line = line .. "  (" .. table.concat(names, ", ") .. ")" end
    return line
end

----------------------------------------------------------------------
-- Award history (officers and Event Organizers)
----------------------------------------------------------------------
local function logEntry(e)
    local d = db()
    if not d then return end
    d.keepsakeLog = d.keepsakeLog or {}
    local l = d.keepsakeLog
    l[#l + 1] = e
    while #l > 300 do table.remove(l, 1) end
end
local baseWrite = K._Write
function K:_Write(proper, id, note, by)
    local ok, why = baseWrite(self, proper, id, note, by)
    if ok then logEntry({ at = now(), who = proper, id = id, by = by, note = note, kind = "give" }) end
    return ok, why
end
local baseTake = K.TakeBack
function K:TakeBack(name, id)
    local ok, why = baseTake(self, name, id)
    if ok then
        local M = GuildOS.Mentorship
        local m = M and M.Member and M:Member(tostring(name))
        logEntry({ at = now(), who = m and m.name or tostring(name), id = id, by = K.me(), kind = "take" })
    end
    return ok, why
end

function K:HistoryLines(limit)
    local items, seen = {}, {}
    for who, list in pairs(self:Awards()) do
        if type(list) == "table" then
            for id, a in pairs(list) do
                if type(a) == "table" and K.BY_ID[id] then
                    items[#items + 1] = { at = tonumber(a.at) or 0, who = who, id = id, by = a.by, note = a.note, kind = "give" }
                    seen[tostring(who):lower() .. "|" .. id .. "|" .. (tonumber(a.at) or 0)] = true
                end
            end
        end
    end
    local d = db()
    for li, e in ipairs((d and d.keepsakeLog) or {}) do
        if type(e) == "table" and K.BY_ID[e.id] then
            local key = tostring(e.who):lower() .. "|" .. e.id .. "|" .. (tonumber(e.at) or 0)
            if e.kind == "take" or not seen[key] then
                items[#items + 1] = { at = tonumber(e.at) or 0, n = li, who = e.who, id = e.id, by = e.by, note = e.note, kind = e.kind }
            end
        end
    end
    table.sort(items, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return (a.n or 0) > (b.n or 0)
    end)
    local out = {}
    for i = 1, math.min(#items, limit or 60) do
        local it = items[i]
        local nm = K.BY_ID[it.id].name
        local when = it.at > 0 and date("%b %d %H:%M", it.at) or "earlier"
        local line
        if it.kind == "take" then
            line = when .. "  " .. tostring(it.by or "?") .. " took back " .. nm .. " from " .. tostring(it.who)
        else
            line = when .. "  " .. tostring(it.by or "?") .. " gave " .. nm .. " to " .. tostring(it.who)
            if it.note and it.note ~= "" then line = line .. "  (" .. it.note .. ")" end
        end
        out[#out + 1] = line
    end
    return out
end
function K:ShowHistory()
    local lines = self:HistoryLines(80)
    if #lines == 0 then lines = { "Nothing handed out yet." } end
    local e = E()
    if e and e.TextPopup then
        e:TextPopup("Keepsake history", "Newest first. To undo one, use Take back in Award keepsake.", table.concat(lines, "\n"))
    else
        for _, l in ipairs(lines) do GuildOS:Print(l) end
    end
end

-- build the sets once everything has been added to the catalog
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function() pcall(K.EnsureSets, K) end)
