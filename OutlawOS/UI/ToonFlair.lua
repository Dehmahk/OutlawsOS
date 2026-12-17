----------------------------------------------------------------------
-- OutlawOS - Toon flair (2.05.00)
-- Draws the Shop's "profile" items on My Toon and on the Member Details card: portrait effects, notoriety bar skin, card entrance,
-- parting gift, edge glow, streak flame, currently doing, wanted poster, card texture, ambient music, name sparkle, secret handshake,
-- page scene, mascot and the gold-edged bio. Everything is cosmetic and comes from what the member bought (Marks:FlairOf).
-- GuildOS.ToonFlair:Apply(spec)  spec = { host, bg, portrait, name, bar, line, status, anchorPoster, mascotAnchor, me, enter }
----------------------------------------------------------------------
local TF = {}
GuildOS.ToonFlair = TF

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local floor, sin, cos, random, pi, min, max, abs = math.floor, math.sin, math.cos, math.random, math.pi, math.min, math.max, math.abs
local function now() return GetTime and GetTime() or 0 end

-- sprite counts per portrait-effect atlas (4 x 2 cells of 128 px)
local PF_COUNT = { snow = 6, embers = 6, feathers = 6, blossoms = 8, leaves = 5, fireflies = 6, stars = 5, bubbles = 7, bats = 5, coins = 8, hearts = 7, roses = 7 }
-- how each effect moves: fall, rise, float or fly
local PF_MOVE = { snow = "fall", feathers = "fall", blossoms = "fall", leaves = "fall", roses = "fall", coins = "fall",
    embers = "rise", bubbles = "rise", hearts = "rise", fireflies = "float", stars = "float", bats = "fly" }
local TINT = {
    gold = { 1.00, 0.85, 0.40 }, frost = { 0.55, 0.82, 1.00 }, ember = { 1.00, 0.50, 0.20 }, jade = { 0.35, 0.95, 0.55 }, violet = { 0.72, 0.45, 1.00 },
    rose = { 1.00, 0.50, 0.70 }, white = { 1.00, 1.00, 1.00 }, ice = { 0.65, 0.90, 1.00 },
}
local TRACK = {
    tavern = { "tf_tavern", 170 }, tavern2 = { "tf_tavern2", 170 }, harbour = { "tf_harbour", 219 }, forest = { "tf_forest", 205 },
    passage = { "tf_passage", 220 }, night = { "tf_night", 238 }, night2 = { "tf_night2", 226 },
}
local WANTED = {
    w1 = "500 gold|for wiping on trash", w2 = "1,000 gold|for needing on everything", w3 = "250 gold|for being AFK", w4 = "5,000 gold|dead or alive",
    w5 = "100 gold|for stealing the last bandage", w6 = "750 gold|for pulling early",
}
TF.SLOTS = { pf = true, nb = true, en = true, gb = true, pt = true, eg = true, sf = true, cd = true, wp = true, ct = true, cm = true, ns = true, sh = true, pb = true, mc = true }

local function cell(atlasCols, atlasRows, i)
    local c, r = (i - 1) % atlasCols, floor((i - 1) / atlasCols)
    return c / atlasCols, (c + 1) / atlasCols, r / atlasRows, (r + 1) / atlasRows
end

-- A small picture for the Shop tile: { tex, l, r, t, b, asp, tint }.
function TF.Thumb(slot, id)
    if slot == "pf" or slot == "pt" and id ~= "smoke" then
        local l, r, t, b = cell(4, 2, 1); return { tex = MEDIA .. "tf_pf_" .. id .. ".tga", l = l, r = r, t = t, b = b, asp = 1 }
    elseif slot == "pt" then
        local l, r, t, b = cell(4, 2, 4); return { tex = MEDIA .. "tf_en_smoke.tga", l = 0.5, r = 0.75, t = 0, b = 0.5, asp = 1 }
    elseif slot == "nb" then return { tex = MEDIA .. "tf_nb_" .. id .. ".tga", l = 0, r = 1, t = 0, b = 1, asp = 8 }
    elseif slot == "en" then
        if id == "smoke" or id == "burst" then return { tex = MEDIA .. "tf_en_" .. id .. ".tga", l = 0.25, r = 0.5, t = 0, b = 0.5, asp = 1 } end
        return { tex = MEDIA .. "tf_pf_" .. id .. ".tga", l = 0, r = 0.25, t = 0, b = 0.5, asp = 1 }
    elseif slot == "gb" then return { tex = MEDIA .. "tf_gb.tga", l = 0, r = 1, t = 0, b = 1, asp = 1 }
    elseif slot == "eg" then local c = TINT[id:gsub("^p", "")] or TINT.gold; return { tex = MEDIA .. "tf_eg.tga", l = 0, r = 1, t = 0, b = 1, asp = 1, tint = c }
    elseif slot == "sf" then
        local n = ({ ember = 1, candle = 2, campfire = 3, blaze = 4 })[id] or 1
        return { tex = MEDIA .. "tf_sf.tga", l = (n - 1) / 4, r = n / 4, t = 0, b = 1, asp = 1 }
    elseif slot == "wp" then return { tex = MEDIA .. "tf_wp.tga", l = 0, r = 1, t = 0, b = 0.75, asp = 0.667, wanted = WANTED[id] }
    elseif slot == "ct" then return { tex = MEDIA .. "tf_ct_" .. id .. ".tga", l = 0, r = 1, t = 0, b = 1, asp = 1 }
    elseif slot == "ns" then
        local l, r, t, b = cell(4, 2, 1); return { tex = MEDIA .. "tf_ns.tga", l = l, r = r, t = t, b = b, asp = 1, tint = TINT[id] }
    elseif slot == "sh" then
        local l, r, t, b = cell(4, 2, tonumber(id) or 1)
        local c, rr = ((tonumber(id) or 1) - 1) % 3, floor(((tonumber(id) or 1) - 1) / 3)
        return { tex = MEDIA .. "tf_sh.tga", l = c / 4, r = (c + 1) / 4, t = rr / 2, b = (rr + 1) / 2, asp = 1 }
    elseif slot == "pb" then return { tex = MEDIA .. "tf_pb_" .. id .. ".tga", l = 0, r = 1, t = 0, b = 1, asp = 2 }
    elseif slot == "mc" then
        return { tex = MEDIA .. "tf_mc_" .. id .. ".tga", l = 0, r = 0.25, t = 0, b = 0.5, asp = 1 }
    end
end
-- mascots and handshakes are laid out 3 across inside a 4-wide sheet
local function cell3(i) local c, r = (i - 1) % 3, floor((i - 1) / 3); return c / 4, (c + 1) / 4, r / 2, (r + 1) / 2 end
function TF.Thumb2(slot, id)
    local th = TF.Thumb(slot, id)
    if th and slot == "mc" then th.l, th.r, th.t, th.b = cell3(1); th.asp = 1 end
    if th and slot == "sh" then th.l, th.r, th.t, th.b = cell3(tonumber(id) or 1) end
    if th and (slot == "ns") then th.l, th.r, th.t, th.b = cell(4, 2, 1) end
    return th
end

local function sfxOff() local st = GuildOS.db and GuildOS.db.settings; return st and st.marksSoundOff end

----------------------------------------------------------------------
-- state per host frame
----------------------------------------------------------------------
local function state(host)
    local s = host.__tf
    if s then return s end
    s = { parts = {}, fx = {} }
    host.__tf = s
    return s
end
local function setTex(t, file, l, r, tt, b)
    t:SetTexture(MEDIA .. file .. ".tga"); t:SetTexCoord(l or 0, r or 1, tt or 0, b or 1)
end
-- cover-crop: show a texture of content aspect `ac` inside a w x h box without stretching
local function cover(tex, ac, w, h)
    if not (w and h and w > 1 and h > 1) then tex:SetTexCoord(0, 1, 0, 1); return end
    local a = w / h
    local fw, fh
    if a > ac then fw, fh = 1, ac / a else fh, fw = 1, a / ac end
    tex:SetTexCoord((1 - fw) / 2, (1 + fw) / 2, (1 - fh) / 2, (1 + fh) / 2)
end

----------------------------------------------------------------------
-- particles (portrait effect, entrance rush, parting gift)
----------------------------------------------------------------------
local function newParticleLayer(parent, anchor, w, h, theme, mode, ttl, count)
    local L = CreateFrame("Frame", nil, parent)
    L:SetFrameStrata(parent:GetFrameStrata()); L:SetFrameLevel(parent:GetFrameLevel() + 25)
    L:EnableMouse(false)
    L:SetSize(w, h); L:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    L.theme, L.mode, L.ttl, L.n = theme, mode or "ambient", ttl, count or 12
    L.sp = {}
    L.born = now()
    local cnt = PF_COUNT[theme] or 4
    local move = PF_MOVE[theme] or "fall"
    local size = ({ snow = 16, feathers = 20, blossoms = 18, leaves = 20, roses = 18, coins = 16, embers = 16, bubbles = 16, hearts = 18, fireflies = 18, stars = 18, bats = 26 })[theme] or 16
    local oneShot = (mode == "burst" or mode == "rush")
    local function spawn(sp, first)
        local w, h = (L.GetWidth and L:GetWidth()) or w, (L.GetHeight and L:GetHeight()) or h
        sp.size = size * (0.6 + random() * 0.8) * (L.mode == "rush" and 1.9 or 1)
        sp.cell = random(1, cnt)
        local l, r, t, b = cell(4, 2, sp.cell)
        sp.tex:SetTexture(MEDIA .. "tf_pf_" .. theme .. ".tga"); sp.tex:SetTexCoord(l, r, t, b)
        sp.tex:SetSize(sp.size, sp.size)
        sp.life = 0; sp.dur = 3 + random() * 3
        sp.sway = random() * 6; sp.rate = 0.8 + random() * 1.4
        if L.mode == "rush" then
            -- 2.06.05: the whole card, not one spot: pieces start anywhere and rush upward, sideways or outward, one after another
            sp.x, sp.y = (random() - 0.5) * w, (random() - 0.5) * h
            sp.vx, sp.vy = (random() - 0.5) * 90, 40 + random() * 110
            if move == "fall" then sp.vy = -sp.vy end
            if move == "float" or move == "fly" then sp.vx, sp.vy = (random() - 0.5) * 160, (random() - 0.5) * 120 end
            sp.dur = 1.4 + random() * 1.4
        elseif L.mode == "burst" then
            local ang = random() * pi * 2; local sp0 = 80 + random() * 160
            sp.x, sp.y = 0, 0; sp.vx, sp.vy = cos(ang) * sp0, sin(ang) * sp0 + 40; sp.dur = 0.9 + random() * 0.7
        elseif move == "fall" or move == "rise" then
            -- a tall layer (a whole card) gets faster pieces, so each one crosses the full height before it fades
            local sf = max(1, h / 200)
            sp.x = (random() - 0.5) * w; sp.vx = (random() - 0.5) * 10
            if move == "fall" then sp.y = h / 2 + 4; sp.vy = -(18 + random() * 22) * sf else sp.y = -h / 2 - 4; sp.vy = (16 + random() * 22) * sf end
            sp.dur = (h + 8) / abs(sp.vy)
        elseif move == "fly" then
            sp.x = -w / 2 - 20; sp.y = (random() - 0.2) * h * 0.5; sp.vx = 26 + random() * 26; sp.vy = (random() - 0.5) * 6; sp.dur = (w + 40) / sp.vx
        else
            sp.x = (random() - 0.5) * w; sp.y = (random() - 0.5) * h; sp.vx = (random() - 0.5) * 8; sp.vy = (random() - 0.5) * 8; sp.dur = 2 + random() * 2.5
        end
        if first and L.mode ~= "burst" and L.mode ~= "rush" then
            sp.life = random() * sp.dur
            if move == "fall" or move == "rise" then sp.y = sp.y + sp.vy * sp.life; sp.x = sp.x + sp.vx * sp.life end   -- already part-way down
        end
        sp.tex:Show()
    end
    for i = 1, L.n do
        local tx = L:CreateTexture(nil, "OVERLAY"); tx:Hide()
        L.sp[i] = { tex = tx }
        spawn(L.sp[i], true)
        if L.mode == "burst" then L.sp[i].life = -random() * 0.15 end
        if L.mode == "rush" then L.sp[i].life = -random() * 1.3 end
    end
    L:SetScript("OnUpdate", function(self, dt)
        dt = min(dt or 0.03, 0.1)
        local alive = false
        for _, sp in ipairs(self.sp) do
            sp.life = sp.life + dt
            if sp.life >= 0 then
                local k = sp.life / sp.dur
                if k >= 1 then
                    if self.mode == "burst" or self.mode == "rush" then sp.tex:Hide(); sp.done = true else spawn(sp) ; k = 0 end
                end
                if not sp.done then
                    alive = true
                    sp.x = sp.x + sp.vx * dt; sp.y = sp.y + sp.vy * dt
                    if self.mode == "burst" then sp.vy = sp.vy - 90 * dt end
                    local sx = (move == "fall" or move == "rise") and sin(sp.life * sp.rate + sp.sway) * (self.mode == "rush" and 22 or 8) or 0
                    sp.tex:ClearAllPoints(); sp.tex:SetPoint("CENTER", self, "CENTER", sp.x + sx, sp.y)
                    local a = 1
                    if k < 0.15 then a = k / 0.15 elseif k > 0.8 then a = (1 - k) / 0.2 end
                    if move == "float" and self.mode ~= "burst" then a = a * (0.55 + 0.45 * sin(sp.life * 4 + sp.sway)) end
                    sp.tex:SetAlpha(max(0, min(1, a)) * 0.9)
                    if sp.tex.SetRotation and (move == "fall" or self.mode == "burst") then pcall(sp.tex.SetRotation, sp.tex, sp.life * (sp.rate - 1.2)) end
                end
            end
        end
        if (self.mode == "burst" or self.mode == "rush") and not alive and now() - self.born > 0.4 then self:Hide(); self:SetScript("OnUpdate", nil) end
    end)
    return L
end

-- a 6-frame sprite sheet played once (smoke, sparkle burst)
local function playFrames(parent, anchor, file, size, dur, tint, dx, dy)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(parent:GetFrameLevel() + 40); f:EnableMouse(false)
    f:SetSize(size, size); f:SetPoint("CENTER", anchor, "CENTER", dx or 0, dy or 0)
    local t = f:CreateTexture(nil, "OVERLAY"); t:SetAllPoints(); t:SetTexture(MEDIA .. "tf_en_" .. file .. ".tga")
    if tint then t:SetVertexColor(tint[1], tint[2], tint[3]) end
    f.t0 = now()
    f:SetScript("OnUpdate", function(self)
        local k = (now() - self.t0) / dur
        if k >= 1 then self:Hide(); self:SetScript("OnUpdate", nil); return end
        local i = min(6, floor(k * 6) + 1)
        local c, r = (i - 1) % 3, floor((i - 1) / 3)
        t:SetTexCoord(c * 0.25, (c + 1) * 0.25, r * 0.5, (r + 1) * 0.5)
    end)
    return f
end

----------------------------------------------------------------------
-- music: one tune at a time; PlaySoundFile cannot loop or be turned down alone, so it is re-played when it ends
----------------------------------------------------------------------
TF.music = { key = nil, token = 0 }
function TF.StopMusic()
    local m = TF.music
    m.token = m.token + 1
    if m.handle and StopSound then pcall(StopSound, m.handle) end
    m.handle, m.key, m.startedAt = nil, nil, nil
end
-- The Winter Veil window's Music switch calls the game's StopMusic(), which can cut our tune too: put it back.
function TF.ResumeMusic()
    local m = TF.music
    local k = m.key
    if not k then return end
    if m.handle and StopSound then pcall(StopSound, m.handle) end
    m.key, m.handle, m.startedAt = nil, nil, nil
    TF.PlayMusic(k)
end
function TF.PlayMusic(id)
    local tr = TRACK[id or ""]
    if not tr or sfxOff() or not PlaySoundFile then TF.StopMusic(); return end
    local m = TF.music
    -- already playing this tune: leave it alone (some clients give no sound handle, so go by the clock too)
    if m.key == id and (m.handle or (m.startedAt and now() - m.startedAt < tr[2])) then return end
    TF.StopMusic()
    m.key = id
    local tok = m.token
    local function go()
        if tok ~= m.token then return end
        local path = MEDIA .. "Music\\" .. tr[1] .. ".ogg"
        local ch = GuildOS:SoundChannel("Master")
        local ok, will, handle = pcall(PlaySoundFile, path, ch)
        if (not ok) or will == false then
            -- the first try did not play: try the other channels once
            for _, alt in ipairs({ "Music", "SFX", "Ambience" }) do
                if alt ~= ch then
                    ok, will, handle = pcall(PlaySoundFile, path, alt)
                    if ok and will ~= false then break end
                end
            end
        end
        m.handle = ok and handle or nil
        m.startedAt = now()
        if not m.told then
            m.told = true
            if GuildOS.db and GuildOS.db.settings and GuildOS.db.settings.tfMusicTell ~= false then
                if ok and will ~= false then GuildOS:Print("Card music is playing (" .. tr[1] .. ").")
                else GuildOS:Print("Card music could not play. Check that the sound file exists: " .. path .. " (restart WoW fully after an update).") end
            end
        end
        if C_Timer and C_Timer.After then C_Timer.After(tr[2] + 3, go) end
    end
    go()
end

----------------------------------------------------------------------
-- pieces
----------------------------------------------------------------------
local function clearPieces(s)
    for _, p in pairs(s.pieces or {}) do
        if p.Hide then p:Hide() end
        if p.SetScript and p.GetObjectType and p:GetObjectType() == "Frame" then p:SetScript("OnUpdate", nil) end
    end
    s.pieces = {}
end

local function edgeGlow(host, s, id)
    local pulse = id:sub(1, 1) == "p"
    local col = TINT[pulse and id:sub(2) or id] or TINT.gold
    local g = CreateFrame("Frame", nil, host)
    g:SetFrameLevel(host:GetFrameLevel() + 1); g:EnableMouse(false); g:SetAllPoints(host)
    local E, K, O = 0.16, 40, 14   -- source edge, drawn corner size, how far out the line sits
    local function piece(l, r, t, b, p1, p2, x1, y1, x2, y2, w, h)
        local tx = g:CreateTexture(nil, "OVERLAY"); tx:SetTexture(MEDIA .. "tf_eg.tga"); tx:SetTexCoord(l, r, t, b)
        tx:SetVertexColor(col[1], col[2], col[3]); tx:SetBlendMode("ADD")
        tx:SetPoint(p1, g, p1, x1, y1)
        if p2 then tx:SetPoint(p2, g, p2, x2, y2) end
        if w then tx:SetWidth(w) end; if h then tx:SetHeight(h) end
        return tx
    end
    local pcs = {
        piece(0, E, 0, E, "TOPLEFT", nil, -O, O, nil, nil, K, K), piece(1 - E, 1, 0, E, "TOPRIGHT", nil, O, O, nil, nil, K, K),
        piece(0, E, 1 - E, 1, "BOTTOMLEFT", nil, -O, -O, nil, nil, K, K), piece(1 - E, 1, 1 - E, 1, "BOTTOMRIGHT", nil, O, -O, nil, nil, K, K),
        piece(E, 1 - E, 0, E, "TOPLEFT", "TOPRIGHT", -O + K, O, O - K, O, nil, K), piece(E, 1 - E, 1 - E, 1, "BOTTOMLEFT", "BOTTOMRIGHT", -O + K, -O, O - K, -O, nil, K),
        piece(0, E, E, 1 - E, "TOPLEFT", "BOTTOMLEFT", -O, O - K, -O, -O + K, K, nil), piece(1 - E, 1, E, 1 - E, "TOPRIGHT", "BOTTOMRIGHT", O, O - K, O, -O + K, K, nil),
    }
    g.base = pulse and 0.5 or 0.8
    for _, p in ipairs(pcs) do p:SetAlpha(g.base) end
    if pulse then
        g:SetScript("OnUpdate", function(self)
            local a = 0.45 + 0.4 * (0.5 + 0.5 * sin(now() * 2.2))
            for _, p in ipairs(pcs) do p:SetAlpha(a) end
        end)
    end
    s.pieces.glow = g
end

local function wantedPoster(host, s, id, anchor, nm)
    local text = WANTED[id]; if not text then return end
    local head, why = text:match("^(.-)|(.*)$")
    local f = CreateFrame("Frame", nil, host)
    f:SetFrameStrata(host:GetFrameStrata()); f:SetFrameLevel(host:GetFrameLevel() + 32)
    local sp = s.spec or {}
    -- the poster art is 2 wide to 3 tall (top three quarters of the 512x1024 file)
    local pw = sp.posterW or 86
    if sp.posterTall then
        -- the Member card: nearly as tall as the card, and as wide as the room beside it allows
        local hh = tonumber(host.GetHeight and host:GetHeight()) or 0
        if hh > 300 then pw = min(pw, floor(hh * 0.94 / 1.5)) end
        local ur = tonumber(UIParent and UIParent.GetRight and UIParent:GetRight())
        local hr = tonumber(host.GetRight and host:GetRight())
        if ur and hr then pw = max(110, min(pw, floor(ur - hr - 8))) end
    end
    local ph = floor(pw * 1.5)
    local k = pw / 86
    f:SetSize(pw, ph); f:EnableMouse(true)
    local pa = (s.spec and s.spec.posterPoint) or { anchor or host, "TOPRIGHT", -6, -10 }
    f:SetPoint("TOPLEFT", pa[1], pa[2], pa[3], pa[4])
    local t = f:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture(MEDIA .. "tf_wp.tga"); t:SetTexCoord(0, 1, 0, 0.75)
    local FN = (GuildOS.Art and GuildOS.Art.FONTS) or {}
    local CAPS, CAPSB, ITAL = FN.caps or STANDARD_TEXT_FONT, FN.capsBold or FN.caps or STANDARD_TEXT_FONT, FN.italic or STANDARD_TEXT_FONT
    -- one line (or wrapped lines) of lettering; y is the share of the poster's height from the top, size is in
    -- poster units, maxw (share of the width) shrinks a long line to fit.
    local function fs(font, size, y, col, txt, maxw, wrapW)
        local px = max(7, floor(size * k + 0.5))
        local x = f:CreateFontString(nil, "OVERLAY"); x:SetFont(font, px, "")
        x:SetTextColor(col[1], col[2], col[3]); x:SetPoint("TOP", f, "TOP", 0, -y * ph); x:SetText(txt); x:SetJustifyH("CENTER")
        if wrapW then x:SetWidth(wrapW * pw); if x.SetWordWrap then x:SetWordWrap(true) end
        else
            x:SetWidth(0); if x.SetWordWrap then x:SetWordWrap(false) end
            local w = tonumber(x.GetStringWidth and x:GetStringWidth())
            if w and maxw and w > maxw * pw and w > 0 then x:SetFont(font, max(6, floor(px * maxw * pw / w)), "") end
        end
        return x
    end
    local function rule(y, wf)
        local l = f:CreateTexture(nil, "OVERLAY"); l:SetColorTexture(0.80, 0.62, 0.30, 0.8)
        l:SetSize(max(10, (wf or 0.5) * pw), max(1, floor(k * 0.5 + 0.5))); l:SetPoint("TOP", f, "TOP", 0, -y * ph)
        local d = f:CreateTexture(nil, "OVERLAY"); d:SetColorTexture(0.80, 0.62, 0.30, 1)
        local ds = max(3, floor(k * 2 + 0.5)); d:SetSize(ds, ds); d:SetPoint("CENTER", l, "CENTER", 0, 0)
        if d.SetRotation then pcall(d.SetRotation, d, pi / 4) end
    end
    local CREAM, GOLD, RED = { 0.95, 0.88, 0.72 }, { 0.88, 0.70, 0.34 }, { 0.38, 0.05, 0.03 }
    local first = tostring(nm or "?"):match("^(%S+)") or "?"
    local full = pw >= 150   -- the small My Toon poster keeps only the big lettering
    if full then
        fs(CAPS, 3.4, 0.172, GOLD, "BY ORDER OF THE OUTLAWS", 0.62)
        fs(CAPSB, 11, 0.20, GOLD, "WANTED", 0.62)
        rule(0.285, 0.5)
        fs(CAPS, 3.2, 0.305, CREAM, "CRIMES AGAINST THE GUILD", 0.62)
        fs(CAPSB, 7.5, 0.335, CREAM, first:upper(), 0.62)
        fs(ITAL, 5, 0.395, CREAM, "Outlaw of the Kingdoms", 0.6)
        rule(0.445, 0.5)
        fs(ITAL, 5.4, 0.47, CREAM, why or "", nil, 0.56)
        fs(CAPS, 3.4, 0.605, GOLD, "REWARD", 0.4)
    else
        fs(CAPSB, 9.5, 0.20, GOLD, "WANTED", 0.7)
        fs(CAPSB, 6.5, 0.36, CREAM, first:upper(), 0.7)
        fs(ITAL, 5, 0.48, CREAM, why or "", nil, 0.64)
    end
    local rb = fs(CAPSB, 6, 0.703, RED, head or "", 0.6)
    f:SetScript("OnEnter", function(self)
        if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Wanted", 1, 0.82, 0.3); GameTooltip:AddLine((head or "") .. " " .. (why or ""), 1, 1, 1, true); GameTooltip:AddLine("A joke poster. The bounty is only for show.", 0.7, 0.7, 0.7, true); GameTooltip:Show() end
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    s.pieces.poster = f
end

local function flame(host, s, id, portrait, selfStreak)
    local n = ({ ember = 1, candle = 2, campfire = 3, blaze = 4 })[id] or 1
    local SZ = 56
    local f = CreateFrame("Frame", nil, host)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(host:GetFrameLevel() + 60); f:SetSize(SZ, SZ); f:EnableMouse(true)
    f:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", 22, -14)
    local glow = f:CreateTexture(nil, "BACKGROUND"); glow:SetTexture(MEDIA .. "tf_sf.tga"); glow:SetTexCoord((n - 1) / 4, n / 4, 0, 1)
    glow:SetBlendMode("ADD"); glow:SetPoint("CENTER"); glow:SetSize(SZ * 1.5, SZ * 1.5); glow:SetAlpha(0.35)
    local t = f:CreateTexture(nil, "OVERLAY"); t:SetAllPoints(); t:SetTexture(MEDIA .. "tf_sf.tga"); t:SetTexCoord((n - 1) / 4, n / 4, 0, 1)
    f.t0 = random() * 4
    f:SetScript("OnUpdate", function(self)
        local tt = now() + self.t0
        local k = 1 + 0.07 * sin(tt * 7)
        self:SetSize(SZ * k, SZ * (0.95 + 0.1 * sin(tt * 5.3)))
        glow:SetAlpha(0.25 + 0.2 * (0.5 + 0.5 * sin(tt * 3.1)))
    end)
    f:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Streak flame", 1, 0.6, 0.2)
            if selfStreak then GameTooltip:AddLine("Logged in " .. selfStreak .. (selfStreak == 1 and " day" or " days") .. " in a row.", 1, 1, 1) else GameTooltip:AddLine("Keeps their flame burning.", 1, 1, 1) end
            GameTooltip:Show()
        end
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    if selfStreak and selfStreak > 1 then
        local x = f:CreateFontString(nil, "OVERLAY"); x:SetFont(STANDARD_TEXT_FONT, 16, "THICKOUTLINE"); x:SetPoint("BOTTOM", f, "BOTTOM", 0, -4); x:SetText(tostring(selfStreak)); x:SetTextColor(1, 0.92, 0.55)
    end
    s.pieces.flame = f
end

local function nameSparkle(host, s, id, nameFS)
    local col = TINT[id] or TINT.gold
    local f = CreateFrame("Frame", nil, host)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(host:GetFrameLevel() + 62); f:EnableMouse(false); f:SetSize(10, 10)
    local ts = {}
    for i = 1, 3 do
        local t = f:CreateTexture(nil, "OVERLAY"); t:SetTexture(MEDIA .. "tf_ns.tga"); t:SetVertexColor(col[1], col[2], col[3]); t:SetBlendMode("ADD")
        local l, r, tt, b = cell(4, 2, random(1, 8)); t:SetTexCoord(l, r, tt, b); t:SetAlpha(0); ts[i] = t
    end
    f.t0 = now() + random() * 2
    local PASS, PER = 2.6, 6.5   -- one slow glint across the name every 6.5 seconds
    f:SetScript("OnUpdate", function(self)
        local ph = (now() - self.t0) % PER
        if ph >= PASS then for _, t in ipairs(ts) do t:SetAlpha(0) end; return end
        local k = ph / PASS
        local w = tonumber(nameFS.GetStringWidth and nameFS:GetStringWidth()) or 160
        local hgt = tonumber(nameFS.GetStringHeight and nameFS:GetStringHeight()) or 40
        for i, t in ipairs(ts) do
            local kk = k - (i - 1) * 0.07
            if kk < 0 or kk > 1 then t:SetAlpha(0) else
                local big = (i == 1) and 78 or 40
                local sc = big * (0.75 + 0.25 * sin(kk * pi * 4))   -- twinkles, never shrinks away
                t:ClearAllPoints(); t:SetPoint("CENTER", nameFS, "LEFT", w * kk, (i - 2) * hgt * 0.12)
                t:SetSize(sc, sc); t:SetAlpha(sin(kk * pi) * (i == 1 and 1 or 0.65))
                if t.SetRotation then pcall(t.SetRotation, t, kk * 2.2 + i) end
            end
        end
    end)
    s.pieces.sparkle = f
end

local function bioEdge(host, s, fsRegion, inset)
    local f = CreateFrame("Frame", nil, host); f:SetFrameLevel(host:GetFrameLevel() + 6); f:EnableMouse(false)
    f:SetPoint("TOPLEFT", fsRegion, "TOPLEFT", -5, 3)
    -- as wide as the words, never under the buttons on the right
    local function fit()
        local sw = tonumber(fsRegion.GetStringWidth and fsRegion:GetStringWidth()) or 300
        local rw = tonumber(fsRegion.GetWidth and fsRegion:GetWidth()) or sw
        local w = min(sw, rw > 0 and rw or sw) + 12
        local hl = tonumber(fsRegion.GetLeft and fsRegion:GetLeft())
        local hr = tonumber(host.GetRight and host:GetRight())
        if inset and hl and hr then w = min(w, hr - inset - hl + 5) end
        f:SetWidth(max(40, w))
        f:SetHeight((tonumber(fsRegion.GetStringHeight and fsRegion:GetStringHeight()) or 16) + 6)
    end
    fit(); f:SetScript("OnShow", fit)
    f:SetScript("OnUpdate", function(self, dt) self.acc = (self.acc or 0) + dt; if self.acc > 0.5 then self.acc = 0; fit() end end)
    local fill = f:CreateTexture(nil, "BACKGROUND"); fill:SetAllPoints(); fill:SetColorTexture(0.85, 0.68, 0.30, 0.07)
    local c = { 0.90, 0.72, 0.34, 0.75 }
    for _, sd in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true } }) do
        local e = f:CreateTexture(nil, "OVERLAY"); e:SetColorTexture(c[1], c[2], c[3], c[4])
        e:SetPoint(sd[1]); e:SetPoint(sd[2]); e:SetHeight(1)
    end
    for _, sd in ipairs({ { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do   -- short corner ticks at each end, not a full box
        local e = f:CreateTexture(nil, "OVERLAY"); e:SetColorTexture(c[1], c[2], c[3], c[4]); e:SetPoint(sd[1]); e:SetPoint(sd[2]); e:SetWidth(1)
    end
    s.pieces.bio = f
end

local function barSkin(bar, s, id)
    if not (bar and bar.fill) then return end
    local sk = bar.__nbSkin
    if not sk then
        sk = CreateFrame("Frame", nil, bar); sk:SetAllPoints(bar); sk:SetFrameLevel(bar:GetFrameLevel() + 1); sk:EnableMouse(false)
        sk.t = sk:CreateTexture(nil, "ARTWORK", nil, 3); sk.t:SetPoint("TOPLEFT", 1, -1); sk.t:SetPoint("BOTTOMLEFT", 1, 1)
        bar.__nbSkin = sk
    end
    sk.t:SetTexture(MEDIA .. "tf_nb_" .. id .. ".tga")
    sk.id = id; sk:Show()
    sk.acc = 1
    sk:SetScript("OnUpdate", function(self, dt)
        self.acc = (self.acc or 0) + dt
        if self.acc < 0.15 then return end
        self.acc = 0
        local full = (bar:GetWidth() or 100) - 2
        local w = bar.fill.GetWidth and bar.fill:GetWidth() or 0
        if full < 4 then return end
        w = max(1, min(full, w))
        self.t:SetWidth(w); self.t:SetTexCoord(0, w / full, 0, 1)
        bar.fill:SetAlpha(0)
    end)
    s.barSkinned = bar
end
local function barUnskin(s)
    local bar = s.barSkinned
    if bar and bar.__nbSkin then bar.__nbSkin:Hide(); bar.__nbSkin:SetScript("OnUpdate", nil); if bar.fill then bar.fill:SetAlpha(1) end end
    s.barSkinned = nil
end

local function handshake(host, s, id, portrait)
    local b = CreateFrame("Button", nil, host)
    b:SetFrameStrata(host:GetFrameStrata()); b:SetFrameLevel(host:GetFrameLevel() + 40)
    b:SetAllPoints(portrait)
    local n = tonumber(id) or 1
    local l, r, t, bt = cell3(n)
    local pop = CreateFrame("Frame", nil, host); pop:SetFrameStrata(host:GetFrameStrata()); pop:SetFrameLevel(host:GetFrameLevel() + 41); pop:EnableMouse(false)
    pop:SetSize(64, 64); pop:SetPoint("BOTTOM", portrait, "TOP", 0, 4); pop:Hide()
    local pt = pop:CreateTexture(nil, "OVERLAY"); pt:SetAllPoints(); pt:SetTexture(MEDIA .. "tf_sh.tga"); pt:SetTexCoord(l, r, t, bt)
    b:SetScript("OnClick", function() pop.t0 = now(); pop:Show() end)
    b:SetScript("OnEnter", function(self) if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Click for a secret handshake", 1, 0.82, 0.3); GameTooltip:Show() end end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    pop:SetScript("OnUpdate", function(self)
        local k = (now() - (self.t0 or 0)) / 1.6
        if k >= 1 then self:Hide(); return end
        local sc = k < 0.2 and (0.4 + 3 * k) or 1
        self:SetSize(64 * sc, 64 * sc)
        self:ClearAllPoints(); self:SetPoint("BOTTOM", portrait, "TOP", 0, 4 + 14 * k)
        self:SetAlpha(k > 0.7 and (1 - k) / 0.3 or 1)
    end)
    s.pieces.hs, s.pieces.hsPop = b, pop
end

local function mascot(host, s, id, anchorSpec, portrait, size)
    local SZ = size or 88
    local f = CreateFrame("Button", nil, host)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(host:GetFrameLevel() + 58); f:SetSize(SZ, SZ)
    local a = anchorSpec or { portrait, "BOTTOMRIGHT", "BOTTOMRIGHT", 26, -14 }
    f:SetPoint(a[2], a[1], a[3], a[4], a[5])
    local t = f:CreateTexture(nil, "OVERLAY"); t:SetAllPoints(); t:SetTexture(MEDIA .. "tf_mc_" .. id .. ".tga")
    local function pose(i) local l, r, tt, b = cell3(i); t:SetTexCoord(l, r, tt, b) end
    pose(1)
    local t0 = now() + random() * 5
    f.mode, f.until_, f.nextBlink, f.nextLook, f.nextAct = nil, 0, now() + 1.2 + random() * 1.5, now() + 4 + random() * 3, now() + 7 + random() * 4
    f:SetScript("OnEnter", function(self) self.hover = true; if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Click to say hello", 1, 0.82, 0.3); GameTooltip:Show() end end)
    f:SetScript("OnLeave", function(self) self.hover = false; if GameTooltip then GameTooltip:Hide() end end)
    f:SetScript("OnClick", function(self) self.mode, self.until_ = 6, now() + 1.6 end)
    f:SetScript("OnUpdate", function(self)
        local tnow = now()
        -- always alive: it breathes and bobs, blinks every couple of seconds, looks around, and now and then does something
        local ph = tnow - t0
        self:SetHeight(SZ * (1 + 0.025 * sin(ph * 2.4)))
        self:ClearAllPoints(); self:SetPoint(a[2], a[1], a[3], a[4] or 0, (a[5] or 0) + 2.5 * sin(ph * 1.7))
        local want = 1
        if self.mode and tnow < self.until_ then want = self.mode
        elseif self.hover then want = 3
        else
            self.mode = nil
            if tnow >= self.nextBlink then self.mode, self.until_ = 2, tnow + 0.16; self.nextBlink = tnow + 1.5 + random() * 2; want = 2
            elseif tnow >= self.nextLook then self.mode, self.until_ = 5, tnow + 1.4; self.nextLook = tnow + 4 + random() * 4; want = 5
            elseif tnow >= self.nextAct then self.mode, self.until_ = (random() < 0.5) and 4 or 3, tnow + 1.2; self.nextAct = tnow + 6 + random() * 6; want = self.mode end
        end
        if want ~= self.cur then self.cur = want; pose(want) end
    end)
    s.pieces.mc = f
end

local function nowDoing(host, s, anchorFS, me)
    local fs = host:CreateFontString(nil, "OVERLAY")
    local rs = s.spec and s.spec.replaceStatus
    if rs and rs.GetFont then local ff, sz, fl = rs:GetFont(); fs:SetFont(ff or STANDARD_TEXT_FONT, sz or 12, fl or "OUTLINE") else fs:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE") end
    fs:SetTextColor(0.95, 0.82, 0.45)
    local sp = s.spec and s.spec.statusPoint
    if rs then fs:SetPoint("LEFT", rs, "LEFT", 0, 0)
    elseif sp then fs:SetPoint("TOPLEFT", sp[1], sp[2], sp[3], sp[4]) else fs:SetPoint("TOPLEFT", anchorFS, "BOTTOMLEFT", 0, -4) end
    fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
    s.pieces.cd = fs
    return fs
end

----------------------------------------------------------------------
-- streak (this machine only: days in a row you have logged in)
----------------------------------------------------------------------
local function dayNum(t) return floor((t or time()) / 86400) end
function TF.Streak()
    local db = GuildOS.db; if not db then return 0 end
    db.toonStreak = db.toonStreak or { last = 0, n = 0 }
    local st, today = db.toonStreak, dayNum(time() - 6 * 3600)   -- the server day (Central)
    if st.last ~= today then
        if st.last == today - 1 then st.n = (st.n or 0) + 1 else st.n = 1 end
        st.last = today
    end
    return st.n or 1
end

----------------------------------------------------------------------
-- Apply
----------------------------------------------------------------------
-- a bright band that sweeps across the whole card (soft edges from stacked strips)
local function sweep(host, col)
    local f = CreateFrame("Frame", nil, host)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(host:GetFrameLevel() + 44); f:EnableMouse(false); f:SetAllPoints(host)
    local strips = {}
    for i = 1, 9 do
        local t = f:CreateTexture(nil, "OVERLAY"); t:SetTexture("Interface\\Buttons\\WHITE8x8"); t:SetBlendMode("ADD")
        t:SetVertexColor(col[1], col[2], col[3]); strips[i] = t
    end
    f.t0 = now()
    f:SetScript("OnUpdate", function(self)
        local k = (now() - self.t0) / 0.9
        if k >= 1 then self:Hide(); self:SetScript("OnUpdate", nil); return end
        local w, h = host:GetWidth() or 600, host:GetHeight() or 300
        local x = -60 + (w + 120) * k
        for i, t in ipairs(strips) do
            local d = abs(i - 5) / 4
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", host, "TOPLEFT", x + (i - 5) * 22, 0); t:SetSize(24, h)
            t:SetAlpha((1 - d) * 0.22 * sin(k * pi))
        end
    end)
end
local function entrance(host, fx)
    local e = fx.en
    if not e then return end
    local w, h = host:GetWidth() or 600, host:GetHeight() or 300
    local col = (e == "embers" and TINT.ember) or (e == "leaves" and TINT.jade) or (e == "burst" and TINT.gold) or TINT.white
    sweep(host, col)
    if e == "smoke" or e == "burst" then
        -- five plumes across the card, one after another, each as tall as the card
        local sz = min(max(h * 0.9, 260), 520)
        for i, dx in ipairs({ -0.36, -0.18, 0, 0.18, 0.36 }) do
            local function go() playFrames(host, host, e, sz, 0.9, nil, w * dx, (i % 2 == 0) and 30 or -20) end
            if i == 1 or not (C_Timer and C_Timer.After) then go() else C_Timer.After(0.1 * (i - 1), go) end
        end
        if e == "burst" then newParticleLayer(host, host, w, h, "stars", "rush", 3, 44) end
    else
        newParticleLayer(host, host, w, h, e, "rush", 4, 70)
    end
end
local function streakFor(spec)
    local MK = GuildOS.Marks
    local ok, n = pcall(function() return MK and MK.StreakOf and MK:StreakOf(spec.me) end)
    if ok and tonumber(n) then return n end
    if spec.self then return TF.Streak() end
    return nil
end
local function sigOf(fx, spec)
    local t = {}
    for k in pairs(TF.SLOTS) do if fx[k] then t[#t + 1] = k .. "=" .. tostring(fx[k]) end end
    table.sort(t)
    return table.concat(t, ",") .. "|" .. tostring(fx.sf and streakFor(spec)) .. "|" .. tostring(spec.me) .. "|" .. tostring(spec.line and "L" or "")
end
local function setZone(spec, s)
    local fs = s.pieces and s.pieces.cd; if not fs then return end
    local zone
    if spec.self then zone = GetRealZoneText and GetRealZoneText() or ""; if UnitIsAFK and UnitIsAFK("player") then zone = zone .. " (away)" end else zone = spec.zone end
    local rs = spec.replaceStatus   -- member card: it stands where "Online - zone" is written, so the two never overlap
    if rs then
        if zone and zone ~= "" then
            rs:SetAlpha(0); fs:SetText("|cff66dd66\226\128\162|r Now: " .. zone); fs:SetWidth(0)
        else rs:SetAlpha(1); fs:SetText("") end
        return
    end
    fs:SetText((zone and zone ~= "") and ("Currently: " .. zone) or "")
end

function TF:Apply(spec)
    local host = spec and spec.host; if not host then return end
    local s = state(host)
    do   -- the same set of items as last time: just freshen what moves, so the page can repaint often without piling up frames
        local MK0 = GuildOS.Marks
        local ok0, fx0 = pcall(function() return MK0 and MK0.FlairOf and MK0:FlairOf(spec.me) end)
        fx0 = (ok0 and type(fx0) == "table") and fx0 or {}
        local sig = sigOf(fx0, spec)
        if s.sig == sig and s.built then
            s.spec = spec
            if spec.enter and fx0.en then entrance(host, fx0) end
            setZone(spec, s)
            if fx0.cm and host:IsShown() then TF.PlayMusic(fx0.cm) end
            return
        end
        s.sig = sig
    end
    if s.lastRS and s.lastRS.SetAlpha then s.lastRS:SetAlpha(1) end
    clearPieces(s); barUnskin(s)
    if s.ambient then s.ambient:Hide(); s.ambient:SetScript("OnUpdate", nil); s.ambient = nil end
    if s.bgTex then s.bgTex:Hide() end
    if s.bgDim then s.bgDim:Hide() end
    s.pieces = s.pieces or {}
    local MK = GuildOS.Marks
    local ok, fx = pcall(function() return MK and MK.FlairOf and MK:FlairOf(spec.me) end)
    fx = (ok and type(fx) == "table") and fx or {}
    s.fx, s.spec = fx, spec
    s.lastRS = spec.replaceStatus
    local portrait = spec.portrait or host
    local bgHost = spec.bg or host

    -- page scene / card texture (behind the content)
    local bgFile, ac
    if fx.pb and (fx.pb == "tavern" or fx.pb == "harbour" or fx.pb == "forest" or fx.pb == "night") then bgFile, ac = "tf_pb_" .. fx.pb, 1.5
    elseif fx.ct then bgFile, ac = "tf_ct_" .. fx.ct, 1.5 end
    if bgFile then
        if not s.bgTex then s.bgTex = bgHost:CreateTexture(nil, "ARTWORK", nil, -8); s.bgDim = bgHost:CreateTexture(nil, "ARTWORK", nil, -7) end
        local t = s.bgTex
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", bgHost, "TOPLEFT", 8, -8); t:SetPoint("BOTTOMRIGHT", bgHost, "BOTTOMRIGHT", -8, 8)
        t:SetTexture(MEDIA .. bgFile .. ".tga")
        if bgFile:find("tf_ct_") then ac = 1.0 end
        cover(t, ac, (bgHost.GetWidth and bgHost:GetWidth()) or 0, (bgHost.GetHeight and bgHost:GetHeight()) or 0)
        t:SetAlpha(fx.pb and 0.55 or 0.40); t:Show()
        s.bgDim:ClearAllPoints(); s.bgDim:SetAllPoints(t); s.bgDim:SetColorTexture(0, 0, 0, fx.pb and 0.30 or 0.35); s.bgDim:Show()
        if not bgHost.__tfSize then
            bgHost.__tfSize = true
            bgHost:HookScript("OnSizeChanged", function(self) local st = self.__tf; if st and st.bgTex and st.bgTex:IsShown() then cover(st.bgTex, (st.bgTex:GetTexture() or ""):find("tf_ct_") and 1.0 or 1.5, self:GetWidth(), self:GetHeight()) end end)
        end
    end

    -- portrait effect, name sparkle, handshake, mascot, flame, glow
    if fx.pf and PF_COUNT[fx.pf] then
        -- 2.06.04: the effect falls over the whole page (spec.cover) rather than around the portrait alone
        local cov = spec.cover or host
        local w, h = (cov.GetWidth and cov:GetWidth()) or 0, (cov.GetHeight and cov:GetHeight()) or 0
        local n = 12
        if w < 200 or h < 200 then
            w, h = 150, 150
            if portrait.GetWidth then w, h = (portrait:GetWidth() or 130) + 70, (portrait:GetHeight() or 130) + 60 end
            cov = portrait
        else
            n = math.max(24, math.min(64, math.floor(w * h / 11000)))
        end
        s.pieces.pf = newParticleLayer(cov, cov, w, h, fx.pf, "ambient", nil, n)
        s.pieces.pf:SetFrameLevel((cov:GetFrameLevel() or 1) + 60)
        if cov ~= host and cov.HookScript and not cov.__tfPF then
            cov.__tfPF = true
            cov:HookScript("OnSizeChanged", function(self, nw, nh)
                local L = self.__tfPFL; if L and nw and nh and nw > 0 and nh > 0 then L:SetSize(nw, nh) end
            end)
        end
        cov.__tfPFL = s.pieces.pf
    end
    if fx.eg then edgeGlow(host, s, fx.eg) end
    if fx.sf then flame(host, s, fx.sf, portrait, streakFor(spec)) end
    if fx.ns and spec.name then nameSparkle(host, s, fx.ns, spec.name) end
    if fx.sh then handshake(host, s, fx.sh, portrait) end
    if fx.mc then mascot(host, s, fx.mc, spec.mascotAnchor, portrait, spec.mascotSize) end
    if fx.wp then wantedPoster(host, s, fx.wp, spec.posterAnchor or host, spec.nameText or spec.me) end
    if fx.gb and spec.line then bioEdge(host, s, spec.line, spec.bioInset) end
    if fx.nb and spec.bar then barSkin(spec.bar, s, fx.nb) end
    if fx.cd and (spec.status or spec.statusPoint) then nowDoing(host, s, spec.status, spec.me); setZone(spec, s) end

    -- the card arrives
    if spec.enter and fx.en then entrance(host, fx) end

    -- the card closes: leave the parting gift behind (hooked once per host)
    if not host.__tfHide then
        host.__tfHide = true
        host:HookScript("OnHide", function(self)
            local st = self.__tf; if not st then return end
            if st.fx and st.fx.cm then TF.StopMusic() end
            local pt = st.fx and st.fx.pt
            if not pt or not self:GetCenter() then return end
            local sp = CreateFrame("Frame", nil, UIParent); sp:SetSize(2, 2); sp:SetFrameStrata("FULLSCREEN_DIALOG")
            local cx, cy = self:GetCenter(); local sc = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
            sp:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * sc, cy * sc)
            local w, h = min(self:GetWidth() or 300, 420), min(self:GetHeight() or 200, 260)
            if pt == "smoke" then playFrames(sp, sp, "smoke", w * 0.8, 1.0)
            else newParticleLayer(sp, sp, w, h, pt, "burst", 2.2, 24) end
            if C_Timer and C_Timer.After then C_Timer.After(3, function() sp:Hide() end) end
        end)
    end
    if not host.__tfShow then
        host.__tfShow = true
        host:HookScript("OnShow", function(self) local st = self.__tf; if st and st.fx and st.fx.cm then TF.PlayMusic(st.fx.cm) end end)
    end
    if fx.cm and host:IsShown() then TF.PlayMusic(fx.cm) elseif s.musicWas and not fx.cm then TF.StopMusic() end
    s.musicWas = fx.cm
    s.built = true
end

function TF:Clear(host)
    local s = host and host.__tf; if not s then return end
    if s.lastRS and s.lastRS.SetAlpha then s.lastRS:SetAlpha(1) end
    clearPieces(s); barUnskin(s)
    if s.bgTex then s.bgTex:Hide() end
    if s.bgDim then s.bgDim:Hide() end
    if s.fx and s.fx.cm then TF.StopMusic() end
    s.fx = {}
end

-- A living Notoriety bar: a bright sheen sweeps across the filled part every few seconds, the whole fill breathes, and its leading edge pulses.
function TF.Sheen(bar)
    if not (bar and bar.fill and CreateFrame) or bar.__sheen then return end
    local WHITE = "Interface\\Buttons\\WHITE8x8"
    local f = CreateFrame("Frame", nil, bar); f:SetAllPoints(bar); f:SetFrameLevel(bar:GetFrameLevel() + 3); f:EnableMouse(false)
    bar.__sheen = f
    local glow = f:CreateTexture(nil, "ARTWORK", nil, 2); glow:SetTexture(WHITE); glow:SetBlendMode("ADD"); glow:SetVertexColor(1, 0.9, 0.62)
    glow:SetPoint("TOPLEFT", bar.fill, "TOPLEFT", 0, 0); glow:SetPoint("BOTTOMRIGHT", bar.fill, "BOTTOMRIGHT", 0, 0); glow:SetAlpha(0)
    local edge = f:CreateTexture(nil, "ARTWORK", nil, 3); edge:SetTexture(WHITE); edge:SetBlendMode("ADD"); edge:SetVertexColor(1, 0.95, 0.75)
    edge:SetWidth(5); edge:SetPoint("TOPRIGHT", bar.fill, "TOPRIGHT", 3, 0); edge:SetPoint("BOTTOMRIGHT", bar.fill, "BOTTOMRIGHT", 3, 0); edge:SetAlpha(0)
    local N, SW = 13, 4
    local strips = {}
    for i = 1, N do
        local t = f:CreateTexture(nil, "ARTWORK", nil, 4); t:SetTexture(WHITE); t:SetBlendMode("ADD"); t:SetVertexColor(1, 0.97, 1); t:SetAlpha(0); strips[i] = t
    end
    local t0 = random() * 3
    -- the sweep and the edge take the colour of the bar's skin; the plain bar keeps a warm white
    local SHEEN = {
        flame = { { 1, 0.62, 0.22 }, { 1, 0.85, 0.5 } }, lightning = { { 0.45, 0.75, 1 }, { 0.8, 0.93, 1 } },
        coin = { { 1, 0.82, 0.25 }, { 1, 0.95, 0.6 } }, ice = { { 0.6, 0.88, 1 }, { 0.9, 0.98, 1 } },
    }
    local curSk
    f:SetScript("OnUpdate", function()
        local tt = now() + t0
        local sk = bar.__nbSkin and bar.__nbSkin:IsShown() and bar.__nbSkin.id or "plain"
        if sk ~= curSk then
            curSk = sk
            local c = SHEEN[sk] or { { 1, 0.9, 0.62 }, { 1, 0.97, 0.9 } }
            glow:SetVertexColor(c[1][1], c[1][2], c[1][3]); edge:SetVertexColor(c[2][1], c[2][2], c[2][3])
            for _, t in ipairs(strips) do t:SetVertexColor(c[2][1], c[2][2], c[2][3]) end
        end
        local fw = tonumber(bar.fill.GetWidth and bar.fill:GetWidth()) or 0
        if fw < 8 then glow:SetAlpha(0); edge:SetAlpha(0); for _, t in ipairs(strips) do t:SetAlpha(0) end; return end
        local pulse = 0.5 + 0.5 * sin(tt * 2.4)
        glow:SetAlpha(0.06 + 0.14 * pulse)
        edge:SetAlpha(0.22 + 0.5 * pulse)
        local PER, SWEEP = 3.4, 1.5
        local ph = tt % PER
        local hgt = max(4, (tonumber(bar:GetHeight()) or 14) - 2)
        if ph > SWEEP then for _, t in ipairs(strips) do t:SetAlpha(0) end; return end
        local pos = -N * SW + (fw + N * SW * 2) * (ph / SWEEP)
        for i, t in ipairs(strips) do
            local x = pos + (i - 1) * SW
            local mid = 1 - abs(i - (N + 1) / 2) / ((N + 1) / 2)
            if x >= 0 and x + SW <= fw then
                t:ClearAllPoints(); t:SetPoint("TOPLEFT", bar.fill, "TOPLEFT", x, 0); t:SetSize(SW, hgt); t:SetAlpha(mid * mid * 0.5)
            else t:SetAlpha(0) end
        end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() pcall(TF.Streak) end)
