----------------------------------------------------------------------
-- AlliancePlus: the extras around the Alliance screen. Local mutes and quiet hours, emotes, the
-- pact's member directory and per-guild numbers, the health strip, event reminders, bulletin "seen"
-- counts, a pinned-notice history and an audit log of pact changes.
--
-- Everything here is kept per client (GuildOS.db.alliancePlus). Nothing changes the pact or the wire
-- protocol, except one small op (SEEN) an ordinary client sends to the ambassadors of the guild whose
-- bulletin it just read, and that an older client simply ignores.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
if not GuildOS then return end

local AP = {}
GuildOS.AlliancePlus = AP

local DAY = 86400
local function now() return (GetServerTime and GetServerTime()) or time() end
local function shortName(n) local s = (tostring(n or "")):match("^([^%-]+)") or ""; return (s:gsub("^%s+", "")) end
local function lower(n) return shortName(n):lower() end
local function ally() return GuildOS.Alliance end
local function me() return shortName((GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player")) end

----------------------------------------------------------------------
-- Store
----------------------------------------------------------------------
function AP.DB()
    if not GuildOS.db then return { muted = { players = {}, guilds = {} }, audit = {}, pins = {}, seen = {}, sent = {}, requested = {}, reminded = {}, quiet = 1, reminders = true } end
    local d = GuildOS.db.alliancePlus
    if type(d) ~= "table" then d = {}; GuildOS.db.alliancePlus = d end
    d.muted = d.muted or {}
    d.muted.players = d.muted.players or {}
    d.muted.guilds = d.muted.guilds or {}
    d.audit = d.audit or {}
    d.pins = d.pins or {}
    d.seen = d.seen or {}        -- [postId][guild][short] = true: who has read a bulletin post (ours to see)
    d.sent = d.sent or {}        -- [postId] = true: posts whose read we have reported
    d.requested = d.requested or {}
    d.reminded = d.reminded or {}
    if d.quiet == nil then d.quiet = 1 end
    if d.reminders == nil then d.reminders = true end
    return d
end

----------------------------------------------------------------------
-- Mutes (this client only): a player, or a whole guild. The feed and the default chat both skip them.
----------------------------------------------------------------------
function AP.IsMuted(name, guild)
    local d = AP.DB()
    if guild and guild ~= "" and d.muted.guilds[guild] then return true end
    local k = lower(name)
    return k ~= "" and d.muted.players[k] == true
end

function AP.Mute(name)
    local k = lower(name)
    if k == "" or k == lower(me()) then return false end
    AP.DB().muted.players[k] = true
    if GuildOS.AllianceChat then GuildOS.AllianceChat:_Notify() end
    return true
end

function AP.Unmute(name)
    AP.DB().muted.players[lower(name)] = nil
    if GuildOS.AllianceChat then GuildOS.AllianceChat:_Notify() end
end

function AP.MuteGuild(guild, on)
    local g = AP.DB().muted.guilds
    if not guild or guild == "" then return end
    if guild == (ally() and ally():MyGuildName()) then return end
    g[guild] = on and true or nil
    if GuildOS.AllianceChat then GuildOS.AllianceChat:_Notify() end
end

function AP.MutedList()
    local d = AP.DB()
    local out = {}
    for k in pairs(d.muted.players) do out[#out + 1] = k end
    for g in pairs(d.muted.guilds) do out[#out + 1] = "[" .. g .. "]" end
    table.sort(out)
    return out
end

function AP.ClearMutes()
    local d = AP.DB()
    d.muted.players, d.muted.guilds = {}, {}
    if GuildOS.AllianceChat then GuildOS.AllianceChat:_Notify() end
end

----------------------------------------------------------------------
-- Quiet hours: while on, the alliance channel stays out of the default chat frame. The panel keeps logging.
----------------------------------------------------------------------
AP.QUIET = { { label = "Off" }, { from = 22, to = 7, label = "22:00-07:00" }, { from = 23, to = 8, label = "23:00-08:00" },
    { from = 0, to = 9, label = "00:00-09:00" } }

function AP.QuietLabel()
    local q = AP.QUIET[AP.DB().quiet] or AP.QUIET[1]
    return q.label
end

function AP.CycleQuiet()
    local d = AP.DB()
    d.quiet = (d.quiet % #AP.QUIET) + 1
    return AP.QuietLabel()
end

function AP.IsQuiet(hour)
    local q = AP.QUIET[AP.DB().quiet]
    if not q or not q.from then return false end
    hour = hour or tonumber(date("%H"))
    if q.from > q.to then return hour >= q.from or hour < q.to end
    return hour >= q.from and hour < q.to
end

-- Should the default chat frame skip this line? (quiet hours, or a muted speaker)
function AP.Silence(author, guild)
    return AP.IsQuiet() or AP.IsMuted(author, guild)
end

----------------------------------------------------------------------
-- Emotes: "/me waves" goes out as "*waves*", and any "*...*" line reads as an emote in the feed.
----------------------------------------------------------------------
function AP.EmoteOut(text)
    text = tostring(text or "")
    local rest = text:match("^/me%s+(.+)$") or text:match("^/emote%s+(.+)$")
    if rest then return "*" .. rest:gsub("^%*+", ""):gsub("%*+$", "") .. "*" end
    return text
end

function AP.EmoteIn(text)
    text = tostring(text or "")
    local body = text:match("^%*([^%*].-)%*$")
    if body and #body <= 200 then return body end
    return nil
end

----------------------------------------------------------------------
-- Unread marker: the time you last had the chat open.
----------------------------------------------------------------------
function AP.SeenAt() return AP.DB().chatSeenAt or 0 end
function AP.MarkChatSeen() AP.DB().chatSeenAt = now() end

----------------------------------------------------------------------
-- Audit log
----------------------------------------------------------------------
function AP.Audit(kind, text, who)
    local d = AP.DB()
    table.insert(d.audit, 1, { t = now(), kind = kind, text = text, by = who or me() })
    while #d.audit > 200 do table.remove(d.audit) end
end

local function wrap(obj, name, fn)
    local orig = obj and obj[name]
    if type(orig) ~= "function" or obj["_ap_" .. name] then return end
    obj["_ap_" .. name] = true
    obj[name] = function(...)
        local r1, r2, r3 = orig(...)
        pcall(fn, r1, r2, r3, ...)
        return r1, r2, r3
    end
end

local function hookAlly(A)
    -- after-callback args: (r1, r2, r3, self, ...args)
    wrap(A, "Create", function(r1, _, _, _, tag, name) if r1 then AP.Audit("found", "Founded the alliance " .. tostring(name or tag or "?")) end end)
    wrap(A, "Invite", function(r1, _, _, _, officer) if r1 then AP.Audit("invite", "Invited a guild through " .. tostring(officer or "?")) end end)
    wrap(A, "RemoveGuild", function(r1, _, _, _, g) if r1 then AP.Audit("remove", "Removed " .. tostring(g or "?") .. " from the pact") end end)
    wrap(A, "Block", function(r1, _, _, _, g) if r1 then AP.Audit("block", "Blocked " .. tostring(g or "?")) end end)
    wrap(A, "Unblock", function(r1, _, _, _, g) if r1 then AP.Audit("block", "Unblocked " .. tostring(g or "?")) end end)
    wrap(A, "Leave", function(r1) if r1 then AP.Audit("leave", "Left the alliance") end end)
    wrap(A, "AddAmbassador", function(r1, _, _, _, n) if r1 then AP.Audit("ambassador", "Added ambassador " .. tostring(n or "?")) end end)
    wrap(A, "RemoveAmbassador", function(r1, _, _, _, n) if r1 then AP.Audit("ambassador", "Removed ambassador " .. tostring(n or "?")) end end)
    wrap(A, "RegenerateCode", function(r1) if r1 then AP.Audit("code", "Reset the alliance code") end end)
    wrap(A, "PinMessage", function(r1, _, _, _, t) if r1 then AP.Audit("pin", "Pinned a notice: " .. tostring(t or ""):sub(1, 60)) end end)
    wrap(A, "UnpinMessage", function(r1) if r1 then AP.Audit("pin", "Unpinned the notice") end end)
    wrap(A, "PostBoard", function(r1, _, _, _, t) if r1 then AP.Audit("bulletin", "Posted: " .. tostring(t or ""):sub(1, 60)) end end)
    wrap(A, "RemoveBoardPost", function(r1) if r1 then AP.Audit("bulletin", "Removed a bulletin post") end end)
end

-- Changes that arrive from other guilds (a guild joined or left, ambassadors changed, a new pin) are
-- noticed by comparing the pact with the last look.
local snap
local function takeSnapshot()
    local A = ally()
    local pact = A and A:Get()
    if not pact then return nil end
    local s = { guilds = {}, amb = {}, pin = nil }
    for name, e in pairs(pact.guilds or {}) do
        s.guilds[name] = true
        local t = {}
        for _, a in ipairs(type(e) == "table" and e.ambassadors or {}) do t[#t + 1] = shortName(a) end
        table.sort(t)
        s.amb[name] = table.concat(t, ", ")
    end
    return s
end

function AP.Poll()
    local s = takeSnapshot()
    local d = AP.DB()
    if s and snap then
        for g in pairs(s.guilds) do
            if not snap.guilds[g] then AP.Audit("join", g .. " joined the alliance", "(sync)") end
        end
        for g in pairs(snap.guilds) do
            if not s.guilds[g] then AP.Audit("remove", g .. " left the alliance", "(sync)") end
        end
        for g, a in pairs(s.amb) do
            if snap.amb[g] ~= nil and snap.amb[g] ~= a then
                AP.Audit("ambassador", "Ambassadors of " .. g .. ": " .. (a ~= "" and a or "none"), "(sync)")
            end
        end
    end
    if s then snap = s end
    -- The pinned notice's history, whoever pinned it.
    local A = ally()
    local pin = A and A.Pin and A:Pin()
    if type(pin) == "table" and pin.text and pin.text ~= "" then
        local last = d.pins[1]
        if not last or last.text ~= pin.text or (last.ts or 0) ~= (pin.ts or 0) then
            table.insert(d.pins, 1, { text = pin.text, by = pin.by, guild = pin.guild, ts = pin.ts or now() })
            while #d.pins > 15 do table.remove(d.pins) end
            if last and last.text ~= pin.text and pin.by and lower(pin.by) ~= lower(me()) then
                AP.Audit("pin", "Pinned by " .. tostring(pin.by) .. ": " .. tostring(pin.text):sub(1, 60), "(sync)")
            end
        end
    end
end

----------------------------------------------------------------------
-- Member directory: everyone the pact knows, own guild included.
----------------------------------------------------------------------
local dirCache, dirAt = nil, 0

local function ownRows()
    local rows = {}
    local A = ally()
    local mine = A and A:MyGuildName()
    if not (IsInGuild and IsInGuild()) or not mine then return rows end
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, rankName, _, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if full then
            local short = shortName(full)
            local row = { name = short, guild = mine, class = classFile, level = level or 0, rank = rankName, online = online and true or false, own = true }
            local ok, rec = pcall(function() return GuildOS.db.members and GuildOS.db.members[GuildOS:GetPlayerKey(short, full:match("%-(.+)$") or GetRealmName())] end)
            if ok and type(rec) == "table" then
                if type(rec.professions) == "table" then
                    row.profs = {}
                    for _, p in ipairs(rec.professions) do if type(p) == "table" and p.name then row.profs[#row.profs + 1] = p.name end end
                end
                if type(rec.attunements) == "table" then
                    row.atts = {}
                    for _, a in ipairs(rec.attunements) do if type(a) == "table" and a.complete and a.short then row.atts[#row.atts + 1] = a.short end end
                end
            end
            rows[#rows + 1] = row
        end
    end
    return rows
end

function AP.Directory(force)
    if dirCache and not force and (GetTime() - dirAt) < 15 then return dirCache end
    local rows = ownRows()
    local A = ally()
    local sync = GuildOS.AllianceSync
    local mine = A and A:MyGuildName()
    if A and sync and sync.MemberIndex then
        for _, hit in pairs(sync:MemberIndex()) do
            local r = hit.row or {}
            if hit.guild ~= mine and r.n then
                local profs
                if type(r.p) == "table" then
                    profs = {}
                    for _, p in ipairs(r.p) do if type(p) == "table" and p.n then profs[#profs + 1] = p.n end end
                end
                local okOn, on = pcall(A.IsOnlineNow, A, r.n, hit.guild)
                rows[#rows + 1] = { name = r.n, guild = hit.guild, class = r.c, level = tonumber(r.l) or 0, rank = r.rk,
                    leader = r.ld, main = r.m, profs = profs, atts = type(r.a) == "table" and r.a or nil, online = okOn and on or false }
            end
        end
    end
    dirCache, dirAt = rows, GetTime()
    return rows
end

-- Rows that pass a filter: { text, guild, class, online, leader, prof, att }.
function AP.Filter(rows, f)
    f = f or {}
    local q = (f.text or ""):lower()
    local pact = ally() and ally():Get()
    local out = {}
    for _, r in ipairs(rows) do
        local ok = true
        if f.guild and r.guild ~= f.guild then ok = false end
        if ok and f.class and r.class ~= f.class then ok = false end
        if ok and f.online and not r.online then ok = false end
        if ok and f.leader then
            ok = (r.leader ~= nil and r.leader ~= "") or (r.rank and r.rank:lower() == "guild master")
                or (pact and ally().IsAmbassador(pact, r.guild, r.name)) or false
        end
        if ok and f.prof then
            ok = false
            for _, p in ipairs(r.profs or {}) do if p:lower():find(f.prof:lower(), 1, true) then ok = true; break end end
        end
        if ok and f.att then
            ok = false
            for _, a in ipairs(r.atts or {}) do if tostring(a):lower() == f.att:lower() then ok = true; break end end
        end
        if ok and q ~= "" then
            ok = (r.name:lower():find(q, 1, true) or (r.rank or ""):lower():find(q, 1, true) or (r.main or ""):lower():find(q, 1, true)) and true or false
        end
        if ok then out[#out + 1] = r end
    end
    return out
end

function AP.SortRows(rows, key, up)
    local function val(r)
        if key == "name" then return r.name:lower() end
        if key == "guild" then return (r.guild or ""):lower() end
        if key == "class" then return r.class or "" end
        if key == "level" then return r.level or 0 end
        if key == "rank" then return (r.rank or ""):lower() end
        return r.online and 0 or 1
    end
    table.sort(rows, function(a, b)
        local x, y = val(a), val(b)
        if x ~= y then if up then return x < y else return x > y end end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
        return a.name:lower() < b.name:lower()
    end)
    return rows
end

-- Numbers for one guild: members known, online, average level, class counts.
function AP.GuildStats(guild)
    local rows = AP.Directory()
    local st = { n = 0, online = 0, sum = 0, classes = {}, top = {} }
    for _, r in ipairs(rows) do
        if r.guild == guild then
            st.n = st.n + 1
            st.sum = st.sum + (r.level or 0)
            if r.online then st.online = st.online + 1 end
            if r.class then st.classes[r.class] = (st.classes[r.class] or 0) + 1 end
            st.top[#st.top + 1] = r
        end
    end
    st.avg = st.n > 0 and math.floor(st.sum / st.n + 0.5) or 0
    table.sort(st.top, function(a, b)
        if a.online ~= b.online then return a.online end
        return (a.level or 0) > (b.level or 0)
    end)
    return st
end

-- The professions in the directory, for the filter chips.
function AP.Professions()
    local seen, out = {}, {}
    for _, r in ipairs(AP.Directory()) do
        for _, p in ipairs(r.profs or {}) do if not seen[p] then seen[p] = true; out[#out + 1] = p end end
    end
    table.sort(out)
    return out
end

-- Item names for the crafter search. The pact's crafter directory holds item ids only, so the names come from
-- this client's own recipes and the game's item cache; an item the game has not told us about yet is asked for,
-- and the list fills in as the answers arrive. Built a slice at a time so opening the tab never stutters.
local items = { list = {}, names = {}, ids = nil, stamp = nil, building = false, dirty = false }

-- This guild's own crafter directory, built from the recipes this client holds (the same thing it
-- publishes to the pact). The pact's stored copy skips our own guild, so a one-guild alliance
-- would otherwise have nothing to search.
local function ownBlob()
    local S = GuildOS.AllianceSync
    if not (S and S._BuildCraft and GuildOS.db and GuildOS.db.recipes) then return nil end
    local ok, blob = pcall(S._BuildCraft, GuildOS.db.recipes, S.CRAFT_CAP)
    if ok and type(blob) == "table" then return blob end
    return nil
end

local function ownStamp()
    local n = 0
    for _, profs in pairs((GuildOS.db and GuildOS.db.recipes) or {}) do
        n = n + 1
        for _, list in pairs(type(profs) == "table" and profs or {}) do
            if type(list) == "table" then n = n + #list end
        end
    end
    return n
end

local function craftStamp()
    local A = ally()
    local pact = A and A:Get()
    local store = (GuildOS.db and GuildOS.db.allianceData) or {}
    local sum, n = ownStamp(), 0
    if pact then
        for g in pairs(pact.guilds or {}) do
            local e = store[g] and store[g].craft
            if e then sum = sum + (tonumber(e.rev) or 0); n = n + 1 end
        end
    end
    return n .. ":" .. sum
end

local function pactCraftIds()
    local A = ally()
    local pact = A and A:Get()
    local store = (GuildOS.db and GuildOS.db.allianceData) or {}
    local ids, order = {}, {}
    local function take(rows)
        for _, row in ipairs(rows or {}) do
            local id = tonumber(row.id)
            if id and not ids[id] then ids[id] = true; order[#order + 1] = id end
        end
    end
    local ob = ownBlob()
    if ob then take(ob.i) end
    if not pact then return order end
    local mine = A:MyGuildName()
    for g in pairs(pact.guilds or {}) do
        if g ~= mine and not A:IsBlocked(g) then
            local e = store[g] and store[g].craft
            for _, row in ipairs((e and e.data and e.data.i) or {}) do
                local id = tonumber(row.id)
                if id and not ids[id] then ids[id] = true; order[#order + 1] = id end
            end
        end
    end
    return order
end

-- Names this guild's own recipes carry, by item id: they need no lookup.
local function ownNames()
    local out = {}
    for _, profs in pairs((GuildOS.db and GuildOS.db.recipes) or {}) do
        for _, list in pairs(type(profs) == "table" and profs or {}) do
            for _, r in ipairs(type(list) == "table" and list or {}) do
                if type(r) == "table" and r.itemId and type(r.name) == "string" and not r.name:find("^#") then out[tonumber(r.itemId)] = r.name end
            end
        end
    end
    return out
end

local function itemName(id, own)
    local n = items.names[id] or own[id]
    if n then return n end
    if C_Item and C_Item.GetItemNameByID then n = C_Item.GetItemNameByID(id) end
    if not n and GetItemInfo then n = GetItemInfo(id) end
    if n and n ~= "" then return n end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return nil
end

local function finishItems()
    local list = {}
    for id, name in pairs(items.names) do list[#list + 1] = { id = id, name = name, lname = name:lower() } end
    table.sort(list, function(a, b) if a.lname ~= b.lname then return a.lname < b.lname end return a.id < b.id end)
    items.list = list
    items.building = false
    if items.onReady then pcall(items.onReady) end
end

function AP.BuildItemIndex(force)
    local stamp = craftStamp()
    if items.building then return end
    if not force and items.stamp == stamp and not items.dirty then return end
    if items.stamp ~= stamp then items.evRebuilds = 0 end
    items.stamp, items.dirty, items.building = stamp, false, true
    local ids, own, pos = pactCraftIds(), ownNames(), 1
    local function slice()
        local stop = math.min(#ids, pos + 399)
        while pos <= stop do
            local id = ids[pos]
            local n = itemName(id, own)
            if n then items.names[id] = n end
            pos = pos + 1
        end
        if pos <= #ids and C_Timer and C_Timer.After then C_Timer.After(0.05, slice) else finishItems() end
    end
    slice()
end

-- The game answers an item request later: take the new names in, once things quiet down.
local itemFrame
local function watchItems()
    if itemFrame or not (CreateFrame and GuildOS.Compat and GuildOS.Compat.RegisterEvent) then return end
    itemFrame = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(itemFrame, "GET_ITEM_INFO_RECEIVED")
    local wait
    itemFrame:SetScript("OnEvent", function()
        if wait or items.building or not items.ids_requested then return end
        items.evRebuilds = (items.evRebuilds or 0) + 1
        if items.evRebuilds > 6 then return end   -- an id the game never answers must not loop us
        wait = true
        C_Timer.After(1.5, function() wait = nil; items.dirty = true; AP.BuildItemIndex() end)
    end)
end

function AP.ItemsReady() return #items.list > 0, items.building end
function AP.OnItemsReady(fn) items.onReady = fn end
function AP.StartItems() items.ids_requested = true; watchItems(); AP.BuildItemIndex() end

-- Items whose name contains `text`, best first: names that start with it, then shorter names. At most `max`.
function AP.SuggestItems(text, max)
    text = tostring(text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local out = {}
    if #text < 2 then return out end
    local starts, within = {}, {}
    for _, it in ipairs(items.list) do
        local at = it.lname:find(text, 1, true)
        if at == 1 then starts[#starts + 1] = it elseif at then within[#within + 1] = it end
    end
    table.sort(starts, function(a, b) if #a.name ~= #b.name then return #a.name < #b.name end return a.lname < b.lname end)
    table.sort(within, function(a, b) if #a.name ~= #b.name then return #a.name < #b.name end return a.lname < b.lname end)
    for _, t in ipairs({ starts, within }) do
        for _, it in ipairs(t) do
            if #out >= (max or 8) then return out end
            out[#out + 1] = it
        end
    end
    return out
end

-- An item typed by name: its id when exactly one fits (or one matches the whole name), else nil and the matches.
function AP.ResolveItem(text)
    local t = tostring(text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if #t < 2 then return nil, {} end
    local exact
    for _, it in ipairs(items.list) do
        if it.lname == t then exact = it; break end
    end
    if exact then return exact.id, { exact } end
    local m = AP.SuggestItems(t, 20)
    if #m == 1 then return m[1].id, m end
    return nil, m
end

function AP.ItemName(id) return items.names[tonumber(id)] end

-- The recipes an allied character is known to craft, from the synced crafter directory of their guild.
-- Optionally for one profession. Returns { { id, name, prof } } sorted by name; empty when nothing is held.
function AP.RecipesOf(name, guild, prof)
    local out = {}
    local store = GuildOS.db and GuildOS.db.allianceData
    local entry = store and guild and store[guild] and store[guild].craft
    local blob = entry and entry.data
    local A = ally()
    if A and guild and guild == A:MyGuildName() then blob = ownBlob() or blob end
    if type(blob) ~= "table" or type(blob.i) ~= "table" or type(blob.c) ~= "table" then return out end
    local want = tostring(name or ""):match("^([^-]+)") or ""
    want = want:lower()
    local mine = {}
    for idx, c in ipairs(blob.c) do
        if type(c) == "table" and c.n and tostring(c.n):lower():match("^([^-]+)") == want and (not prof or c.p == prof) then
            mine[idx] = c.p
        end
    end
    if next(mine) == nil then return out end
    for _, it in ipairs(blob.i) do
        for _, ci in ipairs(it.c or {}) do
            if mine[ci] then
                local id = tonumber(it.id)
                out[#out + 1] = { id = id, name = AP.ItemName(id) or ("item " .. tostring(id)), prof = mine[ci] }
                break
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Who can craft an item (by id, link or name), across the pact's synced crafter directory.
function AP.FindCrafters(text)
    local A = ally()
    local id = tonumber(tostring(text or ""):match("item:(%d+)")) or tonumber(text)
    if not id then
        local rid, matches = AP.ResolveItem(text)
        if rid then
            id = rid
        elseif matches and #matches > 1 then
            return nil, "Several items match. Pick one from the list that drops down as you type."
        elseif #items.list == 0 then
            local _, building = AP.ItemsReady()
            return nil, building and "Still reading item names. Try again in a moment." or "Type an item name, or paste an item link or an item id."
        else
            return nil, "No item by that name that anyone in the pact is known to craft."
        end
    end
    local list = {}
    if A and A.FindCrafters then
        local ok, got = pcall(A.FindCrafters, A, id)
        if ok and type(got) == "table" then list = got end
    end
    -- Our own guild is not in the pact's stored copy: add it from the recipes held here.
    local S, ob = GuildOS.AllianceSync, ownBlob()
    if S and S._ReadCraft and ob and A then
        local mine = A:MyGuildName()
        for _, c in ipairs(S._ReadCraft(ob, id)) do
            local on = false
            if A.IsPeerOnline then local ok2, v = pcall(A.IsPeerOnline, A, c.name); on = ok2 and v and true or false end
            list[#list + 1] = { name = c.name, guild = mine, prof = c.prof, online = on }
        end
        table.sort(list, function(a, b)
            if a.online ~= b.online then return a.online end
            if a.guild ~= b.guild then return tostring(a.guild) < tostring(b.guild) end
            return a.name < b.name
        end)
    end
    return list, nil, id
end

----------------------------------------------------------------------
-- Health strip: a few facts about whether the alliance is working.
----------------------------------------------------------------------
function AP.Health()
    local A = ally()
    local out = {}
    local chat = GuildOS.AllianceChat
    local s = A and A:Summary()
    if not s then return out end
    -- Chat: being in the channel is not the same as hearing it (1.51.19). Say when each other guild was last heard,
    -- and whether lines reached us by relay that the channel never brought.
    local link = GuildOS.AllianceLink
    local h = link and link.health or {}
    local missed = tonumber(h.window) or 0
    if not s.connected then out[#out + 1] = { "bad", "Chat not connected" }
    elseif missed > 0 then out[#out + 1] = { "warn", string.format("Chat: %d line%s missed (relay)", missed, missed == 1 and "" or "s") }
    else out[#out + 1] = { "ok", "Chat connected" } end
    local heard = link and link.Store and link:Store().heard or {}
    for _, g in ipairs(s.guilds) do
        if not g.isMine then
            local at = heard[g.name]
            local age = at and (now() - at) or nil
            local tag = (GuildOS.AllianceChat and GuildOS.AllianceChat.ShortTag and GuildOS.AllianceChat.ShortTag(g.name)) or g.name
            out[#out + 1] = { (age and age < 2 * 3600) and "ok" or (age and "warn" or "warn"),
                "Heard " .. tag .. ": " .. (age and (GuildOS:TimeAgo(at)) or "not this session") }
        end
    end
    if (tonumber(h.rejoins) or 0) > 0 and h.lastRejoin then
        out[#out + 1] = { "ok", "Rejoined " .. GuildOS:TimeAgo(h.lastRejoin) }
    end
    local stale, worst = 0, 0
    for _, g in ipairs(s.guilds) do
        if not g.live and not g.isMine then
            local age = g.ts and (now() - g.ts) or math.huge
            if age > 3 * DAY then stale = stale + 1 end
            if age ~= math.huge and age > worst then worst = age end
        end
    end
    if stale > 0 then out[#out + 1] = { "warn", string.format("%d guild%s not synced in 3+ days", stale, stale == 1 and "" or "s") }
    else out[#out + 1] = { "ok", "All guilds synced" } end
    local JR = GuildOS.JoinRequests
    if JR and JR.OpenCount and A.IsMyAmbassador and A:IsMyAmbassador() then
        local okc, n = pcall(JR.OpenCount, JR, "alliance")
        n = okc and n or 0
        if n > 0 then out[#out + 1] = { "warn", string.format("%d application%s waiting", n, n == 1 and "" or "s") } end
    end
    local bridge = s.bridge
    -- The bridge's character name only: the realm and its long label belong in a tooltip, not the strip.
    local bshort = bridge and ((tostring(bridge):match("^([^%-]+)")) or bridge) or nil
    out[#out + 1] = { bridge and "ok" or "warn", bshort and ("Bridge: " .. bshort) or "No bridge online", full = bridge }
    local muted = #AP.MutedList()
    if muted > 0 then out[#out + 1] = { "ok", muted .. " muted" } end
    if AP.IsQuiet() then out[#out + 1] = { "ok", "Quiet hours" } end
    return out
end

----------------------------------------------------------------------
-- Events: reminders, slot requests I made, and a text to copy.
----------------------------------------------------------------------
function AP.AllEvents()
    local cal = GuildOS.Calendar
    local ev = {}
    for _, e in ipairs((cal and cal.AllianceEvents and cal:AllianceEvents()) or {}) do ev[#ev + 1] = e end
    for _, e in ipairs((cal and cal.OwnAllianceEvents and cal:OwnAllianceEvents()) or {}) do ev[#ev + 1] = e end
    table.sort(ev, function(a, b) return (a.when or 0) < (b.when or 0) end)
    return ev
end

function AP.Requested(ev) return ev and AP.DB().requested[tostring(ev.id)] ~= nil end

function AP.EventText(ev)
    if not ev then return "" end
    return string.format("%s (%s) - %s, %d/%s signed up",
        ev.title or "?", ev.guild or "?", date("%a %b %d, %H:%M", ev.when or 0),
        ev.yes or 0, (tonumber(ev.size) == 0) and "no limit" or tostring(ev.size or "?"))
end

function AP.CheckReminders()
    local d = AP.DB()
    if not d.reminders then return end
    local t = now()
    for _, ev in ipairs(AP.AllEvents()) do
        local left = (ev.when or 0) - t
        local key = tostring(ev.id) .. ":" .. tostring(ev.when)
        if left > 0 and left <= 15 * 60 and not d.reminded[key] then
            d.reminded[key] = t
            GuildOS:Print(string.format("Alliance event in %d min: %s (%s)", math.max(1, math.ceil(left / 60)), ev.title or "?", ev.guild or "?"))
        end
    end
    for k, ts in pairs(d.reminded) do if t - ts > 2 * DAY then d.reminded[k] = nil end end
end

----------------------------------------------------------------------
-- Bulletin "seen": reading a post tells the ambassadors of the guild that posted it. They see the counts.
----------------------------------------------------------------------
local function recordSeen(id, guild, who)
    local d = AP.DB()
    id = tostring(id or ""):sub(1, 40)
    if id == "" or not guild then return end
    d.seen[id] = d.seen[id] or {}
    d.seen[id][guild] = d.seen[id][guild] or {}
    d.seen[id][guild][lower(who)] = true
    local n = 0
    for _ in pairs(d.seen) do n = n + 1 end
    if n > 40 then
        local oldest
        for k in pairs(d.seen) do if not oldest or k < oldest then oldest = k end end
        d.seen[oldest] = nil
    end
end

function AP.NoteBulletinViewed()
    local A = ally()
    local pact = A and A:Get()
    if not pact or not A.BoardPosts then return end
    local d = AP.DB()
    local mine = A:MyGuildName()
    local posts = A:BoardPosts() or {}
    for i = 1, math.min(#posts, 3) do
        local p = posts[i]
        if p and p.id and not d.sent[tostring(p.id)] then
            d.sent[tostring(p.id)] = true
            if p.guild == mine then
                recordSeen(p.id, mine, me())
            elseif p.guild then
                pcall(A.SendToAmbassadors, A, p.guild, "SEEN", { id = tostring(p.id), g = mine }, 2)
            end
        end
    end
end

-- Totals for a post: the number of readers and a per-guild map. Only the posting guild's ambassadors hold this.
function AP.SeenCount(postId)
    local rec = AP.DB().seen[tostring(postId or "")]
    local total, by = 0, {}
    for g, set in pairs(rec or {}) do
        local n = 0
        for _ in pairs(set) do n = n + 1 end
        by[g] = n
        total = total + n
    end
    return total, by
end

----------------------------------------------------------------------
-- Boot
----------------------------------------------------------------------
local booted = false
function AP.Hook()
    if booted then return end
    local A = ally()
    if not A then return end
    booted = true
    hookAlly(A)
    local cal = GuildOS.Calendar
    wrap(cal, "RequestAllianceSlot", function(r1, _, _, _, evId)
        if r1 and evId ~= nil then AP.DB().requested[tostring(evId)] = now() end
    end)
    if A.RegisterOp then
        A:RegisterOp("SEEN", function(data, sender, guild)
            if type(data) ~= "table" or not data.id or not guild then return end
            recordSeen(data.id, guild, sender)
        end)
    end
    local function tick()
        pcall(AP.Poll)
        pcall(AP.CheckReminders)
        if C_Timer and C_Timer.After then C_Timer.After(30, tick) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(8, tick) end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    if C_Timer and C_Timer.After then C_Timer.After(5, function() pcall(AP.Hook) end) end
end)
