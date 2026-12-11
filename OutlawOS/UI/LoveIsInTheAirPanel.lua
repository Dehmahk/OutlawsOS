----------------------------------------------------------------------
-- OutlawOS - the Love Is in the Air tab (Feb 1 to Feb 14, 2027)
--
-- A rose header with the heart medallion, three counters and the featured keepsake, then two halves: send a
-- Secret Admirer valentine on the left, and your own valentines on the right (sealed until Sunday Feb 14, then
-- opened one by one or all at once). A footer carries the guild's count and the Guild Master's preview.
-- Drawn at 1300 x 700 and scaled to the tab.
----------------------------------------------------------------------
local LV = GuildOS.LoveIsInTheAir
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\Love\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local W_, H_ = 1300, 700

local CREAM = { 1.00, 0.93, 0.88 }
local PINK  = { 1.00, 0.55, 0.66 }
local GOLD  = { 0.98, 0.78, 0.30 }
local DIM   = { 0.82, 0.68, 0.68 }
local INK   = { 0.30, 0.14, 0.06 }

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
local function art(parent, name, w, h, x, y, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(name:find("\\", 1, true) and name or (MEDIA .. name)); t:SetSize(w, h)
    if x then at(t, parent, x, y) end
    return t
end
-- a class colour, deepened so it reads on parchment
local function classHex(c, deep)
    local cc = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    local r, g, b = 1, 0.93, 0.87
    if cc then r, g, b = cc.r, cc.g, cc.b end
    if deep then r, g, b = r * 0.55, g * 0.55, b * 0.55 end
    return string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
end
local function countdown(secs)
    if secs <= 0 then return "now" end
    local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
    if d > 0 then return string.format("%d day%s, %d hour%s", d, d == 1 and "" or "s", h, h == 1 and "" or "s") end
    if h > 0 then return string.format("%d hour%s, %d min", h, h == 1 and "" or "s", m) end
    return string.format("%d min", math.max(1, m))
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
-- the gold filigree frame on a deep wine ground
local function box(parent, x, y, w, h, c)
    local f
    if GuildOS.Art and GuildOS.Art.Ornate then
        f = GuildOS.Art.Ornate(parent, c or 26)
        if type(f.bg) == "table" then
            if f.bg.SetGradient and CreateColor then
                pcall(f.bg.SetGradient, f.bg, "VERTICAL", CreateColor(0.10, 0.02, 0.05, 0.86), CreateColor(0.20, 0.04, 0.09, 0.86))
            else f.bg:SetVertexColor(0.14, 0.03, 0.06, 0.86) end
        end
    else f = CreateFrame("Frame", nil, parent); local b = fill(f, 0.14, 0.03, 0.06, 0.9); b:SetAllPoints() end
    f:SetSize(w, h); at(f, parent, x, y)
    return f
end
local function tip(frame, title, body)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self_)
        GameTooltip:SetOwner(self_, "ANCHOR_BOTTOM"); GameTooltip:ClearLines()
        GameTooltip:AddLine(type(title) == "function" and title() or title, 1, 0.55, 0.66)
        local b = type(body) == "function" and body() or body
        if b then GameTooltip:AddLine(b, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
-- a thin gold rule with a small diamond in the middle
local function rule(parent, x, y, w)
    local l = fill(parent, 0.98, 0.70, 0.40, 0.55, "ARTWORK"); l:SetSize(w, 1); at(l, parent, x, y)
    local d = fill(parent, 0.98, 0.78, 0.40, 0.9, "ARTWORK", 1); d:SetSize(7, 7); at(d, parent, x + w / 2 - 3, y - 3)
    pcall(d.SetRotation, d, math.pi / 4)
    return l, d
end

local Panel = {}
GuildOS.LoveIsInTheAirPanel = Panel

function Panel:Build(panel)
    local UI = GuildOS.UI
    local ui = { design = "rose" }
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
    local bg = art(c, "bg", W_, H_, 0, 0, "BACKGROUND", -8); bg:SetAllPoints()

    ------------------------------------------------------------------ header
    art(c, "heartmedal", 176, 176, 10, 2)
    local title = txt(c, 46, "serifBold", PINK); at(title, c, 196, 26); title:SetText("Love Is in the Air")
    ui.sub = txt(c, 21, "italic", CREAM); ui.sub:SetWidth(500); at(ui.sub, c, 198, 86)
    ui.clock = txt(c, 14, "serif", DIM); ui.clock:SetWidth(500); ui.clock:SetWordWrap(true); at(ui.clock, c, 198, 120)
    rule(c, 198, 164, 480)

    -- the counters
    ui.tiles = {}
    local TILES = { { "sent", "ic_sent" }, { "recv", "ic_recv" }, { "reveal", "ic_reveal" } }
    for i, t in ipairs(TILES) do
        local f = box(c, 706 + (i - 1) * 122, 12, 114, 148, 14)
        f.icon = art(f, t[2], 84, 84); f.icon:SetPoint("TOP", 0, -8)
        f.label = txt(f, 17, "serif", CREAM, "CENTER"); f.label:SetWidth(110); f.label:SetPoint("TOP", 0, -94)
        f.glow = fill(f, 0.98, 0.78, 0.30, 0.9, "OVERLAY"); f.glow:SetPoint("BOTTOMLEFT", 6, 4); f.glow:SetPoint("BOTTOMRIGHT", -6, 4); f.glow:SetHeight(2)
        ui.tiles[t[1]] = f
    end
    tip(ui.tiles.sent, "Valentines Sent", function() return "Up to " .. LV.MAX_SENT .. ", one per guildmate. Your name stays hidden until Feb 14." end)
    tip(ui.tiles.recv, "Valentines Received", "Every card stays sealed until Sunday, Feb 14.")
    tip(ui.tiles.reveal, "The Reveal", function() return "Sending closes and every admirer is named " .. GuildOS:BothTimes(LV.REVEAL_AT) .. "." end)
    -- the featured keepsake
    local ks = box(c, 1078, 6, 214, 158, 18)
    local kt = txt(ks, 17, "serifBold", CREAM, "CENTER"); kt:SetWidth(210); kt:SetPoint("TOP", 0, -10); kt:SetText("Featured Keepsake")
    local lk = art(ks, "locket", 92, 92); lk:SetPoint("TOP", 0, -30)
    local kn = txt(ks, 16, "serif", CREAM, "CENTER"); kn:SetWidth(204); kn:SetPoint("TOP", 0, -124); kn:SetText("Love Is in the Air Locket")
    tip(ks, "Love Is in the Air Locket", "Send one Secret Admirer valentine (Feb 1 to 13) to earn it. It stays in your Collection.")

    ------------------------------------------------------------------ left: send
    local L = box(c, 6, 178, 690, 480)
    local t1 = txt(L, 28, "serifBold", CREAM); at(t1, L, 28, 18); t1:SetText("Send a Secret Valentine")
    rule(L, 28, 56, 380)
    ui.to = UI:CreateInput(L, 634, 32, { max = 48, placeholder = "Player Name..." }); at(ui.to, L, 28, 72)
    -- names as you type (a preview's made-up Outlaws while it runs)
    if GuildOS.Festivals and GuildOS.Festivals.AttachNameSuggest then
        GuildOS.Festivals.AttachNameSuggest(ui.to, { source = function()
            if not LV.demo then return nil end
            local l = {}
            for _, n in ipairs((GuildOS.LunarNewYear and GuildOS.LunarNewYear.DEMO_NAMES or {})) do l[#l + 1] = { name = n, cls = "MAGE", online = true } end
            return l
        end })
    end
    ui.designBtns = {}
    for i, d in ipairs(LV.PICK) do
        local b = CreateFrame("Button", nil, L); b:SetSize(76, 98); at(b, L, 28 + (i - 1) * 80, 118)
        b.sel = fill(b, 1, 0.82, 0.36, 0.95, "BACKGROUND"); b.sel:SetPoint("TOPLEFT", -3, 3); b.sel:SetPoint("BOTTOMRIGHT", 3, -3)
        b.im = b:CreateTexture(nil, "ARTWORK"); b.im:SetTexture(MEDIA .. "card_" .. d); b.im:SetSize(98, 98); b.im:SetPoint("CENTER")
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.9, 0.14); hl:SetAllPoints()
        b:SetScript("OnClick", function() ui.design = d; Panel:Refresh() end)
        tip(b, LV.DESIGN_NAME[d] or d, "Your valentine's card.")
        ui.designBtns[d] = b
    end
    ui.closedL, ui.closedR = fill(L, 0.98, 0.70, 0.40, 0.6, "ARTWORK"), fill(L, 0.98, 0.70, 0.40, 0.6, "ARTWORK")
    ui.closedL:SetSize(150, 1); at(ui.closedL, L, 60, 240); ui.closedR:SetSize(150, 1); at(ui.closedR, L, 480, 240)
    ui.closed = txt(L, 22, "serifBold", CREAM, "CENTER"); ui.closed:SetWidth(270); at(ui.closed, L, 210, 228); ui.closed:SetText("Valentines are closed.")
    ui.note = UI:CreateInput(L, 634, 32, { max = LV.NOTE_MAX, placeholder = "Up to " .. LV.NOTE_MAX .. " characters, unsigned" }); at(ui.note, L, 28, 244)
    ui.sentCount = txt(L, 17, "italic", CREAM, "CENTER"); ui.sentCount:SetWidth(634); at(ui.sentCount, L, 28, 300)
    ui.send = primary(UI:CreateButton(L, "Send Valentine", 260, 40), 20); at(ui.send, L, 215, 336)
    ui.sendMsg = txt(L, 16, "italic", DIM, "CENTER"); ui.sendMsg:SetWidth(634); ui.sendMsg:SetWordWrap(true); at(ui.sendMsg, L, 28, 392)
    ui.sentList = txt(L, 14, "serif", DIM, "CENTER"); ui.sentList:SetWidth(634); ui.sentList:SetWordWrap(true); at(ui.sentList, L, 28, 432)
    ui.send:SetScript("OnClick", function()
        local ok, why = LV:SendCard(ui.to:GetText() or "", ui.design, ui.note:GetText() or "")
        if ok then
            ui.sendMsg:SetText("|cff73d973Sent to " .. why .. ". They won't know it's you until Feb 14.|r")
            ui.to:SetText(""); ui.note:SetText(""); ui.to:ClearFocus(); ui.note:ClearFocus()
        else ui.sendMsg:SetText("|cffff6650" .. tostring(why) .. "|r") end
        Panel:Refresh()
    end)

    ------------------------------------------------------------------ right: your valentines
    local R = box(c, 704, 178, 590, 480)
    ui.R = R
    local t2 = txt(R, 28, "serifBold", CREAM); at(t2, R, 24, 18); t2:SetText("Your Valentines")
    rule(R, 24, 56, 300)
    ui.openAll = primary(UI:CreateButton(R, "Reveal All", 156, 36), 18); at(ui.openAll, R, 412, 14)
    ui.openAll:SetScript("OnClick", function()
        for _, e in ipairs(LV:Inbox()) do if not e.opened then Panel:Play(e.from, true) end end
    end)
    ui.inCount = txt(R, 15, "italic", DIM); ui.inCount:SetWidth(540); at(ui.inCount, R, 26, 64)
    ui.empty = txt(R, 18, "italic", CREAM, "CENTER"); ui.empty:SetWidth(520); ui.empty:SetWordWrap(true); at(ui.empty, R, 34, 200)
    local sf, child = UI:CreateScrollFrame(R)
    sf:SetSize(556, 384); at(sf, R, 14, 88); child:SetSize(540, 10)
    ui.sf, ui.child, ui.rows = sf, child, {}

    ------------------------------------------------------------------ footer
    art(c, "gift", 40, 40, 14, 660)
    ui.foot = txt(c, 19, "serif", CREAM); ui.foot:SetWidth(760); at(ui.foot, c, 62, 670)
    -- the Guild Master's preview
    ui.pv = {}
    for i, p in ipairs({ { "send", "Preview: Before Feb 14" }, { "reveal", "Preview: Feb 14" } }) do
        local b = UI:CreateButton(c, p[2], 200, 26); at(b, c, W_ - 418 + (i - 1) * 208, 666)
        if b.label then font(b.label, 14, "serifBold") end
        b:SetScript("OnClick", function() LV:Preview(p[1]) end)
        ui.pv[i] = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(408, 26); at(ui.pvBar, c, W_ - 418, 666)
    local pvb = fill(ui.pvBar, 0.75, 0.08, 0.20, 0.95); pvb:SetAllPoints()
    local pvl = txt(ui.pvBar, 14, "serifBold", CREAM, "CENTER"); pvl:SetWidth(408); at(pvl, ui.pvBar, 0, 5)
    pvl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() LV:Preview("off") end)

    -- the opening: a card pops up over the list, shakes, bursts in a pink flash and turns to show its design,
    -- its sender and its note while hearts float up. Reveal All plays them one after another, a little quicker.
    local fx = CreateFrame("Frame", nil, R); fx:SetFrameLevel(R:GetFrameLevel() + 20)
    fx:SetPoint("TOPLEFT", R, "TOPLEFT", 4, -4); fx:SetSize(582, 472); fx:EnableMouse(true); fx:Hide()
    fx.CX, fx.CY = 291, 176
    fx.dim = fill(fx, 0.05, 0.0, 0.02, 0.88, "BACKGROUND"); fx.dim:SetAllPoints()
    fx.glow = fx:CreateTexture(nil, "ARTWORK", nil, 1); fx.glow:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white")
    fx.glow:SetBlendMode("ADD"); fx.glow:SetVertexColor(1, 0.45, 0.65); fx.glow:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); fx.glow:SetSize(400, 400)
    fx.card = fx:CreateTexture(nil, "ARTWORK", nil, 3); fx.card:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); fx.card:SetSize(240, 240)
    fx.flash = fx:CreateTexture(nil, "OVERLAY", nil, 4); fx.flash:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white")
    fx.flash:SetBlendMode("ADD"); fx.flash:SetVertexColor(1, 0.75, 0.85); fx.flash:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); fx.flash:SetSize(520, 520)
    fx.name = txt(fx, 26, "serifBold", PINK, "CENTER"); fx.name:SetWidth(560); at(fx.name, fx, 11, 320)
    fx.note = txt(fx, 19, "italic", CREAM, "CENTER"); fx.note:SetWidth(520); fx.note:SetWordWrap(true); at(fx.note, fx, 31, 360)
    fx.hearts = {}
    for i = 1, 18 do
        local h = fx:CreateTexture(nil, "OVERLAY", nil, 5); h:SetTexture(MEDIA .. "heart_small"); h:Hide()
        fx.hearts[i] = h
    end
    fx:SetScript("OnMouseDown", function() if ui.cur then ui.cur.skip = true end end)
    ui.fx, ui.queue = fx, {}
    c:SetScript("OnUpdate", function(_, e) if ui.cur or #ui.queue > 0 then pcall(Panel._Step, Panel, e) end end)

    LV:Listen(function() if ui.c:IsVisible() then Panel:Refresh() end end)
    c:SetScript("OnShow", function() Panel.ui = ui; Panel:Refresh() end)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(30, function() if ui.c:IsVisible() then pcall(Panel.Refresh, Panel) end end) end
    Panel:Refresh()
    return c
end

local ROW = 116
local function makeRow(ui, i)
    local UI = GuildOS.UI
    local r = CreateFrame("Frame", nil, ui.child); r:SetSize(540, ROW - 8)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    -- sealed: a dark band with the envelope and a lock
    r.dark = fill(r, 0.09, 0.02, 0.04, 0.88); r.dark:SetAllPoints()
    r.edgeT = fill(r, 0.98, 0.70, 0.40, 0.45, "BORDER"); r.edgeT:SetPoint("TOPLEFT"); r.edgeT:SetPoint("TOPRIGHT"); r.edgeT:SetHeight(1)
    r.edgeB = fill(r, 0.98, 0.70, 0.40, 0.45, "BORDER"); r.edgeB:SetPoint("BOTTOMLEFT"); r.edgeB:SetPoint("BOTTOMRIGHT"); r.edgeB:SetHeight(1)
    -- opened: the parchment with its broken seal
    r.paper = r:CreateTexture(nil, "BACKGROUND", nil, 1); r.paper:SetTexture(MEDIA .. "row_open"); r.paper:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(96, 96); r.icon:SetPoint("LEFT", 6, 0)
    r.from = txt(r, 19, "serifBold", INK); r.from:SetPoint("TOPLEFT", 110, -14); r.from:SetWidth(330)
    r.body = txt(r, 17, "italic", INK); r.body:SetPoint("TOPLEFT", 110, -42); r.body:SetWidth(310); r.body:SetWordWrap(true)
    r.lock = r:CreateTexture(nil, "ARTWORK"); r.lock:SetTexture(MEDIA .. "lock"); r.lock:SetSize(40, 40); r.lock:SetPoint("RIGHT", -16, 0)
    r.open = primary(UI:CreateButton(r, "Open", 104, 32), 16); r.open:SetPoint("RIGHT", -14, 0)
    ui.rows[i] = r
    return r
end

function Panel:Refresh()
    local ui = self.ui
    if not ui or not ui.c then return end
    local now = LV:Now()
    local preview = LV.demo ~= nil
    for _, b in ipairs(ui.pv) do b:SetShown(LV:MayPreview() and not preview) end
    ui.pvBar:SetShown(preview)
    local revealed = LV:Revealed()
    local list = LV:Inbox()
    local sealed = LV:SealedCount()
    local n = LV:SentCount()

    -- header: every time on the server's clock, and the player's own beside it
    if revealed then
        ui.sub:SetText("The seals are broken. Happy Valentine's Day!")
        ui.clock:SetText("Every card is open to read. The tab closes " .. GuildOS:BothTimes(LV.SHOW_UNTIL) .. ".")
    else
        ui.sub:SetText("Secret Admirer valentines, Feb 1 to Feb 14, 2027")
        if now < LV.SHOW_FROM then ui.clock:SetText("Opens in " .. countdown(LV.SHOW_FROM - now) .. ": " .. GuildOS:BothTimes(LV.SHOW_FROM) .. ".")
        else ui.clock:SetText("Admirers are named in " .. countdown(LV.REVEAL_AT - now) .. ": " .. GuildOS:BothTimes(LV.REVEAL_AT) .. ".") end
    end
    ui.tiles.sent.label:SetText(string.format("Sent\n%d/%d", n, LV.MAX_SENT))
    ui.tiles.recv.label:SetText(#list > 0 and ("Received\n" .. #list) or "Received")
    ui.tiles.reveal.label:SetText("Reveal\nFeb 14")
    ui.tiles.sent.glow:SetShown(n > 0)
    ui.tiles.recv.glow:SetShown(#list > 0)
    ui.tiles.reveal.glow:SetShown(revealed)
    local total = LV:GuildTotal()
    ui.foot:SetText(string.format("%d valentine%s in the air. Send one to earn the Love Is in the Air Locket.", total, total == 1 and "" or "s"))

    -- left
    local can = LV:CanSend()
    for d, b in pairs(ui.designBtns) do
        b.sel:SetShown(can and d == ui.design)
        b.im:SetDesaturated(not can); b.im:SetAlpha(can and 1 or 0.55)
        b:EnableMouse(can)
    end
    ui.closed:SetShown(not can and revealed); ui.closedL:SetShown(not can and revealed); ui.closedR:SetShown(not can and revealed)
    ui.note:SetShown(can or not revealed)
    ui.sentCount:SetText(can and string.format("Sent %d of %d. One per guildmate. They stay sealed until Feb 14.", n, LV.MAX_SENT)
        or (revealed and string.format("You sent %d valentine%s this year.", n, n == 1 and "" or "s") or "Valentines open Monday, Feb 1."))
    ui.send:SetShown(can)
    ui.send:SetEnabled(can and n < LV.MAX_SENT)
    if can and n >= LV.MAX_SENT then ui.sendMsg:SetText("You've sent all " .. LV.MAX_SENT .. " valentines. What a romantic!")
    elseif not can then ui.sendMsg:SetText("") end
    local names = {}
    for _, cd in pairs(LV:Sent()) do names[#names + 1] = tostring(cd.tn or "?") end
    table.sort(names)
    ui.sentList:SetText(#names > 0 and ("Sent to: " .. table.concat(names, ", ")) or "")

    -- right
    ui.openAll:SetShown(revealed and sealed > 0)
    if not revealed then
        ui.inCount:SetText(#list == 0 and "" or string.format("%d secret admirer%s! They open on Feb 14.", #list, #list == 1 and "" or "s"))
        ui.empty:SetText(#list == 0 and "No admirers yet. The month is young." or "")
    else
        ui.inCount:SetText(#list == 0 and "" or string.format("%d valentine%s, %d still sealed.", #list, #list == 1 and "" or "s", sealed))
        ui.empty:SetText(#list == 0 and "No valentines this year. Next year, maybe send the first one!" or "")
    end
    for i, e in ipairs(list) do
        local r = ui.rows[i] or makeRow(ui, i)
        local open = revealed and e.opened
        r.dark:SetShown(not open); r.edgeT:SetShown(not open); r.edgeB:SetShown(not open); r.paper:SetShown(open)
        if open then
            r.icon:SetTexture(MEDIA .. "card_" .. (LV.DESIGN_SET[e.d] and e.d or "heart"))
            pcall(r.icon.SetRotation, r.icon, -0.08)
            r.from:SetText("From |cff" .. classHex(e.cls, true) .. tostring(e.name) .. "|r")
            r.from:SetTextColor(INK[1], INK[2], INK[3]); r.from:SetShadowColor(0, 0, 0, 0)
            r.body:SetText(e.n and e.n ~= "" and e.n or "(no note, just love)")
            r.body:SetTextColor(INK[1], INK[2], INK[3]); r.body:SetShadowColor(0, 0, 0, 0)
            r.lock:Hide(); r.open:Hide()
        else
            r.icon:SetTexture(MEDIA .. "ic_recv"); pcall(r.icon.SetRotation, r.icon, 0)
            r.from:SetText("")
            r.body:SetText("A secret valentine, who could it be from?")
            r.body:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); r.body:SetShadowColor(0, 0, 0, 0.9)
            r.lock:SetShown(not revealed); r.open:SetShown(revealed)
            local from = e.from
            r.open:SetScript("OnClick", function() Panel:Play(from) end)
        end
        r:Show()
    end
    for i = #list + 1, #ui.rows do ui.rows[i]:Hide() end
    ui.child:SetHeight(math.max(10, #list * ROW))
end

----------------------------------------------------------------------
-- The opening animation
----------------------------------------------------------------------
function Panel:Play(from, quick)
    local ui = self.ui
    if not ui or not LV:Revealed() then return end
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
        local s = LV:Store().cards[q.from]
        local c = s and s[string.lower(LV.Me() or "")]
        if not c then return end
        ui.cur = { from = q.from, c = c, t = 0, speed = q.quick and 1.6 or 1 }
        fx.card:SetTexture(MEDIA .. "ic_recv"); fx.card:SetAlpha(0); fx.flash:SetAlpha(0); fx.glow:SetAlpha(0)
        fx.name:SetText(""); fx.note:SetText(""); fx.name:SetAlpha(0); fx.note:SetAlpha(0)
        for _, h in ipairs(fx.hearts) do h:Hide() end
        fx:SetAlpha(1); fx:Show()
        pcall(PlaySound, 862)
    end
    local k = ui.cur
    if k.skip and k.t < 0.9 then k.t, k.skip = 0.9, false end   -- a click skips to the reveal; a second closes it
    k.t = k.t + e * k.speed
    local t = k.t
    if t < 0.35 then                                     -- the card pops in
        local x = ease(t / 0.35)
        fx.card:SetAlpha(x); fx.card:SetSize(140 + 100 * x, 140 + 100 * x); fx.glow:SetAlpha(0.4 * x)
    elseif t < 0.9 then                                  -- it trembles, the glow pulses
        local x = (t - 0.35) / 0.55
        fx.card:ClearAllPoints(); fx.card:SetPoint("CENTER", fx, "TOPLEFT", fx.CX + math.sin(t * 45) * 6 * x, -fx.CY)
        pcall(fx.card.SetRotation, fx.card, math.sin(t * 38) * 0.08 * x)
        fx.glow:SetAlpha(0.4 + 0.4 * x * (0.6 + 0.4 * math.sin(t * 20)))
        fx.flash:SetAlpha(x * x * 0.9)
    elseif not k.opened then                             -- the burst: it opens, the sender is named
        k.opened = true
        LV:OpenCard(k.from)
        fx.card:ClearAllPoints(); fx.card:SetPoint("CENTER", fx, "TOPLEFT", fx.CX, -fx.CY); pcall(fx.card.SetRotation, fx.card, 0)
        fx.card:SetTexture(MEDIA .. "card_" .. (LV.DESIGN_SET[k.c.d] and k.c.d or "heart"))
        fx.name:SetText("From " .. tostring(k.c.fn or k.from) .. "!")
        fx.note:SetText(k.c.n ~= "" and ("\"" .. k.c.n .. "\"") or "(no note, just love)")
        pcall(PlaySound, 888)
        k.hs = {}
        for i, h in ipairs(fx.hearts) do
            local ang = -math.pi / 2 + (math.random() - 0.5) * 2.4
            local v = 120 + math.random() * 160
            local sz = 16 + math.random() * 22
            k.hs[i] = { x = 0, y = 0, vx = math.cos(ang) * v, vy = -math.sin(ang) * v, life = 1.0 + math.random() * 0.8 }
            h:SetSize(sz, sz); h:SetVertexColor(1, 0.35 + math.random() * 0.4, 0.55 + math.random() * 0.3); h:Show()
        end
    else                                                 -- hearts rise, the words fade in, then it all goes
        local r = t - 0.9
        fx.flash:SetAlpha(math.max(0, 0.9 - r * 1.8))
        fx.name:SetAlpha(math.min(1, r / 0.3)); fx.note:SetAlpha(math.min(1, math.max(0, (r - 0.15) / 0.35)))
        for i, hs in ipairs(k.hs or {}) do
            local h = fx.hearts[i]
            hs.x = hs.x + hs.vx * e * k.speed; hs.y = hs.y + hs.vy * e * k.speed; hs.vy = hs.vy + 40 * e
            local life = 1 - r / hs.life
            if life <= 0 then h:Hide() else
                h:ClearAllPoints(); h:SetPoint("CENTER", fx, "TOPLEFT", fx.CX + hs.x + math.sin((r + i) * 4) * 8, -fx.CY + hs.y); h:SetAlpha(life)
            end
        end
        local hold = k.speed > 1 and 1.6 or 2.6
        if r > hold then fx:SetAlpha(math.max(0, 1 - (r - hold) / 0.35)) end
        if r > hold + 0.35 or (k.skip and r > 0.5) then
            fx:Hide(); ui.cur = nil
            self:Refresh()
        end
    end
end
