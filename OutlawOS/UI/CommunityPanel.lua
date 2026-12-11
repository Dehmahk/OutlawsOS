----------------------------------------------------------------------
-- Guild OS - Guild Hub + DKP panels
-- Brings the community/loot features into the main window as real tabs
-- instead of slash-only popups:
--   * Guild hub: Activity feed, Bulletin board, Polls (sub-tabs)
--   * DKP: standings + officer controls
-- Renders from the module data APIs (Rule 3 / Rule 10).
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L
local WHITE = "Interface\\Buttons\\WHITE8x8"
local TAB_H = 28        -- UI:CreateTab's fixed height
local TAB_MIN_W = 70    -- narrowest a sub-tab may be drawn
local TAB_PAD = 20      -- label padding inside a sub-tab
-- Every sub-tab lays out on the same grid (#371): content flush with the sub-tab bar's left edge,
-- its first line GAP under the sub-panel's top, blocks GAP apart, and a later section title with
-- room over it for its rule.
local GAP = UI.GAP
local SECTION_SPACE = 20   -- over a later UI:CreateSectionTitle: its rule sits 12px above it
local FIELD_H = 24         -- a one-line field, and the button beside it

----------------------------------------------------------------------
-- Shared builders
----------------------------------------------------------------------
-- A scroll list filling the panel under `top`: a region it hangs GAP below, or an offset from the
-- panel's top (GAP by default). Its child keeps the list's width, less the scroll bar's gutter, and
-- every row hangs from both top corners, so a tab built hidden (0 wide) still lays out (#371).
local function makeScroll(panel, name, top)
    local holder = CreateFrame("Frame", nil, panel)
    if type(top) == "table" then
        holder:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -GAP)
    else
        holder:SetPoint("TOPLEFT", 0, -(top or GAP))
    end
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    local scroll, child = UI:CreateScrollFrame(holder, name)
    scroll:SetAllPoints()
    UI:BindScrollChildWidth(scroll, child)
    return holder, child
end

local function clear(child)
    for _, c in pairs({ child:GetChildren() }) do c:Hide() end
    for _, r in pairs({ child:GetRegions() }) do r:Hide() end
end

----------------------------------------------------------------------
-- ACTIVITY sub-panel: what has happened in the guild, as a timeline (Digest:Activity). A window and a
-- filter; a summary card; what is open now; the people in it; and a click that goes where the line is.
----------------------------------------------------------------------
local ACT_ROW_H = 20
local ACT_WINDOWS = {
    { key = "new", label = L["New"] },
    { key = "7", label = L["7 days"] },
    { key = "30", label = L["30 days"] },
}
local ACT_FILTERS = {
    { key = "all", label = L["All"] },
    { key = "people", label = L["People"], cats = { members = true, leveling = true } },
    { key = "raids", label = L["Raids"], cats = { raids = true } },
    { key = "loot", label = L["Loot"], cats = { loot = true } },
    { key = "clears", label = L["Clears"], cats = { clears = true } },
}
local ACT_TRUNCATE = 110     -- a line longer than this is cut, and its full text is in the tooltip
local ACT_NAMES_TIP = 20     -- names listed in a tooltip before "and N more"
local NAMES_SHOWN_UI = 3     -- a line names this many people in full; more are counted (as Digest)

local function toneColor(tone)
    if tone == "good" then return C.ok end
    if tone == "bad" then return C.danger end
    if tone == "gold" then return C.gold end
    return C.silver
end

local function setColor(fs, c)
    fs:SetTextColor(c.r, c.g, c.b)
end

-- One pooled row: a time, a dot, the line, and a button where the line can go.
local function actRow(child)
    local r = CreateFrame("Frame", nil, child)
    r:SetHeight(ACT_ROW_H)
    r:EnableMouse(true)
    r.time = UI:CreateText(r, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    r.time:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.time:SetWidth(84)
    r.time:SetJustifyH("LEFT")
    r.dot = UI:CreateText(r, "*", 12, C.silver.r, C.silver.g, C.silver.b)
    r.dot:SetPoint("LEFT", r, "LEFT", 88, 0)
    r.text = UI:CreateText(r, "", 12, C.text.r, C.text.g, C.text.b)
    r.text:SetPoint("LEFT", r, "LEFT", 102, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.btn = UI:CreateButton(r, "", 84, 18)
    UI:SetButtonVariant(r.btn, "ghost")
    r.btn:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:ClearLines()
        if self.tip.title then GameTooltip:AddLine(self.tip.title, 1, 1, 1, true) end
        for _, line in ipairs(self.tip.lines) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

-- A small window to copy the summary from (Ctrl+C), for pasting into Discord.
local copyFrame
local function showCopy(text)
    if not copyFrame then
        local f = CreateFrame("Frame", "GuildOSActivityCopy", UIParent, "BackdropTemplate")
        f:SetSize(460, 300)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = UI:Edge(f) })
        f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        f.title = UI:CreateTitle(f, L["Copy the summary"], 14)
        f.title:SetPoint("TOPLEFT", 16, -14)
        f.hint = UI:CreateText(f, L["Press Ctrl+C to copy it, then paste it into Discord."], 11, C.silver.r, C.silver.g, C.silver.b)
        f.hint:SetPoint("TOPLEFT", 16, -36)
        local close = UI:CreateCloseButton(f)
        close:SetPoint("TOPRIGHT", -8, -8)
        close:SetScript("OnClick", function() f:Hide() end)
        local box = CreateFrame("EditBox", nil, f)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject("GameFontHighlightSmall")
        box:SetPoint("TOPLEFT", 16, -60)
        box:SetPoint("BOTTOMRIGHT", -16, 16)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        f.box = box
        copyFrame = f
    end
    copyFrame.box:SetText(text or "")
    copyFrame:Show()
    copyFrame.box:SetFocus()
    copyFrame.box:HighlightText()
end

----------------------------------------------------------------------
-- ACTIVITY, the art version (OutlawOS look): the range and the filters on one bar, a framed card with the
-- four numbers, what is open now, what is coming and the next achievement; a band for the newest members and
-- the Bulletin's notices; and the timeline in a frame, one roomy row per line with its picture. A row that
-- goes somewhere is clicked to go there; hovering shows the names. The data is Digest:Activity's, as before.
----------------------------------------------------------------------
local ACT_ICON = {
    join = "INV_Misc_GroupNeedMore", leave = "Ability_Rogue_Feint", kick = "Ability_Rogue_Feint",
    level = "Spell_Holy_SurgeOfLight", ding = "Spell_Holy_SurgeOfLight", clear = "INV_Sword_04",
    raid = "INV_Misc_Head_Dragon_01", loot = "INV_Misc_Bag_10", achv = "INV_Jewelry_Talisman_01",
    attune = "INV_Misc_Key_14", points = "INV_Misc_Coin_02", poll = "INV_Misc_Note_02",
}
local ACT_CAT_ICON = {
    members = "INV_Misc_GroupNeedMore", leveling = "Spell_Holy_SurgeOfLight", clears = "INV_Sword_04",
    raids = "INV_Misc_Head_Dragon_01", loot = "INV_Misc_Bag_10", achievements = "INV_Jewelry_Talisman_01",
    polls = "INV_Misc_Note_02", you = "Spell_Holy_SealOfMight",
}
-- by the words of the line first, where its kind is not one listed
local ACT_TEXT_ICON = {
    { "achievement", "INV_Jewelry_Talisman_01" }, { "reached level", "Spell_Holy_SurgeOfLight" },
    { "reached 60", "Spell_Holy_SurgeOfLight" }, { " joined", "INV_Misc_GroupNeedMore" }, { " left", "Ability_Rogue_Feint" },
    { "removed", "Ability_Rogue_Feint" }, { "cleared", "INV_Sword_04" }, { "looted", "INV_Misc_Bag_10" },
    { "attun", "INV_Misc_Key_14" }, { "poll", "INV_Misc_Note_02" }, { "raid", "INV_Misc_Head_Dragon_01" },
}
local function actIcon(e)
    local name = ACT_ICON[e.kind or ""]
    if not name then
        local t = tostring(e.text or ""):lower()
        for _, p in ipairs(ACT_TEXT_ICON) do if t:find(p[1], 1, true) then name = p[2] break end end
    end
    return "Interface\\Icons\\" .. (name or ACT_CAT_ICON[e.cat or ""] or "INV_Misc_Note_01")
end
local function actClock(ts, withDay)
    local t = date("*t", ts)
    local s
    if GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1" then s = string.format("%02d:%02d", t.hour, t.min)
    else
        local h = t.hour % 12
        if h == 0 then h = 12 end
        s = string.format("%d:%02d %s", h, t.min, t.hour >= 12 and "PM" or "AM")
    end
    return withDay and (date("%a ", ts) .. s) or s
end

local function BuildActivitySubArt(panel)
    local hub = panel:GetParent()
    local Digest = GuildOS.Digest
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, ROW = 40 }
    local S = { window = "7", filter = "all", off = 0, copy = "" }
    local W, H = { rows = {} }, {}
    local refresh

    function H.T(p, size, col, kind, justify)
        local fs = p:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    function H.btn(p, w, h, tex, label, size)
        local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 16, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 30)) end
        return b
    end
    function H.dot(p, size)
        local d = p:CreateTexture(nil, "ARTWORK"); d:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); d:SetSize(size, size)
        return d
    end

    ------------------------------------------------------------------ the bar
    W.bar = CreateFrame("Frame", nil, panel); W.bar:SetPoint("TOPLEFT", 12, -8); W.bar:SetPoint("TOPRIGHT", -12, -8); W.bar:SetHeight(34)
    W.win, W.flt = {}, {}
    local prev
    for _, w in ipairs(ACT_WINDOWS) do
        local b = H.btn(W.bar, 90, 34, "ld_btn_dark", w.label, 16); b:Fit(84)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", 0, 0) end
        b:SetScript("OnClick", function() S.window = w.key; S.off = 0; refresh() end)
        W.win[w.key] = b; prev = b
    end
    for i, fl in ipairs(ACT_FILTERS) do
        local b = H.btn(W.bar, 90, 34, "ld_btn_dark", fl.label, 16); b:Fit(80)
        b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 16 or 4, 0)
        b:SetScript("OnClick", function() S.filter = fl.key; S.off = 0; refresh() end)
        W.flt[fl.key] = b; prev = b
    end
    W.copyB = H.btn(W.bar, 150, 34, "ld_btn_dark", L["Copy summary"], 16); W.copyB:Fit(140); W.copyB:SetPoint("RIGHT", 0, 0)
    W.copyB:SetScript("OnClick", function() showCopy(S.copy) end)
    W.markB = H.btn(W.bar, 150, 34, "ld_btn_dark", L["Mark all read"], 16); W.markB:Fit(140); W.markB:SetPoint("RIGHT", W.copyB, "LEFT", -6, 0)
    W.markB:SetScript("OnClick", function() if Digest then Digest:MarkActivitySeen() end; refresh() end)

    ------------------------------------------------------------------ the card
    W.card = Art.Ornate(panel, 24); W.card:SetPoint("TOPLEFT", W.bar, "BOTTOMLEFT", 0, -8); W.card:SetPoint("TOPRIGHT", W.bar, "BOTTOMRIGHT", 0, -8)
    W.card:SetHeight(96)
    W.nums = {}
    for i, t in ipairs({ L["Joined"], L["Raids"], L["Looted"], L["Cleared"] }) do
        local n = H.T(W.card, 34, K.CREAM, "serifBold", "CENTER"); n:SetPoint("TOP", W.card, "TOPLEFT", 24 + (i - 0.5) * 170, -14)
        local l = H.T(W.card, 17, K.IVORY, nil, "CENTER"); l:SetPoint("TOP", n, "BOTTOM", 0, -4); l:SetText(t)
        if i < 4 then
            local sep = W.card:CreateTexture(nil, "ARTWORK"); sep:SetColorTexture(0.75, 0.58, 0.32, 0.35); sep:SetWidth(1)
            sep:SetPoint("TOP", W.card, "TOPLEFT", 24 + i * 170, -16); sep:SetHeight(64)
        end
        W.nums[i] = n
    end
    local sep2 = W.card:CreateTexture(nil, "ARTWORK"); sep2:SetColorTexture(0.75, 0.58, 0.32, 0.35); sep2:SetWidth(1)
    sep2:SetPoint("TOP", W.card, "TOPLEFT", 24 + 4 * 170 + 10, -16); sep2:SetHeight(64)
    local mx = 24 + 4 * 170 + 30
    W.openIc = W.card:CreateTexture(nil, "ARTWORK"); W.openIc:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore"); W.openIc:SetSize(20, 20)
    W.openIc:SetPoint("TOPLEFT", mx, -22); W.openIc:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.openT = H.T(W.card, 16, K.IVORY); W.openT:SetPoint("LEFT", W.openIc, "RIGHT", 8, 0)
    W.openB = CreateFrame("Button", nil, W.card); W.openB:SetAllPoints(W.openT)
    W.openB:SetScript("OnClick", function() UI:OpenWindow("groups", "active") end)
    W.soonIc = W.card:CreateTexture(nil, "ARTWORK"); W.soonIc:SetTexture("Interface\\Icons\\INV_Misc_Note_01"); W.soonIc:SetSize(20, 20)
    W.soonIc:SetPoint("TOPLEFT", mx, -56); W.soonIc:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.soonT = H.T(W.card, 16, K.IVORY); W.soonT:SetPoint("LEFT", W.soonIc, "RIGHT", 8, 0)
    W.soonB = CreateFrame("Button", nil, W.card); W.soonB:SetAllPoints(W.soonT)
    W.soonB:SetScript("OnClick", function() UI:OpenWindow("calendar") end)
    W.sep3 = W.card:CreateTexture(nil, "ARTWORK"); W.sep3:SetColorTexture(0.75, 0.58, 0.32, 0.35); W.sep3:SetWidth(1)
    W.sep3:SetPoint("TOPRIGHT", -330, -16); W.sep3:SetHeight(64)
    W.nextT = H.T(W.card, 17, K.CREAM); W.nextT:SetPoint("TOPLEFT", W.sep3, "TOPRIGHT", 18, -4); W.nextT:SetPoint("RIGHT", -20, 0)
    W.nextN = H.T(W.card, 16, K.IVORY); W.nextN:SetPoint("TOPLEFT", W.nextT, "BOTTOMLEFT", 0, -4)
    W.track = W.card:CreateTexture(nil, "ARTWORK"); W.track:SetColorTexture(0, 0, 0, 0.6); W.track:SetHeight(8)
    W.track:SetPoint("TOPLEFT", W.nextN, "BOTTOMLEFT", 0, -6); W.track:SetPoint("RIGHT", -24, 0)
    W.fill = W.card:CreateTexture(nil, "ARTWORK", nil, 2); W.fill:SetTexture(Art.Tex("tv_bar")); W.fill:SetHeight(8); W.fill:SetPoint("LEFT", W.track, "LEFT")
    W.nextHit = CreateFrame("Button", nil, W.card); W.nextHit:SetPoint("TOPLEFT", W.sep3, "TOPRIGHT", 0, 0); W.nextHit:SetPoint("BOTTOMRIGHT", -10, 10)
    W.nextHit:SetScript("OnClick", function() UI:OpenWindow("guild", "achievements") end)

    ------------------------------------------------------------------ the band
    W.band = CreateFrame("Frame", nil, panel); W.band:SetPoint("TOPLEFT", W.card, "BOTTOMLEFT", 0, -8); W.band:SetPoint("TOPRIGHT", W.card, "BOTTOMRIGHT", 0, -8)
    W.band:SetHeight(46)
    local bbg = W.band:CreateTexture(nil, "BACKGROUND"); bbg:SetColorTexture(0.06, 0.14, 0.24, 0.85); bbg:SetAllPoints()
    local bln = W.band:CreateTexture(nil, "BORDER"); bln:SetColorTexture(0.75, 0.58, 0.32, 0.45); bln:SetHeight(1); bln:SetPoint("BOTTOMLEFT"); bln:SetPoint("BOTTOMRIGHT")
    local bln2 = W.band:CreateTexture(nil, "BORDER"); bln2:SetColorTexture(0.75, 0.58, 0.32, 0.45); bln2:SetHeight(1); bln2:SetPoint("TOPLEFT"); bln2:SetPoint("TOPRIGHT")
    W.welIc = W.band:CreateTexture(nil, "ARTWORK"); W.welIc:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore"); W.welIc:SetSize(22, 22)
    W.welIc:SetPoint("LEFT", 16, 0); W.welIc:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.welT = H.T(W.band, 16, K.IVORY); W.welT:SetPoint("LEFT", W.welIc, "RIGHT", 10, 0)
    W.rosterB = H.btn(W.band, 100, 30, "ld_btn_dark", L["Roster"], 15); W.rosterB:Fit(90); W.rosterB:SetPoint("LEFT", W.welT, "RIGHT", 14, 0)
    W.rosterB:SetScript("OnClick", function() UI:OpenWindow("roster") end)
    W.bulB = H.btn(W.band, 150, 30, "ld_btn_dark", L["Open Bulletin"], 15); W.bulB:Fit(140); W.bulB:SetPoint("RIGHT", -10, 0)
    W.bulB:SetScript("OnClick", function() UI:OpenWindow("guild", "bulletin") end)
    W.bulT = H.T(W.band, 16, { 1, 0.6, 0.25 }, nil, "RIGHT"); W.bulT:SetPoint("RIGHT", W.bulB, "LEFT", -12, 0)
    W.bulIc = H.dot(W.band, 18); W.bulIc:SetVertexColor(1, 0.55, 0.15); W.bulIc:SetPoint("RIGHT", W.bulT, "LEFT", -8, 0)

    ------------------------------------------------------------------ the timeline
    W.list = Art.Ornate(panel, 26)
    W.list:SetPoint("TOPLEFT", W.band, "BOTTOMLEFT", 0, -8); W.list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)
    W.area = CreateFrame("Frame", nil, W.list); W.area:SetPoint("TOPLEFT", 10, -8); W.area:SetPoint("BOTTOMRIGHT", -10, 22)
    W.area:EnableMouseWheel(true)
    W.area:SetScript("OnMouseWheel", function(_, d) S.off = math.max(0, S.off - d * 3); refresh() end)
    W.more = H.T(W.list, 13, K.SOFT, nil, "RIGHT"); W.more:SetPoint("BOTTOMRIGHT", -22, 6)
    W.empty = H.T(W.area, 17, K.SOFT, nil, "CENTER"); W.empty:SetPoint("TOP", 0, -30)

    function H.row(i)
        if W.rows[i] then return W.rows[i] end
        local r = CreateFrame("Button", nil, W.area); r:SetHeight(K.ROW)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * K.ROW); r:SetPoint("RIGHT", W.area, "RIGHT", 0, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.ln = r:CreateTexture(nil, "BORDER"); r.ln:SetColorTexture(0.75, 0.58, 0.32, 0.18); r.ln:SetHeight(1)
        r.ln:SetPoint("BOTTOMLEFT"); r.ln:SetPoint("BOTTOMRIGHT")
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetColorTexture(1, 0.85, 0.55, 0.07); r.hl:SetAllPoints()
        r.head = H.T(r, 20, K.HEAD, "serifBold"); r.head:SetPoint("LEFT", 8, 0)
        r.time = H.T(r, 17, K.GOLD, nil, "RIGHT"); r.time:SetPoint("LEFT", 8, 0); r.time:SetWidth(120)
        r.dot = H.dot(r, 7); r.dot:SetPoint("LEFT", 142, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 162, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.text = H.T(r, 17, K.CREAM); r.text:SetPoint("LEFT", r.icon, "RIGHT", 10, 0); r.text:SetPoint("RIGHT", -40, 0)
        r.go = r:CreateTexture(nil, "ARTWORK"); r.go:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow"); r.go:SetSize(16, 16); r.go:SetPoint("RIGHT", -14, 0)
        r:SetScript("OnClick", function(self) local e = self.entry; if e and e.tab then UI:OpenWindow(e.tab[1], e.tab[2]) end end)
        r:SetScript("OnEnter", function(self)
            local e = self.entry
            if not e then return end
            local names = e.names or {}
            local long = #(e.text or "") > ACT_TRUNCATE
            if #names == 0 and not long and not e.tab then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:AddLine(e.text or "", 1, 1, 1, true)
            for i2, nm in ipairs(names) do
                if i2 > ACT_NAMES_TIP then GameTooltip:AddLine(string.format(L["and %d more"], #names - ACT_NAMES_TIP), 0.7, 0.7, 0.7); break end
                GameTooltip:AddLine(nm, 0.85, 0.85, 0.85)
            end
            if e.tab then GameTooltip:AddLine(L["Click to open it."], 0.98, 0.80, 0.42) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        W.rows[i] = r
        return r
    end
    -- a line with the names it mentions picked out
    function H.lit(e)
        local text = e.text or ""
        for k, nm in ipairs(e.names or {}) do
            if k > NAMES_SHOWN_UI then break end
            if type(nm) == "string" and nm ~= "" then
                local plain = nm:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                local esc = plain:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
                text = text:gsub(esc, "|cffe8c46a" .. plain .. "|r", 1)
            end
        end
        return text
    end
    function H.paintRow(r, it, idx, todayStart)
        r.entry = nil
        if it.head then
            r.head:SetText(it.head); r.head:Show()
            r.time:Hide(); r.dot:Hide(); r.icon:Hide(); r.text:Hide(); r.go:Hide()
            r.bg:SetColorTexture(0.75, 0.58, 0.32, 0.10)
            r:EnableMouse(false)
            return
        end
        local e = it.e
        r:EnableMouse(true)
        r.entry = e
        r.head:Hide(); r.time:Show(); r.dot:Show(); r.icon:Show(); r.text:Show()
        r.bg:SetColorTexture(1, 0.95, 0.85, (idx % 2 == 0) and 0.03 or 0)
        r.time:SetText(e.ts > 0 and actClock(e.ts, e.ts < todayStart) or "")
        local c = toneColor(e.tone)
        r.dot:SetVertexColor(c.r, c.g, c.b)
        r.icon:SetTexture(actIcon(e))
        local full = H.lit(e)
        r.text:SetText(full)
        local col = e.tone == "gold" and K.GOLD or K.CREAM
        r.text:SetTextColor(col[1], col[2], col[3])
        r.go:SetShown(e.tab ~= nil)
    end

    refresh = function()
        local ok, err = pcall(function()
            local now = GetServerTime()
            local t = date("*t", now)
            local todayStart = now - (t.hour * 3600 + t.min * 60 + t.sec)
            for _, w in ipairs(ACT_WINDOWS) do W.win[w.key]:SetFace(S.window == w.key and "ld_btn_gold" or "ld_btn_dark") end
            for _, fl in ipairs(ACT_FILTERS) do W.flt[fl.key]:SetFace(S.filter == fl.key and "ld_btn_gold" or "ld_btn_dark") end
            if not Digest then W.empty:SetText(L["Nothing new in this window."]); W.empty:Show(); return end
            local feed = Digest:Activity(Digest:ActivitySince(S.window))
            local sum = feed.summary

            -- the card
            local vals = { sum.joins, sum.raids, sum.loot, sum.clears }
            for i, n in ipairs(W.nums) do n:SetText(tostring(vals[i] or 0)) end
            local calls, forming, looking = 0, 0, 0
            for _, c in ipairs(GuildOS.CallToArms and GuildOS.CallToArms.recent or {}) do
                if (c.at or 0) > now - 6 * 3600 then calls = calls + 1 end
            end
            if GuildOS.Groups and GuildOS.LFGBoard then
                local onlineSet = GuildOS.LFGBoard:_BuildOnlineRoster()
                for _, c in pairs(GuildOS.Groups:Counts(now, onlineSet)) do
                    forming = forming + (c.groups or 0); looking = looking + (c.seekers or 0)
                end
            end
            local bits = {}
            if forming > 0 or looking > 0 then bits[#bits + 1] = string.format(L["Group Up: %d forming, %d looking"], forming, looking) end
            if calls > 0 then bits[#bits + 1] = string.format(L["%d call(s) in 6h"], calls) end
            W.openT:SetText("|cfff2e8d0" .. L["Open now:"] .. "|r  " .. (#bits > 0 and ("|cff5fd35f" .. table.concat(bits, "  \194\183  ") .. "|r")
                or ("|cff9a9a9a" .. L["nothing open right now"] .. "|r")))
            W.soonT:SetText("|cfff2e8d0" .. L["Coming up soon:"] .. "|r  " .. ((sum.upcoming and (sum.upcoming:gsub("^(.-) soon: ", "%1  \194\183  ", 1))) or ("|cff9a9a9a" .. L["nothing in the next day"] .. "|r")))
            local nx = sum.next
            W.nextT:SetShown(nx ~= nil); W.nextN:SetShown(nx ~= nil); W.track:SetShown(nx ~= nil); W.fill:SetShown(nx ~= nil); W.sep3:SetShown(nx ~= nil)
            if nx then
                W.nextT:SetText(string.format(L["Next: %s"], nx.title))
                W.nextN:SetText(string.format("%d / %d", nx.current, nx.target))
                local tw = W.track:GetWidth() or 200
                local p = (nx.target or 0) > 0 and math.min(1, nx.current / nx.target) or 0
                W.fill:SetWidth(math.max(1, tw * p))
            end

            -- the band
            local welcome = sum.welcome or {}
            local names = {}
            for i, nm in ipairs(welcome) do if i > NAMES_SHOWN_UI then break end; names[#names + 1] = nm end
            local more = #welcome - #names
            W.welT:SetText(#welcome > 0 and ("|cfff2e8d0" .. L["Welcome:"] .. "|r  " .. L["New members:"] .. " |cffe8c46a" .. table.concat(names, ", ") .. "|r"
                .. (more > 0 and ("  |cff9a9a9a" .. string.format(L["+%d more"], more) .. "|r") or ""))
                or ("|cff9a9a9a" .. L["No new members in this window."] .. "|r"))
            W.rosterB:SetShown(#welcome > 0)
            local notices = sum.notices or 0
            W.bulT:SetText(notices > 0 and string.format(L["New notices in Bulletin (%d)"], notices) or "")
            W.bulIc:SetShown(notices > 0)

            -- the timeline: You, Today, Earlier
            local filter
            for _, fl in ipairs(ACT_FILTERS) do if fl.key == S.filter then filter = fl end end
            local function keep(e) return not filter or not filter.cats or filter.cats[e.cat] == true end
            local winLabel = ""
            for _, w in ipairs(ACT_WINDOWS) do if w.key == S.window then winLabel = w.label end end
            local lines = { string.format(L["OutlawOS, %s"], winLabel) }
            local items = {}
            local youShown = false
            for _, e in ipairs(feed.entries) do
                if e.cat == "you" and (S.filter == "all" or S.filter == "people") then
                    if not youShown then items[#items + 1] = { head = L["You"] }; youShown = true end
                    items[#items + 1] = { e = e }
                end
            end
            local bucketNow
            for _, e in ipairs(feed.entries) do
                if e.cat ~= "you" and keep(e) then
                    local bucket = e.ts == 0 and "none" or (e.ts >= todayStart and "today" or "earlier")
                    if bucket ~= bucketNow then
                        bucketNow = bucket
                        items[#items + 1] = { head = bucket == "today" and L["Today"] or (bucket == "earlier" and L["Earlier"] or L["No time recorded"]) }
                    end
                    items[#items + 1] = { e = e }
                    lines[#lines + 1] = (e.ts > 0 and (date("%a %H:%M", e.ts) .. "  ") or "") .. e.text
                end
            end
            S.copy = table.concat(lines, "\n")
            local per = math.max(1, math.floor((W.area:GetHeight() or 400) / K.ROW))
            S.off = math.max(0, math.min(S.off, #items - per))
            for i = 1, per do
                local it = items[S.off + i]
                if it then
                    local r = H.row(i)
                    local ok2, e2 = pcall(H.paintRow, r, it, S.off + i, todayStart)
                    if not ok2 then r.text:SetText("|cffff5555" .. tostring(e2) .. "|r"); r.text:Show() end
                    r:Show()
                elseif W.rows[i] then W.rows[i]:Hide(); W.rows[i].entry = nil end
            end
            for i = per + 1, #W.rows do W.rows[i]:Hide(); W.rows[i].entry = nil end
            W.more:SetText(#items > per and string.format(L["%d-%d of %d  (scroll for more)"], S.off + 1, math.min(#items, S.off + per), #items) or "")
            W.empty:SetShown(#items == 0); W.empty:SetText(L["Nothing new in this window."])
            if hub and hub.setBadge then hub.setBadge("activity", Digest:UnreadCount()) end
        end)
        if not ok then W.empty:SetText("|cffff5555" .. tostring(err) .. "|r"); W.empty:Show() end
    end
    panel:HookScript("OnShow", function() refresh(); C_Timer.After(0.05, refresh) end)
    panel:HookScript("OnSizeChanged", function() refresh() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(panel, function() refresh() end) end
    C_Timer.After(0.05, refresh)
    return refresh
end

local function BuildActivitySub(panel)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return BuildActivitySubArt(panel) end
    local hub = panel:GetParent()
    local Digest = GuildOS.Digest
    local state = { window = "7", filter = "all" }
    local lastCopy = ""
    local refresh   -- defined below; the controls call it

    local hint = UI:CreateText(panel, L["What's happened in the guild lately."], 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    hint:SetPoint("TOPLEFT", 0, -GAP)

    -- The controls on one bar that wraps: the window, the filter, and two actions.
    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -GAP)
    bar:SetHeight(FIELD_H)
    local controls, windowBtns, filterBtns = {}, {}, {}
    for _, w in ipairs(ACT_WINDOWS) do
        local b = UI:CreateButton(bar, w.label, 84, 24)
        b:SetScript("OnClick", function() state.window = w.key; refresh() end)
        windowBtns[w.key] = b
        controls[#controls + 1] = b
    end
    for _, f in ipairs(ACT_FILTERS) do
        local b = UI:CreateButton(bar, f.label, 84, 24)
        b:SetScript("OnClick", function() state.filter = f.key; refresh() end)
        filterBtns[f.key] = b
        controls[#controls + 1] = b
    end
    local markBtn = UI:CreateButton(bar, L["Mark all read"], 116, 24)
    markBtn:SetScript("OnClick", function()
        if Digest then Digest:MarkActivitySeen() end
        refresh()
    end)
    local copyBtn = UI:CreateButton(bar, L["Copy summary"], 116, 24)
    copyBtn:SetScript("OnClick", function() showCopy(lastCopy) end)
    controls[#controls + 1] = markBtn
    controls[#controls + 1] = copyBtn
    local function layoutBar()
        UI:FlowBar(bar, controls, { gap = 4, rowGap = 4, rowH = 24 })
    end

    local holder, child = makeScroll(panel, "GuildOSHubActivityScroll", bar)
    UI:MakeResponsive(panel, function(_, w)
        bar:SetWidth(math.max(200, w))
        layoutBar()
    end)

    -- The summary card: four numbers for the window.
    local cardTitles = { L["Joined"], L["Raids"], L["Looted"], L["Cleared"] }
    local cards = {}
    for i, t in ipairs(cardTitles) do
        cards[i] = {
            num = UI:CreateText(child, "0", 18, C.gold.r, C.gold.g, C.gold.b),
            label = UI:CreateText(child, t, 10, C.textSoft.r, C.textSoft.g, C.textSoft.b),
        }
    end

    -- Pinned lines, placed each refresh: what is open now, what is coming, the next achievement,
    -- a welcome, and the notices that live in Bulletin.
    local openText = UI:CreateText(child, "", 12, C.text.r, C.text.g, C.text.b)
    local openRide = UI:CreateButton(child, L["Group Up"], 84, 20)
    UI:SetButtonVariant(openRide, "ghost")
    openRide:SetScript("OnClick", function() UI:OpenWindow("groups", "active") end)
    local upcomingText = UI:CreateText(child, "", 12, C.ok.r, C.ok.g, C.ok.b)
    local nextText = UI:CreateText(child, "", 12, C.text.r, C.text.g, C.text.b)
    local nextBar = CreateFrame("StatusBar", nil, child)
    nextBar:SetStatusBarTexture(WHITE)
    nextBar:SetStatusBarColor(C.gold.r, C.gold.g, C.gold.b, 1)
    nextBar.bg = nextBar:CreateTexture(nil, "BACKGROUND")
    nextBar.bg:SetAllPoints()
    nextBar.bg:SetTexture(WHITE)
    nextBar.bg:SetVertexColor(0.15, 0.15, 0.18, 1)
    local welcomeText = UI:CreateText(child, "", 12, C.gold.r, C.gold.g, C.gold.b)
    local welcomeBtn = UI:CreateButton(child, L["Roster"], 84, 20)
    UI:SetButtonVariant(welcomeBtn, "ghost")
    welcomeBtn:SetScript("OnClick", function() UI:OpenWindow("roster") end)
    local noticeText = UI:CreateText(child, "", 12, C.text.r, C.text.g, C.text.b)
    local noticeBtn = UI:CreateButton(child, L["Bulletin"], 84, 20)
    UI:SetButtonVariant(noticeBtn, "ghost")
    noticeBtn:SetScript("OnClick", function() UI:OpenWindow("guild", "bulletin") end)
    local emptyText = UI:CreateText(child, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)

    local pool, used = {}, 0
    local y = 0
    local todayStart = 0

    local function place(fs, x)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", child, "TOPLEFT", x or 0, -y)
    end
    local function placeRight(btn, shown)
        btn:ClearAllPoints()
        if shown then btn:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y) end
        btn:SetShown(shown)
    end

    local function nextRow()
        used = used + 1
        local r = pool[used]
        if not r then
            r = actRow(child)
            pool[used] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
        r:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
        r:Show()
        r.tip = nil
        return r
    end

    local function headRow(title)
        local r = nextRow()
        r.time:Hide()
        r.dot:Hide()
        r.btn:Hide()
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.text:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.text:SetText(title)
        setColor(r.text, C.gold)
        y = y + ACT_ROW_H + 4
    end

    local function entryRow(e)
        local r = nextRow()
        r.time:Show()
        r.dot:Show()
        r.time:SetText(e.ts > 0 and date(e.ts >= todayStart and "%H:%M" or "%a %H:%M", e.ts) or "")
        r.dot:SetText("*")
        setColor(r.dot, toneColor(e.tone))
        local full = e.text
        local shortText = (#full > ACT_TRUNCATE) and (full:sub(1, ACT_TRUNCATE - 3) .. "...") or full
        r.text:SetText(shortText)
        setColor(r.text, e.tone == "gold" and C.gold or C.text)

        local tipLines = {}
        if e.names and #e.names > 0 then
            for i, nm in ipairs(e.names) do
                if i > ACT_NAMES_TIP then
                    tipLines[#tipLines + 1] = string.format(L["and %d more"], #e.names - ACT_NAMES_TIP)
                    break
                end
                tipLines[#tipLines + 1] = nm
            end
        end
        if #tipLines > 0 or #full > ACT_TRUNCATE then
            r.tip = { title = (#full > ACT_TRUNCATE) and full or nil, lines = tipLines }
        end

        local tab = e.tab
        local btnShown = tab ~= nil
        if btnShown then
            local big = e.names and #e.names > NAMES_SHOWN_UI
            r.btn.label:SetText(big and L["See all"] or L["Open"])
            r.btn:SetWidth(84)
            r.btn:SetScript("OnClick", function() UI:OpenWindow(tab[1], tab[2]) end)
        end
        r.btn:SetShown(btnShown)
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", r, "LEFT", 102, 0)
        if btnShown then
            r.text:SetPoint("RIGHT", r.btn, "LEFT", -GAP, 0)
        else
            r.text:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        end
        y = y + ACT_ROW_H
    end

    refresh = function()
        local now = GetServerTime()
        local t = date("*t", now)
        todayStart = now - (t.hour * 3600 + t.min * 60 + t.sec)
        layoutBar()
        for _, w in ipairs(ACT_WINDOWS) do
            UI:SetButtonVariant(windowBtns[w.key], state.window == w.key and "primary" or "secondary")
        end
        for _, f in ipairs(ACT_FILTERS) do
            UI:SetButtonVariant(filterBtns[f.key], state.filter == f.key and "primary" or "secondary")
        end

        if not Digest then
            emptyText:ClearAllPoints()
            emptyText:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
            emptyText:SetText(L["Nothing new in this window."])
            emptyText:Show()
            child:SetHeight(24)
            return
        end

        local since = Digest:ActivitySince(state.window)
        local feed = Digest:Activity(since)
        local sum = feed.summary

        -- The card
        local vals = { sum.joins, sum.raids, sum.loot, sum.clears }
        y = 0
        for i, c in ipairs(cards) do
            c.num:ClearAllPoints()
            c.num:SetPoint("TOPLEFT", child, "TOPLEFT", (i - 1) * 120, -y)
            c.num:SetText(tostring(vals[i] or 0))
            c.label:ClearAllPoints()
            c.label:SetPoint("TOPLEFT", child, "TOPLEFT", (i - 1) * 120, -(y + 22))
        end
        y = y + 44

        -- Open now: calls in the last six hours, and groups forming or looking
        local calls, forming, looking = 0, 0, 0
        for _, c in ipairs(GuildOS.CallToArms and GuildOS.CallToArms.recent or {}) do
            if (c.at or 0) > now - 6 * 3600 then calls = calls + 1 end
        end
        if GuildOS.Groups and GuildOS.LFGBoard then
            local onlineSet = GuildOS.LFGBoard:_BuildOnlineRoster()
            for _, c in pairs(GuildOS.Groups:Counts(now, onlineSet)) do
                forming = forming + (c.groups or 0)
                looking = looking + (c.seekers or 0)
            end
        end
        local openShown = calls > 0 or forming > 0 or looking > 0
        openText:SetShown(openShown)
        if openShown then
            openText:ClearAllPoints()
            openText:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y - 3)
            openText:SetText(string.format(L["Open now: %d call(s) in 6h, %d group(s) forming, %d looking"], calls, forming, looking))
        end
        placeRight(openRide, openShown)
        if openShown then y = y + 26 end

        upcomingText:SetShown(sum.upcoming ~= nil)
        if sum.upcoming then
            place(upcomingText)
            upcomingText:SetText(sum.upcoming)
            y = y + 22
        end

        nextText:SetShown(sum.next ~= nil)
        nextBar:SetShown(sum.next ~= nil)
        if sum.next then
            place(nextText)
            nextText:SetText(string.format(L["Next: %s (%d/%d)"], sum.next.title, sum.next.current, sum.next.target))
            nextBar:ClearAllPoints()
            nextBar:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(y + 18))
            nextBar:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(y + 18))
            nextBar:SetHeight(8)
            nextBar:SetMinMaxValues(0, sum.next.target)
            nextBar:SetValue(math.min(sum.next.current, sum.next.target))
            y = y + 36
        end

        local welcome = sum.welcome or {}
        welcomeText:SetShown(#welcome > 0)
        placeRight(welcomeBtn, #welcome > 0)
        if #welcome > 0 then
            local names = {}
            for i, nm in ipairs(welcome) do
                if i > NAMES_SHOWN_UI then break end
                names[#names + 1] = nm
            end
            local more = #welcome - #names
            local who = table.concat(names, ", ") .. (more > 0 and string.format(L[" +%d"], more) or "")
            place(welcomeText)
            welcomeText:SetText(string.format(L["Welcome: %s"], who))
            welcomeBtn:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
            y = y + 24
        end

        noticeText:SetShown(sum.notices > 0)
        noticeBtn:SetShown(sum.notices > 0)
        if sum.notices > 0 then
            place(noticeText)
            noticeText:SetText(string.format(L["%d new notice(s) in Bulletin"], sum.notices))
            noticeBtn:ClearAllPoints()
            noticeBtn:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
            y = y + 24
        end
        if y > 0 then y = y + GAP end

        -- The timeline
        used = 0
        local filter
        for _, f in ipairs(ACT_FILTERS) do if f.key == state.filter then filter = f end end
        local function keep(e)
            return not filter or not filter.cats or filter.cats[e.cat] == true
        end
        local winLabel = ""
        for _, w in ipairs(ACT_WINDOWS) do
            if w.key == state.window then winLabel = w.label end
        end
        local lines = { string.format(L["OutlawOS, %s"], winLabel) }

        local youShown = false
        for _, e in ipairs(feed.entries) do
            if e.cat == "you" and (state.filter == "all" or state.filter == "people") then
                if not youShown then headRow(L["You"]); youShown = true end
                entryRow(e)
            end
        end

        local bucketNow
        for _, e in ipairs(feed.entries) do
            if e.cat ~= "you" and keep(e) then
                local bucket = e.ts == 0 and "none" or (e.ts >= todayStart and "today" or "earlier")
                if bucket ~= bucketNow then
                    bucketNow = bucket
                    headRow(bucket == "today" and L["Today"] or (bucket == "earlier" and L["Earlier"] or L["No time recorded"]))
                end
                entryRow(e)
                local stamp = e.ts > 0 and (date("%a %H:%M", e.ts) .. "  ") or ""
                lines[#lines + 1] = stamp .. e.text
            end
        end
        for i = 1, #pool do
            if i > used then pool[i]:Hide() end
        end

        emptyText:SetShown(used == 0)
        if used == 0 then
            emptyText:ClearAllPoints()
            emptyText:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
            emptyText:SetText(L["Nothing new in this window."])
        end

        lastCopy = table.concat(lines, "\n")
        child:SetHeight(math.max(1, y + (used == 0 and 24 or 0)))

        -- The unread count on the sub-tab's label
        if hub and hub.setBadge then hub.setBadge("activity", Digest:UnreadCount()) end
    end

    return refresh
end

----------------------------------------------------------------------
-- BULLETIN sub-panel
----------------------------------------------------------------------
-- The expiry a post gets, by index: for ever, a week, a month (#10).
local BULLETIN_DAYS = { false, 7, 30 }
local BULLETIN_MAX_CHARS = 200   -- the field's cap

GuildOS.Dialogs["GUILDOS_BULLETIN_DELETE"] = {
    text = "%s", button1 = L["Delete"], button2 = L["Cancel"],
    OnAccept = function(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
GuildOS.Dialogs["GUILDOS_BULLETIN_CHAT"] = {
    text = "%s", button1 = L["Send"], button2 = L["Cancel"],
    OnAccept = function(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- A hover tooltip. HookScript, so the button's own hover tint (SetScript in UI:CreateButton) keeps working.
local function tipOn(frame, text)
    frame:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(text, GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

local function rgbHex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

-- The author's name in their class colour, when the roster knows their class (#2).
local function authorText(author)
    if type(author) ~= "string" or author == "" then return author or "?" end
    local m = GuildOS.db and GuildOS.db.members and GuildOS.db.members[GuildOS:LocalMemberKey(author)]
    local cls = type(m) == "table" and m.class
    if not cls then return author end
    local r, g, b = GuildOS:GetClassColor(cls)
    return rgbHex({ r = r, g = g, b = b }) .. author .. "|r"
end

local function expiryText(i)
    local d = BULLETIN_DAYS[i]
    return d and string.format(L["Lasts: %d days"], d) or L["Lasts: forever"]
end

----------------------------------------------------------------------
-- BULLETIN, the art version (OutlawOS look): the officers' card to post a notice with a title, how long it
-- lasts and Post; the search with the board's count; and the notices in a frame, each with its tag (Pinned,
-- Latest), its title, its text, who and when, and the officers' buttons. Bulletin's own rules, as before.
----------------------------------------------------------------------
local function BuildBulletinSubArt(panel)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 } }
    local S = { expiry = 1, search = "", editing = nil }
    local W, H = { rows = {} }, {}
    local refresh
    local isOfficer = GuildOS:IsOfficer()

    function H.T(p, size, col, kind, justify)
        local fs = p:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    function H.btn(p, w, h, tex, label, size)
        local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 16, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 28)) end
        return b
    end
    -- a framed well: a dark fill with a thin gold edge
    function H.well(p)
        local f = CreateFrame("Frame", nil, p)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.03, 0.05, 0.75); bg:SetAllPoints()
        for _, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = f:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.75, 0.58, 0.32, 0.55)
            t:SetPoint(pts[1]); t:SetPoint(pts[2])
            if pts[3] then t:SetHeight(1) else t:SetWidth(1) end
        end
        return f
    end
    function H.edit(p, size, hint, multi)
        local b = CreateFrame("EditBox", nil, p); b:SetAutoFocus(false)
        if multi then b:SetMultiLine(true) end
        Art.RefFont(b, size); b:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        b.hint = H.T(p, size, K.SOFT); b.hint:SetText(hint)
        b:HookScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
        b:SetScript("OnEscapePressed", b.ClearFocus)
        return b
    end
    function H.tip(fr, text)
        fr:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(text, 1, 1, 1, true); GameTooltip:Show()
        end)
        fr:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    ------------------------------------------------------------------ the post card (officers)
    local top = -8
    if isOfficer then
        W.post = Art.Ornate(panel, 24); W.post:SetPoint("TOPLEFT", 12, -8); W.post:SetPoint("TOPRIGHT", -12, -8); W.post:SetHeight(170)
        local lock = W.post:CreateTexture(nil, "ARTWORK"); lock:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon"); lock:SetSize(22, 22)
        lock:SetPoint("TOPLEFT", 18, -16)
        W.postHead = H.T(W.post, 19, K.CREAM, "serifBold"); W.postHead:SetPoint("LEFT", lock, "RIGHT", 8, 0)
        W.postHead:SetText(L["Post a Notice (Officers only)"])
        -- the right column: how long it lasts, Post, Cancel
        W.postB = H.btn(W.post, 120, 38, "ld_btn_gold", L["Post"], 18); W.postB:SetPoint("TOPRIGHT", -18, -48)
        W.lastB = H.btn(W.post, 150, 34, "ld_btn_dark", "", 16); W.lastB:SetPoint("RIGHT", W.postB, "LEFT", -16, 0)
        W.lastB.label:ClearAllPoints(); W.lastB.label:SetPoint("CENTER", -8, 0)
        local ar = W.lastB:CreateTexture(nil, "ARTWORK"); ar:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); ar:SetSize(14, 14); ar:SetPoint("RIGHT", -10, -3)
        W.lastL = H.T(W.post, 17, K.IVORY); W.lastL:SetPoint("RIGHT", W.lastB, "LEFT", -10, 0); W.lastL:SetText(L["Lasts:"])
        W.cancelB = H.btn(W.post, 120, 32, "ld_btn_dark", L["Cancel"], 16); W.cancelB:SetPoint("TOPRIGHT", W.postB, "BOTTOMRIGHT", 0, -10); W.cancelB:Hide()
        H.tip(W.lastB, L["How long the next notice stays up. Click to change it."])
        -- the title and the text
        W.titleW = H.well(W.post); W.titleW:SetPoint("TOPLEFT", 18, -48); W.titleW:SetPoint("RIGHT", W.lastL, "LEFT", -20, 0); W.titleW:SetHeight(36)
        W.title = H.edit(W.titleW, 17, L["Title (optional)"]); W.title:SetPoint("TOPLEFT", 12, 0); W.title:SetPoint("BOTTOMRIGHT", -60, 0)
        W.title:SetMaxLetters(GuildOS.Bulletin and GuildOS.Bulletin.TITLE_MAX or 60)
        W.title.hint:SetPoint("LEFT", W.titleW, "LEFT", 13, 0)
        W.bodyW = H.well(W.post); W.bodyW:SetPoint("TOPLEFT", W.titleW, "BOTTOMLEFT", 0, -8); W.bodyW:SetPoint("RIGHT", W.titleW, "RIGHT", 0, 0)
        W.bodyW:SetPoint("BOTTOM", W.post, "BOTTOM", 0, 18)
        W.body = H.edit(W.bodyW, 16, string.format(L["Enter your notice (up to %d characters)..."], BULLETIN_MAX_CHARS), true)
        W.body:SetPoint("TOPLEFT", 12, -8); W.body:SetPoint("BOTTOMRIGHT", -80, 8); W.body:SetMaxLetters(BULLETIN_MAX_CHARS)
        W.body.hint:SetPoint("TOPLEFT", W.bodyW, "TOPLEFT", 13, -9)
        W.count = H.T(W.bodyW, 14, K.SOFT, nil, "RIGHT"); W.count:SetPoint("BOTTOMRIGHT", -10, 6)
        local hit = CreateFrame("Button", nil, W.bodyW); hit:SetAllPoints(); hit:SetFrameLevel(W.body:GetFrameLevel() - 1)
        hit:SetScript("OnClick", function() W.body:SetFocus() end)
        W.body:HookScript("OnTextChanged", function(self)
            W.count:SetText(string.format("%d / %d", #(self:GetText() or ""), BULLETIN_MAX_CHARS))
        end)
        W.title:SetScript("OnTabPressed", function() W.body:SetFocus() end)
        W.title:SetScript("OnEnterPressed", function() W.body:SetFocus() end)
        W.count:SetText(string.format("%d / %d", 0, BULLETIN_MAX_CHARS))

        function H.paintEditing()
            W.postB.label:SetText(S.editing and L["Save"] or L["Post"])
            W.cancelB:SetShown(S.editing ~= nil)
            W.postHead:SetText(S.editing and L["Edit the Notice"] or L["Post a Notice (Officers only)"])
            W.lastB:SetShown(not S.editing); W.lastL:SetShown(not S.editing)
            local d = BULLETIN_DAYS[S.expiry]
            W.lastB.label:SetText(d and string.format(L["%d days"], d) or L["Forever"])
        end
        function H.clearForm()
            S.editing = nil
            W.title:SetText(""); W.body:SetText("")
            W.title:ClearFocus(); W.body:ClearFocus()
            H.paintEditing()
        end
        W.lastB:SetScript("OnClick", function() S.expiry = S.expiry % #BULLETIN_DAYS + 1; H.paintEditing() end)
        W.cancelB:SetScript("OnClick", H.clearForm)
        W.postB:SetScript("OnClick", function()
            local text = strtrim(((W.body:GetText() or ""):gsub("[\r\n]+", " ")))
            if text == "" then GuildOS:Print(L["Type a notice first."]) return end
            local B = GuildOS.Bulletin
            if not B then return end
            if S.editing then B:Edit(S.editing, text, W.title:GetText() or "")
            else B:Post(text, BULLETIN_DAYS[S.expiry], W.title:GetText()) end
            H.clearForm()
        end)
        H.paintEditing()
        top = -(8 + 170 + 10)
    end

    ------------------------------------------------------------------ search and the board's count
    W.searchW = H.well(panel); W.searchW:SetPoint("TOPLEFT", 12, top); W.searchW:SetSize(420, 36)
    local mag = W.searchW:CreateTexture(nil, "ARTWORK"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(18, 18)
    mag:SetPoint("LEFT", 10, -1); mag:SetVertexColor(0.98, 0.80, 0.42)
    W.search = H.edit(W.searchW, 16, L["Search notices..."]); W.search:SetPoint("TOPLEFT", 36, 0); W.search:SetPoint("BOTTOMRIGHT", -8, 0)
    W.search.hint:SetPoint("LEFT", W.searchW, "LEFT", 37, 0)
    W.search:SetScript("OnEnterPressed", W.search.ClearFocus)
    W.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    W.search:HookScript("OnTextChanged", function(self) S.search = strtrim(self:GetText() or ""):lower(); refresh() end)
    W.sync = H.T(panel, 16, K.SOFT, nil, "RIGHT"); W.sync:SetPoint("RIGHT", panel, "TOPRIGHT", -16, top - 18)
    W.status = H.T(panel, 16, K.CREAM, nil, "RIGHT"); W.status:SetPoint("RIGHT", W.sync, "LEFT", -20, 0)
    W.statusSep = panel:CreateTexture(nil, "ARTWORK"); W.statusSep:SetColorTexture(0.75, 0.58, 0.32, 0.5); W.statusSep:SetSize(1, 20)
    W.statusSep:SetPoint("RIGHT", W.sync, "LEFT", -10, 0)

    ------------------------------------------------------------------ the notices
    W.list = Art.Ornate(panel, 26)
    W.list:SetPoint("TOPLEFT", 12, top - 46); W.list:SetPoint("BOTTOMRIGHT", -12, 10)
    W.holder = CreateFrame("Frame", nil, W.list); W.holder:SetPoint("TOPLEFT", 10, -10); W.holder:SetPoint("BOTTOMRIGHT", -8, 10)
    local scroll, child = UI:CreateScrollFrame(W.holder, "GuildOSBulletinArtScroll")
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    UI:BindScrollChildWidth(scroll, child)
    W.child = child
    W.empty = H.T(child, 17, K.SOFT, nil, "CENTER"); W.empty:SetPoint("TOP", 0, -30)

    function H.row(i)
        if W.rows[i] then return W.rows[i] end
        local r = CreateFrame("Frame", nil, child)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.ln = r:CreateTexture(nil, "BORDER"); r.ln:SetColorTexture(0.75, 0.58, 0.32, 0.25); r.ln:SetHeight(1)
        r.ln:SetPoint("BOTTOMLEFT", 10, 0); r.ln:SetPoint("BOTTOMRIGHT", -10, 0)
        r.pin = r:CreateTexture(nil, "ARTWORK"); r.pin:SetSize(22, 22); r.pin:SetPoint("TOPLEFT", 16, -16)
        r.badgeBg = r:CreateTexture(nil, "ARTWORK"); r.badgeBg:SetPoint("LEFT", r.pin, "RIGHT", 6, 0); r.badgeBg:SetSize(76, 24)
        r.badge = H.T(r, 15, K.CREAM, "capsBold", "CENTER"); r.badge:SetPoint("CENTER", r.badgeBg)
        r.title = H.T(r, 20, K.CREAM, "serifBold"); r.title:SetWordWrap(true)
        r.text = H.T(r, 16, K.IVORY); r.text:SetWordWrap(true)
        r.meta = H.T(r, 15, K.SOFT)
        r.metaHit = CreateFrame("Frame", nil, r); r.metaHit:SetAllPoints(r.meta); r.metaHit:EnableMouse(true)
        r.metaHit:SetScript("OnEnter", function(self)
            if not r.msg then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(string.format(L["Posted %s"], GuildOS:DateText(r.msg.ts or 0, " %H:%M")), 1, 1, 1)
            if r.msg.edited then GameTooltip:AddLine(string.format(L["Edited %s"], GuildOS:DateText(r.msg.edited, " %H:%M")), 0.7, 0.7, 0.7) end
            GameTooltip:Show()
        end)
        r.metaHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.btns = {}
        if isOfficer then
            for k, lab in ipairs({ "\195\151", L["Chat"], L["Edit"], L["Pin"] }) do
                local b = H.btn(r, k == 1 and 34 or 80, 30, "ld_btn_dark", lab, 16)
                if k > 1 then b:Fit(70) end
                if k == 1 then b:SetPoint("TOPRIGHT", -22, -18) else b:SetPoint("RIGHT", r.btns[k - 1], "LEFT", -6, 0) end
                r.btns[k] = b
            end
            H.tip(r.btns[1], L["Delete this notice."]); H.tip(r.btns[2], L["Send this notice to guild chat."]); H.tip(r.btns[3], L["Edit this notice."])
        end
        W.rows[i] = r
        return r
    end

    function H.paintRow(r, m, newest, y, width)
        r.msg = m
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetWidth(width)
        local id = m.id
        local tag
        if m.pinned then tag = "pinned" elseif newest and newest.id == id then tag = "latest" end
        r.pin:SetShown(tag ~= nil); r.badgeBg:SetShown(tag ~= nil); r.badge:SetShown(tag ~= nil)
        if tag == "pinned" then
            r.pin:SetTexture("Interface\\COMMON\\ReputationStar"); r.pin:SetTexCoord(0, 0.5, 0, 0.5); r.pin:SetVertexColor(1, 0.8, 0.3)
            r.badgeBg:SetColorTexture(0.55, 0.38, 0.12, 0.9); r.badge:SetText(L["PINNED"]); r.badge:SetTextColor(1, 0.86, 0.55)
            r.bg:SetColorTexture(0.75, 0.58, 0.32, 0.06)
        elseif tag == "latest" then
            r.pin:SetTexture("Interface\\COMMON\\ReputationStar"); r.pin:SetTexCoord(0, 0.5, 0, 0.5); r.pin:SetVertexColor(0.45, 0.7, 1)
            r.badgeBg:SetColorTexture(0.10, 0.25, 0.50, 0.9); r.badge:SetText(L["LATEST"]); r.badge:SetTextColor(0.85, 0.92, 1)
            r.bg:SetColorTexture(0.3, 0.5, 0.9, 0.04)
        else
            r.bg:SetColorTexture(0, 0, 0, 0)
        end
        local x = 150
        local right = isOfficer and 360 or 24
        local w = math.max(200, width - x - right)
        local yy = 14
        r.title:ClearAllPoints(); r.text:ClearAllPoints(); r.meta:ClearAllPoints()
        if m.title and m.title ~= "" then
            r.title:SetPoint("TOPLEFT", x, -yy); r.title:SetWidth(w); r.title:SetText(m.title); r.title:Show()
            yy = yy + (r.title:GetStringHeight() or 22) + 6
        else r.title:Hide() end
        r.text:SetPoint("TOPLEFT", x, -yy); r.text:SetWidth(w); r.text:SetText(m.text or "")
        yy = yy + (r.text:GetStringHeight() or 18) + 6
        local bits = { authorText(m.author), GuildOS:TimeAgo(m.ts or 0) }
        if m.edited then bits[#bits + 1] = L["edited"] end
        if m.expires then bits[#bits + 1] = "|cffd9a84f" .. string.format(L["until %s"], GuildOS:LocalDate("%b ", m.expires) .. date("*t", m.expires).day) .. "|r" end
        r.meta:SetPoint("TOPLEFT", x, -yy); r.meta:SetText(table.concat(bits, "  \194\183  "))
        yy = yy + 22
        local h = math.max(yy + 12, 74)
        r:SetHeight(h)
        if isOfficer then
            local text, title = m.text or "", m.title
            r.btns[1]:SetScript("OnClick", function()
                GuildOS:ShowDialog("GUILDOS_BULLETIN_DELETE", L["Delete this notice? Everyone in the guild loses it."], nil, {
                    run = function() if GuildOS.Bulletin then GuildOS.Bulletin:Remove(id) end end,
                })
            end)
            r.btns[2]:SetScript("OnClick", function()
                local line = (title and title ~= "") and (title .. ": " .. text) or text
                if #line > 255 then line = line:sub(1, 252) .. "..." end
                GuildOS:ShowDialog("GUILDOS_BULLETIN_CHAT", L["Send this notice to guild chat?"], nil, {
                    run = function() GuildOS.Compat.SendChatMessage(line, "GUILD") end,
                })
            end)
            r.btns[3]:SetScript("OnClick", function()
                S.editing = id
                W.title:SetText(title or ""); W.body:SetText(text)
                W.body:SetFocus(); H.paintEditing()
            end)
            r.btns[4].label:SetText(m.pinned and L["Unpin"] or L["Pin"]); r.btns[4]:Fit(70)
            r.btns[4]:SetScript("OnClick", function() if GuildOS.Bulletin then GuildOS.Bulletin:Pin(id) end end)
        end
        r:Show()
        return h
    end

    refresh = function()
        local ok, err = pcall(function()
            local bulletin = GuildOS.Bulletin
            local stored = (bulletin and bulletin:GetMessages()) or {}
            local all = (bulletin and bulletin:Shown()) or {}
            local shown = {}
            for _, m in ipairs(all) do
                local hay = ((m.title or "") .. " " .. (m.text or "") .. " " .. (m.author or "")):lower()
                if S.search == "" or hay:find(S.search, 1, true) then shown[#shown + 1] = m end
            end
            local MAXN = bulletin and bulletin.MAX or 20
            W.status:SetText(string.format(L["%d of %d notices"], #stored, MAXN))
            local near = #stored >= MAXN - 4
            W.status:SetTextColor(near and 1 or K.CREAM[1], near and 0.6 or K.CREAM[2], near and 0.25 or K.CREAM[3])
            local at = GuildOS.db and GuildOS.db.bulletin and GuildOS.db.bulletin.syncedAt
            W.sync:SetText(at and string.format(L["Updated %s"], GuildOS:DateText(at, " %H:%M")) or "")
            W.statusSep:SetShown(at ~= nil)
            local newest
            for _, m in ipairs(all) do
                if not m.pinned and (not newest or (m.ts or 0) > (newest.ts or 0)) then newest = m end
            end
            local width = (child:GetWidth() or 800)
            local y = 0
            for i, m in ipairs(shown) do
                local r = H.row(i)
                local ok2, h = pcall(H.paintRow, r, m, newest, y, width)
                if not ok2 then r.text:SetText("|cffff5555" .. tostring(h) .. "|r"); h = 60; r:SetHeight(h); r:Show() end
                y = y + h
            end
            for i = #shown + 1, #W.rows do W.rows[i]:Hide() end
            W.empty:SetShown(#shown == 0)
            if #all == 0 then
                W.empty:SetText(isOfficer and L["No notices yet. Write the first one above."] or L["Officers will post news here."])
            else W.empty:SetText(L["No notices match that search."]) end
            child:SetHeight(math.max(1, y))
        end)
        if not ok then W.empty:SetText("|cffff5555" .. tostring(err) .. "|r"); W.empty:Show() end
    end
    panel:HookScript("OnShow", function() refresh(); C_Timer.After(0.05, refresh) end)
    panel:HookScript("OnSizeChanged", function() refresh() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(panel, function() refresh() end) end
    if GuildOS.Bulletin then GuildOS.Bulletin.uiRefresh = refresh end
    C_Timer.After(0.05, refresh)
    return refresh
end

local function BuildBulletinSub(panel)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return BuildBulletinSubArt(panel) end
    local isOfficer = GuildOS:IsOfficer()
    local MAX = (GuildOS.Bulletin and GuildOS.Bulletin.MAX) or 20
    local editingId        -- the notice being edited, while the field holds its text (#9)
    local expiry = 1       -- an index into BULLETIN_DAYS: what the next post gets (#10)
    local search = ""      -- the search text, lower-cased (#11)
    local refresh, updateEditing

    -- Offsets from the panel's top: the field row, the search and controls row, the status line, the list.
    local R1 = GAP
    local R2 = isOfficer and (GAP + FIELD_H + GAP) or GAP
    local R3 = R2 + FIELD_H + GAP
    local listTop = R3 + 16 + GAP

    local box, postBtn, cancelBtn, counterFS, expiryBtn
    if isOfficer then
        -- One field, so one label beside it, then its button (#371). It shows a hint while empty (#3).
        local label = UI:CreateText(panel, L["Notice:"], 12)
        postBtn = UI:CreateButton(panel, L["Post"], 84, FIELD_H)
        box = UI:CreateInput(panel, 0, FIELD_H, { max = BULLETIN_MAX_CHARS, placeholder = L["Write a notice..."] })
        box:SetPoint("TOPLEFT", math.ceil(label:GetStringWidth() or 0) + GAP, -R1)
        box:SetPoint("TOPRIGHT", -(GAP + UI.ReserveFor(postBtn, GAP)), -R1)
        label:SetPoint("RIGHT", box, "LEFT", -GAP, 0)
        postBtn:SetPoint("LEFT", box, "RIGHT", GAP, 0)
    end

    -- The search box, on both rows of controls (#11).
    local searchBox = UI:CreateInput(panel, 200, FIELD_H, { placeholder = L["Search notices..."] })
    searchBox:SetPoint("TOPLEFT", 0, -R2)

    if isOfficer then
        expiryBtn = UI:CreateButton(panel, expiryText(expiry), 124, FIELD_H)
        expiryBtn:SetPoint("LEFT", searchBox, "RIGHT", GAP, 0)
        tipOn(expiryBtn, L["How long the next notice stays up."])
        expiryBtn:SetScript("OnClick", function()
            expiry = expiry % #BULLETIN_DAYS + 1
            expiryBtn.label:SetText(expiryText(expiry))
        end)

        cancelBtn = UI:CreateButton(panel, L["Cancel"], 84, FIELD_H)
        cancelBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -R2)
        cancelBtn:Hide()
        counterFS = UI:CreateText(panel, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        counterFS:SetText(string.format(L["%d / %d"], 0, BULLETIN_MAX_CHARS))
        box:HookScript("OnTextChanged", function(self)
            local t = self:GetText() or ""
            local n = (strlenutf8 and strlenutf8(t)) or #t
            counterFS:SetText(string.format(L["%d / %d"], n, BULLETIN_MAX_CHARS))
        end)
    end

    -- The counter sits at the right, or beside Cancel while a notice is being edited (#4, #9).
    local function placeCounter()
        if not counterFS then return end
        counterFS:ClearAllPoints()
        if editingId then
            counterFS:SetPoint("RIGHT", cancelBtn, "LEFT", -GAP, 0)
        else
            counterFS:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -(R2 + math.floor((FIELD_H - 12) / 2)))
        end
    end

    -- While editing, the button says Save and Cancel shows; otherwise it says Post.
    updateEditing = function()
        if postBtn then postBtn.label:SetText(editingId and L["Save"] or L["Post"]) end
        if cancelBtn then cancelBtn:SetShown(editingId ~= nil) end
        placeCounter()
    end

    local statusFS = UI:CreateText(panel, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    statusFS:SetPoint("TOPLEFT", 0, -R3)
    local syncFS = UI:CreateText(panel, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    syncFS:SetPoint("TOPRIGHT", 0, -R3)

    local _, child = makeScroll(panel, "GuildOSHubBulletinScroll", listTop)

    if isOfficer then
        local function doPost()
            local text = strtrim(box:GetText() or "")
            if text == "" then
                GuildOS:Print(L["Type a notice first."])
                box:SetFocus()
                return
            end
            if GuildOS.Bulletin then
                if editingId then
                    GuildOS.Bulletin:Edit(editingId, text)
                else
                    GuildOS.Bulletin:Post(text, BULLETIN_DAYS[expiry])
                end
            end
            editingId = nil
            box:SetText("")
            box:SetFocus()   -- it stays in the field for the next notice (#18)
            updateEditing()
        end
        box:SetScript("OnEnterPressed", doPost)
        postBtn:SetScript("OnClick", doPost)
        tipOn(postBtn, L["Post this notice."])
        cancelBtn:SetScript("OnClick", function()
            editingId = nil
            box:SetText("")
            box:ClearFocus()
            updateEditing()
        end)
        tipOn(cancelBtn, L["Stop editing and clear the field."])
    end

    searchBox:HookScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        search = strtrim(self:GetText() or ""):lower()
        GuildOS:SafeCall(refresh)
    end)

    refresh = function()
        clear(child)
        local bulletin = GuildOS.Bulletin
        local stored = (bulletin and bulletin:GetMessages()) or {}
        local all = (bulletin and bulletin:Shown()) or {}

        -- The search keeps the notices whose text or author has its text (#11).
        local shown = {}
        for _, m in ipairs(all) do
            local text = (m.text or ""):lower()
            local who = (m.author or ""):lower()
            if search == "" or text:find(search, 1, true) or who:find(search, 1, true) then
                shown[#shown + 1] = m
            end
        end

        -- The status line: how many the board holds, against its cap (#12), or who may post (#14); and when it
        -- last changed here (#15).
        if isOfficer then
            local n = #stored
            statusFS:SetText(string.format(L["%d of %d notices"], n, MAX))
            local near = n >= MAX - 4
            local col = near and C.warn or C.textSoft
            statusFS:SetTextColor(col.r, col.g, col.b)
        else
            statusFS:SetText(L["Officers post notices here."])
        end
        local at = GuildOS.db and GuildOS.db.bulletin and GuildOS.db.bulletin.syncedAt
        syncFS:SetText(at and string.format(L["Updated %s"], GuildOS:DateText(at, " %H:%M")) or "")

        -- The newest notice that is not pinned: its "Latest" tag (#7).
        local newest
        for _, m in ipairs(all) do
            if not m.pinned and (not newest or (m.ts or 0) > (newest.ts or 0)) then newest = m end
        end

        local y = 0
        for _, m in ipairs(shown) do
            local id, text = m.id, m.text or ""
            local textFS = UI:CreateText(child, text, 12, C.text.r, C.text.g, C.text.b)
            textFS:SetPoint("TOPLEFT", 0, -y)
            textFS:SetPoint("TOPRIGHT", 0, -y)
            textFS:SetJustifyH("LEFT")
            local th = textFS:GetStringHeight() or 14

            -- A rule between one notice and the next (#1).
            if y > 0 then
                local rule = child:CreateTexture(nil, "ARTWORK")
                rule:SetColorTexture(C.line.r, C.line.g, C.line.b, 1)
                rule:SetHeight(1)
                rule:SetPoint("TOPLEFT", 0, -(y - 7))
                rule:SetPoint("TOPRIGHT", 0, -(y - 7))
            end

            -- The meta line: author (#2), how long ago (#6), edited, its expiry (#10), and the Pinned or Latest tag (#7, #8).
            local metaY = y + th + 2
            local bits = { authorText(m.author), GuildOS:TimeAgo(m.ts or 0) }
            if m.edited then bits[#bits + 1] = L["edited"] end
            if m.expires then bits[#bits + 1] = string.format(L["until %s"], GuildOS:DateText(m.expires, "")) end
            if m.pinned then
                bits[#bits + 1] = rgbHex(C.gold) .. L["Pinned"] .. "|r"
            elseif newest and newest.id == id then
                bits[#bits + 1] = rgbHex(C.gold) .. L["Latest"] .. "|r"
            end
            local meta = UI:CreateText(child, table.concat(bits, " · "), 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            meta:SetPoint("TOPLEFT", 0, -metaY)

            -- The full time on hover over the meta line (#6).
            local hit = CreateFrame("Frame", nil, child)
            hit:SetPoint("TOPLEFT", meta, "TOPLEFT", 0, 0)
            hit:SetSize(math.max(20, meta:GetStringWidth() or 20), 14)
            hit:EnableMouse(true)
            tipOn(hit, string.format(L["Posted %s"], GuildOS:DateText(m.ts or 0, " %H:%M")))

            if isOfficer then
                local del = UI:CreateButton(child, "\195\151", 24, 18)   -- the multiplication sign
                del:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(metaY - 2))
                tipOn(del, L["Delete this notice."])
                del:SetScript("OnClick", function()
                    GuildOS:ShowDialog("GUILDOS_BULLETIN_DELETE", L["Delete this notice? Everyone in the guild loses it."], nil, {
                        run = function() if GuildOS.Bulletin then GuildOS.Bulletin:Remove(id) end end,
                    })
                end)

                local chat = UI:CreateButton(child, L["Chat"], 52, 18)
                chat:SetPoint("RIGHT", del, "LEFT", -4, 0)
                tipOn(chat, L["Send this notice to guild chat."])
                chat:SetScript("OnClick", function()
                    GuildOS:ShowDialog("GUILDOS_BULLETIN_CHAT", L["Send this notice to guild chat?"], nil, {
                        run = function() GuildOS.Compat.SendChatMessage(text, "GUILD") end,
                    })
                end)

                local edit = UI:CreateButton(child, L["Edit"], 48, 18)
                edit:SetPoint("RIGHT", chat, "LEFT", -4, 0)
                tipOn(edit, L["Edit this notice."])
                edit:SetScript("OnClick", function()
                    editingId = id
                    box:SetText(text)
                    box:SetFocus()
                    updateEditing()
                end)

                local pin = UI:CreateButton(child, m.pinned and L["Unpin"] or L["Pin"], 52, 18)
                pin:SetPoint("RIGHT", edit, "LEFT", -4, 0)
                tipOn(pin, m.pinned and L["Unpin this notice."] or L["Pin this notice to the top."])
                pin:SetScript("OnClick", function() if GuildOS.Bulletin then GuildOS.Bulletin:Pin(id) end end)
            end

            y = y + th + 2 + (isOfficer and 18 or 14) + 14
        end

        if #all == 0 then
            local empty = UI:CreateText(child,
                isOfficer and L["No notices yet. Write the first one above."] or L["Officers will post news here."],
                12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            empty:SetPoint("TOPLEFT", 0, 0)
        elseif #shown == 0 then
            local none = UI:CreateText(child, L["No notices match that search."], 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            none:SetPoint("TOPLEFT", 0, 0)
        end
        child:SetHeight(math.max(1, y))
    end

    updateEditing()
    if GuildOS.Bulletin then GuildOS.Bulletin.uiRefresh = refresh end
    return refresh
end

----------------------------------------------------------------------
-- CALL TO ARMS sub-panel (issue #108): officers send, everyone sees the
-- recent calls, answers them and sets how they want to be told.
----------------------------------------------------------------------

local function shortName(n)
    return (Ambiguate and Ambiguate(n or "", "short")) or (n or "")
end

local function BuildCallToArmsSub(panel)
    local CTA = GuildOS.CallToArms
    local officer = GuildOS:IsOfficer()
    local selected = CTA:Default()     -- the template the chips and Send use
    local selectedMeet                 -- id of the meeting point picked, or nil
    local rows = {}                    -- { frame, kids, rowH, manual }: wrapped again on every resize
    local chips = {}                   -- template id -> its chip button
    local lines = {}                   -- the pooled recent-call lines
    local builtinRow, ownRow, meetRow, zoneRow, msgRow, meetInputRow, actionRow, alertRow, chatRow
    local msgBox, zoneBox, whenBox, nameBox, meetBox
    local renameBtn, dupBtn, deleteBtn, defaultBtn
    local paintSelected, paintMeets, applyTemplate, buildChips

    local function reflow()
        -- As wide as the content: flush left, GAP short of the right edge (#371).
        local w = (panel:GetWidth() or 0) - GAP
        if w < 200 then w = 600 end   -- not laid out yet: OnSizeChanged wraps it again
        for _, r in ipairs(rows) do
            r.frame:SetWidth(w)
            if not r.manual then UI:FlowBar(r.frame, r.kids, { gap = 4, rowGap = 4, rowH = r.rowH }) end
        end
    end
    panel:SetScript("OnSizeChanged", reflow)

    -- A row under `anchor` (or at the top): its children are flowed into it by reflow.
    local function newRow(anchor, gapY, rowH, manual)
        local f = CreateFrame("Frame", nil, panel)
        if anchor then f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gapY or GAP))
        else f:SetPoint("TOPLEFT", 0, -GAP) end
        local r = { frame = f, kids = {}, rowH = rowH or 22, manual = manual }
        rows[#rows + 1] = r
        return r
    end
    local function label(anchor, text)
        local fs = UI:CreateText(panel, text, 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -GAP)
        return fs
    end
    local function clearRow(r)
        for _, k in ipairs(r.kids) do k:Hide() end
        r.kids = {}
    end
    local function chip(r, text, width, onClick)
        local b = UI:CreateButton(r.frame, text, width, 22)
        b:SetScript("OnClick", onClick)
        r.kids[#r.kids + 1] = b
        return b
    end
    local function setEnabled(b, on)
        if on then b:Enable() else b:Disable() end
    end
    local function checkbox(r, text, get, set)
        local cb = UI:CreateCheckbox(r.frame, text, 16)
        cb:SetWidth(30 + (cb.label:GetStringWidth() or 100))
        cb.checkbox:SetChecked(get())
        cb.checkbox.onChanged = function(_, checked) set(checked and true or false) end
        r.kids[#r.kids + 1] = cb
        return cb
    end
    local function setting(key) return function(v) GuildOS:SetSetting(key, v) end end

    -- Opens the Groups board: it lives here, not in the recent calls, so it is not taken for a filter.
    local boardRow = newRow(nil, nil, 22)
    if GuildOS.LFGBoard then
        chip(boardRow, L["Open Groups board"], 180, function() GuildOS.LFGBoard:Show() end)
    end
    local above = boardRow.frame

    if officer then
        local head = UI:CreateSectionTitle(panel, L["Send a call"], false)
        head:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -SECTION_SPACE)

        local bl = label(head, L["Ready-made"])
        builtinRow = newRow(bl, GAP, 22)
        local ol = label(builtinRow.frame, L["Your templates"])
        ownRow = newRow(ol, GAP, 22)

        -- The message: left empty, the call carries the template's own message (#371).
        local sendBtn = UI:CreateButton(panel, L["Send"], 88, FIELD_H)
        msgRow = newRow(ownRow.frame, GAP, FIELD_H, true)
        msgRow.frame:SetHeight(FIELD_H)
        msgBox = UI:CreateInput(msgRow.frame, 0, FIELD_H, { placeholder = L["Message (optional)"] })
        msgBox:SetPoint("TOPLEFT", msgRow.frame, "TOPLEFT", 0, 0)
        msgBox:SetPoint("TOPRIGHT", msgRow.frame, "TOPRIGHT", -UI.ReserveFor(sendBtn, GAP), 0)
        msgBox:SetMaxBytes(CTA.TEXT_MAX + 1)   -- the call is cut at bytes, not letters: Cyrillic is two each
        sendBtn:SetPoint("TOPRIGHT", msgRow.frame, "TOPRIGHT", 0, 0)

        -- Where and when: the zone defaults to where I am, the time to now.
        zoneRow = newRow(msgRow.frame, GAP, FIELD_H)
        zoneBox = UI:CreateInput(zoneRow.frame, 170, FIELD_H, { max = 60, placeholder = L["Zone (blank = here)"] })
        zoneRow.kids[#zoneRow.kids + 1] = zoneBox
        whenBox = UI:CreateInput(zoneRow.frame, 170, FIELD_H, { max = 12, placeholder = L["When: now, +10 or 20:30"] })
        zoneRow.kids[#zoneRow.kids + 1] = whenBox
        local hereBtn = chip(zoneRow, L["Use my zone"], 110, function()
            zoneBox:SetText((CTA:Where()))
        end)
        hereBtn:SetHeight(FIELD_H)

        -- Meeting point: pick one of the saved ones, or none.
        local ml = label(zoneRow.frame, L["Meet at"])
        meetRow = newRow(ml, GAP, 22)
        meetInputRow = newRow(meetRow.frame, GAP, FIELD_H)
        meetBox = UI:CreateInput(meetInputRow.frame, 170, FIELD_H, { max = CTA.MEET_MAX, placeholder = L["New meeting point"] })
        meetInputRow.kids[#meetInputRow.kids + 1] = meetBox
        local saveMeet = chip(meetInputRow, L["Save point"], 110, function()
            local ok, why = CTA:AddMeet(meetBox:GetText())
            if not ok then GuildOS:Print(why) return end
            meetBox:SetText("")
            paintMeets()
        end)
        saveMeet:SetHeight(FIELD_H)
        local removeMeet = chip(meetInputRow, L["Remove point"], 120, function()
            if not selectedMeet then return end
            CTA:RemoveMeet(selectedMeet)
            selectedMeet = nil
            paintMeets()
        end)
        removeMeet:SetHeight(FIELD_H)

        -- Templates: save this message as one, and act on the one picked.
        actionRow = newRow(meetInputRow.frame, GAP, FIELD_H)
        nameBox = UI:CreateInput(actionRow.frame, 160, FIELD_H, { placeholder = L["Title"] })
        nameBox:SetMaxBytes(CTA.NAME_MAX + 1)
        actionRow.kids[#actionRow.kids + 1] = nameBox
        chip(actionRow, L["Save as template"], 130, function()
            local meetName = ""
            if selectedMeet then
                for _, m in ipairs(CTA:Meets()) do if m.id == selectedMeet then meetName = m.name end end
            end
            local tpl = CTA:Template(selected)
            local ok, why = CTA:SaveTemplate(nameBox:GetText(), msgBox:GetText(), tpl and tpl.kind, meetName, whenBox:GetText())
            if not ok then GuildOS:Print(why) return end
            nameBox:SetText("")
            buildChips()
        end)
        renameBtn = chip(actionRow, L["Rename"], 80, function()
            local ok, why = CTA:RenameTemplate(selected, nameBox:GetText())
            if not ok then GuildOS:Print(why) return end
            nameBox:SetText("")
            buildChips()
        end)
        dupBtn = chip(actionRow, L["Duplicate"], 90, function()
            local ok, newId = CTA:DuplicateTemplate(selected)
            if not ok then return end
            selected = newId
            buildChips()
            applyTemplate(newId)
        end)
        defaultBtn = chip(actionRow, L["Make default"], 110, function()
            CTA:SetDefault(selected)
            buildChips()
        end)
        deleteBtn = chip(actionRow, L["Delete"], 80, function()
            CTA:DeleteTemplate(selected)
            selected = CTA:Default()
            buildChips()
            applyTemplate(selected)
        end)

        -- Send: the message box and the button share the row's width.
        local send = function()
            local meetName = ""
            if selectedMeet then
                for _, m in ipairs(CTA:Meets()) do if m.id == selectedMeet then meetName = m.name end end
            end
            local ok = CTA:Send(selected, msgBox:GetText(), { zone = zoneBox:GetText(), when = whenBox:GetText(), meet = meetName })
            if ok then msgBox:ClearFocus() end
        end
        sendBtn:SetScript("OnClick", send)
        msgBox:SetScript("OnEnterPressed", send)   -- a key press is a hardware event, as a click is

        -- Chips and the meeting points.
        buildChips = function()
            for k in pairs(chips) do chips[k] = nil end
            clearRow(builtinRow)
            clearRow(ownRow)
            for _, t in ipairs(CTA:Templates()) do
                local r = t.builtin and builtinRow or ownRow
                local text = t.name
                if t.id == CTA:Default() then text = string.format(L["%s (default)"], t.name) end
                local id = t.id
                chips[id] = chip(r, text, 150, function() applyTemplate(id) end)
            end
            paintSelected()
        end
        paintSelected = function()
            for id, b in pairs(chips) do UI:SetSelected(b, id == selected) end
            local t = CTA:Template(selected)
            local own = t and not t.builtin
            setEnabled(renameBtn, own)
            setEnabled(deleteBtn, own)
            reflow()
        end
        paintMeets = function()
            clearRow(meetRow)
            local none = chip(meetRow, L["No meeting point"], 140, function()
                selectedMeet = nil
                paintMeets()
            end)
            UI:SetSelected(none, selectedMeet == nil)
            for _, m in ipairs(CTA:Meets()) do
                local id = m.id
                local b = chip(meetRow, m.name, 140, function()
                    selectedMeet = id
                    paintMeets()
                end)
                UI:SetSelected(b, selectedMeet == id)
            end
            reflow()
        end
        applyTemplate = function(id)
            local t = CTA:Template(id)
            if not t then return end
            selected = id
            msgBox:SetText(t.text or "")
            whenBox:SetText(t.when or "")
            selectedMeet = nil
            if t.meet then
                for _, m in ipairs(CTA:Meets()) do if m.name == t.meet then selectedMeet = m.id end end
            end
            paintMeets()
            paintSelected()
        end
        zoneBox:SetText((CTA:Where()))
        buildChips()
        paintMeets()
        applyTemplate(selected)
        above = actionRow.frame
    end

    -- Everyone: how a call reaches me. Popups, then the types to hear, then the chat line.
    local mine = UI:CreateSectionTitle(panel, L["My alerts"], not officer)
    if officer then mine:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -SECTION_SPACE)
    else mine:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -GAP) end
    local pl = label(mine, L["Popups"])
    local popRow = newRow(pl, GAP, 18)
    checkbox(popRow, L["Show popups"], function() return CTA:PopupsOn() end, setting("ctaPopups"))
    checkbox(popRow, L["Play a sound"], function() return CTA:SoundOn() end, setting("ctaSound"))
    checkbox(popRow, L["Quiet in instances and combat"], function() return CTA:QuietOn() end, setting("ctaQuiet"))

    local tl = label(popRow.frame, L["Call types"])
    local typeRow = newRow(tl, GAP, 22)
    checkbox(typeRow, L["Mute all"], function() return CTA:MuteAll() end, setting("ctaMuteAll"))
    for _, k in ipairs(CTA.KINDS) do
        local id, sound = k.id, k.sound
        checkbox(typeRow, k.title, function() return not CTA:Muted(id) end,
            function(v) GuildOS:SetSetting("ctaMute_" .. id, not v) end)
        local hear = chip(typeRow, L["Hear"], 56, function()
            if PlaySound then pcall(PlaySound, sound, "Master") end
        end)
        hear:SetHeight(18)
    end
    above = typeRow.frame

    if officer then
        local cl = label(typeRow.frame, L["Chat"])
        chatRow = newRow(cl, GAP, 18)
        checkbox(chatRow, L["Also post in guild chat"], function() return CTA:ChatOn() end, setting("ctaChat"))
        above = chatRow.frame
    end

    -- The recent calls: the newest first, with the answers and, for an officer, Close.
    local recentHead = UI:CreateSectionTitle(panel, L["Recent calls"])
    recentHead:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -SECTION_SPACE)
    local _, child = makeScroll(panel, "GuildOSHubCTAScroll", recentHead)
    reflow()

    local empty = UI:CreateText(child, L["No calls yet."], 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:SetPoint("TOPLEFT", 0, 0)
    local function lineAt(i)
        local ln = lines[i]
        if ln then return ln end
        ln = {}
        ln.text = UI:CreateText(child, "", 12, C.text.r, C.text.g, C.text.b)
        ln.meta = UI:CreateText(child, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        ln.go = UI:CreateButton(child, L["On my way"], 92, 20)
        ln.go:SetScript("OnClick", function() CTA:Answer(ln.id, "going") end)
        ln.maybe = UI:CreateButton(child, L["Maybe"], 62, 20)
        ln.maybe:SetScript("OnClick", function() CTA:Answer(ln.id, "maybe") end)
        ln.cant = UI:CreateButton(child, L["Can't"], 62, 20)
        ln.cant:SetScript("OnClick", function() CTA:Answer(ln.id, "cant") end)
        ln.close = UI:CreateButton(child, L["Close"], 56, 20)
        ln.close:SetScript("OnClick", function() CTA:Close(ln.id) end)
        lines[i] = ln
        return ln
    end

    local function refresh()
        reflow()
        local now, y = GetServerTime(), 0
        local amOfficer = GuildOS:IsOfficer()
        for i, e in ipairs(CTA.recent) do
            local ln = lineAt(i)
            ln.id = e.id
            local open = not e.mine and not e.closed and now - (tonumber(e.ts) or 0) <= CTA.MAX_AGE
            local vis = {}
            if open then vis[#vis + 1] = ln.go; vis[#vis + 1] = ln.maybe; vis[#vis + 1] = ln.cant end
            if amOfficer and not e.closed then vis[#vis + 1] = ln.close end
            for _, b in ipairs({ ln.go, ln.maybe, ln.cant, ln.close }) do b:Hide() end
            -- Placed from the right; the leftmost one is vis[1], and the text stops short of it.
            local x = 0
            for j = #vis, 1, -1 do
                local b = vis[j]
                b:ClearAllPoints()
                b:SetPoint("TOPRIGHT", child, "TOPRIGHT", -x, -y)
                b:Show()
                x = x + b:GetWidth() + 4
            end
            ln.text:SetText(string.format("%s  %s", e.title or "", e.text or ""))
            ln.text:ClearAllPoints()
            ln.text:SetPoint("TOPLEFT", 0, -y)
            if vis[1] then ln.text:SetPoint("TOPRIGHT", vis[1], "TOPLEFT", -GAP, 0)
            else ln.text:SetPoint("TOPRIGHT", 0, -y) end
            ln.text:Show()
            local th = ln.text:GetStringHeight() or 14
            local tail = CTA:CountText(e)
            if tail == "" then tail = date("%H:%M", e.at or 0) end
            local meta = string.format("%s · %s · %s", e.zone or "", shortName(e.sender), tail)
            if e.meet then meta = meta .. " · " .. string.format(L["Meet at %s"], e.meet) end
            local status = CTA:WhenLine(e)
            if status then meta = meta .. " · " .. status end
            if e.closed then meta = meta .. " · " .. L["Closed"] end
            ln.meta:SetText(meta)
            ln.meta:ClearAllPoints()
            ln.meta:SetPoint("TOPLEFT", 0, -(y + math.max(th, 20) + 2))
            ln.meta:Show()
            y = y + math.max(th, 20) + 26
        end
        for i = #CTA.recent + 1, #lines do
            local ln = lines[i]
            ln.text:Hide(); ln.meta:Hide()
            for _, b in ipairs({ ln.go, ln.maybe, ln.cant, ln.close }) do b:Hide() end
        end
        empty:SetShown(#CTA.recent == 0)
        child:SetHeight(math.max(1, y))
    end
    -- Answers arrive by the dozen while the tab is closed; it catches up when it opens.
    CTA.uiRefresh = function() if panel:IsVisible() then refresh() end end
    return refresh
end

----------------------------------------------------------------------
-- POLLS sub-panel
----------------------------------------------------------------------
GuildOS.Dialogs["GUILDOS_POLL_CLOSE"] = {
    text = "%s", button1 = L["Close"], button2 = L["Cancel"],
    OnAccept = function(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
GuildOS.Dialogs["GUILDOS_POLL_DELETE"] = {
    text = "%s", button1 = L["Delete"], button2 = L["Cancel"],
    OnAccept = function(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
GuildOS.Dialogs["GUILDOS_POLL_CHAT"] = {
    text = "%s", button1 = L["Send"], button2 = L["Cancel"],
    OnAccept = function(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
GuildOS.Dialogs["GUILDOS_POLL_NOTICE"] = {
    text = "%s", button1 = L["Post"], button2 = L["Cancel"],
    OnAccept = function(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

----------------------------------------------------------------------
-- POLLS, the art version (OutlawOS look): the officers' card (question and options side by side, hidden
-- results, how long it stays open, Create Poll), the search and the filters, and the polls as framed cards
-- whose answers are bars to click. Polls' own rules, as before.
----------------------------------------------------------------------
local function BuildPollsSubArt(panel)
    local Art = GuildOS.Art
    local isOfficer = GuildOS:IsOfficer()
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 } }
    local DAYS = { false, 3, 7, 14 }
    local MAXO, MAXQ = 6, 150
    local S = { day = 1, filter = "open", search = "" }
    local W, H = { cards = {} }, {}
    local refresh

    function H.T(p, size, col, kind, justify)
        local fs = p:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    function H.btn(p, w, h, tex, label, size)
        local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 16, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 28)) end
        return b
    end
    function H.well(p)
        local f = CreateFrame("Frame", nil, p)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.03, 0.05, 0.75); bg:SetAllPoints()
        for _, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = f:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.75, 0.58, 0.32, 0.55)
            t:SetPoint(pts[1]); t:SetPoint(pts[2])
            if pts[3] then t:SetHeight(1) else t:SetWidth(1) end
        end
        return f
    end
    function H.edit(well, size, multi)
        local b = CreateFrame("EditBox", nil, well); b:SetAutoFocus(false)
        if multi then b:SetMultiLine(true) end
        Art.RefFont(b, size); b:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        b:SetScript("OnEscapePressed", b.ClearFocus)
        local hit = CreateFrame("Button", nil, well); hit:SetAllPoints(); hit:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
        hit:SetScript("OnClick", function() b:SetFocus() end)
        return b
    end
    function H.tip(fr, text)
        fr:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(text, 1, 1, 1, true); GameTooltip:Show() end)
        fr:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function keyOf(name)
        local short = (name or ""):match("^([^-]+)") or name
        return GuildOS:GetPlayerKey(short, GetRealmName())
    end
    local function pollLine(p)
        return string.format(L["Poll: %s (%s)"], p.question or "", table.concat(p.options or {}, " / "))
    end

    ------------------------------------------------------------------ the officers' card
    local top = -8
    if isOfficer then
        W.form = Art.Ornate(panel, 24); W.form:SetPoint("TOPLEFT", 12, -8); W.form:SetPoint("TOPRIGHT", -12, -8); W.form:SetHeight(206)
        local lock = W.form:CreateTexture(nil, "ARTWORK"); lock:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon"); lock:SetSize(22, 22); lock:SetPoint("TOPLEFT", 18, -16)
        local head = H.T(W.form, 19, K.CREAM, "serifBold"); head:SetPoint("LEFT", lock, "RIGHT", 8, 0); head:SetText(L["Create a Poll (Officers only)"])
        W.qCap = H.T(W.form, 16, K.IVORY); W.qCap:SetPoint("TOPLEFT", 18, -50); W.qCap:SetText(string.format(L["Question (up to %d characters)"], MAXQ))
        W.oCap = H.T(W.form, 16, K.IVORY); W.oCap:SetText(L["Options (2-6, one per line)"])
        W.qW = H.well(W.form); W.qW:SetPoint("TOPLEFT", 18, -74); W.qW:SetHeight(78)
        W.oW = H.well(W.form); W.oW:SetPoint("TOPRIGHT", -18, -74); W.oW:SetHeight(78)
        W.oCap:SetPoint("BOTTOMLEFT", W.oW, "TOPLEFT", 0, 6)
        W.q = H.edit(W.qW, 16, true); W.q:SetPoint("TOPLEFT", 12, -8); W.q:SetPoint("BOTTOMRIGHT", -70, 8); W.q:SetMaxLetters(MAXQ)
        W.o = H.edit(W.oW, 16, true); W.o:SetPoint("TOPLEFT", 12, -8); W.o:SetPoint("BOTTOMRIGHT", -50, 8)
        W.qN = H.T(W.qW, 15, K.SOFT, nil, "RIGHT"); W.qN:SetPoint("BOTTOMRIGHT", -10, 6)
        W.oN = H.T(W.oW, 15, K.SOFT, nil, "RIGHT"); W.oN:SetPoint("BOTTOMRIGHT", -10, 6)
        W.q:SetScript("OnTabPressed", function() W.o:SetFocus() end)
        W.form:SetScript("OnSizeChanged", function(self)
            local w = ((self:GetWidth() or 800) - 36 - 16) / 2
            W.qW:SetWidth(w); W.oW:SetWidth(w)
        end)
        function H.countOpts()
            local n = 0
            for line in ((W.o:GetText() or "") .. "\n"):gmatch("([^\n]*)\n") do if strtrim(line) ~= "" then n = n + 1 end end
            return n
        end
        W.q:HookScript("OnTextChanged", function(self) W.qN:SetText(string.format("%d / %d", #(self:GetText() or ""), MAXQ)) end)
        W.o:HookScript("OnTextChanged", function()
            local n = H.countOpts()
            W.oN:SetText(string.format("%d / %d", n, MAXO))
            if n > MAXO then W.oN:SetTextColor(1, 0.55, 0.25) else W.oN:SetTextColor(K.SOFT[1], K.SOFT[2], K.SOFT[3]) end
        end)
        W.qN:SetText(string.format("%d / %d", 0, MAXQ)); W.oN:SetText(string.format("%d / %d", 0, MAXO))
        -- hidden results
        W.hide = CreateFrame("Button", nil, W.form); W.hide:SetSize(240, 26); W.hide:SetPoint("TOPLEFT", 18, -168)
        local box = W.hide:CreateTexture(nil, "ARTWORK"); box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up"); box:SetSize(26, 26); box:SetPoint("LEFT")
        W.hideTick = W.hide:CreateTexture(nil, "OVERLAY"); W.hideTick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); W.hideTick:SetSize(26, 26); W.hideTick:SetPoint("LEFT"); W.hideTick:Hide()
        local hl = H.T(W.hide, 16, K.IVORY); hl:SetPoint("LEFT", 30, 0); hl:SetText(L["Hide results until closed"])
        W.hide:SetScript("OnClick", function() W.hideTick:SetShown(not W.hideTick:IsShown()) end)
        H.tip(W.hide, L["Nobody sees the counts until the poll closes, so early votes do not sway later ones."])
        -- how long it stays open
        W.dayL = H.T(W.form, 16, K.IVORY); W.dayL:SetPoint("LEFT", W.hide, "RIGHT", 60, 0); W.dayL:SetText(L["Stays open:"])
        W.dayB = {}
        local prev = W.dayL
        for i, d in ipairs(DAYS) do
            local b = H.btn(W.form, 100, 30, "ld_btn_dark", d and string.format(L["%d days"], d) or L["Stays open"], 15); b:Fit(90)
            b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 12 or 6, 0)
            b:SetScript("OnClick", function() S.day = i; H.paintDays() end)
            W.dayB[i] = b; prev = b
        end
        function H.paintDays() for i, b in ipairs(W.dayB) do b:SetFace(i == S.day and "ld_btn_gold" or "ld_btn_dark") end end
        H.paintDays()
        W.msg = H.T(W.form, 15, K.SOFT, nil, "RIGHT")
        W.create = H.btn(W.form, 150, 38, "ld_btn_gold", L["Create Poll"], 17); W.create:Fit(140); W.create:SetPoint("BOTTOMRIGHT", -18, 16)
        W.msg:SetPoint("RIGHT", W.create, "LEFT", -14, 0)
        W.create:SetScript("OnClick", function()
            local question = strtrim(((W.q:GetText() or ""):gsub("[\r\n]+", " ")))
            local opts, extra = {}, 0
            for line in ((W.o:GetText() or "") .. "\n"):gmatch("([^\n]*)\n") do
                local t = strtrim(line)
                if t ~= "" then if #opts < MAXO then opts[#opts + 1] = t else extra = extra + 1 end end
            end
            local function say(t, warn)
                W.msg:SetText(t)
                if warn then W.msg:SetTextColor(1, 0.55, 0.25) else W.msg:SetTextColor(K.SOFT[1], K.SOFT[2], K.SOFT[3]) end
            end
            if question == "" then say(L["Type a question first."], true); W.q:SetFocus(); return end
            if #opts < 2 then say(L["Add at least 2 options."], true); W.o:SetFocus(); return end
            if GuildOS.Polls then
                GuildOS.Polls:Create(question, opts, { hideResults = W.hideTick:IsShown() and true or nil, days = DAYS[S.day] })
            end
            W.q:SetText(""); W.o:SetText(""); W.q:ClearFocus(); W.o:ClearFocus()
            say(extra > 0 and string.format(L["Only the first %d options count."], MAXO) or L["Poll created."], extra > 0)
        end)
        top = -(8 + 206 + 10)
    end

    ------------------------------------------------------------------ search and filters
    W.sW = H.well(panel); W.sW:SetPoint("TOPLEFT", 12, top); W.sW:SetSize(280, 36)
    local mag = W.sW:CreateTexture(nil, "ARTWORK"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(18, 18)
    mag:SetPoint("LEFT", 10, -1); mag:SetVertexColor(0.98, 0.80, 0.42)
    W.s = H.edit(W.sW, 16); W.s:SetPoint("TOPLEFT", 36, 0); W.s:SetPoint("BOTTOMRIGHT", -8, 0)
    W.sHint = H.T(W.sW, 16, K.SOFT); W.sHint:SetPoint("LEFT", 37, 0); W.sHint:SetText(L["Search polls..."])
    W.s:SetScript("OnEnterPressed", W.s.ClearFocus)
    W.s:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    W.s:HookScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        W.sHint:SetShown(t == ""); S.search = strtrim(t):lower(); refresh()
    end)
    W.flt = {}
    local prev = W.sW
    for _, d in ipairs({ { "open", L["Open"] }, { "closed", L["Closed"] }, { "all", L["All"] } }) do
        local b = H.btn(panel, 80, 32, "ld_btn_dark", d[2], 16); b:Fit(70)
        b:SetPoint("LEFT", prev, "RIGHT", prev == W.sW and 16 or 6, 0)
        b:SetScript("OnClick", function() S.filter = d[1]; refresh() end)
        W.flt[d[1]] = b; prev = b
    end
    W.sum = H.T(panel, 16, K.IVORY); W.sum:SetPoint("LEFT", prev, "RIGHT", 16, 0)

    ------------------------------------------------------------------ the polls
    W.list = Art.Ornate(panel, 26)
    W.list:SetPoint("TOPLEFT", 12, top - 46); W.list:SetPoint("BOTTOMRIGHT", -12, 10)
    W.holder = CreateFrame("Frame", nil, W.list); W.holder:SetPoint("TOPLEFT", 12, -12); W.holder:SetPoint("BOTTOMRIGHT", -8, 12)
    local scroll, child = UI:CreateScrollFrame(W.holder, "GuildOSPollsArtScroll")
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    UI:BindScrollChildWidth(scroll, child)
    -- the empty state: a scroll with bars, its title and a line under it
    W.empty = CreateFrame("Frame", nil, W.list); W.empty:SetPoint("CENTER", 0, 20); W.empty:SetSize(600, 220)
    local scr = W.empty:CreateTexture(nil, "ARTWORK"); scr:SetTexture("Interface\\Icons\\INV_Misc_Note_06"); scr:SetSize(72, 72); scr:SetPoint("TOP", 0, 0)
    scr:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    for _, side in ipairs({ -1, 1 }) do
        local ln = W.empty:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.5); ln:SetSize(200, 1)
        ln:SetPoint(side < 0 and "RIGHT" or "LEFT", scr, side < 0 and "LEFT" or "RIGHT", side * 20, -10)
    end
    W.emptyT = H.T(W.empty, 24, K.CREAM, "serifBold", "CENTER"); W.emptyT:SetPoint("TOP", scr, "BOTTOM", 0, -18)
    W.emptyS = H.T(W.empty, 16, K.IVORY, nil, "CENTER"); W.emptyS:SetPoint("TOP", W.emptyT, "BOTTOM", 0, -10)

    function H.card(i)
        if W.cards[i] then return W.cards[i] end
        local c = Art.Ornate(child, 18)
        c.q = H.T(c, 20, K.CREAM, "serifBold"); c.q:SetWordWrap(true); c.q:SetPoint("TOPLEFT", 18, -16)
        c.state = H.T(c, 14, K.GOLD, "capsBold", "CENTER")
        c.stateBg = c:CreateTexture(nil, "ARTWORK")
        c.opts = {}
        c.meta = H.T(c, 15, K.SOFT); c.meta:SetWordWrap(true)
        c.btns = {}
        if isOfficer then
            for k, lab in ipairs({ L["Delete"], L["Notice"], L["Chat"], L["Close"] }) do
                local b = H.btn(c, 70, 28, "ld_btn_dark", lab, 15); b:Fit(60)
                if k == 1 then b:SetPoint("TOPRIGHT", -16, -14) else b:SetPoint("RIGHT", c.btns[k - 1], "LEFT", -6, 0) end
                c.btns[k] = b
            end
            H.tip(c.btns[1], L["Delete this poll and its votes."]); H.tip(c.btns[2], L["Post this poll to the bulletin board."])
            H.tip(c.btns[3], L["Send this poll to guild chat."])
        end
        W.cards[i] = c
        return c
    end
    function H.opt(c, k)
        if c.opts[k] then return c.opts[k] end
        local o = CreateFrame("Button", nil, c); o:SetHeight(34)
        o.bg = o:CreateTexture(nil, "BACKGROUND"); o.bg:SetColorTexture(0.02, 0.03, 0.05, 0.7); o.bg:SetAllPoints()
        o.fill = o:CreateTexture(nil, "BORDER"); o.fill:SetTexture(Art.Tex("tv_bar")); o.fill:SetPoint("TOPLEFT", 1, -1); o.fill:SetPoint("BOTTOMLEFT", 1, 1); o.fill:SetAlpha(0.45)
        o.edge = {}
        for _, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = o:CreateTexture(nil, "ARTWORK"); t:SetPoint(pts[1]); t:SetPoint(pts[2])
            if pts[3] then t:SetHeight(1) else t:SetWidth(1) end
            o.edge[#o.edge + 1] = t
        end
        local hl = o:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.7, 0.08); hl:SetAllPoints()
        o.mark = o:CreateTexture(nil, "OVERLAY"); o.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); o.mark:SetSize(22, 22); o.mark:SetPoint("LEFT", 6, 0)
        o.label = H.T(o, 16, K.CREAM); o.label:SetPoint("LEFT", 32, 0)
        o.count = H.T(o, 15, K.IVORY, nil, "RIGHT"); o.count:SetPoint("RIGHT", -12, 0)
        o:SetScript("OnEnter", function(self)
            if not self.tipLines then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.tipTitle or "", 1, 1, 1, true)
            for _, ln in ipairs(self.tipLines) do GameTooltip:AddLine(ln, 0.75, 0.75, 0.75, true) end
            GameTooltip:Show()
        end)
        o:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.opts[k] = o
        return o
    end

    function H.paintCard(c, p, myKey, width)
        local P = GuildOS.Polls
        local isClosed = P:IsClosed(p)
        local right = isOfficer and 340 or 30
        c.q:SetWidth(math.max(200, width - 36 - right - 90)); c.q:SetText(p.question or "")
        local qh = c.q:GetStringHeight() or 22
        c.stateBg:ClearAllPoints(); c.stateBg:SetPoint("LEFT", c.q, "LEFT", math.min(c.q:GetStringWidth() or 0, c.q:GetWidth()) + 14, 0)
        c.stateBg:SetSize(78, 22)
        if isClosed then c.stateBg:SetColorTexture(0.35, 0.12, 0.10, 0.9); c.state:SetText(L["CLOSED"]); c.state:SetTextColor(1, 0.7, 0.6)
        else c.stateBg:SetColorTexture(0.12, 0.35, 0.14, 0.9); c.state:SetText(L["OPEN"]); c.state:SetTextColor(0.75, 1, 0.7) end
        if qh > 28 then c.stateBg:ClearAllPoints(); c.stateBg:SetPoint("TOPLEFT", c.q, "TOPRIGHT", 10, 0) end
        c.state:ClearAllPoints(); c.state:SetPoint("CENTER", c.stateBg)
        local y = 16 + qh + 12

        local total, counts, voters = 0, {}, {}
        for voterKey, opt in pairs(p.votes or {}) do
            counts[opt] = (counts[opt] or 0) + 1; total = total + 1
            voters[opt] = voters[opt] or {}
            voters[opt][#voters[opt] + 1] = voterKey:match("^([^%-]+)") or voterKey
        end
        for _, n in pairs(voters) do table.sort(n) end
        local hidden = p.hideResults and not isClosed
        local topCount = 0
        if isClosed then for i = 1, #(p.options or {}) do topCount = math.max(topCount, counts[i] or 0) end end
        local myVote = p.votes and p.votes[myKey]
        local ow = math.max(240, math.min(width - 36, 900))
        for k, text in ipairs(p.options or {}) do
            local o = H.opt(c, k)
            o:ClearAllPoints(); o:SetPoint("TOPLEFT", 18, -y); o:SetWidth(ow)
            local n = counts[k] or 0
            local share = total > 0 and n / total or 0
            local mine = myVote == k
            for _, e in ipairs(o.edge) do
                if mine then e:SetColorTexture(0.98, 0.80, 0.42, 0.95) else e:SetColorTexture(0.75, 0.58, 0.32, 0.35) end
            end
            o.mark:SetShown(mine)
            local lead = isClosed and topCount > 0 and n == topCount
            o.label:SetText(text .. (lead and ("  |cffd9a84f" .. L["Leading"] .. "|r") or ""))
            if hidden then
                o.count:SetText("|cff9a9a9a" .. L["hidden"] .. "|r"); o.fill:Hide()
            else
                o.count:SetText(string.format("%d  \194\183  %d%%", n, math.floor(share * 100 + 0.5)))
                o.fill:SetShown(n > 0); o.fill:SetWidth(math.max(1, (ow - 2) * share))
            end
            o.tipTitle = text
            local lines = {}
            if not isClosed then lines[#lines + 1] = L["Click to vote."] end
            if hidden then lines[#lines + 1] = L["Results are hidden until the poll closes."]
            elseif #(voters[k] or {}) > 0 then lines[#lines + 1] = table.concat(voters[k], ", ")
            else lines[#lines + 1] = L["Nobody has voted for this yet."] end
            o.tipLines = lines
            local id = p.id
            o:SetScript("OnClick", function() if not isClosed and GuildOS.Polls then GuildOS.Polls:Vote(id, k) end end)
            o:Show()
            y = y + 40
        end
        for k = #(p.options or {}) + 1, #c.opts do c.opts[k]:Hide() end

        local bits = { string.format(total == 1 and L["%d vote"] or L["%d votes"], total), string.format(L["by %s"], p.author or "?"), GuildOS:TimeAgo(p.ts or 0) }
        if p.closed then bits[#bits + 1] = L["Closed"]
        elseif isClosed then bits[#bits + 1] = string.format(L["Closed %s"], GuildOS:DateText(p.closesAt or 0, ""))
        elseif p.closesAt then bits[#bits + 1] = "|cffd9a84f" .. string.format(L["Closes %s"], GuildOS:DateText(p.closesAt, "")) .. "|r" end
        if hidden then bits[#bits + 1] = L["Results hidden until closed"] end
        if myVote and p.options and p.options[myVote] then bits[#bits + 1] = "|cffe8c46a" .. string.format(L["You voted: %s"], p.options[myVote]) .. "|r"
        elseif isClosed then bits[#bits + 1] = L["You did not vote."]
        else bits[#bits + 1] = L["You have not voted yet."] end
        c.meta:ClearAllPoints(); c.meta:SetPoint("TOPLEFT", 18, -(y + 4)); c.meta:SetWidth(width - 36)
        c.meta:SetText(table.concat(bits, "  \194\183  "))
        y = y + 4 + (c.meta:GetStringHeight() or 16) + 18

        if isOfficer then
            local id, line = p.id, pollLine(p)
            c.btns[1]:SetScript("OnClick", function()
                GuildOS:ShowDialog("GUILDOS_POLL_DELETE", L["Delete this poll? Its votes go with it."], nil, { run = function() if GuildOS.Polls then GuildOS.Polls:Delete(id) end end })
            end)
            c.btns[2]:SetScript("OnClick", function()
                GuildOS:ShowDialog("GUILDOS_POLL_NOTICE", L["Post this poll to the bulletin board?"], nil, { run = function() if GuildOS.Bulletin then GuildOS.Bulletin:Post(line) end end })
            end)
            c.btns[3]:SetScript("OnClick", function()
                GuildOS:ShowDialog("GUILDOS_POLL_CHAT", L["Send this poll to guild chat?"], nil, { run = function() GuildOS.Compat.SendChatMessage(line:sub(1, 255), "GUILD") end })
            end)
            c.btns[4].label:SetText(isClosed and L["Reopen"] or L["Close"]); c.btns[4]:Fit(60)
            c.btns[4]:SetScript("OnClick", function()
                if isClosed then if GuildOS.Polls then GuildOS.Polls:Reopen(id) end
                else
                    GuildOS:ShowDialog("GUILDOS_POLL_CLOSE", L["Close this poll? Nobody can vote after."], nil, { run = function() if GuildOS.Polls then GuildOS.Polls:Close(id) end end })
                end
            end)
        end
        return y
    end

    refresh = function()
        local ok, err = pcall(function()
            local P = GuildOS.Polls
            for key, b in pairs(W.flt) do b:SetFace(S.filter == key and "ld_btn_gold" or "ld_btn_dark") end
            local list = (P and P:GetSorted()) or {}
            local myKey = keyOf(GuildOS.Compat.PlayerName())
            local openN, closedN = 0, 0
            for _, p in ipairs(list) do if P:IsClosed(p) then closedN = closedN + 1 else openN = openN + 1 end end
            W.sum:SetText(string.format(L["%d open  \194\183  %d closed"], openN, closedN))
            local width = child:GetWidth() or 900
            local y, shown = 0, 0
            for _, p in ipairs(list) do
                local isClosed = P:IsClosed(p)
                local pass = S.filter == "all" or (S.filter == "open" and not isClosed) or (S.filter == "closed" and isClosed)
                if pass and S.search ~= "" then
                    local hay = (p.question or "") .. " " .. table.concat(p.options or {}, " ") .. " " .. (p.author or "")
                    pass = hay:lower():find(S.search, 1, true) ~= nil
                end
                if pass then
                    shown = shown + 1
                    local c = H.card(shown)
                    c:ClearAllPoints(); c:SetPoint("TOPLEFT", 0, -y); c:SetWidth(width)
                    local ok2, h = pcall(H.paintCard, c, p, myKey, width)
                    if not ok2 then c.q:SetText("|cffff5555" .. tostring(h) .. "|r"); h = 70 end
                    c:SetHeight(h); c:Show()
                    y = y + h + 10
                end
            end
            for i = shown + 1, #W.cards do W.cards[i]:Hide() end
            child:SetHeight(math.max(1, y))
            W.empty:SetShown(shown == 0)
            if #list == 0 then
                W.emptyT:SetText(L["No polls yet"])
                W.emptyS:SetText(isOfficer and L["Create a poll above, and it shows up here for everyone to vote."]
                    or L["Officers create polls, and they show up here for everyone to vote."])
            elseif S.search ~= "" then W.emptyT:SetText(L["No polls match"]); W.emptyS:SetText(L["Try another search."])
            elseif S.filter == "closed" then W.emptyT:SetText(L["No closed polls"]); W.emptyS:SetText("")
            else W.emptyT:SetText(L["No open polls"]); W.emptyS:SetText(L["Closed polls are under Closed."]) end
        end)
        if not ok then W.emptyT:SetText("|cffff5555" .. tostring(err) .. "|r"); W.empty:Show() end
    end
    panel:HookScript("OnShow", function() refresh(); C_Timer.After(0.05, refresh) end)
    panel:HookScript("OnSizeChanged", function() refresh() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(panel, function() refresh() end) end
    if GuildOS.Polls then GuildOS.Polls.uiRefresh = refresh end
    C_Timer.After(0.05, refresh)
    return refresh
end

local function BuildPollsSub(panel)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return BuildPollsSubArt(panel) end
    local isOfficer = GuildOS:IsOfficer()
    local POLL_DAYS = { false, 3, 7, 14 }     -- the close-after choices on the form (#10)
    local POLL_MAX_OPTIONS = 6
    local POLL_MAX_QUESTION = 150
    local POLL_FILTERS = { { "open", "Open" }, { "closed", "Closed" }, { "all", "All" } }
    local filter = "open"                      -- which polls the list shows (#14)
    local dayIdx = 1                           -- into POLL_DAYS, the form's close-after choice
    local formMsg                              -- the form's own message line (#18)
    local formLast                             -- the form's last line; the filters hang under it
    local refresh                              -- set below; the filters and the buttons repaint through it

    local soft = C.textSoft
    local function setFormMsg(text, col)
        if not formMsg then return end
        formMsg:SetText(text or "")
        local c = col or soft
        formMsg:SetTextColor(c.r, c.g, c.b)
    end

    -- A tooltip with a title and plain lines under it: who picked an option, or a note (#8).
    local function listTip(frame, title, lines)
        frame:HookScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(title, GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b, true)
            for _, line in ipairs(lines) do
                GameTooltip:AddLine(line, soft.r, soft.g, soft.b, true)
            end
            GameTooltip:Show()
        end)
        frame:HookScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end

    -- The poll as one line for guild chat or the bulletin board (#13).
    local function pollLine(p)
        return string.format(L["Poll: %s (%s)"], p.question or "", table.concat(p.options or {}, " / "))
    end

    if isOfficer then
        -- The question says what it is while empty; the options box is three lines tall with its
        -- hint right under it (#371).
        local createBtn = UI:CreateButton(panel, L["Create Poll"], 110, FIELD_H)
        local qBox = UI:CreateInput(panel, 0, FIELD_H, { max = POLL_MAX_QUESTION, placeholder = L["Question..."] })
        qBox:SetPoint("TOPLEFT", 0, -GAP)
        qBox:SetPoint("TOPRIGHT", -(GAP + UI.ReserveFor(createBtn, GAP)), -GAP)
        createBtn:SetPoint("LEFT", qBox, "RIGHT", GAP, 0)
        local oArea = UI:CreateTextArea(panel, 0, 56)   -- a multi-line EditBox alone shrinks to one line
        oArea:SetPoint("TOPLEFT", qBox, "BOTTOMLEFT", 0, -GAP)
        oArea:SetPoint("TOPRIGHT", createBtn, "BOTTOMRIGHT", 0, -GAP)
        local oBox = oArea.edit
        local hint = UI:CreateText(panel, L["One option per line (2-6)"], 11, soft.r, soft.g, soft.b)
        hint:SetPoint("TOPLEFT", oArea, "BOTTOMLEFT", 0, -4)
        local countFS = UI:CreateText(panel, "", 11, soft.r, soft.g, soft.b)
        countFS:SetPoint("TOPRIGHT", oArea, "BOTTOMRIGHT", 0, -4)

        local function countQuestion()
            countFS:SetText(string.format(L["Question: %d of %d characters"], #(qBox:GetText() or ""), POLL_MAX_QUESTION))
        end
        qBox:HookScript("OnTextChanged", countQuestion)
        countQuestion()

        -- The hint turns to a warning past six options: only six are kept (#17).
        local function paintOptions()
            local n = 0
            for line in (oBox:GetText() .. "\n"):gmatch("([^\n]*)\n") do
                if strtrim(line) ~= "" then n = n + 1 end
            end
            if n > POLL_MAX_OPTIONS then
                hint:SetText(string.format(L["Only the first %d options count."], POLL_MAX_OPTIONS))
                hint:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
            else
                hint:SetText(L["One option per line (2-6)"])
                hint:SetTextColor(soft.r, soft.g, soft.b)
            end
        end
        oBox:HookScript("OnTextChanged", paintOptions)

        -- Hidden results until it closes, and a close time for it on its own (#9, #10).
        local hideCb = UI:CreateCheckbox(panel, L["Hide results until closed"], 16)
        hideCb:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -GAP)
        local dayBtn = UI:CreateButton(panel, "", 170, FIELD_H)
        dayBtn:SetPoint("TOPLEFT", hideCb, "BOTTOMLEFT", 0, -GAP)
        local function dayText()
            local d = POLL_DAYS[dayIdx]
            return d and string.format(L["Closes in %d days"], d) or L["Stays open"]
        end
        dayBtn.label:SetText(dayText())
        dayBtn:SetScript("OnClick", function()
            dayIdx = dayIdx % #POLL_DAYS + 1
            dayBtn.label:SetText(dayText())
        end)
        tipOn(dayBtn, L["How long the poll stays open. It closes on its own after that."])

        formMsg = UI:CreateText(panel, "", 11, soft.r, soft.g, soft.b)
        formMsg:SetPoint("TOPLEFT", dayBtn, "BOTTOMLEFT", 0, -GAP)
        formLast = formMsg

        createBtn:SetScript("OnClick", function()
            local question = strtrim(qBox:GetText() or "")
            local opts, extra = {}, 0
            for line in (oBox:GetText() .. "\n"):gmatch("([^\n]*)\n") do
                local t = strtrim(line)
                if t ~= "" then
                    if #opts < POLL_MAX_OPTIONS then opts[#opts + 1] = t else extra = extra + 1 end
                end
            end
            if question == "" then
                setFormMsg(L["Type a question first."], C.warn)
                qBox:SetFocus()
                return
            end
            if #opts < 2 then
                setFormMsg(L["Add at least 2 options."], C.warn)
                oBox:SetFocus()
                return
            end
            if GuildOS.Polls then
                GuildOS.Polls:Create(question, opts, {
                    hideResults = hideCb.checkbox:GetChecked() and true or nil,
                    days = POLL_DAYS[dayIdx],
                })
            end
            qBox:SetText(""); oBox:SetText("")
            qBox:ClearFocus(); oBox:ClearFocus()
            paintOptions(); countQuestion()
            if extra > 0 then
                setFormMsg(string.format(L["Only the first %d options count."], POLL_MAX_OPTIONS), C.warn)
            else
                setFormMsg(L["Poll created."], soft)
            end
        end)
    end

    -- The filters (#14), and the summary of how many are open and closed (#16). The list hangs under them.
    local filterBtns, firstFilter, prevFilter = {}, nil, nil
    for _, d in ipairs(POLL_FILTERS) do
        local key = d[1]
        local b = UI:CreateButton(panel, L[d[2]], 70, 20)
        if prevFilter then
            b:SetPoint("LEFT", prevFilter, "RIGHT", 4, 0)
        elseif formLast then
            b:SetPoint("TOPLEFT", formLast, "BOTTOMLEFT", 0, -GAP)
        else
            b:SetPoint("TOPLEFT", 0, -GAP)
        end
        b:SetScript("OnClick", function()
            filter = key
            refresh()
        end)
        filterBtns[key] = b
        firstFilter = firstFilter or b
        prevFilter = b
    end
    local summaryFS = UI:CreateText(panel, "", 11, soft.r, soft.g, soft.b)
    summaryFS:SetPoint("LEFT", prevFilter, "RIGHT", GAP, 0)

    local _, child = makeScroll(panel, "GuildOSHubPollsScroll", firstFilter)

    local function keyOf(name)
        local short = (name or ""):match("^([^-]+)") or name
        return GuildOS:GetPlayerKey(short, GetRealmName())
    end

    refresh = function()
        clear(child)
        local P = GuildOS.Polls
        for key, b in pairs(filterBtns) do UI:SetSelected(b, filter == key) end
        local list = (P and P:GetSorted()) or {}
        local myKey = keyOf(GuildOS.Compat.PlayerName())
        local openN, closedN = 0, 0
        for _, p in ipairs(list) do
            if P:IsClosed(p) then closedN = closedN + 1 else openN = openN + 1 end
        end
        summaryFS:SetText(string.format(L["%d open · %d closed"], openN, closedN))

        local y, shown = 0, 0
        for _, p in ipairs(list) do
            local isClosed = P:IsClosed(p)
            if filter == "all" or (filter == "closed") == isClosed then
                shown = shown + 1
                if shown > 1 then
                    -- A rule between one poll and the next (#6).
                    y = y + 12
                    local rule = child:CreateTexture(nil, "ARTWORK")
                    rule:SetColorTexture(C.line.r, C.line.g, C.line.b, 1)
                    rule:SetHeight(1)
                    rule:SetPoint("TOPLEFT", 0, -(y - 6))
                    rule:SetPoint("TOPRIGHT", 0, -(y - 6))
                end

                -- The question in the text colour, a closed one in the soft one (#371).
                local qc = isClosed and soft or C.text
                local prefix = isClosed and ("[" .. L["closed"] .. "] ") or ""
                local q = UI:CreateText(child, prefix .. (p.question or ""), 12, qc.r, qc.g, qc.b)
                q:SetPoint("TOPLEFT", 0, -y)
                q:SetPoint("TOPRIGHT", 0, -y)
                q:SetJustifyH("LEFT")
                y = y + math.max(18, (q:GetStringHeight() or 14) + 4)

                -- The tallies. Hidden results show no counts until the poll closes (#9).
                local total, counts, voters = 0, {}, {}
                for voterKey, opt in pairs(p.votes or {}) do
                    counts[opt] = (counts[opt] or 0) + 1
                    total = total + 1
                    voters[opt] = voters[opt] or {}
                    voters[opt][#voters[opt] + 1] = voterKey:match("^([^%-]+)") or voterKey
                end
                for _, names in pairs(voters) do table.sort(names) end
                local hidden = p.hideResults and not isClosed
                local topCount = 0
                if isClosed then
                    for i = 1, #(p.options or {}) do topCount = math.max(topCount, counts[i] or 0) end
                end
                local myVote = p.votes and p.votes[myKey]

                for idx, optText in ipairs(p.options or {}) do
                    local n = counts[idx] or 0
                    local pct = total > 0 and math.floor(n / total * 100 + 0.5) or 0
                    local label = optText
                    if not hidden then
                        label = string.format("%s  (%d · %d%%)", optText, n, pct)
                        -- The option or options with the most votes, once it has closed (#2).
                        if isClosed and topCount > 0 and n == topCount then
                            label = label .. "  " .. rgbHex(C.gold) .. L["Leading"] .. "|r"
                        end
                    end
                    local btn = UI:CreateButton(child, label, 1, 20)
                    btn:SetPoint("TOPLEFT", 0, -y)
                    btn:SetPoint("TOPRIGHT", 0, -y)
                    -- My vote is the selected option, as every selection is marked (#371).
                    UI:SetSelected(btn, myVote == idx)
                    btn.label:ClearAllPoints()
                    btn.label:SetPoint("LEFT", 8, 0)

                    -- The share of the vote, as a bar behind the option (#1).
                    if not hidden and total > 0 and n > 0 then
                        local fill = btn:CreateTexture(nil, "BORDER")
                        fill:SetColorTexture(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.45)
                        fill:SetPoint("TOPLEFT", 1, -1)
                        fill:SetPoint("BOTTOMLEFT", 1, 1)
                        local share = n / total
                        local function size() fill:SetWidth(math.max(1, (btn:GetWidth() - 2) * share)) end
                        btn:HookScript("OnSizeChanged", size)
                        size()
                    end

                    -- Hover: who picked it (#8), or why the tallies are hidden.
                    local names = voters[idx] or {}
                    local lines = {}
                    if not isClosed then lines[#lines + 1] = L["Click to vote."] end
                    if hidden then
                        lines[#lines + 1] = L["Results are hidden until the poll closes."]
                    elseif #names > 0 then
                        for _, nm in ipairs(names) do lines[#lines + 1] = nm end
                    else
                        lines[#lines + 1] = L["Nobody has voted for this yet."]
                    end
                    listTip(btn, optText, lines)

                    if not isClosed then
                        local id, oi = p.id, idx
                        btn:SetScript("OnClick", function() if GuildOS.Polls then GuildOS.Polls:Vote(id, oi) end end)
                    end
                    y = y + 22
                end

                -- The meta line: the votes and the author in their class colour (#4), and when it was posted (#5).
                local metaY = y + 2
                local votesKey = total == 1 and L["%d vote · by %s"] or L["%d votes · by %s"]
                local meta = UI:CreateText(child, table.concat({
                    string.format(votesKey, total, authorText(p.author)),
                    GuildOS:TimeAgo(p.ts or 0),
                }, " · "), 11, soft.r, soft.g, soft.b)
                meta:SetPoint("TOPLEFT", 0, -metaY)
                local hit = CreateFrame("Frame", nil, child)
                hit:SetPoint("TOPLEFT", meta, "TOPLEFT", 0, 0)
                hit:SetSize(math.max(20, meta:GetStringWidth() or 20), 14)
                hit:EnableMouse(true)
                tipOn(hit, string.format(L["Posted %s"], GuildOS:DateText(p.ts or 0, " %H:%M")))

                -- The status line: closed or when it closes (#3, #10), hidden results, and my vote (#15).
                local status = {}
                if p.closed then
                    status[#status + 1] = L["Closed"]
                elseif isClosed then
                    status[#status + 1] = string.format(L["Closed %s"], GuildOS:DateText(p.closesAt or 0, ""))
                elseif p.closesAt then
                    status[#status + 1] = string.format(L["Closes %s"], GuildOS:DateText(p.closesAt, ""))
                end
                if hidden then status[#status + 1] = L["Results hidden until closed"] end
                if myVote and p.options and p.options[myVote] then
                    status[#status + 1] = string.format(L["You voted: %s"], p.options[myVote])
                elseif isClosed then
                    status[#status + 1] = L["You did not vote."]
                else
                    status[#status + 1] = L["You have not voted yet."]
                end
                local statusFS = UI:CreateText(child, table.concat(status, " · "), 11, soft.r, soft.g, soft.b)
                statusFS:SetPoint("TOPLEFT", 0, -(metaY + 15))
                y = metaY + 32

                if isOfficer then
                    local id = p.id
                    local line = pollLine(p)
                    -- Delete (#11), Notice (#13), Chat (#13), then Close or Reopen (#12, #19).
                    local del = UI:CreateButton(child, L["Delete"], 56, 18)
                    del:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(metaY - 2))
                    tipOn(del, L["Delete this poll and its votes."])
                    del:SetScript("OnClick", function()
                        GuildOS:ShowDialog("GUILDOS_POLL_DELETE", L["Delete this poll? Its votes go with it."], nil, {
                            run = function() if GuildOS.Polls then GuildOS.Polls:Delete(id) end end,
                        })
                    end)

                    local notice = UI:CreateButton(child, L["Notice"], 56, 18)
                    notice:SetPoint("RIGHT", del, "LEFT", -4, 0)
                    tipOn(notice, L["Post this poll to the bulletin board."])
                    notice:SetScript("OnClick", function()
                        GuildOS:ShowDialog("GUILDOS_POLL_NOTICE", L["Post this poll to the bulletin board?"], nil, {
                            run = function() if GuildOS.Bulletin then GuildOS.Bulletin:Post(line) end end,
                        })
                    end)

                    local chat = UI:CreateButton(child, L["Chat"], 52, 18)
                    chat:SetPoint("RIGHT", notice, "LEFT", -4, 0)
                    tipOn(chat, L["Send this poll to guild chat."])
                    chat:SetScript("OnClick", function()
                        GuildOS:ShowDialog("GUILDOS_POLL_CHAT", L["Send this poll to guild chat?"], nil, {
                            run = function() GuildOS.Compat.SendChatMessage(line:sub(1, 255), "GUILD") end,
                        })
                    end)

                    local toggle = UI:CreateButton(child, isClosed and L["Reopen"] or L["Close"], 62, 18)
                    toggle:SetPoint("RIGHT", chat, "LEFT", -4, 0)
                    if isClosed then
                        tipOn(toggle, L["Open this poll for votes again."])
                        toggle:SetScript("OnClick", function() if GuildOS.Polls then GuildOS.Polls:Reopen(id) end end)
                    else
                        tipOn(toggle, L["Close this poll. Nobody can vote after."])
                        toggle:SetScript("OnClick", function()
                            GuildOS:ShowDialog("GUILDOS_POLL_CLOSE", L["Close this poll? Nobody can vote after."], nil, {
                                run = function() if GuildOS.Polls then GuildOS.Polls:Close(id) end end,
                            })
                        end)
                    end
                end
            end
        end

        if shown == 0 then
            local msg = L["No open polls."]
            if #list == 0 then
                msg = L["No polls yet."]
            elseif filter == "closed" then
                msg = L["No closed polls."]
            end
            local empty = UI:CreateText(child, msg, 12, soft.r, soft.g, soft.b)
            empty:SetPoint("TOPLEFT", 0, 0)
        end
        child:SetHeight(math.max(1, y))
    end
    if GuildOS.Polls then GuildOS.Polls.uiRefresh = refresh end
    return refresh
end

----------------------------------------------------------------------
-- Guild chat feed (issues #124, #126), kept by Modules/GuildChat.lua. Laid out
-- like the alliance feed: one card per run of lines from one speaker, newest at
-- the bottom, a box underneath, and a tab per channel of the guild. Guild > Chat
-- builds the full page; the Now card builds the compact one (no search row).
----------------------------------------------------------------------
local CLASS_TEX = "Interface\\WorldStateFrame\\Icons-Classes"
local feeds = 0               -- each feed's scroll frame needs its own global name
local SEND_MAX = 240          -- the bytes Send keeps (GuildChat:Send)
local CHAT_GROUP_WINDOW = 120 -- a speaker's run breaks into a new card after two quiet minutes (#3)
local CHAT_MAX_W = 760        -- the widest a line of text runs (#2)
local CHAT_SIZES = { small = 10, normal = 11, large = 13 }
local CHAT_SIZE_NEXT = { small = "normal", normal = "large", large = "small" }
local SENT_MAX = 20           -- the lines the Up arrow can bring back (#10)

-- A channel is { id, name, kind }; nil, and the Guild tab, mean /g.
local function idOf(stream)
    return (stream and stream.kind ~= "guild") and stream.id or nil
end

local function streamLabel(stream)
    if stream.kind == "guild" then return L["Guild"] end
    if stream.kind == "officer" then return L["Officers"] end
    return stream.name or "?"
end

-- The key a channel's read mark goes by (#15, #16).
local function keyFor(stream)
    if not stream or stream.kind == "guild" then return "guild" end
    if stream.kind == "officer" then return "officer" end
    return "club:" .. tostring(stream.id)
end

-- The Mentions switch a channel alerts by, or nil where Mentions does not alert (#20).
local function alertKeyFor(stream)
    if not stream or stream.kind == "guild" then return "guild" end
    if stream.kind == "officer" then return "officer" end
    return nil
end

-- The player's own first name in gold wherever it appears in a line (#19). A line with a link in it
-- is left as it is, so the link keeps its colour codes.
local function markName(line, first)
    if first == "" or line:find("|H", 1, true) then return line end
    local low, needle = line:lower(), first:lower()
    local out, pos = {}, 1
    while true do
        local s, e = low:find(needle, pos, true)
        if not s then break end
        out[#out + 1] = line:sub(pos, s - 1)
        out[#out + 1] = GuildOS.GoldEsc() .. line:sub(s, e) .. "|r"
        pos = e + 1
    end
    out[#out + 1] = line:sub(pos)
    return table.concat(out)
end

-- A speaker's guild rank by name, from the game's own roster (OutlawOS). Read again at most every
-- 30 seconds: chat redraws on every line.
local chatRanks, chatRanksAt = {}, 0
local function chatRankOf(name)
    if type(name) ~= "string" then return nil end
    local now = GetTime and GetTime() or 0
    if now - chatRanksAt > 30 and GetNumGuildMembers and GetGuildRosterInfo then
        chatRanksAt = now
        chatRanks = {}
        for i = 1, (GetNumGuildMembers() or 0) do
            local full, rankName = GetGuildRosterInfo(i)
            if type(full) == "string" and rankName then
                chatRanks[(full:match("^([^%-]+)") or full):lower()] = rankName
            end
        end
    end
    return chatRanks[((name:match("^([^%-]+)") or name)):lower()]
end

-- What a speaker's icon says on hover: level, rank and zone from the roster (#7).
local function memberTip(frame, name)
    if not GameTooltip or not name then return end
    local soft = C.textSoft
    GameTooltip:SetOwner(frame, "ANCHOR_TOP")
    GameTooltip:AddLine(name, GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)
    local m = GuildOS.db and GuildOS.db.members and GuildOS.db.members[GuildOS:LocalMemberKey(name)]
    if type(m) == "table" then
        if m.level then GameTooltip:AddLine(string.format(L["Level %d"], m.level), soft.r, soft.g, soft.b) end
        local GM = GuildOS.GuildManager
        local rank = (GM and GM.GetRankName and m.rankIndex) and GM:GetRankName(m.rankIndex)
        if rank then GameTooltip:AddLine(string.format(L["Rank: %s"], GuildOS:ShownRank(name, rank)), soft.r, soft.g, soft.b) end
        if m.zone and m.zone ~= "" then GameTooltip:AddLine(string.format(L["Zone: %s"], m.zone), soft.r, soft.g, soft.b) end
    else
        GameTooltip:AddLine(L["Not on the roster."], soft.r, soft.g, soft.b)
    end
    GameTooltip:Show()
end

-- `top`: room over the feed. The Guild tab leaves GAP under its sub-tab bar, as on every sub-tab
-- (#371); a Now card gives none, and has no search row.
function GuildOS:CreateGuildChatFeed(panel, top, opts)
    local GC = GuildOS.GuildChat
    local full = top ~= nil
    local current   -- the channel open; nil is /g
    top = top or 0
    feeds = feeds + 1
    local soft, dim = C.textSoft, C.textDim
    local artChat = GuildOS.Art and GuildOS.Art.Active()
    -- The Now card on the Outlaw art asks for the canonical reference's look (opts.reference): borderless
    -- rows with round portraits, rounded tabs, one dark panel holding the feed and the message row.
    -- Every other feed (Guild > Chat, the AFK screen) keeps its own.
    local ref = artChat and not full and opts and opts.reference and true or false
    local Art = GuildOS.Art
    local refresh   -- set below; the tabs, the search and the buttons repaint through it
    local search = ""
    local dividerAt = 0   -- the read mark the channel open had when it was last left: where new lines start (#16)
    local seen = {}       -- per channel: when its lines were last read on this page (#15, #16)
    local sent, histAt = {}, 0
    local pinBottom = true
    local scrolling = false   -- a move to the bottom is queued for the next frame
    local waiting = false     -- a look after a chat lockdown is queued
    -- The Guild > Chat page on the Outlaw art (OutlawOS): taller tabs, a big feed and a big message row.
    local pg = artChat and full and not ref and GuildOS.Art.SetSerif ~= nil
    local chatTabH = ref and 26 or (pg and 42 or (artChat and 32 or TAB_H))
    local row = full and (chatTabH + 4) or 0

    -- The channel tabs, left; on the full page, the search box and the alert switch, right.
    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", 0, -top)
    bar:SetSize(400, chatTabH)
    UI:StyleSubTabBar(bar)
    bar:Hide()
    local tabs = {}
    local feedBox
    if ref then
        if bar.bg then bar.bg:SetAlpha(0) end   -- the tabs sit on the card's navy, not a panel strip
        feedBox = Art.Slice9(panel, "chat_feed", 8, "BACKGROUND", 0)
        feedBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(top + chatTabH))
        feedBox:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    end

    local searchBox, muteBtn
    if full then
        searchBox = UI:CreateInput(panel, 170, FIELD_H, { placeholder = L["Search this chat"] })
        searchBox:SetPoint("TOPRIGHT", 0, -(top + math.floor((TAB_H - FIELD_H) / 2)))
        searchBox:SetMaxLetters(60)
        searchBox:HookScript("OnTextChanged", function(self, userInput)
            if not userInput then return end
            search = strtrim(self:GetText() or ""):lower()
            refresh()
        end)
        muteBtn = UI:CreateButton(panel, "", 66, FIELD_H)
        muteBtn:SetPoint("TOPRIGHT", searchBox, "TOPLEFT", -6, 0)
        if pg then
            searchBox:SetSize(280, 36)
            searchBox:ClearAllPoints(); searchBox:SetPoint("TOPRIGHT", -6, -(top + 3))
            Art.RefFont(searchBox, 16)
            searchBox:SetTextInsets(30, 8, 0, 0)
            if searchBox.placeholder then Art.RefFont(searchBox.placeholder, 16); searchBox.placeholder:ClearAllPoints(); searchBox.placeholder:SetPoint("LEFT", 30, 0) end
            local mag = searchBox:CreateTexture(nil, "OVERLAY"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(18, 18)
            mag:SetPoint("LEFT", 8, -1); mag:SetVertexColor(0.98, 0.80, 0.42)
            muteBtn:SetSize(140, 36)
            muteBtn:ClearAllPoints(); muteBtn:SetPoint("RIGHT", searchBox, "LEFT", -10, 0)
            if muteBtn.label then Art.RefFont(muteBtn.label, 16); muteBtn.label:ClearAllPoints(); muteBtn.label:SetPoint("CENTER", 10, 0) end
            local bell = muteBtn:CreateTexture(nil, "OVERLAY"); bell:SetTexture("Interface\\Icons\\INV_Misc_Horn_01"); bell:SetSize(20, 20)
            bell:SetPoint("LEFT", 10, 0); bell:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            muteBtn.bell = bell
        end
    end

    local function paintMute()
        if not muteBtn then return end
        local key, cfg = alertKeyFor(current), GuildOS.db.mentions
        muteBtn:SetShown(key ~= nil and cfg ~= nil)
        if key and cfg then
            muteBtn.label:SetText(cfg[key] ~= false and L["Alerts on"] or L["Alerts off"])
            if muteBtn.bell then muteBtn.bell:SetDesaturated(cfg[key] == false) end
        end
    end
    if muteBtn then
        tipOn(muteBtn, L["Mention alerts for this channel. Click to switch them on or off."])
        muteBtn:SetScript("OnClick", function()
            local cfg, key = GuildOS.db.mentions, alertKeyFor(current)
            if not cfg or not key then return end
            cfg[key] = (cfg[key] == false)   -- on when it was off, off when it was on
            paintMute()
        end)
    end

    local holder = CreateFrame("Frame", nil, panel)
    local function anchorHolder(belowTabs)
        holder:ClearAllPoints()
        if ref then
            holder:SetPoint("TOPLEFT", feedBox, "TOPLEFT", 6, -6)
            holder:SetPoint("BOTTOMRIGHT", feedBox, "BOTTOMRIGHT", -6, 40)
            return
        end
        if full then
            holder:SetPoint("TOPLEFT", 0, -(top + row))
        elseif belowTabs then
            holder:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
        else
            holder:SetPoint("TOPLEFT", 0, -top)
        end
        holder:SetPoint("BOTTOMRIGHT", 0, pg and 60 or 32)
    end
    anchorHolder(false)
    local scroll, content = UI:CreateScrollFrame(holder, "GuildOSGuildChatScroll" .. feeds)
    scroll:SetAllPoints()

    -- The line to say where a message goes, then the box, then the counter, the text size and Send.
    local targetFS = UI:CreateText(panel, "", 11, soft.r, soft.g, soft.b)
    targetFS:SetPoint("BOTTOMLEFT", 0, 4 + math.floor((FIELD_H - 12) / 2))
    local input = UI:CreateInput(panel, 100, FIELD_H, ref and { placeholder = "Type a message..." } or nil)
    input:SetPoint("BOTTOMLEFT", 92, 4)
    input:SetPoint("BOTTOMRIGHT", -118, 4)
    input:SetMaxBytes(SEND_MAX + 1)   -- what Send keeps (240 bytes), plus the terminator
    input:SetTextInsets(6, 58, 0, 0)
    local counter = UI:CreateText(input, "", 10, soft.r, soft.g, soft.b)
    counter:SetPoint("RIGHT", input, "RIGHT", -6, 0)
    local function paintCounter()
        local n = #(input:GetText() or "")
        counter:SetText(string.format("%d/%d", n, SEND_MAX))
        local col = n > SEND_MAX - 40 and C.warn or soft
        counter:SetTextColor(col.r, col.g, col.b)
        -- The reference has no counter: it appears only as the limit nears.
        if ref then counter:SetShown(n > SEND_MAX - 40) end
    end
    input:HookScript("OnTextChanged", function(self, userInput)
        if userInput then histAt = 0 end
        paintCounter()
    end)
    paintCounter()

    local sendBtn = UI:CreateButton(panel, L["Send"], 62, FIELD_H)
    sendBtn:SetPoint("BOTTOMRIGHT", 0, 4)
    local sizeKey = GuildOS:GetSetting("guildChatSize")
    if not CHAT_SIZES[sizeKey] then sizeKey = "normal" end
    local sizeBtn = UI:CreateButton(panel, "Aa", 40, FIELD_H)
    sizeBtn:SetPoint("BOTTOMRIGHT", -70, 4)
    tipOn(sizeBtn, L["Change the size of the chat text."])
    local function cycleSize()
        sizeKey = CHAT_SIZE_NEXT[sizeKey] or "normal"
        GuildOS:SetSetting("guildChatSize", sizeKey)
        refresh()
    end
    sizeBtn:SetScript("OnClick", cycleSize)

    if pg then local okP, errP = pcall(function()
        -- The page's message row: "To Guild" in the reference font, a tall field, Aa, and a gold Send.
        Art.RefFont(targetFS, 17); targetFS:SetTextColor(0.93, 0.90, 0.83)
        targetFS:ClearAllPoints(); targetFS:SetPoint("BOTTOMLEFT", 8, 18)
        input:SetHeight(42)
        input:ClearAllPoints(); input:SetPoint("BOTTOMLEFT", 150, 8); input:SetPoint("BOTTOMRIGHT", -190, 8)
        Art.RefFont(input, 16); input:SetTextInsets(12, 70, 0, 0)
        if input.placeholder then Art.RefFont(input.placeholder, 16) end
        Art.RefFont(counter, 15)
        counter:ClearAllPoints(); counter:SetPoint("RIGHT", input, "RIGHT", -12, 0)
        local function face(b, tex, w, label, size, dark)
            b:SetSize(w, 42)
            local t = b:CreateTexture(nil, "ARTWORK", nil, 1); t:SetTexture(Art.Tex(tex)); t:SetAllPoints()
            local fs = b:CreateFontString(nil, "OVERLAY"); Art.RefFont(fs, size); fs:SetPoint("CENTER"); fs:SetText(label)
            if dark then fs:SetTextColor(0.16, 0.10, 0.04) else fs:SetTextColor(0.98, 0.94, 0.85) end
            if b.label then b.label:SetAlpha(0) end
        end
        face(sendBtn, "ld_btn_gold", 100, L["Send"], 18, false)
        sendBtn:ClearAllPoints(); sendBtn:SetPoint("BOTTOMRIGHT", -4, 8)
        face(sizeBtn, "ld_btn_dark", 64, "Aa", 18, false)
        sizeBtn:ClearAllPoints(); sizeBtn:SetPoint("RIGHT", sendBtn, "LEFT", -10, 0)
    end)
        if not okP then GuildOS:Print("OutlawOS chat row: " .. tostring(errP)) end
    end

    if ref then local okR, errR = pcall(function()
        -- The reference's message row: a rounded field aligned with the message text, a smiley at its right
        -- and a gold Send. "To Guild", the counter and the Aa button are not drawn; the smiley carries the
        -- text-size cycle, and the open tab says where a line goes.
        sendBtn:Hide(); sizeBtn:Hide()
        local ROW_H = 26
        local box = Art.Slice9(panel, "chat_input_navy", 8, "BACKGROUND", 2)
        sendBtn = CreateFrame("Button", nil, panel)
        sendBtn:SetSize(76, ROW_H)
        sendBtn:SetPoint("BOTTOMRIGHT", feedBox, "BOTTOMRIGHT", -8, 7)
        -- A solid gold face under the art, so the button reads gold even if the art fails to draw.
        local base = sendBtn:CreateTexture(nil, "BACKGROUND", nil, -2)
        base:SetColorTexture(0.87, 0.70, 0.40, 1)
        base:SetPoint("TOPLEFT", 1, -1); base:SetPoint("BOTTOMRIGHT", -1, 1)
        sendBtn:SetFrameLevel((panel:GetFrameLevel() or 1) + 12)
        local bg = sendBtn:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture(Art.Tex("nextevent_button")); bg:SetAllPoints()
        local hv = sendBtn:CreateTexture(nil, "BORDER")
        hv:SetTexture(Art.Tex("nextevent_button_hover")); hv:SetAllPoints(); hv:Hide()
        local lbl = sendBtn:CreateFontString(nil, "OVERLAY")
        -- The face first, then the text: a font that fails to load leaves the label blank (the Send button did).
        lbl:SetFont("Fonts\\FRIZQT__.TTF", 13, "")
        lbl:SetPoint("CENTER", 0, 1)
        lbl:SetText(L["Send"])
        lbl:SetTextColor(0.14, 0.09, 0.04)
        lbl:SetDrawLayer("OVERLAY", 7)
        sendBtn:SetScript("OnEnter", function() hv:Show() end)
        sendBtn:SetScript("OnLeave", function() hv:Hide() end)
        sendBtn:SetScript("OnMouseDown", function() lbl:SetPoint("CENTER", 0, 0) end)
        sendBtn:SetScript("OnMouseUp", function() lbl:SetPoint("CENTER", 0, 1) end)

        input:ClearAllPoints()
        input:SetPoint("BOTTOMLEFT", feedBox, "BOTTOMLEFT", 52, 7)
        input:SetPoint("BOTTOMRIGHT", sendBtn, "BOTTOMLEFT", -12, 0)
        input:SetHeight(ROW_H)
        -- Something over the panel hid the gold Send; the field itself draws, so the button goes in it.
        sendBtn:SetParent(input)
        sendBtn:SetFrameLevel((input:GetFrameLevel() or 1) + 3)
        input:SetTextInsets(10, 30, 0, 0)
        input:SetBackdropColor(0, 0, 0, 0)
        input:SetBackdropBorderColor(0, 0, 0, 0)
        for _, t in pairs(input.__three or {}) do t:Hide() end
        -- The field's own focus colours would square-edge the rounded art: keep its border clear.
        input:HookScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(0, 0, 0, 0) end)
        input:HookScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(0, 0, 0, 0) end)
        Art.RefFont(input, 12)
        input:SetTextColor(0.93, 0.91, 0.86)
        if input.placeholder then
            Art.RefFont(input.placeholder, 12)
            input.placeholder:ClearAllPoints()
            input.placeholder:SetPoint("LEFT", 10, 0)
            input.placeholder:SetTextColor(0.55, 0.58, 0.64)
        end
        box:SetPoint("TOPLEFT", input, "TOPLEFT", 0, 0)
        box:SetPoint("BOTTOMRIGHT", input, "BOTTOMRIGHT", 0, 0)
        box:SetFrameLevel(math.max(0, (input:GetFrameLevel() or 1) - 1))
        counter:ClearAllPoints()
        counter:SetPoint("RIGHT", input, "RIGHT", -30, 0)
        local smile = CreateFrame("Button", nil, input)
        smile:SetSize(20, 20)
        smile:SetPoint("RIGHT", input, "RIGHT", -8, 0)
        local st = smile:CreateTexture(nil, "OVERLAY")
        st:SetTexture(Art.Tex("chat_smile")); st:SetAllPoints()
        st:SetAlpha(0.85)
        smile:SetScript("OnClick", cycleSize)
        smile:SetScript("OnEnter", function(self)
            st:SetAlpha(1)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L["Change the size of the chat text."])
                GameTooltip:Show()
            end
        end)
        smile:SetScript("OnLeave", function() st:SetAlpha(0.85); if GameTooltip then GameTooltip:Hide() end end)
        targetFS:ClearAllPoints()
        targetFS:SetPoint("BOTTOMLEFT", feedBox, "BOTTOMLEFT", 10, 13)
        targetFS:SetWidth(40)
    end)
        if not okR then GuildOS:Print("OutlawOS chat message row: " .. tostring(errR)) end
    end

    local empty = UI:CreateText(content, L["No guild chat yet."], 12, soft.r, soft.g, soft.b)
    empty:SetPoint("TOPLEFT", 0, -4)

    -- The "Latest" button: shown while the reader is up the feed, and it goes back to the bottom (#14).
    local jump = UI:CreateButton(panel, L["Latest"], 70, 20)
    jump:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -18, 8)
    jump:SetFrameLevel((holder:GetFrameLevel() or 1) + 10)
    jump:Hide()
    local function updateJump()
        local atBottom = scroll:GetVerticalScroll() >= scroll:GetVerticalScrollRange() - 4
        jump:SetShown(not atBottom and not GC:Locked() and (content:GetHeight() or 0) > holder:GetHeight())
    end
    jump:SetScript("OnClick", function()
        scroll:SetVerticalScroll(scroll:GetVerticalScrollRange())
        updateJump()
    end)
    scroll:HookScript("OnVerticalScroll", updateJump)

    -- Another channel: the server stops being told about the old one, and is told about this one.
    local function open(stream)
        -- In a chat lockdown the feed cannot be redrawn: a channel changed then would send Enter
        -- somewhere other than what is on screen, an officer's line to the whole guild.
        if GC:Locked() or idOf(stream) == idOf(current) then return end
        GC:Watch(false, current)
        current = idOf(stream) and stream or nil
        GC:Watch(true, current)
        dividerAt = seen[keyFor(current)] or 0
        pinBottom = true
        refresh()
    end

    -- A channel's unread lines: those newer than the last time its lines were read here (#15).
    -- A channel first seen starts with none unread.
    local function unreadOf(stream)
        local k = keyFor(stream)
        if seen[k] == nil then
            seen[k] = GetServerTime()
            return 0
        end
        local entries = GC:Entries(stream)
        if not entries then return 0 end
        local n = 0
        for i = #entries, 1, -1 do
            if (tonumber(entries[i].t) or 0) <= seen[k] then break end
            n = n + 1
        end
        return n
    end

    -- "+" (officers, OutlawOS): a new channel in the guild's community; every channel the player may see
    -- is already a tab, so a new one is the only one to add.
    local plusBtn
    if pg then
        plusBtn = CreateFrame("Button", nil, panel)
        plusBtn:SetSize(42, 38)
        local t = plusBtn:CreateTexture(nil, "ARTWORK"); t:SetTexture(Art.Tex("ld_btn_dark")); t:SetAllPoints()
        local fs = plusBtn:CreateFontString(nil, "OVERLAY"); Art.RefFont(fs, 22); fs:SetPoint("CENTER", 0, 1); fs:SetText("+")
        fs:SetTextColor(0.98, 0.86, 0.58)
        local hl = plusBtn:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetAllPoints()
        tipOn(plusBtn, L["Make a new guild channel. It shows up as a tab for everyone who can see it."])
        plusBtn:SetScript("OnClick", function()
            local P = GuildOS.Market and GuildOS.Market.Plus
            local function make(name)
                name = strtrim(name or "")
                if name == "" then return end
                local clubId = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
                local ok = clubId and C_Club.CreateStream and pcall(C_Club.CreateStream, clubId, name, "", false)
                if ok then
                    GuildOS:Print(string.format(L["Made the channel %s."], name))
                    GuildOS.Compat.After(1, function() if panel:IsVisible() then refresh() end end)
                else
                    GuildOS:Print(L["The game would not let the addon make it. Make it in Guild & Communities (J): right-click the guild > Add Channel."])
                end
            end
            if P and P.Prompt then
                P.Prompt(L["New guild channel"], L["Its name, like Raider Chat. Officers and the Guild Master can make one."], "", make, 30)
            else make("") end
        end)
        plusBtn:Hide()
    end

    local function layoutTabs()
        local streams = GC:Streams()
        local list = (streams and (#streams > 1 or (ref and #streams >= 1))) and streams or nil
        -- The channel open is gone (removed, or no longer listed to this player): back to /g.
        if current then
            local still
            for _, s in ipairs(list or {}) do
                if s.id == current.id then still = s end
            end
            if not still then
                -- Hidden, the feed already stopped watching it.
                local watched = panel:IsVisible()
                if watched then GC:Watch(false, current) end
                current = nil
                if watched then GC:Watch(true, nil) end
            end
        end
        bar:SetShown(list ~= nil)
        anchorHolder(list ~= nil)
        if not list then return end
        local shown = {}
        for i, s in ipairs(list) do
            local t = tabs[i]
            if not t then
                t = UI:CreateTab(bar, "", TAB_MIN_W, true)
                if ref then Art.ChatTab(t, ({ "icon_chat", "icon_home", "icon_raid" })[i]) end
                t:SetScript("OnClick", function(self) open(self.stream) end)
                tabs[i] = t
            end
            t.stream = s
            local unread = (keyFor(s) == keyFor(current)) and 0 or unreadOf(s)
            local count = unread > 0 and string.format(" (%s)", unread > 99 and "99+" or tostring(unread)) or ""
            t.label:SetText(streamLabel(s) .. count)
            t.label:SetWordWrap(false)
            local labelW = t.label.GetUnboundedStringWidth and t.label:GetUnboundedStringWidth() or t.label:GetStringWidth()
            local minW = ref and 86 or (artChat and 84 or TAB_MIN_W)
            local padW = ref and 36 or (artChat and 34 or TAB_PAD)
            if pg and not t.pgFont then Art.RefFont(t.label, 17); t.pgFont = true end
            if pg then labelW = t.label.GetUnboundedStringWidth and t.label:GetUnboundedStringWidth() or t.label:GetStringWidth() end
            t:SetWidth(math.max(minW, math.ceil(labelW) + padW))
            t:SetHeight(chatTabH)
            t:SetActive(idOf(s) == idOf(current))
            t:Show()
            shown[#shown + 1] = t
        end
        for i = #list + 1, #tabs do tabs[i]:Hide() end
        bar:SetWidth(math.max(TAB_MIN_W, (panel:GetWidth() or 0) - (full and 250 or 0)))
        UI:FlowBar(bar, shown, { gap = ref and 3 or 4, rowGap = 4, rowH = chatTabH })
        if plusBtn then
            local last = shown[#shown]
            plusBtn:ClearAllPoints()
            if last then plusBtn:SetPoint("LEFT", last, "RIGHT", 8, 0) end
            plusBtn:SetShown(last ~= nil and GuildOS:IsOfficer())
        end
    end

    -- Where the box says the message goes (#11), or that chat is locked (#12).
    local function paintTarget()
        if GC:Locked() then
            targetFS:SetText(L["Locked"])
            targetFS:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
            return
        end
        -- The reference carries no "To ..." line: the open tab already says it. Locked still shows.
        targetFS:SetText(ref and "" or string.format(L["To %s"], streamLabel(current or { kind = "guild" })))
        targetFS:SetTextColor(soft.r, soft.g, soft.b)
    end

    -- A send refused in a lockdown: the text stays in the box, and the line says so for a moment (#12).
    local function flashLocked()
        targetFS:SetText(L["Locked"])
        targetFS:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
        GuildOS.Compat.After(3, paintTarget)
    end

    -- Pooled: refresh runs on every line of chat, and WoW never frees a frame.
    local blocks, dividers = {}, {}
    local function getDivider(i)
        if dividers[i] then return dividers[i] end
        local fs = UI:CreateText(content, "", 10, dim.r, dim.g, dim.b)
        local rule = content:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(C.line.r, C.line.g, C.line.b, 1)
        rule:SetHeight(1)
        dividers[i] = { fs = fs, rule = rule }
        return dividers[i]
    end

    local function getBlock(i)
        if blocks[i] then return blocks[i] end
        local b = {}
        local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
        card:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = GuildOS.UI:Edge(card) })
        -- A link in the line opens as it does in the chat frame.
        card:EnableMouse(true)
        card:SetHyperlinksEnabled(true)
        card:SetScript("OnHyperlinkClick", function(_, link, text, button) SetItemRef(link, text, button) end)
        -- Right-click a card to copy its lines (#13).
        card:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" and b.copy then showCopy(b.copy) end
        end)
        local icon = card:CreateTexture(nil, "ARTWORK")
        icon:SetSize(ref and 26 or (pg and 40 or (artChat and 22 or 20)), ref and 26 or (pg and 40 or (artChat and 22 or 20)))
        icon:SetPoint("TOPLEFT", ref and 4 or (pg and 14 or 8), ref and -2 or (pg and -12 or -6))
        if pg then
            local fr = card:CreateTexture(nil, "BORDER"); fr:SetColorTexture(0.75, 0.58, 0.32, 0.8)
            fr:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2); fr:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
            b.frameTex = fr
        end
        icon:SetTexture(CLASS_TEX)
        if ref then
            -- A brass ring whose corners are the feed's navy: the class icon reads as a round portrait.
            local ring = card:CreateTexture(nil, "OVERLAY")
            ring:SetTexture(Art.Tex("chat_avatar_ring"))
            ring:SetAllPoints(icon)
            b.ring = ring
        end
        local iconHit = CreateFrame("Frame", nil, card)
        iconHit:SetSize(ref and 26 or (pg and 40 or 20), ref and 26 or (pg and 40 or 20))
        iconHit:SetPoint("TOPLEFT", ref and 4 or (pg and 14 or 8), ref and -2 or (pg and -12 or -6))
        iconHit:EnableMouse(true)
        iconHit:SetScript("OnEnter", function(self) memberTip(self, b.name) end)
        iconHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        local nameFS = UI:CreateText(card, "", 11, C.text.r, C.text.g, C.text.b)
        nameFS:SetPoint("TOPLEFT", ref and 40 or (pg and 68 or 36), ref and -2 or (pg and -10 or -7))
        if ref then Art.RefFont(nameFS, 12) elseif pg then Art.RefFont(nameFS, 18) end
        -- A click on the name (#13, #18): left whispers, right shows only that player's lines, Ctrl invites.
        local nameHit = CreateFrame("Button", nil, card)
        nameHit:SetPoint("TOPLEFT", ref and 40 or (pg and 68 or 36), ref and -1 or (pg and -9 or -6))
        nameHit:SetHeight(pg and 20 or 14)
        nameHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        nameHit:SetScript("OnClick", function(_, button)
            if not b.name then return end
            if button == "RightButton" then
                if full and searchBox then
                    search = b.name:lower()
                    searchBox:SetText(b.name)
                    refresh()
                end
            elseif IsControlKeyDown() then
                local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
                if invite then invite(b.name) end
            elseif ChatFrame_SendTell then
                ChatFrame_SendTell(b.name)
            end
        end)
        local bodyFS = UI:CreateText(card, "", 11, C.text.r, C.text.g, C.text.b)
        bodyFS:SetPoint("TOPLEFT", ref and 40 or (pg and 68 or 36), ref and -16 or (pg and -34 or -22))
        bodyFS:SetJustifyH("LEFT")
        bodyFS:SetWordWrap(true)
        b.card, b.icon, b.nameFS, b.nameHit, b.bodyFS = card, icon, nameFS, nameHit, bodyFS
        blocks[i] = b
        return b
    end

    refresh = function()
        paintTarget()
        paintMute()
        -- In a chat lockdown the server's lines and channels arrive secret: keep what is drawn,
        -- and look again every 2 seconds while on screen, since no event says the lockdown lifted.
        if GC:Locked() then
            if not waiting then
                waiting = true
                GuildOS.Compat.After(2, function()
                    waiting = false
                    if panel:IsVisible() then refresh() end
                end)
            end
            updateJump()
            return
        end
        local follow = pinBottom or scrolling or scroll:GetVerticalScroll() >= scroll:GetVerticalScrollRange() - 4
        pinBottom = false
        layoutTabs()
        -- Born 0 wide (CreateScrollFrame sizes it before layout), so re-set on every draw.
        content:SetWidth(math.max(holder:GetWidth() - 12, 1))
        if panel:IsVisible() then seen[keyFor(current)] = GetServerTime() end

        local raw = GC:Entries(current) or {}
        local classOf = {}
        for _, e in ipairs(raw) do classOf[e.n] = e.c or classOf[e.n] end
        local log = raw
        if search ~= "" then
            log = {}
            for _, e in ipairs(raw) do
                if (e.n or ""):lower():find(search, 1, true) or (e.m or ""):lower():find(search, 1, true) then
                    log[#log + 1] = e
                end
            end
        end
        local groups = GuildOS.AllianceChat.GroupLog(log, CHAT_GROUP_WINDOW)

        -- The list in draw order: a day's line where the day changes (#4), and the new-lines line
        -- before the first line newer than the last read (#16).
        local items, prevDay, olderSeen, newDone = {}, nil, false, false
        for _, g in ipairs(groups) do
            local t = tonumber(g.t) or 0
            local day = t > 0 and date("%Y%m%d", t) or nil
            if day and prevDay and day ~= prevDay then
                items[#items + 1] = { text = GuildOS:LocalDate("%a %d %b", t) }
            end
            if day then prevDay = day end
            if dividerAt > 0 and not newDone then
                if t <= dividerAt then
                    olderSeen = true
                elseif olderSeen then
                    items[#items + 1] = { text = L["New since you last looked"], gold = true }
                    newDone = true
                end
            end
            items[#items + 1] = { group = g }
        end

        local today = date("%Y%m%d", GetServerTime())
        local width = math.max(content:GetWidth() - 12, 200)
        local myFirst = (GuildOS.Compat.PlayerName() or ""):match("^([^%-]+)") or ""
        local sizeFont = CHAT_SIZES[sizeKey]
        local y, bi, di = 0, 0, 0
        for _, it in ipairs(items) do
            if it.text then
                di = di + 1
                local d = getDivider(di)
                local col = it.gold and C.gold or dim
                d.fs:SetText(it.text)
                d.fs:SetTextColor(col.r, col.g, col.b)
                d.fs:SetPoint("TOPLEFT", 8, -(y + 1))
                d.rule:SetPoint("TOPLEFT", 0, -(y + 16))
                d.rule:SetPoint("TOPRIGHT", 0, -(y + 16))
                d.fs:Show()
                d.rule:Show()
                y = y + 20
            else
                bi = bi + 1
                local g = it.group
                local b = getBlock(bi)
                if b.size ~= sizeKey then
                    if ref then Art.RefFont(b.bodyFS, sizeFont + 1)
                    elseif pg then Art.RefFont(b.bodyFS, sizeFont + 5); b.bodyFS:SetSpacing(2)
                    else GuildOS:ApplyFont(b.bodyFS, sizeFont) end
                    if ref then b.bodyFS:SetTextColor(0.93, 0.92, 0.88) end
                    b.size = sizeKey
                end
                b.name = g.name
                b.copy = table.concat(g.lines, "\n")
                local class = classOf[g.name]
                local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
                if coords then
                    b.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
                    b.icon:Show()
                else
                    b.icon:Hide()
                end
                if b.ring then b.ring:SetShown(coords ~= nil) end
                -- A line from an allied guild (issue #344) says which one, in its colour.
                local who = g.name or "?"
                if g.guild and GuildOS.Alliance then
                    who = "|cff" .. GuildOS.Alliance.GuildColorHex(g.guild) .. "[" .. g.guild .. "]|r " .. who
                end
                -- The time sits on the name line (#1): the clock today, the day and clock before it.
                -- A line from another day says which day, since the log outlives the session.
                local t = tonumber(g.t)
                local stamp = t and GuildOS:LocalDate(date("%Y%m%d", t) == today and "%H:%M" or "%a %H:%M", t) or ""
                -- The speaker's guild rank beside the name (OutlawOS), from the roster.
                local rankTag = ""
                if not g.guild and g.name then
                    local rk = chatRankOf(g.name)
                    if rk and rk ~= "" then rankTag = "  |cffb9ab8e" .. rk .. "|r" end
                end
                if pg then
                    local cr, cg, cb = GuildOS:GetClassColor(class)
                    who = string.format("|cff%02x%02x%02x%s|r", (cr or 1) * 255, (cg or 1) * 255, (cb or 1) * 255, who)
                end
                b.nameFS:SetText(who .. rankTag .. (stamp ~= "" and ("  " .. (pg and "|cffd9a84f" or rgbHex(dim)) .. stamp .. "|r") or ""))
                if pg then b.nameFS:SetTextColor(0.93, 0.90, 0.83)
                elseif GuildOS.Art and GuildOS.Art.Active() then b.nameFS:SetTextColor(0.90, 0.87, 0.80)   -- the reference's ivory names
                else b.nameFS:SetTextColor(GuildOS:GetClassColor(class)) end
                b.nameHit:SetWidth(math.max(24, math.min(b.nameFS:GetStringWidth() or 24, width - 60)))
                local lines = {}
                for k, ln in ipairs(g.lines) do lines[k] = markName(ln, myFirst) end
                local bodyW = pg and (width - 90) or math.min(width - (ref and 48 or 44), CHAT_MAX_W)
                b.bodyFS:SetWidth(bodyW)
                b.bodyFS:SetText(table.concat(lines, "\n"))
                local h = ref and math.max(30, (b.bodyFS:GetStringHeight() or 12) + 19)
                    or (pg and math.max(64, (b.bodyFS:GetStringHeight() or 16) + 46))
                    or math.max(34, (b.bodyFS:GetStringHeight() or 12) + 28)
                -- My own lines carry a gold wash (#6).
                local mine = g.name ~= nil and g.name == myFirst
                if ref then
                    -- Borderless rows: no wash, no frame.
                    b.card:SetBackdropColor(0, 0, 0, 0)
                elseif mine then
                    if artChat then b.card:SetBackdropColor(0.12, 0.085, 0.035, 0.30)
                    else b.card:SetBackdropColor(C.gold.r, C.gold.g, C.gold.b, 0.10) end
                else
                    if artChat then b.card:SetBackdropColor(0.025, 0.050, 0.082, 0.88)
                    else b.card:SetBackdropColor(C.bg2.r, C.bg2.g, C.bg2.b, 0.55) end
                end
                if ref then b.card:SetBackdropBorderColor(0, 0, 0, 0)
                elseif artChat then b.card:SetBackdropBorderColor(0.62, 0.46, 0.25, 0.34)
                else b.card:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.35) end
                b.card:SetPoint("TOPLEFT", 0, -y)
                b.card:SetSize(width, h)
                b.card:Show()
                y = y + h + (ref and 2 or (pg and 6 or 3))
            end
        end
        for i = bi + 1, #blocks do blocks[i].card:Hide() end
        for i = di + 1, #dividers do dividers[i].fs:Hide(); dividers[i].rule:Hide() end
        empty:SetText(search ~= "" and L["Nothing matches your search."] or L["No guild chat yet."])
        empty:SetShown(#items == 0)
        if #items == 0 then y = 20 end
        content:SetHeight(math.max(y, 1))
        -- A frame later: the scroll range follows the new height only after it lands.
        if follow then
            local target = math.max(0, y - holder:GetHeight())
            scrolling = true
            GuildOS.Compat.After(0, function()
                scrolling = false
                if panel:IsVisible() then scroll:SetVerticalScroll(target) end
                updateJump()
            end)
        else
            GuildOS.Compat.After(0, updateJump)
        end
    end

    -- Enter and the click are the player's own key press, which chat needs on Forever.
    local function doSend()
        local text = input:GetText() or ""
        local ok, why = GC:Send(text, current)
        if ok then
            local clean = strtrim(text)
            if clean ~= "" then
                sent[#sent + 1] = clean
                if #sent > SENT_MAX then table.remove(sent, 1) end
            end
            histAt = 0
            input:SetText("")
            input:SetFocus()   -- the box keeps focus, so the next line can be typed straight away (#9)
        elseif why == "locked" then
            flashLocked()
        end
    end
    sendBtn:SetScript("OnClick", doSend)
    input:SetScript("OnEnterPressed", doSend)
    -- The Up and Down arrows walk back through what was sent (#10).
    input:HookScript("OnKeyDown", function(self, key)
        if #sent == 0 then return end
        if key == "UP" then
            histAt = math.min(histAt + 1, #sent)
        elseif key == "DOWN" then
            histAt = math.max(histAt - 1, 0)
        else
            return
        end
        local text = histAt > 0 and sent[#sent - histAt + 1] or ""
        self:SetText(text)
        self:SetCursorPosition(#text)
    end)

    GC:OnRefresh(function()
        if panel:IsVisible() then refresh() end
    end)
    -- The server is told a channel is being read only while the feed is on screen. Its new-lines line
    -- is where the channel was left, so it is taken before the page marks it read again.
    panel:HookScript("OnShow", function()
        pinBottom = true
        dividerAt = seen[keyFor(current)] or 0
        GC:Watch(true, current)
    end)
    panel:HookScript("OnHide", function() GC:Watch(false, current) end)
    -- The cards are as wide as the view: a resized window lays them out again, once a frame.
    UI:MakeResponsive(holder, function()
        if panel:IsVisible() then refresh() end
    end)
    paintTarget()
    paintMute()
    return refresh
end

----------------------------------------------------------------------
-- EKO patch: ABOUT THE OUTLAWS sub-panel (static guild info, this client only)
----------------------------------------------------------------------
local EKO_GOLD = GuildOS.GoldEsc()
local ABOUT_SECTIONS = {
    { title = "Who We Are", lines = {
        "Eastern Kingdoms Outlaws is a casual, 21+ Alliance guild on WoW: Forever. We're here for leveling, questing, dungeons, raids and just hanging out. Casual at heart, but hardcore players are welcome too.",
        "We're based in EST but every time zone is welcome. Peak hours are about 1 PM to 11 PM EST. Alts and friends are always welcome.",
    } },
    { title = "Our Story", lines = {
        "EKO rose from the ashes of The Final Crusaders, a guild that goes back to 2017, with players from as far back as 2013.",
        "The Outlaws were founded in a hidden tavern called the Gilded Feather by Outlaws who chose freedom over serving crowns. We stand against corrupt nobles, look out for each other, and help folk along the road. Joining the guild means signing the Ledger.",
        "Our symbol is the Wind & Blade, a feather crossed with a dagger. Our motto: " .. EKO_GOLD .. "Free by choice, bound by bond.|r",
    } },
    { title = "Weekly Events", lines = {
        EKO_GOLD .. "Bounty Board|r: Every Monday, 6 dungeons go up (Low, Mid and High). Clear one with 3+ Outlaws and post your group screenshot in #bb-submissions to earn Bounty Points and raffle entries. Run them as often as you want. A full party of 5 Outlaws earns double points.",
        EKO_GOLD .. "Sunday Raffle|r: 1st 5g, 2nd 3g, 3rd 1g. Then 4th and 5th get 70s at 20+ Outlaws entered, 6th and 7th get 50s at 30+, and 8th to 10th get 30s at 40+. Most Bounty Points each month wins Bounty Hunter of the Month.",
        EKO_GOLD .. "Location of the Week|r: New Easy, Medium and Hard spots every Friday. The first 3 to find each spot and post a screenshot with their character in #lotw-submissions win gold. 1 entry per week.",
        EKO_GOLD .. "Raids|r: Our first raids launch December 9, plus a Raid of the Month bounty on the 1st of every month.",
    } },
    { title = "Ranks & Promotions", lines = {
        "Guild Master > GM Alt > Co-Guild Master > Officer > Raid Marshal > Herald > Veteran Outlaw > Outlaw > Alter Ego > Recruit",
        "New members start as Recruits. After 7 days in the guild you can be promoted to Outlaw, based on activity: joining events, groups and dungeons.",
        "Alts go in as Alter Egos, up to 4 per member.",
        "Members who are inactive for 30 days without letting us know will be removed (starting January 1). Going away for a while? Just tell an officer.",
    } },
    { title = "The Outlaw Code", lines = {
        "Respect everyone. No harassment. Keep chat PG-13. No drama or politics. No ninja looting.",
        "We use 3 strikes: a verbal warning, then a written warning, then removal. Slurs and harassment get you removed on the spot.",
    } },
    { title = "Join Us on Discord", lines = {
        EKO_GOLD .. "discord.gg/AdD9kFnQWu|r",
        "Once you're in the guild, use /register in Discord to link your character. Check #server-guide for a map of every channel, and come hang out in the Goldshire voice channel.",
    } },
}

-- The Outlaw style's About page (canonical reference): a parchment page with the title plank, the sections
-- in a dark-ink serif parted by feather rules, the castle engraving at the right, the guild's weekly events
-- as four navy tiles under it, and a closing banner. The text is still the stored, editable sections.
local ABOUT_TILES = {
    { "Bounty Board", "Six dungeons every Monday. Clear one with 3+ Outlaws for points and raffle entries.", "ev_medal_bounty", { "guild", "wanted" } },
    { "Location of the Week", "New spots every Friday. Find them first and win gold.", "ev_medal_pin", { "guild", "wanted" } },
    { "Raids", "Raids from December 9, plus a Raid of the Month on the 1st.", "medal_raids", { "raids" }, "raidglyph_swords" },
    { "Movie Night", "A movie on Discord on weekends. Vote on what's next.", "ev_medal_reel", { "guild", "movies" } },
}
local function layoutAboutArt(child, sections, width)
    local Art = GuildOS.Art
    local INK, HEAD = { 0.16, 0.11, 0.07 }, { 0.13, 0.09, 0.05 }
    local W = math.max(640, (width or 0) - 8)
    local PAD, TOP = 40, 22
    local picW = math.floor(W * 0.38)
    local picH = math.floor(picW * 390 / 516)
    local textW = W - picW - PAD * 3
    local function fs(size, kind, col)
        local f = child:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(f, size, "", kind)
        f:SetTextColor(col[1], col[2], col[3])
        f:SetJustifyH("LEFT")
        return f
    end
    local function tex(name, layer, sub)
        local t = child:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
        t:SetTexture(Art.Tex(name))
        return t
    end
    -- the sections, laid out first so the page can be sized to them. They flow into two columns: the text
    -- column at the left, and the space under the engraving; each goes where the column so far is shorter.
    local colX = { PAD, W - PAD - picW + 8 }
    local colW = { textW, picW - 8 }
    local colY = { TOP + 62, TOP + 40 + picH + 30 }
    local used = { 0, 0 }
    local function rule(c, y)
        local x, cw = colX[c], colW[c]
        local mid = x + math.floor(cw / 2)
        local l = child:CreateTexture(nil, "ARTWORK"); l:SetTexture("Interface\\Buttons\\WHITE8X8")
        l:SetVertexColor(0.42, 0.29, 0.15, 0.9); l:SetHeight(2)
        l:SetPoint("TOPLEFT", child, "TOPLEFT", x, -(y + 12)); l:SetPoint("TOPRIGHT", child, "TOPLEFT", mid - 18, -(y + 12))
        local r = child:CreateTexture(nil, "ARTWORK"); r:SetTexture("Interface\\Buttons\\WHITE8X8")
        r:SetVertexColor(0.42, 0.29, 0.15, 0.9); r:SetHeight(2)
        r:SetPoint("TOPLEFT", child, "TOPLEFT", mid + 18, -(y + 12)); r:SetPoint("TOPRIGHT", child, "TOPLEFT", x + cw, -(y + 12))
        local q = tex("icon_feather"); q:SetSize(26, 26); q:SetVertexColor(0.62, 0.42, 0.20)
        q:SetPoint("CENTER", child, "TOPLEFT", mid, -(y + 12))
    end
    for _, sec in ipairs(sections) do
        local c = (colY[2] < colY[1]) and 2 or 1
        local x, cw, y = colX[c], colW[c], colY[c]
        if used[c] > 0 then rule(c, y); y = y + 30 end
        used[c] = used[c] + 1
        if sec.title and sec.title ~= "" then
            local h = fs(26, "serifBold", HEAD)
            h:SetText(sec.title)
            h:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
            y = y + 34
        end
        for _, line in ipairs(sec.lines or {}) do
            -- gold highlights read as a deep red-brown ink on the parchment
            local t = fs(16, "serif", INK)
            t:SetWidth(cw); t:SetWordWrap(true)
            t:SetText((line:gsub("|c%x%x%x%x%x%x%x%x", "|cff6e2c0c")))
            t:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
            y = y + (t:GetStringHeight() or 16) + 8
        end
        colY[c] = y
    end
    local y = math.max(colY[1], colY[2])
    local pageBottom = math.max(y + 22, TOP + 44 + picH + 44)
    -- the page: the reference's parchment and frame
    local page = tex("about_page", "BACKGROUND", 1)
    page:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -TOP)
    page:SetPoint("BOTTOMRIGHT", child, "TOPLEFT", W, -pageBottom)
    -- the engraving
    local pic = tex("about_castle", "ARTWORK", 1)
    pic:SetSize(picW, picH)
    pic:SetPoint("TOPRIGHT", child, "TOPLEFT", W - PAD + 8, -(TOP + 40))
    -- the title plank over the page's top edge
    local title = fs(26, "capsBold", { 0.93, 0.78, 0.50 })
    title:SetText("ABOUT THE OUTLAWS")
    title:SetShadowOffset(1, -1); title:SetShadowColor(0, 0, 0, 0.9)
    local tw = math.ceil(title:GetStringWidth() or 300)
    local plank = tex("about_plank", "ARTWORK", 2)
    plank:SetSize(tw + 80, 50)
    plank:SetPoint("TOPLEFT", child, "TOPLEFT", 18, 0)
    title:SetPoint("CENTER", plank, "CENTER", 0, -1)
    title:SetDrawLayer("OVERLAY", 7)
    -- the four tiles: the guild's weekly events
    local ty, gap, tileH = pageBottom + 10, 12, 116
    local tileW = math.floor((W - 3 * gap) / 4)
    for i, t in ipairs(ABOUT_TILES) do
        local b = CreateFrame("Button", nil, child)
        b:SetSize(tileW, tileH)
        b:SetPoint("TOPLEFT", child, "TOPLEFT", (i - 1) * (tileW + gap), -ty)
        local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex("about_tile")); bg:SetAllPoints()
        local m = b:CreateTexture(nil, "ARTWORK"); m:SetTexture(Art.Tex(t[3])); m:SetSize(64, 64)
        m:SetPoint("LEFT", b, "LEFT", 24, 0)
        if t[5] then
            local g = b:CreateTexture(nil, "OVERLAY"); g:SetTexture(Art.Tex(t[5])); g:SetSize(40, 40)
            g:SetPoint("CENTER", m, "CENTER")
        end
        local h = b:CreateFontString(nil, "OVERLAY"); Art.SetSerif(h, 20, "", "serifBold")
        h:SetTextColor(0.93, 0.78, 0.50); h:SetText(t[1]); h:SetJustifyH("LEFT")
        h:SetPoint("TOPLEFT", b, "TOPLEFT", 102, -24)
        local d = b:CreateFontString(nil, "OVERLAY"); Art.SetSerif(d, 14, "", "serif")
        d:SetTextColor(0.90, 0.87, 0.80); d:SetText(t[2]); d:SetJustifyH("LEFT"); d:SetJustifyV("TOP")
        d:SetWordWrap(true); d:SetWidth(tileW - 124)
        d:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
        b:SetScript("OnEnter", function() h:SetTextColor(1, 0.90, 0.66) end)
        b:SetScript("OnLeave", function() h:SetTextColor(0.93, 0.78, 0.50) end)
        b:SetScript("OnClick", function() UI:OpenWindow(t[4][1], t[4][2]) end)
    end
    -- the closing banner is the window's footer while this page is open (Art.FooterBanner)
    return ty + tileH + 12
end

local function BuildAboutSub(panel)
    if GuildOS.Art and GuildOS.Art.FooterBannerFor then GuildOS.Art.FooterBannerFor(panel) end
    local _, child = makeScroll(panel, "GuildOSHubAboutScroll")
    local EKO = GuildOS.EKO
    -- Edit: the Guild Master and Co-Guild Masters only (UI/EKO.lua).
    local editBtn = UI:CreateButton(panel, "Edit", 60, 20)
    editBtn:SetPoint("TOPRIGHT", -10, 0)
    editBtn:SetFrameLevel((child:GetFrameLevel() or 1) + 5)
    editBtn:SetScript("OnClick", function()
        if EKO then EKO:OpenAboutEditor(EKO:AboutToText(ABOUT_SECTIONS)) end
    end)
    local refresh, lastWidth
    refresh = function()
        clear(child)
        editBtn:SetShown(EKO and EKO.CanEditAbout and EKO:CanEditAbout() or false)
        local sections = ABOUT_SECTIONS
        local stored = EKO and EKO.AboutStored and EKO:AboutStored()
        if stored and type(stored.text) == "string" then
            local parsed = EKO:ParseAbout(stored.text)
            if #parsed > 0 then sections = parsed end
        end
        local width = child:GetWidth() or 0
        lastWidth = width
        if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then
            child:SetHeight(math.max(1, layoutAboutArt(child, sections, width)))
            return
        end
        local y = 0
        for i, sec in ipairs(sections) do
            if i > 1 then y = y + SECTION_SPACE end
            local head = UI:CreateSectionTitle(child, sec.title, i == 1)
            head:SetPoint("TOPLEFT", 0, -y)
            head:SetPoint("TOPRIGHT", 0, -y)
            y = y + math.max(18, (head:GetStringHeight() or 14) + GAP)
            for _, line in ipairs(sec.lines) do
                local fs = UI:CreateText(child, line, 12, C.text.r, C.text.g, C.text.b)
                fs:SetPoint("TOPLEFT", 0, -y)
                -- Set the width before reading the height: a wrapped line is measured at this width,
                -- so a narrow window gets the extra rows it needs instead of overlapping the next line.
                if width > 8 then fs:SetWidth(width - 8) end
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(true)
                y = y + math.max(16, (fs:GetStringHeight() or 14) + 6)
            end
        end
        child:SetHeight(math.max(1, y))
    end
    -- Re-lay the page when the window's width changes. The width check stops the page's own height
    -- changes, made by refresh, from calling it again.
    child:HookScript("OnSizeChanged", function()
        C_Timer.After(0, function()
            if panel:IsVisible() and (child:GetWidth() or 0) ~= lastWidth then refresh() end
        end)
    end)
    if EKO then EKO.aboutRefresh = function() if panel:IsVisible() then refresh() end end end
    return refresh
end

----------------------------------------------------------------------
-- Guild Hub assembly (sub-tab bar mirrors the Audit panel)
----------------------------------------------------------------------
-- `feature`: offered only while that feature may open here (UI:IsFeatureAllowed: present on this
-- client, switched on, started), and built the first time it opens. The Journal and Achievements
-- tabs became the last two (issue #367); both are WoW: Forever's. Achievements leads the bar and is
-- where Guild opens wherever it is offered (#373); elsewhere Guild opens on Calendar.
local HUB_SUBTABS = {
    { key = "about",    label = "About Us" },           -- EKO patch
    { key = "wanted",   label = "Wanted" },             -- EKO patch (UI/EKO.lua)
    { key = "raffle",   label = "Raffle" },             -- EKO patch
    { key = "tavern",   label = "Tavern" },             -- EKO patch
    { key = "movies",   label = "Movies" },             -- OutlawOS Movie Night (UI/MovieNight.lua)
    { key = "leadership", label = "Leadership" },       -- EKO patch (UI/EKO.lua)
    { key = "achievements", label = L["Achievements"], feature = "achievements" },
    { key = "bulletin", label = L["Bulletin"] },
    { key = "polls",    label = L["Polls"] },
    { key = "chat",     label = L["Chat"] },
    { key = "journal",      label = L["Journal"],      feature = "journal" },
    { key = "activity", label = L["Activity"] },
}

-- The small brass icon on each Guild sub-tab (the outlaw look only), as the icons on the main tabs.
local HUB_ICON = {
    about = "icon_feather", wanted = "icon_bounty", raffle = "icon_raffle", tavern = "icon_home", leadership = "icon_circle", mentorship = "icon_members", movies = "icon_online",
    achievements = "icon_trophy", calendar = "icon_calendar", activity = "icon_activity", bulletin = "icon_ledger",
    polls = "icon_circle", chat = "icon_chat", journal = "icon_ledger",
}

-- `failed`: this hub's lazy sub-tabs whose builder errored (issue #367), refused for the session.
local function hubOffers(key, failed)
    if failed and failed[key] then return false end
    for _, t in ipairs(HUB_SUBTABS) do
        if t.key == key then return not t.feature or UI:IsFeatureAllowed(UI:GetFeature(t.feature)) end
    end
    return false
end

-- Where Guild opens: Achievements where this client has it and it started, else Calendar (#373).
local function hubDefault(failed)
    if hubOffers("about", failed) then return "about" end  -- EKO patch: Guild opens on About the Outlaws
    return hubOffers("achievements", failed) and "achievements" or "activity"
end

function GuildOS:CreateGuildHub(parent, _mainFrame)
    parent.subPanels = {}
    parent.activeSub = hubDefault()

    -- Anchored on the left only: UI:FlowBar reads GetWidth to wrap, and a frame pinned on both
    -- sides reports a stale width in the frame its container was resized (as ManagementPanel).
    -- EKO patch: the guild bank goal bar across the top of the Guild tab (UI/EKO.lua)
    local ekoTop = -8
    if GuildOS.EKO then
        local goal = GuildOS.EKO:BuildBankGoal(parent)
        goal:SetPoint("TOPLEFT", 10, -8)
        goal:SetPoint("TOPRIGHT", -10, -8)
        parent.ekoGoal = goal
        ekoTop = -44
    end
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", 10, ekoTop)
    bar:SetSize(400, TAB_H)
    UI:StyleSubTabBar(bar)

    local builders = {
        about = BuildAboutSub,  -- EKO patch
        wanted = function(p) return GuildOS.EKO:BuildWantedSub(p) end,   -- EKO patch
        raffle = function(p) return GuildOS.EKO:BuildRaffleSub(p) end,   -- EKO patch
        tavern = function(p) return GuildOS.EKO:BuildTavernSub(p) end,   -- EKO patch
        leadership = function(p) return GuildOS.EKO:BuildLeadershipSub(p) end,   -- EKO patch
        movies = function(p) return GuildOS.EKO:BuildMoviesSub(p) end,   -- Movie Night
        activity = BuildActivitySub, bulletin = BuildBulletinSub, polls = BuildPollsSub, cta = BuildCallToArmsSub,
        chat = function(p) return GuildOS:CreateGuildChatFeed(p, GAP) end,
        journal = function(p) return GuildOS:CreateJournalPanel(p) end,
        achievements = function(p) return GuildOS:CreateAchievementsPanel(p) end,
    }
    local failed = {}
    -- The six built with the tab raise as they did, into the tab's own start-up guard. Journal and
    -- Achievements are built the first time they open: one that errors is recorded, with its stack, and
    -- refused for the session rather than left half built (issue #367).
    local function build(key)
        local info = parent.subPanels[key]
        if not info or info.built then return end
        info.built = true
        local def
        for _, t in ipairs(HUB_SUBTABS) do if t.key == key then def = t end end
        if not (def and def.feature) then
            info.refresh = builders[key](info.panel)
            return
        end
        local ok, res = xpcall(function() return builders[key](info.panel) end, function(e)
            return tostring(e) .. (debugstack and ("\n" .. debugstack(2)) or "")
        end)
        if ok then
            info.refresh = res
        else
            failed[key] = true
            GuildOS:RecordError("Guild hub " .. key .. ": " .. tostring(res))
            GuildOS:Print(string.format(L["%s could not start on this client. Type /outlawos errors for details."], def.label))
        end
    end

    local subTabBtns = {}
    -- A sub-tab not offered (switched off, or not on this client) falls back to the calendar, deep
    -- links included.
    local function selectSub(key, filter)
        if not hubOffers(key, failed) then key = hubDefault(failed) end
        build(key)
        if failed[key] then key = hubDefault(failed); build(key) end   -- its builder just errored
        parent.activeSub = key
        for k, info in pairs(parent.subPanels) do info.panel:SetShown(k == key) end
        for k, btn in pairs(subTabBtns) do btn:SetActive(k == key) end
        local info = parent.subPanels[key]
        if info and info.refresh then GuildOS:SafeCall(info.refresh) end
        -- A deep link's filter goes to the sub-panel that takes one (the calendar: a day).
        if filter ~= nil and info and info.panel.ApplyFilter then GuildOS:SafeCall(info.panel.ApplyFilter, filter) end
    end
    parent.SelectSub = selectSub   -- deep links: /outlawos calendar, /outlawos open journal, the Now tab

    -- A tab is as wide as its label: five at a fixed 120px ran off a narrow window (issue #108).
    for _, t in ipairs(HUB_SUBTABS) do
        local btn = UI:CreateTab(bar, t.label, TAB_MIN_W, true, HUB_ICON[t.key] and GuildOS.Art and GuildOS.Art.Active() and (GuildOS.Art.Tex(HUB_ICON[t.key])) or nil)
        btn.iconPad = btn.artIcon and 20 or 0
        btn:SetWidth(math.max(TAB_MIN_W, math.ceil(btn.label:GetStringWidth()) + TAB_PAD + btn.iconPad))
        btn:SetScript("OnClick", function() selectSub(t.key) end)
        subTabBtns[t.key] = btn
    end

    -- Flow the offered tabs only, so a sub-tab switched off leaves no gap in the bar (as the
    -- Alliance panel).
    local function layoutTabs()
        local shown = {}
        for _, t in ipairs(HUB_SUBTABS) do
            local btn = subTabBtns[t.key]
            local offered = hubOffers(t.key, failed)
            btn:SetShown(offered)
            if offered then shown[#shown + 1] = btn end
        end
        UI:FlowBar(bar, shown, { gap = 4, rowGap = 4, rowH = TAB_H })
    end
    layoutTabs()

    -- An unread count on a sub-tab's label ("Activity  3"), set by the sub-panel that owns it.
    parent.setBadge = function(key, n)
        local btn = subTabBtns[key]
        if not btn then return end
        local base = ""
        for _, t in ipairs(HUB_SUBTABS) do if t.key == key then base = t.label end end
        btn.label:SetText((n and n > 0) and (base .. "  " .. n) or base)
        btn:SetWidth(math.max(TAB_MIN_W, math.ceil(btn.label:GetStringWidth()) + TAB_PAD + (btn.iconPad or 0)))
        layoutTabs()
    end

    -- Hung from the bar, so a bar wrapped onto two rows pushes the content down. Flush with the bar on
    -- both sides and right under it: each sub-tab starts its content at x = 0, GAP down (#371), so
    -- every one of them starts at the same place.
    local function makeSubPanel()
        local p = CreateFrame("Frame", nil, parent)
        p:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
        p:SetPoint("BOTTOMRIGHT", -10, 10)
        p:Hide()
        return p
    end

    for _, t in ipairs(HUB_SUBTABS) do
        parent.subPanels[t.key] = { panel = makeSubPanel() }
        if not t.feature then build(t.key) end
    end

    -- The Activity badge is set before the tab is first opened.
    if GuildOS.Digest then
        local ok, n = pcall(GuildOS.Digest.UnreadCount, GuildOS.Digest)
        if ok then parent.setBadge("activity", n) end
    end

    parent:SetScript("OnShow", function()
        layoutTabs()
        selectSub(parent.activeSub or hubDefault(failed))
    end)
    UI:MakeResponsive(parent, function(_, w)
        bar:SetWidth(math.max(TAB_MIN_W, w - 20))
        layoutTabs()
    end)
end

