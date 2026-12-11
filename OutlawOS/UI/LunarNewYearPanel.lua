----------------------------------------------------------------------
-- OutlawOS - the Lunar New Year tab (Feb 6 to Feb 20, 2027)
--
-- A navy and gold header with the Year of the Goat medallion, the four goals and the featured keepsake, then
-- five views: Red Envelopes, Lantern Wishes, Elder Passport, Zodiac Fortune and Lucky Coins
-- (Modules/LunarNewYear.lua), and a footer with the Lucky Coin pot. The screen is drawn at its own size
-- (1300 x 760) and scaled to the tab.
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
    -- A greyed button used to lose its label against the scene; keep it readable.
    local set = b.SetEnabled
    b.SetEnabled = function(self, on)
        set(self, on)
        if not on and self.label then self.label:SetTextColor(0.93, 0.88, 0.72) end
    end
    return b
end
local function bigLabel(b, size)
    if b.label then font(b.label, size or 17, "serifBold") end
    return b
end
-- the gold filigree frame; `tint` gives it a warmer ground ({ top, bottom } colours)
local function box(parent, x, y, w, h, c, tint)
    local f
    if GuildOS.Art and GuildOS.Art.Ornate then
        f = GuildOS.Art.Ornate(parent, c or 26)
        if tint and type(f.bg) == "table" then
            if f.bg.SetGradient and CreateColor then
                pcall(f.bg.SetGradient, f.bg, "VERTICAL", CreateColor(unpack(tint[2])), CreateColor(unpack(tint[1])))
            else f.bg:SetVertexColor(tint[1][1], tint[1][2], tint[1][3], tint[1][4] or 0.95) end
        end
    else
        f = CreateFrame("Frame", nil, parent)
        local b = fill(f, 0.03, 0.06, 0.10, 0.95); b:SetAllPoints()
    end
    f:SetSize(w, h); at(f, parent, x, y)
    return f
end
local WINE = { { 0.16, 0.04, 0.03, 0.95 }, { 0.07, 0.02, 0.02, 0.95 } }
local INK = { 0.24, 0.12, 0.04 }
-- art outside the Lunar folder (the keepsakes, the glow)
local function ext(name) return "Interface\\AddOns\\OutlawOS\\Media\\" .. name end
local function tip(frame, title, body)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self_)
        GameTooltip:SetOwner(self_, "ANCHOR_BOTTOM"); GameTooltip:ClearLines()
        GameTooltip:AddLine(type(title) == "function" and title() or title, 1, 0.82, 0.3)
        local b = type(body) == "function" and body() or body
        if b then GameTooltip:AddLine(b, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function rule(parent, x, y, w)
    local l = fill(parent, 0.98, 0.78, 0.30, 0.5, "ARTWORK"); l:SetSize(w, 1); at(l, parent, x, y)
    return l
end
-- a picture drawn at `w` x `h` showing the middle of art whose true shape is `aspect` (width / height)
local function cover(t, w, h, aspect)
    t:SetSize(w, h)
    local a = w / h
    if a < aspect then local f = a / aspect; t:SetTexCoord(0.5 - f / 2, 0.5 + f / 2, 0, 1)
    else local f = aspect / a; t:SetTexCoord(0, 1, 0.5 - f / 2, 0.5 + f / 2) end
end

local Panel = {}
GuildOS.LunarNewYearPanel = Panel

local STAMPS = { "st_goat", "st_lantern", "st_coin", "st_dragon", "st_goat2" }
local SKY_WAIT, SKY_RISEN, BOOK, SCROLL = 1.49, 3.0, 3.34, 2.13   -- the true shapes of the scene art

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
    local head = box(c, 6, 8, 1064, 146, 22)
    local mf = CreateFrame("Frame", nil, c); mf:SetFrameLevel(head:GetFrameLevel() + 6); mf:SetAllPoints()
    tex(mf, "medal", 168, 168, 2, -2, "OVERLAY")
    ui.title = txt(head, 44, "serifBold", GOLD); at(ui.title, head, 178, 20); ui.title:SetText("Lunar New Year")
    ui.sub = txt(head, 20, "italic", CREAM); ui.sub:SetWidth(500); at(ui.sub, head, 180, 74)
    ui.clock = txt(head, 14, "serif", DIM); ui.clock:SetWidth(500); ui.clock:SetWordWrap(true); at(ui.clock, head, 180, 106)

    -- the four goals
    ui.goals = {}
    local GOALS = {
        { "env", "Envelope", "ks_hongbao", "Red Envelope", "Send a red envelope to a guildmate." },
        { "wish", "Wish", "ks_skylantern", "Sky Lantern", "Write a lantern wish before the lanterns rise on Feb 20." },
        { "elders", "Elders", "ks_passport", "Elder's Passport", "Speak to " .. LN.ELDERS_GOAL .. " Lunar Festival elders in the game." },
        { "fortune", "Fortunes", "ks_goldgoat", "Golden Goat", "Draw your zodiac fortune on " .. LN.FORTUNE_GOAL .. " days." },
    }
    for i, g in ipairs(GOALS) do
        local f = box(head, 684 + (i - 1) * 94, 10, 88, 126, 12)
        f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetTexture(ext(g[3])); f.icon:SetSize(60, 60); f.icon:SetPoint("TOP", 0, -8)
        local nm = txt(f, 15, "serif", CREAM, "CENTER"); nm:SetWidth(86); nm:SetPoint("TOP", 0, -72); nm:SetText(g[2])
        f.val = txt(f, 16, "serifBold", CREAM, "CENTER"); f.val:SetWidth(86); f.val:SetPoint("TOP", 0, -94)
        f.edge = fill(f, 0.45, 0.85, 0.45, 1, "OVERLAY"); f.edge:SetPoint("BOTTOMLEFT", 6, 4); f.edge:SetPoint("BOTTOMRIGHT", -6, 4); f.edge:SetHeight(2)
        tip(f, g[4], g[5])
        ui.goals[g[1]] = f
    end
    -- the featured keepsake: the Firecracker, for all four
    local ks = box(c, 1078, 8, 216, 192, 18)
    local kt = txt(ks, 17, "serifBold", CREAM, "CENTER"); kt:SetWidth(210); kt:SetPoint("TOP", 0, -12); kt:SetText("Featured Keepsake")
    ui.fcIcon = ks:CreateTexture(nil, "ARTWORK"); ui.fcIcon:SetTexture(ext("ks_firecracker")); ui.fcIcon:SetSize(104, 104); ui.fcIcon:SetPoint("TOP", 0, -36)
    ui.fcText = txt(ks, 16, "serif", CREAM, "CENTER"); ui.fcText:SetWidth(206); ui.fcText:SetWordWrap(true); ui.fcText:SetPoint("TOP", 0, -144)
    tip(ks, "Lunar Festival Firecracker", "Finish all four: send an envelope, write a wish, visit " .. LN.ELDERS_GOAL
        .. " elders and draw fortunes on " .. LN.FORTUNE_GOAL .. " days.")

    ------------------------------------------------------------------ the view tabs
    ui.tabs = {}
    local VIEWS = {
        { "envelopes", "Red Envelopes", MEDIA .. "env_goat" }, { "lanterns", "Lantern Wishes", MEDIA .. "lantern" },
        { "passport", "Elder Passport", ext("ks_passport") }, { "fortune", "Zodiac Fortune", MEDIA .. "coin_gold" },
        { "pot", "Lucky Coins", MEDIA .. "coin_small" },
    }
    for i, v in ipairs(VIEWS) do
        local b = CreateFrame("Button", nil, c); b:SetSize(208, 40); at(b, c, 6 + (i - 1) * 214, 162)
        b.bg = fill(b, 0.03, 0.06, 0.10, 0.95); b.bg:SetAllPoints()
        b.on = fill(b, 1, 1, 1, 1, "BACKGROUND", 1); b.on:SetPoint("TOPLEFT", 1, -1); b.on:SetPoint("BOTTOMRIGHT", -1, 1)
        if b.on.SetGradient and CreateColor then pcall(b.on.SetGradient, b.on, "VERTICAL", CreateColor(0.42, 0.05, 0.03, 1), CreateColor(0.72, 0.14, 0.06, 1))
        else b.on:SetVertexColor(0.62, 0.10, 0.05, 1) end
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local l = fill(b, 0.98, 0.78, 0.30, 0.55, "BORDER"); l:SetPoint(e[1]); l:SetPoint(e[2])
            if e[3] then l:SetHeight(1) else l:SetWidth(1) end
        end
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(v[3]); b.icon:SetSize(30, 30); b.icon:SetPoint("LEFT", 14, 0)
        b.label = txt(b, 18, "serif", CREAM); b.label:SetPoint("LEFT", 50, 0); b.label:SetJustifyV("MIDDLE")
        b.label:SetText(v[2])
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.08); hl:SetAllPoints()
        b:SetScript("OnClick", function() ui.view = v[1]; Panel:Refresh() end)
        ui.tabs[v[1]] = b
    end

    ------------------------------------------------------------------ the views
    local area = CreateFrame("Frame", nil, c); area:SetSize(1288, 506); at(area, c, 6, 210)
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
        local L = box(v, 0, 0, 640, 506)
        local t1 = txt(L, 26, "serifBold", CREAM); at(t1, L, 24, 16); t1:SetText("Send a Red Envelope")
        rule(L, 24, 52, 590)
        local l1 = txt(L, 18, "serif", CREAM); at(l1, L, 24, 70); l1:SetText("To:")
        ui.to = UI:CreateInput(L, 548, 30, { max = 48, placeholder = "Enter a player name..." }); at(ui.to, L, 66, 64)
        -- names as you type (a preview's made-up Outlaws while it runs)
        if GuildOS.Festivals and GuildOS.Festivals.AttachNameSuggest then
            GuildOS.Festivals.AttachNameSuggest(ui.to, { source = function()
                if not LN.demo then return nil end
                local l = {}
                for _, n in ipairs(LN.DEMO_NAMES) do l[#l + 1] = { name = n, cls = "MAGE", online = true } end
                return l
            end })
        end
        ui.designBtns = {}
        for i, d in ipairs(LN.DESIGNS) do
            local b = CreateFrame("Button", nil, L); b:SetSize(130, 128); at(b, L, 24 + (i - 1) * 148, 108)
            b.sel = fill(b, 0.98, 0.78, 0.30, 0.95, "BACKGROUND"); b.sel:SetAllPoints()
            local inner = fill(b, 0.05, 0.05, 0.08, 1, "BACKGROUND", 1); inner:SetPoint("TOPLEFT", 3, -3); inner:SetPoint("BOTTOMRIGHT", -3, 3)
            local im = b:CreateTexture(nil, "ARTWORK"); im:SetTexture(MEDIA .. "env_" .. d); im:SetSize(96, 96); im:SetPoint("TOP", 0, -4)
            local nm = txt(b, 14, "serif", CREAM, "CENTER"); nm:SetWidth(126); nm:SetPoint("BOTTOM", 0, 6); nm:SetText(LN.DESIGN_NAME[d])
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.12); hl:SetAllPoints()
            b:SetScript("OnClick", function() ui.design = d; Panel:Refresh() end)
            ui.designBtns[d] = b
        end
        local l3 = txt(L, 17, "serif", CREAM); at(l3, L, 24, 250); l3:SetText("Message (optional, up to " .. LN.NOTE_MAX .. " characters):")
        ui.note = UI:CreateInput(L, 590, 30, { max = LN.NOTE_MAX, placeholder = "Add a friendly message..." }); at(ui.note, L, 24, 274)
        ui.send = primary(UI:CreateButton(L, "Send Envelope", 240, 38), 19); at(ui.send, L, 200, 322)
        ui.sendMsg = txt(L, 16, "italic", DIM, "CENTER"); ui.sendMsg:SetWidth(590); ui.sendMsg:SetWordWrap(true); at(ui.sendMsg, L, 24, 372)
        ui.sentCount = txt(L, 15, "serif", DIM, "CENTER"); ui.sentCount:SetWidth(590); at(ui.sentCount, L, 24, 414)
        ui.sentList = txt(L, 14, "serif", DIM, "CENTER"); ui.sentList:SetWidth(590); ui.sentList:SetWordWrap(true); at(ui.sentList, L, 24, 440)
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

        local R = box(v, 648, 0, 640, 506)
        local t2 = txt(R, 26, "serifBold", CREAM); at(t2, R, 24, 16); t2:SetText("Your Envelopes")
        rule(R, 24, 52, 300)
        ui.openAll = primary(UI:CreateButton(R, "Open All", 140, 34), 16); at(ui.openAll, R, 476, 12)
        ui.openAll:SetScript("OnClick", function()
            for _, e in ipairs(LN:Inbox()) do if not e.opened then Panel:Play(e.from, true) end end
        end)
        ui.inboxCount = txt(R, 15, "italic", DIM); ui.inboxCount:SetWidth(590); at(ui.inboxCount, R, 26, 60)
        local sf, child = UI:CreateScrollFrame(R)
        sf:SetSize(612, 404); at(sf, R, 14, 88)
        child:SetSize(596, 10)
        ui.inSF, ui.inChild, ui.inRows = sf, child, {}
        ui.inEmpty = txt(R, 18, "italic", CREAM, "CENTER"); ui.inEmpty:SetWidth(560); ui.inEmpty:SetWordWrap(true); at(ui.inEmpty, R, 40, 200)

        -- The opening: the envelope pops up over the list and trembles, bursts open in a gold flash, and lucky
        -- coins spill out while the count runs up to its total; then the sender and the note. Open All plays
        -- them one after another, a little quicker. A click skips to the reveal, a second closes it.
        local fx = CreateFrame("Frame", nil, R); fx:SetFrameLevel(R:GetFrameLevel() + 20)
        fx:SetPoint("TOPLEFT", R, "TOPLEFT", 4, -4); fx:SetSize(632, 498); fx:EnableMouse(true); fx:Hide()
        fx.CX, fx.CY = 316, 190
        fx.dim = fill(fx, 0.04, 0.01, 0.01, 0.9, "BACKGROUND"); fx.dim:SetAllPoints()
        local GLOW = ext("Veil\\glow_white")
        fx.glow = fx:CreateTexture(nil, "ARTWORK", nil, 1); fx.glow:SetTexture(GLOW); fx.glow:SetBlendMode("ADD")
        fx.glow:SetVertexColor(1, 0.45, 0.15); fx.glow:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); fx.glow:SetSize(420, 420)
        fx.env = fx:CreateTexture(nil, "ARTWORK", nil, 3); fx.env:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); fx.env:SetSize(230, 230)
        fx.flash = fx:CreateTexture(nil, "OVERLAY", nil, 4); fx.flash:SetTexture(GLOW); fx.flash:SetBlendMode("ADD")
        fx.flash:SetVertexColor(1, 0.85, 0.45); fx.flash:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); fx.flash:SetSize(540, 540)
        fx.count = txt(fx, 34, "serifBold", GOLD, "CENTER"); fx.count:SetWidth(600); at(fx.count, fx, 16, 320)
        fx.name = txt(fx, 24, "serifBold", CREAM, "CENTER"); fx.name:SetWidth(600); at(fx.name, fx, 16, 368)
        fx.note = txt(fx, 19, "italic", CREAM, "CENTER"); fx.note:SetWidth(560); fx.note:SetWordWrap(true); at(fx.note, fx, 36, 404)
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
        local B = box(v, 0, 0, 1288, 506)
        ui.lnBox = B
        -- before Feb 20: the waiting sky between the wish and the guild's lanterns
        ui.skyWait = B:CreateTexture(nil, "BACKGROUND", nil, 2); ui.skyWait:SetTexture(MEDIA .. "sky_wait")
        cover(ui.skyWait, 640, 494, SKY_WAIT); at(ui.skyWait, B, 304, 6)
        ui.skyFadeL = fill(B, 0.02, 0.05, 0.09, 1, "BACKGROUND", 3); ui.skyFadeL:SetSize(110, 494); at(ui.skyFadeL, B, 304, 6)
        if ui.skyFadeL.SetGradient and CreateColor then pcall(ui.skyFadeL.SetGradient, ui.skyFadeL, "HORIZONTAL", CreateColor(0.02, 0.05, 0.09, 1), CreateColor(0.02, 0.05, 0.09, 0)) end
        -- after: the risen sky, almost all of it
        ui.skyRisen = B:CreateTexture(nil, "BACKGROUND", nil, 2); ui.skyRisen:SetTexture(MEDIA .. "sky_risen")
        cover(ui.skyRisen, 926, 418, SKY_RISEN); at(ui.skyRisen, B, 8, 82)

        ui.lnTitle = txt(B, 30, "serifBold", GOLD); ui.lnTitle:SetWidth(350); at(ui.lnTitle, B, 24, 18)
        ui.lnDesc = txt(B, 17, "italic", CREAM); ui.lnDesc:SetWidth(344); ui.lnDesc:SetWordWrap(true); at(ui.lnDesc, B, 24, 62)
        ui.wish = UI:CreateInput(B, 340, 32, { max = LN.WISH_MAX, placeholder = "May this year bring..." }); at(ui.wish, B, 24, 150)
        ui.wishSave = primary(UI:CreateButton(B, "Light Lantern", 340, 38), 19); at(ui.wishSave, B, 24, 194)
        ui.wishCount = txt(B, 20, "italic", GOLD); ui.wishCount:SetWidth(344); ui.wishCount:SetWordWrap(true); at(ui.wishCount, B, 24, 248)
        ui.wishMsg = txt(B, 15, "italic", DIM); ui.wishMsg:SetWidth(344); ui.wishMsg:SetWordWrap(true); at(ui.wishMsg, B, 24, 300)
        ui.myWish = txt(B, 16, "italic", CREAM); ui.myWish:SetWidth(344); ui.myWish:SetWordWrap(true); at(ui.myWish, B, 24, 350)
        ui.wishSave:SetScript("OnClick", function()
            local ok, why = LN:SetWish(ui.wish:GetText() or "")
            if ok then ui.wishMsg:SetText("|cff73d973Your lantern is lit. It rises with all the others on Feb 20.|r"); ui.wish:SetText(""); ui.wish:ClearFocus()
            else ui.wishMsg:SetText("|cffff6650" .. tostring(why) .. "|r") end
            Panel:Refresh()
        end)
        -- after: the big title over the sky, and the player's own wish under it
        ui.riseTitle = txt(B, 36, "serifBold", GOLD, "CENTER"); ui.riseTitle:SetWidth(926); at(ui.riseTitle, B, 8, 18)
        ui.riseDesc = txt(B, 16, "italic", CREAM, "CENTER"); ui.riseDesc:SetWidth(926); at(ui.riseDesc, B, 8, 58)

        -- the guild's lanterns, right
        local div = fill(B, 0.98, 0.78, 0.30, 0.45, "ARTWORK"); div:SetSize(1, 486); at(div, B, 946, 10)
        ui.listTitle = txt(B, 22, "serifBold", CREAM); ui.listTitle:SetWidth(320); at(ui.listTitle, B, 962, 18)
        rule(B, 962, 50, 310)
        local sf, child = UI:CreateScrollFrame(B)
        sf:SetSize(318, 434); at(sf, B, 958, 62)
        child:SetSize(302, 10)
        ui.skySF, ui.skyChild, ui.skyCards = sf, child, {}
        ui.listEmpty = txt(B, 16, "italic", DIM); ui.listEmpty:SetWidth(300); ui.listEmpty:SetWordWrap(true); at(ui.listEmpty, B, 964, 70)
    end

    -- Elder Passport --------------------------------------------------
    do
        local v = view("passport")
        local B = box(v, 0, 0, 1288, 506, 26, WINE)
        tex(B, "pp_cover", 230, 230, 6, 26)
        ui.book = B:CreateTexture(nil, "ARTWORK"); ui.book:SetTexture(MEDIA .. "book"); ui.book:SetSize(940, 282); at(ui.book, B, 190, 16)
        local bx, by = 190, 16          -- the pages, measured on the book art
        local t = txt(B, 28, "serifBold", INK); at(t, B, bx + 78, by + 28); t:SetShadowColor(0, 0, 0, 0); t:SetText("Elder Passport")
        local d = txt(B, 16, "italic", INK); d:SetWidth(360); d:SetWordWrap(true); at(d, B, bx + 78, by + 70); d:SetShadowColor(0, 0, 0, 0)
        d:SetText("Speak to the Lunar Festival elders in the game; your passport stamps itself. " .. LN.ELDERS_GOAL
            .. " elders earn the Elder's Passport, " .. LN.ELDERS_JADE .. " the Jade Elder Seal.")
        ui.ppText = txt(B, 16, "serifBold", INK); ui.ppText:SetWidth(360); ui.ppText:SetWordWrap(true); at(ui.ppText, B, bx + 78, by + 168); ui.ppText:SetShadowColor(0, 0, 0, 0)
        ui.ppTrack = fill(B, 0.35, 0.22, 0.10, 0.35, "ARTWORK"); ui.ppTrack:SetSize(340, 10); at(ui.ppTrack, B, bx + 80, by + 226)
        ui.ppFill = fill(B, 0.72, 0.12, 0.06, 1, "ARTWORK", 1); ui.ppFill:SetHeight(10); at(ui.ppFill, B, bx + 80, by + 226)
        ui.ppMark = fill(B, 0.15, 0.08, 0.02, 1, "ARTWORK", 2); ui.ppMark:SetSize(2, 18)
        at(ui.ppMark, B, bx + 80 + math.floor(340 * LN.ELDERS_GOAL / LN.ELDERS_JADE), by + 222)
        ui.stamps = {}
        for i = 1, LN.ELDERS_JADE do
            local col, row = (i - 1) % 5, math.floor((i - 1) / 5)
            local x, y = bx + 512 + col * 76, by + 26 + row * 58
            local s = CreateFrame("Frame", nil, B); s:SetSize(54, 54); at(s, B, x, y)
            s.tex = s:CreateTexture(nil, "ARTWORK"); s.tex:SetAllPoints()
            s.num = txt(s, 16, "serifBold", { 0.45, 0.33, 0.18 }, "CENTER"); s.num:SetWidth(54); s.num:SetPoint("CENTER", 0, 8); s.num:SetShadowColor(0, 0, 0, 0)
            s:EnableMouse(true)
            s:SetScript("OnEnter", function(self_)
                if not self_.elder then return end
                GameTooltip:SetOwner(self_, "ANCHOR_TOP"); GameTooltip:ClearLines()
                GameTooltip:AddLine(self_.elder, 1, 0.82, 0.3)
                if self_.when then GameTooltip:AddLine("Stamped " .. self_.when, 1, 1, 1) end
                GameTooltip:Show()
            end)
            s:SetScript("OnLeave", function() GameTooltip:Hide() end)
            ui.stamps[i] = s
        end
        ui.jade = tex(B, "jade", 128, 128, 1144, 78)
        ui.jadeText = txt(B, 15, "serif", CREAM, "CENTER"); ui.jadeText:SetWidth(140); ui.jadeText:SetWordWrap(true); at(ui.jadeText, B, 1138, 212)
        local jf = CreateFrame("Frame", nil, B); jf:SetSize(128, 128); at(jf, B, 1144, 78)
        tip(jf, "Jade Elder Seal", "Speak to " .. LN.ELDERS_JADE .. " Lunar Festival elders during Lunar New Year.")
        local lt = txt(B, 20, "serifBold", GOLD); at(lt, B, 28, 318); lt:SetText("Elders Visited")
        rule(B, 28, 346, 1230)
        ui.ppMore = txt(B, 16, "serif", CREAM); ui.ppMore:SetWidth(1230); ui.ppMore:SetWordWrap(true); ui.ppMore:SetSpacing(4); at(ui.ppMore, B, 28, 360)
    end

    -- Zodiac Fortune --------------------------------------------------
    do
        local v = view("fortune")
        local B = box(v, 0, 0, 1288, 506, 26, WINE)
        tex(B, "sticks", 160, 160, 74, 14)
        ui.draw = primary(UI:CreateButton(B, "Draw Today's Fortune", 250, 42), 18); at(ui.draw, B, 30, 184)
        ui.draw:SetScript("OnClick", function() LN:DrawFortune(); Panel:Refresh() end)
        -- once today's is drawn: when the next one comes, in place of the button
        ui.drawNext = txt(B, 17, "serifBold", GOLD, "CENTER"); ui.drawNext:SetWidth(290); ui.drawNext:SetWordWrap(true); at(ui.drawNext, B, 10, 190)
        ui.fdText = txt(B, 16, "serif", CREAM, "CENTER"); ui.fdText:SetWidth(290); at(ui.fdText, B, 10, 244)
        ui.fdHint = txt(B, 15, "italic", CREAM, "CENTER"); ui.fdHint:SetWidth(270); ui.fdHint:SetWordWrap(true); at(ui.fdHint, B, 20, 274)

        local SX, SY, SW, SH = 300, 14, 690, 324
        ui.fFrame = {}
        for _, e in ipairs({ { SX - 4, SY - 4, SW + 8, 3 }, { SX - 4, SY + SH + 1, SW + 8, 3 }, { SX - 4, SY - 4, 3, SH + 8 }, { SX + SW + 1, SY - 4, 3, SH + 8 } }) do
            local t = fill(B, 0.98, 0.82, 0.35, 0.9, "BORDER"); t:SetSize(e[3], e[4]); at(t, B, e[1], e[2])
            ui.fFrame[#ui.fFrame + 1] = t
        end
        ui.scroll = B:CreateTexture(nil, "ARTWORK"); ui.scroll:SetTexture(MEDIA .. "scroll"); ui.scroll:SetSize(SW, SH); at(ui.scroll, B, SX, SY)
        local TX, TW = SX + 40, 416     -- the clear part of the scroll, left of its goat
        ui.fTitle = txt(B, 26, "serifBold", INK, "CENTER"); ui.fTitle:SetWidth(TW); at(ui.fTitle, B, TX, SY + 36); ui.fTitle:SetShadowColor(0, 0, 0, 0)
        rule(B, TX + 40, SY + 74, TW - 80):SetVertexColor(0.45, 0.30, 0.12, 0.6)
        ui.fText = txt(B, 21, "italic", INK, "CENTER"); ui.fText:SetWidth(TW - 10); ui.fText:SetWordWrap(true); at(ui.fText, B, TX + 5, SY + 90); ui.fText:SetShadowColor(0, 0, 0, 0)
        ui.fLucky = txt(B, 15, "serif", INK, "CENTER"); ui.fLucky:SetWidth(TW); ui.fLucky:SetWordWrap(true); at(ui.fLucky, B, TX, SY + 232); ui.fLucky:SetShadowColor(0, 0, 0, 0)
        -- Blessed fortunes (the pot's second tier): a gold frame and a blessing line
        ui.fBless = txt(B, 15, "italic", { 0.55, 0.30, 0.02 }, "CENTER"); ui.fBless:SetWidth(TW); ui.fBless:SetWordWrap(true); at(ui.fBless, B, TX, SY + 272); ui.fBless:SetShadowColor(0, 0, 0, 0)
        local pt = txt(B, 18, "serifBold", GOLD); at(pt, B, SX, 354); pt:SetText("Earlier Fortunes")
        rule(B, SX, 380, SW)
        ui.fPast = txt(B, 15, "serif", CREAM); ui.fPast:SetWidth(SW); ui.fPast:SetWordWrap(true); ui.fPast:SetSpacing(5); at(ui.fPast, B, SX, 392)

        -- the calendar, right
        local ct = txt(B, 19, "serifBold", GOLD, "CENTER"); ct:SetWidth(270); at(ct, B, 1006, 18); ct:SetText(LN.DAYS .. " Day Fortune Calendar")
        ui.pips = {}
        for i = 1, LN.DAYS do
            local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
            local f = CreateFrame("Frame", nil, B); f:SetSize(58, 58); at(f, B, 1018 + col * 64, 56 + row * 72)
            f.ring = f:CreateTexture(nil, "BACKGROUND"); f.ring:SetTexture(ext("Veil\\glow_white")); f.ring:SetBlendMode("ADD")
            f.ring:SetVertexColor(1, 0.75, 0.25); f.ring:SetPoint("CENTER"); f.ring:SetSize(92, 92)
            f.coin = f:CreateTexture(nil, "ARTWORK"); f.coin:SetAllPoints()
            f.day = txt(f, 12, "serifBold", CREAM, "CENTER"); f.day:SetWidth(58); f.day:SetPoint("BOTTOM", 0, -12)
            f:EnableMouse(true)
            f:SetScript("OnEnter", function(self_)
                GameTooltip:SetOwner(self_, "ANCHOR_TOP"); GameTooltip:ClearLines()
                GameTooltip:AddLine("Day " .. i .. ", " .. date("!%b %d", LN.SHOW_FROM + (i - 1) * 86400 + 43200):gsub(" 0", " "), 1, 0.82, 0.3)
                local f_ = LN:Mine().fortunes[i] and LN:FortuneOf(LN.Me(), i)
                if f_ then GameTooltip:AddLine(f_.text, 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            f:SetScript("OnLeave", function() GameTooltip:Hide() end)
            ui.pips[i] = f
        end
        ui.calHint = txt(B, 14, "italic", DIM, "CENTER"); ui.calHint:SetWidth(270); ui.calHint:SetWordWrap(true); at(ui.calHint, B, 1006, 356)
        ui.calHint:SetText("Gold: a fortune drawn. The glow is today.")
    end

    -- Lucky Coins: the guild pot, its three tiers, the sender raffle and the Omen runs ------------
    do
        local v = box(view("pot"), 0, 0, 1288, 506)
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
            local cd = CreateFrame("Frame", nil, v); cd:SetSize(392, 166); at(cd, v, x, 124)
            cd.bg = fill(cd, 0.20, 0.04, 0.02, 0.6); cd.bg:SetAllPoints()
            cd.edge = fill(cd, 0.98, 0.78, 0.30, 0.5, "BORDER"); cd.edge:SetPoint("TOPLEFT"); cd.edge:SetPoint("TOPRIGHT"); cd.edge:SetHeight(3)
            cd.title = txt(cd, 19, "serifBold", GOLD); cd.title:SetWidth(370); at(cd.title, cd, 12, 10)
            cd.title:SetText(string.format("%s coins  \194\183  %s", tostring(tr.at):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""), tr.name))
            cd.body = txt(cd, 14, "serif", CREAM); cd.body:SetWidth(368); cd.body:SetWordWrap(true); cd.body:SetSpacing(4); at(cd.body, cd, 12, 40)
            cd.body:SetText("- " .. table.concat(tr.rewards, "\n- "))
            cd.status = txt(cd, 15, "serifBold", DIM); cd.status:SetWidth(370); at(cd.status, cd, 12, 140)
            ui.tierCards[i] = cd
        end
        -- the sender raffle
        local rb = CreateFrame("Frame", nil, v); rb:SetSize(596, 196); at(rb, v, 32, 300)
        local rbg = fill(rb, 0, 0, 0, 0.3); rbg:SetAllPoints()
        local rt = txt(rb, 20, "serifBold", GOLD); at(rt, rb, 12, 10); rt:SetText("Sender Raffle")
        ui.raffle = txt(rb, 15, "serif", CREAM); ui.raffle:SetWidth(570); ui.raffle:SetWordWrap(true); ui.raffle:SetSpacing(4); at(ui.raffle, rb, 12, 42)
        ui.drawBtn = primary(UI:CreateButton(rb, "Draw the Winner", 180, 30), 15); ui.drawBtn:SetPoint("BOTTOMRIGHT", -12, 12)
        ui.drawBtn:SetScript("OnClick", function() LN:RunDraw(); Panel:Refresh() end)
        -- Omen runs
        local ob = CreateFrame("Frame", nil, v); ob:SetSize(596, 196); at(ob, v, 660, 300)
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

    ------------------------------------------------------------------ footer
    local fb = fill(c, 0.02, 0.04, 0.07, 0.95, "BACKGROUND"); fb:SetSize(W_ - 12, 36); at(fb, c, 6, 720)
    rule(c, 6, 720, W_ - 12)
    tex(c, "coin_gold", 30, 30, 14, 723)
    ui.foot = txt(c, 17, "serif", CREAM); ui.foot:SetWidth(560); at(ui.foot, c, 52, 729)
    local bl = txt(c, 15, "serif", DIM, "RIGHT"); bl:SetWidth(150); at(bl, c, 452, 730); bl:SetText("Lucky Coin Pot")
    ui.barWell = fill(c, 0, 0, 0, 0.6, "ARTWORK"); ui.barWell:SetSize(300, 16); at(ui.barWell, c, 612, 730)
    ui.barFill = fill(c, 0.95, 0.72, 0.22, 1, "ARTWORK", 1); ui.barFill:SetHeight(16); at(ui.barFill, c, 612, 730)
    local MAXP = LN.TIERS[#LN.TIERS].at
    for _, tr in ipairs(LN.TIERS) do
        local mk = fill(c, 1, 0.95, 0.8, 0.9, "ARTWORK", 2); mk:SetSize(2, 22); at(mk, c, 612 + math.floor(300 * tr.at / MAXP) - 1, 727)
    end
    -- the Guild Master's preview
    ui.pv = {}
    local PV = { { "start", "Day 1" }, { "mid", "Day 9" }, { "release", "Lanterns Rise" } }
    for i, p in ipairs(PV) do
        local b = bigLabel(UI:CreateButton(c, p[2], 112, 26), 14); at(b, c, 930 + (i - 1) * 120, 725)
        b:SetScript("OnClick", function() LN:Preview(p[1]) end)
        tip(b, "Preview: " .. p[2], "Only you see this. Nothing is sent to the guild.")
        ui.pv[i] = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(352, 26); at(ui.pvBar, c, 930, 725)
    local pvb = fill(ui.pvBar, 0.75, 0.08, 0.06, 0.95); pvb:SetAllPoints()
    ui.pvBar.lbl = txt(ui.pvBar, 14, "serifBold", CREAM, "CENTER"); ui.pvBar.lbl:SetWidth(352); at(ui.pvBar.lbl, ui.pvBar, 0, 5)
    ui.pvBar.lbl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() LN:Preview("off") end)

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
    btn.on:SetShown(on)
    local col = on and { 1, 0.86, 0.45 } or CREAM
    btn.label:SetTextColor(col[1], col[2], col[3])
end

function Panel:Refresh()
    local ui = self.ui
    if not ui or not ui.c then return end
    local now = LN:Now()
    local preview = LN.demo ~= nil
    local mayPv = LN:MayPreview()
    for _, b in ipairs(ui.pv) do b:SetShown(mayPv and not preview) end
    ui.pvBar:SetShown(preview)

    -- header: every time on the server's clock, and the player's own beside it
    local function when(ts) return GuildOS:BothTimes(ts) end
    local day = LN:Day()
    ui.sub:SetText(day and string.format("Feb 6 to Feb 20, 2027. Year of the Goat. Day %d of %d.", day, LN.DAYS)
        or "Feb 6 to Feb 20, 2027. The Year of the Goat.")
    if now < LN.SHOW_FROM then ui.clock:SetText("Starts in " .. countdown(LN.SHOW_FROM - now) .. ": " .. when(LN.SHOW_FROM) .. ".")
    elseif now < LN.RELEASE_AT then ui.clock:SetText("Lanterns rise in " .. countdown(LN.RELEASE_AT - now) .. ": " .. when(LN.RELEASE_AT) .. ".")
    elseif now < LN.SHOW_UNTIL then ui.clock:SetText("The lanterns have risen! The festival ends " .. when(LN.SHOW_UNTIL) .. ".")
    else ui.clock:SetText("The festival is over. Your keepsakes stay in your Collection.") end

    -- goals
    local g = LN:Goals()
    local function goal(id, done, text)
        local x = ui.goals[id]
        x.val:SetText(text)
        x.val:SetTextColor(done and GREEN[1] or CREAM[1], done and GREEN[2] or CREAM[2], done and GREEN[3] or CREAM[3])
        x.edge:SetShown(done)
    end
    goal("env", g.env ~= nil, g.env and "Sent" or "0/1")
    goal("wish", g.wish ~= nil, g.wish and "Written" or "0/1")
    goal("elders", g.e8 ~= nil, string.format("%d/%d", math.min(g.el, LN.ELDERS_GOAL), LN.ELDERS_GOAL))
    goal("fortune", g.f7 ~= nil, string.format("%d/%d", math.min(g.fd, LN.FORTUNE_GOAL), LN.FORTUNE_GOAL))
    ui.fcIcon:SetAlpha(g.all and 1 or 0.85)
    ui.fcText:SetText(g.all and "Firecracker |cff73d973earned!|r" or "Lunar Festival Firecracker")

    -- footer: the Lucky Coin pot
    local pot = LN:Pot()
    local ni, nt = LN:NextTier()
    local MAXP = LN.TIERS[#LN.TIERS].at
    ui.foot:SetText(nt and string.format("Lucky Coin pot: %d coins. Next: %s at %d.", pot.total, nt.name, nt.at)
        or string.format("Lucky Coin pot: %d coins. Every tier unlocked!", pot.total))
    ui.barFill:SetWidth(math.max(1, math.floor(300 * math.min(pot.total, MAXP) / MAXP)))
    ui.barFill:SetShown(pot.total > 0)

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
            r = CreateFrame("Frame", nil, ui.inChild); r:SetSize(596, ROW - 8)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            local bg = fill(r, 0.0, 0.0, 0.0, 0.4); bg:SetAllPoints()
            local e1 = fill(r, 0.98, 0.78, 0.30, 0.3, "BORDER"); e1:SetPoint("BOTTOMLEFT"); e1:SetPoint("BOTTOMRIGHT"); e1:SetHeight(1)
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(76, 76); r.icon:SetPoint("LEFT", 4, 0)
            r.from = txt(r, 18, "serifBold", CREAM); r.from:SetPoint("TOPLEFT", 90, -12); r.from:SetWidth(330)
            r.body = txt(r, 16, "italic", CREAM); r.body:SetPoint("TOPLEFT", 90, -40); r.body:SetWidth(370); r.body:SetWordWrap(true)
            r.coins = txt(r, 15, "serif", GOLD, "RIGHT"); r.coins:SetPoint("TOPRIGHT", -12, -14); r.coins:SetWidth(150)
            r.open = primary(UI:CreateButton(r, "Open", 104, 32), 16); r.open:SetPoint("RIGHT", -12, -8)
            ui.inRows[i] = r
        end
        r.icon:SetTexture(MEDIA .. "env_" .. (LN.DESIGN_SET[e.d] and e.d or "goat"))
        r.from:SetText("From |cff" .. classHex(e.cls) .. tostring(e.name) .. "|r")
        if e.opened then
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
    local open = LN:Running() and not released
    local golden = LN:GoldenSky()
    -- before: the wish on the left and the waiting sky; after: the risen sky
    ui.skyWait:SetShown(not released); ui.skyFadeL:SetShown(not released)
    ui.skyRisen:SetShown(released)
    for _, f in ipairs({ ui.lnTitle, ui.lnDesc, ui.wishCount, ui.wishMsg, ui.myWish }) do f:SetShown(not released) end
    ui.riseTitle:SetShown(released); ui.riseDesc:SetShown(released)
    ui.wish:SetShown(open); ui.wishSave:SetShown(open)
    if released then
        if golden then ui.skyRisen:SetVertexColor(1, 1, 1) else ui.skyRisen:SetVertexColor(0.85, 0.80, 0.78) end
        ui.riseTitle:SetText(golden and "The Golden Lanterns Have Risen" or "The Lanterns Have Risen")
        ui.riseDesc:SetText(string.format("%d lantern%s rose over the guild on Feb 20.", #lanterns, #lanterns == 1 and "" or "s")
            .. (mine and ("  Yours: \"" .. mine.w .. "\"") or ""))
        ui.listTitle:SetText(string.format("Wishes of the Outlaws (%d)", #lanterns))
        Panel:Fireworks(golden)
    else
        Panel:Fireworks(false)
        ui.lnTitle:SetText("Lantern Wishes")
        ui.lnDesc:SetText("Write one wish for the year. Every lantern rises together on Feb 20, and the guild reads them all then.")
        ui.wishSave.label:SetText(mine and "Change Wish" or "Light Lantern")
        ui.wishCount:SetText(open and ("Lanterns rise in " .. countdown(LN.RELEASE_AT - now)) or "")
        ui.myWish:SetText(mine and ("Your lantern: \"" .. mine.w .. "\"\n|cffb9ab8eYou can change it until Feb 20.|r") or "")
        ui.listTitle:SetText(string.format("Guild Lanterns (%d)", #lanterns))
    end
    ui.listEmpty:SetText(#lanterns == 0 and (released and "No lanterns rose this year." or "No lanterns lit yet. Be the first!") or "")
    -- the list: names while they wait, names and wishes once they rise
    local ROW = released and 70 or 44
    for i, l in ipairs(lanterns) do
        local cd = ui.skyCards[i]
        if not cd then
            cd = CreateFrame("Frame", nil, ui.skyChild); cd:SetSize(300, 40)
            cd.icon = cd:CreateTexture(nil, "ARTWORK"); cd.icon:SetTexture(MEDIA .. "lantern"); cd.icon:SetSize(36, 36); cd.icon:SetPoint("TOPLEFT", 0, -2)
            cd.name = txt(cd, 16, "serifBold", CREAM); cd.name:SetPoint("TOPLEFT", 42, -4); cd.name:SetWidth(256)
            cd.wish = txt(cd, 15, "italic", CREAM); cd.wish:SetPoint("TOPLEFT", 42, -24); cd.wish:SetWidth(256); cd.wish:SetWordWrap(true)
            ui.skyCards[i] = cd
        end
        cd:ClearAllPoints(); cd:SetPoint("TOPLEFT", 0, -(i - 1) * ROW); cd:SetHeight(ROW - 4)
        -- the Golden Sky (the pot's second tier): gold lanterns
        if released and golden then cd.icon:SetVertexColor(1, 0.85, 0.35) else cd.icon:SetVertexColor(1, 1, 1) end
        cd.icon:SetDesaturated(false)
        cd.name:SetText("|cff" .. classHex(l.c) .. tostring(l.n) .. "|r")
        cd.wish:SetText(released and ("\"" .. tostring(l.w) .. "\"") or "|cffb9ab8eLit, waiting for Feb 20|r")
        cd:Show()
    end
    for i = #lanterns + 1, #ui.skyCards do ui.skyCards[i]:Hide() end
    ui.skyChild:SetHeight(math.max(10, #lanterns * ROW))
end

function Panel:Paint_passport(ui)
    local list = LN:ElderList()
    local n = #list
    ui.ppFill:SetWidth(math.max(1, math.floor(340 * math.min(n, LN.ELDERS_JADE) / LN.ELDERS_JADE)))
    ui.ppFill:SetShown(n > 0)
    local msg = string.format("%d of %d elders visited.", n, LN.ELDERS_JADE)
    if n >= LN.ELDERS_JADE then msg = msg .. "\n|cff1f6b1fElder's Passport and Jade Elder Seal earned!|r"
    elseif n >= LN.ELDERS_GOAL then msg = msg .. string.format("\n|cff1f6b1fElder's Passport earned!|r %d more for the Jade Elder Seal.", LN.ELDERS_JADE - n)
    else msg = msg .. string.format("\n%d more for the Elder's Passport.", LN.ELDERS_GOAL - n) end
    ui.ppText:SetText(msg)
    for i, s in ipairs(ui.stamps) do
        local e = list[i]
        if e then
            s.tex:SetTexture(MEDIA .. STAMPS[(i - 1) % #STAMPS + 1]); s.num:SetText("")
            s.elder = e.name
            s.when = e.at and (date("%b %d", e.at):gsub(" 0", " ")) or nil
        else
            s.tex:SetTexture(MEDIA .. "st_empty"); s.num:SetText(tostring(i)); s.elder, s.when = nil, nil
        end
        s.tex:SetAlpha(e and 1 or 0.55)
    end
    local jade = n >= LN.ELDERS_JADE
    ui.jade:SetDesaturated(not jade); ui.jade:SetAlpha(jade and 1 or 0.6)
    ui.jadeText:SetText(jade and "Jade Elder Seal |cff73d973earned!|r" or ("Jade Elder Seal\n" .. n .. "/" .. LN.ELDERS_JADE))
    if n == 0 then
        ui.ppMore:SetText("|cffb9ab8eNone yet. Find the elders in the capitals, the old towns and the dungeons; talk to one and it's stamped here.|r")
    else
        local names = {}
        for _, e in ipairs(list) do names[#names + 1] = e.name end
        ui.ppMore:SetText(table.concat(names, ", ") .. ".")
    end
end

function Panel:Paint_fortune(ui)
    local day = LN:Day()
    local m = LN:Mine()
    local drawn = LN:TodayDrawn()
    ui.draw:SetShown(day ~= nil and not drawn)
    local nextAt = day and (LN.SHOW_FROM + day * 86400)
    if drawn and day and day < LN.DAYS then
        ui.drawNext:SetText("Next fortune in\n" .. countdown(nextAt - LN:Now()))
    elseif drawn then
        ui.drawNext:SetText("That was the last fortune of the year.")
    else ui.drawNext:SetText("") end
    local n = LN:FortuneDays()
    ui.fdText:SetText(string.format("Fortunes drawn on %d of %d days", n, LN.DAYS))
    ui.fdHint:SetText("Fortunes on " .. LN.FORTUNE_GOAL .. " days earn the Golden Goat. A new one each day at "
        .. GuildOS:BothTimes(LN.SHOW_FROM, true) .. ".")
    for i, p in ipairs(ui.pips) do
        local got = m.fortunes[i] ~= nil
        p.coin:SetTexture(MEDIA .. (got and "coin_gold" or "coin_dark"))
        p.coin:SetAlpha((got or (day and i <= day)) and 1 or 0.55)
        p.ring:SetShown(day == i)
        p.day:SetText(tostring(i))
        p.day:SetTextColor(got and 1 or 0.6, got and 0.85 or 0.55, got and 0.45 or 0.5)
    end
    if day and drawn then
        local f = LN:FortuneOf(LN.Me(), day)
        ui.fTitle:SetText("Your Fortune for Day " .. day)
        ui.fText:SetText(f.text)
        ui.fLucky:SetText(string.format("Lucky Number: %d  |  Lucky Colour: %s\nLucky Place: %s", f.number, f.color, f.place))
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
    ui.fPast:SetText(#past > 0 and table.concat(past, "\n") or "|cffb9ab8eNone yet.|r")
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
        fx.env:ClearAllPoints(); fx.env:SetPoint("CENTER", fx, "TOPLEFT", fx.CX + math.sin(t * 45) * 6 * x, -fx.CY)
        pcall(fx.env.SetRotation, fx.env, math.sin(t * 38) * 0.08 * x)
        fx.glow:SetAlpha(0.45 + 0.4 * x * (0.6 + 0.4 * math.sin(t * 20)))
        fx.flash:SetAlpha(x * x * 0.9)
    elseif not k.opened then                             -- it bursts open: coins fly, the sender is named
        k.opened = true
        LN:OpenEnvelope(k.from)
        fx.env:ClearAllPoints(); fx.env:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); pcall(fx.env.SetRotation, fx.env, 0)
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
                c:ClearAllPoints(); c:SetPoint("CENTER", fx, "TOPLEFT", fx.CX + cs.x, -fx.CY - cs.y)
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
    ui.potFill:SetShown(p.total > 0)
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
    local v = ui.lnBox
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
                        b.cx, b.cy = 80 + math.random() * 780, -(90 + math.random() * 110)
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
