----------------------------------------------------------------------
-- Guild OS - Home cards
-- The Now tab's grid (UI/Agora.lua places it): six equal cards (#377, the
-- approved sketch Agora.dc.html) that surface the most useful at-a-glance
-- info: the next event and your answer, your readiness (on WoW: Forever, the
-- countdown to the raids), the guild's pulse, recruitment, your loot and the
-- guild's chat, each clicking through to its full tab. A card is a `panel`
-- surface with a 1px line, its title in Mono, 12px inside. Everything is
-- read from existing modules; nothing here owns state. Refreshes on show.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local WHITE      = "Interface\\Buttons\\WHITE8x8"
local PAD        = 16    -- inside a card (the sketch's .card)
local HDR_H      = 18    -- a card's title line (Mono 10)
local STACK      = 8     -- between a card's blocks
local BODY_TOP   = 56
local CARD_H     = 208   -- a card under the column: the height it has in the default 1000x620 window
local CARD_MIN_H = 184   -- beside the column, never shorter: the tab scrolls instead
local CARD_MIN_W = 270   -- two side by side only while each keeps this, or the RSVP buttons wrap
local SETUP_H    = 150
local SIGN_H     = 0    -- the "sign up for raids" banner above the grid
local GUTTER     = 12    -- when the grid is drawn alone (Agora passes its own)
local MARK       = 6     -- the status square (Indicator textures are game art, not the identity's)
local ROW_H      = 24
local LINE_H     = 16    -- a line of the raids countdown
local DASH       = "\226\128\148"   -- a number not known yet
local DOT        = " \194\183 "

local RSVP = { { L["Going"], "yes" }, { L["Tentative"], "tentative" }, { L["Absent"], "no" } }

local function CAL() return GuildOS.Calendar end
local function nowT() return (GetServerTime and GetServerTime()) or time() end
local function myKey() return GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName()) end

-- Hide everything a previous fill created inside a card body.
local function clearBody(body)
    for _, c in pairs({ body:GetChildren() }) do c:Hide() end
    for _, r in pairs({ body:GetRegions() }) do r:Hide() end
end

-- "in 2d 4h" / "in 3h 10m" / "in 25m" / "now".
local function fmtCountdown(dt)
    if dt <= 0 then return L["now"] end
    local d = math.floor(dt / 86400)
    local h = math.floor((dt % 86400) / 3600)
    local m = math.floor((dt % 3600) / 60)
    if d > 0 then return string.format(L["in %dd %dh"], d, h) end
    if h > 0 then return string.format(L["in %dh %dm"], h, m) end
    return string.format(L["in %dm"], math.max(1, m))
end

local function truncate(s, n)
    s = tostring(s or "")
    if GuildOS:Utf8Len(s) <= n then return s end
    return GuildOS:Utf8Head(s, n - 1) .. "..."   -- by characters, never half of one (#104)
end

-- A text in a card body at (x, y): Sans 12 unless a role says otherwise, one line cut at `w`
-- unless it wraps.
local function text(body, s, x, y, w, col, role, wrap)
    local baseSize = (GuildOS.Art and GuildOS.Art.Active()) and 13 or 12
    local fs = UI:CreateText(body, s, baseSize, col.r, col.g, col.b)
    local art = GuildOS.Art and GuildOS.Art.Active()
    if art then
        -- The reference sets its text in a serif: Cinzel for headings, EB Garamond for the rest.
        -- The reference: Cinzel headings over a light humanist sans for the body and its figures.
        local sz = ({ caption = 13, sectionTitle = 14, memberName = 15, tableNum = 14 })[role or ""] or 14
        if role == "sectionTitle" then GuildOS.Art.SetSerif(fs, sz, "", "caps")
        else GuildOS.Art.RefFont(fs, sz) end
    elseif role then
        GuildOS:ApplyFont(fs, nil, role)
    end
    fs:SetPoint("TOPLEFT", x, -y)
    if w then fs:SetWidth(math.max(1, w)) end
    fs:SetWordWrap(wrap == true)
    fs:SetJustifyH("LEFT")
    return fs
end

-- A status line: a 6px square in `col`, then the words in `ink`.
local function markLine(body, col, ink, s, y, w, x)
    x = x or 0
    local sq = body:CreateTexture(nil, "ARTWORK")
    sq:SetTexture(WHITE)
    sq:SetSize(MARK, MARK)
    sq:SetPoint("TOPLEFT", x, -(y + 4))
    sq:SetVertexColor(col.r, col.g, col.b, 1)
    return text(body, s, x + MARK + 8, y, w - MARK - 8, ink)
end

-- A button as wide as its label plus the sketch's padding on each side: CreateButton only grows one
-- whose label spills, so a short label sat against its edges.
local function fit(b, pad)
    b:SetWidth(math.ceil(b.label:GetStringWidth() or 0) + 2 * pad)
    return b
end

-- A link-style button (the sketch's "b g": 4px either side of its mono label).
local function ghost(parent, label)
    return fit(UI:SetButtonVariant(UI:CreateButton(parent, label, 40, 26), "ghost"), 4)
end

----------------------------------------------------------------------
-- Build the cards into `panel` (Agora's grid frame); return the refresh fn.
-- panel.Layout(w, h, fill, gutter) places them and returns the height used.
----------------------------------------------------------------------
function GuildOS:CreateDashboardPanel(panel)
    -- Capture the active theme once when the dashboard frames are built. This flag selects
    -- presentation/layout branches only; all fills continue to read the same live data.
    local outlawArt = GuildOS.Art and GuildOS.Art.Active() or false
    local f = CreateFrame("Frame", nil, panel)
    f:SetAllPoints(panel)

    -- A card opens its tab, and the sub-tab when it names one.
    local function goTab(tabKey, subKey) UI:OpenWindow(tabKey, subKey) end

    -- Card = a `panel` surface with a Mono title + a body frame + click-through. A card whose body
    -- takes clicks itself (the chat: a link, the box) opens its tab from the arrow alone.
    local function makeCard(title, tabKey, subKey, arrowOnly, icon)
        local card = UI:CreatePanel(f, nil, (f:GetFrameLevel() or 1) + 1)
        card:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
        local hdr = UI:CreateHeaderText(card, title)
        hdr:SetPoint("TOPLEFT", PAD, -PAD)
        -- One line, short of the arrow: a long translation cuts, never runs into it (#148).
        hdr:SetPoint("RIGHT", card, "RIGHT", -(PAD + 16), 0)
        hdr:SetWordWrap(false)
        hdr:SetJustifyH("LEFT")
        card.hdr = hdr
        if GuildOS.Art then GuildOS.Art.Card(card, icon) end   -- the Outlaws art: leather, brass corners, icon

        local arrow = UI:CreateText(card, ">", 12, C.label.r, C.label.g, C.label.b)
        arrow:SetPoint("TOPRIGHT", -PAD, -(PAD - 2))
        arrow:SetShown(tabKey ~= nil)
        card.arrow = arrow

        local body = CreateFrame("Frame", nil, card)
        body:SetPoint("TOPLEFT", PAD, -BODY_TOP)
        body:SetPoint("BOTTOMRIGHT", -PAD, PAD)
        card.body = body
        card.innerW, card.innerH = 1, 1

        if tabKey then
            local hit = card
            if arrowOnly then
                hit = CreateFrame("Button", nil, card)
                hit:SetPoint("TOPRIGHT", -4, -4)
                hit:SetSize(28, 22)
                hit:SetScript("OnClick", function() goTab(tabKey, subKey) end)
            else
                card:EnableMouse(true)
                card:SetScript("OnMouseUp", function() goTab(tabKey, subKey) end)
            end
            -- Hovered, a card lights its border as a secondary button does: gold is for selection.
            hit:SetScript("OnEnter", function()
                card:SetBackdropBorderColor(C.label.r, C.label.g, C.label.b, 1)
                arrow:SetTextColor(C.text.r, C.text.g, C.text.b)
            end)
            hit:SetScript("OnLeave", function()
                card:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
                arrow:SetTextColor(C.label.r, C.label.g, C.label.b)
            end)
        end
        return card
    end

    local cNext     = makeCard(L["NEXT EVENT"],      "guild",       "calendar", nil, "icon_calendar")
    if GuildOS.Art then GuildOS.Art.Tavern(cNext) end
    local cReady    = makeCard(L["YOUR READINESS"],  "raids", nil, nil, "icon_raid")
    cReady.hdr:ClearAllPoints()
    cReady.hdr:SetPoint("TOPLEFT", cReady, "TOPLEFT", 54, -23)
    cReady.hdr:SetPoint("RIGHT", cReady, "RIGHT", -116, 0)
    if cReady.arrow and outlawArt then
        cReady.arrow:SetText("View All  >")
        cReady.arrow:SetWidth(70)
        cReady.arrow:SetJustifyH("RIGHT")
    end
    if GuildOS.Art then GuildOS.Art.RaidsCard(cReady) end   -- the reference's bare swords icon, title and View All
    local cPulse    = makeCard(L["GUILD PULSE"],     "roster", nil, nil, "icon_activity")
    if cPulse.arrow and outlawArt then
        cPulse.hdr:SetPoint("RIGHT", cPulse, "RIGHT", -94, 0)
        cPulse.arrow:SetText("Live")
        cPulse.arrow:SetWidth(48)
        cPulse.arrow:SetTextColor(0.90, 0.88, 0.82, 1)
        GuildOS.Art.RefFont(cPulse.arrow, 13)
        cPulse.arrow:SetJustifyH("RIGHT")
        -- Clear of the card's corner ornament, as the reference's "Live" chip sits.
        cPulse.arrow:ClearAllPoints()
        cPulse.arrow:SetPoint("TOPRIGHT", cPulse, "TOPRIGHT", -34, -14)
        -- The chip lives on the same frame as its text: the card's body is a child frame and would cover a
        -- texture drawn on the card itself.
        local host = cPulse.arrow:GetParent() or cPulse
        cPulse.livePill = host:CreateTexture(nil, "ARTWORK")
        cPulse.livePill:SetTexture(GuildOS.Art.Tex("live_pill_dark"))
        cPulse.livePill:SetSize(64, 22)
        cPulse.livePill:SetPoint("TOPRIGHT", cPulse, "TOPRIGHT", -24, -12)
        cPulse.liveDot = host:CreateTexture(nil, "OVERLAY")
        cPulse.liveDot:SetTexture(GuildOS.Art.Tex("status_ok"))
        cPulse.liveDot:SetSize(8, 8)
        cPulse.liveDot:SetPoint("LEFT", cPulse.livePill, "LEFT", 8, 0)
    end
    local cRecruit  = makeCard(L["RECRUITMENT"],     "recruitment", nil, nil, "icon_recruit")
    -- EKO patch: this week's Location of the Week and your bounty board, in Recruitment's place.
    local cEvents   = makeCard("EVENTS",             "guild",       "raffle", nil, "icon_calendar")
    if cEvents.arrow and outlawArt then
        cEvents.hdr:SetPoint("RIGHT", cEvents, "RIGHT", -104, 0)
        cEvents.arrow:SetText("View All  >")
        cEvents.arrow:SetWidth(70)
        cEvents.arrow:SetJustifyH("RIGHT")
    end
    -- Reference: a bare gold calendar, the title in a gold serif, "View All >" in ivory on the same line.
    if GuildOS.Art then
        local okH, errH = pcall(GuildOS.Art.BareHeader, cEvents, "ev_header_cal", 30, { y = -22, right = 110 })
        if not okH then GuildOS:Print("OutlawOS Events header: " .. tostring(errH)) end
    end
    -- The Outlaw mockup uses a clean View All label here, not the older pinned note.
    local cLoot     = makeCard("THE OUTLAW GAZETTE", nil, nil, nil, nil)
    if GuildOS.Art then GuildOS.Art.Gazette(cLoot) end
    -- The OutlawOS update: the top of the right column on the outlaw theme, while a newer release is out.
    local cUpdate = makeCard("OUTLAWOS UPDATE", nil, nil, nil, nil)
    if GuildOS.Art then GuildOS.Art.UpdateCard(cUpdate) end   -- the card paints its own parchment, plank and art
    -- The guild's chat (#126), where "Guild activity" repeated the Activity column beside it.
    local cChat     = makeCard(L["GUILD CHAT"],      "guild",       "chat", true, "icon_chat")
    -- Reference: a bare gold emblem and the title only (no arrow on this card). The invisible arrow hit
    -- area stays, so the card still opens Guild > Chat from its corner.
    if GuildOS.Art then
        local okH, errH = pcall(GuildOS.Art.BareHeader, cChat, "raid_header_swords", 30, { x = 10, y = -17, right = 20, arrow = false })
        if not okH then GuildOS:Print("OutlawOS Chat header: " .. tostring(errH)) end
    end
    -- 1.51.26: Alliance chat is a click away from the guild's (its own feed lives on the Alliance tab).
    do
        local al = CreateFrame("Button", nil, cChat)
        al:SetSize(118, 18); al:SetPoint("TOPRIGHT", cChat, "TOPRIGHT", -26, -16); al:SetFrameLevel(cChat:GetFrameLevel() + 6)
        local alT = al:CreateFontString(nil, "OVERLAY")
        if GuildOS.Art and GuildOS.Art.RefFont then GuildOS.Art.RefFont(alT, 13) else alT:SetFontObject(GameFontHighlightSmall) end
        alT:SetPoint("RIGHT"); alT:SetText("Alliance chat  >"); alT:SetTextColor(0.90, 0.88, 0.82)
        al:SetScript("OnClick", function() UI:OpenWindow("alliance", "chat") end)
        al:SetScript("OnEnter", function(self) alT:SetTextColor(1, 0.93, 0.74); GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Alliance chat", 1, 0.82, 0.2); GameTooltip:AddLine("Opens the chat shared with the allied guilds.", 1, 1, 1, true); GameTooltip:Show() end)
        al:SetScript("OnLeave", function() alT:SetTextColor(0.90, 0.88, 0.82); GameTooltip:Hide() end)
        al:SetShown(GuildOS.Alliance and GuildOS.Alliance.Get and GuildOS.Alliance:Get() ~= nil or false)
        cChat.allyLink = al
    end
    -- Shortcuts for the two things people otherwise shout about in guild chat: finding a group and trading.
    do
        local function link(label, w, x, win, tab, tip)
            local b = CreateFrame("Button", nil, cChat)
            b:SetSize(w, 18); b:SetPoint("TOPRIGHT", cChat, "TOPRIGHT", x, -16); b:SetFrameLevel(cChat:GetFrameLevel() + 6)
            local t = b:CreateFontString(nil, "OVERLAY")
            if GuildOS.Art and GuildOS.Art.RefFont then GuildOS.Art.RefFont(t, 13) else t:SetFontObject(GameFontHighlightSmall) end
            t:SetPoint("RIGHT"); t:SetText(label); t:SetTextColor(0.95, 0.80, 0.42)
            b:SetScript("OnClick", function() UI:OpenWindow(win, tab) end)
            b:SetScript("OnEnter", function(self) t:SetTextColor(1, 0.93, 0.74); GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip, 1, 0.82, 0.2); GameTooltip:Show() end)
            b:SetScript("OnLeave", function() t:SetTextColor(0.95, 0.80, 0.42); GameTooltip:Hide() end)
            return b
        end
        cChat.tradeLink = link("Trade >", 56, -156, "market", nil, "Marketplace: buy, sell and ask for items without filling guild chat.")
        cChat.groupLink = link("Find a group >", 96, -218, "groups", "active", "Group Up: post or join a group for a dungeon or quest.")
    end
    -- If the reference look fails for any reason, the chat falls back to its previous look and says why.
    local okF, chatRefresh = pcall(GuildOS.CreateGuildChatFeed, GuildOS, cChat.body, nil, { reference = outlawArt })
    if not okF then
        GuildOS:Print("OutlawOS Chat reference look failed: " .. tostring(chatRefresh))
        chatRefresh = GuildOS:CreateGuildChatFeed(cChat.body)
    end
    -- The guild's setup, for its GM and officers (issue #217), over the grid while due. WoW: Forever only.
    local cSetup = GuildOS.Activation and makeCard(L["SET UP GUILD OS FOR YOUR GUILD"]) or nil
    if cSetup then cSetup:Hide() end   -- frames are born shown: only Layout decides it is due
    local grid = { cUpdate, cNext, cReady, cPulse, cEvents, cRecruit, cLoot, cChat }
    -- the festival dress (UI/NowFestive.lua): garland and bows on every card, a wreath round the update's crest
    if GuildOS.NowFestive then
        for _, c in ipairs({ cNext, cReady, cPulse, cEvents, cRecruit, cLoot, cChat }) do GuildOS.NowFestive:Register(c, "card") end
        GuildOS.NowFestive:Register(cUpdate, "update")
    end
    -- A full-width banner above the grid: the cores, where the player stands, one button to the sign-up window.
    local cSign = makeCard("SIGN UP FOR RAIDS", nil, nil, nil, "icon_raid")
    cSign:Hide() -- The sign-up action is presented inside Raids Open; no full-width banner in the approved layout.
    local function fillSign(card)
        clearBody(card.body)
        local RS = GuildOS.RaidSignup
        local w = card.innerW
        -- Core sign-ups is hidden for now, while the whole guild signs up on the one raid screen.
        -- Set to true to put its button back on the banner.
        local SHOW_CORE_BUTTON = false
        local btnW, coreW = 170, SHOW_CORE_BUTTON and 110 or 0
        local total = RS and select(3, RS:Summary()) or 0
        local mine = RS and RS:Mine()
        local line1, line2, col = "", "", C.textSoft
        if total == 0 then
            line1 = "Nobody has signed up for raids yet."
        else
            local best = RS:BestDays(3)
            line1 = string.format("%d signed up for raids%s", total, best ~= "" and ("  -  best days: " .. best) or "")
        end
        if mine then
            line2, col = string.format("You are signed up: %s, %s.", RS:DaysText(mine.days), RS:TimesText(mine.times)), C.ok
        else
            line2 = "You are not signed up yet. Pick your role, days and times."
        end
        local textW = w - btnW - coreW - (SHOW_CORE_BUTTON and 24 or 12)
        local fs1 = text(card.body, line1, 0, 2, textW, C.text, nil, true)
        local h1 = math.max(16, math.ceil(fs1:GetStringHeight() or 16))
        text(card.body, line2, 0, 2 + h1 + 6, textW, col, nil, true)
        local b = card.signButton
        if not b then
            b = UI:CreateButton(card.body, mine and "Edit my sign-up" or "Sign up for raids", btnW, 30)
            if UI.SetButtonVariant then UI:SetButtonVariant(b, "primary") end
            b:SetScript("OnClick", function() GuildOS:ShowRaidSignupFrame() end)
            card.signButton = b
        end
        if outlawArt then
            b.label:SetText(mine and "Edit Sign-up" or "Sign Up")
            b:SetWidth(96)
            b:SetHeight(22)
        else
            b.label:SetText(mine and "Edit my sign-up" or "Sign up for raids")
            b:SetWidth(btnW)
            b:SetHeight(30)
        end
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", card.body, "TOPRIGHT", 0, 0)
        -- The reference's Raids Open has no sign-up button; on the Outlaw theme it is reached from the Raids tab.
        b:SetShown(not outlawArt)
        if SHOW_CORE_BUTTON then
            local cb = UI:CreateButton(card.body, "Core sign-ups", coreW, 30)
            cb:SetPoint("RIGHT", b, "LEFT", -8, 0)
            cb:SetScript("OnClick", function() GuildOS:ShowCoreSignupFrame() end)
        end
    end

    local function mountRaidSignupButton()
        local b = cSign.signButton
        if not b then return end
        b:SetParent(cReady)
        b:ClearAllPoints()
        -- The reference's card has no button row: Sign Up sits on the title line, left of View All.
        b:SetSize(84, 22)
        b:SetPoint("TOPRIGHT", cReady, "TOPRIGHT", -116, -16)
        b:SetFrameLevel(cReady:GetFrameLevel() + 5)
        if b.label then
            b.label:ClearAllPoints()
            b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
            b.label:SetWordWrap(false)
            b.label:SetTextColor(C.onGold.r, C.onGold.g, C.onGold.b, 1)   -- dark on the gold fill (the pale gold was for the old dark art)
            b.label:Show()
        end
        b:SetShown(GuildOS.CoreManager ~= nil)
    end

    ------------------------------------------------------------------
    -- Card fills (each clears its body and rebuilds from live data)
    ------------------------------------------------------------------
    -- The Next Event card (OutlawOS): what the event is, when, who is going and what it still needs, in
    -- two columns when the card is wide, with the answer along its foot. A block that has no room is left
    -- out, never squeezed.
    local KIND_COLOR = {
        RAID = { 0.85, 0.35, 0.30 }, DUNGEON = { 0.38, 0.58, 0.92 }, PVP = { 0.90, 0.50, 0.18 },
        FARM = { 0.45, 0.78, 0.38 }, SOCIAL = { 0.90, 0.74, 0.30 }, OTHER = { 0.62, 0.64, 0.74 },
    }
    local PALETTE_RGB = {
        RED = { 0.85, 0.35, 0.30 }, ORANGE = { 0.90, 0.50, 0.18 }, GOLD = { 0.90, 0.74, 0.30 },
        GREEN = { 0.45, 0.78, 0.38 }, BLUE = { 0.38, 0.58, 0.92 }, PURPLE = { 0.66, 0.48, 0.88 },
    }
    local ROLE_NAME = { TANK = "Tank", HEALER = "Healer", DPS = "DPS" }
    local ROLE_LETTER = { TANK = "T", HEALER = "H", DPS = "D" }
    local DISCORD_URL = "https://discord.gg/AdD9kFnQWu"
    local remindedAt = {}   -- event id -> when this client last reminded the guild

    local function bigClock(dt)
        if dt <= 0 then return L["now"] end
        local d = math.floor(dt / 86400)
        local h = math.floor((dt % 86400) / 3600)
        local m = math.floor((dt % 3600) / 60)
        if d > 0 then return string.format("%dd %dh", d, h) end
        if h > 0 then return string.format("%dh %dm", h, m) end
        return string.format("%dm", math.max(1, m))
    end

    local function shortName(n) return (tostring(n or "?"):match("^([^-]+)")) or tostring(n or "?") end

    -- Online guild members who have not answered this event (what a reminder reaches).
    local function unansweredOnline(e)
        local n = 0
        local snap = GuildOS:RosterSnapshot()
        for i = 1, snap.n do
            local row = snap.rows[i]
            local name, isOnline = row.name, row.online
            if isOnline and name then
                local key = GuildOS:GetPlayerKey(shortName(name), GetRealmName())
                if not (e.rsvps and e.rsvps[key]) then n = n + 1 end
            end
        end
        return n
    end

    ------------------------------------------------------------------
    -- Next Event on the Outlaw art: the canonical reference's card. The title and date in an ivory serif, the
    -- countdown in gold lettering (Media/countdown_glyphs, drawn glyph by glyph from the live clock text),
    -- a brass rule, the three RSVP chips (each one still answers that RSVP when clicked) and the gold
    -- "Open Calendar" button. Remind, Copy location and Discord are unchanged but, as the reference shows
    -- none, sit in the header band and appear while the pointer is over the card. Layout is in units of a
    -- 737x262 card and scales with the card's real size. Other themes keep fillNext's own layout.
    ------------------------------------------------------------------
    local CD_TEX = "Interface\\AddOns\\OutlawOS\\Media\\countdown_glyphs.tga"
    local CD_GLYPH = {
        ["0"] = { 0, 0, 53.3 },
        ["1"] = { 1, 0, 53.3 },
        ["2"] = { 2, 0, 53.3 },
        ["3"] = { 3, 0, 53.3 },
        ["4"] = { 4, 0, 53.3 },
        ["5"] = { 5, 0, 53.3 },
        ["6"] = { 6, 0, 53.3 },
        ["7"] = { 7, 0, 53.3 },
        ["8"] = { 0, 1, 53.3 },
        ["9"] = { 1, 1, 53.3 },
        ["d"] = { 2, 1, 59.2 },
        ["h"] = { 3, 1, 64.8 },
        ["m"] = { 4, 1, 95.7 },
        ["n"] = { 5, 1, 66.8 },
        ["o"] = { 6, 1, 60.8 },
        ["w"] = { 7, 1, 87.5 },
        [" "] = { nil, nil, 29.3 },
    }
    local CD_CELL, CD_BASE, CD_LPAD, CD_TRACK = 128, 100, 10, -3   -- atlas cell, baseline row, left pad, tracking

    local function neTex(name) return GuildOS.Art.Tex(name) end

    -- A serif at `size`: Friz Quadrata, or the game's own face when the player chose the game font.
    local function neFont(fs, size)
        local gameOnly = GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
        local face = gameOnly and STANDARD_TEXT_FONT or (GuildOS.Art and GuildOS.Art.FONTS and GuildOS.Art.FONTS.serif) or "Fonts\\FRIZQT__.TTF"
        local ok, res = pcall(fs.SetFont, fs, face, size, "")
        if not ok or res == false then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
    end

    local function neText(parent, s2, size, r, g, b)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        neFont(fs, size)
        fs:SetTextColor(r, g, b, 1)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.85)
        fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
        fs:SetText(s2)
        return fs
    end

    -- A 128x64 texture drawn in three pieces (caps of `capSrc` source pixels) so it stretches to any width.
    local function neSlice(parent, name, h, capSrc, layer, sub)
        local capW = math.max(2, math.floor(capSrc * h / 64 + 0.5))
        local u = capSrc / 128
        local function piece()
            local t = parent:CreateTexture(nil, layer, nil, sub or 0)
            t:SetTexture(neTex(name))
            return t
        end
        local lt, rt, mt = piece(), piece(), piece()
        lt:SetTexCoord(0, u, 0, 1)
        lt:SetPoint("TOPLEFT"); lt:SetPoint("BOTTOMLEFT"); lt:SetWidth(capW)
        rt:SetTexCoord(1 - u, 1, 0, 1)
        rt:SetPoint("TOPRIGHT"); rt:SetPoint("BOTTOMRIGHT"); rt:SetWidth(capW)
        mt:SetTexCoord(u, 1 - u, 0, 1)
        mt:SetPoint("TOPLEFT", lt, "TOPRIGHT"); mt:SetPoint("BOTTOMRIGHT", rt, "BOTTOMLEFT")
        return { lt, rt, mt }
    end

    -- The clock in gold glyphs, left edge at x and baseline baseY (card coordinates, from the top-left), at
    -- scale k. Returns the width drawn, or nil when the text has a character the set lacks (a translated
    -- "now"), in which case the caller draws it as ordinary text.
    local function neCountdown(parent, card, str, x, baseY, k)
        for i = 1, #str do
            if not CD_GLYPH[str:sub(i, i)] then return nil end
        end
        local pen = 0
        for i = 1, #str do
            local g = CD_GLYPH[str:sub(i, i)]
            if g[1] then
                -- A soft gold glow behind each glyph, as in the reference's countdown.
                if GuildOS.Art and GuildOS.Art.Active() then
                    local gl = parent:CreateTexture(nil, "OVERLAY", nil, 4)
                    gl:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\countdown_glow.tga")
                    gl:SetBlendMode("ADD")
                    gl:SetAlpha(0.5)
                    gl:SetSize(CD_CELL * k * 2.1, CD_CELL * k * 2.1)
                    gl:SetPoint("TOPLEFT", card, "TOPLEFT", x + (pen - CD_LPAD) * k - CD_CELL * k * 0.55, -(baseY - CD_BASE * k) + CD_CELL * k * 0.55)
                end
                local t = parent:CreateTexture(nil, "OVERLAY", nil, 5)
                t:SetTexture(CD_TEX)
                t:SetTexCoord(g[1] * 128 / 1024, (g[1] + 1) * 128 / 1024, g[2] * 128 / 256, (g[2] + 1) * 128 / 256)
                t:SetSize(CD_CELL * k, CD_CELL * k)
                t:SetPoint("TOPLEFT", card, "TOPLEFT", x + (pen - CD_LPAD) * k, -(baseY - CD_BASE * k))
                if GuildOS.Art and GuildOS.Art.Active() then
                    -- A second pass a little to the right: heavier strokes, as the reference's numerals.
                    local t2 = parent:CreateTexture(nil, "OVERLAY", nil, 5)
                    t2:SetTexture(CD_TEX)
                    t2:SetTexCoord(g[1] * 128 / 1024, (g[1] + 1) * 128 / 1024, g[2] * 128 / 256, (g[2] + 1) * 128 / 256)
                    t2:SetSize(CD_CELL * k, CD_CELL * k)
                    t2:SetPoint("TOPLEFT", card, "TOPLEFT", x + (pen - CD_LPAD) * k + 1.4 * k, -(baseY - CD_BASE * k))
                    t2:SetAlpha(0.85)
                end
            end
            pen = pen + g[3] + CD_TRACK
        end
        return pen * k
    end

    local function fillNextArt(card, e, cal, web)
        local body = card.body
        local cw = card:GetWidth() or 0
        if cw < 50 then cw = (card.innerW or 1) + 2 * PAD end
        local ch = card:GetHeight() or 0
        if ch < 50 then ch = (card.innerH or 150) + BODY_TOP + PAD end
        local sc = math.max(0.62, math.min(1.15, math.min(cw / 737, ch / 262)))
        local function S(n) return math.floor(n * sc + 0.5) end
        local safe = GuildOS.SanitizeUserText and function(s2, n) return GuildOS:SanitizeUserText(s2, n) end or function(s2) return s2 end
        local dt = (e.when or 0) - nowT()
        local comp = cal:GetComposition(e)
        local mine = cal:MyRsvp(e)
        local kindTxt = (cal.KindLabel and cal:KindLabel(e.kind)) or ""

        ---------------- title and date ----------------
        local colMax = math.max(120, math.floor(cw * 0.40) - S(30))
        local titleFs = neText(body, truncate(safe(e.title or "?"), 30), S(24), 0.94, 0.90, 0.81)
        local tsize = S(24)
        while tsize > 12 and titleFs:GetStringWidth() > colMax do
            tsize = tsize - 1
            neFont(titleFs, tsize); titleFs:SetText(titleFs:GetText())
        end
        titleFs:SetPoint("LEFT", card, "TOPLEFT", S(30), -S(78))

        local dIcon = body:CreateTexture(nil, "OVERLAY", nil, 4)
        dIcon:SetTexture(neTex("icon_calendar"))
        dIcon:SetSize(S(16), S(16))
        dIcon:SetVertexColor(0.96, 0.77, 0.42, 1)
        dIcon:SetPoint("LEFT", card, "TOPLEFT", S(30), -S(106))
        -- English reads "Fri, Dec 4, 6:00 PM" as in the reference; other languages keep their own date format.
        local fmt = L["%a %d %b, %H:%M"]
        local when
        if fmt == "%a %d %b, %H:%M" then
            when = GuildOS:LocalDate("%a, %b %d, %I:%M %p", e.when)
            when = when:gsub("(%a), (%a+) 0(%d)", "%1, %2 %3")
            when = when:gsub(", 0(%d:)", ", %1")
        else
            when = GuildOS:LocalDate(fmt, e.when)
        end
        if kindTxt ~= "" then when = when .. "   \226\128\162   " .. kindTxt end
        local dateMax = math.max(120, math.floor(cw * 0.46) - S(52))
        local dateFs = neText(body, when, S(15), 0.90, 0.86, 0.76)
        local dsize = S(15)
        while dsize > 10 and dateFs:GetStringWidth() > dateMax do
            dsize = dsize - 1
            neFont(dateFs, dsize); dateFs:SetText(dateFs:GetText())
        end
        dateFs:SetPoint("LEFT", card, "TOPLEFT", S(52), -S(106))

        ---------------- countdown, rule ----------------
        local cdStr = bigClock(dt)
        local k = 0.72 * sc
        -- The reference's countdown is a large off-white serif, not the gold glyph set.
        do
            local big = neText(body, cdStr, S(64), 0.94, 0.91, 0.84)
            GuildOS.Art.SetSerif(big, S(64), "")
            big:SetShadowOffset(2, -2); big:SetShadowColor(0, 0, 0, 0.9)
            big:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", S(30), S(66))
        end
        local rule = body:CreateTexture(nil, "ARTWORK")
        rule:SetTexture(neTex("nextevent_rule"))
        rule:SetSize(math.floor(cw * 0.58), S(8))
        rule:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", S(30), S(56))

        ---------------- RSVP chips ----------------
        local chipH, chipGap = S(34), S(5)
        local defs = {
            { RSVP[1], comp.yes or 0, "rsvp_going", 0.47, 0.78, 0.43 },
            { RSVP[2], comp.tentative or 0, "rsvp_tentative", 0.91, 0.66, 0.25 },
            { RSVP[3], comp.no or 0, "rsvp_absent", 0.91, 0.35, 0.30 },
        }
        local role = (not e.noRole) and ((mine and mine.role) or "DPS") or nil
        local chips = {}
        local cx = S(33)
        for _, d in ipairs(defs) do
            local label, status = d[1][1], d[1][2]
            local b = CreateFrame("Button", nil, body)
            b:SetHeight(chipH)
            neSlice(b, "nextevent_chip", chipH, 24, "BACKGROUND", 0)
            local sel = neSlice(b, "nextevent_chip", chipH, 24, "BORDER", 0)
            local picked = (not web) and mine ~= nil and mine.status == status
            for _, t in ipairs(sel) do
                t:SetBlendMode("ADD"); t:SetVertexColor(0.85, 0.62, 0.22, 1)
                t:SetAlpha(0.55); t:SetShown(picked)
            end
            local ic = b:CreateTexture(nil, "ARTWORK")
            ic:SetTexture(neTex(d[3])); ic:SetSize(S(22), S(22)); ic:SetPoint("LEFT", b, "LEFT", S(6), 0)
            local num = neText(b, tostring(d[2]), S(14), d[4], d[5], d[6])
            num:SetPoint("LEFT", ic, "RIGHT", S(7), 0)
            local lab = neText(b, label, S(14), 0.80, 0.83, 0.88)
            lab:SetPoint("LEFT", num, "RIGHT", S(5), 0)
            local wChip = S(6) + S(22) + S(7) + math.ceil(num:GetStringWidth() or 0) + S(5) + math.ceil(lab:GetStringWidth() or 0) + S(14)
            b:SetWidth(wChip)
            b:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", cx, S(14))
            cx = cx + wChip + chipGap
            b.status = status
            if not web then
                b:SetScript("OnClick", function() cal:Rsvp(e.id, status, role); f.Refresh() end)
                chips[#chips + 1] = b
            end
            b:SetScript("OnEnter", function(self)
                if not picked then for _, t in ipairs(sel) do t:SetAlpha(0.32); t:Show() end end
                if GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(label)
                    GameTooltip:AddLine(web and L["Sign up in Discord or on the website."] or "Click to answer", 0.8, 0.8, 0.8, true)
                    GameTooltip:Show()
                end
            end)
            b:SetScript("OnLeave", function()
                if not picked then for _, t in ipairs(sel) do t:Hide() end end
                if GameTooltip then GameTooltip:Hide() end
            end)
        end
        card.rsvp = chips
        local chipsEnd = cx - chipGap

        ---------------- the gold Open Calendar button ----------------
        local label = L["Open calendar"]
        if label == "Open calendar" then label = "Open Calendar" end
        local ob = CreateFrame("Button", nil, body)
        local obH, obSize = S(41), S(16)
        local obT = neText(ob, label, obSize, 0.24, 0.14, 0.06)
        obT:SetShadowOffset(0, -1); obT:SetShadowColor(1, 0.9, 0.6, 0.35)
        local obW = math.max(S(150), math.ceil(obT:GetStringWidth() or 0) + S(52))
        local compact = chipsEnd + S(14) + obW > cw - S(26)
        if compact then
            -- No room beside the chips (a narrow card): a smaller button in the header band instead.
            obH, obSize = S(26), S(13)
            neFont(obT, obSize); obT:SetText(label)
            obW = math.ceil(obT:GetStringWidth() or 0) + S(32)
        end
        obT:SetPoint("CENTER", ob, "CENTER", 0, 1)
        ob:SetSize(obW, obH)
        neSlice(ob, "nextevent_button", obH, 16, "BACKGROUND", 0)
        -- The reference's Open Calendar is a solid gold face; the slice keeps the outer border.
        local face = ob:CreateTexture(nil, "BACKGROUND", nil, 1)
        face:SetTexture(WHITE)
        face:SetPoint("TOPLEFT", ob, "TOPLEFT", 3, -3)
        face:SetPoint("BOTTOMRIGHT", ob, "BOTTOMRIGHT", -3, 3)
        face:SetVertexColor(0.87, 0.70, 0.40, 1)
        local glow = neSlice(ob, "nextevent_button_hover", obH, 16, "BORDER", 0)
        for _, t in ipairs(glow) do t:Hide() end
        ob:SetScript("OnEnter", function() for _, t in ipairs(glow) do t:Show() end end)
        ob:SetScript("OnLeave", function() for _, t in ipairs(glow) do t:Hide() end; obT:SetPoint("CENTER", ob, "CENTER", 0, 1) end)
        ob:SetScript("OnMouseDown", function() obT:SetPoint("CENTER", ob, "CENTER", 0, 0) end)
        ob:SetScript("OnMouseUp", function() obT:SetPoint("CENTER", ob, "CENTER", 0, 1) end)
        ob:SetScript("OnClick", function() UI:OpenWindow("guild", "calendar", e.when) end)
        if compact then
            ob:SetPoint("TOPRIGHT", card, "TOPRIGHT", -S(24), -S(13))
        else
            ob:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -S(26), S(14))
        end

        ---------------- Remind / Copy location / Discord ----------------
        local tools = {}
        local function tool(label2, run) tools[#tools + 1] = { label2, run } end
        if GuildOS:IsOfficer() and not e.canceled and dt > 0 and not web then
            local n = unansweredOnline(e)
            if n > 0 then
                tool(string.format(L["Remind (%d)"], n), function()
                    if (remindedAt[e.id] or 0) > nowT() - 1800 then
                        GuildOS:Print(L["The guild was reminded in the last 30 minutes."])
                        return
                    end
                    remindedAt[e.id] = nowT()
                    local msg = string.format("Reminder: %s is %s. If you haven't signed up yet, open OutlawOS (Now tab) and tap Going, Tentative or Absent.",
                        truncate(safe(e.title or "?"), 40), GuildOS:LocalDate("%a %d %b at %H:%M", e.when))
                    SendChatMessage(msg, "GUILD")
                end)
            end
        end
        if e.location and e.location ~= "" then
            tool(L["Copy location"], function() GuildOS:ShowExportPopup(L["Meeting point"], safe(e.location, 48)) end)
        end
        tool("Discord", function() GuildOS:ShowExportPopup(L["Discord invite"], DISCORD_URL) end)

        local tf = CreateFrame("Frame", nil, body)
        tf:SetFrameLevel(body:GetFrameLevel() + 6)
        tf:SetHeight(S(22))
        tf:SetPoint("TOPRIGHT", card, "TOPRIGHT", -(compact and (obW + S(40)) or S(30)), -S(13))
        local prev, total = nil, 0
        for i = #tools, 1, -1 do
            local t = tools[i]
            local tb = CreateFrame("Button", nil, tf)
            local fs = neText(tb, t[1], S(13), 0.84, 0.76, 0.58)
            tb:SetSize(math.ceil(fs:GetStringWidth() or 0) + S(14), S(22))
            fs:SetPoint("CENTER", tb, "CENTER", 0, 0)
            tb:SetScript("OnClick", t[2])
            tb:SetScript("OnEnter", function() fs:SetTextColor(1, 0.93, 0.74, 1) end)
            tb:SetScript("OnLeave", function() fs:SetTextColor(0.84, 0.76, 0.58, 1) end)
            if prev then tb:SetPoint("RIGHT", prev, "LEFT", 0, 0) else tb:SetPoint("RIGHT", tf, "RIGHT", 0, 0) end
            prev = tb
            total = total + tb:GetWidth()
        end
        tf:SetWidth(math.max(1, total))
        tf:Hide()
        if card.neTools and card.neTools ~= tf then card.neTools:Hide() end
        card.neTools = tf
        if not card.neDriver then
            -- The three links show only while the pointer is over the card.
            local driver, acc = CreateFrame("Frame", nil, card), 0
            driver:SetScript("OnUpdate", function(_, el)
                acc = acc + el
                if acc < 0.08 then return end
                acc = 0
                local links = card.neTools
                if not links then return end
                local over = false
                if card:IsVisible() then
                    if card.IsMouseOver then over = card:IsMouseOver() and true or false
                    elseif MouseIsOver then over = MouseIsOver(card) and true or false end
                end
                if over ~= links:IsShown() then links:SetShown(over) end
            end)
            card.neDriver = driver
        end
    end

    local function fillNext(card)
        local body, w = card.body, card.innerW
        clearBody(body)
        local cal = CAL()
        local e = cal and cal:NextEvent()
        if card.kindBar then card.kindBar:Hide() end
        if not e then
            text(body, L["No upcoming events scheduled."], 0, 0, w, C.textSoft, nil, true)
            return
        end
        -- The Outlaw art has its own composition (the canonical reference); every other look continues below.
        if GuildOS.Art and GuildOS.Art.Active() then
            return fillNextArt(card, e, cal, cal:IsWebEvent(e))
        end
        local H = card.innerH or 150
        local web = cal:IsWebEvent(e)
        local art = GuildOS.Art and GuildOS.Art.Active()
        local FOOT = web and 20 or 34          -- the answer's row, kept clear
        local ROW = 16
        local function fits(y, h) return y + h <= H - FOOT end

        -- The kind's (or the event's own) colour: an edge bar down the card and a square by the title.
        local rgb = (e.color and PALETTE_RGB[e.color]) or KIND_COLOR[e.kind or "RAID"] or KIND_COLOR.OTHER
        if not card.kindBar then
            card.kindBar = card:CreateTexture(nil, "ARTWORK")
            card.kindBar:SetPoint("TOPLEFT", 1, -1)
            card.kindBar:SetPoint("BOTTOMLEFT", 1, 1)
            card.kindBar:SetWidth(3)
        end
        card.kindBar:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
        card.kindBar:Show()

        local two = w >= 440
        local colW = two and (math.floor(w * 0.52) - 10) or w
        local rx = two and (math.floor(w * 0.52) + 6) or 0
        local rw = two and (w - rx) or w
        local kindTxt = (cal.KindLabel and cal:KindLabel(e.kind)) or ""
        local comp = cal:GetComposition(e)
        local dt = (e.when or 0) - nowT()
        local safe = GuildOS.SanitizeUserText and function(s2, n) return GuildOS:SanitizeUserText(s2, n) end or function(s2) return s2 end

        ---------------- left column ----------------
        local y = 0
        local sq = body:CreateTexture(nil, "ARTWORK")
        sq:SetTexture("Interface\\Buttons\\WHITE8x8")
        sq:SetSize(8, 8)
        sq:SetPoint("TOPLEFT", 0, -5)
        sq:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
        text(body, truncate(safe(e.title or "?"), 30), 14, 0, colW - 14, C.text, "sectionTitle")
        y = 20
        local when = GuildOS:LocalDate(L["%a %d %b, %H:%M"], e.when)
        if kindTxt ~= "" then when = when .. DOT .. kindTxt end
        text(body, when, 0, y, colW, C.label, "caption")
        y = y + 18
        -- The countdown, large: the number members check most.
        local mono = fits(y, 44) and H >= 150
        if mono then
            local big = text(body, bigClock(dt), 0, y, colW, dt <= 3 * 3600 and C.gold or C.text, "countdown")
            y = y + math.max(40, math.ceil(big:GetStringHeight() or 40)) + 4
        else
            text(body, fmtCountdown(dt), 0, y, colW, C.text, "memberName")
            y = y + ROW + 2
        end
        -- The approved event card keeps the image and countdown prominent. Other themes retain
        -- the original host/location/details density.
        local mine = cal:MyRsvp(e)
        local lead = (e.lead and e.lead ~= "" and e.lead) or e.author
        if not art and lead and fits(y, ROW) then
            local hosted = L["Hosted by"] .. " " .. safe(shortName(lead), 32)
            if e.coHost and e.coHost ~= "" then hosted = hosted .. " + " .. safe(shortName(e.coHost), 32) end
            text(body, truncate(hosted, 44), 0, y, colW, C.textSoft, "caption")
            y = y + ROW
        end
        if not art and e.location and e.location ~= "" and fits(y, ROW) then
            text(body, truncate(L["Meet at"] .. ": " .. safe(e.location, 48), 46), 0, y, colW, C.textSoft, "caption")
            y = y + ROW
        end
        -- Your answer in words, so it reads without looking at the buttons.
        if not art and fits(y, ROW) then
            local line, col
            if web then line, col = nil, nil
            elseif not mine then line, col = L["You have not answered yet."], C.warn
            elseif mine.status == "yes" then line, col = L["You: going"] .. ((mine.role and not e.noRole) and (" · " .. (ROLE_NAME[mine.role] or mine.role)) or ""), C.ok
            elseif mine.status == "tentative" then line, col = L["You: tentative"], C.textSoft
            elseif mine.status == "wait" then line, col = L["You: on standby"], C.warn
            else line, col = L["You: absent"], C.textSoft end
            if line then text(body, line, 0, y, colW, col, "caption"); y = y + ROW end
        end
        -- Roles against the spots the event asks for: a bar each when it names spots, else the plain counts.
        local leftEnd = y
        local slots = e.slots
        if not art and fits(y + 4, 3 * ROW) and not web and not e.noRole then
            y = y + 4
            for _, role in ipairs({ "TANK", "HEALER", "DPS" }) do
                local have, need = comp.roles[role] or 0, slots and slots[role] or nil
                text(body, ROLE_NAME[role], 0, y, 52, C.label, "caption")
                if need then
                    local bar = UI:CreateProgressBar(body, math.max(20, colW - 52 - 52), 6)
                    bar:SetPoint("TOPLEFT", 52, -(y + 4))
                    bar:SetProgress(math.min(1, have / need))
                    text(body, have .. "/" .. need, colW - 44, y, 44, have >= need and C.ok or C.textSoft, "tableNum")
                else
                    text(body, tostring(have), 52, y, 40, C.textSoft, "tableNum")
                end
                y = y + ROW
            end
            leftEnd = y
        elseif not art and not web and not e.noRole and fits(y, ROW) then
            text(body, string.format("%dT %dH %dD", comp.roles.TANK, comp.roles.HEALER, comp.roles.DPS), 0, y, colW, C.textSoft, "tableNum")
            leftEnd = y + ROW
        end

        ---------------- right column ----------------
        local ry = 0
        local rcol = two and rx or 0
        if not two then ry = leftEnd + 4 end
        local going, maybe = {}, {}
        for _, r in pairs(web and cal:WebSignups(e) or e.rsvps or {}) do
            if r.status == "yes" then going[#going + 1] = r
            elseif r.status == "tentative" then maybe[#maybe + 1] = r end
        end
        local function byTime(a, b) return (a.ts or 0) < (b.ts or 0) end
        table.sort(going, byTime); table.sort(maybe, byTime)
        if art then
            -- Keep the tavern sign visible: summarize attendance in three compact rows. The full
            -- attendee list remains available from the existing Calendar screen.
            local summary = {
                { comp.yes or 0, "Going", C.ok },
                { comp.tentative or 0, "Tentative", C.warn },
                { comp.no or 0, "Absent", C.danger },
            }
            local chipW, chipH, chipGap = math.min(136, math.floor((w - 16) / 3)), 28, 8
            for i, item in ipairs(summary) do
                local xx, yy = (i - 1) * (chipW + chipGap), 86
                local edge = body:CreateTexture(nil, "BORDER")
                edge:SetTexture(WHITE)
                edge:SetPoint("TOPLEFT", body, "TOPLEFT", xx, -yy)
                edge:SetSize(chipW, chipH)
                edge:SetColorTexture(0.62, 0.47, 0.27, 0.78)
                local fill = body:CreateTexture(nil, "ARTWORK")
                fill:SetTexture(WHITE)
                fill:SetPoint("TOPLEFT", body, "TOPLEFT", xx + 1, -(yy + 1))
                fill:SetSize(chipW - 2, chipH - 2)
                fill:SetColorTexture(0.025, 0.055, 0.09, 0.96)
                local jewel = body:CreateTexture(nil, "OVERLAY")
                jewel:SetTexture(WHITE)
                jewel:SetSize(8, 8)
                jewel:SetPoint("LEFT", body, "TOPLEFT", xx + 8, -(yy + 13))
                jewel:SetVertexColor(item[3].r, item[3].g, item[3].b, 1)
                text(body, tostring(item[1]) .. "  " .. item[2], xx + 22, yy + 6, chipW - 28, item[3], "caption")
            end
        else
            local function nameLine(r, dim)
                local cc = r.class and GuildOS.ClassColors and GuildOS.ClassColors[r.class]
                local col = dim and C.textSoft or (cc or C.text)
                local label = safe(shortName(r.name), 24) .. ((r.role and not e.noRole) and ("  " .. (ROLE_LETTER[r.role] or "")) or "")
                text(body, label, rcol, ry, rw, col, "caption")
                ry = ry + 14
            end
            if fits(ry, ROW) then
                text(body, string.format(L["%d going · %d tentative"], comp.yes, comp.tentative):upper(), rcol, ry, rw, C.label, "caption")
                ry = ry + ROW + 2
            end
            local descReserve = (e.note and e.note ~= "") and (3 * 14 + 4) or 0
            if #going == 0 and #maybe == 0 and fits(ry, ROW) then
                text(body, L["No one yet. Be the first."], rcol, ry, rw, C.textSoft, "caption")
                ry = ry + ROW
            end
            local shown, total = 0, #going + #maybe
            for _, list in ipairs({ going, maybe }) do
                for _, r in ipairs(list) do
                    if fits(ry, 14 + descReserve) and (two or ry < leftEnd + 4 + 14 * 5) then
                        nameLine(r, list == maybe); shown = shown + 1
                    end
                end
            end
            if shown > 0 and shown < total and fits(ry, 14) then
                text(body, "+" .. (total - shown), rcol, ry, rw, C.label, "caption")
                ry = ry + 14
            end
            local note = e.note and strtrim(e.note) or ""
            if note ~= "" and fits(ry + 4, 28) then
                ry = ry + 4
                local d = text(body, safe(note, 200), rcol, ry, rw, C.textSoft, "caption", true)
                if d.SetMaxLines then d:SetMaxLines(math.max(2, math.min(3, math.floor((H - FOOT - ry) / 14)))) end
                ry = ry + math.ceil(d:GetStringHeight() or 28) + 2
            end
        end

        ---------------- later this week ----------------
        local ly = art and 120 or (math.max(leftEnd, ry) + 8)
        local later = {}
        for _, ev in ipairs(cal:GetUpcoming(false)) do
            if ev.id ~= e.id and (ev.when or 0) > nowT() and #later < 3 then later[#later + 1] = ev end
        end
        local laterHead = art and 14 or ROW
        local laterRow = art and 12 or 14
        if #later > 0 and fits(ly, laterHead + #later * laterRow) then
            text(body, L["LATER"], 0, ly, w, C.label, "caption")
            ly = ly + laterHead
            for _, ev in ipairs(later) do
                local b = CreateFrame("Button", nil, body)
                b:SetPoint("TOPLEFT", 0, -ly)
                b:SetSize(w, laterRow)
                local fs = text(b, GuildOS:LocalDate(L["%a %d %b %H:%M"], ev.when) .. DOT .. truncate(safe(ev.title or "?"), 30), 0, 0, w, C.textSoft, "caption")
                b:SetScript("OnClick", function() UI:OpenWindow("guild", "calendar", ev.when) end)
                b:SetScript("OnEnter", function() fs:SetTextColor(C.text.r, C.text.g, C.text.b) end)
                b:SetScript("OnLeave", function() fs:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b) end)
                ly = ly + laterRow
            end
        end

        ---------------- the foot: answer on the left, tools on the right ----------------
        local tools = {}
        local function tool(label, run)
            local b = ghost(body, label)
            b:SetScript("OnClick", run)
            tools[#tools + 1] = b
        end
        if GuildOS:IsOfficer() and not e.canceled and dt > 0 and not web then
            local n = unansweredOnline(e)
            if n > 0 then
                tool(string.format(L["Remind (%d)"], n), function()
                    if (remindedAt[e.id] or 0) > nowT() - 1800 then
                        GuildOS:Print(L["The guild was reminded in the last 30 minutes."])
                        return
                    end
                    remindedAt[e.id] = nowT()
                    local msg = string.format("Reminder: %s is %s. If you haven't signed up yet, open OutlawOS (Now tab) and tap Going, Tentative or Absent.",
                        truncate(safe(e.title or "?"), 40), GuildOS:LocalDate("%a %d %b at %H:%M", e.when))
                    SendChatMessage(msg, "GUILD")
                end)
            end
        end
        if e.location and e.location ~= "" then
            tool(L["Copy location"], function() GuildOS:ShowExportPopup(L["Meeting point"], safe(e.location, 48)) end)
        end
        tool("Discord", function() GuildOS:ShowExportPopup(L["Discord invite"], DISCORD_URL) end)

        -- A raid planned on the site is answered there: no buttons of the game's own (#146).
        local answerW = 0
        if web then
            local where = text(body, L["Sign up in Discord or on the website."], 0, 0, w, C.textSoft, nil, true)
            where:ClearAllPoints()
            where:SetPoint("BOTTOMLEFT", 0, 4)
            answerW = math.ceil(where:GetStringWidth() or 0)
        else
            -- The answer, along the card's foot (keeps the player's current role). Until it is given,
            -- "Going" is the screen's one primary (the sketch); once given, that answer is the selected one.
            local role = (not e.noRole) and ((mine and mine.role) or "DPS") or nil
            local bar = CreateFrame("Frame", nil, body)
            bar:SetPoint("BOTTOMLEFT", 0, 0)
            bar:SetWidth(math.max(1, w))
            local buttons = {}
            for _, opt in ipairs(RSVP) do
                local b = UI:CreateButton(bar, opt[1], 40, 26)
                if not mine and opt[2] == "yes" then UI:SetButtonVariant(b, "primary") end
                fit(b, 12)
                UI:SetSelected(b, mine ~= nil and mine.status == opt[2])
                b:SetScript("OnClick", function() cal:Rsvp(e.id, opt[2], role); f.Refresh() end)
                b.status = opt[2]
                buttons[#buttons + 1] = b
                answerW = answerW + b:GetWidth() + STACK
            end
            -- A translation too long for one row wraps the buttons rather than running out of the card.
            UI:FlowBar(bar, buttons, { gap = STACK, rowGap = 4, rowH = 26 })
            card.rsvp = buttons
        end
        -- The tools sit at the right of the same row, lowest priority dropped first when it is full.
        local used = answerW + 12
        local shownTools = {}
        -- Outlaw art: the reference's gold "Open Calendar" button closes the row, using the calendar route
        -- the card's list rows already take.
        local calBtn
        if art then
            calBtn = fit(UI:SetButtonVariant(UI:CreateButton(body, L["Open calendar"], 40, 26), "primary"), 12)
            calBtn:SetScript("OnClick", function() UI:OpenWindow("guild", "calendar", e.when) end)
            if used + calBtn:GetWidth() + 4 <= w then
                used = used + calBtn:GetWidth() + 4
                calBtn:ClearAllPoints(); calBtn:SetPoint("BOTTOMRIGHT", 0, 0)
            else
                calBtn:Hide(); calBtn = nil
            end
        end
        for _, b in ipairs(tools) do
            if used + b:GetWidth() + 4 <= w then used = used + b:GetWidth() + 4; shownTools[#shownTools + 1] = b else b:Hide() end
        end
        local prev = calBtn
        for i = #shownTools, 1, -1 do
            local b = shownTools[i]
            b:ClearAllPoints()
            if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("BOTTOMRIGHT", 0, 0) end
            prev = b
        end
    end

    local function fillReady(card, myRow)
        local body, w = card.body, card.innerW
        clearBody(body)
        if not myRow then
            text(body, L["No readiness data yet — open the roster to sync."], 0, 0, w, C.textSoft, nil, true)
            return
        end
        local y = 0
        -- Attunements: a bar and its percentage, as in the sketch.
        if (myRow.attTotal or 0) > 0 then
            local frac = myRow.attDone / myRow.attTotal
            text(body, string.format(L["Attunements (%d/%d)"], myRow.attDone, myRow.attTotal), 0, 0, w - 44, C.text)
            local pct = text(body, string.format("%d%%", math.floor(frac * 100 + 0.5)), 0, 0, 40, C.label, "caption")
            pct:ClearAllPoints()
            pct:SetPoint("TOPRIGHT", 0, -2)
            pct:SetJustifyH("RIGHT")
            local bar = UI:CreateProgressBar(body, math.max(1, w), 8)
            bar:SetPoint("TOPLEFT", 0, -18)
            bar:SetProgress(frac)
            y = 18 + 8 + STACK
        end
        -- Each check a square: ok when it is done, warn (square and words) when it is not.
        local function tick(ok, okText, warnText)
            markLine(body, ok and C.ok or C.warn, ok and C.text or C.warn, ok and okText or warnText, y, w)
            y = y + 14 + STACK
        end
        if myRow.hasGear then
            tick((myRow.missEnch or 0) == 0, L["Enchants complete"], string.format(L["Enchants: %d missing"], myRow.missEnch or 0))
        end
        -- Consumables (nil = never checked this raid)
        if myRow.missCons ~= nil then
            tick(myRow.missCons == 0, L["Consumables stocked"], string.format(L["Consumables: %d missing"], myRow.missCons))
        end
        -- Overall verdict
        local verdict, vcol
        if myRow.status == "ready" then verdict, vcol = L["You're raid-ready!"], C.ok
        elseif myRow.status == "warn" or myRow.status == "notready" then verdict, vcol = L["Needs attention"], C.warn
        else verdict, vcol = L["Not enough data yet"], C.textSoft end
        text(body, verdict, 0, y, w, vcol, "memberName")
    end

    -- WoW: Forever, until a week after the raids open (issue #207): the countdown in the readiness
    -- card's place. Readiness:Countdown counts; this only draws.
    local function fillCountdown(card, cd, rows)
        local body = card.body
        clearBody(body)
        local title = cd.open and L["RAIDS ARE OPEN"]
            or cd.days == 0 and L["RAIDS OPEN IN UNDER A DAY"]
            or cd.days == 1 and L["RAIDS OPEN IN 1 DAY"]
            or string.format(L["RAIDS OPEN IN %d DAYS"], cd.days)
        card.hdr:SetText(title)
        local w = card.innerW
        local y = 0
        local artRows = GuildOS.Art and GuildOS.Art.Active()
        local rowStep = artRows and 20 or LINE_H
        if artRows then
            -- The next raid on the calendar, in the title: raid night should be impossible to miss.
            local nxt
            local Cal = GuildOS.Calendar
            if Cal and Cal.GetUpcoming then
                local okU, up = pcall(Cal.GetUpcoming, Cal, false)
                for _, e in ipairs(okU and up or {}) do if e.kind == "RAID" and (e.when or 0) > nowT() - 3600 then nxt = e break end end
            end
            if nxt then
                local d = math.floor((nxt.when - nowT()) / 86400)
                local when = (date("%Y%m%d", nxt.when) == date("%Y%m%d", nowT()) and "TONIGHT") or (d < 1 and "TOMORROW") or string.upper(date("%a", nxt.when))
                card.hdr:SetText("RAIDS OPEN  |cfffacc6b\194\183  " .. when .. " " .. (date("%I:%M %p", nxt.when):gsub("^0", "")) .. "|r")
            else
                card.hdr:SetText((cd.open or (tonumber(cd.days) or 0) < 1) and "RAIDS OPEN" or ("RAIDS OPEN  |cfffacc6b\194\183  in " .. cd.days .. "d|r"))
            end
        end
        if artRows then
            -- The canonical reference's rows: a bronze medallion with the raid's emblem, the name over its
            -- count, the percentage, a gold bar and what is ready at the cap. One row per core, then the
            -- guild, then what it can form. Same live numbers as the plain rows below (cd.cores, cd.guild).
            card.lastCountdown = { cd = cd, rows = rows }
            local cw = (card:GetWidth() and card:GetWidth() > 1) and card:GetWidth() or (card.innerW + 2 * PAD)
            local chh = (card:GetHeight() and card:GetHeight() > 1) and card:GetHeight() or 280
            local SIDE, TOP, BOT = PAD + 4, 50, 14
            body:ClearAllPoints()
            body:SetPoint("TOPLEFT", card, "TOPLEFT", SIDE, -TOP)
            body:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -SIDE, BOT)
            if not body.raidsSized then
                body.raidsSized = true
                local lastW, lastH = cw, chh
                card:HookScript("OnSizeChanged", function(_, nw, nh)
                    if nw and nh and (math.abs(nw - lastW) > 1 or math.abs(nh - lastH) > 1) and card.lastCountdown then
                        lastW, lastH = nw, nh
                        GuildOS:SafeCall(fillCountdown, card, card.lastCountdown.cd, card.lastCountdown.rows)
                    end
                end)
            end
            local gd, sl = cd.guild, cd.guild.slices
            local function glyphFor(name)
                local n = string.lower(tostring(name or ""))
                if n:find("sunset", 1, true) then return "raidglyph_sun" end
                if n:find("wind", 1, true) then return "raidglyph_wind" end
                if n:find("gilded", 1, true) or n:find("feather", 1, true) then return "raidglyph_feather" end
                return "raidglyph_swords"
            end
            local list = {}
            for _, c in ipairs(cd.cores) do
                list[#list + 1] = { name = c.name, sub = string.format("%d of %d signed", c.ready, c.size),
                    frac = c.size > 0 and c.ready / c.size or 0,
                    right = string.format("%d at Lv %d", c.ready, cd.cap), glyph = glyphFor(c.name) }
            end
            local gRight
            if sl.short then
                gRight = sl.shortSize == GuildOS.Readiness.DUNGEON_GROUP and string.format(L["%d at %d · %d more for a group"], gd.ready, cd.cap, sl.short)
                    or string.format(L["%d at %d · %d more for a %d"], gd.ready, cd.cap, sl.short, sl.shortSize)
            else
                gRight = string.format("%d at Lv %d", gd.ready, cd.cap)
            end
            list[#list + 1] = { name = L["Guild"], sub = string.format("%d/%d", gd.ready, cd.cap),
                frac = cd.cap > 0 and gd.ready / cd.cap or 0, right = gRight, glyph = "raidglyph_guild" }
            if sl.dungeons > 0 then
                local parts = { sl.dungeons == 1 and L["1 group"] or string.format(L["%d groups"], sl.dungeons) }
                for _, r in ipairs(sl.raids) do parts[#parts + 1] = r.count .. "×" .. r.size end
                list[#list + 1] = { name = L["Can form"], sub = table.concat(parts, " · "), glyph = "raidglyph_person" }
            end
            local gameFont = GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
            local function serif(fs, size, kind)
                if gameFont then return end
                GuildOS.Art.SetSerif(fs, size, "", kind)
            end
            local bw = math.max(1, cw - 2 * SIDE)
            local avail = math.max(1, chh - TOP - BOT)
            local P = math.max(30, math.min(46, math.floor(avail / math.max(1, #list))))
            local IVORY = { r = 0.906, g = 0.863, b = 0.773 }
            local SOFT = { r = 0.68, g = 0.66, b = 0.60 }
            local nameX, pctRight = math.floor(bw * 0.115), math.floor(bw * 0.468)
            local barX, barW = math.floor(bw * 0.49), math.floor(bw * 0.255)
            local rightX = math.floor(bw * 0.775)
            for i, r in ipairs(list) do
                local cy = (i - 1) * P + P / 2
                -- A thin gold divider under each raid row, as in the reference.
                if false then   -- the reference's raid rows have no dividers
                    local dv = body:CreateTexture(nil, "ARTWORK")
                    dv:SetTexture("Interface\\Buttons\\WHITE8X8")
                    dv:SetVertexColor(0.85, 0.66, 0.36, 0.35)
                    dv:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(i * P))
                    dv:SetSize(bw, 1)
                end
                local ms = math.min(44, P - 2)
                local medal = body:CreateTexture(nil, "ARTWORK")
                medal:SetTexture(GuildOS.Art.Tex("raid_medal"))
                medal:SetSize(ms, ms)
                medal:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -(cy - ms / 2))
                local glyph = body:CreateTexture(nil, "OVERLAY")
                glyph:SetTexture(GuildOS.Art.Tex(r.glyph))
                glyph:SetSize(math.floor(ms * 0.74), math.floor(ms * 0.74))
                glyph:SetPoint("CENTER", medal, "CENTER")
                local nameFs = text(body, r.name, nameX, cy - 16, math.floor(bw * 0.34), IVORY)
                GuildOS.Art.RefFont(nameFs, 15)
                local subFs = text(body, r.sub, nameX, cy + 2, math.floor(bw * 0.34), SOFT)
                GuildOS.Art.RefFont(subFs, 14)
                if r.frac then
                    -- One percentage per row (the Outlaw row repeated it on both sides of the bar).
                    if not outlawArt then
                        local pct = text(body, string.format("%d%%", math.floor(math.max(0, math.min(1, r.frac)) * 100 + 0.5)),
                            pctRight - 44, cy - 8, 44, IVORY)
                        GuildOS.Art.RefFont(pct, 14)
                        pct:SetJustifyH("RIGHT")
                    end
                    -- The reference's raid bars: a navy track and a gold fill, 9px.
                    local well = body:CreateTexture(nil, "ARTWORK")
                    well:SetTexture(WHITE); well:SetVertexColor(0.10, 0.14, 0.21, 1)
                    well:SetSize(barW, 9)
                    well:SetPoint("TOPLEFT", body, "TOPLEFT", barX, -(cy - 4))
                    if r.frac > 0 then
                        local fill = body:CreateTexture(nil, "ARTWORK", nil, 1)
                        fill:SetTexture(WHITE); fill:SetVertexColor(0.80, 0.65, 0.42, 1)
                        fill:SetSize(math.max(3, math.floor(barW * math.min(1, r.frac))), 9)
                        fill:SetPoint("TOPLEFT", well, "TOPLEFT", 0, 0)
                    end
                    -- The Outlaw row: bar, then the percentage again, then the figures (the reference's order).
                    local tx = rightX
                    if outlawArt then
                        local pct2 = text(body, string.format("%d%%", math.floor(math.max(0, math.min(1, r.frac)) * 100 + 0.5)),
                            barX + barW + 8, cy - 8, 44, IVORY)
                        GuildOS.Art.RefFont(pct2, 14)
                        pct2:SetJustifyH("LEFT")
                        tx = barX + barW + 56
                    end
                    if r.right then
                        local st = text(body, r.right, tx, cy - 7, bw - tx, SOFT, nil, true)
                        GuildOS.Art.RefFont(st, 13)
                        local sh = st:GetStringHeight() or 14
                        st:ClearAllPoints()
                        st:SetPoint("TOPLEFT", body, "TOPLEFT", tx, -(cy - sh / 2))
                    end
                end
                if i < #list and not outlawArt then
                    local rule = body:CreateTexture(nil, "BORDER")
                    rule:SetTexture(WHITE)
                    rule:SetVertexColor(0.45, 0.55, 0.75, 0.16)
                    rule:SetHeight(1)
                    rule:SetPoint("TOPLEFT", body, "TOPLEFT", nameX, -(i * P))
                    rule:SetPoint("TOPRIGHT", body, "TOPRIGHT", -math.floor(bw * 0.04), -(i * P))
                end
            end
            return
        end
        local function line(label, value, frac, icon, medalName)
            local useIcon = artRows and icon
            local labelX = useIcon and 34 or 0
            local valX = useIcon and math.floor(w * 0.34) or math.max(math.floor(w * 0.38), labelX + math.floor(w * 0.30))
            local barW = frac and math.max(24, math.floor(w * (artRows and 0.27 or 0.22))) or 0
            local pctW = (frac and artRows) and 34 or 0
            local valueW = frac and math.max(1, w - valX - barW - pctW - 14) or math.max(1, w - valX)
            if useIcon then
                local medal = body:CreateTexture(nil, "ARTWORK")
                medal:SetTexture(GuildOS.Art.Tex(medalName or "medal_raids"))
                medal:SetSize(26, 26)
                -- Each raid's circle keeps its own colour, as the reference's do.
                local RAID_TINT = {
                    ["Sunsets Raiders"] = { 0.90, 0.46, 0.36 }, ["Sunset Raiders"] = { 0.90, 0.46, 0.36 },
                    ["Wind & Blade"] = { 0.50, 0.82, 0.58 }, ["Gilded Feather"] = { 0.94, 0.78, 0.36 },
                    ["Guild"] = { 0.45, 0.66, 0.98 }, ["Can form"] = { 0.74, 0.56, 0.96 },
                }
                local tint = RAID_TINT[label]
                if tint then medal:SetVertexColor(tint[1], tint[2], tint[3], 1) end
                medal:SetPoint("TOPLEFT", body, "TOPLEFT", 1, -(y - 2))
                local emblem = body:CreateTexture(nil, "OVERLAY")
                emblem:SetTexture(GuildOS.Art.Tex(icon))
                emblem:SetSize(15, 15)
                emblem:SetPoint("CENTER", medal, "CENTER")
            end
            local nameFs = text(body, label, labelX, y + 1, math.max(1, valX - labelX - 8), C.text, artRows and "memberName" or nil)
            local val = text(body, value, valX, y + 2, valueW, C.textSoft, "caption")
            if artRows then GuildOS:ApplyFont(val, 12) else GuildOS:ApplyFont(val, 11) end
            if frac then
                if artRows then
                    -- The reference's raid bars: a dark, faintly edged track and a solid gold fill.
                    local edge = body:CreateTexture(nil, "ARTWORK", nil, 0)
                    edge:SetTexture(WHITE); edge:SetSize(barW + 2, 12)
                    edge:SetPoint("TOPRIGHT", body, "TOPRIGHT", -(pctW + 7), -(y + 4))
                    edge:SetVertexColor(0.30, 0.27, 0.22, 0.9)
                    local track = body:CreateTexture(nil, "ARTWORK", nil, 1)
                    track:SetTexture(WHITE); track:SetSize(barW, 10)
                    track:SetPoint("TOPRIGHT", edge, "TOPRIGHT", -1, -1)
                    track:SetVertexColor(0.03, 0.06, 0.10, 1)
                    local f = math.max(0, math.min(1, frac))
                    if f > 0 then
                        local fill = body:CreateTexture(nil, "ARTWORK", nil, 2)
                        fill:SetTexture(WHITE); fill:SetSize(math.max(2, math.floor(barW * f)), 10)
                        fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
                        fill:SetVertexColor(0.84, 0.68, 0.42, 1)
                    end
                else
                    local bar = UI:CreateProgressBar(body, barW, 8)
                    bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", -(pctW + (pctW > 0 and 8 or 0)), -(y + 5))
                    bar:SetProgress(frac)
                end
                if pctW > 0 then
                    local pct = math.floor(math.max(0, math.min(1, frac)) * 100 + 0.5)
                    text(body, tostring(pct) .. "%", w - pctW, y + 1, pctW, C.gold, "tableNum")
                end
            end
            y = y + rowStep + (useIcon and 1 or 0)
        end
        for _, c in ipairs(cd.cores) do
            line(c.name, string.format("%d/%d", c.ready, c.size), c.size > 0 and c.ready / c.size or 0, "icon_raid", "medal_raids")
        end
        -- The slices, as on guildos.me: on a line of their own, or a long guild would cut them.
        local g, s = cd.guild, cd.guild.slices
        if s.short then
            line(L["Guild"], s.shortSize == GuildOS.Readiness.DUNGEON_GROUP and string.format(L["%d at %d · %d more for a group"], g.ready, cd.cap, s.short)
                or string.format(L["%d at %d · %d more for a %d"], g.ready, cd.cap, s.short, s.shortSize), artRows and (cd.cap > 0 and g.ready / cd.cap or 0) or nil, "icon_home", "medal_guild")
        else
            line(L["Guild"], string.format("%d/%d", g.ready, cd.cap), artRows and (cd.cap > 0 and g.ready / cd.cap or 0) or nil, "icon_home", "medal_guild")
        end
        if s.dungeons > 0 then
            local parts = { s.dungeons == 1 and L["1 group"] or string.format(L["%d groups"], s.dungeons) }
            for _, r in ipairs(s.raids) do parts[#parts + 1] = r.count .. "×" .. r.size end
            line(L["Can form"], table.concat(parts, " · "))
        end
        local me = cd.me
        local SHOW_PERSONAL_CHECKLIST_IN_DASHBOARD = false
        if me and artRows and SHOW_PERSONAL_CHECKLIST_IN_DASHBOARD then
            -- The approved mockup keeps this preview focused on raid/group progress. The same
            -- personal checklist remains available on the full Raids screen; readiness data is
            -- still calculated by the existing source above.
            local R = GuildOS.Readiness
            local avail = card.innerH or 0
            local minIlvl = R and R.GetMinIlvl and R:GetMinIlvl() or nil
            local lv, ilvl, missEnch = me.level or 0, me.ilvl or 0, me.missEnch or 0
            local function compactRow(label, value, color)
                if y + 14 > avail then return false end
                text(body, label, 0, y, 92, C.textSoft, "caption")
                text(body, tostring(value), 96, y, math.max(1, w - 96), color or C.text, "caption")
                y = y + 14
                return true
            end
            if y + 57 <= avail then
                y = y + 2
                text(body, "YOUR CHECKLIST", 0, y, w, C.gold, "caption")
                y = y + 15
                compactRow("Level", lv >= cd.cap and L["Done"] or string.format("%d / %d", lv, cd.cap), lv >= cd.cap and C.ok or C.text)
                local enchVal = not me.hasGear and L["No gear scanned yet"] or missEnch == 0 and L["Done"] or string.format(L["%d missing"], missEnch)
                compactRow("Enchants", enchVal, me.hasGear and missEnch == 0 and C.ok or C.text)
                local ilvlVal = (minIlvl and ilvl < minIlvl) and string.format("%d / %d", ilvl, minIlvl) or (minIlvl and L["Done"]) or tostring(ilvl)
                compactRow("Item level", ilvlVal, (not minIlvl or ilvl >= minIlvl) and C.ok or C.text)
            end
            if R and R.ForeverStatus and rows and y + 27 <= avail then
                local near = {}
                for _, r in ipairs(rows) do
                    local st, why = R.ForeverStatus(r, minIlvl, cd.cap)
                    if st ~= "ready" and why then near[#near + 1] = { r = r, why = why } end
                end
                local rank = { level = 1, ilvl = 2, enchants = 3 }
                table.sort(near, function(a, b)
                    if rank[a.why] ~= rank[b.why] then return rank[a.why] < rank[b.why] end
                    return (a.r.level or 0) > (b.r.level or 0)
                end)
                if #near > 0 and y + 27 <= avail then
                    y = y + 2
                    text(body, "CLOSEST TO READY", 0, y, w, C.gold, "caption")
                    y = y + 15
                    for i = 1, math.min(2, #near) do
                        if y + 14 > avail then break end
                        local r = near[i].r
                        local detail = near[i].why == "level" and string.format("%d / %d", r.level or 0, cd.cap)
                            or near[i].why == "ilvl" and string.format("ilvl %d / %d", r.ilvl or 0, minIlvl or 0)
                            or string.format(L["%d enchants missing"], r.missEnch or 0)
                        local hex = GuildOS:GetClassColorHex(r.class or "")
                        text(body, "|cff" .. hex .. truncate(r.name or "?", 18) .. "|r", 0, y, math.floor(w * 0.55), C.text, "caption")
                        text(body, detail, math.floor(w * 0.57), y, math.max(1, math.floor(w * 0.43)), C.textSoft, "caption")
                        y = y + 14
                    end
                end
            end
        end
        if me and not artRows then
            local mine
            if (me.level or 0) < cd.cap then
                mine = string.format(L["Level %d · %d to go"], me.level or 0, cd.cap - (me.level or 0))
            elseif me.reason == "enchants" then
                mine = string.format(L["Ready · %d enchants missing"], me.missEnch or 0)
            elseif me.reason == "ilvl" then
                mine = L["Ready · under the guild's item level"]
            else
                mine = L["Ready"]
            end
            line(L["You"], mine)

            -- Your checklist: what is still missing for you, one line each.
            local R = GuildOS.Readiness
            local avail = card.innerH or 0
            local function fits() return y + LINE_H <= avail end
            local minIlvl = R and R.GetMinIlvl and R:GetMinIlvl() or nil
            local lv, ilvl, missEnch = me.level or 0, me.ilvl or 0, me.missEnch or 0
            if fits() then
                y = y + 6
                text(body, L["Your checklist"], 0, y, w, C.label, "caption")
                y = y + LINE_H
            end
            if fits() then
                line(L["Level"], lv >= cd.cap and L["Done"] or string.format("%d / %d", lv, cd.cap))
            end
            if fits() then
                local enchVal = not me.hasGear and L["No gear scanned yet"]
                    or missEnch == 0 and L["Done"]
                    or string.format(L["%d missing"], missEnch)
                line(L["Enchants"], enchVal)
            end
            if fits() then
                local ilvlVal = (minIlvl and ilvl < minIlvl) and string.format("%d / %d", ilvl, minIlvl)
                    or (minIlvl and L["Done"]) or tostring(ilvl)
                line(L["Item level"], ilvlVal)
            end

            -- Closest to ready: the members short of readiness, the nearest first, five at most.
            if R and R.ForeverStatus and rows then
                local near = {}
                for _, r in ipairs(rows) do
                    local st, why = R.ForeverStatus(r, minIlvl, cd.cap)
                    if st ~= "ready" and why then near[#near + 1] = { r = r, why = why } end
                end
                local rank = { level = 1, ilvl = 2, enchants = 3 }
                table.sort(near, function(a, b)
                    if rank[a.why] ~= rank[b.why] then return rank[a.why] < rank[b.why] end
                    return (a.r.level or 0) > (b.r.level or 0)
                end)
                if #near > 0 and fits() then
                    y = y + 6
                    text(body, L["Closest to ready"], 0, y, w, C.label, "caption")
                    y = y + LINE_H
                end
                for i, n in ipairs(near) do
                    if i > 5 or not fits() then break end
                    local r = n.r
                    local nm = truncate(r.name or "?", 16)
                    local hex = GuildOS:GetClassColorHex(r.class or "")
                    local detail
                    if n.why == "level" then
                        detail = string.format("%d / %d", r.level or 0, cd.cap)
                    elseif n.why == "ilvl" then
                        detail = string.format(L["ilvl %d / %d"], r.ilvl or 0, minIlvl or 0)
                    else
                        detail = string.format(L["%d enchants missing"], r.missEnch or 0)
                    end
                    line("|cff" .. hex .. nm .. "|r", detail)
                end
            end
        end
    end

    -- Three metric chips (members, online, average item level), and the raid-ready count under them.
    local function fillPulseLegacy(card, rows)
        local body, w = card.body, card.innerW
        clearBody(body)
        local total, online = 0, 0
        local classOnline = {}
        for _, r in ipairs(rows or {}) do
            total = total + 1
            if r.online then
                online = online + 1
                if r.class and r.class ~= "" then classOnline[r.class] = (classOnline[r.class] or 0) + 1 end
            end
        end
        -- EKO patch: a leveling guild's pulse. GuildOS users instead of item level, the level spread under it.
        local gosUsers, band = 0, { 0, 0, 0, 0 }
        local snap = GuildOS:RosterSnapshot()
        for i = 1, snap.n do
            local n, lv = snap.rows[i].name, snap.rows[i].level
            local s = n and (n:match("^([^-]+)") or n)
            local rec = s and GuildOS.EKO and GuildOS.EKO:MemberRecord(s, n)
            if rec and rec.addonVersion then gosUsers = gosUsers + 1 end
            lv = lv or 0
            local b = lv >= GuildOS.Client.maxLevel and 4 or lv >= 40 and 3 or lv >= 20 and 2 or 1
            band[b] = band[b] + 1
        end

        local stats = {
            { tostring(total), L["members"] },
            { tostring(online), L["online"] },
            { tostring(gosUsers), (GuildOS.Art and GuildOS.Art.Active()) and "Outlaws" or "OutlawOS" },   -- EKO patch (was avg iLvl)
        }
        local chipW = math.max(34, math.floor((w - 2 * PAD) / 3))
        card.chips = {}
        for i, s in ipairs(stats) do
            local chip = UI:CreateMetricChip(body, s[1], s[2])
            chip:SetPoint("TOPLEFT", (i - 1) * (chipW + PAD), -4)
            chip:SetWidth(chipW)
            -- Its own column and one line: "prêts pour le raid" ran out of the card (#148).
            chip.label:SetWidth(chipW)
            chip.label:SetWordWrap(false)
            chip.label:SetJustifyH("LEFT")
            card.chips[i] = chip
        end

        local avail = card.innerH or (CARD_H - BODY_TOP - PAD)
        local y = 56
        local ROW, LINE = 14, 6

        -- Level bands as bars: how many members sit in each band, against the whole guild.
        local bandLabels = { "Lv 1-19", "Lv 20-39", "Lv 40-59", "Lv " .. GuildOS.Client.maxLevel }
        local barX = 64
        local barW = math.max(40, math.floor(w * 0.42))
        for b = 1, 4 do
            if y + ROW > avail then break end
            text(body, bandLabels[b], 0, y, 60, C.label, "caption")
            local bar = UI:CreateProgressBar(body, barW, 8)
            bar:SetPoint("TOPLEFT", barX, -(y + 4))
            bar:SetProgress(total > 0 and band[b] / total or 0)
            text(body, tostring(band[b]), barX + barW + 8, y, 40, C.textSoft, "caption")
            y = y + ROW + LINE
        end

        -- Online by class: the biggest groups first, in their class colours.
        local list = {}
        for class, n in pairs(classOnline) do list[#list + 1] = { class = class, n = n } end
        table.sort(list, function(a, b)
            if a.n ~= b.n then return a.n > b.n end
            return a.class < b.class
        end)
        if #list > 0 and y + ROW <= avail then
            y = y + 4
            text(body, L["Online by class"], 0, y, w, C.label, "caption")
            y = y + ROW + 2
            local parts = {}
            for i, c in ipairs(list) do
                if i > 6 then break end
                local nm = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c.class]) or c.class
                parts[#parts + 1] = "|cff" .. GuildOS:GetClassColorHex(c.class) .. nm .. "|r " .. c.n
            end
            local fs = text(body, table.concat(parts, "  ·  "), 0, y, w, C.text, "caption", true)
            local h = fs:GetStringHeight() or 0
            if y + h <= avail then y = y + h + LINE else fs:Hide() end
        end

        -- Daily trend: one saved count a day, the last seven, so the bars build up as days pass.
        local db = GuildOS.db
        if db and total > 0 then
            db.pulseDays = db.pulseDays or {}
            db.pulseDays[date("%Y-%m-%d", nowT())] = { members = total, online = online }
            local keys = {}
            for k in pairs(db.pulseDays) do keys[#keys + 1] = k end
            table.sort(keys)
            while #keys > 14 do db.pulseDays[table.remove(keys, 1)] = nil end
        end
        if db and db.pulseDays and y + 40 <= avail then
            y = y + 4
            text(body, L["Online, last 7 days"], 0, y, w, C.label, "caption")
            y = y + ROW + 2
            local days, maxOn = {}, 1
            for i = 6, 0, -1 do
                local t = nowT() - i * 86400
                local rec = db.pulseDays[date("%Y-%m-%d", t)]
                days[#days + 1] = { t = t, on = rec and rec.online or 0 }
                if days[#days].on > maxOn then maxOn = days[#days].on end
            end
            local gap = 6
            local colW = math.max(4, math.floor((w - 6 * gap) / 7))
            local barArea = 24
            for i, d in ipairs(days) do
                local x = (i - 1) * (colW + gap)
                local bh = math.max(2, math.floor(barArea * d.on / maxOn))
                local bar = body:CreateTexture(nil, "ARTWORK")
                bar:SetTexture(WHITE)
                bar:SetSize(colW, bh)
                bar:SetPoint("TOPLEFT", x, -(y + barArea - bh))
                bar:SetVertexColor(C.label.r, C.label.g, C.label.b, 1)
                text(body, GuildOS:Utf8Head(GuildOS:LocalDate("%a", d.t), 2), x, y + barArea + 2, colW + gap, C.textSoft, "caption")
            end
        end
    end


    local function fillPulse(card, rows)
        if not outlawArt then
            fillPulseLegacy(card, rows)
            return
        end
        local body, w = card.body, card.innerW
        clearBody(body)
        local total, online = 0, 0
        local classOnline = {}
        for _, r in ipairs(rows or {}) do
            total = total + 1
            if r.online then
                online = online + 1
                if r.class and r.class ~= "" then classOnline[r.class] = (classOnline[r.class] or 0) + 1 end
            end
        end
        -- Keep the existing guild counts and level buckets; only their presentation changes.
        local gosUsers, band, mainsN = 0, { 0, 0, 0, 0 }, 0
        local snap = GuildOS:RosterSnapshot()
        local altLinks = (GuildOS.db and GuildOS.db.altLinks) or {}
        for i = 1, snap.n do
            local n, lv = snap.rows[i].name, snap.rows[i].level
            local short = n and (n:match("^([^-]+)") or n)
            local rec = short and GuildOS.EKO and GuildOS.EKO:MemberRecord(short, n)
            -- Only mains count toward the OutlawOS %: an Alter Ego (or a character linked as an alt) is left out.
            local key = (GuildOS.KeyOfRosterName and GuildOS:KeyOfRosterName(n)) or n
            local isAlt = tostring(snap.rows[i].rank or ""):lower() == "alter ego" or altLinks[key] ~= nil or altLinks[n] ~= nil
            if not isAlt then
                mainsN = mainsN + 1
                if rec and rec.addonVersion then gosUsers = gosUsers + 1 end
            end
            lv = lv or 0
            local b = lv >= GuildOS.Client.maxLevel and 4 or lv >= 40 and 3 or lv >= 20 and 2 or 1
            band[b] = band[b] + 1
        end
        -- New members this week (the roster log's joins), and the share running OutlawOS.
        -- Each name once (two officers' merged logs can hold the same join twice).
        local joinedWk, seenJ = 0, {}
        for _, e in ipairs((GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events) or {}) do
            local k = tostring(e.target or ""):lower()
            if e.action == "join" and not seenJ[k] and (tonumber(e.timestamp) or 0) >= nowT() - 7 * 86400 then seenJ[k] = true; joinedWk = joinedWk + 1 end
        end
        local share = mainsN > 0 and math.floor(100 * gosUsers / mainsN + 0.5) or 0
        local stats = {
            { tostring(total), joinedWk > 0 and ("Members (+" .. joinedWk .. " wk)") or "Members" },
            { tostring(online), "Online" },
            { tostring(gosUsers), "OutlawOS " .. share .. "%" },
        }
        -- The reference parts the card into gold-edged navy boxes: the stats, the two lists, the chart.
        card.pulseBoxes = card.pulseBoxes or {}
        local function pbox(i, x1, y1, x2, y2)
            local f = card.pulseBoxes[i]
            if not f then
                f = CreateFrame("Frame", nil, body)
                local fill = f:CreateTexture(nil, "BACKGROUND")
                fill:SetTexture(WHITE); fill:SetAllPoints(); fill:SetVertexColor(0.03, 0.07, 0.12, 0.85)
                -- The reference's boxes: one thin, muted bronze line.
                for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                                     { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
                    local ln = f:CreateTexture(nil, "BORDER")
                    ln:SetTexture(WHITE); ln:SetVertexColor(0.42, 0.36, 0.26, 0.75)
                    ln:SetPoint(e[1]); ln:SetPoint(e[2])
                    if e[3] then ln:SetHeight(1) else ln:SetWidth(1) end
                end
                f:SetFrameLevel(math.max(0, (body:GetFrameLevel() or 1) - 0))
                card.pulseBoxes[i] = f
            end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", body, "TOPLEFT", x1, -y1)
            f:SetPoint("BOTTOMRIGHT", body, "TOPLEFT", x2, -y2)
            f:Show()
            return f
        end
        local IVORY = { r = 0.93, g = 0.89, b = 0.80 }
        pbox(1, -6, -2, w + 6, 64)
        local chipW = math.max(34, math.floor((w - 2 * PAD) / 3))
        card.chips = {}
        for i, stat in ipairs(stats) do
            local chip = UI:CreateMetricChip(body, stat[1], stat[2])
            chip:SetFrameLevel((body:GetFrameLevel() or 1) + 3)
            chip:SetPoint("TOPLEFT", (i - 1) * (chipW + PAD) + 8, -4)
            chip:SetWidth(chipW)
            chip.label:SetWidth(chipW - 56)
            chip.label:SetWordWrap(false)
            chip.label:SetJustifyH("LEFT")
            if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.MetricChip then
                local medals = { "medal_guild", "medal_activity", "header_crest" }
                local icons = { "icon_members", "icon_online", nil }
                GuildOS.Art.MetricChip(chip, medals[i], icons[i])
            end
            card.chips[i] = chip
            if i < 3 then
                local divider = body:CreateTexture(nil, "ARTWORK")
                divider:SetTexture(WHITE)
                divider:SetSize(1, 52)
                divider:SetPoint("TOPLEFT", chip, "TOPRIGHT", PAD / 2, -2)
                divider:SetVertexColor(0.72, 0.56, 0.34, 0.38)
            end
        end

        local avail = card.innerH or (CARD_H - BODY_TOP - PAD)
        local leftW = math.floor(w * 0.55)
        local rightX = leftW + 16
        local rightW = math.max(1, w - rightX)
        local top = 80
        text(body, "MEMBER LEVELS", 8, top, leftW, IVORY, "sectionTitle")
        text(body, "ONLINE BY CLASS", rightX + 6, top, rightW, IVORY, "sectionTitle")
        -- A taller card (a 1080p window) spreads the rows instead of leaving a blank band under the chart:
        -- 19px at the base height, up to 26px, using what is left after the headings and the bar chart.
        local pitch = math.max(19, math.min(29, math.floor((avail - (top + 20) - 90) / 5)))
        local bands = { "Lv 1–19", "Lv 20–39", "Lv 40–59", "Lv " .. GuildOS.Client.maxLevel }
        local barX = 78
        local barW = math.max(36, leftW - barX - 44)
        local y = top + 22
        for i = 1, 4 do
            text(body, bands[i], 8, y, 70, IVORY, "caption")
            -- The reference's level bars: a dark track and a solid gold fill, 10px.
            local track = body:CreateTexture(nil, "ARTWORK", nil, 1)
            track:SetTexture(WHITE); track:SetSize(barW, 10)
            track:SetPoint("TOPLEFT", barX, -(y + 2))
            track:SetVertexColor(0.10, 0.14, 0.21, 1)
            local pct = total > 0 and band[i] / total or 0
            if pct > 0 then
                local fill = body:CreateTexture(nil, "ARTWORK", nil, 2)
                fill:SetTexture(WHITE); fill:SetSize(math.max(2, math.floor(barW * pct)), 10)
                fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
                fill:SetVertexColor(0.78, 0.63, 0.42, 1)
            end
            text(body, tostring(band[i]), barX + barW + 8, y, 34, IVORY, "tableNum")
            y = y + pitch
        end
        local listBottom = top + 22 + 4 * pitch + 2

        local classes = {}
        for class, count in pairs(classOnline) do classes[#classes + 1] = { class = class, n = count } end
        table.sort(classes, function(a, b)
            if a.n ~= b.n then return a.n > b.n end
            return a.class < b.class
        end)
        local cy = top + 22
        -- Every class online: two columns when there are more than five (the five-row list hid the rest).
        local twoCols = #classes > 5
        local colW2 = twoCols and math.floor(rightW / 2) or rightW
        local cy0 = cy
        for i, entry in ipairs(classes) do
            if i > 10 then break end
            local inSecond = twoCols and i > math.ceil(math.min(10, #classes) / 2)
            if inSecond and not card._col2 then card._col2 = true; cy = cy0 end
            local cxBase = rightX + (inSecond and colW2 or 0)
            local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[entry.class]
            local classIcon = body:CreateTexture(nil, "ARTWORK")
            if coords then
                classIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                classIcon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
                local ico = (GuildOS.Art and GuildOS.Art.Active()) and 20 or 16
                classIcon:SetSize(ico, ico)
            else
                local cc = GuildOS.ClassColors and GuildOS.ClassColors[entry.class] or C.label
                classIcon:SetTexture(WHITE)
                classIcon:SetSize(9, 9)
                classIcon:SetVertexColor(cc.r, cc.g, cc.b, 1)
            end
            classIcon:SetPoint("TOPLEFT", cxBase + 6, -(cy + 1))
            local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[entry.class]) or entry.class
            text(body, name, cxBase + 30, cy, math.max(1, colW2 - 64), IVORY, "caption")
            text(body, tostring(entry.n), cxBase + colW2 - 36, cy, 28, IVORY, "tableNum")
            cy = cy + pitch - 1
        end
        card._col2 = nil
        if twoCols then cy = cy0 + math.ceil(math.min(10, #classes) / 2) * (pitch - 1) end
        if #classes > 10 then
            local rest = 0
            for i = 11, #classes do rest = rest + classes[i].n end
            text(body, string.format("+%d more online", rest), rightX + 6, cy, rightW, C.textSoft, "caption")
            cy = cy + pitch - 1
        end
        if #classes == 0 then text(body, "No members online", rightX, cy, rightW, C.textSoft, "caption") end

        -- Keep the existing seven-day saved trend, now presented as the card's bottom chart.
        local db = GuildOS.db
        if db and total > 0 then
            db.pulseDays = db.pulseDays or {}
            db.pulseDays[date("%Y-%m-%d", nowT())] = { members = total, online = online }
            local keys = {}
            for k in pairs(db.pulseDays) do keys[#keys + 1] = k end
            table.sort(keys)
            while #keys > 14 do db.pulseDays[table.remove(keys, 1)] = nil end
        end
        listBottom = math.max(listBottom, cy)
        pbox(2, -6, top - 8, leftW + 4, listBottom + 4)
        pbox(3, rightX - 4, top - 8, w + 6, listBottom + 4)
        local chartY = listBottom + 14
        -- The Outlaw card is deliberately taller than the original flat card. Scale the
        -- existing seven-day bars into that available space instead of leaving a large
        -- unused navy area below a short 22px chart.
        local chartHead = 20
        local dayLabels = 16
        -- Keep the seven-day bars compact, as in the approved dashboard mockup;
        -- the available card height is not a reason to stretch the chart vertically.
        local barArea = math.min(outlawArt and 26 or 40, math.max(18, avail - chartY - chartHead - dayLabels - 6))
        if chartY + chartHead + barArea + dayLabels <= avail then
            pbox(4, -6, chartY - 8, w + 6, chartY + chartHead + barArea + dayLabels + 6)
            text(body, "RECENT ACTIVITY", 8, chartY, w, IVORY, "sectionTitle")
            -- The guild's Activity %: the share that logged in on each of the last 7 days, against the 7 before.
            if GuildOS.EKOActivityAverage then
                local a7, n7 = GuildOS:EKOActivityAverage(7)
                local a14, n14 = GuildOS:EKOActivityAverage(14)
                -- The Activity % is shown only when the guild is busy: 70% or more.
                if a7 and a7 >= 70 then
                    local prev = (a14 and n14 > n7) and ((a14 * n14 - a7 * n7) / (n14 - n7)) or nil
                    local d = prev and math.floor(a7 - prev + 0.5) or nil
                    local arrow = d and (d > 0 and ("|cff5fd35f\226\150\178 " .. d .. "|r") or (d < 0 and ("|cffff6a4a\226\150\188 " .. (-d) .. "|r") or "|cffb9ab8e=|r")) or ""
                    local act = text(body, string.format("Activity %d%%  %s", math.floor(a7 + 0.5), arrow), 8, chartY, w - 16, IVORY, "caption")
                    act:SetJustifyH("RIGHT")
                    if card.actHit == nil then card.actHit = CreateFrame("Frame", nil, card) end
                    card.actHit:ClearAllPoints(); card.actHit:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -chartY + 2); card.actHit:SetSize(170, 16); card.actHit:EnableMouse(true)
                    card.actHit:SetScript("OnEnter", function(self)
                        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Activity", 1, 0.82, 0.2)
                        GameTooltip:AddLine(string.format("On average %d%% of the guild logged in each day over the last 7 days%s.", math.floor(a7 + 0.5),
                            prev and string.format(" (%d%% the 7 days before)", math.floor(prev + 0.5)) or ""), 1, 1, 1, true)
                        GameTooltip:Show()
                    end)
                    card.actHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    card.actHit:Show()
                elseif card.actHit then
                    card.actHit:Hide()
                end
            end
            local days, maxOn = {}, 1
            for i = 6, 0, -1 do
                local stamp = nowT() - i * 86400
                local rec = db and db.pulseDays and db.pulseDays[date("%Y-%m-%d", stamp)]
                days[#days + 1] = { t = stamp, on = rec and rec.online or 0 }
                if days[#days].on > maxOn then maxOn = days[#days].on end
            end
            -- The Outlaw chart: narrower bars with wide gaps and no dark track, as the reference's.
            local gap = outlawArt and 14 or 7
            local colW = math.max(4, math.floor((w - 6 * gap) / 7))
            local ox = 0
            local barTop = chartY + chartHead
            if outlawArt then
                -- A small axis at left (0, half, the peak), then the bars centered in what is left.
                local axisW = 0
                local inner = w - axisW
                colW = math.floor((inner - 6 * gap) / 7)
                ox = axisW + math.max(0, math.floor((inner - (7 * colW + 6 * gap)) / 2))
                -- The peak online count, once; each bar says its own number when hovered (no crowded axis).
            end
            for i, day in ipairs(days) do
                local x = ox + (i - 1) * (colW + gap)
                local track = body:CreateTexture(nil, "BACKGROUND")
                track:SetTexture(WHITE)
                track:SetSize(colW, barArea)
                track:SetPoint("TOPLEFT", x, -barTop)
                track:SetVertexColor(0.018, 0.035, 0.055, 0.92)
                track:SetShown(not outlawArt)
                local bh = math.max(2, math.floor(barArea * day.on / maxOn))
                local bar = body:CreateTexture(nil, "ARTWORK")
                bar:SetTexture(WHITE)
                bar:SetSize(colW, bh)
                bar:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, 0)
                if outlawArt then bar:SetVertexColor(0.76, 0.62, 0.42, 1) else bar:SetVertexColor(0.78, 0.60, 0.34, 1) end
                local dayFs = text(body, GuildOS:LocalDate("%a", day.t) .. (outlawArt and ("  " .. day.on) or ""), x, barTop + barArea + 3, outlawArt and colW or (colW + gap), outlawArt and { r = 0.85, g = 0.84, b = 0.80 } or C.textSoft, "caption")
                if outlawArt then dayFs:SetJustifyH("CENTER") end
            end
        end
    end

    local function fillRecruit(card)
        local body, w = card.body, card.innerW
        clearBody(body)
        -- Switched off in Settings, no popup will come: say so instead of offering one (issue #84).
        if not GuildOS:IsFeatureEnabled("recruitment") then
            text(body, L["The Recruitment module is off. Turn it on in Settings > Modules."], 0, 0, w, C.textSoft, nil, true)
            return
        end
        local info = GuildOS.db and GuildOS.db.guildRecruitment
        local isOfficer = GuildOS:IsOfficer()
        -- EKO patch: officers see the guild's recruiting at a glance (UI/EKO.lua); the card still opens Recruitment.
        local EKO = GuildOS.EKO
        if isOfficer and EKO and EKO.SuggestCached then
            local d = EKO:SuggestCached()
            local today, week = EKO:JoinCounts()
            local y = 0
            local function stat(col, s) markLine(body, col, C.text, s, y, w); y = y + 20 end
            stat(C.ok or C.green, string.format("%d joined today  ·  %d this week", today, week))
            stat((d.joinOpen or 0) > 0 and (C.danger or C.red) or C.label, string.format("%d open join request(s)", d.joinOpen or 0))
            stat((d.ready or 0) > 0 and (C.warn or C.gold) or C.label, string.format("%d trial(s) ending in %d days  ·  %d ready to review", #(d.soon or {}), EKO.SOON_DAYS, d.ready or 0))
            stat(#(d.candidates or {}) > 0 and (C.ok or C.green) or C.label, string.format("%d Recruit(s) ready for Outlaw", #(d.candidates or {})))
            local b = ghost(body, "Open Suggestions")
            b:SetScript("OnClick", function() UI:OpenWindow("management", "suggest") end)
            b:SetPoint("BOTTOMLEFT", 0, 0)
            card.action = b
            return
        end
        if not info or not info.enabled or not info.message or info.message == "" then
            local txt = isOfficer and L["Recruitment is off. Set it up in the Recruitment tab."]
                                   or L["Your guild isn't recruiting right now."]
            text(body, txt, 0, 0, w, C.textSoft, nil, true)
            return
        end
        text(body, L["Guild is recruiting"], 0, 0, w, C.text, "memberName")
        -- An officer's text, relayed member to member (#377).
        text(body, "\"" .. truncate(GuildOS:SanitizeUserText(info.message), 90) .. "\"", 0, 22, w, C.textSoft, nil, true)

        local b
        if isOfficer then
            b = ghost(body, L["Broadcast now"])
            b:SetScript("OnClick", function() if GuildOS.Recruitment then GuildOS.Recruitment:BroadcastStatus() end end)
        elseif GuildOS.Recruitment and GuildOS.Recruitment:MemberMayPost() then
            -- Opt-in (#150): only an explicit choice helps; a member past the officers' rank is not offered it.
            local participating = GuildOS.db.recruitParticipate == true
            b = ghost(body, participating and L["Helping"] or L["Help spread it"])
            UI:SetSelected(b, participating)
            b:SetScript("OnClick", function()
                if GuildOS.Recruitment then GuildOS.Recruitment:SetParticipation(not participating) end
                f.Refresh()
            end)
        end
        if b then b:SetPoint("BOTTOMLEFT", 0, 0) end
        card.action = b
    end

    -- EKO patch: the Events card. This week's Location of the Week theme, your bounty points and raffle
    -- tickets, the clears you are in this week, and the next Sunday raffle draw.
    local function fillEventsLegacy(card)
        local body, w = card.body, card.innerW
        clearBody(body)
        local EKO = GuildOS.EKO
        if not EKO then return end
        local me = GuildOS.Compat.PlayerName()
        local avail = card.innerH or (CARD_H - BODY_TOP - PAD)
        local LINE = 4
        local y = 0

        -- Each block is placed top to bottom while it fits the card; what doesn't fit is hidden.
        local function line(str, x, col, role, width, wrap)
            local fs = text(body, str, x, y, width or w, col, role, wrap == true)
            local h = fs:GetStringHeight() or 0
            if y + h > avail then fs:Hide() return false end
            y = y + h + LINE
            return true
        end

        -- Location of the Week: the theme, then each riddle with who solved it or that it is open.
        local lotw = EKO:Lotw()
        local theme = lotw and type(lotw.text) == "string" and lotw.text:match("Theme:%s*([^|\n]+)")
        local themeTxt = theme and theme:match("^%s*(.-)%s*$") or ""
        line(L["Location of the Week"], 0, C.label, "caption")
        line(themeTxt ~= "" and truncate(GuildOS:SanitizeUserText(themeTxt), 30) or L["No location posted yet"], 0, C.text, "memberName")
        local spots = EKO:ParseLotw(lotw and lotw.text or "")
        for _, t in ipairs({ "easy", "medium", "hard" }) do
            local spot = spots[t] or {}
            local finders = spot.finders or {}
            local tierName = L[t:sub(1, 1):upper() .. t:sub(2)]
            -- Three prize places (1st, 2nd, 3rd), in the order of the finders: solved only once all three are taken.
            local found = #finders
            local names = truncate(table.concat(finders, ", "), 30)
            local status
            if found >= 3 then
                status = "|cff66dd66" .. L["Solved"] .. "|r  " .. names
            elseif found > 0 then
                status = GuildOS.GoldEsc() .. string.format(L["%d of 3 found"], found) .. "|r  " .. names
            else
                status = GuildOS.GoldEsc() .. L["Available"] .. "|r"
            end
            line(tierName .. "  " .. status, 0, C.text, "caption")
            local hint = truncate(GuildOS:SanitizeUserText(spot.hint or ""), 52)
            if hint ~= "" then line(hint, 0, C.textSoft, "caption") end
            y = y + 6   -- room between the riddles
        end

        -- Bounty Board: the six dungeons, two to a row, with how many verified clears each has.
        local bt = EKO:Bounties()
        local list = bt and EKO:ParseBounties(bt.text) or {}
        y = y + 6
        line(L["Bounty Board"], 0, C.label, "caption")
        if #list == 0 then
            line(L["No bounties set yet"], 0, C.textSoft, "caption")
        else
            local colW = math.max(1, math.floor((w - 12) / 2))
            for i = 1, #list, 2 do
                local rowH, cells = 0, {}
                for k = 0, 1 do
                    local b = list[i + k]
                    if b then
                        local done = EKO:BountyClaims(b.name)
                        local st = #done > 0 and (GuildOS.Esc("66dd66") .. #done .. "x|r") or GuildOS.Esc("888888") .. "-|r"
                        local str = (b.tier and (GuildOS.GoldEsc() .. b.tier .. "|r  ") or "") .. truncate(b.name, 20) .. "  " .. st
                        local fs = text(body, str, k * (colW + 12), y, colW, C.text, "caption")
                        cells[#cells + 1] = fs
                        rowH = math.max(rowH, fs:GetStringHeight() or 0)
                    end
                end
                if y + rowH > avail then
                    for _, fs in ipairs(cells) do fs:Hide() end
                    break
                end
                y = y + rowH + LINE
            end
        end

        -- Your points: this week's clears of Bounty Board dungeons (see EKO:WeekTickets). Tickets: the raffle list.
        local mine = EKO:WeekTickets()[me] or { n = 0, pts = 0 }
        local pts, clears = mine.pts, mine.n
        local tickets = 0
        for _, e in ipairs((EKO:ParseRaffle(EKO:Raffle().text))) do
            if e.name == me then tickets = e.n end
        end
        y = y + 10
        line(string.format(L["Bounty points %d  ·  Raffle tickets %d"], pts, tickets), 0, C.text, "tableNum")
        line(string.format(L["%d clear(s) this week"], clears), 0, C.textSoft, "caption")

        -- Raffle draws run on Sundays: the next one, today included.
        local t = nowT()
        local daysToSun = (7 - tonumber(date("%w", t))) % 7
        local drawTxt = daysToSun == 0 and L["Raffle draw: today"]
            or string.format(L["Next raffle draw: %s"], GuildOS:LocalDate("%a %d %b", t + daysToSun * 86400))
        y = y + 6
        line(drawTxt, 0, C.label, "caption")

        -- Movie Night: this week's genre and movie, when it starts (UI/MovieNight.lua).
        local MN = EKO.Movie
        local head = MN and MN.Headline()
        if head then
            y = y + 6
            line(L["Movie Night"], 0, C.label, "caption")
            line(truncate(head, 34), 0, C.text, "memberName")
            local when = MN.WhenText()
            if when then line(when, 0, C.textSoft, "caption") end
        end
    end


    local function fillEvents(card)
        if not (GuildOS.Art and GuildOS.Art.Active()) then
            fillEventsLegacy(card)
            return
        end
        local body = card.body
        local EKO = GuildOS.EKO
        if not EKO then return end
        local Art = GuildOS.Art

        ----------------------------------------------------------------------------------------------
        -- Canonical reference: two rounded panels side by side, two rows each. A row is a round
        -- medallion, a title in ivory and the day and time in grey underneath. The frames are built once
        -- and only their text is set on each refresh (they are placed by anchors, so a resize follows).
        -- The values still come from the same EKO and Calendar sources as before.
        ----------------------------------------------------------------------------------------------
        local ui = card.evUI
        if not ui then
            ui = { rows = {} }
            card.evUI = ui
            clearBody(body)   -- the first fill only: whatever an older build left in the body
            local function panel(which)
                local f = Art.Slice9(body, "ev_tile", 8, "BACKGROUND", 1)
                if which == 1 then
                    f:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
                    f:SetPoint("BOTTOMRIGHT", body, "BOTTOM", -3, 0)
                else
                    f:SetPoint("TOPLEFT", body, "TOP", 3, 0)
                    f:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
                end
                return f
            end
            local panels = { panel(1), panel(2) }
            local specs = {
                { p = 1, top = true,  medal = "ev_medal_pin" },
                { p = 1, top = false, medal = "ev_medal_bounty" },
                { p = 2, top = true,  medal = "ev_medal_reel" },
                { p = 2, top = false, medal = "ev_medal_group" },
            }
            for i, sp in ipairs(specs) do
                local pf = panels[sp.p]
                local row = CreateFrame("Button", nil, pf)
                if sp.top then
                    row:SetPoint("TOPLEFT", pf, "TOPLEFT", 0, -1)
                    row:SetPoint("BOTTOMRIGHT", pf, "RIGHT", 0, 0)
                else
                    row:SetPoint("TOPLEFT", pf, "LEFT", 0, 0)
                    row:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", 0, 1)
                end
                row:SetScript("OnClick", function(self)
                    local go = self.go or { "guild", "raffle" }
                    goTab(go[1], go[2])
                end)
                -- The icon sits on a gold-rimmed rounded plate, as in the reference.
                local plate = row:CreateTexture(nil, "ARTWORK", nil, -1)
                plate:SetTexture(Art.Tex("ev_plate"))
                plate:SetSize(44, 44)
                plate:Hide()   -- the reference's medallions stand on the tile itself
                plate:SetPoint("LEFT", row, "LEFT", 10, 0)
                local medal = row:CreateTexture(nil, "ARTWORK")
                medal:SetTexture(Art.Tex(sp.medal))
                medal:SetSize(36, 36)
                medal:SetPoint("LEFT", row, "LEFT", 14, 0)
                local title = row:CreateFontString(nil, "OVERLAY")
                title:SetPoint("BOTTOMLEFT", row, "LEFT", 62, 0)
                title:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                title:SetJustifyH("LEFT"); title:SetWordWrap(false)
                title:SetTextColor(0.93, 0.91, 0.86)
                Art.RefFont(title, 13)
                local sub = row:CreateFontString(nil, "OVERLAY")
                sub:SetPoint("TOPLEFT", row, "LEFT", 62, -3)
                sub:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                sub:SetJustifyH("LEFT"); sub:SetWordWrap(false)
                sub:SetTextColor(0.66, 0.69, 0.74)
                Art.RefFont(sub, 13)
                -- Event titles: the reference's sans.
                Art.RefFont(title, 15)
                row:SetScript("OnEnter", function(self)
                    title:SetTextColor(1, 0.95, 0.80)
                    if self.tip and GameTooltip then
                        GameTooltip:SetOwner(self, "ANCHOR_TOP")
                        GameTooltip:ClearLines(); GameTooltip:AddLine(self.tip, 1, 1, 1, true)
                        GameTooltip:Show()
                    end
                end)
                row:SetScript("OnLeave", function()
                    title:SetTextColor(0.93, 0.91, 0.86)
                    if GameTooltip then GameTooltip:Hide() end
                end)
                ui.rows[i] = { frame = row, medal = medal, title = title, sub = sub }
            end
        end

        -- "Fri 04   8:00 PM": the day, then the time on a 12-hour clock.
        local function whenText(t)
            if not t then return nil end
            local day = GuildOS:LocalDate("%a %d", t)
            local clock = GuildOS:LocalDate("%I:%M %p", t):gsub("^0", "")
            return day .. "   " .. clock
        end
        -- The next calendar entry whose title holds `needle`.
        local function calWhen(needle)
            local cal = CAL()
            if not (cal and cal.GetUpcoming) then return nil end
            local ok, list = pcall(cal.GetUpcoming, cal, false)
            if not ok or type(list) ~= "table" then return nil end
            for _, e in ipairs(list) do
                if type(e) == "table" and not e.canceled and e.when and type(e.title) == "string"
                    and e.title:lower():find(needle, 1, true) then
                    return e.when
                end
            end
        end
        local function setRow(i, title, sub, tip, go)
            local r = ui.rows[i]
            r.frame.go = go   -- where a click opens: { tab, sub-tab }
            r.title:SetText(title)
            r.sub:SetText(sub or "")
            r.frame.tip = tip
        end

        -- Location of the Week: its calendar time, else this week's theme from the EKO source.
        local lotw = EKO:Lotw()
        local theme = lotw and type(lotw.text) == "string" and lotw.text:match("Theme:%s*([^|\n]+)")
        local themeTxt = theme and theme:match("^%s*(.-)%s*$") or ""
        local locTheme = themeTxt ~= "" and truncate(GuildOS:SanitizeUserText(themeTxt), 30) or L["No location posted yet"]
        -- How each spot stands, as the week's strip: Easy found, Medium 2/3, Hard open.
        local spotTxt
        if lotw and EKO.ParseLotw then
            local sp = EKO:ParseLotw(lotw.text)
            local parts = {}
            for _, t in ipairs({ "easy", "medium", "hard" }) do
                local x = sp[t]
                local n = x and #(x.finders or {}) or 0
                parts[#parts + 1] = t:sub(1, 1):upper() .. t:sub(2) .. " " .. (not x and "-" or (n >= 3 and "|cff66dd66done|r" or (n > 0 and (n .. "/3") or "open")))
            end
            spotTxt = table.concat(parts, "  \194\183  ")
        end
        setRow(1, L["Location of the Week"] .. (themeTxt ~= "" and ("  |cff8f8a80" .. truncate(GuildOS:SanitizeUserText(themeTxt), 18) .. "|r") or ""),
            spotTxt or whenText(calWhen("location of the week")) or locTheme,
            themeTxt ~= "" and (L["Location of the Week"] .. ": " .. GuildOS:SanitizeUserText(themeTxt) .. (whenText(calWhen("location of the week")) and ("\nNext spots: " .. whenText(calWhen("location of the week"))) or "")) or nil,
            { "guild", "wanted" })

        -- Bounty Board: its calendar time, else the targets and verified clears.
        local bt = EKO:Bounties()
        local list = bt and EKO:ParseBounties(bt.text) or {}
        local clears = 0
        for _, b in ipairs(list) do clears = clears + #(EKO:BountyClaims(b.name) or {}) end
        local claimed = 0
        for _, b in ipairs(list) do if #(EKO:BountyClaims(b.name) or {}) > 0 then claimed = claimed + 1 end end
        local bountyTxt = #list > 0 and string.format("%d/%d claimed  \194\183  %d clears", claimed, #list, clears) or "Not posted yet"
        setRow(2, L["Bounty Board"] .. (EKO.BoardWeekNumber and ("  |cff8f8a80Week " .. EKO:BoardWeekNumber() .. "|r") or ""), bountyTxt,
            "This week's board: " .. bountyTxt .. (whenText(calWhen("bounty board")) and ("\nNext board: " .. whenText(calWhen("bounty board"))) or ""), { "guild", "wanted" })

        -- Movie Night: the planned time, else its calendar time, else the headline.
        local MN = EKO.Movie
        local okMovie, md = pcall(function() return MN and MN.Get and (MN.View and MN.View(MN.Get()) or MN.Get()) end)
        local movieHead = MN and MN.Headline and MN.Headline()
        local movieAt = okMovie and type(md) == "table" and tonumber(md.at) or nil
        setRow(3, L["Movie Night"], whenText(movieAt or calWhen("movie night")) or movieHead or "No movie announced yet", movieHead, { "guild", "movies" })

        -- Guild Meeting: its calendar time. With none planned the tile keeps the EKO weekly summary
        -- it carried before (your points and raffle tickets).
        local meet = calWhen("guild meeting")
        local me = GuildOS.Compat.PlayerName()
        local mine = EKO:WeekTickets()[me] or { n = 0, pts = 0 }
        local tickets = 0
        for _, entry in ipairs(EKO:ParseRaffle(EKO:Raffle().text)) do
            if entry.name == me then tickets = entry.n end
        end
        local weekTxt = string.format("%d points  \194\183  %d entr%s", mine.pts or 0, tickets, tickets == 1 and "y" or "ies")
        if EKO.NextDrawAt and EKO.Until then weekTxt = weekTxt .. "  \194\183  draw " .. (EKO.Until(EKO:NextDrawAt()):gsub(" %d+h$", "")) end
        if meet then
            setRow(4, "Guild Meeting", whenText(meet), weekTxt, { "guild", "calendar" })
        else
            setRow(4, "Your Week", weekTxt, nil, { "mychar" })
        end
    end

    -- The update card keeps this height; the cards beside it share the rest of their column. The reference
    -- gives it about 2.8 : 1, a little taller than before, so the headline, copy and button have room.
    local UPDATE_H = 240
    -- The OutlawOS update card: the new release and its changelog, on the parchment. On the Outlaw art it
    -- follows the canonical reference: a serif headline, two lines of copy, a dark View Details button,
    -- the version tag at the top right, with the shield, seal and page dots painted by Art.UpdateCard.
    -- Which release is out, the changelog popup and its action are the same as before.
    local function fillUpdate(card)
        local body = card.body
        clearBody(body)
        local nv, nn = GuildOS.EKO:NewerRelease()
        if GuildOS.EKO.IsGMAccount and GuildOS.EKO.IsGMAccount() then nv, nn = nil, nil end   -- the Guild Master hands out updates
        local mine = GuildOS.EKO.PATCH_VERSION or "?"
        local art = GuildOS.Art and GuildOS.Art.Active()
        if art then
            -- Placed by fractions of the card, as the art is: the body spans the card's width less the
            -- reference's side margin, and its full height, so y is the card's own.
            local cw = (card:GetWidth() and card:GetWidth() > 1) and card:GetWidth() or (card.innerW + 2 * PAD)
            local ch = (card:GetHeight() and card:GetHeight() > 1) and card:GetHeight() or UPDATE_H
            local X0 = math.floor(cw * 0.066)
            body:ClearAllPoints()
            body:SetPoint("TOPLEFT", card, "TOPLEFT", X0, 0)
            body:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -X0, 0)
            if not body.updateSized then
                body.updateSized = true
                local lastW, lastH = cw, ch
                card:HookScript("OnSizeChanged", function(_, w, h)
                    if w and h and (math.abs(w - lastW) > 1 or math.abs(h - lastH) > 1) then
                        lastW, lastH = w, h
                        GuildOS:SafeCall(fillUpdate, card)
                    end
                end)
            end
            local function serif(fs, size)
                if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game") then return end
                GuildOS.Art.SetSerif(fs, size, "")
            end
            local HEAD = { r = 0.10, g = 0.07, b = 0.05 }
            local INK = { r = 0.20, g = 0.13, b = 0.08 }
            local headline = text(body, nv and "New version available!" or "Newest in the guild.", 0, math.floor(ch * 0.205), math.floor(cw * 0.60), HEAD)
            serif(headline, math.max(15, math.floor(ch * 0.098)))
            local copy = nv and "OutlawOS has been updated. Check out the latest changes and get the new version from GitHub."
                or string.format("Version %s, the newest anyone in the guild runs. A newer one may be on CurseForge: search OutlawOS.", tostring(mine))
            local desc = text(body, copy, 0, math.floor(ch * 0.355), math.floor(cw * 0.60), INK, nil, true)
            GuildOS.Art.RefFont(desc, math.max(12, math.floor(ch * 0.066)))
            desc:SetSpacing(math.max(2, math.floor(ch * 0.03)))
            -- The version tag, top right: the release that is out, or the one installed.
            local tagFrame = CreateFrame("Frame", nil, body)
            local tag = text(tagFrame, "v" .. tostring(nv or mine), 0, 0, nil, INK)
            serif(tag, math.max(11, math.floor(ch * 0.06)))
            tag:ClearAllPoints()
            tag:SetPoint("TOPRIGHT", card, "TOPRIGHT", -math.floor(cw * 0.052), -math.floor(ch * 0.065))
            tag:SetJustifyH("RIGHT")
            tagFrame:SetPoint("TOPLEFT", tag, "TOPLEFT", -2, 2)
            tagFrame:SetPoint("BOTTOMRIGHT", tag, "BOTTOMRIGHT", 2, -2)
            tagFrame:EnableMouse(true)
            tagFrame:SetScript("OnMouseUp", function() if GuildOS.Aux then GuildOS.Aux:Vx() end end)
            tagFrame:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:SetText(nv and string.format("OutlawOS %s is out. You have %s.", tostring(nv), tostring(mine))
                    or string.format("OutlawOS %s is installed. This card compares against the versions guildmates run, so a release nobody here has installed yet is not counted: check CurseForge.", tostring(mine)))
                GameTooltip:Show()
            end)
            tagFrame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            if nv then
                local bw, bh = math.floor(cw * 0.215), math.floor(ch * 0.155)
                local view = UI:CreateButton(body, "View Details", bw, bh)
                UI:SetButtonVariant(view, "ghost")
                view:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -math.floor(ch * 0.60))
                if not (GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")) then
                    view.label:SetFont("Fonts\\FRIZQT__.TTF", math.max(11, math.floor(ch * 0.064)), "")
                    view.label:SetTextColor(0.906, 0.863, 0.773)
                end
                view:SetScript("OnClick", function() GuildOS.EKO:ShowGazettePopup(nn, "OutlawOS " .. tostring(nv) .. " changelog") end)
            end
            return
        end
        local w = card.innerW
        -- The update card is navy now, so its copy is ivory rather than the parchment's dark ink.
        local ink = { r = 0.906, g = 0.863, b = 0.773 }
        if nv then
            local headline = text(body, "New version available!", 0, 0, w - 116, ink, "memberName", true)
            GuildOS:ApplyFont(headline, 18, "memberName")
            text(body, string.format("OutlawOS %s is out. You have %s.", tostring(nv), tostring(mine)), 0, 30, w - 116, ink, "caption", true)
            local view = UI:CreateButton(body, "View Details", 110, 26)
            view:SetPoint("BOTTOMLEFT", 0, 6)
            view:SetScript("OnClick", function() GuildOS.EKO:ShowGazettePopup(nn, "OutlawOS " .. tostring(nv) .. " changelog") end)
        else
            local headline = text(body, "Newest in the guild.", 0, 0, w - 116, ink, "memberName", true)
            GuildOS:ApplyFont(headline, 18, "memberName")
            text(body, string.format("Version %s, the newest anyone in the guild runs. A newer one may be on CurseForge: search OutlawOS.", tostring(mine)), 0, 30, w - 116, ink, "caption", true)
        end
    end

    -- The Outlaw Gazette (OutlawOS): the first lines of this week's post, with the full text one click away.
    local function fillGazette(card)
        local body, w = card.body, card.innerW
        clearBody(body)
        local art = GuildOS.Art and GuildOS.Art.Active()
        local ink = art and GuildOS.Art.Ink() or C.text
        if art then
            body:ClearAllPoints()
            -- The approved newspaper layout starts directly beneath its title plaque;
            -- the generic 56px card inset leaves too little room for the feature art.
            body:SetPoint("TOPLEFT", PAD, -14)
            body:SetPoint("BOTTOMRIGHT", -PAD, PAD)
        end
        local gz = GuildOS.EKO and GuildOS.EKO:Gazette() or nil
        local function addOpenButton()
            local artBtn = GuildOS.Art and GuildOS.Art.Active()
            local open = UI:CreateButton(body, "Open the Gazette", artBtn and 156 or 150, artBtn and 30 or 24)
            open:SetPoint("BOTTOMLEFT", artBtn and 22 or 0, artBtn and 18 or 0)
            -- A stronger gold edge, as in the reference.
            if artBtn and GuildOS.Art then
                -- The reference's Gazette button: near-black and rounded, with an ivory sans label.
                local face = open:CreateTexture(nil, "BORDER", nil, 7)
                face:SetTexture(GuildOS.Art.Tex("gazette_button"))
                face:SetAllPoints(open)
                GuildOS.Art.RefFont(open.label, 14)
                open.label:SetTextColor(0.94, 0.92, 0.86)
                open.label:SetDrawLayer("OVERLAY", 7)
            end
            local function openNews()
                local NR = GuildOS.Newsroom
                if NR and UI.OpenWindow then
                    if NR._ui then NR._ui.tab = "gazette"; NR._ui.backWeek = nil end
                    UI:OpenWindow("newsroom")
                    if NR._refresh then GuildOS:SafeCall(NR._refresh) end
                else
                    GuildOS.EKO:ShowGazettePopup(gz)
                end
            end
            open:SetScript("OnClick", openNews)
            -- The whole card opens it too.
            if card and card.EnableMouse and not card.gazetteLink then
                card.gazetteLink = true
                card:EnableMouse(true)
                card:SetScript("OnMouseUp", function(_, btn) if btn == "LeftButton" then openNews() end end)
            end
        end
        local function bindResize()
            if not body.gazetteSized then
                body.gazetteSized = true
                local lastH = body:GetHeight()
                body:SetScript("OnSizeChanged", function(_, _, h)
                    if h and math.abs(h - (lastH or 0)) > 1 then
                        lastH = h
                        GuildOS:SafeCall(fillGazette, card)
                    end
                end)
            end
        end
        if type(gz) ~= "string" or gz == "" then
            text(body, "The Gazette is empty this week.", 0, 0, w, art and ink or C.textSoft, nil, true)
            return
        end
        if not art then
            -- Preserve the original non-Outlaw preview, including its fit-to-card truncation.
            local lines = {}
            local style = GuildOS.EKO and GuildOS.EKO.GazetteLine
            for raw in (gz .. "\n"):gmatch("([^\n]*)\n") do
                local lineText
                if style then
                    lineText = style(raw)
                else
                    lineText = raw:gsub("%*%*(.-)%*%*", "%1"):gsub("%*(.-)%*", "%1")
                    lineText = lineText:gsub(":%w+:", ""):gsub("^%s+", ""):gsub("%s+$", "")
                end
                if lineText ~= "" then lines[#lines + 1] = lineText end
            end
            local BUTTON_H, GAP = 22, STACK
            local room = (card.innerH or (CARD_H - BUTTON_H - BODY_TOP))
            local real = body:GetHeight()
            if real and real > 1 then room = math.max(room, real) end
            local avail = room - BUTTON_H - GAP
            local fs = text(body, "", 0, 0, w, C.text, nil, true)
            local total = #lines
            local function build(k, tail) return table.concat(lines, "\n", 1, k) .. (tail or "") end
            fs:SetText(build(total))
            if fs:GetStringHeight() > avail then
                local n = total
                repeat
                    n = n - 1
                    fs:SetText(build(n, "..."))
                until n <= 1 or fs:GetStringHeight() <= avail
                local nxt = lines[n + 1]
                if nxt and n < total then
                    local lo, hi, best = 1, GuildOS:Utf8Len(nxt), 0
                    local function try(k)
                        local head = GuildOS:Utf8Head(nxt, k):gsub("|c%x*$", ""):gsub("|$", "")
                        return build(n) .. "\n" .. head .. "|r..."
                    end
                    while lo <= hi do
                        local mid = math.floor((lo + hi) / 2)
                        fs:SetText(try(mid))
                        if fs:GetStringHeight() <= avail then best = mid; lo = mid + 1 else hi = mid - 1 end
                    end
                    if best >= 12 then fs:SetText(try(best)) else fs:SetText(build(n, "...")) end
                end
            end
            addOpenButton()
            bindResize()
            return
        end
        -- The approved newspaper composition: a featured feather illustration on the left,
        -- the week/date and a short, legible list of headlines on the right, with the quill
        -- vignette reserved at the lower-right. The complete post remains in the existing popup.
        -- Canonical reference composition: the week under the title plank, the framed engraving on the
        -- left, five headlines with round bullets in the middle, the quill and inkwell at the right edge.
        local function serif(fs, size)
            if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game") then return end
            GuildOS.Art.SetSerif(fs, size, "")
        end
        local INK = { r = 0.17, g = 0.12, b = 0.08 }
        local cardW = (card:GetWidth() and card:GetWidth() > 1) and card:GetWidth() or (w + 2 * PAD)
        local FEATURE_W, FEATURE_H = 232, 100
        local FX, FY = 40, 58   -- the picture's corner in body coordinates
        local frame = body:CreateTexture(nil, "BORDER")
        frame:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\gazette_frame.tga")
        frame:SetPoint("TOPLEFT", body, "TOPLEFT", FX - 15, -(FY - 14))
        frame:SetSize(FEATURE_W + 30, FEATURE_H + 28)
        frame:Hide()   -- the reference's engraving carries its own thin burnt edge
        local feature = body:CreateTexture(nil, "ARTWORK")
        feature:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\gazette_feature_ref.tga")
        feature:SetPoint("TOPLEFT", body, "TOPLEFT", FX, -FY)
        feature:SetSize(FEATURE_W, FEATURE_H)
        -- The reference's Gazette picture has a gold frame: tint the frame and rule the picture.


        local dateLine = "Week of " .. GuildOS:LocalDate("%B %d", GuildOS.EKO:WeekStart())
        local bullets = {}
        for raw in (gz .. "\n"):gmatch("([^\n]*)\n") do
            local plain = raw:gsub(":%w+:", ""):gsub("%*%*(.-)%*%*", "%1"):gsub("%*(.-)%*", "%1")
            plain = plain:gsub("^%s+", ""):gsub("%s+$", "")
            if plain ~= "" then
                if plain:match("^Week of ") then dateLine = plain
                elseif plain ~= "The Outlaw Gazette" and #bullets < 5 then bullets[#bullets + 1] = plain end
            end
        end
        local INKD = { r = 0.12, g = 0.09, b = 0.06 }
        local dl = text(body, dateLine, FX + 4, 34, 280, INKD)
        GuildOS.Art.RefFont(dl, 16)
        local BX = math.floor(cardW * 0.47) - PAD
        local textW = math.max(60, w - BX - 18 - 100)   -- clear of the quill
        local y = 48
        for i = 1, math.min(5, #bullets) do
            -- The gold diamond from the Media pack, in place of the round dot.
            local dot = body:CreateTexture(nil, "OVERLAY")
            dot:SetTexture(GuildOS.Art.Tex("bullet_ink"))
            dot:SetSize(7, 7)
            dot:SetPoint("TOPLEFT", body, "TOPLEFT", BX + 2, -(y + 7))
            -- One line each; the font string cuts a long headline itself with "..." at the column's edge.
            local item = text(body, bullets[i], BX + 16, y, textW, INKD)
            GuildOS.Art.RefFont(item, 15)
            -- A long headline is cut on a whole word (the font string cut mid-word: "signed the Ledg..."),
            -- and the whole line shows on hover.
            if (item:GetStringWidth() or 0) > textW then
                local words = {}
                for wd in bullets[i]:gmatch("%S+") do words[#words + 1] = wd end
                while #words > 1 do
                    table.remove(words)
                    item:SetText(table.concat(words, " ") .. "...")
                    if (item:GetStringWidth() or 0) <= textW then break end
                end
                local hit = CreateFrame("Frame", nil, body); hit:SetPoint("TOPLEFT", body, "TOPLEFT", BX, -y); hit:SetSize(textW + 16, 20); hit:EnableMouse(true)
                local full = bullets[i]
                hit:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(full, 1, 1, 1, true); GameTooltip:Show() end)
                hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            y = y + 23
        end
        addOpenButton()
        bindResize()
    end

    -- Each step, and the tab that helps with it; the line under them says what the site asks for.
    local SETUP = {
        publish = { L["Publish through the companion"], "web" },
        bot = { L["Add the bot to your Discord"], "web" },
        account = { L["Confirm a leader's character"], "web" },
        members = { L["5 members with the addon"], "roster" },
        run = { L["First group run"] },
    }
    local function fillSetup(card, state)
        local body, w = card.body, card.innerW
        clearBody(body)
        local A = GuildOS.Activation
        local count = text(body, string.format("%d / %d", state.done, #A.STEPS), 0, 2, nil, C.text, "tableNum")
        local hide = ghost(body, L["Hide"])
        hide:SetPoint("TOPRIGHT", 0, 4)
        hide:SetScript("OnClick", function() A:Hide(GetServerTime()); f.Refresh() end)
        local half = math.floor(w / 2)
        for i, id in ipairs(A.STEPS) do
            local step = SETUP[id]
            local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
            local done = state.steps[id]
            local fs = markLine(body, done and C.ok or C.lineHi, C.text, step[1], 26 + row * 18, half - 8, col * half)
            if step[2] and not done then
                local b = CreateFrame("Button", nil, body)
                b:SetAllPoints(fs)
                b:SetScript("OnClick", function() goTab(step[2]) end)
            end
        end
        text(body, L["The bot and the character are set up on guildos.me/start. A group run is a dungeon cleared by 3 members with the addon."],
            0, 84, w, C.textSoft)
        if state.staleDays then
            local old = text(body, string.format(L["Verified %d days ago · log out once to update"], state.staleDays),
                0, 0, nil, C.label, "caption")
            old:ClearAllPoints()
            old:SetPoint("LEFT", count, "RIGHT", 10, 0)
        end
    end

    ------------------------------------------------------------------
    -- Layout: equal cells, and the fill
    ------------------------------------------------------------------
    local function setupDue()
        if not cSetup then return false end
        local A = GuildOS.Activation
        local ok, show = GuildOS:SafeCall(A.ShouldShow, A, GetServerTime())
        return ok and show or false
    end

    -- What Agora last asked for, so a refresh lays the cards out the same way.
    local last = nil
    panel.dash = { cards = grid, setup = cSetup, sign = cSign }

    -- Place the cards in `w`: two columns while each keeps CARD_MIN_W, else one; every cell the same
    -- size (#377). With `fill`, the rows share `h` out (beside the column), never under CARD_MIN_H;
    -- otherwise each is CARD_H (under the column). The setup card, while due, spans the grid's top.
    -- Returns the height used.
    function panel.Layout(w, h, fill, gutter)
        last = { w = w, h = h, fill = fill, gutter = gutter }
        local g = gutter or GUTTER
        local top = 0
        local due = setupDue()
        if outlawArt then
            cSign:Hide()
            cSign:SetSize(w, SIGN_H)
            cSign.innerW, cSign.innerH = w - 2 * PAD, SIGN_H - BODY_TOP - PAD
            -- The reference's Raids Open has no sign-up button; the Raids tab keeps the action.
            if cSign.signButton then cSign.signButton:Hide() end
        else
            if cSign.signButton then cSign.signButton:Hide() end
            cSign:SetShown(GuildOS.CoreManager ~= nil)
            if cSign:IsShown() then
                cSign:ClearAllPoints()
                cSign:SetPoint("TOPLEFT", 0, 0)
                cSign:SetSize(w, SIGN_H)
                cSign.innerW, cSign.innerH = w - 2 * PAD, SIGN_H - BODY_TOP - PAD
                top = SIGN_H + g
            end
        end
        if cSetup then
            local was = cSetup:IsShown()
            cSetup:SetShown(due)
            if due then
                cSetup:ClearAllPoints()
                cSetup:SetPoint("TOPLEFT", 0, -top)
                cSetup:SetSize(w, SETUP_H)
                cSetup.innerW, cSetup.innerH = w - 2 * PAD, SETUP_H - BODY_TOP - PAD
                top = top + SETUP_H + g
                -- Due on the 10s repaint, not only on a tab open: filled as it comes, never empty (#377).
                if not was then GuildOS:SafeCall(fillSetup, cSetup, GuildOS.Activation:Read(GetServerTime())) end
            end
        end
        -- OutlawOS: the Gazette card replaces Your Loot, shown whenever EKO is loaded.
        cLoot:SetShown(GuildOS.EKO ~= nil)
        cUpdate:SetShown(GuildOS.Art ~= nil and GuildOS.Art.Active() and GuildOS.EKO ~= nil)
        cEvents:SetShown(GuildOS.EKO ~= nil)
        cRecruit:SetShown(GuildOS.EKO == nil)
        local shown = {}
        for _, card in ipairs(grid) do
            if card:IsShown() then shown[#shown + 1] = card end
        end
        local cols = ((w - g) / 2 >= CARD_MIN_W) and 2 or 1
        local cw = math.floor((w - g * (cols - 1)) / cols)
        -- The outlaw layout: the centre takes 38 parts and the right 37 of the width the cards share.
        local cwC, cwR = cw, cw
        if cols == 2 and GuildOS.Art and GuildOS.Art.Active() then
            cwC = math.floor((w - g) * 40 / 75)
            cwR = w - g - cwC
        end
        -- Wide: three columns beside the guild column. The centre keeps the Next Event, the Guild Pulse and
        -- the Gazette; the right keeps the readiness, events, recruitment and chat. Narrow: one column, in order.
        local stacks = { shown }
        if cols == 2 then
            local centre = { [cNext] = true, [cPulse] = true, [cLoot] = true }
            stacks = { {}, {} }
            for _, card in ipairs(shown) do
                table.insert(stacks[centre[card] and 1 or 2], card)
            end
        end
        local used, firstCh = 0, nil
        for c, stack in ipairs(stacks) do
            local n = #stack
            local hasUpd = false
            for _, card in ipairs(stack) do if card == cUpdate then hasUpd = true end end
            local free = n - (hasUpd and 1 or 0)
            local ch = CARD_H
            local artHeights
            if outlawArt and fill and h and free > 0 then
                local base = c == 1 and { [cNext] = 220, [cPulse] = 330, [cLoot] = 205 }
                    -- Match the reference's right-column rhythm: compact Events, with more
                    -- vertical room reserved for the live Guild Chat feed.
                    or { [cReady] = 215, [cEvents] = 140, [cChat] = 205, [cRecruit] = 200 }
                local baseTotal = 0
                for _, card in ipairs(stack) do if card ~= cUpdate then baseTotal = baseTotal + (base[card] or CARD_H) end end
                local freeHeight = math.max(1, h - top - (hasUpd and UPDATE_H or 0) - g * (n - 1))
                local scale = freeHeight / math.max(1, baseTotal)
                artHeights = {}
                local allocated = 0
                for _, card in ipairs(stack) do
                    if card ~= cUpdate then
                        -- The reference gives Events a compact two-row tile block. Its own
                        -- minimum is lower than the other cards; do not shrink Raids or Pulse.
                        local minH = (card == cEvents) and (outlawArt and 138 or 172) or CARD_MIN_H
                        artHeights[card] = math.max(minH, math.floor((base[card] or CARD_H) * scale))
                        allocated = allocated + artHeights[card]
                    end
                end
                -- Reinvest any height released by compact Events into the live chat feed.
                -- This keeps the stack filled and preserves the other cards' proportions.
                if artHeights[cChat] then
                    artHeights[cChat] = math.max(CARD_MIN_H, artHeights[cChat] + (freeHeight - allocated))
                end
            elseif fill and h and free > 0 then
                ch = math.max(CARD_MIN_H, math.floor((h - top - (hasUpd and UPDATE_H or 0) - g * (n - 1)) / free))
            end
            local y = top
            for _, card in ipairs(stack) do
                local hh = (card == cUpdate) and UPDATE_H or (artHeights and artHeights[card] or ch)
                card:ClearAllPoints()
                local colW = (c == 1) and cwC or cwR
                card:SetPoint("TOPLEFT", (c == 1) and 0 or (cwC + g), -y)
                card:SetSize(colW, hh)
                -- Events is a compact two-by-two tile panel in the reference. Its content
                -- begins immediately below the heading, unlike the taller standard cards. The reference's
                -- Events panels and its chat run nearly the card's full width, so on the Outlaw art their
                -- bodies sit closer to the frame than the other cards' (16).
                local bodyTop = (card == cEvents) and 54 or BODY_TOP
                local sideP, botP = PAD, PAD
                if outlawArt and card == cEvents then bodyTop, sideP, botP = 40, 10, 9
                elseif outlawArt and card == cChat then bodyTop, sideP, botP = 32, 10, 9 end
                card.innerW = math.max(1, colW - 2 * sideP)
                card.innerH = math.max(1, hh - bodyTop - botP)
                if card == cEvents or (outlawArt and card == cChat) then
                    card.body:ClearAllPoints()
                    card.body:SetPoint("TOPLEFT", sideP, -bodyTop)
                    card.body:SetPoint("BOTTOMRIGHT", -sideP, botP)
                end
                if card ~= cUpdate then firstCh = firstCh or hh end
                y = y + hh + g
            end
            if n > 0 then used = math.max(used, y - g - top) end
        end
        panel.dash.cols, panel.dash.cardW, panel.dash.cardH = cols, cwC, firstCh or CARD_H
        return top + used
    end

    local lastHeight
    function f.Refresh()
        -- Drawn alone (no Agora yet), the panel's own size, one column of three.
        local l = last or {}
        local w = l.w or panel:GetWidth() or 0
        if w < 200 then w = 640 end
        local h = l.h
        if l.fill == nil and not h then h = panel:GetHeight() or 0; if h < 200 then h = 516 end end
        local fill = l.fill
        if fill == nil then fill = true end
        local used = panel.Layout(w, h, fill, l.gutter)
        -- The guild's setup came or went: the grid's height changed, so Agora places it again.
        if lastHeight and used ~= lastHeight and panel.relayout then panel.relayout() end
        lastHeight = used

        -- A failure leaves the rest of the cards as they were (issue #217).
        if cSetup and cSetup:IsShown() then
            GuildOS:SafeCall(fillSetup, cSetup, GuildOS.Activation:Read(GetServerTime()))
        end

        -- One readiness scan powers both the readiness + pulse cards.
        local rows = GuildOS.Readiness and GuildOS.Readiness:GetReport() or {}
        local myShort = GuildOS.Compat.PlayerName()
        local myRow
        for _, r in ipairs(rows) do if r.name == myShort then myRow = r break end end

        if cSign:IsShown() or outlawArt then
            -- On the Outlaw layout the banner stays hidden; its existing signup button is
            -- mounted inside Raids Open so the action remains available without the banner.
            GuildOS:SafeCall(fillSign, cSign)
            if outlawArt then mountRaidSignupButton() end
        end
        fillNext(cNext)
        -- If the countdown fails, the card it replaced: the rest of the cards still draw (issue #232).
        local R, ok, countdown = GuildOS.Readiness, false, nil
        if R and R.Countdown then ok, countdown = GuildOS:SafeCall(R.Countdown, R, rows, GetServerTime()) end
        if not (ok and countdown and GuildOS:SafeCall(fillCountdown, cReady, countdown, rows)) then
            cReady.hdr:SetText(L["YOUR READINESS"])
            fillReady(cReady, myRow)
        end
        fillPulse(cPulse, rows)
        fillRecruit(cRecruit)
        local okE, errE = GuildOS:SafeCall(fillEvents, cEvents)
        if okE == false and errE then GuildOS:Print("OutlawOS Events: " .. tostring(errE)) end
        if cLoot:IsShown() then fillGazette(cLoot) end
        if cUpdate:IsShown() then fillUpdate(cUpdate) end
        chatRefresh()
    end

    -- Refresh whenever the tab becomes visible.
    panel:HookScript("OnShow", function() GuildOS:SafeCall(f.Refresh) end)
    -- Shared data that arrives while the page is open (the Bounty Board) repaints it.
    -- (asked for by every shared record, chat line and sync that lands: one repaint every 2 seconds at most)
    GuildOS.DashboardRefresh = function()
        if not panel:IsVisible() then return end
        GuildOS:Coalesce("dashboard refresh", 2, function()
            if not panel:IsVisible() then return end
            local t = GuildOS.Perf:Start(); f.Refresh(); GuildOS.Perf:Stop("now tab cards", t)
        end)
    end

    -- ...and when Agora resizes the grid, because the fills size their text to the cards. A fill
    -- runs a readiness scan, far too heavy for the once-per-frame rate a grip drag produces, so
    -- this debounces and ignores changes too small to move a card.
    local lastW, pending = nil, false
    UI:MakeResponsive(panel, function(_, w)
        if lastW and math.abs(w - lastW) < 8 then return end
        lastW = w
        if pending then return end
        pending = true
        C_Timer.After(0.2, function()
            pending = false
            GuildOS:SafeCall(f.Refresh)
        end)
    end)

    return f.Refresh
end
