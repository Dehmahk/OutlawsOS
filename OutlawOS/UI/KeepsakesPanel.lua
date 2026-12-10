----------------------------------------------------------------------
-- OutlawOS - Event Collection view (My Toon > Event Collection), from the Event Collection mockup (Dec 2026).
-- Title row with the count, filter row, the shelves of keepsakes, then Showcase, Chat Preview and Next to Earn.
-- The records are in Modules/Keepsakes.lua; this file only draws.
----------------------------------------------------------------------
local K = GuildOS.Keepsakes
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local IVORY, GOLD, SOFT, CREAM, HEAD = { 0.93, 0.90, 0.83 }, { 0.98, 0.80, 0.42 }, { 0.66, 0.63, 0.57 }, { 0.98, 0.94, 0.85 }, { 0.98, 0.86, 0.58 }

local function Art() return GuildOS.Art end
local function T(p, size, col, kind, justify)
    local f = p:CreateFontString(nil, "OVERLAY")
    local A = Art()
    if A and A.SetSerif and kind then A.SetSerif(f, size, "", kind)
    elseif A and A.RefFont then A.RefFont(f, size) else GuildOS:ApplyFont(f, size) end
    col = col or IVORY
    f:SetTextColor(col[1], col[2], col[3]); f:SetJustifyH(justify or "LEFT"); f:SetWordWrap(false)
    f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.95)
    return f
end
local function btn(p, w, h, gold, label, size)
    local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
    b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetAllPoints()
    local A = Art()
    if A and A.Tex then b.face:SetTexture(A.Tex(gold and "ld_btn_gold" or "ld_btn_dark")) else b.face:SetColorTexture(0.1, 0.08, 0.05, 0.9) end
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
    b.label = T(b, size or 15, CREAM, "serif", "CENTER"); b.label:SetPoint("CENTER", 0, 1); b.label:SetText(label or "")
    function b:SetGold(on) if A and A.Tex then self.face:SetTexture(A.Tex(on and "ld_btn_gold" or "ld_btn_dark")) end end
    return b
end
local function ornate(p, c)
    local A = Art()
    if A and A.Ornate then local ok, f = pcall(A.Ornate, p, c or 22); if ok and f then return f end end
    local f = CreateFrame("Frame", nil, p, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.04, 0.06, 0.11, 0.9); f:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
    return f
end
local function goldBar(p, h)
    local b = CreateFrame("Frame", nil, p); b:SetHeight(h)
    if GuildOS.MentorSkin3 then GuildOS.MentorSkin3(b, "mp_bar", h, "BACKGROUND", 1)
    else local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.05, 0.05, 0.9) end
    b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetTexture(MEDIA .. "mp_fill"); b.fill:SetPoint("TOPLEFT", 4, -4); b.fill:SetHeight(h - 8)
    function b:Set(frac) self.fill:SetWidth(math.max(1, ((self:GetWidth() or 100) - 8) * math.max(0, math.min(1, frac)))); self.fill:SetShown(frac > 0) end
    return b
end

-- The view: built once, painted on show and whenever the data changes.
-- `who`: whose collection (nil = mine). Someone else's is read-only: no pinning, and their Showcase is the one
-- their client sent.
function K:BuildView(parent, who)
    local V = { cat = "all", sort = "new", locked = true, who = who }
    local function mine() return not V.who or V.who:lower() == (K.me() or ""):lower() end
    local function pinsOf()
        if mine() then return K:Pins() end
        local out = {}
        for _, it in ipairs(K:ShowcaseOf(V.who)) do out[#out + 1] = it.id end
        return out
    end
    local root = CreateFrame("Frame", nil, parent)
    V.root = root

    ------------------------------------------------ title card
    local top = ornate(root, 24); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(122)
    local chest = top:CreateTexture(nil, "ARTWORK"); chest:SetTexture(MEDIA .. "ks_chest"); chest:SetSize(70, 70); chest:SetPoint("TOPLEFT", 18, -8)
    local title = T(top, 34, HEAD, "serifBold"); title:SetPoint("TOPLEFT", 100, -12); title:SetText("Event Collection")
    V.title = title
    local sub = T(top, 15, GOLD, "italic"); sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 2, -4)
    sub:SetText("Keepsakes earned from guild events. Shift-click one to show it off in chat; right-click to pin it.")
    local countT = T(top, 22, HEAD, "serifBold", "RIGHT"); countT:SetPoint("TOPRIGHT", -24, -14)
    local cbar = goldBar(top, 18); cbar:SetPoint("TOPRIGHT", -24, -48); cbar:SetWidth(280)
    -- filter row inside the title card
    V.catBtns = {}
    local fx = 16
    for _, c in ipairs(K.CATS) do
        local b = btn(top, 140, 30, false, c[2], 15); b:SetPoint("BOTTOMLEFT", fx, 8)
        b:SetScript("OnClick", function() V.cat = c[1]; V.paint() end)
        V.catBtns[c[1]] = b; fx = fx + 146
    end
    local SORTS = { { "new", "Newest" }, { "name", "A to Z" }, { "rarity", "Rarity" } }
    local sortB = btn(top, 150, 30, false, "", 15); sortB:SetPoint("BOTTOMLEFT", fx + 30, 8)
    sortB:SetScript("OnClick", function()
        for i, s in ipairs(SORTS) do if s[1] == V.sort then V.sort = SORTS[i % #SORTS + 1][1] break end end
        V.paint()
    end)
    local lockB = CreateFrame("Button", nil, top); lockB:SetSize(150, 30); lockB:SetPoint("LEFT", sortB, "RIGHT", 16, 0)
    local box = lockB:CreateTexture(nil, "ARTWORK"); box:SetSize(18, 18); box:SetPoint("LEFT", 0, 0)
    local lockT = T(lockB, 15, CREAM, "serif"); lockT:SetPoint("LEFT", box, "RIGHT", 8, 0); lockT:SetText("Show locked")
    lockB:SetScript("OnClick", function() V.locked = not V.locked; V.paint() end)
    local backB = btn(top, 170, 30, false, who and "Close" or "Back to My Toon", 15); backB:SetPoint("BOTTOMRIGHT", -16, 8)
    backB:SetScript("OnClick", function() if V.onBack then V.onBack() end end)
    local awardB = btn(top, 170, 30, true, "Award keepsake", 15); awardB:SetPoint("RIGHT", backB, "LEFT", -8, 0)
    awardB:SetScript("OnClick", function() K:OpenAward() end)

    ------------------------------------------------ shelves
    local shelf = ornate(root, 24)
    shelf:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8); shelf:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -8)
    local scroll = CreateFrame("ScrollFrame", nil, shelf)
    scroll:SetPoint("TOPLEFT", 14, -14); scroll:SetPoint("BOTTOMRIGHT", -14, 14)
    local content = CreateFrame("Frame", nil, scroll); content:SetSize(10, 10); scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - d * 60)))
    end)

    ------------------------------------------------ bottom row
    local show = ornate(root, 22); local prev = ornate(root, 22); local next2 = ornate(root, 22)
    for _, f in ipairs({ show, prev, next2 }) do f:SetHeight(172) end
    show:SetPoint("BOTTOMLEFT", 0, 0)
    prev:SetPoint("LEFT", show, "RIGHT", 10, 0)
    next2:SetPoint("LEFT", prev, "RIGHT", 10, 0); next2:SetPoint("BOTTOMRIGHT", 0, 0)
    shelf:SetPoint("BOTTOM", show, "TOP", 0, 8)
    local function cardTitle(f, text, icon)
        local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(icon); ic:SetSize(24, 24); ic:SetPoint("TOPLEFT", 16, -12)
        local t = T(f, 22, HEAD, "serifBold"); t:SetPoint("LEFT", ic, "RIGHT", 8, 0); t:SetText(text)
        local ln = f:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.5); ln:SetHeight(1)
        ln:SetPoint("TOPLEFT", 14, -42); ln:SetPoint("TOPRIGHT", -14, -42)
    end
    cardTitle(show, "Showcase", MEDIA .. "ks_chest")
    cardTitle(prev, "Chat Preview", "Interface\\Icons\\INV_Letter_15")
    V.pegs = {}
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, show); b:SetSize(104, 108); b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.base = b:CreateTexture(nil, "BACKGROUND"); b.base:SetAllPoints(); b.base:SetTexture(MEDIA .. "ks_pedestal")
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(62, 62); b.icon:SetPoint("CENTER", 0, 8)
        b.hint = T(b, 13, CREAM, "serif", "CENTER"); b.hint:SetPoint("BOTTOM", 0, 2)
        V.pegs[i] = b
    end
    local prevText = T(prev, 15, IVORY, "serif"); prevText:SetPoint("TOPLEFT", 18, -58); prevText:SetPoint("RIGHT", -18, 0)
    prevText:SetWordWrap(true); prevText:SetJustifyV("TOP")
    local prevHint = T(prev, 12, SOFT, "italic"); prevHint:SetPoint("BOTTOMLEFT", 18, 14); prevHint:SetPoint("RIGHT", -18, 0); prevHint:SetWordWrap(true)
    prevHint:SetText("Anyone with OutlawOS sees a coloured link they can click. Without it, the text still reads fine.")
    local parch = next2:CreateTexture(nil, "BACKGROUND", nil, 2); parch:SetTexture(MEDIA .. "parchment_aged"); parch:SetPoint("TOPLEFT", 8, -8); parch:SetPoint("BOTTOMRIGHT", -8, 8); parch:SetAlpha(0.9)
    local caseT = next2:CreateTexture(nil, "ARTWORK"); caseT:SetTexture(MEDIA .. "ks_case"); caseT:SetSize(150, 150); caseT:SetPoint("LEFT", 14, 0)
    local nextTitle = T(next2, 22, { 0.20, 0.12, 0.05 }, "serifBold", "CENTER"); nextTitle:SetWordWrap(true)
    nextTitle:SetPoint("TOPLEFT", caseT, "TOPRIGHT", 8, -16); nextTitle:SetPoint("RIGHT", -20, 0)
    local nextBody = T(next2, 15, { 0.28, 0.18, 0.08 }, "italic", "CENTER"); nextBody:SetWordWrap(true)
    nextBody:SetPoint("TOPLEFT", nextTitle, "BOTTOMLEFT", 0, -8); nextBody:SetPoint("RIGHT", -20, 0)
    local nextIcon = next2:CreateTexture(nil, "OVERLAY"); nextIcon:SetSize(60, 60); nextIcon:SetPoint("CENTER", caseT, "CENTER", 0, 6)

    ------------------------------------------------ tiles
    V.tiles = {}
    local function tile(i)
        local b = V.tiles[i]
        if b then return b end
        b = CreateFrame("Button", nil, content); b:SetSize(180, 168); b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.glow = b:CreateTexture(nil, "BACKGROUND", nil, 2); b.glow:SetTexture(MEDIA .. "ks_glow"); b.glow:SetSize(120, 120); b.glow:SetPoint("TOP", 0, 6)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(78, 78); b.icon:SetPoint("TOP", 0, -14)
        b.frame = b:CreateTexture(nil, "OVERLAY"); b.frame:SetTexture(MEDIA .. "ks_frame"); b.frame:SetSize(88, 88); b.frame:SetPoint("CENTER", b.icon, "CENTER")
        b.pin = b:CreateTexture(nil, "OVERLAY", nil, 2); b.pin:SetTexture("Interface\\COMMON\\FavoritesIcon"); b.pin:SetSize(26, 26); b.pin:SetPoint("TOPRIGHT", b.frame, "TOPRIGHT", 8, 8)
        b.name = T(b, 16, CREAM, "serifBold", "CENTER"); b.name:SetPoint("TOP", b.icon, "BOTTOM", 0, -8); b.name:SetWidth(172); b.name:SetWordWrap(true)
        b.sub = T(b, 12, SOFT, "italic", "CENTER"); b.sub:SetPoint("TOP", b.name, "BOTTOM", 0, -3); b.sub:SetWidth(172)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:ClearLines()
            K:FillTooltip(GameTooltip, self.id, self.rec)
            if self.rec then
                GameTooltip:AddLine("Shift-click to link in chat", 0.25, 1, 0.25)
                GameTooltip:AddLine(self.pinned and "Right-click to take it off your Showcase" or "Right-click to pin it to your Showcase", 0.25, 1, 0.25)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self, button)
            if not self.rec then return end
            if button == "RightButton" then if mine() then K:TogglePin(self.id); V.paint() end return end
            if IsShiftKeyDown() then K:InsertLink(self.id, self.rec); V.paint() end
        end)
        V.tiles[i] = b
        return b
    end
    -- the shelf rows behind the tiles
    V.planks = {}
    local function plank(i)
        local t = V.planks[i]
        if t then return t end
        t = content:CreateTexture(nil, "BACKGROUND"); t:SetTexture(MEDIA .. "ks_shelf", "REPEAT", "CLAMP")
        if t.SetHorizTile then t:SetHorizTile(true) end
        V.planks[i] = t
        return t
    end

    ------------------------------------------------ paint
    function V.paint()
        if not root:IsVisible() then return end
        K:Forget()
        local owned = K:Owned(V.who)
        local n, total = K:Count(V.who)
        title:SetText(mine() and "Event Collection" or (V.who .. "'s Event Collection"))
        sub:SetText(mine() and "Keepsakes earned from guild events. Shift-click one to show it off in chat; right-click to pin it."
            or "Keepsakes this Outlaw earned from guild events. Shift-click one to link it in chat.")
        countT:SetText(n .. " / " .. total .. " collected"); cbar:Set(total > 0 and n / total or 0)
        for k, b in pairs(V.catBtns) do b:SetGold(k == V.cat) end
        for _, s in ipairs(SORTS) do if s[1] == V.sort then sortB.label:SetText("Sort: " .. s[2]) end end
        box:SetTexture(MEDIA .. (V.locked and "cmp_square_on" or "cmp_square"))
        awardB:SetShown(K:MayAward() and true or false)

        local list = {}
        for _, c in ipairs(K.CATALOG) do
            local rec = owned[c.id]
            if (V.cat == "all" or c.cat == V.cat) and (rec or V.locked) then list[#list + 1] = { c = c, rec = rec } end
        end
        table.sort(list, function(a, b)
            if (a.rec ~= nil) ~= (b.rec ~= nil) then return a.rec ~= nil end   -- earned first, locked last
            if V.sort == "name" then return a.c.name < b.c.name end
            if V.sort == "rarity" then
                local ra, rb = K.RARITY_ORDER[K:RarityOf(a.c.id, a.rec)], K.RARITY_ORDER[K:RarityOf(b.c.id, b.rec)]
                if ra ~= rb then return ra > rb end
            end
            local ta, tb = a.rec and a.rec.at or 0, b.rec and b.rec.at or 0
            if ta ~= tb then return ta > tb end
            return a.c.order < b.c.order
        end)
        local pins = {}
        for _, p in ipairs(pinsOf()) do pins[p] = true end

        local W = math.max(400, scroll:GetWidth() or 1200)
        local cols = math.max(3, math.floor(W / 190))
        local cw = math.floor(W / cols)
        local rh = 172
        local rows = math.max(1, math.ceil(#list / cols))
        content:SetSize(W, rows * rh)
        for i, t in ipairs(V.planks) do t:Hide() end
        for r = 1, rows do
            local t = plank(r)
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", 0, -(r - 1) * rh); t:SetSize(W, rh)
            t:SetTexCoord(0, W / 256, 0, 1); t:Show()
        end
        for _, b in ipairs(V.tiles) do b:Hide() end
        for i, it in ipairs(list) do
            local b = tile(i)
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", col * cw + math.floor((cw - 180) / 2), -row * rh); b:SetWidth(math.min(180, cw - 6))
            b.name:SetWidth(math.min(172, cw - 12)); b.sub:SetWidth(math.min(172, cw - 12))
            b.id, b.rec, b.pinned = it.c.id, it.rec, pins[it.c.id] and true or false
            local rar = K.RARITY[K:RarityOf(it.c.id, it.rec)] or K.RARITY.common
            if it.rec then
                b.icon:SetTexture(MEDIA .. it.c.icon); b.icon:SetDesaturated(false); b.icon:SetAlpha(1)
                b.frame:SetVertexColor(rar[1], rar[2], rar[3], 0.95)
                b.glow:SetVertexColor(rar[1], rar[2], rar[3], 0.35); b.glow:Show()
                b.name:SetText(K:Label(it.c.id, it.rec)); b.name:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
                b.sub:SetText(it.c.src .. (it.rec.at and ("  \226\128\162  " .. date("%b %d, %Y", it.rec.at)) or ""))
            else
                b.icon:SetTexture(MEDIA .. "ks_lock"); b.icon:SetAlpha(0.9)
                b.frame:SetVertexColor(0.35, 0.32, 0.28, 0.8); b.glow:Hide()
                b.name:SetText("???"); b.name:SetTextColor(0.75, 0.72, 0.66)
                b.sub:SetText(it.c.src)
            end
            b.pin:SetShown(b.pinned)
            b:Show()
        end
        scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, rows * rh - (scroll:GetHeight() or 0))))

        -- bottom row widths
        local BW = root:GetWidth() or 1500
        show:SetWidth(math.floor(BW * 0.34)); prev:SetWidth(math.floor(BW * 0.32))
        -- Showcase
        local pinList = pinsOf()
        local pw = show:GetWidth() or 500
        for i, peg in ipairs(V.pegs) do
            peg:ClearAllPoints(); peg:SetPoint("BOTTOMLEFT", show, "BOTTOMLEFT", math.floor((pw - 3 * 110) / 4) * i + (i - 1) * 110, 22)
            local id = pinList[i]
            local rec = id and owned[id]
            if id and rec then
                peg.icon:SetTexture(MEDIA .. K.BY_ID[id].icon); peg.icon:Show(); peg.hint:SetText("")
                peg.base:SetTexture(MEDIA .. "ks_base"); peg.base:ClearAllPoints(); peg.base:SetPoint("BOTTOM", 0, 6); peg.base:SetSize(110, 30)
            else
                peg.icon:Hide(); peg.hint:SetText(mine() and "Pin" or "")
                peg.base:SetTexture(MEDIA .. "ks_pedestal"); peg.base:ClearAllPoints(); peg.base:SetAllPoints()
            end
            peg:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
                if id and rec then K:FillTooltip(GameTooltip, id, rec); GameTooltip:AddLine("Right-click to take it off", 0.25, 1, 0.25)
                else GameTooltip:AddLine("Showcase", 1, 0.82, 0.2); GameTooltip:AddLine("Right-click a keepsake on the shelves to pin it here (up to three).", 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            peg:SetScript("OnLeave", function() GameTooltip:Hide() end)
            peg:SetScript("OnClick", function(_, button)
                if id and rec then
                    if button == "RightButton" then if mine() then K:TogglePin(id); V.paint() end elseif IsShiftKeyDown() then K:InsertLink(id, rec) end
                end
            end)
        end
        -- Chat Preview: the last link, else the newest keepsake
        local pid, prec = K.lastLink and K.lastLink.id, K.lastLink and K.lastLink.rec
        if not pid then for _, it in ipairs(list) do if it.rec then pid, prec = it.c.id, it.rec break end end end
        if pid then
            local hex = (K.RARITY[K:RarityOf(pid, prec)] or K.RARITY.common)[4]
            prevText:SetText("|cff40ff40[Guild]|r |cffffd36a" .. (mine() and (K.me() or "You") or V.who) .. "|r: look what I got! |cff" .. hex .. "[Keepsake: " .. K:Label(pid, prec) .. "]|r")
        else
            prevText:SetText("|cff9a9a9aEarn a keepsake, then shift-click it to show it off.|r")
        end
        -- Next to earn, or the empty case
        if n == 0 then
            nextTitle:SetText("No keepsakes yet")
            nextBody:SetText("Join a guild event to earn your first!")
            nextIcon:Hide()
        else
            local nx
            for _, c in ipairs(K.CATALOG) do if not owned[c.id] then nx = c break end end
            if nx then
                nextTitle:SetText("Next to earn")
                nextBody:SetText(nx.name .. "\n" .. nx.how)
                nextIcon:SetTexture(MEDIA .. nx.icon); nextIcon:SetDesaturated(true); nextIcon:SetAlpha(0.65); nextIcon:Show()
            else
                nextTitle:SetText("Every keepsake!")
                nextBody:SetText("The whole collection. The Outlaws salute you.")
                nextIcon:Hide()
            end
        end
    end
    K.onLink = function() if root:IsVisible() then V.paint() end end
    root:SetScript("OnShow", function() V.paint(); C_Timer.After(0.05, V.paint) end)
    root:SetScript("OnSizeChanged", function() V.paint() end)
    return V
end

----------------------------------------------------------------------
-- My Toon: the Event Collection button swaps the four cards for the view.
----------------------------------------------------------------------
function K:ToggleInMyToon(panel, L2)
    local cards = { L2.ready, L2.stand, L2.weekC, L2.guildC }
    if not self.view then
        self.view = self:BuildView(panel)
        local r = self.view.root
        r:SetPoint("TOPLEFT", L2.hero, "BOTTOMLEFT", 0, -10)
        r:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)
        r:SetFrameLevel(panel:GetFrameLevel() + 4)
        r:Hide()
        self.view.onBack = function() K:ToggleInMyToon(panel, L2) end
    end
    local r = self.view.root
    local open = not r:IsShown()
    for _, c in ipairs(cards) do if c then c:SetShown(not open) end end
    r:SetShown(open)
    if L2.colBtn and L2.colBtn.label then L2.colBtn.label:SetText(open and "Back to My Toon" or ("Event Collection (" .. (K:Count()) .. ")")) end
end

----------------------------------------------------------------------
-- Officers: hand out a keepsake
----------------------------------------------------------------------
function K:OpenAward()
    if not self:MayAward() then return end
    local d = self.awardDlg
    if not d then
        local UI = GuildOS.UI
        d = CreateFrame("Frame", "OutlawOSAwardKeepsake", UIParent, "BackdropTemplate")
        d:SetSize(480, 300); d:SetPoint("CENTER", 0, 60)
        d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true); d:EnableMouse(true); d:SetMovable(true)
        d:RegisterForDrag("LeftButton"); d:SetScript("OnDragStart", d.StartMoving); d:SetScript("OnDragStop", d.StopMovingOrSizing)
        d:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        d:SetBackdropColor(0.03, 0.05, 0.09, 0.98); d:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
        tinsert(UISpecialFrames, "OutlawOSAwardKeepsake")
        local t = T(d, 22, HEAD, "serifBold"); t:SetPoint("TOPLEFT", 18, -14); t:SetText("Award a keepsake")
        local s = T(d, 12, SOFT, "italic"); s:SetPoint("TOPLEFT", 18, -44); s:SetText("For events OutlawOS can't see by itself: festivals, feasts, contests. Click the name to see the next one, right-click for the one before.")
        local function label(txt, y) local l = T(d, 14, GOLD, "serif"); l:SetPoint("TOPLEFT", 18, -y); l:SetText(txt) end
        label("Member", 82); label("Keepsake", 136); label("Note", 190)
        d.name = UI:CreateInput(d, 320, 26, { placeholder = "Type a name", max = 40 }); d.name:SetPoint("TOPLEFT", 120, -76)
        if GuildOS.EKO and GuildOS.EKO.AttachNameSuggest then
            pcall(GuildOS.EKO.AttachNameSuggest, d.name, function()
                local out, seen = {}, {}
                for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
                    local full = GetGuildRosterInfo(i)
                    local sh = full and (full:match("^([^-]+)") or full)
                    if sh and not seen[sh:lower()] then seen[sh:lower()] = true; out[#out + 1] = { name = sh, main = sh } end
                end
                return out
            end)
        end
        d.icon = d:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 120, -126)
        d.pick = UI:CreateButton(d, "", 276, 26); d.pick:SetPoint("LEFT", d.icon, "RIGHT", 8, 0)
        d.note = UI:CreateInput(d, 320, 26, { placeholder = "Optional, shows on the keepsake", max = 80 }); d.note:SetPoint("TOPLEFT", 120, -184)
        d.hint = T(d, 12, SOFT, "italic"); d.hint:SetPoint("TOPLEFT", 120, -158)
        d.msg = T(d, 12, { 1, 0.48, 0.35 }, "serif"); d.msg:SetPoint("TOPLEFT", 18, -222); d.msg:SetWidth(440); d.msg:SetWordWrap(true)
        d.go = UI:CreateButton(d, "Award", 110, 28); d.go:SetPoint("BOTTOMRIGHT", -18, 14)
        d.back = UI:CreateButton(d, "Take back", 110, 28); d.back:SetPoint("RIGHT", d.go, "LEFT", -8, 0)
        local cancel = UI:CreateButton(d, "Cancel", 90, 28); cancel:SetPoint("RIGHT", d.back, "LEFT", -8, 0)
        cancel:SetScript("OnClick", function() d:Hide() end)
        -- The ones an officer hands out come first, then the rest; click for the next, right-click for the one before.
        d.list = {}
        for _, c in ipairs(K.CATALOG) do if c.give then d.list[#d.list + 1] = c end end
        for _, c in ipairs(K.CATALOG) do if not c.give then d.list[#d.list + 1] = c end end
        d.idx = 1
        local function setText(b, txt) if b.label and b.label.SetText then b.label:SetText(txt) elseif b.SetText then b:SetText(txt) end end
        local function show()
            local c = d.list[d.idx]
            local r = K.RARITY[c.rarity]
            d.icon:SetTexture(MEDIA .. c.icon)
            setText(d.pick, "|cff" .. r[4] .. c.name .. "|r")
            d.hint:SetText(c.give and "Handed out by an officer." or "OutlawOS awards this one by itself; hand it out only to fix a miss.")
        end
        d.pick:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        d.pick:SetScript("OnClick", function(_, btn)
            if btn == "RightButton" then d.idx = (d.idx - 2) % #d.list + 1 else d.idx = d.idx % #d.list + 1 end
            show(); d.msg:SetText("")
        end)
        d.go:SetScript("OnClick", function()
            local ok, res = K:Award(strtrim(d.name:GetText() or ""), d.list[d.idx].id, d.note:GetText())
            if ok then GuildOS:Print("Keepsake awarded to " .. tostring(res) .. ": " .. d.list[d.idx].name .. ". They were whispered."); d:Hide()
                if K.view and K.view.root:IsVisible() then K.view.paint() end
            else d.msg:SetText(tostring(res)) end
        end)
        d.back:SetScript("OnClick", function()
            local M = GuildOS.Mentorship
            local m = M and M.Member and M:Member(strtrim(d.name:GetText() or ""))
            local ok, res = K:TakeBack(m and m.name or strtrim(d.name:GetText() or ""), d.list[d.idx].id)
            if ok then GuildOS:Print("Keepsake taken back."); d:Hide(); if K.view and K.view.root:IsVisible() then K.view.paint() end
            else d.msg:SetText(tostring(res)) end
        end)
        d.showPick = show
        self.awardDlg = d
    end
    -- An Event Organizer hands out the event keepsakes only, and can't take one back.
    local officer = GuildOS:IsOfficer()
    d.list = {}
    for _, c in ipairs(K.CATALOG) do if c.give then d.list[#d.list + 1] = c end end
    if officer then for _, c in ipairs(K.CATALOG) do if not c.give then d.list[#d.list + 1] = c end end end
    d.idx = 1
    d.back:SetShown(officer)
    d.name:SetText(""); d.note:SetText(""); d.msg:SetText(""); d.showPick()
    d:Show(); d:Raise(); d.name:SetFocus()
end

----------------------------------------------------------------------
-- Someone else's collection, in a window of its own (from their member card).
----------------------------------------------------------------------
function K:OpenFor(name)
    name = K.short(name)
    if not name then return end
    local w = self.otherWin
    if not w then
        w = CreateFrame("Frame", "OutlawOSKeepsakesOf", UIParent, "BackdropTemplate")
        w:SetFrameStrata("DIALOG"); w:SetToplevel(true); w:EnableMouse(true); w:SetMovable(true); w:SetClampedToScreen(true)
        w:RegisterForDrag("LeftButton"); w:SetScript("OnDragStart", w.StartMoving); w:SetScript("OnDragStop", w.StopMovingOrSizing)
        w:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        w:SetBackdropColor(0.02, 0.03, 0.06, 0.97); w:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
        tinsert(UISpecialFrames, "OutlawOSKeepsakesOf")
        self.otherWin = w
    end
    local sw, sh = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
    w:SetSize(math.min(1500, sw - 80), math.min(860, sh - 80))
    w:ClearAllPoints(); w:SetPoint("CENTER")
    if w.view then w.view.root:Hide(); w.view.root:SetParent(nil) end
    local V = self:BuildView(w, name)
    V.root:SetPoint("TOPLEFT", 10, -10); V.root:SetPoint("BOTTOMRIGHT", -10, 10)
    V.onBack = function() w:Hide() end
    w.view = V
    w:Show(); w:Raise()
    V.root:Show(); V.paint()
end
