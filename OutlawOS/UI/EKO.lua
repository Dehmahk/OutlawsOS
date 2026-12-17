----------------------------------------------------------------------
-- Guild OS - EKO patch: Eastern Kingdoms Outlaws extras
--
-- Only on clients that carry the EKO patch kit (WTF\EKO_Patches).
--   * Lore touches: Activity lines and a Matriarch greeting.
--   * Guild bank goal bar (the top of the Guild tab).
--   * Inner Circle: the new leaders' 2-week trials (Leadership tab).
--   * Ready for Review: the promotion helper (Leadership tab).
--   * /eko goal <gold> <name>, /eko ready, /eko circle
----------------------------------------------------------------------
local EKO = {}
GuildOS.EKO = EKO

local L = GuildOS.L
local DAY = 86400

----------------------------------------------------------------------
-- The Outlaw theme: Leather & Parchment. Dark saddle-brown surfaces, parchment text, brass gold.
-- Re-points GuildOS's palette in place (GuildOS:RepointColors), so every screen picks it up.
-- /eko theme off goes back to GuildOS's own colours (after a /reload); /eko theme on brings it back.
----------------------------------------------------------------------
local function rgb(r, g, b) return { r = r, g = g, b = b, a = 1 } end
EKO.THEME = {
    bg       = rgb(0.114, 0.082, 0.059),  -- #1d150f window
    panel    = rgb(0.165, 0.114, 0.075),  -- #2a1d13 cards, title bar, headers
    popup    = rgb(0.200, 0.141, 0.102),  -- #33241a popups, tooltips, selected row
    well     = rgb(0.082, 0.059, 0.039),  -- #150f0a tables, inputs
    line     = rgb(0.290, 0.208, 0.141),  -- #4a3524 borders
    lineHi   = rgb(0.541, 0.416, 0.282),  -- #8a6a48 control borders
    text     = rgb(0.945, 0.894, 0.784),  -- #f1e4c8 parchment
    textSoft = rgb(0.788, 0.710, 0.576),  -- #c9b593
    label    = rgb(0.690, 0.604, 0.471),  -- #b09a78
    labelDim = rgb(0.541, 0.455, 0.345),  -- #8a7458
    disabled = rgb(0.369, 0.298, 0.227),  -- #5e4c3a
    gold     = rgb(0.831, 0.635, 0.298),  -- #d4a24c brass
    goldHover  = rgb(0.878, 0.706, 0.392),
    goldActive = rgb(0.722, 0.541, 0.227),
    onGold   = rgb(0.114, 0.075, 0.039),
    ok       = rgb(0.561, 0.812, 0.478),  -- #8fcf7a
    danger   = rgb(0.878, 0.439, 0.353),  -- #e0705a
}

local themeOriginal, themeApplying = nil, false
function EKO:ApplyTheme(on)
    local C = GuildOS.Colors
    if not (C and GuildOS.RepointColors) then return end
    if not themeOriginal then
        themeOriginal = {}
        for k in pairs(self.THEME) do
            local c = C[k]
            if c then themeOriginal[k] = { r = c.r, g = c.g, b = c.b, a = c.a } end
        end
    end
    themeApplying = true
    GuildOS:RepointColors(on and self.THEME or themeOriginal)
    themeApplying = false
    self.themeOn = on
end

-- On from the start, so every frame is built in it; a style that re-points the palette later gets it back.
EKO:ApplyTheme(true)
if hooksecurefunc and GuildOS.RepointColors then
    hooksecurefunc(GuildOS, "RepointColors", function()
        if not themeApplying and EKO.themeOn then EKO:ApplyTheme(true) end
    end)
end
local themeEv = CreateFrame("Frame")
themeEv:RegisterEvent("PLAYER_LOGIN")
themeEv:SetScript("OnEvent", function()
    -- Themes are locked to Outlaw for now (Style.LOCKED): an account that had turned it off gets it back.
    local locked = GuildOS.Style and GuildOS.Style.LOCKED
    if type(GuildOSDB) == "table" and locked then GuildOSDB.ekoThemeOff = nil end
    if type(GuildOSDB) == "table" and GuildOSDB.ekoThemeOff then
        EKO:ApplyTheme(false)
        if EKO.ApplyFonts then EKO:ApplyFonts(false) end
    end
end)

----------------------------------------------------------------------
-- The Outlaw look (with the theme on): a western title font, the Wind & Blade emblem by the wordmark,
-- a brass-studded frame, leather grain, a candlelight glow under the title bar, open and close
-- sounds, brass section titles, and a banner at login. /eko theme off turns all of it off.
----------------------------------------------------------------------
EKO.FONT_TITLE = "Fonts\\MORPHEUS.TTF"

local function texOK(path)
    return GuildOS.Compat and GuildOS.Compat.TextureExists and GuildOS.Compat.TextureExists(path) or false
end
local function firstTex(list)
    for _, p in ipairs(list) do if texOK(p) then return p end end
    return nil
end
-- Outlaw artwork shipped in GuildOS/Media (TGA, power-of-two sizes). Falls back to stock art if missing.
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
-- GetFileIDFromPath only knows the game archives, not addon folders, so our own files are used as shipped.
local function media(name) return MEDIA .. name end
local function playSound(kitName, fallback)
    if not PlaySound then return end
    local id = (SOUNDKIT and SOUNDKIT[kitName]) or fallback
    if id then pcall(PlaySound, id) end
end

-- Title fonts: the wordmark, window titles and section titles in Morpheus.
local fontOriginal
function EKO:ApplyFonts(on)
    local F = GuildOS.Fonts
    if not F then return end
    if not fontOriginal then
        fontOriginal = { wordmark = F.wordmark, windowTitle = F.windowTitle, sectionTitle = F.sectionTitle }
    end
    if on then
        F.wordmark = { file = self.FONT_TITLE, size = 22 }
        F.windowTitle = { file = self.FONT_TITLE, size = 18 }
        F.sectionTitle = { file = self.FONT_TITLE, size = 16 }
    else
        for k, v in pairs(fontOriginal) do F[k] = v end
    end
end
EKO:ApplyFonts(true)

-- Section titles in brass, their rule in worn leather.
do
    local UI = GuildOS.UI
    local orig = UI and UI.CreateSectionTitle
    if orig then
        UI.CreateSectionTitle = function(self, parent, text, first)
            local fs = orig(self, parent, text, first)
            if EKO.themeOn and fs then
                local C = GuildOS.Colors
                pcall(fs.SetTextColor, fs, C.gold.r, C.gold.g, C.gold.b)
                pcall(fs.SetShadowOffset, fs, 1, -1)
                pcall(fs.SetShadowColor, fs, 0, 0, 0, 0.8)
                if fs.rule then pcall(fs.rule.SetVertexColor, fs.rule, C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.6) end
            end
            return fs
        end
    end
end

-- Where the wordmark starts in the title bar (UI/Window.lua reads this): room for the emblem.
function EKO:WordmarkX() return self.themeOn and 112 or 10 end

function EKO:SkinWindow(f)
    if not f or f.ekoSkinned or not self.themeOn then return end
    f.ekoSkinned = true
    local C = GuildOS.Colors

    -- Leather grain over the window's own background.
    local leatherPath = media("leather.tga")
    local grainPath = leatherPath or firstTex({ "Interface\\FrameGeneral\\UI-Background-Rock", "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", "Interface\\FrameGeneral\\UI-Background-Marble" })
    if grainPath then
        local grain = f:CreateTexture(nil, "BACKGROUND", nil, 2)
        grain:SetPoint("TOPLEFT", 1, -1)
        grain:SetPoint("BOTTOMRIGHT", -1, 1)
        grain:SetTexture(grainPath, "REPEAT", "REPEAT")
        if grain.SetHorizTile then grain:SetHorizTile(true); grain:SetVertTile(true) end
        if leatherPath then
            grain:SetVertexColor(1, 1, 1)      -- the artwork already carries its colour
            grain:SetAlpha(0.42)
        else
            grain:SetVertexColor(0.62, 0.42, 0.26)
            grain:SetAlpha(0.18)
        end
        f.ekoGrain = grain
    end

    -- A brass frame around the window. The Outlaw theme uses the same plain double-line frame
    -- and corner filigree as the dashboard cards; other looks keep the stock game border.
    local edge = firstTex({ "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", "Interface\\Tooltips\\UI-Tooltip-Border" })
    if (GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.WindowFrame) or edge then
        local border = CreateFrame("Frame", nil, f, "BackdropTemplate")
        local out = (GuildOS.Art and GuildOS.Art.Active()) and 8 or (edge and (edge:find("Gold") and 10 or 4) or 4)
        border:SetPoint("TOPLEFT", -out, out)
        border:SetPoint("BOTTOMRIGHT", out, -out)
        border:SetFrameLevel((f:GetFrameLevel() or 1) + 40)
        border:EnableMouse(false)
        if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.WindowFrame then
            GuildOS.Art.WindowFrame(border)
        elseif edge then
            border:SetBackdrop({ edgeFile = edge, edgeSize = 16 })
            if edge:find("Gold") then border:SetBackdropBorderColor(0.95, 0.78, 0.50, 1)
            else border:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 1) end
        end
        f.ekoBorder = border
    end

    local bar = f.titleBar
    if bar then
        -- The wood plank title bar, studded.
        -- The Outlaw theme's navy grain header is painted by UI/Art.lua; the older brown plank
        -- remains available to the other leather-style surfaces but must not cover that header.
        local plank
        if not (GuildOS.Art and GuildOS.Art.Active()) then plank = media("titlebar2.tga") end
        if plank then
            local pt = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
            pt:SetAllPoints(bar)
            pt:SetTexture(plank)
            f.ekoPlank = pt
        end

        -- The approved Outlaw feather-and-blade shield sits left of the wordmark.
        local em = CreateFrame("Frame", nil, bar)
        em:SetSize((GuildOS.Art and GuildOS.Art.Active()) and 72 or 48, (GuildOS.Art and GuildOS.Art.Active()) and 64 or 48)
        em:SetPoint("LEFT", 8, 0)
        local emblemPath = media((GuildOS.Art and GuildOS.Art.Active()) and "header_crest.tga" or "emblem.tga")
        local icon = em:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(em)
        if emblemPath then
            icon:SetTexture(emblemPath)           -- the artwork includes its own brass ring
        else
            icon:SetSize(20, 20); icon:SetPoint("CENTER")
            icon:SetTexture(firstTex({ "Interface\\Icons\\INV_Weapon_ShortBlade_05", "Interface\\Icons\\INV_Weapon_ShortBlade_01", "Interface\\Icons\\Ability_Rogue_Ambush" }) or "Interface\\Icons\\INV_Misc_QuestionMark")
            local mask = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
            if icon.SetMask and texOK(mask) then icon:SetMask(mask) else icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        end
        f.ekoEmblem = em

        -- Candlelight: a warm glow under the title bar that breathes slowly.
        local glow = f:CreateTexture(nil, "BACKGROUND", nil, 3)
        glow:SetColorTexture(0.85, 0.60, 0.25, 0.10)   -- flat colour: gradients render as solid white on this client
        glow:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
        glow:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 0)
        glow:SetHeight(60)
        if glow.CreateAnimationGroup then
            local ag = glow:CreateAnimationGroup()
            local a = ag:CreateAnimation("Alpha")
            a:SetFromAlpha(1); a:SetToAlpha(0.45); a:SetDuration(2.6); a:SetSmoothing("IN_OUT")
            ag:SetLooping("BOUNCE")
            ag:Play()
        end
        f.ekoGlow = glow
    end

    -- A quick fade in, and the sound of a ledger opening and closing.
    f:HookScript("OnShow", function(self)
        if not EKO.themeOn then return end
        if UIFrameFadeIn then UIFrameFadeIn(self, 0.18, 0, 1) end
        local db = EKO:DB()
        if not (db and db.noSound) then playSound("IG_QUEST_LOG_OPEN", 844) end
    end)
    f:HookScript("OnHide", function()
        if not EKO.themeOn then return end
        local db = EKO:DB()
        if not (db and db.noSound) then playSound("IG_QUEST_LOG_CLOSE", 845) end
    end)
end

-- The login banner: the guild's name and the motto across the screen, the first login of a session.
-- The outlaw art for the login banner (the reference): the gilded banner with the crest and its two
-- quills on a soft gold glow, the guild's name on its plaque, the greeting, the motto, and the goals and
-- Notoriety on its last rule. Same timing as the plain one: in over 1.2s, 5s up, out over 1.5s.
function EKO:ShowBannerArt(greeting)
    local Art = GuildOS.Art
    local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
    local b = self.bannerArt
    local BW, BH = 1050, 257
    if not b then
        b = CreateFrame("Frame", nil, UIParent)
        b:SetSize(BW, BH)
        b:SetPoint("TOP", 0, -120)
        b:SetFrameStrata("HIGH")
        b:SetScale(0.85)   -- 15% smaller (17 Dec 2026)
        b:EnableMouse(false)
        local glow = b:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture(MEDIA .. "mb_glow.tga"); glow:SetBlendMode("ADD")
        glow:SetSize(BW * 1.25, BH * 1.9); glow:SetPoint("CENTER", 0, 0); glow:SetAlpha(0.55)
        b.glow = glow
        local art = b:CreateTexture(nil, "ARTWORK")
        art:SetTexture(MEDIA .. "mb_banner.tga"); art:SetAllPoints()
        local function fs(size, kind, r, g, bl, y, xo)
            local f = b:CreateFontString(nil, "OVERLAY")
            Art.SetSerif(f, size, "", kind)
            f:SetTextColor(r, g, bl); f:SetShadowOffset(2, -2); f:SetShadowColor(0, 0, 0, 1)
            f:SetPoint("CENTER", b, "TOP", xo or 0, -y)
            f:SetJustifyH("CENTER"); f:SetWordWrap(false)
            return f
        end
        b.title = fs(46, "serifBold", 1, 0.84, 0.45, 64, 47)
        b.line = fs(34, "serif", 0.98, 0.93, 0.80, 129, 26)
        b.motto = fs(25, "italic", 0.98, 0.80, 0.40, 173, 26)
        b.stats = fs(19, "serif", 0.96, 0.86, 0.62, 214, 26)
        b:Hide()
        self.bannerArt = b
    end
    local _, rank = GetGuildInfo("player")
    local first = (UnitName("player") or ""):match("^(%S+)") or ""
    b.title:SetText("Eastern Kingdoms Outlaws")
    b.line:SetText(greeting or (rank == "Guild Master" and "Welcome back, Matriarch." or ("Welcome back, " .. first .. ".")))
    b.motto:SetText("\226\128\156Free by choice, bound by bond.\226\128\157")
    -- Who is on out of the whole guild ("Members online: 61 / 876"), then the other goals.
    local parts = {}
    if GetNumGuildMembers then
        local total, online = GetNumGuildMembers()
        if (total or 0) > 0 then parts[#parts + 1] = string.format("Members online: %d / %d", online or 0, total) end
    end
    local okG, prog = pcall(function() return EKO:GoalProgress() end)
    if okG and prog then
        for _, g in ipairs(prog) do
            if g.label ~= "Outlaws online" then parts[#parts + 1] = string.format("%s: %d / %d", g.label, g.cur, g.target) end
        end
    end
    local okN, label = pcall(function()
        local me = ((GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player") or ""):match("^([^-]+)") or ""
        local sc = EKO:Notoriety(me, UnitLevel("player") or 0)
        return sc > 0 and EKO:LevelLabel(sc) or nil
    end)
    if okN and label then parts[#parts + 1] = "Notoriety: " .. label end
    b.stats:SetText(table.concat(parts, "  \226\128\162  "))
    -- Long names or lines are drawn smaller rather than over the banner's ends.
    local function fit(f, size, kind, maxW)
        Art.SetSerif(f, size, "", kind)
        local w = f:GetStringWidth() or 0
        if w > maxW then Art.SetSerif(f, math.max(12, math.floor(size * maxW / w)), "", kind) end
    end
    fit(b.title, 46, "serifBold", 660)
    fit(b.line, 34, "serif", 600)
    fit(b.motto, 25, "italic", 560)
    fit(b.stats, 19, "serif", 560)
    -- New faces and sizes can draw blank the first time: set the text again a moment later.
    C_Timer.After(0.05, function()
        for _, f in ipairs({ b.title, b.line, b.motto, b.stats }) do
            local t = f:GetText(); if t and t ~= "" then f:SetText(""); f:SetText(t) end
        end
    end)
    b:SetAlpha(0)
    b:Show()
    if UIFrameFadeIn then UIFrameFadeIn(b, 1.2, 0, 1) else b:SetAlpha(1) end
    C_Timer.After(5, function()
        if UIFrameFadeOut then UIFrameFadeOut(b, 1.5, 1, 0) end
        C_Timer.After(1.6, function() b:Hide() end)
    end)
end

-- "Rise, Outlaws." on its gold plate, below the middle of the screen, when the kneel ends.
function EKO:ShowRise()
    if not (GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif) then return end
    local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
    local r = self.risePlate
    if not r then
        r = CreateFrame("Frame", nil, UIParent)
        r:SetSize(440, 56)
        r:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
        r:SetFrameStrata("HIGH")
        r:EnableMouse(false)
        local t = r:CreateTexture(nil, "ARTWORK"); t:SetTexture(MEDIA .. "mb_rise.tga"); t:SetAllPoints()
        r.text = r:CreateFontString(nil, "OVERLAY")
        GuildOS.Art.SetSerif(r.text, 26, "", "serif")
        r.text:SetTextColor(1, 0.92, 0.72); r.text:SetShadowOffset(2, -2); r.text:SetShadowColor(0, 0, 0, 1)
        r.text:SetPoint("CENTER", 0, 1)
        r:Hide()
        self.risePlate = r
    end
    r.text:SetText("Rise, Outlaws.")
    C_Timer.After(0.05, function() r.text:SetText(""); r.text:SetText("Rise, Outlaws.") end)
    r:SetAlpha(0); r:Show()
    if UIFrameFadeIn then UIFrameFadeIn(r, 0.6, 0, 1) else r:SetAlpha(1) end
    C_Timer.After(3, function()
        if UIFrameFadeOut then UIFrameFadeOut(r, 1.2, 1, 0) end
        C_Timer.After(1.3, function() r:Hide() end)
    end)
end

function EKO:ShowBanner(greeting)
    local C = GuildOS.Colors
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return self:ShowBannerArt(greeting) end
    local b = self.banner
    if not b then
        b = CreateFrame("Frame", nil, UIParent)
        b:SetSize(800, 120)
        b:SetPoint("TOP", 0, -170)
        b:SetFrameStrata("HIGH")
        b:EnableMouse(false)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0.08, 0.05, 0.03, 0.6)   -- flat colour: gradients render as solid white on this client
        bg:SetAllPoints()
        local top = b:CreateTexture(nil, "ARTWORK"); top:SetTexture("Interface\\Buttons\\WHITE8x8")
        top:SetHeight(1); top:SetPoint("TOPLEFT", 120, 0); top:SetPoint("TOPRIGHT", -120, 0); top:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.8)
        local bot = b:CreateTexture(nil, "ARTWORK"); bot:SetTexture("Interface\\Buttons\\WHITE8x8")
        bot:SetHeight(1); bot:SetPoint("BOTTOMLEFT", 120, 0); bot:SetPoint("BOTTOMRIGHT", -120, 0); bot:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.8)
        b.title = b:CreateFontString(nil, "OVERLAY")
        b.title:SetFont(self.FONT_TITLE, 34, "")
        b.title:SetShadowOffset(2, -2); b.title:SetShadowColor(0, 0, 0, 1)
        b.title:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
        b.title:SetPoint("TOP", 0, -18)
        b.sub = b:CreateFontString(nil, "OVERLAY")
        b.sub:SetFont(self.FONT_TITLE, 18, "")
        b.sub:SetShadowOffset(1, -1); b.sub:SetShadowColor(0, 0, 0, 1)
        b.sub:SetTextColor(C.text.r, C.text.g, C.text.b)
        b.sub:SetPoint("TOP", b.title, "BOTTOM", 0, -10)
        b:Hide()
        self.banner = b
    end
    local _, rank = GetGuildInfo("player")
    local first = (UnitName("player") or ""):match("^(%S+)") or ""
    b.title:SetText("Eastern Kingdoms Outlaws")
    local line = greeting or (rank == "Guild Master" and "Welcome back, Matriarch." or ("Welcome back, " .. first .. "."))
    local goalText = ""
    local okG, prog = pcall(function() return EKO:GoalProgress() end)
    if okG and prog and #prog > 0 then
        local parts = {}
        for _, g in ipairs(prog) do parts[#parts + 1] = string.format("%s %d/%d", g.label, g.cur, g.target) end
        goalText = "\n|cffe0b450" .. table.concat(parts, "   -   ") .. "|r"
    end
    local okN, notText = pcall(function()
        local me = short((GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player") or "")
        local sc = EKO:Notoriety(me, UnitLevel("player") or 0)
        return sc > 0 and ("\n|cffc9a24dNotoriety: " .. EKO:LevelLabel(sc) .. "|r") or ""
    end)
    b.sub:SetText(line .. "   Free by choice, bound by bond." .. goalText .. ((okN and notText) or ""))
    b:SetAlpha(0)
    b:Show()
    if UIFrameFadeIn then UIFrameFadeIn(b, 1.2, 0, 1) else b:SetAlpha(1) end
    C_Timer.After(5, function()
        if UIFrameFadeOut then UIFrameFadeOut(b, 1.5, 1, 0) end
        C_Timer.After(1.6, function() b:Hide() end)
    end)
end

-- The line the banner shows when the Guild Master logs in, on every OutlawOS client in the guild.
local MATRIARCH_LINE = "The Matriarch has arrived."
-- TESTING switch: true keeps the Guild Master's login from being sent to the guild, so nobody sees the banner while
-- the addon is being tested. Her own client still shows it. Ship false (the login goes out to the guild).
EKO.QUIET_MATRIARCH = false   -- ON again (Dec 15) at the Guild Master's request; set true to hold it back (that wins over /eko matriarch on). /eko matriarch off holds it back on her client
EKO.MATRIARCH_COOLDOWN = 3600 -- seconds: nobody is sent, or shown, her login again within this long (a disconnect must not spam the guild)
-- Is her login announcement held back? /eko matriarch (saved on this client) wins over the switch above.
function EKO:MatriarchQuiet()
    if self.QUIET_MATRIARCH then return true end
    local db = self:DB()
    if db and db.matriarchPing ~= nil then return not db.matriarchPing end
    return self.QUIET_MATRIARCH and true or false
end
-- The Guild Master's client picks one of these at random and sends it with the news, so everybody sees the same line.
EKO.MATRIARCH_LINES = {
    "The Matriarch has arrived.",
    "The Gilded Feather falls quiet. The Matriarch is here.",
    "Stand tall, Outlaws. The Matriarch walks among you.",
    "The Ledger is open. The Matriarch has arrived.",
    "A feather on the wind: the Matriarch returns.",
    "Raise a glass, Outlaws. The Matriarch is home.",
    "The Matriarch rides in. Make room by the fire.",
}

-- The Matriarch's entrance: a fanfare, and the character kneels. Each member can turn it off (Settings >
-- Notices, or /eko entrance). The kneel is skipped whenever it would get in the way: combat, a mount, a
-- flight, an instance, being dead or in a vehicle (moving is fine).
local ENTRANCE_SOUND = (SOUNDKIT and SOUNDKIT.LEVELUP) or 888
function EKO:Entrance(kneel)
    local db = EKO:DB()
    if db and db.noEntrance then return end
    pcall(PlaySound, ENTRANCE_SOUND, "Master")
    if not kneel then return end
    -- Kneel 0.7s after the banner; if they are moving, as soon as they stop (checked twice a second for 30s).
    -- Re-checked each time, so a fight, a mount or an instance that starts meanwhile cancels it.
    local function blocked()
        return (UnitAffectingCombat and UnitAffectingCombat("player"))
            or (IsMounted and IsMounted()) or (IsFlying and IsFlying())
            or (IsInInstance and select(1, IsInInstance()))
            or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
            or (UnitInVehicle and UnitInVehicle("player"))
    end
    local waited = 0
    local function try()
        if blocked() then return end
        if GetUnitSpeed and (GetUnitSpeed("player") or 0) > 0 then
            waited = waited + 0.5
            if waited < 30 then C_Timer.After(0.5, try) end
            return
        end
        pcall(DoEmote, "KNEEL")
        -- The rise: when they move, or when the banner has faded (5.5s), whichever is first, the line goes to
        -- chat. If they are still kneeling by then they stand, unless a fight began.
        local risen, t0 = false, 0
        local function rise(moved)
            if risen then return end
            risen = true
            GuildOS:Print("|cffE8C266Rise, Outlaws.|r")
            pcall(EKO.ShowRise, EKO)
            if not moved and not (UnitAffectingCombat and UnitAffectingCombat("player")) then pcall(DoEmote, "STAND") end
        end
        local function watch()
            if risen then return end
            t0 = t0 + 0.25
            local moving = GetUnitSpeed and (GetUnitSpeed("player") or 0) > 0
            if moving or (UnitAffectingCombat and UnitAffectingCombat("player")) then rise(true) return end
            if t0 >= 5.5 then rise(false) return end
            C_Timer.After(0.25, watch)
        end
        C_Timer.After(0.5, watch)   -- a short grace, so the kneel itself is not read as moving
    end
    C_Timer.After(0.7, try)
end

-- No banner, fanfare or kneel in a dungeon or a raid: it would cover the fight.
local function inDungeonOrRaid()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid" or kind == "scenario") and true or false
end

local bannerEv = CreateFrame("Frame")
bannerEv:RegisterEvent("PLAYER_ENTERING_WORLD")
bannerEv:SetScript("OnEvent", function(_, _, isLogin)
    if not isLogin then return end
    C_Timer.After(6, function()
        GuildOS:SafeCall(function()
            local db = EKO:DB()
            local gname, _, rankIndex = GetGuildInfo("player")
            if gname ~= "Eastern Kingdoms Outlaws" then return end
            local isMatriarch = rankIndex == 0
            -- The Guild Master's login goes out to the guild, whatever this client's banner setting is.
            local line = MATRIARCH_LINE
            if isMatriarch then
                local pool = EKO.MATRIARCH_LINES
                line = pool[math.random(#pool)]
            end
            local quiet = isMatriarch and EKO:MatriarchQuiet()
            -- Sent at most once an hour, so a disconnect and relog does not announce her twice.
            if isMatriarch and db and not quiet then
                local t = GetServerTime()
                if db.matriarchSentAt and t - db.matriarchSentAt < EKO.MATRIARCH_COOLDOWN then quiet = true
                else db.matriarchSentAt = t end
            end
            if isMatriarch and GuildOS.SyncService and not quiet then
                GuildOS.SyncService:Publish("matriarch", "arrived", { by = UnitName("player"), line = line }, { priority = "NORMAL" })
            end
            if not EKO.themeOn or (db and db.noBanner) or inDungeonOrRaid() then return end
            if isMatriarch and quiet then return end   -- her own banner and fanfare too
            EKO:ShowBanner(isMatriarch and line or nil)
            if isMatriarch then EKO:Entrance(false) end
        end)
    end)
end)

-- Another member's Guild Master login: the same banner here. Only the guild master on the roster counts,
-- so a message from anyone else claiming it is dropped.
local function isMatriarchOnRoster(sender)
    local want = (sender or ""):match("^([^-]+)")
    if not want or want == "" then return false end
    for i = 1, (GetNumGuildMembers() or 0) do
        local name, _, rankIndex = GetGuildRosterInfo(i)
        if name and rankIndex == 0 and (name:match("^([^-]+)") or name) == want then return true end
    end
    return false
end

if GuildOS.SyncService then
    GuildOS.SyncService:On("matriarch", function(env, sender)
        GuildOS:SafeCall(function()
            if not IsInGuild or not IsInGuild() then return end
            local db = EKO:DB()
            if not EKO.themeOn or (db and db.noBanner) or inDungeonOrRaid() then return end
            local gname = GetGuildInfo("player")
            if gname ~= "Eastern Kingdoms Outlaws" then return end
            if not isMatriarchOnRoster(sender) then return end
            -- Once an hour at most: a second login inside the hour (a disconnect) shows nothing.
            local t = GetServerTime()
            if db and db.matriarchSeenAt and t - db.matriarchSeenAt < EKO.MATRIARCH_COOLDOWN then return end
            if db then db.matriarchSeenAt = t end
            -- The line comes from the Guild Master's client; a client from before the lines sends none.
            local d = type(env) == "table" and env.data
            local line = type(d) == "table" and type(d.line) == "string" and d.line ~= "" and d.line:sub(1, 90) or MATRIARCH_LINE
            EKO:ShowBanner(line)
            EKO:Entrance(true)
        end)
    end)
end

-- Lore lines in the Activity feed (Modules/Digest.lua reads these keys).
L["%d new member(s): %s"] = "%d signed the Ledger: %s"
L["%d member(s) left"] = "%d rode off into the sunset"

----------------------------------------------------------------------
-- Defaults
----------------------------------------------------------------------
-- The 2-week leadership trials: Mon Nov 23 2026 00:00 EST through Mon Dec 7 2026 23:59 EST.
EKO.TRIAL_START = 1795410000
EKO.TRIAL_END = 1796705999

-- role -> the in-game rank that role should hold
EKO.ROLE_RANK = {
    ["Officer"] = "Officer",
    ["Raid Leader"] = "Raid Marshal",
    ["Event Organizer"] = "Herald",
    ["Recruiter"] = "Herald",
    ["Mentor"] = "Herald",
}

EKO.LEADERS = {
    { name = "Raistlin Danuz", role = "Officer" },
    { name = "Korgran Ironborne", role = "Officer" },
    { name = "Donut Glitterblast", role = "Officer" },
    { name = "Essanance Serilia", role = "Raid Leader" },
    { name = "Genevieve Hunt", role = "Event Organizer" },
    { name = "Wizzly Crusher", role = "Recruiter" },
    { name = "Exadus Arrowstorm", role = "Recruiter" },
}

-- Leaders who are still in the guild. The roster has to be loaded, otherwise nobody would match
-- and the whole list would vanish. Second return is how many were left out.
-- The ranks that make a member a leader on the trials list, and the role each one holds. A Herald is a
-- Recruiter when marked so, and an Event Organizer otherwise.
local LEADER_BY_RANK = { ["officer"] = "Officer", ["raid marshal"] = "Raid Leader", ["herald"] = "Herald" }

function EKO:ActiveLeaders(roster)
    roster = roster or self:Roster()
    if not roster or not next(roster) then return self.LEADERS, 0 end
    local out, hidden, seen = {}, 0, {}
    -- the named leaders first, in their order, while they are still in the guild
    for _, l in ipairs(self.LEADERS) do
        if roster[l.name] then out[#out + 1] = l; seen[l.name] = true else hidden = hidden + 1 end
    end
    -- then everyone else the roster ranks as a leader
    local extra = {}
    for name, m in pairs(roster) do
        local role = type(m.rank) == "string" and LEADER_BY_RANK[m.rank:lower()] or nil
        if role and not seen[name] then
            if role == "Herald" then
                role = (GuildOS.AssignedRole and GuildOS:AssignedRole(name) == "Mentor") and "Mentor"
                    or ((GuildOS.IsRecruiterPlayer and GuildOS:IsRecruiterPlayer(name)) and "Recruiter" or "Event Organizer")
            end
            extra[#extra + 1] = { name = name, role = role }
        end
    end
    table.sort(extra, function(a, b) return a.name < b.name end)
    for _, l in ipairs(extra) do out[#out + 1] = l end
    return out, hidden
end

local NUDGE = "Hey! You've been leveling great and you're close to Outlaw rank. Last step is joining our Discord: discord.gg/AdD9kFnQWu. Once you're in, /register your character and you're set!"

----------------------------------------------------------------------
-- Saved state (per guild, in GuildOS.db)
----------------------------------------------------------------------
function EKO:DB()
    local db = GuildOS.db
    if not db then return nil end
    db.eko = db.eko or {}
    local e = db.eko
    -- The bank goal is the officers' (shared kind "bankgoal", EKO:BankGoal). This client only keeps which
    -- milestones it has already offered.
    e.goal = e.goal or { told = {} }
    e.goal.told = e.goal.told or {}
    e.circle = e.circle or {}
    e.ready = e.ready or {}
    local r = e.ready
    r.minDays = r.minDays or 7
    r.minLevels = r.minLevels or 3
    r.onlineDays = r.onlineDays or 2
    r.maxDays = r.maxDays or 14   -- reviewed up to this day in the guild, then off the list
    -- The new review rules (Dec 7 2026) apply only to Recruits who joined on that day or later. An earlier
    -- build switched the Bounty Board and LotW filters on for everyone: put them back once.
    if r.rulesV2 and not r.rulesV3 then r.onlyBounty = false; r.onlyLotw = false end
    r.rulesV2, r.rulesV3 = true, true
    r.skip = r.skip or {}
    r.wave = r.wave or {}
    r.discord = r.discord or {}   -- the Discord mark for a recruit with no trial record, set from the list
    r.past = r.past or {}          -- cleared waves: { at, names }
    r.levelAt = r.levelAt or {}
    r.discordFilter = r.discordFilter or "any"   -- "any" | "yes" | "no"
    return e
end

local function now() return GetServerTime and GetServerTime() or time() end
local function short(name)
    if type(name) ~= "string" then return nil end
    return name:match("^([^-]+)") or name
end

----------------------------------------------------------------------
-- The guild roster, read once per call
----------------------------------------------------------------------
-- A member's addon record. Records are keyed "Name-Realm" while the roster's names are short, so try
-- the short name, the roster's full name, then this realm's key.
function EKO:MemberRecord(name, full)
    local gdb = (GuildOS.db and GuildOS.db.members) or {}
    return gdb[name] or (full and gdb[full]) or gdb[GuildOS:GetPlayerKey(name) or name] or nil
end

-- { [short] = { name, rank, rankIndex, level, class, online, hoursOff, index } }
-- Built once and kept for a few seconds (and until the game says the guild roster changed): over forty
-- callers ask for it, some of them for every name in a list, and each build walks the whole guild.
local rosterKeep, rosterKeepAt = nil, 0
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("GUILD_ROSTER_UPDATE")
    f:SetScript("OnEvent", function() rosterKeep = nil end)
end
function EKO:Roster()
    local nowT = GetTime and GetTime() or 0
    if rosterKeep and nowT - rosterKeepAt < 5 then return rosterKeep end
    local out = {}
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    for i = 1, n do
        local name, rank, rankIndex, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        local s = short(name)
        if s then
            local hours = 0
            if not online and GetGuildRosterLastOnline then
                local y, m, d, h = GetGuildRosterLastOnline(i)
                hours = ((y or 0) * 365 + (m or 0) * 30 + (d or 0)) * 24 + (h or 0)
            end
            out[s] = { name = s, full = name, rank = rank, rankIndex = rankIndex, level = level or 0,
                class = classFile, online = online and true or false, hoursOff = hours, index = i }
        end
    end
    rosterKeep, rosterKeepAt = out, nowT
    return out
end

local function hoursText(m)
    if m.online then return GuildOS.Esc("66dd66") .. "online|r" end
    local h = m.hoursOff or 0
    if h < 1 then return "<1h ago" end
    if h < 48 then return h .. "h ago" end
    return math.floor(h / 24) .. "d ago"
end

local function classColored(m)
    local hex = (GuildOS.GetClassColorHex and m.class) and GuildOS:GetClassColorHex(m.class) or "ffffff"
    if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
    return "|cff" .. hex .. m.name .. "|r"
end

----------------------------------------------------------------------
-- Guild bank goal bar
----------------------------------------------------------------------
GuildOS.Dialogs = GuildOS.Dialogs or {}
GuildOS.Dialogs["EKO_GOAL_MILESTONE"] = {
    text = "%s",
    button1 = "Put it in guild chat",
    button2 = "Not now",
    OnAccept = function(_, data)
        if type(data) == "string" and ChatFrame_OpenChat then ChatFrame_OpenChat("/g " .. data) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
-- Quick Tools: asks before the raffle rolls for the next place.
GuildOS.Dialogs["EKO_CONFIRM_DRAW"] = {
    text = "%s",
    button1 = "Roll it",
    button2 = "Not yet",
    OnAccept = function() EKO:DrawRaffle() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Inner Circle: confirming a leader whose oath is not ticked asks first.
GuildOS.Dialogs["EKO_CONFIRM_NOOATH"] = {
    text = "%s",
    button1 = "Confirm anyway",
    button2 = "Not yet",
    OnAccept = function(_, data) if data and data.run then data.run() end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- The guild bank goal an officer set and shared, or nil when none is set: { gold, name }.
function EKO:BankGoal()
    local g = self.GetShared and self:GetShared("bankgoal")
    if type(g) ~= "table" or not tonumber(g.gold) or tonumber(g.gold) <= 0 then return nil end
    return { gold = math.floor(tonumber(g.gold)), name = (type(g.name) == "string" and g.name ~= "") and g.name or "Guild bank goal" }
end

-- Officers only: sets the shared goal (gold 0 or nil clears it), and every OutlawOS client gets it.
function EKO:SetBankGoal(gold, name)
    gold = tonumber(gold)
    if not gold or gold <= 0 then return self:SetShared("bankgoal", nil) end
    return self:SetShared("bankgoal", { gold = math.floor(gold), name = name })
end

function EKO:BankMoney()
    local b = GuildOS.db and GuildOS.db.guildBank
    if not b or not b.moneyNow then return nil end
    return b.moneyNow, b.moneyTs
end

function EKO:BuildBankGoal(parent)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(30)
    local label = UI:CreateText(f, "", 12, C.text.r, C.text.g, C.text.b)
    -- In the Outlaw style the logo hangs over the window's top left corner, so the line starts clear of it.
    local artOn = GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active()
    label:SetPoint("TOPLEFT", artOn and 150 or 0, -1)
    local info = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    info:SetPoint("TOPRIGHT", 0, -2)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetPoint("BOTTOMLEFT", artOn and 150 or 0, 2)
    bg:SetPoint("BOTTOMRIGHT", 0, 2)
    bg:SetHeight(8)
    bg:SetVertexColor(C.bg0.r, C.bg0.g, C.bg0.b, 0.8)
    local fill = f:CreateTexture(nil, "ARTWORK")
    fill:SetTexture("Interface\\Buttons\\WHITE8x8")
    fill:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, 0)
    fill:SetHeight(8)
    fill:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 1)

    local function refresh()
        local db = EKO:DB()
        if not db then return end
        local g = EKO:BankGoal()
        if not g then
            -- No goal set by an officer: no bar and no prompts.
            label:SetText(GuildOS:IsOfficer() and "|cff9a9a9aNo guild bank goal set. Officers set one on the Desk or with /eko goal <gold> <name>.|r" or "")
            info:SetText(""); bg:Hide(); fill:Hide()
            return
        end
        bg:Show(); fill:Show()
        local money, ts = EKO:BankMoney()
        local goalCopper = (tonumber(g.gold) or 100) * 10000
        if not money then
            label:SetText(GuildOS.GoldEsc() .. (g.name or "Guild bank goal") .. "|r  ·  open the guild bank once to read its gold")
            info:SetText("")
            fill:SetWidth(1)
            return
        end
        local pct = goalCopper > 0 and math.min(1, money / goalCopper) or 0
        local gold = math.floor(money / 10000)
        local left = math.max(0, (tonumber(g.gold) or 100) - gold)
        label:SetText(string.format(GuildOS.GoldEsc() .. "%s|r  ·  %dg / %dg (%d%%)%s", g.name or "Guild bank goal", gold,
            tonumber(g.gold) or 100, math.floor(pct * 100), left > 0 and ("  ·  " .. left .. "g to go") or "  ·  goal reached!"))
        local age = ts and (now() - ts) or nil
        info:SetText(age and ("updated " .. (age < 3600 and (math.floor(age / 60) .. "m") or age < 2 * DAY and (math.floor(age / 3600) .. "h") or (math.floor(age / DAY) .. "d")) .. " ago") or "")
        local w = bg:GetWidth() or 0
        fill:SetWidth(math.max(1, w * pct))
        -- milestones: offered once each, never posted on its own; only to an officer, and only on a reading of
        -- the bank's gold from the last hour (an old reading made members post figures that were out of date)
        local fresh = ts and (now() - ts) < 3600
        local told = db.goal.told
        for _, m in ipairs({ 25, 50, 75, 100 }) do
            local key = (g.name or "") .. ":" .. (g.gold or 0) .. ":" .. m
            if fresh and GuildOS:IsOfficer() and pct * 100 >= m and not told[key] then
                told[key] = true
                local msg = m >= 100
                    and string.format("We did it Outlaws! We hit our %dg goal: %s. Thank you all for every donation!", g.gold, g.name or "")
                    or string.format("We're %d%% of the way to our %dg goal (%s)! %dg to go, every bit helps. Deposit at any guild bank!", m, g.gold, g.name or "", left)
                GuildOS:ShowDialog("EKO_GOAL_MILESTONE", string.format("Guild bank goal: %d%%!\n\n%s", m, msg), nil, msg)
                break
            end
        end
    end
    f:SetScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    f:SetScript("OnSizeChanged", function() GuildOS:SafeCall(refresh) end)
    f.Refresh = refresh
    return f
end

----------------------------------------------------------------------
-- Shared list helpers for the two Leadership sub-tabs
----------------------------------------------------------------------
local function makeList(panel, name, topOffset)
    local UI = GuildOS.UI
    local holder = CreateFrame("Frame", nil, panel)
    holder:SetPoint("TOPLEFT", 0, -(topOffset or 0))
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    local scroll, child = UI:CreateScrollFrame(holder, name)
    scroll:SetAllPoints()
    if UI.BindScrollChildWidth then UI:BindScrollChildWidth(scroll, child) end
    return holder, child
end

local function clear(child)
    for _, c in pairs({ child:GetChildren() }) do c:Hide() end
    for _, r in pairs({ child:GetRegions() }) do r:Hide() end
end

local function newRow(child, y, i, h)
    local C = GuildOS.Colors
    local row = CreateFrame("Frame", nil, child, "BackdropTemplate")
    row:SetHeight(h or 26)
    row:SetPoint("TOPLEFT", 0, -y)
    row:SetPoint("TOPRIGHT", 0, -y)
    row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    local alt = (i % 2 == 0) and C.row1 or C.row2
    if alt then row:SetBackdropColor(alt.r, alt.g, alt.b, alt.a or 1) end
    return row
end

local function cell(row, text, x, w, r, g, b)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local fs = UI:CreateText(row, text or "", 11, r or C.text.r, g or C.text.g, b or C.text.b)
    fs:SetPoint("LEFT", x, 0)
    if w then fs:SetWidth(w); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end
    return fs
end

local function header(child, cols, y)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local h = CreateFrame("Frame", nil, child)
    h:SetHeight(20)
    h:SetPoint("TOPLEFT", 0, -y)
    h:SetPoint("TOPRIGHT", 0, -y)
    for _, c in ipairs(cols) do
        local fs = UI:CreateText(h, c[1], 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        fs:SetPoint("LEFT", c[2], 0)
    end
    return h
end

----------------------------------------------------------------------
-- Inner Circle: the leadership trials
----------------------------------------------------------------------
function EKO:TrialDay()
    local t = now()
    if t < self.TRIAL_START then return 0 end
    return math.min(14, math.floor((t - self.TRIAL_START) / DAY) + 1)
end

-- The art version of the Inner Circle tab (OutlawOS look, the Leadership Trials mockup): a header card with
-- the trial's day, the oath and decision counts, the progress bar and Copy oath reminder, Copy trial summary
-- and Show left out; the sort buttons; one table (class icon, leader and rank check, role, last online, oath
-- with when it was ticked, the note with its count, and the decision with Confirm, Back to Outlaw and Undo);
-- and a Trial Notes footer. Same data (EKO:DB().circle) and the same rules as the classic tab.
local function buildCircleArt(EKO, root)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, GOLD = { 0.98, 0.80, 0.42 }, GREEN = { 0.40, 0.85, 0.40 },
        YEL = { 1.0, 0.80, 0.20 }, ORANGE = { 1.0, 0.60, 0.40 }, RED = { 1.0, 0.40, 0.40 }, DIM = { 0.50, 0.47, 0.42 } }
    local ORDER = { none = 0, outlaw = 1, confirmed = 2 }
    -- The same symbols as guild chat (Media/rank_*.tga).
    local RM = "Interface\\AddOns\\OutlawOS\\Media\\"
    local ROLE_ICON = { ["Guild Master"] = RM .. "rank_gm.tga", ["Co-Guild Master"] = RM .. "rank_cogm.tga", ["GM Alt"] = RM .. "rank_gmalt.tga",
        ["Officer"] = RM .. "rank_officer.tga", ["Raid Leader"] = RM .. "rank_raidmarshal.tga",
        ["Raid Marshal"] = RM .. "rank_raidmarshal.tga", ["Event Organizer"] = RM .. "rank_eventorganizer.tga",
        ["Recruiter"] = RM .. "rank_recruiter.tga", ["Mentor"] = RM .. "rank_mentor.tga" }
    local refresh
    EKO._circleSort = EKO._circleSort or "role"
    EKO._circleArm = EKO._circleArm or {}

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
    local function tip(f, title, body)
        f:HookScript("OnEnter", function(self)
            local b = type(body) == "function" and body(self) or body
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if b and b ~= "" then GameTooltip:AddLine(b, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function abtn(par, label, w, h, icon, size, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetAllPoints()
        if face == "red" then b.face:SetColorTexture(0.45, 0.08, 0.06, 0.95) else b.face:SetTexture(Art.Tex(face or "ld_btn_dark")) end
        b.isRed = face == "red"
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, size or 14, K.CREAM)
        local ih = math.min(16, h - 12)
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(ih, ih)
            b.label:SetPoint("CENTER", (ih + 6) / 2, 0); b.icon:SetPoint("RIGHT", b.label, "LEFT", -6, 0)
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label or "")
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 28 + (self.icon and ih + 6 or 0))) end
        function b:SetFace(f2) if f2 == "red" then self.face:SetTexture(nil); self.face:SetColorTexture(0.45, 0.08, 0.06, 0.95) else self.face:SetTexture(Art.Tex(f2)) end end
        b:SetScript("OnDisable", function(self) self.label:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3]); self.face:SetAlpha(0.4); if self.icon then self.icon:SetDesaturated(true) end end)
        b:SetScript("OnEnable", function(self) self.label:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]); self.face:SetAlpha(1); if self.icon then self.icon:SetDesaturated(false) end end)
        b:SetMotionScriptsWhileDisabled(true)
        return b
    end
    local function classIcon(tex, classFile)
        local tc = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
        if tc then tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"); tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        else tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end
    local function classRGB(classFile)
        local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
        if c then return c.r, c.g, c.b end
        return K.IVORY[1], K.IVORY[2], K.IVORY[3]
    end
    local function dateText(t) return GuildOS:LocalDate("%a %b %d", t) end
    local function decisionsOpenAt() return EKO.TRIAL_END - DAY end
    local function decide(st, m, result)
        st.result = result
        st.by = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player")
        st.at = now()
        if result == "outlaw" and GuildOS.GuildManager and m then GuildOS.GuildManager:Demote(m.full) end
        refresh()
    end

    ------------------------------------------------------------ header
    local head = Art.Ornate(root, 22)
    head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(92)
    local hIc = head:CreateTexture(nil, "ARTWORK"); hIc:SetTexture("Interface\\Icons\\INV_Feather_05"); hIc:SetSize(54, 54)
    hIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); hIc:SetPoint("LEFT", 18, 0)
    local hT = T(head, 22, K.HEAD, "serifBold"); hT:SetPoint("TOPLEFT", 86, -16); hT:SetText(L["LEADERSHIP TRIALS"])
    local hCounts = T(head, 14, K.IVORY); hCounts:SetPoint("LEFT", hT, "RIGHT", 22, -1)
    local hDay = T(head, 14, K.IVORY); hDay:SetPoint("TOPLEFT", hT, "BOTTOMLEFT", 0, -10)
    local goneB = abtn(head, "", 140, 32, "Interface\\Icons\\INV_Misc_GroupNeedMore", 13); goneB:SetPoint("TOPRIGHT", -18, -14)
    local sumB = abtn(head, L["Copy trial summary"], 170, 32, "Interface\\Icons\\INV_Misc_Note_01", 13); sumB:Fit(150)
    local oathB = abtn(head, L["Copy oath reminder"], 170, 32, "Interface\\Icons\\INV_Letter_15", 13); oathB:Fit(150)
    local barBg = head:CreateTexture(nil, "BORDER"); barBg:SetColorTexture(0.06, 0.05, 0.04, 1); barBg:SetHeight(10)
    barBg:SetPoint("BOTTOMLEFT", 86, 16); barBg:SetPoint("BOTTOMRIGHT", -18, 16)
    local barFill = head:CreateTexture(nil, "ARTWORK"); barFill:SetColorTexture(0.85, 0.62, 0.22, 1); barFill:SetHeight(8)
    barFill:SetPoint("LEFT", barBg, "LEFT", 1, 0)

    ------------------------------------------------------------ sort row
    local sortRow = CreateFrame("Frame", nil, root); sortRow:SetHeight(36)
    sortRow:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8); sortRow:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -8)
    local sL = T(sortRow, 15, K.IVORY); sL:SetPoint("LEFT", 16, 0); sL:SetText(L["Sort by:"])
    local sortBtns, sx = {}, nil
    for i, opt in ipairs({ { "role", L["Role"] }, { "online", L["Last online"] }, { "decision", L["Decision"] } }) do
        local b = abtn(sortRow, opt[2], 110, 30, nil, 14); b:Fit(90)
        if i == 1 then b:SetPoint("LEFT", sL, "RIGHT", 16, 0) else b:SetPoint("LEFT", sortBtns[i - 1], "RIGHT", 14, 0) end
        b:SetScript("OnClick", function() EKO._circleSort = opt[1]; refresh() end)
        b.key = opt[1]; sortBtns[i] = b
    end

    ------------------------------------------------------------ footer + table
    local foot = Art.Ornate(root, 22)
    foot:SetPoint("BOTTOMLEFT", 0, 0); foot:SetPoint("BOTTOMRIGHT", 0, 0); foot:SetHeight(62)
    local fIc = foot:CreateTexture(nil, "ARTWORK"); fIc:SetTexture("Interface\\Icons\\INV_Scroll_03"); fIc:SetSize(38, 38)
    fIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); fIc:SetPoint("LEFT", 20, 0)
    local fT = T(foot, 15, K.HEAD, "serifBold"); fT:SetPoint("TOPLEFT", 72, -12); fT:SetText(L["TRIAL NOTES"])
    local fS = T(foot, 13, K.IVORY); fS:SetPoint("TOPLEFT", fT, "BOTTOMLEFT", 0, -5); fS:SetPoint("RIGHT", foot, "RIGHT", -20, 0)
    local tc = Art.Ornate(root, 22)
    tc:SetPoint("TOPLEFT", sortRow, "BOTTOMLEFT", 0, -8); tc:SetPoint("TOPRIGHT", sortRow, "BOTTOMRIGHT", 0, -8)
    tc:SetPoint("BOTTOM", foot, "TOP", 0, 8)
    local COLS = { { L["LEADER"], 0 }, { L["ROLE"], 0.16 }, { L["LAST ONLINE"], 0.27 }, { L["OATH"], 0.345 },
        { L["NOTE (max 120 chars)"], 0.44 }, { L["DECISION"], 0.66 } }
    local hdr = CreateFrame("Frame", nil, tc); hdr:SetHeight(30)
    hdr:SetPoint("TOPLEFT", 16, -10); hdr:SetPoint("TOPRIGHT", -16, -10)
    local hl = hdr:CreateTexture(nil, "BORDER"); hl:SetColorTexture(0.85, 0.66, 0.30, 0.35); hl:SetHeight(1); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    local hcells = {}
    for i, c in ipairs(COLS) do hcells[i] = T(hdr, 13, K.HEAD, "capsBold"); hcells[i]:SetText(c[1]) end
    local sf = CreateFrame("ScrollFrame", nil, tc)
    sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2); sf:SetPoint("BOTTOMRIGHT", -16, 12)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 120)))
    end)

    local ROW = 60
    local pool = {}
    local function getRow(i)
        local r = pool[i]
        if r then return r end
        r = CreateFrame("Frame", nil, child); r:SetHeight(ROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.line = r:CreateTexture(nil, "BORDER"); r.line:SetColorTexture(1, 1, 1, 0.05); r.line:SetHeight(1); r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(36, 36); r.ic:SetPoint("LEFT", 6, 0)
        r.name = T(r, 15, K.IVORY); r.name:SetPoint("TOPLEFT", r.ic, "TOPRIGHT", 12, 2)
        r.rank = T(r, 13, K.GREEN); r.rank:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
        r.roleIc = r:CreateTexture(nil, "ARTWORK"); r.roleIc:SetSize(22, 22)
        r.role = T(r, 14, K.IVORY)
        r.seen = T(r, 14, K.IVORY)
        r.oath = CreateFrame("Button", nil, r); r.oath:SetSize(26, 26)
        r.oath.box = r.oath:CreateTexture(nil, "BACKGROUND"); r.oath.box:SetAllPoints(); r.oath.box:SetColorTexture(0, 0, 0, 0.5)
        r.oath.ic = r.oath:CreateTexture(nil, "ARTWORK"); r.oath.ic:SetAllPoints()
        local ohl = r.oath:CreateTexture(nil, "HIGHLIGHT"); ohl:SetAllPoints(); ohl:SetColorTexture(1, 0.95, 0.8, 0.15)
        r.oathAt = T(r, 13, K.IVORY)
        r.note = CreateFrame("EditBox", nil, r); r.note:SetHeight(42); r.note:SetAutoFocus(false); r.note:SetMaxLetters(120)
        r.note:SetTextInsets(10, 50, 0, 10); GuildOS:ApplyFont(r.note, 13); r.note:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        well(r.note)
        r.note.hint = T(r.note, 13, K.DIM); r.note.hint:SetPoint("LEFT", 10, 5); r.note.hint:SetText(L["Add a note..."])
        r.count = T(r.note, 11, K.SOFT, nil, "RIGHT"); r.count:SetPoint("BOTTOMRIGHT", -8, 4)
        r.saved = T(r.note, 11, K.GREEN, nil, "RIGHT"); r.saved:SetPoint("TOPRIGHT", -8, -4); r.saved:SetText(L["saved"]); r.saved:Hide()
        r.note:SetScript("OnTextChanged", function(self)
            local t2 = self:GetText() or ""
            r.count:SetText(#t2 .. "/120"); self.hint:SetShown(t2 == "" and not self:HasFocus())
        end)
        local function saveNote(self)
            local st = r.st
            if not st then return end
            local t2 = self:GetText() or ""
            if t2 == (st.note or "") then return end
            st.note = t2
            r.saved:Show()
            C_Timer.After(2, function() r.saved:Hide() end)
        end
        r.note:SetScript("OnEnterPressed", function(self) saveNote(self); self:ClearFocus() end)
        r.note:SetScript("OnEditFocusLost", function(self) saveNote(self); self.hint:SetShown((self:GetText() or "") == "") end)
        r.note:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
        r.note:SetScript("OnEscapePressed", function(self) self:SetText(r.st and r.st.note or ""); self:ClearFocus() end)
        r.stIc = r:CreateTexture(nil, "ARTWORK"); r.stIc:SetSize(16, 16)
        r.status = T(r, 14, K.GOLD)
        r.conf = abtn(r, L["Confirm"], 96, 32, "Interface\\RaidFrame\\ReadyCheck-Ready", 14, "ld_btn_gold")
        r.back = abtn(r, L["Back to Outlaw"], 124, 32, nil, 14, "red")
        r.undo = abtn(r, L["Undo"], 82, 32, "Interface\\Buttons\\UI-RefreshButton", 14)
        r.oath:SetScript("OnClick", function()
            local st = r.st; if not st then return end
            if st.oath then st.oath, st.oathAt = nil, nil else st.oath, st.oathAt = true, now() end
            refresh()
        end)
        tip(r.oath, L["Oath"], function() return L["Click once they've reacted in #the-oath. Click again to untick."] end)
        r.conf:SetScript("OnClick", function()
            local st, m, ldr = r.st, r.m, r.ldr
            if not st then return end
            local run = function() decide(st, m, "confirmed") end
            if st.oath then run()
            else GuildOS:ShowDialog("EKO_CONFIRM_NOOATH", string.format("%s hasn't ticked their oath yet. Confirm them anyway?", ldr.name), nil, { run = run }) end
        end)
        r.back:SetScript("OnClick", function()
            local st, m, ldr = r.st, r.m, r.ldr
            if not st then return end
            local at = EKO._circleArm[ldr.name]
            if at and now() - at < 4 then
                EKO._circleArm[ldr.name] = nil
                decide(st, m, "outlaw")
                return
            end
            EKO._circleArm[ldr.name] = now()
            refresh()
            C_Timer.After(4, function() if EKO._circleArm[ldr.name] then EKO._circleArm[ldr.name] = nil; refresh() end end)
        end)
        r.undo:SetScript("OnClick", function()
            local st = r.st; if not st then return end
            st.result, st.by, st.at = nil, nil, nil
            refresh()
        end)
        local function closedTip() return string.format(L["Decisions open at the end of %s, the trial's last day."], dateText(decisionsOpenAt())) end
        tip(r.conf, L["Confirm"], function(self) return self:IsEnabled() and L["They keep the role. If their oath isn't ticked, it asks first."] or (r.st and r.st.result and L["Already decided: Undo first to change it."] or closedTip()) end)
        tip(r.back, L["Back to Outlaw"], function(self) return self:IsEnabled() and L["Two clicks within 4 seconds. Opens the guild window so you can set their rank."] or (r.st and r.st.result and L["Already decided: Undo first to change it."] or closedTip()) end)
        tip(r.undo, L["Undo"], function()
            local st = r.st
            if not st or not st.result then return L["Nothing to undo yet."] end
            local when = (st.by and st.at) and ("By " .. st.by .. ", " .. GuildOS:LocalDate("%b %d, %I:%M %p", st.at) .. ". ") or ""
            return when .. (st.result == "outlaw" and L["Clears the mark only. Their rank is not changed here; change it in the guild panel if needed."] or L["Clears the mark."])
        end)
        pool[i] = r
        return r
    end

    local function place(r, w)
        local function x(ci) return COLS[ci][2] * w end
        r.name:SetWidth(x(2) - 60); r.rank:SetWidth(x(2) - 60)
        r.roleIc:ClearAllPoints(); r.roleIc:SetPoint("LEFT", r, "LEFT", x(2), 0)
        r.role:ClearAllPoints(); r.role:SetPoint("LEFT", r.roleIc, "RIGHT", 10, 0); r.role:SetWidth(x(3) - x(2) - 40)
        r.seen:ClearAllPoints(); r.seen:SetPoint("LEFT", r, "LEFT", x(3), 0); r.seen:SetWidth(x(4) - x(3) - 8)
        r.oath:ClearAllPoints(); r.oath:SetPoint("LEFT", r, "LEFT", x(4), 0)
        r.oathAt:ClearAllPoints(); r.oathAt:SetPoint("LEFT", r.oath, "RIGHT", 10, 0); r.oathAt:SetWidth(x(5) - x(4) - 44)
        r.note:ClearAllPoints(); r.note:SetPoint("LEFT", r, "LEFT", x(5), 0); r.note:SetWidth(x(6) - x(5) - 16)
        r.stIc:ClearAllPoints(); r.stIc:SetPoint("LEFT", r, "LEFT", x(6), 0)
        r.status:ClearAllPoints(); r.status:SetPoint("LEFT", r.stIc, "RIGHT", 6, 0); r.status:SetWidth(110)
        r.undo:ClearAllPoints(); r.undo:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r.back:ClearAllPoints(); r.back:SetPoint("RIGHT", r.undo, "LEFT", -10, 0)
        r.conf:ClearAllPoints(); r.conf:SetPoint("RIGHT", r.back, "LEFT", -10, 0)
    end

    oathB:SetScript("OnClick", function()
        local db = EKO:DB(); local missing = {}
        for _, ldr in ipairs(EKO:ActiveLeaders(EKO:Roster())) do
            local st = db.circle[ldr.name] or {}
            if not st.oath then missing[#missing + 1] = ldr.name end
        end
        local text = #missing == 0 and "Everyone has reacted in #the-oath. Thank you, Outlaws!"
            or ("Leadership oath: please react in #the-oath to confirm yours. Still to react: " .. table.concat(missing, ", ") .. ".")
        EKO:TextPopup("Oath reminder", "Select all and copy (Ctrl+A, Ctrl+C), then paste it in Discord.", text, function() end)
    end)
    tip(oathB, L["Copy oath reminder"], L["A Discord post naming who still needs to react in #the-oath."])
    sumB:SetScript("OnClick", function()
        local db = EKO:DB()
        local out = { hDay:GetText() or "" }
        for _, ldr in ipairs(EKO:ActiveLeaders(EKO:Roster())) do
            local st = db.circle[ldr.name] or {}
            local res = st.result == "confirmed" and "confirmed" or (st.result == "outlaw" and "back to Outlaw" or "to decide")
            out[#out + 1] = string.format("%s (%s): oath %s, %s", ldr.name, ldr.role, st.oath and "ticked" or "not ticked", res)
        end
        EKO:TextPopup("Trial summary", "Select all and copy (Ctrl+A, Ctrl+C).", table.concat(out, "\n"), function() end)
    end)
    tip(sumB, L["Copy trial summary"], L["Every leader with their role, oath and decision, for the leadership channel."])

    refresh = function()
        local db = EKO:DB()
        if not db then return end
        local roster = EKO:Roster()
        local leaders = EKO:ActiveLeaders(roster)
        local gone = {}
        if roster and next(roster) then
            for _, l in ipairs(EKO.LEADERS) do if not roster[l.name] then gone[#gone + 1] = l.name end end
        end
        local day, t = EKO:TrialDay(), now()
        local open = t > decisionsOpenAt()
        local endText = dateText(EKO.TRIAL_END)
        if day == 0 then hDay:SetText(string.format("Trials start %s and run through %s.", dateText(EKO.TRIAL_START), endText))
        elseif t <= EKO.TRIAL_END then
            local left = EKO.TRIAL_END - t
            hDay:SetText(string.format("Day %d of 14, ending %s (%d days %d hours left)", day, endText, math.floor(left / DAY), math.floor((left % DAY) / 3600)))
        else hDay:SetText(L["The trials are over: confirm each leader or send them back to Outlaw."]) end
        local frac = day == 0 and 0 or math.min(1, day / 14)
        barFill:SetWidth(math.max(1, ((barBg:GetWidth() or 400) - 2) * frac))

        local rows = {}
        for i, ldr in ipairs(leaders) do
            local st = db.circle[ldr.name] or {}
            db.circle[ldr.name] = st
            rows[#rows + 1] = { ldr = ldr, st = st, m = roster[ldr.name], i = i }
        end
        local sort = EKO._circleSort
        table.sort(rows, function(a, b)
            if sort == "online" then
                local ka = a.m and (a.m.online and -1 or (a.m.hoursOff or 1e6)) or 1e7
                local kb = b.m and (b.m.online and -1 or (b.m.hoursOff or 1e6)) or 1e7
                if ka ~= kb then return ka < kb end
            elseif sort == "decision" then
                local ka, kb = ORDER[a.st.result or "none"] or 0, ORDER[b.st.result or "none"] or 0
                if ka ~= kb then return ka < kb end
            end
            return a.i < b.i
        end)
        local ticked, confirmed, back = 0, 0, 0
        for _, r in ipairs(rows) do
            if r.st.oath then ticked = ticked + 1 end
            if r.st.result == "confirmed" then confirmed = confirmed + 1 elseif r.st.result == "outlaw" then back = back + 1 end
        end
        hCounts:SetText(string.format("%d of %d oaths ticked   \194\183   %d confirmed   \194\183   %d back to Outlaw   \194\183   %d still to decide",
            ticked, #rows, confirmed, back, #rows - confirmed - back))
        for _, b in ipairs(sortBtns) do b:SetFace(b.key == sort and "ld_btn_gold" or "ld_btn_dark") end
        goneB:SetShown(#gone > 0)
        goneB.label:SetText(string.format(L["Show %d left out"], #gone)); goneB:Fit(120)
        goneB:SetScript("OnClick", function()
            EKO:TextPopup(L["Left out"], L["Leaders no longer in the guild, so they're not on the list:"], table.concat(gone, "\n"), function() end)
        end)
        sumB:ClearAllPoints(); sumB:SetPoint("RIGHT", #gone > 0 and goneB or head, #gone > 0 and "LEFT" or "RIGHT", #gone > 0 and -10 or -18, 0)
        sumB:SetPoint("TOP", head, "TOP", 0, -14)
        oathB:ClearAllPoints(); oathB:SetPoint("RIGHT", sumB, "LEFT", -10, 0)
        fS:SetText(string.format(L["On the last day (from the end of %s) the decision buttons turn on. Confirm keeps the role; Back to Outlaw takes two clicks within 4 seconds. A yellow ! means their rank doesn't match their role yet."],
            dateText(decisionsOpenAt())))

        child:SetWidth(math.max(300, sf:GetWidth()))
        local w = math.max(300, child:GetWidth())
        for i, c in ipairs(COLS) do hcells[i]:ClearAllPoints(); hcells[i]:SetPoint("LEFT", hdr, "LEFT", c[2] * w + (i == 1 and 6 or 0), 0) end
        for i, row in ipairs(rows) do
            local r = getRow(i)
            local ldr, st, m = row.ldr, row.st, row.m
            r.ldr, r.st, r.m = ldr, st, m
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW); r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
            place(r, w)
            classIcon(r.ic, m and m.class)
            r.name:SetText(ldr.name); r.name:SetTextColor(classRGB(m and m.class))
            local want = EKO.ROLE_RANK[ldr.role]
            local function shown(rk) return (rk == "Herald") and (GuildOS:ShownRank(ldr.name, rk) or ldr.role) or rk end
            if not m then r.rank:SetText(L["Not in the guild"]); r.rank:SetTextColor(K.RED[1], K.RED[2], K.RED[3])
            elseif m.rank == want then r.rank:SetText("Rank: " .. shown(m.rank)); r.rank:SetTextColor(K.GREEN[1], K.GREEN[2], K.GREEN[3])
            else r.rank:SetText("! Rank: " .. shown(m.rank or "?") .. " (wants " .. shown(want or "?") .. ")"); r.rank:SetTextColor(K.YEL[1], K.YEL[2], K.YEL[3]) end
            r.roleIc:SetTexture(ROLE_ICON[ldr.role] or "Interface\\Icons\\INV_Misc_GroupNeedMore")
            r.role:SetText(ldr.role)
            r.seen:SetText(m and hoursText(m) or "-")
            if st.oath then r.oath.ic:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); r.oathAt:SetText(st.oathAt and GuildOS:LocalDate("%m/%d %H:%M", st.oathAt) or L["Ticked"])
            else r.oath.ic:SetTexture(nil); r.oathAt:SetText(L["Not yet"]) end
            r.oathAt:SetTextColor((st.oath and K.IVORY or K.DIM)[1], (st.oath and K.IVORY or K.DIM)[2], (st.oath and K.IVORY or K.DIM)[3])
            if not r.note:HasFocus() then r.note:SetText(st.note or "") end
            r.count:SetText(#(r.note:GetText() or "") .. "/120")
            local armed = EKO._circleArm[ldr.name] and now() - EKO._circleArm[ldr.name] < 4
            if st.result == "confirmed" then
                r.stIc:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); r.status:SetText(L["Confirmed"]); r.status:SetTextColor(K.GREEN[1], K.GREEN[2], K.GREEN[3])
            elseif st.result == "outlaw" then
                r.stIc:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady"); r.status:SetText(L["Back to Outlaw"]); r.status:SetTextColor(K.ORANGE[1], K.ORANGE[2], K.ORANGE[3])
            else
                r.stIc:SetTexture("Interface\\RaidFrame\\ReadyCheck-Waiting"); r.status:SetText(open and L["To decide"] or L["Pending"]); r.status:SetTextColor(K.GOLD[1], K.GOLD[2], K.GOLD[3])
            end
            local canDecide = open and not st.result
            r.conf:SetEnabled(canDecide); r.back:SetEnabled(canDecide); r.undo:SetEnabled(st.result ~= nil)
            r.back.label:SetText(armed and L["Click again"] or L["Back to Outlaw"])
            r:Show()
        end
        for i = #rows + 1, #pool do pool[i]:Hide(); pool[i].st = nil end
        child:SetHeight(math.max(10, #rows * ROW + 6))
    end
    tc:SetScript("OnSizeChanged", function() if root:IsVisible() then refresh() end end)
    root:HookScript("OnShow", function() refresh() end)
    return refresh
end

function EKO:BuildCircleSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
        local ok, res = pcall(buildCircleArt, self, root)
        if ok and res then return res end
        root:Hide()
        if not ok then GuildOS:Print("OutlawOS Inner Circle (art): " .. tostring(res)) end
    end
    local UI, C = GuildOS.UI, GuildOS.Colors
    local intro = UI:CreateText(panel, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    intro:SetPoint("TOPLEFT", 0, -4)
    local _, child = makeList(panel, "GuildOSEKOCircleScroll", 30)
    local refresh

    -- Session choices: the sort order, and whether the leaders left out of the list are named in the footer.
    EKO._circleSort = EKO._circleSort or "role"
    EKO._circleGone = EKO._circleGone or false
    -- "Back to Outlaw" takes two clicks: the first arms it for a few seconds.
    EKO._circleArm = EKO._circleArm or {}
    local ORDER = { none = 0, outlaw = 1, confirmed = 2 }

    -- A plain text line at (x, y) from the top of the list, like the txt helper used elsewhere on these tabs.
    local function label(parent, s, x, y, w, size, col)
        col = col or C.text
        local fs = UI:CreateText(parent, s or "", size or 12, col.r, col.g, col.b)
        fs:SetPoint("TOPLEFT", x, -y)
        if w then fs:SetWidth(w) end
        return fs
    end

    local function tip(frame, title, body)
        frame:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(title, 1, 0.82, 0.2)
            GameTooltip:AddLine(body, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    -- "5m", "3h" or "2d": how long ago a time stamp was.
    local function agoText(ts)
        local a = math.max(0, now() - ts)
        if a < 3600 then return math.max(1, math.floor(a / 60)) .. "m" end
        if a < 2 * DAY then return math.floor(a / 3600) .. "h" end
        return math.floor(a / DAY) .. "d"
    end

    local function dateText(t) return GuildOS:LocalDate("%a %b %d", t) end
    local function decisionsOpenAt() return EKO.TRIAL_END - DAY end

    -- Puts a text on the row's upper or lower line: dy is the offset from the row's middle.
    local function line(fs, x, dy)
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", x, dy)
        return fs
    end

    -- Records a decision and repaints. A demotion goes through the guild panel (Blizzard protects rank changes).
    local function decide(st, m, result)
        st.result = result
        st.by = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player")
        st.at = now()
        if result == "outlaw" and GuildOS.GuildManager and m then GuildOS.GuildManager:Demote(m.full) end
        refresh()
    end

    refresh = function()
        local db = EKO:DB()
        if not db then return end
        clear(child)
        local width = math.max(560, (child:GetWidth() or 0) > 1 and child:GetWidth() or 760)
        local day, t = EKO:TrialDay(), now()
        local endText = dateText(EKO.TRIAL_END)
        local open = t > decisionsOpenAt()

        if day == 0 then
            intro:SetText(string.format("Leadership trials start %s and run through %s.", dateText(EKO.TRIAL_START), endText))
        elseif t <= EKO.TRIAL_END then
            local left = EKO.TRIAL_END - t
            intro:SetText(string.format("Leadership trials: day %d of 14, ending %s (%d days %d hours left).",
                day, endText, math.floor(left / DAY), math.floor((left % DAY) / 3600)))
        else
            intro:SetText("Leadership trials are over: confirm each leader or send them back to Outlaw.")
        end

        -- The trial's progress: a thin bar across the top.
        local frac = day == 0 and 0 or math.min(1, day / 14)
        local barW = width - 8
        local bg = child:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.1, 0.08, 0.05, 0.9)
        bg:SetPoint("TOPLEFT", 4, 0)
        bg:SetSize(barW, 6)
        local fill = child:CreateTexture(nil, "ARTWORK")
        fill:SetTexture("Interface\\Buttons\\WHITE8x8")
        fill:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 1)
        fill:SetPoint("TOPLEFT", 4, 0)
        fill:SetSize(math.max(1, barW * frac), 6)

        local roster = EKO:Roster()
        local leaders = EKO:ActiveLeaders(roster)
        local goneNames = {}
        if roster and next(roster) then
            for _, l in ipairs(EKO.LEADERS) do if not roster[l.name] then goneNames[#goneNames + 1] = l.name end end
        end

        local rows = {}
        for i, ldr in ipairs(leaders) do
            local st = db.circle[ldr.name] or {}
            db.circle[ldr.name] = st
            rows[#rows + 1] = { ldr = ldr, st = st, m = roster[ldr.name], i = i }
        end

        local sort = EKO._circleSort
        table.sort(rows, function(a, b)
            if sort == "online" then
                local ka = a.m and (a.m.online and -1 or (a.m.hoursOff or 1e6)) or 1e7
                local kb = b.m and (b.m.online and -1 or (b.m.hoursOff or 1e6)) or 1e7
                if ka ~= kb then return ka < kb end
            elseif sort == "decision" then
                local ka, kb = ORDER[a.st.result or "none"] or 0, ORDER[b.st.result or "none"] or 0
                if ka ~= kb then return ka < kb end
            end
            return a.i < b.i
        end)

        local ticked, confirmed, back = 0, 0, 0
        for _, r in ipairs(rows) do
            if r.st.oath then ticked = ticked + 1 end
            if r.st.result == "confirmed" then confirmed = confirmed + 1
            elseif r.st.result == "outlaw" then back = back + 1 end
        end
        label(child, string.format("%d of %d oaths ticked  ·  %d confirmed  ·  %d back to Outlaw  ·  %d still to decide",
            ticked, #rows, confirmed, back, #rows - confirmed - back), 0, 12, width, 11)

        -- Sort, and the left-out toggle.
        label(child, "Sort", 0, 38, 40, 11, C.textSoft)
        local sx = 44
        for _, opt in ipairs({ { "role", "Role" }, { "online", "Last online" }, { "decision", "Decision" } }) do
            local b = UI:CreateButton(child, opt[2], 96, 20)
            b:SetPoint("TOPLEFT", sx, -34)
            if sort == opt[1] then UI:SetButtonVariant(b, "primary") end
            local key = opt[1]
            b:SetScript("OnClick", function() EKO._circleSort = key; refresh() end)
            sx = sx + 102
        end
        if #goneNames > 0 then
            local gb = UI:CreateButton(child, EKO._circleGone and "Hide left out" or ("Show " .. #goneNames .. " left out"), 150, 20)
            gb:SetPoint("TOPLEFT", width - 156, -34)
            gb:SetScript("OnClick", function() EKO._circleGone = not EKO._circleGone; refresh() end)
        end

        -- The columns: leader, role, last online, oath, decision. The rank and the notes sit on the row's second line.
        header(child, { { "LEADER", 4 }, { "ROLE", 180 }, { "LAST ONLINE", 330 }, { "OATH", 450 }, { "DECISION", 520 } }, 62)
        local y = 86
        for _, r in ipairs(rows) do
            local ldr, st, m = r.ldr, r.st, r.m
            local row = newRow(child, y, r.i, 60)
            local want = EKO.ROLE_RANK[ldr.role]
            local function shownRank(rk) return (rk == "Herald") and (GuildOS:ShownRank(ldr.name, rk) or ldr.role) or rk end

            cell(row, m and classColored(m) or ldr.name, 4, 170)
            cell(row, ldr.role, 180, 140, C.textDim.r, C.textDim.g, C.textDim.b)
            cell(row, m and hoursText(m) or "-", 330, 105, C.textDim.r, C.textDim.g, C.textDim.b)

            local cbw = UI:CreateCheckbox(row, "", 18)
            cbw:SetPoint("LEFT", 450, 0)
            cbw:SetWidth(24)
            cbw.checkbox:SetChecked(st.oath and true or false)
            cbw.checkbox.onChanged = function(_, v)
                st.oath = v and true or nil
                st.oathAt = v and now() or nil
                refresh()
            end
            tip(cbw.checkbox, "Oath", "Tick once they've reacted in #the-oath." .. (st.oathAt and ("\nTicked " .. agoText(st.oathAt) .. " ago.") or ""))

            -- Line 1 of the decision: the buttons until the last day, then the decision and how to undo it.
            if st.result then
                local label = st.result == "confirmed" and (GuildOS.Esc("66dd66") .. "Confirmed|r") or (GuildOS.Esc("ff9966") .. "Back to Outlaw|r")
                cell(row, label, 520, 80)
                local undo = UI:CreateButton(row, "Undo", 56, 20)
                undo:SetPoint("LEFT", 606, 0)
                undo:SetScript("OnClick", function() st.result = nil; st.by = nil; st.at = nil; refresh() end)
                local when = (st.by and st.at) and ("By " .. st.by .. ", " .. GuildOS:LocalDate("%b %d, %I:%M %p", st.at) .. ". ") or ""
                tip(undo, "Undo", when .. (st.result == "outlaw"
                    and "Clears the mark only. Their rank is not changed here; change it in the guild panel if needed."
                    or "Clears the mark."))
            elseif not open then
                cell(row, "Decisions open end of " .. dateText(decisionsOpenAt()), 520, 220, C.textDim.r, C.textDim.g, C.textDim.b)
            else
                local conf = UI:CreateButton(row, "Confirm", 70, 22)
                conf:SetPoint("LEFT", 520, 0)
                conf:SetScript("OnClick", function()
                    local run = function() decide(st, m, "confirmed") end
                    if st.oath then
                        run()
                    else
                        GuildOS:ShowDialog("EKO_CONFIRM_NOOATH", string.format("%s hasn't ticked their oath yet. Confirm them anyway?", ldr.name), nil, { run = run })
                    end
                end)
                local back = UI:CreateButton(row, "Back to Outlaw", 120, 22)
                back:SetPoint("LEFT", conf, "RIGHT", 6, 0)
                local armedAt = EKO._circleArm[ldr.name]
                local armed = armedAt and now() - armedAt < 4
                if armed then
                    back.label:SetText("Click again")
                    UI:SetButtonVariant(back, "danger")
                end
                back:SetScript("OnClick", function()
                    local at = EKO._circleArm[ldr.name]
                    if at and now() - at < 4 then
                        EKO._circleArm[ldr.name] = nil
                        decide(st, m, "outlaw")
                        return
                    end
                    EKO._circleArm[ldr.name] = now()
                    refresh()
                    C_Timer.After(4, function()
                        if EKO._circleArm[ldr.name] then EKO._circleArm[ldr.name] = nil; refresh() end
                    end)
                end)
            end

            -- Line 2: the rank check, and the note with its count and a "saved" flash.
            local rankLine
            if not m then rankLine = GuildOS.Esc("ff6666") .. "not in guild|r"
            elseif m.rank == want then rankLine = GuildOS.Esc("66dd66") .. "Rank: " .. shownRank(m.rank) .. "|r"
            else rankLine = GuildOS.Esc("ffcc33") .. "! Rank: " .. shownRank(m.rank or "?") .. " (wants " .. shownRank(want) .. ")|r" end
            line(cell(row, rankLine, 4, 240), 4, -18)

            -- The second line sits below the first (text centred 30px down, this line centred 48px down),
            -- clear of the last-online and oath columns; the note stops at 440.
            local saved = UI:CreateText(row, "saved", 9, 0.4, 0.87, 0.4)
            saved:SetPoint("LEFT", 490, -18)
            saved:Hide()
            local count = UI:CreateText(row, string.format("%d/120", #(st.note or "")), 9, C.textDim.r, C.textDim.g, C.textDim.b)
            count:SetPoint("LEFT", 446, -18)
            local note = UI:CreateInput(row, 180, 22, { max = 120, placeholder = "note" })
            note:SetPoint("LEFT", 260, -18)
            note:SetText(st.note or "")
            note:HookScript("OnTextChanged", function(self) count:SetText(#self:GetText() .. "/120") end)
            local function saveNote(self)
                local text = self:GetText()
                if text == (st.note or "") then return end
                st.note = text
                saved:Show()
                C_Timer.After(2, function() saved:Hide() end)
            end
            note:SetScript("OnEnterPressed", function(self) saveNote(self); self:ClearFocus() end)
            note:SetScript("OnEditFocusLost", function(self) saveNote(self) end)
            y = y + 64
        end

        -- Footer: copy buttons, and the note on who is left out of the list.
        local footY = y + 8
        local copyOath = UI:CreateButton(child, "Copy oath reminder", 150, 20)
        copyOath:SetPoint("TOPLEFT", 0, -footY)
        copyOath:SetScript("OnClick", function()
            local missing = {}
            for _, r in ipairs(rows) do if not r.st.oath then missing[#missing + 1] = r.ldr.name end end
            local text = #missing == 0 and "Everyone has reacted in #the-oath. Thank you, Outlaws!"
                or ("Leadership oath: please react in #the-oath to confirm yours. Still to react: " .. table.concat(missing, ", ") .. ".")
            EKO:TextPopup("Oath reminder", "Select all and copy (Ctrl+A, Ctrl+C), then paste it in Discord.", text, function() end)
        end)
        local copySum = UI:CreateButton(child, "Copy trial summary", 150, 20)
        copySum:SetPoint("TOPLEFT", 158, -footY)
        copySum:SetScript("OnClick", function()
            local out = { intro:GetText() or "" }
            for _, r in ipairs(rows) do
                local res = r.st.result == "confirmed" and "confirmed" or (r.st.result == "outlaw" and "back to Outlaw" or "to decide")
                out[#out + 1] = string.format("%s (%s): oath %s, %s", r.ldr.name, r.ldr.role, r.st.oath and "ticked" or "not ticked", res)
            end
            EKO:TextPopup("Trial summary", "Select all and copy (Ctrl+A, Ctrl+C).", table.concat(out, "\n"), function() end)
        end)

        local fy = footY + 30
        local foot = UI:CreateText(child, "Oath: tick it once they've reacted in #the-oath. Rank checks use the live roster. A yellow ! means their rank doesn't match their role yet.", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        foot:SetPoint("TOPLEFT", 4, -fy)
        foot:SetPoint("TOPRIGHT", -4, -fy)
        foot:SetJustifyH("LEFT")
        fy = fy + 16
        if #goneNames > 0 then
            local gtext = EKO._circleGone
                and ("Left out, no longer in the guild: " .. table.concat(goneNames, ", ") .. ".")
                or (#goneNames .. " leader(s) hidden because they're no longer in the guild.")
            local gl = UI:CreateText(child, gtext, 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            gl:SetPoint("TOPLEFT", 4, -fy)
            gl:SetPoint("TOPRIGHT", -4, -fy)
            gl:SetJustifyH("LEFT")
            fy = fy + 16
        end
        child:SetHeight(fy + 40)
    end
    return refresh
end

----------------------------------------------------------------------
-- Ready for Review: the promotion helper
----------------------------------------------------------------------
-- A member's trial: by the exact key, the key with this realm, else any key whose name part is the same
-- (the trials list is keyed the way the roster spelled the name, which is not always the way the caller does).
-- The name-part map is rebuilt at most every few seconds.
local trialByShort, trialByShortAt = nil, 0
local function trialOf(name)
    local tr = GuildOS.db and GuildOS.db.trials
    if not tr or type(name) ~= "string" then return nil end
    local hit = tr[name] or tr[name .. "-" .. (GetRealmName and (GetRealmName() or "") or "")]
    if hit then return hit end
    local t = GetTime and GetTime() or 0
    if not trialByShort or t - trialByShortAt > 5 then
        trialByShort, trialByShortAt = {}, t
        for key, v in pairs(tr) do
            if type(key) == "string" and type(v) == "table" then
                local s = (key:match("^([^%-]+)") or key):lower()
                trialByShort[s] = trialByShort[s] or v
            end
        end
    end
    return trialByShort[((name:match("^([^%-]+)") or name)):lower()]
end

-- The join dates officers shared (RosterLog "joindates"), by the lowercased short name.
local function sharedJoin(name)
    local sj = GuildOS.db and GuildOS.db.sharedJoins
    return sj and type(name) == "string" and tonumber(sj[(name:match("^([^%-]+)") or name):lower()]) or nil
end

-- When this member joined (server time), from the trial record or the join log, as this client holds them.
local function ownJoinedAtLocal(name)
    local best
    local t = trialOf(name)
    if t and t.startDate then best = t.startDate end
    local ev = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    if ev then
        for _, e in ipairs(ev) do
            if e.action == "join" and short(e.target) == name and e.timestamp and (not best or e.timestamp < best) then
                best = e.timestamp
            end
        end
    end
    return best
end

-- Local records, then the dates officers shared: the earliest of them.
local function ownJoinedAt(name)
    local best = ownJoinedAtLocal(name)
    local sh = sharedJoin(name)
    if sh and (not best or sh < best) then best = sh end
    return best
end

EKO.OwnJoinedAt = ownJoinedAt   -- this character alone, no alts
EKO.OwnJoinedAtLocal = ownJoinedAtLocal   -- what an officer shares: never what was itself shared

-- When this character joined, counting the whole alt family: the earliest join among the main and every
-- alt linked to it. Switching a main and an alt therefore leaves both with the older date, so tracking
-- (the member card, the roster, days-in-guild for a promotion) follows the person, not the character.
local joinKeep, joinKeepAt = {}, 0
function EKO:ForgetJoined() joinKeep, joinKeepAt = {}, 0 end
function EKO:JoinedAt(name)
    if type(name) ~= "string" then return nil end
    local nowT = GetTime and GetTime() or 0
    if nowT - joinKeepAt > 5 then joinKeep, joinKeepAt = {}, nowT end
    local hit = joinKeep[name]
    if hit ~= nil then return hit or nil end
    local best = ownJoinedAt(name)
    local okK, key = pcall(GuildOS.GetPlayerKey, GuildOS, name)
    if okK and key and GuildOS.GetLinkedChars then
        local okL, family = pcall(GuildOS.GetLinkedChars, GuildOS, key)
        if okL and type(family) == "table" and #family > 1 then
            for _, k in ipairs(family) do
                local other = short(k)
                if other and other:lower() ~= name:lower() then
                    local t = ownJoinedAt(other)
                    if t and (not best or t < best) then best = t end
                end
            end
        end
    end
    joinKeep[name] = best or false
    return best
end

-- The first level we know for this member: their trial's first snapshot, else the first level this
-- helper saw (it starts remembering from now on).
function EKO:FirstLevel(name, currentLevel)
    local t = trialOf(name)
    local first, at
    if t and t.snapshots then
        for _, s in pairs(t.snapshots) do
            if type(s) == "table" and s.level and (not at or (s.timestamp or 0) < at) then
                first, at = s.level, s.timestamp or 0
            end
        end
    end
    local db = self:DB()
    if not first then
        db.ready.levelAt[name] = db.ready.levelAt[name] or currentLevel
        first = db.ready.levelAt[name]
    end
    return first
end

function EKO:DungeonClears(name)
    local n = 0
    local j = GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries
    for _, e in pairs(j or {}) do
        if type(e) == "table" and e.type == "dungeon.clear" and short(e.subjectKey) == name then n = n + 1 end
    end
    -- All time: the Bounty Board tracker's history plus what was logged since (the journal keeps 30 days).
    if self.AllTimeBounty then
        local ok, c = pcall(self.AllTimeBounty, self, name)
        if ok and c and c > n then n = c end
    end
    return n
end

function EKO:IsLeader(name)
    for _, l in ipairs(self.LEADERS) do if l.name == name then return true end end
    return false
end

-- Quick Tools (the Inner Circle's leadership-only tab): an officer, or the Raid Marshal rank that the
-- Raid Leader role holds. Event Organizers and recruiters are Heralds, so they are left out.
function EKO:CanQuickTools()
    if not (IsInGuild and IsInGuild()) then return false end
    local _, rank = GetGuildInfo("player")
    if not rank then return false end
    if rank == self.ROLE_RANK["Event Organizer"] or rank == self.ROLE_RANK["Recruiter"] then return false end
    return rank == self.ROLE_RANK["Raid Leader"] or GuildOS:IsOfficer() == true
end

-- Recruiting permissions (GuildOS:CanRecruit, CanRecruitByName) are in Modules/RecruitmentSystem.lua.

-- Verified Bounty Board clears this week that name the member (the clear's `who` list).
function EKO:BountyDoneBy(name)
    local n, key = 0, tostring(name):lower()
    for _, c in ipairs(self:VerifiedClears()) do
        for _, who in ipairs(c.who or {}) do
            if tostring(who):lower() == key then n = n + 1 break end
        end
    end
    return n
end

-- Whether a name is one of the finders in a LotW text ("Easy finders: Name, Name2").
function EKO:LotwListed(text, name)
    local key = tostring(name):lower()
    for token in tostring(text or ""):gmatch("[^,:\n]+") do
        if strtrim(token):lower() == key then return true end
    end
    return false
end

-- The lookups a scan needs, built in one pass each: the join dates, the dungeon clears, the bounty
-- clears and the LotW names. Walking these per member was the slow part of the list.
function EKO:ReadyIndex()
    local idx = { join = {}, clears = {}, bounty = {}, lotw = {}, trial = {}, trialKey = {} }
    local trials = (GuildOS.db and GuildOS.db.trials) or {}
    for key, t in pairs(trials) do
        if type(t) == "table" then
            local s = short(key)
            if not idx.trial[s] then idx.trial[s], idx.trialKey[s] = t, key end
            if t.startDate and (not idx.join[s] or t.startDate < idx.join[s]) then idx.join[s] = t.startDate end
        end
    end
    local ev = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    for _, e in ipairs(ev or {}) do
        if e.action == "join" and e.timestamp and e.target then
            local s = short(e.target)
            if s and (not idx.join[s] or e.timestamp < idx.join[s]) then idx.join[s] = e.timestamp end
        end
    end
    local j = GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries
    for _, e in pairs(j or {}) do
        if type(e) == "table" and e.type == "dungeon.clear" then
            local s = short(e.subjectKey)
            if s then idx.clears[s] = (idx.clears[s] or 0) + 1 end
        end
    end
    for name in pairs(self.BOUNTY_ALLTIME_SEED or {}) do
        local ok, c = pcall(self.AllTimeBounty, self, name)
        if ok and c and c > (idx.clears[name] or 0) then idx.clears[name] = c end
    end
    for _, c in ipairs(self:VerifiedClears()) do
        local seen = {}
        for _, who in ipairs(c.who or {}) do
            local k = tostring(who):lower()
            if not seen[k] then seen[k] = true; idx.bounty[k] = (idx.bounty[k] or 0) + 1 end
        end
    end
    for token in tostring((self:Lotw() or {}).text or ""):gmatch("[^,:\n]+") do
        idx.lotw[strtrim(token):lower()] = true
    end
    return idx
end

-- Levels a Recruit must have gained, by the level they are now: under 20 needs 10, under 30 needs 7,
-- under 40 needs 5, under 50 needs 3, under 55 needs 1, 55 and up none.
EKO.LEVEL_TIERS = { { 20, 10 }, { 30, 7 }, { 40, 5 }, { 50, 3 }, { 55, 1 } }
-- The new rules start with Recruits who join from this moment on (midnight, Dec 7 2026, Eastern). Earlier
-- Recruits keep the old rules: the day minimum, 3 levels gained, online lately, OutlawOS.
EKO.RULES_SINCE = 1796619600
function EKO.NewRules(joinedAt)
    return type(joinedAt) == "number" and joinedAt >= EKO.RULES_SINCE
end
function EKO.LevelNeed(level)
    level = tonumber(level) or 0
    for _, t in ipairs(EKO.LEVEL_TIERS) do
        if level < t[1] then return t[2] end
    end
    return 0
end

-- Every Recruit, sorted into ready (no reasons left) and not ready (with the reasons). Alts, Alter
-- Egos and leaders are left out. A member with no join date or no OutlawOS is listed, not dropped.
function EKO:ReadyScan()
    local db = self:DB()
    local r = db.ready
    local t = now()
    local alts = (GuildOS.db and GuildOS.db.altLinks) or {}
    local idx = self:ReadyIndex()
    local TT = GuildOS.TrialTracker
    local ready, notReady, expired = {}, {}, {}
    local inWaveSet = {}
    for _, n in ipairs(r.wave) do inWaveSet[n] = true end
    for name, m in pairs(self:Roster()) do
        if m.rank == "Recruit" and not alts[name] and not self:IsLeader(name) then
            local mem = self:MemberRecord(name, m.full)
            local gos = (mem and mem.addonVersion) and true or false
            local joined = idx.join[name]
            local days = joined and math.floor((t - joined) / DAY) or nil
            local first = self:FirstLevel(name, m.level)
            local gained = (m.level or 0) - (first or m.level or 0)
            local newRules = EKO.NewRules(joined)
            local need = newRules and EKO.LevelNeed(m.level) or r.minLevels
            local online = m.online or (m.hoursOff or 0) <= r.onlineDays * 24
            local bounty = idx.bounty[name:lower()] or 0
            local lotw = idx.lotw[name:lower()] or false
            local tr = idx.trial[name]
            -- Discord: the newest of the trial's tick and the synced mark (EKO:DiscordOf).
            local discord = self:DiscordOf(name, tr)
            if discord == nil and tr then discord = false end
            local reasons = {}
            if not gos and not r.ignoreGos then reasons[#reasons + 1] = "No OutlawOS" end
            if not joined then
                reasons[#reasons + 1] = "No join date yet"
            elseif days < r.minDays then
                reasons[#reasons + 1] = string.format("Day %d of %d", days, r.minDays)
            end
            if gained < need then
                reasons[#reasons + 1] = string.format("+%d of %d levels", gained, need)
            end
            if not online then
                reasons[#reasons + 1] = string.format("Offline %d days", math.floor((m.hoursOff or 0) / 24))
            end
            -- The new rules (Recruits who joined Dec 7 or later) always need Discord, a Bounty Board clear, a LotW
            -- entry and a dungeon clear; earlier Recruits keep the filter buttons' choice.
            if newRules and discord ~= true then reasons[#reasons + 1] = (discord == false) and "Not in Discord" or "Discord not confirmed" end
            if (newRules or r.onlyBounty) and bounty == 0 then reasons[#reasons + 1] = "No Bounty Board clear" end
            if (newRules or r.onlyLotw) and not lotw then reasons[#reasons + 1] = "Not in this week's LotW" end
            if newRules and (idx.clears[name] or 0) == 0 then reasons[#reasons + 1] = "No dungeon clears" end
            if r.skip[name] and r.skip[name] > t then reasons[#reasons + 1] = "Skipped for now" end
            local item = { m = m, days = days, first = first, gained = gained, gos = gos,
                clears = idx.clears[name] or 0, bounty = bounty, lotw = lotw, discord = discord, reasons = reasons,
                trialKey = idx.trialKey[name] }
            if newRules and days and days > (r.maxDays or 14) and not inWaveSet[name] then
                -- Past the review window: off the list (counted, so the header can say how many).
                expired[#expired + 1] = item
            elseif #reasons == 0 then ready[#ready + 1] = item else notReady[#notReady + 1] = item end
        end
    end
    -- Active first: online right now ahead of seen within the window, then the ones who gained most.
    table.sort(ready, function(a, b)
        if r.sort == "name" then return a.m.name < b.m.name end
        if a.m.online ~= b.m.online then return a.m.online and true or false end
        if a.gained ~= b.gained then return a.gained > b.gained end
        return a.m.name < b.m.name
    end)
    table.sort(notReady, function(a, b) return a.m.name < b.m.name end)
    return { ready = ready, notReady = notReady, expired = expired }
end

-- The members who meet every rule (what Toolkit and the Now tab count).
function EKO:Candidates()
    return self:ReadyScan().ready
end

function EKO:WaveText()
    local db = self:DB()
    local names = {}
    for _, n in ipairs(db.ready.wave) do names[#names + 1] = n end
    if #names == 0 then return nil end
    local game = "Promotion wave! These Outlaws earned their Outlaw colors: " .. table.concat(names, ", ") .. "! Want to be next? Stay active and join our Discord: discord.gg/AdD9kFnQWu"
    local lines = {}
    for _, n in ipairs(names) do lines[#lines + 1] = "• " .. n end
    local discord = ":ekobadge: **Promotion Wave!** :ekobadge:\n\nThese Outlaws just earned their Outlaw colors! Congrats y'all! :ekoswords:\n\n"
        .. table.concat(lines, "\n")
        .. "\n\n**Want to be next?** 7+ days in the guild, stay active and leveling, and join the Discord and /register your character. Bounty Board clears and Location of the Week entries help too!\n\nSee you on the road, Outlaws! :ekoswords:"
    return "IN-GAME (" .. #game .. " characters; trim to 255 if needed):\n" .. game .. "\n\nDISCORD:\n" .. discord
end

-- The art version of Ready for Review (OutlawOS look, the Ready for Review mockup): a header card with the
-- rules, the Ready / Not Ready / In This Wave counts and Refresh roster, Copy announcement and Clear wave;
-- a filter row (Cleared Bounty Board, Submitted LOTW, Has Discord, Sort, Not ready) with a member search;
-- one table (class icon, name and class, Days, Levels, Last Online, OutlawOS, Discord, Clears, and Promote,
-- Nudge and Skip) with the wave above the ready rows and the not-ready rows (with their reasons) below when
-- shown; and a footer banner. Rows are made once and refilled, never rebuilt per refresh.
local function buildReadyArt(EKO, root)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, GOLD = { 0.98, 0.80, 0.42 }, GREEN = { 0.40, 0.85, 0.40 },
        DIM = { 0.50, 0.47, 0.42 }, BLUE = { 0.55, 0.62, 0.98 } }
    local refresh
    local search = ""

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
    local function tip(f, title, body)
        f:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function abtn(par, label, w, h, icon, size, arrow)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex("ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, size or 14, K.CREAM)
        local ih = math.min(18, h - 12)
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(ih, ih)
            b.icon:SetPoint("LEFT", 12, 0); b.label:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
        else b.label:SetPoint("LEFT", 12, 0) end
        if arrow then
            b.arrow = T(b, 12, K.CREAM, nil, "RIGHT"); b.arrow:SetPoint("RIGHT", -10, 0); b.arrow:SetText("v")
            b.label:SetPoint("RIGHT", b.arrow, "LEFT", -6, 0)
        end
        b.label:SetText(label or "")
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 28 + (self.icon and ih + 8 or 0) + (self.arrow and 18 or 0))) end
        function b:Center() self.label:ClearAllPoints(); if self.icon then self.label:SetPoint("CENTER", (ih + 8) / 2, 0); self.icon:ClearAllPoints(); self.icon:SetPoint("RIGHT", self.label, "LEFT", -8, 0) else self.label:SetPoint("CENTER") end end
        b:SetScript("OnDisable", function(self) self.label:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3]); self.face:SetAlpha(0.5) end)
        b:SetScript("OnEnable", function(self) self.label:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]); self.face:SetAlpha(1) end)
        return b
    end
    local function classIcon(tex, classFile)
        local tc = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
        if tc then
            tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"); tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        else
            tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    end
    local function className(classFile)
        return (LOCALIZED_CLASS_NAMES_MALE and classFile and LOCALIZED_CLASS_NAMES_MALE[classFile])
            or (classFile and (classFile:sub(1, 1) .. classFile:sub(2):lower())) or ""
    end
    local function classRGB(classFile)
        local c = (RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile])
        if c then return c.r, c.g, c.b end
        return K.IVORY[1], K.IVORY[2], K.IVORY[3]
    end

    ------------------------------------------------------------ header card
    local head = Art.Ornate(root, 22)
    head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(100)
    local hIc = head:CreateTexture(nil, "ARTWORK"); hIc:SetTexture("Interface\\Icons\\INV_Scroll_03"); hIc:SetSize(50, 50)
    hIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); hIc:SetPoint("LEFT", 18, 0)
    local hT = T(head, 22, K.HEAD, "serifBold"); hT:SetPoint("TOPLEFT", 82, -16); hT:SetText(L["READY FOR REVIEW"])
    local hRules = T(head, 13, K.IVORY); hRules:SetPoint("TOPLEFT", hT, "BOTTOMLEFT", 0, -10)
    hRules:SetWordWrap(true); hRules:SetJustifyV("TOP")
    local clearB = abtn(head, L["Clear wave"], 120, 34, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", 13); clearB:Fit(110)
    clearB:SetPoint("RIGHT", -16, 0)
    local copyB = abtn(head, L["Copy announcement"], 170, 34, "Interface\\Icons\\INV_Letter_15", 13); copyB:Fit(150)
    copyB:SetPoint("RIGHT", clearB, "LEFT", -10, 0)
    local refB = abtn(head, L["Refresh roster"], 140, 34, "Interface\\Buttons\\UI-RefreshButton", 13); refB:Fit(130)
    refB:SetPoint("RIGHT", copyB, "LEFT", -10, 0)
    local stats = CreateFrame("Frame", nil, head); stats:SetSize(270, 58); stats:SetPoint("RIGHT", refB, "LEFT", -18, 0)
    well(stats, 0.6)
    local statVals = {}
    local STATS = { { L["READY"], "Interface\\Icons\\INV_Misc_GroupNeedMore" }, { L["NOT READY"], "Interface\\Icons\\INV_Misc_PocketWatch_01" },
        { L["IN THIS WAVE"], "Interface\\Icons\\Spell_ChargePositive" } }
    for i, s in ipairs(STATS) do
        local x = (i - 1) * 90
        local lb = T(stats, 11, K.CREAM, nil, "CENTER"); lb:SetPoint("TOP", stats, "TOPLEFT", x + 45, -8); lb:SetText(s[1])
        local ic = stats:CreateTexture(nil, "ARTWORK"); ic:SetTexture(s[2]); ic:SetSize(16, 16); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local v = T(stats, 20, K.CREAM, "serifBold"); v:SetPoint("TOP", stats, "TOPLEFT", x + 53, -26)
        ic:SetPoint("RIGHT", v, "LEFT", -6, 0)
        statVals[i] = v
        if i > 1 then
            local d = stats:CreateTexture(nil, "ARTWORK"); d:SetColorTexture(0.85, 0.66, 0.30, 0.25); d:SetSize(1, 40); d:SetPoint("LEFT", stats, "LEFT", x, 0)
        end
    end
    hRules:SetPoint("RIGHT", stats, "LEFT", -14, 0)

    ------------------------------------------------------------ filters + search
    local fb = CreateFrame("Frame", nil, root); fb:SetHeight(38)
    fb:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -10); fb:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -10)
    local bountyB = abtn(fb, "", 200, 34, "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", 13, true)
    local lotwB = abtn(fb, "", 180, 34, "Interface\\Icons\\INV_Misc_Map_01", 13, true)
    local discB = abtn(fb, "", 150, 34, Art.Tex("discord_logo"), 13, true)
    local osB = abtn(fb, "", 170, 34, "Interface\\Icons\\INV_Misc_Gear_01", 13, true)
    local sortB = abtn(fb, "", 140, 34, "Interface\\Icons\\INV_Misc_Note_01", 13, true)
    local notB = abtn(fb, "", 170, 34, "Interface\\Icons\\INV_Misc_Spyglass_03", 13, true)
    bountyB:SetPoint("LEFT", 0, 0); lotwB:SetPoint("LEFT", bountyB, "RIGHT", 10, 0); discB:SetPoint("LEFT", lotwB, "RIGHT", 10, 0)
    osB:SetPoint("LEFT", discB, "RIGHT", 10, 0); sortB:SetPoint("LEFT", osB, "RIGHT", 10, 0); notB:SetPoint("LEFT", sortB, "RIGHT", 10, 0)
    local sbox = CreateFrame("EditBox", nil, fb); sbox:SetSize(300, 34); sbox:SetPoint("RIGHT", 0, 0); sbox:SetAutoFocus(false)
    sbox:SetTextInsets(34, 70, 0, 0); GuildOS:ApplyFont(sbox, 14); sbox:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]); sbox:SetMaxLetters(30)
    well(sbox)
    local sIc = sbox:CreateTexture(nil, "ARTWORK"); sIc:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); sIc:SetSize(16, 16); sIc:SetPoint("LEFT", 12, 0)
    sIc:SetVertexColor(0.98, 0.86, 0.58)
    local sHint = T(sbox, 14, K.DIM); sHint:SetPoint("LEFT", 34, 0); sHint:SetText(L["Search members..."])
    local sCount = T(sbox, 12, K.SOFT, nil, "RIGHT"); sCount:SetPoint("RIGHT", -12, 0)
    sbox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    sbox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    sbox:SetScript("OnTextChanged", function(self)
        search = strtrim(self:GetText() or ""):lower()
        sHint:SetShown((self:GetText() or "") == "")
        refresh()
    end)

    ------------------------------------------------------------ table card
    local foot = Art.Ornate(root, 22)
    foot:SetPoint("BOTTOMLEFT", 0, 0); foot:SetPoint("BOTTOMRIGHT", 0, 0); foot:SetHeight(64)
    local tc = Art.Ornate(root, 22)
    tc:SetPoint("TOPLEFT", fb, "BOTTOMLEFT", 0, -10); tc:SetPoint("TOPRIGHT", fb, "BOTTOMRIGHT", 0, -10)
    tc:SetPoint("BOTTOM", foot, "TOP", 0, 8)
    local COLS = { { L["Member"], 0 }, { L["Days"], 0.20 }, { L["Levels"], 0.255 }, { L["Last Online"], 0.37 }, { L["OutlawOS"], 0.465 },
        { L["Discord"], 0.545 }, { L["Clears"], 0.625 }, { L["Actions"], 0.68 } }
    local hdr = CreateFrame("Frame", nil, tc); hdr:SetHeight(30)
    hdr:SetPoint("TOPLEFT", 16, -12); hdr:SetPoint("TOPRIGHT", -26, -12)
    local hl = hdr:CreateTexture(nil, "BORDER"); hl:SetColorTexture(0.85, 0.66, 0.30, 0.35); hl:SetHeight(1); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    local hcells = {}
    for i, c in ipairs(COLS) do hcells[i] = T(hdr, 15, K.HEAD, "serifBold"); hcells[i]:SetText(c[1]) end
    local sf = CreateFrame("ScrollFrame", nil, tc)
    sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2); sf:SetPoint("BOTTOMRIGHT", -26, 14)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, tc); bar:SetWidth(8); bar:SetPoint("TOPRIGHT", -12, -46); bar:SetPoint("BOTTOMRIGHT", -12, 16)
    bar:SetOrientation("VERTICAL"); bar:SetMinMaxValues(0, 0); bar:SetValue(0)
    local barBg = bar:CreateTexture(nil, "BACKGROUND"); barBg:SetAllPoints(); barBg:SetColorTexture(0, 0, 0, 0.4)
    local thumb = bar:CreateTexture(nil, "ARTWORK"); thumb:SetColorTexture(0.85, 0.66, 0.30, 0.7); thumb:SetSize(8, 40); bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    local function setScroll(v)
        local max = math.max(0, child:GetHeight() - sf:GetHeight())
        v = math.min(max, math.max(0, v))
        bar:SetMinMaxValues(0, max); bar:SetValue(v); sf:SetVerticalScroll(v)
        bar:SetShown(max > 0)
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d) setScroll(self:GetVerticalScroll() - d * 120) end)

    local ROW, SEC = 40, 30
    local pool, secs = {}, {}
    local function placeCells(frame, cells, xo)
        local w = math.max(300, frame:GetWidth())
        for i, c in ipairs(COLS) do
            local x2 = COLS[i + 1] and COLS[i + 1][2] or 1
            if cells[i] then
                cells[i]:ClearAllPoints(); cells[i]:SetPoint("LEFT", frame, "LEFT", (xo or 0) + c[2] * w, 0); cells[i]:SetWidth((x2 - c[2]) * w - 8)
            end
        end
        return w
    end
    local function getRow(i)
        local r = pool[i]
        if r then return r end
        r = CreateFrame("Frame", nil, child); r:SetHeight(ROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.line = r:CreateTexture(nil, "BORDER"); r.line:SetColorTexture(1, 1, 1, 0.05); r.line:SetHeight(1); r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(28, 28); r.ic:SetPoint("LEFT", 6, 0)
        r.name = T(r, 15, K.IVORY); r.name:SetPoint("TOPLEFT", r.ic, "TOPRIGHT", 10, 3)
        r.cls = T(r, 12, K.SOFT); r.cls:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        r.c = {}
        for ci = 2, 7 do r.c[ci] = T(r, 15, K.IVORY) end
        r.gosIc = r:CreateTexture(nil, "ARTWORK"); r.gosIc:SetSize(16, 16)
        r.dIc = r:CreateTexture(nil, "ARTWORK"); r.dIc:SetSize(16, 16); r.dIc:SetTexture(Art.Tex("discord_logo"))
        -- The Discord cell is a switch: a click marks them on Discord or not (the addon cannot see the Discord).
        r.dBtn = CreateFrame("Button", nil, r); r.dBtn:SetSize(96, 26)
        local dhl = r.dBtn:CreateTexture(nil, "HIGHLIGHT"); dhl:SetAllPoints(); dhl:SetColorTexture(1, 0.85, 0.45, 0.12)
        r.dBtn:SetScript("OnClick", function(self)
            local it = self:GetParent().it
            if not (it and it.m) then return end
            local on = it.discord ~= true
            EKO:SetDiscordMark(it.m.name, on)
            GuildOS:Print(string.format("%s marked %s on Discord.", it.m.name, on and "as" or "as not"))
            refresh()
        end)
        r.dBtn:SetScript("OnEnter", function(self)
            local it = self:GetParent().it
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L["Discord"], 1, 0.82, 0.2)
            GameTooltip:AddLine((it and it.discord == true) and L["Click to mark them as NOT on Discord."] or L["Click to mark them as on Discord."], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        r.dBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.reason = T(r, 13, K.SOFT)
        r.promo = abtn(r, L["Promote"], 112, 30, "Interface\\Icons\\Spell_ChargePositive", 14); r.promo:Center()
        r.nudge = abtn(r, L["Nudge"], 112, 30, "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up", 14); r.nudge:Center()
        r.skip = abtn(r, L["Skip"], 112, 30, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", 14); r.skip:Center()
        r.promo:SetScript("OnClick", function(self) local m = self:GetParent().m; if not m then return end
            local rr = EKO:DB().ready
            table.insert(rr.wave, m.name)
            if GuildOS.GuildManager then GuildOS.GuildManager:Promote(m.full) end
            refresh() end)
        r.nudge:SetScript("OnClick", function(self) local m = self:GetParent().m; if not m then return end
            if SendChatMessage then SendChatMessage(NUDGE, "WHISPER", nil, m.full or m.name) end
            GuildOS:Print("Sent the Discord nudge to " .. m.name .. ".") end)
        r.skip:SetScript("OnClick", function(self) local m = self:GetParent().m; if not m then return end
            EKO:DB().ready.skip[m.name] = now() + 7 * DAY
            refresh() end)
        tip(r.promo, L["Promote"], L["Adds them to this wave and opens the game's guild window, where you set the rank."])
        tip(r.nudge, L["Nudge"], L["Whispers them the Discord link and to /register their character."])
        tip(r.skip, L["Skip"], L["Hides them from the list for 7 days."])
        pool[i] = r
        return r
    end
    local function getSec(i)
        local s = secs[i]
        if s then return s end
        s = CreateFrame("Frame", nil, child); s:SetHeight(SEC)
        s.t = T(s, 14, K.GOLD, "capsBold"); s.t:SetPoint("BOTTOMLEFT", 6, 6)
        secs[i] = s
        return s
    end
    local function fillRow(r, it, kind, y, idx)
        local m = it.m
        r.m, r.it = m, it
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y)
        r.bg:SetColorTexture(1, 1, 1, (idx % 2 == 0) and 0.03 or 0)
        classIcon(r.ic, m.class)
        r.name:SetText(m.name); r.name:SetTextColor(classRGB(m.class))
        r.cls:SetText(className(m.class))
        local w = math.max(300, child:GetWidth())
        local function at(fs, ci, dx) fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", COLS[ci][2] * w + (dx or 0), 0) end
        r.name:SetWidth(COLS[2][2] * w - 50); r.cls:SetWidth(COLS[2][2] * w - 50)
        local dim = kind == "not"
        local col = dim and K.SOFT or K.IVORY
        local first = it.first or m.level
        local vals = { nil, it.days and tostring(it.days) or "?", string.format("%d > %d (+%d)", first or 0, m.level or 0, it.gained or 0),
            hoursText(m), it.gos and L["Yes"] or L["No"], (it.discord == true and L["Yes"]) or (it.discord == false and L["No"]) or L["Not set"],
            tostring(it.clears or 0) }
        for ci = 2, 7 do
            local dx = (ci == 5 or ci == 6) and 22 or 0
            at(r.c[ci], ci, dx); r.c[ci]:SetText(vals[ci]); r.c[ci]:SetTextColor(col[1], col[2], col[3])
        end
        r.gosIc:ClearAllPoints(); r.gosIc:SetPoint("LEFT", r, "LEFT", COLS[5][2] * w, 0)
        r.gosIc:SetTexture(it.gos and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
        r.dIc:ClearAllPoints(); r.dIc:SetPoint("LEFT", r, "LEFT", COLS[6][2] * w, 0)
        r.dIc:SetDesaturated(it.discord ~= true); r.dIc:SetAlpha(it.discord == true and 1 or 0.55)
        r.dBtn:ClearAllPoints(); r.dBtn:SetPoint("LEFT", r, "LEFT", COLS[6][2] * w - 6, 0)
        if it.discord == nil then r.c[6]:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3]) end
        local ax = COLS[8][2] * w
        r.promo:ClearAllPoints(); r.nudge:ClearAllPoints(); r.skip:ClearAllPoints(); r.reason:ClearAllPoints()
        if kind == "ready" then
            r.promo:SetPoint("LEFT", r, "LEFT", ax, 0); r.nudge:SetPoint("LEFT", r.promo, "RIGHT", 18, 0); r.skip:SetPoint("LEFT", r.nudge, "RIGHT", 18, 0)
            r.promo:Show(); r.nudge:Show(); r.skip:Show(); r.reason:Hide()
            r.promo.label:SetText(L["Promote"]); r.promo:Enable()
        elseif kind == "wave" then
            r.promo:SetPoint("LEFT", r, "LEFT", ax, 0); r.promo:Show(); r.nudge:Hide(); r.skip:Hide()
            r.promo:Disable(); r.promo.label:SetText(L["Promote"])
            r.reason:SetPoint("LEFT", r.promo, "RIGHT", 18, 0); r.reason:SetWidth(w - ax - 140); r.reason:Show()
            if it.done then r.reason:SetText(GuildOS.Esc("66dd66") .. L["Promoted in game"] .. "|r")
            else r.reason:SetText(GuildOS.Esc("ffd060") .. L["In the wave, still a Recruit in game"] .. "|r") end
        else
            r.promo:Hide(); r.nudge:Hide(); r.skip:Hide()
            r.reason:SetPoint("LEFT", r, "LEFT", ax, 0); r.reason:SetWidth(w - ax - 10); r.reason:Show()
            r.reason:SetText(table.concat(it.reasons or {}, ", "))
        end
        r:Show()
    end

    ------------------------------------------------------------ footer
    local fIc = foot:CreateTexture(nil, "ARTWORK"); fIc:SetTexture("Interface\\Icons\\INV_Feather_05"); fIc:SetSize(40, 40)
    fIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); fIc:SetPoint("LEFT", 22, 0)
    local fT = T(foot, 18, K.HEAD, "serifBold"); fT:SetPoint("TOPLEFT", 78, -12); fT:SetText(L["PROMOTE  \194\183  NUDGE  \194\183  GROW"])
    local fS = T(foot, 13, K.IVORY); fS:SetPoint("TOPLEFT", fT, "BOTTOMLEFT", 0, -4); fS:SetText(L["Build your team. Keep your roster strong."])
    local info = CreateFrame("Frame", nil, foot); info:SetSize(420, 44); info:SetPoint("RIGHT", -16, 0); well(info, 0.6)
    local iIc = info:CreateTexture(nil, "ARTWORK"); iIc:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertOther"); iIc:SetSize(20, 20); iIc:SetPoint("LEFT", 12, 0)
    local iT = T(info, 12, K.IVORY); iT:SetPoint("LEFT", iIc, "RIGHT", 10, 0); iT:SetPoint("RIGHT", -10, 0); iT:SetWordWrap(true)
    iT:SetText(L["Promote through the game's guild window. OutlawOS tracks progress and builds your waves."])
    local pastB = abtn(foot, L["Past Waves"], 120, 32, "Interface\\Icons\\INV_Misc_Book_09", 13); pastB:Fit(110)
    pastB:SetPoint("RIGHT", info, "LEFT", -12, 0)
    pastB:SetScript("OnClick", function()
        local r = EKO:DB().ready
        local out = {}
        for _, p in ipairs(r.past or {}) do out[#out + 1] = string.format("%s: %s", GuildOS:DateText(p.at, "/%m/%d"), table.concat(p.names, ", ")) end
        GuildOS:ShowExportPopup(L["Past waves"], #out > 0 and table.concat(out, "\n") or L["No waves cleared yet."], 300)
    end)

    ------------------------------------------------------------ actions
    copyB:SetScript("OnClick", function()
        local txt = EKO:WaveText()
        if not txt then GuildOS:Print("Nobody in this promotion wave yet: use Promote on a row first.") return end
        GuildOS:ShowExportPopup("Promotion wave", txt)
    end)
    tip(copyB, L["Copy announcement"], L["The Promotion Wave post for guild chat and Discord, with everyone in this wave."])
    clearB:SetScript("OnClick", function()
        local r = EKO:DB().ready
        if #r.wave > 0 then
            local names = {}
            for _, n in ipairs(r.wave) do names[#names + 1] = n end
            table.insert(r.past, 1, { at = now(), names = names })
        end
        r.wave = {}
        refresh()
    end)
    tip(clearB, L["Clear wave"], L["Saves this wave to Past Waves and starts a new one. Do it after you post the announcement."])
    refB:SetScript("OnClick", function()
        if GuildRoster then GuildRoster() end
        if GuildOS.Compat and GuildOS.Compat.After then GuildOS.Compat.After(2, function() refresh() end) end
        refresh()
    end)
    bountyB:SetScript("OnClick", function() local r = EKO:DB().ready; r.onlyBounty = not r.onlyBounty; refresh() end)
    lotwB:SetScript("OnClick", function() local r = EKO:DB().ready; r.onlyLotw = not r.onlyLotw; refresh() end)
    discB:SetScript("OnClick", function() local r = EKO:DB().ready; local nx = { any = "yes", yes = "no", no = "any" }; r.discordFilter = nx[r.discordFilter] or "any"; refresh() end)
    sortB:SetScript("OnClick", function() local r = EKO:DB().ready; r.sort = (r.sort == "name") and "gained" or "name"; refresh() end)
    notB:SetScript("OnClick", function() local r = EKO:DB().ready; r.showNotReady = not r.showNotReady; refresh() end)
    osB:SetScript("OnClick", function() local r = EKO:DB().ready; r.ignoreGos = not r.ignoreGos; refresh() end)
    tip(osB, "OutlawOS", "Required: a Recruit must have OutlawOS installed to be ready. Ignored: the list shows who would be ready if they had it installed (the OutlawOS column still shows who has it).")
    tip(bountyB, L["Cleared Bounty Board"], L["On (the new rule): a Bounty Board clear is required to count as ready."])
    tip(lotwB, L["Submitted LOTW"], L["On (the new rule): being in this week's Location of the Week is required to count as ready."])
    tip(discB, L["Has Discord"], L["Any, yes or no. It comes from the Discord tick on their trial."])
    tip(sortB, L["Sort"], L["A to Z, or online first and most levels gained."])
    tip(notB, L["Not ready"], L["Shown: lists the Recruits who aren't ready yet, with the reason."])

    local function passesDiscord(it, mode)
        if mode == "yes" then return it.discord == true end
        if mode == "no" then return it.discord == false end
        return true
    end
    local function match(it) return search == "" or (it.m.name or ""):lower():find(search, 1, true) end

    refresh = function()
        local db = EKO:DB()
        if not db then return end
        local r = db.ready
        local scan = EKO:ReadyScan()
        local roster = EKO:Roster()
        r.discordFilter = r.discordFilter or "any"
        bountyB.label:SetText(L["Cleared Bounty Board: "] .. (r.onlyBounty and L["On"] or L["Off"]))
        lotwB.label:SetText(L["Submitted LOTW: "] .. (r.onlyLotw and L["On"] or L["Off"]))
        discB.label:SetText(L["Has Discord: "] .. ({ any = L["Any"], yes = L["Yes"], no = L["No"] })[r.discordFilter])
        sortB.label:SetText(L["Sort: "] .. (r.sort == "name" and L["A to Z"] or L["Most levels"]))
        notB.label:SetText(L["Not ready: "] .. (r.showNotReady and L["Shown"] or L["Hidden"]))
        osB.label:SetText("OutlawOS: " .. (r.ignoreGos and "Ignored" or "Required"))
        for _, b in ipairs({ bountyB, lotwB, discB, osB, sortB, notB }) do b:Fit(120) end
        hRules:SetText(string.format("Joined Dec 7 or later: day %d to %d  \194\183  levels gained under 20 = 10, 30 = 7, 40 = 5, 50 = 3, 55 = 1  \194\183  OutlawOS and Discord  \194\183  LotW, Bounty Board, dungeons\nEarlier Recruits: %d+ days  \194\183  %d+ levels gained  \194\183  OutlawOS  \194\183  online in the last %d days%s",
            r.minDays, r.maxDays or 14, r.minDays, r.minLevels, r.onlineDays,
            (#(scan.expired or {}) > 0) and string.format("  \194\183  |cffb9ab8e%d new Recruit%s past day %d, off the list|r", #scan.expired, #scan.expired == 1 and "" or "s", r.maxDays or 14) or ""))

        local inWave, waveItems = {}, {}
        local byName = {}
        for _, it in ipairs(scan.ready) do byName[it.m.name] = it end
        for _, it in ipairs(scan.notReady) do byName[it.m.name] = it end
        for _, n in ipairs(r.wave) do
            inWave[n] = true
            local m = roster[n]
            local it = byName[n] or (m and { m = m, gained = 0, clears = 0 }) or { m = { name = n, level = 0 }, gained = 0, clears = 0 }
            local w = {}
            for k, v in pairs(it) do w[k] = v end
            w.done = m and m.rank ~= "Recruit"
            if match(w) then waveItems[#waveItems + 1] = w end
        end
        local readyShown, notShown, readyAll = {}, {}, 0
        for _, it in ipairs(scan.ready) do
            if not inWave[it.m.name] and passesDiscord(it, r.discordFilter) then
                readyAll = readyAll + 1
                if match(it) then readyShown[#readyShown + 1] = it end
            end
        end
        if r.showNotReady then
            for _, it in ipairs(scan.notReady) do
                if not inWave[it.m.name] and passesDiscord(it, r.discordFilter) and match(it) then notShown[#notShown + 1] = it end
            end
        end
        statVals[1]:SetText(#scan.ready); statVals[2]:SetText(#scan.notReady); statVals[3]:SetText(#r.wave)
        sCount:SetText(#readyShown .. " / " .. readyAll)
        clearB:SetEnabled(#r.wave > 0); copyB:SetEnabled(#r.wave > 0)

        child:SetWidth(math.max(300, sf:GetWidth()))
        placeCells(hdr, hcells, 0)
        local y, ri, si = 0, 0, 0
        local function section(text)
            si = si + 1
            local s = getSec(si)
            s:ClearAllPoints(); s:SetPoint("TOPLEFT", 0, -y); s:SetPoint("TOPRIGHT", 0, -y); s.t:SetText(text); s:Show()
            y = y + SEC
        end
        local twoSections = #waveItems > 0 or r.showNotReady
        if #waveItems > 0 then
            section(string.format(L["IN THIS WAVE (%d)"], #waveItems))
            for i, it in ipairs(waveItems) do ri = ri + 1; fillRow(getRow(ri), it, "wave", y, i); y = y + ROW end
        end
        if twoSections then section(string.format(L["READY (%d)"], #readyShown)) end
        for i, it in ipairs(readyShown) do ri = ri + 1; fillRow(getRow(ri), it, "ready", y, i); y = y + ROW end
        if #readyShown == 0 then
            si = si + 1
            local s = getSec(si)
            s:ClearAllPoints(); s:SetPoint("TOPLEFT", 0, -y); s:SetPoint("TOPRIGHT", 0, -y)
            s.t:SetText(search ~= "" and L["Nobody ready matches that name."] or L["Nobody is ready right now."]); s:Show()
            y = y + SEC
        end
        if r.showNotReady then
            section(string.format(L["NOT READY (%d)"], #notShown))
            for i, it in ipairs(notShown) do ri = ri + 1; fillRow(getRow(ri), it, "not", y, i); y = y + ROW end
        end
        for i = ri + 1, #pool do pool[i]:Hide(); pool[i].m = nil end
        for i = si + 1, #secs do secs[i]:Hide() end
        child:SetHeight(math.max(10, y + 6))
        setScroll(sf:GetVerticalScroll())
    end
    tc:SetScript("OnSizeChanged", function() if root:IsVisible() then refresh() end end)
    root:HookScript("OnShow", function() refresh() end)
    return refresh
end

function EKO:BuildReadySub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
        local ok, res = pcall(buildReadyArt, self, root)
        if ok and res then return res end
        root:Hide()
        if not ok then GuildOS:Print("OutlawOS Ready for Review (art): " .. tostring(res)) end
    end
    local UI, C = GuildOS.UI, GuildOS.Colors
    local intro = UI:CreateText(panel, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    intro:SetPoint("TOPLEFT", 0, -4)
    local copyBtn = UI:CreateButton(panel, "Copy announcement", 150, 22)
    copyBtn:SetPoint("TOPRIGHT", 0, 0)
    local clearBtn = UI:CreateButton(panel, "Clear wave", 90, 22)
    clearBtn:SetPoint("RIGHT", copyBtn, "LEFT", -6, 0)
    local refreshBtn = UI:CreateButton(panel, "Refresh roster", 120, 22)
    refreshBtn:SetPoint("RIGHT", clearBtn, "LEFT", -6, 0)
    local refresh
    -- Filters and sort: toggles that narrow the list, and the order it is shown in.
    local bountyBtn = UI:CreateButton(panel, "", 190, 22)
    bountyBtn:SetPoint("TOPLEFT", 0, -30)
    local lotwBtn = UI:CreateButton(panel, "", 170, 22)
    lotwBtn:SetPoint("LEFT", bountyBtn, "RIGHT", 6, 0)
    local discordBtn = UI:CreateButton(panel, "", 150, 22)
    discordBtn:SetPoint("LEFT", lotwBtn, "RIGHT", 6, 0)
    local sortBtn = UI:CreateButton(panel, "", 130, 22)
    sortBtn:SetPoint("LEFT", discordBtn, "RIGHT", 6, 0)
    local notReadyBtn = UI:CreateButton(panel, "", 170, 22)
    notReadyBtn:SetPoint("LEFT", sortBtn, "RIGHT", 6, 0)
    bountyBtn:SetScript("OnClick", function()
        local r = EKO:DB().ready
        r.onlyBounty = not r.onlyBounty
        refresh()
    end)
    lotwBtn:SetScript("OnClick", function()
        local r = EKO:DB().ready
        r.onlyLotw = not r.onlyLotw
        refresh()
    end)
    discordBtn:SetScript("OnClick", function()
        local r = EKO:DB().ready
        local nextOf = { any = "yes", yes = "no", no = "any" }
        r.discordFilter = nextOf[r.discordFilter] or "any"
        refresh()
    end)
    sortBtn:SetScript("OnClick", function()
        local r = EKO:DB().ready
        r.sort = (r.sort == "name") and "gained" or "name"
        refresh()
    end)
    notReadyBtn:SetScript("OnClick", function()
        local r = EKO:DB().ready
        r.showNotReady = not r.showNotReady
        refresh()
    end)
    refreshBtn:SetScript("OnClick", function()
        if GuildRoster then GuildRoster() end
        if GuildOS.Compat and GuildOS.Compat.After then GuildOS.Compat.After(2, function() refresh() end) end
        refresh()
    end)
    local _, child = makeList(panel, "GuildOSEKOReadyScroll", 58)

    copyBtn:SetScript("OnClick", function()
        local txt = EKO:WaveText()
        if not txt then GuildOS:Print("Nobody in this promotion wave yet: use Promote on a row first.") return end
        GuildOS:ShowExportPopup("Promotion wave", txt)
    end)
    clearBtn:SetScript("OnClick", function()
        local r = EKO:DB().ready
        -- Keep the wave as it was sent, so the history shows who it was.
        if #r.wave > 0 then
            local names = {}
            for _, n in ipairs(r.wave) do names[#names + 1] = n end
            table.insert(r.past, 1, { at = now(), names = names })
        end
        r.wave = {}
        refresh()
    end)

    local function passesDiscord(item, mode)
        if mode == "yes" then return item.discord == true end
        if mode == "no" then return item.discord == false end
        return true
    end

    refresh = function()
        local db = EKO:DB()
        if not db then return end
        clear(child)
        local r = db.ready
        local scan = EKO:ReadyScan()
        local roster = EKO:Roster()

        -- The wave: who is in it, and whether the game has them as Outlaws yet.
        local waveRows, promoted, waiting = {}, 0, 0
        for _, n in ipairs(r.wave) do
            local m = roster[n]
            local done = m and m.rank ~= "Recruit"
            if done then promoted = promoted + 1 else waiting = waiting + 1 end
            waveRows[#waveRows + 1] = { name = n, m = m, done = done }
        end

        local readyShown, notShown = {}, {}
        local inWave = {}
        for _, n in ipairs(r.wave) do inWave[n] = true end
        for _, it in ipairs(scan.ready) do
            if not inWave[it.m.name] and passesDiscord(it, r.discordFilter) then readyShown[#readyShown + 1] = it end
        end
        if r.showNotReady then
            for _, it in ipairs(scan.notReady) do
                if not inWave[it.m.name] and passesDiscord(it, r.discordFilter) then notShown[#notShown + 1] = it end
            end
        end

        intro:SetText(string.format("%d ready, %d not ready. In this wave: %d (%d promoted in game, %d still Recruits). Rules: %d+ days, %d+ levels gained, online in the last %d days, OutlawOS. Recruits who joined Dec 7 or later: day %d to %d, levels gained by tier (under 20 = 10, 30 = 7, 40 = 5, 50 = 3, 55 = 1), Discord, LotW, Bounty Board and dungeon clears; %d past day %d are off the list.",
            #scan.ready, #scan.notReady, #r.wave, promoted, waiting, r.minDays, r.minLevels, r.onlineDays, r.minDays, r.maxDays or 14, #(scan.expired or {}), r.maxDays or 14))
        bountyBtn.label:SetText(r.onlyBounty and "Cleared Bounty Board: on" or "Cleared Bounty Board: off")
        lotwBtn.label:SetText(r.onlyLotw and "Submitted LOTW: on" or "Submitted LOTW: off")
        local discordLabel = { any = "Has Discord: any", yes = "Has Discord: yes", no = "Has Discord: no" }
        discordBtn.label:SetText(discordLabel[r.discordFilter] or discordLabel.any)
        sortBtn.label:SetText(r.sort == "name" and "Sort: A to Z" or "Sort: active first")
        notReadyBtn.label:SetText(r.showNotReady and "Not ready: shown" or "Not ready: hidden")

        local cols = { { "MEMBER", 4 }, { "DAYS", 190 }, { "LEVELS", 240 }, { "LAST ONLINE", 330 },
            { "OUTLAWOS", 430 }, { "DISCORD", 500 }, { "CLEARS", 580 } }
        local y = 0
        local function sectionTitle(text)
            local t = UI:CreateText(child, text, 10, C.gold.r, C.gold.g, C.gold.b)
            t:SetPoint("TOPLEFT", 4, -(y + 6))
            y = y + 22
        end
        local function discordText(d)
            if d == true then return GuildOS.Esc("66dd66") .. "yes|r" end
            if d == false then return GuildOS.Esc("888888") .. "no|r" end
            return GuildOS.Esc("888888") .. "not on a trial|r"
        end

        -- In this wave: stays on the list until it is cleared, with whether the game has promoted them.
        if #waveRows > 0 then
            sectionTitle("IN THIS WAVE")
            header(child, cols, y)
            y = y + 22
            for i, w in ipairs(waveRows) do
                local row = newRow(child, y, i, 28)
                local m = w.m
                cell(row, m and classColored(m) or w.name, 4, 180)
                cell(row, w.done and (GuildOS.Esc("66dd66") .. "promoted in game|r") or (GuildOS.Esc("ffaa33") .. "waiting for rank change|r"), 190, 260)
                local remove = UI:CreateButton(row, "Remove", 80, 22)
                remove:SetPoint("LEFT", 640, 0)
                remove:SetScript("OnClick", function()
                    local keep = {}
                    for _, n in ipairs(r.wave) do if n ~= w.name then keep[#keep + 1] = n end end
                    r.wave = keep
                    refresh()
                end)
                y = y + 30
            end
            y = y + 8
        end

        -- Ready: every rule met, not yet in the wave.
        sectionTitle("READY (" .. #readyShown .. ")")
        header(child, cols, y)
        y = y + 22
        for i, it in ipairs(readyShown) do
            local m = it.m
            local row = newRow(child, y, i, 28)
            cell(row, classColored(m), 4, 180)
            cell(row, tostring(it.days), 190, 45)
            cell(row, string.format("%d > %d (+%d)", it.first or m.level, m.level, it.gained), 240, 85)
            cell(row, hoursText(m), 330, 95, C.textDim.r, C.textDim.g, C.textDim.b)
            cell(row, it.gos and GuildOS.Esc("66dd66") .. "yes|r" or GuildOS.Esc("888888") .. "no|r", 430, 60)
            cell(row, discordText(it.discord), 500, 80)
            cell(row, tostring(it.clears), 580, 50)
            local promo = UI:CreateButton(row, "Promote", 80, 22)
            promo:SetPoint("LEFT", 640, 0)
            promo:SetScript("OnClick", function()
                table.insert(r.wave, m.name)
                if GuildOS.GuildManager then GuildOS.GuildManager:Promote(m.full) end
                refresh()
            end)
            local nudge = UI:CreateButton(row, "Nudge", 64, 22)
            nudge:SetPoint("LEFT", promo, "RIGHT", 6, 0)
            nudge:SetScript("OnClick", function()
                if SendChatMessage then SendChatMessage(NUDGE, "WHISPER", nil, m.full or m.name) end
                GuildOS:Print("Sent the Discord nudge to " .. m.name .. ".")
            end)
            local skip = UI:CreateButton(row, "Skip", 54, 22)
            skip:SetPoint("LEFT", nudge, "RIGHT", 6, 0)
            skip:SetScript("OnClick", function()
                r.skip[m.name] = now() + 7 * DAY
                refresh()
            end)
            y = y + 30
        end
        if #readyShown == 0 then
            local e = UI:CreateText(child, "Nobody is ready right now.", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            e:SetPoint("TOPLEFT", 4, -(y + 6))
            y = y + 24
        end

        -- Not ready: why each one is not on the list yet.
        if r.showNotReady then
            y = y + 8
            sectionTitle("NOT READY (" .. #notShown .. ")")
            header(child, cols, y)
            y = y + 22
            for i, it in ipairs(notShown) do
                local m = it.m
                local row = newRow(child, y, i, 28)
                cell(row, classColored(m), 4, 180)
                cell(row, it.days and tostring(it.days) or "?", 190, 45, C.textDim.r, C.textDim.g, C.textDim.b)
                cell(row, string.format("%d > %d (+%d)", it.first or m.level, m.level, it.gained), 240, 85, C.textDim.r, C.textDim.g, C.textDim.b)
                cell(row, hoursText(m), 330, 95, C.textDim.r, C.textDim.g, C.textDim.b)
                cell(row, it.gos and "yes" or "no", 430, 60, C.textDim.r, C.textDim.g, C.textDim.b)
                cell(row, discordText(it.discord), 500, 80)
                cell(row, tostring(it.clears), 580, 50, C.textDim.r, C.textDim.g, C.textDim.b)
                cell(row, table.concat(it.reasons, ", "), 640, 500, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                y = y + 30
            end
        end

        -- Past waves: who each one was, and when it was cleared.
        if #r.past > 0 then
            y = y + 8
            sectionTitle("PAST WAVES")
            for _, p in ipairs(r.past) do
                local line = UI:CreateText(child, string.format("%s: %s", GuildOS:DateText(p.at, "/%m/%d"), table.concat(p.names, ", ")),
                    11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                line:SetPoint("TOPLEFT", 4, -y)
                line:SetWidth(1400)
                line:SetJustifyH("LEFT")
                y = y + 18
            end
        end

        local foot = UI:CreateText(child, "Promote opens the game's guild window (rank changes are Blizzard-protected) and adds them to the wave. The wave shows who is promoted once the game agrees. Skip hides someone for 7 days. Has Discord comes from the Discord tick on their trial; members not on a trial show as not on a trial. Clears = dungeon clears OutlawOS logged.", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        foot:SetPoint("TOPLEFT", 4, -(y + 8))
        foot:SetPoint("TOPRIGHT", -4, -(y + 8))
        foot:SetJustifyH("LEFT")
        child:SetHeight(y + 80)
    end
    return refresh
end

----------------------------------------------------------------------
-- Suggestions (Leadership tab), EKO's version: what needs a leader today.
--   Needs attention / Trials ending soon / Promotion candidates / Cleanup
-- Trial OK / X here change this client only, with no whole-list broadcast (that disconnected the
-- client on Nov 21); the other officers get them with the next normal trial sync.
----------------------------------------------------------------------
EKO.SOON_DAYS = 3        -- "ending soon": trials ending within this many days
EKO.CLEANUP_DAYS = 14    -- Recruits offline this long are cleanup candidates
EKO.LEADER_AWAY_DAYS = 3 -- leaders not seen this long get flagged
local SECTION_MAX = 25   -- rows shown per section before "+N more"

local function setTrial(key, status)
    local TT = GuildOS.TrialTracker
    local t = GuildOS.db and GuildOS.db.trials and GuildOS.db.trials[key]
    if not (TT and t and GuildOS:IsOfficer()) then return false end
    t.status = status
    t.resolvedDate = now()
    t.resolvedBy = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player")
    if TT.RefreshUI then GuildOS:SafeCall(function() TT:RefreshUI() end) end
    return true
end

-- Whether a Recruit meets the Ready for Review rules (days, levels gained, online lately).
function EKO:MeetsRules(m)
    local r = self:DB().ready
    local joined = self:JoinedAt(m.name)
    local days = joined and math.floor((now() - joined) / DAY) or 0
    local first = self:FirstLevel(m.name, m.level)
    local gained = (m.level or 0) - (first or m.level or 0)
    local online = m.online or (m.hoursOff or 0) <= r.onlineDays * 24
    local need = EKO.NewRules(joined) and EKO.LevelNeed(m.level) or r.minLevels
    return days >= r.minDays and gained >= need and online, gained, days
end

-- The keys a roster line may be saved under (short name, full name, the realm-keyed form).
local function nameKeys(name, full)
    local keys, seen = {}, {}
    local function add(k) if k and not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    add(name); add(full)
    pcall(function()
        add(GuildOS:GetPlayerKey(name, full and full:match("%-(.+)$") or GetRealmName()))
        if full then add(GuildOS:KeyOfRosterName(full)) end
    end)
    return keys
end

-- Cleanup is for the main character only: an Alter Ego, or any character linked as somebody's alt, is never
-- offered, and neither is a main whose linked alt has been online inside the cleanup window (the player is active).
function EKO:IsAltOrActiveGroup(name, full, roster)
    local alts = (GuildOS.db and GuildOS.db.altLinks) or {}
    local keys = nameKeys(name, full)
    for _, k in ipairs(keys) do if alts[k] then return true end end
    local lim = self.CLEANUP_DAYS * 24
    for _, k0 in ipairs(keys) do
        local ok, group = pcall(GuildOS.GetLinkedChars, GuildOS, k0)
        if ok and type(group) == "table" and #group > 1 then
            for _, gk in ipairs(group) do
                local sn = tostring(gk):match("^([^%-]+)") or tostring(gk)
                local gm = sn ~= name and roster and roster[sn]
                if gm and (gm.online or (gm.hoursOff or 1e9) < lim) then return true end
            end
        end
    end
    return false
end

-- Held back from every cleanup and inactivity list (1.51.62: every one of them, through GuildOS:CleanupHold):
--   * a member (or a linked alt) with an OutlawOS officer note (other than a removal flag), or a trial note an officer
--     wrote (not the automatic "Extended N days"): an officer wrote it down for a reason;
--   * a leave request that has not run out;
--   * a guild note or officer note in the game that says they are away (school, classes, deployed, vacation, LOA...);
--   * an officer of the guild.
-- The second value says which, for a tooltip or a count.
EKO.HOLD_WORDS = { "away", "vacation", "hiatus", "afk", "break", "holiday", "irl", "travel", "deployed", "deployment",
    "school", "class", "college", "university", "exam", "loa", "leave", "military", "army", "navy", "medical", "hospital",
    "surgery", "baby", "maternity", "paternity", "offshore", "keep", "exempt", "do not kick", "don't kick", "dont kick",
    "do not remove", "don't remove", "dont remove", "returning", "be back", "brb" }
local holdNotes, holdNotesAt = {}, 0
local function rosterNotes()
    local t = GetTime and GetTime() or 0
    if t - holdNotesAt < 20 and next(holdNotes) then return holdNotes end
    holdNotes, holdNotesAt = {}, t
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    local maxRank = (GuildOS.db and GuildOS.db.settings and GuildOS.db.settings.officerMaxRank) or 1
    for i = 1, n do
        local nm, _, rankIndex, _, _, _, note, offNote = GetGuildRosterInfo(i)
        local sn = nm and (nm:match("^([^-]+)") or nm)
        if sn then holdNotes[sn:lower()] = { note = note or "", off = offNote or "", officer = rankIndex ~= nil and rankIndex <= maxRank } end
    end
    return holdNotes
end
function EKO:NoteSaysAway(text)
    text = tostring(text or ""):lower()
    if text == "" or text:find("flagged for possible removal", 1, true) then return false end
    for _, w in ipairs(self.HOLD_WORDS) do
        if w:find(" ", 1, true) or w:find("'", 1, true) then
            if text:find(w, 1, true) then return true end
        elseif text:find("%f[%a]" .. w .. "%f[%A]") or text:find("%f[%a]" .. w .. "e?s%f[%A]") then
            return true   -- whole words (and plurals): "classes", not "Classic"; "break", not "breakfast"
        end
    end
    return false
end
function EKO:HeldFromCleanup(name, full)
    local db = GuildOS.db
    if not db then return false end
    do  -- the game's own notes and rank
        local r = rosterNotes()[tostring(name or ""):lower()]
        if r then
            if r.officer then return true, "officer" end
            if self:NoteSaysAway(r.off) then return true, "officer note: " .. r.off end
            if self:NoteSaysAway(r.note) then return true, "guild note: " .. r.note end
        end
    end
    local keys, seen = {}, {}
    local function add(k) if k and not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    add(name); add(full)
    pcall(function()
        add(GuildOS:GetPlayerKey(name, full and full:match("%-(.+)$") or GetRealmName()))
        if full then add(GuildOS:KeyOfRosterName(full)) end
    end)
    local n0 = #keys
    for i = 1, n0 do
        local ok, group = pcall(GuildOS.GetLinkedChars, GuildOS, keys[i])
        if ok and type(group) == "table" then for _, k in ipairs(group) do add(k) end end
    end
    local on, tr = db.officerNotes, db.trials
    -- A note that flags someone for removal is the opposite of a hold ("Inactive 7+ days. Flagged for possible removal.").
    local function flag(txt) return txt:lower():find("flagged for possible removal", 1, true) ~= nil end
    for _, k in ipairs(keys) do
        local o = on and on[k]
        if type(o) == "table" and type(o.notes) == "table" then
            for _, n in ipairs(o.notes) do
                local txt = type(n) == "table" and n.text
                if type(txt) == "string" and txt ~= "" and not flag(txt) then return true, "officer note: " .. txt end
            end
        end
        local t = tr and tr[k]
        if type(t) == "table" and type(t.notes) == "table" then
            for _, n in ipairs(t.notes) do
                local txt = type(n) == "table" and n.text
                if type(txt) == "string" and txt ~= "" and not txt:find("^Extended %d") and not flag(txt) then return true, "trial note: " .. txt end
            end
        end
    end
    local Lv = GuildOS.Leave
    if Lv and Lv.Of then
        for _, k in ipairs(keys) do
            local ok, v = pcall(Lv.Of, k)
            if ok and type(v) == "table" and (tonumber(v.u) or 0) > now() then return true, "on leave until " .. date("%b %d", v.u) end
        end
    end
    return false
end

-- Everything the page shows, worked out from the live roster.
function EKO:SuggestData()
    local TT = GuildOS.TrialTracker
    local roster = self:Roster()
    local alts = (GuildOS.db and GuildOS.db.altLinks) or {}
    local t = now()
    local d = { soon = {}, cleanup = {}, leadersAway = {}, noGuildOSOnline = {}, noGuildOS = 0, total = 0, ready = 0 }
    for name, m in pairs(roster) do
        d.total = d.total + 1
        local rec = self:MemberRecord(name, m.full)
        if not (rec and rec.addonVersion) then
            d.noGuildOS = d.noGuildOS + 1
            if m.online then d.noGuildOSOnline[#d.noGuildOSOnline + 1] = name end
        end
        if m.rank == "Recruit" then
            local key = GuildOS.db.trials and (GuildOS.db.trials[name] and name or (m.full and GuildOS.db.trials[m.full] and m.full)) or nil
            local tr = key and GuildOS.db.trials[key]
            if tr and TT and TT:IsUnresolved(tr) then
                local left = TT:EndOf(tr) - t
                local meets, gained = false, 0
                if left <= self.SOON_DAYS * DAY then meets, gained = self:MeetsRules(m) end
                if left <= 0 and gained <= 0 and m.rank ~= "Alter Ego" and not self:IsAltOrActiveGroup(name, m.full, roster) and not self:HeldFromCleanup(name, m.full) then
                    d.cleanup[#d.cleanup + 1] = { m = m, why = "trial over, 0 levels gained" }
                    m.ekoCleanup = true
                end
            end
            if not m.ekoCleanup and not m.online and (m.hoursOff or 0) >= self.CLEANUP_DAYS * 24 and not alts[name] and not self:IsAltOrActiveGroup(name, m.full, roster) and not self:HeldFromCleanup(name, m.full) then
                d.cleanup[#d.cleanup + 1] = { m = m, why = math.floor((m.hoursOff or 0) / 24) .. " days offline" }
            end
        end
    end
    -- Ending soon: every unresolved trial the Trials list shows (not only members ranked Recruit),
    -- matched to the roster by name. A trial with no roster line can't be ruled on, so it is skipped.
    for _, act in ipairs(TT and TT:GetActiveTrials() or {}) do
        local m = roster[short(act.key)]
        local left = TT:EndOf(act.data) - t
        if m and left <= self.SOON_DAYS * DAY then
            local meets, gained = self:MeetsRules(m)
            if left <= 0 then d.ready = d.ready + 1 end
            d.soon[#d.soon + 1] = { m = m, key = act.key, left = left, meets = meets, gained = gained }
        end
    end
    for _, l in ipairs(self:ActiveLeaders(roster)) do
        local m = roster[l.name]
        if m and not m.online and (m.hoursOff or 0) >= self.LEADER_AWAY_DAYS * 24 then
            d.leadersAway[#d.leadersAway + 1] = { m = m, role = l.role }
        elseif not m then
            d.leadersAway[#d.leadersAway + 1] = { name = l.name, role = l.role, missing = true }
        end
    end
    table.sort(d.soon, function(a, b) return a.left < b.left end)
    table.sort(d.cleanup, function(a, b) return (a.m.hoursOff or 0) > (b.m.hoursOff or 0) end)
    table.sort(d.noGuildOSOnline)
    d.joinOpen = GuildOS.JoinRequests and GuildOS.JoinRequests:OpenCount() or 0
    d.candidates = self:Candidates()
    return d
end

-- SuggestData, kept 30 seconds: the Now tab asks every 10 seconds and it walks the whole roster.
function EKO:SuggestCached()
    local t = GetTime and GetTime() or 0
    if not self._sugg or t - (self._suggAt or 0) > 30 then
        self._sugg = self:SuggestData()
        self._suggAt = t
    end
    return self._sugg
end

-- Joins today and in the last 7 days, each person once, from the roster log.
function EKO:JoinCounts()
    local ev = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events or {}
    local t = now()
    local d = date("*t", t)
    local midnight = t - ((d.hour or 0) * 3600 + (d.min or 0) * 60 + (d.sec or 0))
    local today, week = {}, {}
    for _, e in ipairs(ev) do
        if e.action == "join" and e.target and e.timestamp then
            if e.timestamp >= t - 7 * DAY then week[e.target] = true end
            if e.timestamp >= midnight then today[e.target] = true end
        end
    end
    local a, b = 0, 0
    for _ in pairs(today) do a = a + 1 end
    for _ in pairs(week) do b = b + 1 end
    return a, b
end

local function leftText(s)
    if s <= 0 then return GuildOS.Esc("ff6060") .. "ready to review|r" end
    if s < DAY then return GuildOS.Esc("ffd060") .. "today|r" end
    return math.ceil(s / DAY) .. "d left"
end

-- The art version of Suggestions (OutlawOS look, the Leadership To-Do List mockup): a header card; Needs
-- Attention (join requests, trials to review, new leave requests, leaders away, members without OutlawOS, each
-- with its button) beside a Quick Stats parchment; Trials Ending Soon as a sortable table with OK / X and
-- Approve the N who meet the rules; and Promotion Candidates and Cleanup side by side. Same data
-- (EKO:SuggestData) and the same actions as the classic tab. Rows are made once and refilled.
local function buildSuggestArt(EKO, root)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, GOLD = { 0.98, 0.80, 0.42 }, GREEN = { 0.40, 0.85, 0.40 }, RED = { 1.0, 0.42, 0.38 },
        YEL = { 1.0, 0.82, 0.30 }, DIM = { 0.50, 0.47, 0.42 }, INK = { 0.20, 0.13, 0.06 }, INK2 = { 0.30, 0.20, 0.09 } }
    local refresh
    local sortKey, sortUp = "ends", true

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        if col ~= K.INK and col ~= K.INK2 then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) end
        return fs
    end
    local function icon(par, path, size, crop)
        local t = par:CreateTexture(nil, "ARTWORK"); t:SetTexture(path); t:SetSize(size, size)
        if crop ~= false then t:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        return t
    end
    local function abtn(par, label, w, h, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, 14, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 30)) end
        b:SetScript("OnDisable", function(self) self.label:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3]); self.face:SetAlpha(0.45) end)
        b:SetScript("OnEnable", function(self) self.label:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]); self.face:SetAlpha(1) end)
        return b
    end
    local function tip(f, title, body)
        f:HookScript("OnEnter", function(self)
            local b = type(body) == "function" and body(self) or body
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if b and b ~= "" then GameTooltip:AddLine(b, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function card(title, sub, iconPath)
        local c = Art.Ornate(root, 22)
        c.ic = icon(c, iconPath, 36); c.ic:SetPoint("TOPLEFT", 16, -12)
        c.title = T(c, 19, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 62, -12); c.title:SetText(title)
        if sub then c.sub = T(c, 13, K.IVORY, "italic"); c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4); c.sub:SetText(sub) end
        c.rule = c:CreateTexture(nil, "ARTWORK"); c.rule:SetColorTexture(0.85, 0.66, 0.30, 0.3); c.rule:SetHeight(1)
        c.rule:SetPoint("TOPLEFT", 16, sub and -60 or -52); c.rule:SetPoint("TOPRIGHT", -16, sub and -60 or -52)
        return c
    end
    local function scroller(par, top, bottom, step)
        local sf = CreateFrame("ScrollFrame", nil, par); sf:SetPoint("TOPLEFT", 14, -top); sf:SetPoint("BOTTOMRIGHT", -24, bottom or 12)
        local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
        local bar = CreateFrame("Slider", nil, par); bar:SetWidth(7); bar:SetPoint("TOPRIGHT", -10, -top); bar:SetPoint("BOTTOMRIGHT", -10, bottom or 12)
        bar:SetOrientation("VERTICAL"); bar:SetMinMaxValues(0, 0); bar:SetValue(0)
        local bg = bar:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.4)
        local th = bar:CreateTexture(nil, "ARTWORK"); th:SetColorTexture(0.85, 0.66, 0.30, 0.7); th:SetSize(7, 30); bar:SetThumbTexture(th)
        bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
        function sf:Set(v)
            local max = math.max(0, child:GetHeight() - self:GetHeight())
            v = math.min(max, math.max(0, v or 0)); bar:SetMinMaxValues(0, max); bar:SetValue(v); self:SetVerticalScroll(v); bar:SetShown(max > 0)
        end
        sf:EnableMouseWheel(true); sf:SetScript("OnMouseWheel", function(self, d) self:Set(self:GetVerticalScroll() - d * (step or 90)) end)
        sf.child = child
        return sf
    end
    local function classRGB(classFile)
        local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
        if c then return c.r, c.g, c.b end
        return K.IVORY[1], K.IVORY[2], K.IVORY[3]
    end

    ------------------------------------------------------------ header
    local head = Art.Ornate(root, 22)
    head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(64)
    local hIc = icon(head, "Interface\\Icons\\INV_Feather_05", 46); hIc:SetPoint("LEFT", 14, 0)
    local hT = T(head, 22, K.HEAD, "serifBold"); hT:SetPoint("TOPLEFT", 72, -10); hT:SetText(L["LEADERSHIP TO-DO LIST"])
    local hS = T(head, 14, K.IVORY, "italic"); hS:SetPoint("TOPLEFT", hT, "BOTTOMLEFT", 0, -5)
    hS:SetText(L["Review join requests, trials and promotions, and keep your guild in good standing."])

    ------------------------------------------------------------ needs attention + quick stats
    local na = card(L["NEEDS ATTENTION"], nil, "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    na.ic:SetTexCoord(0, 1, 0, 1)
    local naSF = scroller(na, 60, 10, 36)
    local naRows = {}
    local function naRow(i)
        local r = naRows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, naSF.child); r:SetHeight(36)
        r.ic = icon(r, "Interface\\Icons\\INV_Letter_15", 24); r.ic:SetPoint("LEFT", 6, 0)
        r.t = T(r, 15, K.IVORY); r.t:SetPoint("LEFT", r.ic, "RIGHT", 12, 0)
        r.b = abtn(r, "", 150, 30); r.b:SetPoint("RIGHT", -4, 0)
        r.line = r:CreateTexture(nil, "BORDER"); r.line:SetColorTexture(1, 1, 1, 0.05); r.line:SetHeight(1); r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
        naRows[i] = r
        return r
    end
    local qs = Art.Ornate(root, 22)
    local qp = qs:CreateTexture(nil, "BACKGROUND", nil, 1); qp:SetTexture(Art.Tex("parchment_clean")); qp:SetPoint("TOPLEFT", 5, -5); qp:SetPoint("BOTTOMRIGHT", -5, 5)
    local qIc = icon(qs, "Interface\\Icons\\INV_Misc_Note_01", 26); qIc:SetPoint("TOPLEFT", 20, -16)
    local qT = T(qs, 20, K.INK, "serifBold"); qT:SetPoint("LEFT", qIc, "RIGHT", 10, 0); qT:SetText(L["Quick Stats"])
    local wT = T(qs, 20, K.INK, "serifBold"); wT:SetText(L["This Week"])
    local qDiv = qs:CreateTexture(nil, "ARTWORK"); qDiv:SetColorTexture(0.35, 0.24, 0.10, 0.5); qDiv:SetWidth(1)
    local qv, ql, wv, wl = {}, {}, {}, {}
    for i = 1, 4 do qv[i] = T(qs, 17, K.INK, "serifBold", "RIGHT"); ql[i] = T(qs, 15, K.INK2) end
    for i = 1, 3 do wv[i] = T(qs, 17, K.INK, "serifBold", "RIGHT"); wl[i] = T(qs, 15, K.INK2) end
    for i, s in ipairs({ L["Total Members"], L["Trials Pending Review"], L["Trials Ending Soon"], L["Without OutlawOS"] }) do ql[i]:SetText(s) end
    for i, s in ipairs({ L["New Members"], L["Lost Members"], L["Net Change"] }) do wl[i]:SetText(s) end

    ------------------------------------------------------------ trials ending soon
    local tr = card("", nil, "Interface\\Icons\\INV_Misc_PocketWatch_01")
    local approveB = abtn(tr, "", 240, 32, "ld_btn_gold"); approveB:SetPoint("TOPRIGHT", -16, -12)
    local TCOLS = { { L["Name"], 0, "name" }, { L["Level"], 0.30, "level" }, { L["Gained"], 0.39, "gained" }, { L["Last Online"], 0.49, "seen" },
        { L["Ends"], 0.66, "ends" }, { L["Rules"], 0.80, "rules" }, { L["OK / X"], 0.91 } }
    local thdr = CreateFrame("Frame", nil, tr); thdr:SetHeight(26); thdr:SetPoint("TOPLEFT", 16, -56); thdr:SetPoint("TOPRIGHT", -26, -56)
    local thl = thdr:CreateTexture(nil, "BORDER"); thl:SetColorTexture(0.85, 0.66, 0.30, 0.35); thl:SetHeight(1); thl:SetPoint("BOTTOMLEFT"); thl:SetPoint("BOTTOMRIGHT")
    local tHead = {}
    for i, c in ipairs(TCOLS) do
        local b = CreateFrame("Button", nil, thdr); b:SetHeight(24)
        b.t = T(b, 15, K.HEAD, "serifBold"); b.t:SetPoint("LEFT")
        b.key = c[3]
        if c[3] then
            b:SetScript("OnClick", function()
                if sortKey == c[3] then sortUp = not sortUp else sortKey, sortUp = c[3], c[3] ~= "level" and c[3] ~= "gained" end
                refresh()
            end)
        end
        tHead[i] = b
    end
    local trSF = CreateFrame("ScrollFrame", nil, tr); trSF:SetPoint("TOPLEFT", thdr, "BOTTOMLEFT", 0, -2); trSF:SetPoint("BOTTOMRIGHT", -26, 10)
    local trChild = CreateFrame("Frame", nil, trSF); trChild:SetSize(100, 10); trSF:SetScrollChild(trChild)
    local trBar = CreateFrame("Slider", nil, tr); trBar:SetWidth(7); trBar:SetPoint("TOPRIGHT", -10, -86); trBar:SetPoint("BOTTOMRIGHT", -10, 12)
    trBar:SetOrientation("VERTICAL"); trBar:SetMinMaxValues(0, 0); trBar:SetValue(0)
    do local bg = trBar:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.4)
       local th = trBar:CreateTexture(nil, "ARTWORK"); th:SetColorTexture(0.85, 0.66, 0.30, 0.7); th:SetSize(7, 30); trBar:SetThumbTexture(th) end
    trBar:SetScript("OnValueChanged", function(_, v) trSF:SetVerticalScroll(v) end)
    local function trSet(v)
        local max = math.max(0, trChild:GetHeight() - trSF:GetHeight())
        v = math.min(max, math.max(0, v or 0)); trBar:SetMinMaxValues(0, max); trBar:SetValue(v); trSF:SetVerticalScroll(v); trBar:SetShown(max > 0)
    end
    trSF:EnableMouseWheel(true); trSF:SetScript("OnMouseWheel", function(self, d) trSet(self:GetVerticalScroll() - d * 87) end)
    local trEmpty = T(trChild, 15, K.SOFT); trEmpty:SetPoint("TOPLEFT", 10, -10)
    local TROW = 29
    local trRows = {}
    local function trRow(i)
        local r = trRows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, trChild); r:SetHeight(TROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.c = {}
        for ci = 1, 6 do r.c[ci] = T(r, 15, K.IVORY, nil, (ci == 2 or ci == 3) and "CENTER" or "LEFT") end
        local function iconBtn(path)
            local b = CreateFrame("Button", nil, r); b:SetSize(22, 22)
            b.t = b:CreateTexture(nil, "ARTWORK"); b.t:SetAllPoints(); b.t:SetTexture(path)
            local h = b:CreateTexture(nil, "HIGHLIGHT"); h:SetAllPoints(); h:SetColorTexture(1, 1, 1, 0.2)
            return b
        end
        r.ok = iconBtn("Interface\\RaidFrame\\ReadyCheck-Ready")
        r.no = iconBtn("Interface\\RaidFrame\\ReadyCheck-NotReady")
        r.ok:SetScript("OnClick", function(self) local s = self:GetParent().s; if s and setTrial(s.key, "approved") then refresh() end end)
        r.no:SetScript("OnClick", function(self) local s = self:GetParent().s; if s and setTrial(s.key, "denied") then refresh() end end)
        tip(r.ok, L["Approve the trial"], L["Marks the trial approved on your copy (others get it with the next trial sync). Promote them in Ready for Review."])
        tip(r.no, L["Deny the trial"], L["Marks the trial denied on your copy. Nobody is removed: that's the Cleanup list."])
        trRows[i] = r
        return r
    end

    ------------------------------------------------------------ promotion candidates + cleanup
    local pc = card(L["PROMOTION CANDIDATES"], L["Members who meet the Ready for Review rules."], "Interface\\Icons\\INV_Crown_01")
    local pcSF = scroller(pc, 66, 10, 64)
    local pcEmpty = T(pcSF.child, 15, K.SOFT); pcEmpty:SetPoint("TOPLEFT", 8, -8)
    local cu = card(L["CLEANUP"], L["Remove inactive or stalled Recruits."], "Interface\\Icons\\INV_Misc_Broom_01")
    local cuSF = scroller(cu, 66, 10, 64)
    local cuEmpty = T(cuSF.child, 15, K.SOFT); cuEmpty:SetPoint("TOPLEFT", 8, -8)
    local listRows = { pc = {}, cu = {} }
    local function listRow(kind, i)
        local pool, sfp = listRows[kind], (kind == "pc" and pcSF or cuSF)
        local r = pool[i]
        if r then return r end
        r = CreateFrame("Frame", nil, sfp.child); r:SetHeight(32)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(20, 20); r.ic:SetPoint("LEFT", 6, 0)
        r.n = T(r, 15, K.IVORY); r.n:SetPoint("LEFT", r.ic, "RIGHT", 10, 0)
        r.d = T(r, 14, K.IVORY)
        r.b = abtn(r, "", 110, 28); r.b:SetPoint("RIGHT", -4, 0)
        pool[i] = r
        return r
    end
    local function classIcon(tex, classFile)
        local tc = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
        if tc then tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"); tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        else tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end

    ------------------------------------------------------------ layout
    local function layout()
        local W, H = root:GetWidth() or 0, root:GetHeight() or 0
        if W < 600 or H < 400 then return end
        local G = 8
        local topH = 196
        local botH = math.max(170, math.floor((H - 64 - topH - 3 * G) * 0.40))
        local naW = math.floor(W * 0.60)
        na:ClearAllPoints(); na:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -G); na:SetSize(naW, topH)
        qs:ClearAllPoints(); qs:SetPoint("TOPLEFT", na, "TOPRIGHT", G, 0); qs:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -G); qs:SetHeight(topH)
        tr:ClearAllPoints(); tr:SetPoint("TOPLEFT", na, "BOTTOMLEFT", 0, -G); tr:SetPoint("TOPRIGHT", qs, "BOTTOMRIGHT", 0, -G)
        tr:SetPoint("BOTTOM", root, "BOTTOM", 0, botH + G)
        local pcW = math.floor(W * 0.55)
        pc:ClearAllPoints(); pc:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0); pc:SetSize(pcW, botH)
        cu:ClearAllPoints(); cu:SetPoint("BOTTOMLEFT", pc, "BOTTOMRIGHT", G, 0); cu:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0); cu:SetHeight(botH)
        -- quick stats columns
        local qw = W - naW - G
        local half = math.floor(qw * 0.55)
        qDiv:ClearAllPoints(); qDiv:SetPoint("TOPLEFT", qs, "TOPLEFT", half, -18); qDiv:SetPoint("BOTTOMLEFT", qs, "BOTTOMLEFT", half, 18)
        wT:ClearAllPoints(); wT:SetPoint("TOPLEFT", qs, "TOPLEFT", half + 24, -18)
        for i = 1, 4 do
            qv[i]:ClearAllPoints(); qv[i]:SetPoint("TOPRIGHT", qs, "TOPLEFT", 78, -56 - (i - 1) * 32); qv[i]:SetWidth(60)
            ql[i]:ClearAllPoints(); ql[i]:SetPoint("LEFT", qv[i], "RIGHT", 12, 0); ql[i]:SetWidth(half - 100)
        end
        for i = 1, 3 do
            wv[i]:ClearAllPoints(); wv[i]:SetPoint("TOPRIGHT", qs, "TOPLEFT", half + 74, -56 - (i - 1) * 32); wv[i]:SetWidth(50)
            wl[i]:ClearAllPoints(); wl[i]:SetPoint("LEFT", wv[i], "RIGHT", 12, 0); wl[i]:SetWidth(qw - half - 100)
        end
        local w = math.max(300, trSF:GetWidth() or 300)
        trChild:SetWidth(w)
        for i, c in ipairs(TCOLS) do tHead[i]:ClearAllPoints(); tHead[i]:SetPoint("LEFT", thdr, "LEFT", c[2] * w + 8, 0) end
        naSF.child:SetWidth(math.max(100, naSF:GetWidth())); pcSF.child:SetWidth(math.max(100, pcSF:GetWidth())); cuSF.child:SetWidth(math.max(100, cuSF:GetWidth()))
    end

    ------------------------------------------------------------ fill
    refresh = function()
        layout()
        local d = EKO:SuggestData()
        local t = now()
        -- Needs attention
        local items = {}
        if d.joinOpen > 0 then items[#items + 1] = { "Interface\\Icons\\INV_Letter_15", string.format(L["%d open join request(s)"], d.joinOpen), L["Open Requests"], function() GuildOS:ShowJoinRequests() end } end
        if d.ready > 0 then items[#items + 1] = { "Interface\\Icons\\INV_Misc_PocketWatch_01", string.format(L["%d Recruit trial(s) |cffffd060ready for review|r"], d.ready), L["Review Trials"], function() sortKey, sortUp = "ends", true; refresh(); trSet(0) end } end
        local newLeave = GuildOS.Leave and GuildOS.Leave.UnseenCount and GuildOS.Leave.UnseenCount() or 0
        if newLeave > 0 then items[#items + 1] = { "Interface\\Icons\\INV_Misc_PocketWatch_02", string.format(L["%d new leave request(s)"], newLeave), L["Leave Reports"], function() if EKO.openSub then EKO.openSub("leave") end end } end
        for _, a in ipairs(d.leadersAway) do
            if a.missing then items[#items + 1] = { "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew", string.format(L["%s (%s) isn't in the guild roster"], a.name, a.role) }
            else
                local m = a.m
                items[#items + 1] = { "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew", string.format(L["%s (%s) not seen in %d days"], classColored(m), a.role, math.floor((m.hoursOff or 0) / 24)), L["Whisper"],
                    function() ChatFrame_OpenChat("/w " .. (m.full or m.name) .. " ") end }
            end
        end
        if d.noGuildOS > 0 then
            items[#items + 1] = { "Interface\\Icons\\INV_Misc_GroupNeedMore", string.format(L["%d of %d members don't have |cffffd060OutlawOS|r"], d.noGuildOS, d.total), L["Notify Members"],
                function() ChatFrame_OpenChat("/g Hey Outlaws! If you don't have OutlawOS yet, grab it on CurseForge: it tracks your Bounty Board clears, LotW finds and raffle tickets. Ask in Discord if you need help setting it up.") end,
                #d.noGuildOSOnline > 0 and (L["Online now without it: "] .. table.concat(d.noGuildOSOnline, ", ", 1, math.min(15, #d.noGuildOSOnline)) .. (#d.noGuildOSOnline > 15 and (" +" .. (#d.noGuildOSOnline - 15)) or "")) or nil }
        end
        if #items == 0 then items[1] = { "Interface\\RaidFrame\\ReadyCheck-Ready", L["All clear."] } end
        local w2 = naSF.child:GetWidth()
        for i, it in ipairs(items) do
            local r = naRow(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 36); r:SetWidth(w2)
            r.ic:SetTexture(it[1]); r.ic:SetTexCoord(it[1]:find("Icons") and 0.08 or 0, it[1]:find("Icons") and 0.92 or 1, it[1]:find("Icons") and 0.08 or 0, it[1]:find("Icons") and 0.92 or 1)
            r.t:SetText(it[2]); r.t:SetWidth(w2 - (it[3] and 210 or 50))
            if it[3] then r.b.label:SetText(it[3]); r.b:Fit(150); r.b:SetScript("OnClick", it[4]); r.b:Show() else r.b:Hide() end
            r.b:SetScript("OnEnter", nil); r.b:SetScript("OnLeave", nil)
            if it[5] then
                r.b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Notify Members"], 1, 0.82, 0.2); GameTooltip:AddLine(L["Opens guild chat with an install reminder, ready to send."], 1, 1, 1, true); GameTooltip:AddLine(it[5], 0.8, 0.8, 0.8, true); GameTooltip:Show() end)
                r.b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            r:Show()
        end
        for i = #items + 1, #naRows do naRows[i]:Hide() end
        naSF.child:SetHeight(#items * 36); naSF:Set(naSF:GetVerticalScroll())

        -- Quick stats + this week (the Audit Log's joins, leaves and kicks)
        qv[1]:SetText(d.total); qv[2]:SetText(d.ready); qv[3]:SetText(#d.soon); qv[4]:SetText(d.noGuildOS)
        local joins, lost = 0, 0
        for _, e in ipairs((GuildOS.GuildManager and GuildOS.GuildManager:GetLog()) or {}) do
            if (t - (e.timestamp or 0)) < 7 * DAY then
                if e.action == "join" then joins = joins + 1 elseif e.action == "leave" or e.action == "kick" then lost = lost + 1 end
            end
        end
        wv[1]:SetText("+" .. joins); wv[2]:SetText(lost > 0 and ("-" .. lost) or "0")
        local net = joins - lost
        wv[3]:SetText((net > 0 and "+" or "") .. net)

        -- Trials ending soon
        local meet = 0
        for _, s in ipairs(d.soon) do if s.meets then meet = meet + 1 end end
        tr.title:SetText(string.format(L["TRIALS ENDING SOON  (%d, NEXT %d DAYS)"], #d.soon, EKO.SOON_DAYS))
        approveB.label:SetText(string.format(L["Approve %d Who Meet the Rules"], meet)); approveB:Fit(220)
        approveB:SetEnabled(meet > 0 and GuildOS:IsOfficer())
        local list = {}
        for _, s in ipairs(d.soon) do list[#list + 1] = s end
        local function val(s)
            local m = s.m
            if sortKey == "name" then return m.name:lower() end
            if sortKey == "level" then return m.level or 0 end
            if sortKey == "gained" then return s.gained or 0 end
            if sortKey == "seen" then return m.online and -1 or (m.hoursOff or 0) end
            if sortKey == "rules" then return s.meets and 0 or 1 end
            return s.left
        end
        table.sort(list, function(a, b)
            local va, vb = val(a), val(b)
            if va == vb then return a.left < b.left end
            if sortUp then return va < vb end
            return va > vb
        end)
        local w = trChild:GetWidth()
        for i, c in ipairs(TCOLS) do
            local on = c[3] and c[3] == sortKey
            tHead[i].t:SetText(c[1] .. (on and (sortUp and "  ^" or "  v") or "")); tHead[i]:SetWidth((tHead[i].t:GetStringWidth() or 40) + 4)
        end
        local officer = GuildOS:IsOfficer()
        for i, s in ipairs(list) do
            local r = trRow(i); r.s = s
            local m = s.m
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * TROW); r:SetPoint("TOPRIGHT", 0, -(i - 1) * TROW)
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
            local ends, ec
            if s.left <= 0 then ends, ec = L["Ready to Review"], K.RED
            elseif s.left < DAY then ends, ec = L["Today"], K.YEL
            else ends, ec = string.format(L["%dd left"], math.ceil(s.left / DAY)), K.IVORY end
            local seen = m.online and L["online"] or hoursText(m)
            local vals = { m.name, tostring(m.level or "?"), "+" .. (s.gained or 0), seen, ends, s.meets and L["Meets"] or L["Not Yet"] }
            for ci = 1, 6 do
                local x2 = TCOLS[ci + 1][2]
                r.c[ci]:ClearAllPoints()
                if ci == 2 or ci == 3 then r.c[ci]:SetPoint("CENTER", r, "LEFT", TCOLS[ci][2] * w + 8 + 18, 0)
                else r.c[ci]:SetPoint("LEFT", r, "LEFT", TCOLS[ci][2] * w + 8, 0); r.c[ci]:SetWidth((x2 - TCOLS[ci][2]) * w - 10) end
                r.c[ci]:SetText(vals[ci]); r.c[ci]:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
            end
            r.c[1]:SetTextColor(classRGB(m.class))
            if m.online then r.c[4]:SetTextColor(K.GREEN[1], K.GREEN[2], K.GREEN[3]) end
            r.c[5]:SetTextColor(ec[1], ec[2], ec[3])
            local rc = s.meets and K.GREEN or K.SOFT
            r.c[6]:SetTextColor(rc[1], rc[2], rc[3])
            r.ok:ClearAllPoints(); r.ok:SetPoint("LEFT", r, "LEFT", TCOLS[7][2] * w + 8, 0)
            r.no:ClearAllPoints(); r.no:SetPoint("LEFT", r.ok, "RIGHT", 14, 0)
            r.ok:SetShown(officer); r.no:SetShown(officer)
            r:Show()
        end
        for i = #list + 1, #trRows do trRows[i]:Hide(); trRows[i].s = nil end
        trEmpty:SetShown(#list == 0); trEmpty:SetText(string.format(L["No Recruit trials end in the next %d days."], EKO.SOON_DAYS))
        trChild:SetHeight(math.max(10, #list * TROW + 4)); trSet(trSF:GetVerticalScroll())

        -- Promotion candidates
        local r0 = EKO:DB().ready
        local inWave = {}
        for _, n in ipairs(r0.wave) do inWave[n] = true end
        local pw = pcSF.child:GetWidth()
        for i, c in ipairs(d.candidates) do
            local r = listRow("pc", i); local m = c.m
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 32); r:SetWidth(pw)
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
            classIcon(r.ic, m.class)
            r.n:SetText(m.name); r.n:SetTextColor(classRGB(m.class)); r.n:SetWidth(pw * 0.40)
            r.d:ClearAllPoints(); r.d:SetPoint("LEFT", r, "LEFT", pw * 0.45, 0); r.d:SetWidth(pw * 0.55 - 130)
            r.d:SetText(string.format(L["+%d levels  \194\183  %d days in guild"], c.gained or 0, c.days or 0))
            local waved = inWave[m.name]
            r.b.label:SetText(waved and L["In wave"] or L["Promote"]); r.b:SetEnabled(not waved)
            r.b:SetScript("OnClick", function()
                if not inWave[m.name] then table.insert(r0.wave, m.name) end
                if GuildOS.GuildManager then GuildOS.GuildManager:Promote(m.full) end
                refresh()
            end)
            r:Show()
        end
        for i = #d.candidates + 1, #listRows.pc do listRows.pc[i]:Hide() end
        pcEmpty:SetShown(#d.candidates == 0); pcEmpty:SetText(L["Nobody matches right now."])
        pc.title:SetText(string.format(L["PROMOTION CANDIDATES  (%d)"], #d.candidates))
        pcSF.child:SetHeight(math.max(10, #d.candidates * 32)); pcSF:Set(pcSF:GetVerticalScroll())

        -- Cleanup
        local canKick = GuildOS.GuildManager and GuildOS.GuildManager:CanKick()
        local cw = cuSF.child:GetWidth()
        for i, c in ipairs(d.cleanup) do
            local r = listRow("cu", i); local m = c.m
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 32); r:SetWidth(cw)
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
            classIcon(r.ic, m.class)
            r.n:SetText(m.name); r.n:SetTextColor(classRGB(m.class)); r.n:SetWidth(cw * 0.40)
            r.d:ClearAllPoints(); r.d:SetPoint("LEFT", r, "LEFT", cw * 0.43, 0); r.d:SetWidth(cw * 0.57 - 130)
            r.d:SetText(string.format("Lv %s  \194\183  %s", tostring(m.level or "?"), c.why))
            r.b.label:SetText(L["Remove"]); r.b:SetShown(canKick and true or false); r.b:SetEnabled(true)
            r.b:SetScript("OnClick", function() GuildOS.GuildManager:ConfirmKick(m.full or m.name) end)
            r:Show()
        end
        for i = #d.cleanup + 1, #listRows.cu do listRows.cu[i]:Hide() end
        cuEmpty:SetShown(#d.cleanup == 0); cuEmpty:SetText(L["Nobody to clean up."])
        cu.title:SetText(string.format(L["CLEANUP  (%d)"], #d.cleanup))
        cuSF.child:SetHeight(math.max(10, #d.cleanup * 32)); cuSF:Set(cuSF:GetVerticalScroll())
    end

    approveB:SetScript("OnClick", function()
        local d = EKO:SuggestData()
        local n = 0
        for _, s in ipairs(d.soon) do if s.meets and setTrial(s.key, "approved") then n = n + 1 end end
        GuildOS:Print(string.format("EKO: approved %d trial(s). Promote them in Ready for Review.", n))
        refresh()
    end)
    tip(approveB, L["Approve who meet the rules"], L["Marks every trial here that meets the Ready for Review rules as approved, on your copy."])
    root:SetScript("OnSizeChanged", function() if root:IsVisible() then refresh() end end)
    root:HookScript("OnShow", function() refresh() end)
    return refresh
end

function EKO:BuildSuggestSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
        local ok, res = pcall(buildSuggestArt, self, root)
        if ok and res then return res end
        root:Hide()
        if not ok then GuildOS:Print("OutlawOS Suggestions (art): " .. tostring(res)) end
    end
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = makeList(panel, "GuildOSEKOSuggestScroll", 0)
    local refresh

    local function section(text, y, first)
        local f = CreateFrame("Frame", nil, child)
        f:SetHeight(18)
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetPoint("TOPRIGHT", 0, -y)
        local lbl = UI:CreateSectionTitle(f, text, first)
        lbl:SetPoint("TOPLEFT", 0, 0)
        return f
    end
    local function line(text, y, i)
        local row = newRow(child, y, i or 1, 24)
        cell(row, text, 8, nil, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        return row
    end
    local function more(n, y)
        if n > SECTION_MAX then line(string.format("+%d more", n - SECTION_MAX), y); return y + 26 end
        return y
    end

    refresh = function()
        if not EKO:DB() then return end
        clear(child)
        local d = EKO:SuggestData()
        local y = 0

        -- 1. Needs attention
        section("NEEDS ATTENTION", y, true); y = y + 24
        local i = 0
        local function attn(text, btnText, fn)
            i = i + 1
            local row = line(text, y, i)
            if btnText then
                local b = UI:CreateButton(row, btnText, 110, 20)
                b:SetPoint("RIGHT", -8, 0)
                b:SetScript("OnClick", fn)
            end
            y = y + 26
        end
        if d.joinOpen > 0 then
            attn(string.format("%d open join request(s)", d.joinOpen), "Open requests", function() GuildOS:ShowJoinRequests() end)
        end
        if d.ready > 0 then
            attn(string.format("%d Recruit trial(s) ready for review (below)", d.ready))
        end
        for _, a in ipairs(d.leadersAway) do
            if a.missing then
                attn(string.format("%s (%s) isn't in the guild roster", a.name, a.role))
            else
                attn(string.format("%s (%s) not seen in %d days", classColored(a.m), a.role, math.floor((a.m.hoursOff or 0) / 24)), "Whisper", function()
                    ChatFrame_OpenChat("/w " .. (a.m.full or a.m.name) .. " ")
                end)
            end
        end
        local noGos = string.format("%d of %d members don't have OutlawOS", d.noGuildOS, d.total)
        if #d.noGuildOSOnline > 0 then
            local names = {}
            for k = 1, math.min(8, #d.noGuildOSOnline) do names[#names + 1] = d.noGuildOSOnline[k] end
            noGos = noGos .. string.format("  ·  online now: %s%s", table.concat(names, ", "), #d.noGuildOSOnline > 8 and string.format(" +%d", #d.noGuildOSOnline - 8) or "")
        end
        if d.noGuildOS > 0 then attn(noGos) end
        if i == 0 then line("All clear.", y); y = y + 26 end

        -- 2. Trials ending soon
        y = y + 20
        local meetCount = 0
        for _, s in ipairs(d.soon) do if s.meets then meetCount = meetCount + 1 end end
        local hdr = section(string.format("TRIALS ENDING SOON  (%d, next %d days)", #d.soon, EKO.SOON_DAYS), y)
        if meetCount > 0 and GuildOS:IsOfficer() then
            local all = UI:CreateButton(hdr, string.format("Approve the %d who meet the rules", meetCount), 230, 20)
            all:SetPoint("TOPRIGHT", 0, 2)
            all:SetScript("OnClick", function()
                local n = 0
                for _, s in ipairs(d.soon) do if s.meets and setTrial(s.key, "approved") then n = n + 1 end end
                GuildOS:Print(string.format("EKO: approved %d trial(s). Promote them in Ready for Review.", n))
                refresh()
            end)
        end
        y = y + 24
        if #d.soon == 0 then
            line("No Recruit trials end in the next " .. EKO.SOON_DAYS .. " days.", y); y = y + 26
        else
            header(child, { { "MEMBER", 8 }, { "LEVEL", 200 }, { "GAINED", 260 }, { "LAST ONLINE", 330 }, { "ENDS", 430 }, { "RULES", 540 } }, y)
            y = y + 22
            for k, s in ipairs(d.soon) do
                if k > SECTION_MAX then break end
                local row = newRow(child, y, k, 26)
                cell(row, classColored(s.m), 8, 185)
                cell(row, tostring(s.m.level or "?"), 200, 50)
                cell(row, (s.gained >= 0 and "+" or "") .. s.gained, 260, 60)
                cell(row, hoursText(s.m), 330, 95, C.textDim.r, C.textDim.g, C.textDim.b)
                cell(row, leftText(s.left), 430, 105)
                cell(row, s.meets and GuildOS.Esc("66dd66") .. "meets|r" or GuildOS.Esc("888888") .. "not yet|r", 540, 60)
                local x = UI:CreateButton(row, "X", 24, 20)
                x:SetPoint("RIGHT", -8, 0)
                x:SetScript("OnClick", function() setTrial(s.key, "denied"); refresh() end)
                local ok = UI:CreateButton(row, "OK", 32, 20)
                ok:SetPoint("RIGHT", x, "LEFT", -4, 0)
                ok:SetScript("OnClick", function() setTrial(s.key, "approved"); refresh() end)
                y = y + 28
            end
            y = more(#d.soon, y)
        end

        -- 3. Promotion candidates (the Ready for Review rules)
        y = y + 20
        local r = EKO:DB().ready
        section(string.format("PROMOTION CANDIDATES  (%d)", #d.candidates), y); y = y + 24
        line(string.format("Recruits with %d+ days, %d+ levels gained, online in the last %d days (new Recruits from Dec 7: the stricter review rules). Full list and the wave in Ready for Review.", r.minDays, r.minLevels, r.onlineDays), y); y = y + 26
        local inWave = {}
        for _, n in ipairs(r.wave) do inWave[n] = true end
        for k, c in ipairs(d.candidates) do
            if k > SECTION_MAX then break end
            local m = c.m
            local row = newRow(child, y, k, 26)
            cell(row, classColored(m), 8, 185)
            cell(row, string.format("%d > %d (+%d)", c.first or m.level, m.level, c.gained), 200, 120)
            cell(row, c.days .. " days", 330, 95)
            cell(row, hoursText(m), 430, 100, C.textDim.r, C.textDim.g, C.textDim.b)
            local promo = UI:CreateButton(row, inWave[m.name] and "In wave" or "Promote", 80, 20)
            promo:SetPoint("RIGHT", -8, 0)
            promo:SetScript("OnClick", function()
                if not inWave[m.name] then table.insert(r.wave, m.name) end
                if GuildOS.GuildManager then GuildOS.GuildManager:Promote(m.full) end
                refresh()
            end)
            y = y + 28
        end
        if #d.candidates == 0 then line("Nobody matches right now.", y); y = y + 26 end
        y = more(#d.candidates, y)

        -- 4. Cleanup
        y = y + 20
        section(string.format("CLEANUP  (%d)", #d.cleanup), y); y = y + 24
        line(string.format("Recruits offline %d+ days, or whose trial ended with no levels gained. Alts left out.", EKO.CLEANUP_DAYS), y); y = y + 26
        local canKick = GuildOS.GuildManager and GuildOS.GuildManager:CanKick()
        for k, c in ipairs(d.cleanup) do
            if k > SECTION_MAX then break end
            local m = c.m
            local row = newRow(child, y, k, 26)
            cell(row, classColored(m), 8, 185)
            cell(row, "Lv " .. (m.level or "?"), 200, 60)
            cell(row, c.why, 260, 260, C.warn and C.warn.r, C.warn and C.warn.g, C.warn and C.warn.b)
            if canKick then
                local rm = UI:CreateButton(row, "Remove", 70, 20)
                rm:SetPoint("RIGHT", -8, 0)
                rm:SetScript("OnClick", function() GuildOS.GuildManager:ConfirmKick(m.full or m.name) end)
            end
            y = y + 28
        end
        if #d.cleanup == 0 then line("Nobody to clean up.", y); y = y + 26 end
        y = more(#d.cleanup, y)

        local foot = UI:CreateText(child, "OK / X here change your copy only (no sync blast); other officers get it with the next trial sync. Discord status isn't visible in-game.", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        foot:SetPoint("TOPLEFT", 4, -(y + 10))
        foot:SetPoint("TOPRIGHT", -4, -(y + 10))
        foot:SetJustifyH("LEFT")
        child:SetHeight(y + 50)
    end
    return refresh
end

----------------------------------------------------------------------
-- About the Outlaws: editable by the Guild Master and Co-Guild Masters.
-- The text is plain lines: "# Title" starts a section, *words* show in gold. A save is stored here and
-- sent to the guild (domain "ekoabout", GUILD only); a client keeps it only from a GM or Co-GM, and only
-- if it is newer than its own. A GM or Co-GM's client sends its copy again at login, so anyone offline
-- catches up then.
----------------------------------------------------------------------
EKO.ABOUT_EDITORS = { ["Guild Master"] = true, ["Co-Guild Master"] = true }
local ABOUT_GOLD = GuildOS.GoldEsc()

local function rankOf(name)
    local s = short(name)
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local n, rank = GetGuildRosterInfo(i)
        if short(n) == s then return rank end
    end
    return nil
end

function EKO:CanEditAbout()
    if not (IsInGuild and IsInGuild()) then return false end
    local _, rank = GetGuildInfo("player")
    return rank and self.ABOUT_EDITORS[rank] and true or false
end

function EKO:AboutStored()
    local db = self:DB()
    return db and db.about
end

-- "# Title" lines and body lines -> { { title, lines = {...} }, ... }, *x* in gold. Pipes are dropped:
-- no escape codes or links from the text.
function EKO:ParseAbout(text)
    local out, cur = {}, nil
    text = tostring(text or ""):gsub("|", "")
    for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw:gsub("\r", ""):match("^%s*(.-)%s*$")
        local title = line:match("^#%s*(.+)$")
        if title then
            cur = { title = title, lines = {} }
            out[#out + 1] = cur
        elseif line ~= "" then
            if not cur then cur = { title = "", lines = {} }; out[#out + 1] = cur end
            cur.lines[#cur.lines + 1] = line:gsub("%*(.-)%*", ABOUT_GOLD .. "%1|r")
        end
    end
    return out
end

-- The built-in sections back to editable text (gold -> *words*).
function EKO:AboutToText(sections)
    local parts = {}
    for _, s in ipairs(sections or {}) do
        parts[#parts + 1] = "# " .. (s.title or "")
        for _, l in ipairs(s.lines or {}) do
            parts[#parts + 1] = (l:gsub("|c%x%x%x%x%x%x%x%x(.-)|r", "*%1*"))
        end
        parts[#parts + 1] = ""
    end
    return table.concat(parts, "\n")
end

local function sendAbout(a)
    if GuildOS.SyncService and a and a.text then
        GuildOS.SyncService:Publish("ekoabout", "set", { text = a.text, rev = a.rev, by = a.by }, { priority = "BULK" })
    end
end

-- text nil: back to the built-in page.
function EKO:SaveAbout(text)
    if not self:CanEditAbout() then GuildOS:Print("Only the Guild Master and Co-Guild Masters can edit About the Outlaws.") return end
    local db = self:DB()
    db.about = { text = text or false, rev = now(), by = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player") }
    sendAbout(db.about)
    if self.aboutRefresh then GuildOS:SafeCall(self.aboutRefresh) end
    GuildOS:Print("EKO: About the Outlaws saved and sent to everyone with OutlawOS.")
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekoabout = true
    GuildOS.SyncService:On("ekoabout", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.rev) ~= "number" then return end
        if not EKO.ABOUT_EDITORS[rankOf(sender) or ""] then return end
        local db = EKO:DB()
        if not db then return end
        if db.about and (db.about.rev or 0) >= d.rev then return end
        db.about = { text = (type(d.text) == "string") and d.text or false, rev = d.rev, by = d.by or sender }
        if EKO.aboutRefresh then GuildOS:SafeCall(EKO.aboutRefresh) end
    end)
end

local aboutEv = CreateFrame("Frame")
aboutEv:RegisterEvent("PLAYER_LOGIN")
aboutEv:SetScript("OnEvent", function()
    C_Timer.After(25, function()
        GuildOS:SafeCall(function()
            local a = EKO:AboutStored()
            if a and EKO:CanEditAbout() then sendAbout(a) end
        end)
    end)
end)

-- The editor: one big text box, Save / Reset to default / Cancel.
function EKO:OpenAboutEditor(defaultText)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local f = self.aboutEditor
    if not f then
        f = CreateFrame("Frame", "GuildOSEKOAboutEditor", UIParent, "BackdropTemplate")
        f:SetSize(760, 540)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a or 1)
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        table.insert(UISpecialFrames, "GuildOSEKOAboutEditor")
        local title = UI:CreateTitle(f, "Edit About the Outlaws", 14)
        title:SetPoint("TOPLEFT", 14, -12)
        local hint = UI:CreateText(f, "Start a section with  # Title  ·  wrap words in  *stars*  to make them gold  ·  blank lines are ignored", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        hint:SetPoint("TOPLEFT", 14, -34)
        local well = CreateFrame("Frame", nil, f, "BackdropTemplate")
        well:SetPoint("TOPLEFT", 12, -54)
        well:SetPoint("BOTTOMRIGHT", -12, 48)
        well:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        well:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
        well:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
        local scroll = CreateFrame("ScrollFrame", "GuildOSEKOAboutEditorScroll", well, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", -26, 6)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetWidth(690)
        GuildOS:ApplyFont(edit, 12)
        edit:SetTextColor(C.text.r, C.text.g, C.text.b)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
            local top = scroll:GetVerticalScroll()
            local bottom = top + scroll:GetHeight()
            y = -y
            if y < top then scroll:SetVerticalScroll(y) elseif y + h > bottom then scroll:SetVerticalScroll(math.max(0, y + h - scroll:GetHeight())) end
        end)
        scroll:SetScrollChild(edit)
        well:EnableMouse(true)
        well:SetScript("OnMouseDown", function() edit:SetFocus() end)
        f.edit = edit
        local cancel = UI:CreateButton(f, "Cancel", 80, 24)
        cancel:SetPoint("BOTTOMRIGHT", -12, 12)
        cancel:SetScript("OnClick", function() f:Hide() end)
        local save = UI:CreateButton(f, "Save", 80, 24)
        save:SetPoint("RIGHT", cancel, "LEFT", -8, 0)
        if UI.SetButtonVariant then UI:SetButtonVariant(save, "primary") end
        save:SetScript("OnClick", function()
            EKO:SaveAbout(f.edit:GetText())
            f:Hide()
        end)
        local reset = UI:CreateButton(f, "Reset to default", 130, 24)
        reset:SetPoint("BOTTOMLEFT", 12, 12)
        reset:SetScript("OnClick", function() f.edit:SetText(f.defaultText or "") end)
        f.by = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        f.by:SetPoint("LEFT", reset, "RIGHT", 12, 0)
        self.aboutEditor = f
    end
    f.defaultText = defaultText
    local a = self:AboutStored()
    f.edit:SetText((a and type(a.text) == "string") and a.text or defaultText or "")
    f.edit:SetCursorPosition(0)
    f.by:SetText(a and a.by and ("Last edited by " .. short(a.by) .. " " .. date("%b %d, %I:%M %p", a.rev)) or "Showing the built-in page")
    f:Show(); f:Raise()
end

----------------------------------------------------------------------
-- Journal extras (Guild > Journal): Bounty Board, weekly leaderboards, level firsts, recent clears.
-- The week runs Monday 00:00 to Sunday, like the Bounty Board. Clears come from GuildOS's journal,
-- which only members with GuildOS log, grouped into runs by their runId.
----------------------------------------------------------------------
EKO.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
EKO.LEVEL_FIRSTS = { 20, 30, 40, 50, 60 }
local RECENT_RUNS = 12
local BOARD_N = 5

function EKO:WeekStart(t)
    t = t or now()
    local d = date("*t", t)
    local sinceMon = ((d.wday or 2) + 5) % 7
    return t - sinceMon * DAY - (d.hour or 0) * 3600 - (d.min or 0) * 60 - (d.sec or 0)
end

-- Whether a stored week start (a number the poster's computer made from its own clock) is the week it is
-- right now. Comparing for equality broke when an officer's computer sat in another time zone, so the
-- board, Location of the Week, raffle and clears showed as "not posted". A week lasts 7 days from its start.
function EKO:SameWeek(w)
    if type(w) ~= "number" then return false end
    local t = now()
    return t >= w and t < w + 7 * DAY
end

-- Each member's level at the week's start (first seen this week otherwise; a member whose trial
-- started this week counts from their first trial snapshot). Kept per week in db.eko.week.
function EKO:WeekLevels()
    local db = self:DB()
    if not db then return {} end
    local ws = self:WeekStart()
    if not db.week or db.week.start ~= ws then db.week = { start = ws, levels = {} } end
    local lv = db.week.levels
    for name, m in pairs(self:Roster()) do
        if not lv[name] then
            local start = m.level or 0
            local t = trialOf(name)
            if t and (t.startDate or 0) >= ws then start = math.min(start, self:FirstLevel(name, m.level) or start) end
            lv[name] = start
        end
    end
    return lv, ws
end

local function entries()
    local j = GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries
    return type(j) == "table" and j or {}
end

-- Dungeon runs since `since`: { at, name, bosses, who = { short names } }, newest first. Each member
-- logs their own clear (runId = instance id : their own entry time), so one group is the clears of
-- the same instance (or dungeon) finished within 10 minutes of each other.
function EKO:Runs(since, keep)
    local out = {}
    local list = {}
    for _, e in pairs(entries()) do
        if type(e) == "table" and e.type == "dungeon.clear" and (e.at or 0) >= (since or 0) and e.data and (not keep or keep(e)) then list[#list + 1] = e end
    end
    table.sort(list, function(a, b) return (a.at or 0) < (b.at or 0) end)
    for _, e in ipairs(list) do
        local inst = e.data.runId and tostring(e.data.runId):match("^(%d+):")
        local name = e.data.dungeonName or e.data.dungeonId or "?"
        local r
        for k = #out, 1, -1 do
            local o = out[k]
            if (e.at or 0) - o.at > 600 then break end
            if o.name == name and (not inst or not o.inst or o.inst == inst) then r = o; break end
        end
        if not r then
            r = { inst = inst, at = e.at or 0, name = name, bosses = e.data.bosses or 0, who = {}, seen = {}, outlaws = 0, onBoard = false }
            out[#out + 1] = r
        end
        do
            local s = short(e.subjectKey)
            if s and not r.seen[s] then r.seen[s] = true; r.who[#r.who + 1] = s end
            if (e.at or 0) > r.at then r.at = e.at end
            if (e.data.bosses or 0) > r.bosses then r.bosses = e.data.bosses end
            if (tonumber(e.data.outlaws) or 0) > r.outlaws then r.outlaws = tonumber(e.data.outlaws) end
            if e.data.onBoard then r.onBoard = true end
        end
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    for _, r in ipairs(out) do table.sort(r.who) end
    return out
end

function EKO:Leaderboards()
    local lv, ws = self:WeekLevels()
    local roster = self:Roster()
    local levelers = {}
    for name, m in pairs(roster) do
        local g = (m.level or 0) - (lv[name] or m.level or 0)
        if g > 0 then levelers[#levelers + 1] = { name = name, n = g, m = m } end
    end
    table.sort(levelers, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    local count = {}
    for _, r in ipairs(self:Runs(ws)) do
        for _, s in ipairs(r.who) do count[s] = (count[s] or 0) + 1 end
    end
    local runners = {}
    for s, n in pairs(count) do runners[#runners + 1] = { name = s, n = n, m = roster[s] } end
    table.sort(runners, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    return levelers, runners
end

-- First to each level (from the journal's level milestones) and the first of each class to max level.
function EKO:LevelFirsts()
    local firstAt, classMax = {}, {}
    local max = GuildOS.Client and GuildOS.Client.maxLevel or 60
    for _, e in pairs(entries()) do
        if type(e) == "table" and (e.type == "member.level" or e.type == "member.level60") then
            local level = e.type == "member.level60" and max or (e.data and e.data.level)
            local s = short(e.subjectKey)
            if level and s then
                local f = firstAt[level]
                if not f or (e.at or 0) < f.at then firstAt[level] = { name = s, at = e.at or 0 } end
                if level >= max then
                    local mem = self:MemberRecord(s, e.subjectKey)
                    local cls = mem and mem.class
                    if cls and (not classMax[cls] or (e.at or 0) < classMax[cls].at) then classMax[cls] = { name = s, at = e.at or 0 } end
                end
            end
        end
    end
    return firstAt, classMax
end

----------------------------------------------------------------------
-- The Bounty Board: this week's dungeons, set by an officer, synced (domain "ekobounty").
----------------------------------------------------------------------
-- "Low: The Hall of Thanes" lines -> { { tier, name } }.
-- A dungeon name as a key: "The Hall of Thanes" and "Hall of Thanes" both become "hallofthanes".
local function nameKey(s)
    local k = tostring(s or ""):lower():gsub("^the%s+", "")
    return (k:gsub("[^%w]", ""))
end

-- Level ranges of the Bounty Board dungeons, as the Clears tracker's Dungeons tab has them. Shown on the
-- Wanted posters. A dungeon not listed here shows no level.
local BOUNTY_LEVELS = {
    [nameKey("Ragefire Chasm")] = "13-18", [nameKey("Hall of Thanes")] = "13-18",
    [nameKey("Ruins of Lordaeron")] = "15-20", [nameKey("Wailing Caverns")] = "17-24",
    [nameKey("Deadmines")] = "18-23", [nameKey("Shadowfang Keep")] = "22-30",
    [nameKey("Blackfathom Deeps")] = "20-30", [nameKey("Excavation Site")] = "26-31",
    [nameKey("The Stockade")] = "24-32", [nameKey("Dalaran")] = "28-33",
    [nameKey("Razorfen Kraul")] = "29-38", [nameKey("Scarlet Monastery")] = "34-45",
    [nameKey("Drowned City")] = "35-40", [nameKey("Uldaman")] = "35-45",
    [nameKey("Krol'dok Stronghold")] = "40-45",
    [nameKey("Maraudon")] = "46-55", [nameKey("Maraudon Any Wing")] = "46-55",
    [nameKey("Blackmaw Hold")] = "55-60",
    [nameKey("Zul'Farrak")] = "44-54", [nameKey("Sunken Temple")] = "50-60",
}

-- The last boss of each, as the tracker's Dungeons tab has it. Shown on the Wanted posters, so everyone knows
-- what counts as a clear.
local BOUNTY_BOSS = {
    [nameKey("Ragefire Chasm")] = "Taragaman the Hungerer", [nameKey("Hall of Thanes")] = "Durgen Dirgehammer",
    [nameKey("Ruins of Lordaeron")] = "Rath'mael", [nameKey("Wailing Caverns")] = "Mutanus the Devourer",
    [nameKey("Deadmines")] = "VanCleef", [nameKey("Shadowfang Keep")] = "Arugal",
    [nameKey("Blackfathom Deeps")] = "Aku'mai", [nameKey("Excavation Site")] = "Relic Guardian",
    [nameKey("The Stockade")] = "Bazil Thredd", [nameKey("Dalaran")] = "Shade of the Archmage",
    [nameKey("City of Dalaran")] = "Shade of the Archmage",
    [nameKey("Gnomeregan")] = "Mekgineer Thermaplugg",
    [nameKey("Razorfen Downs")] = "Amnennar the Coldbringer",
    [nameKey("Blackmaw Hold")] = "Varrox Bleakhoof",
    [nameKey("Maraudon Any Wing")] = "Complete any one wing",
    [nameKey("Razorfen Kraul")] = "Charlga Razorflank", [nameKey("Scarlet Monastery")] = "All 4 wings: Thalnos, Doan, Herod and Whitemane",
    [nameKey("Drowned City")] = "Min'loth", [nameKey("Uldaman")] = "Archaedas",
    [nameKey("Krol'dok Stronghold")] = "Overlord Mugg", [nameKey("Zul'Farrak")] = "Chief Ukorz Sandscalp",
    [nameKey("Sunken Temple")] = "Shade of Eranikus",
}

-- Spellings officers type that mean a board dungeon ("Scarlett Monastery"). Fixed wherever the board is read.
function EKO.FixBountyName(name)
    name = tostring(name or "")
    name = name:gsub("^([Ss])carlett(%s)", "%1carlet%2")
    return name
end

-- A board name as the tables above key it: the typo fixed, a trailing "(any wing)" and a leading "The" dropped.
local function bountyKey(name)
    local n = EKO.FixBountyName(name):gsub("%s*%b()%s*$", "")
    local k = nameKey(n)
    return k
end

function EKO:BountyLevels(name)
    return BOUNTY_LEVELS[nameKey(name)] or BOUNTY_LEVELS[bountyKey(name)]
end

function EKO:BountyBoss(name)
    return BOUNTY_BOSS[nameKey(name)] or BOUNTY_BOSS[bountyKey(name)]
end

-- The Bounty Board's week number, counted the tracker's way: Week 1 began Monday, November 16, 2026.
EKO.BOARD_WEEK_ONE = time({ year = 2026, month = 11, day = 16, hour = 0 })
function EKO:BoardWeekNumber()
    local ws = self:WeekStart()
    return math.max(1, math.floor((ws - self.BOARD_WEEK_ONE + 12 * 3600) / (7 * DAY)) + 1)
end

-- "6d 5h", "5h", "40m": how long until a time.
function EKO.Until(t)
    local d = math.max(0, (t or 0) - now())
    local days, hours, mins = math.floor(d / DAY), math.floor((d % DAY) / 3600), math.floor((d % 3600) / 60)
    if days > 0 then return days .. "d " .. hours .. "h" end
    if hours > 0 then return hours .. "h" end
    return math.max(1, mins) .. "m"
end

-- When the board resets (next Monday 00:00) and when the raffle draws (Sunday; "today" on a Sunday).
function EKO:NextBoardReset() return self:WeekStart() + 7 * DAY end
function EKO:DrawDayText()
    local wd = tonumber(date("%w", now())) or 0
    local dd = (7 - wd) % 7
    return dd == 0 and "today" or (dd == 1 and "tomorrow" or ("in " .. dd .. "d"))
end

-- Online Outlaws whose level is inside a dungeon's range, or nil when the range is not known.
function EKO:OnlineInRange(name)
    local lvl = self:BountyLevels(name)
    local lo, hi = tostring(lvl or ""):match("^(%d+)%-(%d+)$")
    lo, hi = tonumber(lo), tonumber(hi)
    if not lo then return nil end
    local n = 0
    for _, m in pairs(self:Roster()) do
        if m.online and (m.level or 0) >= lo and (m.level or 0) <= hi then n = n + 1 end
    end
    return n
end

-- Bounty Points so far this month: the clears OutlawOS logged in this month's earlier weeks, plus this week's
-- counted points (logged, typed in and pasted from the tracker). Leadership is left out, as for the crown.
-- Returns a list { name, pts }, most first.
function EKO:MonthBountyPoints()
    local d = date("*t", now())
    local monthStart = time({ year = d.year, month = d.month, day = 1, hour = 0 })
    local weekStart = self:WeekStart()
    local pts = {}
    if monthStart < weekStart then
        for _, r in ipairs(self:Runs(monthStart, function(e) return e.data.onBoard and (e.data.outlaws or 0) >= 3 end)) do
            if (r.at or 0) < weekStart then
                for _, who in ipairs(r.who or {}) do
                    if not self:IsLeadershipName(who) then pts[who] = (pts[who] or 0) + (((r.outlaws or 0) >= 5) and 2 or 1) end
                end
            end
        end
    end
    for who, t in pairs(self:WeekTickets()) do
        -- A week that began last month counts only its days in this month; the clears are not dated finer, so
        -- they count when the week began in this month.
        if weekStart >= monthStart then pts[who] = (pts[who] or 0) + (t.pts or 0) end
    end
    local list = {}
    for who, p in pairs(pts) do if p > 0 then list[#list + 1] = { name = who, pts = p } end end
    table.sort(list, function(a, b) if a.pts ~= b.pts then return a.pts > b.pts end return a.name < b.name end)
    return list
end

-- Officers: a bonus hint for one tier ("Hard bonus: ..."), shown to everyone once the spot has gone unfound
-- for LOTW_BONUS_AFTER. An empty hint removes it.
EKO.LOTW_BONUS_AFTER = 3 * DAY
function EKO:LotwSetBonus(tier, hint)
    hint = strtrim(((hint or ""):gsub("[|\n]", " ")))
    local l = self:Lotw()
    if not l then GuildOS:Print("Post this week's Location of the Week first.") return end
    local label = tier:sub(1, 1):upper() .. tier:sub(2)
    local lines, done = {}, false
    for raw in ((l.text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local t = raw:match("^%s*(%a+)%s+[Bb]onus%s*:")
        if t and t:lower() == tier then
            if hint ~= "" and not done then lines[#lines + 1] = label .. " bonus: " .. hint end
            done = true
        else
            lines[#lines + 1] = raw
        end
    end
    while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
    if not done and hint ~= "" then lines[#lines + 1] = label .. " bonus: " .. hint end
    self:SaveLotw(table.concat(lines, "\n"))
    GuildOS:Print(hint ~= "" and string.format("EKO: %s bonus hint saved. It shows if the spot is still unfound %d days into the week.", label, self.LOTW_BONUS_AFTER / DAY)
        or string.format("EKO: %s bonus hint removed.", label))
end

-- Whether a spot's bonus hint is showing now: there is one, nobody has found the spot, and the week is far enough in.
function EKO:LotwBonusOpen(spot)
    if not (spot and spot.bonus and spot.bonus ~= "") then return false end
    if spot.finders and #spot.finders > 0 then return false end
    return now() >= self:LotwWeekStart() + self.LOTW_BONUS_AFTER
end

-- When a finder was recorded this week, or nil.
function EKO:LotwFoundAt(tier, name)
    local l = self.GetShared and self:GetShared("lotw")
    local fa = type(l) == "table" and self:SameWeek(l.week) and l.foundAt
    return type(fa) == "table" and fa[tier .. ":" .. tostring(name)] or nil
end

-- The group finder's activity id for a bounty dungeon, or nil.
function EKO:BountyActId(name)
    local cat = GuildOS.GroupActivities
    if not cat or not cat.byId then return nil end
    local want = nameKey(name)
    if want == "" then return nil end
    for id, it in pairs(cat.byId) do
        if nameKey(it.name) == want then return id end
    end
    return nil
end

-- This week's Bounty Board dungeons as a set of group finder activity ids: { [id] = true }.
function EKO:BountyActSet()
    local set = {}
    local bt = self:Bounties()
    if not bt then return set end
    for _, bnt in ipairs(self:ParseBounties(bt.text)) do
        local id = self:BountyActId(bnt.name)
        if id then set[id] = true end
    end
    return set
end

-- This week's Bounty Board dungeon names, comma-separated, or nil when none are posted.
-- How many active listings in the group finder want this activity.
function EKO:BountyLooking(actId)
    local B, store = GuildOS.LFGBoard, GuildOS.db and GuildOS.db.lfgBoard
    if not (actId and B and store) then return 0 end
    local n = 0
    for _, e in ipairs(B:ActiveList(store, GetServerTime())) do
        for _, id in ipairs(e.acts or {}) do
            if id == actId then n = n + 1 break end
        end
    end
    return n
end

function EKO:BountyNames()
    local bt = self:Bounties()
    local list = bt and self:ParseBounties(bt.text) or {}
    if #list == 0 then return nil end
    local names = {}
    for _, bnt in ipairs(list) do names[#names + 1] = bnt.name end
    return table.concat(names, ", ")
end

function EKO:ParseBounties(text)
    local out = {}
    for raw in (tostring(text or ""):gsub("|", "") .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw:gsub("\r", ""):match("^%s*(.-)%s*$")
        if line ~= "" then
            local tier, name = line:match("^(%a+)%s*:%s*(.+)$")
            if not (tier and ({ low = 1, mid = 1, high = 1, max = 1 })[tier:lower()]) then tier, name = nil, line end
            out[#out + 1] = { tier = tier and (tier:sub(1, 1):upper() .. tier:sub(2):lower()) or nil, name = EKO.FixBountyName(name) }
        end
    end
    return out
end

-- Boards planned ahead, keyed by the Monday they start (YYYY-MM-DD, the client's own clock like the week itself).
-- When a week has no board posted, the planned one is put up by itself, so nobody has to type it on the day. An
-- officer who posts a board by hand still wins: a hand-posted board carries a later revision than the plan.
-- Planned Dec 15 for the Guild Master's two weeks away: weeks 6 and 7, no dungeon from weeks 4 and 5 where the
-- tier has another to use, and the dungeons the guild clears least come first.
EKO.BOARD_SCHEDULE = {
    ["2026-12-21"] = "Low: Wailing Caverns\nLow: Deadmines\nMid: Blackfathom Deeps\nMid: Shadowfang Keep\nHigh: Drowned City\nHigh: Krol'dok Stronghold\nMax: Sunken Temple\nMax: Zul'Farrak",
    ["2026-12-28"] = "Low: Hall of Thanes\nLow: Ragefire Chasm\nMid: The Stockade\nMid: Razorfen Kraul\nHigh: Uldaman\nHigh: Scarlet Monastery\nMax: Blackmaw Hold\nMax: Maraudon",
}
EKO.AUTO_BY = "Auto schedule"

function EKO:ScheduledBoard()
    local ws = self:WeekStart()
    local text = self.BOARD_SCHEDULE[date("%Y-%m-%d", ws)]
    if not text then return nil end
    return { text = text, rev = ws + 1, by = self.AUTO_BY, week = ws }
end

function EKO:Bounties()
    local db = self:DB()
    if not db then return nil end
    local b = db.bounty
    if b and self:SameWeek(b.week) then return b end
    local plan = self:ScheduledBoard()
    if plan then db.bounty = plan; return plan end
    return nil
end

-- Whether a dungeon is on this week's Bounty Board. The board's lines read "Low: The Hall of Thanes", matched
-- by name either way round, as the sheet's clears are (BountyClaims).
function EKO:BoardHas(dungeonName)
    local b = self:Bounties()
    if not b or type(b.text) ~= "string" then return false end
    local key = tostring(dungeonName or ""):lower():gsub("^the ", "")
    if key == "" then return false end
    for line in b.text:gmatch("[^\n]+") do
        local name = EKO.FixBountyName(line:gsub("^%s*%a+:%s*", "")):lower():gsub("^%s*the ", ""):gsub("%s+$", "")
        if name ~= "" and (name == key or name:find(key, 1, true) or key:find(name, 1, true)) then return true end
    end
    return false
end

local function sendBounty(b)
    if GuildOS.SyncService and b then
        GuildOS.SyncService:Publish("ekobounty", "set", { text = b.text, rev = b.rev, by = b.by, week = b.week }, { priority = "NORMAL" })
    end
end

-- Push (officers): send this week's Bounty Board, Location of the Week, raffle list and verified clears
-- to everyone with OutlawOS again. Each record is stamped with a fresh revision, so a client that holds an
-- older copy takes this one. Saving the board or the spots already sends them; this is for a member who
-- missed it. Once every 20 seconds.
EKO.PUSH_GAP = 20
function EKO:PushBoard()
    if not GuildOS:IsOfficer() then GuildOS:Print("Only officers can push the board.") return false end
    if not GuildOS.SyncService then GuildOS:Print("Sync isn't ready yet.") return false end
    local t = GetTime and GetTime() or 0
    if self._lastPush and t - self._lastPush < self.PUSH_GAP then
        GuildOS:Print("You just pushed. Give it a few seconds.")
        return false
    end
    self._lastPush = t
    local db = self:DB()
    local stamp = now()
    local sent = 0
    local b = self:Bounties()
    if b then b.rev = stamp; sendBounty(b); sent = sent + 1 end
    for _, kind in ipairs({ "lotw", "bountyclears", "bountyclearsform", "raffle" }) do
        local rec = db and db.shared and db.shared[kind]
        if type(rec) == "table" then
            rec.rev = stamp
            GuildOS.SyncService:Publish("ekomisc", "set", { kind = kind, rev = rec.rev, by = rec.by, data = rec.data }, { priority = "NORMAL" })
            sent = sent + 1
        end
    end
    if sent == 0 then
        GuildOS:Print("Nothing to push yet. Post the Bounty Board or the Location of the Week first.")
    else
        db.pushedAt = stamp
        GuildOS:Print("Pushed the Bounty Board and Location of the Week to everyone with OutlawOS. Their screens update within a minute.")
    end
    return sent > 0
end

function EKO:SaveBounties(text)
    if not GuildOS:IsOfficer() then GuildOS:Print("Only officers can set the Bounty Board.") return end
    local db = self:DB()
    db.bounty = { text = text, rev = now(), by = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player"), week = self:WeekStart() }
    sendBounty(db.bounty)
    if self.journalRefresh then GuildOS:SafeCall(self.journalRefresh) end
    GuildOS:Print("EKO: this week's Bounty Board is set and sent to everyone with OutlawOS.")
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekobounty = true
    GuildOS.SyncService:On("ekobounty", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.rev) ~= "number" or type(d.text) ~= "string" then return end
        if not GuildOS:IsOfficerByName(sender) then return end
        local db = EKO:DB()
        if not db then return end
        if db.bounty and (db.bounty.rev or 0) >= d.rev then return end
        db.bounty = { text = d.text, rev = d.rev, by = d.by or sender, week = d.week }
        if EKO.journalRefresh then GuildOS:SafeCall(EKO.journalRefresh) end
    end)
end

-- An officer's client sends the planned board once the week turns, so a player on an older version, or one who was
-- offline at the reset, gets it too. Every five minutes; it sends only a planned board, once for the week.
local function sendPlanned()
    local b = EKO:Bounties()
    if b and b.by == EKO.AUTO_BY and GuildOS:IsOfficer() and EKO._planSent ~= b.week then
        EKO._planSent = b.week
        sendBounty(b)
        if EKO.journalRefresh then GuildOS:SafeCall(EKO.journalRefresh) end
    end
end
C_Timer.NewTicker(300, function() GuildOS:SafeCall(sendPlanned) end)

local bountyEv = CreateFrame("Frame")
bountyEv:RegisterEvent("PLAYER_LOGIN")
bountyEv:SetScript("OnEvent", function()
    C_Timer.After(30, function()
        GuildOS:SafeCall(function()
            local b = EKO:Bounties()
            if b and GuildOS:IsOfficer() then sendBounty(b) end
        end)
    end)
end)

-- A small text editor popup: title, hint, text, onSave(text).
function EKO:TextPopup(title, hint, text, onSave)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local f = self.textPopup
    if not f then
        f = CreateFrame("Frame", "GuildOSEKOTextPopup", UIParent, "BackdropTemplate")
        f:SetSize(520, 300)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a or 1)
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        table.insert(UISpecialFrames, "GuildOSEKOTextPopup")
        f.title = UI:CreateTitle(f, "", 14)
        f.title:SetPoint("TOPLEFT", 14, -12)
        f.hint = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        f.hint:SetPoint("TOPLEFT", 14, -34)
        f.hint:SetPoint("TOPRIGHT", -14, -34)
        f.hint:SetJustifyH("LEFT")
        local well = CreateFrame("Frame", nil, f, "BackdropTemplate")
        well:SetPoint("TOPLEFT", 12, -64)
        well:SetPoint("BOTTOMRIGHT", -12, 48)
        well:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        well:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
        well:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
        -- A long paste (a week of clears) has to scroll inside the box, not spill out of it: the edit box is the
        -- scroll child, as wide as the scroll area, and as tall as its text.
        if well.SetClipsChildren then well:SetClipsChildren(true) end
        local sf = CreateFrame("ScrollFrame", nil, well, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 6, -6)
        sf:SetPoint("BOTTOMRIGHT", -26, 6)
        local edit = CreateFrame("EditBox", nil, sf)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetWidth(460)
        GuildOS:ApplyFont(edit, 12)
        edit:SetTextColor(C.text.r, C.text.g, C.text.b)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        sf:SetScrollChild(edit)
        sf:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then edit:SetWidth(w) end end)
        edit:SetScript("OnCursorChanged", function(self, x, y, w, h)
            local top = sf:GetVerticalScroll()
            local view = sf:GetHeight() or 0
            y = -(y or 0)
            if y < top then sf:SetVerticalScroll(y)
            elseif y + (h or 0) > top + view then sf:SetVerticalScroll(y + (h or 0) - view) end
        end)
        well:EnableMouse(true)
        well:SetScript("OnMouseDown", function() edit:SetFocus() end)
        f.scroll = sf
        f.edit = edit
        local cancel = UI:CreateButton(f, "Cancel", 80, 24)
        cancel:SetPoint("BOTTOMRIGHT", -12, 12)
        cancel:SetScript("OnClick", function() f:Hide() end)
        local save = UI:CreateButton(f, "Save", 80, 24)
        save:SetPoint("RIGHT", cancel, "LEFT", -8, 0)
        if UI.SetButtonVariant then UI:SetButtonVariant(save, "primary") end
        save:SetScript("OnClick", function()
            if f.onSave then f.onSave(f.edit:GetText()) end
            f:Hide()
        end)
        self.textPopup = f
    end
    f.title:SetText(title or "")
    f.hint:SetText(hint or "")
    f.onSave = onSave
    f.edit:SetText(text or "")
    f:Show(); f:Raise()
    if f.scroll then f.scroll:SetVerticalScroll(0) end
end

----------------------------------------------------------------------
-- Drawing: one block per call, into a frame of its own across the Journal's content.
----------------------------------------------------------------------
local jBlocks = {}
local function block(content, key, y)
    local b = jBlocks[key]
    if not b or b:GetParent() ~= content then
        b = CreateFrame("Frame", nil, content)
        jBlocks[key] = b
    end
    clear(b)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, -y)
    b:SetPoint("TOPRIGHT", 0, -y)
    b:Show()
    return b
end

local function txt(parent, s, x, y, w, size, col)
    local UI, C = GuildOS.UI, GuildOS.Colors
    col = col or C.text
    local fs = UI:CreateText(parent, s or "", size or 12, col.r, col.g, col.b)
    fs:SetPoint("TOPLEFT", x, -y)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(w and true or false)
    return fs
end

local function nameColored(s, m, classes)
    local cls = (m and m.class) or (classes and classes[s])
    local hex = cls and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(cls)
    if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
    return "|cff" .. hex .. s .. "|r"
end

local function classMap()
    local out = {}
    for name, m in pairs(EKO:Roster()) do out[name] = m.class end
    return out
end

-- Returns the y under the block. `first` is false for every block (THIS WEEK comes first).
function EKO:JournalBlock(key, content, y, width)
    local UI, C = GuildOS.UI, GuildOS.Colors
    y = y + 20
    local b = block(content, key, y)
    local title = UI:CreateSectionTitle(b, "", false)
    title:SetPoint("TOPLEFT", 0, 0)
    local by = 24
    local classes = classMap()

    if key == "bounty" then
        local bt = self:Bounties()
        local list = bt and self:ParseBounties(bt.text) or {}
        title:SetText("BOUNTY BOARD  ·  this week")
        if GuildOS:IsOfficer() then
            local set = UI:CreateButton(b, "Set bounties", 100, 20)
            set:SetPoint("TOPRIGHT", 0, 2)
            set:SetScript("OnClick", function()
                EKO:TextPopup("This week's Bounty Board", "One dungeon per line. Start with Low:, Mid:, High: or Max: (50+) for its tier, e.g.  Low: The Hall of Thanes",
                    bt and bt.text or "Low: \nLow: \nMid: \nMid: \nHigh: \nHigh: \nMax: \nMax: ", function(t) EKO:SaveBounties(t) end)
            end)
            local sc = UI:CreateButton(b, "Set verified clears", 130, 20)
            sc:SetPoint("TOPRIGHT", -106, 2)
            sc:SetScript("OnClick", function()
                local cs = shared("bountyclears")
                local cur = (type(cs) == "table" and EKO:SameWeek(cs.week)) and (cs.text or "") or ""
                EKO:TextPopup("Verified clears",
                    "Paste this week's rows from the Bounty Board sheet's Clears tab, columns A to J, all at once. Only the newest week in the paste counts. Each Clear # with three or more Outlaws marks its dungeon's poster. Clear the box to remove them.",
                    cur, function(t)
                        EKO:SetShared("bountyclears", { text = t, week = (t ~= "" and EKO:WeekStart()) or nil })
                    end)
            end)
        end
        if #list == 0 then
            txt(b, GuildOS:IsOfficer() and "No bounties set for this week. Use Set bounties." or "This week's bounties aren't set yet.", 0, by, width, 12, C.textSoft)
            by = by + 20
        else
            for i, bnt in ipairs(list) do
                local row = newRow(b, by, i, 26)
                local done = self:BountyClaims(bnt.name)
                cell(row, bnt.tier and (GuildOS.GoldEsc() .. bnt.tier .. "|r") or "", 8, 50)
                cell(row, bnt.name, 60, 220)
                if #done > 0 then
                    local names = {}
                    for _, s in ipairs(done[#done].who) do names[#names + 1] = nameColored(s, nil, classes) end
                    cell(row, string.format(GuildOS.Esc("66dd66") .. "cleared %dx|r", #done), 290, 90)
                    cell(row, table.concat(names, ", ") .. (#done > 1 and string.format("  (+%d more group%s)", #done - 1, #done > 2 and "s" or "") or ""), 385, math.max(100, width - 390))
                else
                    cell(row, GuildOS.Esc("888888") .. "not cleared yet|r", 290, 120)
                end
                by = by + 28
            end
            txt(b, "Verified clears from the Bounty Board tracker (screenshots in #bb-submissions). Names shown are the latest group; credit goes to mains.", 0, by + 2, width, 10, C.textSoft)
            by = by + 30
        end

    elseif key == "leaders" then
        local levelers, runners = self:Leaderboards()
        title:SetText("TOP OUTLAWS  ·  this week")
        local colW = math.floor((width - 24) / 2)
        local function board(x, head, list, unit)
            txt(b, head, x, by, colW, 11, C.label)
            local yy = by + 18
            if #list == 0 then txt(b, "Nobody yet this week.", x, yy, colW, 12, C.textSoft); return yy + 18 end
            for i = 1, math.min(BOARD_N, #list) do
                local e = list[i]
                txt(b, string.format("%d.  %s", i, nameColored(e.name, e.m, classes)), x, yy, colW - 80, 12)
                local n = txt(b, string.format(unit, e.n), x + colW - 80, yy, 80, 12, C.textSoft)
                n:SetJustifyH("RIGHT")
                yy = yy + 18
            end
            return yy
        end
        local y1 = board(0, "MOST LEVELS GAINED", levelers, "+%d")
        local y2 = board(colW + 24, "MOST DUNGEON RUNS", runners, "%d runs")
        by = math.max(y1, y2) + 6
        local y3 = board(0, "TOP NOTORIETY CLIMBERS", self:NotorietyClimbers("week", BOARD_N), "+%d pts")
        local y4 = board(colW + 24, "NOTORIETY CLIMBERS  ·  this month", self:NotorietyClimbers("month", BOARD_N), "+%d pts")
        by = math.max(y3, y4) + 6
        local function shout(list, label, unit)
            local parts = {}
            for i = 1, math.min(BOARD_N, #list) do parts[#parts + 1] = list[i].name .. " " .. string.format(unit, list[i].n) end
            local s = label .. table.concat(parts, ", ") .. "! Great work Outlaws!"
            if #s > 250 then s = s:sub(1, 247) .. "..." end
            ChatFrame_OpenChat("/g " .. s)
        end
        local b1 = UI:CreateButton(b, "Shout out levelers", 140, 20)
        b1:SetPoint("TOPLEFT", 0, -by)
        b1:SetScript("OnClick", function() shout(levelers, "Top levelers this week: ", "+%d") end)
        local b2 = UI:CreateButton(b, "Shout out dungeon runners", 180, 20)
        b2:SetPoint("TOPLEFT", colW + 24, -by)
        b2:SetScript("OnClick", function() shout(runners, "Top dungeon runners this week: ", "(%d)") end)
        by = by + 26
        txt(b, "Week runs Monday to Sunday. Levels are counted from each member's level when OutlawOS first saw them this week; runs are dungeon clears OutlawOS logged.", 0, by, width, 10, C.textSoft)
        by = by + 30

    elseif key == "levelfirsts" then
        local firstAt, classMax = self:LevelFirsts()
        title:SetText("LEVEL FIRSTS")
        local x = 0
        for _, lvl in ipairs(self.LEVEL_FIRSTS) do
            local f = firstAt[lvl]
            txt(b, "FIRST TO " .. lvl, x, by, 150, 10, C.label)
            txt(b, f and nameColored(f.name, nil, classes) or GuildOS.Esc("888888") .. "no one yet|r", x, by + 14, 150, 12)
            if f then txt(b, date("%Y-%m-%d", f.at), x, by + 30, 150, 10, C.textSoft) end
            x = x + 160
            if x + 150 > width then x = 0; by = by + 52 end
        end
        if x > 0 then by = by + 52 end
        txt(b, "FIRST OF EACH CLASS TO " .. (GuildOS.Client and GuildOS.Client.maxLevel or 60), 0, by + 4, width, 10, C.label)
        by = by + 22
        local parts = {}
        for _, cls in ipairs(self.CLASSES) do
            local f = classMax[cls]
            local label = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or cls
            local hex = GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(cls) or "ffffff"
            parts[#parts + 1] = "|cff" .. hex .. label .. "|r: " .. (f and f.name or GuildOS.Esc("888888") .. "open|r")
        end
        txt(b, table.concat(parts, "   ·   "), 0, by, width, 12)
        by = by + 40

    elseif key == "recent" then
        local runs = self:Runs(now() - 7 * DAY)
        title:SetText(string.format("RECENT GUILD CLEARS  (%d this week)", #self:Runs(self:WeekStart())))
        if #runs == 0 then
            txt(b, "No dungeon clears logged in the last 7 days.", 0, by, width, 12, C.textSoft)
            by = by + 20
        end
        for i = 1, math.min(RECENT_RUNS, #runs) do
            local r = runs[i]
            local row = newRow(b, by, i, 26)
            cell(row, date("%m/%d %I:%M %p", r.at), 8, 110, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            cell(row, string.format("%s  ·  %d bosses", r.name, r.bosses), 125, 240)
            local names = {}
            for _, s in ipairs(r.who) do names[#names + 1] = nameColored(s, nil, classes) end
            cell(row, table.concat(names, ", "), 375, math.max(100, width - 380))
            by = by + 28
        end
        if #runs > RECENT_RUNS then txt(b, string.format("... and %d more this week.", #runs - RECENT_RUNS), 0, by, width, 11, C.textSoft); by = by + 18 end
    end

    b:SetHeight(by)
    return y + by
end

----------------------------------------------------------------------
-- OUTLAW EXTRAS (Nov 21): Wanted posters, Bounty Hunter of the Month, Raffle, Location of the Week,
-- Notoriety, Ledger seals, rank lore, anniversaries, the Ledger signing, farewell lines, strikes,
-- Quote the Code, the Outlaw Gazette, the recruit ad rotator, Group Up, Safehouses, the Tavern and
-- Campfire nights. Shared state goes out on one sync domain, "ekomisc", accepted only from officers.
----------------------------------------------------------------------
local GOLDC = GuildOS.GoldEsc()
local GREY = GuildOS.Esc("888888")
local GREEN = GuildOS.Esc("66dd66")

-- Rank lore (roster tooltips).
EKO.RANK_LORE = {
    ["Guild Master"] = "The Matriarch. Keeper of the Ledger and the Gilded Feather.",
    ["GM Alt"] = "The Matriarch in disguise.",
    ["Co-Guild Master"] = "Holds the Ledger when the Matriarch rides out.",
    ["Officer"] = "Inner Circle. Keeps the gang together and the Code kept.",
    ["Raid Marshal"] = "Leads the big jobs: raids and the Raid of the Month.",
    ["Herald"] = "Spreads the word. Recruiters and event organizers.",
    ["Veteran Outlaw"] = "Rode with the gang through thick and thin.",
    ["Outlaw"] = "Signed the Ledger and earned their colors.",
    ["Alter Ego"] = "Another face of a known Outlaw.",
    ["Recruit"] = "New to the road. Earning their colors.",
}

EKO.CODE_RULES = {
    { key = "respect", text = "Outlaw Code: respect everyone. No harassment, keep it friendly." },
    { key = "pg13", text = "Outlaw Code: keep guild chat PG-13 please." },
    { key = "drama", text = "Outlaw Code: no drama or politics in guild chat. Take it to whispers or let it go." },
    { key = "ninja", text = "Outlaw Code: no ninja looting. Roll need only on gear you'll use." },
    { key = "strikes", text = "Heads up: we use 3 strikes. A verbal warning, then a written warning, then removal." },
    { key = "slurs", text = "Outlaw Code: slurs and harassment mean removal on the spot. No exceptions." },
}

EKO.RECRUIT_ADS = {
    "<Eastern Kingdoms Outlaws> is recruiting! Casual 21+ guild with weekly Bounty Board dungeons, a Sunday gold raffle, Location of the Week hunts and raids starting Dec 9. Whisper me for an invite!",
    "Looking for a crew? The Outlaws ride every week: Bounty Board dungeons, Sunday raffle, Location of the Week and raids soon. 530+ members, active Discord. Whisper for an invite!",
    "Sign the Ledger with <Eastern Kingdoms Outlaws>! Weekly bounties pay out in raffle entries, LotW finders win gold, raids launch Dec 9. All levels and alts welcome. Whisper me!",
    "<Eastern Kingdoms Outlaws>: free by choice, bound by bond. Casual leveling crew with weekly events, raffles, dungeon bounties and a chill Discord voice chat. Whisper for an invite!",
    "Tired of quiet guilds? EKO runs Bounty Board dungeons, a Sunday raffle, Location of the Week and Raid of the Month. Over 500 Outlaws and growing. Whisper me to join!",
}

EKO.FAREWELLS = {
    "%s rode off into the sunset",
    "%s took the back road out of Goldshire",
    "%s left the Ledger behind",
    "%s slipped out the tavern's back door",
    "%s rode off without a word",
}

EKO.CAMPFIRES = {
    { name = "Goldshire Hangout", tag = "Relax and chat by the fire!", game = "Campfire night! Come hang out at the Lion's Pride Inn in Goldshire, and hop in the Goldshire voice channel. No agenda, just Outlaws being Outlaws.",
      discord = ":ekoswords: **Campfire Night: Goldshire Hangout** :ekoswords:\nCome hang out at the Lion's Pride Inn in Goldshire and hop in the Goldshire voice channel. No agenda, just Outlaws being Outlaws!" },
    { name = "Fishing Derby", tag = "Cast a line and swap stories!", game = "Fishing derby tonight! Biggest catch wins gold. Grab a pole and meet at the Goldshire pond, all levels welcome.",
      discord = ":ekoswords: **Campfire Night: Fishing Derby** :ekoswords:\nBiggest catch wins gold! Grab a pole and meet at the Goldshire pond. All levels welcome." },
    { name = "Duel Night", tag = "Sharpen your skills!", game = "Duel night outside Goldshire! Friendly duels, bragging rights on the line. Come watch or fight, all levels welcome.",
      discord = ":ekoswords: **Campfire Night: Duel Night** :ekoswords:\nFriendly duels outside Goldshire, bragging rights on the line. Come watch or fight!" },
    { name = "Transmog Contest", tag = "Show off your style!", game = "Transmog contest tonight! Show off your best Outlaw look in Goldshire. Winner gets gold and eternal glory.",
      discord = ":ekoswords: **Campfire Night: Transmog Contest** :ekoswords:\nShow off your best Outlaw look in Goldshire. Winner gets gold and eternal glory!" },
    { name = "Bounty Rush", tag = "One last run together!", game = "Bounty rush tonight! Let's clear as many Bounty Board dungeons as we can. Every clear is a raffle entry. Ask in guild for a group!",
      discord = ":ekoswords: **Campfire Night: Bounty Rush** :ekoswords:\nLet's clear as many Bounty Board dungeons as we can tonight. Every clear is a raffle entry! Ask in guild chat for a group." },
}

EKO.SAFEHOUSE_DEFAULTS = {
    { name = "The Gilded Feather (Lion's Pride Inn, Goldshire)", map = 1429, x = 43.8, y = 65.8 },
}

local function meName() return (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player") end

local function monthKey(t) return date("%Y-%m", t or now()) end

-- A crown is for the month it was won and shows through the month after, so the crown on show this month
-- is the one stamped with last month. (Crowns set before 1.45.30 were stamped with the month they showed in;
-- the one-time EKO:MigrateHunterRule moves the current one back.)
local function prevMonthKey(t)
    local d = date("*t", t or now())
    d.day = 1
    d.month = d.month - 1
    return date("%Y-%m", time(d))
end
local function crownKey() return prevMonthKey(now()) end
local function monthLabel(key)
    local y, m = tostring(key or ""):match("^(%d+)%-(%d+)$")
    if not y then return "" end
    return date("%B %Y", time({ year = tonumber(y), month = tonumber(m), day = 1 }))
end

-- Shared state: officers write, everyone with OutlawOS reads. db.eko.shared[kind] = { rev, by, data }.
local function shared(kind)
    local db = EKO:DB()
    if not db then return nil end
    db.shared = db.shared or {}
    local s = db.shared[kind]
    return s and s.data
end

-- The shared record of a kind (for modules outside this file).
function EKO:GetShared(kind) return shared(kind) end

local refreshers = {}

-- true while the member is typing in a field inside this panel: a rebuild would delete the field, drop the
-- focus and send the next keys to the action bars (typing the R of a name cast a spell)
local function typingIn(panel)
    local f = GetCurrentKeyboardFocus and GetCurrentKeyboardFocus()
    if not f or not f.IsObjectType or not f:IsObjectType("EditBox") then return false end
    local p = f
    while p do
        if p == panel then return true end
        p = p.GetParent and p:GetParent() or nil
    end
    return false
end
local refreshAll
-- From the guild's traffic: officers re-send every shared record at login and in answer to each member's ask, so
-- dozens can arrive in a few seconds. One repaint covers a burst (at most every 3 seconds) instead of one per
-- record, each of which rebuilt the Now tab and every open desk (1.53.00: the biggest source of garbage).
local function refreshSoon() GuildOS:Coalesce("eko shared refresh", 3, function() refreshAll() end) end
refreshAll = function()
    for _, fn in pairs(refreshers) do GuildOS:SafeCall(fn) end
    -- The Bounty Board on the Desk and the home page read the same shared data: repaint them too.
    if EKO.journalRefresh then GuildOS:SafeCall(EKO.journalRefresh) end
    if EKO.moviesRefresh then GuildOS:SafeCall(EKO.moviesRefresh) end
    if GuildOS.DashboardRefresh then GuildOS:SafeCall(GuildOS.DashboardRefresh) end
end

-- Raffle weeks, shared (1.52.15): the weeks each Outlaw was in the weekly raffle and the weeks they won, so every
-- screen counts the same keepsakes. data = { e = { [main] = "12,13,15" }, x = { [main] = "13" } } with weeks counted
-- from launch (a week is 7 days from 2026-11-04). Officers add to it; a copy from another officer is merged, never replaced.
EKO.RW_EPOCH = 1793750400
function EKO.RaffleWeekIdx(ts) return math.floor(((tonumber(ts) or 0) - EKO.RW_EPOCH) / 604800) end
local function rwParse(str)
    local out = {}
    for n in tostring(str or ""):gmatch("%-?%d+") do out[tonumber(n)] = true end
    return out
end
local function rwText(set)
    local l = {}
    for k in pairs(set) do l[#l + 1] = k end
    table.sort(l)
    return table.concat(l, ",")
end
local function rwUnion(a, b)
    local out = { e = {}, x = {} }
    for _, part in ipairs({ "e", "x" }) do
        for _, src in ipairs({ a, b }) do
            for name, str in pairs(type(src) == "table" and type(src[part]) == "table" and src[part] or {}) do
                if type(name) == "string" then
                    local set = out[part][name] and rwParse(out[part][name]) or {}
                    for k in pairs(rwParse(str)) do set[k] = true end
                    out[part][name] = rwText(set)
                end
            end
        end
    end
    return out
end
EKO.SharedMerge = EKO.SharedMerge or {}
EKO.SharedMerge.raffleweeks = function(mine, theirs) return rwUnion(mine, theirs) end

function EKO:RaffleWeeksData()
    local d = shared("raffleweeks")
    return type(d) == "table" and d or { e = {}, x = {} }
end

-- An officer's client adds this week's entrants and every winner it knows (this week's and the saved history) to the
-- shared record, when that adds something. At most once every five minutes.
function EKO:SyncRaffleWeeks()
    if not GuildOS:IsOfficer() or not self.SetShared then return end
    local t = GetTime and GetTime() or 0
    if self._rwAt and t - self._rwAt < 300 then return end
    self._rwAt = t
    local add = { e = {}, x = {} }
    local function put(part, name, idx)
        local main = self:MainOf(short(name) or name)
        if not main or main == "" then return end
        add[part][main] = add[part][main] or {}
        add[part][main][idx] = true
    end
    local okT, tix = pcall(self.WeekTickets, self)
    if okT and type(tix) == "table" then
        local wi = EKO.RaffleWeekIdx(self:WeekStart())
        for nm, tk in pairs(tix) do
            if type(tk) == "table" and (tonumber(tk.n) or 0) > 0 then put("e", nm, wi) end
        end
    end
    local raf = shared("raffle")
    if type(raf) == "table" then
        local function wins(list, week)
            local wk = tonumber(week)
            if not wk then return end
            for _, w in ipairs(type(list) == "table" and list or {}) do
                if type(w) == "table" and w.name then
                    local idx = EKO.RaffleWeekIdx(wk)
                    put("e", w.name, idx); put("x", w.name, idx)
                end
            end
        end
        wins(raf.winners, EKO.RaffleDrawWeek(raf))
        for _, h in ipairs(type(raf.history) == "table" and raf.history or {}) do
            if type(h) == "table" then wins(h.winners, h.week) end
        end
    end
    local cur = self:RaffleWeeksData()
    local changed = false
    local packed = { e = {}, x = {} }
    for _, part in ipairs({ "e", "x" }) do
        for name, set in pairs(add[part]) do
            local have = rwParse(type(cur[part]) == "table" and cur[part][name] or "")
            for k in pairs(set) do if not have[k] then changed = true end end
            packed[part][name] = rwText(set)
        end
    end
    if not changed then return end
    self:SetShared("raffleweeks", rwUnion(cur, packed), "BULK")
end

function EKO:SetShared(kind, data, priority)
    if not GuildOS:IsOfficer() then GuildOS:Print("Only officers can change that.") return false end
    local db = self:DB()
    db.shared = db.shared or {}
    local rec = { rev = now(), by = meName(), data = data }
    db.shared[kind] = rec
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("ekomisc", "set", { kind = kind, rev = rec.rev, by = rec.by, data = data }, { priority = priority or "BULK" })
    end
    refreshAll()
    return true
end

-- Strikes stay with officers: other members' clients drop them.
local OFFICER_ONLY = { strikes = true, raidnotes = true }

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekomisc = true
    GuildOS.SyncService:On("ekomisc", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.kind) ~= "string" or type(d.rev) ~= "number" then return end
        if not GuildOS:IsOfficerByName(sender) then return end
        EKO._heardMisc = EKO._heardMisc or {}
        EKO._heardMisc[d.kind] = { rev = d.rev, at = now() }   -- another officer has just sent this record
        if OFFICER_ONLY[d.kind] and not GuildOS:IsOfficer() then return end
        local db = EKO:DB()
        if not db then return end
        db.shared = db.shared or {}
        local cur = db.shared[d.kind]
        local merge = EKO.SharedMerge and EKO.SharedMerge[d.kind]
        -- a record that merges also takes a copy of the very same revision: two officers can save in the same second
        if cur and (cur.rev or 0) > d.rev then return end
        if cur and (cur.rev or 0) == d.rev and not merge then return end
        -- the very same record again (an officer re-sending what everyone has): nothing to merge or repaint
        if cur and (cur.rev or 0) == d.rev and cur.by == (d.by or sender) then return end
        local data = d.data
        if merge and cur and type(cur.data) == "table" and type(data) == "table" then
            local ok, m = pcall(merge, cur.data, data, d.by or sender)
            if ok and type(m) == "table" then data = m end
        end
        db.shared[d.kind] = { rev = d.rev, by = d.by or sender, data = data }
        refreshSoon()
    end)
end

-- An officer's client sends what it holds again 35 seconds after login, so anyone offline catches up.
local miscEv = CreateFrame("Frame")
miscEv:RegisterEvent("PLAYER_LOGIN")
miscEv:SetScript("OnEvent", function()
    C_Timer.After(35, function()
        GuildOS:SafeCall(function()
            if not GuildOS:IsOfficer() or not GuildOS.SyncService then return end
            if GuildOS.WebExtras and GuildOS.WebExtras.PublishCfg then GuildOS.WebExtras.PublishCfg() end
            local db = EKO:DB()
            for kind, rec in pairs(db and db.shared or {}) do
                GuildOS.SyncService:Publish("ekomisc", "set", { kind = kind, rev = rec.rev, by = rec.by, data = rec.data }, { priority = "BULK" })
            end
        end)
    end)
end)

-- Once per officer client, after the sync has caught up (40 seconds after login): moves the crown to the 1.45.30 rule.
local hunterEv = CreateFrame("Frame")
hunterEv:RegisterEvent("PLAYER_LOGIN")
hunterEv:SetScript("OnEvent", function()
    C_Timer.After(40, function() GuildOS:SafeCall(function() EKO:MigrateHunterRule() end) end)
end)

-- Catching up at login: 25 seconds after login every client asks the guild for the Bounty Board, Location of
-- the Week, raffle list and verified clears, saying which revision of each it holds. An officer that holds a
-- newer one answers, after a short random wait so the officers don't all answer at once. Only an officer's
-- answer is accepted, as with every shared record, and a client keeps whichever revision is newest.
EKO.ASK_KINDS = { "lotw", "bountyclears", "bountyclearsform", "raffle", "movie", "bankgoal", "recruitrules", "keepsakes", "raffleweeks", "raidranks", "eggspots", "cwspots", "cwpages", "msspots" }
local askedAt = {}
if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekoask = true
    GuildOS.SyncService:On("ekoask", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.revs) ~= "table" then return end
        if not GuildOS:IsOfficer() then return end
        local who = short(sender)
        if not who or who == short(meName()) then return end
        local t = GetTime and GetTime() or 0
        if askedAt[who] and t - askedAt[who] < 60 then return end
        askedAt[who] = t
        C_Timer.After(1 + math.random() * 7, function()
            GuildOS:SafeCall(function()
                local db = EKO:DB()
                if not db then return end
                local b = EKO:Bounties()
                if b and (b.rev or 0) > (tonumber(d.revs.bounty) or 0) then sendBounty(b) end
                for _, kind in ipairs(EKO.ASK_KINDS) do
                    local rec = db.shared and db.shared[kind]
                    if type(rec) == "table" and (rec.rev or 0) > (tonumber(d.revs[kind]) or 0) then
                        GuildOS.SyncService:Publish("ekomisc", "set", { kind = kind, rev = rec.rev, by = rec.by, data = rec.data }, { priority = "NORMAL" })
                    end
                end
            end)
        end)
    end)
end

local askEv = CreateFrame("Frame")
askEv:RegisterEvent("PLAYER_LOGIN")
askEv:SetScript("OnEvent", function()
    C_Timer.After(25, function()
        GuildOS:SafeCall(function()
            if not (IsInGuild and IsInGuild()) or not GuildOS.SyncService then return end
            local db = EKO:DB()
            if not db then return end
            local revs = { bounty = db.bounty and db.bounty.rev or 0 }
            for _, kind in ipairs(EKO.ASK_KINDS) do
                local rec = db.shared and db.shared[kind]
                revs[kind] = type(rec) == "table" and rec.rev or 0
            end
            GuildOS.SyncService:Publish("ekoask", "ask", { revs = revs }, { priority = "NORMAL" })
        end)
    end)
end)

----------------------------------------------------------------------
-- Bounty Hunter of the Month
----------------------------------------------------------------------
function EKO:Hunter()
    local h = shared("hunter")
    if type(h) ~= "table" then return nil end
    return h
end

function EKO:HunterBanner(parent, y, width, h)
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetHeight(84)
    f:SetPoint("TOPLEFT", 0, -y)
    f:SetPoint("TOPRIGHT", 0, -y)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
    local on = h ~= nil
    if on then
        f:SetBackdropColor(0.16, 0.10, 0.04, 0.96)
        f:SetBackdropBorderColor(0.93, 0.72, 0.22, 1)
    else
        f:SetBackdropColor(0.10, 0.08, 0.06, 0.90)
        f:SetBackdropBorderColor(0.40, 0.33, 0.20, 1)
    end
    local inner = CreateFrame("Frame", nil, f, "BackdropTemplate")
    inner:SetPoint("TOPLEFT", 5, -5); inner:SetPoint("BOTTOMRIGHT", -5, 5)
    inner:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    inner:SetBackdropBorderColor(0.93, 0.72, 0.22, on and 0.45 or 0.18)
    local glow = f:CreateTexture(nil, "BACKGROUND")
    glow:SetPoint("TOPLEFT", 2, -2); glow:SetPoint("BOTTOMRIGHT", -2, 2)
    glow:SetColorTexture(1, 0.78, 0.25, on and 0.10 or 0.02)
    local rail = f:CreateTexture(nil, "ARTWORK")
    rail:SetHeight(2)
    rail:SetPoint("TOPLEFT", 8, -7); rail:SetPoint("TOPRIGHT", -8, -7)
    rail:SetColorTexture(1, 0.84, 0.32, on and 0.9 or 0.25)
    if on then
        pcall(function()
            local ag = glow:CreateAnimationGroup()
            ag:SetLooping("BOUNCE")
            local a = ag:CreateAnimation("Alpha")
            a:SetFromAlpha(1); a:SetToAlpha(0.25); a:SetDuration(2.6); a:SetSmoothing("IN_OUT")
            ag:Play()
        end)
    end
    local iconPath = media("bounty_hunter.tga")
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local ic = f:CreateTexture(nil, "OVERLAY")
        ic:SetSize(56, 56)
        ic:SetPoint(side, side == "LEFT" and 22 or -22, 0)
        ic:SetTexture(iconPath)
        if not on then ic:SetAlpha(0.3); pcall(ic.SetDesaturated, ic, true) end
    end
    local function line(s, yy, size, r, g, b, font)
        local fs = UI:CreateText(f, s, size, r, g, b)
        fs:SetPoint("TOP", 0, -yy)
        fs:SetWidth(math.max(120, width - 200))
        fs:SetJustifyH("CENTER")
        fs:SetWordWrap(false)
        if font and EKO.themeOn then pcall(fs.SetFont, fs, EKO.FONT_TITLE, size, "") end
        return fs
    end
    if on then
        line("BOUNTY HUNTER OF THE MONTH", 14, 10, 0.93, 0.72, 0.22)
        line(h.name, 28, 24, 1, 0.86, 0.35, true)
        local times = self:WasHunter(h.name)
        local sub = monthLabel(h.month) .. "  ·  +15 Notoriety"
        if times > 1 then sub = sub .. "  ·  crowned " .. times .. " times" end
        line(sub, 58, 11, 0.85, 0.78, 0.60)
        local me = (GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player") or ""
        if (me:match("^[^%-]+") or me):lower() == (h.name:match("^[^%-]+") or h.name):lower() then
            line("That's you. The guild thanks you.", 71, 10, 0.55, 0.85, 0.45)
        end
    else
        line("BOUNTY HUNTER OF THE MONTH", 16, 10, 0.60, 0.52, 0.34)
        line("The crown is up for grabs", 30, 20, 0.72, 0.62, 0.42, true)
        line("Most Bounty Points by month's end wins the crown, a skull-and-coin by your name in chat, and 15 Notoriety.", 58, 10, 0.60, 0.55, 0.45)
    end
    return f
end

function EKO:IsHunterNow(name)
    local h = self:Hunter()
    return h and h.name == name and h.month == crownKey() or false
end

function EKO:WasHunter(name)
    local h = self:Hunter()
    if not h then return 0 end
    -- one crown per month: the same name twice in a month (a re-crown after a reset) counts once
    local months, n = {}, 0
    local want = (tostring(name or ""):match("^[^%-]+") or ""):lower()
    for _, rec in ipairs(h.history or {}) do
        local who = (tostring(rec.name or ""):match("^[^%-]+") or ""):lower()
        local key = tostring(rec.month or "?")
        if who == want and not months[key] then months[key] = true; n = n + 1 end
    end
    return n
end

-- Name entry: guild members as I type, and an alt is swapped for their main.
local function rosterEntries()
    local out = {}
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    local altLinks = (GuildOS.db and GuildOS.db.altLinks) or {}
    for i = 1, n do
        local full = GetGuildRosterInfo(i)
        if full then
            local short = full:match("^([^-]+)") or full
            local key = GuildOS:KeyOfRosterName(full) or full
            local mainKey = (GuildOS.AltRootOf and GuildOS.AltRootOf(altLinks, key)) or key
            local main = tostring(mainKey):match("^([^-]+)") or tostring(mainKey)
            out[#out + 1] = { name = short, main = main, alt = main:lower() ~= short:lower() }
        end
    end
    return out
end

-- the main of a typed name when it is an alt, the member's own spelling when it is a main, else the text as typed
function EKO.ResolveMain(text)
    text = strtrim(text or "")
    if text == "" then return text, false end
    local low = (text:match("^([^-]+)") or text):lower()
    for _, e in ipairs(rosterEntries()) do
        if e.name:lower() == low then return e.main, e.alt, e.name end
    end
    return text, false
end

-- suggestions under a text box; picking one (or pressing Enter, or leaving the box) turns an alt into the main
function EKO.AttachNameSuggest(box, source)
    local UI = GuildOS.UI
    local ROWS, H = 6, 20
    local dd = CreateFrame("Frame", nil, box, "BackdropTemplate")
    dd:SetFrameStrata("FULLSCREEN_DIALOG")   -- above dialogs such as Assign a mentee, which sit in this strata
    dd:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    dd:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    dd:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 1)
    dd:SetBackdropBorderColor(GuildOS.Colors.border.r, GuildOS.Colors.border.g, GuildOS.Colors.border.b, 1)
    dd:SetFrameLevel(300)
    UI:StylePopup(dd, { noFade = true })
    dd:Hide()
    local rows = {}
    for i = 1, ROWS do
        local b = UI:CreateButton(dd, "", 200, H - 2)
        b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * H)
        b:Hide()
        rows[i] = b
    end
    local function settle()
        if source then return strtrim(box:GetText() or "") end   -- a custom list (allied guilds): the name as typed
        local name, wasAlt, alt = EKO.ResolveMain(box:GetText())
        if wasAlt then GuildOS:Print(string.format("EKO: %s is an alt, using their main %s.", alt or "?", name)) end
        if name ~= "" and name ~= box:GetText() then
            box.quiet = true
            box:SetText(name)
            box.quiet = nil
        end
        return name
    end
    box.settleName = settle
    -- how many edits turn a into b (small names only); lets "Vayonna" find "Vayonaa"
    local function dist(a, b)
        local la, lb = #a, #b
        local prev, cur = {}, {}
        for j = 0, lb do prev[j] = j end
        for i = 1, la do
            cur[0] = i
            for j = 1, lb do
                local c = (a:byte(i) == b:byte(j)) and 0 or 1
                cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + c)
            end
            prev, cur = cur, prev
        end
        return prev[lb]
    end
    local function update()
        local q = strtrim(box:GetText() or ""):lower()
        if q == "" or not box:HasFocus() then dd:Hide() return end
        local starts, has, near = {}, {}, {}
        for _, e in ipairs(source and source() or rosterEntries()) do
            local l = e.name:lower()
            if l:sub(1, #q) == q then starts[#starts + 1] = e
            elseif #q >= 2 and l:find(q, 1, true) then has[#has + 1] = e
            elseif #q >= 3 then
                local d = math.min(dist(q, l:sub(1, #q)), dist(q, l))   -- a typo in the start of the name, or in all of it
                if d <= (#q >= 6 and 2 or 1) then e.fuzz = d; near[#near + 1] = e end
            end
        end
        local function byName(a, b) return a.name < b.name end
        table.sort(starts, byName); table.sort(has, byName)
        table.sort(near, function(a, b) if a.fuzz ~= b.fuzz then return a.fuzz < b.fuzz end return a.name < b.name end)
        local list = {}
        for _, e in ipairs(starts) do list[#list + 1] = e end
        for _, e in ipairs(has) do list[#list + 1] = e end
        for _, e in ipairs(near) do list[#list + 1] = e end
        if #list == 0 then dd:Hide() return end
        local w = math.max(160, box:GetWidth() or 160)
        dd:SetWidth(w)
        local shown = math.min(ROWS, #list)
        for i, b in ipairs(rows) do
            local e = list[i]
            if e then
                b:SetWidth(w - 8)
                b.label:SetText(e.alt and (e.name .. "  |cff999999-> " .. e.main .. "|r") or (e.guild and (e.name .. "  |cff999999" .. e.guild:sub(1, 22) .. "|r") or e.name))
                b:SetScript("OnClick", function()
                    box.quiet = true
                    box:SetText(e.main)
                    box.quiet = nil
                    if e.alt and not source then GuildOS:Print(string.format("EKO: %s is an alt, using their main %s.", e.name, e.main)) end
                    dd:Hide()
                    box:ClearFocus()
                end)
                b:Show()
            else
                b:Hide()
            end
        end
        dd:SetHeight(shown * H + 8)
        dd:Show()
    end
    box.SuggestUpdate = function(userInput) if userInput and not box.quiet then update() end end
    box:HookScript("OnTextChanged", function(self, userInput) if userInput and not self.quiet then update() end end)
    box:HookScript("OnChar", function(self) if not self.quiet then update() end end)
    box:HookScript("OnEditFocusGained", update)
    box:HookScript("OnEditFocusLost", function() C_Timer.After(0.15, function() dd:Hide() end) end)
    box:HookScript("OnEnterPressed", function() settle(); dd:Hide() end)
end

function EKO:SetHunter(name)
    name = EKO.ResolveMain(name)
    if name == "" then return end
    local h = self:Hunter() or {}
    local key = crownKey()
    local history = {}
    for _, rec in ipairs(h.history or {}) do if rec.month ~= key then history[#history + 1] = rec end end
    history[#history + 1] = { name = name, month = key }
    if self:SetShared("hunter", { name = name, month = key, history = history }) then
        GuildOS:Print("EKO: " .. name .. " is Bounty Hunter of the Month (shows this month).")
    end
end

-- Clears the crown on show this month. Its record comes out of the history too; older crowns stay.
function EKO:ClearHunter()
    if not GuildOS:IsOfficer() then GuildOS:Print("Only officers can change that.") return end
    local h = self:Hunter()
    local key = crownKey()
    if not h or h.month ~= key then GuildOS:Print("There is no Bounty Hunter showing this month to clear.") return end
    local history = {}
    for _, rec in ipairs(h.history or {}) do if rec.month ~= key then history[#history + 1] = rec end end
    if self:SetShared("hunter", { history = history }) then GuildOS:Print("EKO: this month's Bounty Hunter is cleared.") end
end

-- One-time move to the 1.45.30 rule. Before it, the crown on show was stamped with the month it showed in, so
-- Ryzen's November win sat under a December stamp and counted twice. Here the crown stamped this month moves
-- back to last month (its win month), and the duplicate stamp is dropped. Runs once per client, officers only.
function EKO:MigrateHunterRule()
    local db = self:DB()
    if not db or db.hunterRule == 2 or not GuildOS:IsOfficer() then return end
    db.hunterRule = 2
    local h = self:Hunter()
    if not h or h.month ~= monthKey() then return end
    local back = prevMonthKey(now())
    local history = {}
    for _, rec in ipairs(h.history or {}) do
        if rec.month ~= monthKey() and rec.month ~= back then history[#history + 1] = rec end
    end
    history[#history + 1] = { name = h.name, month = back }
    self:SetShared("hunter", { name = h.name, month = back, history = history })
end

----------------------------------------------------------------------
-- Location of the Week
----------------------------------------------------------------------
-- "Easy: hint" / "Easy finders: A, B" lines.
function EKO:ParseLotw(text)
    local spots = {}
    for raw in (tostring(text or ""):gsub("|", "") .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw:gsub("\r", ""):match("^%s*(.-)%s*$")
        local theme = line:match("^[Tt]heme%s*:%s*(.+)$")
        local ptier, prizes = line:match("^(%a+)%s+[Pp]rizes?%s*:%s*(.*)$")
        local btier, bonus = line:match("^(%a+)%s+[Bb]onus%s*:%s*(.*)$")
        local tier, rest = line:match("^(%a+)%s+[Ff]inders?%s*:%s*(.*)$")
        if theme then
            spots.theme = theme
        elseif btier and ({ easy = 1, medium = 1, hard = 1 })[btier:lower()] then
            local t = btier:lower()
            spots[t] = spots[t] or { hint = "", finders = {} }
            if bonus ~= "" then spots[t].bonus = bonus end
        elseif ptier and ({ easy = 1, medium = 1, hard = 1 })[ptier:lower()] then
            local t = ptier:lower()
            spots[t] = spots[t] or { hint = "", finders = {} }
            spots[t].prizes = prizes
        elseif tier then
            local t = tier:lower()
            spots[t] = spots[t] or { hint = "", finders = {} }
            for part in rest:gmatch("[^,]+") do
                local n = part:match("^%s*(.-)%s*$")
                if n ~= "" then table.insert(spots[t].finders, n) end
            end
        else
            tier, rest = line:match("^(%a+)%s*:%s*(.*)$")
            if tier and ({ easy = 1, medium = 1, hard = 1 })[tier:lower()] then
                local t = tier:lower()
                spots[t] = spots[t] or { hint = "", finders = {} }
                spots[t].hint = rest
            end
        end
    end
    return spots
end

-- Location of the Week runs Friday 8 PM to Friday 8 PM.
function EKO:LotwWeekStart(t)
    t = t or now()
    local d = date("*t", t)
    local back = ((d.wday or 6) - 6) % 7   -- days since Friday
    local s = t - back * DAY - (d.hour or 0) * 3600 - (d.min or 0) * 60 - (d.sec or 0) + 20 * 3600
    if s > t then s = s - 7 * DAY end
    return s
end

-- The Nov 20 post (theme: Statues), used until an officer posts a newer week in the Outlaw Desk.
EKO.LOTW_SEED = { week = 1795222800, text = table.concat({
    "Theme: Statues",
    "Easy: In the woods where it never stops raining, someone's been waiting with open arms. Find them between the two torches.",
    "Easy prizes: 40s, 30s, 20s",
    "Easy finders: ",
    "Medium: In a forest of night where the elves keep their guard, two faces were frozen in screams, carved hard. They don't make a sound, but they watch where you tread. Find the pair that cried out, then lost their heads.",
    "Medium prizes: 60s, 40s, 30s",
    "Medium finders: ",
    "Hard: She left her homeland for a war that wasn't hers, vanished beyond a dark gate, and now greets every traveler with a bird on her arm. Find where the ranger stands guard.",
    "Hard prizes: 1g, 70s, 50s",
    "Hard finders: Oin Stormweaver, Object Oriented, Bodybagz Gravy",
}, "\n") }

-- Every past winner from the LotW tracker (Nov 13, Nov 20, Nov 27 and Dec 4), so seals and Notoriety count them.
EKO.LOTW_TALLY_SEED = {
    ["Oin Stormweaver"] = 1, ["Object Oriented"] = 1, ["Bodybagz Gravy"] = 1,
    ["Freya Jordahl"] = 1, ["Brannoc Grimvolt"] = 1, ["Nordra Valorheart"] = 1,
    ["Pairs II"] = 3, ["Pairs Ii"] = 3, ["Fallen Toius"] = 2, ["Nameloading Nameloading"] = 1, ["Ryzen Moros"] = 1,
    -- Nov 27 (Inns), from the tracker's Winners tab
    ["Licensed Hunter"] = 2, ["Custos Veritas"] = 1, ["Ultanas Dorn"] = 1, ["Grace Crunchwell"] = 1,
    ["Invictus Dawnwalker"] = 1, ["Raien Redmoon"] = 1, ["Beren Damgalad"] = 1,
    -- Dec 4 (Winter & Snow): Licensed Hunter and Pairs (Medium 1st, 2nd) counted above, Queuq Queuq (Hard 1st)
    ["Queuq Queuq"] = 1,
}

-- Every Outlaw's Bounty Board history from the EKO Bounty Board Tracker's All-time tab (weeks 1 to 3,
-- through Dec 4, 2026, 11:45 PM EST): { Bounty Points, clears, different dungeons }, keyed by main. Clears logged after
-- BOUNTY_SEED_AT add to it; before that the tracker already has them (verified clears).
EKO.BOUNTY_SEED_AT = 1796445900
EKO.BOUNTY_ALLTIME_SEED = {
    ["Pichu Moonblade"] = { 1, 1, 1 }, ["Togepi Moonblade"] = { 1, 1, 1 }, ["Razgriz Lionstorm"] = { 1, 1, 1 },
   ["Ryzen Moros"] = { 27, 16, 9 }, ["Healz Dawnbreaker"] = { 16, 10, 7 }, ["Exadus Arrowstorm"] = { 15, 9, 5 },
    ["Draven Ironbeard"] = { 11, 6, 5 }, ["Garzhvog Ilphukiir"] = { 10, 5, 4 }, ["Dalas Nolanworth"] = { 9, 6, 4 },
    ["Wiki Cat"] = { 7, 5, 4 }, ["Nameloading Nameloading"] = { 5, 4, 2 }, ["Kinnix Kx"] = { 5, 3, 3 },
    ["Muy Chingon"] = { 5, 3, 3 }, ["Selley Wrenchgleam"] = { 5, 3, 3 }, ["Zorin Vii"] = { 4, 4, 2 },
    ["Genevieve Hunt"] = { 4, 3, 1 }, ["Thrull Deathhammer"] = { 4, 3, 2 }, ["Tylandra Dsparil"] = { 4, 3, 3 },
    ["Beren Damgalad"] = { 4, 2, 2 }, ["Control Frq"] = { 4, 2, 2 }, ["Object Oriented"] = { 4, 2, 2 },
    ["Saxon Crunchwell"] = { 4, 2, 1 }, ["Katherissa Stagheart"] = { 3, 3, 2 }, ["Queuq Queuq"] = { 3, 3, 2 },
    ["Donut Glitterblast"] = { 3, 2, 1 }, ["Jacob Dracosbane"] = { 3, 2, 1 }, ["Magnus Moonbeard"] = { 3, 2, 1 },
    ["Moltencore Flameheart"] = { 3, 2, 2 }, ["Ninna Vix"] = { 3, 2, 1 }, ["Vyvanse Placebo"] = { 3, 2, 2 },
    ["Essanance Serilia"] = { 2, 2, 1 }, ["Gandolf Fireball"] = { 2, 2, 2 }, ["Geralt Skyblade"] = { 2, 2, 2 },
    ["Moriaknight Fundin"] = { 2, 2, 2 }, ["Myth Inyoah"] = { 2, 2, 1 }, ["Tulsi Wildroot"] = { 2, 2, 2 },
    ["Artisan Lightbeard"] = { 2, 1, 1 }, ["Asaano Luneia"] = { 2, 1, 1 }, ["Barack Obamatron"] = { 2, 1, 1 },
    ["Beef Tbone"] = { 2, 1, 1 }, ["Camilla Sharpblade"] = { 2, 1, 1 }, ["Casper Strong"] = { 2, 1, 1 },
    ["Cid Elwynn"] = { 2, 1, 1 }, ["Colbaz Darkwisper"] = { 2, 1, 1 }, ["Custos Veritas"] = { 2, 1, 1 },
    ["Eladion Swiftblade"] = { 2, 1, 1 }, ["Hingle Mckringel"] = { 2, 1, 1 }, ["Invictus Dawnwalker"] = { 2, 1, 1 },
    ["Jenna Du"] = { 2, 1, 1 }, ["Jordan Mugford"] = { 2, 1, 1 }, ["Kre Shock"] = { 2, 1, 1 },
    ["Mithrander Mon"] = { 2, 1, 1 }, ["Painn Fullmoon"] = { 2, 1, 1 }, ["Riddock Shackleford"] = { 2, 1, 1 },
    ["Ryvin Dell"] = { 2, 1, 1 }, ["Sapdribble Stickywood"] = { 2, 1, 1 }, ["Syraan Nightwhisper"] = { 2, 1, 1 },
    ["Tiyyon Hood"] = { 2, 1, 1 }, ["Triss Azathanai"] = { 2, 1, 1 }, ["Xtraheat Slayer"] = { 2, 1, 1 },
    ["Alara Skyflurry"] = { 1, 1, 1 }, ["Bassard Shyborn"] = { 1, 1, 1 }, ["Bigdaddy Longbeard"] = { 1, 1, 1 },
    ["Bom Thehealer"] = { 1, 1, 1 }, ["Brannoc Grimvolt"] = { 1, 1, 1 }, ["Brens Ulthak"] = { 1, 1, 1 },
    ["Ceto Stormcaller"] = { 1, 1, 1 }, ["Fallen Toius"] = { 1, 1, 1 }, ["Feralynn Direheart"] = { 1, 1, 1 },
    ["Illuminessa Highpriestes"] = { 1, 1, 1 }, ["Im Boogie"] = { 1, 1, 1 }, ["Kflexx Ashbringer"] = { 1, 1, 1 },
    ["Kharl Ennobel"] = { 1, 1, 1 }, ["Khong Cogi"] = { 1, 1, 1 }, ["Kimbere Pemberton"] = { 1, 1, 1 },
    ["Lightning Stryke"] = { 1, 1, 1 }, ["Marksman Klep"] = { 1, 1, 1 }, ["Melchizedek Ruach"] = { 1, 1, 1 },
    ["Oliver Pockets"] = { 1, 1, 1 }, ["Raien Redmoon"] = { 1, 1, 1 }, ["Raistlin Danuz"] = { 1, 1, 1 },
    ["Reasonable Moose"] = { 1, 1, 1 }, ["Sapphire Highwind"] = { 1, 1, 1 }, ["Serafina Silverwind"] = { 1, 1, 1 },
    ["Smokey Incense"] = { 1, 1, 1 }, ["Sorenna Silverwind"] = { 1, 1, 1 }, ["Tangy Pomelo"] = { 1, 1, 1 },
    ["Tigglethorpe Wigglebumm"] = { 1, 1, 1 }, ["Two Heretics"] = { 1, 1, 1 }, ["Tyroc Bold"] = { 1, 1, 1 },
    ["Wizzly Crusher"] = { 1, 1, 1 }, ["Wookery Danuz"] = { 1, 1, 1 },
}

-- A member's all-time clears and Bounty Points: the tracker's history plus what OutlawOS logged since.
-- `key` (optional) is the member's own player key, for this client's lifetime count.
function EKO:AllTimeBounty(name, key)
    local sinceC, sinceP = 0, 0
    for _, e in ipairs(GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries or {}) do
        local d = e.data
        if e.type == "dungeon.clear" and type(d) == "table" and (e.at or 0) >= self.BOUNTY_SEED_AT and short(e.subjectKey) == name then
            sinceC = sinceC + 1
            if d.onBoard and (d.outlaws or 0) >= 3 then sinceP = sinceP + ((d.outlaws >= 5) and 2 or 1) end
        end
    end
    local tl = key and GuildOS.DungeonLog and GuildOS.DungeonLog.Tally and GuildOS.DungeonLog:Tally(key)
    if tl then sinceC = math.max(sinceC, tl.clears or 0); sinceP = math.max(sinceP, tl.pts or 0) end
    local sd = self.BOUNTY_ALLTIME_SEED[name]
    return sinceC + (sd and sd[2] or 0), sinceP + (sd and sd[1] or 0)
end

function EKO:Lotw()
    local l = shared("lotw")
    local ws = self:LotwWeekStart()
    if type(l) == "table" and self:SameWeek(l.week) then return l end
    if self:SameWeek(self.LOTW_SEED.week) then return self.LOTW_SEED end
    return nil
end

function EKO:LotwFinds(name)
    -- Every week's finders: the shared record's tally, else the tracker's winners so far.
    local l = shared("lotw")
    local tally = (type(l) == "table" and type(l.tally) == "table") and l.tally or {}
    -- The larger of the synced tally and the tracker's winners: a week whose finders were never typed into
    -- the Outlaw Desk still counts from the tracker.
    return math.max(tally[name] or 0, self.LOTW_TALLY_SEED[name] or 0)
end

-- Add a winner to one tier ("easy" / "medium" / "hard") of this week's spots, and sync it.
function EKO:LotwAddFinder(tier, name)
    name = strtrim((((name or ""):gsub("[,|]", ""))))
    if name == "" then return end
    local l = self:Lotw()
    local text = l and l.text or ""
    local label = tier:sub(1, 1):upper() .. tier:sub(2)
    local lines, done = {}, false
    for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw
        local t, rest = raw:match("^%s*(%a+)%s+[Ff]inders?%s*:%s*(.*)$")
        if t and t:lower() == tier and not done then
            rest = rest:match("^%s*(.-)%s*$")
            line = label .. " finders: " .. (rest ~= "" and (rest .. ", ") or "") .. name
            done = true
        end
        lines[#lines + 1] = line
    end
    while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
    if not done then lines[#lines + 1] = label .. " finders: " .. name end
    self._newFoundAt = { [tier .. ":" .. name] = now() }
    self:SaveLotw(table.concat(lines, "\n"))
    GuildOS:Print(string.format("EKO: %s added to the %s Location of the Week winners.", name, label))
end

-- The Outlaw look for Edit Spots & Prizes (the Location of the Week mockup): the navy frame, emblem and close of
-- the other Outlaw boxes, a Theme line, and for Easy, Medium and Hard a riddle with its Prizes and Finders. The
-- boxes are read into the same "Easy: ..." / "Easy prizes: ..." / "Easy finders: ..." lines the plain box used, so
-- Save, the finder tally and the pages that read the post are unchanged. Lines the form has no box for are kept.
local LOTW_TIERS = { "easy", "medium", "hard" }
local LOTW_PRIZE_HINT = { easy = "1g, 80s, 60s", medium = "2g, 1g, 50s", hard = "3g, 2g, 1g" }

local function lotwEditorArt(text, onSave)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD, DIM = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }, { 0.55, 0.55, 0.55 }
    local f = EKO._lotwArt
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function edgeBox(frame, a)
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
    end
    local function btn(par, label, w, h, face, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, size or 21, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        return b
    end
    -- A framed text box with a dim hint while it is empty. `multi` wraps (the riddle); otherwise one line.
    local function field(par, w, h, multi, max, hintText)
        local box = CreateFrame("Frame", nil, par); box:SetSize(w, h); edgeBox(box)
        local ed = CreateFrame("EditBox", nil, box); ed:SetAutoFocus(false); ed:SetMaxLetters(max or 200)
        ed:SetPoint("TOPLEFT", 9, multi and -7 or 0); ed:SetPoint("BOTTOMRIGHT", -9, multi and 7 or 0)
        if multi then ed:SetMultiLine(true) end
        Art.SetSerif(ed, 17, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
        if multi and ed.SetSpacing then ed:SetSpacing(3) end
        ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local ph = T(box, 17, DIM, "serif"); ph:SetPoint("TOPLEFT", 9, multi and -7 or 0)
        if not multi then ph:SetPoint("BOTTOMLEFT", 9, 0) end
        ph:SetText(hintText or "")
        ed:HookScript("OnTextChanged", function(self) ph:SetShown((self:GetText() or "") == "") end)
        box:EnableMouse(true); box:SetScript("OnMouseDown", function() ed:SetFocus() end)
        box.ed = ed
        return box
    end

    if not f then
        f = CreateFrame("Frame", "OutlawOSLotwEditor", UIParent)
        f:SetSize(900, 720); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1); solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local em = f:CreateTexture(nil, "OVERLAY", nil, 5); em:SetTexture(Art.Tex("rp_emblem")); em:SetSize(100, 100); em:SetPoint("TOPLEFT", -10, 14)
        local sub = T(f, 17, CREAM, "caps"); sub:SetPoint("TOPLEFT", 112, -18); sub:SetText(string.upper(L["Location of the Week"]))
        local title = T(f, 36, GOLD, "serifBold"); title:SetPoint("TOPLEFT", 112, -38); title:SetText(L["Edit Spots & Prizes"])
        local hint = T(f, 16, CREAM, "italic"); hint:SetPoint("TOPLEFT", 114, -84); hint:SetWidth(720)
        hint:SetText(L["Write the riddle and rewards for this week's Location of the Week."])
        local x = CreateFrame("Button", nil, f); x:SetSize(38, 38); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)
        local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", 26, -112); rule:SetPoint("TOPRIGHT", -26, -112)

        -- Theme.
        local tl = T(f, 22, GOLD, "serifBold"); tl:SetPoint("TOPLEFT", 32, -134); tl:SetText(L["Theme:"])
        f.theme = field(f, 724, 38, false, 120, "...")
        f.theme:SetPoint("TOPLEFT", 150, -126)

        -- The three tiers: the riddle, then its prizes and finders.
        f.rows, f.current = {}, "easy"
        local function setCurrent(t)
            f.current = t
            for k, r in pairs(f.rows) do
                local c = (k == t) and CREAM or GOLD
                r.label:SetTextColor(c[1], c[2], c[3])
            end
            if f.addSub then f.addSub:SetText("(" .. string.format(L["to %s"], L[t:sub(1, 1):upper() .. t:sub(2)]) .. ")") end
        end
        for i, t in ipairs(LOTW_TIERS) do
            local top = -184 - (i - 1) * 134
            local name = t:sub(1, 1):upper() .. t:sub(2)
            local r = {}
            r.label = T(f, 22, GOLD, "serifBold"); r.label:SetPoint("TOPLEFT", 32, top - 14); r.label:SetText(L[name] .. ":")
            r.riddle = field(f, 388, 112, true, 240, string.format(L["Enter the %s riddle..."], L[t]))
            r.riddle:SetPoint("TOPLEFT", 150, top)
            local pl = T(f, 17, HEAD, "serifBold"); pl:SetPoint("TOPLEFT", 556, top - 12); pl:SetText(L["Prizes:"])
            r.prizes = field(f, 232, 38, false, 80, LOTW_PRIZE_HINT[t])
            r.prizes:SetPoint("TOPLEFT", 642, top - 2)
            local fl = T(f, 17, HEAD, "serifBold"); fl:SetPoint("TOPLEFT", 556, top - 62); fl:SetText(L["Finders:"])
            r.finders = field(f, 232, 38, false, 200, "Name1, Name2")
            r.finders:SetPoint("TOPLEFT", 642, top - 52)
            for _, b in ipairs({ r.riddle, r.prizes, r.finders }) do
                b.ed:HookScript("OnEditFocusGained", function() setCurrent(t) end)
            end
            f.rows[t] = r
        end

        -- What the form does, and Add Winner.
        local nb = CreateFrame("Frame", nil, f); nb:SetPoint("BOTTOMLEFT", 26, 78); nb:SetSize(580, 78); edgeBox(nb, 0.6)
        local ic = nb:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("rp_info")); ic:SetSize(44, 44); ic:SetPoint("LEFT", 12, 0)
        local note = T(nb, 15, CREAM, "serif"); note:SetPoint("LEFT", ic, "RIGHT", 12, 0); note:SetWidth(500); note:SetWordWrap(true); note:SetJustifyV("MIDDLE")
        note:SetText(L["Each line is one entry. Prizes are free text. Add finders to credit them with the find. This post covers the current week (Fri 8 PM - next Fri 8 PM)."])
        f.add = btn(f, L["Add Winner"], 250, 78, "ld_btn_dark", 22)
        f.add:SetPoint("BOTTOMRIGHT", -26, 78)
        f.add.label:ClearAllPoints(); f.add.label:SetPoint("CENTER", 8, 9)
        f.addSub = T(f.add, 15, HEAD, "italic", "CENTER"); f.addSub:SetPoint("CENTER", 8, -13)
        f.add:SetScript("OnClick", function()
            -- Puts the cursor at the end of the Finders box of the tier you are on, ready to type the name.
            local ed = f.rows[f.current].finders.ed
            local cur = strtrim(ed:GetText() or "")
            if cur ~= "" and not cur:find(",%s*$") then ed:SetText(cur .. ", ") end
            ed:SetFocus(); ed:SetCursorPosition(#(ed:GetText() or ""))
        end)
        f.add:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L["Add Winner"], 1, 0.82, 0.3)
            GameTooltip:AddLine(L["Jumps to the Finders box of the tier you are on, so you can type the winner's main character name. Save sends it to everyone."], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        f.add:SetScript("OnLeave", function() GameTooltip:Hide() end)

        f.save = btn(f, L["Save"], 190, 46, "ld_btn_gold"); f.save:SetPoint("BOTTOMRIGHT", -228, 18)
        f.cancel = btn(f, L["Cancel"], 190, 46, "ld_btn_dark"); f.cancel:SetPoint("BOTTOMRIGHT", -26, 18)
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        f.setCurrent = setCurrent
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSLotwEditor") end
        EKO._lotwArt = f
    end

    -- Fill the boxes from the post, and remember its lines the form has no box for.
    local spots = EKO:ParseLotw(text)
    f.theme.ed:SetText(spots.theme or "")
    for _, t in ipairs(LOTW_TIERS) do
        local s, r = spots[t], f.rows[t]
        r.riddle.ed:SetText(s and s.hint or "")
        r.prizes.ed:SetText(s and s.prizes or "")
        r.finders.ed:SetText(s and table.concat(s.finders, ", ") or "")
    end
    local extra = {}
    for raw in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw:gsub("\r", ""):match("^%s*(.-)%s*$")
        local known = line:match("^[Tt]heme%s*:") or line:match("^%a+%s+[Pp]rizes?%s*:") or line:match("^%a+%s+[Ff]inders?%s*:")
        if not known then
            local tier = line:match("^(%a+)%s*:")
            known = tier and ({ easy = 1, medium = 1, hard = 1 })[tier:lower()]
        end
        if line ~= "" and not known then extra[#extra + 1] = line end
    end
    f.extra = extra
    f.setCurrent("easy")

    f.save:SetScript("OnClick", function()
        local function clean(v) return strtrim((((v or ""):gsub("[\r\n|]", " ")))) end
        local out = {}
        local theme = clean(f.theme.ed:GetText())
        if theme ~= "" then out[#out + 1] = "Theme: " .. theme end
        for _, t in ipairs(LOTW_TIERS) do
            local r, label = f.rows[t], t:sub(1, 1):upper() .. t:sub(2)
            out[#out + 1] = label .. ": " .. clean(r.riddle.ed:GetText())
            local prizes, finders = clean(r.prizes.ed:GetText()), clean(r.finders.ed:GetText())
            if prizes ~= "" then out[#out + 1] = label .. " prizes: " .. prizes end
            if finders ~= "" then out[#out + 1] = label .. " finders: " .. finders end
        end
        for _, line in ipairs(f.extra or {}) do out[#out + 1] = line end
        onSave(table.concat(out, "\n"))
        f:Hide()
    end)
    f:Show(); f:Raise()
    return f
end

function EKO:EditLotw()
    local l = self:Lotw()
    local function save(t) EKO:SaveLotw(t) end
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Panel then
        local ok, err = pcall(lotwEditorArt, l and l.text or "", save)
        if ok then return end
        GuildOS:Print("OutlawOS Location of the Week editor (art): " .. tostring(err))
    end
    self:TextPopup("Location of the Week", "Theme: ...  |  Easy: <riddle>  |  Easy prizes: 40s, 30s, 20s  |  Easy finders: Name, Name  (same for Medium and Hard). Saving sends it to everyone with OutlawOS.",
        l and l.text or "Theme: \nEasy: \nEasy prizes: \nEasy finders: \nMedium: \nMedium prizes: \nMedium finders: \nHard: \nHard prizes: \nHard finders: ",
        save)
end

function EKO:SaveLotw(text)
    local old = shared("lotw")
    local ws = self:LotwWeekStart()
    local tally = {}
    for k, v in pairs(type(old) == "table" and old.tally or self.LOTW_TALLY_SEED) do tally[k] = v end
    -- Take back this week's finders before counting the new list, so a re-save doesn't double-count.
    local prev = (type(old) == "table" and old.week == ws) and old or (self.LOTW_SEED.week == ws and self.LOTW_SEED) or nil
    if prev then
        for t, s in pairs(self:ParseLotw(prev.text)) do
            if t ~= "theme" then for _, n in ipairs(s.finders) do tally[n] = math.max(0, (tally[n] or 1) - 1) end end
        end
    end
    for t, s in pairs(self:ParseLotw(text)) do
        if t ~= "theme" then for _, n in ipairs(s.finders) do tally[n] = (tally[n] or 0) + 1 end end
    end
    -- When each finder was recorded ("easy:Name" = time), kept for the week: the riddles window shows it.
    local foundAt = {}
    if type(old) == "table" and old.week == ws and type(old.foundAt) == "table" then
        for k, v in pairs(old.foundAt) do foundAt[k] = v end
    end
    for k, v in pairs(self._newFoundAt or {}) do foundAt[k] = v end
    self._newFoundAt = nil
    self:SetShared("lotw", { week = ws, text = text, tally = tally, foundAt = foundAt }, "NORMAL")
end

----------------------------------------------------------------------
-- Notoriety and Ledger seals (from GuildOS's journal, the roster and the shared records)
----------------------------------------------------------------------
local statsCache, statsAt = nil, 0
function EKO:MemberStats()
    local t = GetTime and GetTime() or 0
    if statsCache and t - statsAt < 60 then return statsCache end
    local out = {}
    local function S(n) out[n] = out[n] or { clears = 0, dungeons = {}, nDungeons = 0, firsts = 0 }; return out[n] end
    for _, r in ipairs(self:Runs(0)) do
        local done = {}
        for _, n0 in ipairs(r.who) do
            local n = self:MainOf(n0)
            if not done[n] then
                done[n] = true
                local s = S(n)
                s.clears = s.clears + 1
                if not s.dungeons[r.name] then s.dungeons[r.name] = true; s.nDungeons = s.nDungeons + 1 end
            end
        end
    end
    -- All-time clears: the tracker's history plus the runs logged since it (the journal keeps only 30 days).
    local since = {}
    for _, r in ipairs(self:Runs(self.BOUNTY_SEED_AT)) do
        local done = {}
        for _, n0 in ipairs(r.who) do
            local n = self:MainOf(n0)
            if not done[n] then done[n] = true; since[n] = (since[n] or 0) + 1 end
        end
    end
    for name, sd in pairs(self.BOUNTY_ALLTIME_SEED) do
        local s = S(name)
        s.clears = math.max(s.clears, (sd[2] or 0) + (since[name] or 0))
        s.nDungeons = math.max(s.nDungeons, sd[3] or 0)
    end
    local f = GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.firsts
    for _, first in pairs(type(f) == "table" and f or {}) do
        for _, key in ipairs(type(first) == "table" and first.who or {}) do
            local n = short(key)
            if n then n = self:MainOf(n); S(n).firsts = S(n).firsts + 1 end
        end
    end
    self:AddRunBonuses(S)
    statsCache, statsAt = out, t
    return out
end

-- The main character a name's credit goes to: an alt's runs, firsts and wins count for its main.
function EKO:MainOf(name)
    local links = GuildOS.db and GuildOS.db.altLinks
    if type(links) ~= "table" or not next(links) or not GuildOS.AltRootOf or type(name) ~= "string" then return name end
    local m = self:Roster()[name]
    if not (m and m.full) then return name end
    -- Links are keyed the way GetPlayerKey spells them (Name-Realm), not by the raw roster name.
    local key = (GuildOS.KeyOfRosterName and GuildOS:KeyOfRosterName(m.full)) or m.full
    local root = GuildOS.AltRootOf(links, key)
    if root == key and key ~= m.full then root = GuildOS.AltRootOf(links, m.full) end
    return short(root) or name
end

-- Runs logged after this moment earn the newer bonuses and limits below (older clears keep their 3 points).
EKO.NOTORIETY_V2_AT = 1796575200
EKO.DAILY_POINT_CAP = 20      -- most run points one Outlaw can earn in a calendar day
EKO.STREAK_STEP, EKO.STREAK_CAP = 2, 12

-- Per run since NOTORIETY_V2_AT: 3 points, +1 when all 5 are Outlaws, +1 for a dungeon on the Bounty Board,
-- +1 for a level 40+ Outlaw who ran with someone under level 20; a repeat of the same dungeon in a week is
-- worth 1 less the 2nd time and 2 less after that; no more than DAILY_POINT_CAP points a day. Plus a weekly
-- streak: +2 for each week in a row with a clear (12 at most). The result is stored on each member's stats
-- as `adj` (relative to the 3 points a clear already counts for) and `streak`.
function EKO:AddRunBonuses(S)
    local roster = self:Roster()
    local runs = self:Runs(self.NOTORIETY_V2_AT)
    table.sort(runs, function(a, b) return a.at < b.at end)
    local repeats, dayPts, weeksOf = {}, {}, {}
    for _, r in ipairs(runs) do
        local wk = self:WeekStart(r.at)
        local day = date("%Y-%m-%d", r.at)
        local hasMentee = false
        for _, n in ipairs(r.who) do
            local m = roster[n]
            if m and (m.level or 60) < 20 then hasMentee = true break end
        end
        local done = {}
        for _, n0 in ipairs(r.who) do
            local n = self:MainOf(n0)
            if not done[n] then
                done[n] = true
                local st = S(n)
                local v = 3
                if (r.outlaws or 0) >= 5 then v = v + 1 end
                if r.onBoard then v = v + 1 end
                local m0 = roster[n0]
                if hasMentee and m0 and (m0.level or 0) >= 40 then v = v + 1; st.mentored = (st.mentored or 0) + 1 end
                repeats[n] = repeats[n] or {}
                local key = wk .. "|" .. tostring(r.name)
                local c = (repeats[n][key] or 0) + 1
                repeats[n][key] = c
                if c == 2 then v = v - 1 elseif c >= 3 then v = v - 2 end
                dayPts[n] = dayPts[n] or {}
                local used = dayPts[n][day] or 0
                local room = math.max(0, self.DAILY_POINT_CAP - used)
                if v > room then v = room end
                dayPts[n][day] = used + v
                st.adj = (st.adj or 0) + v - 3
                weeksOf[n] = weeksOf[n] or {}
                weeksOf[n][wk] = true
            end
        end
    end
    for n, set in pairs(weeksOf) do
        local list = {}
        for w in pairs(set) do list[#list + 1] = w end
        table.sort(list)
        local bonus, len = 0, 1
        for i = 2, #list do
            if math.floor((list[i] - list[i - 1]) / DAY + 0.5) == 7 then
                bonus = math.min(self.STREAK_CAP, bonus + self.STREAK_STEP)
                len = len + 1
            else
                len = 1
            end
        end
        local st = S(n)
        st.streak = bonus
        st.streakWeeks = len
    end
end

-- Raffle wins, one per week (the shared raffle's winners, written down by NotorietyCheck as they are seen).
function EKO:RaffleWins(name)
    local db = self:DB()
    local w = db and db.raffleWins and db.raffleWins[name]
    local n = 0
    if type(w) == "table" then for _ in pairs(w) do n = n + 1 end end
    return n
end

-- Trials this Outlaw sponsored that were approved after the new scoring began (an automatic sponsor does not count).
local recruitMemo, recruitAt
function EKO:RecruitCount(name)
    local t = GetTime and GetTime() or 0
    if not recruitMemo or t - (recruitAt or 0) > 60 then
        recruitMemo, recruitAt = {}, t
        local TT = GuildOS.TrialTracker
        for _, tr in pairs(GuildOS.db and GuildOS.db.trials or {}) do
            if type(tr) == "table" and tr.status == "approved" and type(tr.sponsor) == "string" and tr.sponsor ~= ""
                and (tonumber(tr.resolvedDate) or 0) >= self.NOTORIETY_V2_AT
                and not (TT and TT.IsAutoSponsor and TT.IsAutoSponsor(tr.sponsor)) then
                local sp = self:MainOf(short(tr.sponsor))
                recruitMemo[sp] = (recruitMemo[sp] or 0) + 1
            end
        end
    end
    return recruitMemo[name] or 0
end

function EKO:Notoriety(name, level)
    local s = self:MemberStats()[name] or { clears = 0, nDungeons = 0, firsts = 0 }
    local score = s.clears * 3 + s.nDungeons * 3 + math.floor((level or 0) / 2)
        + self:LotwFinds(name) * 5 + s.firsts * 10 + self:WasHunter(name) * 15
        + (s.adj or 0) + (s.streak or 0)
        + self:RaffleWins(name) * 5 + self:RecruitCount(name) * 5
        + (self.MovieNights and self:MovieNights(name) or 0) * 2
        + (GuildOS.Mentorship and GuildOS.Mentorship:NotorietyPoints(name) or 0)
        + (GuildOS.Newsroom and GuildOS.Newsroom.NotorietyPoints and GuildOS.Newsroom:NotorietyPoints(name) or 0)
    return math.max(0, score), s
end

-- Notoriety levels: the score needed to reach each level (level 1 is 0). The curve is 1.5x the old one, so
-- levels take longer to earn. Titles: Known Outlaw (3), Wanted (6), Notorious (9), Most Wanted (12),
-- Public Enemy (15), Outlaw Legend (18) and Kingpin (20).
EKO.NOTORIETY_STEPS = { 0, 9, 18, 30, 42, 53, 68, 86, 105, 128, 150, 180, 218, 263, 315, 375, 450, 540, 645, 765 }
-- Past Kingpin the ladder keeps going to level 30; each gap is a fifth wider than the one before.
do
    local steps = EKO.NOTORIETY_STEPS
    local gap = steps[#steps] - steps[#steps - 1]
    for _ = 21, 30 do gap = math.ceil(gap * 1.2); steps[#steps + 1] = steps[#steps] + gap end
end

-- level, score the level starts at, score of the next level (nil at the top), progress 0..1 toward the next.
function EKO:NotorietyLevel(score)
    score = tonumber(score) or 0
    local steps, lvl = self.NOTORIETY_STEPS, 1
    for i, need in ipairs(steps) do if score >= need then lvl = i end end
    local cur, nxt = steps[lvl], steps[lvl + 1]
    local frac = nxt and (score - cur) / math.max(1, nxt - cur) or 1
    return lvl, cur, nxt, frac
end

-- A new title every 3 levels from level 3 up to level 30 (Kingpin at 21): the level a title starts at, highest first.
EKO.NOTORIETY_TITLES = {
    { 30, "Kingpin IV" }, { 27, "Kingpin III" }, { 24, "Kingpin II" }, { 21, "Kingpin" }, { 18, "Outlaw Legend" }, { 15, "Public Enemy" }, { 12, "Most Wanted" },
    { 9, "Notorious" }, { 6, "Wanted" }, { 3, "Known Outlaw" }, { 1, "Fresh Face" },
}
-- A second name by class, shown beside the title.
EKO.CLASS_FLAVOR = { WARRIOR = "Iron Fist", PALADIN = "Lawman", HUNTER = "Dead Eye", ROGUE = "Quick Draw",
    PRIEST = "Preacher", SHAMAN = "Medicine Man", MAGE = "Hex Slinger", WARLOCK = "Black Hat", DRUID = "Wild Rider" }
function EKO:Flavor(classFile) return classFile and self.CLASS_FLAVOR[tostring(classFile):upper()] or nil end

-- Guild chat shows a title from this level up (Most Wanted).
EKO.CHAT_TITLE_FROM = 12

-- What a title looks like in guild chat: a colour for each tier (the item-rarity colours, then gold for
-- Outlaw Legend and red for the Kingpins). The second value (a prefix) is always empty: the star glyph
-- is not in the game's fonts and showed as a box, so the title name carries the tier alone.
function EKO:TitleStyle(lvl)
    if lvl >= 21 then return "ff4040", "" end
    if lvl >= 18 then return "ffd700", "" end
    if lvl >= 15 then return "ff8000", "" end
    if lvl >= 12 then return "a335ee", "" end
    if lvl >= 9 then return "0070dd", "" end
    if lvl >= 6 then return "1eff00", "" end
    if lvl >= 3 then return "ffffff", "" end
    return "9d9d9d", ""
end
local function titleOfLevel(lvl)
    for _, t in ipairs(EKO.NOTORIETY_TITLES) do
        if lvl >= t[1] then return t[2] end
    end
    return "Fresh Face"
end

function EKO:TitleOf(lvl) return titleOfLevel(lvl) end

function EKO:WantedLevel(score)
    return titleOfLevel((self:NotorietyLevel(score)))
end

-- "Level 7 Wanted"
function EKO:LevelLabel(score)
    local lvl = self:NotorietyLevel(score)
    return string.format("Level %d %s", lvl, titleOfLevel(lvl))
end

-- Everyone's Notoriety level is kept, so a new level shows up as an event. The first look only records
-- where everyone is (no flood of level-ups). Each client works it out from the same synced records.
function EKO:NotorietyCheck()
    if not GuildOS:InEKO() then return end
    local db = self:DB()
    if not db then return end
    local roster = self:Roster()
    if not next(roster) then return end
    local first = type(db.notLevels) ~= "table"
    db.notLevels = db.notLevels or {}
    db.notEvents = db.notEvents or {}
    -- One-time clean-up: a first draft of the new scoring counted every old approval as a recruit, which
    -- put some levels too high. Forget the events and highest levels it recorded and start again.
    if not db.notFix2 then
        db.notFix2 = true
        for i = #db.notEvents, 1, -1 do
            if (db.notEvents[i].ts or 0) >= self.NOTORIETY_V2_AT then table.remove(db.notEvents, i) end
        end
        for name in pairs(db.notLevels) do db.notLevels[name] = nil end
        first = true
    end
    -- Write down this week's raffle winners (one win per Outlaw per week, credited to the main).
    local raf = shared("raffle")
    if type(raf) == "table" and type(raf.winners) == "table" then
        db.raffleWins = db.raffleWins or {}
        for _, w in ipairs(raf.winners) do
            local n = type(w) == "table" and short(w.name)
            if n then
                local main = self:MainOf(n)
                db.raffleWins[main] = db.raffleWins[main] or {}
                db.raffleWins[main][tostring(raf.winWeek or (tonumber(raf.drawnAt) and raf.drawnAt > 1e9 and self:WeekStart(raf.drawnAt)) or raf.week or "?")] = true
            end
        end
    end
    -- And who is in this week's raffle (one entry week per Outlaw, credited to the main), for the raffle keepsakes.
    do
        local okT, tix = pcall(self.WeekTickets, self)
        if okT and type(tix) == "table" then
            db.raffleEntered = db.raffleEntered or {}
            local wk = tostring(self:WeekStart())
            for nm, t in pairs(tix) do
                if type(t) == "table" and (tonumber(t.n) or 0) > 0 then
                    local main = self:MainOf(short(nm) or nm)
                    if main then
                        db.raffleEntered[main] = db.raffleEntered[main] or {}
                        db.raffleEntered[main][wk] = true
                    end
                end
            end
        end
    end
    pcall(self.SyncRaffleWeeks, self)
    for name, m in pairs(roster) do
        local score = self:Notoriety(name, m.level)
        local lvl = self:NotorietyLevel(score)
        local old = db.notLevels[name]
        if old and lvl > old and not first then
            db.notEvents[#db.notEvents + 1] = { name = name, level = lvl, title = titleOfLevel(lvl), ts = now() }
            -- A new title (every 3 levels, then Kingpin) is announced in your own chat window.
            if titleOfLevel(lvl) ~= titleOfLevel(lvl - 1) and not (db.notQuiet) then
                GuildOS:Print(string.format("%s reached Notoriety level %d: %s!", name, lvl, titleOfLevel(lvl)))
            end
        end
        if not old or lvl > old then db.notLevels[name] = lvl end
    end
    while #db.notEvents > 60 do table.remove(db.notEvents, 1) end
end

-- Level-ups from the last `within` seconds, newest first.
function EKO:LevelUps(within)
    local db = self:DB()
    local out = {}
    local from = now() - (within or 7 * DAY)
    for i = #(db and db.notEvents or {}), 1, -1 do
        local e = db.notEvents[i]
        if e.ts and e.ts >= from then out[#out + 1] = e end
    end
    return out
end

-- Everyone ranked by Notoriety, with what each gained since this week began.
function EKO:NotorietyBoard()
    local db = self:DB()
    local weekStart = self:WeekStart()
    local base = {}
    if db then
        if type(db.notWeek) ~= "table" or db.notWeek.start ~= weekStart then
            local snap = {}
            for name, m in pairs(self:Roster()) do snap[name] = (self:Notoriety(name, m.level)) end
            db.notWeek = { start = weekStart, base = snap }
        end
        base = db.notWeek.base or {}
    end
    -- The month's snapshot, taken the first time anyone looks in a new month.
    local mbase = {}
    if db then
        local d = date("*t", now())
        local mkey = (d.year or 0) * 100 + (d.month or 0)
        if type(db.notMonth) ~= "table" or db.notMonth.key ~= mkey then
            local snap = {}
            for name, m in pairs(self:Roster()) do snap[name] = (self:Notoriety(name, m.level)) end
            db.notMonth = { key = mkey, base = snap }
        end
        mbase = db.notMonth.base or {}
    end
    -- The month's snapshot is only taken when someone first looks, so it can be late. Dungeon clears logged since the 1st
    -- (the journal keeps 30 days) are counted at 3 points each, and the month's gain is never less than that.
    local lateEst = {}
    do
        local t = now()
        if self._lateAt and t - self._lateAt < 60 and self._late then lateEst = self._late
        else
            local d0 = date("*t", t)
            local first = time({ year = d0.year, month = d0.month, day = 1, hour = 0, min = 0, sec = 0 }) or 0
            for _, r in ipairs(self:Runs(first)) do
                local done = {}
                for _, n0 in ipairs(r.who or {}) do
                    local n = self:MainOf(n0)
                    if not done[n] then done[n] = true; lateEst[n] = (lateEst[n] or 0) + 3 end
                end
            end
            self._late, self._lateAt = lateEst, t
        end
    end
    local rows = {}
    for name, m in pairs(self:Roster()) do
        local score = self:Notoriety(name, m.level)
        local lvl = self:NotorietyLevel(score)
        local gain = math.max(0, score - (base[name] or score))
        local mgain = math.max(0, score - (mbase[name] or score), lateEst[name] or 0)
        -- Someone offline for 21 days or more gains nothing on the weekly and monthly boards (the level stays).
        if (m.hoursOff or 0) > 21 * 24 then gain, mgain = 0, 0 end
        rows[#rows + 1] = { name = name, m = m, score = score, level = lvl, title = titleOfLevel(lvl),
            gain = gain, monthGain = mgain }
    end
    return rows
end

-- The biggest Notoriety gainers: mode "week" (default) or "month". { name, n, m }, best first, top `limit`.
function EKO:NotorietyClimbers(mode, limit)
    local list = {}
    for _, r in ipairs(self:NotorietyBoard()) do
        local n = mode == "month" and r.monthGain or r.gain
        if n and n > 0 then list[#list + 1] = { name = r.name, n = n, m = r.m } end
    end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    while #list > (limit or 5) do table.remove(list) end
    return list
end

-- What to do next, in a line: the cheapest way to earn more, from what this member has not done yet.
function EKO:NextGoalHint(name, level)
    local s = self:MemberStats()[name] or { clears = 0, nDungeons = 0, firsts = 0 }
    local tips = {}
    if (s.streakWeeks or 0) < 1 or (s.streak or 0) < self.STREAK_CAP then
        tips[#tips + 1] = "clear a dungeon every week for a streak (+2 a week)"
    end
    tips[#tips + 1] = "a new dungeon is +6 (3 for the run, 3 for a new one)"
    tips[#tips + 1] = "a full party of 5 Outlaws on a Bounty Board dungeon is 5 a clear"
    if self:LotwFinds(name) == 0 then tips[#tips + 1] = "a Location of the Week find is +5" end
    if self:RecruitCount(name) == 0 then tips[#tips + 1] = "sponsor a recruit who makes it: +5" end
    return tips[(math.floor(now() / DAY) % #tips) + 1]
end

do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function()
        C_Timer.After(75, function()
            GuildOS:SafeCall(function() EKO:NotorietyCheck() end)
            if C_Timer.NewTicker then GuildOS.Compat.NewIdleTicker(600, function() GuildOS:SafeCall(function() EKO:NotorietyCheck() end) end, true) end
        end)
    end)
end

function EKO:Seals(name, level)
    local _, s = self:Notoriety(name, level)
    local out = {}
    local joined = self:JoinedAt(name)
    if s.clears >= 1 then out[#out + 1] = "First Blood" end
    if s.clears >= 10 then out[#out + 1] = "Dungeon Delver" end
    if s.nDungeons >= 5 then out[#out + 1] = "Wanderer" end
    if s.firsts >= 1 then out[#out + 1] = "Trailblazer" end
    if self:LotwFinds(name) >= 1 then out[#out + 1] = "Pathfinder" end
    if self:WasHunter(name) >= 1 then out[#out + 1] = "Bounty Hunter" end
    if self.MovieNights and self:MovieNights(name) >= (self.Movie and self.Movie.BUFF_NIGHTS or 3) then out[#out + 1] = "Movie Buff" end
    for _, l in ipairs({ 20, 40, 60 }) do if (level or 0) >= l then out[#out + 1] = "Level " .. l end end
    if joined and now() - joined >= 90 * DAY then out[#out + 1] = "Veteran of the Ledger" end
    return out
end

-- Lines for the roster tooltip (UI/RosterFrame.lua calls this under the alts).
function EKO:TooltipLines(data)
    local lines = {}
    local name = data and data.name and short(data.name)
    if not name then return lines end
    if self:IsHunterNow(name) then lines[#lines + 1] = { GOLDC .. "Bounty Hunter of the Month|r" } end
    local lore = data.rank and self.RANK_LORE[data.rank]
    if lore then lines[#lines + 1] = { GREY .. lore .. "|r", wrap = true } end
    local score = self:Notoriety(name, data.level)
    local flavor = self:Flavor(data.class or data.classFile)
    lines[#lines + 1] = { string.format("Notoriety: %s%d|r  (%s%s)", GOLDC, score, self:LevelLabel(score), flavor and (", " .. flavor) or "") }
    lines[#lines + 1] = { GREY .. "Runs, dungeons, streaks, raffle wins, recruits, firsts, bounties and level add up to it." .. "|r", wrap = true }
    local joined = self:JoinedAt(name)
    if joined then
        local days = math.floor((now() - joined) / DAY)
        lines[#lines + 1] = { string.format("On the Ledger since %s (%d day%s)", date("%b %d", joined), days, days == 1 and "" or "s") }
    end
    local seals = self:Seals(name, data.level)
    if #seals > 0 then lines[#lines + 1] = { "Seals (badges): " .. GOLDC .. table.concat(seals, ", ") .. "|r", wrap = true } end
    return lines
end

----------------------------------------------------------------------
-- Anniversaries
----------------------------------------------------------------------
EKO.ANNIVERSARIES = { 7, 14, 21, 28, 30, 90, 180, 365 }

-- Join dates that are really the day OutlawOS first saw a crowd of existing members (auto trials switched
-- on, the first roster scan): a calendar day with more than SPIKE_MIN joins on record is a spike, and those
-- members' anniversaries are left out, since their real join date is unknown. Real recruiting days stay.
local SPIKE_MIN = 40
local spikeMemo, spikeAt
local function spikeDays(self)
    local t = GetTime and GetTime() or 0
    if spikeMemo and spikeAt and t - spikeAt < 60 then return spikeMemo end
    local count = {}
    for name in pairs(self:Roster()) do
        local j = self:JoinedAt(name)
        if j then local d = date("%Y-%m-%d", j); count[d] = (count[d] or 0) + 1 end
    end
    local out = {}
    for d, n in pairs(count) do if n > SPIKE_MIN then out[d] = true end end
    spikeMemo, spikeAt = out, t
    return out
end
local function realJoin(self, name)
    local j = self:JoinedAt(name)
    if not j then return nil end
    if spikeDays(self)[date("%Y-%m-%d", j)] then return nil end
    return j
end

-- Members who reached a milestone in the last 7 days: { name, days, at }.
function EKO:Anniversaries()
    local out = {}
    local t = now()
    for name in pairs(self:Roster()) do
        local joined = realJoin(self, name)
        if joined then
            for _, d in ipairs(self.ANNIVERSARIES) do
                local at = joined + d * DAY
                if at <= t and t - at < 7 * DAY then out[#out + 1] = { name = name, days = d, at = at } end
            end
        end
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    return out
end

-- Members who reach a milestone in the next `within` days (default 14), soonest first.
function EKO:UpcomingAnniversaries(within)
    local out = {}
    local t = now()
    local span = (within or 14) * DAY
    for name in pairs(self:Roster()) do
        local joined = realJoin(self, name)
        if joined then
            for _, d in ipairs(self.ANNIVERSARIES) do
                local at = joined + d * DAY
                if at > t and at - t <= span then out[#out + 1] = { name = name, days = d, at = at } end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        return a.name < b.name
    end)
    return out
end

local function annText(d)
    if d == 7 then return "1 week" end
    if d == 14 then return "2 weeks" end
    if d == 21 then return "3 weeks" end
    if d == 28 then return "4 weeks" end
    if d == 30 then return "1 month" end
    if d == 90 then return "3 months" end
    if d == 180 then return "6 months" end
    if d == 365 then return "1 year" end
    return d .. " days"
end

----------------------------------------------------------------------
-- Farewell lines and lore wording (UI/Agora.lua asks for these)
----------------------------------------------------------------------
function EKO:FarewellFormat(name)
    local h = 0
    for i = 1, #(name or "") do h = (h * 31 + name:byte(i)) % 100003 end
    return self.FAREWELLS[(h % #self.FAREWELLS) + 1]
end

EKO.ROSTER_LORE = {
    join = "%s signed the Ledger",
    kick = "%s was exiled from the guild",
    promote = "%s earned their colors: %s",
    demote = "%s was knocked down to %s",
}

----------------------------------------------------------------------
-- Signing the Ledger: a welcome for a new Recruit, once per character
----------------------------------------------------------------------
GuildOS.Dialogs["EKO_LEDGER"] = {
    text = "%s",
    button1 = "I sign the Ledger",
    OnAccept = function()
        local db = EKO:DB()
        if db then db.signed = db.signed or {}; db.signed[meName()] = now() end
        GuildOS:Print(GOLDC .. "Welcome to the Outlaws. Free by choice, bound by bond.|r Discord: discord.gg/AdD9kFnQWu")
    end,
    timeout = 0, whileDead = true, hideOnEscape = false,
}

local ledgerEv = CreateFrame("Frame")
ledgerEv:RegisterEvent("PLAYER_LOGIN")
ledgerEv:SetScript("OnEvent", function()
    C_Timer.After(15, function()
        GuildOS:SafeCall(function()
            if not (IsInGuild and IsInGuild()) then return end
            local gname, rank = GetGuildInfo("player")
            if gname ~= "Eastern Kingdoms Outlaws" or rank ~= "Recruit" then return end
            local db = EKO:DB()
            if not db or (db.signed and db.signed[meName()]) then return end
            GuildOS:ShowDialog("EKO_LEDGER", "Welcome to the Eastern Kingdoms Outlaws!\n\nYou've found the Gilded Feather, the hidden tavern where Outlaws who chose freedom over serving crowns gather.\n\nThe Outlaw Code: respect everyone, keep chat PG-13, no drama or politics, no ninja looting. We use 3 strikes.\n\nJoin us on Discord: discord.gg/AdD9kFnQWu\nAfter 7 days and some adventures, you'll earn your Outlaw colors.\n\nFree by choice, bound by bond.")
        end)
    end)
end)

-- Login stinger: a short sound and the motto, once per login (/eko sound toggles it).
local stingEv = CreateFrame("Frame")
stingEv:RegisterEvent("PLAYER_ENTERING_WORLD")
stingEv:SetScript("OnEvent", function(_, _, isLogin)
    if not isLogin then return end
    C_Timer.After(9, function()
        local db = EKO:DB()
        if db and db.noSound then return end
        if not GuildOS:InEKO() then return end
        if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE) or 618) end
    end)
end)

----------------------------------------------------------------------
-- Strikes (officers only)
----------------------------------------------------------------------
EKO.STRIKE_LEVELS = { "Verbal warning", "Written warning", "Removal" }

-- Removing a strike asks first: one misclick should not lose a record.
GuildOS.Dialogs["EKO_CONFIRM_REMOVE_STRIKE"] = {
    text = "%s",
    button1 = "Remove it",
    button2 = "Keep it",
    OnAccept = function(_, data) if data then EKO:RemoveStrike(data.name, data.i) end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

function EKO:Strikes()
    local s = shared("strikes")
    return type(s) == "table" and s or {}
end

function EKO:AddStrike(name, level, reason)
    name = strtrim(name or "")
    if name == "" then GuildOS:Print("Type the member's name first.") return end
    local all = {}
    for k, v in pairs(self:Strikes()) do all[k] = v end
    all[name] = all[name] or {}
    local list = {}
    for _, s in ipairs(all[name]) do list[#list + 1] = s end
    list[#list + 1] = { level = level, reason = reason or "", by = short(meName()), at = now() }
    all[name] = list
    self:SetShared("strikes", all)
end

function EKO:RemoveStrike(name, i)
    local all = {}
    for k, v in pairs(self:Strikes()) do all[k] = v end
    local list = {}
    for j, s in ipairs(all[name] or {}) do if j ~= i then list[#list + 1] = s end end
    all[name] = #list > 0 and list or nil
    self:SetShared("strikes", all)
end

----------------------------------------------------------------------
-- Raffle: entries pasted from the Bounty Board sheet, drawn with the game's own /roll
----------------------------------------------------------------------
function EKO:ParseRaffle(text)
    local out, total = {}, 0
    for raw in (tostring(text or ""):gsub("|", "") .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw:gsub("\r", ""):match("^%s*(.-)%s*$")
        local name, n
        if raw:find("\t") then
            -- A row copied from the sheet's Leaderboard: Outlaw, Bounty Points, Raffle Entries, ...
            local f = {}
            for part in (raw .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = part:match("^%s*(.-)%s*$") end
            name, n = f[1], (#f >= 3 and f[3]) or f[2]
            if not tonumber(n) then name, n = nil, nil end
        end
        if not name then name, n = line:match("^(.-)%s+[xX]%s*(%d+)$") end
        if not name then name, n = line:match("^(.-)%s*[%-:=]%s*(%d+)$") end
        if not name then name, n = line:match("^(.-)%s+(%d+)$") end
        if name and name ~= "" and tonumber(n) and tonumber(n) > 0 then
            name = name:match("^(.-)%s*$")
            out[#out + 1] = { name = name, n = tonumber(n) }
            total = total + tonumber(n)
        end
    end
    return out, total
end

-- The places, what each pays in gold (0.7 is 70s), and how many Outlaws must have entered before a
-- place is drawn: 1st to 3rd from the start, 4th and 5th at 20, 6th and 7th at 30, 8th to 10th at 40.
EKO.RAFFLE_PRIZES = { 7, 5, 3, 2, 2, 1, 1, 0.5, 0.5, 0.5 }
local OLD_RAFFLE_PRIZES = { 5, 3, 1, 0.7, 0.7, 0.5, 0.5, 0.3, 0.3, 0.3 }
EKO.RAFFLE_MIN_ENTRANTS = { 0, 0, 0, 20, 20, 30, 30, 40, 40, 40 }
local PLACE_WORD = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th" }

-- A prize as the game shows it: 5g, or 70s for 0.7.
local function prizeText(p)
    if p >= 1 then return string.format("%dg", p) end
    return string.format("%ds", math.floor(p * 100 + 0.5))
end

function EKO:Raffle()
    local r = shared("raffle")
    if type(r) ~= "table" then r = { winners = {} } end
    -- Entries are counted from this week's clears. A list an officer pasted counts only for the week it was set.
    local text = (self:SameWeek(r.week) and r.text) or self:CountedRaffleText()
    -- A raffle saved with only the older three places (or none) takes the current places.
    local prizes = r.prizes
    -- A list still equal to the old default (never edited by hand) takes the new default.
    local isOld = type(prizes) == "table" and #prizes == #OLD_RAFFLE_PRIZES
    if isOld then for i, v in ipairs(OLD_RAFFLE_PRIZES) do if prizes[i] ~= v then isOld = false break end end end
    if type(prizes) ~= "table" or #prizes < 4 or isOld then
        prizes = {}
        for i, v in ipairs(self.RAFFLE_PRIZES) do prizes[i] = v end
    end
    -- Winners belong to the board week they were drawn in. On Monday last week's draw moves to the history
    -- (it used to stay on the page, and the Draw button carried on at "8th place" in the new week).
    local ww = EKO.RaffleDrawWeek(r)
    local current = ww ~= nil and self:SameWeek(ww)
    local hasW = type(r.winners) == "table" and #r.winners > 0
    local history = {}
    if hasW and not current then history[1] = { week = ww, winners = r.winners, paid = r.paid, drawnAt = r.drawnAt } end
    for _, h in ipairs(type(r.history) == "table" and r.history or {}) do
        if type(h) == "table" and not (history[1] and h.week == history[1].week) then history[#history + 1] = h end
    end
    local winners = (hasW and current) and r.winners or {}
    local out = { text = text, prizes = prizes, winners = winners, drawnAt = current and r.drawnAt or nil, week = r.week,
        paid = (current and type(r.paid) == "table") and r.paid or {}, rolls = (current and type(r.rolls) == "table") and r.rolls or {},
        history = history }
    out.last = (#winners > 0) and { week = ww, winners = winners, paid = out.paid, drawnAt = r.drawnAt } or history[1]
    return out
end

-- The board week a stored draw belongs to: the week saved with it, else the week of its last roll.
function EKO.RaffleDrawWeek(r)
    if type(r) ~= "table" then return nil end
    if tonumber(r.winWeek) then return tonumber(r.winWeek) end
    if tonumber(r.drawnAt) and r.drawnAt > 1e9 then return EKO:WeekStart(r.drawnAt) end
    return nil
end
EKO.RAFFLE_HISTORY_MAX = 8

-- Every change to the raffle goes through here. It keeps what the change does not name (the history, the
-- payments, the roll log), files a past week's draw into the history first, then clears the keys in `clear`
-- and sets `fields`. (Each writer used to send the whole record, and dropped whatever it did not know about.)
function EKO:SaveRaffle(fields, clear)
    local cur = shared("raffle")
    cur = type(cur) == "table" and cur or {}
    local rec = {}
    for k, v in pairs(cur) do rec[k] = v end
    local ww = EKO.RaffleDrawWeek(cur)
    if type(cur.winners) == "table" and #cur.winners > 0 and ww and not self:SameWeek(ww) then
        local hist = { { week = ww, winners = cur.winners, paid = cur.paid, drawnAt = cur.drawnAt } }
        for _, h in ipairs(type(cur.history) == "table" and cur.history or {}) do
            if type(h) == "table" and h.week ~= ww and #hist < self.RAFFLE_HISTORY_MAX then hist[#hist + 1] = h end
        end
        rec.history = hist
        rec.winners, rec.paid, rec.rolls, rec.drawnAt, rec.winWeek = {}, nil, nil, nil, nil
    end
    for _, k in ipairs(clear or {}) do rec[k] = nil end
    for k, v in pairs(fields or {}) do rec[k] = v end
    return self:SetShared("raffle", rec)
end

-- Officers: mark a place's prize as paid (mailed or traded), or not.
function EKO:SetRafflePaid(place, on)
    local r = self:Raffle()
    local paid = {}
    for k, v in pairs(r.paid or {}) do paid[k] = v end
    paid[tostring(place)] = on and (short(meName()) or true) or nil
    self:SaveRaffle({ paid = paid })
end

-- The Sunday draw time: 8:30 PM Eastern (EST, or EDT in summer), as a moment every clock agrees on.
function EKO:NextDrawAt()
    local t = now()
    local function easternOffset(u)
        local d = date("!*t", u)
        -- US daylight time: from the second Sunday of March 2:00 to the first Sunday of November 2:00.
        local function nthSunday(year, month, n)
            local first = time({ year = year, month = month, day = 1, hour = 12 })
            local wd = tonumber(date("%w", first)) or 0
            return 1 + ((7 - wd) % 7) + (n - 1) * 7
        end
        local y, m, dd = d.year, d.month, d.day
        local dst = (m > 3 and m < 11) or (m == 3 and dd >= nthSunday(y, 3, 2)) or (m == 11 and dd < nthSunday(y, 11, 1))
        return dst and -4 or -5
    end
    local off = easternOffset(t)
    local e = date("!*t", t + off * 3600)          -- Eastern wall clock, read as UTC
    local sinceSun = (e.wday or 1) - 1             -- 0 on Sunday
    local base = t + off * 3600 - sinceSun * DAY - (e.hour * 3600 + e.min * 60 + e.sec) + (20 * 3600 + 30 * 60)
    local at = base - off * 3600
    if at <= t then at = at + 7 * DAY end
    return at, (off == -4 and "EDT" or "EST")
end

-- What a member has to look forward to: the next place that is not open yet, and how many more Outlaws open it.
function EKO:RaffleNextUnlock(entrants)
    for i, need in ipairs(self.RAFFLE_MIN_ENTRANTS) do
        if (need or 0) > entrants then return i, need - entrants, need end
    end
    return nil
end

-- Raid of the Month: { month = "2026-12", raid = "Onyxia", cleared = time }. A month with nothing set shows the
-- raid the tracker planned for it.
EKO.RAID_MONTH_SEED = { ["2026-12"] = "Onyxia" }
function EKO:RaidOfMonth()
    local key = date("%Y-%m", now())
    local s = shared("raidmonth")
    if type(s) == "table" and s.month == key and type(s.raid) == "string" and s.raid ~= "" then
        return { raid = s.raid, cleared = tonumber(s.cleared) }
    end
    local seed = self.RAID_MONTH_SEED[key]
    return seed and { raid = seed } or nil
end
function EKO:SetRaidOfMonth(raid, cleared)
    raid = strtrim(raid or "")
    if raid == "" then return self:SetShared("raidmonth", { month = date("%Y-%m", now()) }) end
    return self:SetShared("raidmonth", { month = date("%Y-%m", now()), raid = raid, cleared = cleared and now() or nil })
end

-- The chance each entrant wins any of the places still to draw this week, given the tickets (n) of each:
-- places are drawn one at a time, ticket-weighted, and a winner leaves the pool. Worked out by sampling (fast
-- enough at guild sizes) and kept until the entries or the places change.
local oddsKeep, oddsSig
function EKO:RaffleAnyPrizeOdds(entries, places)
    local parts = { tostring(places) }
    for _, e in ipairs(entries) do parts[#parts + 1] = e.name .. "=" .. e.n end
    local sig = table.concat(parts, ",")
    if oddsKeep and oddsSig == sig then return oddsKeep end
    local out = {}
    for _, e in ipairs(entries) do out[e.name] = 0 end
    if places <= 0 or #entries == 0 then oddsKeep, oddsSig = out, sig return out end
    if places >= #entries then
        for _, e in ipairs(entries) do out[e.name] = 1 end
        oddsKeep, oddsSig = out, sig return out
    end
    local equal = true
    for _, e in ipairs(entries) do if e.n ~= entries[1].n then equal = false break end end
    if equal then
        for _, e in ipairs(entries) do out[e.name] = places / #entries end
        oddsKeep, oddsSig = out, sig return out
    end
    local TRIALS, wins = 600, {}
    for _ = 1, TRIALS do
        local left, total = {}, 0
        for i, e in ipairs(entries) do left[i] = e.n; total = total + e.n end
        for _ = 1, places do
            if total <= 0 then break end
            local roll, acc = math.random() * total, 0
            for i, e in ipairs(entries) do
                acc = acc + left[i]
                if left[i] > 0 and roll < acc then
                    wins[e.name] = (wins[e.name] or 0) + 1; total = total - left[i]; left[i] = 0; break
                end
            end
        end
    end
    for _, e in ipairs(entries) do out[e.name] = (wins[e.name] or 0) / TRIALS end
    oddsKeep, oddsSig = out, sig
    return out
end

----------------------------------------------------------------------
-- Guild goals: officers set a target for members online and for this week's raffle entries; the AFK
-- screen and the login banner show how far the guild is.
----------------------------------------------------------------------
function EKO:Goals()
    local g = shared("goals")
    if type(g) ~= "table" then return {} end
    return { online = tonumber(g.online) or nil, tickets = tonumber(g.tickets) or nil }
end

-- { { label, cur, target }, ... } for the goals that are set.
function EKO:GoalProgress()
    local g, out = self:Goals(), {}
    if g.online and g.online > 0 then
        local _, on = 0, 0
        if GetNumGuildMembers then local _, o = GetNumGuildMembers(); on = o or 0 end
        out[#out + 1] = { label = "Outlaws online", cur = on, target = g.online }
    end
    if g.tickets and g.tickets > 0 then
        local okR, raf = pcall(function() return self:Raffle() end)
        local total = 0
        if okR and raf then local _, t = self:ParseRaffle(raf.text); total = t or 0 end
        out[#out + 1] = { label = "Raffle entries this week", cur = total, target = g.tickets }
    end
    return out
end

function EKO:EditGoals()
    local g = self:Goals()
    self:TextPopup("Guild goals", "One goal per line: a word and a number. online = Outlaws online at once, tickets = raffle entries this week. Leave a line out (or put 0) to turn that goal off. Everyone with OutlawOS sees the bars on the AFK screen and at login.",
        string.format("online %d\ntickets %d", g.online or 0, g.tickets or 0), function(t)
            local out = { online = 0, tickets = 0 }
            for k, v in tostring(t or ""):gmatch("(%a+)%s+(%d+)") do
                local key = k:lower()
                if out[key] ~= nil then out[key] = tonumber(v) or 0 end
            end
            if self:SetShared("goals", out) then GuildOS:Print("Guild goals saved.") end
        end)
end

-- Leadership (Guild Master, GM Alt, Co-GM, Officers, Raid Marshals) does not take part in the draw.
local LEADER_RANKS = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true, ["raid marshal"] = true }
function EKO:IsRaffleLeader(name)
    local OL = GuildOS.OnlineLeaders
    local set = (OL and OL.OFFICER_RANKS) or LEADER_RANKS
    local rank = rankOf(name)
    return rank ~= nil and set[string.lower(rank)] == true
end

-- The raffle rules as they stand right now, from the live prizes and thresholds, for pasting in Discord or the sheet.
function EKO:RaffleRulesText()
    local r = self:Raffle()
    local lines = { "RAFFLE RULES", "" }
    lines[#lines + 1] = "How to enter: every Bounty Board dungeon clear this week with 3 or more Outlaws in the group earns you 1 entry. More clears, more entries."
    lines[#lines + 1] = "The draw: every Sunday after the Bounty Board closes, an officer does one /roll across every entry. Each entry is its own number, so 6 entries is 6 times the chance of 1."
    lines[#lines + 1] = "Nobody wins twice in one week. Officers, Co-GM, GM and Raid Marshals can enter clears but are skipped in the draw."
    lines[#lines + 1] = ""
    lines[#lines + 1] = "PRIZES"
    local last
    for i, g in ipairs(r.prizes) do
        local need = self.RAFFLE_MIN_ENTRANTS[i] or 0
        lines[#lines + 1] = string.format("%s place: %s%s", PLACE_WORD[i] or (i .. "th"), prizeText(g),
            need > 0 and string.format(" (opens at %d+ Outlaws entered)", need) or "")
    end
    return table.concat(lines, "\n")
end

local pendingRoll
-- redraw: the place number to draw again (its old winner and everyone else already placed stay out).
function EKO:DrawRaffle(redraw)
    local r = self:Raffle()
    local winners = r.winners or {}
    local prizes = r.prizes
    local place = redraw or (#winners + 1)
    if redraw and not winners[redraw] then GuildOS:Print("That place has not been drawn yet.") return end
    if place > #prizes then GuildOS:Print("All places are drawn. Reset to start a new raffle.") return end
    local entries = self:ParseRaffle(r.text)
    local need = self.RAFFLE_MIN_ENTRANTS[place] or 0
    if #entries < need then
        GuildOS:Print(string.format("The %s place opens at %d Outlaws entered. So far there are %d.", PLACE_WORD[place], need, #entries))
        return
    end
    local pool, total = {}, 0
    local won = {}
    for _, w in ipairs(winners) do won[w.name] = true end
    local skipped = 0
    for _, e in ipairs(entries) do
        if won[e.name] then
            -- already placed (a redraw keeps the old winner of that place out too)
        elseif self:IsRaffleLeader(e.name) then
            skipped = skipped + 1
        else
            pool[#pool + 1] = e; total = total + e.n
        end
    end
    if skipped > 0 then GuildOS:Print(string.format("%d leadership entr%s skipped.", skipped, skipped == 1 and "y" or "ies")) end
    if total == 0 then GuildOS:Print("No raffle entries left to draw from.") return end
    pendingRoll = { total = total, pool = pool, at = GetTime and GetTime() or 0, redraw = redraw }
    if not (GuildOS.Compat and GuildOS.Compat.RandomRoll and GuildOS.Compat.RandomRoll(1, total)) then
        pendingRoll = nil
        GuildOS:Print("Couldn't roll. Try /roll 1-" .. total .. " yourself.")
    else
        GuildOS:Print(string.format("Rolling 1-%d for the %s place...", total, PLACE_WORD[place]))
    end
end

local rollEv = CreateFrame("Frame")
rollEv:RegisterEvent("CHAT_MSG_SYSTEM")
rollEv:SetScript("OnEvent", function(_, _, msg)
    if not pendingRoll or type(msg) ~= "string" or not RANDOM_ROLL_RESULT then return end
    local a = GuildOS:MatchFormat(msg, RANDOM_ROLL_RESULT)
    if not a then return end
    local who, roll, low, high = a[1], tonumber(a[2]), tonumber(a[3]), tonumber(a[4])
    if short(who) ~= short(meName()) or low ~= 1 or high ~= pendingRoll.total then return end
    local acc, pick = 0, nil
    for _, e in ipairs(pendingRoll.pool) do
        acc = acc + e.n
        if roll <= acc then pick = e; break end
    end
    local drawPool, drawTotal, redraw = pendingRoll.pool, pendingRoll.total, pendingRoll.redraw
    pendingRoll = nil
    if not pick then return end
    local r = EKO:Raffle()
    local winners = {}
    for _, w in ipairs(r.winners or {}) do winners[#winners + 1] = w end
    local place = redraw or (#winners + 1)
    local prize = (r.prizes or EKO.RAFFLE_PRIZES)[place] or 0
    winners[place] = { name = pick.name, roll = roll, prize = prize, redrawn = redraw and true or nil }
    local rolls = {}
    for _, x in ipairs(r.rolls or {}) do rolls[#rolls + 1] = x end
    rolls[#rolls + 1] = { p = place, n = pick.name, roll = roll, of = drawTotal, by = short(meName()), at = now(), re = redraw and true or nil }
    while #rolls > 30 do table.remove(rolls, 1) end
    local paid
    if redraw and r.paid and r.paid[tostring(place)] then
        paid = {}
        for k, v in pairs(r.paid) do if k ~= tostring(place) then paid[k] = v end end
    end
    EKO:SaveRaffle({ winners = winners, drawnAt = now(), winWeek = EKO:WeekStart(), rolls = rolls, paid = paid })
    GuildOS:Print(string.format("%s%s place: %s|r (rolled %d, %d entr%s) wins %s!", GOLDC, PLACE_WORD[place] or (place .. "th"), pick.name, roll, pick.n, pick.n == 1 and "y" or "ies", prizeText(prize)))
    playSound("LEVELUPSOUND", 888)
    -- Everyone online with OutlawOS sees the draw: the tickets, the place, the winner and the prize.
    if GuildOS.RaffleDraw then
        GuildOS:SafeCall(function()
            local names = {}
            local sorted = {}
            for _, e in ipairs(drawPool or {}) do sorted[#sorted + 1] = e end
            table.sort(sorted, function(x, y) return x.n > y.n end)
            for i = 1, math.min(#sorted, 40) do
                names[#names + 1] = (tostring(sorted[i].name):gsub("[,:]", "")) .. ":" .. sorted[i].n
            end
            GuildOS.RaffleDraw:Announce({
                place = place, word = PLACE_WORD[place] or (place .. "th"), name = pick.name,
                prizeText = prizeText(prize), roll = roll, total = drawTotal, tickets = pick.n,
                names = table.concat(names, ","),
            })
        end)
    end
end)

function EKO:RaffleAnnouncement()
    local r = self:Raffle()
    local parts = {}
    for i, w in ipairs(r.winners or {}) do
        parts[#parts + 1] = string.format("%s %s %s", PLACE_WORD[i] or (i .. "th"), w.name, prizeText(w.prize or 0))
    end
    if #parts == 0 then return nil end
    return "Sunday Raffle winners: " .. table.concat(parts, ", ") .. ". New bounties go up Monday!"
end

----------------------------------------------------------------------
-- Safehouses (TomTom waypoints when TomTom is loaded, else a /way line)
----------------------------------------------------------------------
function EKO:Safehouses()
    local s = shared("safehouses")
    local out = {}
    for _, d in ipairs(self.SAFEHOUSE_DEFAULTS) do out[#out + 1] = d end
    for _, d in ipairs(type(s) == "table" and s or {}) do out[#out + 1] = d end
    return out
end

function EKO:AddSafehouse(name)
    name = strtrim(name or "")
    if name == "" then GuildOS:Print("Give the safehouse a name.") return end
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then GuildOS:Print("Can't read your position here (inside a dungeon?).") return end
    local x, y = pos:GetXY()
    local list = {}
    for _, d in ipairs(shared("safehouses") or {}) do list[#list + 1] = d end
    list[#list + 1] = { name = name, map = map, x = math.floor(x * 1000 + 0.5) / 10, y = math.floor(y * 1000 + 0.5) / 10 }
    self:SetShared("safehouses", list)
end

function EKO:RemoveSafehouse(name)
    local list = {}
    for _, d in ipairs(shared("safehouses") or {}) do if d.name ~= name then list[#list + 1] = d end end
    self:SetShared("safehouses", list)
end

function EKO:Waypoint(d)
    if TomTom and TomTom.AddWaypoint then
        local ok = pcall(TomTom.AddWaypoint, TomTom, d.map, d.x / 100, d.y / 100, { title = d.name, persistent = false, minimap = true, world = true })
        if ok then GuildOS:Print("Waypoint set: " .. d.name) return end
    end
    ChatFrame_OpenChat(string.format("/way #%d %.1f %.1f %s", d.map, d.x, d.y, d.name))
end

----------------------------------------------------------------------
-- The Outlaw Gazette: the week, ready for Discord
----------------------------------------------------------------------
-- The Gazette as the stored post for this week if an editor saved one, otherwise the generated post.
function EKO:Gazette()
    local ws = self:WeekStart()
    local saved = self:GazetteStored()
    if saved and self:SameWeek(saved.week) then return saved.text end
    return self:GazetteGenerated()
end

-- Gazette edits (GM and Co-GMs): a saved version replaces this week's generated post for everyone with OutlawOS.
function EKO:GazetteStored()
    local db = self:DB()
    local g = db and db.gazette
    if type(g) == "table" and type(g.text) == "string" and g.text ~= "" then return g end
    return nil
end

function EKO:SaveGazette(text)
    if not self:CanEditAbout() then GuildOS:Print("Only the Guild Master and Co-Guild Masters can edit the Gazette.") return end
    local db = self:DB()
    if not db then return end
    local by = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player")
    local rec = { week = self:WeekStart(), text = (text and text:match("%S")) and text or "", rev = now(), by = by }
    if rec.text ~= "" then db.gazette = { week = rec.week, text = rec.text, rev = rec.rev, by = rec.by } else db.gazette = nil end
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("ekogazette", "set", rec, { priority = "BULK" })
    end
    GuildOS:Print(rec.text ~= "" and "EKO: Gazette saved and sent to everyone with OutlawOS." or "EKO: Gazette edit cleared. The auto post is back.")
    if self.gazetteRefresh then GuildOS:SafeCall(self.gazetteRefresh) end
end

-- Editor: starts from what everyone sees now. Clear the text and save to go back to the auto post.
function EKO:OpenGazetteEditor()
    local text = self:Gazette()
    self:TextPopup("The Outlaw Gazette", "Edit this week's Gazette. Saving sends it to everyone with OutlawOS. Clear the text and save to go back to the auto post.", text, function(t) self:SaveGazette(t) end)
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekogazette = true
    GuildOS.SyncService:On("ekogazette", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.rev) ~= "number" then return end
        if not EKO.ABOUT_EDITORS[rankOf(sender) or ""] then return end
        local db = EKO:DB()
        if not db then return end
        if db.gazette and (db.gazette.rev or 0) >= d.rev then return end
        if type(d.text) == "string" and d.text ~= "" then
            db.gazette = { week = d.week, text = d.text, rev = d.rev, by = d.by or sender }
        else
            db.gazette = nil
        end
        if EKO.gazetteRefresh then GuildOS:SafeCall(EKO.gazetteRefresh) end
    end)
end

-- The Gazette as a styled page: gold headings, no emoji codes or ** markers. Copy for Discord gives the raw text.
local function gazetteLine(raw, gold)
    local s = raw:gsub(":%w+:", ""):gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub("%*%*(.-)%*%*", (gold or GuildOS.GoldEsc()) .. "%1|r")
    s = s:gsub("%*(.-)%*", "%1")
    return s
end
EKO.GazetteLine = gazetteLine   -- the Now tab's preview styles its lines the same way

function EKO:ShowGazettePopup(gz, title)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local gold = { r = 1, g = 0.82, b = 0 }
    local f = self.gazettePopup
    if not f then
        f = CreateFrame("Frame", "GuildOSGazettePopup", UIParent, "BackdropTemplate")
        f:SetSize(560, 540)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a or 1)
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        table.insert(UISpecialFrames, "GuildOSGazettePopup")
        f.title = UI:CreateTitle(f, "The Outlaw Gazette", 16)
        f.title:SetPoint("TOP", 0, -14)
        local sf = CreateFrame("ScrollFrame", "GuildOSGazetteScroll", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 16, -50)
        sf:SetPoint("BOTTOMRIGHT", -34, 52)
        UI:SkinScrollBar(sf, "GuildOSGazetteScroll")
        f.sf = sf
        local copy = UI:CreateButton(f, "Copy for Discord", 150, 24)
        copy:SetPoint("BOTTOMLEFT", 16, 14)
        f.copy = copy
        local close = UI:CreateButton(f, "Close", 90, 24)
        close:SetPoint("BOTTOMRIGHT", -16, 14)
        close:SetScript("OnClick", function() f:Hide() end)
        self.gazettePopup = f
    end

    -- A fresh page each open, so an edited Gazette never shows old lines
    if f.child then f.child:Hide() end
    local child = CreateFrame("Frame", nil, f.sf)
    child:SetWidth(500)
    f.sf:SetScrollChild(child)
    f.child = child

    local y = 4
    local function add(text, size, col, after)
        local fs = UI:CreateText(child, text, size, col.r, col.g, col.b)
        fs:SetPoint("TOPLEFT", 6, -y)
        fs:SetWidth(488)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        y = y + (fs:GetStringHeight() or size) + (after or 6)
    end

    for raw in ((gz or "") .. "\n"):gmatch("([^\n]*)\n") do
        local s = gazetteLine(raw)
        if s == "" then
            y = y + 6
        elseif raw:find(":scroll:") then
            -- the title is already on the popup
        elseif s:find("^Week of") then
            add(s, 12, C.textSoft, 14)
        elseif raw:find("^%s*:ek") then
            add(s, 12, C.text, 8)
        else
            add(s, 12, C.text, 6)
        end
    end
    child:SetHeight(y + 10)
    f.sf:SetVerticalScroll(0)

    if y <= 4 then add("No notes for this release.", 12, C.textSoft, 6) end
    child:SetHeight(y + 10)
    local heading = title or "The Outlaw Gazette"
    f.title:SetText(heading)
    f.copy:SetScript("OnClick", function() GuildOS:ShowExportPopup(heading, gz) end)
    f:Show(); f:Raise()
end

-- This week's joins, leavers and promotions, each person once; promotions of one player's characters fold into one line.
function EKO:WeekMoves()
    local ws = self:WeekStart()
    local ev = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events or {}
    local joins, leaves, seenJ, seenL, seenP, byMain, promos = {}, {}, {}, {}, {}, {}, {}
    for _, e in ipairs(ev) do
        if (e.timestamp or 0) >= ws and e.target then
            if e.action == "join" then
                if not seenJ[e.target] then seenJ[e.target] = true; joins[#joins + 1] = e.target end
            elseif e.action == "leave" or e.action == "kick" then
                if not seenL[e.target] then seenL[e.target] = true; leaves[#leaves + 1] = e.target end
            elseif e.action == "promote" and tostring(e.detail or ""):lower() ~= "alter ego" then
                local k = e.target .. "|" .. tostring(e.detail)
                if not seenP[k] then
                    seenP[k] = true
                    local main = self:MainOf(e.target) or e.target
                    local g = byMain[main .. "|" .. tostring(e.detail)]
                    if g then g.alts = g.alts + 1
                    else
                        g = { name = e.target, rank = e.detail or "?", alts = 0 }
                        byMain[main .. "|" .. tostring(e.detail)] = g
                        promos[#promos + 1] = g
                    end
                end
            end
        end
    end
    return { joins = joins, leaves = leaves, promos = promos }
end

function EKO:GazetteGenerated()
    local ws = self:WeekStart()
    local mv = self:WeekMoves()
    local nj, leaves, promos = #mv.joins, #mv.leaves, {}
    for _, g in ipairs(mv.promos) do
        promos[#promos + 1] = string.format("%s (%s)%s", g.name, g.rank, g.alts > 0 and (" +" .. g.alts .. (g.alts == 1 and " alt" or " alts")) or "")
    end
    local levelers, runners = self:Leaderboards()
    local runs = self:Runs(ws)
    local L = {}
    L[#L + 1] = ":scroll: **The Outlaw Gazette** :scroll:"
    L[#L + 1] = "*Week of " .. date("%B %d", ws) .. "*"
    L[#L + 1] = ""
    L[#L + 1] = string.format(":ekobadge: **%d** new Outlaws signed the Ledger, **%d** rode off into the sunset.", nj, leaves)
    if #promos > 0 then
        L[#L + 1] = string.format(":ekoswords: **Earned their colors (%d):** %s", #promos, table.concat(promos, ", "))
    end
    L[#L + 1] = string.format(":ekoswords: **%d dungeon runs** logged by OutlawOS this week.", #runs)
    local function top(list, unit)
        local p = {}
        for i = 1, math.min(3, #list) do p[#p + 1] = string.format("%s (%s)", list[i].name, string.format(unit, list[i].n)) end
        return table.concat(p, ", ")
    end
    if #levelers > 0 then L[#L + 1] = "**Top levelers:** " .. top(levelers, "+%d") end
    if #runners > 0 then L[#L + 1] = "**Top dungeon runners:** " .. top(runners, "%d runs") end
    local climbers = self:NotorietyClimbers("week", 3)
    if #climbers > 0 then L[#L + 1] = "**Top Notoriety climbers:** " .. top(climbers, "+%d pts") end
    local h = self:Hunter()
    if h and h.month == crownKey() then L[#L + 1] = "**Bounty Hunter of the Month:** " .. h.name end
    -- 1.51.28: Mentorship's month.
    local MS = GuildOS.Mentorship
    if MS then
        local okM, best = pcall(MS.MentorOfTheMonth, MS)
        if okM and best then L[#L + 1] = "**Mentor of the Month:** " .. best.name end
        local okG, g = pcall(MS.Glance, MS)
        if okG and g and g.grads > 0 then L[#L + 1] = "**Mentees graduated this month:** " .. g.grads end
    end
    local lotw = self:Lotw()
    if lotw then
        local f = {}
        for _, t in ipairs({ "easy", "medium", "hard" }) do
            local s = self:ParseLotw(lotw.text)[t]
            if s and #s.finders > 0 then f[#f + 1] = (t:sub(1, 1):upper() .. t:sub(2)) .. ": " .. table.concat(s.finders, ", ") end
        end
        if #f > 0 then L[#L + 1] = "**Location of the Week finders:** " .. table.concat(f, " · ") end
    end
    local r = self:Raffle()
    local gw = (r.winners and #r.winners > 0) and r.winners or (r.last and r.last.winners)
    if gw and #gw > 0 then
        local w = {}
        for i, x in ipairs(gw) do w[#w + 1] = string.format("%d. %s (%s)", i, x.name, prizeText(x.prize or 0)) end
        L[#L + 1] = "**Raffle winners:** " .. table.concat(w, ", ")
    end
    local ann = self:Anniversaries()
    if #ann > 0 then
        local a = {}
        for i = 1, math.min(8, #ann) do a[#a + 1] = ann[i].name .. " (" .. annText(ann[i].days) .. ")" end
        L[#L + 1] = "**Ledger anniversaries:** " .. table.concat(a, ", ")
    end
    L[#L + 1] = ""
    L[#L + 1] = "New bounties go up Monday. See you on the road, Outlaws! :ekoswords:"
    return table.concat(L, "\n")
end

----------------------------------------------------------------------
-- Drawing helpers for the new pages
----------------------------------------------------------------------
local function sectionAt(child, text, y, first)
    local f = CreateFrame("Frame", nil, child)
    f:SetHeight(18)
    f:SetPoint("TOPLEFT", 0, -y)
    f:SetPoint("TOPRIGHT", 0, -y)
    local lbl = GuildOS.UI:CreateSectionTitle(f, text, first)
    lbl:SetPoint("TOPLEFT", 0, 0)
    return f
end

local function btn(parent, label, w, onClick)
    local b = GuildOS.UI:CreateButton(parent, label, w or 100, 20)
    b:SetScript("OnClick", onClick)
    return b
end

local function input(parent, w, placeholder)
    local box = GuildOS.UI:CreateInput(parent, w or 160, 22, { placeholder = placeholder })
    return box
end

----------------------------------------------------------------------
-- The Location of the Week picture follows the week's theme: a tint, and a game icon that fits, matched by a word
-- in the theme. A theme that matches none keeps the plain tower.
EKO.LOTW_LOOKS = {
    { words = { "snow", "winter", "frost", "ice", "cold", "frozen" }, tint = { 0.72, 0.86, 1.0 }, icon = "Interface\\Icons\\Spell_Frost_FrostShock" },
    { words = { "inn", "tavern", "ale", "drink", "brew" }, tint = { 1.0, 0.86, 0.66 }, icon = "Interface\\Icons\\INV_Drink_04" },
    { words = { "fire", "flame", "lava", "volcano", "burn", "ember" }, tint = { 1.0, 0.72, 0.56 }, icon = "Interface\\Icons\\Spell_Fire_Fire" },
    { words = { "water", "sea", "ocean", "lake", "river", "ship", "boat", "dock", "beach", "fish" }, tint = { 0.70, 0.90, 0.96 }, icon = "Interface\\Icons\\INV_Misc_Fish_02" },
    { words = { "forest", "tree", "wood", "grove", "jungle" }, tint = { 0.80, 1.0, 0.76 }, icon = "Interface\\Icons\\Spell_Nature_ProtectionformNature" },
    { words = { "statue", "stone", "monument", "ruin" }, tint = { 0.92, 0.90, 0.84 }, icon = "Interface\\Icons\\Spell_Nature_StoneClawTotem" },
    { words = { "grave", "crypt", "ghost", "dead", "haunt", "undead", "spooky" }, tint = { 0.82, 0.76, 0.96 }, icon = "Interface\\Icons\\Spell_Shadow_RaiseDead" },
}
function EKO.LotwLook(theme)
    local t = tostring(theme or ""):lower()
    if t == "" then return nil end
    for _, look in ipairs(EKO.LOTW_LOOKS) do
        for _, w in ipairs(look.words) do if t:find(w, 1, true) then return look end end
    end
    return nil
end

-- The Location of the Week riddles in full: the card has room for about four lines of each, so a long
-- riddle is cut short there. This window shows all three whole, with who found each and the prizes.
function EKO:ShowRiddles(spots, theme)
    local Art = GuildOS.Art
    spots = spots or {}
    local f = self._riddleFrame
    if not f then
        f = CreateFrame("Frame", "OutlawOSRiddles", UIParent)
        f:SetSize(820, 640); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:SetClampedToScreen(true)
        f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSRiddles") end
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.04, 0.07, 0.98); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
        if Art and Art.Ornate then local fr = Art.Ornate(f, 30); fr:SetAllPoints(); fr:SetFrameLevel(f:GetFrameLevel()) end
        local function T(size, col, kind, justify)
            local fs = f:CreateFontString(nil, "OVERLAY")
            if Art and kind and Art.SetSerif then Art.SetSerif(fs, size, "", kind)
            elseif Art and Art.RefFont then Art.RefFont(fs, size)
            else fs:SetFontObject(GameFontHighlight) end
            fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT"); fs:SetJustifyV("TOP")
            fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
            return fs
        end
        f.title = T(26, { 0.98, 0.86, 0.58 }, "serifBold"); f.title:SetPoint("TOPLEFT", 28, -22)
        f.sub = T(15, { 0.70, 0.67, 0.60 }); f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -8, -8)
        f.rows = {}
        for i = 1, 3 do
            local r = {}
            r.head = T(21, { 0.93, 0.78, 0.50 }, "serifBold")
            r.text = T(17, { 0.96, 0.91, 0.82 }, "serif"); r.text:SetWordWrap(true); r.text:SetWidth(760)
            r.found = T(14, { 0.70, 0.67, 0.60 }); r.found:SetWordWrap(true); r.found:SetWidth(760)
            f.rows[i] = r
        end
        f.foot = T(14, { 0.92, 0.89, 0.82 }); f.foot:SetWordWrap(true); f.foot:SetWidth(760)
        self._riddleFrame = f
    end
    f.title:SetText(theme or spots.theme or "Location of the Week")
    f.sub:SetText("This week's riddles. Found a spot? Post it in #lotw-submissions.")
    local prev, gap = f.sub, -18
    local prizes = {}
    for i, tier in ipairs({ "easy", "medium", "hard" }) do
        local r, spot = f.rows[i], spots[tier]
        local label = tier:sub(1, 1):upper() .. tier:sub(2)
        r.head:ClearAllPoints(); r.head:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, gap)
        r.head:SetText(label .. ((spot and spot.prizes) and ("   |cffb8b3a6" .. spot.prizes .. "|r") or ""))
        r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", r.head, "BOTTOMLEFT", 0, -8)
        local riddle = spot and ((spot.hint and spot.hint ~= "") and ("\"" .. spot.hint .. "\"") or "(no riddle)") or "Not posted yet."
        if spot and spot.bonus and spot.bonus ~= "" then
            if self:LotwBonusOpen(spot) then
                riddle = riddle .. "\n|cfffacc6bBonus hint:|r " .. spot.bonus
            elseif GuildOS:IsOfficer() then
                riddle = riddle .. "\n|cff8f8a80Bonus hint (officers see it now; everyone if still unfound "
                    .. (self.LOTW_BONUS_AFTER / 86400) .. " days in):|r " .. spot.bonus
            end
        end
        r.text:SetText(riddle)
        local finders = spot and spot.finders or {}
        local ft
        if not spot then ft = ""
        elseif #finders == 0 then ft = "Not found yet."
        else
            local named = {}
            for _, nmx in ipairs(finders) do
                local at = self.LotwFoundAt and self:LotwFoundAt(tier, nmx)
                named[#named + 1] = at and (nmx .. " |cff8f8a80(" .. date("%a %I:%M %p", at) .. ")|r") or nmx
            end
            ft = "Found by: " .. table.concat(named, ", ") .. (#finders < 3 and string.format("  (%d left)", 3 - #finders) or "  (all prizes claimed)")
        end
        r.found:ClearAllPoints(); r.found:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -6); r.found:SetText(ft)
        prev, gap = r.found, -22
        if spot and spot.prizes then prizes[#prizes + 1] = label .. ": " .. spot.prizes end
    end
    f.foot:ClearAllPoints(); f.foot:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -24)
    f.foot:SetText(#prizes > 0 and ("Prizes for the first three finders of each: " .. table.concat(prizes, "  |  ")) or "Prizes for the first three finders of each spot.")
    -- Grow to fit long riddles (and shrink back for short ones).
    local h = 22 + 26 + 6 + 15
    h = h + 18 + 21 + 8 + 22 + 6 + 14
    for i = 1, 3 do
        local r = f.rows[i]
        h = h + 22 + (r.head:GetStringHeight() or 21) + 8 + (r.text:GetStringHeight() or 20) + 6 + (r.found:GetStringHeight() or 14)
    end
    h = h + 24 + (f.foot:GetStringHeight() or 14) + 36
    f:SetHeight(math.max(420, math.min(h, (UIParent:GetHeight() or 900) - 40)))
    f:Show(); f:Raise()
end

-- Gilded Feather > Wanted: posters, the Hunter, Most Wanted, Location of the Week
----------------------------------------------------------------------
-- Clears typed in on the Wanted page: { week, clears = { [dungeon] = { { names = {...}, full = bool }, ... } } }.
-- No limit per dungeon: an officer types in as many as the week had.
local function formClears()
    local s = shared("bountyclearsform")
    if type(s) ~= "table" or not EKO:SameWeek(s.week) then return {} end
    return s.clears or {}
end

function EKO:BuildWantedSub(panel)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = makeList(panel, "GuildOSEKOWantedScroll", 0)
    local refresh
    local formState, live = nil, {}
    local history = {}   -- snapshots of the typed-in clears, for Undo

    -- The guild roster, kept ten seconds: the name boxes read it on every keystroke.
    local rosterCache, rosterAt = nil, 0
    local function roster()
        if not rosterCache or GetTime() - rosterAt > 10 then rosterCache, rosterAt = EKO:Roster(), GetTime() end
        return rosterCache
    end
    local function trim(t) return ((t or ""):match("^%s*(.-)%s*$")) end
    -- Credit goes to mains: a typed alt is turned into the main it is linked to.
    local function mainOf(nm)
        local m = roster()[nm]
        if not m then return nm end
        local ok, group = pcall(function() return GuildOS:GetLinkedChars(GuildOS:KeyOfRosterName(m.full)) end)
        if ok and type(group) == "table" and group[1] then return (group[1]:match("^([^-]+)") or group[1]) end
        return nm
    end
    local function isLeaderName(nm)
        if EKO:IsLeader(nm) then return true end
        if GuildOS.AssignedRole and GuildOS:AssignedRole(nm) then return true end
        local m = roster()[nm]
        return m ~= nil and GuildOS:IsOfficerByName(m.full) and true or false
    end
    -- A name that matches the roster whatever its case: the roster's own spelling, or nil.
    local function rosterName(t)
        t = trim(t):lower()
        if t == "" then return nil end
        for nm in pairs(roster()) do if nm:lower() == t then return nm end end
        return nil
    end
    local function styleBox(box)
        local t = trim(box:GetText())
        local nm = rosterName(t)
        if t == "" then box:SetTextColor(C.text.r, C.text.g, C.text.b)
        elseif not nm then box:SetTextColor(1, 0.45, 0.35)            -- not in the guild
        elseif isLeaderName(mainOf(nm)) then box:SetTextColor(0.95, 0.8, 0.3)   -- leadership: no credit
        else box:SetTextColor(C.text.r, C.text.g, C.text.b) end
    end
    local function autoFull(entry)
        local n = 0
        for k = 1, 5 do if trim(entry.boxes[k]:GetText()) ~= "" then n = n + 1 end end
        entry.cb:SetChecked(n == 5)
    end
    -- The suggestion list under the box being typed in: Outlaws whose name matches, alts shown with their main.
    local sug = EKO.nameSuggest
    if not sug then
        sug = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        sug:SetFrameStrata("TOOLTIP")
        sug:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        sug:SetBackdropColor(0.07, 0.05, 0.04, 0.98)
        sug:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
        sug.items = {}
        sug:Hide()
        EKO.nameSuggest = sug
    end
    local function hideSuggest() sug:Hide() end
    local function showSuggest(box, afterPick)
        local q = trim(box:GetText()):lower()
        if q == "" then hideSuggest() return end
        local hits = {}
        for nm in pairs(roster()) do
            local l = nm:lower()
            local at = l:find(q, 1, true)
            if at then hits[#hits + 1] = { nm = nm, rank = (at == 1) and 0 or 1 } end
        end
        table.sort(hits, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.nm < b.nm end)
        local n = math.min(#hits, 6)
        if n == 0 then hideSuggest() return end
        local w = math.max(box:GetWidth() or 120, 190)
        sug:SetWidth(w); sug:SetHeight(n * 20 + 4)
        sug:ClearAllPoints(); sug:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
        for i = 1, n do
            local it = sug.items[i]
            if not it then
                it = CreateFrame("Button", nil, sug)
                it:SetHeight(20)
                it.fs = GuildOS.UI:CreateText(it, "", 11, C.text.r, C.text.g, C.text.b)
                it.fs:SetPoint("LEFT", 6, 0)
                local hl = it:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.12)
                sug.items[i] = it
            end
            local nm = hits[i].nm
            local main = mainOf(nm)
            it:ClearAllPoints(); it:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20); it:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 20)
            it.fs:SetText(main ~= nm and (nm .. "  |cff999999-> " .. main .. "|r") or nm)
            it:SetScript("OnClick", function()
                box:SetText(main)
                styleBox(box)
                if afterPick then afterPick() end
                hideSuggest()
            end)
            it:Show()
        end
        for i = n + 1, #sug.items do sug.items[i]:Hide() end
        sug:Show()
    end
    -- Hooks one name box: colours, the auto Full party tick, suggestions, and the main swap when it loses focus.
    local function attachBox(box, entry)
        styleBox(box)
        box:HookScript("OnTextChanged", function(self, userInput)
            styleBox(self); autoFull(entry)
            if userInput then showSuggest(self, function() autoFull(entry) end) end
        end)
        box:HookScript("OnEditFocusLost", function(self)
            local nm = rosterName(self:GetText())
            if nm then self:SetText(mainOf(nm)) end
            styleBox(self); autoFull(entry)
            C_Timer.After(0.2, function() if not (MouseIsOver and MouseIsOver(sug)) then hideSuggest() end end)
        end)
    end
    local function pushHistory()
        if not formState then return end
        local snap = {}
        for dungeon, rows in pairs(formState.rows) do
            snap[dungeon] = {}
            for _, r in ipairs(rows) do
                local names = {}
                for k = 1, 5 do names[k] = r.names[k] or "" end
                snap[dungeon][#snap[dungeon] + 1] = { names = names, full = r.full }
            end
        end
        history[#history + 1] = snap
        while #history > 20 do table.remove(history, 1) end
    end
    -- Copies what is typed into the open boxes back into the state, before a rebuild or a save.
    local function captureForm()
        if not formState then return end
        for dungeon, rows in pairs(formState.rows) do
            for i, r in ipairs(rows) do
                local l = live[dungeon] and live[dungeon][i]
                if l then
                    for k = 1, 5 do r.names[k] = l.boxes[k]:GetText() or "" end
                    r.full = l.cb:GetChecked() and true or false
                end
            end
        end
    end
    local function formSync(week)
        if formState and formState.week == week then return end
        formState = { week = week, rows = {} }
        for dungeon, list in pairs(formClears()) do
            formState.rows[dungeon] = {}
            for _, c in ipairs(list) do
                local names = {}
                for k = 1, 5 do names[k] = c.names[k] or "" end
                table.insert(formState.rows[dungeon], { names = names, full = c.full and true or false })
            end
        end
    end
    ------------------------------------------------------------------
    -- The Outlaw style: the typed-in clears live in a popup (+ Add Clear), the page shows the mockup layout.
    ------------------------------------------------------------------
    local editor, drawEditor
    local function saveClears()
        captureForm()
        if not formState then GuildOS:Print("Nothing typed in yet.") return end
        local clears = {}
        for dungeon, rows in pairs(formState.rows) do
            for _, r in ipairs(rows) do
                local names, seen = {}, {}
                for _, n in ipairs(r.names) do
                    local t = (n or ""):match("^%s*(.-)%s*$")
                    if t ~= "" and not seen[t] then seen[t] = true; names[#names + 1] = t end
                end
                if #names > 0 then
                    clears[dungeon] = clears[dungeon] or {}
                    table.insert(clears[dungeon], { names = names, full = r.full and true or false })
                end
            end
        end
        local total, dungeons = 0, 0
        for _, l in pairs(clears) do dungeons = dungeons + 1; total = total + #l end
        if EKO:SetShared("bountyclearsform", { week = EKO:WeekStart(), clears = clears }, "NORMAL") then
            GuildOS:Print(string.format("Verified clears saved: %d across %d dungeon%s. Sent to the guild, every member's Bounty Board updates.",
                total, dungeons, dungeons == 1 and "" or "s"))
            local rr = shared("raffle")
            if type(rr) == "table" and type(rr.text) == "string" and rr.text ~= "" and EKO:SameWeek(rr.week) then
                GuildOS:Print("The raffle is showing a list pasted this week, so it does not count these clears. Clear that list on the Raffle tab and it counts from the clears again.")
            end
        end
    end
    local function undoClears()
        local snap = table.remove(history)
        if not snap then GuildOS:Print("Nothing to undo.") return end
        if formState then formState.rows = snap end
        if editor and editor:IsShown() then drawEditor() end
    end
    drawEditor = function()
        if not editor then return end
        captureForm()
        local pc = editor.child
        clear(pc)
        local bt = EKO:Bounties()
        local list = bt and EKO:ParseBounties(bt.text) or {}
        local width = math.max(600, (pc:GetWidth() or 0) > 1 and pc:GetWidth() or 900)
        local y = 4
        if #list == 0 then
            txt(pc, "No bounties posted this week yet. Officers post them in Journal > Set bounties.", 0, y, width, 12, C.textSoft)
            pc:SetHeight(40) return
        end
        formSync(EKO:WeekStart())
        live = {}
        local nameW = math.max(50, math.floor((width - 200) / 5) - 6)
        for _, bnt in ipairs(list) do
            local rows = formState.rows[bnt.name] or {}
            formState.rows[bnt.name] = rows
            txt(pc, GOLDC .. bnt.name .. "|r" .. (bnt.tier and ("  ·  " .. bnt.tier .. " tier") or ""), 0, y, width, 13)
            y = y + 20
            live[bnt.name] = {}
            for i, r in ipairs(rows) do
                local rowF = CreateFrame("Frame", nil, pc)
                rowF:SetSize(width, 26)
                rowF:SetPoint("TOPLEFT", 0, -y)
                local entry = { boxes = {} }
                live[bnt.name][i] = entry
                for k = 1, 5 do
                    local box = input(rowF, nameW, "Name")
                    box:SetPoint("LEFT", (k - 1) * (nameW + 6), 0)
                    box:SetText(r.names[k] or "")
                    entry.boxes[k] = box
                end
                local cb = CreateFrame("CheckButton", nil, rowF, "UICheckButtonTemplate")
                cb:SetSize(22, 22)
                cb:SetPoint("LEFT", 5 * (nameW + 6), 0)
                cb:SetChecked(r.full)
                entry.cb = cb
                for k = 1, 5 do attachBox(entry.boxes[k], entry) end
                local cbl = UI:CreateText(rowF, "Full party", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                cbl:SetPoint("LEFT", cb, "RIGHT", 2, 0)
                local rm = btn(rowF, "Remove", 66, function()
                    captureForm(); pushHistory()
                    table.remove(formState.rows[bnt.name], i)
                    drawEditor()
                end)
                rm:SetPoint("LEFT", cbl, "RIGHT", 6, 0)
                y = y + 28
            end
            local add = btn(pc, "+ Add clear", 100, function()
                captureForm(); pushHistory()
                table.insert(formState.rows[bnt.name], { names = { "", "", "", "", "" }, full = false })
                drawEditor()
            end)
            add:SetPoint("TOPLEFT", 0, -y)
            y = y + 34
        end
        local sv = btn(pc, "Save verified clears", 160, function() saveClears(); refresh() end)
        sv:SetPoint("TOPLEFT", 0, -y)
        if UI.SetButtonVariant then UI:SetButtonVariant(sv, "primary") end
        local undo = btn(pc, "Undo last edit", 120, undoClears)
        undo:SetPoint("LEFT", sv, "RIGHT", 8, 0)
        txt(pc, "Type a name to pick from the guild. Alts turn into their main. Gold names are leadership (no credit), red names are not in the guild. Full party ticks itself at 5 names.", 0, y + 30, width, 10, C.textSoft)
        pc:SetHeight(y + 60)
    end
    local function openEditor()
        if not editor then
            local Art = GuildOS.Art
            editor = CreateFrame("Frame", "GuildOSEKOClearsEditor", UIParent, "BackdropTemplate")
            editor:SetSize(1000, 600)
            editor:SetPoint("CENTER")
            editor:SetFrameStrata("DIALOG")
            editor:SetMovable(true); editor:EnableMouse(true); editor:RegisterForDrag("LeftButton")
            editor:SetScript("OnDragStart", editor.StartMoving); editor:SetScript("OnDragStop", editor.StopMovingOrSizing)
            editor:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
            editor:SetBackdropColor(0.02, 0.05, 0.09, 0.98)
            if Art and Art.Border then Art.Border(editor) end
            local t = editor:CreateFontString(nil, "OVERLAY")
            if Art and Art.SetSerif then Art.SetSerif(t, 20, "", "caps") end
            t:SetTextColor(0.95, 0.91, 0.82); t:SetText("VERIFIED CLEARS"); t:SetPoint("TOPLEFT", 20, -14)
            local x = CreateFrame("Button", nil, editor, "UIPanelCloseButton"); x:SetPoint("TOPRIGHT", -4, -4)
            local holder = CreateFrame("Frame", nil, editor)
            holder:SetPoint("TOPLEFT", 18, -48); holder:SetPoint("BOTTOMRIGHT", -18, 14)
            local _, pc = makeList(holder, "GuildOSEKOClearsEditorScroll", 0)
            editor.child = pc
            editor:SetScript("OnHide", function() captureForm(); hideSuggest() end)
            if UISpecialFrames then tinsert(UISpecialFrames, "GuildOSEKOClearsEditor") end
        end
        editor:Show(); editor:Raise()
        C_Timer.After(0, drawEditor)
    end

    local function refreshArt()
        local Art = GuildOS.Art
        captureForm()
        clear(child)
        local isOfficer = GuildOS:IsOfficer()
        local W = math.max(900, ((child:GetWidth() or 0) > 1 and child:GetWidth() or 1200) - 6)
        local sc = W / 1600
        local function S(n) return math.floor(n * sc + 0.5) end
        local avail = (panel:GetHeight() or 0) - 8
        local vs = (avail > 300) and math.min(sc, avail / 778) or sc
        local function V(n) return math.floor(n * vs + 0.5) end
        local WHITE = "Interface\\Buttons\\WHITE8X8"
        local INK, RED = { 0.16, 0.10, 0.05 }, { 0.55, 0.10, 0.06 }
        local IVORY, SOFT, GOLD, CREAM = { 0.92, 0.89, 0.82 }, { 0.70, 0.67, 0.60 }, { 0.93, 0.78, 0.50 }, { 0.96, 0.91, 0.82 }
        local function T(parent, t0, size, kind, col, justify)
            local f = parent:CreateFontString(nil, "OVERLAY")
            if kind == "plex" then Art.RefFont(f, size) else Art.SetSerif(f, size, "", kind) end
            f:SetTextColor(col[1], col[2], col[3]); f:SetJustifyH(justify or "LEFT"); f:SetText(t0 or "")
            return f
        end
        local function tip(b, title, body)
            b:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
                if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
        local function navyCard(x, y, w, h, title, icon)
            local f = CreateFrame("Frame", nil, child)
            f:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y); f:SetSize(w, h)
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(WHITE); bg:SetAllPoints(); bg:SetVertexColor(0.02, 0.05, 0.09, 0.94)
            Art.Border(f)
            local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex(icon)); ic:SetSize(S(36), S(36)); ic:SetPoint("TOPLEFT", S(14), -S(10))
            local t = T(f, title, S(20), "caps", CREAM); t:SetPoint("LEFT", ic, "RIGHT", S(10), 0)
            local r = f:CreateTexture(nil, "ARTWORK"); r:SetTexture(WHITE); r:SetVertexColor(0.85, 0.66, 0.36, 0.45); r:SetHeight(1)
            r:SetPoint("TOPLEFT", S(14), -S(52)); r:SetPoint("TOPRIGHT", -S(14), -S(52))
            return f
        end

        ---------------- Bounty Hunter of the Month ----------------
        local BH = V(118)
        local ban = CreateFrame("Frame", nil, child); ban:SetPoint("TOPLEFT", 0, 0); ban:SetSize(W, BH)
        local pg = ban:CreateTexture(nil, "BACKGROUND"); pg:SetTexture(Art.Tex("about_page")); pg:SetAllPoints()
        local tr = ban:CreateTexture(nil, "ARTWORK"); tr:SetTexture(Art.Tex("wt_trophy")); tr:SetSize(BH - V(14), BH - V(14)); tr:SetPoint("LEFT", S(28), 0)
        local h = EKO:Hunter()
        h = (h and h.month == crownKey()) and h or nil
        local hl = T(ban, "Bounty Hunter of the Month", S(30), "serifBold", INK); hl:SetPoint("TOPLEFT", S(190), -V(24))
        local hm = T(ban, h and monthLabel(h.month) or "The crown is up for grabs", S(22), "serif", INK); hm:SetPoint("TOPLEFT", hl, "BOTTOMLEFT", S(110), -V(4))
        local dv = ban:CreateTexture(nil, "ARTWORK"); dv:SetTexture(WHITE); dv:SetVertexColor(0.40, 0.28, 0.14, 0.8); dv:SetWidth(2)
        dv:SetPoint("TOPLEFT", S(660), -V(20)); dv:SetPoint("BOTTOMLEFT", S(660), V(20))
        local hn = T(ban, h and h.name or "Most Bounty Points wins", S(42), "caps", { 0.55, 0.32, 0.12 }, "CENTER")
        hn:SetPoint("TOP", ban, "TOPLEFT", S(1010), -V(20)); hn:SetWidth(S(600)); hn:SetWordWrap(false)
        local hs = T(ban, h and "+15 Notoriety" or "a skull-and-coin by your name in chat, and 15 Notoriety", S(22), "serif", INK, "CENTER")
        hs:SetPoint("TOP", hn, "BOTTOM", 0, -V(4))
        local q = ban:CreateTexture(nil, "ARTWORK"); q:SetTexture(Art.Tex("wt_quill")); q:SetSize(BH - V(10), BH - V(10)); q:SetPoint("RIGHT", -S(14), 0)

        ---------------- This week: the week, the reset, the draw, what a clear is worth, this month's leader ----------------
        local wkH = V(30)
        local wk = CreateFrame("Frame", nil, child); wk:SetPoint("TOPLEFT", 0, -(BH + V(8))); wk:SetSize(W, wkH)
        local wkBg = wk:CreateTexture(nil, "BACKGROUND"); wkBg:SetTexture(WHITE); wkBg:SetAllPoints(); wkBg:SetVertexColor(0.02, 0.05, 0.09, 0.94)
        Art.Border(wk)
        local third = math.floor((W - S(48)) / 3)
        local wkL = T(wk, string.format("|cfffacc6bWeek %d|r   \194\183   Resets Monday, in %s   \194\183   Raffle draw Sunday (%s)",
            EKO:BoardWeekNumber(), EKO.Until(EKO:NextBoardReset()), EKO:DrawDayText()), S(15), "plex", IVORY)
        wkL:SetPoint("LEFT", S(16), 0); wkL:SetWidth(third); wkL:SetWordWrap(false)
        local wkM = T(wk, "Each clear: 1 Bounty Point + 1 Raffle Entry   \194\183   Full party of 5: |cffff8a6adouble points|r", S(15), "plex", IVORY, "CENTER")
        wkM:SetPoint("CENTER", 0, 0); wkM:SetWidth(third + S(60)); wkM:SetWordWrap(false)
        local okLead, monthList = pcall(EKO.MonthBountyPoints, EKO)
        local lead = okLead and monthList and monthList[1]
        local wkR = T(wk, lead and string.format("%s leader so far: |cfffacc6b%s|r (%d pts)", date("%B"), lead.name, lead.pts)
            or (date("%B") .. ": no Bounty Points yet"), S(15), "plex", IVORY, "RIGHT")
        wkR:SetPoint("RIGHT", -S(16), 0); wkR:SetWidth(third - S(60)); wkR:SetWordWrap(false)
        do
            local hit = CreateFrame("Frame", nil, wk); hit:SetPoint("TOPRIGHT"); hit:SetPoint("BOTTOMRIGHT"); hit:SetWidth(third - S(40)); hit:EnableMouse(true)
            local lines = {}
            for k = 1, math.min(5, okLead and monthList and #monthList or 0) do
                lines[#lines + 1] = string.format("%d. %s  %d pts", k, monthList[k].name, monthList[k].pts)
            end
            tip(hit, date("%B") .. " so far: Bounty Hunter of the Month",
                (#lines > 0 and (table.concat(lines, "\n") .. "\n\n") or "") .. "Bounty Points this month: the clears OutlawOS logged in earlier weeks plus this week's counted clears. Leadership can't win. Officers crown the winner when the month ends.")
        end

        ---------------- the wanted posters ----------------
        local bt = EKO:Bounties()
        local list = bt and EKO:ParseBounties(bt.text) or {}
        local y2, h2 = BH + V(48), V(262)
        -- Four tiers, two posters each. Max (50+) reuses the High band art, turned purple.
        local TIERS = { { "Low", "LOW TIER", "wt_band_low" }, { "Mid", "MID TIER", "wt_band_mid" }, { "High", "HIGH TIER", "wt_band_high" },
                        { "Max", "MAX TIER", "wt_band_high", { 0.62, 0.38, 0.95 } } }
        local NT = #TIERS
        local colW = math.floor((W - S(12) * (NT - 1)) / NT)
        local function Z(n) return S(n * 0.78) end   -- the posters are narrower with four columns
        local function purple(t, c)
            if not c then return end
            pcall(t.SetDesaturated, t, true)
            t:SetVertexColor(c[1], c[2], c[3])
        end
        if #list == 0 then
            local e = T(child, "No bounties posted this week yet. Officers post them in Journal > Set bounties.", S(18), "plex", SOFT)
            e:SetPoint("TOPLEFT", S(20), -(y2 + V(20)))
        end
        local placed = {}
        local okMine, myClears = pcall(EKO.MyBoardClears, EKO, short(meName()))
        if not okMine or type(myClears) ~= "table" then myClears = {} end
        for ti, td in ipairs(TIERS) do
            local x0 = (ti - 1) * (colW + S(12))
            local band = child:CreateTexture(nil, "ARTWORK"); band:SetTexture(Art.Tex(td[3])); purple(band, td[4]); band:SetSize(colW, V(28))
            band:SetPoint("TOPLEFT", x0, -y2)
            local bl = T(child, td[2], Z(23), "caps", { 1, 0.96, 0.86 }, "CENTER"); bl:SetPoint("CENTER", band, "CENTER", 0, 0)
            bl:SetShadowOffset(1, -1); bl:SetShadowColor(0, 0, 0, 0.9)
            local mine = {}
            for _, bnt in ipairs(list) do if bnt.tier == td[1] then mine[#mine + 1] = bnt; placed[bnt] = true end end
            if ti == NT then for _, bnt in ipairs(list) do if not placed[bnt] then mine[#mine + 1] = bnt end end end
            local n = math.max(1, #mine)
            local pw = math.floor((colW - S(8) * (n - 1)) / n)
            for k, bnt in ipairs(mine) do
                local card = CreateFrame("Button", nil, child); card:SetSize(pw, h2 - V(32))
                card:SetPoint("TOPLEFT", x0 + (k - 1) * (pw + S(8)), -(y2 + V(30)))
                local pt = card:CreateTexture(nil, "BACKGROUND"); pt:SetTexture(Art.Tex("wt_poster")); pt:SetAllPoints()
                local ed = card:CreateTexture(nil, "BORDER"); ed:SetTexture(Art.Tex("gazette_burn")); ed:SetAllPoints(); ed:SetAlpha(0.8)
                local phl = card:CreateTexture(nil, "HIGHLIGHT"); phl:SetTexture(WHITE); phl:SetAllPoints(); phl:SetVertexColor(1, 0.95, 0.8, 0.08)
                local nm = T(card, bnt.name, Z(25), "serifBold", INK, "CENTER"); nm:SetPoint("TOP", 0, -V(14)); nm:SetWidth(pw - S(16)); nm:SetWordWrap(true)
                local lvl = EKO:BountyLevels(bnt.name)
                local lv = T(card, lvl and ("(Lv " .. lvl .. ")") or "", Z(18), "serif", INK, "CENTER"); lv:SetPoint("TOP", nm, "BOTTOM", 0, -V(2))
                local orn = card:CreateTexture(nil, "ARTWORK"); orn:SetTexture(WHITE); orn:SetVertexColor(0.35, 0.22, 0.10, 0.8); orn:SetSize(pw * 0.6, 1)
                orn:SetPoint("TOP", lv, "BOTTOM", 0, -V(6))
                -- What counts as the clear, and who could come along right now. The reward is said once, in the week strip.
                local boss = EKO:BountyBoss(bnt.name)
                local anyWing = nameKey(bnt.name) == nameKey("Maraudon Any Wing")
                local b1 = T(card, anyWing and "Clear requirement:" or "Final boss:", Z(16), "serif", INK, "CENTER"); b1:SetPoint("TOP", orn, "BOTTOM", 0, -V(6))
                local b2 = T(card, boss or "the last boss", Z(18), "serifBold", INK, "CENTER"); b2:SetPoint("TOP", b1, "BOTTOM", 0, -V(1))
                b2:SetWidth(pw - S(20)); b2:SetWordWrap(true)
                local inR = EKO:OnlineInRange(bnt.name)
                -- Short enough to sit in the poster's clear middle (the long line ran into its worn edges).
                local ir = T(card, inR and (inR == 1 and "1 online in range" or (inR .. " online in range")) or "", Z(16), "serifBold",
                    (inR or 0) > 0 and { 0.13, 0.30, 0.08 } or INK, "CENTER")
                ir:SetPoint("TOP", b2, "BOTTOM", 0, -V(7)); ir:SetWidth(pw - S(40)); ir:SetWordWrap(true)
                ir:SetShadowOffset(0, 0)
                local claims = EKO:BountyClaims(bnt.name)
                local logged, verified = 0, 0
                for _, c in ipairs(claims) do if c.src == "log" then logged = logged + 1 else verified = verified + 1 end end
                local pl = card:CreateTexture(nil, "ARTWORK"); pl:SetTexture(Art.Tex("wt_plaque")); pl:SetSize(pw - S(26), V(32))
                pl:SetPoint("BOTTOM", 0, V(10))
                local st = T(card, #claims > 0 and string.format("Claimed %dx", #claims) or "Still at large", Z(19), "serif",
                    #claims > 0 and { 0.62, 0.92, 0.55 } or CREAM, "CENTER")
                st:SetPoint("CENTER", pl, "CENTER", 0, 0)
                if #claims > 0 then
                    local vl = T(card, string.format("%d verified \194\183 %d logged", verified, logged), Z(15), "serif", INK, "CENTER")
                    vl:SetPoint("BOTTOM", pl, "TOP", 0, V(3))
                end
                -- Your own clear this week: a tick in the corner.
                local pk, iCleared = nameKey(EKO.FixBountyName(bnt.name):gsub("%s*%b()%s*$", "")), false
                for ck in pairs(myClears) do
                    if ck == pk or (pk ~= "" and (ck:find(pk, 1, true) or pk:find(ck, 1, true))) then iCleared = true break end
                end
                if iCleared then
                    local tick = card:CreateTexture(nil, "OVERLAY"); tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
                    tick:SetSize(Z(36), Z(36)); tick:SetPoint("TOPRIGHT", -S(8), -V(8))
                end
                -- Click: find a group for it (the group finder when it knows the dungeon, else a line in /g).
                local act = EKO:BountyActId(bnt.name)
                card:SetScript("OnClick", function()
                    if act and GuildOS.OpenGroupComposer then
                        GuildOS.OpenGroupComposer(act, "seek")
                    else
                        ChatFrame_OpenChat(string.format("/g Riding out for %s (%sbounty)! Need a crew of Outlaws, whisper me for an invite.", bnt.name, bnt.tier and (bnt.tier .. " ") or ""))
                    end
                end)
                local tl = {}
                if lvl then tl[#tl + 1] = "Levels " .. lvl .. (boss and ("  \194\183  Final boss: " .. boss) or "") end
                if inR then tl[#tl + 1] = inR .. " Outlaws online in range" end
                if #claims > 0 then
                    local shown, anyLeader = {}, false
                    for _, nmx in ipairs(claims[#claims].who) do
                        local lead = isLeaderName(mainOf(nmx)); anyLeader = anyLeader or lead
                        shown[#shown + 1] = lead and (nmx .. "*") or nmx
                    end
                    tl[#tl + 1] = string.format("Claimed %dx: %d verified by officers, %d logged by OutlawOS", #claims, verified, logged)
                    tl[#tl + 1] = "Last clear: " .. table.concat(shown, ", ") .. (anyLeader and "  (* leadership, no credit)" or "")
                end
                if iCleared then tl[#tl + 1] = "|cff66dd66You cleared it this week.|r" end
                tl[#tl + 1] = "|cff9a9a9aClick to find a group.|r"
                tip(card, bnt.name .. (bnt.tier and ("  \194\183  " .. bnt.tier .. " tier") or ""), table.concat(tl, "\n"))
            end
        end

        ---------------- Most Wanted, Location of the Week, Officer Tools ----------------
        local y3 = y2 + h2 + V(12)
        local h3 = V(338)
        local mwW = S(458)
        -- Most Wanted: all-time Notoriety or this week's Bounty Points, everyone or members only (leadership can't
        -- win prizes), and your own place when you are not in the top rows.
        local edb = EKO:DB() or {}
        edb.wantedView = type(edb.wantedView) == "table" and edb.wantedView or {}
        local view = edb.wantedView
        local weekMode, membersOnly = view.week == true, view.members == true
        local mw = navyCard(0, y3, mwW, h3, weekMode and "MOST WANTED \226\128\147 THIS WEEK" or "MOST WANTED \226\128\147 NOTORIETY", "wt_ic_most")
        local meS = short(meName())
        local ranked = {}
        if weekMode then
            -- This week's counted Bounty Points (WeekTickets already leaves leadership out).
            for name, t in pairs(EKO:WeekTickets()) do
                if (t.pts or 0) > 0 then ranked[#ranked + 1] = { name = name, score = t.pts or 0 } end
            end
        else
            for name, m in pairs(EKO:Roster()) do
                local lead = EKO:IsLeadershipName(name)
                if not (membersOnly and lead) then
                    ranked[#ranked + 1] = { name = name, m = m, score = EKO:Notoriety(name, m.level), lead = lead }
                end
            end
        end
        table.sort(ranked, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.name < b.name end)
        local MAXR = 6
        local rowsL = {}
        for i = 1, math.min(MAXR, #ranked) do rowsL[#rowsL + 1] = { i = i, e = ranked[i] } end
        local mineAt
        for i, e in ipairs(ranked) do if e.name == meS then mineAt = i break end end
        if mineAt and mineAt > MAXR then rowsL[MAXR] = { i = mineAt, e = ranked[mineAt] } end
        local ry = V(64)
        local rh = math.max(20, V(34))
        if #ranked == 0 then
            local e0 = T(mw, weekMode and "No Bounty Points yet this week.\nClear a dungeon on the board to get on here." or "Nobody has Notoriety yet.",
                S(17), "plex", SOFT, "CENTER")
            e0:SetPoint("TOP", 0, -V(100)); e0:SetWidth(mwW - S(40))
        end
        for _, r in ipairs(rowsL) do
            local e, isMe = r.e, r.e.name == meS
            local rb = mw:CreateTexture(nil, "ARTWORK"); rb:SetTexture(WHITE)
            if isMe then rb:SetVertexColor(0.45, 0.33, 0.12, 0.95) else rb:SetVertexColor(0.06, 0.09, 0.14, 0.95) end
            rb:SetSize(S(34), rh - V(8)); rb:SetPoint("TOPLEFT", S(22), -ry)
            local rn = T(mw, tostring(r.i), S(r.i >= 100 and 14 or 18), "serif", GOLD, "CENTER"); rn:SetPoint("CENTER", rb, "CENTER", 0, 0)
            local label = e.name .. (isMe and "  |cfffacc6b(you)|r" or "") .. ((not weekMode and not membersOnly and e.lead) and "  |cff8f8a80(leader)|r" or "")
            local nmx = T(mw, label, S(19), "serif", isMe and GOLD or IVORY); nmx:SetPoint("LEFT", rb, "RIGHT", S(12), 0); nmx:SetWidth(S(300)); nmx:SetWordWrap(false)
            local sc2 = T(mw, tostring(e.score) .. (weekMode and " pts" or ""), S(19), "serif", GOLD, "RIGHT")
            sc2:SetPoint("RIGHT", mw, "TOPRIGHT", -S(26), -(ry + (rh - V(8)) / 2))
            local ln = mw:CreateTexture(nil, "ARTWORK"); ln:SetTexture(WHITE); ln:SetVertexColor(0.45, 0.38, 0.26, 0.3); ln:SetHeight(1)
            ln:SetPoint("TOPLEFT", S(22), -(ry + rh - V(4))); ln:SetPoint("TOPRIGHT", -S(22), -(ry + rh - V(4)))
            ry = ry + rh
        end
        -- The row of buttons: the two views, members only, and How it works.
        local fbw = math.floor((mwW - S(44) - S(18)) / 4)
        local fbh = math.max(22, V(30))
        local function fbtn(i, label, active, fn, title, body, off)
            local b0 = CreateFrame("Button", nil, mw); b0:SetSize(fbw, fbh); b0:SetPoint("BOTTOMLEFT", S(22) + (i - 1) * (fbw + S(6)), V(12))
            local bg0 = b0:CreateTexture(nil, "BACKGROUND"); bg0:SetTexture(Art.Tex(active and "wt_btn_gold" or "wt_btn_dark")); bg0:SetAllPoints()
            local hl0 = b0:CreateTexture(nil, "HIGHLIGHT"); hl0:SetTexture(WHITE); hl0:SetAllPoints(); hl0:SetVertexColor(1, 1, 1, 0.07)
            local lb0 = T(b0, label, S(14), "serif", active and { 1, 0.95, 0.80 } or CREAM, "CENTER"); lb0:SetPoint("CENTER", 0, 0)
            lb0:SetShadowOffset(1, -1); lb0:SetShadowColor(0, 0, 0, 1)
            if off then b0:SetAlpha(0.45) end
            b0:SetScript("OnClick", fn)
            tip(b0, title, body)
            return b0
        end
        fbtn(1, "All time", not weekMode, function() view.week = false; refresh() end,
            "All time", "Notoriety: every point earned since joining. " .. (membersOnly and "Members only." or "Leadership is marked (leader) and can't win prizes."))
        fbtn(2, "This week", weekMode, function() view.week = true; refresh() end,
            "This week", "This week's Bounty Points from counted clears. Leadership is left out, as for prizes.")
        fbtn(3, "Members", membersOnly and not weekMode, function() view.members = not membersOnly; refresh() end,
            "Members only", weekMode and "This week's list already leaves leadership out." or
            (membersOnly and "Showing members only. Click to show leadership too." or "Click to hide leadership (they can't win prizes)."), weekMode)
        fbtn(4, "How it works", false, function()
            local MS = GuildOS.MySpecs
            -- The guide lives on My Toon's page; until that page has been built once, open it first.
            if not (MS and MS.ArtPopup) and GuildOS.UI and GuildOS.UI.OpenWindow then GuildOS.UI:OpenWindow("mychar") end
            if MS and MS.ArtPopup then MS.ArtPopup("notoriety") end
        end, "Notoriety", "Runs: 3 per dungeon, +2 per different dungeon, +1 per 2 levels, +5 Location of the Week, +10 guild first, +15 Bounty Hunter of the Month.\n\nClick for the full guide, the levels and the top ten.")

        local lotw = EKO:Lotw()
        local lspots = lotw and EKO:ParseLotw(lotw.text) or {}
        local ltX = mwW + S(12)
        local ltW = isOfficer and (S(1124) - ltX - S(12)) or (W - ltX)
        local lt = navyCard(ltX, y3, ltW, h3, "LOCATION OF THE WEEK", "wt_ic_pin")
        local tw = lt:CreateTexture(nil, "ARTWORK"); tw:SetTexture(Art.Tex("wt_tower")); tw:SetSize(S(148), h3 - V(120))
        tw:SetPoint("TOPLEFT", S(16), -V(64))
        local fr = CreateFrame("Frame", nil, lt); fr:SetAllPoints(tw); Art.Border(fr)
        do
            local look = EKO.LotwLook(lspots.theme)
            if look then
                tw:SetVertexColor(look.tint[1], look.tint[2], look.tint[3])
                local badge = fr:CreateTexture(nil, "OVERLAY"); badge:SetTexture(look.icon); badge:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                badge:SetSize(S(40), S(40)); badge:SetPoint("BOTTOMRIGHT", -S(8), S(8))
                local bedge = fr:CreateTexture(nil, "ARTWORK"); bedge:SetTexture(WHITE); bedge:SetVertexColor(0.85, 0.66, 0.36, 0.9)
                bedge:SetPoint("TOPLEFT", badge, "TOPLEFT", -2, 2); bedge:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", 2, -2)
            end
        end
        local colX = S(180)
        local colsW = ltW - colX - S(16)
        local th = T(lt, lspots.theme or (lotw and "This week's spots" or "Spots not posted yet"), S(26), "serif", CREAM, "CENTER")
        th:SetPoint("TOP", lt, "TOPLEFT", colX + colsW / 2, -V(64)); th:SetWidth(colsW)
        if not lotw then
            local e = T(lt, "New spots every Friday!", S(17), "plex", SOFT, "CENTER"); e:SetPoint("TOP", th, "BOTTOM", 0, -V(14))
        end
        if lotw then
            -- The riddles are cut short on the card; this reads them whole.
            local rb = CreateFrame("Button", nil, lt); rb:SetSize(S(168), math.max(22, V(30))); rb:SetPoint("TOPRIGHT", -S(18), -V(14))
            local rbg = rb:CreateTexture(nil, "BACKGROUND"); rbg:SetTexture(Art.Tex("wt_btn_dark")); rbg:SetAllPoints()
            local rhl = rb:CreateTexture(nil, "HIGHLIGHT"); rhl:SetTexture(WHITE); rhl:SetAllPoints(); rhl:SetVertexColor(1, 1, 1, 0.07)
            local rlb = T(rb, "Read full riddles", S(15), "serif", CREAM, "CENTER"); rlb:SetPoint("CENTER", 0, 0)
            rb:SetScript("OnClick", function() EKO:ShowRiddles(lspots) end)
            tip(rb, "Location of the Week", "All three riddles in full, who has found each, and the prizes.")
        end
        local cw3 = math.floor(colsW / 3)
        local prizeBits = {}
        for i, tier in ipairs({ "easy", "medium", "hard" }) do
            local spot = lspots[tier]
            local cx = colX + (i - 1) * cw3
            local tl = T(lt, tier:sub(1, 1):upper() .. tier:sub(2), S(20), "serif", GOLD, "CENTER")
            tl:SetPoint("TOP", lt, "TOPLEFT", cx + cw3 / 2, -V(108))
            if i > 1 then
                local sep = lt:CreateTexture(nil, "ARTWORK"); sep:SetTexture(WHITE); sep:SetVertexColor(0.45, 0.38, 0.26, 0.4); sep:SetWidth(1)
                sep:SetPoint("TOPLEFT", cx, -V(104)); sep:SetPoint("BOTTOMLEFT", cx, V(54))
            end
            if spot then
                local hint = (spot.hint and spot.hint ~= "") and ("\"" .. spot.hint .. "\"") or "(no hint)"
                local hf = T(lt, hint, S(16), "serif", IVORY, "CENTER"); hf:SetPoint("TOP", tl, "BOTTOM", 0, -V(10))
                hf:SetWidth(cw3 - S(16)); hf:SetWordWrap(true); if hf.SetMaxLines then hf:SetMaxLines(3) end
                -- Hover shows the whole riddle; a click opens all three in full (EKO:ShowRiddles).
                local hb = CreateFrame("Button", nil, lt); hb:SetPoint("TOP", tl, "BOTTOM", 0, -V(8))
                hb:SetSize(cw3 - S(10), V(66))
                local hhl = hb:CreateTexture(nil, "HIGHLIGHT"); hhl:SetTexture(WHITE); hhl:SetAllPoints(); hhl:SetVertexColor(1, 0.95, 0.8, 0.06)
                hb:SetScript("OnClick", function() EKO:ShowRiddles(lspots) end)
                tip(hb, tier:sub(1, 1):upper() .. tier:sub(2) .. " riddle", hint
                    .. (EKO:LotwBonusOpen(spot) and ("\n\n|cfffacc6bBonus hint:|r " .. spot.bonus) or "")
                    .. "\n\n|cff9a9a9aClick to read all three riddles.|r")
                local fb = T(lt, "Found by:", S(16), "serif", SOFT, "CENTER"); fb:SetPoint("TOP", lt, "TOPLEFT", cx + cw3 / 2, -V(212))
                local lines = {}
                for _, nmx in ipairs(spot.finders or {}) do lines[#lines + 1] = nmx end
                local found = #lines
                local bonusOpen = EKO:LotwBonusOpen(spot)
                if found == 0 then lines[1] = bonusOpen and "|cfffacc6bBonus hint out! (hover)|r" or "not found yet"
                elseif found < 3 then lines[#lines + 1] = string.format("(%d left)", 3 - found) end
                -- A string of its own per finder: a long name is cut short on its line, never wrapped onto
                -- the next name or the prizes rule (one no-wrap string would put every name on one line).
                local prev = fb
                for _, line in ipairs(lines) do
                    local wf = T(lt, line, S(15), "serif", found > 0 and IVORY or SOFT, "CENTER")
                    wf:SetPoint("TOP", prev, "BOTTOM", 0, prev == fb and -V(2) or 0)
                    wf:SetWidth(cw3 - S(10)); wf:SetWordWrap(false)
                    prev = wf
                end
                if spot.prizes then prizeBits[#prizeBits + 1] = tier:sub(1, 1):upper() .. tier:sub(2) .. ": " .. spot.prizes end
            end
        end
        local lfr = lt:CreateTexture(nil, "ARTWORK"); lfr:SetTexture(WHITE); lfr:SetVertexColor(0.85, 0.66, 0.36, 0.45); lfr:SetHeight(1)
        lfr:SetPoint("BOTTOMLEFT", S(16), V(44)); lfr:SetPoint("BOTTOMRIGHT", -S(16), V(44))
        local cup = lt:CreateTexture(nil, "ARTWORK"); cup:SetTexture(Art.Tex("wt_ic_cup")); cup:SetSize(S(22), S(22)); cup:SetPoint("BOTTOMLEFT", S(22), V(14))
        local pf = T(lt, (#prizeBits > 0 and table.concat(prizeBits, "  |  ") or "Prizes for the first 3 finders") .. "   \226\128\162  Post in #lotw-submissions",
            S(14), "plex", IVORY)
        pf:SetPoint("LEFT", cup, "RIGHT", S(8), 0); pf:SetWidth(ltW - S(70)); pf:SetWordWrap(false)
        -- The channel hint goes when the prizes alone fill the line, so they are never cut short.
        if pf.GetUnboundedStringWidth and pf:GetUnboundedStringWidth() > ltW - S(70) then
            pf:SetText(#prizeBits > 0 and table.concat(prizeBits, "  |  ") or "Prizes for the first 3 finders")
        end

        if isOfficer then
            local otX = S(1124)
            local ot = navyCard(otX, y3, W - otX, h3, "OFFICER TOOLS", "wt_ic_tools")
            local bw = math.floor((W - otX - S(44)) / 2)
            local bh = math.max(24, V(36))
            local function obtn(x, y, w, label, icon, texName, fn, title, body)
                local b = CreateFrame("Button", nil, ot); b:SetSize(w, bh); b:SetPoint("TOPLEFT", x, -y)
                local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex(texName)); bg:SetAllPoints()
                local hl2 = b:CreateTexture(nil, "HIGHLIGHT"); hl2:SetTexture(WHITE); hl2:SetAllPoints(); hl2:SetVertexColor(1, 1, 1, 0.07)
                local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex(icon)); ic:SetSize(bh - V(10), bh - V(10)); ic:SetPoint("LEFT", S(12), 0)
                local lb = T(b, label, S(17), "serif", texName == "wt_btn_gold" and { 1, 0.95, 0.80 } or CREAM, "CENTER"); lb:SetPoint("CENTER", S(14), 0)
                lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 1)
                b.label = lb
                b:SetScript("OnClick", fn)
                if title then tip(b, title, body) end
                return b
            end
            local x1, x2 = S(16), S(16) + bw + S(12)
            local yy = V(64)
            obtn(x1, yy, bw, "Push to Everyone", "wt_ic_push", "wt_btn_gold", function() EKO:PushBoard() end,
                "Push to everyone", "Sends the board to everyone online with OutlawOS now.")
            obtn(x2, yy, bw, "Verified Clears", "wt_ic_clears", "wt_btn_gold", function()
                local cs = shared("bountyclears")
                local cur = (type(cs) == "table" and EKO:SameWeek(cs.week)) and (cs.text or "") or ""
                EKO:TextPopup("Verified clears",
                    "Paste this week's rows from the Bounty Board sheet's Clears tab, columns A to J, all at once. Only the newest week in the paste counts. Each Clear # with three or more Outlaws marks its dungeon's poster. Clear the box to remove them.",
                    cur, function(t) EKO:SetShared("bountyclears", { text = t, week = (t ~= "" and EKO:WeekStart()) or nil }) end)
            end, "Verified clears", "Paste this week's rows from the EKO Bounty Board Tracker's Clears tab (columns A to J).")
            yy = yy + bh + V(10)
            local note = T(ot, "Verified Clears (A\226\128\147J from EKO Bounty Board Tracker)", S(16), "serif", GOLD); note:SetPoint("TOPLEFT", S(18), -yy)
            yy = yy + V(28)
            obtn(x1, yy, bw, "+ Add Clear", "wt_ic_clears", "wt_btn_dark", openEditor, "Add clear", "Opens the typed-in clears: five names a clear, under each dungeon on the board.")
            local armed = false
            local rmb
            rmb = obtn(x2, yy, bw, "Remove", "wt_ic_trash", "wt_btn_dark", function()
                if not armed then
                    armed = true; rmb.label:SetText("Click again")
                    C_Timer.After(3, function() armed = false; if rmb.label then rmb.label:SetText("Remove") end end)
                    return
                end
                armed = false
                EKO:SetShared("bountyclears", { text = "", week = nil })
                GuildOS:Print("This week's pasted clears are removed. Typed-in clears are kept.")
            end, "Remove pasted clears", "Removes this week's clears pasted from the sheet (typed-in clears stay). Click twice to confirm.")
            yy = yy + bh + V(10)
            obtn(x1, yy, bw, "Save Verified Clears", "wt_ic_save", "wt_btn_dark", function() saveClears(); refresh() end,
                "Save verified clears", "Sends the typed-in clears to the guild; every member's board updates.")
            obtn(x2, yy, bw, "Undo Last Edit", "wt_ic_undo", "wt_btn_dark", undoClears, "Undo last edit", "Steps back one change in the typed-in clears.")
            yy = yy + bh + V(10)
            obtn(x1, yy, bw, "Edit Spots & Prizes", "wt_ic_edit", "wt_btn_dark", function() EKO:EditLotw() end,
                "Location of the Week", "Post or change this week's theme, the Easy, Medium and Hard riddles, and the prizes.")
            obtn(x2, yy, bw, "Add Bonus Hint", "wt_ic_post", "wt_btn_dark", function()
                EKO:TextPopup("Bonus hint", "The tier, then the hint, e.g.  hard Look for the frozen waterfall.  Everyone sees it if the spot is still unfound "
                    .. (EKO.LOTW_BONUS_AFTER / 86400) .. " days into the week. Just the tier (e.g.  hard) removes it.", "",
                    function(t)
                        local tier, hint = (t or ""):match("^%s*(%a+)%s*(.-)%s*$")
                        tier = tier and tier:lower()
                        if not (tier == "easy" or tier == "medium" or tier == "hard") then
                            GuildOS:Print("Type the tier (easy, medium or hard), then the hint.") return
                        end
                        EKO:LotwSetBonus(tier, (hint or ""):match("^[^\n]*"))
                    end)
            end, "Add bonus hint", "A second hint for a spot nobody has found. It stays hidden until the spot has gone unfound for "
                .. (EKO.LOTW_BONUS_AFTER / 86400) .. " days.")
            yy = yy + bh + V(10)
            local wbw = math.floor(bw * 0.9)
            obtn(math.floor((W - otX - wbw) / 2), yy, wbw, "Add Winner", "wt_ic_winner", "wt_btn_dark", function()
                EKO:TextPopup("Add a Location of the Week winner", "The tier, then the winner's main character name, e.g.  easy Ryzen Moros. It goes to everyone with OutlawOS.", "",
                    function(t)
                        local tier, name = (t or ""):match("^%s*(%a+)%s+(.-)%s*$")
                        tier = tier and tier:lower()
                        if not (tier == "easy" or tier == "medium" or tier == "hard") or not name or name == "" then
                            GuildOS:Print("Type the tier (easy, medium or hard), then the name.") return
                        end
                        EKO:LotwAddFinder(tier, name:match("^[^\n]*"))
                    end)
            end, "Add winner", "Records a Location of the Week finder.")
        end
        child:SetHeight(y3 + h3 + V(6))
    end

    refresh = function()
        if not EKO:DB() then return end
        if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return refreshArt() end
        captureForm()
        clear(child)
        local width = math.max(400, (child:GetWidth() or 0) > 1 and child:GetWidth() or 760)
        local y = 0
        local classes = classMap()

        -- Bounty Hunter of the Month
        local h = EKO:Hunter()
        y = y + 2
        EKO:HunterBanner(child, y, width, (h and h.month == crownKey()) and h or nil)
        y = y + 96

        -- Wanted posters
        local bt = EKO:Bounties()
        local list = bt and EKO:ParseBounties(bt.text) or {}
        local wh = sectionAt(child, "WANTED  ·  this week's bounties", y)
        if GuildOS:IsOfficer() then
            local cb = btn(wh, "Verified clears", 120, function()
                local cs = shared("bountyclears")
                local cur = (type(cs) == "table" and EKO:SameWeek(cs.week)) and (cs.text or "") or ""
                EKO:TextPopup("Verified clears",
                    "Paste this week's rows from the Bounty Board sheet's Clears tab, columns A to J, all at once. Only the newest week in the paste counts. Each Clear # with three or more Outlaws marks its dungeon's poster. Clear the box to remove them.",
                    cur, function(t)
                        EKO:SetShared("bountyclears", { text = t, week = (t ~= "" and EKO:WeekStart()) or nil })
                    end)
            end)
            cb:SetPoint("TOPRIGHT", 0, 2)
            local pb = btn(wh, "Push to everyone", 130, function() EKO:PushBoard() end)
            pb:SetPoint("TOPRIGHT", -126, 2)
        end
        y = y + 26
        if #list == 0 then
            txt(child, "No bounties posted this week yet. Officers post them in Journal > Set bounties.", 0, y, width, 12, C.textSoft)
            y = y + 22
        else
            local cols = math.max(1, math.min(4, math.floor((width + 12) / 240)))
            local cw = math.floor((width - 12 * (cols - 1)) / cols)
            local ch = 172
            -- Low, Mid and High each take a column of their own when there are three columns (Low on the left).
            local TIER_COL = { Low = 1, Mid = 2, High = 3, Max = 4 }
            local TIER_BAND = { Low = { 0.20, 0.52, 0.20 }, Mid = { 0.80, 0.55, 0.10 }, High = { 0.70, 0.10, 0.10 }, Max = { 0.42, 0.21, 0.66 } }
            local tierRows, byTier = { 0, 0, 0, 0 }, true
            for _, bnt in ipairs(list) do if not TIER_COL[bnt.tier or ""] then byTier = false end end
            byTier = byTier and cols == 4
            local slots, rowCount = {}, 0
            for i, bnt in ipairs(list) do
                if byTier then
                    local t = TIER_COL[bnt.tier]
                    slots[i] = { col = t - 1, row = tierRows[t] }
                    tierRows[t] = tierRows[t] + 1
                else
                    slots[i] = { col = (i - 1) % cols, row = math.floor((i - 1) / cols) }
                end
                rowCount = math.max(rowCount, slots[i].row + 1)
            end
            for i, bnt in ipairs(list) do
                local col, row = slots[i].col, slots[i].row
                local card = CreateFrame("Frame", nil, child, "BackdropTemplate")
                card:SetSize(cw, ch)
                card:SetPoint("TOPLEFT", col * (cw + 12), -(y + row * (ch + 12)))
                card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
                card:SetBackdropColor(0.80, 0.70, 0.50, 0.95)   -- parchment
                card:SetBackdropBorderColor(0.40, 0.27, 0.12, 1)
                local ourPaper = media("parchment.tga")
                local paper = ourPaper or firstTex({ "Interface\\QuestFrame\\QuestBG", "Interface\\Stationery\\StationeryTest1" })
                if paper then
                    local pt = card:CreateTexture(nil, "BORDER")
                    pt:SetPoint("TOPLEFT", 2, -2); pt:SetPoint("BOTTOMRIGHT", -2, 2)
                    pt:SetTexture(paper)
                    if ourPaper then pt:SetTexCoord(0, 1, 0, 1) else pt:SetTexCoord(0, 0.58, 0, 0.42) end
                end
                -- The tier, in a coloured band across the top of the card.
                local band = TIER_BAND[bnt.tier or ""] or { 0.35, 0.30, 0.25 }
                local bandTex = card:CreateTexture(nil, "ARTWORK")
                bandTex:SetPoint("TOPLEFT", 2, -2); bandTex:SetPoint("TOPRIGHT", -2, -2); bandTex:SetHeight(22)
                bandTex:SetColorTexture(band[1], band[2], band[3], 1)
                local function ink(s, yy, size, r, g, b)
                    local fs = UI:CreateText(card, s, size, r or 0.22, g or 0.13, b or 0.05)
                    fs:SetPoint("TOP", 0, -yy)
                    fs:SetWidth(cw - 16)
                    fs:SetJustifyH("CENTER")
                    fs:SetWordWrap(true)
                    return fs
                end
                ink(bnt.tier and (bnt.tier:upper() .. " TIER") or "BOUNTY", 6, 13, 1, 0.97, 0.88)
                local w = ink("WANTED", 28, 18, 0.45, 0.08, 0.05)
                if EKO.themeOn then pcall(w.SetFont, w, EKO.FONT_TITLE, 24, "") end
                ink(bnt.name, 54, 13)
                local lvl = EKO:BountyLevels(bnt.name)
                if lvl then ink("Levels " .. lvl, 72, 11, 0.30, 0.18, 0.06) end
                ink("Reward: 1 Bounty Point + 1 raffle entry", 90, 10)
                ink("Full party of 5 Outlaws: double points", 104, 10)
                local claimed = EKO:BountyClaims(bnt.name)
                if #claimed > 0 then
                    ink(string.format("CLAIMED %dx", #claimed), 122, 12, 0.10, 0.40, 0.10)
                    local shown, anyLeader = {}, false
                    for _, nm in ipairs(claimed[#claimed].who) do
                        local lead = isLeaderName(mainOf(nm))
                        anyLeader = anyLeader or lead
                        shown[#shown + 1] = lead and (nm .. "*") or nm
                    end
                    ink(table.concat(shown, ", ") .. (anyLeader and "  (* leadership, no credit)" or ""), 141, 9)
                else
                    ink("Still at large", 122, 12, 0.45, 0.08, 0.05)
                end
            end
            y = y + rowCount * (ch + 12)
        end

        -- Verified clears, typed in: one block per dungeon on the board.
        if GuildOS:IsOfficer() and #list > 0 then
            formSync(EKO:WeekStart())
            y = y + 12
            sectionAt(child, "VERIFIED CLEARS  ·  type them in, or paste above", y); y = y + 24
            live = {}
            local nameW = math.max(50, math.floor((width - 200) / 5) - 6)
            for _, bnt in ipairs(list) do
                local rows = formState.rows[bnt.name] or {}
                formState.rows[bnt.name] = rows
                txt(child, GOLDC .. bnt.name .. "|r" .. (bnt.tier and ("  ·  " .. bnt.tier .. " tier") or ""), 0, y, width, 12)
                y = y + 18
                live[bnt.name] = {}
                for i, r in ipairs(rows) do
                    local rowF = CreateFrame("Frame", nil, child)
                    rowF:SetSize(width, 26)
                    rowF:SetPoint("TOPLEFT", 0, -y)
                    local entry = { boxes = {} }
                    live[bnt.name][i] = entry
                    for k = 1, 5 do
                        local box = input(rowF, nameW, "Name")
                        box:SetPoint("LEFT", (k - 1) * (nameW + 6), 0)
                        box:SetText(r.names[k] or "")
                        entry.boxes[k] = box
                    end
                    local cb = CreateFrame("CheckButton", nil, rowF, "UICheckButtonTemplate")
                    cb:SetSize(22, 22)
                    cb:SetPoint("LEFT", 5 * (nameW + 6), 0)
                    cb:SetChecked(r.full)
                    entry.cb = cb
                    for k = 1, 5 do attachBox(entry.boxes[k], entry) end
                    local cbl = UI:CreateText(rowF, "Full party", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                    cbl:SetPoint("LEFT", cb, "RIGHT", 2, 0)
                    local rm = btn(rowF, "Remove", 66, function()
                        captureForm()
                        pushHistory()
                        table.remove(formState.rows[bnt.name], i)
                        refresh()
                    end)
                    rm:SetPoint("LEFT", cbl, "RIGHT", 6, 0)
                    y = y + 28
                end
                -- Typed in by hand, so no limit on how many clears a dungeon can have.
                local add = btn(child, "+ Add clear", 100, function()
                    captureForm()
                    pushHistory()
                    table.insert(formState.rows[bnt.name], { names = { "", "", "", "", "" }, full = false })
                    refresh()
                end)
                add:SetPoint("TOPLEFT", 0, -y)
                y = y + 26
                y = y + 8
            end
            local sv = btn(child, "Save verified clears", 160, function()
                captureForm()
                local clears = {}
                for dungeon, rows in pairs(formState.rows) do
                    for _, r in ipairs(rows) do
                        local names, seen = {}, {}
                        for _, n in ipairs(r.names) do
                            local t = (n or ""):match("^%s*(.-)%s*$")
                            if t ~= "" and not seen[t] then seen[t] = true; names[#names + 1] = t end
                        end
                        if #names > 0 then
                            clears[dungeon] = clears[dungeon] or {}
                            table.insert(clears[dungeon], { names = names, full = r.full and true or false })
                        end
                    end
                end
                -- Out at normal priority (not the slow bulk lane), so every member's board follows within moments.
                local total, dungeons = 0, 0
                for _, list in pairs(clears) do dungeons = dungeons + 1; total = total + #list end
                if EKO:SetShared("bountyclearsform", { week = EKO:WeekStart(), clears = clears }, "NORMAL") then
                    GuildOS:Print(string.format("Verified clears saved: %d across %d dungeon%s. Sent to the guild, every member's Bounty Board updates.",
                        total, dungeons, dungeons == 1 and "" or "s"))
                    local rr = shared("raffle")
                    if type(rr) == "table" and type(rr.text) == "string" and rr.text ~= "" and EKO:SameWeek(rr.week) then
                        GuildOS:Print("The raffle is showing a list pasted this week, so it does not count these clears. Clear that list on the Raffle tab and it counts from the clears again.")
                    end
                end
            end)
            sv:SetPoint("TOPLEFT", 0, -y)
            if UI.SetButtonVariant then UI:SetButtonVariant(sv, "primary") end
            local undo = btn(child, "Undo last edit", 120, function()
                local snap = table.remove(history)
                if not snap then GuildOS:Print("Nothing to undo.") return end
                formState.rows = snap
                refresh()
            end)
            undo:SetPoint("LEFT", sv, "RIGHT", 8, 0)
            local hint = txt(child, "Type a name to pick from the guild. Alts turn into their main. Gold names are leadership (no credit), red names are not in the guild. Full party ticks itself at 5 names.", 0, y + 28, width, 10, C.textSoft)
            y = y + 30 + 16
        end

        -- Most Wanted (Notoriety)
        y = y + 12
        sectionAt(child, "MOST WANTED  ·  Notoriety", y); y = y + 24
        local ranked = {}
        for name, m in pairs(EKO:Roster()) do
            local score = EKO:Notoriety(name, m.level)
            ranked[#ranked + 1] = { name = name, m = m, score = score }
        end
        table.sort(ranked, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.name < b.name end)
        for i = 1, math.min(10, #ranked) do
            local e = ranked[i]
            local row = newRow(child, y, i, 24)
            cell(row, string.format("%d.", i), 8, 30)
            cell(row, nameColored(e.name, e.m, classes), 40, 200)
            cell(row, GOLDC .. e.score .. "|r", 250, 60)
            cell(row, EKO:LevelLabel(e.score), 310, 140, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            local seals = EKO:Seals(e.name, e.m.level)
            cell(row, table.concat(seals, ", "), 455, math.max(100, width - 460), C.textSoft.r, C.textSoft.g, C.textSoft.b)
            y = y + 26
        end
        txt(child, "Notoriety: 3 per dungeon run, 2 per different dungeon, 1 per 2 levels, 5 per Location of the Week find, 10 per guild first, 15 per Bounty Hunter of the Month. Runs are what OutlawOS logged.", 0, y + 4, width, 10, C.textSoft)
        y = y + 34

        -- Location of the Week
        local lotw = EKO:Lotw()
        local lspots = lotw and EKO:ParseLotw(lotw.text) or {}
        local lhdr = sectionAt(child, "LOCATION OF THE WEEK" .. (lspots.theme and ("  ·  Theme: " .. lspots.theme) or ""), y)
        local canEdit = GuildOS:IsOfficer()
        if canEdit then
            local eb = btn(lhdr, lotw and "Edit spots & prizes" or "Post this week's spots", 150, function() EKO:EditLotw() end)
            eb:SetPoint("TOPRIGHT", 0, 2)
        end
        y = y + 24
        if not lotw then
            txt(child, "This week's spots aren't posted yet. New spots every Friday!", 0, y, width, 12, C.textSoft)
            y = y + 22
        else
            local spots = lspots
            for i, t in ipairs({ "easy", "medium", "hard" }) do
                local s = spots[t]
                if s then
                    local row = newRow(child, y, i, 1)
                    cell(row, GOLDC .. t:sub(1, 1):upper() .. t:sub(2) .. "|r", 8, 70)
                    -- The finders/prizes column sits at rightX; the hint stops 14px short of it so the two never overlap
                    local rightX = math.max(250, width - (canEdit and 430 or 330))
                    local hint = txt(row, (s.hint ~= "" and (GuildOS.Esc("dddddd") .. s.hint .. "|r") or GREY .. "(no hint)|r"), 80, 6, math.max(160, rightX - 80 - 14), 11)
                    local f = {}
                    for _, n in ipairs(s.finders) do f[#f + 1] = nameColored(n, nil, classes) end
                    local found = #f > 0 and ("Found: " .. table.concat(f, ", ")) or (GREY .. "not found yet|r")
                    if #f > 0 and #f < 3 then found = found .. GREY .. "  (" .. (3 - #f) .. " left)|r" end
                    local right = txt(row, found .. (s.prizes and ("\n" .. GOLDC .. "Prizes: " .. s.prizes .. "|r") or ""), rightX, 6, 320, 11)
                    if canEdit then
                        local tier = t
                        local ab = btn(row, "Add winner", 90, function()
                            EKO:TextPopup("Add a " .. tier:sub(1, 1):upper() .. tier:sub(2) .. " winner", "Type the winner's main character name, then Save. It goes to everyone with OutlawOS.", "",
                                function(name) EKO:LotwAddFinder(tier, (name or ""):match("^[^\n]*")) end)
                        end)
                        ab:SetPoint("TOPRIGHT", -8, -4)
                    end
                    local h = math.max(28, (hint:GetStringHeight() or 14) + 12, (right:GetStringHeight() or 14) + 12)
                    row:SetHeight(h)
                    y = y + h + 2
                end
            end
            txt(child, "First 3 to find each spot and post a screenshot with their character in #lotw-submissions win gold.", 0, y + 2, width, 10, C.textSoft)
            y = y + 24
        end
        child:SetHeight(y + 20)
    end
    refreshers.wanted = function() if panel:IsVisible() and not typingIn(panel) then refresh() end end
    return refresh
end

----------------------------------------------------------------------
-- Gilded Feather > Raffle
----------------------------------------------------------------------
-- The raffle's gold per place, one per line. Read fresh each time, so it edits what is saved now.
-- Shared by the Raffle tab and Quick Tools.
-- The Outlaw look for the prizes editor (the Raffle Prizes mockup): the navy frame with the gold emblem
-- (Media/rp_emblem) and close (rp_close), "OutlawOS | Raffle Prizes", a numbered editor with gold scroll arrows
-- (rp_arrow), a parchment Current Ladder that follows the typing with its total, About Raffle Prizes with the
-- gold info badge (rp_info), and Save / Cancel. Saving does what the plain box did.
local function prizeEditorArt(r, onSave)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD, INK = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }, { 0.20, 0.13, 0.05 }
    local f = EKO._prizeArt
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        if col ~= INK then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) end
        return fs
    end
    local function edgeBox(frame, a)
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
    end
    local function btn(par, label, w, h, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, 21, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        return b
    end
    local function money(v)
        if v >= 1 then
            local g = math.floor(v); local s = math.floor((v - g) * 100 + 0.5)
            return s > 0 and string.format("%dg %ds", g, s) or (g .. "g")
        end
        return math.floor(v * 100 + 0.5) .. "s"
    end
    local function ordinal(n)
        local s = (n % 100 >= 11 and n % 100 <= 13) and "th" or ({ "st", "nd", "rd" })[n % 10] or "th"
        return n .. s
    end
    local LINE = 23
    if not f then
        f = CreateFrame("Frame", "OutlawOSPrizeEditor", UIParent)
        f:SetSize(760, 630); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1); solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local em = f:CreateTexture(nil, "OVERLAY", nil, 5); em:SetTexture(Art.Tex("rp_emblem")); em:SetSize(100, 100); em:SetPoint("TOPLEFT", -10, 14)
        local title = T(f, 28, GOLD, "serifBold"); title:SetPoint("TOPLEFT", 112, -22); title:SetText("OutlawOS")
        local bar = f:CreateTexture(nil, "ARTWORK"); bar:SetColorTexture(0.85, 0.66, 0.30, 0.9); bar:SetSize(2, 26); bar:SetPoint("LEFT", title, "RIGHT", 16, 0)
        local sub = T(f, 26, HEAD, "serif"); sub:SetPoint("LEFT", bar, "RIGHT", 16, 0); sub:SetText(L["Raffle Prizes"])
        local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", 104, -64); rule:SetPoint("TOPRIGHT", -20, -64)
        local lead = T(f, 16, GOLD, "italic"); lead:SetPoint("TOPLEFT", 120, -76)
        lead:SetText(L["Enter one prize per line. The first line is 1st place, the second is 2nd, and so on."])
        local x = CreateFrame("Button", nil, f); x:SetSize(38, 38); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)

        -- The editor: line numbers in a gutter, the gold up/down arrows on the right.
        local box = CreateFrame("Frame", nil, f); box:SetPoint("TOPLEFT", 26, -108); box:SetSize(510, 262); edgeBox(box)
        local sf = CreateFrame("ScrollFrame", nil, box); sf:SetPoint("TOPLEFT", 10, -10); sf:SetPoint("BOTTOMRIGHT", -40, 10)
        local ch = CreateFrame("Frame", nil, sf); ch:SetSize(440, 200); sf:SetScrollChild(ch)
        local gutter = T(ch, 18, CREAM, "serif", "RIGHT"); gutter:SetPoint("TOPLEFT", 0, 0); gutter:SetWidth(34); gutter:SetJustifyV("TOP")
        if gutter.SetSpacing then gutter:SetSpacing(LINE - 18) end
        local ed = CreateFrame("EditBox", nil, ch); ed:SetMultiLine(true); ed:SetAutoFocus(false); ed:SetPoint("TOPLEFT", 44, 0); ed:SetWidth(380)
        Art.SetSerif(ed, 18, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); if ed.SetSpacing then ed:SetSpacing(LINE - 18) end
        ed:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
        box:EnableMouse(true); box:SetScript("OnMouseDown", function() ed:SetFocus() end)
        local function scrollBy(d)
            local max = math.max(0, ch:GetHeight() - sf:GetHeight())
            sf:SetVerticalScroll(math.min(max, math.max(0, sf:GetVerticalScroll() + d)))
        end
        sf:EnableMouseWheel(true); sf:SetScript("OnMouseWheel", function(_, d) scrollBy(-d * LINE * 2) end)
        for i, dir in ipairs({ -1, 1 }) do
            local a = CreateFrame("Button", nil, box); a:SetSize(28, 28)
            if i == 1 then a:SetPoint("TOPRIGHT", -6, -6) else a:SetPoint("BOTTOMRIGHT", -6, 6) end
            local t = a:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture(Art.Tex("rp_arrow"))
            if dir > 0 then t:SetTexCoord(0, 1, 1, 0) end
            local h = a:CreateTexture(nil, "HIGHLIGHT"); h:SetAllPoints(); h:SetColorTexture(1, 0.9, 0.6, 0.15)
            a:SetScript("OnClick", function() scrollBy(dir * LINE * 3) end)
        end
        local track = box:CreateTexture(nil, "ARTWORK"); track:SetColorTexture(0.10, 0.14, 0.20, 0.9); track:SetWidth(18)
        track:SetPoint("TOPRIGHT", -11, -38); track:SetPoint("BOTTOMRIGHT", -11, 38)
        ed:SetScript("OnCursorChanged", function(_, _, y, _, h)
            y = -(y or 0); h = h or LINE
            local top, vis = sf:GetVerticalScroll(), sf:GetHeight()
            if y < top then sf:SetVerticalScroll(y) elseif y + h > top + vis then sf:SetVerticalScroll(y + h - vis) end
        end)

        -- The ladder on parchment, live.
        local lad = CreateFrame("Frame", nil, f); lad:SetPoint("TOPLEFT", box, "TOPRIGHT", 20, 0); lad:SetPoint("RIGHT", f, "RIGHT", -24, 0); lad:SetHeight(436)
        local lp = lad:CreateTexture(nil, "BACKGROUND"); lp:SetAllPoints(); lp:SetTexture(Art.Tex("parchment_clean"))
        local lo = Art.Ornate(lad, 16); lo:SetAllPoints(); if lo.bg then lo.bg:Hide() end
        local lt = T(lad, 20, INK, "serifBold", "CENTER"); lt:SetPoint("TOP", 0, -16); lt:SetText(L["Current Ladder"])
        local lr1 = lad:CreateTexture(nil, "ARTWORK"); lr1:SetColorTexture(0.25, 0.15, 0.05, 0.7); lr1:SetHeight(2); lr1:SetPoint("TOPLEFT", 22, -48); lr1:SetPoint("TOPRIGHT", -22, -48)
        f.lp, f.lv = {}, {}
        for i = 1, 12 do
            f.lp[i] = T(lad, 17, INK, "serif"); f.lp[i]:SetPoint("TOPLEFT", 40, -58 - (i - 1) * 24)
            f.lv[i] = T(lad, 17, INK, "serif"); f.lv[i]:SetPoint("TOPLEFT", 120, -58 - (i - 1) * 24)
        end
        f.more = T(lad, 14, INK, "italic", "CENTER"); f.more:SetPoint("BOTTOM", 0, 54)
        local lr2 = lad:CreateTexture(nil, "ARTWORK"); lr2:SetColorTexture(0.25, 0.15, 0.05, 0.7); lr2:SetHeight(2); lr2:SetPoint("BOTTOMLEFT", 22, 46); lr2:SetPoint("BOTTOMRIGHT", -22, 46)
        f.total = T(lad, 19, INK, "serifBold", "CENTER"); f.total:SetPoint("BOTTOM", 0, 18)

        -- About.
        local ab = CreateFrame("Frame", nil, f); ab:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -14); ab:SetSize(510, 160); edgeBox(ab, 0.55)
        local ic = ab:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("rp_info")); ic:SetSize(42, 42); ic:SetPoint("TOPLEFT", 12, -12)
        local at = T(ab, 20, HEAD, "serifBold"); at:SetPoint("TOPLEFT", 66, -16); at:SetText(L["About Raffle Prizes"])
        local lines = { L["One line = one place. Use decimals for silver (0.5 = 50s)."],
            L["4 places minimum. With fewer than 4, the default 10-place ladder is used."],
            L["Changes update the Raffle page, the AFK screen and the Discord rules."],
            L["Edit any time before the draw; winners already drawn keep their prize."] }
        -- Each rule under the one before, so a rule that wraps pushes the rest down instead of running into them.
        local prev
        for i, s in ipairs(lines) do
            local fs = T(ab, 14, CREAM, "serif"); fs:SetWordWrap(true)
            if prev then fs:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -6) else fs:SetPoint("TOPLEFT", 66, -48) end
            fs:SetPoint("RIGHT", ab, "RIGHT", -14, 0)
            fs:SetText("|cffe9bf63\226\128\162|r  " .. s)
            prev = fs
        end

        f.save = btn(f, L["Save"], 220, 48, "ld_btn_gold"); f.save:SetPoint("BOTTOMRIGHT", -258, 18)
        f.cancel = btn(f, L["Cancel"], 220, 48, "ld_btn_dark"); f.cancel:SetPoint("BOTTOMRIGHT", -24, 18)
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        f.ed, f.gutter, f.ch, f.sf = ed, gutter, ch, sf
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSPrizeEditor") end
        EKO._prizeArt = f
    end

    local function paint()
        local text = f.ed:GetText() or ""
        local n = 1
        for _ in text:gmatch("\n") do n = n + 1 end
        local nums = {}
        for i = 1, n do nums[i] = i .. "." end
        f.gutter:SetText(table.concat(nums, "\n"))
        f.ch:SetHeight(math.max(f.sf:GetHeight(), n * LINE + 8)); f.ed:SetHeight(n * LINE + 8)
        local p, total = {}, 0
        for v in text:gmatch("%d+%.?%d*") do p[#p + 1] = tonumber(v); total = total + (tonumber(v) or 0) end
        local ladder = p
        if #p < 4 then ladder = EKO.RAFFLE_PRIZES; total = 0; for _, v in ipairs(ladder) do total = total + v end end
        for i = 1, 12 do
            local v = ladder[i]
            f.lp[i]:SetText(v and (ordinal(i) .. ":") or ""); f.lv[i]:SetText(v and money(v) or "")
        end
        if #ladder > 12 then f.more:SetText(string.format(L["+%d more places"], #ladder - 12)) elseif #p < 4 and #p > 0 then f.more:SetText(L["Under 4 places: the default ladder"]) else f.more:SetText("") end
        f.total:SetText(L["Total: "] .. money(total))
    end
    f.ed:SetScript("OnTextChanged", paint)
    f.ed:SetText(table.concat(r.prizes or {}, "\n"))
    f.save:SetScript("OnClick", function()
        onSave(f.ed:GetText() or "")
        f:Hide()
    end)
    paint()
    f.ed:SetCursorPosition(0)   -- the cursor at the top, so the editor opens on 1st place
    f.sf:SetVerticalScroll(0)
    f:Show(); f:Raise()
    return f
end

function EKO:EditRafflePrizes()
    local r = self:Raffle()
    local function save(t)
        local p = {}
        for n in t:gmatch("%d+%.?%d*") do p[#p + 1] = tonumber(n) end
        if #p > 0 then self:SaveRaffle({ prizes = p }) end
    end
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Panel then
        local ok, err = pcall(prizeEditorArt, r, save)
        if ok then return end
        GuildOS:Print("OutlawOS prize editor (art): " .. tostring(err))
    end
    self:TextPopup("Raffle prizes", "Gold per place, one per line (1st on the first line). Use 0.7 for 70s, 0.5 for 50s, 0.3 for 30s.",
        table.concat(r.prizes, "\n"), function(t)
            local p = {}
            for n in t:gmatch("%d+%.?%d*") do p[#p + 1] = tonumber(n) end
            if #p > 0 then self:SaveRaffle({ prizes = p }) end
        end)
end

-- The Outlaw look for the raffle entries box (the Raffle Entries mockup): the same navy frame, emblem and close
-- as the prizes editor, the list in a framed editor with gold scroll arrows, a line under it saying what Save
-- does, and Save / Cancel. Saving does what the plain box did.
local function entriesEditorArt(text, onSave)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }
    local f = EKO._entriesArt
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function edgeBox(frame, a)
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
    end
    local function btn(par, label, w, h, face)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, 21, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        return b
    end
    local LINE, BOXH, TRACKH, THUMBH = 23, 240, 164, 26
    if not f then
        f = CreateFrame("Frame", "OutlawOSEntriesEditor", UIParent)
        f:SetSize(860, 440); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1); solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local em = f:CreateTexture(nil, "OVERLAY", nil, 5); em:SetTexture(Art.Tex("rp_emblem")); em:SetSize(100, 100); em:SetPoint("TOPLEFT", -10, 14)
        local title = T(f, 32, GOLD, "serifBold"); title:SetPoint("TOPLEFT", 112, -20); title:SetText(L["Raffle Entries"])
        local hint = T(f, 15, CREAM, "serif"); hint:SetPoint("TOPLEFT", 114, -62); hint:SetWidth(682)
        hint:SetWordWrap(true); hint:SetJustifyV("TOP")
        hint:SetText(L["Entries are counted from this week's clears. Set a list here only to override them for this week, one Outlaw per line, e.g. Ryzen Moros 4. Clear the box to go back to the counted entries."])
        local x = CreateFrame("Button", nil, f); x:SetSize(38, 38); x:SetPoint("TOPRIGHT", -12, -12)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)

        -- The list: one Outlaw per line, the gold up/down arrows and a thumb on the right.
        local box = CreateFrame("Frame", nil, f); box:SetPoint("TOPLEFT", 26, -112); box:SetSize(808, BOXH); edgeBox(box)
        local sf = CreateFrame("ScrollFrame", nil, box); sf:SetPoint("TOPLEFT", 10, -10); sf:SetPoint("BOTTOMRIGHT", -44, 10)
        local ch = CreateFrame("Frame", nil, sf); ch:SetSize(750, BOXH - 20); sf:SetScrollChild(ch)
        local ed = CreateFrame("EditBox", nil, ch); ed:SetMultiLine(true); ed:SetAutoFocus(false); ed:SetPoint("TOPLEFT", 4, 0); ed:SetWidth(740)
        Art.SetSerif(ed, 18, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); if ed.SetSpacing then ed:SetSpacing(LINE - 18) end
        ed:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
        box:EnableMouse(true); box:SetScript("OnMouseDown", function() ed:SetFocus() end)
        local track = box:CreateTexture(nil, "ARTWORK"); track:SetColorTexture(0.10, 0.14, 0.20, 0.9); track:SetWidth(18)
        track:SetPoint("TOPRIGHT", -11, -38); track:SetPoint("BOTTOMRIGHT", -11, 38)
        local thumb = box:CreateTexture(nil, "OVERLAY"); thumb:SetColorTexture(0.42, 0.44, 0.48, 1); thumb:SetSize(18, THUMBH)
        local function moveThumb()
            local max = math.max(0, ch:GetHeight() - (BOXH - 20))
            if max <= 0 then thumb:Hide() return end
            local off = (TRACKH - THUMBH) * (sf:GetVerticalScroll() / max)
            thumb:ClearAllPoints(); thumb:SetPoint("TOPRIGHT", box, "TOPRIGHT", -11, -(38 + off)); thumb:Show()
        end
        local function scrollBy(d)
            local max = math.max(0, ch:GetHeight() - (BOXH - 20))
            sf:SetVerticalScroll(math.min(max, math.max(0, sf:GetVerticalScroll() + d)))
            moveThumb()
        end
        sf:EnableMouseWheel(true); sf:SetScript("OnMouseWheel", function(_, d) scrollBy(-d * LINE * 2) end)
        for i, dir in ipairs({ -1, 1 }) do
            local a = CreateFrame("Button", nil, box); a:SetSize(28, 28)
            if i == 1 then a:SetPoint("TOPRIGHT", -6, -6) else a:SetPoint("BOTTOMRIGHT", -6, 6) end
            local t = a:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture(Art.Tex("rp_arrow"))
            if dir > 0 then t:SetTexCoord(0, 1, 1, 0) end
            local h = a:CreateTexture(nil, "HIGHLIGHT"); h:SetAllPoints(); h:SetColorTexture(1, 0.9, 0.6, 0.15)
            a:SetScript("OnClick", function() scrollBy(dir * LINE * 3) end)
        end
        ed:SetScript("OnCursorChanged", function(_, _, y, _, h)
            y = -(y or 0); h = h or LINE
            local top, vis = sf:GetVerticalScroll(), BOXH - 20
            if y < top then sf:SetVerticalScroll(y) elseif y + h > top + vis then sf:SetVerticalScroll(y + h - vis) end
            moveThumb()
        end)

        -- What Save does: said before it is pressed.
        local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("rp_info")); ic:SetSize(38, 38); ic:SetPoint("BOTTOMLEFT", 30, 22)
        local note = T(f, 14, HEAD, "serif"); note:SetPoint("LEFT", ic, "RIGHT", 12, 0); note:SetWidth(380); note:SetWordWrap(true); note:SetJustifyV("MIDDLE")
        note:SetText(L["Saving will replace this week's list for everyone and reset the raffle winners."] .. "\n" .. L["Clear the box to remove your override."])

        f.save = btn(f, L["Save"], 170, 44, "ld_btn_gold"); f.save:SetPoint("BOTTOMRIGHT", -208, 18)
        f.cancel = btn(f, L["Cancel"], 170, 44, "ld_btn_dark"); f.cancel:SetPoint("BOTTOMRIGHT", -24, 18)
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        f.ed, f.ch, f.sf, f.moveThumb = ed, ch, sf, moveThumb
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSEntriesEditor") end
        EKO._entriesArt = f
    end

    local function fit()
        local text = f.ed:GetText() or ""
        local n = 1
        for _ in text:gmatch("\n") do n = n + 1 end
        local h = math.max(BOXH - 20, n * LINE + 8)
        f.ch:SetHeight(h); f.ed:SetHeight(h)
        f.moveThumb()
    end
    f.ed:SetScript("OnTextChanged", fit)
    f.ed:SetText(text or "")
    f.save:SetScript("OnClick", function()
        onSave(f.ed:GetText() or "")
        f:Hide()
    end)
    fit()
    f.ed:SetCursorPosition(0)   -- opens on the first Outlaw
    f.sf:SetVerticalScroll(0); f.moveThumb()
    f:Show(); f:Raise()
    return f
end

-- Edit entries (Raffle Controls): types this week's entries by hand. Read fresh on each click, so the box opens on
-- what the page shows now. Saving sets the list for this week, shares it, and resets the winners; an empty box
-- removes the override and goes back to the counted entries.
function EKO:EditRaffleEntries()
    local r = self:Raffle()
    local function save(t)
        local typed = strtrim(t or "") ~= ""
        self:SaveRaffle({ text = typed and t or "", week = typed and self:WeekStart() or nil, winners = {} },
            typed and { "paid", "rolls", "drawnAt", "winWeek" } or { "paid", "rolls", "drawnAt", "winWeek", "week" })
    end
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Panel then
        local ok, err = pcall(entriesEditorArt, r.text or "", save)
        if ok then return end
        GuildOS:Print("OutlawOS entries editor (art): " .. tostring(err))
    end
    self:TextPopup("Raffle entries", "Entries are counted from this week's clears. Set a list here only to override them for this week, one Outlaw per line, e.g.  Ryzen Moros 4. Saving resets the winners. Clear the box to go back to the counted entries.",
        r.text or "", save)
end

-- Raffle history and the roll log: this week's rolls (who rolled, the number, when, paid or not) and the last
-- weeks' winners. Read-only; officers mark payments on the Raffle page.
function EKO:ShowRaffleHistory()
    local Art = GuildOS.Art
    local f = self._raffleHist
    if not f then
        f = CreateFrame("Frame", "OutlawOSRaffleHistory", UIParent)
        f:SetSize(760, 600); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:SetClampedToScreen(true)
        f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSRaffleHistory") end
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.04, 0.07, 0.98); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
        if Art and Art.Ornate then local fr = Art.Ornate(f, 30); fr:SetAllPoints(); fr:SetFrameLevel(f:GetFrameLevel()) end
        local title = f:CreateFontString(nil, "OVERLAY")
        if Art and Art.SetSerif then Art.SetSerif(title, 26, "", "serifBold") else title:SetFontObject(GameFontNormalLarge) end
        title:SetTextColor(0.98, 0.86, 0.58); title:SetPoint("TOPLEFT", 28, -22); title:SetText("Raffle History & Roll Log")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -8, -8)
        local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate"); sf:SetPoint("TOPLEFT", 28, -64); sf:SetPoint("BOTTOMRIGHT", -40, 24)
        local ch = CreateFrame("Frame", nil, sf); ch:SetSize(680, 10); sf:SetScrollChild(ch)
        local body = ch:CreateFontString(nil, "OVERLAY")
        if Art and Art.RefFont then Art.RefFont(body, 15) else body:SetFontObject(GameFontHighlight) end
        body:SetTextColor(0.94, 0.91, 0.84); body:SetJustifyH("LEFT"); body:SetJustifyV("TOP"); body:SetWordWrap(true)
        body:SetPoint("TOPLEFT"); body:SetWidth(680); if body.SetSpacing then body:SetSpacing(4) end
        f.body, f.ch = body, ch
        self._raffleHist = f
    end
    local r = self:Raffle()
    local G, S0, E0 = "|cfffacc6b", "|cff8f8a80", "|r"
    local lines = {}
    local function winnersLines(list, paid)
        for i, w in ipairs(list or {}) do
            if type(w) == "table" then
                local pd = paid and paid[tostring(i)]
                lines[#lines + 1] = string.format("   %s  %s  (%s)%s", PLACE_WORD[i] or (i .. "th"), w.name or "?", prizeText(w.prize or 0),
                    pd and ("  |cff66dd66paid|r" .. (type(pd) == "string" and (S0 .. " by " .. pd .. E0) or "")) or (S0 .. "  not marked paid" .. E0))
            end
        end
    end
    lines[#lines + 1] = G .. "This week (Week " .. self:BoardWeekNumber() .. ")" .. E0
    if #(r.rolls or {}) == 0 then
        lines[#lines + 1] = S0 .. "   No rolls yet. The draw is Sunday at 8:30 PM Eastern." .. E0
    else
        for _, x in ipairs(r.rolls) do
            lines[#lines + 1] = string.format("   %s  %s%s: %s rolled %d of %d  ->  %s", date("%a %I:%M %p", x.at or 0),
                PLACE_WORD[x.p] or tostring(x.p), x.re and " (redraw)" or "", x.by or "?", x.roll or 0, x.of or 0, x.n or "?")
        end
        lines[#lines + 1] = ""
        winnersLines(r.winners, r.paid)
    end
    for _, h in ipairs(r.history or {}) do
        lines[#lines + 1] = ""
        local wn = (tonumber(h.week) and (math.max(1, math.floor((h.week - self.BOARD_WEEK_ONE + 12 * 3600) / (7 * DAY)) + 1))) or nil
        lines[#lines + 1] = G .. (wn and ("Week " .. wn .. "  \194\183  ") or "") .. (tonumber(h.drawnAt) and ("drawn " .. date("%a %b %d", h.drawnAt)) or "earlier") .. E0
        winnersLines(h.winners, h.paid)
    end
    if #(r.history or {}) == 0 then lines[#lines + 1] = ""; lines[#lines + 1] = S0 .. "Past weeks show here from now on (OutlawOS keeps the last " .. self.RAFFLE_HISTORY_MAX .. ")." .. E0 end
    f.body:SetText(table.concat(lines, "\n"))
    f.ch:SetHeight((f.body:GetStringHeight() or 400) + 20)
    f:Show(); f:Raise()
end

function EKO:BuildRaffleSub(panel)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = makeList(panel, "GuildOSEKORaffleScroll", 0)
    local refresh
    local entryOffset = 0   -- the first entry row shown in the Outlaw style's Entries card (mouse wheel)
    local armedReset = false

    ------------------------------------------------------------------
    -- The Outlaw style's Raffle page (canonical reference): a parchment banner with the counts, the prize
    -- ladder and the short rules; Entries and Raffle Controls with Raffle Info; then how a clear earns a ticket
    -- and how OutlawOS counts them. The data and the actions are the plain page's.
    ------------------------------------------------------------------
    local function refreshArt()
        local Art = GuildOS.Art
        clear(child)
        local r = EKO:Raffle()
        local entries, total = EKO:ParseRaffle(r.text)
        table.sort(entries, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
        local isOfficer = GuildOS:IsOfficer()
        local W = math.max(900, ((child:GetWidth() or 0) > 1 and child:GetWidth() or 1200) - 6)
        local sc = W / 1592
        local function S(n) return math.floor(n * sc + 0.5) end
        local avail = (panel:GetHeight() or 0) - 8
        local vs = (avail > 300) and math.min(sc, avail / 712) or sc
        local function V(n) return math.floor(n * vs + 0.5) end
        local WHITE = "Interface\\Buttons\\WHITE8X8"
        local INK, INKS = { 0.14, 0.10, 0.06 }, { 0.22, 0.16, 0.10 }
        local IVORY, SOFT, GOLD, CREAM = { 0.92, 0.89, 0.82 }, { 0.70, 0.67, 0.60 }, { 0.93, 0.78, 0.50 }, { 0.96, 0.91, 0.82 }
        local function T(parent, txt0, size, kind, col, justify)
            local f = parent:CreateFontString(nil, "OVERLAY")
            if kind == "plex" then Art.RefFont(f, size) else Art.SetSerif(f, size, "", kind) end
            f:SetTextColor(col[1], col[2], col[3]); f:SetJustifyH(justify or "LEFT"); f:SetText(txt0 or "")
            return f
        end
        local function navyCard(x, y, w, h, title, icon)
            local f = CreateFrame("Frame", nil, child)
            f:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y); f:SetSize(w, h)
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(WHITE); bg:SetAllPoints(); bg:SetVertexColor(0.02, 0.05, 0.09, 0.94)
            Art.Border(f)
            if title then
                local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex(icon)); ic:SetSize(S(42), S(42)); ic:SetPoint("TOPLEFT", S(12), -S(8))
                local t = T(f, title, S(21), "caps", CREAM); t:SetPoint("LEFT", ic, "RIGHT", S(10), 0)
            end
            return f
        end
        local function parchCard(x, y, w, h)
            local f = CreateFrame("Frame", nil, child)
            f:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y); f:SetSize(w, h)
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex("about_page")); bg:SetAllPoints()
            return f
        end
        local function plankTitle(f, title, icon)
            local pl = f:CreateTexture(nil, "ARTWORK"); pl:SetTexture(Art.Tex("about_plank"))
            local t = T(f, title, S(19), "caps", CREAM); t:SetShadowOffset(1, -1); t:SetShadowColor(0, 0, 0, 0.9)
            pl:SetSize(math.ceil(t:GetStringWidth() or 300) + S(90), S(38)); pl:SetPoint("TOPLEFT", S(8), -S(6))
            local ic = f:CreateTexture(nil, "OVERLAY"); ic:SetTexture(Art.Tex(icon)); ic:SetSize(S(34), S(34)); ic:SetPoint("LEFT", pl, "LEFT", S(10), 0)
            t:SetPoint("LEFT", ic, "RIGHT", S(8), 0); t:SetDrawLayer("OVERLAY", 7)
        end
        local function tip(b, title, body)
            b:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
                if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end

        local open = 0
        for i = 1, #r.prizes do if #entries >= (EKO.RAFFLE_MIN_ENTRANTS[i] or 0) then open = i end end
        local meS = short(meName())
        local drawn = #(r.winners or {})
        local placesLeft = math.max(0, open - drawn)

        -- Who earned what: this week's clears per Outlaw (for the hover), and leadership who ran one (no ticket).
        local clearsOf, leaders = {}, {}
        do
            local okV, vc = pcall(EKO.VerifiedClears, EKO)
            for _, c in ipairs(okV and vc or {}) do
                for _, w in ipairs(c.who or {}) do
                    local k = short(w)
                    if k then
                        clearsOf[k] = clearsOf[k] or {}
                        table.insert(clearsOf[k], c)
                        if EKO:IsLeadershipName(k) then leaders[k] = true end
                    end
                end
            end
        end
        local inEntries = {}
        for _, e in ipairs(entries) do inEntries[short(e.name) or e.name] = true end
        local leaderRows = {}
        for k in pairs(leaders) do if not inEntries[k] then leaderRows[#leaderRows + 1] = k end end
        table.sort(leaderRows)

        -- The chance to win any place still to draw (the pool leaves out who already won this week).
        local pool = {}
        local wonNow = {}
        for _, w in ipairs(r.winners or {}) do if type(w) == "table" and w.name then wonNow[w.name] = true end end
        for _, e in ipairs(entries) do if not wonNow[e.name] then pool[#pool + 1] = e end end
        local okO, anyOdds = pcall(EKO.RaffleAnyPrizeOdds, EKO, pool, placesLeft)
        if not okO then anyOdds = {} end

        ---------------- the banner ----------------
        local BH = V(142)
        local ban = parchCard(0, 0, W, BH)
        local bi = ban:CreateTexture(nil, "ARTWORK"); bi:SetTexture(Art.Tex("rf_ic_banner")); bi:SetSize(S(40), S(40)); bi:SetPoint("TOPLEFT", S(10), -S(6))
        local t1 = T(ban, "THIS WEEK'S RAFFLE", S(19), "caps", INK); t1:SetPoint("TOPLEFT", S(64), -V(14))
        local t2 = T(ban, string.format("%d Entries  \226\128\162  %d Outlaws", total, #entries), S(25), "serifBold", INK)
        t2:SetPoint("TOPLEFT", t1, "BOTTOMLEFT", 0, -V(4))
        -- When the draw is, in Eastern time and the player's own, with a countdown.
        local drawAt, zone = EKO:NextDrawAt()
        local localTxt = date("%I:%M %p", drawAt):gsub("^0", "")
        local own = (localTxt ~= "8:30 PM") and ("  (" .. date("%a ", drawAt) .. localTxt .. " for you)") or ""
        local t3 = T(ban, "Draw Sunday 8:30 PM " .. zone .. ", in " .. EKO.Until(drawAt) .. own, S(14), "plex", INKS)
        t3:SetPoint("TOPLEFT", t2, "BOTTOMLEFT", 0, -V(4)); t3:SetWidth(S(320)); t3:SetWordWrap(false)
        -- The pot of the places open, and what the next one needs.
        local pot = 0
        for i = 1, open do pot = pot + (r.prizes[i] or 0) end
        local nxt, more = EKO:RaffleNextUnlock(#entries)
        local t4 = T(ban, "Payout: " .. prizeText(pot) .. ((nxt and r.prizes[nxt]) and string.format("  \226\128\162  %d more to open %s (%s)", more,
            PLACE_WORD[nxt] or (nxt .. "th"), prizeText(r.prizes[nxt])) or "  \226\128\162  every place open"), S(14), "plex", INKS)
        t4:SetPoint("TOPLEFT", t3, "BOTTOMLEFT", 0, -V(3)); t4:SetWidth(S(320)); t4:SetWordWrap(false)
        if nxt then
            local need = EKO.RAFFLE_MIN_ENTRANTS[nxt] or 1
            local pbg = ban:CreateTexture(nil, "ARTWORK"); pbg:SetTexture(WHITE); pbg:SetVertexColor(0.35, 0.24, 0.12, 0.35)
            pbg:SetSize(S(300), math.max(4, V(6))); pbg:SetPoint("TOPLEFT", t4, "BOTTOMLEFT", 0, -V(4))
            local pf = ban:CreateTexture(nil, "ARTWORK", nil, 1); pf:SetTexture(WHITE); pf:SetVertexColor(0.55, 0.30, 0.08, 0.95)
            pf:SetSize(math.max(1, math.floor(S(300) * math.min(1, #entries / need))), math.max(4, V(6))); pf:SetPoint("LEFT", pbg, "LEFT", 0, 0)
        end
        local function vrule(x)
            local l = ban:CreateTexture(nil, "ARTWORK"); l:SetTexture(WHITE); l:SetVertexColor(0.45, 0.32, 0.18, 0.8); l:SetWidth(2)
            l:SetPoint("TOPLEFT", x, -V(22)); l:SetPoint("BOTTOMLEFT", x, V(22))
        end
        vrule(S(380)); vrule(S(1036))
        -- the prize ladder: places with the same prize share a column (4th-5th 2g)
        local cols = {}
        for i, g in ipairs(r.prizes) do
            local last = cols[#cols]
            if last and last.g == g and (EKO.RAFFLE_MIN_ENTRANTS[i] or 0) == (EKO.RAFFLE_MIN_ENTRANTS[last.from] or 0) then last.to = i
            else cols[#cols + 1] = { from = i, to = i, g = g } end
        end
        local lx1, lx2 = S(400), S(1016)
        local lt = T(ban, "PRIZE LADDER", S(16), "caps", INK, "CENTER"); lt:SetPoint("TOP", ban, "TOPLEFT", math.floor((lx1 + lx2) / 2), -V(14))
        local lr = ban:CreateTexture(nil, "ARTWORK"); lr:SetTexture(WHITE); lr:SetVertexColor(0.45, 0.32, 0.18, 0.8); lr:SetHeight(2)
        lr:SetPoint("TOPLEFT", lx1 + S(20), -V(38)); lr:SetPoint("TOPRIGHT", ban, "TOPLEFT", lx2 - S(20), -V(38))
        local cw = math.floor((lx2 - lx1) / math.max(1, #cols))
        for k, c in ipairs(cols) do
            local x = lx1 + (k - 1) * cw
            local place = c.from == c.to and (PLACE_WORD[c.from] or c.from .. "th") or ((PLACE_WORD[c.from] or c.from) .. "\226\128\147" .. (PLACE_WORD[c.to] or c.to))
            local pl = T(ban, place, S(18), "serifBold", INK, "CENTER"); pl:SetPoint("TOP", ban, "TOPLEFT", x + cw / 2, -V(48)); pl:SetWidth(cw)
            local pv = T(ban, prizeText(c.g), S(25), "serifBold", INK, "CENTER"); pv:SetPoint("TOP", pl, "BOTTOM", 0, -V(2))
            local locked = #entries < (EKO.RAFFLE_MIN_ENTRANTS[c.from] or 0)
            if locked then pl:SetAlpha(0.45); pv:SetAlpha(0.45) end
            local coin = ban:CreateTexture(nil, "ARTWORK"); coin:SetTexture(Art.Tex("rf_coins")); coin:SetSize(S(54), S(27))
            coin:SetPoint("TOP", pv, "BOTTOM", 0, -V(2)); if locked then coin:SetAlpha(0.45) end
            if k > 1 then
                local sep = ban:CreateTexture(nil, "ARTWORK"); sep:SetTexture(WHITE); sep:SetVertexColor(0.45, 0.32, 0.18, 0.5); sep:SetWidth(1)
                sep:SetPoint("TOPLEFT", x, -V(50)); sep:SetPoint("BOTTOMLEFT", x, V(20))
            end
            if locked then
                local hit = CreateFrame("Frame", nil, ban); hit:SetPoint("TOPLEFT", x, -V(44)); hit:SetSize(cw, BH - V(60)); hit:EnableMouse(true)
                local need = EKO.RAFFLE_MIN_ENTRANTS[c.from] or 0
                tip(hit, place .. " is not drawn yet", string.format("Opens at %d+ Outlaws entered (%d more).", need, math.max(0, need - #entries)))
            end
        end
        -- the short rules, with the full text a click away
        local rx = S(1056)
        local rt = T(ban, "THE RAFFLE WORKS", S(16), "caps", INK); rt:SetPoint("TOPLEFT", rx, -V(26))
        local tiersTxt = {}
        do
            local seen = {}
            for i = 1, #r.prizes do
                local need = EKO.RAFFLE_MIN_ENTRANTS[i] or 0
                if need > 0 and not seen[need] then seen[need] = true; tiersTxt[#tiersTxt + 1] = tostring(need) end
            end
        end
        local rbody = T(ban, "Each Bounty Board clear with 3+ Outlaws is one entry.\nDrawn one at a time with /roll. Places 4\226\128\14710 open at "
            .. (#tiersTxt > 0 and (table.concat(tiersTxt, ", "):gsub(", (%d+)$", " & %1") .. "+ Outlaws.") or "any count."), S(14), "plex", INKS)
        rbody:SetPoint("TOPLEFT", rt, "BOTTOMLEFT", 0, -V(6)); rbody:SetWidth(S(430)); rbody:SetWordWrap(true)
        local vf = CreateFrame("Button", nil, ban); vf:SetSize(S(170), S(22)); vf:SetPoint("TOPLEFT", rbody, "BOTTOMLEFT", 0, -V(6))
        local vft = T(vf, "|cff5a2a10View Full Rules  v|r", S(16), "serifBold", INK); vft:SetPoint("LEFT")
        local ul = vf:CreateTexture(nil, "ARTWORK"); ul:SetTexture(WHITE); ul:SetVertexColor(0.35, 0.17, 0.06, 0.9); ul:SetHeight(1)
        ul:SetPoint("TOPLEFT", vft, "BOTTOMLEFT", 0, -1); ul:SetPoint("TOPRIGHT", vft, "BOTTOMRIGHT", 0, -1)
        vf:SetScript("OnClick", function()
            EKO:TextPopup("Raffle rules", "The rules as they stand now, with today's prizes and thresholds.", EKO:RaffleRulesText(), function() end)
        end)
        local q = ban:CreateTexture(nil, "ARTWORK"); q:SetTexture(Art.Tex("rf_quill")); q:SetSize(S(74), BH - V(12)); q:SetPoint("TOPRIGHT", -S(14), -V(6))

        ---------------- row 2: entries, controls and info ----------------
        local y2, h2 = BH + V(14), V(380)
        local EW = S(1000)
        local ent = navyCard(0, y2, EW, h2, "ENTRIES", "rf_ic_entries")
        local cx1, cx2, cx3 = S(60), S(560), S(780)
        local h1 = T(ent, "Outlaw", S(16), "plex", GOLD); h1:SetPoint("TOPLEFT", cx1, -V(60))
        local h2t = T(ent, "Entries", S(16), "plex", GOLD, "CENTER"); h2t:SetPoint("TOP", ent, "TOPLEFT", cx2 + S(40), -V(60))
        local h3 = T(ent, placesLeft > 0 and "Prize chance" or "Odds", S(16), "plex", GOLD, "CENTER"); h3:SetPoint("TOP", ent, "TOPLEFT", cx3 + S(40), -V(60))
        do
            local hh = CreateFrame("Frame", nil, ent); hh:SetPoint("CENTER", h3, "CENTER"); hh:SetSize(S(160), S(22)); hh:EnableMouse(true)
            tip(hh, "Prize chance", string.format("The chance of winning any of the %d place%s still to draw this week. Each place is one ticket-weighted roll, and a winner leaves the draw, so more tickets means better odds.", placesLeft, placesLeft == 1 and "" or "s"))
        end
        -- Every row: the counted Outlaws (most entries first, then by name), then leadership who ran a clear (no ticket).
        local rows = {}
        for _, e in ipairs(entries) do rows[#rows + 1] = { e = e } end
        for _, k in ipairs(leaderRows) do rows[#rows + 1] = { lead = k } end
        local youMissing = not inEntries[meS] and not leaders[meS] and not EKO:IsLeadershipName(meS)
        local rowH = math.max(20, V(30))
        local top0 = V(86)
        local footH = V(26) + (youMissing and V(22) or 0)
        local fit = math.max(1, math.floor((h2 - top0 - V(12) - footH) / rowH))
        if entryOffset > math.max(0, #rows - fit) then entryOffset = math.max(0, #rows - fit) end
        local classes = classMap()
        if #rows == 0 then
            local e = T(ent, isOfficer and "No entries yet. Clears logged this week show up here, or use Edit entries." or "No entries yet this week.", S(16), "plex", SOFT)
            e:SetPoint("TOPLEFT", cx1, -top0 - V(6))
        end
        local function clearsText(k)
            local out = {}
            for _, c in ipairs(clearsOf[k] or {}) do
                local how = (c.src == "log" and "logged by OutlawOS") or (c.src == "typed" and "typed in by an officer") or (c.src == "sheet" and "from the tracker") or "counted"
                out[#out + 1] = c.d .. "  \194\183  " .. how .. ((tonumber(c.at) and c.at > 1e9) and (", " .. date("%a %b %d", c.at)) or "")
            end
            return out
        end
        for k = 1, math.min(fit, #rows - entryOffset) do
            local row = rows[entryOffset + k]
            local yy = top0 + (k - 1) * rowH
            if k > 1 then
                local ln = ent:CreateTexture(nil, "ARTWORK"); ln:SetTexture(WHITE); ln:SetVertexColor(0.45, 0.38, 0.26, 0.35); ln:SetHeight(1)
                ln:SetPoint("TOPLEFT", S(20), -yy); ln:SetPoint("TOPRIGHT", -S(40), -yy)
            end
            local nmKey = row.e and (short(row.e.name) or row.e.name) or row.lead
            local isMe = nmKey == meS
            if isMe then
                local hlr = ent:CreateTexture(nil, "BORDER"); hlr:SetTexture(WHITE); hlr:SetVertexColor(0.55, 0.40, 0.14, 0.35)
                hlr:SetPoint("TOPLEFT", S(16), -(yy + 1)); hlr:SetPoint("TOPRIGHT", ent, "TOPRIGHT", -S(36), -(yy + 1)); hlr:SetHeight(rowH - 2)
            end
            local cls = classes[nmKey] or (row.e and classes[row.e.name])
            local coords = cls and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
            if coords then
                local ic = ent:CreateTexture(nil, "ARTWORK"); ic:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                ic:SetTexCoord(coords[1], coords[2], coords[3], coords[4]); ic:SetSize(rowH - V(8), rowH - V(8))
                ic:SetPoint("TOPLEFT", S(22), -(yy + V(4)))
                if row.lead then ic:SetAlpha(0.45) end
            end
            local col = row.lead and SOFT or (isMe and GOLD or IVORY)
            local nm = T(ent, (row.e and row.e.name or row.lead) .. (isMe and "  (you)" or "") .. (wonNow[row.e and row.e.name or ""] and "  |cff66dd66won|r" or ""), S(18), "plex", col)
            nm:SetPoint("TOPLEFT", cx1, -(yy + V(6))); nm:SetWidth(S(470)); nm:SetWordWrap(false)
            local en = T(ent, row.e and tostring(row.e.n) or "\226\128\148", S(18), "plex", col, "CENTER"); en:SetPoint("TOP", ent, "TOPLEFT", cx2 + S(40), -(yy + V(6)))
            local oddsTxt
            if row.lead then oddsTxt = "no ticket (leadership)"
            elseif wonNow[row.e.name] then oddsTxt = "\226\128\148"
            elseif placesLeft > 0 then oddsTxt = string.format("%.0f%%", (anyOdds[row.e.name] or 0) * 100)
            else oddsTxt = string.format("%.1f%%", total > 0 and row.e.n / total * 100 or 0) end
            local od = T(ent, oddsTxt, S(row.lead and 14 or 18), "plex", col, "CENTER")
            od:SetPoint("TOP", ent, "TOPLEFT", cx3 + S(40), -(yy + V(row.lead and 8 or 6)))
            -- Hover: the clears behind the tickets.
            local hit = CreateFrame("Frame", nil, ent); hit:SetPoint("TOPLEFT", S(16), -yy); hit:SetSize(EW - S(56), rowH); hit:EnableMouse(true)
            local lines = clearsText(nmKey)
            local body
            if row.lead then
                body = "Leadership can run bounties and count toward the 3 Outlaws, but gets no ticket.\n\n" .. (#lines > 0 and table.concat(lines, "\n") or "")
            else
                local first = (placesLeft > 0 and total > 0) and string.format("1st place: %.1f%%  \194\183  any prize: %.0f%%\n\n", row.e.n / total * 100, (anyOdds[row.e.name] or 0) * 100) or ""
                body = first .. (#lines > 0 and table.concat(lines, "\n") or "Counted from this week's clears.")
            end
            tip(hit, (row.e and row.e.name or row.lead) .. (row.e and string.format("  \194\183  %d entr%s", row.e.n, row.e.n == 1 and "y" or "ies") or ""), body)
        end
        if #rows > fit then
            local tr = ent:CreateTexture(nil, "ARTWORK"); tr:SetTexture(WHITE); tr:SetVertexColor(0.30, 0.24, 0.14, 0.8); tr:SetWidth(S(6))
            tr:SetPoint("TOPRIGHT", -S(18), -top0); tr:SetPoint("BOTTOMRIGHT", -S(18), V(14) + footH)
            local span = (h2 - top0 - V(14) - footH)
            local th = math.max(V(24), math.floor(span * fit / #rows))
            local ty = math.floor((span - th) * entryOffset / math.max(1, #rows - fit))
            local thumb = ent:CreateTexture(nil, "OVERLAY"); thumb:SetTexture(WHITE); thumb:SetVertexColor(0.85, 0.66, 0.36, 1); thumb:SetSize(S(6), th)
            thumb:SetPoint("TOPRIGHT", -S(18), -(top0 + ty))
            ent:EnableMouseWheel(true)
            ent:SetScript("OnMouseWheel", function(_, delta)
                entryOffset = math.max(0, math.min(#rows - fit, entryOffset - delta * 3))
                refresh()
            end)
        end
        -- Under the list: your own place when you have none, and where a missing clear comes from.
        local fy = V(12)
        local hintF = T(ent, "Missing a clear? Ones in the tracker count here once an officer pastes them (Wanted > Verified Clears).", S(13), "plex", SOFT)
        hintF:SetPoint("BOTTOMLEFT", S(22), fy); hintF:SetWidth(EW - S(60)); hintF:SetWordWrap(false)
        if youMissing then
            local yf = T(ent, "|cfffacc6bYou have no entries yet.|r Clear a dungeon on this week's Bounty Board with 3+ Outlaws to get one.", S(15), "plex", IVORY)
            yf:SetPoint("BOTTOMLEFT", hintF, "TOPLEFT", 0, V(6)); yf:SetWidth(EW - S(60)); yf:SetWordWrap(false)
        end

        local CX = EW + S(16)
        local ctl = navyCard(CX, y2, W - CX, h2, isOfficer and "RAFFLE CONTROLS" or "RAFFLE INFO", "rf_ic_controls")
        local BW = S(232)
        local infoX = isOfficer and (S(18) + BW + S(12)) or S(16)
        if isOfficer then
            local nextPlace = drawn + 1
            local drawLabel = nextPlace > #r.prizes and "All places drawn"
                or (nextPlace > open and string.format("%s not open yet", PLACE_WORD[nextPlace] or (nextPlace .. "th")))
                or string.format("Draw %s (%s)", PLACE_WORD[nextPlace] or (nextPlace .. "th"), prizeText(r.prizes[nextPlace] or 0))
            local defs = {
                { drawLabel, "rf_ic_draw", "rf_btn_gold", function() EKO:DrawRaffle() end, "Draw the next place",
                    "Does one /roll over every ticket still in the draw. The winner pops up on everyone's screen with OutlawOS.", nextPlace > #r.prizes },
                { "Edit entries", "rf_ic_edit", "rf_btn_dark", function() EKO:EditRaffleEntries() end,
                    "Edit entries", "Type in the entries by hand for this week. Saving resets the winners. Clear the box to go back to the counted ones." },
                { "Edit prizes", "rf_ic_prizes", "rf_btn_dark", function() EKO:EditRafflePrizes() end, "Edit prizes", "Set the gold paid for each place." },
                { "Copy rules", "rf_ic_rules", "rf_btn_dark", function()
                    EKO:TextPopup("Raffle rules", "The rules as they stand now, with today's prizes and thresholds. Copy it (Ctrl+C) and paste it where the rules live.", EKO:RaffleRulesText(), function() end)
                  end, "Copy rules", "The raffle rules written from the live prizes and thresholds." },
                { "Announce winners", "rf_ic_announce", "rf_btn_dark", function()
                    local a = EKO:RaffleAnnouncement()
                    if not a then GuildOS:Print("Draw a winner first.") return end
                    EKO:TextPopup("Announce winners", "Check the announcement, change it if you like, then Save to put it in guild chat (press Enter there to send).", a,
                        function(t) t = strtrim((t or ""):gsub("\n", " ")); if t ~= "" then ChatFrame_OpenChat("/g " .. t) end end)
                  end, "Announce winners", "Shows the winners and prizes to check first, then puts the line in guild chat." },
                { "History & roll log", "rf_ic_count", "rf_btn_dark", function() EKO:ShowRaffleHistory() end,
                    "History & roll log", "This week's rolls (who rolled, the number, when) and the last weeks' winners, with payments." },
                { "Reset winners", "rf_ic_reset", "rf_btn_red", nil, "Reset winners", "Clears every winner so you can draw from 1st place again. Click twice to confirm." },
            }
            local nB = #defs
            local bh = math.max(22, math.floor((h2 - V(70)) / nB) - V(6))
            for i, df in ipairs(defs) do
                local b = CreateFrame("Button", nil, ctl); b:SetSize(BW, bh)
                b:SetPoint("TOPLEFT", S(18), -(V(62) + (i - 1) * (bh + V(6))))
                local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex(df[3])); bg:SetAllPoints()
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetAllPoints(); hl:SetVertexColor(1, 1, 1, 0.07)
                local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex(df[2])); ic:SetSize(bh - V(10), bh - V(10)); ic:SetPoint("LEFT", S(12), 0)
                local col = df[3] == "rf_btn_red" and { 0.95, 0.42, 0.36 } or (df[3] == "rf_btn_gold" and { 1.00, 0.93, 0.74 } or CREAM)
                local lb = T(b, df[1], S(15), "serifBold", col, "CENTER"); lb:SetPoint("CENTER", S(16), 0); lb:SetWidth(BW - bh - S(4)); lb:SetWordWrap(false)
                lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 1)
                b.label = lb
                tip(b, df[5], df[6])
                if df[7] then b:Disable(); b:SetAlpha(0.6) end
                if df[4] then b:SetScript("OnClick", df[4])
                else
                    b:SetScript("OnClick", function()
                        if not armedReset then
                            armedReset = true; lb:SetText("Click again")
                            C_Timer.After(3, function() armedReset = false; if lb then lb:SetText("Reset winners") end end)
                            return
                        end
                        armedReset = false
                        EKO:SaveRaffle({ winners = {} }, { "paid", "rolls", "drawnAt", "winWeek" })
                    end)
                end
            end
        end
        -- Raffle Info: the draw time, the places open, the winners (paid or not), your odds, the Raid of the Month
        local info = CreateFrame("Frame", nil, ctl)
        info:SetPoint("TOPLEFT", infoX, isOfficer and -V(62) or -V(60)); info:SetPoint("BOTTOMRIGHT", -S(14), V(14))
        local infoW = (W - CX) - infoX - S(14)
        local infoH = h2 - (isOfficer and V(62) or V(60)) - V(14)
        if isOfficer then
            local ib = info:CreateTexture(nil, "BACKGROUND"); ib:SetTexture(WHITE); ib:SetAllPoints(); ib:SetVertexColor(0.03, 0.06, 0.11, 0.9)
            Art.Border(info)
            local ii = info:CreateTexture(nil, "ARTWORK"); ii:SetTexture(Art.Tex("rf_ic_info")); ii:SetSize(S(30), S(30)); ii:SetPoint("TOPLEFT", S(10), -V(8))
            local it = T(info, "RAFFLE INFO", S(17), "caps", CREAM); it:SetPoint("LEFT", ii, "RIGHT", S(6), 0)
        end
        if drawn == 0 then
            local dice = info:CreateTexture(nil, "ARTWORK"); dice:SetTexture(Art.Tex("rf_dice")); dice:SetSize(S(150), S(75)); dice:SetPoint("BOTTOMRIGHT", -S(4), V(4)); dice:SetAlpha(0.5)
        end
        local iy = isOfficer and V(46) or V(4)
        local LW = infoW - S(30)
        local function infoLine(txt0, size, col, w)
            local f = T(info, txt0, size, "serif", col); f:SetPoint("TOPLEFT", S(14), -iy); f:SetWidth(w or LW); f:SetWordWrap(w == nil)
            iy = iy + math.ceil(f:GetStringHeight() or size) + V(3)
            return f
        end
        infoLine("Next draw: |cffece3cfSunday 8:30 PM " .. zone .. "|r", S(16), CREAM)
        infoLine("in " .. EKO.Until(drawAt) .. (own ~= "" and (" \194\183" .. own:gsub("^%s*%(", " "):gsub("%)$", "")) or ""), S(14), SOFT)
        infoLine("Open places: |cffece3cf" .. (open > 0 and ("1st \226\128\147 " .. (PLACE_WORD[open] or open .. "th")) or "none yet") .. "|r", S(16), CREAM)
        local rom = EKO:RaidOfMonth()
        local romF = infoLine("Raid of the Month: |cffece3cf" .. (rom and rom.raid or "not set") .. "|r" .. (rom and (rom.cleared and "  |cff66dd66cleared|r" or "  |cff8f8a80not cleared yet|r") or ""), S(14), CREAM)
        do
            local rh0 = CreateFrame("Button", nil, info); rh0:SetAllPoints(romF)
            tip(rh0, "Raid of the Month", (rom and ("This month: " .. rom.raid .. ". ") or "") .. "A full clear of it earns 1 raffle ticket (an officer adds it with Edit entries)." .. (isOfficer and "\n\n|cff9a9a9aClick to set the raid, or mark it cleared.|r" or ""))
            if isOfficer then
                rh0:SetScript("OnClick", function()
                    EKO:TextPopup("Raid of the Month", "This month's raid. Add  cleared  at the end once it has been fully cleared, e.g.  Onyxia cleared", rom and (rom.raid .. (rom.cleared and " cleared" or "")) or "",
                        function(t)
                            t = strtrim(t or "")
                            local raid, done = t:match("^(.-)%s+[Cc]leared$")
                            EKO:SetRaidOfMonth(raid or t, raid ~= nil)
                        end)
                end)
            end
        end
        local mine
        for _, e in ipairs(entries) do if short(e.name) == meS then mine = e break end end
        if mine then
            infoLine(string.format("You: %d entr%s%s", mine.n, mine.n == 1 and "y" or "ies",
                placesLeft > 0 and string.format(", %.0f%% for a prize", (anyOdds[mine.name] or 0) * 100) or ""), S(15), GOLD)
        end
        iy = iy + V(4)
        local showList, label = r.winners or {}, "Winners this week:"
        if #showList == 0 and r.last and r.last.winners and #r.last.winners > 0 then
            showList, label = {}, nil   -- last week's draw lives in Past Winners below
        end
        if #showList > 0 then
            infoLine(label, S(16), CREAM)
            local lineH = math.max(16, V(20))
            local room = math.max(1, math.floor((infoH - iy - V(6)) / lineH))
            for i, wn in ipairs(showList) do
                if i > room then
                    local mf = T(info, string.format("+%d more  (History & roll log)", #showList - i + 1), S(13), "plex", SOFT)
                    mf:SetPoint("TOPLEFT", S(14), -iy)
                    break
                end
                local pd = r.paid and r.paid[tostring(i)]
                local f = T(info, string.format("%s  %s  (%s)", PLACE_WORD[i] or i .. "th", wn.name or "?", prizeText(wn.prize or 0)), S(14), "serif", GOLD)
                f:SetPoint("TOPLEFT", S(14), -iy); f:SetWidth(LW - (isOfficer and S(96) or S(40))); f:SetWordWrap(false)
                if not isOfficer and pd then
                    local pt0 = T(info, "|cff66dd66paid|r", S(13), "plex", IVORY); pt0:SetPoint("TOPRIGHT", info, "TOPRIGHT", -S(14), -iy)
                end
                if isOfficer then
                    local place = i
                    local pdB = CreateFrame("Button", nil, info); pdB:SetSize(S(40), lineH); pdB:SetPoint("TOPRIGHT", info, "TOPRIGHT", -S(10), -(iy - V(1)))
                    local pdT = T(pdB, pd and "|cff66dd66Paid|r" or "|cffd0b070Unpaid|r", S(13), "plex", IVORY); pdT:SetPoint("CENTER")
                    pdB:SetScript("OnClick", function() EKO:SetRafflePaid(place, not pd) end)
                    tip(pdB, pd and "Marked paid" or "Not paid yet", pd and ("Paid" .. (type(pd) == "string" and (" (marked by " .. pd .. ")") or "") .. ". Click to undo.") or "Click once the prize is mailed or traded.")
                    local rd = CreateFrame("Button", nil, info); rd:SetSize(S(50), lineH); rd:SetPoint("RIGHT", pdB, "LEFT", -S(2), 0)
                    local rdt = T(rd, "|cff9fb6ffRedraw|r", S(13), "plex", IVORY); rdt:SetPoint("CENTER")
                    local armedRd = false
                    rd:SetScript("OnClick", function()
                        if not armedRd then
                            armedRd = true; rdt:SetText("|cffff8a6aSure?|r")
                            C_Timer.After(3, function() armedRd = false; if rdt then rdt:SetText("|cff9fb6ffRedraw|r") end end)
                            return
                        end
                        armedRd = false
                        EKO:DrawRaffle(place)
                    end)
                    tip(rd, "Redraw " .. (PLACE_WORD[i] or i .. "th"), "Rolls this place again, for a winner who is not there to collect. Click twice.")
                end
                iy = iy + lineH
            end
        end

        ---------------- row 3: how it works (one box), and past winners ----------------
        local y3, h3 = y2 + h2 + V(14), V(162)
        local earn = parchCard(0, y3, EW, h3)
        plankTitle(earn, "HOW THE RAFFLE WORKS", "rf_ic_ticket")
        local leftB = {
            "A clear on this week's Bounty Board with 3+ Outlaws = 1 ticket.",
            "No cap: run it twice, get 2. A full party of 5 doubles Bounty Points, not tickets.",
            "A Raid of the Month full clear also earns 1 ticket.",
            "Leadership can run bounties; their tickets are skipped.",
        }
        local rightB = {
            "Counted three ways: logged by OutlawOS, typed in",
            "on the Wanted page, or pasted from the tracker.",
            "Per dungeon, your highest count is used.",
            "An alt's clears go to its main's tickets.",
            "Tickets reset Monday with the new board.",
        }
        local by = V(54)
        for _, ln in ipairs(leftB) do
            local f = T(earn, "\226\128\162  " .. ln, S(14), "plex", INKS); f:SetPoint("TOPLEFT", S(40), -by); f:SetWidth(S(560)); f:SetWordWrap(false)
            by = by + V(24)
        end
        local ry = V(52)
        for i, ln in ipairs(rightB) do
            local f = T(earn, (i == 2 and "    " or "\226\128\162  ") .. ln, S(14), "plex", INKS); f:SetPoint("TOPLEFT", S(620), -ry); f:SetWidth(S(360)); f:SetWordWrap(false)
            ry = ry + V(20)
        end
        local mid = earn:CreateTexture(nil, "ARTWORK"); mid:SetTexture(WHITE); mid:SetVertexColor(0.45, 0.32, 0.18, 0.6); mid:SetWidth(1)
        mid:SetPoint("TOPLEFT", S(606), -V(52)); mid:SetPoint("BOTTOMLEFT", S(606), V(20))

        local past = parchCard(CX, y3, W - CX, h3)
        plankTitle(past, "PAST WINNERS", "rf_ic_count")
        local last = r.history and r.history[1]
        local py = V(52)
        if last and last.winners and #last.winners > 0 then
            local head = T(past, (tonumber(last.drawnAt) and ("Drawn " .. date("%a %b %d", last.drawnAt)) or "Last draw") .. ":", S(14), "serifBold", INK)
            head:SetPoint("TOPLEFT", S(30), -py); py = py + V(20)
            local half = math.ceil(math.min(#last.winners, 8) / 2)
            for i = 1, math.min(#last.winners, 8) do
                local w = last.winners[i]
                local colX = (i <= half) and S(30) or S(30) + math.floor((W - CX - S(60)) / 2)
                local rowY = py + ((i <= half) and (i - 1) or (i - half - 1)) * V(19)
                local pd = last.paid and last.paid[tostring(i)]
                local f = T(past, string.format("%s %s (%s)%s", PLACE_WORD[i] or i .. "th", w.name or "?", prizeText(w.prize or 0), pd and "  paid" or ""), S(13), "plex", INKS)
                f:SetPoint("TOPLEFT", colX, -rowY); f:SetWidth(math.floor((W - CX - S(70)) / 2)); f:SetWordWrap(false)
            end
        else
            local f = T(past, "Last week's winners show here after the first draw kept by this version.", S(14), "plex", INKS)
            f:SetPoint("TOPLEFT", S(30), -py); f:SetWidth(W - CX - S(60)); f:SetWordWrap(true)
        end
        local hb = CreateFrame("Button", nil, past); hb:SetSize(S(170), S(24)); hb:SetPoint("BOTTOMRIGHT", -S(24), V(14))
        local hbt = T(hb, "|cff5a2a10View all & roll log  v|r", S(15), "serifBold", INK); hbt:SetPoint("RIGHT")
        hb:SetScript("OnClick", function() EKO:ShowRaffleHistory() end)
        child:SetHeight(y3 + h3 + V(6))
    end

    refresh = function()
        if not EKO:DB() then return end
        if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return refreshArt() end
        clear(child)
        local width = math.max(400, (child:GetWidth() or 0) > 1 and child:GetWidth() or 760)
        local r = EKO:Raffle()
        local entries, total = EKO:ParseRaffle(r.text)
        local y = 0
        local hdr = sectionAt(child, string.format("SUNDAY RAFFLE  ·  %d entries from %d Outlaws", total, #entries), y, true)
        y = y + 22
        if GuildOS:IsOfficer() then
            local x = 0
            local function tip(b, title, body)
                b:HookScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(title, 1, 0.82, 0.2)
                    GameTooltip:AddLine(body, 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                b:HookScript("OnLeave", function() GameTooltip:Hide() end)
            end
            local function hb(label, w, fn, variant, title, body)
                local b = btn(child, label, w, fn)
                if variant then GuildOS.UI:SetButtonVariant(b, variant) end
                b:SetHeight(24)
                -- Themes draw labels wider than the set width (Forever does), so a button takes
                -- the label's real width when that is more, and the next one starts after it.
                if b.label and b.label.GetStringWidth then
                    local need = math.ceil(b.label:GetStringWidth()) + 28
                    if need > w then w = need; b:SetWidth(w) end
                end
                b:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
                x = x + w + 8
                tip(b, title, body)
                return b
            end
            -- The main action first: it says which place it will draw and what that place pays.
            local nextPlace = #(r.winners or {}) + 1
            local drawLabel
            if nextPlace > #r.prizes then drawLabel = "All places drawn"
            else drawLabel = string.format("Draw %s place  (%s)", PLACE_WORD[nextPlace] or (nextPlace .. "th"), prizeText(r.prizes[nextPlace] or 0)) end
            local drawBtn = hb(drawLabel, 190, function() EKO:DrawRaffle() end, "primary", "Draw the next place",
                "Does one /roll over every ticket still in the draw. The winner pops up on everyone's screen with OutlawOS and is saved to the winners list below.")
            if nextPlace > #r.prizes then drawBtn:Disable() end
            hb("Edit entries", 90, function() EKO:EditRaffleEntries() end, nil, "Edit entries",
                "Type in the entries by hand for this week. Saving resets the winners. Clear the box to go back to the counted ones.")
            hb("Edit prizes", 90, function() EKO:EditRafflePrizes() end, nil, "Edit prizes", "Set the gold paid for each place.")
            hb("Copy rules", 90, function()
                EKO:TextPopup("Raffle rules", "The rules as they stand now, with today's prizes and thresholds. Copy it (Ctrl+C) and paste it where the rules live.",
                    EKO:RaffleRulesText(), function() end)
            end, nil, "Copy rules", "Shows the raffle rules written from the live prizes and thresholds, so the sheet and Discord never go out of date.")
            hb("Announce winners", 120, function()
                local a = EKO:RaffleAnnouncement()
                if a then ChatFrame_OpenChat("/g " .. a) else GuildOS:Print("Draw a winner first.") end
            end, nil, "Announce winners", "Opens guild chat with the winners and prizes typed in, ready to send.")
            local armed
            local rb
            rb = hb("Reset winners", 100, function()
                if not armed then
                    armed = true
                    rb.label:SetText("Click again")
                    C_Timer.After(3, function() armed = false; if rb.label then rb.label:SetText("Reset winners") end end)
                    return
                end
                armed = false
                EKO:SaveRaffle({ winners = {} }, { "paid", "rolls", "drawnAt", "winWeek" })
            end, "danger", "Reset winners", "Clears every winner so you can draw from 1st place again. Click twice to confirm.")
        end
        if GuildOS:IsOfficer() then y = y + 32 end
        local prizes = r.prizes
        local places = PLACE_WORD
        local pp = {}
        for i, g in ipairs(prizes) do pp[#pp + 1] = (places[i] or i .. "th") .. " " .. prizeText(g) end
        txt(child, "Prizes: " .. GOLDC .. table.concat(pp, ",  ") .. "|r", 0, y, width, 13)
        y = y + 24
        -- How it works, for everyone: where entries come from, how the roll is weighted, which places are open.
        do
            local mine
            for _, e in ipairs(entries) do if short(e.name) == short(meName()) then mine = e break end end
            local open = 0
            for i = 1, #prizes do if #entries >= (EKO.RAFFLE_MIN_ENTRANTS[i] or 0) then open = i end end
            local tiers, last = {}, nil
            for i = 1, #prizes do
                local need = EKO.RAFFLE_MIN_ENTRANTS[i] or 0
                if need > 0 then
                    if last and last.need == need then last.to = i
                    else last = { need = need, from = i, to = i }; tiers[#tiers + 1] = last end
                end
            end
            local tparts = {}
            for _, t in ipairs(tiers) do
                local lbl = t.from == t.to and (places[t.from] or t.from .. "th") or ((places[t.from] or t.from .. "th") .. " to " .. (places[t.to] or t.to .. "th"))
                tparts[#tparts + 1] = string.format("%s needs %d+ Outlaws entered", lbl, t.need)
            end
            sectionAt(child, "HOW THE RAFFLE WORKS", y); y = y + 24
            local lines = {
                GOLDC .. "Getting entries:|r  every Bounty Board dungeon clear you do this week with 3 or more Outlaws in the group earns you 1 entry. More clears, more entries.",
                GOLDC .. "The draw:|r  every Sunday after the Bounty Board closes, an officer does one /roll across every entry. Each entry is its own number, so 6 entries is 6 times the chance of 1 entry.",
                GOLDC .. "Places:|r  drawn one at a time, 1st first. A winner comes out of the draw, so nobody wins twice in one week. " .. (#tparts > 0 and (table.concat(tparts, "; ") .. ".") or ""),
                GOLDC .. "Right now:|r  " .. string.format("%d Outlaws entered, so places up to %s are open.", #entries, open > 0 and (places[open] or open .. "th") or "none"),
                GOLDC .. "Leadership:|r  officers, Co-GM, GM and Raid Marshals can enter clears but are skipped in the draw.",
                GOLDC .. "Watching it:|r  each draw pops up on everyone's screen who is online with OutlawOS, with the place, the winner, the prize and the roll.",
            }
            if mine then
                table.insert(lines, 1, GOLDC .. "You:|r  " .. string.format("%d entr%s, %.1f%% chance for each place drawn while you are still in.", mine.n, mine.n == 1 and "y" or "ies", total > 0 and mine.n / total * 100 or 0))
            end
            for _, ln in ipairs(lines) do
                local fs = txt(child, ln, 8, y, width - 16, 12, C.textSoft)
                y = y + math.ceil(fs:GetStringHeight() or 14) + 6
            end
            y = y + 8
        end
        if r.winners and #r.winners > 0 then
            sectionAt(child, "WINNERS", y); y = y + 24
            for i, w in ipairs(r.winners) do
                local row = newRow(child, y, i, 26)
                cell(row, GOLDC .. (places[i] or i .. "th") .. "|r", 8, 50)
                cell(row, w.name, 60, 220)
                cell(row, prizeText(w.prize or 0), 290, 60)
                cell(row, (w.redrawn and "redrawn, " or "") .. "rolled " .. (w.roll or "?"), 360, 120, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                if GuildOS:IsOfficer() then
                    local rd = btn(row, "Redraw", 70, function() EKO:DrawRaffle(i) end)
                    rd:SetHeight(20)
                    rd:SetPoint("LEFT", row, "LEFT", 490, 0)
                end
                y = y + 28
            end
        end
        sectionAt(child, "ENTRIES", y + 6); y = y + 30
        if #entries == 0 then
            txt(child, GuildOS:IsOfficer() and "No entries yet: use Set entries." or "Entries aren't posted yet.", 0, y, width, 12, C.textSoft)
            y = y + 22
        end
        table.sort(entries, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
        for i, e in ipairs(entries) do
            local row = newRow(child, y, i, 22)
            cell(row, e.name, 8, 240)
            cell(row, e.n .. (e.n == 1 and " entry" or " entries"), 260, 90)
            cell(row, string.format("%.1f%% chance", total > 0 and e.n / total * 100 or 0), 360, 120, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            y = y + 24
        end
        txt(child, "Draws use the game's own /roll 1-N, so everyone nearby sees it. Each entry is one number; a winner is taken out before the next place.", 0, y + 6, width, 10, C.textSoft)
        child:SetHeight(y + 40)
    end
    refreshers.raffle = function() if panel:IsVisible() and not typingIn(panel) then refresh() end end
    return refresh
end

----------------------------------------------------------------------
-- Gilded Feather > Tavern: who's where, Group Up, Safehouses, Campfire nights
----------------------------------------------------------------------
function EKO:BuildTavernSub(panel)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = makeList(panel, "GuildOSEKOTavernScroll", 0)
    local WHITE = "Interface\\Buttons\\WHITE8x8"
    local COLLAPSED = 8
    local TIER = { Low = "|cff8fbf6a", Mid = "|cffe8c15a", High = "|cffd9664f", Max = "|cffb48cf0" }
    local sortMode, showAll = "count", false    -- kept while the page is open
    local refresh

    -- Text in the page's own font (the Morpheus title face when the theme is on).
    local function label(parent, s, x, y, size, r, g, b)
        local fs = UI:CreateText(parent, s or "", size or 11, r or C.text.r, g or C.text.g, b or C.text.b)
        fs:SetPoint("TOPLEFT", x, -y)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    local function titleFace(fs, size)
        if EKO.themeOn and fs then pcall(fs.SetFont, fs, EKO.FONT_TITLE, size, "") end
    end

    -- A class colour lifted toward white when it would be hard to read on the dark panel.
    local function readable(class)
        local r, g, b = GuildOS:GetClassColor(class)
        if (0.299 * r + 0.587 * g + 0.114 * b) < 0.5 then
            r, g, b = r + (1 - r) * 0.4, g + (1 - g) * 0.4, b + (1 - b) * 0.4
        end
        return string.format("%02x%02x%02x", r * 255, g * 255, b * 255), r, g, b
    end

    -- Levels: 60 in gold, the 50s softer, the rest grey.
    local function levelText(level)
        level = tonumber(level) or 0
        if level >= 60 then return GOLDC .. level .. "|r" end
        if level >= 50 then return "|cffb8a070" .. level .. "|r" end
        return GREY .. level .. "|r"
    end

    -- A framed card for the bottom sections. Build inside `pad`; call finish(height) when done.
    local function card(y)
        local f = CreateFrame("Frame", nil, child, "BackdropTemplate")
        f:SetPoint("TOPLEFT", 8, -y)
        f:SetPoint("TOPRIGHT", -8, -y)
        f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        f:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 0.55)
        f:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.35)
        local pad = CreateFrame("Frame", nil, f)
        pad:SetPoint("TOPLEFT", 10, -8)
        pad:SetPoint("TOPRIGHT", -10, -8)
        pad:SetHeight(10)
        return pad, function(h) pad:SetHeight(h); f:SetHeight(h + 16) end
    end

    -- The reference layout: four ornate navy cards. Who's Online (zones on the left, the chosen zone's
    -- Outlaws on the right), Group Up (a parchment card per bounty), Safehouses and Campfire nights.
    local selZone, zoneOff, plOff, shOff = nil, 0, 0, 0
    local function refreshArt()
        local Art = GuildOS.Art
        clear(child)
        local isOfficer = GuildOS:IsOfficer()
        local W = math.max(900, ((child:GetWidth() or 0) > 1 and child:GetWidth() or 1200) - 6)
        local sc = W / 1600
        local function S(n) return math.floor(n * sc + 0.5) end
        local avail = (panel:GetHeight() or 0) - 8
        local vs = (avail > 300) and math.min(sc, avail / 722) or sc
        local function V(n) return math.floor(n * vs + 0.5) end
        local INK = { 0.16, 0.10, 0.05 }
        local IVORY, SOFT, GOLD, CREAM = { 0.92, 0.89, 0.82 }, { 0.66, 0.63, 0.57 }, { 0.91, 0.76, 0.47 }, { 0.96, 0.91, 0.82 }
        local function T(parent, t0, size, kind, col, justify)
            local f = parent:CreateFontString(nil, "OVERLAY")
            if kind == "plex" then Art.RefFont(f, size) else Art.SetSerif(f, size, "", kind) end
            f:SetTextColor(col[1], col[2], col[3]); f:SetJustifyH(justify or "LEFT"); f:SetText(t0 or ""); f:SetWordWrap(false)
            return f
        end
        local function tex(parent, name, layer)
            local t = parent:CreateTexture(nil, layer or "ARTWORK"); t:SetTexture(Art.Tex(name)); return t
        end
        local function solid(parent, r, g, b, a, layer)
            local t = parent:CreateTexture(nil, layer or "ARTWORK"); t:SetTexture(WHITE); t:SetVertexColor(r, g, b, a); return t
        end
        local function tip(f, title, body)
            f:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
                if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            f:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
        -- A button on one of the cut faces, its label centred with a shadow.
        local function face(parent, w, h, texName, label, size, col, fn)
            local b = CreateFrame("Button", nil, parent); b:SetSize(w, h)
            local bg = tex(b, texName, "BACKGROUND"); bg:SetAllPoints()
            local hl = solid(b, 1, 1, 1, 0.08, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
            local lb = T(b, label, size, "serif", col or CREAM, "CENTER"); lb:SetPoint("CENTER", 0, 0)
            if not col or col ~= INK then lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 1) end
            b.label = lb
            if fn then b:SetScript("OnClick", fn) end
            return b
        end
        -- An ornate card: navy ground, the cut filigree corners and edges, an icon, the title and a subtitle.
        local function ornate(x, y, w, h, icon, title, subtitle)
            local f = CreateFrame("Frame", nil, child)
            f:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y); f:SetSize(w, h)
            local bg = solid(f, 1, 1, 1, 1, "BACKGROUND"); bg:SetPoint("TOPLEFT", 3, -3); bg:SetPoint("BOTTOMRIGHT", -3, 3)
            if bg.SetGradient and CreateColor then
                pcall(bg.SetGradient, bg, "VERTICAL", CreateColor(0.01, 0.04, 0.07, 0.96), CreateColor(0.03, 0.08, 0.13, 0.96))
            else bg:SetVertexColor(0.02, 0.06, 0.10, 0.96) end
            local c = S(46)
            local edge = math.max(6, S(10))
            local tl = tex(f, "tv_fr_tl", "BORDER"); tl:SetSize(c, c); tl:SetPoint("TOPLEFT")
            local tr = tex(f, "tv_fr_tr", "BORDER"); tr:SetSize(c, c); tr:SetPoint("TOPRIGHT")
            local bl = tex(f, "tv_fr_bl", "BORDER"); bl:SetSize(c, c); bl:SetPoint("BOTTOMLEFT")
            local br = tex(f, "tv_fr_br", "BORDER"); br:SetSize(c, c); br:SetPoint("BOTTOMRIGHT")
            local t = tex(f, "tv_fr_t", "BORDER"); t:SetHeight(edge); t:SetPoint("TOPLEFT", tl, "TOPRIGHT"); t:SetPoint("TOPRIGHT", tr, "TOPLEFT")
            local b = tex(f, "tv_fr_b", "BORDER"); b:SetHeight(edge); b:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT"); b:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
            local l = tex(f, "tv_fr_l", "BORDER"); l:SetWidth(edge); l:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); l:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
            local r = tex(f, "tv_fr_r", "BORDER"); r:SetWidth(edge); r:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT"); r:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
            local ic = tex(f, icon); ic:SetSize(S(44), S(44)); ic:SetPoint("TOPLEFT", S(14), -V(12))
            local tt = T(f, title, S(23), "caps", CREAM); tt:SetPoint("TOPLEFT", S(64), -V(18))
            tt:SetShadowOffset(1, -1); tt:SetShadowColor(0, 0, 0, 0.9)
            local st = T(f, subtitle or "", S(15), "plex", IVORY); st:SetPoint("TOPLEFT", tt, "BOTTOMLEFT", 0, -V(6))
            f.sub = st
            return f
        end
        local function wheel(f, fn)
            f:EnableMouseWheel(true)
            f:SetScript("OnMouseWheel", function(_, d) fn(d) end)
        end

        local LW = S(806)
        local RX = LW + S(12)
        local RW = W - RX
        local TH, BH, GAP = V(410), V(300), V(10)

        ---------------- Who's Online ----------------
        local zones, online = {}, 0
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local name, _, _, level, _, zone, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
            if isOnline and name then
                online = online + 1
                zone = (zone and zone ~= "") and zone or "Unknown"
                zones[zone] = zones[zone] or {}
                table.insert(zones[zone], { name = short(name), class = classFile, level = level })
            end
        end
        local zl, maxN = {}, 1
        for z, list in pairs(zones) do
            zl[#zl + 1] = { zone = z, list = list }
            if #list > maxN then maxN = #list end
        end
        if sortMode == "name" then
            table.sort(zl, function(a, b) return a.zone < b.zone end)
        else
            table.sort(zl, function(a, b) if #a.list ~= #b.list then return #a.list > #b.list end return a.zone < b.zone end)
        end
        local myZone = (GetRealZoneText and GetRealZoneText()) or ""
        local sel
        for _, z in ipairs(zl) do if z.zone == selZone then sel = z end end
        if not sel then
            for _, z in ipairs(zl) do if z.zone == myZone then sel = z end end
            sel = sel or zl[1]
            selZone = sel and sel.zone
        end

        local wo = ornate(0, 0, LW, TH, "tv_ic_orb", "WHO'S ONLINE",
            string.format("|cff7fd36a%d Outlaws|r online in %d zone%s", online, #zl, #zl == 1 and "" or "s"))
        local az = face(wo, S(62), V(34), sortMode == "name" and "tv_btn_light" or "tv_btn_dark", "A-Z", S(17),
            sortMode == "name" and INK or CREAM, function() sortMode = "name"; zoneOff = 0; refresh() end)
        az:SetPoint("TOPRIGHT", -S(18), -V(20))
        local mp = face(wo, S(136), V(34), sortMode == "name" and "tv_btn_dark" or "tv_btn_light", "Most players", S(17),
            sortMode == "name" and CREAM or INK, function() sortMode = "count"; zoneOff = 0; refresh() end)
        mp:SetPoint("RIGHT", az, "LEFT", -S(8), 0)

        local listTop, rowH = V(80), V(35)
        local fitZ = math.max(1, math.floor((TH - listTop - V(56)) / rowH))
        local zoneCount = showAll and #zl or math.min(#zl, fitZ)
        zoneOff = math.max(0, math.min(zoneOff, zoneCount - fitZ))
        local zx, zr = S(14), S(430)       -- the zone half of a row
        local px = S(442)                  -- the Outlaws half
        local zoneArea = CreateFrame("Frame", nil, wo); zoneArea:SetPoint("TOPLEFT", 0, -listTop); zoneArea:SetSize(zr, fitZ * rowH)
        wheel(zoneArea, function(d) if showAll then zoneOff = zoneOff - d; refresh() end end)
        if online == 0 then
            local e = T(wo, "Nobody online right now (or the roster hasn't loaded yet).", S(16), "plex", SOFT); e:SetPoint("TOPLEFT", S(24), -(listTop + V(10)))
        end
        local selSlot = 0                  -- the visible row of the chosen zone; its Outlaws start level with it
        for k = 1, math.min(fitZ, zoneCount - zoneOff) do
            local z = zl[zoneOff + k]
            local yy = listTop + (k - 1) * rowH
            local row = CreateFrame("Button", nil, wo); row:SetPoint("TOPLEFT", zx, -yy); row:SetSize(zr - zx, rowH - V(2))
            local isSel = (z == sel)
            local hl = solid(row, 0.93, 0.78, 0.50, 0.06, "HIGHLIGHT"); hl:SetAllPoints()
            if isSel then
                -- The gold box runs across the zone and its Outlaws (drawn on the card, under both halves).
                selSlot = k - 1
                local box = CreateFrame("Frame", nil, wo); box:SetPoint("TOPLEFT", zx, -yy); box:SetSize(LW - zx - S(26), rowH - V(2))
                box:SetFrameLevel(math.max(0, wo:GetFrameLevel()))
                local g = solid(box, 0.93, 0.78, 0.50, 0.08, "BACKGROUND"); g:SetAllPoints()
                for _, sd in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
                    local ln = solid(box, 0.85, 0.66, 0.36, 0.95, "ARTWORK")
                    ln:SetPoint(sd[1]); ln:SetPoint(sd[2])
                    if sd[3] then ln:SetHeight(2) else ln:SetWidth(2) end
                end
            elseif k > 1 then
                local ln = solid(row, 0.45, 0.38, 0.26, 0.25); ln:SetHeight(1); ln:SetPoint("TOPLEFT", 0, V(1)); ln:SetPoint("TOPRIGHT", 0, V(1))
            end
            local zi = tex(row, "tv_ic_zone"); zi:SetSize(S(20), S(20)); zi:SetPoint("LEFT", S(10), 0)
            local cn = T(row, tostring(#z.list), S(18), "serif", IVORY, "CENTER"); cn:SetPoint("LEFT", S(34), 0); cn:SetWidth(S(28))
            local zn = T(row, z.zone, S(19), "serif", IVORY); zn:SetPoint("LEFT", S(66), 0); zn:SetWidth(S(190))
            local track = solid(row, 0.12, 0.10, 0.07, 0.75); track:SetSize(S(128), V(10)); track:SetPoint("LEFT", S(270), 0)
            local fill = tex(row, "tv_bar", "OVERLAY"); fill:SetSize(math.max(S(8), S(128) * #z.list / maxN), V(10)); fill:SetPoint("LEFT", track, "LEFT")
            row:SetScript("OnClick", function() selZone = z.zone; plOff = 0; refresh() end)
            tip(row, z.zone, #z.list .. " Outlaw" .. (#z.list == 1 and "" or "s") .. " online here. Click to see who.")
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", function(_, d) if showAll then zoneOff = zoneOff - d; refresh() end end)
        end
        if showAll and zoneCount > fitZ then
            local trk = solid(wo, 0.10, 0.10, 0.10, 0.8); trk:SetWidth(S(4)); trk:SetPoint("TOPLEFT", zr - S(2), -listTop); trk:SetHeight(fitZ * rowH)
            local th = solid(wo, 0.85, 0.66, 0.36, 0.9, "OVERLAY"); th:SetWidth(S(4))
            th:SetHeight(math.max(V(14), fitZ * rowH * fitZ / zoneCount))
            th:SetPoint("TOPLEFT", trk, "TOPLEFT", 0, -(fitZ * rowH - th:GetHeight()) * zoneOff / math.max(1, zoneCount - fitZ))
        end
        -- The chosen zone's Outlaws, two to a row beside the zones; the wheel scrolls them.
        if sel then
            table.sort(sel.list, function(a, b)
                if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
                return a.name < b.name
            end)
            local per = 2
            local lineH = math.floor((rowH - V(4)) / per)
            -- Start on the chosen zone's row; when its Outlaws need more rows than are left below it, the list
            -- starts only as far up as it needs to.
            local need = math.ceil(#sel.list / per)
            local start = math.max(0, math.min(selSlot, fitZ - need))
            local slots = fitZ - start
            local fitP = slots * per
            plOff = math.max(0, math.min(plOff, #sel.list - fitP))
            local pa = CreateFrame("Frame", nil, wo); pa:SetPoint("TOPLEFT", px, -(listTop + start * rowH)); pa:SetSize(LW - px - S(30), slots * rowH)
            wheel(pa, function(d) plOff = plOff - d * per; refresh() end)
            for k = 1, math.min(fitP, #sel.list - plOff) do
                local p = sel.list[plOff + k]
                local slot = math.floor((k - 1) / per)
                local yy = slot * rowH + V(3) + ((k - 1) % per) * lineH
                local coords = p.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[p.class]
                if coords then
                    local ic = pa:CreateTexture(nil, "ARTWORK"); ic:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                    ic:SetTexCoord(coords[1], coords[2], coords[3], coords[4]); ic:SetSize(lineH - 2, lineH - 2); ic:SetPoint("TOPLEFT", 0, -yy - 1)
                end
                local r, g, b = 0.92, 0.89, 0.82
                if GuildOS.GetClassColor and p.class then r, g, b = GuildOS:GetClassColor(p.class) end
                local lvl = tonumber(p.level) or 0
                local nm = T(pa, string.format("|cff%02x%02x%02x%s|r |cffa8a294(%d)|r", r * 255, g * 255, b * 255, p.name, lvl), S(14), "plex", IVORY)
                nm:SetPoint("TOPLEFT", lineH + S(4), -yy - 1); nm:SetWidth(LW - px - S(70))
            end
            if #sel.list > fitP then
                local trk = solid(wo, 0.10, 0.10, 0.10, 0.8); trk:SetWidth(S(4)); trk:SetPoint("TOPRIGHT", -S(20), -(listTop + start * rowH)); trk:SetHeight(slots * rowH)
                local th = solid(wo, 0.85, 0.66, 0.36, 0.9, "OVERLAY"); th:SetWidth(S(4))
                th:SetHeight(math.max(V(14), slots * rowH * fitP / #sel.list))
                th:SetPoint("TOPLEFT", trk, "TOPLEFT", 0, -(slots * rowH - th:GetHeight()) * plOff / math.max(1, #sel.list - fitP))
            end
        end
        if #zl > fitZ then
            local tog = face(wo, S(180), V(28), "tv_btn_bronze", showAll and "Show top zones" or ("Show all " .. #zl .. " zones"), S(16), CREAM,
                function() showAll = not showAll; zoneOff = 0; refresh() end)
            tog:SetPoint("BOTTOMLEFT", S(20), V(14))
            tip(tog, showAll and "Top zones" or "All zones", showAll and "Back to the busiest zones." or "Every zone with an Outlaw in it; scroll the list with the mouse wheel.")
        end

        ---------------- Group Up ----------------
        local gu = ornate(RX, 0, RW, TH, "tv_ic_swords", "GROUP UP", "Find a crew for this week's bounties.")
        local bt = EKO:Bounties()
        local blist = bt and EKO:ParseBounties(bt.text) or {}
        local order = { Low = 1, Mid = 2, High = 3, Max = 4 }
        local sorted = {}
        for i, bnt in ipairs(blist) do sorted[#sorted + 1] = { b = bnt, i = i } end
        table.sort(sorted, function(a, b)
            local oa, ob = order[a.b.tier] or 4, order[b.b.tier] or 4
            if oa ~= ob then return oa < ob end
            return a.i < b.i
        end)
        if #sorted == 0 then
            local e = T(gu, "No bounties posted this week yet.", S(17), "plex", SOFT); e:SetPoint("TOPLEFT", S(24), -V(96))
        end
        local cols = 3
        local gx, gtop = S(18), V(82)
        local cgap = S(10)
        local cw = math.floor((RW - 2 * gx - cgap * (cols - 1)) / cols)
        local rowsN = math.max(2, math.ceil(#sorted / cols))
        local chH = math.floor((TH - gtop - V(16) - V(10) * (rowsN - 1)) / rowsN)
        for k, e in ipairs(sorted) do
            local bnt = e.b
            local col, rw = (k - 1) % cols, math.floor((k - 1) / cols)
            local cd = CreateFrame("Button", nil, gu); cd:SetSize(cw, chH)
            cd:SetPoint("TOPLEFT", gx + col * (cw + cgap), -(gtop + rw * (chH + V(10))))
            local tierKey = (bnt.tier == "Low" and "low") or (bnt.tier == "Mid" and "mid") or "high"
            local bg = tex(cd, "tv_card_" .. tierKey, "BACKGROUND"); bg:SetAllPoints()
            if bnt.tier == "Max" then pcall(bg.SetDesaturated, bg, true); bg:SetVertexColor(0.62, 0.38, 0.95) end
            local hl = solid(cd, 1, 0.95, 0.80, 0.10, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", S(8), -chH * 0.25); hl:SetPoint("BOTTOMRIGHT", -S(8), S(8))
            local band = T(cd, ((bnt.tier or "High") .. " TIER"):upper(), S(17), "caps", { 1, 0.96, 0.86 }, "CENTER")
            band:SetPoint("CENTER", cd, "TOP", 0, -chH * 0.125); band:SetShadowOffset(1, -1); band:SetShadowColor(0, 0, 0, 0.9)
            local act = EKO:BountyActId(bnt.name)
            local looking = EKO:BountyLooking(act)
            local lvl = EKO:BountyLevels(bnt.name)
            local body = CreateFrame("Frame", nil, cd); body:SetPoint("TOPLEFT", S(10), -chH * 0.25); body:SetPoint("BOTTOMRIGHT", -S(10), S(8))
            local nm = T(body, bnt.name, S(23), "serifBold", INK, "CENTER"); nm:SetWidth(cw - S(70)); nm:SetWordWrap(true)
            if nm.SetMaxLines then nm:SetMaxLines(2) end
            local sub = T(body, lvl and ("(Lv " .. lvl .. ")") or "", S(20), "serif", INK, "CENTER")
            local lk = T(body, looking > 0 and string.format("(%d looking)", looking) or "", S(18), "serif", { 0.45, 0.12, 0.06 }, "CENTER")
            local gi = tex(body, "tv_ic_group"); gi:SetSize(S(26), S(26))
            -- The block (name, levels, looking) centred in the parchment, the group glyph before the name.
            local nh = nm:GetStringHeight() or S(24)
            local blockH = nh + V(4) + S(20) + (looking > 0 and (V(2) + S(18)) or 0)
            nm:SetPoint("TOP", body, "CENTER", S(14), blockH / 2)
            sub:SetPoint("TOP", nm, "BOTTOM", -S(14), -V(4))
            lk:SetPoint("TOP", sub, "BOTTOM", 0, -V(2))
            local lineW = math.min(nm:GetStringWidth() or 0, cw - S(70))
            gi:SetPoint("RIGHT", nm, "CENTER", -lineW / 2 - S(4), (nh > S(32)) and (nh / 4) or 0)
            cd:SetScript("OnClick", function()
                if act and GuildOS.OpenGroupComposer then
                    GuildOS.OpenGroupComposer(act, "seek")
                else
                    ChatFrame_OpenChat(string.format("/g Riding out for %s (%sbounty)! Need a crew of Outlaws, whisper me for an invite.", bnt.name, bnt.tier and (bnt.tier .. " ") or ""))
                end
            end)
            tip(cd, "Group up: " .. bnt.name, (looking > 0 and (looking .. " looking for this one now.\n") or "") ..
                "Click to look for a crew" .. (act and " in Group Up." or " in guild chat."))
        end

        ---------------- Safehouses ----------------
        local by = TH + GAP
        local sh = ornate(0, by, LW, BH, "tv_ic_house", "SAFEHOUSES", "Meetup spots for |cffe8c178the guild|r.")
        local spots = EKO:Safehouses()
        local sTop, sRow = V(80), V(31)
        local sBottom = isOfficer and V(62) or V(16)
        local fitS = math.max(1, math.floor((BH - sTop - sBottom) / sRow))
        shOff = math.max(0, math.min(shOff, #spots - fitS))
        local sArea = CreateFrame("Frame", nil, sh); sArea:SetPoint("TOPLEFT", 0, -sTop); sArea:SetSize(LW, fitS * sRow)
        wheel(sArea, function(d) shOff = shOff - d; refresh() end)
        for k = 1, math.min(fitS, #spots - shOff) do
            local i = shOff + k
            local d = spots[i]
            local yy = sTop + (k - 1) * sRow
            local row = CreateFrame("Frame", nil, sh); row:SetPoint("TOPLEFT", S(16), -yy); row:SetSize(LW - S(52), sRow - V(2))
            local hl = solid(row, 0.93, 0.78, 0.50, 0.05, "BACKGROUND"); hl:SetAllPoints(); hl:Hide()
            local ln = solid(row, 0.45, 0.38, 0.26, 0.3); ln:SetHeight(1); ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT")
            local pin = tex(row, "tv_ic_pinsq"); pin:SetSize(S(22), S(22)); pin:SetPoint("LEFT", S(4), 0)
            local nmS, rest = d.name:match("^(.-)%s*(%b())%s*$")
            local label = nmS and ("|cffe8c178" .. nmS .. "|r " .. rest) or ("|cffe8c178" .. d.name .. "|r")
            local nm = T(row, label, S(17), "plex", IVORY); nm:SetPoint("LEFT", S(36), 0); nm:SetWidth(S(440))
            local cp = tex(row, "tv_ic_pin"); cp:SetSize(S(14), S(18)); cp:SetPoint("LEFT", S(500), 0)
            local co = T(row, string.format("%.1f, %.1f", d.x, d.y), S(16), "plex", IVORY); co:SetPoint("LEFT", S(520), 0)
            local wp = face(row, S(118), sRow - V(6), "tv_btn_bronze", "Waypoint", S(16), CREAM, function() EKO:Waypoint(d) end)
            wp:SetPoint("RIGHT", 0, 0)
            tip(wp, "Waypoint", "Sets a TomTom arrow to " .. d.name .. ", or fills in a /way line when TomTom isn't loaded.")
            if isOfficer and i > #EKO.SAFEHOUSE_DEFAULTS then
                local x = CreateFrame("Button", nil, row); x:SetSize(S(20), S(20)); x:SetPoint("RIGHT", wp, "LEFT", -S(8), 0)
                local xl = T(x, "x", S(16), "plex", SOFT, "CENTER"); xl:SetPoint("CENTER")
                local armed = false
                x:SetScript("OnClick", function()
                    if not armed then
                        armed = true; xl:SetText("|cffd9664f?|r")
                        C_Timer.After(3, function() armed = false; xl:SetText("x") end)
                        return
                    end
                    EKO:RemoveSafehouse(d.name)
                end)
                tip(x, "Remove " .. d.name, "Click twice to remove this spot for everyone.")
            end
        end
        if #spots > fitS then
            local trk = solid(sh, 0.10, 0.10, 0.10, 0.8); trk:SetWidth(S(4)); trk:SetPoint("TOPRIGHT", -S(22), -sTop); trk:SetHeight(fitS * sRow)
            local th = solid(sh, 0.85, 0.66, 0.36, 0.9, "OVERLAY"); th:SetWidth(S(4))
            th:SetHeight(math.max(V(14), fitS * sRow * fitS / #spots))
            th:SetPoint("TOPLEFT", trk, "TOPLEFT", 0, -(fitS * sRow - th:GetHeight()) * shOff / math.max(1, #spots - fitS))
        end
        if isOfficer then
            local lab = T(sh, "Name this spot:", S(17), "plex", IVORY); lab:SetPoint("BOTTOMLEFT", S(22), V(22))
            local box = CreateFrame("EditBox", nil, sh); box:SetSize(S(226), V(34)); box:SetPoint("LEFT", lab, "RIGHT", S(26), 0)
            box:SetAutoFocus(false); box:SetTextInsets(S(10), S(10), 0, 0)
            local bb = tex(box, "tv_input", "BACKGROUND"); bb:SetAllPoints()
            if Art.RefFont then Art.RefFont(box, S(16)) end
            box:SetTextColor(0.92, 0.89, 0.82)
            box:SetScript("OnEscapePressed", box.ClearFocus)
            local function add() EKO:AddSafehouse(box:GetText()); box:ClearFocus() end
            box:SetScript("OnEnterPressed", add)
            local ad = face(sh, S(192), V(36), "tv_btn_gold", "Add where I stand", S(17), CREAM, add)
            ad:SetPoint("LEFT", box, "RIGHT", S(12), 0)
            tip(ad, "Add where I stand", "Saves your spot under that name for every Outlaw. Not inside dungeons.")
        end

        ---------------- Campfire nights ----------------
        local cf = ornate(RX, by, RW, BH, "tv_ic_flame", "CAMPFIRE NIGHTS", "Guild events and social gatherings.")
        local cTop = V(78)
        local cRow = math.floor((BH - cTop - V(14)) / math.max(1, #EKO.CAMPFIRES))
        for i, c in ipairs(EKO.CAMPFIRES) do
            local yy = cTop + (i - 1) * cRow
            local row = CreateFrame("Frame", nil, cf); row:SetPoint("TOPLEFT", S(18), -yy); row:SetSize(RW - S(36), cRow - V(2))
            if i > 1 then local ln = solid(row, 0.45, 0.38, 0.26, 0.3); ln:SetHeight(1); ln:SetPoint("TOPLEFT", 0, V(1)); ln:SetPoint("TOPRIGHT", 0, V(1)) end
            local ic = tex(row, "tv_ev" .. ((i - 1) % 5 + 1)); ic:SetSize(cRow - V(10), cRow - V(10)); ic:SetPoint("LEFT", S(4), 0)
            local nm = T(row, c.name, S(17), "plex", IVORY); nm:SetPoint("TOPLEFT", cRow + S(6), -V(4))
            local tg = T(row, c.tag or "", S(14), "plex", GOLD); tg:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 0, -V(2))
            row:EnableMouse(true)
            tip(row, c.name, c.game)
            if isOfficer then
                local bh = math.min(V(32), cRow - V(8))
                local dc = face(row, S(156), bh, "tv_btn_dark", "Copy for Discord", S(16), CREAM, function() GuildOS:ShowExportPopup(c.name, c.discord) end)
                dc:SetPoint("RIGHT", 0, 0)
                tip(dc, "Copy for Discord", "The Discord version of this event, ready to copy.")
                local an = face(row, S(118), bh, "tv_btn_dark", "Announce", S(16), CREAM, function() ChatFrame_OpenChat("/g " .. c.game) end)
                an:SetPoint("RIGHT", dc, "LEFT", -S(12), 0)
                tip(an, "Announce", "Opens guild chat with this event's message typed in, for you to send.")
            end
        end
        child:SetHeight(by + BH + V(4))
        -- WoW can leave the first string drawn at a new face and size blank (WHO'S ONLINE was, the other
        -- titles drew), so every label on the page is set again a moment later.
        C_Timer.After(0.05, function()
            local function walk(fr, depth)
                if depth > 8 then return end
                for _, r in ipairs({ fr:GetRegions() }) do
                    if r.GetObjectType and r:GetObjectType() == "FontString" then
                        local t = r:GetText()
                        if t and t ~= "" then r:SetText(""); r:SetText(t) end
                    end
                end
                for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end
            end
            pcall(walk, child, 0)
        end)
    end

    refresh = function()
        if not EKO:DB() then return end
        if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then return refreshArt() end
        clear(child)
        local width = math.max(400, (child:GetWidth() or 0) > 1 and child:GetWidth() or 760)
        local y = 0
        local emblem = media("emblem.tga")

        -- Online by zone
        local zones, online = {}, 0
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local name, _, _, level, _, zone, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
            if isOnline and name then
                online = online + 1
                zone = (zone and zone ~= "") and zone or "Unknown"
                zones[zone] = zones[zone] or {}
                table.insert(zones[zone], { name = short(name), class = classFile, level = level })
            end
        end
        local zl, maxN = {}, 1
        for z, list in pairs(zones) do
            zl[#zl + 1] = { zone = z, list = list }
            if #list > maxN then maxN = #list end
        end
        if sortMode == "name" then
            table.sort(zl, function(a, b) return a.zone < b.zone end)
        else
            table.sort(zl, function(a, b) if #a.list ~= #b.list then return #a.list > #b.list end return a.zone < b.zone end)
        end

        -- Header: the count large and gold, a pulsing online dot, the emblem faint behind, sort controls.
        local head = CreateFrame("Frame", nil, child)
        head:SetHeight(58)
        head:SetPoint("TOPLEFT", 0, -y)
        head:SetPoint("TOPRIGHT", 0, -y)
        if emblem then
            local wm = head:CreateTexture(nil, "BACKGROUND")
            wm:SetSize(64, 64)
            wm:SetPoint("RIGHT", -170, 0)
            wm:SetTexture(emblem)
            wm:SetAlpha(0.10)
        end
        local title = label(head, "THE TAVERN", 18, 0, 14, C.gold.r, C.gold.g, C.gold.b)
        titleFace(title, 14)
        local count = label(head, tostring(online), 18, 16, 24, C.gold.r, C.gold.g, C.gold.b)
        titleFace(count, 24)
        local sub = label(head, "Outlaws online in " .. #zl .. " zones", 0, 0, 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        sub:ClearAllPoints()
        sub:SetPoint("LEFT", count, "RIGHT", 8, -4)
        local dot = head:CreateTexture(nil, "OVERLAY")
        dot:SetColorTexture(0.40, 0.90, 0.45, 1)
        dot:SetSize(7, 7)
        dot:SetPoint("LEFT", sub, "RIGHT", 10, 0)
        local pulse = CreateFrame("Frame", nil, head)
        local t0 = 0
        pulse:SetScript("OnUpdate", function(_, elapsed)
            t0 = t0 + elapsed
            dot:SetAlpha(0.55 + 0.45 * math.sin(t0 * 2.2))
        end)
        local byName = btn(head, "A-Z", 60, function() sortMode = "name"; refresh() end)
        byName:SetPoint("TOPRIGHT", -8, -20)
        local byCount = btn(head, "Most players", 110, function() sortMode = "count"; refresh() end)
        byCount:SetPoint("RIGHT", byName, "LEFT", -6, 0)
        UI:SetButtonVariant(sortMode == "name" and byName or byCount, "primary")
        local rule = head:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.6)
        rule:SetHeight(1)
        rule:SetPoint("BOTTOMLEFT", 8, 0)
        rule:SetPoint("BOTTOMRIGHT", -8, 0)
        y = y + 66

        -- Zones: badge with the count, the name, a share bar, and the names in a grid.
        local myZone = (GetRealZoneText and GetRealZoneText()) or ""
        local NAME_X, COL_W = 207, 180
        local cols = math.max(3, math.floor((width - 16 - NAME_X - 8) / COL_W))
        local shown = showAll and #zl or math.min(#zl, COLLAPSED)
        for i = 1, shown do
            local z = zl[i]
            table.sort(z.list, function(a, b) return a.name < b.name end)
            local rowsN = math.ceil(#z.list / cols)
            local h = math.max(28, 12 + rowsN * 16)
            local row = newRow(child, y, i, h)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 8, -y)
            row:SetPoint("TOPRIGHT", -8, -y)
            local base = (i % 2 == 0) and C.row1 or C.row2
            local here = (z.zone == myZone)
            local function paintRow(hover)
                if hover then
                    row:SetBackdropColor(C.gold.r, C.gold.g, C.gold.b, 0.08)
                elseif here then
                    row:SetBackdropColor(C.gold.r, C.gold.g, C.gold.b, 0.12)
                elseif base then
                    row:SetBackdropColor(base.r, base.g, base.b, base.a or 1)
                else
                    row:SetBackdropColor(0, 0, 0, 0)
                end
            end
            paintRow(false)
            if here then
                local edge = row:CreateTexture(nil, "OVERLAY")
                edge:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 1)
                edge:SetWidth(3)
                edge:SetPoint("TOPLEFT", 0, 0)
                edge:SetPoint("BOTTOMLEFT", 0, 0)
            end

            local badge = CreateFrame("Frame", nil, row, "BackdropTemplate")
            badge:SetSize(34, 16)
            badge:SetPoint("TOPLEFT", 10, -6)
            badge:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            badge:SetBackdropColor(0, 0, 0, 0.45)
            badge:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.5)
            local bn = UI:CreateText(badge, tostring(#z.list), 10, C.gold.r, C.gold.g, C.gold.b)
            bn:SetPoint("CENTER")
            bn:SetJustifyH("CENTER")

            local full = z.zone
            local shownName = (#full > 24) and (full:sub(1, 21) .. "...") or full
            label(row, GOLDC .. shownName .. "|r", 52, 6, 11)
            local bar = row:CreateTexture(nil, "ARTWORK")
            bar:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.45)
            bar:SetPoint("BOTTOMLEFT", 52, 5)
            bar:SetSize(math.max(2, 130 * #z.list / maxN), 3)

            for idx, p in ipairs(z.list) do
                local col = (idx - 1) % cols
                local line = math.floor((idx - 1) / cols)
                local x = NAME_X + col * COL_W
                local ly = 6 + line * 16
                local hex, r, g, b = readable(p.class)
                local cb = row:CreateTexture(nil, "ARTWORK")
                cb:SetColorTexture(r, g, b, 1)
                cb:SetSize(2, 12)
                cb:SetPoint("TOPLEFT", x - 6, -(ly + 1))
                label(row, "|cff" .. hex .. p.name .. "|r  " .. levelText(p.level), x, ly, 11)
            end

            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                paintRow(true)
                if GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                    GameTooltip:SetText(full)
                    GameTooltip:AddLine(#z.list .. " Outlaws online here", 0.9, 0.9, 0.9)
                    GameTooltip:Show()
                end
            end)
            row:SetScript("OnLeave", function() paintRow(false); if GameTooltip then GameTooltip:Hide() end end)
            y = y + h + 2
        end
        if online == 0 then txt(child, "Nobody online right now (or the roster hasn't loaded yet).", 0, y, width, 12, C.textSoft); y = y + 22 end
        if #zl > COLLAPSED then
            local tog = btn(child, showAll and "Show fewer zones" or ("Show all " .. #zl .. " zones"), 150, function() showAll = not showAll; refresh() end)
            tog:SetPoint("TOPLEFT", 18, -(y + 6))
            y = y + 34
        end

        -- Group Up
        y = y + 8
        local pad, finish = card(y)
        local py = 0
        sectionAt(pad, "GROUP UP  ·  find a crew for a bounty", py); py = py + 26
        local bt = EKO:Bounties()
        local list = bt and EKO:ParseBounties(bt.text) or {}
        if #list == 0 then
            txt(pad, "No bounties posted this week yet.", 0, py, width - 20, 12, C.textSoft); py = py + 22
        else
            local x, rowY = 0, py
            for _, bnt in ipairs(list) do
                local act = EKO:BountyActId(bnt.name)
                local looking = EKO:BountyLooking(act)
                local tierTag = bnt.tier and ((TIER[bnt.tier] or "") .. bnt.tier .. "|r  ") or ""
                local text = tierTag .. "Group up: " .. bnt.name .. (looking > 0 and string.format(L["  (%d looking)"], looking) or "")
                local b = btn(pad, text, 0, function()
                    if act and GuildOS.OpenGroupComposer then
                        GuildOS.OpenGroupComposer(act, "seek")
                    else
                        ChatFrame_OpenChat(string.format("/g Riding out for %s (%sbounty)! Need a crew of Outlaws, whisper me for an invite.", bnt.name, bnt.tier and (bnt.tier .. " ") or ""))
                    end
                end)
                b:SetWidth(math.ceil(b.label:GetStringWidth() or 100) + 20)
                if x > 0 and x + b:GetWidth() > width - 20 then x = 0; rowY = rowY + 26 end
                b:SetPoint("TOPLEFT", x, -rowY)
                x = x + b:GetWidth() + 6
            end
            py = rowY + 30
        end
        finish(py)
        y = y + py + 16 + 10

        -- Safehouses
        pad, finish = card(y)
        py = 0
        local sh = sectionAt(pad, "SAFEHOUSES  ·  meetup spots", py)
        if GuildOS:IsOfficer() then
            local box = input(sh, 200, "Name this spot")
            box:SetPoint("TOPRIGHT", -150, 4)
            local add = btn(sh, "Add where I stand", 140, function() EKO:AddSafehouse(box:GetText()) end)
            add:SetPoint("TOPRIGHT", 0, 2)
        end
        py = py + 28
        for i, d in ipairs(EKO:Safehouses()) do
            local row = newRow(pad, py, i, 26)
            cell(row, d.name, 8, math.max(150, width - 350))
            cell(row, string.format("%.1f, %.1f", d.x, d.y), math.max(160, width - 330), 90, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            local go = btn(row, "Waypoint", 80, function() EKO:Waypoint(d) end)
            go:SetPoint("RIGHT", GuildOS:IsOfficer() and -40 or -8, 0)
            if GuildOS:IsOfficer() and i > #EKO.SAFEHOUSE_DEFAULTS then
                local x = btn(row, "X", 26, function() EKO:RemoveSafehouse(d.name) end)
                x:SetPoint("RIGHT", -8, 0)
            end
            py = py + 28
        end
        finish(py)
        y = y + py + 16 + 10

        -- Campfire nights: a gold title over the grey description, the buttons on the right.
        pad, finish = card(y)
        py = 0
        sectionAt(pad, "CAMPFIRE NIGHTS  ·  social events", py); py = py + 26
        for i, c in ipairs(EKO.CAMPFIRES) do
            local row = newRow(pad, py, i, 50)
            local ttl = label(row, GOLDC .. c.name .. "|r", 8, 5, 12)
            titleFace(ttl, 12)
            local desc = UI:CreateText(row, c.game, 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            desc:SetPoint("TOPLEFT", 8, -23)
            desc:SetWidth(math.max(150, width - 360))
            desc:SetJustifyH("LEFT")
            desc:SetWordWrap(true)
            if GuildOS:IsOfficer() then
                local d = btn(row, "Copy for Discord", 120, function() GuildOS:ShowExportPopup(c.name, c.discord) end)
                d:SetPoint("RIGHT", -8, 0)
                local g = btn(row, "Announce", 80, function() ChatFrame_OpenChat("/g " .. c.game) end)
                g:SetPoint("RIGHT", d, "LEFT", -6, 0)
            end
            py = py + 52
        end
        finish(py)
        y = y + py + 16 + 10

        -- Sign-off: the motto under the emblem, in the title face.
        local sig = CreateFrame("Frame", nil, child)
        sig:SetHeight(28)
        sig:SetPoint("TOPLEFT", 0, -y)
        sig:SetPoint("TOPRIGHT", 0, -y)
        local st = UI:CreateText(sig, "Free by choice, bound by bond.", 11, C.gold.r, C.gold.g, C.gold.b)
        st:SetPoint("CENTER", 8, 0)
        st:SetJustifyH("CENTER")
        titleFace(st, 11)
        if emblem then
            local ic = sig:CreateTexture(nil, "ARTWORK")
            ic:SetSize(18, 18)
            ic:SetTexture(emblem)
            ic:SetPoint("RIGHT", st, "LEFT", -6, 0)
        end
        y = y + 36
        child:SetHeight(y + 20)
    end
    refreshers.tavern = function() if panel:IsVisible() and not typingIn(panel) then refresh() end end
    return refresh
end

----------------------------------------------------------------------
-- Gilded Feather > Leadership: who leads the guild (mains only), by role, with an Apply button per role
----------------------------------------------------------------------
-- Where each role takes applications. A role with no link is closed: its Apply button is greyed out.
EKO.APPLY_URL = {
    ["Event Organizer"] = "https://discord.com/channels/321704035709353985/1570607498585571338/1578892595545903166",
    ["Raid Leader"] = "https://docs.google.com/forms/d/e/1FAIpQLScTF6eu-e-SIvD-_pEkROSQV_NpoUIvF2surtUo3J8V8uN2nw/viewform",
    ["Officer"] = "https://docs.google.com/forms/d/e/1FAIpQLScC1HaSXbnOcSgD9KztVoUSTPpP-rSw5ovtssYQOwMdE0NeJw/viewform",
}

-- The Apply pop-up in the Outlaw look (the Apply mockup): the navy frame, emblem and close of the other Outlaw boxes,
-- the role in gold, the link in a framed box with a copy button, and how to copy it. An addon cannot put text on the
-- clipboard or open a browser, so the link is selected for Ctrl+C: when the window opens, and again from the button.
function EKO:ShowApplyPopup(role, url)
    local Art = GuildOS.Art
    local function plain()
        GuildOS:ShowExportPopup("Apply: " .. role, "Copy this link into your browser to apply as " .. role .. ":\n\n" .. url, 190)
    end
    if not (Art and Art.Active and Art.Active() and Art.Panel and Art.SetSerif) then return plain() end
    local ok, err = pcall(function()
        local CREAM, GOLD, HEAD = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }
        local f = EKO._applyArt
        local function T(par, size, col, kind, justify)
            local fs = par:CreateFontString(nil, "OVERLAY")
            Art.SetSerif(fs, size, "", kind)
            fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
            fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
            return fs
        end
        local function edgeBox(frame, a)
            local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
            for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
                local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
                if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
            end
        end
        if not f then
            f = CreateFrame("Frame", "OutlawOSApplyPopup", UIParent)
            f:SetSize(760, 470); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
            f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
            local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1); solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
            Art.Panel(f)
            local em = f:CreateTexture(nil, "OVERLAY", nil, 5); em:SetTexture(Art.Tex("rp_emblem")); em:SetSize(100, 100); em:SetPoint("TOPLEFT", -10, 14)
            f.title = T(f, 36, GOLD, "serifBold"); f.title:SetPoint("LEFT", f, "TOPLEFT", 120, -56)
            local x = CreateFrame("Button", nil, f); x:SetSize(38, 38); x:SetPoint("TOPRIGHT", -12, -12)
            local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
            local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
            x:SetScript("OnClick", function() f:Hide() end)
            local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); rule:SetHeight(1)
            rule:SetPoint("TOPLEFT", 26, -112); rule:SetPoint("TOPRIGHT", -26, -112)

            f.lead = T(f, 24, CREAM, "serif", "CENTER"); f.lead:SetPoint("TOP", 0, -138); f.lead:SetWidth(660)
            f.lead:SetWordWrap(true)

            -- The link: a framed box, selectable, with the copy button at its right.
            local box = CreateFrame("Frame", nil, f); box:SetPoint("TOPLEFT", 34, -222); box:SetSize(692, 96); edgeBox(box)
            local ed = CreateFrame("EditBox", nil, box); ed:SetMultiLine(true); ed:SetAutoFocus(false)
            ed:SetPoint("TOPLEFT", 14, -12); ed:SetPoint("BOTTOMRIGHT", -78, 12)
            Art.SetSerif(ed, 20, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
            ed:SetScript("OnEscapePressed", function() f:Hide() end)
            -- Read only: whatever is typed goes back to the link.
            ed:SetScript("OnTextChanged", function(self, user)
                if user and self.url and self:GetText() ~= self.url then
                    self:SetText(self.url); self:HighlightText()
                end
            end)
            ed:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
            f.ed = ed
            local cp = CreateFrame("Button", nil, box); cp:SetSize(52, 52); cp:SetPoint("RIGHT", -14, 0)
            local cbg = cp:CreateTexture(nil, "BACKGROUND"); cbg:SetAllPoints(); cbg:SetColorTexture(0.06, 0.10, 0.16, 1)
            edgeBox(cp, 0)
            local cg = T(cp, 17, GOLD, "serifBold", "CENTER"); cg:SetPoint("CENTER"); cg:SetText(L["Copy"])
            local ch = cp:CreateTexture(nil, "HIGHLIGHT"); ch:SetAllPoints(); ch:SetColorTexture(1, 0.9, 0.6, 0.15)
            cp:SetScript("OnClick", function() ed:SetFocus(); ed:HighlightText() end)
            cp:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L["Select the link"], 1, 0.82, 0.3)
                GameTooltip:AddLine(L["Selects the whole link. Then press Ctrl+C to copy it."], 1, 1, 1, true)
                GameTooltip:Show()
            end)
            cp:SetScript("OnLeave", function() GameTooltip:Hide() end)

            local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(Art.Tex("rp_info")); ic:SetSize(44, 44); ic:SetPoint("TOPLEFT", 40, -344)
            local note = T(f, 19, CREAM, "serif"); note:SetPoint("LEFT", ic, "RIGHT", 16, 0); note:SetWidth(620); note:SetWordWrap(true)
            note:SetText(L["Press Ctrl+A to select all, then Ctrl+C to copy."] .. "\n" .. L["Paste it into a browser and open the Discord application post."])

            local close = CreateFrame("Button", nil, f); close:SetSize(230, 52); close:SetPoint("BOTTOM", 0, 20)
            local face = close:CreateTexture(nil, "BACKGROUND"); face:SetTexture(Art.Tex("ld_btn_dark")); face:SetAllPoints()
            local hl = close:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
            local cl = T(close, 24, GOLD, "serifBold", "CENTER"); cl:SetPoint("CENTER"); cl:SetText(L["Close"])
            close:SetScript("OnClick", function() f:Hide() end)
            if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSApplyPopup") end
            EKO._applyArt = f
        end
        f.title:SetText("Apply: " .. role)
        f.lead:SetText(L["Copy this link into your browser to apply as"] .. "\n|cffF2C766" .. role .. ":|r")
        f.ed.url = url
        f.ed:SetText(url)
        f:Show(); f:Raise()
        f.ed:SetFocus(); f.ed:HighlightText()
    end)
    if not ok then
        GuildOS:Print("OutlawOS Apply window (art): " .. tostring(err))
        plain()
    end
end

-- Characters left off the Leadership page altogether.
EKO.LEADERSHIP_HIDE = { ["Kellina Kegsmith"] = true, ["Richard Phoundar"] = true }

-- "What this role does" popups.
EKO.ROLE_ABOUT = {
    ["Guild Master"] = "The Guild Master (the Matriarch) has the final say on where the guild goes.\n\n- Keeps the Ledger and the Gilded Feather\n- Sets the Code and the guild's direction\n- Appoints Officers and the other leaders\n- Edits About the Outlaws and the guild-wide announcements",
    ["Officer"] = "Officers are the Inner Circle. They run the guild day to day and keep the Code kept.\n\n- Approve, extend or decline trials and promote Outlaws\n- Handle join requests, notes and discipline\n- Look after the guild bank, the bounty board and the Outlaw Desk\n- Mark Heralds as Recruiters, Event Organizers or Mentors\n- Settle disputes and answer to the Guild Master",
    ["Raid Leader"] = "Raid Leaders (the Raid Marshal rank) lead the big jobs: raids and progression.\n\n- Plan and lead guild raids, including the Raid of the Month\n- Read raid applications and build the cores\n- Set the roster, roles and loot rules for a raid\n- Watch attendance and keep the raid group running",
    ["Recruiter"] = "Recruiters bring new Outlaws into the guild and walk them through their trial.\n\n- Answer join requests and whisper new recruits\n- Invite, welcome and keep notes on recruits\n- Check in during the trial and nudge recruits to join the Discord\n- Pass trials that look ready to the Officers for a decision\n- Use the Recruitment tab: join requests, trials and unclaimed recruits",
    ["Event Organizer"] = "Event Organizers plan and run the guild's events.\n\n- Plan events: campfire nights, contests, raffles and movie nights\n- Put them on the calendar and announce them in guild chat and Discord\n- Host the event and keep it fun for everyone\n- Collect ideas and feedback from the guild for the next one",
    ["Mentor"] = "Mentors help newer Outlaws learn the road.\n\n- Answer questions about quests, dungeons, professions and gear\n- Run low-level dungeons and group content with newer members\n- Show new Outlaws around the guild tools and the Discord\n- Be a friendly face for recruits during their trial",
}

function EKO:RolePopup(role)
    local C = GuildOS.Colors
    local f = self.rolePopup
    if not f then
        f = CreateFrame("Frame", "GuildOSEKORolePopup", UIParent, "BackdropTemplate")
        f:SetSize(480, 300)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        f:SetBackdropColor(0.04, 0.06, 0.11, 0.98)
        f:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.95)
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f.title = f:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(f.title, 18)
        f.title:SetPoint("TOPLEFT", 20, -16)
        f.title:SetTextColor(0.96, 0.88, 0.7)
        f.body = f:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(f.body, 12)
        f.body:SetPoint("TOPLEFT", 20, -52)
        f.body:SetWidth(440)
        f.body:SetJustifyH("LEFT"); f.body:SetJustifyV("TOP")
        f.body:SetSpacing(3)
        f.body:SetTextColor(0.9, 0.87, 0.8)
        local close = GuildOS.UI:CreateButton(f, "Close", 90, 24)
        close:SetPoint("BOTTOM", 0, 14)
        close:SetScript("OnClick", function() f:Hide() end)
        tinsert(UISpecialFrames, "GuildOSEKORolePopup")
        self.rolePopup = f
    end
    f.title:SetText(string.upper(role))
    if self.themeOn then pcall(f.title.SetFont, f.title, self.FONT_TITLE, 18, "") end
    f.body:SetText(self.ROLE_ABOUT[role] or "")
    f:SetHeight(math.max(190, 52 + (f.body:GetStringHeight() or 100) + 56))
    f:Show()
end

EKO.LEADERSHIP_ROLES = {
    { role = "Guild Master",    title = "Guild Master",     icon = "rank_gm",    text = "Keeps the Ledger and the Gilded Feather." },
    { role = "Officer",         title = "Officers",         icon = "rank_officer",   text = "Run the guild and make decisions.", apply = true },
    { role = "Raid Leader",     title = "Raid Leaders",     icon = "rank_raidmarshal",   text = "Lead our raids and progression.", apply = true },
    { role = "Recruiter",       title = "Recruiters",       icon = "rank_recruiter",     text = "Find new Outlaws for the guild.", apply = true },
    { role = "Event Organizer", title = "Event Organizers", icon = "rank_eventorganizer", text = "Plan and run guild events.", apply = true },
    { role = "Mentor",          title = "Mentors",          icon = "rank_mentor",    text = "Help new members learn and grow.", apply = true, none = "No Mentors have been assigned." },
}

-- The leader roles of every main in the guild: { [role] = { m1, m2, ... } }, each list by name.
function EKO:LeadersByRole()
    local roster = self:Roster()
    local out, seen = {}, {}
    local function add(role, name)
        local m = roster[name]
        if not m then return end
        local main = self:MainOf(name)
        local copy = m
        if roster[main] then m = roster[main]; name = main end   -- mains only: an alt's role shows on its main
        seen[role] = seen[role] or {}
        local shown
        if seen[role][name] then
            shown = seen[role][name]
        else
            -- a copy, so the online time below can be changed without touching the roster
            shown = {}
            for k, v in pairs(m) do shown[k] = v end
            seen[role][name] = shown
            out[role] = out[role] or {}
            out[role][#out[role] + 1] = shown
        end
        -- Somebody logged onto a linked alt: their main shows that online time.
        if copy ~= m then
            if copy.online then shown.online = true; shown.hoursOff = 0
            elseif not shown.online and (copy.hoursOff or 0) < (shown.hoursOff or 0) then shown.hoursOff = copy.hoursOff end
        end
    end
    local RANK = { ["guild master"] = "Guild Master", ["co-guild master"] = "Guild Master", ["officer"] = "Officer", ["raid marshal"] = "Raid Leader" }
    local named = {}
    for _, l in ipairs(self.LEADERS) do named[l.name] = l.role end
    for name, m in pairs(roster) do
        local rank = type(m.rank) == "string" and m.rank:lower() or ""
        local role = not self.LEADERSHIP_HIDE[name] and RANK[rank] or nil
        if not role and not self.LEADERSHIP_HIDE[name] then
            local assigned = GuildOS.AssignedRole and GuildOS:AssignedRole(name)
            if assigned == "Recruiter" or assigned == "Event Organizer" or assigned == "Mentor" then role = assigned
            elseif named[name] and named[name] ~= "Herald" then role = named[name]
            elseif rank == "herald" then
                role = (GuildOS.IsRecruiterPlayer and GuildOS:IsRecruiterPlayer(name)) and "Recruiter" or "Event Organizer"
            end
        end
        if role then add(role, name) end
    end
    -- Alts are told apart by the roster's alt links only (see MainOf above), and LEADERSHIP_HIDE.
    -- Any linked alt of a listed main, leader role or not, lends its online time to the main.
    for name, m in pairs(roster) do
        local main = self:MainOf(name)
        if main ~= name and roster[main] then
            for _, shown in pairs(seen) do
                local row = shown[main]
                if row then
                    if m.online then row.online = true; row.hoursOff = 0
                    elseif not row.online and (m.hoursOff or 0) < (row.hoursOff or 0) then row.hoursOff = m.hoursOff end
                end
            end
        end
    end
    for role, list in pairs(out) do
        table.sort(list, function(x, y) return x.name < y.name end)
    end
    return out
end

function EKO:BuildLeadershipSub(panel)
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = makeList(panel, "GuildOSEKOLeadershipScroll", 0)
    local WHITE = "Interface\\Buttons\\WHITE8x8"
    local GOLD = { 0.91, 0.76, 0.47 }
    local function face(fs, size)
        if EKO.themeOn and fs then pcall(fs.SetFont, fs, EKO.FONT_TITLE, size, "") end
    end
    local function refresh()
        clear(child)
        local width = math.max(600, (child:GetWidth() or 0) > 1 and child:GetWidth() or 1200)
        local y = 8
        -- Header: laurels, the title and a line under it.
        local lau = child:CreateTexture(nil, "ARTWORK")
        lau:SetSize(56, 56); lau:SetPoint("TOPLEFT", 12, -y); lau:SetTexture(media("lead_laurel.tga"))
        local t = txt(child, "GILDED FEATHER \226\128\148 LEADERSHIP", 76, y + 2, nil, 24, { r = 0.96, g = 0.88, b = 0.7 })
        face(t, 24)
        txt(child, "The Outlaws who run the guild, by role. Main characters only.", 78, y + 36, width - 100, 12, C.textSoft)
        y = y + 70
        local by = EKO:LeadersByRole()
        local gap, cols = 12, 3
        local cardW = math.floor((width - 16 - gap * (cols - 1)) / cols)
        local ROW = 34
        local rowsOut = {}
        for i, def in ipairs(EKO.LEADERSHIP_ROLES) do
            local r = math.floor((i - 1) / cols)
            rowsOut[r] = rowsOut[r] or {}
            table.insert(rowsOut[r], def)
        end
        for r = 0, #rowsOut do
            local defs = rowsOut[r]
            -- every card in a row is as tall as its fullest one
            local most = 1
            for _, def in ipairs(defs) do most = math.max(most, #(by[def.role] or {})) end
            local cardH = 92 + most * ROW + 14
            for ci, def in ipairs(defs) do
                local list = by[def.role] or {}
                local card = CreateFrame("Frame", nil, child, "BackdropTemplate")
                card:SetSize(cardW, cardH)
                card:SetPoint("TOPLEFT", 8 + (ci - 1) * (cardW + gap), -y)
                card:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
                card:SetBackdropColor(0.04, 0.06, 0.11, 0.88)
                card:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
                local inner = CreateFrame("Frame", nil, card, "BackdropTemplate")
                inner:SetPoint("TOPLEFT", 4, -4); inner:SetPoint("BOTTOMRIGHT", -4, 4)
                inner:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
                inner:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.35)
                local ic = card:CreateTexture(nil, "ARTWORK")
                ic:SetSize(52, 52); ic:SetPoint("TOPLEFT", 16, -14); ic:SetTexture(media(def.icon .. ".tga"))
                local ttl = txt(card, string.upper(def.title) .. "  |cffe8c78a" .. #list .. "|r", 78, 18, nil, 20, { r = 0.96, g = 0.88, b = 0.7 })
                face(ttl, 20)
                txt(card, def.text, 78, 46, cardW - 78 - 170, 12, { r = 0.88, g = 0.85, b = 0.78 })
                local about = btn(card, "What this role does", 140, function() EKO:RolePopup(def.role) end)
                about:SetPoint("TOPRIGHT", -16, def.apply and -42 or -16)
                if def.apply then
                    local url = EKO.APPLY_URL[def.role]
                    local inGame = def.role == "Mentor" and GuildOS.Mentorship ~= nil
                    local open = url or inGame
                    local b = btn(card, open and "Apply" or "Applications closed", open and 90 or 140, function()
                        if inGame then
                            if GuildOS.UI and GuildOS.UI.OpenWindow then GuildOS.UI:OpenWindow("mentorship") end
                        else
                            EKO:ShowApplyPopup(def.role, url)
                        end
                    end)
                    b:SetPoint("TOPRIGHT", -16, -16)
                    if not open then b:Disable(); b:SetAlpha(0.5) end
                end
                local line = card:CreateTexture(nil, "ARTWORK")
                line:SetColorTexture(0.72, 0.55, 0.25, 0.35)
                line:SetPoint("TOPLEFT", 16, -78); line:SetPoint("TOPRIGHT", -16, -78); line:SetHeight(1)
                if #list == 0 then
                    local n = txt(card, def.none or ("No " .. def.title .. " right now."), 0, 130, cardW, 14, C.textSoft)
                    n:SetJustifyH("CENTER")
                else
                    for k, m in ipairs(list) do
                        local yy = 86 + (k - 1) * ROW
                        local cic = card:CreateTexture(nil, "ARTWORK")
                        cic:SetSize(26, 26); cic:SetPoint("TOPLEFT", 18, -(yy + 3))
                        cic:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
                        local tc = CLASS_ICON_TCOORDS and m.class and CLASS_ICON_TCOORDS[m.class]
                        if tc then cic:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
                        txt(card, classColored(m), 52, yy + 8, cardW * 0.42, 14)
                        txt(card, "|cff6a6a6a|||r  |cffe8e0d0Lv " .. (m.level or "?") .. "|r", math.floor(cardW * 0.56), yy + 8, 90, 13)
                        local sx = math.floor(cardW * 0.56) + 78
                        if m.online then
                            local dot = card:CreateTexture(nil, "ARTWORK")
                            dot:SetSize(8, 8); dot:SetPoint("TOPLEFT", sx, -(yy + 11)); dot:SetColorTexture(0.4, 0.87, 0.4, 1)
                            txt(card, GuildOS.Esc("66dd66") .. "Online|r", sx + 14, yy + 8, cardW * 0.3, 13)
                        else
                            txt(card, "|cff9a9a9a" .. hoursText(m) .. "|r", sx, yy + 8, cardW * 0.3, 13)
                        end
                    end
                end
            end
            y = y + cardH + gap
        end

        -- Join the team: the roles that take applications, across the width under the grid.
        local jc = CreateFrame("Frame", nil, child, "BackdropTemplate")
        jc:SetPoint("TOPLEFT", 8, -y); jc:SetPoint("TOPRIGHT", -8, -y)
        jc:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
        jc:SetBackdropColor(0.04, 0.06, 0.11, 0.88)
        jc:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
        local jt = txt(jc, "JOIN THE TEAM", 20, 14, nil, 20, { r = 0.96, g = 0.88, b = 0.7 })
        face(jt, 20)
        txt(jc, "Want to help run the guild? These roles take applications. Press What this role does on a card to see what each one involves.", 20, 42, width - 60, 12, C.textSoft)
        local nApply = 0
        for _, d in ipairs(EKO.LEADERSHIP_ROLES) do if d.apply then nApply = nApply + 1 end end
        nApply = math.max(1, nApply)
        local jw = math.floor((width - 16 - 40 - gap * (nApply - 1)) / nApply)
        local n = 0
        for _, def in ipairs(EKO.LEADERSHIP_ROLES) do
            if def.apply then
                local x = 20 + n * (jw + gap)
                n = n + 1
                local ic = jc:CreateTexture(nil, "ARTWORK")
                ic:SetSize(36, 36); ic:SetPoint("TOPLEFT", x, -76); ic:SetTexture(media(def.icon .. ".tga"))
                txt(jc, def.title, x + 46, 78, jw - 140, 14, { r = 0.96, g = 0.88, b = 0.7 })
                local url = EKO.APPLY_URL[def.role]
                -- 1.51.62: Mentors apply in-game on the Mentorship tab, so that card is always open and goes there.
                local inGame = def.role == "Mentor" and GuildOS.Mentorship ~= nil
                local open = url or inGame
                txt(jc, open and (GuildOS.Esc("66dd66") .. "Open for applications|r") or "|cff9a9a9aNot taking applications right now|r", x + 46, 98, jw - 140, 11)
                local b = btn(jc, open and "Apply" or "Closed", 80, function()
                    if inGame then
                        if GuildOS.UI and GuildOS.UI.OpenWindow then GuildOS.UI:OpenWindow("mentorship") end
                    else
                        EKO:ShowApplyPopup(def.role, url)
                    end
                end)
                b:SetPoint("TOPLEFT", x + jw - 84, -82)
                if not open then b:Disable(); b:SetAlpha(0.5) end
            end
        end
        jc:SetHeight(128)
        y = y + 128 + gap
        child:SetHeight(y + 20)
    end
    refreshers.leadership = function() if panel:IsVisible() then refresh() end end
    return refresh
end

----------------------------------------------------------------------
-- Inner Circle > Outlaw Desk: Hunter, LotW, strikes, Quote the Code, Gazette, ads, anniversaries
----------------------------------------------------------------------
----------------------------------------------------------------------
-- Quick Tools (leadership only): the editors and actions an officer or Raid Leader uses most, grouped
-- by what they change. Each button opens the same editor as its home screen and keeps that screen's check.
----------------------------------------------------------------------
----------------------------------------------------------------------
-- Quick Tools, the art version (OutlawOS look, the Quick Tools mockup): a header banner; on the left one
-- card with a row per weekly tool (this week at a glance, Location of the Week, Bounty Hunter of the Month,
-- Bounty Board, Raffle, Bank Goal, Movie Night, Ready for Review, Gazette and Announcements); on the right
-- the Outlaw Desk at a glance (who has OutlawOS, the install check, anniversaries coming up) and Checks.
-- Every button does what the plain one does. The Guild Master's danger buttons stay on The Office.
----------------------------------------------------------------------
local function buildQuickArt(panel)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.70, 0.66, 0.58 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 },
        YEL = { 0.98, 0.80, 0.30 }, RED = { 0.93, 0.30, 0.25 }, BLUE = { 0.50, 0.75, 1.0 }, PURPLE = { 0.80, 0.60, 1.0 } }
    local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
    local refresh
    local resetArmed = false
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
    local function abtn(par, label, w, h, gold, onClick, tipT)
        local b = CreateFrame("Button", nil, par); b:SetSize(w or 120, h or 32)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(gold and "ld_btn_gold" or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, 14, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 30)) end
        function b:SetOn(on) if on then self:Enable(); self.label:SetAlpha(1); self.face:SetDesaturated(false) else self:Disable(); self.label:SetAlpha(0.45); self.face:SetDesaturated(true) end end
        if onClick then b:SetScript("OnClick", onClick) end
        if tipT then tip(b, label, tipT) end
        b:Fit(w)
        return b
    end
    local function icon(par, path, size)
        local t = par:CreateTexture(nil, "ARTWORK"); t:SetTexture(path); t:SetSize(size or 34, size or 34); t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return t
    end
    local function rule(par)
        local r = par:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.85, 0.66, 0.30, 0.22); r:SetHeight(1)
        return r
    end

    ------------------------------------------------------------ header banner
    local head = Art.Ornate(root, 22)
    local hIc = icon(head, "Interface\\Icons\\INV_Feather_05", 40); hIc:SetPoint("LEFT", 18, 0)
    local hT = T(head, 28, K.HEAD, "serifBold"); hT:SetPoint("LEFT", hIc, "RIGHT", 14, 0); hT:SetText(L["QUICK TOOLS"])
    local hS = T(head, 17, K.GOLD, "italic"); hS:SetPoint("LEFT", hT, "RIGHT", 28, -1)
    hS:SetText(L["Run this week's events and manage key guild tasks."])

    ------------------------------------------------------------ the tools card (left)
    local tools = Art.Ornate(root, 22)
    local rows = {}
    -- A tool row: icon, title, a status line (or two), and buttons on the right (or under the text).
    local function row(key, iconPath, title)
        local r = CreateFrame("Frame", nil, tools)
        r.ic = icon(r, iconPath, 34); r.ic:SetPoint("LEFT", 6, 0)
        r.title = T(r, 18, K.HEAD, "serifBold"); r.title:SetPoint("TOPLEFT", 52, -6); r.title:SetText(title)
        r.sub = T(r, 13, K.IVORY); r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3); r.sub:SetWordWrap(true)
        r.rule = rule(r); r.rule:SetPoint("BOTTOMLEFT", 0, 0); r.rule:SetPoint("BOTTOMRIGHT", 0, 0)
        r.btns = {}
        r.key = key
        rows[#rows + 1] = r
        return r
    end
    local function place(r, below)
        -- buttons right-aligned, vertically centred; with `below`, in a line under the text
        local x = 0
        for i = #r.btns, 1, -1 do
            local b = r.btns[i]; b:ClearAllPoints()
            if below then
                b:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 52 + (r.btnX[i] or 0), 6)
            else
                b:SetPoint("RIGHT", r, "RIGHT", -6 - x, 0); x = x + b:GetWidth() + 8
            end
        end
        r.sub:SetPoint("RIGHT", r, "RIGHT", below and -6 or -(14 + x), 0)
    end

    local rGlance = row("glance", "Interface\\Icons\\INV_Misc_Note_01", L["THIS WEEK AT A GLANCE"])
    rGlance.sub:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3])

    local rLotw = row("lotw", "Interface\\Icons\\INV_Misc_Map_01", L["LOCATION OF THE WEEK"])
    rLotw.btns[1] = abtn(rLotw, L["Edit Spots & Prizes"], 150, 32, true, function() EKO:EditLotw() end,
        L["This week's Location of the Week spots, their hints and prizes."])

    local rHunter = row("hunter", "Interface\\Icons\\INV_Crown_01", L["BOUNTY HUNTER OF THE MONTH"])
    rHunter.btns[1] = abtn(rHunter, L["Crown"], 80, 32, false, function()
        local h = EKO:Hunter()
        EKO:TextPopup(L["Crown the Bounty Hunter of the Month"], L["Type the Outlaw's name. It shows for everyone through this month."],
            "", function(t) t = strtrim(t or ""); if t ~= "" then EKO:SetHunter(t); refresh() end end)
    end, L["Makes a name the Bounty Hunter for last month's win. It shows through this month. Crowning again replaces the one showing."])
    rHunter.btns[2] = abtn(rHunter, L["Clear"], 70, 32, false, function() EKO:ClearHunter(); refresh() end,
        L["Removes the Bounty Hunter showing this month. Past crowns stay in the history."])

    local rBoard = row("board", "Interface\\Icons\\INV_Misc_Note_06", L["BOUNTY BOARD"])
    rBoard.btns[1] = abtn(rBoard, L["Push Board"], 100, 32, false, function() EKO:PushBoard(); refresh() end,
        L["Sends the board, the spots, the verified clears and the raffle to everyone with OutlawOS again. Once every 20 seconds."])
    rBoard.btns[2] = abtn(rBoard, L["Edit Board"], 100, 32, false, function()
        local bt = EKO:Bounties()
        EKO:TextPopup("This week's Bounty Board", "One dungeon per line. Start with Low:, Mid:, High: or Max: (50+) for its tier, e.g.  Low: The Hall of Thanes",
            bt and bt.text or "Low: \nLow: \nMid: \nMid: \nHigh: \nHigh: \nMax: \nMax: ", function(t) EKO:SaveBounties(t); refresh() end)
    end, L["Sets this week's dungeons and their tiers. Saving sends the board to everyone with OutlawOS."])
    rBoard.btns[3] = abtn(rBoard, L["Edit Clears"], 100, 32, false, function()
        local cs = shared("bountyclears")
        local cur = (type(cs) == "table" and EKO:SameWeek(cs.week)) and (cs.text or "") or ""
        EKO:TextPopup("Verified clears",
            "Paste this week's rows from the Bounty Board tracker's Clears tab, columns A to J, all at once. Only the newest week in the paste counts. Clear the box to remove them.",
            cur, function(t) EKO:SetShared("bountyclears", { text = t, week = (t ~= "" and EKO:WeekStart()) or nil }); refresh() end)
    end, L["Pastes this week's verified clears from the Bounty Board tracker."])

    local rRaffle = row("raffle", "Interface\\Icons\\INV_Misc_Bag_10", L["RAFFLE"])
    rRaffle.btns[1] = abtn(rRaffle, L["Edit Prizes"], 100, 32, false, function() EKO:EditRafflePrizes() end, L["The gold paid for each place."])
    rRaffle.btns[2] = abtn(rRaffle, L["Draw"], 70, 32, true, nil, L["Does one /roll over every ticket still in the draw, for the next place. Asks you to confirm first."])
    rRaffle.btns[3] = abtn(rRaffle, L["Announce"], 90, 32, false, function()
        local a = EKO:RaffleAnnouncement(); if a then ChatFrame_OpenChat("/g " .. a) end
    end, L["Opens guild chat with the winners and their prizes typed in, ready to send."])
    rRaffle.btns[4] = abtn(rRaffle, L["Reset"], 70, 32, false, nil, L["Clears every winner so you can draw from 1st place again. Click twice to confirm."])

    local rBank = row("bank", "Interface\\Icons\\INV_Misc_Coin_02", L["BANK GOAL"])
    rBank.btns[1] = abtn(rBank, L["Post to Chat"], 100, 32, false, nil, L["Opens guild chat with a line about the goal, ready to send."])
    rBank.btns[2] = abtn(rBank, L["Edit Goal"], 90, 32, false, nil, L["Sets the guild bank goal for every member: the gold, then its name. 0 clears it."])

    local rMovie = row("movie", "Interface\\Icons\\INV_Misc_Food_11", L["MOVIE NIGHT"])
    rMovie.btns[1] = abtn(rMovie, L["Copy Post"], 100, 32, false, function()
        EKO:TextPopup("Movie night post", "Select all and copy (Ctrl+A, Ctrl+C), then paste it in Discord.", EKO:MovieNightPost(), function() end)
    end, L["This week's Discord post. Discord shows each time in the reader's own time zone."])

    local rReady = row("ready", "Interface\\Icons\\Spell_ChargePositive", L["READY FOR REVIEW"])
    rReady.btns[1] = abtn(rReady, L["Open List"], 100, 32, false, function() if EKO.openSub then EKO.openSub("ready") end end,
        L["Opens the promotion helper."])

    local rGaz = row("gazette", "Interface\\Icons\\INV_Scroll_03", L["GAZETTE AND ANNOUNCEMENTS"])
    rGaz.btns[1] = abtn(rGaz, L["The Outlaw Gazette"], 150, 30, false, function() EKO:ShowGazettePopup(EKO:Gazette()) end,
        L["Shows this week's Gazette, ready to copy into Discord."])
    rGaz.btns[2] = abtn(rGaz, L["Edit Gazette"], 110, 30, false, function() EKO:OpenGazetteEditor() end,
        L["Edits this week's Gazette. Only the Guild Master and Co-Guild Masters can save one."])
    rGaz.btns[3] = abtn(rGaz, L["Post Announcement"], 160, 30, false, function() GuildOS.Announcements.OpenPopup() end,
        L["Opens the announcement popup. It shows in a box on everyone's screen for about six seconds."])

    ------------------------------------------------------------ right column cards
    local function card(iconPath, title, sub, btnLabel, onClick)
        local c = Art.Ornate(root, 22)
        c.ic = icon(c, iconPath, 40); c.ic:SetPoint("TOPLEFT", 18, -16)
        c.title = T(c, 19, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 70, -16); c.title:SetText(title)
        c.sub = T(c, 13, K.IVORY); c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4); c.sub:SetText(sub)
        if btnLabel then
            c.btn = abtn(c, btnLabel, 120, 34, false, onClick); c.btn:SetPoint("TOPRIGHT", -18, -16)
        end
        return c
    end
    local function openDesk() if EKO.openSub then EKO.openSub("desk") end end
    local cWho = card("Interface\\Icons\\INV_Misc_Gear_01", L["WHO HAS OUTLAWOS?"], L["Which leaders have the addon, and on which version."], L["View List"], openDesk)
    cWho.lines = {}
    for i = 1, 3 do
        local d = cWho:CreateTexture(nil, "ARTWORK"); d:SetSize(10, 10); d:SetTexture("Interface\\Buttons\\WHITE8x8")
        local l = T(cWho, 14, K.IVORY)
        cWho.lines[i] = { dot = d, text = l }
    end
    local cInst = card("Interface\\Icons\\INV_Misc_Spyglass_02", L["INSTALL CHECK"], L["Every member, sorted by addon status."], L["View Lists"], openDesk)
    cInst.cols = {}
    for i, lab in ipairs({ L["On OutlawOS"], L["On GuildOS"], L["No Data"] }) do
        local l = T(cInst, 15, K.IVORY, nil, "CENTER"); l:SetText(lab)
        local v = T(cInst, 30, ({ K.GREEN, K.YEL, K.RED })[i], "serifBold", "CENTER")
        cInst.cols[i] = { l = l, v = v }
    end
    cInst.div = { rule(cInst), rule(cInst) }
    local cAnn = card("Interface\\Icons\\INV_Misc_Gift_02", L["ANNIVERSARIES & MILESTONES"], L["Ledger anniversaries coming up in the next 14 days."], L["View List"], openDesk)
    cAnn.cols = {}
    for i = 1, 3 do
        local l = T(cAnn, 15, K.GOLD, nil, "CENTER"); local v = T(cAnn, 15, ({ K.YEL, K.BLUE, K.PURPLE })[i], nil, "CENTER")
        cAnn.cols[i] = { l = l, v = v }
    end
    cAnn.empty = T(cAnn, 14, K.SOFT, nil, "CENTER")
    local cChk = card("Interface\\Icons\\INV_Misc_Spyglass_03", L["CHECKS"], L["Check who's online with OutlawOS."], L["Check Now"], function() EKO:CheckPatch() end)

    ------------------------------------------------------------ layout
    local ROWH = { glance = 58, lotw = 58, hunter = 58, board = 62, raffle = 58, bank = 58, movie = 58, ready = 58, gazette = 82 }
    local function layout()
        local W, H = root:GetWidth(), root:GetHeight()
        if not W or W < 300 or not H or H < 300 then return end
        local G = 12
        head:ClearAllPoints(); head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(62)
        local leftW = math.floor((W - G) * 0.565)
        local rightW = W - G - leftW
        tools:ClearAllPoints(); tools:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -G); tools:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0); tools:SetWidth(leftW)
        local avail = H - 62 - G - 24
        local want = 0
        for _, r in ipairs(rows) do want = want + ROWH[r.key] end
        local scale = math.max(0.8, math.min(1.25, avail / want))
        local y = 12
        for _, r in ipairs(rows) do
            local h = math.floor(ROWH[r.key] * scale)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", tools, "TOPLEFT", 16, -y); r:SetPoint("TOPRIGHT", tools, "TOPRIGHT", -16, -y); r:SetHeight(h)
            r.rule:SetShown(r ~= rows[#rows])
            y = y + h
        end
        -- gazette buttons sit under its text
        rGaz.btnX = {}
        local x = 0
        for i, b in ipairs(rGaz.btns) do rGaz.btnX[i] = x; x = x + b:GetWidth() + 10 end
        for _, r in ipairs(rows) do place(r, r == rGaz) end
        -- right column: four cards share the height
        local hs = { 0.25, 0.25, 0.27, 0.23 }
        local cards = { cWho, cInst, cAnn, cChk }
        local ch = H - 62 - G
        local yy = 62 + G
        for i, c in ipairs(cards) do
            local h = math.floor((ch - 3 * G) * hs[i])
            c:ClearAllPoints(); c:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, -yy); c:SetSize(rightW, h)
            yy = yy + h + G
        end
        -- who lines
        for i, ln in ipairs(cWho.lines) do
            ln.dot:ClearAllPoints(); ln.dot:SetPoint("TOPLEFT", cWho, "TOPLEFT", 72, -78 - (i - 1) * 24)
            ln.text:ClearAllPoints(); ln.text:SetPoint("LEFT", ln.dot, "RIGHT", 10, 0)
        end
        -- install columns
        local third = (rightW - 40) / 3
        for i, c in ipairs(cInst.cols) do
            c.l:ClearAllPoints(); c.l:SetPoint("TOP", cInst, "TOPLEFT", 20 + third * (i - 0.5), -82); c.l:SetWidth(third - 8)
            c.v:ClearAllPoints(); c.v:SetPoint("TOP", c.l, "BOTTOM", 0, -6)
        end
        for i, d in ipairs(cInst.div) do
            d:ClearAllPoints(); d:SetSize(1, 52); d:SetPoint("TOPLEFT", cInst, "TOPLEFT", 20 + third * i, -80)
        end
        for i, c in ipairs(cAnn.cols) do
            c.l:ClearAllPoints(); c.l:SetPoint("TOP", cAnn, "TOPLEFT", 20 + third * (i - 0.5), -84); c.l:SetWidth(third - 8)
            c.v:ClearAllPoints(); c.v:SetPoint("TOP", c.l, "BOTTOM", 0, -6)
        end
        cAnn.empty:ClearAllPoints(); cAnn.empty:SetPoint("TOP", cAnn, "TOP", 0, -92)
    end
    root:SetScript("OnSizeChanged", layout)

    ------------------------------------------------------------ fill
    refresh = function()
        if not EKO:DB() then return end
        local officer = GuildOS:IsOfficer()
        local db = EKO:DB()
        -- at a glance
        local board = EKO:Bounties()
        local dungeons = board and #EKO:ParseBounties(board.text or "") or 0
        local clears = #EKO:VerifiedClears()
        local r = EKO:Raffle()
        local entries, total = EKO:ParseRaffle(r.text)
        rGlance.sub:SetText(string.format("%d %s on the Board  \226\128\162  %d Verified Clear%s  \226\128\162  %d Raffle Entr%s from %d Outlaw%s",
            dungeons, dungeons == 1 and "Dungeon" or "Dungeons", clears, clears == 1 and "" or "s", total, total == 1 and "y" or "ies",
            #entries, #entries == 1 and "" or "s"))
        -- LotW
        local l = EKO:Lotw()
        local spots = l and EKO.ParseLotw and EKO:ParseLotw(l.text) or {}
        rLotw.sub:SetText(l and ("Theme: " .. (spots.theme or "?") .. ". Edit spots, riddles and prizes.") or "Not posted this week yet. Edit spots & prizes.")
        rLotw.btns[1]:SetShown(officer)
        -- hunter
        local hunter = EKO:Hunter()
        local current = (hunter and hunter.month == crownKey()) and hunter.name or nil
        rHunter.sub:SetText(current and ("Current Bounty Hunter: " .. GOLDC .. current .. "|r") or "No Bounty Hunter showing this month.")
        rHunter.btns[1]:SetShown(officer); rHunter.btns[2]:SetShown(officer); rHunter.btns[2]:SetOn(current ~= nil)
        -- board
        local pushed = db.pushedAt and ("pushed " .. math.max(1, math.floor((now() - db.pushedAt) / 60)) .. "m ago") or "not pushed yet"
        if db.pushedAt and now() - db.pushedAt >= 3600 then pushed = "pushed " .. math.floor((now() - db.pushedAt) / 3600) .. "h ago" end
        rBoard.sub:SetText(string.format("%s, %d verified clear%s, %s.", dungeons > 0 and (dungeons .. " dungeons on the board") or "No board this week",
            clears, clears == 1 and "" or "s", pushed))
        for _, b in ipairs(rBoard.btns) do b:SetShown(officer) end
        -- raffle
        local winners = r.winners or {}
        local nextPlace = #winners + 1
        local left = math.max(0, #r.prizes - #winners)
        rRaffle.sub:SetText(nextPlace <= #r.prizes
            and string.format("%d entries. Next: %s place (%s). %d left to draw.", total, PLACE_WORD[nextPlace] or (nextPlace .. "th"), prizeText(r.prizes[nextPlace] or 0), left)
            or string.format("%d entries. Every place is drawn.", total))
        rRaffle.btns[2]:SetScript("OnClick", function()
            local n = nextPlace
            GuildOS:ShowDialog("EKO_CONFIRM_DRAW", string.format("Roll for the %s place (%s)? Every ticket still in the draw goes into one /roll, and the winner is saved.",
                PLACE_WORD[n] or (n .. "th"), prizeText(r.prizes[n] or 0)))
        end)
        rRaffle.btns[2]:SetOn(nextPlace <= #r.prizes)
        rRaffle.btns[3]:SetOn(#winners > 0)
        rRaffle.btns[4].label:SetText(resetArmed and L["Sure?"] or L["Reset"])
        rRaffle.btns[4]:SetOn(#winners > 0)
        rRaffle.btns[4]:SetScript("OnClick", function()
            if not resetArmed then
                resetArmed = true; refresh()
                C_Timer.After(3, function() if resetArmed then resetArmed = false; refresh() end end)
                return
            end
            resetArmed = false
            local raw = EKO:GetShared("raffle")
            EKO:SaveRaffle({ winners = {} }, { "paid", "rolls", "drawnAt", "winWeek" })
            refresh()
        end)
        for _, b in ipairs(rRaffle.btns) do b:SetShown(officer) end
        -- bank goal
        local goal = EKO:BankGoal() or {}
        local goalG = math.max(1, tonumber(goal.gold) or 100)
        local goalName = goal.name or "Guild bank goal"
        local money = EKO:BankMoney()
        local bankMsg
        if not goal.gold then
            rBank.sub:SetText("No goal set. Set a goal and post it to the whole guild.")
        elseif money then
            local gold = math.floor(money / 10000)
            local gl = math.max(0, goalG - gold)
            rBank.sub:SetText(string.format("%s: %dg of %dg (%d%%).", goalName, gold, goalG, math.floor(math.min(1, gold / goalG) * 100)))
            bankMsg = gl > 0 and string.format("We're at %dg of our %dg goal (%s)! %dg to go. Deposit at any guild bank!", gold, goalG, goalName, gl)
                or string.format("We reached our %dg goal (%s)! Thank you all for every donation!", goalG, goalName)
        else
            rBank.sub:SetText(goalName .. ": open the guild bank once to read its gold.")
        end
        rBank.btns[1]:SetScript("OnClick", function() if bankMsg then ChatFrame_OpenChat("/g " .. bankMsg) end end)
        rBank.btns[1]:SetOn(bankMsg ~= nil)
        rBank.btns[2]:SetScript("OnClick", function()
            EKO:TextPopup("Guild bank goal", "The gold, then the goal's name, e.g.  250 Raid consumables",
                goal.gold and (goalG .. " " .. (goal.name or "")) or "", function(t)
                    local n, name = t:match("^%s*(%d+)%s*(.-)%s*$")
                    if not n then GuildOS:Print("Start with the gold, e.g. 250 Raid consumables. 0 clears the goal.") return end
                    EKO:SetBankGoal(tonumber(n), name); refresh()
                end)
        end)
        -- movie
        local headline = EKO:MovieNightHeadline()
        rMovie.sub:SetText(headline and ("This week: " .. headline .. ". Copy the Discord post.") or "No movie picked for this week yet.")
        -- ready
        local readyCount = #EKO:Candidates()
        rReady.sub:SetText(readyCount .. " Outlaw" .. (readyCount == 1 and "" or "s") .. " ready for promotion now.")
        -- gazette
        local gz = db.gazette
        local gzLine
        if gz and type(gz.text) == "string" and gz.text ~= "" then
            gzLine = EKO:SameWeek(gz.week) and "Gazette: your saved edit is showing this week." or "Gazette: your saved edit is from an older week, so the auto post is showing."
        else
            gzLine = "Gazette: the auto post is showing."
        end
        rGaz.sub:SetText(gzLine)
        rGaz.btns[2]:SetShown(EKO:CanEditAbout() and true or false)
        rGaz.btns[3]:SetShown(GuildOS.Announcements ~= nil and GuildOS.Announcements.CanPost() and true or false)

        -- who has OutlawOS: the leaders
        local LEAD_RANKS = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true,
            ["recruiter"] = true, ["herald"] = true, ["raid marshal"] = true }
        local seen = {}
        for _, u in ipairs(EKO:PatchUsers()) do seen[short(u.name)] = u end
        local cur, old, none = 0, 0, 0
        local CURRENT = EKO.PATCH_VERSION
        for name, m in pairs(EKO:Roster()) do
            if EKO:IsLeader(name) or (m.rank and LEAD_RANKS[m.rank:lower()]) then
                local rec = seen[name]
                if not rec or not rec.v then none = none + 1 elseif rec.v == CURRENT then cur = cur + 1 else old = old + 1 end
            end
        end
        local W = {
            { K.GREEN, string.format("OutlawOS v%s  \226\128\147  %d leader%s", tostring(CURRENT), cur, cur == 1 and "" or "s") },
            { K.YEL, string.format("Older version  \226\128\147  %d leader%s", old, old == 1 and "" or "s") },
            { K.RED, string.format("Not installed  \226\128\147  %d leader%s", none, none == 1 and "" or "s") },
        }
        for i, ln in ipairs(cWho.lines) do ln.dot:SetVertexColor(W[i][1][1], W[i][1][2], W[i][1][3]); ln.text:SetText(W[i][2]) end

        -- install check: every member
        local recent = now() - EKO.PATCH_RECENT_DAYS * DAY
        local checked = {}
        for _, u in ipairs(EKO:PatchUsers()) do if u.at and u.at >= recent then checked[short(u.name)] = true end end
        local nO, nG, nN = 0, 0, 0
        for name, m in pairs(EKO:Roster()) do
            local mem = EKO:MemberRecord(name, m.full)
            if checked[name] then nO = nO + 1 elseif mem and mem.addonVersion then nG = nG + 1 else nN = nN + 1 end
        end
        cInst.cols[1].v:SetText(tostring(nO)); cInst.cols[2].v:SetText(tostring(nG)); cInst.cols[3].v:SetText(tostring(nN))

        -- anniversaries: the three soonest milestones coming up
        local up = EKO:UpcomingAnniversaries(14)
        local groups, order = {}, {}
        for _, a in ipairs(up) do
            local d = math.max(0, math.ceil((a.at - now()) / DAY))
            local key = a.days .. ":" .. d
            if not groups[key] then groups[key] = { days = a.days, inDays = d, n = 0 }; order[#order + 1] = groups[key] end
            groups[key].n = groups[key].n + 1
        end
        for i, c in ipairs(cAnn.cols) do
            local g = order[i]
            if g then
                c.l:SetText(string.format("%s (%d)", annText(g.days), g.n))
                c.v:SetText(g.inDays <= 0 and "Today" or (g.inDays == 1 and "Tomorrow" or ("In " .. g.inDays .. " days")))
                c.l:Show(); c.v:Show()
            else c.l:Hide(); c.v:Hide() end
        end
        cAnn.empty:SetShown(#order == 0); cAnn.empty:SetText("Nobody reaches a milestone in the next 14 days.")
        layout()
    end

    refreshers.quick = function() if panel:IsVisible() and not typingIn(panel) then refresh() end end
    return refresh
end

function EKO:BuildQuickSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.Art.Ornate then
        local ok, res = pcall(buildQuickArt, panel)
        if ok and res then return res end
        GuildOS:Print("OutlawOS Quick Tools (art): " .. tostring(res))
        for _, k in ipairs({ panel:GetChildren() }) do k:Hide() end
    end
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = makeList(panel, "GuildOSEKOQuickScroll", 0)
    local refresh
    local resetArmed = false   -- the first click on Reset winners arms it; the second clears the winners

    -- A tooltip on a button: what it does and where its output goes.
    local function tip(b, title, body)
        b:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(title, 1, 0.82, 0.2)
            GameTooltip:AddLine(body, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    -- "5m", "3h" or "2d": how long ago a time stamp was.
    local function ago(ts)
        local a = math.max(0, now() - ts)
        if a < 3600 then return math.max(1, math.floor(a / 60)) .. "m" end
        if a < 2 * DAY then return math.floor(a / 3600) .. "h" end
        return math.floor(a / DAY) .. "d"
    end

    refresh = function()
        if not EKO:DB() then return end
        clear(child)
        local width = math.max(400, (child:GetWidth() or 0) > 1 and child:GetWidth() or 760)
        local officer = GuildOS:IsOfficer()
        local db = EKO:DB()
        local y = 0

        if not officer then
            txt(child, "Leadership view. Officers make the changes here; everyone on this tab sees the current state.", 0, y, width, 10, C.textSoft)
            y = y + 22
        end

        -- This week at a glance.
        local board = EKO:Bounties()
        local dungeons = board and #EKO:ParseBounties(board.text or "") or 0
        local clears = #EKO:VerifiedClears()
        local r = EKO:Raffle()
        local entries, total = EKO:ParseRaffle(r.text)
        txt(child, string.format("This week: %d dungeons on the board, %d verified clears, %d raffle entries from %d Outlaws.",
            dungeons, clears, total, #entries), 0, y, width, 12)
        y = y + 22

        -- A category: its title, grey status lines, then its buttons in rows that wrap at the panel's width.
        -- An item with `when` shows only while that returns true; `enabled` greys its button out while false.
        local function category(title, items, status)
            local shown = {}
            for _, it in ipairs(items) do
                if not it.when or it.when() then shown[#shown + 1] = it end
            end
            if #shown == 0 and not status then return end
            sectionAt(child, title, y, y == 0); y = y + 26
            for _, line in ipairs(status or {}) do
                txt(child, line, 0, y, width, 10, C.textSoft)
                y = y + 15
            end
            if #shown == 0 then y = y + 10 return end
            local x, rowY = 0, y
            for _, it in ipairs(shown) do
                local bt = btn(child, it.label, 100, it.fn)
                if it.variant then UI:SetButtonVariant(bt, it.variant) end
                local w = math.max(90, (bt.label and bt.label:GetStringWidth() or 0) + 26)
                bt:SetWidth(w)
                if it.tip then tip(bt, it.label, it.tip) end
                if it.enabled and not it.enabled() then bt:Disable() end
                if x > 0 and x + w > width then x = 0; rowY = rowY + 26 end
                bt:SetPoint("TOPLEFT", x, -rowY)
                x = x + w + 6
            end
            y = rowY + 36
        end

        category("LOCATION OF THE WEEK", {
            { label = "Edit spots & prizes", when = function() return officer end,
              fn = function() EKO:EditLotw() end, tip = "This week's Location of the Week spots, their hints and prizes." },
        })

        -- Bounty Hunter of the Month: officers crown or clear it; everyone sees who holds it.
        sectionAt(child, "BOUNTY HUNTER OF THE MONTH", y, false); y = y + 26
        local hunter = EKO:Hunter()
        local current = (hunter and hunter.month == crownKey()) and hunter.name or nil
        local currentText = current and ("Showing: " .. GOLDC .. current .. "|r") or "No Bounty Hunter showing this month."
        if officer then
            local hbox = input(child, 180, "Bounty Hunter of the Month")
            hbox:SetPoint("TOPLEFT", 0, -y)
            EKO.AttachNameSuggest(hbox)
            local function crown() EKO:SetHunter(hbox:GetText()); refresh() end
            -- Enter crowns too. The name box's own Enter handling (its suggestion pick) runs first.
            local prevEnter = hbox:GetScript("OnEnterPressed")
            hbox:SetScript("OnEnterPressed", function(self, ...)
                if prevEnter then prevEnter(self, ...) end
                crown()
                self:ClearFocus()
            end)
            local crownBtn = btn(child, "Crown", 70, crown)
            crownBtn:SetPoint("LEFT", hbox, "RIGHT", 6, 0)
            tip(crownBtn, "Crown", "Makes the name in the box the Bounty Hunter for last month's win. It shows through this month. Enter does the same. Crowning again replaces the one showing.")
            local clr = btn(child, "Clear", 60, function() EKO:ClearHunter(); refresh() end)
            clr:SetPoint("LEFT", crownBtn, "RIGHT", 6, 0)
            if not current then clr:Disable() end
            tip(clr, "Clear", "Removes the Bounty Hunter showing this month. Past crowns stay in the history.")
            local ht = txt(child, currentText, 0, 0, 260, 11)
            ht:ClearAllPoints(); ht:SetPoint("LEFT", clr, "RIGHT", 10, 0)
            y = y + 36
        else
            txt(child, currentText, 0, y, width, 11)
            y = y + 24
        end

        local boardLine = dungeons > 0 and (dungeons .. " dungeons on this week's board.") or "No board set for this week."
        local clearLine = clears .. " verified clear" .. (clears == 1 and "" or "s") .. " this week."
        local pushedLine = db.pushedAt and ("Last pushed to everyone " .. ago(db.pushedAt) .. " ago.") or "Not pushed yet."
        category("BOUNTY BOARD", {
            { label = "Push board and spots", when = function() return officer end,
              fn = function() EKO:PushBoard(); refresh() end,
              tip = "Sends the board, the spots, the verified clears and the raffle to everyone with OutlawOS again. Once every 20 seconds." },
            { label = "Edit Bounty Board", when = function() return officer end, fn = function()
                local bt = EKO:Bounties()
                EKO:TextPopup("This week's Bounty Board", "One dungeon per line. Start with Low:, Mid:, High: or Max: (50+) for its tier, e.g.  Low: The Hall of Thanes",
                    bt and bt.text or "Low: \nLow: \nMid: \nMid: \nHigh: \nHigh: \nMax: \nMax: ", function(t) EKO:SaveBounties(t); refresh() end)
            end, tip = "Sets this week's dungeons and their tiers. Saving sends the board to everyone with OutlawOS." },
            { label = "Edit verified clears", when = function() return officer end, fn = function()
                local cs = shared("bountyclears")
                local cur = (type(cs) == "table" and EKO:SameWeek(cs.week)) and (cs.text or "") or ""
                EKO:TextPopup("Verified clears",
                    "Paste this week's rows from the Bounty Board sheet's Clears tab, columns A to J, all at once. Only the newest week in the paste counts. Each Clear # with three or more Outlaws marks its dungeon's poster. Clear the box to remove them.",
                    cur, function(t)
                        EKO:SetShared("bountyclears", { text = t, week = (t ~= "" and EKO:WeekStart()) or nil })
                        refresh()
                    end)
            end, tip = "Pastes this week's clears from the sheet. Only a clear with three or more Outlaws counts." },
        }, { boardLine, clearLine, pushedLine })

        -- Raffle: the entries, the next place to draw, and the winners.
        local rawRaffle = EKO:GetShared("raffle")
        local typedOverride = type(rawRaffle) == "table" and type(rawRaffle.text) == "string" and rawRaffle.text ~= ""
            and rawRaffle.week and EKO:SameWeek(rawRaffle.week)
        local winners = r.winners or {}
        local nextPlace = #winners + 1
        local placesLeft = math.max(0, #r.prizes - #winners)
        local raffleStatus = { string.format("%d entries from %d Outlaws this week. %d place%s left to draw.",
            total, #entries, placesLeft, placesLeft == 1 and "" or "s") }
        if typedOverride then
            raffleStatus[#raffleStatus + 1] = "A typed list is overriding this week's clears. Clear it under Edit entries on the Raffle tab."
        end
        if #winners > 0 then
            raffleStatus[#raffleStatus + 1] = "Last winner: " .. (winners[#winners].name or "?") .. " (" .. (PLACE_WORD[#winners] or "") .. ")."
        end
        local drawLabel
        if nextPlace > #r.prizes then
            drawLabel = "All places drawn"
        else
            drawLabel = string.format("Draw %s place (%s)", PLACE_WORD[nextPlace] or (nextPlace .. "th"), prizeText(r.prizes[nextPlace] or 0))
        end
        category("RAFFLE", {
            { label = "Edit prizes", when = function() return officer end, fn = function() EKO:EditRafflePrizes() end,
              tip = "The gold paid for each place." },
            { label = drawLabel, when = function() return officer end, variant = "primary",
              enabled = function() return nextPlace <= #r.prizes end,
              fn = function()
                  local n = nextPlace
                  GuildOS:ShowDialog("EKO_CONFIRM_DRAW", string.format("Roll for the %s place (%s)? Every ticket still in the draw goes into one /roll, and the winner is saved.",
                      PLACE_WORD[n] or (n .. "th"), prizeText(r.prizes[n] or 0)))
              end,
              tip = "Does one /roll over every ticket still in the draw. Asks you to confirm first." },
            { label = "Announce winners", when = function() return officer end,
              enabled = function() return #winners > 0 end,
              fn = function()
                  local a = EKO:RaffleAnnouncement()
                  if a then ChatFrame_OpenChat("/g " .. a) end
              end,
              tip = "Opens guild chat with the winners and their prizes typed in, ready to send." },
            { label = resetArmed and "Click again to reset" or "Reset winners", when = function() return officer end,
              variant = resetArmed and "danger" or nil,
              enabled = function() return #winners > 0 end,
              fn = function()
                  if not resetArmed then
                      resetArmed = true
                      refresh()
                      C_Timer.After(3, function() if resetArmed then resetArmed = false; refresh() end end)
                      return
                  end
                  resetArmed = false
                  -- Keeps the typed entries (if any) and the prizes; only the winners go.
                  EKO:SaveRaffle({ winners = {} }, { "paid", "rolls", "drawnAt", "winWeek" })
                  refresh()
              end,
              tip = "Clears every winner so you can draw from 1st place again. Click twice to confirm." },
        }, raffleStatus)

        -- Bank goal: where the guild bank stands, and a line for guild chat when it moves.
        sectionAt(child, "BANK GOAL", y, false); y = y + 26
        local goal = EKO:BankGoal() or {}
        local goalG = math.max(1, tonumber(goal.gold) or 100)
        local goalName = goal.name or "Guild bank goal"
        local money = EKO:BankMoney()
        local bankLine, bankMsg
        if not goal.gold then
            bankLine = "No goal set. Edit goal sets one for the whole guild."
        elseif money then
            local gold = math.floor(money / 10000)
            local left = math.max(0, goalG - gold)
            bankLine = string.format("%s: %dg of %dg (%d%%)%s", goalName, gold, goalG,
                math.floor(math.min(1, gold / goalG) * 100), left > 0 and (", " .. left .. "g to go.") or ", goal reached.")
            if left > 0 then
                bankMsg = string.format("We're at %dg of our %dg goal (%s)! %dg to go. Deposit at any guild bank!", gold, goalG, goalName, left)
            else
                bankMsg = string.format("We reached our %dg goal (%s)! Thank you all for every donation!", goalG, goalName)
            end
        else
            bankLine = goalName .. ": open the guild bank once to read its gold."
        end
        txt(child, bankLine, 0, y, width, 11)
        y = y + 20
        local postBank = btn(child, "Post to guild chat", 130, function() ChatFrame_OpenChat("/g " .. bankMsg) end)
        postBank:SetPoint("TOPLEFT", 0, -y)
        if not bankMsg then postBank:Disable() end
        tip(postBank, "Post to guild chat", "Opens guild chat with a line about the goal, ready to send. Goal milestones at 25, 50, 75 and 100% also offer this.")
        local editBank = btn(child, "Edit goal", 90, function()
            EKO:TextPopup("Guild bank goal", "The gold, then the goal's name, e.g.  250 Raid consumables",
                goal.gold and (goalG .. " " .. (goal.name or "")) or "", function(t)
                    local n, name = t:match("^%s*(%d+)%s*(.-)%s*$")
                    if not n then GuildOS:Print("Start with the gold, e.g. 250 Raid consumables. 0 clears the goal.") return end
                    EKO:SetBankGoal(tonumber(n), name)
                    refresh()
                end)
        end)
        editBank:SetPoint("LEFT", postBank, "RIGHT", 6, 0)
        tip(editBank, "Edit goal", "Sets the guild bank goal for every member: the gold, then its name. 0 clears it. Same as /eko goal.")
        y = y + 36

        local headline = EKO:MovieNightHeadline()
        category("MOVIE NIGHT", {
            { label = "Copy movie night post", fn = function()
                EKO:TextPopup("Movie night post", "Select all and copy (Ctrl+A, Ctrl+C), then paste it in Discord.", EKO:MovieNightPost(), function() end)
            end, tip = "This week's Discord post. Discord shows each time in the reader's own time zone." },
        }, { headline and ("Movie night: " .. headline .. ".") or "No movie picked for this week yet." })

        local readyCount = #EKO:Candidates()
        category("READY FOR REVIEW", {
            { label = "Open Ready for Review", fn = function() if EKO.openSub then EKO.openSub("ready") end end,
              tip = "Opens the promotion helper on this tab set." },
        }, { readyCount .. " Outlaw" .. (readyCount == 1 and "" or "s") .. " ready for promotion now." })

        -- The Gazette and announcements: what is showing now, and the last post.
        local gz = db.gazette
        local gzLine
        if gz and type(gz.text) == "string" and gz.text ~= "" then
            if EKO:SameWeek(gz.week) then
                gzLine = "Gazette: your saved edit is showing this week" .. (type(gz.rev) == "number" and (", saved " .. ago(gz.rev) .. " ago.") or ".")
            else
                gzLine = "Gazette: your saved edit is from an older week, so the auto post is showing."
            end
        else
            gzLine = "Gazette: the auto post is showing."
        end
        local ann = GuildOS.db and GuildOS.db.announce and GuildOS.db.announce.list and GuildOS.db.announce.list[1]
        local annLine = ann and ("Last announcement: " .. (ann.by or "unknown") .. (type(ann.t) == "number" and (", " .. ago(ann.t) .. " ago.") or "."))
            or "No announcement kept yet."
        category("GAZETTE AND ANNOUNCEMENTS", {
            { label = "The Outlaw Gazette", w = 150, fn = function() EKO:ShowGazettePopup(EKO:Gazette()) end,
              tip = "Shows this week's Gazette, ready to copy into Discord." },
            { label = "Edit Gazette", when = function() return EKO:CanEditAbout() end,
              fn = function() EKO:OpenGazetteEditor() end,
              tip = "Edits this week's Gazette. Only the Guild Master and Co-Guild Masters can save one." },
            { label = "Post Announcement", when = function() return GuildOS.Announcements ~= nil and GuildOS.Announcements.CanPost() end,
              fn = function() GuildOS.Announcements.OpenPopup() end,
              tip = "Opens the announcement popup. It shows in a box on everyone's screen for about six seconds." },
        }, { gzLine, annLine })

        category("CHECKS", {
            { label = "Check who's online", fn = function() EKO:CheckPatch() end,
              tip = "Lists who is online with OutlawOS and who is not." },
        })
    end

    -- Repaints when the tab is open and nothing is being typed in it, as the other EKO tabs do.
    refreshers.quick = function() if panel:IsVisible() and not typingIn(panel) then refresh() end end
    return refresh
end

----------------------------------------------------------------------
-- The Outlaw Desk, the art version (OutlawOS look, the Outlaw Desk mockup): This Week's Posts as five tiles;
-- OutlawOS Installed (every leader and their version) beside the Install Check counts; Ledger Anniversaries
-- with Shout out; Coming Up, Quote the Code and Strikes; Quick Links & Setup and the motto. The plain Desk's
-- Recruit Ads sit behind a Quick Links button. Every action is the plain Desk's own.
----------------------------------------------------------------------
local deskListFrame
local function deskList(title, rows)
    -- A small window listing rows of text, each with an optional button: { text, btn = label, fn = function }.
    -- Solid behind its frame (nothing shows through), and each row's text wraps to its full length.
    local Art = GuildOS.Art
    local f = deskListFrame
    if not f then
        f = CreateFrame("Frame", "OutlawOSDeskList", UIParent)
        f:SetSize(560, 460); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f.solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); f.solid:SetPoint("TOPLEFT", 6, -6); f.solid:SetPoint("BOTTOMRIGHT", -6, 6)
        f.solid:SetColorTexture(0.03, 0.05, 0.08, 1)
        f.bg = Art.Ornate(f, 22); f.bg:SetAllPoints()
        f.title = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(f.title, 20, "", "serifBold"); f.title:SetTextColor(0.98, 0.86, 0.58)
        f.title:SetPoint("TOPLEFT", 22, -18)
        local x = CreateFrame("Button", nil, f, "UIPanelCloseButton"); x:SetPoint("TOPRIGHT", -6, -6)
        x:SetFrameLevel(f.bg:GetFrameLevel() + 10)
        f.sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        f.sf:SetPoint("TOPLEFT", 20, -54); f.sf:SetPoint("BOTTOMRIGHT", -38, 20)
        f.sf:SetFrameLevel(f.bg:GetFrameLevel() + 5)
        f.child = CreateFrame("Frame", nil, f.sf); f.child:SetSize(490, 10); f.sf:SetScrollChild(f.child)
        f.rows = {}
        tinsert(UISpecialFrames, "OutlawOSDeskList")
        deskListFrame = f
    end
    f.title:SetText(title)
    local W = math.max(300, (f.sf:GetWidth() or 0) > 50 and f.sf:GetWidth() or 490)
    f.child:SetWidth(W)
    local y = 0
    local function row(i)
        local r = f.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, f.child)
            r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
            r.t = r:CreateFontString(nil, "OVERLAY"); Art.RefFont(r.t, 13); r.t:SetJustifyH("LEFT"); r.t:SetJustifyV("TOP"); r.t:SetWordWrap(true)
            r.t:SetPoint("TOPLEFT", 8, -8)
            r.b = CreateFrame("Button", nil, r); r.b:SetSize(90, 28)
            r.b.face = r.b:CreateTexture(nil, "BACKGROUND"); r.b.face:SetTexture(Art.Tex("ld_btn_dark")); r.b.face:SetAllPoints()
            local hl = r.b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
            r.b.label = r.b:CreateFontString(nil, "OVERLAY"); Art.RefFont(r.b.label, 13); r.b.label:SetPoint("CENTER"); r.b.label:SetTextColor(0.98, 0.94, 0.85)
            r.b:SetPoint("TOPRIGHT", -4, -6)
            f.rows[i] = r
        end
        return r
    end
    local shown = #rows
    for i, d in ipairs(rows) do
        local r = row(i)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetWidth(W)
        r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)
        r.t:SetWidth(W - (d.btn and 116 or 16))
        r.t:SetText(d.text or ""); r.t:SetTextColor(0.93, 0.90, 0.83)
        if d.btn then
            r.b.label:SetText(d.btn); r.b:SetWidth(math.max(80, (r.b.label:GetStringWidth() or 50) + 26))
            r.b:SetScript("OnClick", function() d.fn(); f:Hide() end); r.b:Show()
        else r.b:Hide() end
        local h = math.max(40, math.ceil(r.t:GetStringHeight() or 14) + 16)
        r:SetHeight(h); r:Show()
        y = y + h + 2
    end
    for i = shown + 1, #f.rows do f.rows[i]:Hide() end
    if shown == 0 then
        local r = row(1)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, 0); r:SetWidth(W); r:SetHeight(32)
        r.bg:SetColorTexture(0, 0, 0, 0); r.t:SetWidth(W - 16); r.t:SetText("Nobody."); r.b:Hide(); r:Show()
        y = 32
    end
    f.child:SetHeight(math.max(1, y))
    f.sf:SetVerticalScroll(0)
    f:Show(); f:Raise()
end

local function buildDeskArt(panel)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.70, 0.66, 0.58 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 },
        YEL = { 0.98, 0.80, 0.30 }, RED = { 0.95, 0.32, 0.27 }, BLUE = { 0.55, 0.72, 0.95 } }
    local root = CreateFrame("Frame", nil, panel); root:SetAllPoints()
    local refresh
    local strikeLevel = 1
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
    local function abtn(par, label, w, h, gold, onClick, tipT)
        local b = CreateFrame("Button", nil, par); b:SetSize(w or 110, h or 30)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(gold and "ld_btn_gold" or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, 14, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 28)) end
        if onClick then b:SetScript("OnClick", onClick) end
        if tipT then tip(b, label, tipT) end
        b:Fit(w)
        return b
    end
    local function icon(par, path, size)
        local t = par:CreateTexture(nil, "ARTWORK"); t:SetTexture(path); t:SetSize(size or 32, size or 32); t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return t
    end
    local function card(title, iconPath, sub)
        local c = Art.Ornate(root, 22)
        c.ic = icon(c, iconPath, 30); c.ic:SetPoint("TOPLEFT", 16, -14)
        c.title = T(c, 18, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 56, -14); c.title:SetText(title)
        if sub then c.sub = T(c, 13, K.IVORY); c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3); c.sub:SetText(sub) end
        return c
    end
    local function box(par, w, hint)
        local e = CreateFrame("EditBox", nil, par)
        e:SetSize(w, 30); e:SetAutoFocus(false); e:SetTextInsets(10, 10, 0, 0)
        e:SetFontObject(ChatFontNormal or GameFontHighlight)
        local bg = e:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex("tv_input")); bg:SetAllPoints()
        e.hint = T(e, 13, K.SOFT); e.hint:SetPoint("LEFT", 10, 0); e.hint:SetText(hint or "")
        e:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        if EKO.AttachNameSuggest then pcall(EKO.AttachNameSuggest, e) end
        return e
    end
    local function rule(par)
        local r = par:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.85, 0.66, 0.30, 0.22); r:SetHeight(1)
        return r
    end
    -- A small table (header + rows) inside a card: cols = { label, fraction, justify }.
    local function grid(par, top, cols, rowH, maxRows)
        local g = { cols = cols, rowH = rowH or 21, rows = {}, par = par, top = top }
        g.head = CreateFrame("Frame", nil, par); g.head:SetHeight(18)
        g.hl = {}
        for i, c in ipairs(cols) do g.hl[i] = T(g.head, 13, K.SOFT, nil, c[3] or "LEFT"); g.hl[i]:SetText(c[1]) end
        g.rule = rule(par)
        g.sf = CreateFrame("ScrollFrame", nil, par)
        g.child = CreateFrame("Frame", nil, g.sf); g.child:SetSize(10, 10); g.sf:SetScrollChild(g.child)
        g.sf:EnableMouseWheel(true)
        g.sf:SetScript("OnMouseWheel", function(self, d)
            local max = math.max(0, g.child:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * g.rowH * 3)))
        end)
        function g:Place(left, right, bottom)
            self.head:ClearAllPoints(); self.head:SetPoint("TOPLEFT", self.par, "TOPLEFT", left, -self.top); self.head:SetPoint("TOPRIGHT", self.par, "TOPRIGHT", -right, -self.top)
            self.rule:ClearAllPoints(); self.rule:SetPoint("TOPLEFT", self.head, "BOTTOMLEFT", 0, -2); self.rule:SetPoint("TOPRIGHT", self.head, "BOTTOMRIGHT", 0, -2)
            self.sf:ClearAllPoints(); self.sf:SetPoint("TOPLEFT", self.head, "BOTTOMLEFT", 0, -5); self.sf:SetPoint("BOTTOMRIGHT", self.par, "BOTTOMRIGHT", -right, bottom)
            local w = math.max(100, self.head:GetWidth())
            self.child:SetWidth(w)
            for i, c in ipairs(self.cols) do
                local x2 = self.cols[i + 1] and self.cols[i + 1][2] or 1
                self.hl[i]:ClearAllPoints(); self.hl[i]:SetPoint("LEFT", self.head, "LEFT", c[2] * w, 0); self.hl[i]:SetWidth((x2 - c[2]) * w - 4)
            end
            for _, r in ipairs(self.rows) do
                for i, c in ipairs(self.cols) do
                    local x2 = self.cols[i + 1] and self.cols[i + 1][2] or 1
                    local fs = r.cells[i]; fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", c[2] * w, 0); fs:SetWidth((x2 - c[2]) * w - 4)
                end
                if r.span then r.cells[1]:SetWidth(w) end
            end
        end
        function g:Fill(data)
            for i, d in ipairs(data) do
                local r = self.rows[i]
                if not r then
                    r = CreateFrame("Frame", nil, self.child); r:SetHeight(self.rowH)
                    r:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowH); r:SetPoint("TOPRIGHT", 0, -(i - 1) * self.rowH)
                    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
                    r.cells = {}
                    for ci, c in ipairs(self.cols) do r.cells[ci] = T(r, 13, K.IVORY, nil, c[3] or "LEFT") end
                    r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(9, 9); r.dot:SetTexture("Interface\\Buttons\\WHITE8x8"); r.dot:Hide()
                    self.rows[i] = r
                end
                r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0)
                for ci = 1, #self.cols do
                    local col = d.colors and d.colors[ci] or K.IVORY
                    r.cells[ci]:SetText(d.texts[ci] or ""); r.cells[ci]:SetTextColor(col[1], col[2], col[3])
                end
                r.span = d.span
                if d.dotCol and d.dotAt then
                    r.dot:SetVertexColor(d.dotCol[1], d.dotCol[2], d.dotCol[3]); r.dot:ClearAllPoints()
                    r.dot:SetPoint("RIGHT", r.cells[d.dotAt], "LEFT", -6, 0); r.dot:Show()
                    r.cells[d.dotAt]:SetPoint("LEFT", r, "LEFT", 0, 0)
                else r.dot:Hide() end
                if r.btn then r.btn:Hide() end
                if d.btn then
                    if not r.btn then r.btn = abtn(r, d.btn, 96, self.rowH - 3, false) end
                    r.btn.label:SetText(d.btn); r.btn:SetScript("OnClick", d.fn); r.btn:ClearAllPoints(); r.btn:SetPoint("RIGHT", -2, 0); r.btn:Show()
                end
                r:Show()
            end
            for i = #data + 1, #self.rows do self.rows[i]:Hide() end
            self.child:SetHeight(math.max(1, #data * self.rowH))
        end
        return g
    end

    ------------------------------------------------------------ posts
    local posts = card(L["THIS WEEK'S POSTS"], "Interface\\Icons\\INV_Misc_Note_02")
    local check = abtn(posts, L["Check who's online"], 170, 32, false, function() EKO:CheckPatch() end,
        L["Lists who is online with OutlawOS and who is not, and refreshes the versions below."])
    check:SetPoint("TOPRIGHT", -18, -10)
    local function ptile(iconPath, title, sub, onClick, tipT)
        local b = CreateFrame("Button", nil, posts)
        local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.04, 0.09, 0.14, 0.85)
        for _, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local e = b:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.85, 0.66, 0.30, 0.40)
            e:SetPoint(pts[1]); e:SetPoint(pts[2]); if pts[3] then e:SetHeight(1) else e:SetWidth(1) end
        end
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.07); hl:SetAllPoints()
        b.ic = icon(b, iconPath, 36); b.ic:SetPoint("LEFT", 14, 0)
        b.t = T(b, 16, K.CREAM, "serifBold"); b.t:SetPoint("TOPLEFT", b.ic, "TOPRIGHT", 12, 4); b.t:SetText(title)
        b.s = T(b, 13, K.SOFT); b.s:SetPoint("TOPLEFT", b.t, "BOTTOMLEFT", 0, -4); b.s:SetText(sub or "")
        if onClick then b:SetScript("OnClick", onClick) end
        if tipT then tip(b, title, tipT) end
        return b
    end
    local tGaz = ptile("Interface\\Icons\\INV_Scroll_03", L["The Outlaw Gazette"], L["Open & copy for Discord"],
        function() EKO:ShowGazettePopup(EKO:Gazette()) end)
    local tEdit = ptile("Interface\\Icons\\INV_Feather_05", L["Edit Gazette"], L["(Co-GMs only)"], function() EKO:OpenGazetteEditor() end)
    local tLotw = ptile("Interface\\Icons\\INV_Misc_Map_01", L["Location of the Week"], L["Open editor"], function() EKO:EditLotw() end)
    local tHunt = ptile("Interface\\Icons\\INV_Crown_01", L["Bounty Hunter of the Month"], "", function()
        EKO:TextPopup(L["Crown the Bounty Hunter of the Month"], L["Type the Outlaw's name. It shows for everyone through this month."],
            "", function(t) t = strtrim(t or ""); if t ~= "" then EKO:SetHunter(t); refresh() end end)
    end, L["Click to crown a new Bounty Hunter of the Month."])
    Art.SetSerif(tHunt.s, 15, "", "serifBold")
    local tAnn = ptile("Interface\\Icons\\Ability_Warrior_BattleShout", L["Post Announcement"], L["6 second popup"],
        function() if GuildOS.Announcements then GuildOS.Announcements.OpenPopup() end end)
    local tiles = { tGaz, tEdit, tLotw, tHunt, tAnn }

    ------------------------------------------------------------ installed
    local inst = card(L["OUTLAWOS INSTALLED"], "Interface\\Icons\\INV_Misc_Gear_01")
    inst.sum = T(inst, 14, K.GOLD); inst.sum:SetPoint("LEFT", inst.title, "RIGHT", 18, -1)
    local instG = grid(inst, 50, { { L["Name"], 0 }, { L["Rank"], 0.33 }, { L["Online"], 0.53 }, { L["Version"], 0.67 }, { "", 0.88 } }, 21)

    ------------------------------------------------------------ install check
    local chk = card(L["INSTALL CHECK"], "Interface\\Icons\\INV_Misc_Spyglass_02", L["Sort and view members by addon status."])
    local lists = {}
    local function cbox(label, col)
        local b = CreateFrame("Frame", nil, chk)
        local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.04, 0.09, 0.14, 0.85)
        for _, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local e = b:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.85, 0.66, 0.30, 0.40)
            e:SetPoint(pts[1]); e:SetPoint(pts[2]); if pts[3] then e:SetHeight(1) else e:SetWidth(1) end
        end
        b.l = T(b, 16, K.CREAM, "serifBold", "CENTER"); b.l:SetPoint("TOP", 0, -12); b.l:SetText(label)
        b.v = T(b, 30, col, "serifBold", "CENTER"); b.v:SetPoint("TOP", b.l, "BOTTOM", 8, -6)
        b.dot = b:CreateTexture(nil, "ARTWORK"); b.dot:SetSize(12, 12); b.dot:SetTexture("Interface\\Buttons\\WHITE8x8"); b.dot:SetVertexColor(col[1], col[2], col[3])
        b.dot:SetPoint("RIGHT", b.v, "LEFT", -10, 0)
        b.show = abtn(b, L["Show list"], 120, 30, false); b.show:SetPoint("BOTTOM", 0, 12)
        return b
    end
    local bOn = cbox(L["On OutlawOS"], K.GREEN)
    local bGos = cbox(L["Still on GuildOS"], K.YEL)
    local bNo = cbox(L["No Addon Data"], K.RED)

    ------------------------------------------------------------ anniversaries
    local ann = card(L["LEDGER ANNIVERSARIES"], "Interface\\Icons\\INV_Misc_Gift_02")
    ann.when = T(ann, 13, K.SOFT); ann.when:SetPoint("LEFT", ann.title, "RIGHT", 14, -1); ann.when:SetText(L["Last 7 days"])
    local annG = grid(ann, 48, { { L["Name"], 0 }, { L["Tier"], 0.40 }, { L["Date"], 0.58 }, { "", 0.78 } }, 24)

    ------------------------------------------------------------ coming up / quote / strikes
    local up = card(L["COMING UP"], "Interface\\Icons\\INV_Misc_PocketWatch_01", L["Milestones in the next 14 days"])
    local upG = grid(up, 64, { { L["Name"], 0 }, { L["Tier"], 0.50 }, { L["Date"], 0.76 } }, 20)
    local quote = card(L["QUOTE THE CODE"], "Interface\\Icons\\INV_Scroll_05", L["Send a random Outlaw Code line to a member."])
    local qBox = box(quote, 220, L["Enter member name..."])
    local qBtn = abtn(quote, L["Send Quote"], 110, 30, true, function()
        local who = strtrim(qBox:GetText() or "")
        if who == "" then GuildOS:Print("Type who to whisper first.") return end
        local rules = EKO.CODE_RULES or {}
        local rr = rules[math.random(1, math.max(1, #rules))]
        if rr and SendChatMessage then SendChatMessage(rr.text, "WHISPER", nil, who) end
    end, L["Whispers the member one random line of the Outlaw Code."])
    local strikes = card(L["STRIKES"], "Interface\\Icons\\INV_Shield_05", L["Give a verbal, written or removal strike."])
    local sBox = box(strikes, 220, L["Enter member name..."])
    local sBtn = abtn(strikes, L["Add Strike"], 110, 30, true)
    local sHist = T(strikes, 15, K.CREAM, "serifBold"); sHist:SetText(L["Strike History"])
    local radios = {}
    for i, lab in ipairs({ L["Verbal"], L["Written"], L["Removal"] }) do
        local b = CreateFrame("Button", nil, strikes); b:SetSize(80, 20)
        b.ring = b:CreateTexture(nil, "ARTWORK"); b.ring:SetSize(14, 14); b.ring:SetPoint("LEFT")
        b.ring:SetTexture("Interface\\Buttons\\UI-RadioButton"); b.ring:SetTexCoord(0, 0.25, 0, 1)
        b.t = T(b, 13, ({ K.BLUE, K.YEL, K.RED })[i]); b.t:SetPoint("LEFT", b.ring, "RIGHT", 5, 0); b.t:SetText(lab)
        b:SetScript("OnClick", function() strikeLevel = i; refresh() end)
        radios[i] = b
    end
    local sView = abtn(strikes, L["View History"], 110, 26, false)
    sBtn:SetScript("OnClick", function()
        local who = strtrim(sBox:GetText() or "")
        if who == "" then GuildOS:Print("Type the member's name first.") return end
        local lvl = strikeLevel
        EKO:TextPopup(string.format(L["%s for %s"], EKO.STRIKE_LEVELS[lvl] or "Strike", who), L["The reason (optional), then Save."], "",
            function(reason) EKO:AddStrike(who, lvl, reason or ""); sBox:SetText(""); refresh() end)
    end)
    sView:SetScript("OnClick", function()
        local rows = {}
        local names = {}
        for n in pairs(EKO:Strikes()) do names[#names + 1] = n end
        table.sort(names)
        for _, n in ipairs(names) do
            for si, s in ipairs(EKO:Strikes()[n] or {}) do
                rows[#rows + 1] = { text = string.format("%s  -  %s  -  %s  (%s, %s)", n, EKO.STRIKE_LEVELS[s.level] or "?",
                    (s.reason and s.reason ~= "") and s.reason or "no reason", (s.by or "?"):match("^(%S+)") or "?", date("%b %d", s.at or 0)),
                    btn = L["Remove"], fn = function()
                        GuildOS:ShowDialog("EKO_CONFIRM_REMOVE_STRIKE", string.format("Remove the %s for %s? This can't be undone.",
                            (EKO.STRIKE_LEVELS[s.level] or "strike"):lower(), n), nil, { name = n, i = si })
                    end }
            end
        end
        deskList(L["Strike History"], rows)
    end)

    ------------------------------------------------------------ quick links + motto
    local links = card(L["QUICK LINKS & SETUP"], "Interface\\Icons\\INV_Misc_Gear_02")
    local function openTab(id, sub)
        local W2 = GuildOS.UI and GuildOS.UI.OpenWindow
        if W2 then pcall(W2, GuildOS.UI, id, sub) end
    end
    local linkBtns = {
        abtn(links, L["Guild Settings"], 130, 32, false, function() openTab("settings") end, L["Opens the Settings tab."]),
        abtn(links, L["Officer Roles"], 130, 32, false, function() if EKO.openSub then EKO.openSub("circle") end end, L["Opens People > Inner Circle, where leadership roles are assigned."]),
        abtn(links, L["Rank Permissions"], 140, 32, false, function() if EKO.openSub then EKO.openSub("office") end end, L["Opens The Office, where the officer ranks and trials are set (Guild Master, GM Alt and Co-GM)."]),
        abtn(links, L["Addon Setup"], 120, 32, false, function() openTab("settings") end, L["Opens the Settings tab."]),
        abtn(links, L["Export Data"], 120, 32, false, function() openTab("web") end, L["Opens the Web tab, where the guild's data goes to guildos.me."]),
        abtn(links, L["Recruit Ads"], 120, 32, false, function()
            local rows = {}
            for _, ad in ipairs(EKO.RECRUIT_ADS or {}) do
                rows[#rows + 1] = { text = ad, btn = L["To chat"], fn = function() ChatFrame_OpenChat(ad) end }
            end
            deskList(L["Recruit Ads"], rows)
        end, L["The rotating recruit ads, each ready to drop into the chat box."]),
    }
    local motto = Art.Ornate(root, 18)
    local mT = T(motto, 18, K.CREAM, "italic", "CENTER"); mT:SetPoint("CENTER"); mT:SetText("\226\128\156Free by choice, bound by bond.\226\128\157")
    local f1 = icon(motto, "Interface\\Icons\\INV_Feather_05", 26); f1:SetPoint("LEFT", 22, 0)
    local f2 = icon(motto, "Interface\\Icons\\INV_Feather_05", 26); f2:SetPoint("RIGHT", -22, 0)

    ------------------------------------------------------------ layout
    local function layout()
        local W, H = root:GetWidth(), root:GetHeight()
        if not W or W < 300 or not H or H < 300 then return end
        local G = 10
        local postsH, botH, midLowH = 116, 74, 172
        posts:ClearAllPoints(); posts:SetPoint("TOPLEFT", 0, 0); posts:SetPoint("TOPRIGHT", 0, 0); posts:SetHeight(postsH)
        local tw = math.floor((W - 36 - 4 * 10) / 5)
        for i, t in ipairs(tiles) do
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", posts, "TOPLEFT", 18 + (i - 1) * (tw + 10), -48); t:SetSize(tw, 56)
            t.t:SetWidth(tw - 64); t.s:SetWidth(tw - 64)
        end
        local leftW = math.floor((W - G) * 0.555)
        local rightW = W - G - leftW
        local top = postsH + G
        local midH = H - top - G - botH - G - midLowH
        inst:ClearAllPoints(); inst:SetPoint("TOPLEFT", 0, -top); inst:SetSize(leftW, midH)
        chk:ClearAllPoints(); chk:SetPoint("TOPRIGHT", 0, -top); chk:SetSize(rightW, math.floor(midH * 0.48))
        ann:ClearAllPoints(); ann:SetPoint("TOPRIGHT", chk, "BOTTOMRIGHT", 0, -G); ann:SetSize(rightW, midH - math.floor(midH * 0.48) - G)
        local lowTop = top + midH + G
        local half = math.floor((leftW - G) / 2)
        up:ClearAllPoints(); up:SetPoint("TOPLEFT", 0, -lowTop); up:SetSize(half, midLowH)
        quote:ClearAllPoints(); quote:SetPoint("TOPLEFT", up, "TOPRIGHT", G, 0); quote:SetSize(leftW - G - half, midLowH)
        strikes:ClearAllPoints(); strikes:SetPoint("TOPRIGHT", 0, -lowTop); strikes:SetSize(rightW, midLowH)
        links:ClearAllPoints(); links:SetPoint("BOTTOMLEFT", 0, 0); links:SetSize(math.floor(W * 0.63), botH)
        motto:ClearAllPoints(); motto:SetPoint("BOTTOMRIGHT", 0, 0); motto:SetSize(W - math.floor(W * 0.63) - G, botH)
        -- install boxes
        local bw = math.floor((rightW - 36 - 2 * 12) / 3)
        for i, b in ipairs({ bOn, bGos, bNo }) do
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", chk, "TOPLEFT", 18 + (i - 1) * (bw + 12), -64); b:SetSize(bw, math.max(110, chk:GetHeight() - 80))
        end
        -- quote / strikes rows
        qBox:ClearAllPoints(); qBox:SetPoint("BOTTOMLEFT", 18, 18); qBox:SetWidth(math.max(120, quote:GetWidth() - 36 - 120))
        qBtn:ClearAllPoints(); qBtn:SetPoint("LEFT", qBox, "RIGHT", 10, 0)
        local histX = math.floor(rightW * 0.60)
        sBox:ClearAllPoints(); sBox:SetPoint("BOTTOMLEFT", 18, 18); sBox:SetWidth(math.max(120, histX - 18 - 130))
        sBtn:ClearAllPoints(); sBtn:SetPoint("LEFT", sBox, "RIGHT", 10, 0)
        sHist:ClearAllPoints(); sHist:SetPoint("TOPLEFT", strikes, "TOPLEFT", histX + 10, -16)
        for i, r in ipairs(radios) do r:ClearAllPoints(); r:SetPoint("TOPLEFT", strikes, "TOPLEFT", histX + 10 + (i - 1) * 82, -44) end
        sView:ClearAllPoints(); sView:SetPoint("BOTTOMRIGHT", -18, 18)
        -- links row
        local x = 18
        local avail = links:GetWidth() - 36
        local per = math.floor((avail - (#linkBtns - 1) * 8) / #linkBtns)
        for _, b in ipairs(linkBtns) do b:ClearAllPoints(); b:SetWidth(per); b:SetPoint("BOTTOMLEFT", links, "BOTTOMLEFT", x, 10); x = x + per + 8 end
        links.title:ClearAllPoints(); links.title:SetPoint("TOPLEFT", 56, -10); links.ic:ClearAllPoints(); links.ic:SetPoint("TOPLEFT", 16, -8); links.ic:SetSize(24, 24)
        instG:Place(18, 18, 16); annG:Place(18, 18, 14); upG:Place(18, 18, 12)
    end
    root:SetScript("OnSizeChanged", layout)

    ------------------------------------------------------------ fill
    refresh = function()
        if not EKO:DB() then return end
        local officer = GuildOS:IsOfficer()
        -- posts
        local hunter = EKO:Hunter()
        local current = (hunter and hunter.month == crownKey()) and hunter.name or nil
        tHunt.s:SetText(current or L["Nobody crowned"]); tHunt.s:SetTextColor(K.GOLD[1], K.GOLD[2], K.GOLD[3])
        tEdit:SetShown(EKO:CanEditAbout() and true or false)
        tAnn:SetShown(GuildOS.Announcements ~= nil and GuildOS.Announcements.CanPost() and true or false)
        tLotw:SetEnabled(officer); tHunt:SetEnabled(officer)

        -- leaders and their versions
        local LEAD_RANKS = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true,
            ["recruiter"] = true, ["herald"] = true, ["raid marshal"] = true }
        local seen = {}
        for _, u in ipairs(EKO:PatchUsers()) do seen[short(u.name)] = u end
        local users = {}
        for name, m in pairs(EKO:Roster()) do
            if EKO:IsLeader(name) or (m.rank and LEAD_RANKS[m.rank:lower()]) then
                local rec = seen[name] or {}
                users[#users + 1] = { name = name, m = m, online = m.online, rank = m.rank, v = rec.v }
            end
        end
        table.sort(users, function(a, b)
            if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
            return a.name < b.name
        end)
        local CURRENT = EKO.PATCH_VERSION
        local onl, cur = 0, 0
        local data = {}
        for _, u in ipairs(users) do
            if u.online then onl = onl + 1 end
            if u.v == CURRENT then cur = cur + 1 end
            local status, sc = "current", K.GREEN
            if not u.v then status, sc = "NOT INSTALLED", K.RED elseif u.v ~= CURRENT then status, sc = "UPDATE OutlawOS", K.RED end
            data[#data + 1] = { texts = { u.m and classColored(u.m) or u.name, u.rank or "?", u.online and "Online" or "Offline", status, u.v and ("v" .. tostring(u.v)) or "-" },
                colors = { K.IVORY, K.SOFT, u.online and K.GREEN or K.SOFT, sc, K.SOFT } }
        end
        if #data == 0 then data[1] = { texts = { "No leaders found in the roster." }, colors = { K.SOFT }, span = true } end
        instG:Fill(data)
        inst.sum:SetText(string.format("%d of %d leaders current  \226\128\162  %d online now", cur, #users, onl))

        -- install check
        local recent = now() - EKO.PATCH_RECENT_DAYS * DAY
        local checked = {}
        for _, u in ipairs(EKO:PatchUsers()) do if u.at and u.at >= recent then checked[short(u.name)] = true end end
        local lOn, lGos, lNo = {}, {}, {}
        for name, m in pairs(EKO:Roster()) do
            local mem = EKO:MemberRecord(name, m.full)
            local row = { name = name, online = m.online, v = mem and mem.addonVersion }
            if checked[name] then lOn[#lOn + 1] = row elseif mem and mem.addonVersion then lGos[#lGos + 1] = row else lNo[#lNo + 1] = row end
        end
        local function sorted(list) table.sort(list, function(a, b) if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end return a.name < b.name end) return list end
        local function showList(title, list, withV)
            local rows = {}
            for _, u in ipairs(sorted(list)) do
                rows[#rows + 1] = { text = u.name .. (withV and u.v and ("   GuildOS v" .. tostring(u.v)) or "") .. "   " .. (u.online and "|cff5fd45fonline|r" or "|cff999999offline|r") }
            end
            deskList(title, rows)
        end
        bOn.v:SetText(tostring(#lOn)); bGos.v:SetText(tostring(#lGos)); bNo.v:SetText(tostring(#lNo))
        bOn.show:SetScript("OnClick", function() showList(L["On OutlawOS"] .. " (" .. #lOn .. ")", lOn) end)
        bGos.show:SetScript("OnClick", function() showList(L["Still on GuildOS"] .. " (" .. #lGos .. ")", lGos, true) end)
        bNo.show:SetScript("OnClick", function() showList(L["No Addon Data"] .. " (" .. #lNo .. ")", lNo) end)

        -- anniversaries (last 7 days), with Shout out
        local ad = {}
        for _, a in ipairs(EKO:Anniversaries()) do
            ad[#ad + 1] = { texts = { a.name, annText(a.days), date("%b %d", a.at), "" }, colors = { K.IVORY, K.CREAM, K.SOFT, K.IVORY },
                btn = L["Shout out"], fn = function()
                    ChatFrame_OpenChat(string.format("/g Happy Ledger anniversary %s! %s with the Outlaws. Free by choice, bound by bond!", a.name, annText(a.days)))
                end }
        end
        if #ad == 0 then ad[1] = { texts = { "No anniversaries in the last 7 days." }, colors = { K.SOFT }, span = true } end
        annG:Fill(ad)

        -- coming up
        local ud = {}
        for _, a in ipairs(EKO:UpcomingAnniversaries(14)) do
            ud[#ud + 1] = { texts = { a.name, annText(a.days), date("%b %d", a.at) }, colors = { K.IVORY, K.CREAM, K.SOFT } }
        end
        if #ud == 0 then ud[1] = { texts = { "No upcoming milestones." }, colors = { K.SOFT }, span = true } end
        upG:Fill(ud)

        -- strikes
        for i, r in ipairs(radios) do r.ring:SetTexCoord(i == strikeLevel and 0.25 or 0, i == strikeLevel and 0.5 or 0.25, 0, 1) end
        sBox:SetShown(officer); sBtn:SetShown(officer); sView:SetShown(officer)
        for _, r in ipairs(radios) do r:SetShown(officer) end
        if strikes.sub then strikes.sub:SetText(officer and L["Give a verbal, written or removal strike."] or L["Officers only."]) end
        layout()
    end

    refreshers.desk = function() if panel:IsVisible() and not typingIn(panel) then refresh() end end
    return refresh
end

function EKO:BuildDeskSub(panel)
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.Art.Ornate then
        local ok, res = pcall(buildDeskArt, panel)
        if ok and res then return res end
        GuildOS:Print("OutlawOS Outlaw Desk (art): " .. tostring(res))
        for _, k in ipairs({ panel:GetChildren() }) do k:Hide() end
    end
    local UI, C = GuildOS.UI, GuildOS.Colors
    local _, child = makeList(panel, "GuildOSEKODeskScroll", 0)
    local stillOpen = false -- the install check's "still on GuildOS" list starts closed
    local onOpen, noOpen = false, false -- and so do the "on OutlawOS" and "no addon data" lists
    local refresh
    refresh = function()
        if not EKO:DB() then return end
        clear(child)
        local width = math.max(400, (child:GetWidth() or 0) > 1 and child:GetWidth() or 760)
        local y = 0
        local officer = GuildOS:IsOfficer()

        -- Weekly posts
        sectionAt(child, "THIS WEEK'S POSTS", y, true); y = y + 26
        local row = CreateFrame("Frame", nil, child)
        row:SetHeight(24); row:SetPoint("TOPLEFT", 0, -y); row:SetPoint("TOPRIGHT", 0, -y)
        local b1 = btn(row, "The Outlaw Gazette", 150, function() EKO:ShowGazettePopup(EKO:Gazette()) end)
        b1:SetPoint("LEFT", 0, 0)
        local canEdit = EKO:CanEditAbout()
        local bEdit = btn(row, "Edit Gazette", 110, function() EKO:OpenGazetteEditor() end)
        bEdit:SetPoint("LEFT", b1, "RIGHT", 6, 0)
        if not canEdit then bEdit:Hide() end
        local b2 = btn(row, "Location of the Week", 160, function()
            local l = EKO:Lotw()
            EKO:TextPopup("Location of the Week", "One line per spot and one per finders list:  Easy: <hint>  and  Easy finders: Name, Name  (Medium, Hard the same).",
                l and l.text or "Easy: \nEasy finders: \nMedium: \nMedium finders: \nHard: \nHard finders: ", function(t) EKO:SaveLotw(t) end)
        end)
        b2:SetPoint("LEFT", canEdit and bEdit or b1, "RIGHT", 6, 0)
        local hbox = input(row, 180, "Bounty Hunter of the Month")
        hbox:SetPoint("LEFT", b2, "RIGHT", 16, 0)
        EKO.AttachNameSuggest(hbox)
        local b3 = btn(row, "Crown", 70, function() EKO:SetHunter(hbox:GetText()) end)
        b3:SetPoint("LEFT", hbox, "RIGHT", 6, 0)
        local h = EKO:Hunter()
        local ht = txt(row, (h and h.month == crownKey()) and ("Showing: " .. GOLDC .. h.name .. "|r") or "", 0, 4, 220, 11)
        ht:ClearAllPoints(); ht:SetPoint("LEFT", b3, "RIGHT", 10, 0)
        -- Opens the announcement popup (Modules/Announcements.lua); hidden for recruiters, who cannot post.
        local bPost = btn(row, "Post Announcement", 150, function() GuildOS.Announcements.OpenPopup() end)
        bPost:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        if not (GuildOS.Announcements and GuildOS.Announcements.CanPost()) then bPost:Hide() end
        y = y + 32

        -- Who has OutlawOS: every leader (the Leadership tab's list and the roster's Leadership ranks), with
        -- the version they check in with. A leader who has never checked in shows NOT INSTALLED; any version
        -- other than this release is out of date.
        local LEAD_RANKS = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true,
            ["recruiter"] = true, ["herald"] = true, ["raid marshal"] = true }
        local seen = {}
        for _, u in ipairs(EKO:PatchUsers()) do seen[short(u.name)] = u end
        local users = {}
        for name, m in pairs(EKO:Roster()) do
            if EKO:IsLeader(name) or (m.rank and LEAD_RANKS[m.rank:lower()]) then
                local rec = seen[name] or {}
                users[#users + 1] = { name = name, m = m, online = m.online, rank = m.rank, v = rec.v, at = rec.at }
            end
        end
        table.sort(users, function(a, b)
            if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
            return a.name < b.name
        end)
        local CURRENT = EKO.PATCH_VERSION
        local onl, current = 0, 0
        for _, u in ipairs(users) do
            if u.online then onl = onl + 1 end
            if u.v == CURRENT then current = current + 1 end
        end
        local wh = sectionAt(child, string.format("OutlawOS INSTALLED  ·  %d of %d leaders current, %d online now", current, #users, onl), y)
        local chk = btn(wh, "Check who's online", 140, function() EKO:CheckPatch() end)
        chk:SetPoint("TOPRIGHT", 0, 2)
        y = y + 26
        if #users == 0 then txt(child, "No leaders found in the roster.", 0, y, width, 12, C.textSoft); y = y + 22 end
        for i, u in ipairs(users) do
            local r = newRow(child, y, i, 22)
            cell(r, u.m and classColored(u.m) or u.name, 8, 200)
            cell(r, u.rank or (GREY .. "not in roster|r"), 215, 140, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            cell(r, u.online and (GREEN .. "online|r") or (GREY .. "offline|r"), 360, 70)
            if not u.v then
                cell(r, GuildOS.Esc("ff6060") .. "NOT INSTALLED|r", 435, 150)
            elseif u.v == CURRENT then
                cell(r, GREEN .. "current|r", 435, 150)
            else
                cell(r, GuildOS.Esc("ff6060") .. "UPDATE OutlawOS|r", 435, 150)
            end
            cell(r, u.v and ("v" .. tostring(u.v)) or "", 590, 200, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            y = y + 24
        end
        txt(child, "Each leader's version is the one they check in with at login. NOT INSTALLED means no check-in yet; UPDATE OutlawOS means an older version.", 0, y + 2, width, 10, C.textSoft)
        y = y + 26

        -- Install check: every guild member. A check-in in the last EKO.PATCH_RECENT_DAYS days is OutlawOS; a
        -- member the guild's addon sync shows on GuildOS without one is still on GuildOS; the rest show no addon.
        local recent = now() - EKO.PATCH_RECENT_DAYS * DAY
        local checked = {}
        for _, u in ipairs(EKO:PatchUsers()) do
            if u.at and u.at >= recent then checked[short(u.name)] = u end
        end
        local still, onOutlaw, noAddon = {}, {}, {}
        for name, m in pairs(EKO:Roster()) do
            local mem = EKO:MemberRecord(name, m.full)
            if checked[name] then
                onOutlaw[#onOutlaw + 1] = { name = name, m = m, online = m.online }
            elseif mem and mem.addonVersion then
                still[#still + 1] = { name = name, m = m, online = m.online, v = mem.addonVersion }
            else
                noAddon[#noAddon + 1] = { name = name, m = m, online = m.online }
            end
        end
        local function byOnline(a, b)
            if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
            return a.name < b.name
        end
        table.sort(still, byOnline)
        table.sort(onOutlaw, byOnline)
        table.sort(noAddon, byOnline)
        -- A list of members behind a Show list button, the same as the Still on GuildOS list.
        local function memberList(title, list, open, onToggle, extra)
            sectionAt(child, title, y); y = y + 26
            if #list == 0 then
                txt(child, "None.", 0, y, width, 12, C.textSoft); y = y + 22
            else
                local toggle = CreateFrame("Frame", nil, child)
                toggle:SetHeight(24); toggle:SetPoint("TOPLEFT", 0, -y); toggle:SetPoint("TOPRIGHT", 0, -y)
                local tb = btn(toggle, (open and "Hide list" or "Show list") .. "  (" .. #list .. ")", 150, onToggle)
                tb:SetPoint("LEFT", 0, 0)
                y = y + 30
                if open then
                    for i, u in ipairs(list) do
                        local r = newRow(child, y, i, 22)
                        cell(r, u.m and classColored(u.m) or u.name, 8, 200)
                        if extra then cell(r, extra(u), 215, 200) end
                        cell(r, u.online and (GREEN .. "online|r") or (GREY .. "offline|r"), 430, 70)
                        y = y + 24
                    end
                end
            end
            y = y + 8
        end
        sectionAt(child, string.format("INSTALL CHECK  ·  %d on OutlawOS, %d still on GuildOS, %d no addon", #onOutlaw, #still, #noAddon), y)
        y = y + 26
        local inote = txt(child, "On OutlawOS: a check-in in the last " .. EKO.PATCH_RECENT_DAYS .. " days. Still on GuildOS: the guild's addon sync shows GuildOS and no recent check-in. Use Check who's online above to refresh.", 0, y, width, 10, C.textSoft)
        y = y + (inote:GetStringHeight() or 12) + 10
        if #still == 0 then
            txt(child, "Nobody is still on GuildOS.", 0, y, width, 12, C.textSoft); y = y + 22
        else
            local toggle = CreateFrame("Frame", nil, child)
            toggle:SetHeight(24); toggle:SetPoint("TOPLEFT", 0, -y); toggle:SetPoint("TOPRIGHT", 0, -y)
            local tb = btn(toggle, (stillOpen and "Hide list" or "Show list") .. "  (" .. #still .. ")", 150, function()
                stillOpen = not stillOpen
                refresh()
            end)
            tb:SetPoint("LEFT", 0, 0)
            y = y + 30
            if stillOpen then
                for i, u in ipairs(still) do
                    local r = newRow(child, y, i, 22)
                    cell(r, u.m and classColored(u.m) or u.name, 8, 200)
                    cell(r, GuildOS.Esc("ff6060") .. "GuildOS|r  v" .. tostring(u.v), 215, 200)
                    cell(r, u.online and (GREEN .. "online|r") or (GREY .. "offline|r"), 430, 70)
                    y = y + 24
                end
            end
        end
        y = y + 8
        memberList("ON OUTLAWOS  ·  " .. #onOutlaw, onOutlaw, onOpen, function()
            onOpen = not onOpen
            refresh()
        end)
        memberList("NO ADDON DATA  ·  " .. #noAddon, noAddon, noOpen, function()
            noOpen = not noOpen
            refresh()
        end)

        -- Anniversaries
        -- Milestones grouped by tier: a heading with a count, then the first few names and "and N more".
        local function annSection(title, list, emptyText, showShout)
            sectionAt(child, title, y); y = y + 26
            if #list == 0 then txt(child, emptyText, 0, y, width, 12, C.textSoft); y = y + 22; return end
            local byDays, order = {}, {}
            for _, a in ipairs(list) do
                if not byDays[a.days] then byDays[a.days] = {}; order[#order + 1] = a.days end
                table.insert(byDays[a.days], a)
            end
            table.sort(order)
            for _, d in ipairs(order) do
                local g = byDays[d]
                txt(child, GOLDC .. annText(d) .. "|r  ·  " .. #g .. " member" .. (#g == 1 and "" or "s"), 0, y, width, 12, C.text)
                y = y + 18
                for i = 1, math.min(5, #g) do
                    local a = g[i]
                    local r = newRow(child, y, i, 24)
                    cell(r, a.name, 8, 220)
                    cell(r, date("%b %d", a.at), 240, 80, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                    if showShout then
                        local s = btn(r, "Shout out", 80, function()
                            ChatFrame_OpenChat(string.format("/g Happy Ledger anniversary %s! %s with the Outlaws. Free by choice, bound by bond!", a.name, annText(a.days)))
                        end)
                        s:SetPoint("RIGHT", -8, 0)
                    end
                    y = y + 26
                end
                if #g > 5 then txt(child, string.format("... and %d more.", #g - 5), 0, y, width, 11, C.textSoft); y = y + 18 end
                y = y + 6
            end
        end
        annSection("LEDGER ANNIVERSARIES  ·  last 7 days", EKO:Anniversaries(), "No anniversaries this week.", true)
        annSection("COMING UP  ·  next 14 days", EKO:UpcomingAnniversaries(14), "Nobody reaches a milestone in the next 14 days.", false)

        -- Quote the Code
        y = y + 12
        local qh = sectionAt(child, "QUOTE THE CODE", y)
        local qbox = input(qh, 200, "Member to whisper")
        qbox:SetPoint("TOPRIGHT", 0, 4)
        y = y + 28
        for i, rule in ipairs(EKO.CODE_RULES) do
            local r = newRow(child, y, i, 24)
            cell(r, rule.text, 8, math.max(150, width - 110), C.textSoft.r, C.textSoft.g, C.textSoft.b)
            local w = btn(r, "Whisper", 80, function()
                local who = strtrim(qbox:GetText() or "")
                if who == "" then GuildOS:Print("Type who to whisper in the box above.") return end
                if SendChatMessage then SendChatMessage(rule.text, "WHISPER", nil, who) end
            end)
            w:SetPoint("RIGHT", -8, 0)
            y = y + 26
        end

        -- Strikes
        y = y + 12
        sectionAt(child, "STRIKES  ·  officers only", y); y = y + 26
        if not officer then
            txt(child, "Officers only.", 0, y, width, 12, C.textSoft); y = y + 22
        else
            local srow = CreateFrame("Frame", nil, child)
            srow:SetHeight(24); srow:SetPoint("TOPLEFT", 0, -y); srow:SetPoint("TOPRIGHT", 0, -y)
            local nbox = input(srow, 170, "Member")
            nbox:SetPoint("LEFT", 0, 0)
            local rbox = input(srow, math.max(150, width - 170 - 3 * 130 - 30), "Reason")
            rbox:SetPoint("LEFT", nbox, "RIGHT", 6, 0)
            local prev = rbox
            local levelBtns = {}
            for li, lvl in ipairs(EKO.STRIKE_LEVELS) do
                local b = btn(srow, lvl, 124, function()
                    if strtrim(nbox:GetText() or "") == "" then GuildOS:Print("Type the member's name first.") return end
                    EKO:AddStrike(nbox:GetText(), li, rbox:GetText())
                end)
                b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
                levelBtns[#levelBtns + 1] = b
                prev = b
            end
            -- The three buttons wait for a name: they stay dim until the Member box has text.
            local function paintLevelBtns()
                local ready = strtrim(nbox:GetText() or "") ~= ""
                for _, b in ipairs(levelBtns) do
                    b:SetEnabled(ready)
                    b:SetAlpha(ready and 1 or 0.4)
                end
            end
            nbox:SetScript("OnTextChanged", paintLevelBtns)
            paintLevelBtns()
            y = y + 32
            local names = {}
            for n in pairs(EKO:Strikes()) do names[#names + 1] = n end
            table.sort(names)
            if #names == 0 then txt(child, "No strikes on record.", 0, y, width, 12, C.textSoft); y = y + 22 end
            local i = 0
            local WHITE8 = "Interface\\Buttons\\WHITE8x8"
            local BADGE = {   -- verbal blue, written gold, removal red
                [1] = { 0.55, 0.72, 0.95 },
                [2] = { 1.00, 0.82, 0.38 },
                [3] = { 1.00, 0.38, 0.38 },
            }
            local AUTHOR_W, DATE_W = 130, 80
            for _, n in ipairs(names) do
                local list = EKO:Strikes()[n]
                for si, s in ipairs(list) do
                    i = i + 1
                    local r = newRow(child, y, i, 24)
                    -- The name on a member's first strike, with a count; repeat rows show the name dimmed.
                    if si == 1 then
                        local label = n .. (#list > 1 and ("  (" .. #list .. " strikes)") or "")
                        cell(r, label, 8, 170)
                    else
                        cell(r, n, 8, 170, 0.55, 0.55, 0.55)
                    end
                    -- The level as a coloured badge, so the three kinds read apart at a glance.
                    local c = BADGE[s.level] or { 0.6, 0.6, 0.6 }
                    local bd = CreateFrame("Frame", nil, r, "BackdropTemplate")
                    bd:SetSize(124, 18)
                    bd:SetPoint("LEFT", 185, 0)
                    bd:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
                    bd:SetBackdropColor(c[1], c[2], c[3], 0.18)
                    bd:SetBackdropBorderColor(c[1], c[2], c[3], 0.8)
                    local bt = GuildOS.UI:CreateText(bd, EKO.STRIKE_LEVELS[s.level] or "?", 10, c[1], c[2], c[3])
                    bt:SetPoint("CENTER")
                    -- Reason, then the officer's first name and the date, each in its own column.
                    cell(r, s.reason ~= "" and s.reason or GREY .. "(no reason)|r", 320, math.max(100, width - 584))
                    cell(r, (s.by or "?"):match("^(%S+)") or "?", width - 172, AUTHOR_W, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                    cell(r, date("%b %d", s.at or 0), width - 256, DATE_W, C.textSoft.r, C.textSoft.g, C.textSoft.b)
                    local x = btn(r, "X", 26, function()
                        GuildOS:ShowDialog("EKO_CONFIRM_REMOVE_STRIKE",
                            string.format("Remove the %s for %s? This can't be undone.", (EKO.STRIKE_LEVELS[s.level] or "strike"):lower(), n),
                            nil, { name = n, i = si })
                    end)
                    x:SetPoint("RIGHT", -8, 0)
                    GuildOS.UI:AddTooltip(x, "Remove this strike", { "Asks first, then removes only this one." })
                    y = y + 26
                end
            end
            txt(child, "Strikes sync to officers with OutlawOS only. Members never receive them.", 0, y + 4, width, 10, C.textSoft)
            y = y + 26
        end

        -- Recruit ads
        y = y + 12
        sectionAt(child, "RECRUIT ADS  ·  rotate them so they don't look copy-pasted", y); y = y + 26
        for i, ad in ipairs(EKO.RECRUIT_ADS) do
            local r = newRow(child, y, i, 1)
            local t = txt(r, ad, 8, 5, math.max(150, width - 230), 11, C.textSoft)
            local h2 = math.max(28, (t:GetStringHeight() or 14) + 10)
            r:SetHeight(h2)
            local use = btn(r, "Use in OutlawOS", 110, function()
                local info = GuildOS.db and GuildOS.db.guildRecruitment
                if type(info) == "table" then info.message = ad; GuildOS:Print("EKO: OutlawOS recruit message updated.") else GuildOS:Print("Set up Recruitment once first.") end
            end)
            use:SetPoint("RIGHT", -8, 0)
            local chat = btn(r, "To chat box", 96, function() ChatFrame_OpenChat(ad) end)
            chat:SetPoint("RIGHT", use, "LEFT", -6, 0)
            y = y + h2 + 2
        end
        child:SetHeight(y + 20)
    end
    refreshers.desk = function() if panel:IsVisible() and not typingIn(panel) then refresh() end end
    return refresh
end

-- /eko sound: the login sound on or off.
EKO.extraSlash = function(cmd, rest)
    if cmd == "theme" then
        if GuildOS.Style and GuildOS.Style.LOCKED then
            GuildOS:Print("EKO: themes are locked to the Outlaw theme for now.")
            return true
        end
        local arg = strtrim(rest or ""):lower()
        local on = arg == "on" or (arg == "" and not EKO.themeOn)
        if arg == "off" then on = false end
        GuildOSDB.ekoThemeOff = not on
        EKO:ApplyTheme(on)
        EKO:ApplyFonts(on)
        GuildOS:Print("EKO: Leather & Parchment theme " .. (on and "on" or "off") .. ". Type /reload to repaint every window.")
        return true
    end
    if cmd == "entrance" then
        local db = EKO:DB()
        if (rest or ""):lower():match("test") then EKO:Entrance(true) return true end
        db.noEntrance = not db.noEntrance
        GuildOS:Print("EKO: the Matriarch's entrance sound and kneel " .. (db.noEntrance and "off" or "on") .. ". /eko entrance test tries it now.")
        return true
    end
    if cmd == "goals" then
        if GuildOS:IsOfficer() then EKO:EditGoals() else
            local out = {}
            for _, g in ipairs(EKO:GoalProgress()) do out[#out + 1] = string.format("%s %d/%d", g.label, g.cur, g.target) end
            GuildOS:Print(#out > 0 and ("Guild goals: " .. table.concat(out, ", ")) or "No guild goals are set.")
        end
        return true
    end
    if cmd == "px" then
        if GuildOS.Aux then GuildOS.Aux:Px(strtrim(rest or "")) end
        return true
    end
    if cmd == "ksnew" then
        -- /eko ksnew [keepsake id, or a rarity]: preview the keepsake unlock pop-up
        local arg = strtrim(rest or ""):lower()
        local K, KU = GuildOS.Keepsakes, GuildOS.KeepsakeUnlock
        if not (K and KU) then return true end
        local pick
        if K.BY_ID[arg] then pick = arg
        else
            for _, c in ipairs(K.CATALOG) do if c.rarity == arg then pick = c.id; break end end
        end
        KU:Show(pick or "ticket")
        return true
    end
    if cmd == "afkscreen" then
        local arg = strtrim(rest or ""):lower()
        if arg == "test" or arg == "test night" then
            if GuildOS.AFKScreen then GuildOS.AFKScreen:Show(true, { night = arg == "test night" }) end
            return true
        end
        local wmin = arg:match("^test winter%s*(%d*)$")
        if wmin then
            -- /eko afkscreen test winter [minutes]: the winter look with the snow already piled as if you had been away that long
            if GuildOS.AFKScreen then GuildOS.AFKScreen:Show(true, { winter = true, awayMin = tonumber(wmin) or 0 }) end
            return true
        end
        local xw = arg:match("^test%s+(%w+)$")
        if xw then
            if GuildOS.AFKScreen then GuildOS.AFKScreen:Show(true, { winter = true, x = xw }) end
            return true
        end
        if arg == "dim" then
            local d = EKO:DB()
            d.noAFKDim = not d.noAFKDim or nil
            GuildOS:Print("EKO: the AFK screen dimming (late at night and after 30 minutes away) is " .. (d.noAFKDim and "off" or "on") .. ". /eko afkscreen test night previews it.")
            return true
        end
        local db = EKO:DB()
        db.noAFKScreen = not db.noAFKScreen or nil
        GuildOS:Print("EKO: the OutlawOS AFK screen is " .. (db.noAFKScreen and "off" or "on") .. ". /eko afkscreen test shows it now.")
        return true
    end
    if cmd == "raffledraw" then
        local arg = strtrim(rest or ""):lower()
        if arg == "test" then
            if GuildOS.RaffleDraw then GuildOS.RaffleDraw:Test() end
            return true
        end
        local db = EKO:DB()
        db.noRaffleDraw = not db.noRaffleDraw or nil
        GuildOS:Print("EKO: the raffle draw popup is " .. (db.noRaffleDraw and "off" or "on") .. ". /eko raffledraw test plays a sample.")
        return true
    end
    if cmd == "marketdebug" then
        local M = GuildOS.Market
        if M and M.Debug then M.Debug() else GuildOS:Print("EKO: open the Marketplace tab first, then run this again.") end
        return true
    end
    if cmd == "push" then EKO:PushBoard() return true end
    if cmd == "zoneprompt" then
        local db = EKO:DB()
        db.noZonePrompt = not db.noZonePrompt or nil
        GuildOS:Print("EKO: new-zone recruiting prompt " .. (db.noZonePrompt and "off" or "on") .. ".")
        return true
    end
    if cmd == "banner" then
        local db = EKO:DB()
        if (rest or ""):lower():match("test") then EKO:ShowBanner() return true end
        db.noBanner = not db.noBanner
        GuildOS:Print("EKO: login banner " .. (db.noBanner and "off" or "on") .. ". /eko banner test shows it now.")
        return true
    end
    if cmd == "matriarch" then
        local db = EKO:DB()
        local a = (rest or ""):lower():match("%S+")
        if a == "on" then db.matriarchPing = true elseif a == "off" then db.matriarchPing = false
        else db.matriarchPing = EKO:MatriarchQuiet() end
        GuildOS:Print("EKO: Matriarch login announcement " .. (EKO:MatriarchQuiet() and "OFF" or "ON") .. " on this client. /eko matriarch on or off. It goes out at most once an hour.")
        return true
    end
    if cmd == "who" then
        EKO:CheckPatch()
        C_Timer.After(8, function()
            local names = {}
            for _, u in ipairs(EKO:PatchUsers()) do if u.online then names[#names + 1] = u.name end end
            GuildOS:Print(string.format("EKO: %d online with OutlawOS: %s", #names, table.concat(names, ", ")))
        end)
        return true
    end
    if cmd == "sound" then
        local db = EKO:DB()
        db.noSound = not db.noSound
        GuildOS:Print("EKO: login sound " .. (db.noSound and "off" or "on") .. ".")
        return true
    end
    return false
end

-- Bounty Board clears this week, from the journal. Each OutlawOS client logs its own clear, and the journal
-- syncs every member's clears to the guild, so every client counts the same list. A clear counts when the
-- dungeon was on this week's board and three or more Outlaws were in the party, as the sheet's rules say.
function EKO:WeekBountyRuns()
    return self:Runs(self:WeekStart(), function(e)
        return e.data.onBoard and (e.data.outlaws or 0) >= 3
    end)
end

-- This week's clears, in the shape BountyClaims reads: { d = dungeon, tier, who = { names } }.
function EKO:VerifiedClears()
    local tierOf = {}
    for _, bnt in ipairs(self:ParseBounties((self:Bounties() or {}).text or "")) do tierOf[nameKey(bnt.name)] = bnt.tier end
    local out = {}
    for _, r in ipairs(self:WeekBountyRuns()) do
        out[#out + 1] = { d = r.name, tier = tierOf[nameKey(r.name)], who = r.who, src = "log", at = r.at }
    end
    -- Plus the clears officers typed in on the Wanted page and pasted from the Bounty Board tracker. A typed or
    -- pasted clear that shares two or more names with one already listed for the same dungeon is that clear.
    local function same(d, who)
        local k = nameKey(d)
        for _, c in ipairs(out) do
            if nameKey(c.d) == k then
                local common = 0
                for _, a2 in ipairs(c.who or {}) do
                    for _, b2 in ipairs(who) do if tostring(a2):lower() == tostring(b2):lower() then common = common + 1 end end
                end
                if common >= math.min(2, #who) then return true end
            end
        end
        return false
    end
    -- Only a clear with three or more Outlaws counts (ManualClears' rule, which this used to apply a second time).
    local function add(d, names, src)
        local who = {}
        for _, w in ipairs(names or {}) do local n = short(w) if n and n ~= "" then who[#who + 1] = n end end
        if #who >= 3 and not same(d, who) then out[#out + 1] = { d = d, tier = tierOf[nameKey(d)], who = who, src = src } end
    end
    local okF, fc = pcall(formClears)
    if okF and type(fc) == "table" then
        for dungeon, list in pairs(fc) do for _, c in ipairs(list) do add(dungeon, c.names, "typed") end end
    end
    local sc = shared("bountyclears")
    if type(sc) == "table" and self:SameWeek(sc.week) then
        for _, g in ipairs(self:ParseClears(sc.text or "")) do add(g.d, g.who, "sheet") end
    end
    return out
end

-- Clears an officer pasted from the Bounty Board sheet's Clears tab this week, for clears the journal
-- missed (the posters read these with the journal's). Only a clear with three or more Outlaws counts.
function EKO:ManualClears()
    local out = {}
    local s = shared("bountyclears")
    if type(s) == "table" and self:SameWeek(s.week) then
        for _, g in ipairs(self:ParseClears(s.text or "")) do
            if #g.who >= 3 then out[#out + 1] = g end
        end
    end
    for dungeon, list in pairs(formClears()) do
        for _, c in ipairs(list) do
            if #c.names >= 3 then out[#out + 1] = { d = dungeon, who = c.names } end
        end
    end
    return out
end

-- Rows copied from the Clears tab (Date, Week, Clear #, Outlaw, Dungeon, ...): one group per Clear #
-- and dungeon, of the newest week in the paste. The header row and anything else is skipped.
-- Dungeons the Clears tab uses. A pasted row that lost its tabs is split on these names.
local CLEAR_DUNGEON_NAMES = {
    "Hall of Thanes", "Deadmines", "Excavation Site", "Shadowfang Keep", "Drowned City", "Scarlet Monastery",
    "Ragefire Chasm", "Ruins of Lordaeron", "Blackfathom Deeps", "Dalaran", "Uldaman", "Krol'dok Stronghold",
}

-- One row of the Clears tab as { week, clear, who, d }, or nil. A row with tabs (a copy from the sheet) is
-- read by column. A row whose tabs were lost is read from its start: date (optional), week, Clear #, the
-- Outlaw's name, then the dungeon, which is the first of CLEAR_DUNGEON_NAMES found after the name.
local function clearRow(line)
    if line:find("\t") then
        local f = {}
        for part in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = (part:match("^%s*(.-)%s*$")) end
        local week = tonumber(f[2]) or tonumber((f[2] or ""):match("(%d+)"))
        local clear, who, dungeon = f[3], f[4], f[5]
        if week and clear and clear ~= "" and who and who ~= "" and dungeon and dungeon ~= "" then
            local verified = (f[9] or ""):upper()
            if verified == "FALSE" then return nil end   -- the tracker's Verified box unticked: not a clear yet
            return { week = week, clear = clear, who = who, d = dungeon, pts = tonumber(f[7]) }
        end
        return nil
    end
    local rest = line:gsub("^%s*%d%d%d%d%-%d%d%-%d%d%s+", "")
    local week, clear, tail = rest:match("^%s*(%d+)%s+(%d+)%s+(.-)%s*$")
    if not week or not tail then return nil end
    local at, found
    for _, name in ipairs(CLEAR_DUNGEON_NAMES) do
        local s = tail:find(name, 1, true)
        if s and (not at or s < at) then at, found = s, name end
    end
    if not at then return nil end
    local who = tail:sub(1, at - 1):match("^%s*(.-)%s*$")
    if who == "" then return nil end
    return { week = tonumber(week), clear = clear, who = who, d = found }
end

-- Clears pasted from the Bounty Board sheet's Clears tab: one group per Clear # and dungeon, of the newest
-- week in the paste. The header row and anything else is skipped.
function EKO:ParseClears(text)
    local rows, bestWeek = {}, nil
    for raw in (tostring(text or ""):gsub("|", "") .. "\n"):gmatch("([^\n]*)\n") do
        local r = clearRow((raw:gsub("\r", "")))
        if r then
            rows[#rows + 1] = r
            if not bestWeek or r.week > bestWeek then bestWeek = r.week end
        end
    end
    local groups, order = {}, {}
    for _, r in ipairs(rows) do
        if r.week == bestWeek then
            local key = r.clear .. "|" .. r.d
            if not groups[key] then
                groups[key] = { d = r.d, who = {}, pts = {} }
                order[#order + 1] = key
            end
            local g = groups[key]
            local seen = false
            for _, n in ipairs(g.who) do if n == r.who then seen = true end end
            if not seen then g.who[#g.who + 1] = r.who; g.pts[r.who] = r.pts end
        end
    end
    local out = {}
    for _, k in ipairs(order) do out[#out + 1] = groups[k] end
    return out
end

-- The verified clears of one bounty (names match either way round: "The Deadmines" / "Deadmines").
function EKO:BountyClaims(bountyName)
    local key = tostring(bountyName or ""):lower():gsub("^the ", "")
    local out = {}
    for _, c in ipairs(self:VerifiedClears()) do
        local d = c.d:lower():gsub("^the ", "")
        if d == key or d:find(key, 1, true) or key:find(d, 1, true) then out[#out + 1] = c end
    end
    return out
end

-- Leadership (the Inner Circle: officers, assigned roles, the GM, and their alts) can take part in a
-- Bounty Board run and count toward its 3 or 5 Outlaws, but never gets points or raffle entries.
local leaderMemo, leaderMemoAt = {}, 0
function EKO:IsLeadershipName(name)
    local nm = short(name)
    if not nm or nm == "" then return false end
    if GetTime() - leaderMemoAt > 10 then leaderMemo, leaderMemoAt = {}, GetTime() end
    local hit = leaderMemo[nm]
    if hit ~= nil then return hit end
    local function isLeader(n)
        if self:IsLeader(n) then return true end
        -- an assigned role makes someone leadership, except Mentor: a Mentor is a volunteer, not an officer, and
        -- keeps their raffle tickets
        local role = GuildOS.AssignedRole and GuildOS:AssignedRole(n)
        if role and role ~= "Mentor" then return true end
        local m = self:Roster()[n]
        return m ~= nil and GuildOS.IsOfficerByName and GuildOS:IsOfficerByName(m.full) and true or false
    end
    local res = isLeader(nm)
    if not res then
        -- an alt of a leader is leadership too
        local m = self:Roster()[nm]
        if m then
            local ok, group = pcall(function() return GuildOS:GetLinkedChars(GuildOS:KeyOfRosterName(m.full)) end)
            if ok and type(group) == "table" then
                for _, c in ipairs(group) do
                    local cn = c:match("^([^-]+)") or c
                    if cn ~= nm and isLeader(cn) then res = true break end
                end
            end
        end
    end
    leaderMemo[nm] = res
    return res
end

-- Each Outlaw's clears this week: one raffle entry a clear, and bounty points (1 a clear, 2 with a full party of 5).
-- Two sources count: the clears the game's journal logged, and the verified clears an officer typed in or
-- pasted (Save verified clears, the Clears tab paste). A clear in both is one: per dungeon and person the
-- larger of the two counts is kept, so saving the verified clears never doubles a clear the journal had.
local ticketsKeep, ticketsSig, ticketsAt
function EKO:WeekTickets()
    -- The journal scan, the typed-in clears and the sheet paste are the same until one of them changes,
    -- and this is asked for by the dashboard, the AFK screen, My Toon (every 5 seconds) and chat lookups.
    local db = self:DB()
    local sh = db and db.shared or {}
    local je = GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries
    local sig = table.concat({
        tostring(self:WeekStart()),
        tostring(sh.bountyclears and sh.bountyclears.rev),
        tostring(sh.bountyclearsform and sh.bountyclearsform.rev),
        tostring(je and #je or 0),
        tostring(GuildOS.db and GuildOS.db.mentorship and GuildOS.db.mentorship.lastRev),
        tostring(GuildOS.db and GuildOS.db.newsroom and GuildOS.db.newsroom.lastRev),
    }, "|")
    local nowT = GetTime and GetTime() or 0
    if ticketsKeep and ticketsSig == sig and nowT - ticketsAt < 20 then return ticketsKeep end
    local res = self:_WeekTickets()
    ticketsKeep, ticketsSig, ticketsAt = res, sig, nowT
    return res
end

function EKO:_WeekTickets()
    local per, seen = {}, {}   -- per[dungeonKey][name] = { n, pts }
    local weekStart = self:WeekStart()
    local function slot(dk, who)
        per[dk] = per[dk] or {}
        per[dk][who] = per[dk][who] or { n = 0, pts = 0 }
        return per[dk][who]
    end
    for _, e in ipairs(GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries or {}) do
        local d = e.data
        if e.type == "dungeon.clear" and type(d) == "table" and d.onBoard and (d.outlaws or 0) >= 3
            and (e.at or 0) >= weekStart and e.id and not seen[e.id] then
            seen[e.id] = true
            local s = short(e.subjectKey)
            if s then
                local t = slot(nameKey(d.dungeonName or d.dungeonId or "?"), s)
                t.n = t.n + 1
                t.pts = t.pts + ((d.outlaws >= 5) and 2 or 1)
            end
        end
    end
    -- The verified clears: typed in on the Wanted page, and pasted from the sheet's Clears tab.
    local manual = {}   -- manual[dungeonKey][name] = { n, pts }
    local function addManual(dungeon, names, full)
        if #names < 3 then return end
        local pts = (full or #names >= 5) and 2 or 1
        local dk = nameKey(dungeon)
        manual[dk] = manual[dk] or {}
        for _, who in ipairs(names) do
            local w = short(who)
            if w and w ~= "" then
                local t = manual[dk][w] or { n = 0, pts = 0 }
                manual[dk][w] = t
                t.n = t.n + 1
                t.pts = t.pts + pts
            end
        end
    end
    for dungeon, list in pairs(formClears()) do
        for _, c in ipairs(list) do addManual(dungeon, c.names or {}, c.full) end
    end
    local sc = shared("bountyclears")
    if type(sc) == "table" and self:SameWeek(sc.week) then
        -- The tracker already verified these, so each row counts as it is, with the tracker's own points
        -- (a full party with leaders in it is 2 points even with fewer than 5 names credited).
        for _, g in ipairs(self:ParseClears(sc.text or "")) do
            local who = g.who or {}
            local dk = nameKey(g.d)
            manual[dk] = manual[dk] or {}
            for _, w0 in ipairs(who) do
                local w = short(w0)
                if w and w ~= "" then
                    local t = manual[dk][w] or { n = 0, pts = 0 }
                    manual[dk][w] = t
                    t.n = t.n + 1
                    t.pts = t.pts + ((g.pts and g.pts[w0]) or ((#who >= 5) and 2 or 1))
                end
            end
        end
    end
    for dk, people in pairs(manual) do
        for who, m in pairs(people) do
            local t = slot(dk, who)
            if m.n > t.n then t.n = m.n end
            if m.pts > t.pts then t.pts = m.pts end
        end
    end
    local byName = {}
    for _, people in pairs(per) do
        for who, t in pairs(people) do
            if not self:IsLeadershipName(who) then
                local o = byName[who] or { n = 0, pts = 0 }
                byName[who] = o
                o.n = o.n + t.n
                o.pts = o.pts + t.pts
            end
        end
    end
    -- 1.51.32: each story published in the Gazette this week earns its author an entry.
    if GuildOS.Newsroom and GuildOS.Newsroom.WeekEntries then
        local okN, list = pcall(GuildOS.Newsroom.WeekEntries, GuildOS.Newsroom, weekStart)
        for who, n in pairs(okN and list or {}) do
            if not self:IsLeadershipName(who) then
                local o = byName[who] or { n = 0, pts = 0 }
                byName[who] = o
                o.n = o.n + n
            end
        end
    end
    -- 1.51.28: a Mentor who graduates a mentee this week earns a raffle entry for it.
    local md = GuildOS.db and GuildOS.db.mentorship
    for _, p in pairs((md and md.pairs) or {}) do
        if p.st == "graduated" and (tonumber(p.endedAt) or 0) >= weekStart and p.mentor then
            local who = short(p.mentor)
            if who and not self:IsLeadershipName(who) then
                local o = byName[who] or { n = 0, pts = 0 }
                byName[who] = o
                o.n = o.n + 1
            end
        end
    end
    return byName
end

-- The board dungeons one Outlaw cleared this week, as a set of name keys ("drowned city" = true). Three
-- sources, any of them enough: the clears OutlawOS logged (journal), the clears typed in on the Wanted page,
-- and the verified clears pasted from the Bounty Board tracker. Any row with the name counts, however many
-- Outlaws its clear lists, because the tracker already verified it.
function EKO:MyBoardClears(name)
    local out = {}
    local me = tostring(name or ""):lower()
    if me == "" then return out end
    local function mark(d) local k = nameKey(d or "") if k ~= "" then out[k] = true end end
    local weekStart = self:WeekStart()
    for _, e in ipairs(GuildOS.db and GuildOS.db.journal and GuildOS.db.journal.entries or {}) do
        local d = e.data
        if e.type == "dungeon.clear" and type(d) == "table" and (e.at or 0) >= weekStart and d.onBoard
            and tostring(short(e.subjectKey) or ""):lower() == me then mark(d.dungeonName or d.dungeonId) end
    end
    for dungeon, list in pairs(formClears()) do
        for _, c in ipairs(list) do
            for _, who in ipairs(c.names or {}) do if tostring(short(who) or ""):lower() == me then mark(dungeon) end end
        end
    end
    local sc = shared("bountyclears")
    if type(sc) == "table" and self:SameWeek(sc.week) then
        for _, g in ipairs(self:ParseClears(sc.text or "")) do
            for _, who in ipairs(g.who or {}) do if tostring(short(who) or ""):lower() == me then mark(g.d) end end
        end
    end
    return out
end

-- The raffle entries counted from this week's clears, one "Name n" line each, most entries first.
function EKO:CountedRaffleText()
    local list = {}
    for name, t in pairs(self:WeekTickets()) do list[#list + 1] = { name = name, n = t.n } end
    table.sort(list, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.name < y.name end)
    local lines = {}
    for _, e in ipairs(list) do lines[#lines + 1] = e.name .. " " .. e.n end
    return table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- Who has OutlawOS: every client with the patch says hello at login and answers a check (domain
-- "ekowho", guild only). Kept in db.eko.patchUsers[name] = { v, at }.
----------------------------------------------------------------------
EKO.PATCH_VERSION = GuildOS.VERSION or "?"   -- the CurseForge version each client checks in with
-- A check-in this many days old or less counts as OutlawOS in the install check.
EKO.PATCH_RECENT_DAYS = 14
-- This release's notes, sent with each check-in so a guildmate on an older version can read them (Data/Changelog.lua).
EKO.NOTES_MAX = 1500
EKO.RELEASE_NOTES_TEXT = ((GuildOS.RELEASE_NOTES and GuildOS.RELEASE_NOTES.text) or ""):sub(1, EKO.NOTES_MAX)

-- Is this client played on a controller? "cp" with ConsolePort loaded, "pad" with the game's own gamepad mode on and
-- a controller connected, nil otherwise. Sent with each check-in (1.51.66) for the quiet count (/eko pads).
function EKO:PadMode()
    local CP = _G.ConsolePort
    if type(CP) == "table" and type(CP.AddInterfaceCursorFrame) == "function" then return "cp" end
    if C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled() then
        local ids = C_GamePad.GetAllDeviceIDs and C_GamePad.GetAllDeviceIDs()
        if type(ids) ~= "table" or #ids > 0 then return "pad" end
    end
    return nil
end

-- Release notes are kept once per version in db.patchNotes[v], not on every member's check-in: 544 copies of
-- the same 1,500 characters were 640 KB of the saved file. Only the newest few versions are kept.
EKO.NOTES_KEEP = 6
local function keepNotes(db, v, notes)
    if type(v) ~= "string" or type(notes) ~= "string" or notes == "" then return end
    db.patchNotes = db.patchNotes or {}
    local cur = db.patchNotes[v]
    if cur and cur.t == notes then cur.at = now() return end
    db.patchNotes[v] = { t = notes:sub(1, EKO.NOTES_MAX), at = now() }
    local list = {}
    for ver, r in pairs(db.patchNotes) do list[#list + 1] = { ver, r.at or 0 } end
    if #list > EKO.NOTES_KEEP then
        table.sort(list, function(a, b) return a[2] > b[2] end)
        for i = EKO.NOTES_KEEP + 1, #list do db.patchNotes[list[i][1]] = nil end
    end
end
-- The notes a version came with: from the shared store, or an old check-in that still carries its own.
function EKO:NotesFor(v, rec)
    local db = self:DB()
    local r = db and db.patchNotes and db.patchNotes[v]
    return (r and r.t) or (rec and rec.n) or nil
end
-- Once per session: moves notes still stored on each check-in into the shared store.
function EKO:CompactPatchNotes()
    local db = self:DB()
    if not db or self._notesCompacted then return end
    self._notesCompacted = true
    for _, rec in pairs(db.patchUsers or {}) do
        if type(rec) == "table" and rec.n then
            if not (db.patchNotes and db.patchNotes[rec.v]) then keepNotes(db, rec.v, rec.n) end
            rec.n = nil
        end
    end
end

local function rememberPatch(name, v, notes, pad)
    local db = EKO:DB()
    if not db or not name then return end
    db.patchUsers = db.patchUsers or {}
    EKO:CompactPatchNotes()
    local rec = { v = v or "?", at = now() }
    if type(notes) == "string" and notes ~= "" then keepNotes(db, rec.v, notes) end
    if pad == "cp" or pad == "pad" then rec.pad = pad end
    db.patchUsers[short(name)] = rec
    -- who has been seen on a controller, kept apart so a check-in relayed without it never clears it
    if pad == "cp" or pad == "pad" then
        db.padUsers = db.padUsers or {}
        db.padUsers[short(name)] = { mode = pad, at = now() }
    end
end

function EKO:SayHello(act)
    local pad = self:PadMode()
    rememberPatch(meName(), self.PATCH_VERSION, self.RELEASE_NOTES_TEXT, pad)
    -- /eko quiet: testing a new build, so this client does not tell the guild its version (no update pop-ups for them).
    local db = self:DB()
    if db and db.quietHello then return end
    if GuildOS.QUIET_CHECKIN then return end
    if GuildOS.TEST_BUILD then return end   -- a build being tested (Core/Config.lua): the guild hears nothing
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("ekowho", act or "hello", { v = self.PATCH_VERSION, n = self.RELEASE_NOTES_TEXT, pad = pad }, { priority = "BULK" })
    end
end

-- Hand on who this client has heard from in the last PATCH_RECENT_DAYS days, so every client's With OutlawOS
-- count converges instead of depending on who was online for which check-in. Sent in chunks of 50 names
-- as "name=hours ago" (domain "ekolist", guild only). A receiver keeps the newer check-in per name and
-- never moves a check-in later than the time it was heard.
function EKO:ShareList()
    if not GuildOS.SyncService then return end
    if self._listSentAt and now() - self._listSentAt < 600 then return end   -- once per ten minutes
    self._listSentAt = now()
    local db = self:DB()
    local recent = now() - EKO.PATCH_RECENT_DAYS * DAY
    local items = {}
    for name, rec in pairs(db and db.patchUsers or {}) do
        if rec.at and rec.at >= recent and short(name) ~= short(meName()) then
            items[#items + 1] = string.format("%s=%d|%s", short(name), math.floor((now() - rec.at) / 3600), tostring(rec.v or "?"))
        end
    end
    -- The daily activity counts, so the Ledger's Avg activity card reads the same on every client.
    local dayItems = {}
    for key, rec in pairs(GuildOS.db.ekoDaily or {}) do
        if rec.total and rec.total > 0 then
            dayItems[#dayItems + 1] = string.format("%s=%d/%d", key, math.max(rec.active or 0, rec.shared or 0), rec.total)
        end
    end
    if #dayItems > 0 then
        GuildOS.SyncService:Publish("ekoactive", "days", { d = table.concat(dayItems, ",") }, { priority = "BULK" })
    end
    if self.ShareDiscord then self:ShareDiscord() end   -- the Discord marks too
    if self.SharePlay then self:SharePlay() end         -- and the time zones and playtimes
    table.sort(items)
    -- 1.51.47: a test build (or /eko quiet) does not hand on the versions it has heard, so nobody's client can read a
    -- newer version out of this one and show "Your OutlawOS version might be outdated".
    if GuildOS.QUIET_CHECKIN or GuildOS.TEST_BUILD or (db and db.quietHello) then return end
    local i = 1
    while i <= #items and i <= 300 do
        local chunk = {}
        for j = i, math.min(i + 49, #items) do chunk[#chunk + 1] = items[j] end
        GuildOS.SyncService:Publish("ekolist", "list", { u = table.concat(chunk, ",") }, { priority = "BULK" })
        i = i + 50
    end
end

function EKO:CheckPatch()
    self._checkAt = GetTime and GetTime() or 0
    self:SayHello("ping")
    GuildOS:Print("EKO: asked everyone online with OutlawOS to check in. The list fills over the next few seconds.")
    C_Timer.After(8, function() if refreshers.desk then GuildOS:SafeCall(refreshers.desk) end end)
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekowho = true
    GuildOS.SyncService:On("ekowho", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" then return end
        -- The same version heard from the same person in the last ten minutes: only the check-in time moves.
        local pdb = EKO:DB()
        local prev = pdb and pdb.patchUsers and pdb.patchUsers[short(sender)]
        local same = prev and prev.v == d.v and (now() - (prev.at or 0)) < 600
        rememberPatch(sender, d.v, d.n, d.pad)
        if same and env.act ~= "ping" then return end
        GuildOS:SafeCall(function() EKO:CheckOutdated() end)
        -- A check: answer after a short random wait so twenty clients don't answer in the same second.
        if env.act == "ping" and short(sender) ~= short(meName()) then
            C_Timer.After(1 + math.random() * 4, function() GuildOS:SafeCall(function() EKO:SayHello("hello") end) end)
            C_Timer.After(10 + math.random() * 20, function() GuildOS:SafeCall(function() EKO:ShareList() end) end)
        end
        if refreshers.desk then GuildOS:SafeCall(refreshers.desk) end
    end)
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekolist = true
    GuildOS.SyncService:On("ekolist", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.u) ~= "string" then return end
        EKO._heardListAt = now()   -- someone has just handed the list on: answering a request can be left to them
        local db = EKO:DB()
        if not db then return end
        db.patchUsers = db.patchUsers or {}
        local recent = now() - EKO.PATCH_RECENT_DAYS * DAY
        for entry in d.u:gmatch("[^,]+") do
            local name, hrs, ver = entry:match("^([^=|]+)=(%d+)|?(.*)$")
            hrs = tonumber(hrs)
            if name and hrs and hrs >= 0 then
                local at = now() - hrs * 3600
                local rec = db.patchUsers[short(name)]
                if at >= recent and (not rec or (rec.at or 0) < at) then
                    db.patchUsers[short(name)] = { v = (ver ~= "" and ver) or (rec and rec.v) or "?", at = at, pad = rec and rec.pad }
                end
            end
        end
        if refreshers.desk then GuildOS:SafeCall(refreshers.desk) end
    end)
end


----------------------------------------------------------------------
-- Discord marks: who has joined the guild's Discord. The addon cannot see the Discord, so a member marks
-- themselves on My Toon and an officer can mark anyone (Ready for Review, Trials). One record per character
-- in GuildOS.db.ekoDiscord = { [name] = { on, at, by } }, the newest mark winning everywhere. A mark also
-- sets that character's trial Discord tick, so the Trials page, Ready for Review and the promotion
-- checklist all read the same. Domain "ekodisc" (guild only): "self" from the member it names, "set" from
-- an officer, and "list" (everyone's newest marks, handed on so a client that was offline catches up).
----------------------------------------------------------------------
local function discStore()
    local s = GuildOS.db.ekoDiscord
    if type(s) ~= "table" then s = {}; GuildOS.db.ekoDiscord = s end
    return s
end

local function discToTrial(name, on, at)
    for key, t in pairs(GuildOS.db.trials or {}) do
        if type(t) == "table" and short(key) == name then
            local cur = type(t.discord) == "table" and tonumber(t.discord.at) or 0
            if at > cur then t.discord = { on = on, at = at } end
        end
    end
end

-- Keeps a mark when it is newer than the one held. Whether it was taken.
local function discStore1(name, on, at, by)
    name = short(name)
    if not name or name == "" or type(at) ~= "number" or at > now() + 600 then return false end
    local s = discStore()
    local cur = s[name]
    if cur and (tonumber(cur.at) or 0) >= at then return false end
    s[name] = { on = on and true or false, at = at, by = by }
    discToTrial(name, on and true or false, at)
    return true
end

-- Whether this character is on Discord: true, false, or nil when nobody has said. The newest of the
-- trial's tick and the mark; an old list-only mark (set before marks synced) is the last resort.
function EKO:DiscordOf(name, trial)
    name = short(name)
    local on, at = nil, -1
    if type(trial) == "table" and type(trial.discord) == "table" then on, at = trial.discord.on == true, tonumber(trial.discord.at) or 0 end
    local rec = discStore()[name]
    if rec and (tonumber(rec.at) or 0) > at then on = rec.on == true end
    if on == nil then
        local db = self:DB()
        local old = db and db.ready and db.ready.discord
        if type(old) == "table" and old[name] ~= nil then on = old[name] and true or false end
    end
    return on
end

local function discDone()
    refreshAll()
    if EKO.myToonRefresh then GuildOS:SafeCall(EKO.myToonRefresh) end
end

-- An officer marks anyone. `fromTrial`: the Trials page already set and sent the trial's tick.
function EKO:SetDiscordMark(name, on, fromTrial)
    name = short(name)
    local at = now()
    discStore1(name, on, at, short(meName()))
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("ekodisc", "set", { n = name, on = on and 1 or 0, at = at }, { priority = "NORMAL" })
    end
    if not fromTrial and GuildOS:IsOfficer() and GuildOS.TrialTracker and GuildOS.TrialTracker.BroadcastTrials then
        GuildOS:SafeCall(function() GuildOS.TrialTracker:BroadcastTrials() end)
    end
    discDone()
end

-- A member marks themselves (My Toon).
function EKO:MyDiscord() return self:DiscordOf(meName(), nil) end
function EKO:SetMyDiscord(on)
    local name = short(meName())
    local at = now()
    discStore1(name, on, at, name)
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("ekodisc", "self", { n = name, on = on and 1 or 0, at = at }, { priority = "NORMAL" })
    end
    if GuildOS:IsOfficer() and GuildOS.TrialTracker and GuildOS.TrialTracker.BroadcastTrials then
        GuildOS:SafeCall(function() GuildOS.TrialTracker:BroadcastTrials() end)
    end
    discDone()
end

-- Hands on every mark held, in chunks of 40 as "name=1@time".
function EKO:ShareDiscord()
    if not GuildOS.SyncService then return end
    local items = {}
    for name, rec in pairs(discStore()) do
        if type(rec) == "table" and rec.at then
            items[#items + 1] = string.format("%s=%d@%d", name, rec.on and 1 or 0, rec.at)
        end
    end
    table.sort(items)
    local i = 1
    while i <= #items and i <= 400 do
        local chunk = {}
        for j = i, math.min(i + 39, #items) do chunk[#chunk + 1] = items[j] end
        GuildOS.SyncService:Publish("ekodisc", "list", { u = table.concat(chunk, ",") }, { priority = "BULK" })
        i = i + 40
    end
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekodisc = true
    GuildOS.SyncService:On("ekodisc", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" then return end
        local changed = false
        if env.act == "self" or env.act == "set" then
            local n, at = type(d.n) == "string" and d.n or nil, tonumber(d.at)
            if not n or not at then return end
            if env.act == "self" and short(n) ~= short(sender) then return end            -- only yourself
            if env.act == "set" and not GuildOS:IsOfficerByName(sender) then return end   -- or an officer
            changed = discStore1(n, d.on == 1 or d.on == true, at, short(sender))
        elseif env.act == "list" and type(d.u) == "string" then
            for entry in d.u:gmatch("[^,]+") do
                local n, on, at = entry:match("^(.-)=([01])@(%d+)$")
                if n and n ~= "" then
                    if discStore1(n, on == "1", tonumber(at), nil) then changed = true end
                end
            end
        end
        if changed then discDone() end
    end)
end

----------------------------------------------------------------------
-- Time zone and usual playtimes: each member sets their own on My Toon, and the guild sees them on the Member
-- Details card. Kept in db.ekoPlay[name] = { tz, d = days, s = slots, note, at }, synced like the Discord marks:
-- "self" when a member saves, "list" handed on with the other check-in data (only a newer `at` replaces).
----------------------------------------------------------------------
EKO.TIMEZONES = {
    { "PT", "Pacific" }, { "MT", "Mountain" }, { "CT", "Central" }, { "ET", "Eastern" }, { "AKT", "Alaska" },
    { "HT", "Hawaii" }, { "AT", "Atlantic" }, { "UK", "UK" }, { "CET", "Central Europe" }, { "EET", "Eastern Europe" },
    { "AET", "Australia East" }, { "AWT", "Australia West" }, { "NZT", "New Zealand" }, { "OTH", "Other" },
}
EKO.PLAY_DAYS = { { "wd", "Weeknights" }, { "we", "Weekends" } }
EKO.PLAY_SLOTS = { { "mo", "Mornings" }, { "af", "Afternoons" }, { "ev", "Evenings" }, { "ln", "Late nights" } }
local TZ_NAME, DAY_NAME, SLOT_NAME = {}, {}, {}
for _, z in ipairs(EKO.TIMEZONES) do TZ_NAME[z[1]] = z[2] end
for _, z in ipairs(EKO.PLAY_DAYS) do DAY_NAME[z[1]] = z[2] end
for _, z in ipairs(EKO.PLAY_SLOTS) do SLOT_NAME[z[1]] = z[2] end
EKO.PLAY_NOTE_MAX = 60

local function playStore()
    local s = GuildOS.db.ekoPlay
    if type(s) ~= "table" then s = {}; GuildOS.db.ekoPlay = s end
    return s
end

-- A record as it may be kept: known codes only, a short note. nil when nothing usable is in it.
local function playClean(r)
    if type(r) ~= "table" then return nil end
    local out = { d = {}, s = {} }
    if type(r.tz) == "string" and TZ_NAME[r.tz] then out.tz = r.tz end
    for k in pairs(type(r.d) == "table" and r.d or {}) do if DAY_NAME[k] then out.d[k] = true end end
    for k in pairs(type(r.s) == "table" and r.s or {}) do if SLOT_NAME[k] then out.s[k] = true end end
    if type(r.note) == "string" then
        local n = GuildOS:SanitizeUserText(r.note, EKO.PLAY_NOTE_MAX)
        if n ~= "" then out.note = n end
    end
    out.at = tonumber(r.at)
    return out
end

local function playStore1(name, r)
    name = short(name)
    local rec = playClean(r)
    if not name or name == "" or not rec or not rec.at or rec.at > now() + 600 then return false end
    local s = playStore()
    local cur = s[name]
    if cur and (tonumber(cur.at) or 0) >= rec.at then return false end
    s[name] = rec
    return true
end

function EKO:PlayOf(name) return playStore()[short(name) or ""] end
function EKO:MyPlay() return self:PlayOf(meName()) end
function EKO.TimezoneName(code) return code and TZ_NAME[code] or nil end

-- "Weeknights & Weekends, Evenings & Late nights" (either part may be missing), or "" when nothing is set.
function EKO.PlayText(rec)
    if type(rec) ~= "table" then return "" end
    local function join(list, names)
        local out = {}
        for _, z in ipairs(list) do if rec[names] and rec[names][z[1]] then out[#out + 1] = z[2] end end
        if #out == 0 then return nil end
        if #out == 1 then return out[1] end
        return table.concat(out, ", ", 1, #out - 1) .. " & " .. out[#out]
    end
    local parts = {}
    parts[#parts + 1] = join(EKO.PLAY_DAYS, "d")
    local slots = join(EKO.PLAY_SLOTS, "s")
    if slots then parts[#parts + 1] = parts[1] and slots:lower() or slots end
    local txt = table.concat(parts, ", ")
    if rec.note then txt = txt ~= "" and (txt .. " (" .. rec.note .. ")") or rec.note end
    return txt
end

-- The zone the player's own clock suggests, from its offset to UTC (US zones read in summer and winter time).
function EKO.GuessTimezone()
    local t = time()
    local loc, utc = date("*t", t), date("!*t", t)
    local off = (loc.hour - utc.hour) + (loc.min - utc.min) / 60
    local dd = loc.yday - utc.yday
    if dd > 1 then dd = -1 elseif dd < -1 then dd = 1 end
    off = off + dd * 24
    local dst = loc.isdst
    local map = dst and { [-7] = "PT", [-6] = "MT", [-5] = "CT", [-4] = "ET", [-8] = "AKT", [-3] = "AT", [1] = "UK", [2] = "CET", [3] = "EET", [11] = "AET", [13] = "NZT" }
        or { [-8] = "PT", [-7] = "MT", [-6] = "CT", [-5] = "ET", [-9] = "AKT", [-10] = "HT", [-4] = "AT", [0] = "UK", [1] = "CET", [2] = "EET", [10] = "AET", [8] = "AWT", [12] = "NZT" }
    return map[math.floor(off + 0.5)] or "OTH"
end

function EKO:SetMyPlay(r)
    local name = short(meName())
    r = playClean(r) or { d = {}, s = {} }
    r.at = now()
    if not playStore1(name, r) then return false end
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("ekoplay", "self", { n = name, tz = r.tz, d = r.d, s = r.s, note = r.note, at = r.at }, { priority = "NORMAL" })
    end
    discDone()
    return true
end

-- Hands on every record held, 25 to a message.
function EKO:SharePlay()
    if not GuildOS.SyncService then return end
    local names = {}
    for name, rec in pairs(playStore()) do if type(rec) == "table" and rec.at then names[#names + 1] = name end end
    table.sort(names)
    local i = 1
    while i <= #names and i <= 400 do
        local chunk = {}
        for j = i, math.min(i + 24, #names) do
            local r = playStore()[names[j]]
            chunk[#chunk + 1] = { n = names[j], tz = r.tz, d = r.d, s = r.s, note = r.note, at = r.at }
        end
        GuildOS.SyncService:Publish("ekoplay", "list", { r = chunk }, { priority = "BULK" })
        i = i + 25
    end
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekoplay = true
    GuildOS.SyncService:On("ekoplay", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" then return end
        local changed = false
        if env.act == "self" then
            if type(d.n) ~= "string" or short(d.n) ~= short(sender) then return end   -- only your own
            changed = playStore1(d.n, d)
        elseif env.act == "list" and type(d.r) == "table" then
            for _, r in ipairs(d.r) do
                if type(r) == "table" and type(r.n) == "string" and playStore1(r.n, r) then changed = true end
            end
        end
        if changed then discDone() end
    end)
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekoactive = true
    GuildOS.SyncService:On("ekoactive", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.d) ~= "string" then return end
        local days = GuildOS.db.ekoDaily
        if not days then days = {}; GuildOS.db.ekoDaily = days end
        local cutoff = date("!%Y-%m-%d", now() - 30 * 86400)
        for key, a, t in d.d:gmatch("(%d%d%d%d%-%d%d%-%d%d)=(%d+)/(%d+)") do
            a, t = tonumber(a), tonumber(t)
            if key >= cutoff and t > 0 and a <= t then
                local rec = days[key] or { active = 0, total = 0, who = {} }
                days[key] = rec
                rec.shared = math.max(rec.shared or 0, a)
                rec.total = math.max(rec.total, t)
            end
        end
        if GuildOS.RefreshRosterUI then GuildOS:RefreshRosterUI() end
    end)
end

-- Answer to a guildmate's login request (CommSystem:_Answer, itself held to one answer every two minutes):
-- hand on what only this client may be holding. The leaders' shared records were only sent when the
-- leader logged in, so a member who logged in later waited for the next login of each of them.
-- Everyone sends their check-in and the lists of who has OutlawOS and the daily activity; those who may
-- edit a record send it again, and a receiver keeps it only if the sender has the right to send it.
function EKO:AnswerRequest()
    C_Timer.After(5 + math.random() * 15, function()
        GuildOS:SafeCall(function()
            EKO:SayHello("hello")
            -- Every client used to answer each login with its whole list, about a hundred copies of the same
            -- thing. The answers wait a random 5 to 20 seconds, so the first to go covers it and the rest,
            -- having heard it, stay quiet.
            if not (EKO._heardListAt and now() - EKO._heardListAt < 90) then EKO:ShareList() end
            if not GuildOS.SyncService then return end
            local db = EKO:DB()
            if GuildOS:IsOfficer() then
                if GuildOS.WebExtras and GuildOS.WebExtras.PublishCfg then GuildOS.WebExtras.PublishCfg() end   -- what goes on the site
                for kind, rec in pairs(db and db.shared or {}) do
                    -- skipped when another officer sent the same or a newer copy in the last 90 seconds
                    local h = EKO._heardMisc and EKO._heardMisc[kind]
                    if not (h and now() - h.at < 90 and (tonumber(rec.rev) or 0) <= h.rev) then
                        GuildOS.SyncService:Publish("ekomisc", "set", { kind = kind, rev = rec.rev, by = rec.by, data = rec.data }, { priority = "BULK" })
                    end
                end
                local b = EKO:Bounties()
                if b then sendBounty(b) end
            end
            if GuildOS.CoreManager and GuildOS.CoreManager.AnnounceCores then GuildOS.CoreManager:AnnounceCores() end   -- cores to sign up for (officers and raid leaders)
            if EKO:CanEditAbout() then
                local a = EKO:AboutStored()
                if a then sendAbout(a) end
                local g = db and db.gazette
                if g and g.text then
                    GuildOS.SyncService:Publish("ekogazette", "set", { week = g.week, text = g.text, rev = g.rev, by = g.by }, { priority = "BULK" })
                end
            end
        end)
    end)
end

local whoEv = CreateFrame("Frame")
whoEv:RegisterEvent("PLAYER_LOGIN")
whoEv:SetScript("OnEvent", function()
    C_Timer.After(20 + math.random() * 10, function() GuildOS:SafeCall(function() EKO:SayHello("hello") end) end)
    C_Timer.After(8, function()
        local db = EKO:DB()
        if GuildOS.TEST_BUILD then GuildOS:Print("EKO: test build. This client is not telling the guild its version, so nobody gets an update pop-up from it.") end
        if db and db.quietHello then GuildOS:Print("EKO: quiet mode is ON. This client is not telling the guild its version. Type /eko quiet to turn it off.") end
    end)
    C_Timer.After(60 + math.random() * 20, function() GuildOS:SafeCall(function() EKO:ShareList() end) end)
end)

-- The list for the Outlaw Desk: { name, v, at, online, rank }, online first.
-- Members of the guild who checked in with OutlawOS in the last EKO.PATCH_RECENT_DAYS days: the Install
-- check's "On OutlawOS" count, which the Roster's With OutlawOS card shows.
function EKO:OnOutlawCount()
    local recent = now() - EKO.PATCH_RECENT_DAYS * DAY
    local n = 0
    for _, u in ipairs(self:PatchUsers()) do
        if u.at and u.at >= recent and u.m then n = n + 1 end
    end
    return n
end

function EKO:PatchUsers()
    local db = self:DB()
    local roster = self:Roster()
    local out = {}
    for name, rec in pairs(db and db.patchUsers or {}) do
        local m = roster[name]
        out[#out + 1] = { name = name, v = rec.v, at = rec.at, n = self:NotesFor(rec.v, rec), online = m and m.online, rank = m and m.rank, m = m }
    end
    table.sort(out, function(a, b)
        if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
        return (a.at or 0) > (b.at or 0)
    end)
    return out
end

-- The OutlawOS version a member last checked in with, when that check-in is recent. nil when there is none,
-- so the roster tooltip can say OutlawOS is not installed.
function EKO:OutlawVersionFor(name)
    local db = self:DB()
    local rec = db and db.patchUsers and db.patchUsers[short(name)]
    if not rec or not rec.at or rec.at < now() - EKO.PATCH_RECENT_DAYS * DAY then return nil end
    return rec.v
end

-- OutlawOS versions compare as major.minor.patch with a short major (1.38.0). A date-style string an
-- old build sent (2026.11.21) has a four-digit first part: it is not compared, so it never counts as newer.
local function parseVersion(v)
    local a, b, c = tostring(v or ""):match("^(%d%d?%d?)%.(%d+)%.(%d+)$")
    if not a then return nil end
    return tonumber(a) * 1000000 + tonumber(b) * 1000 + tonumber(c)
end
EKO.ParseVersion = parseVersion

-- The newest OutlawOS version a guildmate has checked in with, when it is newer than this one: that
-- version and its notes. nil when this one is current or no newer check-in is on record.
function EKO:NewerRelease()
    local mine = parseVersion(self.PATCH_VERSION)
    if not mine then return nil end
    -- Read straight from the check-ins: this runs on every check-in heard, and building the sorted,
    -- roster-joined PatchUsers list each time (500+ small tables) was most of a check-in's garbage.
    local db = self:DB()
    local bestNum, bestV, bestRec
    for _, rec in pairs(db and db.patchUsers or {}) do
        local theirs = type(rec) == "table" and parseVersion(rec.v)
        if theirs and theirs > mine and (not bestNum or theirs > bestNum) then bestNum, bestV, bestRec = theirs, rec.v, rec end
    end
    if not bestNum then return nil end
    return bestV, self:NotesFor(bestV, bestRec) or ""
end

-- The popup for a newer OutlawOS: one answer, Okay. Shown from CheckOutdated.
GuildOS.Dialogs["EKO_OUTDATED"] = {
    text = "Your OutlawOS version might be outdated!\n%s reported having %s, please update if true.",
    button1 = "Okay",
    button2 = false,
}

-- Shows the popup for a newer version a check-in reports, then again once every 24 hours until they update.
-- Remembered per character (db.outdatedShownFor and db.outdatedShownAt), so a login or /reload within the
-- same day does not show it again; a newer version still shows at once.
EKO.OUTDATED_EVERY = 24 * 3600
local outdatedShownFor, outdatedShownAt
-- Not in combat, a dungeon or a raid: the pop-up waits until the player is out of them.
local function outdatedQuiet() return InCombatLockdown() or IsInInstance() end
-- The Guild Master or one of her alts (the GM Alt rank): the update notices are not for them.
function EKO.IsGMAccount()
    if GuildOS.Compat and GuildOS.Compat.IsGuildLeader and GuildOS.Compat.IsGuildLeader() then return true end
    local _, rank = GetGuildInfo("player")
    return rank == "GM Alt" or rank == "Guild Master"
end

function EKO:CheckOutdated()
    if not GuildOS:InEKO() then return end
    -- The Guild Master hands out the updates, so a newer version heard from a tester is not news to her.
    if EKO.IsGMAccount() then self.outdatedPending = nil; return end
    local v = self:NewerRelease()
    if not v then return end
    local t = now()
    if outdatedShownFor == v and outdatedShownAt and t - outdatedShownAt < EKO.OUTDATED_EVERY then return end
    if outdatedQuiet() then self.outdatedPending = true; return end
    self.outdatedPending = nil
    local db = GuildOS.db
    if db and db.outdatedShownFor == v and t - (tonumber(db.outdatedShownAt) or 0) < EKO.OUTDATED_EVERY then
        outdatedShownFor, outdatedShownAt = v, db.outdatedShownAt
        return
    end
    outdatedShownFor, outdatedShownAt = v, t
    if db then db.outdatedShownFor = v; db.outdatedShownAt = t end
    local who
    local edb = self:DB()
    for name, rec in pairs(edb and edb.patchUsers or {}) do
        if type(rec) == "table" and rec.v == v then who = name; break end
    end
    GuildOS:ShowDialog("EKO_OUTDATED", who or "A guildmate", v)
end

-- Shows a pop-up held back by combat or an instance, once the player is out of them.
local outdatedWatch = CreateFrame("Frame")
outdatedWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
outdatedWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
outdatedWatch:SetScript("OnEvent", function()
    if EKO.outdatedPending and not outdatedQuiet() then EKO:CheckOutdated() end
end)
-- a player who stays logged in for days still gets the reminder every 24 hours
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(3600, function() pcall(EKO.CheckOutdated, EKO) end) end

----------------------------------------------------------------------
-- One-time: the joins logged before inviters were recorded (Nov 21) were all Victoria's invites,
-- except Khar Grimmfang (Skadi Miniheals). Only on Victoria's client, once, nothing broadcast: the
-- next login's audit backfill carries the most recent ones to the other officers.
----------------------------------------------------------------------
EKO.INVITER_FILL = { default = "Vyctoria Windwhisper", only = { ["Khar Grimmfang"] = "Skadi Miniheals" } }

function EKO:FillInviters()
    local db = self:DB()
    if not db or db.invitersFilled then return end
    if short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) ~= self.INVITER_FILL.default then return end
    local ev = GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    if not ev then return end
    local n = 0
    for _, e in ipairs(ev) do
        if e.action == "join" and not e.author then
            e.author = self.INVITER_FILL.only[e.target] or self.INVITER_FILL.default
            n = n + 1
        end
    end
    db.invitersFilled = now()
    if GuildOS.RosterLog and GuildOS.RosterLog.Refresh then GuildOS.RosterLog:Refresh() end
    GuildOS:Print(string.format("EKO: filled in the inviter on %d logged join(s).", n))
end

-- One-time, Nov 21 evening: four joins Victoria invited before invite tracking caught /ginvite.
EKO.INVITER_FILL2 = { ["Sir Zynbabwe"] = true, ["Invictus Dawnwalker"] = true, ["Vanha Nainen"] = true, ["My Log"] = true }
function EKO:FillInviters2()
    local db = self:DB()
    if not db or db.invitersFilled2 then return end
    if short(GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")) ~= self.INVITER_FILL.default then return end
    local ev = GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    if not ev then return end
    local n = 0
    for _, e in ipairs(ev) do
        if e.action == "join" and not e.author and self.INVITER_FILL2[e.target] then
            e.author = self.INVITER_FILL.default
            n = n + 1
        end
    end
    db.invitersFilled2 = now()
    if n > 0 and GuildOS.RosterLog and GuildOS.RosterLog.Refresh then GuildOS.RosterLog:Refresh() end
end

local fillEv = CreateFrame("Frame")
fillEv:RegisterEvent("PLAYER_LOGIN")
fillEv:SetScript("OnEvent", function()
    C_Timer.After(12, function()
        GuildOS:SafeCall(function() EKO:FillInviters() end)
        GuildOS:SafeCall(function() EKO:FillInviters2() end)
    end)
end)

----------------------------------------------------------------------
-- Login: the Matriarch greeting and the trial reminder
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(8, function()
        local ok = pcall(function()
            if not GuildOS:InEKO() then return end
            local _, _, rankIndex = GetGuildInfo("player")
            if rankIndex == 0 then
                GuildOS:Print("|cffE8C266Welcome back, Matriarch.|r")
            end
            local t = now()
            if t >= EKO.TRIAL_END - 3 * DAY and t <= EKO.TRIAL_END + 7 * DAY then
                local db = EKO:DB()
                local open = 0
                for _, l in ipairs(EKO:ActiveLeaders()) do
                    local st = db and db.circle[l.name]
                    if not (st and st.result) then open = open + 1 end
                end
                if open > 0 then
                    if t <= EKO.TRIAL_END then
                        GuildOS:Print(string.format("|cffE8C266Leadership trials end Dec 7: %d days left.|r %d leader(s) to confirm in Leadership > Inner Circle.",
                            math.max(0, math.ceil((EKO.TRIAL_END - t) / DAY)), open))
                    else
                        GuildOS:Print(string.format("|cffE8C266Leadership trials are over.|r %d leader(s) still to confirm in Leadership > Inner Circle.", open))
                    end
                end
            end
        end)
    end)
end)

----------------------------------------------------------------------
-- Alter Egos never need a trial: once someone is on the Alter Ego rank, their open trial is closed
-- (marked approved) on this client. Checked on roster updates, at most every 30 seconds. Nothing is
-- broadcast (a whole-list sync disconnected the client): other officers get it with the next sync.
----------------------------------------------------------------------
function EKO:CloseAlterEgoTrials()
    if not (GuildOS.db and GuildOS.db.trials and GuildOS:IsOfficer()) then return 0 end
    local roster = self:Roster()
    local n = 0
    local by = (GuildOS.Compat and GuildOS.Compat.PlayerName()) or UnitName("player")
    for key, t in pairs(GuildOS.db.trials) do
        if type(t) == "table" and t.status == "trial" then
            local m = roster[short(key)]
            if m and m.rank == "Alter Ego" then
                t.status = "approved"
                t.resolvedDate = now()
                t.resolvedBy = by
                n = n + 1
            end
        end
    end
    if n > 0 then
        local TT = GuildOS.TrialTracker
        if TT and TT.RefreshUI then GuildOS:SafeCall(function() TT:RefreshUI() end) end
        GuildOS:Print(string.format("EKO: closed %d trial(s) for Alter Egos.", n))
    end
    return n
end

local aeLast = 0
local aeFrame = CreateFrame("Frame")
aeFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
aeFrame:SetScript("OnEvent", function()
    local t = GetTime and GetTime() or 0
    if t - aeLast < 30 then return end
    aeLast = t
    GuildOS:SafeCall(function() EKO:CloseAlterEgoTrials() end)
    GuildOS:SafeCall(function() if EKO.WeekLevels then EKO:WeekLevels() end end)
end)

----------------------------------------------------------------------
-- /eko
----------------------------------------------------------------------
SLASH_GUILDOSEKO1 = "/eko"
SlashCmdList["GUILDOSEKO"] = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.*)$")
    cmd = (cmd or ""):lower()
    local db = EKO:DB()
    if not db then GuildOS:Print("EKO: not loaded yet.") return end
    if cmd == "modelapi" then
        -- What the member card's model frame (and a model scene) can do, for finding a way to skin other races.
        local function methods(obj)
            local out, mt = {}, obj and getmetatable(obj)
            local idx = mt and mt.__index
            if type(idx) == "table" then for k in pairs(idx) do out[#out + 1] = tostring(k) end end
            table.sort(out)
            return out
        end
        local function show(title, list)
            local keys = { "ustom", "ace", "kin", "ook", "nit", "isplay", "reature", "orm", "ppear", "arber", "ex", "ender", "ctor", "ndress", "ryOn", "Model", "Light" }
            local hits = {}
            for _, n in ipairs(list) do
                for _, k in ipairs(keys) do if n:find(k, 1, true) then hits[#hits + 1] = n break end end
            end
            local line = title .. " (" .. #list .. " methods): "
            for _, n in ipairs(hits) do
                if #line + #n > 220 then GuildOS:Print(line); line = "  " end
                line = line .. n .. ", "
            end
            GuildOS:Print(line)
        end
        local md = GuildOS.MemberDetailModel
        local m = md and md.f and md.f.model
        if m then show("model frame", methods(m)) else GuildOS:Print("EKO modelapi: open a member card first, then type /eko modelapi") end
        local ok, scene = pcall(CreateFrame, "ModelScene", nil, UIParent)
        if ok and scene then
            show("ModelScene", methods(scene))
            local aok, actor = pcall(function() return scene.CreateActor and scene:CreateActor() end)
            if aok and actor then show("scene actor", methods(actor)) else GuildOS:Print("scene actor: " .. tostring(actor)) end
            scene:Hide()
        else
            GuildOS:Print("ModelScene: not available (" .. tostring(scene) .. ")")
        end
        GuildOS:Print("C_BarberShop: " .. (C_BarberShop and "yes" or "no") .. ", C_PlayerInfo: " .. (C_PlayerInfo and "yes" or "no") .. ", C_CharacterCreation: " .. (C_CharacterCreation and "yes" or "no"))
        return
    end
    if cmd == "model" then
        local md = GuildOS.MemberDetailModel
        GuildOS:Print("EKO model: " .. tostring(md and md.modelWhy or "open a member card first, then type /eko model"))
        return
    end
    if cmd == "mem" then
        -- Memory check for a leak: the cleanup is forced first, so only what is really kept is counted.
        -- Run it now and again after some play: a number that climbs every time is a leak.
        if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then GuildOS:Print("EKO mem: this client has no addon memory API.") return end
        UpdateAddOnMemoryUsage()
        local before = GetAddOnMemoryUsage("OutlawOS") or 0
        collectgarbage("collect")
        UpdateAddOnMemoryUsage()
        local after = GetAddOnMemoryUsage("OutlawOS") or 0
        EKO.memLog = EKO.memLog or {}
        local log = EKO.memLog
        local first, prev = log[1], log[#log]
        log[#log + 1] = { at = GetTime and GetTime() or 0, kb = after }
        if #log > 40 then table.remove(log, 1) end
        local line = string.format("EKO mem: OutlawOS holds %.1f MB after cleanup (%.1f MB before, so %.1f MB was garbage).", after / 1024, before / 1024, math.max(0, before - after) / 1024)
        if prev then
            local mins = math.max(0.1, ((GetTime and GetTime() or 0) - prev.at) / 60)
            line = line .. string.format(" Last check %.0f min ago: %+.2f MB. Since the first check: %+.2f MB.", mins, (after - prev.kb) / 1024, (after - first.kb) / 1024)
        else
            line = line .. " Type /eko mem again after a while of playing to see the trend."
        end
        GuildOS:Print(line)
        return
    end
    if cmd == "pads" or cmd == "controllers" then
        -- The quiet count: everyone whose OutlawOS checked in from a controller in the last 30 days.
        local list, cp, pad = {}, 0, 0
        local since = now() - 30 * DAY
        for name, r in pairs(db.padUsers or {}) do
            if (r.at or 0) >= since then
                list[#list + 1] = name .. (r.mode == "cp" and " (ConsolePort)" or " (gamepad mode)")
                if r.mode == "cp" then cp = cp + 1 else pad = pad + 1 end
            end
        end
        table.sort(list)
        local users = 0
        for _, r in pairs(db.patchUsers or {}) do if (r.at or 0) >= since then users = users + 1 end end
        GuildOS:Print(string.format("EKO: %d of %d OutlawOS users checked in from a controller in the last 30 days (%d ConsolePort, %d the game's gamepad mode). Only check-ins this client heard count; it grows as people log in.",
            #list, users, cp, pad))
        if #list > 0 then GuildOS:Print(table.concat(list, ", ")) end
        return
    end
    if cmd == "quiet" then
        db.quietHello = not db.quietHello
        GuildOS:Print(db.quietHello and "EKO: quiet mode ON. This client no longer tells the guild its OutlawOS version, so nobody gets an update pop-up from you. Type /eko quiet again to turn it off."
            or "EKO: quiet mode OFF. This client tells the guild its version again.")
        return
    end
    if cmd == "goal" then
        local gold, name = rest:match("^(%d+)%s*(.*)$")
        if not gold then
            local g = EKO:BankGoal()
            GuildOS:Print(g and string.format("EKO goal: %dg, %s. Officers change it with /eko goal <gold> <name>, or /eko goal 0 to clear it.", g.gold, g.name)
                or "EKO: no guild bank goal set. Officers set one with /eko goal <gold> <name>, e.g. /eko goal 250 Raid consumables")
            return
        end
        if EKO:SetBankGoal(tonumber(gold), name) then
            local g = EKO:BankGoal()
            GuildOS:Print(g and string.format("EKO goal set for the guild: %dg, %s.", g.gold, g.name) or "EKO: guild bank goal cleared.")
        end
    elseif cmd == "ready" then
        local d, l, o = rest:match("^(%d+)%s+(%d+)%s+(%d+)")
        if d then
            db.ready.minDays, db.ready.maxDays, db.ready.onlineDays = tonumber(d), tonumber(l), tonumber(o)
        end
        GuildOS:Print(string.format("Ready for Review rules: day %d to %d (the day window is for Recruits who joined Dec 7 or later), online in %d days. Change with /eko ready <first day> <last day> <online days>.",
            db.ready.minDays, db.ready.maxDays or 14, db.ready.onlineDays))
    elseif cmd == "trials" then
        -- Approve the open trials of everyone already promoted past Recruit (Alter Egos too with "all").
        local TT = GuildOS.TrialTracker
        if not (TT and GuildOS:IsOfficer()) then GuildOS:Print("EKO: only officers can resolve trials.") return end
        local withAlts = rest:lower():match("^all") ~= nil
        local roster = EKO:Roster()
        local approved, names = 0, {}
        for key, t in pairs(GuildOS.db.trials or {}) do
            if type(t) == "table" and t.status == "trial" then
                local m = roster[short(key)]
                if m and m.rank and m.rank ~= "Recruit" and (withAlts or m.rank ~= "Alter Ego") then
                    t.status = (TT.STATUS and TT.STATUS.APPROVED) or "approved"
                    t.resolvedDate = now()
                    t.resolvedBy = GuildOS.Compat and GuildOS.Compat.PlayerName() or UnitName("player")
                    approved = approved + 1
                    if #names < 40 then names[#names + 1] = m.name end
                end
            end
        end
        if approved > 0 then
            -- No sync broadcast here: sending the whole trial list at once disconnected the client
            -- (Nov 21). The approvals reach other officers with the next normal trial sync.
            if TT.RefreshUI then GuildOS:SafeCall(function() TT:RefreshUI() end) end
        end
        GuildOS:Print(string.format("EKO: approved %d trial(s) for members already past Recruit%s.", approved, withAlts and " (Alter Egos included)" or ""))
        if approved > 0 then GuildOS:Print(table.concat(names, ", ") .. (approved > #names and " ..." or "")) end
        if not withAlts then GuildOS:Print("Type /eko trials all to also clear the Alter Egos' trials.") end
    elseif cmd == "circle" then
        GuildOS:Print(string.format("Leadership trials: day %d of 14, ending Dec 7.", EKO:TrialDay()))
    elseif EKO.extraSlash and EKO.extraSlash(cmd, rest) then
        -- handled (/eko sound)
    else
        GuildOS:Print("EKO: /eko goal <gold> <name> · /eko ready <days> <levels> <online days> · /eko trials [all] · /eko circle")
    end
end

-- Helpers other OutlawOS files (UI/MovieNight.lua) draw with.
EKO.UIH = {
    makeList = makeList, clear = clear, newRow = newRow, cell = cell, txt = txt,
    sectionAt = sectionAt, btn = btn, GOLDC = GOLDC, GREY = GREY,
}
