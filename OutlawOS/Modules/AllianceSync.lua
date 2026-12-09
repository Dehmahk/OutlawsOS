----------------------------------------------------------------------
-- Guild OS - Alliance data sync
--
-- Moves domain snapshots (roster, and later craft/events/lfg/board) between
-- allied guilds and then INTO the local guild. Two very different hops:
--
--   cross-guild : bridge  <-> bridge, over WHISPER on the ChehulAlly protocol.
--                 Expensive and rate limited, so it is HEAD/PULL/PUSH: a cheap
--                 revision heartbeat, and a transfer only when someone is behind.
--   intra-guild : bridge  ->  everyone, over SyncService on the GUILD channel.
--                 Free and reliable, so a regular member never sends anything
--                 cross-guild; it just receives.
--
-- WHY THE BRIDGE OWNS THE LOCAL SNAPSHOT: any online member may ANSWER a PULL
-- for its own guild (inside the alliance that data is public, and it removes the
-- single point of failure). For that to be consistent, every member must hold an
-- IDENTICAL copy, so the bridge alone builds and revisions our own guild's
-- snapshot and fans it out. Members never build their own.
--
-- DOMAIN CONTRACT: `build` MUST return a deterministically ordered array (sort
-- your keys), because the fingerprint that decides "did anything change" is a
-- hash of the serialized result. An unordered table would churn the revision.
----------------------------------------------------------------------
local AllianceSync = {}
GuildOS.AllianceSync = AllianceSync

local LibSerialize = LibStub("GuildOS-LibSerialize")

AllianceSync.TICK        = 120   -- seconds between bridge heartbeats
AllianceSync.PUSH_WINDOW = 60    -- min seconds between two PUSHes of a domain to one peer
AllianceSync.ROSTER_CAP  = 1500  -- imported members per guild (1.51.49: was 300, under EKO's size)
AllianceSync.ROSTER_GAP  = 600   -- 1.51.49: min seconds between two roster revisions (a big roster is a big whisper)
AllianceSync.ROSTER_DAY  = 86400 -- ...but at least one a day, so last-online days stay current
AllianceSync.CRAFT_CAP   = 5000  -- imported recipe entries per guild

AllianceSync.STALE_PROBE = 3600  -- seconds of silence before the login probe whispers blind
AllianceSync.NEVER_PROBE = 900   -- seconds between asks to a guild nothing has ever been heard from, once the quick tries are used
AllianceSync.QUICK_PROBE = 45    -- seconds between the first asks (QUICK_TRIES of them) to a guild just joined
AllianceSync.QUICK_TRIES = 8
AllianceSync.STALE_AUTO  = 3600  -- a guild unseen on presence and silent this long is asked again,
AllianceSync.STALE_GAP   = 1800  -- at most this often
AllianceSync.CATCHUP     = 30    -- seconds between the catch-up looks for a guild with no roster yet

AllianceSync.domains = {}   -- [name] = { build = fn, apply = fn, cap = n, priority = string }

-- Observability. A distributed feature with no instrumentation cannot be
-- debugged in the field, which is why the mesh already ships a health line.
AllianceSync.stats = {
    headOut = 0, headIn = 0, pullOut = 0, pullIn = 0,
    pushOut = 0, pushIn = 0, probes = 0, rejected = 0,
}
AllianceSync.seen = {}   -- [guild] = { headIn = ts, pushIn = ts, headOut = ts }

local function mark(guild, field)
    if not guild then return end
    AllianceSync.seen[guild] = AllianceSync.seen[guild] or {}
    AllianceSync.seen[guild][field] = (GetServerTime and GetServerTime()) or time()
end

-- The bridge acts for its guild. When no bridge can be elected at all (nobody online is known to run
-- OutlawOS, which is the case of a one-person guild that has just joined) this client acts as its own.
local function actsAsBridge(ally)
    return ally:AmBridge() or ally:CurrentBridge() == nil
end

local function normKey(name)
    if not name or name == "" then
        return nil
    end
    local short = name:match("^([^-]+)") or name
    local realm = name:match("-(.+)$") or GetRealmName()
    return GuildOS:GetPlayerKey(short, realm)
end

local function Ally()
    return GuildOS.Alliance
end

----------------------------------------------------------------------
-- Pure helpers
----------------------------------------------------------------------

-- Are we behind this peer on a domain?
function AllianceSync.ShouldPull(localRev, remoteRev)
    local r = tonumber(remoteRev)
    if not r then
        return false
    end
    return r > (tonumber(localRev) or 0)
end

-- Simple sliding window. `lastAt` nil means "never sent", which always passes.
function AllianceSync.RateLimitOk(lastAt, now, window)
    if not lastAt then
        return true
    end
    return ((tonumber(now) or 0) - lastAt) >= (tonumber(window) or 0)
end

-- Who may inject an alliance snapshot into our guild over the guild channel.
-- "alliance" is deliberately NOT a SyncService officer domain, because the
-- bridge is usually not an officer, so the trust check lives here instead.
-- 1.51.48: `anyMember` lets any guildmate hand on an allied guild's snapshot (the guild channel only carries
-- guildmates, and StoreRemote keeps only a newer revision), so one member's successful sync reaches everyone.
-- Our OWN guild's snapshot still comes only from the bridge or an officer.
function AllianceSync.TrustedFanout(senderKey, bridgeKey, isOfficer, anyMember)
    if not senderKey or senderKey == "" then
        return false
    end
    if isOfficer or anyMember then
        return true
    end
    return senderKey == bridgeKey
end

-- Compact roster rows, deterministically ordered so the fingerprint is stable.
-- One roster row from an OutlawOS member record (professions, attunements, spec, main), or nil.
local function addonDetail(m, key, altLinks)
    if type(m) ~= "table" or not m.name then return nil end
    local profs
    if type(m.professions) == "table" then
        profs = {}
        for _, p in ipairs(m.professions) do
            if type(p) == "table" and p.name then
                profs[#profs + 1] = { n = p.name, r = tonumber(p.rank) or 0 }
            end
        end
    end
    -- Completed attunements only, as their short codes ("Kara", "SSC"): what "who can we field for X" needs.
    local att
    if type(m.attunements) == "table" then
        for _, a in ipairs(m.attunements) do
            if type(a) == "table" and a.complete and a.short then
                att = att or {}
                att[#att + 1] = a.short
            end
        end
    end
    local main = altLinks and altLinks[key]
    return {
        n = GuildOS:SanitizeUserText(m.name, 24),
        c = m.class,
        l = tonumber(m.level) or 0,
        p = profs,
        a = att,
        s = type(m.spec) == "table" and m.spec.tree or nil,
        -- Retail: the spec's id, so an allied reader names it in their own language (#184).
        si = type(m.spec) == "table" and tonumber(m.spec.specID) or nil,
        m = main and (main:match("^([^-]+)") or main) or nil,
    }
end

-- 1.51.49: the roster an allied guild gets is the GAME's guild roster, everyone in it: name, rank, level, class
-- and days since last online (`lo`, 0 for online or today). Members who run OutlawOS add their professions,
-- attunements, spec and main. Until 1.51.48 it was OutlawOS's own member records only, so a guild where three
-- people ran the addon sent three names. With no game roster to read (not loaded yet, or a test), it falls back
-- to the OutlawOS records as before. Sorted by name, so the same guild always builds the same list.
function AllianceSync._BuildRoster(members, cap, altLinks, rosterRows)
    local out = {}
    cap = tonumber(cap) or AllianceSync.ROSTER_CAP
    members = type(members) == "table" and members or {}
    -- This guild's leaders (EKO.LEADERS) by short name, so an allied reader can show who leads it.
    local leaderRole = {}
    for _, l in ipairs((GuildOS.EKO and GuildOS.EKO.LEADERS) or {}) do
        if type(l) == "table" and l.name and l.role then leaderRole[l.name] = l.role end
    end
    -- OutlawOS records by lowercased short name.
    local byShort = {}
    for key, m in pairs(members) do
        if type(key) == "string" and type(m) == "table" and type(m.name) == "string" then
            byShort[(m.name:match("^([^-]+)") or m.name):lower()] = key
        end
    end
    -- The game roster: passed in by a test, read from the game otherwise.
    if rosterRows == nil and type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
        rosterRows = {}
        for i = 1, GetNumGuildMembers() or 0 do
            local name, rankName, rankIndex, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
            if type(name) == "string" and name ~= "" then
                local days = 0
                if not online and GetGuildRosterLastOnline then
                    local y, mo, d = GetGuildRosterLastOnline(i)
                    days = (tonumber(y) or 0) * 365 + (tonumber(mo) or 0) * 30 + (tonumber(d) or 0)
                end
                rosterRows[#rosterRows + 1] = { name = name, rank = rankName, rankIndex = rankIndex, level = level, class = classFile, days = days }
            end
        end
    end

    if type(rosterRows) == "table" and #rosterRows > 0 then
        local rows = {}
        for _, r in ipairs(rosterRows) do
            local short = r.name:match("^([^-]+)") or r.name
            rows[#rows + 1] = { short = short, r = r }
        end
        table.sort(rows, function(a, b) return a.short:lower() < b.short:lower() end)
        for _, it in ipairs(rows) do
            if #out >= cap then break end
            local r, short = it.r, it.short
            local key = byShort[short:lower()]
            local row = (key and addonDetail(members[key], key, altLinks)) or {}
            row.n = GuildOS:SanitizeUserText(short, 24)
            row.c = r.class or row.c
            row.l = tonumber(r.level) or row.l or 0
            row.rk = (type(r.rank) == "string" and r.rank ~= "") and GuildOS:SanitizeUserText(r.rank, 32) or nil
            -- 1.51.50: a leader is also the Guild Master (rank 0) and anyone whose rank is named "...Officer...",
            -- in every guild. EKO.LEADERS left out the Guild Master, and other guilds had no leaders at all.
            local rkLow = type(r.rank) == "string" and r.rank:lower() or ""
            row.ld = leaderRole[short]
                or ((tonumber(r.rankIndex) == 0) and "Guild Master" or nil)
                or (rkLow:find("officer", 1, true) and "Officer" or nil)
            local days = tonumber(r.days) or 0
            row.lo = days > 0 and math.floor(days) or 0
            out[#out + 1] = row
        end
        return out
    end

    -- Fallback: OutlawOS records only (the pre-1.51.49 roster).
    local keys = {}
    for key in pairs(members) do
        if type(key) == "string" then keys[#keys + 1] = key end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        if #out >= cap then break end
        local row = addonDetail(members[key], key, altLinks)
        if row then
            local short = members[key].name:match("^([^-]+)") or members[key].name
            row.ld = leaderRole[short]
            out[#out + 1] = row
        end
    end
    return out
end

-- The crafter directory, name-indexed so a crafter costs one entry instead of
-- one per recipe. A 100-member guild with ~40 crafters and ~80 recipes each is
-- roughly 3200 pairs; without this indexing the same data would repeat the
-- name 3200 times and blow the payload budget in the spec.
--
--   { c = { { n = "Fulano", p = "Alchemy" }, ... },      -- crafter+profession
--     i = { { id = 12360, c = { 1, 3 } }, ... } }        -- SORTED by id
--
-- `i` is sorted so the fingerprint is stable AND a lookup can binary search.
function AllianceSync._BuildCraft(recipes, cap)
    local out = { c = {}, i = {} }
    if type(recipes) ~= "table" then
        return out
    end
    cap = tonumber(cap) or AllianceSync.CRAFT_CAP

    local crafterSlot, itemMap = {}, {}
    local playerKeys = {}
    for key in pairs(recipes) do
        if type(key) == "string" then
            playerKeys[#playerKeys + 1] = key
        end
    end
    table.sort(playerKeys)

    for _, key in ipairs(playerKeys) do
        local name = key:match("^([^-]+)") or key
        local professions = recipes[key]
        if type(professions) == "table" then
            local profNames = {}
            for prof in pairs(professions) do
                if type(prof) == "string" then
                    profNames[#profNames + 1] = prof
                end
            end
            table.sort(profNames)
            for _, prof in ipairs(profNames) do
                local list = professions[prof]
                if type(list) == "table" then
                    local slot = name .. "\t" .. prof
                    local ci = crafterSlot[slot]
                    if not ci then
                        out.c[#out.c + 1] = { n = name, p = prof }
                        ci = #out.c
                        crafterSlot[slot] = ci
                    end
                    for _, recipe in ipairs(list) do
                        local id = type(recipe) == "table" and tonumber(recipe.itemId)
                        if id then
                            local bucket = itemMap[id]
                            if not bucket then
                                bucket = {}
                                itemMap[id] = bucket
                            end
                            local dup = false
                            for _, existing in ipairs(bucket) do
                                if existing == ci then
                                    dup = true
                                    break
                                end
                            end
                            if not dup then
                                bucket[#bucket + 1] = ci
                            end
                        end
                    end
                end
            end
        end
    end

    local ids = {}
    for id in pairs(itemMap) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    local dropped = 0
    for _, id in ipairs(ids) do
        if #out.i >= cap then
            dropped = #ids - #out.i
            break
        end
        out.i[#out.i + 1] = { id = id, c = itemMap[id] }
    end
    if dropped > 0 then
        GuildOS.Logger.Debug(string.format("Alliance craft: dropped %d items over the cap", dropped))
    end
    return out
end

-- Who, in one guild's directory, can craft `itemId`. Binary search over the
-- sorted item array, so this is cheap enough to call per keystroke.
function AllianceSync._ReadCraft(blob, itemId)
    local out = {}
    if type(blob) ~= "table" or type(blob.i) ~= "table" then
        return out
    end
    itemId = tonumber(itemId)
    if not itemId then
        return out
    end
    local lo, hi = 1, #blob.i
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local entry = blob.i[mid]
        local id = entry and tonumber(entry.id)
        if not id then
            return out
        end
        if id == itemId then
            for _, ci in ipairs(entry.c or {}) do
                local crafter = blob.c and blob.c[ci]
                if crafter and crafter.n then
                    out[#out + 1] = { name = crafter.n, prof = crafter.p }
                end
            end
            return out
        elseif id < itemId then
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    return out
end

----------------------------------------------------------------------
-- Domain registry
----------------------------------------------------------------------
function AllianceSync:Register(domain, spec)
    if type(domain) ~= "string" or type(spec) ~= "table" then
        return
    end
    if type(spec.build) ~= "function" then
        return
    end
    self.domains[domain] = {
        build    = spec.build,
        apply    = spec.apply,
        cap      = tonumber(spec.cap) or 0,
        priority = spec.priority or "NORMAL",
    }
end

----------------------------------------------------------------------
-- 1.51.44: a sync the player asked for (the Sync link, /outlawos alliance sync) says how it went: it asks every
-- other guild, then about 20 seconds later names who answered (with their member count) and who did not.
----------------------------------------------------------------------
-- `only`: one guild's name (a right-click on its tile); nil asks every other guild.
function AllianceSync:SyncNow(only)
    local ally = Ally()
    if not (ally and ally:Get()) then
        GuildOS:Print("This guild is not in an alliance yet.")
        return 0
    end
    local started = (GetServerTime and GetServerTime()) or time()
    local sent, asked, none
    if only then
        sent = self:ProbeGuild(only, nil, 0) or 0
        asked, none = {}, {}
        if sent > 0 then asked[1] = only end
        if sent == 0 then
            GuildOS:Print("|cffff7a5aRoster sync failed:|r " .. only .. " lists no ambassador this client knows, so there was nobody to ask.")
            return 0
        end
    else
        sent, asked, none = self:ProbeStaleGuilds(true)
    end
    sent, asked, none = sent or 0, asked or {}, none or {}
    if sent == 0 then
        GuildOS:Print("|cffff7a5aRoster sync failed:|r no other guild lists an ambassador yet, so there was nobody to ask.")
        return 0
    end
    GuildOS:Print(string.format("Roster sync: asked %d ambassador(s) in %s. Results in about 20 seconds...", sent, table.concat(asked, ", ")))
    local retried = false
    local report
    report = function()
        local okList, failList = {}, {}
        for _, g in ipairs(asked) do
            local seen = AllianceSync.seen[g] or {}
            local heard = math.max(tonumber(seen.headIn) or 0, tonumber(seen.pushIn) or 0)
            if heard >= started then
                local roster = self:Remote(g, "roster")
                local n = roster and type(roster.data) == "table" and #roster.data or 0
                okList[#okList + 1] = g .. (n > 0 and (" (" .. n .. " members)") or "")
            else
                failList[#failList + 1] = g
            end
        end
        if #okList > 0 then
            GuildOS:Print("|cff6fdc6fRoster sync done:|r " .. table.concat(okList, ", ") .. " answered.")
        end
        if #failList > 0 then
            -- 1.51.48: a second round to the next contacts of each guild that did not answer, before giving up.
            if not retried then
                local again = {}
                for _, g in ipairs(failList) do
                    if (self:ProbeGuild(g, nil, 0, self.PROBE_PER) or 0) > 0 then again[#again + 1] = g end
                end
                if #again > 0 then
                    retried = true
                    asked = again
                    GuildOS:Print("Roster sync: no answer yet from " .. table.concat(again, ", ") .. ". Asking their other contacts...")
                    if GuildOS.Compat and GuildOS.Compat.After then GuildOS.Compat.After(20, function() GuildOS:SafeCall(report) end) end
                    local rest = {}
                    for _, g in ipairs(failList) do
                        local found = false
                        for _, a2 in ipairs(again) do if a2 == g then found = true end end
                        if not found then rest[#rest + 1] = g end
                    end
                    failList = rest
                end
            end
        end
        if #failList > 0 then
            local AW = GuildOS.AllianceWho
            local extra = {}
            for _, g in ipairs(failList) do
                local c = AW and AW:Online(g)
                if c then
                    local st = AW.Store and AW:Store()[g]
                    extra[#extra + 1] = g .. ": " .. #c .. ((st and st.capped) and "+" or "") .. " online by /who" .. ((st and st.capped) and " (WoW shows at most 50)" or "")
                end
            end
            GuildOS:Print("|cffff7a5aRoster sync: no answer from|r " .. table.concat(failList, ", ")
                .. ". Nobody there with OutlawOS answered; try again when one of them is on."
                .. (#extra > 0 and (" (" .. table.concat(extra, "; ") .. ")") or ""))
        end
        for _, g in ipairs(none) do
            GuildOS:Print("|cffff7a5aRoster sync:|r nobody with OutlawOS is known in " .. g .. " yet, so nobody there could be asked.")
        end
        none = {}
    end
    if GuildOS.Compat and GuildOS.Compat.After then GuildOS.Compat.After(20, function() GuildOS:SafeCall(report) end)
    elseif C_Timer and C_Timer.After then C_Timer.After(20, report) end
    return sent
end

----------------------------------------------------------------------
-- Snapshot store: db.allianceData[guild][domain] = { rev, data, fp, ts }
----------------------------------------------------------------------
function AllianceSync:_Store()
    GuildOS.db.allianceData = GuildOS.db.allianceData or {}
    return GuildOS.db.allianceData
end

function AllianceSync:Remote(guild, domain)
    local store = GuildOS.db and GuildOS.db.allianceData
    local g = store and store[guild or ""]
    return g and g[domain or ""] or nil
end

function AllianceSync:_Write(guild, domain, rev, data, fp)
    local store = self:_Store()
    store[guild] = store[guild] or {}
    store[guild][domain] = {
        rev  = rev,
        data = data,
        fp   = fp,
        ts   = (GetServerTime and GetServerTime()) or time(),
    }
    self._indexDirty = true
end

-- { [lowercased short name] = { guild = name, row = rosterRow } } across every
-- cached roster. Rebuilt lazily, only after a snapshot actually changed,
-- because the chat filter and the feed hit this on every single line.
function AllianceSync:MemberIndex()
    if self._index and not self._indexDirty then
        return self._index
    end
    local idx = {}
    local store = (GuildOS.db and GuildOS.db.allianceData) or {}
    for guild, domains in pairs(store) do
        local roster = domains.roster
        if roster and type(roster.data) == "table" then
            for _, row in ipairs(roster.data) do
                if type(row) == "table" and type(row.n) == "string" and row.n ~= "" then
                    idx[row.n:lower()] = { guild = guild, row = row }
                end
            end
        end
    end
    -- 1.51.48: who a /who of an allied guild saw online, for a guild whose roster has not come (or a member it
    -- does not hold yet): their guild, class and level, so chat and the member list know them.
    for guild, rec in pairs((GuildOS.db and GuildOS.db.allianceWho) or {}) do
        for _, r in ipairs(type(rec) == "table" and rec.rows or {}) do
            if type(r.n) == "string" and r.n ~= "" and not idx[r.n:lower()] then
                idx[r.n:lower()] = { guild = guild, row = { n = r.n, c = r.c, l = r.l, who = true } }
            end
        end
    end
    self._index = idx
    self._indexDirty = false
    return idx
end

-- Refuses anything that is not strictly newer, so a late PUSH can never
-- overwrite fresher data.
-- An UNREGISTERED domain is still stored on purpose: a newer client may ship a
-- domain this one does not implement yet, and dropping it would stall that
-- domain's revision forever. _Apply simply no-ops for it.
function AllianceSync:StoreRemote(guild, domain, rev, data)
    if type(guild) ~= "string" or guild == "" then
        return false
    end
    if type(domain) ~= "string" or domain == "" then
        return false
    end
    if type(data) ~= "table" then
        return false
    end
    local r = tonumber(rev) or 0
    local cur = self:Remote(guild, domain)
    if cur and r <= (cur.rev or 0) then
        return false
    end
    self:_Write(guild, domain, r, data, nil)
    return true
end

----------------------------------------------------------------------
-- Local snapshot: built and revisioned by the BRIDGE only.
----------------------------------------------------------------------
function AllianceSync:Fingerprint(data)
    local ok, ser = pcall(function() return LibSerialize:Serialize(data) end)
    if not ok or type(ser) ~= "string" then
        return nil
    end
    return GuildOS.Alliance.Hash(ser)
end

-- 1.51.49: a roster's fingerprint without the last-online days (`lo`), which change every day for somebody.
function AllianceSync:RosterPrint(data)
    if type(data) ~= "table" then return nil end
    local copy = {}
    for i, row in ipairs(data) do
        if type(row) == "table" then
            local r = {}
            for k, v in pairs(row) do if k ~= "lo" then r[k] = v end end
            copy[i] = r
        end
    end
    return self:Fingerprint(copy)
end

function AllianceSync:RefreshLocal(domain)
    local spec = self.domains[domain]
    local mine = Ally() and Ally():MyGuildName()
    if not spec or not mine then
        return false
    end
    local ok, data = pcall(spec.build)
    if not ok or type(data) ~= "table" then
        return false
    end
    local cur = self:Remote(mine, domain)
    local now = (GetServerTime and GetServerTime()) or time()
    local fp
    if domain == "roster" then
        -- 1.51.49: the roster is the whole guild now, so it moves only on what matters (joins, leaves, ranks,
        -- levels; never last-online days), at most every ROSTER_GAP, and once a day so those days stay current.
        fp = self:RosterPrint(data)
        local age = now - ((cur and tonumber(cur.rev)) or 0)
        if cur and fp and cur.fp == fp and age < self.ROSTER_DAY then
            return false
        end
        if cur and age < self.ROSTER_GAP then
            return false
        end
    else
        fp = self:Fingerprint(data)
        if cur and fp and cur.fp == fp then
            return false   -- nothing changed; do not burn a revision
        end
    end
    local rev = math.max(((cur and cur.rev) or 0) + 1, now)
    self:_Write(mine, domain, rev, data, fp)
    self:Fanout(mine, domain, rev, data)
    return true
end

----------------------------------------------------------------------
-- Intra-guild fanout (free, reliable, guild channel)
----------------------------------------------------------------------
function AllianceSync:Fanout(guild, domain, rev, data)
    if not GuildOS.SyncService then
        return
    end
    GuildOS.SyncService:Publish("alliance", "snap", {
        guild = guild, domain = domain, rev = rev, data = data,
    }, { priority = (self.domains[domain] and self.domains[domain].priority) or "NORMAL" })
end

function AllianceSync:OnGuildSnapshot(env, sender)
    local ally = Ally()
    if not ally or not ally:Get() then
        return
    end
    local senderKey = normKey(sender)
    local d = env and env.data
    if type(d) ~= "table" then
        return
    end
    local guild = GuildOS:SanitizeUserText(d.guild, GuildOS.Alliance.GUILD_NAME_MAX)
    if not AllianceSync.TrustedFanout(senderKey, ally:CurrentBridge(), GuildOS:IsOfficerByName(sender),
            guild ~= "" and guild ~= ally:MyGuildName()) then
        return
    end
    if guild == "" or ally:IsBlocked(guild) then
        return
    end
    if guild ~= ally:MyGuildName() and not ally:IsMemberGuild(guild) then
        return
    end
    if self:StoreRemote(guild, d.domain, d.rev, d.data) then
        self:_Apply(guild, d.domain)
    end
end

function AllianceSync:_Apply(guild, domain)
    local spec = self.domains[domain]
    if not spec or not spec.apply then
        return
    end
    local entry = self:Remote(guild, domain)
    if entry then
        GuildOS:SafeCall(spec.apply, guild, entry.data)
    end
end

----------------------------------------------------------------------
-- Cross-guild ops (whisper, bridge to bridge)
----------------------------------------------------------------------
-- `ask` (1.51.49) marks a head sent to ask the other guild for theirs: the sync button, the probes. The other
-- side answers such a head with its own, so both learn what the other holds. A plain head (the heartbeat, an
-- answer) carries no ask, so answers never bounce back and forth.
function AllianceSync:_MyHead(ask)
    local mine = Ally() and Ally():MyGuildName()
    local revs = {}
    if mine then
        for domain in pairs(self.domains) do
            local e = self:Remote(mine, domain)
            -- 1.51.49: a client that never built its own guild's snapshot (it is not the bridge) builds it now,
            -- or its head says 0 and the other guild never asks for anything.
            if not e then
                self:RefreshLocal(domain)
                e = self:Remote(mine, domain)
            end
            revs[domain] = (e and e.rev) or 0
        end
    end
    return { revs = revs, ask = ask and 1 or nil }
end

function AllianceSync:OnHead(data, sender, senderGuild)
    if type(data) ~= "table" or type(data.revs) ~= "table" then
        return
    end
    self.stats.headIn = self.stats.headIn + 1
    mark(senderGuild, "headIn")
    for domain, rev in pairs(data.revs) do
        if type(domain) == "string" and self.domains[domain] then
            local mineOfThem = self:Remote(senderGuild, domain)
            -- Their head says what we hold is current: it was just confirmed, so the "last synced" time moves.
            if mineOfThem and tonumber(rev) == mineOfThem.rev then
                mineOfThem.ts = (GetServerTime and GetServerTime()) or time()
            end
            if AllianceSync.ShouldPull(mineOfThem and mineOfThem.rev, rev) then
                self.stats.pullOut = self.stats.pullOut + 1
                Ally():Send("PULL", { domain = domain }, sender)
            end
        end
    end
    -- A guild this client holds nothing of has just whispered: it is online and reachable, so answer with our
    -- own head. That is how a newly joined guild is heard by the others without waiting for presence to see it.
    -- Only while nothing of theirs is held, and at most every 90 seconds per sender, so heads never ping-pong.
    -- 1.51.49: also whenever the head asks (data.ask), every 30 seconds at most per sender: before, a guild we
    -- already held something of got no answer, never learned our revisions, never pulled our roster, and its
    -- sync report said nobody answered.
    if senderGuild and (data.ask or not self:Remote(senderGuild, "roster")) then
        self._repliedAt = self._repliedAt or {}
        local at = (GetServerTime and GetServerTime()) or time()
        if at - (self._repliedAt[sender] or 0) >= (data.ask and 30 or 90) then
            self._repliedAt[sender] = at
            self.stats.headOut = self.stats.headOut + 1
            mark(senderGuild, "headOut")
            Ally():Send("HEAD", self:_MyHead(), sender)
        end
    end
end

function AllianceSync:OnPull(data, sender, _senderGuild)
    if type(data) ~= "table" then
        return
    end
    local domain = data.domain
    local spec = self.domains[domain or ""]
    local mine = Ally() and Ally():MyGuildName()
    if not spec or not mine then
        return
    end
    local now = (GetServerTime and GetServerTime()) or time()
    self._pushedAt = self._pushedAt or {}
    local slot = sender .. "\t" .. domain
    if not AllianceSync.RateLimitOk(self._pushedAt[slot], now, self.PUSH_WINDOW) then
        return
    end
    local entry = self:Remote(mine, domain)
    if not entry then
        -- The bridge has not built it (or is not online): this client builds it from what it knows rather than
        -- leaving the asking guild with nothing.
        self:RefreshLocal(domain)
        entry = self:Remote(mine, domain)
        if not entry then return end
    end
    self._pushedAt[slot] = now
    self.stats.pullIn = self.stats.pullIn + 1
    self.stats.pushOut = self.stats.pushOut + 1
    Ally():Send("PUSH", { domain = domain, rev = entry.rev, data = entry.data }, sender)
end

function AllianceSync:OnPush(data, _sender, senderGuild)
    if type(data) ~= "table" or type(data.domain) ~= "string" then
        return
    end
    -- The guild is taken from the pact lookup of the ENVELOPE sender, never
    -- from the payload, so a peer can only ever publish for its own guild.
    self.stats.pushIn = self.stats.pushIn + 1
    mark(senderGuild, "pushIn")
    if self:StoreRemote(senderGuild, data.domain, data.rev, data.data) then
        self:_Apply(senderGuild, data.domain)
        self:Fanout(senderGuild, data.domain, tonumber(data.rev) or 0, data.data)
    else
        self.stats.rejected = self.stats.rejected + 1
    end
end

function AllianceSync:Tick()
    local ally = Ally()
    local pact = ally and ally:Get()
    if not pact or not actsAsBridge(ally) then
        return
    end
    local mine = ally:MyGuildName()
    if not mine then
        return
    end
    for domain in pairs(self.domains) do
        self:RefreshLocal(domain)
    end
    local head = self:_MyHead()
    for guildName in pairs(pact.guilds) do
        if guildName ~= mine and not ally:IsBlocked(guildName) then
            -- Presence evidence only. Never whisper blind on a timer: an offline
            -- target is a whisper spent on nobody. The one who logged off since
            -- presence saw them answers "No player named", and Alliance:Send hides it.
            local target = ally:PeerTarget(guildName)
            if target then
                self.stats.headOut = self.stats.headOut + 1
                mark(guildName, "headOut")
                ally:Send("HEAD", head, target)
            else
                -- Not seen on presence (out of range, or just joined): its ambassadors are asked directly, two
                -- at most. A guild never heard from is asked every QUICK_PROBE seconds at first, then every
                -- NEVER_PROBE; one gone quiet, every STALE_GAP. Both stop by themselves once it is heard again.
                local entry = self:Remote(guildName, "roster")
                local now = (GetServerTime and GetServerTime()) or time()
                if not entry then
                    self:ProbeGuild(guildName, head, self:_NeverGap(guildName))
                elseif now - (entry.ts or 0) > self.STALE_AUTO then
                    self:ProbeGuild(guildName, head, self.STALE_GAP)
                end
            end
        end
    end
end

-- The wait before a guild nothing has been heard from is asked again: short for its first few tries.
function AllianceSync:_NeverGap(guildName)
    local n = (self._probeN and self._probeN[guildName]) or 0
    return n < self.QUICK_TRIES and self.QUICK_PROBE or self.NEVER_PROBE
end

-- Looks, often and cheaply, for a guild with no roster yet and asks it, so a guild that has just joined is
-- picked up within a minute instead of waiting for the next heartbeat. Nothing at all once every guild has one.
function AllianceSync:CatchUp()
    local ally = Ally()
    local pact = ally and ally:Get()
    local mine = pact and ally:MyGuildName()
    if not pact or not mine or not actsAsBridge(ally) then return end
    local missing
    for guildName in pairs(pact.guilds) do
        if guildName ~= mine and not ally:IsBlocked(guildName) and not self:Remote(guildName, "roster") then
            missing = missing or {}
            missing[#missing + 1] = guildName
        end
    end
    if not missing then return end
    if not self:Remote(mine, "roster") then
        for domain in pairs(self.domains) do self:RefreshLocal(domain) end
    end
    local head = self:_MyHead(true)
    for _, guildName in ipairs(missing) do
        local target = ally:PeerTarget(guildName)
        if target then
            self._probeAt = self._probeAt or {}
            local now = (GetServerTime and GetServerTime()) or time()
            if now - (self._probeAt[guildName] or 0) >= self.QUICK_PROBE then
                self._probeAt[guildName] = now
                self.stats.headOut = self.stats.headOut + 1
                mark(guildName, "headOut")
                ally:Send("HEAD", head, target)
            end
        else
            self:ProbeGuild(guildName, head, self:_NeverGap(guildName))
        end
    end
end

-- Whispers a guild's listed ambassadors (two at most) our head, at most once per `gap` seconds for that guild.
-- Returns how many whispers went.
-- Characters of `guildName` worth a whisper, best first: the pact's ambassadors; those of an earlier invite-built
-- pact (kept when the guild moved to the alliance code); whoever sent us the code or applied for that guild; and
-- whoever was last heard on the alliance channel for it. No repeats.
function AllianceSync:Contacts(guildName)
    local ally = Ally()
    local pact = ally and ally:Get()
    local out, seen = {}, {}
    local mine = (GuildOS.Compat.PlayerName() or ""):lower()
    local function add(n)
        if type(n) ~= "string" or n == "" then return end
        local k = n:lower():gsub("%-.*$", "")
        if seen[k] or k == mine then return end
        seen[k] = true
        out[#out + 1] = n
    end
    local entry = pact and pact.guilds and pact.guilds[guildName]
    for _, n in ipairs((entry and entry.ambassadors) or {}) do add(n) end
    local old = GuildOS.db and GuildOS.db.alliance
    local oldEntry = type(old) == "table" and old.guilds and old.guilds[guildName]
    for _, n in ipairs((oldEntry and oldEntry.ambassadors) or {}) do add(n) end
    local code = GuildOS.db and GuildOS.db.allianceCodeIn
    if type(code) == "table" and code.guild == guildName then add(code.sender) end
    for _, r in ipairs((GuildOS.db and GuildOS.db.allianceJoinReqs) or {}) do
        if r.guild == guildName then add(r.character) end
    end
    local st = GuildOS.db and GuildOS.db.allianceLink
    for _, n in ipairs((st and st.heardWho and st.heardWho[guildName]) or {}) do add(n) end
    return out
end

-- 1.51.48: the contacts most likely online first: seen by a fresh /who or on the presence mesh, then heard on
-- the alliance channel in the last 15 minutes (newest first), then the rest in their list order.
function AllianceSync:RankedContacts(guildName)
    local list = self:Contacts(guildName)
    local AW, net, link = GuildOS.AllianceWho, _G.ChehulNet, GuildOS.AllianceLink
    local peers = (net and net.Peers and net:Peers()) or {}
    local t = (GetServerTime and GetServerTime()) or time()
    local score = {}
    for i, n in ipairs(list) do
        local s = n:match("^([^-]+)") or n
        local sc = 0
        if (AW and AW:IsOnline(s)) or peers[s] then sc = 2000000000 end
        local heard = link and link.HeardAt and link:HeardAt(s)
        if heard and t - heard <= 900 then sc = math.max(sc, 1000000000 + heard) end
        score[n] = sc * 1 - i
    end
    table.sort(list, function(a, b) return score[a] > score[b] end)
    return list
end

AllianceSync.PROBE_PER = 4   -- contacts asked per guild per round

function AllianceSync:ProbeGuild(guildName, head, gap, offset)
    local ally = Ally()
    local pact = ally and ally:Get()
    local entry = pact and pact.guilds[guildName]
    if not entry then return 0 end
    local contacts = self:RankedContacts(guildName)
    offset = tonumber(offset) or 0
    if offset > 0 then
        local rest = {}
        for i = offset + 1, #contacts do rest[#rest + 1] = contacts[i] end
        contacts = rest
    end
    if #contacts == 0 then return 0 end
    local now = (GetServerTime and GetServerTime()) or time()
    self._probeAt = self._probeAt or {}
    if (now - (self._probeAt[guildName] or 0)) < (gap or 0) then return 0 end
    self._probeAt[guildName] = now
    self._probeN = self._probeN or {}
    self._probeN[guildName] = (self._probeN[guildName] or 0) + 1
    head = head or self:_MyHead(true)
    head = { revs = head.revs, ask = 1 }
    local sent = 0
    for _, amb in ipairs(contacts) do
        if sent >= self.PROBE_PER then break end
        if ally:Send("HEAD", head, amb) then
            sent = sent + 1
            self.stats.probes = self.stats.probes + 1
        end
    end
    return sent
end

----------------------------------------------------------------------
-- Login probe.
--
-- The heartbeat only reaches guilds the presence mesh can SEE, and the realm
-- bus is YELL: zone-local, layer-local, and only about a third of clients emit
-- per cycle. A guild can therefore stay invisible and never sync at all. Once
-- per session, for guilds we have heard nothing from in STALE_PROBE seconds,
-- whisper their ambassadors blind. It is the one place that expects the
-- "no player named X is currently playing" answer, and it is bounded: one round,
-- at most two ambassadors per stale guild. The line itself no longer reaches the
-- chat: Alliance:Send notes every target (issue #326).
----------------------------------------------------------------------
function AllianceSync:ProbeStaleGuilds(force)
    local ally = Ally()
    local pact = ally and ally:Get()
    if not pact then return end
    -- `force` is the player asking (Alliance > Setup > Check, or /outlawos alliance sync): every other guild's
    -- ambassadors are asked now, whoever is the bridge and however recent the last word from them was.
    if force then
        local sent, asked, none = 0, {}, {}
        local mine = ally:MyGuildName()
        for guildName in pairs(pact.guilds) do
            if guildName ~= mine and not ally:IsBlocked(guildName) then
                local n = self:ProbeGuild(guildName, self:_MyHead(true), 0)
                sent = sent + n
                if n > 0 then asked[#asked + 1] = guildName else none[#none + 1] = guildName end
            end
        end
        return sent, asked, none
    end
    if self._probed or not actsAsBridge(ally) then
        return
    end
    self._probed = true
    local mine = ally:MyGuildName()
    local now = (GetServerTime and GetServerTime()) or time()
    local head = self:_MyHead(true)

    for guildName, entry in pairs(pact.guilds) do
        if guildName ~= mine and not ally:IsBlocked(guildName) then
            local newest = 0
            local domains = (GuildOS.db.allianceData or {})[guildName] or {}
            for _, snap in pairs(domains) do
                newest = math.max(newest, tonumber(snap.ts) or 0)
            end
            local silent = (now - newest) > self.STALE_PROBE
            local invisible = ally:PeerTarget(guildName) == nil
            if silent and invisible then
                local sent = 0
                for _, amb in ipairs(self:Contacts(guildName)) do
                    if sent >= 2 then
                        break
                    end
                    if ally:Send("HEAD", head, amb) then
                        sent = sent + 1
                        self.stats.probes = self.stats.probes + 1
                    end
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- Diagnostics for the Audit panel: one row per allied guild.
----------------------------------------------------------------------
function AllianceSync:Diagnostics()
    local ally = Ally()
    local pact = ally and ally:Get()
    local out = { stats = self.stats, guilds = {} }
    if not pact then
        return out
    end
    local mine = ally:MyGuildName()
    local names = {}
    for guildName in pairs(pact.guilds) do
        if guildName ~= mine then
            names[#names + 1] = guildName
        end
    end
    table.sort(names)

    for _, guildName in ipairs(names) do
        local row = { guild = guildName, domains = {}, behind = 0 }
        local seen = self.seen[guildName] or {}
        row.lastHeadIn = seen.headIn
        row.lastPushIn = seen.pushIn
        row.lastHeadOut = seen.headOut
        for domain in pairs(self.domains) do
            local localRev = (self:Remote(mine, domain) or {}).rev or 0
            local theirRev = (self:Remote(guildName, domain) or {}).rev or 0
            row.domains[domain] = { theirs = theirRev, ours = localRev }
            if theirRev == 0 then
                row.behind = row.behind + 1
            end
        end
        out.guilds[#out.guilds + 1] = row
    end
    return out
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function AllianceSync:Initialize()
    self:_Store()
    self:_RegisterTests()

    local ally = Ally()
    if ally then
        ally:RegisterOp("HEAD", function(data, sender, guild) AllianceSync:OnHead(data, sender, guild) end)
        ally:RegisterOp("PULL", function(data, sender, guild) AllianceSync:OnPull(data, sender, guild) end)
        ally:RegisterOp("PUSH", function(data, sender, guild) AllianceSync:OnPush(data, sender, guild) end)
    end

    if GuildOS.SyncService then
        GuildOS.SyncService:On("alliance", function(env, sender)
            AllianceSync:OnGuildSnapshot(env, sender)
        end)
    end

    self:Register("roster", {
        priority = "NORMAL",
        cap = self.ROSTER_CAP,
        build = function()
            return AllianceSync._BuildRoster(
                GuildOS.db.members, AllianceSync.ROSTER_CAP, GuildOS.db.altLinks)
        end,
    })

    self:Register("board", {
        priority = "NORMAL",
        cap = GuildOS.Alliance.BOARD_MAX,
        build = function()
            return GuildOS.Alliance._BuildBoard(
                GuildOS.Alliance:BoardStore(), GuildOS.Alliance.BOARD_MAX)
        end,
    })

    -- The heavy one: BULK priority so ChatThrottleLib drains it behind
    -- everything else, and it only moves when the fingerprint changes.
    self:Register("craft", {
        priority = "BULK",
        cap = self.CRAFT_CAP,
        build = function()
            return AllianceSync._BuildCraft(GuildOS.db.recipes, AllianceSync.CRAFT_CAP)
        end,
    })

    if GuildOS.Compat and GuildOS.Compat.NewTicker then
        GuildOS.Compat.NewTicker(self.TICK, function() AllianceSync:Tick() end)
        GuildOS.Compat.NewTicker(self.CATCHUP, function() GuildOS:SafeCall(AllianceSync.CatchUp, AllianceSync) end)
    end
    -- Late enough that the guild roster and member data have settled, so the
    -- bridge election is stable before the one blind probe round goes out.
    if GuildOS.Compat and GuildOS.Compat.After then
        GuildOS.Compat.After(60, function() AllianceSync:ProbeStaleGuilds() end)
    end
end

----------------------------------------------------------------------
-- Self tests (run with /outlawos selftest)
----------------------------------------------------------------------
function AllianceSync:_RegisterTests()
    if not GuildOS.SelfTest then
        return
    end

    GuildOS.SelfTest:Register("alliancesync.should_pull", function()
        if not AllianceSync.ShouldPull(1, 2) then return false, "behind must pull" end
        if AllianceSync.ShouldPull(2, 2) then return false, "equal must not pull" end
        if AllianceSync.ShouldPull(3, 2) then return false, "ahead must not pull" end
        if AllianceSync.ShouldPull(nil, 2) ~= true then return false, "nil local counts as zero" end
        if AllianceSync.ShouldPull(1, nil) ~= false then return false, "nil remote must not pull" end
        return true
    end)

    GuildOS.SelfTest:Register("alliancesync.rate_limit", function()
        if not AllianceSync.RateLimitOk(nil, 1000, 60) then return false, "first send must pass" end
        if AllianceSync.RateLimitOk(1000, 1030, 60) then return false, "inside the window must fail" end
        if not AllianceSync.RateLimitOk(1000, 1060, 60) then return false, "at the window must pass" end
        if not AllianceSync.RateLimitOk(1000, 9999, 60) then return false, "well past must pass" end
        return true
    end)

    GuildOS.SelfTest:Register("alliancesync.trusted_fanout", function()
        if not AllianceSync.TrustedFanout("Ann-R", "Ann-R", false) then return false, "the bridge must be trusted" end
        if not AllianceSync.TrustedFanout("Ann-R", "Bob-R", true) then return false, "an officer must be trusted" end
        if AllianceSync.TrustedFanout("Ann-R", "Bob-R", false) then return false, "a random member must be refused" end
        if not AllianceSync.TrustedFanout("Ann-R", "Bob-R", false, true) then return false, "any member may hand on an allied guild" end
        if AllianceSync.TrustedFanout(nil, "Bob-R", false) then return false, "nil sender must be refused" end
        if AllianceSync.TrustedFanout("Ann-R", nil, false) then return false, "no bridge means no trust" end
        return true
    end)

    GuildOS.SelfTest:Register("alliancesync.store_is_monotonic", function()
        local saved = GuildOS.db.allianceData
        GuildOS.db.allianceData = {}
        AllianceSync:StoreRemote("Guild B", "roster", 10, { a = 1 })
        AllianceSync:StoreRemote("Guild B", "roster", 5, { a = 2 })
        local got = AllianceSync:Remote("Guild B", "roster")
        local fail
        if not got then
            fail = "nothing stored"
        elseif got.rev ~= 10 then
            fail = "an older revision overwrote a newer one"
        elseif got.data.a ~= 1 then
            fail = "stale data applied"
        else
            AllianceSync:StoreRemote("Guild B", "roster", 11, { a = 3 })
            if AllianceSync:Remote("Guild B", "roster").data.a ~= 3 then
                fail = "newer revision rejected"
            end
        end
        GuildOS.db.allianceData = saved
        if fail then return false, fail end
        return true
    end)

    GuildOS.SelfTest:Register("alliancesync.craft_roundtrip", function()
        local recipes = {
            ["Fulano-R"] = { Alchemy = { { itemId = 100 }, { itemId = 300 } } },
            ["Zeca-R"]   = { Alchemy = { { itemId = 300 } },
                             Blacksmithing = { { itemId = 200 } } },
        }
        local blob = AllianceSync._BuildCraft(recipes, 5000)
        if #blob.i ~= 3 then return false, "expected 3 distinct items, got " .. #blob.i end
        if blob.i[1].id ~= 100 or blob.i[3].id ~= 300 then return false, "items are not sorted by id" end
        -- Each crafter+profession pair is stored once, not once per recipe.
        if #blob.c ~= 3 then return false, "crafter index not deduped: " .. #blob.c end

        local three = AllianceSync._ReadCraft(blob, 300)
        if #three ~= 2 then return false, "item 300 should have 2 crafters" end
        local names = {}
        for _, c in ipairs(three) do names[c.name] = c.prof end
        if names.Fulano ~= "Alchemy" or names.Zeca ~= "Alchemy" then
            return false, "wrong crafter or profession"
        end
        if #AllianceSync._ReadCraft(blob, 200) ~= 1 then return false, "item 200 lookup" end
        if #AllianceSync._ReadCraft(blob, 999) ~= 0 then return false, "missing item must be empty" end
        if #AllianceSync._ReadCraft(nil, 100) ~= 0 then return false, "nil blob must not error" end
        if #AllianceSync._ReadCraft(blob, nil) ~= 0 then return false, "nil item must not error" end

        -- Deterministic: same input, same bytes worth of structure.
        local again = AllianceSync._BuildCraft(recipes, 5000)
        if again.c[1].n ~= blob.c[1].n then return false, "crafter order is not deterministic" end

        local capped = AllianceSync._BuildCraft(recipes, 2)
        if #capped.i ~= 2 then return false, "cap not enforced" end
        if #AllianceSync._BuildCraft(nil, 10).i ~= 0 then return false, "nil source must not error" end
        return true
    end)

    GuildOS.SelfTest:Register("alliancesync.roster_build", function()
        local src = {}
        for i = 1, 500 do
            src["P" .. i .. "-R"] = { name = "P" .. i, class = "MAGE", level = 70 }
        end
        local out = AllianceSync._BuildRoster(src, 300, nil, {})
        if #out ~= 300 then return false, "cap not enforced: " .. #out end
        if not out[1].n then return false, "missing name field" end
        if out[1].l ~= 70 then return false, "missing level" end
        -- Deterministic order: the same input must produce the same first row.
        if AllianceSync._BuildRoster(src, 300, nil, {})[1].n ~= out[1].n then
            return false, "build order is not deterministic"
        end
        if #AllianceSync._BuildRoster(nil, 300, nil, {}) ~= 0 then return false, "nil source must not error" end
        local linked = { ["A-R"] = { name = "A", class = "MAGE", level = 70 } }
        local withMain = AllianceSync._BuildRoster(linked, 10, { ["A-R"] = "Main-R" }, {})
        if withMain[1].m ~= "Main" then return false, "main link not carried" end
        return true
    end)

    -- 1.51.49: the game roster is the list; OutlawOS records only add detail.
    GuildOS.SelfTest:Register("alliancesync.roster_game", function()
        local members = { ["Ann Lee-R"] = { name = "Ann Lee", class = "MAGE", level = 59,
            professions = { { name = "Tailoring", rank = 200 } } } }
        local game = {
            { name = "Zed Ox", rank = "Member", level = 12, class = "WARRIOR", days = 40 },
            { name = "Ann Lee", rank = "Officer", level = 60, class = "MAGE", days = 0 },
            { name = "Cy Boss", rank = "Guild Master", rankIndex = 0, level = 60, class = "HUNTER", days = 0 },
            { name = "Bo Ray", rank = "Recruit", level = 30, class = "PRIEST", days = 3 },
        }
        local out = AllianceSync._BuildRoster(members, 10, nil, game)
        if #out ~= 4 then return false, "expected every roster member, got " .. #out end
        if out[1].n ~= "Ann Lee" or out[4].n ~= "Zed Ox" then return false, "not sorted by name" end
        if out[1].ld ~= "Officer" or out[3].ld ~= "Guild Master" or out[2].ld ~= nil then return false, "leaders by rank wrong" end
        table.remove(out, 3)
        if out[1].rk ~= "Officer" or out[1].l ~= 60 then return false, "rank/level not from the game roster" end
        if not (out[1].p and out[1].p[1] and out[1].p[1].n == "Tailoring") then return false, "addon detail lost" end
        if out[2].p ~= nil then return false, "non-addon member gained professions" end
        if out[3].lo ~= 40 or out[1].lo ~= 0 then return false, "last-online days wrong" end
        if #AllianceSync._BuildRoster(members, 2, nil, game) ~= 2 then return false, "cap not enforced" end
        -- The fingerprint ignores last-online days, so a day passing burns no revision.
        local a2 = AllianceSync._BuildRoster(members, 10, nil, game)
        table.remove(a2, 3)
        a2[3].lo = 41
        if AllianceSync:RosterPrint(out) ~= AllianceSync:RosterPrint(a2) then return false, "lo changes the fingerprint" end
        a2[2].l = 31
        if AllianceSync:RosterPrint(out) == AllianceSync:RosterPrint(a2) then return false, "a level change must count" end
        return true
    end)

    GuildOS.SelfTest:Register("alliancesync.roster_attunements", function()
        local src = {
            ["A-R"] = {
                name = "A", class = "PRIEST", level = 70,
                spec = { tree = "Holy" },
                attunements = {
                    { short = "Kara", complete = true },
                    { short = "SSC",  complete = false },   -- must NOT ship
                    { short = "TK",   complete = true },
                    { complete = true },                    -- no short: skipped
                },
            },
            ["B-R"] = { name = "B", class = "MAGE", level = 70 },
        }
        local out = AllianceSync._BuildRoster(src, 10, nil, {})
        local a = out[1]
        if a.n ~= "A" then return false, "sort order changed" end
        if a.s ~= "Holy" then return false, "spec tree missing" end
        if type(a.a) ~= "table" or #a.a ~= 2 then
            return false, "expected 2 completed attunements, got " .. tostring(a.a and #a.a)
        end
        if a.a[1] ~= "Kara" or a.a[2] ~= "TK" then return false, "wrong attunements shipped" end
        -- A member with no attunement or spec data must not gain empty tables.
        if out[2].a ~= nil or out[2].s ~= nil then return false, "empty fields must stay nil" end
        return true
    end)
end
