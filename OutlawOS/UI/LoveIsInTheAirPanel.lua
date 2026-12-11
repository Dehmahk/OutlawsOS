----------------------------------------------------------------------
-- OutlawOS - the Love Is in the Air tab (Feb 1 to Feb 14, 2027)
--
-- A rose header with the heart medallion, then two halves: send a Secret Admirer valentine on the left, and
-- your own valentines on the right (sealed until Sunday Feb 14, then opened one by one or all at once).
-- Drawn at 1300 x 700 and scaled to the tab.
----------------------------------------------------------------------
local LV = GuildOS.LoveIsInTheAir
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\Love\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local W_, H_ = 1300, 700

local CREAM = { 1.00, 0.93, 0.88 }
local PINK  = { 1.00, 0.62, 0.74 }
local GOLD  = { 0.98, 0.78, 0.30 }
local DIM   = { 0.78, 0.66, 0.66 }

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
local function primary(b, size)
    local UI = GuildOS.UI
    if UI.SetButtonVariant then pcall(UI.SetButtonVariant, UI, b, "primary") end
    if b.label then font(b.label, size or 17, "serifBold") end
    return b
end
local function box(parent, x, y, w, h)
    local f
    if GuildOS.Art and GuildOS.Art.Ornate then f = GuildOS.Art.Ornate(parent, 26)
    else f = CreateFrame("Frame", nil, parent); local b = fill(f, 0.06, 0.02, 0.04, 0.95); b:SetAllPoints() end
    f:SetSize(w, h); at(f, parent, x, y)
    return f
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

    -- header
    local head = CreateFrame("Frame", nil, c); head:SetSize(W_ - 8, 124); at(head, c, 4, 4)
    local hb = fill(head, 1, 1, 1, 1); hb:SetAllPoints()
    if hb.SetGradient and CreateColor then
        pcall(hb.SetGradient, hb, "HORIZONTAL", CreateColor(0.50, 0.05, 0.16, 1), CreateColor(0.22, 0.02, 0.08, 1))
    else hb:SetVertexColor(0.40, 0.04, 0.12, 1) end
    for _, y in ipairs({ 0, 121 }) do local r = fill(head, 0.98, 0.70, 0.78, 0.9, "ARTWORK"); r:SetSize(W_ - 8, 3); at(r, head, 0, y) end
    local medal = head:CreateTexture(nil, "ARTWORK"); medal:SetTexture(MEDIA .. "heartmedal"); medal:SetSize(108, 108); at(medal, head, 14, 8)
    local title = txt(head, 38, "serifBold", PINK); at(title, head, 138, 14); title:SetText("Love Is in the Air")
    local sub = txt(head, 18, "italic", CREAM); at(sub, head, 140, 60)
    sub:SetText("Secret Admirer valentines  \194\183  Monday, Feb 1 to Sunday, Feb 14, 2027")
    ui.clock = txt(head, 15, "serif", DIM); ui.clock:SetWidth(680); at(ui.clock, head, 140, 90)
    ui.total = txt(head, 20, "serifBold", GOLD, "RIGHT"); ui.total:SetWidth(420); at(ui.total, head, W_ - 460, 24)
    ui.total2 = txt(head, 15, "italic", DIM, "RIGHT"); ui.total2:SetWidth(420); at(ui.total2, head, W_ - 460, 56)

    -- the Guild Master's preview
    ui.pv = {}
    for i, p in ipairs({ { "send", "Before Feb 14" }, { "reveal", "Feb 14 reveal" } }) do
        local b = UI:CreateButton(c, p[2], 130, 24); at(b, c, W_ - 300 + (i - 1) * 140, 96)
        if b.label then font(b.label, 14, "serifBold") end
        b:SetScript("OnClick", function() LV:Preview(p[1]) end)
        ui.pv[i] = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(420, 24); at(ui.pvBar, c, W_ - 440, 96)
    local pvb = fill(ui.pvBar, 0.75, 0.08, 0.20, 0.95); pvb:SetAllPoints()
    local pvl = txt(ui.pvBar, 14, "serifBold", CREAM, "CENTER"); pvl:SetWidth(420); at(pvl, ui.pvBar, 0, 4)
    pvl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() LV:Preview("off") end)

    local area = box(c, 6, 136, W_ - 12, H_ - 142)

    -- left: send
    local t1 = txt(area, 26, "serifBold", PINK); at(t1, area, 30, 24); t1:SetText("Send a Secret Valentine")
    ui.sentCount = txt(area, 16, "serif", DIM); ui.sentCount:SetWidth(500); ui.sentCount:SetWordWrap(true); at(ui.sentCount, area, 32, 60)
    local l1 = txt(area, 16, "serif", CREAM); at(l1, area, 32, 104); l1:SetText("To (a guildmate's name)")
    ui.to = UI:CreateInput(area, 300, 28, { max = 48, placeholder = "Character name" }); at(ui.to, area, 32, 128)
    -- names as you type (a preview's made-up Outlaws while it runs)
    if GuildOS.Festivals and GuildOS.Festivals.AttachNameSuggest then
        GuildOS.Festivals.AttachNameSuggest(ui.to, { source = function()
            if not LV.demo then return nil end
            local l = {}
            for _, n in ipairs((GuildOS.LunarNewYear and GuildOS.LunarNewYear.DEMO_NAMES or {})) do l[#l + 1] = { name = n, cls = "MAGE", online = true } end
            return l
        end })
    end
    local l2 = txt(area, 16, "serif", CREAM); at(l2, area, 32, 168); l2:SetText("Card")
    ui.designBtns = {}
    for i, d in ipairs(LV.DESIGNS) do
        local col, row = (i - 1) % 5, math.floor((i - 1) / 5)
        local b = CreateFrame("Button", nil, area); b:SetSize(100, 100); at(b, area, 26 + col * 104, 188 + row * 104)
        b.sel = fill(b, 1, 0.6, 0.75, 0.25); b.sel:SetAllPoints()
        local im = b:CreateTexture(nil, "ARTWORK"); im:SetTexture(MEDIA .. "card_" .. d); im:SetSize(78, 78); im:SetPoint("TOP", 0, -2)
        local nm = txt(b, 12, "serif", CREAM, "CENTER"); nm:SetWidth(100); nm:SetPoint("BOTTOM", 0, 3); nm:SetText(LV.DESIGN_NAME[d])
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.9, 0.12); hl:SetAllPoints()
        b:SetScript("OnClick", function() ui.design = d; Panel:Refresh() end)
        ui.designBtns[d] = b
    end
    local l3 = txt(area, 16, "serif", CREAM); at(l3, area, 32, 400); l3:SetText("Note (up to " .. LV.NOTE_MAX .. " characters, unsigned)")
    ui.note = UI:CreateInput(area, 510, 28, { max = LV.NOTE_MAX, placeholder = "Roses are red..." }); at(ui.note, area, 32, 424)
    ui.send = primary(UI:CreateButton(area, "Send Valentine", 200, 34)); at(ui.send, area, 32, 462)
    ui.sendMsg = txt(area, 15, "italic", DIM); ui.sendMsg:SetWidth(290); ui.sendMsg:SetWordWrap(true); at(ui.sendMsg, area, 246, 464)
    ui.sentList = txt(area, 14, "serif", DIM); ui.sentList:SetWidth(510); ui.sentList:SetWordWrap(true); at(ui.sentList, area, 32, 508)
    ui.send:SetScript("OnClick", function()
        local ok, why = LV:SendCard(ui.to:GetText() or "", ui.design, ui.note:GetText() or "")
        if ok then
            ui.sendMsg:SetText("|cff73d973Sent to " .. why .. ". They won't know it's you until Feb 14.|r")
            ui.to:SetText(""); ui.note:SetText(""); ui.to:ClearFocus(); ui.note:ClearFocus()
        else ui.sendMsg:SetText("|cffff6650" .. tostring(why) .. "|r") end
        Panel:Refresh()
    end)

    local div = fill(area, 1, 0.6, 0.75, 0.35, "ARTWORK"); div:SetSize(2, 480); at(div, area, 560, 24)

    -- right: your valentines
    local t2 = txt(area, 26, "serifBold", PINK); at(t2, area, 590, 24); t2:SetText("Your Valentines")
    ui.inCount = txt(area, 16, "serif", DIM); ui.inCount:SetWidth(640); at(ui.inCount, area, 592, 60)
    ui.openAll = primary(UI:CreateButton(area, "Open All", 140, 30), 15); at(ui.openAll, area, 1100, 54)
    ui.openAll:SetScript("OnClick", function()
        for _, e in ipairs(LV:Inbox()) do if not e.opened then Panel:Play(e.from, true) end end
    end)
    -- before the reveal: the stack of sealed cards
    ui.stack = {}
    for i = 1, 6 do
        local t = area:CreateTexture(nil, "ARTWORK"); t:SetTexture(MEDIA .. "card_sealed"); t:SetSize(140, 140)
        t:SetPoint("CENTER", area, "TOPLEFT", 760 + (i - 1) * 60, -230 - ((i % 2) * 14)); pcall(t.SetRotation, t, (i - 3.5) * 0.08)
        ui.stack[i] = t
    end
    ui.wait = txt(area, 20, "italic", CREAM, "CENTER"); ui.wait:SetWidth(640); ui.wait:SetWordWrap(true); at(ui.wait, area, 592, 330)
    -- after: the cards
    local sf, child = UI:CreateScrollFrame(area)
    sf:SetSize(660, 450); at(sf, area, 590, 96); child:SetSize(640, 10)
    ui.sf, ui.child, ui.rows = sf, child, {}

    -- the opening: a card pops up over the list, shakes, bursts in a pink flash and turns to show its design,
    -- its sender and its note while hearts float up. Open All plays them one after another, a little quicker.
    local fx = CreateFrame("Frame", nil, area); fx:SetFrameLevel(area:GetFrameLevel() + 20)
    fx:SetPoint("TOPLEFT", area, "TOPLEFT", 576, -10); fx:SetSize(700, 540); fx:EnableMouse(true); fx:Hide()
    fx.dim = fill(fx, 0.05, 0.0, 0.02, 0.85, "BACKGROUND"); fx.dim:SetAllPoints()
    fx.glow = fx:CreateTexture(nil, "ARTWORK", nil, 1); fx.glow:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white")
    fx.glow:SetBlendMode("ADD"); fx.glow:SetVertexColor(1, 0.45, 0.65); fx.glow:SetPoint("CENTER", fx, "TOPLEFT", 350, -210); fx.glow:SetSize(420, 420)
    fx.card = fx:CreateTexture(nil, "ARTWORK", nil, 3); fx.card:SetPoint("CENTER", fx, "TOPLEFT", 350, -210); fx.card:SetSize(240, 240)
    fx.flash = fx:CreateTexture(nil, "OVERLAY", nil, 4); fx.flash:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white")
    fx.flash:SetBlendMode("ADD"); fx.flash:SetVertexColor(1, 0.75, 0.85); fx.flash:SetPoint("CENTER", fx, "TOPLEFT", 350, -210); fx.flash:SetSize(560, 560)
    fx.name = txt(fx, 26, "serifBold", PINK, "CENTER"); fx.name:SetWidth(660); at(fx.name, fx, 20, 360)
    fx.note = txt(fx, 19, "italic", CREAM, "CENTER"); fx.note:SetWidth(620); fx.note:SetWordWrap(true); at(fx.note, fx, 40, 400)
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

function Panel:Refresh()
    local ui = self.ui
    if not ui or not ui.c then return end
    local now = LV:Now()
    local preview = LV.demo ~= nil
    for _, b in ipairs(ui.pv) do b:SetShown(LV:MayPreview() and not preview) end
    ui.pvBar:SetShown(preview)
    local revealed = LV:Revealed()
    -- every time on the server's clock, and the player's own beside it
    if now < LV.SHOW_FROM then ui.clock:SetText("Opens in " .. countdown(LV.SHOW_FROM - now) .. ": " .. GuildOS:BothTimes(LV.SHOW_FROM) .. ".")
    elseif not revealed then ui.clock:SetText("Admirers are named in " .. countdown(LV.REVEAL_AT - now) .. ": " .. GuildOS:BothTimes(LV.REVEAL_AT) .. ".")
    else ui.clock:SetText("Happy Valentine's Day! Every card is open to read.  \194\183  Ends " .. GuildOS:BothTimes(LV.SHOW_UNTIL) .. ".") end
    local total = LV:GuildTotal()
    ui.total:SetText(string.format("%d valentine%s in the air", total, total == 1 and "" or "s"))
    ui.total2:SetText("Send one to earn the Love Is in the Air Locket.")

    -- left
    local n = LV:SentCount()
    ui.sentCount:SetText(string.format("Sent %d of %d. One per guildmate. Your name stays hidden until Feb 14.", n, LV.MAX_SENT))
    for d, b in pairs(ui.designBtns) do b.sel:SetShown(d == ui.design) end
    local can = LV:CanSend() and n < LV.MAX_SENT
    ui.send:SetEnabled(can)
    if not LV:CanSend() and revealed then ui.sendMsg:SetText("Valentines closed at midnight. Happy Valentine's Day!")
    elseif n >= LV.MAX_SENT then ui.sendMsg:SetText("You've sent all " .. LV.MAX_SENT .. " valentines. What a romantic!") end
    local names = {}
    for _, c in pairs(LV:Sent()) do names[#names + 1] = tostring(c.tn or "?") end
    table.sort(names)
    ui.sentList:SetText(#names > 0 and ("Sent to: " .. table.concat(names, ", ")) or "")

    -- right
    local list = LV:Inbox()
    local sealed = LV:SealedCount()
    if not revealed then
        ui.inCount:SetText(#list == 0 and "No admirers yet. The month is young." or string.format("%d secret admirer%s!", #list, #list == 1 and "" or "s"))
        for i, t in ipairs(ui.stack) do t:SetShown(i <= math.min(#list, 6)) end
        ui.wait:SetText(#list == 0 and "" or ("Your valentines stay sealed until Sunday, " .. GuildOS:BothTimes(LV.REVEAL_AT) .. ". Then you'll read every note, and find out who sent it."))
        ui.sf:Hide(); ui.openAll:Hide()
        return
    end
    for _, t in ipairs(ui.stack) do t:Hide() end
    ui.wait:SetText(#list == 0 and "No valentines this year. Next year, maybe send the first one!" or "")
    ui.inCount:SetText(#list == 0 and "" or string.format("%d valentine%s, %d still sealed.", #list, #list == 1 and "" or "s", sealed))
    ui.openAll:SetShown(sealed > 1)
    ui.sf:Show()
    local UI = GuildOS.UI
    local ROW = 100
    for i, e in ipairs(list) do
        local r = ui.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, ui.child); r:SetSize(630, ROW - 6)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            local bg = fill(r, 0.25, 0.02, 0.08, 0.45); bg:SetAllPoints()
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(84, 84); r.icon:SetPoint("LEFT", 4, 0)
            r.from = txt(r, 18, "serifBold", CREAM); r.from:SetPoint("TOPLEFT", 98, -10); r.from:SetWidth(380)
            r.body = txt(r, 16, "italic", CREAM); r.body:SetPoint("TOPLEFT", 98, -36); r.body:SetWidth(510); r.body:SetWordWrap(true)
            r.open = primary(UI:CreateButton(r, "Open", 110, 30), 16); r.open:SetPoint("RIGHT", -12, 0)
            ui.rows[i] = r
        end
        if e.opened then
            r.icon:SetTexture(MEDIA .. "card_" .. (LV.DESIGN_SET[e.d] and e.d or "heart"))
            r.from:SetText("From |cff" .. classHex(e.cls) .. tostring(e.name) .. "|r")
            r.body:SetText(e.n and e.n ~= "" and ("\"" .. e.n .. "\"") or "(no note, just love)")
            r.open:Hide()
        else
            r.icon:SetTexture(MEDIA .. "card_sealed")
            r.from:SetText("A secret admirer")
            r.body:SetText("|cffd9a0b0Sealed with a kiss. Open it to see who.|r")
            r.open:Show()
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
        fx.card:SetTexture(MEDIA .. "card_sealed"); fx.card:SetAlpha(0); fx.flash:SetAlpha(0); fx.glow:SetAlpha(0)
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
        fx.card:ClearAllPoints(); fx.card:SetPoint("CENTER", fx, "TOPLEFT", 350 + math.sin(t * 45) * 6 * x, -210)
        pcall(fx.card.SetRotation, fx.card, math.sin(t * 38) * 0.08 * x)
        fx.glow:SetAlpha(0.4 + 0.4 * x * (0.6 + 0.4 * math.sin(t * 20)))
        fx.flash:SetAlpha(x * x * 0.9)
    elseif not k.opened then                             -- the burst: it opens, the sender is named
        k.opened = true
        LV:OpenCard(k.from)
        fx.card:ClearAllPoints(); fx.card:SetPoint("CENTER", fx, "TOPLEFT", 350, -210); pcall(fx.card.SetRotation, fx.card, 0)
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
                h:ClearAllPoints(); h:SetPoint("CENTER", fx, "TOPLEFT", 350 + hs.x + math.sin((r + i) * 4) * 8, -210 + hs.y); h:SetAlpha(life)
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
