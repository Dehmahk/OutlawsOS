----------------------------------------------------------------------
-- OutlawOS - the Shop tab (/outlawos marks): Shop, Gifts, Profile, Guild and History pages for Marks.
-- The records and rules are in Modules/Marks.lua; this file only draws and asks.
-- Art: the window's own painted pieces (parchment, gold-cornered cards, gold and red buttons, rarity slots)
-- plus the Shop pack (Media/shop_*.tga, listed in UI/ShopArt.lua).
----------------------------------------------------------------------
local M = GuildOS.Marks
if not M then return end
local P = {}
GuildOS.MarksPanel = P

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local GIFT_ICON = "Interface\\Icons\\INV_Holiday_Christmas_Present_01"
local IVORY, GOLD, SOFT, HEAD = { 0.93, 0.90, 0.83 }, { 0.98, 0.80, 0.42 }, { 0.70, 0.66, 0.58 }, { 0.98, 0.86, 0.58 }
local INK, INKSOFT = { 0.20, 0.12, 0.05 }, { 0.36, 0.25, 0.13 }
local GREEN, REDTXT = { 0.45, 0.90, 0.45 }, { 1, 0.42, 0.36 }
local BODY = 132
local ART = GuildOS.ShopArt or {}

local function K() return GuildOS.Keepsakes end
local function fmt(n)
    n = math.floor(tonumber(n) or 0)
    local s, neg = tostring(math.abs(n)), n < 0
    while true do local k; s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2"); if k == 0 then break end end
    return (neg and "-" or "") .. s
end
local function now() return GetServerTime and GetServerTime() or time() end
local function ago(t)
    local d = now() - (t or 0)
    if d < 3600 then return math.max(1, math.floor(d / 60)) .. "m ago" end
    if d < 86400 then return math.floor(d / 3600) .. "h ago" end
    return math.floor(d / 86400) .. "d ago"
end
local function days(sec) local d = math.floor(sec / 86400); return d <= 0 and "less than a day" or (d .. (d == 1 and " day" or " days")) end

----------------------------------------------------------------------
-- Text and pictures
----------------------------------------------------------------------
local function txt(p, size, col, just, serif)
    local f = p:CreateFontString(nil, "OVERLAY")
    local A = GuildOS.Art
    if serif and A and A.SetSerif then pcall(A.SetSerif, f, size)
    elseif A and A.RefFont then pcall(A.RefFont, f, size) elseif GuildOS.ApplyFont then GuildOS:ApplyFont(f, size) end
    col = col or IVORY
    f:SetTextColor(col[1], col[2], col[3]); f:SetJustifyH(just or "LEFT"); f:SetWordWrap(false)
    if col == INK or col == INKSOFT then f:SetShadowOffset(0, 0) else f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.95) end
    return f
end
local function setLabel(b, s) if b.label and b.label.SetText then b.label:SetText(s) elseif b.SetText then b:SetText(s) end end
local function value(box) local v = box and box.GetText and box:GetText(); return type(v) == "string" and v or "" end
local function tip(frame, fn)
    frame:SetScript("OnEnter", function()
        if not GameTooltip then return end
        GameTooltip:SetOwner(frame, "ANCHOR_RIGHT"); GameTooltip:ClearLines()
        fn(GameTooltip); GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- A whole picture from the Shop pack (which sits in the corner of a power-of-two file)
local function setArt(tex, k)
    local a = ART[k]
    if not a then tex:SetColorTexture(0.2, 0.15, 0.08, 0.8); return end
    tex:SetTexture(MEDIA .. a[5] .. ".tga"); tex:SetTexCoord(0, a[1] / a[3], 0, a[2] / a[4])
end
local function artTex(parent, k, w, h, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    if w then t:SetSize(w, h or w) end
    setArt(t, k)
    return t
end
local function pic(parent, file, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. file .. ".tga")
    return t
end

-- Nine pieces of a picture from the sheet: corners of ix x iy source pixels, drawn d pixels tall.
local SKIN = {
    card = { "mk_panel_dark", 34, 34 }, parch = { "mk_panel_parch", 40, 36 }, inset = { "mk_tile", 26, 26 }, poster = { "mk_poster1", 20, 22 },
    card_common = { "mk_card_common", 24, 24 }, card_uncommon = { "mk_card_uncommon", 24, 24 }, card_rare = { "mk_card_rare", 24, 24 },
    card_epic = { "mk_card_epic", 24, 24 }, card_legendary = { "mk_card_legendary", 24, 24 },
    gold_normal = { "mk_btn_gold_normal", 26, 18 }, gold_hover = { "mk_btn_gold_hover", 26, 18 }, gold_pressed = { "mk_btn_gold_pressed", 26, 18 },
    red_normal = { "mk_btn_red_normal", 26, 18 }, red_hover = { "mk_btn_red_hover", 26, 18 }, red_pressed = { "mk_btn_red_pressed", 26, 18 },
    dark_normal = { "mk_btn_navy_normal", 26, 18 }, dark_hover = { "mk_btn_navy_hover", 26, 18 }, dark_pressed = { "mk_btn_navy_pressed", 26, 18 },
    off = { "mk_btn_grey_b", 26, 18 }, pricey = { "mk_btn_grey_a", 26, 18 },
    tabon = { "mk_tab_active", 18, 16 }, taboff = { "mk_tab_idle", 18, 16 },
}
local function nine(parent, skin, d, layer, sub)
    local o = { tex = {}, d = d }
    for r = 1, 3 do
        for c = 1, 3 do
            local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
            t.r, t.c = r, c
            o.tex[#o.tex + 1] = t
        end
    end
    function o:Skin(k)
        if self.key == k then return end
        self.key = k
        local sk = SKIN[k]; local a = ART[sk[1]]
        if not a then return end
        local w, h, W, H = a[1], a[2], a[3], a[4]
        local ix, iy = sk[2], sk[3]
        local dy = self.d; local dx = math.floor(dy * ix / iy + 0.5)
        local xs, ys = { 0, ix / W, (w - ix) / W, w / W }, { 0, iy / H, (h - iy) / H, h / H }
        for _, t in ipairs(self.tex) do
            local r, c = t.r, t.c
            t:SetTexture(MEDIA .. a[5] .. ".tga")
            t:SetTexCoord(xs[c], xs[c + 1], ys[r], ys[r + 1])
            t:ClearAllPoints()
            local L = (c == 1) and "LEFT" or (c == 3 and "RIGHT" or nil)
            local T = (r == 1) and "TOP" or (r == 3 and "BOTTOM" or nil)
            if L and T then t:SetPoint(T .. L, 0, 0); t:SetSize(dx, dy)
            elseif T then t:SetPoint(T .. "LEFT", dx, 0); t:SetPoint(T .. "RIGHT", -dx, 0); t:SetHeight(dy)
            elseif L then t:SetPoint("TOP" .. L, 0, -dy); t:SetPoint("BOTTOM" .. L, 0, dy); t:SetWidth(dx)
            else t:SetPoint("TOPLEFT", dx, -dy); t:SetPoint("BOTTOMRIGHT", -dx, dy) end
        end
    end
    function o:Vertex(r, g, b, al) for _, t in ipairs(self.tex) do t:SetVertexColor(r, g, b, al or 1) end end
    o:Skin(skin)
    return o
end

local function panel(parent, kind)
    local p = CreateFrame("Frame", nil, parent)
    if kind == "parch" then p.bg = nine(p, "parch", 34, "BACKGROUND") else p.bg = nine(p, "card", 32, "BACKGROUND") end
    return p
end

-- A button: gold, red or dark, with its own hover, pressed and disabled pictures
local function mkBtn(parent, label, w, h, style, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.style = style or "gold"
    b.art = nine(b, b.style .. "_normal", math.max(8, math.floor(h * 0.36)), "BACKGROUND")
    b.label = txt(b, size or 13, INK, "CENTER", true)
    b.label:SetPoint("LEFT", 8, 0); b.label:SetPoint("RIGHT", -8, 0)
    b.label:SetText(label or "")
    b.on = true
    local function look()
        local k
        if not b.on then k = b.pricey and "pricey" or "off"
        elseif b.down then k = b.style .. "_pressed"
        elseif b.over then k = b.style .. "_hover"
        else k = b.style .. "_normal" end
        b.art:Skin(k)
        local c = (b.style == "gold") and INK or IVORY
        if not b.on then c = { 0.82, 0.80, 0.76 } end
        b.label:SetTextColor(c[1], c[2], c[3])
        b.label:SetShadowOffset((b.style == "gold" and b.on) and 0 or 1, (b.style == "gold" and b.on) and 0 or -1)
        b.label:SetPoint("LEFT", 8, b.down and -1 or 0)
    end
    b.Look = look
    b:SetScript("OnEnter", function() b.over = true; look(); if b.tipText and GameTooltip then GameTooltip:SetOwner(b, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(b.tipText, 1, 1, 1, true); GameTooltip:Show() end end)
    b:SetScript("OnLeave", function() b.over = false; b.down = false; look(); if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnMouseDown", function() if b.on then b.down = true; look() end end)
    b:SetScript("OnMouseUp", function() b.down = false; look() end)
    function b:SetEnabled(e)
        b.on = e and true or false
        if b.on then if self.Enable then self:Enable() end else if self.Disable then self:Disable() end end
        look()
    end
    function b:SetStyle(st) if st == "pricey" then b.pricey = true; st = "dark" else b.pricey = nil end; b.style = st; look() end
    look()
    return b
end

P.mkBtn, P.txt = mkBtn, txt   -- shared with the table window (UI/MarksTable.lua)
local function coin(parent, size) return artTex(parent, "mk_coin", size, size, "OVERLAY") end
-- Coin and amount, side by side
local function priceTag(parent, size)
    local o = CreateFrame("Frame", nil, parent); o:SetSize(100, size + 4)
    o.coin = coin(o, size + 2); o.coin:SetPoint("LEFT", 0, 0)
    o.t = txt(o, size, GOLD, "LEFT", true); o.t:SetPoint("LEFT", o.coin, "RIGHT", 5, 0)
    function o:Set(n, col)
        self.t:SetText(fmt(n))
        local c = col or GOLD; self.t:SetTextColor(c[1], c[2], c[3])
        local w = (self.t.GetStringWidth and self.t:GetStringWidth() or 30) + size + 7
        self:SetWidth(w)
    end
    return o
end
local function bar(parent, h)
    local o = CreateFrame("Frame", nil, parent)
    o:SetHeight(h)
    local fr = artTex(o, "mk_bar_frame", nil, nil, "BORDER"); fr:SetAllPoints()
    local pad = math.max(3, math.floor(h * 0.22))
    o.fill = artTex(o, "mk_bar_fill", nil, nil, "ARTWORK")
    o.fill:SetPoint("TOPLEFT", pad + 2, -pad); o.fill:SetPoint("BOTTOMLEFT", pad + 2, pad)
    function o:SetFrac(fr2)
        fr2 = math.max(0, math.min(1, fr2 or 0))
        local w = (self:GetWidth() or 100) - 2 * pad - 4
        if fr2 <= 0 or w <= 0 then self.fill:Hide() else
            self.fill:Show(); self.fill:SetWidth(math.max(4, w * fr2))
            local a = ART.mk_bar_fill
            if a then self.fill:SetTexCoord(0, (a[1] / a[3]) * math.max(0.05, fr2), 0, a[2] / a[4]) end
        end
    end
    return o
end
local function divider(parent)
    local t = artTex(parent, "mk_divider", nil, nil, "ARTWORK")
    t:SetHeight(16)
    return t
end

----------------------------------------------------------------------
-- A small question box and a pick-one box, shared by every button that needs input
----------------------------------------------------------------------
local function dialog(name, w, h)
    local d = CreateFrame("Frame", name, UIParent)
    d:SetSize(w, h); d:SetPoint("CENTER", 0, 80); d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true); d:EnableMouse(true)
    d.bg = nine(d, "card", 32, "BACKGROUND")
    d:Hide()
    tinsert(UISpecialFrames, name)
    return d
end
-- Guild member names for the type-ahead on name prompts (cached for a minute).
function P:GuildNames()
    local t = GetTime and GetTime() or 0
    if self._names and t - (self._namesAt or -999) < 60 then return self._names end
    local out, seen = {}, {}
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    for i = 1, n do
        local nm = GetGuildRosterInfo and GetGuildRosterInfo(i)
        if type(nm) == "string" then
            nm = nm:match("^([^%-]+)") or nm
            if not seen[nm:lower()] then seen[nm:lower()] = true; out[#out + 1] = nm end
        end
    end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    self._names, self._namesAt = out, t
    return out
end

-- Up to `max` names that start with, or otherwise contain, what was typed. Nothing is suggested for an empty box.
function P:Suggest(typed, max)
    typed = (typed or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local out = {}
    if typed == "" then return out end
    local me2 = (M.me and M.me() or ""):lower()
    local names = self:GuildNames()
    for pass = 1, 2 do
        for _, nm in ipairs(names) do
            local l = nm:lower()
            local hit = (pass == 1 and l:sub(1, #typed) == typed) or (pass == 2 and l:sub(1, #typed) ~= typed and l:find(typed, 1, true))
            if hit and l ~= typed and l ~= me2 and #out < max then out[#out + 1] = nm end
        end
    end
    return out
end

local function ensureAsk()
    if P.askDlg then return P.askDlg end
    local UI = GuildOS.UI
    local d = dialog("OutlawOSMarksAsk", 440, 190)
    d.title = txt(d, 20, HEAD, "LEFT", true); d.title:SetPoint("TOPLEFT", 24, -22)
    d.prompt = txt(d, 13, SOFT); d.prompt:SetPoint("TOPLEFT", 24, -52); d.prompt:SetWidth(392); d.prompt:SetWordWrap(true)
    d.input = UI:CreateInput(d, 392, 28, { placeholder = "", max = 40 }); d.input:SetPoint("TOPLEFT", 24, -96)
    d.ok = mkBtn(d, "OK", 110, 32, "gold", 14); d.ok:SetPoint("BOTTOMRIGHT", -24, 20)
    d.cancel = mkBtn(d, "Cancel", 110, 32, "dark", 14); d.cancel:SetPoint("RIGHT", d.ok, "LEFT", -10, 0)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    local function ok()
        local cb, v = d.cb, value(d.input)
        d:Hide()
        if cb then cb(v) end
    end
    d.ok:SetScript("OnClick", ok)
    if d.input.SetScript then d.input:SetScript("OnEnterPressed", ok) end
    -- type-ahead: four name chips under the box; Tab takes the first one
    d.pre = {}
    for i, v in ipairs({ 5, 10, 15, 25, 50, 75, 100 }) do
        local b = mkBtn(d, tostring(v), 52, 26, "dark", 13); b:SetPoint("TOPLEFT", 24 + (i - 1) * 56, -134); b:Hide()
        b:SetScript("OnClick", function() d.input:SetText(tostring(v)); if d.input.SetCursorPosition then d.input:SetCursorPosition(#tostring(v)) end end)
        d.pre[i] = b
    end
    d.chips = {}
    for i = 1, 4 do
        local b = mkBtn(d, "", 94, 24, "dark", 12); b:SetPoint("TOPLEFT", 24 + (i - 1) * 99, -132); b:Hide()
        b:SetScript("OnClick", function()
            if b.pick then d.input:SetText(b.pick); if d.input.SetCursorPosition then d.input:SetCursorPosition(#b.pick) end; d.refresh() end
        end)
        d.chips[i] = b
    end
    function d.refresh()
        local list = d.names and P:Suggest(value(d.input), 4) or {}
        for i, b in ipairs(d.chips) do
            local nm = list[i]
            if nm then b.pick = nm; setLabel(b, nm); b:Show() else b.pick = nil; b:Hide() end
        end
        d.firstPick = list[1]
    end
    if d.input.HookScript then d.input:HookScript("OnTextChanged", function(_, user) if user ~= false then d.refresh() end end) end
    if d.input.SetScript then
        d.input:SetScript("OnTabPressed", function()
            if d.firstPick then d.input:SetText(d.firstPick); if d.input.SetCursorPosition then d.input:SetCursorPosition(#d.firstPick) end; d.refresh() end
        end)
    end
    P.askDlg = d
    return d
end

function P:Ask(title, prompt, placeholder, max, cb, start, presets)
    local d = ensureAsk()
    for i, b in ipairs(d.pre) do b:SetShown(presets and true or false) end
    d.title:SetText(title); d.prompt:SetText(prompt or "")
    if d.input.SetMaxLetters then d.input:SetMaxLetters(max or 40) end
    d.input:SetText(start or "")
    d.cb = cb
    d.names = (placeholder == "Name")
    d:SetHeight((d.names or presets) and 226 or 190)
    d.refresh()
    d:Show()
    if d.input.SetFocus then d.input:SetFocus() end
end

local function ensureChoose()
    if P.chooseDlg then return P.chooseDlg end
    local d = dialog("OutlawOSMarksChoose", 320, 80)
    d.title = txt(d, 18, HEAD, "LEFT", true); d.title:SetPoint("TOPLEFT", 22, -20)
    d.btns = {}
    for i = 1, 10 do
        local b = mkBtn(d, "", 276, 30, "dark", 13); b:SetPoint("TOPLEFT", 22, -50 - (i - 1) * 34)
        b:SetScript("OnClick", function() local cb, p = d.cb, b.pick; d:Hide(); if cb then cb(p) end end)
        d.btns[i] = b
    end
    d.cancel = mkBtn(d, "Cancel", 110, 30, "dark", 13)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    P.chooseDlg = d
    return d
end

-- One button and a Cancel: nothing is bought until it is pressed.
function P:Confirm(title, label, fn)
    P:Choose(title, { { "yes", label } }, function() fn() end)
end

-- A read-only report from Modules/MarksReports.lua in the info box.
function P:Report(id, name)
    local L = M:ReportLines(id, name)
    P:Info("Marks report", table.concat(L, "\n"), nil, nil, 780, 640)
end

function P:Choose(title, options, cb)
    local d = ensureChoose()
    d.title:SetText(title)
    local n = math.min(#options, #d.btns)
    for i, b in ipairs(d.btns) do
        local o = options[i]
        if i <= n and o then b.pick = o[1]; setLabel(b, o[2]); b:Show() else b:Hide() end
    end
    d:SetHeight(50 + n * 34 + 58)
    d.cancel:ClearAllPoints(); d.cancel:SetPoint("BOTTOMRIGHT", -22, 18)
    d.cb = cb
    d:Show()
end

-- A wider dialog with a block of text and, optionally, one action button.
function P:Info(title, body, actLabel, actFn, w, h)
    local d = P.infoDlg
    if not d then
        d = dialog("OutlawOSMarksInfo", 520, 330)
        d.title = txt(d, 20, HEAD, "LEFT", true); d.title:SetPoint("TOPLEFT", 24, -20)
        -- The text sits in a scroll area, so a long report (crate history) never runs under the buttons.
        d.scroll = CreateFrame("ScrollFrame", nil, d)
        d.scroll:SetPoint("TOPLEFT", 24, -58); d.scroll:SetPoint("BOTTOMRIGHT", -24, 64)
        d.scroll:EnableMouseWheel(true)
        d.content = CreateFrame("Frame", nil, d.scroll); d.content:SetSize(472, 10)
        d.scroll:SetScrollChild(d.content)
        d.scroll:SetScript("OnMouseWheel", function(self, delta)
            local max = math.max(0, d.content:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - delta * 36)))
        end)
        d.body = txt(d.content, 15, IVORY, "LEFT"); d.body:SetPoint("TOPLEFT", 0, 0); d.body:SetWidth(472); d.body:SetWordWrap(true); d.body:SetJustifyV("TOP")
        d.act = mkBtn(d, "Go", 220, 32, "gold", 14); d.act:SetPoint("BOTTOMLEFT", 24, 18)
        d.close = mkBtn(d, "Close", 110, 32, "dark", 14); d.close:SetPoint("BOTTOMRIGHT", -22, 18)
        d.close:SetScript("OnClick", function() d:Hide() end)
        P.infoDlg = d
    end
    d.title:SetText(title)
    d.body:SetText(body)
    local W = w or 520
    d.body:SetWidth(W - 48); d.content:SetWidth(W - 48)
    local bh = math.ceil(tonumber(d.body:GetStringHeight()) or 0)
    d.content:SetHeight(math.max(10, bh))
    -- Tall enough for the text (up to 80% of the screen), otherwise scrollable.
    local maxH = math.floor(((UIParent and UIParent:GetHeight()) or 800) * 0.8)
    local H = math.min(maxH, math.max(h or 330, bh + 58 + 64))
    d:SetSize(W, H)
    d.scroll:SetVerticalScroll(0)
    if actLabel and actFn then
        setLabel(d.act, actLabel); d.act:Show()
        d.act:SetScript("OnClick", function() d:Hide(); actFn() end)
    else d.act:Hide() end
    d:Show()
end

local function say(msg, bad)
    P.msgText = msg
    if P.frame and P.frame.msg then
        local c = bad and REDTXT or GREEN
        P.frame.msg:SetTextColor(c[1], c[2], c[3]); P.frame.msg:SetText(msg or "")
    end
end
local function report(ok, a)
    if ok then say(type(a) == "string" and ("Done: " .. a .. ".") or "Done.") else say(tostring(a or "That did not work."), true) end
    M:Dirty()
    P:Paint()
end

local function rarityHex(c) local r = K() and K().RARITY[c.rarity]; return r and r[4] or "ffffff" end
local function rarityRGB(c)
    local h = rarityHex(c)
    return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255
end
local SLOT = { common = "mt_slot_common", uncommon = "mt_slot_uncommon", rare = "mt_slot_rare", epic = "mt_slot_epic", legendary = "mt_slot_legendary" }
local function iconPath(c) return K().IconTex(c) end

-- What a fixed item's button says, whether it can be pressed, and what it does
local function itemAction(it, bal, a, me)
    local def = M.ITEMS[it]
    local have = M:Owns(it)
    local label, dis = "Buy", bal < def.price
    local fn
    if it == "pin4" or it == "pin5" or it == "line" or it == "tag" then if have then label, dis = "Owned", true end end
    if it == "pin5" and not M:Owns("pin4") and not have then dis = true end
    if it == "wish" and a and a.wishSlots >= 2 then label, dis = "All five", true end
    if it == "rollup" and a and a.rollUp >= M.ROLL_UP_MAX then label, dis = "All " .. M.ROLL_UP_MAX, true end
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
                        if q ~= "" and c.shop and c.rarity == c1.rarity and c.name:lower():find(q, 1, true) then hit = c; break end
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
            local E = GuildOS.EKO
            local bt = E and E.Bounties and E:Bounties()
            local board = (bt and E.ParseBounties) and E:ParseBounties(bt.text) or {}
            local opts = {}
            for _, d in ipairs(board) do
                if d.name and d.name ~= "" and #opts < 10 then opts[#opts + 1] = { d.name, (d.tier and (d.tier .. ":  ") or "") .. d.name } end
            end
            if #opts == 0 then return say("There is no Bounty Board this week yet. Ask an officer to post it.", true) end
            P:Choose("Post a bounty on...", opts, function(name) local ok, r = M:PostBounty(name); report(ok, ok and "bounty posted" or r) end)
        end
    else
        fn = function()
            P:Confirm("Buy " .. tostring(def.name) .. " for " .. tostring(def.price) .. " Marks?", "Yes, buy it", function() local ok, r = M:BuyItem(it); report(ok, r) end)
        end
    end
    return label, dis, fn
end

----------------------------------------------------------------------
-- SHOP: this week's shelf, then Showcase & Profile and Social tiles
----------------------------------------------------------------------
local TILE_ART = { pin4 = "mk_ped_silver", pin5 = "mk_ped_gold", frame = "mk_fr_gilded", line = "mk_ic_quill", tag = "mk_ic_shield", wish = "mk_ic_heart",
    boost = "mk_ic_purple", rollup = "mk_ic_star", swap = "mk_ic_swap", shout = "mk_ic_shout", bounty = "mk_ic_scroll" }
local CARD = { common = "card_common", uncommon = "card_uncommon", rare = "card_rare", epic = "card_epic", legendary = "card_legendary" }
local TILE_NAME = { pin4 = "4th Showcase Slot", pin5 = "5th Showcase Slot", frame = "Showcase Frame", line = "Line Under Name", tag = "Roster Tag", wish = "Wishlist Slot",
    boost = "Thank-You Boost", rollup = "Extra Re-roll", swap = "Keepsake Swap", shout = "Newsroom Shout-Out", bounty = "Post a Bounty" }
local PROFILE_TILES = { "pin4", "pin5", "frame", "line", "tag", "wish" }
local SOCIAL_TILES = { "boost", "swap", "rollup", "shout", "bounty" }

local function buildShop(f)
    local v = CreateFrame("Frame", nil, f)
    v.shelf = panel(v, "parch")
    v.shelfTitle = txt(v.shelf, 24, INK, "LEFT", true); v.shelfTitle:SetPoint("TOPLEFT", 30, -20); v.shelfTitle:SetText("On Sale This Week")
    v.shelfSub = txt(v.shelf, 16, INK, "RIGHT", true); v.shelfSub:SetPoint("TOPRIGHT", -30, -24)
    v.reroll = mkBtn(v.shelf, "Re-roll", 230, 30, "dark", 14); v.reroll:SetPoint("TOPRIGHT", -230, -20)
    v.reroll:SetScript("OnClick", function()
        local used, max, price = M:RollInfo()
        if not price then return say("You are out of re-rolls this week.", true) end
        local onShelf, wantN = #M:WishOnShelf(), M:WishUnowned()
        P:Choose("Re-roll?  Wishlist: " .. onShelf .. " on the shelf now, " .. wantN .. " unowned", { { "go", price == 0 and "Yes, it is free" or ("Yes, for " .. price .. " Marks") } }, function() local ok, r = M:Reroll(); report(ok, ok and "re-rolled the shop" or r) end)
    end)
    tip(v.reroll, function(t)
        local used, max, price = M:RollInfo()
        t:AddLine("Re-roll the shop", 1, 0.85, 0.4)
        t:AddLine("Shows a new set of six items (keepsakes and Style items) for you this week. Only you see it. It replaces your current set, so buy what you like first.", 1, 1, 1, true)
        t:AddLine("Used " .. used .. " of " .. max .. " this week. 1st free, then " .. M:RollPrice(2) .. ", " .. M:RollPrice(3) .. ", " .. M:RollPrice(4) .. " Marks. The Extra Re-roll item adds more.", 0.8, 0.8, 0.8, true)
    end)
    v.hint1 = txt(v.shelf, 13, INKSOFT, "LEFT"); v.hint1:SetPoint("TOPLEFT", v.shelf, "TOPLEFT", 350, -12); v.hint1:SetWordWrap(false)
    v.hint2 = txt(v.shelf, 13, INKSOFT, "LEFT"); v.hint2:SetPoint("TOPLEFT", v.hint1, "BOTTOMLEFT", 0, -2); v.hint2:SetWordWrap(false)
    v.past = mkBtn(v.shelf, "Past shelves", 150, 30, "dark", 14); v.past:SetPoint("TOPRIGHT", -470, -20)
    v.past:SetScript("OnClick", function()
        local K0 = K()
        local lines = {}
        for i = 1, 4 do
            local w = math.floor((now() + 3 * 86400) / (7 * 86400)) - i
            local names = {}
            for _, r in ipairs(M:Shelf(w)) do
                local nm
                if r.opt then local o = M.OPT_BY[r.id]; nm = o and o.name or r.id
                else local k = K0 and K0.BY_ID[r.id]; nm = k and k.name or r.id end
                names[#names + 1] = nm
            end
            lines[#lines + 1] = date("%d %b", M:RotationEnds(w) - 7 * 86400) .. " week:  " .. table.concat(names, ", ")
        end
        P:Info("Past shelves", table.concat(lines, "\n\n") .. "\n\nSales come around in a new mix every week, so an item you missed can come back.")
    end)
    v.duo = mkBtn(v.shelf, "Style duo", 190, 30, "gold", 14); v.duo:SetPoint("TOPRIGHT", -630, -20)
    tip(v.duo, function(t) t:AddLine("Style duo", 1, 0.85, 0.4); t:AddLine("Buys both Style items on your shelf for " .. M.DUO_PCT .. "% less than their sale prices.", 1, 1, 1, true) end)
    tip(v.past, function(t) t:AddLine("Past shelves", 1, 0.85, 0.4); t:AddLine("What was on sale in the last four weeks.", 1, 1, 1, true) end)
    v.plank = artTex(v.shelf, "mk_shelf", nil, nil, "BORDER"); v.plank:SetHeight(34)
    v.cards = {}
    for i = 1, 7 do
        local c = CreateFrame("Frame", nil, v.shelf)
        c.bg = nine(c, "card_common", 26, "BACKGROUND")
        c.glow = pic(c, "mt_slot_glow", "BORDER"); c.glow:SetBlendMode("ADD"); c.glow:SetAlpha(0.9)
        c.icon = c:CreateTexture(nil, "ARTWORK", nil, 1)
        c.slot = artTex(c, "mk_frame_square", nil, nil, "ARTWORK"); c.slot:SetDrawLayer("ARTWORK", 3)
        c.owned = artTex(c, "mk_badge_check", 30, 36, "OVERLAY")
        c.name = txt(c, 16, IVORY, "CENTER", true); c.name:SetWordWrap(true)
        c.src = txt(c, 12, SOFT, "CENTER")
        c.price = priceTag(c, 20)
        c.was = txt(c, 13, SOFT, "CENTER"); c.was:SetPoint("BOTTOM", c.price, "TOP", 0, 0)
        c.strike = c:CreateTexture(nil, "OVERLAY"); c.strike:SetColorTexture(0.9, 0.3, 0.3, 0.9); c.strike:SetHeight(1.5)
        c.strike:SetPoint("LEFT", c.was, "LEFT", -2, 0); c.strike:SetPoint("RIGHT", c.was, "RIGHT", 2, 0)
        c.vtxt = txt(c, 22, IVORY, "CENTER", true); c.vtxt:SetPoint("CENTER", c.slot, "CENTER", 0, 0)
        c.star = artTex(c, "mk_ic_star", 30, 30, "OVERLAY"); c.star:SetPoint("TOPLEFT", c.slot, "TOPLEFT", -6, 8); c.star:Hide()
        c.prev = mkBtn(c, "Try on", 70, 22, "dark", 12); c.prev:SetPoint("BOTTOMRIGHT", c.slot, "BOTTOMRIGHT", -6, 6); c.prev:Hide()
        c.btn = mkBtn(c, "Buy", 100, 34, "gold", 15)
        c.rib = CreateFrame("Frame", nil, c); c.rib:SetSize(150, 47); c.rib:SetPoint("TOP", 0, 22)
        c.rib.tex = artTex(c.rib, "mk_ribbon", nil, nil, "ARTWORK"); c.rib.tex:SetAllPoints()
        c.rib.txt = txt(c.rib, 15, IVORY, "CENTER", true); c.rib.txt:SetPoint("CENTER", 0, 3); c.rib.txt:SetText("Festival")
        c.hit = CreateFrame("Frame", nil, c); c.hit:SetAllPoints(); c.hit:EnableMouse(true)
        tip(c.hit, function(t)
            if c.k then t:AddLine(c.k.name, rarityRGB(c.k)); if c.k.how then t:AddLine(c.k.how, 1, 1, 1, true) end
            if c.kTip then t:AddLine(c.kTip, 0.85, 0.8, 0.6, true) end
            elseif c.optTip then t:AddLine(c.optTip[1], 1, 0.85, 0.4); t:AddLine(c.optTip[2], 1, 1, 1, true) end
            if c.saleTip then t:AddLine(c.saleTip, 0.4, 1, 0.5, true) end
        end)
        c.btn:SetFrameLevel(c.hit:GetFrameLevel() + 2); c.rib:SetFrameLevel(c.hit:GetFrameLevel() + 2)
        v.cards[i] = c
    end
    v.panels = {}
    for pi, title in ipairs({ "Showcase & Profile", "Social" }) do
        local p = panel(v, "parch")
        p.title = txt(p, 22, INK, "LEFT", true); p.title:SetPoint("TOPLEFT", 26, -18); p.title:SetText(title)
        p.tiles = {}
        v.panels[pi] = p
    end
    local function mkTile(p, it)
        local t = CreateFrame("Frame", nil, p)
        t.it = it
        t.bg = nine(t, "inset", 22, "BACKGROUND")
        t.name = txt(t, 13, GOLD, "CENTER", true); t.name:SetPoint("TOPLEFT", 12, -18); t.name:SetPoint("TOPRIGHT", -12, -18); t.name:SetWordWrap(true)
        t.name:SetText(TILE_NAME[it])
        t.icon = artTex(t, TILE_ART[it], 64, 64, "ARTWORK")
        if it == "frame" then
            t.sw = {}
            for i, fr in ipairs(M.FRAMES) do if i <= 6 then t.sw[i] = artTex(t, "mk_sw_" .. fr[1], 22, 17, "OVERLAY") end end
        end
        t.price = priceTag(t, 16)
        t.btn = mkBtn(t, "Buy", 80, 28, "gold", 14); t.btn:SetPoint("BOTTOM", 0, 10)
        t.hit = CreateFrame("Frame", nil, t); t.hit:SetAllPoints(); t.hit:EnableMouse(true)
        tip(t.hit, function(g) g:AddLine(M.ITEMS[it].name, 1, 0.85, 0.4); g:AddLine(M.ITEMS[it].info, 1, 1, 1, true) end)
        t.btn:SetFrameLevel(t.hit:GetFrameLevel() + 2)
        p.tiles[#p.tiles + 1] = t
    end
    for _, it in ipairs(PROFILE_TILES) do mkTile(v.panels[1], it) end
    for _, it in ipairs(SOCIAL_TILES) do mkTile(v.panels[2], it) end
    return v
end

local function layoutShop(f)
    local v = f.shopv
    local W, H = f:GetWidth() or 0, f:GetHeight() or 0
    if W < 600 then W = 1000 end
    if H < 500 then H = 700 end
    local bw, bh = W - 36, H - BODY - 16
    v:ClearAllPoints(); v:SetPoint("TOPLEFT", 18, -BODY); v:SetSize(bw, bh)
    local shelfH = math.floor(math.max(330, math.min(470, bh * 0.58)))
    v.shelf:ClearAllPoints(); v.shelf:SetPoint("TOPLEFT", 0, 0); v.shelf:SetSize(bw, shelfH)
    local gap = 18
    local nc = M:Limited() and 7 or 6
    local cw = math.floor(math.min(270, (bw - 60 - gap * (nc - 1)) / nc))
    local ch = shelfH - 98
    local x0 = math.floor((bw - (cw * nc + gap * (nc - 1))) / 2)
    local slot = math.floor(math.min(cw * 0.55, ch * 0.42, 128))
    for i, c in ipairs(v.cards) do
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", x0 + (i - 1) * (cw + gap), -64); c:SetSize(cw, ch)
        c.slot:ClearAllPoints(); c.slot:SetPoint("TOP", 0, -30); c.slot:SetSize(slot, slot * 134 / 129)
        c.glow:ClearAllPoints(); c.glow:SetPoint("CENTER", c.slot, "CENTER", 0, 0); c.glow:SetSize(slot * 1.9, slot * 1.9)
        c.icon:ClearAllPoints(); c.icon:SetPoint("CENTER", c.slot, "CENTER", 0, 0); c.icon:SetSize(slot * 0.78, slot * 0.78)
        c.owned:ClearAllPoints(); c.owned:SetPoint("TOPRIGHT", c.slot, "TOPRIGHT", 12, 10)
        c.name:ClearAllPoints(); c.name:SetPoint("TOP", c.slot, "BOTTOM", 0, -10); c.name:SetWidth(cw - 24)
        c.src:ClearAllPoints(); c.src:SetPoint("TOP", c.name, "BOTTOM", 0, -4); c.src:SetWidth(cw - 24)
        c.btn:ClearAllPoints(); c.btn:SetPoint("BOTTOM", 0, 18); c.btn:SetSize(math.min(cw - 40, 170), 34)
        c.price:ClearAllPoints(); c.price:SetPoint("BOTTOM", c.btn, "TOP", 0, 10)
    end
    v.plank:ClearAllPoints(); v.plank:SetPoint("TOPLEFT", v.cards[1], "BOTTOMLEFT", -24, 10); v.plank:SetPoint("TOPRIGHT", v.cards[nc], "BOTTOMRIGHT", 24, 10)
    local ph = bh - shelfH - 14
    local pw1 = math.floor((bw - 14) * 0.6)
    local pw2 = bw - 14 - pw1
    v.panels[1]:ClearAllPoints(); v.panels[1]:SetPoint("TOPLEFT", 0, -(shelfH + 14)); v.panels[1]:SetSize(pw1, ph)
    v.panels[2]:ClearAllPoints(); v.panels[2]:SetPoint("TOPLEFT", pw1 + 14, -(shelfH + 14)); v.panels[2]:SetSize(pw2, ph)
    for pi, pw in ipairs({ pw1, pw2 }) do
        local p = v.panels[pi]
        local n = #p.tiles
        local tg = 12
        local tw = math.floor((pw - 48 - tg * (n - 1)) / n)
        local th = math.min(ph - 70, 260)
        local isz = math.floor(math.max(40, math.min(84, th - 120, tw - 36)))
        for i, t in ipairs(p.tiles) do
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", 24 + (i - 1) * (tw + tg), -54); t:SetSize(tw, th)
            t.icon:ClearAllPoints(); t.icon:SetSize(isz, isz)
            t.icon:SetPoint("CENTER", t, "CENTER", 0, (t.sw and 14 or 6))
            if t.sw then
                for k, s in ipairs(t.sw) do s:ClearAllPoints(); s:SetPoint("TOP", t.icon, "BOTTOM", (k - 3.5) * 23, -2) end
            end
            t.btn:SetWidth(math.min(tw - 20, 110))
            t.price:ClearAllPoints(); t.price:SetPoint("BOTTOM", t.btn, "TOP", 0, 8)
        end
    end
end

local function paintShop(f)
    local v = f.shopv
    layoutShop(f)
    local me = M.me()
    local bal = M:Balance(me)
    local owned = K() and K():Owned(me) or {}
    local a = M:Calc().fam[M:MyFam() or ""]
    do
        local left = M:RotationEnds() - now()
        if left < 86400 then
            v.shelfSub:SetText("Last day! Changes in " .. math.max(0, math.floor(left / 3600)) .. "h " .. math.max(0, math.floor((left % 3600) / 60)) .. "m")
            v.shelfSub:SetTextColor(0.65, 0.1, 0.1)
        else
            v.shelfSub:SetText("Changes in " .. math.floor(left / 86400) .. "d " .. math.floor((left % 86400) / 3600) .. "h")
            v.shelfSub:SetTextColor(INK[1], INK[2], INK[3])
        end
        local bw0 = v.shelf:GetWidth() or 1000
        local hw = math.max(0, bw0 - 350 - 840)
        v.hint1:SetWidth(hw); v.hint2:SetWidth(hw)
        v.hint1:SetShown(hw > 220); v.hint2:SetShown(hw > 220)
        v.hint1:SetText(M:NextReward() or "")
        local bd, save = M:BestDeal()
        if bd then
            local nm
            if bd.opt then local o = M.OPT_BY[bd.id]; nm = o and o.name else local k0 = K() and K().BY_ID[bd.id]; nm = k0 and k0.name end
            v.hint2:SetText("Best deal you can afford: " .. tostring(nm) .. ", save " .. save .. " Marks (" .. bd.price .. ").")
        else v.hint2:SetText("") end
        local items = {}
        for _, r in ipairs(M:MyRotation()) do if r.opt then items[#items + 1] = r end end
        if #items >= 2 then
            local total, have = 0, false
            for _, r in ipairs(items) do total = total + M.DuoPrice(r.price); if a and a.opts[r.id] then have = true end end
            v.duo:Show()
            setLabel(v.duo, have and "Style duo: owned" or ("Both Style items  " .. total))
            local can = not have and bal >= total
            v.duo:SetStyle(can and "gold" or (have and "dark" or "pricey")); v.duo:SetEnabled(can)
            v.duo:SetScript("OnClick", function()
                P:Choose("Buy both Style items?", { { "go", "Yes, for " .. total .. " Marks (" .. M.DUO_PCT .. "% off the sale)" } }, function()
                    local ok, n2 = M:BuyDuo(); report(ok, ok and "both Style items" or n2)
                end)
            end)
        else v.duo:Hide() end
    end
    do
        local used, max, price = M:RollInfo()
        v.reroll.label:SetText(not price and ("Re-rolled " .. used .. "/" .. max) or (price == 0 and ("Re-roll  free  " .. used .. "/" .. max) or ("Re-roll  " .. price .. "  " .. used .. "/" .. max)))
        v.reroll:SetEnabled(price ~= nil and bal >= price)
    end
    local rot = {}
    for i, r in ipairs(M:MyRotation()) do rot[i] = r end
    do local L = M:Limited(); if L then rot[7] = { id = L.id, price = L.price, lim = true } else rot[7] = nil end end
    for i, c in ipairs(v.cards) do
        local r = rot[i]
        local k = r and not r.opt and K().BY_ID[r.id]
        local o = r and r.opt and M.OPT_BY[r.id]
        c.k, c.optTip, c.saleTip, c.kTip = k or nil, nil, nil, nil
        c.vtxt:SetText(""); c.icon:SetVertexColor(1, 1, 1); c.icon:SetTexCoord(0, 1, 0, 1)
        if not (k or o) then c:Hide() else
            c:Show()
            local have, full = false, r.was
            if k then
                have = owned[r.id]
                c.bg:Skin(CARD[k.rarity] or "card_common")
                local rr, gg, bb = rarityRGB(k)
                c.glow:SetVertexColor(rr, gg, bb, 1)
                c.icon:SetTexture(iconPath(k))
                c.name:SetText("|cff" .. rarityHex(k) .. k.name .. "|r")
                c.src:SetWordWrap(true); c.src:SetText("|cffffd070KEEPSAKE|r  -  " .. ((k.rarity or "common"):gsub("^%l", string.upper)))
                c.kTip = "A collectible for your Keepsakes Collection and Showcase. It is not a game item: you cannot use, wear or trade it in the game. From " .. (k.src or "the Guild") .. "."
            else
                have = M:OptOwned(o.slot, o.id)
                local CO = GuildOS.CrateOpen
                local vis = CO and CO.Visual and CO.Visual("opt:" .. r.id) or { rar = "common" }
                local rar = K().RARITY[vis.rar] or K().RARITY.common
                c.bg:Skin(CARD[vis.rar] or "card_common")
                local hx = rar[4] or "ffffff"
                c.glow:SetVertexColor(tonumber(hx:sub(1, 2), 16) / 255, tonumber(hx:sub(3, 4), 16) / 255, tonumber(hx:sub(5, 6), 16) / 255, 1)
                local isz = (c.slot:GetWidth() or 100) * 0.78
                if vis.tex then
                    c.icon:SetTexture(vis.tex)
                    local wide = vis.wide or 1
                    c.icon:SetSize(isz, math.max(10, isz / wide))
                elseif vis.rgb then
                    c.icon:SetTexture(MEDIA .. "mt_slot_glow.tga"); c.icon:SetVertexColor(vis.rgb[1], vis.rgb[2], vis.rgb[3], 1)
                else
                    c.icon:SetTexture(nil)
                end
                if vis.txt then
                    c.vtxt:SetText(vis.txt)
                    if vis.fontPath then pcall(c.vtxt.SetFont, c.vtxt, vis.fontPath, 24, "") end
                end
                c.name:SetText("|cff" .. hx .. o.name .. "|r")
                c.src:SetText("Style: " .. M.OPT_SLOT[o.slot].label)
                c.optTip = { o.name .. " (" .. M.OPT_SLOT[o.slot].label .. ")", M.OPT_SLOT[o.slot].what or "" }
            end
            c.price:Set(r.price, (bal < r.price and not have) and REDTXT or GOLD)
            if full and full > r.price then
                c.was:SetText("Was " .. full); c.was:Show(); c.strike:Show()
                c.saleTip = (r.pct or M.SALE_PCT) .. "% off this week (normal price " .. full .. " Marks)."
            else c.was:SetText(""); c.was:Hide(); c.strike:Hide() end
            if c.star:IsShown() then c.saleTip = (c.saleTip and (c.saleTip .. "  ") or "") .. "On your wishlist!" end
            c.rib.txt:SetText(r.lim and "Limited" or ((r.pct or M.SALE_PCT) .. "% off"))
            c.rib:SetShown((r.lim or (full and full > r.price)) and true or false)
            if r.lim then
                c.src:SetWordWrap(true)
                c.src:SetText("|cffffd070KEEPSAKE|r  -  never sold again.  Last day: " .. date("%a %d %b", M:LimitedEnds() - 1) .. " (" .. days(M:LimitedEnds() - now()) .. " left)")
                c.saleTip = "Limited drop: after " .. date("%a %d %b", M:LimitedEnds() - 1) .. " it is gone from the Shop for good."
            end
            c.owned:SetShown(have and true or false)
            do
                local wl = false
                if k then for _, wid in ipairs(M:Wishlist(me)) do if wid == r.id then wl = true end end end
                c.star:SetShown(wl and not have and true or false)
                c.prev:SetShown(o and not have and true or false)
                if o then
                    c.prev:SetScript("OnClick", function()
                        M:Preview(o.slot, o.id)
                        P.page = "profile"; P:Paint()
                        say("Trying on " .. o.name .. " for 20 seconds. Nothing was bought.")
                        if C_Timer and C_Timer.After then C_Timer.After(21, function() if P.frame and P.frame:IsShown() then P:Paint() end end) end
                    end)
                end
            end
            local label, dis, style = "Buy", false, "gold"
            if have then label, dis, style = "Owned", true, "dark"
            elseif bal < r.price then label, dis, style = "Too Expensive", true, "pricey" end
            c.btn:SetStyle(style); setLabel(c.btn, label); c.btn:SetEnabled(not dis)
            c.btn:SetScript("OnClick", function()
                local nm = tostring(c.name:GetText() or "this item"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                P:Confirm("Buy " .. tostring(nm) .. " for " .. tostring(r.price) .. " Marks?", "Yes, buy it", function()
                    local ok, a2
                    if r.opt then ok, a2 = M:BuyShelfOpt(r.id) else ok, a2 = M:BuyKeepsake(r.id) end
                    report(ok, a2)
                end)
            end)
        end
    end
    for _, p in ipairs(v.panels) do
        for _, t in ipairs(p.tiles) do
            local label, dis, fn = itemAction(t.it, bal, a, me)
            t.btn:SetStyle(dis and "dark" or "gold"); setLabel(t.btn, label); t.btn:SetEnabled(not dis)
            t.btn:SetScript("OnClick", fn)
            t.price:Set(M.ITEMS[t.it].price, (bal < M.ITEMS[t.it].price and label == "Buy") and REDTXT or GOLD)
            if t.sw then for k2, s in ipairs(t.sw) do s:SetAlpha(M:Owns("frame", M.FRAMES[k2][1]) and 1 or 0.45) end end
        end
    end
end

----------------------------------------------------------------------
-- GIFTS: Send Marks on the left; this week's thank-you Marks and group gifts on the right
----------------------------------------------------------------------
local POOLROWS = 6
local function buildGifts(f, UI)
    local g = CreateFrame("Frame", nil, f)
    g.send = panel(g, "parch")
    local s = g.send
    s.title = txt(s, 26, INK, "LEFT", true); s.title:SetPoint("TOPLEFT", 30, -24); s.title:SetText("Send Marks")
    s.rule = divider(s); s.rule:SetPoint("TOPLEFT", 26, -60); s.rule:SetPoint("TOPRIGHT", -26, -60)
    local function lab(t, y) local l = txt(s, 18, INK, "LEFT", true); l:SetPoint("TOPLEFT", 30, y); l:SetText(t); return l end
    lab("To:", -92); lab("Amount:", -150); lab("Note:", -208)
    s.name = UI:CreateInput(s, 220, 32, { placeholder = "Guildmate", max = 24 }); s.name:SetPoint("TOPLEFT", 130, -84)
    s.coin = coin(s, 26); s.coin:SetPoint("TOPLEFT", 130, -144)
    s.amt = UI:CreateInput(s, 186, 32, { placeholder = "5", max = 4 }); s.amt:SetPoint("TOPLEFT", 164, -142)
    s.note = UI:CreateInput(s, 270, 32, { placeholder = "Optional, 80 characters", max = M.NOTE_MAX }); s.note:SetPoint("TOPLEFT", 130, -200)
    lab("Card:", -266)
    s.occ = nil
    s.occBtn = mkBtn(s, "No card", 220, 32, "dark", 14); s.occBtn:SetPoint("TOPLEFT", 130, -258)
    s.occBtn:SetScript("OnClick", function()
        local opts = { { "none", "No card" } }
        for _, id in ipairs(M.OCC_ORDER) do opts[#opts + 1] = { id, M.OCCASIONS[id] } end
        P:Choose("Send it with a card", opts, function(id) s.occ = (id ~= "none") and id or nil; s.occBtn.label:SetText(s.occ and M.OCCASIONS[s.occ] or "No card") end)
    end)
    s.rules = txt(s, 13, INKSOFT, "LEFT"); s.rules:SetPoint("TOPLEFT", 30, -308); s.rules:SetWidth(330); s.rules:SetWordWrap(true)
    s.go = mkBtn(s, "Send", 220, 48, "gold", 20); s.go:SetPoint("BOTTOM", 0, 30)
    s.go:SetScript("OnClick", function()
        local ok, name, gave, _, free = M:Gift(value(s.name), tonumber(value(s.amt)), value(s.note), nil, s.occ)
        if ok then say("Sent " .. tostring(gave) .. " Marks to " .. tostring(name) .. (free and " (free, Guildmaster gift)." or ".")); s.amt:SetText(""); s.note:SetText(""); s.occ = nil; s.occBtn.label:SetText("No card") else say(tostring(name), true) end
        M:Dirty(); P:Paint()
    end)
    if GuildOS.EKO and GuildOS.EKO.AttachNameSuggest then
        pcall(GuildOS.EKO.AttachNameSuggest, s.name, function()
            local out, seen = {}, {}
            for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
                local full = GetGuildRosterInfo(i)
                local sh = full and (full:match("^([^-]+)") or full)
                if sh and not seen[sh:lower()] then seen[sh:lower()] = true; out[#out + 1] = { name = sh, main = sh } end
            end
            return out
        end)
    end
    g.right = panel(g, "parch")
    local r = g.right
    r.allowT = txt(r, 20, INK, "LEFT", true); r.allowT:SetPoint("TOPLEFT", 30, -26); r.allowT:SetText("Thank-you Marks left this week:")
    r.allowN = txt(r, 20, INK, "RIGHT", true); r.allowN:SetPoint("TOPRIGHT", -30, -26)
    r.bar = bar(r, 24); r.bar:SetPoint("TOPLEFT", 30, -60); r.bar:SetPoint("TOPRIGHT", -30, -60)
    r.allowS = txt(r, 13, INKSOFT, "LEFT"); r.allowS:SetPoint("TOPLEFT", 30, -92); r.allowS:SetText("Free each week and only for giving. They don't come out of your balance.")
    r.poolT = txt(r, 24, INK, "LEFT", true); r.poolT:SetPoint("TOPLEFT", 30, -124); r.poolT:SetText("Group Gifts")
    r.rule = divider(r); r.rule:SetPoint("TOPLEFT", 26, -158); r.rule:SetPoint("TOPRIGHT", -26, -158)
    r.empty = txt(r, 15, INKSOFT, "LEFT"); r.empty:SetPoint("TOPLEFT", 30, -176)
    r.empty:SetText("No group gifts right now. Start one for a birthday, an anniversary or a graduation.")
    r.rows = {}
    for i = 1, POOLROWS do
        local row = CreateFrame("Frame", nil, r)
        row:SetHeight(70)
        row.icon = artTex(row, ({ "mk_gift_red", "mk_gift_green", "mk_gift_blue" })[(i - 1) % 3 + 1], 54, 52, "ARTWORK"); row.icon:SetPoint("LEFT", 0, 0)
        row.t = txt(row, 18, INK, "LEFT", true); row.t:SetPoint("TOPLEFT", 66, -8)
        row.n = txt(row, 13, INKSOFT, "RIGHT"); row.n:SetPoint("TOPRIGHT", -260, -12)
        row.bar = bar(row, 18); row.bar:SetPoint("BOTTOMLEFT", 66, 12); row.bar:SetPoint("BOTTOMRIGHT", -260, 12)
        row.btn = mkBtn(row, "Chip In", 120, 38, "gold", 16); row.btn:SetPoint("RIGHT", 0, 0)
        row.del = mkBtn(row, "Delete", 120, 38, "dark", 14); row.del:SetPoint("RIGHT", row.btn, "LEFT", -8, 0)
        r.rows[i] = row
    end
    r.more = txt(r, 13, INKSOFT, "LEFT")
    r.start = mkBtn(r, "Start a group gift", 250, 46, "gold", 17); r.start:SetPoint("BOTTOM", -270, 26)
    r.cheer = mkBtn(r, "Send a cheer  " .. M.CHEER_PRICE, 250, 46, "gold", 17); r.cheer:SetPoint("BOTTOM", 0, 26)
    r.cheer:SetScript("OnClick", function()
        P:Ask("Cheer for...", "Type the guildmate's name. They see it on their profile for a day. Three a day, one per person.", "Name", 24, function(to)
            local opts = {}
            for _, id in ipairs(M.CHEER_ORDER) do opts[#opts + 1] = { id, M.CHEERS[id] } end
            P:Choose("What do you say?", opts, function(id) local ok, nm = M:Cheer(to, id); report(ok, ok and ("cheered " .. nm) or nm) end)
        end)
    end)
    tip(r.cheer, function(t) t:AddLine("Cheer", 1, 0.85, 0.4); t:AddLine("A short line on a guildmate's profile and My Toon for a day, from you.", 1, 1, 1, true) end)
    r.wrap = mkBtn(r, "Wrap a keepsake  +" .. M.WRAP_FEE, 250, 46, "gold", 17); r.wrap:SetPoint("BOTTOM", 270, 26)
    r.wrap:SetScript("OnClick", function()
        P:Ask("Wrap a keepsake for...", "Type the guildmate's name. You pay this week's shop price plus " .. M.WRAP_FEE .. ". It goes straight into their collection.", "Name", 24, function(to)
            local opts, rot = {}, M:MyRotation()
            for i, rr in ipairs(rot) do
                local k = K() and K().BY_ID[rr.id]
                local o2 = rr.opt and M.OPT_BY[rr.id]
                if k and i <= 10 then opts[#opts + 1] = { rr.id, k.name .. "  (" .. (rr.price + M.WRAP_FEE) .. ")" }
                elseif o2 and i <= 10 then opts[#opts + 1] = { rr.id, o2.name .. " [" .. M.OPT_SLOT[o2.slot].label .. "]  (" .. (rr.price + M.WRAP_FEE) .. ")" } end
            end
            P:Choose("Which one?", opts, function(id)
                P:Ask("A note", "Up to " .. M.NOTE_MAX .. " characters. Optional.", "Note", M.NOTE_MAX, function(note)
                    local ok, nm, kn = M:GiftKeepsake(to, id, note ~= "" and note or nil); report(ok, ok and ("wrapped " .. tostring(kn) .. " for " .. tostring(nm)) or nm)
                end)
            end)
        end)
    end)
    r.start:SetScript("OnClick", function()
        P:Ask("Group gift for...", "Type the guildmate's name.", "Name", 24, function(to)
            P:Ask("Goal", "How many Marks to collect (10 to 1000).", "Goal", 5, function(goal)
                P:Ask("What for?", "A short reason (optional, up to " .. M.NOTE_MAX .. " characters). The person it is for will not see it until you give it.", "Reason", M.NOTE_MAX, function(why)
                    local ok, res = M:StartPool(to, tonumber(goal), why); report(ok, ok and "group gift started" or res)
                end)
            end)
        end)
    end)
    g:Hide()
    return g
end

local function paintGifts(f)
    local g = f.gifts
    local W, H = f:GetWidth() or 1000, f:GetHeight() or 700
    local bw, bh = W - 36, H - BODY - 16
    g:ClearAllPoints(); g:SetPoint("TOPLEFT", 18, -BODY); g:SetSize(bw, bh)
    local lw = 420
    local hh = math.min(bh, 470)
    g.send:ClearAllPoints(); g.send:SetPoint("TOPLEFT", 0, 0); g.send:SetSize(lw, hh)
    g.right:ClearAllPoints(); g.right:SetPoint("TOPLEFT", lw + 16, 0); g.right:SetSize(bw - lw - 16, hh)
    if M:IsGM() then g.send.rules:SetText("Guildmaster gifts cost you nothing and have no daily limit (up to " .. M.STAFF_GIFT_MAX .. " each). Not to your own alts.")
    elseif GuildOS:IsOfficer() then g.send.rules:SetText("Officers are not held to the usual limits: up to " .. M.STAFF_GIFT_MAX .. " Marks per gift, any number a day, from your own balance. Your thank-you Marks go first. Not to your own alts.")
    else g.send.rules:SetText("Up to " .. M.GIFT_MAX .. " Marks per gift. Your thank-you Marks go first; after that, up to " .. M.PAID_PER_DAY .. " a day from your own balance. Not to your own alts.") end
    local r = g.right
    local left = M:AllowanceLeft()
    r.allowN:SetText(left .. " of " .. M.ALLOWANCE)
    r.bar:SetFrac(left / math.max(1, M.ALLOWANCE))
    local pools = M:Pools()
    local fit = math.max(1, math.min(POOLROWS, math.floor((hh - 176 - 90) / 76)))
    r.empty:SetShown(#pools == 0)
    for i, row in ipairs(r.rows) do
        local p = pools[i]
        if not p or i > fit then row:Hide() else
            row:Show()
            row:ClearAllPoints(); row:SetPoint("TOPLEFT", 30, -168 - (i - 1) * 76); row:SetPoint("TOPRIGHT", -30, -168 - (i - 1) * 76)
            row.t:SetText("For " .. p.to .. (p.note and (": " .. p.note) or ""))
            row.n:SetText(fmt(p.got) .. " of " .. fmt(p.target) .. " Marks" .. (p.req and "  (delete requested)" or ""))
            row.bar:SetFrac(p.got / math.max(1, p.target))
            row.btn:SetScript("OnClick", function()
                P:Ask("Chip in", "How many Marks for " .. p.to .. "? (1 to " .. M.GIFT_MAX .. ")", "Marks", 3, function(n)
                    local ok, name = M:Gift(p.to, tonumber(n), "group gift", p.pid); report(ok, ok and ("sent to " .. name) or name)
                end, nil, true)
            end)
            -- the person who started it can take it back; once anyone has chipped in, an officer has to agree (officers can always delete)
            local officer = GuildOS:IsOfficer()
            local mineP = p.by == M:MyFam()
            row.del:SetShown(officer or mineP)
            if officer then setLabel(row.del, "Delete"); row.del:SetEnabled(true)
            elseif p.n == 0 then setLabel(row.del, "Delete"); row.del:SetEnabled(true)
            elseif p.req then setLabel(row.del, "Requested"); row.del:SetEnabled(false)
            else setLabel(row.del, "Ask to delete"); row.del:SetEnabled(true) end
            row.del:SetScript("OnClick", function()
                local body = (officer or p.n == 0) and ("Delete the group gift for " .. p.to .. "? " .. (p.n > 0 and "Every chip-in is given back to the people who made it." or "Nobody has chipped in yet."))
                    or ("Ask an officer to delete the group gift for " .. p.to .. "? " .. p.n .. " chip-in(s) will be given back if they agree.")
                P:Info("Group gift", body, (officer or p.n == 0) and "Yes, delete it" or "Send the request", function()
                    local ok, res = M:CancelPool(p.pid)
                    report(ok, ok and (res == "requested" and "request sent to the officers" or "group gift deleted, chip-ins returned") or res)
                end)
            end)
        end
    end
    r.more:ClearAllPoints(); r.more:SetPoint("TOPLEFT", 30, -168 - fit * 76)
    r.more:SetText(#pools > fit and ("and " .. (#pools - fit) .. " more") or "")
end

----------------------------------------------------------------------
-- PROFILE: what guildmates see, the Showcase, frames and the wishlist
----------------------------------------------------------------------
local function buildProfile(f)
    local p = CreateFrame("Frame", nil, f)
    p.card = panel(p, "card")
    local c = p.card
    c.ring = CreateFrame("Frame", nil, c); c.ring:SetSize(128, 150); c.ring:SetPoint("LEFT", 28, 0)
    c.port = c.ring:CreateTexture(nil, "ARTWORK"); c.port:SetPoint("TOPLEFT", 14, -14); c.port:SetPoint("BOTTOMRIGHT", -14, 14)
    c.pframe = artTex(c.ring, "mk_frame_square", nil, nil, "OVERLAY"); c.pframe:SetAllPoints()
    c.name = txt(c, 28, { 0.78, 0.55, 1 }, "LEFT", true); c.name:SetPoint("TOPLEFT", c.ring, "TOPRIGHT", 24, -14)
    c.tag = txt(c, 20, IVORY, "LEFT", true); c.tag:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -8)
    c.line = txt(c, 16, IVORY, "LEFT"); c.line:SetPoint("TOPLEFT", c.tag, "BOTTOMLEFT", 0, -8)
    c.tav = txt(c, 14, { 0.75, 0.7, 0.6 }, "LEFT"); c.tav:SetPoint("TOPLEFT", c.line, "BOTTOMLEFT", 0, -10)
    c.eTag = mkBtn(c, "Edit tag", 120, 30, "dark", 13); c.eTag:SetPoint("BOTTOMRIGHT", -26, 22)
    c.eLine = mkBtn(c, "Edit line", 120, 30, "dark", 13); c.eLine:SetPoint("RIGHT", c.eTag, "LEFT", -10, 0)
    c.eTag:SetScript("OnClick", function()
        local fx = M:FlairOf(M.me())
        P:Ask("Roster tag", "Up to 8 characters.", "Tag", 8, function(t) local ok, r = M:SetFlair({ tag = t }); report(ok, ok and "tag saved" or r) end, fx.tag)
    end)
    c.eLine:SetScript("OnClick", function()
        local fx = M:FlairOf(M.me())
        P:Ask("Line under your name", "Up to 40 characters.", "Your line", 40, function(t) local ok, r = M:SetFlair({ line = t }); report(ok, ok and "line saved" or r) end, fx.line)
    end)
    p.show = panel(p, "parch")
    local s = p.show
    s.title = txt(s, 24, INK, "LEFT", true); s.title:SetPoint("TOPLEFT", 28, -22); s.title:SetText("Showcase")
    s.sub = txt(s, 14, INKSOFT, "RIGHT"); s.sub:SetPoint("TOPRIGHT", -28, -28)
    s.shelfB = mkBtn(s, "Shelf 1", 90, 26, "dark", 13); s.shelfB:SetPoint("TOPRIGHT", -170, -20)
    s.shelfB:SetScript("OnClick", function() P.shelf = ((P.shelf or 1) == 1) and 2 or 1; P:Paint() end)
    s.ped = {}
    for i = 1, 5 do
        local b = CreateFrame("Button", nil, s)
        b.base = artTex(b, "mk_ped_silver", nil, nil, "ARTWORK"); b.base:SetPoint("BOTTOM", 0, 28)
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.cap = txt(b, 14, INK, "CENTER", true); b.cap:SetPoint("BOTTOM", 0, 4)
        b:SetScript("OnClick", function() if b.locked then P:Tab("shop") end end)
        tip(b, function(t)
            if b.k then t:AddLine(b.k.name, rarityRGB(b.k)) elseif b.locked then t:AddLine("Locked", 1, 0.85, 0.4); t:AddLine("Buy this pedestal in the Shop.", 1, 1, 1)
            else t:AddLine("Empty pedestal", 1, 0.85, 0.4); t:AddLine("Pin a keepsake from your Keepsakes to show it here.", 1, 1, 1, true) end
        end)
        s.ped[i] = b
    end
    p.frames = panel(p, "card")
    local fr = p.frames
    fr.title = txt(fr, 22, HEAD, "LEFT", true); fr.title:SetPoint("TOPLEFT", 28, -22); fr.title:SetText("Frame Picker")
    fr.none = mkBtn(fr, "No frame", 110, 28, "dark", 13); fr.none:SetPoint("TOPRIGHT", -26, -18)
    fr.none:SetScript("OnClick", function() local ok, r = M:SetFlair({ frame = "none" }); report(ok, ok and "frame removed" or r) end)
    fr.sw = {}
    for i, def in ipairs(M.FRAMES) do
        local b = CreateFrame("Button", nil, fr)
        b.sel = pic(b, "mt_slot_glow", "BACKGROUND"); b.sel:SetBlendMode("ADD"); b.sel:SetVertexColor(1, 0.8, 0.3, 1)
        b.fill = b:CreateTexture(nil, "BORDER"); b.fill:SetColorTexture(0.04, 0.06, 0.1, 0.9)
        b.tex = artTex(b, "mk_fr_" .. def[1], nil, nil, "ARTWORK")
        b.lock = artTex(b, "mk_icon_lockb", 30, 38, "OVERLAY"); b.lock:SetPoint("CENTER", b.tex, "CENTER", 0, 0)
        b.nm = txt(b, 14, IVORY, "CENTER", true); b.nm:SetPoint("BOTTOM", 0, 2); b.nm:SetText(def[2])
        b.id, b.name = def[1], def[2]
        b:SetScript("OnClick", function()
            if M:Owns("frame", b.id) then local ok, r = M:SetFlair({ frame = b.id }); report(ok, ok and "frame set" or r)
            else
                local price, sh = M.ITEMS.frame.price, M:Shards()
                local choices = { { "buy", "Buy for " .. price .. " Marks" } }
                if sh >= price then choices[#choices + 1] = { "shard", "Use " .. price .. " Shards (you have " .. sh .. ")" } end
                choices[#choices + 1] = { "try", "Try it on for 20 seconds" }
                P:Choose(b.name .. " frame", choices, function(pick)
                    if pick == "shard" then local ok, r = M:BuyWithShards("frame:" .. b.id); report(ok, r)
                    elseif pick == "try" then if M:Preview("frame", b.id) then P:Paint(); if C_Timer and C_Timer.After then C_Timer.After(20.5, function() P:Paint() end) end end
                    else local ok, r = M:BuyItem("frame", b.id); report(ok, r) end
                end)
            end
        end)
        b.newt = txt(b, 11, { 1, 0.45, 0.4 }, "CENTER", true); b.newt:SetText("NEW")
        tip(b, function(t)
            t:AddLine(b.name .. " frame", 1, 0.85, 0.4); t:AddLine(M:Owns("frame", b.id) and "Click to wear it." or ("Click to buy it for " .. M.ITEMS.frame.price .. " Marks, or try it on."), 1, 1, 1)
            local st = M:SetOf("frame:" .. b.id)
            if st then t:AddLine("Set: " .. st.name .. " (" .. st.have .. " of " .. st.total .. ")", 0.6, 0.85, 1) end
        end)
        fr.sw[i] = b
    end
    p.wish = panel(p, "card")
    local w = p.wish
    w.title = txt(w, 22, HEAD, "LEFT", true); w.title:SetPoint("TOPLEFT", 28, -22)
    w.sub = txt(w, 13, SOFT, "LEFT"); w.sub:SetPoint("TOPLEFT", 28, -50); w.sub:SetText("Guildmates see these and can send you Marks toward them.")
    w.slots = {}
    for i = 1, 5 do
        local b = CreateFrame("Frame", nil, w)
        b.slot = artTex(b, "mk_wish_empty", nil, nil, "ARTWORK"); b.slot:SetPoint("TOP", 0, 0)
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.plus = artTex(b, "mk_icon_lockb", 30, 38, "OVERLAY")
        b.btn = mkBtn(b, "Remove", 80, 26, "red", 12); b.btn:SetPoint("BOTTOM", 0, 0)
        b.hit = CreateFrame("Frame", nil, b); b.hit:SetPoint("TOPLEFT", 0, 0); b.hit:SetPoint("BOTTOMRIGHT", 0, 30); b.hit:EnableMouse(true)
        tip(b.hit, function(t) if b.k then t:AddLine(b.k.name, rarityRGB(b.k)); if b.k.how then t:AddLine(b.k.how, 1, 1, 1, true) end else t:AddLine(b.locked and "Buy a wishlist slot in the Shop." or "Add a keepsake you want.", 1, 1, 1) end end)
        w.slots[i] = b
    end
    p:Hide()
    return p
end

local function wishAdd(me, list)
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
end

local function paintProfile(f)
    local p = f.prof
    local W, H = f:GetWidth() or 1000, f:GetHeight() or 700
    local bw, bh = W - 36, H - BODY - 16
    p:ClearAllPoints(); p:SetPoint("TOPLEFT", 18, -BODY); p:SetSize(bw, bh)
    local lw = math.floor((bw - 16) * 0.5)
    local rw = bw - 16 - lw
    local cardH = 200
    local fullH = math.min(bh, 560)
    p.card:ClearAllPoints(); p.card:SetPoint("TOPLEFT", 0, 0); p.card:SetSize(lw, cardH)
    p.show:ClearAllPoints(); p.show:SetPoint("TOPLEFT", 0, -(cardH + 16)); p.show:SetSize(lw, fullH - cardH - 16)
    local frH = math.floor(fullH * 0.5)
    p.frames:ClearAllPoints(); p.frames:SetPoint("TOPLEFT", lw + 16, 0); p.frames:SetSize(rw, frH)
    p.wish:ClearAllPoints(); p.wish:SetPoint("TOPLEFT", lw + 16, -(frH + 16)); p.wish:SetSize(rw, fullH - frH - 16)

    local me = M.me()
    local fx = M:FlairOf(me)
    local a = M:Calc().fam[M:MyFam() or ""] or {}
    local c = p.card
    if SetPortraitTexture then pcall(SetPortraitTexture, c.port, "player") end
    do
        local tt = M:TitleOf(me)
        local nr, ng2, nb = M:NameRGB(me)
        c.name:SetText(M:Proper(M:Fam(me) or me) .. (tt and ("|cffd9bd7a, " .. tt .. "|r") or ""))
        c.name:SetTextColor(nr or 0.78, ng2 or 0.55, nb or 1)
    end
    c.tag:SetText(fx.tag and ("[" .. fx.tag .. "]") or "|cff8a8070No roster tag|r")
    c.line:SetText(fx.line or "|cff8a8070No line under your name|r")
    do   -- the tavern record: wins and losses at the Marks table, and how far off the two stake keepsakes are
        local fam = M:MyFam()
        local a = fam and M:Calc().fam[fam]
        local won, lost, net, big = 0, 0, 0, 0
        if a then
            for _, inc in ipairs(a.incoming or {}) do if inc.gam then won = won + 1; net = net + inc.amt; big = math.max(big, inc.amt) end end
            for _, e in ipairs(a.history or {}) do if e.k == "gamble" then lost = lost + 1; net = net - e.amt end end
        end
        if won + lost == 0 then c.tav:SetText("Tavern: no games yet. Type /table to practice.")
        else
            local hi, lo = (a.gWon500 or 0) > 0, (a.gLost500 or 0) > 0
            c.tav:SetText(string.format("Tavern: %d won, %d lost, %s%d Marks net, biggest win %d.   High Roller %s, Gambler %s.",
                won, lost, net >= 0 and "+" or "", net, big, hi and "earned" or "needs a 500 win", lo and "earned" or "needs a 500 loss"))
        end
    end
    setArt(c.pframe, (fx.frame and M.FRAME_BY[fx.frame]) and ("mk_fr_" .. fx.frame) or "mk_frame_square")
    c.eTag:SetEnabled(M:Owns("tag")); c.eTag.tipText = (not M:Owns("tag")) and "Buy a Roster Tag in the Shop first." or nil
    c.eLine:SetEnabled(M:Owns("line")); c.eLine.tipText = (not M:Owns("line")) and "Buy a Line Under Name in the Shop first." or nil

    local s = p.show
    local lim = M:PinLimit(me)
    local pins = K() and K().ShowcaseOf and K():ShowcaseOf(me) or {}
    s.sub:SetText(lim .. " of " .. (M:Owns("shelf2") and 10 or 5) .. " unlocked")
    if lim <= 5 then P.shelf = 1 end
    local shelf = P.shelf or 1
    s.shelfB:SetShown(lim > 5); setLabel(s.shelfB, "Shelf " .. shelf)
    local sw, sh = lw, fullH - cardH - 16
    if GuildOS.MarksFX then
        pcall(GuildOS.MarksFX.ShowBack, s, me, 22, 62, 22, 14 + (fx.st and 44 or 0) + (fx.cp and 22 or 0))
        pcall(GuildOS.MarksFX.ShelfLight, s, me, 22, 62, 22, 14 + (fx.st and 44 or 0) + (fx.cp and 22 or 0))
        local nOwn, nTot = 0, 0
        if K() and K().Count then local okc, n1, n2 = pcall(K().Count, K(), me); if okc then nOwn, nTot = n1 or 0, n2 or 0 end end
        pcall(GuildOS.MarksFX.Stand, s, me, nOwn, nTot, 28, 14, sw - 56)
    end
    local pw = math.floor((sw - 56) / 5)
    local base = math.floor(math.min(pw - 20, sh - 120, 150))
    local extra = (fx.st and 42 or 0) + (fx.cp and 22 or 0)
    for i, b in ipairs(s.ped) do
        b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", 28 + (i - 1) * pw, 20 + extra); b:SetSize(pw, sh - 76 - extra)
        b.base:ClearAllPoints(); b.base:SetPoint("BOTTOM", 0, 28); b.base:SetSize(base, base * 1.08)
        local idx = (shelf - 1) * 5 + i
        b.locked = idx > lim
        local pin = pins[idx]
        b.k = (not b.locked) and pin and K().BY_ID[pin.id] or nil
        setArt(b.base, b.locked and "mk_ped_locked" or (b.k and "mk_ped_gold" or "mk_ped_silver"))
        b.icon:ClearAllPoints(); b.icon:SetPoint("CENTER", b.base, "CENTER", 0, base * 0.17); b.icon:SetSize(base * 0.42, base * 0.42)
        if b.k then b.icon:SetTexture(iconPath(b.k)); b.icon:Show() else b.icon:Hide() end
        if GuildOS.MarksFX then pcall(GuildOS.MarksFX.Peg, b, me, idx, b.k ~= nil, pin and pin.rec and pin.rec.at, true, function() P:Paint() end, not b.locked) end
        b.cap:SetText(b.locked and "Buy in Shop" or (b.k and "" or "Empty"))
        do local cc = fx.sb and IVORY or INK; b.cap:SetTextColor(cc[1], cc[2], cc[3]) end
        b.cap:SetWidth(pw - 4)
    end

    local fr = p.frames
    local fw, fh = rw - 56, frH - 70
    local fcols = math.max(3, math.ceil(#fr.sw / 2))
    local cw, chh = math.floor(fw / fcols), math.floor(fh / 2)
    local sz = math.floor(math.min(cw - 14, chh - 30, 96))
    for i, b in ipairs(fr.sw) do
        local col2, row = (i - 1) % fcols, math.floor((i - 1) / fcols)
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 28 + col2 * cw, -58 - row * chh); b:SetSize(cw, chh)
        b.tex:ClearAllPoints(); b.tex:SetPoint("TOP", 0, -2); b.tex:SetSize(sz * 0.86, sz)
        b.fill:ClearAllPoints(); b.fill:SetPoint("TOPLEFT", b.tex, "TOPLEFT", 8, -8); b.fill:SetPoint("BOTTOMRIGHT", b.tex, "BOTTOMRIGHT", -8, 8)
        b.sel:ClearAllPoints(); b.sel:SetPoint("CENTER", b.tex, "CENTER", 0, 0); b.sel:SetSize(sz * 1.5, sz * 1.5)
        local own = M:Owns("frame", b.id)
        b.sel:SetShown(fx.frame == b.id)
        b.tex:SetAlpha(own and 1 or 0.55)
        b.lock:SetShown(not own)
        b.newt:ClearAllPoints(); b.newt:SetPoint("TOPRIGHT", b.tex, "TOPRIGHT", 0, -2); b.newt:SetShown(M:IsNew("frame:" .. b.id))
        b.nm:SetText(own and b.name or (b.name .. "  |cffffd070" .. M.ITEMS.frame.price .. "|r"))
    end
    fr.none:SetEnabled(fx.frame ~= nil and fx.frame ~= "none")

    local w = p.wish
    local list = M:Wishlist(me)
    local cap = 3 + (a.wishSlots or 0)
    w.title:SetText("Wishlist (" .. #list .. " of " .. cap .. ")")
    local ww, wh = rw - 56, (fullH - frH - 16) - 84
    local cw2 = math.floor(ww / 5)
    local ssz = math.floor(math.min(cw2 - 16, wh - 40, 96))
    for i, b in ipairs(w.slots) do
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 28 + (i - 1) * cw2, -74); b:SetSize(cw2, ssz + 36)
        b.slot:SetSize(ssz * 100 / 118, ssz)
        b.icon:ClearAllPoints(); b.icon:SetPoint("CENTER", b.slot, "CENTER", 0, 0); b.icon:SetSize(ssz * 0.58, ssz * 0.58)
        b.plus:ClearAllPoints(); b.plus:SetPoint("CENTER", b.slot, "CENTER", 0, 0)
        local id = list[i]
        local k = id and K().BY_ID[id]
        b.k = k
        b.locked = i > cap
        b.btn:SetWidth(math.min(cw2 - 10, 96))
        if k then
            setArt(b.slot, "mk_wish_empty")
            b.icon:SetTexture(iconPath(k)); b.icon:Show(); b.plus:Hide()
            b.btn:SetStyle("red"); setLabel(b.btn, "Remove"); b.btn:SetEnabled(true)
            b.btn:SetScript("OnClick", function()
                local nl = {}
                for j, x in ipairs(list) do if j ~= i then nl[#nl + 1] = x end end
                local ok, r = M:SetWishlist(nl); report(ok, ok and "removed" or r)
            end)
        elseif b.locked then
            setArt(b.slot, "mk_wish_empty"); b.icon:Hide(); b.plus:Show(); b.plus:SetAlpha(0.8)
            b.btn:SetStyle("dark"); setLabel(b.btn, "Shop"); b.btn:SetEnabled(true)
            b.btn:SetScript("OnClick", function() P:Tab("shop") end)
        else
            setArt(b.slot, "mk_wish_add"); b.icon:Hide(); b.plus:Hide()
            b.btn:SetStyle("gold"); setLabel(b.btn, "Add"); b.btn:SetEnabled(true)
            b.btn:SetScript("OnClick", function() wishAdd(me, list) end)
        end
    end
end

----------------------------------------------------------------------
-- GUILD: open bounties, most generous, recent doings
----------------------------------------------------------------------
local POSTERS, FEEDROWS = 4, 10
local MEDAL = { "mk_medal_gold", "mk_medal_silver", "mk_medal_bronze" }
local function buildGuild(f)
    local g = CreateFrame("Frame", nil, f)
    g.b = panel(g, "parch")
    local b = g.b
    b.title = txt(b, 24, INK, "LEFT", true); b.title:SetPoint("TOPLEFT", 28, -22); b.title:SetText("Open Bounties")
    b.sub = txt(b, 13, INKSOFT, "RIGHT"); b.sub:SetPoint("TOPRIGHT", -28, -28)
    b.goal = txt(b, 14, INK, "LEFT", true); b.goal:SetPoint("BOTTOMLEFT", 28, 12); b.goal:SetWordWrap(false)
    b.sow = txt(b, 14, INK, "LEFT", true); b.sow:SetPoint("BOTTOMLEFT", 28, 30); b.sow:SetWordWrap(false)
    b.posters = {}
    for i = 1, POSTERS do
        local p = CreateFrame("Frame", nil, b)
        p.bg = nine(p, "poster", 30, "BACKGROUND")
        p.head = txt(p, 11, INKSOFT, "CENTER", true); p.head:SetPoint("TOP", 0, -14); p.head:SetText("WANTED: A CLEAR OF")
        p.dg = txt(p, 16, INK, "CENTER", true); p.dg:SetPoint("TOPLEFT", 14, -28); p.dg:SetPoint("TOPRIGHT", -14, -28); p.dg:SetWordWrap(true)
        p.icon = pic(p, "bounty_hunter", "ARTWORK"); p.icon:SetSize(56, 56)
        p.by = txt(p, 12, INKSOFT, "CENTER"); p.left = txt(p, 14, INK, "CENTER", true)
        p.btn = mkBtn(p, "Claim", 120, 34, "red", 15); p.btn:SetPoint("TOP", p, "BOTTOM", 0, 14)
        b.posters[i] = p
    end
    b.empty = txt(b, 16, INKSOFT, "CENTER", true); b.empty:SetPoint("CENTER", 0, 10); b.empty:SetWidth(420)
    b.empty:SetText("No open bounties. Post one in the Shop: the first ten guildmates to clear the dungeon earn " .. M.BOUNTY_PAY2 .. " Marks each.")
    b.empty:SetWordWrap(true)
    b.go = mkBtn(b, "Post a bounty", 190, 36, "gold", 15); b.go:SetPoint("TOP", b.empty, "BOTTOM", 0, -16)
    b.go:SetScript("OnClick", function() local _, dis, fn = itemAction("bounty", M:Balance(M.me()), nil, M.me()); if dis or not fn then P:Tab("shop") else fn() end end)

    g.gen = panel(g, "card")
    local gn = g.gen
    gn.title = txt(gn, 20, HEAD, "LEFT", true); gn.title:SetPoint("TOPLEFT", 28, -22); gn.title:SetText("Most Generous Outlaws This Month")
    gn.empty = txt(gn, 14, SOFT, "LEFT"); gn.empty:SetPoint("TOPLEFT", 28, -64); gn.empty:SetText("No gifts yet this month. Be the first.")
    gn.rows = {}
    for i = 1, 5 do
        local r = CreateFrame("Frame", nil, gn); r:SetHeight(40)
        r.med = r:CreateTexture(nil, "ARTWORK"); r.med:SetSize(29, 39); r.med:SetPoint("LEFT", 2, 0)
        r.num = txt(r, 18, GOLD, "CENTER", true); r.num:SetPoint("LEFT", 8, 0)
        r.name = txt(r, 17, IVORY, "LEFT", true); r.name:SetPoint("LEFT", 46, 0)
        r.price = priceTag(r, 16); r.price:SetPoint("RIGHT", 0, 0)
        r.line = r:CreateTexture(nil, "BACKGROUND"); r.line:SetPoint("BOTTOMLEFT", 0, -2); r.line:SetPoint("BOTTOMRIGHT", 0, -2); r.line:SetHeight(1); r.line:SetColorTexture(0.85, 0.65, 0.3, 0.25)
        gn.rows[i] = r
    end

    g.feed = panel(g, "card")
    local fd = g.feed
    fd.title = txt(fd, 20, HEAD, "LEFT", true); fd.title:SetPoint("TOPLEFT", 28, -22); fd.title:SetText("Recent Doings")
    fd.empty = txt(fd, 14, SOFT, "LEFT"); fd.empty:SetPoint("TOPLEFT", 28, -60); fd.empty:SetText("Purchases, gifts, shout-outs and bounties show here.")
    fd.rows = {}
    for i = 1, FEEDROWS do
        local r = CreateFrame("Frame", nil, fd); r:SetHeight(28)
        r.q = pic(r, "gazette_quill", "ARTWORK"); r.q:SetSize(20, 20); r.q:SetPoint("LEFT", 0, 0)
        r.t = txt(r, 15, IVORY, "LEFT"); r.t:SetPoint("LEFT", 30, 0); r.t:SetPoint("RIGHT", -90, 0)
        r.when = txt(r, 13, SOFT, "RIGHT"); r.when:SetPoint("RIGHT", 0, 0)
        fd.rows[i] = r
    end
    g:Hide()
    return g
end

local function paintGuild(f)
    local g = f.guild
    local W, H = f:GetWidth() or 1000, f:GetHeight() or 700
    local bw, bh = W - 36, H - BODY - 16
    g:ClearAllPoints(); g:SetPoint("TOPLEFT", 18, -BODY); g:SetSize(bw, bh)
    local topH = math.floor(math.min(430, bh * 0.58))
    local lw = math.floor((bw - 16) * 0.58)
    g.b:ClearAllPoints(); g.b:SetPoint("TOPLEFT", 0, 0); g.b:SetSize(lw, topH)
    g.gen:ClearAllPoints(); g.gen:SetPoint("TOPLEFT", lw + 16, 0); g.gen:SetSize(bw - lw - 16, topH)
    local feedH = bh - topH - 16
    g.feed:ClearAllPoints(); g.feed:SetPoint("TOPLEFT", 0, -(topH + 16)); g.feed:SetSize(bw, feedH)

    local b = g.b
    do
        local gs = M:GoalState()
        b.goal:SetText("Guild goal: " .. gs.spent .. " of " .. gs.target .. " Marks spent this week" .. (gs.met and "  -  goal glow is ON for everyone!" or "  (reach it for a guild-wide name glow)"))
        local last, cur = M:ShowcaseWeek()
        local t1 = last and ("Showcase of the week: " .. M:Proper(last.fam) .. " (" .. last.n .. " cheers, +" .. M.SOW_BONUS .. " Marks)") or "Showcase of the week: nobody yet"
        if cur then t1 = t1 .. "   -   leading now: " .. M:Proper(cur.fam) .. " (" .. cur.n .. ")" end
        b.sow:SetText(t1 .. "   (most cheers, at least " .. M.SOW_MIN .. ")")
    end
    local list = M:Bounties()
    b.sub:SetText(M.BOUNTY_PAY2 .. " Marks each to the first " .. M.BOUNTY_SLOTS .. " who clear it")
    local pw = math.floor(math.min(220, (lw - 56 - 3 * 16) / 4))
    local ph = math.floor(math.min(topH - 110, pw * 1.3))
    b.empty:SetShown(#list == 0); b.go:SetShown(#list == 0)
    for i, p in ipairs(b.posters) do
        local x = list[i]
        if not x then p:Hide() else
            p:Show()
            p:ClearAllPoints(); p:SetPoint("TOPLEFT", 28 + (i - 1) * (pw + 16), -64); p:SetSize(pw, ph)
            p.dg:SetText(x.dg)
            p.icon:ClearAllPoints(); p.icon:SetPoint("CENTER", 0, 4)
            p.by:ClearAllPoints(); p.by:SetPoint("TOP", p.icon, "BOTTOM", 0, -2); p.by:SetWidth(pw - 36); p.by:SetWordWrap(true); p.by:SetMaxLines(2)
            p.by:SetText("posted by " .. (M:Proper(x.poster):match("^(%S+)") or M:Proper(x.poster)))
            p.left:ClearAllPoints(); p.left:SetPoint("BOTTOM", 0, ph * 0.25); p.left:SetText(x.left .. " of " .. M.BOUNTY_SLOTS .. " left")
            local mineP = x.poster == M:MyFam()
            local label = x.mine and "Claimed" or (mineP and "Yours" or "Claim")
            p.btn:SetStyle((x.mine or mineP or x.left <= 0) and "dark" or "red"); setLabel(p.btn, label)
            p.btn:SetEnabled(not (x.mine or mineP or x.left <= 0))
            p.btn:SetScript("OnClick", function() local ok, r = M:ClaimBounty(x.key); report(ok, ok and ("claimed " .. M.BOUNTY_PAY2 .. " Marks") or r) end)
        end
    end

    local gn = g.gen
    local gen = M:Generous(5)
    gn.empty:SetShown(#gen == 0)
    for i, r in ipairs(gn.rows) do
        local x = gen[i]
        if not x then r:Hide() else
            r:Show()
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 28, -62 - (i - 1) * 46); r:SetPoint("TOPRIGHT", -28, -62 - (i - 1) * 46)
            if MEDAL[i] then setArt(r.med, MEDAL[i]); r.med:Show(); r.num:SetText("") else r.med:Hide(); r.num:SetText(tostring(i)) end
            r.name:SetText(x.name)
            r.price:Set(x.given)
        end
    end

    local fd = g.feed
    local feed = M:Feed(FEEDROWS)
    fd.empty:SetShown(#feed == 0)
    local fit = math.floor((feedH - 70) / 30)
    for i, r in ipairs(fd.rows) do
        local x = feed[i]
        if not x or i > fit then r:Hide() else
            r:Show()
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 28, -58 - (i - 1) * 30); r:SetPoint("TOPRIGHT", -28, -58 - (i - 1) * 30)
            r.t:SetText("|cffffd070" .. M:Proper(x.fam) .. "|r " .. x.text)
            r.when:SetText(ago(x.at))
        end
    end
end

----------------------------------------------------------------------
-- HISTORY: the ledger as a table; officers look up, void and grant
----------------------------------------------------------------------
local HROWS = 40
local function buildHistory(f, UI)
    local h = panel(f, "card")
    h.title = txt(h, 20, HEAD, "LEFT", true); h.title:SetPoint("TOPLEFT", 28, -22)
    h.month = txt(h, 13, SOFT, "RIGHT"); h.month:SetPoint("TOPRIGHT", -214, -24)
    h.sumBtn = mkBtn(h, "Month summary", 170, 30, "gold", 14); h.sumBtn:SetPoint("TOPRIGHT", -28, -16)
    h.sumBtn:SetScript("OnClick", function()
        local list, earned = M:SpendSummary()
        local lines, tot = {}, 0
        for _, r in ipairs(list) do lines[#lines + 1] = r.name .. ":  " .. r.amt .. " Marks"; tot = tot + r.amt end
        P:Info(date("%B", now()) .. " summary", (#lines > 0 and table.concat(lines, "\n") or "Nothing spent yet this month.") .. "\n\nTotal spent: " .. tot .. " Marks\nEarned from rewards and claims: " .. earned .. " Marks")
    end)
    h.head = CreateFrame("Frame", nil, h); h.head:SetPoint("TOPLEFT", 22, -56); h.head:SetPoint("TOPRIGHT", -22, -56); h.head:SetHeight(34)
    h.head.bg = pic(h.head, "mn_thead", "BACKGROUND"); h.head.bg:SetAllPoints()
    local function col(t, x) local l = txt(h.head, 16, HEAD, "LEFT", true); l:SetPoint("LEFT", x, 0); l:SetText(t); return l end
    col("#", 14); col("Date", 80); col("Description", 220)
    h.amtH = txt(h.head, 16, HEAD, "RIGHT", true); h.amtH:SetPoint("RIGHT", -38, 0); h.amtH:SetText("Amount")
    h.scroll, h.content = UI:CreateScrollFrame(h, "OutlawOSMarksHistScroll")
    if UI.BindScrollChildWidth then UI:BindScrollChildWidth(h.scroll, h.content) end
    h.rows = {}
    for i = 1, HROWS do
        local r = CreateFrame("Frame", nil, h.content); r:SetHeight(32)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 32); r:SetPoint("RIGHT", 0, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0)
        r.n = txt(r, 15, SOFT, "LEFT"); r.n:SetPoint("LEFT", 14, 0)
        r.d = txt(r, 15, SOFT, "LEFT"); r.d:SetPoint("LEFT", 80, 0)
        r.t = txt(r, 15, IVORY, "LEFT"); r.t:SetPoint("LEFT", 220, 0); r.t:SetPoint("RIGHT", -150, 0)
        r.a = txt(r, 16, GREEN, "RIGHT", true); r.a:SetPoint("RIGHT", -16, 0)
        r.strike = r:CreateTexture(nil, "OVERLAY"); r.strike:SetHeight(1); r.strike:SetColorTexture(0.75, 0.7, 0.62, 0.85)
        r.strike:SetPoint("LEFT", 76, 0); r.strike:SetPoint("RIGHT", -10, 0)
        h.rows[i] = r
    end
    h.empty = txt(h, 15, SOFT, "LEFT"); h.empty:SetPoint("TOPLEFT", 36, -104); h.empty:SetText("Nothing yet. Purchases, gifts and rewards show here.")
    h.bar = CreateFrame("Frame", nil, h); h.bar:SetPoint("BOTTOMLEFT", 28, 22); h.bar:SetPoint("BOTTOMRIGHT", -28, 22); h.bar:SetHeight(40)
    h.bar.lab = txt(h.bar, 18, HEAD, "LEFT", true); h.bar.lab:SetPoint("LEFT", 0, 0); h.bar.lab:SetText("Look up:")
    h.bar.box = UI:CreateInput(h.bar, 240, 32, { placeholder = "Member name", max = 24 }); h.bar.box:SetPoint("LEFT", 96, 0)
    h.bar.find = mkBtn(h.bar, "Search", 100, 34, "dark", 14); h.bar.find:SetPoint("LEFT", h.bar.box, "RIGHT", 10, 0)
    local function find() local n = value(h.bar.box); P.viewName = (n ~= "" and n) or nil; P:Paint() end
    h.bar.find:SetScript("OnClick", find)
    if h.bar.box.SetScript then h.bar.box:SetScript("OnEnterPressed", find) end
    h.bar.mine = mkBtn(h.bar, "Mine", 80, 34, "dark", 14); h.bar.mine:SetPoint("LEFT", h.bar.find, "RIGHT", 8, 0)
    h.bar.mine:SetScript("OnClick", function() P.viewName = nil; h.bar.box:SetText(""); P:Paint() end)
    h.bar.grant = mkBtn(h.bar, "Grant", 130, 38, "gold", 16); h.bar.grant:SetPoint("RIGHT", 0, 0)
    h.bar.void = mkBtn(h.bar, "Void", 130, 38, "red", 16); h.bar.void:SetPoint("RIGHT", h.bar.grant, "LEFT", -12, 0)
    h.bar.void:SetScript("OnClick", function()
        local who = P.viewName or M.me()
        P:Ask("Void an entry", "Entry number (the # column) of " .. M:Proper(M:Fam(who) or who) .. ". It is undone and refunded.", "Number", 6, function(n) local ok, r = M:Void(who, n); report(ok, ok and ("voided for " .. r) or r) end)
    end)
    h.bar.grant:SetScript("OnClick", function()
        P:Ask("Grant Marks to...", "Type the member's name. For things OutlawOS can't see: welcoming a recruit, a contest.", "Name", 24, function(n)
            P:Ask("How many?", "1 to 500.", "Marks", 3, function(amt)
                P:Ask("Reason", "Shown to the member.", "Reason", 40, function(why) local ok, r = M:Grant(n, tonumber(amt), why); report(ok, ok and ("granted to " .. r) or r) end)
            end)
        end)
    end)
    h:Hide()
    return h
end

local function paintHistory(f)
    local h = f.hist
    local W, H = f:GetWidth() or 1000, f:GetHeight() or 700
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 18, -BODY); h:SetSize(W - 36, H - BODY - 16)
    local isOff = GuildOS:IsOfficer()
    local who = P.viewName or M.me()
    h.title:SetText("Ledger of " .. M:Proper(M:Fam(who) or who))
    if P.viewName then h.month:SetText("") else
        local list, earned = M:SpendSummary()
        local tot = 0
        for _, r in ipairs(list) do tot = tot + r.amt end
        local topn = list[1] and (", most on " .. list[1].name:lower()) or ""
        h.month:SetText(date("%B", now()) .. ": spent " .. tot .. " Marks" .. topn)
    end
    h.bar:SetShown(isOff)
    h.scroll:ClearAllPoints(); h.scroll:SetPoint("TOPLEFT", 22, -92); h.scroll:SetPoint("BOTTOMRIGHT", -40, isOff and 74 or 26)
    local rows = M:HistoryRows(who)
    h.empty:SetShown(#rows == 0)
    for i, r in ipairs(h.rows) do
        local x = rows[i]
        if not x then r:Hide() else
            r:Show()
            r.n:SetText(x.id and tostring(x.id) or "")
            r.d:SetText(date("%m/%d/%Y", x.at))
            local tv = tostring(x.text)
            if not x.void then tv = tv:gsub("^([%a%- ]+):", "|cffffd070%1:|r", 1) end
            r.t:SetText(tv)
            r.a:SetText(x.free and "free" or (x.delta == 0 and "-" or ((x.delta > 0 and "+" or "-") .. fmt(math.abs(x.delta)))))
            local c = x.void and SOFT or (x.delta > 0 and GREEN or (x.delta < 0 and REDTXT or SOFT))
            r.a:SetTextColor(c[1], c[2], c[3])
            local tc = x.void and SOFT or IVORY
            r.t:SetTextColor(tc[1], tc[2], tc[3])
            r.strike:SetShown(x.void and true or false)
        end
    end
    h.content:SetHeight(math.max(1, math.min(#rows, HROWS) * 32 + 4))
end


----------------------------------------------------------------------
-- STYLE: buy looks and wear them (names, titles, backdrops, pedestals, chat colour)
----------------------------------------------------------------------
local STYLE_ROWS = { "sets", "nc", "ng", "ti", "ctitle", "fo", "sn", "bd", "bn", "fa", "sb", "kb", "ps", "pg", "sl", "st", "wr", "nplate", "cap", "login", "ts", "pf", "nb", "en", "pt", "eg", "sf", "ns", "sh", "pb", "mc", "ct", "wp", "gb", "cd", "cm" }
local TEXT_ROWS = { ctitle = "tc", cap = "cp", login = "ll" }
local RARC = { common = { 0.65, 0.65, 0.70 }, uncommon = { 0.35, 0.80, 0.40 }, rare = { 0.35, 0.60, 1.00 }, epic = { 0.72, 0.42, 1.00 }, legendary = { 1.00, 0.60, 0.15 } }
local SORTS = { def = "Sort: Default", az = "Sort: A to Z", new = "Sort: Newest", own = "Sort: Owned first", miss = "Sort: Not owned first" }
local SORT_NEXT = { def = "az", az = "new", new = "own", own = "miss", miss = "def" }
local FLTS = { all = "Show: All", own = "Show: Owned", miss = "Show: Not owned", new = "Show: New" }
local FLT_NEXT = { all = "miss", miss = "own", own = "new", new = "all" }
local function setEdge(t, rar)
    local c = RARC[rar] or RARC.common
    local e = t.edge
    e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT", t, "TOPLEFT", 7, -7); e[1]:SetPoint("TOPRIGHT", t, "TOPRIGHT", -7, -7); e[1]:SetHeight(2)
    e[2]:ClearAllPoints(); e[2]:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 7, 7); e[2]:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -7, 7); e[2]:SetHeight(2)
    e[3]:ClearAllPoints(); e[3]:SetPoint("TOPLEFT", t, "TOPLEFT", 7, -7); e[3]:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 7, 7); e[3]:SetWidth(2)
    e[4]:ClearAllPoints(); e[4]:SetPoint("TOPRIGHT", t, "TOPRIGHT", -7, -7); e[4]:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -7, 7); e[4]:SetWidth(2)
    for i = 1, 4 do e[i]:SetColorTexture(c[1], c[2], c[3], 1); e[i]:Show() end
end
-- The Style items of one slot after the search box, the Show filter and the sort.
local function styleView(sd, key)
    local out = {}
    local q = (P.styleQ or ""):lower()
    local flt, srt = P.styleFlt or "all", P.styleSort or "def"
    for i, o in ipairs(sd.list) do
        local own = M:OptOwned(key, o[1])
        if (q == "" or tostring(o[2]):lower():find(q, 1, true)) and (flt == "all" or (flt == "own" and own) or (flt == "miss" and not own) or (flt == "new" and M:IsNew(key .. ":" .. o[1]))) then
            out[#out + 1] = { o = o, i = i, own = own, new = M:IsNew(key .. ":" .. o[1]) }
        end
    end
    if srt ~= "def" then
        table.sort(out, function(a, b)
            if srt == "az" then if a.o[2] ~= b.o[2] then return a.o[2] < b.o[2] end
            elseif srt == "new" then if a.new ~= b.new then return a.new end
            elseif srt == "own" then if a.own ~= b.own then return a.own end
            elseif srt == "miss" then if a.own ~= b.own then return not a.own end end
            return a.i < b.i
        end)
    end
    return out
end
local function styleLabel(key) if key == "sets" then return "Collection sets" end return M.OPT_SLOT[key] and M.OPT_SLOT[key].label or (M.ITEMS[key] and M.ITEMS[key].name) or key end

local function buildStyle(f, UI)
    local y = CreateFrame("Frame", nil, f)
    y.list = panel(y, "card")
    y.list.title = txt(y.list, 22, HEAD, "LEFT", true); y.list.title:SetPoint("TOPLEFT", 24, -20); y.list.title:SetText("Wardrobe")
    y.rows = {}
    for i, key in ipairs(STYLE_ROWS) do
        local b = mkBtn(y.list, styleLabel(key), 240, 30, "dark", 14)
        b.key = key
        b:SetScript("OnClick", function() P.styleSlot = key; P.styleQ = nil; if y.main and y.main.q and y.main.q.SetText then y.main.q:SetText("") end; P:Paint() end)
        y.rows[i] = b
    end
    y.main = panel(y, "card")
    local m = y.main
    m.head = txt(m, 26, HEAD, "LEFT", true); m.head:SetPoint("TOPLEFT", 28, -20)
    m.what = txt(m, 14, SOFT, "LEFT"); m.what:SetPoint("TOPLEFT", 28, -56); m.what:SetWidth(520); m.what:SetWordWrap(true)
    -- a small profile card that shows what you are wearing
    m.pv = CreateFrame("Frame", nil, m); m.pv:SetSize(560, 110); m.pv:SetPoint("TOPRIGHT", -28, -18)
    m.pv.bg = nine(m.pv, "inset", 22, "BACKGROUND")
    m.pv.port = CreateFrame("Frame", nil, m.pv); m.pv.port:SetSize(70, 70); m.pv.port:SetPoint("LEFT", 36, -4)
    m.pv.pic = m.pv.port:CreateTexture(nil, "ARTWORK"); m.pv.pic:SetAllPoints()
    m.pv.name = txt(m.pv, 26, { 0.78, 0.55, 1 }, "LEFT", true); m.pv.name:SetPoint("TOPLEFT", m.pv.port, "TOPRIGHT", 36, -6)
    m.pv.line = txt(m.pv, 14, IVORY, "LEFT"); m.pv.line:SetPoint("TOPLEFT", m.pv.name, "BOTTOMLEFT", 0, -6)
    if GuildOS.MarksFX then
        local okfx, set = pcall(GuildOS.MarksFX.New, m.pv, m.pv.port, 70, 70, { fs = function(size, col) return txt(m.pv, size, col, "LEFT", true) end, titleSize = 18 })
        if okfx then m.pv.fx = set end
    end
    -- search, filter, sort and the 60-second undo
    m.q = UI:CreateInput(m, 200, 26, { placeholder = "Search", max = 20 }); m.q:SetPoint("TOPLEFT", 28, -106)
    if m.q.HookScript then m.q:HookScript("OnTextChanged", function(_, user) if user ~= false then P.styleQ = value(m.q); P:Paint() end end) end
    m.fbtn = mkBtn(m, FLTS.all, 130, 26, "dark", 12); m.fbtn:SetPoint("LEFT", m.q, "RIGHT", 8, 0)
    m.fbtn:SetScript("OnClick", function()
        if P.custom then P.custom = nil; P.styleFlt = "all" else P.styleFlt = FLT_NEXT[P.styleFlt or "all"] end
        P:Paint()
    end)
    m.sbtn = mkBtn(m, SORTS.def, 170, 26, "dark", 12); m.sbtn:SetPoint("LEFT", m.fbtn, "RIGHT", 8, 0)
    m.sbtn:SetScript("OnClick", function() P.styleSort = SORT_NEXT[P.styleSort or "def"]; P:Paint() end)
    m.pbtn = mkBtn(m, "Page 1 of 1", 130, 26, "gold", 12); m.pbtn:SetPoint("LEFT", m.sbtn, "RIGHT", 8, 0); m.pbtn:Hide()
    m.pbtn:SetScript("OnClick", function() P.stylePage = (P.stylePage or 1) + 1; P:Paint() end)
    m.undo = mkBtn(m, "Undo", 270, 26, "red", 12); m.undo:SetPoint("LEFT", m.pbtn, "RIGHT", 8, 0); m.undo:Hide()
    m.undo:SetScript("OnClick", function() local ok, r = M:UndoLast(); report(ok, ok and ("undone: " .. tostring(r)) or r) end)
    m.none = txt(m, 16, SOFT, "LEFT"); m.none:SetPoint("TOPLEFT", 28, -160); m.none:Hide()
    m.undoT = 0
    m:SetScript("OnUpdate", function(self, el)
        self.undoT = (self.undoT or 0) + (el or 0)
        if self.undoT < 1 then return end
        self.undoT = 0
        if self.undo and self.undo:IsShown() then
            local u = M:UndoOpen()
            if u then setLabel(self.undo, "Undo " .. u.name .. " (" .. math.floor(u.left) .. "s)") else self.undo:Hide() end
        end
    end)
    -- the Collection sets page
    m.setrows = {}
    for i = 1, #M.SETS do
        local r = CreateFrame("Frame", nil, m)
        r.bg = nine(r, "inset", 20, "BACKGROUND")
        r.name = txt(r, 17, HEAD, "LEFT", true); r.name:SetPoint("TOPLEFT", 16, -10)
        r.items = txt(r, 12, IVORY, "LEFT"); r.items:SetPoint("TOPLEFT", 16, -34); r.items:SetWordWrap(true)
        r.btn = mkBtn(r, "Wear title", 140, 28, "gold", 13); r.btn:SetPoint("TOPRIGHT", -14, -10)
        r.title = txt(r, 12, SOFT, "RIGHT"); r.title:SetPoint("RIGHT", r.btn, "LEFT", -10, 0)
        r:Hide()
        m.setrows[i] = r
    end
    m.tiles = {}
    for i = 1, 12 do
        local t = CreateFrame("Frame", nil, m)
        t.bg = nine(t, "inset", 20, "BACKGROUND")
        t.edge = {}
        for j = 1, 4 do t.edge[j] = t:CreateTexture(nil, "OVERLAY") end
        t.newBg = t:CreateTexture(nil, "OVERLAY", nil, 3); t.newBg:SetColorTexture(0.85, 0.15, 0.15, 0.95)
        t.newFs = txt(t, 13, { 1, 1, 1 }, "CENTER", true); t.newFs:SetText("NEW")
        t.setfs = txt(t, 11, SOFT, "LEFT")
        t.try = mkBtn(t, "Try", 46, 24, "dark", 12)
        t.try:SetScript("OnClick", function() if t.tryFn then t.tryFn() end end)
        t.c1 = t:CreateTexture(nil, "ARTWORK"); t.c2 = t:CreateTexture(nil, "ARTWORK")
        t.glow = pic(t, "mt_slot_glow", "ARTWORK"); t.glow:SetBlendMode("ADD")
        t.art = t:CreateTexture(nil, "OVERLAY")
        t.sample = txt(t, 30, IVORY, "CENTER", true)
        t.nm = txt(t, 14, IVORY, "CENTER", true)
        t.btn = mkBtn(t, "Buy", 130, 30, "gold", 14)
        t.btn:SetScript("OnClick", function() if t.act then t.act() end end)
        t:EnableMouse(true)
        t:SetScript("OnMouseUp", function() if t.listen and PlaySound then pcall(PlaySound, t.listen, "Master") end end)
        t:Hide()
        m.tiles[i] = t
    end
    -- the text and switch rows
    m.box = CreateFrame("Frame", nil, m)
    m.box.price = priceTag(m.box, 22)
    m.box.state = txt(m.box, 18, IVORY, "LEFT", true); m.box.state:SetWidth(560); m.box.state:SetWordWrap(true)
    m.box.buy = mkBtn(m.box, "Buy", 200, 42, "gold", 17)
    m.box.edit = mkBtn(m.box, "Edit text", 160, 38, "gold", 15)
    m.box.clear = mkBtn(m.box, "Remove", 130, 38, "dark", 15)
    m.box.wear = mkBtn(m.box, "Wear it", 160, 38, "gold", 15)
    m.box:Hide()
    y:Hide()
    return y
end

local function wornText(fx, key)
    if key == "ctitle" then return fx.tc end
    if key == "cap" then return fx.cp end
    if key == "login" then return fx.ll end
end

local function paintStyle(f)
    local y = f.style
    local W, H = f:GetWidth() or 1000, f:GetHeight() or 700
    local bw, bh = W - 36, H - BODY - 16
    y:ClearAllPoints(); y:SetPoint("TOPLEFT", 18, -BODY); y:SetSize(bw, bh)
    local twoCol = #STYLE_ROWS > 22   -- the wardrobe grew past one column (2.05.00)
    local lw = twoCol and 470 or 280
    y.list:ClearAllPoints(); y.list:SetPoint("TOPLEFT", 0, 0); y.list:SetSize(lw, bh)
    y.main:ClearAllPoints(); y.main:SetPoint("TOPLEFT", lw + 14, 0); y.main:SetSize(bw - lw - 14, bh)
    local me = M.me()
    local fx = M:FlairOf(me)
    local key = P.styleSlot or "nc"
    -- Customize Profile (from My Toon): only the slots where you own something
    if P.page ~= "style" and P.custom then P.custom = nil; P.styleFlt = "all" end
    y.list.title:SetText(P.custom and "Customize Profile" or "Wardrobe")
    local showRow = {}
    local nShow = 0
    local bought = {}
    if P.custom then local okB, bb = pcall(M.Bought, M, me); bought = okB and bb or {} end
    for _, b in ipairs(y.rows) do
        local vis = true
        if P.custom then
            vis = false
            local sd0 = M.OPT_SLOT[b.key]
            if sd0 then for _, o in ipairs(sd0.list) do if M:OptOwned(b.key, o[1]) then vis = true; break end end
            elseif b.key ~= "sets" and bought[b.key] then vis = true end
        end
        showRow[b] = vis; if vis then nShow = nShow + 1 end
    end
    if P.custom and not showRow[y.rows[1]] and nShow > 0 then
        local cur = false
        for _, b in ipairs(y.rows) do if b.key == key and showRow[b] then cur = true end end
        if not cur then for _, b in ipairs(y.rows) do if showRow[b] then P.styleSlot = b.key; key = b.key; break end end end
    end
    local perCol = twoCol and math.ceil(math.max(1, nShow) / 2) or math.max(1, nShow)
    local rh = math.min(40, math.floor((bh - 74) / perCol))
    local cw = twoCol and math.floor((lw - 50) / 2) or (lw - 40)
    local vi = 0
    for i, b in ipairs(y.rows) do
      if not showRow[b] then b:Hide() else
        vi = vi + 1; b:Show()
        local colN, rowN = twoCol and math.floor((vi - 1) / perCol) or 0, twoCol and (vi - 1) % perCol or (vi - 1)
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 20 + colN * (cw + 10), -58 - rowN * rh); b:SetSize(cw, rh - 4)
        b:SetStyle(b.key == key and "gold" or "dark")
        local worn = false
        if M.OPT_SLOT[b.key] then worn = fx[b.key] ~= nil elseif b.key == "nplate" then worn = fx.np == "1" else worn = wornText(fx, b.key) ~= nil end
        b.label:SetText(styleLabel(b.key) .. (worn and "  \226\128\162" or ""))
      end
    end
    local m = y.main
    local bal = M:Balance(me)
    local sd = M.OPT_SLOT[key]
    m.head:SetText(styleLabel(key))
    m.what:SetText(sd and sd.what or (M.ITEMS[key] and M.ITEMS[key].info) or "")
    m.what:SetWidth(math.max(200, (bw - lw - 14) - 650))
    -- the preview
    local pv = m.pv
    pv:ClearAllPoints(); pv:SetPoint("TOPRIGHT", -28, -18); pv:SetWidth(math.min(560, bw - lw - 14 - 340))
    if SetPortraitTexture then pcall(SetPortraitTexture, pv.pic, "player") end
    pv.name:SetText(M:Proper(M:Fam(me) or me))
    pv.name:SetTextColor(0.78, 0.55, 1)
    local tg = fx.tag and ("[" .. fx.tag .. "]  ") or ""
    pv.line:SetText(tg .. (fx.line or ""))
    if pv.fx then pcall(GuildOS.MarksFX.Paint, pv.fx, me, pv.name, { 0.78, 0.55, 1 }) end

    local function done(ok, r, okText) report(ok, ok and (okText or "saved") or r) end
    for _, t in ipairs(m.tiles) do t:Hide() end
    m.box:Hide(); m.none:Hide()
    for _, r in ipairs(m.setrows) do r:Hide() end
    local top = 142
    -- search, filter and sort belong to the pages that list Style items; the 60-second undo shows on every page
    local listing = sd and true or false
    m.q:SetShown(listing); m.fbtn:SetShown(listing); m.sbtn:SetShown(listing); if not listing then m.pbtn:Hide() end
    if listing then setLabel(m.fbtn, P.custom and "Show the whole Shop" or FLTS[P.styleFlt or "all"]); setLabel(m.sbtn, SORTS[P.styleSort or "def"]) end
    m.undo:ClearAllPoints()
    if listing then m.undo:SetPoint("LEFT", m.pbtn, "RIGHT", 8, 0) else m.undo:SetPoint("TOPLEFT", 28, -106) end
    local uo = M:UndoOpen()
    if uo then setLabel(m.undo, "Undo " .. uo.name .. " (" .. math.floor(uo.left) .. "s)"); m.undo:Show() else m.undo:Hide() end
    if key == "sets" then
        m.what:SetText("Own all six pieces of a set and its title is yours. Frames, backdrops, banners, pedestals, stands and more count.")
        local list = M:SetList()
        for i, r in ipairs(m.setrows) do
            local s2 = list[i]
            if not s2 then r:Hide() else
                r:Show(); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 28, -top + 10 - (i - 1) * 84); r:SetSize(bw - lw - 14 - 56, 78)
                r.name:SetText(s2.name .. "   " .. s2.have .. " of " .. s2.total .. (s2.done and "   |cff7ee37eComplete|r" or ""))
                local miss = {}
                for _, k in ipairs(s2.missing) do miss[k] = true end
                local parts = {}
                for _, k in ipairs(s2.items) do parts[#parts + 1] = (miss[k] and "|cff9a9a9a" or "|cff7ee37e") .. M.KeyName(k) .. "|r" end
                r.items:SetWidth(bw - lw - 14 - 56 - 36); r.items:SetText(table.concat(parts, "   "))
                r.title:SetText("Title: " .. s2.title)
                if s2.done then
                    local on = fx.ti == "set" .. s2.id
                    r.btn:Show(); r.btn:SetStyle(on and "dark" or "gold"); setLabel(r.btn, on and "Remove title" or "Wear title")
                    r.btn:SetScript("OnClick", function() local ok, rr = M:SetStyle({ ti = on and "none" or ("set" .. s2.id) }); done(ok, rr, on and "removed" or "worn") end)
                else r.btn:Hide() end
            end
        end
        return
    end
    if sd then
        local cols = 4
        local tg2 = 14
        local aw = bw - lw - 14 - 56
        local tw = math.floor((aw - tg2 * (cols - 1)) / cols)
        local th = math.min(170, math.floor((bh - top - 24 - tg2 * 2) / 3))
        local view = styleView(sd, key)
        if #view == 0 and (P.styleQ or "") ~= "" and not P.styleJumped then
            -- nothing here matches the search: move to the first slot that does
            for _, k2 in ipairs(STYLE_ROWS) do
                local sd2 = M.OPT_SLOT[k2]
                if k2 ~= key and sd2 and #styleView(sd2, k2) > 0 then
                    P.styleJumped = true; P.styleSlot = k2; P.stylePage = 1
                    if C_Timer and C_Timer.After then C_Timer.After(0, function() P.styleJumped = nil; P:Paint() end) else P.styleJumped = nil; P:Paint() end
                    return
                end
            end
        end
        do   -- 12 tiles a page; the Page button turns it
            local sig = key .. "|" .. (P.styleQ or "") .. "|" .. (P.styleFlt or "all") .. "|" .. (P.styleSort or "def")
            if P.stylePageSig ~= sig then P.stylePageSig = sig; P.stylePage = 1 end
            local pages = math.max(1, math.ceil(#view / 12))
            if (P.stylePage or 1) > pages then P.stylePage = 1 end
            local first = ((P.stylePage or 1) - 1) * 12
            local slice = {}
            for j = 1, 12 do slice[j] = view[first + j] end
            m.pbtn:SetShown(pages > 1); setLabel(m.pbtn, "Page " .. (P.stylePage or 1) .. " of " .. pages .. "  >")
            view = slice
        end
        if #view == 0 then m.none:SetText("Nothing matches. Clear the search or change Show."); m.none:Show() end
        for i, vw in ipairs(view) do
            local o = vw.o
            local t = m.tiles[i]
            if not t then break end
            local id = o[1]
            local ik = key .. ":" .. id
            t:Show(); t:ClearAllPoints()
            t:SetPoint("TOPLEFT", 28 + ((i - 1) % cols) * (tw + tg2), -top - math.floor((i - 1) / cols) * (th + tg2)); t:SetSize(tw, th)
            local c = o[3]
            local swH = th - 78
            for _, x in ipairs({ t.c1, t.c2, t.glow, t.art }) do x:Hide(); x:ClearAllPoints() end
            t.sample:SetText(""); t.sample:ClearAllPoints(); t.sample:SetPoint("TOP", 0, -16); t.sample:SetWidth(tw - 16)
            if t.sample.fxFont then pcall(t.sample.SetFont, t.sample, t.sample.fxFont[1], t.sample.fxFont[2], t.sample.fxFont[3]) end
            t.listen = nil
            if key == "nc" then t.sample:SetText("Aa"); t.sample:SetTextColor(c[1], c[2], c[3])
            elseif key == "ti" then t.sample:SetText(o[2]); t.sample:SetTextColor(0.98, 0.86, 0.58)
            elseif GuildOS.ToonFlair and GuildOS.ToonFlair.SLOTS[key] then
                -- 2.05.00 toon flair: a small picture cut from the art, or a line of text for the ones with no picture
                local th2 = GuildOS.ToonFlair.Thumb2(key, id)
                if th2 and th2.tex then
                    local hh = swH
                    local w, h = hh * th2.asp, hh
                    if w > tw - 28 then w = tw - 28; h = w / th2.asp end
                    t.art:SetTexture(th2.tex); t.art:SetTexCoord(th2.l, th2.r, th2.t, th2.b)
                    if th2.tint then t.art:SetVertexColor(th2.tint[1], th2.tint[2], th2.tint[3]) else t.art:SetVertexColor(1, 1, 1) end
                    t.art:SetSize(w, h); t.art:SetPoint("TOP", 0, -14 - (swH - h) / 2); t.art:Show()
                elseif key == "cd" then t.sample:SetText("Currently: Stormwind"); t.sample:SetTextColor(0.95, 0.82, 0.45)
                elseif key == "cm" then t.sample:SetText("A quiet tune"); t.sample:SetTextColor(0.85, 0.85, 1.0); t.listen = nil
                end
            elseif key == "bd" or key == "sb" or key == "bn" or key == "st" or key == "ps" or key == "wr" or key == "kb" then
                -- the painted piece itself
                local kind = key
                local w, h = swH, swH
                if key == "sb" then w = tw - 28; h = math.min(swH, w / 4)
                elseif key == "bn" then w = tw - 28; h = math.min(26, w / 16)
                elseif key == "st" then w = tw - 28; h = math.min(40, w / 8)
                elseif key == "ps" then h = swH; w = swH / 0.84
                elseif key == "kb" then w = math.min(tw - 28, swH * 2); h = w / 2 end
                t.art:SetTexture(MEDIA .. "mk_" .. kind .. "_" .. id .. ".tga"); t.art:SetTexCoord(0, 1, 0, 1); t.art:SetVertexColor(1, 1, 1)
                t.art:SetSize(w, h); t.art:SetPoint("TOP", 0, -14 - (swH - h) / 2); t.art:Show()
            elseif key == "ts" then t.sample:SetText("Cheer!"); t.sample:SetTextColor(c[1], c[2], c[3])
            elseif key == "fo" then
                t.sample:SetText("Name"); t.sample:SetTextColor(0.98, 0.9, 0.7)
                if not t.sample.fxFont then local p, sz, fl = t.sample:GetFont(); t.sample.fxFont = { p, sz, fl } end
                local of = t.sample.fxFont; if not pcall(t.sample.SetFont, t.sample, c, of[2], of[3]) then pcall(t.sample.SetFont, t.sample, of[1], of[2], of[3]) end
            elseif key == "sn" then
                t.sample:SetText("Listen"); t.sample:SetTextColor(0.98, 0.9, 0.7)
                t.listen = c
            elseif key == "sl" then
                local w = tw - 28
                t.art:SetTexture(MEDIA .. "mk_sl_" .. id .. ".tga"); t.art:SetTexCoord(0, 1, 0, 1); t.art:SetVertexColor(1, 1, 1)
                t.art:SetSize(w, math.min(swH, w / 4)); t.art:SetPoint("TOP", 0, -14 - (swH - math.min(swH, w / 4)) / 2); t.art:Show()
            elseif key == "ng" or key == "pg" then
                t.glow:SetTexture(MEDIA .. (key == "ng" and "mk_ng_halo.tga" or "mt_slot_glow.tga")); t.glow:SetPoint("CENTER", t, "TOP", 0, -(key == "ng" and 34 or (swH / 2 + 10))); t.glow:SetSize(key == "ng" and swH * 2.6 or swH * 1.8, key == "ng" and swH * 0.9 or swH * 1.5); t.glow:SetVertexColor(c[1], c[2], c[3], 0.9); t.glow:Show()
                t.sample:SetText(key == "ng" and "Name" or ""); t.sample:SetTextColor(1, 1, 1)
            elseif key == "ps" then
                t.art:SetSize(swH * 0.95, swH * 1.02); t.art:SetPoint("TOP", 0, -10); setArt(t.art, "mk_ped_silver"); t.art:SetVertexColor(c[1], c[2], c[3]); t.art:Show()
            elseif key == "wr" then
                t.art:SetSize(swH * 0.95, swH * 0.92); t.art:SetPoint("TOP", 0, -10); setArt(t.art, "mk_gift_" .. id); t.art:SetVertexColor(1, 1, 1); t.art:Show()
            elseif key == "fa" then
                t.art:SetSize(swH * 0.8, swH * 0.98); t.art:SetPoint("TOP", 0, -10); setArt(t.art, "mk_fr_gilded"); t.art:SetVertexColor(1, 1, 1); t.art:Show()
            end
            t.nm:ClearAllPoints(); t.nm:SetPoint("BOTTOM", t.btn, "TOP", 0, 6); t.nm:SetWidth(tw - 16); t.nm:SetText(o[2])
            if key == "ti" then t.nm:SetText("") end
            setEdge(t, M.KeyRarity(ik))
            t.newBg:ClearAllPoints(); t.newBg:SetPoint("TOPRIGHT", t, "TOPRIGHT", -12, -12); t.newBg:SetSize(44, 18)
            t.newFs:ClearAllPoints(); t.newFs:SetPoint("CENTER", t.newBg, "CENTER", 0, 0)
            t.newBg:SetShown(vw.new); t.newFs:SetShown(vw.new)
            local st = M:SetOf(ik)
            t.setfs:ClearAllPoints(); t.setfs:SetPoint("TOPLEFT", t, "TOPLEFT", 14, -12); t.setfs:SetWidth(math.floor(tw / 2))
            if st then
                t.setfs:SetText(st.name .. " " .. st.have .. "/" .. st.total)
                local sc = st.done and GREEN or SOFT; t.setfs:SetTextColor(sc[1], sc[2], sc[3]); t.setfs:Show()
            else t.setfs:SetText(""); t.setfs:Hide() end
            t.try:Hide(); t.tryFn = nil
            t.btn:ClearAllPoints(); t.btn:SetPoint("BOTTOM", 0, 12); t.btn:SetWidth(math.min(tw - 24, 150))
            local own, worn = M:OptOwned(key, id), fx[key] == id
            t.btn:SetStyle("gold"); t.btn.tipText = nil
            if worn then t.btn.label:SetText("Remove"); t.btn:SetStyle("dark"); t.btn:SetEnabled(true)
                t.act = function() local ok, r = M:SetStyle({ [key] = "none" }); done(ok, r, "removed") end
            elseif own then t.btn.label:SetText("Wear"); t.btn:SetEnabled(true)
                t.act = function() local ok, r = M:SetStyle({ [key] = id }); done(ok, r, "worn") end
            elseif M.OPT_OFF[key] or M.OPT_NOBUY[ik] then
                t.btn.label:SetText(M.OPT_NOBUY[ik] and "Pass reward" or "Not for sale"); t.btn:SetStyle("dark"); t.btn:SetEnabled(false)
                t.act = function() end
            else
                local oprice = M.OptPrice(ik) or sd.price
                t.btn.label:SetText("Buy  " .. oprice)
                local shards, scost = M:Shards(), M:ShardCost("opt:" .. ik)
                local can = bal >= oprice or (scost and shards >= scost)
                t.btn:SetStyle(can and "gold" or "pricey"); t.btn:SetEnabled(can)
                t.act = function()
                    local choices = { { "buy", "Buy for " .. oprice .. " Marks" } }
                    if scost and shards >= scost then choices[#choices + 1] = { "shard", "Use " .. scost .. " Shards (you have " .. shards .. ")" } end
                    if bal < oprice and #choices == 2 then table.remove(choices, 1) end
                    P:Choose(o[2], choices, function(pick)
                        if pick == "shard" then local ok, r = M:BuyWithShards("opt:" .. ik); done(ok, r, tostring(r))
                        else local ok, r = M:BuyOpt(key, id); done(ok, r, tostring(r)) end
                    end)
                end
                t.try:ClearAllPoints(); t.try:SetPoint("RIGHT", t.btn, "LEFT", -6, 0); t.try:SetShown(key ~= "kb")
                t.tryFn = function() if M:Preview(key, id) then P:Paint(); if C_Timer and C_Timer.After then C_Timer.After(20.5, function() P:Paint() end) end end end
            end
        end
    else
        local b = m.box
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 28, -top); b:SetSize(bw - lw - 14 - 56, 260)
        local def = M.ITEMS[key]
        local own = M:Owns(key)
        b.price:ClearAllPoints(); b.price:SetPoint("TOPLEFT", 0, 0); b.price:Set(def.price, bal < def.price and not own and REDTXT or GOLD)
        b.state:ClearAllPoints(); b.state:SetPoint("TOPLEFT", 0, -50)
        for _, x in ipairs({ b.buy, b.edit, b.clear, b.wear }) do x:Hide(); x:ClearAllPoints() end
        if not own then
            b.state:SetText("Not bought yet.")
            b.buy:Show(); b.buy:SetPoint("TOPLEFT", 0, -92); b.buy.label:SetText("Buy  " .. def.price)
            local can = bal >= def.price
            b.buy:SetStyle(can and "gold" or "pricey"); b.buy:SetEnabled(can)
            b.buy:SetScript("OnClick", function() P:Choose(def.name, { { "buy", "Buy for " .. def.price .. " Marks" } }, function() local ok, r = M:BuyItem(key); report(ok, ok and r or r) end) end)
        elseif key == "nplate" then
            local on = fx.np == "1"
            b.state:SetText("Nameplates are " .. (on and "|cff7ee37eon|r" or "|cffff7a6aoff|r") .. ".")
            b.edit:Show(); b.edit:SetPoint("TOPLEFT", 0, -92); b.edit.label:SetText(on and "Turn off" or "Turn on")
            b.edit:SetScript("OnClick", function() local ok, r = M:SetStyle({ np = on and "0" or "1" }); done(ok, r) end)
        else
            local fk = TEXT_ROWS[key]
            local cur = wornText(fx, key)
            b.state:SetText(cur and ("Showing:  |cffffd070" .. cur .. "|r") or "Nothing written yet.")
            b.edit:Show(); b.edit:SetPoint("TOPLEFT", 0, -92); b.edit.label:SetText(cur and "Change text" or "Write it")
            local lim = (key == "ctitle" and 20) or (key == "cap" and 40) or 60
            b.edit:SetScript("OnClick", function()
                P:Ask(def.name, "Up to " .. lim .. " characters.", "Text", lim, function(t) local ok, r = M:SetStyle({ [fk] = t }); done(ok, r) end, cur)
            end)
            if cur then
                b.clear:Show(); b.clear:SetPoint("LEFT", b.edit, "RIGHT", 12, 0)
                b.clear:SetScript("OnClick", function() local ok, r = M:SetStyle({ [fk] = "none" }); done(ok, r, "removed") end)
            end
            if key == "ctitle" and cur then
                local on = fx.ti == "custom"
                b.wear:Show(); b.wear:SetPoint("LEFT", b.clear, "RIGHT", 12, 0); b.wear.label:SetText(on and "Stop wearing" or "Wear it")
                b.wear:SetScript("OnClick", function() local ok, r = M:SetStyle({ ti = on and "none" or "custom" }); done(ok, r) end)
            end
        end
        b:Show()
    end
end

----------------------------------------------------------------------
-- PERKS: mystery crates and the Second shelf, the monthly Season Pass, and rival wagers
----------------------------------------------------------------------
-- Crates, Season Pass and Rivalries each have a page of their own. A page's painted background goes here when there is one;
-- until then it gets a plain dark panel.
local PAGE_ART = { pass = "mk_pass_bg", crates = "mk_crates_bg", rivals = "mk_rivals_bg", inv = "mk_inv_bg", earn = "mk_earn_bg" }
local FRAME_ART_INNER = {   -- the empty window of each reveal-card frame, as fractions of its square picture
    { 0.242, 0.127, 0.768, 0.744 }, { 0.254, 0.193, 0.748, 0.748 }, { 0.236, 0.189, 0.768, 0.742 }, { 0.262, 0.217, 0.738, 0.752 }, { 0.279, 0.264, 0.717, 0.736 } }

local function pageFrame(f, key)
    local v = CreateFrame("Frame", nil, f)
    v.bg = v:CreateTexture(nil, "BACKGROUND")
    if PAGE_ART[key] then v.bg:SetTexture(MEDIA .. PAGE_ART[key] .. ".tga")
    else v.bg:SetColorTexture(0.07, 0.05, 0.04, 1) end
    v.bg:SetAllPoints()
    return v
end
local function place0(v, bw, bh)
    v:ClearAllPoints(); v:SetPoint("TOPLEFT", 18, -BODY); v:SetSize(bw, bh)
end
local function box(parent, a)   -- a dark glass card with a thin gold edge
    local c = CreateFrame("Frame", nil, parent)
    c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.04, 0.03, 0.05, a or 0.72)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = c:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.80, 0.60, 0.25, 0.85); t:SetPoint(e[1]); t:SetPoint(e[2])
        if e[3] then t:SetHeight(1) else t:SetWidth(1) end
    end
    return c
end

-- Gift a crate: name, (crate), note. Called from the Gift button on a crate card (crate known) or the strip button.
function P:GiftCrateFlow(tier)
    local function send(to, t2)
        P:Ask("A note", "Up to " .. M.NOTE_MAX .. " characters. Optional.", "Note", M.NOTE_MAX, function(note)
            local ok, nm, cn = M:GiftCrate(to, tonumber(t2), note ~= "" and note or nil)
            report(ok, ok and ("sent a " .. tostring(cn) .. " to " .. tostring(nm) .. "; your next crate is 10% off") or nm)
        end)
    end
    local cr = tier and M.CRATES[tier]
    P:Ask(cr and ("Gift a " .. cr.name .. " to...") or "Gift a crate to...", "Type the guildmate's name. They open it themselves from their Inventory, and you get 10% off your next crate." .. (cr and ("  Cost: " .. cr.price .. " Marks.") or ""), "Name", 24, function(to)
        if tier then return send(to, tier) end
        local opts = {}
        for i2, cr2 in ipairs(M.CRATES) do opts[#opts + 1] = { i2, cr2.name .. "  (" .. cr2.price .. ")" } end
        P:Choose("Which crate?", opts, function(t2) send(to, t2) end)
    end)
end

-- Open a crate (bought, or one a guildmate sent) and play the show.
local function openCrate(i, giftKey)
    local ok, name, prize, gold
    if giftKey then ok, name, prize, gold = M:OpenGift(giftKey) else ok, name, prize, gold = M:BuyCrate(i) end
    if not ok then report(false, name) return end
    local function done()
        P.lastPrize = "You got: " .. tostring(name) .. (gold and (" + a " .. M:GoldText(gold) .. " voucher") or "") .. "  (+" .. M:ShardsFor(i) .. " Shards)"
        report(true, "crate: " .. tostring(name))
    end
    local CO = GuildOS.CrateOpen
    if not (CO and CO:Play(i, prize, done, gold)) then done() end
end

-- The drop rates of every crate: the fixed rarity chances (M.CRATE_ODDS) for the rarities I can still get.
local RARNAME = { "common", "uncommon", "rare", "epic", "legendary" }
local RARCOL = { common = "b0b0b8", uncommon = "4ccc66", rare = "5a99ff", epic = "b86bff", legendary = "ff9926" }
function P:CrateOdds()
    local a = M:Calc().fam[M:MyFam() or ""]
    local lines = {}
    for i = 1, (M:FestNow() and M.NTIERS or #M.CRATES) do
        local cr = M.CRATES[i]
        local parts = {}
        for _, o in ipairs(M:CrateTable(i, a)) do
            local pc = (string.format("%.1f", o[2]):gsub("%.0$", ""))
            local txt = o[1]:gsub("^%l", string.upper) .. " " .. pc .. "%"
            if o[2] > 0 and o[3] == 0 then txt = txt .. " (all owned: " .. o[4] .. " Shards)" end
            parts[#parts + 1] = "|cff" .. RARCOL[o[1]] .. txt .. "|r"
        end
        lines[#lines + 1] = "|cffffd070" .. cr.name .. "|r   " .. table.concat(parts, "  ") .. "\n      Gold voucher " .. (M.GOLD_CHANCE[i] or 0) .. "% a crate.   Pity: " .. M:PityNeed(i) .. " without a Rare or better, then the next one is."
    end
    local tot = 0
    for _, row in ipairs(M.GOLD_TABLE) do tot = tot + row[2] end
    local amts = {}
    for _, row in ipairs(M.GOLD_TABLE) do amts[#amts + 1] = M:GoldText(row[1]) .. " " .. (string.format("%.2f", 100 * row[2] / tot):gsub("0+$", ""):gsub("%.$", "")) .. "%" end
    local dup = {}
    for _, r in ipairs(M.RARITIES) do dup[#dup + 1] = r .. " " .. M.DUPE_SHARDS[r] end
    lines[#lines + 1] = "\n|cff9fb0c8Every crate rolls a rarity from its row, then gives an item of that rarity you do not own yet. If you own them all, it pays Shards instead (" .. table.concat(dup, ", ") .. ").\nWhen a voucher drops: " .. table.concat(amts, ", ") .. ". The whole guild can win at most " .. M:GoldText(M.GOLD_CAP_WEEK) .. " a Marks week.|r"
    P:Info("Crate drop rates", table.concat(lines, "\n"), nil, nil, 800, 600)
end

-- 5 crates of one kind for the price of 4 (once a Marks week). Used by the tag on each crate card and by the strip button.
local function bundleFlow(tier)
    local cr = M.CRATES[tier]
    if not cr then return end
    P:Choose("5 for 4: " .. cr.name, { { "go", "Pay " .. (cr.price * 4) .. " Marks, open 5 (the 5th is free)" } }, function()
        local ok, res = M:BuyBundle(tier)
        if not ok then report(false, res) return end
        local lines = {}
        for _, r in ipairs(res) do lines[#lines + 1] = tostring(r.name) .. (r.gold and ("  + " .. M:GoldText(r.gold) .. " voucher") or "") end
        P.lastPrize = "Bundle: " .. #res .. " crates opened"
        report(true, "bundle opened")
        P:Info("Bundle results", table.concat(lines, "\n"))
    end)
end

local function buildCrates(f)
    local v = pageFrame(f, "crates")
    v.head = box(v, 0.62)
    v.title = txt(v.head, 30, HEAD, "LEFT", true); v.title:SetText("Mystery Crates"); v.title:SetPoint("TOPLEFT", 18, -10)
    v.sub = txt(v.head, 14, IVORY, "LEFT"); v.sub:SetPoint("TOPLEFT", 20, -50); v.sub:SetWordWrap(true)
    v.sub:SetText("Pay once, get a surprise you do not own yet. Never a repeat. Every crate also pays Shards, which buy any Style item or frame. Gold vouchers, rarely.")
    v.fbox = box(v, 0.62)
    v.ftxt = txt(v.fbox, 14, GOLD or IVORY, "LEFT"); v.ftxt:SetWordWrap(true); v.ftxt:SetJustifyV("TOP")
    v.ftxt2 = txt(v.fbox, 14, IVORY, "LEFT"); v.ftxt2:SetWordWrap(true); v.ftxt2:SetJustifyV("TOP")
    v.cards = {}
    for i = 1, M.NTIERS do
        local cr = M.CRATES[i]
        local c = box(v, 0.78)
        c:EnableMouse(true)
        c.pic = c:CreateTexture(nil, "ARTWORK")
        if i == 6 then c.badge = c:CreateTexture(nil, "OVERLAY"); c.badge:SetSize(44, 44)
        else
            c.b4 = mkBtn(c, "5 for 4", 104, 28, "gold", 14)
            c.b4:SetFrameLevel(c:GetFrameLevel() + 5)
            tip(c.b4, function(t) t:AddLine("5 for 4", 1, 0.85, 0.4); t:AddLine("Once a Marks week: open 5 crates of this kind and pay for only 4. The 5th is free.", 1, 1, 1, true) end)
            c.b4:SetScript("OnClick", function() bundleFlow(i) end)
        end
        c.name = txt(c, 19, HEAD, "CENTER", true)
        c.what = txt(c, 13, IVORY, "CENTER"); c.what:SetWordWrap(true); c.what:SetJustifyV("TOP")
        c.odds = txt(c, 12, GREEN, "CENTER")
        c.btn = mkBtn(c, "Open", 170, 36, "gold", 15)
        c.gift = mkBtn(c, "Gift", 100, 36, "dark", 15)
        tip(c.gift, function(t) t:AddLine("Gift this crate", 1, 0.85, 0.4); t:AddLine("Buy one for a guildmate. It waits in their Inventory until they open it, and your next crate is 10% off.", 1, 1, 1, true) end)
        c.gift:SetScript("OnClick", function() P:GiftCrateFlow(i) end)
        c.ptrack = c:CreateTexture(nil, "ARTWORK", nil, 1); c.ptrack:SetColorTexture(0, 0, 0, 0.65)
        c.pfill = c:CreateTexture(nil, "ARTWORK", nil, 2); c.pfill:SetColorTexture(0.35, 0.8, 0.45, 0.95)
        c:SetScript("OnEnter", function() c.pic:SetTexture(MEDIA .. M:CrateOpenIcon(i) .. ".tga") end)
        -- hover: what is left in each rarity, and what you get when you own it all (pays Shards), plus this week's Featured prize
        c:HookScript("OnEnter", function()
            if not GameTooltip then return end
            GameTooltip:SetOwner(c, "ANCHOR_RIGHT"); GameTooltip:ClearLines()
            GameTooltip:AddLine(M.CRATES[i].name, 1, 0.85, 0.4)
            local a2 = M:Calc().fam[M:MyFam() or ""]
            for _, o in ipairs(M:CrateTable(i, a2)) do
                local pc = (string.format("%.1f", o[2]):gsub("%.0$", ""))
                local nm = o[1]:gsub("^%l", string.upper)
                if o[2] > 0 then
                    if o[3] == 0 then GameTooltip:AddLine(nm .. " " .. pc .. "%: you own them all, so it pays " .. o[4] .. " Shards", 0.7, 0.9, 0.7, true)
                    else GameTooltip:AddLine(nm .. " " .. pc .. "%: " .. o[3] .. " left to find", 1, 1, 1, true) end
                end
            end
            local ft = M:FeaturedPrize(now())
            if ft then GameTooltip:AddLine("Featured this week: " .. M:PrizeNameRaw(ft) .. " (x" .. M.FEATURED_MULT .. " chance in its rarity)", 1, 0.82, 0.3, true) end
            GameTooltip:Show()
        end)
        c:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c:SetScript("OnLeave", function() c.pic:SetTexture(MEDIA .. M:CrateIcon(i) .. ".tga") end)
        v.cards[i] = c
    end
    v.strip = box(v, 0.78)
    v.last = txt(v.strip, 15, HEAD, "LEFT"); v.last:SetWordWrap(false)
    v.vbtn = mkBtn(v.strip, "Vouchers", 150, 32, "dark", 14)
    v.vbtn:SetScript("OnClick", function() P:Vouchers() end)
    v.hbtn = mkBtn(v.strip, "History", 110, 32, "dark", 14)
    v.hbtn:SetScript("OnClick", function()
        local a = M:Calc().fam[M:MyFam() or ""]
        local lines = {}
        local n = a and #a.crates or 0
        for i = n, math.max(1, n - 19), -1 do
            local r = a.crates[i]
            lines[#lines + 1] = date("%d %b", r.at) .. "  " .. ((M.CRATES[r.tier] or { name = "Crate" }).name) .. (r.from and (" (from " .. M:Proper(r.from) .. ")") or "") .. ":  " .. M:PrizeName(r.prize) .. (r.gold and ("  + " .. M:GoldText(r.gold) .. " voucher") or "")
        end
        P:Info("Your last crates", #lines > 0 and table.concat(lines, "\n") or "You have not opened a crate yet.")
    end)
    v.bbtn = mkBtn(v.strip, "5 for 4", 110, 32, "gold", 14)
    tip(v.bbtn, function(t) t:AddLine("Crate bundle", 1, 0.85, 0.4); t:AddLine("Once a Marks week: open 5 crates of one kind and pay for 4. The 5th is free. Needs at least 5 items you do not own in that crate.", 1, 1, 1, true) end)
    v.bbtn:SetScript("OnClick", function()
        local opts = {}
        for i2, cr2 in ipairs(M.CRATES) do opts[#opts + 1] = { i2, cr2.name .. "  (4 x " .. cr2.price .. ")" } end
        P:Choose("Which crate, 5 for 4?", opts, function(t2) bundleFlow(tonumber(t2)) end)
    end)
    v.gbtn = mkBtn(v.strip, "Gift a crate", 130, 32, "gold", 14)
    tip(v.gbtn, function(t) t:AddLine("Gift a crate", 1, 0.85, 0.4); t:AddLine("Buy a crate for a guildmate. It waits in their Inventory until they open it, and your next crate is 10% off.", 1, 1, 1, true) end)
    v.gbtn:SetScript("OnClick", function() P:GiftCrateFlow() end)
    v.dbtn = mkBtn(v.strip, "Drop rates", 120, 32, "dark", 14)
    v.dbtn:SetScript("OnClick", function() P:CrateOdds() end)
    v.sbtn = mkBtn(v.strip, "Shard shop", 120, 32, "dark", 14)
    v.sbtn:SetScript("OnClick", function() if GuildOS.ShardShop then GuildOS.ShardShop:Show() end end)
    v.shelfIc = v.strip:CreateTexture(nil, "ARTWORK"); v.shelfIc:SetSize(40, 40); v.shelfIc:SetTexture(MEDIA .. "mk_pk_shelf2.tga")
    v.shelfT = txt(v.strip, 15, IVORY, "LEFT"); v.shelfT:SetText("Second shelf: five more Showcase pedestals (6 to 10). Needs the 5th slot first.")
    v.shelfB = mkBtn(v.strip, "Buy", 130, 32, "gold", 14)
    v.shelfB:SetScript("OnClick", function() local ok, rr = M:BuyItem("shelf2"); report(ok, rr) end)
    return v
end

local function buildPass(f)
    local v = pageFrame(f, "pass")
    v.title = txt(v, 26, HEAD, "LEFT", true)
    v.sub = txt(v, 14, IVORY, "LEFT"); v.sub:SetWordWrap(true); v.sub:SetJustifyV("TOP")
    v.pass = mkBtn(v, "Buy pass", 220, 42, "gold", 16)
    v.claimAll = mkBtn(v, "Claim all", 160, 42, "gold", 16)
    v.recap = mkBtn(v, "Recap", 130, 42, "dark", 16)
    v.recap:SetScript("OnClick", function() P:Recap() end)
    v.track = v:CreateTexture(nil, "ARTWORK", nil, -1); v.track:SetColorTexture(0, 0, 0, 0.55)
    v.fill = v:CreateTexture(nil, "ARTWORK"); v.fill:SetColorTexture(1, 0.82, 0.35, 0.95)
    v.barTxt = txt(v, 15, IVORY, "RIGHT", true)
    v.tick = {}
    for i = 1, 5 do v.tick[i] = txt(v, 12, IVORY, "CENTER") end
    local function cell(track)
        local c = {}
        c.bg = v:CreateTexture(nil, "ARTWORK", nil, 1); c.bg:SetColorTexture(0, 0, 0, 0.6)
        c.ic = v:CreateTexture(nil, "ARTWORK", nil, 2)
        c.pill = mkBtn(v, "Claim", 112, 24, "gold", 12)
        c.t = txt(v, 14, IVORY, "CENTER", true); c.t:SetWordWrap(true); c.t:SetJustifyV("MIDDLE")
        c.hit = CreateFrame("Button", nil, v); c.hit:SetFrameLevel(v:GetFrameLevel() + 6)
        return c
    end
    v.free, v.prem = {}, {}
    for i = 1, 5 do v.free[i] = cell("free"); v.prem[i] = cell("prem") end
    return v
end

local function buildRivals(f)
    local v = pageFrame(f, "rivals")
    v.title = txt(v, 30, HEAD, "CENTER", true); v.title:SetText("Rival Wagers")   -- written on the chalkboard in the picture
    v.sub = txt(v, 14, IVORY, "CENTER"); v.sub:SetWordWrap(true); v.sub:SetJustifyV("TOP")
    v.sub:SetText("Challenge a guildmate: whoever gains the most Notoriety in 7 days wins both stakes, less 10%. Three challenges a week.")
    v.chal = mkBtn(v, "Challenge someone", 240, 42, "gold", 16)
    v.chal:SetScript("OnClick", function()
        P:Ask("Challenge a guildmate", "Type their name. You both start counting Notoriety once they accept; most gained in 7 days wins both stakes, less a 10% cut.", "Name", 24, function(nm)
            local opts = {}
            for _, s2 in ipairs({ 10, 25, 50, 100 }) do opts[#opts + 1] = { s2, s2 .. " Marks each" } end
            P:Choose("Stake", opts, function(st2) local ok, r = M:Challenge(nm, st2); report(ok, ok and ("challenge sent to " .. tostring(r)) or r) end)
        end)
    end)
    v.rows = {}
    for i = 1, 6 do
        local r = box(v, 0.74)
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(44, 44); r.ic:SetTexture(MEDIA .. "mk_pk_wager.tga")
        r.a = txt(r, 18, HEAD, "LEFT", true); r.b = txt(r, 14, IVORY, "LEFT")
        r.btn = mkBtn(r, "Accept", 130, 34, "gold", 14)
        v.rows[i] = r
    end
    v.none = txt(v, 16, SOFT, "CENTER")
    return v
end

function P:Vouchers()
    local officer = GuildOS:IsOfficer()
    local list = M:Vouchers(not officer)
    local opts, byKey = {}, {}
    if officer then
        local pend = {}
        for _, vo in ipairs(list) do if not vo.paid then pend[#pend + 1] = vo end end
        table.sort(pend, function(a, b) return a.at < b.at end)
        for i = 1, math.min(10, #pend) do
            local vo = pend[i]
            opts[#opts + 1] = { vo.key, M:Proper(vo.fam) .. "  " .. M:GoldText(vo.amt) .. "  " .. date("%d %b", vo.at) }
        end
        if #opts == 0 then say("No unpaid vouchers.") return end
        P:Choose("Unpaid  (week " .. M:GoldText(M:VoucherWeek()) .. " of " .. M:GoldText(M.GOLD_CAP_WEEK) .. ")", opts, function(key)
            local who
            for _, vo in ipairs(pend) do if vo.key == key then who = M:Proper(vo.fam) .. " " .. M:GoldText(vo.amt) end end
            P:Choose("Pay " .. tostring(who), { { key, "I paid it from the Guild Bank" } }, function(k)
                local ok, r = M:PayVoucher(k); report(ok, ok and ("paid " .. tostring(r)) or r)
            end)
        end)
    else
        for i = 1, math.min(10, #list) do
            local vo = list[i]
            opts[#opts + 1] = { vo.key, M:GoldText(vo.amt) .. "  " .. date("%d %b", vo.at) .. (vo.paid and "  paid" or "  show an officer") }
        end
        if #opts == 0 then say("You have no gold vouchers yet. Crates can pay them, rarely.") return end
        P:Choose("Your gold vouchers", opts, function() say("Show an unpaid voucher to an officer or the Guild Master; they pay it from the Guild Bank.") end)
    end
end

function P:Recap()
    local st = M:PassState()
    if not st then say("No season right now.", true) return end
    local f, fm, pm, bm, bn = 0, 0, 0, 0, 0
    for _, T in ipairs(st.free) do if T.got then f = f + 1; fm = fm + (T.marks or 0) end end
    local pr = 0
    for _, T in ipairs(st.tiers) do if T.got then pr = pr + 1; pm = pm + (T.marks or 0) end end
    for _, B in ipairs(st.bonus.list) do if B.got then bn = bn + 1; bm = bm + B.marks end end
    local total = fm + pm + bm
    local body = "Notoriety gained this month: " .. st.gain .. "\n\nFree track: " .. f .. " of " .. #st.free .. " claimed (" .. fm .. " Marks)\n"
        .. (st.owned and ("Premium track: " .. pr .. " of " .. #st.tiers .. " claimed (" .. pm .. " Marks)\nBonus tiers: " .. bn .. " of " .. M.BONUS.max .. " claimed (" .. bm .. " Marks)")
            or "Premium: not bought this month")
        .. "\n\nMarks from the pass this month: " .. total
    local line = "[OutlawOS] " .. M:Proper(M.me()) .. "'s " .. st.sn.name .. " recap: " .. st.gain .. " Notoriety, " .. (f + pr + bn) .. " pass rewards, " .. total .. " Marks earned."
    P:Info(st.sn.name .. " recap", body, "Share in guild chat", function()
        if SendChatMessage then SendChatMessage(line, "GUILD") end
    end)
end

local function wagerLine(w, mine)
    local other = M:Proper(w.a == mine and w.b or w.a)
    local line
    if w.state == "open" then line = (w.a == mine) and ("Waiting for " .. other .. " to accept") or (other .. " challenges you")
    elseif w.state == "expired" then line = "Not accepted, stake returned"
    elseif w.state == "canceled" then line = "Cancelled, stake returned"
    elseif w.state == "draw" then line = "A draw, stakes returned"
    elseif w.state == "done" then line = (w.winner == mine) and ("You won" .. (w.forfeit and " (they did not report)" or "")) or (other .. " won")
    elseif w.state == "waiting" then line = "Waiting for final numbers"
    else line = "Running" end
    return other, line
end

local function pageSize(f)
    local W, H = f:GetWidth() or 1000, f:GetHeight() or 700
    if W < 600 then W = 1000 end
    if H < 500 then H = 700 end
    return W - 36, H - BODY - 16
end

local function paintCrates(f)
    local v = f.crates
    local bw, bh = pageSize(f)
    place0(v, bw, bh)
    local me, mine = M.me(), M:MyFam()
    local bal = M:Balance(me)
    local a = M:Calc().fam[mine or ""]
    local hw = math.min(math.floor(bw * 0.40), 640)
    v.head:ClearAllPoints(); v.head:SetPoint("TOPLEFT", 30, -16); v.head:SetSize(hw, 94)
    v.sub:SetWidth(hw - 40)
    local fest = M:FestNow()
    local n = fest and M.NTIERS or #M.CRATES        -- the Festival crate gets a sixth card only while it is on sale
    local pad, gap = 30, 14
    local cw = math.floor((bw - pad * 2 - gap * (n - 1)) / n)
    local top = math.floor(bh * 0.42)
    local ch = bh - top - 86
    if v.cards[6] then v.cards[6]:SetShown(fest and true or false) end
    local b4used = a and a.bundleUsed[math.floor((now() + 3 * 86400) / (7 * 86400))]
    for i = 1, n do
        local cr = M.CRATES[i]
        local c = v.cards[i]
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", pad + (i - 1) * (cw + gap), -top); c:SetSize(cw, ch)
        c.pic:ClearAllPoints(); c.pic:SetPoint("TOP", 0, -12); c.pic:SetSize(math.min(cw - 30, ch - 190, 190), math.min(cw - 30, ch - 190, 190)); c.pic:SetTexture(MEDIA .. M:CrateIcon(i) .. ".tga")
        if c.badge then c.badge:ClearAllPoints(); c.badge:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, -8); c.badge:SetTexture(MEDIA .. M:CrateBadge() .. ".tga") end
        c.name:ClearAllPoints(); c.name:SetPoint("TOP", c.pic, "BOTTOM", 0, -6); c.name:SetWidth(cw - 16); c.name:SetText(cr.name)
        c.what:ClearAllPoints(); c.what:SetPoint("TOP", c.name, "BOTTOM", 0, -8); c.what:SetWidth(cw - 28); c.what:SetText(cr.what)
        c.odds:ClearAllPoints(); c.odds:SetPoint("BOTTOM", c, "BOTTOM", 0, 58); c.odds:SetWidth(cw - 10)
        c.odds:SetText((M.GOLD_CHANCE[i] or 0) .. "% voucher chance  -  pity " .. math.min(M:PityNeed(i), (a and a.pityT and a.pityT[i]) or 0) .. "/" .. M:PityNeed(i))
        c.btn:ClearAllPoints(); c.btn:SetPoint("BOTTOMLEFT", 14, 14); c.btn:SetWidth(math.max(120, cw - 14 - 14 - 100 - 8))
        c.gift:ClearAllPoints(); c.gift:SetPoint("BOTTOMRIGHT", -14, 14)
        do   -- pity bar: fills toward the guaranteed Rare or better, turns gold when the next open is it
            local need = M:PityNeed(i)
            local have = math.min(need, (a and a.pityT and a.pityT[i]) or 0)
            local bw2 = math.max(10, cw - 40)
            c.ptrack:ClearAllPoints(); c.ptrack:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 20, 78); c.ptrack:SetSize(bw2, 7)
            c.pfill:ClearAllPoints(); c.pfill:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 20, 78)
            c.pfill:SetSize(math.max(1, math.floor(bw2 * have / need)), 7)
            if have >= need then c.pfill:SetColorTexture(1, 0.82, 0.3, 1) else c.pfill:SetColorTexture(0.35, 0.8, 0.45, 0.95) end
            c.pfill:SetShown(have > 0)
        end
        if c.b4 then
            c.b4:ClearAllPoints(); c.b4:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -8)
            setLabel(c.b4, b4used and "Used" or "5 for 4"); c.b4:SetStyle(b4used and "dark" or "gold"); c.b4:SetEnabled(not b4used)
        end
        c.gift:SetStyle("gold")
        local empty = a and #M:CratePool(i, a) == 0 and now() < M.ODDS2_FROM
        local price = (a and a.crateDisc and i ~= 6) and M:DiscPrice(cr.price) or cr.price
        local can = bal >= price and not empty
        c.btn:SetStyle(can and "gold" or (empty and "dark" or "pricey")); setLabel(c.btn, empty and "All owned" or ((price < cr.price) and ("Open  " .. price .. "  (-10%)") or ("Open  " .. price))); c.btn:SetEnabled(can)
        c.btn:SetScript("OnClick", function()
            P:Choose(cr.name, { { "go", "Open for " .. price .. " Marks" } }, function() openCrate(i) end)
        end)
    end
    do   -- the banner beside the title: the festival crate countdown and this week's Featured prize
        local lines = {}
        local fc = M:FestCountdown(); if fc then lines[#lines + 1] = fc end
        local ft = M:FeaturedPrize(now())
        if ft then lines[#lines + 1] = "Featured this week: " .. M:PrizeNameRaw(ft) .. " (" .. M:PrizeRarity(ft) .. "), x" .. M.FEATURED_MULT .. " the usual chance in its rarity." end
        v.fbox:ClearAllPoints(); v.fbox:SetPoint("TOPLEFT", 30 + hw + 14, -16); v.fbox:SetSize(math.min(560, bw - (30 + hw + 14) - 30), 94)
        local tw = math.min(560, bw - (30 + hw + 14) - 30) - 28
        v.ftxt:ClearAllPoints(); v.ftxt:SetPoint("TOPLEFT", 14, -10); v.ftxt:SetWidth(tw); v.ftxt:SetText(lines[1] or "")
        v.ftxt2:ClearAllPoints(); v.ftxt2:SetPoint("TOPLEFT", 14, -52); v.ftxt2:SetWidth(tw); v.ftxt2:SetText(lines[2] or "")
        v.fbox:SetShown(#lines > 0)
    end
    v.strip:ClearAllPoints(); v.strip:SetPoint("BOTTOMLEFT", pad, 14); v.strip:SetSize(bw - pad * 2, 62)
    v.last:ClearAllPoints(); v.last:SetPoint("LEFT", 18, 0); v.last:SetWidth(math.floor((bw - pad * 2) * 0.26)); v.last:SetText(P.lastPrize or "")
    v.vbtn:ClearAllPoints(); v.vbtn:SetPoint("RIGHT", -16, 0)
    v.hbtn:ClearAllPoints(); v.hbtn:SetPoint("RIGHT", v.vbtn, "LEFT", -10, 0)
    v.bbtn:ClearAllPoints(); v.bbtn:SetPoint("RIGHT", v.hbtn, "LEFT", -10, 0)
    v.gbtn:ClearAllPoints(); v.gbtn:SetPoint("RIGHT", v.bbtn, "LEFT", -10, 0)
    do
        local used = a and a.bundleUsed[math.floor((now() + 3 * 86400) / (7 * 86400))]
        setLabel(v.bbtn, used and "Bundle used" or "5 for 4"); v.bbtn:SetStyle(used and "dark" or "gold"); v.bbtn:SetEnabled(not used)
        v.sub:SetText("Pay once, get a surprise you do not own yet. Buy 4, get the 5th free: every crate has a 5 for 4 tag, once a Marks week. Press Gift on any crate to send one to a guildmate.")
    end
    local officer = GuildOS:IsOfficer()
    local cnt = 0
    for _, vo in ipairs(M:Vouchers(not officer)) do if not vo.paid then cnt = cnt + 1 end end
    setLabel(v.vbtn, "Vouchers " .. cnt)
    local def = M.ITEMS.shelf2
    local own = M:Owns("shelf2")
    local needs = not M:Owns("pin5")
    local canS = not own and not needs and bal >= def.price
    v.dbtn:ClearAllPoints(); v.dbtn:SetPoint("RIGHT", v.gbtn, "LEFT", -10, 0)
    v.sbtn:ClearAllPoints(); v.sbtn:SetPoint("RIGHT", v.dbtn, "LEFT", -10, 0)
    v.shelfB:ClearAllPoints(); v.shelfB:SetPoint("RIGHT", v.sbtn, "LEFT", -14, 0)
    setLabel(v.shelfB, own and "Owned" or (needs and "Slot 5 first" or ("Buy  " .. def.price)))
    v.shelfB:SetStyle(canS and "gold" or ((own or needs) and "dark" or "pricey")); v.shelfB:SetEnabled(canS)
    v.shelfIc:ClearAllPoints(); v.shelfIc:SetPoint("LEFT", v.last, "RIGHT", 16, 0)
    v.shelfT:ClearAllPoints(); v.shelfT:SetPoint("LEFT", v.shelfIc, "RIGHT", 10, 0); v.shelfT:SetPoint("RIGHT", v.shelfB, "LEFT", -12, 0); v.shelfT:SetWordWrap(true)
end

-- Where things are in the painted Season Pass picture (1672 x 941): the five medallion sockets and the two rails.
local PASS_X = { 393, 657, 917, 1180, 1448 }
local PASS_FREE_Y, PASS_PREM_Y, PASS_BAR_Y = 395, 640, 518

-- What one medallion on the Season Pass holds, in words: { { kind, text, sub } }.
local function passItems(st, T, free)
    local out = {}
    if T.marks then out[#out + 1] = { "marks", T.marks .. " Marks", "Added to your balance when you claim it." } end
    if T.opt == "ti" then out[#out + 1] = { "title", st.sn.title, "A title after your name, yours to keep." }
    elseif T.opt == "nc" then out[#out + 1] = { "nc", "Season name colour", "Your name in the " .. st.sn.month .. " colour." }
    elseif T.opt == "ng" then out[#out + 1] = { "ng", st.sn.month .. " name glow", "A soft glow behind your name." } end
    if T.keep then out[#out + 1] = { "keep", st.sn.keepName, "A Season Seal for your Keepsakes Collection." } end
    if T.kb then out[#out + 1] = { "kb", "Legendary backdrop", "A Keepsakes Collection backdrop. Earned only here." } end
    return out
end
-- A look at the reward before you earn it: your own name in the colour, glow or title, and the pictures of the Seal and the backdrop.
function P:PassPreview(st, T, label)
    local d = P.prevDlg
    if not d then
        d = dialog("OutlawOSMarksPassPreview", 620, 400)
        d.title = txt(d, 20, HEAD, "LEFT", true); d.title:SetPoint("TOPLEFT", 24, -20)
        d.rows = {}
        for i = 1, 4 do
            local r = CreateFrame("Frame", nil, d)
            r.well = r:CreateTexture(nil, "BACKGROUND"); r.well:SetColorTexture(0, 0, 0, 0.45); r.well:SetPoint("TOPLEFT", 0, 0); r.well:SetSize(200, 92)
            r.glow = r:CreateTexture(nil, "ARTWORK"); r.glow:SetTexture(MEDIA .. "mk_ng_halo.tga"); r.glow:SetBlendMode("ADD"); r.glow:Hide()
            r.pic = r:CreateTexture(nil, "ARTWORK", nil, 1); r.pic:Hide()
            r.sample = txt(r, 22, IVORY, "CENTER", true); r.sample:SetPoint("CENTER", r.well, "CENTER", 0, 0); r.sample:SetWidth(190)
            r.t1 = txt(r, 17, HEAD, "LEFT", true); r.t1:SetPoint("TOPLEFT", 216, -14); r.t1:SetWidth(340)
            r.t2 = txt(r, 14, IVORY, "LEFT"); r.t2:SetPoint("TOPLEFT", r.t1, "BOTTOMLEFT", 0, -6); r.t2:SetWidth(340); r.t2:SetWordWrap(true); r.t2:SetJustifyV("TOP")
            d.rows[i] = r
        end
        d.close = mkBtn(d, "Close", 110, 32, "dark", 14); d.close:SetPoint("BOTTOMRIGHT", -22, 16)
        d.close:SetScript("OnClick", function() d:Hide() end)
        P.prevDlg = d
    end
    d.title:SetText(label or "Reward")
    local items = passItems(st, T)
    local who = M:Proper(M:MyFam() or M.me())
    local sn = st.sn
    for i, r in ipairs(d.rows) do
        local it = items[i]
        if not it then r:Hide() else
            r:Show(); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 24, -58 - (i - 1) * 102); r:SetSize(572, 92)
            r.glow:Hide(); r.pic:Hide(); r.sample:SetText(""); r.sample:SetTextColor(1, 0.95, 0.8)
            local k = it[1]
            if k == "marks" then r.sample:SetText(T.marks); r.sample:SetTextColor(1, 0.82, 0.35)
                r.pic:SetTexture(MEDIA .. "mk_coin.tga"); r.pic:SetTexCoord(0, 1, 0, 1); r.pic:SetSize(34, 34); r.pic:ClearAllPoints(); r.pic:SetPoint("RIGHT", r.well, "CENTER", -26, 0)
                r.sample:ClearAllPoints(); r.sample:SetPoint("LEFT", r.well, "CENTER", -14, 0); r.sample:SetJustifyH("LEFT"); r.pic:Show()
            else
                r.sample:ClearAllPoints(); r.sample:SetPoint("CENTER", r.well, "CENTER", 0, 0); r.sample:SetJustifyH("CENTER")
            end
            if k == "title" then r.sample:SetText(who .. " |cffffd070" .. sn.title .. "|r"); r.sample:SetFont(r.sample:GetFont() or STANDARD_TEXT_FONT, 16, "")
            elseif k == "nc" then r.sample:SetText(who); r.sample:SetTextColor(sn.rgb[1], sn.rgb[2], sn.rgb[3])
            elseif k == "ng" then
                r.sample:SetText(who); r.sample:SetTextColor(1, 0.95, 0.8)
                r.glow:ClearAllPoints(); r.glow:SetPoint("CENTER", r.well, "CENTER", 0, 0); r.glow:SetSize(190, 70); r.glow:SetVertexColor(sn.rgb[1], sn.rgb[2], sn.rgb[3]); r.glow:Show()
            elseif k == "keep" then
                r.pic:SetTexture(MEDIA .. "mk_sd_" .. sn.key:sub(5, 6) .. ".tga"); r.pic:SetTexCoord(0, 1, 0, 1); r.pic:SetSize(80, 80); r.pic:ClearAllPoints(); r.pic:SetPoint("CENTER", r.well, "CENTER", 0, 0); r.pic:Show()
            elseif k == "kb" then
                r.pic:SetTexture(MEDIA .. "mk_kb_" .. tostring(T.kb) .. ".tga"); r.pic:SetTexCoord(0, 1, 0, 1); r.pic:SetSize(176, 88); r.pic:ClearAllPoints(); r.pic:SetPoint("CENTER", r.well, "CENTER", 0, 0); r.pic:Show()
            end
            r.t1:SetText(it[2]); r.t2:SetText(it[3])
        end
    end
    d:SetSize(620, 58 + #items * 102 + 62)
    d:Show()
end

local function paintPass(f)
    local v = f.pass
    local bw, bh = pageSize(f)
    place0(v, bw, bh)
    local sx, sy = bw / 1672, bh / 941
    local sc = (sx + sy) / 2
    local me, mine = M.me(), M:MyFam()
    local bal = M:Balance(me)
    local st = M:PassState()
    local function at(obj, x, y, rel)
        obj:ClearAllPoints(); obj:SetPoint("CENTER", v, "TOPLEFT", x * sx, -(y * sy))
    end
    v.title:ClearAllPoints(); v.title:SetPoint("TOPLEFT", v, "TOPLEFT", 40 * sx, -(838 * sy))
    v.sub:ClearAllPoints(); v.sub:SetPoint("TOPLEFT", v, "TOPLEFT", 42 * sx, -(838 * sy + 36)); v.sub:SetWidth(bw * 0.6)
    v.pass:ClearAllPoints(); v.pass:SetPoint("CENTER", v, "TOPLEFT", 1480 * sx, -(878 * sy))
    v.claimAll:ClearAllPoints(); v.claimAll:SetPoint("CENTER", v, "TOPLEFT", 1290 * sx, -(878 * sy))
    v.recap:ClearAllPoints(); v.recap:SetPoint("CENTER", v, "TOPLEFT", 1130 * sx, -(878 * sy))
    for i = 1, 5 do
        for _, c in ipairs({ v.free[i], v.prem[i] }) do c.ic:Hide(); c.pill:Hide(); c.t:SetText(""); c.hit:Hide() end
    end
    v.fill:Hide(); v.track:Hide(); v.barTxt:Hide()
    for i = 1, 5 do v.tick[i]:Hide(); v.free[i].bg:Hide(); v.prem[i].bg:Hide() end
    if not st then
        v.title:SetText("Season Pass"); v.sub:SetText("No season right now.")
        v.pass:Hide(); v.claimAll:Hide(); v.recap:Hide()
        return
    end
    v.title:SetText(st.sn.name)
    v.sub:SetWidth(bw * 0.38)
    v.sub:SetText("Notoriety gained since the 1st: " .. st.gain .. ". Free track for everyone; Premium is " .. M.PASS.price .. " Marks once, with bonus tiers: " .. M.BONUS.marks .. " Marks per " .. M.BONUS.every .. " Notoriety past " .. M.PASS.free[#M.PASS.free].gain .. ".")
    do
        local n = 0
        for _, T in ipairs(st.free) do if T.ready then n = n + 1 end end
        for _, T in ipairs(st.tiers) do if T.ready then n = n + 1 end end
        n = n + st.bonus.ready
        v.claimAll:Show(); v.recap:Show()
        setLabel(v.claimAll, n > 0 and ("Claim all  " .. n) or "Claim all")
        v.claimAll:SetStyle(n > 0 and "gold" or "dark"); v.claimAll:SetEnabled(n > 0)
        v.claimAll:SetScript("OnClick", function()
            local ok, c1, m1 = M:ClaimAll()
            if ok then report(true, "claimed " .. c1 .. " rewards (" .. m1 .. " Marks)") else report(false, c1) end
        end)
    end
    if st.owned then v.pass:Hide() else
        v.pass:Show()
        local can = bal >= M.PASS.price
        v.pass:SetStyle(can and "gold" or "pricey"); setLabel(v.pass, "Buy Premium  " .. M.PASS.price); v.pass:SetEnabled(can)
        v.pass:SetScript("OnClick", function() P:Choose(st.sn.name, { { "go", "Buy Premium for " .. M.PASS.price .. " Marks" } }, function()
            local ok, r, n, m = M:BuyPass()
            if ok and (n or 0) > 0 then report(true, r .. " Premium. You already earned " .. n .. " rewards this month: all claimed (" .. m .. " Marks)")
            else report(ok, r) end
        end) end)
    end
    -- progress along the thin bar between the rails
    do
        local pts = { { 0, 300 } }
        for i, T in ipairs(st.tiers) do pts[#pts + 1] = { T.gain, PASS_X[i] } end
        local g, px = st.gain, 285
        for i = 2, #pts do
            if g >= pts[i][1] then px = pts[i][2]
            else px = pts[i - 1][2] + (pts[i][2] - pts[i - 1][2]) * (g - pts[i - 1][1]) / (pts[i][1] - pts[i - 1][1]); break end
        end
        v.track:ClearAllPoints(); v.track:SetPoint("LEFT", v, "TOPLEFT", 285 * sx, -(PASS_BAR_Y * sy)); v.track:SetSize((PASS_X[5] + 60 - 285) * sx, 22 * sy); v.track:Show()
        local last = st.tiers[#st.tiers]
        v.barTxt:ClearAllPoints(); v.barTxt:SetWidth(360 * sx); v.barTxt:SetJustifyH("RIGHT"); v.barTxt:SetPoint("RIGHT", v, "TOPLEFT", (PASS_X[5] + 58) * sx, -(PASS_BAR_Y * sy))
        v.barTxt:SetText(st.gain .. " / " .. (last and last.gain or 60) .. " Notoriety"); v.barTxt:Show()
        for i, T in ipairs(st.tiers) do
            local tk = v.tick[i]
            tk:ClearAllPoints(); tk:SetPoint("CENTER", v, "TOPLEFT", PASS_X[i] * sx, -((PASS_BAR_Y + 31) * sy))
            tk:SetText(tostring(T.gain)); tk:SetTextColor(st.gain >= T.gain and 1 or 0.85, st.gain >= T.gain and 0.82 or 0.85, st.gain >= T.gain and 0.35 or 0.85); tk:Show()
        end
        if px > 285 then
            v.fill:ClearAllPoints(); v.fill:SetPoint("LEFT", v, "TOPLEFT", 285 * sx, -(PASS_BAR_Y * sy)); v.fill:SetSize((px - 285) * sx, 14 * sy); v.fill:Show()
        end
    end
    local winter = (st.sn.key == "202612")
    local function icon(i, track)
        if winter then return MEDIA .. (track == "free" and "mk_pt_3" or ("mk_pt_" .. i)) .. ".tga" end
        return MEDIA .. "mk_sd_" .. st.sn.key:sub(5, 6) .. ".tga"
    end
    for i = 1, 5 do
        local x = PASS_X[i]
        local F = st.free[i]
        local c = v.free[i]
        c.ic:SetTexture(icon(i, "free")); c.ic:SetSize(88 * sc, 88 * sc); at(c.ic, x, PASS_FREE_Y); c.ic:SetAlpha(F.got and 1 or 0.6); c.ic:Show()
        at(c.pill, x, PASS_FREE_Y - 92); c.pill:Show()
        c.bg:ClearAllPoints(); c.bg:SetPoint("CENTER", v, "TOPLEFT", x * sx, -((PASS_FREE_Y - 116) * sy)); c.bg:SetSize(232 * sx, 22 * sy); c.bg:Show()
        do   -- two lines on a plate that fits them: the Notoriety needed, then the reward
            local txtF = "|cffe6c065Gain " .. F.gain .. " Notoriety|r\n|cfffff3d8" .. F.marks .. " Marks" .. (F.opt and ("|r\n|cfffff3d8+ " .. st.sn.month .. " name glow") or "")
            local nl2 = F.opt and 3 or 2
            local ph2 = nl2 * 17 + 8
            c.bg:SetSize(232 * sx, ph2 * sy); c.bg:ClearAllPoints(); c.bg:SetPoint("CENTER", v, "TOPLEFT", x * sx, -((PASS_FREE_Y - 108 - ph2 / 2) * sy))
            at(c.t, x, PASS_FREE_Y - 108 - ph2 / 2); c.t:SetWidth(226 * sx); c.t:SetText(txtF)
        end
        c.hit:ClearAllPoints(); c.hit:SetPoint("CENTER", v, "TOPLEFT", x * sx, -(PASS_FREE_Y * sy)); c.hit:SetSize(92 * sc, 92 * sc); c.hit:Show()
        c.hit:SetScript("OnClick", function() pcall(P.PassPreview, P, st, { marks = F.marks, opt = F.opt }, "Free reward at " .. F.gain .. " Notoriety") end)
        c.hit:SetScript("OnEnter", function(self) if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Click to preview this reward", 1, 0.82, 0.3); GameTooltip:Show() end end)
        c.hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        if F.got and F.opt then
            local fx = M:FlairOf(me)
            local worn = fx[F.opt] == ("s" .. st.sn.key)
            setLabel(c.pill, worn and "Remove" or "Wear"); c.pill:SetStyle(worn and "dark" or "gold"); c.pill:SetEnabled(true)
            c.pill:SetScript("OnClick", function() local ok, rr = M:SetStyle({ [F.opt] = worn and "none" or ("s" .. st.sn.key) }); report(ok, ok and (worn and "removed" or "worn") or rr) end)
        elseif F.got then setLabel(c.pill, "Claimed"); c.pill:SetStyle("dark"); c.pill:SetEnabled(false)
        elseif F.ready then
            setLabel(c.pill, "Claim"); c.pill:SetStyle("gold"); c.pill:SetEnabled(true)
            c.pill:SetScript("OnClick", function() local ok, rr = M:ClaimFree(i); report(ok, ok and "free reward claimed" or rr) end)
        else setLabel(c.pill, "Locked"); c.pill:SetStyle("dark"); c.pill:SetEnabled(false) end
        local T = st.tiers[i]
        local d = v.prem[i]
        d.ic:SetTexture(icon(i, "prem")); d.ic:SetSize(88 * sc, 88 * sc); at(d.ic, x, PASS_PREM_Y); d.ic:SetAlpha(T.got and 1 or 0.6); d.ic:Show()
        at(d.pill, x, PASS_PREM_Y + 92); d.pill:Show()
        local parts = {}
        if T.marks then parts[#parts + 1] = T.marks .. " Marks" end
        if T.opt == "ti" then parts[#parts + 1] = "Title: " .. st.sn.title elseif T.opt == "nc" then parts[#parts + 1] = "Season name colour" end
        if T.keep then parts[#parts + 1] = "+ " .. st.sn.keepName end
        if T.kb then parts[#parts + 1] = "+ Legendary backdrop" end
        do
            local nl2 = 1 + math.max(1, #parts)
            local ph2 = nl2 * 17 + 8
            local cy = PASS_PREM_Y + 108 + ph2 / 2
            d.bg:ClearAllPoints(); d.bg:SetPoint("CENTER", v, "TOPLEFT", x * sx, -(cy * sy)); d.bg:SetSize(232 * sx, ph2 * sy); d.bg:Show()
            at(d.t, x, cy); d.t:SetWidth(226 * sx); d.t:SetText("|cffe6c065Gain " .. T.gain .. " Notoriety|r\n|cfffff3d8" .. table.concat(parts, "|r\n|cfffff3d8") .. "|r")
        end
        d.hit:ClearAllPoints(); d.hit:SetPoint("CENTER", v, "TOPLEFT", x * sx, -(PASS_PREM_Y * sy)); d.hit:SetSize(92 * sc, 92 * sc); d.hit:Show()
        d.hit:SetScript("OnClick", function() pcall(P.PassPreview, P, st, T, "Premium reward at " .. T.gain .. " Notoriety") end)
        d.hit:SetScript("OnEnter", function(self) if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Click to preview this reward", 1, 0.82, 0.3); GameTooltip:Show() end end)
        d.hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        if T.got and T.opt then
            local fx = M:FlairOf(me)
            local worn = fx[T.opt] == ("s" .. st.sn.key)
            setLabel(d.pill, worn and "Remove" or "Wear"); d.pill:SetStyle(worn and "dark" or "gold"); d.pill:SetEnabled(true)
            d.pill:SetScript("OnClick", function() local ok, rr = M:SetStyle({ [T.opt] = worn and "none" or ("s" .. st.sn.key) }); report(ok, ok and (worn and "removed" or "worn") or rr) end)
        elseif T.got then
            setLabel(d.pill, "Claimed"); d.pill:SetStyle("dark"); d.pill:SetEnabled(false)
        elseif T.ready then
            setLabel(d.pill, "Claim"); d.pill:SetStyle("gold"); d.pill:SetEnabled(true)
            d.pill:SetScript("OnClick", function() local ok, rr = M:ClaimPass(i); report(ok, ok and "pass reward claimed" or rr) end)
        else
            setLabel(d.pill, st.owned and "Locked" or "Premium"); d.pill:SetStyle("dark"); d.pill:SetEnabled(false)
        end
    end
end

local function paintRivals(f)
    local v = f.rivals
    local bw, bh = pageSize(f)
    place0(v, bw, bh)
    local me, mine = M.me(), M:MyFam()
    local bal = M:Balance(me)
    local cx, bwid = 1090 / 1672 * bw, 400 / 1672 * bw
    v.title:ClearAllPoints(); v.title:SetPoint("CENTER", v, "TOPLEFT", cx, -(118 / 941 * bh)); v.title:SetWidth(bwid)
    v.sub:ClearAllPoints(); v.sub:SetPoint("TOP", v, "TOPLEFT", cx, -(146 / 941 * bh)); v.sub:SetWidth(bwid - 20)
    local top = math.floor(bh * 0.58)
    v.chal:ClearAllPoints(); v.chal:SetPoint("TOPRIGHT", -30, -(top - 48))
    local pad = 30
    local ws = M:Wagers()
    local rh, gap = 50, 8
    for i, r in ipairs(v.rows) do
        local w = (i <= 5) and ws[i] or nil
        if w then
            r:Show(); r:ClearAllPoints(); r:SetPoint("TOPLEFT", pad, -top - (i - 1) * (rh + gap)); r:SetSize(bw - pad * 2, rh)
            r.ic:ClearAllPoints(); r.ic:SetPoint("LEFT", 14, 0)
            local other, line = wagerLine(w, mine)
            r.a:ClearAllPoints(); r.a:SetPoint("TOPLEFT", 80, -6); r.a:SetText(other .. "  -  " .. w.stake .. " Marks")
            r.b:ClearAllPoints(); r.b:SetPoint("TOPLEFT", 80, -28); r.b:SetText(line)
            r.btn:ClearAllPoints(); r.btn:SetPoint("RIGHT", -16, 0)
            if w.state == "open" and w.b == mine and not w.acc then
                r.btn:Show(); setLabel(r.btn, "Accept"); r.btn:SetStyle(bal >= w.stake and "gold" or "pricey"); r.btn:SetEnabled(bal >= w.stake)
                r.btn:SetScript("OnClick", function() local ok, rr = M:AcceptWager(w.id); report(ok, ok and "wager accepted" or rr) end)
            elseif w.state == "open" and w.a == mine and not w.acc then
                r.btn:Show(); setLabel(r.btn, "Cancel"); r.btn:SetStyle("dark"); r.btn:SetEnabled(true)
                r.btn:SetScript("OnClick", function()
                    P:Info("Cancel challenge", "Take back your challenge to " .. other .. "? Your " .. w.stake .. "-Mark stake comes straight back.", "Yes, cancel it", function()
                        local ok, rr = M:CancelWager(w.id); report(ok, ok and "challenge cancelled, stake returned" or rr)
                    end)
                end)
            else r.btn:Hide() end
        else r:Hide() end
    end
    v.none:ClearAllPoints(); v.none:SetPoint("TOP", 0, -top - 20); v.none:SetWidth(bw - 100)
    v.none:SetText(#ws == 0 and "No rivalries yet. Pick a name and start one." or "")
end

----------------------------------------------------------------------
-- INVENTORY: crates other members sent me, and the boosts and perks I am holding
----------------------------------------------------------------------
local INVROWS = 6
local function buildInventory(f)
    local v = pageFrame(f, "inv")
    v.title = txt(v, 30, HEAD, "LEFT", true); v.title:SetText("Inventory")
    v.sub = txt(v, 14, IVORY, "LEFT"); v.sub:SetWordWrap(true)
    v.sub:SetText("Crates guildmates sent you wait here until you open them. Below are the boosts and perks you are holding.")
    v.left, v.right = box(v, 0.80), box(v, 0.80)
    v.lt = txt(v.left, 22, HEAD, "LEFT", true); v.lt:SetText("Unopened crates"); v.lt:SetPoint("TOPLEFT", 20, -14)
    v.lrule = v.left:CreateTexture(nil, "ARTWORK"); v.lrule:SetColorTexture(0.80, 0.60, 0.25, 0.5); v.lrule:SetHeight(1)
    v.lrule:SetPoint("TOPLEFT", 16, -46); v.lrule:SetPoint("TOPRIGHT", -16, -46)
    v.empty = txt(v.left, 15, SOFT, "LEFT"); v.empty:SetPoint("TOPLEFT", 22, -64); v.empty:SetWordWrap(true)
    v.crows = {}
    for i = 1, INVROWS do
        local r = CreateFrame("Frame", nil, v.left)
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(56, 56); r.ic:SetPoint("LEFT", 6, 0)
        r.t = txt(r, 18, HEAD, "LEFT", true); r.t:SetPoint("TOPLEFT", 74, -8)
        r.s = txt(r, 13, IVORY, "LEFT"); r.s:SetPoint("TOPLEFT", 74, -34); r.s:SetWordWrap(false)
        r.btn = mkBtn(r, "Open", 120, 36, "gold", 15); r.btn:SetPoint("RIGHT", -6, 0)
        v.crows[i] = r
    end
    v.more = txt(v.left, 13, SOFT, "LEFT")
    v.rt = txt(v.right, 22, HEAD, "LEFT", true); v.rt:SetText("Boosts and perks"); v.rt:SetPoint("TOPLEFT", 20, -14)
    v.rrule = v.right:CreateTexture(nil, "ARTWORK"); v.rrule:SetColorTexture(0.80, 0.60, 0.25, 0.5); v.rrule:SetHeight(1)
    v.rrule:SetPoint("TOPLEFT", 16, -46); v.rrule:SetPoint("TOPRIGHT", -16, -46)
    v.rrows = {}
    for i = 1, 8 do
        local r = CreateFrame("Frame", nil, v.right)
        r.t = txt(r, 16, HEAD, "LEFT", true); r.t:SetPoint("TOPLEFT", 6, -4)
        r.s = txt(r, 13, IVORY, "LEFT"); r.s:SetPoint("TOPLEFT", 6, -26); r.s:SetWordWrap(true); r.s:SetJustifyV("TOP")
        r.btn = mkBtn(r, "Go", 120, 30, "dark", 13); r.btn:SetPoint("RIGHT", -4, 0)
        v.rrows[i] = r
    end
    return v
end

local function paintInventory(f)
    local v = f.inv
    local bw, bh = pageSize(f)
    place0(v, bw, bh)
    local inv = M:Inventory()
    v.title:ClearAllPoints(); v.title:SetPoint("TOPLEFT", 36, -22)
    v.sub:ClearAllPoints(); v.sub:SetPoint("TOPLEFT", 38, -62); v.sub:SetWidth(bw - 80)
    local top = 100
    local lw = math.floor((bw - 60) * 0.52)
    v.left:ClearAllPoints(); v.left:SetPoint("TOPLEFT", 30, -top); v.left:SetSize(lw, bh - top - 24)
    v.right:ClearAllPoints(); v.right:SetPoint("TOPLEFT", 30 + lw + 16, -top); v.right:SetSize(bw - 60 - lw - 16, bh - top - 24)
    -- crates
    local list = inv.crates
    local fit = math.max(1, math.min(INVROWS, math.floor((bh - top - 24 - 70) / 74)))
    v.empty:SetWidth(lw - 44)
    v.empty:SetText(#list == 0 and "Nothing waiting. When a guildmate gifts you a crate it shows up here, and you open it when you like." or "")
    for i, r in ipairs(v.crows) do
        local g = list[i]
        if not g or i > fit then r:Hide() else
            r:Show(); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 14, -58 - (i - 1) * 74); r:SetPoint("TOPRIGHT", -14, -58 - (i - 1) * 74); r:SetHeight(68)
            local cr = M.CRATES[g.tier]
            r.ic:SetTexture(MEDIA .. M:CrateIcon(g.tier) .. ".tga")
            r.t:SetText((cr and cr.name or "Crate") .. " from " .. M:Proper(g.from))
            r.s:SetWidth(lw - 74 - 150); r.s:SetText(date("%d %b", g.at) .. (g.note and ("  -  " .. g.note) or ""))
            r.btn:SetStyle("gold"); r.btn:SetEnabled(true)
            r.btn:SetScript("OnClick", function() P:Choose((cr and cr.name or "Crate") .. " from " .. M:Proper(g.from), { { "go", "Open it now" } }, function() openCrate(g.tier, g.key) end) end)
        end
    end
    v.more:ClearAllPoints(); v.more:SetPoint("TOPLEFT", 22, -58 - fit * 74)
    v.more:SetText(#list > fit and ("and " .. (#list - fit) .. " more") or "")
    -- boosts and perks
    local rows = {}
    rows[#rows + 1] = { "Crate discount", inv.disc and ("You gifted a crate: your next crate costs " .. math.floor(M.CRATE_DISC * 100) .. "% less. It applies on its own.") or "None right now. Gift someone a crate and your next crate is 10% off.", "Gift a crate", function() P:Tab("crates") end }
    rows[#rows + 1] = { "Shards", inv.shards .. " Shards. Every crate you open pays " .. math.floor(M.SHARD_PCT * 100) .. "% of its price in Shards. Spend them in the Style tab or the Frame Picker: a Style item or frame costs its Marks price in Shards.", "Style", function() P.styleSlot = "bd"; P:Tab("style") end }
    rows[#rows + 1] = { "Gift boost", inv.boost > 0 and (inv.boost .. " left: your next " .. inv.boost .. " gifts of 5 Marks or more give the receiver +5 Marks. It applies on its own.") or "None left. The Gift boost is in the Shop.", "Shop", function() P:Tab("shop") end }
    rows[#rows + 1] = { "Shop re-rolls", inv.rollsLeft .. " left this week (" .. (M.ROLL_BASE + inv.rollUp) .. " a week, " .. inv.rollUp .. " of " .. M.ROLL_UP_MAX .. " extra bought).", "Shop", function() P:Tab("shop") end }
    rows[#rows + 1] = { "Free bundle crate", #inv.freeBundle > 0 and ("Ready: the 5th " .. table.concat(inv.freeBundle, ", ") .. " is free this week.") or "Open 4 crates of one kind in a Marks week and the 5th is free, once a week.", "Crates", function() P:Tab("crates") end }
    do
        local parts = {}
        for i2, cr2 in ipairs(M.CRATES) do parts[#parts + 1] = cr2.name:gsub(" crate", "") .. " " .. math.min(M:PityNeed(i2), (inv.pityT or {})[i2] or 0) .. "/" .. M:PityNeed(i2) end
        rows[#rows + 1] = { "Pity", table.concat(parts, ",  ") .. ". At the full count the next crate of that kind is Rare or better." }
    end
    rows[#rows + 1] = { "Guild Bank vouchers", #inv.vouchers > 0 and (#inv.vouchers .. " unpaid. Show an officer to be paid from the Guild Bank.") or "None unpaid.", "Vouchers", function() P:Vouchers() end }
    rows[#rows + 1] = { "Season Pass", inv.pass and "Premium is active this month." or "Free track this month. Premium adds bigger rewards and bonus tiers.", "Season Pass", function() P:Tab("pass") end }
    local rw = bw - 60 - lw - 16
    for i, r in ipairs(v.rrows) do
        local x = rows[i]
        if not x then r:Hide() else
            r:Show(); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 14, -52 - (i - 1) * 64); r:SetPoint("TOPRIGHT", -14, -52 - (i - 1) * 64); r:SetHeight(60)
            r.t:SetText(x[1]); r.s:SetWidth(rw - 28 - (x[3] and 140 or 0)); r.s:SetText(x[2])
            if x[3] then r.btn:Show(); setLabel(r.btn, x[3]); r.btn:SetScript("OnClick", x[4]) else r.btn:Hide() end
        end
    end
end

-- The Earn tab: the Lucky Draw, and every way to earn Marks that happens by itself.
local EARN_ROWS = 11
local function fmtLeft(sec)
    local d, h = math.floor(sec / 86400), math.floor((sec % 86400) / 3600)
    if d > 0 then return d .. "d " .. h .. "h" end
    local m = math.floor((sec % 3600) / 60)
    return h .. "h " .. m .. "m"
end
local function buildEarn(f)
    local v = pageFrame(f, "earn")
    v.title = txt(v, 30, HEAD, "LEFT", true); v.title:SetText("Earn Marks")
    v.sub = txt(v, 14, IVORY, "LEFT"); v.sub:SetWordWrap(true)
    v.sub:SetText("The Lucky Draw is yours to spin. Everything on the right is noticed and paid automatically: nothing to press.")
    v.left, v.right = box(v, 0.80), box(v, 0.80)
    v.lt = txt(v.left, 22, HEAD, "LEFT", true); v.lt:SetText("Lucky Draw"); v.lt:SetPoint("TOPLEFT", 20, -14)
    v.lrule = v.left:CreateTexture(nil, "ARTWORK"); v.lrule:SetColorTexture(0.80, 0.60, 0.25, 0.5); v.lrule:SetHeight(1)
    v.lrule:SetPoint("TOPLEFT", 16, -46); v.lrule:SetPoint("TOPRIGHT", -16, -46)
    v.wheel = v.left:CreateTexture(nil, "ARTWORK"); v.wheel:SetTexture(MEDIA .. "mk_spin_wheel_sheet.tga"); v.wheel:SetTexCoord(0, 0.125, 0, 0.125)
    v.ptr = v.left:CreateTexture(nil, "OVERLAY"); v.ptr:SetTexture(MEDIA .. "mk_pointer.tga")
    v.burst = v.left:CreateTexture(nil, "OVERLAY", nil, 2); v.burst:SetTexture(MEDIA .. "mk_burst.tga"); v.burst:SetBlendMode("ADD"); v.burst:Hide()
    v.big = txt(v.left, 44, GOLD, "CENTER", true)
    -- The prize on each wedge (clockwise from the top at rest). The wheel stops with the prize you won under the pointer.
    v.WEDGE = { 50, 300, 100, 1000, 150, 50, 250, 2500, 200, 500 }
    v.ang = 0
    v.lab = {}
    for k = 1, 10 do
        local l = txt(v.left, 16, IVORY, "CENTER", true); l:SetDrawLayer("OVERLAY", 3)
        l:SetText(tostring(v.WEDGE[k])); v.lab[k] = l
    end
    function v.placeLabels()
        local ws = v.wheel:GetWidth() or 0
        if ws < 20 then return end
        local R = ws * 0.355
        local fs = math.max(9, math.floor(ws * 0.058))
        for k = 1, 10 do
            local th = math.rad((k - 1) * 36 + (v.ang or 0))
            local l = v.lab[k]
            l:ClearAllPoints(); l:SetPoint("CENTER", v.wheel, "CENTER", R * math.sin(th), R * math.cos(th))
            local p0, _, f0 = l:GetFont(); if p0 and l.lastFs ~= fs then l.lastFs = fs; pcall(l.SetFont, l, p0, fs, "OUTLINE") end
            local big = v.WEDGE[k] >= 2500
            l:SetTextColor(big and 1 or 0.98, big and 0.85 or 0.95, big and 0.3 or 0.8)
        end
    end
    v.info = txt(v.left, 14, IVORY, "CENTER"); v.info:SetWordWrap(true)
    v.spin = mkBtn(v.left, "Spin", 220, 46, "gold", 18)
    v.xbuy = mkBtn(v.left, "Buy an extra spin", 220, 34, "dark", 14)
    v.xbuy:SetScript("OnClick", function()
        P:Confirm("Buy one extra spin for " .. M.ITEMS.xspin.price .. " Marks?", "Yes, buy it", function() local ok, r = M:BuyItem("xspin"); report(ok, ok and "extra spin bought" or r) end)
    end)
    v.prizes = txt(v.left, 13, SOFT, "CENTER"); v.prizes:SetWordWrap(true)
    v.spin:SetScript("OnClick", function()
        local ok, res = M:Spin()
        if not ok then report(false, res) return end
        local won = res
        P.lastSpin = won
        local final = function() v.rolling = nil; v.big:SetText(tostring(won)); M:Snd("win"); report(true, M._spinTest and ("Test spin: " .. won .. " (nothing was paid)") or ("Lucky Draw: you won " .. won .. " Marks")); P:Paint() end
        local burstT, finished = 0, false
        -- The wheel really turns: fast at first, slowing to a stop, with a tick for every wedge that passes.
        v.rolling = true
        -- stop with the prize you won under the pointer (wedge k is under it when the wheel has turned 360 - 36 (k - 1) degrees)
        local slots = {}
        for k = 1, 10 do if v.WEDGE[k] == won then slots[#slots + 1] = k end end
        local kk = (#slots > 0) and slots[math.random(#slots)] or math.random(10)
        local dur, total, t0, lastW = 3.8, 360 * 5 + ((360 - 36 * (kk - 1)) % 360) + math.random(-11, 11), 0, 0
        v.spin:SetEnabled(false)
        v.left:SetScript("OnUpdate", function(_, el)
            t0 = t0 + (el or 0.02)
            local u = math.min(1, t0 / dur)
            local ang = total * (1 - (1 - u) ^ 3)
            -- a sprite sheet of 64 turns of the wheel (8 x 8 frames, 5.6 degrees apart): works on any client
            local fr = math.floor(ang / 5.625) % 64
            local c, r = fr % 8, math.floor(fr / 8)
            v.wheel:SetTexCoord(c / 8, (c + 1) / 8, r / 8, (r + 1) / 8)
            v.ang = fr * 5.625; v.placeLabels()
            local w = math.floor(ang / 36)
            if w ~= lastW then
                lastW = w; M:Snd("tick")
                local row = M.SPIN_TABLE[math.random(#M.SPIN_TABLE)]
                v.big:SetText(tostring(row[1]))
            end
            if u >= 1 then
                if not finished then finished = true; final() end
                -- the win flash: 8 painted frames around the wheel
                burstT = burstT + (el or 0.02)
                local bf = math.floor(burstT / 0.14)
                if bf >= 8 then v.burst:Hide(); v.left:SetScript("OnUpdate", nil)
                else
                    v.burst:Show(); v.burst:ClearAllPoints(); v.burst:SetPoint("CENTER", v.wheel, "CENTER", 0, 0)
                    local bs = v.wheel:GetWidth() * 1.25; v.burst:SetSize(bs, bs)
                    v.burst:SetTexCoord((bf % 4) / 4, (bf % 4 + 1) / 4, math.floor(bf / 4) / 2, (math.floor(bf / 4) + 1) / 2)
                end
            end
        end)
    end)
    v.rt = txt(v.right, 22, HEAD, "LEFT", true); v.rt:SetText("Ways to earn, automatically"); v.rt:SetPoint("TOPLEFT", 20, -14)
    v.rrule = v.right:CreateTexture(nil, "ARTWORK"); v.rrule:SetColorTexture(0.80, 0.60, 0.25, 0.5); v.rrule:SetHeight(1)
    v.rrule:SetPoint("TOPLEFT", 16, -46); v.rrule:SetPoint("TOPRIGHT", -16, -46)
    v.rows = {}
    for i = 1, EARN_ROWS do
        local r = CreateFrame("Frame", nil, v.right)
        r.t = txt(r, 15, HEAD, "LEFT", true); r.t:SetPoint("TOPLEFT", 6, -2)
        r.e = txt(r, 14, GREEN, "RIGHT"); r.e:SetPoint("TOPRIGHT", -6, -3)
        r.s = txt(r, 12, IVORY, "LEFT"); r.s:SetPoint("TOPLEFT", 6, -22); r.s:SetWordWrap(true); r.s:SetJustifyV("TOP")
        v.rows[i] = r
    end
    return v
end

local function paintEarn(f)
    local v = f.earn
    local bw, bh = pageSize(f)
    place0(v, bw, bh)
    local sm = M:EarnSummary()
    local sp = sm.spin
    v.title:ClearAllPoints(); v.title:SetPoint("TOPLEFT", 36, -22)
    v.sub:ClearAllPoints(); v.sub:SetPoint("TOPLEFT", 38, -62); v.sub:SetWidth(bw - 80)
    local top = 100
    local lw = math.floor((bw - 60) * 0.36)
    v.left:ClearAllPoints(); v.left:SetPoint("TOPLEFT", 30, -top); v.left:SetSize(lw, bh - top - 24)
    v.right:ClearAllPoints(); v.right:SetPoint("TOPLEFT", 30 + lw + 16, -top); v.right:SetSize(bw - 60 - lw - 16, bh - top - 24)
    -- the Lucky Draw
    local ws = math.min(lw - 60, bh - top - 330, 300)
    v.wheel:ClearAllPoints(); v.wheel:SetPoint("TOP", 0, -58); v.wheel:SetSize(ws, ws)
    v.big:ClearAllPoints(); v.big:SetPoint("CENTER", v.wheel, "CENTER", 0, 0); v.big:SetWidth(ws * 0.5)
    v.placeLabels()
    v.ptr:ClearAllPoints(); v.ptr:SetPoint("TOP", v.wheel, "TOP", 0, ws * 0.035); v.ptr:SetSize(ws * 0.17, ws * 0.17)
    if not v.rolling then v.big:SetText(P.lastSpin and tostring(P.lastSpin) or "") end
    v.info:ClearAllPoints(); v.info:SetPoint("TOP", v.wheel, "BOTTOM", 0, -12); v.info:SetWidth(lw - 40)
    local every = M.SPIN_DAYS == 1 and "every day" or ("once every " .. M.SPIN_DAYS .. " days")
    local ex = sp.extra or 0
    v.info:SetText((sp.ready and ("Your spin is ready. Free " .. every .. ".") or ("Next spin in " .. fmtLeft(sp.left) .. ". Free " .. every .. ".")) .. (ex > 0 and ("  Extra spins: " .. ex .. ".") or ""))
    v.spin:ClearAllPoints(); v.spin:SetPoint("TOP", v.info, "BOTTOM", 0, -10)
    local can = sp.ready or ex > 0
    setLabel(v.spin, sp.ready and "Spin" or (ex > 0 and ("Use an extra spin (" .. ex .. ")") or "Come back later")); v.spin:SetStyle(can and "gold" or "dark"); v.spin:SetEnabled(can and not v.rolling)
    v.xbuy:ClearAllPoints(); v.xbuy:SetPoint("TOP", v.spin, "BOTTOM", 0, -6)
    setLabel(v.xbuy, sp.boughtToday and "Extra spin bought today" or ("Extra spin: " .. M.ITEMS.xspin.price .. " Marks"))
    v.xbuy:SetEnabled(not sp.boughtToday and not v.rolling)
    v.prizes:ClearAllPoints(); v.prizes:SetPoint("TOP", v.xbuy, "BOTTOM", 0, -10); v.prizes:SetWidth(lw - 40)
    local names = {}
    for _, row in ipairs(M.SPIN_TABLE) do names[#names + 1] = row[1] >= 2500 and ("|cffffd070" .. row[1] .. " JACKPOT|r") or tostring(row[1]) end
    v.prizes:SetText("Prizes: " .. table.concat(names, ", ") .. " Marks.  Spins so far: " .. sp.n .. "  -  won " .. sp.won .. " Marks.")
    -- the automatic ones
    local by = sm.by
    local rank, gain = M:LadderRank()
    local E2 = M.EARN2   -- the new rates (from M.ODDS2_FROM)
    local late = (GetServerTime and GetServerTime() or time()) < M.ODDS2_FROM and ("  (From " .. date("%d %b", M.ODDS2_FROM) .. ".)") or ""
    local ladder = "Top 3 Notoriety gainers of the month: " .. E2.ladder[1] .. ", " .. E2.ladder[2] .. " and " .. E2.ladder[3] .. " Marks, claimed for you in the last " .. M.EARN.ladderDays .. " days of the month."
    if rank then ladder = ladder .. "  You are #" .. rank .. " (" .. gain .. " Notoriety)." end
    local top3 = M:LadderTop(3)
    if #top3 > 0 then
        local nm = {}
        for i, r in ipairs(top3) do nm[#nm + 1] = i .. ". " .. M:Proper(r.name) .. " " .. r.gain end
        ladder = ladder .. "  Now: " .. table.concat(nm, "   ")
    end
    local rows = {
        { "Daily Marks", M.DAILY_MARKS .. " Marks once a day, for logging in." .. late, by.day },
        { "Streak Keeper", "Play on days in a row: 3 days " .. M.SK_MS2.sk3[2] .. ", 7 days " .. M.SK_MS2.sk7[2] .. ", 14 days " .. M.SK_MS2.sk14[2] .. ", 30 days " .. M.SK_MS2.sk30[2] .. " (bonus on top of the daily Marks)." .. late .. " One missed day is forgiven each week. You are on day " .. sm.streak .. ".", by.sk },
        { "Welcome back", "Away for " .. M.BACK_AWAY_DAYS .. " days or more? " .. M.BACK_MARKS2 .. " Marks when you return." .. late, by.back },
        { "A recruit stayed", E2.rec .. " Marks when someone you invited through the join list is still in the guild " .. M.EARN.recWait .. " days later (up to " .. E2.recWeek .. " a week)." .. late, by.rec },
        { "Mentorship", "Mentors earn " .. M.MENTOR_BONUS .. " Marks for each mentee who graduates (it is in your balance). Mentees earn " .. E2.gradMentee .. " when they graduate." .. late, by.grad },
        { "Craft orders", E2.craft .. " Marks for each Craft Order you finish for a guildmate (up to " .. E2.craftWeek .. " a week)." .. late, by.craft },
        { "Guild Bank gifts", E2.bankPer .. " Marks for every " .. E2.bankGoldPer .. " gold you deposit, up to " .. E2.bankMax .. " a week. Counted from the bank log whenever someone opens the bank." .. late, by.bank },
        { "Cheers", "+" .. E2.cheer .. " Marks for each cheer a guildmate sends you (" .. E2.cheerDay .. " a day)." .. late, by.cheer },
        { "Season ladder", ladder, by.lad },
        { "Dungeon with guildmates", "A free extra Lucky Draw spin (once a day) when you spend " .. M.DUNGEON_MIN .. " minutes in a dungeon with " .. M.DUNGEON_GUILDIES .. " or more guildmates in the group (you count). Today the group has " .. M:GuildiesInGroup() .. ". You can also buy one extra spin a day for " .. M.ITEMS.xspin.price .. " Marks.", by.dgn },
        { "Collection sets", M.EARN.setBonus .. " Marks the first time you finish each Style set, on top of its title.", by.sets },
    }
    local rw = bw - 60 - lw - 16
    local rh = math.floor((bh - top - 24 - 60) / EARN_ROWS)
    for i, r in ipairs(v.rows) do
        local x = rows[i]
        if not x then r:Hide() else
            r:Show(); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 14, -54 - (i - 1) * rh); r:SetPoint("TOPRIGHT", -14, -54 - (i - 1) * rh); r:SetHeight(rh - 4)
            r.t:SetText(x[1]); r.s:SetWidth(rw - 40); r.s:SetText(x[2])
            r.e:SetText(x[3] and x[3] > 0 and ("+" .. x[3] .. " earned") or "")
        end
    end
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
----------------------------------------------------------------------
-- ADMIN: the Guildmaster's and officers' tools in one place (the tab only shows for them)
----------------------------------------------------------------------
local function staffRole() local gm = M:IsGM(); return gm, gm or GuildOS:IsOfficer() end

-- Choose the crates, add a note, confirm, send. to = nil sends to everyone.
function P:SendCrateFlow(to, at)
    local opts = { { "all", "One of every kind (5 crates)" } }
    for i, cr in ipairs(M.CRATES) do opts[#opts + 1] = { tostring(i), "1 " .. cr.name } end
    P:Choose((to and ("Crates for " .. to) or "Crates for everyone") .. (at and (" on " .. date("%d %b", at)) or ""), opts, function(pick)
        local tiers = (pick == "all") and { 1, 2, 3, 4, 5 } or { tonumber(pick) }
        P:Ask("A note", "Shown with the crates. Optional.", "Note", M.NOTE_MAX, function(note)
            local target = to and to or "everyone"
            local function go()
                local ok, a, n = M:SendCrates(to, tiers, note ~= "" and note or nil, at)
                report(ok, ok and (tostring(n) .. " crate" .. (n == 1 and "" or "s") .. (at and " scheduled for " or " to ") .. (at and (date("%d %b %H:%M", at) .. " for ") or "") .. tostring(a)) or a)
            end
            P:Confirm((at and "Schedule " or "Send ") .. #tiers .. " crate" .. (#tiers == 1 and "" or "s") .. " to " .. target .. "?", "Yes, " .. (at and "schedule" or "send") .. " them to " .. target, function()
                -- a drop to the whole guild of a full set (or a scheduled one) asks once more
                if not to and (#tiers >= 5 or at) then
                    P:Ask("Type SEND to confirm", "This puts " .. #tiers .. " crate" .. (#tiers == 1 and "" or "s") .. " in every member's Inventory" .. (at and (" on " .. date("%d %b %H:%M", at)) or "") .. ".", "SEND", 4, function(v)
                        if (v or ""):upper() == "SEND" then go() else say("Cancelled: nothing was sent.", true) end
                    end)
                else go() end
            end)
        end)
    end)
end

local ADMIN_ROWS = {
    { id = "drop", gm = true, style = "gold", label = "Crates for everyone", desc = "Free crates for every member. They wait in Inventory and nothing comes off your Marks." },
    { id = "sched", gm = true, style = "gold", label = "Schedule crates", desc = "Crates for everyone that arrive on a date you pick, so they go out while you are away." },
    { id = "pending", gm = true, style = "dark", label = "Scheduled drops", desc = "What is scheduled, and cancel one." },
    { id = "dropone", gm = true, style = "gold", label = "Crates for one member", desc = "The same, for one guildmate: a prize, a thank-you, a make-good." },
    { id = "grant", style = "gold", label = "Grant Marks", desc = "1 to 500 Marks to a member, with a reason they see. For a contest or a welcome." },
    { id = "void", style = "red", label = "Void an entry", desc = "Undo and refund one ledger entry (the # column in History)." },
    { id = "sales", style = "gold", label = "Sales report", desc = "What people buy: top items, crates against their odds, Marks per week, items nobody buys. For balancing." },
    { id = "circ", style = "gold", label = "Marks in circulation", desc = "How many Marks are held, who holds the most, and how fast they are spent." },
    { id = "alerts", style = "dark", label = "Alerts", desc = "Vouchers waiting too long, items nobody buys, someone opening a lot of crates." },
    { id = "vouch", style = "dark", label = "Unpaid vouchers", desc = "Gold vouchers waiting for the Guild Bank. Pay one, then mark it paid." },
    { id = "look", style = "dark", label = "Look up a ledger", desc = "Open any member's History." },
    { id = "fund", gm = true, style = "dark", label = "Test fund", desc = "Marks on this computer only, to try the Shop. Never synced." },
}

local function adminAct(id)
    if id == "drop" then P:SendCrateFlow(nil)
    elseif id == "sched" then
        P:Ask("Schedule crates", "Date as YYYY-MM-DD, optionally with a time (YYYY-MM-DD 18:00). Your computer's time; noon if you give none. Up to 60 days ahead.", "Date", 16, function(txt)
            local y, mo, d, h, mi = (txt or ""):match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)%s*(%d*):?(%d*)$")
            if not y then say("Use YYYY-MM-DD, like 2026-12-24 or 2026-12-24 18:00.", true) return end
            local at = time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h) or 12, min = tonumber(mi) or 0, sec = 0 })
            if not at then say("That date did not work.", true) return end
            P:SendCrateFlow(nil, at)
        end)
    elseif id == "pending" then
        local list, opts = M:PendingDrops(), {}
        if #list == 0 then say("Nothing is scheduled.") return end
        for i2 = 1, math.min(#list, 10) do
            local d = list[i2]
            opts[#opts + 1] = { tostring(d.id), date("%d %b %H:%M", d.at) .. "  " .. #tostring(d.arg or "") .. " crate" .. (#tostring(d.arg or "") == 1 and "" or "s") .. " to " .. (d.to == "*" and "everyone" or tostring(d.to)) }
        end
        P:Choose("Scheduled drops", opts, function(pick)
            P:Confirm("Cancel this drop?", "Yes, cancel it", function() local ok, r = M:CancelDrop(tonumber(pick)); report(ok, ok and "drop cancelled" or r) end)
        end)
    elseif id == "alerts" then
        local L = M:Alerts()
        P:Info("Alerts", #L > 0 and table.concat(L, "\n\n") or "Nothing to look at.")
    elseif id == "dropone" then
        P:Ask("Crates for...", "Type the member's name.", "Name", 24, function(n)
            local m = M:Member(n)
            if not m then say("Not on the guild roster.", true) return end
            P:SendCrateFlow(m.name)
        end)
    elseif id == "grant" then
        P:Ask("Grant Marks to...", "Type the member's name. For things OutlawOS can't see: welcoming a recruit, a contest.", "Name", 24, function(n)
            P:Ask("How many?", "1 to 500.", "Marks", 3, function(amt)
                P:Ask("Reason", "Shown to the member.", "Reason", 40, function(why) local ok, r = M:Grant(n, tonumber(amt), why); report(ok, ok and ("granted to " .. r) or r) end)
            end)
        end)
    elseif id == "void" then
        P:Ask("Void an entry for...", "Type the member's name, then the entry number.", "Name", 24, function(n)
            P:Ask("Entry number", "The # column in " .. tostring(n) .. "'s History. It is undone and refunded.", "Number", 6, function(num) local ok, r = M:Void(n, num); report(ok, ok and ("voided for " .. r) or r) end)
        end)
    elseif id == "sales" then
        P:Choose("Sales report", { { "7", "Last 7 days" }, { "30", "Last 30 days" }, { "90", "Last 90 days" }, { "all", "All time" } }, function(pick)
            local days = tonumber(pick)
            local L = M:SalesLines(days)
            pcall(M.SnapshotStats, M, true, days)
            P:Info("Sales report", table.concat(L, "\n") .. "\n\n|cff9fb0c8A plain-text copy is saved in your saved data (OutlawOS.lua, marksReport) the next time the game saves.|r", nil, nil, 820, 760)
        end)
    elseif id == "circ" then P:Report("circ")
    elseif id == "vouch" then P:Vouchers()
    elseif id == "look" then
        P:Ask("Look up...", "Type the member's name.", "Name", 24, function(n) P.viewName = (n ~= "" and n) or nil; P:Tab("history") end)
    elseif id == "fund" then
        P:Ask("Test fund", "Marks to add on this computer only, or off. Now: " .. (tonumber(GuildOS.db.marksTestFund) or 0) .. ".", "Marks", 7, function(v)
            v = (v or ""):lower()
            if v == "off" then GuildOS.db.marksTestFund = 0
            elseif tonumber(v) then GuildOS.db.marksTestFund = math.max(0, math.min(1000000, math.floor(tonumber(v)))) end
            report(true, "test fund " .. (tonumber(GuildOS.db.marksTestFund) or 0))
        end)
    end
end

local function buildAdmin(f)
    local g = CreateFrame("Frame", nil, f)
    g.b = panel(g, "card")
    local b = g.b
    b.title = txt(b, 24, HEAD, "LEFT", true); b.title:SetPoint("TOPLEFT", 28, -22); b.title:SetText("Admin")
    b.sub = txt(b, 14, SOFT, "RIGHT"); b.sub:SetPoint("TOPRIGHT", -28, -28)
    b.rows = {}
    for i, r in ipairs(ADMIN_ROWS) do
        local row = {}
        row.btn = mkBtn(b, r.label, 250, 38, r.style, 16)
        row.btn:SetScript("OnClick", function() adminAct(r.id) end)
        row.desc = txt(b, 14, IVORY, "LEFT"); row.desc:SetWordWrap(true); row.desc:SetText(r.desc)
        b.rows[i] = row
    end
    b.rtitle = txt(b, 18, HEAD, "LEFT", true); b.rtitle:SetText("Crates you sent")
    b.recent = {}
    for i = 1, 5 do b.recent[i] = txt(b, 14, SOFT, "LEFT") end
    b.none = txt(b, 14, SOFT, "LEFT"); b.none:SetText("None yet.")
    g:Hide()
    return g
end

local function paintAdmin(f)
    local g = f.admin
    local W, H = f:GetWidth() or 1000, f:GetHeight() or 700
    local bw, bh = W - 36, H - BODY - 16
    g:ClearAllPoints(); g:SetPoint("TOPLEFT", 18, -BODY); g:SetSize(bw, bh)
    local b = g.b
    b:ClearAllPoints(); b:SetAllPoints(g)
    local gm, staff = staffRole()
    b.sub:SetText(gm and "Guildmaster" or (staff and "Officer" or ""))
    local nshow = 0
    for _, r in ipairs(ADMIN_ROWS) do if not (r.gm and not gm or not staff) then nshow = nshow + 1 end end
    -- two columns when one would run off the bottom of a short window
    local twoCol = (70 + nshow * 46 + 100) > bh
    local perCol = twoCol and math.ceil(nshow / 2) or nshow
    local colW = twoCol and math.floor((bw - 56) / 2) or (bw - 56)
    local y, cnt = 70, 0
    for i, r in ipairs(ADMIN_ROWS) do
        local row = b.rows[i]
        if r.gm and not gm or not staff then row.btn:Hide(); row.desc:Hide() else
            local col, rowN = math.floor(cnt / perCol), cnt % perCol
            local x, yy = 28 + col * (colW + 0), 70 + rowN * 46
            row.btn:ClearAllPoints(); row.btn:SetPoint("TOPLEFT", x, -yy)
            row.desc:ClearAllPoints(); row.desc:SetPoint("TOPLEFT", x + 268, -yy - 2); row.desc:SetWidth(math.max(160, colW - 268 - 16))
            row.btn:Show(); row.desc:Show()
            if r.id == "alerts" then
                local n = 0
                for _, l in ipairs(M:Alerts()) do if not l:find("scheduled;") then n = n + 1 end end
                setLabel(row.btn, n > 0 and ("Alerts " .. n) or "Alerts")
            elseif r.id == "pending" then
                local n = #M:PendingDrops()
                setLabel(row.btn, n > 0 and ("Scheduled drops " .. n) or "Scheduled drops")
            end
            if r.id == "vouch" then
                local n = 0
                for _, vo in ipairs(M:Vouchers(false)) do if not vo.paid then n = n + 1 end end
                setLabel(row.btn, "Unpaid vouchers " .. n)
            end
            cnt = cnt + 1
        end
    end
    y = 70 + perCol * 46
    b.rtitle:ClearAllPoints(); b.rtitle:SetPoint("TOPLEFT", 28, -(y + 14))
    local list = {}
    if gm then
        for _, a in pairs(M:Calc().fam) do
            for _, e in ipairs(a.history or {}) do if e.k == "cdrop" then list[#list + 1] = e end end
        end
        table.sort(list, function(x, y2) return x.at > y2.at end)
    end
    b.rtitle:SetShown(gm)
    b.none:ClearAllPoints(); b.none:SetPoint("TOPLEFT", 28, -(y + 44)); b.none:SetShown(gm and #list == 0)
    for i, t in ipairs(b.recent) do
        local e = list[i]
        if e then
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", 28, -(y + 44 + (i - 1) * 22))
            local n = #tostring(e.arg or "")
            t:SetText(date("%d %b", e.at) .. "   " .. n .. " crate" .. (n == 1 and "" or "s") .. " to " .. (e.to == "*" and "everyone" or tostring(e.to)) .. (e.note and ("   -   " .. e.note) or ""))
            t:Show()
        else t:Hide() end
    end
end

local ORDER = { "shop", "crates", "earn", "inv", "pass", "rivals", "gifts", "profile", "style", "guild", "history", "admin" }
local TABNAME = { shop = "Shop", crates = "Crates", earn = "Earn", inv = "Inventory", pass = "Season Pass", rivals = "Rivalries", gifts = "Gifts", profile = "Profile", style = "Style", guild = "Guild", history = "History", admin = "Admin" }

-- Lanterns, the candle and the fireplace flicker: a soft warm glow laid over each flame in the painted pages,
-- brightening and dimming a little out of step with one another. Positions are fractions of the picture.
local FLAMES = {
    pass   = { { 0.118, 0.14, 84, 1 }, { 0.335, 0.14, 84, 1 }, { 0.670, 0.14, 84, 1 }, { 0.810, 0.255, 54, 0.9 }, { 0.940, 0.30, 190, 0.9 } },
    crates = { { 0.127, 0.245, 96, 1 }, { 0.466, 0.175, 72, 1 }, { 0.835, 0.150, 80, 1 } },
    rivals = { { 0.158, 0.145, 84, 1 }, { 0.842, 0.145, 84, 1 } },
    inv    = { { 0.095, 0.19, 84, 1 }, { 0.896, 0.186, 84, 1 }, { 0.448, 0.287, 60, 0.9 }, { 0.743, 0.28, 44, 0.9 } },
}
local function addFlames(f)
    f.flames = {}
    for page, list in pairs(FLAMES) do
        local pv = f[page]
        for _, fl in ipairs(list) do
            local g = pv:CreateTexture(nil, "ARTWORK", nil, 1)
            g:SetTexture(MEDIA .. "mt_slot_glow.tga"); g:SetBlendMode("ADD"); g:SetVertexColor(1, 0.66, 0.25); g:SetAlpha(0)
            f.flames[#f.flames + 1] = { g = g, page = pv, fx = fl[1], fy = fl[2], sz = fl[3], k = fl[4], ph = math.random() * 6.28 }
        end
    end
    local g = f:CreateTexture(nil, "ARTWORK", nil, 5)   -- the lantern in the corner of the window
    g:SetTexture(MEDIA .. "mt_slot_glow.tga"); g:SetBlendMode("ADD"); g:SetVertexColor(1, 0.66, 0.25); g:SetAlpha(0)
    f.flames[#f.flames + 1] = { g = g, corner = true, sz = 90, k = 0.9, ph = math.random() * 6.28 }
    f:SetScript("OnUpdate", function(self, el)
        self._fl = (self._fl or 0) + (el or 0)
        if self._fl < 0.05 then return end
        self._fl = 0
        local t = (GetTime and GetTime()) or 0
        for _, fl in ipairs(self.flames) do
            local on, w, h = true, 0, 0
            if fl.corner then on = self.lantern and self.lantern:IsShown() else
                on = fl.page:IsVisible(); w, h = fl.page:GetWidth() or 0, fl.page:GetHeight() or 0
            end
            if on then
                local a = 0.46 * fl.k * (0.62 + 0.22 * math.sin(t * 9 + fl.ph) + 0.16 * math.sin(t * 23.7 + fl.ph * 2.1)) + (math.random() - 0.5) * 0.07
                local sz = fl.sz * (fl.corner and 1 or (w > 0 and w / 1672 or 1)) * (0.94 + 0.06 * math.sin(t * 7 + fl.ph))
                fl.g:ClearAllPoints()
                if fl.corner then fl.g:SetPoint("CENTER", self.lantern, "CENTER", 0, -10) else fl.g:SetPoint("CENTER", fl.page, "TOPLEFT", fl.fx * w, -fl.fy * h) end
                fl.g:SetSize(sz, sz); fl.g:SetAlpha(math.max(0, math.min(1, a))); fl.g:Show()
            else fl.g:Hide() end
        end
    end)
end

local function build(parent)
    if P.frame then return P.frame end
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f.coin = artTex(f, "mk_coin", 84, 84, "ARTWORK"); f.coin:SetPoint("TOPLEFT", 18, -8)
    f.title = txt(f, 40, HEAD, "LEFT", true); f.title:SetPoint("TOPLEFT", 112, -18); f.title:SetText("MARKS")
    f.bal = txt(f, 26, IVORY, "LEFT", true); f.bal:SetPoint("TOPLEFT", 318, -20)
    f.sub = txt(f, 14, SOFT, "LEFT"); f.sub:SetPoint("TOPLEFT", 320, -54)
    do   -- hover explanations (2.04.00): what the balance is made of, and what Shards are
        local function tip(frame, lines)
            frame:EnableMouse(true)
            frame:SetScript("OnEnter", function()
                if not GameTooltip then return end
                GameTooltip:SetOwner(frame, "ANCHOR_BOTTOM"); GameTooltip:ClearLines()
                for i, l in ipairs(lines()) do GameTooltip:AddLine(l, 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
        f.balTip = CreateFrame("Frame", nil, f); f.balTip:SetSize(300, 34); f.balTip:SetPoint("TOPLEFT", 316, -18)
        tip(f.balTip, function()
            return { "Your Marks balance",
                "Notoriety you earn, plus mentoring, claims and gifts, minus what you have spent in the Shop.",
                "Your rank follows what you have earned, so spending never lowers it.",
                "Pity: after a run of crates with no Rare or better, the next one is guaranteed to be one. The bar on each crate shows how close you are.",
                "Shards: a duplicate prize turns into Shards. Spend them in the Shard shop." }
        end)
        f.subTip = CreateFrame("Frame", nil, f); f.subTip:SetSize(790, 20); f.subTip:SetPoint("TOPLEFT", 316, -52)
        tip(f.subTip, function()
            return { "How your balance adds up",
                "Notoriety: Marks from your guild activity.",
                "Extras: mentoring, claims, grants and bonuses.",
                "Gifts: Marks other members sent you.",
                "Spent: what you have bought. Your rank never drops when you spend." }
        end)
    end
    f.plaque = artTex(f, "mk_plaque", nil, nil, "BACKGROUND"); f.plaque:SetPoint("TOPLEFT", 282, -4); f.plaque:SetSize(880, 92)
    f.garland = artTex(f, "mk_garland", 118, 148, "OVERLAY"); f.garland:SetPoint("TOPRIGHT", 4, 6)
    f.lantern = artTex(f, "mk_lantern", 48, 104, "ARTWORK"); f.lantern:SetPoint("TOPRIGHT", -150, -6)
    f.msg = txt(f, 15, GREEN, "RIGHT"); f.msg:SetPoint("TOPRIGHT", -214, -30); f.msg:SetWidth(520)
    f.reports = mkBtn(f, "Reports", 100, 28, "dark", 14); f.reports:SetPoint("TOPRIGHT", -330, -58)
    f.reports:SetScript("OnClick", function()
        local opts = {}
        for _, r in ipairs(M.REPORTS or {}) do opts[#opts + 1] = { r.id, r.label } end
        P:Choose("Reports", opts, function(pick) P:Report(pick) end)
    end)
    f.tabs = {}
    for i, id in ipairs(ORDER) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(116, 34); b:SetPoint("TOPLEFT", 18 + (i - 1) * 121, -88)
        b.art = nine(b, "taboff", 12, "BACKGROUND")
        b.label = txt(b, 16, IVORY, "CENTER", true); b.label:SetPoint("CENTER", 0, 1); b.label:SetText(TABNAME[id])
        b:SetScript("OnClick", function() P:Tab(id) end)
        f.tabs[id] = b
    end
    f.shopv = buildShop(f)
    f.crates = buildCrates(f)
    f.pass = buildPass(f)
    f.inv = buildInventory(f)
    f.earn = buildEarn(f)
    f.rivals = buildRivals(f)
    f.gifts = buildGifts(f, UI)
    f.prof = buildProfile(f)
    f.style = buildStyle(f, UI)
    f.guild = buildGuild(f)
    f.hist = buildHistory(f, UI)
    f.admin = buildAdmin(f)
    pcall(addFlames, f)
    f:SetScript("OnShow", function() P.msgText = nil; pcall(M.AutoClaims, M); M:Dirty(); P:Paint() end)
    f:SetScript("OnSizeChanged", function() if P.frame and P.frame:IsVisible() then P:Paint() end end)
    P.frame = f
    M.onChange = function() if f:IsVisible() then P:Paint() end end
    return f
end

function P:Tab(id)
    self.page = id
    self.msgText = nil
    if id ~= "history" then self.viewName = nil end
    self:Paint()
end

function P:Paint()
    local f = self.frame
    if not f then return end
    if self.page == "perks" then self.page = "crates" end
    local _, isStaff = staffRole()
    if self.page == "admin" and not isStaff then self.page = "shop" end
    local pg = self.page or "shop"
    local me = M.me()
    do   -- the tab row: Admin only for officers and the Guildmaster, and the buttons shrink to fit the window
        local shown = {}
        for _, id in ipairs(ORDER) do if id ~= "admin" or isStaff then shown[#shown + 1] = id end end
        local room = (f:GetWidth() or 1200) - 36
        local w = math.max(80, math.min(116, math.floor(room / #shown) - 5))
        for id, t in pairs(f.tabs) do t:Hide() end
        for i, id in ipairs(shown) do
            local t = f.tabs[id]
            t:ClearAllPoints(); t:SetSize(w, 34); t:SetPoint("TOPLEFT", 18 + (i - 1) * (w + 5), -88); t:Show()
        end
    end
    local b = M:Breakdown(me)
    f.bal:SetText("Balance: |cffffd070" .. fmt(b.balance) .. "|r Marks")
    do   -- keep the balance line inside the plaque, whatever the numbers
        local parts = { fmt(b.notoriety), fmt(b.mentor + b.claims + b.granted + b.bonus + (b.test or 0)), fmt(b.gifts), fmt(b.spent) }
        local tries = {
            string.format("Notoriety %s  +  extras %s  +  gifts %s  -  spent %s.   Your rank never drops when you spend.", unpack(parts)),
            string.format("Notoriety %s  +  extras %s  +  gifts %s  -  spent %s.", unpack(parts)),
            string.format("Notoriety %s + extras %s + gifts %s - spent %s", unpack(parts)),
            string.format("%s + %s + %s - %s", unpack(parts)),
        }
        f.sub:SetWidth(790); f.sub:SetWordWrap(false)
        for i, tx in ipairs(tries) do
            f.sub:SetText(tx)
            if i == #tries or not f.sub.GetStringWidth or f.sub:GetStringWidth() <= 790 then break end
        end
        f.bal:SetWidth(800); f.bal:SetWordWrap(false)
    end
    local waiting = #M:CrateInbox()
    for id, t in pairs(f.tabs) do
        local on = id == pg
        if id == "inv" then t.label:SetText(TABNAME.inv .. (waiting > 0 and ("  (" .. waiting .. ")") or "")) end
        t.art:Skin(on and "tabon" or "taboff")
        local c = on and INK or IVORY
        t.label:SetTextColor(c[1], c[2], c[3]); t.label:SetShadowOffset(on and 0 or 1, on and 0 or -1)
    end
    f.shopv:SetShown(pg == "shop"); f.crates:SetShown(pg == "crates"); f.pass:SetShown(pg == "pass"); f.inv:SetShown(pg == "inv"); f.earn:SetShown(pg == "earn"); f.rivals:SetShown(pg == "rivals"); f.gifts:SetShown(pg == "gifts"); f.prof:SetShown(pg == "profile"); f.style:SetShown(pg == "style")
    f.guild:SetShown(pg == "guild"); f.hist:SetShown(pg == "history") f.admin:SetShown(pg == "admin")
    if pg == "shop" then paintShop(f)
    elseif pg == "crates" then paintCrates(f)
    elseif pg == "pass" then paintPass(f)
    elseif pg == "inv" then paintInventory(f)
    elseif pg == "earn" then paintEarn(f)
    elseif pg == "rivals" then paintRivals(f)
    elseif pg == "gifts" then paintGifts(f)
    elseif pg == "profile" then paintProfile(f)
    elseif pg == "style" then paintStyle(f)
    elseif pg == "guild" then paintGuild(f)
    elseif pg == "admin" then paintAdmin(f)
    else paintHistory(f) end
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
-- My Toon > Customize Profile: the Style tab, but only the things you own, ready to wear or take off.
function P:OpenCustomize()
    self.custom = true; self.styleFlt = "own"; self.stylePage = 1; self.styleQ = nil
    self:Open("style")
end
function P:Toggle() self:Open() end
