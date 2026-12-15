----------------------------------------------------------------------
-- Guild OS - Utilities
-- Pure helper functions. No business logic, no persistent state writes.
----------------------------------------------------------------------
local L = GuildOS.L

----------------------------------------------------------------------
-- A localized message read back into its arguments (issue #160).
-- The client's global strings are format strings, and a language may number its arguments and
-- say them in another order: "%s has been kicked out of the guild by %s." in English,
-- "%1$s wurde von %2$s aus der Gilde geworfen." in German. Reading "%1$s" as text made "%1" a
-- back-reference in the Lua pattern: "invalid capture index" on every system message.
-- The client also fills in a language's grammar, so a message never shows these escapes (#106):
-- Russian declines a name, |3-3(%s), and it reads declined here: a line in the log, where nothing was
-- logged before. French picks "de " or "d'" for |2. Korean picks a particle for what comes before it,
-- |1이;가;, which ends up glued to that argument.
----------------------------------------------------------------------
local MARK = "\001"          -- stands in for a placeholder while the rest is escaped
local formatCache = {}

local function formatPattern(fmt)
    local hit = formatCache[fmt]
    if hit then return hit[1], hit[2], hit[3] end
    local order, tails, n = {}, {}, 0
    local plain = fmt:gsub("|3%-%d+%((.-)%)", "%1")
    local marked = plain:gsub("%%(%d*)%$?([sd])()", function(index, kind, after)
        n = n + 1
        order[n] = tonumber(index) or n
        tails[n] = { plain:match("^|1([^;]*);([^;]*);", after) }
        return MARK .. kind
    end)
    marked = marked:gsub("|1[^;]*;[^;]*;", MARK .. "g"):gsub("|2 ?", MARK .. "f")
    local pat = marked:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    pat = pat:gsub(MARK .. "s", "(.+)"):gsub(MARK .. "d", "(%%d+)"):gsub(MARK .. "g", ".-")
    pat = pat:gsub(MARK .. "f", "d[e'] ?")
    pat = "^" .. pat .. "$"
    formatCache[fmt] = { pat, order, tails }
    return pat, order, tails
end

-- Pure. The arguments of `msg` as `fmt` numbers them (args[1] is the format's first argument,
-- wherever the language says it), as strings; nil when `msg` is not that message.
function GuildOS:MatchFormat(msg, fmt)
    if type(msg) ~= "string" or type(fmt) ~= "string" or fmt == "" then return nil end
    local pat, order, tails = formatPattern(fmt)
    local caps = { msg:match(pat) }
    if caps[1] == nil then return nil end
    local args = {}
    for i, index in ipairs(order) do
        local arg = caps[i]
        for _, tail in ipairs(tails[i]) do
            if tail ~= "" and #arg > #tail and arg:sub(-#tail) == tail then
                arg = arg:sub(1, -#tail - 1)
                break
            end
        end
        args[index] = arg
    end
    return args
end

----------------------------------------------------------------------
-- Alt / Main linking (account-wide attunement propagation)
----------------------------------------------------------------------
-- Officers stamp each link they change with the time, so a copy that missed the change cannot
-- undo it (MergeAltLinks). A member's own edits are not stamped: an officer stamps the real
-- change when it applies the member's claim.
function GuildOS:StampAltLink(key)
    if not self:IsOfficer() then return end
    self.db.altStamps = self.db.altStamps or {}
    self.db.altStamps[key] = GetServerTime()
end

-- Every write that changes several links at once goes through here. An officer stamps each
-- link that changed; a member's edit is stored as it is.
function GuildOS:SetAltLinks(newLinks)
    self.db.altLinks = self.db.altLinks or {}
    local old = self.db.altLinks
    if self:IsOfficer() then
        for k in pairs(old) do
            if newLinks[k] ~= old[k] then self:StampAltLink(k) end
        end
        for k in pairs(newLinks) do
            if newLinks[k] ~= old[k] then self:StampAltLink(k) end
        end
    end
    self.db.altLinks = newLinks
end

-- Pure: fold an officer's snapshot into our copy. The snapshot gives, for each link it knows,
-- when that link last changed; a removal keeps its time with no main. For each link the newer
-- time wins, so a stale copy that simply lacks a link cannot remove it, and cannot bring back a
-- link that was removed later. Returns the merged links and times, and how many links changed.
function GuildOS:MergeAltLinks(links, stamps, inLinks, inStamps)
    local outL, outS, changed = {}, {}, 0
    for k, v in pairs(links or {}) do outL[k] = v end
    for k, v in pairs(stamps or {}) do outS[k] = v end
    for k, t in pairs(inStamps or {}) do
        local have = outS[k]
        if have == nil or t > have then
            local main = (inLinks or {})[k]
            if outL[k] ~= main then changed = changed + 1 end
            outL[k] = main
            outS[k] = t
        end
    end
    return outL, outS, changed
end

-- The main at the end of a chain of links (Dewey -> Joanna -> Leviticus gives Leviticus). The links are
-- meant to be one step deep, but a main that was linked as somebody's alt used to leave its own alts
-- pointing at it. A loop gives up and returns where it stood.
local function rootOf(links, key)
    local seen = {}
    while links[key] and not seen[key] do
        seen[key] = true
        key = links[key]
    end
    return key
end
GuildOS.AltRootOf = rootOf

-- Points every alt straight at its group's main. Returns how many links changed. An officer stamps and
-- shares them (SetAltLinks); a member's copy is only fixed here.
function GuildOS:FlattenAltLinks()
    local links = self.db and self.db.altLinks
    if not links then return 0 end
    local out, changed = {}, 0
    for k, v in pairs(links) do
        local root = rootOf(links, k)
        -- A loop has no main: left as it is.
        if root == k then out[k] = v else out[k] = root end
        if out[k] ~= v then changed = changed + 1 end
    end
    if changed > 0 then
        self:SetAltLinks(out)
        if self:IsOfficer() and self.CommSystem then self.CommSystem:BroadcastAltLinks() end
    end
    return changed
end

function GuildOS:LinkAlt(altKey, mainKey)
    if not self:IsOfficer() then return false end
    if not altKey or not mainKey or altKey == mainKey then return false end
    self.db.altLinks = self.db.altLinks or {}
    -- Linking to somebody's alt joins that alt's group: the main is the one at the end of the chain.
    mainKey = rootOf(self.db.altLinks, mainKey)
    -- Prevent circular links: the character being linked must not be the main it is linked under.
    if mainKey == altKey then
        self:Print(L["Error: "] .. altKey .. L[" is already the main of that group. Unlink it first."])
        return false
    end
    self.db.altLinks[altKey] = mainKey
    self:StampAltLink(altKey)
    -- A character that had alts of its own brings them along: they were pointing at it, and it is now
    -- an alt itself, so they point at the main instead (Dewey was an alt of Joanna, Joanna of Leviticus).
    for k, v in pairs(self.db.altLinks) do
        if v == altKey then
            self.db.altLinks[k] = mainKey
            self:StampAltLink(k)
        end
    end
    if self.CommSystem then
        self.CommSystem:BroadcastAltLinks()
    end
    return true
end

function GuildOS:UnlinkAlt(altKey)
    if not self:IsOfficer() then return false end
    self.db.altLinks = self.db.altLinks or {}
    self.db.altLinks[altKey] = nil
    self:StampAltLink(altKey)
    if self.CommSystem then
        self.CommSystem:BroadcastAltLinks()
    end
    return true
end

-- Returns all keys in the same account group as playerKey (includes playerKey itself)
function GuildOS:GetLinkedChars(playerKey)
    local altLinks = (self.db and self.db.altLinks) or {}
    -- Resolve canonical main, at the end of the chain if a main was linked under another one
    local mainKey = GuildOS.AltRootOf(altLinks, playerKey)
    local result = { mainKey }
    local seen = { [mainKey] = true }
    for altK in pairs(altLinks) do
        if GuildOS.AltRootOf(altLinks, altK) == mainKey and not seen[altK] then
            seen[altK] = true
            table.insert(result, altK)
        end
    end
    return result
end

-- Pure re-point: given an altLinks table and a `group` (canonical main + all
-- its alts, as GetLinkedChars returns), return a NEW altLinks table in which
-- newMain is THE main (no entry) and every OTHER group member (including the
-- old main) points at newMain. The input table is never mutated, and links
-- for chars outside the group are copied through untouched. A group with
-- fewer than 2 members is returned as an unchanged copy. Idempotent: if
-- newMain is already the group's main the output equals the input.
function GuildOS:_RepointGroup(altLinks, group, newMain)
    local out = {}
    for k, v in pairs(altLinks or {}) do out[k] = v end
    if not group or #group < 2 or not newMain then return out end
    for _, k in ipairs(group) do
        if k == newMain then
            out[k] = nil            -- the new main points at nobody
        else
            out[k] = newMain        -- old main + siblings point at newMain
        end
    end
    return out
end

-- Officer-side "set which character is the main" of an existing alt group.
-- Resolves the group via GetLinkedChars, no-ops (returns false) for a group
-- of fewer than 2 or when newMainKey is already the main, then re-points the
-- whole group onto newMainKey and broadcasts once. No circular link can
-- result because newMainKey's own entry is cleared.
function GuildOS:SetMain(newMainKey)
    if not self:IsOfficer() then return false end
    if not newMainKey then return false end
    self.db.altLinks = self.db.altLinks or {}
    local group = self:GetLinkedChars(newMainKey)
    if #group < 2 then return false end                 -- nothing to re-main
    if self.db.altLinks[newMainKey] == nil then return false end  -- already main
    self:SetAltLinks(self:_RepointGroup(self.db.altLinks, group, newMainKey))
    if self.CommSystem then
        self.CommSystem:BroadcastAltLinks()
    end
    return true
end

----------------------------------------------------------------------
-- General helpers
----------------------------------------------------------------------
function GuildOS:DeepCopy(orig)
    local copy = {}
    for k, v in pairs(orig) do
        if type(v) == "table" then
            copy[k] = self:DeepCopy(v)
        else
            copy[k] = v
        end
    end
    return copy
end

function GuildOS:GetClassColor(class)
    local c = self.ClassColors[class]
    if c then
        return c.r, c.g, c.b
    end
    return 1, 1, 1
end

function GuildOS:GetClassColorHex(class)
    local r, g, b = self:GetClassColor(class)
    return string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
end

function GuildOS:ColorText(text, r, g, b)
    if GuildOS.LightFix then r, g, b = GuildOS.LightFix(r, g, b) end
    return string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, text)
end

function GuildOS:FormatItemLevel(ilvl)
    if not ilvl or ilvl == 0 then return "|cff888888--|r" end
    -- Retail's item levels move every season: a fixed band would be wrong by the next one (ADR-0026).
    if GuildOS.Client and GuildOS.Client.isRetail then
        local c = self.QualityColors[1]
        return self:ColorText(tostring(ilvl), c.r, c.g, c.b)
    end
    local color
    if ilvl >= 141 then      -- T6+
        color = self.QualityColors[5]
    elseif ilvl >= 128 then   -- T5
        color = self.QualityColors[4]
    elseif ilvl >= 110 then   -- T4/Heroic
        color = self.QualityColors[3]
    elseif ilvl >= 85 then    -- Normal dungeons
        color = self.QualityColors[2]
    else
        color = self.QualityColors[1]
    end
    return self:ColorText(tostring(ilvl), color.r, color.g, color.b)
end

-- Whether a realm is part of who somebody is: on TBC Anniversary, and on retail, where a guild
-- spans connected realms and "Ana-Azralon" and "Ana-Gallywix" are two people. Not on WoW: Forever,
-- which has no realms that set players apart (issue #95). A client table with no isRetail is
-- Forever, as every Forever harness stubs it.
function GuildOS:RealmBound()
    local c = GuildOS.Client
    if not c then return true end
    return (c.isAnniversary or c.isRetail) and true or false
end

local function isRetail() return GuildOS.Client and GuildOS.Client.isRetail end

-- A realm as retail spells it in its roster and every addon-message sender: no spaces, no
-- hyphens ("Tol Barad" -> "TolBarad", "Azjol-Nerub" -> "AzjolNerub"). A hyphen left in would
-- also cut the key in two wherever a site splits name from realm.
local function normalizedRealm(realm)
    return (realm:gsub("[%s%-]", ""))
end

-- The realm this character had, from the account's record of its characters (AltAutoDetect's
-- accountChars): its own latest entry with a realm, else the account's when every character with
-- one agrees; nil with neither. Read once per accountChars table: the one the SavedVariables load is
-- a new table, and while the client answers no realm nothing adds one with a realm to it.
local savedRealm, scanned
local function rememberedRealm()
    local chars = type(GuildOSDB) == "table" and GuildOSDB.accountChars
    if type(chars) ~= "table" then return nil end
    if chars == scanned then return savedRealm end
    scanned = chars
    local me = GuildOS.Compat and GuildOS.Compat.PlayerName()
    local mine, mineTs, account
    for _, c in pairs(chars) do
        local realm = type(c) == "table" and c.realm
        if type(realm) == "string" and realm ~= "" then
            local ts = tonumber(c.ts) or 0
            if c.name == me and (not mine or ts > mineTs) then mine, mineTs = realm, ts end
            if account == nil then account = realm elseif account ~= realm then account = false end
        end
    end
    savedRealm = mine or account or nil
    return savedRealm
end

-- The client's realm name, GetRealmName(). WoW: Forever's client has answered it with "" since its
-- patch of 2026-11-21 (issue #394), and every key saved before carries the realm it answered then:
-- the guild's db, each member and the guild the site knows. With it empty they all changed, and the
-- addon opened an empty db over the intact one. On Forever (not RealmBound) an empty answer is the
-- realm this character had; with none saved, "" as the client gave it.
-- ponytail: a character first seen after that patch has no realm to remember, so if the client
-- ever answers one again its keys change once; a realm stored per character would cover it.
function GuildOS:RealmName()
    local realm = GetRealmName()
    if (realm and realm ~= "") or self:RealmBound() then return realm end
    return rememberedRealm() or realm
end

-- The client's realm for member keys: RealmName(), else GetNormalizedRealmName() (a
-- client with no realm name may still suffix roster names with a normalized one), else
-- nil; "" counts as nothing. Anniversary always answers the first, so its keys keep their bytes.
-- Retail asks for the normalized one first: that is how its roster writes everybody (#165).
function GuildOS:GetClientRealm()
    local realm
    if isRetail() and GetNormalizedRealmName then realm = GetNormalizedRealmName() end
    if not realm or realm == "" then realm = GuildOS:RealmName() end
    if not realm or realm == "" then realm = GetNormalizedRealmName and GetNormalizedRealmName() end
    if realm == "" then return nil end
    if realm and isRetail() then realm = normalizedRealm(realm) end
    return realm
end

-- The realm a guild is from. On retail a guild spans connected realms, so it is its home realm
-- (GetGuildInfo's fourth answer, nil when it is this character's own), normalized: one guild,
-- whichever of its realms a character is on. Elsewhere the client's (RealmName). The guild's database
-- key and the companion payload's guildKey both use it (ADR-0026, issues #182, #394).
function GuildOS:GuildRealm()
    if isRetail() then
        local home = IsInGuild() and select(4, GetGuildInfo("player"))
        if not home or home == "" then home = GetRealmName() end
        return home and normalizedRealm(home)
    end
    return self:RealmName()
end

-- A member's key is "Name-Realm", byte for byte as it has always been. WoW: Forever has
-- no realms: when neither the caller nor the client gives one, the key is the name alone.
-- "First Last" and "Anne-Marie" then split on the first hyphen and rejoin to themselves,
-- so every split-and-rejoin site keeps a stable key.
--
-- On WoW: Forever the realm is always this client's (issue #95). Forever has no realms that set
-- players apart (a name is unique in its region) and its guild roster gives none, yet
-- GetRealmName() answers a name, and not the same one across a guild: on the beta,
-- "Classic Beta PvE" for one member and "Classic Beta PvE 2" for another. A realm taken from a
-- broadcast or a sender keyed a guildmate apart from their own roster line.
function GuildOS:GetPlayerKey(name, realm)
    if not name or name == "" then return nil end
    if not self:RealmBound() then realm = nil end
    if not realm or realm == "" then realm = GuildOS:GetClientRealm() end
    if not realm then return name end
    -- Retail: a realm from GetRealmName() or a unit ("Tol Barad") meets the roster's "TolBarad" (#165).
    if isRetail() then realm = normalizedRealm(realm) end
    return name .. "-" .. realm
end

-- The key of a guild roster line's name: "Bob-Gallywix" with its own realm, "Bob" on this client's.
-- On retail that is what tells two connected-realm namesakes apart (ADR-0026).
function GuildOS:KeyOfRosterName(full)
    return self:GetPlayerKey(full:match("^([^-]+)") or full, full:match("^[^-]+%-(.+)$"))
end

-- 1.53.33: the roster passes (RecordFirstSeen, DropDeparted, the trial scan, the chat cache) each worked out
-- every member's key on every pass, 900 names through a pattern match, a realm lookup and a gsub, four times
-- over. A name gives the same key until the client's realm settings change, so each answer is kept here and the
-- lot is dropped when they do (or when it has grown past the roster by a wide margin).
local rkKey, rkLow, rkShortLow, rkFirst, rkChatShort, rkChatKey = {}, {}, {}, {}, {}, {}
local rkCount, rkStampAt, rkBound, rkRealm, rkName = 0, nil, nil, nil, nil
-- 1.53.36: looked at once every 5 s, not whenever the clock moved. On the player's client the clock moves on
-- every call, and the cache was being emptied over and over: 928 cached lookups took 816 ms, against 1.4 ms with
-- no cache at all. A realm change waits at most 5 s to be noticed.
local function rosterKeysFresh()
    local t = GetTime()
    if rkStampAt and t - rkStampAt < 5 and t >= rkStampAt then return end
    rkStampAt = t
    local b, r, n = GuildOS:RealmBound(), GuildOS:GetClientRealm(), GetRealmName()
    if b ~= rkBound or r ~= rkRealm or n ~= rkName or rkCount > 6000 then
        if GuildOS.Perf and GuildOS.Perf.Count then GuildOS.Perf:Count("roster key cache reset") end
        rkBound, rkRealm, rkName, rkCount = b, r, n, 0
        wipe(rkKey); wipe(rkLow); wipe(rkShortLow); wipe(rkFirst); wipe(rkChatShort); wipe(rkChatKey)
    end
end

-- The same answer as KeyOfRosterName. (1.53.36: this was named RosterKey, and a second RosterKey further down,
-- the one that finds somebody on the roster by name, replaced it. Every roster pass then searched the whole roster
-- once per member: 928 x 928 lookups, about 0.75 s a walk.)
function GuildOS:RosterKeyCached(full)
    rosterKeysFresh()
    local k = rkKey[full]
    if not k then
        k = self:KeyOfRosterName(full)
        if k then rkKey[full] = k; rkCount = rkCount + 1 end
    end
    return k
end

-- The key, the key lowercased and the short name lowercased, as DropDeparted wants them.
function GuildOS:RosterKeyLower(full)
    local k = self:RosterKeyCached(full)
    if not k then return nil end
    local low = rkLow[full]
    if not low then
        low = k:lower()
        rkLow[full] = low
        rkShortLow[full] = (full:match("^([^-]+)") or full):lower()
    end
    return k, low, rkShortLow[full]
end

-- The key RecordFirstSeen has always used (a missing realm is this client's GetRealmName).
function GuildOS:RosterFirstSeenKey(name)
    rosterKeysFresh()
    local k = rkFirst[name]
    if not k then
        local short = name:match("^([^-]+)") or name
        local realm = name:match("-(.+)$") or GetRealmName()
        k = self:GetPlayerKey(short, realm)
        if k then rkFirst[name] = k; rkCount = rkCount + 1 end
    end
    return k
end

-- The short name and key the chat cache has always used for a roster name.
function GuildOS:RosterChatParts(name)
    rosterKeysFresh()
    local short = rkChatShort[name]
    if not short then
        local realm
        short, realm = name:match("^([^-]+)%-?(.*)$")
        if not short then short = name end
        if realm == "" then realm = GetRealmName() end
        rkChatShort[name], rkChatKey[name] = short, self:GetPlayerKey(short, realm)
        rkCount = rkCount + 1
    end
    return short, rkChatKey[name]
end

-- A number off the network, or nil. tonumber takes "nan" and "inf" as text and reads "1e999" as inf. NaN answers
-- false to every comparison, so it passes any check written as a refusal, and inf passes any "> 0"; and neither may
-- ever reach a saved table, where a NaN is an unknown risk to the whole GuildOSDB file.
function GuildOS.Finite(v)
    local n = tonumber(v)
    if n and n == n and n ~= math.huge and n ~= -math.huge then return n end
    return nil
end

-- The name as /w takes it: the hyphen where the game spells a surname with a space, or "/w Ana Lima " opens a
-- whisper to Ana with the message "Lima ".
function GuildOS:WhisperTarget(name)
    if self.Client.has.surnames then return (name:gsub(" ", "-")) end
    return name
end

----------------------------------------------------------------------
-- The "No player named" line of our own addon whispers (issue #326).
-- An addon whisper to somebody who has just logged off makes the client print ERR_CHAT_PLAYER_NOT_FOUND_S in every
-- chat frame: a yellow line about a message the player never sent. Every addon whisper of GuildOS notes its target
-- first (GuildOS:NoteWhisper), and the line for a name noted within WHISPER_TRIED_SECONDS is hidden. Each line hidden
-- renews the name's window: a long message leaves in many parts, and each part to somebody gone prints its own line
-- for as long as the parts take to go. Anybody else's line passes.
-- The vendored mesh hides the lines of the whispers it picks itself, not ours: its WhisperTried is local, Mesh:Whisper
-- notes nothing, and its filter is only in once its directory started, which on Anniversary it never does.
-- Session state, in GuildOS.State.whispers; made on first use, after Core.lua made GuildOS.State.
----------------------------------------------------------------------
local WHISPER_TRIED_SECONDS = 30 -- seconds the line of a name we whispered stays hidden, renewed by each line hidden

local function whispers()
    local s = GuildOS.State.whispers
    if not s then
        s = { tried = {}, gone = {}, failed = {} } -- [key] = GetTime() it is ours until; fn(name) listeners; errors
        GuildOS.State.whispers = s
    end
    return s
end

-- A name as a whisper target and a "No player named" line can both spell it: no case, hyphens as spaces.
local function whisperKey(name)
    return (name:lower():gsub("[%s%-]+", " "))
end

-- The keys a name answers to: whole, and without what follows its last hyphen. WoW: Forever echoes "First Surname"
-- to a whisper to "First-Surname" or "First Surname-Realm"; elsewhere a realm may come back on a name or not.
local function whisperKeys(name)
    local short = name:match("^(.+)%-[^%-]+$")
    return whisperKey(name), short and whisperKey(short) or nil
end

local function renew(tried, key, now)
    local till = key and tried[key]
    if not till or now > till then return false end
    tried[key] = now + WHISPER_TRIED_SECONDS
    return true
end

local function whisperFail(err)
    local s, msg = whispers(), "Whispers: " .. tostring(err)
    if s.failed[msg] then return end
    s.failed[msg] = true
    GuildOS:RecordError(msg)
end

-- The line for a name we whispered a moment ago. Chat in lockdown is secret: left alone, unread. Every chat frame
-- runs the filter, so what it does more than once for one line must not matter.
local function ourNotFound(msg)
    local s = whispers()
    if GuildOS.Compat.IsSecret(msg) or type(msg) ~= "string" or not next(s.tried) then return false end
    local args = GuildOS:MatchFormat(msg, ERR_CHAT_PLAYER_NOT_FOUND_S)
    local name = args and args[1]
    if not name then return false end
    local now, whole, short = GetTime(), whisperKeys(name)
    local hit = renew(s.tried, whole, now)
    hit = renew(s.tried, short, now) or hit
    if not hit then return false end
    for _, fn in ipairs(s.gone) do
        local ok, err = pcall(fn, name)
        if not ok then whisperFail(err) end
    end
    return true
end

-- A chat frame is no place to raise: a filter that breaks lets the line through and is recorded once.
local function hideNotFound(_, _, msg)
    local ok, hide = pcall(ourNotFound, msg)
    if ok then return hide end
    whisperFail(hide)
    return false
end

-- Puts in the filter that hides those lines, once. True when the client has a chat filter, false when not.
function GuildOS:HideWhisperErrors()
    local s = whispers()
    if s.filtered == nil then
        local ok, added = pcall(GuildOS.Compat.AddChatFilter, "CHAT_MSG_SYSTEM", hideNotFound)
        if not ok then whisperFail(added) end
        s.filtered = (ok and added) and true or false
    end
    return s.filtered
end

-- Notes an addon whisper about to go to `name`: its "No player named" line is hidden for WHISPER_TRIED_SECONDS.
-- Every addon whisper of ours calls it right before it sends. Returns whether a filter is there to hide the line.
function GuildOS:NoteWhisper(name)
    if self.Compat.IsSecret(name) or type(name) ~= "string" or name == "" then return false end
    local s, now = whispers(), GetTime()
    for key, till in pairs(s.tried) do
        if now > till then s.tried[key] = nil end
    end
    local whole, short = whisperKeys(name)
    s.tried[whole] = now + WHISPER_TRIED_SECONDS
    if short then s.tried[short] = now + WHISPER_TRIED_SECONDS end
    return self:HideWhisperErrors()
end

-- `fn(name)` runs for each of those lines hidden, `name` as the line spells it, maybe more than once for one line.
function GuildOS:OnWhisperNotFound(fn)
    local gone = whispers().gone
    gone[#gone + 1] = fn
end

-- How a guildmate's key reads on screen: the name alone when they are on this character's realm, the
-- whole "Name-Realm" when they are not, so connected-realm namesakes never read as one person (#185).
function GuildOS:DisplayKey(key)
    if type(key) ~= "string" or key == "" then return "?" end
    local name, realm = key:match("^([^-]+)%-(.+)$")
    if name and realm == self:GetClientRealm() then return name end
    return key
end

-- Whether somebody is on this guild's roster, by their whole key: a guildmate on a connected realm is,
-- a namesake from a realm the guild is not on is not (issues #183, #185).
function GuildOS:IsGuildmate(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then return false end
    local name, realm = playerKey:match("^([^-]+)%-(.+)$")
    local idx = GuildOS.Compat.FindGuildRosterIndex(name or playerKey, realm)
    local full = idx and GetGuildRosterInfo(idx)
    return full ~= nil and self:KeyOfRosterName(full) == playerKey
end

-- A member key another client built, as this client keys that member (issue #97). On WoW: Forever
-- a key carries its builder's realm and a guild's clients answer different ones, so a key that
-- arrives inside a payload is rebuilt from its name. Forever names never hold a hyphen (the roster,
-- the senders and UnitName all give "First Surname"), so the name is what comes before the first
-- one. Anniversary keys pass through: there a realm is part of who somebody is.
function GuildOS:LocalMemberKey(key)
    if type(key) ~= "string" or key == "" then return key end
    if self:RealmBound() then return key end
    if key:find("^ally:") then return key end   -- an allied guild's member, realm-free already
    return self:GetPlayerKey(key:match("^([^-]+)") or key)
end

-- A table keyed by member keys, rekeyed with LocalMemberKey. `merge(held, incoming)` settles two
-- records that turn out to be the same member, and only ever sees two tables: a record always
-- beats a value that is not one, whichever came first. Without a merge the first record stays.
function GuildOS:LocalizeMemberTable(t, merge)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do
        local lk = self:LocalMemberKey(k)
        local held = out[lk]
        if held == nil or (type(held) ~= "table" and type(v) == "table") then
            out[lk] = v
        elseif merge and type(held) == "table" and type(v) == "table" then
            out[lk] = merge(held, v)
        end
    end
    return out
end

-- The member-keyed tables a version before issue #97 stored with another client's keys, rekeyed
-- this client's way, each with its own merge for two keys that turn out to be one member. Forever
-- only, at start-up next to RekeyMembersToThisRealm, and once per database: every receive path
-- localizes since, so another pass would only rebuild the same tables (each session's snapshots
-- among them) on every login. Each table is its own step: bad data in one leaves the rest moved,
-- and the database is marked done only when every step was, so a failed one is retried.
function GuildOS:LocalizeStoredMemberTables()
    if self:RealmBound() then return end
    local db = self.db
    if type(db) ~= "table" then return end
    local realm = self:GetClientRealm()
    if realm and db.storedKeysLocalized == realm then return end
    local rt = type(db.raidTracker) == "table" and db.raidTracker or {}
    local function points(pool)
        if type(pool) ~= "table" or type(pool.standings) ~= "table" then return end
        local start = tonumber(type(pool.config) == "table" and pool.config.startingPoints) or 0
        pool.standings = self:LocalizeMemberTable(pool.standings, function(a, b)
            a.current = (a.current or 0) + (b.current or 0) - start
            a.earned  = (a.earned or 0) + (b.earned or 0)
            a.spent   = (a.spent or 0) + (b.spent or 0)
            return a
        end)
    end
    local steps = {
        function()
            for group, recs in pairs(type(rt.attendance) == "table" and rt.attendance or {}) do
                -- The pre-group flat format is RaidTracker:MigrateAttendanceIfNeeded's to spot and rebuild.
                if type(recs) == "table" and recs.raids == nil and recs.lastRaid == nil and recs.raids25 == nil then
                    rt.attendance[group] = self:LocalizeMemberTable(recs, function(a, b)
                        local ra, rb = tonumber(a.raids) or 0, tonumber(b.raids) or 0
                        if rb ~= ra then return rb > ra and b or a end
                        return (tonumber(b.lastRaid) or 0) > (tonumber(a.lastRaid) or 0) and b or a
                    end)
                end
            end
        end,
        -- A session names each player twice, in its player list and in every snapshot: both move,
        -- or attendance rebuilt from them counts the same player late and gone early.
        function()
            for _, session in pairs(type(rt.sessions) == "table" and rt.sessions or {}) do
                if type(session) == "table" then
                    session.players = self:LocalizeMemberTable(session.players)
                    for _, snap in ipairs(type(session.snapshots) == "table" and session.snapshots or {}) do
                        if type(snap) == "table" then snap.members = self:LocalizeMemberTable(snap.members) end
                    end
                end
            end
        end,
        function()
            db.officerNotes = self:LocalizeMemberTable(db.officerNotes, function(a, b)
                return GuildOS.OfficerNotes:MergeSheet(a, b)
            end)
        end,
        function()
            db.trials = self:LocalizeMemberTable(db.trials, function(a, b) return GuildOS.TrialTracker:Merge(a, b) end)
        end,
        function()
            db.raiders = self:LocalizeMemberTable(db.raiders, function(a, b)
                return (tonumber(b.updatedAt) or 0) > (tonumber(a.updatedAt) or 0) and b or a
            end)
        end,
        function()
            if type(db.altLinks) ~= "table" then return end
            local links = {}
            for alt, main in pairs(db.altLinks) do
                local la, lm = self:LocalMemberKey(alt), self:LocalMemberKey(main)
                if la ~= lm then links[la] = lm end
            end
            db.altLinks = links
            if type(db.altStamps) == "table" then
                local stamps = {}
                for k, t in pairs(db.altStamps) do stamps[self:LocalMemberKey(k)] = t end
                db.altStamps = stamps
            end
        end,
        function() points(db.points) end,
        function()
            for _, core in pairs(type(db.cores) == "table" and db.cores or {}) do
                if type(core) == "table" then
                    local ok = self:SafeCall(points, core.points)
                    core.members = self:LocalizeMemberTable(core.members)
                    core.signups = self:LocalizeMemberTable(core.signups)
                    if not ok then error("a core's points did not move") end   -- not done: retried
                end
            end
        end,
    }
    local done = true
    for _, step in ipairs(steps) do done = self:SafeCall(step) and done end
    if done then db.storedKeysLocalized = realm end
end

-- Members a version before issue #95 stored under the sender's realm move to this client's key,
-- the newer record winning, so nobody is shown without their data or counted twice. Forever
-- only: on Anniversary another realm is another player.
function GuildOS:RekeyMembersToThisRealm()
    if self:RealmBound() then return end
    local members = self.db and self.db.members
    if type(members) ~= "table" then return end
    local moves = {}
    for key, rec in pairs(members) do
        local right = type(rec) == "table" and type(rec.name) == "string" and rec.name ~= ""
            and not (GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(rec.name)) and self:GetPlayerKey(rec.name)
        if right and right ~= key then moves[#moves + 1] = { from = key, to = right, rec = rec } end
    end
    for _, mv in ipairs(moves) do
        if members[mv.from] == mv.rec then
            local held = members[mv.to]
            local winner, loser = mv.rec, held
            if held and (tonumber(held.lastUpdate) or 0) >= (tonumber(mv.rec.lastUpdate) or 0) then
                winner, loser = held, mv.rec
            end
            -- What only the older record knew (a look, a spec) is kept, never what it got wrong.
            if loser then
                for k, v in pairs(loser) do
                    if winner[k] == nil then winner[k] = v end
                end
            end
            members[mv.to] = winner
            members[mv.from] = nil
        end
    end
end

-- The roster's own key for somebody on it, built the way the roster frame builds it (the
-- roster name, on the realm its line gives or the player's), so a note typed for them lands
-- where their sheet reads it; then the shown name and the roster's whole name. Nil when
-- nobody on the roster has that name.
function GuildOS:RosterKey(name)
    local idx = self.Compat.FindGuildRosterIndex(name)
    local full = idx and GetGuildRosterInfo(idx)
    if not full then return nil end
    local shown = full:match("^([^-]+)") or full
    return self:GetPlayerKey(shown, full:match("-(.+)$") or GetRealmName()), shown, full
end

-- Exactly somebody's roster name, with or without the realm. The roster lookup cuts at the
-- hyphen, so "Bob-Spineshatter great" would otherwise pass for Bob.
local function isRosterName(self, text)
    local _, shown, full = self:RosterKey(text)
    return shown ~= nil and (text == shown or text == full)
end

-- "<name> <text>" from a slash command. On WoW: Forever a name is two words ("Lethaniel
-- Blightwood"), so the first two are the name when they are somebody on the roster;
-- otherwise the first word, as it always was (issue #49).
function GuildOS:SplitNameAndText(rest)
    rest = strtrim(rest)
    -- A whole name and nothing after it is a name with no note, not "Blightwood" as one.
    if isRosterName(self, rest) then return nil end
    local first, second, after = rest:match("^(%S+)%s+(%S+)%s+(.+)$")
    if first and isRosterName(self, first .. " " .. second) then
        return first .. " " .. second, after
    end
    return rest:match("^(%S+)%s+(.+)$")
end

----------------------------------------------------------------------
-- Member-authored free text
----------------------------------------------------------------------
-- Text a player types (a public note, an LFG note) ends up in FontStrings and
-- in the chat frame on every OTHER player's client, so it cannot be trusted
-- raw: a bare "|" injects a texture (|T...|t), an unterminated colour (|cff...)
-- that bleeds into the rest of the line, or a fake hyperlink (|H...|h). Strip
-- the escape character entirely (escaping to "||" renders literally in frames
-- that do not process escapes, so it is not equivalent) and flatten control
-- characters and runs of whitespace.
--
-- maxBytes, when given, caps the result WITHOUT splitting a UTF-8 codepoint.
-- string.sub counts bytes while SetMaxLetters counts characters, so an
-- accented note from a ptBR/deDE/frFR/esES player is longer in bytes than it
-- looks and a naive sub leaves a half codepoint that renders as a box.
local function utf8Backoff(s)
    local i = #s
    while i > 0 do
        local b = s:byte(i)
        if b < 0x80 or b >= 0xC0 then break end   -- ASCII, or the lead byte
        i = i - 1                                 -- 10xxxxxx continuation
    end
    if i == 0 then return s end
    local lead, need = s:byte(i), 1
    if lead >= 0xF0 then need = 4
    elseif lead >= 0xE0 then need = 3
    elseif lead >= 0xC0 then need = 2 end
    if (#s - i + 1) < need then return s:sub(1, i - 1) end
    return s
end

----------------------------------------------------------------------
-- The record UI/MemberDetail.lua expects.
--
-- MemberDetail does NOT take a raw db.members entry: it needs the same merged
-- view the roster builds (UI/RosterFrame.lua), because `rank` and
-- `classDisplay` come from the LIVE guild roster and are never stored in the
-- synced member data. Passing the raw entry crashes on a nil format argument.
--
-- Returns nil when the character is not on this guild's roster.
----------------------------------------------------------------------
function GuildOS:GetMemberRecord(name, realm)
    if not name or name == "" then return nil end
    local short = name:match("^([^-]+)") or name
    realm = realm or GetRealmName()

    local idx = self.Compat and self.Compat.FindGuildRosterIndex
        and self.Compat.FindGuildRosterIndex(short, realm)
    if not idx then return nil end

    local full, rankName, rankIndex, level, classLoc, zone, note, officerNote,
          isOnline, status, classFile = GetGuildRosterInfo(idx)
    local key = self:GetPlayerKey(short, realm)
    local data = (self.db and self.db.members and self.db.members[key]) or {}

    return {
        key          = key,
        name         = short,
        fullName     = full,
        realm        = realm,
        rank         = rankName or "",
        rankIndex    = rankIndex,
        level        = level or data.level or 0,
        class        = classFile or data.class or "",
        classDisplay = classLoc or "",
        zone         = zone or "",
        note         = note or "",
        officerNote  = officerNote or "",
        isOnline     = isOnline,
        status       = status or "",
        avgIlvl      = data.avgIlvl or 0,
        gear         = data.gear,
        -- WoW: Forever: the guild roster's professions for a member whose client sent none (issue #31).
        professions  = data.professions or (self.Professions and self.Professions:LegacyList(key)),
        attunements  = data.attunements,
        stats        = data.stats,
        spec         = data.spec,
        mplus        = data.mplus,   -- retail, from the member's own client (issue #187)
        vault        = data.vault,
        race         = data.race or "",
        lastUpdate   = data.lastUpdate or 0,
        lastSync     = data.lastSync or 0,
        addonVersion = data.addonVersion,
    }
end

-- A removable chip's label (issue #59): the text cut to `maxBytes` (14) on a character
-- boundary, ".." when something was cut, then the remove mark. UI:SetChipText shortens it
-- further until it fits the chip in whatever font is drawing it.
function GuildOS:ChipLabel(text, maxBytes)
    local s = tostring(text or "")
    local short = self:SanitizeUserText(s, maxBytes or 14)
    if #short < #self:SanitizeUserText(s) then short = short .. ".." end
    return short .. "  x"
end

-- The first `n` characters of `s`, never half of one. A byte cut splits the Cyrillic, Hangul and
-- Han letters of four of the game's ten languages, and the names their players carry (#104).
function GuildOS:Utf8Head(s, n)
    s = tostring(s or "")
    local i, count = 1, 0
    while i <= #s and count < n do
        local c = s:byte(i)
        i = i + ((c >= 240 and 4) or (c >= 224 and 3) or (c >= 192 and 2) or 1)
        count = count + 1
    end
    return s:sub(1, i - 1)
end

-- How many characters `s` has, for the same cuts.
function GuildOS:Utf8Len(s)
    local _, n = tostring(s or ""):gsub("[^\128-\191]", "")
    return n
end

-- `s` cut to `maxBytes` without splitting a UTF-8 codepoint, and nothing else touched: a line of chat keeps
-- its links (issue #348).
function GuildOS:CutBytes(s, maxBytes)
    s = tostring(s or "")
    if #s <= maxBytes then return s end
    return utf8Backoff(s:sub(1, maxBytes))
end

function GuildOS:SanitizeUserText(text, maxBytes)
    local s = (tostring(text or ""):gsub("|", ""):gsub("%c", " "):gsub("%s+", " "))
    s = strtrim(s)
    if maxBytes and #s > maxBytes then
        s = utf8Backoff(s:sub(1, maxBytes))
    end
    return s
end

----------------------------------------------------------------------
-- Minimal recursive-descent JSON decoder
-- Handles objects, arrays, strings, numbers, booleans, null.
-- What it reads comes from outside the game (the site's packages, a pasted soft-reserve export): text
-- that is not JSON stops the read (`malformed`), and the caller gets nil. It used to stand still on a
-- character it did not expect inside a list or an object, a number written with an exponent among
-- them (`1e-7`), and the game froze with it.
----------------------------------------------------------------------
local function malformed() error("json", 0) end

local function decodeJson(s)
    local pos = 1

    local function skip()
        local np = s:match("^%s*()", pos)
        if np then pos = np end
    end

    local parseValue  -- forward declaration (used by parseArray/parseObject)

    local function parseString()
        pos = pos + 1  -- consume opening "
        local parts, start = {}, pos
        while pos <= #s do
            local c = s:sub(pos, pos)
            if c == '"' then
                parts[#parts+1] = s:sub(start, pos - 1)
                pos = pos + 1
                return table.concat(parts)
            elseif c == '\\' then
                parts[#parts+1] = s:sub(start, pos - 1)
                pos = pos + 1
                local e = s:sub(pos, pos)
                parts[#parts+1] = (e == 'n' and '\n') or (e == 'r' and '\r')
                              or  (e == 't' and '\t') or e
                pos   = pos + 1
                start = pos
            else
                pos = pos + 1
            end
        end
        return table.concat(parts)
    end

    local function parseNumber()
        local n, np = s:match("^(-?%d+%.?%d*)()", pos)
        if not n then malformed() end
        -- An exponent, as any JSON writer may give a very small or a very large number.
        local e, ep = s:match("^([eE][-+]?%d+)()", np)
        if e then n, np = n .. e, ep end
        pos = np
        local value = tonumber(n)
        if not value then malformed() end
        return value
    end

    local function parseArray()
        pos = pos + 1  -- consume [
        local arr = {}
        skip()
        if s:sub(pos, pos) == ']' then pos = pos + 1; return arr end
        while true do
            arr[#arr+1] = parseValue()
            skip()
            local c = s:sub(pos, pos)
            if c == ']' then pos = pos + 1; break end
            if c ~= ',' then malformed() end
            pos = pos + 1
        end
        return arr
    end

    local function parseObject()
        pos = pos + 1  -- consume {
        local obj = {}
        skip()
        if s:sub(pos, pos) == '}' then pos = pos + 1; return obj end
        while true do
            skip()
            if s:sub(pos, pos) ~= '"' then malformed() end
            local k = parseString()
            skip()
            if k == nil or s:sub(pos, pos) ~= ':' then malformed() end
            pos = pos + 1  -- consume :
            obj[k] = parseValue()
            skip()
            local c = s:sub(pos, pos)
            if c == '}' then pos = pos + 1; break end
            if c ~= ',' then malformed() end
            pos = pos + 1
        end
        return obj
    end

    parseValue = function()
        skip()
        local c = s:sub(pos, pos)
        if     c == '"' then return parseString()
        elseif c == '{' then return parseObject()
        elseif c == '[' then return parseArray()
        elseif c == 't' then pos = pos + 4; return true
        elseif c == 'f' then pos = pos + 5; return false
        elseif c == 'n' then pos = pos + 4; return nil
        else                  return parseNumber()
        end
    end

    return parseValue()
end

-- nil for text that is not JSON, whatever stopped the read (a character out of place, nesting too
-- deep for the client): the caller never sees an error, as it never did.
local function JsonDecode(s)
    if type(s) ~= "string" then return nil end
    local ok, value = pcall(decodeJson, s)
    if ok then return value end
    return nil
end

-- Shared: SoftRes reads Gargul's JSON with it and the companion import the site's. It lives here,
-- loaded on every client, because SoftRes is absent on retail and the import is not (issue #182).
GuildOS.JsonDecode = JsonDecode

function GuildOS:RegisterUtilTests()
    if not self.SelfTest then return end
    self.SelfTest:Register("utils.sanitize_escapes", function()
        if self:SanitizeUserText("|cffFF0000red|r") ~= "cffFF0000redr" then
            return false, "pipe not stripped"
        end
        if self:SanitizeUserText("|TInterface\\Icons\\X:64|t") ~= "TInterface\\Icons\\X:64t" then
            return false, "texture escape survived"
        end
        if self:SanitizeUserText("a\nb\tc") ~= "a b c" then return false, "control chars" end
        if self:SanitizeUserText("  spaced   out  ") ~= "spaced out" then return false, "trim/collapse" end
        if self:SanitizeUserText(nil) ~= "" then return false, "nil" end
        if self:SanitizeUserText({}) == nil then return false, "table must not error" end
        return true
    end)
    self.SelfTest:Register("utils.sanitize_utf8_cap", function()
        if self:SanitizeUserText("abcdef", 3) ~= "abc" then return false, "ascii cap" end
        if self:SanitizeUserText("abc", 10) ~= "abc" then return false, "under cap untouched" end
        -- "ação" is a,\xC3\xA7,a,o = 5 bytes. Capping at 2 must drop the split
        -- two-byte sequence, not leave half of it behind.
        local acao = "a\195\167ao"
        if self:SanitizeUserText(acao, 2) ~= "a" then return false, "split codepoint kept" end
        if self:SanitizeUserText(acao, 3) ~= "a\195\167" then return false, "whole codepoint dropped" end
        if self:SanitizeUserText(acao, 5) ~= acao then return false, "exact fit" end
        return true
    end)
    -- _RepointGroup is pure: no db, no comm. Pin the three re-main outcomes.
    self.SelfTest:Register("altlink.repoint_promote", function()
        local links = { ["Alt-R"] = "Main-R", ["Alt2-R"] = "Main-R" }
        local out = self:_RepointGroup(links, { "Main-R", "Alt-R", "Alt2-R" }, "Alt-R")
        if out["Alt-R"] ~= nil then return false, "new main must have no entry" end
        if out["Main-R"] ~= "Alt-R" then return false, "old main not re-pointed" end
        if out["Alt2-R"] ~= "Alt-R" then return false, "sibling not re-pointed" end
        if links["Alt-R"] ~= "Main-R" then return false, "input mutated" end
        return true
    end)
    self.SelfTest:Register("altlink.repoint_single", function()
        local out = self:_RepointGroup({}, { "Solo-R" }, "Solo-R")
        if next(out) ~= nil then return false, "1-member group must add nothing" end
        return true
    end)
    self.SelfTest:Register("altlink.repoint_noop_main", function()
        local out = self:_RepointGroup({ ["Alt-R"] = "Main-R" }, { "Main-R", "Alt-R" }, "Main-R")
        if out["Main-R"] ~= nil then return false, "main must stay the main" end
        if out["Alt-R"] ~= "Main-R" then return false, "alt must be unchanged" end
        return true
    end)
end

-- A date with day and month in the order the client's language writes them, then `rest`
-- (" %H:%M", "/%Y"): the addon read month first in every language (issue #170).
local MONTH_FIRST = { enUS = true, koKR = true, zhCN = true, zhTW = true }
function GuildOS:DateText(timestamp, rest)
    return date((MONTH_FIRST[GetLocale()] and "%m/%d" or "%d/%m") .. (rest or ""), timestamp)
end

function GuildOS:TimeAgo(timestamp)
    if not timestamp or timestamp == 0 then return L["Never"] end
    local diff = time() - timestamp
    if diff < 60 then return L["Just now"]
    elseif diff < 3600 then return math.floor(diff / 60) .. L["m ago"]
    elseif diff < 86400 then return math.floor(diff / 3600) .. L["h ago"]
    else return math.floor(diff / 86400) .. L["d ago"]
    end
end

----------------------------------------------------------------------
-- Chat Player Link: Guild Invite
-- Alt+Click a player name in chat to send a guild invite
----------------------------------------------------------------------
function GuildOS:HookChatInvite()
    hooksecurefunc("SetItemRef", function(link, _, button)
        if not GuildOS.Compat.AddonMayInvite() then return end   -- Anniversary only (#256)
        if button ~= "LeftButton" or not IsAltKeyDown() then return end
        if not link then return end

        local name = link:match("^player:([^:]+)")
        if name and name ~= "" and GuildOS.Compat.GuildInvite(name) then
            GuildOS:Print(L["Guild invite sent to "] .. name .. L[". (Alt+Click)"])
        end
    end)
end

----------------------------------------------------------------------
-- Profession Freshness Check & Reminder
----------------------------------------------------------------------
local STALE_THRESHOLD = 86400 -- 24 hours

function GuildOS:GetStaleProfessions()
    local myData = self.db and self.db.myData
    if not myData or not myData.professions then return {} end

    local scanTimes = (self.db and self.db.recipeScanTimes) or {}
    local stale = {}
    local now = time()

    local DC = self.DataCollector
    for _, prof in ipairs(myData.professions) do
        local isGathering = DC and DC.IsGatheringProfession and DC:IsGatheringProfession(prof.name)
        if prof.isPrimary and prof.name and not isGathering then
            local lastScan = scanTimes[prof.name]
            if not lastScan or (now - lastScan) > STALE_THRESHOLD then
                table.insert(stale, prof.name)
            end
        end
    end

    return stale
end

function GuildOS:CheckProfessionFreshness()
    if self.Professions then return end   -- WoW: Forever reads recipes without a window (issue #31)
    local stale = self:GetStaleProfessions()
    if #stale == 0 then return end

    self:ShowProfessionReminder(stale)
    self:Print(string.format(L["|cffFFAA00You have %d profession(s) with outdated recipe data.|r Open them to sync!"], #stale))
end

function GuildOS:ShowProfessionReminder(staleProfessions)
    if self.profReminderFrame then
        self.profReminderFrame:Hide()
        self.profReminderFrame = nil
    end

    local C = self.Colors

    local frame = CreateFrame("Frame", "GuildOSProfReminder", UIParent, "BackdropTemplate")
    frame:SetSize(420, 70)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -80)
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(100)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = GuildOS.UI:Edge(frame),
    })
    frame:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.95)
    frame:SetBackdropBorderColor(C.accent.r, C.accent.g, C.accent.b, 0.8)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    -- Accent stripe on top
    local stripe = frame:CreateTexture(nil, "ARTWORK")
    stripe:SetTexture("Interface\\Buttons\\WHITE8x8")
    stripe:SetVertexColor(C.accent.r, C.accent.g, C.accent.b, 0.9)
    stripe:SetHeight(2)
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("TOPRIGHT", -1, -1)

    -- Icon (trade skill icon)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", 12, 0)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Wrench_01")

    -- Title
    local titleFS = frame:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(titleFS, 11)
    titleFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    titleFS:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    titleFS:SetText(L["OutlawOS — Profession Sync Required"])

    -- Description
    -- Kept in English as keys; shown in the reader's language (issue #114).
    local shown = {}
    for i, name in ipairs(staleProfessions) do shown[i] = L[name] end
    local profNames = table.concat(shown, ", ")
    local descFS = frame:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(descFS, 10)
    descFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -4)
    descFS:SetWidth(320)
    descFS:SetJustifyH("LEFT")
    descFS:SetWordWrap(true)
    descFS:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
    descFS:SetText(L["Open your profession windows to update recipe data:\n|cffFFFFFF"] .. profNames .. "|r")

    -- Close button
    local closeBtn = CreateFrame("Button", nil, frame)
    closeBtn:SetSize(16, 16)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetNormalFontObject(GameFontNormalSmall)

    local closeFS = closeBtn:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(closeFS, 12)
    closeFS:SetPoint("CENTER", 0, 0)
    closeFS:SetText("x")
    closeFS:SetTextColor(C.silver.r, C.silver.g, C.silver.b)

    closeBtn:SetScript("OnEnter", function()
        closeFS:SetTextColor(C.red.r, C.red.g, C.red.b)
    end)
    closeBtn:SetScript("OnLeave", function()
        closeFS:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
    end)
    closeBtn:SetScript("OnClick", function()
        frame:Hide()
        GuildOS.profReminderFrame = nil
    end)

    -- Fade in
    frame:SetAlpha(0)
    frame:Show()
    local elapsed = 0
    frame:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed < 0.3 then
            self:SetAlpha(elapsed / 0.3)
        else
            self:SetAlpha(1)
            self:SetScript("OnUpdate", nil)
        end
    end)

    self.profReminderFrame = frame
    self.profReminderStale = {}
    for _, name in ipairs(staleProfessions) do
        self.profReminderStale[name] = true
    end
end

function GuildOS:CheckAndDismissProfessionReminder()
    if not self.profReminderFrame or not self.profReminderStale then return end

    local scanTimes = (self.db and self.db.recipeScanTimes) or {}
    local now = time()

    for profName, _ in pairs(self.profReminderStale) do
        local lastScan = scanTimes[profName]
        if lastScan and (now - lastScan) <= STALE_THRESHOLD then
            self.profReminderStale[profName] = nil
        end
    end

    -- Check if any are still stale
    if not next(self.profReminderStale) then
        local frame = self.profReminderFrame
        -- Fade out
        local elapsed = 0
        frame:SetScript("OnUpdate", function(self, dt)
            elapsed = elapsed + dt
            if elapsed < 0.5 then
                self:SetAlpha(1 - (elapsed / 0.5))
            else
                self:Hide()
                self:SetScript("OnUpdate", nil)
                GuildOS.profReminderFrame = nil
                GuildOS.profReminderStale = nil
            end
        end)
        GuildOS:Print(L["|cff00ff00All professions synced!|r Recipe data is up to date."])
    end
end

function GuildOS:DismissProfessionReminder()
    if self.profReminderFrame then
        self.profReminderFrame:Hide()
        self.profReminderFrame = nil
        self.profReminderStale = nil
    end
end

----------------------------------------------------------------------
-- Data exports (tab-separated, paste straight into Sheets/Excel).
-- Headers stay in English on purpose so exports are a stable interchange
-- format regardless of the client locale.
----------------------------------------------------------------------
-- The roster as tab-separated text; the Attunements column only where the game has them (TBC,
-- ADR-0014; issue #184), as Exporter:RosterData.
function GuildOS:ExportRoster()
    local AT = self.AttunementTracker
    local lines = { AT and "Name\tClass\tLevel\tRank\tiLvl\tAttendance%\tAttunements\tLastSeen"
        or "Name\tClass\tLevel\tRank\tiLvl\tAttendance%\tLastSeen" }
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local name, rankName, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        if name then
            local short = name:match("^([^-]+)") or name
            local realm = name:match("-(.+)$") or GetRealmName()
            local key = self:GetPlayerKey(short, realm)
            local d = self.db.members[key] or {}
            local att = self.RaidTracker and self.RaidTracker:GetAttendance25ManPercent(key) or 0
            local lastSeen = (d.lastUpdate and d.lastUpdate > 0) and date("%Y-%m-%d", d.lastUpdate) or ""
            local row = { short, classFile or "", level or 0, rankName or "", d.avgIlvl or 0, att }
            if AT then
                local attDone, attTotal = 0, #AT:GetGuildColumns()
                for _, a in ipairs(AT:GetEffectiveAttunements(key)) do
                    if a.complete and a.questsTotal and a.questsTotal > 0 then attDone = attDone + 1 end
                end
                row[#row + 1] = attDone .. "/" .. attTotal
            end
            row[#row + 1] = lastSeen
            lines[#lines + 1] = table.concat(row, "\t")
        end
    end
    return table.concat(lines, "\n")
end

function GuildOS:ExportLoot()
    local lines = { "Date\tItem\tPlayer\tRaid" }
    for _, e in ipairs(self.db.lootHistory or {}) do
        local itemName = (e.itemLink and GuildOS.Compat.GetItemInfo(e.itemLink)) or e.itemName or "?"
        local dateStr = e.timestamp and date("%Y-%m-%d %H:%M", e.timestamp) or ""
        lines[#lines + 1] = table.concat({ dateStr, itemName, e.player or "?", e.raid or "" }, "\t")
    end
    return table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- First-seen tracking. WoW exposes no guild join date, so GuildOS
-- records when it first observed each member in the roster. This is a
-- "known to GuildOS since" date, not the true join date.
----------------------------------------------------------------------
function GuildOS:RecordFirstSeen()
    if not self.db then return end
    if not self.db.firstSeen then self.db.firstSeen = {} end
    -- The first look at a guild sees everybody at once, and nobody there just joined: the digest
    -- counts from it (issue #170). It waits for the whole roster, or the rest would read as new.
    if not next(self.db.firstSeen) then
        if not self:WholeRoster() then return end
        self.db.firstSeenSince = GetServerTime()
    end
    local now = GetServerTime()
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local name = GetGuildRosterInfo(i)
        if name then
            local key = self:RosterFirstSeenKey(name)
            if key and not self.db.firstSeen[key] then
                self.db.firstSeen[key] = now
            end
        end
    end
end

function GuildOS:GetFirstSeen(playerKey)
    return self.db and self.db.firstSeen and self.db.firstSeen[playerKey]
end

----------------------------------------------------------------------
-- The guild roster's names, or nil while it is not the whole guild: not loaded yet (it reads as
-- empty), or with a row the client did not answer, when that member would read as gone. Whatever
-- acts on "not on the roster" asks here first (issue #203). "Show Offline Members" is not asked:
-- GetNumGuildMembers counts the whole guild either way, and with it off retail 12.1.5 still
-- answered all 943 rows of a guild with 10 online; a client that hid them would leave rows empty.
----------------------------------------------------------------------
-- One shared copy of the roster for the callers that only read it. Rebuilt at most every 20 seconds and
-- only after a roster update has arrived, into the same tables, so a screen that asks again costs no scan.
-- rows[i] = { name, rank, rankIndex, level, zone, online, classFile }; byKey and byShort give the rank index
-- (the lowest, for namesakes), which is what the rank checks on every incoming sync message need.
local RS = { rows = {}, n = 0, byKey = {}, byShort = {}, at = -1000, ev = -1, built = 0 }
GuildOS._rosterSnap = RS
function GuildOS:NoteRosterEvent() self._rosterEv = (self._rosterEv or 0) + 1 end
function GuildOS:RosterSnapshot(force)
    local t = GetTime and GetTime() or 0
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    local fresh = RS.ev == (self._rosterEv or 0) and RS.n == total
    if not force and total > 0 and (fresh or t - RS.at < 20) and RS.n > 0 then return RS end
    if not force and total == 0 and t - RS.at < 5 then return RS end
    RS.at, RS.ev, RS.n = t, self._rosterEv or 0, 0
    wipe(RS.byKey); wipe(RS.byShort)
    local retail = GuildOS.Client and GuildOS.Client.isRetail
    for i = 1, total do
        local name, rank, rankIndex, level, _, zone, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if name then
            local row = RS.rows[RS.n + 1]
            if not row then row = {}; RS.rows[RS.n + 1] = row end
            RS.n = RS.n + 1
            row.name, row.rank, row.rankIndex, row.level, row.zone, row.online, row.classFile =
                name, rank, rankIndex, level, zone, online, classFile
            local short = name:match("^([^-]+)") or name
            if rankIndex and (RS.byShort[short] == nil or rankIndex < RS.byShort[short]) then RS.byShort[short] = rankIndex end
            if retail then
                local key = self:KeyOfRosterName(name)
                if key and RS.byKey[key] == nil then RS.byKey[key] = rankIndex or false end
            end
        end
    end
    for i = RS.n + 1, #RS.rows do RS.rows[i] = nil end
    RS.built = RS.built + 1
    return RS
end

function GuildOS:WholeRoster(into)
    local n = GetNumGuildMembers() or 0
    if n == 0 then return nil end
    local names = into or {}
    if into then wipe(into) end
    for i = 1, n do
        local full = GetGuildRosterInfo(i)
        if not full then return nil end
        names[i] = full
    end
    return names
end

----------------------------------------------------------------------
-- Whoever leaves the guild goes with it (issue #203): on every roster update, in every client,
-- with no button to press. What describes them as a member goes: the member row, first-seen,
-- professions, recipes and wishlist. What happened and what officers wrote stays: attendance,
-- loot, notes, trials, the ban list, loot priorities, alts. Nothing happens while the roster is
-- not whole (WholeRoster), nor while the loaded db is another guild's (it is resolved at login
-- only: a guild changed mid-session would be read against the wrong roster). The player's own
-- records always stay: were the own key ever to differ from the roster's (a surname the client
-- did not give), dropping them would wipe what this client publishes.
-- ponytail: a full pass on every GUILD_ROSTER_UPDATE, like RecordFirstSeen's; throttle it if a big
-- guild ever shows it in a profile.
----------------------------------------------------------------------
----------------------------------------------------------------------
-- /outlawos cleanup (1.53.01): clears what this client still holds about people who have left the guild,
-- beyond what DropDeparted takes on its own: their profile leftovers, trial records, officer notes and
-- alt links. Checked against the live roster, so nobody in the guild is touched. Kept on purpose: the ban
-- list, the recruit scanner's who-was-already-whispered lists and the alumni list (they exist to remember
-- people who left). It counts first and deletes only after a confirm. The names cleared are remembered so
-- another officer's bulk trial or note sync doesn't bring them back; someone who rejoins is in the roster again
-- and is let through.
----------------------------------------------------------------------
local function cleanShort(k) return (tostring(k):match("^([^-]+)") or tostring(k)):lower() end
local function cleanupPlan(self)
    local roster = self.db and self:IsOnGuildDB() and self:WholeRoster()
    if not roster or #roster < 10 then return nil end
    local here = {}
    for _, full in ipairs(roster) do here[cleanShort(full)] = true end
    here[cleanShort(self.Compat.PlayerName() or "")] = true
    local db, eko = self.db, self.db.eko or {}
    local stores = {
        -- profile leftovers
        { db, "members", "profile" }, { db, "professions", "profile" }, { db, "firstSeen", "profile" },
        { db, "recipes", "profile" }, { db, "guildWishlists", "profile" }, { db, "ekoLastOnline", "profile" },
        { db.chatLookup or {}, "people", "profile" }, { eko, "patchUsers", "profile" }, { eko, "notLevels", "profile" },
        { db, "ekoDiscord", "profile" }, { db, "raidSignup", "profile" }, { db, "recruitStats", "profile" },
        { db, "roleAssign", "profile" },
        -- trials
        { db, "trials", "trials" }, { db, "trialBaseline", "trials" },
        -- officer notes and alt links
        { db, "officerNotes", "notes" }, { db, "altLinks", "alts" },
    }
    local plan, people, counts, total = {}, {}, {}, 0
    for _, st in ipairs(stores) do
        local t = type(st[1]) == "table" and st[1][st[2]]
        if type(t) == "table" then
            for key in pairs(t) do
                if type(key) == "string" and key:find("%a") and not key:find("^ally:") and not here[cleanShort(key)] then
                    plan[#plan + 1] = { t, key, st[3], st[2] }
                    people[cleanShort(key)] = true
                    counts[st[3]] = (counts[st[3]] or 0) + 1
                    total = total + 1
                end
            end
        end
    end
    local np = 0
    for _ in pairs(people) do np = np + 1 end
    return plan, np, counts, total, people
end

function GuildOS:CleanupDeparted(confirmed)
    local plan, np, counts, total, people = cleanupPlan(self)
    if not plan then
        self:Print("Cleanup needs the full guild roster, which isn't loaded yet. Open the guild window once and try again.")
        return
    end
    if total == 0 then self:Print("Nothing to clean up: no data left for anyone who has left the guild.") return end
    if not confirmed then
        local text = string.format("Clear OutlawOS data for |cffFFD700%d people|r who are no longer in the guild?\n\n" ..
            "Profile leftovers: %d   Trial records: %d   Officer notes: %d   Alt links: %d\n\n" ..
            "The ban list and the recruit scanner's whisper lists are kept. This can't be undone.",
            np, counts.profile or 0, counts.trials or 0, counts.notes or 0, counts.alts or 0)
        StaticPopupDialogs.OUTLAWOS_CLEANUP = StaticPopupDialogs.OUTLAWOS_CLEANUP or {
            text = "%s", button1 = "Clear it", button2 = "Cancel",
            OnAccept = function() GuildOS:SafeCall(GuildOS.CleanupDeparted, GuildOS, true) end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopup_Show("OUTLAWOS_CLEANUP", text)
        return
    end
    local now = GetServerTime()
    self.db.altStamps = self.db.altStamps or {}
    for _, p in ipairs(plan) do
        local t, key, kind = p[1], p[2], p[3]
        t[key] = nil
        if kind == "alts" then self.db.altStamps[key] = now end   -- a removal with its time: older copies can't re-add it
        if p[4] == "professions" and self.Professions and self.Professions.Changed then pcall(self.Professions.Changed, self.Professions, key) end
    end
    self.db.clearedDeparted = self.db.clearedDeparted or {}
    for name in pairs(people) do self.db.clearedDeparted[name] = now end
    if self.ChatLookup then self.ChatLookup._cache = nil end
    self:Print(string.format("Cleared %d entries for %d people who left the guild.", total, np))
    if self.RefreshRosterUI then pcall(self.RefreshRosterUI, self) end
end

-- True when this client cleared `key` with /outlawos cleanup and they are still not in the guild: a bulk
-- sync from another officer leaves them out.
function GuildOS:WasClearedDeparted(key)
    local c = self.db and self.db.clearedDeparted
    if not c or not c[cleanShort(key)] then return false end
    local roster = self:WholeRoster()
    if not roster then return true end
    local k = cleanShort(key)
    for _, full in ipairs(roster) do
        if cleanShort(full) == k then c[k] = nil; return false end   -- they came back
    end
    return true
end

-- Kept between passes and emptied each time: a 900-name set built from nothing grows by doubling, and every
-- step leaves its old table to the collector. Nothing handed these tables on keeps them.
function GuildOS:DropDeparted()
    local perf = self.Perf
    local pt = perf and perf:Start()
    local roster = self.db and self:IsOnGuildDB() and self:WholeRoster()
    if perf then perf:Stop("roster departed read", pt); pt = perf:Start() end
    if not roster then return end
    local me = self:GetPlayerKey(self.Compat.PlayerName())
    local present = { [me] = true }
    -- guildWishlists is keyed by the name lowercased, with its realm on retail only.
    local names = { [me:lower()] = true, [(self.Compat.PlayerName() or ""):lower()] = true }
    for _, full in ipairs(roster) do
        local key, keyLow, shortLow = self:RosterKeyLower(full)
        if key then
            present[key] = true
            names[keyLow], names[shortLow] = true, true
        end
    end
    if perf then perf:Stop("roster departed keys", pt); pt = perf:Start() end
    -- Raid cores and sign-ups let go of them first, while first-seen still says they were guildmates (1.52.16).
    if self.CoreManager and self.CoreManager.DropDeparted then
        pcall(self.CoreManager.DropDeparted, self.CoreManager, present)
    end
    -- and the sign-ups of upcoming calendar events
    if self.Calendar and self.Calendar.DropDeparted then
        pcall(self.Calendar.DropDeparted, self.Calendar, present)
    end
    if perf then perf:Stop("roster departed cores and calendar", pt); pt = perf:Start() end
    -- A members row their own client never published is an inspect (SpecChecker): a pug, or on
    -- retail a cross-guild core member whose scanned spec picks their role. Not a guildmate's sheet.
    for key, rec in pairs(self.db.members or {}) do
        if not present[key] and (tonumber(rec.lastUpdate) or 0) > 0 then self.db.members[key] = nil end
    end
    if perf then perf:Stop("roster departed members", pt); pt = perf:Start() end
    -- A founder who left loses the badge before their date goes (WoW: Forever, issue #209).
    if self.Founding then self.Founding:Departed(present) end
    if perf then perf:Stop("roster departed founding", pt); pt = perf:Start() end
    for _, store in ipairs({ "firstSeen", "recipes" }) do
        for key in pairs(self.db[store] or {}) do
            if not present[key] then self.db[store][key] = nil end
        end
    end
    if perf then perf:Stop("roster departed stores", pt); pt = perf:Start() end
    for key in pairs(self.db.professions or {}) do
        if not present[key] then
            self.db.professions[key] = nil
            if self.Professions then self.Professions:Changed(key) end
        end
    end
    if perf then perf:Stop("roster departed professions", pt); pt = perf:Start() end
    for key in pairs(self.db.guildWishlists or {}) do
        if not names[key] then self.db.guildWishlists[key] = nil end
    end
    -- and their guild-chat history (ChatLookup keys a speaker by their name lowercased) (1.53.00)
    local people = self.db.chatLookup and self.db.chatLookup.people
    if type(people) == "table" then
        local dropped = false
        for key in pairs(people) do
            local k = tostring(key):lower()
            if not names[k] and not names[(k:match("^([^-]+)") or k)] then people[key] = nil; dropped = true end
        end
        if dropped and self.ChatLookup then self.ChatLookup._cache = nil end
    end
    if perf then perf:Stop("roster departed wishlists and chat", pt); pt = perf:Start() end
    -- Who is in the guild right now, for the festival draws (GuildOS:InGuildNow).
    self._presentNames = names
    -- Once a day, the name-keyed leftovers /outlawos cleanup used to need doing by hand: last-online times,
    -- level notices, version check-ins, controller marks and Discord marks. Trial records, officer notes and
    -- alt links stay manual (/outlawos cleanup).
    local t = GetServerTime and GetServerTime() or time()
    if (self.db.departedSweptAt or 0) < t - 86400 then
        self.db.departedSweptAt = t
        local eko = self.db.eko or {}
        local swept = 0
        for _, st in ipairs({ { self.db, "ekoLastOnline" }, { eko, "notLevels" }, { eko, "patchUsers" }, { eko, "padUsers" }, { self.db, "ekoDiscord" } }) do
            local tbl = st[1][st[2]]
            if type(tbl) == "table" then
                for key in pairs(tbl) do
                    local k = tostring(key):lower()
                    if not names[k] and not names[(k:match("^([^-]+)") or k)] then tbl[key] = nil; swept = swept + 1 end
                end
            end
        end
        self._departedSwept = swept
        -- Festival records older than last year: the account's collections (Winter Veil globes, keepsakes)
        -- are kept elsewhere, so a finished year's sign-ups, gifts and finds are only weight.
        local thisYear = tonumber(date("%Y", t)) or 0
        for _, key in ipairs({ "veil", "lunar", "love", "egghunt", "newyear", "childweek", "midsummer" }) do
            local years = self.db[key]
            if type(years) == "table" then
                for y in pairs(years) do
                    local yn = tonumber(y)
                    if yn and yn > 1999 and yn < thisYear - 1 then years[y] = nil end
                end
            end
        end
    end
    if perf then perf:Stop("roster departed daily sweep", pt) end
end

-- True when `name` is in the guild by the last whole roster this client read; nil when no roster has been read
-- yet (so a caller keeps everyone rather than dropping people on a guess).
function GuildOS:InGuildNow(name)
    local names = self._presentNames
    if not names or type(name) ~= "string" then return nil end
    local k = name:lower()
    return (names[k] or names[(k:match("^([^-]+)") or k)]) and true or false
end
