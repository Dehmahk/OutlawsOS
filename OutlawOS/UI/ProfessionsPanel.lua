----------------------------------------------------------------------
-- Guild OS - Professions panel (WoW: Forever, issue #33)
--
-- Who in the guild makes what. A rail of professions with their coverage; a Recipes view of
-- every recipe the game has for the profession (who knows it, what it needs, what nobody
-- covers) and a Crafters view of the members with it. A recipe clicked opens in place with its
-- reagents, source and crafters, and the craft order (issue #389). Everything comes from GuildOS.ProfDirectory; this file only draws.
-- Replaces the Recipes panel on Forever (UI/Features.lua).
----------------------------------------------------------------------
if GuildOS.Client.isAnniversary then return end

local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

local RAIL_W     = 176
local RAIL_ROW   = 36
local SIDE       = 10
local TOP        = 8
local TITLE_H    = 30
local TOOLS_H    = 30
local HEADER_H   = 24
local ROW_H      = 24
local FOOTER_H   = 24
local COL_GAP    = 10
local ROW_INSET  = 8
local ROW_GUTTER = 12
local WHITE8     = "Interface\\Buttons\\WHITE8x8"
local QUESTION   = "Interface\\Icons\\INV_Misc_QuestionMark"

local PROF_ICONS = {
    [171] = "Interface\\Icons\\Trade_Alchemy",
    [164] = "Interface\\Icons\\Trade_BlackSmithing",
    [333] = "Interface\\Icons\\Trade_Engraving",
    [202] = "Interface\\Icons\\Trade_Engineering",
    [182] = "Interface\\Icons\\Spell_Nature_NatureTouchGrow",
    [165] = "Interface\\Icons\\Trade_LeatherWorking",
    [186] = "Interface\\Icons\\Trade_Mining",
    [393] = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
    [197] = "Interface\\Icons\\Trade_Tailoring",
    [185] = "Interface\\Icons\\INV_Misc_Food_15",
    [129] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
    [356] = "Interface\\Icons\\Trade_Fishing",
    -- Retail's (issue #167).
    [755] = "Interface\\Icons\\INV_Misc_Gem_01",
    [773] = "Interface\\Icons\\INV_Inscription_Tradeskill01",
}
local ALL_ICON = "Interface\\Icons\\INV_Misc_Book_09"

-- Resolved per resize by UI:ResolveColumns. The same four cell keys serve both views.
local COLUMNS = {
    recipes = {
        { key = "name",  min = 200, weight = 3, priority = 100, required = true },
        { key = "skill", min = 64,  weight = 0, priority = 70 },
        { key = "who",   min = 150, weight = 2, priority = 90,  required = true },
        { key = "req",   min = 140, weight = 1, priority = 40 },
    },
    crafters = {
        { key = "name",  min = 160, weight = 2, priority = 100, required = true },
        { key = "skill", min = 150, weight = 1, priority = 90,  required = true },
        { key = "req",   min = 120, weight = 1, priority = 50 },
        { key = "who",   min = 70,  weight = 0, priority = 60 },
    },
}
local HEADERS = {
    recipes  = { name = L["RECIPE"], skill = L["SKILL"], who = L["CRAFTERS"], req = L["REQUIRES"] },
    crafters = { name = L["MEMBER"], skill = L["LEVEL"], who = L["RECIPES"], req = L["SPECIALIZATION"] },
}

local ART_HEADERS = {
    recipes  = { name = "Item / Recipe", skill = "Skill", who = "Crafters", req = "Requires" },
    crafters = { name = "Member", skill = "Level", who = "Recipes", req = "Specialization" },
}
local function hex(c) return string.format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
local function classHex(class)
    local r, g, b = GuildOS:GetClassColor(class)
    return string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
end

local function itemIcon(id)
    return id and id > 0 and select(10, GuildOS.Compat.GetItemInfo(id)) or nil
end

local function recipeIcon(e)
    return itemIcon(e.out) or select(3, GuildOS.Compat.GetSpellInfo(e.id)) or QUESTION
end

local function sourceText(e)
    if e.src == 3 then return L["Automatic"] end
    if e.src == 2 then
        local link = e.recipeItem and e.recipeItem > 0 and select(2, GuildOS.Compat.GetItemInfo(e.recipeItem))
        return link or L["Recipe item"]
    end
    return L["Trainer"]
end

local function specName(id)
    return id and id > 0 and (GuildOS.Compat.GetSpellInfo(id) or ("#" .. id)) or nil
end

local function stationName(focus)
    local name = focus and focus > 0 and GuildOS.ProfCatalog.stations[focus]
    return name and name ~= "" and L[name] or nil
end

local function requiresText(e)
    local parts = {}
    parts[#parts + 1] = specName(e.spec)
    parts[#parts + 1] = stationName(e.focus)
    return table.concat(parts, " · ")
end

-- The crafters of a recipe, online first, as { name, class, online } from the roster map.
local function crafterList(keys, who)
    local list = {}
    for _, key in ipairs(keys) do
        local w = who[key] or {}
        list[#list + 1] = { key = key, name = w.name or key:match("^([^-]+)") or key, class = w.class,
                            online = w.online == true }
    end
    table.sort(list, function(a, b)
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    return list
end

local function whoText(keys, who, most)
    if #keys == 0 then return "|cff" .. hex(C.red) .. L["nobody"] .. "|r" end
    local list = crafterList(keys, who)
    local parts = {}
    most = most or 3
    for i = 1, math.min(most, #list) do
        local e = list[i]
        parts[i] = e.online and ("|cff" .. classHex(e.class) .. e.name .. "|r") or ("|cff" .. hex(C.labelDim) .. e.name .. "|r")
    end
    local text = table.concat(parts, ", ")
    if #list > most then text = text .. string.format(" |cff%s+%d|r", hex(C.labelDim), #list - most) end
    return text
end

-- What the opened recipe says besides its materials: where it is learned, the skill, the station.
local function metaText(e)
    local parts = { sourceText(e) }
    if e.reqSkill and e.reqSkill > 0 then parts[#parts + 1] = string.format(L["skill %d"], e.reqSkill) end
    parts[#parts + 1] = specName(e.spec)
    parts[#parts + 1] = stationName(e.focus)
    return table.concat(parts, " · ")
end

----------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------
function GuildOS:CreateProfessionsPanel(parent, _win)
    local D = GuildOS.ProfDirectory
    -- The outlaw art (the Crafts reference): a framed rail with Clear Filters, the filter tabs and the
    -- search over a framed table, and the opened recipe shown in the Crafts tab's right column.
    local ART = (GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif) and true or false
    if ART then
        RAIL_W, RAIL_ROW, TOP, TITLE_H, TOOLS_H, HEADER_H, ROW_H, FOOTER_H = 250, 60, 6, 0, 52, 38, 30, 14
        ROW_INSET, ROW_GUTTER = 14, 22
    end
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    panel.art = ART
    local state = { line = nil, mode = "recipes", filter = "all", query = "", results = {}, who = {},
                    open = nil, item = nil }

    ----------------------------------------------------------------
    -- Rail: every profession with its coverage
    ----------------------------------------------------------------
    local rail = CreateFrame("Frame", nil, panel)
    rail:SetPoint("TOPLEFT", SIDE, -TOP)
    rail:SetPoint("BOTTOMLEFT", SIDE, SIDE)
    rail:SetWidth(RAIL_W)
    local railButtons = {}

    local function RailButton(index, line)
        local b = CreateFrame("Button", nil, rail, "BackdropTemplate")
        b:SetSize(RAIL_W, RAIL_ROW - 2)
        b:SetPoint("TOPLEFT", 0, -((index - 1) * RAIL_ROW))
        b:SetBackdrop({ bgFile = WHITE8 })
        b.line = line
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetSize(22, 22)
        icon:SetPoint("LEFT", 6, 0)
        icon:SetTexture(line and PROF_ICONS[line] or ALL_ICON)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local name = UI:CreateText(b, line and D.DisplayName(line) or (ART and "All Professions" or L["All professions"]), 11,
            C.text.r, C.text.g, C.text.b)
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 2)
        name:SetWidth(RAIL_W - 42)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        b.icon, b.name = icon, name
        b.sub = UI:CreateText(b, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
        b.sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, -2)
        b.sub:SetWidth(RAIL_W - 42)
        b.sub:SetJustifyH("LEFT")
        b.sub:SetWordWrap(false)
        b:SetScript("OnClick", function()
            state.line, state.item = line, nil
            panel:Refresh(true)
        end)
        b:SetScript("OnEnter", function(self)
            if state.line ~= self.line then
                self:SetBackdropColor(C.rowHover.r, C.rowHover.g, C.rowHover.b, C.rowHover.a)
            end
        end)
        b:SetScript("OnLeave", function() panel:PaintRail() end)
        if ART then
            local Art = GuildOS.Art
            b:SetBackdropColor(0, 0, 0, 0)
            b:SetScript("OnEnter", nil)
            if line then
                local face = b:CreateTexture(nil, "BACKGROUND", nil, 1); face:SetTexture(Art.Tex("cr_rail_row")); face:SetAllPoints()
            end
            local sel = b:CreateTexture(nil, "BACKGROUND", nil, 3); sel:SetTexture(Art.Tex("ld_sel")); sel:SetAllPoints(); sel:Hide()
            b.artSel = sel
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.92, 0.75, 0.06); hl:SetAllPoints()
            local track = b:CreateTexture(nil, "ARTWORK"); track:SetColorTexture(0.12, 0.10, 0.07, 0.9); track:SetHeight(3)
            local fill = b:CreateTexture(nil, "ARTWORK", nil, 1); fill:SetTexture(Art.Tex("tv_bar")); fill:SetHeight(3)
            b.artTrack, b.artFill = track, fill
            track:SetShown(line ~= nil); fill:SetShown(line ~= nil)
            Art.RefFont(name, line and 16 or 18)
            Art.RefFont(b.sub, 14)
            name:SetTextColor(line and 0.86 or 0.98, line and 0.82 or 0.90, line and 0.74 or 0.72)
            b.sub:SetTextColor(0.93, 0.90, 0.83)
            if not line then icon:Hide() end
        end
        railButtons[#railButtons + 1] = b
    end

    RailButton(1, nil)
    for i, line in ipairs(D.Lines()) do RailButton(i + 1, line) end

    function panel:PaintRail()
        for _, b in ipairs(railButtons) do
            if b.line then
                local cov = D.Coverage(b.line)
                local pct = cov.total > 0 and math.floor(cov.covered * 100 / cov.total + 0.5) or 0
                b.sub:SetText(string.format(L["%d crafters · %d%%"], cov.crafters, pct))
            end
            if ART then
                b:SetBackdropColor(0, 0, 0, 0)
                if b.artSel then b.artSel:SetShown(state.line == b.line and b.line ~= nil) end
                if b.line and b.artFill then
                    local cov = D.Coverage(b.line)
                    local frac = cov.total > 0 and cov.covered / cov.total or 0
                    b.artFill:SetWidth(math.max(1, (b.artTrack:GetWidth() or 100) * frac))
                end
            elseif state.line == b.line then
                b:SetBackdropColor(C.headerBg.r, C.headerBg.g, C.headerBg.b, 1)
            else
                b:SetBackdropColor(0, 0, 0, 0)
            end
        end
        -- Every recipe once: one two professions learn is not counted twice.
        local all = D.CoverageAll()
        railButtons[1].sub:SetText(string.format(L["%d / %d recipes"], all.covered, all.total))
        return all.covered, all.total
    end

    ----------------------------------------------------------------
    -- Main area: title, view tabs, search and filters
    ----------------------------------------------------------------
    local main = CreateFrame("Frame", nil, panel)
    main:SetPoint("TOPLEFT", rail, "TOPRIGHT", 12, 0)
    main:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -SIDE, SIDE)

    local title = UI:CreateTitle(main, "", 14)
    title:SetPoint("TOPLEFT", 0, -2)

    local tabCrafters = UI:CreateTab(main, L["Crafters"], 90, true)
    tabCrafters:SetPoint("TOPRIGHT", 0, 0)
    local tabRecipes = UI:CreateTab(main, L["Recipes"], 90, true)
    tabRecipes:SetPoint("RIGHT", tabCrafters, "LEFT", -4, 0)
    tabRecipes:SetScript("OnClick", function() state.mode = "recipes"; panel:Refresh(true) end)
    -- /outlawos craft: who can craft an item, guild, alliance and realm, as the Recipes tab offers it (#142).
    local finderBtn = UI:CreateButton(main, L["Find a Crafter"], 120, 22)
    finderBtn:SetPoint("RIGHT", tabRecipes, "LEFT", -12, 0)
    finderBtn:SetScript("OnClick", function() if GuildOS.ShowCraftFinder then GuildOS:ShowCraftFinder() end end)
    -- A narrow window cuts the title short rather than lay the button over it.
    title:SetPoint("TOPRIGHT", finderBtn, "TOPLEFT", -8, 1)   -- the tabs are 28 tall, the button 22
    title:SetWordWrap(false)
    title:SetJustifyH("LEFT")
    tabCrafters:SetScript("OnClick", function() state.mode = "crafters"; panel:Refresh(true) end)

    local tools = CreateFrame("Frame", nil, main)
    tools:SetPoint("TOPLEFT", 0, -TITLE_H)
    tools:SetPoint("TOPRIGHT", 0, -TITLE_H)
    tools:SetHeight(TOOLS_H)

    -- The shared field (#371). Its hint is drawn here, as the field's own is (Sans 12 in `textSoft`,
    -- 6px in), because this one also goes when the box is too narrow to hold it.
    local search = UI:CreateInput(tools, 220, 24, { max = 50 })
    search:SetPoint("LEFT", 0, 0)
    local placeholder = UI:CreateText(search, L["Search recipes..."], 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    placeholder:SetPoint("LEFT", 6, 0)
    -- The placeholder only while the box is empty and wide enough to hold it.
    local function paintPlaceholder()
        placeholder:SetShown((search:GetText() or "") == "" and (search:GetWidth() or 0) >= 130)
    end
    -- Hooked, not set: the field keeps its own Escape, focus and text handlers.
    search:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        paintPlaceholder()
        state.query = text
        if text ~= "" then state.item = nil end
        panel:Refresh(true)
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local filterTabs = {}
    local FILTERS = { { "all", L["All"] }, { "guild", L["In the guild"] }, { "gaps", L["Nobody crafts"] } }
    -- Craft orders (issue #389): the recipes I make, and the ones someone ordered.
    if GuildOS.CraftOrders then
        FILTERS[#FILTERS + 1] = { "mine", L["I craft"] }
        FILTERS[#FILTERS + 1] = { "orders", L["With orders"] }
    end
    local previous
    for i = #FILTERS, 1, -1 do
        local key, label = FILTERS[i][1], FILTERS[i][2]
        local t = UI:CreateTab(tools, label, 60, true)
        if previous then t:SetPoint("RIGHT", previous, "LEFT", -4, 0) else t:SetPoint("RIGHT", 0, 0) end
        t.key = key
        t:SetScript("OnClick", function() state.filter = key; panel:Refresh(true) end)
        filterTabs[#filterTabs + 1] = t
        previous = t
    end

    ----------------------------------------------------------------
    -- Header strip and the list
    ----------------------------------------------------------------
    -- The shared table header (#371): no fill, a 1px rule under the column labels.
    local header = UI:CreateTableHeader(main, HEADER_H)
    header:SetPoint("TOPLEFT", tools, "BOTTOMLEFT", 0, -4)
    header:SetPoint("TOPRIGHT", tools, "BOTTOMRIGHT", 0, -4)
    local headerCells = {}
    for _, key in ipairs({ "name", "skill", "who", "req" }) do
        local fs = UI:CreateHeaderText(header, "", 10)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        headerCells[key] = fs
    end

    local list = CreateFrame("Frame", nil, main)
    list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    list:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", 0, FOOTER_H)
    local scroll = CreateFrame("ScrollFrame", "GuildOSProfessionsScroll", list, "FauxScrollFrameTemplate")
    scroll:SetAllPoints()
    UI:SkinScrollBar(scroll, "GuildOSProfessionsScroll")
    -- The opened recipe sits over the rows it takes; what scrolls past the list's edge is cut.
    if list.SetClipsChildren then list:SetClipsChildren(true) end
    local detail = (not ART) and GuildOS.CreateCraftDetail and GuildOS:CreateCraftDetail(list) or nil
    if detail then detail:SetFrameLevel(list:GetFrameLevel() + 5) end

    local empty = UI:CreateText(list, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:SetPoint("CENTER", 0, 20)

    local footer = UI:CreateText(main, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
    footer:SetPoint("BOTTOMLEFT", 0, 4)

    local rows = {}
    local function CreateRow(index)
        local row = CreateFrame("Button", nil, list, "BackdropTemplate")
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 0, -((index - 1) * ROW_H))
        row:SetPoint("TOPRIGHT", -ROW_GUTTER, -((index - 1) * ROW_H))
        row:SetBackdrop({ bgFile = WHITE8 })
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.dot = row:CreateTexture(nil, "OVERLAY")
        row.dot:SetSize(8, 8)
        row.dot:SetTexture(WHITE8)
        row.bar = UI:CreateProgressBar(row, 100, 8)
        for _, k in ipairs({ "t1", "t2", "t3", "t4" }) do
            local fs = row:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(fs, k == "t1" and 11 or 10)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            row[k] = fs
        end

        function row:ApplyColumns(layout, mode)
            local by = layout.byKey
            local c = by.name or { shown = false, x = 0, w = 0 }
            self.icon:ClearAllPoints()
            self.icon:SetPoint("LEFT", ROW_INSET + c.x, 0)
            self.dot:ClearAllPoints()
            self.dot:SetPoint("LEFT", ROW_INSET + c.x + 5, 0)
            self.t1:ClearAllPoints()
            local tx = ART and 36 or 24
            self.t1:SetPoint("LEFT", ROW_INSET + c.x + tx, 0)
            self.t1:SetWidth(math.max(20, c.w - tx))
            local s = by.skill or { shown = false, x = 0, w = 0 }
            self.t2:SetShown(s.shown)
            if s.shown then
                self.t2:ClearAllPoints()
                if mode == "crafters" then
                    self.bar:ClearAllPoints()
                    self.bar:SetPoint("LEFT", ROW_INSET + s.x, 0)
                    self.bar:SetWidth(math.max(20, s.w - 70))
                    self.t2:SetPoint("LEFT", ROW_INSET + s.x + s.w - 64, 0)
                    self.t2:SetWidth(64)
                else
                    self.t2:SetPoint("LEFT", ROW_INSET + s.x, 0)
                    self.t2:SetWidth(s.w)
                end
            end
            self.barAllowed = mode == "crafters" and s.shown
            for key, fs in pairs({ who = self.t3, req = self.t4 }) do
                local col = by[key] or { shown = false, x = 0, w = 0 }
                fs:SetShown(col.shown)
                if col.shown then
                    fs:ClearAllPoints()
                    fs:SetPoint("LEFT", ROW_INSET + col.x, 0)
                    fs:SetWidth(col.w)
                end
            end
        end

        row:SetScript("OnEnter", function(self)
            self:SetBackdropColor(C.rowHover.r, C.rowHover.g, C.rowHover.b, C.rowHover.a)
            local e = self.data
            if e and state.mode == "recipes" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if e.out and e.out > 0 then
                    GameTooltip:SetItemByID(e.out)
                else
                    GameTooltip:SetHyperlink("enchant:" .. e.id)
                end
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function(self)
            local bg = (index % 2 == 0) and C.row2 or C.row1
            self:SetBackdropColor(bg.r, bg.g, bg.b, bg.a)
            GameTooltip:Hide()
        end)
        row:SetScript("OnClick", function(self)
            local e = self.data
            if not (e and state.mode == "recipes" and (detail or panel.artDetail)) then return end
            if IsShiftKeyDown() and e.out and e.out > 0 and HandleModifiedItemClick then
                local _, link = GuildOS.Compat.GetItemInfo(e.out)
                if link then HandleModifiedItemClick(link) end
                return
            end
            if ART then state.open = e.id elseif state.open == e.id then state.open = nil else state.open = e.id end
            state.openTo = nil
            panel:Refresh()
        end)
        if ART then
            local Art = GuildOS.Art
            row:SetBackdropColor(0, 0, 0, 0)
            -- The chosen recipe: a warm gold wash with a gold rule above and below.
            -- On the row itself (under its text), shown and hidden together.
            local parts = {}
            local sel = { SetShown = function(_, on) for _, t in ipairs(parts) do t:SetShown(on) end end }
            local wash = row:CreateTexture(nil, "BACKGROUND", nil, 2); wash:SetAllPoints(); parts[#parts + 1] = wash
            if wash.SetGradient and CreateColor then
                wash:SetTexture("Interface\\Buttons\\WHITE8x8")
                pcall(wash.SetGradient, wash, "HORIZONTAL", CreateColor(0.55, 0.38, 0.12, 0.55), CreateColor(0.30, 0.20, 0.07, 0.15))
            else wash:SetColorTexture(0.45, 0.32, 0.12, 0.40) end
            for _, side in ipairs({ "TOP", "BOTTOM" }) do
                local ln = row:CreateTexture(nil, "BACKGROUND", nil, 3); ln:SetColorTexture(0.91, 0.72, 0.38, 0.9); ln:SetHeight(1)
                ln:SetPoint(side .. "LEFT"); ln:SetPoint(side .. "RIGHT"); parts[#parts + 1] = ln
            end
            local edge = row:CreateTexture(nil, "BACKGROUND", nil, 3); edge:SetColorTexture(0.98, 0.80, 0.42, 1); edge:SetWidth(3)
            edge:SetPoint("TOPLEFT"); edge:SetPoint("BOTTOMLEFT"); parts[#parts + 1] = edge
            sel:SetShown(false)
            row.artSel = sel
            local rule = row:CreateTexture(nil, "BACKGROUND", nil, 1); rule:SetColorTexture(0.62, 0.50, 0.30, 0.22); rule:SetHeight(1)
            rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT")
            row.icon:SetSize(24, 24)
            Art.RefFont(row.t1, 16); Art.RefFont(row.t2, 15); Art.RefFont(row.t3, 15); Art.RefFont(row.t4, 15)
            row:SetScript("OnLeave", function(self) self:SetBackdropColor(0, 0, 0, 0); GameTooltip:Hide() end)
            local enter = row:GetScript("OnEnter")
            row:SetScript("OnEnter", function(self) enter(self); self:SetBackdropColor(1, 0.92, 0.75, 0.05) end)
        end
        rows[index] = row
        return row
    end

    panel.visibleRows = 0
    local function AcquireRows(n)
        for i = #rows + 1, n do CreateRow(i) end
        for i = n + 1, #rows do rows[i]:Hide() end
        panel.visibleRows = n
    end

    function panel:UpdateRows()
        local offset = FauxScrollFrame_GetOffset(scroll)
        local total = #state.results
        local visible = self.visibleRows or 0
        FauxScrollFrame_Update(scroll, total, visible, ROW_H)
        for i = 1, visible do
            local row, e = rows[i], state.results[offset + i]
            row.data = e
            if not e or e.__detail then
                row.data = nil
                row:Hide()
            else
                row:Show()
                local bg = (i % 2 == 0) and C.row2 or C.row1
                if ART then row:SetBackdropColor(0, 0, 0, 0) else row:SetBackdropColor(bg.r, bg.g, bg.b, bg.a) end
                if row.artSel then row.artSel:SetShown(state.mode == "recipes" and e.id == state.open) end
                if state.mode == "recipes" then
                    row.icon:Show()
                    row.dot:Hide()
                    row.bar:Hide()
                    row.icon:SetTexture(recipeIcon(e))
                    row.t1:SetText(e.name .. panel:Badges(e))
                    row.t1:SetTextColor(C.text.r, C.text.g, C.text.b)
                    if ART and e.out and e.out > 0 then
                        -- The name in its item's quality colour, as the reference has it.
                        local q = select(3, GuildOS.Compat.GetItemInfo(e.out))
                        local qc = q and GuildOS.QualityColors and GuildOS.QualityColors[q]
                        if qc and q ~= 1 then row.t1:SetTextColor(qc.r, qc.g, qc.b) end
                    end
                    if e.id == state.open and not ART then
                        row:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
                    end
                    -- A few recipes give no skill: the client's table says 0 for both. The range in
                    -- `text` to `label`, not gold (#371).
                    row.t2:SetText(e.grey > 0 and string.format("|cff%s%d|r–|cff%s%d|r", hex(C.text), e.yellow,
                        hex(C.label), e.grey) or "")
                    row.t3:SetText(whoText(e.crafters, state.who, ART and 2 or 3))
                    row.t4:SetText(requiresText(e))
                    if ART then row.t4:SetTextColor(0.93, 0.90, 0.83) else row.t4:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b) end
                else
                    row.icon:Hide()
                    row.dot:Show()
                    local dc = e.online and C.online or C.offline
                    row.dot:SetVertexColor(dc.r, dc.g, dc.b, e.online and 1 or 0.5)
                    row.t1:SetText("|cff" .. classHex(e.class) .. e.name .. "|r")
                    if e.native then
                        row.bar:Hide()
                        row.t2:SetText("|cff" .. hex(C.labelDim) .. L["no addon"] .. "|r")
                    else
                        row.bar:SetShown(row.barAllowed)
                        row.bar:SetProgress((e.max or 0) > 0 and (e.rank or 0) / e.max or 0)
                        row.t2:SetText(string.format("%d / %d", e.rank or 0, e.max or 0))
                    end
                    row.t3:SetText(e.native and "" or tostring(e.count))
                    row.t4:SetText(specName(e.spec) or "")
                    row.t4:SetTextColor(C.text.r, C.text.g, C.text.b)
                end
            end
        end
        local message
        if total == 0 then
            if state.mode == "crafters" and not state.line then
                message = L["Pick a profession on the left."]
            elseif state.mode == "crafters" then
                message = L["Nobody in the guild has this profession yet."]
            else
                message = L["No recipes match."]
            end
        end
        empty:SetText(message or "")
        empty:SetShown(message ~= nil)
        if detail then
            UI.PlaceDetail(detail, list, state.detailAt, state.detailRows or 0, offset, visible, ROW_H, ROW_GUTTER)
        end
    end

    -- The marks after a recipe's name: I make it, and how many orders ask for it.
    function panel:Badges(e)
        local O = GuildOS.CraftOrders
        if not O then return "" end
        local out = ""
        if state.mine and state.mine[e.id] then out = out .. "  " .. "|cff" .. hex(C.ok) .. L["you craft"] .. "|r" end
        local n = e.out and state.byItem and state.byItem[e.out]
        if n and n > 0 then out = out .. "  " .. "|cff" .. hex(C.gold) .. string.format(L["%d orders"], n) .. "|r" end
        return out
    end

    -- The opened recipe's block: its item, its crafters online first, what it takes.
    function panel:PaintDetail(fresh)
        if ART then
            local d = self.artDetail
            if not d then return end
            local e
            if state.mode == "recipes" and state.open then
                for _, x in ipairs(state.results) do if x.id == state.open then e = x end end
            end
            if not e then d:SetRecipe(nil); return end
            local range = (e.grey or 0) > 0 and string.format("%d\226\128\147%d", e.yellow, e.grey) or nil
            local prof = e.line and D.DisplayName(e.line) or nil
            local req = prof and (range and string.format("%s (%s)", prof, range) or prof) or range
            local extra = requiresText(e)
            if extra and extra ~= "" then req = req and (req .. " \194\183 " .. extra) or extra end
            d:SetRecipe({ id = e.id, item = (e.out and e.out > 0) and e.out or nil, crafters = crafterList(e.crafters, state.who),
                          name = e.name, icon = recipeIcon(e), requires = req, learned = sourceText(e) }, state.openTo, fresh)
            return
        end
        if not detail then return end
        if state.mode ~= "recipes" or not state.open then detail:Hide(); return end
        local e
        for _, x in ipairs(state.results) do if not x.__detail and x.id == state.open then e = x end end
        if not e then detail:Hide(); return end
        local list2 = crafterList(e.crafters, state.who)
        detail:SetRecipe({ id = e.id, item = (e.out and e.out > 0) and e.out or nil, crafters = list2,
                           meta = metaText(e) }, state.openTo, fresh)
    end

    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, function() panel:UpdateRows() end)
    end)

    ----------------------------------------------------------------
    -- State to screen
    ----------------------------------------------------------------
    function panel:Refresh(resetScroll)
        state.who = D.Roster()
        if state.mode == "recipes" then
            local O = GuildOS.CraftOrders
            local base = (state.filter == "mine" or state.filter == "orders") and "guild" or state.filter
            local rows0 = D.RecipeRows(state.line, base, state.item and "" or state.query)
            state.byItem = O and O:OrdersByItem() or {}
            local me = O and O:MyKey()
            state.mine = {}
            for _, e in ipairs(rows0) do
                for _, k in ipairs(e.crafters) do if k == me then state.mine[e.id] = true end end
            end
            local out = {}
            for _, e in ipairs(rows0) do
                local keep = (state.filter ~= "mine" or state.mine[e.id])
                    and (state.filter ~= "orders" or (e.out and (state.byItem[e.out] or 0) > 0))
                    and (not state.item or e.out == state.item)
                if keep then out[#out + 1] = e end
            end
            local at, n
            if UI.WithDetail and not ART then
                out, at, n = UI.WithDetail(out, function(e) return e.id == state.open end, ROW_H)
            end
            state.results, state.detailAt, state.detailRows = out, at, n
            if not at and not ART then state.open = nil end
        else
            state.results = state.line and D.MemberRows(state.line) or {}
            state.detailAt, state.detailRows = nil, nil
        end
        if resetScroll then
            scroll:SetVerticalScroll(0)
            if FauxScrollFrame_SetOffset then FauxScrollFrame_SetOffset(scroll, 0) end
        end
        local itemName = state.item and (GuildOS.Compat.GetItemInfo(state.item) or ("item:" .. state.item))
        title:SetText(itemName and string.format(L["Recipes for %s"], itemName)
            or (state.line and D.DisplayName(state.line)) or L["All professions"])
        tabRecipes:SetActive(state.mode == "recipes")
        tabCrafters:SetActive(state.mode == "crafters")
        tools:SetShown(state.mode == "recipes")
        for _, t in ipairs(filterTabs) do t:SetActive(state.filter == t.key) end
        if ART and self.PaintArtTabs then self:PaintArtTabs() end
        local known, total = self:PaintRail()
        if state.line then
            local cov = D.Coverage(state.line)
            footer:SetText(string.format(L["The guild knows %d of %d recipes · %d crafters"],
                cov.covered, cov.total, cov.crafters))
        else
            footer:SetText(string.format(L["The guild knows %d of %d recipes"], known, total))
        end
        self:Relayout()
        self:PaintDetail()
    end

    -- Open the recipe that makes `itemId` (the Crafts tab's Alt-click, an order's card). False when
    -- the catalog has none.
    function panel:FocusItem(itemId, toKey)
        if #D.ItemRecipes(itemId) == 0 then return false end
        state.mode, state.line, state.filter, state.query, state.item = "recipes", nil, "all", "", itemId
        search:SetText("")
        state.item = itemId          -- the search box's handler cleared it
        state.open = D.ItemRecipes(itemId)[1]
        self:Refresh(true)
        state.openTo = toKey
        self:PaintDetail(true)
        return true
    end

    function panel:Relayout(w, h)
        w = w or parent:GetWidth()
        h = h or parent:GetHeight()
        if not w or not h or w < 1 or h < 1 then return end
        local inner = panel.art and (w - RAIL_W - 18 - 22 - 6 - 20) or (w - SIDE * 2 - RAIL_W - 12)

        -- The rail shrinks its rows to the height it has; the second line goes when they get short.
        local railRow = math.max(20, math.min(RAIL_ROW, math.floor((h - TOP - SIDE - (panel.art and 84 or 0)) / #railButtons)))
        for i, b in ipairs(railButtons) do
            b:SetHeight(railRow - 2)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 0, -((i - 1) * railRow))
            local tall = railRow >= 30
            b.sub:SetShown(tall)
            if panel.art then b.icon:SetSize(tall and 34 or 18, tall and 34 or 18) else b.icon:SetSize(tall and 22 or 16, tall and 22 or 16) end
            b.name:ClearAllPoints()
            if panel.art and not b.line then
                b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -8)
                b.sub:ClearAllPoints(); b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
            elseif panel.art and tall then
                b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, 2)
                b.sub:ClearAllPoints(); b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
            elseif tall then
                b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, 2)
            else
                b.name:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
            end
        end
        panel.railRow = railRow

        -- The search box gives way to the filter tabs in a narrow window; where even that is not
        -- enough, the order filters (issue #389) go first, the chosen one staying.
        local function width(keepAll)
            local sum = 0
            for _, t in ipairs(filterTabs) do
                local extra = t.key == "mine" or t.key == "orders"
                t.fits = keepAll or not extra or state.filter == t.key
                if t.fits then sum = sum + (t:GetWidth() or 0) + 4 end
            end
            return sum
        end
        local filtersW = width(true)
        if inner - filtersW - 12 < 60 then filtersW = width(false) end
        local previousTab
        if ART then
            -- Left to right as the reference has them, the search box on the right.
            for i = #filterTabs, 1, -1 do
                local t = filterTabs[i]
                t:SetShown(t.fits)
                if t.fits then
                    t:ClearAllPoints()
                    if previousTab then t:SetPoint("LEFT", previousTab, "RIGHT", 6, 0) else t:SetPoint("LEFT", 0, 0) end
                    previousTab = t
                end
            end
            search:ClearAllPoints(); search:SetPoint("RIGHT", 0, 0)
            search:SetWidth(math.max(60, math.min(320, inner - filtersW - 24)))
        else
        for _, t in ipairs(filterTabs) do          -- built right to left
            t:SetShown(t.fits)
            if t.fits then
                t:ClearAllPoints()
                if previousTab then t:SetPoint("RIGHT", previousTab, "LEFT", -4, 0) else t:SetPoint("RIGHT", 0, 0) end
                previousTab = t
            end
        end
        search:SetWidth(math.max(60, math.min(220, inner - filtersW - 12)))
        end
        paintPlaceholder()

        local layout = UI:ResolveColumns(COLUMNS[state.mode], inner - ROW_GUTTER - ROW_INSET, COL_GAP)
        for _, col in ipairs(layout) do
            local fs = headerCells[col.key]
            fs:SetShown(col.shown)
            if col.shown then
                fs:ClearAllPoints()
                fs:SetPoint("LEFT", ROW_INSET + col.x, 0)
                fs:SetWidth(col.w)
                fs:SetText(ART and (ART_HEADERS[state.mode][col.key]) or HEADERS[state.mode][col.key])
            end
        end
        local listTop = TOP + TITLE_H + TOOLS_H + 4 + HEADER_H + (ART and 16 or 0)
        AcquireRows(UI:ResolveRows(h - listTop - FOOTER_H - SIDE, ROW_H, 0))
        for i = 1, self.visibleRows do rows[i]:ApplyColumns(layout, state.mode) end
        self:UpdateRows()
    end

    if ART then pcall(GuildOS._ArtProfessions, GuildOS, panel, {
        rail = rail, main = main, title = title, tools = tools, search = search, placeholder = placeholder,
        header = header, headerCells = headerCells, list = list, footer = footer, state = state,
        railButtons = railButtons, filterTabs = filterTabs,
    }) end
    parent:SetScript("OnShow", function() panel:Refresh() end)
    UI:MakeResponsive(parent, function(_, w, h) panel:Relayout(w, h) end)

    -- Items the client had not cached arrive later: repaint names, icons and links once they do.
    local itemEvents = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(itemEvents, "GET_ITEM_INFO_RECEIVED")
    itemEvents:SetScript("OnEvent", function()
        if panel.itemsPending or not parent:IsVisible() then return end
        panel.itemsPending = true
        GuildOS.Compat.After(0.3, function()
            panel.itemsPending = false
            panel:UpdateRows()
            panel:PaintDetail()
        end)
    end)
    panel.itemEvents = itemEvents

    -- Reachable by the caller and by tools/professions-panel.lua, which drives the panel like a user.
    panel.state, panel.railButtons, panel.rows, panel.detail = state, railButtons, rows, detail
    panel.tabRecipes, panel.tabCrafters, panel.search, panel.filterTabs = tabRecipes, tabCrafters, search, filterTabs
    panel.finderBtn, panel.art = finderBtn, ART
    return panel
end


----------------------------------------------------------------------
-- The outlaw art for the catalog: the rail framed with Clear Filters under it, the filter tabs on the
-- cut faces, the search on its dark field, and the table framed under its gold header band.
----------------------------------------------------------------------
function GuildOS:_ArtProfessions(panel, r)
    local Art = GuildOS.Art
    -- The rail
    local railFrame = Art.Ornate(r.rail, 28)
    railFrame:SetPoint("TOPLEFT", -8, 6); railFrame:SetPoint("BOTTOMRIGHT", 8, -6)
    r.rail:ClearAllPoints()
    r.rail:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -14)
    r.rail:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 18, 56)
    for _, b in ipairs(r.railButtons) do
        b:SetWidth(r.rail:GetWidth())
        if b.artTrack then
            b.artTrack:ClearAllPoints(); b.artTrack:SetPoint("BOTTOMLEFT", 52, 6); b.artTrack:SetPoint("BOTTOMRIGHT", -14, 6)
            b.artFill:ClearAllPoints(); b.artFill:SetPoint("LEFT", b.artTrack, "LEFT")
        end
        b.icon:SetSize(34, 34)
        b.name:SetWidth(r.rail:GetWidth() - 64)
        b.sub:SetWidth(r.rail:GetWidth() - 64)
    end
    local clear = CreateFrame("Button", nil, panel); clear:SetHeight(34)
    clear:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 12)
    clear:SetPoint("BOTTOMRIGHT", r.rail, "BOTTOMRIGHT", 2, -44)
    local cf = clear:CreateTexture(nil, "BACKGROUND"); cf:SetTexture(Art.Tex("ld_btn_clear")); cf:SetAllPoints()
    local ch = clear:CreateTexture(nil, "HIGHLIGHT"); ch:SetColorTexture(1, 0.95, 0.8, 0.08); ch:SetPoint("TOPLEFT", 4, -4); ch:SetPoint("BOTTOMRIGHT", -4, 4)
    local cl = clear:CreateFontString(nil, "OVERLAY"); Art.SetSerif(cl, 18, "", "serif"); cl:SetText("Clear Filters")
    cl:SetTextColor(0.98, 0.94, 0.85); cl:SetShadowOffset(1, -1); cl:SetShadowColor(0, 0, 0, 1); cl:SetPoint("CENTER")
    clear:SetScript("OnClick", function()
        r.state.line, r.state.item, r.state.filter = nil, nil, "all"
        if (r.search:GetText() or "") ~= "" then r.search:SetText("") end
        panel:Refresh(true)
    end)

    -- Main: the filter tabs and the search across the top, the table framed under them.
    r.main:ClearAllPoints()
    r.main:SetPoint("TOPLEFT", r.rail, "TOPRIGHT", 22, 0)
    r.main:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -6, 12)
    r.title:Hide()
    for _, t in ipairs(r.filterTabs) do
        t:SetHeight(40)
        local lb = t.label or t.text
        if lb then Art.RefFont(lb, 17) end
        t:SetWidth(math.max(64, (lb and lb:GetStringWidth() or 60) + 34))
        local face = t:CreateTexture(nil, "ARTWORK", nil, 6); face:SetAllPoints(); t.artFace = face
        if lb and lb.SetDrawLayer then lb:SetDrawLayer("OVERLAY", 7) end
        pcall(function() t:SetBackdropColor(0, 0, 0, 0); t:SetBackdropBorderColor(0, 0, 0, 0) end)
        -- The shared tab draws its own selection bits: kept under the face.
        for _, reg in ipairs({ t:GetRegions() }) do
            if reg ~= face and reg ~= lb and reg.GetObjectType and reg:GetObjectType() == "Texture" then reg:SetAlpha(0) end
        end
    end
    function panel:PaintArtTabs()
        for _, t in ipairs(r.filterTabs) do
            local on = r.state.filter == t.key
            t.artFace:SetTexture(Art.Tex(on and "cr_tab_on" or "cr_tab_off"))
            local lb = t.label or t.text
            if lb then lb:SetTextColor(on and 1 or 0.93, on and 0.97 or 0.90, on and 0.88 or 0.83); lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 0.9) end
        end
    end
    local s = r.search
    s:SetHeight(34)
    pcall(function() s:SetBackdropColor(0, 0, 0, 0); s:SetBackdropBorderColor(0, 0, 0, 0) end)
    local sf = s:CreateTexture(nil, "BACKGROUND", nil, 7); sf:SetTexture(Art.Tex("ld_search")); sf:SetAllPoints()
    if s.SetTextInsets then s:SetTextInsets(34, 34, 0, 0) end
    pcall(Art.RefFont, s, 16)
    Art.RefFont(r.placeholder, 16); r.placeholder:ClearAllPoints(); r.placeholder:SetPoint("LEFT", 36, 0)
    s:HookScript("OnEditFocusGained", function(self) pcall(function() self:SetBackdropBorderColor(0, 0, 0, 0) end) end)

    local tf = Art.Ornate(r.main, 30)
    tf:SetPoint("TOPLEFT", r.header, "TOPLEFT", -10, 8)
    tf:SetPoint("BOTTOMRIGHT", r.main, "BOTTOMRIGHT", 0, 0)
    r.header:ClearAllPoints()
    r.header:SetPoint("TOPLEFT", r.tools, "BOTTOMLEFT", 10, -16)
    r.header:SetPoint("TOPRIGHT", r.tools, "BOTTOMRIGHT", -10, -16)
    for _, reg in ipairs({ r.header:GetRegions() }) do
        if reg.GetObjectType and reg:GetObjectType() == "Texture" then reg:SetAlpha(0) end
    end
    local band = r.header:CreateTexture(nil, "BACKGROUND", nil, 2); band:SetTexture(Art.Tex("ld_header")); band:SetAllPoints()
    for _, fs in pairs(r.headerCells) do
        Art.RefFont(fs, 17); fs:SetTextColor(0.98, 0.86, 0.58); fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    end
    r.list:ClearAllPoints()
    r.list:SetPoint("TOPLEFT", r.header, "BOTTOMLEFT", 0, -2)
    r.list:SetPoint("BOTTOMRIGHT", r.main, "BOTTOMRIGHT", -10, 10)
    r.footer:Hide()
    panel:PaintArtTabs()
end
