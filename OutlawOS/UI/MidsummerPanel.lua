----------------------------------------------------------------------
-- OutlawOS - the Outlaws' Midsummer Fire Festival tab (Jun 21 to Jul 5, 2027): Bonfire Tour, Share the Flame,
-- Bonfire Night and Torch Toss (Modules/Midsummer.lua), in the FestKitUI frame.
----------------------------------------------------------------------
local MS = GuildOS.Midsummer
local KU = GuildOS.FestKitUI
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\Midsummer\\"
local txt, at, fill, edge = KU.txt, KU.at, KU.fill, KU.edge
local CREAM, GOLD, DIM, INK = KU.CREAM, KU.GOLD, KU.DIM, KU.INK
local EMBER = { 1, 0.6, 0.25 }

local Panel = {}
GuildOS.MidsummerPanel = Panel

-- Bonfire Tour
local function buildTour(v, ui)
    local UI = GuildOS.UI
    local t = {}
    local card = CreateFrame("Frame", nil, v); card:SetSize(320, 448); at(card, v, 16, 16)
    local cb = fill(card, 0.93, 0.83, 0.62, 1); cb:SetAllPoints()
    edge(card, 0.62, 0.42, 0.18, 1, 3)
    local h = txt(card, 26, "serifBold", INK, "CENTER", true); h:SetWidth(320); at(h, card, 0, 18); h:SetText("Bonfire Tour")
    t.zone = txt(card, 18, "serifBold", { 0.55, 0.22, 0.05 }, "CENTER", true); t.zone:SetWidth(320); at(t.zone, card, 0, 56)
    local rl = fill(card, 0.55, 0.38, 0.15, 0.7, "ARTWORK"); rl:SetSize(240, 1); at(rl, card, 40, 84)
    t.clue = txt(card, 18, "italic", INK, "CENTER", true); t.clue:SetWidth(280); t.clue:SetWordWrap(true); t.clue:SetSpacing(3); at(t.clue, card, 20, 98)
    t.btn = KU.primary(UI:CreateButton(card, "Light the Fire", 230, 46), 21); t.btn:SetPoint("BOTTOM", card, "BOTTOM", 0, 62)
    local fi = t.btn:CreateTexture(nil, "OVERLAY"); fi:SetTexture(MEDIA .. "bonfire"); fi:SetSize(36, 36); fi:SetPoint("LEFT", 10, 0)
    t.msg = txt(card, 14, "italic", { 0.35, 0.22, 0.08 }, "CENTER", true); t.msg:SetWidth(300); t.msg:SetWordWrap(true); at(t.msg, card, 10, 392)
    t.btn:SetScript("OnClick", function()
        local ok, why = MS:Claim(t.sel)
        if ok then t.msg:SetText("|cff2a7a2aThe bonfire roars to life!|r"); KU.Burst(ui, EMBER)
        else t.msg:SetText("|cffa02020" .. tostring(why) .. "|r") end
        KU.Refresh(ui)
    end)

    local map = CreateFrame("Frame", nil, v); map:SetSize(560, 448); at(map, v, 348, 16)
    local mb = fill(map, 0.05, 0.04, 0.06, 1); mb:SetAllPoints()
    local img = map:CreateTexture(nil, "ARTWORK"); img:SetTexture(MEDIA .. "map"); img:SetSize(560, 280); at(img, map, 0, 60)
    edge(map, 0.80, 0.60, 0.25, 0.8)
    local sky = map:CreateTexture(nil, "BACKGROUND", nil, 1); sky:SetTexture(MEDIA .. "scene"); sky:SetAllPoints(); sky:SetAlpha(0.6); sky:SetTexCoord(0.2, 0.8, 0, 1)
    t.marks = {}
    for i = 1, MS.spots.n do
        local p = MS.MAP_POS[i]
        local x, y = p[1] * 560 / 1024, 60 + p[2] * 280 / 512
        local b = CreateFrame("Button", nil, map); b:SetSize(46, 46); b:SetPoint("CENTER", map, "TOPLEFT", x, -y)
        b.glow = KU.glow(b, 90, 1, 0.55, 0.2, 0, "ARTWORK", 0); b.glow:SetPoint("CENTER")
        b.fire = b:CreateTexture(nil, "ARTWORK", nil, 1); b.fire:SetTexture(MEDIA .. "bonfire"); b.fire:SetAllPoints()
        b.ash = b:CreateTexture(nil, "ARTWORK", nil, 1); b.ash:SetTexture(MEDIA .. "ash"); b.ash:SetSize(40, 40); b.ash:SetPoint("CENTER", 0, -4)
        b.sel = fill(b, 1, 0.85, 0.4, 0.9, "ARTWORK", 3); b.sel:SetSize(30, 3); b.sel:SetPoint("BOTTOM", 0, -6)
        b:SetScript("OnClick", function() t.sel = i; t.msg:SetText(""); KU.Refresh(ui) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
            GameTooltip:AddLine(MS.BONFIRES[i].zone, 1, 0.6, 0.25)
            GameTooltip:AddLine(MS:Found()[i] and "Lit!" or "Not lit yet.", 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        t.marks[i] = b
    end
    t.count = txt(map, 20, "serifBold", CREAM, "CENTER"); t.count:SetWidth(520); at(t.count, map, 20, 360)
    t.hint = txt(map, 15, "italic", DIM, "CENTER"); t.hint:SetWidth(520); t.hint:SetWordWrap(true); at(t.hint, map, 20, 392)
    t.board = KU.Board(v, ui, 920, 16, 344, 448, "Fire Keepers")
    v.t = t
end
local function refreshTour(v, ui)
    local t = v.t
    local found = MS:Found()
    if not t.sel then
        for i = 1, MS.spots.n do if not found[i] then t.sel = i break end end
        t.sel = t.sel or 1
    end
    local i = t.sel
    local b = MS.BONFIRES[i]
    t.zone:SetText(i .. ". " .. b.zone)
    t.clue:SetText(b.clue)
    t.btn:SetEnabled(MS:Open() and not found[i])
    if found[i] then t.msg:SetText("|cff2a7a2aThis bonfire burns for you!|r")
    elseif (t.msg:GetText() or "") == "" then t.msg:SetText(MS:Open() and "Stand by the bonfire to light it." or (MS:Closed() and "The festival is over." or "The fires are lit Jun 21.")) end
    for n, m in ipairs(t.marks) do
        local lit = found[n] ~= nil
        m.fire:SetShown(lit); m.ash:SetShown(not lit)
        m.glow:SetAlpha(lit and 0.5 or (n == i and 0.7 or 0))
        m.sel:SetShown(n == i)
    end
    local nf = MS:FoundCount()
    t.count:SetText(string.format("%d of %d bonfires lit", nf, MS.spots.n))
    t.hint:SetText("Every bonfire is open all festival long. Light them in any order, on any character.")
    KU.FillBoard(t.board, MS)
    t.board.note:SetText("Bonfires lit, across the whole festival.")
    t.board.mine:SetText(string.format("You: |cffffd200%d|r lit.\n8 for the Fire Keeper's Badge,\nall 12 for the Heart of the Flame.", nf))
end

-- Share the Flame
local FLAME = { kind = "flame", title = "Share the Flame", button = "Pass the Torch", bigIcon = "torch",
    notePlaceholder = "Keep it burning, friend!", burstColor = EMBER,
    okText = function(n) return n .. " carries your flame now!" end,
    sentLine = function(F, n) return string.format("Shared %d of %d. One per guildmate. Share 3 for a raffle entry and the Ember Lantern. Every flame feeds the Guild Flame.", n, F.gifts.flame.max) end,
    inTitle = "Flames You Carry", emptyIn = "Nobody has passed you a torch yet. Pass one first, and it might come back around!",
    countLine = function(F, n) return n > 0 and string.format("%d guildmate%s shared their flame with you.", n, n == 1 and "" or "s") or "" end,
    rowIcon = function() return "torch" end,
    rowTitle = function(e) return "From |cff" .. KU.classHex(e.cls) .. tostring(e.name) .. "|r" end }

-- Bonfire Night
local function buildNight(v, ui)
    local n = {}
    local bg = v:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(MEDIA .. "scene"); bg:SetPoint("TOPLEFT", 16, -16); bg:SetPoint("BOTTOMRIGHT", -16, 16)
    bg:SetTexCoord(0.05, 0.95, 0, 1); bg:SetAlpha(0.75)
    local sh = fill(v, 0.02, 0.02, 0.06, 0.45, "BORDER"); sh:SetPoint("TOPLEFT", 16, -16); sh:SetPoint("BOTTOMRIGHT", -16, 16)
    local g = KU.glow(v, 380, 1, 0.6, 0.3, 0.35, "ARTWORK", 0); g:SetPoint("CENTER", v, "TOPLEFT", 300, -240)
    local crown = v:CreateTexture(nil, "ARTWORK", nil, 1); crown:SetTexture(MEDIA .. "crown"); crown:SetSize(280, 280); crown:SetPoint("CENTER", v, "TOPLEFT", 300, -240)
    local t = txt(v, 32, "serifBold", GOLD); at(t, v, 560, 40); t:SetText("Bonfire Night")
    n.when = txt(v, 20, "serifBold", CREAM); n.when:SetWidth(680); n.when:SetWordWrap(true); at(n.when, v, 562, 92)
    n.count = txt(v, 18, "italic", EMBER); n.count:SetWidth(680); at(n.count, v, 562, 150)
    local body = txt(v, 17, "serif", CREAM); body:SetWidth(680); body:SetWordWrap(true); body:SetSpacing(4); at(body, v, 562, 196)
    body:SetText("Meet at " .. MS.NIGHT_PLACE .. " for the guild's fire festival night: flower crowns, fire dancing, the bonfire jump, and Goldshire voice on Discord.\n\n"
        .. "Everyone who comes gets the |cff0070ddFlower Crown|r keepsake from an officer.\n\n"
        .. "Bring your summer best. Bonus points for anyone who juggles torches in the middle of the crowd.")
    v.n = n
end
local function refreshNight(v, ui)
    local n = v.n
    local now = MS:Now()
    n.when:SetText("Saturday, " .. GuildOS:BothTimes(MS.NIGHT_AT) .. "\n" .. MS.NIGHT_PLACE:gsub("^%l", string.upper))
    if now < MS.NIGHT_AT then n.count:SetText("Starts in " .. KU.countdown(MS.NIGHT_AT - now) .. ".")
    elseif now < MS.NIGHT_AT + 7200 then n.count:SetText("Happening now! Grab a crown and come dance.")
    else n.count:SetText("Thanks for coming! Watch Discord for the photos.") end
end

-- Torch Toss
local function buildToss(v, ui)
    local UI = GuildOS.UI
    local s = {}
    local bg = v:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(MEDIA .. "scene"); bg:SetPoint("TOPLEFT", 16, -16); bg:SetPoint("BOTTOMRIGHT", -16, 16)
    bg:SetTexCoord(0.05, 0.95, 0, 1); bg:SetAlpha(0.45)
    local sh = fill(v, 0.02, 0.02, 0.06, 0.55, "BORDER"); sh:SetPoint("TOPLEFT", 16, -16); sh:SetPoint("BOTTOMRIGHT", -16, 16)
    local g = KU.glow(v, 360, 1, 0.55, 0.2, 0.4, "ARTWORK", 0); g:SetPoint("CENTER", v, "TOPLEFT", 280, -240)
    local torch = v:CreateTexture(nil, "ARTWORK", nil, 1); torch:SetTexture(MEDIA .. "torch"); torch:SetSize(260, 260); torch:SetPoint("CENTER", v, "TOPLEFT", 280, -240)
    local t = txt(v, 32, "serifBold", GOLD); at(t, v, 560, 40); t:SetText("Torch Toss")
    s.text = txt(v, 17, "serif", CREAM); s.text:SetWidth(680); s.text:SetWordWrap(true); s.text:SetSpacing(4); at(s.text, v, 562, 90)
    s.dots = {}
    for i = 1, 3 do
        local d = v:CreateTexture(nil, "ARTWORK"); d:SetTexture(MEDIA .. "torch"); d:SetSize(72, 72); at(d, v, 562 + (i - 1) * 90, 220)
        s.dots[i] = d
    end
    s.btn = KU.primary(UI:CreateButton(v, "I Did Today's Torch Toss", 320, 46), 19); at(s.btn, v, 562, 316)
    s.msg = txt(v, 16, "italic", CREAM); s.msg:SetWidth(680); at(s.msg, v, 564, 374)
    s.btn:SetScript("OnClick", function()
        local ok, why = MS:Tick("toss", MS:Day() or 0)
        s.msg:SetText(ok and "|cff73d973Nice tossing! Logged for today.|r" or ("|cffff8060" .. tostring(why) .. "|r"))
        if ok then KU.Burst(ui, EMBER) end
        KU.Refresh(ui)
    end)
    v.s = s
end
local function refreshToss(v, ui)
    local s = v.s
    local n = MS:TickCount("toss")
    s.text:SetText(string.format("Do the Torch Tossing daily quest at your capital's bonfire (Stormwind, Ironforge or Darnassus), then tick it here. Once a day, on 3 different days, for a raffle entry and the |cff1eff00Juggler's Torch|r keepsake. Honor system!\n\nDone: |cffffd200%d of 3|r days.", n))
    for i, d in ipairs(s.dots) do d:SetDesaturated(i > n); d:SetAlpha(i <= n and 1 or 0.35) end
    local today = MS:Day()
    local doneToday = today and MS:Ticks("toss")[today]
    s.btn:SetEnabled(MS:Open() and today ~= nil and not doneToday and n < 3)
    if n >= 3 then s.msg:SetText("|cff73d973All 3 days done. The Juggler's Torch is yours!|r")
    elseif doneToday then s.msg:SetText("Logged for today. Come back tomorrow!")
    elseif not today then s.msg:SetText(MS:Closed() and "The festival is over." or "Torch Toss opens Jun 21.") end
end

function Panel:Build(panel)
    self.ui = KU.Build(MS, panel, {
        media = MEDIA, title = "Outlaws' Midsummer Fire Festival", titleSize = 30, sub = "Jun 21  \226\128\148  Jul 5, 2027", closeDate = "Jul 5",
        headLeft = { 0.16, 0.08, 0.14 }, headRight = { 0.04, 0.03, 0.10 },
        goals = {
            { label = "Bonfires\nLit", icon = "bonfire", max = 12, get = function(F) return F:FoundCount() end },
            { label = "Flames\nShared", icon = "tab_torch", max = 5, get = function(F) return F:GiftCount("flame") end },
            { label = "Bonfire\nNight", icon = "tab_crown", max = 1, get = function(F) return F:Now() >= F.NIGHT_AT and 1 or 0, 1, "Jun 26" end },
            { label = "Torch\nToss", icon = "tab_torch2", max = 3, get = function(F) return F:TickCount("toss") end },
        },
        featured = { icon = "gem", name = "Heart of the Flame", tip = "Light all 12 bonfires on the Bonfire Tour." },
        phases = { { "start", "Day 1" }, { "mid", "Day 5" }, { "night", "Bonfire Night" }, { "closed", "After Jul 5" } },
        footIcon = "lantern", counterLabel = "Guild Flame", barColor = { 1, 0.55, 0.15 },
        views = {
            { id = "tour", label = "Bonfire Tour", icon = "tab_fire", build = buildTour, refresh = refreshTour },
            { id = "flame", label = "Share the Flame", icon = "tab_torch", size = 18, build = function(v, ui) KU.GiftView(v, ui, FLAME) end, refresh = function(v, ui) KU.GiftRefresh(v, ui, FLAME) end },
            { id = "night", label = "Bonfire Night", icon = "tab_crown", build = buildNight, refresh = refreshNight },
            { id = "toss", label = "Torch Toss", icon = "tab_torch2", build = buildToss, refresh = refreshToss },
        },
    })
    return self.ui.c
end
function Panel:Refresh() if self.ui then KU.Refresh(self.ui) end end
