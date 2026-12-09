----------------------------------------------------------------------
-- Guild OS - Guild bank window (issue #380)
-- The Bank tab: Inventory · Tabs · Ledger · Needs · Requests, and the bar the addon docks under the
-- game's own guild bank while it is open. Visual layer only: what the bank holds, its ledger, needs
-- and requests come from GuildOS.GuildBank, and every change goes through it.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local SUB_H     = 28    -- the sub-tab bar
local GAP       = tonumber(UI.GAP) or 8
local GUTTER    = tonumber(UI.SCROLL_GUTTER) or 12
local ROW_H     = 26    -- a list row
local HEAD_H    = 22    -- a list's column header
local CHIP_W    = 150   -- a metric chip's slot
local CHIP_H    = 52
local FIELD_H   = 22
local ICON      = 18    -- an item's icon in a list
local SLOT_MAX  = 40    -- a slot of the tab grid, at most
local SLOT_MIN  = 24
local SLOT_GAP  = 2
local GRID_COLS = 14    -- the game draws a tab 14 slots across (7 columns of two)
local GRID_ROWS = 7
local SIDE_W    = 280   -- the ledger's side column
local SIDE_MIN  = 760   -- under this width the ledger's side column goes
local WHERE_MIN = 640   -- under this width the inventory's "where" column goes
local CHART_H   = 60
local CHART_DAYS = 30
local TOP_N     = 8     -- contributors shown
local BAR_H     = 30    -- the bar over the game's bank
local BAR_W     = 640   -- its width when it is not the bank's
local ANNOUNCE_MAX = 240  -- characters of one guild chat line

local function Bank() return GuildOS.GuildBank end

----------------------------------------------------------------------
-- Small pieces
----------------------------------------------------------------------
-- A palette colour as a chat escape, for a colour inside one line of text.
local function hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

local function money(copper)
    copper = tonumber(copper) or 0
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    if g > 0 then return string.format("%d%sg|r %d%ss|r", g, hex(C.gold), s, hex(C.textSoft)) end
    return string.format("%d%ss|r", s, hex(C.textSoft))
end

local function qualityColor(q)
    local qc = GuildOS.QualityColors and GuildOS.QualityColors[q or 1]
    return qc or C.text
end

-- A name as the guild says it: the realm only when it is not mine.
local function shortName(name)
    if type(name) ~= "string" then return "?" end
    return (Ambiguate and Ambiguate(name, "guild")) or name
end

local function classColor(name)
    local class = Bank():ClassOf(name)
    return (class and GuildOS.ClassColors[class:upper()]) or C.text
end

-- The tooltip of an item, from its link string or id.
local function showItemTooltip(owner, id, l)
    if not (id or l) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(l or ("item:" .. id))
    GameTooltip:Show()
end

-- Shift-click puts the item's link in the chat box, as anywhere in the game.
local function linkToChat(id, l)
    local link = Bank():LinkOf(id, l)
    if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
end

-- The fields a shift-clicked item lands in while they have the focus.
local linkBoxes = {}
local linkHooked = false
local function acceptLinks(box)
    linkBoxes[box] = true
    if linkHooked then return end
    linkHooked = true
    local function insert(link)
        if type(link) ~= "string" then return end
        for b in pairs(linkBoxes) do
            if b:IsVisible() and b:HasFocus() then b:SetText(link); return true end
        end
    end
    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function(link) if IsShiftKeyDown() then insert(link) end end)
    end
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", insert) end
end

local function fieldLabel(parent, text)
    local fs = UI:CreateText(parent, text, 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    return fs
end

-- A list with pooled rows over a FauxScrollFrame. `create(row)` builds a row once; `draw(row, item)`
-- paints it. list:SetData(items) redraws.
local listCount = 0
local function makeList(parent, rowH, create, draw)
    listCount = listCount + 1
    local name = "GuildOSBankList" .. listCount
    local list = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    list:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(list) })
    list:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
    list:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
    local scroll = CreateFrame("ScrollFrame", name, list, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -1)
    scroll:SetPoint("BOTTOMRIGHT", -2, 1)
    UI:SkinScrollBar(scroll, name)
    local rows, visible = {}, 0
    list.data = {}

    local function update()
        local offset = FauxScrollFrame_GetOffset(scroll)
        FauxScrollFrame_Update(scroll, #list.data, visible, rowH)
        for i = 1, visible do
            local row, item = rows[i], list.data[offset + i]
            if item then
                row.data = item
                GuildOS:SafeCall(draw, row, item, offset + i)
                row:Show()
            else
                row.data = nil
                row:Hide()
            end
        end
        if list.empty then list.empty:SetShown(#list.data == 0) end
    end
    list.Update = update

    local function size()
        local h = list:GetHeight() or 0
        local n = math.max(1, math.floor((h - 2) / rowH))
        for i = #rows + 1, n do
            local row = CreateFrame("Button", nil, list)
            row:SetHeight(rowH)
            row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * rowH)
            row:SetPoint("TOPRIGHT", -GUTTER, -1 - (i - 1) * rowH)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local hl = row:CreateTexture(nil, "BACKGROUND")
            hl:SetAllPoints()
            hl:SetColorTexture(C.panel.r, C.panel.g, C.panel.b, 1)
            hl:Hide()
            row.hl = hl
            row:HookScript("OnEnter", function(self) self.hl:Show() end)
            row:HookScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
            local rule = row:CreateTexture(nil, "BORDER")
            rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT")
            UI:Hairline(rule)
            rule:SetColorTexture(C.panel.r, C.panel.g, C.panel.b, 1)
            create(row)
            rows[i] = row
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        visible = n
        update()
    end
    list:SetScript("OnSizeChanged", size)
    list:HookScript("OnShow", size)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, rowH, update)
    end)
    function list:SetData(items)
        self.data = items or {}
        update()
    end
    function list:SetEmptyText(text)
        if not self.empty then
            self.empty = UI:CreateText(self, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            self.empty:SetPoint("TOPLEFT", 12, -14)
            self.empty:SetPoint("RIGHT", -12, 0)
            self.empty:SetJustifyH("LEFT")
        end
        self.empty:SetText(text)
    end
    return list
end

-- An item's icon and name in a row: row.icon, row.name.
local function itemCell(row, x)
    row.icon = UI:CreateIcon(row, ICON)
    row.icon:SetPoint("LEFT", x or 6, 0)
    row.name = UI:CreateText(row, "", 12)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
end

local function paintItem(row, id, l, suffix)
    local info = Bank():ItemInfo(id, l)
    row.icon.icon:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    UI:SetIconQuality(row.icon, info.quality or 1)
    local qc = qualityColor(info.quality)
    row.name:SetText((info.name or ("item:" .. tostring(id))) .. (suffix or ""))
    row.name:SetTextColor(qc.r, qc.g, qc.b)
    return info
end

local function headerText(parent, text, x, justify)
    local fs = UI:CreateHeaderText(parent, text, 10)
    fs:SetPoint("LEFT", x, 0)
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

-- A row of chip buttons, one chosen: opts = { { key, label } }, onPick(key). Returns the bar and its
-- Select(key).
local function chipBar(parent, opts, onPick, width)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(FIELD_H)
    local buttons, prev = {}, nil
    for _, o in ipairs(opts) do
        local b = UI:CreateButton(bar, o[2], width or 60, FIELD_H)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", 0, 0) end
        b.key = o[1]
        b:SetScript("OnClick", function() bar.Select(o[1]); onPick(o[1]) end)
        buttons[#buttons + 1] = b
        prev = b
    end
    function bar.Select(key)
        for _, b in ipairs(buttons) do UI:SetSelected(b, b.key == key) end
    end
    bar.buttons = buttons
    bar.last = prev
    return bar
end

local function emptyBankText()
    return L["Nobody with OutlawOS has opened the guild bank yet. Open it once and every member sees it here."]
end

----------------------------------------------------------------------
-- Inventory
----------------------------------------------------------------------
local GROUP_LABEL = {
    consumable = "Consumables", trade = "Trade goods", enhance = "Gems and enhancements",
    recipe = "Recipes", gear = "Equipment", bags = "Bags and ammo", other = "Other",
}

local function buildInventory(p, panel)
    local B = Bank()
    local st = { query = "", sort = "cat", group = "all" }

    local chips = {}
    local captions = { L["Gold"], L["Items"], L["Free slots"], L["Last read"] }
    for i, cap in ipairs(captions) do
        local chip = UI:CreateMetricChip(p, "—", cap)
        chip:SetPoint("TOPLEFT", (i - 1) * (CHIP_W + 16), -GAP)
        chip:SetWidth(CHIP_W)
        chips[i] = chip
    end

    local search = UI:CreateInput(p, 200, FIELD_H, { placeholder = L["Search items…"], max = 60 })
    search:SetPoint("TOPLEFT", 0, -(GAP + CHIP_H + GAP))
    local sortDD = UI:CreateDropdown(p, 150, FIELD_H)
    sortDD:SetPoint("LEFT", search, "RIGHT", 8, 0)
    sortDD:SetOptions({
        { value = "cat", text = L["By category"] }, { value = "name", text = L["By name"] },
        { value = "count", text = L["By quantity"] }, { value = "quality", text = L["By quality"] },
    })
    sortDD:SetValue("cat")
    local groupDD = UI:CreateDropdown(p, 180, FIELD_H)
    groupDD:SetPoint("LEFT", sortDD, "RIGHT", 8, 0)
    local gopts = { { value = "all", text = L["All categories"] } }
    for _, g in ipairs(GuildOS.GuildBankPlan.GROUPS) do gopts[#gopts + 1] = { value = g, text = L[GROUP_LABEL[g]] } end
    groupDD:SetOptions(gopts)
    groupDD:SetValue("all")

    local head = UI:CreateTableHeader(p, HEAD_H)
    head:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -GAP)
    head:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    headerText(head, L["ITEM"], 32)
    local hTotal = UI:CreateHeaderText(head, L["TOTAL"], 10)
    local hWhere = UI:CreateHeaderText(head, L["WHERE"], 10)
    local hNeed = UI:CreateHeaderText(head, L["NEED"], 10)

    local hint = UI:CreateText(p, L["Shift-click: link in chat · Right-click: ask the officers · Alt-click (officer): set a need"], 11,
        C.label.r, C.label.g, C.label.b)
    hint:SetPoint("BOTTOMLEFT", 0, 4)
    local countText = UI:CreateText(p, "", 11, C.label.r, C.label.g, C.label.b)
    countText:SetPoint("BOTTOMRIGHT", -GAP, 4)

    local NEED_W, WHERE_W, TOTAL_W = 150, 230, 60
    local showWhere = true
    local list = makeList(p, ROW_H, function(row)
        itemCell(row, 8)
        row.group = UI:CreateHeaderText(row, "", 10)
        row.group:SetPoint("BOTTOMLEFT", 8, 4)
        row.total = UI:CreateText(row, "", 11)
        GuildOS:ApplyFont(row.total, 11, "tableNum")
        row.total:SetJustifyH("RIGHT")
        row.total:SetWidth(TOTAL_W)
        row.where = UI:CreateText(row, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        row.where:SetJustifyH("LEFT")
        row.where:SetWordWrap(false)
        row.where:SetWidth(WHERE_W)
        row.bar = UI:CreateProgressBar(row, 60, 6)
        row.need = UI:CreateText(row, "", 10)
        row.need:SetJustifyH("LEFT")
        row:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.data and not self.data.header then showItemTooltip(self, self.data.id, self.data.l) end
        end)
        row:SetScript("OnClick", function(self, button)
            local it = self.data
            if not it or it.header then return end
            if IsShiftKeyDown() then linkToChat(it.id, it.l)
            elseif IsAltKeyDown() and GuildOS:IsOfficer() then panel.Prefill("needs", it.id)
            elseif button == "RightButton" then panel.Prefill("requests", it.id) end
        end)
        row.Layout = function(self)
            self.need:ClearAllPoints()
            self.bar:ClearAllPoints()
            self.bar:SetPoint("RIGHT", -(NEED_W - 60), 0)
            self.need:SetPoint("LEFT", self.bar, "RIGHT", 6, 0)
            self.where:ClearAllPoints()
            self.where:SetPoint("RIGHT", -(NEED_W + 10), 0)
            self.where:SetShown(showWhere)
            self.total:ClearAllPoints()
            self.total:SetPoint("RIGHT", -(NEED_W + 10 + (showWhere and (WHERE_W + 10) or 0)), 0)
            self.name:SetPoint("RIGHT", self.total, "LEFT", -10, 0)
        end
        row:Layout()
    end, function(row, it)
        local isHead = it.header and true or false
        row.group:SetShown(isHead)
        row.icon:SetShown(not isHead)
        row.name:SetShown(not isHead)
        row.total:SetShown(not isHead)
        row.where:SetShown(not isHead and showWhere)
        if isHead then
            row.group:SetText(it.label)
            row.bar:Hide(); row.need:Hide()
            return
        end
        if row.layoutWhere ~= showWhere then row.layoutWhere = showWhere; row:Layout() end
        paintItem(row, it.id, it.l)
        row.total:SetText(tostring(it.total))
        local parts, tabs = {}, {}
        for tab in pairs(it.tabs) do tabs[#tabs + 1] = tab end
        table.sort(tabs)
        for _, tab in ipairs(tabs) do parts[#parts + 1] = string.format(L["Tab %d: %d"], tab, it.tabs[tab]) end
        row.where:SetText(table.concat(parts, "  "))
        local need = B:NeedOf(it.id)
        row.bar:SetShown(need ~= nil)
        row.need:SetShown(need ~= nil)
        if need then
            local have = B:CountOf(it.id)
            row.bar:SetProgress(have / need)
            local col = have >= need and C.ok or (have / need >= 0.6 and C.warn or C.danger)
            row.need:SetText(have >= need and L["met"] or string.format(L["%d short"], need - have))
            row.need:SetTextColor(col.r, col.g, col.b)
        end
    end)
    list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -GAP, 22)
    list:SetEmptyText(emptyBankText())

    local function rebuild()
        local index = B:Index()
        local q = st.query:lower()
        local items = {}
        for _, e in ipairs(index.list) do
            local info = B:ItemInfo(e.id, e.l)
            local group = GuildOS.GuildBankPlan.GroupOf(info.classID)
            if (st.group == "all" or st.group == group) and (q == "" or (info.name and info.name:lower():find(q, 1, true))) then
                items[#items + 1] = { id = e.id, l = e.l, total = e.total, tabs = e.tabs, info = info, group = group,
                    rank = (B:RankOf(e.id, e.l)) }
            end
        end
        local sorters = {
            cat = function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.total > b.total end,
            name = function(a, b) return (a.info.name or "~") < (b.info.name or "~") end,
            count = function(a, b) if a.total ~= b.total then return a.total > b.total end return a.rank < b.rank end,
            quality = function(a, b)
                local qa, qb = a.info.quality or 0, b.info.quality or 0
                if qa ~= qb then return qa > qb end
                return a.rank < b.rank
            end,
        }
        table.sort(items, sorters[st.sort])
        local out = items
        if st.sort == "cat" and #items > 0 then
            out = {}
            local counts = {}
            for _, it in ipairs(items) do counts[it.group] = (counts[it.group] or 0) + 1 end
            local last
            for _, it in ipairs(items) do
                if it.group ~= last then
                    last = it.group
                    out[#out + 1] = { header = true, label = string.format("%s · %d", L[GROUP_LABEL[it.group]]:upper(), counts[it.group]) }
                end
                out[#out + 1] = it
            end
        end
        list:SetData(out)
        countText:SetText(string.format(L["%d of %d items"], #items, #index.list))

        local db = B:Store()
        chips[1]:SetValue(db.moneyNow and money(db.moneyNow) or "—")
        local total = 0
        for _, e in ipairs(index.list) do total = total + e.total end
        chips[2]:SetValue(tostring(total))
        local used, slots = B:Fill()
        chips[3]:SetValue(slots > 0 and string.format("%d / %d", slots - used, slots) or "—")
        local ts, by = B:Newest()
        chips[4]:SetValue(ts > 0 and GuildOS:TimeAgo(ts) or "—")
        chips[4].label:SetText(by and string.format(L["Read by %s"], by) or L["Last read"])
    end
    p.Draw = rebuild

    search:HookScript("OnTextChanged", function(self) st.query = self:GetText() or ""; rebuild() end)
    sortDD.onSelect = function(_, v) st.sort = v; rebuild() end
    groupDD.onSelect = function(_, v) st.group = v; rebuild() end

    UI:MakeResponsive(p, function(_, w)
        showWhere = w >= WHERE_MIN
        hWhere:SetShown(showWhere)
        hNeed:ClearAllPoints(); hNeed:SetPoint("LEFT", head, "RIGHT", -(NEED_W + GUTTER), 0)
        hWhere:ClearAllPoints(); hWhere:SetPoint("LEFT", head, "RIGHT", -(NEED_W + 10 + WHERE_W + GUTTER), 0)
        hTotal:ClearAllPoints()
        hTotal:SetPoint("RIGHT", head, "RIGHT", -(NEED_W + 10 + (showWhere and (WHERE_W + 10) or 0) + GUTTER), 0)
        list:Update()
    end)
end

----------------------------------------------------------------------
-- Tabs
----------------------------------------------------------------------
local function slotPosition(i)
    local col = math.floor((i - 1) / GuildOS.Compat.GUILD_BANK_PER_COLUMN)
    local b = (i - 1) % GuildOS.Compat.GUILD_BANK_PER_COLUMN
    return col * 2 + (b >= GRID_ROWS and 1 or 0), b % GRID_ROWS
end

local function buildTabs(p)
    local B = Bank()
    local st = { tab = 1, organized = false }

    local side = CreateFrame("Frame", nil, p)
    side:SetPoint("TOPLEFT", 0, -GAP)
    side:SetPoint("BOTTOMLEFT", 0, GAP)
    side:SetWidth(190)
    local sideTitle = UI:CreateHeaderText(side, L["BANK TABS"], 10)
    sideTitle:SetPoint("TOPLEFT", 0, 0)
    local tabButtons = {}
    for tab = 1, 8 do
        local b = UI:CreateButton(side, "", 190, 30)
        b:SetPoint("TOPLEFT", 0, -16 - (tab - 1) * 34)
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", 34, 0)
        b.label:SetPoint("RIGHT", -44, 0)
        b.label:SetJustifyH("LEFT")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(20, 20)
        b.icon:SetPoint("LEFT", 7, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.fill = UI:CreateText(b, "", 10, C.label.r, C.label.g, C.label.b)
        GuildOS:ApplyFont(b.fill, 10, "tableNum")
        b.fill:SetPoint("RIGHT", -8, 0)
        b:SetScript("OnClick", function() st.tab = tab; p.Draw() end)
        tabButtons[tab] = b
    end
    local perm = UI:CreateText(side, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    perm:SetPoint("BOTTOMLEFT", 0, 0)
    perm:SetPoint("RIGHT", side, "RIGHT", 0, 0)
    perm:SetJustifyH("LEFT")

    local main = CreateFrame("Frame", nil, p)
    main:SetPoint("TOPLEFT", side, "TOPRIGHT", 16, 0)
    main:SetPoint("BOTTOMRIGHT", -GAP, GAP)
    local title = UI:CreateSectionTitle(main, "", true)
    title:SetPoint("TOPLEFT", 0, 0)
    local fillText = UI:CreateText(main, "", 11, C.label.r, C.label.g, C.label.b)
    fillText:SetPoint("LEFT", title, "RIGHT", 10, 0)
    local orgBtn = UI:CreateButton(main, L["Organized"], 96, FIELD_H)
    orgBtn:SetPoint("TOPRIGHT", 0, 2)
    local asBtn = UI:CreateButton(main, L["As it is"], 96, FIELD_H)
    asBtn:SetPoint("RIGHT", orgBtn, "LEFT", -4, 0)
    asBtn:SetScript("OnClick", function() st.organized = false; p.Draw() end)
    orgBtn:SetScript("OnClick", function() st.organized = true; p.Draw() end)
    -- What the two views mean, for anyone who does not know the difference.
    local function explain(btn, head, text)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(head)
            GameTooltip:AddLine(text, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    explain(asBtn, L["As it is"], L["The tab as it stands now, slot by slot."])
    explain(orgBtn, L["Organized"], L["The tab as an organize run would leave it. Nothing moves until you press Organize at the bank."])

    local grid = CreateFrame("Frame", nil, main)
    grid:SetPoint("TOPLEFT", 0, -32)
    local cells = {}
    for i = 1, GRID_COLS * GRID_ROWS do
        local cell = CreateFrame("Button", nil, grid, "BackdropTemplate")
        cell:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(cell) })
        cell:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
        cell:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
        cell.tex = cell:CreateTexture(nil, "ARTWORK")
        cell.tex:SetPoint("TOPLEFT", 2, -2)
        cell.tex:SetPoint("BOTTOMRIGHT", -2, 2)
        cell.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        cell.count = UI:CreateText(cell, "", 10)
        GuildOS:ApplyFont(cell.count, 10, "tableNum")
        cell.count:SetPoint("BOTTOMRIGHT", -2, 2)
        cell:SetScript("OnEnter", function(self) if self.slot then showItemTooltip(self, self.slot.id, self.slot.l) end end)
        cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cell:SetScript("OnClick", function(self) if self.slot and IsShiftKeyDown() then linkToChat(self.slot.id, self.slot.l) end end)
        cells[i] = cell
    end

    local strip = CreateFrame("Frame", nil, main, "BackdropTemplate")
    strip:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(strip) })
    strip:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
    strip:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
    strip:SetHeight(64)
    strip:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", 0, -GAP * 2)
    strip:SetPoint("RIGHT", main, "RIGHT", 0, 0)
    local movesChip = UI:CreateMetricChip(strip, "0", L["Moves"])
    movesChip:SetPoint("TOPLEFT", 12, -8)
    movesChip:SetWidth(80)
    local freedChip = UI:CreateMetricChip(strip, "0", L["Slots freed"])
    freedChip:SetPoint("TOPLEFT", 108, -8)
    freedChip:SetWidth(90)
    local organize = UI:CreateButton(strip, L["Organize at the bank"], 170, 28)
    UI:SetButtonVariant(organize, "primary")
    organize:SetPoint("RIGHT", -12, 0)
    organize:SetScript("OnClick", function() B:StartSort(st.tab) end)
    local stop = UI:CreateButton(strip, L["Stop"], 70, 28)
    stop:SetPoint("RIGHT", organize, "LEFT", -6, 0)
    stop:SetScript("OnClick", function() B:StopSort("cancel") end)
    local note = UI:CreateText(strip, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    note:SetPoint("LEFT", 216, 0)
    note:SetPoint("RIGHT", stop, "LEFT", -12, 0)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    local progress = UI:CreateProgressBar(strip, 100, 6)
    progress:SetPoint("BOTTOMLEFT", 216, 8)
    progress:SetPoint("RIGHT", stop, "LEFT", -12, 0)
    local empty = UI:CreateText(main, emptyBankText(), 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:SetPoint("TOPLEFT", 0, -36)
    empty:SetPoint("RIGHT", main, "RIGHT", 0, 0)
    empty:SetJustifyH("LEFT")

    local cellSize = SLOT_MAX
    local function layoutGrid()
        grid:SetSize(GRID_COLS * (cellSize + SLOT_GAP), GRID_ROWS * (cellSize + SLOT_GAP))
        for i, cell in ipairs(cells) do
            local x, y = slotPosition(i)
            cell:SetSize(cellSize, cellSize)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", x * (cellSize + SLOT_GAP), -y * (cellSize + SLOT_GAP))
        end
    end
    layoutGrid()

    p.Draw = function()
        local db = B:Store()
        local count = math.max(db.numTabs or 0, 0)
        for tab in pairs(db.tabs) do count = math.max(count, tab) end
        if not db.tabs[st.tab] then
            for tab = 1, count do if db.tabs[tab] then st.tab = tab; break end end
        end
        for tab, b in ipairs(tabButtons) do
            local t = db.tabs[tab]
            b:SetShown(tab <= count)
            b.label:SetText(string.format("%d  %s", tab, (t and t.name) or L["Not seen yet"]))
            b.icon:SetTexture(t and t.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local used = 0
            if t then for _ in pairs(t.slots or {}) do used = used + 1 end end
            b.fill:SetText(t and string.format("%d/98", used) or "")
            UI:SetSelected(b, tab == st.tab)
        end
        UI:SetSelected(asBtn, not st.organized)
        UI:SetSelected(orgBtn, st.organized)

        local t = db.tabs[st.tab]
        empty:SetShown(t == nil)
        grid:SetShown(t ~= nil)
        strip:SetShown(t ~= nil)
        if not t then title:SetText(L["Bank"]); fillText:SetText(""); perm:SetText(""); return end
        local preview, moves, full = B:Preview(st.tab)
        local shown = st.organized and preview or t.slots
        local used, after = 0, #preview
        for _ in pairs(t.slots) do used = used + 1 end
        local free = 98 - used
        title:SetText(string.format("%d · %s · %s", st.tab, t.name or "", string.format(L["%d free"], free)))
        local line = string.format(L["%d of 98 slots · read by %s %s"], st.organized and after or used, t.by or "?", GuildOS:TimeAgo(t.ts))
        -- Warn while there is still room to act: a deposit that fills the tab is the game's, not ours.
        if free <= 5 then line = line .. "  |cffFF8800" .. string.format(L["Almost full: %d free"], free) .. "|r" end
        fillText:SetText(line)
        for i, cell in ipairs(cells) do
            local s = shown[i]
            cell.slot = s
            if s then
                local info = B:ItemInfo(s.id, s.l)
                cell.tex:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                cell.tex:Show()
                local qc = qualityColor(info.quality)
                cell:SetBackdropBorderColor(qc.r, qc.g, qc.b, (info.quality or 1) > 1 and 1 or 0.35)
                cell.count:SetText(s.c > 1 and tostring(s.c) or "")
            else
                cell.tex:Hide()
                cell.count:SetText("")
                cell:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
            end
        end
        movesChip:SetValue(tostring(moves))
        freedChip:SetValue("+" .. tostring(math.max(0, used - after)))

        local run = B:SortState()
        local can, why = B:CanOrganize(st.tab)
        if run then
            organize:Disable()
            stop:Show()
            progress:Show()
            local total = math.max(1, run.total or 1)
            progress:SetProgress((run.moves or 0) / total)
            local text = string.format(L["Organizing tab %d: %d of about %d moves."], run.tab or st.tab, run.moves or 0, total)
            -- Time left, from the pace so far (once there is enough of it to mean something).
            local elapsed = run.started and (GetTime() - run.started) or 0
            if (run.moves or 0) >= 5 and elapsed > 0 and total > run.moves then
                local left = (total - run.moves) * elapsed / run.moves
                text = text .. "  " .. string.format(L["about %s left"], durationText(left))
            end
            note:SetText(text)
        else
            stop:Hide()
            progress:Hide()
            organize:SetEnabled(can and moves > 0)
            if full and moves == 0 then note:SetText(L["This tab is full: free one slot and it can be put in order."])
            elseif moves == 0 then note:SetText(L["This tab is already in order."])
            elseif can then note:SetText(L["Merges stacks and sorts by category, quality and name, one move at a time."])
            else note:SetText(why or "") end
        end
        if B:IsOpen() then
            local _, _, _, canDeposit, _, remaining = GuildOS.Compat.GuildBankTabInfo(st.tab)
            local limited = tonumber(remaining) ~= -1
            perm:SetText(string.format(L["Your rank: %s · %s"], canDeposit and L["deposits"] or L["no deposits"],
                not limited and L["withdraws without limit"]
                    or string.format(L["%s withdrawals left today"], tostring(remaining or 0))))
            -- A limit on withdrawals here stops an organize run: say so where the player looks.
            local warn = limited and C.warn or C.textSoft
            perm:SetTextColor(warn.r, warn.g, warn.b)
        else
            perm:SetText(L["At the bank, this shows what your rank may do here."])
        end
    end

    UI:MakeResponsive(p, function(_, w, h)
        local availW = w - 190 - 16 - GAP
        local availH = h - GAP * 2 - 32 - 64 - GAP * 2
        local size = math.floor(math.min((availW + SLOT_GAP) / GRID_COLS, (availH + SLOT_GAP) / GRID_ROWS)) - SLOT_GAP
        size = math.max(SLOT_MIN, math.min(SLOT_MAX, size))
        if size ~= cellSize then cellSize = size; layoutGrid() end
    end)
end

----------------------------------------------------------------------
-- Ledger
----------------------------------------------------------------------
local VERB = {
    d = { "deposited", "ok" }, w = { "withdrew", "danger" }, m = { "moved", "textSoft" },
    r = { "repairs", "warn" }, b = { "bought a tab", "warn" }, s = { "earned", "ok" },
}

local function buildLedger(p)
    local B = Bank()
    local st = { kind = "all", who = "", range = 30 }

    local filters = chipBar(p, {
        { "all", L["All"] }, { "d", L["Deposits"] }, { "w", L["Withdrawals"] }, { "m", L["Moves"] }, { "gold", L["Gold"] },
    }, function(k) st.kind = k; p.Draw() end)
    filters:SetPoint("TOPLEFT", 0, -GAP)
    filters:SetWidth(400)
    filters.Select("all")
    local who = UI:CreateInput(p, 150, FIELD_H, { placeholder = L["Member"], max = 40 })
    who:SetPoint("LEFT", filters.last, "RIGHT", 12, 0)
    who:HookScript("OnTextChanged", function(self) st.who = (self:GetText() or ""):lower(); p.Draw() end)

    local side = CreateFrame("Frame", nil, p)
    side:SetPoint("TOPRIGHT", -GAP, -GAP)
    side:SetPoint("BOTTOMRIGHT", -GAP, GAP)
    side:SetWidth(SIDE_W)

    local head = UI:CreateTableHeader(p, HEAD_H)
    head:SetPoint("TOPLEFT", 0, -(GAP + FIELD_H + GAP))
    head:SetPoint("RIGHT", side, "LEFT", -16, 0)
    local X = { when = 8, who = 76, verb = 190, item = 276 }
    headerText(head, L["WHEN"], X.when)
    headerText(head, L["WHO"], X.who)
    headerText(head, L["WHAT"], X.verb)
    headerText(head, L["ITEM"], X.item)
    local hQty = UI:CreateHeaderText(head, L["QTY"], 10)
    hQty:SetPoint("RIGHT", -(GUTTER + 52), 0)
    local hTab = UI:CreateHeaderText(head, L["TAB"], 10)
    hTab:SetPoint("RIGHT", -(GUTTER + 6), 0)

    local list = makeList(p, ROW_H, function(row)
        row.when = UI:CreateText(row, "", 11, C.label.r, C.label.g, C.label.b)
        GuildOS:ApplyFont(row.when, 11, "tableNum")
        row.when:SetPoint("LEFT", X.when, 0)
        row.who = UI:CreateText(row, "", 12)
        row.who:SetPoint("LEFT", X.who, 0)
        row.who:SetWidth(X.verb - X.who - 6)
        row.who:SetJustifyH("LEFT"); row.who:SetWordWrap(false)
        row.verb = UI:CreateText(row, "", 11)
        row.verb:SetPoint("LEFT", X.verb, 0)
        row.itemText = UI:CreateText(row, "", 12)
        row.itemText:SetPoint("LEFT", X.item, 0)
        row.itemText:SetPoint("RIGHT", -96, 0)
        row.itemText:SetJustifyH("LEFT"); row.itemText:SetWordWrap(false)
        row.qty = UI:CreateText(row, "", 11)
        GuildOS:ApplyFont(row.qty, 11, "tableNum")
        row.qty:SetPoint("RIGHT", -52, 0)
        row.tab = UI:CreateText(row, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        GuildOS:ApplyFont(row.tab, 11, "tableNum")
        row.tab:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.data and self.data.id then showItemTooltip(self, self.data.id) end
        end)
        row:SetScript("OnClick", function(self)
            if self.data and self.data.id and IsShiftKeyDown() then linkToChat(self.data.id) end
        end)
    end, function(row, e)
        row.when:SetText(GuildOS:TimeAgo(e.t))
        local cc = classColor(e.n)
        row.who:SetText(shortName(e.n))
        row.who:SetTextColor(cc.r, cc.g, cc.b)
        local v = VERB[e.ty] or VERB.m
        local vc = C[v[2]] or C.text
        row.verb:SetText(L[v[1]])
        row.verb:SetTextColor(vc.r, vc.g, vc.b)
        if e.k == 0 then
            row.itemText:SetText(money(e.g))
            row.itemText:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
            row.qty:SetText("")
            row.tab:SetText("—")
        else
            local info = B:ItemInfo(e.id)
            local qc = qualityColor(info.quality)
            row.itemText:SetText(info.name or (e.id and ("item:" .. e.id)) or "?")
            row.itemText:SetTextColor(qc.r, qc.g, qc.b)
            row.qty:SetText(tostring(e.c or ""))
            row.tab:SetText(e.ty == "m" and e.t2 and string.format("%d→%d", e.k, e.t2) or tostring(e.k))
        end
    end)
    list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    list:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -16, 0)
    list:SetEmptyText(L["No ledger lines yet. They are read each time someone with OutlawOS opens the bank."])

    -- Side: the bank's gold and who gave most.
    local goldTitle = UI:CreateSectionTitle(side, L["Bank gold"], true)
    goldTitle:SetPoint("TOPLEFT", 0, 0)
    local goldValue = UI:CreateText(side, "—", 20)
    GuildOS:ApplyFont(goldValue, 20, "metricValue")
    goldValue:SetPoint("TOPLEFT", goldTitle, "BOTTOMLEFT", 0, -8)
    local goldDelta = UI:CreateText(side, "", 11)
    goldDelta:SetPoint("LEFT", goldValue, "RIGHT", 10, 0)
    local chart = CreateFrame("Frame", nil, side)
    chart:SetPoint("TOPLEFT", goldValue, "BOTTOMLEFT", 0, -10)
    chart:SetSize(SIDE_W, CHART_H)
    local base = chart:CreateTexture(nil, "BORDER")
    base:SetPoint("BOTTOMLEFT"); base:SetPoint("BOTTOMRIGHT")
    UI:Hairline(base)
    base:SetColorTexture(C.line.r, C.line.g, C.line.b, 1)
    local bars = {}
    local barW = math.floor(SIDE_W / CHART_DAYS)
    for i = 1, CHART_DAYS do
        local bar = chart:CreateTexture(nil, "ARTWORK")
        bar:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.85)
        bar:SetWidth(math.max(1, barW - 2))
        bar:SetPoint("BOTTOMLEFT", (i - 1) * barW, 1)
        bars[i] = bar
    end
    local chartCap = UI:CreateText(side, L["Last 30 days, one bar a day"], 10, C.label.r, C.label.g, C.label.b)
    chartCap:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -4)

    local topTitle = UI:CreateSectionTitle(side, L["Top contributors"])
    topTitle:SetPoint("TOPLEFT", chartCap, "BOTTOMLEFT", 0, -28)
    -- 30 days, or everything the ledger still holds (it keeps the latest lines only).
    local range = chipBar(side, { { 30, L["30 days"] }, { "all", L["All time"] } },
        function(k) st.range = k; p.Draw() end, 80)
    range:SetPoint("TOPLEFT", topTitle, "BOTTOMLEFT", 0, -6)
    range:SetWidth(164)
    range.Select(st.range)
    local tops = {}
    for i = 1, TOP_N do
        local r = CreateFrame("Frame", nil, side)
        r:SetSize(SIDE_W, 36)
        r:SetPoint("TOPLEFT", range, "BOTTOMLEFT", 0, -8 - (i - 1) * 40)
        r.name = UI:CreateText(r, "", 12)
        r.name:SetPoint("TOPLEFT", 0, 0)
        -- Under the name, not beside it: a long name and its totals overlapped in the narrow column.
        r.what = UI:CreateText(r, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        GuildOS:ApplyFont(r.what, 10, "tableNum")
        r.what:SetPoint("TOPLEFT", 0, -16)
        r.bar = UI:CreateProgressBar(r, SIDE_W, 4)
        r.bar:SetPoint("BOTTOMLEFT", 0, 4)
        r.bar:SetPoint("BOTTOMRIGHT", 0, 4)
        tops[i] = r
    end
    local topNote = UI:CreateText(side, "", 10, C.label.r, C.label.g, C.label.b)
    topNote:SetPoint("BOTTOMLEFT", 0, 0)
    topNote:SetPoint("RIGHT", side, "RIGHT", 0, 0)
    topNote:SetJustifyH("LEFT")

    p.Draw = function()
        local rows = {}
        local ledger = B:Store().ledger
        for i = #ledger, 1, -1 do
            local e = ledger[i]
            local okKind = st.kind == "all" or (st.kind == "gold" and e.k == 0) or (st.kind ~= "gold" and e.k ~= 0 and e.ty == st.kind)
            if okKind and (st.who == "" or (e.n and e.n:lower():find(st.who, 1, true))) then rows[#rows + 1] = e end
        end
        -- Newest first by time; lines of one time keep the order they arrived in.
        local order = {}
        for i, e in ipairs(rows) do order[e] = i end
        table.sort(rows, function(a, b)
            if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
            return order[a] < order[b]
        end)
        list:SetData(rows)

        local db = B:Store()
        goldValue:SetText(db.moneyNow and money(db.moneyNow) or "—")
        local readings, nowT = db.money, GetServerTime()
        local weekAgo
        for _, r in ipairs(readings) do if r.t <= nowT - 7 * 86400 then weekAgo = r.m end end
        if db.moneyNow and weekAgo then
            local d = db.moneyNow - weekAgo
            local col = d >= 0 and C.ok or C.danger
            goldDelta:SetText(string.format(L["%s%s in 7 days"], d >= 0 and "+" or "-", money(math.abs(d))))
            goldDelta:SetTextColor(col.r, col.g, col.b)
        else
            goldDelta:SetText("")
        end
        local perDay, maxM = {}, 0
        for _, r in ipairs(readings) do
            local day = math.floor((nowT - r.t) / 86400)
            if day >= 0 and day < CHART_DAYS then perDay[CHART_DAYS - day] = r.m end
        end
        local last
        for i = 1, CHART_DAYS do
            if perDay[i] then last = perDay[i] elseif last then perDay[i] = last end
            if perDay[i] and perDay[i] > maxM then maxM = perDay[i] end
        end
        for i, bar in ipairs(bars) do
            local v = perDay[i]
            bar:SetShown(v ~= nil and maxM > 0)
            if v and maxM > 0 then bar:SetHeight(math.max(1, (CHART_H - 2) * v / maxM)) end
        end

        local list2 = {}
        for name, r in pairs(B:Contributions(st.range ~= "all" and st.range or nil)) do
            local score = r.di + r.dg / 10000
            if score > 0 then list2[#list2 + 1] = { name = name, r = r, score = score } end
        end
        table.sort(list2, function(a, b) return a.score > b.score end)
        local officer = GuildOS:IsOfficer()
        for i, row in ipairs(tops) do
            local x = list2[i]
            row:SetShown(x ~= nil)
            if x then
                local cc = classColor(x.name)
                row.name:SetText(string.format("%d  %s", i, shortName(x.name)))
                row.name:SetTextColor(cc.r, cc.g, cc.b)
                local what = string.format(L["%d items"], x.r.di)
                if x.r.dg > 0 then what = what .. " · " .. money(x.r.dg) end
                if officer and (x.r.wi > 0 or x.r.wg > 0) then
                    what = what .. " · " .. string.format(L["out %d"], x.r.wi)
                end
                row.what:SetText(what)
                row.bar:SetProgress(x.score / list2[1].score)
            end
        end
        topNote:SetText(officer and L["Items and gold deposited; withdrawals shown to officers only."]
            or L["Items and gold deposited."])
    end

    UI:MakeResponsive(p, function(_, w)
        local wide = w >= SIDE_MIN
        side:SetShown(wide)
        head:SetPoint("RIGHT", wide and side or p, wide and "LEFT" or "RIGHT", wide and -16 or -GAP, 0)
        list:SetPoint("BOTTOMRIGHT", wide and side or p, wide and "BOTTOMLEFT" or "BOTTOMRIGHT", wide and -16 or -GAP, wide and 0 or GAP)
        list:Update()
    end)
end

----------------------------------------------------------------------
-- Needs
----------------------------------------------------------------------
local function buildNeeds(p, panel)
    local B = Bank()
    local metChip = UI:CreateMetricChip(p, "—", L["Needs met"])
    metChip:SetPoint("TOPLEFT", 0, -GAP)
    metChip:SetWidth(CHIP_W)
    local lowChip = UI:CreateMetricChip(p, "—", L["Under 60%"])
    lowChip:SetPoint("TOPLEFT", CHIP_W + 16, -GAP)
    lowChip:SetWidth(CHIP_W)
    local blurb = UI:CreateText(p, L["Officers say how many of each item the bank should hold. Every member sees what is short, here and on the item's tooltip."],
        12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    blurb:SetPoint("TOPLEFT", (CHIP_W + 16) * 2, -GAP - 4)
    blurb:SetPoint("RIGHT", p, "RIGHT", -(GAP + 330), 0)
    blurb:SetJustifyH("LEFT")
    local listBtn = UI:CreateButton(p, L["Shopping list"], 120, FIELD_H)
    listBtn:SetPoint("TOPRIGHT", -GAP, -GAP)
    listBtn:SetScript("OnClick", function()
        local lines = B:ShoppingList()
        if #lines == 0 then GuildOS:Print(L["The bank has everything it needs."]) end
        for _, line in ipairs(lines) do GuildOS:Print(line) end
    end)
    local announce = UI:CreateButton(p, L["Announce in guild chat"], 190, FIELD_H)
    announce:SetPoint("RIGHT", listBtn, "LEFT", -6, 0)
    announce:SetScript("OnClick", function()
        local lines = B:ShoppingList()
        if #lines == 0 then return end
        -- Whole lines only: a cut through an item link breaks the message.
        local text = L["Guild bank needs: "]
        for i, line in ipairs(lines) do
            local piece = (i > 1 and ", " or "") .. line
            if #text + #piece > ANNOUNCE_MAX then text = text .. " …"; break end
            text = text .. piece
        end
        SendChatMessage(text, "GUILD")
    end)

    local form = CreateFrame("Frame", nil, p)
    form:SetPoint("TOPLEFT", 0, -(GAP + CHIP_H + GAP))
    form:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    form:SetHeight(FIELD_H)
    local itemLabel = fieldLabel(form, L["Item"])
    itemLabel:SetPoint("LEFT", 0, 0)
    local item = UI:CreateInput(form, 260, FIELD_H, { placeholder = L["Shift-click an item, or type its name"], max = 255 })
    item:SetPoint("LEFT", itemLabel, "RIGHT", 8, 0)
    acceptLinks(item)
    local qtyLabel = fieldLabel(form, L["Target"])
    qtyLabel:SetPoint("LEFT", item, "RIGHT", 12, 0)
    local qty = UI:CreateInput(form, 60, FIELD_H, { numeric = true, max = 6 })
    qty:SetPoint("LEFT", qtyLabel, "RIGHT", 8, 0)
    local noteLabel = fieldLabel(form, L["Note"])
    noteLabel:SetPoint("LEFT", qty, "RIGHT", 12, 0)
    local add = UI:CreateButton(form, L["Set need"], 100, FIELD_H)
    UI:SetButtonVariant(add, "primary")
    add:SetPoint("RIGHT", 0, 0)
    local noteBox = UI:CreateInput(form, 120, FIELD_H, { max = 80 })
    noteBox:SetPoint("LEFT", noteLabel, "RIGHT", 8, 0)
    noteBox:SetPoint("RIGHT", add, "LEFT", -8, 0)
    local readOnly = UI:CreateText(p, L["Only officers change the needs."], 11, C.label.r, C.label.g, C.label.b)
    readOnly:SetPoint("TOPLEFT", 0, -(GAP + CHIP_H + GAP + 4))
    local function submit()
        local id = B:ParseItemInput(item:GetText())
        if not id then GuildOS:Print(L["That names no item. Shift-click one, or type a name the bank holds."]); return end
        if B:SetNeed(id, tonumber(qty:GetText()), noteBox:GetText()) then
            item:SetText(""); qty:SetText(""); noteBox:SetText("")
        end
    end
    add:SetScript("OnClick", submit)
    qty:HookScript("OnEnterPressed", submit)

    local head = UI:CreateTableHeader(p, HEAD_H)
    head:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 0, -GAP)
    head:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    headerText(head, L["ITEM"], 32)
    local hHave = UI:CreateHeaderText(head, L["HAVE / TARGET"], 10)
    hHave:SetPoint("RIGHT", -(GUTTER + 380), 0)
    local hProg = UI:CreateHeaderText(head, L["PROGRESS"], 10)
    hProg:SetPoint("LEFT", head, "RIGHT", -(GUTTER + 360), 0)
    local hMiss = UI:CreateHeaderText(head, L["SHORT"], 10)
    hMiss:SetPoint("LEFT", head, "RIGHT", -(GUTTER + 140), 0)

    local list = makeList(p, ROW_H + 8, function(row)
        itemCell(row, 8)
        row.note = UI:CreateText(row, "", 10, C.label.r, C.label.g, C.label.b)
        row.note:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 6)
        row.name:SetPoint("RIGHT", -400, 0)
        row.have = UI:CreateText(row, "", 11)
        GuildOS:ApplyFont(row.have, 11, "tableNum")
        row.have:SetPoint("RIGHT", -380, 0)
        row.bar = UI:CreateProgressBar(row, 200, 8)
        row.bar:SetPoint("LEFT", row, "RIGHT", -360, 0)
        row.miss = UI:CreateText(row, "", 11)
        GuildOS:ApplyFont(row.miss, 11, "tableNum")
        row.miss:SetPoint("LEFT", row, "RIGHT", -140, 0)
        row.remove = UI:CreateCloseButton(row)
        row.remove:SetSize(20, 20)
        row.remove:SetPoint("RIGHT", -4, 0)
        row.remove:SetScript("OnClick", function() if row.data then B:SetNeed(row.data.id, 0) end end)
        row:SetScript("OnEnter", function(self) self.hl:Show(); if self.data then showItemTooltip(self, self.data.id) end end)
        row:SetScript("OnClick", function(self, button)
            if not self.data then return end
            if IsShiftKeyDown() then linkToChat(self.data.id)
            elseif button == "RightButton" then panel.Prefill("requests", self.data.id) end
        end)
    end, function(row, r)
        paintItem(row, r.id)
        row.note:SetText(r.note or (r.by and string.format(L["by %s"], r.by)) or "")
        row.have:SetText(string.format("%d / %d", r.have, r.n))
        row.bar:SetProgress(r.have / r.n)
        local pct = r.have / r.n
        local col = pct >= 1 and C.ok or (pct >= 0.6 and C.warn or C.danger)
        row.miss:SetText(pct >= 1 and L["met"] or string.format(L["%d short"], r.n - r.have))
        row.miss:SetTextColor(col.r, col.g, col.b)
        row.remove:SetShown(GuildOS:IsOfficer())
    end)
    list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -GAP, GAP)
    list:SetEmptyText(L["No needs yet. An officer sets one above, or Alt-clicks an item in the Inventory."])

    p.Prefill = function(id)
        local link = B:LinkOf(id)
        item:SetText(link or tostring(id))
        qty:SetFocus()
    end
    p.Draw = function()
        local officer = GuildOS:IsOfficer()
        form:SetShown(officer)
        readOnly:SetShown(not officer)
        announce:SetShown(officer)
        local rows = B:NeedRows()
        local met, low = 0, 0
        for _, r in ipairs(rows) do
            if r.have >= r.n then met = met + 1 elseif r.have / r.n < 0.6 then low = low + 1 end
        end
        metChip:SetValue(#rows > 0 and string.format("%d / %d", met, #rows) or "—")
        lowChip:SetValue(tostring(low))
        list:SetData(rows)
    end
end

----------------------------------------------------------------------
-- Requests
----------------------------------------------------------------------
local REQ_TEXT = { open = "open", done = "filled", declined = "declined", cancelled = "cancelled" }

local function buildRequests(p)
    local B = Bank()
    local form = CreateFrame("Frame", nil, p)
    form:SetPoint("TOPLEFT", 0, -GAP)
    form:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    form:SetHeight(FIELD_H)
    local itemLabel = fieldLabel(form, L["Item"])
    itemLabel:SetPoint("LEFT", 0, 0)
    local item = UI:CreateInput(form, 260, FIELD_H, { placeholder = L["Shift-click an item, or type its name"], max = 255 })
    item:SetPoint("LEFT", itemLabel, "RIGHT", 8, 0)
    acceptLinks(item)
    local qtyLabel = fieldLabel(form, L["Quantity"])
    qtyLabel:SetPoint("LEFT", item, "RIGHT", 12, 0)
    local qty = UI:CreateInput(form, 60, FIELD_H, { numeric = true, max = 4 })
    qty:SetPoint("LEFT", qtyLabel, "RIGHT", 8, 0)
    local noteLabel = fieldLabel(form, L["Why"])
    noteLabel:SetPoint("LEFT", qty, "RIGHT", 12, 0)
    local ask = UI:CreateButton(form, L["Ask the officers"], 140, FIELD_H)
    UI:SetButtonVariant(ask, "primary")
    ask:SetPoint("RIGHT", 0, 0)
    local noteBox = UI:CreateInput(form, 120, FIELD_H, { max = 80 })
    noteBox:SetPoint("LEFT", noteLabel, "RIGHT", 8, 0)
    noteBox:SetPoint("RIGHT", ask, "LEFT", -8, 0)
    local function submit()
        local id = B:ParseItemInput(item:GetText())
        if not id then GuildOS:Print(L["That names no item. Shift-click one, or type a name the bank holds."]); return end
        local n = tonumber(qty:GetText()) or 1
        if B:Request(id, n, noteBox:GetText()) then
            item:SetText(""); qty:SetText(""); noteBox:SetText("")
            GuildOS:Print(L["Request sent to the officers."])
        end
    end
    ask:SetScript("OnClick", submit)
    qty:HookScript("OnEnterPressed", submit)

    local head = UI:CreateTableHeader(p, HEAD_H)
    head:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 0, -GAP)
    head:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    headerText(head, L["WHEN"], 8)
    headerText(head, L["WHO"], 76)
    headerText(head, L["ITEM"], 196)
    local hState = UI:CreateHeaderText(head, L["STATE"], 10)
    hState:SetPoint("RIGHT", -(GUTTER + 170), 0)

    local list = makeList(p, ROW_H + 4, function(row)
        row.when = UI:CreateText(row, "", 11, C.label.r, C.label.g, C.label.b)
        GuildOS:ApplyFont(row.when, 11, "tableNum")
        row.when:SetPoint("LEFT", 8, 0)
        row.who = UI:CreateText(row, "", 12)
        row.who:SetPoint("LEFT", 76, 0)
        row.who:SetWidth(112)
        row.who:SetJustifyH("LEFT"); row.who:SetWordWrap(false)
        itemCell(row, 196)
        row.name:SetPoint("RIGHT", -260, 0)
        row.state = UI:CreateText(row, "", 11)
        row.state:SetPoint("RIGHT", -170, 0)
        row.b1 = UI:CreateButton(row, L["Filled"], 76, 20)
        row.b1:SetPoint("RIGHT", -84, 0)
        row.b2 = UI:CreateButton(row, L["Decline"], 76, 20)
        row.b2:SetPoint("RIGHT", -4, 0)
        row.b1:SetScript("OnClick", function() if row.data then B:SetRequestState(row.data.id, "done") end end)
        row.b2:SetScript("OnClick", function()
            if not row.data then return end
            B:SetRequestState(row.data.id, B:IsMe(row.data.who) and not GuildOS:IsOfficer() and "cancelled" or "declined")
        end)
        row:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.data then
                showItemTooltip(self, self.data.item)
                if self.data.note then GameTooltip:AddLine(self.data.note, 1, 1, 1, true); GameTooltip:Show() end
            end
        end)
        row:SetScript("OnClick", function(self) if self.data and IsShiftKeyDown() then linkToChat(self.data.item) end end)
    end, function(row, r)
        row.when:SetText(GuildOS:TimeAgo(r.ts))
        local cc = classColor(r.who)
        row.who:SetText(shortName(r.who))
        row.who:SetTextColor(cc.r, cc.g, cc.b)
        local have = B:CountOf(r.item)
        paintItem(row, r.item, nil, string.format(" × %d", r.n) .. (r.note and ("  " .. hex(C.label) .. r.note .. "|r") or ""))
        local col = (r.st == "open" and C.text) or (r.st == "done" and C.ok) or C.label
        local stateText = L[REQ_TEXT[r.st] or "open"]
        if r.st == "open" then stateText = stateText .. " · " .. string.format(L["bank has %d"], have)
        elseif r.by then stateText = stateText .. " · " .. r.by end
        row.state:SetText(stateText)
        row.state:SetTextColor(col.r, col.g, col.b)
        local officer = GuildOS:IsOfficer()
        local mine = B:IsMe(r.who)
        row.b1:SetShown(r.st == "open" and officer)
        row.b2:SetShown(r.st == "open" and (officer or mine))
        row.b2.label:SetText((mine and not officer) and L["Cancel"] or L["Decline"])
    end)
    list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -GAP, GAP)
    list:SetEmptyText(L["No requests. Ask for an item above, or right-click it in the Inventory."])

    p.Prefill = function(id)
        item:SetText(B:LinkOf(id) or tostring(id))
        qty:SetFocus()
    end
    p.Draw = function() list:SetData(B:RequestRows()) end
end

----------------------------------------------------------------------
-- Cleanup (officers)
----------------------------------------------------------------------
local VERDICT = {
    sell = { "Sell", "warn" }, review = { "Review", "textSoft" }, keep = { "Keep", "ok" },
}

-- Why a cleanup row has its verdict, in one line.
local function whyText(r)
    local why = {}
    for _, k in ipairs(r.reasons) do
        if k == "lowlevel" and r.lowBelow then
            why[#why + 1] = string.format(L["Below the guild's level (minimum %d)"], r.lowBelow)
        else
            why[#why + 1] = L[GuildOS.GuildBankCleanup.REASON[k]]
        end
    end
    if r.level and r.level > 0 then why[#why + 1] = string.format(L["level %d"], r.level) end
    if r.days and r.days > 0 then why[#why + 1] = string.format(L["%d days in the bank"], r.days) end
    if r.taken > 0 then why[#why + 1] = string.format(L["taken %d times in 60 days"], r.taken) end
    return table.concat(why, " · ")
end

-- What a cleanup row is worth: where it sells for "sell", its vendor value otherwise.
local function valueText(r)
    if r.verdict == "sell" then
        if r.where == "ah" and r.ah then return L["AH"] .. " " .. money(r.ah) end
        if r.noValue then return L["no vendor value"] end
        return money(r.vendor)
    end
    if r.vendorEach and r.vendorEach > 0 then return money(r.vendorEach * r.have) end
    return ""
end

-- Mark or unmark a cleanup row, for the amount that may go.
local function toggleMark(r)
    if r then
        GuildOS.GuildBankCleanup:SetMark(r.key, not r.marked, r.out > 0 and r.out < r.have and r.out or nil,
            r.marked and r.verdict == "sell")
    end
end

-- Kinds of item for the cleanup's filter: "all", or a group of item classes.
local KIND_OF = { [0] = "consumable", [2] = "gear", [4] = "gear", [5] = "trade", [7] = "trade",
    [9] = "trade", [19] = "trade" }
local function kindOf(r) return KIND_OF[r.classID] or "other" end
local KIND_OPTIONS = {
    { value = "all", text = "All kinds" }, { value = "consumable", text = "Consumables" },
    { value = "gear", text = "Gear" }, { value = "trade", text = "Trade goods" }, { value = "other", text = "Other" },
}

-- "about 1m 20s", for the organize run's time left.
local function durationText(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    if sec < 60 then return string.format("%ds", sec) end
    return string.format("%dm %ds", math.floor(sec / 60), sec % 60)
end

local function buildCleanup(p)
    local CL = GuildOS.GuildBankCleanup
    local st = { show = "sell", kind = "all" }

    local chips = {}
    local caps = { L["To sell"], L["Gold back"], L["Slots freed"], L["Marked"] }
    for i, cap in ipairs(caps) do
        local chip = UI:CreateMetricChip(p, "—", cap)
        chip:SetPoint("TOPLEFT", (i - 1) * (CHIP_W + 16), -GAP)
        chip:SetWidth(CHIP_W)
        chips[i] = chip
    end
    local blurb = UI:CreateText(p, L["What the bank holds that nobody takes. Mark what goes; at the bank the bar takes it out, at a vendor it sells only that, and the gold goes back in."],
        11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    blurb:SetPoint("TOPLEFT", (CHIP_W + 16) * 4, -GAP - 2)
    blurb:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    blurb:SetJustifyH("LEFT")

    local filters = chipBar(p, {
        { "sell", L["Sell"] }, { "review", L["Review"] }, { "keep", L["Keep"] }, { "all", L["All"] },
    }, function(k) st.show = k; p.Draw() end)
    filters:SetPoint("TOPLEFT", 0, -(GAP + CHIP_H + GAP))
    filters:SetWidth(320)
    filters.Select("sell")
    -- The level under which an item counts as low (officers; the whole guild's setting on this client).
    local lowLabel = fieldLabel(p, L["Low level below"])
    lowLabel:SetPoint("LEFT", filters.last, "RIGHT", 16, 0)
    local lowDD = UI:CreateDropdown(p, 70, FIELD_H)
    lowDD:SetPoint("LEFT", lowLabel, "RIGHT", 8, 0)
    local opts = {}
    for lv = 5, GuildOS.Client.maxLevel, 5 do opts[#opts + 1] = { value = lv, text = tostring(lv) } end
    lowDD:SetOptions(opts)
    lowDD.onSelect = function(_, v) GuildOS:SetSetting("gbankCleanLow", v); p.Draw() end
    -- The kind of item to look at (one group of classes at a time).
    local kindLabel = fieldLabel(p, L["Kind"])
    kindLabel:SetPoint("LEFT", lowDD, "RIGHT", 16, 0)
    local kindDD = UI:CreateDropdown(p, 130, FIELD_H)
    kindDD:SetPoint("LEFT", kindLabel, "RIGHT", 8, 0)
    local kindOpts = {}
    for _, o in ipairs(KIND_OPTIONS) do kindOpts[#kindOpts + 1] = { value = o.value, text = L[o.text] } end
    kindDD:SetOptions(kindOpts)
    kindDD:SetValue("all")
    kindDD.onSelect = function(_, v) st.kind = v; p.Draw() end
    local clear = UI:CreateButton(p, L["Clear marks"], 110, FIELD_H)
    clear:SetPoint("TOPRIGHT", -GAP, -(GAP + CHIP_H + GAP))
    clear:SetScript("OnClick", function() CL:ClearMarks() end)
    local markAll = UI:CreateButton(p, L["Mark all suggested"], 170, FIELD_H)
    UI:SetButtonVariant(markAll, "primary")
    markAll:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    markAll:SetScript("OnClick", function()
        local n = CL:MarkSuggested()
        GuildOS:Print(string.format(L["%d items marked to go."], n))
    end)
    local markShown = UI:CreateButton(p, L["Mark shown"], 110, FIELD_H)
    markShown:SetPoint("RIGHT", markAll, "LEFT", -6, 0)
    markShown:SetScript("OnClick", function()
        local n = CL:MarkList(st.shown or {})
        GuildOS:Print(string.format(L["%d items marked to go."], n))
    end)
    local undo = UI:CreateButton(p, L["Undo"], 80, FIELD_H)
    undo:SetPoint("RIGHT", markShown, "LEFT", -6, 0)
    undo:SetScript("OnClick", function() CL:Undo() end)

    local head = UI:CreateTableHeader(p, HEAD_H)
    head:SetPoint("TOPLEFT", filters, "BOTTOMLEFT", 0, -GAP)
    head:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    headerText(head, L["ITEM"], 32)
    local hVerdict = UI:CreateHeaderText(head, L["VERDICT"], 10)
    hVerdict:SetPoint("LEFT", head, "RIGHT", -(GUTTER + 520), 0)
    local hWhy = UI:CreateHeaderText(head, L["WHY"], 10)
    hWhy:SetPoint("LEFT", head, "RIGHT", -(GUTTER + 440), 0)
    local hValue = UI:CreateHeaderText(head, L["VALUE"], 10)
    hValue:SetPoint("RIGHT", -(GUTTER + 36), 0)

    local list = makeList(p, ROW_H + 4, function(row)
        row.mark = UI:CreateCheckbox(row, "", 14)
        row.mark:SetPoint("RIGHT", -6, 0)
        row.mark:SetWidth(18)
        itemCell(row, 8)
        row.name:SetPoint("RIGHT", -530, 0)
        row.verdict = UI:CreateText(row, "", 11)
        row.verdict:SetPoint("LEFT", row, "RIGHT", -520, 0)
        row.why = UI:CreateText(row, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        row.why:SetPoint("LEFT", row, "RIGHT", -440, 0)
        row.why:SetPoint("RIGHT", -150, 0)
        row.why:SetJustifyH("LEFT")
        row.why:SetWordWrap(false)
        row.value = UI:CreateText(row, "", 11)
        row.value:SetPoint("RIGHT", -36, 0)
        row.value:SetJustifyH("RIGHT")
        local function toggle() toggleMark(row.data) end
        row.mark.checkbox.onChanged = function() toggle() end
        row:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.data then showItemTooltip(self, self.data.id, self.data.l) end
        end)
        row:SetScript("OnClick", function(self)
            if self.data and IsShiftKeyDown() then linkToChat(self.data.id, self.data.l) else toggle() end
        end)
    end, function(row, r)
        paintItem(row, r.id, r.l, string.format(" × %d", r.have))
        local v = VERDICT[r.verdict]
        local vc = C[v[2]] or C.text
        local verdictText = L[v[1]]
        if r.verdict == "sell" and r.out < r.have then verdictText = verdictText .. " " .. r.out end
        row.verdict:SetText(verdictText)
        row.verdict:SetTextColor(vc.r, vc.g, vc.b)
        row.why:SetText(whyText(r))
        row.value:SetText(valueText(r))
        row.mark.checkbox:SetChecked(r.marked)
    end)
    list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -GAP, GAP)
    list:SetEmptyText(emptyBankText())

    local gate = UI:CreateText(p, L["Only officers decide what leaves the bank. Ask an officer, or set your guild's officer ranks in Settings."],
        12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    gate:SetPoint("TOPLEFT", 0, -GAP)
    gate:SetPoint("RIGHT", p, "RIGHT", -GAP, 0)
    gate:SetJustifyH("LEFT")
    local parts = { blurb, filters, clear, markAll, markShown, undo, head, list, lowLabel, lowDD, kindLabel, kindDD }
    for _, c in ipairs(chips) do parts[#parts + 1] = c end

    p.Draw = function()
        local officer = GuildOS:IsOfficer()
        gate:SetShown(not officer)
        for _, part in ipairs(parts) do part:SetShown(officer) end
        if not officer then return end
        lowDD:SetValue(CL:LowBelow())
        local rows = CL:Rows()
        local items, value, slots = CL:Summary(rows)
        chips[1]:SetValue(tostring(items))
        chips[2]:SetValue(value > 0 and money(value) or "—")
        chips[3]:SetValue("+" .. slots)
        local owed = CL:Owed()
        chips[4]:SetValue(tostring(CL:MarkedCount()))
        chips[4].label:SetText(owed > 0 and string.format(L["Marked · %s to deposit"], money(owed)) or L["Marked"])
        local shown = {}
        for _, r in ipairs(rows) do
            if (st.show == "all" or r.verdict == st.show) and (st.kind == "all" or kindOf(r) == st.kind) then
                shown[#shown + 1] = r
            end
        end
        st.shown = shown
        undo:SetEnabled(CL:CanUndo())
        markShown:SetEnabled(#shown > 0)
        list:SetEmptyText(#rows == 0 and emptyBankText() or L["Nothing here: try another verdict above."])
        list:SetData(shown)
    end
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------
----------------------------------------------------------------------
-- The art version (OutlawOS look): one page. The bank's numbers and the officers' notice on top; the
-- inventory (by category, folding) beside the chosen tab's slots with its organize run; and under them
-- the gold over 30 days, the top contributors, the needs, the requests and the cleanup. The full Ledger,
-- Needs, Requests and Cleanup open as windows over the page, built by the plain tab's own builders.
----------------------------------------------------------------------
local function buildBankArt(container)
    local B = Bank()
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, ROW = 30 }
    local S = { query = "", sort = "cat", group = "all", tab = 1, organized = false, fold = {}, off = 0 }
    local W, H = { rows = {}, cells = {}, bars = {}, tops = {}, needs = {} }, {}
    local api, popups = {}, {}
    local p = CreateFrame("Frame", nil, container); p:SetAllPoints()

    function H.T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    function H.btn(par, w, h, tex, label, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 16, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 28)) end
        return b
    end
    -- a dropdown-looking button: its label, a down arrow, and a menu of choices
    function H.drop(par, w, onMenu)
        local b = H.btn(par, w, 32, "ld_btn_dark", "", 15)
        b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 12, 0); b.label:SetPoint("RIGHT", -26, 0); b.label:SetJustifyH("LEFT")
        local ar = b:CreateTexture(nil, "ARTWORK"); ar:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); ar:SetSize(14, 14); ar:SetPoint("RIGHT", -10, -3)
        b:SetScript("OnClick", function(self) onMenu(self) end)
        return b
    end
    function H.menu(anchor, title, list, width)
        local Plus = GuildOS.Market and GuildOS.Market.Plus
        if Plus and Plus.Menu then
            local out = { { text = title, head = true } }
            for _, e in ipairs(list) do out[#out + 1] = { text = e[2], check = e[3], fn = e[1] } end
            Plus.Menu(anchor, out, width or 220)
        elseif list[1] then list[1][1]() end
    end
    function H.card(par, title)
        local c = Art.Ornate(par, 22)
        c.title = H.T(c, 19, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 16, -13); c.title:SetText(title or "")
        c.rule = c:CreateTexture(nil, "ARTWORK"); c.rule:SetColorTexture(0.75, 0.58, 0.32, 0.4); c.rule:SetHeight(1)
        c.rule:SetPoint("TOPLEFT", 14, -42); c.rule:SetPoint("TOPRIGHT", -14, -42)
        return c
    end
    function H.tip(fr, title, body)
        fr:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        fr:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function gold(copper)
        copper = tonumber(copper) or 0
        local g, s = math.floor(copper / 10000), math.floor((copper % 10000) / 100)
        if g > 0 then return string.format("%d|cffd9a84fg|r %d|cffb9ab8es|r", g, s) end
        return string.format("%d|cffb9ab8es|r", s)
    end
    local function isOfficer() return GuildOS:IsOfficer() end

    ------------------------------------------------------------------ the windows over the page
    local BUILD = { ledger = { buildLedger, L["Bank Ledger"] }, needs = { buildNeeds, L["Bank Needs"] },
        requests = { buildRequests, L["Bank Requests"] }, cleanup = { buildCleanup, L["Bank Cleanup"] }, tabs = { buildTabs, L["Bank Tabs"] } }
    function H.popup(key)
        local pop = popups[key]
        if not pop then
            local name = "OutlawOSBankWindow_" .. key
            pop = CreateFrame("Frame", name, UIParent)
            pop:SetSize(1180, 740); pop:SetPoint("CENTER", 0, 20); pop:SetFrameStrata("DIALOG"); pop:SetToplevel(true)
            pop:EnableMouse(true); pop:SetMovable(true); pop:RegisterForDrag("LeftButton")
            pop:SetScript("OnDragStart", pop.StartMoving); pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
            local bg = pop:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.97); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
            local fr = Art.Ornate(pop, 28); fr:SetAllPoints(); fr:SetFrameLevel(pop:GetFrameLevel())
            pop.title = H.T(pop, 24, K.HEAD, "serifBold"); pop.title:SetPoint("TOPLEFT", 24, -18); pop.title:SetText(BUILD[key][2])
            local close = H.btn(pop, 34, 30, "ld_btn_dark", "\195\151", 18); close:SetPoint("TOPRIGHT", -18, -14)
            close:SetScript("OnClick", function() pop:Hide() end)
            if UISpecialFrames then table.insert(UISpecialFrames, name) end
            local body = CreateFrame("Frame", nil, pop)
            body:SetPoint("TOPLEFT", 24, -58); body:SetPoint("BOTTOMRIGHT", -24, 20)
            body:SetScript("OnShow", function(self) if self.Draw then GuildOS:SafeCall(self.Draw) end end)
            pop.body = body
            BUILD[key][1](body, api)
            popups[key] = pop
        end
        pop:Show(); pop:Raise()
        if pop.body.Draw then GuildOS:SafeCall(pop.body.Draw) end
        return pop
    end
    api.Prefill = function(key, id)
        if not BUILD[key] then return end
        local pop = H.popup(key)
        if pop.body.Prefill then pop.body.Prefill(id) end
    end

    ------------------------------------------------------------------ the top: numbers, the view, the notice
    W.stats = {}
    local caps = { L["Gold"], L["Items"], L["Free slots"], L["Last read"] }
    local xs = { 16, 210, 360, 530 }
    for i, cap in ipairs(caps) do
        local v = H.T(p, 30, K.CREAM, "serifBold"); v:SetPoint("TOPLEFT", xs[i], -8)
        local c = H.T(p, 15, K.SOFT); c:SetPoint("TOPLEFT", v, "BOTTOMLEFT", 0, -2); c:SetText(cap)
        W.stats[i] = { v = v, c = c }
    end
    W.asIs = H.btn(p, 100, 34, "ld_btn_gold", L["As it is"], 16); W.asIs:Fit(90); W.asIs:SetPoint("TOPLEFT", 820, -14)
    W.orgd = H.btn(p, 110, 34, "ld_btn_dark", L["Organized"], 16); W.orgd:Fit(100); W.orgd:SetPoint("LEFT", W.asIs, "RIGHT", 2, 0)
    W.asIs:SetScript("OnClick", function() S.organized = false; api.Draw() end)
    W.orgd:SetScript("OnClick", function() S.organized = true; api.Draw() end)
    H.tip(W.asIs, L["As it is"], L["The tab as it stands now, slot by slot."])
    H.tip(W.orgd, L["Organized"], L["The tab as an organize run would leave it. Nothing moves until you press Organize."])
    W.noteB = H.btn(p, 140, 34, "ld_btn_dark", L["Create Note"], 16); W.noteB:Fit(130); W.noteB:SetPoint("TOPRIGHT", -12, -14)
    W.noteB:SetScript("OnClick", function()
        local EKO = GuildOS.EKO
        local Plus = GuildOS.Market and GuildOS.Market.Plus
        if not (EKO and EKO.SetShared and Plus and Plus.Prompt) then return end
        local cur = EKO:GetShared("banknote")
        Plus.Prompt(L["Bank notice"], L["A short note shown at the top of the Bank for everyone. Leave it empty to take it down."],
            type(cur) == "table" and cur.text or "", function(t)
                t = strtrim(t or "")
                EKO:SetShared("banknote", { text = t ~= "" and t or nil, by = GuildOS.Compat.PlayerName(), at = GetServerTime() })
                C_Timer.After(0.2, function() api.Draw() end)
            end, 160)
    end)
    -- the notice band
    W.note = CreateFrame("Frame", nil, p); W.note:SetHeight(34)
    local nbg = W.note:CreateTexture(nil, "BACKGROUND"); nbg:SetColorTexture(0.30, 0.20, 0.06, 0.55); nbg:SetAllPoints()
    local nln = W.note:CreateTexture(nil, "BORDER"); nln:SetColorTexture(0.98, 0.80, 0.42, 0.6); nln:SetHeight(1); nln:SetPoint("BOTTOMLEFT"); nln:SetPoint("BOTTOMRIGHT")
    local nln2 = W.note:CreateTexture(nil, "BORDER"); nln2:SetColorTexture(0.98, 0.80, 0.42, 0.6); nln2:SetHeight(1); nln2:SetPoint("TOPLEFT"); nln2:SetPoint("TOPRIGHT")
    local nic = W.note:CreateTexture(nil, "ARTWORK"); nic:SetTexture("Interface\\Icons\\INV_Misc_Note_01"); nic:SetSize(22, 22); nic:SetPoint("LEFT", 10, 0)
    nic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.noteT = H.T(W.note, 16, K.CREAM); W.noteT:SetPoint("LEFT", nic, "RIGHT", 10, 0); W.noteT:SetPoint("RIGHT", -12, 0)

    -- search, sort, category
    W.searchBg = CreateFrame("Frame", nil, p); W.searchBg:SetSize(240, 32)
    local sbg = W.searchBg:CreateTexture(nil, "BACKGROUND"); sbg:SetTexture(Art.Tex("tv_input")); sbg:SetAllPoints()
    W.search = CreateFrame("EditBox", nil, W.searchBg); W.search:SetAllPoints(); W.search:SetAutoFocus(false); W.search:SetTextInsets(32, 8, 0, 0)
    Art.RefFont(W.search, 15); W.search:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]); W.search:SetMaxLetters(60)
    local mag = W.searchBg:CreateTexture(nil, "ARTWORK"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(16, 16); mag:SetPoint("LEFT", 10, -1)
    mag:SetVertexColor(0.98, 0.80, 0.42)
    W.searchHint = H.T(W.searchBg, 15, K.SOFT); W.searchHint:SetPoint("LEFT", 33, 0); W.searchHint:SetText(L["Search items..."])
    W.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    W.search:SetScript("OnEnterPressed", W.search.ClearFocus)
    W.search:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        W.searchHint:SetShown(t == ""); S.query = t; S.off = 0; api.Draw()
    end)
    local SORTS = { { "cat", L["By category"] }, { "name", L["By name"] }, { "count", L["By quantity"] }, { "quality", L["By quality"] } }
    W.sortB = H.drop(p, 170, function(self)
        local list = {}
        for _, s in ipairs(SORTS) do list[#list + 1] = { function() S.sort = s[1]; S.off = 0; api.Draw() end, s[2], S.sort == s[1] } end
        H.menu(self, L["Sort"], list, 200)
    end)
    W.groupB = H.drop(p, 200, function(self)
        local list = { { function() S.group = "all"; S.off = 0; api.Draw() end, L["All categories"], S.group == "all" } }
        for _, g in ipairs(GuildOS.GuildBankPlan.GROUPS) do
            list[#list + 1] = { function() S.group = g; S.off = 0; api.Draw() end, L[GROUP_LABEL[g]], S.group == g }
        end
        H.menu(self, L["Category"], list, 240)
    end)

    ------------------------------------------------------------------ the inventory
    W.inv = Art.Ornate(p, 24)
    W.invHead = CreateFrame("Frame", nil, W.inv); W.invHead:SetPoint("TOPLEFT", 14, -12); W.invHead:SetPoint("TOPRIGHT", -14, -12); W.invHead:SetHeight(28)
    local hcols = { { L["Item"], "LEFT", 10 }, { L["Total"], "RIGHT", -1 }, { L["Where"], "LEFT", -2 }, { L["Need"], "LEFT", -3 } }
    W.hItem = H.T(W.invHead, 16, K.HEAD); W.hItem:SetText(L["Item"])
    W.hTotal = H.T(W.invHead, 16, K.HEAD, nil, "RIGHT"); W.hTotal:SetText(L["Total"])
    W.hWhere = H.T(W.invHead, 16, K.HEAD); W.hWhere:SetText(L["Where"])
    W.hNeed = H.T(W.invHead, 16, K.HEAD); W.hNeed:SetText(L["Need"])
    local hl = W.invHead:CreateTexture(nil, "ARTWORK"); hl:SetColorTexture(0.75, 0.58, 0.32, 0.45); hl:SetHeight(1); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    W.area = CreateFrame("Frame", nil, W.inv); W.area:SetPoint("TOPLEFT", W.invHead, "BOTTOMLEFT", 0, -2); W.area:SetPoint("BOTTOMRIGHT", -14, 12)
    W.area:EnableMouseWheel(true)
    W.area:SetScript("OnMouseWheel", function(_, d) S.off = math.max(0, S.off - d * 3); api.Draw() end)
    W.invEmpty = H.T(W.area, 16, K.SOFT, nil, "CENTER"); W.invEmpty:SetPoint("TOP", 0, -30); W.invEmpty:SetWordWrap(true); W.invEmpty:SetWidth(500)
    W.more = H.T(W.inv, 13, K.SOFT, nil, "RIGHT"); W.more:SetPoint("BOTTOMRIGHT", -20, 2)

    function H.cols()
        local w = W.area:GetWidth() or 700
        return { name = 40, total = w * 0.56, where = w * 0.60, need = w * 0.80 }
    end
    function H.row(i)
        if W.rows[i] then return W.rows[i] end
        local r = CreateFrame("Button", nil, W.area); r:SetHeight(K.ROW)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * K.ROW); r:SetPoint("RIGHT", W.area, "RIGHT", 0, 0)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.ln = r:CreateTexture(nil, "BORDER"); r.ln:SetColorTexture(0.75, 0.58, 0.32, 0.15); r.ln:SetHeight(1); r.ln:SetPoint("BOTTOMLEFT"); r.ln:SetPoint("BOTTOMRIGHT")
        local h = r:CreateTexture(nil, "HIGHLIGHT"); h:SetColorTexture(1, 0.85, 0.55, 0.07); h:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 6, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = H.T(r, 16, K.CREAM); r.name:SetPoint("LEFT", 40, 0)
        r.total = H.T(r, 16, K.CREAM, nil, "RIGHT"); r.where = H.T(r, 15, K.IVORY); r.need = H.T(r, 15, K.IVORY)
        r.head = H.T(r, 19, K.HEAD, "serifBold"); r.head:SetPoint("LEFT", 8, 0)
        r.fold = r:CreateTexture(nil, "ARTWORK"); r.fold:SetSize(14, 14); r.fold:SetPoint("RIGHT", -10, 0)
        r:SetScript("OnEnter", function(self)
            local it = self.data
            if it and not it.header then showItemTooltip(self, it.id, it.l) end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, button)
            local it = self.data
            if not it then return end
            if it.header then S.fold[it.group] = not S.fold[it.group]; api.Draw(); return end
            if IsShiftKeyDown() then linkToChat(it.id, it.l)
            elseif IsAltKeyDown() and isOfficer() then api.Prefill("needs", it.id)
            elseif button == "RightButton" then api.Prefill("requests", it.id) end
        end)
        W.rows[i] = r
        return r
    end
    function H.paintRow(r, it, idx, cols)
        r.data = it
        local head = it.header and true or false
        r.head:SetShown(head); r.fold:SetShown(head)
        r.icon:SetShown(not head); r.name:SetShown(not head); r.total:SetShown(not head); r.where:SetShown(not head); r.need:SetShown(not head)
        if head then
            r.head:SetText(it.label .. "  |cffb9ab8e\194\183  " .. it.count .. "|r")
            r.fold:SetTexture(S.fold[it.group] and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
            r.bg:SetColorTexture(0.75, 0.58, 0.32, 0.10)
            return
        end
        r.bg:SetColorTexture(1, 0.95, 0.85, (idx % 2 == 0) and 0.025 or 0)
        local info = it.info
        r.icon:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local qc = qualityColor(info.quality)
        r.name:SetText(info.name or ("item:" .. tostring(it.id))); r.name:SetTextColor(qc.r, qc.g, qc.b)
        r.name:SetWidth(math.max(60, cols.total - 90))
        r.total:ClearAllPoints(); r.total:SetPoint("RIGHT", r, "LEFT", cols.total, 0); r.total:SetText(tostring(it.total))
        local parts, tabs = {}, {}
        for tab in pairs(it.tabs) do tabs[#tabs + 1] = tab end
        table.sort(tabs)
        for _, tab in ipairs(tabs) do parts[#parts + 1] = string.format(L["Tab %d: %d"], tab, it.tabs[tab]) end
        r.where:ClearAllPoints(); r.where:SetPoint("LEFT", cols.where, 0); r.where:SetWidth(cols.need - cols.where - 10); r.where:SetText(table.concat(parts, "  "))
        local need = B:NeedOf(it.id)
        r.need:ClearAllPoints(); r.need:SetPoint("LEFT", cols.need, 0)
        if need then
            local have = B:CountOf(it.id)
            if have >= need then r.need:SetText("|cff5fd35f" .. L["met"] .. "|r")
            else r.need:SetText((have / need >= 0.6 and "|cffe8c46a" or "|cffff6a4a") .. string.format(L["%d short"], need - have) .. "|r") end
        else r.need:SetText("|cff6a655c\226\128\147|r") end
    end
    function H.paintInventory()
        local index = B:Index()
        local q = S.query:lower()
        local items = {}
        for _, e in ipairs(index.list) do
            local info = B:ItemInfo(e.id, e.l)
            local group = GuildOS.GuildBankPlan.GroupOf(info.classID)
            if (S.group == "all" or S.group == group) and (q == "" or (info.name and info.name:lower():find(q, 1, true))) then
                items[#items + 1] = { id = e.id, l = e.l, total = e.total, tabs = e.tabs, info = info, group = group, rank = (B:RankOf(e.id, e.l)) }
            end
        end
        local sorters = {
            cat = function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.total > b.total end,
            name = function(a, b) return (a.info.name or "~") < (b.info.name or "~") end,
            count = function(a, b) if a.total ~= b.total then return a.total > b.total end return a.rank < b.rank end,
            quality = function(a, b)
                local qa, qb = a.info.quality or 0, b.info.quality or 0
                if qa ~= qb then return qa > qb end
                return a.rank < b.rank
            end,
        }
        table.sort(items, sorters[S.sort] or sorters.cat)
        local out = items
        if S.sort == "cat" and #items > 0 then
            out = {}
            local counts = {}
            for _, it in ipairs(items) do counts[it.group] = (counts[it.group] or 0) + 1 end
            local last
            for _, it in ipairs(items) do
                if it.group ~= last then
                    last = it.group
                    out[#out + 1] = { header = true, group = it.group, label = L[GROUP_LABEL[it.group]], count = counts[it.group] }
                end
                if not S.fold[it.group] then out[#out + 1] = it end
            end
        end
        local cols = H.cols()
        W.hItem:ClearAllPoints(); W.hItem:SetPoint("LEFT", 40, 0)
        W.hTotal:ClearAllPoints(); W.hTotal:SetPoint("RIGHT", W.invHead, "LEFT", cols.total, 0)
        W.hWhere:ClearAllPoints(); W.hWhere:SetPoint("LEFT", cols.where, 0)
        W.hNeed:ClearAllPoints(); W.hNeed:SetPoint("LEFT", cols.need, 0)
        local per = math.max(1, math.floor((W.area:GetHeight() or 300) / K.ROW))
        S.off = math.max(0, math.min(S.off, #out - per))
        for i = 1, per do
            local it = out[S.off + i]
            if it then
                local r = H.row(i)
                local ok, err = pcall(H.paintRow, r, it, S.off + i, cols)
                if not ok then r.name:SetText("|cffff5555" .. tostring(err) .. "|r"); r.name:Show() end
                r:Show()
            elseif W.rows[i] then W.rows[i]:Hide(); W.rows[i].data = nil end
        end
        for i = per + 1, #W.rows do W.rows[i]:Hide(); W.rows[i].data = nil end
        W.more:SetText(#out > per and string.format(L["%d-%d of %d  (scroll for more)"], S.off + 1, math.min(#out, S.off + per), #out) or "")
        W.invEmpty:SetShown(#out == 0); W.invEmpty:SetText(#index.list == 0 and emptyBankText() or L["No items match."])
        W.count:SetText(string.format(L["%d of %d items"], #items, #index.list))
        -- the numbers on top
        local db = B:Store()
        W.stats[1].v:SetText(db.moneyNow and gold(db.moneyNow) or "\226\128\148")
        local total = 0
        for _, e in ipairs(index.list) do total = total + e.total end
        W.stats[2].v:SetText(tostring(total))
        local used, slots = B:Fill()
        W.stats[3].v:SetText(slots > 0 and string.format("%d / %d", slots - used, slots) or "\226\128\148")
        local ts, by = B:Newest()
        W.stats[4].v:SetText(ts > 0 and GuildOS:TimeAgo(ts) or "\226\128\148")
        W.stats[4].c:SetText(by and string.format(L["Read by %s"], by) or L["Last read"])
    end

    ------------------------------------------------------------------ the tab
    W.tabc = Art.Ornate(p, 24)
    W.tabTitle = H.T(W.tabc, 19, K.HEAD, "serifBold"); W.tabTitle:SetPoint("TOPLEFT", 16, -14)
    W.tabInfo = H.T(W.tabc, 15, K.IVORY); W.tabInfo:SetPoint("LEFT", W.tabTitle, "RIGHT", 14, 0)
    W.tabPick = H.btn(W.tabc, 40, 28, "ld_btn_dark", "", 14); W.tabPick:SetPoint("TOPRIGHT", -14, -10)
    local tpa = W.tabPick:CreateTexture(nil, "ARTWORK"); tpa:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); tpa:SetSize(14, 14); tpa:SetPoint("CENTER", 0, -3)
    W.tabInfo:SetPoint("RIGHT", W.tabPick, "LEFT", -8, 0)
    W.tabPick:SetScript("OnClick", function(self)
        local db = B:Store()
        local count = math.max(db.numTabs or 0, 0)
        for tab in pairs(db.tabs) do count = math.max(count, tab) end
        local list = {}
        for tab = 1, count do
            local t = db.tabs[tab]
            local used = 0
            if t then for _ in pairs(t.slots or {}) do used = used + 1 end end
            list[#list + 1] = { function() S.tab = tab; api.Draw() end,
                string.format("%d  %s%s", tab, (t and t.name) or L["Not seen yet"], t and ("  (" .. (98 - used) .. " free)") or ""), S.tab == tab }
        end
        H.menu(self, L["Bank tabs"], list, 260)
    end)
    local tr = W.tabc:CreateTexture(nil, "ARTWORK"); tr:SetColorTexture(0.75, 0.58, 0.32, 0.4); tr:SetHeight(1)
    tr:SetPoint("TOPLEFT", 14, -44); tr:SetPoint("TOPRIGHT", -14, -44)
    W.grid = CreateFrame("Frame", nil, W.tabc); W.grid:SetPoint("TOPLEFT", 16, -54)
    for i = 1, GRID_COLS * GRID_ROWS do
        local cell = CreateFrame("Button", nil, W.grid)
        cell.bg = cell:CreateTexture(nil, "BACKGROUND"); cell.bg:SetColorTexture(0.02, 0.03, 0.05, 0.75); cell.bg:SetAllPoints()
        cell.edge = {}
        for _, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = cell:CreateTexture(nil, "BORDER"); t:SetPoint(pts[1]); t:SetPoint(pts[2])
            if pts[3] then t:SetHeight(1) else t:SetWidth(1) end
            cell.edge[#cell.edge + 1] = t
        end
        cell.tex = cell:CreateTexture(nil, "ARTWORK"); cell.tex:SetPoint("TOPLEFT", 2, -2); cell.tex:SetPoint("BOTTOMRIGHT", -2, 2); cell.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        cell.count = H.T(cell, 14, K.CREAM, nil, "RIGHT"); cell.count:SetPoint("BOTTOMRIGHT", -3, 3)
        cell:SetScript("OnEnter", function(self) if self.slot then showItemTooltip(self, self.slot.id, self.slot.l) end end)
        cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cell:SetScript("OnClick", function(self) if self.slot and IsShiftKeyDown() then linkToChat(self.slot.id, self.slot.l) end end)
        W.cells[i] = cell
    end
    W.tabEmpty = H.T(W.tabc, 16, K.SOFT); W.tabEmpty:SetPoint("TOPLEFT", 18, -60); W.tabEmpty:SetWordWrap(true)
    W.moves = H.T(W.tabc, 16, K.IVORY)
    W.orgB = H.btn(W.tabc, 180, 34, "ld_btn_gold", L["Organize this tab"], 16); W.orgB:Fit(170)
    W.orgB:SetScript("OnClick", function() B:StartSort(S.tab) end)
    W.stopB = H.btn(W.tabc, 90, 30, "ld_btn_dark", L["Stop"], 15); W.stopB:Fit(80)
    W.stopB:SetScript("OnClick", function() B:StopSort("cancel") end)
    W.runT = H.T(W.tabc, 16, K.CREAM)
    W.runTrack = W.tabc:CreateTexture(nil, "ARTWORK"); W.runTrack:SetColorTexture(0, 0, 0, 0.6); W.runTrack:SetHeight(10)
    W.runFill = W.tabc:CreateTexture(nil, "ARTWORK", nil, 2); W.runFill:SetColorTexture(0.30, 0.70, 0.25, 1); W.runFill:SetHeight(10)
    W.runFill:SetPoint("LEFT", W.runTrack, "LEFT")
    W.perm = H.T(W.tabc, 14, K.SOFT); W.perm:SetWordWrap(true)

    function H.paintTab()
        local db = B:Store()
        local count = math.max(db.numTabs or 0, 0)
        for tab in pairs(db.tabs) do count = math.max(count, tab) end
        if not db.tabs[S.tab] then for tab = 1, count do if db.tabs[tab] then S.tab = tab; break end end end
        W.asIs:SetFace(S.organized and "ld_btn_dark" or "ld_btn_gold"); W.orgd:SetFace(S.organized and "ld_btn_gold" or "ld_btn_dark")
        local t = db.tabs[S.tab]
        local w = (W.tabc:GetWidth() or 700) - 32
        local cs = math.floor(math.min((w + SLOT_GAP) / GRID_COLS, 58)) - SLOT_GAP
        cs = math.max(SLOT_MIN, cs)
        local availH = (W.tabc:GetHeight() or 400) - 54 - 120
        cs = math.max(SLOT_MIN, math.min(cs, math.floor((availH + SLOT_GAP) / GRID_ROWS) - SLOT_GAP))
        W.grid:SetSize(GRID_COLS * (cs + SLOT_GAP), GRID_ROWS * (cs + SLOT_GAP))
        for i, cell in ipairs(W.cells) do
            local x, y = slotPosition(i)
            cell:SetSize(cs, cs); cell:ClearAllPoints(); cell:SetPoint("TOPLEFT", x * (cs + SLOT_GAP), -y * (cs + SLOT_GAP))
        end
        local gridBottom = 54 + GRID_ROWS * (cs + SLOT_GAP) + 12
        W.grid:SetShown(t ~= nil); W.tabEmpty:SetShown(t == nil)
        if not t then
            W.tabTitle:SetText(L["Bank"]); W.tabInfo:SetText(""); W.tabEmpty:SetText(emptyBankText()); W.tabEmpty:SetWidth(w)
            W.moves:Hide(); W.orgB:Hide(); W.stopB:Hide(); W.runT:Hide(); W.runTrack:Hide(); W.runFill:Hide(); W.perm:Hide()
            return
        end
        local preview, moves, full = B:Preview(S.tab)
        local shown = S.organized and preview or t.slots
        local used = 0
        for _ in pairs(t.slots) do used = used + 1 end
        local free = 98 - used
        W.tabTitle:SetText(string.format(L["Tab %d"], S.tab) .. "  " .. ((free <= 5) and "|cffff8a3c" or "|cffb9ab8e") .. "(" .. string.format(L["%d free"], free) .. ")|r")
        local info = "|cffb9ab8e" .. L["Read:"] .. "|r " .. GuildOS:DateText(t.ts or 0, " %H:%M") .. " " .. L["by"] .. " " .. shortName(t.by or "?")
        if B:IsOpen() then
            local _, _, _, canDeposit, _, remaining = GuildOS.Compat.GuildBankTabInfo(S.tab)
            local limited = tonumber(remaining) ~= -1
            info = info .. "   |cff6a655c|||r   |cffb9ab8e" .. L["Withdrawals:"] .. "|r " .. (limited and string.format(L["%s left today"], tostring(remaining or 0)) or L["no limit"])
        end
        W.tabInfo:SetText(info)
        for i, cell in ipairs(W.cells) do
            local s = shown[i]
            cell.slot = s
            if s then
                local it = B:ItemInfo(s.id, s.l)
                cell.tex:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark"); cell.tex:Show()
                local qc = qualityColor(it.quality)
                for _, e in ipairs(cell.edge) do e:SetColorTexture(qc.r, qc.g, qc.b, (it.quality or 1) > 1 and 0.95 or 0.4) end
                cell.count:SetText(s.c > 1 and tostring(s.c) or "")
            else
                cell.tex:Hide(); cell.count:SetText("")
                for _, e in ipairs(cell.edge) do e:SetColorTexture(0.75, 0.58, 0.32, 0.18) end
            end
        end
        W.moves:Show(); W.orgB:Show()
        W.moves:ClearAllPoints(); W.moves:SetPoint("TOPLEFT", 18, -(gridBottom + 8))
        W.moves:SetText(string.format("|cffb9ab8e%s|r %d     |cffb9ab8e%s|r +%d", L["Moves:"], moves, L["Frees:"], math.max(0, used - #preview)))
        W.orgB:ClearAllPoints(); W.orgB:SetPoint("TOPRIGHT", -16, -(gridBottom))
        local run = B:SortState()
        local can, why = B:CanOrganize(S.tab)
        W.runT:ClearAllPoints(); W.runT:SetPoint("TOPLEFT", 18, -(gridBottom + 48))
        W.runTrack:ClearAllPoints(); W.runTrack:SetPoint("TOPLEFT", 18, -(gridBottom + 74)); W.runTrack:SetPoint("RIGHT", W.tabc, "RIGHT", -130, 0)
        W.stopB:ClearAllPoints(); W.stopB:SetPoint("LEFT", W.runTrack, "RIGHT", 14, 0)
        W.perm:ClearAllPoints(); W.perm:SetPoint("TOPLEFT", 18, -(gridBottom + 48)); W.perm:SetWidth(w)
        if run then
            W.orgB:Hide()
            local total = math.max(1, run.total or 1)
            W.runT:SetText(string.format(L["Organizing Tab %d..."], run.tab or S.tab) .. "  |cffb9ab8e" .. string.format(L["%d of about %d moves"], run.moves or 0, total) .. "|r")
            W.runT:Show(); W.runTrack:Show(); W.runFill:Show(); W.stopB:Show(); W.perm:Hide()
            local tw = W.runTrack:GetWidth() or 300
            W.runFill:SetWidth(math.max(1, tw * math.min(1, (run.moves or 0) / total)))
        else
            W.runT:Hide(); W.runTrack:Hide(); W.runFill:Hide(); W.stopB:Hide()
            W.orgB:SetEnabled(can and moves > 0); W.orgB:SetAlpha((can and moves > 0) and 1 or 0.5)
            local msg
            if full and moves == 0 then msg = L["This tab is full: free one slot and it can be put in order."]
            elseif moves == 0 then msg = L["This tab is already in order."]
            elseif can then msg = L["Merges stacks and sorts by category, quality and name, one move at a time."]
            else msg = why or L["At the bank, Organize sorts this tab one move at a time."] end
            W.perm:SetText(msg); W.perm:Show()
        end
    end

    ------------------------------------------------------------------ the five cards
    W.goldC = H.card(p, L["Bank Gold (30 days)"])
    for i = 1, CHART_DAYS do
        local b = W.goldC:CreateTexture(nil, "ARTWORK"); b:SetTexture(Art.Tex("tv_bar")); W.bars[i] = b
    end
    W.goldDelta = H.T(W.goldC, 14, K.IVORY, nil, "RIGHT"); W.goldDelta:SetPoint("TOPRIGHT", -16, -16)
    W.goldDays = {}
    for i = 1, 4 do W.goldDays[i] = H.T(W.goldC, 13, K.SOFT, nil, "CENTER") end
    W.goldC:EnableMouse(true)
    W.goldC:SetScript("OnMouseUp", function() H.popup("ledger") end)
    H.tip(W.goldC, L["Bank Gold"], L["Click to open the full ledger: every deposit and withdrawal."])

    W.topC = H.card(p, L["Top Contributors (30 days)"])
    for i = 1, 3 do
        local r = {}
        r.n = H.T(W.topC, 16, K.IVORY); r.name = H.T(W.topC, 16, K.CREAM); r.v = H.T(W.topC, 15, K.IVORY, nil, "RIGHT")
        W.tops[i] = r
    end
    W.topNone = H.T(W.topC, 15, K.SOFT); W.topNone:SetPoint("TOPLEFT", 18, -58)
    W.ledB = H.btn(W.topC, 150, 30, "ld_btn_dark", L["View ledger"], 15); W.ledB:Fit(140); W.ledB:SetPoint("BOTTOM", 0, 14)
    W.ledB:SetScript("OnClick", function() H.popup("ledger") end)

    W.needC = H.card(p, L["Needs"])
    for i = 1, 2 do
        local r = {}
        r.ib = W.needC:CreateTexture(nil, "ARTWORK"); r.ib:SetColorTexture(0.75, 0.58, 0.32, 0.9); r.ib:SetSize(32, 32)
        r.icon = W.needC:CreateTexture(nil, "ARTWORK", nil, 2); r.icon:SetSize(30, 30); r.icon:SetPoint("CENTER", r.ib); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = H.T(W.needC, 15, K.CREAM); r.v = H.T(W.needC, 15, K.IVORY, nil, "RIGHT"); r.short = H.T(W.needC, 13, { 1, 0.55, 0.25 }, nil, "RIGHT")
        r.track = W.needC:CreateTexture(nil, "ARTWORK"); r.track:SetColorTexture(0, 0, 0, 0.6); r.track:SetHeight(6)
        r.fill = W.needC:CreateTexture(nil, "ARTWORK", nil, 2); r.fill:SetColorTexture(0.92, 0.48, 0.18, 1); r.fill:SetHeight(6); r.fill:SetPoint("LEFT", r.track, "LEFT")
        W.needs[i] = r
    end
    W.needNone = H.T(W.needC, 15, K.SOFT); W.needNone:SetPoint("TOPLEFT", 18, -58); W.needNone:SetWordWrap(true)
    W.needB = H.btn(W.needC, 150, 30, "ld_btn_dark", L["View all needs"], 15); W.needB:Fit(140); W.needB:SetPoint("BOTTOM", 0, 14)
    W.needB:SetScript("OnClick", function() H.popup("needs") end)

    W.reqC = H.card(p, L["Requests"])
    W.reqIc = W.reqC:CreateTexture(nil, "ARTWORK"); W.reqIc:SetTexture("Interface\\Icons\\INV_Helmet_01"); W.reqIc:SetSize(40, 40); W.reqIc:SetPoint("TOPLEFT", 18, -58)
    W.reqIc:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.reqT = H.T(W.reqC, 17, K.CREAM); W.reqT:SetPoint("LEFT", W.reqIc, "RIGHT", 12, 6)
    W.reqS = H.T(W.reqC, 13, K.SOFT); W.reqS:SetPoint("TOPLEFT", W.reqT, "BOTTOMLEFT", 0, -3)
    W.reqB = H.btn(W.reqC, 150, 30, "ld_btn_dark", L["View requests"], 15); W.reqB:Fit(140); W.reqB:SetPoint("BOTTOM", 0, 14)
    W.reqB:SetScript("OnClick", function() H.popup("requests") end)

    W.clC = H.card(p, L["Cleanup (officers only)"])
    W.clT = H.T(W.clC, 15, K.IVORY); W.clT:SetPoint("TOPLEFT", 18, -54); W.clT:SetWordWrap(true)
    W.clMark = H.btn(W.clC, 170, 30, "ld_btn_dark", L["Mark all suggested"], 14); W.clMark:Fit(150)
    W.clClear = H.btn(W.clC, 120, 30, "ld_btn_dark", L["Clear marks"], 14); W.clClear:Fit(100)
    W.clOpen = H.btn(W.clC, 150, 30, "ld_btn_gold", L["Open Cleanup"], 14); W.clOpen:Fit(130)
    W.clMark:SetScript("OnClick", function()
        local CL = GuildOS.GuildBankCleanup
        if CL then local n = CL:MarkSuggested(); GuildOS:Print(string.format(L["%d items marked to go."], n or 0)); api.Draw() end
    end)
    W.clClear:SetScript("OnClick", function() local CL = GuildOS.GuildBankCleanup; if CL then CL:ClearMarks(); api.Draw() end end)
    W.clOpen:SetScript("OnClick", function() H.popup("cleanup") end)

    function H.paintCards()
        local db = B:Store()
        local officer = isOfficer() and GuildOS.GuildBankCleanup ~= nil
        local bottomY = 10
        local total = (p:GetWidth() or 1800) - 24
        local n = officer and 5 or 4
        local fr = officer and { 0.22, 0.20, 0.20, 0.16, 0.22 } or { 0.28, 0.24, 0.26, 0.22 }
        local cards = officer and { W.goldC, W.topC, W.needC, W.reqC, W.clC } or { W.goldC, W.topC, W.needC, W.reqC }
        W.clC:SetShown(officer)
        local x = 12
        local avail = total - (n - 1) * 10
        for i, c in ipairs(cards) do
            local cw = math.floor(avail * fr[i])
            c:ClearAllPoints(); c:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", x, 34); c:SetSize(cw, 196)
            x = x + cw + 10
        end
        -- gold over 30 days
        local readings, nowT = db.money or {}, GetServerTime()
        local perDay, maxM, minM = {}, 0, nil
        for _, r in ipairs(readings) do
            local d = math.floor((nowT - r.t) / 86400)
            if d >= 0 and d < CHART_DAYS then perDay[CHART_DAYS - d] = r.m end
        end
        local last
        for i = 1, CHART_DAYS do
            if perDay[i] then last = perDay[i] elseif last then perDay[i] = last end
            if perDay[i] then maxM = math.max(maxM, perDay[i]); minM = math.min(minM or perDay[i], perDay[i]) end
        end
        local gw = W.goldC:GetWidth() - 36
        local bw = math.max(2, math.floor(gw / CHART_DAYS) - 3)
        for i, b in ipairs(W.bars) do
            local v = perDay[i]
            b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", W.goldC, "BOTTOMLEFT", 18 + (i - 1) * (bw + 3), 40); b:SetWidth(bw)
            b:SetShown(v ~= nil and maxM > 0)
            if v and maxM > 0 then b:SetHeight(math.max(2, 100 * v / maxM)) end
        end
        for i, fs in ipairs(W.goldDays) do
            local d = CHART_DAYS - (i - 1) * 9.67
            fs:ClearAllPoints()
            if i == 1 then fs:SetJustifyH("LEFT"); fs:SetPoint("BOTTOMLEFT", W.goldC, "BOTTOMLEFT", 18, 16)
            elseif i == 4 then fs:SetJustifyH("RIGHT"); fs:SetPoint("BOTTOMRIGHT", W.goldC, "BOTTOMRIGHT", -18, 16)
            else fs:SetJustifyH("CENTER"); fs:SetPoint("BOTTOM", W.goldC, "BOTTOMLEFT", 18 + (i - 1) * gw / 3, 16) end
            fs:SetText(date("%b %d", nowT - (CHART_DAYS - math.floor((i - 1) * (CHART_DAYS - 1) / 3) - 1) * 86400))
        end
        local weekAgo
        for _, r in ipairs(readings) do if r.t <= nowT - 7 * 86400 then weekAgo = r.m end end
        if db.moneyNow and weekAgo then
            local d = db.moneyNow - weekAgo
            W.goldDelta:SetText((d >= 0 and "|cff5fd35f+" or "|cffff6a4a-") .. gold(math.abs(d)):gsub("|r", "|r" .. (d >= 0 and "|cff5fd35f" or "|cffff6a4a")) .. "|r |cffb9ab8e" .. L["7d"] .. "|r")
        else W.goldDelta:SetText("") end

        -- top contributors
        local list = {}
        for name, r in pairs(B:Contributions(30)) do
            local score = r.di + r.dg / 10000
            if score > 0 then list[#list + 1] = { name = name, r = r, score = score } end
        end
        table.sort(list, function(a, b) return a.score > b.score end)
        W.topNone:SetShown(#list == 0); W.topNone:SetText(L["No deposits in 30 days."])
        local tw = W.topC:GetWidth()
        for i, r in ipairs(W.tops) do
            local e = list[i]
            local yy = 56 + (i - 1) * 32
            r.n:ClearAllPoints(); r.n:SetPoint("TOPLEFT", 18, -yy)
            r.v:ClearAllPoints(); r.v:SetPoint("TOPRIGHT", W.topC, "TOPRIGHT", -18, -yy)
            r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 42, -yy); r.name:SetPoint("RIGHT", r.v, "LEFT", -10, 0)
            if e then
                local cc = classColor(e.name)
                r.n:SetText(i .. "."); r.name:SetText(shortName(e.name)); r.name:SetTextColor(cc.r, cc.g, cc.b)
                r.v:SetText(string.format(L["%d items"], e.r.di) .. (e.r.dg > 0 and ("  " .. gold(e.r.dg)) or ""))
            else r.n:SetText(""); r.name:SetText(""); r.v:SetText("") end
        end

        -- needs
        local rows = B:NeedRows()
        local short = {}
        for _, r in ipairs(rows) do if r.have < r.n then short[#short + 1] = r end end
        local nw = W.needC:GetWidth()
        W.needNone:SetShown(#short == 0); W.needNone:SetWidth(nw - 36)
        W.needNone:SetText(#rows == 0 and L["No needs set yet."] or L["The bank has everything it needs."])
        for i, r in ipairs(W.needs) do
            local e = short[i]
            local show = e ~= nil
            for _, x in ipairs({ r.ib, r.icon, r.name, r.v, r.short, r.track, r.fill }) do x:SetShown(show) end
            if e then
                local yy = 54 + (i - 1) * 56
                local info = B:ItemInfo(e.id)
                r.ib:ClearAllPoints(); r.ib:SetPoint("TOPLEFT", 18, -yy)
                r.icon:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", r.ib, "TOPRIGHT", 10, -1); r.name:SetWidth(nw - 18 - 32 - 10 - 90)
                local qc = qualityColor(info.quality); r.name:SetText(info.name or ("item:" .. e.id)); r.name:SetTextColor(qc.r, qc.g, qc.b)
                r.v:ClearAllPoints(); r.v:SetPoint("TOPRIGHT", W.needC, "TOPRIGHT", -18, -(yy + 1)); r.v:SetText(e.have .. " / " .. e.n)
                r.short:ClearAllPoints(); r.short:SetPoint("TOPRIGHT", r.v, "BOTTOMRIGHT", 0, -2); r.short:SetText(string.format(L["%d short"], e.n - e.have))
                r.track:ClearAllPoints(); r.track:SetPoint("TOPLEFT", r.ib, "BOTTOMRIGHT", 10, 8); r.track:SetPoint("RIGHT", W.needC, "RIGHT", -80, 0)
                r.fill:SetWidth(math.max(1, (r.track:GetWidth() or 100) * math.min(1, e.have / e.n)))
            end
        end

        -- requests
        local open, names = 0, {}
        for _, r in ipairs(B:RequestRows()) do
            if r.st == "open" then
                open = open + 1
                if #names < 3 then names[#names + 1] = shortName(r.who) end
            end
        end
        W.reqT:SetText(open == 1 and L["1 open request"] or string.format(L["%d open requests"], open))
        W.reqS:SetText(#names > 0 and table.concat(names, ", ") or L["Right-click an item to ask for it."])
        W.reqS:SetWidth(W.reqC:GetWidth() - 90)

        -- cleanup
        if officer then
            local CL = GuildOS.GuildBankCleanup
            local crows = CL:Rows()
            local items, value, slots = CL:Summary(crows)
            local owed = CL:Owed()
            W.clT:SetWidth(W.clC:GetWidth() - 36)
            W.clT:SetText(string.format("|cffb9ab8e%s|r %d  \194\183  %s  \194\183  +%d %s\n|cffb9ab8e%s|r %d%s", L["To sell:"], items or 0,
                (value or 0) > 0 and gold(value) or "\226\128\148", slots or 0, L["slots"], L["Marked:"], CL:MarkedCount() or 0,
                (owed or 0) > 0 and ("  \194\183  " .. string.format(L["%s to deposit"], gold(owed))) or ""))
            local cw = W.clC:GetWidth()
            W.clMark:ClearAllPoints(); W.clMark:SetPoint("TOPLEFT", 18, -104)
            W.clClear:ClearAllPoints(); W.clClear:SetPoint("LEFT", W.clMark, "RIGHT", 6, 0)
            W.clOpen:ClearAllPoints(); W.clOpen:SetPoint("BOTTOM", W.clC, "BOTTOM", 0, 14)
            if cw < 330 then W.clClear:ClearAllPoints(); W.clClear:SetPoint("TOPLEFT", W.clMark, "BOTTOMLEFT", 0, -6) end
        end
    end

    ------------------------------------------------------------------ the draw
    W.hint = H.T(p, 14, K.SOFT); W.hint:SetPoint("BOTTOMLEFT", 16, 10)
    W.hint:SetText(L["Shift-click: link in chat  \194\183  Right-click: ask for it  \194\183  Alt-click (officers): set a need"])
    W.count = H.T(p, 14, K.SOFT, nil, "RIGHT"); W.count:SetPoint("BOTTOMRIGHT", -16, 10)

    function H.layout()
        local note = nil
        local EKO = GuildOS.EKO
        if EKO and EKO.GetShared then
            local n = EKO:GetShared("banknote")
            note = type(n) == "table" and n.text or nil
            if note then W.noteT:SetText(note .. (n.by and ("   |cffb9ab8e\226\128\148 " .. shortName(n.by) .. "|r") or "")) end
        end
        W.noteB:SetShown(isOfficer() and EKO ~= nil)
        W.noteB.label:SetText(note and L["Edit Note"] or L["Create Note"])
        local y = 74
        W.note:SetShown(note ~= nil)
        if note then
            W.note:ClearAllPoints(); W.note:SetPoint("TOPLEFT", 12, -y); W.note:SetPoint("TOPRIGHT", -12, -y)
            y = y + 42
        end
        W.searchBg:ClearAllPoints(); W.searchBg:SetPoint("TOPLEFT", 12, -y)
        W.sortB:ClearAllPoints(); W.sortB:SetPoint("LEFT", W.searchBg, "RIGHT", 10, 0)
        W.groupB:ClearAllPoints(); W.groupB:SetPoint("LEFT", W.sortB, "RIGHT", 8, 0)
        local sortLabel
        for _, s in ipairs(SORTS) do if s[1] == S.sort then sortLabel = s[2] end end
        W.sortB.label:SetText(sortLabel or "")
        W.groupB.label:SetText(S.group == "all" and L["All categories"] or L[GROUP_LABEL[S.group]])
        y = y + 42
        local total = (p:GetWidth() or 1800) - 24
        local leftW = math.floor(total * 0.54)
        W.inv:ClearAllPoints(); W.inv:SetPoint("TOPLEFT", 12, -y); W.inv:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 34 + 196 + 10); W.inv:SetWidth(leftW)
        W.tabc:ClearAllPoints(); W.tabc:SetPoint("TOPLEFT", W.inv, "TOPRIGHT", 10, 0); W.tabc:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 34 + 196 + 10)
    end

    api.Draw = function()
        if not p:IsVisible() then return end
        local steps = { H.layout, H.paintCards, H.paintInventory, H.paintTab }
        for _, f in ipairs(steps) do
            local ok, err = pcall(f)
            if not ok then W.count:SetText("|cffff5555" .. tostring(err) .. "|r") end
        end
    end
    p.Draw = api.Draw

    GuildOS.GuildBank.uiRefresh = function()
        GuildOS:Coalesce("gbank.ui", 0.3, function()
            if p:IsVisible() then GuildOS:SafeCall(api.Draw) end
            for _, pop in pairs(popups) do
                if pop:IsShown() and pop.body.Draw then GuildOS:SafeCall(pop.body.Draw) end
            end
        end)
    end
    p:SetScript("OnShow", function() api.Draw(); C_Timer.After(0.05, api.Draw) end)
    p:SetScript("OnSizeChanged", function() api.Draw() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(p, function() api.Draw() end) end
    container.SelectSub = function(key)
        if key and BUILD[key] and key ~= "tabs" then H.popup(key) end
    end
    container.ActiveSub = function() return "inventory" end
    container.panels = { inventory = p }
    C_Timer.After(0.05, api.Draw)
end


function GuildOS:CreateGuildBankPanel(container, _mainFrame)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return buildBankArt(container) end
    local subBar = CreateFrame("Frame", nil, container)
    subBar:SetPoint("TOPLEFT", 0, 0)
    subBar:SetPoint("TOPRIGHT", 0, 0)
    subBar:SetHeight(SUB_H)
    UI:StyleSubTabBar(subBar)

    local SUBS = {
        { key = "inventory", label = L["Inventory"], build = buildInventory },
        { key = "tabs",      label = L["Tabs"],      build = buildTabs },
        { key = "ledger",    label = L["Ledger"],    build = buildLedger },
        { key = "needs",     label = L["Needs"],     build = buildNeeds },
        { key = "requests",  label = L["Requests"],  build = buildRequests },
        -- Officers only: what to take out and sell.
        -- Always there (the officer check runs when it draws: the roster may not be in when the window
        -- is built); a member sees why it is empty.
        { key = "cleanup",   label = L["Cleanup"],   build = buildCleanup, absent = not GuildOS.GuildBankCleanup },
    }
    local panels, tabs, built = {}, {}, {}
    local active
    local api = {}

    local function select(key)
        local ok = false
        for _, s in ipairs(SUBS) do if s.key == key and not s.absent then ok = true end end
        if not ok then key = "inventory" end
        active = key
        for _, t in ipairs(tabs) do t:SetActive(t.key == key) end
        for k, p in pairs(panels) do if k ~= key then p:Hide() end end
        local p = panels[key]
        if not built[key] then
            built[key] = true
            for _, s in ipairs(SUBS) do if s.key == key then s.build(p, api) end end
        end
        p:Show()
        if p.Draw then GuildOS:SafeCall(p.Draw) end
    end
    api.Prefill = function(key, id)
        select(key)
        if panels[key].Prefill then panels[key].Prefill(id) end
    end

    local prev
    for _, s in ipairs(SUBS) do
      if not s.absent then
        local p = CreateFrame("Frame", nil, container)
        p:SetPoint("TOPLEFT", 0, -SUB_H)
        p:SetPoint("BOTTOMRIGHT", 0, 0)
        p:Hide()
        p:SetScript("OnShow", function(self) if self.Draw then GuildOS:SafeCall(self.Draw) end end)
        panels[s.key] = p
        local tab = UI:CreateTab(subBar, s.label, 100, true)
        if prev then tab:SetPoint("LEFT", prev, "RIGHT", 2, 0) else tab:SetPoint("LEFT", 4, 0) end
        tab.key = s.key
        tab:SetScript("OnClick", function() select(s.key) end)
        tabs[#tabs + 1] = tab
        prev = tab
      end
    end

    -- Redraw what shows, at most a few times a second while the bank is busy.
    GuildOS.GuildBank.uiRefresh = function()
        if not container:IsVisible() then return end
        GuildOS:Coalesce("gbank.ui", 0.3, function()
            local p = active and panels[active]
            if p and p:IsVisible() and p.Draw then GuildOS:SafeCall(p.Draw) end
        end)
    end

    container:SetScript("OnShow", function() if not active then select("inventory") end end)
    select("inventory")
    container.SelectSub = select
    container.ActiveSub = function() return active end
    container.panels = panels
end

local bar   -- the bar over the game's guild bank, below

----------------------------------------------------------------------
-- The cleanup drawer beside the game's guild bank (officers, #384): mark what goes, take it out and
-- put the gold back without leaving the bank. The bar's Cleanup button opens and closes it.
----------------------------------------------------------------------
local DRAWER_W  = 320
local DRAWER_ROW_H = 34   -- a row: the item, and why on a second line
local DRAWER_FOOT  = 92   -- the steps, the hint and the button under the list
local drawer, showDrawer

local function buildDrawer()
    local B, CL = Bank(), GuildOS.GuildBankCleanup
    local st = { show = "sell" }
    drawer = CreateFrame("Frame", "GuildOSGuildBankCleanup", UIParent, "BackdropTemplate")
    drawer:SetWidth(DRAWER_W)
    drawer:SetFrameStrata("MEDIUM")   -- the bank's own: open bags beside it stay clickable
    drawer:SetToplevel(true)
    drawer:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(drawer) })
    drawer:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.97)
    drawer:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    drawer:EnableMouse(true)
    drawer:Hide()   -- frames are born shown; the bar's button shows it

    local title = UI:CreateText(drawer, L["Cleanup"], 12)
    GuildOS:ApplyFont(title, 12, "sectionTitle")
    title:SetPoint("TOPLEFT", GAP + 2, -GAP - 2)
    local close = UI:CreateCloseButton(drawer)
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() showDrawer(false) end)
    local summary = UI:CreateText(drawer, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    summary:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    summary:SetPoint("RIGHT", drawer, "RIGHT", -GAP, 0)
    summary:SetJustifyH("LEFT")

    local filters = chipBar(drawer, { { "sell", L["Sell"] }, { "review", L["Review"] }, { "keep", L["Keep"] } },
        function(k) st.show = k; drawer:Draw() end, 92)
    filters:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -GAP)
    filters:SetWidth(3 * 92 + 8)
    filters.Select("sell")
    local all = UI:CreateCheckbox(drawer, L["All suggested"], 16)
    all:SetPoint("TOPLEFT", filters, "BOTTOMLEFT", 0, -6)
    all.checkbox.onChanged = function(_, on) CL:MarkSuggested(not on) end

    local list = makeList(drawer, DRAWER_ROW_H, function(row)
        row.mark = UI:CreateCheckbox(row, "", 14)
        row.mark:SetPoint("LEFT", 4, 0)
        row.mark:SetWidth(18)
        row.mark.checkbox.onChanged = function() toggleMark(row.data) end
        row.icon = UI:CreateIcon(row, ICON)
        row.icon:SetPoint("LEFT", 26, 0)
        row.name = UI:CreateText(row, "", 12)
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 3)
        row.name:SetPoint("RIGHT", row, "RIGHT", -70, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.value = UI:CreateText(row, "", 11)
        row.value:SetPoint("TOPRIGHT", -4, -5)
        row.value:SetJustifyH("RIGHT")
        row.why = UI:CreateText(row, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        row.why:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, -3)
        row.why:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.why:SetJustifyH("LEFT")
        row.why:SetWordWrap(false)
        row:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.data then showItemTooltip(self, self.data.id, self.data.l) end
        end)
        row:SetScript("OnClick", function(self)
            if self.data and IsShiftKeyDown() then linkToChat(self.data.id, self.data.l) else toggleMark(self.data) end
        end)
    end, function(row, r)
        local suffix = string.format(" × %d", r.have)
        if r.verdict == "sell" and r.out < r.have then suffix = suffix .. " · " .. L["Sell"] .. " " .. r.out end
        paintItem(row, r.id, r.l, suffix)
        row.value:SetText(valueText(r))
        row.why:SetText(whyText(r))
        row.mark.checkbox:SetChecked(r.marked)
    end)
    list:SetPoint("TOPLEFT", all, "BOTTOMLEFT", 0, -6)
    list:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", -GAP, DRAWER_FOOT)

    -- The steps, a line on what to do next, and the one button that does it.
    local main = UI:CreateButton(drawer, "", DRAWER_W - 2 * GAP, FIELD_H + 4)
    UI:SetButtonVariant(main, "primary")
    main:SetScript("OnClick", function(self)
        if self.action == "take" then CL:WithdrawMarked() elseif self.action == "deposit" then CL:DepositOwed() end
    end)
    local stop = UI:CreateButton(drawer, L["Stop"], 70, FIELD_H + 4)
    UI:SetButtonVariant(stop, "danger")
    stop:SetPoint("BOTTOMRIGHT", -GAP, GAP)
    stop:SetScript("OnClick", function() CL:StopWithdraw() end)
    local steps = UI:CreateText(drawer, "", 11)
    steps:SetPoint("BOTTOMLEFT", GAP, GAP + FIELD_H + 4 + 8)
    local hint = UI:CreateText(drawer, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    hint:SetPoint("BOTTOMLEFT", steps, "TOPLEFT", 0, 6)
    hint:SetPoint("RIGHT", drawer, "RIGHT", -GAP, 0)
    hint:SetJustifyH("LEFT")

    -- Beside the bank: on its right, or on its left when the screen has no room there.
    function drawer:Dock()
        self:ClearAllPoints()
        local host = GuildBankFrame
        if not (host and host:IsShown()) then
            self:SetPoint("CENTER")
            self:SetHeight(440)
            return
        end
        local right, screen = host:GetRight(), UIParent:GetWidth()
        if right and screen and screen > 0 and screen - right < DRAWER_W + 4 then
            self:SetPoint("TOPRIGHT", host, "TOPLEFT", -4, 0)
            self:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", -4, 0)
        else
            self:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0)
            self:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 4, 0)
        end
    end

    function drawer:Draw(rows)
        if not GuildOS:IsOfficer() then self:Hide(); return end
        rows = rows or CL:Rows()
        local items, value, slots = CL:Summary(rows)
        local markedItems, markedValue = CL:MarkedValue(rows)
        local text = string.format(L["%d to sell · %s · frees %d slots"], items, money(value), slots)
        if markedItems > 0 then
            text = text .. "\n" .. string.format(L["Marked: %d worth %s"], markedItems, money(markedValue))
        end
        summary:SetText(text)
        local counts, shown, allMarked = { sell = 0, review = 0, keep = 0 }, {}, items > 0
        for _, r in ipairs(rows) do
            counts[r.verdict] = (counts[r.verdict] or 0) + 1
            if r.verdict == st.show then shown[#shown + 1] = r end
            if r.verdict == "sell" and not r.marked then allMarked = false end
        end
        for _, b in ipairs(filters.buttons) do b.label:SetText(L[VERDICT[b.key][1]] .. " " .. counts[b.key]) end
        all.checkbox:SetChecked(allMarked)
        all.checkbox:SetEnabled(items > 0)
        list:SetEmptyText(#rows == 0 and emptyBankText() or L["Nothing here: try another verdict above."])
        list:SetData(shown)

        -- 1 take out (marked, or a run under way), 2 sell (stacks out, nothing more marked), 3 gold back.
        local done, total = CL:WithdrawProgress()
        -- What can come out now: a mark no withdrawal can fill (part of a stack, a tab this rank
        -- cannot take from, an item gone) does not hold the steps on 1.
        local owed, takeable, out = CL:Owed(), #CL:Queue(), #CL:Sellable()
        local step = (done and 1) or (owed > 0 and 3) or (out > 0 and takeable == 0 and 2) or 1
        local function lit(n, text) return (n == step and hex(C.gold) or hex(C.textSoft)) .. n .. " " .. text .. "|r" end
        steps:SetText(lit(1, L["Take out"]) .. "  >  " .. lit(2, L["Sell"]) .. "  >  " .. lit(3, L["Gold back"]))
        hint:SetText(out > 0 and string.format(L["%d stacks taken out. Sell them at any vendor with the OutlawOS button."], out) or "")
        stop:SetShown(done ~= nil)
        main:ClearAllPoints()
        main:SetPoint("BOTTOMLEFT", GAP, GAP)
        if done then main:SetPoint("RIGHT", stop, "LEFT", -6, 0) else main:SetPoint("RIGHT", self, "RIGHT", -GAP, 0) end
        if done then
            main.label:SetText(string.format(L["Taking out %d of %d"], done, total))
            main.action = nil
        elseif owed > 0 then
            main.label:SetText(string.format(L["Deposit %s"], CL.MoneyText(owed)))
            main.action = "deposit"
        else
            -- Always a label: an empty button reads as broken.
            main.label:SetText(takeable > 0 and string.format(L["Take out marked (%d)"], takeable)
                or L["Nothing to take out: mark items first"])
            main.action = takeable > 0 and "take" or nil
        end
        main:SetEnabled(main.action ~= nil and not B:SortState())
    end
    return drawer
end

-- Open or close the drawer; the bar redraws, and with it the drawer.
showDrawer = function(on)
    local d = drawer or buildDrawer()
    if on then d:Dock(); d:Show() else d:Hide() end
    if bar then bar:Draw() end
end

----------------------------------------------------------------------
-- The bar under the game's guild bank
----------------------------------------------------------------------
local function buildBar()
    local B = Bank()
    bar = CreateFrame("Frame", "GuildOSGuildBankBar", UIParent, "BackdropTemplate")
    bar:SetHeight(BAR_H + 8)
    bar:SetFrameStrata("HIGH")
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(bar) })
    bar:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.97)
    bar:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    local mark = UI:CreateText(bar, "GUILD OS", 12)
    GuildOS:ApplyFont(mark, 12, "sectionTitle")
    mark:SetPoint("LEFT", 10, 0)
    local one = UI:CreateButton(bar, L["Organize tab"], 120, BAR_H - 4)
    UI:SetButtonVariant(one, "primary")
    one:SetPoint("LEFT", mark, "RIGHT", 12, 0)
    one:SetScript("OnClick", function() B:StartSort(GuildOS.Compat.GuildBankCurrentTab() or 1) end)
    local all = UI:CreateButton(bar, L["Organize all"], 110, BAR_H - 4)
    all:SetPoint("LEFT", one, "RIGHT", 6, 0)
    all:SetScript("OnClick", function() B:StartSort(B:OrganizableTabs()) end)
    local pause = UI:CreateButton(bar, L["Pause"], 70, BAR_H - 4)
    pause:SetPoint("LEFT", one, "RIGHT", 6, 0)
    pause:SetScript("OnClick", function()
        local run = B:SortState()
        if run then B:PauseSort(not run.paused) end
    end)
    local stop = UI:CreateButton(bar, L["Stop"], 70, BAR_H - 4)
    UI:SetButtonVariant(stop, "danger")
    stop:SetPoint("LEFT", pause, "RIGHT", 6, 0)
    stop:SetScript("OnClick", function() B:StopSort("cancel") end)
    local open = UI:CreateButton(bar, L["Open in OutlawOS"], 130, BAR_H - 4)
    open:SetPoint("RIGHT", -6, 0)
    open:SetScript("OnClick", function() if UI.OpenWindow then UI:OpenWindow("bank", "tabs") end end)
    -- The cleanup (officers): opens the drawer beside the bank, where all of it happens.
    local CL = GuildOS.GuildBankCleanup
    local take = UI:CreateButton(bar, L["Cleanup"], 130, BAR_H - 4)
    take:SetPoint("RIGHT", open, "LEFT", -6, 0)
    take:SetScript("OnClick", function() showDrawer(not (drawer and drawer:IsShown())) end)
    local status = UI:CreateText(bar, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    status:SetPoint("LEFT", all, "RIGHT", 12, 0)
    status:SetPoint("RIGHT", open, "LEFT", -12, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    local progress = UI:CreateProgressBar(bar, 100, 4)
    progress:SetPoint("BOTTOMLEFT", 1, 1)
    progress:SetPoint("BOTTOMRIGHT", -1, 1)

    -- Where the bar sits: where the player dragged it, or over the top of the game's bank, outside
    -- it (under it, it covered the bank's own log tabs).
    function bar:Place()
        self:ClearAllPoints()
        local pos = GuildOS:GetSetting("gbankBarPos")
        local host = GuildBankFrame
        if type(pos) == "table" and tonumber(pos.x) and tonumber(pos.y) then
            self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
            self:SetWidth(tonumber(pos.w) or BAR_W)
        elseif host and host:IsShown() then
            self:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, 4)
            self:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 4)
        else
            self:SetPoint("TOP", UIParent, "TOP", 0, -120)
            self:SetWidth(BAR_W)
        end
    end

    -- Drag it anywhere; right-click its name to put it back over the bank.
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(self) self:StartMoving() end)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        GuildOS:SetSetting("gbankBarPos", { x = math.floor(self:GetLeft() or 0), y = math.floor(self:GetBottom() or 0),
                                            w = math.floor(self:GetWidth() or BAR_W) })
        self:Place()
    end)
    local grip = CreateFrame("Button", nil, bar)
    grip:SetAllPoints(mark)
    grip:RegisterForClicks("RightButtonUp")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function() bar:StartMoving() end)
    grip:SetScript("OnDragStop", function() bar:GetScript("OnDragStop")(bar) end)
    grip:SetScript("OnClick", function()
        GuildOS:SetSetting("gbankBarPos", nil)
        bar:Place()
    end)
    UI:AddTooltip(grip, "OutlawOS", { L["Drag to move the bar. Right-click to put it back over the bank."] })

    function bar:Draw()
        local run = B:SortState()
        local tab = GuildOS.Compat.GuildBankCurrentTab() or 1
        local withdrawing = GuildOS.GuildBankCleanup and GuildOS.GuildBankCleanup:IsWithdrawing()
        one:SetShown(not run and not withdrawing)
        all:SetShown(not run and not withdrawing)
        pause:SetShown(run ~= nil)
        stop:SetShown(run ~= nil)
        progress:SetShown(run ~= nil)
        local officer = CL and GuildOS:IsOfficer() or false
        local drawerOpen = drawer and drawer:IsShown() or false
        take:SetShown(officer and not run)
        UI:SetSelected(take, drawerOpen)
        if officer and (not run or drawerOpen) then
            local rows = CL:Rows()
            take.label:SetText(string.format(L["Cleanup (%d)"], (CL:Summary(rows))))
            if drawerOpen then drawer:Draw(rows) end
        elseif drawerOpen then
            drawer:Hide()
        end
        local rightOf = (take:IsShown() and take) or open
        status:ClearAllPoints()
        status:SetPoint("LEFT", run and stop or all, "RIGHT", 12, 0)
        status:SetPoint("RIGHT", rightOf, "LEFT", -12, 0)
        if run then
            pause.label:SetText(run.paused and L["Resume"] or L["Pause"])
            local total = math.max(1, run.total or 1)
            progress:SetProgress((run.moves or 0) / total)
            status:SetText(string.format(L["Tab %d: move %d of about %d"], run.tab or tab, run.moves or 0, total)
                .. (#run.queue > 0 and string.format(L[" · %d tabs to go"], #run.queue) or ""))
        else
            local can, why = B:CanOrganize(tab)
            one:SetEnabled(can)
            all:SetEnabled(#B:OrganizableTabs() > 0)
            status:SetText(can and L["Merges stacks and sorts this tab."] or (why or ""))
        end
    end
    return bar
end

-- The bank opened and closed: dock the bar, take it away.
GuildOS.GuildBank.bankOpened = function()
    if GuildOS:GetSetting("gbankBar") == false then return end
    local b = bar or buildBar()
    -- The game builds its bank frame as it opens: place the bar a moment later.
    GuildOS.Compat.After(0.1, function()
        b:Place(); b:Draw(); b:Show()
        -- The cleanup's gold is owed: the drawer opens on that step.
        local CL = GuildOS.GuildBankCleanup
        if CL and GuildOS:IsOfficer() and CL:Owed() > 0 then showDrawer(true) end
    end)
end
GuildOS.GuildBank.bankClosed = function()
    if bar then bar:Hide() end
    if drawer then drawer:Hide() end
end
-- Coalesced like the window: every organize move and every stack taken out asks for a redraw, and
-- an open drawer reads the bank and the bags on each.
GuildOS.GuildBank.barRefresh = function()
    GuildOS:Coalesce("gbank.bar", 0.3, function() if bar and bar:IsShown() then bar:Draw() end end)
end

----------------------------------------------------------------------
-- The bar at a vendor: sell what the cleanup took out of the bank
----------------------------------------------------------------------
local sellBar
local function buildSellBar()
    local CL = GuildOS.GuildBankCleanup
    sellBar = CreateFrame("Frame", "GuildOSGuildBankSellBar", UIParent, "BackdropTemplate")
    sellBar:SetSize(420, BAR_H + 8)
    sellBar:SetFrameStrata("HIGH")
    sellBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(sellBar) })
    sellBar:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.97)
    sellBar:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    local mark = UI:CreateText(sellBar, "GUILD OS", 12)
    GuildOS:ApplyFont(mark, 12, "sectionTitle")
    mark:SetPoint("LEFT", 10, 0)
    local sell = UI:CreateButton(sellBar, "", 200, BAR_H - 4)
    UI:SetButtonVariant(sell, "primary")
    sell:SetPoint("LEFT", mark, "RIGHT", 12, 0)
    sell:SetScript("OnClick", function() CL:SellOut() end)
    local note = UI:CreateText(sellBar, L["Only what came out of the guild bank."], 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    note:SetPoint("LEFT", sell, "RIGHT", 10, 0)
    function sellBar:Draw()
        local list, value = CL:ToSell()
        local n = 0
        for _ in pairs(list) do n = n + 1 end
        self:SetShown(n > 0 and CL:IsMerchantOpen())
        sell.label:SetText(string.format(L["Sell bank items (%d) · %s"], n, CL.MoneyText(value)))
    end
    return sellBar
end

if GuildOS.GuildBankCleanup then
    GuildOS.GuildBankCleanup.merchantOpened = function()
        local b = sellBar or buildSellBar()
        b:ClearAllPoints()
        local host = MerchantFrame
        if host and host:IsShown() then b:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, 4)
        else b:SetPoint("TOP", UIParent, "TOP", 0, -120) end
        b:Draw()
    end
    GuildOS.GuildBankCleanup.merchantClosed = function() if sellBar then sellBar:Hide() end end
    GuildOS.GuildBankCleanup.merchantRefresh = function() if sellBar then sellBar:Draw() end end
end
