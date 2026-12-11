----------------------------------------------------------------------
-- Guild OS - Alliance Plus, the drawing: the name menu the chat and the lists share, the guild peek, and the
-- Members, Tools and Calendar views of the Alliance screen. The rules are in Modules/AlliancePlus.lua.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local UI = GuildOS.UI
local C = GuildOS.Colors
local X = {}
GuildOS.AlliancePlusUI = X

local function AP() return GuildOS.AlliancePlus end
local function ALLY() return GuildOS.Alliance end
local function shortOf(s) return type(s) == "string" and (s:match("^([^-]+)") or s) or "" end
local DAY = 86400

local function classHex(class)
    local r, g, b = GuildOS:GetClassColor(class)
    return string.format("%02x%02x%02x", (r or 1) * 255, (g or 1) * 255, (b or 1) * 255)
end
local function guildHex(g) return ALLY() and ALLY().GuildColorHex and ALLY().GuildColorHex(g) or "ffffff" end
local function setShown(w, cond) if cond then w:Show() else w:Hide() end end
local function fillScroll(scroll, content)
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", UI.SCROLL_GUTTER, 0)
    UI:BindScrollChildWidth(scroll, content)
end
local function classLabel(class)
    if not class then return "" end
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class:sub(1, 1) .. class:sub(2):lower()
end

----------------------------------------------------------------------
-- The art kit: the gold strips and serif type of the alliance chat, a gold-bordered frame for a table. Where
-- the Alliance screen's art is not loaded these fall back to the shared widgets.
----------------------------------------------------------------------
local K = {}
local WHITE = "Interface\\Buttons\\WHITE8x8"
local GOLD = { 0.98, 0.82, 0.42 }
local function art() return GuildOS.AllianceArt end
local function serif() local A = GuildOS.Art; return art() and A and A.SetSerif and A or nil end

-- A button of any width. :SetOn(true) lights it (the gold strip); the label is :SetText or .label.
function K.button(parent, text, w, h, opts)
    local a = art()
    if a and a.Button then return a.Button(parent, text, w, h, opts) end
    local b = UI:CreateButton(parent, text, w, h)
    function b:SetOn(on) if UI.SetButtonVariant then UI:SetButtonVariant(self, on and "primary" or "secondary") end end
    return b
end

-- Text in the screen's serif; `kind` "serifBold" for headings.
function K.text(parent, size, r, g, b, kind)
    local fs = UI:CreateText(parent, "", size, r or 1, g or 1, b or 1)
    local A = serif()
    if A then
        pcall(A.SetSerif, fs, size, "", kind or "serif")
        fs:SetTextColor(r or 1, g or 1, b or 1)
    end
    return fs
end

-- A field drawn from a strip ("al_search" has its own magnifier).
function K.field(box, atlas, h, pad, size)
    local a = art()
    if a and a.Field then a.Field(box, atlas, h, pad, size); return true end
    return false
end

-- A dark panel with a gold hairline: what a table sits in.
function K.frame(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.02, 0.03, 0.05, 0.78)
    f:SetBackdropBorderColor(0.66, 0.48, 0.16, 0.95)
    return f
end

-- A table's header row: a warm band with a gold rule under it. Each column button gets a gold serif label
-- and a sort arrow drawn as a texture (the font has no triangle).
function K.header(parent, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(h)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.13, 0.09, 0.035, 0.92)
    local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT"); rule:SetColorTexture(0.66, 0.48, 0.16, 0.9)
    return f
end
function K.headButton(header, h, x, w, label, size)
    local b = CreateFrame("Button", nil, header); b:SetHeight(h); b:SetPoint("LEFT", x, 0); b:SetWidth(w)
    b.fs = K.text(b, size or 15, GOLD[1], GOLD[2], GOLD[3], "serifBold"); b.fs:SetPoint("LEFT"); b.fs:SetJustifyH("LEFT")
    b.fs:SetText(label)
    b.arrow = b:CreateTexture(nil, "OVERLAY"); b.arrow:SetSize(12, 8); b.arrow:Hide()
    b.arrow:SetTexture(((art() and art().Media) or "Interface\\AddOns\\OutlawOS\\Media\\") .. "al_caret.tga")
    b.arrow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    b.arrow:SetPoint("LEFT", b.fs, "RIGHT", 6, 0)
    return b
end
-- Marks the sorted column: the caret points down for descending, up for ascending.
function K.sortMark(hbtn, key, up)
    for k, b in pairs(hbtn) do
        local on = (k == key)
        b.arrow:SetShown(on)
        if on then b.arrow:SetTexCoord(0, 1, up and 1 or 0, up and 0 or 1) end
    end
end

----------------------------------------------------------------------
-- A drop-down menu at the cursor
----------------------------------------------------------------------
local menuFrame
function X.ShowMenu(anchor, items)
    menuFrame = menuFrame or CreateFrame("Frame", "OutlawOSAlliancePlusMenu", UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(menuFrame, function(_, level, list)
        for _, it in ipairs(list or items) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = it.text
            info.notCheckable = true
            info.isTitle = it.title
            info.func = it.func
            if it.menu then info.hasArrow, info.menuList, info.func = true, it.menu, nil end
            UIDropDownMenu_AddButton(info, level)
        end
    end, "MENU")
    ToggleDropDownMenu(1, nil, menuFrame, anchor or "cursor", 0, 0)
end

-- Right-click a name in the chat or a list.
function X.NameMenu(anchor, name, guild)
    local ap = AP()
    name = shortOf(name)
    if name == "" or not ap then return end
    local mine = ALLY() and ALLY():MyGuildName()
    local isMe = name:lower() == shortOf((GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or ""):lower()
    local items = { { text = name, title = true } }
    if not isMe then
        items[#items + 1] = { text = "Whisper", func = function()
            if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. ((GuildOS.WhisperTarget and GuildOS:WhisperTarget(name)) or name) .. " ") end
        end }
        items[#items + 1] = { text = "Invite to group", func = function()
            if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(name) elseif InviteUnit then InviteUnit(name) end
        end }
    end
    if GuildOS.ShowAllyCard then
        items[#items + 1] = { text = "View card", func = function() GuildOS:ShowAllyCard(name, guild, anchor) end }
    end
    items[#items + 1] = { text = "Copy name", func = function() if X.copyBox then X.copyBox(name) end end }
    if not isMe then
        if ap.IsMuted(name) then
            items[#items + 1] = { text = "Unmute " .. name, func = function() ap.Unmute(name) end }
        else
            items[#items + 1] = { text = "Mute " .. name .. " (only you)", func = function() ap.Mute(name); GuildOS:Print(name .. " is muted in the alliance chat. Unmute from Tools > Muted.") end }
        end
        if guild and guild ~= "" and guild ~= mine then
            if ap.DB().muted.guilds[guild] then
                items[#items + 1] = { text = "Unmute guild " .. guild, func = function() ap.MuteGuild(guild, false) end }
            else
                items[#items + 1] = { text = "Mute guild " .. guild .. " (only you)", func = function() ap.MuteGuild(guild, true) end }
            end
        end
    end
    X.ShowMenu(anchor, items)
end

----------------------------------------------------------------------
-- The guild peek: one allied guild's numbers and its most active members
----------------------------------------------------------------------
local peek
function X.GuildPeek(anchor, guild)
    local ap = AP()
    if not ap or not guild then return end
    if not peek then
        local f = CreateFrame("Frame", "OutlawOSAllianceGuildPeek", UIParent, "BackdropTemplate")
        f:SetSize(360, 360); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true); f:EnableMouse(true)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 0.98)
        f:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
        f.title = UI:CreateText(f, "", 15, 1, 0.9, 0.6); f.title:SetPoint("TOPLEFT", 12, -10)
        f.sub = UI:CreateText(f, "", 12, C.textDim.r, C.textDim.g, C.textDim.b); f.sub:SetPoint("TOPLEFT", 12, -32)
        f.classes = UI:CreateText(f, "", 11, C.textDim.r, C.textDim.g, C.textDim.b)
        f.classes:SetPoint("TOPLEFT", 12, -52); f.classes:SetWidth(336); f.classes:SetJustifyH("LEFT"); f.classes:SetWordWrap(true)
        f.rows = {}
        local close = UI:CreateButton(f, "Close", 70, 22); close:SetPoint("BOTTOMRIGHT", -10, 8)
        close:SetScript("OnClick", function() f:Hide() end)
        tinsert(UISpecialFrames, "OutlawOSAllianceGuildPeek")
        peek = f
    end
    local st = ap.GuildStats(guild)
    peek.title:SetText(string.format("|cff%s%s|r", guildHex(guild), guild))
    peek.sub:SetText(string.format("%d known members  |  %d online  |  average level %d", st.n, st.online, st.avg))
    local cls = {}
    for class, n in pairs(st.classes) do cls[#cls + 1] = { class, n } end
    table.sort(cls, function(a, b) return a[2] > b[2] end)
    local parts = {}
    for _, c in ipairs(cls) do parts[#parts + 1] = string.format("|cff%s%s %d|r", classHex(c[1]), classLabel(c[1]), c[2]) end
    peek.classes:SetText(table.concat(parts, "  "))
    for i = 1, 12 do
        local r = peek.rows[i]
        if not r then
            r = CreateFrame("Button", nil, peek); r:SetHeight(18); r:SetPoint("TOPLEFT", 12, -(88 + (i - 1) * 19)); r:SetPoint("RIGHT", peek, "RIGHT", -12, 0)
            r.fs = UI:CreateText(r, "", 12, 1, 1, 1); r.fs:SetPoint("LEFT"); r.fs:SetJustifyH("LEFT")
            r:SetScript("OnClick", function(self, btn)
                if btn == "RightButton" then X.NameMenu(self, self.nm, guild) elseif GuildOS.ShowAllyCard and self.nm then GuildOS:ShowAllyCard(self.nm, guild, self) end
            end)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            peek.rows[i] = r
        end
        local m = st.top[i]
        if m then
            r.nm = m.name
            r.fs:SetText(string.format("%s|cff%s%s|r  |cff9a9a9a%d  %s|r", m.online and "|cff5fd35f\226\151\143|r " or "|cff666666\226\151\143|r ", classHex(m.class), m.name, m.level or 0, m.rank or ""))
            r:Show()
        else r:Hide() end
    end
    peek:ClearAllPoints()
    if anchor then peek:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0) else peek:SetPoint("CENTER") end
    peek:Show(); peek:Raise()
end

----------------------------------------------------------------------
-- A small toggling button: the label says the state
----------------------------------------------------------------------
local function toggle(parent, w, text, onClick)
    local b = UI:CreateButton(parent, text, w, 24)
    b:SetScript("OnClick", onClick)
    return b
end

----------------------------------------------------------------------
-- Members: everyone the pact knows. Search, filters that drop down, sortable columns, pages, and View Profile.
-- A click selects a row; a double-click or View Profile opens the card; right-click is the name menu.
----------------------------------------------------------------------
function X.BuildMembers(panel)
    local F = { sort = "online", up = true, page = 1 }
    local PAGE, ROW = 250, 32

    local HB = 36   -- the controls' row
    local search = UI:CreateInput(panel, 200, HB, { placeholder = "Search by name, rank or main..." })
    search:SetHeight(HB)
    if K.field(search, "al_search", HB, 38, 14) then
        -- the strip carries its own magnifier
    else
        search:SetTextInsets(30, 8, 0, 0)
        local mag = search:CreateTexture(nil, "OVERLAY")
        mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(14, 14); mag:SetPoint("LEFT", 10, 0); mag:SetVertexColor(0.8, 0.72, 0.55)
        if search.placeholder then search.placeholder:ClearAllPoints(); search.placeholder:SetPoint("LEFT", 30, 0) end
    end

    local bOn = K.button(panel, "Online: off", 124, HB, { size = 14 })
    bOn.dot = bOn:CreateTexture(nil, "OVERLAY"); bOn.dot:SetSize(10, 10); bOn.dot:SetPoint("LEFT", 14, 0)
    bOn.dot:SetColorTexture(C.online.r, C.online.g, C.online.b, 1)
    local bLd = K.button(panel, "Leaders: off", 118, HB, { size = 14 })
    local function drop(w, any, key)
        local dd = UI:CreateDropdown(panel, w, HB)
        dd.any = any
        dd:SetOptions({ { value = "", text = any } })
        dd:SetValue("")
        dd.onSelect = function(_, v) F[key] = (v ~= "" and v) or nil; F.page = 1; X.refreshMembers() end
        return dd
    end
    local bG, bP = drop(190, "All guilds", "guild"), drop(160, "Any profession", "prof")
    local bA, bC = drop(170, "Any attunement", "att"), drop(140, "Any class", "class")
    -- The lists come from the data: rebuilt only when the number of players or guilds changes.
    local optSig
    local function syncOptions(all)
        local pact = ALLY() and ALLY():Get()
        local names, ng = {}, 0
        for g in pairs(pact and pact.guilds or {}) do names[#names + 1] = g; ng = ng + 1 end
        local sig = #all .. ":" .. ng
        if sig == optSig then return end
        optSig = sig
        table.sort(names)
        local function list(any, items) local o = { { value = "", text = any } } for _, it in ipairs(items) do o[#o + 1] = it end return o end
        local go = {}
        for _, g in ipairs(names) do go[#go + 1] = { value = g, text = g } end
        bG:SetOptions(list(bG.any, go))
        local po = {}
        for _, pr in ipairs(AP().Professions()) do po[#po + 1] = { value = pr, text = pr } end
        bP:SetOptions(list(bP.any, po))
        local seenA, seenC, an, cn = {}, {}, {}, {}
        for _, r in ipairs(all) do
            for _, a in ipairs(r.atts or {}) do if not seenA[a] then seenA[a] = true; an[#an + 1] = a end end
            if r.class and not seenC[r.class] then seenC[r.class] = true; cn[#cn + 1] = r.class end
        end
        table.sort(an, function(x, y) return tostring(x) < tostring(y) end); table.sort(cn)
        local ao, co = {}, {}
        for _, a in ipairs(an) do ao[#ao + 1] = { value = a, text = tostring(a) } end
        for _, c in ipairs(cn) do
            local r, g, b = GuildOS:GetClassColor(c)
            co[#co + 1] = { value = c, text = classLabel(c), color = { r = r or 1, g = g or 1, b = b or 1 } }
        end
        bA:SetOptions(list(bA.any, ao)); bC:SetOptions(list(bC.any, co))
    end
    bOn:SetScript("OnClick", function() F.online = not F.online or nil; F.page = 1; X.refreshMembers() end)
    bLd:SetScript("OnClick", function() F.leader = not F.leader or nil; F.page = 1; X.refreshMembers() end)

    local count = K.text(panel, 14, C.textSoft.r, C.textSoft.g, C.textSoft.b)

    local COLS = { { "name", "Name", 34, 190 }, { "guild", "Guild", 230, 210 }, { "class", "Class", 446, 96 },
        { "level", "LV", 546, 44 }, { "rank", "Rank", 594, 150 }, { "prof", "Professions", 750, 200 } }
    local tableBox = K.frame(panel)
    local header = K.header(tableBox, 32)
    header:SetPoint("TOPLEFT", 1, -1); header:SetPoint("TOPRIGHT", -1, -1)
    local hbtn = {}
    for _, c in ipairs(COLS) do
        local b = K.headButton(header, 30, c[3], c[4], c[2], 15)
        b:SetScript("OnClick", function()
            if c[1] == "prof" then return end
            if F.sort == c[1] then F.up = not F.up else F.sort, F.up = c[1], true end
            F.page = 1; X.refreshMembers()
        end)
        hbtn[c[1]] = b
    end
    local holder = CreateFrame("Frame", nil, tableBox)
    local scroll, content = UI:CreateScrollFrame(holder, "OutlawOSAllianceMembersScroll")
    fillScroll(scroll, content)

    -- bottom bar
    local view = K.button(panel, "View Profile", 170, 38, { size = 15 })
    view:SetPoint("BOTTOMLEFT", 0, 2)
    local nextB = K.button(panel, ">", 48, 38, { size = 18 }); nextB:SetPoint("BOTTOMRIGHT", 0, 2)
    local pageBox = K.frame(panel); pageBox:SetSize(96, 38); pageBox:SetPoint("RIGHT", nextB, "LEFT", -6, 0)
    local pageFS = K.text(pageBox, 17, C.text.r, C.text.g, C.text.b); pageFS:SetPoint("CENTER"); pageFS:SetText("1 / 1")
    local prevB = K.button(panel, "<", 48, 38, { size = 18 }); prevB:SetPoint("RIGHT", pageBox, "LEFT", -6, 0)

    local function layout()
        local w = panel:GetWidth() or 0
        local wide = w == 0 or w >= 1180
        local order = { bC, bA, bP, bG, bLd, bOn }   -- right to left
        local y = wide and 0 or -(HB + 6)
        for i, b in ipairs(order) do
            b:ClearAllPoints()
            if i == 1 then b:SetPoint("TOPRIGHT", 0, y) else b:SetPoint("RIGHT", order[i - 1], "LEFT", -6, 0) end
        end
        search:ClearAllPoints(); search:SetPoint("TOPLEFT", 0, 0)
        if wide then search:SetPoint("RIGHT", bOn, "LEFT", -10, 0) else search:SetPoint("TOPRIGHT", 0, 0) end
        local top = wide and -(HB + 8) or -(2 * HB + 14)
        count:ClearAllPoints(); count:SetPoint("TOPLEFT", 2, top)
        tableBox:ClearAllPoints(); tableBox:SetPoint("TOPLEFT", 0, top - 26); tableBox:SetPoint("BOTTOMRIGHT", 0, 50)
        holder:ClearAllPoints(); holder:SetPoint("TOPLEFT", 1, -34); holder:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    panel:HookScript("OnSizeChanged", layout)
    layout()

    local pool, shown = {}, {}
    local function keyOf(d) return (d.name or "") .. "|" .. (d.guild or "") end
    local function paintSel()
        for i = 1, #pool do
            local r = pool[i]
            r.sel:SetShown(r:IsShown() and r.d ~= nil and F.sel == keyOf(r.d))
        end
        if F.sel then view:Enable() else view:Disable() end
    end
    local function openCard(d, anchor)
        if not (d and GuildOS.ShowAllyCard) then return end
        if not anchor then
            for i = 1, #pool do if pool[i].d == d and pool[i]:IsShown() then anchor = pool[i]; break end end
        end
        GuildOS:ShowAllyCard(d.name, d.guild, anchor or panel, X.cardList)
    end
    view:SetScript("OnClick", function()
        for _, d in ipairs(shown) do if F.sel == keyOf(d) then openCard(d); return end end
        for _, d in ipairs(X.cardList or {}) do if F.sel == keyOf(d) then openCard(d); return end end
    end)
    prevB:SetScript("OnClick", function() if F.page > 1 then F.page = F.page - 1; X.refreshMembers() end end)
    nextB:SetScript("OnClick", function() F.page = F.page + 1; X.refreshMembers() end)
    search:HookScript("OnTextChanged", function(self) F.text = self:GetText(); F.page = 1; X.refreshMembers() end)

    local function row(i)
        if pool[i] then return pool[i] end
        local r = CreateFrame("Button", nil, content); r:SetHeight(ROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.sel = r:CreateTexture(nil, "BORDER"); r.sel:SetAllPoints(); r.sel:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.2); r.sel:Hide()
        r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(10, 10); r.dot:SetPoint("LEFT", 8, 0)
        local function fs(x, w)
            local f = K.text(r, 16, C.text.r, C.text.g, C.text.b); f:SetPoint("LEFT", x, 0); f:SetWidth(w); f:SetJustifyH("LEFT"); f:SetWordWrap(false); return f
        end
        r.name, r.guild, r.class, r.level, r.rank = fs(34, 190), fs(230, 210), fs(446, 96), fs(546, 44), fs(594, 150)
        r.prof = K.text(r, 14, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        r.prof:SetPoint("LEFT", 750, 0); r.prof:SetPoint("RIGHT", r, "RIGHT", -8, 0); r.prof:SetJustifyH("LEFT"); r.prof:SetWordWrap(false)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self, btn)
            if not self.d then return end
            if btn == "RightButton" then X.NameMenu(self, self.d.name, self.d.guild)
            else F.sel = keyOf(self.d); paintSel() end
        end)
        r:SetScript("OnDoubleClick", function(self) openCard(self.d, self) end)
        r:SetScript("OnEnter", function(self) self.bg:SetColorTexture(C.rowHover.r, C.rowHover.g, C.rowHover.b, 1) end)
        r:SetScript("OnLeave", function(self) local rc = self.alt and C.row2 or C.row1; self.bg:SetColorTexture(rc.r, rc.g, rc.b, rc.a or 1) end)
        pool[i] = r
        return r
    end

    function X.refreshMembers()
        local ap = AP()
        if not ap then return end
        layout()
        local all = ap.Directory()
        syncOptions(all)
        local rows = ap.Filter(all, F)
        ap.SortRows(rows, F.sort, F.up)
        bOn.label:SetText(F.online and "Online: on" or "Online: off"); bOn.dot:SetShown(F.online and true or false)
        bLd.label:SetText(F.leader and "Leaders: on" or "Leaders: off")
        bOn:SetOn(F.online); bLd:SetOn(F.leader)
        bG:SetValue(F.guild or ""); bP:SetValue(F.prof or ""); bA:SetValue(F.att or ""); bC:SetValue(F.class or "")
        K.sortMark(hbtn, F.sort, F.up)
        local online = 0
        for _, r in ipairs(rows) do if r.online then online = online + 1 end end
        local pages = math.max(1, math.ceil(#rows / PAGE))
        if F.page > pages then F.page = pages end
        if F.page < 1 then F.page = 1 end
        count:SetText(#rows == 0 and "Nobody matches these filters."
            or string.format("|cff5fd35f%d online|r  |  %d members%s   |cff8a8472Online for other guilds is a floor: only OutlawOS users report presence.|r",
                online, #rows, pages > 1 and string.format("  |  page %d of %d", F.page, pages) or ""))
        pageFS:SetText(string.format("%d / %d", F.page, pages))
        if F.page > 1 then prevB:Enable() else prevB:Disable() end
        if F.page < pages then nextB:Enable() else nextB:Disable() end
        X.cardList = {}
        for i = 1, math.min(#rows, 2000) do X.cardList[i] = { name = rows[i].name, guild = rows[i].guild } end
        shown = {}
        local first = (F.page - 1) * PAGE
        local n = math.min(PAGE, #rows - first)
        for i = 1, math.max(n, 0) do
            local d, r = rows[first + i], row(i)
            shown[i] = d
            r.d = d; r.alt = (i % 2 == 0)
            local rc = r.alt and C.row2 or C.row1
            r.bg:SetColorTexture(rc.r, rc.g, rc.b, rc.a or 1)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW); r:SetPoint("RIGHT", content, "RIGHT", 0, 0)
            if d.online then r.dot:SetColorTexture(C.online.r, C.online.g, C.online.b, 1) else r.dot:SetColorTexture(C.offline.r, C.offline.g, C.offline.b, 1) end
            local gr = d.leader or (d.rank and d.rank:lower() == "guild master")
            r.name:SetText(string.format("|cff%s%s|r%s", classHex(d.class), d.name, gr and " |cffffd060\226\152\133|r" or ""))
            r.guild:SetText(string.format("|cff%s%s|r", guildHex(d.guild), d.guild or ""))
            r.class:SetText(classLabel(d.class)); r.level:SetText(tostring(d.level or 0)); r.rank:SetText(d.rank or d.leader or "")
            r.prof:SetText((d.profs and #d.profs > 0) and table.concat(d.profs, ", ") or "--")
            r:Show()
        end
        for i = math.max(n, 0) + 1, #pool do pool[i]:Hide() end
        content:SetHeight(math.max(1, math.max(n, 0) * ROW))
        paintSel()
    end
    return X.refreshMembers
end

----------------------------------------------------------------------
-- Tools: who can craft it, pinned notices, the audit log, the mute list
----------------------------------------------------------------------
function X.BuildTools(panel)
    local mode = "craft"
    local F = { sort = "name", up = true }
    local MODES = {
        { "craft", "Who can craft", "Interface\\Icons\\Trade_Engineering" },
        { "pins", "Pinned notices", "Interface\\Icons\\INV_Misc_Note_01" },
        { "audit", "Audit log", "Interface\\Icons\\INV_Misc_Book_09" },
        { "muted", "Muted", "Interface\\Icons\\Spell_Holy_Silence" },
    }
    local function variant(b, on) b:SetOn(on) end
    local chips = {}
    for i, m in ipairs(MODES) do
        local b = K.button(panel, m[2], 200, 42, { size = 16 })
        b:SetPoint("TOPLEFT", (i - 1) * 208, 0)
        local ic = b:CreateTexture(nil, "OVERLAY"); ic:SetSize(26, 26); ic:SetPoint("LEFT", 14, 0)
        ic:SetTexture(m[3]); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 50, 0); b.label:SetPoint("RIGHT", -8, 0); b.label:SetJustifyH("LEFT")
        b:SetScript("OnClick", function() mode = m[1]; X.refreshTools() end)
        chips[m[1]] = b
    end

    ------------------------------------------------------------ search row
    local input = UI:CreateInput(panel, 640, 44, { placeholder = "Type an item name, or paste an item link or id" })
    input:SetPoint("TOPLEFT", 0, -58); input:SetHeight(44)
    if K.field(input, "al_search", 44, 46, 15) then
        input:SetTextInsets(46, 44, 0, 0)   -- the strip carries its own magnifier; room on the right for the clear button
    else
        input:SetTextInsets(40, 44, 0, 0)
        local mag = input:CreateTexture(nil, "OVERLAY")
        mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(16, 16); mag:SetPoint("LEFT", 12, 0); mag:SetVertexColor(0.8, 0.72, 0.55)
        if input.placeholder then input.placeholder:ClearAllPoints(); input.placeholder:SetPoint("LEFT", 40, 0) end
    end
    local xBtn = K.button(panel, "x", 28, 28, { size = 14 }); xBtn:SetPoint("RIGHT", input, "RIGHT", -8, 0)
    xBtn:SetFrameLevel(input:GetFrameLevel() + 3); xBtn:Hide()
    local go = K.button(panel, "Find crafters", 210, 44, { size = 16 }); go:SetPoint("LEFT", input, "RIGHT", 14, 0)
    go:SetOn(true)
    local clearBtn = K.button(panel, "Clear all", 120, 34, { size = 14 }); clearBtn:SetPoint("TOPRIGHT", 0, -60)
    local note = K.text(panel, 14, C.textDim.r, C.textDim.g, C.textDim.b); note:SetPoint("TOPLEFT", 2, -66); note:SetWidth(900); note:SetJustifyH("LEFT")

    ------------------------------------------------------------ the results table (Who can craft)
    local COLS = { { "name", "Name", 38, 330 }, { "guild", "Guild", 424, 330 }, { "prof", "Profession", 784, 200 } }
    local tableBox = K.frame(panel)
    local header = K.header(tableBox, 34)
    header:SetPoint("TOPLEFT", 1, -1); header:SetPoint("TOPRIGHT", -1, -1)
    local hbtn = {}
    for _, c in ipairs(COLS) do
        local b = K.headButton(header, 32, c[3], c[4], c[2], 16)
        b:SetScript("OnClick", function()
            if F.sort == c[1] then F.up = not F.up else F.sort, F.up = c[1], true end
            X.refreshTools()
        end)
        hbtn[c[1]] = b
    end
    local holder = CreateFrame("Frame", nil, tableBox)
    local scroll, content = UI:CreateScrollFrame(holder, "OutlawOSAllianceToolsScroll")
    fillScroll(scroll, content)
    local foot = K.frame(panel)
    foot:SetPoint("BOTTOMLEFT", 0, 0); foot:SetPoint("BOTTOMRIGHT", 0, 0); foot:SetHeight(60)
    local footFS = K.text(foot, 18, C.text.r, C.text.g, C.text.b); footFS:SetPoint("CENTER")
    local hint = K.text(panel, 16, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    hint:SetText("Type an item name (it completes as you type) or paste an item link, then Find crafters.\nThis uses the crafter list the alliance already syncs, so it works while crafters are offline.")
    hint:SetPoint("CENTER", panel, "CENTER", 0, -40); hint:SetJustifyH("CENTER")
    local pool, cpool = {}, {}
    local crafters, craftMsg, foundId, classOf = nil, nil, nil, {}

    ------------------------------------------------------------ auto-predict: matching items drop down under the box
    local sugg = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    sugg:SetFrameStrata("TOOLTIP"); sugg:SetToplevel(true)
    sugg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    sugg:SetBackdropColor(0.04, 0.05, 0.08, 0.98); sugg:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
    sugg:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -2)
    sugg:Hide()
    local SROW = 36
    local sbtns, sitems = {}, {}
    local function iconOf(id)
        local t = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
        return t or "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    local function pick(it)
        if not it then return end
        input:SetText(it.name)
        sugg:Hide()
        input:ClearFocus()
        go:Click()
    end
    local function showSuggestions()
        local ap = AP()
        local text = input:GetText() or ""
        if not ap or mode ~= "craft" or #text < 2 or text:find("item:", 1, true) or tonumber(text) then sugg:Hide(); return end
        ap.StartItems()
        sitems = ap.SuggestItems(text, 7)
        if #sitems == 0 or (#sitems == 1 and sitems[1].lname == text:lower()) then sugg:Hide(); return end
        sugg:SetWidth(input:GetWidth() or 640)
        for i, it in ipairs(sitems) do
            local b = sbtns[i]
            if not b then
                b = CreateFrame("Button", nil, sugg)
                b:SetHeight(SROW)
                b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * SROW); b:SetPoint("RIGHT", sugg, "RIGHT", -4, 0)
                b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.9, 0.5, 0.15)
                b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetSize(28, 28); b.ic:SetPoint("LEFT", 6, 0); b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b.fs = K.text(b, 16, 1, 1, 1); b.fs:SetPoint("LEFT", 44, 0); b.fs:SetPoint("RIGHT", -8, 0); b.fs:SetJustifyH("LEFT"); b.fs:SetWordWrap(false)
                b:SetScript("OnClick", function(self) pick(self.it) end)
                sbtns[i] = b
            end
            b.it = it
            b.ic:SetTexture(iconOf(it.id))
            local at = it.name:lower():find(text:lower(), 1, true)
            if at then
                b.fs:SetText(it.name:sub(1, at - 1) .. "|cffffd060" .. it.name:sub(at, at + #text - 1) .. "|r" .. it.name:sub(at + #text))
            else
                b.fs:SetText(it.name)
            end
            b:Show()
        end
        for i = #sitems + 1, #sbtns do sbtns[i]:Hide() end
        sugg:SetHeight(8 + #sitems * SROW)
        sugg:Show(); sugg:Raise()
    end
    input:HookScript("OnTextChanged", function(self, user)
        xBtn:SetShown((self:GetText() or "") ~= "")
        if user then showSuggestions() end
    end)
    input:HookScript("OnEditFocusLost", function() C_Timer.After(0.15, function() if not input:HasFocus() then sugg:Hide() end end) end)
    input:HookScript("OnEscapePressed", function() sugg:Hide() end)
    input:SetScript("OnTabPressed", function() if sugg:IsShown() and sitems[1] then input:SetText(sitems[1].name); sugg:Hide() end end)
    panel:HookScript("OnHide", function() sugg:Hide() end)

    ------------------------------------------------------------ rows
    local function row(i)   -- the plain list the other three tools use
        if pool[i] then return pool[i] end
        local r = CreateFrame("Frame", nil, content); r:SetHeight(30)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.a = K.text(r, 14, C.textDim.r, C.textDim.g, C.textDim.b); r.a:SetPoint("LEFT", 8, 0); r.a:SetWidth(130); r.a:SetJustifyH("LEFT"); r.a:SetWordWrap(false)
        r.b = K.text(r, 15, C.text.r, C.text.g, C.text.b); r.b:SetPoint("LEFT", 150, 0); r.b:SetPoint("RIGHT", r, "RIGHT", -116, 0); r.b:SetJustifyH("LEFT"); r.b:SetWordWrap(false)
        r.btn = K.button(r, "", 104, 28, { size = 13 }); r.btn:SetPoint("RIGHT", -6, 0)
        pool[i] = r
        return r
    end
    local function crow(i)   -- one crafter
        if cpool[i] then return cpool[i] end
        local r = CreateFrame("Frame", nil, content); r:SetHeight(34)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(11, 11); r.dot:SetPoint("LEFT", 10, 0)
        local function fs(x, w)
            local f = K.text(r, 17, C.text.r, C.text.g, C.text.b); f:SetPoint("LEFT", x, 0); f:SetWidth(w); f:SetJustifyH("LEFT"); f:SetWordWrap(false); return f
        end
        r.nm, r.gd, r.pf = fs(38, 330), fs(424, 330), fs(784, 200)
        r.btn = K.button(r, "Whisper", 100, 28, { size = 13 }); r.btn:SetPoint("RIGHT", -8, 0)
        cpool[i] = r
        return r
    end

    local function paintRows(list)
        for i, d in ipairs(list) do
            local r = row(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 32); r:SetPoint("RIGHT", content, "RIGHT", 0, 0)
            local rc = (i % 2 == 0) and C.row2 or C.row1
            r.bg:SetColorTexture(rc.r, rc.g, rc.b, rc.a or 1)
            r.a:SetText(d.a or ""); r.b:SetText(d.b or "")
            if d.btn then r.btn.label:SetText(d.btn); r.btn:SetScript("OnClick", d.fn); r.btn:Show() else r.btn:Hide() end
            r:Show()
        end
        for i = #list + 1, #pool do pool[i]:Hide() end
        content:SetHeight(math.max(1, #list * 32))
    end

    local function sortedCrafters()
        local out = {}
        for _, c in ipairs(crafters or {}) do out[#out + 1] = c end
        local k = F.sort
        local function key(c)
            if k == "guild" then return (c.guild or ""):lower() end
            if k == "prof" then return (c.prof or c.profession or c.p or ""):lower() end
            return (c.name or c.n or ""):lower()
        end
        table.sort(out, function(a, b)
            local x, y = key(a), key(b)
            if x ~= y then if F.up then return x < y else return x > y end end
            return (a.name or "") < (b.name or "")
        end)
        return out
    end
    local function paintCrafters()
        local list = sortedCrafters()
        for i, c in ipairs(list) do
            local r = crow(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 36); r:SetPoint("RIGHT", content, "RIGHT", 0, 0)
            local rc = (i % 2 == 0) and C.row2 or C.row1
            r.bg:SetColorTexture(rc.r, rc.g, rc.b, rc.a or 1)
            local nm = c.name or c.n or tostring(c)
            if c.online then r.dot:SetColorTexture(C.online.r, C.online.g, C.online.b, 1) else r.dot:SetColorTexture(C.offline.r, C.offline.g, C.offline.b, 1) end
            local cls = classOf[shortOf(nm):lower()]
            r.nm:SetText(cls and string.format("|cff%s%s|r", classHex(cls), nm) or nm)
            r.gd:SetText(string.format("|cff%s%s|r", guildHex(c.guild), c.guild or ""))
            r.pf:SetText(c.prof or c.profession or c.p or "")
            r.btn:SetScript("OnClick", function() if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. nm .. " ") end end)
            r:Show()
        end
        for i = #list + 1, #cpool do cpool[i]:Hide() end
        content:SetHeight(math.max(1, #list * 36))
    end

    local function ago(t) return GuildOS.TimeAgo and GuildOS:TimeAgo(t) or date("%m-%d %H:%M", t) end

    function X.refreshTools()
        local ap = AP()
        if not ap then return end
        for k, b in pairs(chips) do variant(b, k == mode) end
        local craft = mode == "craft"
        if craft and ap.StartItems then ap.StartItems() end
        local w = panel:GetWidth() or 0
        input:SetWidth(w > 0 and math.max(260, math.min(700, w - 260)) or 640)
        setShown(input, craft); setShown(go, craft); setShown(clearBtn, mode == "muted" and #ap.MutedList() > 0)
        xBtn:SetShown(craft and (input:GetText() or "") ~= "")
        note:SetShown(not craft)
        local searched = craft and (crafters ~= nil or craftMsg ~= nil)
        hint:SetShown(craft and not searched)
        foot:SetShown(searched)
        K.sortMark(hbtn, F.sort, F.up)
        -- The framed table: the header band is inside it for a crafter search, the plain lists have none.
        tableBox:ClearAllPoints()
        header:SetShown(craft and crafters ~= nil and #crafters > 0)
        tableBox:SetShown(craft and crafters ~= nil and #crafters > 0 or not craft)
        holder:ClearAllPoints()
        if craft then
            tableBox:SetPoint("TOPLEFT", 0, -112); tableBox:SetPoint("BOTTOMRIGHT", 0, searched and 72 or 0)
            holder:SetPoint("TOPLEFT", 1, -36); holder:SetPoint("BOTTOMRIGHT", -1, 1)
        else
            tableBox:SetPoint("TOPLEFT", 0, -98); tableBox:SetPoint("BOTTOMRIGHT", 0, 0)
            holder:SetPoint("TOPLEFT", 1, -2); holder:SetPoint("BOTTOMRIGHT", -1, 1)
        end
        local list = {}
        if craft then
            if craftMsg then
                footFS:SetText(craftMsg)
            elseif crafters and foundId and AP().ItemName(foundId) then
                local n = #crafters
                footFS:SetText(string.format("%d crafter%s found for \226\128\156%s\226\128\157.", n, n == 1 and "" or "s", AP().ItemName(foundId)))
            elseif crafters then
                footFS:SetText(string.format("%d crafter%s found.", #crafters, #crafters == 1 and "" or "s"))
            end
            for _, r in ipairs(pool) do r:Hide() end
            if crafters and #crafters > 0 then paintCrafters() else for _, r in ipairs(cpool) do r:Hide() end; content:SetHeight(1) end
            return
        end
        for _, r in ipairs(cpool) do r:Hide() end
        if mode == "pins" then
            note:SetText("Every notice pinned in the alliance chat, newest first. An ambassador can pin an old one again.")
            local can = ALLY() and ALLY():CanAdminister()
            for _, p in ipairs(ap.DB().pins) do
                list[#list + 1] = { a = ago(p.ts or 0), b = string.format("%s |cff9a9a9a- %s, %s|r", p.text or "", p.by or "?", p.guild or ""),
                    btn = can and "Pin again" or nil, fn = function() local ok, err = ALLY():PinMessage(p.text); if not ok and err then GuildOS:Print(err) end; X.refreshTools() end }
            end
            if #list == 0 then list[1] = { a = "", b = "Nothing has been pinned yet." } end
        elseif mode == "audit" then
            note:SetText("What changed in the pact, who did it, and when. Kept on this client for the last 200 changes.")
            for _, e in ipairs(ap.DB().audit) do
                list[#list + 1] = { a = ago(e.t or 0), b = string.format("%s  |cff9a9a9a- %s|r", e.text or "", e.by or "?") }
            end
            if #list == 0 then list[1] = { a = "", b = "No changes recorded yet." } end
        else
            note:SetText("Muted players and guilds. This only affects you; nobody is told.")
            for _, n in ipairs(ap.MutedList()) do
                list[#list + 1] = { a = n:sub(1, 1) == "[" and "Guild" or "Player", b = n, btn = "Unmute",
                    fn = function() if n:sub(1, 1) == "[" then ap.MuteGuild(n:sub(2, -2), false) else ap.Unmute(n) end; X.refreshTools() end }
            end
            if #list == 0 then list[1] = { a = "", b = "Nobody is muted. Right-click a name in the chat to mute them." } end
        end
        paintRows(list)
    end
    go:SetScript("OnClick", function()
        local list, err, id = AP().FindCrafters(input:GetText())
        sugg:Hide()
        crafters, foundId = list, id
        craftMsg = err or ((list and #list == 0) and "Nobody in the alliance is known to craft that item." or nil)
        classOf = {}
        for _, r in ipairs(AP().Directory()) do if r.name and r.class then classOf[shortOf(r.name):lower()] = r.class end end
        X.refreshTools()
    end)
    xBtn:SetScript("OnClick", function()
        input:SetText(""); sugg:Hide()
        crafters, craftMsg, foundId = nil, nil, nil
        X.refreshTools()
        input:SetFocus()
    end)
    input:SetScript("OnEnterPressed", function()
        -- Enter takes the top suggestion when the box holds a part of a name.
        if sugg:IsShown() and sitems[1] then pick(sitems[1]) else go:Click() end
    end)
    -- The names finish loading a moment after the tab opens: refresh the drop-down if one is open.
    if AP() and AP().OnItemsReady then AP().OnItemsReady(function() if sugg:IsShown() or input:HasFocus() then showSuggestions() end end) end
    clearBtn:SetScript("OnClick", function() AP().ClearMutes(); X.refreshTools() end)
    return X.refreshTools
end

----------------------------------------------------------------------
-- Calendar: the pact's events laid out by week (15)
----------------------------------------------------------------------
function X.BuildCalendar(panel)
    local offset = 0   -- weeks from this one
    local BH = 38
    local prev = K.button(panel, "\226\128\185  Prev", 108, BH, { size = 14 }); prev:SetPoint("TOPLEFT", 0, 0)
    local today = K.button(panel, "This week", 128, BH, { size = 14 }); today:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    local nxt = K.button(panel, "Next  \226\128\186", 108, BH, { size = 14 }); nxt:SetPoint("LEFT", today, "RIGHT", 8, 0)
    local range = K.text(panel, 18, 1, 0.9, 0.6); range:SetPoint("LEFT", nxt, "RIGHT", 20, 0)
    local rem = K.button(panel, "Reminders: on", 180, BH, { size = 14 })
    rem:SetPoint("TOPRIGHT", 0, 0)
    rem.dot = rem:CreateTexture(nil, "OVERLAY"); rem.dot:SetSize(10, 10); rem.dot:SetPoint("LEFT", 16, 0)
    rem.dot:SetColorTexture(C.online.r, C.online.g, C.online.b, 1)
    rem:SetScript("OnClick", function()
        local d = AP().DB(); d.reminders = not d.reminders; X.refreshCalendar()
    end)
    -- Alliance ambassadors can make an event from here as well as from the Overview.
    local create = K.button(panel, "+  Create Event", 170, BH, { size = 14 })
    create:SetPoint("RIGHT", rem, "LEFT", -10, 0)
    create:SetOn(true)
    create:SetScript("OnClick", function()
        if GuildOS.OpenAllianceEventEditor then GuildOS.OpenAllianceEventEditor()
        else GuildOS:Print("The event editor is not available right now.") end
    end)
    local hint = K.text(panel, 14, C.textDim.r, C.textDim.g, C.textDim.b)
    hint:SetText("Click an event to copy its details. Reminders print in chat 15 minutes before the start.")
    hint:SetPoint("TOPLEFT", 2, -48)
    local TOP, CARD, GAP = 76, 112, 6
    local cols = {}
    for i = 1, 7 do
        local f = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.02, 0.03, 0.05, 0.78); f:SetBackdropBorderColor(0.55, 0.40, 0.14, 0.95)
        f.head = K.text(f, 18, 1, 0.9, 0.6); f.head:SetPoint("TOP", 0, -9)
        f.rule = f:CreateTexture(nil, "ARTWORK"); f.rule:SetHeight(1); f.rule:SetColorTexture(0.55, 0.40, 0.14, 0.8)
        f.rule:SetPoint("TOPLEFT", 8, -36); f.rule:SetPoint("TOPRIGHT", -8, -36)
        f.more = K.text(f, 13, C.textDim.r, C.textDim.g, C.textDim.b); f.more:SetPoint("BOTTOM", 0, 8)
        f.items = {}
        cols[i] = f
    end
    local function layout()
        local w, h = panel:GetWidth() or 900, panel:GetHeight() or 500
        local cw = math.floor((w - 6 * GAP) / 7)
        for i, f in ipairs(cols) do
            f:ClearAllPoints(); f:SetPoint("TOPLEFT", (i - 1) * (cw + GAP), -TOP); f:SetSize(cw, math.max(240, h - TOP))
        end
        return cw, math.max(240, h - TOP)
    end
    local function item(col, j)
        if col.items[j] then return col.items[j] end
        local b = CreateFrame("Button", nil, col, "BackdropTemplate"); b:SetHeight(CARD)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        b.strip = b:CreateTexture(nil, "ARTWORK"); b.strip:SetPoint("TOPLEFT"); b.strip:SetPoint("BOTTOMLEFT"); b.strip:SetWidth(4)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.9, 0.5, 0.08)
        b.tm = K.text(b, 20, 1, 0.82, 0.38, "serifBold"); b.tm:SetPoint("TOPLEFT", 14, -8)
        b.tt = K.text(b, 17, 1, 1, 1); b.tt:SetPoint("TOPLEFT", 14, -34); b.tt:SetPoint("TOPRIGHT", -8, -34); b.tt:SetJustifyH("LEFT"); b.tt:SetWordWrap(false)
        b.gd = K.text(b, 14, 1, 1, 1); b.gd:SetPoint("TOPLEFT", 14, -56); b.gd:SetPoint("TOPRIGHT", -8, -56); b.gd:SetJustifyH("LEFT"); b.gd:SetJustifyV("TOP"); b.gd:SetWordWrap(true)
        b.ct = K.text(b, 15, 1, 1, 1); b.ct:SetPoint("BOTTOMLEFT", 14, 8)
        -- a tick drawn as a texture (the type has no check mark glyph)
        b.ok = b:CreateTexture(nil, "OVERLAY"); b.ok:SetSize(14, 14); b.ok:SetPoint("TOPRIGHT", -10, -10)
        b.ok:SetTexture(((art() and art().Media) or "Interface\\AddOns\\OutlawOS\\Media\\") .. "status_ok.tga")
        b:SetScript("OnClick", function(self) if self.ev and X.copyBox then X.copyBox(AP().EventText(self.ev)) end end)
        b:SetScript("OnEnter", function(self)
            local ev = self.ev
            if not ev then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ev.title or "?", 1, 0.9, 0.6)
            local r, g, bl = ALLY().GuildColor(ev.guild)
            GameTooltip:AddLine(ev.guild or "", r or 1, g or 1, bl or 1)
            GameTooltip:AddLine(date("%a, %b %d at %H:%M", ev.when or 0), 0.9, 0.9, 0.9)
            GameTooltip:AddLine(string.format("%d / %s signed up", ev.yes or 0, (tonumber(ev.size) == 0) and "no limit" or tostring(ev.size or "?")), 0.9, 0.9, 0.9)
            if AP().Requested(ev) then GameTooltip:AddLine("\226\156\147 You asked for a slot", 0.4, 0.9, 0.4) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        col.items[j] = b
        return b
    end
    function X.refreshCalendar()
        local ap = AP()
        if not ap then return end
        local cw, ch = layout()
        local cal = GuildOS.Calendar
        create:SetShown(cal and cal.IsAllianceAmbassador and cal:IsAllianceAmbassador() and true or false)
        local on = ap.DB().reminders
        rem.label:SetText(on and "Reminders: on" or "Reminders: off"); rem.dot:SetShown(on and true or false)
        local t0 = time()
        local d = date("*t", t0)
        local start = time({ year = d.year, month = d.month, day = d.day, hour = 0 }) + offset * 7 * DAY
        range:SetText(date("%b %d", start) .. " - " .. date("%b %d", start + 6 * DAY))
        local evs = ap.AllEvents()
        local fit = math.max(1, math.min(7, math.floor((ch - 44) / (CARD + GAP))))
        for i, col in ipairs(cols) do
            local ds = start + (i - 1) * DAY
            local isToday = ds <= t0 and t0 < ds + DAY
            col.head:SetText(date("%a %d", ds) .. (isToday and "  |cff5fd35f(Today)|r" or ""))
            local j, total = 0, 0
            for _, ev in ipairs(evs) do
                if (ev.when or 0) >= ds and (ev.when or 0) < ds + DAY then
                    total = total + 1
                    if j < fit then
                        j = j + 1
                        local b = item(col, j)
                        b.ev = ev
                        local r, g, bl = ALLY().GuildColor(ev.guild)
                        local asked = ap.Requested(ev)
                        b.strip:SetColorTexture(r or 1, g or 1, bl or 1, 1)
                        b:SetBackdropColor(0.07, 0.06, 0.05, 0.96)
                        if asked then b:SetBackdropBorderColor(0.55, 0.85, 0.3, 0.95) else b:SetBackdropBorderColor(0.72, 0.52, 0.18, 0.95) end
                        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 6, -40 - (j - 1) * (CARD + GAP)); b:SetWidth(cw - 12)
                        b.tm:SetText(date("%H:%M", ev.when))
                        b.tt:SetText(ev.title or "?")
                        b.gd:SetText(string.format("|cff%s%s|r", guildHex(ev.guild), ev.guild or ""))
                        b.ct:SetText((tonumber(ev.size) == 0) and tostring(ev.yes or 0) or string.format("%d / %s", ev.yes or 0, tostring(ev.size or "?")))
                        b.ok:SetShown(asked and true or false)
                        b:Show()
                    end
                end
            end
            for k = j + 1, #col.items do col.items[k]:Hide() end
            col.more:SetText(total > j and string.format("+%d more", total - j) or "")
        end
    end
    prev:SetScript("OnClick", function() offset = offset - 1; X.refreshCalendar() end)
    nxt:SetScript("OnClick", function() offset = offset + 1; X.refreshCalendar() end)
    today:SetScript("OnClick", function() offset = 0; X.refreshCalendar() end)
    panel:SetScript("OnSizeChanged", function() if panel:IsVisible() then X.refreshCalendar() end end)
    -- An event made in the editor shows up here a few seconds later without leaving the tab.
    local acc = 0
    panel:HookScript("OnUpdate", function(_, dt)
        acc = acc + (dt or 0)
        if acc >= 4 then acc = 0; if panel:IsVisible() then X.refreshCalendar() end end
    end)
    return X.refreshCalendar
end

----------------------------------------------------------------------
-- Raids: members of other guilds sign up to raid with a guild in the alliance; that guild's officers and raid
-- leaders put them on a core. The rules are in Modules/AllianceRaids.lua.
----------------------------------------------------------------------
local RAID_DAYS  = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local RAID_TIMES = { "Morning", "Afternoon", "Evening", "Late night" }

function X.BuildRaids(panel)
    local AR = function() return GuildOS.AllianceRaids end
    local RSg = function() return GuildOS.RaidSignup end
    local CM = function() return GuildOS.CoreManager end
    local F = { role = nil, days = 0, times = 0, picked = {}, loaded = false, sort = "name", up = true }
    local ROLE_NAME = { tank = "Tank", healer = "Healer", mdps = "Melee", rdps = "Ranged" }
    local ALL_DAYS = 127
    local HEAD = { 1, 0.9, 0.6 }

    local function card(parent)
        local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.02, 0.03, 0.05, 0.72); f:SetBackdropBorderColor(0.66, 0.48, 0.16, 0.95)
        return f
    end
    local function sec(parent, text, y)
        local fs = K.text(parent, 17, HEAD[1], HEAD[2], HEAD[3], "serifBold"); fs:SetText(text); fs:SetPoint("TOPLEFT", 16, y)
        return fs
    end
    local function variant(b, on) b:SetOn(on) end
    local function bit(mask, i) return math.floor((mask or 0) / 2 ^ (i - 1)) % 2 == 1 end
    local function flip(mask, i) return bit(mask, i) and (mask - 2 ^ (i - 1)) or (mask + 2 ^ (i - 1)) end

    ------------------------------------------------------------ Left: the form
    local left = card(panel)
    left:SetPoint("TOPLEFT", 0, 0); left:SetPoint("BOTTOMLEFT", 0, 0); left:SetWidth(520)
    local title = K.text(left, 24, 0.98, 0.86, 0.58, "serifBold"); title:SetText("Sign up for Alliance Raids"); title:SetPoint("TOPLEFT", 16, -14)
    local rule1 = UI:CreateSeparator(left); rule1:SetPoint("TOPLEFT", 16, -50); rule1:SetPoint("TOPRIGHT", -16, -50)

    local box = CreateFrame("Frame", nil, left, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 16, -62); box:SetPoint("TOPRIGHT", -16, -62); box:SetHeight(64)
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    box:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 0.7); box:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.6)
    local icon = K.text(box, 30, C.gold.r, C.gold.g, C.gold.b, "serifBold"); icon:SetPoint("LEFT", 18, 0)
    local nTitle = K.text(box, 15, C.text.r, C.text.g, C.text.b)
    nTitle:SetPoint("TOPLEFT", 48, -9); nTitle:SetPoint("TOPRIGHT", -10, -9); nTitle:SetJustifyH("LEFT"); nTitle:SetWordWrap(false)
    local nSub = K.text(box, 13, C.textDim.r, C.textDim.g, C.textDim.b)
    nSub:SetPoint("TOPLEFT", 48, -30); nSub:SetPoint("TOPRIGHT", -10, -30); nSub:SetJustifyH("LEFT"); nSub:SetWordWrap(true)

    sec(left, "Role", -140)
    local roleBtns, dayBtns, timeBtns = {}, {}, {}
    local rule2 = UI:CreateSeparator(left); rule2:SetPoint("TOPLEFT", 16, -212); rule2:SetPoint("TOPRIGHT", -16, -212)
    sec(left, "Days", -224)
    for i, d in ipairs(RAID_DAYS) do
        local b = K.button(left, d, 50, 34, { size = 14 })
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 54, -250)
        b:SetScript("OnClick", function() F.days = flip(F.days, i); X.refreshRaids() end)
        dayBtns[i] = b
    end
    -- Every day and the times are ticked, as in the mockup.
    local function tick(parent, text, x, y, onChanged)
        local cb = UI:CreateCheckbox(parent, text, 22)
        cb:SetPoint("TOPLEFT", x, y)
        local A = serif()
        if A then pcall(A.SetSerif, cb.label, 16, "", "serif"); cb.label:SetTextColor(C.text.r, C.text.g, C.text.b) end
        cb.checkbox.onChanged = onChanged
        return cb
    end
    local everyDay = tick(left, "Every day", 16 + 7 * 54 + 6, -252, function() F.days = (F.days == ALL_DAYS) and 0 or ALL_DAYS; X.refreshRaids() end)
    sec(left, "Times (ET)", -300)
    for i, t in ipairs(RAID_TIMES) do
        timeBtns[i] = tick(left, t, 16 + (i - 1) * 122, -330, function() F.times = flip(F.times, i); X.refreshRaids() end)
    end
    sec(left, "Note (optional, max 60 chars)", -376)
    local note = UI:CreateInput(left, 300, 38, { placeholder = "e.g. can tank on Thursdays", max = 60 })
    note:SetPoint("TOPLEFT", 16, -404); note:SetPoint("TOPRIGHT", -16, -404); note:SetHeight(38)
    K.field(note, "al_input", 38, 14, 14)
    local send = K.button(left, "Sign up", 180, 42, { size = 16 }); send:SetPoint("TOPLEFT", 16, -456)
    send:SetOn(true)
    local withdraw = K.button(left, "Withdraw", 140, 42, { size = 16 }); withdraw:SetPoint("LEFT", send, "RIGHT", 10, 0)
    sec(left, "After you sign up:", -512)
    -- One line per guild, each with its own mark. `status` is only for an error the form itself has to say.
    local status = K.text(left, 14, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    status:SetPoint("TOPLEFT", 16, -540); status:SetPoint("TOPRIGHT", -16, -540); status:SetJustifyH("LEFT"); status:SetWordWrap(true); status:SetSpacing(6)
    local MARK = { ok = "status_ok.tga", warn = "status_warn.tga", info = "bullet_gold.tga" }
    local lineRows = {}
    local function showLines(list)
        local Media = (art() and art().Media) or "Interface\\AddOns\\OutlawOS\\Media\\"
        for i, ln in ipairs(list) do
            local r = lineRows[i]
            if not r then
                r = CreateFrame("Frame", nil, left); r:SetHeight(26)
                r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(14, 14); r.ic:SetPoint("LEFT", 0, 0)
                r.fs = K.text(r, 15, C.textSoft.r, C.textSoft.g, C.textSoft.b); r.fs:SetPoint("LEFT", 24, 0); r.fs:SetPoint("RIGHT", 0, 0)
                r.fs:SetJustifyH("LEFT"); r.fs:SetWordWrap(false)
                lineRows[i] = r
            end
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 16, -540 - (i - 1) * 26); r:SetPoint("TOPRIGHT", -16, -540 - (i - 1) * 26)
            r.ic:SetTexture(Media .. (MARK[ln[1]] or MARK.info))
            r.fs:SetText(ln[2])
            r:Show()
        end
        for i = #list + 1, #lineRows do lineRows[i]:Hide() end
        status:SetText("")
    end
    local who = K.text(left, 13, C.textDim.r, C.textDim.g, C.textDim.b)
    who:SetPoint("BOTTOMLEFT", 16, 16); who:SetPoint("BOTTOMRIGHT", -16, 16); who:SetJustifyH("LEFT")

    ------------------------------------------------------------ Right: what came in from the other guilds
    local right = card(panel)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0); right:SetPoint("BOTTOMRIGHT", 0, 0)
    local rtitle = K.text(right, 24, 0.98, 0.86, 0.58, "serifBold"); rtitle:SetText("Sign-ups from Allied Guilds"); rtitle:SetPoint("TOPLEFT", 16, -14)
    local toCore = K.button(right, "Add selected to core", 210, 38, { size = 14 }); toCore:SetPoint("TOPRIGHT", -16, -12)
    toCore:SetOn(true)
    local openAll = K.button(right, "All sign-ups", 130, 38, { size = 14 }); openAll:SetPoint("RIGHT", toCore, "LEFT", -8, 0)
    -- 1.51.51: Cores, for an allied guild's officers and raid leaders, whose OutlawOS has no Raids tab.
    local coresBtn = K.button(right, "Cores", 100, 38, { size = 14 }); coresBtn:SetPoint("RIGHT", openAll, "LEFT", -8, 0)
    coresBtn:SetScript("OnClick", function() if GuildOS.OpenCoresWindow then GuildOS:OpenCoresWindow() end end)
    local rstatus = K.text(right, 14, C.textSoft.r, C.textSoft.g, C.textSoft.b); rstatus:SetPoint("TOPLEFT", 16, -56)
    local COLS = { { "name", "Name", 16, 200 }, { "guild", "Guild", 230, 190 }, { "role", "Role", 430, 80 },
        { "days", "Days", 520, 180 }, { "times", "Times", 706, 120 }, { "ilvl", "Ilvl", 836, 60 } }
    local tableBox = K.frame(right)
    tableBox:SetPoint("TOPLEFT", 16, -86); tableBox:SetPoint("BOTTOMRIGHT", -16, 16)
    local header = K.header(tableBox, 32)
    header:SetPoint("TOPLEFT", 1, -1); header:SetPoint("TOPRIGHT", -1, -1)
    local hbtn = {}
    for _, c in ipairs(COLS) do
        local b = K.headButton(header, 30, c[3], c[4], c[2], 15)
        b:SetScript("OnClick", function()
            if F.sort == c[1] then F.up = not F.up else F.sort, F.up = c[1], true end
            X.refreshRaids()
        end)
        hbtn[c[1]] = b
    end
    local scroll, content = UI:CreateScrollFrame(tableBox, nil)
    scroll:SetPoint("TOPLEFT", 1, -34); scroll:SetPoint("BOTTOMRIGHT", -1 + UI.SCROLL_GUTTER, 1)
    UI:BindScrollChildWidth(scroll, content)
    local empty = K.text(right, 20, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:SetText("Nobody from another guild has signed up yet.")
    empty:SetPoint("CENTER", right, "CENTER", 0, -20)
    local rows = {}
    local ROWH = 32
    local function row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Button", nil, content)
        r:SetHeight(ROWH - 2)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROWH); r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROWH)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        local function fs(x, w)
            local f = K.text(r, 15, C.text.r, C.text.g, C.text.b); f:SetPoint("LEFT", x, 0); f:SetWidth(w); f:SetJustifyH("LEFT"); f:SetWordWrap(false); return f
        end
        r.nm, r.gd, r.rl, r.dy, r.tm, r.il = fs(16, 200), fs(230, 190), fs(430, 80), fs(520, 180), fs(706, 120), fs(836, 60)
        r:SetScript("OnClick", function(self)
            if self.name and RSg() and RSg():CanManage() then
                F.picked[self.name] = not F.picked[self.name] or nil
                X.refreshRaids()
            end
        end)
        r:SetScript("OnEnter", function(self)
            if not self.e then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(self.e.name .. "  [" .. (self.e.guild or "?") .. "]", 1, 0.9, 0.6)
            local rs = RSg()
            GameTooltip:AddLine(string.format("Level %d, item level %d", self.e.level or 0, self.e.ilvl or 0), 0.8, 0.8, 0.8)
            GameTooltip:AddLine(rs:DaysText(self.e.days) .. "  -  " .. rs:TimesText(self.e.times, true), 0.8, 0.8, 0.8)
            if (self.e.note or "") ~= "" then GameTooltip:AddLine(self.e.note, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = r
        return r
    end

    local function rolesForMe()
        local _, cls = UnitClass("player")
        local cm = CM()
        return cm and cm:RolesFor(cls) or { "mdps", "rdps" }
    end

    local function loadFrom()
        -- Fill the form from what this character already sent, or from sensible starting values.
        local ar = AR()
        local e = ar and ar:Entry()
        local roles = rolesForMe()
        if e then
            F.role, F.days, F.times = e.role, e.days or 0, e.times or 0
            note:SetText(e.note or "")
        else
            local _, cls = UnitClass("player")
            local cm = CM()
            F.role = (cm and cm:DefaultRole(cls)) or roles[1] or "mdps"
            F.days, F.times = 0, 0
            note:SetText("")
        end
        F.loaded = true
    end

    local function sortKey(e, k)
        if k == "name" then return (e.name or ""):lower() end
        if k == "guild" then return (e.guild or ""):lower() end
        if k == "role" then return ROLE_NAME[e.role] or "" end
        if k == "days" then return e.days or 0 end
        if k == "times" then return e.times or 0 end
        return e.ilvl or 0
    end

    function X.refreshRaids()
        local ar, rs, ally = AR(), RSg(), ALLY()
        if not (ar and rs and ally) then return end
        local hosts = ar:Hosts()
        local mine = ally:MyGuildName() or "your guild"
        local noHosts = #hosts == 0
        icon:SetText(noHosts and "!" or "i")
        nTitle:SetText(noHosts and "There are no other guilds in the alliance yet." or "One sign-up reaches every guild in the alliance.")
        nSub:SetText(noHosts and "Sign-ups are meant to go to the other guilds' raid leaders. Until one joins, only " .. mine .. " sees yours."
            or ("The officers and raid leaders of " .. mine .. " and the other guilds can add you to a core."))
        if not F.loaded then loadFrom() end
        -- role / day / time buttons
        local roles = rolesForMe()
        for i, rk in ipairs(roles) do
            local b = roleBtns[i]
            if not b then
                b = K.button(left, "", 108, 36, { size = 15 })
                b:SetScript("OnClick", function(self) F.role = self.role; X.refreshRaids() end)
                roleBtns[i] = b
            end
            b.role = rk
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", 16 + (i - 1) * 110, -166)
            if b.label then b.label:SetText(ROLE_NAME[rk] or rk) end
            variant(b, F.role == rk)
            b:Show()
        end
        for i = #roles + 1, #roleBtns do roleBtns[i]:Hide() end
        for i, b in ipairs(dayBtns) do variant(b, bit(F.days, i)) end
        for i, cb in ipairs(timeBtns) do cb.checkbox:SetChecked(bit(F.times, i)) end
        everyDay.checkbox:SetChecked(F.days == ALL_DAYS)
        local entry = ar:Entry()
        if entry then withdraw:Enable() else withdraw:Disable() end
        if send.label then send.label:SetText(entry and "Update" or "Sign up") end
        local lines = {}
        if entry then
            lines[#lines + 1] = { "ok", (mine:sub(1, 26)) .. ": your own guild has it" }
            for _, g in ipairs(ar:Status()) do
                local ln = g.state == "received" and { "ok", g.guild:sub(1, 26) .. ": |cff5fd35fReceived|r" .. (g.by and (" by " .. g.by) or "") }
                    or (g.state == "sent" and { "info", g.guild:sub(1, 26) .. ": sent, waiting to be confirmed" })
                    or { "warn", g.guild:sub(1, 26) .. ": |cffd9a64anobody online there yet. It will go out when one is.|r" }
                lines[#lines + 1] = ln
            end
            if noHosts then lines[#lines + 1] = { "info", "No other guilds in the alliance yet." } end
        elseif ar:Withdrawing() then
            lines[1] = { "info", "Taking you off the lists..." }
        else
            lines[1] = { "info", "Pick a role, days and times, then Sign up." }
        end
        showLines(lines)
        local _, cls = UnitClass("player")
        who:SetText(string.format("Signing up as %s, level %d %s", UnitName("player") or "", UnitLevel("player") or 0, classLabel(cls)))

        -- right side: the inbox
        local inbox = ar:Inbox()
        table.sort(inbox, function(a, b)
            local x, y = sortKey(a, F.sort), sortKey(b, F.sort)
            if x ~= y then if F.up then return x < y else return x > y end end
            return (a.name or "") < (b.name or "")
        end)
        K.sortMark(hbtn, F.sort, F.up)
        local manage = rs:CanManage()
        empty:SetShown(#inbox == 0)
        local picked = 0
        for _, on in pairs(F.picked) do if on then picked = picked + 1 end end
        toCore:SetShown(manage); openAll:SetShown(manage); coresBtn:SetShown(manage)
        if toCore.label then toCore.label:SetText(picked > 0 and string.format("Add %d to core", picked) or "Add selected to core") end
        rstatus:SetText(#inbox == 0 and "" or (string.format("%d sign-up%s from allied guilds. ", #inbox, #inbox == 1 and "" or "s")
            .. (manage and "Click names to select them, then add them to a core." or "Only officers and raid leaders can add people to a core.")))
        for i, e in ipairs(inbox) do
            local r = row(i)
            r.e, r.name = e, e.name
            local ticked = F.picked[e.name]
            r.nm:SetText(string.format("%s|cff%s%s|r", ticked and "|cff5fd35f\194\187|r " or "", classHex(e.class), e.name))
            r.gd:SetText(string.format("|cff%s%s|r", guildHex(e.guild), e.guild or "?"))
            r.rl:SetText(ROLE_NAME[e.role] or e.role or "?")
            r.dy:SetText(rs:DaysText(e.days)); r.tm:SetText(rs:TimesText(e.times))
            r.il:SetText((e.ilvl or 0) > 0 and tostring(e.ilvl) or "-")
            r.bg:SetColorTexture(1, 1, 1, ticked and 0.14 or (i % 2 == 0 and 0.04 or 0))
            r:Show()
        end
        for i = #inbox + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #inbox * ROWH))
    end

    send:SetScript("OnClick", function()
        local ar = AR()
        if not ar then return end
        local ok, why = ar:Submit({ role = F.role, days = F.days, times = F.times, note = note:GetText() })
        if not ok then
            for _, r in ipairs(lineRows) do r:Hide() end
            status:SetText(why or "Could not send."); status:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
            return
        end
        X.refreshRaids()
    end)
    withdraw:SetScript("OnClick", function()
        local ar = AR()
        if ar then ar:Withdraw(); F.loaded = false; X.refreshRaids() end
    end)
    openAll:SetScript("OnClick", function() if GuildOS.ShowRaidSignupFrame then GuildOS:ShowRaidSignupFrame() end end)
    toCore:SetScript("OnClick", function(self)
        local rs = RSg()
        local names = {}
        for name, on in pairs(F.picked) do if on then names[#names + 1] = name end end
        table.sort(names)
        rs:ChooseCore(self, names, function(n, core)
            F.picked = {}
            rstatus:SetText(string.format("%d added to %s.", n or 0, core or "the core"))
            X.refreshRaids()
        end, function(msg) rstatus:SetText(msg or "") end)
    end)
    if GuildOS.AllianceRaids and GuildOS.AllianceRaids.Listen then
        GuildOS.AllianceRaids:Listen(function() if panel:IsVisible() then X.refreshRaids() end end)
    end
    return X.refreshRaids
end
