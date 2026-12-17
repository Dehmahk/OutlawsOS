-- OutlawOS: opening a Marks crate.
-- * The opener sees the whole show: the crate drops in, shakes while its light climbs to the colour of what is
--   inside, bursts, then a band of prizes runs past a mark, fast at first and slower and slower with a tick as each
--   one goes by, and stops on the prize. The prize came from the ledger (Modules/Marks.lua), so the band never
--   decides anything: it only shows it.
-- * Everyone else with OutlawOS sees a small panel when a guildmate opens a crate: the crate shakes, its light climbs
--   to the colour of the prize, it opens and shows what came. Every client works the prize out from the same ledger
--   entry. /outlawos marks crates off hides these panels.
-- Drawn with a plain per-frame update (no animation groups), so it behaves the same on every client.
local GuildOS = _G.GuildOS
if not GuildOS then return end

local CO = {}
GuildOS.CrateOpen = CO

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local floor, min, max, abs, sin, random = math.floor, math.min, math.max, math.abs, math.sin, math.random

local RAR = {
    common = { 0.80, 0.80, 0.80, "Common" }, uncommon = { 0.12, 1.00, 0.00, "Uncommon" },
    rare = { 0.20, 0.55, 1.00, "Rare" }, epic = { 0.72, 0.32, 1.00, "Epic" }, legendary = { 1.00, 0.55, 0.10, "Legendary" },
}
CO.FRAME_INNER = {
    { 0.242, 0.127, 0.768, 0.744 }, { 0.254, 0.193, 0.748, 0.748 }, { 0.236, 0.189, 0.768, 0.742 }, { 0.262, 0.217, 0.738, 0.752 }, { 0.279, 0.264, 0.717, 0.736 } }
local TW = 104        -- width of a tile in the band
local VW = 700        -- width of the band's window
local NTILE = 56      -- prizes in a band
local WIN = 44        -- the one the band stops on

local function now() return GetServerTime and GetServerTime() or time() end
local function clamp(x, a, b) return x < a and a or (x > b and b or x) end
local function easeOut(x, p) x = clamp(x, 0, 1); return 1 - (1 - x) ^ (p or 3) end
local function ver(k) return GuildOS.Marks and GuildOS.Marks[k] end

local function font(fs, size)
    local A = GuildOS.Art
    if A and A.SetSerif then pcall(A.SetSerif, fs, size)
    elseif A and A.RefFont then pcall(A.RefFont, fs, size)
    elseif GuildOS.ApplyFont then GuildOS:ApplyFont(fs, size)
    else fs:SetFont("Fonts\\FRIZQT__.TTF", size, "") end
end
local function text(parent, size, col, just)
    local fs = parent:CreateFontString(nil, "OVERLAY"); font(fs, size)
    col = col or { 1, 0.95, 0.8 }; fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(just or "CENTER")
    fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.95)
    return fs
end
local function setting(k) local d = GuildOS.db; return d and d.settings and d.settings[k] end
local function tone(kind)
    if not PlaySound or setting("quietMode") then return end
    local S = SOUNDKIT or {}
    local id = (kind == "tick" and (S.IG_MAINMENU_OPTION_CHECKBOX_ON or 856))
        or (kind == "open" and (S.IG_CHARACTER_INFO_TAB or 841))
        or (kind == "rare" and (S.LEVELUP or 888))
        or (kind == "good" and (S.IG_QUEST_LIST_COMPLETE or 878))
        or (S.IG_ABILITY_ICON_DROP or 1304)
    pcall(PlaySound, id, "Master")
end

----------------------------------------------------------------------
-- What a prize looks like: { name, rar, tex, wide, rgb, txt, fontPath }
----------------------------------------------------------------------
local WIDE = { sb = 4, sl = 4, bn = 16, st = 8, kb = 2 }
local PAINTED = { kb = true, bd = true, sb = true, bn = true, ps = true, st = true, wr = true, sl = true }
function CO.Visual(prize)
    local M = GuildOS.Marks
    local kind, p1, p2 = tostring(prize or ""):match("^(%a+):(%w+):?(%w*)$")
    local v = { name = M and M:PrizeName(prize) or tostring(prize), rar = "common" }
    if kind == "opt" and M then
        local o = M.OPT_BY[p1 .. ":" .. p2]
        local sd = o and M.OPT_SLOT[o.slot]
        if sd then
            v.rar = M.KeyRarity and M.KeyRarity(p1 .. ":" .. p2) or "common"
            v.sub = sd.label
            if PAINTED[o.slot] then v.tex = MEDIA .. "mk_" .. o.slot .. "_" .. p2 .. ".tga"; v.wide = WIDE[o.slot] or 1
            elseif o.slot == "fo" then v.txt = "Aa"; v.fontPath = type(o.c) == "string" and o.c or nil
            elseif o.slot == "ti" then v.txt = o.name
            elseif o.slot == "sn" then v.txt = "Sound"
            elseif o.slot == "fa" then v.txt = o.name
            elseif type(o.c) == "table" then v.rgb = o.c
            else v.txt = o.name end
        end
    elseif kind == "frame" and M then
        local fr = M.FRAME_BY[p1]
        v.rar = "rare"; v.sub = "Showcase frame"; v.frameRgb = (fr and fr[3]) or { 0.8, 0.8, 0.8 }; v.txt = fr and fr[2] or "Frame"
    elseif kind == "keep" then
        local K = GuildOS.Keepsakes
        local c = K and K.BY_ID[p1]
        if c then v.rar = c.rarity or "common"; v.tex = K.IconTex(c); v.wide = 1; v.sub = "Keepsake" end
    elseif kind == "shards" and M then
        v.rar = p1; v.sub = "You own them all"; v.txt = "+" .. (M.DUPE_SHARDS[p1] or 0); v.name = (M.DUPE_SHARDS[p1] or 0) .. " Shards"
    end
    if not RAR[v.rar] then v.rar = "common" end
    return v
end

-- paint a prize into a small holder: { tex, glow, txt } textures/fontstring made by CO.Holder
function CO.Holder(parent, size)
    local h = { size = size }
    h.glow = parent:CreateTexture(nil, "ARTWORK"); h.glow:SetTexture(MEDIA .. "mt_slot_glow.tga"); h.glow:SetBlendMode("ADD")
    h.tex = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    h.txt = text(parent, 16, { 1, 0.95, 0.8 }, "CENTER")
    h.fill = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    h.edge = {}
    for i = 1, 4 do h.edge[i] = parent:CreateTexture(nil, "ARTWORK", nil, 3) end
    function h:Set(v, cx, cy, s)
        s = s or self.size
        self.glow:Hide(); self.tex:Hide(); self.txt:SetText(""); self.fill:Hide()
        for i = 1, 4 do self.edge[i]:Hide() end
        local r = RAR[v.rar] or RAR.common
        if v.frameRgb then
            -- a Showcase frame: draw the frame itself, a coloured border around a dark window, so you can see which one it is
            local c, w, e = v.frameRgb, s * 0.82, max(4, floor(s / 11))
            local x0, y0 = (cx or 0) - w / 2, (cy or 0) + w / 2
            self.fill:ClearAllPoints(); self.fill:SetPoint("CENTER", parent, "CENTER", cx or 0, cy or 0); self.fill:SetSize(w, w)
            self.fill:SetColorTexture(c[1] * 0.25, c[2] * 0.25, c[3] * 0.25, 0.95); self.fill:Show()
            local E = self.edge
            E[1]:ClearAllPoints(); E[1]:SetPoint("TOPLEFT", parent, "CENTER", x0, y0); E[1]:SetSize(w, e)
            E[2]:ClearAllPoints(); E[2]:SetPoint("BOTTOMLEFT", parent, "CENTER", x0, y0 - w); E[2]:SetSize(w, e)
            E[3]:ClearAllPoints(); E[3]:SetPoint("TOPLEFT", parent, "CENTER", x0, y0); E[3]:SetSize(e, w)
            E[4]:ClearAllPoints(); E[4]:SetPoint("TOPRIGHT", parent, "CENTER", x0 + w, y0); E[4]:SetSize(e, w)
            for i = 1, 4 do E[i]:SetColorTexture(c[1], c[2], c[3], 1); E[i]:Show() end
            self.glow:ClearAllPoints(); self.glow:SetPoint("CENTER", parent, "CENTER", cx or 0, cy or 0)
            self.glow:SetSize(s * 1.2, s * 1.2); self.glow:SetVertexColor(c[1], c[2], c[3], 0.6); self.glow:Show()
        end
        if v.tex then
            local w, hh = s, s
            if (v.wide or 1) > 1 then w = s; hh = max(8, s / v.wide) end
            self.tex:ClearAllPoints(); self.tex:SetPoint("CENTER", parent, "CENTER", cx or 0, cy or 0)
            self.tex:SetTexture(v.tex); self.tex:SetTexCoord(0, 1, 0, 1); self.tex:SetSize(w, hh); self.tex:Show()
        elseif v.rgb then
            self.glow:ClearAllPoints(); self.glow:SetPoint("CENTER", parent, "CENTER", cx or 0, cy or 0)
            self.glow:SetSize(s * 1.1, s * 1.1); self.glow:SetVertexColor(v.rgb[1], v.rgb[2], v.rgb[3], 1); self.glow:Show()
        end
        if v.txt then
            self.txt:ClearAllPoints(); self.txt:SetPoint("CENTER", parent, "CENTER", cx or 0, cy or 0)
            self.txt:SetWidth(s + 20); self.txt:SetText(v.txt)
            font(self.txt, max(11, floor(s / 3.2)))
            if v.fontPath then pcall(self.txt.SetFont, self.txt, v.fontPath, max(14, floor(s / 2.6)), "") end
        end
        return r
    end
    return h
end

----------------------------------------------------------------------
-- The opener's show
----------------------------------------------------------------------
local T = { DROP = 0.8, SHAKE = 2.2, BURST = 2.6, BAND = 9.2, HOLD = 9.8 }
local function pool()
    local M = GuildOS.Marks
    local all = {}
    for t = 1, #M.CRATES do for _, p in ipairs(M:CratePool(t, nil)) do all[#all + 1] = p end end
    return all
end

local function buildMain()
    if CO.main then return CO.main end
    local d = CreateFrame("Button", "OutlawOSCrateOpen", UIParent)
    d:SetAllPoints(UIParent); d:SetFrameStrata("FULLSCREEN_DIALOG"); d:EnableMouse(true); d:Hide()
    d.dim = d:CreateTexture(nil, "BACKGROUND"); d.dim:SetAllPoints(); d.dim:SetColorTexture(0.02, 0.02, 0.05, 0.84)
    d.stage = CreateFrame("Frame", nil, d); d.stage:SetSize(780, 520); d.stage:SetPoint("CENTER", 0, 10)
    local s = d.stage
    d.light = s:CreateTexture(nil, "BACKGROUND", nil, 1); d.light:SetTexture(MEDIA .. "mt_slot_glow.tga"); d.light:SetBlendMode("ADD"); d.light:SetPoint("CENTER", 0, 20); d.light:SetSize(10, 10)
    d.shadow = s:CreateTexture(nil, "BACKGROUND", nil, 2); d.shadow:SetTexture(MEDIA .. "mt_slot_glow.tga"); d.shadow:SetVertexColor(0, 0, 0, 0.8)
    d.crate = s:CreateTexture(nil, "ARTWORK", nil, 3); d.crate:SetSize(200, 200)
    d.crateO = s:CreateTexture(nil, "ARTWORK", nil, 4); d.crateO:SetSize(320, 320); d.crateO:SetAlpha(0)
    d.flash = d:CreateTexture(nil, "OVERLAY"); d.flash:SetAllPoints(); d.flash:SetColorTexture(1, 1, 1, 1); d.flash:SetAlpha(0)
    d.title = text(s, 26, { 1, 0.86, 0.45 }); d.title:SetPoint("TOP", 0, 22)
    d.hint = text(s, 14, { 0.75, 0.72, 0.65 }); d.hint:SetPoint("BOTTOM", 0, -14)
    -- the band
    d.band = CreateFrame("Frame", nil, s); d.band:SetSize(VW, 128); d.band:SetPoint("CENTER", 0, 0); d.band:Hide()
    d.bandBg = d.band:CreateTexture(nil, "BACKGROUND"); d.bandBg:SetPoint("TOPLEFT", -8, 8); d.bandBg:SetPoint("BOTTOMRIGHT", 8, -8); d.bandBg:SetColorTexture(0.05, 0.05, 0.09, 0.96)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 3, 0 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 3, 1 } }) do
        local ln = d.band:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.85, 0.65, 0.28, 0.9); ln:SetHeight(2)
        ln:SetPoint(e[1], d.bandBg, e[1], 0, 0); ln:SetPoint(e[2], d.bandBg, e[2], 0, 0)
    end
    d.tiles = {}
    for i = 1, 11 do
        local t = CreateFrame("Frame", nil, d.band); t:SetSize(TW - 6, 118)
        t.bg = t:CreateTexture(nil, "BACKGROUND"); t.bg:SetAllPoints(); t.bg:SetColorTexture(0.10, 0.10, 0.15, 1)
        t.bar = t:CreateTexture(nil, "ARTWORK"); t.bar:SetHeight(7); t.bar:SetPoint("BOTTOMLEFT"); t.bar:SetPoint("BOTTOMRIGHT")
        t.cell = CreateFrame("Frame", nil, t); t.cell:SetPoint("TOPLEFT", 0, -6); t.cell:SetPoint("BOTTOMRIGHT", 0, 30)
        t.hold = CO.Holder(t.cell, 64)
        t.name = text(t, 11, { 0.92, 0.9, 0.82 }); t.name:SetPoint("BOTTOM", 0, 10); t.name:SetWidth(TW - 12); t.name:SetWordWrap(true); t.name:SetHeight(26)
        d.tiles[i] = t
    end
    d.mark = d.band:CreateTexture(nil, "OVERLAY"); d.mark:SetColorTexture(1, 0.88, 0.4, 1); d.mark:SetWidth(3)
    d.mark:SetPoint("TOP", d.band, "TOP", 0, 12); d.mark:SetPoint("BOTTOM", d.band, "BOTTOM", 0, -12)
    d.fadeL = d.band:CreateTexture(nil, "OVERLAY"); d.fadeL:SetColorTexture(0.02, 0.02, 0.05, 1); d.fadeL:SetPoint("TOPRIGHT", d.band, "TOPLEFT", 0, 12); d.fadeL:SetPoint("BOTTOMRIGHT", d.band, "BOTTOMLEFT", 0, -12); d.fadeL:SetWidth(200)
    d.fadeR = d.band:CreateTexture(nil, "OVERLAY"); d.fadeR:SetColorTexture(0.02, 0.02, 0.05, 1); d.fadeR:SetPoint("TOPLEFT", d.band, "TOPRIGHT", 0, 12); d.fadeR:SetPoint("BOTTOMLEFT", d.band, "BOTTOMRIGHT", 0, -12); d.fadeR:SetWidth(200)
    -- the card that comes out of the band
    -- the reveal card: a painted frame (square picture, the frame fills about 70% of its width) with an empty window and a banner
    local CS = 380
    local c = CreateFrame("Frame", nil, s); c:SetSize(CS, CS); c:SetPoint("CENTER", 0, 40); c:Hide()
    d.card = c
    c.glow = c:CreateTexture(nil, "BACKGROUND", nil, 1); c.glow:SetTexture(MEDIA .. "mt_slot_glow.tga"); c.glow:SetBlendMode("ADD"); c.glow:SetPoint("CENTER", 0, 20); c.glow:SetSize(520, 520)
    c.win = c:CreateTexture(nil, "BACKGROUND", nil, 2); c.win:SetColorTexture(0.05, 0.05, 0.09, 0.97)
    c.art = CreateFrame("Frame", nil, c); c.art:SetSize(200, 150)
    c.hold = CO.Holder(c.art, 130)
    c.frame = c:CreateTexture(nil, "ARTWORK", nil, 5); c.frame:SetAllPoints()
    c.rar = text(c, 15, { 1, 1, 1 })
    c.sub = text(c, 12, { 0.80, 0.76, 0.68 })
    c.name = text(c, 17, { 0.22, 0.12, 0.04 }); c.name:SetShadowOffset(0, 0); c.name:SetWordWrap(false)
    c.CS = CS
    -- buttons
    local function mk(label, x)
        local b = CreateFrame("Button", nil, s); b:SetSize(170, 38); b:SetPoint("BOTTOM", x, 6)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.55, 0.38, 0.1, 1)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.9, 0.5, 0.2)
        b.label = text(b, 16, { 1, 0.95, 0.8 }); b.label:SetPoint("CENTER"); b.label:SetText(label)
        b:Hide(); return b
    end
    d.vouch = CreateFrame("Frame", nil, s); d.vouch:SetSize(380, 34); d.vouch:SetPoint("BOTTOM", 0, 50); d.vouch:Hide()
    d.vouch.bg = d.vouch:CreateTexture(nil, "BACKGROUND"); d.vouch.bg:SetAllPoints(); d.vouch.bg:SetColorTexture(0.45, 0.32, 0.05, 0.96)
    d.vouch.t = text(d.vouch, 14, { 1, 0.9, 0.45 }); d.vouch.t:SetPoint("CENTER")
    d.wear = mk("Wear it", -95); d.close = mk("Close", 95)
    d.close:SetScript("OnClick", function() CO:Finish() end)
    d.wear:SetScript("OnClick", function()
        local M = GuildOS.Marks
        local st = CO.cur
        if M and st and st.prize then
            local kind, p1, p2 = st.prize:match("^(%a+):(%w+):?(%w*)$")
            local ok
            if kind == "opt" then ok = M:SetStyle({ [p1] = p2 })
            elseif kind == "frame" then ok = M:SetFlair({ frame = p1 }) end
            if ok then GuildOS:Print("Worn: " .. (st.v and st.v.name or "your prize") .. ".") end
        end
        CO:Finish()
    end)
    -- shock rings and the announcement (richer crates and rarer prizes get more of both)
    d.rings = {}
    for i = 1, 3 do
        local rg = s:CreateTexture(nil, "OVERLAY", nil, 5); rg:SetTexture(MEDIA .. "mt_slot_glow.tga"); rg:SetBlendMode("ADD"); rg:SetSize(10, 10); rg:SetAlpha(0); rg:Hide()
        d.rings[i] = rg
    end
    d.big = text(s, 46, { 1, 0.9, 0.5 }); d.big:SetPoint("TOP", 0, 70); d.big:SetAlpha(0)
    -- sparks
    d.sparks = {}
    for i = 1, 64 do
        local sp = s:CreateTexture(nil, "OVERLAY", nil, 6); sp:SetTexture(MEDIA .. "mt_slot_glow.tga"); sp:SetBlendMode("ADD"); sp:SetSize(18, 18); sp:Hide(); sp.life, sp.max, sp.x, sp.y, sp.vx, sp.vy = 0, 1, 0, 0, 0, 0
        d.sparks[i] = sp
    end
    d:SetScript("OnClick", function() local c = CO.cur; if c and c.t < c.T.BAND - 0.5 and c.t > c.T.BURST then c.t = c.T.BAND - 0.4 end end)
    d:SetScript("OnUpdate", function(_, dt) CO:Step(dt) end)
    d:SetScript("OnKeyDown", function() end)
    CO.main = d
    return d
end

-- how big a show this opening deserves: 0 (a plain crate, a common find) up to about 3.6 (a Kingpin crate, an epic find)
local function drama(tier, rar)
    return ((tier == 6) and 3 or (tier - 1)) * 0.6 + (({ common = 0, uncommon = 0.3, rare = 0.7, epic = 1.2 })[rar] or 0)
end
CO.Drama = drama

local function burst(d, r, n)
    n = min(n, #d.sparks)
    for i = 1, #d.sparks do
        local sp = d.sparks[i]
        if i <= n then
            local a = random() * 6.2832
            local v = 160 + random() * 360
            sp.vx, sp.vy, sp.x, sp.y, sp.life, sp.max = math.cos(a) * v, math.sin(a) * v, 0, 10, 0, 0.9 + random() * 0.8
            sp:SetVertexColor(r[1], r[2], r[3], 1); sp:Show()
        else sp:Hide() end
    end
end

local function placeBand(d, st, offset)
    local mid = floor((offset + VW / 2) / TW) + 1
    if mid ~= st.lastTick then
        if st.lastTick then tone("tick") end
        st.lastTick = mid
    end
    local first = mid - 5
    for k, t in ipairs(d.tiles) do
        local i = first + (k - 1)
        if i >= 1 and i <= NTILE then
            local x = (i - 1) * TW - offset + TW / 2   -- centre, from the left of the band
            local edge = min(x, VW - x)
            local a = clamp(edge / 60, 0, 1)
            local p = st.strip[i]
            local v = st.vis[p]
            if not v then v = CO.Visual(p); st.vis[p] = v end
            local r = RAR[v.rar] or RAR.common
            t:ClearAllPoints(); t:SetPoint("LEFT", d.band, "LEFT", x - (TW - 6) / 2, 0)
            t.bar:SetColorTexture(r[1], r[2], r[3], 1)
            t.hold:Set(v, 0, 0, 62); t.name:SetText(v.name)
            t:SetAlpha(a); t:Show()
        else t:Hide() end
    end
end

function CO:Play(tier, prize, onDone, gold)
    local M = GuildOS.Marks
    if not (M and M.CRATES[tier] and prize) then if onDone then onDone() end return false end
    local d = buildMain()
    if self.cur then self:Finish(true) end
    local v = CO.Visual(prize)
    -- the strip of prizes: whatever the crates can hold, with the real one in its place
    local all = pool()
    local strip, vis = {}, {}
    for i = 1, NTILE do strip[i] = (#all > 0) and all[random(#all)] or prize end
    strip[WIN] = prize
    local dr = drama(tier, v.rar)
    local TT = { DROP = 0.8 }
    TT.SHAKE = 2.2 + 0.55 * dr                  -- the crate shakes longer
    TT.BURST = TT.SHAKE + 0.4 + 0.08 * dr
    TT.BAND = TT.BURST + 6.6 + 1.1 * dr         -- and the band crawls for longer
    local st = { tier = tier, prize = prize, gold = gold, v = v, t = 0, strip = strip, vis = vis, onDone = onDone, phase = "drop", dr = dr, T = TT,
        target = (WIN - 1) * TW + TW / 2 + random(-40, 40) - VW / 2, r = RAR[v.rar] or RAR.common }
    self.cur = st
    d.crate:SetTexture(MEDIA .. GuildOS.Marks:CrateIcon(tier) .. ".tga"); d.crate:Show(); d.crate:SetAlpha(1); d.shadow:Show()
    d.crateO:SetTexture(MEDIA .. GuildOS.Marks:CrateOpenIcon(tier) .. ".tga"); d.crateO:SetAlpha(0); d.crateO:Show()
    d.title:SetText(M.CRATES[tier].name); d.hint:SetText("Click to skip")
    d.band:Hide(); d.card:Hide(); d.wear:Hide(); d.close:Hide(); d.vouch:Hide(); d.flash:SetAlpha(0)
    d.light:SetSize(10, 10); d.light:SetVertexColor(0.4, 0.55, 1, 0)
    for _, sp in ipairs(d.sparks) do sp:Hide() end
    for _, rg in ipairs(d.rings) do rg:Hide(); rg:SetAlpha(0) end
    d.big:SetAlpha(0); d.stage:ClearAllPoints(); d.stage:SetPoint("CENTER", 0, 10)
    d:Show(); d:Raise()
    tone("open")
    return true
end

-- True while your own crate is still dropping, shaking or spinning: the result card is not up yet. Other pop-ups
-- (a keepsake unlock) wait for it, so they never land on top of the spin.
function CO.Spinning()
    local st = CO.cur
    return (st and st.phase and st.phase ~= "card" and CO.main and CO.main:IsShown()) and true or false
end

function CO:Finish(silent)
    local st = self.cur
    self.cur = nil
    if self.main then self.main:Hide() end
    if st and st.onDone and not silent then pcall(st.onDone) end
end

local function ring(d, i, r, t0, now0, size)
    local rg = d.rings[i]
    local u = (now0 - t0) / 1.1
    if u < 0 or u > 1 then rg:Hide(); return end
    rg:SetVertexColor(r[1], r[2], r[3], 1); rg:SetSize(60 + size * easeOut(u, 2), 60 + size * easeOut(u, 2)); rg:SetAlpha((1 - u) * 0.8); rg:Show()
end
local function rain(d, r, dt, st)
    st.rainT = (st.rainT or 0) - dt
    if st.rainT > 0 then return end
    st.rainT = 0.07
    for _, sp in ipairs(d.sparks) do
        if not sp:IsShown() then
            sp.vx, sp.vy, sp.x, sp.y, sp.life, sp.max = (random() - 0.5) * 60, -40 - random() * 60, (random() - 0.5) * 700, 300, 0, 1.6 + random()
            sp:SetVertexColor(r[1], r[2], r[3], 1); sp:Show()
            return
        end
    end
end

function CO:Step(dt)
    local d, st = self.main, self.cur
    if not (d and st) then return end
    dt = min(dt or 0.016, 0.1)
    st.t = st.t + dt
    local t = st.t
    local r = st.r
    local T, dr = st.T, st.dr or 0
    -- sparks fly
    for _, sp in ipairs(d.sparks) do
        if sp:IsShown() then
            sp.life = sp.life + dt
            if sp.life >= sp.max then sp:Hide() else
                sp.x = sp.x + sp.vx * dt; sp.y = sp.y + sp.vy * dt; sp.vy = sp.vy - 240 * dt
                sp:ClearAllPoints(); sp:SetPoint("CENTER", d.stage, "CENTER", sp.x, sp.y)
                sp:SetAlpha(1 - sp.life / sp.max)
            end
        end
    end
    st.fl = max(0, (st.fl or 0) - dt * 2.2); d.flash:SetAlpha(st.fl)
    if st.flc then d.flash:SetColorTexture(st.flc[1], st.flc[2], st.flc[3], 1) end
    if st.bigT then
        local u = (t - st.bigT) / 0.6
        d.big:SetAlpha(clamp(u, 0, 1) * (1 - clamp((t - st.bigT - 2.6) / 0.8, 0, 1)))
        d.big:ClearAllPoints(); d.big:SetPoint("TOP", 0, 70 - 14 * easeOut(u, 3))
    end
    if st.ringT then for i = 1, 3 do if i <= st.ringN then ring(d, i, r, st.ringT + (i - 1) * 0.22, t, 700 + 260 * i) end end end
    if t < T.DROP then
        -- falls from above and lands with a bounce
        local u = t / T.DROP
        local y
        if u < 0.7 then y = 380 * (1 - (u / 0.7) ^ 2) else local b = (u - 0.7) / 0.3; y = 36 * sin(b * 3.1416) end
        d.crate:ClearAllPoints(); d.crate:SetPoint("CENTER", 0, y - 10)
        d.shadow:ClearAllPoints(); d.shadow:SetPoint("CENTER", 0, -98); d.shadow:SetSize(150 + (1 - clamp(y / 380, 0, 1)) * 60, 34); d.shadow:SetAlpha(1 - clamp(y / 380, 0, 1) * 0.8)
        if st.phase == "drop" and u > 0.68 and not st.landed then
            st.landed = true; tone("tick")
            if dr >= 1.5 then st.fl = 0.25; st.flc = { 1, 1, 1 } end      -- a heavy crate shakes the floor when it lands
        end
        if st.landed and dr >= 1.5 then local k = (1 - clamp((t - T.DROP * 0.68) / 0.25, 0, 1)) * 6; d.stage:ClearAllPoints(); d.stage:SetPoint("CENTER", (random() - 0.5) * k, 10 + (random() - 0.5) * k) end
    elseif t < T.SHAKE then
        -- shakes while its light climbs from blue to the colour of the prize; the bigger the show, the harder it shakes
        local u = (t - T.DROP) / (T.SHAKE - T.DROP)
        local amp = (2 + 9 * u) * (1 + 0.25 * dr)
        d.crate:ClearAllPoints(); d.crate:SetPoint("CENTER", sin(t * 55) * amp, -10 + sin(t * 41) * amp * 0.4)
        if dr >= 1 then local k = u * (1 + dr) * 1.6; d.stage:ClearAllPoints(); d.stage:SetPoint("CENTER", (random() - 0.5) * k, 10 + (random() - 0.5) * k) end
        local cr, cg, cb = 0.4 + (r[1] - 0.4) * u, 0.55 + (r[2] - 0.55) * u, 1 + (r[3] - 1) * u
        local pulse = (dr >= 0.8) and (1 + 0.12 * sin(t * (8 + 4 * u * dr))) or 1
        d.light:SetVertexColor(cr, cg, cb, 0.25 + 0.7 * u); d.light:SetSize((120 + 380 * u) * pulse * (1 + 0.08 * dr), (120 + 380 * u) * pulse * (1 + 0.08 * dr))
        local rate = 6 + floor(dr * 2)
        if floor(t * rate) ~= st.lastShake then st.lastShake = floor(t * rate); if u > 0.3 then tone("tick") end end
        if dr >= 1.2 and u > 0.5 and random() < dr * 0.04 then   -- sparks leak out of the lid
            for _, sp in ipairs(d.sparks) do if not sp:IsShown() then sp.vx, sp.vy, sp.x, sp.y, sp.life, sp.max = (random() - 0.5) * 220, 120 + random() * 200, (random() - 0.5) * 70, 30, 0, 0.7; sp:SetVertexColor(r[1], r[2], r[3], 1); sp:Show() break end end
        end
    elseif t < T.BURST then
        local u = (t - T.SHAKE) / (T.BURST - T.SHAKE)
        d.stage:ClearAllPoints(); d.stage:SetPoint("CENTER", 0, 10)
        d.crate:ClearAllPoints(); d.crate:SetPoint("CENTER", 0, -10 + u * 30)
        d.crate:SetAlpha(1 - u); d.crateO:ClearAllPoints(); d.crateO:SetPoint("CENTER", 0, 10 + u * 20); d.crateO:SetAlpha(u)
        d.light:SetSize(500 + 700 * u, 500 + 700 * u); d.light:SetVertexColor(r[1], r[2], r[3], 1)
        if not st.burst then
            st.burst = true; st.fl = 0.7 + 0.1 * min(dr, 3); st.flc = (dr >= 1) and r or { 1, 1, 1 }; d.flash:SetAlpha(st.fl)
            burst(d, r, floor(26 + 10 * dr)); tone("rare")
            st.ringT, st.ringN = t, (dr >= 2.5 and 3) or (dr >= 1.2 and 2) or (dr >= 0.5 and 1 or 0)
        end
    elseif t < T.BAND then
        if st.phase ~= "band" then
            st.phase = "band"; d.crate:Hide(); d.crateO:Hide(); d.shadow:Hide(); d.band:Show(); d.hint:SetText("Click to skip")
            d.title:SetText("Opening...")
        end
        local u = (t - T.BURST) / (T.BAND - T.BURST)
        -- the band slows to a crawl in the last stretch; on a big opening it creeps the last few tiles one at a time
        local off = st.target * easeOut(u, 4 + min(dr, 3) * 0.5)
        d.light:SetSize(420, 420); d.light:SetAlpha(0.35 + ((dr >= 1.5 and u > 0.85) and 0.25 * sin(t * 14) or 0))
        placeBand(d, st, off)
    else
        if st.phase ~= "card" then
            st.phase = "card"
            placeBand(d, st, st.target)
            d.band:Hide(); d.hint:SetText("")
            local v = st.v
            d.title:SetText(GuildOS.Marks.CRATES[st.tier].name)
            d.card:Show(); d.card.rarStart = t
            local c = d.card
            local ri = ({ common = 1, uncommon = 2, rare = 3, epic = 4 })[v.rar] or 1
            if st.tier == 5 then ri = 5 end
            local nb = CO.FRAME_INNER[ri]
            local S = c.CS
            c.frame:SetTexture(MEDIA .. "mk_cf_" .. ri .. ".tga")
            c.win:ClearAllPoints(); c.win:SetPoint("TOPLEFT", c, "TOPLEFT", nb[1] * S, -nb[2] * S); c.win:SetPoint("BOTTOMRIGHT", c, "TOPLEFT", nb[3] * S, -nb[4] * S)
            local wx, wy, ww, wh = (nb[1] + nb[3]) / 2 * S, nb[2] * S, (nb[3] - nb[1]) * S, (nb[4] - nb[2]) * S
            c.art:ClearAllPoints(); c.art:SetSize(ww - 10, wh * 0.56); c.art:SetPoint("CENTER", c, "TOPLEFT", wx, -(wy + wh * 0.36))
            c.hold:Set(v, 0, 0, min(ww - 40, wh * 0.5))
            c.rar:ClearAllPoints(); c.rar:SetPoint("CENTER", c, "TOPLEFT", wx, -(wy + wh * 0.74)); c.rar:SetText(r[4]); c.rar:SetTextColor(r[1], r[2], r[3])
            c.sub:ClearAllPoints(); c.sub:SetPoint("CENTER", c, "TOPLEFT", wx, -(wy + wh * 0.89)); c.sub:SetWidth(ww - 8); c.sub:SetText(v.sub or "")
            c.name:ClearAllPoints(); c.name:SetPoint("CENTER", c, "TOPLEFT", wx, -((nb[4] + 0.93) / 2 * S + 1)); c.name:SetWidth(ww - 20); font(c.name, #v.name > 22 and 12 or (#v.name > 17 and 14 or 17)); c.name:SetText(v.name)
            c.glow:SetVertexColor(r[1], r[2], r[3], 0.9)
            d.light:SetVertexColor(r[1], r[2], r[3], 0.7); d.light:SetSize(760 + 80 * min(dr, 3), 760 + 80 * min(dr, 3))
            st.fl = 0.4 + 0.1 * min(dr, 3); st.flc = (dr >= 1) and r or { 1, 1, 1 }; d.flash:SetAlpha(st.fl); burst(d, r, floor(26 + 10 * dr))
            st.ringT, st.ringN = t, (dr >= 2.5 and 3) or (dr >= 1.2 and 2) or (dr >= 0.5 and 1 or 0)
            tone(st.v.rar == "epic" and "rare" or "good")
            if dr >= 2 and C_Timer and C_Timer.After then C_Timer.After(0.35, function() tone("rare") end); C_Timer.After(0.8, function() tone("good") end) end
            -- a call-out for the finds worth it
            local call = (st.v.rar == "epic" and "EPIC FIND!") or (st.v.rar == "rare" and dr >= 1.3 and "RARE FIND!") or nil
            if st.tier == 5 and call then call = "KINGPIN HAUL!" end
            if call then d.big:SetText(call); d.big:SetTextColor(r[1], r[2], r[3]); st.bigT = t end
            d.close:Show()
            local shn = (GuildOS.Marks.ShardsFor and not st.test) and GuildOS.Marks:ShardsFor(st.tier) or 0
            if (st.gold and st.gold > 0) or shn > 0 then
                d.vouch:Show()
                d.vouch.t:SetText(((st.gold and st.gold > 0) and ("+ " .. GuildOS.Marks:GoldText(st.gold) .. " Guild Bank voucher - show an officer") or "")
                    .. (shn > 0 and (((st.gold and st.gold > 0) and "   |   " or "") .. "+" .. shn .. " Shards") or ""))
                if st.gold and st.gold >= 1000 then burst(d, { 1, 0.85, 0.3 }, 26); tone("rare") end
            end
            local kind = st.prize:match("^(%a+):")
            d.wear:SetShown(kind == "opt" or kind == "frame")
            if kind == "opt" or kind == "frame" then d.close:ClearAllPoints(); d.close:SetPoint("BOTTOM", 95, 6) else d.close:ClearAllPoints(); d.close:SetPoint("BOTTOM", 0, 6) end
        end
        local u = clamp((t - T.BAND) / 0.5, 0, 1)
        d.card:SetAlpha(u); d.card:SetScale(0.85 + 0.15 * easeOut(u, 3))
        if dr >= 2 and t < T.BAND + 4 then rain(d, r, dt, st) end    -- a shower of sparks on the best finds
    end
end

----------------------------------------------------------------------
-- What the rest of the guild sees
----------------------------------------------------------------------
local function buildWatch()
    if CO.watch then return CO.watch end
    local w = CreateFrame("Button", "OutlawOSCrateWatch", UIParent)
    w:SetSize(330, 100); w:SetFrameStrata("HIGH"); w:SetPoint("TOP", UIParent, "TOP", 0, -80); w:Hide()
    w.bg = w:CreateTexture(nil, "BACKGROUND"); w.bg:SetAllPoints(); w.bg:SetColorTexture(0.04, 0.04, 0.08, 0.92)
    w.edge = {}
    for i, a in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = w:CreateTexture(nil, "BORDER"); e:SetPoint(a[1]); e:SetPoint(a[2])
        if a[3] then e:SetHeight(2) else e:SetWidth(2) end
        e:SetColorTexture(0.85, 0.65, 0.28, 1); w.edge[i] = e
    end
    w.light = w:CreateTexture(nil, "ARTWORK"); w.light:SetTexture(MEDIA .. "mt_slot_glow.tga"); w.light:SetBlendMode("ADD"); w.light:SetPoint("CENTER", w, "LEFT", 52, 0); w.light:SetSize(80, 80)
    w.crate = w:CreateTexture(nil, "ARTWORK", nil, 2); w.crate:SetSize(76, 76); w.crate:SetPoint("CENTER", w, "LEFT", 52, 0)
    w.cell = CreateFrame("Frame", nil, w); w.cell:SetSize(76, 76); w.cell:SetPoint("CENTER", w, "LEFT", 52, 0)
    w.hold = CO.Holder(w.cell, 60)
    w.head = text(w, 14, { 1, 0.86, 0.45 }, "LEFT"); w.head:SetPoint("TOPLEFT", 100, -14); w.head:SetWidth(218)
    w.gold = text(w, 13, { 1, 0.85, 0.3 }, "LEFT"); w.gold:SetPoint("BOTTOMLEFT", 100, 8); w.gold:SetWidth(218)
    w.line = text(w, 15, { 1, 0.95, 0.8 }, "LEFT"); w.line:SetPoint("TOPLEFT", w.head, "BOTTOMLEFT", 0, -8); w.line:SetWidth(218); w.line:SetWordWrap(true); w.line:SetHeight(38)
    w:SetScript("OnClick", function() CO.wcur = nil; w:Hide() end)
    w:SetScript("OnUpdate", function(_, dt) CO:WatchStep(dt) end)
    CO.watch = w
    return w
end

-- The guild panel stays away from raids, dungeons and other instances, and from combat.
function CO.Busy()
    if setting("quietMode") then return true end   -- Quiet mode: no guild pop-ups at all
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if InCombatLockdown and InCombatLockdown() then return true end
    if IsInInstance then
        local inst = IsInInstance()
        if inst then return true end
    end
    return false
end

function CO:Watch(who, tier, prize, gold, force)
    local M = GuildOS.Marks
    if not (M and M.CRATES[tier] and prize) then return end
    if GuildOS.db and GuildOS.db.settings and GuildOS.db.settings.marksCratesOff then return end
    if CO.Busy() then return end
    -- guildmates' openings only show for Epic or better, or a gold voucher: the rest would be spam
    if not force and not gold and (M.RARITY_RANK[M:PrizeRarity(prize)] or 1) < M.RARITY_RANK.epic then return end
    self.q = self.q or {}
    if #self.q >= 4 then return end   -- a burst past four is skipped
    self.q[#self.q + 1] = { who = who, tier = tier, prize = prize, gold = gold }
    buildWatch()
    if not self.wcur then self:WatchNext() end
end

local WT_SHAKE_SKIP = 2.4   -- Reduce motion: the pop-up starts when the crate opens, with no shaking (WT.SHAKE)
function CO:WatchNext()
    local w = self.watch
    local nx = self.q and table.remove(self.q, 1)
    if not (w and nx) then self.wcur = nil; if w then w:Hide() end return end
    local M = GuildOS.Marks
    local v = CO.Visual(nx.prize)
    self.wcur = { t = setting("reduceMotion") and WT_SHAKE_SKIP or 0, who = nx.who, tier = nx.tier, prize = nx.prize, gold = nx.gold, v = v, r = RAR[v.rar] or RAR.common, dr = CO.Drama(nx.tier, v.rar) }
    w.crate:SetTexture(MEDIA .. GuildOS.Marks:CrateIcon(nx.tier) .. ".tga"); w.crate:SetAlpha(1); w.crate:Show()
    w.cell:SetAlpha(0); w.light:SetVertexColor(0.4, 0.55, 1, 0.3)
    w.head:SetText(nx.who .. " opens a " .. M.CRATES[nx.tier].name:lower())
    w.line:SetText(""); w.gold:SetText("")
    w:SetAlpha(0); w:Show()
end

local WT = { IN = 0.4, SHAKE = 2.4, OPEN = 2.9, SHOW = 6.6, OUT = 7.2 }   -- stretched a little for a richer crate in WatchStep
function CO:WatchStep(dt)
    local w, c = self.watch, self.wcur
    if not (w and c) then return end
    if CO.Busy() then self.q = {}; self.wcur = nil; w:Hide(); return end
    dt = min(dt or 0.016, 0.1)
    local waiting = self.q and #self.q or 0
    if setting("crateFast") then dt = dt * 1.8 end   -- the "faster guild crate pop-ups" setting
    if waiting > 0 then dt = dt * (1 + 0.4 * min(waiting, 5)) end   -- up to 3x as fast when several are waiting
    c.t = c.t + dt
    local t, r = c.t, c.r
    if t < WT.IN then w:SetAlpha(t / WT.IN)
    elseif t < WT.SHAKE then
        w:SetAlpha(1)
        local u = (t - WT.IN) / (WT.SHAKE - WT.IN)
        local amp = (1 + 5 * u) * (1 + 0.3 * (c.dr or 0))
        w.crate:ClearAllPoints(); w.crate:SetPoint("CENTER", w, "LEFT", 52 + sin(t * 50) * amp, sin(t * 37) * amp * 0.4)
        w.light:SetVertexColor(0.4 + (r[1] - 0.4) * u, 0.55 + (r[2] - 0.55) * u, 1 + (r[3] - 1) * u, 0.3 + 0.7 * u)
        w.light:SetSize((80 + 60 * u) * (1 + 0.15 * (c.dr or 0)), (80 + 60 * u) * (1 + 0.15 * (c.dr or 0)))
        if floor(t * 5) ~= c.tk and u > 0.4 then c.tk = floor(t * 5); tone("tick") end
    elseif t < WT.OPEN then
        local u = (t - WT.SHAKE) / (WT.OPEN - WT.SHAKE)
        w.crate:SetAlpha(1 - u); w.light:SetSize((140 + 100 * u) * (1 + 0.2 * (c.dr or 0)), (140 + 100 * u) * (1 + 0.2 * (c.dr or 0))); w.cell:SetAlpha(u)
        if not c.opened then
            c.opened = true; c.v = c.v or CO.Visual(c.prize)
            w.crate:SetTexture(MEDIA .. GuildOS.Marks:CrateOpenIcon(c.tier) .. ".tga")
            w.hold:Set(c.v, 0, 0, 60)
            tone(c.v.rar == "epic" and "rare" or "good")
            for _, e in ipairs(w.edge) do e:SetColorTexture(r[1], r[2], r[3], 1) end
            if c.gold and c.gold > 0 then w.gold:SetText("+ " .. GuildOS.Marks:GoldText(c.gold) .. " Guild Bank voucher") end
            w.line:SetText("|cff" .. string.format("%02x%02x%02x", r[1] * 255, r[2] * 255, r[3] * 255) .. c.v.name .. "|r |cffd0d0d0(" .. ((tostring(c.v.rar or "common")):gsub("^%l", string.upper)) .. ")|r")   -- the rarity in words too, for colour-blind players
        end
    elseif t < WT.SHOW then
        w.crate:SetAlpha(0); w.cell:SetAlpha(1); w.light:SetSize(140 + 14 * sin(t * 3), 140 + 14 * sin(t * 3))
    elseif t < WT.OUT then
        w:SetAlpha(1 - (t - WT.SHOW) / (WT.OUT - WT.SHOW))
    else
        for _, e in ipairs(w.edge) do e:SetColorTexture(0.85, 0.65, 0.28, 1) end
        w:Hide(); self.wcur = nil
        self:WatchNext()
    end
end

function CO:Test(tier)   -- /outlawos marks crates test
    local M = GuildOS.Marks
    if not M then return end
    local all = M:CratePool(tier or 2, nil)
    if #all == 0 then return end
    self:Watch(M:Proper(M:MyFam() or "You"), tier or 2, all[random(#all)], nil, true)
end
