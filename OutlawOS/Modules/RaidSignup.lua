----------------------------------------------------------------------
-- OutlawOS - Raid sign-up (EKO patch)
-- One guild-wide "Sign up for raids" screen, for the weeks before the cores have leaders. A member picks
-- a role, the days and times they can make, and a note; everyone sees the list and which days suit most
-- people. Each member's own client sends their entry on the "raidsign" sync domain, and the entry is
-- filed under the name of whoever sent it, so nobody can sign another player up.
----------------------------------------------------------------------
local RS = {}
GuildOS.RaidSignup = RS

local C = GuildOS.Colors
local WHITE8 = "Interface\\Buttons\\WHITE8x8"

RS.DAYS  = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
RS.TIMES = { "Morning", "Afternoon", "Evening", "Late night" }   -- bits 1, 2, 4, 8 (server time of the guild: Eastern)
RS.ROLE_ORDER = { "tank", "healer", "mdps", "rdps" }
local PRUNE_AFTER = 45 * 86400

local function now() return GetServerTime and GetServerTime() or time() end
local function short(n) return (tostring(n or ""):match("^([^-]+)")) or "" end

local function store()
    local db = GuildOS.db
    if not db then return nil end
    db.raidSignup = db.raidSignup or {}
    return db.raidSignup
end

local function bitList(mask, names)
    local out = {}
    for i = 1, #names do
        if math.floor((mask or 0) / 2 ^ (i - 1)) % 2 == 1 then out[#out + 1] = names[i] end
    end
    return out
end
function RS:HasBit(mask, i) return math.floor((mask or 0) / 2 ^ (i - 1)) % 2 == 1 end
function RS:DaysText(mask)
    local n = #bitList(mask, RS.DAYS)
    if n == 7 then return "Any day" end
    if n == 0 then return "-" end
    return table.concat(bitList(mask, RS.DAYS), " ")
end
function RS:TimesText(mask, full)
    local n = #bitList(mask, RS.TIMES)
    if n == 4 then return "Any time" end
    if n == 0 then return "-" end
    if full then return table.concat(bitList(mask, { "Morning", "Afternoon", "Evening", "Late night" }), "/") end
    return table.concat(bitList(mask, { "AM", "PM", "Eve", "Late" }), "/")
end

-- A clean entry from whatever came over the wire, or nil.
-- allowGuild: the entry came by the alliance and may name the guild it is from (a guildmate's own entry never does).
local function clean(e, name, allowGuild)
    if type(e) ~= "table" or type(name) ~= "string" or name == "" then return nil end
    local rev = tonumber(e.rev)
    if not rev or rev <= 0 or rev > now() + 3600 then return nil end
    local out = { name = name, rev = rev }
    if e.removed then out.removed = true; return out end
    out.role = (e.role == "tank" or e.role == "healer" or e.role == "mdps" or e.role == "rdps") and e.role or "rdps"
    out.role2 = (e.role2 == "tank" or e.role2 == "healer" or e.role2 == "mdps" or e.role2 == "rdps") and e.role2 ~= out.role and e.role2 or nil
    out.class = type(e.class) == "string" and e.class:sub(1, 16):upper() or nil
    out.spec = type(e.spec) == "string" and e.spec:gsub("[|%c]", ""):sub(1, 20) or ""
    out.note = type(e.note) == "string" and e.note:gsub("[|%c]", ""):sub(1, 60) or ""
    out.days = math.max(0, math.min(127, math.floor(tonumber(e.days) or 0)))
    out.times = math.max(0, math.min(15, math.floor(tonumber(e.times) or 0)))
    out.ilvl = math.max(0, math.min(999, math.floor(tonumber(e.ilvl) or 0)))
    out.level = math.max(0, math.min(100, math.floor(tonumber(e.level) or 0)))
    -- 1.51.62: made on the alliance raid page (so the guild's own alliance sign-ups show there too).
    if e.ally then out.ally = true end
    if allowGuild and type(e.guild) == "string" then
        local g = e.guild:gsub("[|%c]", ""):sub(1, 40)
        if g ~= "" then out.guild = g end
    end
    return out
end

local function changed()
    if RS.frame and RS.frame:IsShown() and RS.Refresh then GuildOS:SafeCall(function() RS:Refresh() end) end
    if GuildOS.DashboardRefresh then GuildOS:SafeCall(GuildOS.DashboardRefresh) end
    if RS.panelRefresh then GuildOS:SafeCall(RS.panelRefresh) end
end

local function put(e)
    local s = store()
    if not s or not e then return false end
    local cur = s[e.name]
    if cur and (cur.rev or 0) >= e.rev then return false end
    s[e.name] = e
    return true
end

function RS:Mine()
    local s = store()
    local e = s and s[short(UnitName("player"))]
    if e and not e.removed then return e end
    return nil
end

-- Everyone who is signed up, name order.
-- Older sign-ups were saved under the first word of a character's name ("Asbel" for "Asbel Greydawn"), so the
-- same person was listed twice and the short one looked like someone outside the guild. A one-word sign-up that
-- matches exactly one guild member (the same first word and class) is read as that member. If the member also has
-- a sign-up of their own the newer of the two is kept. The stored sign-ups are left as they are.
local firstMap, firstMapAt
local function firstWordMap()
    local t = GetTime and GetTime() or 0
    if firstMap and firstMapAt and t - firstMapAt < 10 then return firstMap end
    local map = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        if full then
            local sh = short(full)
            local first = (sh:match("^(%S+)") or sh):lower()
            if sh:find(" ", 1, true) then
                local k = first .. "|" .. (classFile or "")
                map[k] = map[k] and "ambiguous" or sh
            end
        end
    end
    firstMap, firstMapAt = map, t
    return map
end

-- 1.51.62: who is in the guild now, when the client has the whole roster (every row read). nil while it is
-- loading or cut short, so nobody disappears on a half-read roster.
local onRoster, onRosterAt
local function guildNow()
    local t = GetTime and GetTime() or 0
    if onRoster and onRosterAt and t - onRosterAt < 10 then return onRoster end
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    if n == 0 then return nil end
    local set = { full = {}, first = {} }
    for i = 1, n do
        local full, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        if not full then return nil end
        local sh = short(full)
        set.full[sh:lower()] = true
        set.first[(sh:match("^(%S+)") or sh):lower() .. "|" .. (classFile or "")] = true
    end
    onRoster, onRosterAt = set, t
    return set
end

-- Whether a sign-up's character is still in the guild (true when the roster isn't known).
function RS:StillInGuild(e)
    local g = guildNow()
    if not g or not e or not e.name then return true end
    local nm = tostring(e.name):lower()
    if g.full[nm] then return true end
    return g.first[((nm:match("^(%S+)") or nm)) .. "|" .. (e.class or "")] == true
end

-- Every sign-up of a character still in the guild: one who left drops off the list, the summaries and the
-- copied text by itself (the stored sign-up stays, so it comes back if they rejoin).
function RS:List()
    local s, out = store(), {}
    local map = firstWordMap()
    local byName = {}
    for _, e in pairs(s or {}) do
        if not e.removed then
            local item = e
            if not e.name:find(" ", 1, true) then
                local full = map[e.name:lower() .. "|" .. (e.class or "")]
                if full and full ~= "ambiguous" then
                    item = {}
                    for k, v in pairs(e) do item[k] = v end
                    item.name = full
                end
            end
            local cur = byName[item.name]
            if not cur or (item.rev or 0) > (cur.rev or 0) then byName[item.name] = item end
        end
    end
    for _, e in pairs(byName) do
        if self:StillInGuild(e) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Day counts, role counts and the total.
function RS:Summary()
    local days, roles, total = {}, { tank = 0, healer = 0, mdps = 0, rdps = 0 }, 0
    for i = 1, 7 do days[i] = 0 end
    for _, e in ipairs(self:List()) do
        total = total + 1
        roles[e.role] = (roles[e.role] or 0) + 1
        for i = 1, 7 do if self:HasBit(e.days, i) then days[i] = days[i] + 1 end end
    end
    return days, roles, total
end

-- The days that suit the most people, best first ("Sat 14, Fri 12, Sun 11").
function RS:BestDays(n)
    local days = self:Summary()
    local order = {}
    for i = 1, 7 do if days[i] > 0 then order[#order + 1] = i end end
    table.sort(order, function(a, b) if days[a] ~= days[b] then return days[a] > days[b] end return a < b end)
    local out = {}
    for i = 1, math.min(n or 3, #order) do out[#out + 1] = string.format("%s %d", RS.DAYS[order[i]], days[order[i]]) end
    return table.concat(out, ", ")
end

-- This character's own details, to fill the form: class, level, equipped item level, a spec name if known.
function RS:Me()
    local _, cls = UnitClass("player")
    local ilvl = 0
    if GetAverageItemLevel then
        local ok, _, eq = pcall(GetAverageItemLevel)
        if ok and tonumber(eq) then ilvl = math.floor(tonumber(eq)) end
    end
    local spec = ""
    pcall(function()
        local key = GuildOS:GetPlayerKey(UnitName("player"), GetRealmName())
        local lbl = GuildOS.SpecChecker and GuildOS.SpecChecker:GetSpecLabel(key)
        if type(lbl) == "string" and not lbl:find("|", 1, true) then spec = lbl:sub(1, 20) end
    end)
    return cls, UnitLevel("player") or 0, ilvl, spec
end

local function publish(action, data, prio)
    if GuildOS.SyncService then GuildOS.SyncService:Publish("raidsign", action, data, { priority = prio or "NORMAL" }) end
end
-- For Modules/AllianceRaids.lua: the sign-ups of other guilds in the alliance are filed in this same list.
RS._clean, RS._put, RS._changed, RS._publish = clean, put, changed, publish

-- Save this character's sign-up and send it to the guild.
function RS:Save(f)
    local cls, level, ilvl = self:Me()
    local e = clean({
        rev = now(), role = f.role, role2 = f.role2, class = cls, spec = f.specBox and f.specBox:GetText() or "",
        note = f.noteBox and f.noteBox:GetText() or "", days = f.days or 0, times = f.times or 0,
        ilvl = ilvl, level = level,
    }, short(UnitName("player")))
    if not e then return false end
    put(e)
    publish("set", { e = e })
    changed()
    return true
end

function RS:Remove()
    local name = short(UnitName("player"))
    local e = { name = name, rev = now(), removed = true }
    put(e)
    publish("set", { e = e })
    changed()
end

-- One line per signed-up character, to paste into Discord.
function RS:CopyText()
    local lines = { "Raid sign-ups (" .. #self:List() .. ")" }
    local CM = GuildOS.CoreManager
    for _, e in ipairs(self:List()) do
        local role = CM and CM.ROLE_LABELS and CM.ROLE_LABELS[e.role] or e.role
        if e.role2 and CM and CM.ROLE_LABELS then role = role .. " (or " .. CM.ROLE_LABELS[e.role2] .. ")" end
        local cls = e.class and ((e.class:sub(1, 1) .. e.class:sub(2):lower())) or "?"
        lines[#lines + 1] = string.format("%s - %s%s - %s - %s - %s%s%s", e.name, cls,
            (e.spec ~= "" and (" " .. e.spec) or ""), role, self:DaysText(e.days), self:TimesText(e.times, true),
            e.ilvl > 0 and (" - ilvl " .. e.ilvl) or "", e.note ~= "" and (" - " .. e.note) or "")
    end
    local best = self:BestDays(3)
    if best ~= "" then lines[#lines + 1] = "Best days: " .. best end
    return table.concat(lines, "\n")
end


----------------------------------------------------------------------
-- Online, attendance and officer notes (read-side helpers)
----------------------------------------------------------------------
local onlineCache, onlineAt = {}, 0
function RS:OnlineSet()
    local t = GetTime and GetTime() or 0
    if t - onlineAt < 15 and next(onlineCache) then return onlineCache end
    onlineAt = t
    onlineCache = {}
    for i = 1, GetNumGuildMembers() or 0 do
        local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
        if name and isOnline then onlineCache[short(name)] = true end
    end
    -- You are online by definition, whatever the roster has read so far.
    onlineCache[short(UnitName("player"))] = true
    return onlineCache
end

local function keyOf(name)
    local ok, key = pcall(function()
        return GuildOS:RealmBound() and GuildOS:KeyOfRosterName(name) or GuildOS:GetPlayerKey(name)
    end)
    return ok and key or nil
end
RS.KeyOf = keyOf

-- What the raid attendance system knows about a character: the share of guild raids they were in, how many,
-- how many of the latest raids they missed in a row, and whether they were in the most recent guild raid.
-- Nil when they have no raid on record.
function RS:Attendance(name, lastSession)
    local RT = GuildOS.RaidTracker
    local key = keyOf(name)
    if not (RT and key and GuildOS.db and GuildOS.db.raidTracker) then return nil end
    local ok, out = pcall(function()
        local att = RT:GetAttendance(key)
        if not att or (att.raids or 0) == 0 then return nil end
        local r = { pct = RT:GetAttendancePercent(key), raids = att.raids, last = att.lastRaid or 0,
                    missed = RT:GetMissedStreak(key, nil, 5) }
        if lastSession then r.inLast = lastSession.players and lastSession.players[key] and true or false end
        return r
    end)
    return ok and out or nil
end

function RS:LastRaid()
    local RT = GuildOS.RaidTracker
    if not (RT and GuildOS.db and GuildOS.db.raidTracker) then return nil end
    local ok, list = pcall(function() return RT:GetRecentSessions(1, false, true) end)
    local s = ok and list and list[1]
    return s and s.data or nil
end

-- Officers' private notes on sign-ups: shared between officers only, as the strikes are.
local function EKOmod() return GuildOS.EKO end
function RS:Notes()
    if not GuildOS:IsOfficer() then return {} end
    local E = EKOmod()
    local db = E and E.DB and E:DB()
    local rec = db and db.shared and db.shared.raidnotes
    return rec and rec.data or {}
end
function RS:SetNote(name, text)
    local E = EKOmod()
    if not (E and E.SetShared and GuildOS:IsOfficer()) then return false end
    local map = {}
    for k, v in pairs(self:Notes()) do map[k] = v end
    text = tostring(text or ""):gsub("[|%c]", " "):sub(1, 120)
    map[name] = (text ~= "" and text) or nil
    return E:SetShared("raidnotes", map)
end

function RS:CanManage()
    local CM = GuildOS.CoreManager
    return GuildOS:IsOfficer() or (CM and CM.IsRaidLeader and CM:IsRaidLeader()) or false
end

-- Put these sign-ups on a core's roster. Returns how many went on.
function RS:AddToCore(names, coreName)
    local CM = GuildOS.CoreManager
    if not (CM and CM.AddToRoster and self:CanManage()) then return 0 end
    local s, n = store() or {}, 0
    -- 1.51.62: the list shows an old one-word sign-up under the full name ("Bakron" as "Bakron Prime"), so
    -- look the picked name up in the list as well as in the store.
    local shown = {}
    for _, x in ipairs(self:List()) do shown[x.name] = x end
    for _, name in ipairs(names) do
        local e = shown[name] or s[name]
        local key = keyOf(e and e.name or name)
        if e and not e.removed and key then
            local ok = CM:AddToRoster(key, { name = e.name, class = e.class or "WARRIOR", role = e.role, note = e.guild and ("Raid sign-up, " .. e.guild) or "From the raid sign-up" }, coreName)
            if ok then n = n + 1 end
        end
    end
    return n
end


----------------------------------------------------------------------
-- Reviews (officers and raid leaders): a status and a note on each sign-up, for the Applications tab
----------------------------------------------------------------------
RS.STATUSES = { "new", "accepted", "waitlist", "declined" }
RS.STATUS_LABEL = { new = "New", accepted = "Accepted", waitlist = "Waitlist", declined = "Declined" }
local function reviews()
    local db = GuildOS.db
    if not db then return nil end
    db.raidReview = db.raidReview or {}
    return db.raidReview
end
function RS:Review(name) local r = reviews(); return r and r[name] or nil end
function RS:StatusOf(name) local e = self:Review(name); return e and e.status or "new" end

local function cleanReview(e, name)
    if type(e) ~= "table" or type(name) ~= "string" or name == "" or #name > 24 then return nil end
    local rev = tonumber(e.rev)
    if not rev or rev <= 0 or rev > now() + 3600 then return nil end
    local status = e.status
    if not RS.STATUS_LABEL[status] then return nil end
    local note = type(e.note) == "string" and e.note:gsub("[|%c]", " "):sub(1, 120) or ""
    return { name = name, status = status, note = note, rev = rev, by = type(e.by) == "string" and e.by:sub(1, 24) or "" }
end

function RS:SetReview(name, status, note)
    if not self:CanManage() then return false end
    local e = cleanReview({ rev = now(), status = status, note = note, by = short(UnitName("player")) }, name)
    local r = reviews()
    if not (e and r) then return false end
    r[name] = e
    publish("review", { e = e })
    changed()
    return true
end

----------------------------------------------------------------------
-- Sync
----------------------------------------------------------------------
-- "Refresh list": ask the guild for every sign-up, not just the ones newer than our newest. The login
-- ask only fetches newer entries, so a name older than our own newest one would never arrive.
local function countSignups()
    local n = 0
    for _, e in pairs(store() or {}) do if not e.removed then n = n + 1 end end
    return n
end
local lastAsk = 0
function RS:AskForList()
    if not IsInGuild() then return false end
    local t = GetTime and GetTime() or 0
    if lastAsk > 0 and t - lastAsk < 60 then
        GuildOS:Print("Raid sign-ups: asked less than a minute ago, give it a moment.")
        return false
    end
    lastAsk = t
    local before = countSignups()
    publish("ask", { since = 0 }, "NORMAL")
    GuildOS:Print("Raid sign-ups: asking the guild for the full list. Any member who is online and has it answers within a few seconds.")
    C_Timer.After(14, function()
        GuildOS:SafeCall(function()
            local after = countSignups()
            if after > before then
                GuildOS:Print(string.format("Raid sign-ups: %d new name(s) arrived, %d on the list now.", after - before, after))
            else
                GuildOS:Print(string.format("Raid sign-ups: nothing new arrived, %d on the list. Nobody online may have a longer list right now.", after))
            end
        end)
    end)
    return true
end

local askedAt, ansSeen = {}, {}
local function isResponder(name)
    local CM = GuildOS.CoreManager
    return GuildOS:IsOfficerByName(name) or (CM and CM.IsRaidLeaderByName and CM:IsRaidLeaderByName(name)) or false
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.raidsign = true
    GuildOS.SyncService:On("raidsign", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" then return end
        local who = short(sender)
        if who == "" then return end
        local act = env.act
        if act == "set" then
            -- Filed under the sender's own name, whatever the entry says.
            local e = clean(d.e, who)
            if e and put(e) then changed() end
        elseif act == "ans" then
            if type(d.list) ~= "table" then return end
            local me = short(UnitName("player"))
            -- Someone answered this player's ask: the members still waiting to answer it stand down.
            if type(d.to) == "string" then ansSeen[short(d.to)] = GetTime and GetTime() or 0 end
            -- An officer or raid leader's list is trusted. Any other member only relays: it can fill in
            -- names this game does not have yet, never change or remove one, and never touch this
            -- player's own entry, so a relay cannot be used to sign somebody up or take them off.
            local trusted = isResponder(sender)
            local s0 = store() or {}
            local any = false
            for i = 1, math.min(#d.list, 12) do
                local row = d.list[i]
                if type(row) == "table" then
                    local e = clean(row, type(row.name) == "string" and row.name:sub(1, 24) or nil, true)
                    if e and short(e.name) == e.name then
                        local ok = trusted or (not e.removed and e.name ~= me and not s0[e.name])
                        if ok and put(e) then any = true end
                    end
                end
            end
            if any then changed() end
        elseif act == "review" then
            -- A review comes from an officer or raid leader, and only an officer or raid leader keeps it.
            if not isResponder(sender) or not RS:CanManage() then return end
            local list = type(d.list) == "table" and d.list or { d.e }
            local r, any = reviews(), false
            for i = 1, math.min(#list, 8) do
                local row = type(list[i]) == "table" and list[i] or nil
                local e = row and cleanReview(row, type(row.name) == "string" and row.name or nil)
                if e and r and (not r[e.name] or r[e.name].rev < e.rev) then r[e.name] = e; any = true end
            end
            if any then changed() end
        elseif act == "ask" then
            -- Every member holds the list and passes it on: officers and raid leaders answer first, other
            -- members a few seconds later and only if nobody has answered yet. That way a new sign-up
            -- keeps travelling from member to member until every officer has it, even when no officer
            -- was online when it was made.
            local me = short(UnitName("player"))
            if who == me then return end
            local responder = isResponder(UnitName("player"))
            local t = GetTime and GetTime() or 0
            if askedAt[who] and t - askedAt[who] < 60 then return end
            askedAt[who] = t
            local since = tonumber(d.since) or 0
            local wait = responder and (1 + math.random() * 7) or (8 + math.random() * 10)
            C_Timer.After(wait, function()
                GuildOS:SafeCall(function()
                    if not responder and (ansSeen[who] or 0) >= t then return end
                    local s, newer = store(), {}
                    for _, e in pairs(s or {}) do
                        if (e.rev or 0) > since and not (e.removed and not responder) then newer[#newer + 1] = e end
                    end
                    if #newer == 0 then return end
                    table.sort(newer, function(a, b) return a.rev < b.rev end)
                    local batch, n = {}, 0
                    local function flush()
                        if #batch == 0 then return end
                        local out = batch
                        n = n + 1
                        C_Timer.After((n - 1) * 1.5, function() publish("ans", { list = out, to = who }, "BULK") end)
                        batch = {}
                    end
                    for i = 1, math.min(#newer, 120) do
                        batch[#batch + 1] = newer[i]
                        if #batch >= 8 then flush() end
                    end
                    flush()
                end)
            end)
        end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(30, function()
        GuildOS:SafeCall(function()
            local s = store()
            if not s or not IsInGuild() then return end
            local newest = 0
            local cut = now() - PRUNE_AFTER
            for k, e in pairs(s) do
                if (e.rev or 0) < cut then s[k] = nil elseif e.rev > newest then newest = e.rev end
            end
            -- An officer or raid leader asks for the whole list, and once more a few minutes later for
            -- anyone who was still logging in: they are the ones who have to end up with every name.
            local lead = isResponder(UnitName("player"))
            publish("ask", { since = lead and 0 or newest }, "NORMAL")
            if lead then
                C_Timer.After(180, function()
                    GuildOS:SafeCall(function() publish("ask", { since = 0 }, "NORMAL") end)
                end)
            end
        end)
    end)
    -- Once a week, a nudge in chat for anyone who has not signed up, or whose sign-up has gone stale.
    C_Timer.After(55, function()
        GuildOS:SafeCall(function()
            local db = GuildOS.db
            if not db or not IsInGuild() then return end
            if (db.raidSignupRemindedAt or 0) > now() - 7 * 86400 then return end
            local mine = RS:Mine()
            if not mine then
                GuildOS:Print("Raid sign-ups are open. Type /outlawos raidsignup to tell us your role, days and times.")
            elseif mine.rev < now() - 21 * 86400 then
                GuildOS:Print("Your raid sign-up is a few weeks old. Type /outlawos raidsignup to check your days and times.")
            else
                return
            end
            db.raidSignupRemindedAt = now()
        end)
    end)
    -- Officers and raid leaders hand their reviews on again, a few at a time, for colleagues who were offline.
    C_Timer.After(95 + math.random() * 40, function()
        GuildOS:SafeCall(function()
            if not RS:CanManage() then return end
            local r, list = reviews(), {}
            for _, e in pairs(r or {}) do list[#list + 1] = e end
            table.sort(list, function(a, b) return a.rev > b.rev end)
            local n = 0
            for i = 1, math.min(#list, 150), 8 do
                local batch = {}
                for j = i, math.min(i + 7, #list) do batch[#batch + 1] = list[j] end
                n = n + 1
                C_Timer.After((n - 1) * 1.5, function() publish("review", { list = batch }, "BULK") end)
            end
        end)
    end)
    -- Send this character's own entry again, so the ones who were offline when it was made get it.
    C_Timer.After(75 + math.random() * 40, function()
        GuildOS:SafeCall(function()
            local mine = RS:Mine()
            if mine then publish("set", { e = mine }, "BULK") end
        end)
    end)
end)

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local FRAME_W, FRAME_H = 660, 780
local ROW_H = 20
-- The Outlaw look (the Sign Up for Raids mockup): same layout, drawn with the art and serif type, the window
-- shown a size larger. Decided when the window is built.
local ART_HEAD = 34   -- room under the title for the eagle crest
local function artOn() return GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.Art.Tex and true or false end
local function artFont(fs, size, kind)
    if artOn() then GuildOS.Art.SetSerif(fs, size + 1, "", kind or "serif") else GuildOS:ApplyFont(fs, size) end
end
local ART_CREAM, ART_INK = { 0.96, 0.92, 0.84 }, { 0.12, 0.08, 0.03 }

local function toggle(parent, label, w, onClick)
    if artOn() then
        local b = CreateFrame("Button", nil, parent)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.lbl = b:CreateFontString(nil, "OVERLAY"); artFont(b.lbl, 10, "serifBold")
        b.lbl:SetPoint("CENTER"); b.lbl:SetText(label)
        b:SetSize(w, 20); b:SetScript("OnClick", onClick)
        function b:SetOn(on)
            self.face:SetTexture(GuildOS.Art.Tex(on and "ld_btn_gold" or "ld_btn_dark"))
            local c = on and ART_INK or ART_CREAM
            self.lbl:SetTextColor(c[1], c[2], c[3]); self.lbl:SetShadowOffset(on and 0 or 1, on and 0 or -1)
        end
        b:SetOn(false)
        return b
    end
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    b.lbl = b:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(b.lbl, 10)
    b.lbl:SetPoint("CENTER")
    b.lbl:SetText(label)
    b:SetSize(w, 20)
    b:SetScript("OnClick", onClick)
    function b:SetOn(on)
        if on then
            self:SetBackdropColor(C.gold.r * 0.45, C.gold.g * 0.4, C.gold.b * 0.15, 1)
            self:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 1)
            self.lbl:SetTextColor(1, 1, 1)
        else
            self:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
            self:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
            self.lbl:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        end
    end
    b:SetOn(false)
    return b
end

local function edit(parent, w, maxLetters)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
    box:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    if artOn() then box:SetBackdropColor(0.015, 0.02, 0.03, 0.95); box:SetBackdropBorderColor(0.85, 0.66, 0.30, 0.85) end
    box:SetSize(w, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters)
    box:SetTextInsets(6, 6, 0, 0)
    artFont(box, 11)
    box:SetTextColor(C.text.r, C.text.g, C.text.b)
    box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    return box
end

-- Columns of the list: key, heading, x, width.
local COLS = {
    { "name", "NAME", 14, 94 }, { "class", "CLASS / SPEC", 112, 116 }, { "role", "ROLE", 232, 96 },
    { "days", "DAYS", 332, 118 }, { "time", "TIME", 454, 80 }, { "att", "ATT", 536, 36 }, { "ilvl", "ILVL", 574, 28 },
}

RS.toggle, RS.edit = toggle, edit

local function build()
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", "GuildOSRaidSignupFrame", UIParent, "BackdropTemplate")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
    -- The popup's background is the caller's (StylePopup only adds the border): without a backdrop
    -- the panel is see-through on the Outlaw theme.
    f:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = UI:Edge(f) })
    f:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.98)
    f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
    UI:StylePopup(f)
    f:Hide()
    table.insert(UISpecialFrames, "GuildOSRaidSignupFrame")
    f.selected, f.sortKey, f.sortDesc = {}, "name", false

    local title = UI:CreateTitle(f, "Sign up for raids", 14)
    title:SetPoint("TOPLEFT", 12, -9)
    local line = UI:CreateSeparator(f)
    line:SetPoint("TOPLEFT", 2, -30)
    line:SetPoint("TOPRIGHT", -2, -30)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -6, -5)
    close:SetScript("OnClick", function() f:Hide() end)

    local function label(text, x, y)
        local fs = f:CreateFontString(nil, "OVERLAY")
        artFont(fs, 10)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
        if artOn() then fs:SetTextColor(ART_CREAM[1], ART_CREAM[2], ART_CREAM[3]) end
        fs:SetText(text)
        return fs
    end

    f.intro = label("One list for the whole guild until the raid cores have leaders. Tell us when you can raid.", 12, -40)
    f.intro:SetWidth(FRAME_W - 24); f.intro:SetJustifyH("LEFT")
    f.me = label("", 12, -58)

    -- Role, and a second role you could cover
    local CM = GuildOS.CoreManager
    local _, cls = UnitClass("player")
    local roles = CM and CM:RolesFor(cls) or { "mdps" }
    if #roles == 0 then roles = { "mdps" } end
    label("Role", 12, -84)
    f.roleBtns, f.role2Btns = {}, {}
    local x = 100
    for _, role in ipairs(roles) do
        local b = toggle(f, CM and CM.ROLE_LABELS[role] or role, 80, function()
            f.role = role
            if f.role2 == role then f.role2 = nil end
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", x, -81)
        f.roleBtns[role] = b
        x = x + 86
    end
    f.role2Lbl = label("Can also play", 12, -112)
    x = 100
    for _, role in ipairs(roles) do
        local b = toggle(f, CM and CM.ROLE_LABELS[role] or role, 80, function()
            f.role2 = (f.role2 == role) and nil or role
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", x, -109)
        f.role2Btns[role] = b
        x = x + 86
    end
    f.role2Hint = label("Optional. A role you could cover if the group needs it.", 100 + #roles * 86, -112)
    f.role2Hint:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)

    -- Spec and gear
    label("Spec", 12, -142)
    f.specBox = edit(f, 170, 20)
    f.specBox:SetPoint("TOPLEFT", 100, -138)
    f.gear = label("", 290, -142)

    -- Days
    label("Days", 12, -172)
    f.dayBtns = {}
    for i, d in ipairs(RS.DAYS) do
        local b = toggle(f, d, 58, function()
            f.days = RS:HasBit(f.days or 0, i) and (f.days - 2 ^ (i - 1)) or ((f.days or 0) + 2 ^ (i - 1))
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", 100 + (i - 1) * 64, -169)
        f.dayBtns[i] = b
    end
    f.allDays = toggle(f, "Every day", 80, function()
        f.days = (f.days == 127) and 0 or 127
        RS:Refresh()
    end)
    f.allDays:SetPoint("TOPLEFT", 100, -194)

    -- Times
    label("Time (ET)", 12, -224)
    f.timeBtns = {}
    local tx = 100
    for i, t in ipairs(RS.TIMES) do
        local b = toggle(f, t, 104, function()
            f.times = RS:HasBit(f.times or 0, i) and (f.times - 2 ^ (i - 1)) or ((f.times or 0) + 2 ^ (i - 1))
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", tx, -221)
        f.timeBtns[i] = b
        tx = tx + 110
    end
    f.timeHint = label("Morning is before noon, afternoon noon to 5, evening 5 to 10, late night after 10.", 100, -246)
    f.timeHint:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)

    -- Notes
    label("Notes", 12, -274)
    f.noteBox = edit(f, FRAME_W - 120, 60)
    f.noteBox:SetPoint("TOPLEFT", 100, -270)

    -- Save
    f.save = UI:CreateButton(f, "Save my sign-up", 140, 26)
    f.save:SetPoint("TOPLEFT", 100, -302)
    if UI.SetButtonVariant then UI:SetButtonVariant(f.save, "primary") end
    f.save:SetScript("OnClick", function()
        if (f.days or 0) == 0 or (f.times or 0) == 0 then
            f.status:SetText("Pick at least one day and one time first.")
            f.status:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
            return
        end
        if RS:Save(f) then
            f.status:SetText("Saved. The guild can see it now.")
            f.status:SetTextColor(C.ok.r, C.ok.g, C.ok.b)
        end
    end)
    f.remove = UI:CreateButton(f, "Remove me", 100, 26)
    f.remove:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
    f.remove:SetScript("OnClick", function()
        RS:Remove()
        f.status:SetText("You are off the list.")
        f.status:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
    end)
    f.status = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(f.status, 10)
    f.status:SetPoint("LEFT", f.remove, "RIGHT", 10, 0)
    f.status:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)

    -- Summary
    local sep = UI:CreateSeparator(f)
    sep:SetPoint("TOPLEFT", 2, -340)
    sep:SetPoint("TOPRIGHT", -2, -340)
    f.sumTitle = label("WHO IS SIGNED UP", 12, -348)
    f.sumTitle:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    f.sum1 = label("", 12, -366)
    f.sum2 = label("", 12, -382)
    f.sum1:SetTextColor(C.text.r, C.text.g, C.text.b)
    f.sum2:SetTextColor(C.text.r, C.text.g, C.text.b)

    -- Filters: role, then day
    label("Show role", 12, -406)
    f.fRoleBtns = {}
    local fx = 100
    local all = toggle(f, "All", 44, function() f.fRole = nil; RS:Refresh() end)
    all:SetPoint("TOPLEFT", fx, -403); f.fRoleBtns.all = all; fx = fx + 50
    for _, role in ipairs(RS.ROLE_ORDER) do
        local b = toggle(f, CM and CM.ROLE_LABELS[role] or role, 62, function()
            f.fRole = (f.fRole == role) and nil or role
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", fx, -403); f.fRoleBtns[role] = b; fx = fx + 68
    end
    label("Free on", 12, -430)
    f.fDayBtns = {}
    local anyDay = toggle(f, "Any", 44, function() f.fDay = nil; RS:Refresh() end)
    anyDay:SetPoint("TOPLEFT", 100, -427); f.fDayBtns.any = anyDay
    for i, d in ipairs(RS.DAYS) do
        local b = toggle(f, d, 46, function()
            f.fDay = (f.fDay == i) and nil or i
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", 150 + (i - 1) * 52, -427)
        f.fDayBtns[i] = b
    end

    -- Column heads (click to sort)
    f.heads = {}
    for _, c in ipairs(COLS) do
        local h = CreateFrame("Button", nil, f)
        h:SetSize(c[4], 16)
        h:SetPoint("TOPLEFT", c[3], -456)
        h.fs = h:CreateFontString(nil, "OVERLAY")
        artFont(h.fs, 10, "serifBold")
        h.fs:SetPoint("LEFT")
        h.key, h.text = c[1], c[2]
        h:SetScript("OnClick", function()
            if f.sortKey == c[1] then f.sortDesc = not f.sortDesc else f.sortKey, f.sortDesc = c[1], (c[1] == "att" or c[1] == "ilvl") end
            RS:Refresh()
        end)
        f.heads[#f.heads + 1] = h
    end

    local scroll = CreateFrame("ScrollFrame", "GuildOSRaidSignupScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -474)
    scroll:SetPoint("BOTTOMRIGHT", -26, 44)
    UI:SkinScrollBar(scroll, "GuildOSRaidSignupScroll")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(FRAME_W - 40)
    content:SetHeight(1)
    scroll:SetScrollChild(content)
    UI:BindScrollChildWidth(scroll, content, 4)
    f.content = content
    f.rows = {}

    f.copy = UI:CreateButton(f, "Copy list", 90, 24)
    f.copy:SetPoint("BOTTOMLEFT", 12, 12)
    f.copy:SetScript("OnClick", function()
        if GuildOS.EKO and GuildOS.EKO.TextPopup then
            GuildOS.EKO:TextPopup("Raid sign-ups", "Select all and copy to paste into Discord.", RS:CopyText())
        end
    end)
    f.refreshBtn = UI:CreateButton(f, "Refresh list", 90, 24)
    f.refreshBtn:SetPoint("LEFT", f.copy, "RIGHT", 8, 0)
    f.refreshBtn:SetScript("OnClick", function() RS:AskForList() end)
    -- For officers and raid leaders: pick people in the list, then put them on a core.
    f.selAll = UI:CreateButton(f, "Select shown", 100, 24)
    f.selAll:SetPoint("LEFT", f.refreshBtn, "RIGHT", 8, 0)
    f.selAll:SetScript("OnClick", function()
        local anyOff = false
        for _, e in ipairs(f.shown or {}) do if not f.selected[e.name] then anyOff = true end end
        for _, e in ipairs(f.shown or {}) do f.selected[e.name] = anyOff or nil end
        RS:Refresh()
    end)
    f.toCore = UI:CreateButton(f, "Add selected to core", 150, 24)
    f.toCore:SetPoint("LEFT", f.selAll, "RIGHT", 8, 0)
    f.toCore:SetScript("OnClick", function() RS:PickCore(f) end)
    f.count = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(f.count, 10)
    f.count:SetPoint("BOTTOMRIGHT", -14, 18)
    f.count:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
    -- The note column's head (officers), so the + never sits on the item level.
    f.noteHead = f:CreateFontString(nil, "OVERLAY"); artFont(f.noteHead, 10, "serifBold")
    f.noteHead:SetPoint("TOPRIGHT", -36, -458); f.noteHead:SetText("+")
    f.noteHead:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
    if artOn() then pcall(RS.SkinArt, RS, f, title, line, close, sep) end
    return f
end

-- Paint the built window in the Outlaw look: navy panel and frame, the eagle crest and a serif title, the content
-- moved down under the crest, the buttons in gold and dark faces, and the window a size larger.
function RS:SkinArt(f, title, line, close, sep)
    local Art = GuildOS.Art
    -- Everything placed from the top-left moves down to make room for the crest.
    for _, o in ipairs({ f:GetRegions() }) do
        if o.GetNumPoints and o:GetNumPoints() == 1 then
            local pt, rel, rp, x, y = o:GetPoint(1)
            if pt == "TOPLEFT" and (rel == nil or rel == f) and rp == "TOPLEFT" then o:SetPoint("TOPLEFT", f, "TOPLEFT", x, (y or 0) - ART_HEAD) end
        end
    end
    for _, o in ipairs({ f:GetChildren() }) do
        local n = o:GetNumPoints()
        for i = 1, n do
            local pt, rel, rp, x, y = o:GetPoint(i)
            if pt == "TOPLEFT" and (rel == nil or rel == f) and rp == "TOPLEFT" then o:SetPoint("TOPLEFT", f, "TOPLEFT", x, (y or 0) - ART_HEAD) end
        end
    end
    f.noteHead:SetPoint("TOPRIGHT", -36, -458 - ART_HEAD)
    f:SetHeight(FRAME_H + ART_HEAD)
    f:SetBackdropColor(0.03, 0.05, 0.08, 1)
    f:SetBackdropBorderColor(0, 0, 0, 0)
    Art.Panel(f)
    local crest = f:CreateTexture(nil, "OVERLAY", nil, 6); crest:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\rs_eagle")
    crest:SetSize(70, 70); crest:SetPoint("TOPLEFT", 8, 4)
    Art.SetSerif(title, 24, "", "serifBold"); title:SetTextColor(0.98, 0.82, 0.45)
    title:ClearAllPoints(); title:SetPoint("TOPLEFT", 86, -12); title:SetText("Sign Up for Raids")
    line:ClearAllPoints(); line:SetPoint("TOPLEFT", 78, -48); line:SetPoint("TOPRIGHT", -14, -48)
    close:SetAlpha(0); close:EnableMouse(false)
    local x = CreateFrame("Button", nil, f); x:SetSize(30, 30); x:SetPoint("TOPRIGHT", -10, -10)
    local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
    local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
    x:SetScript("OnClick", function() f:Hide() end)
    -- Who is signed up: a gold heading.
    Art.SetSerif(f.sumTitle, 14, "", "capsBold"); f.sumTitle:SetTextColor(0.98, 0.82, 0.45)
    for _, fs in ipairs({ f.sum1, f.sum2, f.status, f.count }) do Art.SetSerif(fs, 11, "", "serif") end
    for _, fs in ipairs({ f.role2Hint, f.timeHint }) do Art.SetSerif(fs, 10, "", "italic") end
    -- The plain buttons: their own look made invisible, an art face under the label.
    local function face(b, tex, ink)
        for _, r in ipairs({ b:GetRegions() }) do if r ~= b.label and r.SetAlpha then r:SetAlpha(0) end end
        local t = b:CreateTexture(nil, "BACKGROUND", nil, 7); t:SetAllPoints(); t:SetTexture(Art.Tex(tex)); t:SetAlpha(1)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.artFace = t
        b.artInk = ink and ART_INK or ART_CREAM
        if not RS.stateHooked and hooksecurefunc and GuildOS.UI._ButtonState then
            RS.stateHooked = true
            -- The plain button repaints its label on hover and press: keep the art's colour.
            hooksecurefunc(GuildOS.UI, "_ButtonState", function(_, btn)
                if btn and btn.artInk and btn.label then btn.label:SetTextColor(btn.artInk[1], btn.artInk[2], btn.artInk[3]) end
            end)
        end
        if b.label then
            Art.SetSerif(b.label, 12, "", "serifBold")
            local c = ink and ART_INK or ART_CREAM
            b.label:SetTextColor(c[1], c[2], c[3]); b.label:SetShadowOffset(ink and 0 or 1, ink and 0 or -1)
            b:HookScript("OnEnable", function() t:SetAlpha(1); b.label:SetAlpha(1) end)
            b:HookScript("OnDisable", function() t:SetAlpha(0.5); b.label:SetAlpha(0.5) end)
        end
    end
    face(f.save, "ld_btn_gold", true); f.save:SetSize(150, 30)
    for _, b in ipairs({ f.remove, f.copy, f.refreshBtn, f.selAll, f.toCore }) do face(b, "ld_btn_dark") end
    f.remove:SetSize(120, 30)
    -- A size larger, but never taller than the screen.
    local sh = UIParent:GetHeight() or 1080
    f:SetScale(math.min(1.3, (sh * 0.95) / (FRAME_H + ART_HEAD)))
end

-- A small list of the cores to put some people on. `done(n, core)` is told how many went on.
-- 1.51.51: the Cores window on its own, for the officers and raid leaders of an allied guild, whose OutlawOS has no
-- Raids tab: the Raids page's own window when that page has been built, else one made here around the same panel.
function GuildOS:OpenCoresWindow()
    if not RS:CanManage() then return nil end
    if GuildOS.OpenRaidPopup then
        local pop = GuildOS.OpenRaidPopup("cores")
        if pop then return pop end
    end
    local name = "OutlawOSCoresWindow"
    local pop = _G[name]
    if not pop then
        local UI = GuildOS.UI
        pop = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        pop:SetSize(1240, 760); pop:SetPoint("CENTER", 0, 20); pop:SetFrameStrata("FULLSCREEN_DIALOG"); pop:SetToplevel(true)
        pop:EnableMouse(true); pop:SetMovable(true); pop:RegisterForDrag("LeftButton")
        pop:SetScript("OnDragStart", pop.StartMoving); pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
        pop:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
        pop:SetBackdropColor(0.03, 0.05, 0.09, 0.97); pop:SetBackdropBorderColor(0.66, 0.48, 0.16, 0.95)
        local t = UI:CreateTitle(pop, "Cores", 18); t:SetPoint("TOPLEFT", 20, -16)
        local close = UI:CreateButton(pop, "X", 30, 26); close:SetPoint("TOPRIGHT", -14, -12)
        close:SetScript("OnClick", function() pop:Hide() end)
        if UISpecialFrames then table.insert(UISpecialFrames, name) end
        local body = CreateFrame("Frame", nil, pop)
        body:SetPoint("TOPLEFT", 20, -50); body:SetPoint("BOTTOMRIGHT", -20, 16)
        local ok, err = pcall(GuildOS.CreateCoresPanel, GuildOS, body)
        if not ok then
            local e = body:CreateFontString(nil, "OVERLAY", "GameFontNormal"); e:SetPoint("TOPLEFT"); e:SetText(tostring(err))
        end
        pop.body = body
    end
    pop:Show(); pop:Raise()
    local onShow = pop.body and pop.body:GetScript("OnShow")
    if onShow then pcall(onShow, pop.body) end
    for _, kid in ipairs({ pop.body:GetChildren() }) do
        local f = kid:IsShown() and kid:GetScript("OnShow")
        if f then pcall(f, kid) end
    end
    return pop
end

function RS:ChooseCore(anchor, names, done, warn)
    local CM = GuildOS.CoreManager
    local cores = {}
    for _, n in ipairs(CM and CM:GetSortedNames() or {}) do cores[#cores + 1] = n end
    -- 1.51.52: the alliance's shared cores too, after the guild's own, marked so.
    local allyCore = {}
    local AC = GuildOS.AllianceCores
    for _, c in ipairs(AC and AC.CanEdit and AC:CanEdit() and AC:List() or {}) do
        local label = "Alliance: " .. c.name
        if not allyCore[label] then allyCore[label] = c.id; cores[#cores + 1] = label end
    end
    local function addTo(core)
        if allyCore[core] then return AC:AddSignups(allyCore[core], names) end
        return RS:AddToCore(names, core)
    end
    if #names == 0 then if warn then warn("Click names in the list first.") end return end
    if #cores == 0 then
        -- 1.51.51: an allied guild has no Raids tab, so "Raids > Cores" pointed nowhere: open the Cores window.
        if warn then warn("There are no cores yet. Make one in the Cores window (guild or alliance), then add the sign-ups to it.") end
        if GuildOS.OpenCoresWindow then GuildOS:OpenCoresWindow() end
        return
    end
    local UI = GuildOS.UI
    -- The Outlaw look: the same picker as the member card.
    if GuildOS.ShowCorePickerArt and GuildOS.Art and GuildOS.Art.Active() then
        local ok = pcall(GuildOS.ShowCorePickerArt, GuildOS, {
            title = "Add to which core?", names = cores, okText = #names == 1 and "Add to core" or ("Add " .. #names .. " to core"),
            note = (#names == 1 and ("Adds " .. names[1]) or ("Adds the " .. #names .. " selected sign-ups")) .. " to the selected core, in the role they signed up for.",
            onPick = function(core)
                local n = addTo(core)
                if done then done(n, core) end
            end,
        })
        if ok then if self.picker then self.picker:Hide() end return end
    end
    local p = self.picker
    if not p then
        p = CreateFrame("Frame", "GuildOSRaidSignupCorePick", UIParent, "BackdropTemplate")
        p:SetFrameStrata("TOOLTIP")
        p:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = UI:Edge(p) })
        p:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.98)
        p:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        UI:StylePopup(p)
        p:EnableMouse(true)
        p.title = UI:CreateTitle(p, "Add to which core?", 12)
        p.title:SetPoint("TOPLEFT", 10, -8)
        p.btns = {}
        table.insert(UISpecialFrames, "GuildOSRaidSignupCorePick")
        self.picker = p
    end
    p:SetSize(220, 40 + #cores * 28 + 30)
    p:ClearAllPoints()
    p:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 6)
    for i, core in ipairs(cores) do
        local b = p.btns[i]
        if not b then
            b = UI:CreateButton(p, "", 200, 24)
            p.btns[i] = b
        end
        b:SetPoint("TOPLEFT", 10, -30 - (i - 1) * 28)
        if b.label then b.label:SetText(core) end
        b:SetScript("OnClick", function()
            local n = addTo(core)
            p:Hide()
            if done then done(n, core) end
        end)
        b:Show()
    end
    for i = #cores + 1, #p.btns do p.btns[i]:Hide() end
    local close = p.closeBtn
    if not close then
        close = UI:CreateButton(p, "Cancel", 100, 22)
        p.closeBtn = close
        close:SetScript("OnClick", function() p:Hide() end)
    end
    close:ClearAllPoints()
    close:SetPoint("BOTTOMRIGHT", -10, 8)
    p:Show(); p:Raise()
end

function RS:PickCore(f)
    local names = {}
    for n, on in pairs(f.selected) do if on then names[#names + 1] = n end end
    table.sort(names)
    self:ChooseCore(f.toCore, names, function(n, core)
        f.selected = {}
        f.status:SetText(string.format("Put %d on %s. Review it under Raids > Cores.", n, core))
        f.status:SetTextColor(C.ok.r, C.ok.g, C.ok.b)
        RS:Refresh()
    end, function(msg)
        f.status:SetText(msg)
        f.status:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
    end)
end

local function row(f, i)
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, f.content)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
    local function cell(x, w, just)
        local fs = r:CreateFontString(nil, "OVERLAY")
        artFont(fs, 10)
        fs:SetPoint("LEFT", x - 6, 0)
        fs:SetWidth(w)
        fs:SetJustifyH(just or "LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    r.name, r.cls, r.role = cell(COLS[1][3], COLS[1][4]), cell(COLS[2][3], COLS[2][4]), cell(COLS[3][3], COLS[3][4])
    r.days, r.times = cell(COLS[4][3], COLS[4][4]), cell(COLS[5][3], COLS[5][4])
    r.att, r.ilvl = cell(COLS[6][3], COLS[6][4]), cell(COLS[7][3], COLS[7][4], "RIGHT")
    r.dot = r:CreateTexture(nil, "OVERLAY")
    r.dot:SetSize(6, 6)
    r.dot:SetPoint("LEFT", 2, 0)
    r.dot:SetColorTexture(0.35, 0.87, 0.4, 1)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.noteBtn = CreateFrame("Button", nil, r)
    r.noteBtn:SetSize(22, ROW_H)
    r.noteBtn:SetPoint("RIGHT", -2, 0)
    r.noteBtn.fs = r.noteBtn:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(r.noteBtn.fs, 10)
    r.noteBtn.fs:SetPoint("CENTER")
    r.noteBtn:SetScript("OnClick", function()
        local e = r.entry
        if not (e and GuildOS.EKO and GuildOS.EKO.TextPopup) then return end
        GuildOS.EKO:TextPopup("Officer note: " .. e.name, "Only officers see this. Leave it empty to remove it.", RS:Notes()[e.name] or "",
            function(text) RS:SetNote(e.name, text) end)
    end)
    r.noteBtn:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_LEFT")
        GameTooltip:AddLine("Officer note", 1, 1, 1)
        GameTooltip:AddLine("Click to add or edit. Only officers see it.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    r.noteBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(s, button)
        if not s.entry then return end
        -- Right-click opens their member card.
        if button == "RightButton" then
            local rec = GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(s.entry.name)
            if rec and GuildOS.ShowMemberDetail then
                GuildOS:ShowMemberDetail(rec)
                if GuildOS.DetailFrame then GuildOS.DetailFrame:SetFrameStrata("FULLSCREEN_DIALOG"); GuildOS.DetailFrame:Raise() end
            else
                GuildOS:Print(s.entry.name .. " is not on the guild roster, so there is no card to show.")
            end
            return
        end
        if not RS:CanManage() then return end
        f.selected[s.entry.name] = (not f.selected[s.entry.name]) or nil
        RS:Refresh()
    end)
    r:SetScript("OnEnter", function(s)
        local e = s.entry
        if not e then return end
        GameTooltip:SetOwner(s, "ANCHOR_CURSOR")
        GameTooltip:AddLine(e.name, 1, 1, 1)
        GameTooltip:AddLine(string.format("Level %d  |  Signed up %s", e.level or 0, date("%b %d", e.rev)), 0.7, 0.7, 0.7)
        local CM = GuildOS.CoreManager
        if e.role2 and CM then GameTooltip:AddLine("Can also play " .. (CM.ROLE_LABELS[e.role2] or e.role2), 0.8, 0.8, 0.8) end
        if e.note ~= "" then GameTooltip:AddLine(e.note, 1, 0.9, 0.6, true) end
        local a = s.attInfo
        if a then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("Raid attendance: %d%% over %d raids", a.pct or 0, a.raids or 0), 0.8, 0.8, 0.8)
            if (a.missed or 0) > 0 then GameTooltip:AddLine(string.format("Missed the last %d in a row", a.missed), 0.91, 0.6, 0.35) end
            if a.last and a.last > 0 then GameTooltip:AddLine("Last raid: " .. date("%b %d", a.last), 0.7, 0.7, 0.7) end
            if a.inLast ~= nil then
                GameTooltip:AddLine(a.inLast and "Was in the latest guild raid" or "Was not in the latest guild raid", a.inLast and 0.49 or 0.91, a.inLast and 0.85 or 0.6, a.inLast and 0.56 or 0.35)
            end
        end
        local n = GuildOS:IsOfficer() and RS:Notes()[e.name]
        if n then GameTooltip:AddLine(" "); GameTooltip:AddLine("Officer note: " .. n, 0.9, 0.7, 0.3, true) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Right-click for their card", 0.6, 0.6, 0.6)
        if RS:CanManage() then GameTooltip:AddLine("Click to pick for a core", 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.rows[i] = r
    return r
end

local ROLE_RANK = { tank = 1, healer = 2, mdps = 3, rdps = 4 }

function RS:Refresh()
    local f = self.frame
    if not f then return end
    local CM = GuildOS.CoreManager
    local manage, officer = self:CanManage(), GuildOS:IsOfficer()

    -- The form
    for role, b in pairs(f.roleBtns) do b:SetOn(f.role == role) end
    local any2 = false
    for role, b in pairs(f.role2Btns) do
        if role == f.role then b:Hide() else b:Show(); any2 = true end
        b:SetOn(f.role2 == role)
    end
    f.role2Lbl:SetShown(any2); f.role2Hint:SetShown(any2)
    for i, b in ipairs(f.dayBtns) do b:SetOn(self:HasBit(f.days or 0, i)) end
    for i, b in ipairs(f.timeBtns) do b:SetOn(self:HasBit(f.times or 0, i)) end
    f.allDays:SetOn((f.days or 0) == 127)
    local cls, level, ilvl = self:Me()
    local cname = cls and (cls:sub(1, 1) .. cls:sub(2):lower()) or "?"
    f.me:SetText(string.format("%s, level %d %s", UnitName("player") or "", level or 0, cname))
    f.gear:SetText(ilvl > 0 and string.format("Item level %d (filled in from your gear)", ilvl) or "")
    f.remove:SetEnabled(self:Mine() ~= nil)

    -- The summary
    local days, roles, total = self:Summary()
    local bits = {}
    for _, r in ipairs(self.ROLE_ORDER) do
        bits[#bits + 1] = string.format("%s %d", CM and CM.ROLE_LABELS[r] or r, roles[r] or 0)
    end
    f.sum1:SetText(string.format("%d signed up  -  %s", total, table.concat(bits, "   ")))
    local best = self:BestDays(3)
    local perDay = {}
    for i = 1, 7 do perDay[#perDay + 1] = string.format("%s %d", self.DAYS[i], days[i]) end
    f.sum2:SetText((best ~= "" and ("Best days: " .. best .. "   |   ") or "") .. table.concat(perDay, "  "))

    -- Filters
    f.fRoleBtns.all:SetOn(f.fRole == nil)
    for _, r in ipairs(self.ROLE_ORDER) do f.fRoleBtns[r]:SetOn(f.fRole == r) end
    f.fDayBtns.any:SetOn(f.fDay == nil)
    for i = 1, 7 do f.fDayBtns[i]:SetOn(f.fDay == i) end

    -- The list: filtered, with attendance worked out once per row, then sorted
    local online = self:OnlineSet()
    local lastRaid = self:LastRaid()
    local shown = {}
    for _, e in ipairs(self:List()) do
        if (not f.fRole or e.role == f.fRole or e.role2 == f.fRole) and (not f.fDay or self:HasBit(e.days, f.fDay)) then
            shown[#shown + 1] = e
        end
    end
    local att = {}
    for _, e in ipairs(shown) do att[e.name] = self:Attendance(e.name, lastRaid) or false end
    local key, desc = f.sortKey, f.sortDesc
    local function val(e)
        if key == "name" then return e.name:lower()
        elseif key == "class" then return (e.class or "") .. (e.spec or "")
        elseif key == "role" then return ROLE_RANK[e.role] or 9
        elseif key == "days" then local n = 0 for i = 1, 7 do if self:HasBit(e.days, i) then n = n + 1 end end return n
        elseif key == "time" then local n = 0 for i = 1, 4 do if self:HasBit(e.times, i) then n = n + 1 end end return n
        elseif key == "att" then return att[e.name] and att[e.name].pct or -1
        elseif key == "ilvl" then return e.ilvl or 0 end
        return e.name:lower()
    end
    table.sort(shown, function(a, b)
        local va, vb = val(a), val(b)
        if va ~= vb then if desc then return va > vb end return va < vb end
        return a.name < b.name
    end)
    f.shown = shown
    for _, h in ipairs(f.heads) do
        local on = h.key == key
        h.fs:SetText(h.text .. (on and (desc and " v" or " ^") or ""))
        if on then h.fs:SetTextColor(C.gold.r, C.gold.g, C.gold.b) else h.fs:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b) end
    end

    local notes = officer and self:Notes() or {}
    for i, e in ipairs(shown) do
        local r = row(f, i)
        r.entry, r.attInfo = e, att[e.name] or nil
        local cr, cg, cb = 0.8, 0.8, 0.8
        if e.class and GuildOS.GetClassColor then cr, cg, cb = GuildOS:GetClassColor(e.class) end
        r.dot:SetShown(online[e.name] and true or false)
        r.name:SetText(e.name .. (e.guild and (" |cff8ab4ff[" .. e.guild:sub(1, 16) .. "]|r") or "")); r.name:SetTextColor(cr, cg, cb)
        r.cls:SetText(((e.class and (e.class:sub(1, 1) .. e.class:sub(2):lower())) or "?") .. (e.spec ~= "" and (" " .. e.spec) or ""))
        r.cls:SetTextColor(C.text.r, C.text.g, C.text.b)
        local rc = CM and CM.ROLE_COLORS and CM.ROLE_COLORS[e.role]
        local rtext = CM and CM.ROLE_LABELS[e.role] or e.role
        if e.role2 and CM then rtext = rtext .. " +" .. (CM.ROLE_LABELS[e.role2] or ""):sub(1, 4) end
        r.role:SetText(rtext)
        if rc then r.role:SetTextColor(rc.r, rc.g, rc.b) end
        r.days:SetText(self:DaysText(e.days)); r.days:SetTextColor(C.text.r, C.text.g, C.text.b)
        r.times:SetText(self:TimesText(e.times)); r.times:SetTextColor(C.text.r, C.text.g, C.text.b)
        local a = att[e.name]
        if a then
            r.att:SetText((a.pct or 0) .. "%")
            local c = (a.pct or 0) >= 75 and C.ok or ((a.pct or 0) >= 50 and C.gold or C.warn)
            r.att:SetTextColor(c.r, c.g, c.b)
        else
            r.att:SetText("-"); r.att:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        end
        r.ilvl:SetText(e.ilvl > 0 and tostring(e.ilvl) or "-"); r.ilvl:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        r.bg:SetColorTexture(1, 1, 1, f.selected[e.name] and 0.16 or (i % 2 == 0 and 0.03 or 0))
        r.noteBtn:SetShown(officer)
        if officer then
            r.noteBtn.fs:SetText(notes[e.name] and "N" or "+")
            local nc = notes[e.name] and C.gold or C.textSoft
            r.noteBtn.fs:SetTextColor(nc.r, nc.g, nc.b)
        end
        r:Show()
    end
    for i = #shown + 1, #f.rows do f.rows[i]:Hide(); f.rows[i].entry = nil end
    f.content:SetHeight(math.max(1, #shown * ROW_H))
    f.selAll:SetShown(manage); f.toCore:SetShown(manage)
    if f.noteHead then f.noteHead:SetShown(officer) end
    local picked = 0
    for _, on in pairs(f.selected) do if on then picked = picked + 1 end end
    if f.toCore.label then f.toCore.label:SetText(picked > 0 and string.format("Add %d to core", picked) or "Add selected to core") end
    if total == 0 then f.count:SetText("Nobody has signed up yet.")
    elseif #shown ~= total then f.count:SetText(string.format("Showing %d of %d", #shown, total))
    else f.count:SetText("") end
end

function GuildOS:ShowRaidSignupFrame()
    local f = RS.frame
    if not f then f = build(); RS.frame = f end
    -- Fill the form from this character's own entry, or sensible starting values.
    local mine = RS:Mine()
    local cls, _, _, spec = RS:Me()
    local CM = GuildOS.CoreManager
    if mine then
        f.role, f.role2, f.days, f.times = mine.role, mine.role2, mine.days, mine.times
        f.specBox:SetText(mine.spec or ""); f.noteBox:SetText(mine.note or "")
    else
        local roles = CM and CM:RolesFor(cls) or {}
        f.role = (CM and CM:DefaultRole(cls)) or roles[1] or "mdps"
        if not (CM and CM.CLASS_ROLES[cls] and CM.CLASS_ROLES[cls][f.role]) then f.role = roles[1] or f.role end
        f.role2, f.days, f.times = nil, 0, 0
        f.specBox:SetText(spec or ""); f.noteBox:SetText("")
    end
    f.selected, f.fRole, f.fDay = {}, nil, nil
    f.status:SetText("")
    onlineAt = 0
    RS:Refresh()
    f:Show(); f:Raise()
end
