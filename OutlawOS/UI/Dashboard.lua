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
local PAD        = 12    -- inside a card (the sketch's .card)
local HDR_H      = 12    -- a card's title line (Mono 10)
local STACK      = 8     -- between a card's blocks
local BODY_TOP   = PAD + HDR_H + STACK
local CARD_H     = 164   -- a card under the column: the height it has in the default 1000x620 window
local CARD_MIN_H = 150   -- beside the column, never shorter: the tab scrolls instead
local CARD_MIN_W = 240   -- two side by side only while each keeps this, or the RSVP buttons wrap
local SETUP_H    = 150
local SIGN_H     = 98    -- the "sign up for raids" banner above the grid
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
    local fs = UI:CreateText(body, s, 12, col.r, col.g, col.b)
    if role then GuildOS:ApplyFont(fs, nil, role) end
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
    local f = CreateFrame("Frame", nil, panel)
    f:SetAllPoints(panel)

    -- A card opens its tab, and the sub-tab when it names one.
    local function goTab(tabKey, subKey) UI:OpenWindow(tabKey, subKey) end

    -- Card = a `panel` surface with a Mono title + a body frame + click-through. A card whose body
    -- takes clicks itself (the chat: a link, the box) opens its tab from the arrow alone.
    local function makeCard(title, tabKey, subKey, arrowOnly)
        local card = UI:CreatePanel(f, nil, (f:GetFrameLevel() or 1) + 1)
        card:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
        local hdr = UI:CreateHeaderText(card, title)
        hdr:SetPoint("TOPLEFT", PAD, -PAD)
        -- One line, short of the arrow: a long translation cuts, never runs into it (#148).
        hdr:SetPoint("RIGHT", card, "RIGHT", -(PAD + 16), 0)
        hdr:SetWordWrap(false)
        hdr:SetJustifyH("LEFT")
        card.hdr = hdr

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

    local cNext     = makeCard(L["NEXT EVENT"],      "guild",       "calendar")
    local cReady    = makeCard(L["YOUR READINESS"],  "raids")
    local cPulse    = makeCard(L["GUILD PULSE"],     "roster")
    local cRecruit  = makeCard(L["RECRUITMENT"],     "recruitment")
    -- EKO patch: this week's Location of the Week and your bounty board, in Recruitment's place.
    local cEvents   = makeCard("EVENTS",             "guild",       "raffle")
    local cLoot     = makeCard("THE OUTLAW GAZETTE")
    -- The guild's chat (#126), where "Guild activity" repeated the Activity column beside it.
    local cChat     = makeCard(L["GUILD CHAT"],      "guild",       "chat", true)
    local chatRefresh = GuildOS:CreateGuildChatFeed(cChat.body)
    -- The guild's setup, for its GM and officers (issue #217), over the grid while due. WoW: Forever only.
    local cSetup = GuildOS.Activation and makeCard(L["SET UP GUILD OS FOR YOUR GUILD"]) or nil
    if cSetup then cSetup:Hide() end   -- frames are born shown: only Layout decides it is due
    local grid = { cNext, cReady, cPulse, cEvents, cRecruit, cLoot, cChat }
    -- A full-width banner above the grid: the cores, where the player stands, one button to the sign-up window.
    local cSign = makeCard("SIGN UP FOR RAIDS")
    local function fillSign(card)
        clearBody(card.body)
        local CM = GuildOS.CoreManager
        local names = CM and CM.GetSortedNames and CM:GetSortedNames() or {}
        local key = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
        local w = card.innerW
        local btnW = 190
        local line1, line2, col = "", "", C.textSoft
        if #names == 0 then
            line1 = "No raid cores yet."
            line2 = "Raid leaders set them up under Raids > Cores. Open sign-ups to ask for a place once one exists."
        else
            local inCount, pend, open = 0, 0, 0
            local shown = {}
            for _, n in ipairs(names) do
                local st = CM:SignupState(n, key) or {}
                if st.member then inCount = inCount + 1 elseif st.pending then pend = pend + 1 end
                if not st.full then open = open + 1 end
                shown[#shown + 1] = n
            end
            line1 = string.format("%d core%s open for sign-ups: %s", #names, #names == 1 and "" or "s", table.concat(shown, ", "))
            if inCount > 0 then line2, col = string.format("You are on %d core%s.", inCount, inCount == 1 and "" or "s"), C.ok
            elseif pend > 0 then line2 = string.format("Your request is sent (%d). A raid leader will answer it.", pend)
            else line2 = "You are not signed up yet. Pick a core and ask for a place." end
        end
        local fs1 = text(card.body, line1, 0, 2, w - btnW - 12, C.text, nil, true)
        local h1 = math.max(16, math.ceil(fs1:GetStringHeight() or 16))
        text(card.body, line2, 0, 2 + h1 + 6, w - btnW - 12, col, nil, true)
        local b = UI:CreateButton(card.body, "Sign up for raids", btnW, 30)
        if UI.SetButtonVariant then UI:SetButtonVariant(b, "primary") end
        b:SetPoint("TOPRIGHT", card.body, "TOPRIGHT", 0, 0)
        b:SetScript("OnClick", function() GuildOS:ShowCoreSignupFrame() end)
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
        for i = 1, GetNumGuildMembers() or 0 do
            local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
            if isOnline and name then
                local key = GuildOS:GetPlayerKey(shortName(name), GetRealmName())
                if not (e.rsvps and e.rsvps[key]) then n = n + 1 end
            end
        end
        return n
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
        local H = card.innerH or 150
        local web = cal:IsWebEvent(e)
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
        -- Who hosts it, and where to meet.
        local lead = (e.lead and e.lead ~= "" and e.lead) or e.author
        if lead and fits(y, ROW) then
            local hosted = L["Hosted by"] .. " " .. safe(shortName(lead), 32)
            if e.coHost and e.coHost ~= "" then hosted = hosted .. " + " .. safe(shortName(e.coHost), 32) end
            text(body, truncate(hosted, 44), 0, y, colW, C.textSoft, "caption")
            y = y + ROW
        end
        if e.location and e.location ~= "" and fits(y, ROW) then
            text(body, truncate(L["Meet at"] .. ": " .. safe(e.location, 48), 46), 0, y, colW, C.textSoft, "caption")
            y = y + ROW
        end
        -- Your answer in words, so it reads without looking at the buttons.
        local mine = cal:MyRsvp(e)
        if fits(y, ROW) then
            local line, col
            if web then line, col = nil, nil
            elseif not mine then line, col = L["You have not answered yet."], C.warn
            elseif mine.status == "yes" then line, col = L["You: going"] .. (mine.role and (" · " .. (ROLE_NAME[mine.role] or mine.role)) or ""), C.ok
            elseif mine.status == "tentative" then line, col = L["You: tentative"], C.textSoft
            elseif mine.status == "wait" then line, col = L["You: on standby"], C.warn
            else line, col = L["You: absent"], C.textSoft end
            if line then text(body, line, 0, y, colW, col, "caption"); y = y + ROW end
        end
        -- Roles against the spots the event asks for: a bar each when it names spots, else the plain counts.
        local leftEnd = y
        local slots = e.slots
        if fits(y + 4, 3 * ROW) and not web then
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
        elseif not web and fits(y, ROW) then
            text(body, string.format("%dT %dH %dD", comp.roles.TANK, comp.roles.HEALER, comp.roles.DPS), 0, y, colW, C.textSoft, "tableNum")
            leftEnd = y + ROW
        end

        ---------------- right column ----------------
        local ry = 0
        local rcol = two and rx or 0
        if not two then ry = leftEnd + 4 end
        local going, maybe = {}, {}
        for _, r in pairs(web and cal:WebSignups(e) or e.rsvps or {}) do
            if r.status == "yes" then going[#going + 1] = r elseif r.status == "tentative" then maybe[#maybe + 1] = r end
        end
        local function byTime(a, b) return (a.ts or 0) < (b.ts or 0) end
        table.sort(going, byTime); table.sort(maybe, byTime)
        if fits(ry, ROW) then
            text(body, string.format(L["%d going · %d tentative"], comp.yes, comp.tentative):upper(), rcol, ry, rw, C.label, "caption")
            ry = ry + ROW + 2
        end
        local descReserve = (e.note and e.note ~= "") and (3 * 14 + 4) or 0
        local function nameLine(r, dim)
            local cc = r.class and GuildOS.ClassColors and GuildOS.ClassColors[r.class]
            local col = dim and C.textSoft or (cc or C.text)
            local label = safe(shortName(r.name), 24) .. (r.role and ("  " .. (ROLE_LETTER[r.role] or "")) or "")
            text(body, label, rcol, ry, rw, col, "caption")
            ry = ry + 14
        end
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
        -- The organizer's notes: where to meet, what to bring.
        local note = e.note and strtrim(e.note) or ""
        if note ~= "" and fits(ry + 4, 28) then
            ry = ry + 4
            local d = text(body, safe(note, 200), rcol, ry, rw, C.textSoft, "caption", true)
            if d.SetMaxLines then d:SetMaxLines(math.max(2, math.min(3, math.floor((H - FOOT - ry) / 14)))) end
            ry = ry + math.ceil(d:GetStringHeight() or 28) + 2
        end

        ---------------- later this week ----------------
        local ly = math.max(leftEnd, ry) + 8
        local later = {}
        for _, ev in ipairs(cal:GetUpcoming(false)) do
            if ev.id ~= e.id and (ev.when or 0) > nowT() and #later < 3 then later[#later + 1] = ev end
        end
        if #later > 0 and fits(ly, ROW + #later * 14) then
            text(body, L["LATER"], 0, ly, w, C.label, "caption")
            ly = ly + ROW
            for _, ev in ipairs(later) do
                local b = CreateFrame("Button", nil, body)
                b:SetPoint("TOPLEFT", 0, -ly)
                b:SetSize(w, 14)
                local fs = text(b, GuildOS:LocalDate(L["%a %d %b %H:%M"], ev.when) .. DOT .. truncate(safe(ev.title or "?"), 30), 0, 0, w, C.textSoft, "caption")
                b:SetScript("OnClick", function() UI:OpenWindow("guild", "calendar", ev.when) end)
                b:SetScript("OnEnter", function() fs:SetTextColor(C.text.r, C.text.g, C.text.b) end)
                b:SetScript("OnLeave", function() fs:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b) end)
                ly = ly + 14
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
            local role = (mine and mine.role) or "DPS"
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
        for _, b in ipairs(tools) do
            if used + b:GetWidth() + 4 <= w then used = used + b:GetWidth() + 4; shownTools[#shownTools + 1] = b else b:Hide() end
        end
        local prev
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
        local function line(label, value, frac)
            local valX = math.floor(w * 0.38)
            local barW = frac and math.max(20, math.floor(w * 0.22)) or 0
            text(body, label, 0, y, math.floor(w * 0.36), C.text)
            local val = text(body, value, valX, y + 1, w - valX - barW - (frac and 8 or 0), C.textSoft)
            GuildOS:ApplyFont(val, 11)
            if frac then
                local bar = UI:CreateProgressBar(body, barW, 8)
                bar:SetPoint("TOPRIGHT", 0, -(y + 3))
                bar:SetProgress(frac)
            end
            y = y + LINE_H
        end
        for _, c in ipairs(cd.cores) do
            line(c.name, string.format(L["%d / %d at %d"], c.ready, c.size, cd.cap), c.ready / c.size)
        end
        -- The slices, as on guildos.me: on a line of their own, or a long guild would cut them.
        local g, s = cd.guild, cd.guild.slices
        if s.short then
            line(L["Guild"], s.shortSize == GuildOS.Readiness.DUNGEON_GROUP and string.format(L["%d at %d · %d more for a group"], g.ready, cd.cap, s.short)
                or string.format(L["%d at %d · %d more for a %d"], g.ready, cd.cap, s.short, s.shortSize))
        else
            line(L["Guild"], string.format(L["%d at %d"], g.ready, cd.cap))
        end
        if s.dungeons > 0 then
            local parts = { s.dungeons == 1 and L["1 group"] or string.format(L["%d groups"], s.dungeons) }
            for _, r in ipairs(s.raids) do parts[#parts + 1] = r.count .. "×" .. r.size end
            line(L["Can form"], table.concat(parts, " · "))
        end
        local me = cd.me
        if me then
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
    local function fillPulse(card, rows)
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
        for i = 1, GetNumGuildMembers() or 0 do
            local n, _, _, lv = GetGuildRosterInfo(i)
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
            { tostring(gosUsers), "OutlawOS" },   -- EKO patch (was avg iLvl)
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
    local function fillEvents(card)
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
    end

    -- The Outlaw Gazette (OutlawOS): the first lines of this week's post, with the full text one click away.
    local function fillGazette(card)
        local body, w = card.body, card.innerW
        clearBody(body)
        local gz = GuildOS.EKO and GuildOS.EKO:Gazette() or nil
        if type(gz) ~= "string" or gz == "" then
            text(body, "The Gazette is empty this week.", 0, 0, w, C.textSoft, nil, true)
            return
        end
        -- Preview: as much of the Gazette as the card has room for above the Open button. The room is the
        -- body's real height (the card can be taller than its last Layout said), and a line too long for
        -- what is left is cut where it stops fitting, so one long line never hides the ones after it.
        local lines = {}
        local style = GuildOS.EKO and GuildOS.EKO.GazetteLine
        for raw in (gz .. "\n"):gmatch("([^\n]*)\n") do
            local s
            if style then
                s = style(raw)   -- the popup's styling: gold labels, bold kept, emoji codes dropped
            else
                s = raw:gsub("%*%*(.-)%*%*", "%1"):gsub("%*(.-)%*", "%1")
                s = s:gsub(":%w+:", ""):gsub("^%s+", ""):gsub("%s+$", "")
            end
            if s ~= "" then
                -- A gap before each labelled item, as the popup spaces them.
                if #lines > 0 and s:find("^|c%x%x%x%x%x%x%x%x") then s = "\n" .. s end
                lines[#lines + 1] = s
            end
        end
        local BUTTON_H, GAP = 22, STACK
        local room = card.innerH or (CARD_H - BUTTON_H - BODY_TOP)
        local real = body:GetHeight()
        if real and real > 1 then room = math.max(room, real) end
        local avail = room - BUTTON_H - GAP
        local fs = text(body, "", 0, 0, w, C.text, nil, true)
        local total = #lines
        local function build(k, tail)
            return table.concat(lines, "\n", 1, k) .. (tail or "")
        end
        fs:SetText(build(total))
        if fs:GetStringHeight() > avail then
            local n = total
            repeat
                n = n - 1
                fs:SetText(build(n, "..."))
            until n <= 1 or fs:GetStringHeight() <= avail
            -- Fill what is left of the room with the start of the next line.
            local nxt = lines[n + 1]
            if nxt and n < total then
                local plain = nxt:gsub("^\n", "")
                local lo, hi, best = 1, GuildOS:Utf8Len(plain), 0
                local function try(k)
                    local head = GuildOS:Utf8Head(plain, k)
                    head = head:gsub("|c%x*$", ""):gsub("|$", "")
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
        local open = UI:CreateButton(body, "Open the Gazette", 150, 22)
        open:SetPoint("BOTTOMLEFT", 0, 0)
        open:SetScript("OnClick", function() GuildOS.EKO:ShowGazettePopup(gz) end)
        -- Refit when the card's size changes (a bigger window, a new layout).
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
        cSign:SetShown(GuildOS.CoreManager ~= nil)
        if cSign:IsShown() then
            cSign:ClearAllPoints()
            cSign:SetPoint("TOPLEFT", 0, 0)
            cSign:SetSize(w, SIGN_H)
            cSign.innerW, cSign.innerH = w - 2 * PAD, SIGN_H - BODY_TOP - PAD
            top = SIGN_H + g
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
        cEvents:SetShown(GuildOS.EKO ~= nil)
        cRecruit:SetShown(GuildOS.EKO == nil)
        local shown = {}
        for _, card in ipairs(grid) do
            if card:IsShown() then shown[#shown + 1] = card end
        end
        local cols = ((w - g) / 2 >= CARD_MIN_W) and 2 or 1
        local cw = math.floor((w - g * (cols - 1)) / cols)
        local rows = math.ceil(#shown / cols)
        local ch = CARD_H
        if fill and h then ch = math.max(CARD_MIN_H, math.floor((h - top - g * (rows - 1)) / rows)) end
        for i, card in ipairs(shown) do
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", col * (cw + g), -(top + row * (ch + g)))
            card:SetSize(cw, ch)
            card.innerW, card.innerH = math.max(1, cw - 2 * PAD), math.max(1, ch - BODY_TOP - PAD)
        end
        panel.dash.cols, panel.dash.cardW, panel.dash.cardH = cols, cw, ch
        return top + rows * ch + math.max(0, rows - 1) * g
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

        if cSign:IsShown() then GuildOS:SafeCall(fillSign, cSign) end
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
        fillEvents(cEvents)
        if cLoot:IsShown() then fillGazette(cLoot) end
        chatRefresh()
    end

    -- Refresh whenever the tab becomes visible.
    panel:HookScript("OnShow", function() GuildOS:SafeCall(f.Refresh) end)
    -- Shared data that arrives while the page is open (the Bounty Board) repaints it.
    GuildOS.DashboardRefresh = function() if panel:IsVisible() then f.Refresh() end end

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
