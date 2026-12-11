----------------------------------------------------------------------
-- Guild OS - Management Panel (Leadership Suite UI)
-- The "Lideran\195\167a" tab: rank management, inactivity report, promotion /
-- trial suggestions, MOTD / Guild Info editing, and the action log.
-- Visual layout only — all data and actions go through GuildOS.GuildManager
-- (Rule 3 / Rule 10).
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Sub-tabs shown across the top of the panel.
local SUBTABS = {
    { key = "chatlookup", label = "Chat Lookup" },     -- People, first chip: what a member said in guild chat (UI/ToolkitPanel.lua, opts.only = "chat"); officers, Co-GM and GM
    { key = "ready",    label = "Ready for Review" },  -- EKO patch (UI/EKO.lua)
    { key = "circle",   label = "Inner Circle" },      -- EKO patch (UI/EKO.lua)
    { key = "desk",     label = "Outlaw Desk" },       -- EKO patch (UI/EKO.lua)
    { key = "toolkit",  label = "Toolkit" },           -- promotions, inactive, milestones, Location of the Week, bounty history, health (UI/ToolkitPanel.lua)
    { key = "quick",    label = "Quick Tools", leadersOnly = true },   -- EKO patch (UI/EKO.lua): leadership only
    { key = "office",   label = "The Office", gmOnly = true },   -- guild master, GM Alt and Co-GM only (UI/TheOffice.lua)
    { key = "suggest",  label = L["Suggestions"] },
    { key = "motd",     label = L["MOTD / Info"] },
    { key = "log",      label = L["Audit Log"] },
    { key = "ban",      label = L["Ban List"] },
    { key = "engage",   label = L["Engagement"] },
    { key = "leave",    label = L["Leave Reports"] },   -- officers read members' time-away requests
    { key = "reports",  label = "Reports" },            -- what members reported from the right-click menu (UI/ReportsPanel.lua)
    { key = "install",  label = "Install OutlawOS" },   -- guildmates not on OutlawOS, with Whisper (UI/InstallPanel.lua)
}

local ROW_H = 26
local TAB_H = 28        -- UI:CreateTab's fixed height
local TAB_MIN_W = 70    -- narrowest a sub-tab may be drawn
local TAB_PAD = 20      -- label padding inside a sub-tab

-- The shared spacing (#371), read as numbers: a test that stubs GuildOS.UI hands back functions.
local GAP = tonumber(UI.GAP) or 8
local GUTTER = tonumber(UI.SCROLL_GUTTER) or 12
local SECTION_ABOVE = 20   -- room over a later section title for the rule drawn 12px above it
local TITLE_H = 24         -- a section title and the gap under it

-- A colour token as the hex an inline |c code takes (#371).
local function hex(c)
    return string.format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

----------------------------------------------------------------------
-- Small builders shared by the sub-panels
----------------------------------------------------------------------
-- A scroll frame + content child that fills its parent panel. It reaches the scroll gutter past the
-- panel's right edge: the child stops that gutter short (BindScrollChildWidth), so the rows end where
-- the screen's other lines do and the bar sits in the margin, never over a row's buttons (#371).
local function MakeScrollList(panel, name)
    local scroll = CreateFrame("ScrollFrame", name, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", GUTTER, 0)
    UI:SkinScrollBar(scroll, name)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    UI:BindScrollChildWidth(scroll, content)
    return scroll, content
end

-- A striped row frame parented to `content`. All text/widgets must be created
-- on the returned frame so a single Hide() clears the row on refresh.
-- Held by both sides, not sized from content:GetWidth(): a list built while its tab is hidden reads a
-- width of 0, and rows sized from it came out negative and invisible (Ranks showed nothing, #371).
local function MakeRow(content, yOff, index, height)
    local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
    row:SetHeight(height or ROW_H)
    row:SetPoint("TOPLEFT", 0, -yOff)
    row:SetPoint("TOPRIGHT", 0, -yOff)
    row:SetBackdrop({ bgFile = WHITE })
    local alt = (index % 2 == 0) and C.row1 or C.row2
    row:SetBackdropColor(alt.r, alt.g, alt.b, alt.a)
    return row
end

-- A group of rows' title, parented to `content`: the shared section title, not a filled band (#371).
-- Held by a strip across the list, so its rule reaches the right edge and a ClearContent hides both.
-- `first`: the list's first title, with no rule; a later one wants SECTION_ABOVE over it.
local function MakeSectionHeader(content, text, yOff, first)
    local f = CreateFrame("Frame", nil, content)
    f:SetHeight(18)
    f:SetPoint("TOPLEFT", 0, -yOff)
    f:SetPoint("TOPRIGHT", 0, -yOff)
    local lbl = UI:CreateSectionTitle(f, text, first)
    lbl:SetPoint("TOPLEFT", 0, 0)
    return f
end

-- A table's column labels on the shared header row (#371): mono labels, no fill, a rule under them.
-- cols: { { text, x }, ... }. Anchored by its top corners at `y` on `parent`.
local function MakeTableHeader(parent, cols, y)
    local header = UI:CreateTableHeader(parent)
    header:SetPoint("TOPLEFT", 0, -y)
    header:SetPoint("TOPRIGHT", 0, -y)
    for _, col in ipairs(cols) do
        local fs = UI:CreateHeaderText(header, col[1], 10)
        fs:SetPoint("LEFT", col[2], 0)
    end
    return header
end

-- Clear all (frame) children of a content holder before a rebuild.
local function ClearContent(content)
    for _, child in pairs({ content:GetChildren() }) do child:Hide() end
end

----------------------------------------------------------------------
-- RANKS sub-panel — promote / demote roster members
----------------------------------------------------------------------
-- A list that draws only the rows that fit, as Members and Professions do (FauxScrollFrame): one frame per
-- visible line, refilled from `data` on every scroll and refresh. Ranks built the whole guild row by row:
-- a 26,000px scroll child the client did not draw at all, and each roster update stacked another 943
-- frames on it (3,764 after four, #371). createRow(parent) makes a row's parts once; fillRow(row, item, i)
-- writes an item into it.
local function MakeVirtualList(holder, name, rowStep, createRow, fillRow)
    local scroll = CreateFrame("ScrollFrame", name, holder, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", GUTTER, 0)   -- the bar in the margin, past the rows' right edge
    UI:SkinScrollBar(scroll, name)
    local list = { data = {}, rows = {} }
    function list:Update()
        local shown = math.max(0, math.floor((holder:GetHeight() or 0) / rowStep))
        for i = #self.rows + 1, shown do
            local row = createRow(holder)
            row:SetPoint("TOPLEFT", 0, -((i - 1) * rowStep))
            row:SetPoint("TOPRIGHT", 0, -((i - 1) * rowStep))
            self.rows[i] = row
        end
        FauxScrollFrame_Update(scroll, #self.data, shown, rowStep)
        local offset = FauxScrollFrame_GetOffset(scroll) or 0
        for i, row in ipairs(self.rows) do
            local item = i <= shown and self.data[offset + i]
            if item then
                fillRow(row, item, offset + i)
                row:Show()
            else
                row:Hide()
            end
        end
    end
    function list:SetData(data)
        self.data = data or {}
        self:Update()
    end
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, rowStep, function() list:Update() end)
    end)
    holder:HookScript("OnSizeChanged", function() list:Update() end)
    return list
end

----------------------------------------------------------------------
-- SUGGESTIONS sub-panel — trial approvals + promotion candidates
----------------------------------------------------------------------
local function BuildSuggestSub(panel)
    local listHolder = CreateFrame("Frame", nil, panel)
    listHolder:SetPoint("TOPLEFT", 0, 0)
    listHolder:SetPoint("BOTTOMRIGHT", 0, 0)
    local _, content = MakeScrollList(listHolder, "GuildOSMgmtSuggestScroll")

    local refresh
    refresh = function()
        ClearContent(content)

        local data = GuildOS.GuildManager:GetSuggestions()
        local yOff = 0

        -- Trials ready for a decision
        MakeSectionHeader(content, format(L["TRIALS READY FOR DECISION  (%d)"], #data.trialsReady), yOff, true)
        yOff = yOff + TITLE_H
        if #data.trialsReady == 0 then
            local none = MakeRow(content, yOff, 1)
            local fs = UI:CreateText(none, L["No trials due."], 10, C.silver.r, C.silver.g, C.silver.b)
            fs:SetPoint("LEFT", 8, 0)
            yOff = yOff + ROW_H + 2
        else
            for idx, t in ipairs(data.trialsReady) do
                local row = MakeRow(content, yOff, idx)
                local nameFS = UI:CreateText(row, t.name, 11, C.text.r, C.text.g, C.text.b)
                nameFS:SetPoint("LEFT", 8, 0)

                local infoFS = UI:CreateText(row,
                    format(L["Day %d  |  %d%% attendance  |  iLvl %s%d"], t.daysSince, t.attendance,
                        t.ilvlDelta >= 0 and "+" or "", t.ilvlDelta),
                    10, C.silver.r, C.silver.g, C.silver.b)
                infoFS:SetPoint("LEFT", 150, 0)

                local key = t.key
                local denyBtn = UI:CreateButton(row, L["Deny"], 56, 18)
                denyBtn:SetPoint("RIGHT", -8, 0)
                denyBtn:SetScript("OnClick", function()
                    GuildOS.TrialTracker:UpdateStatus(key, GuildOS.TrialTracker.STATUS.DENIED)
                    refresh()
                end)

                local okBtn = UI:CreateButton(row, L["Approve"], 64, 18)
                okBtn:SetPoint("RIGHT", denyBtn, "LEFT", -4, 0)
                okBtn:SetScript("OnClick", function()
                    GuildOS.TrialTracker:UpdateStatus(key, GuildOS.TrialTracker.STATUS.APPROVED)
                    refresh()
                end)

                yOff = yOff + ROW_H + 2
            end
        end

        yOff = yOff + SECTION_ABOVE

        -- Promotion candidates
        MakeSectionHeader(content, format(L["PROMOTION CANDIDATES  (%d)"], #data.promoteCandidates), yOff)
        yOff = yOff + TITLE_H
        if #data.promoteCandidates == 0 then
            local none = MakeRow(content, yOff, 1)
            local fs = UI:CreateText(none, L["No candidates (high attendance) right now."], 10, C.silver.r, C.silver.g, C.silver.b)
            fs:SetPoint("LEFT", 8, 0)
            yOff = yOff + ROW_H + 2
        else
            local canPromote = GuildOS.GuildManager:CanPromote()
            for idx, m in ipairs(data.promoteCandidates) do
                local row = MakeRow(content, yOff, idx)
                local cr, cg, cb = GuildOS:GetClassColor(m.class)
                local nameFS = UI:CreateText(row, m.name, 11, cr, cg, cb)
                nameFS:SetPoint("LEFT", 8, 0)

                local rankFS = UI:CreateText(row, m.rankName or "?", 10, C.silver.r, C.silver.g, C.silver.b)
                rankFS:SetPoint("LEFT", 150, 0)

                local attFS = UI:CreateText(row, format(L["%d%% attendance"], m.attendance), 10, C.green.r, C.green.g, C.green.b)
                attFS:SetPoint("LEFT", 300, 0)

                if canPromote then
                    local fullName = m.fullName
                    local promoBtn = UI:CreateButton(row, L["Promote"], 76, 18)
                    promoBtn:SetPoint("RIGHT", -8, 0)
                    promoBtn:SetScript("OnClick", function()
                        GuildOS.GuildManager:Promote(fullName)
                        GuildOS.GuildManager:RefreshUI()
                    end)
                end

                yOff = yOff + ROW_H + 2
            end
        end

        content:SetHeight(math.max(1, yOff))
    end

    return refresh
end

----------------------------------------------------------------------
-- MOTD / GUILD INFO sub-panel
----------------------------------------------------------------------
-- The shared multi-line field (#371); its width comes from its anchors.
-- The MOTD and guild info boxes: a field of fixed height (UI:CreateTextArea), the text in `.edit`.
local function MakeTextArea(parent, height)
    return UI:CreateTextArea(parent, nil, height)
end

-- The MOTD / Info tab. Each field's Save sits on its title row (#19), with its count and state
-- beside it. A row of helpers sits under each field, then a meta line: who last changed it, from the log.
local DISCORD_SHORT = "discord.gg/AdD9kFnQWu"
local CODE_LINE = "The Outlaw Code: respect everyone, keep chat PG-13, no drama or politics, no ninja looting. We use 3 strikes."
local MOTD_MAX, INFO_MAX = 128, 500
local MOTD_FIELD_H, INFO_FIELD_H = 50, 170
local FIELD_GAP, BTN_H, META_H = 6, 22, 28
local STAMP = "%b %d, %I:%M %p"
local MOTD_BLOCK = TITLE_H + FIELD_GAP + MOTD_FIELD_H + FIELD_GAP + BTN_H + FIELD_GAP + META_H

-- A blank save asks first (#8): it clears the text for everyone in the guild.
GuildOS.Dialogs["GUILDOS_TEXT_BLANK"] = {
    text = "%s",
    button1 = L["Save blank"],
    button2 = L["Cancel"],
    OnAccept = function(_, data)
        if data and data.save then data.save() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    showAlert = true,
    preferredIndex = 3,
}

local function stamp(ts) return GuildOS:LocalDate(STAMP, ts or 0) end

-- The newest change this addon logged for an action (#10, #18). Changes made in the game's own
-- panel are not seen here, so the line says "logged here".
local function lastChange(action)
    local e = GuildOS.GuildManager:RecentLog(action, 1)[1]
    if not e then return L["No change logged here yet."] end
    return string.format(L["Last change logged here: by %s, %s."], e.author or "?", stamp(e.timestamp))
end

-- The newest `n` saves of an action as text, for the Recent popup (#5).
local function recentLines(action, n)
    local rows = GuildOS.GuildManager:RecentLog(action, n)
    if #rows == 0 then return L["Nothing logged here yet."] end
    local out = {}
    for _, e in ipairs(rows) do
        out[#out + 1] = string.format("%s, %s:\n%s", stamp(e.timestamp), e.author or "?", e.detail or "")
    end
    return table.concat(out, "\n\n")
end

-- Insert text at the cursor of a field, with a space before it when needed, unless it would pass the limit.
local function insertInto(box, text, max)
    if not text or text == "" then
        GuildOS:Print(L["Nothing to insert."])
        return
    end
    local cur = box:GetText() or ""
    local sep = (cur ~= "" and not cur:match("%s$")) and " " or ""
    local room = max - #cur
    if #sep + #text > room then
        GuildOS:Print(string.format(L["Not enough room: %d characters left."], math.max(0, room)))
        return
    end
    box:SetFocus()
    box:Insert(sep .. text)
end

-- Save, but a blank text asks first (#8).
local function saveWithCheck(text, label, save)
    if (text or ""):match("^%s*$") then
        GuildOS:ShowDialog("GUILDOS_TEXT_BLANK",
            string.format(L["%s is empty. Saving will clear it for everyone in the guild. Save it blank?"], label), nil, { save = save })
        return
    end
    save()
end

-- The text for #announcements (#20): the saved MOTD and info under Discord bold headings, cut to 4,000.
local function announcementText()
    local GM = GuildOS.GuildManager
    local parts = {}
    local motd, info = GM:GetMOTD(), GM:GetGuildInfo()
    if motd ~= "" then parts[#parts + 1] = "**__Message of the Day:__**\n" .. motd end
    if info ~= "" then parts[#parts + 1] = "**__Guild Information:__**\n" .. info end
    if #parts == 0 then return L["The MOTD and guild info are both empty, so there is nothing to copy."] end
    local text = "**OUTLAWOS \226\128\147 GUILD ANNOUNCEMENT**\n\n" .. table.concat(parts, "\n\n")
    if #text > 4000 then text = text:sub(1, 3950) .. "\n\n(cut to fit Discord's limit)" end
    return text
end

-- A field's count and state beside its Save: "42/128  unsaved". At the limit a paste is cut, so say so (#2, #3, #11, #16).
local function paintStatus(fs, box, max, live, extra)
    local cur = box:GetText() or ""
    local text = string.format("%d/%d", #cur, max)
    local col = C.silver
    if box:IsEnabled() then
        if #cur >= max then
            text = text .. "  " .. L["limit reached, the rest is cut"]
            col = C.red
        end
        if cur ~= live then
            text = text .. "  " .. L["unsaved"]
            if col == C.silver then col = C.gold end
        end
        if extra then text = text .. "  " .. extra end
    end
    fs:SetText(text)
    fs:SetTextColor(col.r, col.g, col.b)
end

-- Whether the text runs past the bottom of its field, so the reader knows to open the full text (#12).
-- An edit box cannot report how tall its text is, so a hidden font string of the field's width measures it.
local function moreBelow(measure, box, area)
    if area:GetWidth() < 50 then return false end   -- not laid out yet
    measure:SetWidth(area:GetWidth() - 12)
    measure:SetText(box:GetText() or "")
    return measure:GetStringHeight() > area:GetHeight() - 8
end

local function setOn(btn, on)
    if on then btn:Enable() else btn:Disable() end
end

local function joinLines(a, b)
    if not a or a == "" then return b end
    return a .. "\n" .. b
end

-- A row of small buttons under a field, left to right: { label, width, onClick }.
local function buttonRow(panel, y, items)
    local made, prev = {}, nil
    for i, item in ipairs(items) do
        local b = UI:CreateButton(panel, item[1], item[2], BTN_H)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 0, y) end
        b:SetScript("OnClick", item[3])
        made[i] = b
        prev = b
    end
    return made
end

-- The Movie Night line for the Info field (#17), or "" when none is set up.
local function movieNightLine()
    local EKO = GuildOS.EKO
    return (EKO and EKO.MovieNightHeadline and EKO:MovieNightHeadline()) or ""
end

-- The art version of MOTD / Info (OutlawOS look, the MOTD mockup): three ornate cards. Message of the Day
-- (the field, its count and Save or Edit in guild panel, and its helper buttons), Guild Information (the
-- field, its count, Save Info and its helpers) and Copy for Discord (a preview of the #announcements text
-- with Copy to Discord). Every button does what the classic one does; the classic layout stays the fallback.
local function buildMotdArt(root)
    local Art = GuildOS.Art
    local GM = GuildOS.GuildManager
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.70, 0.66, 0.58 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, DIM = { 0.50, 0.47, 0.42 } }
    local paint, updateAll
    local function refreshLater()
        if C_Timer and C_Timer.After then C_Timer.After(1, function() updateAll() end) end
    end

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function abtn(par, label, minW, h, icon, onClick)
        local b = CreateFrame("Button", nil, par); b:SetHeight(h or 28)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex("ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, 14, K.CREAM, nil, "CENTER")
        local ih = (h or 28) - 12
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(ih, ih); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.icon:SetPoint("LEFT", 12, 0); b.label:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label)
        b:SetWidth(math.max(minW or 60, math.ceil(b.label:GetStringWidth() or 40) + 30 + (icon and ih + 8 or 0)))
        b:SetScript("OnDisable", function(self) self.label:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3]); self.face:SetAlpha(0.55); if self.icon then self.icon:SetDesaturated(true) end end)
        b:SetScript("OnEnable", function(self) self.label:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]); self.face:SetAlpha(1); if self.icon then self.icon:SetDesaturated(false) end end)
        if onClick then b:SetScript("OnClick", onClick) end
        return b
    end
    local function row(par, items, anchorX, anchorY, fromBottom)
        local made, prev = {}, nil
        for i, it in ipairs(items) do
            local b = abtn(par, it[1], it[2], 28, nil, it[3])
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 10, 0)
            elseif fromBottom then b:SetPoint("BOTTOMLEFT", anchorX, anchorY)
            else b:SetPoint("TOPLEFT", anchorX, -anchorY) end
            made[i] = b; prev = b
        end
        return made
    end
    local function card(title, iconPath)
        local c = Art.Ornate(root, 22)
        c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetTexture(iconPath); c.ic:SetSize(52, 52); c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        c.ic:SetPoint("TOPLEFT", 20, -18)
        c.title = T(c, 19, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 88, -16); c.title:SetText(title)
        return c
    end
    -- A dark well with a thin gold edge (the input texture stretches badly at this size).
    local function well(box)
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.018, 0.015, 0.82); bg:SetAllPoints()
        local function edge(p1, p2, w, h)
            local e = box:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.85, 0.66, 0.30, 0.35)
            e:SetPoint(p1); e:SetPoint(p2)
            if w then e:SetWidth(w) else e:SetHeight(h) end
        end
        edge("TOPLEFT", "TOPRIGHT", nil, 1); edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
        edge("TOPLEFT", "BOTTOMLEFT", 1); edge("TOPRIGHT", "BOTTOMRIGHT", 1)
        box.focusEdge = function(on) bg:SetColorTexture(on and 0.04 or 0.02, on and 0.034 or 0.018, on and 0.025 or 0.015, 0.82) end
    end
    -- A scrolling, word-wrapped text field in a dark well.
    local function field(par, maxLetters)
        local box = CreateFrame("Frame", nil, par)
        well(box)
        local sf = CreateFrame("ScrollFrame", nil, box)
        sf:SetPoint("TOPLEFT", 14, -10); sf:SetPoint("BOTTOMRIGHT", -14, 10)
        local e = CreateFrame("EditBox", nil, sf)
        e:SetMultiLine(true); e:SetAutoFocus(false); e:SetWidth(200); e:SetHeight(20)
        GuildOS:ApplyFont(e, 13); e:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        if e.SetSpacing then e:SetSpacing(3) end
        e:HookScript("OnEditFocusGained", function() box.focusEdge(true) end)
        e:HookScript("OnEditFocusLost", function() box.focusEdge(false) end)
        if maxLetters then e:SetMaxLetters(maxLetters) end
        sf:SetScrollChild(e)
        sf:SetScript("OnSizeChanged", function(_, w) e:SetWidth(math.max(50, w or 50)) end)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        e:SetScript("OnCursorChanged", function(_, _, y, _, h)
            y = -(y or 0); h = h or 14
            local top, vis = sf:GetVerticalScroll(), sf:GetHeight()
            if y < top then sf:SetVerticalScroll(y) elseif y + h > top + vis then sf:SetVerticalScroll(y + h - vis) end
        end)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, d)
            local max = math.max(0, e:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 40)))
        end)
        box:EnableMouse(true)
        box:SetScript("OnMouseDown", function() if e:IsEnabled() then e:SetFocus() end end)
        box.edit, box.sf = e, sf
        return box
    end

    ------------------------------------------------------------ Message of the Day
    local mc = card(L["MESSAGE OF THE DAY"], "Interface\\Icons\\INV_Feather_05")
    local motdArea = field(mc, MOTD_MAX)
    local motdBox = motdArea.edit
    local motdBtn = abtn(mc, L["Save MOTD"], 130, 30)
    motdBtn:SetPoint("TOPRIGHT", -18, -12)
    local motdStatus = T(mc, 13, K.IVORY, nil, "RIGHT"); motdStatus:SetPoint("RIGHT", motdBtn, "LEFT", -12, 0)
    motdArea:SetPoint("TOPLEFT", 88, -46); motdArea:SetPoint("TOPRIGHT", -18, -46); motdArea:SetHeight(58)
    local function fillMotd()
        local EKO = GuildOS.EKO
        local b = EKO and EKO.Bounties and EKO:Bounties()
        if not b or type(b.text) ~= "string" or b.text == "" then
            GuildOS:Print(L["There is no Bounty Board this week to fill from."])
            return
        end
        local text = b.text
        if #text > MOTD_MAX then
            text = text:sub(1, MOTD_MAX)
            GuildOS:Print(L["The Bounty Board is longer than the MOTD limit, so it was cut."])
        end
        motdBox:SetText(text)
    end
    local motdRow = row(mc, {
        { L["Copy MOTD"], 110, function() GuildOS:ShowExportPopup(L["MOTD for the game guild panel"], motdBox:GetText() or "", 160) end },
        { L["Recent MOTDs"], 120, function() GuildOS:ShowExportPopup(L["Recent MOTDs"], recentLines("motd", 5), 320) end },
        { L["+ Discord"], 80, function() insertInto(motdBox, DISCORD_SHORT, MOTD_MAX) end },
        { L["Fill from Bounty Board"], 150, fillMotd },
        { L["Revert"], 70, function() motdBox:SetText(GM:GetMOTD()) end },
    }, 20, 14, true)
    local motdMeta = T(mc, 12, K.SOFT, nil, "RIGHT"); motdMeta:SetPoint("BOTTOMRIGHT", -20, 20)
    motdMeta:SetPoint("LEFT", motdRow[5], "RIGHT", 16, 0)
    motdBtn:SetScript("OnClick", function()
        local text = motdBox:GetText() or ""
        saveWithCheck(text, L["The MOTD"], function()
            GM:SetMOTD(text)
            motdBox:ClearFocus()
            refreshLater()
        end)
    end)

    ------------------------------------------------------------ Guild Information
    local ic = card(L["GUILD INFORMATION"], "Interface\\Icons\\INV_Scroll_03")
    local infoArea = field(ic, INFO_MAX)
    local infoBox = infoArea.edit
    local infoBtn = abtn(ic, L["Save Info"], 110, 30)
    infoBtn:SetPoint("TOPRIGHT", -18, -12)
    local infoStatus = T(ic, 13, K.IVORY, nil, "RIGHT"); infoStatus:SetPoint("RIGHT", infoBtn, "LEFT", -12, 0)
    infoArea:SetPoint("TOPLEFT", 88, -46); infoArea:SetPoint("BOTTOMRIGHT", -18, 54)
    local measure = ic:CreateFontString(nil, "ARTWORK"); GuildOS:ApplyFont(measure, 13); measure:SetWordWrap(true); measure:SetSpacing(3); measure:Hide()
    local function restoreInfo()
        local p = GM:PreviousGuildInfo()
        if not p then GuildOS:Print(L["No earlier guild info is kept."]); return end
        GM:RestoreGuildInfo()
        infoBox:SetText(p.text)
        infoBox:ClearFocus()
        refreshLater()
    end
    local infoRow = row(ic, {
        { L["Full text"], 96, function() GuildOS:ShowExportPopup(L["Guild information"], infoBox:GetText() or "", 380) end },
        { L["+ Code"], 90, function() insertInto(infoBox, CODE_LINE, INFO_MAX) end },
        { L["+ Discord"], 100, function() insertInto(infoBox, DISCORD_SHORT, INFO_MAX) end },
        { L["+ Movie night"], 120, function() insertInto(infoBox, movieNightLine(), INFO_MAX) end },
        { L["Restore previous"], 140, restoreInfo },
        { L["Revert"], 70, function() infoBox:SetText(GM:GetGuildInfo()) end },
    }, 88, 14, true)
    local infoMeta = T(ic, 12, K.SOFT, nil, "RIGHT"); infoMeta:SetPoint("BOTTOMRIGHT", -20, 20)
    infoMeta:SetPoint("LEFT", infoRow[6], "RIGHT", 16, 0)
    infoBtn:SetScript("OnClick", function()
        local text = infoBox:GetText() or ""
        saveWithCheck(text, L["The guild info"], function()
            GM:SetGuildInfo(text)
            infoBox:ClearFocus()
            refreshLater()
        end)
    end)

    ------------------------------------------------------------ Copy for Discord
    local dc = card(L["COPY FOR DISCORD"], "Interface\\Icons\\INV_Letter_15")
    local dIc = dc:CreateTexture(nil, "ARTWORK"); dIc:SetTexture(Art.Tex("discord_logo")); dIc:SetSize(24, 24)
    dIc:SetPoint("LEFT", dc.title, "RIGHT", 12, 0)
    local dSub = T(dc, 13, K.IVORY); dSub:SetPoint("TOPLEFT", 88, -42)
    dSub:SetText(L["The saved MOTD and guild info, ready for #announcements. (Max 4,000 characters)"])
    local copyB = abtn(dc, L["Copy to Discord"], 150, 34, "Interface\\Icons\\INV_Letter_15", function()
        GuildOS:ShowExportPopup(L["For #announcements"], announcementText(), 360)
    end)
    copyB:SetPoint("TOPRIGHT", -18, -14)
    local pv = CreateFrame("Frame", nil, dc)
    pv:SetPoint("TOPLEFT", 88, -66); pv:SetPoint("BOTTOMRIGHT", -18, 16)
    well(pv)
    local psf = CreateFrame("ScrollFrame", nil, pv); psf:SetPoint("TOPLEFT", 14, -10); psf:SetPoint("BOTTOMRIGHT", -14, 10)
    local pch = CreateFrame("Frame", nil, psf); pch:SetSize(200, 20); psf:SetScrollChild(pch)
    local pfs = pch:CreateFontString(nil, "OVERLAY"); GuildOS:ApplyFont(pfs, 13)
    pfs:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]); pfs:SetJustifyH("LEFT"); pfs:SetJustifyV("TOP"); pfs:SetWordWrap(true); pfs:SetSpacing(3)
    pfs:SetPoint("TOPLEFT", 0, 0)
    local function sizePreview()
        local w = math.max(50, psf:GetWidth() or 50)
        pch:SetWidth(w); pfs:SetWidth(w)
        pch:SetHeight(math.max(20, (pfs:GetStringHeight() or 20) + 4))
    end
    psf:SetScript("OnSizeChanged", sizePreview)
    psf:EnableMouseWheel(true)
    psf:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, pch:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 40)))
    end)

    ------------------------------------------------------------ layout
    local function layout()
        local H = root:GetHeight()
        if not H or H < 200 then return end
        local G = 8
        local mH = 150
        local rest = H - mH - 2 * G
        local iH = math.max(200, math.floor(rest * 0.55))
        mc:ClearAllPoints(); mc:SetPoint("TOPLEFT", 0, 0); mc:SetPoint("TOPRIGHT", 0, 0); mc:SetHeight(mH)
        ic:ClearAllPoints(); ic:SetPoint("TOPLEFT", mc, "BOTTOMLEFT", 0, -G); ic:SetPoint("TOPRIGHT", mc, "BOTTOMRIGHT", 0, -G); ic:SetHeight(iH)
        dc:ClearAllPoints(); dc:SetPoint("TOPLEFT", ic, "BOTTOMLEFT", 0, -G); dc:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    end
    root:SetScript("OnSizeChanged", layout)

    ------------------------------------------------------------ state
    local function syncFields()
        if not motdBox:HasFocus() then motdBox:SetText(GM:GetMOTD()) end
        if not infoBox:HasFocus() then infoBox:SetText(GM:GetGuildInfo()) end
    end
    paint = function()
        local canMotd, viaGame = GM:CanSetMOTD(), GM:MOTDNeedsGamePanel()
        local motdEditable = canMotd and not viaGame
        if motdEditable then motdBox:Enable() else motdBox:Disable() end
        motdBox:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        motdBtn:SetShown(canMotd)
        motdBtn.label:SetText(viaGame and L["Edit in guild panel"] or L["Save MOTD"])
        motdBtn:SetWidth(math.max(130, math.ceil(motdBtn.label:GetStringWidth() or 60) + 30))
        local motdNote = lastChange("motd")
        if not canMotd then motdNote = L["No permission to edit the MOTD."] end
        motdMeta:SetText(motdNote)
        paintStatus(motdStatus, motdBox, MOTD_MAX, GM:GetMOTD())
        for i = 3, 5 do setOn(motdRow[i], motdEditable) end

        local canInfo = GM:CanSetGuildInfo()
        local liveInfo = GM:GetGuildInfo()
        if canInfo then infoBox:Enable() else infoBox:Disable() end
        infoBtn:SetShown(canInfo)
        measure:SetWidth(math.max(50, (infoArea.sf:GetWidth() or 300)))
        measure:SetText(infoBox:GetText() or "")
        local more = (measure:GetStringHeight() or 0) > (infoArea.sf:GetHeight() or 0) - 4
        paintStatus(infoStatus, infoBox, INFO_MAX, liveInfo, more and L["more below: Full text"] or nil)
        infoMeta:SetText(canInfo and lastChange("info") or L["No permission to edit the info."])
        for i = 2, 6 do setOn(infoRow[i], canInfo) end
        local prev = GM:PreviousGuildInfo()
        setOn(infoRow[5], canInfo and prev ~= nil and prev.text ~= liveInfo)

        pfs:SetText(announcementText())
        sizePreview()
    end
    updateAll = function()
        syncFields()
        layout()
        paint()
    end
    motdBox:HookScript("OnTextChanged", function() paint() end)
    infoBox:HookScript("OnTextChanged", function() paint() end)
    root:HookScript("OnShow", function() updateAll() end)
    return updateAll
end

local function BuildMotdSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
        local ok, res = pcall(buildMotdArt, root)
        if ok and res then return res end
        root:Hide()
        if not ok then GuildOS:Print("OutlawOS MOTD (art): " .. tostring(res)) end
    end
    local paintFields, updateAll          -- assigned below; the buttons call them when they run
    local function refreshLater()
        if C_Timer and C_Timer.After then C_Timer.After(1, function() updateAll() end) end
    end

    ----------------------------------------------------------------
    -- Message of the Day
    ----------------------------------------------------------------
    local motdLabel = UI:CreateSectionTitle(panel, L["MESSAGE OF THE DAY"], true)
    motdLabel:SetPoint("TOPLEFT", 0, 0)
    local motdBtn = UI:CreateButton(panel, L["Save MOTD"], 110, 24)
    motdBtn:SetPoint("TOPRIGHT", 0, 0)
    local motdStatus = UI:CreateText(panel, "", 11, C.silver.r, C.silver.g, C.silver.b)
    motdStatus:SetPoint("RIGHT", motdBtn, "LEFT", -10, 0)

    local motdArea = MakeTextArea(panel, MOTD_FIELD_H)
    motdArea:SetPoint("TOPLEFT", 0, -(TITLE_H + FIELD_GAP))
    motdArea:SetPoint("TOPRIGHT", 0, -(TITLE_H + FIELD_GAP))
    local motdBox = motdArea.edit
    motdBox:SetMaxLetters(MOTD_MAX)

    -- Fill from the week's Bounty Board (#7); the board's text is the only source.
    local function fillMotd()
        local EKO = GuildOS.EKO
        local b = EKO and EKO.Bounties and EKO:Bounties()
        if not b or type(b.text) ~= "string" or b.text == "" then
            GuildOS:Print(L["There is no Bounty Board this week to fill from."])
            return
        end
        local text = b.text
        if #text > MOTD_MAX then
            text = text:sub(1, MOTD_MAX)
            GuildOS:Print(L["The Bounty Board is longer than the MOTD limit, so it was cut."])
        end
        motdBox:SetText(text)
    end

    local motdRowOff = TITLE_H + FIELD_GAP + MOTD_FIELD_H + FIELD_GAP
    local motdRow = buttonRow(panel, -motdRowOff, {
        { L["Copy MOTD"], 96, function()
            GuildOS:ShowExportPopup(L["MOTD for the game guild panel"], motdBox:GetText() or "", 160)
        end },
        { L["Recent MOTDs"], 110, function()
            GuildOS:ShowExportPopup(L["Recent MOTDs"], recentLines("motd", 5), 320)
        end },
        { L["+ Discord"], 86, function() insertInto(motdBox, DISCORD_SHORT, MOTD_MAX) end },
        { L["Fill from Bounty Board"], 150, fillMotd },
        { L["Revert"], 70, function() motdBox:SetText(GuildOS.GuildManager:GetMOTD()) end },
    })

    local motdMeta = UI:CreateText(panel, "", 11, C.silver.r, C.silver.g, C.silver.b)
    motdMeta:SetPoint("TOPLEFT", 0, -(motdRowOff + BTN_H + FIELD_GAP))
    motdMeta:SetPoint("TOPRIGHT", 0, -(motdRowOff + BTN_H + FIELD_GAP))
    motdMeta:SetJustifyH("LEFT")

    motdBtn:SetScript("OnClick", function()
        local text = motdBox:GetText() or ""
        saveWithCheck(text, L["The MOTD"], function()
            GuildOS.GuildManager:SetMOTD(text)
            motdBox:ClearFocus()
            refreshLater()
        end)
    end)

    ----------------------------------------------------------------
    -- Guild Information
    ----------------------------------------------------------------
    local infoTop = MOTD_BLOCK + SECTION_ABOVE
    local infoLabel = UI:CreateSectionTitle(panel, L["GUILD INFORMATION"])
    infoLabel:SetPoint("TOPLEFT", 0, -infoTop)
    local infoBtn = UI:CreateButton(panel, L["Save Info"], 110, 24)
    infoBtn:SetPoint("TOPRIGHT", 0, -infoTop)
    local infoStatus = UI:CreateText(panel, "", 11, C.silver.r, C.silver.g, C.silver.b)
    infoStatus:SetPoint("RIGHT", infoBtn, "LEFT", -10, 0)

    local infoArea = MakeTextArea(panel, INFO_FIELD_H)
    infoArea:SetPoint("TOPLEFT", 0, -(infoTop + TITLE_H + FIELD_GAP))
    infoArea:SetPoint("TOPRIGHT", 0, -(infoTop + TITLE_H + FIELD_GAP))
    local infoBox = infoArea.edit
    infoBox:SetMaxLetters(INFO_MAX)
    local measure = panel:CreateFontString(nil, "ARTWORK")
    GuildOS:ApplyFont(measure, 12)
    measure:SetWordWrap(true)
    measure:Hide()

    -- Restore the text the last save replaced (#15). Restoring keeps what it replaces, so it can be undone.
    local function restoreInfo()
        local GM = GuildOS.GuildManager
        if not GM:PreviousGuildInfo() then
            GuildOS:Print(L["No earlier guild info is kept."])
            return
        end
        local p = GM:PreviousGuildInfo()
        GM:RestoreGuildInfo()
        infoBox:SetText(p.text)
        infoBox:ClearFocus()
        refreshLater()
    end

    local infoRowOff = infoTop + TITLE_H + FIELD_GAP + INFO_FIELD_H + FIELD_GAP
    local infoRow = buttonRow(panel, -infoRowOff, {
        { L["Full text"], 80, function()
            GuildOS:ShowExportPopup(L["Guild information"], infoBox:GetText() or "", 380)
        end },
        { L["+ Code"], 80, function() insertInto(infoBox, CODE_LINE, INFO_MAX) end },
        { L["+ Discord"], 86, function() insertInto(infoBox, DISCORD_SHORT, INFO_MAX) end },
        { L["+ Movie night"], 118, function() insertInto(infoBox, movieNightLine(), INFO_MAX) end },
        { L["Restore previous"], 128, restoreInfo },
        { L["Revert"], 70, function() infoBox:SetText(GuildOS.GuildManager:GetGuildInfo()) end },
    })

    local infoMeta = UI:CreateText(panel, "", 11, C.silver.r, C.silver.g, C.silver.b)
    infoMeta:SetPoint("TOPLEFT", 0, -(infoRowOff + BTN_H + FIELD_GAP))
    infoMeta:SetPoint("TOPRIGHT", 0, -(infoRowOff + BTN_H + FIELD_GAP))
    infoMeta:SetJustifyH("LEFT")

    infoBtn:SetScript("OnClick", function()
        local text = infoBox:GetText() or ""
        saveWithCheck(text, L["The guild info"], function()
            GuildOS.GuildManager:SetGuildInfo(text)
            infoBox:ClearFocus()
            refreshLater()
        end)
    end)

    ----------------------------------------------------------------
    -- Layout and sharing: the copy for #announcements (#20)
    ----------------------------------------------------------------
    local postOff = infoRowOff + BTN_H + FIELD_GAP + META_H + FIELD_GAP * 2
    local postBtn = UI:CreateButton(panel, L["Copy for Discord"], 140, 24)
    postBtn:SetPoint("TOPLEFT", 0, -postOff)
    postBtn:SetScript("OnClick", function()
        GuildOS:ShowExportPopup(L["For #announcements"], announcementText(), 360)
    end)
    local postNote = UI:CreateText(panel, L["The saved MOTD and guild info, ready for #announcements."], 11,
        C.silver.r, C.silver.g, C.silver.b)
    postNote:SetPoint("LEFT", postBtn, "RIGHT", 10, 0)

    ----------------------------------------------------------------
    -- Keeping the fields and their state in step
    ----------------------------------------------------------------
    -- Copy the live texts into the fields, except one the person is typing in.
    local function syncFields()
        local GM = GuildOS.GuildManager
        if not motdBox:HasFocus() then motdBox:SetText(GM:GetMOTD()) end
        if not infoBox:HasFocus() then infoBox:SetText(GM:GetGuildInfo()) end
    end

    -- Paint the counts, the meta lines and which buttons work. Never sets a text, so a text change can call it.
    paintFields = function()
        local GM = GuildOS.GuildManager

        -- On WoW: Forever the game's own panel changes the MOTD (#377): the field only shows it,
        -- greyed (#1), and the button opens that panel.
        local canMotd, viaGame = GM:CanSetMOTD(), GM:MOTDNeedsGamePanel()
        local motdEditable = canMotd and not viaGame
        if motdEditable then motdBox:Enable() else motdBox:Disable() end
        motdArea:SetAlpha(motdEditable and 1 or 0.6)
        motdBtn:SetShown(canMotd)
        motdBtn.label:SetText(viaGame and L["Edit in guild panel"] or L["Save MOTD"])
        local motdNote = ""
        if not canMotd then
            motdNote = L["|cff888888No permission to edit the MOTD.|r"]
        elseif viaGame then
            motdNote = L["On WoW: Forever only the game's guild panel can change the message of the day."]
        end
        motdMeta:SetText(joinLines(motdNote, lastChange("motd")))
        paintStatus(motdStatus, motdBox, MOTD_MAX, GM:GetMOTD())
        setOn(motdRow[3], motdEditable)
        setOn(motdRow[4], motdEditable)
        setOn(motdRow[5], motdEditable)

        local canInfo = GM:CanSetGuildInfo()
        local liveInfo = GM:GetGuildInfo()
        if canInfo then infoBox:Enable() else infoBox:Disable() end
        infoBtn:SetShown(canInfo)
        paintStatus(infoStatus, infoBox, INFO_MAX, liveInfo,
            moreBelow(measure, infoBox, infoArea) and L["more below: Full text"] or nil)
        infoMeta:SetText(joinLines(canInfo and "" or L["|cff888888No permission to edit the info.|r"], lastChange("info")))
        for i = 2, 6 do setOn(infoRow[i], canInfo) end
        local prev = GM:PreviousGuildInfo()
        setOn(infoRow[5], canInfo and prev ~= nil and prev.text ~= liveInfo)
    end

    updateAll = function()
        syncFields()
        paintFields()
    end

    motdBox:HookScript("OnTextChanged", function() paintFields() end)
    infoBox:HookScript("OnTextChanged", function() paintFields() end)

    return updateAll
end

----------------------------------------------------------------------
-- ACTION LOG sub-panel
----------------------------------------------------------------------
GuildOS.MgmtHelpers = { MakeScrollList = MakeScrollList, ClearContent = ClearContent, MakeRow = MakeRow, ROW_H = ROW_H, hex = hex }

-- Status colours only (#371): a demotion is a `warn`, the guild's texts `info`; gold is no status.
local ACTION_LABELS = {
    promote = { txt = L["Promoted"], color = "green" },
    demote  = { txt = L["Demoted"],  color = "warn" },
    kick    = { txt = L["Removed"],  color = "red" },
    motd    = { txt = L["MOTD"],     color = "info" },
    info    = { txt = L["Info"],     color = "info" },
    join    = { txt = L["Joined"], color = "online" },
    leave   = { txt = L["Left"],   color = "offline" },
    trial   = { txt = "Trial",     color = "info" },
}

-- Audit log filters and sorting. Everything is done on the list this client already holds.
local LOG_ACTIONS = { "all", "promote", "demote", "kick", "join", "leave", "trial", "motd", "info" }
local LOG_PERIODS = { { "all", L["Any date"], nil }, { "day", L["Last 24 hours"], 86400 }, { "w", L["Last 7 days"], 7 * 86400 },
                      { "m", L["Last 30 days"], 30 * 86400 }, { "q", L["Last 90 days"], 90 * 86400 } }
local LOG_SORTS = { { "new", L["Newest first"] }, { "old", L["Oldest first"] }, { "who", L["Person A-Z"] },
                    { "act", L["Action A-Z"] }, { "by", L["Done by A-Z"] } }

-- The log's filter/sort state lives here so it stays when the tab is left and re-opened.
local logState = { action = 1, period = 1, sort = 1, person = "", text = "" }
GuildOS.LogFilterState = logState

-- Filter then sort a copy of the entries. Exported so The Office (and tests) can reuse it.
function GuildOS.FilterLog(entries, st, now)
    now = now or (GetServerTime and GetServerTime() or time())
    local act = LOG_ACTIONS[st.action or 1] or "all"
    local span = LOG_PERIODS[st.period or 1] and LOG_PERIODS[st.period or 1][3]
    local person = strtrim(st.person or ""):lower()
    local text = strtrim(st.text or ""):lower()
    local out = {}
    for _, e in ipairs(entries or {}) do
        local ok = true
        if act ~= "all" and e.action ~= act then ok = false end
        if ok and span and (now - (e.timestamp or 0)) > span then ok = false end
        if ok and person ~= "" then
            local t, a = tostring(e.target or ""):lower(), tostring(e.author or ""):lower()
            if not (t:find(person, 1, true) or a:find(person, 1, true)) then ok = false end
        end
        if ok and text ~= "" then
            local blob = (tostring(e.target or "") .. " " .. tostring(e.author or "") .. " " .. tostring(e.detail or "")
                .. " " .. tostring(e.action or "")):lower()
            if not blob:find(text, 1, true) then ok = false end
        end
        if ok then out[#out + 1] = e end
    end
    local key = (LOG_SORTS[st.sort or 1] or LOG_SORTS[1])[1]
    local function lower(v) return tostring(v or ""):lower() end
    table.sort(out, function(x, y)
        local tx, ty = x.timestamp or 0, y.timestamp or 0
        if key == "new" then return tx > ty end
        if key == "old" then return tx < ty end
        local fx, fy
        if key == "who" then fx, fy = lower(x.target), lower(y.target)
        elseif key == "act" then fx, fy = lower(x.action), lower(y.action)
        else fx, fy = lower(x.author), lower(y.author) end
        if fx ~= fy then return fx < fy end
        return tx > ty
    end)
    return out
end

-- Clear wipes this client's copy of the log, so it asks first.
GuildOS.Dialogs["GUILDOS_CLEAR_LOG"] = {
    text = "%s",
    button1 = L["Clear log"],
    button2 = L["Cancel"],
    OnAccept = function(_, data) if data and data.run then data.run() end end,
    timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
}

-- The art version of the Audit Log (OutlawOS look, the Audit Log mockup): a header card, a filter bar
-- (Action, Date, Sort, Reset, Person, Search text, the count and Clear) and the log in a card with sortable
-- When / Action / Person / Done by columns, an icon per action and a short detail. Same filters (logState)
-- and the same GuildOS.FilterLog as the classic tab. Rows are made once and refilled.
local function buildLogArt(root)
    local Art = GuildOS.Art
    local st = logState
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, DIM = { 0.50, 0.47, 0.42 } }
    local ICON = { join = "Interface\\Icons\\INV_Misc_GroupNeedMore", promote = "Interface\\Icons\\INV_Crown_01",
        demote = "Interface\\Icons\\INV_Crown_01", leave = "Interface\\Icons\\Ability_Rogue_Feint",
        kick = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", motd = "Interface\\Icons\\INV_Misc_Note_01",
        info = "Interface\\Icons\\INV_Misc_Note_01", trial = "Interface\\Icons\\INV_Misc_PocketWatch_01" }
    local refresh

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function well(box, a)
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.018, 0.015, a or 0.82); bg:SetAllPoints()
        local function edge(p1, p2, w, h)
            local e = box:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.85, 0.66, 0.30, 0.35)
            e:SetPoint(p1); e:SetPoint(p2)
            if w then e:SetWidth(w) else e:SetHeight(h) end
        end
        edge("TOPLEFT", "TOPRIGHT", nil, 1); edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
        edge("TOPLEFT", "BOTTOMLEFT", 1); edge("TOPRIGHT", "BOTTOMRIGHT", 1)
    end
    local function abtn(par, label, w, h, arrow, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, 14, K.CREAM)
        if arrow then
            b.arrow = T(b, 12, K.CREAM, nil, "RIGHT"); b.arrow:SetPoint("RIGHT", -12, 0); b.arrow:SetText("v")
            b.label:SetPoint("LEFT", 16, 0)
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label or "")
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + (self.arrow and 52 or 30))) end
        function b:SetFace(f2) self.face:SetTexture(Art.Tex(f2)) end
        return b
    end
    local function input(par, w, hint)
        local e = CreateFrame("EditBox", nil, par); e:SetSize(w, 34); e:SetAutoFocus(false); e:SetTextInsets(12, 34, 0, 0)
        GuildOS:ApplyFont(e, 14); e:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]); e:SetMaxLetters(60)
        well(e)
        local ic = e:CreateTexture(nil, "ARTWORK"); ic:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); ic:SetSize(16, 16); ic:SetPoint("RIGHT", -12, 0)
        ic:SetVertexColor(0.93, 0.90, 0.83)
        e.hint = T(e, 14, K.DIM); e.hint:SetPoint("LEFT", 12, 0); e.hint:SetText(hint)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        return e
    end
    local function commas(n)
        local s = tostring(n)
        local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
        return (out:gsub("^,", ""))
    end

    ------------------------------------------------------------ header
    local head = Art.Ornate(root, 22)
    head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(62)
    local hIc = head:CreateTexture(nil, "ARTWORK"); hIc:SetTexture("Interface\\Icons\\INV_Scroll_03"); hIc:SetSize(44, 44)
    hIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); hIc:SetPoint("LEFT", 14, 0)
    local hT = T(head, 22, K.HEAD, "serifBold"); hT:SetPoint("TOPLEFT", 70, -10); hT:SetText(L["AUDIT LOG"])
    local hS = T(head, 13, K.IVORY); hS:SetPoint("TOPLEFT", hT, "BOTTOMLEFT", 0, -4); hS:SetPoint("RIGHT", head, "RIGHT", -16, 0)
    hS:SetText(L["A history of guild activity: joins, leaves, kicks, promotions, demotions and changes to the MOTD and guild info."])

    ------------------------------------------------------------ filter bar
    local fbar = Art.Ornate(root, 18)
    fbar:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8); fbar:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -8); fbar:SetHeight(58)
    local actB = abtn(fbar, "", 150, 34, true); actB:SetPoint("LEFT", 16, 0)
    local perB = abtn(fbar, "", 165, 34, true); perB:SetPoint("LEFT", actB, "RIGHT", 12, 0)
    local sortB = abtn(fbar, "", 165, 34, true); sortB:SetPoint("LEFT", perB, "RIGHT", 12, 0)
    local resetB = abtn(fbar, L["Reset"], 80, 34); resetB:SetPoint("LEFT", sortB, "RIGHT", 12, 0)
    local personBox = input(fbar, 180, L["Person..."]); personBox:SetPoint("LEFT", resetB, "RIGHT", 14, 0)
    local textBox = input(fbar, 210, L["Search text..."]); textBox:SetPoint("LEFT", personBox, "RIGHT", 10, 0)
    local clearB = abtn(fbar, L["Clear"], 80, 34, false, "ld_btn_gold"); clearB:SetPoint("RIGHT", -16, 0)
    local countFS = T(fbar, 15, K.IVORY, nil, "RIGHT"); countFS:SetPoint("RIGHT", clearB, "LEFT", -16, 0)

    ------------------------------------------------------------ list card
    local lc = Art.Ornate(root, 22)
    lc:SetPoint("TOPLEFT", fbar, "BOTTOMLEFT", 0, -8); lc:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    local COLS = { { L["When"], 0, "new" }, { L["Action"], 0.12, "act" }, { L["Person"], 0.28, "who" }, { L["Done by"], 0.50, "by" }, { "", 0.70 } }
    local hdr = CreateFrame("Frame", nil, lc); hdr:SetHeight(32)
    hdr:SetPoint("TOPLEFT", 16, -10); hdr:SetPoint("TOPRIGHT", -26, -10)
    local hl = hdr:CreateTexture(nil, "BORDER"); hl:SetColorTexture(0.85, 0.66, 0.30, 0.35); hl:SetHeight(1); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    local hBtns = {}
    for i, c in ipairs(COLS) do
        if c[3] then
            local b = CreateFrame("Button", nil, hdr); b:SetHeight(28)
            b.t = T(b, 15, K.HEAD, "serifBold"); b.t:SetPoint("LEFT", 0, 0)
            b.key = c[3]
            b:SetScript("OnClick", function()
                if c[3] == "new" then st.sort = (LOG_SORTS[st.sort][1] == "new") and 2 or 1
                else for si, s in ipairs(LOG_SORTS) do if s[1] == c[3] then st.sort = si end end end
                refresh()
            end)
            b:SetScript("OnEnter", function(self) self.t:SetTextColor(1, 1, 1) end)
            b:SetScript("OnLeave", function(self) self.t:SetTextColor(K.HEAD[1], K.HEAD[2], K.HEAD[3]) end)
            hBtns[i] = b
        end
    end
    local sf = CreateFrame("ScrollFrame", nil, lc)
    sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2); sf:SetPoint("BOTTOMRIGHT", -26, 14)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, lc); bar:SetWidth(8); bar:SetPoint("TOPRIGHT", -12, -46); bar:SetPoint("BOTTOMRIGHT", -12, 16)
    bar:SetOrientation("VERTICAL"); bar:SetMinMaxValues(0, 0); bar:SetValue(0)
    local bbg = bar:CreateTexture(nil, "BACKGROUND"); bbg:SetAllPoints(); bbg:SetColorTexture(0, 0, 0, 0.4)
    local thumb = bar:CreateTexture(nil, "ARTWORK"); thumb:SetColorTexture(0.85, 0.66, 0.30, 0.7); thumb:SetSize(8, 40); bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    local function setScroll(v)
        local max = math.max(0, child:GetHeight() - sf:GetHeight())
        v = math.min(max, math.max(0, v))
        bar:SetMinMaxValues(0, max); bar:SetValue(v); sf:SetVerticalScroll(v); bar:SetShown(max > 0)
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d) setScroll(self:GetVerticalScroll() - d * 112) end)
    local empty = T(child, 15, K.SOFT); empty:SetPoint("TOPLEFT", 10, -12)

    local ROW = 28
    local pool = {}
    local function getRow(i)
        local r = pool[i]
        if r then return r end
        r = CreateFrame("Frame", nil, child); r:SetHeight(ROW); r:EnableMouse(true)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        local rhl = r:CreateTexture(nil, "HIGHLIGHT"); rhl:SetAllPoints(); rhl:SetColorTexture(1, 0.95, 0.8, 0.05)
        r.when = T(r, 14, K.IVORY)
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(18, 18); r.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.act = T(r, 14, K.IVORY)
        r.who = T(r, 14, K.IVORY)
        r.by = T(r, 14, K.IVORY)
        r.det = T(r, 13, K.SOFT)
        r:SetScript("OnEnter", function(self)
            local e = self.e
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetText((self.act:GetText() or "") .. (e.target and (": " .. e.target) or ""), 1, 0.82, 0.2)
            GameTooltip:AddLine(GuildOS:LocalDate("%a %b %d, %I:%M %p", e.timestamp or 0), 0.8, 0.8, 0.8)
            if e.author then GameTooltip:AddLine(L["By "] .. e.author, 1, 1, 1) end
            if e.detail and e.detail ~= "" then GameTooltip:AddLine(tostring(e.detail), 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pool[i] = r
        return r
    end
    local function detailOf(e, me)
        local a = e.action
        if a == "promote" or a == "demote" then return e.detail and e.detail ~= "" and ("to " .. tostring(e.detail)) or "" end
        if a == "join" then return e.author and "(via invite)" or "(inviter not seen)" end
        if a == "leave" then return "(left)" end
        if a == "kick" then return "(kick)" end
        if a == "motd" or a == "info" then return "(updated)" end
        return e.detail and tostring(e.detail) or ""
    end

    refresh = function()
        local me = (GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player")
        actB.label:SetText(L["Action: "] .. (st.action == 1 and L["All"] or (ACTION_LABELS[LOG_ACTIONS[st.action]] or {}).txt or LOG_ACTIONS[st.action]))
        perB.label:SetText(L["Date: "] .. LOG_PERIODS[st.period][2])
        sortB.label:SetText(L["Sort: "] .. LOG_SORTS[st.sort][2])
        for _, b in ipairs({ actB, perB, sortB }) do b:Fit(140) end
        actB:SetFace(st.action ~= 1 and "ld_btn_gold" or "ld_btn_dark")
        perB:SetFace(st.period ~= 1 and "ld_btn_gold" or "ld_btn_dark")
        sortB:SetFace(st.sort ~= 1 and "ld_btn_gold" or "ld_btn_dark")
        st.person = personBox:GetText() or ""
        st.text = textBox:GetText() or ""
        local all = GuildOS.GuildManager:GetLog()
        local entries = GuildOS.FilterLog(all, st)
        countFS:SetText(commas(#entries) .. " / " .. commas(#all))
        clearB:SetEnabled(GuildOS:IsOfficer() and #all > 0); clearB:SetAlpha(clearB:IsEnabled() and 1 or 0.45)

        child:SetWidth(math.max(300, sf:GetWidth()))
        local w = math.max(300, child:GetWidth())
        local curKey = LOG_SORTS[st.sort][1]
        for i, c in ipairs(COLS) do
            local b = hBtns[i]
            if b then
                b:ClearAllPoints(); b:SetPoint("LEFT", hdr, "LEFT", c[2] * w + 8, 0)
                local on = (c[3] == curKey) or (c[3] == "new" and curKey == "old")
                local arrow = on and ((curKey == "old") and "  ^" or "  v") or "  -"
                b.t:SetText(c[1] .. arrow); b:SetWidth((b.t:GetStringWidth() or 60) + 6)
            end
        end
        for i, e in ipairs(entries) do
            local r = getRow(i)
            r.e = e
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW); r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
            local function x(ci) return COLS[ci][2] * w + 8 end
            r.when:ClearAllPoints(); r.when:SetPoint("LEFT", r, "LEFT", x(1), 0); r.when:SetWidth(x(2) - x(1) - 6)
            r.ic:ClearAllPoints(); r.ic:SetPoint("LEFT", r, "LEFT", x(2), 0)
            r.act:ClearAllPoints(); r.act:SetPoint("LEFT", r.ic, "RIGHT", 10, 0); r.act:SetWidth(x(3) - x(2) - 34)
            r.who:ClearAllPoints(); r.who:SetPoint("LEFT", r, "LEFT", x(3), 0); r.who:SetWidth(x(4) - x(3) - 8)
            r.by:ClearAllPoints(); r.by:SetPoint("LEFT", r, "LEFT", x(4), 0); r.by:SetWidth(x(5) - x(4) - 8)
            r.det:ClearAllPoints(); r.det:SetPoint("LEFT", r, "LEFT", x(5), 0); r.det:SetWidth(w - x(5) - 8)
            r.when:SetText(GuildOS:DateText(e.timestamp or 0, " %H:%M"))
            local meta = ACTION_LABELS[e.action] or { txt = e.action or "?", color = "silver" }
            local col = C[meta.color] or C.silver
            r.ic:SetTexture(ICON[e.action] or "Interface\\Icons\\INV_Misc_QuestionMark")
            r.ic:SetVertexColor(e.action == "leave" and 0.7 or 1, e.action == "leave" and 0.7 or 1, e.action == "leave" and 0.7 or 1)
            r.act:SetText(meta.txt); r.act:SetTextColor(col.r, col.g, col.b)
            local isText = e.action == "motd" or e.action == "info"
            local who = isText and (e.author or "?") or (e.target or "?")
            if who == me then who = L["You"] end
            local by = e.author or "?"
            if by == me then by = L["You"] end
            r.who:SetText(who)
            local wc = e.action == "leave" and K.SOFT or K.IVORY
            r.who:SetTextColor(wc[1], wc[2], wc[3])
            r.by:SetText(by)
            r.by:SetTextColor((by == "?" and K.SOFT or K.IVORY)[1], (by == "?" and K.SOFT or K.IVORY)[2], (by == "?" and K.SOFT or K.IVORY)[3])
            r.det:SetText(detailOf(e, me))
            r:Show()
        end
        for i = #entries + 1, #pool do pool[i]:Hide(); pool[i].e = nil end
        empty:SetShown(#entries == 0)
        empty:SetText(#all == 0 and L["No actions logged yet."] or L["Nothing matches these filters."])
        child:SetHeight(math.max(10, #entries * ROW + 4))
        setScroll(sf:GetVerticalScroll())
    end

    actB:SetScript("OnClick", function() st.action = st.action % #LOG_ACTIONS + 1; setScroll(0); refresh() end)
    perB:SetScript("OnClick", function() st.period = st.period % #LOG_PERIODS + 1; setScroll(0); refresh() end)
    sortB:SetScript("OnClick", function() st.sort = st.sort % #LOG_SORTS + 1; refresh() end)
    resetB:SetScript("OnClick", function()
        st.action, st.period, st.sort = 1, 1, 1
        personBox:SetText(""); textBox:SetText("")
        refresh()
    end)
    personBox:SetText(st.person or ""); textBox:SetText(st.text or "")
    personBox.hint:SetShown((st.person or "") == ""); textBox.hint:SetShown((st.text or "") == "")
    personBox:HookScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == ""); refresh() end)
    textBox:HookScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == ""); refresh() end)
    clearB:SetScript("OnClick", function()
        local n = #GuildOS.GuildManager:GetLog()
        GuildOS:ShowDialog("GUILDOS_CLEAR_LOG", string.format(L["Clear all %s entries from your copy of the audit log? Other officers keep theirs, and this can't be undone."], commas(n)),
            nil, { run = function() GuildOS.GuildManager:ClearLog(); refresh() end })
    end)
    clearB:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Clear"], 1, 0.82, 0.2); GameTooltip:AddLine(L["Wipes your copy of the log. It asks first. Officers only."], 1, 1, 1, true); GameTooltip:Show() end)
    clearB:SetScript("OnLeave", function() GameTooltip:Hide() end)
    clearB:SetMotionScriptsWhileDisabled(true)
    lc:SetScript("OnSizeChanged", function() if root:IsVisible() then refresh() end end)
    root:HookScript("OnShow", function() refresh() end)
    if GuildOS.RosterLog then GuildOS.RosterLog.uiRefresh = refresh end
    return refresh
end

local function BuildLogSub(panel)
    local st = logState
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
        local ok, res = pcall(buildLogArt, root)
        if ok and res then return res end
        root:Hide()
        if not ok then GuildOS:Print("OutlawOS Audit Log (art): " .. tostring(res)) end
    end
    local refresh

    -- Row 1: filters
    local actBtn = UI:CreateButton(panel, "", 130, 22)
    actBtn:SetPoint("TOPLEFT", 0, 0)
    local perBtn = UI:CreateButton(panel, "", 130, 22)
    perBtn:SetPoint("LEFT", actBtn, "RIGHT", 6, 0)
    local sortBtn = UI:CreateButton(panel, "", 130, 22)
    sortBtn:SetPoint("LEFT", perBtn, "RIGHT", 6, 0)
    local resetBtn = UI:CreateButton(panel, L["Reset"], 64, 22)
    resetBtn:SetPoint("LEFT", sortBtn, "RIGHT", 6, 0)
    local clearBtn = UI:CreateButton(panel, L["Clear"], 64, 22)
    clearBtn:SetPoint("TOPRIGHT", 0, 0)

    -- Row 2: person and text
    local personBox = UI:CreateInput(panel, 150, 22, { max = 40, placeholder = L["Person..."] })
    personBox:SetPoint("TOPLEFT", 0, -(22 + 6))
    local textBox = UI:CreateInput(panel, 220, 22, { max = 60, placeholder = L["Search text..."] })
    textBox:SetPoint("LEFT", personBox, "RIGHT", 6, 0)
    local countFS = UI:CreateText(panel, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    countFS:SetPoint("LEFT", textBox, "RIGHT", 10, 0)

    -- Row 3: clickable column headers
    local HDR_Y = 22 + 6 + 22 + 6
    local function header(label, x, key, w)
        local b = UI:CreateButton(panel, label, w, 18)
        b:SetPoint("TOPLEFT", x, -HDR_Y)
        b:SetScript("OnClick", function()
            -- A second click on the same column flips its direction (newest/oldest for When).
            if key == "new" and (LOG_SORTS[st.sort][1] == "new") then st.sort = 2
            elseif key == "new" then st.sort = 1
            else
                for i, s in ipairs(LOG_SORTS) do if s[1] == key then st.sort = i end end
            end
            refresh()
        end)
        return b
    end
    header(L["When"], 0, "new", 84)
    header(L["Action"], 90, "act", 74)
    header(L["Person"], 170, "who", 100)
    header(L["Done by"], 276, "by", 80)

    local listHolder = CreateFrame("Frame", nil, panel)
    listHolder:SetPoint("TOPLEFT", 0, -(HDR_Y + 18 + GAP))
    listHolder:SetPoint("BOTTOMRIGHT", 0, 0)
    local _, content = MakeScrollList(listHolder, "GuildOSMgmtLogScroll")

    local function setLabels()
        -- The shared button draws its caption on `label`; the frame's own SetText does not reach it.
        actBtn.label:SetText(L["Action: "] .. (st.action == 1 and L["All"] or (ACTION_LABELS[LOG_ACTIONS[st.action]] or {}).txt or LOG_ACTIONS[st.action]))
        perBtn.label:SetText(LOG_PERIODS[st.period][2])
        sortBtn.label:SetText(LOG_SORTS[st.sort][2])
        -- A filter that is on is marked, so a list that looks short is never a mystery.
        UI:SetSelected(actBtn, st.action ~= 1)
        UI:SetSelected(perBtn, st.period ~= 1)
        UI:SetSelected(sortBtn, st.sort ~= 1)
    end

    -- The rows are made once and refilled. A frame can never be destroyed, so a row built on every refresh
    -- (a refresh per keystroke in the filters) piled up hidden frames until ClearContent's GetChildren
    -- returned more values than Lua's stack holds: "stack overflow".
    local pool, emptyFS = {}, nil
    refresh = function()
        setLabels()
        st.person = personBox:GetText() or ""
        st.text = textBox:GetText() or ""

        local all = GuildOS.GuildManager:GetLog()
        local entries = GuildOS.FilterLog(all, st)
        countFS:SetText(#entries .. " / " .. #all)
        local yOff = 0
        for idx, e in ipairs(entries) do
            local r = pool[idx]
            if not r then
                local row = MakeRow(content, yOff, idx)
                r = { row = row }
                r.whenFS = UI:CreateText(row, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
                r.whenFS:SetPoint("LEFT", 8, 0)
                r.actFS = UI:CreateText(row, "", 10, C.silver.r, C.silver.g, C.silver.b)
                r.actFS:SetPoint("LEFT", 90, 0)
                r.descFS = UI:CreateText(row, "", 10, C.silver.r, C.silver.g, C.silver.b)
                r.descFS:SetPoint("LEFT", 170, 0)
                r.descFS:SetPoint("RIGHT", -150, 0)
                r.descFS:SetJustifyH("LEFT")
                r.descFS:SetWordWrap(false)
                r.byFS = UI:CreateText(row, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
                r.byFS:SetPoint("RIGHT", -10, 0)
                pool[idx] = r
            end
            r.row:Show()
            r.whenFS:SetText(GuildOS:DateText(e.timestamp or 0, " %H:%M"))
            local meta = ACTION_LABELS[e.action] or { txt = e.action or "?", color = "silver" }
            local col = C[meta.color] or C.silver
            r.actFS:SetText(meta.txt)
            r.actFS:SetTextColor(col.r, col.g, col.b)
            -- Who it was done to, in `text` against the detail's softer one: not gold (#371).
            local tgt = e.target and ("|cff" .. hex(C.text) .. e.target .. "|r ") or ""
            r.descFS:SetText(tgt .. (e.detail and tostring(e.detail) or ""))
            r.byFS:SetText(L["by "] .. (e.author or "?"))
            yOff = yOff + ROW_H + 2
        end
        for i = #entries + 1, #pool do pool[i].row:Hide() end

        if not emptyFS then
            emptyFS = UI:CreateText(content, "", 11, C.silver.r, C.silver.g, C.silver.b)
            emptyFS:SetPoint("TOPLEFT", 0, -4)
        end
        if #entries == 0 then
            emptyFS:SetText(#all == 0 and L["No actions logged yet."] or L["Nothing matches these filters."])
            emptyFS:Show()
        else
            emptyFS:Hide()
        end
        content:SetHeight(math.max(1, yOff))
    end

    actBtn:SetScript("OnClick", function() st.action = st.action % #LOG_ACTIONS + 1; refresh() end)
    perBtn:SetScript("OnClick", function() st.period = st.period % #LOG_PERIODS + 1; refresh() end)
    sortBtn:SetScript("OnClick", function() st.sort = st.sort % #LOG_SORTS + 1; refresh() end)
    resetBtn:SetScript("OnClick", function()
        st.action, st.period, st.sort = 1, 1, 1
        personBox:SetText(""); textBox:SetText("")
        refresh()
    end)
    personBox:SetText(st.person or ""); textBox:SetText(st.text or "")
    personBox:HookScript("OnTextChanged", function() refresh() end)
    textBox:HookScript("OnTextChanged", function() refresh() end)

    clearBtn:SetScript("OnClick", function()
        GuildOS:ShowDialog("GUILDOS_CLEAR_LOG", L["Clear your copy of the audit log? Other officers keep theirs, and this can't be undone."],
            nil, { run = function() GuildOS.GuildManager:ClearLog(); refresh() end })
    end)

    if GuildOS.RosterLog then GuildOS.RosterLog.uiRefresh = refresh end
    return refresh
end

----------------------------------------------------------------------
-- BAN LIST sub-panel — officer blacklist (add / search / remove)
----------------------------------------------------------------------
-- The art version of the Ban List (OutlawOS look, the Ban List mockup): a header banner, an Add a Ban card
-- (Player, Reason, Temporary with days, Ban Player) and the list in a card (filter, count, Player / Reason /
-- By / Expires and a remove button per row). It reads and writes GuildOS.BanList like the classic tab.
local function buildBanArt(root)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, RED = { 0.95, 0.27, 0.22 }, DIM = { 0.50, 0.47, 0.42 } }
    local refresh

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function well(box, a)
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.018, 0.015, a or 0.82); bg:SetAllPoints()
        local function edge(p1, p2, w, h)
            local e = box:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.85, 0.66, 0.30, 0.35)
            e:SetPoint(p1); e:SetPoint(p2)
            if w then e:SetWidth(w) else e:SetHeight(h) end
        end
        edge("TOPLEFT", "TOPRIGHT", nil, 1); edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
        edge("TOPLEFT", "BOTTOMLEFT", 1); edge("TOPRIGHT", "BOTTOMRIGHT", 1)
        return bg
    end
    local function input(par, w, max, hint, numeric)
        local e = CreateFrame("EditBox", nil, par); e:SetSize(w, 34); e:SetAutoFocus(false); e:SetTextInsets(12, 12, 0, 0)
        GuildOS:ApplyFont(e, 14); e:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        if max then e:SetMaxLetters(max) end
        if numeric then e:SetNumeric(true) end
        e.bg = well(e)
        e.hint = T(e, 14, K.DIM); e.hint:SetPoint("LEFT", 12, 0); e.hint:SetText(hint or "")
        local function sync() e.hint:SetShown((e:GetText() or "") == "") end
        e:HookScript("OnTextChanged", sync)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        e:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
        e:SetScript("OnDisable", function(self) self:SetAlpha(0.45) end)
        return e
    end
    local function abtn(par, label, w, h, face, icon, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, size or 15, K.CREAM, "serifBold", "CENTER"); b.label:SetText(label)
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(h - 18, h - 18)
            b.label:SetPoint("CENTER", (h - 18) / 2 + 4, 0); b.icon:SetPoint("RIGHT", b.label, "LEFT", -8, 0)
        else b.label:SetPoint("CENTER") end
        return b
    end

    ------------------------------------------------------------ header banner
    local head = Art.Ornate(root, 18)
    head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(50)
    local hIc = head:CreateTexture(nil, "ARTWORK"); hIc:SetTexture("Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
    hIc:SetSize(38, 38); hIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); hIc:SetPoint("LEFT", 14, 0)
    local hT = T(head, 28, K.HEAD, "serifBold"); hT:SetPoint("LEFT", hIc, "RIGHT", 14, 0); hT:SetText(L["BAN LIST"])
    local hS = T(head, 14, K.IVORY, "italic"); hS:SetPoint("LEFT", hT, "RIGHT", 22, -1); hS:SetPoint("RIGHT", head, "RIGHT", -16, 0)
    hS:SetText(L["Keep out troublemakers. Banned players can't be recruited by OutlawOS, and you'll get a warning if they show up again."])

    ------------------------------------------------------------ add a ban
    local add = Art.Ornate(root, 22)
    add:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -10); add:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -10); add:SetHeight(156)
    local aIc = add:CreateTexture(nil, "ARTWORK"); aIc:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up"); aIc:SetSize(30, 30); aIc:SetPoint("TOPLEFT", 22, -16)
    local aT = T(add, 20, K.HEAD, "serifBold"); aT:SetPoint("LEFT", aIc, "RIGHT", 10, 0); aT:SetText(L["ADD A BAN"])
    local pL = T(add, 14, K.IVORY); pL:SetPoint("TOPLEFT", 28, -60); pL:SetText(L["Player"] .. " |cffe0453a*|r")
    local nameBox = input(add, 320, 40, L["Enter character name..."]); nameBox:SetPoint("TOPLEFT", pL, "BOTTOMLEFT", 0, -6)
    local pN = T(add, 13, K.SOFT, "italic"); pN:SetPoint("TOPLEFT", nameBox, "BOTTOMLEFT", 2, -6); pN:SetText(L["Name only (no realm)."])
    local rL = T(add, 14, K.IVORY); rL:SetPoint("TOPLEFT", nameBox, "TOPRIGHT", 22, 22); rL:SetText(L["Reason (optional)"])
    local reasonBox = input(add, 420, 80, L["e.g. Toxic behavior, gold selling..."]); reasonBox:SetPoint("TOPLEFT", rL, "BOTTOMLEFT", 0, -6)
    reasonBox:SetPoint("RIGHT", add, "RIGHT", -560, 0)
    local div = add:CreateTexture(nil, "ARTWORK"); div:SetColorTexture(0.85, 0.66, 0.30, 0.2); div:SetWidth(1)
    div:SetPoint("TOPLEFT", reasonBox, "TOPRIGHT", 28, 30); div:SetPoint("BOTTOMLEFT", reasonBox, "BOTTOMRIGHT", 28, -20)
    local tmp = CreateFrame("CheckButton", nil, add); tmp:SetSize(22, 22); tmp:SetPoint("TOPLEFT", div, "TOPRIGHT", 28, -10)
    tmp:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up"); tmp:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    tmp:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD"); tmp:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    local tL = T(add, 15, K.IVORY); tL:SetPoint("LEFT", tmp, "RIGHT", 6, 0); tL:SetText(L["Temporary"])
    local dL = T(add, 14, K.SOFT); dL:SetPoint("TOPLEFT", tmp, "BOTTOMLEFT", 4, -18); dL:SetText(L["Days"])
    local daysBox = input(add, 100, 3, "1-365", true); daysBox:SetPoint("LEFT", dL, "RIGHT", 14, 0)
    local function syncTemp()
        local on = tmp:GetChecked() and true or false
        if on then daysBox:Enable() else daysBox:SetText(""); daysBox:ClearFocus(); daysBox:Disable() end
        dL:SetAlpha(on and 1 or 0.45)
    end
    tmp:SetScript("OnClick", function() syncTemp(); if tmp:GetChecked() then daysBox:SetFocus() end end)
    syncTemp()
    local banB = abtn(add, L["Ban Player"], 250, 48, "ld_btn_gold", "Interface\\Buttons\\UI-GroupLoot-Pass-Up", 17)
    banB:SetPoint("RIGHT", add, "RIGHT", -28, -6)
    banB:SetPoint("TOP", nameBox, "TOP", 0, 6)
    local function doAdd()
        local n = strtrim(nameBox:GetText() or "")
        if n == "" then GuildOS:Print(L["Type the character's name to ban."]); nameBox:SetFocus(); return end
        if not GuildOS.BanList then return end
        local ok
        if tmp:GetChecked() then
            local d = tonumber(strtrim(daysBox:GetText() or ""))
            if not d or d < 1 or d > 365 then
                GuildOS:Print(L["Enter 1 to 365 days for a temporary ban."]); daysBox:SetFocus()
                return
            end
            ok = GuildOS.BanList:Add(n, reasonBox:GetText(), d * 86400)
        else
            ok = GuildOS.BanList:Add(n, reasonBox:GetText())
        end
        if ok then
            nameBox:SetText(""); reasonBox:SetText(""); tmp:SetChecked(false); syncTemp()
            nameBox:ClearFocus(); reasonBox:ClearFocus()
        end
        refresh()
    end
    banB:SetScript("OnClick", doAdd)
    nameBox:SetScript("OnEnterPressed", doAdd)
    reasonBox:SetScript("OnEnterPressed", doAdd)
    daysBox:SetScript("OnEnterPressed", doAdd)
    nameBox:SetScript("OnTabPressed", function() reasonBox:SetFocus() end)

    ------------------------------------------------------------ the list
    local lc = Art.Ornate(root, 22)
    lc:SetPoint("TOPLEFT", add, "BOTTOMLEFT", 0, -10); lc:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    local sIc = lc:CreateTexture(nil, "ARTWORK"); sIc:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); sIc:SetSize(20, 20); sIc:SetPoint("TOPLEFT", 24, -22)
    sIc:SetVertexColor(0.98, 0.80, 0.42)
    local filter = input(lc, 330, 40, L["Filter by name..."]); filter:SetPoint("LEFT", sIc, "RIGHT", 10, 0)
    local count = T(lc, 15, K.IVORY, nil, "RIGHT"); count:SetPoint("TOPRIGHT", -24, -26)
    local hdr = CreateFrame("Frame", nil, lc); hdr:SetHeight(34)
    hdr:SetPoint("TOPLEFT", 16, -60); hdr:SetPoint("TOPRIGHT", -16, -60)
    local hbg = hdr:CreateTexture(nil, "BACKGROUND"); hbg:SetAllPoints(); hbg:SetColorTexture(0.10, 0.16, 0.26, 0.75)
    local hline = hdr:CreateTexture(nil, "BORDER"); hline:SetColorTexture(0.85, 0.66, 0.30, 0.4); hline:SetHeight(1)
    hline:SetPoint("BOTTOMLEFT"); hline:SetPoint("BOTTOMRIGHT")
    local COLS = { { L["Player"], 0 }, { L["Reason"], 0.24 }, { L["By"], 0.52 }, { L["Expires"], 0.70 } }
    local hcells = {}
    for i, c in ipairs(COLS) do hcells[i] = T(hdr, 15, K.HEAD, "serifBold"); hcells[i]:SetText(c[1]) end
    local sf = CreateFrame("ScrollFrame", nil, lc)
    sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2); sf:SetPoint("BOTTOMRIGHT", -16, 18)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 88)))
    end)
    local empty = T(child, 15, K.SOFT); empty:SetPoint("TOPLEFT", 16, -16)
    empty:SetText(L["No banned players yet. Add one above to block them."])
    local ROW = 44
    local rows = {}
    local function placeCols(frame, cells, xoff)
        local w = math.max(200, frame:GetWidth() - 60)
        for i, c in ipairs(COLS) do
            local x2 = COLS[i + 1] and COLS[i + 1][2] or 1
            cells[i]:ClearAllPoints(); cells[i]:SetPoint("LEFT", frame, "LEFT", (xoff or 16) + c[2] * w, 0)
            cells[i]:SetWidth((x2 - c[2]) * w - 10)
        end
    end
    local function getRow(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, child); r:SetHeight(ROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.line = r:CreateTexture(nil, "BORDER"); r.line:SetColorTexture(1, 1, 1, 0.05); r.line:SetHeight(1); r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
        r.cells = {}
        for ci = 1, #COLS do r.cells[ci] = T(r, 15, K.IVORY) end
        r.del = CreateFrame("Button", nil, r); r.del:SetSize(28, 28); r.del:SetPoint("RIGHT", -16, 0)
        local dbg = r.del:CreateTexture(nil, "BACKGROUND"); dbg:SetAllPoints(); dbg:SetColorTexture(0.12, 0.03, 0.02, 0.9)
        local dx = r.del:CreateTexture(nil, "ARTWORK"); dx:SetTexture("Interface\\Buttons\\UI-StopButton"); dx:SetPoint("TOPLEFT", 4, -4); dx:SetPoint("BOTTOMRIGHT", -4, 4)
        dx:SetVertexColor(1, 0.25, 0.2); r.del.x = dx
        local dhl = r.del:CreateTexture(nil, "HIGHLIGHT"); dhl:SetAllPoints(); dhl:SetColorTexture(1, 0.3, 0.2, 0.25)
        r.del:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText(L["Lift this ban"], 1, 0.82, 0.2); GameTooltip:AddLine(self.who or "", 1, 1, 1); GameTooltip:Show() end)
        r.del:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.del:SetScript("OnClick", function(self)
            if GuildOS.BanList and self.key then GuildOS.BanList:RemoveKey(self.key) end
            refresh()
        end)
        rows[i] = r
        return r
    end
    local function layout()
        placeCols(hdr, hcells, 16)
        child:SetWidth(math.max(100, sf:GetWidth()))
        for _, r in ipairs(rows) do
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(r.idx - 1) * ROW); r:SetPoint("TOPRIGHT", 0, -(r.idx - 1) * ROW)
            placeCols(r, r.cells, 16)
        end
    end
    lc:SetScript("OnSizeChanged", function() layout() end)

    refresh = function()
        local list = GuildOS.BanList and GuildOS.BanList:List() or {}
        local q = strtrim(filter:GetText() or ""):lower()
        local now = GetServerTime()
        local me = (GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player")
        local shown = 0
        for _, e in ipairs(list) do
            if q == "" or (e.name or ""):lower():find(q, 1, true) then
                shown = shown + 1
                local r = getRow(shown); r.idx = shown
                local expired = e.expiry and e.expiry <= now
                local nameCol = expired and K.SOFT or K.RED
                local expTxt
                if not e.expiry then expTxt = L["permanent"]
                elseif expired then expTxt = date("%b %d, %Y", e.expiry) .. " " .. L["(expired)"]
                else
                    local d = math.max(1, math.ceil((e.expiry - now) / 86400))
                    expTxt = string.format("%s (%d %s)", date("%b %d, %Y", e.expiry), d, d == 1 and L["day"] or L["days"])
                end
                local by = e.author or "?"
                if by == me then by = L["You"] end
                r.cells[1]:SetText((e.name or "?") .. (expired and (" " .. L["(expired)"]) or ""))
                r.cells[1]:SetTextColor(nameCol[1], nameCol[2], nameCol[3])
                r.cells[2]:SetText(e.reason or ""); r.cells[2]:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
                r.cells[3]:SetText(by); r.cells[3]:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
                r.cells[4]:SetText(expTxt)
                local ec = expired and K.SOFT or K.IVORY
                r.cells[4]:SetTextColor(ec[1], ec[2], ec[3])
                r.bg:SetColorTexture(1, 1, 1, (shown % 2 == 0) and 0.03 or 0)
                r.del.key, r.del.who = e.key, e.name
                r.del.x:SetAlpha(expired and 0.5 or 1)
                r:Show()
            end
        end
        for i = shown + 1, #rows do rows[i]:Hide() end
        empty:SetShown(shown == 0)
        if shown == 0 and #list > 0 then empty:SetText(L["No bans match that name."])
        else empty:SetText(L["No banned players yet. Add one above to block them."]) end
        child:SetHeight(math.max(10, shown * ROW))
        local n = #list
        count:SetText(n == 1 and L["1 ban"] or string.format(L["%d bans"], n))
        local officer = GuildOS:IsOfficer()
        banB:SetEnabled(officer); banB:SetAlpha(officer and 1 or 0.5)
        layout()
    end
    filter:HookScript("OnTextChanged", function() refresh() end)
    root:HookScript("OnShow", function() refresh() end)
    if GuildOS.BanList then GuildOS.BanList.uiRefresh = refresh end
    return refresh
end

local function BuildBanSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
        local ok, res = pcall(buildBanArt, root)
        if ok and res then return res end
        root:Hide()
        if not ok then GuildOS:Print("OutlawOS Ban List (art): " .. tostring(res)) end
    end
    -- Header + one-line context: the screen's first section title (#371).
    local header = UI:CreateSectionTitle(panel, L["BANNED PLAYERS"], true)
    header:SetPoint("TOPLEFT", 0, 0)
    local hint = UI:CreateText(panel,
        L["Blocked from auto-invite. You're alerted when a banned player rejoins the guild or whispers you."],
        11, C.silver.r, C.silver.g, C.silver.b)
    hint:SetPoint("TOPLEFT", 0, -TITLE_H)
    hint:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -TITLE_H)
    hint:SetJustifyH("LEFT")

    -- Add form, row 1: player + reason. Form labels in `text`, the shared fields (#371).
    local playerLbl = UI:CreateText(panel, L["Player"], 11, C.text.r, C.text.g, C.text.b)
    playerLbl:SetPoint("TOPLEFT", 0, -52)
    local nameBox = UI:CreateInput(panel, 140, 22, { max = 40 })
    nameBox:SetPoint("LEFT", playerLbl, "RIGHT", 8, 0)

    local reasonLbl = UI:CreateText(panel, L["Reason"], 11, C.text.r, C.text.g, C.text.b)
    reasonLbl:SetPoint("LEFT", nameBox, "RIGHT", 16, 0)
    local reasonBox = UI:CreateInput(panel, 210, 22, { max = 80 })
    reasonBox:SetPoint("LEFT", reasonLbl, "RIGHT", 8, 0)

    -- Add form, row 2: temporary toggle (+days) and the Ban button
    local tempChk = UI:CreateCheckbox(panel, L["Temporary"], 18)
    tempChk:SetPoint("TOPLEFT", 0, -84)
    local daysBox = UI:CreateInput(panel, 42, 20, { numeric = true, max = 4 })
    daysBox:SetPoint("LEFT", tempChk, "LEFT", 104, 0)
    local daysLbl = UI:CreateText(panel, L["days"], 11, C.text.r, C.text.g, C.text.b)
    daysLbl:SetPoint("LEFT", daysBox, "RIGHT", 6, 0)
    daysBox:Hide(); daysLbl:Hide()
    tempChk.checkbox.onChanged = function(_, checked)
        daysBox:SetShown(checked); daysLbl:SetShown(checked)
        if not checked then daysBox:SetText("") end
    end

    local banBtn = UI:CreateButton(panel, L["Ban player"], 110, 24)
    banBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -82)

    local function doAdd()
        local n = strtrim(nameBox:GetText())
        if n == "" or not GuildOS.BanList then return end
        if tempChk.checkbox:GetChecked() then
            local d = tonumber(strtrim(daysBox:GetText() or ""))
            if not d or d <= 0 then
                GuildOS:Print(L["Enter a positive number of days for a temporary ban."])
                return
            end
            GuildOS.BanList:Add(n, reasonBox:GetText(), d * 86400)
        else
            GuildOS.BanList:Add(n, reasonBox:GetText())
        end
        nameBox:SetText(""); reasonBox:SetText(""); daysBox:SetText("")
        nameBox:ClearFocus(); reasonBox:ClearFocus(); daysBox:ClearFocus()
    end
    banBtn:SetScript("OnClick", doAdd)
    nameBox:SetScript("OnEnterPressed", doAdd)
    reasonBox:SetScript("OnEnterPressed", doAdd)
    daysBox:SetScript("OnEnterPressed", doAdd)

    -- Divider between the form and the list
    local sep = UI:CreateSeparator(panel)
    sep:SetPoint("TOPLEFT", 0, -114)
    sep:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -114)

    -- Filter + column headers: the shared table header, its labels over the cells below (#371).
    local filterLbl = UI:CreateText(panel, L["Filter"], 11, C.text.r, C.text.g, C.text.b)
    filterLbl:SetPoint("TOPLEFT", 0, -128)
    local searchBox = UI:CreateInput(panel, 180, 20)
    searchBox:SetPoint("LEFT", filterLbl, "RIGHT", 8, 0)

    local CELL_X = { 0, 152, 332, 422 }
    MakeTableHeader(panel, { { L["PLAYER"], CELL_X[1] }, { L["REASON"], CELL_X[2] },
        { L["BY"], CELL_X[3] }, { L["EXPIRES"], CELL_X[4] } }, 146)

    -- List
    local listHolder = CreateFrame("Frame", nil, panel)
    listHolder:SetPoint("TOPLEFT", 0, -(146 + 22 + 4))
    listHolder:SetPoint("BOTTOMRIGHT", 0, 0)
    local _, content = MakeScrollList(listHolder, "GuildOSMgmtBanScroll")

    local function cell(text, x, w, y, r, g, b)
        local fs = UI:CreateText(content, text, 11, r, g, b)
        fs:SetPoint("TOPLEFT", x, -y)
        fs:SetWidth(w); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
    end

    local function refresh()
        for _, c in pairs({ content:GetChildren() }) do c:Hide() end
        for _, r in pairs({ content:GetRegions() }) do r:Hide() end
        local filter = strtrim(searchBox:GetText() or ""):lower()
        local now = GetServerTime()
        local list = GuildOS.BanList and GuildOS.BanList:List() or {}
        local y = 0
        for _, e in ipairs(list) do
            if filter == "" or (e.name or ""):lower():find(filter, 1, true) then
                local expired = e.expiry and e.expiry <= now
                local nr, ng, nb = C.red.r, C.red.g, C.red.b
                local expTxt
                if not e.expiry then
                    expTxt = L["permanent"]
                elseif expired then
                    expTxt = L["(expired)"]
                    nr, ng, nb = C.silver.r, C.silver.g, C.silver.b
                else
                    expTxt = GuildOS:DateText(e.expiry, "/%y")
                end
                cell(e.name or "?", CELL_X[1], 148, y, nr, ng, nb)
                cell(e.reason or "", CELL_X[2], 176, y, C.text.r, C.text.g, C.text.b)
                cell(e.author or "?", CELL_X[3], 86, y, C.textDim.r, C.textDim.g, C.textDim.b)
                cell(expTxt, CELL_X[4], 82, y, C.textDim.r, C.textDim.g, C.textDim.b)
                local del = UI:CreateButton(content, "\195\151", 22, 18)  -- ×
                del:SetPoint("TOPRIGHT", 0, -y)
                -- By the row's own key: on retail a name alone is a different ban from Name-Realm (#184).
                local key = e.key
                del:SetScript("OnClick", function() if GuildOS.BanList then GuildOS.BanList:RemoveKey(key) end end)
                y = y + ROW_H
            end
        end
        if y == 0 then
            local empty = UI:CreateText(content,
                L["No banned players yet. Add one above to block them."],
                11, C.silver.r, C.silver.g, C.silver.b)
            empty:SetPoint("TOPLEFT", 0, -4)
        end
        content:SetHeight(math.max(1, y))
    end

    -- Hooked: the field keeps its own text handlers (#371).
    searchBox:HookScript("OnTextChanged", function() refresh() end)
    -- let sync / mutations repaint this tab
    if GuildOS.BanList then GuildOS.BanList.uiRefresh = refresh end
    return refresh
end

----------------------------------------------------------------------
-- ENGAGEMENT sub-panel — recruitment activity per member (officer analytics).
-- Thin renderer over RecruitEngagement:GetAggregate; no logic of consequence
-- lives here (Rule 10). "Joined" is confirmed direct-invite credit only, so a
-- member who merely posts in a channel shows effort (Posts) without joins.
----------------------------------------------------------------------
-- Signed count for a trend delta ("+12" / "-3" / "0").
local function signedDelta(n)
    return (n > 0 and "+" .. n) or tostring(n)
end

local SPARK_BARS   = 7    -- one bar per day
local SPARK_BAR_W  = 7
local SPARK_STEP   = 9    -- bar width + gap
local SPARK_H      = 12   -- max bar height in px

-- Present a member's status from the two fields the data carries.
local function statusOf(r, now)
    if not r.part then return L["Opted out"], C.textDim end
    if r.last == 0 or (now - r.last) > 48 * 3600 then return L["Paused"], C.silver end
    return L["Active"], C.green
end

-- The art version of Engagement (OutlawOS look, the Engagement mockup): a header card and four tiles (Posts,
-- Invites, Joined, Conv. Rate, each with its change on last week), a This Week vs Last Week parchment with the
-- daily posts; on the left the view options and this week's and last week's totals; the table (class icon,
-- member, status, posts, invites, joined, conv. %, last); and How It Works, Quick Stats and Export Report.
-- Posts and invites are each client's own report (RecruitEngagement). Joined is the Audit Log's join credit
-- (who the game's join was claimed by), the one count the whole guild agrees on. A member filed under the
-- first name by an older version is folded into the whole name, so nobody is listed twice.
----------------------------------------------------------------------
-- LEAVE REPORTS sub-panel (People > Leave Reports): every member's time-away request, for the officers.
-- Requests are approved on their own (Modules/Leave.lua); here the officers read them, tick Acknowledge
-- (kept on their own client), whisper the member, and copy the list for Discord. Built in the Outlaw style.
----------------------------------------------------------------------
local function BuildLeaveSub(panel)
    local Art = GuildOS.Art
    local LV = GuildOS.Leave
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, GOLD = { 0.98, 0.80, 0.42 }, GREEN = { 0.40, 0.85, 0.40 }, ORANGE = { 1.0, 0.70, 0.30 },
        DIM = { 0.50, 0.47, 0.42 } }
    local DAYS = 86400
    local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
    local refresh
    local newOnly = false

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function abtn(par, label, w, h, face, iconPath)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, 14, K.CREAM, nil, "CENTER")
        if iconPath then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(iconPath); b.icon:SetSize(h - 14, h - 14); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.label:SetPoint("CENTER", (h - 8) / 2, 0); b.icon:SetPoint("RIGHT", b.label, "LEFT", -8, 0)
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label or "")
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 30 + (self.icon and h or 0))) end
        b:SetScript("OnDisable", function(self) self.label:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3]); self.face:SetAlpha(0.45) end)
        b:SetScript("OnEnable", function(self) self.label:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]); self.face:SetAlpha(1) end)
        return b
    end

    -- header
    local head = Art.Ornate(root, 22)
    head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(80)
    local hIc = head:CreateTexture(nil, "ARTWORK"); hIc:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_02"); hIc:SetSize(48, 48)
    hIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); hIc:SetPoint("LEFT", 16, 0)
    local hT = T(head, 22, K.HEAD, "serifBold"); hT:SetPoint("TOPLEFT", 78, -14); hT:SetText(L["LEAVE REPORTS"])
    local hS = T(head, 14, K.IVORY, "italic"); hS:SetPoint("TOPLEFT", hT, "BOTTOMLEFT", 0, -6)
    hS:SetText(L["Members who asked for time away. Requests are approved on their own; read them and tick Acknowledge."])
    local copyB = abtn(head, L["Copy for Discord"], 160, 34, "ld_btn_dark", "Interface\\Icons\\INV_Letter_15"); copyB:Fit(150)
    copyB:SetPoint("RIGHT", -16, 0)
    local ackAllB = abtn(head, L["Acknowledge All"], 160, 34, "ld_btn_gold", "Interface\\RaidFrame\\ReadyCheck-Ready"); ackAllB:Fit(150)
    ackAllB:SetPoint("RIGHT", copyB, "LEFT", -10, 0)
    ackAllB.icon:SetTexCoord(0, 1, 0, 1)
    local filterB = abtn(head, "", 150, 34); filterB:SetPoint("RIGHT", ackAllB, "LEFT", -10, 0)
    local stats = CreateFrame("Frame", nil, head); stats:SetSize(300, 54); stats:SetPoint("RIGHT", filterB, "LEFT", -18, 0)
    local sbg = stats:CreateTexture(nil, "BACKGROUND"); sbg:SetAllPoints(); sbg:SetColorTexture(0.02, 0.018, 0.015, 0.6)
    local sv = {}
    for i, s in ipairs({ L["ON LEAVE"], L["NEW"], L["BACK THIS WEEK"] }) do
        local lb = T(stats, 11, K.CREAM, nil, "CENTER"); lb:SetPoint("TOP", stats, "TOPLEFT", (i - 0.5) * 100, -8); lb:SetText(s)
        sv[i] = T(stats, 20, K.CREAM, "serifBold", "CENTER"); sv[i]:SetPoint("TOP", stats, "TOPLEFT", (i - 0.5) * 100, -24)
    end
    hS:SetPoint("RIGHT", stats, "LEFT", -12, 0)

    -- table
    local tc = Art.Ornate(root, 22)
    tc:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -10); tc:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 70)
    local COLS = { { L["Member"], 0 }, { L["Asked"], 0.22 }, { L["Back On"], 0.31 }, { L["Away"], 0.41 }, { L["Note"], 0.50 }, { L["Status"], 0.75 }, { "", 0.82 } }
    local hdr = CreateFrame("Frame", nil, tc); hdr:SetHeight(30); hdr:SetPoint("TOPLEFT", 16, -10); hdr:SetPoint("TOPRIGHT", -26, -10)
    local hl = hdr:CreateTexture(nil, "BORDER"); hl:SetColorTexture(0.85, 0.66, 0.30, 0.35); hl:SetHeight(1); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    local hcells = {}
    for i, c in ipairs(COLS) do hcells[i] = T(hdr, 16, K.HEAD, "serifBold"); hcells[i]:SetText(c[1]) end
    local sf = CreateFrame("ScrollFrame", nil, tc); sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2); sf:SetPoint("BOTTOMRIGHT", -26, 12)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 104)))
    end)
    local empty = T(child, 15, K.SOFT); empty:SetPoint("TOPLEFT", 10, -12); empty:SetWordWrap(true)
    local ROW = 52
    local pool = {}
    local function getRow(i)
        local r = pool[i]
        if r then return r end
        r = CreateFrame("Frame", nil, child); r:SetHeight(ROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.line = r:CreateTexture(nil, "BORDER"); r.line:SetColorTexture(1, 1, 1, 0.05); r.line:SetHeight(1); r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(30, 30); r.ic:SetPoint("LEFT", 6, 0)
        r.name = T(r, 15, K.IVORY); r.name:SetPoint("TOPLEFT", r.ic, "TOPRIGHT", 10, 2)
        r.rank = T(r, 12, K.SOFT); r.rank:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
        r.asked = T(r, 14, K.IVORY); r.back = T(r, 14, K.IVORY); r.away = T(r, 14, K.IVORY)
        r.note = T(r, 14, K.IVORY); r.note:SetWordWrap(true); r.note:SetJustifyV("MIDDLE"); r.note:SetHeight(ROW - 8)
        r.status = T(r, 14, K.ORANGE)
        r.ack = abtn(r, L["Acknowledge"], 120, 30, "ld_btn_gold")
        r.wh = abtn(r, L["Whisper"], 90, 30)
        r.ack:SetScript("OnClick", function(self) local e = self:GetParent().e; if e then LV.Acknowledge(e.name); refresh() end end)
        r.wh:SetScript("OnClick", function(self)
            local e = self:GetParent().e; if not e then return end
            local m = self:GetParent().m
            if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. ((m and m.full) or e.name) .. " ") end
        end)
        pool[i] = r
        return r
    end
    -- footer
    local foot = Art.Ornate(root, 22)
    foot:SetPoint("BOTTOMLEFT", 0, 0); foot:SetPoint("BOTTOMRIGHT", 0, 0); foot:SetHeight(62)
    local fIc = foot:CreateTexture(nil, "ARTWORK"); fIc:SetTexture("Interface\\Icons\\INV_Scroll_03"); fIc:SetSize(36, 36); fIc:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    fIc:SetPoint("LEFT", 18, 0)
    local fT = T(foot, 13, K.IVORY); fT:SetPoint("LEFT", fIc, "RIGHT", 14, 0); fT:SetPoint("RIGHT", foot, "RIGHT", -18, 0); fT:SetWordWrap(true)
    fT:SetText(L["Members ask from My Toon > Time Away. While they're away the inactive lists leave them out, and The Ledger shows a green [leave] tag. Acknowledge is kept on your own client. A request disappears from here once its return date passes."])

    local function classIcon(tex, classFile)
        local tc2 = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
        if tc2 then tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"); tex:SetTexCoord(tc2[1], tc2[2], tc2[3], tc2[4])
        else tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end

    refresh = function()
        local list = (LV and LV.List and LV.List()) or {}
        local roster = (GuildOS.EKO and GuildOS.EKO.Roster and GuildOS.EKO:Roster()) or {}
        local now = GetServerTime and GetServerTime() or time()
        local new, soon = 0, 0
        for _, e in ipairs(list) do
            if not e.seen then new = new + 1 end
            if e.u - now <= 7 * DAYS then soon = soon + 1 end
        end
        sv[1]:SetText(#list); sv[2]:SetText(new); sv[3]:SetText(soon)
        sv[2]:SetTextColor((new > 0 and K.ORANGE or K.CREAM)[1], (new > 0 and K.ORANGE or K.CREAM)[2], (new > 0 and K.ORANGE or K.CREAM)[3])
        ackAllB:SetEnabled(new > 0); copyB:SetEnabled(#list > 0)
        filterB.label:SetText(newOnly and L["Show: New only"] or L["Show: All"]); filterB:Fit(130)
        local w = math.max(300, sf:GetWidth() or 300)
        child:SetWidth(w)
        for i, c in ipairs(COLS) do hcells[i]:ClearAllPoints(); hcells[i]:SetPoint("LEFT", hdr, "LEFT", c[2] * w + (i == 1 and 6 or 0), 0) end
        local shown = {}
        for _, e in ipairs(list) do if not newOnly or not e.seen then shown[#shown + 1] = e end end
        for i, e in ipairs(shown) do
            local r = getRow(i); r.e = e
            local m = roster[e.name]
            if not m then for full, mm in pairs(roster) do if (full:match("^(%S+)") == e.name) then m = mm; break end end end
            r.m = m
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW); r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
            classIcon(r.ic, m and m.class)
            local cc = RAID_CLASS_COLORS and m and m.class and RAID_CLASS_COLORS[m.class]
            r.name:SetText((m and m.name) or e.name); r.name:SetWidth(COLS[2][2] * w - 54)
            if cc then r.name:SetTextColor(cc.r, cc.g, cc.b) else r.name:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]) end
            r.rank:SetText(m and ((GuildOS:ShownRank(e.name, m.rank) or "") .. (m.online and "  \194\183  |cff66dd66online|r" or "")) or L["not in the roster"]); r.rank:SetWidth(COLS[2][2] * w - 54)
            local function at(fs, ci) fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", COLS[ci][2] * w, 0); fs:SetWidth((COLS[ci + 1][2] - COLS[ci][2]) * w - 10) end
            at(r.asked, 2); at(r.back, 3); at(r.away, 4); at(r.note, 5); at(r.status, 6)
            r.asked:SetText((e.at and e.at > 0) and date("%b %d", e.at) or "\226\128\148")
            r.back:SetText(date("%b %d", e.u))
            local left = math.max(0, math.ceil((e.u - now) / DAYS))
            r.away:SetText(left <= 1 and L["back tomorrow"] or string.format(L["%d days"], left))
            r.away:SetTextColor((left <= 7 and K.GREEN or K.IVORY)[1], (left <= 7 and K.GREEN or K.IVORY)[2], (left <= 7 and K.GREEN or K.IVORY)[3])
            local note = (e.n ~= "" and e.n) or "|cff9a948a" .. L["no note"] .. "|r"
            if (e.o or "") ~= "" then note = note .. "\n|cffFFB347" .. L["For officers:"] .. "|r " .. e.o end
            r.note:SetText(note)
            r.status:SetText(e.seen and L["Seen"] or L["New"])
            r.status:SetTextColor((e.seen and K.SOFT or K.ORANGE)[1], (e.seen and K.SOFT or K.ORANGE)[2], (e.seen and K.SOFT or K.ORANGE)[3])
            r.wh:ClearAllPoints(); r.wh:SetPoint("RIGHT", r, "RIGHT", -6, 0)
            r.ack:ClearAllPoints(); r.ack:SetPoint("RIGHT", r.wh, "LEFT", -8, 0)
            r.ack:SetShown(not e.seen)
            r:Show()
        end
        for i = #shown + 1, #pool do pool[i]:Hide(); pool[i].e = nil end
        empty:SetShown(#shown == 0); empty:SetWidth(w - 20)
        empty:SetText(#list == 0 and L["Nobody is on leave right now. When a member asks for time away in My Toon > Time Away, it shows up here."]
            or L["No new requests. Show: All lists everyone who's away."])
        child:SetHeight(math.max(10, #shown * ROW + 4))
        local max = math.max(0, child:GetHeight() - sf:GetHeight())
        if sf:GetVerticalScroll() > max then sf:SetVerticalScroll(max) end
    end

    filterB:SetScript("OnClick", function() newOnly = not newOnly; refresh() end)
    ackAllB:SetScript("OnClick", function()
        for _, e in ipairs((LV and LV.List()) or {}) do if not e.seen then LV.Acknowledge(e.name) end end
        refresh()
    end)
    copyB:SetScript("OnClick", function()
        local out = { "**Outlaws on leave**", "" }
        for _, e in ipairs((LV and LV.List()) or {}) do
            out[#out + 1] = string.format("- %s, back %s%s", e.name, date("%b %d", e.u), (e.n ~= "" and (" (" .. e.n .. ")") or ""))
        end
        GuildOS:ShowExportPopup(L["Leave list for Discord"], table.concat(out, "\n"), 300)
    end)
    root:SetScript("OnSizeChanged", function() if root:IsVisible() then refresh() end end)
    root:HookScript("OnShow", function() refresh() end)
    return refresh
end

local function buildEngageArt(root)
    local Art = GuildOS.Art
    local RE = GuildOS.RecruitEngagement
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, GOLD = { 0.98, 0.80, 0.42 }, GREEN = { 0.40, 0.85, 0.40 }, RED = { 0.95, 0.40, 0.35 },
        YEL = { 0.95, 0.72, 0.25 }, DIM = { 0.50, 0.47, 0.42 }, INK = { 0.20, 0.13, 0.06 }, INK2 = { 0.33, 0.22, 0.10 } }
    local DAYS = 86400
    local VIEWS = { { "active", L["Show Active Recruiters"] }, { "in", L["Show Opted In"] }, { "all", L["Show Everyone"] } }
    local view = GuildOS.db and GuildOS.db.engageView or "active"
    local refresh, lastReport

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        if col ~= K.INK and col ~= K.INK2 then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) end
        return fs
    end
    local function icon(par, path, size)
        local t = par:CreateTexture(nil, "ARTWORK"); t:SetTexture(path); t:SetSize(size, size); t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return t
    end
    local function abtn(par, label, w, h, face, iconPath, arrow)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, 15, K.CREAM)
        if iconPath then
            b.icon = icon(b, iconPath, h - 14); b.label:SetPoint("CENTER", (h - 6) / 2, 0); b.icon:SetPoint("RIGHT", b.label, "LEFT", -10, 0)
        elseif arrow then
            b.label:SetPoint("LEFT", 14, 0); b.arrow = T(b, 13, K.CREAM, nil, "RIGHT"); b.arrow:SetPoint("RIGHT", -12, 0); b.arrow:SetText("v")
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label or "")
        return b
    end
    local function parchment(par)
        local c = Art.Ornate(par, 22)
        local p = c:CreateTexture(nil, "BACKGROUND", nil, 1); p:SetTexture(Art.Tex("parchment_clean")); p:SetPoint("TOPLEFT", 5, -5); p:SetPoint("BOTTOMRIGHT", -5, 5)
        return c
    end
    local function pct(x) return string.format("%.1f%%", x * 100) end
    local function delta(fs, now, prev, isPct)
        local d = now - prev
        if isPct then
            if math.abs(d) < 0.0005 then fs:SetText("|cff9a948a= " .. L["same as last week"] .. "|r"); return end
            fs:SetText(string.format(d > 0 and "|cff66dd66+%.1f%%|r" or "|cffee6655%.1f%%|r", d * 100))
        else
            if d == 0 then fs:SetText("|cff9a948a= " .. L["same as last week"] .. "|r"); return end
            fs:SetText(string.format(d > 0 and "|cff66dd66+%d|r" or "|cffee6655%d|r", d))
        end
    end

    ------------------------------------------------------------ top row
    local top = CreateFrame("Frame", nil, root); top:SetHeight(116)
    top:SetPoint("TOPLEFT", 0, 0); top:SetPoint("TOPRIGHT", 0, 0)
    local titleC = Art.Ornate(top, 22)
    local tIc = icon(titleC, "Interface\\Icons\\INV_Feather_05", 62); tIc:SetPoint("LEFT", 16, 0)
    local tT = T(titleC, 24, K.HEAD, "serifBold"); tT:SetPoint("TOPLEFT", 92, -22); tT:SetText(L["ENGAGEMENT"])
    local tS = T(titleC, 14, K.IVORY, "italic"); tS:SetPoint("TOPLEFT", tT, "BOTTOMLEFT", 0, -8); tS:SetWordWrap(true)
    tS:SetText(L["Track your recruiting efforts and see what's working."])
    local TILES = { { L["Posts"], "Interface\\Icons\\INV_Scroll_03" }, { L["Invites"], "Interface\\Icons\\INV_Letter_15" },
        { L["Joined"], "Interface\\Icons\\INV_Misc_GroupNeedMore" }, { L["Conv. Rate"], "Interface\\Icons\\Ability_Hunter_SniperShot" } }
    local tiles = {}
    for i, d in ipairs(TILES) do
        local c = Art.Ornate(top, 20)
        c.ic = icon(c, d[2], 48); c.ic:SetPoint("LEFT", 18, 0)
        c.v = T(c, 26, K.CREAM, "serifBold"); c.v:SetPoint("TOPLEFT", 80, -20)
        c.l = T(c, 15, K.IVORY); c.l:SetPoint("TOPLEFT", c.v, "BOTTOMLEFT", 0, -4); c.l:SetText(d[1])
        c.d = T(c, 13, K.GREEN); c.d:SetPoint("TOPLEFT", c.l, "BOTTOMLEFT", 0, -4)
        tiles[i] = c
    end
    local cmp = parchment(top)
    local cT = T(cmp, 17, K.INK, "serifBold", "CENTER"); cT:SetPoint("TOP", 0, -12); cT:SetText(L["This Week vs Last Week"])
    local cL = {}
    for i = 1, 3 do cL[i] = T(cmp, 13, K.INK2); cL[i]:SetPoint("TOPLEFT", 18, -36 - (i - 1) * 19) end
    local bars = {}
    for i = 1, 7 do
        local b = cmp:CreateTexture(nil, "ARTWORK"); b:SetColorTexture(0.72, 0.50, 0.16, 0.95); b:SetWidth(9)
        local s = cmp:CreateTexture(nil, "ARTWORK", nil, -1); s:SetColorTexture(0.16, 0.20, 0.30, 0.9); s:SetWidth(9)
        bars[i] = { b = b, s = s }
    end
    local barTip = CreateFrame("Frame", nil, cmp); barTip:SetSize(100, 64)
    barTip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Recruiting posts per day"], 1, 0.82, 0.2)
        GameTooltip:AddLine(L["Gold: this week, oldest on the left. Blue: the same day last week."], 1, 1, 1, true); GameTooltip:Show()
    end)
    barTip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ------------------------------------------------------------ bottom row
    local bot = CreateFrame("Frame", nil, root); bot:SetHeight(116)
    bot:SetPoint("BOTTOMLEFT", 0, 0); bot:SetPoint("BOTTOMRIGHT", 0, 0)
    local how = parchment(bot)
    local hIc = icon(how, "Interface\\Icons\\INV_Feather_05", 56); hIc:SetPoint("LEFT", 18, 0)
    local hT = T(how, 18, K.INK, "serifBold"); hT:SetPoint("TOPLEFT", 90, -14); hT:SetText(L["HOW IT WORKS"])
    local HOW = { L["Posts: each member's OutlawOS reports the recruiting ads it posted."],
        L["Invites: every /ginvite you type, counted by your own OutlawOS (1.50.04 and up)."],
        L["Joined: the Audit Log's join credit, so it matches the recruiter counts."] }
    for i, s in ipairs(HOW) do
        local fs = T(how, 13, K.INK2); fs:SetPoint("TOPLEFT", 92, -38 - (i - 1) * 20); fs:SetPoint("RIGHT", how, "RIGHT", -14, 0); fs:SetText("\226\128\162  " .. s)
    end
    local qs = Art.Ornate(bot, 22)
    local qIc = icon(qs, "Interface\\Icons\\INV_Misc_Note_01", 24); qIc:SetPoint("TOPLEFT", 18, -14)
    local qT = T(qs, 18, K.HEAD, "serifBold"); qT:SetPoint("LEFT", qIc, "RIGHT", 10, 0); qT:SetText(L["QUICK STATS"])
    local qRows = {}
    for i = 1, 2 do
        local ic = icon(qs, i == 1 and "Interface\\Icons\\INV_Crown_01" or "Interface\\Icons\\Ability_Hunter_SniperShot", 20)
        ic:SetPoint("TOPLEFT", 20, -48 - (i - 1) * 30)
        local a = T(qs, 14, K.GOLD); a:SetPoint("LEFT", ic, "RIGHT", 10, 0)
        local b = T(qs, 14, K.IVORY, nil, "RIGHT"); b:SetPoint("RIGHT", qs, "RIGHT", -18, 0); b:SetPoint("TOP", ic, "TOP", 0, -2)
        qRows[i] = { a = a, b = b }
    end
    local exp = parchment(bot)
    local seal = icon(exp, "Interface\\Icons\\INV_Misc_Ribbon_01", 46); seal:SetPoint("TOP", 0, -12)
    local expB = abtn(exp, L["Export Report"], 150, 34); expB:SetPoint("BOTTOM", 0, 14)

    ------------------------------------------------------------ left column
    local left = CreateFrame("Frame", nil, root); left:SetWidth(250)
    left:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8); left:SetPoint("BOTTOMLEFT", bot, "TOPLEFT", 0, 8)
    local vo = Art.Ornate(left, 20); vo:SetPoint("TOPLEFT"); vo:SetPoint("TOPRIGHT"); vo:SetHeight(146)
    local voT = T(vo, 17, K.HEAD, "serifBold"); voT:SetPoint("TOPLEFT", 16, -14); voT:SetText(L["VIEW OPTIONS"])
    local viewB = abtn(vo, "", 210, 34, "ld_btn_gold", nil, true); viewB:SetPoint("TOP", 0, -44)
    local allB = abtn(vo, L["Show Everyone"], 210, 36, "ld_btn_dark", "Interface\\Icons\\INV_Misc_Spyglass_03"); allB:SetPoint("TOP", viewB, "BOTTOM", 0, -10)
    local function box(title, anchor)
        local c = Art.Ornate(left, 20); c:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8); c:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -8); c:SetHeight(150)
        local t = T(c, 17, K.HEAD, "serifBold"); t:SetPoint("TOPLEFT", 16, -14); t:SetText(title)
        c.l, c.v = {}, {}
        for i, s in ipairs({ L["Posts"], L["Invites"], L["Joined"], L["Conv. Rate"] }) do
            c.l[i] = T(c, 15, K.IVORY); c.l[i]:SetPoint("TOPLEFT", 22, -44 - (i - 1) * 25); c.l[i]:SetText(s)
            c.v[i] = T(c, 15, K.CREAM, nil, "RIGHT"); c.v[i]:SetPoint("TOPRIGHT", -20, -44 - (i - 1) * 25)
        end
        return c
    end
    local wk = box(L["THIS WEEK"], vo)
    local lw = box(L["LAST WEEK"], wk)

    ------------------------------------------------------------ table
    local tc = Art.Ornate(root, 22)
    tc:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0); tc:SetPoint("BOTTOMRIGHT", bot, "TOPRIGHT", 0, 8)
    local COLS = { { L["Member"], 0, "LEFT" }, { L["Status"], 0.30, "LEFT" }, { L["Posts"], 0.47, "CENTER" }, { L["Invites"], 0.57, "CENTER" },
        { L["Joined"], 0.67, "CENTER" }, { L["Conv. %"], 0.77, "CENTER" }, { L["Last"], 0.88, "CENTER" } }
    local hdr = CreateFrame("Frame", nil, tc); hdr:SetHeight(32); hdr:SetPoint("TOPLEFT", 16, -10); hdr:SetPoint("TOPRIGHT", -26, -10)
    local hline = hdr:CreateTexture(nil, "BORDER"); hline:SetColorTexture(0.85, 0.66, 0.30, 0.35); hline:SetHeight(1); hline:SetPoint("BOTTOMLEFT"); hline:SetPoint("BOTTOMRIGHT")
    local hcells = {}
    for i, c in ipairs(COLS) do hcells[i] = T(hdr, 16, K.HEAD, "serifBold", c[3]); hcells[i]:SetText(c[1]) end
    local sf = CreateFrame("ScrollFrame", nil, tc); sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2); sf:SetPoint("BOTTOMRIGHT", -26, 12)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, tc); bar:SetWidth(8); bar:SetPoint("TOPRIGHT", -12, -46); bar:SetPoint("BOTTOMRIGHT", -12, 14)
    bar:SetOrientation("VERTICAL"); bar:SetMinMaxValues(0, 0); bar:SetValue(0)
    local bbg = bar:CreateTexture(nil, "BACKGROUND"); bbg:SetAllPoints(); bbg:SetColorTexture(0, 0, 0, 0.4)
    local thumb = bar:CreateTexture(nil, "ARTWORK"); thumb:SetColorTexture(0.85, 0.66, 0.30, 0.7); thumb:SetSize(8, 40); bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    local function setScroll(v)
        local max = math.max(0, child:GetHeight() - sf:GetHeight())
        v = math.min(max, math.max(0, v)); bar:SetMinMaxValues(0, max); bar:SetValue(v); sf:SetVerticalScroll(v); bar:SetShown(max > 0)
    end
    sf:EnableMouseWheel(true); sf:SetScript("OnMouseWheel", function(self, d) setScroll(self:GetVerticalScroll() - d * 93) end)
    local empty = T(child, 15, K.SOFT); empty:SetPoint("TOPLEFT", 10, -12)
    local ROW = 31
    local pool = {}
    local function getRow(i)
        local r = pool[i]
        if r then return r end
        r = CreateFrame("Frame", nil, child); r:SetHeight(ROW); r:EnableMouse(true)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        local rh = r:CreateTexture(nil, "HIGHLIGHT"); rh:SetAllPoints(); rh:SetColorTexture(1, 0.95, 0.8, 0.05)
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(22, 22); r.ic:SetPoint("LEFT", 8, 0)
        r.name = T(r, 15, K.IVORY); r.name:SetPoint("LEFT", r.ic, "RIGHT", 12, 0)
        r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(12, 12); r.dot:SetTexture("Interface\\COMMON\\Indicator-Gray")
        r.status = T(r, 15, K.GREEN)
        r.c = {}
        for ci = 3, 7 do r.c[ci] = T(r, 15, K.IVORY, nil, "CENTER") end
        r:SetScript("OnEnter", function(self)
            local d = self.d; if not d then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR"); GameTooltip:SetText(d.name, 1, 0.82, 0.2)
            GameTooltip:AddLine(string.format(L["This week: %d posts, %d invites, %d joined"], d.posts, d.invites, d.joins), 1, 1, 1)
            if d.joinsPrev > 0 then GameTooltip:AddLine(string.format(L["Last week: %d joined"], d.joinsPrev), 0.8, 0.8, 0.8) end
            if d.lifeJoins > 0 then GameTooltip:AddLine(string.format(L["In the Audit Log: %d joins credited"], d.lifeJoins), 0.8, 0.8, 0.8) end
            if d.stale then GameTooltip:AddLine(L["Their last report is over a day old."], 0.8, 0.8, 0.8) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pool[i] = r
        return r
    end

    local function classIcon(tex, classFile)
        local tc2 = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
        if tc2 then tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"); tex:SetTexCoord(tc2[1], tc2[2], tc2[3], tc2[4])
        else tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end
    local function agoShort(ts, now)
        if not ts or ts <= 0 then return L["Never"] end
        local a = math.max(0, now - ts)
        if a < 3600 then return math.max(1, math.floor(a / 60)) .. "m ago" end
        if a < 2 * DAYS then return math.floor(a / 3600) .. "h ago" end
        return math.floor(a / DAYS) .. "d ago"
    end

    -- Everything the page shows, computed once per refresh.
    local function gather()
        local now = time()
        local agg = RE and RE.GetAggregate and RE:GetAggregate(now) or { rows = {}, totals = {} }
        local roster = (GuildOS.EKO and GuildOS.EKO.Roster and GuildOS.EKO:Roster()) or {}
        -- A first name that belongs to one whole name on the roster stands for that whole name.
        local firstOf, clash = {}, {}
        for full in pairs(roster) do
            local first = full:match("^(%S+)")
            if first and first ~= full then
                if firstOf[first] and firstOf[first] ~= full then clash[first] = true end
                firstOf[first] = full
            end
        end
        local function canon(n)
            if type(n) ~= "string" or n == "" then return nil end
            n = n:match("^([^-]+)") or n
            if roster[n] then return n end
            if not n:find(" ") and firstOf[n] and not clash[n] then return firstOf[n] end
            return n
        end
        local people, order = {}, {}
        local function get(n)
            local p = people[n]
            if not p then
                p = { name = n, posts = 0, invites = 0, joins = 0, joinsPrev = 0, lifeJoins = 0, last = 0, part = false, partAt = -1, seen = false, stale = false }
                people[n] = p; order[#order + 1] = p
            end
            return p
        end
        local dailyPosts = { 0, 0, 0, 0, 0, 0, 0 }
        for _, row in ipairs(agg.rows or {}) do
            local n = canon(row.name)
            if n then
                local p = get(n)
                p.seen = true
                p.posts = p.posts + (row.posts7 or 0)
                p.invites = p.invites + (row.invites7 or 0)
                -- The newest report decides the status.
                if (row.last or 0) >= p.partAt then p.part = row.part; p.partAt = row.last or 0; p.stale = row.stale end
                p.last = math.max(p.last, row.last or 0)
                for i = 1, 7 do dailyPosts[i] = dailyPosts[i] + (tonumber(row.dailyPosts and row.dailyPosts[i]) or 0) end
            end
        end
        -- Joined: the Audit Log's credited joins, this week and last week.
        local joins7, joinsPrev = 0, 0
        local log = (GuildOS.GuildManager and GuildOS.GuildManager:GetLog()) or {}
        for _, e in ipairs(log) do
            if e.action == "join" and e.author and e.author ~= "" then
                local n = canon(e.author)
                if n then
                    local p = get(n)
                    p.lifeJoins = p.lifeJoins + 1
                    local age = now - (e.timestamp or 0)
                    if age < 7 * DAYS then p.joins = p.joins + 1; joins7 = joins7 + 1; p.last = math.max(p.last, e.timestamp or 0)
                    elseif age < 14 * DAYS then p.joinsPrev = p.joinsPrev + 1; joinsPrev = joinsPrev + 1 end
                end
            end
        end
        local t = agg.totals or {}
        local tot = { posts = t.posts7 or 0, invites = t.invites7 or 0, joins = joins7,
            postsPrev = t.postsPrev or 0, invitesPrev = t.invitesPrev or 0, joinsPrev = joinsPrev }
        tot.conv = tot.invites > 0 and math.min(1, tot.joins / tot.invites) or 0
        tot.convPrev = tot.invitesPrev > 0 and math.min(1, tot.joinsPrev / tot.invitesPrev) or 0
        for _, p in ipairs(order) do
            local m = roster[p.name]
            p.class = m and m.class
            local active = p.part and p.seen and (now - p.last) <= 48 * 3600
            p.statusKey = (not p.seen) and "none" or (not p.part and "out") or (active and "active") or "paused"
        end
        table.sort(order, function(a, b)
            if a.posts ~= b.posts then return a.posts > b.posts end
            if a.joins ~= b.joins then return a.joins > b.joins end
            if a.invites ~= b.invites then return a.invites > b.invites end
            return a.name < b.name
        end)
        return { now = now, people = order, tot = tot, dailyPosts = dailyPosts }
    end

    local STATUS = { active = { L["Active"], K.GREEN, "Interface\\COMMON\\Indicator-Green" },
        paused = { L["Paused"], K.YEL, "Interface\\COMMON\\Indicator-Yellow" },
        out = { L["Opted out"], K.YEL, "Interface\\COMMON\\Indicator-Yellow" },
        none = { L["No OutlawOS report"], K.SOFT, "Interface\\COMMON\\Indicator-Gray" } }

    local function layout()
        local W = root:GetWidth() or 0
        if W < 600 then return end
        local G = 8
        local titleW, cmpW = math.floor(W * 0.20), math.floor(W * 0.20)
        local tileW = math.floor((W - titleW - cmpW - 5 * G) / 4)
        titleC:ClearAllPoints(); titleC:SetPoint("TOPLEFT", top, "TOPLEFT", 0, 0); titleC:SetSize(titleW, 116)
        for i, c in ipairs(tiles) do
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", top, "TOPLEFT", titleW + G + (i - 1) * (tileW + G), 0); c:SetSize(tileW, 116)
        end
        cmp:ClearAllPoints(); cmp:SetPoint("TOPRIGHT", top, "TOPRIGHT", 0, 0); cmp:SetSize(cmpW, 116)
        local bw = 10
        local bx0 = cmpW - 18 - 7 * (bw + 4)
        for i, b in ipairs(bars) do
            b.b:ClearAllPoints(); b.b:SetPoint("BOTTOMLEFT", cmp, "BOTTOMLEFT", bx0 + (i - 1) * (bw + 4) + 4, 14)
            b.s:ClearAllPoints(); b.s:SetPoint("BOTTOMLEFT", cmp, "BOTTOMLEFT", bx0 + (i - 1) * (bw + 4), 14)
            b.b:SetWidth(bw - 4); b.s:SetWidth(bw - 4)
        end
        barTip:ClearAllPoints(); barTip:SetPoint("BOTTOMRIGHT", cmp, "BOTTOMRIGHT", -14, 12); barTip:SetSize(7 * (bw + 4) + 6, 70)
        local expW, qsW = 170, math.floor(W * 0.36)
        how:ClearAllPoints(); how:SetPoint("TOPLEFT", bot, "TOPLEFT", 0, 0); how:SetPoint("BOTTOMRIGHT", bot, "BOTTOMRIGHT", -(expW + qsW + 2 * G), 0)
        qs:ClearAllPoints(); qs:SetPoint("TOPRIGHT", bot, "TOPRIGHT", -(expW + G), 0); qs:SetSize(qsW, 116)
        exp:ClearAllPoints(); exp:SetPoint("TOPRIGHT", bot, "TOPRIGHT", 0, 0); exp:SetSize(expW, 116)
        local w = math.max(300, sf:GetWidth() or 300)
        child:SetWidth(w)
        for i, c in ipairs(COLS) do
            local x2 = COLS[i + 1] and COLS[i + 1][2] or 1
            hcells[i]:ClearAllPoints()
            if c[3] == "CENTER" then hcells[i]:SetPoint("CENTER", hdr, "LEFT", (c[2] + x2) / 2 * w, 0)
            else hcells[i]:SetPoint("LEFT", hdr, "LEFT", c[2] * w + 8, 0) end
        end
    end

    refresh = function()
        layout()
        local g = gather()
        lastReport = g
        local tot = g.tot
        tiles[1].v:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(tot.posts) or tot.posts); delta(tiles[1].d, tot.posts, tot.postsPrev)
        tiles[2].v:SetText(tot.invites); delta(tiles[2].d, tot.invites, tot.invitesPrev)
        tiles[3].v:SetText(tot.joins); delta(tiles[3].d, tot.joins, tot.joinsPrev)
        if tot.invites > 0 then tiles[4].v:SetText(pct(tot.conv)); delta(tiles[4].d, tot.conv, tot.convPrev, true)
        else tiles[4].v:SetText("\226\128\148"); tiles[4].d:SetText("|cff9a948a" .. L["needs invites"] .. "|r") end
        cL[1]:SetText(string.format(L["Posts: %d vs %d"], tot.posts, tot.postsPrev))
        cL[2]:SetText(string.format(L["Invites: %d vs %d"], tot.invites, tot.invitesPrev))
        cL[3]:SetText(string.format(L["Joined: %d vs %d"], tot.joins, tot.joinsPrev))
        local maxB = 1
        local prevDay = tot.postsPrev / 7
        for i = 1, 7 do maxB = math.max(maxB, g.dailyPosts[i], prevDay) end
        for i = 1, 7 do
            local v = g.dailyPosts[8 - i]   -- index 1 is today; draw oldest first
            bars[i].b:SetHeight(math.max(2, 64 * v / maxB))
            bars[i].s:SetHeight(math.max(2, 64 * prevDay / maxB))
        end
        local function fill(c, posts, invites, joins, conv)
            c.v[1]:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(posts) or posts); c.v[2]:SetText(invites); c.v[3]:SetText(joins)
            c.v[4]:SetText(invites > 0 and pct(conv) or "\226\128\148")
        end
        fill(wk, tot.posts, tot.invites, tot.joins, tot.conv)
        fill(lw, tot.postsPrev, tot.invitesPrev, tot.joinsPrev, tot.convPrev)

        view = view or "active"
        local label = VIEWS[1][2]
        for _, v in ipairs(VIEWS) do if v[1] == view then label = v[2] end end
        viewB.label:SetText(label)
        allB.label:SetText(view == "all" and L["Show Active Only"] or L["Show Everyone"])
        local shown = {}
        for _, p in ipairs(g.people) do
            local busy = p.posts > 0 or p.invites > 0 or p.joins > 0
            if view == "all" or (view == "in" and p.part) or (view == "active" and busy) then shown[#shown + 1] = p end
        end
        local w = math.max(300, child:GetWidth())
        for i, p in ipairs(shown) do
            local r = getRow(i); r.d = p
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW); r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
            classIcon(r.ic, p.class)
            r.name:SetText(p.name); r.name:SetWidth(COLS[2][2] * w - 50)
            local cc = RAID_CLASS_COLORS and p.class and RAID_CLASS_COLORS[p.class]
            if cc then r.name:SetTextColor(cc.r, cc.g, cc.b) else r.name:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]) end
            local s = STATUS[p.statusKey]
            r.dot:ClearAllPoints(); r.dot:SetPoint("LEFT", r, "LEFT", COLS[2][2] * w + 8, 0); r.dot:SetTexture(s[3])
            r.status:ClearAllPoints(); r.status:SetPoint("LEFT", r.dot, "RIGHT", 8, 0); r.status:SetText(s[1]); r.status:SetTextColor(s[2][1], s[2][2], s[2][3])
            local conv = p.invites > 0 and pct(math.min(1, p.joins / p.invites)) or "\226\128\148"
            local vals = { nil, nil, tostring(p.posts), tostring(p.invites), tostring(p.joins), conv, agoShort(p.last, g.now) }
            for ci = 3, 7 do
                local x2 = COLS[ci + 1] and COLS[ci + 1][2] or 1
                r.c[ci]:ClearAllPoints(); r.c[ci]:SetPoint("CENTER", r, "LEFT", (COLS[ci][2] + x2) / 2 * w, 0); r.c[ci]:SetText(vals[ci])
                local col = (vals[ci] == "0" or vals[ci] == "\226\128\148") and K.SOFT or K.IVORY
                r.c[ci]:SetTextColor(col[1], col[2], col[3])
            end
            r:Show()
        end
        for i = #shown + 1, #pool do pool[i]:Hide(); pool[i].d = nil end
        empty:SetShown(#shown == 0)
        empty:SetText(view == "active" and L["Nobody has recruited this week yet. Show Everyone lists the whole guild."] or L["Nobody to show."])
        child:SetHeight(math.max(10, #shown * ROW + 4))
        setScroll(sf:GetVerticalScroll())

        -- Quick stats: who brought in the most joins (then posts), and the best conversion with 3+ invites.
        local topR, topC
        for _, p in ipairs(g.people) do
            if (p.joins > 0 or p.posts > 0) and (not topR or p.joins > topR.joins or (p.joins == topR.joins and p.posts > topR.posts)) then topR = p end
            if p.invites >= 3 and (not topC or p.joins / p.invites > topC.joins / topC.invites) then topC = p end
        end
        qRows[1].a:SetText(L["Top Recruiter: "] .. "|cffeee6d4" .. (topR and topR.name or "\226\128\148") .. "|r")
        qRows[1].b:SetText(topR and string.format(L["%d posts \194\183 %d joins"], topR.posts, topR.joins) or "")
        qRows[2].a:SetText(L["Top Converter: "] .. "|cffeee6d4" .. (topC and topC.name or "\226\128\148") .. "|r")
        qRows[2].b:SetText(topC and string.format(L["%d invites \194\183 %d joins (%s)"], topC.invites, topC.joins, pct(topC.joins / topC.invites)) or L["needs 3+ invites"])
    end

    viewB:SetScript("OnClick", function()
        local idx = 1
        for i, v in ipairs(VIEWS) do if v[1] == view then idx = i end end
        view = VIEWS[idx % #VIEWS + 1][1]
        if GuildOS.db then GuildOS.db.engageView = view end
        setScroll(0); refresh()
    end)
    allB:SetScript("OnClick", function()
        view = (view == "all") and "active" or "all"
        if GuildOS.db then GuildOS.db.engageView = view end
        setScroll(0); refresh()
    end)
    expB:SetScript("OnClick", function()
        local g = lastReport or gather()
        local t = g.tot
        local out = { "**Outlaw Recruiting Report**", "",
            string.format("This week: %d posts, %d invites, %d joined%s", t.posts, t.invites, t.joins, t.invites > 0 and (", " .. pct(t.conv) .. " conversion") or ""),
            string.format("Last week: %d posts, %d invites, %d joined", t.postsPrev, t.invitesPrev, t.joinsPrev), "" }
        for _, p in ipairs(g.people) do
            if p.posts > 0 or p.invites > 0 or p.joins > 0 then
                out[#out + 1] = string.format("%s: %d posts, %d invites, %d joined", p.name, p.posts, p.invites, p.joins)
            end
        end
        GuildOS:ShowExportPopup(L["Recruiting report"], table.concat(out, "\n"), 360)
    end)
    root:SetScript("OnSizeChanged", function() if root:IsVisible() then refresh() end end)
    root:HookScript("OnShow", function() refresh() end)
    return refresh
end

local function BuildEngageSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
        local ok, res = pcall(buildEngageArt, root)
        if ok and res then return res end
        root:Hide()
        if not ok then GuildOS:Print("OutlawOS Engagement (art): " .. tostring(res)) end
    end
    -- The guild's totals lead the screen in `text`, the trend under them softer (#371).
    local totalsFS = UI:CreateText(panel, "", 11, C.text.r, C.text.g, C.text.b)
    totalsFS:SetPoint("TOPLEFT", 0, 0)

    local trendFS = UI:CreateText(panel, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    trendFS:SetPoint("TOPLEFT", 0, -18)

    -- Invite sparkline as texture bars (glyph blocks do not render in the skin fonts).
    -- One bar per day, oldest on the left, newest on the right; heights scaled
    -- to the busiest day. Anchored just right of the trend text.
    local sparkFrame = CreateFrame("Frame", nil, panel)
    sparkFrame:SetSize(SPARK_BARS * SPARK_STEP, SPARK_H)
    sparkFrame:SetPoint("LEFT", trendFS, "RIGHT", 10, 0)
    local sparkBars = {}
    for i = 1, SPARK_BARS do
        local tex = sparkFrame:CreateTexture(nil, "ARTWORK")
        tex:SetTexture(WHITE)
        tex:SetVertexColor(C.label.r, C.label.g, C.label.b, 0.9)   -- data in `label`, not gold (#371)
        tex:SetPoint("BOTTOMLEFT", (i - 1) * SPARK_STEP, 0)
        tex:SetSize(SPARK_BAR_W, 1)
        sparkBars[i] = tex
    end

    -- Fixed column header (aligns with the row x-offsets below): the shared header row (#371).
    local COLS = { name = 8, status = 150, posts = 280, invites = 350, joined = 430, last = 510 }
    local headTop = 18 + 14 + GAP
    MakeTableHeader(panel, {
        { L["MEMBER"], COLS.name }, { L["STATUS"], COLS.status }, { L["POSTS"], COLS.posts },
        { L["INVITES"], COLS.invites }, { L["JOINED"], COLS.joined }, { L["LAST"], COLS.last },
    }, headTop)

    local listHolder = CreateFrame("Frame", nil, panel)
    listHolder:SetPoint("TOPLEFT", 0, -(headTop + 22))
    listHolder:SetPoint("BOTTOMRIGHT", 0, 0)
    local _, content = MakeScrollList(listHolder, "GuildOSMgmtEngageScroll")

    -- One row per member, made once and reused. Every member's self-report repaints this tab, and a
    -- repaint used to make a new row per member and only hide the old ones: a big guild grew the list
    -- to thousands of frames, until `{ content:GetChildren() }` blew the stack (1426x, 7/11).
    local rowPool, emptyFS = {}, nil
    local function rowAt(idx)
        local row = rowPool[idx]
        if row then return row end
        row = MakeRow(content, 0, idx)
        row.nameFS = UI:CreateText(row, "", 11, C.text.r, C.text.g, C.text.b)
        row.nameFS:SetPoint("LEFT", COLS.name, 0)
        row.statusFS = UI:CreateText(row, "", 10, C.text.r, C.text.g, C.text.b)
        row.statusFS:SetPoint("LEFT", COLS.status, 0)
        row.postsFS = UI:CreateText(row, "", 10, C.text.r, C.text.g, C.text.b)
        row.postsFS:SetPoint("LEFT", COLS.posts, 0)
        row.invitesFS = UI:CreateText(row, "", 10, C.text.r, C.text.g, C.text.b)
        row.invitesFS:SetPoint("LEFT", COLS.invites, 0)
        row.joinsFS = UI:CreateText(row, "", 10, C.text.r, C.text.g, C.text.b)
        row.joinsFS:SetPoint("LEFT", COLS.joined, 0)
        row.lastFS = UI:CreateText(row, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
        row.lastFS:SetPoint("LEFT", COLS.last, 0)
        rowPool[idx] = row
        return row
    end

    local refresh
    refresh = function()
        -- Off screen nothing is drawn: showing the tab repaints it (selectSub), with what came meanwhile.
        if not panel:IsVisible() then return end

        local agg = (GuildOS.RecruitEngagement and GuildOS.RecruitEngagement:GetAggregate())
            or { rows = {}, totals = { posts7 = 0, invites7 = 0, joins7 = 0, conv = 0,
                                       postsPrev = 0, invitesPrev = 0, joinsPrev = 0 } }
        local t = agg.totals
        local now = time()

        totalsFS:SetText(format(L["Guild: Posts %d  Invites %d  Joined %d  Conv %d%%"],
            t.posts7, t.invites7, t.joins7, math.floor((t.conv or 0) * 100 + 0.5)))

        trendFS:SetText(format(L["vs last week: invites %s, joins %s"],
            signedDelta(t.invites7 - t.invitesPrev), signedDelta(t.joins7 - t.joinsPrev)))

        -- Guild daily invites summed across members, drive the sparkline bars.
        local gd = { 0, 0, 0, 0, 0, 0, 0 }
        for _, r in ipairs(agg.rows) do
            local di = r.dailyInvites or {}
            for i = 1, 7 do gd[i] = gd[i] + (di[i] or 0) end
        end
        local maxv = 0
        for i = 1, 7 do if gd[i] > maxv then maxv = gd[i] end end
        for i = 1, SPARK_BARS do
            local v = gd[8 - i] or 0   -- bar 1 = 6 days ago (gd[7]); bar 7 = today (gd[1])
            local h = (maxv > 0) and math.max(1, math.floor((v / maxv) * SPARK_H + 0.5)) or 1
            sparkBars[i]:SetHeight(h)
        end

        local yOff = 0
        for idx, r in ipairs(agg.rows) do
            local row = rowAt(idx)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -yOff)
            row:SetPoint("TOPRIGHT", 0, -yOff)

            local nameColor = r.stale and C.textDim or C.text
            row.nameFS:SetText(r.name)
            row.nameFS:SetTextColor(nameColor.r, nameColor.g, nameColor.b)

            local sText, sColor = statusOf(r, now)
            row.statusFS:SetText(sText)
            row.statusFS:SetTextColor(sColor.r, sColor.g, sColor.b)

            row.postsFS:SetText(tostring(r.posts7))
            row.invitesFS:SetText(tostring(r.invites7))
            local jc = r.joins7 > 0 and C.green or C.textDim
            row.joinsFS:SetText(tostring(r.joins7))
            row.joinsFS:SetTextColor(jc.r, jc.g, jc.b)
            row.lastFS:SetText(GuildOS:TimeAgo(r.last))

            row:Show()
            yOff = yOff + ROW_H + 2
        end
        for idx = #agg.rows + 1, #rowPool do rowPool[idx]:Hide() end

        if not emptyFS then
            emptyFS = UI:CreateText(content, L["No recruitment activity yet."], 11, C.silver.r, C.silver.g, C.silver.b)
            emptyFS:SetPoint("TOPLEFT", 0, -4)
        end
        emptyFS:SetShown(#agg.rows == 0)
        content:SetHeight(math.max(1, yOff))
    end

    -- Repaint when a fresh self-report arrives (RecruitEngagement:HandleStats).
    GuildOS.recruitEngagementRefresh = refresh
    return refresh
end

----------------------------------------------------------------------
-- Panel assembly
----------------------------------------------------------------------
function GuildOS:CreateManagementPanel(parent, _mainFrame)
    parent.subPanels = {}
    parent.activeSub = "ready"

    -- Sub-tab bar. Anchored on the left only: UI:FlowBar reads GetWidth to
    -- decide where to wrap, and a frame pinned on both sides reports a
    -- stale width in the same frame its container was resized.
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", 10, -8)
    bar:SetSize(400, TAB_H)
    UI:StyleSubTabBar(bar)

    local subTabBtns = {}
    local subTabList = {}

    -- Quick Tools is for leadership only (EKO:CanQuickTools). Anyone else who lands on it gets Ready for Review.
    local function canQuick()
        return GuildOS.EKO ~= nil and GuildOS.EKO.CanQuickTools ~= nil and GuildOS.EKO:CanQuickTools() == true
    end

    local function canOffice()
        return GuildOS.Office ~= nil and GuildOS.Office:CanAccess() == true
    end

    local function selectSub(key, filter)
        -- "tk:promote" opens the Toolkit on that one of its own pages (the tour, /outlawos open).
        local tkSub = type(key) == "string" and key:match("^tk:(.+)$")
        if tkSub then key = "toolkit" end
        if key == "quick" and not canQuick() then key = "ready" end
        if key == "office" and not canOffice() then key = "ready" end
        parent.activeSub = key
        for k, info in pairs(parent.subPanels) do
            info.panel:SetShown(k == key)
        end
        for k, btn in pairs(subTabBtns) do
            btn:SetActive(k == key)
        end
        local info = parent.subPanels[key]
        if tkSub and info and info.panel.SelectSub then info.panel.SelectSub(tkSub) end
        if info and info.refresh then GuildOS:SafeCall(info.refresh) end
    end
    parent.SelectSub = selectSub   -- deep links: /outlawos banlist, the Now tab

    -- Refresh whatever sub-panel is currently visible (used by GuildManager).
    parent.RefreshActive = function()
        local info = parent.subPanels[parent.activeSub]
        if info and info.refresh then GuildOS:SafeCall(info.refresh) end
    end

    -- Tab width comes from the label, not a constant: eight tabs at a
    -- fixed 120px needed 960px inside a 760px window, which is how the
    -- bar ended up running off the right edge.
    for _, t in ipairs(SUBTABS) do
        local btn = UI:CreateTab(bar, t.label, TAB_MIN_W, true)
        btn:SetWidth(math.max(TAB_MIN_W, math.ceil(btn.label:GetStringWidth()) + TAB_PAD))
        btn:SetScript("OnClick", function() selectSub(t.key) end)
        subTabBtns[t.key] = btn
        subTabList[#subTabList + 1] = btn
    end

    -- One content panel per sub-tab, all sharing the area below the bar.
    -- Anchored to the bar rather than a fixed offset, so a wrapped
    -- two-row tab bar pushes the content down instead of overlapping it.
    -- Flush with the bar's left edge, GAP under it, ending GAP short of its right edge (the bar spans
    -- the parent less 10px a side), as every screen's content does (#371).
    local function makeSubPanel()
        local p = CreateFrame("Frame", nil, parent)
        p:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -GAP)
        p:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -(10 + GAP), 10)
        p:Hide()
        return p
    end

    local builders = {
        suggest  = function(p) return GuildOS.EKO and GuildOS.EKO.BuildSuggestSub and GuildOS.EKO:BuildSuggestSub(p) or BuildSuggestSub(p) end,   -- EKO patch
        motd     = BuildMotdSub,
        log      = BuildLogSub,
        ban      = BuildBanSub,
        engage   = BuildEngageSub,
        leave    = BuildLeaveSub,
        reports  = function(p) return GuildOS.Reports and GuildOS.Reports:BuildSub(p) end,
        install  = function(p) return GuildOS.InstallCheck and GuildOS.InstallCheck:BuildSub(p) end,
        -- EKO patch (UI/EKO.lua)
        ready    = function(p) return GuildOS.EKO and GuildOS.EKO:BuildReadySub(p) end,
        circle   = function(p) return GuildOS.EKO and GuildOS.EKO:BuildCircleSub(p) end,
        desk     = function(p) return GuildOS.EKO and GuildOS.EKO:BuildDeskSub(p) end,
        quick    = function(p) return GuildOS.EKO and GuildOS.EKO:BuildQuickSub(p) end,
        toolkit  = function(p) return GuildOS:CreateToolkitPanel(p) end,
        chatlookup = function(p) return GuildOS:CreateToolkitPanel(p, { only = "chat" }) end,
        office   = function(p) return GuildOS.Office and GuildOS.Office:BuildSub(p) end,
    }
    for _, t in ipairs(SUBTABS) do
        local p = makeSubPanel()
        local refresh = builders[t.key](p)
        parent.subPanels[t.key] = { panel = p, refresh = refresh }
    end

    -- The tabs this viewer may see, shown or hidden to match. A hidden tab takes no space in the bar.
    local function visibleTabs()
        local shown = {}
        for _, t in ipairs(SUBTABS) do
            local b = subTabBtns[t.key]
            if t.leadersOnly then b:SetShown(canQuick()) end
            if t.gmOnly then b:SetShown(canOffice()) end
            if t.key == "chatlookup" then b:SetShown(GuildOS.ChatLookup and GuildOS.ChatLookup:CanUse() and true or false) end
            if b:IsShown() then shown[#shown + 1] = b end
        end
        return shown
    end
    local function flowTabs()
        UI:FlowBar(bar, visibleTabs(), { gap = 4, rowGap = 4, rowH = TAB_H })
    end

    parent:SetScript("OnShow", function()
        flowTabs()
        selectSub(parent.activeSub or "ready")
    end)

    -- Lets Quick Tools open another sub-tab (Ready for Review) without knowing how these tabs are laid out.
    if GuildOS.EKO then GuildOS.EKO.openSub = function(key) selectSub(key) end end

    -- Exposed so the layout can be inspected from outside the builder.
    parent.subTabBar = bar
    parent.subTabList = subTabList

    ----------------------------------------------------------------
    -- Layout: the tab bar wraps, and the visible sub-panel rebuilds so
    -- its scroll content picks up the new width.
    ----------------------------------------------------------------
    UI:MakeResponsive(parent, function(_, w, _)
        bar:SetWidth(math.max(TAB_MIN_W, w - 20))
        flowTabs()
        parent.RefreshActive()
    end)
    ----------------------------------------------------------------
    -- The art version (OutlawOS look): a rail with four views. Desk is one page of cards built here (this
    -- week's posts, addon health, promotions, anniversaries, the audit summary and the quick tools); People,
    -- Admin and The Office show the sub-tabs above, picked by chips, each as it was.
    ----------------------------------------------------------------
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.EKO then
        local okArt, errArt = pcall(function()
        local Art, EKO = GuildOS.Art, GuildOS.EKO
        local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
            CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 }, INK = { 0.20, 0.13, 0.06 } }
        local A, H = { anniv = {} }, {}
        bar:Hide()
        local function T(par, size, col, kind, justify)
            local fs = par:CreateFontString(nil, "OVERLAY")
            if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
            if col then fs:SetTextColor(col[1], col[2], col[3]) end
            fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
            fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
            return fs
        end
        local function tip(f, title, body)
            f:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
                if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            f:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        local function btn(par, w, h, face, label, size, icon)
            local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
            b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
            b.label = T(b, size or 16, K.CREAM, nil, "CENTER")
            if icon then
                b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(h - 14, h - 14); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b.icon:SetPoint("LEFT", 12, 0); b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0); b.label:SetJustifyH("LEFT")
            else b.label:SetPoint("CENTER") end
            b.label:SetText(label or "")
            function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
            function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 30 + (self.icon and (h - 4) or 0))) end
            function b:SetOn(on) if on then self:Enable(); self.label:SetAlpha(1) else self:Disable(); self.label:SetAlpha(0.4) end end
            return b
        end
        local function card(par, title, icon)
            local c = Art.Ornate(par, 22)
            if icon then
                c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetTexture(icon); c.ic:SetSize(30, 30); c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); c.ic:SetPoint("TOPLEFT", 18, -14)
            end
            c.title = T(c, 22, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", icon and 58 or 20, -18); c.title:SetText(title)
            return c
        end
        local function officer() return GuildOS:IsOfficer() end
        local function canQuick() return EKO.CanQuickTools and EKO:CanQuickTools() == true end
        local function canOffice() return GuildOS.Office ~= nil and GuildOS.Office:CanAccess() == true end

        ------------------------------------------------------------ rail and views
        A.rail = Art.Ornate(parent, 24)
        A.rail:SetPoint("TOPLEFT", 10, -8); A.rail:SetPoint("BOTTOMLEFT", 10, 10); A.rail:SetWidth(230)
        A.rIc = A.rail:CreateTexture(nil, "ARTWORK"); A.rIc:SetTexture("Interface\\Icons\\INV_Crown_01"); A.rIc:SetSize(38, 38)
        A.rIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); A.rIc:SetPoint("TOPLEFT", 16, -18)
        A.rHead = T(A.rail, 21, K.HEAD, "serifBold"); A.rHead:SetPoint("TOPLEFT", A.rIc, "TOPRIGHT", 10, 0); A.rHead:SetText(L["INNER CIRCLE"])
        A.rSub = T(A.rail, 14, K.IVORY); A.rSub:SetPoint("TOPLEFT", A.rHead, "BOTTOMLEFT", 0, -4); A.rSub:SetText(L["Leadership Tools"])
        A.area = CreateFrame("Frame", nil, parent)
        A.area:SetPoint("TOPLEFT", A.rail, "TOPRIGHT", 14, 0); A.area:SetPoint("BOTTOMRIGHT", -12, 10)
        A.desk = CreateFrame("Frame", nil, A.area); A.desk:SetAllPoints()
        A.host = CreateFrame("Frame", nil, A.area); A.host:SetAllPoints()
        for _, info in pairs(parent.subPanels) do
            info.panel:SetParent(A.host); info.panel:ClearAllPoints()
            info.panel:SetPoint("TOPLEFT", A.host, "TOPLEFT", 10, -62); info.panel:SetPoint("BOTTOMRIGHT", A.host, "BOTTOMRIGHT", -10, 10)
        end
        -- The Office draws its own header card (its art version), so it takes the whole area and no chip.
        if parent.subPanels.office then
            local op = parent.subPanels.office.panel
            op:ClearAllPoints(); op:SetPoint("TOPLEFT", A.host, "TOPLEFT", 0, 0); op:SetPoint("BOTTOMRIGHT", A.host, "BOTTOMRIGHT", 0, 0)
        end
        local GROUPS = {
            people = { { "chatlookup", "Chat Lookup" }, { "ready", L["Ready for Review"] }, { "circle", L["Inner Circle"] }, { "suggest", L["Suggestions"] }, { "engage", L["Engagement"] }, { "leave", L["Leave Reports"] }, { "install", "Install OutlawOS" } },
            admin = { { "deskfull", L["Outlaw Desk"] }, { "toolkit", L["Toolkit"] }, { "quick", L["Quick Tools"] }, { "motd", L["MOTD / Info"] },
                { "presets", L["Presets"] }, { "ban", L["Ban List"] }, { "log", L["Audit Log"] }, { "reports", "Reports" } },
            office = { { "office", L["The Office"] } },
        }
        -- People sits under its own banner (the People mockup): its sub-tabs go inside it, its pages start below it.
        A.peopleHead = Art.Ornate(A.host, 22)
        A.peopleHead:SetPoint("TOPLEFT", 0, 0); A.peopleHead:SetPoint("TOPRIGHT", 0, 0); A.peopleHead:SetHeight(100); A.peopleHead:Hide()
        A.phIc = A.peopleHead:CreateTexture(nil, "ARTWORK"); A.phIc:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore"); A.phIc:SetSize(42, 42)
        A.phIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); A.phIc:SetPoint("TOPLEFT", 18, -12)
        A.phT = T(A.peopleHead, 22, K.HEAD, "serifBold"); A.phT:SetPoint("TOPLEFT", 72, -12); A.phT:SetText(L["PEOPLE"])
        A.phS = T(A.peopleHead, 14, K.IVORY); A.phS:SetPoint("TOPLEFT", A.phT, "BOTTOMLEFT", 0, -4)
        A.phS:SetText(L["Manage your members, promotions and guild activity."])
        for _, k in ipairs({ "chatlookup", "ready", "circle", "suggest", "engage", "leave" }) do
            local info = parent.subPanels[k]
            if info then info.panel:ClearAllPoints(); info.panel:SetPoint("TOPLEFT", A.host, "TOPLEFT", 0, -110); info.panel:SetPoint("BOTTOMRIGHT", A.host, "BOTTOMRIGHT", 0, 0) end
        end
        A.chips = {}
        local function chipOk(k)
            if k == "quick" then return canQuick() end
            if k == "office" then return canOffice() end
            if k == "chatlookup" then return (GuildOS.ChatLookup and GuildOS.ChatLookup:CanUse()) and parent.subPanels.chatlookup ~= nil or false end
            return parent.subPanels[k == "deskfull" and "desk" or k] ~= nil
        end
        local function showSub(k)
            local real = k == "deskfull" and "desk" or k
            for kk, info in pairs(parent.subPanels) do info.panel:SetShown(kk == real) end
            parent.activeSub = real
            local info = parent.subPanels[real]
            if info and info.refresh then GuildOS:SafeCall(info.refresh) end
        end
        function H.paintChips(group, cur)
            for _, b in pairs(A.chips) do b:Hide() end
            A.peopleHead:SetShown(group == "people")
            if group == "office" then return end
            local x = 10
            local chipY, chipH = -10, 40
            if group == "people" then x, chipY, chipH = 18, -60, 34 end
            for _, c in ipairs(GROUPS[group] or {}) do
                if chipOk(c[1]) then
                    local b = A.chips[c[1]]
                    if not b then
                        b = btn(A.host, 150, 40, "ld_btn_dark", c[2], 17); b:Fit(120)
                        b:SetScript("OnClick", function() A.sel[group] = c[1]; H.paintChips(group, c[1]); showSub(c[1]) end)
                        A.chips[c[1]] = b
                    end
                    if c[1] == "ready" then
                        local n = 0; pcall(function() n = #EKO:Candidates() end)
                        b.label:SetText(c[2] .. (n > 0 and ("  (" .. n .. ")") or "")); b:Fit(120)
                    end
                    if c[1] == "reports" then
                        local n = (GuildOS.Reports and GuildOS.Reports.NewCount and GuildOS.Reports:NewCount()) or 0
                        b.label:SetText(c[2] .. (n > 0 and ("  (" .. n .. " new)") or "")); b:Fit(120)
                    end
                    if c[1] == "leave" then
                        local n = (GuildOS.Leave and GuildOS.Leave.UnseenCount and GuildOS.Leave.UnseenCount()) or 0
                        b.label:SetText(c[2] .. (n > 0 and ("  (" .. n .. " new)") or "")); b:Fit(120)
                    end
                    b:SetHeight(chipH)
                    b:Show(); b:ClearAllPoints(); b:SetPoint("TOPLEFT", A.host, "TOPLEFT", x, chipY)
                    if group == "people" then b:SetFrameLevel(A.peopleHead:GetFrameLevel() + 5) end
                    b:SetFace(c[1] == cur and "ld_btn_gold" or "ld_btn_dark")
                    x = x + b:GetWidth() + 10
                end
            end
        end
        A.sel = { people = "ready", admin = "deskfull", office = "office" }
        A.viewBtns = {}
        function H.setView(key, sub)
            if key == "office" and not canOffice() then key = "desk" end
            A.view = key
            A.desk:SetShown(key == "desk"); A.host:SetShown(key ~= "desk")
            for k, b in pairs(A.viewBtns) do b:SetFace(k == key and "ld_btn_gold" or "ld_btn_dark") end
            if key == "desk" then
                for _, info in pairs(parent.subPanels) do info.panel:Hide() end
                H.Draw()
            else
                if sub then A.sel[key] = sub end
                if not chipOk(A.sel[key]) then A.sel[key] = GROUPS[key][1][1] end
                H.paintChips(key, A.sel[key]); showSub(A.sel[key])
            end
        end
        local VIEWS = { { "desk", L["Desk"], "Interface\\Icons\\INV_Misc_Note_02" }, { "people", L["People"], "Interface\\Icons\\INV_Misc_GroupNeedMore" },
            { "admin", L["Admin"], "Interface\\Icons\\INV_Misc_Gear_01" }, { "office", L["The Office"], "Interface\\Icons\\INV_Crown_01" } }
        for i, v in ipairs(VIEWS) do
            local b = btn(A.rail, 206, 50, "ld_btn_dark", v[2], 19, v[3])
            b:SetPoint("TOPLEFT", 12, -86 - (i - 1) * 58)
            b:SetScript("OnClick", function() H.setView(v[1]) end)
            A.viewBtns[v[1]] = b
        end

        ------------------------------------------------------------ This Week's Posts
        A.posts = card(A.desk, L["THIS WEEK'S POSTS"], "Interface\\Icons\\INV_Crown_01")
        A.annBtn = btn(A.posts, 200, 36, "ld_btn_gold", L["Post Announcement"], 16); A.annBtn:Fit(180); A.annBtn:SetPoint("TOPRIGHT", -18, -14)
        A.annBtn:SetScript("OnClick", function() if GuildOS.Announcements then GuildOS.Announcements.OpenPopup() end end)
        tip(A.annBtn, L["Post Announcement"], L["Shows a box on everyone's screen for about six seconds."])
        local function openChat(text) if text and ChatFrame_OpenChat then ChatFrame_OpenChat("/g " .. text) end end
        local function lotwPost()
            local l = EKO:Lotw()
            local text = l and l.text or ""
            local out = { "Location of the Week" }
            for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
                local tier, hint = raw:match("^%s*(%a+):%s*(.+)$")
                if tier and (tier == "Theme" or tier == "Easy" or tier == "Medium" or tier == "Hard") then out[#out + 1] = "**" .. tier .. ":** " .. hint end
            end
            EKO:TextPopup(L["Location of the Week post"], L["Select all and copy (Ctrl+A, Ctrl+C), then paste it in Discord."], table.concat(out, "\n"), function() end)
        end
        local POSTS = {
            { L["The Outlaw Gazette"], "Interface\\Icons\\INV_Scroll_03",
              edit = function() EKO:OpenGazetteEditor() end, canEdit = function() return EKO:CanEditAbout() end,
              post = function() EKO:ShowGazettePopup(EKO:Gazette()) end, pTip = L["Shows this week's Gazette, ready to copy into Discord."] },
            { L["Location of the Week"], "Interface\\Icons\\INV_Misc_Map_01",
              edit = function() EKO:EditLotw() end, canEdit = officer, post = lotwPost, pTip = L["This week's riddles, ready to copy into Discord."] },
            { L["Bounty Hunter of the Month"], "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
              edit = function()
                  local Plus = GuildOS.Market and GuildOS.Market.Plus
                  if Plus and Plus.Prompt then Plus.Prompt(L["Bounty Hunter of the Month"], L["The name to crown. It shows through this month."], "", function(n) if n and strtrim(n) ~= "" then EKO:SetHunter(n); H.Draw() end end, 40) end
              end, canEdit = officer,
              post = function() local h = EKO:Hunter(); if h and h.name then openChat(string.format("Big congrats to %s, our Bounty Hunter of the Month! Thanks for keeping the board busy, Outlaws.", h.name)) else GuildOS:Print(L["Nobody is crowned yet."]) end end,
              pTip = L["Opens guild chat with a congrats line, ready to send."] },
            { L["Raffle"], "Interface\\Icons\\INV_Misc_Ticket_Tarot_Madness",
              edit = function() EKO:EditRafflePrizes() end, canEdit = officer,
              post = function() local a = EKO:RaffleAnnouncement(); if a then openChat(a) else GuildOS:Print(L["No raffle winners drawn yet."]) end end,
              pTip = L["Opens guild chat with the winners, ready to send."] },
            { L["Movie Night"], "Interface\\Icons\\INV_Misc_Film_01",
              edit = function()
                  local win = _mainFrame
                  if win and win.SetActiveTab then win:SetActiveTab("guild", true) end
                  GuildOS:Print(L["Movie Night is edited under Gilded Feather > Movies."])
              end, canEdit = officer,
              post = function() EKO:TextPopup(L["Movie night post"], L["Select all and copy (Ctrl+A, Ctrl+C), then paste it in Discord."], EKO:MovieNightPost(), function() end) end,
              pTip = L["This week's Discord post."] },
        }
        A.postTiles = {}
        for i, p in ipairs(POSTS) do
            local t = CreateFrame("Frame", nil, A.posts)
            t.bg = t:CreateTexture(nil, "BACKGROUND"); t.bg:SetTexture(Art.Tex("parchment_clean")); t.bg:SetAllPoints()
            t.ic = t:CreateTexture(nil, "ARTWORK"); t.ic:SetTexture(p[2]); t.ic:SetSize(56, 56); t.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); t.ic:SetPoint("TOP", 0, -14)
            t.n = t:CreateFontString(nil, "OVERLAY"); Art.SetSerif(t.n, 17, "", "serifBold"); t.n:SetTextColor(K.INK[1], K.INK[2], K.INK[3])
            t.n:SetPoint("TOP", t.ic, "BOTTOM", 0, -6); t.n:SetJustifyH("CENTER"); t.n:SetWordWrap(true); t.n:SetText(p[1])
            t.edit = btn(t, 70, 32, "ld_btn_dark", L["Edit"], 15)
            t.post = btn(t, 70, 32, "ld_btn_dark", L["Post"], 15)
            t.edit:SetScript("OnClick", function() p.edit() end)
            t.post:SetScript("OnClick", function() p.post() end)
            tip(t.post, p[1], p.pTip)
            t.def = p
            A.postTiles[i] = t
        end

        ------------------------------------------------------------ Addon Health
        A.health = card(A.desk, L["ADDON HEALTH"], "Interface\\Icons\\INV_Misc_Gear_08")
        A.hLine = T(A.health, 17, K.CREAM)
        A.hBg = A.health:CreateTexture(nil, "BORDER"); A.hBg:SetColorTexture(0.02, 0.05, 0.08, 1); A.hBg:SetHeight(20)
        A.hFill = A.health:CreateTexture(nil, "ARTWORK"); A.hFill:SetColorTexture(0.22, 0.62, 0.25, 1); A.hFill:SetHeight(14)
        A.hPct = T(A.health, 16, K.CREAM, nil, "RIGHT")
        A.hN, A.hL = {}, {}
        for i, l in ipairs({ L["OutlawOS"], L["GuildOS"], L["No Addon"] }) do
            A.hN[i] = T(A.health, 28, K.CREAM, "serifBold", "CENTER"); A.hL[i] = T(A.health, 16, K.IVORY, nil, "CENTER"); A.hL[i]:SetText(l)
        end
        A.check = btn(A.health, 220, 38, "ld_btn_dark", L["Check Who's Online"], 17, "Interface\\Icons\\Spell_Holy_Restoration"); A.check:Fit(200)
        A.check:SetScript("OnClick", function() EKO:CheckPatch(); C_Timer.After(3, H.Draw) end)
        A.hList = btn(A.health, 120, 30, "ld_btn_dark", L["Details"], 14); A.hList:Fit(90)
        A.hList:SetScript("OnClick", function() H.setView("admin", "deskfull") end)
        tip(A.hList, L["Details"], L["Every leader's version and the lists of who is on which addon, on the full Outlaw Desk."])

        ------------------------------------------------------------ Promotions
        A.promo = card(A.desk, L["PROMOTIONS"], "Interface\\Icons\\INV_Misc_Ribbon_01")
        A.promoRows = {}
        for i, d in ipairs({ { L["Ready for Review"], "Interface\\Icons\\INV_Misc_GroupNeedMore", "ready" },
            { L["Inner Circle Trials"], "Interface\\Icons\\INV_Shield_06", "circle" }, { L["Suggestions"], "Interface\\Icons\\INV_Misc_Bulb_01", "suggest" } }) do
            local r = CreateFrame("Frame", nil, A.promo); r:SetHeight(44)
            r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetTexture(d[2]); r.ic:SetSize(32, 32); r.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.ic:SetPoint("LEFT", 0, 0)
            r.n = T(r, 19, K.CREAM); r.n:SetPoint("LEFT", r.ic, "RIGHT", 12, 0); r.n:SetText(d[1])
            r.v = T(r, 16, K.IVORY)
            r.b = btn(r, 100, 36, "ld_btn_dark", L["View"], 16); r.b:Fit(90); r.b:SetPoint("RIGHT", 0, 0)
            r.b:SetScript("OnClick", function() H.setView("people", d[3]) end)
            A.promoRows[i] = r
        end

        ------------------------------------------------------------ Anniversaries
        A.ann = card(A.desk, L["ANNIVERSARIES"], "Interface\\Icons\\INV_Misc_Gift_02")
        A.shout = btn(A.ann, 200, 36, "ld_btn_gold", "", 16); A.shout:SetPoint("TOPRIGHT", -18, -14)
        A.annSub = T(A.ann, 17, K.CREAM)
        A.annAll = btn(A.ann, 110, 36, "ld_btn_dark", L["View all"], 15); A.annAll:Fit(100)
        A.annAll:SetScript("OnClick", function() H.setView("admin", "deskfull") end)
        A.annNone = T(A.ann, 15, K.SOFT)

        ------------------------------------------------------------ Audit summary
        A.aud = card(A.desk, L["AUDIT SUMMARY"], "Interface\\Icons\\INV_Misc_Note_05")
        A.audN, A.audL = {}, {}
        local AUD_IC = { "Interface\\Icons\\INV_Scroll_03", "Interface\\Icons\\INV_Misc_GroupLooking", "Interface\\Icons\\INV_Misc_PocketWatch_01" }
        for i, l in ipairs({ L["Officer Actions"], L["Total Guild Actions"], L["Last Action"] }) do
            local ic = A.aud:CreateTexture(nil, "ARTWORK"); ic:SetTexture(AUD_IC[i]); ic:SetSize(40, 40); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            A.audN[i] = T(A.aud, i == 3 and 22 or 30, K.CREAM, "serifBold", "CENTER")
            A.audL[i] = T(A.aud, 15, K.IVORY, nil, "CENTER"); A.audL[i]:SetWordWrap(true)
            A.audN[i].ic = ic
        end
        A.audSub = { L["(Last 7 Days)"], L["(Last 30 Days)"], "" }
        A.audView = btn(A.aud, 100, 32, "ld_btn_dark", L["Open log"], 14); A.audView:Fit(90); A.audView:SetPoint("TOPRIGHT", -16, -14)
        A.audView:SetScript("OnClick", function() H.setView("admin", "log") end)

        ------------------------------------------------------------ Guild Quick Tools
        A.qt = card(A.desk, L["GUILD QUICK TOOLS"], "Interface\\Icons\\INV_Misc_Wrench_01")
        local QT = {
            { L["Location of the Week"], "Interface\\Icons\\INV_Misc_Map_01", function() EKO:EditLotw() end, officer },
            { L["Bounty Hunter of Month"], "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", function() POSTS[3].edit() end, officer },
            { L["Ready for Review"], "Interface\\Icons\\INV_Misc_GroupNeedMore", function() H.setView("people", "ready") end },
            { L["Bounty Board"], "Interface\\Icons\\INV_Misc_Coin_02", function()
                local bt = EKO:Bounties()
                EKO:TextPopup(L["This week's Bounty Board"], "One dungeon per line. Start with Low:, Mid:, High: or Max: (50+) for its tier, e.g.  Low: The Hall of Thanes",
                    bt and bt.text or "Low: \nLow: \nMid: \nMid: \nHigh: \nHigh: \nMax: \nMax: ", function(t) EKO:SaveBounties(t); H.Draw() end)
            end, officer },
            { L["Raffle"], "Interface\\Icons\\INV_Misc_Ticket_Tarot_Madness", function() H.setView("admin", "quick") end, canQuick },
            { L["Gazette & Announcements"], "Interface\\Icons\\INV_Scroll_03", function() EKO:ShowGazettePopup(EKO:Gazette()) end },
            { L["Bank Goal"], "Interface\\Icons\\INV_Misc_Coin_17", function()
                local g = EKO:BankGoal()
                EKO:TextPopup(L["Guild bank goal"], "The gold, then the goal's name, e.g.  250 Raid consumables. 0 clears it.",
                    g and (g.gold .. " " .. (g.name or "")) or "", function(t)
                        local n, name = t:match("^%s*(%d+)%s*(.-)%s*$")
                        if n then EKO:SetBankGoal(tonumber(n), name) end
                    end)
            end, officer },
            { L["Movie Night"], "Interface\\Icons\\INV_Misc_Film_01", function() POSTS[5].post() end },
            { L["Checks"], "Interface\\RaidFrame\\ReadyCheck-Ready", function() EKO:CheckPatch() end },
        }
        A.qtBtns = {}
        for i, q in ipairs(QT) do
            local b = btn(A.qt, 220, 42, "ld_btn_dark", q[1], 16, q[2])
            if q[2]:find("ReadyCheck") then b.icon:SetTexCoord(0, 1, 0, 1) end
            b:SetScript("OnClick", q[3]); b.can = q[4]
            A.qtBtns[i] = b
        end
        tip(A.qtBtns[5], L["Raffle"], L["Draws, prizes and the winners: opens Quick Tools."])

        ------------------------------------------------------------ paint
        function H.paint()
            local off = officer()
            for _, t in ipairs(A.postTiles) do t.edit:SetOn(t.def.canEdit and t.def.canEdit() and true or false) end
            A.annBtn:SetShown(GuildOS.Announcements and GuildOS.Announcements.CanPost() and true or false)
            -- addon health
            local users, current = 0, 0
            local LEAD_RANKS = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true,
                ["recruiter"] = true, ["herald"] = true, ["raid marshal"] = true }
            local seen = {}
            for _, u in ipairs(EKO:PatchUsers() or {}) do seen[(u.name or ""):match("^([^-]+)") or u.name] = u end
            local roster = EKO:Roster() or {}
            for name, m in pairs(roster) do
                if EKO:IsLeader(name) or (m.rank and LEAD_RANKS[m.rank:lower()]) then
                    users = users + 1
                    if seen[name] and seen[name].v == EKO.PATCH_VERSION then current = current + 1 end
                end
            end
            A.hLine:SetText(string.format(L["%d of %d leaders are on the latest version"], current, users))
            A.hPctVal = users > 0 and current / users or 0
            A.hPct:SetText(math.floor(A.hPctVal * 100 + 0.5) .. "%")
            local recent = ((GetServerTime and GetServerTime()) or time()) - (EKO.PATCH_RECENT_DAYS or 14) * 86400
            local checked = {}
            for name, u in pairs(seen) do if u.at and u.at >= recent then checked[name] = true end end
            local onO, still, none = 0, 0, 0
            for name, m in pairs(roster) do
                local mem = EKO:MemberRecord(name, m.full)
                if checked[name] then onO = onO + 1 elseif mem and mem.addonVersion then still = still + 1 else none = none + 1 end
            end
            A.hN[1]:SetText(tostring(onO)); A.hN[2]:SetText(tostring(still)); A.hN[3]:SetText(tostring(none))
            -- promotions
            local ready, trials, sugg = 0, 0, 0
            pcall(function() ready = #EKO:Candidates() end)
            pcall(function() local l = EKO:ActiveLeaders(roster); trials = type(l) == "table" and #l or 0 end)
            pcall(function() local d = EKO:SuggestData(); sugg = #(d.soon or {}) + #(d.cleanup or {}) end)
            A.promoRows[1].v:SetText("|TInterface\\Icons\\INV_Misc_GroupNeedMore:16|t  " .. ready .. " " .. L["eligible"])
            A.promoRows[2].v:SetText("|TInterface\\Icons\\INV_Misc_GroupNeedMore:16|t  " .. trials .. " " .. L["in trials"])
            A.promoRows[3].v:SetText("|TInterface\\Icons\\INV_Misc_Bulb_01:16|t  " .. sugg .. " " .. L["suggested"])
            -- anniversaries
            local list = (EKO.Anniversaries and EKO:Anniversaries()) or {}
            local byDays = {}
            for _, a in ipairs(list) do byDays[a.days] = byDays[a.days] or {}; table.insert(byDays[a.days], a) end
            local bestD, best = nil, {}
            for d, g in pairs(byDays) do if #g > #best then bestD, best = d, g end end
            local function dayWord(d) return d == 7 and L["1 week"] or d == 14 and L["2 weeks"] or d == 21 and L["3 weeks"] or d == 28 and L["4 weeks"]
                or d == 30 and L["1 month"] or d == 90 and L["3 months"] or d == 180 and L["6 months"] or d == 365 and L["1 year"] or (d .. " days") end
            A.shout:SetShown(#best > 0)
            if #best > 0 then
                A.shout.label:SetText(string.format(L["Shout out all (%d)"], #best)); A.shout:Fit(170)
                A.annSub:SetText(string.format(L["%s anniversaries this week (%d)"], dayWord(bestD), #best))
                A.shout:SetScript("OnClick", function()
                    local msg = #best == 1 and string.format("Happy Ledger anniversary %s! %s with the Outlaws. Free by choice, bound by bond!", best[1].name, dayWord(bestD))
                        or string.format("Happy %s Ledger anniversary to the %d Outlaws who joined us %s ago! Glad you're here. Free by choice, bound by bond!", dayWord(bestD), #best, dayWord(bestD))
                    openChat(msg)
                end)
            else
                A.annSub:SetText("")
            end
            A.annNone:SetText(#list == 0 and L["No anniversaries this week."] or "")
            A.annList = best
            -- audit
            local log = {}
            pcall(function() log = GuildOS.GuildManager:GetLog() or {} end)
            local t = (GetServerTime and GetServerTime()) or time()
            local off7, all30, last = 0, 0, 0
            for _, e in ipairs(log) do
                local ts = tonumber(e.timestamp) or 0
                if ts > last then last = ts end
                if t - ts <= 30 * 86400 then all30 = all30 + 1 end
                if t - ts <= 7 * 86400 and e.action ~= "join" and e.action ~= "leave" and e.author and e.author ~= "" then off7 = off7 + 1 end
            end
            A.audN[1]:SetText(tostring(off7)); A.audN[2]:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(all30) or tostring(all30))
            A.audN[3]:SetText(last > 0 and date("%b %d, %Y", last) or "\226\128\148")
            for i = 1, 3 do A.audL[i]:SetText(A.audL[i].base or "") end
            A.audView:SetShown(off)
            -- quick tools
            for _, b in ipairs(A.qtBtns) do b:SetOn(not b.can or b.can()) end
            A.viewBtns.office:SetShown(canOffice())
        end

        function H.layout()
            local W = A.desk:GetWidth() or 1500
            local Ht = A.desk:GetHeight() or 900
            local G = 14
            local topH = 270
            local pW = math.floor((W - G) * 0.62)
            A.posts:ClearAllPoints(); A.posts:SetPoint("TOPLEFT", 0, 0); A.posts:SetSize(pW, topH)
            A.health:ClearAllPoints(); A.health:SetPoint("TOPLEFT", A.posts, "TOPRIGHT", G, 0); A.health:SetSize(W - pW - G, topH)
            local tw = math.floor((pW - 36 - 4 * 8) / 5)
            for i, t in ipairs(A.postTiles) do
                t:ClearAllPoints(); t:SetPoint("TOPLEFT", A.posts, "TOPLEFT", 18 + (i - 1) * (tw + 8), -60); t:SetSize(tw, topH - 78)
                t.n:SetWidth(tw - 12)
                local bw = math.floor((tw - 24) / 2)
                t.edit:SetWidth(bw); t.post:SetWidth(bw)
                t.edit:ClearAllPoints(); t.edit:SetPoint("BOTTOMLEFT", 8, 10)
                t.post:ClearAllPoints(); t.post:SetPoint("BOTTOMRIGHT", -8, 10)
            end
            local hW = W - pW - G
            A.hLine:ClearAllPoints(); A.hLine:SetPoint("TOPLEFT", 20, -62)
            A.hBg:ClearAllPoints(); A.hBg:SetPoint("TOPLEFT", 20, -92); A.hBg:SetPoint("TOPRIGHT", -70, -92)
            A.hFill:ClearAllPoints(); A.hFill:SetPoint("LEFT", A.hBg, "LEFT", 3, 0); A.hFill:SetWidth(math.max(2, (hW - 96) * (A.hPctVal or 0)))
            A.hPct:ClearAllPoints(); A.hPct:SetPoint("LEFT", A.hBg, "RIGHT", 10, 0)
            local third = math.floor((hW - 40) / 3)
            for i = 1, 3 do
                local cx = 20 + (i - 1) * third + third / 2
                A.hN[i]:ClearAllPoints(); A.hN[i]:SetPoint("TOP", A.health, "TOPLEFT", cx, -124)
                A.hL[i]:ClearAllPoints(); A.hL[i]:SetPoint("TOP", A.hN[i], "BOTTOM", 0, -4)
            end
            A.check:ClearAllPoints(); A.check:SetPoint("BOTTOM", A.health, "BOTTOM", -50, 18)
            A.hList:ClearAllPoints(); A.hList:SetPoint("LEFT", A.check, "RIGHT", 10, 0)
            -- middle row
            local midH = 210
            local lW = math.floor((W - G) * 0.42)
            A.promo:ClearAllPoints(); A.promo:SetPoint("TOPLEFT", A.posts, "BOTTOMLEFT", 0, -G); A.promo:SetSize(lW, midH)
            A.ann:ClearAllPoints(); A.ann:SetPoint("TOPLEFT", A.promo, "TOPRIGHT", G, 0); A.ann:SetSize(W - lW - G, midH)
            for i, r in ipairs(A.promoRows) do
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", A.promo, "TOPLEFT", 20, -58 - (i - 1) * 48); r:SetPoint("RIGHT", A.promo, "RIGHT", -20, 0)
                r.v:ClearAllPoints(); r.v:SetPoint("LEFT", r, "LEFT", math.floor(lW * 0.50), 0)
            end
            local aW = W - lW - G
            A.annSub:ClearAllPoints(); A.annSub:SetPoint("TOPLEFT", 20, -60)
            A.annNone:ClearAllPoints(); A.annNone:SetPoint("TOPLEFT", 20, -64)
            A.annAll:ClearAllPoints(); A.annAll:SetPoint("BOTTOMRIGHT", -18, 34)
            local list = A.annList or {}
            local maxP = math.max(0, math.floor((aW - 40 - 130) / 76))
            for i = 1, math.max(maxP, #A.anniv) do
                local a = i <= maxP and list[i]
                local p = A.anniv[i]
                if a and not p then
                    p = CreateFrame("Frame", nil, A.ann); p:SetSize(68, 76)
                    p.edge = p:CreateTexture(nil, "BACKGROUND"); p.edge:SetAllPoints()
                    p.t = p:CreateTexture(nil, "ARTWORK"); p.t:SetPoint("TOPLEFT", 3, -3); p.t:SetPoint("BOTTOMRIGHT", -3, 3)
                    p.t:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
                    p:EnableMouse(true)
                    p:SetScript("OnEnter", function(self) if self.who then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(self.who, 1, 1, 1); GameTooltip:Show() end end)
                    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    A.anniv[i] = p
                end
                if p then
                    p:SetShown(a and true or false)
                    if a then
                        local m = (EKO:Roster() or {})[a.name] or {}
                        local cls = (m.class or ""):upper()
                        local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
                        if tc then p.t:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) else p.t:SetTexCoord(0, 0.25, 0, 0.25) end
                        local cr, cg, cb = GuildOS:GetClassColor(cls)
                        p.edge:SetColorTexture(cr or 0.75, cg or 0.58, cb or 0.32, 0.9)
                        p.who = a.name
                        p:ClearAllPoints(); p:SetPoint("TOPLEFT", A.ann, "TOPLEFT", 20 + (i - 1) * 76, -96)
                    end
                end
            end
            -- bottom row
            local botH = Ht - topH - midH - 2 * G
            A.aud:ClearAllPoints(); A.aud:SetPoint("TOPLEFT", A.promo, "BOTTOMLEFT", 0, -G); A.aud:SetSize(lW, botH)
            A.qt:ClearAllPoints(); A.qt:SetPoint("TOPLEFT", A.aud, "TOPRIGHT", G, 0); A.qt:SetSize(W - lW - G, botH)
            local at = math.floor((lW - 40) / 3)
            local subs = A.audSub
            for i = 1, 3 do
                local cx = 20 + (i - 1) * at + at / 2
                local n = A.audN[i]
                n.ic:ClearAllPoints(); n.ic:SetPoint("TOP", A.aud, "TOPLEFT", cx, -60)
                n:ClearAllPoints(); n:SetPoint("TOP", n.ic, "BOTTOM", 0, -6)
                A.audL[i]:ClearAllPoints(); A.audL[i]:SetPoint("TOP", n, "BOTTOM", 0, -4); A.audL[i]:SetWidth(at - 8)
                A.audL[i]:SetText(({ L["Officer Actions"], L["Total Guild Actions"], L["Last Action"] })[i] .. (subs[i] ~= "" and ("\n|cffb9ab8e" .. subs[i] .. "|r") or ""))
            end
            local qW = W - lW - G
            local cols = 3
            local bw = math.floor((qW - 40 - (cols - 1) * 10) / cols)
            for i, b in ipairs(A.qtBtns) do
                local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
                b:ClearAllPoints(); b:SetPoint("TOPLEFT", A.qt, "TOPLEFT", 20 + c * (bw + 10), -60 - r * 50); b:SetWidth(bw)
            end
        end

        function H.Draw()
            if not A.desk:IsVisible() then return end
            for _, fn in ipairs({ H.paint, H.layout }) do
                local ok, err = pcall(fn)
                if not ok and not H.warned then H.warned = true; GuildOS:Print("Inner Circle: " .. tostring(err)) end
            end
        end
        A.desk:SetScript("OnShow", function() H.Draw(); C_Timer.After(0.05, H.Draw) end)
        A.desk:SetScript("OnSizeChanged", function() H.Draw() end)
        local since = 0
        A.desk:SetScript("OnUpdate", function(_, el) since = since + el; if since >= 5 then since = 0; H.Draw() end end)
        if Art.OnFontsRedrawn then Art.OnFontsRedrawn(A.desk, function() H.Draw() end) end

        -- Deep links and EKO's own jumps land in the right view.
        local GROUP_OF = { chatlookup = "people", ready = "people", circle = "people", suggest = "people", engage = "people", leave = "people", install = "people",
            desk = "admin", toolkit = "admin", quick = "admin", motd = "admin", presets = "admin", ban = "admin", log = "admin", reports = "admin", office = "office" }
        local deepSelect = function(key, filter)
            local tkSub = type(key) == "string" and key:match("^tk:(.+)$")
            if tkSub then
                H.setView("admin", "toolkit")
                local info = parent.subPanels.toolkit
                if info and info.panel.SelectSub then info.panel.SelectSub(tkSub) end
                return
            end
            local g = GROUP_OF[key]
            if not g then H.setView("desk") return end
            H.setView(g, key == "desk" and "deskfull" or key)
        end
        parent.SelectSub = deepSelect
        -- the Toolkit's Chat Lookup box and anything else that wants a lookup lands on the People chip and runs it
        GuildOS.OpenChatLookup = function(q)
            deepSelect("chatlookup")
            local info = parent.subPanels.chatlookup
            if info and info.panel.Search then info.panel.Search(q) end
        end
        EKO.openSub = function(key) deepSelect(key) end
        parent.RefreshActive = function()
            if A.view == "desk" then H.Draw() else
                local info = parent.subPanels[parent.activeSub]
                if info and info.refresh then GuildOS:SafeCall(info.refresh) end
            end
        end
        parent:SetScript("OnShow", function() H.setView(A.view or "desk") end)
        H.setView("desk")
        end)
        if not okArt then GuildOS:Print("Inner Circle art could not start: " .. tostring(errArt)) end
    end
end
