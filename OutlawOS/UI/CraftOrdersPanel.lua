----------------------------------------------------------------------
-- Guild OS - The Crafts tab and craft orders (issue #389)
-- One tab for the guild's professions and its craft orders: the catalog on the left (the
-- Professions panel, or Anniversary's recipe list), the order queue on the right, and a recipe
-- opened in place with what it takes, who makes it and the order. Also the order dialog, Alt-click
-- on an item, and the bars on the game's trade and mail windows that hand the materials or the
-- item over in one click. Visual layer only: every change goes through GuildOS.CraftOrders.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local GAP     = tonumber(UI.GAP) or 8
local GUTTER  = tonumber(UI.SCROLL_GUTTER) or 12
local ICON    = 18
local FIELD_H = 22
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local function Orders() return GuildOS.CraftOrders end

local function hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

local function money(copper)
    copper = tonumber(copper) or 0
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    if g > 0 then return string.format("%d%sg|r", g, hex(C.gold)) .. (s > 0 and string.format(" %d%ss|r", s, hex(C.textSoft)) or "") end
    return string.format("%d%ss|r", s, hex(C.textSoft))
end

local function nameOf(key) return Orders().NameOf(key) end

local function classColor(key)
    local short = type(key) == "string" and (key:match("^([^-]+)") or key)
    local rec = short and GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(short, key:match("-(.+)$"))
    local class = rec and rec.class
    return (class and GuildOS.ClassColors[class:upper()]) or C.text
end

local function itemInfo(id)
    local name, link, quality, _, _, _, _, _, _, tex = GuildOS.Compat.GetItemInfo(id)
    return name, link, quality, tex
end

local function whisper(key)
    if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. nameOf(key) .. " ") end
end

local STATE_TEXT = {
    open = L["Open"], accepted = L["Accepted"], mats = L["Materials delivered"], done = L["Done"],
    cancelled = L["Cancelled"], expired = L["Expired"],
}

-- One line on what an order asks for: whose materials, and the tip. `mine`: I placed it.
local function termsText(o, mine)
    local t = (o.mode == "own" and L["Crafter's materials"]) or (mine and L["Your materials"]) or L["Their materials"]
    if (o.tip or 0) > 0 then t = t .. " · " .. money(o.tip) end
    return t
end

-- The item's tooltip with what the order takes and its note.
local function orderTooltip(owner, o)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. o.item)
    local needs = Orders():Needs(o)
    if #needs > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["Materials for %d:"], o.n), GuildOS.Tip.accent.r, GuildOS.Tip.accent.g, GuildOS.Tip.accent.b)
        for _, r in ipairs(needs) do
            local nm = itemInfo(r.itemID) or ("item:" .. r.itemID)
            local ok = r.have >= r.need
            GameTooltip:AddDoubleLine("  " .. nm, string.format("%d / %d", r.have, r.need), 0.9, 0.9, 0.9,
                ok and C.ok.r or C.red.r, ok and C.ok.g or C.red.g, ok and C.ok.b or C.red.b)
        end
    end
    if o.note then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(o.note, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

----------------------------------------------------------------------
-- The order queue: the right column of the Crafts tab (issue #389)
-- For me · Mine · Open, one card per order with its four steps and the next thing to do.
----------------------------------------------------------------------
local CARD_H   = 100
local CARD_GAP = 8
local STEP_LABELS = { L["Open"], L["Accepted"], L["Materials"], L["Ready"] }

local function trade(key)
    if not GuildOS.Compat.InitiateTrade(nameOf(key)) then whisper(key) end
end

-- What a card offers, by view and state: the primary action (the next step) and a second one.
-- { label, fn } each, either may be nil.
local function cardActions(view, o)
    local O, me = Orders(), Orders():MyKey()
    local st = O.StateOf(o)
    local id = o.id
    local function act(what) return function() O:Act(id, what) end end
    if view == "mine" then
        if st == "open" then return nil, { L["Cancel"], act("cancel") } end
        if st == "accepted" and o.mode == "mats" then
            return { L["Trade"], function() trade(o.cr) end }, { L["Cancel"], act("cancel") }
        end
        if st == "accepted" or st == "mats" then
            return { L["Whisper"], function() whisper(o.cr) end }, { L["Received"], act("done") }
        end
        if st == "done" then
            return { L["Order again"], function() GuildOS:ShowCraftFor(o.item) end }, nil
        end
        return nil, nil
    elseif view == "forme" then
        if st == "open" and o.to == me then
            return { L["Accept"], act("accept") }, { L["Decline"], act("decline") }
        end
        if o.cr == me and st == "accepted" and o.mode == "mats" then
            return { L["Whisper"], function() whisper(o.who) end }, { L["Give back"], act("release") }
        end
        if o.cr == me and (st == "accepted" or st == "mats") then
            return { L["Trade"], function() trade(o.who) end }, { L["Done"], act("done") }
        end
        return nil, nil
    elseif view == "open" and st == "open" then
        return { L["Accept"], act("accept") }, { L["Whisper"], function() whisper(o.who) end }
    end
    return nil, nil
end

-- Who the card is with, as its view says it.
local function cardWho(view, o)
    local me = Orders():MyKey()
    if view == "mine" then
        if o.cr then return string.format(L["accepted by %s"], nameOf(o.cr)) end
        if o.to then return string.format(L["Sent to %s"], nameOf(o.to)) end
        return L["To every crafter who knows it"]
    end
    if o.to == me and not o.cr then return string.format(L["from %s · sent to you"], nameOf(o.who)) end
    if o.cr == me then return string.format(L["from %s · you accepted"], nameOf(o.who)) end
    return string.format(L["from %s"], nameOf(o.who))
end

-- A segment on the cut faces: the gold one for the view on show.
local function Art_tab(b, on)
    local Art = GuildOS.Art
    if not (Art and b.artFace) then return end
    b.artFace:SetTexture(Art.Tex(on and "cr_tab_on" or "cr_tab_off"))
    if b.label then b.label:SetTextColor(on and 1 or 0.93, on and 0.97 or 0.90, on and 0.88 or 0.83) end
end

local QUEUE_TABS = { { "forme", L["For me"] }, { "mine", L["Mine"] }, { "open", L["Open"] } }

function GuildOS:CreateOrderQueue(parent, art)
    local q = CreateFrame("Frame", nil, parent)
    q:SetAllPoints()
    q.art = art

    local title = UI:CreateTitle(q, L["Orders"], 13)
    title:SetPoint("TOPLEFT", 10, -10)
    local hint = UI:CreateText(q, L["trade and mail in one click"], 10, C.label.r, C.label.g, C.label.b)
    hint:SetPoint("TOPRIGHT", -10, -14)

    -- The three views, one segmented row.
    local seg = CreateFrame("Frame", nil, q)
    seg:SetPoint("TOPLEFT", 10, -36)
    seg:SetPoint("TOPRIGHT", -10, -36)
    seg:SetHeight(FIELD_H)
    q.tabs = {}
    for i, t in ipairs(QUEUE_TABS) do
        local b = UI:CreateButton(seg, t[2], 80, FIELD_H)
        b.key, b.base = t[1], t[2]
        b:SetScript("OnClick", function() q:Select(t[1]) end)
        q.tabs[i] = b
    end
    function q:LayoutTabs()
        local w = (seg:GetWidth() or 240)
        local each = math.floor((w - 4) / #self.tabs)
        for i, b in ipairs(self.tabs) do
            b:SetWidth(each)
            b:ClearAllPoints()
            b:SetPoint("LEFT", (i - 1) * (each + 2), 0)
        end
    end

    local footer = UI:CreateText(q, L["Closed orders are kept 14 days."], 10, C.label.r, C.label.g, C.label.b)
    footer:SetPoint("BOTTOMLEFT", 10, 8)
    if art then
        -- The card's own header band says Orders; the segments sit under it on the cut faces.
        local Art = GuildOS.Art
        title:Hide(); hint:Hide(); footer:Hide()
        seg:ClearAllPoints(); seg:SetPoint("TOPLEFT", 12, -44); seg:SetPoint("TOPRIGHT", -12, -44); seg:SetHeight(30)
        for _, b in ipairs(q.tabs) do b:SetHeight(30); Art.Face(b, "cr_tab_off", 15) end
    end

    -- The cards: pooled, over a FauxScrollFrame, as tall as the column allows.
    local area = CreateFrame("Frame", nil, q)
    if art then
        area:SetPoint("TOPLEFT", 12, -82)
        area:SetPoint("BOTTOMRIGHT", -8, 12)
    else
        area:SetPoint("TOPLEFT", 10, -36 - FIELD_H - GAP)
        area:SetPoint("BOTTOMRIGHT", -4, 26)
    end
    local scroll = CreateFrame("ScrollFrame", "GuildOSOrderQueueScroll", area, "FauxScrollFrameTemplate")
    scroll:SetAllPoints()
    UI:SkinScrollBar(scroll, "GuildOSOrderQueueScroll")
    local empty = UI:CreateText(area, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:SetPoint("TOPLEFT", 4, -8)
    empty:SetPoint("RIGHT", -GUTTER, 0)
    empty:SetJustifyH("LEFT")

    local cards, visible = {}, 0
    local function buildCard(i)
        local c = CreateFrame("Button", nil, area, "BackdropTemplate")
        c:SetHeight(CARD_H)
        c:SetPoint("TOPLEFT", 0, -((i - 1) * (CARD_H + CARD_GAP)))
        c:SetPoint("TOPRIGHT", -GUTTER, -((i - 1) * (CARD_H + CARD_GAP)))
        c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(c) })
        c.icon = UI:CreateIcon(c, ICON)
        c.icon:SetPoint("TOPLEFT", 8, -8)
        c.name = UI:CreateText(c, "", 12)
        c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 0)
        c.name:SetPoint("RIGHT", c, "RIGHT", -54, 0)
        c.name:SetJustifyH("LEFT"); c.name:SetWordWrap(false)
        c.who = UI:CreateText(c, "", 10, C.label.r, C.label.g, C.label.b)
        c.who:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -2)
        c.who:SetPoint("RIGHT", c, "RIGHT", -8, 0)
        c.who:SetJustifyH("LEFT"); c.who:SetWordWrap(false)
        c.when = UI:CreateText(c, "", 10, C.label.r, C.label.g, C.label.b)
        GuildOS:ApplyFont(c.when, 10, "tableNum")
        c.when:SetPoint("TOPRIGHT", -8, -8)
        c.steps = {}
        for s = 1, 4 do
            local bar = c:CreateTexture(nil, "ARTWORK")
            bar:SetTexture("Interface\\Buttons\\WHITE8x8")
            bar:SetHeight(3)
            local lab = UI:CreateText(c, STEP_LABELS[s], 10)
            GuildOS:ApplyFont(lab, 10, "caption")
            lab:SetJustifyH("LEFT"); lab:SetWordWrap(false)
            c.steps[s] = { bar = bar, label = lab }
        end
        c.terms = UI:CreateText(c, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        c.terms:SetPoint("BOTTOMLEFT", 8, 10)
        c.terms:SetJustifyH("LEFT"); c.terms:SetWordWrap(false)
        c.b1 = UI:CreateButton(c, "", 84, 20)
        UI:SetButtonVariant(c.b1, "primary")
        c.b1:SetPoint("BOTTOMRIGHT", -8, 8)
        c.b2 = UI:CreateButton(c, "", 76, 20)
        c.b2:SetPoint("RIGHT", c.b1, "LEFT", -4, 0)
        c.b1:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
        c.b2:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
        c.terms:SetPoint("RIGHT", c.b2, "LEFT", -6, 0)
        c:SetScript("OnEnter", function(self) if self.data then orderTooltip(self, self.data) end end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c:SetScript("OnClick", function(self)
            if self.data and IsShiftKeyDown() and HandleModifiedItemClick then
                local _, link = itemInfo(self.data.item)
                if link then HandleModifiedItemClick(link) end
            elseif self.data then
                GuildOS:ShowCraftFor(self.data.item)
            end
        end)
        cards[i] = c
        return c
    end

    local function paintSteps(c, o)
        local at = Orders().Step(o)
        local w = math.max(20, ((c:GetWidth() or 260) - 16 - 12) / 4)
        for s, x in ipairs(c.steps) do
            x.bar:ClearAllPoints()
            x.bar:SetPoint("TOPLEFT", 8 + (s - 1) * (w + 4), -46)
            x.bar:SetWidth(w)
            x.label:ClearAllPoints()
            x.label:SetPoint("TOPLEFT", x.bar, "BOTTOMLEFT", 0, -4)
            x.label:SetWidth(w)
            local col = (s < at and C.ok) or (s == at and C.gold) or C.line
            if at == 4 and s == 4 then col = C.ok end
            x.bar:SetVertexColor(col.r, col.g, col.b, 1)
            local ink = (s == at and C.gold) or (s < at and C.textSoft) or C.labelDim
            x.label:SetTextColor(ink.r, ink.g, ink.b)
        end
    end

    local function paintCard(c, o)
        c.data = o
        local name, _, quality, tex = itemInfo(o.item)
        c.icon.icon:SetTexture(tex or QUESTION)
        UI:SetIconQuality(c.icon, quality or 1)
        local qc = (GuildOS.QualityColors and GuildOS.QualityColors[quality or 1]) or C.text
        c.name:SetText((name or ("item:" .. o.item)) .. (o.n > 1 and (" × " .. o.n) or ""))
        c.name:SetTextColor(qc.r, qc.g, qc.b)
        c.who:SetText(cardWho(q.view, o))
        c.when:SetText(GuildOS:TimeAgo(o.ts))
        paintSteps(c, o)
        local st = Orders().StateOf(o)
        if st == "cancelled" or st == "expired" then
            c.terms:SetText(STATE_TEXT[st])
        else
            c.terms:SetText(termsText(o, o.who == Orders():MyKey()))
        end
        local a1, a2 = cardActions(q.view, o)
        c.b1:SetShown(a1 ~= nil)
        c.b2:SetShown(a2 ~= nil)
        if a1 then c.b1.label:SetText(a1[1]); c.b1.fn = a1[2] end
        if a2 then c.b2.label:SetText(a2[1]); c.b2.fn = a2[2] end
        -- The one waiting for me has the gold edge: the next step is mine.
        local mineToAct = a1 ~= nil and Orders().IsActive(o) and (q.view ~= "open")
            and not (q.view == "mine" and st == "open")
        local edge = mineToAct and C.gold or C.line
        if q.art then
            c:SetBackdropColor(0.03, 0.06, 0.10, 0.92)
            if mineToAct then c:SetBackdropBorderColor(0.91, 0.72, 0.38, 1) else c:SetBackdropBorderColor(0.45, 0.36, 0.22, 0.9) end
            if not c.artFonts then
                c.artFonts = true
                local Art = GuildOS.Art
                Art.RefFont(c.name, 15); Art.RefFont(c.who, 13); Art.RefFont(c.terms, 12); Art.RefFont(c.when, 12)
                c.who:SetTextColor(0.80, 0.77, 0.70)
                for _, b in ipairs({ c.b1, c.b2 }) do Art.Face(b, b == c.b1 and "ld_btn_gold" or "ld_btn_dark", 13) end
            end
        else
            c:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 1)
            c:SetBackdropBorderColor(edge.r, edge.g, edge.b, 1)
        end
    end

    local data = {}
    local function update()
        local offset = FauxScrollFrame_GetOffset(scroll)
        FauxScrollFrame_Update(scroll, #data, visible, CARD_H + CARD_GAP)
        for i = 1, visible do
            local c, o = cards[i], data[offset + i]
            if o then GuildOS:SafeCall(paintCard, c, o); c:Show() else c.data = nil; c:Hide() end
        end
        empty:SetShown(#data == 0)
    end
    local function size()
        local h = area:GetHeight() or 0
        local n = math.max(1, math.floor((h + CARD_GAP) / (CARD_H + CARD_GAP)))
        for i = #cards + 1, n do buildCard(i) end
        for i = n + 1, #cards do cards[i]:Hide() end
        visible = n
        q:LayoutTabs()
        update()
    end
    area:SetScript("OnSizeChanged", size)
    area:HookScript("OnShow", size)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, CARD_H + CARD_GAP, update)
    end)

    local EMPTY = {
        forme = L["Nothing for you: orders sent to you and the ones you accept show here."],
        mine  = L["You have no craft orders. Open a recipe on the left and order it."],
        open  = L["No open orders for a recipe you know."],
    }

    -- How many in each view still need someone: the counts on the segments.
    function q:Draw()
        local O = Orders()
        for _, b in ipairs(self.tabs) do
            local n = 0
            for _, o in ipairs(O:Rows(b.key)) do if O.IsActive(o) then n = n + 1 end end
            if self.art then
                b.label:SetText(n > 0 and string.format("%s (%d)", b.base, n) or b.base)
                Art_tab(b, b.key == self.view)
            else
                b.label:SetText(n > 0 and string.format("%s %d", b.base, n) or b.base)
                UI:SetSelected(b, b.key == self.view)
            end
        end
        data = O:Rows(self.view)
        empty:SetText(EMPTY[self.view] or "")
        update()
    end
    function q:Select(view)
        self.view = (view == "mine" or view == "open") and view or "forme"
        scroll:SetVerticalScroll(0)
        self:Draw()
    end
    -- Opens on For me when something waits there, else on Mine.
    q.view = (#Orders():Rows("forme") > 0) and "forme" or "mine"
    q.cards, q.area = cards, area
    return q
end

----------------------------------------------------------------------
-- The recipe opened in the catalog: what it takes, who makes it, and the order, in one block
----------------------------------------------------------------------
local DETAIL_H   = 152
local COMPOSER_W = 248
local MAT_LINES  = 5
local WHO_LINES  = 3

function GuildOS:CreateCraftDetail(parent)
    local d = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    d:SetHeight(DETAIL_H)
    d:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    d:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
    d:EnableMouse(true)
    local mark = d:CreateTexture(nil, "ARTWORK")
    mark:SetTexture("Interface\\Buttons\\WHITE8x8")
    mark:SetPoint("TOPLEFT"); mark:SetPoint("BOTTOMLEFT")
    mark:SetWidth(2)
    mark:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 1)
    d:Hide()

    -- Materials
    local matHead = UI:CreateHeaderText(d, "", 10)
    matHead:SetPoint("TOPLEFT", 34, -8)
    d.mats = {}
    for i = 1, MAT_LINES do
        local name = UI:CreateText(d, "", 11)
        name:SetPoint("TOPLEFT", 34, -8 - i * 18)
        name:SetJustifyH("LEFT"); name:SetWordWrap(false)
        local have = UI:CreateText(d, "", 11)
        GuildOS:ApplyFont(have, 11, "tableNum")
        have:SetJustifyH("RIGHT")
        d.mats[i] = { name = name, have = have }
    end
    local matNote = UI:CreateText(d, "", 10, C.label.r, C.label.g, C.label.b)
    matNote:SetJustifyH("LEFT")

    -- Crafters
    local whoHead = UI:CreateHeaderText(d, "", 10)
    d.who = {}
    for i = 1, WHO_LINES do
        local name = UI:CreateText(d, "", 11)
        name:SetJustifyH("LEFT"); name:SetWordWrap(false)
        local ask = UI:SetButtonVariant(UI:CreateButton(d, L["Ask them"], 70, 18), "ghost")
        -- Online: a drawn dot, not a bullet character (IBM Plex has no such glyph: it drew a box).
        local dot = d:CreateTexture(nil, "ARTWORK")
        dot:SetTexture("Interface\\Buttons\\WHITE8x8")
        dot:SetSize(6, 6)
        d.who[i] = { name = name, ask = ask, dot = dot }
    end
    local whoMore = UI:CreateText(d, "", 10, C.label.r, C.label.g, C.label.b)
    whoMore:SetJustifyH("LEFT")

    -- The order, on the right
    local box = CreateFrame("Frame", nil, d, "BackdropTemplate")
    box:SetPoint("TOPRIGHT", -8, -8)
    box:SetPoint("BOTTOMRIGHT", -8, 8)
    box:SetWidth(COMPOSER_W)
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(box) })
    box:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 1)
    box:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
    local qtyLabel = UI:CreateText(box, L["Quantity"], 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    qtyLabel:SetPoint("TOPLEFT", 10, -12)
    local plus = UI:CreateButton(box, "+", 22, 20)
    plus:SetPoint("TOPRIGHT", -10, -8)
    local qtyText = UI:CreateText(box, "1", 12)
    GuildOS:ApplyFont(qtyText, 12, "tableNum")
    qtyText:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    qtyText:SetWidth(26); qtyText:SetJustifyH("CENTER")
    local minus = UI:CreateButton(box, "-", 22, 20)
    minus:SetPoint("RIGHT", qtyText, "LEFT", -4, 0)
    local modeMats = UI:CreateButton(box, L["I bring them"], 112, 20)
    modeMats:SetPoint("TOPLEFT", 10, -36)
    local modeOwn = UI:CreateButton(box, L["Crafter's own"], 112, 20)
    modeOwn:SetPoint("LEFT", modeMats, "RIGHT", 4, 0)
    local tipLabel = UI:CreateText(box, L["Tip (gold)"], 10, C.label.r, C.label.g, C.label.b)
    tipLabel:SetPoint("TOPLEFT", 10, -64)
    local tip = UI:CreateInput(box, 70, 20, { numeric = true, max = 6 })
    tip:SetPoint("TOPLEFT", 10, -78)
    local toText = UI:CreateText(box, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    toText:SetPoint("TOPLEFT", tip, "TOPRIGHT", 10, 12)
    toText:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    toText:SetJustifyH("LEFT"); toText:SetWordWrap(false)
    local toClear = UI:SetButtonVariant(UI:CreateButton(box, L["Send to anyone"], 120, 18), "ghost")
    toClear:SetPoint("TOPLEFT", tip, "TOPRIGHT", 10, -1)
    local send = UI:CreateButton(box, L["Send order"], COMPOSER_W - 20, 24)
    UI:SetButtonVariant(send, "primary")
    send:SetPoint("BOTTOMLEFT", 10, 8)

    d.qty, d.mode = 1, "mats"

    function d:Paint()
        local O, r = Orders(), self.recipe
        if not r then return end
        local w = self:GetWidth() or 600
        local colW = math.max(120, math.floor((w - 34 - COMPOSER_W - 16 - 18) / 2))
        local crafts = math.ceil(self.qty / O:Yield(r.item))
        -- Materials
        local rg = r.item and O:Reagents(r.item) or {}
        matHead:SetText(string.format(L["MATERIALS × %d"], self.qty))
        for i, m in ipairs(self.mats) do
            local x = rg[i]
            m.name:SetShown(x ~= nil); m.have:SetShown(x ~= nil)
            if x then
                local need = x.count * crafts
                local have = GuildOS.Compat.GetItemCount(x.itemID) or 0
                m.name:SetText(itemInfo(x.itemID) or ("item:" .. x.itemID))
                m.name:SetWidth(colW - 60)
                m.have:ClearAllPoints()
                m.have:SetPoint("TOPLEFT", 34 + colW - 56, -8 - i * 18)
                m.have:SetWidth(56)
                m.have:SetText(string.format("%d / %d", have, need))
                local col = (self.mode == "own" and C.labelDim) or (have >= need and C.ok) or C.danger
                m.have:SetTextColor(col.r, col.g, col.b)
            end
        end
        matNote:ClearAllPoints()
        matNote:SetPoint("TOPLEFT", 34, -8 - (math.min(#rg, MAT_LINES) + 1) * 18 - 4)
        matNote:SetWidth(colW)
        -- Under the materials: how many one craft makes (or that the crafter will say what it takes),
        -- then where the recipe is learned, its skill and station.
        local note = (#rg == 0 and L["The materials show once a crafter accepts: they tell what it takes."])
            or string.format(L["Makes %d per craft"], O:Yield(r.item))
        if r.meta and r.meta ~= "" then note = note .. " · " .. r.meta end
        matNote:SetText(note)
        -- Crafters
        local x2 = 34 + colW + 18
        whoHead:ClearAllPoints()
        whoHead:SetPoint("TOPLEFT", x2, -8)
        whoHead:SetText(string.format(L["CRAFTERS · %d"], #r.crafters))
        local me = O:MyKey()
        for i, slot in ipairs(self.who) do
            local c = r.crafters[i]
            slot.name:SetShown(c ~= nil)
            slot.dot:SetShown(c ~= nil and c.online)
            slot.ask:SetShown(c ~= nil and c.key ~= me and c.key ~= self.toKey)
            if c then
                slot.name:ClearAllPoints()
                slot.name:SetPoint("TOPLEFT", x2 + 12, -8 - i * 20)
                slot.name:SetWidth(colW - 88)
                slot.dot:ClearAllPoints()
                slot.dot:SetPoint("RIGHT", slot.name, "LEFT", -6, 0)
                slot.dot:SetVertexColor(C.ok.r, C.ok.g, C.ok.b, 1)
                local cc = c.online and classColor(c.key) or C.labelDim
                slot.name:SetText(c.name or nameOf(c.key))
                slot.name:SetTextColor(cc.r, cc.g, cc.b)
                slot.ask:ClearAllPoints()
                slot.ask:SetPoint("TOPLEFT", x2 + colW - 72, -8 - i * 20 + 2)
                local key = c.key
                slot.ask:SetScript("OnClick", function() self.toKey = key; self:Paint() end)
            end
        end
        local extra, extraOnline = #r.crafters - WHO_LINES, 0
        for i = WHO_LINES + 1, #r.crafters do if r.crafters[i].online then extraOnline = extraOnline + 1 end end
        whoMore:ClearAllPoints()
        whoMore:SetPoint("TOPLEFT", x2, -8 - (WHO_LINES + 1) * 20)
        whoMore:SetWidth(colW)
        if #r.crafters == 0 then
            whoMore:SetText(L["Nobody in the guild crafts this"])
        elseif extra > 0 then
            whoMore:SetText(string.format(L["+%d more (%d online)"], extra, extraOnline))
        else
            whoMore:SetText("")
        end
        -- The order
        qtyText:SetText(tostring(self.qty))
        UI:SetSelected(modeMats, self.mode == "mats")
        UI:SetSelected(modeOwn, self.mode == "own")
        toText:SetShown(self.toKey ~= nil)
        toClear:SetShown(self.toKey ~= nil)
        if self.toKey then
            toText:SetText(string.format(L["To %s only"], nameOf(self.toKey)))
        end
        local orderable = r.item ~= nil and (#r.crafters > 0 or self.toKey ~= nil)
        send:SetEnabled(orderable)
        box:SetShown(r.item ~= nil)
    end

    plus:SetScript("OnClick", function() d.qty = math.min(Orders().MAX_N, d.qty + 1); d:Paint() end)
    minus:SetScript("OnClick", function() d.qty = math.max(1, d.qty - 1); d:Paint() end)
    modeMats:SetScript("OnClick", function() d.mode = "mats"; d:Paint() end)
    modeOwn:SetScript("OnClick", function() d.mode = "own"; d:Paint() end)
    toClear:SetScript("OnClick", function() d.toKey = nil; d:Paint() end)
    send:SetScript("OnClick", function()
        local r = d.recipe
        if not (r and r.item) then return end
        local o, why = Orders():Place(r.item, {
            n = d.qty, mode = d.mode, tip = (tonumber(tip:GetText()) or 0) * 10000, to = d.toKey,
        })
        if not o then GuildOS:Print(why or L["The order could not be placed."]); return end
        GuildOS:Print(string.format(L["Order sent: %s. You will hear when a crafter accepts."], Orders().ItemText(o.item)))
        tip:SetText("")
        d.qty, d.toKey = 1, nil
        d:Paint()
        if d.onSent then d.onSent(o) end
    end)

    -- recipe = { id (what identifies the row), item, crafters = { { key, name, class, online } } },
    -- the crafters online first. `toKey`: one crafter to send the order to.
    -- A repaint of the same recipe keeps what the player chose in the block (quantity, materials,
    -- tip, the crafter it goes to); a new recipe, or `fresh` (opened on an item from elsewhere),
    -- starts over with `toKey`.
    function d:SetRecipe(recipe, toKey, fresh)
        if fresh or not (self.recipe and recipe and self.recipe.id == recipe.id) then
            self.qty, self.mode = 1, "mats"
            tip:SetText("")
            self.toKey = toKey
        end
        self.recipe = recipe
        self:Paint()
    end
    d:SetScript("OnSizeChanged", function(self) if self:IsShown() then self:Paint() end end)
    return d
end

-- The catalog lists keep fixed-height rows. An open recipe takes DETAIL_ROWS of them: the list
-- gets that many empty entries after it, and the detail is laid over their place (the list clips
-- what scrolls out). Returns the list with the entries, and where the first one is.
function UI.WithDetail(results, isOpen, rowH)
    local n = math.ceil(DETAIL_H / rowH)
    for i, e in ipairs(results) do
        if isOpen(e) then
            for k = 1, n do table.insert(results, i + k, { __detail = k }) end
            return results, i + 1, n
        end
    end
    return results, nil, n
end

-- Lay the detail over its rows, or hide it when none of them is in view.
function UI.PlaceDetail(detail, list, first, n, offset, visible, rowH, gutter)
    if not first then detail:Hide(); return end
    local top = first - offset - 1
    if top + n <= 0 or top >= visible then detail:Hide(); return end
    detail:ClearAllPoints()
    detail:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -top * rowH)
    detail:SetPoint("RIGHT", list, "RIGHT", -(gutter or 0), 0)
    detail:SetHeight(n * rowH)
    detail:Show()
    detail:Paint()
end

----------------------------------------------------------------------
-- The Crafts tab: the catalog and the order queue, side by side (issue #389)
----------------------------------------------------------------------
local QUEUE_W   = 300
local QUEUE_MIN = 940    -- under this width the queue becomes a drawer

function GuildOS:CreateCraftsTab(container, win)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then
        return GuildOS:CreateCraftsTabArt(container, win)
    end
    local host = CreateFrame("Frame", nil, container)
    local dock = CreateFrame("Frame", nil, container, "BackdropTemplate")
    dock:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(dock) })
    dock:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
    dock:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
    dock:SetFrameLevel(container:GetFrameLevel() + 20)
    local queue = GuildOS.CraftOrders and GuildOS:CreateOrderQueue(dock)

    -- In a narrow window the queue opens over the catalog from this button.
    local toggle = UI:CreateButton(container, L["Orders"], 110, 22)
    toggle:SetPoint("BOTTOMRIGHT", -10, 6)
    toggle:SetFrameLevel(container:GetFrameLevel() + 21)
    local drawerOpen = false

    local panel
    if GuildOS.CreateProfessionsPanel then
        panel = GuildOS:CreateProfessionsPanel(host, win)
    else
        panel = GuildOS:CreateRecipesPanel(host, win)
    end

    local lastW
    local function layout(w)
        w = w or lastW or container:GetWidth() or 0
        lastW = w
        local wide = w >= QUEUE_MIN
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT")
        host:SetPoint("BOTTOMRIGHT", wide and -QUEUE_W or 0, 0)
        dock:ClearAllPoints()
        dock:SetPoint("TOPRIGHT")
        dock:SetPoint("BOTTOMRIGHT", 0, wide and 0 or 32)
        dock:SetWidth(QUEUE_W)
        dock:SetShown(queue ~= nil and (wide or drawerOpen))
        toggle:SetShown(queue ~= nil and not wide)
    end
    toggle:SetScript("OnClick", function()
        drawerOpen = not drawerOpen
        layout()
        if drawerOpen and queue then GuildOS:SafeCall(queue.Draw, queue) end
    end)
    UI:MakeResponsive(container, function(_, w) layout(w) end)
    layout()

    local function paintToggle()
        if not queue then return end
        local n = GuildOS.CraftOrders:InboxCount()
        toggle.label:SetText(n > 0 and string.format("%s (%d)", L["Orders"], n) or L["Orders"])
    end

    if GuildOS.CraftOrders then
        GuildOS.CraftOrders.uiRefresh = function()
            GuildOS:RefreshCraftOrderBars()
            GuildOS:PaintCraftsBadge()
            if not container:IsVisible() then return end
            GuildOS:Coalesce("craftorders.ui", 0.3, function()
                paintToggle()
                if queue and dock:IsVisible() then GuildOS:SafeCall(queue.Draw, queue) end
                if panel and panel.Refresh then GuildOS:SafeCall(panel.Refresh, panel) end
                if panel and panel.UpdateRows and not panel.Refresh then GuildOS:SafeCall(panel.UpdateRows, panel) end
            end)
        end
    end
    container:HookScript("OnShow", function()
        paintToggle()
        if queue then GuildOS:SafeCall(queue.Draw, queue) end
    end)

    -- /outlawos open recipes forme · the minimap's inbox: the queue on that view.
    container.SelectSub = function(sub)
        if not queue then return end
        if not dock:IsShown() then drawerOpen = true; layout() end
        queue:Select(sub)
    end
    container.panel, container.queue, container.dock, container.toggle = panel, queue, dock, toggle
    container.LayoutCrafts = layout
    GuildOS.craftsTab = container
    return panel
end

-- The window's Crafts tab says how many orders wait for me.
function GuildOS:PaintCraftsBadge()
    local f = GuildOS.RosterFrame        -- the window, only once it exists: this never builds it
    if not (f and f.tabs and GuildOS.CraftOrders) then return end
    local n = GuildOS.CraftOrders:InboxCount()
    for _, tab in ipairs(f.tabs) do
        if tab.key == "recipes" then
            tab.base = tab.base or tab.label:GetText()
            local text = n > 0 and string.format("%s (%d)", tab.base, n) or tab.base
            if tab.label:GetText() ~= text then
                tab.label:SetText(text)
                if f.LayoutTabs then f:LayoutTabs() end
            end
        end
    end
end

-- Open the Crafts tab on an item: the recipe that makes it, opened, ready to order.
function GuildOS:ShowCraftFor(itemId, toKey)
    itemId = tonumber(itemId)
    if not itemId then return false end
    if not UI:OpenWindow("recipes") then return false end
    local tab = GuildOS.craftsTab
    local panel = tab and tab.panel
    if panel and panel.FocusItem and panel:FocusItem(itemId, toKey) then return true end
    -- An item the catalog does not list (nobody scanned it yet): the dialog still orders it.
    GuildOS:ShowCraftOrderDialog(itemId, toKey)
    return true
end

----------------------------------------------------------------------
-- The order dialog
----------------------------------------------------------------------
local dialog
local DIALOG_W = 380
local REAGENT_LINES = 8

local function buildDialog()
    local f = UI:CreatePanel(UIParent, "GuildOSCraftOrderDialog")
    f:SetSize(DIALOG_W, 300)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    UI:StylePopup(f)
    table.insert(UISpecialFrames, "GuildOSCraftOrderDialog")

    local title = UI:CreateTitle(f, L["Craft order"], 13)
    title:SetPoint("TOPLEFT", 14, -12)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() f:Hide() end)

    -- The item: shift-click one into the field, or it comes filled.
    local input = UI:CreateInput(f, DIALOG_W - 28, FIELD_H, { placeholder = L["Shift-click an item or type its id"], max = 255 })
    input:SetPoint("TOPLEFT", 14, -40)
    f.input = input
    f.icon = UI:CreateIcon(f, 28)
    f.icon:SetPoint("TOPLEFT", 14, -70)
    f.itemName = UI:CreateText(f, "", 13)
    f.itemName:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.itemName:SetWidth(DIALOG_W - 80); f.itemName:SetJustifyH("LEFT"); f.itemName:SetWordWrap(false)
    f.to = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.to:SetPoint("TOPLEFT", f.itemName, "BOTTOMLEFT", 0, -3)
    f.toClear = UI:SetButtonVariant(UI:CreateButton(f, L["Send to anyone"], 110, 18), "ghost")
    f.toClear:SetPoint("TOPRIGHT", -14, -84)
    f.toClear:SetScript("OnClick", function() f.toKey = nil; f.Paint() end)

    local function label(text, x, y)
        local fs = UI:CreateText(f, text, 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        fs:SetPoint("TOPLEFT", x, y)
        return fs
    end
    label(L["Quantity"], 14, -112)
    f.qty = UI:CreateInput(f, 50, FIELD_H, { numeric = true, max = 2 })
    f.qty:SetPoint("TOPLEFT", 90, -108)
    f.qty:HookScript("OnTextChanged", function() if f.Paint then f.Paint() end end)
    label(L["Tip (gold)"], 160, -112)
    f.tip = UI:CreateInput(f, 70, FIELD_H, { numeric = true, max = 6 })
    f.tip:SetPoint("TOPLEFT", 240, -108)

    label(L["Materials"], 14, -140)
    f.modeBtns = {}
    local modes = { { "mats", L["I bring them"] }, { "own", L["Crafter's own"] } }
    local prevBtn
    for _, m in ipairs(modes) do
        local b = UI:CreateButton(f, m[2], 120, FIELD_H)
        if prevBtn then b:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 90, -136) end
        b.key = m[1]
        b:SetScript("OnClick", function() f.mode = m[1]; f.Paint() end)
        f.modeBtns[#f.modeBtns + 1] = b
        prevBtn = b
    end

    label(L["Note"], 14, -168)
    f.note = UI:CreateInput(f, DIALOG_W - 104, FIELD_H, { max = 80 })
    f.note:SetPoint("TOPLEFT", 90, -164)

    f.rgHeader = UI:CreateHeaderText(f, L["MATERIALS"], 10)
    f.rgHeader:SetPoint("TOPLEFT", 14, -198)
    f.rg = {}
    for i = 1, REAGENT_LINES do
        local icon = f:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetPoint("TOPLEFT", 14, -214 - (i - 1) * 18)
        local text = UI:CreateText(f, "", 11)
        text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        text:SetWidth(DIALOG_W - 120); text:SetJustifyH("LEFT"); text:SetWordWrap(false)
        local have = UI:CreateText(f, "", 11)
        have:SetPoint("TOPRIGHT", -14, -214 - (i - 1) * 18)
        GuildOS:ApplyFont(have, 11, "tableNum")
        f.rg[i] = { icon = icon, text = text, have = have }
    end
    f.rgNone = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.rgNone:SetWidth(DIALOG_W - 28); f.rgNone:SetJustifyH("LEFT")

    f.send = UI:CreateButton(f, L["Send order"], 130, 24)
    UI:SetButtonVariant(f.send, "primary")
    f.send:SetPoint("BOTTOMRIGHT", -14, 12)
    f.crafters = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.crafters:SetPoint("BOTTOMLEFT", 14, 18)
    f.crafters:SetPoint("RIGHT", f.send, "LEFT", -8, 0)
    f.crafters:SetJustifyH("LEFT")

    function f.Paint()
        local O = Orders()
        local id = f.itemId
        local name, quality, tex, _
        if id then name, _, quality, tex = itemInfo(id) end
        f.icon.icon:SetTexture(tex or QUESTION)
        UI:SetIconQuality(f.icon, quality or 1)
        local qc = (GuildOS.QualityColors and GuildOS.QualityColors[quality or 1]) or C.text
        f.itemName:SetText(id and (name or ("item:" .. id)) or L["No item yet"])
        f.itemName:SetTextColor(qc.r, qc.g, qc.b)
        f.to:SetText(f.toKey and string.format(L["To %s only"], nameOf(f.toKey)) or L["To every crafter who knows it"])
        f.toClear:SetShown(f.toKey ~= nil)
        for _, b in ipairs(f.modeBtns) do UI:SetSelected(b, b.key == f.mode) end

        local n = math.max(1, math.min(O.MAX_N, tonumber(f.qty:GetText()) or 1))
        local rg = id and O:Reagents(id) or {}
        local crafts = id and math.ceil(n / O:Yield(id)) or n
        local y = -214
        for i, slot in ipairs(f.rg) do
            local r = rg[i]
            slot.icon:SetShown(r ~= nil); slot.text:SetShown(r ~= nil); slot.have:SetShown(r ~= nil)
            if r then
                local rname, _, _, rtex = itemInfo(r.itemID)
                slot.icon:SetTexture(rtex or QUESTION)
                slot.text:SetText(string.format("%s  %s×%d|r", rname or ("item:" .. r.itemID), hex(C.label), r.count * crafts))
                local have, need = GuildOS.Compat.GetItemCount(r.itemID) or 0, r.count * crafts
                local col = (f.mode == "own" and C.textSoft) or (have >= need and C.ok) or C.red
                slot.have:SetText(string.format(L["you have %d"], have))
                slot.have:SetTextColor(col.r, col.g, col.b)
                y = -214 - i * 18
            end
        end
        f.rgHeader:SetShown(id ~= nil)
        f.rgNone:SetShown(id ~= nil and #rg == 0)
        if id and #rg == 0 then
            f.rgNone:ClearAllPoints()
            f.rgNone:SetPoint("TOPLEFT", 14, -214)
            f.rgNone:SetText(L["The materials show once a crafter accepts: they tell what it takes."])
            y = -244
        end
        local crafters = id and O:CraftersOf(id) or {}
        f.crafters:SetText(id and string.format(L["%d guild crafters know it"], #crafters) or "")
        f.send:SetEnabled(id ~= nil and (#crafters > 0 or f.toKey ~= nil))
        f:SetHeight(-y + 56)
    end

    local function setItem(text)
        local id = tonumber((text or ""):match("item:(%d+)")) or tonumber((text or ""):match("^%s*(%d+)%s*$"))
        if id then f.itemId = id end
        f.Paint()
    end
    input:SetScript("OnEnterPressed", function(self) setItem(self:GetText()); self:SetText(""); self:ClearFocus() end)
    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function(link)
            if f:IsShown() and IsShiftKeyDown() and type(link) == "string" and link:match("item:%d+") then setItem(link) end
        end)
    end

    f.send:SetScript("OnClick", function()
        local O = Orders()
        local o, why = O:Place(f.itemId, {
            n = tonumber(f.qty:GetText()) or 1, mode = f.mode,
            tip = (tonumber(f.tip:GetText()) or 0) * 10000, note = f.note:GetText(), to = f.toKey,
        })
        if not o then GuildOS:Print(why or L["The order could not be placed."]); return end
        GuildOS:Print(string.format(L["Order sent: %s. You will hear when a crafter accepts."], O.ItemText(o.item)))
        f:Hide()
    end)
    return f
end

-- Open the order dialog for an item (optional) and, optionally, one crafter (a member key).
function GuildOS:ShowCraftOrderDialog(itemId, toKey)
    if not GuildOS.CraftOrders then return end
    dialog = dialog or buildDialog()
    dialog.itemId = tonumber(itemId)
    dialog.toKey = toKey ~= Orders():MyKey() and toKey or nil
    dialog.mode = "mats"
    dialog.qty:SetText("1")
    dialog.tip:SetText("")
    dialog.note:SetText("")
    dialog.Paint()
    dialog:Show()
    dialog:Raise()
    -- Item info may not be cached yet: paint again once it is.
    GuildOS.Compat.After(0.5, function() if dialog:IsShown() then dialog.Paint() end end)
end

----------------------------------------------------------------------
-- The bar on the game's trade window
----------------------------------------------------------------------
local tradeBar

local function reportMissing(missing, full)
    for id, n in pairs(missing or {}) do
        GuildOS:Print(string.format(L["Missing %d of %s in your bags."], n, Orders().ItemText(id)))
    end
    if full then GuildOS:Print(L["The window is full: hand over the rest in another trade or mail."]) end
end

local function paintTradeBar()
    local O = Orders()
    local t = O.trade
    local o, role = O:OrderWith(t and t.partner)
    if not (o and TradeFrame and TradeFrame:IsShown()) then
        if tradeBar then tradeBar:Hide() end
        return
    end
    if not tradeBar then
        tradeBar = UI:CreatePanel(TradeFrame, "GuildOSCraftTradeBar")
        tradeBar:SetSize(TradeFrame:GetWidth(), 34)
        tradeBar:SetPoint("TOPLEFT", TradeFrame, "BOTTOMLEFT", 0, -2)
        UI:StylePopup(tradeBar)
        tradeBar.text = UI:CreateText(tradeBar, "", 11)
        tradeBar.text:SetPoint("LEFT", 10, 0)
        tradeBar.text:SetJustifyH("LEFT"); tradeBar.text:SetWordWrap(false)
        tradeBar.btn = UI:CreateButton(tradeBar, "", 130, 22)
        UI:SetButtonVariant(tradeBar.btn, "primary")
        tradeBar.btn:SetPoint("RIGHT", -6, 0)
        -- Several orders with the same player: this picks which one the trade is about.
        tradeBar.next = UI:CreateButton(tradeBar, "", 54, 22)
        tradeBar.next:SetPoint("RIGHT", tradeBar.btn, "LEFT", -4, 0)
        tradeBar.text:SetPoint("RIGHT", tradeBar.next, "LEFT", -6, 0)
    end
    local list = O:OrdersWith(t.partner)
    local at = 1
    for i, x in ipairs(list) do if x.o.id == o.id then at = i end end
    tradeBar.next:SetShown(#list > 1)
    tradeBar.next.label:SetText(string.format("%d/%d >", at, #list))
    tradeBar.next:SetScript("OnClick", function()
        local nxt = list[at % #list + 1]
        if O.trade and nxt then O.trade.pick = nxt.o.id end
        paintTradeBar()
    end)
    local wants, tip = O:ToHand(o, role)
    local label
    if #wants > 0 then
        label = role == "author" and L["Put materials"] or L["Put the item"]
        if tip > 0 then label = label .. " + " .. L["tip"] end
    elseif tip > 0 then
        label = L["Put the tip"]
    end
    tradeBar.text:SetText(string.format(L["Order: %s"], O.ItemText(o.item) .. (o.n > 1 and (" x" .. o.n) or "")))
    tradeBar.btn:SetShown(label ~= nil)
    if label then
        tradeBar.btn.label:SetText(label)
        tradeBar.btn:SetScript("OnClick", function()
            if GuildOS.Compat.InCombat() then return end
            local missing, full = O:PutItems(wants, GuildOS.Compat.TradeFreeSlots(), GuildOS.Compat.ClickTradeButton)
            if tip > 0 then
                GuildOS.Compat.SetTradeMoney(tip)
                if O.trade then O.trade.tipPut = true end
            end
            reportMissing(missing, full)
        end)
    end
    tradeBar:Show()
end

----------------------------------------------------------------------
-- The bar on the game's mail window: one line per order I can mail now
----------------------------------------------------------------------
local mailBar
local MAIL_LINES = 5

local function paintMailBar()
    local O = Orders()
    if not (MailFrame and MailFrame:IsShown()) then
        if mailBar then mailBar:Hide() end
        return
    end
    local rows = O:MailRows()
    if #rows == 0 then
        if mailBar then mailBar:Hide() end
        return
    end
    if not mailBar then
        mailBar = UI:CreatePanel(MailFrame, "GuildOSCraftMailBar")
        mailBar:SetWidth(260)
        mailBar:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 4, 0)
        UI:StylePopup(mailBar)
        local title = UI:CreateHeaderText(mailBar, L["CRAFT ORDERS"], 10)
        title:SetPoint("TOPLEFT", 10, -10)
        mailBar.lines = {}
        for i = 1, MAIL_LINES do
            local b = UI:CreateButton(mailBar, "", 240, 22)
            b:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 26)
            b.label:SetWidth(228); b.label:SetWordWrap(false)
            mailBar.lines[i] = b
        end
    end
    local shown = math.min(#rows, MAIL_LINES)
    for i, b in ipairs(mailBar.lines) do
        local r = rows[i]
        b:SetShown(r ~= nil)
        if r then
            local who = nameOf(r.role == "author" and r.o.cr or r.o.who)
            local what = (r.act == "mats" and L["Mail materials to %s"]) or (r.act == "tip" and L["Mail the tip to %s"])
                or L["Mail the item to %s"]
            local name = itemInfo(r.o.item) or ("item:" .. r.o.item)
            b.label:SetText(string.format(what, who) .. "  ·  " .. name)
            b:SetScript("OnClick", function()
                if GuildOS.Compat.InCombat() then return end
                local missing, full = O:FillMail(r)
                reportMissing(missing, full)
                GuildOS:Print(L["Check the mail and click Send: the order moves on once it goes."])
            end)
        end
    end
    mailBar:SetHeight(36 + shown * 26)
    mailBar:Show()
end

function GuildOS:RefreshCraftOrderBars()
    GuildOS:SafeCall(paintTradeBar)
    GuildOS:SafeCall(paintMailBar)
end

if GuildOS.CraftOrders then
    -- Until the tab is built, a change still repaints the trade and mail bars.
    GuildOS.CraftOrders.uiRefresh = GuildOS.CraftOrders.uiRefresh or function()
        GuildOS:RefreshCraftOrderBars()
        GuildOS:PaintCraftsBadge()
    end
    -- Painted a frame later: the game shows its own window on the same event, maybe after us.
    GuildOS.CraftOrders.uiTrade = function(open)
        if open then GuildOS.Compat.After(0, function() GuildOS:SafeCall(paintTradeBar) end)
        elseif tradeBar then tradeBar:Hide() end
    end
    GuildOS.CraftOrders.uiMail = function(open)
        if open then GuildOS.Compat.After(0, function() GuildOS:SafeCall(paintMailBar) end)
        elseif mailBar then mailBar:Hide() end
    end
end

----------------------------------------------------------------------
-- Alt-click an item (bags, chat, the bank): its recipe opens in the Crafts tab, ready to order.
-- Not for a master looter, whose Alt-click on a bag item starts a roll (Modules/LootMaster.lua).
----------------------------------------------------------------------
local function itemHasCrafters(id)
    local rt = GuildOS.RecipeTracker
    if rt and rt:GetCraftersForItem(id) then return true end
    local D = GuildOS.ProfDirectory
    return D ~= nil and #D.ItemRecipes(id) > 0
end

if HandleModifiedItemClick and GuildOS.CraftOrders then
    hooksecurefunc("HandleModifiedItemClick", function(link)
        if not (IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown()) then return end
        if type(link) ~= "string" or GuildOS.Compat.InCombat() then return end
        local lm = GuildOS.LootMaster
        if lm and lm.IsMasterLooter then
            local ok, isML = pcall(lm.IsMasterLooter, lm)
            if ok and isML then return end
        end
        if LootFrame and LootFrame:IsShown() then return end
        local id = tonumber(link:match("item:(%d+)"))
        if id and itemHasCrafters(id) then GuildOS:ShowCraftFor(id) end
    end)
end


----------------------------------------------------------------------
-- The outlaw art for the Crafts tab (the reference): the catalog on the left and in the middle, and a
-- right column with the Recipes · Crafters switch, Recipe Details, Place an Order and the Orders.
----------------------------------------------------------------------
local ART_COL_W = 440

-- A framed card with its gold-brown title band.
local function artCard(parent, title)
    local Art = GuildOS.Art
    local f = Art.Ornate(parent, 26)
    f:SetFrameLevel(parent:GetFrameLevel() + 1)
    local band = f:CreateTexture(nil, "ARTWORK"); band:SetTexture(Art.Tex("cr_head"))
    band:SetPoint("TOPLEFT", 6, -6); band:SetPoint("TOPRIGHT", -6, -6); band:SetHeight(30)
    local t = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(t, 19, "", "serifBold")
    t:SetTextColor(0.98, 0.86, 0.58); t:SetShadowOffset(1, -1); t:SetShadowColor(0, 0, 0, 1)
    t:SetPoint("LEFT", band, "LEFT", 10, 0); t:SetText(title)
    f.title = t
    return f
end

-- The opened recipe, in two cards: what it is, takes and who makes it; and the order.
function GuildOS:CreateCraftDetailArt(card1, card2)
    local Art = GuildOS.Art
    local d = {}
    local GOLD, IVORY, SOFT = { 0.98, 0.80, 0.42 }, { 0.93, 0.90, 0.83 }, { 0.66, 0.63, 0.57 }
    local function T(p, size, col, kind)
        local f = p:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(f, size, "", kind) else Art.RefFont(f, size) end
        if col then f:SetTextColor(col[1], col[2], col[3]) end
        f:SetJustifyH("LEFT"); f:SetWordWrap(false); f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.9)
        return f
    end
    -- Recipe Details
    local empty1 = T(card1, 15, SOFT); empty1:SetPoint("TOPLEFT", 16, -52); empty1:SetPoint("RIGHT", -16, 0)
    empty1:SetWordWrap(true); empty1:SetText("Click a recipe to see what it takes, who makes it, and to order it.")
    local iconBg = card1:CreateTexture(nil, "ARTWORK"); iconBg:SetColorTexture(0, 0, 0, 0.6); iconBg:SetSize(66, 66); iconBg:SetPoint("TOPLEFT", 14, -46)
    local icon = card1:CreateTexture(nil, "ARTWORK", nil, 1); icon:SetSize(62, 62); icon:SetPoint("CENTER", iconBg); icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local name = T(card1, 19, nil); name:SetPoint("TOPLEFT", iconBg, "TOPRIGHT", 12, -2); name:SetPoint("RIGHT", -12, 0)
    local req = T(card1, 15, IVORY); req:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6); req:SetPoint("RIGHT", -12, 0)
    local learned = T(card1, 15, IVORY); learned:SetPoint("TOPLEFT", req, "BOTTOMLEFT", 0, -4); learned:SetPoint("RIGHT", -12, 0)
    local matHead = T(card1, 16, GOLD); matHead:SetPoint("TOPLEFT", 16, -122); matHead:SetText("Materials:")
    local mats = {}
    for i = 1, 5 do
        local ic = card1:CreateTexture(nil, "ARTWORK"); ic:SetSize(26, 26); ic:SetPoint("TOPLEFT", 16, -142 - (i - 1) * 30)
        ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local nm = T(card1, 15, IVORY); nm:SetPoint("LEFT", ic, "RIGHT", 10, 0); nm:SetWidth(230)
        local have = T(card1, 14, IVORY); have:SetPoint("RIGHT", card1, "RIGHT", -16, 0); have:SetPoint("TOP", ic, "TOP", 0, -6); have:SetJustifyH("RIGHT")
        mats[i] = { icon = ic, name = nm, have = have }
    end
    local matNote = T(card1, 13, SOFT); matNote:SetWordWrap(true)
    local whoHead = T(card1, 16, GOLD); whoHead:SetText("Crafters:")
    local who = T(card1, 15, IVORY); who:SetWordWrap(true)
    -- View all: every crafter of this recipe in one window, online first (1.52.16).
    local curList = {}
    local viewAll = GuildOS.UI:CreateButton(card1, "View all", 74, 20)
    viewAll:SetPoint("LEFT", whoHead, "RIGHT", 12, 0)
    viewAll:SetScript("OnClick", function()
        local f = GuildOS.CraftersWindow
        if not f then
            f = CreateFrame("Frame", "OutlawOSCraftersList", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
            f:SetSize(380, 480); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
            f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.02, 0.04, 0.07, 0.97)
            for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
                local t = f:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
                if e[3] then t:SetHeight(1) else t:SetWidth(1) end
            end
            f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 18, -16)
            f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
            local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -2, -2)
            local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
            sf:SetPoint("TOPLEFT", 18, -62); sf:SetPoint("BOTTOMRIGHT", -34, 16)
            local body = CreateFrame("Frame", nil, sf); body:SetSize(320, 10); sf:SetScrollChild(body)
            f.text = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            f.text:SetPoint("TOPLEFT"); f.text:SetWidth(320); f.text:SetJustifyH("LEFT"); f.text:SetSpacing(3)
            f.body = body
            tinsert(UISpecialFrames, "OutlawOSCraftersList")
            GuildOS.CraftersWindow = f
        end
        local on, off = {}, {}
        for _, c in ipairs(curList) do if c.online then on[#on + 1] = c else off[#off + 1] = c end end
        local function nm(c) return c.name or nameOf(c.key) end
        table.sort(on, function(a, b) return nm(a):lower() < nm(b):lower() end)
        table.sort(off, function(a, b) return nm(a):lower() < nm(b):lower() end)
        local out = {}
        for _, c in ipairs(on) do
            local cc = classColor(c.key)
            out[#out + 1] = string.format("|cff%02x%02x%02x%s|r", cc.r * 255, cc.g * 255, cc.b * 255, nm(c))
        end
        if #on > 0 and #off > 0 then out[#out + 1] = " " end
        for _, c in ipairs(off) do out[#out + 1] = "|cff8c8a85" .. nm(c) .. "|r" end
        f.title:SetText((name:GetText() or "Crafters"))
        f.sub:SetText(string.format("%d crafters, %d online", #curList, #on))
        f.text:SetText(table.concat(out, "\n"))
        f.body:SetHeight((f.text:GetStringHeight() or 100) + 10)
        f:Show(); f:Raise()
    end)
    local detailParts = { iconBg, icon, name, req, learned, matHead, matNote, whoHead, who, viewAll }
    for _, m in ipairs(mats) do detailParts[#detailParts + 1] = m.icon; detailParts[#detailParts + 1] = m.name; detailParts[#detailParts + 1] = m.have end

    -- Place an Order
    local empty2 = T(card2, 15, SOFT); empty2:SetPoint("TOPLEFT", 16, -52); empty2:SetPoint("RIGHT", -16, 0)
    empty2:SetWordWrap(true)
    local form = CreateFrame("Frame", nil, card2); form:SetPoint("TOPLEFT", 0, -40); form:SetPoint("BOTTOMRIGHT", 0, 0)
    local function label(text, y) local f = T(form, 16, GOLD); f:SetPoint("TOPLEFT", 16, -y); f:SetText(text); return f end
    label("Quantity:", 10); label("Materials:", 40); label("Tip (optional):", 98); label("Send to:", 130)
    local COLX = 150
    local function smallBtn(text, w)
        local b = CreateFrame("Button", nil, form); b:SetSize(w or 24, 24)
        local fc = b:CreateTexture(nil, "BACKGROUND"); fc:SetTexture(Art.Tex("ld_btn_dark")); fc:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetAllPoints()
        local t = T(b, 15, { 0.98, 0.94, 0.85 }); t:SetPoint("CENTER"); t:SetJustifyH("CENTER"); t:SetText(text)
        b.label = t
        return b
    end
    local qtyBox = CreateFrame("Frame", nil, form); qtyBox:SetSize(54, 26); qtyBox:SetPoint("TOPLEFT", COLX, -6)
    local qb = qtyBox:CreateTexture(nil, "BACKGROUND"); qb:SetTexture(Art.Tex("tv_input")); qb:SetAllPoints()
    local qtyText = T(qtyBox, 16, IVORY); qtyText:SetPoint("CENTER"); qtyText:SetJustifyH("CENTER")
    local minus = smallBtn("-"); minus:SetPoint("LEFT", qtyBox, "RIGHT", 6, 0)
    local plus = smallBtn("+"); plus:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    local function radio(text, y)
        local b = CreateFrame("Button", nil, form); b:SetSize(200, 22); b:SetPoint("TOPLEFT", COLX, -y)
        -- The game's own round radio button: unchecked and checked are two cells of one texture.
        local dot = b:CreateTexture(nil, "ARTWORK"); dot:SetTexture("Interface\\Buttons\\UI-RadioButton"); dot:SetSize(16, 16); dot:SetPoint("LEFT", 0, 0)
        dot:SetTexCoord(0, 0.25, 0, 1)
        function b:SetChecked(on) dot:SetTexCoord(on and 0.25 or 0, on and 0.5 or 0.25, 0, 1) end
        local t = T(b, 16, IVORY); t:SetPoint("LEFT", dot, "RIGHT", 8, 0); t:SetText(text)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.06); hl:SetAllPoints()
        b.dot = dot
        return b
    end
    local modeMats = radio("I bring them", 40)
    local modeOwn = radio("Crafter's own", 64)
    local tipBox = CreateFrame("EditBox", nil, form); tipBox:SetSize(90, 26); tipBox:SetPoint("TOPLEFT", COLX, -94)
    tipBox:SetAutoFocus(false); tipBox:SetNumeric(true); tipBox:SetMaxLetters(6); tipBox:SetTextInsets(24, 6, 0, 0)
    local tb = tipBox:CreateTexture(nil, "BACKGROUND"); tb:SetTexture(Art.Tex("tv_input")); tb:SetAllPoints()
    local coin = tipBox:CreateTexture(nil, "ARTWORK"); coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon"); coin:SetSize(14, 14); coin:SetPoint("LEFT", 6, 0)
    Art.RefFont(tipBox, 15); tipBox:SetTextColor(0.93, 0.90, 0.83)
    tipBox:SetScript("OnEscapePressed", tipBox.ClearFocus); tipBox:SetScript("OnEnterPressed", tipBox.ClearFocus)
    local tipG = T(form, 14, SOFT); tipG:SetPoint("LEFT", tipBox, "RIGHT", 8, 0); tipG:SetText("gold")
    local sendTo = smallBtn("Anyone who knows", 230); sendTo:SetPoint("TOPLEFT", COLX, -126); sendTo:SetHeight(28)
    sendTo.label:ClearAllPoints(); sendTo.label:SetPoint("LEFT", 10, 0)
    local arrow = sendTo:CreateTexture(nil, "OVERLAY"); arrow:SetTexture(Art.Tex("chevron_gold")); arrow:SetSize(8, 12); arrow:SetPoint("RIGHT", -10, 0)
    pcall(arrow.SetRotation, arrow, -math.pi / 2)
    local send = CreateFrame("Button", nil, form); send:SetHeight(36)
    send:SetPoint("BOTTOMLEFT", 40, 14); send:SetPoint("BOTTOMRIGHT", -40, 14)
    local sface = send:CreateTexture(nil, "BACKGROUND"); sface:SetTexture(Art.Tex("ld_btn_gold")); sface:SetAllPoints()
    local shl = send:CreateTexture(nil, "HIGHLIGHT"); shl:SetColorTexture(1, 0.95, 0.8, 0.1); shl:SetPoint("TOPLEFT", 4, -4); shl:SetPoint("BOTTOMRIGHT", -4, 4)
    local sl = T(send, 17, { 0.98, 0.94, 0.85 }, "serif"); sl:SetPoint("CENTER"); sl:SetJustifyH("CENTER"); sl:SetText("Send Order")

    -- Who gets it: anyone who knows the recipe, or one of its crafters.
    local menu = CreateFrame("Frame", "GuildOSCraftSendToMenu", UIParent, "UIDropDownMenuTemplate")
    local function openMenu()
        local r = d.recipe
        if not r then return end
        UIDropDownMenu_Initialize(menu, function(_, level)
            local info = UIDropDownMenu_CreateInfo()
            info.text, info.checked, info.func = "Anyone who knows", d.toKey == nil, function() d.toKey = nil; d:Paint() end
            UIDropDownMenu_AddButton(info, level)
            for i, c in ipairs(r.crafters or {}) do
                if i > 25 then break end
                if c.key ~= Orders():MyKey() then
                    info = UIDropDownMenu_CreateInfo()
                    info.text = (c.name or nameOf(c.key)) .. (c.online and "  |cff4fd34fonline|r" or "")
                    info.checked = d.toKey == c.key
                    local key = c.key
                    info.func = function() d.toKey = key; d:Paint() end
                    UIDropDownMenu_AddButton(info, level)
                end
            end
        end, "MENU")
        ToggleDropDownMenu(1, nil, menu, sendTo, 0, 0)
    end
    sendTo:SetScript("OnClick", openMenu)

    d.qty, d.mode = 1, "mats"
    function d:Paint()
        local r = self.recipe
        local O = Orders()
        for _, x in ipairs(detailParts) do x:SetShown(r ~= nil) end
        empty1:SetShown(r == nil)
        form:SetShown(r ~= nil and r.item ~= nil)
        empty2:SetShown(not (r and r.item))
        empty2:SetText(r and "This one makes no item to hand over, so it cannot be ordered: whisper a crafter instead."
            or "Pick a recipe, then choose how many, whose materials, a tip and who makes it.")
        if not r then return end
        icon:SetTexture(r.icon or QUESTION)
        local quality
        if r.item then quality = select(3, itemInfo(r.item)) end
        local qc = (GuildOS.QualityColors and GuildOS.QualityColors[quality or 1]) or { r = 1, g = 1, b = 1 }
        name:SetText(r.name or (r.item and itemInfo(r.item)) or "")
        name:SetTextColor(qc.r, qc.g, qc.b)
        req:SetText(r.requires and ("|cfffacc6bRequires:|r " .. r.requires) or "")
        learned:SetText(r.learned and ("|cfffacc6bLearned:|r " .. r.learned) or "")
        local crafts = math.ceil(self.qty / O:Yield(r.item))
        local rg = r.item and O:Reagents(r.item) or {}
        local shown = math.min(#rg, #mats)
        for i, m in ipairs(mats) do
            local x = rg[i]
            m.icon:SetShown(x ~= nil); m.name:SetShown(x ~= nil); m.have:SetShown(x ~= nil)
            if x then
                local need = x.count * crafts
                local have = GuildOS.Compat.GetItemCount(x.itemID) or 0
                local nm, _, _, tx = itemInfo(x.itemID)
                m.icon:SetTexture(tx or QUESTION)
                m.name:SetText(string.format("%s (%d)", nm or ("item:" .. x.itemID), need))
                m.have:SetText(string.format("%d / %d", have, need))
                local col = (self.mode == "own" and { 0.55, 0.53, 0.50 }) or (have >= need and { 0.45, 0.85, 0.40 }) or { 0.90, 0.40, 0.33 }
                m.have:SetTextColor(col[1], col[2], col[3])
            end
        end
        local y = -142 - shown * 30
        matNote:ClearAllPoints(); matNote:SetPoint("TOPLEFT", 16, y - 2); matNote:SetPoint("RIGHT", card1, "RIGHT", -16, 0)
        if #rg == 0 then
            matNote:SetText("The materials show once a crafter accepts: they tell what it takes.")
        else
            matNote:SetText(string.format("Makes %d per craft", O:Yield(r.item)))
        end
        y = y - 22
        whoHead:ClearAllPoints(); whoHead:SetPoint("TOPLEFT", 16, y - 4)
        who:ClearAllPoints(); who:SetPoint("TOPLEFT", whoHead, "BOTTOMLEFT", 0, -4); who:SetPoint("RIGHT", card1, "RIGHT", -16, 0)
        local list = r.crafters or {}
        curList = list
        viewAll:SetShown(#list > 0)
        if #list == 0 then
            who:SetText("|cffe0705aNobody in the guild crafts this yet.|r")
        else
            -- Every crafter who is online, in their class colour; the ones offline are counted, not listed (1.52.16).
            -- With nobody online, the first three stand in grey so the line is never empty.
            local on, off = {}, {}
            for _, c in ipairs(list) do if c.online then on[#on + 1] = c else off[#off + 1] = c end end
            local function tag(c)
                local cc = c.online and classColor(c.key) or { r = 0.55, g = 0.53, b = 0.50 }
                return string.format("|cff%02x%02x%02x%s|r", cc.r * 255, cc.g * 255, cc.b * 255, c.name or nameOf(c.key))
            end
            local parts = {}
            if #on > 0 then
                for _, c in ipairs(on) do parts[#parts + 1] = tag(c) end
            else
                for i = 1, math.min(3, #off) do parts[#parts + 1] = tag(off[i]) end
            end
            local online = #on
            local text = table.concat(parts, ", ")
            if #on > 0 and #off > 0 then text = text .. string.format(", +%d offline", #off)
            elseif #on == 0 and #off > 3 then text = text .. string.format(", +%d more", #off - 3) end
            who:SetText(text .. string.format("  |cff8f8a80(%d online)|r", online))
        end
        -- The order
        qtyText:SetText(tostring(self.qty))
        modeMats:SetChecked(self.mode == "mats")
        modeOwn:SetChecked(self.mode == "own")
        sendTo.label:SetText(self.toKey and nameOf(self.toKey) or "Anyone who knows")
        local orderable = r.item ~= nil and (#list > 0 or self.toKey ~= nil)
        send:SetEnabled(orderable); send:SetAlpha(orderable and 1 or 0.45)
    end
    plus:SetScript("OnClick", function() d.qty = math.min(Orders().MAX_N, d.qty + 1); d:Paint() end)
    minus:SetScript("OnClick", function() d.qty = math.max(1, d.qty - 1); d:Paint() end)
    modeMats:SetScript("OnClick", function() d.mode = "mats"; d:Paint() end)
    modeOwn:SetScript("OnClick", function() d.mode = "own"; d:Paint() end)
    send:SetScript("OnClick", function()
        local r = d.recipe
        if not (r and r.item) then return end
        local o, why = Orders():Place(r.item, {
            n = d.qty, mode = d.mode, tip = (tonumber(tipBox:GetText()) or 0) * 10000, to = d.toKey,
        })
        if not o then GuildOS:Print(why or L["The order could not be placed."]); return end
        GuildOS:Print(string.format(L["Order sent: %s. You will hear when a crafter accepts."], Orders().ItemText(o.item)))
        tipBox:SetText("")
        d.qty, d.toKey = 1, nil
        d:Paint()
        if d.onSent then d.onSent(o) end
    end)
    send:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Send Order", 1, 0.82, 0.2)
        GameTooltip:AddLine("Goes to the guild's crafters of this recipe, or to the one you chose. You hear when one accepts.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    send:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function d:SetRecipe(recipe, toKey, fresh)
        if not recipe then self.recipe = nil; self:Paint(); return end
        if fresh or not (self.recipe and self.recipe.id == recipe.id) then
            self.qty, self.mode = 1, "mats"
            tipBox:SetText("")
            self.toKey = toKey
        end
        self.recipe = recipe
        self:Paint()
    end
    d:Paint()
    return d
end

function GuildOS:CreateCraftsTabArt(container, win)
    local Art = GuildOS.Art
    local host = CreateFrame("Frame", nil, container)
    host:SetPoint("TOPLEFT"); host:SetPoint("BOTTOMRIGHT", -(ART_COL_W + 8), 0)
    local col = CreateFrame("Frame", nil, container)
    col:SetPoint("TOPRIGHT", -14, -10); col:SetPoint("BOTTOMRIGHT", -14, 12); col:SetWidth(ART_COL_W - 12)

    local panel
    if GuildOS.CreateProfessionsPanel then
        panel = GuildOS:CreateProfessionsPanel(host, win)
    else
        panel = GuildOS:CreateRecipesPanel(host, win)
    end

    -- The Recipes · Crafters switch (and Find a Crafter) on the column's top, in a frame of their own.
    local top = Art.Ornate(col, 24); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(56)
    local c1 = artCard(col, "Recipe Details"); c1:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8); c1:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -8); c1:SetHeight(330)
    local c2 = artCard(col, "Place an Order"); c2:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 0, -8); c2:SetPoint("TOPRIGHT", c1, "BOTTOMRIGHT", 0, -8); c2:SetHeight(258)
    local c3 = artCard(col, "Orders"); c3:SetPoint("TOPLEFT", c2, "BOTTOMLEFT", 0, -8); c3:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", 0, 0)

    if panel and panel.tabRecipes then
        local function tab(t, w, x)
            t:SetParent(top); t:ClearAllPoints(); t:SetPoint("RIGHT", top, "RIGHT", x, 0)
            t:SetSize(w, 38); t:SetFrameLevel(top:GetFrameLevel() + 2)
            local lb = t.label or t.text
            local face = t:CreateTexture(nil, "ARTWORK", nil, 6); face:SetAllPoints(); t.artFace = face
            if lb then Art.RefFont(lb, 17); if lb.SetDrawLayer then lb:SetDrawLayer("OVERLAY", 7) end end
            pcall(function() t:SetBackdropColor(0, 0, 0, 0); t:SetBackdropBorderColor(0, 0, 0, 0) end)
            for _, reg in ipairs({ t:GetRegions() }) do
                if reg ~= face and reg ~= lb and reg.GetObjectType and reg:GetObjectType() == "Texture" then reg:SetAlpha(0) end
            end
        end
        tab(panel.tabCrafters, 108, -12)
        tab(panel.tabRecipes, 108, -126)
        local f = panel.finderBtn
        if f then
            f:SetParent(top); f:ClearAllPoints(); f:SetPoint("LEFT", top, "LEFT", 12, 0); f:SetSize(150, 34)
            f:SetFrameLevel(top:GetFrameLevel() + 2)
            Art.Face(f, "ld_btn_dark", 15)
        end
        local function paint()
            for _, t in ipairs({ panel.tabRecipes, panel.tabCrafters }) do
                local on = (t == panel.tabRecipes) == (panel.state and panel.state.mode == "recipes")
                t.artFace:SetTexture(Art.Tex(on and "cr_tab_on" or "cr_tab_off"))
                local lb = t.label or t.text
                if lb then lb:SetTextColor(on and 1 or 0.93, on and 0.97 or 0.90, on and 0.88 or 0.83); lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 0.9) end
            end
        end
        panel.tabRecipes:HookScript("OnClick", paint); panel.tabCrafters:HookScript("OnClick", paint)
        hooksecurefunc(panel, "Refresh", paint)
        paint()
    end

    local detail = GuildOS:CreateCraftDetailArt(c1, c2)
    if panel then panel.artDetail = detail end
    local queue = GuildOS.CraftOrders and GuildOS:CreateOrderQueue(c3, true)
    if queue then queue:SetFrameLevel(c3:GetFrameLevel() + 2) end
    detail.onSent = function()
        if queue then queue:Select("mine") end
    end

    if GuildOS.CraftOrders then
        GuildOS.CraftOrders.uiRefresh = function()
            GuildOS:RefreshCraftOrderBars()
            GuildOS:PaintCraftsBadge()
            if not container:IsVisible() then return end
            GuildOS:Coalesce("craftorders.ui", 0.3, function()
                if queue and queue:IsVisible() then GuildOS:SafeCall(queue.Draw, queue) end
                if panel and panel.Refresh then GuildOS:SafeCall(panel.Refresh, panel) end
            end)
        end
    end
    container:HookScript("OnShow", function()
        if queue then GuildOS:SafeCall(queue.Draw, queue) end
        if panel and panel.PaintDetail then GuildOS:SafeCall(panel.PaintDetail, panel) end
    end)
    container.SelectSub = function(sub) if queue then queue:Select(sub) end end
    container.panel, container.queue, container.dock = panel, queue, col
    container.LayoutCrafts = function() end
    GuildOS.craftsTab = container
    return panel
end
