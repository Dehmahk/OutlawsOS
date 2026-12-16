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
local OVX, OVY = 10, 13   -- the pages reach past the hub's margins (10 at the sides, 13 at the bottom) to the window's own edge
local STRIP = 52   -- the tab strip above the event page (below the icicles that hang from the top)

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

-- The tab strip and the pages behind it. The Event is the mockup; Gallery, Snowballs, Chain of Gifts and Keepsakes are
-- pages built here, each in a host that fills the space below the strip.
local TAB_DEFS = {
    { "event", "The Event", "icon_calendar" }, { "gallery", "Gallery", "icon_trophy" }, { "snow", "Snowballs", "icon_activity" },
    { "chain", "Chain of Gifts", "icon_members" }, { "keepsakes", "Keepsakes", "icon_circle" },
}
function Panel:_BuildTabs(panel, body, ui)
    local UI = GuildOS.UI
    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -20); bar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -20); bar:SetHeight(30)
    if UI.StyleSubTabBar then UI:StyleSubTabBar(bar) end
    ui.tabBar, ui.tabs, ui.hosts, ui.view = bar, {}, {}, "event"
    local Art = GuildOS.Art
    for _, d in ipairs(TAB_DEFS) do
        local icon = Art and Art.Active and Art.Active() and Art.Tex and Art.Tex(d[3]) or nil
        local b = UI:CreateTab(bar, d[2], 120, true, icon)
        b.iconPad = b.artIcon and 23 or 0
        b:SetWidth(math.max(100, math.ceil(b.label:GetStringWidth()) + 30 + b.iconPad))
        b:SetScript("OnClick", function() Panel:GoTab(d[1]) end)
        b.view = d[1]
        ui.tabs[d[1]] = b
        if d[1] ~= "event" then
            local h = CreateFrame("Frame", nil, panel, "BackdropTemplate")
            -- the framed pages (Gallery, Snowballs) run to the window's edge; the others keep the hub's margins
            local bleed = (d[1] == "gallery" or d[1] == "snow")
            h:SetPoint("TOPLEFT", body, "TOPLEFT", bleed and 0 or OVX, 0); h:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", bleed and 0 or -OVX, bleed and 0 or OVY)
            h:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" }); h:SetBackdropColor(0.02, 0.03, 0.06, 0.96)
            h:Hide()
            ui.hosts[d[1]] = h
        end
    end
    ui.hGallery, ui.hSnow, ui.hChain, ui.hKeep = ui.hosts.gallery, ui.hosts.snow, ui.hosts.chain, ui.hosts.keepsakes
    function ui.layoutTabs()
        local x = 0
        for _, d in ipairs(TAB_DEFS) do
            local b = ui.tabs[d[1]]
            local on = true
            if d[1] == "chain" then on = ui.chainOn and true or false end
            if d[1] == "keepsakes" then on = GuildOS.Keepsakes ~= nil end
            b:SetShown(on)
            if on then b:ClearAllPoints(); b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, 0); x = x + b:GetWidth() + 4 end
        end
    end
    ui.layoutTabs()
end

function Panel:_ShowView()
    local ui = self.ui
    if not ui or not ui.tabs then return end
    local v = ui.view or "event"
    if v == "chain" and not ui.chainOn then v = "event"; ui.view = v end
    ui.body:SetShown(v == "event")
    for id, h in pairs(ui.hosts) do h:SetShown(id == v) end
    for id, b in pairs(ui.tabs) do b:SetActive(id == v) end
    if v == "gallery" then self:_PaintGallery()
    elseif v == "snow" then self:_PaintSnow()
    elseif v == "chain" then self:_PaintChain()
    elseif v == "keepsakes" then self:_PaintKeep() end
end

-- Chain of Gifts: who gave to whom (after the opening: only opened globes show).
function Panel:_PaintChain()
    local ui = self.ui
    local f = ui.chainCard
    if not f then
        f = CreateFrame("Frame", nil, ui.hChain, "BackdropTemplate")
        f:SetSize(860, 640); f:SetPoint("CENTER")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.06, 0.11, 1); f:SetBackdropBorderColor(0.85, 0.66, 0.30, 1)
        f.title = txt(f, 26, "serifBold", GOLD, "CENTER"); f.title:SetSize(860, 34); f.title:SetPoint("TOP", 0, -16)
        f.sub = txt(f, 14, "italic", CREAM, "CENTER"); f.sub:SetSize(800, 20); f.sub:SetPoint("TOP", 0, -52)
        f.title:SetText("The Chain of Gifts")
        f.rows = {}
        for i = 1, 20 do
            local fs = txt(f, 16, "serifBold", CREAM, "LEFT"); fs:SetSize(800, 22); fs:SetPoint("TOPLEFT", 30, -90 - (i - 1) * 26)
            f.rows[i] = fs
        end
        f.pageT = txt(f, 13, "serif", DIM, "CENTER"); f.pageT:SetSize(500, 20); f.pageT:SetPoint("BOTTOM", 0, 14)
        f:EnableMouseWheel(true)
        f:SetScript("OnMouseWheel", function(_, d) ui.chainScroll = math.max(0, (ui.chainScroll or 0) - d * 3); Panel:_PaintChain() end)
        ui.chainCard = f
    end
    local lines = {}
    for _, r in ipairs(WV:Chain()) do
        local rc = RARITY_COLOR[r.rarity] or CREAM
        lines[#lines + 1] = string.format("%s  >  %s   |cff%02x%02x%02x%s|r  -  %s", r.from, r.to, rc[1] * 255, rc[2] * 255, rc[3] * 255,
            WV.RARITY_NAME[r.rarity] or "?", WV.SCENE_NAME[r.scene] or "?")
    end
    f.sub:SetText("Who gave a globe to whom, and what it turned out to be. Only opened globes show.")
    local maxScroll = math.max(0, #lines - #f.rows)
    ui.chainScroll = math.min(ui.chainScroll or 0, maxScroll)
    for i, fs in ipairs(f.rows) do
        local l = lines[i + ui.chainScroll]
        fs:SetText(l or ""); fs:SetShown(l ~= nil)
    end
    if #lines == 0 then f.rows[1]:SetText("|cffa89a80No globes opened yet.|r"); f.rows[1]:Show() end
    f.pageT:SetText(#lines > #f.rows and (#lines .. " gifts  -  scroll for more") or (#lines .. " gift" .. (#lines == 1 and "" or "s")))
end

-- Keepsakes: your own shelves, the same view as My Toon's Keepsakes Collection.
function Panel:_PaintKeep()
    local ui = self.ui
    local K = GuildOS.Keepsakes
    if not K or not K.BuildView then return end
    if not ui.keepView then
        local ok, V = pcall(K.BuildView, K, ui.hKeep)
        if not ok or not V then return end
        V.root:SetPoint("TOPLEFT", 10, -10); V.root:SetPoint("BOTTOMRIGHT", -10, 10)
        V.onBack = function() Panel:GoTab("event") end
        ui.keepView = V
    end
    ui.keepView.root:Show()
    if ui.keepView.paint then ui.keepView.paint() end
end

function Panel:GoTab(id)
    local ui = self.ui
    if not ui or not ui.tabs then return end
    if not (ui.panel and ui.panel:IsVisible()) then
        if GuildOS.Festivals then GuildOS.Festivals:Open("winterveil") end
        ui = self.ui
        if not ui or not ui.tabs then return end
    end
    ui.view = id
    self:_ShowView()
end

-- The event page is one fixed picture (1656x810), so in a window wider than that it stands in the middle with a strip
-- of window either side. The strips are filled with the cabin scene the frames carry at their edges (the left of
-- gal_l, the right of gal_r), so the page sits in a room rather than on black. At most WING design pixels each.
local WING = 150
function Panel:_FitWings(body, c, w, h, sc)
    local g = (w - W_ * sc) / 2
    local gd = math.min(g / sc, WING)
    local wg = body.wings
    if not wg then
        wg = {}
        for _, side in ipairs({ "l", "r" }) do
            local t = body:CreateTexture(nil, "BACKGROUND")
            t:SetTexture(MEDIA .. (side == "l" and "gal_l" or "gal_r"))
            wg[side] = t
        end
        body.wings = wg
    end
    if gd < 2 then wg.l:Hide(); wg.r:Hide(); return end
    local wpx, hpx = gd * sc, H_ * sc
    wg.l:SetSize(wpx, hpx); wg.l:ClearAllPoints(); wg.l:SetPoint("RIGHT", c, "LEFT", 0, 0)
    wg.l:SetTexCoord(0, gd / 512, 0, H_ / 1024); wg.l:Show()
    wg.r:SetSize(wpx, hpx); wg.r:ClearAllPoints(); wg.r:SetPoint("LEFT", c, "RIGHT", 0, 0)
    wg.r:SetTexCoord((414 - gd) / 512, 414 / 512, 0, H_ / 1024); wg.r:Show()
end

function Panel:Build(panel)
    local ui = { scene = "cabin", side = nil, editing = false }
    self.ui = ui
    ui.panel = panel
    -- A strip of tabs along the top (The Event, Gallery, Snowballs, Chain of Gifts, Keepsakes); the event page
    -- below it is the original mockup, the others are pages of their own.
    local body = CreateFrame("Frame", nil, panel)
    body:SetPoint("TOPLEFT", panel, "TOPLEFT", -OVX, -STRIP); body:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", OVX, -OVY)
    ui.body = body
    local c = CreateFrame("Frame", nil, body)
    c:SetSize(W_, H_)
    c:SetPoint("CENTER", body, "CENTER", 0, 0)
    local function fit()
        local w, h = body:GetWidth() or 0, body:GetHeight() or 0
        if w > 10 and h > 10 then
            local sc = math.min(w / W_, h / H_)
            c:SetScale(sc)
            Panel:_FitWings(body, c, w, h, sc)
        end
    end
    body:HookScript("OnSizeChanged", fit)
    fit()
    self:_BuildTabs(panel, body, ui)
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
    -- While you wrap: a 3-step checklist where the big button would be (Wrap It lives under the note only).
    ui.todo = CreateFrame("Frame", nil, c); ui.todo:SetSize(446, 112); at(ui.todo, c, 296, 376)
    ui.todo:SetFrameLevel(c:GetFrameLevel() + 6)
    local tbg = ui.todo:CreateTexture(nil, "BACKGROUND"); tbg:SetAllPoints(); tbg:SetColorTexture(0.03, 0.03, 0.05, 1)
    ui.todo.rows = {}
    for i, label in ipairs({ "Pick a scene", "Write a note", "Wrap it" }) do
        local y = 4 + (i - 1) * 36
        local r = {}
        r.num = txt(ui.todo, 22, "serifBold", GOLD, "CENTER"); r.num:SetSize(30, 30); at(r.num, ui.todo, 4, y + 3); r.num:SetText(i)
        r.check = ui.todo:CreateTexture(nil, "ARTWORK"); r.check:SetTexture(MEDIA .. "step_check"); r.check:SetSize(30, 30); at(r.check, ui.todo, 4, y)
        r.lbl = txt(ui.todo, 21, "serifBold", CREAM); r.lbl:SetSize(200, 30); at(r.lbl, ui.todo, 44, y + 4); r.lbl:SetText(label)
        r.stat = txt(ui.todo, 17, "italic", GOLD, "RIGHT"); r.stat:SetSize(230, 30); at(r.stat, ui.todo, 206, y + 6)
        ui.todo.rows[i] = r
    end
    ui.todo:Hide()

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
    ui.hint = txt(c, 17, "serifBold", { 0.07, 0.24, 0.04 }, "CENTER"); ui.hint:SetSize(276, 24); at(ui.hint, c, 1341, 654)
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
            Panel:ShowGallery("gallery")
        end
        Panel:Refresh()
    end)
    WV:Listen(function() if panel:IsVisible() then Panel:Refresh() end end)
    panel:HookScript("OnShow", function() Panel.ui = ui; Panel:Refresh(); Panel:_ShowView() end)
    Panel:_Ambience(panel, c, ui)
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
    if ui.sayMain ~= say then ui.sayMain = say; Panel:Speak(say) end
    ui.sayPhase = ph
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
    ui.todoOn = false; ui.trioOn = false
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
                ui.todoOn = true            -- the checklist stands in for the button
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
        elseif inDraw and WV:IsOpened() then main, ui.trioOn = nil, true
        elseif inDraw then main, mainAct = "Open Globe", "mirror"
        else main = "Merry Winter Veil" end
        desc = inDraw and (WV:IsOpened() and "Your globe is in your Collection for good. Say thanks, look at your keepsakes or browse the gallery." or WV:ClaimClosed() and "The opening window closed on Friday, January 1." or "Open your globe on the right. You have until Friday, January 1 to claim it. Opened globes go into your Collection for good.") or "The guild is opening their globes. See who gave whom on the Chain of Gifts."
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
    ui.todo:SetShown(ui.todoOn); self:_Todo()
    ui.mainDim:SetShown(main ~= nil and mainAct == nil)
    ui.mainLbl:SetText(main or "")
    for _, sz in ipairs({ 27, 24, 21, 18 }) do
        font(ui.mainLbl, sz, "serifBold"); ui.mainLbl:SetText(main or "")
        if ui.mainLbl:GetStringWidth() <= 190 then break end
    end
    self:_UpdateExtras()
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
    ui.chainOn = ph == "open"
    if ui.layoutTabs then ui.layoutTabs() end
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
        for _, g in ipairs(Panel:CollectionList()) do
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
            hint = g.caprice and "Long note: +1 rarity tier!" or (g.host and "From the workshop itself!" or WV.SCENE_NAME[g.scene])
            big, bigAct = "Gallery", "collection"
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

-- The wrapping checklist: each step ticks off as you go.
function Panel:_Todo()
    local ui = self.ui
    if not (ui and ui.todo and ui.todoOn) then return end
    local wrapped = WV:MyWrap() ~= nil
    local rows = ui.todo.rows
    local function set(i, done, stat)
        rows[i].check:SetShown(done); rows[i].num:SetShown(not done)
        local c = done and { 0.55, 0.85, 0.50 } or CREAM
        rows[i].lbl:SetTextColor(c[1], c[2], c[3]); rows[i].stat:SetText(stat or "")
    end
    local scene = ui.scene and WV.SCENE_NAME[ui.scene]
    set(1, wrapped or scene ~= nil, scene or "not picked yet")
    local raw = ui.note and ui.note:GetText() or ""
    local ok, clean = WV.CleanNote(raw)
    local n = WV.Utf8Len(ok and clean or raw)
    if wrapped then set(2, true, "done")
    else set(2, ok and n > 0, n == 0 and "40+ characters = +1 rarity" or (n .. " / 80" .. (n >= WV.CAPRICE and "  ·  +1 rarity!" or ""))) end
    set(3, wrapped, wrapped and "Wrapped!" or "button under your note")
end

function Panel:RefreshHint()
    local ui = self.ui
    pcall(self._Todo, self)
    if ui.noteEditable then
        local ok, clean = WV.CleanNote(ui.note:GetText())
        local n = WV.Utf8Len(ok and clean or (ui.note:GetText() or ""))
        if not ok then
            ui.hint:SetText("|cffb03020" .. clean .. "|r")
        elseif n >= WV.CAPRICE then
            ui.hint:SetText(n .. " / 80  ·  Long note! +1 rarity tier")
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
-- build: seconds of shaking before the flash (the legendary one is timed to the 4.2 s drum roll). cues: bells and chimes
-- that climb as it builds ({ at the share of the build, sound }). glitter: sparkles thrown around the gift while it builds.
-- revealSfx / confetti / glow / wave: what the opening itself throws out (wave: a second burst this many seconds later).
local CER = {
    common    = { build = 2.0, amp = 7,  lift = 0,  dim = 0,    rays = 0,    sparks = 0,  tint = { 1.00, 0.85, 0.60 }, bounce = 0,    reveal = 1.2, sound = 878,
                  revealSfx = { "wv_sparkle" }, glow = 14, confetti = 0 },
    rare      = { build = 2.8, amp = 8,  lift = 8,  dim = 0.25, rays = 0,    sparks = 20, tint = { 0.40, 0.70, 1.00 }, bounce = 0.15, reveal = 1.5, sound = 878,
                  cues = { { 0.70, "wv_chime" } }, revealSfx = { "wv_sparkle", "wv_chime" }, glow = 24, confetti = 30 },
    epic      = { build = 3.6, amp = 10, lift = 16, dim = 0.50, rays = 0.55, sparks = 36, tint = { 0.75, 0.40, 1.00 }, bounce = 0.30, reveal = 1.9, sound = 888,
                  cues = { { 0.45, "wv_jingle" }, { 0.80, "wv_chime" } }, glitter = 5, revealSfx = { "wv_fanfare", "wv_sparkle" }, glow = 40, confetti = 60 },
    legendary = { build = 4.0, amp = 13, lift = 26, dim = 0.75, rays = 0.85, sparks = 56, tint = { 1.00, 0.58, 0.12 }, bounce = 0.45, reveal = 2.6, sound = 888,
                  drum = true, double = true,
                  cues = { { 0.30, "wv_jingle" }, { 0.60, "wv_chime" }, { 0.85, "wv_sparkle" } }, glitter = 8,
                  revealSfx = { "wv_fanfare", "wv_sparkle" }, glow = 60, confetti = 80, wave = 0.7 },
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
        -- bells and chimes that climb with it, and glitter thrown around the gift for the rarer ones
        local A = GuildOS.Ambience
        k.cueI = k.cueI or 1
        local cue = p.cues and p.cues[k.cueI]
        if cue and x >= cue[1] then k.cueI = k.cueI + 1; if A then A:Sfx(cue[2]) end end
        if p.glitter and A then
            k.gl = (k.gl or 0) - e
            if k.gl <= 0 then
                k.gl = 0.6 - 0.35 * x
                A:Burst(ui.c, GIFT_X + math.random(-90, 90), -GIFT_Y + math.random(-80, 50), "sparkle", p.glitter)
            end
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
            local A = GuildOS.Ambience
            if A then
                for _, nm in ipairs(p.revealSfx or { "wv_fanfare", "wv_sparkle" }) do A:Sfx(nm) end
                if (p.confetti or 0) > 0 then A:Burst(ui.c, GIFT_X, -GIFT_Y, "confetti", p.confetti) end
                A:Burst(ui.c, GIFT_X, -GIFT_Y, "sparkle", p.glow or 16)
            end
            k.wave = p.wave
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
        -- a legendary throws a second wave
        if k.wave and t >= k.wave then
            k.wave = nil
            local A = GuildOS.Ambience
            if A then
                A:Burst(ui.c, GIFT_X, -GIFT_Y, "confetti", p.confetti or 40)
                A:Burst(ui.c, GIFT_X, -GIFT_Y, "sparkle", p.glow or 30)
                A:Sfx("wv_chime")
            end
        end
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

----------------------------------------------------------------------
-- Music, snow, sounds and Tinsel. The music, the snow and the fire's crackle come from the festival ambience
-- (UI/FestivalAmbience.lua); this adds Winter Veil's own moments: a shaken globe, a wrapped gift, Tinsel's lines.
----------------------------------------------------------------------
-- What Tinsel says between his main line (it depends on the phase), one every 14 seconds.
Panel.TINSEL = {
    joining = { "Psst. A note of 40 characters or more bumps your globe's rarity.", "I've checked the list twice. Your name's on it!",
        "Cozy Cabin is my favourite. Don't tell the snowman.", "Volunteers who give an extra globe get extra cookies. Probably." },
    closed = { "The hat is shaking. So am I. Too much cocoa.", "Any minute now. I've got the hat. Somewhere." },
    wrapping = { "Notes of 40 characters or more earn a higher rarity!", "Every wrapped globe lights the Chimney a little more.",
        "Pick a scene, write a note, press Wrap It. Easy!", "I've wrapped three hundred presents today. Mostly the cat." },
    wrapped = { "No peeking! ...Okay, one peek.", "December 25 can't come soon enough.", "I'm counting the bows. Again." },
    open = { "Shake it! Shake it! ...Gently.", "Legendary globes flash twice. Just saying.", "Every globe stays in your Collection for good." },
}

-- Tinsel's line, typed out letter by letter.
function Panel:Speak(text)
    local ui = self.ui
    if not ui or not ui.say then return end
    ui.sayFull, ui.sayPos = text or "", 0
    ui.say:SetText("")
    ui.hopT = 0.45
end

-- The big globe shakes, snow puffs out of it and the bells jingle.
function Panel:ShakeGlobe()
    local ui = self.ui
    if not ui or not ui.globe or ui.cer then return end
    ui.shakeT = 0.65
    local A = GuildOS.Ambience
    if A then A:Burst(ui.c, 1352 + 128, 264 + 110, "snow", 30); A:Sfx("wv_jingle") end
end

function Panel:_Ambience(panel, c, ui)
    local A = GuildOS.Ambience
    if A then A:Attach("winterveil", panel, { buttonParent = c, buttonX = 1412, buttonY = -104 }) end
    -- choosing a scene shakes the globe
    for _, b in ipairs(ui.tiles or {}) do b:HookScript("OnClick", function() if not ui.locked then Panel:ShakeGlobe() end end) end
    -- a gift wrapped: confetti over the globe and a chime
    -- (only a click that actually wrapped: Open Globe and Collection have their own moments)
    ui.big:SetScript("PreClick", function() ui.wasWrapClick = ui.bigAct == "wrap" end)
    ui.big:HookScript("OnClick", function()
        if not ui.wasWrapClick or not WV:MyWrap() then return end
        ui.wasWrapClick = false
        if A then A:Burst(c, 1352 + 128, 264 + 120, "confetti", 70); A:Sfx("wv_chime") end
    end)
    -- Tinsel himself: cut out of the art and laid back over it, with the card in front of his lower half, so he can
    -- bob without leaving a gap (he only ever rises from where he is painted).
    local ELF_X, ELF_Y = 4 + 4, 7 + 470
    local elf = c:CreateTexture(nil, "ARTWORK", nil, 6)
    elf:SetTexture(MEDIA .. "tinsel_elf"); elf:SetSize(236, 230); elf:SetTexCoord(0, 236 / 256, 0, 230 / 256)
    at(elf, c, ELF_X, ELF_Y)
    local card = c:CreateTexture(nil, "ARTWORK", nil, 7)
    card:SetTexture(MEDIA .. "tinsel_card"); card:SetSize(238, 144); card:SetTexCoord(0, 238 / 256, 0, 144 / 256)
    at(card, c, 4 + 28, 7 + 640)
    ui.elf = elf
    pcall(Panel._Extras, Panel, panel, c, ui)
    -- Tinsel's lines, the typing, his bob and the globe's shake, on a clock of their own (the canvas's own
    -- OnUpdate is set after this, which would drop a hook on it)
    local talk, bobT = 0, 0
    local tk = CreateFrame("Frame", nil, c)
    tk:SetScript("OnUpdate", function(_, e)
        if e > 0.1 then e = 0.1 end
        if ui.sayFull and ui.sayPos < #ui.sayFull then
            ui.sayPos = math.min(#ui.sayFull, ui.sayPos + e * 38)
            local n = math.floor(ui.sayPos)
            while n < #ui.sayFull and ui.sayFull:byte(n + 1) and ui.sayFull:byte(n + 1) >= 128 and ui.sayFull:byte(n + 1) < 192 do n = n + 1 end
            ui.say:SetText(ui.sayFull:sub(1, n))
        end
        talk = talk + e
        if talk > 14 and ui.sayMain then
            talk = 0
            ui.sayTurn = (ui.sayTurn or 0) + 1
            local extra = Panel.TINSEL[ui.sayPhase or ""] or {}
            if ui.sayTurn % 2 == 1 and #extra > 0 then Panel:Speak(extra[math.random(#extra)]) else Panel:Speak(ui.sayMain) end
        end
        -- the bob: a gentle rise and fall, and a little hop each time he starts a new line
        bobT = bobT + e
        local hop = 0
        if ui.hopT and ui.hopT > 0 then ui.hopT = ui.hopT - e; hop = math.sin(math.max(0, ui.hopT) / 0.45 * math.pi) * 5 end
        local up = 1.5 + 1.5 * math.sin(bobT * 2.4) + hop
        elf:ClearAllPoints(); elf:SetPoint("TOPLEFT", c, "TOPLEFT", ELF_X, -(ELF_Y - up))
        if ui.shakeT and ui.shakeT > 0 then
            ui.shakeT = ui.shakeT - e
            local k = math.max(0, ui.shakeT) / 0.65
            local dx = math.sin(ui.shakeT * 42) * 9 * k
            ui.globe:ClearAllPoints(); ui.globe:SetPoint("TOPLEFT", c, "TOPLEFT", 1352 + dx, -264 - math.abs(dx) * 0.3)
            pcall(ui.globe.SetRotation, ui.globe, math.sin(ui.shakeT * 38) * 0.05 * k)
            if ui.shakeT <= 0 then
                ui.globe:ClearAllPoints(); ui.globe:SetPoint("TOPLEFT", c, "TOPLEFT", 1352, -264)
                pcall(ui.globe.SetRotation, ui.globe, 0)
            end
        end
    end)
end

----------------------------------------------------------------------
-- Winter Veil extras: the Chimney's fire and its milestones, clues about your Santa, the wrap reminder, Tinsel's
-- quips, the snowdrift, passing sleigh bells, thank-yous, the gallery, Christmas morning, and snowball fights.
----------------------------------------------------------------------
local function settings() return GuildOS.db and GuildOS.db.settings end
local function amb() return GuildOS.Ambience end
local function myName() return (GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player") or "" end
local function openVeil() if GuildOS.Festivals then GuildOS.Festivals:Open("winterveil") end end
local VEIL_ICON = "Interface\\AddOns\\OutlawOS\\Media\\navicon_veil"
local GIFT = MEDIA .. "gift"

Panel.TINSEL_CLICK = {
    "Hey! That tickles!", "Careful, I'm full of cookies.", "Psst. The snowman's a better listener than me.",
    "I'm not short, I'm fun-sized.", "Did you wrap yours yet? ...I'm watching.", "Jingle jingle! That's my pocket full of bells.",
    "Boop. You found my button.", "Greatfather Winter says hi. Probably.", "Shh, I'm guarding the presents. Very seriously.",
}

-- The Chimney's milestones: 25, 50, 75 and 100 percent wrapped. Each is told once per character.
local MILESTONE = { "The Chimney is a quarter full! Keep wrapping, Outlaws!", "The Chimney is half full! Look at that fire go!",
    "Three quarters full! The Chimney is roaring!", "The Chimney is FULL! Everyone's odds for rare globes and up are doubled!" }
function Panel:CheckMilestone()
    if WV.demo then return end   -- a preview tells nothing and remembers nothing
    local ch = WV:Chimney()
    if not ch.pairs or ch.pairs == 0 then return end
    local m = math.floor((ch.share or 0) * 4 + 1e-9)
    local s = settings()
    if not s then return end
    s.veilMile = s.veilMile or {}
    local last = s.veilMile[WV.YEAR] or 0
    if m <= last then return end
    s.veilMile[WV.YEAR] = m
    local text = MILESTONE[m]
    GuildOS:Print("|cffffd36aWinter Veil:|r " .. text)
    if self.ui and self.ui.say then self:Speak(text) end
    local A = amb()
    if A then A:Sfx(m == 4 and "wv_fanfare" or "wv_chime") end
end

-- New clues about your Santa, each told once.
function Panel:CheckClues()
    if WV.demo then return end   -- a preview tells nothing and remembers nothing
    local s = settings()
    if not s then return end
    s.veilClues = s.veilClues or {}
    for i, c in ipairs(WV:Clues()) do
        local id = WV.YEAR .. ":" .. i
        if c.open and not s.veilClues[id] then
            s.veilClues[id] = true
            GuildOS:Print("|cffffd36aWinter Veil clue " .. i .. ":|r " .. c.text)
            local A = amb()
            if A then A:Toast("Interface\\AddOns\\OutlawOS\\Media\\gzk_puzzle", "A clue about your Secret Santa!", c.text .. "   (/veil clues)", "wv_chime", openVeil) end
        end
    end
end

-- A thank-you from the Outlaw you gave to, told once.
function Panel:CheckThanks()
    if WV.demo then return end   -- a preview tells nothing and remembers nothing
    local t, recv = WV:MyThanks()
    if not t then return end
    local s = settings()
    if not s then return end
    s.veilThanksSeen = s.veilThanksSeen or {}
    local id = WV.YEAR .. ":" .. tostring(recv)
    if (s.veilThanksSeen[id] or 0) >= (t.at or 0) then return end
    s.veilThanksSeen[id] = t.at
    local who = WV:NameOf(recv) or "Your Outlaw"
    GuildOS:Print("|cffffd36a" .. who .. " thanked you for their globe:|r \"" .. t.t .. "\"")
    local A = amb()
    if A then A:Toast(GIFT, who .. " thanked you!", "\"" .. t.t .. "\"", "wv_chime", openVeil) end
end

-- At login (after the greeting): clues, thank-yous, the wrap reminder, Christmas morning.
function Panel:LoginNudges()
    if not WV:Visible() or WV.demo then return end
    self:CheckClues()
    self:CheckThanks()
    local s = settings() or {}
    local today = date("%Y-%m-%d")
    local now = WV:Now()
    -- the wrap reminder: from three days before wrapping closes, once a day, for a giver who hasn't wrapped
    if WV:Phase() == "wrapping" and WV:MyReceiver() and not WV:MyWrap() and now >= WV.WRAP_UNTIL - 3 * 86400 and s.veilNudge ~= today then
        s.veilNudge = today
        local A = amb()
        if A then A:Toast(GIFT, "Tinsel: your Outlaw is still waiting!", "Wrapping closes Dec 22. Pick a scene and wrap their globe.   (click to open)", "wv_jingle", openVeil) end
    end
    -- Christmas morning
    if now >= WV.OPEN_AT and now < WV.OPEN_AT + 86400 and s.veilXmas ~= WV.YEAR then
        s.veilXmas = WV.YEAR
        local A = amb()
        if A then A:Toast(GIFT, "Greatfather Winter has visited!", "Merry Winter Veil, " .. myName() .. "! Your globe is waiting under the tree.   (click to open)", "wv_fanfare", openVeil) end
    end
end

-- The three gold buttons that replace the big one once your globe is open (Thank your Santa, Your Keepsakes,
-- Gallery), and the two small links under the count (Snowballs, the note's sharing).
function Panel:_UpdateExtras()
    local ui = self.ui
    if not ui or not ui.thankBtn then return end
    local k = (myName() or ""):match("^([^-]+)") or ""
    k = k:lower()
    local g = WV:IsOpened(k) and WV:Received(k) or nil
    local mine = g and not g.host
    if mine then
        ui.thankBtn.setLabel(WV:ThanksFor(k) and "Edit your thanks" or "Thank your Santa")
        ui.shareBtn.label:SetText(WV:IsPublic(k) and "Note: in gallery" or "Note: private")
    end
    ui.shareBtn:SetShown((ui.trioOn and mine) and true or false)
    local list = {}
    if ui.trioOn then
        if mine then list[#list + 1] = ui.thankBtn end
        if GuildOS.Keepsakes then list[#list + 1] = ui.keepBtn end
        list[#list + 1] = ui.galleryBtn
    end
    for _, b in ipairs({ ui.thankBtn, ui.keepBtn, ui.galleryBtn }) do b:Hide() end
    local n = #list
    local gap = 10
    for i, b in ipairs(list) do
        local w = math.floor((446 - gap * (n - 1)) / n)
        b:SetWidth(w); b.fit(w)
        b:ClearAllPoints(); at(b, ui.canvas, 296 + (i - 1) * (w + gap), 426)
        b:Show()
    end
end

-- Your Collection: every globe you have opened, every year and on every character of this account. In a preview
-- the opened globe isn't saved, so it is shown from the preview itself.
function Panel:CollectionList()
    local out = {}
    for _, g in ipairs(WV:Collection()) do out[#out + 1] = g end
    if WV.demo and WV:IsOpened() then
        local g = WV:Received()
        if g then table.insert(out, 1, { year = WV.YEAR, scene = g.scene, rarity = g.rarity, from = g.from, note = g.note, char = WV.Me() }) end
    end
    return out
end

-- Pages in a frame (Gallery, Snowballs): the frame art (Media/Veil/<pre>_*.tga) cut into five slices across the canvas.
-- The canvas is as tall as the event page (810) and as wide as the window gives it: the corners, scenes and crest keep
-- their size and the two plain slices (_sl, _sr) take up the rest, so the frame always runs to the edges. A slice that
-- has to grow a lot is laid as an odd number of copies, every second one mirrored, so it is never smeared.
-- { source px used, texture width }; cc is where the crest's centre sits inside the middle slice.
local FRAMES = {
    gal = { L = { 405, 512 }, SL = { 164, 256 }, C = { 355, 512 }, SR = { 102, 128 }, R = { 414, 512 }, cc = 150.6 },
    snb = { L = { 430, 512 }, SL = { 108, 128 }, C = { 405, 512 }, SR = { 69, 128 }, R = { 428, 512 }, cc = 182.5 },
}
local GAL_PER, GAL_COLS = 10, 5

local function frameTile(gc, k, pre, key, g, x, w, flip)
    gc.tiles = gc.tiles or {}
    local t = gc.tiles[k]
    if not t then t = gc:CreateTexture(nil, "BACKGROUND"); gc.tiles[k] = t end
    local r = g[1] / g[2]
    t:SetTexture(MEDIA .. pre .. "_" .. key)
    if flip then t:SetTexCoord(r, 0, 0, H_ / 1024) else t:SetTexCoord(0, r, 0, H_ / 1024) end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", gc, "TOPLEFT", x, 0); t:SetSize(w + 1, H_); t:Show()   -- one pixel over, so no hairline shows between slices
    return k + 1
end

-- Lay a plain slice across `w`: one stretched copy, or an odd number of copies with every second one mirrored (the
-- first and last are never mirrored, so they meet the neighbours), whichever keeps each copy nearest its own size.
local function frameStrip(gc, k, pre, key, g, x, w)
    local best, bestErr = 1, math.huge
    for n = 1, 9, 2 do
        local err = math.abs(math.log(w / (n * g[1])))
        if err < bestErr then best, bestErr = n, err end
    end
    local tw = w / best
    for i = 1, best do k = frameTile(gc, k, pre, key, g, x + (i - 1) * tw, tw, i % 2 == 0) end
    return k
end

-- The canvas follows the window: scaled to its height (or its width, if it is very narrow), then as many design
-- pixels wide as that leaves. The crest stays at the middle. Returns the canvas width.
function Panel:_LayoutFrame(gc)
    local spec, host = gc.spec, gc.host
    local lw, sl1, c, sr1, rw = spec.L[1], spec.SL[1], spec.C[1], spec.SR[1], spec.R[1]
    local fixed = lw + c + rw
    local w, h = host:GetWidth() or 0, host:GetHeight() or 0
    local Wd = gc.frameW or W_
    if w > 10 and h > 10 then
        local sc = math.min(h / H_, w / (fixed + sl1 + sr1))
        Wd = w / sc
        gc:SetScale(sc)
    end
    gc.frameW = Wd
    gc:SetSize(Wd, H_)
    local sl = math.max(sl1 * 0.8, Wd / 2 - lw - spec.cc)   -- puts the crest in the middle
    local sr = Wd - fixed - sl
    local pre, k = gc.pre, 1
    k = frameTile(gc, k, pre, "l", spec.L, 0, lw)
    k = frameStrip(gc, k, pre, "sl", spec.SL, lw, sl)
    k = frameTile(gc, k, pre, "c", spec.C, lw + sl, c)
    k = frameStrip(gc, k, pre, "sr", spec.SR, lw + sl + c, sr)
    k = frameTile(gc, k, pre, "r", spec.R, Wd - rw, rw)
    for i = k, #gc.tiles do gc.tiles[i]:Hide() end
    return Wd
end

function Panel:_NewFrameCanvas(host, pre, after)
    local gc = CreateFrame("Frame", nil, host)
    gc:SetSize(W_, H_); gc:SetPoint("CENTER", host, "CENTER", 0, 0)
    if gc.SetClipsChildren then gc:SetClipsChildren(true) end
    gc.spec, gc.host, gc.pre = FRAMES[pre], host, pre
    local function lay() local Wd = Panel:_LayoutFrame(gc); if after then after(gc, Wd) end end
    gc.relayout = lay
    host:HookScript("OnSizeChanged", lay)
    host:HookScript("OnShow", lay)
    lay()
    return gc
end

-- The Gallery's cards share the panel's width.
local function layGalleryCards(gc, Wd)
    if not gc.cards then return end
    local cw = (Wd - 432 - 64) / GAL_COLS
    for i, c in ipairs(gc.cards) do
        c:SetSize(cw, 200)
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", gc, "TOPLEFT", 216 + ((i - 1) % GAL_COLS) * (cw + 16), -(214 + math.floor((i - 1) / GAL_COLS) * 210))
        c.rar:SetWidth(cw - 8); c.who:SetWidth(cw - 8); c.note:SetWidth(cw - 16)
    end
end

function Panel:_BuildGalleryCanvas()
    local ui = self.ui
    local gc = self:_NewFrameCanvas(ui.hGallery, "gal", layGalleryCards)
    ui.gallery = gc
    return gc
end

function Panel:_PaintGallery(mode)
    local UI = GuildOS.UI
    local ui = self.ui
    local f = ui.gallery
    if mode then self.galleryMode = mode end
    mode = self.galleryMode or "gallery"
    if not f then
        f = self:_BuildGalleryCanvas()
        -- the frame's openings: the header band (title under the crest), the big panel (a line of words, then the globes),
        -- and the bar under it (the two lists on the left, the pages on the right)
        f.title = txt(f, 28, "serifBold", GOLD, "CENTER"); f.title:SetSize(520, 34); f.title:SetPoint("TOP", f, "TOP", 0, -102)
        f.sub = txt(f, 13, "italic", CREAM, "LEFT"); f.sub:SetSize(500, 18); at(f.sub, f, 262, 180)
        f.pageT = txt(f, 13, "serif", DIM, "RIGHT"); f.pageT:SetSize(440, 18); f.pageT:SetPoint("TOPRIGHT", f, "TOPRIGHT", -256, -180)
        f.empty = txt(f, 20, "italic", DIM, "CENTER"); f.empty:SetSize(800, 30); f.empty:SetPoint("TOP", f, "TOP", 0, -380)
        f.bAll = UI:CreateButton(f, "Everyone's", 108, 28); at(f.bAll, f, 284, 681)
        f.bAll:SetScript("OnClick", function() Panel:_PaintGallery("gallery") end)
        f.bMine = UI:CreateButton(f, "Yours", 90, 28); at(f.bMine, f, 400, 681)
        f.bMine:SetScript("OnClick", function() Panel:_PaintGallery("collection") end)
        f.prev = UI:CreateButton(f, "Previous", 100, 28); f.prev:SetPoint("TOPRIGHT", f, "TOPRIGHT", -390, -681)
        f.next = UI:CreateButton(f, "Next", 100, 28); f.next:SetPoint("TOPRIGHT", f, "TOPRIGHT", -280, -681)
        f.cards = {}
        for i = 1, GAL_PER do
            local c = CreateFrame("Frame", nil, f, "BackdropTemplate")
            c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            c:SetBackdropColor(0.02, 0.03, 0.06, 0.78); c:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.5)
            c.globe = c:CreateTexture(nil, "ARTWORK"); c.globe:SetSize(84, 84); c.globe:SetPoint("TOP", 0, -8)
            c.rar = txt(c, 15, "capsBold", GOLD, "CENTER"); c.rar:SetHeight(18); c.rar:SetPoint("TOP", 0, -96)
            c.who = txt(c, 13, "serif", CREAM, "CENTER"); c.who:SetHeight(32); c.who:SetPoint("TOP", 0, -116); c.who:SetWordWrap(true)
            c.note = txt(c, 12, "italic", DIM, "CENTER"); c.note:SetHeight(46); c.note:SetPoint("TOP", 0, -150); c.note:SetWordWrap(true)
            if c.note.SetMaxLines then c.note:SetMaxLines(3) end
            f.cards[i] = c
        end
        f.page = 1
        f.prev:SetScript("OnClick", function() f.page = math.max(1, f.page - 1); Panel:_PaintGallery() end)
        f.next:SetScript("OnClick", function() f.page = f.page + 1; Panel:_PaintGallery() end)
        f.relayout()
    end
    local col = mode == "collection"
    if UI.SetSelected then UI:SetSelected(f.bAll, not col); UI:SetSelected(f.bMine, col) end
    f.title:SetText(col and "Your Collection" or "The Globe Gallery")
    f.sub:SetText(col and "Every globe you've opened, kept for good, on all your characters." or "Every globe opened this Winter Veil, and any note its receiver shared.")
    local list = col and self:CollectionList() or WV:Gallery()
    local pages = math.max(1, math.ceil(#list / GAL_PER))
    f.page = math.min(f.page or 1, pages)
    for i, c in ipairs(f.cards) do
        local e = list[(f.page - 1) * GAL_PER + i]
        if e then
            c.globe:SetTexture(MEDIA .. "globe_" .. (e.scene or "cabin"))
            local rc = RARITY_COLOR[e.rarity] or CREAM
            c.rar:SetText(WV.RARITY_NAME[e.rarity] or e.rarity); c.rar:SetTextColor(rc[1], rc[2], rc[3])
            if col then
                c.who:SetText((e.year or "") .. "  ·  " .. (WV.SCENE_NAME[e.scene] or "") .. "\nfrom " .. tostring(e.from) .. (e.char and (" to " .. e.char) or ""))
                c.note:SetText(e.note and e.note ~= "" and ("\"" .. e.note .. "\"") or "")
            else
                c.who:SetText((WV.SCENE_NAME[e.scene] or "") .. "\nfrom " .. tostring(e.from) .. " to " .. tostring(e.to))
                c.note:SetText(e.note and ("\"" .. e.note .. "\"") or "(note kept private)")
            end
            c:Show()
        else c:Hide() end
    end
    f.empty:SetText(col and "No globes in your Collection yet. Open your globe first." or "No globes opened yet.")
    f.empty:SetShown(#list == 0)
    f.pageT:SetText(#list == 0 and "" or ("Page " .. f.page .. " of " .. pages .. "  -  " .. #list .. " globe" .. (#list == 1 and "" or "s")))
    f.prev:SetShown(f.page > 1); f.next:SetShown(f.page < pages)
    f:Show()
end

function Panel:ShowGallery(mode)
    if mode then self.galleryMode = mode end
    self:GoTab("gallery")
end

-- Built with the tab (called from _Ambience): the fire, Tinsel's button, the drift, the banner buttons, the clock.
function Panel:_Extras(panel, c, ui)
    local UI = GuildOS.UI
    -- the Chimney's fire: a glow over the fireplace that grows with the share wrapped, and flickers
    local fire = c:CreateTexture(nil, "ARTWORK", nil, 5)
    fire:SetTexture(MEDIA .. "glow"); fire:SetBlendMode("ADD"); fire:SetVertexColor(1, 0.55, 0.22)
    fire:SetPoint("CENTER", c, "TOPLEFT", 196, -505)
    ui.fireGlow = fire
    -- Tinsel answers a click
    local tb = CreateFrame("Button", nil, c)
    tb:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -478); tb:SetSize(236, 168)
    tb:SetFrameLevel(c:GetFrameLevel() + 5)
    tb:SetScript("OnClick", function()
        Panel:Speak(Panel.TINSEL_CLICK[math.random(#Panel.TINSEL_CLICK)])
        local A = amb(); if A then A:Sfx("wv_sparkle") end
    end)
    -- the snowdrift along the bottom, deeper the longer the tab stays open
    -- (tiles of Media\Veil\snow_drift, 1024x64 shown at 512x32, never stretched. It rises as if pushed up from
    -- below the frame: the tile's top part shows, so the lumpy crest appears first and the flat base never does
    -- until the pile is full. Showing the bottom slice first made a flat white bar.)
    local DRIFT_W, DRIFT_H = 512, 32
    local drift = { tiles = {} }
    function drift:Set(h)
        local w = c:GetWidth() or 0
        local n = (h >= 1 and w > 0) and math.ceil(w / DRIFT_W) or 0
        for i = 1, math.max(n, #self.tiles) do
            local t = self.tiles[i]
            if i <= n then
                if not t then t = c:CreateTexture(nil, "OVERLAY", nil, 1); t:SetTexture(MEDIA .. "snow_drift"); self.tiles[i] = t end
                local tw = math.min(DRIFT_W, w - (i - 1) * DRIFT_W)
                t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", (i - 1) * DRIFT_W, 0)
                t:SetSize(tw, h); t:SetTexCoord(0, tw / DRIFT_W, 0, h / DRIFT_H); t:Show()
            elseif t then t:Hide() end
        end
    end
    function drift:Hide() self:Set(0) end
    ui.drift = drift
    -- Your globe's buttons, in the card on the left: gold plates cut from the mockup's own gold button.
    ui.canvas = c
    local function goldBtn(label, onClick)
        local bt = CreateFrame("Button", nil, c); bt:SetSize(140, 50)
        local H, cap = 50, 23
        local L = bt:CreateTexture(nil, "BACKGROUND"); L:SetTexture(MEDIA .. "join"); L:SetTexCoord(84 / 512, 114 / 512, 165 / 512, 229 / 512); L:SetSize(cap, H); L:SetPoint("LEFT")
        local R = bt:CreateTexture(nil, "BACKGROUND"); R:SetTexture(MEDIA .. "join"); R:SetTexCoord(354 / 512, 384 / 512, 165 / 512, 229 / 512); R:SetSize(cap, H); R:SetPoint("RIGHT")
        local M = bt:CreateTexture(nil, "BACKGROUND"); M:SetTexture(MEDIA .. "join"); M:SetTexCoord(130 / 512, 338 / 512, 165 / 512, 229 / 512)
        M:SetPoint("TOPLEFT", L, "TOPRIGHT"); M:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT")
        local gl = bt:CreateTexture(nil, "HIGHLIGHT"); gl:SetTexture(MEDIA .. "glow"); gl:SetBlendMode("ADD"); gl:SetAllPoints(); gl:SetAlpha(0.35)
        bt.lbl = txt(bt, 20, "serifBold", INK2, "CENTER"); bt.lbl:SetPoint("CENTER", 0, -1)
        function bt.setLabel(t) bt.text = t; bt.lbl:SetText(t) end
        function bt.fit(w)
            for _, sz in ipairs({ 20, 18, 16, 14 }) do
                font(bt.lbl, sz, "serifBold"); bt.lbl:SetText(bt.text or "")
                if bt.lbl:GetStringWidth() <= w - 2 * cap - 6 then break end
            end
        end
        bt.setLabel(label)
        bt:SetScript("OnClick", onClick)
        bt:SetFrameLevel(c:GetFrameLevel() + 50)
        bt:Hide()
        return bt
    end
    -- a plain gold link (no plate)
    local function linkBtn(label, w, onClick)
        local bt = CreateFrame("Button", nil, c); bt:SetSize(w, 22)
        bt.label = txt(bt, 16, "serifBold", GOLD, "LEFT"); bt.label:SetPoint("LEFT"); bt.label:SetText(label)
        bt:SetScript("OnEnter", function() bt.label:SetTextColor(1, 0.95, 0.7) end)
        bt:SetScript("OnLeave", function() bt.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end)
        bt:SetScript("OnClick", onClick)
        bt:SetFrameLevel(c:GetFrameLevel() + 50)
        return bt
    end
    ui.galleryBtn = goldBtn("Gallery", function() Panel:ShowGallery("gallery") end)
    ui.keepBtn = goldBtn("Your Keepsakes", function() Panel:GoTab("keepsakes") end)
    ui.thankBtn = goldBtn("Thank your Santa", function()
        local k = ((myName() or ""):match("^([^-]+)") or ""):lower()
        local cur = WV:ThanksFor(k)
        local function send(text)
            local ok, why = WV:Thank(text)
            GuildOS:Print(ok and "Your thank-you is on its way to your Santa." or tostring(why))
            Panel:_UpdateExtras()
        end
        if GuildOS.EKO and GuildOS.EKO.TextPopup then
            GuildOS.EKO:TextPopup("Thank your Santa", "A short thank-you, up to 80 characters. Your Santa sees it with your name.", cur and cur.t or "", send)
        end
    end)
    ui.shareBtn = linkBtn("Note: private", 140, function()
        local k = ((myName() or ""):match("^([^-]+)") or ""):lower()
        WV:SetPublic(not WV:IsPublic(k)); Panel:_UpdateExtras()
        GuildOS:Print(WV:IsPublic(k) and "Your globe's note now shows in the gallery." or "Your globe's note is private again.")
    end); at(ui.shareBtn, c, 300, 522)
    self:_UpdateExtras()
    WV:Listen(function() pcall(Panel._UpdateExtras, Panel); pcall(Panel.CheckMilestone, Panel); pcall(Panel.CheckThanks, Panel) end)

    -- the extras' clock
    local t, slow, sleighIn, driftT = 0, 0, 40 + math.random() * 40, 0
    panel:HookScript("OnShow", function() driftT = 0 end)
    local ck = CreateFrame("Frame", nil, c)
    ck:SetScript("OnUpdate", function(_, e)
        if e > 0.1 then e = 0.1 end
        t = t + e
        local A = amb()
        local fxOn = not A or A:FxOn()
        -- the fire
        local share = (WV:Chimney().share) or 0
        local size = 110 + 150 * share
        local flick = 0.85 + 0.15 * math.sin(t * 7.3) * math.sin(t * 3.1 + 1)
        fire:SetSize(size * (0.97 + 0.03 * math.sin(t * 5)), size * 1.25)
        fire:SetAlpha((0.12 + 0.48 * share) * flick)
        -- the drift: up to 30 points deep over three minutes
        if fxOn then
            driftT = driftT + e
            local h = math.floor(math.min(32, driftT / 180 * 32))
            if h ~= drift.h then drift.h = h; drift:Set(h) end
        elseif drift.h ~= 0 then drift.h = 0; drift:Hide() end
        -- sleigh bells now and then
        sleighIn = sleighIn - e
        if sleighIn <= 0 then sleighIn = 100 + math.random() * 120; if A then A:Sfx("wv_sleigh") end end
        -- every few seconds: buttons, milestones, clues, Christmas morning
        slow = slow + e
        if slow >= 3 then
            slow = 0
            pcall(Panel._UpdateExtras, Panel)
            pcall(Panel.CheckMilestone, Panel)
            pcall(Panel.CheckClues, Panel)
            local now = WV:Now()
            if now >= WV.OPEN_AT and now < WV.OPEN_AT + 86400 and not ui.xmasLayer and A then
                -- Christmas morning: fireworks and heavier snow over the tab, all day
                ui.xmasLayer = A:NewLayer(panel, { fx = { { kind = "fireworks" }, { kind = "snow", n = 120 }, { kind = "glitter", n = 40 } } })
                ui.xmasLayer:SetShown(fxOn)
            end
            if ui.xmasLayer then ui.xmasLayer:SetShown(fxOn) end
        end
    end)
end

-- Tinsel's extra lines also carry the clues already open, and the snowball count.
local baseExtra = Panel.TINSEL
Panel.TINSEL = setmetatable({}, { __index = function(_, phase)
    local list = {}
    for _, l in ipairs(baseExtra[phase] or {}) do list[#list + 1] = l end
    if phase == "wrapping" or phase == "wrapped" or phase == "closed" then
        for i, c in ipairs(WV:Clues()) do if c.open then list[#list + 1] = "Psst! Clue " .. i .. ": " .. c.text end end
    end
    local n = WV:Store().snow or 0
    if n > 0 then list[#list + 1] = "The guild has thrown " .. n .. " snowball" .. (n == 1 and "" or "s") .. " this Winter Veil! /snowball someone!" end
    return list
end })

----------------------------------------------------------------------
-- Snowball fights: /snowball <name>. Everyone counts the throws; the one it hits gets a splat and a crunch.
----------------------------------------------------------------------
local lastThrow = 0
local SNOW_COOLDOWN, THROWBACK_COOLDOWN = 5, 3   -- seconds between throws; a throwback needs only 3
local MISS_CHANCE = 0.15                          -- the thrower's client rolls it, so everyone agrees on a miss

-- No splat over the screen in a dungeon, raid, battleground or arena, or while in combat: only the chat line.
local function splatAllowed()
    if InCombatLockdown and InCombatLockdown() then return false end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return false end
    if IsInInstance then
        local inside = IsInInstance()
        if inside then return false end
    end
    return true
end
local function sameName(a, b)
    a, b = tostring(a or ""):match("^([^-]+)") or "", tostring(b or ""):match("^([^-]+)") or ""
    a, b = a:lower(), b:lower()
    if a == b then return true end
    if not a:find(" ") and b:match("^(%S+)") == a then return true end
    if not b:find(" ") and a:match("^(%S+)") == b then return true end
    return false
end
local function splat(from, preview)
    local A = amb()
    if not splatAllowed() or (GuildOS.db and GuildOS.db.settings and GuildOS.db.settings.quietMode and not preview) then
        GuildOS:Print(preview and "Snowball hits don't show in dungeons, raids or combat. Try the preview outside."
            or ("|cffaaddff" .. from .. " hit you with a snowball!|r Type |cffffffff/throwback|r to throw one back."))
        return
    end
    if A and not A:SplatsOn() then
        GuildOS:Print(preview and "This is what a snowball hit looks like, but snowball splats are off in your settings (or quiet mode is on), so you only get this line."
            or ("|cffaaddff" .. from .. " hit you with a snowball!|r"))
        return
    end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetAllPoints(UIParent); f:EnableMouse(false)
    local n = 1 + math.random(2)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local tex = {}
    for i = 1, n do
        local s = f:CreateTexture(nil, "OVERLAY")
        s:SetTexture(MEDIA .. "snow_splat")
        local sz = 220 + math.random() * 160
        s:SetSize(sz, sz); s:SetPoint("CENTER", UIParent, "BOTTOMLEFT", w * (0.25 + math.random() * 0.5), h * (0.3 + math.random() * 0.45))
        if s.SetRotation then s:SetRotation(math.random() * 6.28) end
        tex[i] = s
    end
    local age = 0
    f:SetScript("OnUpdate", function(self, e)
        age = age + e
        local a = age < 0.08 and age / 0.08 or math.max(0, 1 - (age - 1.6) / 1.4)
        for _, s in ipairs(tex) do s:SetAlpha(a) end
        if age > 3.1 then self:Hide(); self:SetScript("OnUpdate", nil) end
    end)
    if A then A:Sfx("wv_snowhit") end
    if preview then
        GuildOS:Print("|cffaaddffThat's a preview of a snowball hit.|r Nobody threw anything.")
    else
        GuildOS:Print("|cffaaddff" .. from .. " hit you with a snowball!|r Type |cffffffff/throwback|r to throw one back!")
    end
end

-- Who throws and who gets hit. Everyone keeps their own two numbers (thrown, been hit) and shares them whenever they
-- change; each client keeps the latest it heard from each player. A count never goes down, so a late or repeated
-- message can't undo one.
local function short(n) return tostring(n or ""):match("^([^-]+)") or "" end
local function statsTable() local s = WV:Store(); s.snowers = s.snowers or {}; return s.snowers end
local function myStats()
    local st, nm = statsTable(), short(myName())
    local k = nm:lower()
    local m = st[k]
    if not m then m = { name = nm, t = 0, h = 0 }; st[k] = m end
    return m
end
local function hear(name, t, h)
    local nm = short(name)
    if nm == "" then return end
    local st, k = statsTable(), nm:lower()
    local e = st[k]
    if not e then e = { name = nm, t = 0, h = 0 }; st[k] = e end
    t, h = tonumber(t), tonumber(h)
    if t or h then e.fresh = true end   -- this player's own client reports its numbers, so stop counting for them
    if t and t > e.t then e.t = math.min(t, 99999) end
    if h and h > e.h then e.h = math.min(h, 99999) end
end
-- The name a throw was aimed at, as the guild roster spells it (what was typed can be a first name or lower case).
local function rosterName(typed)
    typed = short(typed)
    if typed == "" then return nil end
    local low, hit = typed:lower(), nil
    local names = GuildOS.WholeRoster and GuildOS:WholeRoster()
    if names then
        local firstMatch, n = nil, 0
        for _, full in ipairs(names) do
            local sh = short(full)
            if sh:lower() == low then return sh end
            if not low:find(" ") and sh:lower():match("^(%S+)") == low then firstMatch = firstMatch or sh; n = n + 1 end
        end
        if n == 1 then hit = firstMatch end
    end
    return hit or typed
end
-- Counts a hit on its target from the throw itself, so they show under Most hit even when their own client says
-- nothing (it is off, still loading, or on an older build). Their own number replaces this once it arrives.
local function countHitOn(typed)
    local nm = rosterName(typed)
    if not nm or sameName(nm, myName()) then return end
    local st, k = statsTable(), nm:lower()
    local e = st[k]
    if not e then e = { name = nm, t = 0, h = 0 }; st[k] = e end
    if not e.fresh then e.h = math.min(e.h + 1, 99999) end
end
local lastShare, sharePending = 0, false
local function shareStats()
    local m = myStats()
    if m.t + m.h <= 0 or not GuildOS.SyncService then return end
    local now = GetTime and GetTime() or 0
    if now - lastShare < 5 then
        if not sharePending and C_Timer and C_Timer.After then
            sharePending = true
            C_Timer.After(6, function() sharePending = false; shareStats() end)
        end
        return
    end
    lastShare = now
    GuildOS.SyncService:Publish("wvsnow", "stat", { t = m.t, h = m.h }, { priority = "NORMAL" })
end

local function onSnow(env, sender)
    local d = env and env.data
    if type(d) ~= "table" or not WV:Visible() then return end
    if sameName(sender, myName()) then return end
    hear(sender, d.t, d.h)
    if env.act == "miss" and type(d.to) == "string" then
        local s = WV:Store()
        s.snow = (s.snow or 0) + 1
        if sameName(d.to, myName()) then
            WV._lastHit = { from = short(sender), to = d.to, me = true }
            GuildOS:Print("|cffaaddff" .. short(sender) .. " threw a snowball at you and missed!|r Type |cffffffff/throwback|r to show them how it's done.")
        end
        return
    end
    if env.act ~= "hit" or type(d.to) ~= "string" then return end
    if d.t == nil then
        -- 1.53.00 doesn't send its counts: count this thrower's throws here until their own numbers arrive
        local e = statsTable()[short(sender):lower()]
        if e and not e.fresh then e.t = math.min(e.t + 1, 99999) end
    end
    local s = WV:Store()
    s.snow = (s.snow or 0) + 1
    local hitMe = sameName(d.to, myName())
    -- Only remember the most recent snowball that actually hit this player. Other guild members'
    -- throws are visible to everyone, but must not replace this client's throwback target.
    if hitMe then WV._lastHit = { from = short(sender), to = d.to, me = true } end
    if not hitMe then countHitOn(d.to) end
    if hitMe then
        local m = myStats(); m.h = m.h + 1
        splat(short(sender))
        shareStats()
    end
end

-- Who /snowball aims at with no name typed: the current target, when it is another player.
local function targetName()
    if not (UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")) then return nil end
    if UnitIsUnit and UnitIsUnit("target", "player") then return nil end
    local n = UnitName("target")
    return n and short(n) or nil
end

local function throwSnowballAt(name, isThrowback)
    name = strtrim(name or "")
    if name == "" then
        GuildOS:Print("/snow <name> (or /snow with a guildmate targeted) throws a snowball. /throwback throws one at the last person who threw at you.")
        return
    end
    if sameName(name, myName()) then
        if not (GuildOS.Aux and GuildOS.Aux.Fx and GuildOS.Aux:Fx()) then GuildOS:Print("You can't hit yourself.") end
        return
    end
    local t = GetTime and GetTime() or 0
    local wait = (isThrowback and THROWBACK_COOLDOWN or SNOW_COOLDOWN) - (t - lastThrow)
    if wait > 0 then
        GuildOS:Print(string.format("Making another snowball... ready in %d second%s.", math.ceil(wait), math.ceil(wait) == 1 and "" or "s"))
        return
    end
    lastThrow = t
    name = rosterName(name) or name
    local missed = math.random() < MISS_CHANCE
    local m = myStats(); m.t = m.t + 1
    lastShare = t
    if GuildOS.SyncService then
        -- Sent straight away, past the sync queue: one small message, at most one every few seconds.
        GuildOS.SyncService:Publish("wvsnow", missed and "miss" or "hit", { to = name, t = m.t, h = m.h }, { priority = "ALERT", now = true })
    end
    local s = WV:Store()
    s.snow = (s.snow or 0) + 1
    if GuildOS.Aux then pcall(GuildOS.Aux.Ox, GuildOS.Aux, "throw") end
    if missed then
        GuildOS:Print("|cffaaddffYour snowball sailed past " .. name .. ". Missed!|r (the guild has thrown " .. s.snow .. ")")
        return
    end
    countHitOn(name)
    GuildOS:Print("|cffaaddffYou hit " .. name .. " with a snowball!|r (the guild has thrown " .. s.snow .. ")")
    local A = amb(); if A and splatAllowed() then A:Sfx("wv_snowhit") end
end

SLASH_OUTLAWOSSNOWBALL1 = "/snowball"
SLASH_OUTLAWOSSNOWBALL2 = "/snow"
SlashCmdList.OUTLAWOSSNOWBALL = function(msg)
    local name = strtrim(msg or "")
    if not WV:Visible() then GuildOS:Print("Snowballs are for Winter Veil.") return end
    local low = name:lower()
    if low == "top" or low == "stats" or low == "scores" then Panel:ShowSnow() return end
    if low == "preview" then splat("Tinsel", true) return end
    if low == "debug" then
        -- What this client has heard about snowballs, to find out why a throw did not land.
        local SS = GuildOS.SyncService
        local d = SS and SS.stats and SS.stats.byDomain and SS.stats.byDomain.wvsnow
        local A = amb()
        GuildOS:Print(string.format("Snowballs: Winter Veil showing %s, listening %s, heard %d (dropped %d, sent %d), last from %s. You are %s. Effects %s.",
            tostring(WV:Visible() and true or false), tostring(SS and SS.handlers and SS.handlers.wvsnow ~= nil),
            d and d.recv or 0, d and d.dropped or 0, d and d.sent or 0, tostring(d and d.lastFrom or "nobody"),
            tostring(short(myName())), (A and A.FxOn and not A:FxOn()) and "OFF" or "on"))
        local h = WV._lastHit
        if h then GuildOS:Print(string.format("Last throw seen: %s at %s (%s).", tostring(h.from), tostring(h.to), h.me and "at you" or "not at you")) end
        return
    end
    if name == "" then name = targetName() or "" end
    if name == "" then
        local n = WV:Store().snow or 0
        GuildOS:Print("/snow <name> throws a snowball at a guildmate, or /snow on its own throws at your target. The guild has thrown " .. n .. " this Winter Veil. /snow top shows who throws and who gets hit, /snow preview shows a hit.")
        return
    end
    throwSnowballAt(name)
end

SLASH_OUTLAWOSTHROWBACK1 = "/throwback"
SLASH_OUTLAWOSTHROWBACK2 = "/throback"
SlashCmdList.OUTLAWOSTHROWBACK = function()
    if not WV:Visible() then GuildOS:Print("Snowballs are for Winter Veil.") return end
    local hit = WV._lastHit
    if not hit or not hit.from or hit.from == "" then
        GuildOS:Print("Nobody has snowballed you yet. There's no one to throw back at!")
        return
    end
    throwSnowballAt(hit.from, true)
end


-- The Snowball Fight window: top throwers, most hit, and a button to see what a hit looks like.
local function rankRows(key)
    local list = {}
    for _, e in pairs(statsTable()) do if (e[key] or 0) > 0 then list[#list + 1] = e end end
    table.sort(list, function(a, b)
        if a[key] ~= b[key] then return a[key] > b[key] end
        return (a.name or ""):lower() < (b.name or ""):lower()
    end)
    return list
end

function Panel:_PaintSnow()
    local UI = GuildOS.UI
    local ui = self.ui
    local f = ui.snowWin
    if not f then
        -- In the Snowballs frame (snb_*): the title under the crest, a line of words top left, the two lists side by
        -- side in the big panel (anchored to the middle, so they stay centred whatever the window's width), and your
        -- own count, the hint and the preview button on the bar below.
        f = self:_NewFrameCanvas(ui.hSnow, "snb")
        ui.snowWin = f
        f.title = txt(f, 28, "serifBold", GOLD, "CENTER"); f.title:SetSize(520, 34); f.title:SetPoint("TOP", f, "TOP", 0, -100)
        f.sub = txt(f, 13, "italic", CREAM, "LEFT"); f.sub:SetSize(470, 18); at(f.sub, f, 262, 172)
        f.cols = {}
        for ci, def in ipairs({ { "t", "Top throwers" }, { "h", "Most hit" } }) do
            local col = { key = def[1], rows = {} }
            local ox = (ci == 1) and -560 or 40
            col.head = txt(f, 19, "capsBold", GOLD, "LEFT"); col.head:SetSize(400, 24); col.head:SetPoint("TOPLEFT", f, "TOP", ox, -214)
            col.head:SetText(def[2])
            for i = 1, 10 do
                local y = -252 - (i - 1) * 32
                local r = {}
                r.rank = txt(f, 16, "serif", DIM, "RIGHT"); r.rank:SetSize(34, 22); r.rank:SetPoint("TOPLEFT", f, "TOP", ox, y)
                r.name = txt(f, 16, "serif", CREAM, "LEFT"); r.name:SetSize(330, 22); r.name:SetPoint("TOPLEFT", f, "TOP", ox + 44, y)
                r.n = txt(f, 16, "serifBold", GOLD, "RIGHT"); r.n:SetSize(90, 22); r.n:SetPoint("TOPLEFT", f, "TOP", ox + 384, y)
                col.rows[i] = r
            end
            f.cols[ci] = col
        end
        f.empty = txt(f, 18, "italic", DIM, "CENTER"); f.empty:SetSize(900, 60); f.empty:SetPoint("TOP", f, "TOP", 0, -380); f.empty:SetWordWrap(true)
        f.prev = UI:CreateButton(f, "Preview a hit", 150, 28); at(f.prev, f, 284, 691)
        f.prev:SetScript("OnClick", function() splat("Tinsel", true) end)
        f.me = txt(f, 15, "serif", CREAM, "LEFT"); f.me:SetSize(260, 22); at(f.me, f, 460, 695)
        f.how = txt(f, 12, "italic", DIM, "RIGHT"); f.how:SetSize(620, 34); f.how:SetPoint("TOPRIGHT", f, "TOPRIGHT", -278, -690); f.how:SetWordWrap(true)
        f.how:SetText("Throw one with /snow <name>, or /snow with a guildmate targeted. Counts fill in as people throw and get hit, so it builds up over the event.")
        f.relayout()
    end
    local mine = short(myName()):lower()
    f.title:SetText("Snowball Fight")
    local total = WV:Store().snow or 0
    f.sub:SetText("The guild has thrown " .. total .. " snowball" .. (total == 1 and "" or "s") .. " this Winter Veil.")
    local any = false
    for _, col in ipairs(f.cols) do
        local list = rankRows(col.key)
        if #list > 0 then any = true end
        for i, r in ipairs(col.rows) do
            local e = list[i]
            if e then
                local me = (e.name or ""):lower() == mine
                r.rank:SetText(i .. "."); r.name:SetText(e.name or "?"); r.n:SetText(e[col.key])
                local c = me and GOLD or CREAM
                r.name:SetTextColor(c[1], c[2], c[3])
            else r.rank:SetText(""); r.name:SetText(""); r.n:SetText("") end
        end
    end
    f.empty:SetText(any and "" or "Nobody has thrown a snowball yet. Be the first: /snowball <name>.")
    local m = statsTable()[mine]
    f.me:SetText("You: " .. (m and m.t or 0) .. " thrown, " .. (m and m.h or 0) .. " hit")
    f:Show()
end

function Panel:ShowSnow() self:GoTab("snow") end

local snowEv = CreateFrame("Frame")
snowEv:RegisterEvent("PLAYER_LOGIN")
snowEv:SetScript("OnEvent", function()
    if GuildOS.SyncService then
        GuildOS.SyncService.GUILD_ONLY_DOMAINS.wvsnow = true
        GuildOS.SyncService:On("wvsnow", onSnow)
    end
    local A = amb()
    if A and A.AfterGreet then A:AfterGreet(function() Panel:LoginNudges() end) end
    if C_Timer and C_Timer.After then C_Timer.After(45, function() pcall(shareStats) end) end
end)
