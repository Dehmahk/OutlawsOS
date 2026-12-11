----------------------------------------------------------------------
-- OutlawOS - FestKitUI: the screen frame shared by the FestKit festivals (Children's Week, Midsummer)
--
-- KU.Build(F, panel, cfg) draws the 1300 x 760 screen: the header (medallion, title, dates, four goal badges, the
-- featured keepsake, the Guild Master's preview buttons), four view tabs, the view area, the footer (raffle and the
-- guild counter) and a burst of sparks. Each view is built and refreshed by the festival's own panel file.
-- Also here: the gift view (give one to a guildmate, see the ones you got) and the leaderboard box.
----------------------------------------------------------------------
local KU = {}
GuildOS.FestKitUI = KU

local GLOW = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\glow_white"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local W_, H_ = 1300, 760
KU.CREAM = { 1.00, 0.95, 0.84 }
KU.GOLD  = { 1.00, 0.82, 0.36 }
KU.DIM   = { 0.70, 0.72, 0.80 }
KU.GREEN = { 0.50, 0.90, 0.50 }
KU.INK   = { 0.24, 0.15, 0.06 }
KU.GLOW, KU.WHITE = GLOW, WHITE
local CREAM, GOLD, DIM, GREEN = KU.CREAM, KU.GOLD, KU.DIM, KU.GREEN

function KU.font(fs, size, kind)
    local Art = GuildOS.Art
    if Art and Art.SetSerif then Art.SetSerif(fs, size, "", kind or "serif")
    else fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end
function KU.txt(parent, size, kind, col, justify, noShadow)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    KU.font(fs, size, kind)
    local c = col or CREAM
    fs:SetTextColor(c[1], c[2], c[3])
    if not noShadow then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) end
    fs:SetJustifyH(justify or "LEFT"); fs:SetJustifyV("TOP")
    return fs
end
function KU.at(region, parent, x, y) region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y) end
function KU.fill(parent, r, g, b, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(WHITE); t:SetVertexColor(r, g, b, a or 1)
    return t
end
function KU.edge(f, r, g, b, a, w)
    local e = KU.fill(f, r, g, b, a, "BORDER"); w = w or 2
    e:SetPoint("TOPLEFT", -w, w); e:SetPoint("BOTTOMRIGHT", w, -w)
    return e
end
function KU.glow(parent, size, r, g, b, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(GLOW); t:SetBlendMode("ADD"); t:SetVertexColor(r, g, b, a or 1); t:SetSize(size, size)
    return t
end
function KU.classHex(c)
    local cc = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    if not cc then return "fff2dc" end
    return string.format("%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255)
end
function KU.primary(b, size)
    local UI = GuildOS.UI
    if UI.SetButtonVariant then pcall(UI.SetButtonVariant, UI, b, "primary") end
    if b.label then KU.font(b.label, size or 17, "serifBold") end
    -- A greyed button used to lose its label against the scene; keep it readable.
    local set = b.SetEnabled
    b.SetEnabled = function(self, on)
        set(self, on)
        if not on and self.label then self.label:SetTextColor(0.93, 0.88, 0.72) end
    end
    return b
end
function KU.countdown(secs)
    if secs <= 0 then return "now" end
    local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
    if d > 0 then return string.format("%d day%s, %d hour%s", d, d == 1 and "" or "s", h, h == 1 and "" or "s") end
    if h > 0 then return string.format("%d hour%s, %d min", h, h == 1 and "" or "s", m) end
    return string.format("%d min", math.max(1, m))
end
function KU.money(s) s = tonumber(s) or 0; return s >= 100 and ((s / 100) .. "g") or (s .. "s") end
-- A day's date on the server's clock (Central summer time).
function KU.serverDay(F, d) return (date("!%a, %b %d", F:DayStart(d) - 5 * 3600):gsub(" 0", " ")) end
local txt, at, fill, edge = KU.txt, KU.at, KU.fill, KU.edge

-- cfg: media, title, sub, headTop / headBottom (colors), goals = { { label, icon, get = fn -> value, max } },
-- featured = { icon, name, tip }, phases = { { id, label } }, views = { { id, label, icon, build, refresh } },
-- footIcon, counterLabel
function KU.Build(F, panel, cfg)
    local UI = GuildOS.UI
    local MEDIA = cfg.media
    local ui = { F = F, cfg = cfg, views = {}, MEDIA = MEDIA }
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
    local head = CreateFrame("Frame", nil, c); head:SetSize(W_ - 8, 168); at(head, c, 4, 4)
    local hb = fill(head, 1, 1, 1, 1); hb:SetAllPoints()
    local t1, t2 = cfg.headLeft or { 0.12, 0.10, 0.22 }, cfg.headRight or { 0.03, 0.05, 0.10 }
    if hb.SetGradient and CreateColor then pcall(hb.SetGradient, hb, "HORIZONTAL", CreateColor(t1[1], t1[2], t1[3], 1), CreateColor(t2[1], t2[2], t2[3], 1))
    else hb:SetVertexColor(t1[1], t1[2], t1[3], 1) end
    for _, y in ipairs({ 0, 165 }) do local r = fill(head, 0.95, 0.75, 0.30, 0.85, "ARTWORK"); r:SetSize(W_ - 8, 3); at(r, head, 0, y) end
    local mg = KU.glow(head, 230, 1, 0.75, 0.4, 0.5); mg:SetPoint("CENTER", head, "TOPLEFT", 84, -84)
    local medal = head:CreateTexture(nil, "ARTWORK", nil, 2); medal:SetTexture(MEDIA .. "medal"); medal:SetSize(160, 160); at(medal, head, 4, 4)
    local title = txt(head, cfg.titleSize or 46, "serifBold", GOLD); title:SetWidth(520); at(title, head, 178, 20); title:SetText(cfg.title)
    local sub = txt(head, 22, "serif", CREAM); at(sub, head, 182, 78); sub:SetText(cfg.sub)
    ui.clock = txt(head, 15, "italic", DIM); ui.clock:SetWidth(520); ui.clock:SetWordWrap(true); at(ui.clock, head, 182, 112)

    local gx = 700
    local gb = fill(head, 0, 0, 0, 0.35, "BORDER"); gb:SetSize(380, 150); at(gb, head, gx - 8, 8)
    ui.goals = {}
    for i, g in ipairs(cfg.goals) do
        local x = gx + (i - 1) * 92
        local l = txt(head, 13, "serifBold", CREAM, "CENTER"); l:SetWidth(90); at(l, head, x - 4, 14); l:SetText(g.label)
        local ring = KU.glow(head, 78, 1, 0.8, 0.4, 0.3, "ARTWORK", 1); ring:SetPoint("CENTER", head, "TOPLEFT", x + 41, -86)
        local ic = head:CreateTexture(nil, "ARTWORK", nil, 3); ic:SetTexture(MEDIA .. g.icon); ic:SetSize(52, 52); ic:SetPoint("CENTER", head, "TOPLEFT", x + 41, -86)
        local n = txt(head, 16, "serifBold", CREAM, "CENTER"); n:SetWidth(90); at(n, head, x - 4, 124)
        ui.goals[i] = { ring = ring, ic = ic, n = n, g = g }
    end
    local fk = fill(head, 0, 0, 0, 0.35, "BORDER"); fk:SetSize(196, 150); at(fk, head, 1090, 8)
    local fkl = txt(head, 14, "serifBold", GOLD, "CENTER"); fkl:SetWidth(196); at(fkl, head, 1090, 14); fkl:SetText("Featured Keepsake")
    local fkg = KU.glow(head, 120, 1, 0.8, 0.35, 0.55, "ARTWORK", 1); fkg:SetPoint("CENTER", head, "TOPLEFT", 1188, -76)
    local fki = head:CreateTexture(nil, "ARTWORK", nil, 2); fki:SetTexture(MEDIA .. cfg.featured.icon); fki:SetSize(84, 84); fki:SetPoint("CENTER", head, "TOPLEFT", 1188, -76)
    local fkn = txt(head, 15, "serifBold", CREAM, "CENTER"); fkn:SetWidth(190); fkn:SetWordWrap(true); at(fkn, head, 1093, 120); fkn:SetText(cfg.featured.name)
    local fkb = CreateFrame("Frame", nil, head); fkb:SetSize(196, 150); at(fkb, head, 1090, 8); fkb:EnableMouse(true)
    fkb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT"); GameTooltip:ClearLines()
        GameTooltip:AddLine(cfg.featured.name .. " (Legendary)", 1, 0.5, 0)
        GameTooltip:AddLine(cfg.featured.tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fkb:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ui.pv = {}
    for i, p in ipairs(cfg.phases) do
        local b = UI:CreateButton(c, p[2], 108, 22); at(b, c, 186 + (i - 1) * 114, 142)
        if b.label then KU.font(b.label, 13, "serifBold") end
        b:SetScript("OnClick", function() F:Preview(p[1]) end)
        ui.pv[i] = b
    end
    ui.pvBar = CreateFrame("Button", nil, c); ui.pvBar:SetSize(450, 22); at(ui.pvBar, c, 186, 142)
    local pvb = fill(ui.pvBar, 0.55, 0.30, 0.15, 0.95); pvb:SetAllPoints()
    local pvl = txt(ui.pvBar, 13, "serifBold", CREAM, "CENTER"); pvl:SetWidth(450); at(pvl, ui.pvBar, 0, 4)
    pvl:SetText("PREVIEW, only you see this. Click to exit")
    ui.pvBar:SetScript("OnClick", function() F:Preview("off") end)

    -- tabs and views
    ui.tabs = {}
    for i, v in ipairs(cfg.views) do
        local b = CreateFrame("Button", nil, c); b:SetSize(250, 42); at(b, c, 14 + (i - 1) * 262, 180)
        b.bg = fill(b, 0.05, 0.06, 0.14, 0.95); b.bg:SetAllPoints()
        edge(b, 0.80, 0.60, 0.25, 0.9)
        b.on = fill(b, 0.12, 0.28, 0.45, 0.95, "BACKGROUND", 1); b.on:SetAllPoints()
        local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetTexture(MEDIA .. v.icon); ic:SetSize(34, 34); ic:SetPoint("LEFT", 12, 0)
        b.l = txt(b, v.size or 19, "serifBold", CREAM); b.l:SetPoint("LEFT", 54, 0); b.l:SetText(v.label); b.l:SetJustifyV("MIDDLE")
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.08); hl:SetAllPoints()
        b:SetScript("OnClick", function() KU.Show(ui, v.id) end)
        ui.tabs[v.id] = b
    end
    local area
    if GuildOS.Art and GuildOS.Art.Ornate then area = GuildOS.Art.Ornate(c, 26) else area = CreateFrame("Frame", nil, c); local b = fill(area, 0.03, 0.04, 0.10, 0.95); b:SetAllPoints() end
    area:SetSize(W_ - 12, 482); at(area, c, 6, 230)
    ui.area = area
    for _, v in ipairs(cfg.views) do
        local f = CreateFrame("Frame", nil, area); f:SetAllPoints(); f:Hide()
        ui.views[v.id] = f
        local ok, err = pcall(v.build, f, ui)
        if not ok then GuildOS:Print(F.label .. ": " .. tostring(err)) end
    end

    -- footer
    local foot = CreateFrame("Frame", nil, c); foot:SetSize(W_ - 12, 40); at(foot, c, 6, 716)
    local fb = fill(foot, 0.02, 0.03, 0.08, 0.95); fb:SetAllPoints()
    local fl = fill(foot, 0.95, 0.75, 0.30, 0.6, "ARTWORK"); fl:SetSize(W_ - 12, 2); at(fl, foot, 0, 0)
    local fic = foot:CreateTexture(nil, "ARTWORK"); fic:SetTexture(MEDIA .. cfg.footIcon); fic:SetSize(30, 30); fic:SetPoint("LEFT", 12, 0)
    ui.foot = txt(foot, 15, "serif", CREAM); ui.foot:SetPoint("LEFT", 50, 0); ui.foot:SetJustifyV("MIDDLE"); ui.foot:SetWidth(600)
    ui.counterLbl = txt(foot, 15, "serifBold", CREAM, "RIGHT"); ui.counterLbl:SetWidth(260); ui.counterLbl:SetPoint("RIGHT", -400, 0); ui.counterLbl:SetJustifyV("MIDDLE")
    local track = fill(foot, 0.12, 0.10, 0.08, 1, "ARTWORK"); track:SetSize(360, 12); track:SetPoint("RIGHT", -24, 0)
    local bc = cfg.barColor or { 0.98, 0.78, 0.30 }
    ui.bar = fill(foot, bc[1], bc[2], bc[3], 1, "ARTWORK", 1); ui.bar:SetSize(1, 12); ui.bar:SetPoint("LEFT", track, "LEFT", 0, 0)
    ui.drawBtn = KU.primary(UI:CreateButton(foot, "Draw the Raffle", 160, 28), 15); ui.drawBtn:SetPoint("RIGHT", -400, 0)
    ui.drawBtn:SetScript("OnClick", function() F:RunDraw(); KU.Refresh(ui) end)

    -- sparks
    local bl = CreateFrame("Frame", nil, c); bl:SetAllPoints(); bl:SetFrameLevel(c:GetFrameLevel() + 40)
    ui.sp = {}
    for i = 1, 26 do local s = bl:CreateTexture(nil, "OVERLAY"); s:SetTexture(GLOW); s:SetBlendMode("ADD"); s:Hide(); ui.sp[i] = { t = s } end

    F:Listen(function() if ui.c:IsVisible() then KU.Refresh(ui) end end)
    c:SetScript("OnShow", function() KU.Refresh(ui) end)
    c:SetScript("OnUpdate", function(_, e) if ui.burst then pcall(KU.Step, ui, e) end end)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(30, function() if ui.c:IsVisible() then pcall(KU.Refresh, ui) end end) end
    KU.Show(ui, cfg.views[1].id)
    return ui
end

function KU.Show(ui, id)
    ui.view = id
    for k, f in pairs(ui.views) do f:SetShown(k == id) end
    for k, b in pairs(ui.tabs) do
        b.on:SetShown(k == id)
        local col = k == id and GOLD or CREAM
        b.l:SetTextColor(col[1], col[2], col[3])
    end
    KU.Refresh(ui)
end

function KU.Refresh(ui)
    if not ui or not ui.c then return end
    local F, cfg = ui.F, ui.cfg
    local now = F:Now()
    local preview = F.demo ~= nil
    for _, b in ipairs(ui.pv) do b:SetShown(F:MayPreview() and not preview) end
    ui.pvBar:SetShown(preview)
    if now < F.SHOW_FROM then ui.clock:SetText("Opens in " .. KU.countdown(F.SHOW_FROM - now) .. ": " .. GuildOS:BothTimes(F.SHOW_FROM) .. ".")
    elseif not F:Closed() then ui.clock:SetText(string.format("Day %d of %d.  Closes %s.", F:Day() or 1, F.DAYS, GuildOS:BothTimes(F.CLOSE_AT)))
    else ui.clock:SetText("It's over. Thanks for celebrating with us! Results stay up for a week.") end
    for _, gg in ipairs(ui.goals) do
        local v, mx, label = gg.g.get(F)
        mx = mx or gg.g.max
        gg.n:SetText(label or (v .. "/" .. mx))
        local done = v >= mx
        local col = done and GREEN or CREAM
        gg.n:SetTextColor(col[1], col[2], col[3])
        gg.ring:SetAlpha(done and 0.9 or (v > 0 and 0.5 or 0.2))
        gg.ic:SetDesaturated(v == 0 and not label)
    end
    local draw = F:Draw()
    if draw then
        local parts = {}
        for i, n in ipairs(draw.wn or {}) do parts[#parts + 1] = string.format("%s |cffffd200%s|r", n, KU.money((draw.p or {})[i])) end
        ui.foot:SetText("Raffle winners: " .. table.concat(parts, "  \194\183  "))
    else
        local pp = {}
        for _, p in ipairs(F:Prizes()) do pp[#pp + 1] = KU.money(p) end
        ui.foot:SetText(string.format("Closing raffle %s  \194\183  %s  \194\183  Your entries: |cffffd200%d|r", cfg.closeDate, table.concat(pp, " / "), F:Entries()))
    end
    ui.drawBtn:SetShown(F:MayDraw())
    local n = F:GuildCount()
    local nextT = F.TIERS[#F.TIERS]
    for _, t in ipairs(F.TIERS) do if n < t then nextT = t break end end
    ui.counterLbl:SetText(string.format("%s: %d / %d", cfg.counterLabel, n, nextT))
    ui.bar:SetWidth(math.max(1, 360 * math.min(1, n / F.TIERS[#F.TIERS])))
    for _, v in ipairs(cfg.views) do
        if v.id == ui.view and v.refresh then local ok, err = pcall(v.refresh, ui.views[v.id], ui); if not ok then GuildOS:Print(F.label .. ": " .. tostring(err)) end end
    end
end

function KU.Burst(ui, col, x, y)
    col = col or GOLD
    for _, s in ipairs(ui.sp) do
        local ang = math.random() * math.pi * 2
        local v = 80 + math.random() * 200
        s.x, s.y, s.vx, s.vy, s.age, s.life = x or 650, y or 420, math.cos(ang) * v, math.sin(ang) * v, 0, 0.8 + math.random() * 0.6
        local sz = 10 + math.random() * 14
        s.t:SetSize(sz, sz); s.t:SetVertexColor(col[1], col[2], col[3]); s.t:Show()
    end
    ui.burst = true
    pcall(PlaySound, 888)
end
function KU.Step(ui, e)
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

----------------------------------------------------------------------
-- The leaderboard box (top 3)
----------------------------------------------------------------------
function KU.Board(v, ui, x, y, w, h, title)
    local board = CreateFrame("Frame", nil, v); board:SetSize(w, h); at(board, v, x, y)
    local bb = fill(board, 0.02, 0.03, 0.08, 0.92); bb:SetAllPoints()
    edge(board, 0.80, 0.60, 0.25, 0.8)
    local bt = txt(board, 22, "serifBold", GOLD, "CENTER"); bt:SetWidth(w); at(bt, board, 0, 14); bt:SetText(title)
    local ln = fill(board, 0.98, 0.78, 0.35, 0.5, "ARTWORK"); ln:SetSize(w - 40, 1); at(ln, board, 20, 50)
    local MED = { { 1, 0.82, 0.3 }, { 0.82, 0.84, 0.9 }, { 0.85, 0.55, 0.3 } }
    board.rows = {}
    for r = 1, 3 do
        local row = CreateFrame("Frame", nil, board); row:SetSize(w - 40, 52); at(row, board, 20, 62 + (r - 1) * 56)
        local rb = fill(row, MED[r][1], MED[r][2], MED[r][3], 0.12); rb:SetAllPoints()
        row.p = txt(row, 22, "serifBold", MED[r], "CENTER"); row.p:SetWidth(36); row.p:SetPoint("LEFT", 4, 0); row.p:SetJustifyV("MIDDLE"); row.p:SetText(tostring(r))
        row.n = txt(row, 18, "serifBold", CREAM); row.n:SetPoint("LEFT", 44, 0); row.n:SetWidth(w - 150); row.n:SetJustifyV("MIDDLE")
        row.t = txt(row, 18, "serifBold", GOLD, "RIGHT"); row.t:SetPoint("RIGHT", -10, 0); row.t:SetWidth(60); row.t:SetJustifyV("MIDDLE")
        board.rows[r] = row
    end
    board.note = txt(board, 15, "italic", DIM, "CENTER"); board.note:SetWidth(w - 40); board.note:SetWordWrap(true); at(board.note, board, 20, 240)
    board.mine = txt(board, 16, "serif", CREAM, "CENTER"); board.mine:SetWidth(w - 40); board.mine:SetWordWrap(true); at(board.mine, board, 20, 320)
    return board
end
function KU.FillBoard(board, F)
    local top = F:Leaders(3)
    for i, row in ipairs(board.rows) do
        local e = top[i]
        if e then row.n:SetText("|cff" .. KU.classHex(e.cls) .. tostring(e.name) .. "|r"); row.t:SetText(tostring(e.score))
        else row.n:SetText("|cff8890a0Up for grabs|r"); row.t:SetText("") end
    end
end

----------------------------------------------------------------------
-- The gift view: give one to a guildmate (left), the ones you got (right)
-- opts: kind, title, nameLabel, notePlaceholder, button, sentLine(F, n) , inTitle, emptyIn, designs (list) + designName +
--       designIcon(d) , rowIcon(e), bigIcon
----------------------------------------------------------------------
function KU.GiftView(v, ui, o)
    local UI, F, MEDIA = GuildOS.UI, ui.F, ui.MEDIA
    local g = {}
    local t1 = txt(v, 26, "serifBold", GOLD); at(t1, v, 30, 20); t1:SetText(o.title)
    g.sent = txt(v, 15, "serif", DIM); g.sent:SetWidth(540); g.sent:SetWordWrap(true); at(g.sent, v, 32, 56)
    local l1 = txt(v, 15, "serif", CREAM); at(l1, v, 32, 100); l1:SetText(o.nameLabel or "To (a guildmate's name)")
    g.to = UI:CreateInput(v, 300, 28, { max = 48, placeholder = "Character name" }); at(g.to, v, 32, 122)
    if GuildOS.Festivals and GuildOS.Festivals.AttachNameSuggest then pcall(GuildOS.Festivals.AttachNameSuggest, g.to, {}) end
    local y = 164
    g.btns = {}
    if o.designs then
        local l2 = txt(v, 15, "serif", CREAM); at(l2, v, 32, y); l2:SetText(o.pickLabel or "Pick one")
        for i, d in ipairs(o.designs) do
            local b = CreateFrame("Button", nil, v); b:SetSize(170, 92); at(b, v, 26 + ((i - 1) % 3) * 176, y + 22 + math.floor((i - 1) / 3) * 96)
            b.sel = fill(b, 1, 0.8, 0.5, 0.22); b.sel:SetAllPoints()
            local im = b:CreateTexture(nil, "ARTWORK"); im:SetTexture(MEDIA .. o.designIcon(d)); im:SetSize(64, 64); im:SetPoint("TOP", 0, -2)
            local nm = txt(b, 13, "serif", CREAM, "CENTER"); nm:SetWidth(170); nm:SetPoint("BOTTOM", 0, 4); nm:SetText(o.designName[d])
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.95, 0.8, 0.1); hl:SetAllPoints()
            b:SetScript("OnClick", function() g.design = d; KU.Refresh(ui) end)
            g.btns[d] = b
        end
        g.design = o.designs[1]
        y = y + 22 + math.ceil(#o.designs / 3) * 96 + 8
    elseif o.bigIcon then
        local im = v:CreateTexture(nil, "ARTWORK"); im:SetTexture(MEDIA .. o.bigIcon); im:SetSize(150, 150); at(im, v, 200, y + 6)
        local gl = KU.glow(v, 230, 1, 0.7, 0.3, 0.4, "ARTWORK", -1); gl:SetPoint("CENTER", im, "CENTER")
        y = y + 170
    end
    local l3 = txt(v, 15, "serif", CREAM); at(l3, v, 32, y); l3:SetText(o.noteLabel or "Note (up to 60 characters)")
    g.note = UI:CreateInput(v, 520, 28, { max = 60, placeholder = o.notePlaceholder or "" }); at(g.note, v, 32, y + 22)
    g.send = KU.primary(UI:CreateButton(v, o.button, 170, 34)); at(g.send, v, 32, y + 60)
    g.msg = txt(v, 14, "italic", DIM); g.msg:SetWidth(350); g.msg:SetWordWrap(true); at(g.msg, v, 214, y + 64)
    g.send:SetScript("OnClick", function()
        local ok, why = F:Give(o.kind, g.to:GetText() or "", g.design, g.note:GetText() or "")
        if ok then
            g.msg:SetText("|cff73d973" .. (o.okText and o.okText(why) or ("Done: " .. why .. ".")) .. "|r")
            g.to:SetText(""); g.note:SetText(""); g.to:ClearFocus(); g.note:ClearFocus()
            KU.Burst(ui, o.burstColor)
        else g.msg:SetText("|cffff6650" .. tostring(why) .. "|r") end
        KU.Refresh(ui)
    end)
    local div = fill(v, 0.98, 0.78, 0.35, 0.35, "ARTWORK"); div:SetSize(2, 440); at(div, v, 590, 20)
    local t2 = txt(v, 26, "serifBold", GOLD); at(t2, v, 620, 20); t2:SetText(o.inTitle)
    g.inCount = txt(v, 15, "serif", DIM); g.inCount:SetWidth(620); at(g.inCount, v, 622, 56)
    local sf, child = UI:CreateScrollFrame(v)
    sf:SetSize(640, 380); at(sf, v, 620, 86); child:SetSize(620, 10)
    g.sf, g.child, g.rows = sf, child, {}
    g.empty = txt(v, 18, "italic", CREAM, "CENTER"); g.empty:SetWidth(600); g.empty:SetWordWrap(true); at(g.empty, v, 640, 240)
    v.g = g
end
function KU.GiftRefresh(v, ui, o)
    local F, g = ui.F, v.g
    local n = F:GiftCount(o.kind)
    g.sent:SetText(o.sentLine(F, n))
    for d, b in pairs(g.btns) do b.sel:SetShown(d == g.design) end
    g.send:SetEnabled(F:Open() and n < F.gifts[o.kind].max)
    local list = o.list and o.list(F) or F:GiftsTo(o.kind)
    g.inCount:SetText(o.countLine(F, #list))
    g.empty:SetText(#list == 0 and o.emptyIn or "")
    local ROW = 84
    for i, e in ipairs(list) do
        local r = g.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, g.child); r:SetSize(610, ROW - 6); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            local bg = fill(r, 0.10, 0.10, 0.20, 0.5); bg:SetAllPoints()
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(68, 68); r.icon:SetPoint("LEFT", 6, 0)
            r.from = txt(r, 17, "serifBold", CREAM); r.from:SetPoint("TOPLEFT", 86, -10); r.from:SetWidth(500)
            r.body = txt(r, 15, "italic", CREAM); r.body:SetPoint("TOPLEFT", 86, -34); r.body:SetWidth(510); r.body:SetWordWrap(true)
            g.rows[i] = r
        end
        r.icon:SetTexture(ui.MEDIA .. o.rowIcon(e))
        r.from:SetText(o.rowTitle(e))
        r.body:SetText(e.n and e.n ~= "" and ("\"" .. e.n .. "\"") or "")
        r:Show()
    end
    for i = #list + 1, #g.rows do g.rows[i]:Hide() end
    g.child:SetHeight(math.max(10, #list * ROW))
end
