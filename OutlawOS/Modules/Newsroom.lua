----------------------------------------------------------------------
-- OutlawOS - The Newsroom (the Outlaw Gazette's team)
-- Officers name an Editor and Reporters (the shared "newsteam" record). The team writes stories on a Story
-- Desk (Idea -> Drafting -> In Review -> Approved -> Published), from story starters, templates, tips,
-- interviews and quotes. The Editor sorts the approved stories into sections, copies the issue for Discord
-- (split into posts) and publishes it to the Gazette, by hand or on a schedule. Readers read the issue and
-- its back issues, react to stories, send tips (anonymous if they like) and post classifieds.
--
-- Records sync like Mentorship's: each carries a revision, the newest wins, and a client that logs in late
-- asks and whoever holds newer records answers. Each record is checked against who may write it.
----------------------------------------------------------------------
local N = {}
GuildOS.Newsroom = N

N.TITLE_MAX = 80
N.BODY_MAX  = 900
N.TIP_MAX   = 600   -- 1.51.62: was 200, too short to tell a story
N.AD_MAX    = 600   -- 1.51.62: was 120
N.Q_MAX     = 5
N.DISCORD_MAX = 3900   -- the guild's Discord takes 4000 a post
N.AD_DAYS   = 7

N.BEATS = {
    { key = "dng",   text = "Dungeons & Bounties" },
    { key = "raid",  text = "Raids" },
    { key = "new",   text = "New Blood" },
    { key = "econ",  text = "Economy" },
    { key = "world", text = "Around Azeroth" },
    { key = "col",   text = "Opinion" },
    { key = "letter", text = "Letter to the Editor" },   -- printed in the Letters block, with a reply
}
-- The beats a team member covers (a letter goes to the Editor, not to a beat).
N.TEAM_BEATS = {}
for _, b in ipairs(N.BEATS) do if b.key ~= "letter" then N.TEAM_BEATS[#N.TEAM_BEATS + 1] = b end end
N.BEAT_TEXT = {}
for _, b in ipairs(N.BEATS) do N.BEAT_TEXT[b.key] = b.text end

N.SECTIONS = { { key = "lead", text = "Lead" }, { key = "feature", text = "Feature" }, { key = "brief", text = "Brief" } }
N.SEC_TEXT = { lead = "Lead", feature = "Features", brief = "Briefs" }

-- Reactions: text labels (the game font has no emoji).
N.REACTS = { { key = "ale", text = "Cheers" }, { key = "sword", text = "Epic" }, { key = "lol", text = "Ha!" }, { key = "heart", text = "Love it" } }
N.REACT_OK = {}
for _, r in ipairs(N.REACTS) do N.REACT_OK[r.key] = r end

N.AD_KINDS = { { key = "wts", text = "WTS" }, { key = "wtb", text = "WTB" }, { key = "lfc", text = "LF crafter" }, { key = "lfg", text = "LF group" } }
N.AD_TEXT = {}
for _, a in ipairs(N.AD_KINDS) do N.AD_TEXT[a.key] = a.text end

-- Story templates: a headline start and a body to fill.
N.TEMPLATES = {
    { key = "raid", text = "Raid recap", beat = "raid", title = "Raid recap: ",
      body = "Boss(es) down: \nMVP: \nBest loot: \nFunniest moment: \nNext week: " },
    { key = "spot", text = "Member spotlight", beat = "new", title = "Spotlight: ",
      body = "Who they are: \nWhat they play: \nFavorite moment in the guild: \nA tip for new Outlaws: " },
    { key = "bounty", text = "Bounty race", beat = "dng", title = "Bounty race: ",
      body = "Who leads: \nBiggest clear: \nStill at large: \nWho to watch: " },
    { key = "craft", text = "Crafter for hire", beat = "econ", title = "For hire: ",
      body = "Crafter: \nWhat they make: \nHow to order (Crafts tab): " },
}

N.STATUS_TEXT = { idea = "Idea", draft = "Drafting", review = "In Review", approved = "Approved", published = "Published", gone = "Removed" }
local STATUS_OK = { idea = true, draft = true, review = true, approved = true, published = true, gone = true }
N.DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

local function short(n)
    if type(n) ~= "string" then return nil end
    return n:match("^([^%-]+)") or n
end
N.short = short
local function key(n) return n and short(n):lower() end
N.key = key
local function now() return (GetServerTime and GetServerTime()) or time() end
local seq = 0
local function newRev() seq = (seq + 1) % 100; return now() * 100 + seq end
local function me() return short((UnitName and UnitName("player")) or "") or "" end
local function clean(s, max, keepLines)
    if type(s) ~= "string" then return "" end
    s = s:gsub("|", "/")
    if keepLines then s = s:gsub("[%z\1-\9\11-\31]", " ") else s = s:gsub("%c", " ") end
    s = s:match("^%s*(.-)%s*$") or ""
    if #s > max then s = s:sub(1, max) end
    return s
end
N.Clean = clean
local function idFor(prefix)
    return prefix .. ((key(me()) or "x"):gsub("%s", "")):sub(1, 5) .. newRev()
end

-- Names on WoW: Forever can be a first name ("Vyctoria", what a client calls itself) or the whole name
-- ("Vyctoria Windwhisper", the roster's). Either finds the other.
local function first(n) n = key(n) return n and (n:match("^(%S+)") or n) end
local function sameName(a, b)
    a, b = key(a), key(b)
    if not a or not b then return false end
    if a == b then return true end
    if not a:find(" ") or not b:find(" ") then return first(a) == first(b) end
    return false
end
N.SameName = sameName

function N:DB()
    local db = GuildOS.db
    if not db then return nil end
    db.newsroom = db.newsroom or {}
    local d = db.newsroom
    d.stories = d.stories or {}   -- [id] = { id, title, beat, body, author, st, sec, slot, note, due, tipFrom, at, rev }
    d.tips    = d.tips or {}      -- [id] = { id, from, text, beat, anon, about, st, at, rev }
    d.issues  = d.issues or {}    -- [week] = { week, text, at, by, ids, lead, rev }
    d.reacts  = d.reacts or {}    -- [story id] = { [name key] = { e, rev } }
    d.reads   = d.reads or {}     -- [week] = { [name key] = true }
    d.intv    = d.intv or {}      -- [id] = { id, to, by, story, qs, ans, st, at, rev }
    d.quotes  = d.quotes or {}    -- [id] = { id, who, text, story, by, st, at, rev }
    d.ads     = d.ads or {}       -- [id] = { id, from, kind, text, at, gone, rev }
    d.shorts  = d.shorts or {}    -- [id] = { id, week, from, title, body, st = entry|chosen|declined, by, note, at, rev }
    d.themes  = d.themes or {}    -- [week] = { week, text, by, rev }
    d.apps    = d.apps or {}      -- [id] = { id, from, beats, role, text, st = open|accepted|declined|recommended, by, at, rev }
    d.beats   = d.beats or {}     -- [name key] = { name, beats, rev }
    d.lastRev = d.lastRev or 0
    return d
end

local function weekKey()
    local E = GuildOS.EKO
    local ws = (E and E.WeekStart) and E:WeekStart() or now()
    return tostring(ws)
end
N.WeekKey = weekKey

----------------------------------------------------------------------
-- The team
----------------------------------------------------------------------
function N:Team()
    local E = GuildOS.EKO
    local rec = E and E.GetShared and E:GetShared("newsteam")
    return type(rec) == "table" and rec or {}
end

function N:RoleOf(name)
    if not name then return nil end
    local t = self:Team()
    if t[key(name)] then return t[key(name)] end
    for k, v in pairs(t) do if sameName(k, name) then return v end end
    return nil
end

local function isOfficerName(name)
    if sameName(name, me()) then return GuildOS:IsOfficer() and true or false end
    if not GuildOS.IsOfficerByName then return false end
    if GuildOS:IsOfficerByName(short(name)) then return true end
    local E = GuildOS.EKO
    local roster = E and E.Roster and E:Roster() or {}
    for rn in pairs(roster) do
        if sameName(rn, name) and rn ~= short(name) and GuildOS:IsOfficerByName(rn) then return true end
    end
    return false
end

function N:IsEditor(name)
    name = name or me()
    return self:RoleOf(name) == "Editor" or isOfficerName(name) or false
end

function N:IsTeam(name)
    name = name or me()
    return self:RoleOf(name) ~= nil or self:IsEditor(name)
end

function N:SetRole(name, role)
    local E = GuildOS.EKO
    if not (E and E.SetShared and GuildOS:IsOfficer()) then return false, "Officers only." end
    name = short(name or "")
    if not name or name == "" then return false, "Type a name." end
    local map = {}
    for k, v in pairs(self:Team()) do map[k] = v end
    for k in pairs(map) do if sameName(k, name) then map[k] = nil end end
    map[key(name)] = (N.ROLE_OK and N.ROLE_OK[role] or role == "Editor" or role == "Reporter") and role or nil
    return E:SetShared("newsteam", map)
end

-- A team member's beats ("dng,raid"), and who covers a beat.
function N:BeatsOf(name)
    local d = self:DB()
    if not d then return "" end
    for k, b in pairs(d.beats) do if sameName(k, name) then return b.beats or "" end end
    return ""
end
function N:CoverOf(beat)
    local d, out = self:DB(), {}
    if not d or not beat then return out end
    for _, b in pairs(d.beats) do
        if self:IsTeam(b.name) then
            for k in tostring(b.beats or ""):gmatch("[^,]+") do if k == beat then out[#out + 1] = b.name end end
        end
    end
    table.sort(out)
    return out
end

----------------------------------------------------------------------
-- Reading
----------------------------------------------------------------------
function N:Stories(status)
    local d, out = self:DB(), {}
    if not d then return out end
    for _, s in pairs(d.stories) do
        if s.st ~= "gone" and (not status or s.st == status) then out[#out + 1] = s end
    end
    table.sort(out, function(a, b)
        if (a.slot or 99) ~= (b.slot or 99) then return (a.slot or 99) < (b.slot or 99) end
        return (a.rev or 0) > (b.rev or 0)
    end)
    return out
end

function N:Tips(status)
    local d, out = self:DB(), {}
    if not d then return out end
    for _, t in pairs(d.tips) do
        if not status or t.st == status then out[#out + 1] = t end
    end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

-- Who a tip shows as: "Anonymous" to the team, its sender to officers (to stop abuse) and to the sender.
function N:TipFrom(t, viewer)
    viewer = viewer or me()
    if not t.anon or sameName(t.from, viewer) or GuildOS:IsOfficer() then return tostring(t.from) .. (t.anon and " (anonymous)" or "") end
    return "Anonymous"
end

function N:Ads()
    local d, out = self:DB(), {}
    if not d then return out end
    local cutoff = now() - N.AD_DAYS * 86400
    for _, a in pairs(d.ads) do if not a.gone and (a.at or 0) >= cutoff then out[#out + 1] = a end end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

function N:Interviews()
    local d, out = self:DB(), {}
    if not d then return out end
    for _, iv in pairs(d.intv) do out[#out + 1] = iv end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

function N:Quotes()
    local d, out = self:DB(), {}
    if not d then return out end
    for _, q in pairs(d.quotes) do out[#out + 1] = q end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

-- Reactions on a story: { [key] = count }, total, and mine.
function N:Reactions(id)
    local d = self:DB()
    local counts, total, mine = {}, 0, nil
    for who, r in pairs(d and d.reacts[id] or {}) do
        if N.REACT_OK[r.e] then
            counts[r.e] = (counts[r.e] or 0) + 1; total = total + 1
            if sameName(who, me()) then mine = r.e end
        end
    end
    return counts, total, mine
end

function N:ReadCount(week)
    local d = self:DB()
    local n = 0
    for _ in pairs(d and d.reads[week or weekKey()] or {}) do n = n + 1 end
    return n
end

function N:Issues()
    local d, out = self:DB(), {}
    if not d then return out end
    for _, iss in pairs(d.issues) do out[#out + 1] = iss end
    table.sort(out, function(a, b) return (tonumber(a.week) or 0) > (tonumber(b.week) or 0) end)
    return out
end

-- What OutlawOS already knows about the week: the auto Gazette's lines, each a story starter with a beat.
function N:Starters()
    local E = GuildOS.EKO
    local out = {}
    if not (E and E.GazetteGenerated) then return out end
    local ok, text = pcall(E.GazetteGenerated, E)
    if not ok or type(text) ~= "string" then return out end
    for line in text:gmatch("[^\n]+") do
        local head, rest = line:match("^%s*%*%*(.-)%*%*%s*(.*)$")
        if head and rest and rest ~= "" then
            head = head:gsub(":%s*$", "")
            local h = head:lower()
            local beat = (h:find("raid") and "raid") or ((h:find("bount") or h:find("dungeon") or h:find("location")) and "dng")
                or ((h:find("outlaw") or h:find("level") or h:find("color") or h:find("mentor") or h:find("ledger")) and "new")
                or ((h:find("raffle") or h:find("bank") or h:find("gold")) and "econ") or "world"
            out[#out + 1] = { head = head, text = rest, beat = beat }
        end
    end
    return out
end

----------------------------------------------------------------------
-- Writing and sending
----------------------------------------------------------------------
local function publish(act, data, priority)
    if GuildOS.SyncService and GuildOS.SyncService.Publish then
        GuildOS.SyncService:Publish("news", act, data, { priority = priority or "NORMAL" })
    end
end

N.onChange = {}
local function changed()
    N._notoCache = nil
    for _, fn in pairs(N.onChange) do GuildOS:SafeCall(fn) end
    if N.UpdateBadge then GuildOS:SafeCall(N.UpdateBadge, N) end
end

local function put(tbl, k, rec)
    local cur = tbl[k]
    if cur and (cur.rev or 0) >= (rec.rev or 0) then return false end
    tbl[k] = rec
    local d = N:DB()
    if d and (rec.rev or 0) > d.lastRev then d.lastRev = rec.rev end
    return true
end

local function storyRec(s)
    return { id = s.id, title = clean(s.title, N.TITLE_MAX), beat = N.BEAT_TEXT[s.beat] and s.beat or "world",
        body = clean(s.body, N.BODY_MAX, true), author = short(s.author), st = STATUS_OK[s.st] and s.st or "idea",
        sec = N.SEC_TEXT[s.sec] and s.sec or nil, slot = tonumber(s.slot), note = s.note and clean(s.note, 140) or nil,
        due = tonumber(s.due), tipFrom = s.tipFrom and short(s.tipFrom) or nil, at = tonumber(s.at) or now(), rev = s.rev }
end

local function mayWrite(name, cur, st)
    if N:IsEditor(name) then return true end
    if not N:IsTeam(name) then return false end
    if st == "approved" or st == "published" then return false end
    return not cur or sameName(cur.author, name)
end

-- Saves a story (new, or fields changed). A field set to false is cleared.
function N:SaveStory(s)
    local d = self:DB()
    if not d then return false, "Not ready yet." end
    local n = me()
    local cur = s.id and d.stories[s.id] or nil
    if not mayWrite(n, cur, s.st or (cur and cur.st) or "idea") then return false, "Only the Newsroom team writes stories (the Editor approves them)." end
    local rec = {}
    if cur then for k, v in pairs(cur) do rec[k] = v end end
    for k, v in pairs(s) do if v == false then rec[k] = nil else rec[k] = v end end
    rec.id = rec.id or idFor("s")
    rec.author = rec.author or n
    rec.at = rec.at or now()
    rec.rev = newRev()
    rec = storyRec(rec)
    if rec.title == "" then return false, "A story needs a headline." end
    put(d.stories, rec.id, rec)
    publish("story", rec)
    changed()
    return true, rec
end

function N:SetStatus(id, st, note)
    local d = self:DB()
    if not (d and d.stories[id]) then return false end
    return self:SaveStory({ id = id, st = st, note = note or false })
end

function N:SendTip(text, beat, anon, about)
    local d = self:DB()
    local n = me()
    if not d or n == "" then return false, "Not ready yet." end
    text = clean(text, N.TIP_MAX)
    if text == "" then return false, "Write the tip first." end
    local rec = { id = idFor("t"), from = n, text = text, beat = N.BEAT_TEXT[beat] and beat or nil, anon = anon and true or nil,
        about = about and clean(about, 40) or nil, st = "open", at = now(), rev = newRev() }
    put(d.tips, rec.id, rec)
    publish("tip", rec)
    changed()
    return true
end

function N:SetTip(id, st)
    local d = self:DB()
    local t = d and d.tips[id]
    if not t or not self:IsTeam() then return false end
    local rec = {}
    for k, v in pairs(t) do rec[k] = v end
    rec.st = (st == "used" or st == "dismissed") and st or "open"
    rec.rev = newRev()
    put(d.tips, id, rec)
    publish("tip", rec)
    changed()
    return true
end

function N:React(id, e)
    local d = self:DB()
    if not d or type(id) ~= "string" or not (d.stories[id] or id:find("^auto:") or (d.blocks and d.blocks[id])) then return false end
    local cur = d.reacts[id] and d.reacts[id][key(me())]
    if cur and cur.e == e then e = "none" end   -- a second click takes it back
    local rec = { id = id, who = me(), e = N.REACT_OK[e] and e or "none", rev = newRev() }
    d.reacts[id] = d.reacts[id] or {}
    d.reacts[id][key(me())] = { e = rec.e, rev = rec.rev }
    publish("react", rec, "BULK")
    changed()
    return true
end

function N:MarkRead(week)
    local d = self:DB()
    if not d then return end
    week = week or weekKey()
    if not d.issues[week] then return end
    d.reads[week] = d.reads[week] or {}
    if d.reads[week][key(me())] then return end
    d.reads[week][key(me())] = true
    publish("read", { week = week, rev = newRev() }, "BULK")
    changed()
end

function N:PostAd(kind, text)
    local d = self:DB()
    if not d then return false, "Not ready yet." end
    text = clean(text, N.AD_MAX)
    if text == "" then return false, "Write the ad first." end
    local rec = { id = idFor("a"), from = me(), kind = N.AD_TEXT[kind] and kind or "wts", text = text, at = now(), rev = newRev() }
    put(d.ads, rec.id, rec)
    publish("ad", rec)
    changed()
    return true
end

function N:RemoveAd(id)
    local d = self:DB()
    local a = d and d.ads[id]
    if not a or not (sameName(a.from, me()) or self:IsEditor()) then return false end
    local rec = {}
    for k, v in pairs(a) do rec[k] = v end
    rec.gone = true; rec.rev = newRev()
    put(d.ads, id, rec)
    publish("ad", rec)
    changed()
    return true
end

function N:SetBeats(list)
    local d = self:DB()
    if not d or not self:IsTeam() then return false end
    local rec = { name = me(), beats = tostring(list or ""), rev = newRev() }
    put(d.beats, key(me()), rec)
    publish("beat", rec)
    changed()
    return true
end

-- Interviews: a Reporter asks up to five questions; the one asked answers them.
function N:AskInterview(to, story, questions)
    local d = self:DB()
    if not d or not self:IsTeam() then return false, "Only the Newsroom team can ask." end
    local qs = {}
    for _, q in ipairs(questions or {}) do q = clean(q, 140) if q ~= "" and #qs < N.Q_MAX then qs[#qs + 1] = q end end
    if #qs == 0 or not to or to == "" then return false, "Who, and at least one question." end
    local rec = { id = idFor("i"), to = short(to), by = me(), story = story, qs = table.concat(qs, "\n"), st = "open", at = now(), rev = newRev() }
    put(d.intv, rec.id, rec)
    publish("intv", rec, "ALERT")
    changed()
    if SendChatMessage then pcall(SendChatMessage, "The Gazette would like to interview you! Open the Newsroom tab in OutlawOS to answer (" .. #qs .. " quick question" .. (#qs == 1 and "" or "s") .. ").", "WHISPER", nil, short(to)) end
    return true
end

function N:AnswerInterview(id, answers, decline)
    local d = self:DB()
    local iv = d and d.intv[id]
    if not iv or not sameName(iv.to, me()) then return false end
    local rec = {}
    for k, v in pairs(iv) do rec[k] = v end
    if decline then rec.st = "declined" else
        local a = {}
        for i, x in ipairs(answers or {}) do a[i] = clean(x, 300) end
        rec.ans = table.concat(a, "\n"); rec.st = "answered"
    end
    rec.rev = newRev()
    put(d.intv, id, rec)
    publish("intv", rec, "ALERT")
    changed()
    return true
end

-- Quotes: a Reporter picks a guild chat line; the speaker says yes or no before it is printed.
function N:AskQuote(who, text, story)
    local d = self:DB()
    if not d or not self:IsTeam() then return false end
    local rec = { id = idFor("q"), who = short(who), text = clean(text, 200), story = story, by = me(), st = "ask", at = now(), rev = newRev() }
    put(d.quotes, rec.id, rec)
    publish("quote", rec, "ALERT")
    changed()
    if SendChatMessage then pcall(SendChatMessage, "The Gazette would like to quote you: \"" .. rec.text:sub(1, 120) .. "\". OK? Answer on the Newsroom tab in OutlawOS.", "WHISPER", nil, short(who)) end
    return true
end

function N:AnswerQuote(id, yes)
    local d = self:DB()
    local q = d and d.quotes[id]
    if not q or not sameName(q.who, me()) then return false end
    local rec = {}
    for k, v in pairs(q) do rec[k] = v end
    rec.st = yes and "yes" or "no"; rec.rev = newRev()
    put(d.quotes, id, rec)
    publish("quote", rec, "ALERT")
    changed()
    return true
end

----------------------------------------------------------------------
-- The issue
----------------------------------------------------------------------
local SEC_RANK = { lead = 1, feature = 2, brief = 3 }
function N:IssueStories()
    local list = self:Stories("approved")
    table.sort(list, function(a, b)
        local ra, rb = SEC_RANK[a.sec or "feature"] or 2, SEC_RANK[b.sec or "feature"] or 2
        if ra ~= rb then return ra < rb end
        if (a.slot or 99) ~= (b.slot or 99) then return (a.slot or 99) < (b.slot or 99) end
        return (a.at or 0) < (b.at or 0)
    end)
    return list
end

function N:Move(id, dir)
    local list = self:IssueStories()
    local sec
    for _, s in ipairs(list) do if s.id == id then sec = s.sec or "feature" end end
    local same = {}
    for _, s in ipairs(list) do if (s.sec or "feature") == sec then same[#same + 1] = s end end
    for i, s in ipairs(same) do if s.slot ~= i then self:SaveStory({ id = s.id, slot = i }) end end
    for i, s in ipairs(same) do
        if s.id == id and same[i + dir] then
            self:SaveStory({ id = s.id, slot = i + dir })
            self:SaveStory({ id = same[i + dir].id, slot = i })
            return true
        end
    end
    return true
end

-- The issue as text. forDiscord: Discord's italics, and the ping line officers set.
function N:IssueText(forDiscord)
    local E = GuildOS.EKO
    local ws = E and E.WeekStart and E:WeekStart() or now()
    local out = {}
    local ping = E and E.GetShared and E:GetShared("newsping")
    if forDiscord and type(ping) == "string" and ping ~= "" then out[#out + 1] = ping end
    out[#out + 1] = (forDiscord and ":newspaper: " or "") .. "**The Outlaw Gazette, week of " .. (date("%B %d", ws):gsub(" 0", " ")) .. "**"
    out[#out + 1] = ""
    local lastSec
    for _, s in ipairs(self:IssueStories()) do
        local sec = s.sec or "feature"
        if sec ~= lastSec and sec ~= "lead" then out[#out + 1] = "**" .. (N.SEC_TEXT[sec] or "News"):upper() .. "**" end
        lastSec = sec
        local by = "(" .. (N.BEAT_TEXT[s.beat] or "News") .. ", by " .. tostring(s.author) .. (s.tipFrom and (", tipped by " .. s.tipFrom) or "") .. ")"
        if sec == "brief" then
            out[#out + 1] = "\226\128\162 **" .. s.title .. "** " .. ((s.body ~= "" and (s.body:gsub("\n", " "))) or ""):sub(1, 160)
        else
            out[#out + 1] = "**" .. (sec == "lead" and "LEAD: " or "") .. s.title .. "**  " .. (forDiscord and ("_" .. by .. "_") or by)
            if s.body ~= "" then out[#out + 1] = s.body end
            out[#out + 1] = ""
        end
    end
    -- The live blocks of the issue (Modules/NewsBlocks.lua).
    if N.Blocks then
        local bt = N.Blocks:IssueText(forDiscord)
        if bt ~= "" then out[#out + 1] = bt end
    end
    local win = self:WinnerShort()
    if win then
        out[#out + 1] = ""
        out[#out + 1] = "**SHORT STORY OF THE WEEK**" .. (forDiscord and (" _(theme: " .. (self:ThemeFor(win.week)) .. ")_") or (" (theme: " .. (self:ThemeFor(win.week)) .. ")"))
        out[#out + 1] = "**" .. win.title .. "**, by " .. tostring(win.from)
        out[#out + 1] = win.body
    end
    local ads = self:Ads()
    if #ads > 0 then
        out[#out + 1] = ""
        out[#out + 1] = "**CLASSIFIEDS**"
        for i, a in ipairs(ads) do
            if i > 8 then break end
            out[#out + 1] = "\226\128\162 [" .. (N.AD_TEXT[a.kind] or "AD") .. "] " .. a.text .. " (whisper " .. tostring(a.from) .. ")"
        end
    end
    local starters = self:Starters()
    if #starters > 0 then
        out[#out + 1] = ""
        out[#out + 1] = "**This week in numbers**"
        for _, st in ipairs(starters) do out[#out + 1] = "**" .. st.head .. ":** " .. st.text end
    end
    return table.concat(out, "\n")
end

-- Discord takes 2000 characters a post: the issue in parts, broken at blank lines.
function N:DiscordParts()
    local text = self:IssueText(true)
    local parts, cur = {}, ""
    for block in (text .. "\n\n"):gmatch("(.-)\n\n") do
        if block ~= "" then
            local add = (cur == "" and "" or "\n\n") .. block
            if #cur + #add > N.DISCORD_MAX and cur ~= "" then parts[#parts + 1] = cur; cur = block
            else cur = cur .. add end
            while #cur > N.DISCORD_MAX do parts[#parts + 1] = cur:sub(1, N.DISCORD_MAX); cur = cur:sub(N.DISCORD_MAX + 1) end
        end
    end
    if cur:match("%S") then parts[#parts + 1] = cur end
    return parts
end

function N:CanPublish()
    local E = GuildOS.EKO
    return (E and E.SaveGazette and (not E.CanEditAbout or E:CanEditAbout())) and true or false
end

function N:PublishIssue(auto)
    local E = GuildOS.EKO
    if not self:CanPublish() then
        return false, "Only the Guild Master and Co-Guild Masters can publish to the Gazette. Copy for Discord works for everyone on the team."
    end
    local list = self:IssueStories()
    if #list == 0 then return false, "Approve at least one story first." end
    local d = self:DB()
    local text = self:IssueText(false)
    E:SaveGazette(text)
    local ids, lead = {}, nil
    for _, s in ipairs(list) do
        ids[#ids + 1] = s.id
        if (s.sec or "feature") == "lead" and not lead then lead = s.id end
        self:SaveStory({ id = s.id, st = "published" })
    end
    lead = lead or (list[1] and list[1].id)
    local rec = { week = weekKey(), text = text, at = now(), by = me(), ids = table.concat(ids, ","), lead = lead, rev = newRev() }
    put(d.issues, rec.week, rec)
    publish("issue", rec, "BULK")
    changed()
    if auto then GuildOS:Print("Newsroom: this week's Gazette went out on schedule.") end
    return true
end

-- The schedule (officers): a weekday (0 = Sunday) and an hour, in the publishing client's own time.
function N:Schedule()
    local E = GuildOS.EKO
    local s = E and E.GetShared and E:GetShared("newsschedule")
    return type(s) == "table" and s or nil
end
function N:SetSchedule(dow, hour)
    local E = GuildOS.EKO
    if not (E and E.SetShared and GuildOS:IsOfficer()) then return false, "Officers only." end
    if not dow then return E:SetShared("newsschedule", nil) end
    return E:SetShared("newsschedule", { dow = dow, hour = hour or 21 })
end
function N:NextScheduled()
    local s = self:Schedule()
    if not s then return nil end
    local t = time()
    for i = 0, 7 do
        local dt = date("*t", t + i * 86400)
        if (dt.wday - 1) == s.dow then
            local at = time({ year = dt.year, month = dt.month, day = dt.day, hour = s.hour, min = 0 })
            if at > t - 3600 then return at end
        end
    end
    return nil
end

-- Reporter of the Month: an officer's pick, else the most stories published this month (reactions break ties).
function N:ReporterOfMonth()
    local E = GuildOS.EKO
    local pick = E and E.GetShared and E:GetShared("reportermonth")
    if type(pick) == "table" and pick.month == date("%Y-%m") and pick.name then return pick.name, true end
    local t = date("*t", now())
    local since = time({ year = t.year, month = t.month, day = 1, hour = 0 })
    local score = {}
    for _, s in ipairs(self:Stories("published")) do
        if (s.rev or 0) / 100 >= since and s.author then
            local _, total = self:Reactions(s.id)
            score[s.author] = (score[s.author] or 0) + 100 + total
        end
    end
    local best, bs
    for n, v in pairs(score) do if not bs or v > bs then best, bs = n, v end end
    return best, false
end
function N:PickReporterOfMonth(name)
    local E = GuildOS.EKO
    if not (E and E.SetShared and GuildOS:IsOfficer()) then return false, "Officers only." end
    name = short(name or "")
    return E:SetShared("reportermonth", (name and name ~= "") and { month = date("%Y-%m"), name = name } or nil)
end

function N:StatsOf(name)
    local st = { filed = 0, published = 0, late = 0, reacts = 0 }
    for _, s in ipairs(self:Stories()) do
        if sameName(s.author, name) then
            st.filed = st.filed + 1
            if s.st == "published" then
                st.published = st.published + 1
                local _, tot = self:Reactions(s.id)
                st.reacts = st.reacts + tot
            end
            if s.due and s.due < now() and s.st ~= "published" and s.st ~= "approved" then st.late = st.late + 1 end
        end
    end
    return st
end

----------------------------------------------------------------------
-- Rewards: Notoriety and raffle entries
----------------------------------------------------------------------
-- +3 a published story, +5 more for a lead, +1 for a tip that was printed, +2 for each issue's best-liked story.
-- Kept for 20 seconds: Notoriety asks for every member.
function N:NotorietyPoints(name)
    local d = self:DB()
    if not d or (next(d.stories) == nil and next(d.shorts) == nil) then return 0 end
    local t = GetTime and GetTime() or 0
    if not self._notoCache or t - (self._notoAt or 0) > 20 then
        local c = {}
        local function add(n, v) if n then local k = key(n); c[k] = (c[k] or 0) + v end end
        for _, s in pairs(d.stories) do
            if s.st == "published" then
                add(s.author, 3)
                if s.tipFrom then add(s.tipFrom, 1) end
            end
        end
        for _, sh in pairs(d.shorts) do if sh.st == "chosen" then add(sh.from, 3) end end
        for _, iss in pairs(d.issues) do
            local best, bestN
            for id in tostring(iss.ids or ""):gmatch("[^,]+") do
                local s = d.stories[id]
                if s and id == iss.lead then add(s.author, 5) end
                local _, tot = self:Reactions(id)
                if s and tot > 0 and (not bestN or tot > bestN) then best, bestN = s, tot end
            end
            if best then add(best.author, 2) end
        end
        self._notoCache, self._notoAt = c, t
    end
    local v = self._notoCache[key(name)]
    if v then return v end
    for k, x in pairs(self._notoCache) do if sameName(k, name) then return x end end
    return 0
end

-- Raffle: one entry for each story published this week, to its author.
function N:WeekEntries(weekStart)
    local d = self:DB()
    local out = {}
    if not d then return out end
    for _, s in pairs(d.stories) do
        if s.st == "published" and s.author and (s.rev or 0) / 100 >= (weekStart or 0) then out[s.author] = (out[s.author] or 0) + 1 end
    end
    for _, sh in pairs(d.shorts) do
        if sh.st == "chosen" and sh.from and (tonumber(sh.week) or 0) >= (weekStart or 0) then out[sh.from] = (out[sh.from] or 0) + 1 end
    end
    return out
end

----------------------------------------------------------------------
-- Short Story of the Week: a theme each week, any member may enter, the Editor picks one
----------------------------------------------------------------------
N.SHORT_MAX, N.SHORT_TITLE = 900, 60
N.SUGGESTED_THEMES = {
    "The night the bank ran out of space", "A wipe nobody will ever forget", "The tavern at the end of the road", "Lost in the Barrens",
    "The last dungeon run of a legend", "A letter from an old guildmate", "The crafter's secret", "Trouble on the road to Stormwind",
    "The bounty that got away", "A very long ride on the boat", "The mount that wasn't", "Ten minutes before the raid",
    "A rogue's confession", "The guild bank mystery", "Rainy day in Ironforge", "When the tank went AFK",
    "Oaths, bonds and a bad idea", "The first level, the first friend", "Something fishy at the docks", "The Outlaw who rode back",
}
-- A line under each suggested theme, to get a story going.
N.THEME_BLURBS = {
    ["The night the bank ran out of space"] = "Bags full, tabs full, and one more stack of linen in the mail. What happened next?",
    ["A wipe nobody will ever forget"] = "The pull, the panic, the silence on voice. Tell us the wipe the guild still laughs about.",
    ["The tavern at the end of the road"] = "A warm hearth, a strange patron and a tale told over one too many ales.",
    ["Lost in the Barrens"] = "No map, no mount and a long walk to the Crossroads. How did you find your way?",
    ["The last dungeon run of a legend"] = "One final run before the legend hangs up their boots. Make it a good one.",
    ["A letter from an old guildmate"] = "A letter in the mailbox from someone long gone. What does it say?",
    ["The crafter's secret"] = "Every great crafter hides a trick, a recipe or a reason. Tell us theirs.",
    ["Trouble on the road to Stormwind"] = "The road was quiet until it wasn't. Bandits, gnolls or worse?",
    ["The bounty that got away"] = "The target, the chase and the one that slipped through your fingers.",
    ["A very long ride on the boat"] = "Nowhere to go and nothing to do but talk. Who did you meet on the crossing?",
    ["The mount that wasn't"] = "A tale of the mount you never expected, the ride that never was, or the journey that went sideways.",
    ["Ten minutes before the raid"] = "Repairs, flasks, a missing tank and a raid leader on the edge. Tell us the ten minutes before the pull.",
    ["A rogue's confession"] = "Every rogue has something to get off their chest. What did yours take?",
    ["The guild bank mystery"] = "Something went missing from the bank, or something showed up that nobody put there.",
    ["Rainy day in Ironforge"] = "The forges roar, the rain never reaches you, and somebody has a story to tell.",
    ["When the tank went AFK"] = "The tank stepped away. The pull did not wait. What happened next?",
    ["Oaths, bonds and a bad idea"] = "A promise made, a friend in need and a plan that could only go wrong.",
    ["The first level, the first friend"] = "Back where it all began: the first steps, the first fight and the first friend.",
    ["Something fishy at the docks"] = "A strange catch, a stranger fisherman and a dock that hides more than fish.",
    ["The Outlaw who rode back"] = "They left the guild long ago. Then one day, they rode back in.",
}
function N:ThemeBlurb(theme)
    return N.THEME_BLURBS[tostring(theme or "")] or "Write a short tale on this week's theme. Keep it short, keep it fun, and let your imagination ride."
end
function N:ThemeFor(week)
    local d = self:DB()
    week = tostring(week or weekKey())
    local t = d and d.themes[week]
    if t and t.text and t.text ~= "" then return t.text, true, t end
    local n = math.floor((tonumber(week) or 0) / 604800)
    return N.SUGGESTED_THEMES[(n % #N.SUGGESTED_THEMES) + 1], false
end
function N:SetTheme(text)
    local d = self:DB()
    if not d or not self:IsEditor() then return false, "Editors and officers only." end
    text = clean(text, 80)
    local week = weekKey()
    local rec = { week = week, text = text, by = me(), rev = newRev() }
    put(d.themes, week, rec)
    publish("theme", rec)
    changed()
    return true
end
function N:Shorts(week)
    local d, out = self:DB(), {}
    if not d then return out end
    week = tostring(week or weekKey())
    for _, r in pairs(d.shorts) do if r.week == week then out[#out + 1] = r end end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end
function N:MyShort(week)
    for _, r in ipairs(self:Shorts(week)) do if sameName(r.from, me()) then return r end end
end
function N:WinnerShort(week)
    for _, r in ipairs(self:Shorts(week)) do if r.st == "chosen" then return r end end
end
local SHORT_ST = { entry = true, chosen = true, declined = true }
local function shortRec(r)
    return { id = r.id, week = tostring(r.week), from = short(r.from), title = clean(r.title, N.SHORT_TITLE),
        body = clean(r.body, N.SHORT_MAX, true), st = SHORT_ST[r.st] and r.st or "entry", by = r.by and short(r.by) or nil,
        note = r.note and clean(r.note, 140) or nil, at = tonumber(r.at) or now(), rev = r.rev }
end
function N:SubmitShort(title, body)
    local d = self:DB()
    if not d or me() == "" then return false, "Not ready yet." end
    title, body = clean(title, N.SHORT_TITLE), clean(body, N.SHORT_MAX, true)
    if title == "" then return false, "Give your story a title." end
    if #body < 40 then return false, "Write a little more: at least a few sentences." end
    local cur = self:MyShort()
    if cur and cur.st ~= "entry" then return false, "Your entry this week is already " .. (cur.st == "chosen" and "the winner!" or "reviewed.") end
    local rec = shortRec({ id = cur and cur.id or idFor("s"), week = weekKey(), from = me(), title = title, body = body, st = "entry", at = now(), rev = newRev() })
    put(d.shorts, rec.id, rec)
    publish("short", rec)
    changed()
    return true, cur and "updated" or "sent"
end
function N:ReviewShort(id, st, note)
    local d = self:DB()
    local r = d and d.shorts[id]
    if not r or not self:IsEditor() then return false end
    if st == "chosen" then   -- one winner a week: the earlier one goes back to the pile
        for _, o in ipairs(self:Shorts(r.week)) do
            if o.id ~= id and o.st == "chosen" then
                local back = shortRec(o); back.st, back.by, back.rev = "entry", me(), newRev()
                put(d.shorts, o.id, back); publish("short", back)
            end
        end
    end
    local rec = shortRec(r)
    rec.st, rec.by, rec.rev, rec.note = (SHORT_ST[st] and st or "entry"), me(), newRev(), note
    put(d.shorts, id, rec)
    publish("short", rec)
    changed()
    return true
end

----------------------------------------------------------------------
-- Applications (to join the team): read only by the Editor and the Guild Master
----------------------------------------------------------------------
N.APP_MAX = 200
function N:IsGM()
    if GuildOS.Founding and GuildOS.Founding.IsGM then return GuildOS.Founding:IsGM() and true or false end
    return false
end
function N:CanReviewApps(name)
    if name and not sameName(name, me()) then return self:RoleOf(name) == "Editor" or isOfficerName(name) end
    return self:RoleOf(me()) == "Editor" or self:IsGM()
end
function N:Applications(st)
    local d, out = self:DB(), {}
    if not d then return out end
    for _, a in pairs(d.apps) do if not st or a.st == st then out[#out + 1] = a end end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end
function N:MyApplication()
    local best
    for _, a in ipairs(self:Applications()) do if sameName(a.from, me()) and (not best or (a.at or 0) > (best.at or 0)) then best = a end end
    return best
end
N.APP_WAIT_DAYS = 7    -- a declined applicant may apply again after this many days
N.TRIAL_DAYS    = 14   -- a new Gazette teammate starts with a trial this long
N.APP_NOTE_MAX  = 120  -- the Editor's note on a decline, and the writing-sample link
local APP_ST = { open = true, accepted = true, declined = true, recommended = true, withdrawn = true }
local function appRec(a)
    local beats = {}
    for k in tostring(a.beats or ""):gmatch("[^,]+") do if N.BEAT_TEXT[k] then beats[#beats + 1] = k end end
    return { id = a.id, from = short(a.from), beats = table.concat(beats, ","), role = (N.ROLE_OK and N.ROLE_OK[a.role]) and a.role or (a.role == "Editor" and "Editor" or "Reporter"),
        text = clean(a.text, N.APP_MAX), st = APP_ST[a.st] and a.st or "open", by = a.by and short(a.by) or nil,
        at = tonumber(a.at) or now(), rev = a.rev,
        note = a.note and clean(a.note, N.APP_NOTE_MAX) or nil, link = a.link and clean(a.link, N.APP_NOTE_MAX) or nil,
        dat = tonumber(a.dat) or nil }
end
-- Days until a declined applicant may apply again (0 when free to apply).
function N:ApplyWaitDays()
    local cur = self:MyApplication()
    if not (cur and cur.st == "declined") then return 0 end
    local left = (cur.dat or cur.at or 0) + N.APP_WAIT_DAYS * 86400 - now()
    return left > 0 and math.ceil(left / 86400) or 0
end
-- Pull back an application that has not been answered yet.
function N:WithdrawApp()
    local d = self:DB()
    local cur = self:MyApplication()
    if not (d and cur and cur.st == "open") then return false, "There is nothing to withdraw." end
    local rec = appRec(cur)
    rec.st, rec.rev = "withdrawn", newRev()
    put(d.apps, rec.id, rec)
    publish("app", rec)
    changed()
    return true
end
function N:Apply(role, beats, text, link)
    local d = self:DB()
    if not d or me() == "" then return false, "Not ready yet." end
    if self:IsTeam() then return false, "You are already on the team." end
    local cur = self:MyApplication()
    if cur and (cur.st == "open" or cur.st == "recommended") then return false, "Your application is already in." end
    local wait = self:ApplyWaitDays()
    if wait > 0 then return false, "You can apply again in " .. wait .. " day" .. (wait == 1 and "" or "s") .. "." end
    text = clean(text, N.APP_MAX)
    if text == "" then return false, "Tell us a little about why you'd be good at it." end
    local rec = appRec({ id = idFor("a"), from = me(), beats = beats, role = role, text = text, link = (link and link ~= "") and link or nil, st = "open", at = now(), rev = newRev() })
    put(d.apps, rec.id, rec)
    publish("app", rec)
    changed()
    return true
end
function N:DecideApp(id, st, note)
    local d = self:DB()
    local a = d and d.apps[id]
    if not a or not self:CanReviewApps() then return false end
    local why
    if st == "accepted" then
        if GuildOS:IsOfficer() then
            local ok, w = self:SetRole(a.from, a.role)
            if not ok then return false, w end
        else
            st = "recommended"   -- only an officer can hand out the Press Pass
        end
    end
    local rec = appRec(a)
    rec.st, rec.by, rec.rev = st, me(), newRev()
    rec.dat = now()
    rec.note = (note and note ~= "") and clean(note, N.APP_NOTE_MAX) or nil
    put(d.apps, id, rec)
    publish("app", rec)
    changed()
    return true, st
end

-- Tells the applicant how their application went, once per answer (live when it arrives, or at login if they were away).
function N:TellAppNews(r)
    local d = self:DB()
    if not (d and r and (r.st == "accepted" or r.st == "declined" or r.st == "recommended")) then return end
    d.appSeen = d.appSeen or {}
    if d.appSeen[r.id] == r.st then return end
    d.appSeen[r.id] = r.st
    if r.st == "declined" then
        GuildOS:Print("Newsroom: your Gazette application wasn't accepted this time. Thanks for offering!" .. ((r.note and r.note ~= "") and (" Note from the Editor: " .. r.note:gsub("[%.!]$", "") .. ".") or "") ..
            " You can apply again in " .. N.APP_WAIT_DAYS .. " days.")
    elseif r.st == "recommended" then
        GuildOS:Print("Newsroom: the Editor recommended you for the Gazette team. An officer will add you shortly.")
    else
        GuildOS:Print("Newsroom: your Gazette application was accepted! Welcome to the team. Open the Gazette tab > Story Desk to pitch your first story. You start with a " .. N.TRIAL_DAYS .. "-day trial.")
    end
end
-- At login, after the sync: an answer they missed, and for the Editor and Guild Master the applications waiting.
function N:CheckAppNews()
    local mine = self:MyApplication()
    if mine then self:TellAppNews(mine) end
    if self:CanReviewApps() then
        local n = #self:Applications("open")
        if n > 0 then GuildOS:Print("Newsroom: " .. n .. " Gazette application" .. (n == 1 and " is" or "s are") .. " waiting (Gazette > Applications).") end
    end
end

----------------------------------------------------------------------
-- Receiving
----------------------------------------------------------------------
local function handle(env, sender)
    local d = N:DB()
    local rec = env and env.data
    if not d or type(rec) ~= "table" or type(rec.rev) ~= "number" then return end
    local s = short(sender)
    if not s or s == me() then return end
    local act, ok = env.act, false
    if act == "story" then
        if type(rec.id) ~= "string" then return end
        if not mayWrite(s, d.stories[rec.id], rec.st) then return end
        ok = put(d.stories, rec.id, storyRec(rec))
        if ok and rec.st == "review" and N:IsEditor(me()) then GuildOS:Print("Newsroom: \"" .. clean(rec.title, 60) .. "\" is waiting for review.") end
        if ok and rec.st == "draft" and rec.note and sameName(rec.author, me()) then GuildOS:Print("Newsroom: the Editor sent \"" .. clean(rec.title, 60) .. "\" back: " .. clean(rec.note, 120)) end
    elseif act == "tip" then
        if type(rec.id) ~= "string" then return end
        local cur = d.tips[rec.id]
        if not cur then
            if not sameName(rec.from, s) then return end
        elseif not N:IsTeam(s) and not sameName(cur.from, s) then return end
        ok = put(d.tips, rec.id, { id = rec.id, from = short(rec.from), text = clean(rec.text, N.TIP_MAX), beat = N.BEAT_TEXT[rec.beat] and rec.beat or nil,
            anon = rec.anon and true or nil, about = rec.about and clean(rec.about, 40) or nil,
            st = (rec.st == "used" or rec.st == "dismissed") and rec.st or "open", at = tonumber(rec.at) or now(), rev = rec.rev })
        if ok and not cur and N:IsTeam(me()) then
            local covers = rec.beat and N:CoverOf(rec.beat) or {}
            local mine = false
            for _, n in ipairs(covers) do if sameName(n, me()) then mine = true end end
            if mine or #covers == 0 then GuildOS:Print("Newsroom: a new tip" .. (rec.beat and (" for " .. N.BEAT_TEXT[rec.beat]) or "") .. ".") end
        end
    elseif act == "react" then
        if type(rec.id) ~= "string" or not sameName(rec.who, s) then return end
        d.reacts[rec.id] = d.reacts[rec.id] or {}
        local cur = d.reacts[rec.id][key(s)]
        if cur and (cur.rev or 0) >= rec.rev then return end
        d.reacts[rec.id][key(s)] = { e = N.REACT_OK[rec.e] and rec.e or "none", rev = rec.rev }
        ok = true
    elseif act == "read" then
        local w = tostring(rec.week or "")
        if w == "" then return end
        d.reads[w] = d.reads[w] or {}
        if not d.reads[w][key(s)] then d.reads[w][key(s)] = true; ok = true end
    elseif act == "issue" then
        if not N:IsEditor(s) then return end
        local w = tostring(rec.week or "")
        if w == "" or type(rec.text) ~= "string" then return end
        local had = d.issues[w]
        ok = put(d.issues, w, { week = w, text = rec.text, at = tonumber(rec.at) or now(), by = short(rec.by), ids = tostring(rec.ids or ""), lead = rec.lead, rev = rec.rev })
        if ok and not had then GuildOS:Print("|cfffacc6bThe Outlaw Gazette is out!|r Read it on the Newsroom tab.") end
    elseif act == "ad" then
        if type(rec.id) ~= "string" then return end
        local cur = d.ads[rec.id]
        if not ((cur and sameName(cur.from, s)) or (not cur and sameName(rec.from, s)) or N:IsEditor(s)) then return end
        ok = put(d.ads, rec.id, { id = rec.id, from = short(rec.from), kind = N.AD_TEXT[rec.kind] and rec.kind or "wts", text = clean(rec.text, N.AD_MAX),
            at = tonumber(rec.at) or now(), gone = rec.gone and true or nil, rev = rec.rev })
    elseif act == "theme" then
        if not N:IsEditor(s) then return end
        local w = tostring(rec.week or "")
        if w == "" then return end
        ok = put(d.themes, w, { week = w, text = clean(rec.text, 80), by = short(rec.by), rev = rec.rev })
    elseif act == "short" then
        if type(rec.id) ~= "string" then return end
        local cur = d.shorts[rec.id]
        if cur then
            if not (N:IsEditor(s) or (sameName(cur.from, s) and rec.st == "entry" and cur.st == "entry")) then return end
        elseif not (sameName(rec.from, s) and rec.st == "entry") then return end
        local r = shortRec(rec)
        if cur then r.from, r.week = cur.from, cur.week end
        ok = put(d.shorts, rec.id, r)
        if ok and not cur and N:IsEditor(me()) then GuildOS:Print("Newsroom: " .. r.from .. " sent a Short Story of the Week entry.") end
        if ok and cur and r.st == "chosen" and sameName(r.from, me()) then GuildOS:Print("|cfffacc6bYour short story won Short Story of the Week!|r") end
    elseif act == "app" then
        if type(rec.id) ~= "string" then return end
        local cur = d.apps[rec.id]
        local r = appRec(rec)
        if cur then
            if sameName(cur.from, s) and cur.st == "open" and r.st == "withdrawn" then
                r = appRec(cur); r.st, r.rev = "withdrawn", rec.rev   -- the applicant can only pull their own application back
            elseif not N:CanReviewApps(s) then return end
        elseif not sameName(rec.from, s) then return end
        if not cur then r.st, r.by, r.note, r.dat = "open", nil, nil, nil end
        ok = put(d.apps, rec.id, r)
        if ok and cur and r.st == "withdrawn" and N:CanReviewApps(me()) and not sameName(r.from, me()) then GuildOS:Print("Newsroom: " .. r.from .. " withdrew their application.") end
        if ok and not cur and N:CanReviewApps(me()) then GuildOS:Print("Newsroom: " .. r.from .. " applied to join the Gazette team.") end
        if ok and cur and sameName(r.from, me()) then N:TellAppNews(r) end
    elseif act == "beat" then
        if not sameName(rec.name, s) then return end
        ok = put(d.beats, key(s), { name = s, beats = tostring(rec.beats or ""):sub(1, 60), rev = rec.rev })
    elseif act == "intv" then
        if type(rec.id) ~= "string" then return end
        local cur = d.intv[rec.id]
        if not cur then
            if not (sameName(rec.by, s) and N:IsTeam(s)) then return end
        elseif not (sameName(cur.to, s) or sameName(cur.by, s)) then return end
        ok = put(d.intv, rec.id, { id = rec.id, to = short(rec.to), by = short(rec.by), story = rec.story, qs = clean(rec.qs, 800, true),
            ans = rec.ans and clean(rec.ans, 1600, true) or nil, st = rec.st, at = tonumber(rec.at) or now(), rev = rec.rev })
        if ok and not cur and sameName(rec.to, me()) then GuildOS:Print("Newsroom: " .. tostring(short(rec.by)) .. " would like to interview you for the Gazette. Answer on the Newsroom tab.") end
        if ok and rec.st == "answered" and sameName(rec.by, me()) then GuildOS:Print("Newsroom: " .. tostring(short(rec.to)) .. " answered your interview.") end
    elseif act == "quote" then
        if type(rec.id) ~= "string" then return end
        local cur = d.quotes[rec.id]
        if not cur then
            if not (sameName(rec.by, s) and N:IsTeam(s)) then return end
        elseif not (sameName(cur.who, s) or sameName(cur.by, s)) then return end
        ok = put(d.quotes, rec.id, { id = rec.id, who = short(rec.who), text = clean(rec.text, 200), story = rec.story, by = short(rec.by),
            st = rec.st, at = tonumber(rec.at) or now(), rev = rec.rev })
        if ok and not cur and sameName(rec.who, me()) then GuildOS:Print("Newsroom: the Gazette would like to quote you. Say yes or no on the Newsroom tab.") end
    end
    if ok then changed() end
end
N._handle = handle

local lastSnap, askedAt = 0, {}
local function snapshotSince(d, since)
    local out, n = {}, 0
    local function take(kind, tbl, max)
        for _, r in pairs(tbl) do if type(r) == "table" and (r.rev or 0) > since and n < max then n = n + 1; out[#out + 1] = { kind, r } end end
    end
    take("story", d.stories, 80); take("tip", d.tips, 120); take("ad", d.ads, 140); take("intv", d.intv, 160)
    take("quote", d.quotes, 180); take("beat", d.beats, 190); take("issue", d.issues, 196); take("app", d.apps, 199); take("theme", d.themes, 200); take("short", d.shorts, 204)
    return out
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.news = true
    GuildOS.SyncService:On("news", function(env, sender)
        if env and env.act == "ask" then
            local d = N:DB()
            local who = short(sender)
            if not d or not who or who == me() then return end
            local since = tonumber(env.data and env.data.since) or 0
            local t = GetTime and GetTime() or 0
            if askedAt[who] and t - askedAt[who] < 60 then return end
            askedAt[who] = t
            C_Timer.After(1 + math.random() * 8, function()
                GuildOS:SafeCall(function()
                    if (GetTime and GetTime() or 0) - lastSnap < 12 then return end
                    local list = snapshotSince(d, since)
                    if #list > 0 then publish("snap", { list = list }, "BULK") end
                end)
            end)
            return
        end
        if env and env.act == "snap" then
            lastSnap = GetTime and GetTime() or 0
            local list = env.data and env.data.list
            if type(list) ~= "table" then return end
            -- Each record checked as if its writer had sent it.
            for _, e in ipairs(list) do
                if type(e) == "table" and type(e[2]) == "table" then
                    local r, kind = e[2], e[1]
                    local who = (kind == "story" and r.author) or (kind == "tip" and r.from) or (kind == "ad" and r.from)
                        or (kind == "app" and (r.st == "open" and r.from or r.by)) or (kind == "theme" and r.by) or (kind == "short" and (r.st == "entry" and r.from or r.by)) or (kind == "beat" and r.name) or (kind == "issue" and r.by)
                        or (kind == "intv" and (r.st == "open" and r.by or r.to)) or (kind == "quote" and (r.st == "ask" and r.by or r.who)) or sender
                    handle({ act = kind, data = r }, who)
                end
            end
            return
        end
        handle(env, sender)
    end)

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent", function()
        C_Timer.After(50, function()
            GuildOS:SafeCall(function()
                if not (IsInGuild and IsInGuild()) then return end
                local d = N:DB()
                if d then publish("ask", { since = d.lastRev or 0 }, "NORMAL") end
                if N:IsEditor(me()) then
                    local n = #N:Stories("review")
                    if n > 0 then GuildOS:Print("Newsroom: " .. n .. " stor" .. (n == 1 and "y" or "ies") .. " waiting for review.") end
                end
                -- Deadlines: a Reporter hears about stories due or late.
                for _, s in ipairs(N:Stories()) do
                    if s.due and sameName(s.author, me()) and (s.st == "idea" or s.st == "draft") and s.due - now() < 86400 then
                        GuildOS:Print("Newsroom: \"" .. s.title .. "\" is " .. (s.due < now() and "late" or "due within a day") .. ".")
                    end
                end
                N:UpdateBadge()
            end)
        end)
        C_Timer.After(80, function()   -- after the catch-up has had time to arrive
            GuildOS:SafeCall(function()
                if not (IsInGuild and IsInGuild()) then return end
                N:CheckAppNews(); N:UpdateBadge()
            end)
        end)
        -- The schedule: checked each minute on a client that may publish.
        C_Timer.NewTicker(60, function()
            GuildOS:SafeCall(function()
                if not N:CanPublish() then return end
                local at = N:NextScheduled()
                local d = N:DB()
                if not (at and d) then return end
                if time() >= at and time() - at < 3600 and not d.issues[weekKey()] and #N:IssueStories() > 0 then N:PublishIssue(true) end
            end)
        end)
    end)
end

-- The tab's mark: "NEW" while this week's issue is unread, or what waits for this member.
function N:UpdateBadge()
    local win = _G.GuildOSWindow
    if not (win and win.tabs) then return end
    local tab
    for _, t in ipairs(win.tabs) do if t.key == "newsroom" then tab = t end end
    if not tab then return end
    if not tab.newsBadge then
        local b = tab:CreateFontString(nil, "OVERLAY")
        if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() then GuildOS.Art.RefFont(b, 10) else GuildOS:ApplyFont(b, 9) end
        b:SetTextColor(1, 1, 1)
        b:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -4, 6)
        local bg = tab:CreateTexture(nil, "OVERLAY", nil, -1)
        bg:SetColorTexture(0.75, 0.18, 0.12, 0.95)
        bg:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 1); bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -1)
        tab.newsBadge, tab.newsBadgeBg = b, bg
    end
    local d = self:DB()
    local text
    local week = weekKey()
    if self:CanReviewApps() and #self:Applications("open") > 0 then text = tostring(#self:Applications("open")) end   -- waiting applications come first
    if not text and d and d.issues[week] and not (d.reads[week] and d.reads[week][key(me())]) then text = "NEW" end
    if not text and self:IsEditor() then
        local n = 0
        for _, r in ipairs(self:Shorts()) do if r.st == "entry" then n = n + 1 end end
        if n > 0 and not self:WinnerShort() then text = tostring(n) end
    end
    if not text and self:IsTeam() then
        local n = #self:Tips("open") + (self:IsEditor() and #self:Stories("review") or 0)
        if n > 0 then text = tostring(n) end
    end
    if not text and d then
        local waiting = 0
        for _, iv in pairs(d.intv) do if iv.st == "open" and sameName(iv.to, me()) then waiting = waiting + 1 end end
        for _, q in pairs(d.quotes) do if q.st == "ask" and sameName(q.who, me()) then waiting = waiting + 1 end end
        if waiting > 0 then text = tostring(waiting) end
    end
    tab.newsBadge:SetText(text or "")
    tab.newsBadge:SetShown(text ~= nil); tab.newsBadgeBg:SetShown(text ~= nil)
end

-- From elsewhere (the Ledger's right-click): open the Tip Line about someone.
function N:TipAbout(name)
    if GuildOS.UI and GuildOS.UI.OpenWindow then GuildOS.UI:OpenWindow("newsroom") end
    N._pendingTip = short(name)
    if N._ui then
        N._ui.tab = "tips"; N._ui.about = short(name)
        N._ui.drafts = N._ui.drafts or {}
        N._ui.drafts.tip = short(name) .. ": "
        if N._refresh then GuildOS:SafeCall(N._refresh) end
    end
end
