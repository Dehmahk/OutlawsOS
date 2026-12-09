----------------------------------------------------------------------
-- Guild OS - Recruitment Plus, the drawing: the Pipeline, Activity, Analytics, Templates and Alumni views, the
-- name menu every list shares, and the trial decision window. The rules are in Modules/RecruitPlus.lua.
-- RosterFrame.lua's Recruitment tab hands in `h`, the helpers its OutlawOS look is made of (Art, K, T, btn,
-- tip, input, classIcon, fmtDate, parchment), so these views look like the rest of the tab.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local UI = GuildOS.UI
local X = {}
GuildOS.RecruitPlusUI = X

local function RP() return GuildOS.RecruitPlus end
local function shortOf(s) return type(s) == "string" and (s:match("^([^-]+)") or s) or "" end
local DAY = 86400

local function prompt(title, hint, default, onOk, max)
    local Plus = GuildOS.MarketPlus
    if Plus and Plus.Prompt then Plus.Prompt(title, hint, default or "", onOk, max or 120) end
end
X.Prompt = prompt

local function classColorHex(class)
    local r, g, b = GuildOS:GetClassColor(class)
    return string.format("|cff%02x%02x%02x", (r or 1) * 255, (g or 1) * 255, (b or 1) * 255)
end

----------------------------------------------------------------------
-- The name menu: right-click a name anywhere in Recruitment (23)
----------------------------------------------------------------------
local menuFrame
local function showMenu(anchor, items)
    menuFrame = menuFrame or CreateFrame("Frame", "OutlawOSRecruitPlusMenu", UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(menuFrame, function(_, level, list)
        for _, it in ipairs(list or items) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = it.text
            info.notCheckable = true
            info.disabled = it.disabled
            info.func = it.func
            if it.menu then info.hasArrow, info.menuList, info.func = true, it.menu, nil end
            UIDropDownMenu_AddButton(info, level)
        end
    end, "MENU")
    ToggleDropDownMenu(1, nil, menuFrame, anchor or "cursor", 0, 0)
end
X.ShowMenu = showMenu

-- opts: { class, trialKey, onChange }
function X.NameMenu(anchor, name, opts)
    local rp = RP()
    opts = opts or {}
    name = shortOf(name)
    if name == "" or not rp then return end
    local items = {}
    items[#items + 1] = { text = "Whisper", func = function() if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. ((GuildOS.WhisperTarget and GuildOS:WhisperTarget(name)) or name) .. " ") end end }
    local reply = {}
    for _, t in ipairs(rp:Templates()) do
        reply[#reply + 1] = { text = t.name, func = function() rp:Whisper(name, t.text, opts.class) end }
    end
    items[#items + 1] = { text = "Quick reply", menu = reply }
    if CanGuildInvite and CanGuildInvite() and not opts.noInvite then
        items[#items + 1] = { text = "Invite to guild", func = function()
            if GuildOS.Compat and GuildOS.Compat.GuildInvite then GuildOS.Compat.GuildInvite(name) end
        end }
    end
    if opts.trialKey and GuildOS:IsOfficer() then
        items[#items + 1] = { text = "Add officer note", func = function()
            prompt("Recruit note", "A note on " .. name .. ". Officers only.", "", function(text)
                if text and text ~= "" and GuildOS.TrialTracker then GuildOS.TrialTracker:AddTrialNote(opts.trialKey, text) end
                if opts.onChange then opts.onChange() end
            end, 120)
        end }
    end
    if GuildOS.GuildManager and GuildOS.GuildManager.OpenNativeGuild then
        items[#items + 1] = { text = "Open guild panel", func = function() GuildOS.GuildManager:OpenNativeGuild(name) end }
    end
    local d = rp:DB()
    if d.pipeline[name:lower()] then
        items[#items + 1] = { text = "Mark as contacted", func = function() rp:SetStage(name, "contacted") end }
        items[#items + 1] = { text = "Remove from pipeline", func = function() rp:RemoveProspect(name) end }
    else
        items[#items + 1] = { text = "Add to pipeline", func = function() rp:AddProspect(name, { class = opts.class, src = "manual" }); GuildOS:Print(name .. " is in your Pipeline.") end }
    end
    if rp:AlumniOf(name) then
        items[#items + 1] = { text = "Remove from alumni", func = function() rp:RemoveAlumni(name) end }
    end
    for _, it in ipairs(opts.extra or {}) do items[#items + 1] = it end
    items[#items + 1] = { text = "Copy name", func = function() if GuildOS.ShowExportPopup then GuildOS:ShowExportPopup("Name", name, 60) end end }
    showMenu(anchor, items)
end

----------------------------------------------------------------------
-- Building blocks
----------------------------------------------------------------------
local function chipBar(h, par, items, onPick)
    local bar = { btns = {}, key = items[1][1] }
    local prev
    for _, it in ipairs(items) do
        local b = h.btn(par, 90, 28, "ld_btn_dark", it[2], 14)
        b:Fit(60)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", par, "TOPLEFT", 0, 0) end
        b:SetScript("OnClick", function() bar:Set(it[1]); onPick(it[1]) end)
        bar.btns[it[1]] = b
        prev = b
    end
    function bar:Set(key)
        self.key = key
        for k, b in pairs(self.btns) do b:SetFace(k == key and "ld_btn_gold" or "ld_btn_dark") end
    end
    bar:Set(bar.key)
    return bar
end
X.ChipBar = chipBar

-- A list with a header (optionally sortable) and pooled rows of text. cols = { { label, x, width, justify, sortKey } }
local function mkList(h, par, name, cols, rowH, onSort)
    local Lst = { rows = {}, rowH = rowH, cols = cols, sortKey = nil, sortDir = 1, heads = {} }
    Lst.head = CreateFrame("Frame", nil, par); Lst.head:SetHeight(28)
    local hbg = Lst.head:CreateTexture(nil, "BACKGROUND"); hbg:SetColorTexture(0.02, 0.05, 0.09, 0.9); hbg:SetAllPoints()
    for i, c in ipairs(cols) do
        local b = CreateFrame("Button", nil, Lst.head)
        b:SetPoint("LEFT", c[2], 0); b:SetSize(c[3], 28)
        b.t = h.T(b, 15, h.K.IVORY, nil, c[4]); b.t:SetAllPoints(); b.t:SetText(c[1])
        if c[5] and onSort then
            b:SetScript("OnClick", function()
                if Lst.sortKey == c[5] then Lst.sortDir = -Lst.sortDir else Lst.sortKey, Lst.sortDir = c[5], 1 end
                Lst:PaintHeads(); onSort(Lst.sortKey, Lst.sortDir)
            end)
            b:SetScript("OnEnter", function() b.t:SetTextColor(h.K.GOLD[1], h.K.GOLD[2], h.K.GOLD[3]) end)
            b:SetScript("OnLeave", function() b.t:SetTextColor(h.K.IVORY[1], h.K.IVORY[2], h.K.IVORY[3]) end)
        end
        Lst.heads[i] = b
    end
    function Lst:PaintHeads()
        for i, c in ipairs(self.cols) do
            local arrow = (c[5] and self.sortKey == c[5]) and ((self.sortDir > 0) and "  ^" or "  v") or ""
            self.heads[i].t:SetText(c[1] .. arrow)
        end
    end
    Lst.scroll, Lst.content = UI:CreateScrollFrame(par, name)
    UI:BindScrollChildWidth(Lst.scroll, Lst.content)
    Lst.scroll:SetPoint("TOPLEFT", Lst.head, "BOTTOMLEFT", 0, -2)
    function Lst:Row(i)
        local r = self.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, self.content)
        r:SetHeight(self.rowH)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowH); r:SetPoint("TOPRIGHT", 0, -(i - 1) * self.rowH)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
        r.sel = r:CreateTexture(nil, "BORDER"); r.sel:SetAllPoints(); r.sel:SetColorTexture(0.98, 0.80, 0.42, 0.20); r.sel:Hide()
        local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.07)
        r.f = {}
        for ci, c in ipairs(self.cols) do
            r.f[ci] = h.T(r, 16, h.K.IVORY, nil, c[4]); r.f[ci]:SetPoint("LEFT", c[2], 0); r.f[ci]:SetWidth(c[3])
        end
        self.rows[i] = r
        return r
    end
    function Lst:Finish(n)
        for i = n + 1, #self.rows do self.rows[i]:Hide() end
        self.content:SetHeight(math.max(1, n * self.rowH))
    end
    return Lst
end
X.MkList = mkList

local function empty(h, par, text)
    local fs = h.T(par, 20, h.K.SOFT, nil, "CENTER")
    fs:SetPoint("CENTER", 0, 0); fs:SetText(text)
    return fs
end

local function heading(h, par, text, sub)
    local t = h.T(par, 28, h.K.HEAD, "serifBold"); t:SetPoint("TOPLEFT", 22, -18); t:SetText(text)
    local s
    if sub then
        s = h.T(par, 15, h.K.SOFT); s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4); s:SetText(sub)
    end
    return t, s
end

local function ago(t)
    if not t or t <= 0 then return "-" end
    return GuildOS.TimeAgo and GuildOS:TimeAgo(t) or date("%b %d", t)
end

----------------------------------------------------------------------
-- Pipeline (6)
----------------------------------------------------------------------
local function buildPipeline(h, root)
    local rp = RP()
    local P = { cols = {}, cards = {} }
    local pg = h.Art.Ornate(root, 22); pg:SetAllPoints()
    heading(h, pg, "Pipeline", "From first contact to member. Drag a card between Prospect, Applied and Contacted. Trial stages follow the trial.")
    P.add = h.btn(pg, 150, 32, "ld_btn_dark", "+ Add prospect", 15); P.add:SetPoint("TOPRIGHT", -24, -18)
    P.scan = h.btn(pg, 190, 32, "ld_btn_dark", "Import Scanner picks", 15); P.scan:SetPoint("RIGHT", P.add, "LEFT", -8, 0)
    h.tip(P.scan, "Adds the players you ticked in the Scanner as prospects.")
    P.add:SetScript("OnClick", function()
        prompt("Add prospect", "A character name.", "", function(text)
            text = text and strtrim(text) or ""
            if text ~= "" then rp:AddProspect(text, { src = "manual" }) end
        end, 24)
    end)
    P.scan:SetScript("OnClick", function()
        local sc = GuildOS.RecruitScanner
        if not (sc and sc._selected and sc.GetResults) then GuildOS:Print("Open the Scanner and tick some players first."); return end
        local byAddr = {}
        for _, c in ipairs(sc:GetResults()) do byAddr[sc:Addr(c)] = c end
        local n = 0
        for key in pairs(sc._selected) do
            local c = byAddr[key]
            rp:AddProspect(shortOf(c and c.name or key), { class = c and c.class, level = c and c.level, src = "scanner" })
            n = n + 1
        end
        GuildOS:Print(n > 0 and (n .. " player(s) added to your Pipeline.") or "Nobody is ticked in the Scanner.")
    end)

    local area = CreateFrame("Frame", nil, pg)
    area:SetPoint("TOPLEFT", 20, -84); area:SetPoint("BOTTOMRIGHT", -20, 20)
    P.area = area
    for i, stage in ipairs(rp.STAGES) do
        local col = CreateFrame("Frame", nil, area)
        local bg = col:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.05, 0.09, 0.55); bg:SetAllPoints()
        local hl = col:CreateTexture(nil, "BORDER"); hl:SetColorTexture(0.98, 0.80, 0.42, 0.10); hl:SetAllPoints(); hl:Hide()
        col.hl = hl
        col.title = h.T(col, 17, rp.MANUAL[stage] and h.K.GOLD or h.K.IVORY, "serifBold", "CENTER")
        col.title:SetPoint("TOPLEFT", 4, -8); col.title:SetPoint("TOPRIGHT", -4, -8)
        col.scroll, col.content = UI:CreateScrollFrame(col, "OutlawOSPipeline" .. stage)
        UI:BindScrollChildWidth(col.scroll, col.content)
        col.scroll:SetPoint("TOPLEFT", 4, -34); col.scroll:SetPoint("BOTTOMRIGHT", -4, 4)
        col.stage, col.cards = stage, {}
        P.cols[i] = col
    end
    local function layout()
        local W, Hh = area:GetWidth(), area:GetHeight()
        if not W or W < 100 then return end
        local n, gap = #P.cols, 8
        local cw = math.floor((W - gap * (n - 1)) / n)
        for i, col in ipairs(P.cols) do
            col:ClearAllPoints(); col:SetPoint("TOPLEFT", (i - 1) * (cw + gap), 0); col:SetSize(cw, Hh)
        end
    end
    area:SetScript("OnSizeChanged", layout)

    -- the card being dragged
    local ghost
    local function startDrag(card)
        if not card.row or not card.row.manual then
            GuildOS:Print("Trial stages follow the trial: approve or decline it in People.")
            return
        end
        ghost = ghost or CreateFrame("Frame", nil, UIParent)
        ghost:SetFrameStrata("TOOLTIP"); ghost:SetSize(180, 36)
        if not ghost.bg then
            ghost.bg = ghost:CreateTexture(nil, "BACKGROUND"); ghost.bg:SetAllPoints(); ghost.bg:SetColorTexture(0.10, 0.08, 0.04, 0.95)
            ghost.t = h.T(ghost, 16, h.K.GOLD, nil, "CENTER"); ghost.t:SetAllPoints()
        end
        ghost.t:SetText(card.row.name); ghost.name = card.row.name
        ghost:SetScript("OnUpdate", function(self)
            local x, y = GetCursorPosition()
            local sc = UIParent:GetEffectiveScale()
            self:ClearAllPoints(); self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / sc, y / sc)
            for _, col in ipairs(P.cols) do col.hl:SetShown(rp.MANUAL[col.stage] and col:IsMouseOver()) end
        end)
        ghost:Show()
        card.dragging = true
    end
    local function stopDrag(card)
        if not ghost or not card.dragging then return end
        card.dragging = false
        ghost:SetScript("OnUpdate", nil); ghost:Hide()
        for _, col in ipairs(P.cols) do
            col.hl:Hide()
            if col:IsMouseOver() then
                if rp.MANUAL[col.stage] then
                    if card.row and card.row.request and col.stage == "prospect" then
                        GuildOS:Print(card.row.name .. " asked to join, so they stay Applied.")
                    else
                        rp:SetStage(card.row.name, col.stage)
                    end
                else
                    GuildOS:Print("Only a trial moves someone to " .. rp.STAGE_LABEL[col.stage] .. ".")
                end
                return
            end
        end
    end

    local CARD_H = 56
    local function getCard(col, i)
        local c = col.cards[i]
        if c then return c end
        c = CreateFrame("Button", nil, col.content)
        c:SetHeight(CARD_H)
        c:SetPoint("TOPLEFT", 0, -(i - 1) * (CARD_H + 4)); c:SetPoint("TOPRIGHT", 0, -(i - 1) * (CARD_H + 4))
        c:RegisterForClicks("LeftButtonUp", "RightButtonUp"); c:RegisterForDrag("LeftButton")
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.10, 0.08, 0.05, 0.85)
        local hl = c:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
        c.icon = h.classIcon(c, 28); c.icon:SetPoint("LEFT", 6, 0)
        c.name = h.T(c, 16, h.K.IVORY, nil, "LEFT"); c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 6, 0); c.name:SetPoint("RIGHT", -4, 0)
        c.sub = h.T(c, 13, h.K.SOFT, nil, "LEFT"); c.sub:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 6, 0); c.sub:SetPoint("RIGHT", -4, 0)
        c:SetScript("OnDragStart", startDrag)
        c:SetScript("OnDragStop", stopDrag)
        c:SetScript("OnClick", function(self, btn)
            if btn == "RightButton" and self.row then
                local row = self.row
                local menu = {}
                if row.manual then
                    for _, st in ipairs(rp.STAGES) do
                        if rp.MANUAL[st] and st ~= row.stage then
                            menu[#menu + 1] = { text = rp.STAGE_LABEL[st], func = function() rp:SetStage(row.name, st) end }
                        end
                    end
                end
                local extra = {}
                if #menu > 0 then extra[#extra + 1] = { text = "Move to", menu = menu } end
                if row.manual and not row.request then
                    extra[#extra + 1] = { text = "Edit note", func = function()
                        prompt("Prospect note", "A short note on " .. row.name .. ".", row.note or "", function(t) rp:SetProspectNote(row.name, t or "") end, 120)
                    end }
                end
                X.NameMenu(self, row.name, { class = row.class, trialKey = row.trial, onChange = function() P.Refresh() end, extra = extra })
            end
        end)
        c:SetScript("OnEnter", function(self)
            local row = self.row
            if not row then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(row.name, 1, 1, 1)
            if row.note then GameTooltip:AddLine(row.note, 0.85, 0.85, 0.85, true) end
            if row.sponsor then GameTooltip:AddLine("Sponsor: " .. tostring(row.sponsor), 0.7, 0.7, 0.7) end
            if row.src then GameTooltip:AddLine("Source: " .. row.src, 0.7, 0.7, 0.7) end
            if row.manual then GameTooltip:AddLine("Drag to move. Right-click for more.", 0.6, 0.8, 0.6) end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        col.cards[i] = c
        return c
    end

    function P.Refresh()
        if not root:IsVisible() then return end
        layout()
        local rows = rp:PipelineRows()
        local grouped = {}
        for _, st in ipairs(rp.STAGES) do grouped[st] = {} end
        for _, r in ipairs(rows) do
            local g = grouped[r.stage] or grouped.prospect
            g[#g + 1] = r
        end
        for _, col in ipairs(P.cols) do
            local list = grouped[col.stage]
            col.title:SetText(rp.STAGE_LABEL[col.stage] .. " (" .. #list .. ")")
            for i, r in ipairs(list) do
                local c = getCard(col, i)
                c.row = r; c:Show()
                c.icon:Set(r.class)
                c.name:SetText(r.name)
                local cr, cg, cb = GuildOS:GetClassColor(r.class)
                c.name:SetTextColor(cr, cg, cb)
                local bits = {}
                if r.level then bits[#bits + 1] = "Lvl " .. r.level end
                if r.ends and col.stage == "trial" then
                    bits[#bits + 1] = math.max(0, math.floor((r.ends - GetServerTime()) / DAY)) .. "d left"
                elseif r.at then bits[#bits + 1] = ago(r.at) end
                if r.note and #bits < 2 then bits[#bits + 1] = r.note end
                c.sub:SetText(table.concat(bits, "  "))
            end
            for i = #list + 1, #col.cards do col.cards[i]:Hide() end
            col.content:SetHeight(math.max(1, #list * (CARD_H + 4)))
        end
    end
    root:SetScript("OnShow", P.Refresh)
    rp.OnChanged = function() if root:IsVisible() then P.Refresh() end end
    return P.Refresh
end

----------------------------------------------------------------------
-- Activity log (7)
----------------------------------------------------------------------
local ACTIVITY_GROUPS = {
    { "all", "All" }, { "requests", "Requests" }, { "decisions", "Decisions" }, { "trials", "Trials" },
    { "claims", "Claims" }, { "notes", "Notes" },
}
local GROUP_OF = {
    request = "requests", invited = "requests", declined = "requests",
    approved = "decisions", denied = "decisions", closed = "decisions",
    extended = "trials", sponsor = "trials",
    claimed = "claims", contacted = "claims", prospect = "claims", note = "notes", alumni = "notes",
}

local function buildActivity(h, root)
    local rp = RP()
    local pg = h.Art.Ornate(root, 22); pg:SetAllPoints()
    heading(h, pg, "Activity", "What happened in Recruitment on this computer: requests, decisions, claims and notes.")
    local filterHost = CreateFrame("Frame", nil, pg); filterHost:SetSize(700, 28); filterHost:SetPoint("TOPLEFT", 22, -78)
    local state = { group = "all" }
    local cols = { { "When", 6, 130, "LEFT" }, { "Who", 140, 130, "LEFT" }, { "Action", 274, 120, "LEFT" }, { "Recruit", 398, 190, "LEFT" }, { "Detail", 592, 500, "LEFT" } }
    local list = mkList(h, pg, "OutlawOSRecruitActivityScroll", cols, 30)
    list.head:SetPoint("TOPLEFT", 22, -116); list.head:SetPoint("TOPRIGHT", -22, -116)
    list.scroll:SetPoint("BOTTOMRIGHT", pg, "BOTTOMRIGHT", -38, 20)
    local none = empty(h, pg, "Nothing logged yet. Decisions you make from now on show up here.")
    local function refresh()
        if not root:IsVisible() then return end
        local log = rp:DB().log
        local rows = {}
        for i = #log, 1, -1 do
            local e = log[i]
            if state.group == "all" or GROUP_OF[e.kind] == state.group then rows[#rows + 1] = e end
        end
        none:SetShown(#rows == 0)
        for i, e in ipairs(rows) do
            local r = list:Row(i); r:Show()
            r.f[1]:SetText(date("%b %d  %H:%M", e.t or 0))
            r.f[2]:SetText(e.who or "")
            r.f[3]:SetText(rp.KINDS[e.kind] or e.kind)
            r.f[4]:SetText(e.name or "")
            r.f[5]:SetText(e.text or "")
            local col = (e.kind == "approved" or e.kind == "invited") and h.K.GREEN or ((e.kind == "declined" or e.kind == "denied" or e.kind == "closed") and h.K.RED or h.K.IVORY)
            r.f[3]:SetTextColor(col[1], col[2], col[3])
            r:SetScript("OnClick", function(self, btn) if btn == "RightButton" and e.name then X.NameMenu(self, e.name, {}) end end)
        end
        list:Finish(#rows)
    end
    chipBar(h, filterHost, ACTIVITY_GROUPS, function(g) state.group = g; refresh() end)
    root:SetScript("OnShow", refresh)
    local prev = rp.OnChanged
    rp.OnChanged = function() if prev then prev() end; if root:IsVisible() then refresh() end end
    return refresh
end

----------------------------------------------------------------------
-- Analytics (8)
----------------------------------------------------------------------
local function buildAnalytics(h, root)
    local rp = RP()
    local pg = h.Art.Ornate(root, 22); pg:SetAllPoints()
    heading(h, pg, "Analytics", "How recruitment is going: the last eight weeks and who is bringing people in.")
    local tiles = {}
    local TILE = { { "conv", "Trial to member" }, { "len", "Average trial" }, { "wait", "Answer time" }, { "open", "Open requests" }, { "run", "Trials running" } }
    for i, t in ipairs(TILE) do
        local f = CreateFrame("Frame", nil, pg)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.05, 0.09, 0.6); bg:SetAllPoints()
        f.v = h.T(f, 30, h.K.GOLD, "serifBold", "CENTER"); f.v:SetPoint("TOP", 0, -10); f.v:SetWidth(200)
        f.l = h.T(f, 14, h.K.SOFT, nil, "CENTER"); f.l:SetPoint("BOTTOM", 0, 10); f.l:SetWidth(200); f.l:SetText(t[2])
        tiles[t[1]] = f
        f.order = i
    end
    local chart = CreateFrame("Frame", nil, pg)
    local cbg = chart:CreateTexture(nil, "BACKGROUND"); cbg:SetColorTexture(0.02, 0.05, 0.09, 0.45); cbg:SetAllPoints()
    local ctitle = h.T(chart, 17, h.K.HEAD, "serifBold"); ctitle:SetPoint("TOPLEFT", 14, -10); ctitle:SetText("Per week")
    local legend = h.T(chart, 14, h.K.SOFT, nil, "RIGHT"); legend:SetPoint("TOPRIGHT", -14, -12)
    legend:SetText("|cffd9b45bStarted|r   |cff5fd35fApproved|r   |cffff6b4aDeclined|r   |cff6aa9ffRequests|r")
    local bars, labels = {}, {}
    local SER = { { "started", { 0.85, 0.71, 0.36 } }, { "approved", { 0.37, 0.83, 0.37 } }, { "declined", { 1, 0.42, 0.29 } }, { "requests", { 0.42, 0.66, 1 } } }
    for w = 1, 8 do
        bars[w] = {}
        for s = 1, 4 do
            local t = chart:CreateTexture(nil, "ARTWORK"); t:SetColorTexture(SER[s][2][1], SER[s][2][2], SER[s][2][3], 0.95)
            local num = h.T(chart, 12, h.K.IVORY, nil, "CENTER")
            bars[w][s] = { tex = t, num = num }
        end
        labels[w] = h.T(chart, 13, h.K.SOFT, nil, "CENTER")
    end
    local spList = mkList(h, pg, "OutlawOSRecruitSponsorScroll", { { "Top sponsors", 6, 190, "LEFT" }, { "Decided", 200, 70, "LEFT" }, { "Approved", 274, 80, "LEFT" }, { "Rate", 358, 60, "LEFT" } }, 28)
    local srList = mkList(h, pg, "OutlawOSRecruitSourceScroll", { { "Requests came from", 6, 190, "LEFT" }, { "Total", 200, 70, "LEFT" }, { "Invited", 274, 80, "LEFT" }, { "Rate", 358, 60, "LEFT" } }, 28)
    local function layout()
        local W, Hh = pg:GetWidth(), pg:GetHeight()
        if not W or W < 200 then return end
        local x0, gap = 22, 10
        local tw = math.floor((W - 2 * x0 - gap * 4) / 5)
        for _, t in ipairs(TILE) do
            local f = tiles[t[1]]
            f:ClearAllPoints(); f:SetPoint("TOPLEFT", x0 + (f.order - 1) * (tw + gap), -86); f:SetSize(tw, 78)
            f.v:SetWidth(tw - 8); f.l:SetWidth(tw - 8)
        end
        local ch = math.floor((Hh - 190) * 0.55)
        chart:ClearAllPoints(); chart:SetPoint("TOPLEFT", x0, -176); chart:SetPoint("TOPRIGHT", -x0, -176); chart:SetHeight(ch)
        local half = math.floor((W - 2 * x0 - gap) / 2)
        for _, l in ipairs({ spList, srList }) do l.head:ClearAllPoints() end
        spList.head:SetPoint("TOPLEFT", pg, "TOPLEFT", x0, -(176 + ch + 10)); spList.head:SetWidth(half)
        srList.head:SetPoint("TOPLEFT", pg, "TOPLEFT", x0 + half + gap, -(176 + ch + 10)); srList.head:SetWidth(half)
        spList.scroll:ClearAllPoints(); spList.scroll:SetPoint("TOPLEFT", spList.head, "BOTTOMLEFT", 0, -2); spList.scroll:SetPoint("BOTTOMRIGHT", pg, "BOTTOMLEFT", x0 + half, 16)
        srList.scroll:ClearAllPoints(); srList.scroll:SetPoint("TOPLEFT", srList.head, "BOTTOMLEFT", 0, -2); srList.scroll:SetPoint("BOTTOMRIGHT", pg, "BOTTOMRIGHT", -x0 - 14, 16)
    end
    local function refresh()
        if not root:IsVisible() then return end
        layout()
        local a = rp:Analytics()
        local c = rp:Counts()
        tiles.conv.v:SetText(a.conversion and (math.floor(a.conversion * 100 + 0.5) .. "%") or "-")
        tiles.len.v:SetText(a.avgLen and (string.format("%.0f", a.avgLen) .. " days") or "-")
        tiles.wait.v:SetText(a.avgWaitHours and (a.avgWaitHours < 48 and string.format("%.0fh", a.avgWaitHours) or string.format("%.1fd", a.avgWaitHours / 24)) or "-")
        tiles.open.v:SetText(tostring(c.requests))
        local running = 0
        local tt = GuildOS.TrialTracker
        if tt and GuildOS.db and GuildOS.db.trials then
            for _, t in pairs(GuildOS.db.trials) do if type(t) == "table" and tt:IsUnresolved(t) and not tt:HasLeft(t) then running = running + 1 end end
        end
        tiles.run.v:SetText(tostring(running))
        -- bars, oldest week first
        local cw, chh = chart:GetWidth(), chart:GetHeight()
        local top = 40
        local plotH = math.max(20, chh - top - 28)
        local mx = 1
        for _, wk in ipairs(a.weeks) do for _, s in ipairs(SER) do mx = math.max(mx, wk[s[1]]) end end
        local groupW = (cw - 28) / 8
        local barW = math.max(6, math.floor(groupW / 5.5))
        for w = 1, 8 do
            local wk = a.weeks[9 - w]
            local gx = 14 + (w - 1) * groupW + (groupW - barW * 4 - 6) / 2
            for s = 1, 4 do
                local v = wk[SER[s][1]]
                local b = bars[w][s]
                local hh = math.max(1, math.floor(plotH * v / mx))
                b.tex:ClearAllPoints(); b.tex:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", gx + (s - 1) * (barW + 2), 24)
                b.tex:SetSize(barW, v > 0 and hh or 1)
                b.num:ClearAllPoints(); b.num:SetPoint("BOTTOM", b.tex, "TOP", 0, 1); b.num:SetWidth(barW + 6)
                b.num:SetText(v > 0 and tostring(v) or "")
            end
            labels[w]:ClearAllPoints(); labels[w]:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 14 + (w - 1) * groupW, 6); labels[w]:SetWidth(groupW)
            labels[w]:SetText(w == 8 and "this week" or ((8 - w) .. "w ago"))
        end
        for i, s in ipairs(a.sponsors) do
            if i > 12 then break end
            local r = spList:Row(i); r:Show()
            r.f[1]:SetText(s.name); r.f[2]:SetText(tostring(s.trials)); r.f[3]:SetText(tostring(s.approved))
            r.f[4]:SetText(s.trials > 0 and (math.floor(s.approved * 100 / s.trials + 0.5) .. "%") or "-")
        end
        spList:Finish(math.min(12, #a.sponsors))
        for i, s in ipairs(a.sources) do
            local r = srList:Row(i); r:Show()
            r.f[1]:SetText(s.name); r.f[2]:SetText(tostring(s.total)); r.f[3]:SetText(tostring(s.invited))
            r.f[4]:SetText(s.total > 0 and (math.floor(s.invited * 100 / s.total + 0.5) .. "%") or "-")
        end
        srList:Finish(#a.sources)
    end
    pg:SetScript("OnSizeChanged", function() if root:IsVisible() then refresh() end end)
    root:SetScript("OnShow", refresh)
    return refresh
end

----------------------------------------------------------------------
-- Templates (9)
----------------------------------------------------------------------
local function buildTemplates(h, root)
    local rp = RP()
    local pg = h.Art.Ornate(root, 22); pg:SetAllPoints()
    heading(h, pg, "Templates", "Saved messages with the name and class filled in. Whispers stop at 255 characters.")
    local S = { sel = 1 }
    local listHost = CreateFrame("Frame", nil, pg)
    listHost:SetPoint("TOPLEFT", 22, -84); listHost:SetPoint("BOTTOMLEFT", 22, 70); listHost:SetWidth(300)
    local lbg = listHost:CreateTexture(nil, "BACKGROUND"); lbg:SetColorTexture(0.02, 0.05, 0.09, 0.55); lbg:SetAllPoints()
    local scroll, content = UI:CreateScrollFrame(listHost, "OutlawOSRecruitTemplateScroll")
    UI:BindScrollChildWidth(scroll, content)
    scroll:SetPoint("TOPLEFT", 4, -4); scroll:SetPoint("BOTTOMRIGHT", -22, 4)
    local items = {}
    local newBtn = h.btn(pg, 140, 34, "ld_btn_dark", "New template", 15); newBtn:SetPoint("BOTTOMLEFT", 22, 22)
    local resetBtn = h.btn(pg, 150, 34, "ld_btn_dark", "Restore defaults", 15); resetBtn:SetPoint("LEFT", newBtn, "RIGHT", 8, 0)

    local ed = CreateFrame("Frame", nil, pg)
    ed:SetPoint("TOPLEFT", listHost, "TOPRIGHT", 18, 0); ed:SetPoint("BOTTOMRIGHT", -22, 22)
    local nameLbl = h.T(ed, 15, h.K.SOFT); nameLbl:SetPoint("TOPLEFT", 0, 0); nameLbl:SetText("Name")
    local nameIn = h.input(ed, 340, 34, false, 30); nameIn:SetPoint("TOPLEFT", nameLbl, "BOTTOMLEFT", 0, -4)
    local textLbl = h.T(ed, 15, h.K.SOFT); textLbl:SetPoint("TOPLEFT", nameIn, "BOTTOMLEFT", 0, -12); textLbl:SetText("Message")
    local box = CreateFrame("Frame", nil, ed)
    box:SetPoint("TOPLEFT", textLbl, "BOTTOMLEFT", 0, -4); box:SetPoint("RIGHT", ed, "RIGHT", 0, 0); box:SetHeight(120)
    local bbg = box:CreateTexture(nil, "BACKGROUND"); bbg:SetColorTexture(0.01, 0.03, 0.06, 0.9); bbg:SetAllPoints()
    local textIn = CreateFrame("EditBox", nil, box)
    textIn:SetMultiLine(true); textIn:SetAutoFocus(false); textIn:SetMaxLetters(254)
    textIn:SetPoint("TOPLEFT", 10, -8); textIn:SetPoint("BOTTOMRIGHT", -10, 8)
    h.Art.RefFont(textIn, 16); textIn:SetTextColor(h.K.IVORY[1], h.K.IVORY[2], h.K.IVORY[3])
    textIn:SetScript("OnEscapePressed", textIn.ClearFocus)
    box:EnableMouse(true); box:SetScript("OnMouseDown", function() textIn:SetFocus() end)
    local count = h.T(ed, 14, h.K.SOFT, nil, "RIGHT"); count:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -4)
    local tokenHost = CreateFrame("Frame", nil, ed); tokenHost:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -6); tokenHost:SetSize(520, 28)
    local prev
    for _, tk in ipairs({ "{name}", "{class}", "{me}", "{guild}", "{discord}" }) do
        local b = h.btn(tokenHost, 90, 28, "ld_btn_dark", tk, 13); b:Fit(60)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 0, 0) end
        b:SetScript("OnClick", function() textIn:Insert(tk); textIn:SetFocus() end)
        prev = b
    end
    local pvLbl = h.T(ed, 15, h.K.SOFT); pvLbl:SetPoint("TOPLEFT", tokenHost, "BOTTOMLEFT", 0, -14); pvLbl:SetText("Preview")
    local pv = h.parchment(ed)
    pv:SetPoint("TOPLEFT", pvLbl, "BOTTOMLEFT", 0, -4); pv:SetPoint("RIGHT", ed, "RIGHT", 0, 0); pv:SetHeight(86)
    local pvText = h.T(pv, 17, h.K.INK); pvText:SetPoint("TOPLEFT", 12, -8); pvText:SetPoint("BOTTOMRIGHT", -12, 8)
    pvText:SetWordWrap(true); pvText:SetJustifyV("TOP"); pvText:SetShadowOffset(0, 0)
    local saveBtn = h.btn(ed, 110, 36, "ld_btn_gold", "Save", 16); saveBtn:SetPoint("BOTTOMLEFT", 0, 0)
    local delBtn = h.btn(ed, 110, 36, "ld_btn_dark", "Delete", 16); delBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
    local toIn = h.input(ed, 200, 36, false, 24); toIn:SetPoint("BOTTOMRIGHT", 0, 0)
    local whisperBtn = h.btn(ed, 150, 36, "ld_btn_dark", "Whisper to:", 16); whisperBtn:SetPoint("RIGHT", toIn, "LEFT", -8, 0)
    h.tip(whisperBtn, "Opens a whisper to that name with this message filled in. You press Enter.")

    local function current() return rp:Templates()[S.sel] end
    local function paintPreview()
        local t = textIn:GetText() or ""
        count:SetText(#t .. " / 254")
        pvText:SetText(rp:Fill(t, "Sample", "ROGUE"))
    end
    local function paintEditor()
        local t = current()
        nameIn.edit:SetText(t and t.name or ""); textIn:SetText(t and t.text or "")
        paintPreview()
    end
    local function paintList()
        local tpl = rp:Templates()
        for i, t in ipairs(tpl) do
            local b = items[i]
            if not b then
                b = CreateFrame("Button", nil, content); b:SetHeight(34)
                b:SetPoint("TOPLEFT", 0, -(i - 1) * 36); b:SetPoint("TOPRIGHT", 0, -(i - 1) * 36)
                b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.07)
                b.t = h.T(b, 16, h.K.IVORY, nil, "LEFT"); b.t:SetPoint("LEFT", 10, 0); b.t:SetPoint("RIGHT", -6, 0)
                b:SetScript("OnClick", function() S.sel = i; paintEditor(); S.Paint() end)
                items[i] = b
            end
            b:Show(); b.t:SetText(t.name)
            b.bg:SetColorTexture(S.sel == i and 0.98 or 0.1, S.sel == i and 0.80 or 0.08, S.sel == i and 0.42 or 0.05, S.sel == i and 0.22 or 0.6)
        end
        for i = #tpl + 1, #items do items[i]:Hide() end
        content:SetHeight(math.max(1, #tpl * 36))
    end
    function S.Paint() paintList() end
    textIn:SetScript("OnTextChanged", paintPreview)
    newBtn:SetScript("OnClick", function()
        local tpl = rp:Templates()
        tpl[#tpl + 1] = { name = "New template", text = "Hi {name}! " }
        S.sel = #tpl; paintList(); paintEditor(); nameIn.edit:SetFocus(); nameIn.edit:HighlightText()
    end)
    saveBtn:SetScript("OnClick", function()
        local t = current(); if not t then return end
        t.name = strtrim(nameIn.edit:GetText() or ""); if t.name == "" then t.name = "Template" end
        t.text = textIn:GetText() or ""
        paintList(); GuildOS:Print("Template saved.")
    end)
    delBtn:SetScript("OnClick", function()
        local tpl = rp:Templates()
        if #tpl <= 1 or not tpl[S.sel] then return end
        table.remove(tpl, S.sel); S.sel = math.max(1, S.sel - 1); paintList(); paintEditor()
    end)
    resetBtn:SetScript("OnClick", function() rp:ResetTemplates(); S.sel = 1; paintList(); paintEditor() end)
    whisperBtn:SetScript("OnClick", function()
        local who = strtrim(toIn.edit:GetText() or "")
        if who == "" then GuildOS:Print("Type who to whisper first."); return end
        rp:Whisper(who, textIn:GetText() or "", nil)
    end)
    root:SetScript("OnShow", function() paintList(); paintEditor() end)
    return function() paintList(); paintEditor() end
end

----------------------------------------------------------------------
-- Alumni (10)
----------------------------------------------------------------------
local function buildAlumni(h, root)
    local rp = RP()
    local pg = h.Art.Ornate(root, 22); pg:SetAllPoints()
    heading(h, pg, "Alumni", "People who were declined or left. Approving one of them shows a warning first.")
    local checkIn = h.input(pg, 260, 34, false, 24); checkIn:SetPoint("TOPLEFT", 22, -84)
    local checkBtn = h.btn(pg, 100, 34, "ld_btn_dark", "Check", 15); checkBtn:SetPoint("LEFT", checkIn, "RIGHT", 8, 0)
    local addBtn = h.btn(pg, 150, 34, "ld_btn_dark", "+ Add name", 15); addBtn:SetPoint("LEFT", checkBtn, "RIGHT", 8, 0)
    local result = h.T(pg, 16, h.K.GOLD); result:SetPoint("LEFT", addBtn, "RIGHT", 16, 0); result:SetPoint("RIGHT", pg, "RIGHT", -22, 0)
    local cols = { { "Name", 6, 200, "LEFT" }, { "Why", 210, 120, "LEFT" }, { "Reason", 334, 420, "LEFT" }, { "Date", 758, 110, "LEFT" }, { "By", 872, 120, "LEFT" } }
    local list = mkList(h, pg, "OutlawOSRecruitAlumniScroll", cols, 32)
    list.head:SetPoint("TOPLEFT", 22, -130); list.head:SetPoint("TOPRIGHT", -22, -130)
    list.scroll:SetPoint("BOTTOMRIGHT", pg, "BOTTOMRIGHT", -38, 20)
    local none = empty(h, pg, "Nobody yet. Declines and trial denials land here.")
    local WHY = { declined = "Declined", left = "Left", removed = "Removed" }
    local function refresh()
        if not root:IsVisible() then return end
        local rows = rp:AlumniList()
        none:SetShown(#rows == 0)
        for i, a in ipairs(rows) do
            local r = list:Row(i); r:Show()
            r.f[1]:SetText(a.name); r.f[2]:SetText(WHY[a.kind] or a.kind); r.f[3]:SetText(a.reason or "")
            r.f[4]:SetText(date("%b %d, %Y", a.t or 0)); r.f[5]:SetText(a.by or "")
            local col = a.kind == "left" and h.K.SOFT or h.K.RED
            r.f[2]:SetTextColor(col[1], col[2], col[3])
            r:SetScript("OnClick", function(self, btn) if btn == "RightButton" then X.NameMenu(self, a.name, {}) end end)
        end
        list:Finish(#rows)
    end
    checkBtn:SetScript("OnClick", function()
        local nm = strtrim(checkIn.edit:GetText() or "")
        if nm == "" then result:SetText(""); return end
        local hist = rp:HistoryOf(nm)
        result:SetText(#hist > 0 and (nm .. ": " .. table.concat(hist, "; ")) or (nm .. ": no history"))
    end)
    checkIn.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus(); checkBtn:GetScript("OnClick")() end)
    addBtn:SetScript("OnClick", function()
        local nm = strtrim(checkIn.edit:GetText() or "")
        if nm == "" then GuildOS:Print("Type a name in the box first."); return end
        prompt("Why?", "A short reason for " .. nm .. ".", "", function(text)
            rp:AddAlumni(nm, "declined", (text and text ~= "") and text or "manual")
            checkIn.edit:SetText("")
        end, 80)
    end)
    root:SetScript("OnShow", refresh)
    local prev = rp.OnChanged
    rp.OnChanged = function() if prev then prev() end; if root:IsVisible() then refresh() end end
    return refresh
end

X.BUILDERS = { pipeline = buildPipeline, activity = buildActivity, analytics = buildAnalytics, templates = buildTemplates, alumni = buildAlumni }

----------------------------------------------------------------------
-- The trial decision window (17)
----------------------------------------------------------------------
local decide
function X.Decision(h, e, cb)
    if not e then return end
    local rp = RP()
    if not decide then
        local f = CreateFrame("Frame", "OutlawOSTrialDecision", UIParent)
        f:SetSize(560, 560); f:SetPoint("CENTER", 260, 20); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true); f:SetToplevel(true)
        f:SetMovable(true); f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.98); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
        local fr = h.Art.Ornate(f, 24); fr:SetAllPoints(); fr:SetFrameLevel(f:GetFrameLevel())
        f.icon = h.classIcon(f, 44); f.icon:SetPoint("TOPLEFT", 26, -24)
        f.name = h.T(f, 26, h.K.HEAD, "serifBold"); f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 12, 0)
        f.sub = h.T(f, 15, h.K.SOFT); f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -2)
        local close = h.btn(f, 34, 30, "ld_btn_dark", "\195\151", 18); close:SetPoint("TOPRIGHT", -18, -14)
        close:SetScript("OnClick", function() f:Hide() end)
        f.facts = h.T(f, 16, h.K.IVORY); f.facts:SetPoint("TOPLEFT", 28, -86); f.facts:SetPoint("RIGHT", -28, 0)
        f.facts:SetWordWrap(true); f.facts:SetJustifyV("TOP"); f.facts:SetHeight(86)
        f.checks = h.T(f, 16, h.K.IVORY); f.checks:SetPoint("TOPLEFT", f.facts, "BOTTOMLEFT", 0, -10); f.checks:SetPoint("RIGHT", -28, 0)
        f.checks:SetWordWrap(true); f.checks:SetJustifyV("TOP"); f.checks:SetHeight(48)
        local nl = h.T(f, 15, h.K.GOLD); nl:SetPoint("TOPLEFT", f.checks, "BOTTOMLEFT", 0, -8); nl:SetText("Officer notes")
        f.noteBox = CreateFrame("Frame", nil, f); f.noteBox:SetPoint("TOPLEFT", nl, "BOTTOMLEFT", 0, -4); f.noteBox:SetPoint("RIGHT", -28, 0); f.noteBox:SetHeight(150)
        local nb = f.noteBox:CreateTexture(nil, "BACKGROUND"); nb:SetColorTexture(0.01, 0.03, 0.06, 0.9); nb:SetAllPoints()
        f.notes = h.T(f.noteBox, 14, h.K.IVORY); f.notes:SetPoint("TOPLEFT", 10, -8); f.notes:SetPoint("BOTTOMRIGHT", -10, 8)
        f.notes:SetWordWrap(true); f.notes:SetJustifyV("TOP")
        f.noteIn = h.input(f, 400, 34, false, 120); f.noteIn:SetPoint("TOPLEFT", f.noteBox, "BOTTOMLEFT", 0, -8)
        f.noteAdd = h.btn(f, 110, 34, "ld_btn_dark", "Add note", 15); f.noteAdd:SetPoint("LEFT", f.noteIn, "RIGHT", 8, 0)
        f.approve = h.btn(f, 120, 40, "ld_btn_dark", "Approve", 16); f.approve:SetPoint("BOTTOMLEFT", 26, 22); f.approve.face:SetVertexColor(0.45, 0.95, 0.5)
        f.extend = h.btn(f, 120, 40, "ld_btn_dark", "Extend 7d", 16); f.extend:SetPoint("LEFT", f.approve, "RIGHT", 8, 0)
        f.decline = h.btn(f, 120, 40, "ld_btn_dark", "Decline", 16); f.decline:SetPoint("LEFT", f.extend, "RIGHT", 8, 0); f.decline.face:SetVertexColor(1, 0.5, 0.45)
        f.whisper = h.btn(f, 120, 40, "ld_btn_dark", "Whisper", 16); f.whisper:SetPoint("LEFT", f.decline, "RIGHT", 8, 0)
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSTrialDecision") end
        decide = f
    end
    local f = decide
    f.cur, f.cb = e, cb or {}
    f.icon:Set(e.class)
    f.name:SetText(e.short)
    local cr, cg, cb2 = GuildOS:GetClassColor(e.class)
    f.name:SetTextColor(cr, cg, cb2)
    local sp = e.data and e.data.sponsor
    local tt = GuildOS.TrialTracker
    local sponsor = (sp and tt and not tt.IsAutoSponsor(sp)) and sp or "nobody yet"
    f.sub:SetText(string.format("%s%s  -  sponsor: %s", e.level and ("Level " .. e.level) or "Level ?",
        (e.gained and e.gained ~= 0) and (" (" .. (e.gained > 0 and "+" or "") .. e.gained .. ")") or "", sponsor))
    local lastTxt = e.online and "online now" or (e.hoursOff and (e.hoursOff < 48 and (math.floor(e.hoursOff) .. "h ago") or (math.floor(e.hoursOff / 24) .. "d ago")) or "no data")
    local left = e.dueIn and (e.dueIn >= 0 and (math.floor(e.dueIn) .. " days left") or ("ready, " .. math.floor(-e.dueIn) .. " days over")) or "-"
    f.facts:SetText(string.format("Last online: %s\nJoined: %s days ago\nTrial: %s\nActivity: %d dungeon clears, %d bounties",
        lastTxt, tostring(e.joinedDays or "?"), left, e.clears or 0, e.bounty or 0))
    local function mark(ok) return ok and "|cff5fd35f[x]|r" or "|cffff6b4a[ ]|r" end
    f.checks:SetText(string.format("%s OutlawOS   %s Discord   %s Levels   %s Active", mark(e.gos), mark(e.discord), mark(e.levelsOk), mark(e.active)))
    local function paintNotes()
        local lines = {}
        local notes = e.data and e.data.notes
        if type(notes) == "table" then
            for i = #notes, math.max(1, #notes - 7), -1 do
                local n = notes[i]
                lines[#lines + 1] = string.format("|cff8a8272%s %s:|r %s", date("%b %d", n.timestamp or 0), shortOf(n.author or ""), tostring(n.text or ""))
            end
        end
        f.notes:SetText(#lines > 0 and table.concat(lines, "\n") or "|cff8a8272No notes yet.|r")
    end
    paintNotes()
    local officer = GuildOS:IsOfficer()
    for _, b in ipairs({ f.approve, f.extend, f.decline, f.noteIn, f.noteAdd }) do b:SetShown(officer) end
    f.noteAdd:SetScript("OnClick", function()
        local t = strtrim(f.noteIn.edit:GetText() or "")
        if t == "" or not tt then return end
        tt:AddTrialNote(e.key, t)
        f.noteIn.edit:SetText("")
        paintNotes()
        if f.cb.changed then f.cb.changed() end
    end)
    f.approve:SetScript("OnClick", function() if f.cb.approve then f.cb.approve(e) end; f:Hide() end)
    f.extend:SetScript("OnClick", function() if f.cb.extend then f.cb.extend(e) end; f:Hide() end)
    f.decline:SetScript("OnClick", function() if f.cb.decline then f.cb.decline(e) end; f:Hide() end)
    f.whisper:SetScript("OnClick", function() if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. ((GuildOS.WhisperTarget and GuildOS:WhisperTarget(e.short)) or e.short) .. " ") end end)
    f:Show(); f:Raise()
end
