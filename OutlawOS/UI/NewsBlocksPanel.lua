----------------------------------------------------------------------
-- OutlawOS - The Outlaw Gazette's live issue on screen (Modules/NewsBlocks.lua holds the records and rules)
--
--   Front(H, y, W)    the front page: Breaking News, then every live block in its order and width (full, or
--                     side by side), each with its reactions. Edit mode (team) puts a small bar on each block:
--                     the Editor edits in place, moves, resizes and sets the state; a role member proposes.
--   Desk(H, y, W)     the Issue Builder tab: what waits for approval, every block of the issue with its controls, the
--                     theme, ready-made blocks to add, and the Discord copy and guild chat line.
--   RolesCard(H, y, W) the Team tab's role list for officers, and the Guild Master's preview of applying.
--   Editor(b|tpl)     the writing window: headline, words, and what the kind needs (a column's name, the
--                     member, the poll, the puzzle's answer and prize, the ads and letters to print).
-- H is the Newsroom tab's own helpers (T, btn, chip, chips, box, rule, card, done, colored, ago, ui, refresh).
----------------------------------------------------------------------
local N = GuildOS.Newsroom
if not (N and N.Blocks) then return end
local B = N.Blocks
local U = {}
N.BlocksUI = U

local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local CREAM = { 0.96, 0.92, 0.82 }
local GOLD  = { 0.95, 0.80, 0.50 }
local IVORY = { 0.93, 0.90, 0.83 }
local SOFT  = { 0.66, 0.63, 0.57 }
local RED   = { 1.00, 0.45, 0.38 }
local GREEN = { 0.50, 0.86, 0.55 }

local function me() return B.short((UnitName and UnitName("player")) or "") or "" end
local function now() return (GetServerTime and GetServerTime()) or time() end
local function hex(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-- "in 3h", "in 45m", "21:00" (server time, today or tomorrow), "Sat 21:00": a server time, or nil.
function U.ParseWhen(s)
    s = tostring(s or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local n, unit = s:match("^in%s+(%d+)%s*([hm])")
    if n then return now() + tonumber(n) * (unit == "h" and 3600 or 60) end
    local dayName, hh, mm = s:match("^(%a+)%s+(%d%d?):(%d%d)$")
    if not hh then hh, mm = s:match("^(%d%d?):(%d%d)$") end
    if not hh then return nil end
    hh, mm = tonumber(hh), tonumber(mm)
    if hh > 23 or mm > 59 then return nil end
    local off = (GuildOS.ServerUtcOffset and GuildOS:ServerUtcOffset()) or 0
    local t = now()
    local server = t + off * 60                     -- the server's clock as if it were UTC
    local midnight = server - (server % 86400)
    local at = midnight + hh * 3600 + mm * 60 - off * 60
    if dayName then
        local want
        for i, d in ipairs({ "sun", "mon", "tue", "wed", "thu", "fri", "sat" }) do if dayName:sub(1, 3) == d then want = i - 1 end end
        if not want then return nil end
        local today = tonumber(date("!%w", server))
        local add = (want - today) % 7
        at = at + add * 86400
        if at <= t then at = at + 7 * 86400 end
    elseif at <= t then
        at = at + 86400
    end
    return at
end

local function when(ts) return GuildOS.BothTimes and GuildOS:BothTimes(ts) or date("%b %d %H:%M", ts) end

----------------------------------------------------------------------
-- The writing window
----------------------------------------------------------------------
local ed
local function font(fs, size, kind)
    if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(fs, size, "", kind or "serif")
    else GuildOS:ApplyFont(fs, size) end
end
local function label(p, text, x, y, size, col, kind)
    local fs = p:CreateFontString(nil, "OVERLAY")
    font(fs, size or 13, kind)
    local c = col or IVORY
    fs:SetTextColor(c[1], c[2], c[3]); fs:SetJustifyH("LEFT")
    fs:SetPoint("TOPLEFT", x, -y); fs:SetText(text)
    return fs
end

local function buildEditor()
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", "OutlawOSGazetteEditor", UIParent, "BackdropTemplate")
    f:SetSize(640, 600); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.06, 0.05, 0.04, 0.98); f:SetBackdropBorderColor(0.85, 0.66, 0.30, 1)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    table.insert(UISpecialFrames, "OutlawOSGazetteEditor")
    f.head = label(f, "", 16, 14, 20, GOLD, "serifBold")
    f.sub = label(f, "", 16, 42, 12, SOFT, "italic"); f.sub:SetWidth(608)
    label(f, "Headline", 16, 70, 13, GOLD)
    f.title = UI:CreateInput(f, 608, 26, { max = B.TITLE_MAX, placeholder = "A headline" }); f.title:SetPoint("TOPLEFT", 16, -88)
    -- kind fields (shown as the kind needs them)
    f.k1l = label(f, "", 16, 124, 13, GOLD)
    f.k1 = UI:CreateInput(f, 296, 26, { max = 60 }); f.k1:SetPoint("TOPLEFT", 16, -142)
    f.k2l = label(f, "", 328, 124, 13, GOLD)
    f.k2 = UI:CreateInput(f, 296, 26, { max = 60 }); f.k2:SetPoint("TOPLEFT", 328, -142)
    f.k1b = UI:CreateButton(f, "", 608, 26); f.k1b:SetPoint("TOPLEFT", 16, -142)
    f.bodyl = label(f, "The words", 16, 178, 13, GOLD)
    f.count = label(f, "", 540, 178, 12, SOFT)
    f.body = UI:CreateTextArea(f, 608, 230, { max = B.BODY_MAX })
    f.body:SetPoint("TOPLEFT", 16, -196)
    -- the picker (classifieds, letters)
    f.pick = CreateFrame("Frame", nil, f)
    f.pick:SetPoint("TOPLEFT", 16, -196); f.pick:SetSize(608, 230)
    f.pickRows = {}
    f.note = label(f, "", 16, 436, 12, SOFT, "italic"); f.note:SetWidth(608)
    f.cancel = UI:CreateButton(f, "Cancel", 100, 30); f.cancel:SetPoint("BOTTOMRIGHT", -16, 16)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.save = UI:CreateButton(f, "Save", 170, 30); f.save:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
    if UI.SetButtonVariant then UI:SetButtonVariant(f.save, "primary") end
    f.send = UI:CreateButton(f, "Save and send for approval", 230, 30); f.send:SetPoint("RIGHT", f.save, "LEFT", -10, 0)
    local edit = f.body.edit or (f.body.GetChildren and select(1, f.body:GetChildren()))
    f.bodyEdit = edit
    if edit and edit.HookScript then
        edit:HookScript("OnTextChanged", function(self) f.count:SetText(#(self:GetText() or "") .. " / " .. B.BODY_MAX) end)
    end
    f:Hide()
    return f
end

local function bodyText() local e = ed.bodyEdit return e and e.GetText and e:GetText() or "" end
local function setBody(t) local e = ed.bodyEdit if e and e.SetText then e:SetText(t or "") end end

-- The picker rows: each a tick with its line.
local function fillPicker(kind, chosen, maxN)
    for _, r in ipairs(ed.pickRows) do r:Hide() end
    local items = {}
    local d = N:DB()
    if kind == "classifieds" then
        for _, a in ipairs(N:Ads()) do items[#items + 1] = { k = "ad", id = a.id } end
        local M = GuildOS.Market
        local ok, g = pcall(function() return M and M.G and M.G() end)
        if ok and g and g.offers then
            local list = {}
            for id, o in pairs(g.offers) do if type(o) == "table" and (o.st == nil or o.st == "open") and not (M.IsRequest and M.IsRequest(o)) then list[#list + 1] = { k = "mk", id = id, c = o.c or 0 } end end
            table.sort(list, function(a, b) return a.c > b.c end)
            for i = 1, math.min(14, #list) do items[#items + 1] = list[i] end
        end
    else
        for _, t in ipairs(N:Tips()) do if t.beat == "letter" then items[#items + 1] = { k = "tip", id = t.id } end end
    end
    local y = 0
    local shown = 0
    for _, it in ipairs(items) do
        local line, who = B:ItemText(it)
        if line and shown < 12 then
            shown = shown + 1
            local r = ed.pickRows[shown]
            if not r then
                r = CreateFrame("Button", nil, ed.pick)
                r:SetSize(608, 18)
                r.box = r:CreateTexture(nil, "ARTWORK"); r.box:SetSize(12, 12); r.box:SetPoint("LEFT", 2, 0); r.box:SetTexture(WHITE)
                r.t = r:CreateFontString(nil, "OVERLAY"); font(r.t, 12); r.t:SetPoint("LEFT", 22, 0); r.t:SetWidth(580); r.t:SetJustifyH("LEFT"); r.t:SetWordWrap(false)
                ed.pickRows[shown] = r
            end
            r:SetPoint("TOPLEFT", 0, -y)
            local key = it.k .. ":" .. it.id
            local function paint()
                local on = chosen[key] ~= nil
                r.box:SetVertexColor(on and 0.95 or 0.25, on and 0.80 or 0.22, on and 0.40 or 0.18, 1)
                r.t:SetTextColor(on and CREAM[1] or SOFT[1], on and CREAM[2] or SOFT[2], on and CREAM[3] or SOFT[3])
            end
            r.t:SetText(line .. (who and ("  |cff8f8a7e(" .. tostring(who) .. ")|r") or ""))
            r:SetScript("OnClick", function()
                if chosen[key] then chosen[key] = nil
                else
                    local n = 0
                    for _ in pairs(chosen) do n = n + 1 end
                    if n >= maxN then GuildOS:Print("Up to " .. maxN .. " in one block.") return end
                    chosen[key] = { k = it.k, id = it.id }
                end
                paint()
            end)
            paint(); r:Show()
            y = y + 19
        end
    end
    if shown == 0 then
        local r = ed.pickRows[1]
        if not r then
            r = CreateFrame("Button", nil, ed.pick); r:SetSize(608, 18)
            r.box = r:CreateTexture(nil, "ARTWORK"); r.box:SetSize(1, 1)
            r.t = r:CreateFontString(nil, "OVERLAY"); font(r.t, 12); r.t:SetPoint("LEFT", 2, 0)
            ed.pickRows[1] = r
        end
        r:SetPoint("TOPLEFT", 0, 0); r:SetScript("OnClick", nil)
        r.t:SetText(kind == "classifieds" and "No ads or Marketplace offers right now." or "No letters yet. Readers send them on the Tip Line, beat \"Letter to the Editor\".")
        r.t:SetTextColor(SOFT[1], SOFT[2], SOFT[3]); r:Show()
    end
end

local function kindDesc(kind)
    for _, k in ipairs(B.KINDS) do if k.key == kind then return k.desc end end
end

----------------------------------------------------------------------
-- The block forms: one labeled field for each part of the block. The fields are kept in the block's words
-- as plain lines ("Date: ...", "- a highlight", "- Name / Zone / 25g"), read back when it is edited.
----------------------------------------------------------------------
local SIZES = { { "full", "Full width" }, { "wide", "Two-thirds" }, { "left", "Half" }, { "third", "One third" }, { "quarter", "One quarter" }, { "side", "Side column (stacks on the right)" } }
local ROWS_MAX = 8
local HL_HEAD, ROWS_HEAD = "Key highlights:", "Bounties this week:"

U.FORMS = {
    recap = { sub = "Summarise your raid and share the highlights.", fields = {
        { k = "title", t = "line", label = "Raid Title", ph = "e.g. Blackrock Depths - Full Clear" },
        { k = "date", t = "line", label = "Raid Date", tag = "Date", ph = "MM/DD/YYYY", w = 110, today = true },
        { k = "duration", t = "line", label = "Duration", tag = "Duration", ph = "e.g. 1h 42m", w = 110, inline = true },
        { k = "deaths", t = "line", label = "Deaths", tag = "Deaths", ph = "e.g. 0", w = 100, inline = true },
        { k = "bosses", t = "line", label = "Bosses", tag = "Bosses", ph = "e.g. 10/10", w = 100, inline = true },
        { k = "summary", t = "area", label = "Summary", ph = "What happened in the raid? Key moments, strategies, and highlights...", h = 80, max = 1000 },
        { k = "hl", t = "area", label = "Key Highlights", opt = true, ph = "One highlight per line", h = 60, max = 500, head = HL_HEAD, list = true },
        { k = "loot", t = "area", label = "Loot Highlights", opt = true, ph = "One item per line, e.g. Core Hound Tooth", h = 50, max = 300, head = "Loot highlights:", list = true } } },
    bounty = { sub = "Report on bounties completed and claimed this week.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "This Week on the Bounty Board", def = true },
        { k = "summary", t = "area", label = "Summary", ph = "Who was hunted, what was claimed, and any notable moments...", h = 70, max = 800 },
        { k = "rows", t = "rows", label = "Bounties This Week" } } },
    news = { sub = "Share news from around the guild.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "e.g. The guild hits 120 members" },
        { k = "summary", t = "area", label = "The News", ph = "What happened, who was there, why it matters...", h = 140, max = 1200 } } },
    announce = { sub = "Something everyone in the guild should know.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "e.g. New raid night: Thursdays" },
        { k = "summary", t = "area", label = "The Announcement", ph = "The details...", h = 120, max = 1000 } } },
    highlights = { sub = "The week's best moments, one per line.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "This Week's Highlights", def = true },
        { k = "summary", t = "area", label = "Intro", opt = true, ph = "A line to start it off...", h = 44, max = 300 },
        { k = "hl", t = "area", label = "Highlights", ph = "One per line. \"Title: what happened\" prints the title in bold.", h = 120, max = 900, list = true } } },
    event = { sub = "Remind the guild about an upcoming event.", fields = {
        { k = "title", t = "line", label = "Event", ph = "e.g. Fishing Derby" },
        { k = "when", t = "line", label = "When", tag = "When", ph = "e.g. Sat Dec 19, 8 PM server", w = 280 },
        { k = "where", t = "line", label = "Where", tag = "Where", ph = "e.g. Booty Bay docks", w = 280, opt = true },
        { k = "summary", t = "area", label = "Details", ph = "What to bring, prizes, who to whisper...", h = 90, max = 900 } } },
    officer = { sub = "A note from the officers to the guild.", fields = {
        { k = "title", t = "line", label = "Subject", ph = "e.g. Guild bank rules" },
        { k = "summary", t = "area", label = "The Note", ph = "The note...", h = 130, max = 1000 } } },
    joke = { sub = "Keep it friendly. The punchline prints under the setup.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "Joke of the Week", def = true },
        { k = "summary", t = "area", label = "Setup", ph = "Why did the gnome...", h = 70, max = 500 },
        { k = "punch", t = "line", label = "Punchline", tag = "Punchline", ph = "Because...", max = 150 } } },
    screenshot = { sub = "Who took it, where, and a caption. Post the picture itself in Discord.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "Screenshot of the Week", def = true },
        { k = "by", t = "line", label = "Taken by", tag = "Taken by", ph = "Toon name", w = 240 },
        { k = "where", t = "line", label = "Where", tag = "Where", ph = "e.g. Thandol Span", w = 240, opt = true },
        { k = "summary", t = "area", label = "Caption", ph = "What's happening in the shot...", h = 70, max = 500 } } },
}

-- The older kinds, in the same form style. `store`: kept in a field of the block rather than in its words.
local STARTER_QA = "Q: How did you find the Outlaws?\nA: \n\nQ: Favourite moment in the guild so far?\nA: \n\nQ: What are you working on next?\nA: "
for k, spec in pairs({
    story = { sub = "A headline and the story.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "e.g. Outlaws Take Down Onyxia" },
        { k = "summary", t = "area", label = "The Story", ph = "Who, what, where, and why it matters...", h = 190, max = 1600 } } },
    brief = { sub = "A short item: a line or two.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "e.g. Bank tab 3 is open" },
        { k = "summary", t = "area", label = "The Brief", ph = "Keep it short...", h = 80, max = 400 } } },
    scoreboard = { sub = "The week's clears, top runners, levels and Bounty Hunter fill themselves in.", bodyOpt = true, fields = {
        { k = "title", t = "line", label = "Headline", ph = "The Scoreboard", def = true },
        { k = "summary", t = "area", label = "A few words", opt = true, ph = "Shout-outs, a comment on the week...", h = 80, max = 500 } } },
    breaking = { sub = "A red banner across the top of the Newsroom and the Now tab while it is live.", bodyOpt = true, fields = {
        { k = "title", t = "line", label = "Headline", ph = "e.g. Onyxia is up in 10 minutes!" },
        { k = "summary", t = "area", label = "Details", opt = true, ph = "Where to go, who to whisper...", h = 70, max = 400 } } },
    alliance = { sub = "Your dispatch. The alliance board's newest posts print under it.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "Word from the Pact", def = true },
        { k = "summary", t = "area", label = "The Dispatch", ph = "News from the Free Kingdoms Pact...", h = 120, max = 1000 } } },
    lore = { sub = "A real guild moment, told as Outlaw legend.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "e.g. The Night the Bridge Fell" },
        { k = "summary", t = "area", label = "The Legend", ph = "It is said that...", h = 170, max = 1600 } } },
    column = { sub = "Your column runs every issue under its name.", titleOpt = true, fields = {
        { k = "cname", t = "line", label = "Column name", store = "cname", ph = "e.g. Notes from the Road", w = 300, mine = "'s Column" },
        { k = "title", t = "line", label = "This week's title", opt = true, ph = "e.g. On Patience and Fishing" },
        { k = "summary", t = "area", label = "The Column", ph = "This week...", h = 170, max = 1600 } } },
    spotlight = { sub = "Name the member and their card fills itself in. Write the interview as Q: and A: lines.", titleOpt = true, fields = {
        { k = "member", t = "line", label = "The member", store = "x", ph = "Toon name", w = 300, req = "Name the member first." },
        { k = "title", t = "line", label = "Headline", opt = true, ph = "e.g. From Ironforge to Onyxia" },
        { k = "summary", t = "area", label = "The Interview", ph = "Q: How did you find the Outlaws?\nA: ...", h = 160, max = 1600, starter = STARTER_QA } } },
    puzzle = { sub = "The answer is kept as a code nobody can read. The first three right answers win.", fields = {
        { k = "title", t = "line", label = "Headline", ph = "Puzzle Corner", def = true },
        { k = "summary", t = "area", label = "The Riddle", ph = "I have cities, but no houses...", h = 100, max = 800 },
        { k = "answer", t = "line", label = "The answer (kept secret)", ph = "e.g. a map", w = 236, secret = true },
        { k = "prize", t = "line", label = "Prize", store = "prize", ph = "e.g. 50g", w = 236, inline = true, opt = true } } },
    poll = { sub = "Pick one of the guild's polls. Members vote right in the paper. Officers make polls on the Polls screen.", bodyOpt = true, fields = {
        { k = "title", t = "line", label = "Headline", ph = "Have Your Say", def = true },
        { k = "poll", t = "poll", label = "The Poll" },
        { k = "summary", t = "area", label = "Intro", opt = true, ph = "Why it matters, when voting closes...", h = 50, max = 300 } } },
    classifieds = { sub = "Tick up to 8 ads or Marketplace offers to print.", bodyOpt = true, fields = {
        { k = "title", t = "line", label = "Headline", ph = "Classifieds", def = true },
        { k = "items", t = "pick", label = "Pick what to print", max = 8, empty = "No ads or Marketplace offers right now." } } },
    letters = { sub = "Tick up to 4 letters. Write your replies on the Issue Builder tab.", bodyOpt = true, fields = {
        { k = "title", t = "line", label = "Headline", ph = "Letters to the Editor", def = true },
        { k = "items", t = "pick", label = "Pick the letters", max = 4, empty = "No letters yet. Readers send them on the Tip Line, beat \"Letter to the Editor\"." } } },
}) do U.FORMS[k] = spec end

-- Filling a form from the guild's own data. Each click takes the next one (an earlier raid, a later event).
local function trimText(x) return ((tostring(x or "")):gsub("^%s+", ""):gsub("%s+$", "")) end
local function setLine(f, k, v) local it = f.w[k] if it and it.box then it.box:SetText(v or "") end end
local function setArea(f, k, v) local it = f.w[k] if it and it.edit then it.edit:SetText(v or "") end end
local function areaText(f, k) local it = f.w[k] return it and it.edit and trimText(it.edit:GetText()) or "" end

U.FORMS.recap.auto = { label = "Fill from a raid", tip = "Takes the raid's name, date, length and bosses from the Raids tab. Click again for the raid before.", fn = function(f)
    local db = GuildOS.db and GuildOS.db.raidTracker
    local list = {}
    for _, r in pairs(db and db.sessions or {}) do if type(r) == "table" and r.startTime then list[#list + 1] = r end end
    table.sort(list, function(a, c) return a.startTime > c.startTime end)
    if #list == 0 then GuildOS:Print("No raids on the Raids tab yet.") return end
    f.autoIdx = (f.autoIdx or 0) % #list + 1
    local r = list[f.autoIdx]
    local all, kills, seen = {}, {}, {}
    for _, e in ipairs(r.encounters or {}) do
        local nm = e.name and tostring(e.name)
        if nm and not seen[nm] then seen[nm] = true; all[#all + 1] = nm end
        if nm and e.success and not seen["k:" .. nm] then seen["k:" .. nm] = true; kills[#kills + 1] = nm end
    end
    local dur = tonumber(r.duration) or ((tonumber(r.endTime) or 0) - (tonumber(r.startTime) or 0))
    setLine(f, "title", tostring(r.name or "Raid") .. (#kills > 0 and (" - " .. #kills .. (#kills == 1 and " Boss Down" or " Bosses Down")) or ""))
    setLine(f, "date", date("%m/%d/%Y", r.startTime))
    if dur and dur > 0 then setLine(f, "duration", string.format("%dh %02dm", math.floor(dur / 3600), math.floor(dur / 60) % 60)) end
    if #all > 0 then setLine(f, "bosses", #kills .. "/" .. #all) end
    if areaText(f, "hl") == "" and #kills > 0 then
        local l = {}
        for _, k in ipairs(kills) do l[#l + 1] = k .. " down" end
        setArea(f, "hl", table.concat(l, "\n"))
    end
    GuildOS:Print("Filled from " .. tostring(r.name) .. ", " .. date("%b %d", r.startTime) .. "." .. (#list > 1 and " Click again for the raid before." or ""))
end }
U.FORMS.event.auto = { label = "Pick from the Calendar", tip = "Takes the next event on the guild Calendar. Click again for the one after.", fn = function(f)
    local C = GuildOS.Calendar
    local ok, list = pcall(function() return C and C.GetUpcoming and C:GetUpcoming(false) end)
    list = (ok and type(list) == "table") and list or {}
    if #list == 0 then GuildOS:Print("Nothing coming up on the guild Calendar.") return end
    f.autoIdx = (f.autoIdx or 0) % #list + 1
    local e = list[f.autoIdx]
    setLine(f, "title", tostring(e.title or "Guild event"))
    if e.when then setLine(f, "when", (date("%a %b %d, %I:%M %p", e.when):gsub(" 0", " "))) end
    if e.note and tostring(e.note) ~= "" and areaText(f, "summary") == "" then setArea(f, "summary", tostring(e.note)) end
    GuildOS:Print("Filled from " .. tostring(e.title) .. "." .. (#list > 1 and " Click again for the next event." or ""))
end }
U.FORMS.bounty.auto = { label = "Pull this week's claims", tip = "Lists the Bounty Board clears verified this week, with who cleared them. Add the gold yourself.", fn = function(f)
    local E = GuildOS.EKO
    local ok, clears = pcall(function() return E and E.VerifiedClears and E:VerifiedClears() end)
    clears = (ok and type(clears) == "table") and clears or {}
    local okB, board = pcall(function() return E:ParseBounties((E:Bounties() or {}).text or "") end)
    board = (okB and type(board) == "table") and board or {}
    if #clears == 0 then GuildOS:Print("No Bounty Board clears verified yet this week.") return end
    local it = f.w.rows
    it.n = math.min(ROWS_MAX, #clears)
    for i = 1, ROWS_MAX do
        local r, c = it.rows[i], clears[i]
        if c then
            local who = table.concat(c.who or {}, ", ")
            local z = ((c.tier and (c.tier .. " tier, ")) or "") .. "by " .. who
            if #z > 40 then z = z:sub(1, 37) .. "..." end
            r.n:SetText(tostring(c.d or "")); r.z:SetText(z); r.g:SetText("")
        else r.n:SetText(""); r.z:SetText(""); r.g:SetText("") end
    end
    if areaText(f, "summary") == "" then
        setArea(f, "summary", string.format("%d bounties on the board this week, and %d claimed so far.", #board, #clears))
    end
    if f.relayout then f.relayout() end
    GuildOS:Print("Pulled " .. it.n .. " claimed " .. (it.n == 1 and "bounty" or "bounties") .. ". Add the gold paid for each.")
end }

-- Text for a picker line: no emoji or symbols the game font can't draw, on one line.
local function plainLine(t)
    t = tostring(t or ""):gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", ""):gsub("\239\184\143", "")
    t = t:gsub("\226[\152-\159][\128-\191]", ""):gsub("\r", ""):gsub("\n+", "  \194\183  ")
    return (t:gsub("^%s+", ""))
end
-- What a picker offers: the ads and the best Marketplace offers, or the letters.
local function pickItems(kind)
    local items = {}
    if kind == "classifieds" then
        for _, a in ipairs(N:Ads()) do items[#items + 1] = { k = "ad", id = a.id } end
        local M = GuildOS.Market
        local ok, g = pcall(function() return M and M.G and M.G() end)
        if ok and g and g.offers then
            local list = {}
            for id, o in pairs(g.offers) do if type(o) == "table" and (o.st == nil or o.st == "open") and not (M.IsRequest and M.IsRequest(o)) then list[#list + 1] = { k = "mk", id = id, c = o.c or 0 } end end
            table.sort(list, function(a, b) return a.c > b.c end)
            for i = 1, math.min(14, #list) do items[#items + 1] = list[i] end
        end
    else
        for _, t in ipairs(N:Tips()) do if t.beat == "letter" then items[#items + 1] = { k = "tip", id = t.id } end end
    end
    local out = {}
    for _, it in ipairs(items) do
        local line, who = B:ItemText(it)
        if line and #out < 12 then it.text = plainLine(line) .. (who and ("  |cff8f8a7e(" .. tostring(who) .. ")|r") or ""); out[#out + 1] = it end
    end
    return out
end

local function trim(x) return ((tostring(x or "")):gsub("^%s+", ""):gsub("%s+$", "")) end

-- The fields as the block's words.
function U.FormEncode(spec, v)
    local top, out = {}, {}
    for _, fd in ipairs(spec.fields) do
        if fd.t == "line" and fd.tag and fd.k ~= "punch" and (v[fd.k] or "") ~= "" then top[#top + 1] = fd.tag .. ": " .. v[fd.k] end
    end
    if #top > 0 then out[#out + 1] = table.concat(top, "\n") end
    if (v.summary or "") ~= "" then out[#out + 1] = v.summary end
    for _, fd in ipairs(spec.fields) do
        if fd.list then
            local l = {}
            for line in ((v[fd.k] or "") .. "\n"):gmatch("(.-)\n") do
                line = trim(line):gsub("^%-%s*", ""):gsub("^\226\128\162%s*", "")
                if line ~= "" then l[#l + 1] = "- " .. line end
            end
            if #l > 0 then out[#out + 1] = (fd.head and (fd.head .. "\n") or "") .. table.concat(l, "\n") end
        elseif fd.k == "rows" then
            local l = {}
            for _, r in ipairs(v.rows or {}) do if r.n ~= "" then l[#l + 1] = "- " .. r.n .. " / " .. r.z .. " / " .. r.g end end
            if #l > 0 then out[#out + 1] = ROWS_HEAD .. "\n" .. table.concat(l, "\n") end
        end
    end
    if (v.punch or "") ~= "" then out[#out + 1] = "Punchline: " .. v.punch end
    return table.concat(out, "\n\n")
end

-- The block's words back into the fields.
function U.FormDecode(spec, body)
    local v, tags, heads, bare = { rows = {} }, {}, {}, nil
    for _, fd in ipairs(spec.fields) do
        if fd.tag then tags[fd.tag] = fd.k end
        if fd.list and fd.head then heads[fd.head] = fd.k end
        if fd.list and not fd.head then bare = fd.k end
    end
    local sum, lists, sec = {}, {}, nil
    for line in (tostring(body or "") .. "\n"):gmatch("(.-)\n") do
        local tag, rest = line:match("^([%a ]-):%s*(.*)$")
        if tag and tags[tag] then v[tags[tag]] = rest; sec = nil
        elseif heads[line] then sec = heads[line]
        elseif line == ROWS_HEAD then sec = "rows"
        elseif line:match("^%- ") and sec == "rows" then
            local n, z, g = line:match("^%- (.-) / (.-) / (.-)$")
            v.rows[#v.rows + 1] = { n = n or line:sub(3), z = z or "", g = g or "" }
        elseif line:match("^%- ") and (sec or bare) then
            local k = sec or bare
            lists[k] = lists[k] or {}
            table.insert(lists[k], line:sub(3))
        else
            if line ~= "" or #sum > 0 then sum[#sum + 1] = line end
            if line ~= "" then sec = nil end
        end
    end
    v.summary = trim(table.concat(sum, "\n"))
    for _, fd in ipairs(spec.fields) do if fd.list then v[fd.k] = table.concat(lists[fd.k] or {}, "\n") end end
    v.hl = v.hl or ""
    return v
end

local forms = {}
local function frameLook(f)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.04, 0.05, 0.08, 0.98); f:SetBackdropBorderColor(0.85, 0.66, 0.30, 1)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true); f:SetFrameStrata("DIALOG")
    table.insert(UISpecialFrames, f:GetName())
end
local function centered(f, text, y, size, col, kind)
    local fs = label(f, text, 0, y, size, col, kind)
    fs:SetWidth(f:GetWidth()); fs:SetJustifyH("CENTER")
    return fs
end

local function buildForm(kind)
    local UI = GuildOS.UI
    local spec = U.FORMS[kind]
    local W = 520
    local f = CreateFrame("Frame", "OutlawOSGazetteForm_" .. kind, UIParent, "BackdropTemplate")
    f:SetWidth(W); f:SetHeight(400); f:SetPoint("CENTER")
    frameLook(f)
    f.head = centered(f, "", 16, 20, GOLD, "serifBold")
    f.sub = centered(f, spec.sub, 46, 12, IVORY, "italic")
    f.x = UI:CreateButton(f, "X", 26, 26); f.x:SetPoint("TOPRIGHT", -10, -10); f.x:SetScript("OnClick", function() f:Hide() end)
    f.w, f.items = {}, {}
    for _, fd in ipairs(spec.fields) do
        local it = { fd = fd, lab = label(f, fd.label .. (fd.opt and "  |cff8f8a7e(optional)|r" or ""), 16, 0, 13, GOLD, "serifBold") }
        if fd.t == "line" then
            it.box = UI:CreateInput(f, fd.w or (W - 32), 26, { max = fd.max or 80, placeholder = fd.ph }); it.h = 26
            if it.box.HookScript then it.box:HookScript("OnTextChanged", function() if f.queue then f.queue() end end) end
        elseif fd.t == "area" then
            it.box = UI:CreateTextArea(f, W - 32, fd.h, { max = fd.max, placeholder = fd.ph })
            it.count = label(f, "0 / " .. fd.max, 0, 0, 11, SOFT)
            it.edit = it.box.edit
            if it.edit and it.edit.HookScript then
                it.edit:HookScript("OnTextChanged", function(self) it.count:SetText(#(self:GetText() or "") .. " / " .. fd.max); if f.queue then f.queue() end end)
            end
            it.h = fd.h + 14
            if fd.starter then it.starter = UI:CreateButton(f, "Use starter questions", 170, 22) end
        elseif fd.t == "pick" or fd.t == "poll" then
            it.hint = label(f, "", 16, 0, 11, SOFT, "italic"); it.hint:SetWidth(W - 32)
            it.rows, it.n = {}, 0
            for i = 1, 12 do
                local r = CreateFrame("Button", nil, f, "BackdropTemplate")
                r:SetSize(W - 32, 22)
                r:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
                r:SetBackdropColor(0.02, 0.03, 0.06, 0.7); r:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.3)
                r.box = r:CreateTexture(nil, "ARTWORK"); r.box:SetSize(12, 12); r.box:SetPoint("LEFT", 6, 0); r.box:SetTexture(WHITE)
                r.t = r:CreateFontString(nil, "OVERLAY"); font(r.t, 12); r.t:SetPoint("LEFT", 26, 0); r.t:SetWidth(W - 68)
                r.t:SetJustifyH("LEFT"); r.t:SetWordWrap(false)
                r:Hide()
                it.rows[i] = r
            end
            it.h = 0
        elseif fd.t == "rows" then
            it.add = UI:CreateButton(f, "+ Add Bounty", 120, 24)
            it.hint = label(f, "Target, zone and the gold paid. Up to " .. ROWS_MAX .. ".", 16, 0, 11, SOFT, "italic")
            it.rows, it.n = {}, 0
            for i = 1, ROWS_MAX do
                local r = CreateFrame("Frame", nil, f, "BackdropTemplate")
                r:SetSize(W - 32, 32)
                r:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
                r:SetBackdropColor(0.02, 0.03, 0.06, 0.7); r:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.4)
                r.n = UI:CreateInput(r, 200, 24, { max = 40, placeholder = "Target" }); r.n:SetPoint("LEFT", 6, 0)
                r.z = UI:CreateInput(r, 160, 24, { max = 40, placeholder = "Zone" }); r.z:SetPoint("LEFT", r.n, "RIGHT", 6, 0)
                r.g = UI:CreateInput(r, 70, 24, { max = 10, placeholder = "Gold" }); r.g:SetPoint("LEFT", r.z, "RIGHT", 6, 0)
                r.del = UI:CreateButton(r, "X", 26, 22); r.del:SetPoint("RIGHT", -6, 0)
                for _, e in ipairs({ r.n, r.z, r.g }) do if e.HookScript then e:HookScript("OnTextChanged", function() if f.queue then f.queue() end end) end end
                r:Hide()
                it.rows[i] = r
            end
        end
        f.w[fd.k] = it
        f.items[#f.items + 1] = it
    end
    f.sizeL = label(f, "Display Options", 16, 0, 13, GOLD, "serifBold")
    f.sizeT = label(f, "Block Size", 16, 0, 12, IVORY)
    f.size = UI:CreateButton(f, "", 260, 24)
    f.note = label(f, "", 16, 0, 12, SOFT, "italic"); f.note:SetWidth(W - 32)
    f.cancel = UI:CreateButton(f, "Cancel", 110, 30); f.cancel:SetPoint("BOTTOMRIGHT", -16, 16)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.save = UI:CreateButton(f, "Add Block", 150, 30); f.save:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
    if UI.SetButtonVariant then UI:SetButtonVariant(f.save, "primary") end
    f.send = UI:CreateButton(f, "Add and send for approval", 210, 30); f.send:SetPoint("RIGHT", f.save, "LEFT", -10, 0)
    f.tpl = UI:CreateButton(f, "Save as template", 140, 22); f.tpl:SetPoint("TOPLEFT", 10, -12)
    if spec.auto then
        f.autoBtn = UI:CreateButton(f, spec.auto.label, 200, 26)
        if UI.SetButtonVariant then UI:SetButtonVariant(f.autoBtn, "primary") end
        f.autoBtn:SetScript("OnClick", function() spec.auto.fn(f) end)
        if f.autoBtn.HookScript then
            f.autoBtn:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(spec.auto.label, 1, 0.82, 0.3); GameTooltip:AddLine(spec.auto.tip, 1, 1, 1, true); GameTooltip:Show() end)
            f.autoBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        f.autoNote = label(f, "Fills the form from the guild's own data. Check it before adding.", 226, 79, 11, SOFT, "italic")
    end
    -- the live preview, to the right of the form
    f.prev = CreateFrame("Frame", nil, f)
    f.prev:SetPoint("TOPLEFT", f, "TOPRIGHT", 10, 0); f.prev:SetSize(380, 40)
    f.prevLabel = label(f.prev, "Preview", 2, 0, 14, GOLD, "serifBold")
    label(f.prev, "How the card looks on the front page.", 70, 3, 11, SOFT, "italic")
    f.spec = spec
    f:Hide()
    return f
end

local function layoutForm(f)
    local y = 76
    if f.autoBtn then f.autoBtn:ClearAllPoints(); f.autoBtn:SetPoint("TOPLEFT", 16, -72); y = 110 end
    local px, py, pw   -- the line field before, for one placed beside it
    for _, it in ipairs(f.items) do
        if it.fd.inline and px then
            local x = px + pw + 14
            it.lab:ClearAllPoints(); it.lab:SetPoint("TOPLEFT", x, -py)
            it.box:ClearAllPoints(); it.box:SetPoint("TOPLEFT", x, -(py + 20))
            px, pw = x, it.fd.w or 120
        else
        if it.fd.t == "line" then px, py, pw = 16, y, it.fd.w or 488 else px = nil end
        it.lab:ClearAllPoints(); it.lab:SetPoint("TOPLEFT", 16, -y)
        if it.fd.t == "pick" or it.fd.t == "poll" then
            y = y + 20
            if (it.hint:GetText() or "") ~= "" then it.hint:ClearAllPoints(); it.hint:SetPoint("TOPLEFT", 16, -y); y = y + 18 end
            for i, r in ipairs(it.rows) do
                if i <= it.n then r:ClearAllPoints(); r:SetPoint("TOPLEFT", 16, -y); r:Show(); y = y + 25 else r:Hide() end
            end
            y = y + 8
        elseif it.fd.t == "rows" then
            it.add:ClearAllPoints(); it.add:SetPoint("TOPRIGHT", -16, -(y - 4))
            y = y + 22
            it.hint:SetText(it.n == 0 and "No bounties yet. Press + Add Bounty." or ("Target, zone and the gold paid. Up to " .. ROWS_MAX .. "."))
            it.hint:ClearAllPoints(); it.hint:SetPoint("TOPLEFT", 16, -y); y = y + 20
            for i, r in ipairs(it.rows) do
                if i <= it.n then r:ClearAllPoints(); r:SetPoint("TOPLEFT", 16, -y); r:Show(); y = y + 36 else r:Hide() end
            end
            y = y + 6
        else
            y = y + 20
            it.box:ClearAllPoints(); it.box:SetPoint("TOPLEFT", 16, -y)
            if it.count then it.count:ClearAllPoints(); it.count:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -(y + it.fd.h + 1)) end
            if it.starter then it.starter:ClearAllPoints(); it.starter:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -(y - 24)) end
            y = y + it.h + 10
        end
        end
    end
    if f.size:IsShown() then
        f.sizeL:ClearAllPoints(); f.sizeL:SetPoint("TOPLEFT", 16, -y); f.sizeL:Show(); y = y + 24
        f.sizeT:ClearAllPoints(); f.sizeT:SetPoint("TOPLEFT", 16, -(y + 5)); f.sizeT:Show()
        f.size:ClearAllPoints(); f.size:SetPoint("TOPLEFT", 120, -y); y = y + 34
    else
        f.sizeL:Hide(); f.sizeT:Hide()
    end
    if (f.note:GetText() or "") ~= "" then f.note:ClearAllPoints(); f.note:SetPoint("TOPLEFT", 16, -y); y = y + 26 end
    f:SetHeight(y + 58)
end

-- Opens the form for a block (b) or a new one (tpl).
function U.Form(b, tpl, onDone)
    local kind = b and b.kind or (tpl and tpl.kind)
    local f = forms[kind] or buildForm(kind)
    forms[kind] = f
    local spec = f.spec
    local boss = B:IsBoss()
    local ownDraft = b and b.st == "draft" and B.sameName(b.by, me())
    local propose = b and not boss and not ownDraft
    f.head:SetText((b and (propose and "Propose an edit: " or "Edit: ") or "") .. (B.KIND_TEXT[kind] or kind))
    local v = U.FormDecode(spec, b and (b.pend and b.pend.b or b.body) or (tpl and tpl.body) or "")
    v.title = b and (b.pend and b.pend.t or b.title) or ""
    if not b and tpl and tpl.own then v.title = tpl.title or "" end
    if not b and tpl and not tpl.own then v = U.FormDecode(spec, ""); v.title = "" end
    for _, it in ipairs(f.items) do
        local fd = it.fd
        if fd.t == "line" then
            local val = v[fd.k] or ""
            if fd.store then val = (b and b[fd.store]) or "" end
            if fd.secret then
                val = ""
                if type(it.box.placeholder) == "table" then it.box.placeholder:SetText(b and b.ans and "Leave empty to keep the answer" or fd.ph) end
            end
            if val == "" and fd.today and not b then val = date("%m/%d/%Y") end
            if val == "" and fd.mine and not b then val = me() .. fd.mine end
            it.box:SetText(val)
        elseif fd.t == "area" then
            if it.edit then it.edit:SetText(v[fd.k] or "") end
            if it.starter then
                it.starter:SetScript("OnClick", function()
                    local cur = trim(it.edit and it.edit:GetText() or "")
                    if it.edit then it.edit:SetText((cur ~= "" and (cur .. "\n\n") or "") .. fd.starter); it.edit:SetFocus() end
                end)
            end
        elseif fd.t == "pick" then
            local items = pickItems(kind)
            local chosen = {}
            for _, e in ipairs(b and b.items or {}) do chosen[e.k .. ":" .. e.id] = { k = e.k, id = e.id, r = e.r } end
            it.chosen = chosen
            it.n = #items
            it.hint:SetText(#items == 0 and fd.empty or ("Click to tick. Up to " .. fd.max .. "."))
            for i, r in ipairs(it.rows) do
                local e = items[i]
                if e then
                    local key = e.k .. ":" .. e.id
                    local function paint()
                        local on = chosen[key] ~= nil
                        r.box:SetVertexColor(on and 0.95 or 0.25, on and 0.80 or 0.22, on and 0.40 or 0.18, 1)
                        r.t:SetTextColor(on and CREAM[1] or SOFT[1], on and CREAM[2] or SOFT[2], on and CREAM[3] or SOFT[3])
                        r:SetBackdropBorderColor(0.72, 0.55, 0.25, on and 0.8 or 0.3)
                    end
                    r.t:SetText(e.text)
                    r:SetScript("OnClick", function()
                        if chosen[key] then chosen[key] = nil
                        else
                            local n = 0
                            for _ in pairs(chosen) do n = n + 1 end
                            if n >= fd.max then GuildOS:Print("Up to " .. fd.max .. " in one block.") return end
                            chosen[key] = { k = e.k, id = e.id }
                        end
                        paint()
                    end)
                    paint()
                end
            end
        elseif fd.t == "poll" then
            local P = GuildOS.Polls
            local ok, list = pcall(function() return P and P.GetSorted and P:GetSorted() end)
            list = (ok and type(list) == "table") and list or {}
            it.sel = b and b.x or (list[1] and list[1].id)
            it.n = math.min(8, #list)
            it.hint:SetText(#list == 0 and "No polls yet. An officer makes one on the Polls screen first." or "Click the poll to print.")
            local function paintAll()
                for i, r in ipairs(it.rows) do
                    local p = list[i]
                    if p then
                        local on = it.sel == p.id
                        r.box:SetVertexColor(on and 0.95 or 0.25, on and 0.80 or 0.22, on and 0.40 or 0.18, 1)
                        r.t:SetTextColor(on and CREAM[1] or SOFT[1], on and CREAM[2] or SOFT[2], on and CREAM[3] or SOFT[3])
                        r:SetBackdropBorderColor(0.72, 0.55, 0.25, on and 0.8 or 0.3)
                    end
                end
            end
            for i, r in ipairs(it.rows) do
                local p = list[i]
                if p then
                    r.t:SetText(plainLine(p.question))
                    r:SetScript("OnClick", function() it.sel = p.id; paintAll() end)
                end
            end
            paintAll()
        elseif fd.t == "rows" then
            it.n = math.min(ROWS_MAX, #v.rows)
            for i, r in ipairs(it.rows) do
                local x = v.rows[i] or {}
                r.n:SetText(x.n or ""); r.z:SetText(x.z or ""); r.g:SetText(x.g or "")
            end
            if it.n == 0 and not b then it.n = 1 end
            it.add:SetScript("OnClick", function()
                if it.n >= ROWS_MAX then GuildOS:Print("Up to " .. ROWS_MAX .. " bounties in one block.") return end
                it.n = it.n + 1
                local r = it.rows[it.n]
                r.n:SetText(""); r.z:SetText(""); r.g:SetText("")
                layoutForm(f); r.n:SetFocus()
            end)
            for i, r in ipairs(it.rows) do
                r.del:SetScript("OnClick", function()
                    for j = i, it.n - 1 do
                        local a, c = it.rows[j], it.rows[j + 1]
                        a.n:SetText(c.n:GetText() or ""); a.z:SetText(c.z:GetText() or ""); a.g:SetText(c.g:GetText() or "")
                    end
                    it.n = math.max(0, it.n - 1)
                    layoutForm(f)
                end)
            end
        end
    end
    local size = (b and b.w) or "full"
    f.size:SetShown(boss or not b)
    local function showSize()
        if size == "right" then size = "left" end
        for _, s2 in ipairs(SIZES) do if s2[1] == size then f.size.label:SetText(s2[2]) end end
    end
    f.size:SetScript("OnClick", function()
        local i = 1
        for j, s2 in ipairs(SIZES) do if s2[1] == size then i = j end end
        size = SIZES[i % #SIZES + 1][1]; showSize()
    end)
    showSize()
    f.note:SetText(propose and "Your edit goes to the Editor for approval."
        or (b and b.pend and boss and ("Showing " .. tostring(b.pend.by) .. "'s proposed edit. Saving puts it in."))
        or (not boss and "It stays a draft until the Editor approves it.") or "")

    local function collect()
        local vals = { rows = {} }
        for _, it in ipairs(f.items) do
            local fd = it.fd
            if fd.t == "line" then vals[fd.k] = trim(it.box:GetText())
            elseif fd.t == "area" then vals[fd.k] = trim(it.edit and it.edit:GetText() or "")
            elseif fd.t == "pick" then
                local list = {}
                for _, e in pairs(it.chosen or {}) do list[#list + 1] = e end
                vals.items = list
            elseif fd.t == "poll" then vals.poll = it.sel
            elseif fd.t == "rows" then
                for i = 1, it.n do
                    local r = it.rows[i]
                    local function c(e) return trim((e:GetText() or ""):gsub("/", "-")) end
                    local n, z, g = c(r.n), c(r.z), c(r.g)
                    if g:match("^%d+$") then g = g .. "g" end
                    if n ~= "" then vals.rows[#vals.rows + 1] = { n = n, z = z, g = g } end
                end
            end
        end
        return vals
    end
    local function finish(send)
        local vals = collect()
        local title = vals.title or ""
        if title == "" then
            local tf = f.w.title and f.w.title.fd
            title = (tf and tf.def and tf.ph) or ""
        end
        for _, fd in ipairs(spec.fields) do
            if fd.req and (vals[fd.k] or "") == "" then GuildOS:Print(fd.req) return end
        end
        if title == "" and not spec.titleOpt then GuildOS:Print("Give it a " .. ((f.w.title and f.w.title.fd.label) or "headline"):lower() .. " first.") return end
        if kind == "poll" and not vals.poll then GuildOS:Print("Pick a poll first.") return end
        local body = U.FormEncode(spec, vals)
        if body == "" and not spec.bodyOpt then GuildOS:Print("Fill in the form first.") return end
        if kind == "puzzle" and not (b and b.ans) and (vals.answer or "") == "" then GuildOS:Print("Write the answer first. It stays secret.") return end
        local more = {}
        for _, fd in ipairs(spec.fields) do
            if fd.store then more[fd.store] = (vals[fd.k] or "") ~= "" and vals[fd.k] or false end
        end
        if vals.items then more.items = vals.items end
        if kind == "poll" then more.x = vals.poll end
        if kind == "column" and not more.cname then more.cname = me() .. "'s Column" end
        local ok, res
        if b then
            ok, res = B:Edit(b.id, title, body, more)
            if ok and b.pend and boss then B:Save(b.id, { pend = false }) end
            if ok and boss and size ~= (b.w or "full") then B:SetWidth(b.id, size) end
        else
            more.w = size
            ok, res = B:New(kind, title, body, more)
        end
        if not ok then GuildOS:Print(tostring(res or "That didn't save.")) return end
        local id = (type(res) == "table" and res.id) or (b and b.id)
        if kind == "puzzle" and not propose and (vals.answer or "") ~= "" then
            local okA, why = B:SetAnswer(id, vals.answer)
            if not okA and why then GuildOS:Print(why) end
        end
        if send and id then B:Submit(id) end
        if propose then GuildOS:Print("Your edit went to the Editor for approval.")
        elseif send then GuildOS:Print("Sent to the Editor for approval.") end
        f:Hide()
        if onDone then onDone(id) end
    end
    f.save.label:SetText(b and (propose and "Send edit" or "Save") or "Add Block")
    f.save:SetScript("OnClick", function() finish(false) end)
    f.send.label:SetText(b and "Save and send for approval" or "Add and send for approval")
    f.send:SetShown(not boss and not propose)
    f.send:SetScript("OnClick", function() finish(true) end)
    -- The live preview: the card drawn from what's in the form, half a second after typing stops.
    local token = 0
    local function drawPreview()
        local H0 = U.lastH
        if not (H0 and U.DrawBlock) then f.prev:Hide() return end
        f.prev:Show()
        if f.prevCard then f.prevCard:Hide() end
        local vals = collect()
        local tf = f.w.title and f.w.title.fd
        local by = (b and b.by) or me()
        local role = N.RoleOf and N:RoleOf(by)
        local fake = { id = "preview:" .. kind, kind = kind, preview = true, st = "preview", w = size,
            title = (vals.title ~= "" and vals.title) or (tf and tf.def and tf.ph) or "", body = U.FormEncode(spec, vals),
            by = (role and (role .. " ") or "") .. by, x = (kind == "poll" and vals.poll) or vals.member, cname = vals.cname or (b and b.cname),
            prize = vals.prize, items = vals.items, ans = b and b.ans }
        local H2 = setmetatable({ ui = { jokes = { [fake.id] = true }, drafts = {} }, refresh = function() end }, { __index = H0 })
        local card = U.BlockFrame(f.prev, 0, 24, 380, kind)
        local okD, h = pcall(U.DrawBlock, H2, card, fake, 380, B:Theme().accent, false)
        h = okD and h or 60
        card:SetHeight(h)
        f.prevCard = card
        f.prev:SetHeight(24 + h)
    end
    f.queue = function()
        token = token + 1
        local mine = token
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, function() if mine == token and f:IsShown() then pcall(drawPreview) end end)
        end
    end
    f.relayout = function() layoutForm(f); f.queue() end
    -- pickers, rows and size changes redraw it too
    for _, it in ipairs(f.items) do
        for _, r in ipairs(it.rows or {}) do
            if r.HookScript and r:GetScript("OnClick") then r:HookScript("OnClick", function() if f.queue then f.queue() end end) end
            if r.del and r.del.HookScript then r.del:HookScript("OnClick", function() if f.queue then f.queue() end end) end
        end
        if it.add and it.add.HookScript then it.add:HookScript("OnClick", function() if f.queue then f.queue() end end) end
    end
    if f.size.HookScript then f.size:HookScript("OnClick", function() if f.queue then f.queue() end end) end
    f.autoIdx = nil

    -- Save as template: this form as a starting point for next time (on this computer).
    f.tpl:SetScript("OnClick", function()
        local vals = collect()
        local suggested = (vals.title ~= "" and vals.title) or (B.KIND_TEXT[kind] or kind)
        local function save(name)
            name = trimText(name)
            if name == "" then return end
            B:SaveTemplate(name, { kind = kind, title = vals.title, body = U.FormEncode(spec, vals) })
            GuildOS:Print("Saved \"" .. name .. "\" as a template. It's under Your saved blocks in Add a Block.")
        end
        if GuildOS.EKO and GuildOS.EKO.TextPopup then
            GuildOS.EKO:TextPopup("Save as template", "A name for it. Next time it's under Your saved blocks in Add a Block.", suggested, save)
        else save(suggested) end
    end)

    layoutForm(f)
    f:Show()
    if f.w.title then f.w.title.box:SetFocus() end
    f.queue()
end

----------------------------------------------------------------------
-- The Add a Block window: every block this member may add, as icon buttons in groups
----------------------------------------------------------------------
U.POP_GROUPS = {
    { "News & Reports", {
        { "Raid Recap", "Raid Recap", "Ability_DualWield" }, { "Bounty Roundup", "Bounty Roundup", "INV_Misc_Bag_10" },
        { "Guild News", "Guild News", "INV_Misc_Note_01" }, { "Story", "Story", "INV_Misc_Book_09" },
        { "Brief", "Brief", "INV_Misc_Note_05" }, { "Scoreboard", "Raid & Bounty Scoreboard", "INV_Misc_Head_Dragon_01" } } },
    { "Community", {
        { "Announcement", "Announcement", "Ability_Warrior_BattleShout" }, { "Poll", "Poll", "INV_Scroll_03" },
        { "Highlights", "Highlights", "INV_Misc_Gem_01" }, { "Member Spotlight", "Member Spotlight", "INV_Misc_Spyglass_03" },
        { "Letters", "Letters to the Editor", "INV_Letter_15" }, { "Classifieds", "Classifieds Pull-out", "INV_Misc_Coin_02" } } },
    { "Alerts & Info", {
        { "Alert", "Breaking News", "Spell_Fire_Fire" }, { "Event Reminder", "Event Reminder", "INV_Misc_PocketWatch_01" },
        { "Officer Note", "Officer Note", "INV_Crown_01" }, { "Alliance Dispatch", "Alliance Dispatch", "INV_BannerPVP_02" } } },
    { "Fun & Seasonal", {
        { "Joke of the Week", "Joke of the Week", "INV_Misc_Ticket_Tarot_Madness" }, { "Lore Corner", "Lore Corner", "INV_Misc_Book_11" },
        { "Screenshot", "Screenshot of the Week", "INV_Misc_Film_01" }, { "Puzzle Corner", "Puzzle Corner", "INV_Misc_Dice_02" },
        { "Weekly Column", "Weekly Column", "INV_Feather_05" } } },
}

local pop, popContent
function U.AddBlock(onDone)
    local UI = GuildOS.UI
    local PW = 500
    if not pop then
        pop = CreateFrame("Frame", "OutlawOSGazetteAddBlock", UIParent, "BackdropTemplate")
        pop:SetWidth(PW); pop:SetHeight(400); pop:SetPoint("CENTER")
        frameLook(pop)
        centered(pop, "Add a Block", 16, 20, GOLD, "serifBold")
        centered(pop, "Choose a block to add to this week's issue.", 46, 12, IVORY, "italic")
        local x = UI:CreateButton(pop, "X", 26, 26); x:SetPoint("TOPRIGHT", -10, -10); x:SetScript("OnClick", function() pop:Hide() end)
        pop.cancel = UI:CreateButton(pop, "Cancel", 120, 30); pop.cancel:SetPoint("BOTTOM", 0, 16)
        pop.cancel:SetScript("OnClick", function() pop:Hide() end)
    end
    if popContent then popContent:Hide() end
    local body = CreateFrame("Frame", nil, pop)
    body:SetPoint("TOPLEFT", 0, -76); body:SetWidth(PW)
    popContent = body
    local tpls = B:Templates()
    local function tplFor(name)
        for _, t in ipairs(tpls) do if t.name == name and not t.own then return t end end
        if name == "Story" then return { name = "Story", kind = "story", title = "", body = "" } end
    end
    local BW, BH, GAP, X0 = 146, 42, 8, 20
    local y, any = 0, false
    local function tile(x0, y0, text, iconFile, kind, onClick)
        local bt = CreateFrame("Button", nil, body, "BackdropTemplate")
        bt:SetSize(BW, BH); bt:SetPoint("TOPLEFT", x0, -y0)
        bt:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        bt:SetBackdropColor(0.16, 0.11, 0.06, 0.95); bt:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.55)
        local tx = 10
        if iconFile then
            local ic = bt:CreateTexture(nil, "ARTWORK")
            local path, art = U.KindIcon(kind)
            if not (art or kind) then path = "Interface\\Icons\\" .. iconFile end
            ic:SetTexture(path); ic:SetSize(28, 28); ic:SetPoint("LEFT", 7, 0)
            if not art then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            tx = 42
        end
        local fs = bt:CreateFontString(nil, "OVERLAY")
        font(fs, 13); fs:SetPoint("LEFT", tx, 0); fs:SetWidth(BW - tx - 6); fs:SetJustifyH("LEFT")
        fs:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); fs:SetText(text)
        bt:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(1, 0.82, 0.40, 1)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(B.KIND_TEXT[kind] or text, 1, 0.82, 0.3)
            local d = kindDesc(kind)
            if d then GameTooltip:AddLine(d, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        bt:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.55); GameTooltip:Hide() end)
        bt:SetScript("OnClick", onClick)
        return bt
    end
    local function group(title, list, own)
        any = true
        label(body, title, X0, y, 14, GOLD, "serifBold"); y = y + 24
        for i, e in ipairs(list) do
            local col = (i - 1) % 3
            if col == 0 and i > 1 then y = y + BH + GAP end
            local bt = tile(X0 + col * (BW + GAP), y, e.text, e.icon, e.t.kind, function(_, mouse)
                if own and mouse == "RightButton" then
                    B:DeleteTemplate(e.t.name); GuildOS:Print("Deleted the template \"" .. tostring(e.t.name) .. "\".")
                    U.AddBlock(onDone)
                    return
                end
                pop:Hide(); U.Editor(nil, e.t, onDone)
            end)
            if own and bt.RegisterForClicks then
                bt:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                bt:HookScript("OnEnter", function() GameTooltip:AddLine("Your template. Right-click to delete it.", 0.6, 0.6, 0.6, true); GameTooltip:Show() end)
            end
        end
        y = y + BH + 14
        local r = body:CreateTexture(nil, "ARTWORK")
        r:SetTexture(WHITE); r:SetVertexColor(0.72, 0.55, 0.25, 0.3)
        r:SetPoint("TOPLEFT", X0, -y); r:SetSize(PW - 2 * X0, 1)
        y = y + 12
    end
    for _, g in ipairs(U.POP_GROUPS) do
        local list = {}
        for _, e in ipairs(g[2]) do
            local t = tplFor(e[2])
            if t and B:Owns(t.kind) then list[#list + 1] = { text = e[1], icon = e[3], t = t } end
        end
        if #list > 0 then group(g[1], list) end
    end
    local own = {}
    for _, t in ipairs(tpls) do if t.own and B:Owns(t.kind) then own[#own + 1] = { text = t.name, t = t } end end
    if #own > 0 then group("Your saved blocks", own, true) end
    if not any then label(body, "Your role has no blocks to add. You can still propose edits in Edit mode.", X0, y, 13, SOFT, "italic"); y = y + 30 end
    local note = label(body, "You can reorder and resize blocks after adding them.", 0, y, 12, SOFT, "italic")
    note:SetWidth(PW); note:SetJustifyH("CENTER")
    y = y + 22
    body:SetHeight(y)
    pop:SetHeight(76 + y + 58)
    pop:Show()
end

-- Opens the window on a block (b) or on a new one from a template (tpl).
function U.Editor(b, tpl, onDone)
    do
        local k = b and b.kind or (tpl and tpl.kind)
        if k and U.FORMS[k] then return U.Form(b, tpl, onDone) end
    end
    ed = ed or buildEditor()
    local kind = b and b.kind or (tpl and tpl.kind) or "story"
    local boss = B:IsBoss()
    local ownDraft = b and b.st == "draft" and B.sameName(b.by, me())
    local propose = b and not boss and not ownDraft
    ed.head:SetText((b and (propose and "Propose an edit: " or "Edit: ") or "New: ") .. (B.KIND_TEXT[kind] or kind))
    local sub = ({
        story = "A headline and the story.", brief = "A short item.", lore = "Tell it as Outlaw legend.",
        column = "Your column runs every issue under its name.", breaking = "Goes across the top of the Newsroom and the Now tab while it is live.",
        scoreboard = "The numbers fill themselves in; write the headline and a few words.", spotlight = "Name the member: their card fills itself in. Write the interview as Q: and A: lines.",
        poll = "Pick one of the guild's polls (officers make them on the Polls screen). Members vote right in the paper.",
        puzzle = "The answer is kept as a code nobody can read; the first three right answers win.",
        classifieds = "Tick up to 8 ads or Marketplace offers to print.", letters = "Tick up to 4 letters. Write your replies on the Issue Builder tab.",
        alliance = "Your dispatch. The alliance board's newest posts print under it.",
    })[kind] or ""
    if propose then sub = sub .. "  Your edit goes to the Editor for approval." elseif not boss then sub = sub .. "  It stays a draft until the Editor approves it." end
    ed.sub:SetText(sub)
    ed.title:SetText(b and (b.pend and b.pend.t or b.title) or (tpl and tpl.title) or "")
    setBody(b and (b.pend and b.pend.b or b.body) or (tpl and tpl.body) or "")
    ed.count:SetText(#bodyText() .. " / " .. B.BODY_MAX)
    -- kind fields
    ed.k1:Hide(); ed.k2:Hide(); ed.k1l:SetText(""); ed.k2l:SetText(""); ed.k1b:Hide()
    ed.body:Show(); ed.pick:Hide(); ed.bodyl:SetText("The words")
    local locked = propose   -- a proposed edit carries the words only
    local poll = b and b.x
    if kind == "column" and not locked then
        ed.k1l:SetText("Column name"); ed.k1:SetText(b and b.cname or (me() .. "'s Column")); ed.k1:Show()
    elseif kind == "spotlight" and not locked then
        ed.k1l:SetText("The member"); ed.k1:SetText(b and b.x or ""); ed.k1:Show()
    elseif kind == "puzzle" and not locked then
        ed.k1l:SetText(b and b.ans and "New answer (leave empty to keep it)" or "The answer (kept secret)"); ed.k1:SetText(""); ed.k1:Show()
        ed.k2l:SetText("Prize"); ed.k2:SetText(b and b.prize or ""); ed.k2:Show()
    elseif kind == "poll" and not locked then
        local P = GuildOS.Polls
        local list = (P and P.GetSorted and select(2, pcall(P.GetSorted, P))) or {}
        if type(list) ~= "table" then list = {} end
        local idx = 1
        for i, p in ipairs(list) do if p.id == poll then idx = i end end
        local function show()
            local p = list[idx]
            poll = p and p.id or nil
            ed.k1b.label:SetText(p and ("Poll: " .. tostring(p.question):sub(1, 70) .. (#list > 1 and "   (click for the next)" or "")) or "No polls yet: an officer makes one on the Polls screen first.")
        end
        ed.k1l:SetText("The poll"); ed.k1b:Show(); show()
        ed.k1b:SetScript("OnClick", function() if #list > 0 then idx = idx % #list + 1; show() end end)
    end
    local chosen = {}
    if (kind == "classifieds" or kind == "letters") and not locked then
        for _, e in ipairs(b and b.items or {}) do chosen[e.k .. ":" .. e.id] = { k = e.k, id = e.id, r = e.r } end
        ed.body:Hide(); ed.pick:Show(); ed.bodyl:SetText(kind == "classifieds" and "Pick what to print" or "Pick the letters")
        fillPicker(kind, chosen, kind == "letters" and 4 or 8)
    end
    ed.note:SetText(b and b.pend and not propose and ("Showing " .. tostring(b.pend.by) .. "'s proposed edit. Saving puts it in.") or "")

    local function collect()
        local more = {}
        if not locked then
            if kind == "column" then more.cname = ed.k1:GetText() end
            if kind == "spotlight" then more.x = ed.k1:GetText() end
            if kind == "poll" then more.x = poll or false end
            if kind == "puzzle" then more.prize = ed.k2:GetText() end
            if kind == "classifieds" or kind == "letters" then
                local list = {}
                for _, e in pairs(chosen) do list[#list + 1] = e end
                more.items = list
            end
        end
        return ed.title:GetText() or "", (kind == "classifieds" or kind == "letters") and ((b and b.body) or "") or bodyText(), more
    end
    local function finish(send)
        local title, body, more = collect()
        local ok, res
        if b then
            ok, res = B:Edit(b.id, title, body, more)
            if ok and b.pend and boss then B:Save(b.id, { pend = false }) end
        else
            ok, res = B:New(kind, title, body, more)
        end
        if not ok then GuildOS:Print(tostring(res or "That didn't save.")) return end
        local id = (type(res) == "table" and res.id) or (b and b.id)
        if kind == "puzzle" and not locked and (ed.k1:GetText() or "") ~= "" then
            local okA, why = B:SetAnswer(id, ed.k1:GetText())
            if not okA and why then GuildOS:Print(why) end
        end
        if send and id then B:Submit(id) end
        if propose then GuildOS:Print("Your edit went to the Editor for approval.")
        elseif send then GuildOS:Print("Sent to the Editor for approval.") end
        ed:Hide()
        if onDone then onDone(id) end
    end
    ed.save.label:SetText(propose and "Send edit for approval" or "Save")
    ed.save:SetScript("OnClick", function() finish(false) end)
    ed.send:SetShown(not boss and not propose)
    ed.send:SetScript("OnClick", function() finish(true) end)
    ed:Show()
    ed.title:SetFocus()
end

----------------------------------------------------------------------
-- A block on the page
----------------------------------------------------------------------
-- Each kind's emblem. U.ART_ICONS: the Gazette's own painted icons (Media\gzk_<kind>); until they are in,
-- a game icon stands in.
U.ART_ICONS = true
U.KIND_ICON = {
    recap = "Ability_DualWield", bounty = "INV_Misc_Bag_10", breaking = "Spell_Fire_Fire", event = "INV_Misc_PocketWatch_01",
    spotlight = "INV_Misc_Bone_HumanSkull_01", highlights = "INV_Misc_Gem_01", joke = "INV_Misc_Ticket_Tarot_Madness",
    poll = "INV_Scroll_03", classifieds = "INV_Misc_Coin_02", lore = "INV_Misc_Book_11", puzzle = "INV_Misc_Dice_02",
    screenshot = "INV_Misc_Film_01", news = "INV_Misc_Note_01", announce = "Ability_Warrior_BattleShout", officer = "INV_Crown_01",
    alliance = "INV_BannerPVP_02", column = "INV_Feather_05", letters = "INV_Letter_15", scoreboard = "INV_Misc_Head_Dragon_01",
    story = "INV_Misc_Book_09", brief = "INV_Misc_Note_05",
}
function U.KindIcon(kind)
    if U.ART_ICONS then return MEDIA .. "gzk_" .. kind, true end
    return "Interface\\Icons\\" .. (U.KIND_ICON[kind] or "INV_Misc_Note_01"), false
end
local function kindIcon(f, kind, x, y, size)
    local t = f:CreateTexture(nil, "ARTWORK")
    local path, art = U.KindIcon(kind)
    t:SetTexture(path); t:SetSize(size, size); t:SetPoint("TOPLEFT", x, -y)
    if not art then t:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    return t
end

-- The sizes a block can take on the page, in sixths of the row, and the order Edit mode steps through them.
U.WIDTH_UNITS = { full = 12, wide = 8, left = 6, right = 6, half = 6, third = 4, quarter = 3 }
U.NEXT_WIDTH = { full = "wide", wide = "left", left = "third", right = "third", half = "third", third = "quarter", quarter = "side", side = "full" }
U.WIDTH_SHORT = { full = "Full", wide = "2/3", left = "Half", right = "Half", half = "Half", third = "1/3", quarter = "1/4", side = "Side" }

local BREAK_RED = { 1.0, 0.42, 0.32 }

-- The byline: role and name ("Reporter Lyra"), pinned to the card's bottom right.
local function byline(b)
    if not b.by or b.kind == "breaking" then return nil end
    if b.sample or b.preview then return b.by end
    local role = N.RoleOf and N:RoleOf(b.by)
    if not role and N.IsGM and B.sameName(b.by, me()) and N:IsGM() then role = "Guild Master" end
    return (role and (role .. " ") or "") .. b.by
end

-- Gold strings ("25g", "1g 35s") added up.
local function goldText(c)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "g" end
    if s > 0 then out[#out + 1] = s .. "s" end
    if k > 0 or #out == 0 then out[#out + 1] = k .. "c" end
    return table.concat(out, " ")
end
local function copper(txt)
    txt = tostring(txt or ""):lower()
    local g, s, c = tonumber(txt:match("(%d+)%s*g")), tonumber(txt:match("(%d+)%s*s")), tonumber(txt:match("(%d+)%s*c"))
    if not (g or s or c) then g = tonumber(txt:match("^%s*(%d+)%s*$")) end
    return (g or 0) * 10000 + (s or 0) * 100 + (c or 0)
end
U.GoldText, U.Copper = goldText, copper

-- The zone's picture for the Screenshot of the Week: the game's own loading-screen art for its continent.
local KALIMDOR = {}
for _, z in ipairs({ "durotar", "mulgore", "the barrens", "barrens", "teldrassil", "darkshore", "ashenvale", "stonetalon", "desolace",
    "feralas", "thousand needles", "tanaris", "un'goro", "ungoro", "silithus", "winterspring", "felwood", "moonglade", "azshara",
    "dustwallow", "orgrimmar", "thunder bluff", "darnassus", "onyxia", "ahn'qiraj", "zul'farrak", "maraudon", "razorfen", "wailing caverns",
    "dire maul", "blackfathom", "ragefire", "gadgetzan", "ratchet", "theramore", "everlook", "cenarion hold", "kalimdor" }) do KALIMDOR[#KALIMDOR + 1] = z end
function U.ZoneArt(where)
    local w = tostring(where or ""):lower()
    for _, z in ipairs(KALIMDOR) do if w:find(z, 1, true) then return "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor" end end
    return "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom"
end

-- A painted frame stretched to any size: the texture in nine parts, its corners kept square.
-- c: the corner as a share of the texture; px: the corner's size on screen.
function U.Nine(f, file, c, px, layer)
    local parts = {}
    local cs = { { 0, c }, { c, 1 - c }, { 1 - c, 1 } }
    for r = 1, 3 do
        for k = 1, 3 do
            local t = f:CreateTexture(nil, layer or "BACKGROUND")
            t:SetTexture(file); t:SetTexCoord(cs[k][1], cs[k][2], cs[r][1], cs[r][2])
            parts[#parts + 1] = t
        end
    end
    local tl, tm, tr, ml, mm, mr, bl, bm, br = unpack(parts)
    tl:SetPoint("TOPLEFT"); tl:SetSize(px, px)
    tr:SetPoint("TOPRIGHT"); tr:SetSize(px, px)
    bl:SetPoint("BOTTOMLEFT"); bl:SetSize(px, px)
    br:SetPoint("BOTTOMRIGHT"); br:SetSize(px, px)
    tm:SetPoint("TOPLEFT", tl, "TOPRIGHT"); tm:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    bm:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bm:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    ml:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); ml:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    mr:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); mr:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    mm:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); mm:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
    return parts
end

-- A darker inset box inside a card.
local function inset(f, x, y, w, h)
    local b2 = CreateFrame("Frame", nil, f)
    b2:SetPoint("TOPLEFT", x, -y); b2:SetSize(w, h)
    U.Nine(b2, MEDIA .. "gzc_inset", 0.06, 8, "BORDER")
    return b2
end
U.Inset = inset
local function hgt(fs, d) local h = fs and fs.GetStringHeight and fs:GetStringHeight() if type(h) ~= "number" or h <= 0 then h = d or 16 end return math.ceil(h) end

-- Draws one block into its frame from the top; returns the height used. ui: the page's state (the joke's punchline).
local function drawBlock(H, f, b, w, accent, editMode)
    local T, btn, chip = H.T, H.btn, H.chip
    local ui = H.ui
    local cy = 14
    local boss = B:IsBoss()
    local state = B.State(b)
    local acc = accent or GOLD
    local A = hex(acc)
    local IW = w - 32   -- the width inside the card
    local function words(txt, x, y, ww, size, col, kind)
        local fs = T(f, txt, x, y, ww, size or 13, col or IVORY, kind or "serif")
        if fs and fs.SetSpacing then fs:SetSpacing(3) end   -- room between lines, as on a printed page
        return hgt(fs, 16)
    end

    -- the kind's line: its emblem and its name
    if b.kind == "column" then
        local E = GuildOS.EKO
        local m = E and E.Roster and E:Roster()[b.by or ""]
        local ic = f:CreateTexture(nil, "ARTWORK")
        ic:SetSize(34, 34); ic:SetPoint("TOPLEFT", 16, -cy)
        if m and m.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.class] then
            ic:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
            local c = CLASS_ICON_TCOORDS[m.class]; ic:SetTexCoord(c[1], c[2], c[3], c[4])
        else ic:SetTexture(U.KindIcon("column")) end
        T(f, (b.cname or "Column"):upper(), 58, cy + 2, w - 74, 14, acc, "serifBold")
        T(f, H.colored(b.by), 58, cy + 20, w - 74, 12, IVORY, "italic")
        cy = cy + 46
    else
        kindIcon(f, b.kind, 16, cy - 2, 24)
        local name = (b.kind == "breaking" and "BREAKING NEWS!") or (B.KIND_TEXT[b.kind] or b.kind):upper()
        T(f, name, 48, cy + 3, w - 64, 14, b.kind == "breaking" and BREAK_RED or acc, "serifBold")
        cy = cy + 34
    end
    -- the headline (not when it only repeats the kind's name)
    local head = b.title or ""
    if head ~= "" and head:lower() ~= (B.KIND_TEXT[b.kind] or ""):lower() then
        cy = cy + words(head, 16, cy, IW, b.kind == "brief" and 15 or 18, CREAM, "serifBold") + 8
    end

    local v
    local function form() v = v or (U.FORMS[b.kind] and U.FormDecode(U.FORMS[b.kind], b.body)) or {} return v end
    local function bullets(list, x, y, ww, col)
        local h = 0
        for line in ((list or "") .. "\n"):gmatch("(.-)\n") do
            if line ~= "" then h = h + words("|cff" .. A .. "\226\128\162|r  " .. line, x, y + h, ww, 13, col or IVORY) + 4 end
        end
        return h
    end

    if b.kind == "recap" then
        form()
        local glance = { { "Date", v.date }, { "Duration", v.duration }, { "Deaths", v.deaths }, { "Bosses Defeated", v.bosses } }
        local any = (v.loot or "") ~= ""
        for _, g in ipairs(glance) do if (g[2] or "") ~= "" then any = true end end
        local side = any and w >= 520
        local lw = side and math.floor(IW * 0.56) or IW
        local ly = cy
        if v.summary ~= "" then ly = ly + words(v.summary, 16, ly, lw, 13, IVORY) + 10 end
        if (v.hl or "") ~= "" then
            ly = ly + words("Key Highlights", 16, ly, lw, 14, acc, "serifBold") + 6
            ly = ly + bullets(v.hl, 22, ly, lw - 6) + 4
        end
        if any then
            local gx = side and (16 + lw + 16) or 16
            local gw = side and (IW - lw - 16) or IW
            local gy0 = side and cy or (ly + 4)
            local box = inset(f, gx, gy0, gw, 40)
            local gy = 12
            T(box, "At a Glance", 12, gy, gw - 24, 14, CREAM, "serifBold"); gy = gy + 26
            for _, g in ipairs(glance) do
                if (g[2] or "") ~= "" then
                    T(box, g[1] .. ":", 12, gy, gw * 0.55, 13, IVORY, "serif")
                    T(box, g[2], -12, gy, gw * 0.45, 13, CREAM, "serifBold", "RIGHT")
                    gy = gy + 22
                end
            end
            if (v.loot or "") ~= "" then
                T(box, "Loot Highlights:", 12, gy + 2, gw - 24, 13, IVORY, "serif"); gy = gy + 24
                for line in (v.loot .. "\n"):gmatch("(.-)\n") do
                    if line ~= "" then
                        local fs = T(box, "|cff" .. A .. "\226\128\162|r  |cfffacc6b" .. line .. "|r", 18, gy, gw - 30, 12, IVORY, "serif")
                        gy = gy + hgt(fs, 14) + 3
                    end
                end
            end
            box:SetHeight(gy + 8)
            cy = side and math.max(ly, cy + gy + 8) or (gy0 + gy + 8)
        else
            cy = ly
        end
        cy = cy + 6
    elseif b.kind == "bounty" then
        form()
        if v.summary ~= "" then cy = cy + words(v.summary, 16, cy, IW, 13, IVORY) + 10 end
        local total = 0
        for _, r in ipairs(v.rows) do
            local ic = f:CreateTexture(nil, "ARTWORK")
            ic:SetTexture(U.KindIcon("spotlight"))
            ic:SetSize(30, 30); ic:SetPoint("TOPLEFT", 16, -cy)
            T(f, r.n, 56, cy, IW - 120, 14, CREAM, "serif"):SetWordWrap(false)
            if r.z ~= "" then T(f, r.z, 56, cy + 17, IW - 120, 11, SOFT, "italic"):SetWordWrap(false) end
            if r.g ~= "" then
                T(f, "|T" .. MEDIA .. "gzk_coin:12:12:0:0|t |cfffacc6b" .. r.g .. "|r", -16, cy + 7, 110, 13, GOLD, "serifBold", "RIGHT")
                total = total + copper(r.g)
            end
            cy = cy + 40
        end
        if #v.rows == 0 then cy = cy + words("No bounties listed yet.", 16, cy, IW, 12, SOFT, "italic") + 6 end
        if total > 0 then
            cy = cy + 4
            T(f, "Total Gold Claimed:", 16, cy, IW, 14, CREAM, "serifBold")
            T(f, "|T" .. MEDIA .. "gzk_coin:13:13:0:0|t |cfffacc6b" .. goldText(total) .. "|r", -16, cy, 140, 14, GOLD, "serifBold", "RIGHT")
            cy = cy + 26
        end
    elseif b.kind == "event" then
        form()
        if (v["when"] or "") ~= "" then cy = cy + words("|cff" .. A .. "When:|r  " .. v["when"], 16, cy, IW, 14, CREAM, "serif") + 4 end
        if (v.where or "") ~= "" then cy = cy + words("|cff" .. A .. "Where:|r  " .. v.where, 16, cy, IW, 13, IVORY, "serif") + 4 end
        if v.summary ~= "" then cy = cy + 6 + words(v.summary, 16, cy + 6, IW, 13, IVORY) + 8 end
    elseif b.kind == "joke" then
        form()
        if v.summary ~= "" then cy = cy + words(v.summary, 16, cy, IW, 15, CREAM, "serif") + 10 end
        if (v.punch or "") ~= "" then
            ui.jokes = ui.jokes or {}
            if ui.jokes[b.id] then
                T(f, "...", 16, cy, IW, 15, SOFT, "serif"); cy = cy + 24
                cy = cy + words(v.punch, 16, cy, IW, 15, GOLD, "serifBold") + 10
            else
                btn(f, "Reveal the punchline", 180, 16, cy, function() ui.jokes[b.id] = true; H.refresh() end, false, "gold", 26)
                cy = cy + 36
            end
        end
    elseif b.kind == "screenshot" then
        form()
        local pic = w >= 400
        local tw = pic and (IW - math.min(math.floor(IW * 0.5), 240) - 16) or IW
        local ty = cy
        if v.summary ~= "" then ty = ty + words("\"" .. v.summary .. "\"", 16, ty, tw, 15, CREAM, "italic") + 8 end
        if (v.by or "") ~= "" then ty = ty + words("- " .. H.colored(v.by), 16, ty, tw, 13, IVORY, "serif") + 4 end
        if (v.where or "") ~= "" then ty = ty + words("|cff" .. A .. "Where:|r " .. v.where, 16, ty, tw, 12, SOFT, "serif") + 4 end
        if pic then
            local pw = math.min(IW - tw - 16, 240)
            local ph = math.floor(pw * 0.75)
            local fr = inset(f, w - 16 - pw, cy, pw, ph)
            local art = fr:CreateTexture(nil, "ARTWORK")
            art:SetPoint("TOPLEFT", 3, -3); art:SetPoint("BOTTOMRIGHT", -3, 3)
            art:SetTexture(U.ZoneArt(v.where))
            cy = math.max(ty, cy + ph) + 8
        else
            cy = ty + 4
        end
        cy = cy + words("The picture itself is in the guild's Discord.", 16, cy, IW, 11, SOFT, "italic") + 6
    elseif b.kind == "highlights" then
        form()
        if v.summary ~= "" then cy = cy + words(v.summary, 16, cy, IW, 13, IVORY) + 8 end
        for line in ((v.hl or "") .. "\n"):gmatch("(.-)\n") do
            if line ~= "" then
                local t1, t2 = line:match("^(.-):%s+(.+)$")
                local txt = t1 and ("|cff" .. A .. "\226\151\134|r  |cffece3cf" .. t1 .. "|r\n" .. t2) or ("|cff" .. A .. "\226\151\134|r  " .. line)
                cy = cy + words(txt, 16, cy, IW, 13, IVORY) + 8
            end
        end
    elseif b.kind == "spotlight" then
        local sd = B:SpotData(b.x)
        if not sd and b.sample then sd = { name = "Thorgar", m = { level = 60, class = "WARRIOR", rank = "Outlaw" } } end
        if sd then
            local m = sd.m
            local ic = f:CreateTexture(nil, "ARTWORK")
            ic:SetSize(56, 56); ic:SetPoint("TOPLEFT", 16, -cy)
            if m and m.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.class] then
                ic:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
                local c = CLASS_ICON_TCOORDS[m.class]; ic:SetTexCoord(c[1], c[2], c[3], c[4])
            else ic:SetTexture(U.KindIcon("spotlight")) end
            T(f, H.colored(sd.name), 84, cy + 4, IW - 70, 17, CREAM, "serifBold")
            local sub = {}
            if m then sub[#sub + 1] = "Level " .. (m.level or 0) .. (m.class and (" " .. (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[m.class] or m.class)) or "") end
            if m then sub[#sub + 1] = (GuildOS.ShownRank and GuildOS:ShownRank(sd.name, m.rank)) or m.rank end
            if sd.joined then sub[#sub + 1] = "Outlaw since " .. (date("%b %d", sd.joined):gsub(" 0", " ")) end
            T(f, table.concat(sub, "  \194\183  "), 84, cy + 28, IW - 70, 12, acc, "italic")
            cy = cy + 66
        end
        if b.body ~= "" then
            local body = b.body:gsub("Q:%s*([^\n]*)", "|cff" .. A .. "Q:|r  |cffece3cf%1|r"):gsub("A:%s*", "|cff" .. A .. "A:|r  ")
            cy = cy + words(body, 16, cy, IW, 13, IVORY) + 8
        end
    elseif b.kind == "scoreboard" then
        local s = B:ScoreData()
        local lines = { string.format("|cff%sClears this week:|r %d  \194\183  on the Bounty Board: %d", A, s.clears, s.board) }
        local r = {}
        for _, x in ipairs(s.runners) do r[#r + 1] = H.colored(x.name) .. " (" .. x.n .. ")" end
        if #r > 0 then lines[#lines + 1] = "|cff" .. A .. "Top runners:|r " .. table.concat(r, ", ") end
        local l = {}
        for _, x in ipairs(s.levels) do l[#l + 1] = H.colored(x.name) .. " (+" .. x.n .. ")" end
        if #l > 0 then lines[#lines + 1] = "|cff" .. A .. "Most levels:|r " .. table.concat(l, ", ") end
        if s.hunter and s.hunter.name then lines[#lines + 1] = "|cff" .. A .. "Bounty Hunter:|r " .. H.colored(s.hunter.name) end
        cy = cy + words(table.concat(lines, "\n"), 16, cy, IW, 13, IVORY) + 8
        if b.body ~= "" then cy = cy + words(B.PrettyBody(b.body, A), 16, cy, IW, 13, IVORY) + 8 end
    elseif b.body ~= "" then
        local col = (b.kind == "breaking" and CREAM) or IVORY
        cy = cy + words(B.PrettyBody(b.body, A), 16, cy, IW, b.kind == "breaking" and 14 or 13, col, b.kind == "lore" and "italic" or "serif") + 8
    end

    -- what the other kinds add under the words
    if b.kind == "poll" then
        local p = b.samplePoll or B:PollOf(b)
        if not p then cy = cy + words("The poll is gone.", 16, cy, IW, 12, SOFT, "italic") + 6
        else
            cy = cy + words(tostring(p.question), 16, cy, IW, 14, CREAM, "serif") + 10
            local P = GuildOS.Polls
            local closed = P and P.IsClosed and P:IsClosed(p)
            local counts, total, mine = {}, 0, nil
            local myKey = GuildOS.GetPlayerKey and GuildOS:GetPlayerKey(me(), GetRealmName and GetRealmName() or "") or me()
            for k, opt in pairs(p.votes or {}) do counts[opt] = (counts[opt] or 0) + 1; total = total + 1; if k == myKey then mine = opt end end
            if p.counts then for i2, c2 in ipairs(p.counts) do counts[i2] = c2; total = total + c2 end end
            local show = not p.hideResults or closed or mine ~= nil
            local labW = math.floor(IW * 0.36)
            local barW = IW - labW - 90
            for i, o in ipairs(p.options or {}) do
                local c = counts[i] or 0
                local pct = total > 0 and (c / total) or 0
                T(f, (mine == i and "|cfffacc6b> |r" or "") .. tostring(o), 16, cy + 2, labW - 6, 13, mine == i and GOLD or IVORY, "serif"):SetWordWrap(false)
                local bg = f:CreateTexture(nil, "ARTWORK")
                bg:SetTexture(WHITE); bg:SetVertexColor(1, 1, 1, 0.06)
                bg:SetPoint("TOPLEFT", 16 + labW, -(cy + 3)); bg:SetSize(barW, 14)
                if show and c > 0 then
                    local bar = f:CreateTexture(nil, "OVERLAY")
                    bar:SetTexture(WHITE); bar:SetVertexColor(acc[1] * 0.85, acc[2] * 0.7, acc[3] * 0.4, 0.95)
                    bar:SetPoint("TOPLEFT", 16 + labW, -(cy + 3)); bar:SetSize(math.max(2, math.floor(barW * pct)), 14)
                end
                T(f, show and (c .. " (" .. math.floor(pct * 100 + 0.5) .. "%)") or "", -16, cy + 2, 80, 12, SOFT, "serif", "RIGHT")
                if not closed and P and P.Vote and not b.sample and not b.preview then
                    local hb = CreateFrame("Button", nil, f)
                    hb:SetPoint("TOPLEFT", 12, -cy); hb:SetSize(IW + 8, 20)
                    hb:SetScript("OnClick", function() P:Vote(p.id, i); H.refresh() end)
                    hb:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Vote: " .. tostring(o), 1, 0.82, 0.3); GameTooltip:Show() end)
                    hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
                end
                cy = cy + 24
            end
            cy = cy + 4
            cy = cy + words("Total votes: " .. total .. (closed and "  \194\183  Voting is closed." or "  \194\183  Click an option to vote."), 16, cy, IW, 12, SOFT, "italic") + 6
        end
    elseif b.kind == "puzzle" then
        if b.prize then cy = cy + words("|cff" .. A .. "Prize:|r " .. b.prize, 16, cy, IW, 13, IVORY) + 6 end
        local wins = B:Winners(b.id)
        if #wins > 0 then
            local names = {}
            for i, x in ipairs(wins) do names[i] = i .. ". " .. H.colored(x.name) end
            cy = cy + words("|cff" .. A .. "Solved by:|r " .. table.concat(names, "   "), 16, cy, IW, 13, IVORY) + 6
        end
        if b.sol then cy = cy + words("|cff" .. A .. "The answer:|r " .. b.sol, 16, cy, IW, 13, CREAM, "serifBold") + 8
        elseif b.sample then cy = cy + words("Guess right in the paper. The first three correct answers win!", 16, cy, IW, 12, SOFT, "italic") + 6
        elseif not b.ans then cy = cy + words("No answer set yet.", 16, cy, IW, 12, SOFT, "italic") + 6
        elseif state == "live" then
            local g = B:MyGuess(b.id)
            if g and g.ok then cy = cy + words("|cff7fd28aYou solved it!|r", 16, cy, IW, 13, GREEN, "serifBold") + 8
            elseif g and (g.n or 0) >= B.GUESS_MAX then cy = cy + words("That's all your guesses for this one.", 16, cy, IW, 12, SOFT, "italic") + 6
            else
                local left = B.GUESS_MAX - ((g and g.n) or 0)
                local bw = math.min(300, IW - 140)
                local e = H.box(f, bw, 16, cy, "Your answer", "pz" .. b.id, 60)
                btn(f, "Guess (" .. left .. ")", 120, bw + 24, cy, function()
                    local ok, res = B:Guess(b.id, e:GetText())
                    if not ok then GuildOS:Print(res) else
                        GuildOS:Print(res and "|cff7fd28aRight! You solved the Puzzle Corner.|r" or "Not quite. Try again!")
                        H.ui.drafts["pz" .. b.id] = ""
                    end
                    e:ClearFocus(); H.refresh()
                end, false, "gold", 26)
                cy = cy + 32
                cy = cy + words("The first " .. B.WINNERS .. " right answers win.", 16, cy, IW, 11, SOFT, "italic") + 6
            end
        end
    elseif b.kind == "classifieds" or b.kind == "letters" then
        local any = false
        for _, e in ipairs(b.items or {}) do
            local line, who = B:ItemText(e)
            if line then
                any = true
                cy = cy + words(line .. (who and ("\n|cff8f8a7e" .. tostring(who) .. "|r") or ""), 16, cy, IW, 13, IVORY) + 8
                if e.r then cy = cy + words("|cff" .. A .. "Editor:|r " .. e.r, 30, cy, IW - 14, 12, CREAM, "italic") + 8 end
            end
        end
        if not any and not b.sample then cy = cy + words(b.kind == "letters" and "No letters printed yet." or "Nothing picked yet.", 16, cy, IW, 12, SOFT, "italic") + 6 end
        if b.kind == "classifieds" then cy = cy + words("Post your ad on the Classifieds tab!", 16, cy, IW, 12, acc, "italic") + 6 end
    elseif b.kind == "alliance" then
        for _, p in ipairs(B:AllianceLines(3)) do
            cy = cy + words("\226\128\162 " .. p.text .. ((p.guild or p.by) and ("  |cff8f8a7e(" .. tostring(p.guild or p.by) .. ")|r") or ""), 16, cy, IW, 12, IVORY) + 4
        end
    end

    -- reactions
    if b.kind ~= "breaking" and state == "live" then
        local counts, _, mine = N:Reactions(b.id)
        local rx = 16
        for _, r in ipairs(N.REACTS) do
            local lbl = r.text .. ((counts[r.key] or 0) > 0 and (" " .. counts[r.key]) or "")
            local _, cw = chip(f, lbl, mine == r.key, rx, cy, function() N:React(b.id, r.key); H.refresh() end)
            rx = rx + (cw or 80) + 4
            if rx > w - 90 then break end
        end
        cy = cy + 32
    end
    -- edit mode: the block's own bar
    if editMode then
        local x = 16
        local function b2(lbl, wd, fn, gold)
            if x + wd > w - 10 then x = 16; cy = cy + 26 end
            btn(f, lbl, wd, x, cy, fn, false, gold and "gold" or nil, 22); x = x + wd + 4
        end
        if boss then
            b2("Edit", 56, function() U.Editor(b, nil, H.refresh) end, true)
            b2("Up", 42, function() B:Move(b.id, -1); H.refresh() end)
            b2("Down", 52, function() B:Move(b.id, 1); H.refresh() end)
            local nextW = U.NEXT_WIDTH[b.w or "full"] or "full"
            b2("Make " .. U.WIDTH_SHORT[nextW], 90, function() B:SetWidth(b.id, nextW); H.refresh() end)
            b2("Take down", 90, function() B:SetState(b.id, "hidden"); H.refresh() end)
        elseif B:MayPropose(b) then
            b2("Propose an edit", 130, function() U.Editor(b, nil, H.refresh) end, true)
        end
        cy = cy + 26
        if b.pend then cy = cy + words("|cfffacc6bEdit waiting for approval|r", 16, cy, IW, 11, GOLD, "italic") + 4 end
    end
    -- the byline, pinned to the bottom right
    local by = byline(b)
    if by then
        local fs = f:CreateFontString(nil, "OVERLAY")
        font(fs, 13, "italic"); fs:SetTextColor(acc[1], acc[2], acc[3]); fs:SetJustifyH("RIGHT")
        fs:SetPoint("BOTTOMRIGHT", -16, 12); fs:SetWidth(IW)
        fs:SetText("- " .. by)
        cy = cy + 22
    end
    return cy + 10
end

-- The card (dark navy, a gold edge; crimson for Breaking News). U.ART_FRAMES: the painted frames
-- (Media\gzc_card, gzc_break) once they are in.
U.ART_FRAMES = true
local function blockFrame(parent, x, y, w, kind)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetPoint("TOPLEFT", x, -y); f:SetWidth(w)
    if U.ART_FRAMES then
        U.Nine(f, MEDIA .. (kind == "breaking" and "gzc_break" or "gzc_card"), 0.2, 30)
    else
        f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        if kind == "breaking" then
            f:SetBackdropColor(0.20, 0.04, 0.05, 0.96); f:SetBackdropBorderColor(0.85, 0.30, 0.22, 1)
        else
            f:SetBackdropColor(0.035, 0.06, 0.10, 0.95); f:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.85)
        end
        -- a second gold line inside, like a frame
        local inner = CreateFrame("Frame", nil, f, "BackdropTemplate")
        inner:SetPoint("TOPLEFT", 3, -3); inner:SetPoint("BOTTOMRIGHT", -3, 3)
        inner:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
        inner:SetBackdropBorderColor(kind == "breaking" and 0.85 or 0.72, kind == "breaking" and 0.30 or 0.55, kind == "breaking" and 0.22 or 0.25, 0.3)
    end
    return f
end

U.DrawBlock, U.BlockFrame = drawBlock, blockFrame

----------------------------------------------------------------------
-- The front page
----------------------------------------------------------------------
-- The weeks that have something live, oldest first (this week always counts).
function U.LiveWeeks()
    local d, seen, out = B:DB(), {}, {}
    local cur = tostring(N.WeekKey())
    seen[cur] = true; out[1] = cur
    for _, b in pairs(d and d.blocks or {}) do
        if b.kind ~= "meta" and B.State(b) == "live" and b.wk and not seen[b.wk] then seen[b.wk] = true; out[#out + 1] = b.wk end
    end
    table.sort(out, function(a, c) return (tonumber(a) or 0) < (tonumber(c) or 0) end)
    return out
end

-- A sample issue, to see the page before anything is written. Never saved or sent.
function U.SampleBlocks()
    local function s(kind, w, title, body, by, extra)
        local b = { id = "sample:" .. kind, kind = kind, w = w, title = title, body = body, by = by, st = "sample", sample = true }
        for k, v in pairs(extra or {}) do b[k] = v end
        return b
    end
    return {
        s("recap", "wide", "Blackrock Depths - Full Clear", "Duration: 1h 42m\nDeaths: 0\nBosses: 10/10\n\nA strong showing from the Outlaws as we carved through the depths of Blackrock. Clean pulls, tight coordination and zero deaths on the final stretch.\n\nKey highlights:\n- Emperor Dagran Thaurissan down in 1 pull.\n- Excellent CC and cleave control.\n- Smoothest run yet!\n\nLoot highlights:\n- Core Hound Tooth\n- Dark Iron Leggings\n- Heart of the Mountain", "War Correspondent Kael"),
        s("bounty", "third", "", "The following Outlaws were hunted, tracked and brought in for a reward.\n\nBounties this week:\n- Lieutenant Fangor / Stranglethorn Vale / 25g\n- Mazzranache / Swamp of Sorrows / 40g\n- Deathguard Simmer / Western Plaguelands / 30g", "War Correspondent Kael"),
        s("breaking", "side", "Alliance Dispatch", "Reinforcements have arrived in Stormwind as tensions rise along the cliffs of Arathi.", nil),
        s("event", "side", "Saturday Raid Night", "When: Sat 7:00 PM server\nWhere: Onyxia's Lair\n\nAll Outlaws welcome. Bring consumes!", "Officer Note"),
        s("classifieds", "side", "", "[WTS] Rhok'delar Bow, 600g OBO. Whisper Fenris\n[WTB] Flask of the Titans, need 3. Whisper Lyra\n[LFM] Healer for ZG, Friday 7 PM. Whisper Kael", nil),
        s("news", "side", "Bank Tab 3 Is Open", "Mats for the Molten Core push go in tab 3. Ask an officer before taking anything out.", "Reporter Lyra"),
        s("puzzle", "side", "Riddle of the Depths", "I have cities, but no houses. I have mountains, but no trees. I have water, but no fish. What am I?", "Puzzle Master Ziv", { prize = "50g" }),
        s("spotlight", "quarter", "", "Q: What's your favourite thing about the guild?\nA: The people. Whether it's raiding, questing or just goofing around in Ironforge, someone always has your back.", "Reporter Lyra"),
        s("highlights", "quarter", "", "- Epic Save in BRD: Korrin's last-second intervene saved the run!\n- Guild Spirit: Huge turn-out for the Hillsbrad clean-up event.\n- First Time Clear: Congrats to the team on their smooth BRD clear!", "Reporter Lyra"),
        s("joke", "quarter", "", "Why did the rogue bring a ladder to the raid?\n\nPunchline: Because he heard the loot was in a higher tier.", "Lore Keeper Vhal"),
        s("poll", "quarter", "", "", nil, { samplePoll = { question = "What should we tackle next as a guild?", options = { "Zul'Gurub", "Molten Core", "AQ20", "Other (tell us!)" }, counts = { 8, 6, 4, 2 } } }),
        s("lore", "half", "The Night the Bridge Fell", "They came at dusk, horde upon horde, black banners on the wind. Outnumbered and low on arrows, the Outlaws did the only thing outlaws do best: they made the ground itself their weapon.\n\nWith fire on the planks and courage in their hearts, they sent the invaders to the river below. The bridge was gone, but the legend of that night lives on.", "Lore Keeper Vhal"),
        s("screenshot", "half", "Caught in the Act!", "Taken by: Kael\nWhere: Blackrock Depths\n\nTrying to look innocent after pulling extra mobs...", nil),
    }
end

function U.Front(H, y, W)
    local ui = H.ui
    local cur = tostring(N.WeekKey())
    local weeks = U.LiveWeeks()
    local week = ui.frontWeek and tostring(ui.frontWeek) or cur
    local idx
    for i, wk in ipairs(weeks) do if wk == week then idx = i end end
    if not idx then week, ui.frontWeek = cur, nil; for i, wk in ipairs(weeks) do if wk == cur then idx = i end end end
    local isCur = week == cur
    local team = N:IsTeam()
    local live = B:Issue(week)
    local sample = false
    if #live == 0 and team and isCur and ui.sample then live, sample = U.SampleBlocks(), true end
    if not team then ui.sample = nil end
    local theme = B:Theme(week)
    local acc = theme.accent
    local child = H.child
    local x0 = 8

    -- The issue line under the masthead: the issue, its week, the guild; the theme on the right.
    local head = CreateFrame("Frame", nil, child)
    head:SetPoint("TOPLEFT", x0, -y); head:SetSize(W, 38)
    U.Nine(head, MEDIA .. "gzc_inset", 0.06, 8)
    local ws = tonumber(week) or 0
    local wkTxt = (date("%b %d", ws):gsub(" 0", " ")) .. " - " .. (date("%b %d, %Y", ws + 6 * 86400):gsub(" 0", " "))
    local guild = (GetGuildInfo and GetGuildInfo("player")) or "Eastern Kingdoms Outlaws"
    H.T(head, "Issue #" .. (idx or #weeks) .. "   \226\151\134   Week of " .. wkTxt .. "   \226\151\134   " .. guild, 0, 11, W, 14, CREAM, "serif", "CENTER")
    local thIcon = (theme.key == "winterveil" and (MEDIA .. "gzk_snow")) or (theme.icon and (MEDIA .. theme.icon)) or nil
    local tfs = H.T(head, "Theme: |cffece3cf" .. theme.text .. "|r", -14, 11, nil, 14, acc, "serifBold", "RIGHT")
    if thIcon then
        local ti = head:CreateTexture(nil, "ARTWORK")
        ti:SetTexture(thIcon); ti:SetSize(22, 22)
        if tfs and tfs.GetObjectType then ti:SetPoint("RIGHT", tfs, "LEFT", -8, 0) else ti:SetPoint("RIGHT", head, "RIGHT", -180, 0) end
    end
    if team and isCur and #B:Issue(week) > 0 then
        H.btn(head, ui.editMode and "Done editing" or "Edit mode", 110, 8, 6, function() ui.editMode = not ui.editMode; H.refresh() end, false, ui.editMode and "gold" or nil, 26)
    end
    y = y + 46

    if sample then
        local bar = CreateFrame("Frame", nil, child)
        bar:SetPoint("TOPLEFT", x0, -y); bar:SetSize(W, 40)
        U.Nine(bar, MEDIA .. "gzc_inset", 0.06, 8)
        H.T(bar, "|cfffacc6bSample preview.|r Made-up content to show the layout. Nothing here is saved, and only you can see it.", 16, 12, W - 200, 13, IVORY, "italic")
        H.btn(bar, "Close preview", 140, -8, 7, function() ui.sample = nil; H.refresh() end, true, "gold", 26)
        y = y + 48
    end

    if #live == 0 then
        -- An empty week: say so properly, and give the team a way in.
        local f = blockFrame(child, x0, y, W, "story")
        local q = f:CreateTexture(nil, "ARTWORK")
        q:SetTexture(MEDIA .. "gazette_quill"); q:SetSize(84, 84); q:SetPoint("TOPLEFT", 34, -30)
        if isCur and team then
            H.T(f, "This week's Gazette hasn't been written yet.", 140, 34, W - 180, 20, GOLD, "serifBold")
            H.T(f, "Build it on the Issue Builder tab and set blocks live, and they fill this page as a newspaper grid. Want to see how it will look first? Open the sample preview.", 140, 66, W - 180, 13, IVORY, "serif")
            H.btn(f, "Open Issue Builder", 180, 140, 104, function() ui.tab = "layout"; H.refresh() end, false, "gold", 30)
            H.btn(f, "Preview a sample issue", 210, 330, 104, function() ui.sample = true; ui.editMode = false; H.refresh() end, false, nil, 30)
        elseif isCur then
            H.T(f, "This week's edition is on its way.", 140, 40, W - 180, 20, GOLD, "serifBold")
            H.T(f, "Check back soon. Got a story? Send it in on the Tip Line!", 140, 72, W - 180, 13, IVORY, "serif")
            H.btn(f, "Send a tip", 140, 140, 100, function() ui.tab = "tips"; H.refresh() end, false, "gold", 30)
        else
            H.T(f, "Nothing was printed this week.", 140, 50, W - 180, 18, GOLD, "serifBold")
        end
        f:SetHeight(150)
        y = y + 160
    else
        if isCur and not sample then N:MarkRead(week) end
        local gap = 10
        local editMode = ui.editMode and isCur and not sample
        -- The side column: blocks set to "Side" stack down the right; the rest fill rows beside it.
        local side, main = {}, {}
        for _, b in ipairs(live) do if b.w == "side" then side[#side + 1] = b else main[#main + 1] = b end end
        local sideW = #side > 0 and math.floor(W * 0.27) or 0
        local MW = W - (sideW > 0 and (sideW + gap) or 0)
        local y0 = y
        if sideW > 0 then
            local sy = y
            for _, b in ipairs(side) do
                local f = blockFrame(child, x0 + MW + gap, sy, sideW, b.kind)
                local h = drawBlock(H, f, b, sideW, acc, editMode)
                f:SetHeight(h)
                side.last, side.lastTop = f, sy
                sy = sy + h + gap
            end
            side.bottom = sy
        end
        -- rows in twelfths: a block joins the row while it fits; the row's cards share its height
        local rows, row, used = {}, {}, 0
        for _, b in ipairs(main) do
            local u = U.WIDTH_UNITS[b.w or "full"] or 12
            if used + u > 12 and #row > 0 then rows[#rows + 1] = row; row, used = {}, 0 end
            row[#row + 1] = { b = b, u = u }; used = used + u
        end
        if #row > 0 then rows[#rows + 1] = row end
        for _, r in ipairs(rows) do
            local sum = 0
            for _, c in ipairs(r) do sum = sum + c.u end
            -- once the side column has ended, a row takes the whole width
            local RW = (side.bottom and y >= side.bottom - gap) and W or MW
            local avail = RW - gap * (#r - 1)
            local x, maxH, frames = x0, 0, {}
            for i, c in ipairs(r) do
                local cw = (i == #r) and (x0 + RW - x) or math.floor(avail * c.u / sum)
                local f = blockFrame(child, x, y, cw, c.b.kind)
                local h = drawBlock(H, f, c.b, cw, acc, editMode)
                frames[#frames + 1] = f
                if h > maxH then maxH = h end
                x = x + cw + gap
            end
            for _, f in ipairs(frames) do f:SetHeight(maxH) end
            if RW == MW then side.narrowEnd = y + maxH end
            y = y + maxH + gap
        end
        -- the side column's last card reaches down to the last row beside it, so no gap is left under it
        if side.last and side.narrowEnd and side.narrowEnd > side.bottom - gap then
            side.last:SetHeight(side.narrowEnd - side.lastTop)
        end
        if side.bottom and side.bottom > y then y = side.bottom end
        if y == y0 then y = y + gap end
    end

    -- The foot: back and forward through the issues, and who put this one out.
    local prev, nxt = weeks[(idx or 1) - 1], weeks[(idx or 1) + 1]
    local d = N:DB()
    local iss = d and d.issues and d.issues[week]
    local who, at
    if iss then who, at = iss.by, iss.at
    elseif not sample then
        for _, b in ipairs(live) do
            local t = b.edAt or b.at0 or 0
            if not at or t > at then at, who = t, b.mb or b.edBy or b.by end
        end
    end
    if prev or nxt or at then
        local foot = CreateFrame("Frame", nil, child)
        foot:SetPoint("TOPLEFT", x0, -y); foot:SetSize(W, 46)
        U.Nine(foot, MEDIA .. "gzc_inset", 0.06, 8)
        local function arrowBtn(label, x, right, gold, icon, fn)
            local b2 = H.btn(foot, label, 180, x, 8, fn, right, gold and "gold" or nil, 30)
            local at2 = b2 and b2.CreateTexture and b2:CreateTexture(nil, "OVERLAY")
            if at2 then at2:SetTexture(MEDIA .. icon); at2:SetSize(16, 16); at2:SetPoint(right and "RIGHT" or "LEFT", b2, right and "RIGHT" or "LEFT", right and -10 or 10, 0) end
        end
        if prev then arrowBtn("Previous Issue", 8, false, false, "gzk_left", function() ui.frontWeek = prev; ui.editMode = false; ui.sample = nil; H.refresh() end) end
        if nxt then arrowBtn(nxt == cur and "This Week's Issue" or "Next Issue", -8, true, true, "gzk_right", function() ui.frontWeek = (nxt ~= cur) and nxt or nil; H.refresh() end) end
        if at then
            local txt = ((iss and "Published: ") or "Last updated: ") .. (date("%b %d, %Y", at):gsub(" 0", " ")) .. (who and (" by " .. who) or "")
            local fs = H.T(foot, "|T" .. MEDIA .. "gzk_column:18:18:0:0|t  " .. txt, 0, 15, W, 14, CREAM, "serif", "CENTER")
        end
        y = y + 54
    end
    return y
end

----------------------------------------------------------------------
-- The Issue Builder tab (it was called Layout)
----------------------------------------------------------------------
local STATE_COL = { draft = SOFT, sched = { 0.55, 0.75, 1.0 }, live = GREEN, hidden = { 0.55, 0.50, 0.45 } }

function U.Desk(H, y, W)
    local ui = H.ui
    local T, btn, rule, card, done = H.T, H.btn, H.rule, H.card, H.done
    local boss = B:IsBoss()
    local week = N.WeekKey()
    local wait = boss and B:Waiting() or {}
    local all = B:Issue(week, true)
    local live = #B:Issue(week)
    local th = B:Theme(week)

    -- A button that can be greyed out (the UI's own buttons take Disable).
    local function setOn(b, on)
        if not b then return end
        pcall(function() if on then b:Enable() else b:Disable() end end)
        pcall(function() b:SetAlpha(on and 1 or 0.45) end)
    end
    local function tip(b, title, text)
        if not (b and b.HookScript) then return end
        b:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(title, 1, 0.82, 0.3); if text then GameTooltip:AddLine(text, 1, 1, 1, true) end; GameTooltip:Show() end)
        b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function icon(parent, file, size, x, yy, a)
        local t = parent:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. file); t:SetSize(size, size); t:SetPoint("TOPLEFT", x, -yy)
        if a then t:SetAlpha(a) end
        return t
    end
    -- A numbered ring: gold when it is the step you are on.
    local function ring(parent, n, x, yy, on)
        local r = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        r:SetSize(30, 30); r:SetPoint("TOPLEFT", x, -yy)
        r:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        if on then r:SetBackdropColor(0.45, 0.30, 0.08, 1) else r:SetBackdropColor(0.05, 0.07, 0.12, 1) end
        r:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], on and 1 or 0.6)
        T(r, tostring(n), 0, 6, 30, 15, on and CREAM or GOLD, "serifBold", "CENTER")
        return r
    end
    -- A darker box inside a section, for the step's content. Its height is set by fit().
    local function inner(parent, x, yy, w)
        local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        b:SetPoint("TOPLEFT", x, -yy); b:SetWidth(w)
        b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        b:SetBackdropColor(0.02, 0.03, 0.06, 0.55)
        b:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.35)
        return b
    end
    local function fit(b, h) b:SetHeight(h); return h end

    -- Each step: its number, name and what it does on the left; its content on the right.
    -- Narrow windows stack the two.
    local narrow = W < 860
    local LW = narrow and (W - 36) or math.max(220, math.min(300, math.floor(W * 0.24)))
    local function section(num, title, desc)
        local f = card(8, y, W, "", nil)
        local tx = 18
        if num then ring(f, num, 18, 16, false); tx = 58 end
        T(f, title, tx, 19, LW - tx, 18, GOLD, "serifBold")
        local d = T(f, desc, 18, 60, LW - 18, 13, IVORY, "serif")
        local dh = (d.GetStringHeight and d:GetStringHeight()) or 0
        if type(dh) ~= "number" or dh < 16 then dh = 48 end
        local leftH = 60 + dh + 18
        local cx, ctop, cw
        if narrow then cx, ctop, cw = 18, leftH, W - 36
        else
            cx, ctop, cw = LW + 34, 18, W - LW - 52
            local v = f:CreateTexture(nil, "ARTWORK")
            v:SetTexture(WHITE); v:SetVertexColor(0.72, 0.55, 0.25, 0.3)
            v:SetPoint("TOPLEFT", LW + 16, -18); v:SetPoint("BOTTOMLEFT", LW + 16, 18); v:SetWidth(1)
        end
        return f, cx, ctop, cw, leftH
    end
    local function close(f, leftH, bottom)
        local h = math.max(leftH, bottom) + 4
        return done(f, y, h)
    end

    ------------------------------------------------------------------
    -- Welcome, and the four steps as a path (Editors)
    ------------------------------------------------------------------
    local step = (#wait > 0 and 2) or ((#all == 0 or live == 0) and 1) or 4
    if boss then
        local f = card(8, y, W, "", nil)
        icon(f, "row_glyph_scroll", 40, 18, 14)
        local steps = {
            { "Build", #all == 0 and "|cffff7a5anothing yet|r" or (#all .. " block" .. (#all == 1 and "" or "s")) },
            { "Approve", #wait > 0 and ("|cfffacc6b" .. #wait .. " waiting|r") or "|cff7fd28anothing waiting|r" },
            { "Theme", th.text },
            { "Get It Out", live == 0 and "|cffff7a5anothing live yet|r" or ("|cff7fd28a" .. live .. " live|r") },
        }
        local SW = 150
        local pathW = SW * #steps
        local below = W - 80 - pathW < 320
        T(f, "Welcome to the Issue Builder. Follow the four steps to create and publish this week's Gazette.", 70, 20, below and (W - 90) or (W - 100 - pathW), 13, GOLD, "serif")
        local px, py = below and 70 or (W - 18 - pathW), below and 52 or 14
        for i, st in ipairs(steps) do
            local x = px + (i - 1) * SW
            ring(f, i, x, py, i == step)
            T(f, st[1], x + 38, py + 2, SW - 50, 14, i == step and GOLD or IVORY, "serif")
            T(f, st[2], x + 38, py + 20, SW - 50, 11, SOFT, "serif"):SetWordWrap(false)
            if i < #steps then T(f, "--", x + SW - 22, py + 6, nil, 13, SOFT, "serif") end
        end
        y = done(f, y, (below and py or 14) + 48)
    end

    ------------------------------------------------------------------
    -- 1  Build the issue
    ------------------------------------------------------------------
    do
        local kinds = B:KindsFor()
        local tpls = B:Templates()
        local canAdd = #kinds > 0 or boss
        local desc
        if boss then desc = "Add, order and edit blocks to build this week's front page. Use Up and Down to reorder, and the size button (Full, 2/3, Half, 1/3) to change how wide a block is. Or edit in place on the front page with Edit mode."
        elseif canAdd then desc = "Your steps: 1 write a draft, 2 Send for approval, 3 the Editor sets it live."
        else desc = "Your role doesn't write blocks of its own. You can still propose edits in Edit mode." end
        local f, cx, ctop, cw, leftH = section(boss and 1 or nil, "Build the Issue", desc)
        local cy = ctop

        local shownList = {}
        for _, b in ipairs(all) do
            if boss or B.sameName(b.by, me()) or B:MayPropose(b) then shownList[#shownList + 1] = b end
        end

        if boss and #shownList == 0 then
            -- The empty state: a nudge, the easy starts, and where the blocks will show.
            local sideW = narrow and 0 or 220
            local mw = cw - (sideW > 0 and (sideW + 14) or 0)
            local box = inner(f, cx, cy, mw)
            icon(box, "gazette_quill", 56, 18, 18)
            T(box, "Your Gazette is waiting to be written!", 90, 20, mw - 110, 17, GOLD, "serifBold")
            T(box, "Start with a Raid Recap or Bounty Roundup, or add your own announcement.", 90, 48, mw - 110, 13, IVORY, "serif")
            local x = 90
            local ab = btn(box, "+ Add a block", 150, x, 92, function() U.AddBlock(H.refresh) end, false, "gold", 26); x = x + 158
            tip(ab, "Add a block", "Opens the full list: stories, briefs, polls, puzzles, classifieds and more.")
            for _, name in ipairs({ "Raid Recap", "Bounty Roundup" }) do
                for _, t in ipairs(tpls) do
                    if t.name == name then
                        local bw = #name * 8 + 40
                        btn(box, name, bw, x, 92, function() U.Editor(nil, t, function() H.refresh() end) end, false, nil, 26)
                        x = x + bw + 8
                    end
                end
            end
            local bh = fit(box, 134)
            if sideW > 0 then
                local sx = cx + mw + 14
                icon(f, "row_glyph_quill", 32, sx + (sideW - 32) / 2, cy + 14, 0.7)
                T(f, "No blocks yet", sx, cy + 54, sideW, 16, CREAM, "serifBold", "CENTER")
                T(f, "Add blocks to see and reorder them here.", sx, cy + 80, sideW, 12, SOFT, "serif", "CENTER")
            end
            cy = cy + bh
        else
            local box = inner(f, cx, cy, cw)
            local by = 14
            if canAdd then
                btn(box, "+ Add a block", 170, 14, by, function() U.AddBlock(H.refresh) end, false, "gold", 26)
                btn(box, ui.howOpen and "Hide the how-to" or "How do I add a block?", 190, 192, by, function() ui.howOpen = not ui.howOpen; H.refresh() end, false, nil, 26)
                by = by + 38
            end

            if #shownList > 0 then
                T(box, "This week's blocks, top of the page first", 14, by, nil, 14, GOLD, "serifBold"); by = by + 26
            end
            local textW = math.max(160, cw - 570)
            for _, b in ipairs(shownList) do
                local mine = B.sameName(b.by, me())
                local st = b.st
                local sc = STATE_COL[B.State(b)] or SOFT
                local stTxt = (B.STATES[st] or st) .. ((st == "sched" and b.at) and (": " .. when(b.at)) or "") .. (b.rq and ", sent for approval" or "") .. (b.pend and ", edit waiting" or "")
                T(box, "|cff" .. hex(GOLD) .. (B.KIND_TEXT[b.kind] or b.kind) .. "|r  " .. (b.title ~= "" and b.title or (b.cname or "(no headline)")), 14, by + 2, textW, 14, CREAM, "serif"):SetWordWrap(false)
                T(box, "|cff" .. hex(sc) .. stTxt .. "|r  |cff8f8a7e\194\183  " .. (B.WIDTHS[b.w] or "") .. "  \194\183  by " .. tostring(b.by) .. "|r", 14, by + 22, textW, 12, SOFT, "serif"):SetWordWrap(false)
                local x = cw - 550
                local function bb(lbl, wd, fn, gold)
                    btn(box, lbl, wd, x, by + 4, fn, false, gold and "gold" or nil, 22); x = x + wd + 4
                end
                if boss then
                    bb("Edit", 50, function() U.Editor(b, nil, H.refresh) end, true)
                    bb("Up", 38, function() B:Move(b.id, -1); H.refresh() end)
                    bb("Down", 48, function() B:Move(b.id, 1); H.refresh() end)
                    local nextW = U.NEXT_WIDTH[b.w or "full"] or "full"
                    bb(U.WIDTH_SHORT[nextW], 50, function() B:SetWidth(b.id, nextW); H.refresh() end)
                    if B.State(b) ~= "live" then bb("Live", 44, function() B:SetState(b.id, "live"); H.refresh() end, true) end
                    if st ~= "draft" then bb("Draft", 50, function() B:SetState(b.id, "draft"); H.refresh() end) end
                    if st ~= "hidden" then bb("Hide", 44, function() B:SetState(b.id, "hidden"); H.refresh() end) end
                    bb("Hist " .. #(b.hist or {}), 62, function() ui.histOpen = (ui.histOpen ~= b.id) and b.id or nil; H.refresh() end)
                elseif mine and st == "draft" then
                    bb("Edit", 50, function() U.Editor(b, nil, H.refresh) end, true)
                    if not b.rq then bb("Send for approval", 140, function() B:Submit(b.id); GuildOS:Print("Sent to the Editor for approval."); H.refresh() end, true) end
                    bb("Remove", 66, function() B:Remove(b.id); H.refresh() end)
                elseif B:MayPropose(b) then
                    bb("Propose an edit", 130, function() U.Editor(b, nil, H.refresh) end, true)
                end
                by = by + 46
                -- the Editor's extras for some kinds
                if boss and b.kind == "puzzle" then
                    local wins = B:Winners(b.id)
                    T(box, string.format("Answer %s  \194\183  %d solved%s", b.ans and "set" or "|cffff7a5anot set|r", #wins, b.sol and ("  \194\183  revealed: " .. b.sol) or ""), 32, by - 4, cw - 360, 12, SOFT, "italic")
                    if not b.sol then
                        btn(box, "Reveal the answer", 150, -14, by - 8, function()
                            if GuildOS.EKO and GuildOS.EKO.TextPopup then
                                GuildOS.EKO:TextPopup("Reveal the answer", "Type the answer to print under the puzzle. Guessing closes.", "", function(t)
                                    if t and t ~= "" then B:Reveal(b.id, t); H.refresh() end
                                end)
                            end
                        end, true, nil, 22)
                    end
                    by = by + 22
                end
                if boss and b.kind == "letters" then
                    for li, e in ipairs(b.items or {}) do
                        local line, who = B:ItemText(e)
                        if line then
                            T(box, "\226\128\162 " .. line:sub(1, 80) .. (e.r and "  |cff7fd28areplied|r" or ""), 32, by, cw - 200, 12, SOFT, "serif"):SetWordWrap(false)
                            btn(box, e.r and "Edit reply" or "Reply", 100, -14, by - 4, function()
                                if GuildOS.EKO and GuildOS.EKO.TextPopup then
                                    GuildOS.EKO:TextPopup("Reply to " .. tostring(who or "the reader"), line, e.r or "", function(t)
                                        local items = {}
                                        for i2, x2 in ipairs(b.items or {}) do items[i2] = { k = x2.k, id = x2.id, r = x2.r } end
                                        items[li].r = (t and t ~= "") and t or nil
                                        B:Save(b.id, { items = items }); H.refresh()
                                    end)
                                end
                            end, true, nil, 22)
                            by = by + 24
                        end
                    end
                end
                if ui.histOpen == b.id then
                    if not b.hist or #b.hist == 0 then T(box, "No earlier versions yet: they're kept when a block that's out is edited.", 32, by - 2, cw - 64, 12, SOFT, "italic"); by = by + 22 end
                    for hi, hh in ipairs(b.hist or {}) do
                        T(box, H.ago(hh.at) .. ", by " .. tostring(hh.by or "?") .. ":  |cffece3cf" .. (hh.t ~= "" and hh.t or "(no headline)") .. "|r  " .. (hh.b:sub(1, 60):gsub("\n", " ")), 32, by, cw - 200, 12, SOFT, "serif"):SetWordWrap(false)
                        btn(box, "Restore", 80, -14, by - 4, function() B:Rollback(b.id, hi); ui.histOpen = nil; GuildOS:Print("Restored."); H.refresh() end, true, nil, 22)
                        by = by + 24
                    end
                end
            end
            if #shownList == 0 then
                T(box, canAdd and "No blocks yet. Press + Add a block above to write your first draft." or "No blocks yet this week.", 14, by, cw - 28, 13, SOFT, "italic"); by = by + 24
            end
            cy = cy + fit(box, by + 6)
        end
        -- How adding a block works, in three steps: shown while the week is empty, or when asked for.
        if canAdd and (#shownList == 0 or ui.howOpen) then
            cy = cy + 14
            local hb = inner(f, cx, cy, cw)
            T(hb, "Add a block to the issue", 14, 12, nil, 15, GOLD, "serifBold")
            local steps = {
                { "Open Add a Block", "Click + Add a block." },
                { "Choose the block", "Pick the one you want: Raid Recap, Poll, Event Reminder and more. Hover one to see what it's for." },
                { "Fill it in", "Fill in the form and click Add Block. It shows up in this week's list, ready to set live." },
            }
            local sw = math.floor((cw - 28) / #steps)
            for i, st in ipairs(steps) do
                local x = 14 + (i - 1) * sw
                ring(hb, i, x, 40, false)
                T(hb, st[1], x + 40, 42, sw - 52, 14, CREAM, "serifBold")
                T(hb, st[2], x + 40, 62, sw - 52, 12, SOFT, "serif")
                if i < #steps then T(hb, "--", x + sw - 18, 46, nil, 13, SOFT, "serif") end
            end
            cy = cy + fit(hb, 110)
        end
        y = close(f, leftH, cy + 18)
    end

    ------------------------------------------------------------------
    -- 2  Approve stories (Editors): always shown, empty or not
    ------------------------------------------------------------------
    if boss then
        local f, cx, ctop, cw, leftH = section(2, "Approve Stories", "Review drafts and edits sent in by the team. Nothing reaches readers until you approve it.")
        local box = inner(f, cx, ctop, cw)
        local by
        if #wait == 0 then
            icon(box, "row_glyph_scroll", 48, 18, 16, 0.8)
            T(box, "No stories awaiting approval.", 82, 20, cw - 100, 16, CREAM, "serifBold")
            T(box, "Drafts and edits from reporters will appear here for you to review and approve.", 82, 46, cw - 100, 13, IVORY, "serif")
            by = 86
        else
            by = 14
            T(box, #wait .. " waiting for you", 14, by, nil, 14, GOLD, "serifBold"); by = by + 26
            local textW = math.max(180, cw - 520)
            for _, b in ipairs(wait) do
                local what = b.pend and ("Edit by " .. H.colored(b.pend.by) .. " to") or ("New " .. (B.KIND_TEXT[b.kind] or b.kind) .. " by " .. H.colored(b.by) .. ":")
                T(box, what .. "  |cfffacc6b" .. (b.title ~= "" and b.title or "(no headline)") .. "|r", 14, by + 2, textW, 14, IVORY, "serif"):SetWordWrap(false)
                local preview = b.pend and ("Now: " .. (b.body:sub(1, 70)) .. "   ->   Proposed: " .. (b.pend.b:sub(1, 70))) or b.body:sub(1, 150)
                T(box, (preview:gsub("\n", " ")), 14, by + 22, textW, 12, SOFT, "italic"):SetWordWrap(false)
                local rx = -14
                btn(box, "Reject", 70, rx, by + 4, function() B:Reject(b.id); H.refresh() end, true, nil, 24); rx = rx - 76
                btn(box, "Read it", 76, rx, by + 4, function() U.Editor(b, nil, H.refresh) end, true, nil, 24); rx = rx - 82
                if not b.pend then
                    btn(box, "Schedule", 86, rx, by + 4, function()
                        if GuildOS.EKO and GuildOS.EKO.TextPopup then
                            GuildOS.EKO:TextPopup("Schedule it", "When should it go live? Server time: \"21:00\", \"Sat 21:00\", or \"in 3h\".", "", function(t)
                                local at = U.ParseWhen(t)
                                if not at then GuildOS:Print("Couldn't read that time. Try 21:00, Sat 21:00 or in 3h.") return end
                                B:Approve(b.id, "sched", at); GuildOS:Print("Goes live " .. when(at) .. "."); H.refresh()
                            end)
                        end
                    end, true, nil, 24); rx = rx - 92
                end
                btn(box, b.pend and "Approve edit" or "Approve: live", 120, rx, by + 4, function() B:Approve(b.id, "live"); H.refresh() end, true, "gold", 24)
                by = by + 46
            end
        end
        local bh = fit(box, by + 4)
        y = close(f, leftH, ctop + bh + 18)
    end

    ------------------------------------------------------------------
    -- 3  Issue theme (Editors), with a preview of the masthead colours
    ------------------------------------------------------------------
    if boss then
        local f, cx, ctop, cw, leftH = section(3, "Issue Theme", "Choose this week's seasonal theme. It changes the Gazette masthead colours and the block title accents.")
        local prevW = (not narrow and cw >= 640) and 270 or 0
        local mw = cw - (prevW > 0 and (prevW + 16) or 0)
        local box = inner(f, cx, ctop, mw)
        T(box, "Pick a theme for this week's edition.", 14, 14, mw - 28, 14, CREAM, "serif")
        local x, by = 14, 44
        for _, t in ipairs(B.THEMES) do
            local bw = #t.text * 8 + 34
            if x + bw + 26 > mw - 14 and x > 14 then x = 14; by = by + 36 end
            local sw = box:CreateTexture(nil, "ARTWORK")
            sw:SetTexture(WHITE); sw:SetVertexColor(t.accent[1], t.accent[2], t.accent[3], 1)
            sw:SetSize(14, 14); sw:SetPoint("TOPLEFT", x, -(by + 5))
            btn(box, t.text, bw, x + 20, by, function() B:SetTheme(t.key); H.refresh() end, false, th.key == t.key and "gold" or nil, 24)
            x = x + bw + 30
        end
        by = by + 36
        T(box, "Now: |cffece3cf" .. th.text .. "|r. The colour square shows each theme's accent.", 14, by, mw - 28, 12, SOFT, "italic"); by = by + 24
        local bh = fit(box, by)
        if prevW > 0 then
            local px = cx + mw + 16
            local a = th.accent or GOLD
            T(f, "Preview", px, ctop, nil, 16, GOLD, "serifBold")
            local p = CreateFrame("Frame", nil, f, "BackdropTemplate")
            p:SetPoint("TOPLEFT", px, -(ctop + 28)); p:SetSize(prevW, 62)
            p:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
            p:SetBackdropColor(a[1] * 0.18, a[2] * 0.18, a[3] * 0.22, 1)
            p:SetBackdropBorderColor(a[1], a[2], a[3], 0.9)
            T(p, "The Outlaw Gazette", 0, 8, prevW, 19, a, "serifBold", "CENTER")
            T(p, "News  \194\183  Stories  \194\183  Adventures  \194\183  Our Alliance", 0, 38, prevW, 10, IVORY, "italic", "CENTER")
            T(f, "The masthead and block titles use this colour once it's out.", px, ctop + 100, prevW, 12, SOFT, "serif")
            bh = math.max(bh, 140)
        end
        y = close(f, leftH, ctop + bh + 18)
    end

    ------------------------------------------------------------------
    -- 4  Get it out
    ------------------------------------------------------------------
    if B:IsCourier() then
        local f, cx, ctop, cw, leftH = section(boss and 4 or nil, "Get It Out", "Copy the issue for Discord (each post up to 4,000 characters) and announce it in guild chat so everyone can read it.")
        local okParts, parts = pcall(function() return N:DiscordParts() end)
        parts = okParts and parts or {}
        local cy = ctop
        local cb = btn(f, "Copy for Discord" .. (#parts > 1 and (" (" .. #parts .. " posts)") or ""), 230, cx, cy, function()
            local ps = N:DiscordParts()
            local out = {}
            for i, p in ipairs(ps) do out[#out + 1] = (#ps > 1 and ("===== Post " .. i .. " of " .. #ps .. " (copy one at a time) =====\n") or "") .. p end
            GuildOS:ShowExportPopup("The Outlaw Gazette for Discord" .. (#ps > 1 and (" (" .. #ps .. " posts)") or ""), table.concat(out, "\n\n"), 320)
        end, false, "gold", 32)
        local last = B:LastAnnounced()
        local ab = btn(f, last and "Announce again in guild chat" or "Announce in guild chat", 260, cx + 240, cy, function()
            local ok, why = B:Announce()
            if not ok then GuildOS:Print(why) end
            H.refresh()
        end, false, nil, 32)
        setOn(cb, live > 0); setOn(ab, live > 0)
        cy = cy + 42
        if live == 0 then
            T(f, "Locked: publishing opens once at least one block is live.", cx, cy, cw, 13, { 1.0, 0.62, 0.45 }, "serif"); cy = cy + 22
        end
        T(f, last and ("Announced on this computer " .. H.ago(last) .. ".") or "Not announced yet this week (from this computer).", cx, cy, cw, 12, last and GREEN or SOFT, "italic"); cy = cy + 20
        T(f, "Guild chat gets: |cffece3cf" .. (B:AnnounceLine()) .. "|r", cx, cy, cw, 12, SOFT, "italic"); cy = cy + 20
        y = close(f, leftH, cy + 10)
    end
    return y
end

----------------------------------------------------------------------
-- The Team tab: roles for officers, and the Guild Master's preview of applying
----------------------------------------------------------------------
function U.RolesCard(H, y, W)
    local ui = H.ui
    local T, btn, chips, box, card, done = H.T, H.btn, H.chips, H.box, H.card, H.done
    local officer = GuildOS:IsOfficer()
    local f, cy = card(8, y, W, "Gazette Roles", "Each role owns some kinds of block. Everything a role writes goes to the Editor(s) or the Guild Master for approval.")
    for _, r in ipairs(N.ROLES) do
        local owns = {}
        local set = B.OWNS[r.key] or {}
        for _, k in ipairs(B.KINDS) do if set[k.key] then owns[#owns + 1] = k.text end end
        T(f, "|cff" .. hex(GOLD) .. r.text .. "|r  " .. r.desc .. (#owns > 0 and ("  |cff8f8a7e(" .. table.concat(owns, ", ") .. ")|r") or ""), 18, cy, W - 36, 12, IVORY, "serif"):SetWordWrap(false)
        cy = cy + 20
    end
    if officer then
        H.rule(f, cy + 4); cy = cy + 14
        T(f, "Give a role", 18, cy, nil, 15, GOLD, "serifBold"); cy = cy + 26
        local nb = box(f, 260, 18, cy, "Character name", "roleName", 40)
        cy = cy + 34
        local items = {}
        for _, r in ipairs(N.ROLES) do items[#items + 1] = { key = r.key, text = r.text } end
        cy = chips(f, items, 18, cy, W - 18, function(k) return ui.rolePick == k end, function(k) ui.rolePick = k; H.refresh() end)
        btn(f, "Give " .. (ui.rolePick or "a role"), 220, 18, cy, function()
            if not ui.rolePick then GuildOS:Print("Pick a role first.") return end
            local name = nb:GetText()
            local ok, why = N:SetRole(name, ui.rolePick)
            if not ok and why then GuildOS:Print(why) else GuildOS:Print(name .. " is the Gazette's " .. ui.rolePick .. "."); ui.drafts.roleName = "" end
            nb:ClearFocus(); C_Timer.After(0.3, H.refresh)
        end, false, "gold")
        cy = cy + 36
    end
    if N:IsGM() then
        H.rule(f, cy + 4); cy = cy + 14
        T(f, "Preview applying", 18, cy, nil, 15, GOLD, "serifBold")
        T(f, "See the Apply to Join card as a member does. Nothing is sent.", 190, cy + 3, W - 220, 12, SOFT, "italic")
        cy = cy + 28
        local steps = { { key = "off", text = "Off" }, { key = "form", text = "1. The form" }, { key = "sent", text = "2. After applying" },
            { key = "declined", text = "3. Not accepted" }, { key = "accepted", text = "4. Accepted" } }
        cy = chips(f, steps, 18, cy, W - 18, function(k) return (ui.appPreview or "off") == k end, function(k)
            ui.appPreview = (k ~= "off") and k or nil; H.refresh()
        end)
    end
    return done(f, y, cy)
end

-- The application a preview shows.
function U.PreviewApp()
    local st = N._ui and N._ui.appPreview
    if st == "sent" then return { st = "open", role = "Reporter", from = me(), beats = "raid,new", at = (GetServerTime and GetServerTime() or time()) - 3600 } end
    if st == "declined" then return { st = "declined", role = "Reporter", from = me(), note = "Try a few more weeks of Raids coverage and apply again." } end
    if st == "accepted" then return { st = "accepted", role = "Reporter", from = me() } end
    return nil
end

-- The Now tab's line for live Breaking News.
function U.NowLine()
    local b = B:Breaking()[1]
    if not b then return nil end
    return "|cffff5544Breaking:|r " .. (b.title ~= "" and b.title or b.body):sub(1, 90)
end
