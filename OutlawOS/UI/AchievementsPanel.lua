----------------------------------------------------------------------
-- Guild OS - The Achievements tab (issue #216, guildos.me #245)
-- The guild's renown, what is nearest to done, and what it earned. Modules/Achievements.lua answers;
-- this draws. WoW: Forever only: the Guild tab's Achievements sub-tab since issue #367, offered only
-- where the feature exists and is on (UI/CommunityPanel.lua, UI/Features.lua).
--
-- "Insignia and collection" (#373): the insignia and the renown head the screen, with the points as
-- its metric; what is nearest to done is a row of cards; and what was earned reads as a collection:
-- a numbered series on one row of tier pills (with the tier being worked on shown dim after them),
-- "Prefix: part" titles under their prefix, the rest a row each.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

local function day(t) return date("%Y-%m-%d", t) end   -- the reader's own day

-- GAP and the gutter are the shared grid's (#371); a test's stand-in UI carries neither.
local GAP = type(UI.GAP) == "number" and UI.GAP or 8
local GUTTER = type(UI.SCROLL_GUTTER) == "number" and UI.SCROLL_GUTTER or 12
local SECTION_SPACE = 20   -- over a later section title: its rule sits 12px above it
local ROW_GAP = 6
local COL_W = 80           -- the right-hand column: a date

local INSIGNIA = 64        -- the renown insignia, the screen's one picture (#373)
local INSIGNIA_GAP = 12
local CHIP_MIN = 34        -- as UI:CreateMetricChip sizes it: never narrower than this

local CARD_MIN = 200       -- a nearest card is never narrower; the row takes as many as fit
local CARD_PAD = 10
local TITLE_H = 30         -- two lines of 12px: every card keeps room for two, so the bars line up
local NUM_H = 13           -- a line of the mono number font
local BAR_H = 8
local CARD_H = CARD_PAD + TITLE_H + GAP + NUM_H + CARD_PAD
local CARD_H_ONE = CARD_PAD + 16 + GAP + NUM_H + CARD_PAD   -- a card whose title is one line

local NAME_W = 200         -- a series' or a group's name, so their pills and parts start in one column
local NAME_SHARE = 0.4     -- at most this much of a narrow screen
local PILL_H = 16          -- UI:CreateBadge's height
local PILL_GAP = 4
local NEW_W = 40           -- the "New" mark on a row earned in the last week
local WHO_W = 120          -- who earned it, beside the date
local RIGHT_RES = COL_W + GAP + NEW_W + GAP + WHO_W   -- the right-hand columns a row's text leaves clear
local PARTS_SHOWN = 4      -- a group's parts on its row; the rest are in its tooltip
local NEW_DAYS = 7 * 86400
local TITLE_ONE_MAX = 20   -- a nearest title taller than this wraps onto a second line

----------------------------------------------------------------------
-- The collection (#373), a pure function of what Achievements:Earned() and :Next() return, so the
-- harness (tools/achievements-layout.lua) can hold it to the real titles.
----------------------------------------------------------------------

-- Tiers in roman numerals. Series run short (I to III in the real data), so I, V and X are enough, and
-- a numeral written any way but the canonical one ("IIII", "VX") is a word, not a tier.
local NUMERALS = { { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } }
local VALUE = { I = 1, V = 5, X = 10 }

local function roman(n)
    local out = {}
    for _, p in ipairs(NUMERALS) do
        while n >= p[1] do
            out[#out + 1] = p[2]
            n = n - p[1]
        end
    end
    return table.concat(out)
end

-- "Biblioteca Viva II" -> "Biblioteca Viva", 2; anything else -> nil.
local function tierOf(title)
    local name, numeral = tostring(title or ""):match("^(.-)%s+([IVX]+)%s*$")
    if not name or name == "" then return nil end
    local n, prev = 0, 0
    for i = #numeral, 1, -1 do
        local v = VALUE[numeral:sub(i, i)]
        if v < prev then n = n - v else n, prev = n + v, v end
    end
    if n < 1 or roman(n) ~= numeral then return nil end
    return name, n
end

-- What was earned, as rows, the most recently added to first:
--   { kind = "series", name, tiers = { { n, label, entry } ... } ascending, following = { n, label, entry } or nil, at }
--   { kind = "group",  name = prefix, parts = { ... } in the order they were earned, partEntries (alike), at }
--   { kind = "single", name = title, entry, at }
-- Each `entry` is the achievement as Earned()/Next() gave it, for its tooltip (#373).
-- `at` is the newest of the row's. `following` is the series' next tier when Next() holds it.
function GuildOS:AchievementCollection(earned, nearest)
    -- The tiers being worked on, by series.
    local working = {}
    for _, e in ipairs(nearest or {}) do
        local name, n = tierOf(e.title)
        if name then
            working[name] = working[name] or {}
            table.insert(working[name], { n = n, entry = e })
        end
    end

    local rows, byKey = {}, {}
    earned = earned or {}
    -- Oldest first, so a group's parts read in the order they were earned; `order` keeps the list's
    -- own place (newest first) to break a tie between rows of the same day.
    for i = #earned, 1, -1 do
        local e = earned[i]
        local title = tostring(e.title or "")
        local at = tonumber(e.at) or 0
        local name, n = tierOf(title)
        local prefix, part
        if not name then prefix, part = title:match("^(.-):%s+(.+)$") end
        if prefix == "" then prefix = nil end
        local key = (name and "series:" .. name) or (prefix and "group:" .. prefix) or nil
        local row = key and byKey[key]
        if not row then
            row = { at = at, order = i }
            if name then
                row.kind, row.name, row.tiers, row.has = "series", name, {}, {}
            elseif prefix then
                row.kind, row.name, row.parts, row.partEntries, row.has = "group", prefix, {}, {}, {}
            else
                row.kind, row.name, row.entry = "single", title, e
            end
            rows[#rows + 1] = row
            if key then byKey[key] = row end
        end
        row.at = math.max(row.at, at)
        row.order = math.min(row.order, i)
        if row.kind == "series" and not row.has[n] then
            row.has[n] = true
            row.tiers[#row.tiers + 1] = { n = n, label = roman(n), entry = e }
        elseif row.kind == "group" and not row.has[part] then
            row.has[part] = true
            row.parts[#row.parts + 1] = part
            row.partEntries[#row.partEntries + 1] = e
        end
    end

    for _, row in ipairs(rows) do
        if row.kind == "series" then
            table.sort(row.tiers, function(a, b) return a.n < b.n end)
            local top = row.tiers[#row.tiers].n
            -- The tier that comes next: the lowest one past what was earned that Next() is counting.
            for _, w in ipairs(working[row.name] or {}) do
                if w.n > top and (not row.following or w.n < row.following.n) then
                    row.following = { n = w.n, label = roman(w.n), entry = w.entry }
                end
            end
        end
        row.has = nil
    end
    table.sort(rows, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.order < b.order
    end)
    return rows
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------

-- A member's name in their class colour, from the roster this client keeps; the key's name otherwise.
local function memberName(key)
    local m = GuildOS.db and GuildOS.db.members and GuildOS.db.members[key]
    local name = (type(m) == "table" and m.name) or tostring(key):match("^([^-]+)") or tostring(key)
    local cls = type(m) == "table" and m.class
    if cls then
        local r, g, b = GuildOS:GetClassColor(cls)
        if r then return string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, name) end
    end
    return name
end

-- An achievement in the game's tooltip (#373, as approved): its title, what it asks when the site sends
-- that, then when and by whom it was earned, or how far along it is.
local function showTip(owner, e)
    if not (GameTooltip and type(e) == "table") then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.title or "", GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)
    if type(e.rule) == "string" and e.rule ~= "" then
        GameTooltip:AddLine(e.rule, GuildOS.Tip.textSoft.r, GuildOS.Tip.textSoft.g, GuildOS.Tip.textSoft.b, true)
    end
    local target = tonumber(e.target)
    if target and target > 0 then
        local current = math.floor(tonumber(e.current) or 0)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("%d / %d  (%d%%)", current, math.floor(target), math.floor(current / target * 100 + 0.5)),
            C.text.r, C.text.g, C.text.b)
    elseif (tonumber(e.at) or 0) > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["Earned %s"], day(e.at)), GuildOS.Tip.label.r, GuildOS.Tip.label.g, GuildOS.Tip.label.b)
        if e.key then GameTooltip:AddLine(string.format(L["by %s"], memberName(e.key)), GuildOS.Tip.label.r, GuildOS.Tip.label.g, GuildOS.Tip.label.b) end
    end
    GameTooltip:Show()
end

-- A group's tooltip ("Desbravadores"): its name, then each part with the day it was earned.
local function showGroupTip(owner, row)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(row.name or "", GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)
    for i, part in ipairs(row.parts or {}) do
        local e = row.partEntries and row.partEntries[i]
        local at = e and tonumber(e.at) or 0
        GameTooltip:AddDoubleLine(part, at > 0 and day(at) or "", GuildOS.Tip.textSoft.r, GuildOS.Tip.textSoft.g, GuildOS.Tip.textSoft.b,
            C.label.r, C.label.g, C.label.b)
    end
    GameTooltip:Show()
end

local function hideTip() if GameTooltip then GameTooltip:Hide() end end

-- Frames made as the screen needs them and kept: a redraw takes them again instead of making more.
local function newPool(make)
    local pool = { items = {}, used = 0 }
    function pool:Take()
        self.used = self.used + 1
        local item = self.items[self.used]
        if not item then
            item = make()
            self.items[self.used] = item
        end
        item:ClearAllPoints()
        item:Show()
        return item
    end
    function pool:Reset()
        for _, item in ipairs(self.items) do item:Hide() end
        self.used = 0
    end
    return pool
end

function GuildOS:CreateAchievementsPanel(parent)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.CreateAchievementsPanelArt then
        return GuildOS:CreateAchievementsPanelArt(parent)
    end
    local scroll, content = UI:CreateScrollFrame(parent, "GuildOSAchievementsScroll")
    scroll:SetPoint("TOPLEFT", 0, -GAP)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    -- The content keeps the list's width, less the scroll bar's gutter: every line hangs from both of
    -- its top corners, never from a width read while the tab was hidden.
    UI:BindScrollChildWidth(scroll, content)

    -- The width to lay the cards and the pills out in, read on every draw (on show and on every resize,
    -- #373). A tab built hidden reads 0: then the cards stack, hung by both sides, until it is shown.
    local function width()
        local w = scroll:GetWidth()
        return (type(w) == "number" and w > GUTTER + 1) and (w - GUTTER) or 0
    end

    -- What the screen keeps between draws: the nearest order, the earned search, and which sections
    -- are folded away (a click on a section's title folds it, #18).
    local refresh
    local nearSort = "closest"
    local query = ""
    local collapsed = { nearest = false, earned = false }

    -- The header (#373): the insignia, its title (or the guild's name) with the renown under it, and
    -- the points as the screen's metric on the right.
    local insignia = content:CreateTexture(nil, "ARTWORK")
    insignia:SetSize(INSIGNIA, INSIGNIA)
    insignia:Hide()
    local nameFS = UI:CreateTitle(content, "", 18)
    nameFS:SetJustifyH("LEFT")
    local renownFS = UI:CreateText(content, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    renownFS:SetJustifyH("LEFT")
    local chip = UI:CreateMetricChip(content, "", L["points"])
    chip:Hide()
    -- What the number counts, on hover (#19).
    chip:EnableMouse(true)
    chip:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["Points earned from achievements."], GuildOS.Tip.textSoft.r, GuildOS.Tip.textSoft.g, GuildOS.Tip.textSoft.b, true)
        GameTooltip:Show()
    end)
    chip:SetScript("OnLeave", hideTip)
    -- The chip sizes itself to the value it was made with; the points change after that.
    local function fitChip()
        local v, l = chip.value, chip.label
        if type(v) ~= "table" or type(l) ~= "table" then return end   -- a test's stand-in UI
        chip:SetWidth(math.max(CHIP_MIN, v:GetStringWidth() or 0, l:GetStringWidth() or 0))
    end

    -- A later section in a frame of its own, so the title and the rule over it hide together.
    local function section(text)
        local box = CreateFrame("Frame", nil, content)
        box.title = UI:CreateSectionTitle(box, text)
        box.title:SetPoint("TOPLEFT", 0, 0)
        return box
    end
    local nearHead, earnedHead = section(L["NEAREST"]), section(L["EARNED"])

    local function clickable(box, key)
        box:EnableMouse(true)
        box:SetScript("OnMouseUp", function()
            collapsed[key] = not collapsed[key]
            GuildOS:SafeCall(refresh)
        end)
    end
    clickable(nearHead, "nearest")
    clickable(earnedHead, "earned")

    -- The nearest order: closest to done first, or as the site sent them (#10).
    local nearSortBtn = UI:CreateButton(nearHead, L["Sort: closest first"], 160, 20)
    nearSortBtn:SetPoint("TOPRIGHT", nearHead, "TOPRIGHT", 0, 0)
    nearSortBtn:SetScript("OnClick", function()
        nearSort = nearSort == "closest" and "asSent" or "closest"
        GuildOS:SafeCall(refresh)
    end)

    -- The earned search: the achievements whose title has its text (#11).
    local searchBox = UI:CreateInput(content, 220, 20, { placeholder = L["Search achievements..."] })
    searchBox:Hide()

    local texts = newPool(function() return UI:CreateText(content, "", 12) end)
    local numbers = newPool(function()
        local fs = UI:CreateText(content, "", 12)   -- a little larger than the labels (#4)
        GuildOS:ApplyFont(fs, nil, "tableNum")
        return fs
    end)
    -- A pill shows its tier's tooltip; above the row's own hover area, so the pill wins under the cursor.
    local pills = newPool(function()
        local p = UI:CreateBadge(content, "")
        p:SetFrameLevel((content:GetFrameLevel() or 1) + 2)
        p:EnableMouse(true)
        p:SetScript("OnEnter", function(self) showTip(self, self.entry) end)
        p:SetScript("OnLeave", hideTip)
        return p
    end)
    -- A row's hover area, under its text and pills: the row's tooltip anywhere else on it. It is tinted
    -- while the cursor is over it, so a row reads as something to point at (#6).
    local hits = newPool(function()
        local f = CreateFrame("Frame", nil, content)
        f:SetFrameLevel((content:GetFrameLevel() or 1) + 1)
        f:EnableMouse(true)
        f.hl = f:CreateTexture(nil, "BACKGROUND")
        f.hl:SetAllPoints(f)
        f.hl:SetColorTexture(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.18)
        f.hl:Hide()
        f:SetScript("OnLeave", function(self)
            self.hl:Hide()
            hideTip()
        end)
        return f
    end)
    -- A nearest card: a panel with the title (two lines at most), the bar, and how far along.
    local cards = newPool(function()
        local card = UI:CreatePanel(content)
        card:SetFrameLevel((content:GetFrameLevel() or 1) + 1)   -- before its children, so they sit on it
        card.title = UI:CreateText(card, "", 12)
        card.title:SetPoint("TOPLEFT", CARD_PAD, -CARD_PAD)
        card.title:SetPoint("TOPRIGHT", -CARD_PAD, -CARD_PAD)
        card.title:SetJustifyH("LEFT")
        card.title:SetJustifyV("TOP")
        card.title:SetWordWrap(true)
        if card.title.SetMaxLines then card.title:SetMaxLines(2) end
        card.count = UI:CreateText(card, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        GuildOS:ApplyFont(card.count, nil, "tableNum")
        card.count:SetPoint("BOTTOMRIGHT", -CARD_PAD, CARD_PAD)
        card.count:SetJustifyH("RIGHT")
        card.bar = UI:CreateProgressBar(card, CARD_MIN, BAR_H)
        card:EnableMouse(true)
        card:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)   -- lights its edge (#6)
            showTip(self, self.entry)
        end)
        card:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
            hideTip()
        end)
        return card
    end)
    -- A hidden-width measure for a title's wrap: it sits at zero alpha, so only its height is read (#1).
    local measure = UI:CreateText(content, "", 12)
    measure:SetWordWrap(true)
    measure:SetAlpha(0)
    -- What the harness reads back: the cards and the earned rows as drawn.
    content.cards, content.rows = {}, {}

    local y = 0

    local function take(pool, col)
        local fs = pool:Take()
        fs:SetTextColor(col.r, col.g, col.b)
        fs:SetWidth(0)
        fs:SetJustifyH("LEFT")
        return fs
    end

    -- A section's title: its count, and a sign that it folds (+ folded, - open).
    local function heading(box, text, count, key)
        box.title:SetText(string.format("%s %s", collapsed[key] and "+" or "-", string.format(L["%s (%d)"], text, count)))
        y = y + SECTION_SPACE
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", 0, -y)
        box:SetPoint("TOPRIGHT", 0, -y)
        local h = box.title:GetStringHeight() or 14
        box:SetHeight(h)
        box:Show()
        y = y + h + GAP
    end

    -- A line across the content, wrapped.
    local function line(text, col)
        local fs = take(texts, col)
        fs:SetPoint("TOPLEFT", 0, -y)
        fs:SetPoint("TOPRIGHT", 0, -y)
        fs:SetText(text)
        y = y + (fs:GetStringHeight() or 14) + ROW_GAP
    end

    local function header(A, level, points)
        local tex, title = A:Insignia()
        local guild = GetGuildInfo and GetGuildInfo("player")
        local renown = string.format(L["Renown %d"], level)
        -- The heading is the insignia's title, else the guild's name; with neither, the renown alone.
        local name = title or guild
        local top = y

        chip:SetValue(tostring(points or 0))
        fitChip()
        chip:ClearAllPoints()
        chip:SetPoint("TOPRIGHT", 0, -top)
        chip:Show()
        local chipW = chip:GetWidth() or CHIP_MIN

        local x = 0
        if tex then
            insignia:SetTexture(tex)
            insignia:ClearAllPoints()
            insignia:SetPoint("TOPLEFT", 0, -top)
            insignia:Show()
            x = INSIGNIA + INSIGNIA_GAP
        end
        nameFS:SetText(name or renown)
        renownFS:SetText(renown)
        renownFS:SetShown(name ~= nil)
        -- Its width before its height: GetStringHeight measures the wrap at the width the title has now,
        -- and anchors set below would not be resolved yet (#373).
        local right = -(chipW + 2 * GAP)
        local avail = width() - x + right
        if avail > 1 then nameFS:SetWidth(avail) end
        local nameH = nameFS:GetStringHeight() or 20
        local textH = nameH + (name and 4 + (renownFS:GetStringHeight() or 14) or 0)
        -- Beside the insignia the two lines sit in its middle; without one, at the top.
        local textTop = top + (tex and math.max(0, math.floor((INSIGNIA - textH) / 2)) or 0)
        nameFS:ClearAllPoints()
        nameFS:SetPoint("TOPLEFT", x, -textTop)
        nameFS:SetPoint("TOPRIGHT", right, -textTop)
        nameFS:Show()
        renownFS:ClearAllPoints()
        renownFS:SetPoint("TOPLEFT", x, -(textTop + nameH + 4))
        renownFS:SetPoint("TOPRIGHT", right, -(textTop + nameH + 4))

        local chipH = chip:GetHeight() or 0
        y = top + math.max(tex and INSIGNIA or 0, textTop - top + textH, chipH)
    end

    -- The nearest, closest to done first unless the site's order is asked for (#10).
    local function progress(n)
        local t = tonumber(n.target) or 0
        if t <= 0 then return 0 end
        return (tonumber(n.current) or 0) / t
    end
    local function ordered(list)
        local out = {}
        for i, n in ipairs(list) do out[i] = { n = n, i = i, p = progress(n) } end
        if nearSort == "closest" then
            table.sort(out, function(a, b)
                if a.p ~= b.p then return a.p > b.p end
                return a.i < b.i
            end)
        end
        local res = {}
        for i, o in ipairs(out) do res[i] = o.n end
        return res
    end

    -- The nearest cards (#373): side by side as many as fit at CARD_MIN, wrapping onto more rows. A row
    -- is only as tall as its tallest card, so a card with a one-line title takes less room (#1).
    local function nearestCards(list)
        local W = width()
        local cols = W > 0 and math.max(1, math.floor((W + GAP) / (CARD_MIN + GAP))) or 1
        local cardW = W > 0 and math.floor((W - GAP * (cols - 1)) / cols) or nil
        local placed, rowH = {}, {}
        for i, n in ipairs(list) do
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            local card = cards:Take()
            card.entry = n
            card.title:SetText(n.title)
            if cardW then card:SetWidth(cardW) end

            local current, target = tonumber(n.current) or 0, tonumber(n.target) or 0
            local pct = target > 0 and math.floor(current / target * 100 + 0.5) or 0
            card.count:SetText(string.format("%d / %d  %d%%", math.floor(current), math.floor(target), pct))

            local two = true
            if cardW then
                measure:SetWidth(cardW - 2 * CARD_PAD)
                measure:SetText(n.title)
                two = (measure:GetStringHeight() or 0) > TITLE_ONE_MAX
            end
            rowH[row] = math.max(rowH[row] or 0, two and CARD_H or CARD_H_ONE)
            placed[#placed + 1] = { card = card, col = col, row = row }
        end

        local rows = math.ceil(#list / cols)
        local tops, acc = {}, 0
        for r = 0, rows - 1 do
            tops[r] = acc
            acc = acc + (rowH[r] or CARD_H) + GAP
        end

        for _, p in ipairs(placed) do
            local card = p.card
            local h = rowH[p.row]
            local top = y + tops[p.row]
            card:ClearAllPoints()
            if cardW then
                card:SetPoint("TOPLEFT", p.col * (cardW + GAP), -top)
            else
                card:SetPoint("TOPLEFT", 0, -top)
                card:SetPoint("TOPRIGHT", 0, -top)
            end
            card:SetHeight(h)
            -- The bar sits above the count, a set width so the fill is measured against the bar as drawn.
            local countW = card.count:GetStringWidth() or 0
            local bar = card.bar
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOMLEFT", CARD_PAD, CARD_PAD + math.floor((NUM_H - BAR_H) / 2))
            if cardW then
                bar:SetWidth(math.max(1, cardW - 2 * CARD_PAD - countW - GAP))
            else
                bar:SetPoint("RIGHT", card.count, "LEFT", -GAP, 0)
            end
            bar:SetProgress(progress(card.entry))
            content.cards[#content.cards + 1] = card
        end
        if rows > 0 then y = y + acc - GAP + ROW_GAP end
    end

    -- The member who earned the newest tier or part of a row, for the name beside its date (#8).
    local function newest(r)
        local best
        local function consider(e)
            if e and (not best or (e.at or 0) > (best.at or 0)) then best = e end
        end
        if r.kind == "single" then
            consider(r.entry)
        elseif r.kind == "series" then
            for _, t in ipairs(r.tiers) do consider(t.entry) end
        else
            for _, e in ipairs(r.partEntries or {}) do consider(e) end
        end
        return best
    end

    -- The earned achievements whose title has the search text (plain, case-blind).
    local function matching(list, q)
        if q == "" then return list end
        local out = {}
        for _, e in ipairs(list) do
            if tostring(e.title or ""):lower():find(q, 1, true) then out[#out + 1] = e end
        end
        return out
    end

    -- One earned row: the date on the right always; before it the name of who earned it, and the New
    -- mark for the last week (#8, #13). On the left a single title, or a name followed by the series'
    -- tier pills or the group's parts (#16 shortens a long group to PARTS_SHOWN then "+N more").
    local function earnedRow(r, W)
        local drawn = { row = r, pills = {} }
        local dateFS = take(numbers, C.textSoft)
        dateFS:SetPoint("TOPRIGHT", 0, -y)
        dateFS:SetWidth(COL_W)
        dateFS:SetJustifyH("RIGHT")
        dateFS:SetText(r.at > 0 and day(r.at) or "")
        drawn.date = dateFS

        local who = newest(r)
        local whoFS = take(texts, C.label)
        whoFS:SetPoint("TOPRIGHT", -(COL_W + GAP), -y)
        whoFS:SetWidth(WHO_W)
        whoFS:SetJustifyH("RIGHT")
        whoFS:SetWordWrap(false)   -- one line: a long name no longer breaks onto a second
        whoFS:SetText(who and who.key and memberName(who.key) or "")
        drawn.who = whoFS

        local now = (GetServerTime and GetServerTime()) or time()
        if r.at > 0 and now - r.at <= NEW_DAYS then
            local newFS = take(texts, C.ok)
            newFS:SetPoint("TOPRIGHT", -(COL_W + GAP + WHO_W + GAP), -y)
            newFS:SetWidth(NEW_W)
            newFS:SetJustifyH("RIGHT")
            newFS:SetText(L["New"])
            drawn.new = newFS
        end

        local title = take(texts, C.text)
        title:SetText(r.name)
        drawn.name = title
        local h
        if r.kind == "single" then
            title:SetPoint("TOPLEFT", 0, -y)
            title:SetPoint("TOPRIGHT", -RIGHT_RES, -y)
            h = title:GetStringHeight() or 14
        else
            local nameW = W > 0 and math.min(NAME_W, math.floor(W * NAME_SHARE)) or NAME_W
            title:SetPoint("TOPLEFT", 0, -y)
            title:SetWidth(nameW)
            h = title:GetStringHeight() or 14
            local x = nameW + GAP
            if r.kind == "group" then
                local shown = {}
                for i = 1, math.min(#r.parts, PARTS_SHOWN) do shown[i] = r.parts[i] end
                local more = #r.parts - #shown
                local text = table.concat(shown, " · ")
                if more > 0 then text = text .. "  " .. string.format(L["+%d more"], more) end
                local parts = take(texts, C.textSoft)
                parts:SetPoint("TOPLEFT", x, -y)
                parts:SetPoint("TOPRIGHT", -RIGHT_RES, -y)
                parts:SetText(text)
                drawn.parts = parts
                h = math.max(h, parts:GetStringHeight() or 14)
            else
                -- Earned tiers in text on a lineHi frame; the one being worked on in label on a line
                -- frame, dim beside them, so the collection shows what comes next. No gold: a pill is
                -- not a selection.
                local tiers = {}
                for _, t in ipairs(r.tiers) do tiers[#tiers + 1] = { label = t.label, earned = true, entry = t.entry } end
                if r.following then
                    tiers[#tiers + 1] = { label = r.following.label, earned = false, entry = r.following.entry }
                end
                local avail = W > 0 and (W - x - RIGHT_RES) or math.huge
                local px, py = x, 0
                for _, t in ipairs(tiers) do
                    local pill = pills:Take()
                    pill:SetText(t.label, t.earned and C.text or C.label)
                    if t.earned then
                        -- A finished tier is filled as well as framed, so it reads apart from the next one (#5).
                        pill:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
                        pill:SetBackdropColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.35)
                    end
                    local pw = pill:GetWidth() or PILL_H
                    if px > x and px + pw > x + avail then px, py = x, py + PILL_H + PILL_GAP end
                    pill:SetPoint("TOPLEFT", px, -(y + py) + 1)   -- 1px up: centred on the 12px name
                    pill.earned = t.earned
                    pill.entry = t.entry
                    drawn.pills[#drawn.pills + 1] = pill
                    px = px + pw + PILL_GAP
                end
                h = math.max(h, py + PILL_H - 1)
            end
        end
        -- The row's tooltip: a single's own, a series' newest tier, or a group's parts with their days.
        local hit = hits:Take()
        hit.hl:Hide()
        hit:SetPoint("TOPLEFT", 0, -y)
        hit:SetPoint("TOPRIGHT", 0, -y)
        hit:SetHeight(math.max(h, 14))
        hit:SetScript("OnEnter", function(self)
            self.hl:Show()
            if r.kind == "group" then showGroupTip(self, r)
            else showTip(self, r.kind == "single" and r.entry or (r.tiers[#r.tiers] or {}).entry) end
        end)
        drawn.hit = hit
        content.rows[#content.rows + 1] = drawn
        y = y + math.max(h, 14) + ROW_GAP
    end

    function refresh()
        local A = GuildOS.Achievements
        if not A then return end
        texts:Reset()
        numbers:Reset()
        pills:Reset()
        hits:Reset()
        cards:Reset()
        insignia:Hide()
        nameFS:Hide()
        renownFS:Hide()
        chip:Hide()
        nearHead:Hide()
        earnedHead:Hide()
        nearSortBtn:Hide()
        content.cards, content.rows = {}, {}
        y = 0

        local level, points = A:Renown()
        if not level then
            searchBox:Hide()
            line(L["Achievements come from guildos.me: the web companion brings them here when your guild has them."], C.textSoft)
            content:SetHeight(math.max(1, y))
            return
        end
        header(A, level, points)

        -- How to read the page, and how fresh it is: the site's upload time (#20), when it is recent enough
        -- to be read at all.
        line(L["Hover for details. A dim pill is the next tier."], C.label)
        local block = GuildOS.CompanionImport and GuildOS.CompanionImport:GuildBlock()
        local at = block and tonumber(block.at) or nil
        if at and at > 0 then line(string.format(L["Synced %s"], date("%Y-%m-%d %H:%M", at)), C.label) end

        local nearest = A:Next()
        local earned = A:Earned()
        -- The newest earned, for the line under the header (#7).
        local last
        for _, e in ipairs(earned) do
            if e.at > 0 and (not last or e.at > last.at) then last = e end
        end
        if last then line(string.format(L["Last earned: %s, %s"], last.title, day(last.at)), C.label) end

        if #nearest > 0 then
            heading(nearHead, L["NEAREST"], #nearest, "nearest")
            nearSortBtn.label:SetText(nearSort == "closest" and L["Sort: closest first"] or L["Sort: as sent"])
            nearSortBtn:Show()
            if not collapsed.nearest then nearestCards(ordered(nearest)) end
        end

        heading(earnedHead, L["EARNED"], #earned, "earned")
        if collapsed.earned then
            searchBox:Hide()
        else
            searchBox:ClearAllPoints()
            searchBox:SetPoint("TOPLEFT", 0, -y)
            searchBox:Show()
            y = y + 20 + ROW_GAP
            if #earned == 0 then
                line(L["Nothing earned yet."], C.textSoft)
            else
                local shown = matching(earned, query)
                if #shown == 0 then
                    line(L["No achievements match that search."], C.textSoft)
                else
                    local W = width()
                    local month
                    for _, r in ipairs(GuildOS:AchievementCollection(shown, nearest)) do
                        -- A month's heading the first time its month comes up (#12).
                        local m = r.at > 0 and date("%Y-%m", r.at) or nil
                        if m and m ~= month then
                            month = m
                            line(date("%B %Y", r.at), C.label)
                        end
                        earnedRow(r, W)
                    end
                end
            end
        end
        content:SetHeight(math.max(1, y))
    end

    searchBox:HookScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        query = strtrim(self:GetText() or ""):lower()
        GuildOS:SafeCall(refresh)
    end)

    parent:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    scroll:HookScript("OnSizeChanged", function() if parent:IsShown() then GuildOS:SafeCall(refresh) end end)
    GuildOS:SafeCall(refresh)
    return refresh
end

----------------------------------------------------------------------
-- The art version (OutlawOS look): the insignia card, the nearest cards with a picture each, and the
-- earned list in one framed table: months, a row per achievement, a series opening onto its tiers.
-- The pictures are the game's own icons, picked by the words in a title (the site sends no art).
----------------------------------------------------------------------
local ACH_ICONS = {
    { "workshop", "Trade_BlackSmithing" }, { "craft", "INV_Hammer_20" }, { "house", "INV_Box_02" }, { "party", "INV_Box_02" },
    { "class", "INV_Misc_Book_11" }, { "race", "Ability_Rogue_Sprint" }, { "finish", "Ability_Rogue_Sprint" },
    { "ninth", "Ability_Rogue_Sprint" }, { "onyxia", "INV_Misc_Head_Dragon_01" }, { "ready for", "Ability_Warrior_BattleShout" },
    { "library", "INV_Misc_Book_09" }, { "banner", "INV_BannerPVP_02" }, { "charter", "INV_Misc_Note_01" },
    { "signed", "INV_Misc_Note_01" }, { "explor", "INV_Misc_Map_01" }, { "trailblaz", "INV_Misc_Map_01" },
    { "pioneer", "INV_Misc_Map_01" }, { "excavation", "INV_Misc_Map_01" }, { "thanes", "INV_Misc_Map_01" },
    { "lothar", "Spell_Holy_SealOfMight" }, { "sixty", "Spell_Holy_SurgeOfLight" }, { "first ten", "INV_Misc_GroupNeedMore" },
    { "blood", "Spell_Holy_PowerWordShield" }, { "nine lives", "Spell_Holy_Resurrection" }, { "ship", "INV_Misc_Spyglass_02" },
    { "dalaran", "Spell_Holy_Resurrection" }, { "forever", "Spell_Holy_SealOfMight" },
}
local function achIcon(title)
    local t = tostring(title or ""):lower()
    for _, p in ipairs(ACH_ICONS) do
        if t:find(p[1], 1, true) then return "Interface\\Icons\\" .. p[2] end
    end
    return "Interface\\Icons\\INV_Jewelry_Talisman_01"
end

function GuildOS:CreateAchievementsPanelArt(parent)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, ROW = 30, DOT = "  \194\183  " }
    local S = { sort = "closest", query = "", month = "all", fold = {}, open = {}, off = 0 }
    local W, H = {}, {}
    local refresh

    function H.T(p, size, col, kind, justify)
        local f = p:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(f, size, "", kind) else Art.RefFont(f, size) end
        if col then f:SetTextColor(col[1], col[2], col[3]) end
        f:SetJustifyH(justify or "LEFT"); f:SetWordWrap(false)
        f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.9)
        return f
    end
    function H.btn(p, w, h, tex, label, size)
        local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 15, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        return b
    end
    function H.drop(p, w, label)
        local b = H.btn(p, w, 30, "ld_btn_dark", label, 15)
        b.label:ClearAllPoints(); b.label:SetPoint("CENTER", -8, 0)
        local ar = b:CreateTexture(nil, "ARTWORK"); ar:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); ar:SetSize(14, 14); ar:SetPoint("RIGHT", -10, -3)
        return b
    end
    function H.fold(p, key, label)
        local b = CreateFrame("Button", nil, p); b:SetSize(220, 30)
        b.arrow = b:CreateTexture(nil, "ARTWORK"); b.arrow:SetSize(16, 16); b.arrow:SetPoint("LEFT", 4, 0)
        b.label = H.T(b, 20, K.GOLD, "serifBold"); b.label:SetPoint("LEFT", 28, 0)
        b:SetScript("OnClick", function() S.fold[key] = not S.fold[key]; refresh() end)
        function b:Paint(text)
            self.label:SetText(text)
            self.arrow:SetTexture(S.fold[key] and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
            self:SetWidth((self.label:GetStringWidth() or 150) + 40)
        end
        return b
    end
    function H.shortDay(t) return date("%b ", t) .. tonumber(date("%d", t)) end

    ------------------------------------------------------------------ the header
    local hd = Art.Ornate(parent, 24); hd:SetPoint("TOPLEFT", 12, -8); hd:SetPoint("TOPRIGHT", -12, -8); hd:SetHeight(112)
    W.hd = hd
    W.ins = hd:CreateTexture(nil, "ARTWORK"); W.ins:SetSize(92, 92); W.ins:SetPoint("LEFT", 16, 0)
    W.name = H.T(hd, 30, K.CREAM, "serifBold"); W.name:SetPoint("TOPLEFT", 124, -14)
    W.l1 = H.T(hd, 14, K.SOFT); W.l1:SetPoint("TOPLEFT", W.name, "BOTTOMLEFT", 0, -6)
    W.l2 = H.T(hd, 14, K.SOFT); W.l2:SetPoint("TOPLEFT", W.l1, "BOTTOMLEFT", 0, -3)
    W.l3 = H.T(hd, 14, K.SOFT); W.l3:SetPoint("TOPLEFT", W.l2, "BOTTOMLEFT", 0, -3)
    W.pts = H.T(hd, 44, K.GOLD, "serifBold", "RIGHT"); W.pts:SetPoint("TOPRIGHT", -24, -12)
    W.ptsCap = H.T(hd, 18, K.GOLD, "serif", "RIGHT"); W.ptsCap:SetPoint("TOPRIGHT", W.pts, "BOTTOMRIGHT", 0, -2); W.ptsCap:SetText(L["points"])
    local ptsHit = CreateFrame("Frame", nil, hd); ptsHit:SetPoint("TOPRIGHT", -16, -8); ptsHit:SetSize(140, 90); ptsHit:EnableMouse(true)
    ptsHit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine(L["Points earned from achievements."], 1, 1, 1, true); GameTooltip:Show()
    end)
    ptsHit:SetScript("OnLeave", hideTip)
    local insHit = CreateFrame("Frame", nil, hd); insHit:SetAllPoints(W.ins); insHit:EnableMouse(true)
    insHit:SetScript("OnEnter", function(self)
        local A = GuildOS.Achievements
        local level = A and A:Renown()
        if not level then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(W.name:GetText() or "", 1, 0.82, 0.2)
        GameTooltip:AddLine(string.format(L["Renown %d"], level), 1, 1, 1)
        GameTooltip:AddLine(L["The guild's renown rises with the points its achievements bring."], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    insHit:SetScript("OnLeave", hideTip)
    W.none = H.T(parent, 17, K.SOFT, nil, "CENTER"); W.none:SetPoint("TOP", hd, "BOTTOM", 0, -40); W.none:SetWordWrap(true); W.none:SetWidth(700)

    ------------------------------------------------------------------ nearest
    W.nearFold = H.fold(parent, "nearest")
    W.sortB = H.drop(parent, 170, "")
    W.sortB:SetScript("OnClick", function() S.sort = S.sort == "closest" and "sent" or "closest"; refresh() end)
    W.cards = {}
    function H.card(i)
        if W.cards[i] then return W.cards[i] end
        local c = Art.Ornate(parent, 18)
        c:EnableMouse(true)
        c.ib = c:CreateTexture(nil, "ARTWORK"); c.ib:SetColorTexture(0.75, 0.58, 0.32, 0.9); c.ib:SetSize(66, 66); c.ib:SetPoint("LEFT", 12, 0)
        c.icon = c:CreateTexture(nil, "ARTWORK", nil, 2); c.icon:SetSize(62, 62); c.icon:SetPoint("CENTER", c.ib); c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        c.title = H.T(c, 16, K.CREAM); c.title:SetPoint("TOPLEFT", c.ib, "TOPRIGHT", 12, -6); c.title:SetPoint("RIGHT", -12, 0)
        c.track = c:CreateTexture(nil, "ARTWORK"); c.track:SetColorTexture(0, 0, 0, 0.6); c.track:SetHeight(8)
        c.track:SetPoint("LEFT", c.ib, "RIGHT", 12, 2); c.track:SetPoint("RIGHT", -14, 0)
        c.fill = c:CreateTexture(nil, "ARTWORK", nil, 2); c.fill:SetTexture(Art.Tex("tv_bar")); c.fill:SetHeight(8); c.fill:SetPoint("LEFT", c.track, "LEFT")
        c.pct = H.T(c, 16, K.CREAM, nil, "RIGHT"); c.pct:SetPoint("BOTTOMRIGHT", -14, 12)
        c.count = H.T(c, 16, K.CREAM, nil, "RIGHT"); c.count:SetPoint("RIGHT", c.pct, "LEFT", -18, 0)
        c:SetScript("OnEnter", function(self) showTip(self, self.entry) end)
        c:SetScript("OnLeave", hideTip)
        W.cards[i] = c
        return c
    end

    ------------------------------------------------------------------ earned
    W.earnFold = H.fold(parent, "earned")
    W.monthB = H.drop(parent, 160, L["All months"])
    W.search = CreateFrame("EditBox", nil, parent); W.search:SetHeight(30); W.search:SetAutoFocus(false); W.search:SetTextInsets(34, 10, 0, 0)
    local sbg = W.search:CreateTexture(nil, "BACKGROUND"); sbg:SetTexture(Art.Tex("tv_input")); sbg:SetAllPoints()
    local mag = W.search:CreateTexture(nil, "ARTWORK"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(16, 16); mag:SetPoint("LEFT", 11, -1)
    mag:SetVertexColor(0.98, 0.80, 0.42)
    Art.RefFont(W.search, 15); W.search:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
    W.searchHint = H.T(W.search, 15, K.SOFT); W.searchHint:SetPoint("LEFT", 36, 0); W.searchHint:SetText(L["Search achievements..."])
    W.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    W.search:SetScript("OnEnterPressed", W.search.ClearFocus)
    W.search:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        W.searchHint:SetShown(t == "")
        S.query = strtrim(t):lower(); S.off = 0
        refresh()
    end)
    W.monthB:SetScript("OnClick", function()
        local list, i = S.months or {}, 0
        for k, m in ipairs(list) do if m == S.month then i = k end end
        S.month = list[i + 1] or "all"; S.off = 0
        refresh()
    end)

    W.list = Art.Ornate(parent, 26)
    W.area = CreateFrame("Frame", nil, W.list); W.area:SetPoint("TOPLEFT", 12, -10); W.area:SetPoint("BOTTOMRIGHT", -12, 12)
    W.area:EnableMouseWheel(true)
    W.area:SetScript("OnMouseWheel", function(_, d) S.off = math.max(0, S.off - d * 3); refresh() end)
    W.more = H.T(W.list, 13, K.SOFT, nil, "RIGHT"); W.more:SetPoint("BOTTOMRIGHT", -20, 4)
    W.empty = H.T(W.area, 16, K.SOFT, nil, "CENTER"); W.empty:SetPoint("TOPLEFT", 10, -24); W.empty:SetPoint("TOPRIGHT", -10, -24)
    W.rows = {}

    function H.pill(r, i)
        r.pills[i] = r.pills[i] or (function()
            local p = H.btn(r, 34, 22, "ld_btn_dark", "", 14)
            p:SetScript("OnEnter", function(self) if self.entry then showTip(self, self.entry) end end)
            p:SetScript("OnLeave", hideTip)
            p:SetScript("OnClick", function() r:Click() end)
            return p
        end)()
        return r.pills[i]
    end
    function H.row(i)
        if W.rows[i] then return W.rows[i] end
        local r = CreateFrame("Button", nil, W.area); r:SetHeight(K.ROW - 2)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * K.ROW); r:SetPoint("RIGHT", W.area, "RIGHT", 0, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.ln = r:CreateTexture(nil, "BORDER"); r.ln:SetColorTexture(0.75, 0.58, 0.32, 0.18); r.ln:SetHeight(1)
        r.ln:SetPoint("BOTTOMLEFT", 0, -1); r.ln:SetPoint("BOTTOMRIGHT", 0, -1)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetColorTexture(1, 0.85, 0.55, 0.07); r.hl:SetAllPoints()
        r.accent = r:CreateTexture(nil, "ARTWORK"); r.accent:SetColorTexture(0.85, 0.62, 0.25, 0.9); r.accent:SetWidth(3)
        r.accent:SetPoint("TOPLEFT"); r.accent:SetPoint("BOTTOMLEFT")
        r.arrow = r:CreateTexture(nil, "ARTWORK"); r.arrow:SetSize(14, 14); r.arrow:SetPoint("LEFT", 8, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 28, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.title = H.T(r, 16, K.CREAM); r.title:SetPoint("LEFT", r.icon, "RIGHT", 14, 0)
        r.newB = r:CreateTexture(nil, "ARTWORK"); r.newB:SetColorTexture(0.10, 0.35, 0.12, 0.95); r.newB:SetSize(42, 20)
        r.newT = H.T(r, 13, { 0.75, 1, 0.70 }, nil, "CENTER"); r.newT:SetPoint("CENTER", r.newB); r.newT:SetText(L["New"])
        r.date = H.T(r, 15, K.IVORY, nil, "RIGHT"); r.date:SetPoint("RIGHT", -10, 0); r.date:SetWidth(70)
        r.who = H.T(r, 15, K.IVORY, nil, "RIGHT"); r.who:SetPoint("RIGHT", r.date, "LEFT", -22, 0); r.who:SetWidth(170)
        r.parts = H.T(r, 15, K.IVORY); r.parts:SetPoint("RIGHT", r.who, "LEFT", -12, 0)
        r.head = H.T(r, 18, K.CREAM, "serifBold"); r.head:SetPoint("LEFT", 4, -2)
        r.pills = {}
        r:SetScript("OnClick", function(self)
            local it = self.item
            if it and it.kind == "row" and it.r.kind == "series" then
                S.open[it.r.name] = not S.open[it.r.name]; refresh()
            end
        end)
        r:SetScript("OnEnter", function(self)
            local it = self.item
            if not it then return end
            if it.kind == "tier" then showTip(self, it.t.entry)
            elseif it.kind == "row" then
                local rr = it.r
                if rr.kind == "group" then showGroupTip(self, rr)
                else showTip(self, rr.kind == "single" and rr.entry or (rr.tiers[#rr.tiers] or {}).entry) end
            end
        end)
        r:SetScript("OnLeave", hideTip)
        W.rows[i] = r
        return r
    end
    -- who earned the newest part of a row
    function H.newest(rr)
        local best
        local function consider(e) if e and (not best or (e.at or 0) > (best.at or 0)) then best = e end end
        if rr.kind == "single" then consider(rr.entry)
        elseif rr.kind == "series" then for _, t in ipairs(rr.tiers) do consider(t.entry) end
        else for _, e in ipairs(rr.partEntries or {}) do consider(e) end end
        return best
    end
    function H.paintRow(r, it, idx)
        r.item = it
        for _, p in ipairs(r.pills) do p:Hide() end
        r.head:SetText(""); r.title:SetText(""); r.parts:SetText(""); r.who:SetText(""); r.date:SetText("")
        r.newB:Hide(); r.newT:Hide(); r.arrow:Hide(); r.icon:Hide(); r.accent:Hide()
        r.bg:SetColorTexture(1, 0.95, 0.85, 0)
        r.ln:SetShown(it.kind ~= "month")
        if it.kind == "month" then
            r.head:SetText(it.text)
            r:EnableMouse(false)
            return
        end
        r:EnableMouse(true)
        r.bg:SetColorTexture(1, 0.95, 0.85, (idx % 2 == 0) and 0.03 or 0)
        local e, at
        r.icon:Show()
        r.title:ClearAllPoints()
        if it.kind == "tier" then
            local t = it.t
            e, at = t.entry, tonumber(t.entry and t.entry.at) or 0
            r.icon:SetTexture(achIcon(it.r.name)); r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", 52, 0)
            r.title:SetPoint("LEFT", r.icon, "RIGHT", 12, 0)
            r.title:SetText(it.r.name .. " " .. t.label)
            r.title:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
            r.who:SetText(e and e.key and memberName(e.key) or "")
            r.date:SetText(at > 0 and H.shortDay(at) or "")
            return
        end
        local rr = it.r
        r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", 28, 0)
        r.title:SetPoint("LEFT", r.icon, "RIGHT", 14, 0)
        r.title:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3])
        r.icon:SetTexture(achIcon(rr.name))
        local now = (GetServerTime and GetServerTime()) or time()
        if rr.at > 0 and now - rr.at <= NEW_DAYS then r.accent:Show() end
        local x = 0
        if rr.kind == "single" then
            r.title:SetText(rr.name)
        elseif rr.kind == "group" then
            local shown = {}
            for i = 1, math.min(#rr.parts, PARTS_SHOWN) do shown[i] = rr.parts[i] end
            local more = #rr.parts - #shown
            r.title:SetText(rr.name .. ":  |cffddd6c6" .. table.concat(shown, K.DOT) .. "|r"
                .. (more > 0 and ("  |cffd9a84f" .. string.format(L["+%d more"], more) .. "|r") or ""))
        else
            r.arrow:SetTexture(S.open[rr.name] and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
            r.arrow:Show()
            r.title:SetText(rr.name)
            local tiers = {}
            for _, t in ipairs(rr.tiers) do tiers[#tiers + 1] = { label = t.label, earned = true, entry = t.entry } end
            if rr.following then tiers[#tiers + 1] = { label = rr.following.label, earned = false, entry = rr.following.entry } end
            local px = math.max(290, 28 + 24 + 14 + math.ceil(r.title:GetStringWidth() or 0) + 16)
            for k, t in ipairs(tiers) do
                local p = H.pill(r, k)
                p.label:SetText(t.label); p.entry = t.entry
                p:SetWidth(math.max(34, (p.label:GetStringWidth() or 10) + 20))
                local top = t.earned and k == #rr.tiers
                p:SetFace(top and "ld_btn_gold" or "ld_btn_dark")
                p:SetAlpha(t.earned and 1 or 0.45)
                p:ClearAllPoints(); p:SetPoint("LEFT", px, 0); p:Show()
                px = px + p:GetWidth() + 4
            end
            x = px
        end
        local tw = r.title:GetStringWidth() or 0
        local titleRight = 28 + 24 + 14 + tw
        if rr.at > 0 and now - rr.at <= NEW_DAYS then
            local nx = math.max(titleRight, x) + 14
            r.newB:ClearAllPoints(); r.newB:SetPoint("LEFT", nx, 0); r.newB:Show(); r.newT:Show()
        end
        local who = H.newest(rr)
        r.who:SetText(who and who.key and memberName(who.key) or "")
        r.date:SetText(rr.at > 0 and H.shortDay(rr.at) or "")
        r.title:SetPoint("RIGHT", r.who, "LEFT", -12, 0)
    end

    ------------------------------------------------------------------ painting
    function H.place()
        local y = 8 + 112 + 12
        W.nearFold:ClearAllPoints(); W.sortB:ClearAllPoints()
        if W.nearFold:IsShown() then
            W.nearFold:SetPoint("TOPLEFT", 14, -y); W.sortB:SetPoint("TOPRIGHT", -12, -y)
            y = y + 38
            if not S.fold.nearest and S.cardRows and S.cardRows > 0 then y = y + S.cardRows * 104 + 4 end
        end
        W.earnFold:ClearAllPoints(); W.earnFold:SetPoint("TOPLEFT", 14, -y)
        W.monthB:ClearAllPoints(); W.monthB:SetPoint("TOPRIGHT", -12, -y)
        W.search:ClearAllPoints(); W.search:SetPoint("LEFT", W.earnFold, "RIGHT", 16, 0); W.search:SetPoint("RIGHT", W.monthB, "LEFT", -12, 0)
        y = y + 40
        W.list:ClearAllPoints(); W.list:SetPoint("TOPLEFT", 12, -y); W.list:SetPoint("BOTTOMRIGHT", -12, 10)
        return y
    end

    function H.paint()
        local A = GuildOS.Achievements
        local level, points
        if A then level, points = A:Renown() end
        local has = level ~= nil
        for _, f in ipairs({ W.nearFold, W.sortB, W.earnFold, W.monthB, W.search, W.list }) do f:SetShown(has) end
        for _, c in ipairs(W.cards) do c:Hide() end
        W.none:SetShown(not has)
        if not has then
            W.ins:Hide(); W.name:SetText(L["Achievements"]); W.l1:SetText(""); W.l2:SetText(""); W.l3:SetText(""); W.pts:SetText(""); W.ptsCap:Hide()
            W.none:SetText(L["Achievements come from guildos.me: the web companion brings them here when your guild has them."])
            return
        end
        -- the header
        local tex, title = A:Insignia()
        W.ins:SetShown(tex ~= nil); if tex then W.ins:SetTexture(tex) end
        W.name:ClearAllPoints(); W.name:SetPoint("TOPLEFT", tex and 124 or 24, -14)
        W.name:SetText((title or (GetGuildInfo and GetGuildInfo("player")) or L["Renown"]) .. " " .. level)
        W.pts:SetText(tostring(points or 0)); W.ptsCap:Show()
        W.l1:SetText(L["Hover for details. A dim pill is the next tier."])
        local block = GuildOS.CompanionImport and GuildOS.CompanionImport:GuildBlock()
        local at = block and tonumber(block.at) or nil
        W.l2:SetText(at and at > 0 and string.format(L["Last synced: %s"], date("%Y-%m-%d %H:%M", at)) or "")
        local nearest, earned = A:Next(), A:Earned()
        local last
        for _, e in ipairs(earned) do if e.at > 0 and (not last or e.at > last.at) then last = e end end
        W.l3:SetText(last and string.format(L["Latest: %s, %s"], last.title, day(last.at)) or "")

        -- nearest
        W.nearFold:SetShown(#nearest > 0); W.sortB:SetShown(#nearest > 0)
        W.nearFold:Paint(string.format("%s (%d)", L["Nearest"], #nearest))
        W.sortB.label:SetText(S.sort == "closest" and L["Closest first"] or L["As sent"])
        local list = {}
        for i, n in ipairs(nearest) do
            local t = tonumber(n.target) or 0
            list[i] = { n = n, i = i, p = t > 0 and (tonumber(n.current) or 0) / t or 0 }
        end
        if S.sort == "closest" then table.sort(list, function(a, b) if a.p ~= b.p then return a.p > b.p end return a.i < b.i end) end
        S.cardRows = 0
        if #list > 0 and not S.fold.nearest then
            local Wd = (parent:GetWidth() or 1200) - 24
            local cols = math.max(1, math.min(#list, math.floor((Wd + 10) / (250 + 10))))
            local cw = math.floor((Wd - 10 * (cols - 1)) / cols)
            S.cardRows = math.ceil(#list / cols)
            local y0 = 8 + 112 + 12 + 38
            for i, o in ipairs(list) do
                local c = H.card(i)
                local col, rowN = (i - 1) % cols, math.floor((i - 1) / cols)
                c:ClearAllPoints(); c:SetSize(cw, 96); c:SetPoint("TOPLEFT", 12 + col * (cw + 10), -(y0 + rowN * 104))
                local n = o.n
                c.entry = n
                c.icon:SetTexture(achIcon(n.title))
                c.title:SetText(n.title)
                local cur, tgt = math.floor(tonumber(n.current) or 0), math.floor(tonumber(n.target) or 0)
                c.count:SetText(string.format("|cffd9a84f%d|r / %d", cur, tgt))
                c.pct:SetText(math.floor(o.p * 100 + 0.5) .. "%")
                local tw = math.max(1, cw - 12 - 66 - 12 - 14)
                c.fill:SetWidth(math.max(1, tw * math.min(1, o.p)))
                c:Show()
            end
        end
        H.place()

        -- earned
        local shown = earned
        if S.query ~= "" then
            shown = {}
            for _, e in ipairs(earned) do if tostring(e.title or ""):lower():find(S.query, 1, true) then shown[#shown + 1] = e end end
        end
        local rows = GuildOS:AchievementCollection(shown, nearest)
        -- the months there are, for the month button
        local months, seen = {}, {}
        for _, rr in ipairs(GuildOS:AchievementCollection(earned, nearest)) do
            local m = rr.at > 0 and date("%Y-%m", rr.at) or nil
            if m and not seen[m] then seen[m] = rr.at; months[#months + 1] = m end
        end
        S.months, S.monthAt = months, seen
        if S.month ~= "all" and not seen[S.month] then S.month = "all" end
        W.monthB.label:SetText(S.month == "all" and L["All months"] or date("%B %Y", seen[S.month]))
        W.earnFold:Paint(string.format("%s (%d)", L["Earned"], #earned))
        W.search:SetShown(not S.fold.earned); W.monthB:SetShown(not S.fold.earned); W.list:SetShown(not S.fold.earned)
        if S.fold.earned then return end

        -- the flat list: month headings with their counts, rows, and the tiers of an opened series
        local count = {}
        for _, rr in ipairs(rows) do
            local m = rr.at > 0 and date("%Y-%m", rr.at) or "?"
            count[m] = (count[m] or 0) + 1
        end
        local items, month = {}, nil
        for _, rr in ipairs(rows) do
            local m = rr.at > 0 and date("%Y-%m", rr.at) or "?"
            if S.month == "all" or m == S.month then
                if m ~= month then
                    month = m
                    items[#items + 1] = { kind = "month", text = (rr.at > 0 and date("%B %Y", rr.at) or "") .. " (" .. count[m] .. ")" }
                end
                items[#items + 1] = { kind = "row", r = rr }
                if rr.kind == "series" and S.open[rr.name] then
                    for k = #rr.tiers, 1, -1 do items[#items + 1] = { kind = "tier", t = rr.tiers[k], r = rr } end
                end
            end
        end
        local per = math.max(1, math.floor((W.area:GetHeight() or 300) / K.ROW))
        S.off = math.max(0, math.min(S.off, #items - per))
        for i = 1, per do
            local it = items[S.off + i]
            if it then
                local r = H.row(i)
                local ok, err = pcall(H.paintRow, r, it, S.off + i)
                if not ok then r.title:SetText("|cffff5555" .. tostring(err) .. "|r") end
                r:Show()
            elseif W.rows[i] then W.rows[i]:Hide(); W.rows[i].item = nil end
        end
        for i = per + 1, #W.rows do W.rows[i]:Hide(); W.rows[i].item = nil end
        W.more:SetText(#items > per and string.format(L["%d-%d of %d  (scroll for more)"], S.off + 1, math.min(#items, S.off + per), #items) or "")
        W.empty:SetShown(#items == 0)
        W.empty:SetText(#earned == 0 and L["Nothing earned yet."] or L["No achievements match that search."])
    end

    refresh = function()
        if not parent:IsVisible() then return end
        local ok, err = pcall(H.paint)
        if not ok then W.none:SetText("|cffff5555" .. tostring(err) .. "|r"); W.none:Show() end
    end
    parent:HookScript("OnShow", function() refresh(); C_Timer.After(0.05, refresh) end)
    parent:HookScript("OnSizeChanged", function() refresh() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(parent, function() refresh() end) end
    C_Timer.After(0.05, refresh)
    return refresh
end
