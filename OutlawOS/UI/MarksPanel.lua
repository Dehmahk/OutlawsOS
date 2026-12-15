----------------------------------------------------------------------
-- OutlawOS - the Marks window (/outlawos marks): Shop, Gifts, Profile, Guild and History.
-- The records and rules are in Modules/Marks.lua; this file only draws and asks.
----------------------------------------------------------------------
local M = GuildOS.Marks
if not M then return end
local P = {}
GuildOS.MarksPanel = P

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local IVORY, GOLD, SOFT, HEAD, RED = { 0.93, 0.90, 0.83 }, { 0.98, 0.80, 0.42 }, { 0.66, 0.63, 0.57 }, { 0.98, 0.86, 0.58 }, { 1, 0.48, 0.35 }
local ROWS, ROWH = 48, 44

local function K() return GuildOS.Keepsakes end
local function txt(p, size, col, just)
    local f = p:CreateFontString(nil, "OVERLAY")
    local A = GuildOS.Art
    if A and A.RefFont then pcall(A.RefFont, f, size) elseif GuildOS.ApplyFont then GuildOS:ApplyFont(f, size) end
    col = col or IVORY
    f:SetTextColor(col[1], col[2], col[3]); f:SetJustifyH(just or "LEFT"); f:SetWordWrap(false)
    f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.95)
    return f
end
local function setLabel(b, s) if b.label and b.label.SetText then b.label:SetText(s) elseif b.SetText then b:SetText(s) end end
local function value(box) local v = box and box.GetText and box:GetText(); return type(v) == "string" and v or "" end

local function backdrop(f, a)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.03, 0.05, 0.09, a or 0.98); f:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
end


----------------------------------------------------------------------
-- The skin: textures from Media/shop_*.tga (see UI/ShopArt.lua), stretched by hand in nine pieces
----------------------------------------------------------------------
local ART = GuildOS.ShopArt or {}
local DARKTXT, BROWN = { 0.14, 0.08, 0.03 }, { 0.26, 0.16, 0.07 }

local function artFile(k) local a = ART[k]; return a and (MEDIA .. a[5] .. ".tga") end
-- put one whole picture on a texture (the picture sits in the corner of a power-of-two file)
local function setArt(tex, k)
    local a = ART[k]
    if not a then tex:SetColorTexture(0.2, 0.15, 0.08, 0.8); return end
    tex:SetTexture(artFile(k)); tex:SetTexCoord(0, a[1] / a[3], 0, a[2] / a[4])
end
local function artTex(parent, k, w, h, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    if w then t:SetSize(w, h or w) end
    setArt(t, k)
    return t
end

-- Nine pieces: four corners of `inset` source pixels (drawn `scale` times as big), four stretching edges, a centre.
local function nine(parent, key, inset, scale, layer, sub)
    local a = ART[key]
    local o = { tex = {}, key = key }
    local w, h, W, H = 256, 256, 256, 256
    if a then w, h, W, H = a[1], a[2], a[3], a[4] end
    local xs, ys = { 0, inset, w - inset, w }, { 0, inset, h - inset, h }
    local d = inset * scale
    for r = 1, 3 do
        for c = 1, 3 do
            local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
            t:SetTexCoord(xs[c] / W, xs[c + 1] / W, ys[r] / H, ys[r + 1] / H)
            if r == 1 then
                if c == 1 then t:SetPoint("TOPLEFT", 0, 0); t:SetSize(d, d)
                elseif c == 2 then t:SetPoint("TOPLEFT", d, 0); t:SetPoint("TOPRIGHT", -d, 0); t:SetHeight(d)
                else t:SetPoint("TOPRIGHT", 0, 0); t:SetSize(d, d) end
            elseif r == 2 then
                if c == 1 then t:SetPoint("TOPLEFT", 0, -d); t:SetPoint("BOTTOMLEFT", 0, d); t:SetWidth(d)
                elseif c == 2 then t:SetPoint("TOPLEFT", d, -d); t:SetPoint("BOTTOMRIGHT", -d, d)
                else t:SetPoint("TOPRIGHT", 0, -d); t:SetPoint("BOTTOMRIGHT", 0, d); t:SetWidth(d) end
            else
                if c == 1 then t:SetPoint("BOTTOMLEFT", 0, 0); t:SetSize(d, d)
                elseif c == 2 then t:SetPoint("BOTTOMLEFT", d, 0); t:SetPoint("BOTTOMRIGHT", -d, 0); t:SetHeight(d)
                else t:SetPoint("BOTTOMRIGHT", 0, 0); t:SetSize(d, d) end
            end
            o.tex[#o.tex + 1] = t
        end
    end
    function o:SetKey(k)
        if k == self.key then return end
        self.key = k
        local f = artFile(k)
        if f then for _, t in ipairs(self.tex) do t:SetTexture(f) end end
    end
    function o:SetVertex(r, g, b, al) for _, t in ipairs(self.tex) do t:SetVertexColor(r, g, b, al or 1) end end
    function o:Show(on) for _, t in ipairs(self.tex) do t:SetShown(on ~= false) end end
    local f = artFile(key)
    if f then for _, t in ipairs(o.tex) do t:SetTexture(f) end
    else for _, t in ipairs(o.tex) do t:SetColorTexture(0.15, 0.12, 0.08, 0.9) end end
    return o
end

-- A button in the pack's gold or dark style, with hover / pressed / disabled pictures
local function mkBtn(parent, label, w, h, style, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.style = style or "gold"
    b.art = nine(b, "btn_" .. b.style .. "_normal", 14, h / 64, "BACKGROUND")
    b.label = txt(b, size or 12, b.style == "gold" and DARKTXT or IVORY, "CENTER")
    b.label:SetPoint("CENTER", 0, 1); b.label:SetWidth(w - 8); b.label:SetShadowOffset(0, 0)
    b.label:SetText(label or "")
    b.on = true
    local function pic()
        local s = "normal"
        if not b.on then s = "disabled" elseif b.down then s = "pressed" elseif b.over then s = "hover" end
        b.art:SetKey("btn_" .. b.style .. "_" .. s)
        local c = b.on and (b.style == "gold" and DARKTXT or IVORY) or SOFT
        b.label:SetTextColor(c[1], c[2], c[3])
    end
    b.Pic = pic
    b:SetScript("OnEnter", function() b.over = true; pic() end)
    b:SetScript("OnLeave", function() b.over = false; b.down = false; pic() end)
    b:SetScript("OnMouseDown", function() if b.on then b.down = true; pic() end end)
    b:SetScript("OnMouseUp", function() b.down = false; pic() end)
    function b:SetEnabled(e)
        b.on = e and true or false
        if b.on then if self.Enable then self:Enable() end else if self.Disable then self:Disable() end end
        pic()
    end
    function b:SetStyle(s) b.style = s; pic() end
    return b
end
local function coin(parent, size) return artTex(parent, size and size <= 16 and "marks_coin_16" or (size and size <= 32 and "marks_coin_32" or "marks_coin_64"), size, size, "OVERLAY") end
local function bar(parent, w, h)
    local o = CreateFrame("Frame", nil, parent)
    o:SetSize(w, h)
    o.frame = nine(o, "progress_bar_frame", 18, h / 48, "BACKGROUND", 1)
    local fill = CreateFrame("Frame", nil, o)
    fill:SetPoint("TOPLEFT", 0, 0); fill:SetHeight(h)
    fill.art = nine(fill, "progress_bar_fill", 18, h / 48, "ARTWORK", 1)
    o.fill = fill
    function o:SetFrac(fr)
        fr = math.max(0, math.min(1, fr or 0))
        local minw = 36 * (h / 48)
        if fr <= 0 then fill:Hide() else fill:Show(); fill:SetWidth(math.max(minw, (self:GetWidth() or w) * fr)) end
    end
    return o
end

----------------------------------------------------------------------
-- A small question box and a pick-one box, shared by every button that needs input
----------------------------------------------------------------------
local function ensureAsk()
    if P.askDlg then return P.askDlg end
    local UI = GuildOS.UI
    local d = CreateFrame("Frame", "OutlawOSMarksAsk", UIParent, "BackdropTemplate")
    d:SetSize(420, 170); d:SetPoint("CENTER", 0, 80); d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true); d:EnableMouse(true)
    backdrop(d); d:Hide()
    tinsert(UISpecialFrames, "OutlawOSMarksAsk")
    d.title = txt(d, 18, HEAD); d.title:SetPoint("TOPLEFT", 16, -14)
    d.prompt = txt(d, 12, SOFT); d.prompt:SetPoint("TOPLEFT", 16, -42); d.prompt:SetWidth(388); d.prompt:SetWordWrap(true)
    d.input = UI:CreateInput(d, 388, 26, { placeholder = "", max = 40 }); d.input:SetPoint("TOPLEFT", 16, -84)
    d.ok = UI:CreateButton(d, "OK", 100, 26); d.ok:SetPoint("BOTTOMRIGHT", -16, 14)
    d.cancel = UI:CreateButton(d, "Cancel", 100, 26); d.cancel:SetPoint("RIGHT", d.ok, "LEFT", -8, 0)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    d.ok:SetScript("OnClick", function()
        local cb, v = d.cb, value(d.input)
        d:Hide()
        if cb then cb(v) end
    end)
    P.askDlg = d
    return d
end

function P:Ask(title, prompt, placeholder, max, cb, start)
    local d = ensureAsk()
    d.title:SetText(title); d.prompt:SetText(prompt or "")
    if d.input.SetMaxLetters then d.input:SetMaxLetters(max or 40) end
    d.input:SetText(start or "")
    d.cb = cb
    d:Show()
    if d.input.SetFocus then d.input:SetFocus() end
end

local function ensureChoose()
    if P.chooseDlg then return P.chooseDlg end
    local UI = GuildOS.UI
    local d = CreateFrame("Frame", "OutlawOSMarksChoose", UIParent, "BackdropTemplate")
    d:SetSize(300, 60); d:SetPoint("CENTER", 0, 80); d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true); d:EnableMouse(true)
    backdrop(d); d:Hide()
    tinsert(UISpecialFrames, "OutlawOSMarksChoose")
    d.title = txt(d, 16, HEAD); d.title:SetPoint("TOPLEFT", 14, -12)
    d.btns = {}
    for i = 1, 10 do
        local b = UI:CreateButton(d, "", 272, 26); b:SetPoint("TOPLEFT", 14, -38 - (i - 1) * 30)
        b:SetScript("OnClick", function() local cb, pick = d.cb, b.pick; d:Hide(); if cb then cb(pick) end end)
        d.btns[i] = b
    end
    d.cancel = UI:CreateButton(d, "Cancel", 100, 24)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    P.chooseDlg = d
    return d
end

function P:Choose(title, options, cb)
    local d = ensureChoose()
    d.title:SetText(title)
    local n = math.min(#options, #d.btns)
    for i, b in ipairs(d.btns) do
        local o = options[i]
        if i <= n and o then b.pick = o[1]; setLabel(b, o[2]); b:Show() else b:Hide() end
    end
    d:SetHeight(38 + n * 30 + 40)
    d.cancel:ClearAllPoints(); d.cancel:SetPoint("BOTTOMRIGHT", -14, 10)
    d.cb = cb
    d:Show()
end

local function say(msg, bad)
    P.msgText = msg
    if P.frame and P.frame.msg then
        local c = bad and RED or { 0.55, 0.9, 0.55 }
        P.frame.msg:SetTextColor(c[1], c[2], c[3]); P.frame.msg:SetText(msg or "")
    end
end
local function report(ok, a)
    if ok then say(type(a) == "string" and ("Done: " .. a .. ".") or "Done.") else say(tostring(a or "That did not work."), true) end
    M:Dirty()
    P:Paint()
end

----------------------------------------------------------------------
-- The pages: each gives a list of rows
----------------------------------------------------------------------
local function rarityHex(c) local r = K() and K().RARITY[c.rarity]; return r and r[4] or "ffffff" end
local function days(sec) local d = math.floor(sec / 86400); return d <= 0 and "less than a day" or (d .. (d == 1 and " day" or " days")) end


----------------------------------------------------------------------
-- The Shop page: a shelf of this week's keepsakes, then tiles for the fixed items
----------------------------------------------------------------------
local TILE_ART = { pin4 = "icon_slot4", pin5 = "icon_slot5", frame = "frame_swatch_gilded", line = "marks_coin_stack", tag = "marks_coin", wish = "icon_wishlist",
    boost = "icon_boost", swap = "icon_swap", shout = "icon_shout", bounty = "icon_bounty" }
local PROFILE_TILES = { "pin4", "pin5", "frame", "line", "tag", "wish" }
local SOCIAL_TILES = { "boost", "swap", "shout", "bounty" }
local CARD_FRAME = { common = "card_frame_common", uncommon = "card_frame_uncommon", rare = "card_frame_rare", epic = "card_frame_epic", legendary = "card_frame_epic" }

-- What the button of a fixed item says, whether it can be pressed, and what it does
local function itemAction(it, bal, a, me)
    local def = M.ITEMS[it]
    local have = M:Owns(it)
    local label, dis = "Buy", bal < def.price
    local fn
    if it == "pin4" or it == "pin5" or it == "line" or it == "tag" then if have then label, dis = "Owned", true end end
    if it == "pin5" and not M:Owns("pin4") then dis = true end
    if it == "wish" and a and a.wishSlots >= 2 then label, dis = "All five", true end
    if it == "swap" then label = "Swap" elseif it == "shout" then label = "Write" elseif it == "bounty" then label = "Post" end
    if it == "frame" then
        fn = function()
            local opts = {}
            for _, f in ipairs(M.FRAMES) do if not M:Owns("frame", f[1]) then opts[#opts + 1] = { f[1], f[2] .. " (" .. def.price .. ")" } end end
            if #opts == 0 then return say("You own every frame.", true) end
            P:Choose("Pick a frame", opts, function(id) local ok, r = M:BuyItem("frame", id); report(ok, r) end)
        end
    elseif it == "swap" then
        fn = function()
            local opts = {}
            for id in pairs(M:Bought(me)) do local c = K().BY_ID[id]; if c then opts[#opts + 1] = { id, c.name } end end
            table.sort(opts, function(x, y) return x[2] < y[2] end)
            if #opts == 0 then return say("You have not bought a keepsake here yet.", true) end
            P:Choose("Swap which one?", opts, function(from)
                P:Ask("Swap for...", "Type part of the name of the keepsake you want. It must be the same rarity.", "Keepsake name", 40, function(q)
                    q = q:lower():gsub("^%s+", ""):gsub("%s+$", "")
                    local c1, hit = K().BY_ID[from], nil
                    for _, c in ipairs(K().CATALOG) do
                        if q ~= "" and c.rarity == c1.rarity and c.name:lower():find(q, 1, true) then hit = c; break end
                    end
                    if not hit then return say("No keepsake of that rarity matches.", true) end
                    local ok, r = M:SwapKeepsake(from, hit.id); report(ok, ok and hit.name or r)
                end)
            end)
        end
    elseif it == "shout" then
        fn = function()
            P:Ask("Newsroom shout-out", "One line, up to 60 characters. Every OutlawOS shows it in chat.", "Your line", 60, function(t) local ok, r = M:Shout(t); report(ok, ok and "shout-out sent" or r) end)
        end
    elseif it == "bounty" then
        fn = function()
            P:Ask("Post a bounty", "The dungeon to clear this week. Type its name exactly, as the Bounty Board shows it.", "Dungeon name", 40, function(t) local ok, r = M:PostBounty(t); report(ok, ok and "bounty posted" or r) end)
        end
    else
        fn = function() local ok, r = M:BuyItem(it); report(ok, r) end
    end
    return label, dis, fn
end

local function buildShop(f)
    local v = CreateFrame("Frame", nil, f)
    f.shopv = v
    v.shelf = CreateFrame("Frame", nil, v)
    v.shelf.art = nine(v.shelf, "panel_parchment", 18, 0.7, "BACKGROUND")
    v.shelfTitle = txt(v.shelf, 17, BROWN); v.shelfTitle:SetPoint("TOPLEFT", 20, -12); v.shelfTitle:SetText("On Sale This Week")
    v.shelfSub = txt(v.shelf, 12, BROWN, "RIGHT"); v.shelfSub:SetPoint("TOPRIGHT", -20, -15); v.shelfSub:SetWidth(260)
    v.cards = {}
    for i = 1, 6 do
        local c = CreateFrame("Frame", nil, v.shelf)
        c.fill = c:CreateTexture(nil, "BACKGROUND"); c.fill:SetPoint("TOPLEFT", 5, -5); c.fill:SetPoint("BOTTOMRIGHT", -5, 5); c.fill:SetColorTexture(0.07, 0.08, 0.12, 0.96)
        c.frame = nine(c, "card_frame_common", 24, 0.4, "BORDER")
        c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(44, 44); c.icon:SetPoint("TOP", 0, -14)
        c.name = txt(c, 11, IVORY, "CENTER"); c.name:SetWidth(100); c.name:SetWordWrap(true); c.name:SetHeight(28); c.name:SetPoint("TOP", c.icon, "BOTTOM", 0, -4)
        c.src = txt(c, 9, SOFT, "CENTER"); c.src:SetWidth(100); c.src:SetPoint("TOP", c.name, "BOTTOM", 0, -1)
        c.plate = CreateFrame("Frame", nil, c); c.plate:SetHeight(20)
        c.plate.art = nine(c.plate, "price_plate", 16, 0.35, "ARTWORK")
        c.coin = coin(c.plate, 14); c.coin:SetPoint("LEFT", 8, 0)
        c.price = txt(c.plate, 11, GOLD, "LEFT"); c.price:SetPoint("LEFT", c.coin, "RIGHT", 4, 0)
        c.btn = mkBtn(c, "Buy", 90, 22, "gold", 11)
        c.btn:SetFrameLevel(c:GetFrameLevel() + 3)
        c.rib = CreateFrame("Frame", nil, c); c.rib:SetSize(62, 18); c.rib:SetPoint("TOPLEFT", 4, -4); c.rib:SetFrameLevel(c:GetFrameLevel() + 2)
        c.rib.tex = artTex(c.rib, "ribbon_festival", 62, 18, "ARTWORK")
        c.rib.txt = txt(c.rib, 9, IVORY, "CENTER"); c.rib.txt:SetPoint("CENTER", -2, 0); c.rib.txt:SetText("Festival")
        c.hit = CreateFrame("Frame", nil, c); c.hit:SetAllPoints(); c.hit:EnableMouse(true)
        c.hit:SetScript("OnEnter", function() if c.tip and GameTooltip then GameTooltip:SetOwner(c, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(c.tip, 1, 1, 1, true); GameTooltip:Show() end end)
        c.hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        v.cards[i] = c
    end
    v.tilesTitle = {}
    v.panels = {}
    for pi, title in ipairs({ "Showcase & Profile", "Social" }) do
        local p = CreateFrame("Frame", nil, v)
        p.art = nine(p, "panel_parchment", 18, 0.7, "BACKGROUND")
        p.title = txt(p, 15, BROWN); p.title:SetPoint("TOPLEFT", 16, -10); p.title:SetText(title)
        p.tiles = {}
        v.panels[pi] = p
    end
    local function mkTile(p, it)
        local t = CreateFrame("Frame", nil, p)
        t.it = it
        t.bg = t:CreateTexture(nil, "BACKGROUND"); t.bg:SetAllPoints(); t.bg:SetColorTexture(0.10, 0.08, 0.05, 0.88)
        t.icon = artTex(t, TILE_ART[it], 34, 34, "ARTWORK"); t.icon:SetPoint("TOPLEFT", 6, -6)
        t.name = txt(t, 11, GOLD); t.name:SetPoint("TOPLEFT", 46, -8); t.name:SetWordWrap(true); t.name:SetHeight(26); t.name:SetText(M.ITEMS[it].name)
        t.coin = coin(t, 14); t.coin:SetPoint("BOTTOMLEFT", 8, 8)
        t.price = txt(t, 11, GOLD); t.price:SetPoint("LEFT", t.coin, "RIGHT", 3, 0); t.price:SetText(tostring(M.ITEMS[it].price))
        t.btn = mkBtn(t, "Buy", 54, 20, "gold", 11); t.btn:SetPoint("BOTTOMRIGHT", -5, 5)
        t.btn:SetFrameLevel(t:GetFrameLevel() + 3)
        t.hit = CreateFrame("Frame", nil, t); t.hit:SetAllPoints(); t.hit:EnableMouse(true)
        t.hit:SetScript("OnEnter", function() if GameTooltip then GameTooltip:SetOwner(t, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(M.ITEMS[it].name, 1, 0.85, 0.4); GameTooltip:AddLine(M.ITEMS[it].info, 1, 1, 1, true); GameTooltip:Show() end end)
        t.hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        p.tiles[#p.tiles + 1] = t
    end
    for _, it in ipairs(PROFILE_TILES) do mkTile(v.panels[1], it) end
    for _, it in ipairs(SOCIAL_TILES) do mkTile(v.panels[2], it) end
    return v
end

function P:LayoutShop()
    local f, v = self.frame, self.frame and self.frame.shopv
    if not v then return end
    local W, H = f:GetWidth() or 0, f:GetHeight() or 0
    if W < 300 then W = 780 end
    if H < 300 then H = 560 end
    local x0, top = 22, 122
    local bw, bh = W - 44, H - top - 34
    v:ClearAllPoints(); v:SetPoint("TOPLEFT", x0, -top); v:SetSize(bw, bh)
    local shelfH = math.max(200, math.floor(bh * 0.55))
    v.shelf:ClearAllPoints(); v.shelf:SetPoint("TOPLEFT", 0, 0); v.shelf:SetSize(bw, shelfH)
    local gap = 8
    local cw = math.floor((bw - 32 - gap * 5) / 6)
    local ch = shelfH - 56
    for i, c in ipairs(v.cards) do
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", 16 + (i - 1) * (cw + gap), -42); c:SetSize(cw, ch)
        c.name:SetWidth(cw - 14); c.src:SetWidth(cw - 14)
        c.plate:ClearAllPoints(); c.plate:SetPoint("BOTTOM", 0, 34); c.plate:SetWidth(cw - 16)
        c.btn:ClearAllPoints(); c.btn:SetPoint("BOTTOM", 0, 10); c.btn:SetWidth(cw - 16); c.btn.label:SetWidth(cw - 22)
    end
    local ph = bh - shelfH - 8
    local pw1 = math.floor((bw - 8) * 0.55)
    local pw2 = bw - 8 - pw1
    v.panels[1]:ClearAllPoints(); v.panels[1]:SetPoint("TOPLEFT", 0, -(shelfH + 8)); v.panels[1]:SetSize(pw1, ph)
    v.panels[2]:ClearAllPoints(); v.panels[2]:SetPoint("TOPLEFT", pw1 + 8, -(shelfH + 8)); v.panels[2]:SetSize(pw2, ph)
    for pi, cols in ipairs({ 3, 2 }) do
        local p = v.panels[pi]
        local n = #p.tiles
        local rows = math.ceil(n / cols)
        local tw = math.floor((p:GetWidth() - 24 - (cols - 1) * 6) / cols)
        local th = math.min(64, math.floor((ph - 40 - (rows - 1) * 6) / rows))
        for i, t in ipairs(p.tiles) do
            local r, c = math.floor((i - 1) / cols), (i - 1) % cols
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", 12 + c * (tw + 6), -34 - r * (th + 6)); t:SetSize(tw, th)
            t.name:SetWidth(tw - 52)
        end
    end
end

function P:PaintShop()
    local f = self.frame
    local v = f.shopv
    self:LayoutShop()
    local me = M.me()
    local bal = M:Balance(me)
    local owned = K() and K():Owned(me) or {}
    local a = M:Calc().fam[M:MyFam() or ""]
    local now = GetServerTime and GetServerTime() or time()
    v.shelfSub:SetText("Changes in " .. days(M:RotationEnds() - now))
    local rot = M:Rotation()
    for i, c in ipairs(v.cards) do
        local r = rot[i]
        local k = r and K().BY_ID[r.id]
        if not k then c:Hide() else
            c:Show()
            local have = owned[r.id]
            c.frame:SetKey(CARD_FRAME[k.rarity] or "card_frame_common")
            c.icon:SetTexture(MEDIA .. k.icon); c.icon:SetTexCoord(0, 1, 0, 1)
            c.name:SetText("|cff" .. rarityHex(k) .. k.name .. "|r")
            c.src:SetText(k.src or "")
            c.price:SetText(tostring(r.price))
            c.rib:SetShown(r.fest and true or false)
            c.tip = k.how
            local label, dis, style = "Buy", false, "gold"
            if have then label, dis, style = "Owned", true, "dark"
            elseif bal < r.price then label, dis, style = "Too Expensive", true, "dark" end
            c.btn:SetStyle(style); setLabel(c.btn, label); c.btn:SetEnabled(not dis)
            c.btn:SetScript("OnClick", function() local ok, a2 = M:BuyKeepsake(r.id); report(ok, a2) end)
        end
    end
    for _, p in ipairs(v.panels) do
        for _, t in ipairs(p.tiles) do
            local label, dis, fn = itemAction(t.it, bal, a, me)
            t.btn:SetStyle(dis and "dark" or "gold"); setLabel(t.btn, label); t.btn:SetEnabled(not dis)
            t.btn:SetScript("OnClick", fn)
            if t.it == "frame" then t.name:SetText(M.ITEMS.frame.name) end
            t.price:SetText(tostring(M.ITEMS[t.it].price))
        end
    end
end

local function giftRows()
    local rows = {}
    rows[#rows + 1] = { header = "Group gifts (everyone's Marks go straight to the person)" }
    rows[#rows + 1] = { icon = artFile("marks_coin_stack"), title = "Start a group gift", sub = "Pick a guildmate and a goal. Anyone can chip in. Birthdays, anniversaries, graduations.", btn = "Start...", fn = function()
        P:Ask("Group gift for...", "Type the guildmate's name.", "Name", 24, function(to)
            P:Ask("Goal", "How many Marks to collect (10 to 1000).", "Goal", 5, function(goal)
                P:Ask("What for?", "A short reason (optional).", "Reason", 40, function(why)
                    local ok, r = M:StartPool(to, tonumber(goal), why); report(ok, ok and "group gift started" or r)
                end)
            end)
        end)
    end }
    for _, p in ipairs(M:Pools()) do
        local done = p.got >= p.target
        rows[#rows + 1] = { title = "For " .. p.to .. (p.note and (": " .. p.note) or ""), sub = "Started by " .. M:Proper(p.by) .. ". " .. p.got .. " of " .. p.target .. " Marks" .. (done and " (goal reached)" or ""),
            frac = p.got / math.max(1, p.target), icon = artFile("icon_wishlist"), btn = "Chip in...", fn = function()
                P:Ask("Chip in", "How many Marks for " .. p.to .. "? (1 to " .. M.GIFT_MAX .. ")", "Marks", 3, function(n)
                    local ok, name = M:Gift(p.to, tonumber(n), "group gift", p.pid); report(ok, ok and ("sent to " .. name) or name)
                end)
            end }
    end
    return rows
end


local function profileRows()
    local rows = {}
    local me = M.me()
    local fx = M:FlairOf(me)
    local a = M:Calc().fam[M:MyFam() or ""] or {}
    rows[#rows + 1] = { header = "What guildmates see" }
    rows[#rows + 1] = { title = "Line: " .. (fx.line or "none"), sub = "Under your name on your profile and in the roster tooltip.", btn = "Edit...", disabled = not M:Owns("line"), fn = function()
        P:Ask("Line under your name", "Up to 40 characters.", "Your line", 40, function(t) local ok, r = M:SetFlair({ line = t }); report(ok, ok and "line saved" or r) end, fx.line)
    end }
    rows[#rows + 1] = { title = "Tag: " .. (fx.tag or "none"), sub = "Beside your name in the roster tooltip.", btn = "Edit...", disabled = not M:Owns("tag"), fn = function()
        P:Ask("Roster tag", "Up to 8 characters.", "Tag", 8, function(t) local ok, r = M:SetFlair({ tag = t }); report(ok, ok and "tag saved" or r) end, fx.tag)
    end }
    local list = M:Wishlist(me)
    local cap = 3 + (a.wishSlots or 0)
    rows[#rows + 1] = { header = "Wishlist (" .. #list .. " of " .. cap .. ")  -  guildmates can send you Marks toward these" }
    for i, id in ipairs(list) do
        local c = K().BY_ID[id]
        if c then
            rows[#rows + 1] = { icon = MEDIA .. c.icon, title = "|cff" .. rarityHex(c) .. c.name .. "|r", sub = c.src or "", btn = "Remove", fn = function()
                local nl = {}
                for j, x in ipairs(list) do if j ~= i then nl[#nl + 1] = x end end
                local ok, r = M:SetWishlist(nl); report(ok, ok and "removed" or r)
            end }
        end
    end
    if #list < cap then
        rows[#rows + 1] = { title = "Add a keepsake", sub = "Type part of its name.", btn = "Add...", fn = function()
            P:Ask("Add to wishlist", "Type part of the keepsake's name.", "Keepsake name", 40, function(q)
                q = q:lower():gsub("^%s+", ""):gsub("%s+$", "")
                local hit
                for _, c in ipairs(K().CATALOG) do if q ~= "" and c.name ~= "???" and c.name:lower():find(q, 1, true) then hit = c; break end end
                if not hit then return say("No keepsake matches that.", true) end
                if K():Owned(me)[hit.id] then return say("You already have that one.", true) end
                local nl = {}
                for _, x in ipairs(list) do if x ~= hit.id then nl[#nl + 1] = x end end
                nl[#nl + 1] = hit.id
                local ok, r = M:SetWishlist(nl); report(ok, ok and hit.name or r)
            end)
        end }
    end
    return rows
end


local function guildRows()
    local rows = {}
    rows[#rows + 1] = { header = "Open bounties" }
    local bs = M:Bounties()
    if #bs == 0 then rows[#rows + 1] = { title = "No open bounties", sub = "Post one in the Shop." } end
    for _, b in ipairs(bs) do
        rows[#rows + 1] = { icon = artFile("icon_bounty"), title = M:Proper(b.poster) .. " posted a bounty on " .. b.dg, sub = b.left .. " of " .. M.BOUNTY_SLOTS .. " rewards left (" .. M.BOUNTY_PAY .. " Marks each). Clear it, then claim.",
            btn = b.mine and "Claimed" or "Claim", disabled = b.mine or b.left <= 0 or b.poster == M:MyFam(), fn = function() local ok, r = M:ClaimBounty(b.key); report(ok, ok and "claimed " .. M.BOUNTY_PAY .. " Marks" or r) end }
    end
    rows[#rows + 1] = { header = "Most generous Outlaws this month" }
    local gen = M:Generous(5)
    if #gen == 0 then rows[#rows + 1] = { title = "No gifts yet", sub = "Send some Marks in the Gifts tab." } end
    local MED = { "medal_gold", "medal_silver", "medal_bronze" }
    for i, g in ipairs(gen) do rows[#rows + 1] = { icon = MED[i] and artFile(MED[i]), title = i .. ".  " .. g.name, sub = g.given .. " Marks given", right = tostring(g.given), col = GOLD } end
    rows[#rows + 1] = { header = "Recent doings" }
    local feed = M:Feed(14)
    if #feed == 0 then rows[#rows + 1] = { title = "Nothing yet", sub = "Purchases, shout-outs and bounties show here." } end
    for _, x in ipairs(feed) do rows[#rows + 1] = { title = M:Proper(x.fam) .. " " .. x.text, sub = date("%b %d", x.at) } end
    return rows
end


local function historyRows()
    local rows = {}
    local who = P.viewName or M.me()
    local isOff = GuildOS:IsOfficer()
    rows[#rows + 1] = { header = "History of " .. M:Proper(M:Fam(who) or who) .. (isOff and "   (officers can look up anyone, void an entry, or grant Marks)" or "") }
    if isOff then
        rows[#rows + 1] = { title = "Look up a member", sub = "See their ledger with entry numbers.", btn = "Look up...", fn = function()
            P:Ask("Look up", "Type a member's name.", "Name", 24, function(n) if n ~= "" then P.viewName = n end; P:Paint() end)
        end }
        rows[#rows + 1] = { title = "Void an entry", sub = "Refunds and undoes the entry. Use the number shown at the start of the line.", btn = "Void...", fn = function()
            P:Ask("Void an entry", "Entry number of " .. who .. ".", "Number", 6, function(n) local ok, r = M:Void(who, n); report(ok, ok and ("voided for " .. r) or r) end)
        end }
        rows[#rows + 1] = { title = "Grant Marks", sub = "For things OutlawOS cannot see: welcoming a recruit, a contest.", btn = "Grant...", fn = function()
            P:Ask("Grant Marks to...", "Type the member's name.", "Name", 24, function(n)
                P:Ask("How many?", "1 to 500.", "Marks", 3, function(amt)
                    P:Ask("Reason", "Shown to the member.", "Reason", 40, function(why) local ok, r = M:Grant(n, tonumber(amt), why); report(ok, ok and ("granted to " .. r) or r) end)
                end)
            end)
        end }
    end
    local list = M:HistoryRows(who)
    if #list == 0 then rows[#rows + 1] = { title = "Nothing yet", sub = "Purchases, gifts and claims show here." } end
    for i, x in ipairs(list) do
        if i <= 36 then
            local amt = x.delta == 0 and "0" or ((x.delta > 0 and "+" or "-") .. math.abs(x.delta))
            rows[#rows + 1] = { title = (x.id and ("#" .. x.id .. "  ") or "") .. (x.void and "(voided) " or "") .. tostring(x.text), sub = date("%b %d, %Y", x.at),
                right = amt, col = x.void and SOFT or (x.delta > 0 and { 0.45, 0.9, 0.45 } or (x.delta < 0 and { 1, 0.45, 0.4 } or SOFT)) }
        end
    end
    return rows
end


local PAGES = {
    shop = { "Shop", nil }, gifts = { "Gifts", giftRows }, profile = { "Profile", profileRows },
    guild = { "Guild", guildRows }, history = { "History", historyRows },
}
local ORDER = { "shop", "gifts", "profile", "guild", "history" }
local BODY = 122

----------------------------------------------------------------------
-- The top strip of the Gifts and Profile pages
----------------------------------------------------------------------
local function buildProfile(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", 22, -BODY); p:SetPoint("TOPRIGHT", -22, -BODY); p:SetHeight(150)
    p.art = nine(p, "panel_parchment", 18, 0.6, "BACKGROUND")
    p.prev = CreateFrame("Frame", nil, p); p.prev:SetPoint("TOPLEFT", 12, -12); p.prev:SetSize(230, 126)
    p.prev.bg = p.prev:CreateTexture(nil, "BACKGROUND"); p.prev.bg:SetAllPoints(); p.prev.bg:SetColorTexture(0.06, 0.06, 0.09, 0.95)
    p.prev.edge = CreateFrame("Frame", nil, p.prev, "BackdropTemplate"); p.prev.edge:SetAllPoints()
    p.prev.edge:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 }); p.prev.edge:SetBackdropBorderColor(0.5, 0.4, 0.2, 1)
    p.prev.hd = txt(p.prev, 10, SOFT); p.prev.hd:SetPoint("TOPLEFT", 10, -8); p.prev.hd:SetText("PROFILE PREVIEW")
    p.prev.name = txt(p.prev, 16, HEAD); p.prev.name:SetPoint("TOPLEFT", 10, -26); p.prev.name:SetWidth(210)
    p.prev.tag = txt(p.prev, 12, GOLD); p.prev.tag:SetPoint("TOPLEFT", 10, -48); p.prev.tag:SetWidth(210)
    p.prev.line = txt(p.prev, 11, SOFT); p.prev.line:SetPoint("TOPLEFT", 10, -66); p.prev.line:SetWidth(210)
    p.ped = {}
    p.pedT = txt(p, 13, BROWN); p.pedT:SetPoint("TOPLEFT", 256, -12); p.pedT:SetText("Showcase pedestals")
    for i = 1, 5 do
        local b = CreateFrame("Button", nil, p); b:SetSize(46, 46); b:SetPoint("TOPLEFT", 256 + (i - 1) * 52, -32)
        b.tex = artTex(b, "pedestal_open", 46, 46, "ARTWORK")
        b:SetScript("OnClick", function() if b.locked then say("Buy another pedestal in the Shop.", true); P:Tab("shop") end end)
        p.ped[i] = b
    end
    p.pedS = txt(p, 11, BROWN); p.pedS:SetPoint("TOPLEFT", 256, -82); p.pedS:SetWidth(270)
    p.frT = txt(p, 13, BROWN); p.frT:SetPoint("TOPLEFT", 256, -100); p.frT:SetText("Showcase frame")
    p.sw = {}
    for i, fr in ipairs(M.FRAMES) do
        local b = CreateFrame("Button", nil, p); b:SetSize(28, 28); b:SetPoint("TOPLEFT", 256 + (i - 1) * 34, -116)
        b.tex = artTex(b, "frame_swatch_" .. fr[1], 28, 28, "ARTWORK")
        b.sel = CreateFrame("Frame", nil, b, "BackdropTemplate"); b.sel:SetPoint("TOPLEFT", -2, 2); b.sel:SetPoint("BOTTOMRIGHT", 2, -2)
        b.sel:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 }); b.sel:SetBackdropBorderColor(1, 0.85, 0.3, 1)
        b.id, b.nm = fr[1], fr[2]
        b:SetScript("OnClick", function()
            if M:Owns("frame", b.id) then
                local ok, r = M:SetFlair({ frame = b.id }); report(ok, ok and "frame set" or r)
            else
                P:Choose(b.nm .. " frame", { { "buy", "Buy for " .. M.ITEMS.frame.price .. " Marks" } }, function() local ok, r = M:BuyItem("frame", b.id); report(ok, r) end)
            end
        end)
        b:SetScript("OnEnter", function() if GameTooltip then GameTooltip:SetOwner(b, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(b.nm, 1, 0.85, 0.4); GameTooltip:AddLine(M:Owns("frame", b.id) and "Click to wear it." or "Click to buy.", 1, 1, 1); GameTooltip:Show() end end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        p.sw[i] = b
    end
    p:Hide()
    return p
end

local function paintProfile(f)
    local p = f.prof
    local me = M.me()
    local fx = M:FlairOf(me)
    p.prev.name:SetText(M:Proper(M:Fam(me) or me))
    p.prev.tag:SetText(fx.tag and ("[" .. fx.tag .. "]") or "")
    p.prev.line:SetText(fx.line or "")
    local col = fx.frame and M.FRAME_BY[fx.frame] and M.FRAME_BY[fx.frame][3]
    if col then p.prev.edge:SetBackdropBorderColor(col[1], col[2], col[3], 1) else p.prev.edge:SetBackdropBorderColor(0.5, 0.4, 0.2, 1) end
    local lim = M:PinLimit(me)
    for i, b in ipairs(p.ped) do
        b.locked = i > lim
        setArt(b.tex, b.locked and "pedestal_locked" or "pedestal_open")
    end
    p.pedS:SetText(lim .. " of 5 unlocked.  Locked ones are bought in the Shop.")
    for _, b in ipairs(p.sw) do
        local own = M:Owns("frame", b.id)
        b.tex:SetAlpha(own and 1 or 0.4)
        b.sel:SetShown(fx.frame == b.id)
    end
end

local function buildGifts(f, UI)
    local g = CreateFrame("Frame", nil, f)
    g:SetPoint("TOPLEFT", 22, -BODY); g:SetPoint("TOPRIGHT", -22, -BODY); g:SetHeight(118)
    g.art = nine(g, "panel_parchment", 18, 0.6, "BACKGROUND")
    g.title = txt(g, 15, BROWN); g.title:SetPoint("TOPLEFT", 16, -10); g.title:SetText("Send Marks")
    local function lab(t, xx) local l = txt(g, 11, BROWN); l:SetPoint("TOPLEFT", xx, -32); l:SetText(t) end
    lab("To", 16); lab("Amount", 210); lab("Note", 290)
    g.name = UI:CreateInput(g, 184, 26, { placeholder = "Name", max = 24 }); g.name:SetPoint("TOPLEFT", 16, -46)
    g.amt = UI:CreateInput(g, 70, 26, { placeholder = "5", max = 3 }); g.amt:SetPoint("TOPLEFT", 210, -46)
    g.note = UI:CreateInput(g, 250, 26, { placeholder = "Optional, 40 characters", max = 40 }); g.note:SetPoint("TOPLEFT", 290, -46)
    g.send = mkBtn(g, "Send", 90, 26, "gold", 13); g.send:SetPoint("TOPLEFT", 550, -46)
    g.allow = txt(g, 11, BROWN); g.allow:SetPoint("TOPLEFT", 16, -82); g.allow:SetWidth(300)
    g.bar = bar(g, 220, 16); g.bar:SetPoint("TOPLEFT", 330, -80)
    g.barT = txt(g.bar, 10, IVORY, "CENTER"); g.barT:SetPoint("CENTER", 0, 0); g.barT:SetWidth(200)
    g.send:SetScript("OnClick", function()
        local ok, name, gave = M:Gift(value(g.name), tonumber(value(g.amt)), value(g.note))
        if ok then say("Sent " .. tostring(gave) .. " Marks to " .. tostring(name) .. "."); g.amt:SetText(""); g.note:SetText("") else say(tostring(name), true) end
        M:Dirty(); P:Paint()
    end)
    if GuildOS.EKO and GuildOS.EKO.AttachNameSuggest then
        pcall(GuildOS.EKO.AttachNameSuggest, g.name, function()
            local out, seen = {}, {}
            for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
                local full = GetGuildRosterInfo(i)
                local sh = full and (full:match("^([^-]+)") or full)
                if sh and not seen[sh:lower()] then seen[sh:lower()] = true; out[#out + 1] = { name = sh, main = sh } end
            end
            return out
        end)
    end
    g:Hide()
    return g
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local function build(parent)
    if P.frame then return P.frame end
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f.dark = f:CreateTexture(nil, "BACKGROUND"); f.dark:SetPoint("TOPLEFT", 8, -8); f.dark:SetPoint("BOTTOMRIGHT", -8, 8); f.dark:SetColorTexture(0.03, 0.04, 0.07, 0.82)
    f.edge = nine(f, "panel_ornate", 28, 0.5, "BORDER")
    f.coin = artTex(f, "marks_coin", 52, 52, "ARTWORK"); f.coin:SetPoint("TOPLEFT", 22, -16)
    f.title = txt(f, 24, HEAD); f.title:SetPoint("TOPLEFT", 84, -18); f.title:SetText("MARKS")
    f.bal = txt(f, 15, GOLD); f.bal:SetPoint("TOPLEFT", 84, -46); f.bal:SetWidth(360)
    f.sub = txt(f, 11, SOFT); f.sub:SetPoint("TOPLEFT", 84, -66); f.sub:SetPoint("RIGHT", -24, 0); f.sub:SetJustifyH("LEFT")
    f.tabs = {}
    for i, id in ipairs(ORDER) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(112, 28); b:SetPoint("TOPLEFT", 22 + (i - 1) * 114, -88)
        b.art = nine(b, "tab_idle", 12, 0.5, "BACKGROUND")
        b.label = txt(b, 13, IVORY, "CENTER"); b.label:SetPoint("CENTER", 0, 1); b.label:SetWidth(104); b.label:SetText(PAGES[id][1])
        b:SetScript("OnClick", function() P:Tab(id) end)
        f.tabs[id] = b
    end
    f.shopv = buildShop(f)
    f.form = buildGifts(f, UI)
    f.prof = buildProfile(f)
    f.scroll, f.content = UI:CreateScrollFrame(f, "OutlawOSMarksScroll")
    f.scroll:SetPoint("TOPLEFT", 22, -BODY); f.scroll:SetPoint("BOTTOMRIGHT", -40, 34)
    if UI.BindScrollChildWidth then UI:BindScrollChildWidth(f.scroll, f.content) end
    f.msg = txt(f, 12, { 0.55, 0.9, 0.55 }); f.msg:SetPoint("BOTTOMLEFT", 24, 14); f.msg:SetWidth(730)
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, f.content)
        r:SetHeight(ROWH); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROWH); r:SetPoint("RIGHT", 0, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetPoint("TOPLEFT", 0, -2); r.bg:SetPoint("BOTTOMRIGHT", 0, 2); r.bg:SetColorTexture(0.10, 0.08, 0.05, 0.8)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(34, 34); r.icon:SetPoint("LEFT", 6, 0)
        r.head = txt(r, 14, GOLD); r.head:SetPoint("LEFT", 8, 0)
        r.title = txt(r, 14, IVORY); r.title:SetPoint("TOPLEFT", 12, -6); r.title:SetWidth(430)
        r.sub = txt(r, 11, SOFT); r.sub:SetPoint("TOPLEFT", 12, -24); r.sub:SetWidth(380)
        r.right = txt(r, 13, GOLD, "RIGHT"); r.right:SetPoint("RIGHT", -128, 0); r.right:SetWidth(90)
        r.bar = bar(r, 150, 12); r.bar:SetPoint("RIGHT", -136, 0)
        r.btn = mkBtn(r, "", 104, 26, "gold", 12); r.btn:SetPoint("RIGHT", -8, 0)
        r.hit = CreateFrame("Frame", nil, r); r.hit:SetAllPoints(); r.hit:EnableMouse(true); r.hit:SetFrameLevel(r:GetFrameLevel())
        r.hit:SetScript("OnEnter", function() if r.tip and GameTooltip then GameTooltip:SetOwner(r, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(r.tip, 1, 1, 1, true); GameTooltip:Show() end end)
        r.hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        r.btn:SetFrameLevel(r:GetFrameLevel() + 3)
        f.rows[i] = r
    end
    f:SetScript("OnShow", function() P.msgText = nil; pcall(M.AutoClaims, M); M:Dirty(); P:Paint() end)
    f:SetScript("OnSizeChanged", function() if P.frame and P.frame:IsVisible() then P:Paint() end end)
    P.frame = f
    M.onChange = function() if f:IsVisible() then P:Paint() end end
    return f
end

function P:Tab(id)
    self.page = id
    if id ~= "history" then self.viewName = nil end
    self:Paint()
end

function P:Paint()
    local f = self.frame
    if not f then return end
    local pg = self.page or "shop"
    local me = M.me()
    local b = M:Breakdown(me)
    f.bal:SetText("Balance: " .. b.balance .. " Marks")
    f.sub:SetText(string.format("Notoriety %d  +  extras %d  +  gifts %d  -  spent %d.   Your rank never drops when you spend.", b.notoriety, b.mentor + b.claims + b.granted + b.bonus, b.gifts, b.spent))
    for id, t in pairs(f.tabs) do
        local on = id == pg
        t.art:SetKey(on and "tab_active" or "tab_idle")
        local c = on and HEAD or IVORY
        t.label:SetTextColor(c[1], c[2], c[3])
    end
    f.shopv:SetShown(pg == "shop")
    f.form:SetShown(pg == "gifts")
    f.prof:SetShown(pg == "profile")
    if pg == "shop" then
        f.scroll:Hide()
        self:PaintShop()
        if self.msgText == nil then f.msg:SetText("") end
        return
    end
    f.scroll:Show()
    local topH = 0
    if pg == "gifts" then
        topH = 126
        local left = M:AllowanceLeft()
        f.form.allow:SetText("Thank-you Marks this week (free, only for giving):")
        f.form.bar:SetFrac(left / math.max(1, M.ALLOWANCE)); f.form.barT:SetText(left .. " of " .. M.ALLOWANCE)
    elseif pg == "profile" then
        topH = 158
        paintProfile(f)
    end
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", 22, -(BODY + topH)); f.scroll:SetPoint("BOTTOMRIGHT", -40, 34)
    local list = PAGES[pg][2]()
    for i, r in ipairs(f.rows) do
        local d = list[i]
        if not d then r:Hide() else
            r:Show(); r.tip = d.tip
            r.bg:SetShown(not d.header)
            if d.header then
                r.head:SetText(d.header); r.head:Show(); r.title:Hide(); r.sub:Hide(); r.right:Hide(); r.btn:Hide(); r.icon:Hide(); r.bar:Hide()
            else
                r.head:Hide(); r.title:Show()
                local ix = d.icon and 48 or 12
                r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", ix, d.sub and -6 or -14)
                r.title:SetText(d.title or "")
                r.sub:ClearAllPoints(); r.sub:SetPoint("TOPLEFT", ix, -24)
                r.sub:SetText(d.sub or ""); r.sub:SetShown(d.sub ~= nil)
                r.right:SetText(d.right or ""); r.right:SetShown(d.right ~= nil)
                local c = d.col or GOLD
                r.right:SetTextColor(c[1], c[2], c[3])
                if d.icon then
                    r.icon:SetTexture(d.icon)
                    local nm = d.icon:match("shop_([%w_]+)%.tga$")
                    local ent
                    for k, v in pairs(ART) do if v[5] == "shop_" .. tostring(nm) then ent = v break end end
                    if ent then r.icon:SetTexCoord(0, ent[1] / ent[3], 0, ent[2] / ent[4]) else r.icon:SetTexCoord(0, 1, 0, 1) end
                    r.icon:Show()
                else r.icon:Hide() end
                if d.frac then r.bar:Show(); r.bar:SetFrac(d.frac) else r.bar:Hide() end
                if d.btn then
                    r.btn:SetStyle(d.disabled and "dark" or "gold")
                    setLabel(r.btn, d.btn); r.btn:Show(); r.btn:SetEnabled(not d.disabled)
                    r.btn:SetScript("OnClick", d.fn)
                else r.btn:Hide() end
            end
        end
    end
    f.content:SetHeight(math.max(1, math.min(#list, ROWS) * ROWH + 8))
    if self.msgText == nil then f.msg:SetText("") end
end

-- The Shop tab of the window (UI/Features.lua) builds it once; every opening goes through that tab.
function P:BuildTab(container) return build(container) end

function P:Open(tab)
    if tab then self.page = tab end
    self.msgText = nil
    local UI = GuildOS.UI
    if UI and UI.OpenWindow then UI:OpenWindow("shop") end
    pcall(M.AutoClaims, M)
    M:Dirty()
    self:Paint()
end
function P:Toggle() self:Open() end

