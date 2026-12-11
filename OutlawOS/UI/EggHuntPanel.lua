----------------------------------------------------------------------
-- OutlawOS - the Outlaws' Egg Hunt tab (Noblegarden, Mar 20 to Mar 29, 2027)
--
-- A navy-and-blossom header with the golden egg medallion, the four goals and the Golden Hare, then four views:
-- Egg Hunt (the day's riddle, the shelf of ten eggs and the first finders), Egg Basket (give painted eggs, crack
-- yours open on Easter Sunday), Spring Garden and Bunny Ears Night (Modules/EggHunt.lua). Drawn at 1300 x 760 and
-- scaled to the tab.
----------------------------------------------------------------------
local EH = GuildOS.EggHunt
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\Egg\\"
local GLOW = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local W_, H_ = 1300, 760

local CREAM = { 1.00, 0.95, 0.84 }
local GOLD  = { 1.00, 0.82, 0.36 }
local PINK  = { 1.00, 0.70, 0.80 }
local MINT  = { 0.62, 0.92, 0.70 }
local DIM   = { 0.70, 0.72, 0.80 }
local INK   = { 0.24, 0.15, 0.06 }

local function font(fs, size, kind)
    local Art = GuildOS.Art
    if Art and Art.SetSerif then Art.SetSerif(fs, size, "", kind or "serif")
    else fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end
local function txt(parent, size, kind, col, justify, noShadow)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    font(fs, size, kind)
    local c = col or CREAM
    fs:SetTextColor(c[1], c[2], c[3])
    if not noShadow then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) end
    fs:SetJustifyH(justify or "LEFT"); fs:SetJustifyV("TOP")
    return fs
end
local function at(region, parent, x, y) region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y) end
local function fill(parent, r, g, b, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(WHITE); t:SetVertexColor(r, g, b, a or 1)
    return t
end
local function tex(parent, file, w, h, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. file); t:SetSize(w, h or w)
    return t
end
local function edge(f, r, g, b, a, w)
    local e = fill(f, r, g, b, a, "BORDER"); w = w or 2
    e:SetPoint("TOPLEFT", -w, w); e:SetPoint("BOTTOMRIGHT", w, -w)
    return e
end
local function classHex(c)
    local cc = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    if not cc then return "fff2dc" end
    return string.format("%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255)
end
local function primary(b, size)
    local UI = GuildOS.UI
    if UI.SetButtonVariant then pcall(UI.SetButtonVariant, UI, b, "primary") end
    if b.label then font(b.label, size or 17, "serifBold") end
    -- A greyed button used to lose its label against the scene; keep it readable.
    local set = b.SetEnabled
    b.SetEnabled = function(self, on)
        set(self, on)
        if not on and self.label then self.label:SetTextColor(0.93, 0.88, 0.72) end
    end
    return b
end
local function box(parent, x, y, w, h)
    local f
    if GuildOS.Art and GuildOS.Art.Ornate then f = GuildOS.Art.Ornate(parent, 26)
    else f = CreateFrame("Frame", nil, parent); local b = fill(f, 0.03, 0.04, 0.10, 0.95); b:SetAllPoints() end
    f:SetSize(w, h); at(f, parent, x, y)
    return f
end
local function countdown(secs)
    if secs <= 0 then return "now" end
    local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
    if d > 0 then return string.format("%d day%s, %d hour%s", d, d == 1 and "" or "s", h, h == 1 and "" or "s") end
    if h > 0 then return string.format("%d hour%s, %d min", h, h == 1 and "" or "s", m) end
    return string.format("%d min", math.max(1, m))
end
local function clock(ts) return (date("%I:%M %p", ts):gsub("^0", "")) end
local function money(s) s = tonumber(s) or 0; return s >= 100 and ((s / 100) .. "g") or (s .. "s") end
local function serverDay(d) return date("!%a, %b %d", EH:DayStart(d) - 5 * 3600) end

local Panel = {}
GuildOS.EggHuntPanel = Panel
local VIEWS = {
    { id = "hunt",   label = "Egg Hunt",         icon = "tab_egg" },
    { id = "basket", label = "Egg Basket",       icon = "tab_basket" },
    { id = "garden", label = "Spring Garden",    icon = "tab_plant" },
    { id = "bunny",  label = "Bunny Ears Night", icon = "tab_ears" },
}

function Panel:Build(panel)
    local UI = GuildOS.UI
    local ui = { view = "hunt", views = {}, design = "spring" }
    self.ui = ui
    local c = CreateFrame("Frame", nil, panel)
    c:SetSize(W_, H_); c:SetPoint("CENTER", panel, "CENTER", 0, 0)
    local function fitScale()
        local w, h = panel:GetWidth() or 0, panel:GetHeight() or 0
        if w > 10 and h > 10 then c:SetScale(math.min(w / W_, h / H_)) end
    end
    panel:HookScript("OnSizeChanged", fitScale); fitScale()
    if c.SetClipsChildren then c:SetClipsChildren(true) end
    ui.c = c

    ------------------------------------------------------------------ header
    local head = CreateFrame("Frame", nil, c); head:SetSize(W_ - 8, 168); at(head, c, 4, 4)
    local hb = fill(head, 1, 1, 1, 1); hb:SetAllPoints()
    if hb.SetGradient and CreateColor then
        pcall(hb.SetGradient, hb, "HORIZONTAL", CreateColor(0.12, 0.10, 0.22, 1), CreateColor(0.03, 0.05, 0.10, 1))
    else hb:SetVertexColor(0.07, 0.07, 0.16, 1) end
    for _, y in ipairs({ 0, 165 }) do local r = fill(head, 0.95, 0.75, 0.30, 0.85, "ARTWORK"); r:SetSize(W_ - 8, 3); at(r, head, 0, y) end
    local mg = head:CreateTexture(nil, "ARTWORK", nil, 0); mg:SetTexture(GLOW); mg:SetBlendMode("ADD")
    mg:SetVertexColor(1, 0.75, 0.45, 0.5); mg:SetSize(230, 230); mg:SetPoint("CENTER", head, "TOPLEFT", 84, -84)
    local medal = tex(head, "medal", 160, 160, "ARTWORK", 2); at(medal, head, 4, 4)
    local title = txt(head, 48, "serifBold", GOLD); at(title, head, 178, 20); title:SetText("Outlaws' Egg Hunt")
    local sub = txt(head, 22, "serif", CREAM); at(sub, head, 182, 78); sub:SetText("Mar 20  \226\128\148  Mar 29, 2027")
    ui.clock = txt(head, 15, "italic", DIM); ui.clock:SetWidth(520); ui.clock:SetWordWrap(true); at(ui.clock, head, 182, 112)

    local gx = 700
    local gb = fill(head, 0, 0, 0, 0.35, "BORDER"); gb:SetSize(380, 150); at(gb, head, gx - 8, 8)
    ui.goals = {}
    local GOALS = { { "Golden\nEggs", "egg_gold" }, { "Eggs\nTraded", "egg_spring" }, { "Garden", "tab_plant" }, { "Bunny Ears\nNight", "ears" } }
    for i, g in ipairs(GOALS) do
        local x = gx + (i - 1) * 92
        local l = txt(head, 13, "serifBold", CREAM, "CENTER"); l:SetWidth(90); at(l, head, x - 4, 14); l:SetText(g[1])
        local ring = head:CreateTexture(nil, "ARTWORK", nil, 1); ring:SetTexture(GLOW); ring:SetBlendMode("ADD"); ring:SetSize(78, 78)
        ring:SetPoint("CENTER", head, "TOPLEFT", x + 41, -86)
        local ic = tex(head, g[2], 52, 52, "ARTWORK", 3); ic:SetPoint("CENTER", head, "TOPLEFT", x + 41, -86)
        local n = txt(head, 16, "serifBold", CREAM, "CENTER"); n:SetWidth(90); at(n, head, x - 4, 124)
        ui.goals[i] = { ring = ring, ic = ic, n = n }
    end
    local fk = fill(head, 0, 0, 0, 0.35, "BORDER"); fk:SetSize(196, 150); at(fk, head, 1090, 8)
    local fkl = txt(head, 14, "serifBold", GOLD, "CENTER"); fkl:SetWidth(196); at(fkl, head, 1090, 14); fkl:SetText("Featured Keepsake")
    local fkg = head:CreateTexture(nil, "ARTWORK", nil, 1); fkg:SetTexture(GLOW); fkg:SetBlendMode("ADD"); fkg:SetVertexColor(1, 0.8, 0.35, 0.55)
    fkg:SetSize(120, 120); fkg:SetPoint("CENTER", head, "TOPLEFT", 1188, -76)
    local fki = tex(head, "hare", 84, 84, "ARTWORK", 2); fki:SetPoint("CENTER", head, "TOPLEFT", 1188, -76)
    local fkn = txt(head, 16, "serifBold", CREAM, "CENTER"); fkn:SetWidth(196); at(fkn, head, 1090, 124); fkn:SetText("Golden Hare")
    local fkb = CreateFrame("Frame", nil, head); fkb:SetSize(196, 150); at(fkb, head, 1090, 8); fkb:EnableMouse(true)
    fkb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT"); GameTooltip:ClearLines()
        GameTooltip:AddLine("Golden Hare (Legendary)", 1, 0.5, 0)
        GameTooltip:AddLine("Find all 10 golden eggs. Find 7 for the Egg Hunter's Basket.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fkb:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ui.pv = {}
    for i, p in ipairs({ { "start", "Day 1" }, { "mid", "Day 5" }, { "easter", "Easter" }, { "closed", "After Mar 29" } }) do
        local b = UI:CreateButton(c, p[2], 108, 22); at(b, c, 186 + (i - 1) * 114, 142)
        if b.label then font(b.label, 13, "serifBold") end
        b:SetScript("OnClick", function() EH:Preview(p[1]) end)
        ui.pv[i] = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(450, 22); at(ui.pvBar, c, 186, 142)
    local pvb = fill(ui.pvBar, 0.55, 0.30, 0.45, 0.95); pvb:SetAllPoints()
    local pvl = txt(ui.pvBar, 13, "serifBold", CREAM, "CENTER"); pvl:SetWidth(450); at(pvl, ui.pvBar, 0, 4)
    pvl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() EH:Preview("off") end)

    ------------------------------------------------------------------ view tabs
    ui.tabs = {}
    for i, v in ipairs(VIEWS) do
        local b = CreateFrame("Button", nil, c); b:SetSize(250, 42); at(b, c, 14 + (i - 1) * 262, 180)
        b.bg = fill(b, 0.05, 0.06, 0.14, 0.95); b.bg:SetAllPoints()
        edge(b, 0.80, 0.60, 0.25, 0.9)
        b.on = fill(b, 0.12, 0.28, 0.45, 0.95, "BACKGROUND", 1); b.on:SetAllPoints()
        local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetTexture(MEDIA .. v.icon); ic:SetSize(34, 34); ic:SetPoint("LEFT", 12, 0)
        b.l = txt(b, 19, "serifBold", CREAM); b.l:SetPoint("LEFT", 54, 0); b.l:SetText(v.label); b.l:SetJustifyV("MIDDLE")
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.08); hl:SetAllPoints()
        b:SetScript("OnClick", function() Panel:Show(v.id) end)
        ui.tabs[v.id] = b
    end

    local area = box(c, 6, 230, W_ - 12, 482)
    ui.area = area
    for _, v in ipairs(VIEWS) do
        local f = CreateFrame("Frame", nil, area); f:SetAllPoints(); f:Hide()
        ui.views[v.id] = f
    end
    self:BuildHunt(ui.views.hunt)
    self:BuildBasket(ui.views.basket)
    self:BuildGarden(ui.views.garden)
    self:BuildBunny(ui.views.bunny)

    -- footer: raffle and the guild basket
    local foot = CreateFrame("Frame", nil, c); foot:SetSize(W_ - 12, 40); at(foot, c, 6, 716)
    local fb = fill(foot, 0.02, 0.03, 0.08, 0.95); fb:SetAllPoints()
    local fl = fill(foot, 0.95, 0.75, 0.30, 0.6, "ARTWORK"); fl:SetSize(W_ - 12, 2); at(fl, foot, 0, 0)
    local fic = tex(foot, "basket", 30, 30); fic:SetPoint("LEFT", 12, 0)
    ui.foot = txt(foot, 15, "serif", CREAM); ui.foot:SetPoint("LEFT", 50, 0); ui.foot:SetJustifyV("MIDDLE"); ui.foot:SetWidth(600)
    ui.basketLbl = txt(foot, 15, "serifBold", CREAM, "RIGHT"); ui.basketLbl:SetWidth(240); ui.basketLbl:SetPoint("RIGHT", -400, 0); ui.basketLbl:SetJustifyV("MIDDLE")
    local track = fill(foot, 0.12, 0.10, 0.08, 1, "ARTWORK"); track:SetSize(360, 12); track:SetPoint("RIGHT", -24, 0)
    ui.bar = fill(foot, 0.98, 0.78, 0.30, 1, "ARTWORK", 1); ui.bar:SetSize(1, 12); ui.bar:SetPoint("LEFT", track, "LEFT", 0, 0)
    ui.track = track
    ui.drawBtn = primary(UI:CreateButton(foot, "Draw the Raffle", 160, 28), 15); ui.drawBtn:SetPoint("RIGHT", -400, 0)
    ui.drawBtn:SetScript("OnClick", function() EH:RunDraw(); Panel:Refresh() end)

    self:BuildPop(c)

    EH:Listen(function() if ui.c:IsVisible() then Panel:Refresh() end end)
    c:SetScript("OnShow", function() Panel.ui = ui; Panel:Refresh() end)
    c:SetScript("OnUpdate", function(_, e) if ui.cur or #ui.queue > 0 or ui.burst then pcall(Panel._Step, Panel, e) end end)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(30, function() if ui.c:IsVisible() then pcall(Panel.Refresh, Panel) end end) end
    self:Show("hunt")
    return c
end

function Panel:Show(id)
    local ui = self.ui
    ui.view = id
    for k, f in pairs(ui.views) do f:SetShown(k == id) end
    for k, b in pairs(ui.tabs) do
        b.on:SetShown(k == id)
        local col = k == id and GOLD or CREAM
        b.l:SetTextColor(col[1], col[2], col[3])
    end
    self:Refresh()
end

----------------------------------------------------------------------
-- Egg Hunt
----------------------------------------------------------------------
function Panel:BuildHunt(v)
    local UI, ui = GuildOS.UI, self.ui
    -- the riddle card
    local card = CreateFrame("Frame", nil, v); card:SetSize(320, 448); at(card, v, 16, 16)
    local cb = fill(card, 0.93, 0.83, 0.62, 1); cb:SetAllPoints()
    local cg = fill(card, 1, 1, 1, 1, "BACKGROUND", 1); cg:SetAllPoints()
    if cg.SetGradient and CreateColor then pcall(cg.SetGradient, cg, "VERTICAL", CreateColor(0.80, 0.66, 0.42, 0.6), CreateColor(1, 0.95, 0.80, 0)) else cg:SetVertexColor(0, 0, 0, 0) end
    edge(card, 0.62, 0.42, 0.18, 1, 3)
    ui.rDay = txt(card, 26, "serifBold", INK, "CENTER", true); ui.rDay:SetWidth(320); at(ui.rDay, card, 0, 18)
    ui.rTier = txt(card, 14, "italic", { 0.45, 0.30, 0.12 }, "CENTER", true); ui.rTier:SetWidth(320); at(ui.rTier, card, 0, 52)
    local rl = fill(card, 0.55, 0.38, 0.15, 0.7, "ARTWORK"); rl:SetSize(240, 1); at(rl, card, 40, 74)
    ui.rText = txt(card, 18, "italic", INK, "CENTER", true); ui.rText:SetWidth(280); ui.rText:SetWordWrap(true); ui.rText:SetSpacing(3); at(ui.rText, card, 20, 88)
    ui.claim = primary(UI:CreateButton(card, "Claim Egg", 230, 46), 22); ui.claim:SetPoint("BOTTOM", card, "BOTTOM", 0, 62)
    local ce = ui.claim:CreateTexture(nil, "OVERLAY"); ce:SetTexture(MEDIA .. "egg_gold"); ce:SetSize(34, 34); ce:SetPoint("LEFT", 12, 0)
    ui.claimMsg = txt(card, 14, "italic", { 0.35, 0.22, 0.08 }, "CENTER", true); ui.claimMsg:SetWidth(300); ui.claimMsg:SetWordWrap(true); at(ui.claimMsg, card, 10, 392)
    ui.claim:SetScript("OnClick", function()
        local d = ui.sel
        local ok, why = EH:Claim(d)
        if ok then
            ui.claimMsg:SetText("|cff2a7a2aYou found day " .. d .. "'s golden egg!|r")
            Panel:Burst(GOLD)
        else ui.claimMsg:SetText("|cffa02020" .. tostring(why) .. "|r") end
        Panel:Refresh()
    end)

    -- the scene and the shelf of eggs
    local scene = CreateFrame("Frame", nil, v); scene:SetSize(560, 448); at(scene, v, 348, 16)
    if scene.SetClipsChildren then scene:SetClipsChildren(true) end
    local sky = scene:CreateTexture(nil, "BACKGROUND"); sky:SetTexture(MEDIA .. "scene"); sky:SetAllPoints()
    sky:SetTexCoord(0.34, 0.6525, 0, 1)
    edge(scene, 0.80, 0.60, 0.25, 0.8)
    local shade = fill(scene, 1, 1, 1, 1, "BORDER", 1); shade:SetPoint("BOTTOMLEFT"); shade:SetPoint("BOTTOMRIGHT"); shade:SetHeight(200)
    if shade.SetGradient and CreateColor then pcall(shade.SetGradient, shade, "VERTICAL", CreateColor(0.05, 0.08, 0.03, 0.75), CreateColor(0.05, 0.08, 0.03, 0)) else shade:SetVertexColor(0, 0, 0, 0.3) end
    local shelf = scene:CreateTexture(nil, "ARTWORK", nil, 1); shelf:SetTexture(MEDIA .. "shelf"); shelf:SetSize(560, 40); at(shelf, scene, 0, 360)
    ui.eggs = {}
    for d = 1, EH.DAYS do
        local b = CreateFrame("Button", nil, scene); b:SetSize(52, 68); at(b, scene, 6 + (d - 1) * 55, 294)
        b.glow = b:CreateTexture(nil, "ARTWORK", nil, 1); b.glow:SetTexture(GLOW); b.glow:SetBlendMode("ADD"); b.glow:SetSize(96, 96); b.glow:SetPoint("CENTER")
        b.egg = b:CreateTexture(nil, "ARTWORK", nil, 2); b.egg:SetSize(58, 58); b.egg:SetPoint("BOTTOM", 0, 0)
        b.num = txt(b, 14, "serifBold", CREAM, "CENTER"); b.num:SetWidth(52); b.num:SetPoint("BOTTOM", 0, 14)
        b.sel = fill(b, 1, 0.85, 0.4, 0.9, "ARTWORK", 3); b.sel:SetSize(36, 3); b.sel:SetPoint("BOTTOM", 0, -6)
        b:SetScript("OnClick", function() ui.sel = d; ui.selKey = EH:Day() or (EH:Closed() and 99 or 0); Panel:Refresh() end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
            GameTooltip:AddLine("Day " .. d .. "  \194\183  " .. serverDay(d), 1, 0.82, 0.36)
            GameTooltip:AddLine(EH:Found()[d] and "Found!" or (EH:Unlocked(d) and "Open: click to read the riddle." or "Locked until its day."), 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ui.eggs[d] = b
    end
    ui.sceneMsg = txt(scene, 20, "serifBold", CREAM, "CENTER"); ui.sceneMsg:SetWidth(520); at(ui.sceneMsg, scene, 20, 410)
    ui.scene = scene

    -- first finders
    local board = CreateFrame("Frame", nil, v); board:SetSize(344, 448); at(board, v, 920, 16)
    local bb = fill(board, 0.02, 0.03, 0.08, 0.92); bb:SetAllPoints()
    edge(board, 0.80, 0.60, 0.25, 0.8)
    local bt = txt(board, 26, "serifBold", GOLD, "CENTER"); bt:SetWidth(344); at(bt, board, 0, 14); bt:SetText("First Finders")
    ui.boardSub = txt(board, 14, "italic", DIM, "CENTER"); ui.boardSub:SetWidth(344); at(ui.boardSub, board, 0, 48)
    local ln = fill(board, 0.98, 0.78, 0.35, 0.5, "ARTWORK"); ln:SetSize(304, 1); at(ln, board, 20, 72)
    ui.medals = {}
    local MED = { { 1, 0.82, 0.3 }, { 0.82, 0.84, 0.9 }, { 0.85, 0.55, 0.3 } }
    for r = 1, 3 do
        local row = CreateFrame("Frame", nil, board); row:SetSize(304, 52); at(row, board, 20, 84 + (r - 1) * 56)
        local rb = fill(row, MED[r][1], MED[r][2], MED[r][3], 0.12); rb:SetAllPoints()
        row.p = txt(row, 22, "serifBold", MED[r], "CENTER"); row.p:SetWidth(36); row.p:SetPoint("LEFT", 4, 0); row.p:SetJustifyV("MIDDLE"); row.p:SetText(tostring(r))
        row.n = txt(row, 18, "serifBold", CREAM); row.n:SetPoint("LEFT", 44, 0); row.n:SetWidth(170); row.n:SetJustifyV("MIDDLE")
        row.t = txt(row, 15, "serif", DIM, "RIGHT"); row.t:SetPoint("RIGHT", -8, 0); row.t:SetWidth(90); row.t:SetJustifyV("MIDDLE")
        ui.medals[r] = row
    end
    ui.finderCount = txt(board, 15, "italic", DIM, "CENTER"); ui.finderCount:SetWidth(304); ui.finderCount:SetWordWrap(true); at(ui.finderCount, board, 20, 260)
    ui.myEggs = txt(board, 17, "serif", CREAM, "CENTER"); ui.myEggs:SetWidth(304); ui.myEggs:SetWordWrap(true); at(ui.myEggs, board, 20, 330)
end

----------------------------------------------------------------------
-- Egg Basket
----------------------------------------------------------------------
function Panel:BuildBasket(v)
    local UI, ui = GuildOS.UI, self.ui
    local t1 = txt(v, 26, "serifBold", GOLD); at(t1, v, 30, 20); t1:SetText("Give a Painted Egg")
    ui.sentCount = txt(v, 15, "serif", DIM); ui.sentCount:SetWidth(540); ui.sentCount:SetWordWrap(true); at(ui.sentCount, v, 32, 56)
    local l1 = txt(v, 15, "serif", CREAM); at(l1, v, 32, 96); l1:SetText("To (a guildmate's name)")
    ui.to = UI:CreateInput(v, 300, 28, { max = 48, placeholder = "Character name" }); at(ui.to, v, 32, 118)
    if GuildOS.Festivals and GuildOS.Festivals.AttachNameSuggest then pcall(GuildOS.Festivals.AttachNameSuggest, ui.to, {}) end
    local l2 = txt(v, 15, "serif", CREAM); at(l2, v, 32, 156); l2:SetText("Egg")
    ui.designBtns = {}
    for i, d in ipairs(EH.DESIGNS) do
        local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
        local b = CreateFrame("Button", nil, v); b:SetSize(126, 92); at(b, v, 26 + col * 132, 176 + row * 96)
        b.sel = fill(b, 1, 0.8, 0.5, 0.22); b.sel:SetAllPoints()
        local im = b:CreateTexture(nil, "ARTWORK"); im:SetTexture(MEDIA .. "egg_" .. d); im:SetSize(64, 64); im:SetPoint("TOP", 0, -2)
        local nm = txt(b, 13, "serif", CREAM, "CENTER"); nm:SetWidth(126); nm:SetPoint("BOTTOM", 0, 4); nm:SetText(EH.DESIGN_NAME[d])
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.95, 0.8, 0.1); hl:SetAllPoints()
        b:SetScript("OnClick", function() ui.design = d; Panel:Refresh() end)
        ui.designBtns[d] = b
    end
    local l3 = txt(v, 15, "serif", CREAM); at(l3, v, 32, 374); l3:SetText("Note (up to " .. EH.NOTE_MAX .. " characters)")
    ui.note = UI:CreateInput(v, 520, 28, { max = EH.NOTE_MAX, placeholder = "Happy Easter, Outlaw!" }); at(ui.note, v, 32, 396)
    ui.send = primary(UI:CreateButton(v, "Give Egg", 160, 34)); at(ui.send, v, 32, 434)
    ui.sendMsg = txt(v, 14, "italic", DIM); ui.sendMsg:SetWidth(360); ui.sendMsg:SetWordWrap(true); at(ui.sendMsg, v, 204, 438)
    ui.send:SetScript("OnClick", function()
        local ok, why = EH:SendEgg(ui.to:GetText() or "", ui.design, ui.note:GetText() or "")
        if ok then
            ui.sendMsg:SetText("|cff73d973Given to " .. why .. ". It stays sealed until Easter Sunday.|r")
            ui.to:SetText(""); ui.note:SetText(""); ui.to:ClearFocus(); ui.note:ClearFocus()
            Panel:Burst(PINK)
        else ui.sendMsg:SetText("|cffff6650" .. tostring(why) .. "|r") end
        Panel:Refresh()
    end)

    local div = fill(v, 0.98, 0.78, 0.35, 0.35, "ARTWORK"); div:SetSize(2, 440); at(div, v, 590, 20)

    local t2 = txt(v, 26, "serifBold", GOLD); at(t2, v, 620, 20); t2:SetText("Your Basket")
    ui.inCount = txt(v, 15, "serif", DIM); ui.inCount:SetWidth(470); at(ui.inCount, v, 622, 56)
    ui.openAll = primary(UI:CreateButton(v, "Crack All", 130, 30), 15); at(ui.openAll, v, 1120, 50)
    ui.openAll:SetScript("OnClick", function() for _, e in ipairs(EH:Basket()) do if not e.opened then Panel:Play(e.from, true) end end end)
    local bk = tex(v, "basket", 210, 210); at(bk, v, 830, 150)
    ui.basketArt = bk
    ui.stack = {}
    for i = 1, 6 do
        local s = tex(v, "sack", 74, 74, "ARTWORK", 2)
        s:SetPoint("CENTER", v, "TOPLEFT", 700 + (i - 1) * 90, -128 - ((i % 2) * 12))
        ui.stack[i] = s
    end
    ui.wait = txt(v, 18, "italic", CREAM, "CENTER"); ui.wait:SetWidth(620); ui.wait:SetWordWrap(true); at(ui.wait, v, 630, 380)
    local sf, child = UI:CreateScrollFrame(v)
    sf:SetSize(640, 380); at(sf, v, 620, 90); child:SetSize(620, 10)
    ui.sf, ui.child, ui.rows = sf, child, {}
end

----------------------------------------------------------------------
-- Spring Garden
----------------------------------------------------------------------
function Panel:BuildGarden(v)
    local UI, ui = GuildOS.UI, self.ui
    local bg = v:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(MEDIA .. "scene"); bg:SetPoint("TOPLEFT", 16, -16); bg:SetPoint("BOTTOMRIGHT", -16, 16)
    bg:SetTexCoord(0.15, 0.85, 0, 1); bg:SetAlpha(0.55)
    local sh = fill(v, 0.02, 0.03, 0.06, 0.55, "BORDER"); sh:SetPoint("TOPLEFT", 16, -16); sh:SetPoint("BOTTOMRIGHT", -16, 16)
    local g = v:CreateTexture(nil, "ARTWORK", nil, 0); g:SetTexture(GLOW); g:SetBlendMode("ADD"); g:SetVertexColor(0.8, 1, 0.6, 0.35); g:SetSize(420, 420)
    g:SetPoint("CENTER", v, "TOPLEFT", 330, -250)
    ui.plant = v:CreateTexture(nil, "ARTWORK", nil, 1); ui.plant:SetSize(300, 300); ui.plant:SetPoint("CENTER", v, "TOPLEFT", 330, -250)
    local t = txt(v, 30, "serifBold", GOLD); at(t, v, 620, 40); t:SetText("Spring Garden")
    ui.gText = txt(v, 17, "serif", CREAM); ui.gText:SetWidth(600); ui.gText:SetWordWrap(true); at(ui.gText, v, 622, 84)
    ui.dots = {}
    for i = 1, EH.WATER_DAYS do
        local d = v:CreateTexture(nil, "ARTWORK"); d:SetTexture(MEDIA .. "flower"); d:SetSize(52, 52); at(d, v, 620 + (i - 1) * 64, 200)
        ui.dots[i] = d
    end
    ui.water = primary(UI:CreateButton(v, "Water Your Plant", 260, 46), 20); at(ui.water, v, 622, 280)
    ui.waterMsg = txt(v, 16, "italic", CREAM); ui.waterMsg:SetWidth(600); at(ui.waterMsg, v, 622, 340)
    ui.water:SetScript("OnClick", function()
        local ok, why = EH:Water()
        ui.waterMsg:SetText(ok and "|cff73d973Watered! Your plant drinks it right up.|r" or ("|cffff8060" .. tostring(why) .. "|r"))
        if ok then Panel:Burst(MINT) end
        Panel:Refresh()
    end)
end

----------------------------------------------------------------------
-- Bunny Ears Night
----------------------------------------------------------------------
function Panel:BuildBunny(v)
    local ui = self.ui
    local bg = v:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(MEDIA .. "scene"); bg:SetPoint("TOPLEFT", 16, -16); bg:SetPoint("BOTTOMRIGHT", -16, 16); bg:SetTexCoord(0.15, 0.85, 0, 1); bg:SetAlpha(0.5)
    local sh = fill(v, 0.02, 0.03, 0.06, 0.55, "BORDER"); sh:SetPoint("TOPLEFT", 16, -16); sh:SetPoint("BOTTOMRIGHT", -16, 16)
    local g = v:CreateTexture(nil, "ARTWORK", nil, 0); g:SetTexture(GLOW); g:SetBlendMode("ADD"); g:SetVertexColor(1, 0.75, 0.85, 0.35); g:SetSize(380, 380)
    g:SetPoint("CENTER", v, "TOPLEFT", 300, -240)
    local ears = tex(v, "ears", 260, 260, "ARTWORK", 1); ears:SetPoint("CENTER", v, "TOPLEFT", 300, -240)
    local t = txt(v, 32, "serifBold", GOLD); at(t, v, 560, 40); t:SetText("Bunny Ears Night")
    ui.bWhen = txt(v, 20, "serifBold", CREAM); ui.bWhen:SetWidth(680); ui.bWhen:SetWordWrap(true); at(ui.bWhen, v, 562, 92)
    ui.bCount = txt(v, 18, "italic", PINK); ui.bCount:SetWidth(680); at(ui.bCount, v, 562, 150)
    local body = txt(v, 17, "serif", CREAM); body:SetWidth(680); body:SetWordWrap(true); body:SetSpacing(4); at(body, v, 562, 196)
    body:SetText("Bring your bunny ears (or your best spring outfit) to " .. EH.BUNNY_PLACE .. " for the guild photo, and hop into Goldshire voice on Discord.\n\n"
        .. "Everyone in the photo gets the |cffa335eeBunny Ears Night|r keepsake from an officer.\n\n"
        .. "No ears? Noblegarden vendors sell them for Noblegarden Chocolate, and the eggs around the starting towns drop them too.")
end

----------------------------------------------------------------------
-- Refresh
----------------------------------------------------------------------
function Panel:Refresh()
    local ui = self.ui
    if not ui or not ui.c then return end
    local now = EH:Now()
    local preview = EH.demo ~= nil
    for _, b in ipairs(ui.pv) do b:SetShown(EH:MayPreview() and not preview) end
    ui.pvBar:SetShown(preview)
    if now < EH.SHOW_FROM then ui.clock:SetText("Opens in " .. countdown(EH.SHOW_FROM - now) .. ": " .. GuildOS:BothTimes(EH.SHOW_FROM) .. ".")
    elseif not EH:Closed() then
        ui.clock:SetText(string.format("Day %d of %d. A new riddle every server midnight. Closes at the end of Mon, Mar 29.", EH:Day() or 1, EH.DAYS))
    else ui.clock:SetText("The Egg Hunt is over. Thanks for hunting with us! Results stay up until Apr 5.") end

    local g = EH:Goals()
    local vals = { { g.found, EH.DAYS }, { g.sent, EH.MAX_EGGS }, { g.water, EH.WATER_DAYS }, { g.bunny and 1 or 0, 1 } }
    for i, gg in ipairs(ui.goals) do
        local v, mx = vals[i][1], vals[i][2]
        gg.n:SetText(i == 4 and "Mar 28" or (v .. "/" .. mx))
        local col = (v >= mx) and MINT or CREAM
        gg.n:SetTextColor(col[1], col[2], col[3])
        gg.ring:SetVertexColor(1, 0.8, 0.4, v >= mx and 0.9 or (v > 0 and 0.5 or 0.2))
        gg.ic:SetDesaturated(v == 0 and i ~= 4)
    end

    local draw = EH:Draw()
    local prizes = EH:Prizes()
    if draw then
        local parts = {}
        for i, n in ipairs(draw.wn or {}) do parts[#parts + 1] = string.format("%s |cffffd200%s|r", n, money((draw.p or {})[i])) end
        ui.foot:SetText("Raffle winners: " .. table.concat(parts, "  \194\183  "))
    else
        local pp = {}
        for _, p in ipairs(prizes) do pp[#pp + 1] = money(p) end
        ui.foot:SetText(string.format("Closing raffle Mar 29  \194\183  %s  \194\183  Your entries: |cffffd200%d|r", table.concat(pp, " / "), EH:Entries()))
    end
    ui.drawBtn:SetShown(EH:MayDraw())
    local n = EH:GuildEggs()
    local nextT = EH.TIERS[#EH.TIERS]
    for _, t in ipairs(EH.TIERS) do if n < t then nextT = t break end end
    ui.basketLbl:SetText(string.format("Guild Egg Basket: %d / %d", n, nextT))
    ui.bar:SetWidth(math.max(1, 360 * math.min(1, n / EH.TIERS[#EH.TIERS])))

    local v = ui.view
    if v == "hunt" then self:RefreshHunt()
    elseif v == "basket" then self:RefreshBasket()
    elseif v == "garden" then self:RefreshGarden()
    elseif v == "bunny" then self:RefreshBunny() end
end

function Panel:RefreshHunt()
    local ui = self.ui
    local today = EH:Day()
    local found = EH:Found()
    -- A picked day sticks only for the day it was picked on; a new day (or phase) goes back to today's riddle.
    local key = today or (EH:Closed() and 99 or 0)
    if not ui.sel or ui.selKey ~= key or not EH:Unlocked(ui.sel) then
        ui.sel = today or (EH:Closed() and EH.DAYS) or 1
        ui.selKey = key
    end
    local d = ui.sel
    local r = EH.RIDDLES[d]
    ui.rDay:SetText("Day " .. d .. " Riddle")
    ui.rTier:SetText(r.tier .. "  \194\183  " .. serverDay(d))
    local open = EH:Unlocked(d) or EH:Closed()
    ui.rText:SetText(open and r.text or ("This riddle opens " .. serverDay(d) .. " at midnight, server time."))
    ui.claim:SetEnabled(EH:Open() and EH:Unlocked(d) and not found[d])
    if found[d] then ui.claimMsg:SetText("|cff2a7a2aFound! You've got this one.|r")
    elseif not EH:Open() then ui.claimMsg:SetText(EH:Closed() and "The hunt is over." or "The hunt starts Mar 20.")
    elseif EH:Unlocked(d) and (ui.claimMsg:GetText() or "") == "" then ui.claimMsg:SetText("Stand at the spot to claim.") end
    for i, b in ipairs(ui.eggs) do
        local f, unl = found[i], EH:Unlocked(i)
        b.egg:SetTexture(MEDIA .. (f and "egg_gold" or (unl and "egg_spring" or "egg_locked")))
        b.egg:SetAlpha(1)
        b.glow:SetVertexColor(1, 0.8, 0.4); b.glow:SetAlpha(f and 0.55 or (i == today and 0.8 or 0))
        b.num:SetText((not f and not unl) and tostring(i) or "")
        b.sel:SetShown(i == d)
    end
    local nFound = EH:FoundCount()
    ui.sceneMsg:SetText(nFound >= EH.DAYS and "All 10! The Golden Hare is yours!" or string.format("%d of %d golden eggs found", nFound, EH.DAYS))
    local list = EH:Finders(d)
    ui.boardSub:SetText("Day " .. d .. "  \194\183  " .. serverDay(d))
    for i, row in ipairs(ui.medals) do
        local e = list[i]
        if e then row.n:SetText("|cff" .. classHex(e.cls) .. tostring(e.name) .. "|r"); row.t:SetText(clock(e.at))
        else row.n:SetText("|cff8890a0Up for grabs|r"); row.t:SetText("") end
    end
    ui.finderCount:SetText(#list > 0 and string.format("%d Outlaw%s found this egg.", #list, #list == 1 and "" or "s") or "Nobody has found this egg yet.")
    ui.myEggs:SetText(string.format("You: |cffffd200%d|r golden egg%s.\n7 for the Egg Hunter's Basket,\nall 10 for the Golden Hare.", nFound, nFound == 1 and "" or "s"))
end

function Panel:RefreshBasket()
    local ui = self.ui
    local n = EH:SentCount()
    ui.sentCount:SetText(string.format("Given %d of %d. One per guildmate. Eggs stay sealed until Easter Sunday, Mar 28. Give 3 for a raffle entry.", n, EH.MAX_EGGS))
    for d, b in pairs(ui.designBtns) do b.sel:SetShown(d == ui.design) end
    ui.send:SetEnabled(EH:Open() and n < EH.MAX_EGGS)
    local list = EH:Basket()
    local easter = EH:Easter()
    local sealed = EH:SealedCount()
    if not easter then
        ui.inCount:SetText(#list == 0 and "No eggs yet. Spring is young!" or string.format("%d egg%s in your basket!", #list, #list == 1 and "" or "s"))
        for i, s in ipairs(ui.stack) do s:SetShown(i <= math.min(#list, 6)) end
        ui.basketArt:Show()
        ui.wait:SetText("Your eggs stay sealed until Easter Sunday, " .. GuildOS:BothTimes(EH.EASTER_AT) .. ". Then crack them open to see who sent them and what's inside.")
        ui.sf:Hide(); ui.openAll:Hide()
        return
    end
    for _, s in ipairs(ui.stack) do s:Hide() end
    ui.basketArt:SetShown(#list == 0)
    ui.wait:SetText(#list == 0 and "No eggs this year. Give one, and maybe one comes back!" or "")
    ui.inCount:SetText(#list == 0 and "" or string.format("%d egg%s, %d still sealed.", #list, #list == 1 and "" or "s", sealed))
    ui.openAll:SetShown(sealed > 1)
    ui.sf:Show()
    local UI = GuildOS.UI
    local ROW = 92
    for i, e in ipairs(list) do
        local r = ui.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, ui.child); r:SetSize(610, ROW - 6); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            local bg = fill(r, 0.10, 0.10, 0.20, 0.5); bg:SetAllPoints()
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(76, 76); r.icon:SetPoint("LEFT", 4, 0)
            r.from = txt(r, 17, "serifBold", CREAM); r.from:SetPoint("TOPLEFT", 90, -8); r.from:SetWidth(380)
            r.body = txt(r, 15, "italic", CREAM); r.body:SetPoint("TOPLEFT", 90, -32); r.body:SetWidth(500); r.body:SetWordWrap(true)
            r.open = primary(UI:CreateButton(r, "Crack It", 110, 30), 15); r.open:SetPoint("RIGHT", -10, 0)
            ui.rows[i] = r
        end
        if e.opened then
            r.icon:SetTexture(MEDIA .. "egg_" .. (EH.DESIGN_SET[e.d] and e.d or "spring"))
            r.from:SetText("From |cff" .. classHex(e.cls) .. tostring(e.name) .. "|r")
            r.body:SetText((e.n and e.n ~= "" and ("\"" .. e.n .. "\"\n") or "") .. "|cffffd200Inside: " .. e.prize .. ".|r")
            r.open:Hide()
        else
            r.icon:SetTexture(MEDIA .. "sack")
            r.from:SetText("A sealed egg")
            r.body:SetText("|cffc8b8d8Who could it be from?|r")
            r.open:Show()
            local from = e.from
            r.open:SetScript("OnClick", function() Panel:Play(from) end)
        end
        r:Show()
    end
    for i = #list + 1, #ui.rows do ui.rows[i]:Hide() end
    ui.child:SetHeight(math.max(10, #list * ROW))
end

function Panel:RefreshGarden()
    local ui = self.ui
    local n = EH:WaterCount()
    local w = EH:Watered()
    ui.plant:SetTexture(MEDIA .. "plant" .. EH:PlantStage(n))
    local stageName = ({ "a seed", "a sprout", "leafing out", "budding", "in full bloom!" })[EH:PlantStage(n)]
    ui.gText:SetText(string.format("Water your plant once a day. Seven days of water and it blooms: a raffle entry and the |cff0070ddSpring Bloom|r keepsake.\n\nYour plant is %s (%d of %d days).", stageName, n, EH.WATER_DAYS))
    for i, d in ipairs(ui.dots) do d:SetDesaturated(i > n); d:SetAlpha(i <= n and 1 or 0.35) end
    local today = EH:Day()
    ui.water:SetEnabled(EH:CanWater() and true or false)
    if n >= EH.WATER_DAYS then ui.waterMsg:SetText("|cff73d973In full bloom! The Spring Bloom keepsake is yours.|r")
    elseif today and w[today] then ui.waterMsg:SetText("Watered today. Come back tomorrow!")
    elseif not today then ui.waterMsg:SetText(EH:Closed() and "The garden closed with the Egg Hunt." or "The garden opens Mar 20.")
    else ui.waterMsg:SetText("") end
    -- A greyed button used to render with no readable label on the scene; say why it is greyed.
    local can = EH:CanWater()
    if can then ui.water.label:SetText("Water Your Plant")
    else
        ui.water.label:SetText(n >= EH.WATER_DAYS and "In Full Bloom" or (today and "Watered Today" or "Garden Closed"))
        ui.water.label:SetTextColor(0.93, 0.88, 0.72)
    end
end

function Panel:RefreshBunny()
    local ui = self.ui
    local now = EH:Now()
    ui.bWhen:SetText("Easter Sunday, " .. GuildOS:BothTimes(EH.BUNNY_AT) .. "\n" .. EH.BUNNY_PLACE)
    if now < EH.BUNNY_AT then ui.bCount:SetText("Starts in " .. countdown(EH.BUNNY_AT - now) .. ".")
    elseif now < EH.BUNNY_AT + 7200 then ui.bCount:SetText("Happening now! Hop over to Goldshire.")
    else ui.bCount:SetText("Thanks for coming! Watch Discord for the photo.") end
end

----------------------------------------------------------------------
-- The cracking animation and the little bursts
----------------------------------------------------------------------
function Panel:BuildPop(c)
    local ui = self.ui
    ui.queue = {}
    local fx = CreateFrame("Frame", nil, ui.views.basket); fx:SetFrameLevel(ui.views.basket:GetFrameLevel() + 20)
    fx:SetPoint("TOPLEFT", ui.views.basket, "TOPLEFT", 606, -8); fx:SetSize(670, 466); fx:EnableMouse(true); fx:Hide()
    fx.dim = fill(fx, 0.03, 0.02, 0.06, 0.88, "BACKGROUND"); fx.dim:SetAllPoints()
    fx.glow = fx:CreateTexture(nil, "ARTWORK", nil, 1); fx.glow:SetTexture(GLOW); fx.glow:SetBlendMode("ADD"); fx.glow:SetVertexColor(1, 0.85, 0.5)
    fx.glow:SetPoint("CENTER", fx, "TOPLEFT", 335, -190); fx.glow:SetSize(380, 380)
    fx.egg = fx:CreateTexture(nil, "ARTWORK", nil, 3); fx.egg:SetPoint("CENTER", fx, "TOPLEFT", 335, -190); fx.egg:SetSize(200, 200)
    fx.flash = fx:CreateTexture(nil, "OVERLAY", nil, 4); fx.flash:SetTexture(GLOW); fx.flash:SetBlendMode("ADD"); fx.flash:SetVertexColor(1, 0.95, 0.8)
    fx.flash:SetPoint("CENTER", fx, "TOPLEFT", 335, -190); fx.flash:SetSize(520, 520)
    fx.name = txt(fx, 24, "serifBold", GOLD, "CENTER"); fx.name:SetWidth(640); at(fx.name, fx, 15, 318)
    fx.note = txt(fx, 18, "italic", CREAM, "CENTER"); fx.note:SetWidth(600); fx.note:SetWordWrap(true); at(fx.note, fx, 35, 356)
    fx.petals = {}
    for i = 1, 20 do local p = fx:CreateTexture(nil, "OVERLAY", nil, 5); p:SetTexture(MEDIA .. "flower"); p:Hide(); fx.petals[i] = p end
    fx:SetScript("OnMouseDown", function() if ui.cur then ui.cur.skip = true end end)
    ui.fx = fx
    -- a small burst of sparkles anywhere on the screen
    local bl = CreateFrame("Frame", nil, c); bl:SetAllPoints(); bl:SetFrameLevel(c:GetFrameLevel() + 40)
    ui.sp = {}
    for i = 1, 24 do local s = bl:CreateTexture(nil, "OVERLAY"); s:SetTexture(GLOW); s:SetBlendMode("ADD"); s:Hide(); ui.sp[i] = { t = s } end
end

function Panel:Burst(col)
    local ui = self.ui
    if not ui or not ui.sp then return end
    col = col or GOLD
    local cx, cy = 650, 420
    for _, s in ipairs(ui.sp) do
        local ang = math.random() * math.pi * 2
        local v = 80 + math.random() * 200
        s.x, s.y, s.vx, s.vy, s.age, s.life = cx, cy, math.cos(ang) * v, math.sin(ang) * v, 0, 0.8 + math.random() * 0.6
        local sz = 10 + math.random() * 14
        s.t:SetSize(sz, sz); s.t:SetVertexColor(col[1], col[2], col[3]); s.t:Show()
    end
    ui.burst = true
    pcall(PlaySound, 888)
end

function Panel:Play(from, quick)
    local ui = self.ui
    if not ui or not EH:Easter() then return end
    if ui.cur and ui.cur.from == from then return end
    for _, q in ipairs(ui.queue) do if q.from == from then return end end
    ui.queue[#ui.queue + 1] = { from = from, quick = quick }
end

local function ease(x) return 1 - (1 - x) * (1 - x) end
function Panel:_Step(e)
    local ui = self.ui
    if ui.burst then
        local alive = false
        for _, s in ipairs(ui.sp) do
            if s.age and s.age < s.life then
                s.age = s.age + e; alive = true
                s.x, s.y = s.x + s.vx * e, s.y - s.vy * e; s.vy = s.vy - 120 * e
                s.t:ClearAllPoints(); s.t:SetPoint("CENTER", ui.c, "TOPLEFT", s.x, -s.y); s.t:SetAlpha(math.max(0, 1 - s.age / s.life))
                if s.age >= s.life then s.t:Hide() end
            end
        end
        ui.burst = alive
    end
    local fx = ui.fx
    if not ui.cur then
        local q = table.remove(ui.queue, 1)
        if not q then return end
        local s = EH:Store().eggs[q.from]
        local egg = s and s[EH.KeyOf(EH.Me())]
        if not egg then return end
        ui.cur = { from = q.from, e = egg, t = 0, speed = q.quick and 1.6 or 1 }
        fx.egg:SetTexture(MEDIA .. "sack"); fx.egg:SetAlpha(0); fx.flash:SetAlpha(0); fx.glow:SetAlpha(0)
        fx.name:SetText(""); fx.note:SetText(""); fx.name:SetAlpha(0); fx.note:SetAlpha(0)
        for _, p in ipairs(fx.petals) do p:Hide() end
        fx:SetAlpha(1); fx:Show()
        pcall(PlaySound, 862)
    end
    local k = ui.cur
    if k.skip and k.t < 0.9 then k.t, k.skip = 0.9, false end
    k.t = k.t + e * k.speed
    local t = k.t
    if t < 0.35 then
        local x = ease(t / 0.35)
        fx.egg:SetAlpha(x); fx.egg:SetSize(120 + 80 * x, 120 + 80 * x); fx.glow:SetAlpha(0.4 * x)
    elseif t < 0.9 then
        local x = (t - 0.35) / 0.55
        fx.egg:ClearAllPoints(); fx.egg:SetPoint("CENTER", fx, "TOPLEFT", 335 + math.sin(t * 50) * 7 * x, -190)
        pcall(fx.egg.SetRotation, fx.egg, math.sin(t * 40) * 0.12 * x)
        fx.flash:SetAlpha(x * x * 0.9)
    elseif not k.opened then
        k.opened = true
        EH:OpenEgg(k.from)
        fx.egg:ClearAllPoints(); fx.egg:SetPoint("CENTER", fx, "TOPLEFT", 335, -190); pcall(fx.egg.SetRotation, fx.egg, 0)
        fx.egg:SetTexture(MEDIA .. "egg_" .. (EH.DESIGN_SET[k.e.d] and k.e.d or "spring"))
        local prize = EH.PRIZES_INSIDE[((GuildOS.LunarNewYear and GuildOS.LunarNewYear.Fnv and GuildOS.LunarNewYear.Fnv(k.from .. ">" .. EH.KeyOf(EH.Me()))) or 0) % #EH.PRIZES_INSIDE + 1]
        fx.name:SetText("From " .. tostring(k.e.fn or k.from) .. "!")
        fx.note:SetText((k.e.n ~= "" and ("\"" .. k.e.n .. "\"\n") or "") .. "|cffffd200Inside: " .. prize .. ".|r")
        pcall(PlaySound, 888)
        k.ps = {}
        for i, p in ipairs(fx.petals) do
            local ang = -math.pi / 2 + (math.random() - 0.5) * 2.6
            local v = 120 + math.random() * 170
            local sz = 16 + math.random() * 18
            k.ps[i] = { x = 0, y = 0, vx = math.cos(ang) * v, vy = -math.sin(ang) * v, life = 1.0 + math.random() * 0.8, r = math.random() * 6 }
            p:SetSize(sz, sz); p:Show()
        end
    else
        local r = t - 0.9
        fx.flash:SetAlpha(math.max(0, 0.9 - r * 1.8))
        fx.name:SetAlpha(math.min(1, r / 0.3)); fx.note:SetAlpha(math.min(1, math.max(0, (r - 0.15) / 0.35)))
        for i, ps in ipairs(k.ps or {}) do
            local p = fx.petals[i]
            ps.x = ps.x + ps.vx * e * k.speed; ps.y = ps.y + ps.vy * e * k.speed; ps.vy = ps.vy + 60 * e
            local life = 1 - r / ps.life
            if life <= 0 then p:Hide() else
                p:ClearAllPoints(); p:SetPoint("CENTER", fx, "TOPLEFT", 335 + ps.x, -190 + ps.y); p:SetAlpha(life)
                pcall(p.SetRotation, p, ps.r + r * 3)
            end
        end
        local hold = k.speed > 1 and 1.6 or 2.6
        if r > hold then fx:SetAlpha(math.max(0, 1 - (r - hold) / 0.35)) end
        if r > hold + 0.35 or (k.skip and r > 0.5) then fx:Hide(); ui.cur = nil; self:Refresh() end
    end
end
