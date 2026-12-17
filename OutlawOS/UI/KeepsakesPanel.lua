----------------------------------------------------------------------
-- OutlawOS - Keepsakes Collection view (My Toon > Keepsakes Collection), from the Keepsakes Collection mockup (Dec 2026).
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
    local top = ornate(root, 24); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(132)
    local chest = top:CreateTexture(nil, "ARTWORK"); chest:SetTexture(MEDIA .. "ks_chest"); chest:SetSize(48, 48); chest:SetPoint("TOPLEFT", 18, -8)
    local title = T(top, 34, HEAD, "serifBold"); title:SetPoint("TOPLEFT", 76, -10); title:SetText("Keepsakes Collection")
    V.title = title
    local sub = T(top, 15, GOLD, "italic"); sub:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 18, 5); sub:SetPoint("RIGHT", top, "RIGHT", -330, 0); sub:SetWordWrap(false); sub:SetJustifyH("LEFT")
    sub:SetText("Keepsakes earned from guild events. Shift-click one to show it off in chat; right-click to pin it.")
    local countT = T(top, 22, HEAD, "serifBold", "RIGHT"); countT:SetPoint("TOPRIGHT", -24, -8)
    local cbar = goldBar(top, 18); cbar:SetPoint("TOPRIGHT", -24, -38); cbar:SetWidth(280)
    -- filter row inside the title card
    V.catBtns = {}
    local fx = 16
    for _, c in ipairs(K.CATS) do
        local b = btn(top, 126, 30, false, c[2], 15); b:SetPoint("BOTTOMLEFT", fx, 46)   -- row 1: the categories
        b:SetScript("OnClick", function() V.cat = c[1]; V.paint() end)
        V.catBtns[c[1]] = b; fx = fx + 132
    end
    local SORTS = { { "new", "Newest" }, { "name", "A to Z" }, { "rarity", "Rarity" }, { "fest", "Festival" } }
    local sortB = btn(top, 150, 30, false, "", 15); sortB:SetPoint("BOTTOMLEFT", 16, 8)   -- row 2: sort, locked, festival; the actions sit on the right
    sortB:SetScript("OnClick", function()
        for i, s in ipairs(SORTS) do if s[1] == V.sort then V.sort = SORTS[i % #SORTS + 1][1] break end end
        V.paint()
    end)
    -- Seasonal only: show one festival's keepsakes, or all of them.
    local festB = btn(top, 230, 30, false, "", 15); festB:SetPoint("BOTTOMLEFT", 16 + 150 + 16 + 150 + 16, 8)
    festB:SetScript("OnClick", function()
        local order = { false }
        for _, n in ipairs(K.FESTS) do order[#order + 1] = n end
        local idx = 1
        for i, n in ipairs(order) do if n == (V.fest or false) then idx = i break end end
        local nxt = order[idx % #order + 1]
        V.fest = nxt or nil
        V.paint()
    end)
    local lockB = CreateFrame("Button", nil, top); lockB:SetSize(150, 30); lockB:SetPoint("LEFT", sortB, "RIGHT", 16, 0)
    local box = lockB:CreateTexture(nil, "ARTWORK"); box:SetSize(18, 18); box:SetPoint("LEFT", 0, 0)
    local lockT = T(lockB, 15, CREAM, "serif"); lockT:SetPoint("LEFT", box, "RIGHT", 8, 0); lockT:SetText("Show locked")
    lockB:SetScript("OnClick", function() V.locked = not V.locked; V.paint() end)
    local backB = btn(top, 160, 30, false, who and "Close" or "Back to My Toon", 15); backB:SetPoint("BOTTOMRIGHT", -16, 8)
    backB:SetScript("OnClick", function() if V.onBack then V.onBack() end end)
    local awardB = btn(top, 160, 30, true, "Award keepsake", 15); awardB:SetPoint("RIGHT", backB, "LEFT", -8, 0)
    awardB:SetScript("OnClick", function() K:OpenAward() end)
    local marksB = btn(top, 130, 30, false, "Marks shop", 15); marksB:SetPoint("RIGHT", awardB, "LEFT", -8, 0)
    marksB:SetScript("OnClick", function() if GuildOS.MarksPanel then GuildOS.MarksPanel:Open("shop") end end)
    marksB:SetShown(not who)
    V.marksB = marksB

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
    for _, f in ipairs({ show, prev, next2 }) do f:SetHeight(122) end
    show:SetPoint("BOTTOMLEFT", 0, 0)
    prev:SetPoint("LEFT", show, "RIGHT", 10, 0)
    next2:SetPoint("LEFT", prev, "RIGHT", 10, 0); next2:SetPoint("BOTTOMRIGHT", 0, 0)
    shelf:SetPoint("BOTTOM", show, "TOP", 0, 8)
    local function cardTitle(f, text, icon)
        local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(icon); ic:SetSize(20, 20); ic:SetPoint("TOPLEFT", 14, -8)
        local t = T(f, 18, HEAD, "serifBold"); t:SetPoint("LEFT", ic, "RIGHT", 8, 0); t:SetText(text)
        local ln = f:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.5); ln:SetHeight(1)
        ln:SetPoint("TOPLEFT", 14, -34); ln:SetPoint("TOPRIGHT", -14, -34)
    end
    cardTitle(show, "Showcase", MEDIA .. "ks_chest")
    cardTitle(prev, "Chat Preview", "Interface\\Icons\\INV_Letter_15")
    V.pegs = {}
    for i = 1, K.ROW_PINS do
        local b = CreateFrame("Button", nil, show); b:SetSize(76, 78); b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.base = b:CreateTexture(nil, "BACKGROUND"); b.base:SetAllPoints(); b.base:SetTexture(MEDIA .. "ks_pedestal")
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(44, 44); b.icon:SetPoint("CENTER", 0, 6)
        b.hint = T(b, 12, CREAM, "serif", "CENTER"); b.hint:SetPoint("BOTTOM", 0, 2)
        V.pegs[i] = b
    end
    -- shelf switch (a bought second shelf), tour to the next guildmate's Showcase, and a tip for the owner
    V.shelf = 1
    show.shelfB = btn(show, 84, 26, false, "Shelf 1", 13); show.shelfB:SetPoint("TOPRIGHT", -12, -8)
    show.shelfB:SetScript("OnClick", function() V.shelf = (V.shelf == 1) and 2 or 1; V.paint() end)
    show.tourB = btn(show, 124, 26, false, "Next showcase >", 13); show.tourB:SetPoint("RIGHT", show.shelfB, "LEFT", -4, 0)
    local function tour(dir)
        local seen = K:SeenPins()
        local names = {}
        for nm, rec in pairs(seen) do if type(rec) == "table" and type(rec.pins) == "table" and #rec.pins > 0 then names[#names + 1] = nm end end
        table.sort(names)
        if #names == 0 then return end
        local cur = (V.who or ""):lower()
        local pick = dir > 0 and names[1] or names[#names]
        for i, nm in ipairs(names) do if nm == cur then pick = names[((i - 1 + dir) % #names) + 1] break end end
        if pick == cur and #names == 1 then return end
        V.shelf = 1
        K:OpenFor(pick:sub(1, 1):upper() .. pick:sub(2))
    end
    show.tourB:SetScript("OnClick", function() tour(1) end)
    show.prevB = btn(show, 100, 26, false, "< Previous", 13); show.prevB:SetPoint("RIGHT", show.tourB, "LEFT", -4, 0)
    show.prevB:SetScript("OnClick", function() tour(-1) end)
    show.tourB:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Showcase tour", 1, 0.82, 0.2); GameTooltip:AddLine("Visit the next guildmate's Showcase.", 1, 1, 1, true); GameTooltip:Show() end)
    show.tourB:SetScript("OnLeave", function() GameTooltip:Hide() end)
    show.tipB = btn(show, 84, 26, true, "Tip 5", 13); show.tipB:SetPoint("RIGHT", show.prevB, "LEFT", -4, 0)
    show.tipB:SetScript("OnClick", function()
        local MK = GuildOS.Marks
        if not (MK and V.who) then return end
        local ok, res = MK:Tip(V.who, 5)
        GuildOS:Print(ok and ("You left a 5-Mark tip on " .. V.who .. "'s Showcase.") or tostring(res))
        V.paint()
    end)
    show.tipB:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Tip jar", 1, 0.82, 0.2); GameTooltip:AddLine("Send this member 5 of your Marks as a thank-you for a nice Showcase.", 1, 1, 1, true); GameTooltip:Show() end)
    show.tipB:SetScript("OnLeave", function() GameTooltip:Hide() end)
    show.jar = T(show, 12, SOFT, "italic", "LEFT"); show.jar:SetPoint("TOPLEFT", 16, -38)
    local prevText = T(prev, 14, IVORY, "serif"); prevText:SetPoint("TOPLEFT", 18, -44); prevText:SetPoint("RIGHT", -18, 0)
    prevText:SetWordWrap(true); prevText:SetJustifyV("TOP")
    local shareB = btn(prev, 150, 26, false, "Share my collection", 13); shareB:SetPoint("TOPRIGHT", -14, -10)
    shareB:SetScript("OnClick", function() K:Share() end)
    shareB:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Share my collection", 1, 0.82, 0.2)
        GameTooltip:AddLine("Puts a line in your chat box with your count and your rarest keepsake. You press Enter to send it.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    shareB:SetScript("OnLeave", function() GameTooltip:Hide() end)
    V.shareB = shareB
    local prevHint = T(prev, 12, SOFT, "italic"); prevHint:SetPoint("BOTTOMLEFT", 18, 8); prevHint:SetPoint("RIGHT", -18, 0); prevHint:SetWordWrap(true)
    prevHint:SetText("Anyone with OutlawOS sees a coloured link they can click. Without it, the text still reads fine.")
    local parch = next2:CreateTexture(nil, "BACKGROUND", nil, 2); parch:SetTexture(MEDIA .. "parchment_aged"); parch:SetPoint("TOPLEFT", 8, -8); parch:SetPoint("BOTTOMRIGHT", -8, 8); parch:SetAlpha(0.9)
    local caseT = next2:CreateTexture(nil, "ARTWORK"); caseT:SetTexture(MEDIA .. "ks_case"); caseT:SetSize(104, 104); caseT:SetPoint("LEFT", 14, 0)
    local nextTitle = T(next2, 18, { 0.20, 0.12, 0.05 }, "serifBold", "CENTER"); nextTitle:SetWordWrap(true)
    nextTitle:SetPoint("TOPLEFT", caseT, "TOPRIGHT", 8, -8); nextTitle:SetPoint("RIGHT", -20, 0)
    local nextBody = T(next2, 13, { 0.28, 0.18, 0.08 }, "italic", "CENTER"); nextBody:SetWordWrap(true)
    nextBody:SetPoint("TOPLEFT", nextTitle, "BOTTOMLEFT", 0, -4); nextBody:SetPoint("RIGHT", -20, 0)
    local nextIcon = next2:CreateTexture(nil, "OVERLAY"); nextIcon:SetSize(42, 42); nextIcon:SetPoint("CENTER", caseT, "CENTER", 0, 6)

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
            K.tipWho = V.who or K.me()
            K:FillTooltip(GameTooltip, self.id, self.rec)
            GameTooltip:AddLine("Shift-click to link in chat", 0.25, 1, 0.25)
            if self.rec then
                GameTooltip:AddLine(self.pinned and "Right-click to take it off your Showcase" or "Right-click to pin it to your Showcase", 0.25, 1, 0.25)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self, button)
            if button == "RightButton" then if self.rec and mine() then K:TogglePin(self.id); V.paint() end return end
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
        title:SetText(mine() and "Keepsakes Collection" or (V.who .. "'s Keepsakes Collection"))
        do
            local _, _, rare, setsDone, setsTotal = K:Stats(V.who)
            local bits = rare .. " rare or better"
            if setsTotal > 0 then bits = bits .. ", " .. setsDone .. " of " .. setsTotal .. " full sets" end
            if mine() and V.rank then bits = bits .. ", top " .. V.rank.top .. "% of " .. V.rank.of .. " Outlaws" end
            sub:SetText(bits .. (mine() and ". Right-click a keepsake to pin it." or ". Shift-click one to link it in chat."))
            if mine() and not V.rank and not V.rankAsked then
                V.rankAsked = true
                local sync = true
                K:GuildRank(function(r) V.rank = r; V.rankAsked = nil; if not sync and root:IsVisible() then V.paint() end end)
                sync = false
            end
        end
        countT:SetText(n .. " / " .. total .. " collected"); cbar:Set(total > 0 and n / total or 0)
        for k, b in pairs(V.catBtns) do b:SetGold(k == V.cat) end
        for _, s in ipairs(SORTS) do if s[1] == V.sort then sortB.label:SetText("Sort: " .. s[2]) end end
        festB:SetShown(V.cat == "seasonal")
        festB.label:SetText("Festival: " .. (V.fest or "All"))
        box:SetTexture(MEDIA .. (V.locked and "cmp_square_on" or "cmp_square"))
        awardB:SetShown(K:MayAward() and true or false)

        local list = {}
        for _, c in ipairs(K.CATALOG) do
            local rec = owned[c.id]
            local festOk = not (V.cat == "seasonal" and V.fest) or K.festOf(c) == V.fest
            if (V.cat == "all" or c.cat == V.cat) and festOk and (rec or V.locked or c.egg) then list[#list + 1] = { c = c, rec = rec } end
        end
        table.sort(list, function(a, b)
            if V.sort == "fest" then   -- by festival, in the year's order; within one, earned first
                local fa, fb = K.FEST_RANK[K.festOf(a.c)] or 99, K.FEST_RANK[K.festOf(b.c)] or 99
                if fa ~= fb then return fa < fb end
                if a.c.cat ~= b.c.cat and (fa == 99) then return a.c.order < b.c.order end
            end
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
        -- a worn Collection backdrop (a Marks Style item) takes the place of the wooden shelves
        local kb
        do
            local MK = GuildOS.Marks
            local okf, fx = pcall(function() return MK and MK.FlairOf and MK:FlairOf(V.who or K.me()) end)
            kb = okf and fx and fx.kb or nil
            if kb and not (MK.OPT_BY and MK.OPT_BY["kb:" .. kb]) then kb = nil end
        end
        if not V.kbTex then
            V.kbTex = root:CreateTexture(nil, "BACKGROUND")
            V.kbDim = root:CreateTexture(nil, "BACKGROUND", nil, 1); V.kbDim:SetColorTexture(0, 0, 0, 0.38)
        end
        if kb then
            V.kbTex:ClearAllPoints(); V.kbTex:SetAllPoints(scroll); V.kbTex:SetTexture(MEDIA .. "mk_kb_" .. kb .. ".tga"); V.kbTex:Show()
            -- Fill the area without stretching: the pictures are 2:1, the window is much wider, so show the
            -- full width and the middle band of the height (or the reverse in a tall window).
            do
                local sw, sh = scroll:GetWidth() or 0, scroll:GetHeight() or 0
                local u0, u1, v0, v1 = 0, 1, 0, 1
                if sw > 1 and sh > 1 then
                    local area = sw / sh
                    if area > 2 then local keep = 2 / area; v0, v1 = (1 - keep) / 2, (1 + keep) / 2
                    else local keep = area / 2; u0, u1 = (1 - keep) / 2, (1 + keep) / 2 end
                end
                V.kbTex:SetTexCoord(u0, u1, v0, v1)
            end
            V.kbDim:ClearAllPoints(); V.kbDim:SetAllPoints(scroll); V.kbDim:Show()
        else V.kbTex:Hide(); V.kbDim:Hide() end
        for r = 1, rows do
            local t = plank(r)
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", 0, -(r - 1) * rh); t:SetSize(W, rh)
            t:SetTexCoord(0, W / 256, 0, 1); t:SetShown(not kb)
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
                b.icon:SetTexture(K.IconTex(it.c)); b.icon:SetDesaturated(false); b.icon:SetAlpha(1)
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
        if GuildOS.MarksFX then pcall(GuildOS.MarksFX.ShowBack, show, V.who or K.me(), 8, 40, 8, 6); pcall(GuildOS.MarksFX.ShelfLight, show, V.who or K.me(), 8, 40, 8, 6) end
        local pinList = pinsOf()
        local pw = show:GetWidth() or 500
        do   -- shelf, tour and tip buttons
            local MK0 = GuildOS.Marks
            local lim0 = (MK0 and MK0.PinLimit and MK0:PinLimit(V.who or K.me())) or 5
            if lim0 <= K.ROW_PINS then V.shelf = 1 end
            show.shelfB.label:SetText("Shelf " .. V.shelf)
            show.shelfB:SetShown(lim0 > K.ROW_PINS)
            local others = 0
            for nm, rec in pairs(K:SeenPins()) do if type(rec) == "table" and type(rec.pins) == "table" and #rec.pins > 0 and nm ~= (V.who or ""):lower() then others = others + 1 end end
            show.tourB:SetShown(others > 0); show.prevB:SetShown(others > 0)
            show.tipB:SetShown(not mine() and MK0 ~= nil)
            if show.shelfB:IsShown() then show.tourB:ClearAllPoints(); show.tourB:SetPoint("RIGHT", show.shelfB, "LEFT", -4, 0)
            else show.tourB:ClearAllPoints(); show.tourB:SetPoint("TOPRIGHT", -12, -8) end
            show.tipB:ClearAllPoints()
            show.prevB:ClearAllPoints(); show.prevB:SetPoint("RIGHT", show.tourB, "LEFT", -4, 0)
            if show.tourB:IsShown() then show.tipB:SetPoint("RIGHT", show.prevB, "LEFT", -4, 0) else show.tipB:SetPoint("TOPRIGHT", -12, -8) end
            local jt, jn = 0, 0
            if MK0 and MK0.TipsFor then jt, jn = MK0:TipsFor(V.who or K.me()) end
            show.jar:SetText(jn > 0 and ("Tip jar this week: " .. jt .. " Marks from " .. jn .. (jn == 1 and " guildmate" or " guildmates")) or "")
        end
        for i, peg in ipairs(V.pegs) do
            local idx = (V.shelf - 1) * K.ROW_PINS + i
            peg:ClearAllPoints(); peg:SetPoint("BOTTOMLEFT", show, "BOTTOMLEFT", math.max(2, math.floor((pw - K.ROW_PINS * 78) / (K.ROW_PINS + 1))) * i + (i - 1) * 78, 10)
            local MK = GuildOS.Marks
            local limit = (MK and MK.PinLimit and MK:PinLimit(V.who or K.me())) or K.ROW_PINS
            local locked = idx > limit
            local id = (not locked) and pinList[idx] or nil
            local rec = id and owned[id]
            peg:SetAlpha(locked and 0.45 or 1)
            if locked then
                peg.icon:Hide(); peg.hint:SetText(mine() and "Locked" or "")
                peg.base:SetTexture(MEDIA .. "ks_pedestal"); peg.base:ClearAllPoints(); peg.base:SetAllPoints()
            elseif id and rec then
                peg.icon:SetTexture(K.IconTex(K.BY_ID[id])); peg.icon:Show(); peg.hint:SetText("")
                peg.base:SetTexture(MEDIA .. "ks_base"); peg.base:ClearAllPoints(); peg.base:SetPoint("BOTTOM", 0, 4); peg.base:SetSize(80, 22)
            else
                peg.icon:Hide(); peg.hint:SetText(mine() and "Pin" or "")
                peg.base:SetTexture(MEDIA .. "ks_pedestal"); peg.base:ClearAllPoints(); peg.base:SetAllPoints()
            end
            peg:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
                if id and rec then K.tipWho = V.who or K.me(); K:FillTooltip(GameTooltip, id, rec); GameTooltip:AddLine("Right-click to take it off", 0.25, 1, 0.25)
                elseif locked then GameTooltip:AddLine("Locked pedestal", 1, 0.82, 0.2); GameTooltip:AddLine(mine() and "Click to open the Marks shop and buy this Showcase slot." or "This member has not unlocked this slot.", 1, 1, 1, true)
                else GameTooltip:AddLine("Showcase", 1, 0.82, 0.2); GameTooltip:AddLine("Right-click a keepsake on the shelves to pin it here.", 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            peg:SetScript("OnLeave", function() GameTooltip:Hide() end)
            do
                local FX = GuildOS.MarksFX
                local owner = V.who or K.me()
                if FX then pcall(FX.Peg, peg, owner, idx, (id and rec) and true or false, rec and rec.at, mine(), function() V.paint() end) end
            end
            peg:SetScript("OnClick", function(_, button)
                if GuildOS.MarksFX and GuildOS.MarksFX.Unwrap(peg) then return end
                if locked then
                    if mine() and GuildOS.MarksPanel then GuildOS.MarksPanel:Open("shop") end
                elseif id and rec then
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
        shareB:SetShown(mine() and n > 0)
        -- Next to earn, or the empty case
        if n == 0 then
            nextTitle:SetText("No keepsakes yet")
            nextBody:SetText("Join a guild event to earn your first!")
            nextIcon:Hide()
        else
            local nx
            for _, c in ipairs(K.CATALOG) do if not owned[c.id] and not c.egg then nx = c break end end
            if nx then
                nextTitle:SetText("Next to earn")
                local cur, goal = K:ProgressOf(nx.id, V.who)
                nextBody:SetText(nx.name .. "\n" .. nx.how .. ((cur and goal) and ("  (" .. cur .. " / " .. goal .. ")") or ""))
                nextIcon:SetTexture(K.IconTex(nx)); nextIcon:SetDesaturated(true); nextIcon:SetAlpha(0.65); nextIcon:Show()
            else
                nextTitle:SetText("Every keepsake!")
                nextBody:SetText("The whole collection. The Outlaws salute you.")
                nextIcon:Hide()
            end
        end
    end
    K.onLink = function() if root:IsVisible() then V.paint() end end
    root:SetScript("OnShow", function() V.rank = nil; V.paint(); C_Timer.After(0.05, V.paint) end)
    root:SetScript("OnSizeChanged", function() V.paint() end)
    return V
end

----------------------------------------------------------------------
-- My Toon: the Keepsakes Collection button swaps the four cards for the view.
----------------------------------------------------------------------
function K:ToggleInMyToon(panel, L2)
    local MySpecs_ArtPaint = GuildOS.MySpecs and GuildOS.MySpecs.ArtPaint
    local cards = { L2.ready, L2.stand, L2.weekC, L2.guildC }
    if not self.view then
        self.view = self:BuildView(panel)
        local r = self.view.root
        r:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)
        r:SetFrameLevel(panel:GetFrameLevel() + 4)
        r:Hide()
        self.view.onBack = function() K:ToggleInMyToon(panel, L2) end
    end
    local r = self.view.root
    local open = not r:IsShown()
    -- the collection takes the whole page: the banner and the Keepsakes strip step aside, and come back on Back
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", L2.hero, "TOPLEFT", 0, 0)
    r:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)
    for _, c in ipairs(cards) do if c then c:SetShown(not open) end end
    if L2.hero then L2.hero:SetShown(not open) end
    if open then
        if L2.keep then L2.keep:Hide() end
    end
    r:SetShown(open)
    if not open and MySpecs_ArtPaint then pcall(MySpecs_ArtPaint) end
    if L2.colBtn and L2.colBtn.label then L2.colBtn.label:SetText(open and "Back to My Toon" or ("Keepsakes Collection (" .. (K:Count()) .. ")")) end
end

----------------------------------------------------------------------
-- Officers: hand out a keepsake
----------------------------------------------------------------------
function K:OpenAward(prefill)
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
        local s = T(d, 12, SOFT, "italic"); s:SetPoint("TOPLEFT", 18, -44); s:SetText("For events OutlawOS can't see by itself: festivals, feasts, contests.")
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
        d.hist = UI:CreateButton(d, "History", 90, 28); d.hist:SetPoint("BOTTOMLEFT", 18, 14)
        d.hist:SetScript("OnClick", function() K:ShowHistory() end)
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
            d.icon:SetTexture(K.IconTex(c))
            setText(d.pick, "|cff" .. r[4] .. c.name .. "|r")
            d.hint:SetText(c.give and "Handed out by an officer." or "OutlawOS awards this one by itself; hand it out only to fix a miss.")
        end
        -- The keepsake is a dropdown: click the button for the list, and type in its search box to narrow it
        -- (the name, what it takes, the festival). Enter takes the top match; clicking outside closes it.
        local arrow = d.pick:CreateTexture(nil, "OVERLAY"); arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
        arrow:SetSize(14, 14); arrow:SetPoint("RIGHT", -8, 0)
        local ROWS, ROWH = 8, 24
        local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        menu:SetSize(330, 36 + ROWS * ROWH + 22); menu:SetFrameStrata("TOOLTIP"); menu:EnableMouse(true); menu:Hide()   -- above the dialog and its art, so the search box is never hidden behind it
        menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        menu:SetBackdropColor(0.03, 0.05, 0.09, 0.99); menu:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
        local catcher = CreateFrame("Button", nil, UIParent); catcher:SetAllPoints(UIParent); catcher:SetFrameStrata("FULLSCREEN_DIALOG"); catcher:Hide()
        local function closeMenu() menu:Hide(); catcher:Hide() end
        catcher:SetScript("OnClick", closeMenu)
        d:HookScript("OnHide", closeMenu)
        local search = UI:CreateInput(menu, 314, 24, { placeholder = "Type to search keepsakes", max = 40 })
        search:SetPoint("TOPLEFT", 8, -6)
        local shownList, offset = {}, 0
        local rows = {}
        local count = T(menu, 11, SOFT, "italic", "RIGHT"); count:SetPoint("BOTTOMRIGHT", -10, 6); count:SetWidth(300)
        local function refilter()
            local q = (search:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            local toks = {}
            for w in q:gmatch("%S+") do toks[#toks + 1] = w end
            local out = {}
            for i, c in ipairs(d.list) do
                local nm = c.name:lower()
                local hay = nm .. " " .. ((c.egg and not rec) and "" or (c.how or "")):lower() .. " " .. (c.src or ""):lower() .. " " .. (c.cat or "")
                local ok = true
                for _, w in ipairs(toks) do if not hay:find(w, 1, true) then ok = false; break end end
                if ok then
                    local rank = 3
                    if #toks == 0 then rank = 0
                    elseif nm:sub(1, #q) == q then rank = 0
                    elseif nm:find(toks[1], 1, true) then rank = 1
                    else rank = 2 end
                    out[#out + 1] = { c = c, i = i, rank = rank }
                end
            end
            table.sort(out, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.i < b.i end)
            shownList = out; offset = 0
        end
        local function paintMenu()
            local maxOff = math.max(0, #shownList - ROWS)
            if offset > maxOff then offset = maxOff end
            if offset < 0 then offset = 0 end
            for r = 1, ROWS do
                local row, e = rows[r], shownList[offset + r]
                if e then
                    local c = e.c
                    row.icon:SetTexture(K.IconTex(c))
                    row.name:SetText("|cff" .. K.RARITY[c.rarity][4] .. c.name .. "|r")
                    row.src:SetText(c.give and (c.src or "") or ((c.src or "") .. " (auto)"))
                    row.sel:SetShown(e.i == d.idx)
                    row.entry = e; row:Show()
                else row.entry = nil; row:Hide() end
            end
            count:SetText(#shownList == 0 and "No keepsake matches that." or (#shownList .. " of " .. #d.list))
        end
        for r = 1, ROWS do
            local row = CreateFrame("Button", nil, menu)
            row:SetSize(314, ROWH); row:SetPoint("TOPLEFT", 8, -36 - (r - 1) * ROWH)
            local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
            row.sel = row:CreateTexture(nil, "BACKGROUND"); row.sel:SetAllPoints(); row.sel:SetColorTexture(0.72, 0.55, 0.25, 0.22)
            row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 2, 0)
            row.name = T(row, 13, CREAM, "serif"); row.name:SetPoint("LEFT", 28, 0); row.name:SetWidth(190)
            row.src = T(row, 11, SOFT, "italic", "RIGHT"); row.src:SetPoint("RIGHT", -4, 0); row.src:SetWidth(90)
            row:SetScript("OnClick", function(self)
                if not self.entry then return end
                d.idx = self.entry.i; show(); d.msg:SetText(""); closeMenu()
            end)
            rows[r] = row
        end
        menu:EnableMouseWheel(true)
        menu:SetScript("OnMouseWheel", function(_, delta) offset = offset - delta * 2; paintMenu() end)
        search:HookScript("OnTextChanged", function() refilter(); paintMenu() end)
        search:HookScript("OnEnterPressed", function()
            local e = shownList[1]
            if e then d.idx = e.i; show(); d.msg:SetText(""); closeMenu() end
        end)
        search:HookScript("OnEscapePressed", closeMenu)
        d.pick:SetScript("OnClick", function()
            if menu:IsShown() then closeMenu(); return end
            local lvl = d:GetFrameLevel()
            catcher:SetFrameLevel(lvl + 20); menu:SetFrameLevel(lvl + 30)
            search:SetFrameLevel(lvl + 31); for _, row in ipairs(rows) do row:SetFrameLevel(lvl + 31) end
            menu:ClearAllPoints(); menu:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 0, -6)
            search:SetText(""); refilter()
            offset = math.max(0, (function() for n, e in ipairs(shownList) do if e.i == d.idx then return n - 3 end end return 0 end)())
            paintMenu(); catcher:Show(); menu:Show(); search:SetFocus()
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
    d.name:SetText(prefill or ""); d.note:SetText(""); d.msg:SetText(""); d.showPick()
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
