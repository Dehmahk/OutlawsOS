----------------------------------------------------------------------
-- OutlawOS - the Lunar New Year tab (Feb 6 to Feb 20, 2027)
--
-- A red and gold header with the Year of the Goat medallion, the four goals and the Firecracker, then four
-- views: Red Envelopes, Lantern Wishes, Elder Passport and Zodiac Fortune (Modules/LunarNewYear.lua). The
-- screen is drawn at its own size (1300 x 760) and scaled to the tab.
----------------------------------------------------------------------
local LN = GuildOS.LunarNewYear
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\Lunar\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local W_, H_ = 1300, 760

local CREAM = { 1.00, 0.93, 0.78 }
local GOLD  = { 0.98, 0.78, 0.30 }
local DIM   = { 0.75, 0.66, 0.55 }
local RED   = { 0.95, 0.30, 0.22 }
local GREEN = { 0.45, 0.85, 0.45 }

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
local function at(region, parent, x, y, point) region:SetPoint(point or "TOPLEFT", parent, "TOPLEFT", x, -y) end
local function tex(parent, name, w, h, x, y, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(MEDIA .. name); t:SetSize(w, h); at(t, parent, x, y)
    return t
end
local function fill(parent, r, g, b, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(WHITE); t:SetVertexColor(r, g, b, a or 1)
    return t
end
local function classHex(c)
    local cc = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    if not cc then return "ffeedd" end
    return string.format("%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255)
end
local function countdown(secs)
    if secs <= 0 then return "now" end
    local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
    if d > 0 then return string.format("%d day%s, %d hour%s", d, d == 1 and "" or "s", h, h == 1 and "" or "s") end
    if h > 0 then return string.format("%d hour%s, %d min", h, h == 1 and "" or "s", m) end
    return string.format("%d min", math.max(1, m))
end
-- A gold button with a label sized for this screen.
local function primary(b, size)
    local UI = GuildOS.UI
    if UI.SetButtonVariant then pcall(UI.SetButtonVariant, UI, b, "primary") end
    if b.label then font(b.label, size or 17, "serifBold") end
    return b
end
local function bigLabel(b, size)
    if b.label then font(b.label, size or 17, "serifBold") end
    return b
end
local function box(parent, x, y, w, h)
    local f
    if GuildOS.Art and GuildOS.Art.Ornate then
        f = GuildOS.Art.Ornate(parent, 26)
    else
        f = CreateFrame("Frame", nil, parent)
        local b = fill(f, 0.03, 0.06, 0.10, 0.95); b:SetAllPoints()
    end
    f:SetSize(w, h); at(f, parent, x, y)
    return f
end

local Panel = {}
GuildOS.LunarNewYearPanel = Panel

function Panel:Build(panel)
    local UI = GuildOS.UI
    local ui = { view = "envelopes", design = "goat" }
    self.ui = ui
    local c = CreateFrame("Frame", nil, panel)
    c:SetSize(W_, H_)
    c:SetPoint("CENTER", panel, "CENTER", 0, 0)
    local function fitScale()
        local w, h = panel:GetWidth() or 0, panel:GetHeight() or 0
        if w > 10 and h > 10 then c:SetScale(math.min(w / W_, h / H_)) end
    end
    panel:HookScript("OnSizeChanged", fitScale)
    fitScale()
    if c.SetClipsChildren then c:SetClipsChildren(true) end
    ui.c = c

    ------------------------------------------------------------------ the header
    local head = CreateFrame("Frame", nil, c); head:SetSize(W_ - 8, 132); at(head, c, 4, 4)
    local hb = fill(head, 1, 1, 1, 1); hb:SetAllPoints()
    if hb.SetGradient and CreateColor then
        pcall(hb.SetGradient, hb, "HORIZONTAL", CreateColor(0.45, 0.04, 0.03, 1), CreateColor(0.22, 0.02, 0.02, 1))
    else hb:SetVertexColor(0.36, 0.03, 0.03, 1) end
    for _, y in ipairs({ 0, 129 }) do
        local r = fill(head, 0.98, 0.78, 0.30, 0.9, "ARTWORK"); r:SetSize(W_ - 8, 3); at(r, head, 0, y)
    end
    tex(head, "goat", 116, 116, 14, 8)
    ui.title = txt(head, 38, "serifBold", GOLD); at(ui.title, head, 144, 16); ui.title:SetText("Lunar New Year")
    ui.sub = txt(head, 18, "italic", CREAM); at(ui.sub, head, 146, 62)
    ui.sub:SetText("The Year of the Goat  \194\183  Saturday, Feb 6 to Saturday, Feb 20, 2027")
    ui.clock = txt(head, 14, "serif", DIM); ui.clock:SetWidth(540); at(ui.clock, head, 146, 92)

    -- the goals, right side
    ui.goals = {}
    local GOALS = { { "env", "Envelope" }, { "wish", "Wish" }, { "elders", "Elders" }, { "fortune", "Fortunes" } }
    for i, g in ipairs(GOALS) do
        local x = 690 + (i - 1) * 118
        local chip = CreateFrame("Frame", nil, head); chip:SetSize(110, 70); at(chip, head, x, 16)
        local bg = fill(chip, 0, 0, 0, 0.35); bg:SetAllPoints()
        local edge = fill(chip, 0.98, 0.78, 0.30, 0.5, "BORDER"); edge:SetPoint("BOTTOMLEFT"); edge:SetPoint("BOTTOMRIGHT"); edge:SetHeight(2)
        local name = txt(chip, 14, "serif", DIM, "CENTER"); name:SetWidth(110); at(name, chip, 0, 8); name:SetText(g[2])
        local val = txt(chip, 22, "serifBold", CREAM, "CENTER"); val:SetWidth(110); at(val, chip, 0, 32)
        ui.goals[g[1]] = { val = val, edge = edge }
    end
    local fc = CreateFrame("Frame", nil, head); fc:SetSize(110, 70); at(fc, head, 690 + 4 * 118, 16)
    local fcb = fill(fc, 0, 0, 0, 0.35); fcb:SetAllPoints()
    ui.fcIcon = fc:CreateTexture(nil, "ARTWORK"); ui.fcIcon:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\ks_firecracker")
    ui.fcIcon:SetSize(44, 44); at(ui.fcIcon, fc, 33, 4)
    ui.fcText = txt(fc, 13, "serif", DIM, "CENTER"); ui.fcText:SetWidth(110); at(ui.fcText, fc, 0, 50)
    fc:EnableMouse(true)
    fc:SetScript("OnEnter", function(self_)
        GameTooltip:SetOwner(self_, "ANCHOR_BOTTOM"); GameTooltip:ClearLines()
        GameTooltip:AddLine("Lunar Festival Firecracker", 0.12, 1, 0)
        GameTooltip:AddLine("Finish all four: send an envelope, write a wish, visit 8 elders and draw fortunes on 7 days.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fc:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.goalHint = txt(head, 13, "italic", DIM, "LEFT"); ui.goalHint:SetWidth(580); at(ui.goalHint, head, 690, 90)
    ui.goalHint:SetText("Finish all four goals for the Lunar Festival Firecracker.")

    -- the Guild Master's preview
    ui.pv = {}
    local PV = { { "start", "Day 1" }, { "mid", "Day 9" }, { "release", "Lanterns rise" } }
    for i, p in ipairs(PV) do
        local b = bigLabel(UI:CreateButton(c, p[2], 110, 24), 14); at(b, c, 146 + (i - 1) * 118, 112)
        b:SetScript("OnClick", function() LN:Preview(p[1]) end)
        b:SetScript("OnEnter", function(self_)
            GameTooltip:SetOwner(self_, "ANCHOR_BOTTOM"); GameTooltip:ClearLines()
            GameTooltip:AddLine("Preview: " .. p[2], 1, 0.82, 0.3)
            GameTooltip:AddLine("Only you see this. Nothing is sent to the guild.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ui.pv[i] = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(420, 24); at(ui.pvBar, c, 146 + 3 * 118, 112)
    local pvb = fill(ui.pvBar, 0.75, 0.08, 0.06, 0.95); pvb:SetAllPoints()
    ui.pvBar.lbl = txt(ui.pvBar, 14, "serifBold", CREAM, "CENTER"); ui.pvBar.lbl:SetWidth(420); at(ui.pvBar.lbl, ui.pvBar, 0, 4)
    ui.pvBar.lbl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() LN:Preview("off") end)

    ------------------------------------------------------------------ the view buttons
    ui.tabs = {}
    local VIEWS = { { "envelopes", "Red Envelopes" }, { "lanterns", "Lantern Wishes" }, { "passport", "Elder Passport" }, { "fortune", "Zodiac Fortune" }, { "pot", "Lucky Coins" } }
    for i, v in ipairs(VIEWS) do
        local b = bigLabel(UI:CreateButton(c, v[2], 246, 36), 18); at(b, c, 14 + (i - 1) * 256, 148)
        b.mark = fill(c, 0.98, 0.78, 0.30, 1, "ARTWORK"); b.mark:SetSize(246, 3); at(b.mark, c, 14 + (i - 1) * 256, 186)
        b:SetScript("OnClick", function() ui.view = v[1]; Panel:Refresh() end)
        ui.tabs[v[1]] = b
    end

    ------------------------------------------------------------------ the views
    local area = box(c, 6, 194, W_ - 12, H_ - 200)
    ui.area = area
    ui.views = {}
    local function view(id)
        local f = CreateFrame("Frame", nil, area); f:SetAllPoints(); f:Hide()
        ui.views[id] = f
        return f
    end

    -- Red Envelopes ---------------------------------------------------
    do
        local v = view("envelopes")
        local t1 = txt(v, 26, "serifBold", GOLD); at(t1, v, 30, 26); t1:SetText("Send a Red Envelope")
        ui.sentCount = txt(v, 16, "serif", DIM); at(ui.sentCount, v, 32, 62)
        local l1 = txt(v, 16, "serif", CREAM); at(l1, v, 32, 96); l1:SetText("To (a guildmate's name)")
        ui.to = UI:CreateInput(v, 300, 28, { max = 48, placeholder = "Character name" }); at(ui.to, v, 32, 120)
    -- names as you type (a preview's made-up Outlaws while it runs)
    if GuildOS.Festivals and GuildOS.Festivals.AttachNameSuggest then
        GuildOS.Festivals.AttachNameSuggest(ui.to, { source = function()
            if not LN.demo then return nil end
            local l = {}
            for _, n in ipairs(LN.DEMO_NAMES) do l[#l + 1] = { name = n, cls = "MAGE", online = true } end
            return l
        end })
    end
        local l2 = txt(v, 16, "serif", CREAM); at(l2, v, 32, 162); l2:SetText("Envelope")
        ui.designBtns = {}
        for i, d in ipairs(LN.DESIGNS) do
            local b = CreateFrame("Button", nil, v); b:SetSize(104, 112); at(b, v, 26 + (i - 1) * 118, 184)
            local sel = fill(b, 0.98, 0.78, 0.30, 0.25, "BACKGROUND"); sel:SetAllPoints(); b.sel = sel
            local im = b:CreateTexture(nil, "ARTWORK"); im:SetTexture(MEDIA .. "env_" .. d); im:SetSize(86, 86); im:SetPoint("TOP", 0, -2)
            local nm = txt(b, 13, "serif", CREAM, "CENTER"); nm:SetWidth(104); nm:SetPoint("BOTTOM", 0, 4); nm:SetText(LN.DESIGN_NAME[d])
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.12); hl:SetAllPoints()
            b:SetScript("OnClick", function() ui.design = d; Panel:Refresh() end)
            ui.designBtns[d] = b
        end
        local l3 = txt(v, 16, "serif", CREAM); at(l3, v, 32, 312); l3:SetText("Note (up to " .. LN.NOTE_MAX .. " characters)")
        ui.note = UI:CreateInput(v, 470, 28, { max = LN.NOTE_MAX, placeholder = "Happy New Year, Outlaw!" }); at(ui.note, v, 32, 336)
        ui.send = UI:CreateButton(v, "Send Envelope", 200, 34); at(ui.send, v, 32, 382)
        primary(ui.send)
        ui.sendMsg = txt(v, 15, "italic", DIM); ui.sendMsg:SetWidth(470); at(ui.sendMsg, v, 32, 426)
        ui.sentList = txt(v, 14, "serif", DIM); ui.sentList:SetWidth(470); ui.sentList:SetWordWrap(true); at(ui.sentList, v, 32, 470)
        ui.send:SetScript("OnClick", function()
            local ok, why = LN:SendEnvelope(ui.to:GetText() or "", ui.design, ui.note:GetText() or "")
            if ok then
                ui.sendMsg:SetText("|cff73d973Sent to " .. why .. ". It waits for them, sealed.|r")
                ui.to:SetText(""); ui.note:SetText(""); ui.to:ClearFocus(); ui.note:ClearFocus()
            else
                ui.sendMsg:SetText("|cffff6650" .. tostring(why) .. "|r")
            end
            Panel:Refresh()
        end)

        local div = fill(v, 0.98, 0.78, 0.30, 0.35, "ARTWORK"); div:SetSize(2, 500); at(div, v, 560, 26)
        local t2 = txt(v, 26, "serifBold", GOLD); at(t2, v, 590, 26); t2:SetText("Envelopes for You")
        ui.inboxCount = txt(v, 16, "serif", DIM); at(ui.inboxCount, v, 592, 62)
        local sf, child = UI:CreateScrollFrame(v)
        sf:SetSize(660, 450); at(sf, v, 590, 92)
        child:SetSize(640, 10)
        ui.inSF, ui.inChild, ui.inRows = sf, child, {}
        ui.inEmpty = txt(v, 16, "italic", DIM); ui.inEmpty:SetWidth(620); at(ui.inEmpty, v, 594, 100)
        ui.openAll = primary(UI:CreateButton(v, "Open All", 140, 30), 15); at(ui.openAll, v, 1100, 56)
        ui.openAll:SetScript("OnClick", function()
            for _, e in ipairs(LN:Inbox()) do if not e.opened then Panel:Play(e.from, true) end end
        end)

        -- The opening: the envelope pops up over the list and trembles, bursts open in a gold flash, and lucky
        -- coins spill out while the count runs up to its total; then the sender and the note. Open All plays
        -- them one after another, a little quicker. A click skips to the reveal, a second closes it.
        local fx = CreateFrame("Frame", nil, v); fx:SetFrameLevel(v:GetFrameLevel() + 20)
        fx:SetPoint("TOPLEFT", v, "TOPLEFT", 576, -10); fx:SetSize(700, 540); fx:EnableMouse(true); fx:Hide()
        fx.dim = fill(fx, 0.04, 0.01, 0.01, 0.88, "BACKGROUND"); fx.dim:SetAllPoints()
        local GLOW = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white"
        fx.glow = fx:CreateTexture(nil, "ARTWORK", nil, 1); fx.glow:SetTexture(GLOW); fx.glow:SetBlendMode("ADD")
        fx.glow:SetVertexColor(1, 0.45, 0.15); fx.glow:SetPoint("CENTER", fx, "TOPLEFT", 350, -200); fx.glow:SetSize(420, 420)
        fx.env = fx:CreateTexture(nil, "ARTWORK", nil, 3); fx.env:SetPoint("CENTER", fx, "TOPLEFT", 350, -200); fx.env:SetSize(230, 230)
        fx.flash = fx:CreateTexture(nil, "OVERLAY", nil, 4); fx.flash:SetTexture(GLOW); fx.flash:SetBlendMode("ADD")
        fx.flash:SetVertexColor(1, 0.85, 0.45); fx.flash:SetPoint("CENTER", fx, "TOPLEFT", 350, -200); fx.flash:SetSize(560, 560)
        fx.count = txt(fx, 34, "serifBold", GOLD, "CENTER"); fx.count:SetWidth(660); at(fx.count, fx, 20, 330)
        fx.name = txt(fx, 24, "serifBold", CREAM, "CENTER"); fx.name:SetWidth(660); at(fx.name, fx, 20, 378)
        fx.note = txt(fx, 19, "italic", CREAM, "CENTER"); fx.note:SetWidth(620); fx.note:SetWordWrap(true); at(fx.note, fx, 40, 414)
        fx.coins = {}
        for i = 1, 24 do
            local cn = fx:CreateTexture(nil, "OVERLAY", nil, 5); cn:SetTexture(MEDIA .. "coin_small"); cn:Hide()
            fx.coins[i] = cn
        end
        fx:SetScript("OnMouseDown", function() if ui.cur then ui.cur.skip = true end end)
        ui.fx, ui.queue = fx, {}
        v:SetScript("OnUpdate", function(_, e) if ui.cur or #ui.queue > 0 then pcall(Panel._Step, Panel, e) end end)
    end

    -- Lantern Wishes --------------------------------------------------
    do
        local v = view("lanterns")
        ui.lnBig = tex(v, "lantern", 230, 230, 30, 30)
        ui.lnTitle = txt(v, 26, "serifBold", GOLD); at(ui.lnTitle, v, 280, 26)
        ui.lnDesc = txt(v, 16, "serif", CREAM); ui.lnDesc:SetWidth(940); ui.lnDesc:SetWordWrap(true); at(ui.lnDesc, v, 282, 64)
        ui.wish = UI:CreateInput(v, 720, 30, { max = LN.WISH_MAX, placeholder = "Write one wish for the new year" }); at(ui.wish, v, 282, 128)
        ui.wishSave = UI:CreateButton(v, "Light Lantern", 180, 32); at(ui.wishSave, v, 1016, 127)
        primary(ui.wishSave)
        ui.wishMsg = txt(v, 15, "italic", DIM); ui.wishMsg:SetWidth(900); at(ui.wishMsg, v, 282, 170)
        ui.myWish = txt(v, 18, "italic", CREAM); ui.myWish:SetWidth(920); ui.myWish:SetWordWrap(true); at(ui.myWish, v, 282, 200)
        ui.wishSave:SetScript("OnClick", function()
            local ok, why = LN:SetWish(ui.wish:GetText() or "")
            if ok then ui.wishMsg:SetText("|cff73d973Your lantern is lit. It rises with all the others on Feb 20.|r"); ui.wish:SetText(""); ui.wish:ClearFocus()
            else ui.wishMsg:SetText("|cffff6650" .. tostring(why) .. "|r") end
            Panel:Refresh()
        end)
        -- the waiting lanterns (before) or the sky (after)
        ui.ground = {}
        for i = 1, 24 do
            local t = v:CreateTexture(nil, "ARTWORK"); t:SetTexture(MEDIA .. "lantern_dark"); t:SetSize(80, 80)
            -- waiting on the ground: unlit, until Feb 20
            if t.SetDesaturated then t:SetDesaturated(true) end
            t:SetVertexColor(0.75, 0.45, 0.40, 0.85)
            at(t, v, 30 + ((i - 1) % 12) * 100, 300 + math.floor((i - 1) / 12) * 100)
            ui.ground[i] = t
        end
        local sf, child = UI:CreateScrollFrame(v)
        sf:SetSize(1230, 300); at(sf, v, 24, 250)
        child:SetSize(1210, 10)
        ui.skySF, ui.skyChild, ui.skyCards = sf, child, {}
    end

    -- Elder Passport --------------------------------------------------
    do
        local v = view("passport")
        local t = txt(v, 26, "serifBold", GOLD); at(t, v, 30, 26); t:SetText("Elder Passport")
        local d = txt(v, 16, "serif", CREAM); d:SetWidth(1200); d:SetWordWrap(true); at(d, v, 32, 64)
        d:SetText("Speak to the Lunar Festival elders in the game. Your passport stamps itself when you talk to one. "
            .. LN.ELDERS_GOAL .. " elders earn the Elder's Passport, " .. LN.ELDERS_JADE .. " earn the Jade Elder Seal.")
        ui.ppTrack = fill(v, 0, 0, 0, 0.5, "ARTWORK"); ui.ppTrack:SetSize(1200, 18); at(ui.ppTrack, v, 32, 104)
        ui.ppFill = fill(v, 0.85, 0.20, 0.12, 1, "ARTWORK", 1); ui.ppFill:SetHeight(18); at(ui.ppFill, v, 32, 104)
        ui.ppMark = fill(v, 0.98, 0.78, 0.30, 1, "ARTWORK", 2); ui.ppMark:SetSize(3, 26)
        at(ui.ppMark, v, 32 + math.floor(1200 * LN.ELDERS_GOAL / LN.ELDERS_JADE), 100)
        ui.ppText = txt(v, 16, "serif", CREAM); at(ui.ppText, v, 32, 130)
        ui.stamps = {}
        for i = 1, LN.ELDERS_JADE do
            local col, row = (i - 1) % 10, math.floor((i - 1) / 10)
            local x, y = 32 + col * 121, 166 + row * 180
            local s = v:CreateTexture(nil, "ARTWORK"); s:SetSize(96, 96); at(s, v, x + 10, y)
            local n = txt(v, 13, "serif", CREAM, "CENTER"); n:SetWidth(116); n:SetWordWrap(true); at(n, v, x - 2, y + 100)
            local num = txt(v, 22, "serifBold", DIM, "CENTER"); num:SetWidth(96); at(num, v, x + 10, y + 36)
            ui.stamps[i] = { tex = s, name = n, num = num }
        end
        ui.ppMore = txt(v, 15, "italic", DIM); at(ui.ppMore, v, 32, 528)
    end

    -- Zodiac Fortune --------------------------------------------------
    do
        local v = view("fortune")
        tex(v, "goat", 250, 250, 40, 30)
        ui.draw = UI:CreateButton(v, "Draw Today's Fortune", 250, 38); at(ui.draw, v, 40, 296)
        primary(ui.draw)
        ui.draw:SetScript("OnClick", function() LN:DrawFortune(); Panel:Refresh() end)
        -- once today's is drawn: when the next one comes, in place of the button
        ui.drawNext = txt(v, 17, "serifBold", GOLD, "CENTER"); ui.drawNext:SetWidth(290); at(ui.drawNext, v, 20, 300)
        ui.fdText = txt(v, 16, "serif", CREAM, "CENTER"); ui.fdText:SetWidth(290); at(ui.fdText, v, 20, 346)
        ui.pips = {}
        for i = 1, LN.DAYS do
            local p = fill(v, 0.3, 0.3, 0.3, 1, "ARTWORK"); p:SetSize(14, 14)
            at(p, v, 40 + ((i - 1) % 8) * 31, 378 + math.floor((i - 1) / 8) * 24)
            ui.pips[i] = p
        end
        ui.fdHint = txt(v, 14, "italic", DIM, "CENTER"); ui.fdHint:SetWidth(290); ui.fdHint:SetWordWrap(true); at(ui.fdHint, v, 20, 434)
        ui.fdHint:SetText("Fortunes on " .. LN.FORTUNE_GOAL .. " days earn the Golden Goat.")

        local div = fill(v, 0.98, 0.78, 0.30, 0.35, "ARTWORK"); div:SetSize(2, 500); at(div, v, 330, 26)
        ui.fTitle = txt(v, 26, "serifBold", GOLD); at(ui.fTitle, v, 360, 26)
        ui.fText = txt(v, 26, "italic", CREAM); ui.fText:SetWidth(870); ui.fText:SetWordWrap(true); at(ui.fText, v, 360, 80)
        ui.fLucky = txt(v, 18, "serif", GOLD); ui.fLucky:SetWidth(870); at(ui.fLucky, v, 360, 200)
        -- Blessed fortunes (the pot's second tier): a gold frame and a blessing line
        ui.fBless = txt(v, 17, "italic", { 1.0, 0.85, 0.40 }); ui.fBless:SetWidth(870); at(ui.fBless, v, 360, 232)
        ui.fFrame = {}
        for _, e in ipairs({ { 346, 66, 900, 2 }, { 346, 254, 900, 2 }, { 346, 66, 2, 190 }, { 1244, 66, 2, 190 } }) do
            local t = fill(v, 0.98, 0.78, 0.30, 0.9, "ARTWORK"); t:SetSize(e[3], e[4]); at(t, v, e[1], e[2])
            ui.fFrame[#ui.fFrame + 1] = t
        end
        local pt = txt(v, 18, "serifBold", DIM); at(pt, v, 360, 260); pt:SetText("Earlier fortunes")
        ui.fPast = txt(v, 15, "serif", DIM); ui.fPast:SetWidth(870); ui.fPast:SetWordWrap(true); ui.fPast:SetSpacing(6); at(ui.fPast, v, 360, 290)
    end

    -- Lucky Coins: the guild pot, its three tiers, the sender raffle and the Omen runs ------------
    do
        local v = view("pot")
        local t = txt(v, 26, "serifBold", GOLD); at(t, v, 30, 22); t:SetText("The Lucky Coin Pot")
        local d = txt(v, 15, "serif", CREAM); d:SetWidth(860); d:SetWordWrap(true); at(d, v, 32, 58)
        d:SetText("Every red envelope sent puts its lucky coins in the guild pot. Each tier the pot passes unlocks rewards for everyone.")
        ui.potTotal = txt(v, 30, "serifBold", GOLD, "RIGHT"); ui.potTotal:SetWidth(340); at(ui.potTotal, v, 900, 24)
        ui.potTrack = fill(v, 0, 0, 0, 0.5, "ARTWORK"); ui.potTrack:SetSize(1200, 18); at(ui.potTrack, v, 32, 96)
        ui.potFill = fill(v, 0.95, 0.70, 0.20, 1, "ARTWORK", 1); ui.potFill:SetHeight(18); at(ui.potFill, v, 32, 96)
        local MAXP = LN.TIERS[#LN.TIERS].at
        for _, tr in ipairs(LN.TIERS) do
            local mk = fill(v, 1, 1, 1, 0.9, "ARTWORK", 2); mk:SetSize(3, 26); at(mk, v, 32 + math.floor(1200 * tr.at / MAXP) - 2, 92)
        end
        ui.tierCards = {}
        for i, tr in ipairs(LN.TIERS) do
            local x = 32 + (i - 1) * 404
            local cd = CreateFrame("Frame", nil, v); cd:SetSize(392, 178); at(cd, v, x, 128)
            cd.bg = fill(cd, 0.20, 0.04, 0.02, 0.6); cd.bg:SetAllPoints()
            cd.edge = fill(cd, 0.98, 0.78, 0.30, 0.5, "BORDER"); cd.edge:SetPoint("TOPLEFT"); cd.edge:SetPoint("TOPRIGHT"); cd.edge:SetHeight(3)
            cd.title = txt(cd, 19, "serifBold", GOLD); cd.title:SetWidth(370); at(cd.title, cd, 12, 10)
            cd.title:SetText(string.format("%s coins  \194\183  %s", tostring(tr.at):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""), tr.name))
            cd.body = txt(cd, 14, "serif", CREAM); cd.body:SetWidth(368); cd.body:SetWordWrap(true); cd.body:SetSpacing(4); at(cd.body, cd, 12, 40)
            cd.body:SetText("- " .. table.concat(tr.rewards, "\n- "))
            cd.status = txt(cd, 15, "serifBold", DIM); cd.status:SetWidth(370); at(cd.status, cd, 12, 150)
            ui.tierCards[i] = cd
        end
        -- the sender raffle
        local rb = CreateFrame("Frame", nil, v); rb:SetSize(596, 200); at(rb, v, 32, 320)
        local rbg = fill(rb, 0, 0, 0, 0.3); rbg:SetAllPoints()
        local rt = txt(rb, 20, "serifBold", GOLD); at(rt, rb, 12, 10); rt:SetText("Sender Raffle")
        ui.raffle = txt(rb, 15, "serif", CREAM); ui.raffle:SetWidth(570); ui.raffle:SetWordWrap(true); ui.raffle:SetSpacing(4); at(ui.raffle, rb, 12, 42)
        ui.drawBtn = primary(UI:CreateButton(rb, "Draw the Winner", 180, 30), 15); ui.drawBtn:SetPoint("BOTTOMRIGHT", -12, 12)
        ui.drawBtn:SetScript("OnClick", function() LN:RunDraw(); Panel:Refresh() end)
        -- Omen runs
        local ob = CreateFrame("Frame", nil, v); ob:SetSize(596, 200); at(ob, v, 640, 320)
        local obg = fill(ob, 0, 0, 0, 0.3); obg:SetAllPoints()
        local ot = txt(ob, 20, "serifBold", GOLD); at(ot, ob, 12, 10); ot:SetText("Omen Runs")
        ui.omenList = txt(ob, 14, "serif", CREAM); ui.omenList:SetWidth(570); ui.omenList:SetWordWrap(true); ui.omenList:SetSpacing(3); at(ui.omenList, ob, 12, 40)
        ui.omenDays, ui.omenHours, ui.omenDay, ui.omenHour = {}, {}, nil, 20
        for i = 11, 16 do
            local b = UI:CreateButton(ob, "Feb " .. i, 58, 24); b:SetPoint("BOTTOMLEFT", 12 + (i - 11) * 62, 46)
            b:SetScript("OnClick", function() ui.omenDay = i; Panel:Refresh() end)
            ui.omenDays[i] = b
        end
        for j, h in ipairs({ 18, 19, 20, 21, 22 }) do
            local lab = (h > 12 and (h - 12) or h) .. " PM"
            local b = UI:CreateButton(ob, lab, 58, 24); b:SetPoint("BOTTOMLEFT", 12 + (j - 1) * 62, 14)
            b:SetScript("OnClick", function() ui.omenHour = h; Panel:Refresh() end)
            ui.omenHours[h] = b
        end
        ui.omenGo = primary(UI:CreateButton(ob, "Schedule Omen Run", 190, 30), 14); ui.omenGo:SetPoint("BOTTOMRIGHT", -12, 14)
        ui.omenMsg = txt(ob, 13, "italic", DIM, "RIGHT"); ui.omenMsg:SetWidth(200); ui.omenMsg:SetWordWrap(true); ui.omenMsg:SetPoint("BOTTOMRIGHT", -12, 52)
        ui.omenGo:SetScript("OnClick", function()
            local ok, why = LN:ScheduleOmen(ui.omenDay, ui.omenHour)
            if ok then ui.omenMsg:SetText("|cff73d973On the calendar: " .. GuildOS:BothTimes(why) .. ".|r")
            else ui.omenMsg:SetText("|cffff6650" .. tostring(why) .. "|r") end
            Panel:Refresh()
        end)
    end

    LN:Listen(function() if ui.c:IsVisible() then Panel:Refresh() end end)
    c:SetScript("OnShow", function() Panel.ui = ui; Panel:Refresh() end)   -- built twice (own tab, Festivals): the shown one paints
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(30, function() if ui.c:IsVisible() then pcall(Panel.Refresh, Panel) end end)
    end
    Panel:Refresh()
    return c
end

----------------------------------------------------------------------
-- Painting
----------------------------------------------------------------------
local function setActive(btn, on)
    if not btn then return end
    btn.mark:SetShown(on)
    local col = on and GOLD or CREAM
    btn.label:SetTextColor(col[1], col[2], col[3])
    btn.baseLabelColor = { col[1], col[2], col[3] }
end

function Panel:Refresh()
    local ui = self.ui
    if not ui or not ui.c then return end
    local now = LN:Now()
    local preview = LN.demo ~= nil
    local mayPv = LN:MayPreview()
    for _, b in ipairs(ui.pv) do b:SetShown(mayPv and not preview) end
    ui.pvBar:SetShown(preview)

    -- header clock
    -- every time on the server's clock, and the player's own beside it
    local function when(ts) return GuildOS:BothTimes(ts) end
    if now < LN.SHOW_FROM then ui.clock:SetText("Starts in " .. countdown(LN.SHOW_FROM - now) .. ": " .. when(LN.SHOW_FROM) .. ".")
    elseif now < LN.RELEASE_AT then
        ui.clock:SetText(string.format("Day %d/%d  \194\183  Lanterns rise in %s: %s", LN:Day() or 1, LN.DAYS, countdown(LN.RELEASE_AT - now), when(LN.RELEASE_AT)))
    elseif now < LN.SHOW_UNTIL then ui.clock:SetText("The lanterns have risen!  \194\183  Ends " .. when(LN.SHOW_UNTIL) .. ".")
    else ui.clock:SetText("The festival is over. Your keepsakes stay in your Collection.") end

    -- goals
    local g = LN:Goals()
    local function goal(id, done, text)
        local x = ui.goals[id]
        x.val:SetText(text)
        x.val:SetTextColor(done and GREEN[1] or CREAM[1], done and GREEN[2] or CREAM[2], done and GREEN[3] or CREAM[3])
        x.edge:SetVertexColor(done and 0.45 or 0.98, done and 0.85 or 0.78, done and 0.45 or 0.30, done and 1 or 0.4)
    end
    goal("env", g.env ~= nil, g.env and "Sent" or "0 / 1")
    goal("wish", g.wish ~= nil, g.wish and "Written" or "0 / 1")
    goal("elders", g.e8 ~= nil, string.format("%d / %d", math.min(g.el, LN.ELDERS_GOAL), LN.ELDERS_GOAL))
    goal("fortune", g.f7 ~= nil, string.format("%d / %d", math.min(g.fd, LN.FORTUNE_GOAL), LN.FORTUNE_GOAL))
    ui.fcIcon:SetDesaturated(not g.all)
    ui.fcIcon:SetAlpha(g.all and 1 or 0.55)
    ui.fcText:SetText(g.all and "|cff73d973Earned!|r" or "Firecracker")
    local pot = LN:Pot()
    local ni, nt = LN:NextTier()
    ui.goalHint:SetText(string.format("Lucky Coin pot: %d%s  \194\183  Finish all four goals for the Firecracker.",
        pot.total, nt and (" / " .. nt.at) or " (all tiers!)"))

    -- view buttons
    local sealed = LN:SealedCount()
    ui.tabs.envelopes.label:SetText(sealed > 0 and string.format("Red Envelopes (%d)", sealed) or "Red Envelopes")
    for id, b in pairs(ui.tabs) do setActive(b, id == ui.view) end
    for id, f in pairs(ui.views) do f:SetShown(id == ui.view) end

    local paint = self["Paint_" .. ui.view]
    if paint then pcall(paint, self, ui, now) end
end

function Panel:Paint_envelopes(ui)
    local running = LN:Running()
    local n = LN:SentCount()
    ui.sentCount:SetText(string.format("Sent %d of %d. One envelope per guildmate.", n, LN.MAX_SENT))
    for d, b in pairs(ui.designBtns) do b.sel:SetShown(d == ui.design) end
    local can = running and n < LN.MAX_SENT
    ui.send:SetEnabled(can)
    if not running then ui.sendMsg:SetText("The festival isn't running.")
    elseif n >= LN.MAX_SENT then ui.sendMsg:SetText("You've sent all " .. LN.MAX_SENT .. " envelopes. Generous!") end
    local names = {}
    for _, e in pairs(LN:Sent()) do names[#names + 1] = tostring(e.tn or "?") end
    table.sort(names)
    ui.sentList:SetText(#names > 0 and ("Sent to: " .. table.concat(names, ", ")) or "")

    local list = LN:Inbox()
    local sealed = 0
    for _, e in ipairs(list) do if not e.opened then sealed = sealed + 1 end end
    ui.inboxCount:SetText(#list == 0 and "" or string.format("%d envelope%s, %d sealed.", #list, #list == 1 and "" or "s", sealed))
    ui.openAll:SetShown(sealed > 1)
    ui.inEmpty:SetText(#list == 0 and "No envelopes yet. When a guildmate sends you one, it waits here, sealed." or "")
    local UI = GuildOS.UI
    local ROW = 96
    for i, e in ipairs(list) do
        local r = ui.inRows[i]
        if not r then
            r = CreateFrame("Frame", nil, ui.inChild); r:SetSize(630, ROW - 6)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            local bg = fill(r, 0, 0, 0, 0.3); bg:SetAllPoints()
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(80, 80); r.icon:SetPoint("LEFT", 4, 0)
            r.from = txt(r, 18, "serifBold", CREAM); r.from:SetPoint("TOPLEFT", 96, -10); r.from:SetWidth(380)
            r.body = txt(r, 16, "italic", CREAM); r.body:SetPoint("TOPLEFT", 96, -36); r.body:SetWidth(520); r.body:SetWordWrap(true)
            r.coins = txt(r, 15, "serif", GOLD, "RIGHT"); r.coins:SetPoint("TOPRIGHT", -10, -12); r.coins:SetWidth(160)
            r.open = UI:CreateButton(r, "Open", 110, 30); r.open:SetPoint("RIGHT", -12, -10)
            primary(r.open, 16)
            ui.inRows[i] = r
        end
        r.icon:SetTexture(MEDIA .. "env_" .. (LN.DESIGN_SET[e.d] and e.d or "goat"))
        r.from:SetText("From |cff" .. classHex(e.cls) .. tostring(e.name) .. "|r")
        if e.opened then
            r.icon:SetDesaturated(false)
            r.body:SetText(e.n ~= "" and ("\"" .. e.n .. "\"") or "(no note)")
            r.coins:SetText(string.format("+%d lucky coins", e.coins))
            r.open:Hide()
        else
            r.body:SetText("|cffb9ab8eSealed. Open it when you're ready.|r")
            r.coins:SetText("")
            r.open:Show()
            local from = e.from
            r.open:SetScript("OnClick", function() Panel:Play(from) end)
        end
        r:Show()
    end
    for i = #list + 1, #ui.inRows do ui.inRows[i]:Hide() end
    ui.inChild:SetHeight(math.max(10, #list * ROW))
end

function Panel:Paint_lanterns(ui, now)
    local released = LN:Released()
    local lanterns = LN:Lanterns()
    local mine = LN:MyWish()
    local lit = released or mine ~= nil
    ui.lnBig:SetTexture(MEDIA .. (lit and "lantern" or "lantern_dark"))
    if ui.lnBig.SetDesaturated then ui.lnBig:SetDesaturated(not lit) end
    if lit then ui.lnBig:SetVertexColor(1, 1, 1, 1) else ui.lnBig:SetVertexColor(0.75, 0.45, 0.40, 0.85) end
    local open = LN:Running() and not released
    ui.wish:SetShown(open); ui.wishSave:SetShown(open)
    if released then
        ui.lnTitle:SetText(LN:GoldenSky() and "The Golden Lanterns Have Risen" or "The Lanterns Have Risen")
        Panel:Fireworks(LN:GoldenSky())
        ui.lnDesc:SetText(string.format("%d lantern%s rose over the guild on Feb 20. Every wish is below.", #lanterns, #lanterns == 1 and "" or "s"))
        ui.wishMsg:SetText("")
        ui.myWish:SetText(mine and ("Your wish: \"" .. mine.w .. "\"") or "")
    else
        ui.lnTitle:SetText("Lantern Wishes")
        ui.lnDesc:SetText(string.format("Write one wish for the new year. Every lantern waits on the ground until Saturday, Feb 20, when they all rise together and the guild can read them. %d lantern%s waiting.",
            #lanterns, #lanterns == 1 and " is" or "s are"))
        ui.myWish:SetText(mine and ("Your lantern: \"" .. mine.w .. "\"  |cffb9ab8e(you can change it until Feb 20)|r") or "")
        ui.wishSave.label:SetText(mine and "Change Wish" or "Light Lantern")
    end
    if not released then Panel:Fireworks(false) end
    -- ground lanterns before, the sky after
    for i, t in ipairs(ui.ground) do t:SetShown(not released and i <= #lanterns) end
    ui.skySF:SetShown(released)
    if released then
        local CARD_W, CARD_H = 400, 96
        for i, l in ipairs(lanterns) do
            local cd = ui.skyCards[i]
            if not cd then
                cd = CreateFrame("Frame", nil, ui.skyChild); cd:SetSize(CARD_W - 10, CARD_H - 8)
                local bg = fill(cd, 0.25, 0.03, 0.02, 0.55); bg:SetAllPoints()
                cd.icon = cd:CreateTexture(nil, "ARTWORK"); cd.icon:SetTexture(MEDIA .. "lantern"); cd.icon:SetSize(70, 70); cd.icon:SetPoint("LEFT", 4, 0)
                cd.name = txt(cd, 16, "serifBold", CREAM); cd.name:SetPoint("TOPLEFT", 78, -8); cd.name:SetWidth(300)
                cd.wish = txt(cd, 14, "italic", CREAM); cd.wish:SetPoint("TOPLEFT", 78, -30); cd.wish:SetWidth(300); cd.wish:SetWordWrap(true)
                ui.skyCards[i] = cd
            end
            cd:ClearAllPoints()
            cd:SetPoint("TOPLEFT", ((i - 1) % 3) * CARD_W, -math.floor((i - 1) / 3) * CARD_H)
            -- the Golden Sky (the pot's second tier): gold lanterns
            if LN:GoldenSky() then cd.icon:SetVertexColor(1, 0.85, 0.35) else cd.icon:SetVertexColor(1, 1, 1) end
            cd.name:SetText("|cff" .. classHex(l.c) .. tostring(l.n) .. "|r")
            cd.wish:SetText("\"" .. tostring(l.w) .. "\"")
            cd:Show()
        end
        for i = #lanterns + 1, #ui.skyCards do ui.skyCards[i]:Hide() end
        ui.skyChild:SetHeight(math.max(10, math.ceil(#lanterns / 3) * CARD_H))
    end
end

function Panel:Paint_passport(ui)
    local list = LN:ElderList()
    local n = #list
    ui.ppFill:SetWidth(math.max(1, math.floor(1200 * math.min(n, LN.ELDERS_JADE) / LN.ELDERS_JADE)))
    local msg = string.format("%d elder%s visited.", n, n == 1 and "" or "s")
    if n >= LN.ELDERS_JADE then msg = msg .. "  |cff73d973Elder's Passport and Jade Elder Seal earned!|r"
    elseif n >= LN.ELDERS_GOAL then msg = msg .. string.format("  |cff73d973Elder's Passport earned!|r  %d more for the Jade Elder Seal.", LN.ELDERS_JADE - n)
    else msg = msg .. string.format("  %d more for the Elder's Passport.", LN.ELDERS_GOAL - n) end
    ui.ppText:SetText(msg)
    for i, s in ipairs(ui.stamps) do
        local e = list[i]
        if e then
            s.tex:SetTexture(MEDIA .. "stamp"); s.name:SetText(e.name:gsub("^Elder ", "")); s.num:SetText("")
        else
            s.tex:SetTexture(MEDIA .. "stamp_empty"); s.name:SetText(""); s.num:SetText(tostring(i))
        end
    end
    ui.ppMore:SetText(n > LN.ELDERS_JADE and string.format("And %d more: %s.", n - LN.ELDERS_JADE, (function()
        local more = {}
        for i = LN.ELDERS_JADE + 1, n do more[#more + 1] = list[i].name end
        return table.concat(more, ", ")
    end)()) or "")
end

function Panel:Paint_fortune(ui)
    local day = LN:Day()
    local m = LN:Mine()
    local drawn = LN:TodayDrawn()
    ui.draw:SetShown(day ~= nil and not drawn)
    local nextAt = day and (LN.SHOW_FROM + day * 86400)
    if drawn and day and day < LN.DAYS then
        ui.drawNext:SetText("Next fortune in " .. countdown(nextAt - LN:Now()))
    elseif drawn then
        ui.drawNext:SetText("That was the last fortune of the year.")
    else ui.drawNext:SetText("") end
    local n = LN:FortuneDays()
    ui.fdText:SetText(string.format("Fortunes drawn on %d of %d days", n, LN.DAYS))
    ui.fdHint:SetText("Fortunes on " .. LN.FORTUNE_GOAL .. " days earn the Golden Goat. A new one each day at "
        .. GuildOS:BothTimes(LN.SHOW_FROM, true) .. ".")
    for i, p in ipairs(ui.pips) do
        if m.fortunes[i] then p:SetVertexColor(0.90, 0.22, 0.14, 1)
        elseif day == i then p:SetVertexColor(0.98, 0.78, 0.30, 0.9)
        elseif day and i < day then p:SetVertexColor(0.25, 0.22, 0.20, 1)
        else p:SetVertexColor(0.45, 0.42, 0.38, 0.6) end
    end
    if day and drawn then
        local f = LN:FortuneOf(LN.Me(), day)
        ui.fTitle:SetText("Your Fortune for Day " .. day)
        ui.fText:SetText("\"" .. f.text .. "\"")
        ui.fLucky:SetText(string.format("Lucky number %d  \194\183  Lucky color %s  \194\183  Lucky place %s", f.number, f.color, f.place))
        if LN:Blessed() then ui.fBless:SetText(LN.BLESSINGS[(f.number % #LN.BLESSINGS) + 1]) else ui.fBless:SetText("") end
    elseif day then
        ui.fTitle:SetText("Day " .. day .. " of the Year of the Goat")
        ui.fText:SetText("Your fortune for today is still sealed. Draw it when you're ready.")
        ui.fLucky:SetText("")
    else
        ui.fTitle:SetText("Zodiac Fortune")
        ui.fText:SetText("Fortunes are drawn during the festival, Feb 6 to Feb 20.")
        ui.fLucky:SetText("")
    end
    if not (day and drawn) then ui.fBless:SetText("") end
    for _, t in ipairs(ui.fFrame) do t:SetShown(LN:Blessed() and day ~= nil and drawn) end
    local past = {}
    for d = (day or (LN.DAYS + 1)) - 1, 1, -1 do
        if m.fortunes[d] and #past < 4 then
            local f = LN:FortuneOf(LN.Me(), d)
            past[#past + 1] = string.format("|cffd9c08aDay %d:|r %s", d, f.text)
        end
    end
    ui.fPast:SetText(#past > 0 and table.concat(past, "\n") or "None yet.")
end

----------------------------------------------------------------------
-- Opening an envelope
----------------------------------------------------------------------
function Panel:Play(from, quick)
    local ui = self.ui
    if not ui or not ui.queue then return end
    if ui.cur and ui.cur.from == from then return end
    for _, q in ipairs(ui.queue) do if q.from == from then return end end
    ui.queue[#ui.queue + 1] = { from = from, quick = quick }
end

local function ease(x) return 1 - (1 - x) * (1 - x) end

function Panel:_Step(e)
    local ui = self.ui
    local fx = ui.fx
    if not ui.cur then
        local q = table.remove(ui.queue, 1)
        if not q then return end
        local me = string.lower(LN.Me() or "")
        local env = LN:Store().env[q.from] and LN:Store().env[q.from][me]
        if not env then return end
        ui.cur = { from = q.from, e = env, t = 0, speed = q.quick and 1.6 or 1, coins = LN.Coins(q.from, me) }
        fx.env:SetTexture(MEDIA .. "env_" .. (LN.DESIGN_SET[env.d] and env.d or "goat")); fx.env:SetAlpha(0)
        fx.flash:SetAlpha(0); fx.glow:SetAlpha(0)
        for _, f in ipairs({ fx.count, fx.name, fx.note }) do f:SetText(""); f:SetAlpha(0) end
        for _, c in ipairs(fx.coins) do c:Hide() end
        fx:SetAlpha(1); fx:Show()
        pcall(PlaySound, 862)
    end
    local k = ui.cur
    if k.skip and k.t < 0.9 then k.t, k.skip = 0.9, false end
    k.t = k.t + e * k.speed
    local t = k.t
    if t < 0.35 then                                     -- the envelope pops in
        local x = ease(t / 0.35)
        fx.env:SetAlpha(x); fx.env:SetSize(130 + 100 * x, 130 + 100 * x); fx.glow:SetAlpha(0.45 * x)
    elseif t < 0.9 then                                  -- it trembles, the glow pulses
        local x = (t - 0.35) / 0.55
        fx.env:ClearAllPoints(); fx.env:SetPoint("CENTER", fx, "TOPLEFT", 350 + math.sin(t * 45) * 6 * x, -200)
        pcall(fx.env.SetRotation, fx.env, math.sin(t * 38) * 0.08 * x)
        fx.glow:SetAlpha(0.45 + 0.4 * x * (0.6 + 0.4 * math.sin(t * 20)))
        fx.flash:SetAlpha(x * x * 0.9)
    elseif not k.opened then                             -- it bursts open: coins fly, the sender is named
        k.opened = true
        LN:OpenEnvelope(k.from)
        fx.env:ClearAllPoints(); fx.env:SetPoint("CENTER", fx, "TOPLEFT", 350, -200); pcall(fx.env.SetRotation, fx.env, 0)
        fx.name:SetText("From " .. tostring(k.e.fn or k.from))
        fx.note:SetText(k.e.n ~= "" and ("\"" .. k.e.n .. "\"") or "")
        pcall(PlaySound, 888)
        k.cs = {}
        local n = math.min(#fx.coins, 8 + math.floor(k.coins / 6))
        for i = 1, n do
            local c = fx.coins[i]
            local ang = -math.pi / 2 + (math.random() - 0.5) * 2.6
            local v = 180 + math.random() * 220
            local sz = 18 + math.random() * 14
            k.cs[i] = { x = 0, y = 0, vx = math.cos(ang) * v, vy = math.sin(ang) * v, spin = (math.random() - 0.5) * 12, life = 1.0 + math.random() * 0.7 }
            c:SetSize(sz, sz); c:Show()
        end
    else                                                 -- coins fall, the count runs up, the words fade in
        local r = t - 0.9
        fx.flash:SetAlpha(math.max(0, 0.9 - r * 1.8))
        local shown = math.min(k.coins, math.floor(k.coins * math.min(1, r / 0.8)))
        fx.count:SetText("+" .. shown .. " lucky coins"); fx.count:SetAlpha(math.min(1, r / 0.2))
        fx.name:SetAlpha(math.min(1, math.max(0, (r - 0.3) / 0.3))); fx.note:SetAlpha(math.min(1, math.max(0, (r - 0.45) / 0.35)))
        for i, cs in ipairs(k.cs or {}) do
            local c = fx.coins[i]
            cs.x = cs.x + cs.vx * e * k.speed; cs.y = cs.y + cs.vy * e * k.speed; cs.vy = cs.vy + 520 * e * k.speed
            local life = 1 - r / cs.life
            if life <= 0 then c:Hide() else
                c:ClearAllPoints(); c:SetPoint("CENTER", fx, "TOPLEFT", 350 + cs.x, -200 - cs.y)
                pcall(c.SetRotation, c, r * cs.spin); c:SetAlpha(life)
            end
        end
        local hold = k.speed > 1 and 1.7 or 2.8
        if r > hold then fx:SetAlpha(math.max(0, 1 - (r - hold) / 0.35)) end
        if r > hold + 0.35 or (k.skip and r > 0.5) then
            fx:Hide(); ui.cur = nil
            self:Refresh()
        end
    end
end

----------------------------------------------------------------------
-- Lucky Coins
----------------------------------------------------------------------
function Panel:Paint_pot(ui)
    local p = LN:Pot()
    local MAXP = LN.TIERS[#LN.TIERS].at
    ui.potTotal:SetText(string.format("%d coins", p.total))
    ui.potFill:SetWidth(math.max(1, math.floor(1200 * math.min(p.total, MAXP) / MAXP)))
    for i, cd in ipairs(ui.tierCards) do
        local at_ = p.reached[i]
        if at_ then
            cd.status:SetText("|cff73d973Unlocked " .. date("%b %d", at_):gsub(" 0", " ") .. "!|r")
            cd.edge:SetVertexColor(0.45, 0.85, 0.45, 1)
        else
            cd.status:SetText(string.format("%d / %d coins", p.total, LN.TIERS[i].at))
            cd.edge:SetVertexColor(0.98, 0.78, 0.30, 0.5)
        end
    end
    -- raffle
    local mineT = p.senders[(LN.Me() or ""):lower()] or 0
    local dr = LN:Draw()
    local lines = {}
    if dr then
        lines[#lines + 1] = string.format("|cffffd200Winner: %s|r, %s from a pot of %d coins (%d tickets).", dr.wn or dr.w, LN.MoneyText(dr.prize or 0), dr.pot or 0, dr.n or 0)
        lines[#lines + 1] = "Drawn by " .. tostring(dr.by) .. ". An officer mails the gold."
    else
        lines[#lines + 1] = string.format("Your tickets: %d (one per envelope you sent). Tickets in the draw: %d.", mineT, p.tickets)
        lines[#lines + 1] = string.format("Prize if the pot reaches %d: the pot as gold, %s right now.", MAXP, LN.MoneyText(LN:PrizeSilver()))
        lines[#lines + 1] = "Drawn when the lanterns rise: " .. GuildOS:BothTimes(LN.RELEASE_AT) .. "."
        if LN:Released() and not LN:TierReached(#LN.TIERS) then lines[#lines + 1] = "|cffb9ab8eThe pot didn't reach the last tier, so there's no raffle this year.|r" end
    end
    ui.raffle:SetText(table.concat(lines, "\n"))
    ui.drawBtn:SetShown(LN:MayDraw())
    -- Omen runs
    local runs = LN:OmenRuns()
    local ol = {}
    for _, e in ipairs(runs) do
        local Cal = GuildOS.Calendar
        local yes = 0
        if Cal and Cal.GetComposition then local ok, comp = pcall(Cal.GetComposition, Cal, e); if ok then yes = comp.yes end end
        ol[#ol + 1] = string.format("|cffffd200%s|r  \194\183  %d going", GuildOS:BothTimes(e.when), yes)
    end
    local may = LN:MayScheduleOmen()
    if #ol == 0 then
        ol[1] = "None scheduled yet. " .. (may and "Pick a day and a time (server) below." or "Officers and Event Organizers add them; they show on the Calendar.")
    else
        ol[#ol + 1] = "|cffb9ab8eSign up on the Calendar. Loot is free-roll for envelope senders.|r"
    end
    ui.omenList:SetText("The game's Lunar Festival ends Feb 16, so Omen runs are Feb 11 to 16.\n" .. table.concat(ol, "\n"))
    local open = may and LN:Now() < LN.OMEN_UNTIL
    for d, b in pairs(ui.omenDays) do
        b:SetShown(open)
        b.label:SetTextColor(ui.omenDay == d and 1 or 0.85, ui.omenDay == d and 0.82 or 0.85, ui.omenDay == d and 0.3 or 0.82)
    end
    for h, b in pairs(ui.omenHours) do
        b:SetShown(open)
        b.label:SetTextColor(ui.omenHour == h and 1 or 0.85, ui.omenHour == h and 0.82 or 0.85, ui.omenHour == h and 0.3 or 0.82)
    end
    ui.omenGo:SetShown(open); ui.omenGo:SetEnabled(ui.omenDay ~= nil)
    if not open then ui.omenMsg:SetText("") end
end

-- Fireworks over the lantern sky when the Golden Sky tier is reached: bursts that bloom and fade, on a loop.
function Panel:Fireworks(on)
    local ui = self.ui
    local v = ui.views and ui.views.lanterns
    if not v then return end
    if not ui.fw then
        if not on then return end
        local GLOW = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white"
        ui.fw = { bursts = {}, t = 0 }
        for i = 1, 5 do
            local b = { sparks = {} }
            for j = 1, 14 do
                local sp = v:CreateTexture(nil, "OVERLAY", nil, 6); sp:SetTexture(GLOW); sp:SetBlendMode("ADD"); sp:SetSize(10, 10); sp:Hide()
                b.sparks[j] = sp
            end
            b.delay = (i - 1) * 0.7
            ui.fw.bursts[i] = b
        end
        ui.fw.frame = CreateFrame("Frame", nil, v)
        ui.fw.frame:SetScript("OnUpdate", function(_, e)
            local fw = ui.fw
            fw.t = fw.t + e
            for _, b in ipairs(fw.bursts) do
                local bt = fw.t - b.delay
                if bt >= 0 then
                    local cycle = bt % 3.5
                    if cycle < e * 1.5 or not b.cx then
                        b.cx, b.cy = 300 + math.random() * 700, -(30 + math.random() * 90)
                        local hue = math.random(3)
                        b.r, b.g, b.b = hue == 1 and 1 or 1, hue == 2 and 0.85 or (hue == 1 and 0.5 or 0.35), hue == 3 and 0.2 or 0.3
                    end
                    local x = math.min(1, cycle / 1.4)
                    for j, sp in ipairs(b.sparks) do
                        if cycle < 1.6 then
                            local ang = j / #b.sparks * math.pi * 2
                            local rr = 70 * (1 - (1 - x) * (1 - x))
                            sp:ClearAllPoints(); sp:SetPoint("CENTER", v, "TOPLEFT", b.cx + math.cos(ang) * rr, b.cy + math.sin(ang) * rr - 20 * x * x)
                            sp:SetVertexColor(b.r, b.g, b.b); sp:SetAlpha(1 - x); sp:Show()
                        else sp:Hide() end
                    end
                end
            end
        end)
    end
    ui.fw.frame:SetShown(on)
    if not on then for _, b in ipairs(ui.fw.bursts) do for _, sp in ipairs(b.sparks) do sp:Hide() end end end
end
