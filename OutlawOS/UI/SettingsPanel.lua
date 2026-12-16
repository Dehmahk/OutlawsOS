----------------------------------------------------------------------
-- Guild OS - Settings (issue #367)
-- Six sub-tabs, as the other hubs have them. Each page is built once and laid
-- out again on a resize; nothing is created when a sub-tab is switched or the
-- window changes size. Members read the guild's rules; officers change them.
-- A change that needs a reload lights one strip at the bottom of the panel.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L
local WHITE8 = "Interface\\Buttons\\WHITE8x8"

local SUBS = {
    { key = "profile",   label = L["Profile"] },
    { key = "interface", label = L["Interface"] },
    { key = "chat",      label = L["Chat and alerts"] },
    { key = "modules",   label = L["Modules"] },
    { key = "rules",     label = L["Guild rules"] },
    { key = "data",      label = L["Data and support"] },
    { key = "web",       label = L["Web"] },
}
-- The categories before #367, so an old deep link or command still lands on the right page.
local OLD_KEYS = { general = "profile", raid = "rules", officer = "rules", about = "data" }

local MAX_W       = 640   -- one column of settings reads best at this width
local TWO_COL_W   = 830   -- the module lists split in two from here (a 900px window: 900 - 2x12 - 24 - 20)
local COL_GAP      = 40    -- between the two columns of a wide page
local TWO_COLUMN_W = 920   -- from here a page that asks for columns splits in two (each 440 or more)
local ROW_GAP     = 8
local SUB_INDENT  = 22    -- a sub-option sits under its parent's label
local NOTE_INDENT = 22    -- a checkbox's explanation starts where its label does
local LABEL_W     = 260   -- a field's label column, so the boxes line up; narrower on a narrow page
local TAB_H, TAB_MIN, TAB_PAD = 28, 60, 20
local STRIP_H     = 34

-- Tabs have no description of their own in the registry; the Modules page says what each holds.
local TAB_DESC = {
    raids        = L["Sessions, raiders, cores and audit"],
    loot         = L["The loot rule, accounts, lists and history"] .. " (in Raids)",
    shop         = "Marks: keepsakes, Showcase slots, flair, gifts and bounties",
    dkp          = L["Points accounts, in Loot"],
    wishlist     = L["The guild's wishlists, in Loot"],
    recipes      = L["Who in the guild crafts what"],
    guild        = L["Calendar, activity, bulletin and polls"],
    groups       = L["Groups being formed and who is looking"],
    journal      = L["The guild's journal"],
    achievements = L["What the guild has earned"],
    alliance     = L["Pacts with other guilds"],
    recruitment  = L["Recruiting"],
    trials       = L["Trial members and their progress"],
    management   = L["Ranks, inactivity, bans and the audit log"],
    web          = L["Publishing to guildos.me"],
}

----------------------------------------------------------------------
-- What waits for a reload. A setting switched back to how it loaded is no
-- longer waiting, so the strip counts real changes only.
----------------------------------------------------------------------
local boot            -- the font and module states at the first build
local pending = {}
local strip           -- the panel's reload strip, once built

local function updateStrip()
    if not strip then return end
    local n = 0
    for _ in pairs(pending) do n = n + 1 end
    strip.text:SetText(n == 1 and L["1 change applies after you reload the interface."]
        or string.format(L["%d changes apply after you reload the interface."], n))
    strip:SetShown(n > 0)
    if strip.onToggle then strip.onToggle(n > 0) end
end

local function markReload(key, waiting)
    pending[key] = waiting and true or nil
    updateStrip()
end

----------------------------------------------------------------------
-- A page: rows top to bottom, re-anchored by Layout. A row is an object and
-- how to size it: a fixed height, a measured FontString, or a place function
-- that arranges what it holds for the width and returns its height.
----------------------------------------------------------------------
local Form = {}
Form.__index = Form

-- Settings search (#47): every title and label a page draws is noted as the page is built, so the box
-- on top can find a setting by its words and open the page it lives on.
local INDEX = {}
function Form:Index(...)
    local key = self.opts and self.opts.key
    if not key then return end
    local list = INDEX[key]
    if not list then list = { seen = {} }; INDEX[key] = list end
    for i = 1, select("#", ...) do
        local text = select(i, ...)
        if type(text) == "string" and text ~= "" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if not list.seen[text] then
                list.seen[text] = true
                list[#list + 1] = text
            end
        end
    end
end

local function newForm(content, opts)
    opts = opts or {}
    return setmetatable({ content = content, rows = {}, syncs = {}, opts = opts, art = opts.art, narrow = opts.narrow }, Form)
end

local function num(v, fallback)
    return type(v) == "number" and v or fallback
end

-- The label column on a page `w` wide: LABEL_W, or 40% of a narrow page, so the control still fits.
local function labelColumn(w, want)
    return math.min(want or LABEL_W, math.floor(w * 0.4))
end

local function textHeight(fs)
    local h = num(fs.GetStringHeight and fs:GetStringHeight(), 0)
    return h > 0 and math.ceil(h) or 14
end

----------------------------------------------------------------------
-- The art version (OutlawOS look): each section is a card, the cards flow in columns, and the controls
-- wear the cut faces. The pages themselves are the same builders; only the Form draws them differently.
----------------------------------------------------------------------
local ART_INK  = { 0.98, 0.94, 0.85 }
local ART_SOFT = { 0.70, 0.67, 0.60 }
local ART_HEAD = { 0.98, 0.86, 0.58 }
local ART_SUB = {
    [L["Your Profile"]] = L["Your personal settings."],
    [L["Notices"]] = L["Guild announcements and login banners."],
    [L["Privacy"]] = L["Keep your name out of public posts."],
    [L["Getting started"]] = L["Replay the intro and guided tours."],
    [L["Appearance"]] = L["Size, font, language and the footer."],
    [L["In the game"]] = L["The minimap, the guild button, tooltips and the guild bank."],
    [L["Window tabs"]] = L["Turning one off hides it; nothing is deleted."],
}
local function artOn() return GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.SetSerif and true or false end
local function artText(fs, size, col)
    if not fs then return end
    GuildOS.Art.RefFont(fs, size)
    if col then fs:SetTextColor(col[1], col[2], col[3]) end
    fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
end
local function artButton(b, h, minW, face)
    if not b then return end
    GuildOS.Art.Face(b, face or "ld_btn_dark", 15)
    b:SetHeight(h or 32)
    local lb = b.label or b.text
    if lb then b:SetWidth(math.max(minW or 0, math.ceil(num(lb:GetStringWidth(), 60)) + 34)) end
end
local function artCheck(f)
    local cb = f and f.checkbox
    if not cb then return end
    cb:SetSize(24, 24)
    cb:ClearAllPoints(); cb:SetPoint("LEFT", 0, 0)
    if cb.checkMark then
        cb.checkMark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        cb.checkMark:SetVertexColor(1, 1, 1, 1)
        cb.checkMark:SetSize(30, 30)
    end
    if f.label then
        artText(f.label, 17, ART_INK)
        f.label:ClearAllPoints(); f.label:SetPoint("LEFT", cb, "RIGHT", 12, 0); f.label:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    end
    f:SetHeight(26)
end

-- A row goes in the current column (Form:Column). A row shown only with its section's group is hidden
-- while that group is folded; `ungrouped` keeps a section's own header out of the fold.
function Form:Row(obj, opts)
    opts = opts or {}
    local shown = opts.shown
    local group = (not opts.ungrouped) and self.group or nil
    if group then
        local own = shown
        shown = function()
            if group.collapsed() then return false end
            return own == nil or (own() and true or false)
        end
    end
    if self.art and not self.card then self:ArtCard("") end
    self.rows[#self.rows + 1] = { obj = obj, gap = opts.gap or ROW_GAP, indent = opts.indent or 0,
        h = opts.h, wide = opts.wide, shown = shown, place = opts.place, rule = opts.rule,
        rail = opts.rail, anchor = opts.anchor, col = self.col or 1, card = self.card, isTitle = opts.isTitle }
    return obj
end

-- Rows from here on go in the right-hand column of a page that splits (Form.columns).
function Form:Column()
    self.col = 2
end

-- `fn` re-reads one control's value; Refresh runs them all, then lays the page out again.
function Form:Sync(fn)
    self.syncs[#self.syncs + 1] = fn
end

function Form:Refresh()
    for _, fn in ipairs(self.syncs) do GuildOS:SafeCall(fn) end
    return self:Layout()
end

-- Scrolls a page to `v`, clamped to its range. The scrollbar holds the position the wheel moves from,
-- so it is set too: setting only the frame's offset leaves the wheel working from the old value.
local function setScroll(scroll, v)
    local r = math.max(0, scroll:GetVerticalScrollRange() or 0)
    v = math.max(0, math.min(v or 0, r))
    local bar = scroll.ScrollBar
    if type(bar) == "table" or type(bar) == "userdata" then
        bar:SetMinMaxValues(0, r)
        bar:SetValue(v)
    end
    scroll:SetVerticalScroll(v)
end

-- A new card: an ornate frame under the page's own controls, its title in the serif.
function Form:ArtCard(title)
    local content = self.content
    if not self.lifted then
        self.lifted = true
        content:SetFrameLevel(math.max(content:GetFrameLevel(), 3) + 2)
    end
    local card = GuildOS.Art.Ornate(content, 22)
    card:SetFrameLevel(math.max(0, content:GetFrameLevel() - 1))
    card.title = title
    local sub = ART_SUB[title]
    if sub then
        card.sub = content:CreateFontString(nil, "OVERLAY")
        artText(card.sub, 15, ART_SOFT); card.sub:SetJustifyH("LEFT"); card.sub:SetWordWrap(true); card.sub:SetText(sub)
    end
    self.cards = self.cards or {}
    self.cards[#self.cards + 1] = card
    self.card = card
    return card
end

function Form:ArtLayout(width)
    local GAP, PAD = 14, 22
    local cols = width >= 900 and 2 or 1
    local colW = math.floor((width - GAP * (cols - 1)) / cols)
    local inner = colW - PAD * 2
    local byCard = {}
    for _, r in ipairs(self.rows) do
        if r.card then
            local list = byCard[r.card]
            if not list then list = {}; byCard[r.card] = list end
            list[#list + 1] = r
        end
    end
    local colY = {}
    for i = 1, cols do colY[i] = 0 end
    self.anchors = {}
    for _, card in ipairs(self.cards or {}) do
        local rows = byCard[card] or {}
        local cardOn = false
        for _, r in ipairs(rows) do
            local on = not r.shown or r.shown() and true or false
            if r.isTitle then cardOn = on; if not on then break end
            elseif card.title == "" and on then cardOn = true end
        end
        if not cardOn then
            card:Hide()
            for _, r in ipairs(rows) do r.obj:Hide() end
            if card.sub then card.sub:Hide() end
        else
            card:Show()
            card:SetWidth(colW)
            local y, first = 18, true
            for _, r in ipairs(rows) do
                local on = not r.shown or r.shown() and true or false
                r.obj:SetShown(on)
                if on then
                    r.obj:ClearAllPoints()
                    if r.isTitle then
                        r.obj:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
                        if r.wide then r.obj:SetWidth(inner) end
                        y = y + ((r.place and r.place(r.obj, inner, inner)) or 30) + 4
                        if card.sub then
                            card.sub:Show(); card.sub:ClearAllPoints(); card.sub:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y); card.sub:SetWidth(inner)
                            y = y + textHeight(card.sub) + 6
                        end
                        y = y + 12
                        first = true
                    else
                        if not first then y = y + math.floor(r.gap * 1.4 + 0.5) end
                        first = false
                        if r.anchor then self.anchors[r.anchor] = y end
                        r.obj:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + r.indent, -y)
                        if r.wide then r.obj:SetWidth(math.max(1, inner - r.indent)) end
                        local h = (r.place and r.place(r.obj, inner - r.indent, inner - r.indent)) or r.h or textHeight(r.obj)
                        y = y + h
                    end
                end
            end
            local hgt = y + 22
            card:SetHeight(hgt)
            local c = 1
            for i = 2, cols do if colY[i] < colY[c] - 4 then c = i end end
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", self.content, "TOPLEFT", (c - 1) * (colW + GAP), -colY[c])
            card.__y = colY[c]
            colY[c] = colY[c] + hgt + GAP
            for _, r in ipairs(rows) do
                if r.anchor and self.anchors[r.anchor] then self.anchors[r.anchor] = self.anchors[r.anchor] + card.__y end
            end
        end
    end
    local y = 0
    for i = 1, cols do y = math.max(y, colY[i]) end
    self.content:SetHeight(math.max(1, y))
    local scrollFrame = self.content:GetParent()
    if scrollFrame and scrollFrame.GetVerticalScroll then setScroll(scrollFrame, scrollFrame:GetVerticalScroll()) end
    return y
end

function Form:Layout(width)
    width = num(width, 0)
    if width < 1 then width = num(self.content:GetWidth(), 0) end
    if width < 1 then width = self.width or MAX_W end
    self.width = width
    if self.art then return self:ArtLayout(width) end
    -- Two columns only where the page is wide enough for two; a row's column is its `col`.
    local split = self.columns and width >= TWO_COLUMN_W
    local colW = split and math.min(MAX_W, math.floor((width - COL_GAP) / 2)) or math.min(width, MAX_W)
    local ys, firsts = { 0, 0 }, { true, true }
    local rails = {}
    self.anchors = {}   -- where each named row starts, so a page can jump to it
    for _, r in ipairs(self.rows) do
        local c = (split and r.col == 2) and 2 or 1
        local on = not r.shown or r.shown() and true or false
        -- A section's rule is no use at the head of a column.
        if on and r.rule and firsts[c] and split then on = false end
        r.obj:SetShown(on)
        if on then
            if not firsts[c] then ys[c] = ys[c] + r.gap end
            firsts[c] = false
            if r.anchor then self.anchors[r.anchor] = ys[c] end
            local x = (split and c == 2) and (colW + COL_GAP) or 0
            local top = ys[c]
            r.obj:ClearAllPoints()
            r.obj:SetPoint("TOPLEFT", self.content, "TOPLEFT", x + r.indent, -top)
            if r.wide then r.obj:SetWidth(math.max(1, colW - r.indent)) end
            local full = (split and colW or width) - r.indent
            local h = (r.place and r.place(r.obj, colW - r.indent, full)) or r.h or textHeight(r.obj)
            ys[c] = top + h
            if r.rail then rails[#rails + 1] = { x = x + r.indent - 8, top = top, h = h, col = c } end
        end
    end
    -- A thin rail beside each sub-option, running down to the next one in its column.
    self.railLines = self.railLines or {}
    for i, seg in ipairs(rails) do
        local t = self.railLines[i] or self.content:CreateTexture(nil, "BACKGROUND")
        self.railLines[i] = t
        local nxt = rails[i + 1]
        local bottom = (nxt and nxt.col == seg.col) and nxt.top or (seg.top + seg.h)
        t:SetTexture(WHITE8)
        t:SetVertexColor(C.line.r, C.line.g, C.line.b, 1)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", self.content, "TOPLEFT", seg.x, -seg.top)
        t:SetSize(2, math.max(1, bottom - seg.top))
        t:Show()
    end
    for i = #rails + 1, #self.railLines do self.railLines[i]:Hide() end
    local y = math.max(ys[1], ys[2])
    self.content:SetHeight(math.max(1, y))
    -- A shorter page or a taller window can leave the scroll offset past the new range, which
    -- WoW does not pull back on its own: the page then sits in a blank area and will not scroll.
    local scrollFrame = self.content:GetParent()
    if scrollFrame and scrollFrame.GetVerticalScroll then setScroll(scrollFrame, scrollFrame:GetVerticalScroll()) end
    return y
end

-- A section: a 1px rule (none above the first, or at the head of a column) and its title. opts: role (the
-- title's font role), anchor (a name the page can jump to), toggle, isCollapsed and group: a header button
-- folds the section's rows; group.collapsed says when they are folded.
-- Sections a narrowed character keeps; every other section's controls are greyed out.
local function narrowSections()
    return { [L["Your Profile"]] = true, [L["Your raid roles"]] = true, [L["My Toon"]] = true,
        [L["Raids"]] = true, [L["Marketplace"]] = true, [L["Alliance"]] = true }
end

-- Pages an allied guild may use in full: they hold the player's own preferences and data.
local NARROW_OPEN_PAGES = { interface = true, chat = true, data = true }

function Form:Section(title, shown, opts)
    -- The Danger zone (erasing the guild's data) stays locked for an allied guild, whatever the page.
    local open = narrowSections()[title] or NARROW_OPEN_PAGES[self.opts and self.opts.key or ""]
    if title == L["Danger zone"] then open = false end
    self.locked = (self.narrow and not open) or false
    self:Index(title)
    opts = opts or {}
    if self.art then self:ArtCard(title) end
    if #self.rows > 0 and not self.art then
        self:Row(UI:CreateSeparator(self.content), { gap = 20, wide = true, h = 1, shown = shown, rule = true })
    end
    local host = opts.toggle and CreateFrame("Frame", nil, self.content) or self.content
    -- A folding header lives in a frame of its own; give it a height, or its title and Hide button
    -- are anchored to nothing and do not draw.
    if opts.toggle then host:SetSize(1, 22) end
    local fs = host:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(fs, nil, opts.role or "sectionTitle")
    fs:SetShadowOffset(0, 0)
    fs:SetTextColor(C.text.r, C.text.g, C.text.b)
    fs:SetJustifyH("LEFT")
    fs:SetText(title)
    if self.art then
        GuildOS.Art.SetSerif(fs, 26, "", "serifBold"); fs:SetTextColor(ART_HEAD[1], ART_HEAD[2], ART_HEAD[3])
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    end
    if not opts.toggle then
        local row = self:Row(fs, { gap = 12, wide = true, shown = shown, anchor = opts.anchor, ungrouped = true, isTitle = true,
            place = self.art and function() return 30 end or nil })
        self.group = nil
        return row
    end
    local btn = UI:CreateButton(host, L["Hide"], 80, 22)
    if self.art then artButton(btn, 30, 80); host:SetHeight(32) end
    fs:SetPoint("LEFT", host, "LEFT", 0, 0)
    btn:SetPoint("RIGHT", host, "RIGHT", 0, 0)
    btn:SetScript("OnClick", function() opts.toggle(); self:Refresh() end)
    self:Sync(function() btn.label:SetText(opts.isCollapsed() and L["Show"] or L["Hide"]) end)
    local row = self:Row(host, { gap = 12, wide = true, shown = shown, anchor = opts.anchor, ungrouped = true, isTitle = true,
        place = function() return self.art and 32 or 22 end })
    self.group = opts.group
    return row
end

-- A sub-heading inside a section: gold, one line.
function Form:Subhead(text, opts)
    self:Index(text)
    opts = opts or {}
    local fs = UI:CreateText(self.content, text, 12, C.gold.r, C.gold.g, C.gold.b)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if self.art then artText(fs, 17, ART_INK) end
    return self:Row(fs, { gap = opts.gap or 14, indent = opts.indent, wide = true, shown = opts.shown })
end

-- A paragraph in Sans 11, wrapped to the page: textSoft, or text on a page that asks for bright notes.
function Form:Note(text, opts)
    opts = opts or {}
    local tone = self.opts.bright and C.text or C.textSoft
    local fs = UI:CreateText(self.content, text, 11, tone.r, tone.g, tone.b)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    if self.art then artText(fs, 14, ART_SOFT); fs:SetSpacing(3) end
    return self:Row(fs, { gap = opts.gap or 2, indent = opts.indent, wide = true, shown = opts.shown, anchor = opts.anchor })
end

-- A checkbox, its explanation under the label. `set` gets true or false; the page re-syncs after it,
-- so a sub-option greys out with its parent. opts: indent, enabled (a function), shown.
function Form:Check(label, desc, get, set, opts)
    self:Index(label, desc)
    opts = opts or {}
    local indent = opts.indent or 0
    local f = UI:CreateCheckbox(self.content, label, 18)
    if f.label then   -- the label ends at the page's edge rather than running past it
        f.label:SetPoint("RIGHT", f, "RIGHT", 0, 0)
        f.label:SetJustifyH("LEFT")
        f.label:SetWordWrap(false)
    end
    if self.art then artCheck(f) end
    local cb = f.checkbox
    local locked = self.locked
    cb.onChanged = function(_, checked)
        set(checked and true or false)
        self:Refresh()
    end
    self:Sync(function()
        cb:SetChecked(get() and true or false)
        if locked then cb:Disable()
        elseif opts.enabled then
            if opts.enabled() then cb:Enable() else cb:Disable() end
        end
    end)
    self:Row(f, { gap = self.art and math.max(opts.gap or ROW_GAP, 10) or opts.gap, indent = indent, h = self.art and 26 or 18, wide = true, shown = opts.shown, rail = opts.rail })
    if desc then self:Note(desc, { indent = indent + (self.art and 36 or NOTE_INDENT), shown = opts.shown, gap = opts.descGap }) end
    return f
end

-- Buttons side by side, wrapping when the page is narrow. Each spec is { label, onClick, w = width,
-- variant = "danger" }. Returns the buttons.
function Form:Buttons(list, opts)
    opts = opts or {}
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetSize(1, 26)
    local btns = {}
    for _, spec in ipairs(list) do
        self:Index(spec[1])
        local b = UI:CreateButton(holder, spec[1], spec.w or 150, 26)
        if spec.variant then UI:SetButtonVariant(b, spec.variant) end
        if self.art then artButton(b, 32, 0, spec.variant == "danger" and "ld_btn_dark" or nil) end
        b:SetScript("OnClick", spec[2])
        if self.locked then b:Disable() end
        btns[#btns + 1] = b
    end
    holder.buttons = btns
    self:Row(holder, { gap = opts.gap, indent = opts.indent, wide = true, shown = opts.shown,
        place = function(_, w)
            local x, y = 0, 0
            local bh = self.art and 32 or 26
            for _, b in ipairs(btns) do
                local bw = num(b:GetWidth(), 150)
                if x > 0 and x + bw > w then x, y = 0, y + bh + 8 end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
                x = x + bw + (self.art and 10 or 8)
            end
            holder:SetHeight(y + bh)
            return y + bh
        end })
    return btns
end

-- One test or tool: its button, and what it does beside it on one line.
function Form:Action(label, desc, onClick)
    self:Index(label, desc)
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetSize(1, 26)
    local b = UI:CreateButton(holder, label, 200, 26)
    b:SetPoint("LEFT", 0, 0)
    b:SetScript("OnClick", onClick)
    if self.locked then b:Disable() end
    local d = UI:CreateText(holder, desc, 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    d:SetPoint("LEFT", b, "RIGHT", 10, 0)
    d:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    d:SetJustifyH("LEFT")
    d:SetWordWrap(false)
    if self.art then
        artButton(b, 34, 200); artText(d, 14, ART_SOFT); d:SetWordWrap(true)
        d:ClearAllPoints(); d:SetPoint("LEFT", b, "RIGHT", 14, 0); d:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        holder:SetHeight(36)
    end
    self:Row(holder, { h = self.art and 36 or 26, wide = true })
    return b
end

-- A box with a label before it and a Save button after it (UI:AttachSaveButton). The border turns gold
-- while it has the keyboard. opts: w, max, numeric, get (fills it), save(box), saveText, hint, indent.
function Form:Field(label, opts)
    self:Index(label)
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetSize(1, 24)
    local lbl = UI:CreateText(holder, label, 12, C.text.r, C.text.g, C.text.b)
    lbl:SetPoint("LEFT", 0, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    if self.art then artText(lbl, 16, ART_INK) end
    local box = CreateFrame("EditBox", nil, holder, "BackdropTemplate")
    box:SetSize(opts.w or 160, 22)
    box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = GuildOS.UI:Edge(box) })
    box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
    box:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    box:SetTextInsets(6, 6, 0, 0)
    GuildOS:ApplyFont(box, 12, opts.numeric and "tableNum" or nil)
    box:SetTextColor(C.text.r, C.text.g, C.text.b)
    box:SetMaxLetters(opts.max or 64)
    if opts.numeric then box:SetNumeric(true) end
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 1) end)
    box:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1) end)
    UI:AttachSaveButton(box, opts.save, { text = opts.saveText, parent = holder })
    if self.art then
        box:SetHeight(28); GuildOS.Art.RefFont(box, 15); holder:SetHeight(30)
        if box.saveButton then artButton(box.saveButton, 28, 70) end
    end
    if opts.hint then
        local hint = UI:CreateText(holder, opts.hint, 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        hint:SetPoint("LEFT", box.saveButton, "RIGHT", 8, 0)
        hint:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        hint:SetJustifyH("LEFT")
        hint:SetWordWrap(false)
    end
    if opts.get then
        self:Sync(function()
            if not box:HasFocus() then box:SetText(tostring(opts.get() or "")) end
        end)
    end
    self:Row(holder, { wide = true, gap = opts.gap, indent = opts.indent, shown = opts.shown,
        place = function(_, w)
            local lw = labelColumn(w, opts.labelW)
            lbl:SetWidth(lw)
            box:ClearAllPoints()
            box:SetPoint("LEFT", holder, "LEFT", lw + 8, 0)
            -- The box gives way before its Save button does.
            local saveW = num(box.saveButton and box.saveButton:GetWidth(), 60)
            box:SetWidth(math.max(40, math.min(opts.w or 160, w - lw - 8 - 6 - saveW)))
            return self.art and 30 or 24
        end })
    return box
end

-- A label and a dropdown (UI:CreateDropdown): one choice from a list. opts: options { { value, text, color }... },
-- get() the value now, set(value) when one is picked, w, gap, indent, shown.
function Form:Dropdown(label, opts)
    self:Index(label)
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetSize(1, 24)
    local lbl = UI:CreateText(holder, label, 12, C.text.r, C.text.g, C.text.b)
    lbl:SetPoint("LEFT", 0, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    if self.art then artText(lbl, 16, ART_INK) end
    local dd = UI:CreateDropdown(holder, opts.w or 160, self.art and 28 or 22)
    dd:SetOptions(opts.options)
    dd.onSelect = function(_, value) if opts.set then opts.set(value) end; self:Refresh() end
    if opts.get then self:Sync(function() dd:SetValue(opts.get()) end) end
    self:Row(holder, { wide = true, gap = opts.gap, indent = opts.indent, shown = opts.shown,
        place = function(_, w)
            local lw = labelColumn(w, opts.labelW)
            lbl:SetWidth(lw)
            dd:ClearAllPoints()
            dd:SetPoint("LEFT", holder, "LEFT", lw + 8, 0)
            return self.art and 30 or 24
        end })
    return dd
end

-- Small numeric boxes on one line, each with its label, and one Save for all of them. fields: { key, label,
-- w, max, get }. opts: save(items), saveText, gap, indent, shown, anchor. An item is { label, box, fd }.
function Form:Inline(fields, opts)
    opts = opts or {}
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetSize(1, 24)
    local items = {}
    for _, fd in ipairs(fields) do
        local lbl = UI:CreateText(holder, fd.label, 12, C.text.r, C.text.g, C.text.b)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        local box = CreateFrame("EditBox", nil, holder, "BackdropTemplate")
        box:SetSize(fd.w or 44, 22)
        box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = GuildOS.UI:Edge(box) })
        box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
        box:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
        box:SetTextInsets(6, 6, 0, 0)
        GuildOS:ApplyFont(box, 12, "tableNum")
        box:SetTextColor(C.text.r, C.text.g, C.text.b)
        box:SetMaxLetters(fd.max or 3)
        box:SetNumeric(true)
        box:SetAutoFocus(false)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 1) end)
        box:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1) end)
        items[#items + 1] = { label = lbl, box = box, fd = fd }
        if fd.get then
            self:Sync(function() if not box:HasFocus() then box:SetText(tostring(fd.get() or "")) end end)
        end
    end
    local save = UI:CreateButton(holder, opts.saveText or L["Save"], 80, 22)
    save:SetScript("OnClick", function() if opts.save then opts.save(items) end end)
    if self.art then
        artButton(save, 28, 70); holder:SetHeight(30)
        for _, it in ipairs(items) do artText(it.label, 15, ART_INK); it.box:SetHeight(28); GuildOS.Art.RefFont(it.box, 15) end
    end
    self:Row(holder, { wide = true, gap = opts.gap, indent = opts.indent, shown = opts.shown, anchor = opts.anchor,
        place = function()
            local x = 0
            for _, it in ipairs(items) do
                local lw = math.ceil(num(it.label:GetStringWidth(), 40))
                it.label:ClearAllPoints()
                it.label:SetPoint("LEFT", holder, "LEFT", x, 0)
                it.box:ClearAllPoints()
                it.box:SetPoint("LEFT", holder, "LEFT", x + lw + 6, 0)
                x = x + lw + 6 + (it.fd.w or 44) + 18
            end
            save:ClearAllPoints()
            save:SetPoint("LEFT", holder, "LEFT", x, 0)
            return 24
        end })
    return items
end

-- A rule a member reads: its label, then its value, on one line.
function Form:Value(label, value, opts)
    self:Index(label)
    opts = opts or {}
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetSize(1, 18)
    local lbl = UI:CreateText(holder, label, 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    lbl:SetPoint("LEFT", 0, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    local v = UI:CreateText(holder, "", 12, C.text.r, C.text.g, C.text.b)
    if self.art then artText(lbl, 15, ART_SOFT); artText(v, 15, ART_INK); holder:SetHeight(22) end
    if opts.numeric then GuildOS:ApplyFont(v, nil, "tableNum") end
    v:SetJustifyH("LEFT")
    v:SetWordWrap(false)
    self:Sync(function() v:SetText(tostring(value() or "")) end)
    self:Row(holder, { wide = true, gap = opts.gap, indent = opts.indent, shown = opts.shown,
        place = function(_, w)
            local lw = labelColumn(w)
            lbl:SetWidth(lw)
            v:ClearAllPoints()
            v:SetPoint("LEFT", holder, "LEFT", lw + 8, 0)
            v:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
            return self.art and 22 or 18
        end })
    return v
end

-- Cells in one column, or two from TWO_COL_W; with opts.colW, as many of that width as fit the page.
-- Each cell is a frame made by `make(holder, item)`.
function Form:Grid(make, list, cellH, opts)
    opts = opts or {}
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetSize(1, cellH)
    local cells = {}
    for _, item in ipairs(list) do cells[#cells + 1] = make(holder, item) end
    self:Row(holder, { gap = opts.gap, shown = opts.shown, place = function(_, w, full)
        local cols, colW
        if opts.cols then
            cols = math.max(1, math.min(opts.cols, #cells))
            colW = math.floor((w - 24 * (cols - 1)) / cols)
        elseif opts.colW then
            colW = opts.colW
            cols = math.max(1, math.floor((w + 24) / (colW + 24)))
        else
            cols = (full >= TWO_COL_W and #cells > 1) and 2 or 1
            colW = cols == 2 and math.floor((full - 24) / 2) or w
        end
        for i, c in ipairs(cells) do
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", holder, "TOPLEFT", col * (colW + 24), -row * (cellH + 8))
            c:SetWidth(colW)
        end
        local h = math.max(1, math.ceil(#cells / cols) * (cellH + 8) - 8)
        holder:SetSize(opts.cols and w or (cols == 2 and full or w), h)
        return h
    end })
    return cells
end

----------------------------------------------------------------------
-- The pages
----------------------------------------------------------------------
local PAGES = {}

-- The role picker in the art: three cut buttons with the role's mark, gold while picked.
local function artRolePicker(parent)
    local Art = GuildOS.Art
    local pick = CreateFrame("Frame", nil, parent); pick:SetSize(480, 40)
    local btns = {}
    local ROLES = { { "TANK", L["Tank"], "Interface\\Icons\\INV_Shield_06" }, { "HEALER", L["Healer"], "Interface\\Icons\\Spell_Holy_Heal" },
        { "DPS", L["DPS"], "Interface\\Icons\\INV_Sword_04" } }
    local function refresh()
        local roles = GuildOS:GetMyRoles() or {}
        for _, b in ipairs(btns) do
            Art.Face(b, roles[b.role] and "ld_btn_gold" or "ld_btn_dark", 17)
        end
    end
    for i, r in ipairs(ROLES) do
        local b = UI:CreateButton(pick, r[2], 150, 40)
        b.role = r[1]
        b:SetPoint("LEFT", (i - 1) * 162, 0)
        local ic = b:CreateTexture(nil, "OVERLAY"); ic:SetTexture(r[3]); ic:SetSize(24, 24); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local lb = b.label or b.text
        if lb then lb:ClearAllPoints(); lb:SetPoint("CENTER", 14, 0); ic:SetPoint("RIGHT", lb, "LEFT", -8, 0) end
        b:SetScript("OnClick", function()
            local roles = GuildOS:GetMyRoles() or {}
            roles[r[1]] = (not roles[r[1]]) and true or nil
            GuildOS:SetMyRoles(roles)
            refresh()
        end)
        btns[i] = b
    end
    refresh()
    pick.refresh = refresh
    return pick
end

PAGES.profile = function(F)
    F:Section(F.art and L["Your Profile"] or L["Your raid roles"])
    if F.art then F:Subhead(L["Your Raid Roles:"], { gap = 0 }) end
    local picker = F.art and artRolePicker(F.content) or GuildOS:CreateRolePicker(F.content)
    F:Sync(function() if picker.refresh then picker.refresh() end end)   -- onboarding has a picker too
    F:Row(picker, { h = F.art and 40 or 24, gap = 10 })
    F:Note(L["Roles you're willing to play. Your guild's Raiders list picks this up automatically, so no officer has to set it."], { gap = 6 })

    if F.art then F:Subhead(L["My Toon:"], { gap = 18 }) else F:Section(L["My Toon"]) end
    F:Action(L["Open My Toon"], L["Your main and offspec. The guild sees them on your roster tooltip."], function()
        GuildOS.UI:OpenWindow("mychar")
    end)

    F:Section(L["Notices"])
    F:Check(L["Show login digest"], L["What changed in the guild since your last login."],
        function() return not (GuildOS.db.digest and GuildOS.db.digest.enabled == false) end,
        function(checked)
            GuildOS.db.digest = GuildOS.db.digest or {}
            GuildOS.db.digest.enabled = checked
        end)
    F:Buttons({ { L["Show the digest now"], function() if GuildOS.Digest then GuildOS.Digest:Show() end end, w = 170 } },
        { indent = NOTE_INDENT })

    -- The Guild Master's login: the banner (off here also silences the sound and kneel), then the sound and kneel alone.
    if GuildOS.EKO and GuildOS.EKO.DB then
        F:Check("AFK screen", "When you go AFK, the guild banner, chat, news and Bounty Board cover your screen. Turn this off to go back to the normal AFK look. /eko afkscreen does the same.",
            function() local d = GuildOS.EKO:DB(); return not (d and d.noAFKScreen) end,
            function(checked) local d = GuildOS.EKO:DB(); if d then d.noAFKScreen = not checked or nil end end)
        F:Check("Matriarch's arrival banner", "When the Guild Master logs in, a banner shows on your screen. Turn this off to stop the banner, the fanfare and the kneel together. /eko banner does the same.",
            function() local d = GuildOS.EKO:DB(); return not (d and d.noBanner) end,
            function(checked) local d = GuildOS.EKO:DB(); if d then d.noBanner = not checked or nil end end)
    end
    if GuildOS.Ambience then
        F:Check("Festival music", "Music plays while a festival tab is open (Winter Veil and the others), through the game's Music volume. The zone's music comes back when you leave the tab.",
            function() return GuildOS.Ambience:MusicOn() end,
            function(checked) GuildOS.Ambience:SetMusic(checked) end)
        F:Check("Quiet mode (raiders)", "One switch for all of it: no festival music, drifting effects, sounds or snowball splats, until you turn it off. /outlawos quiet does the same.",
            function() return GuildOS.Ambience:QuietOn() end,
            function(checked) GuildOS.Ambience:SetQuiet(checked) end)
        F:Check("Festival effects", "Snow, lanterns, hearts, petals, embers or fireworks drift across a festival tab, and the OutlawOS window gets a seasonal edge.",
            function() return GuildOS.Ambience:FxOn() end,
            function(checked) GuildOS.Ambience:SetFx(checked) end)
        F:Check("Festival sounds", "Chimes, bells, crackles and the sounds of big moments (opening a gift, a snowball hit). Music has its own switch above.",
            function() return GuildOS.Ambience:SoundsOn() end,
            function(checked) GuildOS.Ambience:SetSounds(checked) end)
        F:Check("Snowball splats", "When a guildmate's snowball hits you, snow splats across your screen for a moment. Never in a dungeon, a raid or combat either way.",
            function() return GuildOS.Ambience:SplatsOn() end,
            function(checked) GuildOS.Ambience:SetSplats(checked) end)
        F:Check("Guild crate openings", "When a guildmate opens a crate and gets an Epic or Legendary item or a gold voucher, a small panel shows it. Your own openings always show. Turn this off to stop it for just you. /outlawos marks crates on|off|test does the same ('test' plays a sample).",
            function() return not (GuildOS.db.settings and GuildOS.db.settings.marksCratesOff) end,
            function(checked) GuildOS.db.settings.marksCratesOff = (not checked) or nil end)
        F:Check("Quiet mode", "One switch for calm: no guild crate pop-ups and no crate sounds. Chat messages still show. Your own crate openings still play.",
            function() return GuildOS.db.settings and GuildOS.db.settings.quietMode end,
            function(checked) GuildOS.db.settings.quietMode = checked or nil end)
        F:Check("Reduce motion", "Guild crate pop-ups skip the shaking and open at once.",
            function() return GuildOS.db.settings and GuildOS.db.settings.reduceMotion end,
            function(checked) GuildOS.db.settings.reduceMotion = checked or nil end)
        F:Check("Faster guild crate pop-ups", "Plays a guildmate's crate opening almost twice as fast.",
            function() return GuildOS.db.settings and GuildOS.db.settings.crateFast end,
            function(checked) GuildOS.db.settings.crateFast = checked or nil end)
        F:Check("Rarity letters", "Adds a letter after an item's rarity, like [E] for Epic, for anyone who cannot tell the colours apart. Shows in crate results, history and reports.",
            function() return GuildOS.db.settings and GuildOS.db.settings.rarityMarks end,
            function(checked) GuildOS.db.settings.rarityMarks = checked or nil end)
        F:Check("OutlawOS sounds follow the Sound Effects volume", "WoW has no volume for one sound, so this puts OutlawOS's own sounds (crates, raffle drum roll, festival effects and music) on the game's Sound Effects channel. Turn that slider down in the game's Sound options to make them quieter.",
            function() return GuildOS.db.settings and GuildOS.db.settings.soundSfx end,
            function(checked) GuildOS.db.settings.soundSfx = checked or nil end)
        F:Check("Warn me when a banned player is in my group", "If someone on the guild ban list joins your party or raid, OutlawOS tells you once in chat (officers see the reason). Turn this off to stop the warnings.",
            function() return not (GuildOS.db.settings and GuildOS.db.settings.banGroupOff) end,
            function(checked) GuildOS.db.settings.banGroupOff = not checked or nil end)
        F:Check("Automatic memory cleanup", "Out of combat, OutlawOS tidies up the game's addon memory a little every second, and does a full cleanup when memory has climbed well past normal and you're idle (never in combat, a dungeon, a raid or while moving). /outlawos gc shows what it has done.",
            function() return not (GuildOS.db.settings and GuildOS.db.settings.autoGCOff) end,
            function(checked) GuildOS.db.settings.autoGCOff = not checked or nil end)
        F:Check("Saved data size warning", "About three minutes after login, OutlawOS checks how much saved data it holds and tells you once a day, in chat, if it has grown large and which stores are the biggest. /outlawos perf mem lists them all.",
            function() return not (GuildOS.db.settings and GuildOS.db.settings.sizeWarnOff) end,
            function(checked) GuildOS.db.settings.sizeWarnOff = not checked or nil end)
        F:Check("OutlawOS music", "A Christmas song plays while the OutlawOS window is open, on every tab, until the New Year festival starts (the Winter Veil tab plays its own songs). Turn this off to stop it for just you. The note button in the header and /oosmusic do the same.",
            function() return GuildOS.Ambience:WindowMusicOn() end,
            function(checked) GuildOS.Ambience:SetWindowMusic(checked) end)
        F:Check("Snow on the Now tab", "Light snow falls on the Now tab while Winter Veil runs. Turn this off to stop it for just you. It only falls while the Guild Master has it on for the guild and Festival effects is on.",
            function() return GuildOS.Ambience:NowSnowMineOn() end,
            function(checked) GuildOS.Ambience:SetNowSnowMine(checked) end)
        if IsGuildLeader and IsGuildLeader() then
            F:Check("Now tab snow for the whole guild", "Guild Master only: turns the Now tab's Winter Veil snow on or off for everyone in the guild. Members can still turn it off for themselves.",
                function() return GuildOS.Ambience:NowSnowGuildOn() end,
                function(checked) GuildOS.Ambience:SetNowSnowGuild(checked) end)
        end
    end
    if GuildOS.EKO and GuildOS.EKO.Entrance then
        F:Check("Matriarch's entrance: sound and kneel", "When the Guild Master logs in, a fanfare plays and your character kneels (never in combat, mounted, flying, in an instance, dead or in a vehicle).",
            function() local d = GuildOS.EKO:DB(); return not (d and d.noEntrance) end,
            function(checked) local d = GuildOS.EKO:DB(); if d then d.noEntrance = not checked or nil end end)
    end

    -- Recruiters and officers: a nudge to post the recruitment message to General in each new zone.
    if GuildOS.EKO and GuildOS.EKO.DB and GuildOS.CanRecruit and GuildOS:CanRecruit() then
        F:Check("New-zone recruiting prompt", "When you enter a new zone, a small popup offers to post the recruitment message to General. One click sends it. Never in combat or instances.",
            function() local d = GuildOS.EKO:DB(); return not (d and d.noZonePrompt) end,
            function(checked) local d = GuildOS.EKO:DB(); if d then d.noZonePrompt = not checked or nil end end)
    end

    -- WoW: Forever's guild feed on guildos.me (issue #205): the member's own choice.
    if GuildOS.Journal then
        F:Section(L["Privacy"])
        F:Check(L["Don't name me in Discord posts"], L["The guild's Discord posts leave your name out."],
            function() return GuildOS.Journal:IsOptedOut() end,
            function(checked) GuildOS.Journal:SetOptedOut(checked) end)
    end

    F:Section(L["Getting started"])
    F:Buttons({ { L["Show welcome again"], function() if GuildOS.ShowOnboarding then GuildOS:ShowOnboarding() end end, w = 170 },
        { L["My tour"], function() if GuildOS.ShowMyTour then GuildOS:ShowMyTour() end end, w = 100 },
        { L["Raid Leader"], function() GuildOS:ShowRoleTour("Raid Leader") end, w = 100 },
        { L["Officer"], function() GuildOS:ShowRoleTour("Officer") end, w = 80 },
        { L["Event Organizer"], function() GuildOS:ShowRoleTour("Event Organizer") end, w = 120 },
        { L["Recruiter"], function() GuildOS:ShowRoleTour("Recruiter") end, w = 90 } })
    F:Note(L["Replay the first-run intro"], { gap = 6 })
end

-- The Interface page's form, refreshed after a reset.
local interfaceForm

-- Back to the defaults: the scale, the font, the guild lines on tooltips, the guild bank options and
-- the footer. The language stays: it is a choice of its own.
GuildOS.Dialogs["GUILDOS_RESET_INTERFACE"] = {
    text = L["Reset the interface settings to their defaults? Your language stays."],
    button1 = L["Reset"], button2 = L["Cancel"],
    OnAccept = function()
        GuildOS:SetSetting("uiScale", 1)
        UI:ApplyScale()
        GuildOSDB.font = nil
        GuildOS:SetSetting("itemTooltip", "always")
        GuildOS:SetSetting("gbankTooltip", true)
        GuildOS:SetSetting("gbankBar", true)
        GuildOS:SetSetting("hideFooter", false)
        markReload("font", boot.font == true)
        markReload("footer", boot.footer == true)
        if interfaceForm then interfaceForm:Refresh() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

PAGES.interface = function(F)
    interfaceForm = F
    F.columns = true
    F:Section(L["Appearance"])
    local scaleRow = CreateFrame("Frame", nil, F.content)
    scaleRow:SetSize(1, 34)
    local scaleLabel = UI:CreateText(scaleRow, L["UI scale"], 12, C.text.r, C.text.g, C.text.b)
    scaleLabel:SetPoint("LEFT", 0, 2)
    local scale = CreateFrame("Slider", "GuildOSScaleSlider", scaleRow, "OptionsSliderTemplate")
    scale:SetMinMaxValues(0.5, 1.5)
    scale:SetValueStep(0.05)
    scale:SetObeyStepOnDrag(true)
    -- The template's three texts, by the names it gives them.
    local function say(suffix, text)
        local fs = _G[(scale:GetName() or "") .. suffix]
        if fs then fs:SetText(text) end
    end
    say("Low", "50%")
    say("High", "150%")
    -- The slider sits inside the window it scales, so resizing the window on every step moved the
    -- slider out from under the mouse and it jumped about. The number follows the drag; the window
    -- resizes when the mouse is let go. Setting the value from code (opening the page, the typed box)
    -- must not count as a drag, or it would overwrite a scale outside the slider's range.
    local syncing = false
    scale:SetScript("OnValueChanged", function(_, value)
        if syncing then return end
        value = math.floor(value * 20 + 0.5) / 20   -- snap to the 0.05 step
        say("Text", string.format("%d%%", value * 100))
        scale.pending = value
    end)
    scale:HookScript("OnMouseUp", function()
        local v = scale.pending
        scale.pending = nil
        if v then
            GuildOS:SetSetting("uiScale", v)
            UI:ApplyScale()
            if interfaceForm then interfaceForm:Refresh() end
        end
    end)
    F:Sync(function()
        local v = GuildOS:GetSetting("uiScale") or 1
        syncing = true
        scale:SetValue(math.max(0.5, math.min(1.5, v)))
        syncing = false
        say("Text", string.format("%d%%", v * 100 + 0.5))
    end)
    F:Row(scaleRow, { wide = true, place = function(_, w)
        local lw = labelColumn(w)
        scale:ClearAllPoints()
        scale:SetPoint("LEFT", scaleRow, "LEFT", lw + 8, 2)
        scale:SetWidth(math.max(100, math.min(200, w - lw - 8 - 40)))
        return 34
    end })

    -- A typed scale, for when the slider is awkward: any whole percent from 50 to 150.
    F:Field(L["Type a scale (%)"], { w = 56, max = 3, numeric = true, gap = 4,
        hint = L["50 to 150. 100 is the normal size."],
        get = function() return math.floor((GuildOS:GetSetting("uiScale") or 1) * 100 + 0.5) end,
        save = function(box)
            local n = tonumber(strtrim(box:GetText()))
            if not (n and n >= 50 and n <= 150) then
                GuildOS:Print(L["Enter a whole number from 50 to 150."])
                box:SetText(tostring(math.floor((GuildOS:GetSetting("uiScale") or 1) * 100 + 0.5)))
                return
            end
            GuildOS:SetSetting("uiScale", math.floor(n) / 100)
            UI:ApplyScale()
            F:Refresh()
        end })

    -- Compact mode (#48): the window at 85% so more fits on a small screen; turning it off returns the scale you had.
    F:Buttons({ { L["Compact mode"], function()
        local cur = GuildOS:GetSetting("uiScale") or 1
        if GuildOS:GetSetting("compactBefore") then
            GuildOS:SetSetting("uiScale", GuildOS:GetSetting("compactBefore"))
            GuildOS:SetSetting("compactBefore", nil)
        else
            GuildOS:SetSetting("compactBefore", cur)
            GuildOS:SetSetting("uiScale", 0.85)
        end
        UI:ApplyScale()
        F:Refresh()
    end, w = 150 } }, { gap = 4 })
    F:Note(L["Shrinks the window to 85% of its size, or puts back the scale you had. The slider or the box above sets any size."], { gap = 4 })

    -- The roster's Professions column: the first five letters of each name, or the game's own icons.
    F:Check(L["Profession icons in the roster"], L["Shows each profession as its icon, with the skill number after it, instead of the first five letters of its name."],
        function() return GuildOS:GetSetting("profIcons") == true end,
        function(checked)
            GuildOS:SetSetting("profIcons", checked and true or false)
            local rf = GuildOS.RosterFrame
            if rf and rf.RefreshRoster then rf:RefreshRoster() end
        end, { gap = 10 })

    -- The interface style (issue #122), where the client draws more than one.
    local styleRow = CreateFrame("Frame", nil, F.content)
    local styleH = GuildOS.Style.BuildPicker and GuildOS.Style:BuildPicker(styleRow, 0) or 0
    if styleH > 0 then
        styleRow:SetSize(1, styleH)
        F:Row(styleRow, { h = styleH, gap = 12 })
    else
        styleRow:Hide()
    end

    F:Subhead(L["Font"], { gap = 14 })
    -- The game's own font instead of GuildOS's (issue #57), for the whole account. A Korean or Chinese
    -- client, and the Forever style, always use it (#103).
    local forced = GuildOS.GameFontOnly or GuildOS.Style.gameFont
    F:Check(L["Use the game's font"],
        forced and L["This client always uses the game's font."]
            or L["Swaps IBM Plex Sans and Mono for the client's own font. Applies after a reload."],
        function() return GuildOSDB.font == "game" or forced end,
        function(checked)
            GuildOSDB.font = checked and "game" or nil
            markReload("font", checked ~= boot.font)
        end,
        { enabled = function() return not forced end, gap = 12 })

    -- The language OutlawOS's own text is in (Locales/), for this account. The client's own until one is
    -- picked here; the game's own text stays in the game's language. Applies after a reload.
    F:Subhead(L["Language"], { gap = 14 })
    F:Note(L["Applies after a reload. The game's own text stays in the game's language."], { gap = 4 })
    local LANGUAGES = {
        { "enUS", "English" }, { "ptBR", "Português (Brasil)" }, { "esES", "Español" },
        { "deDE", "Deutsch" }, { "frFR", "Français" }, { "ruRU", "Русский" },
        { "koKR", "한국어" }, { "zhCN", "简体中文" }, { "zhTW", "繁體中文" }, { "itIT", "Italiano" },
    }
    local langList = {}
    for _, lang in ipairs(LANGUAGES) do
        local code = lang[1]
        langList[#langList + 1] = { lang[2], function()
            GuildOSDB.locale = code
            markReload("language", code ~= boot.locale)
            if interfaceForm then interfaceForm:Refresh() end
        end }
    end
    local langBtns = F:Buttons(langList, { gap = 6 })
    for i, lang in ipairs(LANGUAGES) do
        if lang[1] == GuildOS.Locale then langBtns[i]:Disable() end
    end

    -- The footer: the motto and the site link along the bottom of the window (UI/Window.lua).
    F:Check(L["Hide the footer"], L["The motto and guildos.me link along the bottom of the window. Applies after a reload."],
        function() return GuildOS:GetSetting("hideFooter") == true end,
        function(checked)
            GuildOS:SetSetting("hideFooter", checked and true or false)
            markReload("footer", checked ~= boot.footer)
        end, { gap = 12 })

    -- The second column: what the game shows, and the reset.
    F:Column()
    F:Section(L["In the game"])
    F:Note(L["Set a key for the OutlawOS toggle under Key Bindings, AddOns, OutlawOS."], { gap = 6 })
    F:Check(L["Show minimap button"], nil,
        function() return GuildOS.IsMinimapShown and GuildOS:IsMinimapShown() end,
        function(checked) if GuildOS.SetMinimapShown then GuildOS:SetMinimapShown(checked) end end)
    -- The guildmates-in-your-zone dots under the minimap (#271).
    if GuildOS.GuildMap then
        F:Check(L["Show guildmates in your zone on the minimap"], nil,
            function() return GuildOS.GuildMap:IsMinimapDots() end,
            function(checked) GuildOS.GuildMap:SetMinimapDots(checked) end)
    end
    F:Check(L["Guild button opens OutlawOS"], L["Off: the game's guild button opens the game's own guild window."],
        function() return GuildOS:IsGuildButtonHijacked() end,
        function(checked) GuildOS:SetSetting("hijackGuildButton", checked) end)

    -- Guild lines on item tooltips (crafters, wishlist, soft reserves), issue #39. Shift is
    -- remembered while the lines are off, so turning them back on keeps it.
    local shiftPref = GuildOS:GetSetting("itemTooltip") == "shift"
    local function tooltipsOn() return GuildOS:GetSetting("itemTooltip") ~= "off" end
    F:Check(L["Guild info on item tooltips"], L["Who crafts it, who wishes for it and who reserved it."],
        tooltipsOn,
        function(checked)
            GuildOS:SetSetting("itemTooltip", not checked and "off" or (shiftPref and "shift" or "always"))
        end)
    F:Check(L["Only while holding Shift"], nil,
        function() return shiftPref end,
        function(checked)
            shiftPref = checked
            if tooltipsOn() then GuildOS:SetSetting("itemTooltip", checked and "shift" or "always") end
        end,
        { indent = SUB_INDENT, enabled = tooltipsOn })
    -- The guild bank (issue #380): how many the bank holds, on the item's tooltip, and the bar under
    -- the game's bank. Where the client has a guild bank. Both are greyed out unless a guild bank is open.
    if GuildOS.GuildBank and GuildOS.GuildBank:Available() then
        local function bankOpen() return GuildOS.GuildBank:IsOpen() and true or false end
        F:Note(L["Open a guild bank to change these."], { gap = 12 })
        F:Check(L["Guild bank count on item tooltips"], L["How many the guild bank holds, and what it still needs."],
            function() return GuildOS:GetSetting("gbankTooltip") ~= false end,
            function(checked) GuildOS:SetSetting("gbankTooltip", checked) end,
            { indent = SUB_INDENT, enabled = function() return tooltipsOn() and bankOpen() end })
        F:Check(L["OutlawOS bar under the guild bank"], L["Organize the tab you are on, or every tab your rank may, from the bank itself."],
            function() return GuildOS:GetSetting("gbankBar") ~= false end,
            function(checked) GuildOS:SetSetting("gbankBar", checked) end,
            { enabled = bankOpen })
    end

    F:Subhead(L["Reset"], { gap = 14 })
    F:Action(L["Reset interface settings"], L["Scale, font, tooltips, guild bank and footer."], function()
        GuildOS:ShowDialog("GUILDOS_RESET_INTERFACE")
    end)
end

-- Chat and alerts: personal display and alert settings, never synced (Modules/ChatTweaks.lua, Modules/Mentions.lua).
local chatForm              -- the Chat and alerts page last built, refreshed after a paste
local COOLDOWNS = { 5, 30, 120 }   -- seconds a repeat alert waits, in the order the button cycles them
-- A sample member for the preview: an alt of Floyd, an officer rank, a level 60.
local SAMPLE_MEMBER = { rankName = "Officer", classFile = "WARRIOR", level = 60, altTag = "alt of Floyd", shortTag = "[Floyd]" }

local function cooldownText(n)
    if n < 60 then return string.format(L["%d seconds"], n) end
    return string.format(L["%d minutes"], math.floor(n / 60))
end

-- A paste of watch-words: each word goes in through the same check as typing it.
local function importWords(text)
    local mcfg = GuildOS.db.mentions
    if not mcfg then return end
    mcfg.watchWords = mcfg.watchWords or {}
    local counts = GuildOS.Mentions:_ImportWords(mcfg.watchWords, text)
    if not counts then
        GuildOS:Print(L["That is not a watch-word string."])
        return
    end
    GuildOS:Print(string.format(L["Added %d watch-words, %d already there, %d too short."], counts.added, counts.dupe, counts.short))
    if chatForm then chatForm:Refresh() end
end

PAGES.chat = function(F, isOfficer)
    chatForm = F
    -- A wide window splits the page: the annotations, their preview and groups on the left, alerts on the right.
    F.columns = true
    local function ct() return GuildOS.db.chatTweaks or {} end
    local function setCt(key)
        return function(checked) if GuildOS.db.chatTweaks then GuildOS.db.chatTweaks[key] = checked end end
    end
    local function annotating() return ct().enabled and true or false end
    local mcfg = GuildOS.db.mentions
    local function alerting() return mcfg and mcfg.enabled and true or false end

    F:Section(L["Guild chat"])
    F:Check(L["Add icons and tags to guild chat lines"], nil, annotating, setCt("enabled"))
    F:Check(L["Class icon"], nil, function() return ct().classIcon ~= false end, setCt("classIcon"),
        { indent = SUB_INDENT, enabled = annotating, rail = true })
    F:Check(L["Level"], nil, function() return ct().level ~= false end, setCt("level"),
        { indent = SUB_INDENT, enabled = annotating, rail = true })
    F:Check(L["Notoriety title"], L["Shows a Notoriety title at the start of a member's message, like <Kingpin>, from Most Wanted (level 12) up. Colored by tier."],
        function() return ct().title and true or false end, setCt("title"),
        { indent = SUB_INDENT, enabled = annotating, rail = true, descGap = 4 })
    F:Check(L["Alt tag"], nil, function() return ct().altTag ~= false end, setCt("altTag"),
        { indent = SUB_INDENT, enabled = annotating, rail = true })
    -- Guild Roster Manager's tag (#269).
    F:Check(L["Short alt tag"], L["Off: an alt shows (alt of Floyd). On: an alt shows [Floyd], and a main with alts shows [M]."],
        function() return ct().altShort end, setCt("altShort"),
        { indent = 2 * SUB_INDENT, enabled = function() return annotating() and ct().altTag ~= false end,
          rail = true, descGap = 4 })

    -- Icon size and the colour of the alt and main text (Modules/ChatTweaks.lua).
    local sizeOptions, colorOptions = {}, {}
    for _, n in ipairs(GuildOS.ChatTweaks.ICON_SIZES) do
        sizeOptions[#sizeOptions + 1] = { value = n, text = string.format(L["%d pixels"], n) }
    end
    for _, c in ipairs(GuildOS.ChatTweaks.ALT_COLORS) do
        local hex = c[2]
        colorOptions[#colorOptions + 1] = { value = hex, text = c[1], color = {
            r = tonumber(hex:sub(1, 2), 16) / 255, g = tonumber(hex:sub(3, 4), 16) / 255, b = tonumber(hex:sub(5, 6), 16) / 255 } }
    end
    F:Dropdown(L["Icon size"], { options = sizeOptions, w = 140, indent = SUB_INDENT,
        get = function() return GuildOS.ChatTweaks:_IconSize(ct()) end,
        set = function(v) if GuildOS.db.chatTweaks then GuildOS.db.chatTweaks.iconSize = v end end })
    F:Dropdown(L["Main and alt text colour"], { options = colorOptions, w = 140, indent = SUB_INDENT,
        get = function() return GuildOS.ChatTweaks:_AltColor(ct()):upper() end,
        set = function(v) if GuildOS.db.chatTweaks then GuildOS.db.chatTweaks.altColor = v end end })

    -- A sample of the lines these settings make, so the choices can be seen before a real message comes in.
    local box = CreateFrame("Frame", nil, F.content, "BackdropTemplate")
    box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = GuildOS.UI:Edge(box) })
    box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
    box:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    local cap = UI:CreateText(box, L["Preview"], 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    cap:SetPoint("TOPLEFT", 10, -8)
    local guildLine = UI:CreateText(box, "", 12, C.text.r, C.text.g, C.text.b)
    guildLine:SetJustifyH("LEFT")
    guildLine:SetWordWrap(true)
    local alertLine = UI:CreateText(box, "", 12, C.text.r, C.text.g, C.text.b)
    alertLine:SetJustifyH("LEFT")
    alertLine:SetWordWrap(true)
    F:Sync(function()
        local prefix = annotating() and GuildOS.ChatTweaks:_BuildPrefix(SAMPLE_MEMBER, ct()) or ""
        local who = "|cffFFFFFFAsh|r:"
        guildLine:SetText((prefix ~= "" and (prefix .. " ") or "") .. who .. " " .. L["anyone up for MC?"])
        if alerting() then
            alertLine:SetText(string.format(L["|cffFFD700Mention|r (%s): %s: %s"], "vic", "Ash", L["vic, are you on tonight?"]))
        else
            alertLine:SetText(L["Mention alerts are off."])
        end
    end)
    F:Row(box, { wide = true, gap = 10, place = function(_, w)
        local tw = math.max(60, w - 20)
        guildLine:SetWidth(tw)
        alertLine:SetWidth(tw)
        guildLine:ClearAllPoints()
        guildLine:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -26)
        local gh = textHeight(guildLine)
        alertLine:ClearAllPoints()
        alertLine:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -(26 + gh + 8))
        local h = 26 + gh + 8 + textHeight(alertLine) + 10
        box:SetHeight(h)
        return h
    end })

    -- A key to the symbols on guild chat lines: each icon drawn beside the rank or role it means
    -- (Modules/ChatTweaks.lua). Two columns; the names are the guild's own rank and role names.
    local KEY_NAMES = { "Guild Master", "Co-Guild Master", "GM Alt", "Officer", "Raid Marshal", "Veteran Outlaw",
                        "Recruiter", "Event Organizer", "Mentor" }
    local key = CreateFrame("Frame", nil, F.content)
    local keyCap = UI:CreateText(key, "Symbols", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    keyCap:SetPoint("TOPLEFT", 0, 0)
    for i, name in ipairs(KEY_NAMES) do
        local tex = GuildOS.ChatTweaks.RANK_ICON[name] or GuildOS.ChatTweaks.ROLE_ICON[name]
        local col = (i <= 6) and 0 or 1
        local slot = (i <= 6) and i or (i - 6)
        local ic = key:CreateTexture(nil, "ARTWORK")
        ic:SetTexture(tex); ic:SetSize(16, 16)
        ic:SetPoint("TOPLEFT", col * 210, -(20 + (slot - 1) * 20))
        local lb = UI:CreateText(key, name, 12, C.text.r, C.text.g, C.text.b)
        lb:SetPoint("LEFT", ic, "RIGHT", 6, 0)
    end
    F:Row(key, { wide = true, gap = 8, place = function(_, w)
        local h = 20 + 6 * 20 + 4
        key:SetHeight(h)
        return h
    end })

    if GuildOS.db.lfgPrefs then
        F:Section(L["Groups"])
        F:Check(L["Tell me when a guildmate posts on the LFG board"], nil,
            function() return GuildOS.db.lfgPrefs.notify end,
            function(checked) GuildOS.db.lfgPrefs.notify = checked end)
        F:Check(L["Show a small notice when a guildmate forms a group for my level"], nil,
            function() return GuildOS.db.lfgPrefs.toast ~= false end,
            function(checked) GuildOS.db.lfgPrefs.toast = checked and true or false end)
        F:Check(L["Play a soft sound with the group notice"], nil,
            function()
                local st = GuildOS.GroupToastState and GuildOS.GroupToastState()
                return not st or st.sound ~= false
            end,
            function(checked)
                local st = GuildOS.GroupToastState and GuildOS.GroupToastState()
                if st then st.sound = checked and true or false end
            end)
    end

    -- The second column: alerts (Modules/Mentions.lua).
    F:Column()
    if mcfg then
        F:Section(L["Mentions"])
        F:Check(L["Alert me when my name or a watch-word comes up in chat"], nil,
            function() return mcfg.enabled end, function(checked) mcfg.enabled = checked end)

        F:Subhead(L["Who sets an alert off"], { gap = 10 })
        local function mention(label, key, officerOnly, desc)
            if officerOnly and not isOfficer then return end
            F:Check(label, desc, function() return mcfg[key] end, function(checked) mcfg[key] = checked end,
                { indent = SUB_INDENT, enabled = alerting, rail = true, descGap = desc and 4 or nil })
        end
        mention(L["My own name"], "ownName")
        mention(L["Guild chat"], "guild")
        mention(L["Officer chat"], "officer", true)
        mention(L["Alert me when someone calls for officers"], "officerCall", true,
            L["Officers only. Fires on the words officer and officers (and your language's equivalents) in guild chat."])

        F:Subhead(L["What happens"], { gap = 10 })
        mention(L["Play a sound"], "sound")
        F:Buttons({ { L["Test alert"], function() GuildOS.Mentions:TestAlert() end, w = 120 } },
            { indent = SUB_INDENT, gap = 8 })
        local cooldown = F:Buttons({ { "", function()
            local cur = mcfg.cooldown or 5
            local nextV = COOLDOWNS[1]
            for i, v in ipairs(COOLDOWNS) do
                if v == cur then nextV = COOLDOWNS[(i % #COOLDOWNS) + 1]; break end
            end
            mcfg.cooldown = nextV
            F:Refresh()
        end, w = 220 } }, { indent = SUB_INDENT, gap = 8 })[1]
        F:Sync(function() cooldown.label:SetText(string.format(L["Repeat alerts after %s"], cooldownText(mcfg.cooldown or 5))) end)

        F:Subhead(L["Quiet time"], { gap = 10 })
        F:Buttons({
            { L["Mute 30 min"], function() GuildOS.Mentions:Mute(30 * 60); F:Refresh() end, w = 130 },
            { L["Mute 1 hour"], function() GuildOS.Mentions:Mute(60 * 60); F:Refresh() end, w = 130 },
            { L["Unmute"], function() GuildOS.Mentions:Unmute(); F:Refresh() end, w = 100 },
        }, { indent = SUB_INDENT })
        local muteNote = F:Note("", { indent = SUB_INDENT, gap = 6 })
        F:Sync(function()
            local t = GuildOS.Mentions:MutedUntil()
            muteNote:SetText(t and string.format(L["Alerts are muted until %s."], GuildOS:DateText(t, " %H:%M"))
                or L["Alerts are on."])
        end)

        F:Subhead(L["Watch-words"], { gap = 10 })
        F:Field(L["New word:"], { w = 160, max = 40, saveText = L["Add"], hint = L["Whole words, any case. Click a word to remove it."],
            indent = SUB_INDENT, labelW = 120,
            save = function(box)
                mcfg.watchWords = mcfg.watchWords or {}
                local text = strtrim(box:GetText())
                local status = GuildOS.Mentions:_AddWatchWord(mcfg.watchWords, text)
                if status == "ok" then
                    box:SetText("")
                    if #text == 3 then GuildOS:Print(L["Three-letter words match a lot of messages. Added anyway."]) end
                    F:Refresh()
                elseif status == "short" then
                    GuildOS:Print(L["Watch-words must be at least 3 characters."])
                else
                    GuildOS:Print(L["Already watching: |cffFFFFFF"] .. text:lower() .. "|r")
                end
            end })
        F:Note(L["Matches whole words in any case, ignoring punctuation: alt does not match alternate."], { indent = SUB_INDENT })

        -- One chip per watch-word, alphabetical, with how often it has fired; clicking one removes it.
        local WORD_MAX, CHIP_W, CHIP_GAP, CHIP_ROW = 18, 150, 6, 26
        local function words() return mcfg.watchWords or {} end
        local chipRow = CreateFrame("Frame", nil, F.content)
        chipRow:SetSize(1, 20)
        local chips = {}
        for i = 1, WORD_MAX do
            local b = UI:CreateButton(chipRow, "", CHIP_W, 20)
            b:SetScript("OnClick", function(self)
                if not self._word then return end
                GuildOS.Mentions:_RemoveWatchWord(mcfg.watchWords, self._word)
                if mcfg.hits then mcfg.hits[self._word] = nil end
                F:Refresh()
            end)
            chips[i] = b
        end
        F:Sync(function()
            local sorted = {}
            for i, w in ipairs(words()) do sorted[i] = w end
            table.sort(sorted)
            for i, b in ipairs(chips) do
                local w = sorted[i]
                b._word = w
                b:SetShown(w ~= nil)
                if w then
                    local n = mcfg.hits and mcfg.hits[w]
                    UI:SetChipText(b, n and (w .. " (" .. n .. ")") or w, CHIP_W)
                end
            end
        end)
        F:Row(chipRow, { indent = SUB_INDENT, gap = 6, shown = function() return #words() > 0 end,
            place = function(_, w)
                local cols = math.max(1, math.floor((w + CHIP_GAP) / (CHIP_W + CHIP_GAP)))
                local n = 0
                for _, b in ipairs(chips) do
                    if b:IsShown() then
                        b:ClearAllPoints()
                        b:SetPoint("TOPLEFT", chipRow, "TOPLEFT", (n % cols) * (CHIP_W + CHIP_GAP),
                            -math.floor(n / cols) * CHIP_ROW)
                        n = n + 1
                    end
                end
                local rows = n == 0 and 1 or math.ceil(n / cols)
                local h = (rows - 1) * CHIP_ROW + 20
                chipRow:SetHeight(h)
                return h
            end })
        local more = F:Note("", { indent = SUB_INDENT, shown = function() return #words() > WORD_MAX end })
        F:Sync(function() more:SetText(string.format(L["+%d more (/outlawos mentions list)"], #words() - WORD_MAX)) end)

        F:Buttons({
            { L["Add my linked alts"], function()
                mcfg.watchWords = mcfg.watchWords or {}
                local me = (GuildOS.Compat.PlayerName() or ""):match("^([^-]+)") or ""
                local added = 0
                for _, n in ipairs(GuildOS.Mentions:_LinkedNames(me, GuildOS.db.altLinks)) do
                    if GuildOS.Mentions:_AddWatchWord(mcfg.watchWords, n) == "ok" then added = added + 1 end
                end
                GuildOS:Print(string.format(L["Added %d linked names."], added))
                F:Refresh()
            end, w = 170 },
            { L["Copy words"], function()
                GuildOS.Settings_ShowTextIO("GuildOSWordsIO", "export", {
                    copyTitle = L["Copy watch-words"],
                    copyHint = L["Select the text and press Ctrl+C to copy the watch-words."],
                    copyText = function() return GuildOS.Mentions:_ExportWords(words()) end,
                })
            end, w = 120 },
            { L["Paste words"], function()
                GuildOS.Settings_ShowTextIO("GuildOSWordsIO", "import", {
                    pasteTitle = L["Paste watch-words"],
                    pasteHint = L["Paste watch-words copied from another character, then press Apply."],
                    paste = importWords,
                })
            end, w = 120 },
        }, { indent = SUB_INDENT, gap = 8 })
        F:Buttons({
            { L["Mention history"], function() GuildOS.Mentions:PrintLog() end, w = 150 },
            { L["Clear watch-words"], function()
                GuildOS.Dialogs["GUILDOS_CLEAR_WORDS"] = GuildOS.Dialogs["GUILDOS_CLEAR_WORDS"] or {
                    text = L["Clear every watch-word?"], button1 = L["Clear watch-words"], button2 = L["Cancel"],
                    OnAccept = function(self)
                        GuildOS.Mentions:HandleCommand({ "clearwords" })
                        if self and self.data and self.data.after then self.data.after() end
                    end,
                    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
                }
                GuildOS:ShowDialog("GUILDOS_CLEAR_WORDS", nil, nil, { after = function() F:Refresh() end })
            end, w = 160 },
        }, { indent = SUB_INDENT, gap = 8 })
    end
end

-- One module's cell: its switch, where it lives, what it does, and "reload" when it needs one.
local function moduleCell(F, holder, def)
    local cell = CreateFrame("Frame", nil, holder)
    cell:SetSize(300, 40)
    local label = def.label
    local host = def.opens and UI:GetFeature(def.opens[1])
    if host then label = string.format(L["%s (in %s)"], def.label, host.label) end
    local needsReload = def.restart or (def.module and not def.tab)

    local f = UI:CreateCheckbox(cell, label, 18)
    f:SetPoint("TOPLEFT", 0, 0)
    f:SetPoint("RIGHT", cell, "RIGHT", needsReload and -76 or 0, 0)
    if f.label then
        f.label:SetPoint("RIGHT", f, "RIGHT", 0, 0)
        f.label:SetJustifyH("LEFT")
        f.label:SetWordWrap(false)
    end
    if needsReload then
        local badge = UI:CreateBadge(cell, L["reload"])
        badge:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 0, -1)
    end
    local desc = UI:CreateText(cell, TAB_DESC[def.id] or def.desc or "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    desc:SetPoint("TOPLEFT", cell, "TOPLEFT", NOTE_INDENT, -21)
    desc:SetPoint("RIGHT", cell, "RIGHT", 0, 0)
    desc:SetJustifyH("LEFT")
    desc:SetWordWrap(false)

    if boot.modules[def.id] == nil then boot.modules[def.id] = GuildOS:IsFeatureEnabled(def.id) and true or false end
    f.checkbox.onChanged = function(_, checked)
        checked = checked and true or false
        GuildOS:SetFeatureEnabled(def.id, checked)
        GuildOS:Print(def.label .. (checked and L[" |cff00ff00enabled|r."] or L[" |cffFF4444disabled|r."]))
        if def.id == "lootMaster" and GuildOS.LootMaster and GuildOS.LootMaster.SetEnabled then
            GuildOS.LootMaster:SetEnabled(checked)
        end
        -- Tabs build lazily and toggle live; a background module registers its events at load.
        if needsReload then markReload("module:" .. def.id, checked ~= boot.modules[def.id]) end
    end
    F:Sync(function() f.checkbox:SetChecked(GuildOS:IsFeatureEnabled(def.id)) end)
    return cell
end

PAGES.modules = function(F)
    -- AllFeatures, not VisibleFeatures: a disabled feature keeps its switch, or nothing turns it back
    -- on. `core` ones have none: turning Settings or Roster off would lock the player out.
    local tabs, background = {}, {}
    for _, def in ipairs(UI:AllFeatures(nil)) do
        if not def.core then
            if def.tab or def.opens then tabs[#tabs + 1] = def else background[#background + 1] = def end
        end
    end
    local function cell(holder, def) return moduleCell(F, holder, def) end
    F:Section(L["Window tabs"])
    F:Note(L["Turning one off hides it; nothing is deleted."], { gap = 6 })
    F:Grid(cell, tabs, 40, { gap = 12 })
    if #background > 0 then
        F:Section(L["In the background"])
        F:Note(L["These run without a tab of their own."], { gap = 6 })
        F:Grid(cell, background, 40, { gap = 12 })
    end
end

-- Officers change these for the whole guild; members read what applies.
-- Guild rules: the helpers the page uses. A rule changed on this client is stamped, and the stamp shows
-- under its section; nothing here is sent to the guild beyond the setters the page already calls.
local RULES_TAG = "GOSRULES1"
local RULE_CONFIRM = "OUTLAWOS_RULES_CONFIRM"
local pendingRuleAccept     -- what Yes runs, set by confirmThen
local rulesForm             -- the Rules page last built, refreshed after a paste

local function stampRule(key)
    local s = GuildOS.db and GuildOS.db.settings
    if not s then return end
    s.ruleStamps = s.ruleStamps or {}
    s.ruleStamps[key] = { by = UnitName("player") or "?", at = GetServerTime() }
end

-- Asks before a change the whole guild feels; `fn` runs only on Yes.
local function confirmThen(text, fn)
    local dialog = StaticPopupDialogs[RULE_CONFIRM]
    if not dialog then
        dialog = {
            button1 = L["Yes"], button2 = L["Cancel"], timeout = 0, whileDead = true,
            hideOnEscape = true, preferredIndex = 3,
            OnAccept = function()
                local run = pendingRuleAccept
                pendingRuleAccept = nil
                if run then run() end
            end,
            OnCancel = function() pendingRuleAccept = nil end,
        }
        StaticPopupDialogs[RULE_CONFIRM] = dialog
    end
    dialog.text = text
    pendingRuleAccept = fn
    StaticPopup_Show(RULE_CONFIRM)
end

-- The attendance penalties, in the order the page shows them. The checker's own penalty only where it exists.
local function penaltyList()
    local list = {
        { key = "LATE", label = L["Late (missed first snapshot)"], short = L["Late"] },
        { key = "LEFT_EARLY", label = L["Left Early (missed last snapshot)"], short = L["Left Early"] },
    }
    -- Consumables are checked only where the checker exists (TBC, ADR-0014; issue #184).
    if GuildOS.ConsumableChecker then
        list[#list + 1] = { key = "NO_CONSUMES", label = L["No Consumables (<50% snapshots)"], short = L["No Consumables"] }
    end
    return list
end

local function penaltyValue(key)
    local RT = GuildOS.RaidTracker
    return RT and RT:GetPenalties("")[key] or 0
end

local function penaltiesOn()
    for _, p in ipairs(penaltyList()) do
        if penaltyValue(p.key) > 0 then return true end
    end
    return false
end

-- Every penalty to one value, then the scores rebuilt once. The default is 10 (CoreManager).
local function setPenalties(value)
    local RT = GuildOS.RaidTracker
    if not (GuildOS.CoreManager and RT) then return false end
    for _, p in ipairs(penaltyList()) do GuildOS.CoreManager:SetPenalty(p.key, value, "") end
    RT:RebuildAttendanceFromSessions()
    stampRule("attendance")
    return true
end

-- Under a section: who changed it on this client, and when, once somebody has.
local function stampLine(F, S, key)
    local note = F:Note("", { gap = 6, shown = function() return S.ruleStamps ~= nil and S.ruleStamps[key] ~= nil end })
    F:Sync(function()
        local st = S.ruleStamps and S.ruleStamps[key]
        if st then
            note:SetText(string.format(L["Last changed on this client by %s on %s."], st.by,
                GuildOS:LocalDate(L["%d %b %Y"], st.at)))
        end
    end)
    return note
end

-- The rules as one line of text: tag, then key=value pairs separated by semicolons.
local function exportRules()
    local s = GuildOS.db.settings
    local parts = { RULES_TAG, "officers=" .. (s.officerMaxRank or 1), "events=" .. GuildOS:EventMaxRank() }
    local Cal = GuildOS.Calendar
    if Cal and Cal.KINDS then
        local open = Cal:MemberKinds()
        local kinds = {}
        for _, k in ipairs(Cal.KINDS) do
            if open == nil or open[k] then kinds[#kinds + 1] = k end
        end
        parts[#parts + 1] = "kinds=" .. table.concat(kinds, ",")
    end
    if GuildOS.RaidTracker then
        for _, p in ipairs(penaltyList()) do
            parts[#parts + 1] = string.lower(p.key) .. "=" .. penaltyValue(p.key)
        end
    end
    parts[#parts + 1] = "ilvl=" .. (GuildOS.Readiness and GuildOS.Readiness:GetMinIlvl() or 0)
    return table.concat(parts, ";")
end

-- The fields of a rules string, or nil when it is not one.
local function parseRules(text)
    text = strtrim(text or "")
    local fields, first = {}, true
    for part in string.gmatch(text, "[^;]+") do
        if first then
            if part ~= RULES_TAG then return nil end
            first = false
        else
            local k, v = part:match("^(%w+)=(.*)$")
            if not k then return nil end
            fields[k] = v
        end
    end
    if first then return nil end
    return fields
end

local function importRules(text)
    if not GuildOS:IsOfficer() then
        GuildOS:Print(L["Only officers change these."])
        return
    end
    local f = parseRules(text)
    if not f then
        GuildOS:Print(L["That is not a OutlawOS rules string."])
        return
    end
    confirmThen(L["Apply these rules to the whole guild? Every member sees the change."], function()
        local RT, Cal = GuildOS.RaidTracker, GuildOS.Calendar
        local officers, events, ilvl = tonumber(f.officers), tonumber(f.events), tonumber(f.ilvl)
        if officers and GuildOS:SetOfficerMaxRank(officers) then stampRule("officers") end
        if events and GuildOS:SetEventMaxRank(events) then stampRule("events") end
        if f.kinds and Cal then
            local list = {}
            for k in string.gmatch(f.kinds, "[^,]+") do list[#list + 1] = k end
            if Cal:SetMemberKinds(list) then stampRule("events") end
        end
        for _, p in ipairs(penaltyList()) do
            local v = tonumber(f[string.lower(p.key)])
            if v and GuildOS.CoreManager then GuildOS.CoreManager:SetPenalty(p.key, v, "") end
        end
        if RT then
            RT:RebuildAttendanceFromSessions()
            stampRule("attendance")
        end
        if ilvl and GuildOS.Readiness and GuildOS.Readiness:SetMinIlvl(ilvl ~= 0 and ilvl or nil) then
            stampRule("readiness")
        end
        GuildOS:Print(L["Rules pasted and applied."])
        if rulesForm then rulesForm:Refresh() end
    end)
end

-- A copy-or-paste window: a title, a hint, one text box, and Apply when pasting. One per name.
local textIO = {}
local function buildTextIO(frameName)
    local f = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
    f:SetSize(460, 260)
    f:SetPoint("CENTER")
    f:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = GuildOS.UI:Edge(f) })
    f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
    f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
    UI:StylePopup(f)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    table.insert(UISpecialFrames, frameName)

    f.title = UI:CreateTitle(f, "", 14)
    f.title:SetPoint("TOPLEFT", 14, -12)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() f:Hide() end)

    f.hint = UI:CreateText(f, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.hint:SetPoint("TOPLEFT", 14, -40)
    f.hint:SetWidth(432)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetWordWrap(true)

    f.area = UI:CreateTextArea(f, 432, 110, { max = 2000 })
    f.area:SetPoint("TOPLEFT", 14, -84)

    f.apply = UI:CreateButton(f, L["Apply"], 90, 24)
    f.apply:SetPoint("BOTTOMRIGHT", -14, 14)
    f.apply:SetScript("OnClick", function()
        if f.onApply then f.onApply(f.area.edit:GetText()) end
    end)
    return f
end

-- Opens a copy-or-paste window. `o` holds the copy side (copyTitle, copyHint, copyText) or the paste side
-- (pasteTitle, pasteHint, paste). Copying shows the text selected; pasting applies it on Apply.
local function showTextIO(frameName, mode, o)
    local f = textIO[frameName] or buildTextIO(frameName)
    textIO[frameName] = f
    if mode == "export" then
        f.title:SetText(o.copyTitle)
        f.hint:SetText(o.copyHint)
        f.area.edit:SetText(o.copyText())
        f.apply:Hide()
        f.onApply = nil
    else
        f.title:SetText(o.pasteTitle)
        f.hint:SetText(o.pasteHint)
        f.area.edit:SetText("")
        f.apply:Show()
        f.onApply = o.paste
    end
    f:Show()
    f.area.edit:SetFocus()
    f.area.edit:HighlightText()
end

-- The watch-words window, for the Chat and alerts page.
GuildOS.Settings_ShowTextIO = showTextIO

local function showRulesIO(mode)
    showTextIO("GuildOSRulesIO", mode, {
        copyTitle = L["Copy rules"],
        copyHint = L["Select the text and press Ctrl+C to copy it. Paste it into another officer's OutlawOS to share these rules."],
        copyText = exportRules,
        pasteTitle = L["Paste rules"],
        pasteHint = L["Paste rules copied from another officer, then press Apply. The whole guild sees the change."],
        paste = importRules,
    })
end

-- Officers change these for the whole guild; members read what applies.
PAGES.rules = function(F, isOfficer)
    local S = GuildOS.db.settings
    local RT, Cal = GuildOS.RaidTracker, GuildOS.Calendar
    rulesForm = F
    -- A wide window splits the page: officers and calendar on the left, attendance and the rest on the right.
    F.columns = true
    F:Note(isOfficer and L["These apply to the whole guild: a change goes to every member running OutlawOS."]
        or L["Only officers change these. This is what applies in your guild now."], { gap = 0 })

    local numRanks = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
    local function rankName(idx)   -- 0-based, as GuildOS stores ranks
        local n = GuildControlGetRankName and GuildControlGetRankName(idx + 1)
        return (n and n ~= "") and n or (L["Rank "] .. idx)
    end

    -- A section with a header button that folds its rows. The fold is kept on this client.
    local function section(key, title)
        S.rulesCollapsed = S.rulesCollapsed or {}
        local function folded() return S.rulesCollapsed[key] == true end
        F:Section(title, nil, {
            anchor = key, role = "itemName", isCollapsed = folded,
            group = { collapsed = folded },
            toggle = function() S.rulesCollapsed[key] = (not folded()) or nil end,
        })
    end

    -- Jump to a section: the page scrolls to the row it starts at.
    local function jumpTo(key)
        local scroll = F.content:GetParent()
        local y = F.anchors and F.anchors[key]
        if y and scroll and scroll.SetVerticalScroll then
            setScroll(scroll, y - 8)
        end
    end
    local jumps = {
        { L["Officers"], "officers", 120 },
        { L["Calendar events"], "calendar", 150 },
    }
    if RT then jumps[#jumps + 1] = { L["Attendance"], "attendance", 120 } end
    if not GuildOS.Client.isAnniversary and not GuildOS.Client.isRetail and GuildOS.Readiness then
        jumps[#jumps + 1] = { L["Readiness"], "readiness", 120 }
    end
    if isOfficer then jumps[#jumps + 1] = { L["The !note command"], "note", 170 } end
    local jumpSpecs = {}
    for _, j in ipairs(jumps) do
        jumpSpecs[#jumpSpecs + 1] = { j[1], function() jumpTo(j[2]) end, w = j[3] }
    end
    F:Buttons(jumpSpecs, { gap = 10 })

    -- Who is an officer (issue #81): the guild's threshold, rank 0 (the guild master) always in.
    section("officers", L["Who is an officer in OutlawOS"])
    if numRanks == 0 then
        F:Note(L["Guild rank info not available. Open the Guild panel first."])
    elseif isOfficer then
        -- Set before the threshold was the guild's, a choice was never stamped, so nobody sends it:
        -- one click shares it as it is. Only a choice, not the default: an officer who never ticked
        -- anything and has not heard the guild's yet would otherwise overwrite it.
        if not S.officerMaxRankAt and (S.officerMaxRank or 1) ~= 1 then
            local share
            share = F:Buttons({ { L["Share these ranks with the guild"], function(self)
                GuildOS:SetOfficerMaxRank(S.officerMaxRank or 1)
                self:Hide()
                F:Refresh()
            end, w = 220 } }, { shown = function() return not S.officerMaxRankAt and share[1]:IsShown() end })
        end
        F:Note(L["Tick a rank to make it an officer. Ticking one also ticks every rank above it."], { gap = 6 })
        -- Members of each rank, counted once per refresh before the rank lines read it.
        local counts = {}
        F:Sync(function()
            counts = {}
            for i = 1, GetNumGuildMembers and GetNumGuildMembers() or 0 do
                local _, _, rankIndex = GetGuildRosterInfo(i)
                if rankIndex then counts[rankIndex] = (counts[rankIndex] or 0) + 1 end
            end
        end)
        for i = 0, numRanks - 1 do
            local isGM = i == 0
            F:Check(rankName(i), nil,
                function() return i <= (S.officerMaxRank or 1) end,
                function(checked)
                    -- Ticking a rank takes every rank above it; unticking one drops every rank below it.
                    local newMax = checked and math.max(i, S.officerMaxRank or 0) or math.max(0, i - 1)
                    -- Asked first, as the whole guild's officers change with it. Refreshing after a
                    -- No puts the tick back, since the threshold did not move.
                    confirmThen(L["This changes who counts as an officer for the whole guild. Continue?"], function()
                        local wasOfficer = GuildOS:IsOfficer()
                        -- No longer an officer (a change from elsewhere, the panel still open): nothing changed.
                        if not GuildOS:SetOfficerMaxRank(newMax) then return end
                        stampRule("officers")
                        -- Ticking one's own rank off ends one's officer modules, at the next reload.
                        if GuildOS:IsOfficer() ~= wasOfficer then markReload("officer", true) end
                        GuildOS:Print(L["Officer threshold: ranks 0-"] .. newMax .. " (" .. rankName(newMax) .. L[" and above are officers)."])
                        F:Refresh()
                    end)
                end,
                { enabled = function() return not isGM end, gap = 6 })
            local line = F:Note("", { indent = NOTE_INDENT })
            F:Sync(function()
                local n = counts[i] or 0
                local members = string.format(L["%d members"], n)
                line:SetText(isGM and (L["Always an officer."] .. " " .. members) or members)
            end)
        end
        F:Note(L["The threshold saves at once. Officer modules load or unload after you reload the interface."], { gap = 8 })
        stampLine(F, S, "officers")
    else
        F:Value(L["Officers"], function()
            local names = {}
            for i = 0, math.min(S.officerMaxRank or 1, numRanks - 1) do names[#names + 1] = rankName(i) end
            return table.concat(names, ", ")
        end)
    end

    -- Who creates calendar events (issue #283) and of which kinds (#308).
    section("calendar", L["Calendar events"])
    local function whoCreates()
        local max = GuildOS:EventMaxRank()
        if max <= (S.officerMaxRank or 1) then return L["Officers"] end
        return string.format(L["Up to %s"], rankName(max))
    end
    if isOfficer then
        local whoRow = CreateFrame("Frame", nil, F.content)
        whoRow:SetSize(1, 24)
        local whoLabel = UI:CreateText(whoRow, L["Who creates events:"], 12, C.text.r, C.text.g, C.text.b)
        whoLabel:SetPoint("LEFT", 0, 0)
        local whoBtn = UI:CreateButton(whoRow, "", 180, 24)
        -- Each click moves one rank further, then back to the officers.
        whoBtn:SetScript("OnClick", function()
            local officers = S.officerMaxRank or 1
            local last = (GuildControlGetNumRanks and GuildControlGetNumRanks() or 10) - 1
            local nextMax = GuildOS:EventMaxRank() + 1
            if nextMax > last then nextMax = officers end
            if GuildOS:SetEventMaxRank(nextMax) then
                stampRule("events")
                F:Refresh()
            end
        end)
        F:Sync(function() whoBtn.label:SetText(whoCreates()) end)
        F:Row(whoRow, { wide = true, place = function(_, w)
            local lw = labelColumn(w)
            whoLabel:SetWidth(lw)
            whoBtn:ClearAllPoints()
            whoBtn:SetPoint("LEFT", whoRow, "LEFT", lw + 8, 0)
            return 24
        end })
    else
        F:Value(L["Who creates events:"], whoCreates)
    end
    if Cal and Cal.KINDS then
        local function isOpen(k)
            local open = Cal:MemberKinds()
            return open == nil or open[k] == true
        end
        if isOfficer then
            F:Note(L["Event types non-officers may create:"], { gap = 10 })
            local boxes = {}
            local function ticked()
                local list = {}
                for _, b in ipairs(boxes) do
                    if b.checkbox:GetChecked() then list[#list + 1] = b.kind end
                end
                return list
            end
            F:Grid(function(holder, k)
                local kb = UI:CreateCheckbox(holder, Cal:KindLabel(k), 18)
                kb.kind = k
                kb.checkbox.onChanged = function(box)
                    -- No longer an officer (a change from elsewhere, the panel still open): the tick goes back.
                    if not Cal:SetMemberKinds(ticked()) then
                        box:SetChecked(not box:GetChecked())
                    else
                        stampRule("events")
                    end
                end
                F:Sync(function() kb.checkbox:SetChecked(isOpen(k)) end)
                boxes[#boxes + 1] = kb
                return kb
            end, Cal.KINDS, 18, { gap = 6, cols = 3 })
            F:Note(L["Officers can always create every type."], { gap = 6 })
            F:Buttons({ { L["Reset calendar rules"], function()
                local okMax = GuildOS:SetEventMaxRank(S.officerMaxRank or 1)
                local okKinds = Cal:SetMemberKinds(Cal.KINDS)
                if okMax or okKinds then stampRule("events") end
                GuildOS:Print(L["Calendar rules reset to the defaults."])
                F:Refresh()
            end, w = 180 } }, { gap = 10 })
        else
            F:Value(L["Event types non-officers may create:"], function()
                local names = {}
                for _, k in ipairs(Cal.KINDS) do
                    if isOpen(k) then names[#names + 1] = Cal:KindLabel(k) end
                end
                return #names > 0 and table.concat(names, ", ") or L["None"]
            end)
        end
        stampLine(F, S, "events")
    end

    -- The second column: attendance, readiness and !note.
    F:Column()

    -- The guild's attendance weights (issue #55): what a raid outside any core scores with, and what a
    -- core takes when it set none of its own (Raids > Cores). 0 turns one off.
    if RT then
        section("attendance", L["Attendance"])
        F:Note(L["Each penalty comes off a base score of 100. Set a penalty to 0 to turn it off."], { gap = 0 })
        F:Note(L["For raids outside a core, and for every core that set none of its own."])
        local meaning = L["Late: missed the first snapshot. Left early: missed the last."]
        if GuildOS.ConsumableChecker then meaning = meaning .. " " .. L["No consumables: under half the snapshots."] end
        F:Note(meaning)
        F:Value(L["Penalties"], function() return penaltiesOn() and L["On"] or L["Off"] end, { gap = 10 })
        if isOfficer and GuildOS.CoreManager then
            local fields = {}
            for _, p in ipairs(penaltyList()) do
                fields[#fields + 1] = { key = p.key, label = p.short, w = 44, get = function() return penaltyValue(p.key) end }
            end
            F:Inline(fields, { gap = 10, saveText = L["Save"], save = function(items)
                local saved, empty = false, false
                for _, it in ipairs(items) do
                    local val = tonumber(it.box:GetText())
                    if val then
                        GuildOS.CoreManager:SetPenalty(it.fd.key, val, "")
                        saved = true
                    else
                        empty = true
                    end
                end
                if saved then
                    RT:RebuildAttendanceFromSessions()
                    stampRule("attendance")
                    GuildOS:Print(L["Attendance penalty saved."])
                end
                if empty then GuildOS:Print(L["Enter a number for each penalty. 0 turns one off."]) end
                F:Refresh()
            end })
            local toggle = F:Buttons({
                { L["Turn penalties off"], function()
                    local on = penaltiesOn()
                    setPenalties(on and 0 or 10)
                    GuildOS:Print(on and L["Attendance penalties are off."] or L["Attendance penalties are on."])
                    F:Refresh()
                end, w = 170 },
                { L["Reset attendance to defaults"], function()
                    setPenalties(10)
                    GuildOS:Print(L["Attendance rules reset to the defaults."])
                    F:Refresh()
                end, w = 220 },
            }, { gap = 10 })
            F:Sync(function()
                toggle[1].label:SetText(penaltiesOn() and L["Turn penalties off"] or L["Turn penalties on"])
            end)
            -- The raid group the next session is tagged with; Raids > Cores sets it too. Kept out of the reset.
            F:Field(L["Raid Group:"], { w = 160, max = 64, hint = L["Ex: Core 1, Core 2"], gap = 14,
                get = function() return GuildOS.db.raidTracker and GuildOS.db.raidTracker.currentGroupTag or "" end,
                save = function(box)
                    local name = strtrim(box:GetText())
                    RT:SetGroupTag(name)
                    if name == "" then
                        GuildOS:Print(L["Raid group removed."])
                        return
                    end
                    GuildOS:Print(L["Raid group set: "] .. "|cff9966FF" .. name .. "|r")
                    local known = false
                    for _, core in ipairs(GuildOS.CoreManager and GuildOS.CoreManager:GetSortedNames() or {}) do
                        if core == name then known = true break end
                    end
                    if not known then
                        GuildOS:Print(string.format(L["No core is called %s yet. The raid group is saved anyway."], name))
                    end
                end })
        else
            for i, p in ipairs(penaltyList()) do
                F:Value(p.label, function()
                    local v = penaltyValue(p.key)
                    return v > 0 and ("-" .. v) or "0"
                end, { numeric = true, gap = i == 1 and 10 or nil })
            end
        end
        stampLine(F, S, "attendance")
    end

    -- WoW: Forever: the item level a 60 needs to be ready without a warning (issue #206).
    if not GuildOS.Client.isAnniversary and not GuildOS.Client.isRetail and GuildOS.Readiness then
        section("readiness", L["Readiness"])
        if isOfficer then
            F:Field(L["Minimum item level for a level 60:"], { w = 50, max = 4, numeric = true,
                get = function() return GuildOS.Readiness:GetMinIlvl() end,
                save = function(box)
                    local text = strtrim(box:GetText())
                    local n = tonumber(text)
                    -- 1 to 1000, a whole number; the empty box clears it. Readiness keeps the same range.
                    if text ~= "" and not (n and n >= 1 and n <= 1000 and n == math.floor(n)) then
                        GuildOS:Print(L["Enter a whole item level from 1 to 1000, or leave it empty for no minimum."])
                        box:SetText(tostring(GuildOS.Readiness:GetMinIlvl() or ""))
                        return
                    end
                    if GuildOS.Readiness:SetMinIlvl(n) then stampRule("readiness") end
                    box:SetText(tostring(GuildOS.Readiness:GetMinIlvl() or ""))
                end })
            F:Note(L["Leave empty for no minimum. With 200 set, a level 60 at 190 still counts, with a warning."])
            -- The founding letter, for after the prompt was put away (issue #208): the GM records, an
            -- officer suggests.
            if GuildOS.Founding and GuildOS:IsFeatureEnabled("founding") then
                F:Buttons({ { GuildOS.Founding:IsGM() and L["Record the founding date"] or L["Suggest founding date to your GM"],
                    function() GuildOS:ShowFoundingLetter(false) end, w = 240 } }, { gap = 12 })
            end
            stampLine(F, S, "readiness")
        else
            F:Value(L["Minimum item level for a level 60:"], function()
                return GuildOS.Readiness:GetMinIlvl() or L["None"]
            end, { numeric = true })
        end
    end

    -- !note (issue #59): members set their public note by typing !note in guild chat, and a client that
    -- can edit notes applies it.
    if isOfficer then
        section("note", L["The !note command"])
        F:Check(L["Apply !note requests on this client"],
            L["Members still type !note in guild chat. This only changes what this client does with it."],
            function() return GuildOS.db.noteCommand and GuildOS.db.noteCommand.enabled end,
            function(checked)
                if GuildOS.db.noteCommand then GuildOS.db.noteCommand.enabled = checked end
            end)
    end

    -- Copy the rules as text to another officer, and paste theirs in. Pasting needs an officer.
    F:Section(L["Share these rules"], nil, { role = "itemName" })
    F:Note(L["Copy the rules as text to share them with another officer. Paste a copied rules string to apply it."])
    local shareSpecs = { { L["Copy rules"], function() showRulesIO("export") end, w = 140 } }
    if isOfficer then
        shareSpecs[#shareSpecs + 1] = { L["Paste rules"], function() showRulesIO("import") end, w = 140 }
    end
    F:Buttons(shareSpecs, { gap = 10 })
end

PAGES.data = function(F, isOfficer)
    F:Section(L["Your data"])
    F:Buttons({
        { L["Backup"], function() if GuildOS.Backup then GuildOS.Backup:ShowExport() end end, w = 120 },
        { L["Restore"], function() if GuildOS.Backup then GuildOS.Backup:ShowRestore() end end, w = 120 },
        { L["Export Data"], function() if GuildOS.ShowExportChooser then GuildOS:ShowExportChooser() end end, w = 140 },
    })
    F:Buttons({
        { "Copy settings", function() if GuildOS.SettingsShare then GuildOS.SettingsShare:ShowExport() end end, w = 140 },
        { "Paste settings", function() if GuildOS.SettingsShare then GuildOS.SettingsShare:ShowImport() end end, w = 140 },
    })
    F:Note("Copy or paste only the Settings page (not the guild's data) between characters or computers.", { gap = 6 })
    F:Note(L["Export/import all OutlawOS data for this guild"], { gap = 6 })

    -- The owner's preview of the guildless screen: the choice window as a guildless character sees it.
    if GuildOS.GuildlessStart and GuildOS.GuildlessStart:IsPreviewer() then
        F:Section(L["Guildless screen"])
        F:Action(L["Preview the guildless screen"], L["Shows the choice screen as a guildless character sees it. Nothing is saved or sent."], function() GuildOS.GuildlessStart:Preview() end)
    end

    -- The owner's sync button: every client refreshes who is online and sends its member data (CommSystem).
    if GuildOS.CommSystem and GuildOS.CommSystem:IsSyncOwner() then
        F:Section(L["Sync"])
        F:Action(L["Sync everyone now"], L["Every OutlawOS client refreshes who is online and sends its member data. Only you see this button."], function() GuildOS.CommSystem:SyncEveryone() end)
    end

    -- What /outlawos scan, errors, selftest, probe, probe chat and style preview do (#142).
    F:Section(L["Diagnostics"])
    F:Buttons({
        { L["Collect my data"], function() GuildOS:CollectMyDataNow() end },
        { L["View Errors"], function() GuildOS:ShowErrors() end },
        { L["Self-test"], function() if GuildOS.SelfTest then GuildOS.SelfTest:Run() end end },
        { L["Probe the client"], function() if GuildOS.Probe then GuildOS.Probe:Run() end end },
        { L["Probe chat"], function()
            -- It posts two lines in guild chat: asked first.
            GuildOS.Dialogs["GUILDOS_PROBE_CHAT"] = GuildOS.Dialogs["GUILDOS_PROBE_CHAT"] or {
                text = L["Post two test lines in guild chat?"],
                button1 = L["Probe chat"], button2 = L["Cancel"],
                OnAccept = function() if GuildOS.Probe then GuildOS.Probe:RunChat() end end,
                timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
            }
            GuildOS:ShowDialog("GUILDOS_PROBE_CHAT")
        end },
        { L["Style preview"], function() if GuildOS.Style then GuildOS.Style:ShowPreview() end end },
    })
    F:Note(L["The results go to the chat window."], { gap = 6 })
    F:Check(L["Debug logging"], L["Until the next reload."],
        function() return GuildOS.Logger and GuildOS.Logger.debug end,
        function(checked)
            if GuildOS.Logger then GuildOS.Logger.debug = checked end
        end, { gap = 12 })

    if isOfficer then
        F:Section(L["Test functions"])
        F:Note(L["All the tests now live in Toolkit > Tests."], { gap = 6 })
        F:Buttons({ { L["Open Tests"], function()
            if UI.OpenWindow then UI:OpenWindow("management", "tk:tests") end
        end, w = 140 } }, { gap = 6 })
    end

    F:Section(L["About"])
    local ver = UI:CreateText(F.content, "OutlawOS v" .. (GuildOS.VERSION or "?"), 12, C.text.r, C.text.g, C.text.b)
    F:Row(ver, { h = 16 })
    F:Note(L["Made with care by "] .. "Chehul, rehauled for EKO by Vyctoria")
    -- Retail has no attunements (ADR-0026, issue #177); its wishlist came with issue #185.
    F:Note(GuildOS.Client.isRetail
        and L["OutlawOS syncs your gear, professions, spec and wishlist with guildmates running the addon. Officer notes and trials stay officer-only."]
        or L["OutlawOS syncs your gear, professions, attunements, spec and wishlist with guildmates running the addon. Officer notes and trials stay officer-only."],
        { gap = 8 })
    F:Note(L["Type /outlawos help to see every command."], { gap = 8 })
    F:Buttons({ { L["Links"], function()
        GuildOS:ShowExportPopup(L["OutlawOS Links"],
            -- The site first: it is the one link here that does something for the person reading it.
            "App:  https://guildos.me\n"
            .. "GitHub:  https://github.com/PrincessVyctoria/OutlawsOS",
            150)
    end, w = 120 } }, { gap = 10 })
    F:Note(L["Project page, bug reports and updates"], { gap = 6 })

    -- /outlawos reset, behind a confirmation: it cannot be undone. Last, and red.
    F:Section(L["Danger zone"])
    F:Buttons({ { L["Erase guild data"], function()
        GuildOS.Dialogs["GUILDOS_ERASE_GUILD"] = GuildOS.Dialogs["GUILDOS_ERASE_GUILD"] or {
            text = L["Erase all OutlawOS data for this guild and reload the interface? This cannot be undone."],
            button1 = L["Erase guild data"], button2 = L["Cancel"],
            OnAccept = function() GuildOS:EraseGuildData() end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        GuildOS:ShowDialog("GUILDOS_ERASE_GUILD")
    end, w = 170, variant = "danger" } })
    F:Note(L["Removes every OutlawOS record of this guild on this PC, then reloads."], { gap = 6 })
end

----------------------------------------------------------------------
-- Building a page into a frame. A page is rebuilt only when what it shows
-- changed shape (rank, the guild's ranks, a module's data appearing); the
-- values are re-read on every refresh.
----------------------------------------------------------------------
local function shapeOf(key, isOfficer)
    local parts = { key, isOfficer and "officer" or "member" }
    if key == "rules" and GuildControlGetNumRanks then
        for i = 1, GuildControlGetNumRanks() or 0 do   -- a rank renamed is a new shape too
            parts[#parts + 1] = tostring(GuildControlGetRankName and GuildControlGetRankName(i) or i)
        end
    elseif key == "modules" then
        for _, def in ipairs(UI:AllFeatures(nil)) do parts[#parts + 1] = def.id end
    elseif key == "chat" then
        parts[#parts + 1] = (GuildOS.db.mentions and "mentions" or "") .. (GuildOS.db.lfgPrefs and "lfg" or "")
    end
    return table.concat(parts, ":")
end

function GuildOS:RefreshSettingsPanel(content, key)
    key = OLD_KEYS[key] or key
    if not PAGES[key] then key = "profile" end
    boot = boot or { font = GuildOSDB and GuildOSDB.font == "game", footer = GuildOS:GetSetting("hideFooter") == true, locale = GuildOS.Locale, modules = {} }
    local isOfficer = GuildOS:IsOfficer()
    local shape = shapeOf(key, isOfficer)
    local F = content.__settingsForm
    if not F or content.__settingsShape ~= shape then
        if F then
            for _, child in pairs({ content:GetChildren() }) do child:Hide() end
            for _, region in pairs({ content:GetRegions() }) do region:Hide() end
        end
        if F and F.cards then for _, c in ipairs(F.cards) do c:Hide() end end
        F = newForm(content, { bright = key == "rules", key = key, art = content.__art, narrow = GuildOS:NarrowMode() == "pact" })
        PAGES[key](F, isOfficer)
        content.__settingsForm, content.__settingsShape = F, shape
    end
    F:Refresh()
    return F
end

-- The art version's frame: a rail of the six pages on the left with the search on top, the page as
-- cards on the right, and the reload note as a card along the bottom.
-- The Web page (UI/WebPanel.lua) is a sub-tab of Settings. It lays itself out in its scroll area and reports
-- its height, which the scroll area takes, so the page scrolls like the form pages.
local function buildWebPage(content, mainFrame)
    if content.__webPanel then return end
    local panel = GuildOS:CreateWebPanel(content, mainFrame)
    content.__webPanel = panel
    local relayout = panel.Relayout
    -- The plain page reports its own height. The card version (OutlawOS look) lays itself out to fill
    -- whatever area it has, so it gets the scroll area's height, but never less than its cards need.
    local sf = content:GetParent()
    local function fitHeight(self)
        if self.contentHeight then content:SetHeight(self.contentHeight); return end
        local h = sf and sf.GetHeight and sf:GetHeight() or 0
        content:SetHeight(math.max(h, 760))
    end
    panel.Relayout = function(self, w, h)
        fitHeight(self)
        relayout(self, w, h)
        fitHeight(self)
    end
    if sf and sf.HookScript then
        sf:HookScript("OnSizeChanged", function() if panel:IsVisible() then panel:Relayout() end end)
    end
    panel:Relayout()
    if C_Timer and C_Timer.After then C_Timer.After(0.1, function() panel:Relayout() end) end
end

local function buildSettingsArt(parent)
    local Art = GuildOS.Art
    parent.subPanels = {}
    parent.activeSub = parent.activeSub or "profile"
    local RAIL_W = 250
    local ICONS = { profile = "Interface\\Icons\\INV_Misc_GroupNeedMore", interface = "Interface\\Icons\\INV_Misc_Spyglass_02",
        chat = "Interface\\Icons\\INV_Letter_15", modules = "Interface\\Icons\\INV_Misc_EngGizmos_01",
        rules = "Interface\\Icons\\INV_Scroll_03", data = "Interface\\Icons\\INV_Misc_Bag_10",
        web = "Interface\\Icons\\INV_Misc_Map_01" }
    local NAMES = { chat = L["Chat & Alerts"], rules = L["Guild Rules"], data = L["Data"] }

    local rail = Art.Ornate(parent, 24)
    rail:SetPoint("TOPLEFT", 10, -8); rail:SetPoint("BOTTOMLEFT", 10, 10); rail:SetWidth(RAIL_W)

    -- The search, on top of the rail.
    local sbox = CreateFrame("Frame", nil, rail); sbox:SetHeight(38)
    sbox:SetPoint("TOPLEFT", 12, -14); sbox:SetPoint("TOPRIGHT", -12, -14)
    local sbg = sbox:CreateTexture(nil, "BACKGROUND"); sbg:SetTexture(Art.Tex("tv_input")); sbg:SetAllPoints()
    local searchBox = CreateFrame("EditBox", nil, sbox); searchBox:SetAllPoints(); searchBox:SetAutoFocus(false)
    searchBox:SetTextInsets(12, 34, 0, 0); Art.RefFont(searchBox, 16); searchBox:SetTextColor(0.93, 0.90, 0.83); searchBox:SetMaxLetters(30)
    local hint = sbox:CreateFontString(nil, "OVERLAY"); Art.RefFont(hint, 16); hint:SetTextColor(0.66, 0.63, 0.57); hint:SetPoint("LEFT", 13, 0)
    hint:SetText(L["Search settings..."])
    local mag = sbox:CreateTexture(nil, "OVERLAY"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(16, 16); mag:SetPoint("RIGHT", -12, -1)
    searchBox:SetScript("OnEditFocusGained", function() hint:Hide() end)
    searchBox:SetScript("OnEditFocusLost", function(self) hint:SetShown((self:GetText() or "") == "") end)

    local results = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    results:SetPoint("TOPLEFT", sbox, "BOTTOMLEFT", 0, -2)
    results:SetSize(420, 20)
    results:SetFrameStrata("DIALOG")
    results:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    results:SetBackdropColor(0.03, 0.05, 0.09, 0.98)
    results:SetBackdropBorderColor(0.75, 0.58, 0.32, 0.8)
    results:Hide()
    local resultRows = {}
    local RESULTS_MAX = 8
    local selectSub
    local function pageLabel(key)
        if NAMES[key] then return NAMES[key] end
        for _, s2 in ipairs(SUBS) do if s2.key == key then return s2.label end end
        return key
    end
    local function runSearch(text)
        text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        for _, r in ipairs(resultRows) do r:Hide() end
        if #text < 2 then results:Hide(); return end
        for _, s2 in ipairs(SUBS) do
            local info = parent.subPanels[s2.key]
            if info and not INDEX[s2.key] and s2.key ~= "web" then
                GuildOS:SafeCall(function() info.form = GuildOS:RefreshSettingsPanel(info.content, s2.key) end)
            end
        end
        local found = {}
        for _, s2 in ipairs(SUBS) do
            for _, line in ipairs(INDEX[s2.key] or {}) do
                if line:lower():find(text, 1, true) then
                    found[#found + 1] = { key = s2.key, text = line }
                    if #found >= RESULTS_MAX then break end
                end
            end
            if #found >= RESULTS_MAX then break end
        end
        local function row(i)
            local r = resultRows[i]
            if not r then
                r = CreateFrame("Button", nil, results); r:SetSize(410, 26); r:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 28)
                r.label = r:CreateFontString(nil, "OVERLAY"); Art.RefFont(r.label, 15); r.label:SetPoint("LEFT", 8, 0)
                r.label:SetTextColor(0.98, 0.94, 0.85); r.label:SetJustifyH("LEFT")
                local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.6, 0.10); hl:SetAllPoints()
                resultRows[i] = r
            end
            return r
        end
        for i, hit in ipairs(found) do
            local r = row(i)
            r.label:SetText("|cffd9b46a" .. pageLabel(hit.key) .. "|r  \226\128\186  " .. string.sub(hit.text, 1, 60))
            r:SetScript("OnClick", function()
                results:Hide(); searchBox:SetText(""); searchBox:ClearFocus(); selectSub(hit.key)
            end)
            r:Show()
        end
        if #found == 0 then
            local r = row(1)
            r.label:SetText(L["Nothing matches that."]); r:SetScript("OnClick", function() results:Hide() end); r:Show()
            found[1] = true
        end
        results:SetHeight(10 + #found * 28)
        results:Show()
    end
    searchBox:SetScript("OnTextChanged", function(self) runSearch(self:GetText()) end)
    searchBox:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus(); results:Hide() end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- The reload note.
    strip = Art.Ornate(parent, 22)
    strip:SetPoint("BOTTOMLEFT", rail, "BOTTOMRIGHT", 14, 0)
    strip:SetPoint("BOTTOMRIGHT", -12, 10)
    strip:SetHeight(74)
    local bang = strip:CreateTexture(nil, "ARTWORK"); bang:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"); bang:SetSize(34, 34)
    bang:SetPoint("LEFT", 24, 0)
    local head = strip:CreateFontString(nil, "OVERLAY"); Art.SetSerif(head, 21, "", "serifBold"); head:SetTextColor(0.98, 0.94, 0.85)
    head:SetPoint("TOPLEFT", bang, "TOPRIGHT", 14, 4); head:SetText(L["Changes apply after a reload:"])
    strip.text = strip:CreateFontString(nil, "OVERLAY"); Art.RefFont(strip.text, 15); strip.text:SetTextColor(0.95, 0.75, 0.35)
    strip.text:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4); strip.text:SetJustifyH("LEFT")
    local reload = UI:CreateButton(strip, L["Reload"], 170, 40)
    Art.Face(reload, "ld_btn_dark", 19)
    reload:SetPoint("RIGHT", -24, 0)
    reload:SetScript("OnClick", function() ReloadUI() end)
    strip:Hide()

    local function anchorScroll(info, stripShown)
        info.scroll:ClearAllPoints()
        info.scroll:SetPoint("TOPLEFT", rail, "TOPRIGHT", 14, 0)
        info.scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -30, stripShown and (74 + 22) or 10)
    end
    strip.onToggle = function(shown)
        for _, info in pairs(parent.subPanels) do anchorScroll(info, shown) end
    end

    local tabs = {}
    function selectSub(key)
        key = OLD_KEYS[key] or key
        if not parent.subPanels[key] then key = "profile" end
        parent.activeSub = key
        for k, info in pairs(parent.subPanels) do info.scroll:SetShown(k == key) end
        for k, t in pairs(tabs) do
            Art.Face(t, k == key and "ld_btn_gold" or "ld_btn_dark", 20)
            local lb = t.label or t.text
            if lb then lb:SetJustifyH("LEFT"); lb:ClearAllPoints(); lb:SetPoint("LEFT", 60, 0) end
        end
        local info = parent.subPanels[key]
        GuildOS:SafeCall(function()
            if key == "web" then buildWebPage(info.content, parent) else info.form = GuildOS:RefreshSettingsPanel(info.content, key) end
        end)
    end
    parent.SelectSub = selectSub

    for i, s in ipairs(SUBS) do
        local t = UI:CreateButton(rail, NAMES[s.key] or s.label, RAIL_W - 24, 52)
        t:SetPoint("TOPLEFT", 12, -66 - (i - 1) * 62)
        local ic = t:CreateTexture(nil, "OVERLAY", nil, 7); ic:SetTexture(ICONS[s.key]); ic:SetSize(32, 32); ic:SetPoint("LEFT", 16, 0)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:SetScript("OnClick", function() selectSub(s.key) end)
        tabs[s.key] = t
        local scroll, content = UI:CreateScrollFrame(parent, "GuildOSSettings_" .. s.key)
        content.__art = true
        local info = { scroll = scroll, content = content }
        anchorScroll(info, false)
        UI:BindScrollChildWidth(scroll, content, 20)
        scroll:Hide()
        parent.subPanels[s.key] = info
    end

    parent:SetScript("OnShow", function() selectSub(parent.activeSub) end)
    UI:MakeResponsive(parent, function()
        local info = parent.subPanels[parent.activeSub]
        if info and info.form then info.form:Layout(info.content:GetWidth()) end
    end)
    updateStrip()
end

function GuildOS:CreateSettingsPanel(parent, _mainFrame)
    if artOn() then return buildSettingsArt(parent) end
    parent.subPanels = {}
    parent.activeSub = parent.activeSub or "profile"

    -- Anchored on the left only: UI:FlowBar reads GetWidth to wrap (as the Guild hub).
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", 10, -8)
    bar:SetSize(400, TAB_H)
    UI:StyleSubTabBar(bar)

    strip = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    strip:SetPoint("BOTTOMLEFT", 10, 8)
    strip:SetPoint("BOTTOMRIGHT", -12, 8)
    strip:SetHeight(STRIP_H)
    strip:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = GuildOS.UI:Edge(strip) })
    strip:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
    strip:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
    strip.text = UI:CreateText(strip, "", 12, C.text.r, C.text.g, C.text.b)
    strip.text:SetPoint("LEFT", 12, 0)
    local reload = UI:SetButtonVariant(UI:CreateButton(strip, L["Reload"], 120, 24), "primary")
    reload:SetPoint("RIGHT", -5, 0)
    reload:SetScript("OnClick", function() ReloadUI() end)
    strip.text:SetPoint("RIGHT", reload, "LEFT", -12, 0)
    strip.text:SetJustifyH("LEFT")
    strip:Hide()

    local tabs, tabList = {}, {}
    local SEARCH_W = 170
    local searchBox = UI:CreateInput(parent, SEARCH_W, 22, { max = 30, placeholder = L["Search settings"] })
    searchBox:SetPoint("TOPRIGHT", -12, -10)
    local results = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    results:SetPoint("TOPRIGHT", searchBox, "BOTTOMRIGHT", 0, -2)
    results:SetSize(380, 20)
    results:SetFrameStrata("DIALOG")
    results:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    results:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 0.98)
    results:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
    results:Hide()
    local resultRows = {}
    local RESULTS_MAX = 8
    local selectSub
    local function pageLabel(key)
        for _, s2 in ipairs(SUBS) do if s2.key == key then return s2.label end end
        return key
    end
    local function runSearch(text)
        text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        for _, r in ipairs(resultRows) do r:Hide() end
        if #text < 2 then results:Hide(); return end
        -- A page is indexed once it has been built: build the rest, once, so the search covers all of them.
        for _, s2 in ipairs(SUBS) do
            local info = parent.subPanels[s2.key]
            if info and not INDEX[s2.key] and s2.key ~= "web" then
                GuildOS:SafeCall(function() info.form = GuildOS:RefreshSettingsPanel(info.content, s2.key) end)
            end
        end
        local found = {}
        for _, s2 in ipairs(SUBS) do
            local list = INDEX[s2.key]
            for _, line in ipairs(list or {}) do
                if line:lower():find(text, 1, true) then
                    found[#found + 1] = { key = s2.key, text = line }
                    if #found >= RESULTS_MAX then break end
                end
            end
            if #found >= RESULTS_MAX then break end
        end
        for i, hit in ipairs(found) do
            local row = resultRows[i]
            if not row then
                row = UI:CreateButton(results, "", 370, 20)
                row:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 22)
                row.label:SetJustifyH("LEFT")
                resultRows[i] = row
            end
            row.label:SetText(string.format("%s  >  %s", pageLabel(hit.key), string.sub(hit.text, 1, 60)))
            row:SetScript("OnClick", function()
                results:Hide()
                searchBox:SetText("")
                searchBox:ClearFocus()
                selectSub(hit.key)
            end)
            row:Show()
        end
        if #found == 0 then
            local row = resultRows[1]
            if not row then
                row = UI:CreateButton(results, "", 370, 20)
                row:SetPoint("TOPLEFT", 5, -5)
                resultRows[1] = row
            end
            row.label:SetText(L["Nothing matches that."])
            row:SetScript("OnClick", function() results:Hide() end)
            row:Show()
            found[1] = true
        end
        results:SetHeight(10 + #found * 22)
        results:Show()
    end
    searchBox:HookScript("OnTextChanged", function(self) runSearch(self:GetText()) end)
    searchBox:HookScript("OnEscapePressed", function(self) self:SetText(""); results:Hide() end)

    local function anchorScroll(info, stripShown)
        info.scroll:ClearAllPoints()
        info.scroll:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 2, -10)
        info.scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, stripShown and (STRIP_H + 16) or 10)
    end
    strip.onToggle = function(shown)
        for _, info in pairs(parent.subPanels) do anchorScroll(info, shown) end
    end

    function selectSub(key)
        key = OLD_KEYS[key] or key
        if not parent.subPanels[key] then key = "profile" end
        parent.activeSub = key
        for k, info in pairs(parent.subPanels) do info.scroll:SetShown(k == key) end
        for k, t in pairs(tabs) do t:SetActive(k == key) end
        local info = parent.subPanels[key]
        GuildOS:SafeCall(function()
            if key == "web" then buildWebPage(info.content, parent) else info.form = GuildOS:RefreshSettingsPanel(info.content, key) end
        end)
    end
    parent.SelectSub = selectSub   -- deep links: /outlawos open settings <page>

    for _, s in ipairs(SUBS) do
        local t = UI:CreateTab(bar, s.label, TAB_MIN, true)
        t:SetWidth(math.max(TAB_MIN, math.ceil(t.label:GetStringWidth()) + TAB_PAD))
        t:SetScript("OnClick", function() selectSub(s.key) end)
        tabs[s.key] = t
        tabList[#tabList + 1] = t
        local scroll, content = UI:CreateScrollFrame(parent, "GuildOSSettings_" .. s.key)
        local info = { scroll = scroll, content = content }
        anchorScroll(info, false)
        UI:BindScrollChildWidth(scroll, content, 20)
        scroll:Hide()
        parent.subPanels[s.key] = info
    end
    UI:FlowBar(bar, tabList, { gap = 4, rowGap = 4, rowH = TAB_H })

    parent:SetScript("OnShow", function() selectSub(parent.activeSub) end)
    UI:MakeResponsive(parent, function(_, w)
        bar:SetWidth(math.max(TAB_MIN, w - 20 - SEARCH_W - 8))
        UI:FlowBar(bar, tabList, { gap = 4, rowGap = 4, rowH = TAB_H })
        local info = parent.subPanels[parent.activeSub]
        if info and info.form then info.form:Layout(info.content:GetWidth()) end
    end)
    updateStrip()
end
