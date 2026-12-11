----------------------------------------------------------------------
-- Guild OS - Raids › Cores (issue #346)
-- The guild's cores on the left: each with its size, how full it is and where it comes from (the
-- Discord, or only this game). On the right the core picked: its name, its origin and whether it is
-- the raid's; sub-tabs Roster · Requests · Rule · Config. Roster: the role meters, the members with
-- their role as a dropdown, the guests of the night (#340) and, for a Discord core, what is decided
-- there. Every change goes through CoreManager; the loot rule is the Loot window's (Rule says which
-- and opens it).
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L
local WHITE = "Interface\\Buttons\\WHITE8x8"

local LIST_MIN, LIST_MAX = 180, 240   -- the core list's column, by the window's width
local LIST_SHARE = 0.28
local CORE_ROW_H = 36
local GROUP_INDENT = 12   -- a group's row, under its elenco's (issue #352)
local ROW_H = 22
local METER_W = 120
-- The screen's margins (#371): flush with the left edge, GAP under the top, the content ending GAP short
-- of the right edge. A scroll child stops UI.SCROLL_GUTTER short of its frame, so a scroll frame's right
-- edge sits SCROLL_R from its column's: its rows then end GAP short of it, the bar past them. Numbers
-- even where a test stands in for the UI.
local GAP = tonumber(UI.GAP) or 8
local SCROLL_R = (tonumber(UI.SCROLL_GUTTER) or 12) - GAP
local HEAD_ABOVE = 20   -- room over a later section title for its rule (UI:CreateSectionTitle)
local HEAD_H = 26       -- a section title's line and the space under it
local HEADER_H = 24     -- the core's name, its badges and its buttons
local SUBBAR_H = 26
local LABEL_GAP, LABEL_MIN = 12, 140   -- the Config form's label column

-- The roster's columns, by priority: the member and the role stay.
local MEMBER_COLS = {
    { key = "chk",    min = 22,  weight = 0, priority = 10, required = true },
    { key = "name",   min = 150, weight = 3, priority = 9, required = true },
    { key = "role",   min = 104, weight = 1, priority = 8, required = true },
    { key = "spec",   min = 84,  weight = 1, priority = 4 },
    { key = "place",  min = 64,  weight = 1, priority = 5 },
    { key = "ilvl",   min = 46,  weight = 0, priority = 6 },
    { key = "pres",   min = 92,  weight = 0, priority = 7 },
    { key = "origin", min = 64,  weight = 1, priority = 3 },
    { key = "acts",   min = 34,  weight = 0, priority = 8 },
}
local ROLE_ORDER = { tank = 1, healer = 2, mdps = 3, rdps = 4 }

----------------------------------------------------------------------
-- Helpers for the roster (kept in one table: a function may reach only 60 upvalues)
----------------------------------------------------------------------
local H = {}

-- What this screen remembers for itself: each core's recent changes and the list's own order.
function H.db()
    local db = GuildOS.db
    db.coresUI = db.coresUI or {}
    local u = db.coresUI
    u.log = u.log or {}
    u.order = u.order or {}
    return u
end

function H.log(core, text)
    local u = H.db()
    local l = u.log[core]
    if not l then l = {}; u.log[core] = l end
    l[#l + 1] = { ts = (GetServerTime and GetServerTime()) or time(), who = UnitName("player"), text = text }
    while #l > 40 do table.remove(l, 1) end
end

-- The guild roster by key and name, read at most every few seconds: online, class, level, days offline.
local gCache, gAt
function H.guild()
    local now = GetTime and GetTime() or 0
    if gCache and now - (gAt or 0) < 5 then return gCache end
    local byKey, byName = {}, {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, lvl, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
        if full then
            local nm = full:match("^([^%-]+)") or full
            local days
            if not online and GetGuildRosterLastOnline then
                local y, mo, d, h = GetGuildRosterLastOnline(i)
                if y then days = (y or 0) * 365 + (mo or 0) * 30 + (d or 0) + (h or 0) / 24 end
            end
            local rec = { name = nm, full = full, key = GuildOS:KeyOfRosterName(full), class = class or "WARRIOR",
                online = online and true or false, level = lvl, daysOff = days }
            byKey[rec.key] = rec; byName[nm] = rec
        end
    end
    gCache = { byKey = byKey, byName = byName }; gAt = now
    return gCache
end

-- What the addon knows of a member's gear and spec (synced from their own client).
function H.extra(key)
    local d = GuildOS.db and GuildOS.db.members and GuildOS.db.members[key]
    local ilvl = d and tonumber(d.avgIlvl)
    if ilvl and ilvl <= 0 then ilvl = nil end
    return { ilvl = ilvl, spec = d and type(d.spec) == "string" and d.spec ~= "" and d.spec or nil }
end

-- The other cores a player is on: all of them, and those of the same raid size (a clash).
function H.others(CM, key, coreName)
    local all, same = {}, {}
    local size = CM:GetRaidSize(coreName)
    for name, core in pairs(GuildOS.db.cores or {}) do
        if name ~= coreName and type(core) == "table" and core.members and core.members[key] then
            all[#all + 1] = name
            if CM:GetRaidSize(name) == size then same[#same + 1] = name end
        end
    end
    table.sort(all); table.sort(same)
    return all, same
end

function H.whisper(name)
    local target = GuildOS.WhisperTarget and GuildOS:WhisperTarget(name) or name
    if ChatFrame_SendTell then ChatFrame_SendTell(target) elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. target .. " ") end
end

function H.invite(full)
    local f = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if f then f(full) end
end

function H.inGroup(name)
    return (UnitInParty and UnitInParty(name)) or (UnitInRaid and UnitInRaid(name)) or false
end

-- A small bar filled to a fraction, in one colour.
function H.bar(parent, w, h, r, g, b)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.04, 0.04, 0.05, 0.9)
    local fill = f:CreateTexture(nil, "ARTWORK"); fill:SetPoint("TOPLEFT", 1, -1); fill:SetPoint("BOTTOMLEFT", 1, 1); fill:SetColorTexture(r, g, b, 1)
    function f:SetProgress(p) fill:SetWidth(math.max(1, ((self:GetWidth() or 40) - 2) * math.max(0, math.min(1, p or 0)))) end
    function f:SetColor(r2, g2, b2) fill:SetColorTexture(r2, g2, b2, 1) end
    f:SetProgress(0)
    return f
end

-- A small menu under a button: items = { { text, fn, color = {r,g,b} } }. Closes on a click anywhere else.
-- A tooltip on a frame: lines of text.
function H.tip(f, ...)
    local lines = { ... }
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        for i, t in ipairs(lines) do
            if i == 1 then GameTooltip:AddLine(t, 1, 0.9, 0.6) else GameTooltip:AddLine(t, 0.85, 0.85, 0.85, true) end
        end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A chip: a small framed word in a colour, clickable when it has a function.
function H.chip(parent, c)
    local col = c.col or { 0.9, 0.9, 0.9 }
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER"); fs:SetText(c.text); fs:SetTextColor(col[1], col[2], col[3])
    b:SetSize(math.max(26, (fs:GetStringWidth() or 40) + 18), 20)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b:SetBackdropColor(col[1] * 0.16, col[2] * 0.16, col[3] * 0.16, 0.9)
    b:SetBackdropBorderColor(col[1], col[2], col[3], 0.75)
    if c.fn then
        b:SetScript("OnClick", c.fn)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.10)
    end
    if c.tip then H.tip(b, c.text, c.tip) end
    return b
end

-- Chips in rows that wrap at width W, from x0; returns the y under them.
function H.flow(parent, chips, W, y, x0, track)
    local x, rowY = x0 or 0, y
    for _, c in ipairs(chips) do
        local b = track(H.chip(parent, c))
        if x + b:GetWidth() > W and x > (x0 or 0) then x = 0; rowY = rowY - 24 end
        b:SetPoint("TOPLEFT", x, rowY)
        x = x + b:GetWidth() + 6
    end
    return rowY - 26
end

local menu
function H.menu(anchor, items)
    if not menu then
        menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        menu:SetFrameStrata("TOOLTIP"); menu:SetFrameLevel(50); menu:Hide()
        menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        menu:SetBackdropColor(0.03, 0.05, 0.09, 0.98); menu:SetBackdropBorderColor(0.75, 0.58, 0.32, 0.9)
        menu.catch = CreateFrame("Button", nil, UIParent)
        menu.catch:SetAllPoints(UIParent); menu.catch:SetFrameStrata("TOOLTIP"); menu.catch:SetFrameLevel(40); menu.catch:Hide()
        menu.catch:SetScript("OnClick", function() menu:Hide(); menu.catch:Hide() end)
        menu.rows = {}
    end
    for _, r in ipairs(menu.rows) do r:Hide() end
    local w = 120
    for i, it in ipairs(items) do
        local r = menu.rows[i]
        if not r then
            r = CreateFrame("Button", nil, menu)
            r:SetHeight(22)
            local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.9, 0.6, 0.15)
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); r.text:SetPoint("LEFT", 10, 0)
            menu.rows[i] = r
        end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 22); r:SetPoint("TOPRIGHT", -3, -3 - (i - 1) * 22)
        r.text:SetText(it[1])
        local col = it.color or { 0.95, 0.92, 0.85 }
        r.text:SetTextColor(col[1], col[2], col[3])
        w = math.max(w, (r.text:GetStringWidth() or 80) + 28)
        r:SetScript("OnClick", function() menu:Hide(); menu.catch:Hide(); if it[2] then it[2]() end end)
        r:Show()
    end
    menu:SetSize(w, 6 + #items * 22)
    menu:ClearAllPoints(); menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
    menu.catch:Show(); menu:Show()
end

-- A small prompt: a title, a box with a default, OK and Cancel.
local prm
function H.prompt(title, default, onOk)
    if not prm then
        prm = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        prm:SetSize(300, 110); prm:SetPoint("CENTER"); prm:SetFrameStrata("FULLSCREEN_DIALOG"); prm:EnableMouse(true)
        prm:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        prm:SetBackdropColor(0.03, 0.05, 0.09, 0.98); prm:SetBackdropBorderColor(0.75, 0.58, 0.32, 0.95)
        prm.title = prm:CreateFontString(nil, "OVERLAY", "GameFontNormal"); prm.title:SetPoint("TOP", 0, -12)
        prm.box = CreateFrame("EditBox", nil, prm, "InputBoxTemplate")
        prm.box:SetSize(250, 22); prm.box:SetPoint("TOP", 0, -38); prm.box:SetAutoFocus(false); prm.box:SetMaxLetters(40)
        prm.ok = CreateFrame("Button", nil, prm, "UIPanelButtonTemplate"); prm.ok:SetSize(90, 22); prm.ok:SetPoint("BOTTOMRIGHT", prm, "BOTTOM", -4, 12); prm.ok:SetText(OKAY or "OK")
        prm.no = CreateFrame("Button", nil, prm, "UIPanelButtonTemplate"); prm.no:SetSize(90, 22); prm.no:SetPoint("BOTTOMLEFT", prm, "BOTTOM", 4, 12); prm.no:SetText(CANCEL or "Cancel")
        prm.no:SetScript("OnClick", function() prm:Hide() end)
        prm.box:SetScript("OnEscapePressed", function() prm:Hide() end)
        prm.box:SetScript("OnEnterPressed", function() prm.ok:Click() end)
        prm:Hide()
    end
    prm.title:SetText(title)
    prm.box:SetText(default or "")
    prm.ok:SetScript("OnClick", function()
        local t = strtrim(prm.box:GetText() or "")
        prm:Hide()
        if t ~= "" then onOk(t) end
    end)
    prm:Show(); prm.box:SetFocus(); prm.box:HighlightText()
end

----------------------------------------------------------------------
-- Shared widget builders
----------------------------------------------------------------------
-- A box: the shared field (#371), with its hint shown while it is empty.
-- Deleting a core asks first. The panel's own work runs on accept, from the data it passes.
GuildOS.Dialogs["GUILDOS_CORE_DELETE"] = {
    text = "%s", button1 = L["Delete"], button2 = L["Cancel"],
    OnAccept = function(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

----------------------------------------------------------------------
-- The Outlaws look (the Raids > Cores mockup): serif type, framed fields, cut button faces. Each piece
-- is built under pcall and the plain widget stays when the art is off or a piece fails.
----------------------------------------------------------------------
local function artOn()
    return GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and true or false
end
local CREAM = { 0.96, 0.92, 0.82 }
local function serif(fs, size, kind, col)
    if not (fs and artOn()) then return end
    pcall(function()
        GuildOS.Art.SetSerif(fs, size, "", kind or "serif")
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
    end)
end
-- An all-caps title reads in title case on the art (the mockup's "Guild Cores"); other text stays as is.
local function nice(t)
    if not artOn() or type(t) ~= "string" or t:find("[\128-\255]") or t:find("%l") then return t end
    local first = true
    return (t:lower():gsub("(%a)(%a*)", function(a, rest)
        local up = first or #rest >= 3
        first = false
        return (up and a:upper() or a) .. rest
    end))
end
local function frameBox(box)
    if box.artIn or not artOn() then return end
    pcall(function()
        box.artIn = true
        if box.SetBackdropColor then box:SetBackdropColor(0, 0, 0, 0); box:SetBackdropBorderColor(0, 0, 0, 0) end
        local bg = box:CreateTexture(nil, "BACKGROUND", nil, 2)
        bg:SetTexture(GuildOS.Art.Tex("tv_input"))
        bg:SetAllPoints()
        serif(box, 15, "serif", { 0.93, 0.90, 0.83 })
        if box.placeholder then serif(box.placeholder, 15, "serif", { 0.62, 0.62, 0.62 }) end
        if box.SetTextInsets then box:SetTextInsets(10, 8, 0, 0) end
        if box.placeholder then box.placeholder:ClearAllPoints(); box.placeholder:SetPoint("LEFT", 10, 0) end
    end)
end
local function faceBtn(b, name, col)
    if not (b and artOn()) then return b end
    pcall(function() GuildOS.Art.Face(b, name or "ld_btn_dark", 15, col) end)
    return b
end
local function CreateButton(parent, text, w, h)
    return faceBtn(UI:CreateButton(parent, text, w, h), "ld_btn_dark")
end
local function CreateDropdown(parent, w, h)
    local dd = UI:CreateDropdown(parent, w, h)
    if artOn() then
        faceBtn(dd, "tv_input", { 0.93, 0.90, 0.83 })
        pcall(function() if dd.label then dd.label:ClearAllPoints(); dd.label:SetPoint("LEFT", 12, 0); dd.label:SetPoint("RIGHT", -22, 0) end end)
    end
    return dd
end
local function dangerFace(b)
    return faceBtn(b, "rf_btn_red", { 0.98, 0.52, 0.44 })
end

local function MakeInput(parent, w, numeric, placeholder)
    local box = UI:CreateInput(parent, w, 22, { numeric = numeric and true or nil, max = numeric and 5 or nil,
        placeholder = placeholder })
    frameBox(box)
    return box
end

-- A line of text: textSoft unless a colour is given.
local function MakeLabel(parent, text, size, r, g, b)
    local fs = UI:CreateText(parent, text, size or 11, r or C.textSoft.r, g or C.textSoft.g, b or C.textSoft.b)
    serif(fs, (size or 11) + 2.5, "serif")
    return fs
end

-- A section title (#371): the shared one, at the content's left edge. The screen's first (y = 0) has no
-- rule; a later one leaves HEAD_ABOVE over itself for it. Returns the y under it (y runs negative here).
local function MakeSectionHeader(parent, text, y)
    local first = y >= 0
    if not first then y = y - HEAD_ABOVE end
    local lbl = UI:CreateSectionTitle(parent, nice(text), first)
    serif(lbl, 20, "serifBold")
    lbl:SetPoint("TOPLEFT", 0, y)
    return y - HEAD_H
end

-- A core's origin, as the list and the header say it.
local function originOf(CM, name)
    if CM:IsFromDiscord(name) then return L["from Discord"] end
    return L["Game only, not on the site"]
end

----------------------------------------------------------------------
-- Main builder
----------------------------------------------------------------------
function GuildOS:CreateGuildCoresPanel(panel)
    local listW = LIST_MAX

    ----------------------------------------------------------------
    -- Left column: the guild's cores
    ----------------------------------------------------------------
    local leftCol = CreateFrame("Frame", nil, panel)
    leftCol:SetPoint("TOPLEFT", 0, 0)
    leftCol:SetPoint("BOTTOMLEFT", 0, 0)
    leftCol:SetWidth(listW)

    -- The list's title: the screen's first section, GAP under its top (#371).
    local listTitle = UI:CreateSectionTitle(leftCol, nice(L["GUILD CORES"]), true)
    serif(listTitle, 22, "serifBold")
    listTitle:SetPoint("TOPLEFT", 0, -GAP)

    local listDiv = leftCol:CreateTexture(nil, "ARTWORK")
    listDiv:SetTexture(WHITE)
    GuildOS.UI:Hairline(listDiv, "Width")
    listDiv:SetPoint("TOPRIGHT", 0, 0)
    listDiv:SetPoint("BOTTOMRIGHT", 0, 0)
    listDiv:SetVertexColor(C.line.r, C.line.g, C.line.b, 1)

    local listScroll, listContent = UI:CreateScrollFrame(leftCol, "GuildOSCoreListScroll")
    listScroll:SetPoint("TOPLEFT", 0, -(GAP + HEAD_H + 30))
    listScroll:SetPoint("BOTTOMRIGHT", 0, 92)   -- its bar inside the column, clear of the divider (#371)
    UI:BindScrollChildWidth(listScroll, listContent)

    -- At the foot: how cores are born. A guild linked to the site creates them on Discord (#339): a
    -- sentence says so, and when the site last sent; after 30 days with no package from it, a button
    -- creates in game again. An unlinked guild names one and creates it here.
    local linkNote = MakeLabel(leftCol, L["This guild is linked to the site. New cores are born on Discord, with /core criar."], 11)
    linkNote:SetPoint("BOTTOMLEFT", 0, 52)
    linkNote:SetPoint("RIGHT", leftCol, "RIGHT", -GAP, 0)
    linkNote:SetJustifyH("LEFT")
    if linkNote.SetWordWrap then linkNote:SetWordWrap(true) end
    local seenNote = MakeLabel(leftCol, "", 11, C.label.r, C.label.g, C.label.b)
    seenNote:SetPoint("BOTTOMLEFT", 0, 36)
    local newInput = MakeInput(leftCol, listW - 72 - GAP, false, L["Core name"])
    newInput:SetPoint("TOPLEFT", 0, -(GAP + HEAD_H + 4))
    local createBtn = CreateButton(leftCol, L["Create"], 60, 22)
    createBtn:SetPoint("LEFT", newInput, "RIGHT", 4, 0)
    local filterBox = MakeInput(leftCol, listW - 80 - GAP, false, L["Search cores..."])
    local openBtn = CreateButton(leftCol, L["Open first"], 72, 22)
    openBtn:SetPoint("LEFT", filterBox, "RIGHT", 4, 0)
    local againBtn = CreateButton(leftCol, L["Create cores in game again"], listW - GAP, 22)
    againBtn:SetPoint("BOTTOMLEFT", 0, 6)
    local function showIf(w, on)
        if on then w:Show() else w:Hide() end
    end
    local function ShowCreate()
        local CM = GuildOS.CoreManager
        local linked = CM and CM:IsLinked()
        filterBox:ClearAllPoints()
        filterBox:SetPoint("TOPLEFT", 0, -(GAP + HEAD_H + (linked and 4 or 30)))
        listScroll:ClearAllPoints()
        listScroll:SetPoint("TOPLEFT", 0, -(GAP + HEAD_H + (linked and 34 or 60)))
        listScroll:SetPoint("BOTTOMRIGHT", 0, 92)
        showIf(newInput, not linked)
        showIf(createBtn, not linked)
        showIf(linkNote, linked)
        showIf(seenNote, linked)
        local seen = linked and CM:LinkSeenAt()
        seenNote:SetText(seen and string.format(L["Received from the site %s"], GuildOS:TimeAgo(seen)) or "")
        showIf(againBtn, linked and CM:IsLinkQuiet() and GuildOS:IsOfficer())
    end

    ----------------------------------------------------------------
    -- Right column: the core picked
    ----------------------------------------------------------------
    -- The core picked: its header GAP under the top, the sub-tab bar under it, and the sub-tab's
    -- content flush with that bar's left edge, GAP under it, ending GAP short of the right (#371).
    local right = CreateFrame("Frame", nil, panel)
    right:SetPoint("TOPLEFT", leftCol, "TOPRIGHT", GAP, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)

    local statusLbl = MakeLabel(right, "", 11)
    statusLbl:SetPoint("TOPRIGHT", -GAP, -GAP)
    local function SetStatus(msg, color)
        statusLbl:SetText(msg or "")
        local col = color or C.textSoft
        statusLbl:SetTextColor(col.r, col.g, col.b)
    end

    local header = CreateFrame("Frame", nil, right)
    header:SetPoint("TOPLEFT", 0, -GAP)
    header:SetPoint("TOPRIGHT", -GAP, -GAP)
    header:SetHeight(HEADER_H)
    local barTop = GAP + HEADER_H + 4
    local subBar = CreateFrame("Frame", nil, right)
    subBar:SetPoint("TOPLEFT", 0, -barTop)
    subBar:SetPoint("TOPRIGHT", 0, -barTop)
    subBar:SetHeight(SUBBAR_H)
    UI:StyleSubTabBar(subBar)

    local rightScroll, rightContent = UI:CreateScrollFrame(right, "GuildOSCoreSettingsScroll")
    rightScroll:SetPoint("TOPLEFT", 0, -(barTop + SUBBAR_H + GAP))
    rightScroll:SetPoint("BOTTOMRIGHT", SCROLL_R, 0)
    UI:BindScrollChildWidth(rightScroll, rightContent)

    -- Placeholder shown when no core is selected
    local noCoreLbl = MakeLabel(rightContent, L["Select or create a core on the left."],
        12, C.label.r, C.label.g, C.label.b)
    noCoreLbl:SetPoint("TOPLEFT", 0, 0)

    ----------------------------------------------------------------
    -- State
    ----------------------------------------------------------------
    local selectedCore   = nil
    local S = { sortKey = nil, sortDir = 1, sel = {}, filter = "", sugDays = {}, sugTimes = {} }   -- the roster's sort, who is picked, the list's filter
    local activeRightTab = "roster"   -- "roster" | "signups" | "rule" | "config"
    local coreRows       = {}
    local cfgWidgets     = {}   -- every widget a drawing made; rebuilt per selection

    -- Add-member form state (persists across BuildSettings rebuilds)
    local addGMName     = nil   -- selected guild member name
    local addGMKey      = nil   -- and their key, with their own realm (connected realms on retail)
    local addGMClass    = nil   -- classFile e.g. "HUNTER"
    local addGMRole     = nil   -- nil = auto-inferred from class
    local lastCoreBuilt = nil   -- detect core switch so we reset the selection

    -- The class's role, or on retail the role of the member's scanned spec (issue #184).
    local function InferRole(class, key)
        return GuildOS.CoreManager and GuildOS.CoreManager:DefaultRole(class, key) or "rdps"
    end

    local function GetActiveName()
        return GuildOS.CoreManager and GuildOS.CoreManager:GetActiveName() or ""
    end

    -- The four roles, as the dropdowns offer them.
    local function roleOptions()
        local CM, opts = GuildOS.CoreManager, {}
        for _, role in ipairs({ "tank", "healer", "mdps", "rdps" }) do
            opts[#opts + 1] = { value = role, text = CM.ROLE_LABELS[role] or role, color = CM.ROLE_COLORS[role] }
        end
        return opts
    end

    local function ClearSettings()
        for _, w in ipairs(cfgWidgets) do
            if w.Hide then w:Hide() end
        end
        cfgWidgets = {}
        -- Section titles and labels are drawn straight on the content and the header: hide them too.
        for _, region in pairs({ rightContent:GetRegions() }) do region:Hide() end
        for _, region in pairs({ header:GetRegions() }) do region:Hide() end
        noCoreLbl:Hide()
    end

    local BuildSettings, RebuildList

    local function BuildHeader(coreName, track)
        local CM = GuildOS.CoreManager
        local fromDiscord = CM:IsFromDiscord(coreName)
        local title = UI:CreateTitle(header, coreName, 15)
        serif(title, 22, "serifBold", CREAM)
        title:SetPoint("LEFT", 0, 0)
        -- The origin, short: the whole sentence is in its tooltip.
        local origin = track(UI:CreateBadge(header, fromDiscord and L["from Discord"] or L["Game only"]))
        origin:SetPoint("LEFT", title, "RIGHT", 10, 0)
        pcall(function()
            origin:EnableMouse(true)
            H.tip(origin, originOf(CM, coreName))
        end)
        local x = origin
        -- A group says its elenco, and where its points go (issue #352).
        local parent = CM:ParentOf(coreName)
        if parent then
            local text = CM:UsesParentPool(coreName) and string.format(L["group of %s \194\183 points in its pool"], parent)
                or string.format(L["group of %s"], parent)
            local grp = track(UI:CreateBadge(header, text))
            grp:SetPoint("LEFT", x, "RIGHT", 6, 0)
            x = grp
        end
        if coreName == GetActiveName() then
            local active = track(UI:CreateBadge(header, L["active in the raid"]))
            active:SetPoint("LEFT", x, "RIGHT", 6, 0)
            x = active
        elseif GuildOS.RaidTracker then
            local setActiveBtn = track(CreateButton(header, L["Set Active"], 90, 20))
            setActiveBtn:SetPoint("LEFT", x, "RIGHT", 8, 0)
            setActiveBtn:SetScript("OnClick", function()
                GuildOS.RaidTracker:PickCore(coreName)
                SetStatus(string.format(L["Active core set to: %s"], coreName), C.online)
                H.log(coreName, L["made the active core"])
                RebuildList()
                BuildSettings(coreName)
            end)
            x = setActiveBtn
        end
        -- A core of the Discord keeps the Discord's name and is closed there (#135, #293): no rename,
        -- no delete. One only this game has can be renamed and deleted, from a menu: Delete never
        -- sits next to Rename.
        if not fromDiscord and GuildOS:IsOfficer() then
            local more = track(CreateButton(header, "...", 30, 20))
            more:SetPoint("LEFT", x, "RIGHT", 8, 0)
            more:SetScript("OnClick", function(self)
                H.menu(self, {
                    { L["Rename"], function()
                        H.prompt(L["New name"], coreName, function(newName)
                            local u = H.db()
                            local ok, err = CM:Rename(coreName, newName)
                            if not ok then SetStatus(err, C.red); return end
                            u.log[newName] = u.log[coreName]; u.log[coreName] = nil
                            for oi, on in ipairs(u.order) do if on == coreName then u.order[oi] = newName end end
                            H.log(newName, string.format(L["renamed from %s"], coreName))
                            SetStatus(string.format(L["Renamed to: %s"], newName), C.online)
                        end)
                    end },
                    { L["Delete core"], function()
                        GuildOS:ShowDialog("GUILDOS_CORE_DELETE", string.format(L["Delete the core \"%s\"? Its roster and settings go with it."], coreName), nil, {
                            run = function()
                                local ok, err = CM:Delete(coreName)
                                if not ok then SetStatus(err or L["Core not found."], C.red); return end
                                selectedCore = nil
                                SetStatus(string.format(L["Core \"%s\" deleted."], coreName), C.red)
                            end,
                        })
                    end, color = { 0.98, 0.52, 0.44 } },
                })
            end)
            x = more
        end
        -- Sync rosters: a raid leader sends every roster they hold; everyone asks for any newer one.
        local W = GuildOS.CoreWelcome
        if W and W.ForceSync then
            local sync = track(CreateButton(header, "Sync rosters", 104, 20))
            sync:SetPoint("LEFT", x, "RIGHT", 8, 0)
            pcall(H.tip, sync, CM:IsRaidLeader()
                and "Sends every raid core roster you hold to everyone online, and asks for any newer one. Whoever holds the newest roster of a core wins."
                or "Asks the raid leaders online for the newest roster of every core. They need OutlawOS 1.52.7 or newer to answer.")
            sync:SetScript("OnClick", function()
                local ok, msg = W:ForceSync()
                SetStatus(msg, ok and C.online or C.red)
            end)
        end
    end

    local function BuildTabs(coreName, track)
        local CM = GuildOS.CoreManager
        local isOfficer = GuildOS:IsOfficer()
        if activeRightTab == "config" and not isOfficer then activeRightTab = "roster" end
        local nSignups = 0
        for _ in pairs(CM:GetSignups(coreName) or {}) do nSignups = nSignups + 1 end
        local TABS = {
            { key = "roster",  label = L["Roster"] },
            { key = "signups", label = nSignups > 0 and string.format(L["Requests (%d)"], nSignups) or L["Requests"] },
            { key = "rule",    label = L["Rule"] },
        }
        if isOfficer then TABS[#TABS + 1] = { key = "config", label = L["Config"] } end
        local prev
        for _, t in ipairs(TABS) do
            local tb
            if artOn() then
                tb = track(CreateButton(subBar, t.label, 100, 22))
                faceBtn(tb, t.key == activeRightTab and "ld_btn_gold" or "ld_btn_dark", t.key == activeRightTab and { 0.20, 0.12, 0.04 } or nil)
                if prev then tb:SetPoint("LEFT", prev, "RIGHT", 4, 0) else tb:SetPoint("LEFT", 4, 0) end
            else
                tb = track(UI:CreateTab(subBar, t.label, 90, true))
                if prev then tb:SetPoint("LEFT", prev, "RIGHT", 2, 0) else tb:SetPoint("LEFT", 4, 0) end
                tb:SetActive(t.key == activeRightTab)
            end
            tb.key = t.key
            tb:SetScript("OnClick", function()
                activeRightTab = t.key
                BuildSettings(coreName)
            end)
            prev = tb
        end
    end

    ----------------------------------------------------------------
    -- The core's roster: the meters, the members, the guests
    ----------------------------------------------------------------
    local function BuildRoster(coreName, y, track)
        local CM = GuildOS.CoreManager
        local fromDiscord = CM:IsFromDiscord(coreName)
        local isRL = CM:IsRaidLeader()
        local comp = CM:GetComposition(coreName)
        local members = CM:GetMembers(coreName)
        local W = math.max(200, rightContent:GetWidth() or 0)

        -- One meter a role: who it has against what the format asks, in the role's own colour.
        local roles = comp.roleCounts
        local T = CM:RaidTargets(CM:GetRaidSize(coreName))
        local METERS = {
            { key = "tank", label = L["Tanks"] }, { key = "healer", label = L["Healers"] },
            { key = "mdps", label = L["Melee"] }, { key = "rdps", label = L["Ranged"] },
        }
        local perRow = W >= 480 and 4 or 2
        local colW = math.floor(W / perRow)
        for i, m in ipairs(METERS) do
            local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
            local mx, my = col * colW, y - row * 40
            local pad = col > 0 and 12 or 0
            local have, want = roles[m.key] or 0, T[m.key] or 0
            local rc = CM.ROLE_COLORS[m.key] or C.text
            local lbl = MakeLabel(rightContent, m.label, 12, CREAM[1], CREAM[2], CREAM[3])
            lbl:SetPoint("TOPLEFT", mx + pad, my - 2)
            local ok = have >= want
            local cc = ok and C.ok or C.warn
            local count = MakeLabel(rightContent, string.format(L["%d of %d"], have, want), 11, cc.r, cc.g, cc.b)
            count:SetPoint("TOPRIGHT", rightContent, "TOPLEFT", mx + colW - 10, my - 3)
            local bar = track(H.bar(rightContent, math.max(30, colW - pad - 14), 8, rc.r, rc.g, rc.b))
            bar:SetPoint("TOPLEFT", mx + pad, my - 22)
            bar:SetProgress(want > 0 and have / want or 1)
            if col > 0 and artOn() then
                local div = rightContent:CreateTexture(nil, "ARTWORK")
                div:SetTexture(WHITE); div:SetVertexColor(0.60, 0.46, 0.26, 0.45)
                div:SetPoint("TOPLEFT", mx, my - 2); div:SetSize(1, 34)
            end
        end
        y = y - math.ceil(#METERS / perRow) * 40 - 4

        local summary = string.format(L["%d of %d members"], comp.total, CM:GetRaidSize(coreName))
        if (comp.bench or 0) > 0 then summary = summary .. "  \194\183  " .. string.format(L["%d in reserve"], comp.bench) end
        local sumLbl = MakeLabel(rightContent, summary, 11)
        sumLbl:SetPoint("TOPLEFT", 0, y)
        y = y - 20

        -- The open slots, as chips: one a role, each writes a recruiting line in the guild chat box.
        local open = CM:OpenSlots(coreName)
        local chips = {}
        for _, role in ipairs({ "tank", "healer", "mdps", "rdps" }) do
            local n = open[role] or 0
            if n > 0 then
                local rc = CM.ROLE_COLORS[role]
                local word = string.format("%d %s", n, CM.ROLE_LABELS[role] or role)
                chips[#chips + 1] = { text = string.format(L["Need %s"], word), col = { rc.r, rc.g, rc.b }, role = role, word = word,
                    tip = L["Click: writes a recruiting line in the guild chat box (you press Enter)."],
                    fn = function()
                        local need = {}
                        for _, r2 in ipairs({ "tank", "healer", "mdps", "rdps" }) do
                            if (open[r2] or 0) > 0 then need[#need + 1] = string.format("%d %s", open[r2], CM.ROLE_LABELS[r2] or r2) end
                        end
                        local line = string.format(L["/g Recruiting for %s: need %s. Whisper me if you are interested!"], coreName, table.concat(need, ", "))
                        if ChatFrame_OpenChat then ChatFrame_OpenChat(line:sub(1, 250)) end
                    end }
            end
        end
        if #chips == 0 and open.total > 0 then
            chips[1] = { text = string.format(L["Open: %d"], open.total), col = { 0.95, 0.78, 0.35 } }
        end
        if #chips > 0 then
            local lbl = MakeLabel(rightContent, L["OPEN SLOTS"], 10, C.labelDim.r, C.labelDim.g, C.labelDim.b)
            lbl:SetPoint("TOPLEFT", 0, y - 4)
            y = H.flow(rightContent, chips, W, y, 82, track)
        end

        -- Who is on, and who is in the group: for the night's raid.
        do
            local starters, online, ingrp = 0, 0, 0
            local gd = H.guild()
            for k, m in pairs(members) do
                if m.status ~= "bench" then
                    starters = starters + 1
                    local g = gd.byKey[k]
                    if g and g.online then online = online + 1 end
                    if H.inGroup(m.name or "") then ingrp = ingrp + 1 end
                end
            end
            if starters > 0 then
                local lbl = MakeLabel(rightContent, L["READY"], 10, C.labelDim.r, C.labelDim.g, C.labelDim.b)
                lbl:SetPoint("TOPLEFT", 0, y - 3)
                local bar = track(H.bar(rightContent, 150, 8, 0.35, 0.78, 0.45))
                bar:SetPoint("TOPLEFT", 82, y - 6)
                bar:SetProgress(online / starters)
                local t = MakeLabel(rightContent, string.format(L["%d of %d online \194\183 %d in the group"], online, starters, ingrp), 11)
                t:SetPoint("LEFT", bar, "RIGHT", 10, 0)
                y = y - 22
            end
        end

        -- Coverage beyond the head count: the raid's buffs and the two cooldowns a raid is missed for.
        do
            local cc = comp.classCount or {}
            local function has(list) for _, c in ipairs(list) do if (cc[c] or 0) > 0 then return true end end return false end
            local retail = GuildOS.Client and GuildOS.Client.isRetail
            local util = {
                { name = L["Bloodlust"], on = has(retail and { "SHAMAN", "MAGE", "HUNTER", "EVOKER" } or { "SHAMAN" }) },
                { name = L["Battle res"], on = has({ "DRUID", "DEATHKNIGHT", "WARLOCK", "PALADIN" }) },
            }
            local cov = {}
            for _, u in ipairs(util) do
                local col = u.on and { 0.40, 0.85, 0.50 } or { 0.95, 0.40, 0.35 }
                cov[#cov + 1] = { text = (u.on and "+ " or "- ") .. u.name, col = col,
                    tip = u.on and nil or string.format(L["No %s in this core yet."], u.name) }
            end
            for _, bs in ipairs(comp.buffStatus or {}) do
                local col = bs.covered and { 0.40, 0.85, 0.50 } or { 0.95, 0.40, 0.35 }
                cov[#cov + 1] = { text = (bs.covered and "+ " or "- ") .. bs.name, col = col,
                    tip = (not bs.covered) and string.format(L["No %s in this core yet."], bs.name) or nil }
            end
            if #cov > 0 then
                local lbl = MakeLabel(rightContent, L["COVERAGE"], 10, C.labelDim.r, C.labelDim.g, C.labelDim.b)
                lbl:SetPoint("TOPLEFT", 0, y - 4)
                y = H.flow(rightContent, cov, W, y, 82, track)
            end
        end

        -- The members: titulars first, then the reserves (issue #212), the columns sortable.
        local gd = H.guild()
        local sessions = {}
        if GuildOS.RaidTracker and GuildOS.RaidTracker.GetRecentSessions then
            local okS, res = pcall(GuildOS.RaidTracker.GetRecentSessions, GuildOS.RaidTracker, 4, nil, true)
            if okS and type(res) == "table" then
                for i = #res, 1, -1 do sessions[#sessions + 1] = res[i] end   -- oldest first, left to right
            end
        end
        local sortedMbrs = {}
        for k, m in pairs(members) do
            local ex = H.extra(k)
            sortedMbrs[#sortedMbrs + 1] = { key = k, m = m, g = gd.byKey[k], ex = ex, pres = CM:MemberPresence(k, coreName) }
        end
        local sk, sd = S.sortKey, S.sortDir or 1
        local function val(e)
            if sk == "name" then return (e.m.name or ""):lower()
            elseif sk == "role" then return ROLE_ORDER[e.m.role or "rdps"] or 9
            elseif sk == "spec" then return (e.ex.spec or "~"):lower()
            elseif sk == "place" then return e.m.status == "bench" and 1 or 0
            elseif sk == "ilvl" then return e.ex.ilvl or 0
            elseif sk == "pres" then return e.pres or -1 end
        end
        table.sort(sortedMbrs, function(a, b)
            if sk then
                local va, vb = val(a), val(b)
                if va ~= vb then if sd > 0 then return va < vb else return va > vb end end
            else
                local ab, bb = a.m.status == "bench", b.m.status == "bench"
                if ab ~= bb then return bb end
                local ra, rb = ROLE_ORDER[a.m.role or "rdps"] or 9, ROLE_ORDER[b.m.role or "rdps"] or 9
                if ra ~= rb then return ra < rb end
            end
            return (a.m.name or "") < (b.m.name or "")
        end)
        y = MakeSectionHeader(rightContent, string.format(L["Roster (%d)"], #sortedMbrs), y)

        -- Whoever is picked: a bar of what to do with them all at once.
        local nSel = 0
        for k in pairs(S.sel) do if members[k] then nSel = nSel + 1 else S.sel[k] = nil end end

        -- Row tools: invite the online ones, a roster line to paste.
        if #sortedMbrs > 0 then
            local tx = 0
            if isRL then
                local inv = track(CreateButton(rightContent, L["Invite online"], 110, 20))
                inv:SetPoint("TOPLEFT", tx, y + 2)
                inv:SetScript("OnClick", function()
                    local n = 0
                    for _, e in ipairs(sortedMbrs) do
                        if e.m.status ~= "bench" and e.g and e.g.online and not H.inGroup(e.m.name or "") and e.m.name ~= UnitName("player") then
                            H.invite(e.g.full); n = n + 1
                        end
                    end
                    SetStatus(n > 0 and string.format(L["Invited %d online members."], n) or L["Nobody to invite: everyone online is in the group."], n > 0 and C.online or C.textSoft)
                    H.log(coreName, string.format(L["invited %d online members"], n))
                end)
                tx = tx + 116
            end
            local wl = track(CreateButton(rightContent, L["Whisper roster"], 110, 20))
            wl:SetPoint("TOPLEFT", tx, y + 2)
            wl:SetScript("OnClick", function()
                local names = {}
                for _, e in ipairs(sortedMbrs) do if e.m.status ~= "bench" then names[#names + 1] = e.m.name or e.key end end
                local head = string.format(L["%s raid roster: "], coreName)
                local text = head
                for i, nm in ipairs(names) do
                    local add = (i > 1 and ", " or "") .. nm
                    if #text + #add > 245 then text = text .. "..."; break end
                    text = text .. add
                end
                GuildOS:ShowExportPopup(L["Roster to paste in chat"], text, 90)
            end)
            y = y - 26
        end

        local spec = {}
        for _, col in ipairs(MEMBER_COLS) do
            if not (col.key == "chk" and not isRL) then spec[#spec + 1] = col end
        end
        -- The scroll child already stops short of the scroll bar (BindScrollChildWidth, #371).
        local layout = UI:ResolveColumns(spec, W, 6)
        panel.memberLayout = layout
        local function at(key) return layout.byKey[key] end
        local TITLES = { name = L["MEMBER"], role = L["ROLE"], spec = L["SPEC"], place = L["PLACE"], ilvl = L["ILVL"],
            pres = L["ATTENDANCE"], origin = L["ORIGIN"], acts = "", chk = "" }
        local SORTABLE = { name = true, role = true, spec = true, place = true, ilvl = true, pres = true }

        if nSel > 0 and isRL then
            local bar = track(CreateFrame("Frame", nil, rightContent, "BackdropTemplate"))
            bar:SetPoint("TOPLEFT", 0, y); bar:SetPoint("TOPRIGHT", 0, y); bar:SetHeight(28)
            pcall(function()
                bar:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
                bar:SetBackdropColor(0.16, 0.11, 0.05, 0.95); bar:SetBackdropBorderColor(0.80, 0.62, 0.30, 0.9)
            end)
            local cnt = MakeLabel(bar, string.format(L["%d selected"], nSel), 11, CREAM[1], CREAM[2], CREAM[3])
            cnt:SetPoint("LEFT", 10, 0)
            local bx = cnt:GetStringWidth() + 22
            local function barBtn(text, w, fn, danger)
                local b = CreateButton(bar, text, w, 20)
                b:SetPoint("LEFT", bx, 0); bx = bx + w + 4
                if danger then UI:SetButtonVariant(b, "danger"); dangerFace(b) end
                b:SetScript("OnClick", fn)
                return b
            end
            local roleDD = CreateDropdown(bar, 120, 20)
            roleDD:SetPoint("LEFT", bx, 0); bx = bx + 124
            roleDD:SetPlaceholder(L["Set role..."])
            roleDD:SetOptions(roleOptions())
            roleDD.onSelect = function(_, role)
                local n = 0
                for k in pairs(S.sel) do CM:SetMemberRole(k, role, coreName); n = n + 1 end
                H.log(coreName, string.format(L["set %d members to %s"], n, CM.ROLE_LABELS[role] or role))
                CM:BroadcastRoster(coreName)
                BuildSettings(coreName)
            end
            if not fromDiscord then
                barBtn(L["Reserve"], 70, function()
                    local n = 0
                    for k in pairs(S.sel) do CM:SetMemberBench(k, true, coreName); n = n + 1 end
                    H.log(coreName, string.format(L["moved %d members to the reserve"], n))
                    BuildSettings(coreName)
                end)
                barBtn(L["Starter"], 70, function()
                    local n = 0
                    for k in pairs(S.sel) do CM:SetMemberBench(k, false, coreName); n = n + 1 end
                    H.log(coreName, string.format(L["made %d members starters"], n))
                    BuildSettings(coreName)
                end)
                barBtn(L["Remove selected"], 120, function()
                    GuildOS:ShowDialog("GUILDOS_CORE_DELETE", string.format(L["Remove %d members from \"%s\"?"], nSel, coreName), nil, {
                        run = function()
                            local n = 0
                            for k in pairs(S.sel) do CM:RemoveMember(k, coreName); n = n + 1 end
                            S.sel = {}
                            H.log(coreName, string.format(L["removed %d members"], n))
                            CM:BroadcastRoster(coreName)
                            BuildSettings(coreName)
                        end,
                    })
                end, true)
            end
            barBtn(L["Clear"], 60, function() S.sel = {}; BuildSettings(coreName) end)
            y = y - 32
        end

        -- The table's header row: a solid band between two gold rules, the sortable titles as buttons.
        local head = track(CreateFrame("Frame", nil, rightContent))
        head:SetPoint("TOPLEFT", 0, y)
        head:SetPoint("TOPRIGHT", 0, y)
        head:SetHeight(22)
        do
            local band = head:CreateTexture(nil, "BACKGROUND"); band:SetAllPoints(); band:SetColorTexture(0.13, 0.09, 0.05, 0.95)
            local top = head:CreateTexture(nil, "ARTWORK"); top:SetColorTexture(0.80, 0.62, 0.30, 0.8)
            top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
            local bot = head:CreateTexture(nil, "ARTWORK"); bot:SetColorTexture(0.80, 0.62, 0.30, 0.8)
            bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(1)
        end
        for _, col in ipairs(spec) do
            local cc = at(col.key)
            if cc.shown and col.key == "chk" then
                local all = CreateFrame("CheckButton", nil, head, "UICheckButtonTemplate")
                all:SetSize(18, 18); all:SetPoint("LEFT", cc.x + 2, 0)
                all:SetChecked(nSel > 0 and nSel == #sortedMbrs)
                all:SetScript("OnClick", function(self)
                    S.sel = {}
                    if self:GetChecked() then for k in pairs(members) do S.sel[k] = true end end
                    BuildSettings(coreName)
                end)
            elseif cc.shown and TITLES[col.key] ~= "" then
                local b = CreateFrame("Button", nil, head)
                b:SetPoint("LEFT", cc.x + 2, 0); b:SetSize(math.max(20, cc.w - 2), 20)
                local label = nice(TITLES[col.key])
                if S.sortKey == col.key then label = label .. (S.sortDir > 0 and " ^" or " v") end
                local h = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                h:SetPoint("LEFT", 2, 0); h:SetText(label); h:SetTextColor(0.95, 0.80, 0.50)
                serif(h, 15, "serifBold", { 0.95, 0.80, 0.50 })
                if SORTABLE[col.key] then
                    b:SetScript("OnClick", function()
                        if S.sortKey == col.key then
                            if S.sortDir > 0 then S.sortDir = -1 else S.sortKey, S.sortDir = nil, 1 end
                        else S.sortKey, S.sortDir = col.key, 1 end
                        BuildSettings(coreName)
                    end)
                    b:SetScript("OnEnter", function() h:SetTextColor(1, 0.95, 0.75) end)
                    b:SetScript("OnLeave", function() h:SetTextColor(0.95, 0.80, 0.50) end)
                else
                    b:EnableMouse(false)
                end
            end
        end
        y = y - 24

        local function cell(key, text, r, g, b)
            local c = at(key)
            if not (c and c.shown) then return nil end
            local fs = MakeLabel(rightContent, text, 11, r, g, b)
            fs:SetPoint("TOPLEFT", c.x + 4, y - 4)
            fs:SetWidth(math.max(1, c.w - 6))
            fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
            return fs
        end

        if #sortedMbrs == 0 then
            if artOn() then
                -- The empty list sits in a framed well, as the mockup's.
                local box = track(CreateFrame("Frame", nil, rightContent, "BackdropTemplate"))
                box:SetPoint("TOPLEFT", 0, y - 2); box:SetPoint("TOPRIGHT", 0, y - 2); box:SetHeight(26)
                pcall(function()
                    box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
                    box:SetBackdropColor(0.02, 0.05, 0.09, 0.85)
                    box:SetBackdropBorderColor(0.60, 0.46, 0.26, 0.7)
                end)
                local emL = MakeLabel(box, L["No members yet. Add someone from the guild below."], 11, 0.93, 0.90, 0.83)
                emL:SetPoint("CENTER", 0, 0)
                y = y - 30
            else
                local emL = MakeLabel(rightContent, L["No members yet. Add someone from the guild below."], 11, C.label.r, C.label.g, C.label.b)
                emL:SetPoint("TOPLEFT", 4, y - 4)
                y = y - 20
            end
        end
        local ICONS = "Interface\\WorldStateFrame\\Icons-Classes"
        for i, entry in ipairs(sortedMbrs) do
            local m, mk, g, ex = entry.m, entry.key, entry.g, entry.ex
            local bench = m.status == "bench"
            -- The row's band hangs by both top corners: a width read at build time is 0 on a hidden tab.
            local bg = rightContent:CreateTexture(nil, "BACKGROUND")
            bg:SetTexture(WHITE)
            bg:SetPoint("TOPLEFT", 0, y)
            bg:SetPoint("TOPRIGHT", 0, y)
            bg:SetHeight(ROW_H)
            local band = (i % 2 == 1) and C.row1 or C.row2
            bg:SetVertexColor(band.r, band.g, band.b, band.a or 0.4)
            local rowY = y

            -- The checkbox.
            local cc = at("chk")
            if cc and cc.shown then
                local cb = track(CreateFrame("CheckButton", nil, rightContent, "UICheckButtonTemplate"))
                cb:SetSize(18, 18); cb:SetPoint("TOPLEFT", cc.x + 2, rowY - 2)
                cb:SetChecked(S.sel[mk] and true or false)
                cb:SetScript("OnClick", function(self)
                    S.sel[mk] = self:GetChecked() and true or nil
                    BuildSettings(coreName)
                end)
            end

            -- The name: online dot, class icon, class-coloured name, and "3d" if away.
            local nc = at("name")
            local cls = (m.class or "WARRIOR"):upper()
            local cr, cg, cb2 = GuildOS:GetClassColor(cls)
            local nameHit = track(CreateFrame("Frame", nil, rightContent))
            nameHit:SetPoint("TOPLEFT", nc.x, rowY); nameHit:SetSize(nc.w, ROW_H)
            nameHit:EnableMouse(true)
            local dot = nameHit:CreateTexture(nil, "OVERLAY"); dot:SetSize(7, 7); dot:SetPoint("LEFT", 3, 0)
            dot:SetTexture(WHITE)
            local isOn = g and g.online
            if isOn then dot:SetVertexColor(0.30, 0.90, 0.40) else dot:SetVertexColor(0.45, 0.45, 0.45) end
            local ic = nameHit:CreateTexture(nil, "OVERLAY"); ic:SetSize(15, 15); ic:SetPoint("LEFT", 14, 0)
            local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
            if tc then ic:SetTexture(ICONS); ic:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) else ic:Hide() end
            local nameFS = nameHit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nameFS:SetPoint("LEFT", 33, 0); nameFS:SetPoint("RIGHT", nameHit, "RIGHT", isOn and -2 or -26, 0)
            nameFS:SetJustifyH("LEFT"); nameFS:SetText(m.name or mk); nameFS:SetTextColor(cr, cg, cb2)
            if nameFS.SetWordWrap then nameFS:SetWordWrap(false) end
            serif(nameFS, 14, "serif", { cr, cg, cb2 })
            if bench or not isOn then nameFS:SetAlpha(isOn and 0.7 or 0.6) end
            local offTxt
            if g and not isOn and g.daysOff then
                offTxt = g.daysOff < 1 and L["today"] or string.format(L["%dd"], math.floor(g.daysOff))
                local o = nameHit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                o:SetPoint("RIGHT", -2, 0); o:SetText(offTxt)
            end
            local others, same = H.others(CM, mk, coreName)
            nameHit:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(m.name or mk, cr, cg, cb2)
                GameTooltip:AddLine((CM.ROLE_LABELS[m.role or "rdps"] or "") .. (ex.spec and (" \194\183 " .. ex.spec) or ""), 0.85, 0.85, 0.85)
                if ex.ilvl then GameTooltip:AddLine(string.format(L["Item level %d"], math.floor(ex.ilvl + 0.5)), 0.85, 0.85, 0.85) end
                if isOn then GameTooltip:AddLine(L["Online"], 0.3, 0.9, 0.4)
                elseif g and g.daysOff then GameTooltip:AddLine(string.format(L["Last seen %s ago"], g.daysOff < 1 and L["today"] or string.format(L["%d days"], math.floor(g.daysOff))), 0.7, 0.7, 0.7)
                else GameTooltip:AddLine(L["Offline"], 0.7, 0.7, 0.7) end
                if #others > 0 then GameTooltip:AddLine(string.format(L["Also on: %s"], table.concat(others, ", ")), 0.95, 0.75, 0.35, true) end
                GameTooltip:Show()
            end)
            nameHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
            -- The role: a dropdown for whoever may change it (a Discord core's people too, #135).
            local rc = at("role")
            if isRL and rc.shown then
                local dd = track(CreateDropdown(rightContent, math.max(90, rc.w - 6), 20))
                dd:SetPoint("TOPLEFT", rc.x, y - 1)
                dd:SetOptions(roleOptions())
                dd:SetValue(m.role or "rdps")
                dd.memberKey = mk
                dd.onSelect = function(_, role)
                    local was = CM.ROLE_LABELS[m.role or "rdps"] or "?"
                    CM:SetMemberRole(mk, role, coreName)
                    H.log(coreName, string.format(L["%s: %s to %s"], m.name or mk, was, CM.ROLE_LABELS[role] or role))
                    BuildSettings(coreName)
                end
            else
                local col = CM.ROLE_COLORS[m.role or "rdps"] or C.text
                cell("role", CM.ROLE_LABELS[m.role or "rdps"] or "?", col.r, col.g, col.b)
            end
            cell("spec", ex.spec or "-", C.textSoft.r, C.textSoft.g, C.textSoft.b)
            cell("place", bench and L["Reserve"] or L["Starter"], C.textSoft.r, C.textSoft.g, C.textSoft.b)
            cell("ilvl", ex.ilvl and tostring(math.floor(ex.ilvl + 0.5)) or "-", C.textSoft.r, C.textSoft.g, C.textSoft.b)
            cell("origin", (fromDiscord and m.src == "discord") and L["Discord"] or L["in game"], C.labelDim.r, C.labelDim.g, C.labelDim.b)

            -- Attendance: the last four raids as pips, and the share over them all.
            local pres = entry.pres
            local pc = (not pres and C.labelDim) or (pres >= 80 and C.ok) or (pres >= 60 and C.warn) or C.danger
            local ac2 = at("pres")
            if ac2 and ac2.shown then
                local hit = track(CreateFrame("Frame", nil, rightContent))
                hit:SetPoint("TOPLEFT", ac2.x + 2, rowY); hit:SetSize(ac2.w, ROW_H); hit:EnableMouse(true)
                local pipsSeen = {}
                for pi = 1, 4 do
                    local s = sessions[pi]
                    local t = hit:CreateTexture(nil, "OVERLAY"); t:SetSize(7, 12); t:SetPoint("LEFT", (pi - 1) * 9 + 2, 0); t:SetTexture(WHITE)
                    local state = "none"
                    if s and s.data and s.data.players then state = s.data.players[mk] and "yes" or "no" end
                    pipsSeen[pi] = state
                    if state == "yes" then t:SetVertexColor(0.35, 0.85, 0.45) elseif state == "no" then t:SetVertexColor(0.85, 0.30, 0.28) else t:SetVertexColor(0.30, 0.30, 0.30) end
                end
                local pf = hit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                pf:SetPoint("LEFT", 44, 0); pf:SetText(pres and (pres .. "%") or "-"); pf:SetTextColor(pc.r, pc.g, pc.b)
                hit:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(L["Attendance"], 0.95, 0.80, 0.50)
                    GameTooltip:AddLine(pres and string.format(L["%d%% of this core's raids"], pres) or L["No raids counted yet."], 0.85, 0.85, 0.85)
                    local words = {}
                    for pi = 1, 4 do
                        if pipsSeen[pi] ~= "none" then words[#words + 1] = pipsSeen[pi] == "yes" and L["came"] or L["missed"] end
                    end
                    if #words > 0 then GameTooltip:AddLine(string.format(L["Last raids (old to new): %s"], table.concat(words, ", ")), 0.8, 0.8, 0.8, true) end
                    GameTooltip:Show()
                end)
                hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end

            -- The row's menu.
            local ac = at("acts")
            if ac and ac.shown then
                local more = track(CreateButton(rightContent, "...", 28, 18))
                more:SetPoint("TOPLEFT", ac.x, y - 2)
                more:SetScript("OnClick", function(self)
                    local items = {}
                    items[#items + 1] = { L["Whisper"], function() H.whisper(m.name or mk) end }
                    if g and g.online and not H.inGroup(m.name or "") then
                        items[#items + 1] = { L["Invite to group"], function() H.invite(g.full) end }
                    end
                    if isRL and not fromDiscord then
                        items[#items + 1] = { bench and L["Make starter"] or L["Move to reserve"], function()
                            CM:SetMemberBench(mk, not bench, coreName)
                            H.log(coreName, string.format(bench and L["%s made a starter"] or L["%s moved to the reserve"], m.name or mk))
                            BuildSettings(coreName)
                        end }
                        items[#items + 1] = { L["Remove from core"], function()
                            GuildOS:ShowDialog("GUILDOS_CORE_DELETE", string.format(L["Remove %s from \"%s\"?"], m.name or mk, coreName), nil, {
                                run = function()
                                    CM:RemoveMember(mk, coreName)
                                    S.sel[mk] = nil
                                    H.log(coreName, string.format(L["%s removed"], m.name or mk))
                                    CM:BroadcastRoster(coreName)
                                    BuildSettings(coreName)
                                end,
                            })
                        end, color = { 0.98, 0.52, 0.44 } }
                    end
                    H.menu(self, items)
                end)
            end
            y = y - ROW_H
        end
        -- Who is on the Discord core with no character the site can name: the people to chase (#138).
        local waiting = fromDiscord and GuildOS.db.cores[coreName].discordWaiting
        for _, name in ipairs(waiting or {}) do
            cell("name", name, C.labelDim.r, C.labelDim.g, C.labelDim.b)
            cell("role", L["waiting for a character"], C.labelDim.r, C.labelDim.g, C.labelDim.b)
            cell("origin", L["no site account"], C.labelDim.r, C.labelDim.g, C.labelDim.b)
            y = y - ROW_H
        end
        y = y - 8

        -- The night's guests (issue #340): apart from the members, out of the composition. Each one
        -- leaves when the raid session ends, unless marked to stay.
        local guests = CM:GetGuests(coreName)
        local takesGuests = CM:TakesGuests(coreName)
        local guestList = {}
        for k, g in pairs(guests) do guestList[#guestList + 1] = { key = k, g = g } end
        table.sort(guestList, function(a, b) return (a.g.name or a.key) < (b.g.name or b.key) end)
        if takesGuests or #guestList > 0 then
            y = MakeSectionHeader(rightContent, string.format(L["Guests of the night (%d)"], #guestList), y)
            for _, entry in ipairs(guestList) do
                local g, gk = entry.g, entry.key
                local cr, cg, cb = GuildOS:GetClassColor(g.class or "WARRIOR")
                local gLbl = MakeLabel(rightContent, string.format("%s \194\183 %s \194\183 %s", g.name or gk,
                    CM.ROLE_LABELS[g.role] or "?", g.stay and L["stays"] or L["leaves when the raid ends"]), 11, cr, cg, cb)
                gLbl:SetPoint("TOPLEFT", 0, y - 4)
                if isRL then
                    local gStay = track(CreateButton(rightContent, g.stay and L["tonight only"] or L["keep"], 90, 18))
                    gStay:SetPoint("TOPRIGHT", rightContent, "TOPRIGHT", -64, y - 2)
                    gStay:SetScript("OnClick", function() CM:SetGuestStay(gk, coreName, not g.stay); BuildSettings(coreName) end)
                    local gRem = track(CreateButton(rightContent, L["Remove"], 60, 18))
                    gRem:SetPoint("LEFT", gStay, "RIGHT", 4, 0)
                    UI:SetButtonVariant(gRem, "danger"); dangerFace(gRem)
                    gRem:SetScript("OnClick", function() CM:RemoveGuest(gk, coreName); BuildSettings(coreName) end)
                end
                y = y - ROW_H
            end
            if #guestList == 0 then
                local noG = MakeLabel(rightContent, L["No guests tonight."], 11, C.label.r, C.label.g, C.label.b)
                noG:SetPoint("TOPLEFT", 0, y - 2)
                y = y - 18
            end
            y = y - 6
        end

        -- Who could fill the open roles: online first, then those free of other cores, then by item level.
        -- 1.51.64: filter by the days and the time of day people said they can raid on the raid sign-up.
        if isRL and not fromDiscord and (open.total > 0 or open.tank + open.healer + open.mdps + open.rdps > 0) then
            local gd2 = H.guild()
            local RSg = GuildOS.RaidSignup
            local signByName = {}
            if RSg and RSg.List then
                local okL, list = pcall(RSg.List, RSg)
                for _, e in ipairs(okL and list or {}) do signByName[(e.name or ""):lower()] = e end
            end
            local function nSet(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
            local dayOn, timeOn = nSet(S.sugDays) > 0, nSet(S.sugTimes) > 0
            local filtering = dayOn or timeOn
            -- Whether a sign-up fits the picked days and times (any picked day, and any picked time).
            local function fits(e)
                if not e then return false end
                if dayOn then
                    local ok = false
                    for i in pairs(S.sugDays) do if RSg:HasBit(e.days, i) then ok = true break end end
                    if not ok then return false end
                end
                if timeOn then
                    local ok = false
                    for i in pairs(S.sugTimes) do if RSg:HasBit(e.times, i) then ok = true break end end
                    if not ok then return false end
                end
                return true
            end
            local cands = {}
            for k, gmm in pairs(gd2.byKey) do
                if not members[k] and not guests[k] then
                    local can = CM.CLASS_ROLES[gmm.class]
                    local role
                    if can then
                        for _, r2 in ipairs({ "tank", "healer", "mdps", "rdps" }) do
                            if (open[r2] or 0) > 0 and can[r2] then role = r2 break end
                        end
                    end
                    local ex = H.extra(k)
                    local sign = signByName[(gmm.name or ""):lower()]
                    -- Their sign-up's own role comes first when that role is open.
                    if sign and sign.role and (open[sign.role] or 0) > 0 and can and can[sign.role] then role = sign.role end
                    local pass = role and ((gmm.online or ex.ilvl) or (filtering and sign))
                    if pass and filtering and not fits(sign) then pass = false end
                    if pass then
                        local all, clash = H.others(CM, k, coreName)
                        cands[#cands + 1] = { key = k, g = gmm, role = role, ex = ex, all = all, clash = clash, sign = sign }
                    end
                end
            end
            table.sort(cands, function(a, b)
                if a.g.online ~= b.g.online then return a.g.online end
                if (#a.all == 0) ~= (#b.all == 0) then return #a.all == 0 end
                local ia, ib = a.ex.ilvl or 0, b.ex.ilvl or 0
                if ia ~= ib then return ia > ib end
                return a.g.name < b.g.name
            end)
            y = MakeSectionHeader(rightContent, L["Suggested for the open slots"], y)
            -- The filter: days, then the time of day. Click to pick; nothing picked means everybody.
            if RSg and RSg.DAYS then
                local function toggleRow(labels, set, x0, w, gapX)
                    local x = x0
                    for i, name in ipairs(labels) do
                        local on = set[i] and true or false
                        local tb = track(CreateButton(rightContent, name, w, 20))
                        tb:SetPoint("TOPLEFT", x, y)
                        if tb.label then
                            if on then tb.label:SetTextColor(1, 0.82, 0.3) else tb.label:SetTextColor(0.62, 0.62, 0.62) end
                        end
                        if on then UI:SetButtonVariant(tb, "primary") end
                        tb:SetScript("OnClick", function()
                            if set[i] then set[i] = nil else set[i] = true end
                            BuildSettings(coreName)
                        end)
                        x = x + w + gapX
                    end
                    return x
                end
                local dl = MakeLabel(rightContent, L["Days"], 11, C.label.r, C.label.g, C.label.b)
                dl:SetPoint("TOPLEFT", 0, y - 4)
                toggleRow(RSg.DAYS, S.sugDays, 50, 46, 4)
                y = y - 26
                local tl = MakeLabel(rightContent, L["Time"], 11, C.label.r, C.label.g, C.label.b)
                tl:SetPoint("TOPLEFT", 0, y - 4)
                local xe = toggleRow({ "Morning", "Afternoon", "Evening", "Late night" }, S.sugTimes, 50, 84, 4)
                if filtering then
                    local clr = track(CreateButton(rightContent, L["Clear"], 56, 20))
                    clr:SetPoint("TOPLEFT", xe + 6, y)
                    clr:SetScript("OnClick", function() S.sugDays, S.sugTimes = {}, {}; BuildSettings(coreName) end)
                end
                y = y - 26
                if filtering then
                    local hint = MakeLabel(rightContent, L["Only people who signed up for raids with a matching day and time are shown (Eastern)."], 10, C.label.r, C.label.g, C.label.b)
                    hint:SetPoint("TOPLEFT", 0, y - 2)
                    y = y - 18
                end
            end
            if #cands == 0 then
                local none = MakeLabel(rightContent, filtering and L["Nobody who signed up fits those days and times."] or L["Nobody to suggest right now."], 11, C.label.r, C.label.g, C.label.b)
                none:SetPoint("TOPLEFT", 0, y - 2)
                y = y - 20
            end
            if #cands > 0 then
                for ci = 1, math.min(filtering and 10 or 5, #cands) do
                    local cd = cands[ci]
                    local cr, cg, cb = GuildOS:GetClassColor(cd.g.class)
                    local dotx = rightContent:CreateTexture(nil, "OVERLAY"); dotx:SetSize(7, 7); dotx:SetTexture(WHITE)
                    dotx:SetPoint("TOPLEFT", 3, y - 8)
                    if cd.g.online then dotx:SetVertexColor(0.30, 0.90, 0.40) else dotx:SetVertexColor(0.45, 0.45, 0.45) end
                    local nm = MakeLabel(rightContent, cd.g.name, 12, cr, cg, cb)
                    nm:SetPoint("TOPLEFT", 16, y - 3)
                    local rcol = CM.ROLE_COLORS[cd.role]
                    local rl = MakeLabel(rightContent, CM.ROLE_LABELS[cd.role] or cd.role, 11, rcol.r, rcol.g, rcol.b)
                    rl:SetPoint("TOPLEFT", 150, y - 4)
                    local info = {}
                    if cd.ex.ilvl then info[#info + 1] = string.format(L["ilvl %d"], math.floor(cd.ex.ilvl + 0.5)) end
                    if cd.sign and RSg then
                        info[#info + 1] = RSg:DaysText(cd.sign.days) .. " " .. RSg:TimesText(cd.sign.times)
                    end
                    if #cd.clash > 0 then info[#info + 1] = string.format(L["also on %s"], cd.clash[1])
                    elseif #cd.all > 0 then info[#info + 1] = string.format(L["also on %s"], cd.all[1]) end
                    local il = MakeLabel(rightContent, table.concat(info, "  \194\183  "), 11, #cd.clash > 0 and 0.85 or C.textSoft.r, #cd.clash > 0 and 0.64 or C.textSoft.g, #cd.clash > 0 and 0.25 or C.textSoft.b)
                    il:SetPoint("TOPLEFT", 220, y - 4)
                    il:SetPoint("RIGHT", rightContent, "RIGHT", -68, 0)
                    local ab = track(CreateButton(rightContent, L["Add"], 60, 20))
                    ab:SetPoint("TOPRIGHT", rightContent, "TOPRIGHT", 0, y - 1)
                    ab:SetScript("OnClick", function()
                        local added, why = CM:AddToRoster(cd.key, { name = cd.g.name, class = cd.g.class, role = cd.role }, coreName)
                        if not added then SetStatus(why or L["Core not found."], C.red); return end
                        H.log(coreName, string.format(L["%s added as %s"], cd.g.name, CM.ROLE_LABELS[cd.role] or "?"))
                        if #cd.clash > 0 then SetStatus(string.format(L["%s is also on %s, a core of the same size."], cd.g.name, table.concat(cd.clash, ", ")), C.warn) end
                        BuildSettings(coreName)
                    end)
                    y = y - 24
                end
                y = y - 4
            end
        end

        -- Add: from the guild (a member, or on a Discord core of a linked guild a guest of the night,
        -- #340), and a pug from outside it by name.
        if isRL and (takesGuests or not fromDiscord) then
            local guildMembers, byFull = {}, {}
            for gi = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
                local gname, _, _, _, _, _, _, _, gonline, _, gclass = GetGuildRosterInfo(gi)
                if gname then
                    local gm = { name = gname:match("^([^%-]+)") or gname, full = gname, class = gclass or "WARRIOR", online = gonline }
                    guildMembers[#guildMembers + 1] = gm
                    byFull[gname] = gm
                end
            end
            table.sort(guildMembers, function(a, b)
                if a.online ~= b.online then return a.online and not b.online end
                return a.name < b.name
            end)
            local picks, pickedFull = {}, nil
            for _, gm in ipairs(guildMembers) do
                local key = GuildOS:KeyOfRosterName(gm.full)
                if key == addGMKey then pickedFull = gm.full end
                if not members[key] and not guests[key] then
                    local cr, cg, cb = GuildOS:GetClassColor(gm.class)
                    local _, clash = H.others(CM, key, coreName)
                    picks[#picks + 1] = { value = gm.full, text = gm.name .. (gm.online and "" or (" \194\183 " .. L["offline"]))
                        .. (#clash > 0 and (" \194\183 " .. string.format(L["also on %s"], clash[1])) or ""),
                        color = { r = cr, g = cg, b = cb } }
                end
            end
            y = MakeSectionHeader(rightContent, takesGuests and L["INVITE FROM THE GUILD OR THE GROUP"] or L["ADD FROM THE GUILD"], y)
            local gmPick = track(CreateDropdown(rightContent, 190, 22))
            gmPick:SetPoint("TOPLEFT", 0, y)
            gmPick:SetPlaceholder(L["Select player..."])
            gmPick:SetOptions(picks)
            gmPick:SetValue(pickedFull)
            gmPick.isMemberPicker = true
            local roleDD = track(CreateDropdown(rightContent, 110, 22))
            roleDD:SetPoint("LEFT", gmPick, "RIGHT", 6, 0)
            roleDD:SetOptions(roleOptions())
            roleDD:SetValue(addGMRole or "rdps")
            roleDD.onSelect = function(_, role) addGMRole = role end
            gmPick.onSelect = function(_, full)
                local captureGM = byFull[full]
                if not captureGM then return end
                addGMName  = captureGM.name
                addGMKey   = GuildOS:KeyOfRosterName(captureGM.full)
                addGMClass = captureGM.class
                addGMRole  = InferRole(captureGM.class, addGMKey)
                roleDD:SetValue(addGMRole)
            end
            local addBtn = track(CreateButton(rightContent, takesGuests and L["Invite"] or L["Add"], 70, 22))
            addBtn:SetPoint("LEFT", roleDD, "RIGHT", 6, 0)
            addBtn:SetScript("OnClick", function()
                if not addGMName then SetStatus(L["Select a player first."], C.red); return end
                local k = addGMKey or GuildOS:GetPlayerKey(addGMName, GetRealmName())
                local added, why = CM:AddToRoster(k, {
                    name  = addGMName,
                    class = addGMClass,
                    role  = addGMRole or InferRole(addGMClass or "WARRIOR", k),
                }, coreName)
                if not added then SetStatus(why or L["Core not found."], C.red)
                else
                    local _, clash = H.others(CM, k, coreName)
                    H.log(coreName, string.format(L["%s added as %s"], addGMName, CM.ROLE_LABELS[addGMRole or "rdps"] or "?"))
                    if #clash > 0 then SetStatus(string.format(L["%s is also on %s, a core of the same size."], addGMName, table.concat(clash, ", ")), C.warn) end
                end
                addGMName, addGMClass, addGMRole, addGMKey = nil, nil, nil, nil
                BuildSettings(coreName)
            end)
            y = y - 30
            -- Or type a name: the guild members who match it show as you type (names that start with it
            -- first), and a click or Enter picks one just as the list above does.
            local typeIn = track(MakeInput(rightContent, 190, false, L["Type a name..."]))
            typeIn:SetPoint("TOPLEFT", 0, y)
            local SUGG_N = 8
            local sugg = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
            sugg:SetFrameStrata("TOOLTIP"); sugg:SetWidth(190); sugg:Hide()
            sugg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            sugg:SetBackdropColor(0.03, 0.05, 0.09, 0.98); sugg:SetBackdropBorderColor(0.75, 0.58, 0.32, 0.8)
            local matches, suggRows = {}, {}
            local function chooseMember(gm)
                addGMName  = gm.name
                addGMKey   = GuildOS:KeyOfRosterName(gm.full)
                addGMClass = gm.class
                addGMRole  = InferRole(gm.class, addGMKey)
                roleDD:SetValue(addGMRole)
                gmPick:SetValue(gm.full)
                typeIn:SetText(gm.name)
                sugg:Hide()
                typeIn:ClearFocus()
            end
            for i = 1, SUGG_N do
                local r = CreateFrame("Button", nil, sugg)
                r:SetHeight(20); r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 20); r:SetPoint("TOPRIGHT", -3, -3 - (i - 1) * 20)
                local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.9, 0.6, 0.15)
                r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.text:SetPoint("LEFT", 6, 0); r.text:SetJustifyH("LEFT")
                r:SetScript("OnClick", function(self) if self.gm then chooseMember(self.gm) end end)
                suggRows[i] = r
            end
            local function refreshSugg()
                local q = strtrim(typeIn:GetText() or ""):lower()
                matches = {}
                if q ~= "" then
                    local starts, inside = {}, {}
                    for _, pk in ipairs(picks) do
                        local gm = byFull[pk.value]
                        if gm then
                            local nm = gm.name:lower()
                            if nm:sub(1, #q) == q then starts[#starts + 1] = gm
                            elseif nm:find(q, 1, true) then inside[#inside + 1] = gm end
                        end
                    end
                    for _, gm in ipairs(starts) do matches[#matches + 1] = gm end
                    for _, gm in ipairs(inside) do matches[#matches + 1] = gm end
                end
                local n = math.min(SUGG_N, #matches)
                for i, r in ipairs(suggRows) do
                    local gm = matches[i]
                    if gm and i <= n then
                        local cr, cg, cb = GuildOS:GetClassColor(gm.class)
                        local _, clash = H.others(CM, GuildOS:KeyOfRosterName(gm.full), coreName)
                        r.gm = gm; r.text:SetText(gm.name .. (gm.online and "" or ("  |cff8f8a80" .. L["offline"] .. "|r"))
                            .. (#clash > 0 and ("  |cffd9a441" .. string.format(L["also on %s"], clash[1]) .. "|r") or ""))
                        r.text:SetTextColor(cr, cg, cb); r:Show()
                    else r.gm = nil; r:Hide() end
                end
                if n > 0 and typeIn:HasFocus() then
                    sugg:ClearAllPoints(); sugg:SetPoint("TOPLEFT", typeIn, "BOTTOMLEFT", 0, -2)
                    sugg:SetHeight(6 + n * 20); sugg:Show()
                else sugg:Hide() end
            end
            typeIn:HookScript("OnTextChanged", function(_, user) if user then refreshSugg() end end)
            typeIn:HookScript("OnEditFocusGained", refreshSugg)
            typeIn:HookScript("OnEditFocusLost", function() if C_Timer and C_Timer.After then C_Timer.After(0.2, function() sugg:Hide() end) else sugg:Hide() end end)
            typeIn:HookScript("OnEscapePressed", function() sugg:Hide() end)
            typeIn:HookScript("OnEnterPressed", function(self)
                local q = strtrim(self:GetText() or ""):lower()
                local pick
                for _, gm in ipairs(matches) do if gm.name:lower() == q then pick = gm break end end
                pick = pick or matches[1]
                if pick then chooseMember(pick) else SetStatus(L["No guild member matches that."], C.red) end
            end)
            typeIn:HookScript("OnHide", function() sugg:Hide() end)
            y = y - 30
            -- A pug from outside the guild, by name (#340).
            if takesGuests then
                local nameIn = track(MakeInput(rightContent, 190, false, L["Guest's name"]))
                nameIn:SetPoint("TOPLEFT", 0, y)
                local byName = track(CreateButton(rightContent, L["Add guest"], 90, 22))
                byName:SetPoint("LEFT", nameIn, "RIGHT", 6, 0)
                byName:SetScript("OnClick", function()
                    local ok, why = CM:AddGuestByName(nameIn:GetText(), addGMRole, coreName)
                    if not ok then SetStatus(why or L["Core not found."], C.red); return end
                    BuildSettings(coreName)
                end)
                y = y - 30
            end
        end

        -- Copy the members of another core into this one.
        if isRL and not fromDiscord then
            local names = {}
            for _, nm in ipairs(CM:GetSortedNames()) do
                if nm ~= coreName then names[#names + 1] = { value = nm, text = nm } end
            end
            if #names > 0 then
                y = MakeSectionHeader(rightContent, L["Copy from another core"], y)
                local cpDD = track(CreateDropdown(rightContent, 190, 22))
                cpDD:SetPoint("TOPLEFT", 0, y)
                cpDD:SetPlaceholder(L["Pick a core..."])
                cpDD:SetOptions(names)
                local cpBtn = track(CreateButton(rightContent, L["Copy members"], 110, 22))
                cpBtn:SetPoint("LEFT", cpDD, "RIGHT", 6, 0)
                local src
                cpDD.onSelect = function(_, v) src = v end
                cpBtn:SetScript("OnClick", function()
                    if not src then SetStatus(L["Pick a core to copy from."], C.red); return end
                    local n = 0
                    for k, m in pairs(CM:GetMembers(src)) do
                        if not members[k] then
                            local okAdd = CM:AddToRoster(k, { name = m.name, class = m.class, role = m.role }, coreName)
                            if okAdd then n = n + 1 end
                        end
                    end
                    H.log(coreName, string.format(L["copied %d members from %s"], n, src))
                    SetStatus(string.format(L["Copied %d members from %s."], n, src), n > 0 and C.online or C.textSoft)
                    CM:BroadcastRoster(coreName)
                    BuildSettings(coreName)
                end)
                y = y - 30
            end
        end

        -- Recent changes: who did what, and when.
        do
            local entries = H.db().log[coreName] or {}
            y = MakeSectionHeader(rightContent, L["Recent changes"], y)
            if #entries == 0 then
                local none = MakeLabel(rightContent, L["Nothing changed here yet."], 11, C.label.r, C.label.g, C.label.b)
                none:SetPoint("TOPLEFT", 0, y)
                y = y - 18
            else
                for li = #entries, math.max(1, #entries - 7), -1 do
                    local e = entries[li]
                    local line = MakeLabel(rightContent, string.format("%s  \194\183  %s: %s", GuildOS:TimeAgo(e.ts) or "", e.who or "?", e.text or ""), 11)
                    line:SetPoint("TOPLEFT", 0, y)
                    line:SetWidth(W); line:SetJustifyH("LEFT")
                    if line.SetWordWrap then line:SetWordWrap(false) end
                    y = y - 16
                end
            end
            y = y - 6
        end

        -- What is the Discord's to decide, said once under the roster (#339).
        if fromDiscord then
            local note = MakeLabel(rightContent, L["Who joins and leaves the core is decided on Discord. Here you change the role and invite for the night."], 11)
            note:SetPoint("TOPLEFT", 0, y - 2)
            note:SetWidth(W)
            note:SetJustifyH("LEFT")
            if note.SetWordWrap then note:SetWordWrap(true) end
            y = y - 30
        end
        return y
    end

    ----------------------------------------------------------------
    -- The requests: who asked for a place
    ----------------------------------------------------------------
    local function BuildRequests(coreName, y, track)
        local CM = GuildOS.CoreManager
        local isRL   = CM:IsRaidLeader()
        local signups = CM:GetSignups(coreName)
        local suList = {}
        for k, su in pairs(signups) do suList[#suList + 1] = { key = k, su = su } end
        -- Newest first; alphabetical for entries without a timestamp
        table.sort(suList, function(a, b)
            local ta, tb = a.su.ts or 0, b.su.ts or 0
            if ta ~= tb then return ta > tb end
            return (a.su.name or "") < (b.su.name or "")
        end)
        y = MakeSectionHeader(rightContent, string.format(L["Pending Sign-ups (%d)"], #suList), y)
        local tipLbl = MakeLabel(rightContent,
            CM:IsFromDiscord(coreName) and L["The requests for a Discord core go to Discord: its leader answers there and the answer comes back here."]
            or L["Players apply in the Sign-up window or with: /outlawos signup <core> [role] [note]"], 11)
        tipLbl:SetPoint("TOPLEFT", 0, y)
        tipLbl:SetWidth(math.max(200, rightContent:GetWidth() or 0))
        tipLbl:SetJustifyH("LEFT")
        y = y - 20
        if #suList == 0 then
            local emL = MakeLabel(rightContent, L["No pending sign-ups."], 11)
            emL:SetPoint("TOPLEFT", 0, y)
            y = y - 20
        end
        local RL = CM.ROLE_LABELS
        for _, entry in ipairs(suList) do
            local su, sk = entry.su, entry.key
            local cr, cg, cb = GuildOS:GetClassColor(su.class or "WARRIOR")
            local nameLbl = MakeLabel(rightContent, string.format("%s \194\183 %s", su.name or sk, (RL and RL[su.role]) or su.role or "?"),
                12, cr, cg, cb)
            nameLbl:SetPoint("TOPLEFT", 0, y)
            if isRL then
                local accBtn = track(CreateButton(rightContent, L["Accept"], 70, 20))
                accBtn:SetPoint("TOPRIGHT", rightContent, "TOPRIGHT", 0, y + 3)
                local decBtn = track(CreateButton(rightContent, L["Decline"], 70, 20))
                decBtn:SetPoint("RIGHT", accBtn, "LEFT", -4, 0)
                UI:SetButtonVariant(decBtn, "danger"); dangerFace(decBtn)
                accBtn:SetScript("OnClick", function()
                    CM:AcceptSignup(sk, coreName)
                    H.log(coreName, string.format(L["%s accepted from the requests"], (su and su.name) or sk))
                    CM:BroadcastRoster(coreName)
                    activeRightTab = "roster"
                    BuildSettings(coreName)
                end)
                decBtn:SetScript("OnClick", function()
                    CM:DeclineSignup(sk, coreName)
                    BuildSettings(coreName)
                end)
            end
            y = y - 22
            local noteStr = (su.note and su.note ~= "") and su.note or ""
            local tsStr = su.ts and GuildOS:TimeAgo(su.ts) or ""
            local subLine = tsStr ~= "" and (noteStr ~= "" and (noteStr .. "  \194\183  " .. tsStr) or tsStr) or noteStr
            if subLine ~= "" then
                local noteLbl = MakeLabel(rightContent, subLine, 11, C.label.r, C.label.g, C.label.b)
                noteLbl:SetPoint("TOPLEFT", 12, y)
                y = y - 16
            end
        end
        return y
    end

    ----------------------------------------------------------------
    -- The rule: what the core plays, read as players read it, and the way to edit it (Loot window)
    ----------------------------------------------------------------
    local function BuildRule(coreName, y, track)
        local CM, LR = GuildOS.CoreManager, GuildOS.LootRule
        -- The core's loot rule and its settings are edited in the Loot window (issue #346): here,
        -- only what it plays and the way there.
        y = MakeSectionHeader(rightContent, L["Loot Rules"], y)
        y = -GuildOS:DrawLootPointer(rightContent, -y - 2, coreName, 0) - 4
        track(rightContent.lootPointer)
        if not LR then return y end
        local site = CM.LootRuleFromSite and CM:LootRuleFromSite(coreName)
        local d = LR:Describe(site or LR:For(coreName), GuildOS.LootMaster and GuildOS.LootMaster:LootSettings(coreName).rollDuration)
        local function line(text)
            local fs = MakeLabel(rightContent, text, 12, C.text.r, C.text.g, C.text.b)
            fs:SetPoint("TOPLEFT", 0, y)
            fs:SetWidth(math.max(200, rightContent:GetWidth() or 0))
            fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(true) end
            y = y - math.max(14, math.ceil(fs:GetStringHeight() or 14)) - 4
        end
        line(L["Who may ask."] .. " " .. d.who)
        line(L["How to ask."] .. " " .. d.how)
        line(L["Who takes it."] .. " " .. table.concat(d.order, " > "))
        if d.exceptions then line(L["Exceptions."] .. " " .. d.exceptions) end
        if site then line(L["This core's loot rule is set on guildos.me, which sends it with the raid's roster."]) end
        return y
    end

    ----------------------------------------------------------------
    -- Config (officers): the format, the Discord core, the penalties, the raid leaders' ranks
    ----------------------------------------------------------------
    local function BuildConfig(coreName, y, track)
        local CM = GuildOS.CoreManager
        local fromDiscord = CM:IsFromDiscord(coreName)
        local catalog = CM:DiscordCatalog()
        local penFields = {
            { key = "LATE",        label = L["Late (pts):"]         },
            { key = "LEFT_EARLY",  label = L["Left early (pts):"]   },
        }
        -- Consumables are checked only where the checker exists (TBC, ADR-0014; issue #184).
        if GuildOS.ConsumableChecker then
            penFields[#penFields + 1] = { key = "NO_CONSUMES", label = L["No consumables (pts):"] }
        end
        -- One label column for the whole form (#371): past its widest label, never before LABEL_MIN.
        local texts = { L["Raid format:"] }
        if #catalog > 0 then texts[#texts + 1] = L["Discord core:"] end
        for _, pf in ipairs(penFields) do texts[#texts + 1] = pf.label end
        local widths = {}
        for i, text in ipairs(texts) do
            local probe = MakeLabel(rightContent, text, 12)
            widths[i] = probe:GetStringWidth() or 0
            probe:Hide()
        end
        local col = UI.LabelColumn(widths, 0, LABEL_GAP, LABEL_MIN)
        -- A form's label: the left column, in the text colour.
        local function formLabel(text)
            local lbl = MakeLabel(rightContent, text, 12, C.text.r, C.text.g, C.text.b)
            lbl:SetPoint("TOPLEFT", 0, y - 4)
            return lbl
        end

        y = MakeSectionHeader(rightContent, L["General"], y)
        local curSize = CM:GetRaidSize(coreName)
        formLabel(L["Raid format:"])
        -- The Discord's size comes back at every import, so a core from the Discord only shows it (#135).
        if fromDiscord then
            local szText = MakeLabel(rightContent, string.format(L["%d-man"], curSize) .. "  \194\183  " .. L["Managed on Discord."], 12)
            szText:SetPoint("TOPLEFT", col, y - 4)
        else
            -- This game's formats: 10 and 25 on TBC, 10, 20 and 40 on Forever (issue #89).
            local sizes = CM:RaidSizes()
            local function pick(size)
                CM:SetRaidSize(coreName, size)
                BuildSettings(coreName)
            end
            if #sizes > 2 then
                local dd = track(CreateDropdown(rightContent, 110, 22))
                dd:SetPoint("TOPLEFT", col, y)
                local opts = {}
                for i, size in ipairs(sizes) do opts[i] = { value = size, text = string.format(L["%d-man"], size) } end
                dd:SetOptions(opts)
                dd:SetValue(curSize)
                dd.isSize = true
                dd.onSelect = function(_, size) pick(size) end
            else
                local x = col
                for _, size in ipairs(sizes) do
                    local b = track(CreateButton(rightContent, string.format(L["%d-man"], size), 70, 22))
                    b:SetPoint("TOPLEFT", x, y)
                    -- The format in force: the shared selection mark (#371).
                    UI:SetSelected(b, size == curSize)
                    b:SetScript("OnClick", function() pick(size) end)
                    x = x + b:GetWidth() + 4
                end
            end
        end
        y = y - 30

        -- The Discord core this one is (#138). A game core named apart from it ("Core 10 Alpha" for
        -- "10 Alpha") is linked by hand, and the import fills it from then on.
        if #catalog > 0 then
            formLabel(L["Discord core:"])
            local linked = GuildOS.db.cores[coreName].discordTag
            if linked then
                local shown = linked
                for _, c in ipairs(catalog) do
                    if c.tag == linked then shown = c.name end
                end
                local cur = MakeLabel(rightContent, shown, 12, C.text.r, C.text.g, C.text.b)
                cur:SetPoint("TOPLEFT", col, y - 4)
            else
                local dd = track(CreateDropdown(rightContent, 160, 22))
                dd:SetPoint("TOPLEFT", col, y)
                local opts = {}
                for i, c in ipairs(catalog) do opts[i] = { value = c.tag, text = c.name } end
                dd:SetOptions(opts)
                dd:SetValue(catalog[1].tag)
                dd.isDiscord = true
                local linkBtn = track(CreateButton(rightContent, L["Link"], 60, 22))
                linkBtn:SetPoint("LEFT", dd, "RIGHT", 6, 0)
                linkBtn:SetScript("OnClick", function()
                    CM:LinkDiscord(coreName, dd:GetValue())
                    BuildSettings(coreName)
                end)
            end
            y = y - 30
        end

        -- The attendance penalties: each saves on its own, and says when it is saved.
        y = MakeSectionHeader(rightContent, L["Attendance Penalties"], y)
        local pen = CM:GetPenalties(coreName)
        local function penSave(key, val)
            CM:SetPenalty(key, val, coreName)
            -- Rebuild from sessions so the new weights apply immediately
            if GuildOS.RaidTracker then
                GuildOS.RaidTracker:RebuildAttendanceFromSessions()
            end
        end
        for _, pf in ipairs(penFields) do
            formLabel(pf.label)
            local inp = track(MakeInput(rightContent, 50, true))
            inp:SetPoint("TOPLEFT", col, y)
            inp:SetText(tostring(pen[pf.key] or 10))
            inp.penaltyKey = pf.key
            local captureKey = pf.key
            track(UI:AttachSaveButton(inp, function(self)
                local v = tonumber(self:GetText()) or 10
                if v < 0 then v = 0 elseif v > 100 then v = 100 end
                self:SetText(tostring(v))
                penSave(captureKey, v)
            end, { state = true }))
            y = y - 28
        end
        local penNote = MakeLabel(rightContent, L["Penalty values take effect on the next attendance rebuild."], 11)
        penNote:SetPoint("TOPLEFT", 0, y)
        y = y - 24

        -- Raid Leader Ranks (who can manage core rosters)
        y = MakeSectionHeader(rightContent, L["Raid Leader Ranks"], y)
        local rlNote = MakeLabel(rightContent,
            L["Guild ranks below can add/remove members and accept sign-ups (officers always can)."], 11)
        rlNote:SetPoint("TOPLEFT", 0, y)
        rlNote:SetWidth(math.max(200, rightContent:GetWidth() or 0))
        rlNote:SetJustifyH("LEFT")
        y = y - 24
        local numRanks = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
        for ri = 1, numRanks do
            local rn = GuildControlGetRankName and GuildControlGetRankName(ri) or ("Rank " .. ri)
            if rn and rn ~= "" then
                -- Its box flush with the content's edge, as the labels above (#371).
                local rlCk = track(UI:CreateCheckbox(rightContent, rn, 14))
                rlCk:SetPoint("TOPLEFT", 0, y - 4)
                rlCk.checkbox:SetChecked(CM:IsLeaderRank(rn))
                local captureRank = rn
                rlCk.checkbox.onChanged = function(_, checked)
                    CM:SetRaidLeaderRank(captureRank, checked and true or false)
                    CM:ShareLeaderRanks(captureRank, checked and true or false)
                end
                y = y - 22
            end
        end
        return y
    end

    BuildSettings = function(coreName)
        ClearSettings()
        -- Reset add-member selection when switching to a different core
        if coreName ~= lastCoreBuilt then
            addGMName, addGMClass, addGMRole, addGMKey = nil, nil, nil, nil
        end
        if lastCoreBuilt ~= coreName then S.sel = {} end
        lastCoreBuilt = coreName
        local CM = GuildOS.CoreManager
        if not coreName or coreName == "" or not CM or not GuildOS.db.cores[coreName] then
            noCoreLbl:Show()
            rightContent:SetHeight(60)
            return
        end
        local function track(w) cfgWidgets[#cfgWidgets + 1] = w; return w end
        BuildHeader(coreName, track)
        BuildTabs(coreName, track)
        -- The sub-tab's first line is at the top of its scroll (GAP under the bar): a section title
        -- there is the screen's first, with no rule over it (#371).
        local y = 0
        if activeRightTab == "signups" then
            y = BuildRequests(coreName, y, track)
        elseif activeRightTab == "rule" then
            y = BuildRule(coreName, y, track)
        elseif activeRightTab == "config" then
            y = BuildConfig(coreName, y, track)
        else
            y = BuildRoster(coreName, y, track)
        end
        -- Resize content frame so scroll bar knows the full height
        rightContent:SetHeight(math.abs(y) + 20)
    end

    ----------------------------------------------------------------
    -- Core list rebuild
    ----------------------------------------------------------------
    RebuildList = function()
        local ART = artOn()
        local ROWH = ART and 50 or CORE_ROW_H
        for _, row in pairs(coreRows) do row:Hide() end
        coreRows = {}
        local CM = GuildOS.CoreManager
        if not CM then return end
        -- Each elenco with its groups under it (issue #352); a core with neither lists as always. The
        -- officers' own order first, those with open seats up when asked, and the filter's words.
        local tree = CM:SortedTree()
        local blocks, cur = {}, nil
        for _, entry in ipairs(tree) do
            if entry.depth == 0 or not cur then cur = { root = entry, list = { entry } }; blocks[#blocks + 1] = cur
            else cur.list[#cur.list + 1] = entry end
        end
        local u = H.db()
        local pos = {}
        for oi, on in ipairs(u.order) do pos[on] = oi end
        local function openCount(name) local o = CM:OpenSlots(name); return o.total end
        for bi, b in ipairs(blocks) do b.i = bi end
        table.sort(blocks, function(a, b)
            if S.openFirst then
                local oa, ob = openCount(a.root.name) > 0, openCount(b.root.name) > 0
                if oa ~= ob then return oa end
            end
            local pa, pb = pos[a.root.name], pos[b.root.name]
            if pa and pb and pa ~= pb then return pa < pb end
            if (pa ~= nil) ~= (pb ~= nil) then return pa ~= nil end
            return a.i < b.i
        end)
        local q = (S.filter or ""):lower()
        local names = {}
        for _, b in ipairs(blocks) do
            local hit = q == ""
            if not hit then for _, e in ipairs(b.list) do if e.name:lower():find(q, 1, true) then hit = true break end end end
            if hit then for _, e in ipairs(b.list) do names[#names + 1] = e end end
        end
        local roots = {}
        for _, b in ipairs(blocks) do roots[#roots + 1] = b.root.name end
        local active = GetActiveName()
        for idx, entry in ipairs(names) do
            local name, indent = entry.name, entry.depth * GROUP_INDENT
            -- Hung by both top corners, as wide as the list leaves it (#371).
            local row = CreateFrame("Button", nil, listContent, "BackdropTemplate")
            row:SetHeight(ROWH - 2)
            row:SetPoint("TOPLEFT", indent, -(idx - 1) * ROWH)
            row:SetPoint("TOPRIGHT", 0, -(idx - 1) * ROWH)
            row:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = GuildOS.UI:Edge(row) })
            local on = name == selectedCore
            row:SetBackdropColor(C.well.r, C.well.g, C.well.b, on and 1 or 0)
            local edge = on and C.gold or C.line
            row:SetBackdropBorderColor(edge.r, edge.g, edge.b, on and 1 or 0)

            local lbl = MakeLabel(row, name, 12, C.text.r, C.text.g, C.text.b)
            lbl:SetPoint("TOPLEFT", 10, ART and -6 or -4)
            lbl:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            lbl:SetJustifyH("LEFT")
            -- The raid's core reads as live, in ok: gold is the selection's alone (#371).
            if name == active then lbl:SetTextColor(C.ok.r, C.ok.g, C.ok.b) end
            local size = CM:GetRaidSize(name)
            local comp = CM:GetComposition(name)
            -- The list's rows are narrow: the short origin ("Game only"), kept to one line.
            local shortOrigin = CM:IsFromDiscord(name) and L["from Discord"] or "Game only"
            local subText = string.format(L["%d \194\183 %d of %d \194\183 %s"], size, comp.total, size, shortOrigin)
            local nGroups = #CM:GroupsOf(name)
            if entry.depth > 0 then
                subText = string.format(L["%d \194\183 %d of %d \194\183 group"], size, comp.total, size)
            elseif nGroups > 0 then
                subText = subText .. " \194\183 " .. string.format(L["split into %d groups"], nGroups)
            end
            local sub = MakeLabel(row, subText, 11, C.labelDim.r, C.labelDim.g, C.labelDim.b)
            sub:SetPoint("BOTTOMLEFT", 10, ART and 6 or 4)
            sub:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            sub:SetJustifyH("LEFT")
            if sub.SetWordWrap then sub:SetWordWrap(false) end
            if sub.SetMaxLines then sub:SetMaxLines(1) end
            if lbl.SetWordWrap then lbl:SetWordWrap(false) end
            if lbl.SetMaxLines then lbl:SetMaxLines(1) end
            row.label, row.sub = lbl, sub
            row.coreName = name
            if ART then
                -- A cut plate for every card; the picked one wears the gold frame.
                pcall(function()
                    row:SetBackdropColor(0, 0, 0, 0); row:SetBackdropBorderColor(0, 0, 0, 0)
                    local face = row:CreateTexture(nil, "BACKGROUND", nil, 1)
                    face:SetTexture(GuildOS.Art.Tex("cr_rail_row")); face:SetAllPoints()
                    local sel = row:CreateTexture(nil, "BACKGROUND", nil, 3)
                    sel:SetTexture(GuildOS.Art.Tex("ld_sel")); sel:SetAllPoints()
                    sel:SetShown(on)
                    local hl = row:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetColorTexture(1, 0.92, 0.75, 0.07); hl:SetAllPoints()
                    serif(lbl, 17, "serifBold", name == active and { C.ok.r, C.ok.g, C.ok.b } or (on and CREAM or { 0.90, 0.87, 0.80 }))
                    serif(sub, 14, "serif", { 0.78, 0.76, 0.70 })
                end)
            end

            -- How full it is: a dot (full, short, empty), three small role bars, and the raid's own mark.
            do
                local size2 = CM:GetRaidSize(name)
                local cmp = CM:GetComposition(name)
                local T2 = CM:RaidTargets(size2)
                local dotc = (cmp.total >= size2 and { 0.35, 0.85, 0.45 }) or (cmp.total == 0 and { 0.50, 0.50, 0.50 }) or { 0.95, 0.72, 0.28 }
                local dt = row:CreateTexture(nil, "OVERLAY"); dt:SetTexture(WHITE); dt:SetSize(8, 8)
                dt:SetPoint("TOPRIGHT", -8, ART and -9 or -6); dt:SetVertexColor(dotc[1], dotc[2], dotc[3])
                local rc2 = cmp.roleCounts
                local parts = {
                    { "tank", rc2.tank or 0, T2.tank or 0 },
                    { "healer", rc2.healer or 0, T2.healer or 0 },
                    { "dps", (rc2.mdps or 0) + (rc2.rdps or 0), (T2.mdps or 0) + (T2.rdps or 0) },
                }
                for pi, pt in ipairs(parts) do
                    local rcol = pt[1] == "dps" and CM.ROLE_COLORS.mdps or CM.ROLE_COLORS[pt[1]]
                    local bx = row:CreateTexture(nil, "ARTWORK"); bx:SetTexture(WHITE); bx:SetSize(14, 3)
                    bx:SetPoint("BOTTOMRIGHT", -8 - (3 - pi) * 17, ART and 8 or 5); bx:SetVertexColor(0.12, 0.12, 0.14, 0.9)
                    local fr = row:CreateTexture(nil, "OVERLAY"); fr:SetTexture(WHITE)
                    fr:SetSize(math.max(1, 14 * math.min(1, pt[3] > 0 and pt[2] / pt[3] or 1)), 3)
                    fr:SetPoint("BOTTOMLEFT", bx, "BOTTOMLEFT", 0, 0); fr:SetVertexColor(rcol.r, rcol.g, rcol.b, 1)
                end
                if name == active then
                    local star = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    star:SetPoint("RIGHT", dt, "LEFT", -4, 0); star:SetText(L["ACTIVE"]); star:SetTextColor(C.ok.r, C.ok.g, C.ok.b)
                end
                lbl:SetPoint("RIGHT", row, "RIGHT", -70, 0)
                sub:SetPoint("RIGHT", row, "RIGHT", -62, 0)
                -- The selected core moves up and down the list (the officers' order).
                if on and GuildOS:IsOfficer() and entry.depth == 0 and q == "" then
                    for dir = -1, 1, 2 do
                        local ab = CreateFrame("Button", nil, row)
                        ab:SetSize(14, 14); ab:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8 - (dir == 1 and 0 or 16), ART and -22 or -18)
                        local t = ab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); t:SetPoint("CENTER")
                        t:SetText(dir == -1 and "^" or "v"); t:SetTextColor(0.9, 0.78, 0.5)
                        local hl = ab:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.15)
                        ab:SetScript("OnClick", function()
                            local list = {}
                            for _, rn in ipairs(roots) do list[#list + 1] = rn end
                            local at = 0
                            for li, rn in ipairs(list) do if rn == name then at = li end end
                            local to = at + dir
                            if at > 0 and to >= 1 and to <= #list then
                                list[at], list[to] = list[to], list[at]
                                u.order = list
                                RebuildList()
                            end
                        end)
                    end
                end
            end

            row:SetScript("OnClick", function()
                selectedCore = name
                BuildSettings(name)
                RebuildList()
            end)
            if not ART then
                row:SetScript("OnEnter", function(self)
                    if name ~= selectedCore then self:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 1) end
                end)
                row:SetScript("OnLeave", function(self)
                    if name ~= selectedCore then self:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0) end
                end)
            end
            coreRows[#coreRows + 1] = row
        end
        listContent:SetHeight(math.max(1, #names * ROWH))
        ShowCreate()
    end

    createBtn:SetScript("OnClick", function()
        local name = strtrim(newInput:GetText() or "")
        if name == "" then
            SetStatus(L["Enter a name for the new core."], C.red)
            return
        end
        local ok, err = GuildOS.CoreManager:Create(name)
        if not ok then
            SetStatus(err, C.red)
        else
            newInput:SetText("")
            selectedCore = name
            -- Only here until it is called on Discord: the site and the other officers never see it (#293).
            if GuildOS.CoreManager:IsLinked() or GuildOS.CoreManager:HasDiscordCores() then
                SetStatus(string.format(L["Core \"%s\" created, only on this client. Call it on Discord with /core so guildos.me and every officer have it."], name), C.online)
            else
                SetStatus(string.format("Core \"%s\" created. Guild members see it in Core Sign-ups.", name), C.online)
            end
            RebuildList()
            BuildSettings(name)
        end
    end)

    filterBox:HookScript("OnTextChanged", function(self, user)
        if user then S.filter = strtrim(self:GetText() or ""); RebuildList() end
    end)
    openBtn:SetScript("OnClick", function()
        S.openFirst = not S.openFirst
        SetStatus(S.openFirst and L["Cores with open seats are listed first."] or L["Cores are listed in your order."], C.textSoft)
        RebuildList()
    end)

    againBtn:SetScript("OnClick", function()
        if GuildOS.CoreManager:CreateInGameAgain() then
            SetStatus(L["The guild's cores are created in game again."], C.online)
        end
    end)

    ----------------------------------------------------------------
    -- Refresh hook — called when the panel becomes visible or from sync
    ----------------------------------------------------------------
    GuildOS.coresPanelRefresh = function()
        RebuildList()
        if selectedCore then BuildSettings(selectedCore) end
    end

    -- Lets the member card open the panel on a named core.
    GuildOS.SelectCoreInPanel = function(name)
        if name and GuildOS.db.cores and GuildOS.db.cores[name] then selectedCore = name end
    end

    panel:SetScript("OnShow", function()
        -- The raid's core, when there is one, is the one open first.
        if not selectedCore then
            local active = GetActiveName()
            if active ~= "" and GuildOS.db.cores and GuildOS.db.cores[active] then selectedCore = active end
        end
        RebuildList()
        if selectedCore then
            BuildSettings(selectedCore)
        else
            noCoreLbl:Show()
        end
    end)

    -- After OnShow is set, which would replace the hook MakeResponsive puts on it.
    -- The list takes a share of the window, between its least and its most.
    UI:MakeResponsive(panel, function(_, w)
        local want = math.max(LIST_MIN, math.min(LIST_MAX, math.floor(w * LIST_SHARE)))
        if want ~= listW then
            listW = want
            leftCol:SetWidth(listW)
            newInput:SetWidth(listW - 72 - GAP)
            filterBox:SetWidth(listW - 80 - GAP)
            againBtn:SetWidth(listW - GAP)
            RebuildList()
        end
        if selectedCore then BuildSettings(selectedCore) end
    end)

    -- Initial build
    noCoreLbl:Show()
end


----------------------------------------------------------------------
-- 1.51.52: Alliance cores (Modules/AllianceRaids.lua, GuildOS.AllianceCores): cores every guild of the alliance
-- shares and edits. Left, the list and a new core; right, the core picked: its name, size, roles and the people
-- on it, with their guild. Officers and raid leaders of any member guild edit; everybody else reads.
----------------------------------------------------------------------
local ROLE_LABEL = { tank = "Tank", healer = "Healer", mdps = "Melee", rdps = "Ranged" }
local ROLE_NEXT = { tank = "healer", healer = "mdps", mdps = "rdps", rdps = "tank" }

local function pickFace(b, on)
    if artOn() then faceBtn(b, on and "ld_btn_gold" or "ld_btn_dark") else UI:SetSelected(b, on) end
end
local function setLabel(b, t) if b and b.label then b.label:SetText(t) end end

----------------------------------------------------------------------
-- 1.51.65: the alliance core screen, on the guild core screen's layout. The pieces live in one table (A): a
-- function may reach only 60 upvalues. X is the screen's own state, handed to each piece:
--   X.S (what is picked, sorted, filtered), X.AC(), X.rc (the content), X.track(w), X.say(msg, warn),
--   X.Refresh(), X.can (this character may change the core).
----------------------------------------------------------------------
local A = {}

-- The names the Add box suggests as you type: our guild and every allied guild's synced roster.
function A.nameSource()
    local out, seen = {}, {}
    local ally = GuildOS.Alliance
    local mine = ally and ally.MyGuildName and ally:MyGuildName() or nil
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full = GetGuildRosterInfo(i)
        local sh = full and (full:match("^([^-]+)") or full)
        if sh and not seen[sh:lower()] then
            seen[sh:lower()] = true
            out[#out + 1] = { name = sh, main = sh, guild = mine }
        end
    end
    local sync = GuildOS.AllianceSync
    local idx = sync and sync.MemberIndex and sync:MemberIndex() or {}
    for _, hit in pairs(idx) do
        local sh = hit.row and hit.row.n
        if sh and not seen[sh:lower()] then
            seen[sh:lower()] = true
            out[#out + 1] = { name = sh, main = sh, guild = hit.guild }
        end
    end
    return out
end

-- A box in the form that does not lose what is typed when a sync redraws the screen.
function A.input(X, parent, w, hint)
    local b = X.track(MakeInput(parent, w, false, hint))
    if b.HookScript then
        b:HookScript("OnEditFocusGained", function() X.S.typing = true end)
        b:HookScript("OnEditFocusLost", function() X.S.typing = false end)
    end
    return b
end

-- The other alliance cores a person is on.
function A.others(X, c, name)
    local out = {}
    local ac = X.AC()
    for _, o in ipairs(ac:List()) do
        if o.id ~= c.id then
            for _, m in ipairs(ac:Members(o.id)) do
                if m.n:lower() == name:lower() then out[#out + 1] = o.name break end
            end
        end
    end
    return out
end

-- Spec and item level: what the core has, else (our own guild) what our own data has.
function A.gear(X, m)
    local ms, mi = m.s, m.i
    if not (ms and mi) and m.g and GuildOS.Alliance and m.g == GuildOS.Alliance:MyGuildName() then
        local ac = X.AC()
        local ok, who = pcall(ac.Lookup, ac, m.n)
        if ok and who then ms, mi = ms or who.spec, mi or who.ilvl end
    end
    return ms, mi
end

function A.roleOptions()
    local CM, opts = GuildOS.CoreManager, {}
    for _, role in ipairs({ "tank", "healer", "mdps", "rdps" }) do
        opts[#opts + 1] = { value = role, text = ROLE_LABEL[role], color = CM and CM.ROLE_COLORS and CM.ROLE_COLORS[role] }
    end
    return opts
end

function A.confirm(text, run)
    GuildOS:ShowDialog("GUILDOS_CORE_DELETE", text, nil, { run = run })
end

---------------------------------------------------------------- the summary over the roster
function A.summary(X, c, y, mems)
    local rc, track = X.rc, X.track
    local ac = X.AC()
    local CM = GuildOS.CoreManager
    local W = math.max(200, rc:GetWidth() or 0)
    local k = ac:Counts(c.id)
    local T = CM and CM.RaidTargets and CM:RaidTargets(c.size) or {}
    local RC = CM and CM.ROLE_COLORS or {}

    -- One meter a role: who it has against what the format asks, in the role's own colour.
    local METERS = {
        { key = "tank", label = L["Tanks"] }, { key = "healer", label = L["Healers"] },
        { key = "mdps", label = L["Melee"] }, { key = "rdps", label = L["Ranged"] },
    }
    local perRow = W >= 480 and 4 or 2
    local colW = math.floor(W / perRow)
    for i, m in ipairs(METERS) do
        local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        local mx, my = col * colW, y - row * 40
        local pad = col > 0 and 12 or 0
        local have, want = k[m.key] or 0, T[m.key] or 0
        local rcol = RC[m.key] or C.text
        local lbl = MakeLabel(rc, m.label, 12, CREAM[1], CREAM[2], CREAM[3])
        lbl:SetPoint("TOPLEFT", mx + pad, my - 2)
        local cc = have >= want and C.ok or C.warn
        local count = MakeLabel(rc, string.format(L["%d of %d"], have, want), 11, cc.r, cc.g, cc.b)
        count:SetPoint("TOPRIGHT", rc, "TOPLEFT", mx + colW - 10, my - 3)
        local bar = track(H.bar(rc, math.max(30, colW - pad - 14), 8, rcol.r, rcol.g, rcol.b))
        bar:SetPoint("TOPLEFT", mx + pad, my - 22)
        bar:SetProgress(want > 0 and have / want or 1)
        if col > 0 and artOn() then
            local div = rc:CreateTexture(nil, "ARTWORK")
            div:SetTexture(WHITE); div:SetVertexColor(0.60, 0.46, 0.26, 0.45)
            div:SetPoint("TOPLEFT", mx, my - 2); div:SetSize(1, 34)
        end
    end
    y = y - math.ceil(#METERS / perRow) * 40 - 4

    local text = string.format(L["%d of %d members"], k.total, c.size)
    if k.reserve > 0 then text = text .. "  \194\183  " .. string.format(L["%d in reserve"], k.reserve) end
    if c.loot then text = text .. "  \194\183  " .. L["Loot rule"] .. ": " .. c.loot end
    local sum = MakeLabel(rc, text, 11)
    sum:SetPoint("TOPLEFT", 0, y)
    y = y - 20

    -- The open slots, as chips: one a role, each writes a recruiting line in the chat box.
    local open = { total = math.max(0, c.size - k.total) }
    for _, role in ipairs({ "tank", "healer", "mdps", "rdps" }) do open[role] = math.max(0, (T[role] or 0) - (k[role] or 0)) end
    local chips = {}
    for _, role in ipairs({ "tank", "healer", "mdps", "rdps" }) do
        local n = open[role]
        if n > 0 then
            local rcol = RC[role] or C.text
            chips[#chips + 1] = { text = string.format(L["Need %s"], string.format("%d %s", n, ROLE_LABEL[role])),
                col = { rcol.r, rcol.g, rcol.b },
                tip = L["Click: writes a recruiting line in the guild chat box (you press Enter)."],
                fn = function()
                    local need = {}
                    for _, r2 in ipairs({ "tank", "healer", "mdps", "rdps" }) do
                        if open[r2] > 0 then need[#need + 1] = string.format("%d %s", open[r2], ROLE_LABEL[r2]) end
                    end
                    local line = string.format(L["/g Recruiting for %s: need %s. Whisper me if you are interested!"], c.name, table.concat(need, ", "))
                    if ChatFrame_OpenChat then ChatFrame_OpenChat(line:sub(1, 250)) end
                end }
        end
    end
    if #chips == 0 and open.total > 0 then chips[1] = { text = string.format(L["Open: %d"], open.total), col = { 0.95, 0.78, 0.35 } } end
    if #chips > 0 then
        local lbl = MakeLabel(rc, L["OPEN SLOTS"], 10, C.labelDim.r, C.labelDim.g, C.labelDim.b)
        lbl:SetPoint("TOPLEFT", 0, y - 4)
        y = H.flow(rc, chips, W, y, 82, track)
    end

    -- Who is on, and who is in the group. Only our own guild's people can be seen online from here.
    do
        local gd = H.guild()
        local seen, online, ingrp = 0, 0, 0
        for _, m in ipairs(mems) do
            if not m.b then
                local g = gd.byName[m.n]
                if g then seen = seen + 1; if g.online then online = online + 1 end end
                if H.inGroup(m.n) then ingrp = ingrp + 1 end
            end
        end
        if seen > 0 then
            local lbl = MakeLabel(rc, L["READY"], 10, C.labelDim.r, C.labelDim.g, C.labelDim.b)
            lbl:SetPoint("TOPLEFT", 0, y - 3)
            local bar = track(H.bar(rc, 150, 8, 0.35, 0.78, 0.45))
            bar:SetPoint("TOPLEFT", 82, y - 6)
            bar:SetProgress(online / seen)
            local t = MakeLabel(rc, string.format("%d of %d of our guild online  \194\183  %d in the group", online, seen, ingrp), 11)
            t:SetPoint("LEFT", bar, "RIGHT", 10, 0)
            y = y - 22
        end
    end

    -- Coverage beyond the head count: bloodlust, battle res and the raid's buffs, from the starters.
    do
        local classCount = {}
        for _, m in ipairs(mems) do if not m.b and m.c then classCount[m.c] = (classCount[m.c] or 0) + 1 end end
        local function has(list) for _, cl in ipairs(list) do if (classCount[cl] or 0) > 0 then return true end end return false end
        local retail = GuildOS.Client and GuildOS.Client.isRetail
        local util = {
            { name = L["Bloodlust"], on = has(retail and { "SHAMAN", "MAGE", "HUNTER", "EVOKER" } or { "SHAMAN" }) },
            { name = L["Battle res"], on = has({ "DRUID", "DEATHKNIGHT", "WARLOCK", "PALADIN" }) },
        }
        local cov = {}
        for _, u in ipairs(util) do
            cov[#cov + 1] = { text = (u.on and "+ " or "- ") .. u.name, col = u.on and { 0.40, 0.85, 0.50 } or { 0.95, 0.40, 0.35 },
                tip = (not u.on) and string.format(L["No %s in this core yet."], u.name) or nil }
        end
        local okB, buffs = false, nil
        if CM and CM.BuffStatus then okB, buffs = pcall(CM.BuffStatus, CM, classCount) end
        for _, bs in ipairs(okB and buffs or {}) do
            cov[#cov + 1] = { text = (bs.covered and "+ " or "- ") .. bs.name,
                col = bs.covered and { 0.40, 0.85, 0.50 } or { 0.95, 0.40, 0.35 },
                tip = (not bs.covered) and string.format(L["No %s in this core yet."], bs.name) or nil }
        end
        if #cov > 0 then
            local lbl = MakeLabel(rc, L["COVERAGE"], 10, C.labelDim.r, C.labelDim.g, C.labelDim.b)
            lbl:SetPoint("TOPLEFT", 0, y - 4)
            y = H.flow(rc, cov, W, y, 82, track)
        end
    end
    return y, open
end

---------------------------------------------------------------- the people on the core
function A.members(X, c, y, mems)
    local S, rc, track, say = X.S, X.rc, X.track, X.say
    local ac = X.AC()
    local can = X.can
    local RSg = GuildOS.RaidSignup
    local CM = GuildOS.CoreManager
    local W = math.max(200, rc:GetWidth() or 0)
    local gd = H.guild()
    local rows = {}
    for _, m in ipairs(mems) do
        local att = RSg and RSg.Attendance and RSg:Attendance(m.n) or nil
        local sp, il = A.gear(X, m)
        rows[#rows + 1] = { m = m, g = gd.byName[m.n], spec = sp, ilvl = il, pres = att and att.pct or nil, att = att }
    end
    local sk, sd = S.sortKey, S.sortDir or 1
    local function val(e)
        if sk == "name" then return e.m.n:lower()
        elseif sk == "role" then return ROLE_ORDER[e.m.r or "rdps"] or 9
        elseif sk == "spec" then return (e.spec or "~"):lower()
        elseif sk == "place" then return e.m.b and 1 or 0
        elseif sk == "ilvl" then return e.ilvl or 0
        elseif sk == "pres" then return e.pres or -1
        elseif sk == "origin" then return (e.m.g or "~"):lower() end
    end
    table.sort(rows, function(a, b)
        if sk then
            local va, vb = val(a), val(b)
            if va ~= vb then if sd > 0 then return va < vb else return va > vb end end
        else
            if (a.m.b and true or false) ~= (b.m.b and true or false) then return not a.m.b end
            local ra, rb = ROLE_ORDER[a.m.r or "rdps"] or 9, ROLE_ORDER[b.m.r or "rdps"] or 9
            if ra ~= rb then return ra < rb end
        end
        return a.m.n:lower() < b.m.n:lower()
    end)
    y = MakeSectionHeader(rc, string.format(L["Roster (%d)"], #rows), y)

    local nSel = 0
    local present = {}
    for _, e in ipairs(rows) do present[e.m.n:lower()] = true end
    for k2 in pairs(S.pick) do if present[k2] then nSel = nSel + 1 else S.pick[k2] = nil end end

    if #rows > 0 then
        local tx = 0
        if can then
            local inv = track(CreateButton(rc, L["Invite online"], 110, 20))
            inv:SetPoint("TOPLEFT", tx, y + 2)
            inv:SetScript("OnClick", function()
                local n = 0
                for _, e in ipairs(rows) do
                    if not e.m.b and e.g and e.g.online and not H.inGroup(e.m.n) and e.m.n ~= UnitName("player") then
                        H.invite(e.g.full); n = n + 1
                    end
                end
                X.say(n > 0 and string.format(L["Invited %d online members."], n) or L["Nobody to invite: everyone online is in the group."])
                if n > 0 then ac:Log(c.id, string.format(L["invited %d online members"], n)) end
            end)
            tx = tx + 116
        end
        local wl = track(CreateButton(rc, L["Whisper roster"], 110, 20))
        wl:SetPoint("TOPLEFT", tx, y + 2)
        wl:SetScript("OnClick", function()
            local text = string.format(L["%s raid roster: "], c.name)
            local first = true
            for _, e in ipairs(rows) do
                if not e.m.b then
                    local add = (first and "" or ", ") .. e.m.n
                    first = false
                    if #text + #add > 245 then text = text .. "..."; break end
                    text = text .. add
                end
            end
            GuildOS:ShowExportPopup(L["Roster to paste in chat"], text, 90)
        end)
        y = y - 26
    end

    local spec = {}
    for _, col in ipairs(MEMBER_COLS) do
        if not (col.key == "chk" and not can) then spec[#spec + 1] = col end
    end
    local layout = UI:ResolveColumns(spec, W, 6)
    local function at(key) return layout.byKey[key] end
    local TITLES = { name = L["MEMBER"], role = L["ROLE"], spec = L["SPEC"], place = L["PLACE"], ilvl = L["ILVL"],
        pres = L["ATTENDANCE"], origin = "GUILD", acts = "", chk = "" }
    local SORTABLE = { name = true, role = true, spec = true, place = true, ilvl = true, pres = true, origin = true }

    if nSel > 0 and can then
        local bar = track(CreateFrame("Frame", nil, rc, "BackdropTemplate"))
        bar:SetPoint("TOPLEFT", 0, y); bar:SetPoint("TOPRIGHT", 0, y); bar:SetHeight(28)
        pcall(function()
            bar:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            bar:SetBackdropColor(0.16, 0.11, 0.05, 0.95); bar:SetBackdropBorderColor(0.80, 0.62, 0.30, 0.9)
        end)
        local cnt = MakeLabel(bar, string.format(L["%d selected"], nSel), 11, CREAM[1], CREAM[2], CREAM[3])
        cnt:SetPoint("LEFT", 10, 0)
        local bx = (cnt:GetStringWidth() or 60) + 22
        local function barBtn(text, w, fn, danger)
            local b = CreateButton(bar, text, w, 20)
            b:SetPoint("LEFT", bx, 0); bx = bx + w + 4
            if danger then UI:SetButtonVariant(b, "danger"); dangerFace(b) end
            b:SetScript("OnClick", fn)
            return b
        end
        local roleDD = CreateDropdown(bar, 120, 20)
        roleDD:SetPoint("LEFT", bx, 0); bx = bx + 124
        roleDD:SetPlaceholder(L["Set role..."])
        roleDD:SetOptions(A.roleOptions())
        roleDD.onSelect = function(_, role)
            for _, e in ipairs(rows) do if S.pick[e.m.n:lower()] then ac:SetRole(c.id, e.m.n, role) end end
            X.Refresh()
        end
        barBtn(L["Reserve"], 70, function()
            for _, e in ipairs(rows) do if S.pick[e.m.n:lower()] then ac:SetReserve(c.id, e.m.n, true) end end
            X.Refresh()
        end)
        barBtn(L["Starter"], 70, function()
            for _, e in ipairs(rows) do if S.pick[e.m.n:lower()] then ac:SetReserve(c.id, e.m.n, false) end end
            X.Refresh()
        end)
        barBtn(L["Remove selected"], 120, function()
            A.confirm(string.format(L["Remove %d members from \"%s\"?"], nSel, c.name), function()
                for _, e in ipairs(rows) do if S.pick[e.m.n:lower()] then ac:Remove(c.id, e.m.n) end end
                S.pick = {}
                X.Refresh()
            end)
        end, true)
        barBtn(L["Clear"], 60, function() S.pick = {}; X.Refresh() end)
        y = y - 32
    end

    -- The header row: a solid band between two gold rules, the sortable titles as buttons.
    local head = track(CreateFrame("Frame", nil, rc))
    head:SetPoint("TOPLEFT", 0, y); head:SetPoint("TOPRIGHT", 0, y); head:SetHeight(22)
    do
        local band = head:CreateTexture(nil, "BACKGROUND"); band:SetAllPoints(); band:SetColorTexture(0.13, 0.09, 0.05, 0.95)
        local top = head:CreateTexture(nil, "ARTWORK"); top:SetColorTexture(0.80, 0.62, 0.30, 0.8)
        top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
        local bot = head:CreateTexture(nil, "ARTWORK"); bot:SetColorTexture(0.80, 0.62, 0.30, 0.8)
        bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(1)
    end
    for _, col in ipairs(spec) do
        local cc = at(col.key)
        if cc.shown and col.key == "chk" then
            local all = CreateFrame("CheckButton", nil, head, "UICheckButtonTemplate")
            all:SetSize(18, 18); all:SetPoint("LEFT", cc.x + 2, 0)
            all:SetChecked(nSel > 0 and nSel == #rows)
            all:SetScript("OnClick", function(self)
                S.pick = {}
                if self:GetChecked() then for _, e in ipairs(rows) do S.pick[e.m.n:lower()] = true end end
                X.Refresh()
            end)
        elseif cc.shown and TITLES[col.key] ~= "" then
            local b = CreateFrame("Button", nil, head)
            b:SetPoint("LEFT", cc.x + 2, 0); b:SetSize(math.max(20, cc.w - 2), 20)
            local label = nice(TITLES[col.key])
            if S.sortKey == col.key then label = label .. (S.sortDir > 0 and " ^" or " v") end
            local h = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", 2, 0); h:SetText(label); h:SetTextColor(0.95, 0.80, 0.50)
            serif(h, 15, "serifBold", { 0.95, 0.80, 0.50 })
            if SORTABLE[col.key] then
                b:SetScript("OnClick", function()
                    if S.sortKey == col.key then
                        if S.sortDir > 0 then S.sortDir = -1 else S.sortKey, S.sortDir = nil, 1 end
                    else S.sortKey, S.sortDir = col.key, 1 end
                    X.Refresh()
                end)
                b:SetScript("OnEnter", function() h:SetTextColor(1, 0.95, 0.75) end)
                b:SetScript("OnLeave", function() h:SetTextColor(0.95, 0.80, 0.50) end)
            else
                b:EnableMouse(false)
            end
        end
    end
    y = y - 24

    local function cell(key, text, r, g, b, rowY)
        local cc = at(key)
        if not (cc and cc.shown) then return nil end
        local fs = MakeLabel(rc, text, 11, r, g, b)
        fs:SetPoint("TOPLEFT", cc.x + 4, rowY - 4)
        fs:SetWidth(math.max(1, cc.w - 6)); fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end

    if #rows == 0 then
        local em = MakeLabel(rc, "No one is on this core yet. Add someone below.", 11, C.label.r, C.label.g, C.label.b)
        em:SetPoint("TOPLEFT", 4, y - 4)
        y = y - 24
    end
    local ICONS = "Interface\\WorldStateFrame\\Icons-Classes"
    for i, e in ipairs(rows) do
        local m, g = e.m, e.g
        local lk = m.n:lower()
        local rowY = y
        local bg = rc:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture(WHITE); bg:SetPoint("TOPLEFT", 0, y); bg:SetPoint("TOPRIGHT", 0, y); bg:SetHeight(ROW_H)
        local band = (i % 2 == 1) and C.row1 or C.row2
        bg:SetVertexColor(band.r, band.g, band.b, band.a or 0.4)

        local cc = at("chk")
        if cc and cc.shown then
            local cb = track(CreateFrame("CheckButton", nil, rc, "UICheckButtonTemplate"))
            cb:SetSize(18, 18); cb:SetPoint("TOPLEFT", cc.x + 2, rowY - 2)
            cb:SetChecked(S.pick[lk] and true or false)
            cb:SetScript("OnClick", function(self) S.pick[lk] = self:GetChecked() and true or nil; X.Refresh() end)
        end

        -- The name: online dot (our own guild's people), class icon, class-coloured name, days away.
        local nc = at("name")
        local cls = (m.c or "WARRIOR"):upper()
        local cr, cg, cb2 = GuildOS:GetClassColor(cls)
        local hit = track(CreateFrame("Frame", nil, rc))
        hit:SetPoint("TOPLEFT", nc.x, rowY); hit:SetSize(nc.w, ROW_H); hit:EnableMouse(true)
        local dot = hit:CreateTexture(nil, "OVERLAY"); dot:SetSize(7, 7); dot:SetPoint("LEFT", 3, 0); dot:SetTexture(WHITE)
        local isOn = g and g.online
        if isOn then dot:SetVertexColor(0.30, 0.90, 0.40) else dot:SetVertexColor(0.45, 0.45, 0.45) end
        local ic = hit:CreateTexture(nil, "OVERLAY"); ic:SetSize(15, 15); ic:SetPoint("LEFT", 14, 0)
        local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
        if tc then ic:SetTexture(ICONS); ic:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) else ic:Hide() end
        local nameFS = hit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameFS:SetPoint("LEFT", 33, 0); nameFS:SetPoint("RIGHT", hit, "RIGHT", (g and not isOn) and -26 or -2, 0)
        nameFS:SetJustifyH("LEFT"); nameFS:SetText(m.n); nameFS:SetTextColor(cr, cg, cb2)
        if nameFS.SetWordWrap then nameFS:SetWordWrap(false) end
        serif(nameFS, 14, "serif", { cr, cg, cb2 })
        if m.b or not isOn then nameFS:SetAlpha(isOn and 0.7 or 0.6) end
        if g and not isOn and g.daysOff then
            local o = hit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            o:SetPoint("RIGHT", -2, 0)
            o:SetText(g.daysOff < 1 and L["today"] or string.format(L["%dd"], math.floor(g.daysOff)))
        end
        local others = A.others(X, c, m.n)
        hit:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(m.n, cr, cg, cb2)
            GameTooltip:AddLine((m.g or "?") .. "  \194\183  " .. (ROLE_LABEL[m.r or ""] or "") .. (e.spec and ("  \194\183  " .. e.spec) or ""), 0.85, 0.85, 0.85)
            if e.ilvl then GameTooltip:AddLine(string.format(L["Item level %d"], math.floor(e.ilvl + 0.5)), 0.85, 0.85, 0.85) end
            if isOn then GameTooltip:AddLine(L["Online"], 0.3, 0.9, 0.4)
            elseif g and g.daysOff then GameTooltip:AddLine(string.format(L["Last seen %s ago"], g.daysOff < 1 and L["today"] or string.format(L["%d days"], math.floor(g.daysOff))), 0.7, 0.7, 0.7)
            elseif not g then GameTooltip:AddLine("Another guild: online status is not shared.", 0.7, 0.7, 0.7, true) end
            if #others > 0 then GameTooltip:AddLine(string.format(L["Also on: %s"], table.concat(others, ", ")), 0.95, 0.75, 0.35, true) end
            GameTooltip:Show()
        end)
        hit:SetScript("OnLeave", function() GameTooltip:Hide() end)

        -- The role: a dropdown for whoever may change it.
        local rcl = at("role")
        if can and rcl.shown then
            local dd = track(CreateDropdown(rc, math.max(90, rcl.w - 6), 20))
            dd:SetPoint("TOPLEFT", rcl.x, y - 1)
            dd:SetOptions(A.roleOptions())
            dd:SetValue(m.r or "rdps")
            dd.onSelect = function(_, role) ac:SetRole(c.id, m.n, role); X.Refresh() end
        else
            local col = (CM and CM.ROLE_COLORS and CM.ROLE_COLORS[m.r or "rdps"]) or C.text
            cell("role", ROLE_LABEL[m.r or "rdps"] or "?", col.r, col.g, col.b, rowY)
        end
        cell("spec", e.spec or "-", C.textSoft.r, C.textSoft.g, C.textSoft.b, rowY)
        cell("place", m.b and L["Reserve"] or L["Starter"], C.textSoft.r, C.textSoft.g, C.textSoft.b, rowY)
        cell("ilvl", e.ilvl and tostring(math.floor(e.ilvl + 0.5)) or "-", C.textSoft.r, C.textSoft.g, C.textSoft.b, rowY)
        cell("origin", m.g or "?", C.labelDim.r, C.labelDim.g, C.labelDim.b, rowY)

        -- Attendance (our own guild's raids): the share, and how many raids it comes from.
        local ac2 = at("pres")
        if ac2 and ac2.shown then
            local p = e.pres
            local pc = (not p and C.labelDim) or (p >= 80 and C.ok) or (p >= 60 and C.warn) or C.danger
            local ph = track(CreateFrame("Frame", nil, rc))
            ph:SetPoint("TOPLEFT", ac2.x + 2, rowY); ph:SetSize(ac2.w, ROW_H); ph:EnableMouse(true)
            local pf = ph:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            pf:SetPoint("LEFT", 4, 0); pf:SetText(p and (p .. "%") or "-"); pf:SetTextColor(pc.r, pc.g, pc.b)
            ph:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(L["Attendance"], 0.95, 0.80, 0.50)
                if e.att then
                    GameTooltip:AddLine(string.format("%d%%  \194\183  %d raids counted", e.att.pct or 0, e.att.raids or 0), 0.85, 0.85, 0.85)
                else
                    GameTooltip:AddLine("Only our own guild's raids are counted here.", 0.85, 0.85, 0.85, true)
                end
                GameTooltip:Show()
            end)
            ph:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end

        -- The row's menu.
        local ax = at("acts")
        if ax and ax.shown then
            local more = track(CreateButton(rc, "...", 28, 18))
            more:SetPoint("TOPLEFT", ax.x, y - 2)
            more:SetScript("OnClick", function(self)
                local items = { { L["Whisper"], function() H.whisper(m.n) end } }
                if g and g.online and not H.inGroup(m.n) then
                    items[#items + 1] = { L["Invite to group"], function() H.invite(g.full) end }
                end
                if can then
                    items[#items + 1] = { m.b and L["Make starter"] or L["Move to reserve"], function()
                        ac:SetReserve(c.id, m.n, not m.b); X.Refresh()
                    end }
                    items[#items + 1] = { L["Remove from core"], function()
                        A.confirm(string.format(L["Remove %s from \"%s\"?"], m.n, c.name), function()
                            S.pick[lk] = nil
                            if ac:Remove(c.id, m.n) then X.say(m.n .. " taken off.") end
                            X.Refresh()
                        end)
                    end, color = { 0.98, 0.52, 0.44 } }
                end
                H.menu(self, items)
            end)
        end
        y = y - ROW_H
    end
    return y - 8
end

---------------------------------------------------------------- who could join
function A.add(X, c, y, mems, open)
    local S, rc, track, say = X.S, X.rc, X.track, X.say
    local ac = X.AC()
    local RSg = GuildOS.RaidSignup
    local W = math.max(200, rc:GetWidth() or 0)

    y = MakeSectionHeader(rc, "Add people", y)
    local addInput = A.input(X, rc, 200, "Add by name")
    addInput:SetPoint("TOPLEFT", 0, y)
    if GuildOS.EKO and GuildOS.EKO.AttachNameSuggest then pcall(GuildOS.EKO.AttachNameSuggest, addInput, A.nameSource) end
    local roleBtn = track(CreateButton(rc, ROLE_LABEL[S.role], 70, 22)); roleBtn:SetPoint("LEFT", addInput, "RIGHT", 4, 0)
    local addBtn = track(CreateButton(rc, "Add", 50, 22)); addBtn:SetPoint("LEFT", roleBtn, "RIGHT", 4, 0)
    roleBtn:SetScript("OnClick", function() S.role = ROLE_NEXT[S.role] or "rdps"; setLabel(roleBtn, ROLE_LABEL[S.role]) end)
    addBtn:SetScript("OnClick", function()
        local name = strtrim(addInput:GetText() or "")
        if name == "" then return end
        local who = ac:Lookup(name)
        if not who then say("No one called " .. name .. " in our roster or an allied guild's synced roster.", true) return end
        if ac:Add(c.id, { { name = who.name, guild = who.guild, class = who.class, role = S.role, spec = who.spec, ilvl = who.ilvl } }) > 0 then
            addInput:SetText(""); addInput:ClearFocus(); say(who.name .. " added.")
        end
        X.Refresh()
    end)
    y = y - 30

    -- Suggested: the people who signed up for raids, by the days and the time of day they said.
    y = MakeSectionHeader(rc, L["Suggested"], y)
    local DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
    local TIMES = { "Morning", "Afternoon", "Evening", "Late night" }
    local function toggle(b, on)
        pickFace(b, on)
        if b.label then if on then b.label:SetTextColor(1, 0.82, 0.3) else b.label:SetTextColor(0.75, 0.75, 0.75) end end
    end
    local d = MakeLabel(rc, L["Days"], 11, C.label.r, C.label.g, C.label.b); d:SetPoint("TOPLEFT", 0, y - 4)
    for i, n in ipairs(DAYS) do
        local b = track(CreateButton(rc, n, 46, 20)); b:SetPoint("TOPLEFT", 50 + (i - 1) * 50, y)
        toggle(b, S.days[i])
        b:SetScript("OnClick", function() S.days[i] = (not S.days[i]) or nil; X.Refresh() end)
    end
    y = y - 26
    local tl = MakeLabel(rc, L["Time"], 11, C.label.r, C.label.g, C.label.b); tl:SetPoint("TOPLEFT", 0, y - 4)
    for i, n in ipairs(TIMES) do
        local b = track(CreateButton(rc, n, 84, 20)); b:SetPoint("TOPLEFT", 50 + (i - 1) * 88, y)
        toggle(b, S.times[i])
        b:SetScript("OnClick", function() S.times[i] = (not S.times[i]) or nil; X.Refresh() end)
    end
    local dayOn, timeOn = next(S.days) ~= nil, next(S.times) ~= nil
    if dayOn or timeOn then
        local cl = track(CreateButton(rc, "Clear", 56, 20)); cl:SetPoint("TOPLEFT", 50 + 4 * 88 + 6, y)
        cl:SetScript("OnClick", function() S.days, S.times = {}, {}; X.Refresh() end)
    end
    y = y - 28

    local onCore = {}
    for _, m in ipairs(mems) do onCore[m.n:lower()] = true end
    local list = {}
    for _, e in ipairs(RSg and RSg.List and RSg:List() or {}) do
        if not onCore[e.name:lower()] then
            local ok = true
            if dayOn then
                ok = false
                for i in pairs(S.days) do if RSg:HasBit(e.days, i) then ok = true break end end
            end
            if ok and timeOn then
                ok = false
                for i in pairs(S.times) do if RSg:HasBit(e.times, i) then ok = true break end end
            end
            if ok then list[#list + 1] = e end
        end
    end
    table.sort(list, function(a, b)
        local oa, ob = (open[a.role or ""] or 0) > 0, (open[b.role or ""] or 0) > 0
        if oa ~= ob then return oa end
        if (a.ilvl or 0) ~= (b.ilvl or 0) then return (a.ilvl or 0) > (b.ilvl or 0) end
        return a.name < b.name
    end)
    local shown = math.min(12, #list)
    local note
    if #list == 0 then
        note = (dayOn or timeOn) and L["Nobody who signed up fits those days and times."] or L["Nobody to suggest right now."]
    else
        note = string.format("%d open spot%s. %d signed up%s%s (times are Eastern).", open.total, open.total == 1 and "" or "s", #list,
            (dayOn or timeOn) and " and fit" or "", #list > shown and (", showing the top " .. shown) or "")
    end
    local nl = MakeLabel(rc, note, 11, C.label.r, C.label.g, C.label.b); nl:SetPoint("TOPLEFT", 0, y)
    y = y - 22
    local myG = GuildOS.Alliance and GuildOS.Alliance:MyGuildName()
    local cx = { 0, math.floor(W * 0.22), math.floor(W * 0.40), math.floor(W * 0.50), math.floor(W * 0.68) }
    for i = 1, shown do
        local e = list[i]
        local bg = rc:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture(WHITE); bg:SetPoint("TOPLEFT", 0, y); bg:SetPoint("TOPRIGHT", 0, y); bg:SetHeight(ROW_H)
        local band = (i % 2 == 1) and C.row1 or C.row2
        bg:SetVertexColor(band.r, band.g, band.b, band.a or 0.4)
        local cr, cg, cb = GuildOS:GetClassColor((e.class or "WARRIOR"):upper())
        local vals = { e.name, e.guild or myG or "?", ROLE_LABEL[e.role or ""] or "",
            ((e.spec or "") ~= "" and e.spec or "-") .. "  \194\183  " .. ((e.ilvl or 0) > 0 and ("ilvl " .. e.ilvl) or "no ilvl"),
            RSg:DaysText(e.days) .. "  " .. RSg:TimesText(e.times) }
        for j, v in ipairs(vals) do
            local fs = MakeLabel(rc, v, 11, j == 1 and cr or C.textSoft.r, j == 1 and cg or C.textSoft.g, j == 1 and cb or C.textSoft.b)
            fs:SetPoint("TOPLEFT", cx[j] + 4, y - 4)
            fs:SetWidth(math.max(40, (cx[j + 1] or (W - 70)) - cx[j] - 6)); fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
        end
        local ab = track(CreateButton(rc, "Add", 54, 18)); ab:SetPoint("TOPRIGHT", rc, "TOPRIGHT", -2, y - 2)
        ab:SetScript("OnClick", function()
            local n = ac:Add(c.id, { { name = e.name, guild = e.guild or myG, class = e.class, role = e.role,
                spec = e.spec ~= "" and e.spec or nil, ilvl = e.ilvl } })
            if n > 0 then say(e.name .. " added.") end
            X.Refresh()
        end)
        y = y - ROW_H
    end
    return y - 8
end

function A.rosterTab(X, c, y)
    local ac = X.AC()
    local mems = ac:Members(c.id)
    local open
    y, open = A.summary(X, c, y, mems)
    y = A.members(X, c, y, mems)
    if X.can then y = A.add(X, c, y, mems, open) end
    return y
end

---------------------------------------------------------------- requests
function A.requestsTab(X, c, y)
    local S, rc, track, say = X.S, X.rc, X.track, X.say
    local ac = X.AC()
    local can = X.can
    local W = math.max(200, rc:GetWidth() or 0)
    local reqs = can and ac:Requests(c.id) or {}
    y = MakeSectionHeader(rc, string.format(L["Pending Sign-ups (%d)"], #reqs), y)

    -- Anyone of the alliance may ask for a spot (not already on the core).
    local mine = ac:MyRequest(c.id)
    local me = tostring(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player")):match("^([^-]+)")
    local onIt = false
    for _, m in ipairs(ac:Members(c.id)) do if m.n:lower() == me:lower() then onIt = true end end
    if onIt then
        local l = MakeLabel(rc, "You are on this core.", 11, C.label.r, C.label.g, C.label.b); l:SetPoint("TOPLEFT", 0, y)
        y = y - 22
    else
        local l = MakeLabel(rc, mine and ("You asked for a spot as " .. (ROLE_LABEL[mine.r or ""] or "?") .. ". Officers and raid leaders see it.")
            or "Anyone in the alliance can ask for a spot. Officers and raid leaders accept or decline.", 11, C.label.r, C.label.g, C.label.b)
        l:SetPoint("TOPLEFT", 0, y)
        y = y - 20
        local x = 0
        if not mine then
            local rb = track(CreateButton(rc, ROLE_LABEL[S.askRole], 70, 22)); rb:SetPoint("TOPLEFT", 0, y)
            rb:SetScript("OnClick", function() S.askRole = ROLE_NEXT[S.askRole] or "rdps"; setLabel(rb, ROLE_LABEL[S.askRole]) end)
            local note = A.input(X, rc, 240, "A note (optional)"); note:SetPoint("LEFT", rb, "RIGHT", 4, 0)
            local ask = track(CreateButton(rc, "Ask", 60, 22)); ask:SetPoint("LEFT", note, "RIGHT", 4, 0)
            ask:SetScript("OnClick", function()
                local ok, why = ac:Ask(c.id, S.askRole, note:GetText())
                if ok then note:SetText(""); note:ClearFocus(); say("Asked. Officers and raid leaders can see it.") else say(why, true) end
                X.Refresh()
            end)
        else
            local wd = track(CreateButton(rc, "Withdraw", 80, 22)); wd:SetPoint("TOPLEFT", 0, y)
            wd:SetScript("OnClick", function() ac:CancelRequest(c.id); say("Request withdrawn."); X.Refresh() end)
        end
        y = y - 32
    end

    if not can then
        local l = MakeLabel(rc, "Only officers and raid leaders see the requests.", 11, C.label.r, C.label.g, C.label.b)
        l:SetPoint("TOPLEFT", 0, y)
        return y - 22
    end
    if #reqs == 0 then
        local l = MakeLabel(rc, "No requests waiting.", 11, C.label.r, C.label.g, C.label.b); l:SetPoint("TOPLEFT", 0, y)
        return y - 22
    end
    for i, q in ipairs(reqs) do
        local bg = rc:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture(WHITE); bg:SetPoint("TOPLEFT", 0, y); bg:SetPoint("TOPRIGHT", 0, y); bg:SetHeight(ROW_H + 14)
        local band = (i % 2 == 1) and C.row1 or C.row2
        bg:SetVertexColor(band.r, band.g, band.b, band.a or 0.4)
        local cr, cg, cb = GuildOS:GetClassColor((q.c or "WARRIOR"):upper())
        local nm = MakeLabel(rc, string.format("%s  \194\183  %s  \194\183  %s", q.n, ROLE_LABEL[q.r or ""] or "?", q.g or "?"), 12, cr, cg, cb)
        nm:SetPoint("TOPLEFT", 6, y - 3)
        local sub = ((q.s or "") ~= "" and q.s or "no spec") .. "  \194\183  " .. (q.i and ("ilvl " .. q.i) or "no ilvl")
            .. ((q.note and q.note ~= "") and ("  \194\183  " .. q.note) or "")
        local sl = MakeLabel(rc, sub, 11, C.label.r, C.label.g, C.label.b)
        sl:SetPoint("TOPLEFT", 6, y - 19); sl:SetWidth(math.max(100, W - 170)); sl:SetJustifyH("LEFT")
        if sl.SetWordWrap then sl:SetWordWrap(false) end
        local okb = track(CreateButton(rc, "Accept", 66, 20)); okb:SetPoint("TOPRIGHT", rc, "TOPRIGHT", -2, y - 8)
        local no = track(dangerFace(UI:CreateButton(rc, "Decline", 66, 20))); no:SetPoint("RIGHT", okb, "LEFT", -4, 0)
        okb:SetScript("OnClick", function()
            if ac:Accept(c.id, q.n) then say(q.n .. " is on the core.") end
            S.tab = "roster"; X.Refresh()
        end)
        no:SetScript("OnClick", function() if ac:Decline(c.id, q.n) then say("Declined.") end X.Refresh() end)
        y = y - (ROW_H + 18)
    end
    return y
end

---------------------------------------------------------------- the rule
function A.ruleTab(X, c, y)
    local rc, track, say = X.rc, X.track, X.say
    local ac = X.AC()
    local W = math.max(200, rc:GetWidth() or 0)
    y = MakeSectionHeader(rc, L["Loot Rules"], y)
    local function line(text, r, g, b)
        local fs = MakeLabel(rc, text, 12, r or C.text.r, g or C.text.g, b or C.text.b)
        fs:SetPoint("TOPLEFT", 0, y); fs:SetWidth(W); fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(true) end
        y = y - math.max(14, math.ceil(fs:GetStringHeight() or 14)) - 6
    end
    line(c.loot and ("This core plays: " .. c.loot) or "No loot rule set for this core yet.")
    line("Every guild of the alliance sees this rule. The loot window's own rules (rolls, council, points) stay each guild's own.",
        C.label.r, C.label.g, C.label.b)
    if X.can then
        local inp = A.input(X, rc, 340, "For example: Loot council, or Master loot")
        inp:SetPoint("TOPLEFT", 0, y)
        inp:SetText(c.loot or "")
        local save = track(CreateButton(rc, "Save", 60, 22)); save:SetPoint("LEFT", inp, "RIGHT", 4, 0)
        save:SetScript("OnClick", function()
            if ac:SetLoot(c.id, inp:GetText()) then inp:ClearFocus(); say("Loot rule saved.") end
            X.Refresh()
        end)
        y = y - 30
    end
    return y
end

---------------------------------------------------------------- config
function A.configTab(X, c, y)
    local S, rc, track, say = X.S, X.rc, X.track, X.say
    local ac = X.AC()
    local W = math.max(200, rc:GetWidth() or 0)
    local col = 150
    local function formLabel(text)
        local l = MakeLabel(rc, text, 12, C.text.r, C.text.g, C.text.b); l:SetPoint("TOPLEFT", 0, y - 4)
    end

    y = MakeSectionHeader(rc, L["General"], y)
    formLabel("Name:")
    local rn = A.input(X, rc, 200, c.name); rn:SetPoint("TOPLEFT", col, y)
    local rb = track(CreateButton(rc, "Rename", 70, 22)); rb:SetPoint("LEFT", rn, "RIGHT", 4, 0)
    rb:SetScript("OnClick", function()
        if ac:Rename(c.id, rn:GetText()) then rn:SetText(""); rn:ClearFocus(); say("Renamed.") end
        X.Refresh()
    end)
    y = y - 30

    formLabel(L["Raid format:"])
    local sx = col
    for _, n in ipairs({ 10, 20, 40 }) do
        local b = track(CreateButton(rc, string.format(L["%d-man"], n), 70, 22)); b:SetPoint("TOPLEFT", sx, y)
        UI:SetSelected(b, n == c.size)
        b:SetScript("OnClick", function() ac:SetSize(c.id, n); X.Refresh() end)
        sx = sx + 74
    end
    y = y - 30

    formLabel("Who can edit:")
    local officer = GuildOS:IsOfficer()
    local e1 = track(CreateButton(rc, "Officers and raid leaders", 190, 22)); e1:SetPoint("TOPLEFT", col, y)
    local e2 = track(CreateButton(rc, "Officers only", 130, 22)); e2:SetPoint("LEFT", e1, "RIGHT", 6, 0)
    pickFace(e1, c.edit ~= "officer"); pickFace(e2, c.edit == "officer")
    e1:SetAlpha(officer and 1 or 0.5); e2:SetAlpha(officer and 1 or 0.5)
    e1:SetScript("OnClick", function() if not ac:SetEdit(c.id, "raid") then say("Only an officer can change who edits.", true) end X.Refresh() end)
    e2:SetScript("OnClick", function() if not ac:SetEdit(c.id, "officer") then say("Only an officer can change who edits.", true) end X.Refresh() end)
    y = y - 28
    local en = MakeLabel(rc, "Officers of every guild can always edit. Only an officer can change this.", 11, C.label.r, C.label.g, C.label.b)
    en:SetPoint("TOPLEFT", col, y); y = y - 22

    y = MakeSectionHeader(rc, "Copy from another alliance core", y)
    local opts = {}
    for _, o in ipairs(ac:List()) do if o.id ~= c.id then opts[#opts + 1] = { value = o.id, text = o.name } end end
    if #opts == 0 then
        local l = MakeLabel(rc, "There is no other alliance core to copy from.", 11, C.label.r, C.label.g, C.label.b)
        l:SetPoint("TOPLEFT", 0, y); y = y - 22
    else
        local dd = track(CreateDropdown(rc, 240, 22)); dd:SetPoint("TOPLEFT", 0, y)
        dd:SetPlaceholder("Pick a core...")
        dd:SetOptions(opts)
        if S.copyFrom and not ac:Get(S.copyFrom) then S.copyFrom = nil end
        dd:SetValue(S.copyFrom)
        dd.onSelect = function(_, v) S.copyFrom = v end
        local cb = track(CreateButton(rc, "Copy members", 110, 22)); cb:SetPoint("LEFT", dd, "RIGHT", 6, 0)
        cb:SetScript("OnClick", function()
            if not S.copyFrom then say("Pick a core to copy from first.", true) return end
            local n = ac:CopyFrom(c.id, S.copyFrom)
            say(n > 0 and (n .. " added.") or "Everyone on that core is here already.")
            X.Refresh()
        end)
        y = y - 28
        local l = MakeLabel(rc, "Adds everyone on that core who is not on this one yet.", 11, C.label.r, C.label.g, C.label.b)
        l:SetPoint("TOPLEFT", 0, y); y = y - 22
    end

    y = MakeSectionHeader(rc, "Recent changes", y)
    local lines = ac:Changes(c.id)
    if #lines == 0 then
        local l = MakeLabel(rc, "Nothing changed here yet.", 11, C.label.r, C.label.g, C.label.b); l:SetPoint("TOPLEFT", 0, y)
        y = y - 20
    end
    for i = 1, math.min(12, #lines) do
        local e = lines[i]
        local l = MakeLabel(rc, string.format("%s  %s%s", GuildOS.TimeAgo and GuildOS:TimeAgo(e.at) or "", e.t, e.by and ("  (" .. e.by .. ")") or ""),
            11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        l:SetPoint("TOPLEFT", 0, y); l:SetWidth(W); l:SetJustifyH("LEFT")
        if l.SetWordWrap then l:SetWordWrap(false) end
        y = y - 16
    end
    y = y - 6

    y = MakeSectionHeader(rc, "Delete", y)
    local del = track(dangerFace(UI:CreateButton(rc, "Delete core", 110, 22))); del:SetPoint("TOPLEFT", 0, y)
    del:SetScript("OnClick", function()
        if del.armed ~= c.id then
            del.armed = c.id; setLabel(del, "Click again")
            say("Deleting removes " .. c.name .. " for every guild of the alliance. Click again to confirm.", true)
            return
        end
        del.armed = nil
        if ac:Delete(c.id) then S.sel = nil; say(c.name .. " deleted.") end
        X.Refresh()
    end)
    return y - 30
end

function GuildOS:CreateAllianceCoresPanel(panel)
    local AC = function() return GuildOS.AllianceCores end
    local S = { sel = nil, size = 20, role = "rdps", tab = "roster", askRole = "rdps", days = {}, times = {}, pick = {}, sortKey = nil, sortDir = 1 }
    local LW = 270

    ------------------------------------------------------------ left: the list
    local left = CreateFrame("Frame", nil, panel)
    left:SetPoint("TOPLEFT", 0, 0); left:SetPoint("BOTTOMLEFT", 0, 0); left:SetWidth(LW)
    local title = UI:CreateSectionTitle(left, nice("ALLIANCE CORES"), true)
    serif(title, 22, "serifBold"); title:SetPoint("TOPLEFT", 0, -GAP)
    local sub = MakeLabel(left, "Shared by every guild of the alliance.", 11, C.label.r, C.label.g, C.label.b)
    sub:SetPoint("TOPLEFT", 0, -(GAP + HEAD_H)); sub:SetPoint("RIGHT", left, "RIGHT", -GAP, 0); sub:SetJustifyH("LEFT")
    local div = left:CreateTexture(nil, "ARTWORK"); div:SetTexture(WHITE); UI:Hairline(div, "Width")
    div:SetPoint("TOPRIGHT", 0, 0); div:SetPoint("BOTTOMRIGHT", 0, 0); div:SetVertexColor(C.line.r, C.line.g, C.line.b, 1)

    local newInput = MakeInput(left, LW - 120 - GAP, false, "New core name")
    newInput:SetPoint("TOPLEFT", 0, -(GAP + HEAD_H + 24))
    local sizeBtn = CreateButton(left, "20", 44, 22); sizeBtn:SetPoint("LEFT", newInput, "RIGHT", 4, 0)
    local createBtn = CreateButton(left, "Create", 60, 22); createBtn:SetPoint("LEFT", sizeBtn, "RIGHT", 4, 0)
    local listTop = GAP + HEAD_H + 54
    local listScroll, listContent = UI:CreateScrollFrame(left, nil)
    listScroll:SetPoint("TOPLEFT", 0, -listTop); listScroll:SetPoint("BOTTOMRIGHT", -GAP, 8)
    UI:BindScrollChildWidth(listScroll, listContent)
    local emptyLbl = MakeLabel(listContent, "No alliance cores yet.", 12, C.label.r, C.label.g, C.label.b)
    emptyLbl:SetPoint("TOPLEFT", 4, -4)

    ------------------------------------------------------------ right: the core picked
    -- 1.51.65: the guild core screen's layout: a header, the sub-tabs Roster, Requests, Rule and Config, and under
    -- Roster the role meters, open slots, ready bar, coverage, the sortable member table, and who could join.
    local right = CreateFrame("Frame", nil, panel)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP * 2, 0); right:SetPoint("BOTTOMRIGHT", 0, 0)
    local status = MakeLabel(right, "", 11); status:SetPoint("TOPRIGHT", -GAP, -GAP)
    local header = CreateFrame("Frame", nil, right)
    header:SetPoint("TOPLEFT", 0, -GAP); header:SetPoint("TOPRIGHT", -GAP, -GAP); header:SetHeight(HEADER_H)
    local barTop = GAP + HEADER_H + 4
    local subBar = CreateFrame("Frame", nil, right)
    subBar:SetPoint("TOPLEFT", 0, -barTop); subBar:SetPoint("TOPRIGHT", 0, -barTop); subBar:SetHeight(SUBBAR_H)
    UI:StyleSubTabBar(subBar)
    local rScroll, rc = UI:CreateScrollFrame(right, nil)
    rScroll:SetPoint("TOPLEFT", 0, -(barTop + SUBBAR_H + GAP)); rScroll:SetPoint("BOTTOMRIGHT", SCROLL_R, 0)
    UI:BindScrollChildWidth(rScroll, rc)
    local noSel = MakeLabel(rc, "Select or create an alliance core on the left.", 12, C.label.r, C.label.g, C.label.b)
    noSel:SetPoint("TOPLEFT", 0, 0)

    local widgets = {}
    local X = { S = S, AC = AC, rc = rc }
    function X.track(w) widgets[#widgets + 1] = w; return w end
    function X.say(msg, warn)
        status:SetText(msg or "")
        local col = warn and C.warn or C.textSoft
        status:SetTextColor(col.r, col.g, col.b)
    end
    local function clearRight()
        for _, w in ipairs(widgets) do if w.Hide then w:Hide() end end
        widgets = {}
        for _, region in pairs({ rc:GetRegions() }) do region:Hide() end
        for _, region in pairs({ header:GetRegions() }) do region:Hide() end
    end

    local TABS = { { "roster", "Roster" }, { "req", "Requests" }, { "rule", "Rule" }, { "cfg", "Config" } }
    local function drawRight(c)
        clearRight()
        if not c then
            noSel:Show(); rc:SetHeight(60)
            return
        end
        local ac = AC()
        X.can = ac:CanEdit(c)
        if S.lastCore ~= c.id then S.pick = {}; S.lastCore = c.id end
        if S.tab == "cfg" and not X.can then S.tab = "roster" end

        local t = UI:CreateTitle(header, c.name, 15)
        serif(t, 22, "serifBold", CREAM)
        t:SetPoint("LEFT", 0, 0)
        local badge = X.track(UI:CreateBadge(header, "Alliance"))
        badge:SetPoint("LEFT", t, "RIGHT", 10, 0)
        local meta = MakeLabel(header, string.format("%d-man  \194\183  made by %s  \194\183  last change by %s %s%s",
            c.size, c.owner or "?", c.by or "?", GuildOS.TimeAgo and GuildOS:TimeAgo(c.at) or "",
            c.edit == "officer" and "  \194\183  officers only edit" or ""), 11, C.label.r, C.label.g, C.label.b)
        meta:SetPoint("LEFT", badge, "RIGHT", 10, 0)

        local nReq = X.can and #ac:Requests(c.id) or 0
        local prev
        for _, tb in ipairs(TABS) do
            if not (tb[1] == "cfg" and not X.can) then
                local label = tb[2]
                if tb[1] == "req" and nReq > 0 then label = string.format(L["Requests (%d)"], nReq) end
                local b
                local on = tb[1] == S.tab
                if artOn() then
                    b = X.track(CreateButton(subBar, label, 100, 22))
                    faceBtn(b, on and "ld_btn_gold" or "ld_btn_dark", on and { 0.20, 0.12, 0.04 } or nil)
                    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", 4, 0) end
                else
                    b = X.track(UI:CreateTab(subBar, label, 90, true))
                    if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("LEFT", 4, 0) end
                    b:SetActive(on)
                end
                b:SetScript("OnClick", function() S.tab = tb[1]; X.Refresh() end)
                prev = b
            end
        end

        local y = 0
        if S.tab == "req" then y = A.requestsTab(X, c, y)
        elseif S.tab == "rule" then y = A.ruleTab(X, c, y)
        elseif S.tab == "cfg" then y = A.configTab(X, c, y)
        else y = A.rosterTab(X, c, y) end
        rc:SetHeight(math.abs(y) + 20)
    end

    local coreRows = {}
    local function coreRow(i)
        local r = coreRows[i]
        if r then return r end
        r = CreateFrame("Button", nil, listContent)
        r:SetHeight(CORE_ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetTexture(WHITE)
        r.t = MakeLabel(r, "", 13, C.text.r, C.text.g, C.text.b); r.t:SetPoint("TOPLEFT", 8, -4)
        r.s = MakeLabel(r, "", 11, C.label.r, C.label.g, C.label.b); r.s:SetPoint("TOPLEFT", 8, -19)
        r:SetScript("OnClick", function(self) S.sel = self.id; X.Refresh() end)
        coreRows[i] = r
        return r
    end

    function X.Refresh()
        local ac = AC()
        if not ac then return end
        local can0 = ac:CanEdit()
        for _, w in ipairs({ newInput, sizeBtn, createBtn }) do w:SetShown(can0) end
        setLabel(sizeBtn, tostring(S.size))
        local list = ac:List()
        if S.sel and not ac:Get(S.sel) then S.sel = nil end
        if not S.sel and list[1] then S.sel = list[1].id end
        emptyLbl:SetShown(#list == 0)
        local y = 0
        for i, c in ipairs(list) do
            local r = coreRow(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y)
            r.id = c.id
            r.t:SetText(c.name)
            r.s:SetText(string.format("%d / %d  \194\183  %s", ac:Counts(c.id).total, c.size, c.owner or "?"))
            local on = c.id == S.sel
            r.bg:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, on and 0.18 or (i % 2 == 0 and 0.04 or 0))
            r:Show()
            y = y + CORE_ROW_H + 2
        end
        for i = #list + 1, #coreRows do coreRows[i]:Hide() end
        listContent:SetHeight(math.max(y, 1))
        local c = S.sel and ac:Get(S.sel)
        noSel:SetShown(not c)
        drawRight(c)
    end
    local Refresh = X.Refresh

    sizeBtn:SetScript("OnClick", function()
        S.size = (S.size == 10 and 20) or (S.size == 20 and 40) or 10
        Refresh()
    end)
    createBtn:SetScript("OnClick", function()
        local c, err = AC():Create(newInput:GetText(), S.size)
        if c then S.sel = c.id; newInput:SetText(""); newInput:ClearFocus(); X.say("Core made. Every guild of the alliance gets it.")
        else X.say(err, true) end
        Refresh()
    end)

    if GuildOS.AllianceCores then GuildOS.AllianceCores:Listen(function() if panel:IsVisible() and not S.typing then Refresh() end end) end
    panel:HookScript("OnShow", Refresh)
    Refresh()
    return Refresh
end

-- The Cores screen (the Raids tab, the Cores windows): a toggle between this guild's own cores and the
-- alliance's shared ones. A character in no alliance sees its guild's cores alone, as before.
function GuildOS:CreateCoresPanel(panel)
    local ally = GuildOS.Alliance
    local inPact = ally and ally.Get and ally:Get()
    local narrow = GuildOS.NarrowMode and GuildOS:NarrowMode() == "pact"
    local BAR = 30
    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", 0, 0); bar:SetPoint("TOPRIGHT", 0, 0); bar:SetHeight(BAR)
    local guildBtn = CreateButton(bar, "Guild cores", 120, 26); guildBtn:SetPoint("LEFT", 0, 0)
    local allyBtn = CreateButton(bar, "Alliance cores", 130, 26); allyBtn:SetPoint("LEFT", guildBtn, "RIGHT", 6, 0)
    local guildHost = CreateFrame("Frame", nil, panel)
    guildHost:SetPoint("TOPLEFT", 0, -(BAR + 4)); guildHost:SetPoint("BOTTOMRIGHT", 0, 0)
    local allyHost = CreateFrame("Frame", nil, panel)
    allyHost:SetPoint("TOPLEFT", 0, -(BAR + 4)); allyHost:SetPoint("BOTTOMRIGHT", 0, 0)
    GuildOS:CreateGuildCoresPanel(guildHost)
    local ok, err = pcall(GuildOS.CreateAllianceCoresPanel, GuildOS, allyHost)
    if not ok then
        local e = MakeLabel(allyHost, "Alliance cores could not open: " .. tostring(err), 12, 1, 0.4, 0.4)
        e:SetPoint("TOPLEFT", 0, -8)
    end
    local db = GuildOS.db
    local mode = (db and db.coresView) or (narrow and "alliance" or "guild")
    local function show(m)
        if m == "alliance" and not (ally and ally:Get()) then m = "guild" end
        mode = m
        if db then db.coresView = m end
        guildHost:SetShown(m == "guild"); allyHost:SetShown(m == "alliance")
        pickFace(guildBtn, m == "guild"); pickFace(allyBtn, m == "alliance")
    end
    guildBtn:SetScript("OnClick", function() show("guild") end)
    allyBtn:SetScript("OnClick", function() show("alliance") end)
    allyBtn:SetShown(inPact and true or false)
    panel:HookScript("OnShow", function()
        allyBtn:SetShown((ally and ally:Get()) and true or false)
        show(mode)
    end)
    show(mode)
    GuildOS.ShowCoresView = show
end
