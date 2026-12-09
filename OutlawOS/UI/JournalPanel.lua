----------------------------------------------------------------------
-- Guild OS - The Journal tab (issue #211, guildos.me #242)
-- This week (the guild as a whole), the guild's first clear of each new dungeon, and my own
-- milestones. No ranking of anybody. Modules/Journal.lua answers every question; this draws.
-- WoW: Forever only: the Guild tab's Journal sub-tab since issue #367, offered only where the
-- feature exists and is on (UI/CommunityPanel.lua, UI/Features.lua).
--
-- Laid out as "Highlights with art" (#373): the week as three metric chips, each guild first as a
-- card under its dungeon's art (the Groups tiles' own picture and crop), and my journal as a
-- timeline. Flat surfaces and 1px lines; the only gold is the chips' rule, which the chip draws.
-- tools/journal-layout.lua checks the structure against fixture data.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L
local WHITE = "Interface\\Buttons\\WHITE8x8"

local function day(t) return date("%Y-%m-%d", t) end   -- the reader's own day

-- Laid out as every Guild sub-tab is (#371): flush left, the first line GAP down, a section title
-- over each block.
local GAP = UI.GAP
local SECTION_SPACE = 20   -- over a later section title: its rule sits 12px above it
local FALLBACK_W = 400     -- a hidden tab reads no width: this until OnSizeChanged gives the real one
-- The chips share one width, the widest caption's and never under CHIP_MIN_W, so the three rules
-- line up; a window too narrow for three of them shares its width out instead (#373).
local CHIP_MIN_W, CHIP_GAP = 120, 3 * GAP
-- The cards: about three in a row at 1000px, never narrower than CARD_MIN_W (#373).
local CARD_MIN_W, CARD_IDEAL_W = 180, 300
local BAND_H = 64          -- the art band on top of a card
local ART_ALPHA = 0.55     -- the art under a Groups tile, so a dungeon looks the same on both screens
-- The timeline: the date in its own column, then the rail with a dot per entry, then the entry.
local DATE_W = 80          -- "2026-11-17" in Mono with room to spare
local RAIL_W, DOT = 13, 5
local LINE_H = 14          -- one line of an entry, the least an entry takes
local ROW_GAP = 8
-- A scroll child past 15000px is not drawn at all; 400 entries stay well under it, and the rest are
-- counted on a last line. A month of one player's journal is far below that in practice.
local MAX_ENTRIES = 400

-- The dungeon's art is the Groups tile's (Data/GroupActivities.lua, issue #341), guarded the way the
-- tile guards it: a path the client does not have draws a green square. Asked once per path.
local artChecked = {}
local function artOf(dungeonId)
    local cat = GuildOS.GroupActivities
    local it = cat and cat.byId and cat.byId[dungeonId]
    local path = it and it.art
    if type(path) ~= "string" then return nil end
    if artChecked[path] == nil then artChecked[path] = GuildOS.Compat.TextureExists(path) == true end
    return artChecked[path] and path or nil
end

-- Journal:GuildFirsts names who was there by their key less its realm; the member data knows their
-- class. A name two members share with different classes is left uncoloured rather than guessed.
local function classesByName()
    local out = {}
    local members = GuildOS.db and GuildOS.db.members
    for k, m in pairs(type(members) == "table" and members or {}) do
        if type(k) == "string" and type(m) == "table" and type(m.class) == "string" and m.class ~= "" then
            local n = k:match("^(.-)%-[^-]*$") or k
            if out[n] == nil then out[n] = m.class elseif out[n] ~= m.class then out[n] = false end
        end
    end
    return out
end

local function whoText(names, classes)
    local parts = {}
    for i, n in ipairs(names or {}) do
        local cls = classes[n]
        if cls then
            parts[i] = GuildOS:ColorText(n, GuildOS:GetClassColor(cls))
        else
            parts[i] = GuildOS:ColorText(n, C.text.r, C.text.g, C.text.b)
        end
    end
    return table.concat(parts, " · ")   -- the separators keep the line's own textSoft
end

local function setColor(fs, col) fs:SetTextColor(col.r, col.g, col.b) end

function GuildOS:CreateJournalPanel(parent)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.CreateJournalPanelArt then
        return GuildOS:CreateJournalPanelArt(parent)
    end
    local scroll, content = UI:CreateScrollFrame(parent, "GuildOSJournalScroll")
    scroll:SetPoint("TOPLEFT", 0, -GAP)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    -- The content keeps the list's width, less the scroll bar's gutter.
    UI:BindScrollChildWidth(scroll, content)

    local heads = {
        week   = UI:CreateSectionTitle(content, L["THIS WEEK"], true),
        firsts = UI:CreateSectionTitle(content, L["GUILD FIRSTS"]),
        mine   = UI:CreateSectionTitle(content, L["YOUR JOURNAL"]),
    }

    -- This week: the same three numbers the line used to say, one chip each, made once.
    local chips = {}
    -- EKO patch: six numbers, three to a row.
    for i, caption in ipairs({ L["Level milestones"], L["Members leveling"], L["Dungeon clears"], "Guild firsts", "Dungeons cleared", "Top level" }) do
        chips[i] = UI:CreateMetricChip(content, "0", caption)
        chips[i].label:SetWordWrap(false)
    end

    local function textLine()
        local fs = UI:CreateText(content, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        fs:SetJustifyH("LEFT")
        return fs
    end
    local empty = { firsts = textLine(), mine = textLine() }
    empty.firsts:SetText(L["No new dungeon cleared by the guild yet."])
    empty.mine:SetText(L["Nothing yet: your milestones and dungeon clears appear here."])
    local more = textLine()   -- "... and N more." under a timeline cut at MAX_ENTRIES

    -- Pools: the client never frees a frame, so a redraw reuses what the last one made.
    local cards, rows = {}, {}

    -- A card: the art band (or a flat `panel` band), a 1px rule under it, then the dungeon, its
    -- bosses and date, and who was there.
    local function makeCard()
        -- Above the content's level: CreatePanel's default (1) could sit under a painted ancestor.
        local card = UI:CreatePanel(content, nil, content:GetFrameLevel() + 1)
        card.band = card:CreateTexture(nil, "BORDER")
        card.band:SetTexture(WHITE)
        card.band:SetPoint("TOPLEFT", 1, -1)
        card.band:SetPoint("TOPRIGHT", -1, -1)
        card.band:SetHeight(BAND_H)
        card.art = card:CreateTexture(nil, "ARTWORK")
        card.art:SetAllPoints(card.band)
        card.art:SetTexCoord(0, 1, 0.08, 0.72)   -- the Groups tile's crop of the game's LFG art
        card.art:SetAlpha(ART_ALPHA)
        card.rule = UI:CreateSeparator(card)
        card.rule:SetPoint("TOPLEFT", card.band, "BOTTOMLEFT", 0, 0)
        card.rule:SetPoint("TOPRIGHT", card.band, "BOTTOMRIGHT", 0, 0)
        card.name = UI:CreateText(card, "", 12)
        card.name:SetPoint("TOPLEFT", card.band, "BOTTOMLEFT", GAP - 1, -GAP)
        card.name:SetJustifyH("LEFT")
        card.name:SetWordWrap(false)
        card.meta = UI:CreateText(card, "", 11)
        card.meta:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -2)
        card.meta:SetJustifyH("LEFT")
        card.meta:SetWordWrap(false)
        card.who = UI:CreateText(card, "", 11)
        card.who:SetPoint("TOPLEFT", card.meta, "BOTTOMLEFT", 0, -4)
        card.who:SetJustifyH("LEFT")
        card.who:SetWordWrap(true)
        return card
    end

    -- A timeline entry: its date, its dot on the rail, what happened.
    local function makeRow()
        local r = {}
        r.date = UI:CreateText(content, "", 11)
        GuildOS:ApplyFont(r.date, 11, "tableNum")   -- a date is a number: Plex Mono (#361)
        r.date:SetJustifyH("LEFT")
        r.dot = content:CreateTexture(nil, "OVERLAY")
        r.dot:SetTexture(WHITE)
        r.dot:SetSize(DOT, DOT)
        r.text = UI:CreateText(content, "", 12)
        r.text:SetJustifyH("LEFT")
        return r
    end
    -- One 1px line from the first dot to the last, under them.
    local rail = content:CreateTexture(nil, "ARTWORK")
    rail:SetTexture(WHITE)
    UI:Hairline(rail, "Width")

    local function place(fs, y, x)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", x or 0, -y)
    end

    local function heading(fs, y, first)
        if not first then y = y + SECTION_SPACE end
        place(fs, y)
        return y + (fs:GetStringHeight() or 14) + GAP
    end

    -- A line across the content, wrapped.
    local function line(fs, y)
        place(fs, y)
        fs:SetPoint("TOPRIGHT", 0, -y)
        fs:Show()
        return y + (fs:GetStringHeight() or 14) + GAP
    end

    local function paintWeek(week, y, width)
        local values = { week.milestones or 0, week.members or 0, week.clears or 0, week.firsts or 0, week.dungeons or 0, week.topLevel or 0 }
        local w = CHIP_MIN_W
        for i, chip in ipairs(chips) do
            chip:SetValue(tostring(values[i]))
            chip.label:SetWidth(0)
            w = math.max(w, math.ceil(chip.value:GetStringWidth() or 0), math.ceil(chip.label:GetStringWidth() or 0))
        end
        -- One row: every chip the same width, as many across as the list is wide.
        w = math.max(34, math.min(w, math.floor((width - (#chips - 1) * CHIP_GAP) / #chips)))
        local rowH = chips[1]:GetHeight() or 52
        for i, chip in ipairs(chips) do
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", (i - 1) * (w + CHIP_GAP), -y)
            chip:SetWidth(w)
            chip.label:SetWidth(w)
            setColor(chip.value, C.text)
            setColor(chip.label, C.label)
        end
        return y + rowH
    end

    -- Each first as a card, in rows that wrap; a row's cards share the tallest one's height.
    local function paintFirsts(firsts, y, width)
        for _, card in ipairs(cards) do card:Hide() end
        empty.firsts:Hide()
        if #firsts == 0 then return line(empty.firsts, y) - GAP end
        local cols = math.max(1, math.min(math.floor((width + GAP) / (CARD_MIN_W + GAP)),
                                          math.floor((width + GAP) / (CARD_IDEAL_W + GAP) + 0.5)))
        local w = math.floor((width - GAP * (cols - 1)) / cols)
        local inner = math.max(1, w - 2 * GAP)
        local classes = classesByName()
        local rowCards, rowH = {}, 0
        local function closeRow()
            for _, card in ipairs(rowCards) do card:SetHeight(rowH) end
            y = y + rowH + GAP
            rowCards, rowH = {}, 0
        end
        for i, f in ipairs(firsts) do
            local card = cards[i]
            if not card then card = makeCard(); cards[i] = card end
            local col = (i - 1) % cols
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", col * (w + GAP), -y)
            card:SetWidth(w)
            local art = artOf(f.dungeonId)
            -- No art (no WoW: Forever dungeon has any yet): no band, rather than an empty block in the
            -- card's own colour over the name (#373).
            local bandH = art and BAND_H or 0
            card.band:SetHeight(math.max(bandH, 0.01))
            card.band:SetShown(art ~= nil)
            card.rule:SetShown(art ~= nil)
            card.band:SetVertexColor(C.well.r, C.well.g, C.well.b, 1)
            if art then
                card.art:SetTexture(art)
                card.art:Show()
            else
                card.art:Hide()
            end
            card.rule:SetVertexColor(C.line.r, C.line.g, C.line.b, 1)
            card.name:SetWidth(inner)
            card.name:SetText(f.name or f.dungeonId or "?")
            setColor(card.name, C.text)
            -- The date where the dungeon's name stood in the line this replaced, so the existing
            -- string serves: "2026-11-17 · 4 bosses".
            card.meta:SetWidth(inner)
            card.meta:SetText(string.format(L["%s · %d bosses"], day(f.at), f.bosses or 0))
            setColor(card.meta, C.textSoft)
            card.who:SetWidth(inner)
            local who = whoText(f.who, classes)
            card.who:SetText(who)
            setColor(card.who, C.textSoft)
            local h = 1 + bandH + (art and 1 or 0) + GAP + (card.name:GetStringHeight() or 12) + 2
                + (card.meta:GetStringHeight() or 12)
            if who ~= "" then h = h + 4 + (card.who:GetStringHeight() or 12) end
            h = math.ceil(h + GAP + 1)
            card:Show()
            rowCards[#rowCards + 1] = card
            rowH = math.max(rowH, h)
            if col == cols - 1 then closeRow() end
        end
        if #rowCards > 0 then closeRow() end
        return y - GAP
    end

    -- My entries, newest first, down the rail.
    local function paintMine(mine, y)
        for _, r in ipairs(rows) do r.date:Hide(); r.dot:Hide(); r.text:Hide() end
        rail:Hide()
        more:Hide()
        empty.mine:Hide()
        if #mine == 0 then return line(empty.mine, y) - GAP end
        local railX = DATE_W + GAP
        local dotX = railX + math.floor((RAIL_W - DOT) / 2)
        local textX = railX + RAIL_W + GAP
        local dotY = math.floor((LINE_H - DOT) / 2)
        local firstDot, lastDot
        for i = 1, math.min(#mine, MAX_ENTRIES) do
            local e = mine[i]
            local r = rows[i]
            if not r then r = makeRow(); rows[i] = r end
            local what
            if e.type == "dungeon.clear" then
                what = string.format(L["%s · %d bosses"], e.data.dungeonName or e.data.dungeonId or "?", e.data.bosses or 0)
            else
                what = string.format(L["Level %d"], e.type == "member.level60" and GuildOS.Client.maxLevel or e.data.level or 0)
            end
            place(r.date, y)
            r.date:SetWidth(DATE_W)
            r.date:SetText(day(e.at))
            setColor(r.date, C.textSoft)
            r.date:Show()
            place(r.text, y, textX)
            r.text:SetPoint("TOPRIGHT", 0, -y)
            r.text:SetText(what)
            setColor(r.text, C.text)
            r.text:Show()
            r.dot:ClearAllPoints()
            r.dot:SetPoint("TOPLEFT", dotX, -(y + dotY))
            r.dot:SetVertexColor(C.label.r, C.label.g, C.label.b, 1)
            r.dot:Show()
            firstDot = firstDot or (y + dotY)
            lastDot = y + dotY
            y = y + math.max(r.text:GetStringHeight() or LINE_H, LINE_H) + ROW_GAP
        end
        if lastDot ~= firstDot then
            -- Through the dots' middle pixel: a 5px dot's third column.
            local x = dotX + math.floor(DOT / 2)
            rail:ClearAllPoints()
            rail:SetPoint("TOPLEFT", x, -(firstDot + math.floor(DOT / 2)))
            rail:SetPoint("BOTTOMLEFT", content, "TOPLEFT", x, -(lastDot + math.floor(DOT / 2)))
            rail:SetVertexColor(C.line.r, C.line.g, C.line.b, 1)
            rail:Show()
        end
        if #mine > MAX_ENTRIES then
            -- The Groups lists' own line for what they leave out: its counters fit entries in every
            -- language ("and %d more" counts people in Korean).
            more:SetText(string.format(L["... and %d more."], #mine - MAX_ENTRIES))
            place(more, y, textX)
            more:SetPoint("TOPRIGHT", 0, -y)
            more:Show()
            y = y + (more:GetStringHeight() or LINE_H) + ROW_GAP
        end
        return y - ROW_GAP
    end

    local refresh
    refresh = function()
        local J = GuildOS.Journal
        if not J then return end
        -- Read only here, on show and on resize: hidden, the tab reads no width (#373).
        local sw = scroll:GetWidth() or 0
        local width = math.max(1, (sw > 1 and sw or FALLBACK_W) - UI.SCROLL_GUTTER)
        local y = heading(heads.week, 0, true)
        y = paintWeek(J:ThisWeek(GetServerTime()), y, width)
        -- EKO patch: Bounty Board and weekly leaderboards under the week, level firsts and the guild's
        -- recent clears under the dungeon firsts (UI/EKO.lua).
        local EKO = GuildOS.EKO
        if EKO and EKO.JournalBlock then
            EKO.journalRefresh = function() if parent:IsVisible() then GuildOS:SafeCall(refresh) end end
            y = EKO:JournalBlock("bounty", content, y, width)
            y = EKO:JournalBlock("leaders", content, y, width)
        end
        y = heading(heads.firsts, y)
        y = paintFirsts(J:GuildFirsts(), y, width)
        if EKO and EKO.JournalBlock then
            y = EKO:JournalBlock("levelfirsts", content, y, width)
            y = EKO:JournalBlock("recent", content, y, width)
        end
        y = heading(heads.mine, y)
        y = paintMine(J:Mine(), y)
        content:SetHeight(math.max(1, y + GAP))   -- a GAP of air under the last line
    end

    -- What tools/journal-layout.lua reads back (#373).
    parent.journal = { content = content, heads = heads, chips = chips, cards = cards, rows = rows,
                       rail = rail, more = more, empty = empty }

    parent:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    -- ponytail: drawn on show and on resize; a clear that syncs in while it is open waits for the next show.
    scroll:HookScript("OnSizeChanged", function() if parent:IsShown() then GuildOS:SafeCall(refresh) end end)
    GuildOS:SafeCall(refresh)
    return refresh
end

----------------------------------------------------------------------
-- The art version (OutlawOS look): one page. The week as six framed chips with a picture each; the
-- Bounty Board and Top Outlaws side by side; Guild Firsts, Level Firsts and Class Firsts in a row of
-- three; and Your Journal as a timeline. The Bounty Board, the leaders and the level firsts are EKO's
-- (UI/EKO.lua); the rest is Modules/Journal.lua's, as before.
----------------------------------------------------------------------
function GuildOS:CreateJournalPanelArt(parent)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, LABEL = "|cffb9ab8e" }
    local W, H = { chips = {}, brows = {}, lv = {}, rn = {}, firsts = {}, lf = {}, cls = {}, mine = {} }, {}
    local refresh

    local scroll, content = UI:CreateScrollFrame(parent, "GuildOSJournalArtScroll")
    scroll:SetPoint("TOPLEFT", 8, -6); scroll:SetPoint("BOTTOMRIGHT", -4, 8)
    UI:BindScrollChildWidth(scroll, content)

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
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 28)) end
        return b
    end
    function H.icon(p, size, path)
        local t = p:CreateTexture(nil, "ARTWORK"); t:SetSize(size, size); t:SetTexture(path); t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return t
    end
    -- a framed card with a serif title and a rule under it
    function H.card(title)
        local c = Art.Ornate(content, 22)
        c.title = H.T(c, 21, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 16, -14); c.title:SetText(title)
        c.rule = c:CreateTexture(nil, "ARTWORK"); c.rule:SetColorTexture(0.75, 0.58, 0.32, 0.45); c.rule:SetHeight(1)
        c.rule:SetPoint("TOPLEFT", 14, -44); c.rule:SetPoint("TOPRIGHT", -14, -44)
        return c
    end
    local function classes()
        local out = {}
        local EKO = GuildOS.EKO
        if EKO and EKO.Roster then for name, m in pairs(EKO:Roster()) do out[name] = m.class end end
        return out
    end
    local function colored(name, cls)
        local hex = cls and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(cls)
        if type(hex) ~= "string" or #hex ~= 6 then hex = "eee6d4" end
        return "|cff" .. hex .. (name or "?") .. "|r"
    end
    local function shortDay(t) return date("%a %m/%d", t) end

    ------------------------------------------------------------------ the week
    W.weekHead = H.T(content, 22, K.HEAD, "serifBold"); W.weekHead:SetPoint("TOPLEFT", 6, -4)
    W.weekHead:SetText(L["THIS WEEK"] .. "  \226\128\148  " .. L["Guild Activity"])
    local CHIPS = {
        { L["Level Milestones"], "Spell_Holy_SurgeOfLight" }, { L["Members Leveling"], "INV_Misc_GroupNeedMore" },
        { L["Dungeon Clears"], "INV_Sword_04" }, { L["Dungeons Cleared"], "INV_Misc_Key_14" },
        { L["Guild Firsts"], "INV_Jewelry_Talisman_01" }, { L["Top Level"], "Spell_Holy_PowerInfusion" },
    }
    for i, d in ipairs(CHIPS) do
        local c = Art.Ornate(content, 18)
        c.icon = H.icon(c, 30, "Interface\\Icons\\" .. d[2]); c.icon:SetPoint("TOP", 0, -14)
        c.value = H.T(c, 34, K.CREAM, "serifBold", "CENTER"); c.value:SetPoint("TOP", c.icon, "BOTTOM", 0, -6)
        c.label = H.T(c, 16, K.IVORY, nil, "CENTER"); c.label:SetPoint("TOP", c.value, "BOTTOM", 0, -4); c.label:SetText(d[1])
        W.chips[i] = c
    end

    ------------------------------------------------------------------ the Bounty Board
    W.bounty = H.card(L["Bounty Board"] .. "  \194\183  " .. L["This Week"])
    W.setB = H.btn(W.bounty, 120, 28, "ld_btn_dark", L["Set Bounties"], 14); W.setB:Fit(100); W.setB:SetPoint("TOPRIGHT", -14, -12)
    W.clrB = H.btn(W.bounty, 160, 28, "ld_btn_dark", L["Set verified clears"], 14); W.clrB:Fit(140); W.clrB:SetPoint("RIGHT", W.setB, "LEFT", -6, 0)
    W.setB:SetScript("OnClick", function()
        local EKO = GuildOS.EKO
        if not EKO then return end
        local bt = EKO:Bounties()
        EKO:TextPopup("This week's Bounty Board", "One dungeon per line. Start with Low:, Mid: or High: for its tier, e.g.  Low: The Hall of Thanes",
            bt and bt.text or "Low: \nLow: \nMid: \nMid: \nHigh: \nHigh: ", function(t) EKO:SaveBounties(t) end)
    end)
    W.clrB:SetScript("OnClick", function()
        local EKO = GuildOS.EKO
        if not EKO then return end
        local cs = EKO:GetShared("bountyclears")
        local cur = (type(cs) == "table" and EKO:SameWeek(cs.week)) and (cs.text or "") or ""
        EKO:TextPopup("Verified clears",
            "Paste this week's rows from the Bounty Board sheet's Clears tab, columns A to J, all at once. Only the newest week in the paste counts. Each Clear # with three or more Outlaws marks its dungeon's poster. Clear the box to remove them.",
            cur, function(t) EKO:SetShared("bountyclears", { text = t, week = (t ~= "" and EKO:WeekStart()) or nil }) end)
    end)
    W.bountyTip = CreateFrame("Frame", nil, W.bounty); W.bountyTip:SetAllPoints(W.bounty.title); W.bountyTip:EnableMouse(true)
    W.bountyTip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L["Verified clears from the Bounty Board tracker (screenshots in #bb-submissions). Names shown are the latest group; credit goes to mains."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    W.bountyTip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    W.bountyNone = H.T(W.bounty, 16, K.SOFT); W.bountyNone:SetPoint("TOPLEFT", 18, -60)
    function H.brow(i)
        if W.brows[i] then return W.brows[i] end
        local r = CreateFrame("Frame", nil, W.bounty); r:SetHeight(34)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 0.95, 0.85, (i % 2 == 0) and 0.03 or 0)
        local ln = r:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.2); ln:SetHeight(1); ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT")
        r.tier = H.T(r, 16, K.IVORY); r.tier:SetPoint("LEFT", 10, 0); r.tier:SetWidth(54)
        r.name = H.T(r, 16, K.CREAM); r.name:SetPoint("LEFT", 66, 0)
        r.state = H.T(r, 16, K.IVORY)
        r.who = H.T(r, 14, K.IVORY)
        r.hit = CreateFrame("Frame", nil, r); r.hit:SetAllPoints(r.who); r.hit:EnableMouse(true)
        r.hit:SetScript("OnEnter", function(self)
            if not r.full then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(r.full, 1, 1, 1, true); GameTooltip:Show()
        end)
        r.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        W.brows[i] = r
        return r
    end

    ------------------------------------------------------------------ Top Outlaws
    W.leaders = H.card(L["Top Outlaws"] .. "  \194\183  " .. L["This Week"])
    W.lvHead = H.T(W.leaders, 16, K.IVORY); W.lvHead:SetText(L["Most Levels Gained"])
    W.rnHead = H.T(W.leaders, 16, K.IVORY); W.rnHead:SetText(L["Most Dungeon Runs"])
    W.colRule = W.leaders:CreateTexture(nil, "ARTWORK"); W.colRule:SetColorTexture(0.75, 0.58, 0.32, 0.35); W.colRule:SetWidth(1)
    W.shoutLv = H.btn(W.leaders, 180, 34, "ld_btn_gold", L["Shout out levelers"], 16); W.shoutLv:Fit(170)
    W.shoutRn = H.btn(W.leaders, 180, 34, "ld_btn_gold", L["Shout out runners"], 16); W.shoutRn:Fit(170)
    W.shoutRn:SetWidth(math.max(W.shoutLv:GetWidth(), W.shoutRn:GetWidth())); W.shoutLv:SetWidth(W.shoutRn:GetWidth())
    W.shoutLv:SetPoint("TOPRIGHT", -18, -60); W.shoutRn:SetPoint("TOPRIGHT", W.shoutLv, "BOTTOMRIGHT", 0, -10)
    function H.shout(list, label, unit)
        local parts = {}
        for i = 1, math.min(5, #list) do parts[#parts + 1] = list[i].name .. " " .. string.format(unit, list[i].n) end
        if #parts == 0 then return end
        local s = label .. table.concat(parts, ", ") .. "! Great work Outlaws!"
        if #s > 250 then s = s:sub(1, 247) .. "..." end
        ChatFrame_OpenChat("/g " .. s)
    end
    W.leaderTip = CreateFrame("Frame", nil, W.leaders); W.leaderTip:SetAllPoints(W.leaders.title); W.leaderTip:EnableMouse(true)
    W.leaderTip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L["Week runs Monday to Sunday. Levels are counted from each member's level when OutlawOS first saw them this week; runs are dungeon clears OutlawOS logged."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    W.leaderTip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function H.lrow(pool, i)
        if pool[i] then return pool[i] end
        local r = {}
        r.n = H.T(W.leaders, 16, K.IVORY); r.name = H.T(W.leaders, 16, K.CREAM); r.v = H.T(W.leaders, 16, K.CREAM, nil, "RIGHT")
        pool[i] = r
        return r
    end

    ------------------------------------------------------------------ the firsts
    W.gf = H.card(L["Guild Firsts"])
    W.gfNone = H.T(W.gf, 16, K.SOFT); W.gfNone:SetPoint("TOPLEFT", 18, -60); W.gfNone:SetWordWrap(true)
    W.gfNone:SetText(L["No new dungeon cleared by the guild yet."])
    function H.gfrow(i)
        if W.firsts[i] then return W.firsts[i] end
        local r = {}
        r.ib = W.gf:CreateTexture(nil, "ARTWORK"); r.ib:SetColorTexture(0.75, 0.58, 0.32, 0.9); r.ib:SetSize(56, 56)
        r.icon = H.icon(W.gf, 52, ""); r.icon:SetPoint("CENTER", r.ib)
        r.icon:SetDrawLayer("ARTWORK", 2)
        r.name = H.T(W.gf, 18, K.CREAM, "serifBold"); r.name:SetPoint("TOPLEFT", r.ib, "TOPRIGHT", 12, -2)
        r.meta = H.T(W.gf, 15, K.IVORY); r.meta:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
        r.who = H.T(W.gf, 15, K.IVORY); r.who:SetPoint("TOPLEFT", r.meta, "BOTTOMLEFT", 0, -4)
        W.firsts[i] = r
        return r
    end
    W.lfc = H.card(L["Level Firsts"])
    for i = 1, 5 do
        local col = {}
        col.cap = H.T(W.lfc, 15, K.IVORY, nil, "CENTER"); col.name = H.T(W.lfc, 16, K.CREAM, nil, "CENTER"); col.at = H.T(W.lfc, 15, K.IVORY, nil, "CENTER")
        if i > 1 then col.sep = W.lfc:CreateTexture(nil, "ARTWORK"); col.sep:SetColorTexture(0.75, 0.58, 0.32, 0.3); col.sep:SetWidth(1) end
        W.lf[i] = col
    end
    W.cfc = H.card(string.format(L["Class Firsts to %d"], GuildOS.Client and GuildOS.Client.maxLevel or 60))
    for i = 1, 9 do
        local col = {}
        col.icon = W.cfc:CreateTexture(nil, "ARTWORK"); col.icon:SetSize(34, 34); col.icon:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
        col.cls = H.T(W.cfc, 15, K.CREAM, nil, "CENTER"); col.name = H.T(W.cfc, 13, K.IVORY, nil, "CENTER")
        W.cls[i] = col
    end

    ------------------------------------------------------------------ your journal
    W.mj = H.card(L["Your Journal"])
    W.mjNone = H.T(W.mj, 16, K.SOFT); W.mjNone:SetPoint("TOPLEFT", 18, -60)
    W.mjNone:SetText(L["Nothing yet: your milestones and dungeon clears appear here."])
    W.rail = W.mj:CreateTexture(nil, "ARTWORK"); W.rail:SetColorTexture(0.75, 0.58, 0.32, 0.6); W.rail:SetWidth(2)
    function H.mrow(i)
        if W.mine[i] then return W.mine[i] end
        local r = {}
        r.dot = W.mj:CreateTexture(nil, "OVERLAY"); r.dot:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); r.dot:SetSize(10, 10)
        r.dot:SetVertexColor(0.98, 0.80, 0.42)
        r.date = H.T(W.mj, 16, K.IVORY); r.text = H.T(W.mj, 16, K.CREAM)
        W.mine[i] = r
        return r
    end

    ------------------------------------------------------------------ the draw
    function H.paint()
        local J, EKO = GuildOS.Journal, GuildOS.EKO
        if not J then return end
        local width = math.max(600, (content:GetWidth() or 1200) - 4)
        local cls = classes()
        local y = 4 + 32

        -- the chips
        local wk = J:ThisWeek(GetServerTime())
        local vals = { wk.milestones or 0, wk.members or 0, wk.clears or 0, wk.dungeons or 0, wk.firsts or 0, wk.topLevel or 0 }
        local cw = math.floor((width - 5 * 10) / 6)
        for i, c in ipairs(W.chips) do
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", (i - 1) * (cw + 10), -y); c:SetSize(cw, 118)
            c.value:SetText(tostring(vals[i]))
        end
        y = y + 118 + 14

        -- the Bounty Board and Top Outlaws
        local half = math.floor((width - 12) / 2)
        local officer = GuildOS:IsOfficer()
        W.setB:SetShown(officer and EKO ~= nil); W.clrB:SetShown(officer and EKO ~= nil)
        local list = {}
        if EKO and EKO.Bounties then
            local bt = EKO:Bounties()
            list = bt and EKO:ParseBounties(bt.text) or {}
        end
        local by = 54
        W.bountyNone:SetShown(#list == 0)
        W.bountyNone:SetText(officer and L["No bounties set for this week. Use Set Bounties."] or L["This week's bounties aren't set yet."])
        local tierCol = { Low = "|cff8fd18f", Mid = "|cffe8c46a", High = "|cffff8a5c" }
        for i, bnt in ipairs(list) do
            local r = H.brow(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 14, -by); r:SetPoint("RIGHT", W.bounty, "RIGHT", -14, 0)
            r.tier:SetText((tierCol[bnt.tier or ""] or "|cffe8c46a") .. (bnt.tier or "") .. "|r")
            r.name:SetText(bnt.name or "?")
            local nameW = math.floor(half * 0.32)
            r.name:SetWidth(nameW)
            r.state:ClearAllPoints(); r.state:SetPoint("LEFT", 66 + nameW + 10, 0); r.state:SetWidth(100)
            r.who:ClearAllPoints(); r.who:SetPoint("LEFT", 66 + nameW + 116, 0); r.who:SetPoint("RIGHT", -8, 0)
            local done = EKO:BountyClaims(bnt.name)
            if #done > 0 then
                r.state:SetText(string.format("|cff5fd35f" .. L["cleared %dx"] .. "|r", #done))
                local names = {}
                for _, s in ipairs(done[#done].who) do names[#names + 1] = colored(s, cls[s]) end
                local more = #done > 1 and ("  |cff9a9a9a(+" .. (#done - 1) .. ")|r") or ""
                r.who:SetText(table.concat(names, ", ") .. more)
                r.full = table.concat(done[#done].who, ", ") .. (#done > 1 and string.format("  (+%d more group%s)", #done - 1, #done > 2 and "s" or "") or "")
            else
                r.state:SetText("|cff888888" .. L["not cleared yet"] .. "|r"); r.who:SetText(""); r.full = nil
            end
            r:Show()
            by = by + 36
        end
        for i = #list + 1, #W.brows do W.brows[i]:Hide() end
        local bountyH = math.max(by + 12, 120)

        local levelers, runners = {}, {}
        if EKO and EKO.Leaderboards then levelers, runners = EKO:Leaderboards() end
        local btnW = W.shoutLv:GetWidth() + 36
        local colW = math.floor((half - 32 - btnW) / 2)
        W.lvHead:ClearAllPoints(); W.lvHead:SetPoint("TOPLEFT", 18, -56)
        W.rnHead:ClearAllPoints(); W.rnHead:SetPoint("TOPLEFT", 18 + colW + 16, -56)
        W.colRule:ClearAllPoints(); W.colRule:SetPoint("TOPLEFT", 18 + colW + 4, -58); W.colRule:SetHeight(150)
        local function board(pool, data, x, unit)
            local yy = 84
            for i = 1, 5 do
                local r = H.lrow(pool, i)
                local e = data[i]
                r.n:ClearAllPoints(); r.n:SetPoint("TOPLEFT", x, -yy)
                r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", x + 26, -yy); r.name:SetWidth(colW - 26 - 50)
                r.v:ClearAllPoints(); r.v:SetPoint("TOPRIGHT", W.leaders, "TOPLEFT", x + colW - 6, -yy); r.v:SetWidth(50)
                if e then
                    r.n:SetText(i .. "."); r.name:SetText(colored(e.name, (e.m and e.m.class) or cls[e.name])); r.v:SetText(string.format(unit, e.n))
                elseif i == 1 then
                    r.n:SetText(""); r.name:SetText("|cff9a9a9a" .. L["Nobody yet this week."] .. "|r"); r.v:SetText("")
                else r.n:SetText(""); r.name:SetText(""); r.v:SetText("") end
                yy = yy + 24
            end
            return yy
        end
        local ly = board(W.lv, levelers, 18, "+%d")
        board(W.rn, runners, 18 + colW + 16, "%d")
        W.shoutLv:SetScript("OnClick", function() H.shout(levelers, "Top levelers this week: ", "+%d") end)
        W.shoutRn:SetScript("OnClick", function() H.shout(runners, "Top dungeon runners this week: ", "(%d)") end)
        local rowH = math.max(bountyH, ly + 12)
        W.bounty:ClearAllPoints(); W.bounty:SetPoint("TOPLEFT", 0, -y); W.bounty:SetSize(half, rowH)
        W.leaders:ClearAllPoints(); W.leaders:SetPoint("TOPLEFT", half + 12, -y); W.leaders:SetSize(half, rowH)
        y = y + rowH + 12

        -- the firsts: guild, level, class
        local gW = math.floor(width * 0.27)
        local cW = math.floor(width * 0.38)
        local lW = width - gW - cW - 24
        local firsts = J:GuildFirsts()
        table.sort(firsts, function(a, b) return (a.at or 0) > (b.at or 0) end)
        local fy = 56
        W.gfNone:SetShown(#firsts == 0); W.gfNone:SetWidth(gW - 36)
        for i, f in ipairs(firsts) do
            local r = H.gfrow(i)
            r.ib:ClearAllPoints(); r.ib:SetPoint("TOPLEFT", 16, -fy)
            r.icon:SetTexture(artOf(f.dungeonId) or "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
            r.name:SetText(f.name or f.dungeonId or "?"); r.name:SetWidth(gW - 104)
            r.meta:SetText(string.format(L["%s \194\183 %d bosses"], day(f.at), f.bosses or 0))
            local who = {}
            for _, n in ipairs(f.who or {}) do who[#who + 1] = colored(n, cls[n]) end
            r.who:SetText(table.concat(who, "  \194\183  ")); r.who:SetWidth(gW - 104)
            for _, x in ipairs({ r.ib, r.icon, r.name, r.meta, r.who }) do x:Show() end
            fy = fy + 72
        end
        for i = #firsts + 1, #W.firsts do local r = W.firsts[i]; for _, x in ipairs({ r.ib, r.icon, r.name, r.meta, r.who }) do x:Hide() end end
        local gH = math.max(fy + 8, 120)

        local firstAt, classMax = {}, {}
        if EKO and EKO.LevelFirsts then firstAt, classMax = EKO:LevelFirsts() end
        local levels = (EKO and EKO.LEVEL_FIRSTS) or { 20, 30, 40, 50, 60 }
        local lcw = (lW - 32) / 5
        for i, col in ipairs(W.lf) do
            local lvl = levels[i]
            local x = 16 + (i - 1) * lcw
            local f = lvl and firstAt[lvl]
            col.cap:ClearAllPoints(); col.cap:SetPoint("TOP", W.lfc, "TOPLEFT", x + lcw / 2, -70); col.cap:SetText(lvl and string.format(L["First to %d"], lvl) or "")
            col.name:ClearAllPoints(); col.name:SetPoint("TOP", col.cap, "BOTTOM", 0, -6); col.name:SetWidth(lcw - 8)
            col.name:SetText(f and colored(f.name, cls[f.name]) or ("|cff888888" .. L["no one yet"] .. "|r"))
            col.at:ClearAllPoints(); col.at:SetPoint("TOP", col.name, "BOTTOM", 0, -6); col.at:SetText(f and day(f.at) or "")
            if col.sep then col.sep:ClearAllPoints(); col.sep:SetPoint("TOPLEFT", W.lfc, "TOPLEFT", x, -64); col.sep:SetHeight(70) end
        end

        local CLASSES = (EKO and EKO.CLASSES) or { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
        local per = 5
        local ccw = (cW - 32) / per
        for i, col in ipairs(W.cls) do
            local c = CLASSES[i]
            local rowI, colI = math.floor((i - 1) / per), (i - 1) % per
            local x = 16 + colI * ccw + (rowI == 1 and ccw / 2 or 0)
            local yy = 58 + rowI * 92
            local coords = c and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[c]
            col.icon:ClearAllPoints(); col.icon:SetPoint("TOP", W.cfc, "TOPLEFT", x + ccw / 2, -yy)
            if coords then col.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
            local f = c and classMax[c]
            col.icon:SetDesaturated(f == nil); col.icon:SetAlpha(f and 1 or 0.5)
            local label = c and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c) or ""
            col.cls:ClearAllPoints(); col.cls:SetPoint("TOP", col.icon, "BOTTOM", 0, -4); col.cls:SetText(colored(label, c))
            col.name:ClearAllPoints(); col.name:SetPoint("TOP", col.cls, "BOTTOM", 0, -3); col.name:SetWidth(ccw - 4)
            col.name:SetText(f and f.name or ("|cff888888" .. L["open"] .. "|r"))
        end
        local cH = 58 + 2 * 92 + 4
        local rowH3 = math.max(gH, cH, 150)
        W.gf:ClearAllPoints(); W.gf:SetPoint("TOPLEFT", 0, -y); W.gf:SetSize(gW, rowH3)
        W.lfc:ClearAllPoints(); W.lfc:SetPoint("TOPLEFT", gW + 12, -y); W.lfc:SetSize(lW, rowH3)
        W.cfc:ClearAllPoints(); W.cfc:SetPoint("TOPLEFT", gW + 12 + lW + 12, -y); W.cfc:SetSize(cW, rowH3)
        y = y + rowH3 + 12

        -- your journal
        local mine = J:Mine()
        local my = 58
        W.mjNone:SetShown(#mine == 0)
        local maxN = math.min(#mine, 200)
        for i = 1, maxN do
            local e = mine[i]
            local r = H.mrow(i)
            r.dot:ClearAllPoints(); r.dot:SetPoint("TOPLEFT", 22, -(my + 4))
            r.date:ClearAllPoints(); r.date:SetPoint("TOPLEFT", 46, -my); r.date:SetText(shortDay(e.at))
            r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", 170, -my)
            if e.type == "dungeon.clear" then
                r.text:SetText(string.format(L["Cleared %s"], e.data.dungeonName or e.data.dungeonId or "?")
                    .. "  |cff9a9a9a(" .. string.format(L["%d bosses"], e.data.bosses or 0) .. ")|r")
                r.text:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3])
            else
                local lvl = e.type == "member.level60" and (GuildOS.Client.maxLevel or 60) or (e.data.level or 0)
                r.text:SetText(string.format(L["You reached level %d"], lvl)); r.text:SetTextColor(K.GOLD[1], K.GOLD[2], K.GOLD[3])
            end
            r.dot:Show(); r.date:Show(); r.text:Show()
            my = my + 30
        end
        for i = maxN + 1, #W.mine do local r = W.mine[i]; r.dot:Hide(); r.date:Hide(); r.text:Hide() end
        W.rail:SetShown(maxN > 1)
        if maxN > 1 then W.rail:ClearAllPoints(); W.rail:SetPoint("TOPLEFT", 26, -62); W.rail:SetHeight((maxN - 1) * 30) end
        local mH = math.max(my + 12, 100)
        W.mj:ClearAllPoints(); W.mj:SetPoint("TOPLEFT", 0, -y); W.mj:SetSize(width, mH)
        y = y + mH + 8
        content:SetHeight(y)
    end

    refresh = function()
        if not parent:IsVisible() then return end
        local ok, err = pcall(H.paint)
        if not ok then W.weekHead:SetText("|cffff5555" .. tostring(err) .. "|r") end
    end
    if GuildOS.EKO then GuildOS.EKO.journalRefresh = function() refresh() end end
    parent:HookScript("OnShow", function() refresh(); C_Timer.After(0.05, refresh) end)
    scroll:HookScript("OnSizeChanged", function() refresh() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(parent, function() refresh() end) end
    C_Timer.After(0.05, refresh)
    return refresh
end
