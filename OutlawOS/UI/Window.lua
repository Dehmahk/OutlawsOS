----------------------------------------------------------------------
-- Guild OS - The window (issue #14, ADR-0016)
-- The only container. Every feature is a tab in one resizable window, and
-- every entry point opens it: the slash commands, the minimap button, the
-- guild-frame takeover and the key binding, all through
-- UI:OpenWindow(id, sub) or UI:ToggleMain().
--
-- It reorganises by width through the resize ladder (UI/Layout.lua). Tabs
-- that do not fit fold into "»n"; under 520px the tab rule becomes a
-- one-line selector and the content switches to the Now tab; under 420px
-- only the 28px title bar stays, with three numbers. Nothing animates.
-- Position, size and the active tab persist in settings.window.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local NAME         = "GuildOSWindow"
local DEFAULT_W    = 1000
local DEFAULT_H    = 620
local MIN_W        = 320
local BAR_H        = 28      -- the title bar under 620px, and the whole window in the bar band
local TITLE_H      = 30
local OUTLAW_TITLE_H = 62
local NARROW       = 620     -- under this: the 28px title bar and 8px padding
local PAD          = 12
local PAD_NARROW   = 8
local RULE_H       = 28
local OUTLAW_RULE_H = 52
local NAV_LEFT     = 172     -- Outlaw nav strip: starts right of the crest (canonical reference)
local NAV_RIGHT    = 16
local RULE_PAD     = 6
local TAB_GAP      = 2
local TAB_MIN_W    = 48
local TAB_TEXT_PAD = 18
local MORE_W       = 36
local FOOT_H       = 22
-- The outlaw footer is a band of its own under the cards, holding the motto plate whole.
local function footH() return (GuildOS.Art and GuildOS.Art.Active()) and 40 or FOOT_H end
-- The whole window when it is folded to the bar: the Outlaw look draws a taller, tidier strip.
local function barH() return (GuildOS.Art and GuildOS.Art.Active()) and 40 or BAR_H end
-- The folded bar in the Outlaw look (Media/mb_*): wide enough for the crest, the wordmark, the three numbers
-- and the + and x, and still under the bar band (436).
local BAR_ART_W = 412
local FOOT_PAD     = 10
local LINK_PAD     = 4       -- a footer link's button past its label, each side (#377)
local FOOT_GAP     = 4       -- so 12px parts one link's text from the next, as the sketch has it
local CLOSE_X      = 6       -- the close button in from the title bar's right edge
local TITLE_GAP    = 8       -- between the title bar's items (#377)
local META_MIN     = 80      -- the meta line keeps at least this much, so the guild's name stays readable
local BAR_BTN_H    = 20      -- Search and Sync, as tall as the minimise and close buttons
local GRIP         = 16
-- The room the game's metal frame (the Forever style) takes above the title and below the footer, set
-- by eye in the beta: its atlas pieces are far taller than what they show, and lifted by the bottom
-- piece's height the footer floated with an empty band under it; 4 was too tight (#148).
local METAL_EDGE   = 7
local HOME         = "home"  -- the Now tab
local DASH         = "\226\128\148"
local DOT          = " \194\183 "
local RAQUO        = "\194\187"

BINDING_HEADER_GUILDOS = "OutlawOS"
BINDING_NAME_GUILDOS_TOGGLE = L["Open or close OutlawOS"]

local function round(n) return math.floor(n + 0.5) end

local function store()
    local g = GuildOS:GetSetting("window")
    if type(g) ~= "table" then
        g = {}
        GuildOS:SetSetting("window", g)
    end
    return g
end

local function allowed(key)
    -- Narrowed characters (outside Eastern Kingdoms Outlaws) never open a tab their guild's standing hides,
    -- whatever asks: the bar, the Needs-me dot, a remembered tab or a slash verb.
    return UI:NarrowAllows(key) and UI:IsFeatureAllowed(UI:GetFeature(key))
end

local function bandMin(name)
    for _, band in ipairs(UI.LADDER) do
        if band.name == name then return band.min end
    end
    return 0
end

-- The ladder measures the panel hosting the tables, the content area inside
-- the padding, not the window (handoff §6).
local function contentWidth(w)
    return w - 2 * ((w < NARROW) and PAD_NARROW or PAD)
end

local function tabFeatures()
    local out = {}
    for _, id in ipairs(UI.featureOrder) do
        local def = UI.features[id]
        if def.tab and UI:NarrowAllows(id) then out[#out + 1] = def end
    end
    return UI:NarrowSort(out, function(d) return d.id end)
end

----------------------------------------------------------------------
-- Geometry (settings.window: left, top, w, h, tab, collapsed, restoreW, restoreH)
----------------------------------------------------------------------

-- A saved rectangle kept on a screen of sw × sh: no larger than the screen,
-- no smaller than the bar, and moved back inside when it hangs off an edge.
-- Frame coordinates, origin at the bottom left.
function UI:ClampWindowRect(left, top, w, h, sw, sh)
    w = math.max(MIN_W, math.min(w, sw))
    h = math.max(BAR_H, math.min(h, sh))
    left = math.max(0, math.min(left, sw - w))
    top = math.max(h, math.min(top, sh))
    return left, top, w, h
end

function UI:SaveWindowGeometry(f)
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not top then return end
    local g = store()
    g.left, g.top = round(left), round(top)
    g.w, g.h = round(f:GetWidth()), round(f:GetHeight())
end

-- Absent: 1000×620, centred. Present: where it was, clamped onto the screen.
function UI:RestoreWindowGeometry(f)
    local g = store()
    local scale = f:GetScale()
    if not scale or scale <= 0 then scale = 1 end
    local sw, sh = UIParent:GetWidth() / scale, UIParent:GetHeight() / scale
    f:ClearAllPoints()
    if g.left and g.top and g.w and g.h then
        local left, top, w, h = self:ClampWindowRect(g.left, g.top, g.w, g.h, sw, sh)
        f:SetSize(w, h)
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    else
        -- First open, nothing saved yet: fill the whole UI screen. A saved size still wins.
        f:SetSize(sw, sh)
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 0, sh)
    end
end

-- 1.51.57: /outlawos size WxH. Sizes the window to what a screen of W x H shows at the game's UI scale 1.0 (its
-- UIParent is W x H units), whatever this screen and the window's own scale are, so anyone can check how OutlawOS
-- fits a smaller screen (1024x768 is the smallest the game draws at). "full" fills this screen again.
function UI:SetWindowSize(w, h)
    local f = _G[NAME]
    if not f then return false, "Open OutlawOS once first (/outlawos)." end
    local fs = f:GetScale(); if not fs or fs <= 0 then fs = 1 end
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if w == "full" then w, h = sw, sh end
    if w > sw + 0.5 or h > sh + 0.5 then
        return false, string.format("This screen is only %d x %d at its UI scale; %d x %d does not fit.", math.floor(sw), math.floor(sh), w, h)
    end
    f:ClearAllPoints()
    f:SetSize(w / fs, h / fs)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    UI:SaveWindowGeometry(f)
    if not f:IsShown() then f:Show() end
    return true, string.format("OutlawOS is now %d x %d (as a %d x %d screen at UI scale 1.0 shows it). /outlawos size full to fill your screen again.",
        math.floor(w), math.floor(h), math.floor(w), math.floor(h))
end

-- Anchor by the top-left corner where the window is now, so a size change
-- moves the bottom-right edge instead of both edges around the centre.
local function pinTopLeft(f)
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not top then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

----------------------------------------------------------------------
-- The tab menu: the "»n" overflow, and the one-line selector under 520px.
----------------------------------------------------------------------
local menu
local function showTabMenu(f, anchor, keys)
    if #keys == 0 then return end
    menu = menu or CreateFrame("Frame", "GuildOSTabMenu", UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(menu, function(_, level)
        for _, key in ipairs(keys) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = UI:GetFeature(key).label
            info.checked = (key == f.activeTab)
            info.func = function()
                f:SetActiveTab(key, true)
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end, "MENU")
    ToggleDropDownMenu(1, nil, menu, anchor, 0, 0)
end

----------------------------------------------------------------------
-- Footer (#377): links and the version, nothing else. The actions it held
-- went where they are used: Search and Sync to the title bar, the invite
-- field to the Members bar, Core Sign-up to the Raids screen. The links drop
-- lowest priority first as the window narrows; the version stays.
----------------------------------------------------------------------
local OUTLAWS_DISCORD  = "https://discord.gg/AdD9kFnQWu"   -- the Outlaws' Discord invite
local ALLIANCE_DISCORD = "https://discord.gg/3RkgfXEWEB"   -- the alliance's (UI/AlliancePanel.lua)
GuildOS.ALLIANCE_DISCORD = ALLIANCE_DISCORD
-- An allied guild's members get the alliance's Discord; the Outlaws (and anyone else) get ours.
local function discordLink()
    local ok, mode = pcall(GuildOS.NarrowMode, GuildOS)
    if ok and mode == "pact" then return ALLIANCE_DISCORD, true end
    return OUTLAWS_DISCORD, false
end
GuildOS.DiscordLink = discordLink
local FOOTER = {
    { key = "site",     label = "Discord", priority = 100 },   -- its click is the copy box, below
    { key = "help",     label = "/outlawos help", priority = 80,
      run = function() if SlashCmdList.GUILDOS then SlashCmdList.GUILDOS("help") end end },
    { key = "blizzard", label = L["Blizzard"], priority = 50,
      run = function() if GuildOS.OpenBlizzardGuildUI then GuildOS:OpenBlizzardGuildUI() end end },
}

----------------------------------------------------------------------
-- Build the window. Tab content is NOT built here: each panel builds the
-- first time its tab is opened.
----------------------------------------------------------------------
local function createWindow()
    local f = UI:CreatePanel(UIParent, NAME)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(10)
    f:SetMovable(true)
    f:SetResizable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(MIN_W, BAR_H)
    elseif f.SetMinResize then
        f:SetMinResize(MIN_W, BAR_H)
    end
    f:Hide()
    f:SetScale(GuildOS:GetSetting("uiScale") or 1)
    UI:RefreshHairlines()   -- its border was sized before the scale (#369)
    UI:RestoreWindowGeometry(f)
    f.tabs, f.tabPanels, f.overflow, f.footItems = {}, {}, {}, {}

    -- The game's metal frame (the Forever style) draws its edges inside the window: the lines across
    -- it stop at its sides, the footer stands on its bottom edge so the links' underline is not drawn
    -- over it, and the title bar starts under its top edge, the title centred between the metal and
    -- the tabs (#148). All zero on a flat frame.
    local nine = f.__nine
    local sideL = nine and math.floor((nine.LeftEdge:GetWidth() or 0) + 0.5) or 0
    local sideR = nine and math.floor((nine.RightEdge:GetWidth() or 0) + 0.5) or 0
    local footLift = nine and METAL_EDGE or 0
    local footHidden = GuildOS:GetSetting("hideFooter") == true   -- the Interface page can hide it
    local topInset = nine and METAL_EDGE or 0

    ------------------------------------------------------------------
    -- Title bar: the drag handle
    ------------------------------------------------------------------
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight((GuildOS.Art and GuildOS.Art.Active()) and OUTLAW_TITLE_H or TITLE_H)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        pinTopLeft(f)
        UI:SaveWindowGeometry(f)
    end)
    local barLook = GuildOS.Style:Paint(bar, "titlebar")
    local barLine = UI:CreateSeparator(bar)
    barLine:SetPoint("BOTTOMLEFT", 0, 0)
    barLine:SetPoint("BOTTOMRIGHT", 0, 0)
    -- On the game's metal frame the bar is the frame's own top edge; a line across it crossed the metal
    -- sides (#148).
    barLine:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.6)   -- the Outlaw brass rule
    barLine:SetShown(barLook ~= "none")
    f.titleBar = bar
    if GuildOS.Art then GuildOS.Art.TitleBar(bar) end   -- the Outlaws plank banner (outlaw theme only)

    local function text(size, role, color)
        local fs = bar:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(fs, size, role)
        fs:SetShadowOffset(0, 0)
        fs:SetTextColor(color.r, color.g, color.b)
        fs:SetWordWrap(false)
        return fs
    end

    local wordmark = text((GuildOS.Art and GuildOS.Art.Active()) and 36 or 18, "wordmark", C.gold)
    wordmark:SetPoint("LEFT", (GuildOS.EKO and GuildOS.EKO.WordmarkX and GuildOS.EKO:WordmarkX()) or 10, 0)  -- EKO patch: room for the emblem
    wordmark:SetText((GuildOS.Art and GuildOS.Art.Active()) and "OUTLAWOS" or "OutlawOS")  -- EKO patch: the caps wordmark of the Outlaws look

    -- The Wind & Blade emblem by the wordmark on every style. The leather theme brings its own, larger one.
    local EMBLEM_W = (GuildOS.Art and GuildOS.Art.Active()) and 54 or 22
    local emblem = bar:CreateTexture(nil, "ARTWORK")
    emblem:SetSize(EMBLEM_W, EMBLEM_W)
    emblem:SetPoint("LEFT", 8, 0)
    emblem:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\emblem")
    f.barEmblem = emblem
    local function wordX()
        if f.navWide then return 184 end
        local own = GuildOS.EKO and GuildOS.EKO.WordmarkX and GuildOS.EKO:WordmarkX()
        if GuildOS.EKO and GuildOS.EKO.themeOn and own then emblem:Hide(); return own end
        emblem:Show()
        return 8 + EMBLEM_W + 6
    end
    wordmark:ClearAllPoints()
    wordmark:SetPoint("LEFT", wordX(), 0)

    local close = UI:TitleBarButton(bar, "close")
    close:SetScript("OnClick", function() f:Hide() end)
    f.closeButton = close

    -- The close button with its glyph swapped: same size, same hover.
    local minimise = UI:TitleBarButton(bar, "close")
    minimise.x:SetText(DASH)
    GuildOS.Style:SkinClose(minimise, "minimise")
    minimise:SetPoint("RIGHT", close, "LEFT", -2, 0)
    minimise:SetScript("OnClick", function() f:ToggleCollapsed() end)
    f.minimise = minimise

    -- Search and Sync left the footer for the title bar (#377). Children of the bar through
    -- UI:TitleBarButton: as siblings its drag would take every click. Placed by f:LayoutTitle.
    local titleButtonH = (GuildOS.Art and GuildOS.Art.Active()) and 32 or BAR_BTN_H
    local function barButton(label, run, pill)
        local b = UI:SetButtonVariant(UI:TitleBarButton(bar, "text", label, 40, titleButtonH), "ghost")
        if GuildOS.Art and GuildOS.Art.Active() then GuildOS:ApplyFont(b.label, 13, "caption") end
        -- Outlaw art: Search, Sync and Discord read as brass-edged pills, as in the reference.
        if pill and GuildOS.Art and GuildOS.Art.Active() then
            if b.underline then b.underline:Hide() end
            b.baseBorder = C.lineHi
            UI:_ButtonState(b, "rest")
        end
        b:SetWidth(math.max(40, math.ceil(b.label:GetStringWidth()) + 16))
        b:SetScript("OnClick", run)
        return b
    end
    local searchBtn = barButton(L["Search"], function() if GuildOS.Search then GuildOS.Search:Show() end end, true)
    local syncBtn = barButton(L["Sync"], function() if GuildOS.CommSystem then GuildOS.CommSystem:FullSync() end end, true)
    f.searchButton, f.syncButton = searchBtn, syncBtn

    -- A bar button's caption and width together.
    local function setCaption(btn, s)
        btn.label:SetText(s)
        btn:SetWidth(math.max(24, math.ceil(btn.label:GetStringWidth()) + 12))
    end
    -- Brass: the caption (and its underline) rests in gold, lights up on hover as every ghost does.
    local function brass(btn)
        local function paint()
            btn.label:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
            if btn.underline then btn.underline:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 1) end
        end
        paint()
        btn:HookScript("OnLeave", paint)
        btn:HookScript("OnShow", paint)
    end
    local function tip(btn, build)
        btn:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            build(GameTooltip)
            GameTooltip:Show()
        end)
        btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function nowSec() return (GetServerTime and GetServerTime()) or time() end

    -- What needs me: a gold dot and the count, opening the Now tab. Hover lists the first few.
    local needsList, needsAt = {}, -100
    local needsBtn = barButton("", function() f:SetActiveTab(HOME, true) end)
    brass(needsBtn)
    needsBtn:Hide()
    tip(needsBtn, function(t)
        t:AddLine(L["Needs me"], C.gold.r, C.gold.g, C.gold.b)
        for i = 1, math.min(6, #needsList) do t:AddLine(needsList[i].text, 1, 1, 1, true) end
        if #needsList > 6 then t:AddLine("+" .. (#needsList - 6), 0.7, 0.7, 0.7) end
    end)
    f.needsButton = needsBtn

    -- The next calendar event and when: opens the calendar on it.
    local nextEv
    local evBtn = barButton("", function() UI:OpenWindow("calendar", nil, nextEv and nextEv.when) end)
    evBtn:Hide()
    tip(evBtn, function(t)
        if not nextEv then return end
        t:AddLine(nextEv.title or "?", C.gold.r, C.gold.g, C.gold.b)
        t:AddLine(GuildOS:LocalDate(L["%a %d %b, %H:%M"], nextEv.when), 0.8, 0.8, 0.8)
    end)
    f.nextEventButton = evBtn

    -- The Outlaw Discord, as in the footer: a copy box with the invite.
    local discordBtn = barButton("Discord", function()
        local link, ally = discordLink()
        GuildOS:ShowExportPopup(ally and L["Alliance Discord"] or L["Discord invite"], link)
    end, true)
    f.discordButton = discordBtn

    -- A bell: group notices (and their sound) quiet for an hour, or back on.
    local bellBtn = UI:SetButtonVariant(UI:TitleBarButton(bar, "text", "", 26, titleButtonH), "ghost")
    local bellIcon = bellBtn:CreateTexture(nil, "OVERLAY")
    bellIcon:SetSize(14, 14)
    bellIcon:SetPoint("CENTER")
    bellIcon:SetTexture("Interface\\Icons\\INV_Misc_Bell_01")
    bellIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local function quietEnd()
        local st = GuildOS.GroupToastState and GuildOS.GroupToastState()
        local q = st and st.quietUntil or 0
        return q > nowSec() and q or nil
    end
    local function paintBell()
        local q = quietEnd()
        bellIcon:SetDesaturated(not q)
        bellIcon:SetAlpha(q and 1 or 0.55)
    end
    bellBtn:SetScript("OnClick", function()
        local st = GuildOS.GroupToastState and GuildOS.GroupToastState()
        if not st then return end
        st.quietUntil = quietEnd() and 0 or (nowSec() + 3600)
        paintBell()
        if GameTooltip:IsOwned(bellBtn) then GameTooltip:ClearLines(); f.bellTip(GameTooltip); GameTooltip:Show() end
    end)
    f.bellTip = function(t)
        local q = quietEnd()
        t:AddLine(L["Group notices"], C.gold.r, C.gold.g, C.gold.b)
        if q then
            t:AddLine("Quiet until " .. date("%H:%M", q) .. ". Click to turn them back on.", 1, 1, 1, true)
        else
            t:AddLine("On. Click to quiet them (and their sound) for an hour.", 1, 1, 1, true)
        end
    end
    tip(bellBtn, f.bellTip)
    paintBell()

    -- Settings: a cog and its name in the header, so the tab bar keeps its room.
    local settingsBtn = UI:SetButtonVariant(UI:TitleBarButton(bar, "text", "OutlawOS Settings", 40, titleButtonH), "ghost")
    if settingsBtn.underline then settingsBtn.underline:Hide() end
    local cog = settingsBtn:CreateTexture(nil, "OVERLAY")
    cog:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\navicon_settings")
    cog:SetSize(18, 18); cog:SetPoint("LEFT", settingsBtn, "LEFT", 2, 0)
    if cog.SetDesaturated then cog:SetDesaturated(true) end
    cog:SetVertexColor(0.95, 0.78, 0.46)
    settingsBtn.cog = cog
    settingsBtn.label:ClearAllPoints(); settingsBtn.label:SetPoint("LEFT", settingsBtn, "LEFT", 24, 0)
    function settingsBtn:Fit(showLabel)
        self.label:SetShown(showLabel ~= false)
        self:SetWidth(showLabel == false and 24 or (math.ceil(self.label:GetStringWidth()) + 28))
    end
    settingsBtn:Fit()
    settingsBtn:SetScript("OnClick", function() f:SetActiveTab("settings", true) end)
    tip(settingsBtn, function(t)
        t:AddLine("OutlawOS Settings", C.gold.r, C.gold.g, C.gold.b)
        t:AddLine("Features, sounds, the window and more.", 1, 1, 1, true)
    end)
    f.settingsButton = settingsBtn
    f.bellButton = bellBtn

    local sync = text((GuildOS.Art and GuildOS.Art.Active()) and 13 or 10, "caption", C.label)
    sync:SetJustifyH("RIGHT")
    f.syncText = sync

    local meta = text((GuildOS.Art and GuildOS.Art.Active()) and 13 or 10, "caption", C.label)
    meta:SetJustifyH("LEFT")
    f.metaText = meta

    -- Officer+ online (Guild Master, Co-Guild Master, Officer, Raid Marshal): how many, and who.
    local OFFICER_RANKS = { ["Guild Master"] = true, ["Co-Guild Master"] = true, ["Officer"] = true, ["Raid Marshal"] = true }
    local function officersOnline()
        local n, names = 0, {}
        for i = 1, GetNumGuildMembers() or 0 do
            local name, rank, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
            if isOnline and rank and OFFICER_RANKS[rank] then
                n = n + 1
                names[#names + 1] = name and (name:match("^([^-]+)") or name) or "?"
            end
        end
        return n, names
    end

    -- Hover the guild line: the guild's renown (and what is nearest to earned) and the officers online.
    -- It forwards the drag, so the bar still moves the window from here.
    local metaHit = CreateFrame("Frame", nil, bar)
    metaHit:SetFrameLevel(bar:GetFrameLevel() + 2)
    metaHit:SetPoint("TOPLEFT", meta, "TOPLEFT", 0, 4)
    metaHit:SetPoint("BOTTOMRIGHT", meta, "BOTTOMRIGHT", 0, -4)
    metaHit:EnableMouse(true)
    metaHit:RegisterForDrag("LeftButton")
    metaHit:SetScript("OnDragStart", bar:GetScript("OnDragStart"))
    metaHit:SetScript("OnDragStop", bar:GetScript("OnDragStop"))
    metaHit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine((GetGuildInfo("player") or "OutlawOS"), C.gold.r, C.gold.g, C.gold.b)
        local A = GuildOS.Achievements
        local level, points = A and A:Renown()
        if level then
            local _, title = A:Insignia()
            GameTooltip:AddLine(string.format(L["renown %d"], level) .. (title and (" · " .. title) or ""), 1, 1, 1)
            if points and points > 0 then GameTooltip:AddLine(points .. " renown", 0.7, 0.7, 0.7) end
            local nxt = A:Next()
            if #nxt > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Closest to earned", 0.7, 0.7, 0.7)
                for i = 1, math.min(3, #nxt) do
                    GameTooltip:AddDoubleLine(nxt[i].title, nxt[i].current .. "/" .. nxt[i].target, 1, 1, 1, C.gold.r, C.gold.g, C.gold.b)
                end
            end
        end
        local n, names = officersOnline()
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(n .. " officer" .. (n == 1 and "" or "s") .. " online", C.ok.r, C.ok.g, C.ok.b)
        for i = 1, math.min(8, #names) do GameTooltip:AddLine(names[i], 0.85, 0.85, 0.85) end
        GameTooltip:Show()
    end)
    metaHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local summary = text((GuildOS.Art and GuildOS.Art.Active()) and 13 or 11, nil, C.text)
    summary:SetPoint("LEFT", wordmark, "RIGHT", 10, 0)
    summary:SetPoint("RIGHT", minimise, "LEFT", -6, 0)
    summary:SetJustifyH("LEFT")
    summary:Hide()
    f.summaryText = summary

    ------------------------------------------------------------------
    -- Tab rule, "»n" and the selector
    ------------------------------------------------------------------
    local rule = CreateFrame("Frame", nil, f)
    rule:SetHeight(RULE_H)
    local ruleLine = UI:CreateSeparator(rule)
    ruleLine:SetPoint("BOTTOMLEFT", sideL, 0)
    ruleLine:SetPoint("BOTTOMRIGHT", -sideR, 0)
    f.rule = rule
    if GuildOS.Art and GuildOS.Art.Active() then
        ruleLine:Hide()
        -- Canonical reference: the nav is one brass-railed navy strip under the title row.
        local navBase = rule:CreateTexture(nil, "BACKGROUND", nil, 0)
        navBase:SetTexture("Interface\\Buttons\\WHITE8x8")
        navBase:SetPoint("TOPLEFT", rule, "TOPLEFT", 0, 0)
        navBase:SetPoint("BOTTOMRIGHT", rule, "BOTTOMRIGHT", 0, -(PAD - 2))
        navBase:SetVertexColor(0.008, 0.067, 0.125, 1)
        -- The reference's nav sits inside a double gold frame.
        local navFrame = CreateFrame("Frame", nil, rule)
        navFrame:SetPoint("TOPLEFT", navBase, "TOPLEFT", 0, 0)
        navFrame:SetPoint("BOTTOMRIGHT", navBase, "BOTTOMRIGHT", 0, 0)
        -- The reference's nav tray: thick bronze rails along its top and foot (Media/nav_rail).
        for _, edge in ipairs({ "TOP", "BOTTOM" }) do
            local rail = navFrame:CreateTexture(nil, "OVERLAY", nil, 1)
            rail:SetTexture(GuildOS.Art.Tex("nav_rail"), "REPEAT", "CLAMP")
            if rail.SetHorizTile then rail:SetHorizTile(true) end
            rail:SetHeight(6)
            rail:SetPoint(edge .. "LEFT", navFrame, edge .. "LEFT", 0, edge == "TOP" and 2 or -2)
            rail:SetPoint(edge .. "RIGHT", navFrame, edge .. "RIGHT", 0, edge == "TOP" and 2 or -2)
        end
        local navStrip = rule:CreateTexture(nil, "BACKGROUND", nil, 1)
        navStrip:SetTexture(GuildOS.Art.Tex("nav_strip"))
        navStrip:SetHeight(OUTLAW_RULE_H - 2)
        navStrip:SetPoint("LEFT", rule, "LEFT", NAV_LEFT - 4, 0)
        navStrip:SetPoint("RIGHT", rule, "RIGHT", -(NAV_RIGHT - 4), 0)
        -- The reference's nav band is translucent over the tavern: its backdrop slice replaces the flat strip.
        local navSee = rule:CreateTexture(nil, "BACKGROUND", nil, 2)
        navSee:SetAllPoints(navBase)
        GuildOS.Art.BackdropSlice(navSee, rule)
        navSee:SetAlpha(0.18)   -- the reference's nav is a solid dark tray: only a hint of the tavern
        navStrip:Hide()
        -- The tabs sit in one framed dark bar, a thin gold line around it (the reference's tab tray).
        -- Drawn on the rule itself (not a frame of its own), so the tabs, its child frames, stay above it.
        local navBox = { parts = {} }
        local nbFill = rule:CreateTexture(nil, "BACKGROUND", nil, 4)
        nbFill:SetTexture("Interface\\Buttons\\WHITE8x8"); nbFill:SetVertexColor(0.016, 0.040, 0.075, 0.92)
        navBox.fill = nbFill
        navBox.parts[1] = nbFill
        for i = 1, 4 do
            local l = rule:CreateTexture(nil, "BACKGROUND", nil, 5)
            l:SetTexture("Interface\\Buttons\\WHITE8x8"); l:SetVertexColor(0.78, 0.60, 0.33, 0.85)
            navBox[i] = l
            navBox.parts[#navBox.parts + 1] = l
        end
        function navBox:Place(left, right, h)
            self.fill:ClearAllPoints(); self.fill:SetPoint("LEFT", rule, "LEFT", left, 0); self.fill:SetPoint("RIGHT", rule, "RIGHT", -right, 0); self.fill:SetHeight(h)
            self[1]:ClearAllPoints(); self[1]:SetPoint("TOPLEFT", self.fill, "TOPLEFT"); self[1]:SetPoint("TOPRIGHT", self.fill, "TOPRIGHT"); self[1]:SetHeight(1)
            self[2]:ClearAllPoints(); self[2]:SetPoint("BOTTOMLEFT", self.fill, "BOTTOMLEFT"); self[2]:SetPoint("BOTTOMRIGHT", self.fill, "BOTTOMRIGHT"); self[2]:SetHeight(1)
            self[3]:ClearAllPoints(); self[3]:SetPoint("TOPLEFT", self.fill, "TOPLEFT"); self[3]:SetPoint("BOTTOMLEFT", self.fill, "BOTTOMLEFT"); self[3]:SetWidth(1)
            self[4]:ClearAllPoints(); self[4]:SetPoint("TOPRIGHT", self.fill, "TOPRIGHT"); self[4]:SetPoint("BOTTOMRIGHT", self.fill, "BOTTOMRIGHT"); self[4]:SetWidth(1)
        end
        function navBox:SetShown(on) for _, t in ipairs(self.parts) do t:SetShown(on) end end
        f.navStrip, f.navBase, f.navBox = navStrip, navBase, navBox
    end

    for _, def in ipairs(tabFeatures()) do
        local tab = UI:CreateTab(rule, def.label, TAB_MIN_W, nil, GuildOS.Art and GuildOS.Art.TabIcon(def.id) or nil)
        tab.key = def.id
        tab:SetScript("OnClick", function() f:SetActiveTab(def.id, true) end)
        tab:Hide()
        f.tabs[#f.tabs + 1] = tab
    end

    local more = UI:SetButtonVariant(UI:CreateButton(rule, "", MORE_W, 22), "ghost")
    more:SetPoint("RIGHT", rule, "RIGHT", -RULE_PAD, 0)
    more:SetScript("OnClick", function(self) showTabMenu(f, self, f.overflow) end)
    more:Hide()
    f.more = more
    if GuildOS.Art and GuildOS.Art.Active() then
        -- The reference's nav ends in a gold chevron, always shown; it opens the same tab menu.
        local chev = more:CreateTexture(nil, "OVERLAY")
        chev:SetTexture(GuildOS.Art.Tex("chevron_gold"))
        chev:SetSize(16, 16)
        chev:SetPoint("CENTER", more, "CENTER", 0, 0)
        more.chevron = chev
    end

    local selector = UI:SetButtonVariant(UI:CreateButton(rule, "", 120, 22), "ghost")
    selector:SetPoint("LEFT", rule, "LEFT", RULE_PAD, 0)
    selector:SetScript("OnClick", function(self)
        local keys = {}
        for _, tab in ipairs(f.tabs) do
            if allowed(tab.key) then keys[#keys + 1] = tab.key end
        end
        UI:NarrowSort(keys, function(k) return k end)
        showTabMenu(f, self, keys)
    end)
    selector:Hide()
    f.selector = selector

    ------------------------------------------------------------------
    -- Content: one empty panel per tab
    ------------------------------------------------------------------
    local content = CreateFrame("Frame", nil, f)
    -- Clipping is the net under the ladder: a panel that has not learnt the
    -- narrow bands yet is cut at the window's edge instead of painting past it.
    if content.SetClipsChildren then content:SetClipsChildren(true) end
    f.content = content
    for _, def in ipairs(tabFeatures()) do
        local panel = CreateFrame("Frame", nil, content)
        panel:SetAllPoints(content)
        panel:Hide()
        panel.featureId = def.id
        f.tabPanels[def.id] = panel
    end

    -- Fit: the screens are designed for a window about this big (the default, full screen). A smaller
    -- window shrinks every tab as one piece, its text and icons with it, so nothing overlaps; a bigger
    -- one gives the tabs the real room. Below FIT_FLOOR the scale stops and the narrow bands take over.
    local FIT_W, FIT_H, FIT_MIN, FIT_FLOOR_W = 1400, 760, 0.55, 480
    local function fitPanels()
        local cw, ch = content:GetWidth(), content:GetHeight()
        if not cw or not ch or cw < 1 or ch < 1 then return end
        local sc = 1
        if cw >= FIT_FLOOR_W then sc = math.max(FIT_MIN, math.min(1, cw / FIT_W, ch / FIT_H)) end
        if f.fitScale == sc and f.fitW == cw and f.fitH == ch then return end
        f.fitScale, f.fitW, f.fitH = sc, cw, ch
        for _, panel in pairs(f.tabPanels) do
            panel:ClearAllPoints()
            if sc >= 0.999 then
                panel:SetScale(1)
                panel:SetAllPoints(content)
            else
                panel:SetScale(sc)
                panel:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
                panel:SetSize(cw / sc, ch / sc)
            end
        end
    end
    content:HookScript("OnSizeChanged", fitPanels)
    content:HookScript("OnShow", fitPanels)
    f.FitPanels = fitPanels

    ------------------------------------------------------------------
    -- Footer and grip
    ------------------------------------------------------------------
    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", 0, footLift)
    foot:SetPoint("BOTTOMRIGHT", 0, footLift)
    foot:SetHeight(footH())
    -- The outlaw window's edge art sits on a frame above this one: lift the footer over it so its plate shows whole.
    if GuildOS.Art and GuildOS.Art.Active() then foot:SetFrameLevel(foot:GetFrameLevel() + 40) end
    local footLine = UI:CreateSeparator(foot)
    footLine:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.6)   -- the Outlaw brass rule
    footLine:SetPoint("TOPLEFT", sideL, 0)
    footLine:SetPoint("TOPRIGHT", -sideR, 0)
    f.footer = foot
    -- EKO patch: the motto across the footer
    do
        local motto = UI:CreateText(foot, "Free by choice, bound by bond.", (GuildOS.Art and GuildOS.Art.Active()) and 12 or 10, C.gold.r, C.gold.g, C.gold.b)
        motto:SetPoint("CENTER", 0, (GuildOS.Art and GuildOS.Art.Active()) and 1 or -1)
        motto:SetAlpha(0.8)
        f.ekoMotto = motto
        if GuildOS.Art and GuildOS.Art.Active() then
            local plate = foot:CreateTexture(nil, "BACKGROUND")
            plate:SetTexture(GuildOS.Art.Tex("footer_plate"))
            plate:SetSize(520, 34)
            plate:SetPoint("CENTER", foot, "CENTER", 0, 0)
            -- The reference's motto: a gold serif on the plate.
            GuildOS.Art.SetSerif(motto, 16, "", "serif")
            motto:SetAlpha(1)
            f.ekoPlate = plate
            -- Gold scroll ends on each side of the plate, the right one mirrored.
            local sL = foot:CreateTexture(nil, "BACKGROUND")
            sL:SetTexture(GuildOS.Art.Tex("footer_scroll"))
            sL:SetSize(40, 40)
            sL:SetPoint("RIGHT", plate, "LEFT", 6, 0)
            local sR = foot:CreateTexture(nil, "BACKGROUND")
            sR:SetTexture(GuildOS.Art.Tex("footer_scroll"))
            sR:SetTexCoord(1, 0, 0, 1)
            sR:SetSize(40, 40)
            sR:SetPoint("LEFT", plate, "RIGHT", -6, 0)
            f.ekoScrolls = { sL, sR }
        end
    end

    -- WoW opens no browser: the Discord link puts the address in a read-only box over the links, selected
    -- for Ctrl+C, until it lets go (the Web tab's idiom).
    local siteBox = UI:CreateInput(foot, 230, 18)
    siteBox:SetFrameLevel(foot:GetFrameLevel() + 5)
    siteBox:SetPoint("LEFT", foot, "LEFT", FOOT_PAD - LINK_PAD, 0)
    siteBox:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    siteBox:HookScript("OnTextChanged", function(s)
        if s:GetText() ~= (discordLink()) then
            s:SetText((discordLink()))
            s:HighlightText()
        end
    end)
    siteBox:HookScript("OnEditFocusLost", function(s) s:Hide() end)
    siteBox:Hide()
    f.siteBox = siteBox
    local function showSite()
        siteBox:Show()
        siteBox:SetText((discordLink()))
        siteBox:HighlightText()
        siteBox:SetFocus()
        GuildOS:Print(L["Press Ctrl+A to select all, then Ctrl+C to copy"])
    end

    for _, item in ipairs(FOOTER) do
        local link = UI:SetButtonVariant(UI:CreateButton(foot, item.label, 40, 18), "ghost")
        link:SetWidth(math.ceil(link.label:GetStringWidth()) + 2 * LINK_PAD)
        link:SetScript("OnClick", item.run or showSite)
        -- Outlaw brass: the link and its underline rest in gold, and light up on hover as before.
        local function brass()
            link.label:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
            if link.underline then link.underline:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 1) end
        end
        brass()
        link:HookScript("OnLeave", brass)
        link:HookScript("OnShow", brass)
        link:Hide()
        f.footItems[item.key] = link
    end

    local version = foot:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(version, 10, "caption")
    version:SetShadowOffset(0, 0)
    version:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    version:SetAlpha(0.8)
    version:SetText("OutlawOS v" .. tostring(GuildOS.VERSION or ""))
    version:SetPoint("RIGHT", foot, "RIGHT", -(FOOT_PAD + GRIP), 0)   -- the grip keeps the corner
    f.versionText = version
    -- The reference's footer carries only the motto plate; the version shows on the update card.
    if GuildOS.Art and GuildOS.Art.Active() then version:Hide() end
    if version:IsShown() then   -- a small secret: seven clicks on the version number
        local vb = CreateFrame("Button", nil, foot)
        vb:SetAllPoints(version)
        vb:SetScript("OnClick", function() if GuildOS.Aux then GuildOS.Aux:Vx() end end)
    end

    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(GRIP, GRIP)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        pinTopLeft(f)
        f.sizingFrom = { f:GetWidth(), f:GetHeight() }
        f:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        f:Settle()
    end)
    f.grip = grip

    ------------------------------------------------------------------
    -- Tabs
    ------------------------------------------------------------------

    -- Open a tab, building its panel the first time. `byUser` remembers it
    -- across /reload; the switch to Now under 520px is not remembered.
    function f:SetActiveTab(key, byUser)
        local def = UI:GetFeature(key)
        local panel = self.tabPanels[key]
        if not (panel and allowed(key)) then return false end
        -- A panel that raised while building is half-built, so it stays
        -- refused until /reload instead of opening empty.
        if not panel.built then
            panel.built = true
            panel.buildFailed = not GuildOS:RunStartup("Tab:" .. key, nil, def.build, panel, self)
        end
        if panel.buildFailed then
            GuildOS:Print(string.format(L["%s could not start on this client. Type /outlawos errors for details."], def.label))
            return false
        end
        self.activeTab = key
        if byUser then
            store().tab = key
            self.beforeWatch = nil
        end
        for _, tab in ipairs(self.tabs) do tab:SetActive(tab.key == key) end
        for k, p in pairs(self.tabPanels) do p:SetShown(k == key) end
        self:LayoutTabs()
        return true
    end

    -- Re-check which tabs may show (rank, loot system, alliance, Settings
    -- toggles and start-up failures all change it without a reload) and fall
    -- back to Now when the open tab is no longer allowed.
    function f:UpdateTabVisibility()
        if not (self.activeTab and allowed(self.activeTab)) then
            local panel = self.activeTab and self.tabPanels[self.activeTab]
            if panel then panel:Hide() end
            self.activeTab = nil
            -- Not to a Now tab that failed to build: this runs on every group
            -- change, and the refusal would print each time.
            local home = self.tabPanels[HOME]
            -- a narrowed character may not see Now: fall back to its first tab instead
            local fallback = HOME
            if not UI:NarrowAllows(HOME) then
                local first = tabFeatures()[1]
                fallback = first and first.id or HOME
            end
            if not (home and home.buildFailed) then self:SetActiveTab(fallback) end
        end
        self:LayoutTabs()
    end

    function f:LayoutTabs(w)
        w = w or self:GetWidth() or 0
        local shown = {}
        for _, tab in ipairs(self.tabs) do
            tab:Hide()
            -- Settings lives in the header (the cog), not on the bar.
            if allowed(tab.key) and tab.key ~= "settings" then shown[#shown + 1] = tab end
        end
        UI:NarrowSort(shown, function(t) return t.key end)
        self.overflow = {}
        more:Hide()
        selector:SetShown(self.band == "watch")
        if self.band == "watch" then
            local def = UI:GetFeature(self.activeTab)
            selector.label:SetText((def and def.label or "") .. " " .. RAQUO)
            selector:SetWidth(math.ceil(selector.label:GetStringWidth()) + 16)
            return
        end
        if self.band == "bar" then return end

        local artTabs = GuildOS.Art and GuildOS.Art.Active()
        local navL = (artTabs and self.navWide) and NAV_LEFT or RULE_PAD
        local navR = (artTabs and self.navWide) and NAV_RIGHT or RULE_PAD
        if self.navStrip then
            self.navStrip:ClearAllPoints()
            self.navStrip:SetHeight(OUTLAW_RULE_H - 2)
            self.navStrip:SetPoint("LEFT", rule, "LEFT", navL - 4, 0)
            self.navStrip:SetPoint("RIGHT", rule, "RIGHT", -(navR - 4), 0)
        end
        if self.navBox then
            self.navBox:Place(navL - 6, navR - 6, OUTLAW_RULE_H - 8)
            self.navBox:SetShown(artTabs and self.navWide and true or false)
        end
        local tabGap = artTabs and 0 or TAB_GAP
        local tabMin = artTabs and 66 or TAB_MIN_W
        local tabPad = artTabs and 26 or TAB_TEXT_PAD
        local widths, active = {}, nil
        local function measure(tab)
            -- Measure the unbounded string, not its currently constrained FontString width, or long names
            -- such as Gilded Feather and Inner Circle are assigned a width that makes them wrap.
            return math.ceil(tab.label.GetUnboundedStringWidth and tab.label:GetUnboundedStringWidth() or tab.label:GetStringWidth())
        end
        if artTabs then
            -- Every tab stays on the bar: the font and the icons shrink, step by step, until they all fit.
            -- { font, icon, icon inset, label inset, right pad, smallest tab }
            local STEPS = {
                { 14, 20, 9, 33, 5, 66 }, { 13, 18, 8, 30, 5, 58 }, { 12, 16, 7, 27, 5, 50 },
                { 11, 14, 6, 24, 4, 44 }, { 10, 12, 5, 21, 4, 38 }, { 10, 0, 0, 7, 4, 30 }, { 9, 0, 0, 6, 3, 26 },
            }
            local room = w - navL - navR
            local chosen
            for _, st in ipairs(STEPS) do
                local total = 0
                for i, tab in ipairs(shown) do
                    GuildOS.Art.RefFont(tab.label, st[1])
                    local pad = tab.artIcon and (st[4] + st[5]) or 16   -- a tab with no icon centres its label
                    widths[i] = math.max(st[6], measure(tab) + pad)
                    total = total + widths[i]
                end
                chosen = st
                if total <= room then break end
            end
            for _, tab in ipairs(shown) do
                tab.navFontSize = chosen[1]
                if tab.artIcon then
                    tab.artIcon:SetShown(chosen[2] > 0)
                    if chosen[2] > 0 then
                        tab.artIcon:SetSize(chosen[2], chosen[2])
                        tab.artIcon:ClearAllPoints(); tab.artIcon:SetPoint("LEFT", tab, "LEFT", chosen[3], 0)
                    end
                    tab.label:ClearAllPoints()
                    tab.label:SetPoint("LEFT", tab, "LEFT", chosen[4], 0)
                    tab.label:SetPoint("RIGHT", tab, "RIGHT", -chosen[5], 0)
                end
            end
            for i, tab in ipairs(shown) do if tab.key == self.activeTab then active = i end end
        else
            for i, tab in ipairs(shown) do
                widths[i] = math.max(tabMin, measure(tab) + tabPad)
                if tab.key == self.activeTab then active = i end
            end
        end
        local visible, hidden = UI:FitTabs(widths, w - navL - navR, tabGap, MORE_W, active)
        local x, placed = navL, {}
        for _, i in ipairs(visible) do
            local tab = shown[i]
            tab:ClearAllPoints()
            tab:SetPoint("LEFT", rule, "LEFT", x, 0)
            tab:SetWidth(widths[i])
            tab:Show()
            x = x + widths[i] + tabGap
            placed[i] = true
        end
        for i, tab in ipairs(shown) do
            if not placed[i] then self.overflow[#self.overflow + 1] = tab.key end
        end
        if hidden > 0 then
            more.label:SetText(more.chevron and "" or (RAQUO .. hidden))
            more:ClearAllPoints()
            more:SetPoint("RIGHT", rule, "RIGHT", -(navR + 2), 0)
            more:Show()
        end
        -- 1.51.30: the chevron shows only when tabs are left over (it used to follow the last tab always).
    end

    -- The links from the left, their text FOOT_PAD in; the version and the grip keep the right.
    function f:LayoutFooter(w)
        w = w or self:GetWidth() or 0
        local spec = {}
        for _, item in ipairs(FOOTER) do
            local link = self.footItems[item.key]
            link:Hide()
            -- Measured now, with the skin's font applied: at creation the text can be narrower than it
            -- ends up, and the links then ran into each other ("/outlawos helpBlizzard").
            link:SetWidth(math.ceil(link.label:GetStringWidth()) + 2 * LINK_PAD)
            spec[#spec + 1] = { key = item.key, min = link:GetWidth(), weight = 0, priority = item.priority }
        end
        local room = w - 2 * FOOT_PAD + LINK_PAD - GRIP - math.ceil(version:GetStringWidth()) - FOOT_GAP
        for _, col in ipairs(UI:ResolveColumns(spec, room, FOOT_GAP)) do
            -- The reference's footer carries only the motto plate: no link row in the Outlaw art.
            if col.shown and not (GuildOS.Art and GuildOS.Art.Active()) then
                local link = self.footItems[col.key]
                link:ClearAllPoints()
                link:SetPoint("LEFT", foot, "LEFT", FOOT_PAD - LINK_PAD + col.x, 0)
                link:Show()
            end
        end
    end

    -- Between the wordmark and the minimise button (#377). The meta line never goes; as the window
    -- narrows the sync time goes first, then Search, then Sync, so nothing runs under the minimise
    -- button at any width. Folded to the bar only the three numbers stay, as before: buttons that
    -- came and went with the countdown's width would jump on every tick.
    ------------------------------------------------------------------
    -- Outlaw header (canonical reference): wordmark | guild | green dot Online | officer icon Officers
    -- on the left, and one brass pill on the right holding Sync: <time>, Discord, minimise and close.
    -- Presentation only: the same Sync, Discord, Search and bell handlers, the same tooltips and data.
    ------------------------------------------------------------------
    local ART = GuildOS.Art and GuildOS.Art.Active()
    local MEDIA_DIR = "Interface\\AddOns\\OutlawOS\\Media\\"
    local function serif(fs, size)
        if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game") then
            GuildOS:ApplyFont(fs, size); return
        end
        if fs:SetFont("Fonts\\FRIZQT__.TTF", size, "") == false then GuildOS:ApplyFont(fs, size, "wordmark") end
    end
    local hdr = {}
    if ART then
        hdr.pill = bar:CreateTexture(nil, "ARTWORK", nil, 1)
        hdr.pill:SetTexture(MEDIA_DIR .. "header_pill.tga")
        hdr.pill:SetHeight(38)
        hdr.pill:Hide()
        local function fs(size)
            local t = bar:CreateFontString(nil, "OVERLAY")
            -- The header's guild, online and officer text is the reference's lighter sans.
            GuildOS.Art.RefFont(t, size)
            t:SetShadowOffset(1, -1); t:SetShadowColor(0, 0, 0, 0.8)
            t:SetTextColor(0.906, 0.863, 0.773)   -- warm ivory #E7DCC5
            t:SetWordWrap(false); t:Hide()
            return t
        end
        local function line()
            local l = bar:CreateTexture(nil, "ARTWORK", nil, 2)
            l:SetTexture("Interface\\Buttons\\WHITE8x8")
            l:SetSize(1, 26); l:SetVertexColor(0.46, 0.36, 0.22, 0.65); l:Hide()
            return l
        end
        hdr.guild, hdr.online, hdr.officers = fs(15), fs(15), fs(15)
        hdr.l1, hdr.l2, hdr.l3 = line(), line(), line()
        hdr.dot = bar:CreateTexture(nil, "ARTWORK", nil, 3)
        hdr.dot:SetTexture(MEDIA_DIR .. "status_ok.tga"); hdr.dot:SetSize(14, 14); hdr.dot:Hide()
        hdr.offIcon = bar:CreateTexture(nil, "ARTWORK", nil, 3)
        hdr.offIcon:SetTexture(MEDIA_DIR .. "icon_mychar.tga"); hdr.offIcon:SetSize(20, 20); hdr.offIcon:Hide()
        -- Sync: a status ring and the "Sync: Just now" caption, still the full-sync button.
        hdr.ring = syncBtn:CreateTexture(nil, "OVERLAY")
        hdr.ring:SetTexture(MEDIA_DIR .. "status_ok.tga"); hdr.ring:SetSize(18, 18)
        hdr.ring:SetPoint("LEFT", syncBtn, "LEFT", 4, 0); hdr.ring:Hide()
        hdr.dcIcon = discordBtn:CreateTexture(nil, "OVERLAY")
        hdr.dcIcon:SetTexture(MEDIA_DIR .. "discord_logo.tga"); hdr.dcIcon:SetSize(24, 24)
        hdr.dcIcon:SetPoint("LEFT", discordBtn, "LEFT", 4, 0); hdr.dcIcon:Hide()
        -- Search and the bell stay (they are features), as quiet icons beside the pill.
        hdr.searchIcon = searchBtn:CreateTexture(nil, "OVERLAY")
        hdr.searchIcon:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); hdr.searchIcon:SetSize(18, 18)
        hdr.searchIcon:SetPoint("CENTER"); hdr.searchIcon:SetVertexColor(0.89, 0.74, 0.47); hdr.searchIcon:Hide()
    end
    local function syncCaption()
        local last = GuildOS.UI.Agora:LastSync()
        return last and ("Sync: " .. GuildOS:TimeAgo(last)) or "Not synced yet"
    end
    local function cap(s) return (s:gsub("^(%S+ )(%l)", function(a, b) return a .. b:upper() end)) end
    -- wide = the full-width Outlaw header; otherwise the original title row (narrow windows keep it).
    local function applyHeaderMode(wide)
        if not ART then return end
        for _, k in ipairs({ "pill", "guild", "online", "officers", "l1", "l2", "l3", "dot", "offIcon",
                             "ring", "dcIcon", "searchIcon" }) do hdr[k]:SetShown(wide) end
        if wide then
            meta:Hide(); sync:Hide(); needsBtn:Hide(); evBtn:Hide()
            GuildOS.Art.SetSerif(wordmark, 29, "", "capsBold")
            -- A soft gold glow behind the wordmark, as in the reference.
            -- The reference's wordmark: a pale, warm gold with a soft dark shadow, not a gold glow.
            wordmark:SetTextColor(0.94, 0.80, 0.55)
            wordmark:SetShadowColor(0, 0, 0, 0.85)
            wordmark:SetShadowOffset(2, -2)
            wordmark:SetText("OUTLAWOS")
            -- Sync and Discord become flat captions inside the pill; Search becomes an icon.
            for _, b in ipairs({ syncBtn, discordBtn, searchBtn }) do
                b.baseBorder = nil; if b.underline then b.underline:Hide() end
                UI:_ButtonState(b, "rest")
            end
            GuildOS.Art.RefFont(syncBtn.label, 14); GuildOS.Art.RefFont(discordBtn.label, 14)
            syncBtn.label:SetTextColor(0.906, 0.863, 0.773); discordBtn.label:SetTextColor(0.906, 0.863, 0.773)
            syncBtn.label:ClearAllPoints(); syncBtn.label:SetPoint("LEFT", syncBtn, "LEFT", 28, 0)
            discordBtn.label:ClearAllPoints(); discordBtn.label:SetPoint("LEFT", discordBtn, "LEFT", 30, 0)
            searchBtn.label:SetText("")
            GuildOS.Art.RefFont(settingsBtn.label, 14)
            settingsBtn.label:SetTextColor(0.906, 0.863, 0.773)
            settingsBtn:Fit()
        else
            GuildOS:ApplyFont(wordmark, 36, "wordmark")
            syncBtn.label:SetText(L["Sync"]); discordBtn.label:SetText("Discord")
            syncBtn.label:ClearAllPoints(); syncBtn.label:SetPoint("CENTER")
            discordBtn.label:ClearAllPoints(); discordBtn.label:SetPoint("CENTER")
            searchBtn.label:SetText(L["Search"])
            GuildOS:ApplyFont(syncBtn.label, 13, "caption"); GuildOS:ApplyFont(discordBtn.label, 13, "caption")
            for _, b in ipairs({ syncBtn, discordBtn, searchBtn }) do
                b.baseBorder = C.lineHi; UI:_ButtonState(b, "rest")
                b:SetWidth(math.max(40, math.ceil(b.label:GetStringWidth()) + 16))
            end
            GuildOS:ApplyFont(settingsBtn.label, 13, "caption")
            settingsBtn:Fit()
            if bar.placeCandle then bar.candleWide = false; bar.artCandle:Show(); bar.placeCandle(bar:GetWidth()) end
        end
        if bar.artPlank then bar.artPlank:SetShown(not wide) end
    end

    local TITLE_ITEMS = {
        { key = "meta",   frame = meta,      priority = 100, required = true, weight = 1 },
        { key = "needs",  frame = needsBtn,  priority = 90 },
        { key = "event",  frame = evBtn,     priority = 65 },
        { key = "time",   frame = sync,      priority = 40,  text = true },
        { key = "discord", frame = discordBtn, priority = 35 },
        { key = "bell",   frame = bellBtn,   priority = 50 },
        { key = "search", frame = searchBtn, priority = 60 },
        { key = "sync",   frame = syncBtn,   priority = 80 },
        { key = "settings", frame = settingsBtn, priority = 95 },
    }
    function f:LayoutTitle(w)
        w = w or self:GetWidth() or 0
        local isBar = self.band == "bar"
        summary:SetShown(isBar)
        local wide = ART and self.navWide and not isBar and true or false
        if hdr.wideApplied ~= wide then hdr.wideApplied = wide; applyHeaderMode(wide) end
        if isBar then
            for _, item in ipairs(TITLE_ITEMS) do item.frame:Hide() end
            if ART then applyHeaderMode(false); hdr.wideApplied = false end
            return
        end
        if wide then
            local C2 = GuildOS.Colors
            wordmark:ClearAllPoints(); wordmark:SetPoint("LEFT", bar, "LEFT", wordX(), 0)
            -- right side: close, minimise, Discord, Sync inside the pill
            minimise:ClearAllPoints(); minimise:SetPoint("RIGHT", close, "LEFT", -10, 0)
            close.x:SetTextColor(C2.gold.r, C2.gold.g, C2.gold.b); minimise.x:SetTextColor(C2.gold.r, C2.gold.g, C2.gold.b)
            serif(close.x, 22); serif(minimise.x, 22)
            close:SetSize(26, 26); minimise:SetSize(26, 26)
            discordBtn:SetHeight(32); syncBtn:SetHeight(32)
            discordBtn:SetWidth(math.ceil(discordBtn.label:GetStringWidth()) + 40)
            discordBtn:ClearAllPoints(); discordBtn:SetPoint("RIGHT", minimise, "LEFT", -16, 0); discordBtn:Show()
            syncBtn.label:SetText(syncCaption())
            syncBtn:SetWidth(math.ceil(syncBtn.label:GetStringWidth()) + 38)
            syncBtn:ClearAllPoints(); syncBtn:SetPoint("RIGHT", discordBtn, "LEFT", -6, 0); syncBtn:Show()
            local r, g, b = sync:GetTextColor()
            hdr.ring:SetVertexColor(r or 1, g or 1, b or 1)
            hdr.pill:ClearAllPoints()
            hdr.pill:SetPoint("RIGHT", bar, "RIGHT", -20, 0)
            hdr.pill:SetPoint("LEFT", syncBtn, "LEFT", -14, 0)
            -- the pill's left edge decides what else fits on the right: bell and Search, then the candle
            local pillLeft = w - 20 - (syncBtn:GetWidth() + 6 + discordBtn:GetWidth() + 16 + minimise:GetWidth() + 10 + close:GetWidth() + 30)
            local roomRight = pillLeft - 14
            local x0 = wordX() + math.ceil(wordmark:GetStringWidth()) + 18
            -- left side pieces, dropping officers, then online, when the row runs out of room
            hdr.guild:SetText(GetGuildInfo("player") or "OutlawOS")
            local A = UI.Agora
            hdr.online:SetText(A:RosterLoading() and DASH or cap(string.format(L["%d online"], A:OnlineCount())))
            local offs = officersOnline()
            local showOff = offs > 0 and not A:RosterLoading()
            hdr.officers:SetText(offs .. " Officer" .. (offs == 1 and "" or "s"))
            local gW, oW, fW = math.ceil(hdr.guild:GetStringWidth()), math.ceil(hdr.online:GetStringWidth()) + 22,
                math.ceil(hdr.officers:GetStringWidth()) + 28
            settingsBtn:Fit()
            local setW = settingsBtn:GetWidth() + 14
            local iconsW = 64 + 56 + setW   -- bell + Search + candle + Settings
            local avail = roomRight - x0 - iconsW
            local showOnline, showOfficers = true, showOff
            if gW + 36 + oW + (showOff and fW + 24 or 0) > avail then showOfficers = false end
            if gW + 36 + oW > avail then showOnline = false end
            local gAvail = math.max(60, avail - 30)
            hdr.l1:ClearAllPoints(); hdr.l1:SetPoint("LEFT", bar, "LEFT", x0, 0)
            hdr.guild:ClearAllPoints(); hdr.guild:SetPoint("LEFT", bar, "LEFT", x0 + 16, 0)
            hdr.guild:SetWidth(math.min(gW, gAvail))
            local cx = x0 + 16 + math.min(gW, gAvail) + 16
            hdr.l2:SetShown(showOnline); hdr.dot:SetShown(showOnline); hdr.online:SetShown(showOnline)
            hdr.l2:ClearAllPoints(); hdr.l2:SetPoint("LEFT", bar, "LEFT", cx, 0)
            hdr.dot:ClearAllPoints(); hdr.dot:SetPoint("LEFT", bar, "LEFT", cx + 16, 0)
            hdr.online:ClearAllPoints(); hdr.online:SetPoint("LEFT", bar, "LEFT", cx + 36, 0)
            local ox = cx + 36 + oW - 22 + 16
            hdr.l3:SetShown(showOnline and showOfficers); hdr.offIcon:SetShown(showOnline and showOfficers)
            hdr.officers:SetShown(showOnline and showOfficers)
            hdr.l3:ClearAllPoints(); hdr.l3:SetPoint("LEFT", bar, "LEFT", ox, 0)
            hdr.offIcon:ClearAllPoints(); hdr.offIcon:SetPoint("LEFT", bar, "LEFT", ox + 16, 0)
            hdr.officers:ClearAllPoints(); hdr.officers:SetPoint("LEFT", bar, "LEFT", ox + 42, 0)
            hdr.l1:SetShown(true)
            -- the guild-line tooltip (renown, officers) now covers the whole status line
            metaHit:ClearAllPoints()
            metaHit:SetPoint("TOPLEFT", bar, "TOPLEFT", x0 + 12, -14)
            local lastRight = (showOnline and showOfficers) and hdr.officers or (showOnline and hdr.online) or hdr.guild
            metaHit:SetPoint("BOTTOMRIGHT", lastRight, "BOTTOMRIGHT", 6, -14)
            -- Search and the bell: quiet icons just left of the pill; the candle stands beyond them
            local fits = roomRight - x0 > 260 + setW
            for _, b in ipairs({ bellBtn, searchBtn }) do b:SetShown(fits) end
            hdr.searchIcon:SetShown(fits)
            if fits then
                bellBtn:SetSize(26, 26); searchBtn:SetSize(26, 26)
                bellBtn:ClearAllPoints(); bellBtn:SetPoint("RIGHT", hdr.pill, "LEFT", -8, 0)
                searchBtn:ClearAllPoints(); searchBtn:SetPoint("RIGHT", bellBtn, "LEFT", -4, 0)
            end
            -- Settings always stays; on a tight header it keeps only its cog.
            settingsBtn:Fit(roomRight - x0 > 200 + setW)
            settingsBtn:SetHeight(28)
            settingsBtn:ClearAllPoints()
            if fits then settingsBtn:SetPoint("RIGHT", searchBtn, "LEFT", -12, 0)
            else settingsBtn:SetPoint("RIGHT", hdr.pill, "LEFT", -10, 0) end
            settingsBtn:Show()
            local usedR = (fits and 64 or 0) + settingsBtn:GetWidth() + 12
            if bar.artCandle then
                bar.candleWide = true
                bar.artCandle:ClearAllPoints()
                bar.artCandle:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", pillLeft - usedR - 24, 0)
                bar.artCandle:SetShown(roomRight - x0 > 320 + setW)
            end
            -- a running festival's countdown, right of the status line, where it fits
            if GuildOS.Ambience and GuildOS.Ambience.TitleChip then
                local before = (bar.artCandle and bar.artCandle:IsShown()) and bar.artCandle or settingsBtn
                pcall(GuildOS.Ambience.TitleChip, GuildOS.Ambience, bar, lastRight, before)
            end
            return
        end
        wordmark:ClearAllPoints()
        wordmark:SetPoint("LEFT", wordX(), 0)
        local titleGap = (GuildOS.Art and GuildOS.Art.Active()) and 12 or TITLE_GAP
        local metaMin = (GuildOS.Art and GuildOS.Art.Active()) and 340 or META_MIN
        local left = wordX() + math.ceil(wordmark:GetStringWidth()) + 10
        local right = CLOSE_X + close:GetWidth() + 2 + minimise:GetWidth() + titleGap
        -- Items with nothing to say (no event, nothing needing me) take no room and stay hidden.
        local active = {}
        for _, item in ipairs(TITLE_ITEMS) do
            local on = true
            if item.key == "needs" then on = item.frame.hasNeeds == true
            elseif item.key == "event" then on = f.hasNextEvent == true end
            if on then active[#active + 1] = item else item.frame:Hide() end
        end
        local spec = {}
        for i, item in ipairs(active) do
            local min = (item.key == "meta" and metaMin)
                or (item.text and math.ceil(item.frame:GetStringWidth())) or item.frame:GetWidth()
            spec[i] = { key = item.key, min = min, weight = item.weight or 0, priority = item.priority,
                        required = item.required }
        end
        -- Shown or not, never hidden and shown again: this runs on the 10s tick and every roster update,
        -- and a button hidden mid-press loses its click (#377).
        for i, col in ipairs(UI:ResolveColumns(spec, w - left - right, titleGap)) do
            local item = active[i]
            item.frame:SetShown(col.shown)
            if col.shown then
                item.frame:ClearAllPoints()
                item.frame:SetPoint("LEFT", bar, "LEFT", left + col.x, 0)
                if item.key == "meta" or item.text then item.frame:SetWidth(col.w) end
            end
        end
    end

    -- Guarded: it runs on every show and roster update, and reads modules
    -- that may not have started.
    function f:RefreshTitle()
        GuildOS:SafeCall(function()
            local A = UI.Agora
            local online = A:RosterLoading() and DASH or string.format(L["%d online"], A:OnlineCount())
            local level = GuildOS.Achievements and GuildOS.Achievements:Renown()
            local badge = level and GuildOS.Achievements:Insignia()
            local renown = level and (DOT .. (badge and ("|T" .. badge .. ":14:14|t ") or "")
                .. string.format(L["renown %d"], level)) or ""
            local offs = officersOnline()
            local officers = (offs > 0 and not A:RosterLoading()) and (DOT .. offs .. " officer" .. (offs == 1 and "" or "s")) or ""
            meta:SetText((GetGuildInfo("player") or "OutlawOS") .. DOT .. online .. officers .. renown)
            local last = A:LastSync()
            sync:SetText(last and string.format(L["sync %s"], GuildOS:TimeAgo(last)) or L["not synced yet"])
            -- Fresh sync green, ageing amber, stale or never red.
            local age = last and (nowSec() - last)
            local sc = (not last and C.danger) or (age <= 900 and C.ok) or (age <= 7200 and C.label)
                or (age <= 43200 and C.warn) or C.danger
            sync:SetTextColor(sc.r, sc.g, sc.b)
            -- What needs me, the walk done at most once a minute.
            if GetTime() - needsAt > 60 then needsAt = GetTime(); needsList = A:NeedsMe() or {} end
            if #needsList > 0 then
                setCaption(needsBtn, "\226\128\162 " .. #needsList)   -- a gold dot and the count
            end
            needsBtn.hasNeeds = #needsList > 0
            -- The next event and when.
            local cal = GuildOS.Calendar
            nextEv = nil
            if cal and cal.GetUpcoming and GuildOS.db and GuildOS.db.calendar then nextEv = cal:GetUpcoming(false)[1] end
            if nextEv then
                local title = GuildOS.SanitizeUserText and GuildOS:SanitizeUserText(nextEv.title or "?") or (nextEv.title or "?")
                if GuildOS:Utf8Len(title) > 28 then title = GuildOS:Utf8Head(title, 27) .. "..." end
                setCaption(evBtn, title .. DOT .. A.Short((nextEv.when or 0) - nowSec()))
            end
            self.hasNextEvent = nextEv ~= nil
            paintBell()
            -- The three numbers walk the officer work, so only while they show.
            if self.band == "bar" then summary:SetText(A:BarText()) end
            if self.barArtOn and self.PaintBarArt then self:PaintBarArt() end
            self:LayoutTitle()   -- the sync time's width changes with its text (#377)
        end)
    end

    ------------------------------------------------------------------
    -- The ladder
    ------------------------------------------------------------------

    -- The minimise button, and the way back out of the bar: folded (or in the
    -- bar band) it restores the size the window had, otherwise it folds to the
    -- bar. The saved fold decides, since the band is unknown until the first
    -- layout after /reload.
    function f:ToggleCollapsed()
        local g = store()
        pinTopLeft(self)
        if g.collapsed or self.band == "bar" then
            g.collapsed = nil
            -- Wide enough that the content area clears the bar band.
            self:SetSize(math.max(g.restoreW or DEFAULT_W,
                bandMin("watch") + UI.LADDER_HYSTERESIS + 2 * PAD_NARROW), g.restoreH or DEFAULT_H)
        else
            g.collapsed = true
            g.restoreW, g.restoreH = round(self:GetWidth()), round(self:GetHeight())
            self:SetSize((GuildOS.Art and GuildOS.Art.Active()) and BAR_ART_W or MIN_W, barH())
        end
        UI:SaveWindowGeometry(self)
        -- Laid out now: a hidden frame is not sure to get OnSizeChanged.
        self:Layout(self:GetWidth())
    end

    -- After the grip lets go. The bar band is one 28px line, so a window
    -- dragged into it folds to that line, and one dragged back out gets the
    -- height it had before.
    function f:Settle()
        local g = store()
        pinTopLeft(self)
        local band = UI:ResolveBand(contentWidth(self:GetWidth()), self.band)
        if band == "bar" then
            if not g.collapsed then
                local from = self.sizingFrom
                g.collapsed = true
                g.restoreW = from and round(from[1]) or DEFAULT_W
                g.restoreH = from and round(from[2]) or DEFAULT_H
            end
            self:SetHeight(barH())
        elseif g.collapsed then
            g.collapsed = nil
            self:SetHeight(g.restoreH or DEFAULT_H)
        end
        self.sizingFrom = nil
        UI:SaveWindowGeometry(self)
    end

    -- The folded bar in the Outlaw look, drawn from art cut to the reference (Media/mb_left, mb_mid, mb_right
    -- and the three number icons): the crest and wordmark, online, time to the next raid and what needs me,
    -- then the + and x squares. The window's own title bar and frame are only made invisible: the bar still
    -- drags the window, and the real minimise and close buttons sit over the drawn squares.
    local MB = "Interface\\AddOns\\OutlawOS\\Media\\"
    local LEFT_U, RIGHT_U, LEFT_R, RIGHT_R = 437 / 512, 225 / 256, 437 / 128, 225 / 128
    function f:BuildBarArt()
        local o = CreateFrame("Frame", nil, self)
        o:SetAllPoints(self); o:EnableMouse(false); o:Hide()
        o.left = o:CreateTexture(nil, "ARTWORK"); o.left:SetTexture(MB .. "mb_left"); o.left:SetTexCoord(0, LEFT_U, 0, 1)
        o.right = o:CreateTexture(nil, "ARTWORK"); o.right:SetTexture(MB .. "mb_right"); o.right:SetTexCoord(0, RIGHT_U, 0, 1)
        o.mid = o:CreateTexture(nil, "ARTWORK"); o.mid:SetTexture(MB .. "mb_mid")
        o.left:SetPoint("TOPLEFT"); o.left:SetPoint("BOTTOMLEFT")
        o.right:SetPoint("TOPRIGHT"); o.right:SetPoint("BOTTOMRIGHT")
        o.mid:SetPoint("TOPLEFT", o.left, "TOPRIGHT"); o.mid:SetPoint("BOTTOMRIGHT", o.right, "BOTTOMLEFT")
        local function num()
            local fs = o:CreateFontString(nil, "OVERLAY")
            if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(fs, 17, "", "serif") else GuildOS:ApplyFont(fs, 14) end
            fs:SetTextColor(0.95, 0.92, 0.86); fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9); fs:SetWordWrap(false)
            return fs
        end
        local function ic(name, size)
            local t = o:CreateTexture(nil, "OVERLAY"); t:SetTexture(MB .. name); t:SetSize(size, size)
            return t
        end
        o.icOnline, o.icClock, o.icAlert = ic("mb_online", 15), ic("mb_clock", 20), ic("mb_alert", 20)
        o.dot1, o.dot2 = ic("mb_dot", 6), ic("mb_dot", 6)
        o.nOnline, o.nRaid, o.nNeeds = num(), num(), num()
        -- Hover glow over the drawn + and x squares while the real buttons under the mouse are hovered.
        local function glow()
            local g = o:CreateTexture(nil, "OVERLAY", nil, 2); g:SetColorTexture(1, 0.9, 0.6, 0.14); g:Hide()
            return g
        end
        o.glowMin, o.glowClose = glow(), glow()
        minimise:HookScript("OnEnter", function() if self.barArtOn then o.glowMin:Show() end end)
        minimise:HookScript("OnLeave", function() o.glowMin:Hide() end)
        close:HookScript("OnEnter", function() if self.barArtOn then o.glowClose:Show() end end)
        close:HookScript("OnLeave", function() o.glowClose:Hide() end)
        -- What the three numbers are, on hover; it passes a drag on to the bar.
        local hit = CreateFrame("Frame", nil, self)
        hit:EnableMouse(true); hit:RegisterForDrag("LeftButton"); hit:Hide()
        hit:SetScript("OnDragStart", bar:GetScript("OnDragStart")); hit:SetScript("OnDragStop", bar:GetScript("OnDragStop"))
        hit:SetScript("OnEnter", function(h)
            GameTooltip:SetOwner(h, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("OutlawOS", 0.98, 0.82, 0.45)
            GameTooltip:AddLine("Green: guild members online.", 1, 1, 1)
            GameTooltip:AddLine("Clock: time to the next raid on the calendar (a dash when none is set).", 1, 1, 1, true)
            GameTooltip:AddLine("Gold: things that need you, like an unanswered raid or trials to review.", 1, 1, 1, true)
            GameTooltip:AddLine("Click + to open the window again.", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        o.hit = hit
        self.barArtFrame = o
        return o
    end

    function f:PaintBarArt()
        local o = self.barArtFrame
        if not o then return end
        local A = UI.Agora
        local loading = A and A.RosterLoading and A:RosterLoading()
        local online = (not A or loading) and DASH or tostring(A:OnlineCount())
        local raid = A and A.NextRaid and A:NextRaid()
        local raidIn = raid and A.Short((raid.when or 0) - nowSec()) or DASH
        local needs = (A and A.NeedsMe and not loading) and #(A:NeedsMe() or {}) or 0
        o.nOnline:SetText(online); o.nRaid:SetText(raidIn)
        o.nNeeds:SetText(loading and DASH or tostring(needs))
        if needs > 0 then o.nNeeds:SetTextColor(0.98, 0.82, 0.45) else o.nNeeds:SetTextColor(0.95, 0.92, 0.86) end
        o.icAlert:SetDesaturated(needs == 0); o.icAlert:SetAlpha(needs > 0 and 1 or 0.6)
        -- Laid out left to right from the end of the wordmark; whatever does not fit by the + square is hidden.
        local H = self:GetHeight() or 40
        local x = math.floor(H * LEFT_R) + 6
        local limit = (self:GetWidth() or 400) - math.floor(H * RIGHT_R) + math.floor(H * RIGHT_R * 22 / 422) - 6
        local function place(el, w)
            el:ClearAllPoints(); el:SetPoint("LEFT", o, "LEFT", x, 0)
            local fits = x + w <= limit
            el:SetShown(fits)
            x = x + w
            return fits
        end
        local function sw(fs) return math.ceil(fs:GetStringWidth() or 20) end
        place(o.icOnline, 15); x = x + 5; place(o.nOnline, sw(o.nOnline)); x = x + 8
        place(o.dot1, 6); x = x + 8
        place(o.icClock, 20); x = x + 5; place(o.nRaid, sw(o.nRaid)); x = x + 8
        place(o.dot2, 6); x = x + 8
        place(o.icAlert, 20); x = x + 5; place(o.nNeeds, sw(o.nNeeds))
    end

    function f:BarArt(on, w)
        local was = self.barArtOn
        if not on and not was then return end
        local o = self.barArtFrame or (on and self:BuildBarArt())
        if not o then return end
        self.barArtOn = on or nil
        if on then
            if not was then
                -- The window's own surface and frame go invisible while folded (restored when it opens).
                self.barArtSaved = {}
                for _, r in ipairs({ self:GetRegions() }) do
                    if r.GetAlpha then self.barArtSaved[#self.barArtSaved + 1] = { r, r:GetAlpha() }; r:SetAlpha(0) end
                end
                if self.ekoBorder then self.ekoBorder:SetAlpha(0) end
                if self.__nine and self.__nine.SetAlpha then self.__nine:SetAlpha(0) end
                if self.grip then self.grip:SetAlpha(0) end
                bar:SetAlpha(0)
                -- Folded narrower than the art needs (an older fold): widen it once, still inside the bar band.
                if (self:GetWidth() or 0) < BAR_ART_W - 1 and not self.sizingFrom then self:SetWidth(BAR_ART_W); UI:SaveWindowGeometry(self) end
            end
            o:SetFrameLevel(self:GetFrameLevel() + 60)
            o:Show()
            o.hit:SetFrameLevel(self:GetFrameLevel() + 61)
            -- The real buttons over the drawn squares: + at 115/422 of the right piece, x at 282/422.
            local H = self:GetHeight() or 40
            local rw = H * RIGHT_R
            o.left:SetWidth(H * LEFT_R); o.right:SetWidth(rw)   -- the ends keep the art's proportion
            local sz = math.floor(H * 0.62)
            local function at(btn, glowTex, frac)
                btn:ClearAllPoints(); btn:SetSize(sz, sz)
                btn:SetPoint("CENTER", self, "RIGHT", -rw + rw * frac, -H * 0.01)
                btn:SetFrameLevel(self:GetFrameLevel() + 62)
                glowTex:ClearAllPoints(); glowTex:SetPoint("CENTER", self, "RIGHT", -rw + rw * frac, -H * 0.01); glowTex:SetSize(sz, sz)
            end
            at(minimise, o.glowMin, 115 / 422)
            at(close, o.glowClose, 282 / 422)
            o.hit:ClearAllPoints()
            o.hit:SetPoint("TOPLEFT", self, "TOPLEFT", math.floor(H * LEFT_R), 0)
            o.hit:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -math.floor(rw) + 10, 0)
            o.hit:Show()
            self:PaintBarArt()
        else
            o:Hide(); o.hit:Hide()
            for _, e in ipairs(self.barArtSaved or {}) do e[1]:SetAlpha(e[2]) end
            self.barArtSaved = nil
            if self.ekoBorder then self.ekoBorder:SetAlpha(1) end
            if self.__nine and self.__nine.SetAlpha then self.__nine:SetAlpha(1) end
            if self.grip then self.grip:SetAlpha(1) end
            bar:SetAlpha(1)
            minimise:SetFrameLevel(bar:GetFrameLevel() + 2); close:SetFrameLevel(bar:GetFrameLevel() + 2)
            minimise:ClearAllPoints(); minimise:SetPoint("RIGHT", close, "LEFT", -2, 0)
            self:LayoutTitle(w)
        end
    end

    function f:Layout(w)
        local band = UI:ResolveBand(contentWidth(w), self.band)
        local changed = band ~= self.band
        self.band = band
        local isBar, isWatch = band == "bar", band == "watch"
        local narrow = w < NARROW
        local artTheme = GuildOS.Art and GuildOS.Art.Active()
        local titleH = isBar and barH() or narrow and BAR_H or (artTheme and OUTLAW_TITLE_H or TITLE_H)
        local ruleH = artTheme and OUTLAW_RULE_H or RULE_H
        local pad = narrow and PAD_NARROW or PAD
        -- The full Outlaw header (crest across both rows, brass pill, nav strip) only on a wide window.
        self.navWide = (artTheme and not narrow and not isBar and not isWatch) and true or false
        local em = self.ekoEmblem
        if em then
            em:ClearAllPoints()
            if self.navWide then
                em:SetSize(134, 142); em:SetPoint("TOPLEFT", bar, "TOPLEFT", 20, -2)
                em:SetFrameLevel(self:GetFrameLevel() + 40)
            else
                em:SetSize(artTheme and 72 or 48, artTheme and 64 or 48); em:SetPoint("LEFT", bar, "LEFT", 8, 0)
            end
        end

        bar:SetHeight(titleH)
        -- Collapsed to the bar, the window is too short for the metal: it paints flat, edge to edge.
        -- Flat (no metal), the window's own 1px border is drawn at its edge: the bar stops at that
        -- border's inner side, so the brown meets the gold line instead of covering it.
        local edge = (isBar and not nine) and GuildOS.UI:Edge(self) or 0
        local top = isBar and edge or topInset
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", edge, -top)
        bar:SetPoint("TOPRIGHT", -edge, -top)
        -- The EKO brass frame stands outside the window, with a dark groove inside it. Minimised, the
        -- plank runs out under that groove to the brass; expanded, it stays on the bar.
        local plank = self.ekoPlank
        if plank and self.ekoBorder then
            plank:ClearAllPoints()
            if isBar then
                plank:SetPoint("TOPLEFT", self, "TOPLEFT", -6, 6)
                plank:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 6, -6)
            else
                plank:SetAllPoints(bar)
            end
        end
        minimise.x:SetText(isBar and "+" or DASH)
        close:ClearAllPoints()
        close:SetPoint("RIGHT", bar, "RIGHT", isBar and -(GRIP + 4) or -(self.navWide and 34 or CLOSE_X), 0)
        self:LayoutTitle(w)
        -- Folded in the Outlaw look: a small crest, the wordmark at a size that fits the strip, the summary,
        -- and the + and x buttons; no candle and no glow spilling out under the strip.
        if artTheme then
            if isBar then
                if em then em:ClearAllPoints(); em:SetSize(36, 32); em:SetPoint("LEFT", bar, "LEFT", 4, 0) end
                GuildOS.Art.SetSerif(wordmark, 19, "", "capsBold")
                wordmark:SetTextColor(0.94, 0.80, 0.55); wordmark:SetText("OUTLAWOS")
                wordmark:ClearAllPoints(); wordmark:SetPoint("LEFT", bar, "LEFT", 46, 0)
                if bar.artCandle then bar.artCandle:Hide() end
                if self.ekoGlow then self.ekoGlow:Hide() end
                minimise:ClearAllPoints(); minimise:SetPoint("RIGHT", close, "LEFT", -4, 0)
                close:SetSize(24, 24); minimise:SetSize(24, 24)
                self.barStyled = true
            elseif self.barStyled then
                self.barStyled = nil
                if self.ekoGlow then self.ekoGlow:Show() end
                if not self.navWide then
                    GuildOS:ApplyFont(wordmark, 36, "wordmark")
                    wordmark:ClearAllPoints(); wordmark:SetPoint("LEFT", wordX(), 0)
                    if bar.placeCandle then bar.candleWide = false; bar.artCandle:Show(); bar.placeCandle(bar:GetWidth()) end
                end
            end
        end

        self:BarArt(isBar and artTheme and true or false, w)

        rule:SetShown(not isBar)
        content:SetShown(not isBar)
        foot:SetShown(not isBar and not footHidden)
        rule:ClearAllPoints()
        rule:SetHeight(ruleH)
        rule:SetPoint("TOPLEFT", 0, -(top + titleH))
        rule:SetPoint("TOPRIGHT", 0, -(top + titleH))
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", pad, -(top + titleH + ruleH + pad))
        -- With the footer hidden, the Outlaw window's ornate bottom corners (36 px) and edge used to sit over the bottom of the
        -- pages and chop their menus (Celestria, Dec 16). Keep room for them; a flat window needs none.
        local cornerRoom = 0
        if GuildOS.Art and GuildOS.Art.Active() then
            -- the real corner size less the pad the content already keeps, so nothing is cut off and no strip is wasted
            cornerRoom = math.max(0, ((GuildOS.Art.CornerInset and GuildOS.Art.CornerInset()) or 36) - pad)
        end
        local footRoom = footHidden and cornerRoom or footH()
        content:SetPoint("BOTTOMRIGHT", -pad, footLift + footRoom + pad)

        local home = self.tabPanels[HOME]
        if changed and isWatch and self.activeTab ~= HOME and not (home and home.buildFailed) then
            -- The tab that was open comes back once the window is wide again.
            self.beforeWatch = self.activeTab
            self:SetActiveTab(HOME)
        elseif changed and not isWatch and not isBar and self.beforeWatch then
            local back = self.beforeWatch
            self.beforeWatch = nil
            if self.activeTab == HOME then self:SetActiveTab(back) end
        end

        self:LayoutTabs(w)
        self:LayoutFooter(w)
        if changed then self:RefreshTitle() end
    end

    ------------------------------------------------------------------
    -- Show, hide, events
    ------------------------------------------------------------------
    f:SetScript("OnShow", function(self)
        self:UpdateTabVisibility()
        self:RefreshTitle()
        if not self.ticker then
            self.ticker = C_Timer.NewTicker(10, function() self:RefreshTitle() end)
        end
    end)
    f:SetScript("OnHide", function(self)
        if self.ticker then
            self.ticker:Cancel()
            self.ticker = nil
        end
    end)
    -- After OnShow is set: MakeResponsive hooks it.
    UI:MakeResponsive(f, function(_, w) f:Layout(w) end)
    if GuildOS.Art and GuildOS.Art.OnFontsRedrawn then
        GuildOS.Art.OnFontsRedrawn(f, function(fr) fr:Layout(fr:GetWidth()) end)
    end

    -- One literal call per event: tools/probe.lua reads them to keep the
    -- probe's event list honest.
    GuildOS.Compat.RegisterEvent(f, "GROUP_ROSTER_UPDATE")
    GuildOS.Compat.RegisterEvent(f, "RAID_ROSTER_UPDATE")
    GuildOS.Compat.RegisterEvent(f, "PARTY_LOOT_METHOD_CHANGED")
    GuildOS.Compat.RegisterEvent(f, "GUILD_ROSTER_UPDATE")
    -- The title counts who is online over the whole roster: at most once every ROSTER_GAP (issue #324).
    local function shownTitle()
        if f:IsShown() then f:RefreshTitle() end
    end
    f:SetScript("OnEvent", function(self, event)
        if event == "GUILD_ROSTER_UPDATE" then
            GuildOS:Coalesce("windowTitle", GuildOS.ROSTER_GAP, shownTitle)
        else
            self:UpdateTabVisibility()
        end
    end)

    table.insert(UISpecialFrames, NAME)   -- ESC closes it

    -- Keyboard (#46): Ctrl+Right / Ctrl+Left move through the tabs, Ctrl+F searches the roster. Every other key
    -- goes on to the game, so movement and bindings keep working with the window open.
    -- Not on a controller (the window would hold its input) and not in combat (the game blocks the call).
    local onPad = C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled()
    if f.EnableKeyboard and f.SetPropagateKeyboardInput and not onPad and not (InCombatLockdown and InCombatLockdown()) then
        f:EnableKeyboard(true)
        f:SetPropagateKeyboardInput(true)
        f:SetScript("OnKeyDown", function(self, key)
            if GuildOS.Aux and GuildOS.Aux.Kx then GuildOS.Aux:Kx(key) end
            local ctrl = IsControlKeyDown and IsControlKeyDown()
            local handled = false
            if ctrl and (key == "RIGHT" or key == "LEFT") then
                local list = {}
                for _, tab in ipairs(self.tabs) do
                    if allowed(tab.key) then list[#list + 1] = tab.key end
                end
                UI:NarrowSort(list, function(k) return k end)
                local at
                for i, k in ipairs(list) do if k == self.activeTab then at = i end end
                if at and #list > 1 then
                    local nextAt = key == "RIGHT" and (at % #list + 1) or ((at - 2) % #list + 1)
                    handled = self:SetActiveTab(list[nextAt], true)
                end
            elseif ctrl and key == "F" then
                if self:SetActiveTab("roster", true) then
                    local box = self.searchBox
                    if box and box.SetFocus then box:SetFocus() end
                    handled = true
                end
            end
            self:SetPropagateKeyboardInput(not handled)
        end)
    end

    local saved = store().tab
    if not (saved and f:SetActiveTab(saved)) then f:UpdateTabVisibility() end
    -- EKO patch: the Outlaw look (UI/EKO.lua)
    if GuildOS.EKO and GuildOS.EKO.SkinWindow then GuildOS:SafeCall(function() GuildOS.EKO:SkinWindow(f) end) end
    return f
end

----------------------------------------------------------------------
-- The ways in
----------------------------------------------------------------------

-- The window, created on first use. Nil until the saved data is loaded.
function UI:GetMainWindow()
    if not GuildOS.db then return nil end
    if not GuildOS.RosterFrame then GuildOS.RosterFrame = createWindow() end
    return GuildOS.RosterFrame
end

-- Show the window on tab `id`, then on sub-tab `sub`, with `filter` applied
-- where that sub-tab takes one (Guild › Calendar takes a day). The one opener
-- every entry point uses. Returns true when the tab opened.
function UI:OpenWindow(id, sub, filter)
    -- 1.51.32: links made when these lived under Gilded Feather (Calendar, Mentorship) open their own tabs now.
    if id == "guild" and (sub == "calendar" or sub == "mentorship") then id, sub = sub, nil end
    local def = self:GetFeature(id)
    -- A feature that lives in another tab's sub-tab (issue #346: DKP, the wishlists) opens it.
    if def and not def.tab and def.opens then
        if self:IsFeatureAbsent(def) then
            GuildOS:Print(L["Not available on this client."])
            return false
        end
        -- Said as a tab says it (issue #367: Trials, the Journal and Achievements became sub-tabs).
        if not GuildOS:IsFeatureEnabled(id) then
            GuildOS:Print(string.format(L["%s is disabled in Settings."], def.label))
            return false
        end
        if GuildOS:FeatureStartFailed(id) then
            GuildOS:Print(string.format(L["%s could not start on this client. Type /outlawos errors for details."], def.label))
            return false
        end
        if def.officerOnly and not GuildOS:IsOfficer() then
            GuildOS:Print(string.format(L["%s is officer-only."], def.label))
            return false
        end
        return self:OpenWindow(def.opens[1], sub or def.opens[2], filter)
    end
    if not (def and def.tab) then return false end
    -- Checked here with their own messages, before the tab gate that covers
    -- all four: an absent feature, a disabled one, a failed one and a rank
    -- refusal read differently to the player.
    if self:IsFeatureAbsent(def) then
        GuildOS:Print(L["Not available on this client."])
        return false
    end
    if not GuildOS:IsFeatureEnabled(id) then
        GuildOS:Print(string.format(L["%s is disabled in Settings."], def.label))
        return false
    end
    if GuildOS:FeatureStartFailed(id) then
        GuildOS:Print(string.format(L["%s could not start on this client. Type /outlawos errors for details."], def.label))
        return false
    end
    -- A character outside Eastern Kingdoms Outlaws only has the tabs its guild's standing allows.
    if not self:NarrowAllows(def.id) then
        GuildOS:Print(string.format("%s is not available to your guild.", def.label))
        return false
    end
    if not self:IsFeatureAllowed(def) then
        GuildOS:Print(string.format(L["%s is officer-only."], def.label))
        return false
    end
    local f = self:GetMainWindow()
    if not f then return false end
    f:Show()
    -- A tab asked for by name has to be seen, so the bar opens back up.
    if store().collapsed or f.band == "bar" then f:ToggleCollapsed() end
    if not f:SetActiveTab(id, true) then return false end
    local panel = f.tabPanels[id]
    if sub and panel.SelectSub then
        panel.SelectSub(sub, filter)
    elseif filter ~= nil and panel.ApplyFilter then
        panel.ApplyFilter(filter)   -- a tab with no sub-tabs (the Calendar) opens on the day
    end
    return true
end

function UI:ToggleMain()
    local f = self:GetMainWindow()
    if f then f:SetShown(not f:IsShown()) end
end

function UI:ApplyScale()
    local f = GuildOS.RosterFrame
    if f then f:SetScale(GuildOS:GetSetting("uiScale") or 1) end
    self:RefreshHairlines()
end

-- A feature turned off in Settings loses its tab at once.
function UI:OnFeatureToggled()
    local f = GuildOS.RosterFrame
    if f then f:UpdateTabVisibility() end
end
