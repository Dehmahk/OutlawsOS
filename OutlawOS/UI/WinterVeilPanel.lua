----------------------------------------------------------------------
-- OutlawOS - the Winter Veil tab (1.51.55)
--
-- One screen, drawn from the approved mockup at its own size (1656 x 810) and scaled to the tab: the Chimney on the
-- left with Tinsel and his speech card, the banner and the timeline across the top, the event panel, the five
-- scenes, the About panel (with the Chain of Gifts, the Collection and the officers' table on its right), and the
-- globe, the note and the big button on the right. Every phase of the event (Modules/WinterVeil.lua) is a state of
-- this one screen. The art is in Media/Veil, cut from the mockup with the text taken out; the text is drawn here.
----------------------------------------------------------------------
local WV = GuildOS.WinterVeil
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\"
local W_, H_ = 1656, 810

local CREAM  = { 1.00, 0.93, 0.78 }
local GOLD   = { 0.95, 0.76, 0.38 }
local INK    = { 0.20, 0.12, 0.05 }
local GREEN  = { 0.20, 0.42, 0.12 }
local INK2   = { 0.11, 0.05, 0.01 }   -- text on the gold buttons
local DIM    = { 0.72, 0.66, 0.55 }
local RARITY_COLOR = { common = { 0.80, 0.60, 0.38 }, rare = { 0.70, 0.82, 1.00 }, epic = { 1.00, 0.80, 0.30 }, legendary = { 0.55, 0.75, 1.00 } }

-- Where each piece of the mockup sits on the canvas, and its texture's size (power of two).
local P = {
    left = { 4, 7, 270, 800, 512, 1024 }, banner = { 277, 7, 1370, 126, 2048, 128 },
    timeline = { 277, 133, 1370, 120, 2048, 128 }, join = { 280, 256, 468, 282, 512, 512 },
    scenes = { 749, 256, 554, 282, 1024, 512 }, about = { 280, 539, 1023, 264, 1024, 512 },
    right = { 1309, 256, 339, 547, 512, 1024 },
}
local TILES = { { 769, 862 }, { 874, 967 }, { 979, 1072 }, { 1083, 1177 }, { 1188, 1282 } }
local STEPS = { 545, 805, 1067, 1337 }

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
    if col == INK2 then fs:SetShadowOffset(0, -1); fs:SetShadowColor(1, 0.92, 0.6, 0.45)
    elseif col ~= INK and col ~= GREEN then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) end
    fs:SetJustifyH(justify or "LEFT"); fs:SetJustifyV("TOP")
    return fs
end
local function at(region, parent, x, y, point) region:SetPoint(point or "TOPLEFT", parent, "TOPLEFT", x, -y) end
local function piece(c, name, layer, sub)
    local p = P[name]
    local t = c:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(MEDIA .. name)
    t:SetTexCoord(0, p[3] / p[5], 0, p[4] / p[6])
    t:SetSize(p[3], p[4]); at(t, c, p[1], p[2])
    return t
end
local function countdown(secs)
    if secs <= 0 then return "now" end
    local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
    if d > 0 then return string.format("%d day%s, %d hour%s", d, d == 1 and "" or "s", h, h == 1 and "" or "s") end
    if h > 0 then return string.format("%d hour%s, %d min", h, h == 1 and "" or "s", m) end
    return string.format("%d min", math.max(1, m))
end
local function classHex(c)
    local cc = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    if not cc then return "ffeedd" end
    return string.format("%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255)
end
local function niceClass(c) return c and (c:sub(1, 1) .. c:sub(2):lower()) or "" end

local Panel = {}
GuildOS.WinterVeilPanel = Panel

function Panel:Build(panel)
    local ui = { scene = "cabin", side = nil, editing = false }
    self.ui = ui
    local c = CreateFrame("Frame", nil, panel)
    c:SetSize(W_, H_)
    c:SetPoint("CENTER", panel, "CENTER", 0, 0)
    local function fit()
        local w, h = panel:GetWidth() or 0, panel:GetHeight() or 0
        if w > 10 and h > 10 then c:SetScale(math.min(w / W_, h / H_)) end
    end
    panel:HookScript("OnSizeChanged", fit)
    fit()
    if c.SetClipsChildren then c:SetClipsChildren(true) end
    ui.c = c

    ------------------------------------------------------------------ the art
    for _, n in ipairs({ "left", "banner", "timeline", "join", "scenes", "about" }) do ui[n] = piece(c, n) end
    ui.right = piece(c, "right")
    ui.rightEmpty = piece(c, "right")
    ui.rightEmpty:SetTexture(MEDIA .. "right_empty")

    ------------------------------------------------------------------ the Chimney (left)
    ui.pct = txt(c, 46, "serifBold", GOLD, "CENTER"); ui.pct:SetSize(200, 56); at(ui.pct, c, 39, 228)
    ui.track = c:CreateTexture(nil, "ARTWORK"); ui.track:SetTexture(MEDIA .. "bar_track"); ui.track:SetSize(196, 20); at(ui.track, c, 41, 294)
    ui.fill = c:CreateTexture(nil, "ARTWORK", nil, 1); ui.fill:SetTexture(MEDIA .. "bar_fill"); ui.fill:SetHeight(20); at(ui.fill, c, 41, 294)
    ui.barEdge = {}
    for i, e in ipairs({ { 39, 292, 200, 1 }, { 39, 314, 200, 1 }, { 39, 292, 1, 23 }, { 238, 292, 1, 23 } }) do
        local t = c:CreateTexture(nil, "ARTWORK", nil, 2); t:SetColorTexture(0.85, 0.66, 0.31, 0.9); t:SetSize(e[3], e[4]); at(t, c, e[1], e[2])
        ui.barEdge[i] = t
    end
    ui.w1 = txt(c, 24, "serifBold", CREAM, "CENTER"); ui.w1:SetSize(200, 30); at(ui.w1, c, 39, 330)
    ui.w2 = txt(c, 24, "serifBold", CREAM, "CENTER"); ui.w2:SetSize(200, 30); at(ui.w2, c, 39, 358)
    ui.say = txt(c, 19, "serifBold", INK, "CENTER"); ui.say:SetSize(200, 86); at(ui.say, c, 57, 670); ui.say:SetWordWrap(true)
    ui.sig = txt(c, 15, "italic", { 0.30, 0.20, 0.10 }, "CENTER"); ui.sig:SetSize(200, 20); at(ui.sig, c, 57, 758)
    ui.sig:SetText("— " .. WV.HOST)

    ------------------------------------------------------------------ the timeline
    ui.steps = {}
    for i, x in ipairs(STEPS) do
        local g = c:CreateTexture(nil, "ARTWORK", nil, 3); g:SetTexture(MEDIA .. "glow"); g:SetBlendMode("ADD"); g:SetSize(110, 110)
        g:SetPoint("CENTER", c, "TOPLEFT", x, -169)
        local k = c:CreateTexture(nil, "ARTWORK", nil, 4); k:SetTexture(MEDIA .. "step_check"); k:SetSize(48, 48)
        k:SetPoint("CENTER", c, "TOPLEFT", x, -169)
        ui.steps[i] = { glow = g, check = k }
    end

    ------------------------------------------------------------------ the Guild Master's preview of the later screens
    -- Click a stage on the timeline to see that screen. It shows made-up Outlaws on this client only; nothing is sent.
    local STAGE = { "join", "draw", "wrap", "open" }
    local STAGE_NAME = { "Sign-ups Open", "Draw", "Wrapping", "Opening" }
    for i, x in ipairs(STEPS) do
        local b = CreateFrame("Button", nil, c); b:SetSize(170, 100); b:SetPoint("CENTER", c, "TOPLEFT", x, -169)
        b:SetScript("OnClick", function()
            if WV:MayPreview() then
                if WV.demo and ui.previewStage == STAGE[i] then WV:Preview("off"); ui.previewStage = nil
                else ui.previewStage = STAGE[i]; WV:Preview(STAGE[i]) end
            end
        end)
        -- Everyone: when this stage starts, on the server's clock and their own. The Guild Master: its preview too.
        local STAGE_AT = { { WV.SHOW_FROM, "Sign-ups open" }, { WV.JOIN_UNTIL, "Sign-ups close and the draw runs" },
            { WV.WRAP_UNTIL, "Wrapping closes" }, { WV.OPEN_AT, "Globes open" } }
        b:SetScript("OnEnter", function(self_)
            GameTooltip:SetOwner(self_, "ANCHOR_BOTTOM"); GameTooltip:ClearLines()
            GameTooltip:AddLine(STAGE_NAME[i], 1, 0.82, 0.3)
            GameTooltip:AddLine(STAGE_AT[i][2] .. ": " .. GuildOS:BothTimes(STAGE_AT[i][1]), 1, 1, 1, true)
            if i == 4 then GameTooltip:AddLine("Open yours by " .. GuildOS:BothTimes(WV.CLAIM_UNTIL - 60) .. ".", 0.8, 0.8, 0.8, true) end
            if WV:MayPreview() then GameTooltip:AddLine("Click to preview this screen. Only you see it.", 0.6, 0.9, 0.6, true) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ui.steps[i].hit = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(330, 28); at(ui.pvBar, c, 1300, 12); ui.pvBar:SetFrameLevel(c:GetFrameLevel() + 20)
    ui.pvBar.bg = ui.pvBar:CreateTexture(nil, "BACKGROUND"); ui.pvBar.bg:SetAllPoints(); ui.pvBar.bg:SetColorTexture(0.55, 0.12, 0.12, 0.92)
    ui.pvBar.lbl = txt(ui.pvBar, 15, "serifBold", CREAM, "CENTER"); ui.pvBar.lbl:SetPoint("CENTER", 0, -1)
    ui.pvBar.lbl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() WV:Preview("off"); ui.previewStage = nil end)
    ui.pvBar:Hide()

    ------------------------------------------------------------------ the event panel
    ui.head = txt(c, 32, "serifBold", GOLD); ui.head:SetWidth(440); ui.head:SetWordWrap(false); at(ui.head, c, 298, 264)
    ui.desc = txt(c, 16, "serifBold", CREAM); ui.desc:SetSize(446, 68); ui.desc:SetWordWrap(true); at(ui.desc, c, 298, 314)
    ui.vol = CreateFrame("Button", nil, c); ui.vol:SetSize(440, 28); at(ui.vol, c, 296, 380)
    ui.volBoxCover = c:CreateTexture(nil, "ARTWORK"); ui.volBoxCover:SetColorTexture(0.04, 0.04, 0.06, 1); ui.volBoxCover:SetSize(24, 24); at(ui.volBoxCover, c, 298, 381)
    ui.volBox = ui.vol:CreateTexture(nil, "ARTWORK"); ui.volBox:SetTexture("Interface\\Buttons\\UI-CheckBox-Up"); ui.volBox:SetSize(28, 28); ui.volBox:SetPoint("LEFT", -2, 0)
    ui.volTick = ui.vol:CreateTexture(nil, "OVERLAY"); ui.volTick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); ui.volTick:SetSize(28, 28); ui.volTick:SetPoint("LEFT", -2, 0)
    ui.volLbl = txt(ui.vol, 18, "serifBold", CREAM); ui.volLbl:SetPoint("LEFT", 34, 0); ui.volLbl:SetText("I can give one more globe if someone falls behind")
    ui.main = CreateFrame("Button", nil, c); ui.main:SetSize(286, 57); at(ui.main, c, 370, 425)
    ui.mainLbl = txt(ui.main, 27, "serifBold", INK2, "CENTER"); ui.mainLbl:SetPoint("CENTER", 0, -1)
    ui.mainGlow = ui.main:CreateTexture(nil, "HIGHLIGHT"); ui.mainGlow:SetTexture(MEDIA .. "glow"); ui.mainGlow:SetBlendMode("ADD"); ui.mainGlow:SetAllPoints(); ui.mainGlow:SetAlpha(0.35)
    ui.mainDim = c:CreateTexture(nil, "OVERLAY", nil, 5); ui.mainDim:SetColorTexture(0, 0, 0, 0.45); ui.mainDim:SetSize(272, 46); at(ui.mainDim, c, 377, 430)
    ui.mainCover = c:CreateTexture(nil, "ARTWORK", nil, 5); ui.mainCover:SetSize(300, 66); at(ui.mainCover, c, 364, 420)
    ui.mainCover:SetColorTexture(0.03, 0.03, 0.05, 1)
    ui.count = txt(c, 21, "serifBold", CREAM, "CENTER"); ui.count:SetSize(440, 28); at(ui.count, c, 292, 496)

    ------------------------------------------------------------------ the scenes
    ui.tiles = {}
    for i, x in ipairs(TILES) do
        local b = CreateFrame("Button", nil, c); b:SetSize(x[2] - x[1], 187); at(b, c, x[1], 320)
        b.scene = WV.SCENES[i]
        local glow = b:CreateTexture(nil, "BACKGROUND"); glow:SetTexture(MEDIA .. "glow"); glow:SetBlendMode("ADD")
        glow:SetPoint("TOPLEFT", -26, 26); glow:SetPoint("BOTTOMRIGHT", 26, -26); glow:SetAlpha(0.55)
        b.glow = glow
        b.edges = {}
        for j, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 3 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 3 }, { "TOPLEFT", "BOTTOMLEFT", 3, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 3, 0 } }) do
            local t = b:CreateTexture(nil, "OVERLAY"); t:SetColorTexture(1, 0.82, 0.38, 1)
            t:SetPoint(e[1], -1, 1); t:SetPoint(e[2], 1, -1)
            if e[3] > 0 then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
            b.edges[j] = t
        end
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.6, 0.10); hl:SetAllPoints()
        b:SetScript("OnClick", function(self_) if not ui.locked then ui.scene = self_.scene; ui.editing = true; Panel:Refresh() end end)
        b:SetScript("OnEnter", function(self_)
            GameTooltip:SetOwner(self_, "ANCHOR_TOP"); GameTooltip:SetText(WV.SCENE_NAME[self_.scene], 1, 0.82, 0.4)
            GameTooltip:AddLine(ui.locked and "Wrapping is closed." or "Pick this scene for your globe.", 1, 1, 1, true); GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ui.tiles[i] = b
    end
    ui.scenesDim = c:CreateTexture(nil, "ARTWORK", nil, 6); ui.scenesDim:SetColorTexture(0, 0, 0, 0.45)
    ui.scenesDim:SetSize(520, 200); at(ui.scenesDim, c, 765, 314)

    ------------------------------------------------------------------ About: the odds, and the side box
    ui.odds = {}
    for i, x in ipairs({ 370, 513, 657, 800 }) do
        local fs = txt(c, 17, "serifBold", CREAM, "CENTER"); fs:SetSize(90, 22); fs:SetPoint("CENTER", c, "TOPLEFT", x, -779)
        ui.odds[i] = fs
    end
    ui.double = txt(c, 22, "capsBold", { 1, 0.85, 0.35 }); at(ui.double, c, 880, 748)
    ui.sideBox = c:CreateTexture(nil, "ARTWORK"); ui.sideBox:SetColorTexture(0.02, 0.02, 0.04, 0.72); ui.sideBox:SetSize(400, 190); at(ui.sideBox, c, 884, 556)
    ui.sideChips, ui.sideRows = {}, {}
    for i, def in ipairs({ { "chain", "Chain of Gifts" }, { "collection", "Collection" }, { "organize", "Organize" } }) do
        local b = CreateFrame("Button", nil, c); b:SetSize(128, 24); at(b, c, 888 + (i - 1) * 132, 560)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.35, 0.25, 0.10, 0.6)
        b.lbl = txt(b, 15, "serifBold", CREAM, "CENTER"); b.lbl:SetPoint("CENTER"); b.lbl:SetText(def[2])
        b.view = def[1]
        b:SetScript("OnClick", function(self_) ui.side = self_.view; Panel:Refresh() end)
        ui.sideChips[i] = b
    end
    for i = 1, 8 do
        local r = txt(c, 15, "serifBold", CREAM); r:SetSize(392, 18); at(r, c, 892, 592 + (i - 1) * 19)
        ui.sideRows[i] = r
    end
    ui.sideScroll = 0
    local wheel = CreateFrame("Frame", nil, c); wheel:SetSize(400, 160); at(wheel, c, 884, 588)
    wheel:EnableMouseWheel(true)
    wheel:SetScript("OnMouseWheel", function(_, d) ui.sideScroll = math.max(0, (ui.sideScroll or 0) - d); Panel:Refresh() end)
    ui.drawBtn = CreateFrame("Button", nil, c); ui.drawBtn:SetSize(120, 26); at(ui.drawBtn, c, 1158, 748)
    ui.drawBtn.bg = ui.drawBtn:CreateTexture(nil, "BACKGROUND"); ui.drawBtn.bg:SetAllPoints(); ui.drawBtn.bg:SetColorTexture(0.75, 0.55, 0.18, 0.9)
    ui.drawBtn.lbl = txt(ui.drawBtn, 17, "serifBold", INK, "CENTER"); ui.drawBtn.lbl:SetPoint("CENTER"); ui.drawBtn.lbl:SetText("Draw")
    ui.drawBtn:SetScript("OnClick", function()
        if WV:Draw() then GuildOS:Print("Drew the Winter Veil circle. Every Outlaw's addon now shows them who they drew.") end
        Panel:Refresh()
    end)

    ------------------------------------------------------------------ the right: globe, note, button
    ui.globe = c:CreateTexture(nil, "ARTWORK"); ui.globe:SetSize(256, 256); at(ui.globe, c, 1352, 264)
    ui.giftGlow = c:CreateTexture(nil, "ARTWORK", nil, 1); ui.giftGlow:SetTexture(MEDIA .. "glow"); ui.giftGlow:SetBlendMode("ADD"); ui.giftGlow:SetSize(330, 330)
    ui.giftGlow:SetPoint("CENTER", c, "TOPLEFT", 1480, -395)
    ui.gift = c:CreateTexture(nil, "ARTWORK", nil, 2); ui.gift:SetTexture(MEDIA .. "gift"); ui.gift:SetSize(240, 240)
    ui.gift:SetPoint("CENTER", c, "TOPLEFT", 1480, -400)
    ui.flash = c:CreateTexture(nil, "OVERLAY", nil, 6); ui.flash:SetTexture(MEDIA .. "glow"); ui.flash:SetBlendMode("ADD"); ui.flash:SetSize(520, 520)
    ui.flash:SetPoint("CENTER", c, "TOPLEFT", 1480, -390); ui.flash:SetAlpha(0)
    ui.ribbon = c:CreateTexture(nil, "OVERLAY", nil, 3); ui.ribbon:SetTexture(MEDIA .. "ribbon"); ui.ribbon:SetSize(316, 79)
    ui.ribbon:SetPoint("CENTER", c, "TOPLEFT", 1480, -282)
    ui.ribbonLbl = txt(c, 26, "capsBold", { 1, 0.88, 0.50 }, "CENTER"); ui.ribbonLbl:SetSize(260, 32); ui.ribbonLbl:SetPoint("CENTER", c, "TOPLEFT", 1480, -284)
    ui.ribbonLbl:SetDrawLayer("OVERLAY", 7)
    -- The opening's effects (Panel:Ceremony): a dimmer over the column, turning light rays, a tinted glow and
    -- sparks. Hidden until a globe is opened; the rarer the globe, the more of them play.
    ui.fxDim = c:CreateTexture(nil, "BACKGROUND", nil, 7); ui.fxDim:SetColorTexture(0, 0, 0, 1)
    ui.fxDim:SetPoint("TOPLEFT", c, "TOPLEFT", P.right[1], -P.right[2]); ui.fxDim:SetSize(P.right[3], 300); ui.fxDim:SetAlpha(0)
    ui.fxRays = c:CreateTexture(nil, "ARTWORK", nil, 1); ui.fxRays:SetTexture(MEDIA .. "rays"); ui.fxRays:SetBlendMode("ADD")
    ui.fxRays:SetSize(460, 460); ui.fxRays:SetPoint("CENTER", c, "TOPLEFT", 1480, -395); ui.fxRays:SetAlpha(0)
    ui.fxTint = c:CreateTexture(nil, "ARTWORK", nil, 1); ui.fxTint:SetTexture(MEDIA .. "glow_white"); ui.fxTint:SetBlendMode("ADD")
    ui.fxTint:SetSize(360, 360); ui.fxTint:SetPoint("CENTER", c, "TOPLEFT", 1480, -395); ui.fxTint:SetAlpha(0)
    ui.fxFlash = c:CreateTexture(nil, "OVERLAY", nil, 5); ui.fxFlash:SetTexture(MEDIA .. "glow_white"); ui.fxFlash:SetBlendMode("ADD")
    ui.fxFlash:SetSize(560, 560); ui.fxFlash:SetPoint("CENTER", c, "TOPLEFT", 1480, -390); ui.fxFlash:SetAlpha(0)
    ui.sparks = {}
    -- the note card's title, over a patch of its own clean parchment
    ui.titlePatch = c:CreateTexture(nil, "ARTWORK", nil, 3); ui.titlePatch:SetTexture(MEDIA .. "right")
    ui.titlePatch:SetTexCoord(40 / 512, 300 / 512, 345 / 1024, 375 / 1024); ui.titlePatch:SetSize(260, 30); at(ui.titlePatch, c, 1349, 560)
    ui.noteTitle = txt(c, 22, "serifBold", INK, "CENTER"); ui.noteTitle:SetSize(270, 28); at(ui.noteTitle, c, 1344, 562)
    ui.noteTitle:SetDrawLayer("OVERLAY", 4)
    ui.note = CreateFrame("EditBox", nil, c)
    ui.note:SetMultiLine(true); ui.note:SetAutoFocus(false); ui.note:SetMaxLetters(WV.NOTE_MAX)
    ui.note:SetSize(270, 56); at(ui.note, c, 1344, 592)
    font(ui.note, 18, "italic"); ui.note:SetTextColor(INK[1], INK[2], INK[3]); ui.note:SetJustifyH("CENTER")
    ui.note:SetScript("OnEscapePressed", function(self_) self_:ClearFocus() end)
    ui.note:SetScript("OnTextChanged", function(_, user) if user then ui.editing = true; Panel:RefreshHint() end end)
    ui.noteRead = txt(c, 18, "italic", INK, "CENTER"); ui.noteRead:SetSize(270, 56); ui.noteRead:SetWordWrap(true); at(ui.noteRead, c, 1344, 594)
    ui.noteHolder = txt(c, 17, "italic", { 0.45, 0.35, 0.22 }, "CENTER"); ui.noteHolder:SetSize(270, 50); ui.noteHolder:SetWordWrap(true); at(ui.noteHolder, c, 1344, 600)
    local click = CreateFrame("Button", nil, c); click:SetSize(270, 56); at(click, c, 1344, 592)
    click:SetScript("OnClick", function() if ui.noteEditable then ui.note:SetFocus() end end)
    click:SetFrameLevel(ui.note:GetFrameLevel() - 1)
    ui.hint = txt(c, 17, "serifBold", GREEN, "CENTER"); ui.hint:SetSize(276, 24); at(ui.hint, c, 1341, 654)
    ui.big = CreateFrame("Button", nil, c); ui.big:SetSize(296, 74); at(ui.big, c, 1332, 710)
    ui.bigLbl = txt(ui.big, 36, "serifBold", INK2, "CENTER"); ui.bigLbl:SetPoint("CENTER", 0, -1)
    local bg = ui.big:CreateTexture(nil, "HIGHLIGHT"); bg:SetTexture(MEDIA .. "glow"); bg:SetBlendMode("ADD"); bg:SetAllPoints(); bg:SetAlpha(0.35)
    ui.bigDim = c:CreateTexture(nil, "OVERLAY", nil, 5); ui.bigDim:SetColorTexture(0, 0, 0, 0.45); ui.bigDim:SetSize(280, 58); at(ui.bigDim, c, 1340, 718)
    ui.big:SetScript("OnEnter", function(self_)
        if self_.tip then GameTooltip:SetOwner(self_, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(self_.tip, 1, 1, 1, true); GameTooltip:Show() end
    end)
    ui.big:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ------------------------------------------------------------------ wiring
    ui.vol:SetScript("OnClick", function()
        if WV:IsIn() then WV:SetVolunteer(not (WV:Store().entrants[WV.KeyOf(WV.Me())] or {}).v)
        else ui.volWant = not ui.volWant end
        Panel:Refresh()
    end)
    ui.main:SetScript("OnClick", function()
        local act = ui.mainAct
        if act == "join" then
            WV:Join(ui.volWant)
            GuildOS:Print("You joined the Winter Veil Secret Santa! The draw is on Dec 15.")
        elseif act == "leave" then
            WV:Leave()
        elseif act == "draw" then
            if WV:Draw() then GuildOS:Print("Drew the Winter Veil circle.") end
        elseif act == "mirror" then
            local f = ui.big:GetScript("OnClick"); if f then f() end
            return
        end
        Panel:Refresh()
    end)
    ui.big:SetScript("OnClick", function()
        local act = ui.bigAct
        if act == "wrap" then
            local ok, err = WV:Wrap(ui.scene, ui.note:GetText())
            if ok then
                ui.editing = false; ui.note:ClearFocus()
                GuildOS:Print("Wrapped! Your globe is on its way.")
            else
                GuildOS:Print("|cffff6060" .. tostring(err) .. "|r")
            end
        elseif act == "again" then
            ui.editing = true
        elseif act == "open" then
            Panel:Ceremony()
            return
        elseif act == "collection" then
            ui.side = "collection"
        end
        Panel:Refresh()
    end)
    WV:Listen(function() if panel:IsVisible() then Panel:Refresh() end end)
    panel:HookScript("OnShow", function() Panel.ui = ui; Panel:Refresh() end)
    local ticker = 0
    c:SetScript("OnUpdate", function(_, e)
        ticker = ticker + e
        if ticker > 30 then ticker = 0; Panel:Refresh() end
        if ui.cer then Panel:_CeremonyStep(e) end
    end)
    self:Refresh()
end

-- The Chimney, the timeline, Tinsel.
function Panel:_Left(ph, ch)
    local ui = self.ui
    local drawn = ch.pairs > 0
    ui.pct:SetShown(drawn); ui.track:SetShown(drawn); ui.fill:SetShown(drawn)
    for _, t in ipairs(ui.barEdge) do t:SetShown(drawn) end
    if drawn then
        local p = math.floor((ch.share or 0) * 100 + 1e-9)
        ui.pct:SetText(p .. "%")
        ui.fill:SetWidth(math.max(1, 196 * (ch.share or 0))); ui.fill:SetTexCoord(0, math.max(0.02, ch.share or 0), 0, 1)
        if ch.full then
            ui.w1:SetText("|cffffd36aFULL!|r"); ui.w2:SetText(string.format("%d of %d", ch.wrapped, ch.pairs))
        else
            ui.w1:SetText("Wrapped"); ui.w2:SetText(string.format("%d of %d", ch.wrapped, ch.pairs))
        end
        ui.w1:ClearAllPoints(); at(ui.w1, ui.c, 39, 330); ui.w2:ClearAllPoints(); at(ui.w2, ui.c, 39, 358)
    else
        ui.w1:SetText("|cffd9b46aLights at|r"); ui.w2:SetText("|cffd9b46athe draw|r")
        ui.w1:ClearAllPoints(); at(ui.w1, ui.c, 39, 262); ui.w2:ClearAllPoints(); at(ui.w2, ui.c, 39, 296)
    end
    local mine = WV:MyWrap()
    local say
    if ph == "joining" then say = WV:IsIn() and "You're on the list! I'll shake the hat on Dec 15." or "The workshop is open! Join and I'll handle the wrapping paper."
    elseif ph == "closed" then say = "Names in the hat! An officer shakes it any minute now."
    elseif ph == "wrapping" then
        if ch.full then say = "The Chimney is full! Everyone's odds are doubled!"
        elseif not WV:MyReceiver() then say = "Wrapping season! Cheer the Chimney on."
        elseif mine then say = "Wrapped! Lovely bow. Mostly lovely."
        else say = "Your Outlaw is waiting! Pick a scene and wrap it." end
    elseif ph == "wrapped" then say = ch.full and "Chimney's full and so am I. Cookies. Opening on Dec 25!" or "Wrapping's closed. I'm guarding the presents. Mostly."
    else say = "Merry Winter Veil! Open it, open it, open it!" end
    ui.say:SetText(say)
    -- the timeline: what is done is checked, what comes next glows
    local done = ({ joining = 1, closed = 1, wrapping = 2, wrapped = 3, open = 4 })[ph] or 1
    for i, s in ipairs(ui.steps) do
        s.check:SetShown(i > 1 and i <= done)
        s.glow:SetShown(i == done + 1); s.glow:SetAlpha(0.7)
    end
end

-- The event panel (middle left) and the scenes.
function Panel:_Middle(ph, ch)
    local ui = self.ui
    local inDraw, recv = WV:MyReceiver() ~= nil, WV:MyReceiver()
    local isIn = WV:IsIn()
    local n = #WV:Entrants()
    local head, desc, main, mainAct, count, showVol
    if ph == "joining" then
        if isIn then
            head, desc, main, mainAct = "You're in!", "The draw is on Dec 15. Who you drew shows up right here, and only to you.", "Leave", "leave"
        else
            head, desc, main, mainAct = "Join the Secret Santa", "Be part of the guild's Winter Veil tradition! Join to receive your Secret Santa assignment and wrap a snow globe for your partner.", "Join the Secret Santa", "join"
        end
        showVol = true
        count = n .. " Outlaw" .. (n == 1 and "" or "s") .. " joined"
    elseif ph == "closed" then
        head, desc = "Sign-ups are closed", "The names are in the hat. The first officer online runs the draw, and everyone's addon shows them who they drew."
        if WV:MayDraw() then main, mainAct = "Run the Draw", "draw" else main = "Draw soon" end
        count = n .. " Outlaws joined"
    elseif ph == "wrapping" or ph == "wrapped" then
        if inDraw then
            head = string.format("You drew: |cff%s%s|r", classHex(WV:ClassOf(recv)), WV:NameOf(recv))
            local cls = niceClass(WV:ClassOf(recv))
            if cls ~= "" then head = head .. " |cffd9b46a(" .. cls .. ")|r" end
            if ph == "wrapping" then
                if WV:MyWrap() then main = "Wrapped" else main, mainAct = "Wrap It", "mirror" end
                desc = "Pick a scene, write a note, and wrap it before Dec 22. Only you can see this."
                count = WV:MyWrap() and "|cff7bd67bYour globe is wrapped|r" or ("Wrapping closes in " .. countdown(WV.WRAP_UNTIL - WV:Now()))
            else
                main = "Opens Dec 25"
                desc = WV:MyWrap() and "Your globe is wrapped and waiting under the tree." or "Wrapping closed before you wrapped. Tinsel sent them one of his."
                count = "Opens in " .. countdown(WV.OPEN_AT - WV:Now())
            end
        else
            head, desc = "The workshop is busy", "Sign-ups closed before you joined, but you can still cheer the Chimney on. See you next Winter Veil!"
            main = ph == "wrapping" and "Wrapping Season" or "Opens Dec 25"
            count = ch.pairs .. " Outlaws in the draw"
        end
    else
        head = "Merry Winter Veil!"
        if inDraw and WV:ClaimClosed() and not WV:IsOpened() then main = "Closed Jan 1"
        elseif inDraw then main, mainAct = (WV:IsOpened() and "Collection" or "Open Globe"), "mirror"
        else main = "Merry Winter Veil" end
        desc = inDraw and (WV:IsOpened() and "Your globe is in your Collection for good." or WV:ClaimClosed() and "The opening window closed on Friday, January 1." or "Open your globe on the right. You have until Friday, January 1 to claim it. Opened globes go into your Collection for good.") or "The guild is opening their globes. See who gave whom on the Chain of Gifts."
        local opened = 0
        for _ in pairs(WV:Store().opens) do opened = opened + 1 end
        count = string.format("%d of %d globes opened", opened, ch.pairs)
    end
    ui.head:SetText(head)
    -- A long name and class would wrap onto the line below: step the size down until it fits one line.
    for _, sz in ipairs({ 32, 28, 25, 22, 19 }) do
        font(ui.head, sz, "serifBold"); ui.head:SetText(head)
        if ui.head:GetStringWidth() <= 436 then break end
    end
    ui.desc:SetText(desc); ui.count:SetText("—  " .. count .. "  —")
    ui.vol:SetShown(showVol and true or false); ui.volBoxCover:SetShown(not showVol)
    local ent = WV:Store().entrants[WV.KeyOf(WV.Me())]
    local volOn = (isIn and ent and ent.v) or (not isIn and ui.volWant)
    ui.volTick:SetShown(volOn and true or false)
    ui.mainAct = mainAct
    ui.main:SetShown(main ~= nil); ui.mainCover:SetShown(main == nil)
    ui.mainDim:SetShown(main ~= nil and mainAct == nil)
    ui.mainLbl:SetText(main or "")
    for _, sz in ipairs({ 27, 24, 21, 18 }) do
        font(ui.mainLbl, sz, "serifBold"); ui.mainLbl:SetText(main or "")
        if ui.mainLbl:GetStringWidth() <= 190 then break end
    end
    -- the scenes: pick while you may wrap; before the draw they preview
    ui.locked = not (ph == "joining" or ph == "closed" or (ph == "wrapping" and inDraw))
    ui.scenesDim:SetShown(ui.locked)
    for _, b in ipairs(ui.tiles) do
        local on = b.scene == ui.scene and not ui.locked
        b.glow:SetShown(on); for _, e in ipairs(b.edges) do e:SetShown(on) end
    end
end

-- The odds row, and the box on the About panel's right: the chain, the Collection, the officers' table.
function Panel:_About(ph, ch)
    local ui = self.ui
    local full = ch.full and ph ~= "joining" and ph ~= "closed"
    local odds = full and WV.ODDS_FULL or WV.ODDS
    for i, fs in ipairs(ui.odds) do fs:SetText("(" .. odds[i] .. "%)"); fs:SetTextColor(full and 1 or CREAM[1], full and 0.85 or CREAM[2], full and 0.35 or CREAM[3]) end
    ui.double:SetText(full and "DOUBLE CHANCES!" or "")
    -- which views there are
    local views = {}
    if ph == "open" then views.chain = true end
    if #WV:Collection() > 0 or ph == "open" then views.collection = true end
    if GuildOS:IsOfficer() then views.organize = true end
    if not views[ui.side or ""] then ui.side = (views.chain and "chain") or (views.organize and "organize") or (views.collection and "collection") or nil end
    local x = 888
    for _, b in ipairs(ui.sideChips) do
        b:SetShown(views[b.view] and true or false)
        if views[b.view] then
            b:ClearAllPoints(); at(b, ui.c, x, 560); x = x + 132
            b.bg:SetColorTexture(b.view == ui.side and 0.75 or 0.30, b.view == ui.side and 0.55 or 0.22, b.view == ui.side and 0.18 or 0.10, 0.85)
            b.lbl:SetTextColor(b.view == ui.side and INK[1] or CREAM[1], b.view == ui.side and INK[2] or CREAM[2], b.view == ui.side and INK[3] or CREAM[3])
        end
    end
    ui.sideBox:SetShown(ui.side ~= nil)
    local lines = {}
    if ui.side == "chain" then
        for _, r in ipairs(WV:Chain()) do
            local rc = RARITY_COLOR[r.rarity] or CREAM
            lines[#lines + 1] = string.format("%s  →  %s   |cff%02x%02x%02x%s|r  ·  %s", r.from, r.to, rc[1] * 255, rc[2] * 255, rc[3] * 255,
                WV.RARITY_NAME[r.rarity], WV.SCENE_NAME[r.scene])
        end
        if #lines == 0 then lines[1] = "|cffa89a80No globes opened yet. Only opened ones show here.|r" end
    elseif ui.side == "collection" then
        for _, g in ipairs(WV:Collection()) do
            local rc = RARITY_COLOR[g.rarity] or CREAM
            lines[#lines + 1] = string.format("%d  |cff%02x%02x%02x%s|r %s  ·  from %s%s", g.year or 0, rc[1] * 255, rc[2] * 255, rc[3] * 255,
                WV.RARITY_NAME[g.rarity] or "?", WV.SCENE_NAME[g.scene] or "?", g.from or "?", g.char and ("  (" .. g.char .. ")") or "")
        end
        if #lines == 0 then lines[1] = "|cffa89a80Your opened globes will live here.|r" end
    elseif ui.side == "organize" then
        local s = WV:Store()
        local p = WV:Pairs()
        local wrapped, total, vols = 0, 0, 0
        for _, k in ipairs(WV:Entrants()) do
            local e = s.entrants[k]
            local w = s.wraps[k]
            local hasW = w and p[k] and w.to == p[k]
            total = total + 1; if hasW then wrapped = wrapped + 1 end; if e.v then vols = vols + 1 end
            lines[#lines + 1] = string.format("|cff%s%s|r   %s%s", classHex(e.c), e.n, s.draw and (hasW and "|cff7bd67bwrapped|r" or "|cffa89a80not yet|r") or "|cff7bd67bjoined|r",
                e.v and "   |cffd9b46a+1 volunteer|r" or "")
        end
        table.insert(lines, 1, string.format("|cffd9b46a%d joined · %d volunteers%s · never shows who drew whom|r", total, vols,
            s.draw and (" · " .. wrapped .. " wrapped") or ""))
    end
    local maxScroll = math.max(0, #lines - #ui.sideRows)
    ui.sideScroll = math.min(ui.sideScroll or 0, maxScroll)
    for i, fs in ipairs(ui.sideRows) do
        local l = ui.side and lines[i + ui.sideScroll]
        fs:SetText(l or ""); fs:SetShown(l ~= nil)
    end
    ui.drawBtn:SetShown(ui.side == "organize" and WV:MayDraw())
end

-- The right: the globe or the gift, the note, the big button.
function Panel:_Right(ph, ch)
    local ui = self.ui
    local inDraw = WV:MyReceiver() ~= nil
    local mine = WV:MyWrap()
    local show, title, noteRead, holder, editable, big, bigAct, tip, ribbon = "globe", "Your Note:", nil, nil, false, "Wrap It", nil, nil, nil
    local hint
    if ph == "joining" or ph == "closed" then
        holder = "You write your note after the draw on Dec 15."
        hint = "40+ chars = +1 rarity tier!"
        tip = "Wrapping opens after the draw: " .. GuildOS:BothTimes(WV.JOIN_UNTIL) .. "."
    elseif ph == "wrapping" then
        if not inDraw then
            holder, hint, big = "You're not in this year's draw.", "", nil
        elseif mine and not ui.editing then
            show, title, noteRead = "gift", "A gift for " .. WV:NameOf(WV:MyReceiver()) .. "!", mine.note
            hint, big, bigAct = "Wrapped! Change it until Dec 22.", "Wrap Again", "again"
            ui.scene = mine.scene
        else
            editable, bigAct = true, "wrap"
            if mine then big = "Wrap Again" end
            title = "Note for " .. WV:NameOf(WV:MyReceiver()) .. ":"
        end
    elseif ph == "wrapped" then
        if inDraw and mine then
            show, title, noteRead = "gift", "A gift for " .. WV:NameOf(WV:MyReceiver()) .. "!", mine.note
        elseif inDraw then holder = "Wrapping closed before you wrapped." else holder = "You're not in this year's draw." end
        hint, big, tip = "Opens in " .. countdown(WV.OPEN_AT - WV:Now()), "Opens Dec 25", "Globes open " .. GuildOS:BothTimes(WV.OPEN_AT) .. "."
    else -- open
        local g = WV:Received()
        if not g then
            holder, hint, big = "You weren't in this year's draw.", "", nil
        elseif not WV:IsOpened() and WV:ClaimClosed() then
            show, title, holder, hint, big = "gift", "Too late, sorry!", "The opening window closed on Jan 1.", "", nil
        elseif not WV:IsOpened() then
            show, title, holder, hint, big, bigAct = "gift", "A gift for you!", "From someone in the guild...", "Open it by Friday, Jan 1!", "Open Globe", "open"
        else
            show, ui.scene, ribbon = "globe", g.scene, g.rarity
            title, noteRead = (g.host and "A letter from " or "From ") .. (g.from or "?") .. ":", g.note ~= "" and g.note or "(no note)"
            hint = g.caprice and "Caprice note: +1 rarity tier!" or (g.host and "From the workshop itself!" or WV.SCENE_NAME[g.scene])
            big, bigAct = "Collection", "collection"
        end
    end
    local cer = ui.cer
    if cer and cer.phase ~= "reveal" then
        -- Nothing gives the globe away before it opens: no rarity, no sender, no note.
        show, ribbon, noteRead, title, holder, hint, big = "gift", nil, nil, "A gift for you!", "Something is stirring inside...", "", nil
    end
    if cer and cer.phase == "reveal" and cer.g.rehearsal then show, ribbon = "globe", cer.g.rarity end
    local revealing = cer and cer.phase == "reveal"
    ui.right:SetShown(show == "globe" and not revealing); ui.rightEmpty:SetShown(show ~= "globe" or revealing)
    ui.globe:SetShown(show == "globe"); ui.globe:SetTexture(MEDIA .. "globe_" .. (ui.scene or "cabin"))
    ui.gift:SetShown(show == "gift"); ui.giftGlow:SetShown(show == "gift"); ui.giftGlow:SetAlpha(ph == "open" and 0.9 or 0.5)
    ui.ribbon:SetShown(ribbon ~= nil); ui.ribbonLbl:SetShown(ribbon ~= nil)
    if ribbon then
        ui.ribbonLbl:SetText(string.upper(WV.RARITY_NAME[ribbon]))
        local rc = RARITY_COLOR[ribbon]; ui.ribbonLbl:SetTextColor(math.min(1, rc[1] + 0.2), math.min(1, rc[2] + 0.1), rc[3])
    end
    ui.titlePatch:Show(); ui.noteTitle:SetText(title)
    ui.noteEditable = editable
    ui.note:SetShown(editable); ui.note:EnableMouse(editable)
    if editable and not ui.note:HasFocus() and not ui._typed then
        ui.note:SetText(mine and mine.note or ""); ui._typed = true
    end
    if not editable then ui._typed = false end
    ui.noteRead:SetShown(noteRead ~= nil); ui.noteRead:SetText(noteRead or "")
    ui.noteHolder:SetShown(noteRead == nil and not editable and holder ~= nil); ui.noteHolder:SetText(holder or "")
    ui.hintFixed = hint
    self:RefreshHint()
    ui.bigAct = bigAct
    ui.big:SetShown(big ~= nil); ui.bigLbl:SetText(big or "")
    for _, sz in ipairs({ 36, 32, 28, 25, 22 }) do
        font(ui.bigLbl, sz, "serifBold"); ui.bigLbl:SetText(big or "")
        if ui.bigLbl:GetStringWidth() <= 168 then break end
    end
    ui.big.tip = tip
    ui.bigDim:SetShown(big ~= nil and bigAct == nil)
end

function Panel:RefreshHint()
    local ui = self.ui
    if ui.noteEditable then
        local ok, clean = WV.CleanNote(ui.note:GetText())
        local n = WV.Utf8Len(ok and clean or (ui.note:GetText() or ""))
        if not ok then
            ui.hint:SetText("|cffb03020" .. clean .. "|r")
        elseif n >= WV.CAPRICE then
            ui.hint:SetText(n .. " / 80  ·  Caprice! +1 rarity tier")
        else
            ui.hint:SetText(n .. " / 80  ·  40+ chars = +1 rarity tier!")
        end
    else
        ui.hint:SetText(ui.hintFixed or "")
    end
end

function Panel:Refresh()
    local ui = self.ui
    if not ui then return end
    local ph, ch = WV:Phase(), WV:Chimney()
    local may = WV:MayPreview()
    for _, st in ipairs(ui.steps) do if st.hit then st.hit:Show() end end   -- everyone: the stage times; the GM: its preview
    if ui.pvBar then ui.pvBar:SetShown(WV.demo ~= nil) end
    if not WV.demo then ui.previewStage = nil end
    self:_Left(ph, ch)
    self:_Middle(ph, ch)
    self:_About(ph, ch)
    self:_Right(ph, ch)
end

-- The opening. The globe's rarity is known the moment it is opened, and the show grows with it:
--   common     a short shake and a warm flash
--   rare       a longer shake, the gift lifts, a blue glow and a burst of sparks
--   epic       the column dims, purple light rays turn, the shake builds, a bigger burst, the ribbon bounces in
--   legendary  a drumroll, the column goes dark, the gift rises and trembles, orange rays, a double flash,
--              a shower of sparks and the ribbon slams in
local CER = {
    common    = { build = 1.2, amp = 7,  lift = 0,  dim = 0,    rays = 0,    sparks = 0,  tint = { 1.00, 0.85, 0.60 }, bounce = 0,    reveal = 1.0, sound = 878 },
    rare      = { build = 1.7, amp = 8,  lift = 8,  dim = 0.25, rays = 0,    sparks = 16, tint = { 0.40, 0.70, 1.00 }, bounce = 0.15, reveal = 1.3, sound = 878 },
    epic      = { build = 2.3, amp = 10, lift = 16, dim = 0.50, rays = 0.55, sparks = 30, tint = { 0.75, 0.40, 1.00 }, bounce = 0.30, reveal = 1.7, sound = 888 },
    legendary = { build = 3.3, amp = 13, lift = 26, dim = 0.75, rays = 0.85, sparks = 48, tint = { 1.00, 0.58, 0.12 }, bounce = 0.45, reveal = 2.3, sound = 888,
                  drum = true, double = true },
}
local GIFT_X, GIFT_Y = 1480, -400
local DRUMROLL = "Interface\\AddOns\\OutlawOS\\Media\\Sounds\\drumroll.mp3"

-- `force`: the Guild Master's rehearsal of one rarity (/veil ceremony <rarity>). Nothing is opened or sent.
function Panel:Ceremony(force)
    local ui = self.ui
    if ui.cer then return end
    local g
    if force then
        if not CER[force] then return end
        g = { rarity = force, scene = ui.scene or "cabin", from = WV.HOST, rehearsal = true }
    else
        g = WV:Open()
        if not g then return end
    end
    local p = CER[g.rarity] or CER.common
    ui.cer = { t = 0, g = g, p = p, phase = "build" }
    local tint = p.tint
    ui.fxTint:SetVertexColor(tint[1], tint[2], tint[3]); ui.fxRays:SetVertexColor(tint[1], tint[2], tint[3])
    ui.fxFlash:SetVertexColor(math.min(1, tint[1] + 0.3), math.min(1, tint[2] + 0.3), math.min(1, tint[3] + 0.3))
    if p.drum then pcall(PlaySoundFile, DRUMROLL, "Master") else pcall(PlaySound, 862) end
    self:Refresh()
end

local function spark(ui, i)
    local s = ui.sparks[i]
    if not s then
        s = ui.c:CreateTexture(nil, "OVERLAY", nil, 6); s:SetTexture(MEDIA .. "glow_white"); s:SetBlendMode("ADD")
        ui.sparks[i] = s
    end
    return s
end

function Panel:_CeremonyStep(e)
    local ui = self.ui
    local k = ui.cer
    k.t = k.t + e
    local t, p = k.t, k.p
    local D = p.build
    if k.phase == "build" then
        local x = math.min(1, t / D)
        -- the shake grows as it goes; the rarer, the higher the gift lifts
        local amp = p.amp * (0.35 + 0.65 * x)
        local freq = 30 + 20 * x
        local dx = math.sin(t * freq) * amp
        local dy = -p.lift * x + math.cos(t * freq * 0.7) * amp * 0.25
        ui.gift:ClearAllPoints(); ui.gift:SetPoint("CENTER", ui.c, "TOPLEFT", GIFT_X + dx, GIFT_Y - dy)
        pcall(ui.gift.SetRotation, ui.gift, math.sin(t * freq * 0.8) * 0.06 * (0.5 + x))
        ui.fxDim:SetAlpha(p.dim * math.min(1, t / 0.6))
        ui.fxTint:SetAlpha((0.25 + 0.55 * x) * (0.75 + 0.25 * math.sin(t * (6 + 10 * x))))
        ui.fxTint:SetSize(300 + 120 * x, 300 + 120 * x)
        if p.rays > 0 then
            ui.fxRays:SetAlpha(p.rays * x); pcall(ui.fxRays.SetRotation, ui.fxRays, t * 0.6)
        end
        if t >= D then k.phase, k.t = "flash", 0 end
    elseif k.phase == "flash" then
        local a = math.min(1, t / 0.35)
        ui.fxFlash:SetAlpha(a); ui.flash:SetAlpha(a * 0.6); ui.gift:SetAlpha(1 - a)
        ui.fxFlash:SetSize(420 + 220 * a, 420 + 220 * a)
        if t >= 0.35 then
            k.phase, k.t = "reveal", 0
            ui.gift:SetAlpha(1); pcall(ui.gift.SetRotation, ui.gift, 0)
            ui.gift:ClearAllPoints(); ui.gift:SetPoint("CENTER", ui.c, "TOPLEFT", GIFT_X, GIFT_Y)
            self:Refresh()
            ui.globe:SetAlpha(0); ui.ribbon:SetAlpha(0); ui.ribbonLbl:SetAlpha(0)
            pcall(PlaySound, p.sound)
            if p.double then pcall(PlaySound, 8959) end
            -- sparks: out from the centre, then falling
            k.sp = {}
            for i = 1, p.sparks do
                local ang = math.random() * math.pi * 2
                local v = 140 + math.random() * (p.double and 300 or 200)
                k.sp[i] = { vx = math.cos(ang) * v, vy = math.sin(ang) * v + 60, x = 0, y = 0, size = 8 + math.random() * 14, life = 0.8 + math.random() * 1.0 }
                local s = spark(ui, i)
                local tt = p.tint
                s:SetVertexColor(math.min(1, tt[1] + 0.25), math.min(1, tt[2] + 0.25), math.min(1, tt[3] + 0.25))
                s:SetSize(k.sp[i].size, k.sp[i].size); s:Show()
            end
        end
    elseif k.phase == "reveal" then
        local R = p.reveal
        -- the flash fades (a legendary flashes twice), the globe comes up
        local f = math.max(0, 1 - t / 0.9)
        if p.double and t > 0.25 and t < 0.75 then f = math.max(f, 1 - math.abs(t - 0.45) / 0.3) end
        ui.fxFlash:SetAlpha(f); ui.flash:SetAlpha(f * 0.5)
        local a = math.min(1, t / 0.6)
        ui.globe:SetAlpha(a)
        -- the ribbon drops in after the globe, with a bounce for the rarer ones
        local rb = math.max(0, math.min(1, (t - 0.35) / 0.5))
        ui.ribbon:SetAlpha(rb); ui.ribbonLbl:SetAlpha(rb)
        local sc = 1 + p.bounce * math.sin(math.pi * rb) + (p.double and (1 - rb) * 0.6 or 0) * (rb > 0 and 1 or 0)
        ui.ribbon:SetSize(316 * sc, 79 * sc)
        font(ui.ribbonLbl, math.floor(26 * sc + 0.5), "capsBold")
        -- rays keep turning, then fade; the dimmer lifts
        local out = math.max(0, math.min(1, (t - (R - 0.7)) / 0.7))
        if p.rays > 0 then ui.fxRays:SetAlpha(p.rays * (1 - out)); pcall(ui.fxRays.SetRotation, ui.fxRays, (D + t) * 0.6) end
        ui.fxTint:SetAlpha(0.6 * (1 - out))
        ui.fxDim:SetAlpha(p.dim * (1 - out))
        for i, sp in ipairs(k.sp or {}) do
            local s = ui.sparks[i]
            sp.x = sp.x + sp.vx * e; sp.y = sp.y + sp.vy * e
            sp.vy = sp.vy - 260 * e; sp.vx = sp.vx * (1 - 0.8 * e)
            local life = 1 - t / sp.life
            if life <= 0 then s:Hide()
            else
                s:ClearAllPoints(); s:SetPoint("CENTER", ui.c, "TOPLEFT", GIFT_X + sp.x, GIFT_Y + 10 + sp.y)
                s:SetAlpha(life)
            end
        end
        if t >= R then
            -- done: everything back as it was
            for _, s in ipairs(ui.sparks) do s:Hide() end
            ui.fxDim:SetAlpha(0); ui.fxRays:SetAlpha(0); ui.fxTint:SetAlpha(0); ui.fxFlash:SetAlpha(0); ui.flash:SetAlpha(0)
            ui.globe:SetAlpha(1); ui.ribbon:SetAlpha(1); ui.ribbonLbl:SetAlpha(1)
            ui.ribbon:SetSize(316, 79); font(ui.ribbonLbl, 26, "capsBold")
            local g = k.g
            ui.cer = nil
            self:Refresh()
            if g.rehearsal then
                GuildOS:Print("Rehearsal: " .. (g.rarity == "epic" and "an " or "a ") .. WV.RARITY_NAME[g.rarity] .. " opening. Nothing was opened or sent.")
            else
                GuildOS:Print(string.format("You opened %s |cffffd36a%s|r %s globe from %s!", g.rarity == "epic" and "an" or "a", WV.RARITY_NAME[g.rarity], WV.SCENE_NAME[g.scene], g.from))
            end
        end
    end
end
