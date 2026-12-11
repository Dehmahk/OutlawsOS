----------------------------------------------------------------------
-- Guild OS - the Outlaws art (the Media pack: leather, parchment, brass, plank, buttons, bars, tabs,
-- icons, status jewels). It paints only on the outlaw theme (EKO.themeOn); the other looks are untouched.
-- Each builder asks Art.Active() when it makes a frame, so a theme change takes effect after a reload.
----------------------------------------------------------------------
local Art = {}
GuildOS.Art = Art

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local function tex(name) return MEDIA .. name .. ".tga" end
local UI = GuildOS.UI

function Art.Active()
    return (GuildOS.EKO and GuildOS.EKO.themeOn) and true or false
end

-- The tab icon for each feature (by id); a tab without one keeps its text alone.
local TAB_ICON = {
    home = "navicon_home", roster = "navicon_ledger", guild = "navicon_feather", groups = "navicon_recruit",
    bank = "navicon_bank", raids = "navicon_raid", loot = "navicon_raffle", recruitment = "navicon_recruit",
    web = "navicon_web", settings = "navicon_settings",
    recipes = "navicon_crafts", market = "navicon_market", mychar = "navicon_mychar",
    alliance = "navicon_alliance", management = "navicon_circle",
    mentorship = "navicon_mentor", newsroom = "navicon_news", winterveil = "navicon_veil", lunar = "navicon_lunar",
    love = "navicon_love", festivals = "navicon_festivals",
}
function Art.TabIcon(id) return TAB_ICON[id] and tex(TAB_ICON[id]) or nil end

-- The row icon for an activity line, by the screen it opens.
local ROW_ICON = { calendar = "icon_calendar", raffle = "icon_raffle", chat = "icon_chat" }
function Art.RowIcon(sub) return tex(ROW_ICON[sub] or "icon_activity") end

-- The brass medallion behind each card's feature icon (the mockup's panel headers).
local MEDAL = {
    icon_calendar = "medal_upcoming", icon_raid = "medal_raids", icon_activity = "medal_activity",
    icon_recruit = "medal_guild", icon_raffle = "medal_events", icon_ledger = "medal_gazette", icon_chat = "medal_chat",
}

-- Brass corners: one texture, flipped for the other three corners.
local FLIP = {
    TL = { 0, 0, 0, 1, 1, 0, 1, 1 }, TR = { 1, 0, 1, 1, 0, 0, 0, 1 },
    BL = { 0, 1, 0, 0, 1, 1, 1, 0 }, BR = { 1, 1, 1, 0, 0, 1, 0, 0 },
}
local function corner(card, where, size, name)
    local t = card:CreateTexture(nil, "OVERLAY")
    t:SetTexture(tex(name or "brass_corner"))
    t:SetSize(size, size)
    local c = FLIP[where]
    t:SetTexCoord(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
    local point = { TL = "TOPLEFT", TR = "TOPRIGHT", BL = "BOTTOMLEFT", BR = "BOTTOMRIGHT" }
    t:SetPoint(point[where], card, point[where], 0, 0)
    return t
end

-- The frame and the materials, built to one scale. TILE is the size of one repeat of a surface
-- texture, the same on every panel; a larger panel repeats it rather than stretching it.
local TILE = 256
local FRAME_C = 36      -- 36px corner filigree; frame edges begin/end clear of the ornament
local FRAME_E = 16      -- the edge thickness: the height of frame_line_h and the width of frame_line_v (a plain double line)
local STRIP_H = 38      -- the plank strip's height, between the top edge and the panel's content

-- A surface texture that tiles at TILE on any frame size, and keeps its alpha.
local function tiled(f, layer, sub, name, alpha)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(tex(name), "REPEAT", "REPEAT")
    t:SetHorizTile(true); t:SetVertTile(true)
    t:SetAllPoints(f)
    if alpha then t:SetAlpha(alpha) end
    local function fit(w, h)
        t:SetTexCoord(0, math.max(1, w or 1) / TILE, 0, math.max(1, h or 1) / TILE)
    end
    fit(f:GetWidth(), f:GetHeight())
    f:HookScript("OnSizeChanged", function(_, w, h) fit(w, h) end)
    return t
end

-- The engraved plank strip across a panel's top, between the corners and below the top edge.
local function plankStrip(f)
    local strip = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    strip:SetTexture(tex("plank_brass"))
    strip:SetPoint("TOPLEFT", f, "TOPLEFT", FRAME_C, -FRAME_E)
    strip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -FRAME_C, -FRAME_E)
    strip:SetHeight(STRIP_H)
    return strip
end

-- The nine-piece frame: four ornate corners, the top, bottom, left and right edges tiled between them,
-- and the panel's own surface in the middle. Drawn in the overlay layer, above the art and the title.
-- The reference's panels carry a thin gold border with no ornate corners. Set false for the old frame.
local THIN_FRAME = true

-- A double gold border, as in the reference: a bright 1px outer line and a dimmer 1px line set in
-- three pixels. Four edges per line, drawn above the panel's surface.
local function thinFrame(f, inset, alpha)
    inset = inset or 0
    alpha = alpha or 1
    local function edge(p1, p2, ox1, oy1, ox2, oy2, w, h)
        local t = f:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetVertexColor(0.85, 0.66, 0.36, alpha)
        t:SetPoint(p1, f, p1, ox1, oy1)
        t:SetPoint(p2, f, p2, ox2, oy2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        return t
    end
    local i = inset
    edge("TOPLEFT", "TOPRIGHT", i, -i, -i, -i, nil, 1)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", i, i, -i, i, nil, 1)
    edge("TOPLEFT", "BOTTOMLEFT", i, -i, i, i, 1, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", -i, -i, -i, i, 1, nil)
end

local function doubleFrame(f)
    thinFrame(f, 0, 1)
    thinFrame(f, 3, 0.45)
end

-- Exported for the window's nav strip: the same double gold border.
function Art.Border(f)
    if Art.Active() and f then doubleFrame(f) end
end

local function frame9(f, cornerSize, edgeSize)
    if THIN_FRAME then doubleFrame(f); return end
    cornerSize = cornerSize or FRAME_C
    edgeSize = edgeSize or FRAME_E
    corner(f, "TL", cornerSize, "frame_corner_ornate")
    corner(f, "TR", cornerSize, "frame_corner_ornate")
    corner(f, "BL", cornerSize, "frame_corner_ornate")
    corner(f, "BR", cornerSize, "frame_corner_ornate")
    -- The edges are a plain double line (brass outside, a fine gold line inside), not a chevron band.
    -- The bottom and right edges are turned so the strong brass line always sits on the outside.
    local function hedge(point)
        local t = f:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(tex("frame_line_h"), "REPEAT", "REPEAT"); t:SetHorizTile(true)
        t:SetPoint(point .. "LEFT", f, point .. "LEFT", cornerSize, 0)
        t:SetPoint(point .. "RIGHT", f, point .. "RIGHT", -cornerSize, 0)
        t:SetHeight(edgeSize)
        return t
    end
    local function vedge(side)
        local t = f:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(tex("frame_line_v"), "REPEAT", "REPEAT"); t:SetVertTile(true)
        t:SetPoint("TOP" .. side, f, "TOP" .. side, 0, -cornerSize)
        t:SetPoint("BOTTOM" .. side, f, "BOTTOM" .. side, 0, cornerSize)
        t:SetWidth(edgeSize)
        return t
    end
    local top, bottom = hedge("TOP"), hedge("BOTTOM")
    local left, right = vedge("LEFT"), vedge("RIGHT")
    local function fit(w, h)
        local run = math.max(1, (w or 1) - 2 * cornerSize)
        local rise = math.max(1, (h or 1) - 2 * cornerSize)
        top:SetTexCoord(0, run / 128, 0, 1)
        bottom:SetTexCoord(0, run / 128, 1, 0)           -- flipped: brass on the outer edge
        left:SetTexCoord(0, 1, 0, rise / 128)
        right:SetTexCoord(1, 0, 0, rise / 128)           -- mirrored: brass on the outer edge
    end
    fit(f:GetWidth(), f:GetHeight())
    f:HookScript("OnSizeChanged", function(_, w, h) fit(w, h) end)
end

-- The outer window uses the same restrained double-line brass frame as the cards, not the
-- game's repeated diamond DialogBox border.
function Art.WindowFrame(frame)
    if not Art.Active() or not frame or frame.artWindowFrame then return end
    frame.artWindowFrame = true
    -- The reference's tavern behind the whole window (Media/bg_window, rebuilt from the reference with
    -- its panels and text taken out). The panels sit over it; the gutters, edges and the header show it.
    -- `frame` is the border, raised 40 levels over the window so its gold edge draws on top: the backdrop
    -- goes on the window itself, above the window's own fills and below every panel.
    local win = frame:GetParent() or frame
    Art._bgWin = win
    if Art.HookWindowRedraw then Art.HookWindowRedraw(win) end
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, 7)
    bg:SetTexture(tex("bg_window"))
    bg:SetAllPoints(win)
    frame9(frame)
    -- A child frame drawn above the window's contents, so the gold outer edge shows.
    local outer = CreateFrame("Frame", nil, frame)
    outer:SetAllPoints(frame)
    outer:SetFrameLevel(frame:GetFrameLevel() + 20)
    Art.Border(outer)
end

-- A dashboard card. Draw order: navy grain and faint leather, the medallion and icon, title text,
-- then the nine-piece frame. Wood plaques are reserved for parchment cards.
-- The panel palette: deep navy for the interior, brown leather only as a faint warmth.
-- The surface must have its own opaque navy undercoat. SetBackdropColor alone is not
-- sufficient on every panel constructor: some of those frames have no backdrop at all.
-- Keeping this fill below the grain lets us tune texture contrast without exposing the
-- inherited brown window surface (the failure mode in 1.45.71).
local NAVY = { 0.008, 0.067, 0.125 }   -- #021120, sampled from the approved dashboard surfaces
local WHITE = "Interface\\Buttons\\WHITE8x8"
local function navyBase(f)
    if f.SetBackdropColor then f:SetBackdropColor(NAVY[1], NAVY[2], NAVY[3], 1) end
    if not f.artNavyFill then
        local base = f:CreateTexture(nil, "BACKGROUND", nil, -1)
        base:SetTexture(WHITE)
        base:SetAllPoints(f)
        base:SetVertexColor(NAVY[1], NAVY[2], NAVY[3], 1)
        f.artNavyFill = base
    end
end

function Art.Card(card, icon)
    if not Art.Active() or card.artDone then return end
    card.artDone = true
    navyBase(card)
    tiled(card, "BACKGROUND", 0, "navy_grain", 0.28)
    card.artLeather = tiled(card, "BACKGROUND", 1, "leather_tile", 0.015)
    -- Dashboard cards in the approved mockup keep a continuous navy header; the wood plaque
    -- is reserved for the parchment Gazette/update cards.
    card.artStrip = nil
    local hdr = card.hdr
    if hdr then
        hdr:SetTextColor(0.93, 0.78, 0.50)
        hdr:SetDrawLayer("OVERLAY", 7)
        if Art.SetSerif(hdr, 15, "", "caps") == false then
            pcall(hdr.SetFont, hdr, STANDARD_TEXT_FONT, 15, "")
        end
        hdr:SetShadowOffset(1, -1); hdr:SetShadowColor(0, 0, 0, 0.9)
        local t0 = hdr:GetText(); if t0 then hdr:SetText(t0:upper()) end
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", card, "TOPLEFT", icon and 54 or 18, -23)
        hdr:SetPoint("RIGHT", card, "RIGHT", -42, 0)
    end
    if icon then
        local medal = MEDAL[icon] and card:CreateTexture(nil, "OVERLAY", nil, 1)
        if medal then
            medal:SetTexture(tex(MEDAL[icon]))
            medal:SetSize(46, 46)
            -- The medallion nests into the top-left frame corner, as in the mockup.
            medal:SetPoint("TOPLEFT", card, "TOPLEFT", 3, -4)
        end
        local ic = card:CreateTexture(nil, "OVERLAY", nil, 2)
        ic:SetTexture(tex(icon)); ic:SetSize(25, 25)
        if medal then ic:SetPoint("CENTER", medal, "CENTER")
        else ic:SetPoint("TOPLEFT", card, "TOPLEFT", FRAME_C + 10, -27) end
        card.artCardMedal, card.artCardIcon = medal, ic
    end
    frame9(card)
end

-- Left-column section headings use the same brass medallion/plank language as dashboard cards.
function Art.SectionTitle(title, medalName, iconName)
    if not Art.Active() or not title or title.artSection then return end
    title.artSection = true
    title.__outlawInset = 30
    -- The reference separates groups with card borders, not the plain rule above each title.
    if title.rule then title.rule:Hide() end
    title:SetTextColor(0.91, 0.76, 0.50)
    -- The reference's section headers: gold Cinzel capitals.
    Art.SetSerif(title, 14, "", "caps")
    local setText = title.SetText
    title.SetText = function(self, s) setText(self, type(s) == "string" and s:upper() or s) end
    local cur = title:GetText()
    if cur then title:SetText(cur) end
    local parent = title:GetParent()
    local medal = parent:CreateTexture(nil, "OVERLAY", nil, 3)
    medal:SetTexture(tex(medalName or "medal_guild"))
    -- The left-column headings need the same readable, dimensional medallions as the
    -- dashboard cards. Keep their centre fixed so the 40px title inset still clears them.
    medal:SetSize(30, 30)
    medal:SetPoint("CENTER", title, "LEFT", -20, 0)
    local icon = parent:CreateTexture(nil, "OVERLAY", nil, 4)
    icon:SetTexture(tex(iconName or "icon_activity"))
    icon:SetSize(17, 17)
    icon:SetPoint("CENTER", medal, "CENTER")
    title.artMedal, title.artIcon = medal, icon
    -- The reference rules each left-column heading off from its rows with a thin gold line.
    local under = parent:CreateTexture(nil, "ARTWORK")
    under:SetTexture(WHITE)
    under:SetVertexColor(0.85, 0.66, 0.36, 0.55)
    under:SetHeight(1)
    under:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -36, -7)
    under:SetPoint("RIGHT", parent, "RIGHT", 4, 0)
    title.artUnder = under
    if title.HookScript then
        hooksecurefunc(title, "Show", function() under:Show() end)
        hooksecurefunc(title, "Hide", function() under:Hide() end)
        hooksecurefunc(title, "SetShown", function(_, on) under:SetShown(on and true or false) end)
        under:SetShown(title:IsShown())
    end
end

-- The Next Event card (OutlawOS), rebuilt to the canonical reference: the Gilded Feather street at dusk
-- running the full card (Media/tavern_scene, cut from the reference with its text and controls removed, so
-- the live title, countdown, RSVP chips and button sit where the reference has them), a navy header band
-- with brass hairlines, and the guild crest in its brass medallion. The picture is cropped to the card's
-- shape rather than stretched; it already carries the dark left side, so no wash is laid over it.
local TAVERN_W, TAVERN_H = 1024, 345        -- the picture's pixels inside its 1024x512 file
function Art.Tavern(card)
    if not Art.Active() then return end
    local band = card:CreateTexture(nil, "BACKGROUND", nil, 2)
    band:SetTexture(tex("tavern_scene"))
    band:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    band:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -1, 1)
    band:SetAlpha(1)
    -- The reference's blue-night palette: the warm picture cooled a little.
    band:SetVertexColor(0.74, 0.82, 1.0, 1)
    -- The header band: translucent navy with a brass hairline above and below the title.
    local strip = card:CreateTexture(nil, "BACKGROUND", nil, 3)
    strip:SetTexture(tex("nextevent_header"))
    strip:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    strip:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -1)
    strip:SetHeight(52)
    -- The reference has no arrow on this card, and the crest medallion replaces the generic calendar one.
    if card.arrow then card.arrow:Hide() end
    if card.artCardMedal then card.artCardMedal:Hide() end
    if card.artCardIcon then card.artCardIcon:Hide() end
    local medal = card:CreateTexture(nil, "OVERLAY", nil, 3)
    medal:SetTexture(tex("medal_event"))
    medal:SetSize(54, 54)
    medal:SetPoint("TOPLEFT", card, "TOPLEFT", 3, -3)
    card.artEventMedal = medal
    -- The title: an ivory-gold serif, as in the reference (the live text is the same NEXT EVENT).
    local hdr = card.hdr
    if hdr then
        if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
            or Art.SetSerif(hdr, 15, "", "caps") == false then
            pcall(hdr.SetFont, hdr, STANDARD_TEXT_FONT, 15, "")
        end
        hdr:SetTextColor(0.91, 0.84, 0.66)
        hdr:SetShadowOffset(1, -1); hdr:SetShadowColor(0, 0, 0, 0.85)
        hdr:ClearAllPoints()
        hdr:SetPoint("LEFT", card, "TOPLEFT", 64, -26)
        hdr:SetPoint("RIGHT", card, "RIGHT", -42, 0)
        hdr:SetDrawLayer("OVERLAY", 7)
    end
    local function fit(w, h)
        w, h = w or card:GetWidth() or 1, h or card:GetHeight() or 1
        if w < 2 or h < 2 then return end
        -- A card narrower than the picture's shape shows its right part at full height; a wider one shows
        -- the full width, cropped from the middle. Never stretched.
        local A, V = TAVERN_W / TAVERN_H, TAVERN_H / 512
        local asp = w / h
        if asp < A then
            band:SetTexCoord(1 - asp / A, 1, 0, V)
        else
            local keep = A / asp
            local v0 = V * (1 - keep) * 0.5
            band:SetTexCoord(0, 1, v0, v0 + V * keep)
        end
    end
    fit(card:GetWidth(), card:GetHeight())
    card:HookScript("OnSizeChanged", function(_, w, h) fit(w, h) end)
end

-- The parchment page: the whole card, the title in ink. The Gazette and the update card take it.
function Art.Parchment(card, medalName, iconName)
    if not Art.Active() then return end
    local page = card:CreateTexture(nil, "BACKGROUND", nil, 2)
    page:SetTexture(tex("parchment"))   -- richer, darker aged paper closer to the approved Gazette
    page:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    page:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -1, 1)
    if card.artStrip then card.artStrip:Hide() end   -- the page replaces the full-width plank
    -- A short dark title plaque keeps the Gazette and update page hierarchy from the approved mockup.
    local plaque = card:CreateTexture(nil, "BACKGROUND", nil, 4)
    plaque:SetTexture(tex("plank_brass"))
    plaque:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -7)
    plaque:SetSize(medalName == "medal_gazette" and 300 or 235, 34)
    card.artParchmentPlaque, card.artPage = plaque, page
    local medal = card:CreateTexture(nil, "OVERLAY", nil, 2)
    medal:SetTexture(tex(medalName or "medal_guild"))
    medal:SetSize(36, 36)
    medal:SetPoint("TOPLEFT", card, "TOPLEFT", 5, -5)
    local icon = card:CreateTexture(nil, "OVERLAY", nil, 3)
    icon:SetTexture(tex(iconName or "icon_home"))
    icon:SetSize(17, 17)
    icon:SetPoint("CENTER", medal, "CENTER")
    card.artMedalTex, card.artIconTex = medal, icon
    if card.hdr then
        card.hdr:SetTextColor(0.93, 0.78, 0.50)
        card.hdr:ClearAllPoints()
        card.hdr:SetPoint("TOPLEFT", card, "TOPLEFT", 54, -23)
        card.hdr:SetPoint("RIGHT", card, "RIGHT", -42, 0)
    end
end

-- The Gazette (canonical reference): aged parchment with burnt edges, a navy title plank with a slanted end
-- and a round feather medallion, and the tall quill-and-inkwell at the right edge. All painted from custom
-- Media (gazette_*.tga); the picture, headlines and button are placed by the Dashboard's fillGazette.
function Art.Gazette(card)
    if not Art.Active() then return end
    Art.Parchment(card, "medal_gazette", "icon_ledger")
    card.artPage:SetTexture(tex("gazette_parchment"))
    card.artPage:SetVertexColor(0.80, 0.70, 0.54, 1)   -- the reference's older, darker paper
    -- Its burnt, mottled edges (Media/gazette_burn), over the page and under everything on it.
    local burn = card:CreateTexture(nil, "BACKGROUND", nil, 7)
    burn:SetTexture(tex("gazette_burn"))
    burn:SetAllPoints(card.artPage)
    card.artBurn = burn
    local plank = card.artParchmentPlaque
    plank:SetTexture(tex("gazette_plank"))
    plank:ClearAllPoints()
    plank:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -8)
    plank:SetHeight(34)
    local function fitPlank(w) plank:SetWidth(math.max(230, math.floor((w or card:GetWidth() or 520) * 0.44))) end
    fitPlank(card:GetWidth())
    card:HookScript("OnSizeChanged", function(_, w) fitPlank(w) end)
    local medal = card.artMedalTex
    medal:SetTexture(tex("gazette_medal")); medal:SetSize(52, 52)
    medal:ClearAllPoints(); medal:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -3)
    card.artIconTex:Hide()   -- the feather is part of the medallion
    local hdr = card.hdr
    if hdr then
        if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
            or Art.SetSerif(hdr, 17, "", "caps") == false then
            pcall(hdr.SetFont, hdr, STANDARD_TEXT_FONT, 17, "")
        end
        hdr:SetTextColor(0.906, 0.863, 0.773)
        hdr:SetShadowOffset(1, -1); hdr:SetShadowColor(0, 0, 0, 0.8)
        hdr:ClearAllPoints()
        hdr:SetPoint("LEFT", plank, "LEFT", 54, 0)
        hdr:SetDrawLayer("OVERLAY", 7)
    end
    local quill = card:CreateTexture(nil, "ARTWORK")
    quill:SetTexture(tex("gazette_quill"))
    quill:SetSize(96, 192)
    quill:SetVertexColor(0.78, 0.74, 0.70, 1)   -- the reference's quill is darker
    quill:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -(FRAME_E + 2), FRAME_E - 2)
    card.artQuill = quill
end

-- The update card (canonical reference): a cracked, burnt-edged parchment page, a charcoal title plank
-- with a brass rim and the crest medallion, the guild shield hung from a brass rod at the right, a red
-- wax seal with ribbon tails at the lower right and four page dots along the foot. All painted from
-- custom Media (update_*.tga); the art is placed by fractions of the card, so it follows any size. The
-- headline, copy, version tag and button are placed by the Dashboard's fillUpdate.
function Art.UpdateCard(card)
    if not Art.Active() then return end
    Art.Parchment(card, "medal_guild", "icon_home")
    -- The reference's update card is aged parchment with dark ink and a dark "View Details" button.
    local plank = card.artParchmentPlaque
    plank:SetTexture(tex("update_plank"))
    plank:ClearAllPoints()
    plank:SetPoint("TOPLEFT", card, "TOPLEFT", FRAME_E, -8)
    local medal = card.artMedalTex
    medal:SetTexture(tex("update_medal_shield"))
    medal:ClearAllPoints()
    card.artIconTex:Hide()   -- the shield medallion carries its own feather
    local hdr = card.hdr
    if hdr then
        if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
            or Art.SetSerif(hdr, 16, "", "caps") == false then
            pcall(hdr.SetFont, hdr, STANDARD_TEXT_FONT, 16, "")
        end
        hdr:SetTextColor(0.906, 0.863, 0.773)
        hdr:SetShadowOffset(1, -1); hdr:SetShadowColor(0, 0, 0, 0.85)
        hdr:SetDrawLayer("OVERLAY", 7)
    end
    local banner = card:CreateTexture(nil, "ARTWORK", nil, 1)
    banner:SetTexture(tex("update_banner"))
    local seal = card:CreateTexture(nil, "ARTWORK", nil, 2)
    seal:SetTexture(tex("update_seal"))
    local dots = {}
    for i = 0, 3 do
        local dot = card:CreateTexture(nil, "OVERLAY")
        dot:SetTexture(tex(i == 0 and "update_dot_on" or "update_dot_off"))
        dots[i] = dot
    end
    local function place(w, h)
        w, h = w or card:GetWidth() or 0, h or card:GetHeight() or 0
        if w < 2 or h < 2 then return end
        plank:SetSize(math.max(200, math.floor(w * 0.37)), math.max(26, math.floor(h * 0.145)))
        local ms = math.floor(h * 0.20)
        medal:SetSize(ms, ms)
        medal:SetPoint("LEFT", plank, "LEFT", -4, -1)
        if hdr then
            hdr:ClearAllPoints()
            hdr:SetPoint("LEFT", plank, "LEFT", math.floor(w * 0.082), 0)
        end
        -- The banner: its brass rod ends sit 10.7% in from the right edge, its top 12.5% down.
        local bs = math.floor(h * 0.71)
        banner:SetSize(bs, bs)
        banner:ClearAllPoints()
        banner:SetPoint("TOPRIGHT", card, "TOPRIGHT", -math.floor(w * 0.107 - bs * 0.025), -math.floor(h * 0.125 - bs * 0.047))
        -- The seal's disc is centred at 90% across and 70% down; its ribbon tails hang below.
        local ss = math.floor(h * 0.36)
        seal:SetSize(ss, ss)
        seal:ClearAllPoints()
        seal:SetPoint("CENTER", card, "TOPLEFT", math.floor(w * 0.90), -math.floor(h * 0.70 + ss * 0.109))
        local ds, gap = math.max(9, math.floor(h * 0.048)), math.floor(h * 0.086)
        for i = 0, 3 do
            dots[i]:SetSize(ds, ds)
            dots[i]:ClearAllPoints()
            dots[i]:SetPoint("CENTER", card, "TOPLEFT", math.floor(w * 0.5 + (i - 1.5) * gap), -math.floor(h * 0.82))
        end
    end
    place(card:GetWidth(), card:GetHeight())
    card:HookScript("OnSizeChanged", function(_, w, h) place(w, h) end)
    card.artBanner, card.artSeal = banner, seal
end

-- The Raids Open card (canonical reference): a bare gold crossed-swords icon (no medallion), the title in a
-- gold serif beside it and "View All >" in ivory on the title line at the right. The rows are drawn by the
-- Dashboard's fillCountdown from Media/raid_medal, raidglyph_* and raid_bar_*.
function Art.RaidsCard(card)
    if not Art.Active() then return end
    if card.artCardMedal then card.artCardMedal:Hide() end
    if card.artCardIcon then card.artCardIcon:Hide() end
    local ic = card:CreateTexture(nil, "OVERLAY", nil, 3)
    ic:SetTexture(tex("raid_header_swords"))
    ic:SetSize(40, 40)
    ic:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -8)
    local gameFont = GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
    local function serif(fs, size)
        if gameFont or Art.SetSerif(fs, size, "") == false then
            pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, size, "")
        end
    end
    local hdr = card.hdr
    if hdr then
        serif(hdr, 16)
        hdr:SetTextColor(0.89, 0.75, 0.50)
        hdr:SetShadowOffset(1, -1); hdr:SetShadowColor(0, 0, 0, 0.85)
        hdr:ClearAllPoints()
        hdr:SetPoint("LEFT", card, "TOPLEFT", 58, -27)
        hdr:SetPoint("RIGHT", card, "RIGHT", -210, 0)
        hdr:SetDrawLayer("OVERLAY", 7)
    end
    local arrow = card.arrow
    if arrow then
        Art.RefFont(arrow, 14)
        arrow:SetTextColor(0.906, 0.863, 0.773)
        arrow:ClearAllPoints()
        arrow:SetPoint("RIGHT", card, "TOPRIGHT", -34, -27)
        arrow:SetWidth(96); arrow:SetWordWrap(false); arrow:SetJustifyH("RIGHT")   -- "View All >" on one line
    end
end

-- The events card's pinned bounty notice, at the title's right, clear of the arrow.
function Art.Note(card)
    if not Art.Active() then return end
    local note = card:CreateTexture(nil, "OVERLAY")
    note:SetTexture(tex("bounty_note"))
    note:SetSize(40, 20)
    note:SetPoint("TOPRIGHT", card, "TOPRIGHT", -28, -10)
end

-- Any panel frame (a left-column section, say): the same surface, plank strip and nine-piece frame a
-- dashboard card wears.
function Art.Panel(f)
    navyBase(f)
    tiled(f, "BACKGROUND", 0, "navy_grain", 0.24)
    tiled(f, "BACKGROUND", 1, "leather_tile", 0.015)
    -- Left-column sections use the same navy surface as the dashboard, with gold title medallions;
    -- a full-width brown plank is not part of the approved panel treatment.
    frame9(f, FRAME_C, 8)
end

-- Buttons: the four states of the Media pack, on top of the flat backdrop. Ghost links and the game's
-- own (Forever) buttons keep their look.
local STATES = { "rest", "hover", "pressed", "disabled" }
local function showButton(btn, state)
    if not btn.art then return end
    -- A primary button keeps its flat gold fill: the dark button art left its dark label unreadable.
    local on = Art.Active() and btn.variant ~= "ghost" and btn.variant ~= "primary" and not btn.__forever
    for _, k in ipairs(STATES) do btn.art[k]:SetShown(on and k == state) end
end

function Art.Button(btn)
    if not Art.Active() or btn.art then return end
    btn.art = {}
    for _, k in ipairs(STATES) do
        local t = btn:CreateTexture(nil, "BORDER")
        t:SetTexture(tex("button_" .. k))
        t:SetAllPoints(btn)
        t:Hide()
        btn.art[k] = t
    end
    showButton(btn, btn:IsEnabled() and "rest" or "disabled")
end

-- Every button state change repaints the art (the flat backdrop still paints underneath).
local origState = UI._ButtonState
function UI:_ButtonState(btn, state)
    origState(self, btn, state)
    if btn.art then showButton(btn, state) end
end

-- Progress bars: the well behind, and the fill texture (its colour still follows the ramp).
function Art.DecorateBar(frame)
    if not Art.Active() or frame.artWell then return end
    local well = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    well:SetTexture(tex("bar_well"))
    well:SetAllPoints(frame)
    frame.artWell = well
    frame:SetBackdropColor(0, 0, 0, 0)
    frame:SetBackdropBorderColor(0, 0, 0, 0)
    frame.bar:SetTexture(tex("bar_fill"))
end

-- Tabs: the rest and active art, a feature icon when it has one. The gold rule stays for the flat look.
function Art.DecorateTab(tab, icon, sub)
    if not Art.Active() or tab.artRest then return end
    tab:SetHeight(sub and 28 or 42)
    local fontSize = sub and 13 or 14
    if tab.label then
        -- Keep navigation labels visibly above the layered tab artwork. The old
        -- label inherited a low-contrast theme colour and could disappear against
        -- the stone texture on inactive tabs. Explicit height/layer also prevents
        -- the label from collapsing after its anchors are changed below.
        -- Canonical reference: the nav labels are a warm serif (Friz Quadrata), not the mono caption face.
        -- The reference's nav labels are a light humanist sans.
        Art.RefFont(tab.label, fontSize)
        tab.label:SetDrawLayer("OVERLAY", 7)
        tab.label:SetHeight(22)
        tab.label:SetWordWrap(false)
        if tab.label.SetNonSpaceWrap then tab.label:SetNonSpaceWrap(false) end
        tab.label:SetAlpha(1)
        tab.label:SetShadowColor(0, 0, 0, 0.95)
        tab.label:SetShadowOffset(1, -1)
    end
    -- Resting tabs are flat segments of the nav strip, parted by a thin brass divider; the open tab
    -- is the gold-bronze plate with a brass border (the reference's "Now").
    tab.artRest = tab:CreateTexture(nil, "BACKGROUND", nil, 1)
    tab.artRest:SetTexture(WHITE)
    tab.artRest:SetVertexColor(0.30, 0.34, 0.42, 0.55)
    if sub then
        -- A sub-tab is a button: a dark plate with a brass edge, as the tray the main tabs sit in, so it
        -- reads as one even at rest. The open one takes the gold plate below.
        tab.artRest:SetVertexColor(0.016, 0.040, 0.075, 0.92)
        tab.artRest:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, 0)
        tab.artRest:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
        tab.artRestEdge = {}
        for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", "H" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "H" }, { "TOPLEFT", "BOTTOMLEFT", "V" }, { "TOPRIGHT", "BOTTOMRIGHT", "V" } }) do
            local l = tab:CreateTexture(nil, "BACKGROUND", nil, 2)
            l:SetTexture(WHITE); l:SetVertexColor(0.78, 0.60, 0.33, 0.55)
            l:SetPoint(side[1]); l:SetPoint(side[2])
            if side[3] == "H" then l:SetHeight(1) else l:SetWidth(1) end
            tab.artRestEdge[#tab.artRestEdge + 1] = l
        end
    else
        tab.artRest:SetWidth(1)
        tab.artRest:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 0, -9)
        tab.artRest:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 9)
    end
    tab.artActive = tab:CreateTexture(nil, "BACKGROUND", nil, 2)
    -- The reference's open tab: a warm brown-to-gold plate with a bronze edge and a notch at its foot.
    tab.artActive:SetTexture(tex("nav_tab_warm"))
    tab.artActive:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, 1)
    tab.artActive:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, -3)
    tab.artActiveRule = tab:CreateTexture(nil, "BACKGROUND", nil, 3)
    tab.artActiveRule:SetTexture("Interface\\Buttons\\WHITE8X8")
    tab.artActiveRule:SetVertexColor(0.85, 0.66, 0.36, 1)
    tab.artActiveRule:SetHeight(2)
    tab.artActiveRule:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 0, 0)
    tab.artActiveRule:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
    tab.artActiveRule:Hide()
    -- The open tab's gold-bordered plate (the reference's "Now" box).
    tab.artActiveBox = CreateFrame("Frame", nil, tab)
    tab.artActiveBox:SetPoint("TOPLEFT", tab, "TOPLEFT", 1, -3)
    tab.artActiveBox:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -1, 3)
    -- The open tab's thin gold box, as the reference's "Now".
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", "H" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "H" }, { "TOPLEFT", "BOTTOMLEFT", "V" }, { "TOPRIGHT", "BOTTOMRIGHT", "V" } }) do
        local l = tab.artActiveBox:CreateTexture(nil, "OVERLAY")
        l:SetTexture(WHITE); l:SetVertexColor(0.90, 0.70, 0.38, 1)
        l:SetPoint(side[1]); l:SetPoint(side[2])
        if side[3] == "H" then l:SetHeight(1) else l:SetWidth(1) end
    end
    tab.artActiveBox:Hide()
    if icon then
        local ic = tab:CreateTexture(nil, "OVERLAY")
        ic:SetTexture(icon)
        -- One gold line-art set, as the reference's nav: the icons in the same warm gold.
        if ic.SetDesaturated then ic:SetDesaturated(true) end
        ic:SetVertexColor(0.95, 0.78, 0.46)
        ic:SetSize(sub and 16 or 20, sub and 16 or 20)
        -- 1.51.30: tighter, so seventeen tabs fit the bar.
        ic:SetPoint("LEFT", tab, "LEFT", sub and 8 or 9, 0)
        tab.artIcon = ic
        tab.label:ClearAllPoints()
        tab.label:SetPoint("LEFT", tab, "LEFT", sub and 28 or 33, 0)
        tab.label:SetPoint("RIGHT", tab, "RIGHT", sub and -8 or -5, 0)
        tab.label:SetJustifyH("LEFT")
    end
    local function paintLabel(self, active)
        if not Art.Active() or not self.label then return end
        Art.RefFont(self.label, self.navFontSize or fontSize)   -- the bar shrinks it so every tab fits
        self.label:Show()
        self.label:SetAlpha(1)
        self.label:SetDrawLayer("OVERLAY", 7)
        if active then
            self.label:SetTextColor(0.98, 0.82, 0.50, 1)
        else
            self.label:SetTextColor(0.86, 0.85, 0.82, 1)
        end
    end
    local orig = tab.SetActive
    tab.SetActive = function(self, active)
        orig(self, active)
        local on = Art.Active()
        self.artRest:SetShown(on and not active)
        if self.artRestEdge then for _, l in ipairs(self.artRestEdge) do l:SetShown(on and not active) end end
        self.artActive:SetShown(on and active and true or false)
        if self.artActiveRule then self.artActiveRule:SetShown(on and active and true or false) end
        if self.artActiveBox then self.artActiveBox:SetShown(on and active and true or false) end
        if self.artIcon then self.artIcon:SetAlpha(active and 1 or 0.92) end
        paintLabel(self, active)
    end
    -- Helpers paints hover colours after this decorator is installed. Reassert
    -- the Outlaw label treatment after those handlers so inactive names remain legible.
    local function edge(self, a)
        if self.artRestEdge then for _, l in ipairs(self.artRestEdge) do l:SetVertexColor(0.90, 0.70, 0.38, a) end end
    end
    tab:HookScript("OnEnter", function(self) paintLabel(self, self.isActive); edge(self, 1) end)
    tab:HookScript("OnLeave", function(self) paintLabel(self, self.isActive); edge(self, 0.55) end)
    tab:SetActive(tab.isActive and true or false)
end


-- The three Guild Pulse figures: large brass medallion, feature emblem and readable value.
function Art.MetricChip(chip, medalName, iconName)
    if not Art.Active() or not chip or chip.artMedal then return end
    local medal = chip:CreateTexture(nil, "ARTWORK")
    medal:SetTexture(tex(medalName or "medal_guild"))
    chip:SetHeight(60)
    local medalW = medalName == "header_crest" and 62 or 54
    medal:SetSize(medalW, 54)
    medal:SetPoint("TOPLEFT", chip, "TOPLEFT", 1, -1)
    if iconName then
        local icon = chip:CreateTexture(nil, "OVERLAY")
        icon:SetTexture(tex(iconName))
        icon:SetSize(28, 28)
        icon:SetPoint("CENTER", medal, "CENTER", 0, 0)
    end
    chip.rule:Hide()
    chip.value:ClearAllPoints()
    local valueX = medalW + 8
    chip.value:SetPoint("TOPLEFT", chip, "TOPLEFT", valueX, -1)
    if Art.SetSerif(chip.value, 34, "") == false then pcall(GuildOS.ApplyFont, GuildOS, chip.value, 36, "metricValue") end
    chip.value:SetTextColor(0.96, 0.94, 0.90)
    chip.label:ClearAllPoints()
    chip.label:SetPoint("TOPLEFT", chip.value, "BOTTOMLEFT", 0, -1)
    chip.label:SetWidth(math.max(1, (chip:GetWidth() or 70) - valueX))
    Art.RefFont(chip.label, 15)
    chip.label:SetTextColor(0.82, 0.82, 0.80)
    chip.artMedal = medal
end

-- The status jewels (Needs me rows): urgent is the error jewel, the rest the warning one.
function Art.StatusTexture(urgent)
    return tex(urgent and "status_error" or "status_warn")
end

-- The guild's plank banner, behind the identity at the top of the Now column.
function Art.Plank()
    return tex("plank_banner")
end

-- The window's title bar: the plank banner behind the wordmark, on the outlaw theme.
-- A texture showing the part of the window backdrop that lies under `t` (already anchored), so a band
-- drawn over its own opaque fills still shows the tavern behind it, lined up with the rest of the window.
function Art.BackdropSlice(t, owner)
    if not t then return end
    t:SetTexture(tex("bg_window"))
    local function fit()
        local win = Art._bgWin or (owner and owner:GetParent())
        if not win then return end
        local wl, wt, ww, wh = win:GetLeft(), win:GetTop(), win:GetWidth(), win:GetHeight()
        local l, r, tp, b = t:GetLeft(), t:GetRight(), t:GetTop(), t:GetBottom()
        if not (wl and wt and ww and wh and l and r and tp and b) or ww < 1 or wh < 1 then return end
        local function c(v) return math.max(0, math.min(1, v)) end
        t:SetTexCoord(c((l - wl) / ww), c((r - wl) / ww), c((wt - tp) / wh), c((wt - b) / wh))
    end
    fit()
    if owner then
        owner:HookScript("OnSizeChanged", fit)
        owner:HookScript("OnShow", fit)
        if GuildOS.Compat and GuildOS.Compat.After then GuildOS.Compat.After(0, fit); GuildOS.Compat.After(1, fit) end
    end
    if Art._bgWin then Art._bgWin:HookScript("OnSizeChanged", fit) end
    return t
end

function Art.TitleBar(bar)
    if not Art.Active() or bar.artPlank then return end
    -- Blue-black cloth/stone is the dominant header surface; leather is only a faint warmth.
    navyBase(bar)
    -- Style:Paint creates its titlebar fill on BACKGROUND sublevel 0. The generic navyBase
    -- undercoat is intentionally below that fill, so it cannot recolour the titlebar by itself.
    -- This explicit overlay sits above the style fill and gives the Outlaw header the same
    -- midnight-blue foundation as the dashboard cards.
    local headerBase = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    headerBase:SetTexture(WHITE)
    headerBase:SetAllPoints(bar)
    -- The reference's header is a deeper navy than the cards.
    headerBase:SetVertexColor(NAVY[1] * 0.62, NAVY[2] * 0.62, NAVY[3] * 0.62, 1)
    -- A gold rule along the header's foot, as in the reference.
    local headRule = bar:CreateTexture(nil, "OVERLAY", nil, 2)
    headRule:SetTexture(WHITE)
    headRule:SetVertexColor(0.85, 0.66, 0.36, 0.9)
    headRule:SetHeight(2)
    headRule:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    headRule:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    headRule:Hide()   -- the reference has no rule here: the nav tray's bronze rail draws the line
    local grain = tiled(bar, "BACKGROUND", 2, "navy_grain", 0.34)
    local leather = tiled(bar, "BACKGROUND", 3, "leather_tile", 0.015)
    local lower = bar:CreateTexture(nil, "BACKGROUND", nil, 4)
    lower:SetTexture(tex("plank_banner"))
    lower:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    lower:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    lower:SetHeight(9)
    lower:SetAlpha(0.48)
    -- The reference's header shows the tavern through it: its slice of the window backdrop, over the fills.
    local see = bar:CreateTexture(nil, "BACKGROUND", nil, 6)
    see:SetAllPoints(bar)
    Art.BackdropSlice(see, bar)
    see:SetAlpha(0.22)   -- the reference's header is a smooth dark navy: only a hint of the tavern behind it
    local candle = bar:CreateTexture(nil, "ARTWORK", nil, 4)
    candle:SetTexture(tex("candle_header"))
    candle:SetSize(44, 60)
    local function placeCandle(w)
        if bar.candleWide then return end   -- the wide header places it by the pill (UI/Window.lua)
        candle:ClearAllPoints()
        candle:SetPoint("TOPLEFT", bar, "TOPLEFT", math.floor((w or bar:GetWidth() or 1) * 0.56), -1)   -- in the free gap, clear of the event and sync controls
    end
    placeCandle(bar:GetWidth())
    bar:HookScript("OnSizeChanged", function(_, w) placeCandle(w) end)
    bar.artPlank, bar.artHeaderBase, bar.artGrain, bar.artLeather, bar.artCandle = lower, headerBase, grain, leather, candle
    bar.placeCandle = placeCandle
end

-- The ink for text on parchment: the leather dark of the Outlaw palette.
function Art.Ink()
    return GuildOS.Style.OUTLAW.leather
end

-- ---------------------------------------------------------------------------------------------------
-- Events and Guild Chat (canonical reference). Shared helpers: the reference's sans face, a bare gold
-- header icon, a rounded nine-slice panel and the chat's tab skin. Visual only.
-- ---------------------------------------------------------------------------------------------------
local PLEX = "Interface\\AddOns\\OutlawOS\\Media\\Fonts\\IBMPlexSans-Medium.ttf"
-- The reference's serifs (OFL, Media/Fonts): Cinzel capitals for the wordmark and headings,
-- EB Garamond for names, numbers and event text. A face that fails to load falls back to the game's serif.
local FONTDIR = "Interface\\AddOns\\OutlawOS\\Media\\Fonts\\"
Art._fontRegs = setmetatable({}, { __mode = "k" })   -- font strings set through SetSerif / RefFont
Art.FONTS = { caps = FONTDIR .. "Cinzel-SemiBold.ttf", capsBold = FONTDIR .. "Cinzel-Bold.ttf",
    serif = FONTDIR .. "EBGaramond-Medium.ttf", serifBold = FONTDIR .. "EBGaramond-SemiBold.ttf",
    italic = FONTDIR .. "EBGaramond-MediumItalic.ttf" }
function Art.SetSerif(fs, size, flags, kind)
    if not fs then return true end
    flags = flags or ""
    if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game") then
        pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, size, flags); return true
    end
    local ok, res = pcall(fs.SetFont, fs, Art.FONTS[kind or "serif"] or Art.FONTS.serif, size, flags)
    if not ok or res == false or not fs:GetFont() then
        pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, flags)
    end
    Art._fontRegs[fs] = { size, flags, kind or "serif" }
    return true
end
function Art.RefFont(fs, size)
    if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
        or fs:SetFont(PLEX, size, "") == false then
        pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, size, "")
    end
    -- A face that fails to load without reporting it leaves the label blank (the chat's Send button did):
    -- fall back to the game's face so the text always draws.
    if not fs:GetFont() then pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, size, "") end
    Art._fontRegs[fs] = { size, "", "plex" }
end

-- A font file a fresh session has not loaded yet can draw nothing the first time it is set, and the text
-- stays blank (the nav labels and card titles did after a restart). The faces are loaded at once here, and
-- every font set through these helpers is set again once the game has settled, with its text redrawn.
do
    local pre = CreateFrame("Frame")
    pre:Hide()
    local faces = { PLEX }
    for _, path in pairs(Art.FONTS) do faces[#faces + 1] = path end
    for i, path in ipairs(faces) do
        local f = pre:CreateFontString(nil, "OVERLAY")
        pcall(f.SetFont, f, path, 14, "")
        f:SetText("Outlaws " .. i)
    end
end
-- The About and Movies pages close on "Together, we are the Outlaws." in the footer's place (their mockups):
-- while one is open the window's footer plate becomes that banner, and goes back when it closes.
function Art.FooterBanner(on)
    local w = Art._bgWin
    if not (Art.Active() and w and w.ekoMotto) then return end
    local plate, motto = w.ekoPlate, w.ekoMotto
    if on then
        if plate then plate:SetTexture(tex("about_banner")); plate:SetSize(620, 46) end
        Art.SetSerif(motto, 19, "", "italic")
        motto:SetText("\226\128\148  Together, we are the Outlaws.  \226\128\148")
    else
        if plate then plate:SetTexture(tex("footer_plate")); plate:SetSize(520, 34) end
        Art.SetSerif(motto, 16, "", "serif")
        motto:SetText("Free by choice, bound by bond.")
    end
    for _, t in ipairs(w.ekoScrolls or {}) do t:SetShown(not on) end
end
function Art.FooterBannerFor(panel)
    if not panel or panel.artFooterHooked then return end
    panel.artFooterHooked = true
    panel:HookScript("OnShow", function() Art.FooterBanner(true) end)
    panel:HookScript("OnHide", function() Art.FooterBanner(false) end)
    if panel:IsVisible() then Art.FooterBanner(true) end
end

function Art.ReapplyFonts()
    for fs, r in pairs(Art._fontRegs) do
        if fs.SetFont then
            local path = r[3] == "plex" and PLEX or Art.FONTS[r[3]] or Art.FONTS.serif
            local blocked = GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
            if not blocked then
                local ok, res = pcall(fs.SetFont, fs, path, r[1], r[2])
                if ok and res ~= false then
                    local t = fs:GetText()
                    if t then fs:SetText(""); fs:SetText(t) end
                end
            end
        end
    end
end
-- Every font string in the window, whoever set it: its own face set again and its text redrawn. A label
-- that came up blank in a fresh session (a nav tab, a hub tab) draws once its face has loaded.
function Art.RedrawAllText(root)
    root = root or Art._bgWin
    if not root then return end
    local function walk(f, depth)
        if depth > 40 then return end
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetObjectType and r:GetObjectType() == "FontString" then
                local face, size, flags = r:GetFont()
                if face and size and size > 0 then
                    pcall(r.SetFont, r, face, size, flags or "")
                    local t = r:GetText()
                    if t and t ~= "" then r:SetText(""); r:SetText(t) end
                end
            end
        end
        for _, c in ipairs({ f:GetChildren() }) do walk(c, depth + 1) end
    end
    pcall(walk, root, 0)
    -- Widths measured before the faces loaded (nav tabs, the header) are measured again, or a tab keeps the
    -- narrow width its fallback font gave it and shows "The Led..." until the next tab switch.
    for fr, fn in pairs(Art._relayouts) do
        if fr.IsShown and fr:IsShown() then pcall(fn, fr) end
    end
end
Art._relayouts = Art._relayouts or setmetatable({}, { __mode = "k" })
function Art.OnFontsRedrawn(frame, fn)
    if frame and fn then Art._relayouts[frame] = fn end
end
function Art.HookWindowRedraw(win)
    if not win or win.artRedrawHooked then return end
    win.artRedrawHooked = true
    win:HookScript("OnShow", function()
        if not (C_Timer and C_Timer.After) then return end
        for _, d in ipairs({ 0.2, 1.5, 4 }) do
            C_Timer.After(d, function() if Art.Active() and win:IsShown() then Art.ReapplyFonts(); Art.RedrawAllText(win) end end)
        end
    end)
end
do
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_ENTERING_WORLD")
    w:SetScript("OnEvent", function()
        if not (C_Timer and C_Timer.After) then return end
        for _, d in ipairs({ 1, 3, 8 }) do
            C_Timer.After(d, function() if Art.Active() then GuildOS:SafeCall(Art.ReapplyFonts); GuildOS:SafeCall(Art.RedrawAllText) end end)
        end
    end)
end

-- A card header as the reference draws Raids Open, Events and Guild Chat: a bare gold icon (no medallion), the
-- title in a gold serif beside it, and (when the card has one) "View All >" in ivory at the right.
-- opts: x, y (the icon's centre line), right (room kept for the title's right edge), arrow (false hides it).
function Art.BareHeader(card, iconName, size, opts)
    if not Art.Active() then return end
    opts = opts or {}
    local x, y = opts.x or 14, opts.y or -24
    if card.artCardMedal then card.artCardMedal:Hide() end
    if card.artCardIcon then card.artCardIcon:Hide() end
    local ic = card:CreateTexture(nil, "OVERLAY", nil, 3)
    ic:SetTexture(tex(iconName))
    ic:SetSize(size, size)
    ic:SetPoint("LEFT", card, "TOPLEFT", x, y)
    local function serif(fs, sz)
        if GuildOS.GameFontOnly or (type(GuildOSDB) == "table" and GuildOSDB.font == "game")
            or Art.SetSerif(fs, sz, "") == false then
            pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, sz, "")
        end
    end
    local hdr = card.hdr
    if hdr then
        serif(hdr, 16)
        hdr:SetTextColor(0.89, 0.75, 0.50)
        hdr:SetShadowOffset(1, -1); hdr:SetShadowColor(0, 0, 0, 0.85)
        hdr:ClearAllPoints()
        hdr:SetPoint("LEFT", card, "TOPLEFT", x + size + 8, y)
        hdr:SetPoint("RIGHT", card, "RIGHT", -(opts.right or 110), 0)
        hdr:SetDrawLayer("OVERLAY", 7)
    end
    local arrow = card.arrow
    if arrow then
        if opts.arrow == false then
            arrow:Hide()
        else
            Art.RefFont(arrow, 14)
            arrow:SetTextColor(0.906, 0.863, 0.773)
            arrow:ClearAllPoints()
            arrow:SetPoint("RIGHT", card, "TOPRIGHT", -28, y)
            arrow:SetWidth(96); arrow:SetWordWrap(false); arrow:SetJustifyH("RIGHT")
        end
    end
    card.artBareIcon = ic
end

-- A rounded panel from a 32px nine-slice texture (corner `c` px). Returns the frame; the caller places it.
function Art.Slice9(parent, name, corner, layer, sub)
    local f = CreateFrame("Frame", nil, parent)
    local c, tc = corner or 8, (corner or 8) / 32
    local t = tex(name)
    local function mk()
        local x = f:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        x:SetTexture(t)
        return x
    end
    local TL, TR, BL, BR, T, B, Lf, Rt, M = mk(), mk(), mk(), mk(), mk(), mk(), mk(), mk(), mk()
    TL:SetPoint("TOPLEFT");         TL:SetSize(c, c); TL:SetTexCoord(0, tc, 0, tc)
    TR:SetPoint("TOPRIGHT");        TR:SetSize(c, c); TR:SetTexCoord(1 - tc, 1, 0, tc)
    BL:SetPoint("BOTTOMLEFT");      BL:SetSize(c, c); BL:SetTexCoord(0, tc, 1 - tc, 1)
    BR:SetPoint("BOTTOMRIGHT");     BR:SetSize(c, c); BR:SetTexCoord(1 - tc, 1, 1 - tc, 1)
    T:SetPoint("TOPLEFT", TL, "TOPRIGHT");       T:SetPoint("BOTTOMRIGHT", TR, "BOTTOMLEFT");   T:SetTexCoord(tc, 1 - tc, 0, tc)
    B:SetPoint("TOPLEFT", BL, "TOPRIGHT");       B:SetPoint("BOTTOMRIGHT", BR, "BOTTOMLEFT");   B:SetTexCoord(tc, 1 - tc, 1 - tc, 1)
    Lf:SetPoint("TOPLEFT", TL, "BOTTOMLEFT");    Lf:SetPoint("BOTTOMRIGHT", BL, "TOPRIGHT");    Lf:SetTexCoord(0, tc, tc, 1 - tc)
    Rt:SetPoint("TOPLEFT", TR, "BOTTOMLEFT");    Rt:SetPoint("BOTTOMRIGHT", BR, "TOPRIGHT");    Rt:SetTexCoord(1 - tc, 1, tc, 1 - tc)
    M:SetPoint("TOPLEFT", TL, "BOTTOMRIGHT");    M:SetPoint("BOTTOMRIGHT", BR, "TOPLEFT");      M:SetTexCoord(tc, 1 - tc, tc, 1 - tc)
    return f
end

-- A chat channel tab in the reference's look: a dark rounded tab, the open one lit with a gold rule under
-- it. Only the Now card's chat calls this; the nav tabs and every other sub-tab keep their art.
function Art.ChatTab(tab, iconName)
    if not Art.Active() or tab.artChat then return end
    tab.artChat = true
    if iconName then
        local ic = tab:CreateTexture(nil, "OVERLAY")
        ic:SetTexture(tex(iconName))
        ic:SetSize(14, 14)
        ic:SetPoint("LEFT", tab, "LEFT", 8, 0)
        tab.artChatIcon = ic
    end
    tab.__styleTab = nil
    for _, t in pairs(tab.__three or {}) do t:Hide() end
    if tab.artRest then tab.artRest:SetAlpha(0) end
    if tab.artActive then tab.artActive:SetAlpha(0) end
    tab.chatRest = tab:CreateTexture(nil, "BACKGROUND", nil, 3)
    tab.chatRest:SetTexture(tex("chat_tab_rest")); tab.chatRest:SetAllPoints(tab)
    tab.chatActive = tab:CreateTexture(nil, "BACKGROUND", nil, 4)
    tab.chatActive:SetTexture(tex("chat_tab_active")); tab.chatActive:SetAllPoints(tab)
    tab.chatRest:SetAlpha(0); tab.chatActive:Hide()   -- plain text tabs: only the gold underline marks the open one
    -- The open chat tab carries a gold underline, as in the reference.
    tab.chatRule = tab:CreateTexture(nil, "OVERLAY", nil, 2)
    tab.chatRule:SetTexture("Interface\\Buttons\\WHITE8X8")
    tab.chatRule:SetVertexColor(0.85, 0.66, 0.36, 1)
    tab.chatRule:SetHeight(2)
    tab.chatRule:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 4, 0)
    tab.chatRule:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, 0)
    if tab.label then
        Art.RefFont(tab.label, 12)
        tab.label:SetHeight(18)
        if iconName then
            tab.label:ClearAllPoints()
            tab.label:SetPoint("LEFT", tab, "LEFT", 28, 0)
            tab.label:SetPoint("RIGHT", tab, "RIGHT", -6, 0)
        end
    end
    local function paint(self)
        local on = self.isActive and true or false
        self.chatRest:SetShown(not on)
        self.chatActive:Hide()
        if self.chatRule then self.chatRule:SetShown(on) end
        if self.label then
            if on then self.label:SetTextColor(0.95, 0.89, 0.74, 1)
            else self.label:SetTextColor(0.62, 0.66, 0.72, 1) end
        end
    end
    local orig = tab.SetActive
    tab.SetActive = function(self, active)
        orig(self, active)
        paint(self)
    end
    tab:HookScript("OnEnter", paint)
    tab:HookScript("OnLeave", paint)
    paint(tab)
end

Art.Tex = tex


-- The Tavern's filigree frame on a navy ground, as a frame of its own under `parent`'s other children
-- (the Ledger and the Crafts tab use it too). `c` is the corner size.
function Art.Ornate(parent, c)
    c = c or 28
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(math.max(0, parent:GetFrameLevel()))
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetPoint("TOPLEFT", 3, -3); bg:SetPoint("BOTTOMRIGHT", -3, 3)
    if bg.SetGradient and CreateColor then
        pcall(bg.SetGradient, bg, "VERTICAL", CreateColor(0.01, 0.04, 0.07, 0.95), CreateColor(0.03, 0.08, 0.13, 0.95))
    else bg:SetVertexColor(0.02, 0.06, 0.10, 0.95) end
    f.bg = bg
    local e = math.max(5, math.floor(c * 0.22))
    local function t(name) local x = f:CreateTexture(nil, "BORDER"); x:SetTexture(tex(name)); return x end
    local tl = t("tv_fr_tl"); tl:SetSize(c, c); tl:SetPoint("TOPLEFT")
    local tr = t("tv_fr_tr"); tr:SetSize(c, c); tr:SetPoint("TOPRIGHT")
    local bl = t("tv_fr_bl"); bl:SetSize(c, c); bl:SetPoint("BOTTOMLEFT")
    local br = t("tv_fr_br"); br:SetSize(c, c); br:SetPoint("BOTTOMRIGHT")
    local tt = t("tv_fr_t"); tt:SetHeight(e); tt:SetPoint("TOPLEFT", tl, "TOPRIGHT"); tt:SetPoint("TOPRIGHT", tr, "TOPLEFT")
    local bb = t("tv_fr_b"); bb:SetHeight(e); bb:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT"); bb:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local ll = t("tv_fr_l"); ll:SetWidth(e); ll:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); ll:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
    local rr = t("tv_fr_r"); rr:SetWidth(e); rr:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT"); rr:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    return f
end

-- A button the shared UI made, worn on one of the cut faces: its click and its label stay its own.
function Art.Face(b, name, size, labelCol)
    if not b then return end
    pcall(function() b:SetBackdropColor(0, 0, 0, 0); b:SetBackdropBorderColor(0, 0, 0, 0) end)
    if not b.artFace then
        local f = b:CreateTexture(nil, "ARTWORK", nil, 6); f:SetAllPoints(); b.artFace = f
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture("Interface\\Buttons\\WHITE8x8"); hl:SetVertexColor(1, 0.95, 0.8, 0.08)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        local function clear(self) pcall(function() self:SetBackdropColor(0, 0, 0, 0); self:SetBackdropBorderColor(0, 0, 0, 0) end) end
        b:HookScript("OnEnter", clear); b:HookScript("OnLeave", clear)
    end
    b.artFace:SetTexture(tex(name))
    local lb = b.label or b.text or (b.GetFontString and b:GetFontString())
    if lb then
        Art.RefFont(lb, size or 15)
        local c = labelCol or { 0.98, 0.94, 0.85 }
        lb:SetTextColor(c[1], c[2], c[3]); lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 0.9)
        if lb.SetDrawLayer then lb:SetDrawLayer("OVERLAY", 7) end
    end
    return b.artFace
end
