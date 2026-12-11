----------------------------------------------------------------------
-- OutlawOS - the Outlaws' Children's Week tab (May 3 to May 10, 2027): Wish List, Toy Drive, Mentor a Recruit
-- and Storytime (Modules/ChildrensWeek.lua), in the FestKitUI frame.
----------------------------------------------------------------------
local CW = GuildOS.ChildrensWeek
local KU = GuildOS.FestKitUI
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\ChildrensWeek\\"
local txt, at, fill, edge = KU.txt, KU.at, KU.fill, KU.edge
local CREAM, GOLD, DIM, INK = KU.CREAM, KU.GOLD, KU.DIM, KU.INK

local Panel = {}
GuildOS.ChildrensWeekPanel = Panel

-- Wish List
local function buildWishes(v, ui)
    local UI = GuildOS.UI
    local w = {}
    local card = CreateFrame("Frame", nil, v); card:SetSize(320, 448); at(card, v, 16, 16)
    local cb = fill(card, 0.93, 0.83, 0.62, 1); cb:SetAllPoints()
    edge(card, 0.62, 0.42, 0.18, 1, 3)
    w.day = txt(card, 24, "serifBold", INK, "CENTER", true); w.day:SetWidth(320); at(w.day, card, 0, 16)
    w.date = txt(card, 14, "italic", { 0.27, 0.15, 0.03 }, "CENTER", true); w.date:SetWidth(320); at(w.date, card, 0, 48)
    w.art = card:CreateTexture(nil, "ARTWORK"); w.art:SetSize(130, 130); at(w.art, card, 95, 70)
    w.text = txt(card, 19, "italic", INK, "CENTER", true); w.text:SetWidth(280); w.text:SetWordWrap(true); at(w.text, card, 20, 210)
    w.where = txt(card, 14, "serif", { 0.27, 0.15, 0.03 }, "CENTER", true); w.where:SetWidth(280); at(w.where, card, 20, 290)
    w.btn = KU.primary(UI:CreateButton(card, "Grant Wish", 220, 44), 21); w.btn:SetPoint("BOTTOM", card, "BOTTOM", 0, 56)
    local st = w.btn:CreateTexture(nil, "OVERLAY"); st:SetTexture(MEDIA .. "star"); st:SetSize(34, 34); st:SetPoint("LEFT", 10, 0)
    w.msg = txt(card, 14, "italic", { 0.35, 0.22, 0.08 }, "CENTER", true); w.msg:SetWidth(300); w.msg:SetWordWrap(true); at(w.msg, card, 10, 398)
    w.btn:SetScript("OnClick", function()
        local ok, why = CW:Claim(w.sel)
        if ok then w.msg:SetText("|cff2a7a2aWish granted! Your orphan is beaming.|r"); KU.Burst(ui, GOLD)
        else w.msg:SetText("|cffa02020" .. tostring(why) .. "|r") end
        KU.Refresh(ui)
    end)

    local scene = CreateFrame("Frame", nil, v); scene:SetSize(560, 448); at(scene, v, 348, 16)
    if scene.SetClipsChildren then scene:SetClipsChildren(true) end
    local bg = scene:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(MEDIA .. "scene"); bg:SetAllPoints(); bg:SetTexCoord(0.1, 0.9, 0, 1)
    edge(scene, 0.80, 0.60, 0.25, 0.8)
    local boardBg = fill(scene, 0.42, 0.26, 0.12, 0.95, "ARTWORK"); boardBg:SetSize(540, 186); at(boardBg, scene, 10, 236)
    local boardEdge = fill(scene, 0.25, 0.15, 0.06, 1, "BORDER", 1); boardEdge:SetSize(548, 194); at(boardEdge, scene, 6, 232)
    w.cards = {}
    for i = 1, CW.spots.n do
        local b = CreateFrame("Button", nil, scene); b:SetSize(64, 84); at(b, scene, 18 + (i - 1) * 66, 280)
        b.glow = KU.glow(b, 110, 1, 0.85, 0.4, 0, "ARTWORK", 0); b.glow:SetPoint("CENTER")
        b.art = b:CreateTexture(nil, "ARTWORK", nil, 1); b.art:SetAllPoints(); b.art:SetTexture(MEDIA .. "w_" .. CW.WISHES[i].art)
        b.star = b:CreateTexture(nil, "ARTWORK", nil, 2); b.star:SetTexture(MEDIA .. "star"); b.star:SetSize(28, 28); b.star:SetPoint("TOPRIGHT", 6, 6)
        b.num = txt(b, 16, "serifBold", CREAM, "CENTER"); b.num:SetWidth(64); b.num:SetPoint("CENTER")
        b.sel = fill(b, 1, 0.85, 0.4, 0.9, "ARTWORK", 3); b.sel:SetSize(40, 3); b.sel:SetPoint("BOTTOM", 0, -8)
        b:SetScript("OnClick", function() w.sel = i; w.selKey = CW:Day() or (CW:Closed() and 99 or 0); w.msg:SetText(""); KU.Refresh(ui) end)
        w.cards[i] = b
    end
    w.count = txt(scene, 20, "serifBold", CREAM, "CENTER"); w.count:SetWidth(520); at(w.count, scene, 20, 390)
    w.board = KU.Board(v, ui, 920, 16, 344, 448, "Best Big Brothers & Sisters")
    v.w = w
end
local function refreshWishes(v, ui)
    local w = v.w
    local today = CW:Day()
    local found = CW:Found()
    -- A picked wish sticks only for the day it was picked on; a new day (or phase) goes back to today's.
    local key = today or (CW:Closed() and 99 or 0)
    if not w.sel or w.selKey ~= key or not CW:SpotOpen(w.sel) then w.sel = today or (CW:Closed() and CW.spots.n) or 1; w.selKey = key end
    local i = w.sel
    local wish = CW.WISHES[i]
    local open = CW:SpotOpen(i) or CW:Closed()
    w.day:SetText(i == today and "Today's Wish" or ("Wish " .. i))
    w.date:SetText("Day " .. i .. "  \194\183  " .. KU.serverDay(CW, i))
    w.art:SetTexture(MEDIA .. "w_" .. wish.art); w.art:SetDesaturated(not open)
    w.text:SetText(open and wish.text or "This wish opens on its day. No peeking!")
    w.where:SetText(open and ("Somewhere in " .. wish.where) or "")
    w.btn:SetEnabled(CW:Open() and CW:SpotOpen(i) and not found[i])
    if found[i] then w.msg:SetText("|cff2a7a2aGranted! A happy little Outlaw.|r")
    elseif (w.msg:GetText() or "") == "" then w.msg:SetText(CW:Open() and "Take your orphan to the spot." or "") end
    for n, b in ipairs(w.cards) do
        local f, o = found[n], CW:SpotOpen(n) or CW:Closed()
        b.art:SetDesaturated(not f and not o); b.art:SetAlpha((f or o) and 1 or 0.45)
        b.star:SetShown(f ~= nil)
        b.glow:SetAlpha(n == today and not f and 0.8 or 0)
        b.num:SetText((not f and not o) and tostring(n) or "")
        b.sel:SetShown(n == i)
    end
    local nf = CW:FoundCount()
    w.count:SetText(string.format("%d of %d wishes granted", nf, CW.spots.n))
    KU.FillBoard(w.board, CW)
    w.board.note:SetText("Points: 3 per wish, 3 per mentor run, 3 for a contest story, 2 per toy, 2 per lost page, 1 per chapter read or story vote.")
    w.board.mine:SetText(string.format("You: |cffffd200%d|r point%s.\n6 wishes for the Wishing Star,\nall 8 plus 3 toys and 3 mentor runs\nfor Hero to the Little Ones.", CW:score(CW.KeyOf(CW.Me())), CW:score(CW.KeyOf(CW.Me())) == 1 and "" or "s"))
end

-- Toy Drive
local TOY = { kind = "toy", title = "Give a Toy", button = "Give Toy", designs = CW.gifts.toy.designs, designName = CW.TOY_NAME,
    pickLabel = "Pick a toy", designIcon = function(d) return "t_" .. d end, notePlaceholder = "For the little ones!",
    okText = function(n) return "Given to " .. n .. "! Into the Guild Toy Chest it goes." end, burstColor = { 1, 0.85, 0.4 },
    sentLine = function(F, n) return string.format("Given %d of %d. One per guildmate. Give 3 for a raffle entry. Every toy fills the Guild Toy Chest.", n, F.gifts.toy.max) end,
    inTitle = "Toys You Got", emptyIn = "No toys yet. Give one, and maybe one comes back!",
    countLine = function(F, n) return n > 0 and string.format("%d toy%s from your guildmates.", n, n == 1 and "" or "s") or "" end,
    rowIcon = function(e) return "t_" .. (CW.gifts.toy.designSet[e.d] and e.d or "bear") end,
    rowTitle = function(e) return (CW.TOY_NAME[e.d] or "A toy") .. " from |cff" .. KU.classHex(e.cls) .. tostring(e.name) .. "|r" end }

-- Mentor a Recruit
local MENTOR = { kind = "mentor", title = "Mentor a Recruit", button = "Log the Run", bigIcon = "tab_hands", nameLabel = "The Recruit you ran with",
    noteLabel = "What you did (up to 60 characters)", notePlaceholder = "Ran Deadmines, showed them the ropes",
    okText = function(n) return "Logged your run with " .. n .. ". Thank you, mentor!" end, burstColor = { 1, 0.7, 0.5 },
    sentLine = function(F, n) return string.format("Logged %d of %d runs. Group up with a Recruit (a dungeon, a quest, a tour), then log it here. A different Recruit each time.", n, F.gifts.mentor.max) end,
    inTitle = "Your Mentor Runs", emptyIn = "No runs logged yet. Find a Recruit and show them the ropes!",
    list = function(F)
        local out = {}
        for _, g in pairs(F:GiftsFrom("mentor")) do out[#out + 1] = { d = nil, n = g.n, at = g.at, name = g.tn, cls = g.tc } end
        table.sort(out, function(a, b) return a.at > b.at end)
        return out
    end,
    countLine = function(F, n) return n > 0 and string.format("%d of %d. 3 runs earn a raffle entry and the Friendship Bracelet.", n, F.gifts.mentor.max) or "" end,
    rowIcon = function() return "tab_hands" end,
    rowTitle = function(e) return "With |cff" .. KU.classHex(e.cls) .. tostring(e.name) .. "|r" end }

-- Storytime: the chapters (the guild votes on each choice, and each chapter drops one of Pip's lost pages), the
-- Story Contest, and Story Night.
local RED, GREEN_T = "|cffa02020", "|cff2a7a2a"
local function u8len(t) local _, n = (t or ""):gsub("[^\128-\191]", ""); return n end
local function parchment(f)
    local b = fill(f, 0.94, 0.86, 0.68, 1); b:SetAllPoints()
    edge(f, 0.62, 0.42, 0.18, 1, 3)
end
local function navy(f)
    local b = fill(f, 0.04, 0.05, 0.12, 0.92); b:SetAllPoints()
    edge(f, 0.80, 0.60, 0.25, 0.8)
end

local function buildChapters(s, v, ui)
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", nil, v); f:SetSize(880, 448); at(f, v, 380, 16); parchment(f)
    s.title = txt(f, 28, "serifBold", INK, "CENTER", true); s.title:SetWidth(880); at(s.title, f, 0, 16)
    s.branch = txt(f, 14, "italic", { 0.27, 0.15, 0.03 }, "CENTER", true); s.branch:SetWidth(880); at(s.branch, f, 0, 52)
    s.text = txt(f, 18, "italic", INK, "LEFT", true); s.text:SetWidth(800); s.text:SetWordWrap(true); s.text:SetSpacing(5); at(s.text, f, 40, 78)
    s.q = txt(f, 17, "serifBold", INK, "CENTER", true); s.q:SetWidth(840); at(s.q, f, 20, 284)
    s.ca = KU.primary(UI:CreateButton(f, "A", 380, 36), 16); at(s.ca, f, 50, 310)
    s.cb = KU.primary(UI:CreateButton(f, "B", 380, 36), 16); at(s.cb, f, 450, 310)
    s.cres = txt(f, 14, "italic", { 0.35, 0.22, 0.08 }, "CENTER", true); s.cres:SetWidth(840); at(s.cres, f, 20, 354)
    local function choose(c)
        local ok, why = CW:Choose(s.sel, c)
        s.cmsg = ok and (GREEN_T .. "Vote counted! You can change it until the next chapter opens.|r") or (RED .. tostring(why) .. "|r")
        if ok then KU.Burst(ui, GOLD) end
        KU.Refresh(ui)
    end
    s.ca:SetScript("OnClick", function() choose("a") end)
    s.cb:SetScript("OnClick", function() choose("b") end)
    local line = fill(f, 0.62, 0.42, 0.18, 0.6, "ARTWORK"); line:SetSize(820, 2); at(line, f, 30, 384)
    s.pic = f:CreateTexture(nil, "ARTWORK"); s.pic:SetTexture(MEDIA .. "page"); s.pic:SetSize(48, 48); at(s.pic, f, 26, 392)
    s.ptext = txt(f, 15, "serif", INK, "LEFT", true); s.ptext:SetWidth(580); s.ptext:SetWordWrap(true); at(s.ptext, f, 82, 396)
    s.pmsg = txt(f, 13, "italic", { 0.35, 0.22, 0.08 }, "LEFT", true); s.pmsg:SetWidth(580); at(s.pmsg, f, 82, 424)
    s.pbtn = KU.primary(UI:CreateButton(f, "Find the Page", 180, 34), 16); at(s.pbtn, f, 680, 398)
    s.pbtn:SetScript("OnClick", function()
        local ok, why = CW:Claim(s.sel, "page")
        s.pmsgText = ok and (GREEN_T .. "Found it! Pip will be so happy.|r") or (RED .. tostring(why) .. "|r")
        if ok then KU.Burst(ui, { 1, 0.9, 0.6 }) end
        KU.Refresh(ui)
    end)
    s.chF = f
end
local function refreshChapters(s, ui)
    local i = s.sel
    local open = CW:ChapterOpen(i)
    local title, text, br = CW:Chapter(i)
    s.title:SetText("Chapter " .. i .. ": " .. (open and title or "?"))
    if not open then
        local when = i == 8 and ("at Story Night, " .. GuildOS:BothTimes(CW.NIGHT_AT)) or KU.serverDay(CW, i)
        s.text:SetText("This chapter opens " .. when .. ". Come back then!")
        s.branch:SetText("")
    else
        s.text:SetText(text)
        local prev = CW.STORY[i - 1]
        s.branch:SetText(br and prev and prev.choice and ("The guild chose: " .. prev.choice[br]) or "")
    end
    local ch = CW.STORY[i].choice
    local showChoice = open and ch ~= nil
    s.q:SetShown(showChoice); s.ca:SetShown(showChoice); s.cb:SetShown(showChoice); s.cres:SetShown(showChoice or i == 8)
    if showChoice then
        s.q:SetText(ch.q)
        local mine = CW:MyChoice(i)
        local live = CW:ChoiceOpen(i)
        s.ca.label:SetText((mine == "a" and "> " or "") .. ch.a); s.cb.label:SetText((mine == "b" and "> " or "") .. ch.b)
        s.ca:SetEnabled(live and mine ~= "a"); s.cb:SetEnabled(live and mine ~= "b")
        local a, b = CW:ChoiceTally(i)
        if live then
            s.cres:SetText(s.cmsg or (mine and ("You picked: " .. ch[mine] .. ". Results when the next chapter opens.") or ("Vote by " .. (i == 7 and ("Story Night, " .. GuildOS:BothTimes(CW.NIGHT_AT)) or KU.serverDay(CW, i + 1)) .. ". The next chapter follows the guild's pick.")))
        else
            local w = CW:ChoiceWinner(i)
            s.cres:SetText(w and string.format("The guild chose |cff7a4a10%s|r (%d to %d).%s", ch[w], math.max(a, b), math.min(a, b), mine and (" You picked " .. ch[mine] .. ".") or "") or "")
        end
    elseif i == 8 then
        s.cres:SetText(open and "The End. Thank you for steering Pip's story!" or "")
    end
    local pg = CW.PAGES[i]
    local pOpen = open and CW:SpotOpen(i, "page")
    local found = CW:Found(nil, "page")[i]
    s.pic:SetDesaturated(not found)
    if not open then s.ptext:SetText("Lost Page " .. i .. ": opens with the chapter.")
    else s.ptext:SetText("Lost Page " .. i .. ": Pip thinks it fell " .. pg.clue .. ".") end
    s.pbtn:SetEnabled(CW:Open() and pOpen and not found)
    if found then s.pmsg:SetText(GREEN_T .. "Found! " .. CW:FoundCount(nil, "page") .. " of 8 pages back in Pip's notebook.|r")
    else s.pmsg:SetText(s.pmsgText or (open and CW:Open() and "Stand on the spot and press Find the Page." or "")) end
end

local ROWS = 7
local function buildContest(s, v, ui)
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", nil, v); f:SetSize(880, 448); at(f, v, 380, 16); navy(f)
    local c = {}
    c.head = txt(f, 24, "serifBold", GOLD); at(c.head, f, 22, 14)
    c.phase = txt(f, 14, "italic", DIM); c.phase:SetWidth(410); c.phase:SetWordWrap(true); at(c.phase, f, 22, 46)
    -- write
    c.w = CreateFrame("Frame", nil, f); c.w:SetSize(440, 360); at(c.w, f, 0, 84)
    local l1 = txt(c.w, 14, "serif", CREAM); at(l1, c.w, 22, 4); l1:SetText("Title (up to 40 characters)")
    c.titleIn = UI:CreateInput(c.w, 410, 28, { max = CW.TITLE_MAX, placeholder = "The Brave Little Murloc" }); at(c.titleIn, c.w, 22, 24)
    local l2 = txt(c.w, 14, "serif", CREAM); at(l2, c.w, 22, 60); l2:SetText("Your story for the orphans")
    local box = CreateFrame("Frame", nil, c.w); box:SetSize(410, 196); at(box, c.w, 22, 80)
    local bb = fill(box, 0.10, 0.10, 0.20, 0.95); bb:SetAllPoints(); edge(box, 0.55, 0.45, 0.25, 0.9)
    local eb = CreateFrame("EditBox", nil, box)
    eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetMaxLetters(CW.STORY_MAX + 40)
    if GuildOS.ApplyFont then GuildOS:ApplyFont(eb, 14) else eb:SetFontObject(ChatFontNormal) end
    eb:SetTextColor(0.95, 0.90, 0.80)
    eb:SetPoint("TOPLEFT", 8, -8); eb:SetPoint("BOTTOMRIGHT", -8, 8); eb:SetWidth(394)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnTextChanged", function(self)
        local n = u8len(self:GetText())
        c.count:SetText((n > CW.STORY_MAX and "|cffff6650" or "") .. n .. " / " .. CW.STORY_MAX .. (n > CW.STORY_MAX and "|r" or ""))
    end)
    box:EnableMouse(true); box:SetScript("OnMouseDown", function() eb:SetFocus() end)
    c.body = eb
    c.count = txt(c.w, 13, "serif", DIM, "RIGHT"); c.count:SetWidth(200); at(c.count, c.w, 232, 280); c.count:SetText("0 / " .. CW.STORY_MAX)
    c.send = KU.primary(UI:CreateButton(c.w, "Send My Story", 170, 34), 16); at(c.send, c.w, 22, 300)
    c.wmsg = txt(c.w, 13, "italic", DIM); c.wmsg:SetWidth(230); c.wmsg:SetWordWrap(true); at(c.wmsg, c.w, 200, 300)
    c.send:SetScript("OnClick", function()
        local ok, why = CW:SubmitStory(c.titleIn:GetText() or "", c.body:GetText() or "")
        c.wmsgText = ok and "|cff73d973Sent! You can still edit it until May 7.|r" or ("|cffff6650" .. tostring(why) .. "|r")
        if ok then c.body:ClearFocus(); c.titleIn:ClearFocus(); KU.Burst(ui, GOLD) end
        KU.Refresh(ui)
    end)
    -- read
    c.r = CreateFrame("Frame", nil, f); c.r:SetSize(440, 360); at(c.r, f, 0, 84)
    c.rt = txt(c.r, 20, "serifBold", GOLD); c.rt:SetWidth(410); c.rt:SetWordWrap(true); at(c.rt, c.r, 22, 4)
    c.rby = txt(c.r, 14, "italic", DIM); c.rby:SetWidth(410); at(c.rby, c.r, 22, 34)
    c.rb = txt(c.r, 15, "italic", CREAM); c.rb:SetWidth(410); c.rb:SetWordWrap(true); c.rb:SetSpacing(3); at(c.rb, c.r, 22, 58)
    c.vote = KU.primary(UI:CreateButton(c.r, "Vote for This Story", 200, 34), 16); at(c.vote, c.r, 22, 316)
    c.back = UI:CreateButton(c.r, "Back to Mine", 130, 34); at(c.back, c.r, 230, 316)
    c.rmsg = txt(f, 13, "italic", DIM); c.rmsg:SetWidth(410); c.rmsg:SetWordWrap(true); at(c.rmsg, f, 22, 434)
    c.vote:SetScript("OnClick", function()
        local ok, why = CW:CastVote(c.readK)
        c.rmsgText = ok and "|cff73d973Vote counted! You can switch it until Story Night.|r" or ("|cffff6650" .. tostring(why) .. "|r")
        if ok then KU.Burst(ui, GOLD) end
        KU.Refresh(ui)
    end)
    c.back:SetScript("OnClick", function() c.readK = nil; c.rmsgText = nil; KU.Refresh(ui) end)
    -- list
    local div = fill(f, 0.98, 0.78, 0.35, 0.35, "ARTWORK"); div:SetSize(2, 420); at(div, f, 448, 14)
    c.lh = txt(f, 20, "serifBold", GOLD); at(c.lh, f, 466, 14)
    c.rows = {}
    for r = 1, ROWS do
        local b = CreateFrame("Button", nil, f); b:SetSize(396, 44); at(b, f, 466, 46 + (r - 1) * 50)
        b.bg = fill(b, 0.10, 0.10, 0.22, 0.85); b.bg:SetAllPoints()
        b.star = b:CreateTexture(nil, "ARTWORK"); b.star:SetTexture(MEDIA .. "star"); b.star:SetSize(30, 30); b.star:SetPoint("LEFT", 6, 0)
        b.t = txt(b, 15, "serifBold", CREAM); b.t:SetPoint("TOPLEFT", 42, -5); b.t:SetWidth(270)
        b.by = txt(b, 12, "italic", DIM); b.by:SetPoint("TOPLEFT", 42, -25); b.by:SetWidth(270)
        b.n = txt(b, 14, "serifBold", GOLD, "RIGHT"); b.n:SetWidth(80); b.n:SetPoint("RIGHT", -10, 0); b.n:SetJustifyV("MIDDLE")
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(KU.WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.08); hl:SetAllPoints()
        b:SetScript("OnClick", function() c.readK = b.k; c.rmsgText = nil; KU.Refresh(ui) end)
        c.rows[r] = b
    end
    c.prev = UI:CreateButton(f, "< Prev", 80, 26); at(c.prev, f, 466, 404)
    c.next = UI:CreateButton(f, "Next >", 80, 26); at(c.next, f, 782, 404)
    c.pl = txt(f, 13, "serif", DIM, "CENTER"); c.pl:SetWidth(220); at(c.pl, f, 554, 410)
    c.page = 1
    c.prev:SetScript("OnClick", function() c.page = math.max(1, c.page - 1); KU.Refresh(ui) end)
    c.next:SetScript("OnClick", function() c.page = c.page + 1; KU.Refresh(ui) end)
    c.empty = txt(f, 16, "italic", CREAM, "CENTER"); c.empty:SetWidth(380); c.empty:SetWordWrap(true); at(c.empty, f, 474, 200)
    s.c, s.coF = c, f
end
local function refreshContest(s, ui)
    local c = s.c
    local now = CW:Now()
    local officer = GuildOS:IsOfficer() or CW.demo ~= nil
    local voteOver = now >= CW.VOTE_UNTIL
    c.head:SetText("Story Contest")
    if now < CW.SUBMIT_UNTIL then
        c.phase:SetText("Write a short story for the orphans, up to " .. CW.STORY_MAX .. " characters, by the end of May 7. The guild votes May 8 and 9, and the winner is read at Story Night. Sending one earns a raffle entry.")
    elseif not voteOver then
        c.phase:SetText("Voting is open until Story Night (" .. GuildOS:BothTimes(CW.VOTE_UNTIL) .. "). Read the stories and vote for your favorite. One vote each, and you can switch it.")
    else
        c.phase:SetText("Voting is closed. The winner was read aloud at Story Night.")
    end
    local mine = CW:MyStory()
    if not c.loaded and mine then c.titleIn:SetText(mine.t); c.body:SetText(mine.b); c.loaded = true end
    local writing = CW:SubmitOpen() and not c.readK
    if not writing and not c.readK then
        local list = CW:Stories()
        local wk = CW:ContestWinner()
        c.readK = wk or (mine and CW.KeyOf(CW.Me())) or (list[1] and list[1].k)
    end
    c.w:SetShown(writing); c.r:SetShown(not writing)
    if writing then
        c.send:SetEnabled(CW:SubmitOpen())
        c.send.label:SetText(mine and "Update My Story" or "Send My Story")
        c.wmsg:SetText(c.wmsgText or (mine and "|cff73d973Your story is in!|r You can edit it until May 7." or ""))
        c.rmsg:SetText("")
    else
        local st = c.readK and CW:Store().stories and CW:Store().stories[c.readK]
        local tally = CW:Tally()
        if st then
            local nm, cls = CW:NameOf(c.readK)
            c.rt:SetText(st.t)
            c.rby:SetText("by |cff" .. KU.classHex(cls) .. tostring(nm) .. "|r" .. (voteOver and ("  \194\183  " .. (tally[c.readK] or 0) .. " votes") or ""))
            c.rb:SetText(st.b)
        else
            c.rt:SetText(""); c.rby:SetText(""); c.rb:SetText(CW:Now() < CW.SUBMIT_UNTIL and "" or "No stories yet.")
        end
        local myK = CW.KeyOf(CW.Me())
        c.vote:SetShown(CW:VoteOpen() and st ~= nil and c.readK ~= myK)
        c.vote:SetEnabled(CW:MyVote() ~= c.readK)
        c.vote.label:SetText(CW:MyVote() == c.readK and "Your Vote" or "Vote for This Story")
        c.back:SetShown(CW:SubmitOpen())
        c.rmsg:SetText(c.rmsgText or "")
    end
    -- the list
    local all, list = CW:Stories(), {}
    for _, st in ipairs(all) do if not st.hidden or officer then list[#list + 1] = st end end
    local tally, voters = CW:Tally()
    local wk = CW:ContestWinner()
    if voteOver then table.sort(list, function(a, b) local x, y = tally[a.k] or 0, tally[b.k] or 0; if x ~= y then return x > y end return a.at < b.at end) end
    c.lh:SetText(string.format("Stories (%d)", #list) .. ((CW:VoteOpen() or voteOver) and string.format("  |cffbfb39a%d vote%s|r", voters, voters == 1 and "" or "s") or ""))
    local pages = math.max(1, math.ceil(#list / ROWS))
    c.page = math.min(c.page, pages)
    local myVote = CW:MyVote()
    for r, b in ipairs(c.rows) do
        local st = list[(c.page - 1) * ROWS + r]
        b:SetShown(st ~= nil)
        if st then
            b.k = st.k
            b.t:SetText(st.t)
            b.by:SetText("by |cff" .. KU.classHex(st.cls) .. tostring(st.name) .. "|r" .. (st.hidden and "  |cffff6650(hidden)|r" or "") .. (st.leader and "  (just for fun)" or ""))
            b.star:SetShown(st.k == wk or st.k == myVote)
            b.star:SetDesaturated(st.k ~= wk)
            b.n:SetText(voteOver and tostring(tally[st.k] or 0) or (st.k == myVote and "Your vote" or ""))
            b.bg:SetVertexColor(st.k == c.readK and 0.18 or 0.10, st.k == c.readK and 0.24 or 0.10, st.k == c.readK and 0.42 or 0.22, 0.85)
        end
    end
    c.prev:SetShown(pages > 1); c.next:SetShown(pages > 1); c.pl:SetText(pages > 1 and ("Page " .. c.page .. " of " .. pages) or "")
    c.empty:SetText(#list == 0 and "No stories yet. Be the first to write one!" or "")
end

local function buildNight(s, v, ui)
    local f = CreateFrame("Frame", nil, v); f:SetSize(880, 448); at(f, v, 380, 16)
    if f.SetClipsChildren then f:SetClipsChildren(true) end
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(MEDIA .. "scene"); bg:SetAllPoints(); bg:SetTexCoord(0.05, 0.95, 0, 1); bg:SetAlpha(0.7)
    local sh = fill(f, 0.02, 0.02, 0.08, 0.55, "BORDER"); sh:SetAllPoints()
    edge(f, 0.80, 0.60, 0.25, 0.8)
    local g = KU.glow(f, 300, 1, 0.8, 0.45, 0.35, "ARTWORK", 0); g:SetPoint("CENTER", f, "TOPLEFT", 150, -170)
    local book = f:CreateTexture(nil, "ARTWORK", nil, 1); book:SetTexture(MEDIA .. "storybook"); book:SetSize(200, 200); book:SetPoint("CENTER", f, "TOPLEFT", 150, -170)
    local n = {}
    local t = txt(f, 30, "serifBold", GOLD); at(t, f, 300, 20); t:SetText("Story Night")
    n.when = txt(f, 18, "serifBold", CREAM); n.when:SetWidth(560); n.when:SetWordWrap(true); at(n.when, f, 302, 62)
    n.count = txt(f, 16, "italic", GOLD); n.count:SetWidth(560); at(n.count, f, 302, 112)
    n.body = txt(f, 15, "serif", CREAM); n.body:SetWidth(560); n.body:SetWordWrap(true); n.body:SetSpacing(3); at(n.body, f, 302, 142)
    n.body:SetText("Meet at " .. CW.NIGHT_PLACE .. ", and hop in Goldshire voice on Discord. We'll read the Story Contest winner and the final chapter of The Little Outlaw, and find out which ending the guild chose.\n\n"
        .. "Everyone who comes gets the |cff0070ddBedtime Storybook|r keepsake from an officer.")
    n.win = txt(f, 16, "serifBold", CREAM); n.win:SetWidth(820); n.win:SetWordWrap(true); at(n.win, f, 30, 330)
    n.gb = f:CreateTexture(nil, "ARTWORK"); n.gb:SetTexture(MEDIA .. "goldbook"); n.gb:SetSize(64, 64); at(n.gb, f, 30, 370)
    n.win2 = txt(f, 14, "italic", DIM); n.win2:SetWidth(740); n.win2:SetWordWrap(true); at(n.win2, f, 104, 380)
    s.n, s.niF = n, f
end
local function refreshNight(s, ui)
    local n = s.n
    local now = CW:Now()
    n.when:SetText("Sunday, " .. GuildOS:BothTimes(CW.NIGHT_AT) .. "\n" .. CW.NIGHT_PLACE:gsub("^%l", string.upper))
    if now < CW.NIGHT_AT then n.count:SetText("Starts in " .. KU.countdown(CW.NIGHT_AT - now) .. ".")
    elseif now < CW.NIGHT_AT + 7200 then n.count:SetText("Happening now! Grab a blanket and come listen.")
    else n.count:SetText("Thanks for coming! Chapter 8 is in the Chapters list.") end
    local wk, votes, st = CW:ContestWinner()
    n.gb:SetShown(wk ~= nil)
    if wk then
        local nm, cls = CW:NameOf(wk)
        n.win:SetText("Story Contest winner: |cffffd200" .. st.t .. "|r by |cff" .. KU.classHex(cls) .. tostring(nm) .. "|r (" .. votes .. " vote" .. (votes == 1 and "" or "s") .. ")")
        n.win2:SetText("The winner gets the Golden Storybook keepsake. Read it in the Contest tab.")
    elseif now >= CW.VOTE_UNTIL then
        n.win:SetText("No Story Contest winner this year."); n.win2:SetText("")
    else
        n.win:SetText(""); n.win2:SetText("")
    end
end

local function buildStory(v, ui)
    local UI = GuildOS.UI
    local s = { mode = "chapters" }
    local t = txt(v, 26, "serifBold", GOLD); at(t, v, 30, 16); t:SetText("Storytime: The Little Outlaw")
    s.sub = txt(v, 13, "italic", DIM); s.sub:SetWidth(330); s.sub:SetWordWrap(true); at(s.sub, v, 32, 50)
    s.modes = {}
    for m, def in ipairs({ { "chapters", "Chapters" }, { "contest", "Story Contest" }, { "night", "Story Night" } }) do
        local b = UI:CreateButton(v, def[2], 108, 30); at(b, v, 26 + (m - 1) * 112, 96)
        if b.label then KU.font(b.label, 13, "serifBold") end
        b:SetScript("OnClick", function() s.mode = def[1]; KU.Refresh(ui) end)
        s.modes[def[1]] = b
    end
    s.btns = {}
    for i = 1, #CW.STORY do
        local b = CreateFrame("Button", nil, v); b:SetSize(330, 36); at(b, v, 26, 134 + (i - 1) * 40)
        b.bg = fill(b, 0.08, 0.10, 0.20, 0.9); b.bg:SetAllPoints()
        b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetTexture(MEDIA .. "tab_book"); b.ic:SetSize(28, 28); b.ic:SetPoint("LEFT", 6, 0)
        b.l = txt(b, 15, "serifBold", CREAM); b.l:SetPoint("LEFT", 42, 0); b.l:SetWidth(230); b.l:SetJustifyV("MIDDLE")
        b.pg = b:CreateTexture(nil, "ARTWORK"); b.pg:SetTexture(MEDIA .. "page"); b.pg:SetSize(24, 24); b.pg:SetPoint("RIGHT", -34, 0)
        b.done = b:CreateTexture(nil, "ARTWORK"); b.done:SetTexture(MEDIA .. "star"); b.done:SetSize(24, 24); b.done:SetPoint("RIGHT", -6, 0)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(KU.WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.08); hl:SetAllPoints()
        b:SetScript("OnClick", function() s.sel = i; s.mode = "chapters"; s.cmsg = nil; s.pmsgText = nil; KU.Refresh(ui) end)
        s.btns[i] = b
    end
    buildChapters(s, v, ui); buildContest(s, v, ui); buildNight(s, v, ui)
    v.s = s
end
local function refreshStory(v, ui)
    local s = v.s
    local today = CW:Day()
    local read = CW:Ticks("story")
    local n = CW:TickCount("story")
    s.sub:SetText(string.format("Read: |cffffd200%d of %d|r  \194\183  Pages: |cffffd200%d of 8|r  \194\183  Votes: |cffffd200%d of 7|r\nThe guild picks what Pip does next. Chapter 8 opens at Story Night.",
        n, #CW.STORY, CW:FoundCount(nil, "page"), CW:ChoiceCount()))
    if not s.sel or not CW:ChapterOpen(s.sel) then
        local last = 1
        for i = 1, #CW.STORY do if CW:ChapterOpen(i) then last = i end end
        s.sel = last
    end
    local pages = CW:Found(nil, "page")
    for i, b in ipairs(s.btns) do
        local open = CW:ChapterOpen(i)
        local title = CW:Chapter(i)
        b.l:SetText(i .. ". " .. (open and title or "?"))
        b.l:SetAlpha(open and 1 or 0.4); b.ic:SetDesaturated(not open)
        b.done:SetShown(read[i] ~= nil)
        b.pg:SetShown(pages[i] ~= nil)
        local on = s.mode == "chapters" and i == s.sel
        b.bg:SetVertexColor(on and 0.16 or 0.08, on and 0.24 or 0.10, on and 0.40 or 0.20, 0.9)
    end
    for m, b in pairs(s.modes) do
        b:SetEnabled(m ~= s.mode)
        if m == s.mode then b.label:SetTextColor(1, 0.82, 0.36) end   -- the open tab reads as chosen, not as greyed out
    end
    s.chF:SetShown(s.mode == "chapters"); s.coF:SetShown(s.mode == "contest"); s.niF:SetShown(s.mode == "night")
    if s.mode == "chapters" then
        local i = s.sel
        if CW:ChapterOpen(i) and CW:Open() and not read[i] then CW:Tick("story", i) end
        refreshChapters(s, ui)
    elseif s.mode == "contest" then refreshContest(s, ui)
    else refreshNight(s, ui) end
    local _ = today
end

function Panel:Build(panel)
    self.ui = KU.Build(CW, panel, {
        media = MEDIA, title = "Outlaws' Children's Week", titleSize = 40, sub = "May 3  \226\128\148  May 10, 2027", closeDate = "May 10",
        headLeft = { 0.10, 0.12, 0.26 }, headRight = { 0.03, 0.05, 0.12 },
        goals = {
            { label = "Wishes\nGranted", icon = "tab_star", max = 8, get = function(F) return F:FoundCount() end },
            { label = "Toys\nGiven", icon = "tab_chest", max = 5, get = function(F) return F:GiftCount("toy") end },
            { label = "Mentor\nRuns", icon = "tab_hands", max = 3, get = function(F) return F:GiftCount("mentor") end },
            { label = "Storytime", icon = "tab_book", max = 8, get = function(F) return F:TickCount("story") end },
        },
        featured = { icon = "hero", name = "Hero to the Little Ones", tip = "Grant all 8 wishes, give 3 toys and log 3 mentor runs." },
        phases = { { "start", "Day 1" }, { "vote", "Contest Vote" }, { "night", "Story Night" }, { "closed", "After May 10" } },
        footIcon = "tab_chest", counterLabel = "Guild Toy Chest", barColor = { 0.98, 0.78, 0.30 },
        views = {
            { id = "wish", label = "Wish List", icon = "tab_star", build = buildWishes, refresh = refreshWishes },
            { id = "toys", label = "Toy Drive", icon = "tab_chest", build = function(v, ui) KU.GiftView(v, ui, TOY) end, refresh = function(v, ui) KU.GiftRefresh(v, ui, TOY) end },
            { id = "mentor", label = "Mentor a Recruit", icon = "tab_hands", size = 17, build = function(v, ui) KU.GiftView(v, ui, MENTOR) end, refresh = function(v, ui) KU.GiftRefresh(v, ui, MENTOR) end },
            { id = "story", label = "Storytime", icon = "tab_book", build = buildStory, refresh = refreshStory },
        },
    })
    return self.ui.c
end
function Panel:Refresh() if self.ui then KU.Refresh(self.ui) end end
