----------------------------------------------------------------------
-- Guild OS - Guildless start: apply to the Outlaws, or apply to their alliance
--
-- A character with no guild sees this at each login until it picks one. There is no
-- guild search here: both choices are for the Eastern Kingdoms Outlaws. "Apply to the
-- Outlaws" opens the join form, which sends a join request to the guild's officers.
-- "Apply to Alliance" opens the window below, with one row for the Outlaws: Apply sends
-- an alliance application to their ambassadors, from a guild master or Co-Guild Master of a guild
-- other than the Outlaws. Anyone else sees why they cannot apply, greyed out. An accepted application makes the
-- character a read-only observer (AllianceObserver).
-- Reminder: answers to these belong to the GM, Co-GM or another trusted official of the
-- guild. Alliance applications also need an ambassador (JR:CanDecideRow).
-- The choice window lists the Outlaws' guild master, recruiters and officers who are online
-- (OnlineLeaders), each with Whisper. Your own line shows your online status when you qualify.
-- Preview: the owner's character sees a preview button in Settings. It shows the same windows with
-- a banner, and nothing is saved or sent.
----------------------------------------------------------------------
local L = GuildOS.L
local UI = GuildOS.UI
local C = GuildOS.Colors

local GS = {}
GuildOS.GuildlessStart = GS

GS.MAX_ROWS = 8
GS.ROW_H = 34
GS.MAX_ONLINE = 5          -- names per column on the choice window; more show as "+N more"
GS.ONLINE_ROW_H = 24
GS.ONLINE_REFRESH = 15     -- seconds between repaints of the online list while the window is open

-- The guild both choices apply to, matched by name as EKO.lua matches it. No listing is
-- needed, so there is no search.
local OUTLAWS = "Eastern Kingdoms Outlaws"
local function outlawsAd() return { n = OUTLAWS } end

-- The one character that sees the preview button in Settings. Matched by name, as the addon matches
-- its own characters.
local PREVIEWER = "Vyctoria Windwhisper"

-- Each character's choice, kept account-wide so the same character is not asked twice.
local function choices()
    if type(GuildOSDB) ~= "table" then return {} end
    if type(GuildOSDB.guildlessChoice) ~= "table" then GuildOSDB.guildlessChoice = {} end
    return GuildOSDB.guildlessChoice
end

local function me() return GuildOS.Compat.PlayerName() end

function GS:Chosen() return choices()[me()] ~= nil end
function GS:Choose(kind)
    if self.previewing then return end
    choices()[me()] = kind
end

-- Only the owner's character sees the preview button.
function GS:IsPreviewer()
    local name = me() or ""
    return (name:match("^(.-)%-") or name) == PREVIEWER
end

local WHITE = "Interface\\Buttons\\WHITE8x8"

----------------------------------------------------------------------
-- The Outlaw look: the navy frame with the gold emblem and round close, serif type and the cut button faces.
-- Every window here and the join form (GuildFinder) wear it; if anything fails the classic window is built.
----------------------------------------------------------------------
local CREAM, GOLD, HEAD, TAN = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }, { 0.92, 0.84, 0.68 }
local function artOk() return GuildOS.Art and GuildOS.Art.SetSerif and GuildOS.Art.Panel and GuildOS.Art.Face and true or false end
GS.CREAM, GS.GOLD, GS.HEAD, GS.TAN = CREAM, GOLD, HEAD, TAN

-- Serif type in a colour, with a soft shadow. kind: serif, serifBold, italic.
local function serif(fs, size, col, kind)
    if not fs then return fs end
    pcall(GuildOS.Art.SetSerif, fs, size, "", kind or "serif")
    fs:SetTextColor(col[1], col[2], col[3]); fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    return fs
end
local function stext(par, size, col, kind, justify)
    local fs = par:CreateFontString(nil, "OVERLAY")
    serif(fs, size, col, kind); fs:SetJustifyH(justify or "LEFT")
    return fs
end
GS.Serif, GS.SText = serif, stext

-- A button the shared UI made, worn on a cut face. A disabled one dims.
local function artButton(b, face, size, col)
    local Art = GuildOS.Art
    Art.Face(b, face, size, col or CREAM)
    if not b.glDim then
        b.glDim = true
        b:HookScript("OnDisable", function(self) if self.artFace then self.artFace:SetAlpha(0.45) end end)
        b:HookScript("OnEnable", function(self) if self.artFace then self.artFace:SetAlpha(1) end end)
        if b.IsEnabled and not b:IsEnabled() and b.artFace then b.artFace:SetAlpha(0.45) end
    end
    return b
end
GS.ArtButton = artButton

-- The navy frame, emblem, title, rule and round close. `onClose` runs when the close is clicked.
local function artFrame(f, w, h, title, onClose)
    local Art = GuildOS.Art
    f:SetSize(w, h)
    pcall(function() f:SetBackdropColor(0, 0, 0, 0); f:SetBackdropBorderColor(0, 0, 0, 0) end)
    f:SetToplevel(true); f:SetClampedToScreen(true)
    local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
    solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
    Art.Panel(f)
    f.emblem = f:CreateTexture(nil, "OVERLAY", nil, 5); f.emblem:SetTexture(Art.Tex("rp_emblem")); f.emblem:SetSize(96, 96)
    f.emblem:SetPoint("TOPLEFT", -14, 18)
    f.artTitle = stext(f, 26, GOLD, "serifBold"); f.artTitle:SetPoint("TOPLEFT", 104, -22); f.artTitle:SetText(title)
    f.rule = f:CreateTexture(nil, "ARTWORK"); f.rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); f.rule:SetHeight(1)
    f.rule:SetPoint("TOPLEFT", 100, -62); f.rule:SetPoint("TOPRIGHT", -16, -62)
    local x = CreateFrame("Button", nil, f); x:SetSize(34, 34); x:SetPoint("TOPRIGHT", -12, -12)
    local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
    local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
    x:SetScript("OnClick", onClose or function() f:Hide() end)
    f.closeBtn = x
    return f
end
GS.ArtFrame = artFrame

-- A thin gold rule across a frame at `y` from the top.
local function rule(f, y, x1, x2)
    local t = f:CreateTexture(nil, "ARTWORK"); t:SetColorTexture(0.85, 0.66, 0.30, 0.45); t:SetHeight(1)
    t:SetPoint("TOPLEFT", x1 or 24, y); t:SetPoint("TOPRIGHT", x2 or -24, y)
    return t
end
GS.Rule = rule

-- A dark field with a gold edge on an input the shared UI made.
local function well(w)
    pcall(function() w:SetBackdropColor(0, 0, 0, 0); w:SetBackdropBorderColor(0, 0, 0, 0) end)
    for _, r in ipairs({ w:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" then r:Hide() end
    end
    local bg = w:CreateTexture(nil, "BACKGROUND", nil, 2); bg:SetColorTexture(0.010, 0.014, 0.022, 0.97); bg:SetAllPoints()
    local ed = {}
    for i, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local t = w:CreateTexture(nil, "BACKGROUND", nil, 4); t:SetColorTexture(0.80, 0.62, 0.30, 0.85)
        t:SetPoint(e[1]); t:SetPoint(e[2])
        if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        ed[i] = t
    end
    local function lit(on)
        for _, t in ipairs(ed) do if on then t:SetColorTexture(1, 0.86, 0.48, 1) else t:SetColorTexture(0.80, 0.62, 0.30, 0.85) end end
    end
    if w.HookScript and w.HasFocus then
        w:HookScript("OnEditFocusGained", function(self) pcall(function() self:SetBackdropBorderColor(0, 0, 0, 0) end); lit(true) end)
        w:HookScript("OnEditFocusLost", function(self) pcall(function() self:SetBackdropBorderColor(0, 0, 0, 0) end); lit(false) end)
        pcall(GuildOS.Art.SetSerif, w, 16, "", "serif"); w:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
        w:SetTextInsets(10, 8, 0, 0)
    end
    if w.placeholder and w.placeholder.SetFont then serif(w.placeholder, 16, { 0.55, 0.50, 0.42 }, "italic") end
end
GS.Well = well


-- A panel in the house style: popup surface, lineHi border, draggable.
local function panel(name, w, h)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = UI:Edge(f) })
    f:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 1)
    f:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    return f
end

----------------------------------------------------------------------
-- The choice: join, or alliance
----------------------------------------------------------------------
local choiceFrame

local function whisperTo(name)
    local target = GuildOS:WhisperTarget(name)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat("/w " .. target .. " ")
    end
end

-- One column of the online list: its heading, the line for nobody online, and the line for more
-- names than fit. The name rows are made the first time they are needed. Names start a line below
-- the heading. The guild master column is one row wide and carries an Online label.
local function buildColumn(f, x, heading, top, max, opts)
    local col = { x = x, top = top, max = max, rows = {}, width = opts.width, status = opts.status,
        art = opts.art, dy = opts.dy or 22, rowH = opts.rowH or GS.ONLINE_ROW_H }
    if col.art then
        col.heading = stext(f, 17, HEAD, "serif"); col.heading:SetText(heading)
        col.empty = stext(f, 16, { 0.78, 0.72, 0.60 }, "serif"); col.empty:SetText(opts.emptyText or L["Nobody online right now."])
        col.empty:SetWidth(opts.width or 160); col.empty:SetWordWrap(true)
        col.more = stext(f, 14, TAN, "italic")
    else
        col.heading = UI:CreateHeaderText(f, heading, 10)
        col.empty = UI:CreateText(f, L["Nobody online right now."], 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        col.more = UI:CreateText(f, "", 10, C.label.r, C.label.g, C.label.b)
    end
    col.heading:SetPoint("TOPLEFT", x, top)
    col.empty:SetPoint("TOPLEFT", x, top - col.dy)
    col.more:SetPoint("TOPLEFT", x, top - col.dy - max * col.rowH)
    return col
end

-- Whether a listed name is our own character. Names may carry a realm after a dash.
local function isMe(name)
    local mine = me() or ""
    return (name:match("^(.-)%-") or name) == (mine:match("^(.-)%-") or mine)
end

local function makeOnlineRow(f, col, i)
    local row = CreateFrame("Frame", nil, f)
    row:SetSize(col.width or 200, col.rowH)
    row:SetPoint("TOPLEFT", col.x, col.top - col.dy - (i - 1) * col.rowH)
    if col.art then
        row.whisper = UI:CreateButton(row, L["Whisper"], 78, 26)
        artButton(row.whisper, "mv_btn_dark", 15)
        if col.status then row.status = stext(row, 15, { 0.50, 0.85, 0.50 }, "serif") ; row.status:SetText(L["Online"]) end
        row.name = stext(row, 16, CREAM, "serif"); row.name:SetWordWrap(false)
        return row
    end
    row.whisper = UI:CreateButton(row, L["Whisper"], 64, 20)
    if col.status then
        row.status = UI:CreateText(row, L["Online"], 10, C.ok.r, C.ok.g, C.ok.b)
    end
    row.name = UI:CreateText(row, "", 11, C.text.r, C.text.g, C.text.b)
    row.name:SetJustifyH("LEFT")
    return row
end

-- Lays out a row from its right edge: Whisper (hidden on your own line, so the rest runs to the edge),
-- then the Online label where the column has one, then the name in what is left.
local function anchorRow(row, col, own)
    row.whisper:SetShown(not own)
    row.whisper:ClearAllPoints()
    row.whisper:SetPoint("RIGHT", 0, 0)
    local edge, point, gap = row, "RIGHT", 0
    if not own then edge, point, gap = row.whisper, "LEFT", -8 end
    if row.status then
        row.status:ClearAllPoints()
        row.status:SetPoint("RIGHT", edge, point, gap, 0)
        edge, point, gap = row.status, "LEFT", -8
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 0, 0)
    row.name:SetPoint("RIGHT", edge, point, gap, 0)
end

local function paintColumn(f, col, list)
    col.empty:SetShown(#list == 0)
    for i = 1, col.max do
        local e = list[i]
        local row = col.rows[i]
        if e then
            row = row or makeOnlineRow(f, col, i)
            col.rows[i] = row
            row.name:SetText(e.name)
            anchorRow(row, col, isMe(e.name))
            row.whisper:SetScript("OnClick", function() whisperTo(e.name) end)
            row:Show()
        elseif row then
            row:Hide()
        end
    end
    local extra = #list - col.max
    col.more:SetText(extra > 0 and string.format(L["+%d more"], extra) or "")
end

-- Repaints the three lists from the online list. Nothing is done while the window is closed.
function GS:RefreshOnline()
    if not choiceFrame or not choiceFrame:IsShown() then return end
    local OL = GuildOS.OnlineLeaders
    if not OL then return end
    local guildMasters, recruiters, officers = OL:List()
    paintColumn(choiceFrame, choiceFrame.guildMaster, guildMasters)
    paintColumn(choiceFrame, choiceFrame.recruiters, recruiters)
    paintColumn(choiceFrame, choiceFrame.officers, officers)
end

local function buildChoice()
    local f = panel("GuildOSGuildlessChoice", 460, 450)
    f:SetPoint("CENTER", 0, 120)

    f.title = UI:CreateTitle(f, L["Looking to join?"], 18)
    f.title:SetPoint("TOP", 0, -16)

    local body = UI:CreateText(f, L["Are you looking to join the Outlaws, or apply for an alliance with us?"],
        12, C.text.r, C.text.g, C.text.b)
    body:SetPoint("TOPLEFT", 20, -48)
    body:SetPoint("TOPRIGHT", -20, -48)
    body:SetJustifyH("LEFT")
    body:SetWordWrap(true)

    f.onlineTitle = UI:CreateHeaderText(f, L["Online now"], 10)
    f.onlineTitle:SetPoint("TOPLEFT", 20, -96)
    f.guildMaster = buildColumn(f, 20, L["Guild Master"], -118, 1, { width = 420, status = true })
    f.recruiters = buildColumn(f, 20, L["Recruiters"], -186, GS.MAX_ONLINE, {})
    f.officers = buildColumn(f, 240, L["Officers"], -186, GS.MAX_ONLINE, {})

    local join = UI:CreateButton(f, L["Apply to the Outlaws"], 190, 28)
    join:SetPoint("BOTTOMLEFT", 20, 50)
    join:SetScript("OnClick", function()
        GS:Choose("join")
        f:Hide()
        if GuildOS.ShowJoinForm then GuildOS:ShowJoinForm(outlawsAd()) end
    end)

    local ally = UI:CreateButton(f, L["Apply to Alliance"], 190, 28)
    ally:SetPoint("BOTTOMRIGHT", -20, 50)
    ally:SetScript("OnClick", function()
        GS:Choose("alliance")
        f:Hide()
        GS:ShowAlliance()
    end)

    -- Shown only in the owner's preview: nothing is saved or sent from this window.
    f.banner = UI:CreateText(f, L["Preview: nothing is saved or sent."], 10, C.gold.r, C.gold.g, C.gold.b)
    f.banner:SetPoint("BOTTOM", 0, 86)
    f.banner:SetShown(false)

    -- No close that counts as a choice: it comes back at the next login until one is made.
    local later = UI:CreateButton(f, L["Not now"], 90, 22)
    later:SetPoint("BOTTOM", 0, 14)
    UI:SetButtonVariant(later, "ghost")
    later:SetScript("OnClick", function()
        if not GS.previewing then GS.hiddenThisSession = true end
        f:Hide()
    end)

    -- The online list repaints while the window is open.
    f:SetScript("OnShow", function()
        GS:RefreshOnline()
        if not f.ticker and C_Timer and C_Timer.NewTicker then
            f.ticker = C_Timer.NewTicker(GS.ONLINE_REFRESH, function() GS:RefreshOnline() end)
        end
    end)
    f:SetScript("OnHide", function()
        if f.ticker then f.ticker:Cancel(); f.ticker = nil end
    end)
    return f
end


local function dismissChoice(f)
    if not GS.previewing then GS.hiddenThisSession = true end
    f:Hide()
end

local function iconButton(par, label, icon, w, h, face)
    local b = UI:CreateButton(par, label, w, h)
    artButton(b, face or "mv_btn_dark", 21)
    b.icon = b:CreateTexture(nil, "OVERLAY", nil, 7); b.icon:SetTexture(GuildOS.Art.Tex(icon)); b.icon:SetSize(30, 30)
    b.icon:SetPoint("LEFT", 16, 0)
    local lb = b.label or b.text
    if lb then lb:ClearAllPoints(); lb:SetPoint("CENTER", 14, 0) end
    return b
end

local function buildChoiceArt()
    local f = panel("GuildOSGuildlessChoice", 620, 436)
    f:SetPoint("CENTER", 0, 120)
    artFrame(f, 620, 436, L["Looking to join?"], function() dismissChoice(f) end)

    f.body = stext(f, 15, CREAM, "italic")
    f.body:SetPoint("TOPLEFT", 104, -74); f.body:SetPoint("TOPRIGHT", -16, -74)
    f.body:SetWordWrap(true); f.body:SetText(L["Are you looking to join the Outlaws, or apply for an alliance with us?"])

    f.onlineTitle = stext(f, 21, CREAM, "serifBold"); f.onlineTitle:SetPoint("TOPLEFT", 24, -122); f.onlineTitle:SetText(L["Online now"])
    rule(f, -152)
    for _, x in ipairs({ 222, 412 }) do
        local d = f:CreateTexture(nil, "ARTWORK"); d:SetColorTexture(0.85, 0.66, 0.30, 0.30); d:SetWidth(1)
        d:SetPoint("TOPLEFT", x, -164); d:SetHeight(126)
    end
    f.guildMaster = buildColumn(f, 24, L["Guild Master"], -164, 1, { art = true, width = 190, dy = 28, rowH = 32, emptyText = "-" })
    f.recruiters = buildColumn(f, 236, L["Recruiters"], -164, 3, { art = true, width = 166, dy = 28, rowH = 32 })
    f.officers = buildColumn(f, 426, L["Officers"], -164, 3, { art = true, width = 180, dy = 28, rowH = 32 })

    local join = iconButton(f, L["Apply to the Outlaws"], "gl_shield", 268, 52)
    join:SetPoint("BOTTOMLEFT", 24, 78)
    join:SetScript("OnClick", function()
        GS:Choose("join")
        f:Hide()
        if GuildOS.ShowJoinForm then GuildOS:ShowJoinForm(outlawsAd()) end
    end)
    local ally = iconButton(f, L["Apply to Alliance"], "gl_hands", 268, 52)
    ally:SetPoint("BOTTOMRIGHT", -24, 78)
    ally:SetScript("OnClick", function()
        GS:Choose("alliance")
        f:Hide()
        GS:ShowAlliance()
    end)

    f.banner = stext(f, 14, GOLD, "italic", "CENTER")
    f.banner:SetText(L["Preview: nothing is saved or sent."])
    f.banner:SetPoint("BOTTOM", 0, 64); f.banner:SetShown(false)

    local later = UI:CreateButton(f, L["Not now"], 240, 40)
    artButton(later, "mv_btn_dark", 19)
    later:SetPoint("BOTTOM", 0, 20)
    later:SetScript("OnClick", function() dismissChoice(f) end)

    f:SetScript("OnShow", function()
        GS:RefreshOnline()
        if not f.ticker and C_Timer and C_Timer.NewTicker then
            f.ticker = C_Timer.NewTicker(GS.ONLINE_REFRESH, function() GS:RefreshOnline() end)
        end
    end)
    f:SetScript("OnHide", function()
        if f.ticker then f.ticker:Cancel(); f.ticker = nil end
    end)
    return f
end

-- At login, preview is nil. The owner's preview passes true: the same window with a banner, and nothing
-- saved or sent.
function GS:ShowChoice(preview)
    self.previewing = preview and true or false
    if not choiceFrame then
        local ok, fr = false, nil
        if artOk() then ok, fr = pcall(buildChoiceArt) end
        choiceFrame = (ok and fr) or buildChoice()
    end
    choiceFrame.banner:SetShown(self.previewing)
    choiceFrame:Show()
    choiceFrame:Raise()
end

-- The owner's preview of this screen, opened from Settings.
function GS:Preview()
    self:ShowChoice(true)
end

-- Whether another character on this account is in the Outlaws: a guilded login leaves that guild's data under
-- "Eastern Kingdoms Outlaws-<realm>". Such a character is a member's alt, not a recruit, so it is not asked.
-- The finder (minimap button, or the guild key) still opens the join form for anyone who wants it.
function GS:AccountInOutlaws()
    if type(GuildOSDB) ~= "table" then return false end
    local prefix = OUTLAWS .. "-"
    for k, v in pairs(GuildOSDB) do
        if type(k) == "string" and k:sub(1, #prefix) == prefix and type(v) == "table" then return true end
    end
    return false
end


----------------------------------------------------------------------
-- The join form (UI/GuildFinder.lua) in the Outlaw look. `p` holds its pieces; the form's own Refresh keeps
-- running them, with the buttons laid out from f.artBx / f.artBy.
----------------------------------------------------------------------
function GS.SkinJoinForm(f, p)
    if not artOk() then return false end
    local W, H = 580, 480
    artFrame(f, W, H, L["Ask to join"], function() f:Hide() end)
    f.artBx, f.artBy = 24, 22
    p.title:Hide(); p.close:Hide()
    local function at(w, x, y, wd)
        w:ClearAllPoints(); w:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        if wd then w:SetWidth(wd) end
    end

    -- Who it is for: the guild tile and name, the role button on the right, then who it goes to.
    p.shield:SetSize(48, 48); at(p.shield, 24, -76)
    serif(p.shieldText, 28, CREAM, "serifBold")
    serif(p.gname, 22, CREAM, "serif"); p.gname:ClearAllPoints(); p.gname:SetPoint("TOPLEFT", p.shield, "TOPRIGHT", 14, -2)
    serif(p.gworld, 14, { 0.78, 0.72, 0.60 }, "serif"); p.gworld:ClearAllPoints(); p.gworld:SetPoint("TOPLEFT", p.gname, "BOTTOMLEFT", 0, -4)
    p.roleBtn:SetSize(160, 34); p.roleBtn:ClearAllPoints(); p.roleBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -78)
    artButton(p.roleBtn, "mv_btn_dark", 17)
    p.roleBtn.caret = p.roleBtn:CreateTexture(nil, "OVERLAY", nil, 7); p.roleBtn.caret:SetTexture(GuildOS.Art.Tex("ev_caret"))
    p.roleBtn.caret:SetSize(16, 16); p.roleBtn.caret:SetPoint("RIGHT", -12, 0)
    local rl = p.roleBtn.label or p.roleBtn.text
    if rl then rl:ClearAllPoints(); rl:SetPoint("CENTER", -6, 0) end
    serif(p.who, 15, TAN, "serif"); at(p.who, 24, -134, W - 48)

    -- The guild's fit, in two columns under who it goes to.
    for i, row in ipairs(p.fit) do
        local col = (i <= 3) and 0 or 1
        local n = (i <= 3) and (i - 1) or (i - 4)
        serif(row.label, 15, TAN, "serif"); serif(row.value, 15, CREAM, "serif")
        row.label:SetWidth(96); row.value:SetWidth(158)
        at(row.label, 24 + col * 280, -162 - n * 20)
    end

    -- The three questions: two across, then one wide.
    local slots = { { 24, -228, 252 }, { 304, -228, 252 }, { 24, -304, 532 } }
    for i, e in ipairs(p.prompts) do
        local sl = slots[i] or slots[3]
        serif(e.head, 17, TAN, "serif"); at(e.head, sl[1], sl[2])
        serif(e.counter, 15, { 0.78, 0.72, 0.60 }, "serif"); e.counter:ClearAllPoints()
        e.counter:SetPoint("TOPRIGHT", f, "TOPLEFT", sl[1] + sl[3], sl[2])
        e.box:ClearAllPoints(); e.box:SetPoint("TOPLEFT", f, "TOPLEFT", sl[1], sl[2] - 24); e.box:SetSize(sl[3], 34)
        well(e.box)
    end

    serif(p.count, 16, CREAM, "serif"); p.count:ClearAllPoints(); p.count:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 24, 88)
    p.problem:ClearAllPoints(); p.problem:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 24, 108); p.problem:SetWidth(W - 48)
    pcall(GuildOS.Art.SetSerif, p.problem, 15, "", "serif")

    serif(p.review, 16, CREAM, "serif"); at(p.review, 24, -134, W - 48)

    -- Sent: the state, what happened to it and how long it has waited.
    p.dot:ClearAllPoints(); p.dot:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -148)
    serif(p.stateTitle, 21, CREAM, "serifBold"); at(p.stateTitle, 46, -140, W - 70)
    serif(p.stateText, 16, CREAM, "serif"); p.stateText:SetWidth(W - 70)
    serif(p.waitText, 15, TAN, "serif"); p.waitText:SetWidth(W - 70)

    p.send:SetSize(220, 46); artButton(p.send, "ld_btn_gold", 22, { 0.12, 0.07, 0.02 })
    if p.send.label then p.send.label:SetShadowOffset(0, 0) end
    p.back:SetSize(200, 46); artButton(p.back, "mv_btn_dark", 22)
    p.askAgain:SetSize(150, 46); artButton(p.askAgain, "mv_btn_dark", 19)
    p.withdraw:SetSize(160, 46); artButton(p.withdraw, "mv_btn_dark", 19)
    return true
end

-- At login, for a guildless character that has not chosen yet and is not already observing.
-- At login, for a character in another guild (not the Outlaws): the alliance screen, so it can see whether it
-- may apply and why not. Not shown to an alt of an Outlaws member or to a character already observing.
-- Is this character's guild already a member of the alliance in force? Then there is nothing to apply for, and the
-- login prompts stay away.
function GS:GuildInPact(guild)
    guild = guild or (IsInGuild() and GetGuildInfo("player")) or nil
    local ally = GuildOS.Alliance
    if not guild or guild == "" or not ally or not ally.IsMemberGuild then return false end
    local ok, member = pcall(ally.IsMemberGuild, ally, guild)
    return ok and member and true or false
end

function GuildOS:MaybeShowAllianceForGuilded()
    if not IsInGuild() then return end
    local guild = GetGuildInfo("player")
    if not guild or guild == "" or guild == OUTLAWS then return end
    if GS:AccountInOutlaws() then return end
    if GS:GuildInPact(guild) then return end
    local obs = GuildOS.AllianceObserver
    if obs and obs:IsObserving() then return end
    GS:ShowAlliance()
end

-- At login: an alliance application made with an older version was closed (it could not be answered).
-- Say so and open the alliance screen so the guild can apply again with the working process.
function GuildOS:MaybeShowAllianceReapply()
    local JR = GuildOS.JoinRequests
    if not (JR and JR.NeedsReapply and JR:NeedsReapply()) then return end
    if GS:AccountInOutlaws() then JR:MarkReapplyShown(); return end
    if GS:GuildInPact() then JR:MarkReapplyShown(); return end
    local obs = GuildOS.AllianceObserver
    if obs and obs:IsObserving() then JR:MarkReapplyShown(); return end
    JR:MarkReapplyShown()
    GuildOS:Print(L["Your earlier alliance application was sent by an older version and was closed. Please apply again."])
    GS:ShowAlliance()
end

function GuildOS:MaybeShowGuildlessChoice(confirmed)
    if IsInGuild() or GS:Chosen() or GS.hiddenThisSession then return end
    -- A member's guildless alt is not a recruit (the alliance prompts below already skip it).
    if GS:AccountInOutlaws() then return end
    local obs = GuildOS.AllianceObserver
    if obs and obs:IsObserving() then return end
    -- The game can still be loading the guild a few seconds after login, and IsInGuild() reads false until it has,
    -- so a member would be asked to join their own guild. Ask the game for the roster, wait, and look again.
    if not confirmed then
        pcall(function()
            if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
        end)
        GuildOS.Compat.After(25, function() GuildOS:MaybeShowGuildlessChoice(true) end)
        return
    end
    GS:ShowChoice()
end

-- If the guild turns up after the window opened, the character is a member: close it, and ask nothing.
do
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_GUILD_UPDATE")
    w:RegisterEvent("GUILD_ROSTER_UPDATE")
    w:SetScript("OnEvent", function()
        if choiceFrame and choiceFrame:IsShown() and not GS.previewing and IsInGuild() then choiceFrame:Hide() end
    end)
end

----------------------------------------------------------------------
-- Apply to Alliance: the Outlaws' alliance, with Apply
----------------------------------------------------------------------
local allyFrame
local rows = {}

local function statusOf(ad)
    local JR = GuildOS.JoinRequests
    local e = JR and JR:Latest(ad)
    if not e or e.kind ~= "alliance" then return nil end
    if e.status == "open" then return L["Waiting for an answer"] end
    if e.status == "invited" then return L["Accepted"] end
    if e.status == "declined" then return L["Declined"] end
    return nil
end

local REASONS = {
    ["already"] = "You already applied to this guild.",
    ["too-many"] = "You have too many open applications. Wait for an answer first.",
    ["in-guild"] = "You are in a guild, so you cannot apply.",
    ["no-guild"] = "You are not in a guild. Only a guild master or Co-Guild Master can apply for their guild.",
    ["outlaws"] = "Eastern Kingdoms Outlaws is the guild applied to, so its members cannot apply from here.",
    ["rank"] = "Only a guild master or Co-Guild Master can apply for their guild.",
    ["no-ad"] = "That guild has no listing to apply through.",
}

function GS:Apply(ad)
    if self.previewing then
        GuildOS:Print(L["Preview: nothing was sent."])
        return
    end
    local JR = GuildOS.JoinRequests
    if not JR then return end
    local e, err = JR:Send(ad, "", "alliance")
    if e then
        GuildOS:Print(string.format(L["Alliance application sent to %s."], ad.n))
        if (e.lastSent or 0) == 0 then
            GuildOS:Print("None of their leaders could be reached just now. It is tried again every 5 minutes while you are online, and an Outlaws officer has to be online to receive it.")
        end
    elseif err == "already" then
        -- Pressing Apply again asks again: when the first round reached nobody, this is the way to try once more.
        local open = JR:Latest(ad)
        local sent, why = nil, nil
        if open then sent, why = JR:AskAgain(open.id) end
        if sent and sent > 0 then
            GuildOS:Print(string.format("Your application to %s is open. Asked again, and %d of their leaders were reached.", ad.n, sent))
        elseif sent then
            GuildOS:Print(string.format("Your application to %s is open, but none of their leaders could be reached just now. It is tried again every 5 minutes while you are online; an Outlaws officer has to be online to receive it.", ad.n))
        else
            local wait = open and JR:AskWait(open) or 0
            GuildOS:Print(string.format("Your application to %s is open. It can be sent again in %d minute(s).", ad.n, math.max(1, math.ceil(wait / 60))))
        end
    else
        GuildOS:Print(L[REASONS[err or ""] or "Could not send the application."])
    end
    self:Refresh()
end

-- The alliance window lists the Outlaws only. There is no search, so there is one row.
local function listedGuilds()
    return { outlawsAd() }
end

local function makeRowArt(parent, i)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(592, 40)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * 44)
    row.apply = UI:CreateButton(row, L["Apply"], 130, 36)
    artButton(row.apply, "mv_btn_dark", 19)
    row.apply:SetPoint("RIGHT", -2, 0)
    row.status = stext(row, 15, TAN, "serif", "RIGHT")
    row.status:SetPoint("RIGHT", row.apply, "LEFT", -12, 0)
    row.name = stext(row, 18, HEAD, "serif")
    row.name:SetPoint("LEFT", 2, 0)
    row.name:SetPoint("RIGHT", row.status, "LEFT", -8, 0)
    return row
end

local function makeRow(parent, i)
    if parent.artRows then return makeRowArt(parent, i) end
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(440, GS.ROW_H - 4)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * GS.ROW_H)
    row.apply = UI:CreateButton(row, L["Apply"], 90, 24)
    row.apply:SetPoint("RIGHT", -4, 0)
    row.status = UI:CreateText(row, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    row.status:SetPoint("RIGHT", row.apply, "LEFT", -10, 0)
    row.name = UI:CreateText(row, "", 12, C.text.r, C.text.g, C.text.b)
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetPoint("RIGHT", row.status, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    return row
end

local function buildArt()
    local f = panel("GuildOSAllianceApply", 640, 480)
    f:SetPoint("CENTER", 0, 40)
    artFrame(f, 640, 480, L["Apply to an alliance"], function() f:Hide() end)

    f.body = stext(f, 17, CREAM, "serif")
    f.body:SetPoint("TOPLEFT", 24, -78); f.body:SetPoint("TOPRIGHT", -24, -78); f.body:SetWordWrap(true)
    f.body:SetText(L["Apply to bring your guild into the Outlaws' alliance. Its ambassadors see your application and can accept or decline it. Once accepted, your guild joins as a member guild and you can name your own ambassadors."])
    f.who = stext(f, 17, CREAM, "serif")
    f.who:SetPoint("TOPLEFT", 24, -172); f.who:SetPoint("TOPRIGHT", -24, -172); f.who:SetWordWrap(true)
    f.who:SetText(L["Only a guild master or a Co-Guild Master can apply, for the guild they lead. The application names that guild."])
    f.guild = stext(f, 17, CREAM, "serifBold")
    f.guild:SetPoint("TOPLEFT", 24, -226); f.guild:SetPoint("TOPRIGHT", -24, -226)
    f.why = stext(f, 17, { 1, 0.45, 0.40 }, "serif")
    f.why:SetPoint("TOPLEFT", 24, -254); f.why:SetPoint("TOPRIGHT", -24, -254); f.why:SetWordWrap(true)
    rule(f, -322)
    f.list = CreateFrame("Frame", nil, f)
    f.list.artRows = true
    f.list:SetPoint("TOPLEFT", 24, -334); f.list:SetPoint("TOPRIGHT", -24, -334)
    f.list:SetHeight(GS.MAX_ROWS * 44)
    rule(f, -386)
    f.steps = stext(f, 15, { 0.78, 0.72, 0.60 }, "serif")
    f.steps:SetPoint("TOPLEFT", 24, -396); f.steps:SetPoint("TOPRIGHT", -24, -396); f.steps:SetWordWrap(true)
    f.steps:SetText(L["What happens next: apply, and your guild is named on the application. An Outlaws ambassador accepts or declines it. Once accepted, an invite arrives here: press Join, and your guild is a member guild."])
    local close = UI:CreateButton(f, L["Close"], 220, 40)
    artButton(close, "mv_btn_dark", 19)
    close:SetPoint("BOTTOM", 0, 16)
    close:SetScript("OnClick", function() f:Hide() end)
    return f
end

local function build()
    local f = panel("GuildOSAllianceApply", 480, 340)
    f:SetPoint("CENTER", 0, 40)

    f.title = UI:CreateTitle(f, L["Apply to an alliance"], 18)
    f.title:SetPoint("TOP", 0, -16)

    f.body = UI:CreateText(f, L["Apply to bring your guild into the Outlaws' alliance. Its ambassadors see your application and can accept or decline it. Once accepted, your guild joins as a member guild and you can name your own ambassadors."],
        11, C.text.r, C.text.g, C.text.b)
    f.body:SetPoint("TOPLEFT", 20, -46)
    f.body:SetPoint("TOPRIGHT", -20, -46)
    f.body:SetJustifyH("LEFT")
    f.body:SetWordWrap(true)

    -- Who may apply, then your own guild and rank, then why Apply is greyed out when it is.
    f.who = UI:CreateText(f, L["Only a guild master or a Co-Guild Master can apply, for the guild they lead. The application names that guild."],
        11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.who:SetPoint("TOPLEFT", 20, -104)
    f.who:SetPoint("TOPRIGHT", -20, -104)
    f.who:SetJustifyH("LEFT")
    f.who:SetWordWrap(true)

    f.guild = UI:CreateText(f, "", 11, C.text.r, C.text.g, C.text.b)
    f.guild:SetPoint("TOPLEFT", 20, -140)
    f.guild:SetPoint("TOPRIGHT", -20, -140)
    f.guild:SetJustifyH("LEFT")

    f.why = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.why:SetPoint("TOPLEFT", 20, -158)
    f.why:SetPoint("TOPRIGHT", -20, -158)
    f.why:SetJustifyH("LEFT")
    f.why:SetWordWrap(true)

    f.list = CreateFrame("Frame", nil, f)
    f.list:SetPoint("TOPLEFT", 20, -190)
    f.list:SetPoint("TOPRIGHT", -20, -190)
    f.list:SetHeight(GS.MAX_ROWS * GS.ROW_H)

    f.steps = UI:CreateText(f, L["What happens next: apply, and your guild is named on the application. An Outlaws ambassador accepts or declines it. Once accepted, an invite arrives here: press Join, and your guild is a member guild."],
        10, C.label.r, C.label.g, C.label.b)
    f.steps:SetPoint("TOPLEFT", 20, -248)
    f.steps:SetPoint("TOPRIGHT", -20, -248)
    f.steps:SetJustifyH("LEFT")
    f.steps:SetWordWrap(true)

    local close = UI:CreateButton(f, L["Close"], 90, 24)
    close:SetPoint("BOTTOM", 0, 14)
    close:SetScript("OnClick", function() f:Hide() end)
    return f
end

function GS:Refresh()
    if not allyFrame or not allyFrame:IsShown() then return end
    local JR = GuildOS.JoinRequests
    local ok, detail = false, "no-guild"
    if JR then ok, detail = JR:CanApplyAlliance() end
    local guild, rank = GetGuildInfo("player")
    if IsInGuild() and guild and guild ~= "" then
        allyFrame.guild:SetText(string.format(L["Your guild: %s, rank: %s"], guild, rank or ""))
    else
        allyFrame.guild:SetText(L["You are not in a guild."])
    end
    if ok then
        allyFrame.why:SetText(string.format(L["You can apply for %s."], detail))
        allyFrame.why:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
    else
        allyFrame.why:SetText(L[REASONS[detail] or "Could not send the application."])
        local bad = C.danger or C.textSoft
        allyFrame.why:SetTextColor(bad.r, bad.g, bad.b)
    end
    local ads = listedGuilds()
    local A = GuildOS.Alliance
    local inv = A and A.PendingInvite and A:PendingInvite() or nil
    for i = 1, GS.MAX_ROWS do
        local ad = ads[i]
        local row = rows[i]
        if ad then
            row = row or makeRow(allyFrame.list, i)
            rows[i] = row
            local state = statusOf(ad)
            row.name:SetText(ad.n)
            local offer = A and A.PendingCodeOffer and A:PendingCodeOffer() or nil
            if offer and tostring(offer.guild or ""):lower() == ad.n:lower() then
                -- They accepted the application and sent the alliance code: Join takes it.
                row.status:SetText(L["Invited"])
                if row.apply.label then row.apply.label:SetText(L["Join"]) end
                row.apply:SetEnabled(GuildOS:IsOfficer() and true or false)
                row.apply:SetScript("OnClick", function()
                    local okJ, errJ = A:AcceptCodeOffer()
                    if not okJ and errJ then GuildOS:Print(errJ) end
                    GS:Refresh()
                end)
            elseif inv and tostring(inv.guild or ""):lower() == ad.n:lower() then
                -- They accepted the application and sent the invite: Join finishes it.
                row.status:SetText(L["Invited"])
                if row.apply.label then row.apply.label:SetText(L["Join"]) end
                row.apply:SetEnabled(GuildOS:IsOfficer() and true or false)
                row.apply:SetScript("OnClick", function()
                    local okJ, errJ = A:AcceptPendingInvite()
                    if not okJ and errJ then GuildOS:Print(errJ) end
                    GS:Refresh()
                end)
            else
                row.status:SetText(state or "")
                if row.apply.label then row.apply.label:SetText(L["Apply"]) end
                row.apply:SetEnabled(state == nil and ok)
                row.apply:SetScript("OnClick", function() GS:Apply(ad) end)
            end
            row:Show()
        elseif row then
            row:Hide()
        end
    end
end

function GS:ShowAlliance()
    if not allyFrame then
        local ok, fr = false, nil
        if artOk() then ok, fr = pcall(buildArt) end
        allyFrame = (ok and fr) or build()
    end
    allyFrame:Show()
    allyFrame:Raise()
    self:Refresh()
end

-- Answers to an application arrive from the join-request queue: repaint while the window is open.
if GuildOS.JoinRequests and GuildOS.JoinRequests.Listen then
    GuildOS.JoinRequests:Listen(function() GS:Refresh() end)
end
if GuildOS.OnlineLeaders and GuildOS.OnlineLeaders.Listen then
    GuildOS.OnlineLeaders:Listen(function() GS:RefreshOnline() end)
end
