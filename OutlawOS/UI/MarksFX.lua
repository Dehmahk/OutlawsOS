-- OutlawOS: what bought Marks styles look like. Drawing helpers shared by My Toon, the Member card, the Showcase
-- and the Marks window. Nothing here changes any data: it reads GuildOS.Marks and paints.
local GuildOS = _G.GuildOS
if not GuildOS then return end

local X = {}
GuildOS.MarksFX = X
X.unwrapped = {}   -- wrapped gifts I clicked open this session: [owner:id] = true

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local function MK() return GuildOS.Marks end

-- A picture from the shop art sheet.
function X.Art(tex, key)
    local a = GuildOS.ShopArt and GuildOS.ShopArt[key]
    if not a then tex:SetColorTexture(0.2, 0.15, 0.08, 0.8); return false end
    tex:SetTexture(MEDIA .. a[5] .. ".tga")
    tex:SetTexCoord(0, a[1] / a[3], 0, a[2] / a[4])
    return true
end

local function rgb(c, alpha) return c[1], c[2], c[3], alpha or 1 end

-- The painted pieces for bought styles: Media/mk_<kind>_<id>.tga. Returns the path, or nil when that option is not worn.
local function piece(fx, slot, kind)
    local id = fx and fx[slot]
    local M = MK()
    if id and M and M.OPT_BY and M.OPT_BY[slot .. ":" .. id] then return MEDIA .. "mk_" .. kind .. "_" .. id .. ".tga" end
end

local function colors(who, slot)
    local M = MK()
    if not M then return nil end
    local ok, c, v = pcall(M.OptRGB, M, who, slot)
    if ok then return c, v end
end

-- A pulse on a frame: shimmer, glow pulse or flicker.
local function animate(frame, tex, kind)
    if not (frame and frame.CreateAnimationGroup) then return end
    if frame.fxKind == kind then return end
    if frame.fxAnim then pcall(function() frame.fxAnim:Stop() end); frame.fxAnim = nil end
    frame.fxKind = kind
    if not kind then frame:SetAlpha(1); if tex.fxGlow then tex.fxGlow:Hide() end return end
    pcall(function()
        local target = frame
        if kind == "glow" and tex.fxGlow then tex.fxGlow:Show(); target = frame.fxGlowFrame or frame end
        local ag = target:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local an = ag:CreateAnimation("Alpha")
        local from, to, dur = 1, 0.62, 1.5
        if kind == "glow" then from, to, dur = 1, 0.25, 1.1 elseif kind == "flicker" then from, to, dur = 1, 0.55, 0.22 end
        if an.SetFromAlpha then an:SetFromAlpha(from); an:SetToAlpha(to) elseif an.SetChange then an:SetChange(to - from) end
        an:SetDuration(dur); an:SetSmoothing("IN_OUT")
        ag:Play()
        frame.fxAnim = ag
    end)
end

----------------------------------------------------------------------
-- A header: frame ring, backdrop, banner, name glow, title, cheers, badge
----------------------------------------------------------------------
-- host: the card; anchor: the portrait (or any frame the picture sits in); pw, ph: the picture's size.
-- opts.fs(size, colour): makes a FontString on the host.
function X.New(host, anchor, pw, ph, opts)
    local s = { host = host, anchor = anchor, pw = pw, ph = ph }
    s.bdT = host:CreateTexture(nil, "ARTWORK", nil, 2); s.bdB = host:CreateTexture(nil, "ARTWORK", nil, 2)
    s.bdT:Hide(); s.bdB:Hide()
    s.ring = CreateFrame("Frame", nil, host)
    s.ring:SetFrameLevel(host:GetFrameLevel() + 6); s.ring:Hide()
    s.rtex = s.ring:CreateTexture(nil, "OVERLAY"); s.rtex:SetAllPoints()
    s.glowFrame = CreateFrame("Frame", nil, s.ring); s.glowFrame:SetAllPoints(); s.glowFrame:SetFrameLevel(s.ring:GetFrameLevel() + 1)
    s.rtex.fxGlow = s.glowFrame:CreateTexture(nil, "OVERLAY"); s.rtex.fxGlow:SetAllPoints(); s.rtex.fxGlow:SetBlendMode("ADD"); s.rtex.fxGlow:Hide()
    s.ring.fxGlowFrame = s.glowFrame
    s.banner = host:CreateTexture(nil, "ARTWORK", nil, 3); s.banner:SetHeight(12)
    s.banner:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -7); s.banner:SetPoint("TOPRIGHT", host, "TOPRIGHT", -8, -7); s.banner:Hide()
    s.glow = host:CreateTexture(nil, "BACKGROUND", nil, 3); s.glow:SetTexture(MEDIA .. "mk_ng_halo.tga"); s.glow:SetBlendMode("ADD"); s.glow:Hide()
    local fs = opts and opts.fs
    if fs then
        s.title = fs(opts.titleSize or 20, { 0.98, 0.86, 0.58 })
        s.cheers = fs(opts.cheerSize or 15, { 0.86, 0.80, 0.66 })
        s.badgeFS = fs(opts.badgeSize or 15, { 0.86, 0.80, 0.66 })
    end
    s.badgeTex = host:CreateTexture(nil, "ARTWORK", nil, 4); s.badgeTex:SetSize(22, 22); s.badgeTex:Hide()
    return s
end

local BADGE_ART = { gold = "mk_medal_gold", silver = "mk_medal_silver", bronze = "mk_medal_bronze" }

-- who: member name. nameFS: the name's FontString. def: the colour the name wears when none is bought.
function X.Paint(s, who, nameFS, def)
    local M = MK()
    if not (s and M) then return end
    local okf, fx = pcall(M.FlairOf, M, who)
    fx = okf and fx or {}
    -- frame ring
    local art = fx.frame and M.FRAME_BY and M.FRAME_BY[fx.frame] and GuildOS.ShopArt and GuildOS.ShopArt["mk_fr_" .. fx.frame]
    if art then
        s.ring:ClearAllPoints(); s.ring:SetPoint("CENTER", s.anchor, "CENTER", 0, 0)
        s.ring:SetSize(s.pw / 0.78, s.ph / 0.81)
        X.Art(s.rtex, "mk_fr_" .. fx.frame)
        s.rtex.fxGlow:SetTexture(s.rtex:GetTexture()); s.rtex.fxGlow:SetTexCoord(0, art[1] / art[3], 0, art[2] / art[4])
        s.ring:Show()
        local fa = fx.fa and M.OPT_BY["fa:" .. fx.fa] and fx.fa or nil
        animate(s.ring, s.rtex, fa)
    else
        s.ring:Hide(); animate(s.ring, s.rtex, nil)
    end
    -- backdrop behind the picture
    local bdp = piece(fx, "bd", "bd")
    if bdp then
        s.bdT:ClearAllPoints(); s.bdT:SetPoint("TOPLEFT", s.anchor, "TOPLEFT", 1, -1); s.bdT:SetPoint("BOTTOMRIGHT", s.anchor, "BOTTOMRIGHT", -1, 1)
        s.bdT:SetTexture(bdp); s.bdT:SetTexCoord(0, 1, 0, 1); s.bdT:SetVertexColor(1, 1, 1, 1); s.bdT:Show(); s.bdB:Hide()
    else s.bdT:Hide(); s.bdB:Hide() end
    -- banner
    local bnp = piece(fx, "bn", "bn")
    if bnp then s.banner:SetTexture(bnp); s.banner:SetTexCoord(0, 1, 0, 1); s.banner:SetVertexColor(1, 1, 1, 1); s.banner:Show() else s.banner:Hide() end
    -- name font (the original is remembered and put back when the font is removed)
    if nameFS and nameFS.GetFont then
        if not nameFS.fxFont then local p, sz, fl = nameFS:GetFont(); nameFS.fxFont = { p, sz, fl } end
        local o = fx.fo and M.OPT_BY and M.OPT_BY["fo:" .. fx.fo]
        local of = nameFS.fxFont
        if of and of[1] then
            local want = (o and o.c) or of[1]
            if nameFS.fxCur ~= want then
                local ok = pcall(nameFS.SetFont, nameFS, want, of[2], of[3])
                if not ok then pcall(nameFS.SetFont, nameFS, of[1], of[2], of[3]); want = of[1] end
                nameFS.fxCur = want
            end
        end
    end
    -- name colour and glow
    local nc = (function() local ok, r, g, b = pcall(M.NameRGB, M, who); if ok and r then return { r, g, b } end end)()
    local c = nc or def
    if nameFS and c then nameFS:SetTextColor(c[1], c[2], c[3]) end
    local ng = colors(who, "ng")
    if ng and nameFS then
        -- a soft glow that hugs the name: centred on the words, a little wider than them, not a long streak
        local sw = tonumber(nameFS.GetStringWidth and nameFS:GetStringWidth()) or 160
        local sh = tonumber(nameFS.GetStringHeight and nameFS:GetStringHeight()) or 30
        local goalOnly = false
        pcall(function() local fxo = MK():FlairOf(who); local own = MK():Calc().fam[MK():Fam(who) or ""]; goalOnly = fxo and fxo.ng == "goal" and not (own and own.fx and own.fx.ng) end)
        s.glow:ClearAllPoints(); s.glow:SetPoint("CENTER", nameFS, "LEFT", sw / 2, 0); s.glow:SetSize(sw + 56, math.max(sh + 16, 36))
        s.glow:SetVertexColor(ng[1], ng[2], ng[3], goalOnly and 0.45 or 0.75); s.glow:Show()
    else s.glow:Hide() end
    -- title
    if s.title then
        local t = M:TitleOf(who)
        if t and t ~= "" and nameFS then
            s.title:ClearAllPoints(); s.title:SetPoint("BOTTOMLEFT", nameFS, "BOTTOMRIGHT", 4, 4)
            s.title:SetText(", " .. t); s.title:Show()
        else s.title:SetText(""); s.title:Hide() end
    end
    -- cheers from the last day
    if s.cheers then
        local list = M:CheersFor(who)
        local parts = {}
        for i = 1, math.min(3, #list) do parts[#parts + 1] = "|cffffd070" .. list[i].from .. "|r: " .. list[i].text end
        s.cheers:SetText(#parts > 0 and ("Cheers today  " .. table.concat(parts, "   ")) or "")
    end
    -- the collector badge
    local bname, tier = M:Badge(who)
    if s.badgeTex then
        if bname and BADGE_ART[tier] then X.Art(s.badgeTex, BADGE_ART[tier]); s.badgeTex:Show(); if s.badgeFS then s.badgeFS:SetText(bname) end
        else s.badgeTex:Hide(); if s.badgeFS then s.badgeFS:SetText("") end end
    end
end

----------------------------------------------------------------------
-- The Showcase: backdrop, pedestal skin and glow, nameplate, wrapping, stand, caption
----------------------------------------------------------------------
-- A backdrop behind the pedestals of a card. inset: how far inside the card it sits.
function X.ShowBack(card, who, l, t, r, b)
    if not card.fxBackT then
        card.fxBackT = card:CreateTexture(nil, "BORDER"); card.fxBackB = card:CreateTexture(nil, "BORDER")
    end
    local okf, fx = pcall(MK().FlairOf, MK(), who)
    local p = okf and piece(fx, "sb", "sb")
    if not p then card.fxBackT:Hide(); card.fxBackB:Hide(); return end
    card.fxBackT:ClearAllPoints(); card.fxBackT:SetPoint("TOPLEFT", card, "TOPLEFT", l, -t); card.fxBackT:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -r, b)
    card.fxBackT:SetTexture(p); card.fxBackT:SetTexCoord(0, 1, 0, 1); card.fxBackT:SetVertexColor(1, 1, 1, 1)
    card.fxBackT:Show(); card.fxBackB:Hide()
end
-- shelf lighting: a soft coloured wash across the shelves (placeholder glow until painted art is added)
function X.ShelfLight(card, who, l, t, r, b)
    if not card.fxLight then
        card.fxLight = card:CreateTexture(nil, "ARTWORK", nil, 1); card.fxLight:SetBlendMode("ADD")
        card.fxWash = card:CreateTexture(nil, "ARTWORK", nil, 0); card.fxWash:SetBlendMode("ADD"); card.fxWash:SetColorTexture(1, 1, 1, 1)
    end
    local M = MK()
    local ok, fx = pcall(M.FlairOf, M, who)
    local o = ok and fx and fx.sl and M.OPT_BY["sl:" .. fx.sl]
    if not (o and o.c) then card.fxLight:Hide(); card.fxWash:Hide(); if card.fxLight2 then card.fxLight2:Hide() end return end
    card.fxWash:ClearAllPoints(); card.fxWash:SetPoint("TOPLEFT", card, "TOPLEFT", l, -t); card.fxWash:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -r, b)
    card.fxWash:SetVertexColor(o.c[1] * 0.16, o.c[2] * 0.16, o.c[3] * 0.16, 1); card.fxWash:Show()
    card.fxLight:SetTexture(MEDIA .. "mk_sl_" .. fx.sl .. ".tga"); card.fxLight:SetTexCoord(0, 1, 0, 1)
    card.fxLight:ClearAllPoints(); card.fxLight:SetPoint("TOPLEFT", card, "TOPLEFT", l, -t); card.fxLight:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -r, b)
    card.fxLight:SetVertexColor(1, 1, 1, 1); card.fxLight:Show()
    -- a second pass of the same light doubles it: the painted lights were too faint against the backdrops
    if not card.fxLight2 then card.fxLight2 = card:CreateTexture(nil, "ARTWORK", nil, 2); card.fxLight2:SetBlendMode("ADD") end
    card.fxLight2:SetTexture(MEDIA .. "mk_sl_" .. fx.sl .. ".tga"); card.fxLight2:SetTexCoord(0, 1, 0, 1)
    card.fxLight2:ClearAllPoints(); card.fxLight2:SetPoint("TOPLEFT", card, "TOPLEFT", l, -t); card.fxLight2:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -r, b)
    card.fxLight2:SetVertexColor(1, 1, 1, 0.7); card.fxLight2:Show()
end

-- One pedestal. peg needs .base and .icon textures. pinned: a keepsake sits on it. at: when I got it.
-- returns true when the pedestal shows a wrapped gift (the pinned icon is hidden).
function X.Peg(peg, who, i, pinned, at, mine, repaint, tintBase)
    local M = MK()
    if not M then return false end
    -- skin
    local fx0 = M:FlairOf(who)
    local skin = (tintBase ~= false and pinned) and piece(fx0, "ps", "ps") or nil
    if skin then
        if not peg.fxSkinned then
            peg.fxIconPt = { peg.icon:GetPoint() }
        end
        -- The painted pedestal is a square picture. The layout has just sized the plain base: use that as a guide,
        -- but never more than fits inside the peg, and keep the keepsake sitting on the top surface.
        local pw0, ph0 = peg:GetWidth() or 76, peg:GetHeight() or 78
        local bw0, bh0 = peg.base:GetSize()
        local ref = (bw0 and bh0 and bh0 >= bw0 * 0.6) and bw0 or pw0
        local w = math.max(40, math.min(ref * 0.78, pw0 * 0.95, ph0 / 1.3))
        local lift = (ph0 > 110) and 26 or 4
        peg.base:SetTexture(skin); peg.base:SetTexCoord(0, 1, 0, 1); peg.base:SetVertexColor(1, 1, 1)
        peg.base:ClearAllPoints(); peg.base:SetPoint("BOTTOM", peg, "BOTTOM", 0, lift); peg.base:SetSize(w, w)
        peg.icon:ClearAllPoints(); peg.icon:SetPoint("BOTTOM", peg.base, "BOTTOM", 0, w * 0.60)
        peg.fxSkinned = true
    else
        peg.base:SetVertexColor(1, 1, 1)
        if peg.fxSkinned then
            peg.fxSkinned = nil
            -- put the picture back, unless the window already placed it again this time
            local pt, rel = peg.icon:GetPoint()
            local p = peg.fxIconPt
            if pt == "BOTTOM" and rel == peg.base and p and p[1] then peg.icon:ClearAllPoints(); peg.icon:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        end
    end
    -- glow
    if not peg.fxGlow then
        peg.fxGlow = peg:CreateTexture(nil, "ARTWORK", nil, 1); peg.fxGlow:SetTexture(MEDIA .. "mt_slot_glow.tga"); peg.fxGlow:SetBlendMode("ADD")
    end
    local pg = colors(who, "pg")
    if pg and pinned then
        peg.fxGlow:ClearAllPoints(); peg.fxGlow:SetPoint("CENTER", peg.icon, "CENTER", 0, -4); peg.fxGlow:SetSize(120, 120)
        peg.fxGlow:SetVertexColor(pg[1], pg[2], pg[3], 0.9); peg.fxGlow:Show()
    else peg.fxGlow:Hide() end
    -- nameplate
    if not peg.fxPlate then
        peg.fxPlate = peg:CreateTexture(nil, "OVERLAY"); peg.fxPlate:SetColorTexture(0.62, 0.45, 0.16, 0.95)
        peg.fxPlateFS = peg:CreateFontString(nil, "OVERLAY")
        if GuildOS.Art and GuildOS.Art.RefFont then pcall(GuildOS.Art.RefFont, peg.fxPlateFS, 11) elseif GuildOS.ApplyFont then GuildOS:ApplyFont(peg.fxPlateFS, 11) end
        peg.fxPlateFS:SetTextColor(0.15, 0.09, 0.02)
        peg.fxPlate:SetPoint("BOTTOMLEFT", peg, "BOTTOMLEFT", 8, 1); peg.fxPlate:SetPoint("BOTTOMRIGHT", peg, "BOTTOMRIGHT", -8, 1); peg.fxPlate:SetHeight(14)
        peg.fxPlateFS:SetPoint("CENTER", peg.fxPlate, "CENTER", 0, 0)
    end
    local fx = M:FlairOf(who)
    if fx.np == "1" and pinned and at then
        peg.fxPlateFS:SetText(date("%b %d, %Y", at)); peg.fxPlate:Show(); peg.fxPlateFS:Show()
    else peg.fxPlate:Hide(); peg.fxPlateFS:Hide() end
    -- wrapping: the first pedestal
    if not peg.fxWrap then
        peg.fxWrap = peg:CreateTexture(nil, "OVERLAY", nil, 2)
        peg.fxWrap:SetPoint("CENTER", peg.icon, "CENTER", 0, 0)
    end
    local wrapped = false
    peg.fxWrapKey, peg.fxRepaint = nil, nil
    local wr = fx.wr
    if wr and pinned and i == 1 and M.OPT_BY["wr:" .. wr] then
        peg.fxWrap:SetTexture(MEDIA .. "mk_wr_" .. wr .. ".tga"); peg.fxWrap:SetTexCoord(0, 1, 0, 1)
        local key = tostring(who) .. ":" .. i
        if mine then
            peg.fxWrap:SetSize(26, 26); peg.fxWrap:ClearAllPoints(); peg.fxWrap:SetPoint("TOPRIGHT", peg.icon, "TOPRIGHT", 8, 6); peg.fxWrap:Show()
        elseif not X.unwrapped[key] then
            local sz = math.max(30, (peg.icon:GetWidth() or 44) * 1.2)
            peg.fxWrap:SetSize(sz, sz); peg.fxWrap:ClearAllPoints(); peg.fxWrap:SetPoint("CENTER", peg.icon, "CENTER", 0, 0); peg.fxWrap:Show()
            peg.icon:Hide(); wrapped = true
            peg.fxWrapKey, peg.fxRepaint = key, repaint
        else peg.fxWrap:Hide() end
    else peg.fxWrap:Hide() end
    return wrapped
end

-- A click on a pedestal that shows a wrapped gift opens it (for this session).
function X.Unwrap(peg)
    if peg and peg.fxWrapKey and not X.unwrapped[peg.fxWrapKey] then
        X.unwrapped[peg.fxWrapKey] = true
        if peg.fxRepaint then peg.fxRepaint() end
        return true
    end
end

-- The plate under a Showcase and its caption. have/total: collection numbers.
function X.Stand(card, who, have, total, x, y, w)
    local M = MK()
    if not M then return end
    if not card.fxStand then
        card.fxStand = card:CreateTexture(nil, "ARTWORK"); card.fxStand:SetHeight(36)
        card.fxStandFS = card:CreateFontString(nil, "OVERLAY")
        if GuildOS.Art and GuildOS.Art.RefFont then pcall(GuildOS.Art.RefFont, card.fxStandFS, 13) elseif GuildOS.ApplyFont then GuildOS:ApplyFont(card.fxStandFS, 13) end
        card.fxCap = card:CreateFontString(nil, "OVERLAY")
        if GuildOS.Art and GuildOS.Art.RefFont then pcall(GuildOS.Art.RefFont, card.fxCap, 14) elseif GuildOS.ApplyFont then GuildOS:ApplyFont(card.fxCap, 14) end
    end
    local okf, fx1 = pcall(M.FlairOf, M, who)
    local st = okf and piece(fx1, "st", "st")
    if st then
        card.fxStand:ClearAllPoints(); card.fxStand:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", x, y); card.fxStand:SetWidth(w)
        card.fxStand:SetTexture(st); card.fxStand:SetTexCoord(0, 1, 0, 1); card.fxStand:SetVertexColor(1, 1, 1, 1)
        card.fxStandFS:ClearAllPoints(); card.fxStandFS:SetPoint("CENTER", card.fxStand, "CENTER", 0, 0)
        if fx1.st == "marble" or fx1.st == "silver" or fx1.st == "gilded" or fx1.st == "ice" then card.fxStandFS:SetTextColor(0.14, 0.10, 0.05) else card.fxStandFS:SetTextColor(0.99, 0.93, 0.76) end
        card.fxStandFS:SetText("Collection  " .. tostring(have or 0) .. " of " .. tostring(total or 0))
        card.fxStand:Show(); card.fxStandFS:Show()
    else card.fxStand:Hide(); card.fxStandFS:Hide() end
    local cp = M:FlairOf(who).cp
    if cp and cp ~= "" then
        card.fxCap:ClearAllPoints(); card.fxCap:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", x, y + (st and 42 or 0)); card.fxCap:SetWidth(w)
        card.fxCap:SetJustifyH("CENTER"); card.fxCap:SetTextColor(0.28, 0.17, 0.07); card.fxCap:SetText("\"" .. cp .. "\""); card.fxCap:Show()
    else card.fxCap:Hide() end
end
