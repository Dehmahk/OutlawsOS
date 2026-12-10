----------------------------------------------------------------------
-- OutlawOS - First-run onboarding wizard
-- A small welcome flow shown once (settings.onboarded) so new users
-- understand what the addon does, how to open it, and what is shared.
--
-- Drawn from the welcome mockup: one picture holds the ornate frame, the crest and the header; a banner
-- panel on the left changes with the step; the heading, the copy, the dots, the two style cards and the
-- three buttons are live over it (Media/ob_*.tga).
----------------------------------------------------------------------
local UI = GuildOS.UI
local Style = GuildOS.Style
local L = GuildOS.L
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"

-- Retail has no loot master and no attunements (ADR-0026): its welcome, getting-started, privacy and
-- officer steps say what it does have (issues #177, #185: the wishlist and the Loot settings are retail's).
local RETAIL = GuildOS.Client.isRetail

----------------------------------------------------------------------
-- Layout. The picture was laid out in its own pixels; SC brings them to the screen and (X0, Y0) is the
-- picture's top left corner, so every position below is read straight off the mockup.
----------------------------------------------------------------------
local SC, X0, Y0 = 0.47, 26, 34
local W, H = 690, 451
local function gx(x) return (x - X0) * SC end
local function gy(y) return (y - Y0) * SC end

local GOLD  = { 0.98, 0.83, 0.45 }
local PAPER = { 0.96, 0.94, 0.88 }
local DARK  = { 0.16, 0.09, 0.02 }
local GREY  = { 0.62, 0.60, 0.55 }

local function tex(name) return MEDIA .. name .. ".tga" end

-- The steps. `art` is the banner panel (ob_art<N>). The first step is the style step: it is the mockup's.
local STEPS = {
    {
        -- First, where the client draws both styles (#375): the look, before anything else. A pick is
        -- saved at once; the reload it needs waits until the wizard is finished.
        title = L["Choose your style"],
        body  = L["OutlawOS offers two great looks. Pick the one you like, and we'll apply it right away."],
        lockedBody = L["WoW: Forever is switched off for now, so you're on the OutlawOS look."],
        styleStep = true,
        art = 1,
    },
    {
        title = L["What OutlawOS does"],
        body  = (RETAIL and L["An all-in-one guild suite: roster, raid attendance, cores, recruitment, professions, leadership tools and audits — all synced between guildmates who run the addon."]
            or L["An all-in-one guild suite: roster, raid attendance, loot, wishlists, attunements, leadership tools and audits — all synced between guildmates who run the addon."])
            .. "\n\n|cff9a9488" .. L["Made with care by "] .. "|cffFFD700Chehul|r, rehauled for EKO by |cffFFD700Vyctoria|r|r",
        art = 2,
    },
    {
        title = L["Getting started"],
        body  = RETAIL and L["Open it anytime with /outlawos, the minimap button, or a key binding. Click any guildmate to see their full character — gear, spec and professions."]
            or L["Open it anytime with /outlawos, the minimap button, or a key binding. Click any guildmate to see their full character — gear, professions and attunements."],
        art = 3,
    },
    {
        title = L["The guild button"],
        body  = L["By default the guild button (and \"J\") opens OutlawOS. Prefer Blizzard's own guild window for chat history and news? Turn this off; you can still open OutlawOS from the minimap button."],
        guildButtonToggle = true,  -- render the hijack toggle on this step
        art = 4,
    },
    {
        title = L["Data & privacy"],
        body  = RETAIL and L["OutlawOS shares your gear, professions, spec and wishlist with guildmates running the addon, so everyone sees the same roster. Officer notes and trials stay officer-only."]
            or L["OutlawOS shares your gear, professions, attunements, spec and wishlist with guildmates running the addon, so everyone sees the same roster. Officer notes and trials stay officer-only."],
        art = 5,
    },
    {
        title = L["Your raid roles"],
        body  = L["Which roles can you play? Pick any that apply. Your guild's Raiders list picks this up automatically, so officers don't have to set it for you. You can change it later in Settings."],
        roleStep = true,  -- render the self-service role picker on this step
        art = 6,
    },
    {
        title = L["Officer tools"],
        body  = RETAIL and L["As an officer you unlock leadership tools. In Settings > Guild rules, set which guild ranks count as officers. In the Loot window's Rule tab, choose how the guild hands out loot: free roll, Wishlist or DKP."]
            or L["As an officer you unlock leadership tools. In Settings > Guild rules, set which guild ranks count as officers. In the Loot window's Rule tab, choose how the guild hands out loot: /roll, TMB, Wishlist or DKP."],
        officer = true,
        art = 7,
    },
}

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------
-- The picture's serif (EB Garamond) with the game's face as the fallback, as the other pictured screens do.
local function setFont(fs, size, kind)
    local Art = GuildOS.Art
    if Art and Art.SetSerif then
        Art.SetSerif(fs, size, "", kind or "serif")
    else
        if fs:SetFont("Fonts\\FRIZQT__.TTF", size, "") == false then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
    end
end

local function label(parent, size, kind, c, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    setFont(fs, size, kind)
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH(justify or "LEFT")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
    return fs
end

-- The text in the largest size (down to 11) that fits `maxw`: a longer translation, or "Finish and reload".
local function fit(fs, text, maxw, size, kind)
    fs:SetText(text)
    for s = size, 11, -1 do
        setFont(fs, s, kind)
        if fs:GetStringWidth() <= maxw then return end
    end
end

-- English headings are set in title case, as the mockup's are; other languages keep their own casing.
local SMALL = { to = true, the = true, of = true, ["and"] = true, a = true, ["in"] = true, on = true, ["for"] = true }
local function titleCase(s)
    if GuildOS.Locale ~= "enUS" then return s end
    local first = true
    return (s:gsub("(%a)([%w']*)", function(a, rest)
        local word = a .. rest
        if not first and SMALL[word:lower()] then return word end
        first = false
        return a:upper() .. rest
    end))
end

-- One of the picture's buttons: gold, dark bronze or the greyed one. `x0..y1` is the button's place in
-- the mockup; its art carries 4 picture pixels of margin.
local function makeButton(parent, x0, y0, x1, y1, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", gx(x0 - 4), -gy(y0 - 4))
    b:SetSize((x1 - x0 + 8) * SC, (y1 - y0 + 8) * SC)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetAllPoints()
    b.glow:SetBlendMode("ADD")
    b.glow:SetAlpha(0)
    b.label = label(b, size or 18, "serifBold", GOLD, "CENTER")
    b.label:SetPoint("CENTER", 0, 1)
    b.maxw = (x1 - x0) * SC - 26
    b.size = size or 18
    function b:SetLook(art, c)
        self.art = art
        self.tex:SetTexture(tex(art))
        self.glow:SetTexture(tex(art))
        self.label:SetTextColor(c[1], c[2], c[3])
        self.tex:SetVertexColor(1, 1, 1)
    end
    function b:SetLabel(text)
        fit(self.label, text, self.maxw, self.size, "serifBold")
    end
    b:SetScript("OnEnter", function(self) if self:IsEnabled() then self.glow:SetAlpha(0.24) end end)
    b:SetScript("OnLeave", function(self) self.glow:SetAlpha(0) end)
    b:SetScript("OnMouseDown", function(self)
        if self:IsEnabled() then
            self.tex:SetVertexColor(0.78, 0.78, 0.78)
            self.label:SetPoint("CENTER", 1, 0)
        end
    end)
    b:SetScript("OnMouseUp", function(self)
        self.tex:SetVertexColor(1, 1, 1)
        self.label:SetPoint("CENTER", 0, 1)
    end)
    return b
end

-- A lit or unlit orb (the cards' radio, the guild-button toggle, the role buttons).
local function setOrb(t, on)
    t:SetTexture(tex(on and "ob_radio_on" or "ob_radio"))
end

----------------------------------------------------------------------
-- The frame
----------------------------------------------------------------------
-- Card geometry: each card's art carries 14 picture pixels of glow around the frame.
local CARD_W, CARD_H = 463 * SC, 276 * SC
local CARD_POS = { forever = { 508, 440 }, guildos = { 986, 440 } }
local CARD_THUMB = {
    forever = { tex = "ob_thumb_forever", x = 105, y = 43, w = 323, h = 135 },
    guildos = { tex = "ob_thumb_outlaw", x = 103, y = 43, w = 311, h = 135 },
}
local CARD_ORDER = { "forever", "guildos" }

local function BuildFrame()
    local f = CreateFrame("Frame", "GuildOSOnboarding", UIParent)
    f:SetSize(W, H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(50)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()

    -- The picture: frame, crest, header band, panels and the bottom bar, with nothing that changes on it.
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetTexture(tex("ob_bg"))
    f.bg:SetAllPoints()

    -- The banner panel on the left: one per step.
    f.art = f:CreateTexture(nil, "ARTWORK")
    f.art:SetPoint("TOPLEFT", gx(54), -gy(236))
    f.art:SetSize(410 * SC, 589 * SC)

    -- Header: the title and the line under it, and the step count over the dots.
    local title = label(f, 25, "serifBold", GOLD, "LEFT")
    title:SetPoint("LEFT", f, "TOPLEFT", gx(303), -gy(131))
    fit(title, L["Welcome to OutlawOS"] .. "!", 245, 25, "serifBold")
    f.titleText = title

    local sub = label(f, 16, "italic", GOLD, "LEFT")
    sub:SetPoint("LEFT", f, "TOPLEFT", gx(303), -gy(183))
    fit(sub, L["Let\226\128\153s get you set up and ready to go."], 235, 16, "italic")

    local DOT_CX, DOT_CY, DOT_SP = gx(1207), gy(185), 62 * SC
    local stepLbl = label(f, 18, "serifBold", GOLD, "CENTER")
    stepLbl:SetPoint("CENTER", f, "TOPLEFT", DOT_CX, -gy(130))
    f.stepLbl = stepLbl

    -- The dots, joined by a thin line behind them.
    f.line = f:CreateTexture(nil, "BORDER")
    f.line:SetColorTexture(0.70, 0.50, 0.15, 0.95)
    f.line:SetHeight(1.6)
    f.dots = {}
    for i = 1, #STEPS do
        local d = f:CreateTexture(nil, "ARTWORK", nil, 2)
        d:SetTexture(tex("ob_dot"))
        d:SetSize(52 * SC, 52 * SC)
        d:Hide()
        f.dots[i] = d
    end

    -- Heading and copy on the right.
    local heading = label(f, 24, "serifBold", GOLD, "LEFT")
    heading:SetPoint("LEFT", f, "TOPLEFT", gx(525), -gy(293))
    heading:SetWidth(770 * SC)
    heading:SetWordWrap(false)
    f.heading = heading

    local body = label(f, 17, "serif", PAPER, "LEFT")
    body:SetPoint("TOPLEFT", f, "TOPLEFT", gx(525), -gy(333))
    body:SetWidth(770 * SC)
    body:SetJustifyV("TOP")
    body:SetWordWrap(true)
    body:SetSpacing(1)
    body:SetShadowColor(0, 0, 0, 0.8)
    f.body = body

    ------------------------------------------------------------------
    -- Step 1: the two style cards. A style that is locked (Style.LOCKED, the Outlaw look for now) is
    -- shown dimmed and cannot be picked.
    ------------------------------------------------------------------
    f.cards = {}
    for _, id in ipairs(CARD_ORDER) do
        local pos, th = CARD_POS[id], CARD_THUMB[id]
        local card = CreateFrame("Button", nil, f)
        card:SetSize(CARD_W, CARD_H)
        card:SetPoint("TOPLEFT", f, "TOPLEFT", gx(pos[1]), -gy(pos[2]))
        card.id = id
        card.frameTex = card:CreateTexture(nil, "BACKGROUND")
        card.frameTex:SetAllPoints()
        card.thumb = card:CreateTexture(nil, "ARTWORK")
        card.thumb:SetTexture(tex(th.tex))
        card.thumb:SetPoint("TOPLEFT", th.x * SC, -th.y * SC)
        card.thumb:SetSize(th.w * SC, th.h * SC)
        card.orb = card:CreateTexture(nil, "OVERLAY")
        card.orb:SetPoint("TOPLEFT", 30 * SC, -33 * SC)
        card.orb:SetSize(60 * SC, 60 * SC)
        card.name = label(card, 18, "serifBold", GOLD, "CENTER")
        card.name:SetPoint("CENTER", card, "TOPLEFT", CARD_W / 2, -215 * SC)
        card.name:SetText(Style:Name(id))
        card.hl = card:CreateTexture(nil, "HIGHLIGHT")
        card.hl:SetTexture(tex("ob_card_on"))
        card.hl:SetAllPoints()
        card.hl:SetBlendMode("ADD")
        card.hl:SetAlpha(0.18)
        card:SetScript("OnClick", function(self)
            if self.locked then return end
            if Style:Choose(id) then
                f.chosen = id
                f.render()
            end
        end)
        card:SetScript("OnEnter", function(self)
            if self.locked and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:ClearLines(); GameTooltip:AddLine(L["Themes are locked to the Outlaw theme for now."], 1, 0.82, 0.4, true)
                GameTooltip:Show()
            end
        end)
        card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        card:Hide()
        f.cards[id] = card
    end

    ------------------------------------------------------------------
    -- Step 4: the guild-button takeover toggle. Applies at once (default on = opens OutlawOS).
    ------------------------------------------------------------------
    local gb = CreateFrame("Button", nil, f)
    gb:SetSize(330, 34)
    gb:SetPoint("TOPLEFT", f, "TOPLEFT", gx(525), -gy(560))
    gb.orb = gb:CreateTexture(nil, "ARTWORK")
    gb.orb:SetSize(28, 28)
    gb.orb:SetPoint("LEFT", 0, 0)
    gb.text = label(gb, 17, "serifBold", PAPER, "LEFT")
    gb.text:SetPoint("LEFT", gb.orb, "RIGHT", 10, 0)
    gb.text:SetText(L["Guild button opens OutlawOS"])
    function gb:Refresh()
        local on = GuildOS:IsGuildButtonHijacked()
        setOrb(self.orb, on)
        local c = on and GOLD or PAPER
        self.text:SetTextColor(c[1], c[2], c[3])
    end
    gb:SetScript("OnClick", function(self)
        GuildOS:SetSetting("hijackGuildButton", not GuildOS:IsGuildButtonHijacked())
        self:Refresh()
    end)
    gb:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 0.92, 0.6) end)
    gb:SetScript("OnLeave", function(self) self:Refresh() end)
    gb:Hide()
    f.gbToggle = gb

    ------------------------------------------------------------------
    -- Step 6: the self-service role picker: a gold button for each role you play.
    ------------------------------------------------------------------
    local roles = CreateFrame("Frame", nil, f)
    roles:SetSize(3 * 112 + 16, 40)
    roles:SetPoint("TOPLEFT", f, "TOPLEFT", gx(525), -gy(560))
    roles.btns = {}
    local ROLE_ORDER = { { "TANK", L["Tank"] }, { "HEALER", L["Healer"] }, { "DPS", L["DPS"] } }
    for i, r in ipairs(ROLE_ORDER) do
        local b = CreateFrame("Button", nil, roles)
        b:SetSize(112, 40)
        b:SetPoint("LEFT", (i - 1) * 120, 0)
        b.role = r[1]
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.orb = b:CreateTexture(nil, "OVERLAY")
        b.orb:SetSize(24, 24)
        b.orb:SetPoint("LEFT", 12, 0)
        b.text = label(b, 18, "serifBold", GOLD, "CENTER")
        b.text:SetPoint("CENTER", 12, 1)
        b.text:SetText(r[2])
        b.glow = b:CreateTexture(nil, "HIGHLIGHT")
        b.glow:SetAllPoints()
        b.glow:SetBlendMode("ADD")
        b.glow:SetAlpha(0.22)
        b:SetScript("OnClick", function(self)
            local mine = GuildOS:GetMyRoles()
            mine[self.role] = (not mine[self.role]) and true or nil
            GuildOS:SetMyRoles(mine)
            roles.refresh()
        end)
        roles.btns[i] = b
    end
    function roles.refresh()
        local mine = GuildOS:GetMyRoles()
        for _, b in ipairs(roles.btns) do
            local on = mine[b.role] and true or false
            local art = on and "ob_btn_gold" or "ob_btn_dark"
            b.tex:SetTexture(tex(art))
            b.glow:SetTexture(tex(art))
            setOrb(b.orb, on)
            local c = on and DARK or GOLD
            b.text:SetTextColor(c[1], c[2], c[3])
        end
    end
    roles:Hide()
    f.rolePick = roles

    ------------------------------------------------------------------
    -- The bottom bar: Back, Next and Open Settings, where the mockup has them.
    ------------------------------------------------------------------
    local backBtn = makeButton(f, 92, 855, 355, 940, 19)
    backBtn:SetLabel(L["Back"])
    f.backBtn = backBtn

    local nextBtn = makeButton(f, 825, 855, 1122, 940, 19)
    f.nextBtn = nextBtn

    local settingsBtn = makeButton(f, 1147, 855, 1424, 940, 18)
    settingsBtn:SetLook("ob_btn_dark", GOLD)
    settingsBtn:SetLabel(L["Open Settings"])
    settingsBtn:SetScript("OnClick", function()
        GuildOS.UI:OpenWindow("settings")
    end)
    f.settingsBtn = settingsBtn

    f.step = 1
    f.steps = STEPS  -- replaced per-show by ShowOnboarding (officer filtering)

    local function render()
        local s = f.steps[f.step]
        local n = #f.steps

        -- banner panel and header count
        f.art:SetTexture(tex("ob_art" .. (s.art or 1)))
        f.stepLbl:SetText(string.format(L["Step %d of %d"], f.step, n))

        -- dots: the current one lit
        for i, d in ipairs(f.dots) do
            if i <= n then
                local lit = (i == f.step)
                d:SetTexture(tex(lit and "ob_dot_on" or "ob_dot"))
                local px = (lit and 66 or 52) * SC
                d:SetSize(px, px)
                d:ClearAllPoints()
                d:SetPoint("CENTER", f, "TOPLEFT", DOT_CX + (i - (n + 1) / 2) * DOT_SP, -DOT_CY)
                d:Show()
            else
                d:Hide()
            end
        end
        f.line:ClearAllPoints()
        f.line:SetPoint("LEFT", f, "TOPLEFT", DOT_CX - (n - 1) / 2 * DOT_SP, -DOT_CY)
        f.line:SetWidth((n - 1) * DOT_SP)
        f.line:SetShown(n > 1)

        -- heading and copy
        f.heading:SetText(titleCase(s.title))
        f.body:SetText((s.styleStep and Style.LOCKED and s.lockedBody) or s.body)

        -- the style cards (step 1 only)
        for id, card in pairs(f.cards) do
            card:SetShown(s.styleStep and true or false)
            if s.styleStep then
                local locked = Style.LOCKED or not Style:Has(id)
                card.locked = locked
                local on = (id == f.chosen)
                card.frameTex:SetTexture(tex(on and "ob_card_on" or "ob_card"))
                setOrb(card.orb, on)
                card.frameTex:SetDesaturated(locked and not on)
                card.thumb:SetDesaturated(locked and not on)
                card:SetAlpha((locked and not on) and 0.5 or 1)
                card.hl:SetAlpha(locked and 0 or 0.18)
            end
        end

        -- guild-button toggle (step 4) and role picker (step 6)
        if s.guildButtonToggle then f.gbToggle:Refresh(); f.gbToggle:Show() else f.gbToggle:Hide() end
        if s.roleStep then f.rolePick.refresh(); f.rolePick:Show() else f.rolePick:Hide() end

        -- buttons: Back is greyed on the first step, as in the mockup
        if f.step > 1 then
            f.backBtn:Enable()
            f.backBtn:SetLook("ob_btn_dark", GOLD)
        else
            f.backBtn:Disable()
            f.backBtn:SetLook("ob_btn_off", GREY)
        end
        f.backBtn:SetLabel(L["Back"])

        -- A style picked that is not the one on screen: the last button says it reloads (#375).
        local reload = f.chosen ~= nil and f.chosen ~= f.startStyle
        f.nextBtn:SetLook("ob_btn_gold", DARK)
        f.nextBtn:SetLabel(f.step < n and L["Next"] or (reload and L["Finish and reload"] or L["Finish"]))
    end

    backBtn:SetScript("OnClick", function()
        if f.step > 1 then f.step = f.step - 1; render() end
    end)
    -- The game refuses a reload in combat (ADDON_ACTION_BLOCKED, seen in game): finished then, the wizard
    -- closes as ever and the style's reload is offered the moment combat ends, behind the click of the
    -- same dialog Settings uses (#375).
    local afterCombat = CreateFrame("Frame")
    afterCombat:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        -- The style saved by then, not the wizard's: a replay or Settings during the fight may have changed it.
        local want = type(GuildOSDB) == "table" and GuildOSDB.style or nil
        if want and want ~= Style:Current() then
            GuildOS:ShowDialog("GUILDOS_STYLE_RELOAD",
                string.format(L["Reload the interface now to use the %s style?"], Style:Name(want)))
        end
    end)
    f.afterCombat = afterCombat

    nextBtn:SetScript("OnClick", function()
        if f.step < #f.steps then
            f.step = f.step + 1
            render()
        else
            GuildOS:SetSetting("onboarded", true)
            -- The style picked on the first step, if it is not the one on screen: its reload, now that the
            -- wizard is done and nothing of it is lost (#375). Before the wizard is hidden: on WoW: Forever
            -- a click that hid its window first could not reload (ADDON_ACTION_BLOCKED out of combat, seen in
            -- game), while Web's "Publish now", which only calls ReloadUI, reloads.
            if f.chosen ~= nil and f.chosen ~= f.startStyle then
                if not InCombatLockdown() then
                    ReloadUI()
                    return
                end
                GuildOS:Print(L["Can't reload during combat."])
                afterCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
            end
            f:Hide()
        end
    end)

    f.render = render
    return f
end

function GuildOS:ShowOnboarding()
    if not self.onboardingFrame then
        self.onboardingFrame = BuildFrame()
    end
    -- Officer-only steps (e.g. loot system) are skipped for non-officers. The style step is shown while the
    -- themes are locked (the other look is shown switched off) and where the client draws both styles (#375).
    local steps, officer = {}, self:IsOfficer()
    local both = Style.LOCKED or #Style:Available() > 1
    for _, s in ipairs(STEPS) do
        if (not s.officer or officer) and (not s.styleStep or both) then steps[#steps + 1] = s end
    end
    self.onboardingFrame.steps = steps
    self.onboardingFrame.step = 1
    -- The style on screen, and the one already chosen: a style applied in Settings with its reload left for
    -- later is the chosen card, and finishing reloads to it (#375).
    local saved = type(GuildOSDB) == "table" and GuildOSDB.style or nil
    self.onboardingFrame.startStyle = Style:Current()
    self.onboardingFrame.chosen = (saved and Style:Has(saved)) and saved or Style:Current()
    self.onboardingFrame.render()
    self.onboardingFrame:Show()
end

-- Show the wizard once, on first run in a guild.
function GuildOS:MaybeShowOnboarding()
    if not IsInGuild() then return end
    if self:GetSetting("onboarded") then return end
    self:ShowOnboarding()
end
