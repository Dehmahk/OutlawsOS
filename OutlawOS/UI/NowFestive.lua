----------------------------------------------------------------------
-- Guild OS - The Now tab in its festival dress (EKO patch)
-- While Winter Veil runs (and until the New Year festival starts), the Now tab is decked out: pine garland with
-- bows, baubles and warm lights along the top of every card, snow resting on the left column's panels, a wreath
-- around the update card's crest, a candle by Your Guild, garland with twinkling lights down both sides of the window
-- and string lights along its foot, the footer's motto on a red ribbon,
-- lanterns, a garland along the header (in place of the icicles) and along the footer, and a bow under the crest.
-- When the New Year festival starts the dress comes off (its own look is still to come); with no festival
-- running the Now tab is its normal self. Everything here only lays art over the tab: it takes no clicks.
-- The cards and panels register themselves (Dashboard.lua, Agora.lua); Update() runs with the festival clock
-- (FestivalAmbience's UpdateWindow) and on every tab switch.
----------------------------------------------------------------------
local NF = {}
GuildOS.NowFestive = NF

local X = "Interface\\AddOns\\OutlawOS\\Media\\Xmas\\"
local VEIL = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\"
NF.entries = {}

-- Which dress the Now tab wears now: "xmas", or nil for its normal look.
function NF:Mode()
    local F = GuildOS.Festivals
    local list = F and F.Active and F:Active() or {}
    local wv, ny = false, false
    for _, d in ipairs(list) do
        if d.id == "winterveil" then wv = true elseif d.id == "newyear" then ny = true end
    end
    if ny then return nil end          -- the New Year's own look will go here
    if wv then return "xmas" end
    return nil
end
function NF:Active() return self:Mode() ~= nil end

-- A strip of one texture repeated along a frame's edge, never stretched: `tw` x `th` per tile, horizontal
-- (or vertical with `vertical`). Returns the strip frame; its tiles are laid out again whenever it resizes.
local function strip(parent, tex, tw, th, vertical, layer, sub)
    local s = CreateFrame("Frame", nil, parent)
    s.tiles = {}
    local function lay()
        local len = vertical and (s:GetHeight() or 0) or (s:GetWidth() or 0)
        local step = vertical and th or tw
        local n = len > 0 and math.ceil(len / step) or 0
        for i = 1, math.max(n, #s.tiles) do
            local t = s.tiles[i]
            if i <= n then
                if not t then t = s:CreateTexture(nil, layer or "OVERLAY", nil, sub or 0); t:SetTexture(tex); s.tiles[i] = t end
                local part = math.min(step, len - (i - 1) * step)
                t:ClearAllPoints()
                if vertical then
                    t:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -(i - 1) * th); t:SetSize(tw, part); t:SetTexCoord(0, 1, 0, part / th)
                else
                    t:SetPoint("TOPLEFT", s, "TOPLEFT", (i - 1) * tw, 0); t:SetSize(part, th); t:SetTexCoord(0, part / tw, 0, 1)
                end
                t:Show()
            elseif t then t:Hide() end
        end
    end
    s:SetScript("OnSizeChanged", lay)
    s.lay = lay
    return s
end
NF.Strip = strip

-- Bows along a strip, kept in place as it resizes: `n` spread evenly (none at the very ends), or a list of
-- fractions across it.
function NF.Bows(parent, strip_, n, size, yoff)
    local at = type(n) == "table" and n or nil
    if at then n = #at end
    local bows = {}
    for i = 1, n do
        local b = parent:CreateTexture(nil, "OVERLAY", nil, 6); b:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\Xmas\\bow"); b:SetSize(size, size)
        bows[i] = b
    end
    local function place()
        local w = strip_:GetWidth() or 0
        for i, b in ipairs(bows) do
            b:ClearAllPoints(); b:SetPoint("CENTER", strip_, "LEFT", w * (at and at[i] or (i - 0.5) / n), yoff or 0)
        end
    end
    strip_:HookScript("OnSizeChanged", place); place()
    return bows
end

local function tex(parent, file, w, h, layer, sub)
    local t = parent:CreateTexture(nil, layer or "OVERLAY", nil, sub or 2)
    t:SetTexture(file); t:SetSize(w, h)
    return t
end

local function overlay(frame, lift)
    local o = CreateFrame("Frame", nil, frame)
    o:SetAllPoints(frame)
    o:SetFrameLevel((frame:GetFrameLevel() or 1) + (lift or 30))
    o:EnableMouse(false)
    return o
end

-- A few faint snowflakes painted on a card.
local function flakes(o, spots)
    for _, sp in ipairs(spots) do
        local f = tex(o, VEIL .. "snow_flake", sp[3], sp[3], "OVERLAY", 1)
        f:SetPoint("CENTER", o, sp[4] or "TOPRIGHT", sp[1], sp[2]); f:SetAlpha(sp[5] or 0.22)
        if f.SetRotation then f:SetRotation(sp[1] * 0.05) end
    end
end

----------------------------------------------------------------------
-- One card or panel: kinds "card" (garland and bows on top), "update" (a card with the wreath round its crest),
-- "panel" (the left column: snow resting on top, a bow), "guild" (Your Guild: a panel with its candle).
----------------------------------------------------------------------
function NF:Decorate(e)
    local fr = e.frame
    local o = overlay(fr)
    if e.kind == "card" or e.kind == "update" then
        local g = strip(o, X .. "garland", 192, 48)
        -- the garland rides the card's top edge, over the gap above it, clear of the title
        g:SetPoint("TOPLEFT", fr, "TOPLEFT", -4, 28); g:SetPoint("TOPRIGHT", fr, "TOPRIGHT", 4, 28); g:SetHeight(48)
        local bowR = tex(o, X .. "bow", 44, 44, "OVERLAY", 4); bowR:SetPoint("CENTER", fr, "TOPRIGHT", -4, 2)
        local bowL = tex(o, X .. "bow", 44, 44, "OVERLAY", 4); bowL:SetPoint("CENTER", fr, "TOPLEFT", 4, 2)
        local bowM = tex(o, X .. "bow", 40, 40, "OVERLAY", 4); bowM:SetPoint("CENTER", fr, "TOP", 0, 4)
        local function mid() bowM:SetShown((fr:GetWidth() or 0) > 520) end
        fr:HookScript("OnSizeChanged", mid); mid()
        flakes(o, { { -40, -70, 22 }, { -90, -120, 14, nil, 0.16 }, { 30, -60, 16, "TOPLEFT", 0.14 } })
        if e.kind == "update" then
            local w = tex(o, X .. "wreath", 128, 128, "OVERLAY", 3)
            local function place()
                local b = fr.artBanner
                if not (b and b:GetWidth() and b:GetWidth() > 2) then w:Hide() return end
                local bs = b:GetWidth()
                w:ClearAllPoints(); w:SetSize(bs * 0.98, bs * 0.98)
                w:SetPoint("CENTER", b, "CENTER", 0, -bs * 0.03); w:Show()
            end
            fr:HookScript("OnSizeChanged", function() place() end)
            o:SetScript("OnShow", place)
            place()
        end
    else
        local s = strip(o, X .. "snowcap", 160, 20)
        -- the ledge line in the art sits on the panel's top edge, the icicles hanging just over it
        s:SetPoint("TOPLEFT", fr, "TOPLEFT", 4, 12); s:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -4, 12); s:SetHeight(20)
        local bow = tex(o, X .. "bow", 34, 34, "OVERLAY", 4); bow:SetPoint("CENTER", fr, "TOPRIGHT", -8, 0)
        flakes(o, { { -36, -46, 18, nil, 0.18 }, { -70, -80, 12, nil, 0.14 } })
        if e.kind == "guild" then
            local cdl = tex(o, X .. "candle", 30, 60, "OVERLAY", 4); cdl:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -24, -186)
            e.candle = cdl
        end
    end
    e.overlay = o
end

function NF:Register(frame, kind)
    if not frame then return end
    for _, e in ipairs(self.entries) do if e.frame == frame then return end end
    local e = { frame = frame, kind = kind or "card" }
    self.entries[#self.entries + 1] = e
    self:UpdateEntry(e, self:Active())
end

function NF:UpdateEntry(e, on)
    if on and not e.overlay then pcall(self.Decorate, self, e) end
    if e.overlay then e.overlay:SetShown(on and true or false) end
end

----------------------------------------------------------------------
-- The window's own dress: string lights down both sides, lanterns, the header and footer garlands, the bow.
----------------------------------------------------------------------
function NF:BuildWindow(win)
    local d = CreateFrame("Frame", nil, win)
    d:SetAllPoints(win)
    d:SetFrameLevel((win:GetFrameLevel() or 1) + 60)
    d:EnableMouse(false)
    local content = win.content or win
    -- the header garland, hanging from the tab row (the icicles' place on the Now tab)
    local hg = strip(d, X .. "garland", 224, 56)
    hg:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 26); hg:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 26); hg:SetHeight(56)
    NF.Bows(d, hg, 6, 40, 0)
    -- the window's sides: a pine garland down each edge with lights woven in, two halo layers twinkling in turn
    d.halos = { {}, {} }
    local footTop = win.footer or content
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        -- on the window's own frame, just outside the panels
        local x = side == "LEFT" and -24 or 24
        local base = strip(d, X .. "vgarland", 52, 208, true, "OVERLAY", 1)
        base:SetPoint("TOP" .. side, content, "TOP" .. side, x, -14)
        base:SetPoint("BOTTOM" .. side, footTop, "TOP" .. side, x, -6)
        base:SetWidth(52)
        for k, nm in ipairs({ "vgarland_a", "vgarland_b" }) do
            local h = strip(d, X .. nm, 52, 208, true, "OVERLAY", 3)
            h:SetPoint("TOPLEFT", base, "TOPLEFT"); h:SetPoint("BOTTOMRIGHT", base, "BOTTOMRIGHT")
            h:HookScript("OnSizeChanged", function(st) if d.addBlend then d.addBlend(st) end end)
            d.halos[k][#d.halos[k] + 1] = h
        end
    end
    -- along the very bottom: a string of big lights under the footer garland, in two runs that leave the middle
    -- clear so the motto plate and its words read whole
    do
        local GAP = 310   -- half the plate and its scroll ends, with a little air
        for _, seg in ipairs({ "L", "R" }) do
            local bl = strip(d, X .. "blights", 384, 48, false, "OVERLAY", 1)
            if seg == "L" then
                bl:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 6, -6); bl:SetPoint("BOTTOMRIGHT", win, "BOTTOM", -GAP, -6)
            else
                bl:SetPoint("BOTTOMLEFT", win, "BOTTOM", GAP, -6); bl:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -6, -6)
            end
            bl:SetHeight(48)
            for k, nm in ipairs({ "blights_a", "blights_b" }) do
                local h = strip(d, X .. nm, 384, 48, false, "OVERLAY", 3)
                h:SetPoint("TOPLEFT", bl, "TOPLEFT"); h:SetPoint("BOTTOMRIGHT", bl, "BOTTOMRIGHT")
                h:HookScript("OnSizeChanged", function(st) if d.addBlend then d.addBlend(st) end end)
                d.halos[k][#d.halos[k] + 1] = h
            end
        end
    end
    -- the halo textures glow additively
    local function addBlend(st) for _, t in ipairs(st.tiles) do t:SetBlendMode("ADD") end end
    d.addBlend = addBlend
    -- lanterns, each with a warm glow that flickers
    d.glows = {}
    for _, sp in ipairs({ { "LEFT", 0.42 }, { "RIGHT", 0.42 }, { "BOTTOMLEFT" }, { "BOTTOMRIGHT" } }) do
        local l = tex(d, X .. "lantern", 44, 88, "OVERLAY", 5)
        local g = tex(d, VEIL .. "glow", 110, 110, "OVERLAY", 4); g:SetBlendMode("ADD"); g:SetVertexColor(1, 0.75, 0.35)
        local p = sp[1]
        if p == "LEFT" or p == "RIGHT" then
            local frac = sp[2]
            local function place()
                local h = content:GetHeight() or 0
                l:ClearAllPoints(); l:SetPoint("TOP", content, "TOP" .. p, p == "LEFT" and 4 or -4, -h * frac)
            end
            content:HookScript("OnSizeChanged", place); place()
        else
            l:SetPoint(p, content, p, p == "BOTTOMLEFT" and 4 or -4, 6)
        end
        g:SetPoint("CENTER", l, "CENTER", 0, -6)
        d.glows[#d.glows + 1] = g
    end
    -- the footer garland
    if win.footer then
        local fg = strip(d, X .. "garland", 240, 60)
        fg:SetPoint("BOTTOMLEFT", win.footer, "TOPLEFT", 0, -46); fg:SetPoint("BOTTOMRIGHT", win.footer, "TOPRIGHT", 0, -46); fg:SetHeight(60)
        NF.Bows(d, fg, { 0.05, 0.2, 0.8, 0.95 }, 46, 4)   -- clear of the motto's ribbon in the middle
        fg:SetFrameLevel(math.max(1, win.footer:GetFrameLevel() - 1))   -- under the motto's plate, round it
    end
    -- the footer's motto on a red ribbon (on the footer itself, under its text, over its plate)
    if win.footer then
        local rb = win.footer:CreateTexture(nil, "BACKGROUND", nil, 3)
        rb:SetTexture(X .. "banner_red"); rb:SetSize(380, 90); rb:SetPoint("CENTER", win.footer, "CENTER", 0, 0)
        d.banner = rb
    end
    -- a bow under the crest
    local cb = tex(d, X .. "bow", 54, 54, "OVERLAY", 6); cb:SetPoint("CENTER", win, "TOPLEFT", 84, -112)
    -- the twinkle
    local t, acc = 0, 0
    d:SetScript("OnUpdate", function(_, e)
        -- the twinkle needs 20 updates a second at most, and none in combat
        acc = acc + e
        if acc < 0.05 or (InCombatLockdown and InCombatLockdown()) then return end
        e, acc = acc, 0
        local pt = GuildOS.Perf and GuildOS.Perf:Start()
        t = t + math.min(e, 0.2)
        local a = 0.5 + 0.5 * math.sin(t * 2.2)
        for _, h in ipairs(d.halos[1]) do h:SetAlpha(0.25 + 0.75 * a) end
        for _, h in ipairs(d.halos[2]) do h:SetAlpha(0.25 + 0.75 * (1 - a)) end
        for i, g in ipairs(d.glows) do g:SetAlpha(0.45 + 0.12 * math.sin(t * 7 + i * 1.7) + 0.08 * math.sin(t * 13 + i)) end
        if pt then GuildOS.Perf:Stop("now tab lights", pt) end
    end)
    d:SetScript("OnShow", function()
        for _, k in ipairs(d.halos) do for _, h in ipairs(k) do h.lay(); addBlend(h) end end
    end)
    self.win = d
    return d
end

-- Should the window's dress show now: the dress is on, the Now tab is open, the window not folded.
function NF:OnNowTab()
    local win = _G.GuildOSWindow
    return win and win.activeTab == "home" and not (win.band == "bar") and (not win.content or win.content:IsShown())
end

function NF:Update()
    local on = self:Active()
    for _, e in ipairs(self.entries) do self:UpdateEntry(e, on) end
    local win = _G.GuildOSWindow
    if not win then return end
    if not self.hooked and win.SetActiveTab then
        self.hooked = true
        hooksecurefunc(win, "SetActiveTab", function()
            if GuildOS.Ambience then pcall(GuildOS.Ambience.UpdateWindow, GuildOS.Ambience) else pcall(NF.Update, NF) end
        end)
    end
    local show = on and self:OnNowTab()
    if show and not self.win then pcall(self.BuildWindow, self, win) end
    if self.win then
        self.win:SetShown(show and true or false)
        if self.win.banner then self.win.banner:SetShown(show and true or false) end
        if show then for _, k in ipairs(self.win.halos) do for _, h in ipairs(k) do h.lay(); self.win.addBlend(h) end end end
    end
end
