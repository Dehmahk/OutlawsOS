----------------------------------------------------------------------
-- Guild OS - Professions (WoW: Forever, issue #31)
--
-- Every member's professions, levels and recipes, by skill-line and recipe ID. The player's
-- own come from GetProfessionInfo and, recipe by recipe, IsPlayerSpell over the static catalog
-- (Data/ProfCatalogForever.lua): nobody has to open a window. Members without the addon come
-- from the Communities roster (the profession, no rank). ProfSync carries the addon records
-- between guildmates; Project() keeps the legacy shapes (members[].professions, db.recipes)
-- that the roster, member detail, recipes panel, tooltips, CraftNet and the export read.
----------------------------------------------------------------------
if GuildOS.Client.isAnniversary then return end

local Professions = {}
GuildOS.Professions = Professions

local Compat = GuildOS.Compat
local LibDeflate = LibStub("LibDeflate")

Professions.MAX_LINES = 7
Professions.MAX_RECIPES = 1500
Professions.MAX_EXTRA = 200
local SCAN_DELAY = 2      -- seconds of quiet before a rescan
local WINDOW_DELAY = 1    -- the window fires TRADE_SKILL_LIST_UPDATE in bursts
local NATIVE_EVERY = 60   -- the Communities roster is read at most this often

local function catalog() return GuildOS.ProfCatalog end

function Professions.OwnKey()
    return GuildOS:GetPlayerKey(Compat.PlayerName())
end

-- The member key for a name as the guild roster, the Communities roster or a sender writes it,
-- by the roster's own rule (the name's suffix, else the client's realm), so every record lands
-- under the key the roster, the fallback and the prune look up.
function Professions.KeyFor(name)
    if type(name) ~= "string" or name == "" then return nil end
    return GuildOS:GetPlayerKey(name:match("^([^-]+)") or name, name:match("-(.+)$"))
end

-- Sorted copy of a list of positive integer IDs, duplicates dropped; nil when it is not a
-- table of IDs or runs past cap.
function Professions.IdList(t, cap)
    if type(t) ~= "table" or #t > cap then return nil end
    local out, seen = {}, {}
    for i = 1, #t do
        local v = t[i]
        if type(v) ~= "number" or v < 1 or v > 2147483647 or v % 1 ~= 0 then return nil end
        if not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    table.sort(out)
    return out
end

-- Adler-32 of the sorted recipe and extra IDs: what a summary announces and a list must match.
function Professions.Hash(recipes, extra)
    local all = {}
    for _, v in ipairs(recipes or {}) do all[#all + 1] = v end
    for _, v in ipairs(extra or {}) do all[#all + 1] = v end
    table.sort(all)
    return LibDeflate:Adler32(table.concat(all, ","))
end

-- One table per distinct recipe, shared by everyone who knows it. db.recipes holds {name, itemId, spellId}
-- for every crafter, and on this guild 24,600 entries were only 1,160 different recipes: about 4 MB of
-- identical tables. Entries are only ever read, so a shared one is safe; a table with any other field
-- is left as it is.
local sharedRecipe = {}
local function shareEntry(e)
    -- An entry with no spellId is one EnrichStoredRecipes may still fill in, per crafter: not shared.
    if type(e) ~= "table" or e.spellId == nil then return e end
    for k in pairs(e) do
        if k ~= "name" and k ~= "itemId" and k ~= "spellId" then return e end
    end
    local sig = tostring(e.spellId) .. "|" .. tostring(e.itemId) .. "|" .. tostring(e.name)
    local hit = sharedRecipe[sig]
    if hit then return hit end
    sharedRecipe[sig] = e
    return e
end

-- On disk, db.recipes is packed (1.53.00): every crafter's {name, itemId, spellId} tables made ~32,000
-- copies of ~1,200 recipes in the saved file (2.5 MB), each read back as its own table at login. At logout
-- it is written as one dictionary of recipes and a string of spell IDs per crafter and profession
-- (db.recipesPacked); right after the guild's db is loaded it is opened back into db.recipes, every entry
-- shared. An entry that doesn't fit the dictionary (no spellId, another field, a name that differs) is kept
-- as it is under `loose`. If the packing fails nothing is dropped: db.recipes is only cleared once the packed
-- copy is complete.
function Professions.PackRecipes(db)
    local all = db and db.recipes
    if type(all) ~= "table" or not next(all) then return end
    local names, items, crafters, loose = {}, {}, {}, {}
    for key, profs in pairs(all) do
        if type(profs) == "table" then
            for prof, list in pairs(profs) do
                if type(list) == "table" then
                    local ids, odd = {}, nil
                    for i = 1, #list do
                        local e = list[i]
                        local plain = type(e) == "table" and type(e.spellId) == "number" and type(e.name) == "string"
                        if plain then
                            for k in pairs(e) do if k ~= "name" and k ~= "itemId" and k ~= "spellId" then plain = false break end end
                        end
                        if plain then
                            local id = e.spellId
                            if names[id] == nil then names[id], items[id] = e.name, e.itemId or false
                            elseif names[id] ~= e.name or (items[id] or nil) ~= e.itemId then plain = false end
                        end
                        if plain then ids[#ids + 1] = e.spellId
                        else odd = odd or {}; odd[#odd + 1] = e end
                    end
                    if #ids > 0 then
                        crafters[key] = crafters[key] or {}
                        crafters[key][prof] = table.concat(ids, ",")
                    end
                    if odd then
                        loose[key] = loose[key] or {}
                        loose[key][prof] = odd
                    end
                end
            end
        end
    end
    db.recipesPacked = { v = 1, names = names, items = items, c = crafters, loose = loose }
    db.recipes = nil
end

function Professions.UnpackRecipes(db)
    local pk = db and db.recipesPacked
    if type(pk) ~= "table" or pk.v ~= 1 then return end
    db.recipes = db.recipes or {}
    local all = db.recipes
    local entry = {}
    local function get(id)
        local e = entry[id]
        if not e and pk.names[id] then
            e = shareEntry({ name = pk.names[id], itemId = pk.items[id] or nil, spellId = id })
            entry[id] = e
        end
        return e
    end
    for key, profs in pairs(pk.c or {}) do
        if all[key] == nil then          -- a crafter already loaded the long way keeps theirs
            local out = {}
            for prof, str in pairs(profs) do
                local list = {}
                for id in string.gmatch(str, "%d+") do
                    local e = get(tonumber(id))
                    if e then list[#list + 1] = e end
                end
                out[prof] = list
            end
            for prof, odd in pairs((pk.loose or {})[key] or {}) do
                out[prof] = out[prof] or {}
                for _, e in ipairs(odd) do table.insert(out[prof], e) end
            end
            all[key] = out
        end
    end
    for key, profs in pairs(pk.loose or {}) do
        if all[key] == nil then all[key] = profs end
    end
    db.recipesPacked = nil
end

-- packed at logout (and /reload): the last thing written to the saved file
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function()
        if GuildOS.db then pcall(Professions.PackRecipes, GuildOS.db) end
    end)
end

function Professions:ShareRecipeEntries()
    local all = GuildOS.db and GuildOS.db.recipes
    if type(all) ~= "table" then return 0 end
    local before, n = 0, 0
    for _, profs in pairs(all) do
        if type(profs) == "table" then
            for _, list in pairs(profs) do
                if type(list) == "table" then
                    for i = 1, #list do
                        before = before + 1
                        local e = list[i]
                        local shared = shareEntry(e)
                        if shared ~= e then list[i] = shared; n = n + 1 end
                    end
                end
            end
        end
    end
    return n
end

function Professions:Initialize()
    GuildOS.db.professions = GuildOS.db.professions or {}
    Compat.After(6, function() GuildOS:SafeCall(Professions.ShareRecipeEntries, Professions) end)
    self.index, self.scanned, self.nativeAt = nil, false, 0
    local f = CreateFrame("Frame")
    for _, event in ipairs({ "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_SKILL_LINE",
                             "TRADE_SKILL_LIST_UPDATE", "GUILD_ROSTER_UPDATE" }) do
        Compat.RegisterEvent(f, event)
    end
    f:SetScript("OnEvent", function(_, event, ...) Professions:OnEvent(event, ...) end)
    Compat.After(4, function() Professions:Scan() end)
end

function Professions:OnEvent(event, arg1)
    if event == "TRADE_SKILL_LIST_UPDATE" then
        self:ScheduleWindow()
    elseif event == "GUILD_ROSTER_UPDATE" then
        self:ReadNative()
    elseif event == "NEW_RECIPE_LEARNED" then
        self:AddLearned(arg1)
    else
        self:ScheduleScan()
    end
end

function Professions:ScheduleScan()
    if self.scanPending then return end
    self.scanPending = true
    Compat.After(SCAN_DELAY, function()
        self.scanPending = false
        self:Scan()
    end)
end

function Professions:ScheduleWindow()
    if self.windowPending then return end
    self.windowPending = true
    Compat.After(WINDOW_DELAY, function()
        self.windowPending = false
        self:ReadWindow()
    end)
end

----------------------------------------------------------------------
-- The player's own professions
----------------------------------------------------------------------
function Professions:ReadLine(line, rank, maxRank, old)
    local cat = catalog()
    local recipes, extra = {}, {}
    for _, id in ipairs(cat.byLine[line] or {}) do
        if Compat.IsPlayerSpell(id) then recipes[#recipes + 1] = id end
    end
    -- The extras held, and any NEW_RECIPE_LEARNED brought since the last scan; one the catalog now
    -- lists (it was regenerated) is a plain recipe again.
    local seen = {}
    for _, source in ipairs({ (old and old.extra) or {}, (self.pendingExtra and self.pendingExtra[line]) or {} }) do
        for _, id in ipairs(source) do
            if not seen[id] and #extra < self.MAX_EXTRA and not cat.recipes[id] and Compat.IsPlayerSpell(id) then
                seen[id] = true
                extra[#extra + 1] = id
            end
        end
    end
    table.sort(extra)
    local spec
    for specID, specLine in pairs(cat.specs) do
        if specLine == line and Compat.IsPlayerSpell(specID) and (not spec or specID < spec) then spec = specID end
    end
    return { rank = tonumber(rank) or 0, max = tonumber(maxRank) or 0, spec = spec, recipes = recipes,
             extra = extra, n = #recipes + #extra, h = self.Hash(recipes, extra) }
end

local function sameLine(a, b)
    -- The hash covers recipes and extra together: an extra the catalog now lists moves between them.
    return b ~= nil and a.rank == b.rank and a.max == b.max and a.spec == b.spec and a.h == b.h
        and #a.extra == #(b.extra or {})
end

-- Read the player's professions, specializations and learned recipes. Returns true when the
-- record changed (and then republishes the summary).
function Professions:Scan()
    local cat = catalog()
    local key = self.OwnKey()
    if not (cat and key) then return false end
    self.scanned = true
    local old = GuildOS.db.professions[key]
    local oldProfs = (old and old.src == "addon" and old.profs) or {}
    local profs = {}
    local slots = { Compat.GetProfessions() }
    for i = 1, table.maxn(slots) do
        local index = slots[i]
        if type(index) == "number" then
            local _, _, rank, maxRank, _, _, line = Compat.GetProfessionInfo(index)
            if type(line) == "number" and cat.professions[line] then
                profs[line] = self:ReadLine(line, rank, maxRank, oldProfs[line])
            end
        end
    end
    self.pendingExtra = nil
    local changed = not old or old.src ~= "addon"
    for line, p in pairs(profs) do
        if not sameLine(p, oldProfs[line]) then changed = true end
    end
    for line in pairs(oldProfs) do
        if not profs[line] then changed = true end
    end
    if not changed then return false end
    GuildOS.db.professions[key] = { src = "addon", ts = GetServerTime(), profs = profs }
    self:Changed(key)
    if GuildOS.ProfSync then GuildOS.ProfSync:ScheduleSummary() end
    return true
end

-- The own window, once settled: learned recipes the catalog lacks become the line's extra
-- (a beta build newer than the catalog).
function Professions:ReadWindow()
    local cat = catalog()
    local line, learned = Compat.TradeSkillLearned()
    local key = self.OwnKey()
    local rec = key and GuildOS.db.professions[key]
    local p = line and rec and rec.src == "addon" and rec.profs[line]
    if not (cat and p) then return end
    local extra = {}
    for _, id in ipairs(learned) do
        if not cat.recipes[id] then extra[#extra + 1] = id end
    end
    extra = self.IdList(extra, self.MAX_EXTRA) or p.extra
    local h = self.Hash(p.recipes, extra)
    if h == p.h then return end
    p.extra, p.h, p.n = extra, h, #p.recipes + #extra
    rec.ts = GetServerTime()
    self:Changed(key)
    if GuildOS.ProfSync then GuildOS.ProfSync:ScheduleSummary() end
end

-- NEW_RECIPE_LEARNED: a recipe the catalog lacks, learned with the window closed, becomes extra
-- on its line; the scan that follows picks up everything the catalog has.
function Professions:AddLearned(recipeID)
    local cat = catalog()
    if type(recipeID) == "number" and cat and not cat.recipes[recipeID] then
        local line = Compat.RecipeLine(recipeID)
        if line then
            -- Held until the scan, which rebuilds the line and its hash together.
            self.pendingExtra = self.pendingExtra or {}
            self.pendingExtra[line] = self.pendingExtra[line] or {}
            table.insert(self.pendingExtra[line], recipeID)
        end
    end
    self:ScheduleScan()
end

----------------------------------------------------------------------
-- Members without the addon: the Communities roster's professions, no rank
----------------------------------------------------------------------
function Professions:ReadNative()
    local now = GetServerTime()
    if now - (self.nativeAt or 0) < NATIVE_EVERY then return end
    self.nativeAt = now
    local cat = catalog()
    -- Protected: the roster's fields can be secret in a chat lockdown.
    local ok, members = pcall(Compat.GuildMemberProfessions)
    if not (cat and ok and members) then return end
    local db = GuildOS.db.professions
    for _, m in ipairs(members) do
        local key = self.KeyFor(m.name)
        local rec = key and db[key]
        if key and (not rec or rec.src == "native") then
            local profs = {}
            for _, line in ipairs(m.lines) do
                if cat.professions[line] then profs[line] = {} end
            end
            local same = rec ~= nil
            for line in pairs(profs) do
                if not (rec and rec.profs[line]) then same = false end
            end
            for line in pairs((rec and rec.profs) or {}) do
                if not profs[line] then same = false end
            end
            if not next(profs) then
                if rec then
                    db[key] = nil
                    self:Changed(key)
                end
            elseif not same then
                db[key] = { src = "native", ts = now, profs = profs }
                self:Changed(key)
            end
        end
    end
end

----------------------------------------------------------------------
-- Queries
----------------------------------------------------------------------
function Professions:Get(key) return GuildOS.db.professions[key] end

-- A line's recipe and extra lists: the current ones, or while a changed list is on its way the
-- previous ones, so a crafter who learned one recipe does not vanish meanwhile.
local function lists(e)
    if e.recipes then return e.recipes, e.extra or {} end
    return e.stale or {}, e.staleExtra or {}
end
Professions.Lists = lists

function Professions:CraftersOf(recipeID)
    if not self.index then
        local index = {}
        for key, rec in pairs(GuildOS.db.professions) do
            for _, e in pairs(rec.profs) do
                for _, list in ipairs({ lists(e) }) do
                    for _, id in ipairs(list) do
                        local keys = index[id] or {}
                        index[id] = keys
                        -- A recipe two of this member's professions share is listed once.
                        if keys[#keys] ~= key then keys[#keys + 1] = key end
                    end
                end
            end
        end
        for _, keys in pairs(index) do table.sort(keys) end
        self.index = index
    end
    return self.index[recipeID] or {}
end

function Professions:KnowsRecipe(key, recipeID)
    for _, k in ipairs(self:CraftersOf(recipeID)) do
        if k == key then return true end
    end
    return false
end

function Professions:Members(line)
    local out = {}
    for key, rec in pairs(GuildOS.db.professions) do
        if rec.profs[line] then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

----------------------------------------------------------------------
-- What ProfSync sends and applies
----------------------------------------------------------------------
function Professions:OwnSummary()
    if not self.scanned then self:Scan() end
    local rec = GuildOS.db.professions[self.OwnKey()]
    local out = {}
    for line, e in pairs((rec and rec.src == "addon" and rec.profs) or {}) do
        out[line] = { r = e.rank, m = e.max, s = e.spec, h = e.h, n = e.n }
    end
    return out
end

function Professions:OwnLine(line)
    local rec = GuildOS.db.professions[self.OwnKey()]
    return (rec and rec.src == "addon" and rec.profs[line]) or nil
end

local function int(v, lo, hi)
    return type(v) == "number" and v >= lo and v <= hi and v % 1 == 0
end

-- A guildmate's summary. Returns the lines whose recipe list this client still needs, or nil
-- when the summary is malformed (then nothing is applied).
function Professions:ApplySummary(key, p)
    local cat = catalog()
    if not cat or type(p) ~= "table" then return nil end
    local lines, count = {}, 0
    for line, s in pairs(p) do
        count = count + 1
        if count > self.MAX_LINES or type(s) ~= "table" or not cat.professions[line]
            or not int(s.r, 0, 1000) or not int(s.m, 0, 1000) or not int(s.h, 0, 4294967295)
            or not int(s.n, 0, self.MAX_RECIPES + self.MAX_EXTRA)
            or (s.s ~= nil and not int(s.s, 1, 2147483647)) then
            return nil
        end
        lines[line] = s
    end
    local db = GuildOS.db.professions
    local old = db[key]
    local oldProfs = (old and old.src == "addon" and old.profs) or {}
    local same = old ~= nil and old.src == "addon"
    for line, s in pairs(lines) do
        local o = oldProfs[line]
        if not (o and o.rank == s.r and o.max == s.m and o.spec == s.s and o.h == s.h) then same = false end
    end
    for line in pairs(oldProfs) do
        if not lines[line] then same = false end
    end
    local need = {}
    if same then
        -- The heartbeat or an ask's answer: nothing to rebuild, only lists still missing to ask for.
        for line, e in pairs(oldProfs) do
            if not e.recipes then need[#need + 1] = line end
        end
        table.sort(need)
        return need
    end
    local profs = {}
    for line, s in pairs(lines) do
        local o = oldProfs[line]
        local e = { rank = s.r, max = s.m, spec = s.s, h = s.h, n = s.n }
        if o and o.h == s.h and o.recipes then
            e.recipes, e.extra = o.recipes, o.extra
        elseif s.n == 0 then
            e.recipes, e.extra = {}, {}
        else
            need[#need + 1] = line
            if o then e.stale, e.staleExtra = lists(o) end
        end
        profs[line] = e
    end
    db[key] = { src = "addon", ts = GetServerTime(), profs = profs }
    self:Changed(key)
    table.sort(need)
    return need
end

-- A guildmate's recipe list for one line. Stored only when the IDs hash to what the list
-- says and to what that member's latest summary announced, and not already held.
function Professions:ApplyList(key, line, h, recipes, extra)
    local rec = GuildOS.db.professions[key]
    local e = rec and rec.src == "addon" and rec.profs[line]
    if not e or e.h ~= h or e.recipes then return false end
    recipes = self.IdList(recipes or {}, self.MAX_RECIPES)
    extra = self.IdList(extra or {}, self.MAX_EXTRA)
    if not recipes or not extra or self.Hash(recipes, extra) ~= h then return false end
    e.recipes, e.extra, e.stale, e.staleExtra = recipes, extra, nil, nil
    self:Changed(key)
    return true
end

----------------------------------------------------------------------
-- Legacy adapter
----------------------------------------------------------------------
function Professions:Changed(key)
    self.index = nil
    self:Project(key)
end

-- A member's professions in DataCollector's shape ({ name, rank, maxRank, isPrimary }, canonical
-- English name), or nil when there is no record. A native record has no rank. The roster and
-- GetMemberRecord fall back to this when the member's own row has none: members without the
-- addon, and those on a version that sends no professions on Forever.
function Professions:LegacyList(key)
    local cat = catalog()
    local rec = key and GuildOS.db.professions[key]
    if not (cat and rec) then return nil end
    local list = {}
    for line, e in pairs(rec.profs) do
        local meta = cat.professions[line]
        if meta then
            list[#list + 1] = { name = meta.en, rank = e.rank, maxRank = e.max, isPrimary = meta.primary }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- Write db.recipes[key][name] in RecipeTracker's shape ({ name, itemId, spellId }), which the
-- recipes panel, tooltips, CraftFinder, CraftNet and the alliance directory read. It never
-- creates a db.members row: a row there means the member's own client has spoken.
function Professions:Project(key)
    local cat = catalog()
    local rec = GuildOS.db.professions[key]
    GuildOS.db.recipes = GuildOS.db.recipes or {}
    local byProf = {}
    for line, e in pairs((rec and rec.profs) or {}) do
        local meta = cat.professions[line]
        local recipes, extra = lists(e)
        if meta and (#recipes > 0 or #extra > 0) then
            -- Both lists through this client's catalog: an ID the crafter holds as extra may be one
            -- this (newer) catalog knows, and the tooltips and CraftFinder look crafters up by item.
            local out = {}
            for _, list in ipairs({ recipes, extra }) do
                for _, id in ipairs(list) do
                    local r = cat.recipes[id]
                    local item = r and r[cat.F.out]
                    out[#out + 1] = shareEntry({ name = Compat.GetSpellInfo(id) or ("#" .. id),
                                                 itemId = (item and item > 0) and item or nil, spellId = id })
                end
            end
            byProf[meta.en] = out
        end
    end
    GuildOS.db.recipes[key] = next(byProf) and byProf or nil
end

-- The player's own professions in DataCollector's shape, for the member broadcast. Scans first
-- if the login scan has not run yet, so the broadcast never goes out empty.
function Professions:OwnLegacyList()
    if not self.scanned then self:Scan() end
    return self:LegacyList(self.OwnKey()) or {}
end
