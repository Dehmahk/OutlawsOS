----------------------------------------------------------------------
-- OutlawOS - The Outlaw Gazette's live issue: section blocks
--
-- Each issue (one per week) is a stack of blocks the Editor lays out live: every block has a kind, a title, a
-- body, an author, a width (full, or the left or right column), a place in the order and a state:
--   draft      the team sees it; readers do not
--   sched      goes live by itself at a server time (worked out on every client from the same stored time)
--   live       on the front page for everyone
--   hidden     taken off the page, kept
-- Every change syncs to the guild under a revision, so readers see edits as they happen; a login catches up.
--
-- Who writes what. Each Gazette role owns some kinds of block (B.OWNS). A member with the role makes a block
-- of a kind they own as a draft and sends it for approval; on a block already out they only propose an edit,
-- held in the block as `pend`. The Editor(s) and the Guild Master (officers keep Editor rights) approve: a
-- draft goes live or is scheduled, a proposed edit goes in. They edit anything directly, and every edit to a
-- block that is out keeps the last five versions to roll back to.
--
-- Kinds that fill themselves: the Scoreboard (this week's clears, runners, levels and Bounty Hunter), the
-- Spotlight (a member's card from the roster and their keepsakes), the Poll (one of the guild's polls, voted
-- on in the paper), Classifieds (ads and Marketplace offers the Editor picks), Letters (tips sent as letters,
-- with the Editor's replies) and the Alliance dispatch (the envoy's words and the alliance board).
-- The Puzzle keeps only a hash of its answer; guesses are checked against it, and the first three right win.
----------------------------------------------------------------------
local N = GuildOS.Newsroom
if not N then return end
local B = {}
N.Blocks = B

B.TITLE_MAX = 90
B.BODY_MAX  = 1600
B.HIST_MAX  = 5
B.GUESS_MAX = 3      -- guesses a member gets at one puzzle
B.WINNERS   = 3

-- The Gazette's roles. Editor and Reporter came first; the rest own a kind of block each.
N.ROLES = {
    { key = "Editor", text = "Editor", desc = "Approves everything, lays out the issue and edits any block." },
    { key = "Reporter", text = "Reporter", desc = "Writes stories, raid recaps, guild news, highlights, event reminders and spotlights." },
    { key = "Columnist", text = "Columnist", desc = "Writes a column of their own that runs every issue." },
    { key = "War Correspondent", text = "War Correspondent", desc = "Covers raids: Raid Recaps, the Bounty Roundup and the Scoreboard." },
    { key = "Puzzle Master", text = "Puzzle Master", desc = "Sets the Puzzle Corner and its prize." },
    { key = "Lore Keeper", text = "Lore Keeper", desc = "Retells real guild moments as Outlaw legend, and runs the Joke of the Week." },
}
N.ROLE_OK = {}
for _, r in ipairs(N.ROLES) do N.ROLE_OK[r.key] = true end

-- The kinds of block.
B.KINDS = {
    { key = "story",     text = "Story",               desc = "A headline and a story." },
    { key = "column",    text = "Column",              desc = "A Columnist's recurring column, with its name and portrait." },
    { key = "breaking",  text = "Breaking News",       desc = "A red banner across the Newsroom and the Now tab." },
    { key = "scoreboard", text = "Raid & Bounty Scoreboard", desc = "Fills itself in: clears, top runners, levels, the Bounty Hunter." },
    { key = "spotlight", text = "Member Spotlight",    desc = "A member's card and a short interview." },
    { key = "poll",      text = "Poll",                desc = "One of the guild's polls, voted on right in the paper." },
    { key = "puzzle",    text = "Puzzle Corner",       desc = "A riddle or a puzzle; the first three right answers win." },
    { key = "classifieds", text = "Classifieds Pull-out", desc = "The best ads and Marketplace offers, picked by hand." },
    { key = "letters",   text = "Letters to the Editor", desc = "Letters sent through the Tip Line, with the Editor's replies." },
    { key = "lore",      text = "Lore Corner",           desc = "A guild moment retold as Outlaw legend." },
    { key = "alliance",  text = "Alliance Dispatch",   desc = "News from the Free Kingdoms Pact." },
    { key = "brief",     text = "Brief",               desc = "A short item." },
    -- Kinds with their own form (the words are kept as plain text, so an older copy of the addon shows them as a story)
    { key = "recap",     text = "Raid Recap",          desc = "A raid's title, date, summary and key highlights." },
    { key = "bounty",    text = "Bounty Roundup",      desc = "The bounties completed and claimed this week, with their gold." },
    { key = "news",      text = "Guild News",          desc = "News from around the guild." },
    { key = "announce",  text = "Announcement",        desc = "Something everyone in the guild should know." },
    { key = "highlights", text = "Highlights",         desc = "The week's best moments, one per line." },
    { key = "event",     text = "Event Reminder",      desc = "An upcoming event: what, when and where." },
    { key = "officer",   text = "Officer Note",        desc = "A note from the officers to the guild." },
    { key = "joke",      text = "Joke of the Week",    desc = "A setup and a punchline. Keep it friendly." },
    { key = "screenshot", text = "Screenshot of the Week", desc = "Who took it, where, and a caption. The picture itself goes in Discord." },
}
B.KIND_TEXT = {}
for _, k in ipairs(B.KINDS) do B.KIND_TEXT[k.key] = k.text end

-- The kinds each role owns (the Editor owns them all).
B.OWNS = {
    ["Reporter"] = { story = true, spotlight = true, brief = true, recap = true, news = true, highlights = true, event = true, joke = true, screenshot = true },
    ["Columnist"] = { column = true },
    ["War Correspondent"] = { scoreboard = true, story = true, recap = true, bounty = true },
    ["Puzzle Master"] = { puzzle = true },
    ["Lore Keeper"] = { lore = true, joke = true },
}

B.STATES = { draft = "Draft", sched = "Scheduled", live = "Live", hidden = "Hidden" }
B.WIDTHS = { full = "Full width", wide = "Two-thirds", left = "Half", right = "Half", third = "One third", quarter = "One quarter", side = "Side column" }

-- Issue themes: the masthead's tint and the accent colour of the block titles.
B.THEMES = {
    { key = "classic", text = "Classic", tint = { 1, 1, 1 }, accent = { 0.98, 0.82, 0.48 } },
    { key = "winterveil", text = "Winter Veil", tint = { 0.80, 0.90, 1.00 }, accent = { 0.70, 0.88, 1.00 }, icon = "navicon_veil" },
    { key = "newyear", text = "New Year", tint = { 1.00, 0.92, 0.75 }, accent = { 1.00, 0.85, 0.40 }, icon = "navicon_newyear" },
    { key = "lunar", text = "Lunar New Year", tint = { 1.00, 0.78, 0.70 }, accent = { 1.00, 0.55, 0.40 }, icon = "navicon_lunar" },
    { key = "love", text = "Love Is in the Air", tint = { 1.00, 0.80, 0.86 }, accent = { 1.00, 0.60, 0.72 }, icon = "navicon_love" },
    { key = "egg", text = "Egg Hunt", tint = { 0.90, 1.00, 0.85 }, accent = { 0.72, 0.92, 0.55 }, icon = "navicon_egg" },
    { key = "midsummer", text = "Midsummer", tint = { 1.00, 0.85, 0.65 }, accent = { 1.00, 0.68, 0.30 }, icon = "navicon_ms" },
    { key = "raid", text = "Raid Special", tint = { 1.00, 0.70, 0.66 }, accent = { 0.95, 0.40, 0.35 } },
}
B.THEME_BY = {}
for _, t in ipairs(B.THEMES) do B.THEME_BY[t.key] = t end

-- Ready-made blocks.
B.TEMPLATES = {
    { name = "Raid Recap", kind = "recap", title = "", body = "" },
    { name = "Bounty Roundup", kind = "bounty", title = "This Week on the Bounty Board", body = "" },
    { name = "Guild News", kind = "news", title = "", body = "" },
    { name = "Announcement", kind = "announce", title = "", body = "" },
    { name = "Highlights", kind = "highlights", title = "This Week's Highlights", body = "" },
    { name = "Event Reminder", kind = "event", title = "", body = "" },
    { name = "Officer Note", kind = "officer", title = "", body = "" },
    { name = "Joke of the Week", kind = "joke", title = "Joke of the Week", body = "" },
    { name = "Screenshot of the Week", kind = "screenshot", title = "Screenshot of the Week", body = "" },
    { name = "Member Spotlight", kind = "spotlight", title = "Spotlight: ", body = "Q: How did you find the Outlaws?\nA: \n\nQ: Favourite moment in the guild so far?\nA: \n\nQ: What are you working on next?\nA: " },
    { name = "Raid & Bounty Scoreboard", kind = "scoreboard", title = "The Scoreboard", body = "" },
    { name = "Weekly Column", kind = "column", title = "", body = "" },
    { name = "Breaking News", kind = "breaking", title = "BREAKING: ", body = "" },
    { name = "Puzzle Corner", kind = "puzzle", title = "Puzzle Corner", body = "Riddle me this:\n\n" },
    { name = "Letters to the Editor", kind = "letters", title = "Letters to the Editor", body = "" },
    { name = "Lore Corner", kind = "lore", title = "From the Ledger: ", body = "It is said that..." },
    { name = "Alliance Dispatch", kind = "alliance", title = "Word from the Pact", body = "" },
    { name = "Classifieds Pull-out", kind = "classifieds", title = "Classifieds", body = "" },
    { name = "Poll", kind = "poll", title = "Have Your Say", body = "" },
    { name = "Brief", kind = "brief", title = "", body = "" },
}

----------------------------------------------------------------------
-- Little helpers (the same rules as Modules/Newsroom.lua)
----------------------------------------------------------------------
local function short(n) return N.short and N.short(n) or (type(n) == "string" and (n:match("^([^-]+)") or n)) or nil end
local function sameName(a, b) return N.SameName and N.SameName(a, b) or (short(a) or ""):lower() == (short(b) or ""):lower() end
local function now() return (GetServerTime and GetServerTime()) or time() end
local seq = 0
local function newRev() seq = (seq + 1) % 100; return now() * 100 + seq end
local function me() return short((UnitName and UnitName("player")) or "") or "" end
local function clean(s, max, keepLines)
    s = tostring(s or "")
    s = s:gsub("|", "/")                        -- no escape codes in shared text
    if keepLines then s = s:gsub("\r", ""):gsub("\n\n\n+", "\n\n") else s = s:gsub("[\r\n]+", " ") end
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    if #s > max then s = s:sub(1, max) end
    return s
end
local function idFor(p) return string.format("%s%X%04X", p, now(), math.random(0, 0xFFFF)) end
B.short, B.sameName = short, sameName

-- A hash of a puzzle answer: the same on every client, case, spaces and punctuation ignored.
function B.Norm(s)
    s = " " .. tostring(s or ""):lower():gsub("[^%w%s]", " ") .. " "
    s = s:gsub("^%s+the%s+", " "):gsub("^%s+an%s+", " "):gsub("^%s+a%s+", " ")   -- "a keyboard" is "keyboard"
    return (s:gsub("[^%w]", ""))
end
function B.Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return string.format("%08x", h)
end

function B:DB()
    local d = N:DB()
    if not d then return nil end
    d.blocks = d.blocks or {}   -- [id] = block
    d.guess  = d.guess or {}    -- [block id] = { [name key] = { n, ok, at, rev } }
    d.nbLast = d.nbLast or 0
    d.nbTpl  = d.nbTpl or {}    -- this client's own saved templates: [name] = { kind, title, body }
    return d
end

----------------------------------------------------------------------
-- Who may do what
----------------------------------------------------------------------
function B:IsBoss(name)
    name = name or me()
    return N:IsEditor(name) or (N.IsGM and sameName(name, me()) and N:IsGM()) or false
end
function B:Owns(kind, name)
    name = name or me()
    if self:IsBoss(name) then return true end
    local role = N:RoleOf(name)
    return role ~= nil and B.OWNS[role] ~= nil and B.OWNS[role][kind] == true
end
-- The kinds this member may start a block of.
function B:KindsFor(name)
    local out = {}
    for _, k in ipairs(B.KINDS) do if self:Owns(k.key, name) then out[#out + 1] = k end end
    return out
end
-- May propose an edit to this block.
function B:MayPropose(b, name)
    name = name or me()
    if not b then return false end
    return self:Owns(b.kind, name) and (sameName(b.by, name) or self:IsBoss(name) or b.kind ~= "column")
end
function B:IsCourier(name)
    name = name or me()
    return self:IsBoss(name)
end

----------------------------------------------------------------------
-- Reading
----------------------------------------------------------------------
function B:Get(id) local d = self:DB() return d and d.blocks[id] end

-- A block's state now: a scheduled block whose time has come is live.
function B.State(b)
    if not b then return nil end
    if b.st == "sched" and tonumber(b.at) and now() >= b.at then return "live" end
    return b.st
end

-- The blocks of an issue (this week's when none is named), in their order. `all`: drafts and hidden ones too.
function B:Issue(week, all)
    local d, out = self:DB(), {}
    if not d then return out end
    week = tostring(week or N.WeekKey())
    for _, b in pairs(d.blocks) do
        if b.wk == week and b.kind ~= "meta" and (all or B.State(b) == "live") then out[#out + 1] = b end
    end
    table.sort(out, function(a, b2)
        if (a.ord or 0) ~= (b2.ord or 0) then return (a.ord or 0) < (b2.ord or 0) end
        return (a.at0 or 0) < (b2.at0 or 0)
    end)
    return out
end

-- Live Breaking News of this week, newest first.
function B:Breaking()
    local out = {}
    for _, b in ipairs(self:Issue()) do if b.kind == "breaking" then out[#out + 1] = b end end
    table.sort(out, function(a, b2) return (a.edAt or a.at0 or 0) > (b2.edAt or b2.at0 or 0) end)
    return out
end

-- What waits for the Editor: drafts sent for approval, and proposed edits.
function B:Waiting()
    local out = {}
    local d = self:DB()
    if not d then return out end
    for _, b in pairs(d.blocks) do
        if b.kind ~= "meta" and ((b.st == "draft" and b.rq) or b.pend) then out[#out + 1] = b end
    end
    table.sort(out, function(a, b2) return (a.rqAt or (a.pend and a.pend.at) or 0) < (b2.rqAt or (b2.pend and b2.pend.at) or 0) end)
    return out
end

-- This member's own blocks of an issue, any state.
function B:Mine(week, name)
    local out = {}
    for _, b in ipairs(self:Issue(week, true)) do if sameName(b.by, name or me()) then out[#out + 1] = b end end
    return out
end

-- The issue's theme.
function B:Theme(week)
    local d = self:DB()
    local wk = tostring(week or N.WeekKey())
    local m = d and d.blocks["meta:" .. wk]
    if m and m.theme then return B.THEME_BY[m.theme] or B.THEME_BY.classic end
    -- No theme picked: this week's issue wears the running festival's (Winter Veil in December, and so on).
    if wk == tostring(N.WeekKey()) and GuildOS.Ambience and GuildOS.Ambience.GazetteTheme then
        local ok, key = pcall(GuildOS.Ambience.GazetteTheme, GuildOS.Ambience)
        if ok and key and B.THEME_BY[key] then return B.THEME_BY[key] end
    end
    return B.THEME_BY.classic
end

----------------------------------------------------------------------
-- Records: cleaned the same way coming and going
----------------------------------------------------------------------
local KIND_OK = {}
for _, k in ipairs(B.KINDS) do KIND_OK[k.key] = true end
KIND_OK.meta = true

local function cleanList(t, max)
    if type(t) ~= "table" then return nil end
    local out = {}
    for i = 1, math.min(#t, max) do
        local e = t[i]
        if type(e) == "table" and type(e.id) == "string" then
            out[#out + 1] = { k = (e.k == "mk" or e.k == "tip") and e.k or "ad", id = e.id:sub(1, 40), r = e.r and clean(e.r, 300, true) or nil }
        end
    end
    return #out > 0 and out or nil
end

local function cleanHist(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for i = 1, math.min(#t, B.HIST_MAX) do
        local h = t[i]
        if type(h) == "table" then
            out[#out + 1] = { t = clean(h.t, B.TITLE_MAX), b = clean(h.b, B.BODY_MAX, true), by = short(h.by), at = tonumber(h.at) }
        end
    end
    return #out > 0 and out or nil
end

function B.Rec(b)
    local r = {
        id = tostring(b.id or ""):sub(1, 48), wk = tostring(b.wk or ""):sub(1, 16), kind = KIND_OK[b.kind] and b.kind or "story",
        title = clean(b.title, B.TITLE_MAX), body = clean(b.body, B.BODY_MAX, true), by = short(b.by),
        w = B.WIDTHS[b.w] and b.w or "full", ord = tonumber(b.ord) or 0, st = B.STATES[b.st] and b.st or "draft",
        at = tonumber(b.at), at0 = tonumber(b.at0) or now(), edAt = tonumber(b.edAt), edBy = b.edBy and short(b.edBy) or nil,
        rq = b.rq and true or nil, rqAt = tonumber(b.rqAt),
        cname = b.cname and clean(b.cname, 40) or nil,                 -- a column's name
        x = b.x and clean(b.x, 60) or nil,                             -- spotlight name, poll id
        ans = b.ans and tostring(b.ans):sub(1, 16) or nil,             -- puzzle answer hash
        prize = b.prize and clean(b.prize, 60) or nil,                 -- puzzle prize
        sol = b.sol and clean(b.sol, 120) or nil,                      -- puzzle answer, once revealed
        items = cleanList(b.items, 8),                                 -- classifieds, letters
        theme = B.THEME_BY[b.theme] and b.theme or nil,                -- meta: the issue's theme
        mb = b.mb and short(b.mb) or nil,                              -- the Editor who last changed it
        hist = cleanHist(b.hist), rev = tonumber(b.rev) or 0,
    }
    if type(b.pend) == "table" then
        r.pend = { t = clean(b.pend.t, B.TITLE_MAX), b = clean(b.pend.b, B.BODY_MAX, true), by = short(b.pend.by), at = tonumber(b.pend.at) or now() }
    end
    return r
end

-- The fields only the Editor changes once a block exists, and the ones its author changes while it is a draft.
local LOCKED = { "wk", "kind", "by", "w", "ord", "st", "at", "hist", "edAt", "edBy", "sol", "theme", "mb" }
local WORDS = { "title", "body", "cname", "x", "prize", "items", "ans", "rq", "rqAt" }
local function same(a, b)
    if type(a) == "table" or type(b) == "table" then
        if type(a) ~= "table" or type(b) ~= "table" then return false end
        for k, v in pairs(a) do if not same(v, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    return a == b
end

-- Whether `sender` may turn `cur` (nil: new) into `new`.
function B.Allowed(cur, new, sender)
    if B:IsBoss(sender) then return true end
    if new.kind == "meta" then return false end
    if not cur then
        return B:Owns(new.kind, sender) and sameName(new.by, sender) and new.st == "draft" and not new.pend and not new.hist
    end
    for _, k in ipairs(LOCKED) do if not same(cur[k], new[k]) then return false end end
    -- their own draft: the words, and sending it for approval
    if cur.st == "draft" and sameName(cur.by, sender) and B:Owns(cur.kind, sender) then
        return same(cur.pend, new.pend)
    end
    -- anything else: only a proposed edit of their own, the words left as they are
    if not B:MayPropose(cur, sender) then return false end
    for _, k in ipairs(WORDS) do if not same(cur[k], new[k]) then return false end end
    return new.pend == nil or sameName(new.pend.by, sender)
end

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
local function publish(act, data, priority)
    if GuildOS.SyncService and GuildOS.SyncService.Publish then
        GuildOS.SyncService:Publish("newsblk", act, data, { priority = priority or "NORMAL" })
    end
end
local function changed()
    for _, fn in pairs(N.onChange or {}) do GuildOS:SafeCall(fn) end
    if N.UpdateBadge then GuildOS:SafeCall(N.UpdateBadge, N) end
end
local function put(rec)
    local d = B:DB()
    local cur = d.blocks[rec.id]
    if cur and (cur.rev or 0) >= (rec.rev or 0) then return false end
    d.blocks[rec.id] = rec
    if (rec.rev or 0) > d.nbLast then d.nbLast = rec.rev end
    return true
end

-- Writes a block: `changes` over what it holds now (a field set to false is cleared). Checked the way a
-- guildmate's client checks it, so nothing goes out that would be dropped.
function B:Save(id, changes)
    local d = self:DB()
    if not d then return false, "Not ready yet." end
    local cur = id and d.blocks[id]
    local r = {}
    if cur then for k, v in pairs(cur) do r[k] = v end end
    for k, v in pairs(changes or {}) do if v == false then r[k] = nil else r[k] = v end end
    r.id = r.id or id or idFor("b")
    r.wk = r.wk or N.WeekKey()
    r.by = r.by or me()
    r.at0 = r.at0 or now()
    -- An Editor's change to the words of a block that is out keeps the old version.
    if cur and cur.st ~= "draft" and self:IsBoss() and (changes.title ~= nil or changes.body ~= nil)
        and (r.title ~= cur.title or r.body ~= cur.body) then
        local hist = {}
        hist[1] = { t = cur.title, b = cur.body, by = cur.edBy or cur.by, at = cur.edAt or cur.at0 }
        for i, h in ipairs(cur.hist or {}) do if i < B.HIST_MAX then hist[#hist + 1] = h end end
        r.hist = hist
    end
    if cur and self:IsBoss() and (r.title ~= cur.title or r.body ~= cur.body) then r.edAt, r.edBy = now(), me() end
    if self:IsBoss() then r.mb = me() end
    r.rev = newRev()
    r = B.Rec(r)
    if not B.Allowed(cur and B.Rec(cur), r, me()) then return false, "That needs the Editor." end
    put(r)
    publish("blk", r)
    changed()
    return true, r
end

-- A new block (from a template, or plain). The Editor's go straight in as drafts at the end of the issue.
function B:New(kind, title, body, extra)
    if not self:Owns(kind) then return false, "Your role doesn't write " .. (B.KIND_TEXT[kind] or kind) .. " blocks." end
    local last = 0
    for _, b in ipairs(self:Issue(nil, true)) do if (b.ord or 0) > last then last = b.ord end end
    local c = { kind = kind, title = title or "", body = body or "", st = "draft", ord = last + 10, w = "full" }
    if kind == "column" then
        c.cname = (extra and extra.cname) or (me() .. "'s Column")
    end
    if kind == "breaking" then c.ord = -100 end
    for k, v in pairs(extra or {}) do c[k] = v end
    return self:Save(nil, c)
end

-- The author's draft, to the Editor.
function B:Submit(id)
    local b = self:Get(id)
    if not b then return false end
    return self:Save(id, { rq = true, rqAt = now() })
end

-- A proposed edit to a block (any member whose role covers it). The Editor's own edits go straight in.
function B:Edit(id, title, body, more)
    local b = self:Get(id)
    if not b then return false, "That block is gone." end
    if self:IsBoss() then
        local c = { title = title, body = body }
        for k, v in pairs(more or {}) do c[k] = v end
        return self:Save(id, c)
    end
    if b.st == "draft" and sameName(b.by, me()) then
        local c = { title = title, body = body }
        for k, v in pairs(more or {}) do c[k] = v end
        return self:Save(id, c)
    end
    if not self:MayPropose(b) then return false, "Your role doesn't edit this block." end
    return self:Save(id, { pend = { t = title, b = body, by = me(), at = now() } })
end

-- The Editor's answers.
function B:Approve(id, state, at)
    if not self:IsBoss() then return false, "Only an Editor or the Guild Master approves." end
    local b = self:Get(id)
    if not b then return false end
    local c = {}
    if b.pend then
        c.title, c.body, c.pend = b.pend.t, b.pend.b, false
    end
    if b.st == "draft" then
        c.rq, c.rqAt = false, false
        c.st = state or "live"
        if c.st == "sched" then c.at = tonumber(at) or (now() + 3600) end
    end
    return self:Save(id, c)
end
function B:Reject(id)
    if not self:IsBoss() then return false end
    local b = self:Get(id)
    if not b then return false end
    if b.pend then return self:Save(id, { pend = false }) end
    return self:Save(id, { rq = false, rqAt = false })
end
function B:SetState(id, st, at)
    if not self:IsBoss() then return false, "Only an Editor or the Guild Master changes what is live." end
    local c = { st = st, rq = false, rqAt = false }
    if st == "sched" then c.at = tonumber(at) or (now() + 3600) else c.at = false end
    return self:Save(id, c)
end
function B:SetWidth(id, w)
    if not self:IsBoss() then return false end
    return self:Save(id, { w = w })
end
-- Up (-1) or down (+1) in the issue: swaps places with its neighbour.
function B:Move(id, dir)
    if not self:IsBoss() then return false end
    local b = self:Get(id)
    if not b then return false end
    local list = self:Issue(b.wk, true)
    for i, x in ipairs(list) do
        if x.id == id and list[i + dir] then
            local o = list[i + dir]
            local a1, a2 = x.ord or 0, o.ord or 0
            if a1 == a2 then a2 = a1 + dir end
            self:Save(x.id, { ord = a2 })
            self:Save(o.id, { ord = a1 })
            return true
        end
    end
    return false
end
function B:Rollback(id, i)
    if not self:IsBoss() then return false end
    local b = self:Get(id)
    local h = b and b.hist and b.hist[i]
    if not h then return false end
    return self:Save(id, { title = h.t, body = h.b })
end
function B:Remove(id)
    if not self:IsBoss() then
        local b = self:Get(id)
        if not (b and b.st == "draft" and sameName(b.by, me())) then return false end
    end
    return self:Save(id, { st = "hidden", rq = false, rqAt = false })
end
function B:SetTheme(key, week)
    if not self:IsBoss() then return false end
    week = tostring(week or N.WeekKey())
    return self:Save("meta:" .. week, { kind = "meta", wk = week, theme = key, st = "hidden" })
end

-- A saved template of this client's own.
function B:SaveTemplate(name, b)
    local d = self:DB()
    if not d or not name or name == "" then return false end
    d.nbTpl[name:sub(1, 30)] = { kind = b.kind, title = b.title, body = b.body }
    return true
end
function B:DeleteTemplate(name)
    local d = self:DB()
    if d and name then d.nbTpl[name] = nil end
    return true
end
function B:Templates()
    local out = {}
    for _, t in ipairs(B.TEMPLATES) do out[#out + 1] = t end
    local d = self:DB()
    for name, t in pairs(d and d.nbTpl or {}) do out[#out + 1] = { name = name, kind = t.kind, title = t.title, body = t.body, own = true } end
    return out
end

----------------------------------------------------------------------
-- The Puzzle Corner
----------------------------------------------------------------------
function B:SetAnswer(id, answer)
    local b = self:Get(id)
    if not b or not self:Owns("puzzle") then return false end
    local n = B.Norm(answer)
    if n == "" then return false, "Write the answer." end
    if b.st ~= "draft" and not self:IsBoss() then return false, "The Editor changes a puzzle that is out." end
    return self:Save(id, { ans = B.Hash(n) })
end
function B:Reveal(id, answer)
    if not self:IsBoss() and not (self:Owns("puzzle") and sameName((self:Get(id) or {}).by, me())) then return false end
    local b = self:Get(id)
    if not b then return false end
    if not self:IsBoss() then return false, "Ask the Editor to reveal it." end
    return self:Save(id, { sol = answer })
end
function B:Guesses(id)
    local d = self:DB()
    return d and d.guess[id] or {}
end
function B:MyGuess(id)
    for k, g in pairs(self:Guesses(id)) do if sameName(k, me()) then return g end end
    return nil
end
-- The first three right answers, in order.
function B:Winners(id)
    local out = {}
    for k, g in pairs(self:Guesses(id)) do if g.ok then out[#out + 1] = { name = g.name or k, at = g.at or 0 } end end
    table.sort(out, function(a, b) return a.at < b.at end)
    while #out > B.WINNERS do table.remove(out) end
    return out
end
function B:Guess(id, text)
    local b = self:Get(id)
    if not (b and b.kind == "puzzle" and b.ans and B.State(b) == "live") then return false, "This puzzle isn't open." end
    if b.sol then return false, "The answer is out already." end
    local g = self:MyGuess(id)
    if g and g.ok then return false, "You solved it already!" end
    if g and (g.n or 0) >= B.GUESS_MAX then return false, "That's all " .. B.GUESS_MAX .. " guesses. Better luck next issue!" end
    local h = B.Hash(B.Norm(text))
    local ok = h == b.ans
    local rec = { id = id, name = me(), n = ((g and g.n) or 0) + 1, ok = ok or nil, h = ok and h or nil, at = now(), rev = newRev() }
    local d = self:DB()
    d.guess[id] = d.guess[id] or {}
    d.guess[id][me():lower()] = rec
    publish("guess", rec, "BULK")
    changed()
    return true, ok
end

----------------------------------------------------------------------
-- The automatic kinds
----------------------------------------------------------------------
local function safe(fn, ...) if type(fn) ~= "function" then return nil end local ok, a, b = pcall(fn, ...) if ok then return a, b end end

-- This week in numbers: clears, the top runners, the top levellers, the Bounty Hunter.
function B:ScoreData()
    local E = GuildOS.EKO
    local out = { clears = 0, board = 0, runners = {}, levels = {}, hunter = nil, raids = {} }
    if not E then return out end
    local ws = safe(E.WeekStart, E) or (now() - 7 * 86400)
    for _, r in ipairs(safe(E.Runs, E, ws) or {}) do
        out.clears = out.clears + 1
        if r.onBoard then out.board = out.board + 1 end
    end
    local lv, rn = safe(E.Leaderboards, E)
    for i = 1, math.min(3, #(rn or {})) do out.runners[i] = rn[i] end
    for i = 1, math.min(3, #(lv or {})) do out.levels[i] = lv[i] end
    local h = safe(E.Hunter, E)
    if type(h) == "table" then out.hunter = h end
    local RT = GuildOS.RaidTracker
    if RT and type(RT.GetRaids) == "function" then
        local raids = safe(RT.GetRaids, RT) or {}
        for _, r in ipairs(raids) do
            if (tonumber(r.startTime or r.date or 0) or 0) >= ws and #out.raids < 3 then out.raids[#out.raids + 1] = r end
        end
    end
    return out
end

-- A member's card for the Spotlight.
function B:SpotData(name)
    local E = GuildOS.EKO
    name = short(name)
    if not name or name == "" then return nil end
    local roster = E and safe(E.Roster, E) or {}
    local m = roster[name]
    if not m then for rn, mm in pairs(roster) do if sameName(rn, name) then m, name = mm, rn break end end end
    local out = { name = name, m = m }
    if E and E.JoinedAt then out.joined = safe(E.JoinedAt, E, name) end
    local K = GuildOS.Keepsakes
    if K and K.Owned then
        local own = safe(K.Owned, K, name) or {}
        local n = 0
        for _ in pairs(own) do n = n + 1 end
        out.keepsakes = n
    end
    return out
end

-- The poll a Poll block names.
function B:PollOf(b)
    local P = GuildOS.Polls
    local list = P and P.GetList and safe(P.GetList, P) or nil
    return list and b.x and list[b.x] or nil
end

-- An item a Classifieds or Letters block picked, as a line: an ad, a Marketplace offer, or a tip (a letter).
function B:ItemText(e)
    local d = N:DB()
    if e.k == "ad" then
        local a = d and d.ads[e.id]
        if not a or a.gone then return nil end
        return "[" .. (N.AD_TEXT[a.kind] or "AD") .. "] " .. a.text, a.from
    elseif e.k == "mk" then
        local M = GuildOS.Market
        local g = M and M.G and safe(M.G)
        local o = g and g.offers and g.offers[e.id]
        if not o or (o.st and o.st ~= "open") then return nil end
        local what = (M.Label and safe(M.Label, o)) or o.txt or "?"
        return (o.n and o.n > 1 and (o.n .. "x ") or "") .. tostring(what) .. (o.pr and (" (" .. o.pr .. ")") or ""), o.by
    elseif e.k == "tip" then
        local t = d and d.tips[e.id]
        if not t then return nil end
        return t.text, (t.anon and "A reader" or t.from)
    end
end

-- The alliance board's newest posts, for the dispatch.
function B:AllianceLines(n)
    local out = {}
    local board = GuildOS.db and GuildOS.db.allianceBoard
    if type(board) ~= "table" then return out end
    local list = {}
    for _, p in pairs(board.posts or board) do if type(p) == "table" and type(p.text) == "string" then list[#list + 1] = p end end
    table.sort(list, function(a, b) return (tonumber(a.ts or a.at) or 0) > (tonumber(b.ts or b.at) or 0) end)
    for i = 1, math.min(n or 3, #list) do
        local p = list[i]
        out[#out + 1] = { text = p.text, by = p.author or p.by or p.from, guild = p.guild }
    end
    return out
end

----------------------------------------------------------------------
-- The words as they print. The forms keep their fields as plain lines ("Date: ...", "- a highlight",
-- "- Name / Zone / 25g"); this turns them into bullets and bold labels. `acc`: a colour (hex) for the
-- labels in game; nil for Discord, where the labels go bold.
----------------------------------------------------------------------
B.BODY_TAGS = { "Date", "Duration", "Deaths", "Bosses", "When", "Where", "Taken by", "Punchline", "Key highlights", "Loot highlights", "Bounties this week" }
function B.PrettyBody(body, acc)
    local out = {}
    for line in (tostring(body or "") .. "\n"):gmatch("(.-)\n") do
        local name, zone, gold = line:match("^%- (.-) / (.-) / (.-)$")
        if name then
            local where = zone ~= "" and (" (" .. zone .. ")") or ""
            local g = gold ~= "" and (acc and ("  |cfffacc6b" .. gold .. "|r") or (": " .. gold)) or ""
            line = "\226\128\162 " .. name .. where .. g
        elseif line:match("^%- ") then
            line = "\226\128\162 " .. line:sub(3)
        else
            for _, tag in ipairs(B.BODY_TAGS) do
                local rest = line:match("^" .. tag .. ":(.*)$")
                if rest then
                    line = acc and ("|cff" .. acc .. tag .. ":|r" .. rest) or ("**" .. tag .. ":**" .. rest)
                    break
                end
            end
        end
        out[#out + 1] = line
    end
    return table.concat(out, "\n")
end

----------------------------------------------------------------------
-- The issue as text (Discord), blocks after the stories
----------------------------------------------------------------------
function B:IssueText(forDiscord, week)
    local out = {}
    local function bold(s) return forDiscord and ("**" .. s .. "**") or s end
    for _, b in ipairs(self:Issue(week)) do
        local head = b.title ~= "" and b.title or (B.KIND_TEXT[b.kind] or "")
        if b.kind == "column" then head = (b.cname or "Column") .. (b.title ~= "" and (": " .. b.title) or "") end
        if b.kind == "breaking" then head = (forDiscord and ":rotating_light: " or "") .. head end
        out[#out + 1] = bold(head) .. (b.by and b.kind ~= "breaking" and ((forDiscord and " _(by " or " (by ") .. b.by .. (forDiscord and ")_" or ")")) or "")
        if b.body ~= "" then out[#out + 1] = forDiscord and B.PrettyBody(b.body) or b.body end
        if b.kind == "scoreboard" then
            local s = self:ScoreData()
            out[#out + 1] = string.format("Clears this week: %d (%d on the Bounty Board)", s.clears, s.board)
            local r = {}
            for _, x in ipairs(s.runners) do r[#r + 1] = x.name .. " (" .. x.n .. ")" end
            if #r > 0 then out[#out + 1] = "Top runners: " .. table.concat(r, ", ") end
            if s.hunter and s.hunter.name then out[#out + 1] = "Bounty Hunter: " .. tostring(s.hunter.name) end
        elseif b.kind == "spotlight" then
            local sd = self:SpotData(b.x)
            if sd and sd.m then out[#out + 1] = string.format("%s, level %d %s", sd.name, sd.m.level or 0, sd.m.rank or "") end
        elseif b.kind == "poll" then
            local p = self:PollOf(b)
            if p then out[#out + 1] = (forDiscord and "_Vote in OutlawOS:_ " or "Vote in OutlawOS: ") .. tostring(p.question) end
        elseif b.kind == "puzzle" then
            if b.prize then out[#out + 1] = "Prize: " .. b.prize end
            local w = {}
            for _, x in ipairs(self:Winners(b.id)) do w[#w + 1] = x.name end
            if #w > 0 then out[#out + 1] = "Solved by: " .. table.concat(w, ", ") end
            out[#out + 1] = b.sol and ("Answer: " .. b.sol) or "Answer in OutlawOS: Newsroom > Puzzle Corner."
        elseif b.kind == "classifieds" or b.kind == "letters" then
            for _, e in ipairs(b.items or {}) do
                local line, who = self:ItemText(e)
                if line then
                    out[#out + 1] = "\226\128\162 " .. line .. (who and (" (" .. tostring(who) .. ")") or "")
                    if e.r then out[#out + 1] = (forDiscord and "> " or "  Editor: ") .. e.r end
                end
            end
        elseif b.kind == "alliance" then
            for _, p in ipairs(self:AllianceLines(3)) do out[#out + 1] = "\226\128\162 " .. p.text .. (p.guild and (" (" .. p.guild .. ")") or "") end
        end
        out[#out + 1] = ""
    end
    return table.concat(out, "\n")
end

-- The guild chat line the Editor sends (one message, 255 characters at most).
function B:AnnounceLine()
    local n = #self:Issue()
    local lead
    for _, b in ipairs(self:Issue()) do if (b.kind == "story" or b.kind == "recap" or b.kind == "news" or b.kind == "column" or b.kind == "lore") and b.title ~= "" then lead = b.title break end end
    if not lead then for _, b in ipairs(self:Issue()) do if b.kind ~= "breaking" and b.title ~= "" then lead = b.title break end end end
    local s = "The Outlaw Gazette is out! " .. (lead and ("Lead story: " .. lead .. ". ") or "") .. "Read it in OutlawOS on the Newsroom tab."
    if #s > 255 then s = s:sub(1, 252) .. "..." end
    return s, n
end
function B:Announce()
    if not self:IsCourier() then return false, "Only the Editor announces the issue." end
    if #self:Issue() == 0 then return false, "Nothing is live yet." end
    local line = self:AnnounceLine()
    if SendChatMessage then SendChatMessage(line, "GUILD") end
    local d = self:DB()
    if d then d.lastAnnounce = { wk = tostring(N.WeekKey()), at = now() } end   -- this computer only: the Issue Builder shows it
    return true
end
-- When this computer last announced this week's issue (nil if it has not).
function B:LastAnnounced()
    local d = self:DB()
    local a = d and d.lastAnnounce
    if a and a.wk == tostring(N.WeekKey()) then return a.at end
    return nil
end

----------------------------------------------------------------------
-- Receiving, and catching up at login
----------------------------------------------------------------------
local function handle(env, sender)
    local d = B:DB()
    local rec = env and env.data
    if not d or type(rec) ~= "table" or type(rec.rev) ~= "number" then return end
    local s = short(sender)
    if not s or s == me() then return end
    local ok = false
    if env.act == "blk" then
        if type(rec.id) ~= "string" or rec.id == "" then return end
        local r = B.Rec(rec)
        local cur = d.blocks[r.id]
        if cur and (cur.rev or 0) >= r.rev then return end
        if not B.Allowed(cur and B.Rec(cur), r, s) then return end
        local wasWaiting = cur and ((cur.st == "draft" and cur.rq) or cur.pend)
        ok = put(r)
        if ok and B:IsBoss(me()) and ((r.st == "draft" and r.rq) or r.pend) and not wasWaiting then
            GuildOS:Print("Newsroom: " .. tostring(r.pend and r.pend.by or r.by) .. " sent " .. (r.pend and "an edit to " or "")
                .. "\"" .. (r.title ~= "" and r.title or (B.KIND_TEXT[r.kind] or "a block")) .. "\" for approval.")
        end
        if ok and r.kind == "breaking" and B.State(r) == "live" and not (cur and B.State(cur) == "live") then
            GuildOS:Print("|cffff5544Gazette breaking news:|r " .. (r.title ~= "" and r.title or r.body))
        end
    elseif env.act == "guess" then
        if type(rec.id) ~= "string" or not sameName(rec.name, s) then return end
        local b = d.blocks[rec.id]
        d.guess[rec.id] = d.guess[rec.id] or {}
        local cur = d.guess[rec.id][s:lower()]
        if cur and (cur.rev or 0) >= rec.rev then return end
        -- right only if it matches the stored answer; a time from the future is held to now
        local right = b and b.ans and rec.h == b.ans and true or nil
        d.guess[rec.id][s:lower()] = { id = rec.id, name = s, n = math.min(tonumber(rec.n) or 1, B.GUESS_MAX), ok = right,
            h = right and rec.h or nil, at = math.min(tonumber(rec.at) or now(), now()), rev = rec.rev }
        ok = true
    end
    if ok then changed() end
end
B._handle = handle

local lastSnap, askedAt = 0, {}
if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.newsblk = true
    GuildOS.SyncService:On("newsblk", function(env, sender)
        if env and env.act == "ask" then
            local d = B:DB()
            local who = short(sender)
            if not d or not who or who == me() then return end
            local since = tonumber(env.data and env.data.since) or 0
            local t = GetTime and GetTime() or 0
            if askedAt[who] and t - askedAt[who] < 60 then return end
            askedAt[who] = t
            C_Timer.After(2 + math.random() * 8, function()
                GuildOS:SafeCall(function()
                    if (GetTime and GetTime() or 0) - lastSnap < 12 then return end
                    local list, n = {}, 0
                    for _, b in pairs(d.blocks) do
                        if (b.rev or 0) > since and n < 60 then n = n + 1; list[#list + 1] = { "blk", b } end
                    end
                    for _, set in pairs(d.guess) do
                        for _, g in pairs(set) do
                            if (g.rev or 0) > since and n < 120 then n = n + 1; list[#list + 1] = { "guess", g } end
                        end
                    end
                    if #list > 0 then publish("snap", { list = list }, "BULK") end
                end)
            end)
            return
        end
        if env and env.act == "snap" then
            lastSnap = GetTime and GetTime() or 0
            local list = env.data and env.data.list
            if type(list) ~= "table" then return end
            -- Blocks first, so each guess finds its puzzle. Each record checked as if its writer had sent it:
            -- a block by its last editor (an Editor's change), else its author, else the one proposing.
            table.sort(list, function(a, b) return (a[1] == "blk" and 0 or 1) < (b[1] == "blk" and 0 or 1) end)
            for _, e in ipairs(list) do
                if type(e) == "table" and type(e[2]) == "table" then
                    local r, kind = e[2], e[1]
                    if kind == "blk" then
                        -- the Editor who last changed it, else whoever proposed an edit, else its author
                        local who = (r.mb and B:IsBoss(r.mb) and r.mb) or (type(r.pend) == "table" and r.pend.by) or r.by or sender
                        handle({ act = "blk", data = r }, who)
                    elseif kind == "guess" then
                        handle({ act = "guess", data = r }, r.name)
                    end
                end
            end
            return
        end
        handle(env, sender)
    end)

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent", function()
        C_Timer.After(55, function()
            GuildOS:SafeCall(function()
                if not (IsInGuild and IsInGuild()) then return end
                local d = B:DB()
                if d then publish("ask", { since = d.nbLast or 0 }, "NORMAL") end
                if B:IsBoss(me()) then
                    local n = #B:Waiting()
                    if n > 0 then GuildOS:Print("Newsroom: " .. n .. " Gazette block" .. (n == 1 and "" or "s") .. " waiting for your approval.") end
                end
            end)
        end)
    end)
end
