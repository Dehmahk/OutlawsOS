----------------------------------------------------------------------
-- OutlawOS - the Outlaws' New Year tab (Dec 27, 2026 to Jan 3, 2027)
--
-- A midnight-blue header with the 2027 medallion, the four goals and the featured keepsake, then four views:
-- Countdown (the four midnight toasts and the Toast Board), Resolutions, 2026 in Review and Daily Challenges
-- (Modules/NewYear.lua). Fireworks burst over the Countdown at each toast and each midnight. Drawn at
-- 1300 x 760 and scaled to the tab.
----------------------------------------------------------------------
local NY = GuildOS.NewYear
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\NewYear\\"
local GLOW = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local W_, H_ = 1300, 760

local CREAM = { 1.00, 0.95, 0.84 }
local GOLD  = { 1.00, 0.82, 0.36 }
local SILVER = { 0.80, 0.84, 0.94 }
local DIM   = { 0.66, 0.70, 0.82 }
local GREEN = { 0.45, 0.88, 0.45 }

local function font(fs, size, kind)
    local Art = GuildOS.Art
    if Art and Art.SetSerif then Art.SetSerif(fs, size, "", kind or "serif")
    else fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end
local function txt(parent, size, kind, col, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    font(fs, size, kind)
    local c = col or CREAM
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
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
local function hms(secs)
    secs = math.max(0, math.floor(secs))
    local d, h, m, s = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60), secs % 60
    if d > 0 then return string.format("%dd %02d:%02d:%02d", d, h, m, s) end
    return string.format("%02d:%02d:%02d", h, m, s)
end
local function clock(ts) return (date("%I:%M %p", ts):gsub("^0", "")) end
local function money(s) s = tonumber(s) or 0; return (s >= 100 and (math.floor(s / 100) .. "g") or (s .. "s")) end

local Panel = {}
GuildOS.NewYearPanel = Panel
local VIEWS = {
    { id = "count",  label = "Countdown",        icon = "tab_clock" },
    { id = "res",    label = "Resolutions",      icon = "tab_tscroll" },
    { id = "review", label = "2026 in Review",   icon = "tab_book" },
    { id = "days",   label = "Daily Challenges", icon = "tab_calendar" },
}

function Panel:Build(panel)
    local UI = GuildOS.UI
    local ui = { view = "count", views = {} }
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
        pcall(hb.SetGradient, hb, "HORIZONTAL", CreateColor(0.10, 0.07, 0.22, 1), CreateColor(0.02, 0.03, 0.09, 1))
    else hb:SetVertexColor(0.06, 0.05, 0.16, 1) end
    for _, y in ipairs({ 0, 165 }) do local r = fill(head, 0.95, 0.75, 0.30, 0.85, "ARTWORK"); r:SetSize(W_ - 8, 3); at(r, head, 0, y) end
    local mglow = head:CreateTexture(nil, "ARTWORK", nil, 0); mglow:SetTexture(GLOW); mglow:SetBlendMode("ADD")
    mglow:SetVertexColor(1, 0.7, 0.25, 0.55); mglow:SetSize(230, 230); mglow:SetPoint("CENTER", head, "TOPLEFT", 84, -84)
    local medal = tex(head, "medal", 160, 160, "ARTWORK", 2); at(medal, head, 4, 4)
    local title = txt(head, 48, "serifBold", GOLD); at(title, head, 178, 20); title:SetText("Outlaws' New Year")
    local sub = txt(head, 22, "serif", CREAM); at(sub, head, 182, 78); sub:SetText("Dec 27, 2026  \226\128\148  Jan 3, 2027")
    ui.clock = txt(head, 15, "italic", DIM); ui.clock:SetWidth(520); ui.clock:SetWordWrap(true); at(ui.clock, head, 182, 112)

    -- the four goals
    local gx = 700
    local gb = fill(head, 0, 0, 0, 0.35, "BORDER"); gb:SetSize(380, 150); at(gb, head, gx - 8, 8)
    ui.goals = {}
    local GOALS = { { "Toast at\nMidnight", "goblet" }, { "Write a\nResolution", "scroll" }, { "8 Daily\nChallenges", "tab_calendar" }, { "Year in\nReview", "tab_book" } }
    for i, g in ipairs(GOALS) do
        local x = gx + (i - 1) * 92
        local l = txt(head, 13, "serifBold", CREAM, "CENTER"); l:SetWidth(90); at(l, head, x - 4, 14); l:SetText(g[1])
        local ring = head:CreateTexture(nil, "ARTWORK", nil, 1); ring:SetTexture(GLOW); ring:SetBlendMode("ADD"); ring:SetSize(78, 78)
        ring:SetPoint("CENTER", head, "TOPLEFT", x + 41, -86)
        local ic = tex(head, g[2], 52, 52, "ARTWORK", 3); ic:SetPoint("CENTER", head, "TOPLEFT", x + 41, -86)
        local n = txt(head, 16, "serifBold", CREAM, "CENTER"); n:SetWidth(90); at(n, head, x - 4, 124)
        ui.goals[i] = { ring = ring, ic = ic, n = n }
    end
    -- the featured keepsake
    local fk = fill(head, 0, 0, 0, 0.35, "BORDER"); fk:SetSize(196, 150); at(fk, head, 1090, 8)
    local fkl = txt(head, 14, "serifBold", GOLD, "CENTER"); fkl:SetWidth(196); at(fkl, head, 1090, 14); fkl:SetText("Featured Keepsake")
    local fkg = head:CreateTexture(nil, "ARTWORK", nil, 1); fkg:SetTexture(GLOW); fkg:SetBlendMode("ADD"); fkg:SetVertexColor(1, 0.75, 0.3, 0.5)
    fkg:SetSize(110, 110); fkg:SetPoint("CENTER", head, "TOPLEFT", 1188, -76)
    local fki = tex(head, "ksmedal", 78, 78, "ARTWORK", 2); fki:SetPoint("CENTER", head, "TOPLEFT", 1188, -76)
    local fkn = txt(head, 14, "serifBold", CREAM, "CENTER"); fkn:SetWidth(196); at(fkn, head, 1090, 120)
    fkn:SetText("Year of the Outlaw Medallion")
    fki.parentHead = head
    local fkb = CreateFrame("Frame", nil, head); fkb:SetSize(196, 150); at(fkb, head, 1090, 8); fkb:EnableMouse(true)
    fkb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT"); GameTooltip:ClearLines()
        GameTooltip:AddLine("Year of the Outlaw Medallion", 1, 0.82, 0.36)
        GameTooltip:AddLine("Finish all 8 daily challenges (Dec 27 to Jan 3).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fkb:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the Guild Master's preview
    ui.pv = {}
    for i, p in ipairs({ { "start", "Dec 27" }, { "eve", "Dec 31 eve" }, { "midnight", "Midnight" }, { "closed", "After Jan 3" } }) do
        local b = UI:CreateButton(c, p[2], 108, 22); at(b, c, 186 + (i - 1) * 114, 142)
        if b.label then font(b.label, 13, "serifBold") end
        b:SetScript("OnClick", function() NY:Preview(p[1]) end)
        ui.pv[i] = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(450, 22); at(ui.pvBar, c, 186, 142)
    local pvb = fill(ui.pvBar, 0.55, 0.35, 0.05, 0.95); pvb:SetAllPoints()
    local pvl = txt(ui.pvBar, 13, "serifBold", CREAM, "CENTER"); pvl:SetWidth(450); at(pvl, ui.pvBar, 0, 4)
    pvl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() NY:Preview("off") end)

    ------------------------------------------------------------------ the view tabs
    ui.tabs = {}
    for i, v in ipairs(VIEWS) do
        local b = CreateFrame("Button", nil, c); b:SetSize(250, 42); at(b, c, 14 + (i - 1) * 262, 180)
        b.bg = fill(b, 0.05, 0.06, 0.14, 0.95); b.bg:SetAllPoints()
        b.edge = fill(b, 0.80, 0.60, 0.25, 0.9, "BORDER")
        b.edge:SetPoint("TOPLEFT", -2, 2); b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
        b.on = fill(b, 0.12, 0.25, 0.45, 0.95, "BACKGROUND", 1); b.on:SetAllPoints()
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
    self:BuildCountdown(ui.views.count)
    self:BuildResolutions(ui.views.res)
    self:BuildReview(ui.views.review)
    self:BuildDays(ui.views.days)

    -- footer
    local foot = CreateFrame("Frame", nil, c); foot:SetSize(W_ - 12, 40); at(foot, c, 6, 716)
    local fb = fill(foot, 0.02, 0.03, 0.08, 0.95); fb:SetAllPoints()
    local fl = fill(foot, 0.95, 0.75, 0.30, 0.6, "ARTWORK"); fl:SetSize(W_ - 12, 2); at(fl, foot, 0, 0)
    local fic = tex(foot, "firework", 28, 28); fic:SetPoint("LEFT", 14, 0)
    ui.foot = txt(foot, 16, "serif", CREAM); ui.foot:SetPoint("LEFT", 50, 0); ui.foot:SetJustifyV("MIDDLE"); ui.foot:SetWidth(1100)
    ui.drawBtn = primary(UI:CreateButton(foot, "Draw the Raffle", 160, 28), 15); ui.drawBtn:SetPoint("RIGHT", -10, 0)
    ui.drawBtn:SetScript("OnClick", function() NY:RunDraw(); Panel:Refresh() end)

    self:BuildFireworks(c)

    NY:Listen(function() if ui.c:IsVisible() then Panel:Refresh() end end)
    NY.OnMidnight = function() if ui.c:IsVisible() then Panel:Fireworks(14) end end
    c:SetScript("OnShow", function() Panel.ui = ui; Panel:Refresh() end)
    local acc = 0
    c:SetScript("OnUpdate", function(_, e)
        acc = acc + e
        if ui.fwOn then pcall(Panel._StepFireworks, Panel, e) end
        if acc >= 1 then acc = 0; pcall(Panel.Tick, Panel) end
    end)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(30, function() if ui.c:IsVisible() then pcall(Panel.Refresh, Panel) end end) end
    self:Show("count")
    return c
end

function Panel:Show(id)
    local ui = self.ui
    ui.view = id
    for k, f in pairs(ui.views) do f:SetShown(k == id) end
    for k, b in pairs(ui.tabs) do b.on:SetShown(k == id); b.l:SetTextColor((k == id and GOLD or CREAM)[1], (k == id and GOLD or CREAM)[2], (k == id and GOLD or CREAM)[3]) end
    if id == "review" then NY:MarkReviewed() end
    self:Refresh()
end

----------------------------------------------------------------------
-- Countdown
----------------------------------------------------------------------
function Panel:BuildCountdown(v)
    local UI, ui = GuildOS.UI, self.ui
    local scene = CreateFrame("Frame", nil, v); scene:SetSize(880, 448); at(scene, v, 16, 16)
    if scene.SetClipsChildren then scene:SetClipsChildren(true) end
    local bg = scene:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(MEDIA .. "scene"); bg:SetAllPoints(); bg:SetTexCoord(0, 1, 0.02, 0.98)
    local shade = fill(scene, 0.02, 0.02, 0.08, 0.35, "BORDER"); shade:SetAllPoints()
    local low = fill(scene, 1, 1, 1, 1, "BORDER", 1); low:SetPoint("BOTTOMLEFT"); low:SetPoint("BOTTOMRIGHT"); low:SetHeight(220)
    if low.SetGradient and CreateColor then pcall(low.SetGradient, low, "VERTICAL", CreateColor(0.01, 0.01, 0.05, 0.92), CreateColor(0.01, 0.01, 0.05, 0)) else low:SetVertexColor(0, 0, 0, 0.5) end
    ui.scene = scene

    ui.nextLbl = txt(scene, 30, "serifBold", CREAM, "CENTER"); ui.nextLbl:SetWidth(880); at(ui.nextLbl, scene, 0, 30)
    ui.big = txt(scene, 72, "serifBold", GOLD, "CENTER"); ui.big:SetWidth(880); at(ui.big, scene, 0, 70)

    local line = fill(scene, 0.98, 0.78, 0.35, 0.9, "ARTWORK"); line:SetSize(760, 3); at(line, scene, 60, 220)
    ui.marks = {}
    for i, m in ipairs(NY.MIDNIGHTS) do
        local x = 110 + (i - 1) * 220
        local g = scene:CreateTexture(nil, "ARTWORK", nil, 1); g:SetTexture(GLOW); g:SetBlendMode("ADD"); g:SetSize(120, 120)
        g:SetPoint("CENTER", scene, "TOPLEFT", x, -221); g:SetVertexColor(1, 0.75, 0.3)
        local lit = tex(scene, "burst", 74, 74, "ARTWORK", 2); lit:SetPoint("CENTER", scene, "TOPLEFT", x, -221)
        local dim = tex(scene, "burst_dim", 54, 54, "ARTWORK", 2); dim:SetPoint("CENTER", scene, "TOPLEFT", x, -221)
        local z = txt(scene, 20, "serifBold", CREAM, "CENTER"); z:SetWidth(210); at(z, scene, x - 105, 262); z:SetText(m.zone)
        local t = txt(scene, 13, "serif", SILVER, "CENTER"); t:SetWidth(210); t:SetWordWrap(true); at(t, scene, x - 105, 288)
        local cnt = txt(scene, 13, "italic", DIM, "CENTER"); cnt:SetWidth(210); at(cnt, scene, x - 105, 322)
        ui.marks[i] = { g = g, lit = lit, dim = dim, z = z, t = t, cnt = cnt }
    end
    ui.toastBtn = primary(UI:CreateButton(scene, "Raise a Toast", 320, 52), 24)
    ui.toastBtn:SetPoint("BOTTOM", scene, "BOTTOM", 0, 34)
    local gob = ui.toastBtn:CreateTexture(nil, "OVERLAY"); gob:SetTexture(MEDIA .. "goblet"); gob:SetSize(40, 40); gob:SetPoint("LEFT", 18, 0)
    ui.toastMsg = txt(scene, 15, "italic", CREAM, "CENTER"); ui.toastMsg:SetWidth(860); at(ui.toastMsg, scene, 10, 424)
    ui.toastBtn:SetScript("OnClick", function()
        local ok, why = NY:Toast()
        if ok then
            ui.toastMsg:SetText("|cff73d973Cheers! You toasted " .. NY.MIDNIGHTS[why].zone .. " midnight.|r"); ui.toastCheers = true
            Panel:Fireworks(8)
        else ui.toastMsg:SetText("|cffff8060" .. tostring(why) .. "|r") end
        Panel:Refresh()
    end)

    -- the Toast Board
    local board = CreateFrame("Frame", nil, v); board:SetSize(356, 448); at(board, v, 910, 16)
    local bb = fill(board, 0.02, 0.03, 0.08, 0.92); bb:SetAllPoints()
    local be = fill(board, 0.80, 0.60, 0.25, 0.8, "BORDER"); be:SetPoint("TOPLEFT", -2, 2); be:SetPoint("BOTTOMRIGHT", 2, -2)
    local bt = txt(board, 26, "serifBold", GOLD, "CENTER"); bt:SetWidth(356); at(bt, board, 0, 12); bt:SetText("Toast Board")
    ui.boardSub = txt(board, 14, "italic", DIM, "CENTER"); ui.boardSub:SetWidth(356); at(ui.boardSub, board, 0, 46)
    ui.boardPick = {}
    for i, m in ipairs(NY.MIDNIGHTS) do
        local b = CreateFrame("Button", nil, board); b:SetSize(80, 22); at(b, board, 14 + (i - 1) * 84, 70)
        b.bg = fill(b, 0.10, 0.12, 0.25, 0.9); b.bg:SetAllPoints()
        b.l = txt(b, 13, "serifBold", CREAM, "CENTER"); b.l:SetWidth(80); at(b.l, b, 0, 4); b.l:SetText(m.zone)
        b:SetScript("OnClick", function() ui.boardIdx = i; Panel:Refresh() end)
        ui.boardPick[i] = b
    end
    local ln = fill(board, 0.98, 0.78, 0.35, 0.5, "ARTWORK"); ln:SetSize(320, 1); at(ln, board, 18, 100)
    ui.boardRows = {}
    for r = 1, 9 do
        local row = CreateFrame("Frame", nil, board); row:SetSize(320, 36); at(row, board, 18, 106 + (r - 1) * 37)
        local sep = fill(row, 1, 1, 1, 0.06, "BORDER"); sep:SetSize(320, 1); sep:SetPoint("BOTTOMLEFT")
        row.n = txt(row, 17, "serifBold", CREAM); row.n:SetPoint("LEFT", 6, 0); row.n:SetJustifyV("MIDDLE"); row.n:SetWidth(210)
        row.t = txt(row, 15, "serif", SILVER, "RIGHT"); row.t:SetPoint("RIGHT", -4, 0); row.t:SetJustifyV("MIDDLE"); row.t:SetWidth(100)
        ui.boardRows[r] = row
    end
    ui.boardEmpty = txt(board, 16, "italic", DIM, "CENTER"); ui.boardEmpty:SetWidth(320); ui.boardEmpty:SetWordWrap(true); at(ui.boardEmpty, board, 18, 200)
end

----------------------------------------------------------------------
-- Resolutions
----------------------------------------------------------------------
function Panel:BuildResolutions(v)
    local UI, ui = GuildOS.UI, self.ui
    local ic = tex(v, "scroll", 110, 110); at(ic, v, 24, 16)
    local t = txt(v, 28, "serifBold", GOLD); at(t, v, 150, 22); t:SetText("Your Resolution for 2027")
    ui.resHelp = txt(v, 15, "serif", DIM); ui.resHelp:SetWidth(1080); ui.resHelp:SetWordWrap(true); at(ui.resHelp, v, 152, 58)
    ui.resIn = UI:CreateInput(v, 760, 30, { max = NY.RES_MAX, placeholder = "Hit 60, get my mount, clear Onyxia..." }); at(ui.resIn, v, 152, 88)
    ui.resSave = primary(UI:CreateButton(v, "Save", 130, 32), 16); at(ui.resSave, v, 924, 87)
    ui.resMsg = txt(v, 15, "italic", CREAM); ui.resMsg:SetWidth(1080); at(ui.resMsg, v, 152, 126)
    ui.resSave:SetScript("OnClick", function()
        local ok, why = NY:SetResolution(ui.resIn:GetText() or "")
        ui.resMsg:SetText(ok and "|cff73d973Saved. The guild can read it now.|r" or ("|cffff8060" .. tostring(why) .. "|r"))
        if ok then ui.resIn:ClearFocus() end
        Panel:Refresh()
    end)
    local div = fill(v, 0.98, 0.78, 0.35, 0.45, "ARTWORK"); div:SetSize(1230, 1); at(div, v, 24, 156)
    ui.resCount = txt(v, 20, "serifBold", CREAM); at(ui.resCount, v, 26, 168)
    local sf, child = UI:CreateScrollFrame(v)
    sf:SetSize(1230, 270); at(sf, v, 24, 200); child:SetSize(1210, 10)
    ui.resSf, ui.resChild, ui.resRows = sf, child, {}
end

----------------------------------------------------------------------
-- 2026 in Review
----------------------------------------------------------------------
function Panel:BuildReview(v)
    local ui = self.ui
    local t = txt(v, 28, "serifBold", GOLD); at(t, v, 26, 18); t:SetText("The Outlaws' 2026")
    local s = txt(v, 15, "italic", DIM); s:SetWidth(760); at(s, v, 28, 54)
    s:SetText("From the day the Ledger opened to New Year's Eve. Counted from what your OutlawOS holds.")
    ui.tiles = {}
    for i = 1, 8 do
        local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
        local f = CreateFrame("Frame", nil, v); f:SetSize(186, 120); at(f, v, 26 + col * 196, 90 + row * 130)
        local b = fill(f, 0.06, 0.08, 0.18, 0.92); b:SetAllPoints()
        local e = fill(f, 0.80, 0.60, 0.25, 0.55, "BORDER"); e:SetPoint("TOPLEFT", -1, 1); e:SetPoint("BOTTOMRIGHT", 1, -1)
        f.n = txt(f, 38, "serifBold", GOLD, "CENTER"); f.n:SetWidth(186); at(f.n, f, 0, 18)
        f.l = txt(f, 15, "serif", CREAM, "CENTER"); f.l:SetWidth(176); f.l:SetWordWrap(true); at(f.l, f, 5, 70)
        ui.tiles[i] = f
    end
    local ht = txt(v, 20, "serifBold", GOLD); at(ht, v, 26, 356); ht:SetText("Top 2 Bounty Hunters")
    ui.hunters = txt(v, 16, "serif", CREAM); ui.hunters:SetWidth(770); ui.hunters:SetWordWrap(true); at(ui.hunters, v, 28, 386)

    -- your card
    local card = CreateFrame("Frame", nil, v); card:SetSize(420, 440); at(card, v, 836, 20)
    local cb = fill(card, 0.05, 0.04, 0.12, 0.95); cb:SetAllPoints()
    local ce = fill(card, 0.95, 0.75, 0.30, 0.85, "BORDER"); ce:SetPoint("TOPLEFT", -2, 2); ce:SetPoint("BOTTOMRIGHT", 2, -2)
    local bk = tex(card, "book", 96, 96); at(bk, card, 16, 14)
    ui.myTitle = txt(card, 26, "serifBold", GOLD); ui.myTitle:SetWidth(290); at(ui.myTitle, card, 120, 26)
    local mt = txt(card, 15, "italic", DIM); at(mt, card, 122, 64); mt:SetText("Your 2026 with the Outlaws")
    ui.myBody = txt(card, 18, "serif", CREAM); ui.myBody:SetWidth(380); ui.myBody:SetWordWrap(true); ui.myBody:SetSpacing(8); at(ui.myBody, card, 22, 130)
end

----------------------------------------------------------------------
-- Daily Challenges
----------------------------------------------------------------------
function Panel:BuildDays(v)
    local UI, ui = GuildOS.UI, self.ui
    ui.dayHead = txt(v, 16, "serif", DIM); ui.dayHead:SetWidth(1230); ui.dayHead:SetWordWrap(true); at(ui.dayHead, v, 26, 16)
    ui.cards = {}
    for d, ch in ipairs(NY.CHALLENGES) do
        local col, row = (d - 1) % 4, math.floor((d - 1) / 4)
        local f = CreateFrame("Frame", nil, v); f:SetSize(300, 204); at(f, v, 22 + col * 310, 48 + row * 214)
        f.bg = fill(f, 0.06, 0.08, 0.18, 0.92); f.bg:SetAllPoints()
        f.edge = fill(f, 0.80, 0.60, 0.25, 0.55, "BORDER"); f.edge:SetPoint("TOPLEFT", -1, 1); f.edge:SetPoint("BOTTOMRIGHT", 1, -1)
        f.day = txt(f, 14, "serifBold", SILVER); at(f.day, f, 12, 10)
        f.done = tex(f, "firework", 40, 40, "ARTWORK", 2); f.done:SetPoint("TOPRIGHT", -8, -6)
        f.title = txt(f, 21, "serifBold", GOLD); f.title:SetWidth(276); at(f.title, f, 12, 34); f.title:SetText(ch.title)
        f.text = txt(f, 15, "serif", CREAM); f.text:SetWidth(276); f.text:SetWordWrap(true); at(f.text, f, 12, 66); f.text:SetText(ch.text)
        f.state = txt(f, 14, "italic", DIM); f.state:SetWidth(276); at(f.state, f, 12, 168)
        f.btn = primary(UI:CreateButton(f, "I Did It", 120, 28), 15); f.btn:SetPoint("BOTTOMRIGHT", -10, 10)
        f.btn:SetScript("OnClick", function()
            local ok, why = NY:MarkDay(d)
            if not ok then GuildOS:Print(tostring(why)) else Panel:Fireworks(3) end
            Panel:Refresh()
        end)
        ui.cards[d] = f
    end
end

----------------------------------------------------------------------
-- Refresh
----------------------------------------------------------------------
function Panel:Tick()
    local ui = self.ui
    if not ui or not ui.c:IsVisible() or ui.view ~= "count" then return end
    local now = NY:Now()
    local win = NY:ToastWindow(now)
    local nxt = NY:NextMidnight(now)
    if win and now < NY.MIDNIGHTS[win].at then
        ui.nextLbl:SetText(NY.MIDNIGHTS[win].zone .. " midnight in"); ui.big:SetText(hms(NY.MIDNIGHTS[win].at - now))
    elseif win then
        ui.nextLbl:SetText("Happy New Year, " .. NY.MIDNIGHTS[win].zone .. "!"); ui.big:SetText("2027")
    elseif nxt then
        ui.nextLbl:SetText("Next toast in"); ui.big:SetText(hms(NY.MIDNIGHTS[nxt].at - now))
    else
        ui.nextLbl:SetText("Happy New Year, Outlaws!"); ui.big:SetText("2027")
    end
    local can = NY:CanToast()
    ui.toastBtn:SetEnabled(can and true or false)
    if ui._lastWin ~= win then ui._lastWin = win; self:Refresh() end
end

function Panel:Refresh()
    local ui = self.ui
    if not ui or not ui.c then return end
    local now = NY:Now()
    local preview = NY.demo ~= nil
    for _, b in ipairs(ui.pv) do b:SetShown(NY:MayPreview() and not preview) end
    ui.pvBar:SetShown(preview)
    if now < NY.SHOW_FROM then ui.clock:SetText("Opens " .. GuildOS:BothTimes(NY.SHOW_FROM) .. ".")
    elseif not NY:Closed() then
        local d = NY:Day() or 1
        ui.clock:SetText(string.format("Day %d of %d.  Closes at the end of Sun, Jan 3.", d, NY.DAYS))
    else ui.clock:SetText("Closed. Thanks for ringing in 2027 with us! Results stay up until Jan 10.") end

    -- goals
    local g = NY:Goals()
    local vals = { { g.toasts, 4 }, { g.res and 1 or 0, 1 }, { g.days, NY.DAYS }, { g.review and 1 or 0, 1 } }
    for i, gg in ipairs(ui.goals) do
        local v, mx = vals[i][1], vals[i][2]
        gg.n:SetText(v .. "/" .. mx)
        gg.n:SetTextColor((v >= mx and GREEN or CREAM)[1], (v >= mx and GREEN or CREAM)[2], (v >= mx and GREEN or CREAM)[3])
        gg.ring:SetVertexColor(v > 0 and 1 or 0.35, v > 0 and 0.75 or 0.4, v > 0 and 0.3 or 0.6, v >= mx and 0.9 or (v > 0 and 0.5 or 0.25))
        gg.ic:SetDesaturated(v == 0)
    end

    -- footer
    local entries = NY:Entries()
    local draw = NY:Draw()
    if draw then
        local parts = {}
        for i, n in ipairs(draw.wn or {}) do parts[#parts + 1] = string.format("%s |cffffd200%s|r", n, money(NY.PRIZES[i])) end
        ui.foot:SetText("Raffle winners: " .. table.concat(parts, "  \194\183  ") .. string.format("   (%d Outlaws in the pool)", draw.n or 0))
    else
        ui.foot:SetText(string.format("Closing raffle after Jan 3  \194\183  5g / 3g / 1g  \194\183  Your entries: |cffffd200%d|r of %d  \194\183  One entry per challenge day. Leadership can play, not win.", entries, NY.DAYS))
    end
    ui.drawBtn:SetShown(NY:MayDraw())

    local v = ui.view
    if v == "count" then self:RefreshCountdown()
    elseif v == "res" then self:RefreshResolutions()
    elseif v == "review" then self:RefreshReview()
    elseif v == "days" then self:RefreshDays() end
    self:Tick()
end

function Panel:RefreshCountdown()
    local ui = self.ui
    local now = NY:Now()
    local win, nxt = NY:ToastWindow(now), NY:NextMidnight(now)
    local mine = NY:Store().toasts[NY.KeyOf(NY.Me())] or {}
    for i, m in ipairs(NY.MIDNIGHTS) do
        local mk = ui.marks[i]
        local lit = mine[i] ~= nil or (win == i) or now >= m.at
        mk.lit:SetShown(lit); mk.dim:SetShown(not lit)
        mk.g:SetAlpha(win == i and 0.9 or (mine[i] and 0.5 or 0))
        mk.t:SetText(GuildOS:BothTimes(m.at))
        local n = NY:ToastCount(i)
        mk.cnt:SetText((mine[i] and "|cff73d973You toasted!|r  " or "") .. (n > 0 and (n .. " toast" .. (n == 1 and "" or "s")) or ""))
        mk.z:SetTextColor(((win == i or nxt == i) and GOLD or CREAM)[1], ((win == i or nxt == i) and GOLD or CREAM)[2], ((win == i or nxt == i) and GOLD or CREAM)[3])
    end
    -- A "Cheers" or an error belongs to the window it was shown in.
    if ui.toastWin ~= win or (ui.toastCheers and not (win and mine[win])) then
        ui.toastMsg:SetText(""); ui.toastCheers = nil; ui.toastWin = win
    end
    if not win then
        ui.toastMsg:SetText(nxt and ("Toasts open 10 minutes before each midnight and stay open 15 minutes after.") or "The last toast is done. Happy New Year!")
    end
    -- the board: the chosen midnight, else the one toasting now, else the last one passed, else Eastern
    local idx = ui.boardIdx or win
    if not idx then for i = #NY.MIDNIGHTS, 1, -1 do if now >= NY.MIDNIGHTS[i].at - NY.TOAST_BEFORE then idx = i break end end end
    idx = idx or 1
    for i, b in ipairs(ui.boardPick) do b.bg:SetVertexColor(i == idx and 0.20 or 0.10, i == idx and 0.32 or 0.12, i == idx and 0.55 or 0.25, 0.95) end
    local list = NY:ToastBoard(idx)
    ui.boardSub:SetText(string.format("%s midnight  \194\183  %d toast%s", NY.MIDNIGHTS[idx].zone, #list, #list == 1 and "" or "s"))
    for r, row in ipairs(ui.boardRows) do
        local e = list[r]
        row:SetShown(e ~= nil)
        if e then
            row.n:SetText("|cff" .. classHex(e.cls) .. tostring(e.name) .. "|r")
            row.t:SetText(clock(e.at))
        end
    end
    ui.boardEmpty:SetText(#list == 0 and "No toasts yet. Be the first to raise a glass!" or "")
end

function Panel:RefreshResolutions()
    local ui = self.ui
    local open = NY:Open()
    local mine = NY:MyResolution()
    ui.resHelp:SetText(open and ("One goal for the new year, up to " .. NY.RES_MAX .. " characters. You can change it until Jan 3. Writing one ticks Day 1's challenge and earns the Resolution Scroll.")
        or (NY:Closed() and "Resolutions closed on Jan 3. Here's what the Outlaws are chasing this year." or "Resolutions open Dec 27."))
    ui.resIn:SetEnabled(open); ui.resSave:SetEnabled(open)
    if mine and not ui.resIn:HasFocus() and (ui.resIn:GetText() or "") == "" then ui.resIn:SetText(mine) end
    local list = NY:Resolutions()
    ui.resCount:SetText(string.format("The Outlaws' Resolutions (%d)", #list))
    local ROW = 34
    for i, e in ipairs(list) do
        local r = ui.resRows[i]
        if not r then
            r = CreateFrame("Frame", nil, ui.resChild); r:SetSize(1200, ROW - 2); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            r.bg = fill(r, 0.08, 0.10, 0.22, 0.5); r.bg:SetAllPoints()
            r.n = txt(r, 16, "serifBold", CREAM); r.n:SetPoint("LEFT", 10, 0); r.n:SetWidth(240); r.n:SetJustifyV("MIDDLE")
            r.t = txt(r, 16, "italic", CREAM); r.t:SetPoint("LEFT", 260, 0); r.t:SetWidth(930); r.t:SetJustifyV("MIDDLE")
            ui.resRows[i] = r
        end
        r.bg:SetShown(i % 2 == 1)
        r.n:SetText("|cff" .. classHex(e.cls) .. tostring(e.name) .. "|r")
        r.t:SetText("\"" .. e.t .. "\"")
        r:Show()
    end
    for i = #list + 1, #ui.resRows do ui.resRows[i]:Hide() end
    ui.resChild:SetHeight(math.max(10, #list * ROW))
end

function Panel:RefreshReview()
    local ui = self.ui
    local r = NY:Review()
    local tiles = {
        { r.members, "Outlaws in the guild" }, { r.joined, "Signed the Ledger in 2026" }, { r.max, "Reached level 60" },
        { r.clears, "Bounty Board clears" }, { r.points, "Bounty Points earned" }, { r.raffles, "Raffle prizes won" },
        { r.toasts, "New Year's toasts" }, { r.res, "Resolutions for 2027" },
    }
    for i, t in ipairs(tiles) do ui.tiles[i].n:SetText(tostring(t[1] or 0)); ui.tiles[i].l:SetText(t[2]) end
    local h = {}
    for i = 1, math.min(2, #r.hunters) do
        local e = r.hunters[i]
        h[#h + 1] = string.format("|cffffd200%d.|r %s  |cffaab3d0%d points, %d clears|r", i, e.name, e.pts, e.clears)
    end
    ui.hunters:SetText(#h > 0 and table.concat(h, "\n") or "No Bounty Board clears recorded on this client yet.")
    local m = r.me
    ui.myTitle:SetText(tostring(NY.Me() or "You"))
    local lines = {}
    if r.myJoin then lines[#lines + 1] = "Signed the Ledger: |cff6b3f00" .. date("%b %d, %Y", r.myJoin) .. "|r" end
    if m.level then lines[#lines + 1] = "Level now: |cff6b3f00" .. m.level .. "|r" end
    lines[#lines + 1] = string.format("Bounty clears: |cff6b3f00%d|r  (%d points)", m.clears or 0, m.points or 0)
    lines[#lines + 1] = "Raffle prizes won: |cff6b3f00" .. (m.raffles or 0) .. "|r"
    if m.keepsakes then lines[#lines + 1] = "Keepsakes collected: |cff6b3f00" .. m.keepsakes .. "|r" end
    lines[#lines + 1] = "New Year's challenges done: |cff6b3f00" .. NY:Entries() .. " of " .. NY.DAYS .. "|r"
    local res = NY:MyResolution()
    lines[#lines + 1] = res and ("Your 2027 goal: |cff3a2200\"" .. res .. "\"|r") or "|cff3b2f6bNo resolution yet. Write one on the Resolutions page!|r"
    ui.myBody:SetText(table.concat(lines, "\n"))
end

function Panel:RefreshDays()
    local ui = self.ui
    local today = NY:Day()
    local done = NY:DaysDone()
    local n = NY:Entries()
    ui.dayHead:SetText(string.format("One challenge a day. Each opens on its day and can be done any time until Jan 3 closes. Done: |cffffd200%d of %d|r = %d raffle entr%s.%s",
        n, NY.DAYS, n, n == 1 and "y" or "ies", n >= NY.DAYS and "  |cff73d973All 8! The Year of the Outlaw Medallion is yours.|r" or ""))
    for d, f in ipairs(ui.cards) do
        local ch = NY.CHALLENGES[d]
        f.day:SetText(string.format("Day %d  \194\183  %s", d, (date("!%a, %b %d", NY:DayStart(d) - 6 * 3600):gsub(" 0", " "))))
        local isDone = done[d] ~= nil
        local open = today and d <= today
        f.done:SetShown(isDone)
        f.bg:SetVertexColor(isDone and 0.08 or 0.06, isDone and 0.16 or 0.08, isDone and 0.20 or 0.18, 0.92)
        f.title:SetAlpha((open or isDone) and 1 or 0.45); f.text:SetAlpha((open or isDone) and 1 or 0.45)
        if isDone then f.state:SetText("|cff73d973Done!|r"); f.btn:Hide()
        elseif ch.auto then f.state:SetText(open and "Ticks itself when you do it." or (today and "Opens soon." or (NY:Closed() and "Closed." or "Opens Dec 27."))); f.btn:Hide()
        elseif open then f.state:SetText("Honor system."); f.btn:Show()
        else f.state:SetText(NY:Closed() and "Closed." or ("Opens " .. (date("!%a, %b %d", NY:DayStart(d) - 6 * 3600):gsub(" 0", " ")) .. ".")); f.btn:Hide() end
    end
end

----------------------------------------------------------------------
-- Fireworks: bursts of sparks over the scene, at a toast and at each midnight
----------------------------------------------------------------------
local PALETTE = { { 1, 0.82, 0.35 }, { 1, 0.45, 0.35 }, { 0.55, 0.75, 1 }, { 0.85, 0.55, 1 }, { 0.6, 1, 0.6 }, { 1, 1, 1 } }
function Panel:BuildFireworks(c)
    local ui = self.ui
    local fx = CreateFrame("Frame", nil, c); fx:SetAllPoints(); fx:SetFrameLevel(c:GetFrameLevel() + 40)
    ui.fx, ui.sparks, ui.bursts = fx, {}, {}
    for i = 1, 160 do
        local s = fx:CreateTexture(nil, "OVERLAY"); s:SetTexture(GLOW); s:SetBlendMode("ADD"); s:Hide()
        ui.sparks[i] = { t = s }
    end
    for i = 1, 8 do
        local b = fx:CreateTexture(nil, "OVERLAY", nil, 1); b:SetTexture(MEDIA .. "burst"); b:SetBlendMode("ADD"); b:Hide()
        ui.bursts[i] = { t = b }
    end
end
function Panel:Fireworks(n)
    local ui = self.ui
    if not ui or not ui.fx then return end
    ui.fwQueue = (ui.fwQueue or 0) + (n or 6)
    ui.fwNext = 0
    ui.fwOn = true
    pcall(PlaySound, 12867)
end
function Panel:_Burst()
    local ui = self.ui
    local x, y = 120 + math.random() * 1060, 260 + math.random() * 260
    local col = PALETTE[math.random(#PALETTE)]
    for _, b in ipairs(ui.bursts) do
        if not b.live then
            b.live, b.age, b.x, b.y, b.col = true, 0, x, y, col
            b.t:SetVertexColor(col[1], col[2], col[3]); b.t:Show()
            break
        end
    end
    local n = 0
    for _, s in ipairs(ui.sparks) do
        if not s.live then
            local ang = math.random() * math.pi * 2
            local v = 90 + math.random() * 170
            s.live, s.age, s.x, s.y, s.vx, s.vy = true, 0, x, y, math.cos(ang) * v, math.sin(ang) * v
            s.life = 0.9 + math.random() * 0.7
            local sz = 8 + math.random() * 10
            s.t:SetSize(sz, sz); s.t:SetVertexColor(col[1], col[2], col[3]); s.t:Show()
            n = n + 1
            if n >= 22 then break end
        end
    end
end
function Panel:_StepFireworks(e)
    local ui = self.ui
    local fx = ui.fx
    if (ui.fwQueue or 0) > 0 then
        ui.fwNext = (ui.fwNext or 0) - e
        if ui.fwNext <= 0 then ui.fwQueue = ui.fwQueue - 1; ui.fwNext = 0.25 + math.random() * 0.35; self:_Burst() end
    end
    local alive = (ui.fwQueue or 0) > 0
    for _, b in ipairs(ui.bursts) do
        if b.live then
            b.age = b.age + e
            local k = b.age / 0.7
            if k >= 1 then b.live = false; b.t:Hide() else
                alive = true
                local sz = 60 + 240 * (1 - (1 - k) * (1 - k))
                b.t:SetSize(sz, sz); b.t:ClearAllPoints(); b.t:SetPoint("CENTER", fx, "TOPLEFT", b.x, -b.y); b.t:SetAlpha((1 - k) * 0.85)
            end
        end
    end
    for _, s in ipairs(ui.sparks) do
        if s.live then
            s.age = s.age + e
            if s.age >= s.life then s.live = false; s.t:Hide() else
                alive = true
                s.vx, s.vy = s.vx * (1 - 1.6 * e), s.vy * (1 - 1.6 * e) - 60 * e
                s.x, s.y = s.x + s.vx * e, s.y - s.vy * e
                s.t:ClearAllPoints(); s.t:SetPoint("CENTER", fx, "TOPLEFT", s.x, -s.y); s.t:SetAlpha(1 - s.age / s.life)
            end
        end
    end
    if not alive then ui.fwOn = false end
end
