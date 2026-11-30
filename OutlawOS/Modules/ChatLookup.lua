----------------------------------------------------------------------
-- OutlawOS - Chat Lookup (the logic; UI/ToolkitPanel.lua draws it under Inner Circle > Toolkit)
--
-- Type a member's name and see everything they said in guild chat and when, with a short card about
-- them: rank, level, join date, strikes, notes and this week's Bounty Board clears.
--
-- Only the Guild Master, GM Alt, Co-Guild Master and Officers can use it, and only their clients keep the
-- log: guild chat is written down for them as it comes, by speaker, for KEEP_DAYS days. It also reads what
-- the Outlaw Messenger addon has saved (its guild channel history) and the guild chat the server still
-- holds, so a first look is not empty. A client only knows what it saw: a line said while nobody
-- eligible was online is not in anyone's log.
----------------------------------------------------------------------
local ChatLookup = {}
GuildOS.ChatLookup = ChatLookup
local L = GuildOS.L

local DAY = 86400

ChatLookup.PER_PLAYER = 400      -- lines kept for one speaker
ChatLookup.KEEP_DAYS  = 120      -- days a line is kept
ChatLookup.TOTAL_MAX  = 20000    -- lines kept for everyone, then each speaker keeps their newest 100
ChatLookup.RANKS = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true }

local function now() return (GetServerTime and GetServerTime()) or time() end
local function short(n) if type(n) ~= "string" then return nil end return n:match("^([^-]+)") or n end
local function lc(s) return tostring(s or ""):lower() end
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- The line as plain text: links keep their words, colours go, line breaks go.
local function clean(text)
    text = tostring(text or "")
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    text = text:gsub("|r", "")
    text = text:gsub("%c", " ")
    return (text:sub(1, 255))
end

-- Chat the game hides from addons comes through as |Kx1|k style placeholders: nothing to keep.
local function unreadable(text)
    return type(text) ~= "string" or text == "" or text:match("^|K.-|k$") ~= nil
end

----------------------------------------------------------------------
-- Who may use it
----------------------------------------------------------------------
function ChatLookup:CanUse()
    if not (IsInGuild and IsInGuild()) then return false end
    local _, rank, index = GetGuildInfo("player")
    if index == 0 then return true end
    return rank ~= nil and self.RANKS[lc(rank)] == true
end

----------------------------------------------------------------------
-- The log
----------------------------------------------------------------------
function ChatLookup:DB()
    local db = GuildOS.db
    if not db then return nil end
    db.chatLookup = db.chatLookup or {}
    local d = db.chatLookup
    d.people = d.people or {}      -- [lowercase name] = { n = name, t = { times }, m = { lines } }
    d.total = d.total or 0
    return d
end

function ChatLookup:Record(author, msg, ts)
    local d = self:DB()
    local name = short(author)
    if not d or not name or name == "" or unreadable(msg) then return end
    local text = clean(msg)
    if text == "" then return end
    ts = ts or now()
    local key = lc(name)
    local p = d.people[key]
    if not p then
        p = { n = name, t = {}, m = {} }
        d.people[key] = p
    end
    local n = #p.t
    if n > 0 and p.t[n] == ts and p.m[n] == text then return end
    p.t[n + 1], p.m[n + 1] = ts, text
    d.total = d.total + 1
    if n + 1 > self.PER_PLAYER then
        table.remove(p.t, 1)
        table.remove(p.m, 1)
        d.total = d.total - 1
    end
    self._cache = nil
end

-- Old lines go; past the total cap each speaker keeps their newest hundred.
function ChatLookup:Prune()
    local d = self:DB()
    if not d then return end
    local cutoff = now() - self.KEEP_DAYS * DAY
    local total = 0
    for key, p in pairs(d.people) do
        local first = 1
        while first <= #p.t and p.t[first] < cutoff do first = first + 1 end
        if first > 1 then
            local t2, m2 = {}, {}
            for i = first, #p.t do t2[#t2 + 1] = p.t[i]; m2[#m2 + 1] = p.m[i] end
            p.t, p.m = t2, m2
        end
        if #p.t == 0 then d.people[key] = nil else total = total + #p.t end
    end
    if total > self.TOTAL_MAX then
        total = 0
        for key, p in pairs(d.people) do
            local n = #p.t
            if n > 100 then
                local t2, m2 = {}, {}
                for i = n - 99, n do t2[#t2 + 1] = p.t[i]; m2[#m2 + 1] = p.m[i] end
                p.t, p.m = t2, m2
            end
            total = total + #p.t
        end
    end
    d.total = total
    self._cache = nil
end

function ChatLookup:Initialize()
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_GUILD")
    f:SetScript("OnEvent", function(_, _, msg, author)
        GuildOS:SafeCall(function()
            if GuildOS.Compat and GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(msg, author) then return end
            if not GuildOS.isGuilded or not ChatLookup:CanUse() then return end
            ChatLookup:Record(author, msg)
        end)
    end)
    if GuildOS.Compat and GuildOS.Compat.After then
        GuildOS.Compat.After(45, function() GuildOS:SafeCall(function() ChatLookup:Prune() end) end)
    end
end

----------------------------------------------------------------------
-- Everything known about who said what: our log, Outlaw Messenger's guild channel, the server's history
----------------------------------------------------------------------
local function messengerStaffLog(name)
    local D = _G.OutlawMessengerDB
    local log = type(D) == "table" and D.global and D.global.outlaw and D.global.outlaw.log
    if type(log) ~= "table" then return {} end
    local out = {}
    for who, list in pairs(log) do
        if lc(short(who)) == lc(name) and type(list) == "table" then
            for _, e in ipairs(list) do out[#out + 1] = e end
        end
    end
    table.sort(out, function(a, b) return (a.t or 0) < (b.t or 0) end)
    return out
end

-- map: lowercase name -> { name = "Name", list = { { t, m }, ... } } (unsorted, duplicates included)
local function collect()
    local map = {}
    local function add(name, t, text)
        name = short(name)
        if not name or name == "" or unreadable(text) or not tonumber(t) then return end
        local key = lc(name)
        local e = map[key]
        if not e then e = { name = name, list = {} }; map[key] = e end
        e.list[#e.list + 1] = { t = tonumber(t), m = clean(text) }
    end
    local d = ChatLookup:DB()
    if d then
        for _, p in pairs(d.people) do
            for i = 1, #p.t do add(p.n, p.t[i], p.m[i]) end
        end
    end
    -- Outlaw Messenger's guild channel: { time, direction, text, kind, [10] = speaker }. A line you sent
    -- may carry no speaker: it is the character that owns the conversation.
    local H = _G.OutlawMessengerHistoryDB
    if type(H) == "table" and type(H.chars) == "table" then
        for charKey, ch in pairs(H.chars) do
            local conv = type(ch) == "table" and ch.conv and ch.conv["CH:GUILD"]
            if type(conv) == "table" and type(conv.msgs) == "table" then
                for _, m in ipairs(conv.msgs) do
                    local who = m[10] or (m[2] == 1 and charKey) or nil
                    if who then add(who, m[1], m[3]) end
                end
            end
        end
    end
    -- What the server still holds of the guild's chat.
    local okS, server = pcall(function() return GuildOS.GuildChat and GuildOS.GuildChat:Entries(nil) end)
    if okS and type(server) == "table" then
        for _, e in ipairs(server) do
            if type(e) == "table" and e.n and e.m then add(e.n, e.t, e.m) end
        end
    end
    return map
end

local function index()
    local c = ChatLookup._cache
    if c and now() - c.at < 15 then return c.map end
    local map = collect()
    ChatLookup._cache = { at = now(), map = map }
    return map
end

-- One speaker's lines, oldest first, the same line from two sources shown once.
function ChatLookup:Lines(name)
    local e = index()[lc(short(name))]
    if not e then return {} end
    local list = {}
    for _, x in ipairs(e.list) do list[#list + 1] = x end
    table.sort(list, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.m < b.m end)
    local out = {}
    for _, x in ipairs(list) do
        local dup = false
        for i = #out, math.max(1, #out - 6), -1 do
            if out[i].m == x.m and math.abs(out[i].t - x.t) <= 5 then dup = true break end
        end
        if not dup then out[#out + 1] = x end
    end
    return out
end

-- Names matching what was typed, best first: an exact name alone, else names starting with it, then
-- names containing it. Speakers we have lines for and everyone on the guild roster are searched.
function ChatLookup:Find(query)
    local q = lc(trim(query))
    if q == "" then return {} end
    local names = {}
    for key, e in pairs(index()) do names[key] = e.name end
    local TK = GuildOS.Toolkit
    local ok, roster = pcall(function() return TK and TK:Roster() or {} end)
    if ok then for _, r in ipairs(roster) do names[lc(r.name)] = names[lc(r.name)] or r.name end end
    if names[q] then return { names[q] } end
    local starts, has = {}, {}
    for key, name in pairs(names) do
        if key:sub(1, #q) == q then starts[#starts + 1] = name
        elseif key:find(q, 1, true) then has[#has + 1] = name end
    end
    table.sort(starts); table.sort(has)
    for _, n in ipairs(has) do starts[#starts + 1] = n end
    return starts
end

-- The people who spoke most recently: { name, last, count }, newest first.
function ChatLookup:Recent(limit)
    local out = {}
    for _, e in pairs(index()) do
        local last, count = 0, 0
        local seen = {}
        for _, x in ipairs(e.list) do
            local k = x.t .. x.m
            if not seen[k] then seen[k] = true; count = count + 1 end
            if x.t > last then last = x.t end
        end
        out[#out + 1] = { name = e.name, last = last, count = count }
    end
    table.sort(out, function(a, b) if a.last ~= b.last then return a.last > b.last end return a.name < b.name end)
    local cut = {}
    for i = 1, math.min(limit or 12, #out) do cut[i] = out[i] end
    return cut
end

----------------------------------------------------------------------
-- The card
----------------------------------------------------------------------
local function ago(days)
    if days <= 0 then return L["today"] end
    return string.format(L["%d days ago"], days)
end

-- Lines about one member, as text with colour codes, and whether they are on the roster.
function ChatLookup:Card(name)
    local out = {}
    local E = GuildOS.EKO
    local TK = GuildOS.Toolkit
    name = short(name)
    local row
    local ok, roster = pcall(function() return TK and TK:Roster() or {} end)
    if ok then for _, r in ipairs(roster) do if lc(r.name) == lc(name) then row = r break end end end
    if row then
        local who = row.class and ("|cff" .. GuildOS:GetClassColorHex(row.class) .. row.name .. "|r") or row.name
        out[#out + 1] = string.format("%s  -  %s  -  %s %d", who, row.rank or "?", L["Level"], row.level or 0)
        out[#out + 1] = row.online and ("|cff66dd66" .. L["Online now"] .. "|r") or string.format(L["Last on %s"], ago(row.days or 0))
    else
        out[#out + 1] = name .. "  -  |cffFFB347" .. L["not on the guild roster (left the guild, or never joined)"] .. "|r"
    end
    local joined = E and E.JoinedAt and E:JoinedAt(name)
    if joined then
        out[#out + 1] = string.format(L["In the guild since %s (%d days)"], date("%b %d, %Y", joined), math.floor((now() - joined) / DAY))
    else
        out[#out + 1] = L["Join date: not recorded"]
    end

    -- Strikes (the officers' shared record), and what Outlaw Messenger's staff log holds.
    local strikes = {}
    local okS, all = pcall(function() return E and E.Strikes and E:Strikes() or {} end)
    if okS and type(all) == "table" then
        for key, list in pairs(all) do
            if lc(short(key)) == lc(name) and type(list) == "table" then
                for _, s in ipairs(list) do strikes[#strikes + 1] = s end
            end
        end
    end
    table.sort(strikes, function(a, b) return (a.at or 0) < (b.at or 0) end)
    if #strikes == 0 then
        out[#out + 1] = L["Strikes: none on record"]
    else
        out[#out + 1] = "|cffFF6666" .. string.format(L["Strikes: %d"], #strikes) .. "|r"
        for _, s in ipairs(strikes) do
            local reason = (s.reason and s.reason ~= "") and (" (" .. s.reason .. ")") or ""
            out[#out + 1] = string.format("   %s%s  -  %s%s", s.level or "?", reason,
                s.at and date("%b %d", s.at) or "?", s.by and (L[", by "] .. s.by) or "")
        end
    end
    for _, e in ipairs(messengerStaffLog(name)) do
        out[#out + 1] = string.format("|cff9a8a6a%s|r  %s", e.t and date("%b %d", e.t) or "?", clean(e.text or ""))
    end

    if row then
        if row.note and row.note ~= "" then out[#out + 1] = L["Guild note: "] .. clean(row.note) end
        if row.officerNote and row.officerNote ~= "" then out[#out + 1] = L["Officer note: "] .. clean(row.officerNote) end
    end
    local okT, week = pcall(function() return E and E.WeekTickets and E:WeekTickets() or {} end)
    local mine = okT and week and week[name]
    if mine and (mine.n or 0) > 0 then
        out[#out + 1] = string.format(L["Bounty Board this week: %d clears, %d points"], mine.n, mine.pts or 0)
    end
    return out, row
end

-- The log as plain text for pasting, oldest first.
function ChatLookup:Text(name, lines)
    local out = { string.format(L["Guild chat from %s: %d lines"], name, #lines) }
    for _, x in ipairs(lines) do
        out[#out + 1] = string.format("[%s] %s", date("%b %d %I:%M %p", x.t), x.m)
    end
    return table.concat(out, "\n")
end
