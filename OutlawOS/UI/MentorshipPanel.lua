----------------------------------------------------------------------
-- Guild OS - the Mentorship tab
-- A header (emblem, title, Mentor of the Month) over five tabs: Overview (your status and pairings, the
-- applications and requests, recent activity), Requests, Pairings (who is paired with whom), Teach List and Ladder. The records and rules are in
-- Modules/Mentorship.lua; this file only draws and calls it.
----------------------------------------------------------------------
local M = GuildOS.Mentorship
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"

local CREAM = { 0.96, 0.92, 0.82 }
local GOLD  = { 0.95, 0.80, 0.50 }
local IVORY = { 0.93, 0.90, 0.83 }
local SOFT  = { 0.66, 0.63, 0.57 }
local GREEN = { 0.45, 0.85, 0.45 }
local RED   = { 1.00, 0.45, 0.40 }

local function artOn() return GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and true or false end

-- 1.51.42: pieces cut from the Mentorship mockup (Media/mn_*.tga). A 3-slice texture is 256x64 with its caps in the
-- outer quarters; `cap` is the cap's width as a share of the height.
local SKIN_CAP = { mn_btn_gold = 0.40, mn_btn_dark = 0.36, mn_input = 0.36, mn_chip = 0.20, mn_bar1 = 1.26, mn_bar2 = 1.29, mn_thead = 0.25 }
local function skin3(f, name, h, layer, sub)
    local cw = math.max(4, math.floor((h or f:GetHeight() or 28) * (SKIN_CAP[name] or 0.4)))
    local function t(l, r)
        local x = f:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 1); x:SetTexture(MEDIA .. name); x:SetTexCoord(l, r, 0, 1); return x
    end
    local a = t(0, 0.25); a:SetPoint("TOPLEFT"); a:SetPoint("BOTTOMLEFT"); a:SetWidth(cw)
    local c = t(0.75, 1); c:SetPoint("TOPRIGHT"); c:SetPoint("BOTTOMRIGHT"); c:SetWidth(cw)
    local b = t(0.25, 0.75); b:SetPoint("TOPLEFT", a, "TOPRIGHT"); b:SetPoint("BOTTOMRIGHT", c, "BOTTOMLEFT")
    return a, b, c
end
GuildOS.MentorSkin3 = skin3
-- The card frame: corners and edges from one 256x256 atlas (64 px corners), c px on screen.
local function cardFrame(parent, c)
    c = c or 22
    local f = CreateFrame("Frame", nil, parent)
    local function t(l, r, tp, b)
        local x = f:CreateTexture(nil, "BACKGROUND"); x:SetTexture(MEDIA .. "mn_card"); x:SetTexCoord(l, r, tp, b); return x
    end
    local q, Q = 0.25, 0.75
    local tl = t(0, q, 0, q); tl:SetSize(c, c); tl:SetPoint("TOPLEFT")
    local tr = t(Q, 1, 0, q); tr:SetSize(c, c); tr:SetPoint("TOPRIGHT")
    local bl = t(0, q, Q, 1); bl:SetSize(c, c); bl:SetPoint("BOTTOMLEFT")
    local br = t(Q, 1, Q, 1); br:SetSize(c, c); br:SetPoint("BOTTOMRIGHT")
    local tt = t(q, Q, 0, q); tt:SetPoint("TOPLEFT", tl, "TOPRIGHT"); tt:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    local bb = t(q, Q, Q, 1); bb:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bb:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local ll = t(0, q, q, Q); ll:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); ll:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local rr = t(Q, 1, q, Q); rr:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); rr:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    local mm = t(q, Q, q, Q); mm:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); mm:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
    return f
end
-- The thin gold divider with the centre ornament.
local function divider(f, y, inset, h)
    h = h or 14
    local function t(l, r)
        local x = f:CreateTexture(nil, "ARTWORK"); x:SetTexture(MEDIA .. "mn_divider"); x:SetTexCoord(l, r, 0, 1); return x
    end
    inset = inset or 14
    local L = t(0, 0.125); L:SetSize(h * 2, h); L:SetPoint("TOPLEFT", inset, -y)
    local R = t(0.875, 1); R:SetSize(h * 2, h); R:SetPoint("TOPRIGHT", -inset, -y)
    local C = t(0.375, 0.625); C:SetSize(h * 4, h); C:SetPoint("TOP", f, "TOP", 0, -y)
    local a = t(0.125, 0.375); a:SetPoint("TOPLEFT", L, "TOPRIGHT"); a:SetPoint("BOTTOMRIGHT", C, "BOTTOMLEFT")
    local b = t(0.625, 0.875); b:SetPoint("TOPLEFT", C, "TOPRIGHT"); b:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT")
end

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

local function classHex(name)
    local m = M:Member(name)
    local hex = m and m.class and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(m.class)
    if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
    return hex
end

local function colored(name) return "|cff" .. classHex(name) .. tostring(M:FullName(name) or name) .. "|r" end

local function whisper(name)
    if ChatFrame_OpenChat and name then pcall(ChatFrame_OpenChat, "/w " .. name .. " ") end
end

local function ago(ts)
    if not ts then return "" end
    local ok, s = pcall(function() return GuildOS:TimeAgo(ts) end)
    return ok and s or ""
end


local function classText(name, rec)
    local m = M:Member(name)
    local tok = (rec and rec.class) or (m and m.class)
    if not tok then return nil end
    local t = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[tok]
    if t then return t end
    tok = tostring(tok)
    return tok:sub(1, 1):upper() .. tok:sub(2):lower()
end

-- "Today, 7:42 PM" / "Yesterday, 9:20 PM" / "Mar 3, 7:42 PM"
local function when(ts)
    ts = tonumber(ts) or 0
    if ts <= 0 then return "" end
    local day = date("%Y-%m-%d", ts)
    local clock = date("%I:%M %p", ts):gsub("^0", "")
    if day == date("%Y-%m-%d") then return "Today, " .. clock end
    if day == date("%Y-%m-%d", time() - 86400) then return "Yesterday, " .. clock end
    return date("%b %d", ts):gsub(" 0", " ") .. ", " .. clock
end

-- 1.51.32: a toggle chip anyone can read at a glance: a check box and the label; on is filled gold with a bright
-- edge, off is dark with a dim edge. Returns the chip and its width. Shared with the Newsroom (GuildOS.Chip).
function GuildOS.Chip(parent, text, on, x, y, onClick, h)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    local art = artOn()
    h = h or (art and 28 or 24)
    b:SetHeight(h); b:SetPoint("TOPLEFT", x, -y)
    if art then
        skin3(b, on and "mn_btn_gold" or "mn_chip", h)
    else
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    end
    if art then
    elseif on then
        b:SetBackdropColor(0.50, 0.36, 0.12, 0.95); b:SetBackdropBorderColor(1.00, 0.84, 0.48, 1)
    else
        b:SetBackdropColor(0.04, 0.06, 0.11, 0.90); b:SetBackdropBorderColor(0.42, 0.36, 0.26, 0.9)
    end
    local box = b:CreateTexture(nil, "ARTWORK")
    box:SetSize(14, 14); box:SetPoint("LEFT", 7, 0)
    box:SetTexture(MEDIA .. (on and "cmp_square_on" or "cmp_square"))
    if art then box:SetSize(h - 10, h - 10); box:SetPoint("LEFT", 6, 0); if not on then box:SetTexture(MEDIA .. "mn_check") end end
    local fs = b:CreateFontString(nil, "OVERLAY")
    if art then GuildOS.Art.SetSerif(fs, 16, "", "serif") else GuildOS:ApplyFont(fs, 12) end
    fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
    fs:SetText(text)
    if on then fs:SetTextColor(1, 0.96, 0.84) elseif art then fs:SetTextColor(0.95, 0.92, 0.85) else fs:SetTextColor(0.72, 0.69, 0.62) end
    fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    local w = math.ceil(fs:GetStringWidth() or (#text * 7)) + (art and (h + 14) or 36)
    b:SetWidth(w)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.95, 0.8, 0.08)
    b:SetScript("OnClick", onClick)
    return b, w
end

local function frameInput(e)
    if not artOn() then return e end
    pcall(function()
        if e.SetBackdropColor then e:SetBackdropColor(0, 0, 0, 0); e:SetBackdropBorderColor(0, 0, 0, 0) end
        skin3(e, "mn_input", e:GetHeight(), "BACKGROUND", 2)
        GuildOS.Art.SetSerif(e, 16, "", "serif")
        if e.SetTextInsets then e:SetTextInsets(10, 8, 0, 0) end
        if e.placeholder then GuildOS.Art.SetSerif(e.placeholder, 16, "", "italic"); e.placeholder:SetTextColor(0.85, 0.75, 0.55); e.placeholder:ClearAllPoints(); e.placeholder:SetPoint("LEFT", 12, 0) end
    end)
    return e
end

function M:BuildTab(panel)
    local UI = GuildOS.UI
    local scroll, child = UI:CreateScrollFrame(panel, "GuildOSMentorshipScroll")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    if UI.BindScrollChildWidth then UI:BindScrollChildWidth(scroll, child) end

    local ui = { tab = "overview", sel = nil, kind = "chat", drafts = {}, allLogs = false, confirm = nil,
        needs = {}, tags = {}, how = false, view = "all", actBy = nil, matrix = false }
    M._ui = ui

    local function T(parent, s, x, y, w, size, col, kind, justify)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        local sz = size or 13
        if artOn() and kind then GuildOS.Art.SetSerif(fs, sz + 2, "", kind)
        elseif artOn() then GuildOS.Art.SetSerif(fs, sz + 1, "", "serif")
        else GuildOS:ApplyFont(fs, sz) end
        local c = col or IVORY
        fs:SetTextColor(c[1], c[2], c[3])
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        fs:SetJustifyH(justify or "LEFT")
        fs:SetPoint(justify == "RIGHT" and "TOPRIGHT" or "TOPLEFT", x, -y)
        if w then fs:SetWidth(w); fs:SetWordWrap(true) else fs:SetWordWrap(false) end
        fs:SetJustifyV("TOP")
        fs:SetText(s or "")
        return fs
    end

    -- Centred text: sits on the frame's middle at y.
    local function TC(parent, s, y, w, size, col, kind)
        local fs = T(parent, s, 0, y, w, size, col, kind, "CENTER")
        fs:ClearAllPoints(); fs:SetPoint("TOP", parent, "TOP", 0, -y)
        fs:SetWordWrap(false)
        return fs
    end

    -- A button: the plain one, or on a cut face. `style`: "gold" for the big call to action, "dark" otherwise.
    local function btn(parent, label, w, x, y, onClick, rightAnchor, style, h)
        local b = UI:CreateButton(parent, label, w, h or 26)
        b:SetPoint(rightAnchor and "TOPRIGHT" or "TOPLEFT", x, -y)
        b:SetScript("OnClick", onClick)
        if artOn() then
            local skin = (style == "gold" and "mn_btn_gold") or (style == "bar1" and "mn_bar1") or (style == "bar2" and "mn_bar2") or "mn_btn_dark"
            local ok, face = pcall(GuildOS.Art.Face, b, "ld_btn_dark", style == "gold" and 18 or 16, { 1, 0.95, 0.84 })
            if ok and face then face:SetTexture(nil) end
            skin3(b, skin, h or 26, "ARTWORK", 5)
        elseif style == "gold" then pcall(function() UI:SetButtonVariant(b, "primary") end) end
        return b
    end

    local function box(parent, w, x, y, placeholder, key)
        local e = UI:CreateInput(parent, w, artOn() and 30 or 26, { placeholder = placeholder, max = M.NOTE_MAX })
        e:SetPoint("TOPLEFT", x, -y)
        frameInput(e)
        if key then
            e:SetText(ui.drafts[key] or "")
            e:HookScript("OnTextChanged", function(self) ui.drafts[key] = self:GetText() end)
        end
        return e
    end

    local function rule(f, y, inset)
        if artOn() then divider(f, y - 6, inset and inset - 6 or 8); return end
        local r = f:CreateTexture(nil, "ARTWORK")
        r:SetTexture(WHITE); r:SetVertexColor(0.72, 0.55, 0.25, artOn() and 0.5 or 0.35)
        r:SetPoint("TOPLEFT", inset or 16, -y); r:SetPoint("TOPRIGHT", -(inset or 16), -y); r:SetHeight(1)
    end

    -- A framed card at (x, y) of the page, w wide. Returns it and the y inside where content starts.
    local function card(x, y, w, title, sub)
        local f
        if artOn() then
            local ok, o = pcall(cardFrame, child, 22)
            if ok and o then f = o end
        end
        if not f then
            f = CreateFrame("Frame", nil, child, "BackdropTemplate")
            f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.06, 0.11, 0.88)
            f:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
        end
        f:SetPoint("TOPLEFT", x, -y); f:SetWidth(w)
        T(f, title, 18, 12, nil, artOn() and 24 or 18, { 0.98, 0.82, 0.48 }, "serifBold")
        local cy = artOn() and 50 or 44
        if sub then T(f, sub, 18, artOn() and 44 or 38, w - 36, 12, IVORY, "italic"); cy = artOn() and 68 or 62 end
        return f, cy
    end

    local function done(f, y, cy) f:SetHeight(cy + 14); return y + cy + 14 end

    local refresh
    local glanceCard, mentorsCard
    local me = function() return M.short(UnitName("player") or "") end

    ------------------------------------------------------------------
    -- The pair's checklist and sessions
    ------------------------------------------------------------------
    local function checklist(f, p, y, w, canTick)
        local checks = p and M:Checks(p.mentee) or {}
        local cols = w >= 760 and 2 or 1
        local colW = math.floor((w - 36) / cols)
        local LIST = M:Checklist()
        for i, c in ipairs(LIST) do
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            local x, cy = 18 + col * colW, y + row * 26
            local on = checks[c.key] and checks[c.key].on
            local b = CreateFrame("Button", nil, f)
            b:SetSize(colW - 8, 24); b:SetPoint("TOPLEFT", x, -cy)
            local sq = b:CreateTexture(nil, "ARTWORK")
            sq:SetSize(18, 18); sq:SetPoint("LEFT", 0, 0)
            sq:SetTexture(MEDIA .. (on and "cmp_square_on" or "cmp_square"))
            local when2 = on and checks[c.key].at and ("  |cff8f8a7e" .. date("%b %d", checks[c.key].at) .. "|r") or ""
            local lb = T(b, "|cffb8a070Lv " .. (c.lvl or 1) .. "+|r  " .. c.text .. when2, 26, 4, colW - 40, 12, on and GREEN or IVORY)
            lb:SetWordWrap(false)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(c.text, 1, 0.82, 0.2, true)
                GameTooltip:AddLine("From level " .. (c.lvl or 1) .. ".", 0.8, 0.8, 0.8)
                if c.how then GameTooltip:AddLine(c.how, 1, 1, 1, true) end
                if c.custom then GameTooltip:AddLine("Added by the officers.", 0.6, 0.6, 0.6) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            if canTick and p then
                b:SetScript("OnClick", function() M:SetCheck(p.mentee, c.key, not on); refresh() end)
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.06); hl:SetAllPoints()
            end
        end
        return y + math.ceil(#LIST / cols) * 26
    end

    local function sessions(f, p, y, w, limit)
        local list = M:LogsOf(p.mentee, p.mentor)
        if #list == 0 then
            T(f, "No sessions logged yet.", 18, y, nil, 12, SOFT, "italic")
            return y + 22
        end
        for i = 1, math.min(#list, limit or 5) do
            local l = list[i]
            T(f, ago(l.at), 18, y, 90, 12, SOFT)
            T(f, M.KIND_TEXT[l.kind] or "Session", 114, y, 150, 12, GOLD)
            T(f, l.note ~= "" and l.note or "", 268, y, w - 300, 12, IVORY):SetWordWrap(false)
            y = y + 20
        end
        return y
    end

    ------------------------------------------------------------------
    -- Header: emblem, title, tagline, Mentor of the Month
    ------------------------------------------------------------------
    local tabTop, tabSc, tabRoom
    local function header(width)
        local head = CreateFrame("Frame", nil, child)
        tabTop = nil
        if artOn() then
            local best = M:MentorOfTheMonth()
            -- Proportions from the mockup (1404 px wide content, 167 px banner).
            local sc = math.max(0.8, math.min(1.15, width / 1620))
            local bh = math.floor(167 * sc)
            local pw = math.floor(468 * sc)
            local ph = math.floor(134 * sc)
            local bw = width - pw - 10
            head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(bh)
            -- The banner's left part is a flat dark fill: draw the art at its own aspect on the right and
            -- fill to the left of it, so the art never stretches.
            local aw = math.floor(bh * 936 / 167)
            local bn = head:CreateTexture(nil, "BACKGROUND"); bn:SetTexture(MEDIA .. "mn_banner")
            if aw > bw then
                bn:SetPoint("TOPLEFT", 8, 0); bn:SetSize(bw, bh); bn:SetTexCoord(1 - bw / aw, 1, 0, 1)
            else
                bn:SetPoint("TOPLEFT", 8 + bw - aw, 0); bn:SetSize(aw, bh)
                local lf = head:CreateTexture(nil, "BACKGROUND"); lf:SetTexture(MEDIA .. "mn_banner")
                lf:SetTexCoord(0, 0.004, 0, 1); lf:SetPoint("TOPLEFT", 8, 0); lf:SetSize(bw - aw + 1, bh)
            end
            local fill = head:CreateTexture(nil, "BACKGROUND"); fill:SetTexture(WHITE); fill:SetVertexColor(0.035, 0.05, 0.075, 1)
            fill:SetPoint("TOPLEFT", bw + 8, 0); fill:SetPoint("BOTTOMRIGHT", -8, 0)
            T(head, "Mentorship", math.floor(28 * sc), math.floor(10 * sc), nil, math.floor(44 * sc), { 0.98, 0.90, 0.68 }, "serifBold")
            T(head, "Learn. Teach. Grow together.", math.floor(30 * sc), math.floor(70 * sc), nil, math.floor(22 * sc), { 0.98, 0.90, 0.68 }, "italic")
            tabTop = math.floor(116 * sc); tabSc = sc; tabRoom = bw
            local pl = CreateFrame("Frame", nil, head)
            pl:SetSize(pw, ph); pl:SetPoint("TOPRIGHT", -8, -math.floor(12 * sc))
            local pk = ph / 134
            local pt = pl:CreateTexture(nil, "BACKGROUND"); pt:SetAllPoints(); pt:SetTexture(MEDIA .. "mn_plaque")
            local tw = pw - math.floor(200 * pk)
            TC(pl, "Mentor of the Month", math.floor(14 * pk), tw, math.floor(22 * pk), GOLD, "serifBold")
            if best then
                TC(pl, tostring(best.name), math.floor(46 * pk), tw, math.floor(26 * pk), { 0.98, 0.88, 0.55 }, "serifBold")
                TC(pl, best.picked and "Chosen by the officers" or (best.month .. " Points this month"), math.floor(90 * pk), tw, math.floor(16 * pk), IVORY, "serif")
            else
                local board = M:Board()
                local top = board[1] and board[1].points > 0 and board[1] or nil
                TC(pl, top and ("Leading: " .. top.name) or "Not chosen yet", math.floor(46 * pk), tw, math.floor(26 * pk), GOLD, "italic")
                TC(pl, top and (top.points .. " points so far") or "Take a mentee to be the first!", math.floor(90 * pk), tw, math.floor(16 * pk), IVORY, "serif")
            end
            pl:EnableMouse(true)
            pl:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:AddLine("Mentor of the Month", 1, 0.82, 0.2)
                GameTooltip:AddLine("The most Mentor points earned this month, unless the officers pick someone.", 1, 1, 1, true)
                if GuildOS:IsOfficer() then GameTooltip:AddLine("Right-click to pick (or clear) this month's Mentor.", 0.7, 0.7, 0.7, true) end
                GameTooltip:Show()
            end)
            pl:SetScript("OnLeave", function() GameTooltip:Hide() end)
            pl:SetScript("OnMouseUp", function(_, b)
                if b ~= "RightButton" or not GuildOS:IsOfficer() then return end
                StaticPopupDialogs["OUTLAWOS_MENTOR_MONTH"] = StaticPopupDialogs["OUTLAWOS_MENTOR_MONTH"] or {
                    text = "Mentor of the Month for " .. date("%B") .. " (empty clears the pick):", button1 = ACCEPT or "OK", button2 = CANCEL or "Cancel",
                    hasEditBox = true, maxLetters = 24, timeout = 0, whileDead = true, hideOnEscape = true,
                    OnAccept = function(self) local eb = self.editBox or self.EditBox; local ok, why = M:PickMentorOfMonth(eb and eb:GetText() or "")
                        if not ok and why then GuildOS:Print(why) end end,
                    EditBoxOnEnterPressed = function(self) local ok, why = M:PickMentorOfMonth(self:GetText()); if not ok and why then GuildOS:Print(why) end self:GetParent():Hide() end,
                }
                StaticPopup_Show("OUTLAWOS_MENTOR_MONTH")
            end)
            return bh + 10
        end
        head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(120)
        local art = artOn()
        local emb = head:CreateTexture(nil, "ARTWORK")
        emb:SetSize(art and 108 or 52, art and 108 or 52); emb:SetPoint("TOPLEFT", 14, -6)
        emb:SetTexture(MEDIA .. (art and "mentor_emblem" or "lead_hands"))
        T(head, "Mentorship", 140, 14, nil, 34, { 0.98, 0.90, 0.68 }, "serifBold")
        T(head, "Learn. Teach. Grow together.", 142, 66, nil, 18, GOLD, "italic")

        local best = M:MentorOfTheMonth()
        local pw = math.min(330, math.max(230, width - 140 - 330))
        local pl
        if art then
            local ok, o = pcall(GuildOS.Art.Ornate, head, 22)
            if ok then pl = o end
        end
        if not pl then
            pl = CreateFrame("Frame", nil, head, "BackdropTemplate")
            pl:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            pl:SetBackdropColor(0.04, 0.06, 0.11, 0.88); pl:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
        end
        pl:SetSize(pw, 100); pl:SetPoint("TOPRIGHT", -14, -8)
        if art then
            local l = pl:CreateTexture(nil, "ARTWORK"); l:SetTexture(MEDIA .. "lead_laurel"); l:SetSize(60, 60); l:SetPoint("LEFT", 16, -2)
            local r = pl:CreateTexture(nil, "ARTWORK"); r:SetTexture(MEDIA .. "lead_laurel"); r:SetSize(60, 60); r:SetPoint("RIGHT", -16, -2)
            r:SetTexCoord(1, 0, 0, 1)
        end
        TC(pl, "Mentor of the Month", 14, pw - 150, 14, IVORY, "serif")
        if best then
            TC(pl, tostring(best.name), 34, pw - 150, 24, { 0.98, 0.88, 0.55 }, "serifBold")
            TC(pl, best.picked and "Chosen by the officers" or (best.month .. " Points this month"), 68, pw - 150, 13, IVORY, "serif")
        else
            local board = M:Board()
            local top = board[1] and board[1].points > 0 and board[1] or nil
            TC(pl, top and ("Leading: " .. top.name) or "Not chosen yet", 38, pw - 150, 18, SOFT, "italic")
            TC(pl, top and (top.points .. " points so far") or "Take a mentee to be the first", 66, pw - 150, 12, SOFT, "serif")
        end
        -- Officers pick the month's Mentor with a right-click.
        pl:EnableMouse(true)
        pl:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:AddLine("Mentor of the Month", 1, 0.82, 0.2)
            GameTooltip:AddLine("The most Mentor points earned this month, unless the officers pick someone.", 1, 1, 1, true)
            if GuildOS:IsOfficer() then GameTooltip:AddLine("Right-click to pick (or clear) this month's Mentor.", 0.7, 0.7, 0.7, true) end
            GameTooltip:Show()
        end)
        pl:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pl:SetScript("OnMouseUp", function(_, b)
            if b ~= "RightButton" or not GuildOS:IsOfficer() then return end
            StaticPopupDialogs["OUTLAWOS_MENTOR_MONTH"] = StaticPopupDialogs["OUTLAWOS_MENTOR_MONTH"] or {
                text = "Mentor of the Month for " .. date("%B") .. " (empty clears the pick):", button1 = ACCEPT or "OK", button2 = CANCEL or "Cancel",
                hasEditBox = true, maxLetters = 24, timeout = 0, whileDead = true, hideOnEscape = true,
                OnAccept = function(self) local eb = self.editBox or self.EditBox; local ok, why = M:PickMentorOfMonth(eb and eb:GetText() or "")
                    if not ok and why then GuildOS:Print(why) end end,
                EditBoxOnEnterPressed = function(self) local ok, why = M:PickMentorOfMonth(self:GetText()); if not ok and why then GuildOS:Print(why) end self:GetParent():Hide() end,
            }
            StaticPopup_Show("OUTLAWOS_MENTOR_MONTH")
        end)
        return 128
    end

    ------------------------------------------------------------------
    -- Tabs
    ------------------------------------------------------------------
    local function tabs(y, nReq)
        -- The waiting count on the Gilded Feather sub-tab, for whoever can act on it.
        local act = (M:IsGM() and #M:OpenApplications() or 0) + (M:IsMentor(me()) and #M:OpenRequests() or 0)
        local hub = panel.GetParent and panel:GetParent()
        if hub and hub.setBadge then pcall(hub.setBadge, "mentorship", act) end
        local list = {
            { "overview", "Overview" },
            { "requests", "Requests" .. (nReq > 0 and (" (" .. nReq .. ")") or "") },
            { "pairs", "Pairings" },
            { "teach", "Teach List" },
            { "ladder", "Ladder" },
        }
        local icons = { overview = "mni_overview", requests = "mni_requests", pairs = "mni_pairs", teach = "mni_teach", ladder = "mni_ladder" }
        local x = 14
        local ty = y
        local tw2, th2, tsp = 138, 36, 142
        if tabTop then
            x = math.floor(18 * tabSc) + 8; ty = tabTop; tw2, th2, tsp = math.floor(172 * tabSc), math.floor(44 * tabSc), math.floor(178 * tabSc)
            -- five tabs must stay left of the Mentor of the Month plaque
            local room = (tabRoom or 99999) - x
            if tsp * #list > room then tsp = math.floor(room / #list); tw2 = tsp - 6 end
        end
        for _, t in ipairs(list) do
            local on = ui.tab == t[1]
            local b = CreateFrame("Button", nil, child)
            b:SetSize(138, 36); b:SetPoint("TOPLEFT", x, -ty)
            if artOn() and tabTop then
                b:SetSize(tw2, th2)
                local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints()
                bg:SetTexture(MEDIA .. (on and "mn_tab_on" or "mn_tab_off"))
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.95, 0.8, 0.08); hl:SetAllPoints()
                local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetSize(math.floor(th2 * 0.72), math.floor(th2 * 0.72)); ic:SetPoint("LEFT", math.floor(th2 * 0.25), 0); ic:SetTexture(MEDIA .. icons[t[1]])
                local lb = b:CreateFontString(nil, "OVERLAY"); GuildOS.Art.SetSerif(lb, math.min(math.floor(th2 * 0.46), math.floor(tw2 * 0.125)), "", "serifBold")
                lb:SetPoint("LEFT", math.floor(th2 * 1.05), 1); lb:SetText(t[2])
                lb:SetTextColor(1, 0.95, 0.84); lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 1)
            elseif artOn() then
                local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints()
                bg:SetTexture(MEDIA .. (on and "cr_tab_on" or "cr_tab_off"))
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.95, 0.8, 0.07)
                hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
                local lb = b:CreateFontString(nil, "OVERLAY"); GuildOS.Art.SetSerif(lb, 16, "", on and "serifBold" or "serif")
                lb:SetPoint("CENTER", 0, 1); lb:SetText(t[2])
                local c = on and { 1, 0.92, 0.70 } or { 0.80, 0.76, 0.66 }
                lb:SetTextColor(c[1], c[2], c[3]); lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 0.9)
            else
                local pb = UI:CreateButton(b, t[2], 138, 28); pb:SetPoint("CENTER")
                pb:EnableMouse(false)
                if on then pcall(function() UI:SetButtonVariant(pb, "primary") end) end
            end
            b:SetScript("OnClick", function() ui.tab = t[1]; refresh() end)
            x = x + tsp
        end
        if tabTop then return y end
        return y + 44
    end

    ------------------------------------------------------------------
    -- Overview: status and pairings (left)
    ------------------------------------------------------------------
    local function statusCard(x, y, w)
        local n = me()
        local f, cy = card(x, y, w, "Your Mentorship Status")
        local isMentor = M:IsMentor(n)
        local mine = M:ActivePairOf(n)
        local list = M:MenteesOf(n)

        local sh = f:CreateTexture(nil, "ARTWORK")
        sh:SetSize(84, 84); sh:SetPoint("TOPLEFT", 20, -cy)
        sh:SetTexture(MEDIA .. (artOn() and "mn_shield" or "rank_mentor"))
        local tx = 118
        if isMentor then
            local pts = M:MentorPoints(n)
            local rank, nextAt = M:RankOf(pts)
            -- 1.51.56: the Mentor's own rank symbol on the shield
            if M.RANK_ICON and M.RANK_ICON[rank] then
                local ri = f:CreateTexture(nil, "OVERLAY"); ri:SetSize(40, 40); ri:SetPoint("CENTER", sh, "CENTER", 0, -2)
                ri:SetTexture(M.RANK_ICON[rank])
            end
            T(f, "Mentor", tx, cy - 2, w - tx - 12, 24, { 0.98, 0.90, 0.68 }, "serifBold")
            T(f, pts .. " Mentor Points", tx, cy + 32, w - tx - 12, 15, IVORY, "serif")
            T(f, "You can take on up to " .. M.MAX_MENTEES .. " mentees.", tx, cy + 54, w - tx - 12, 13, GOLD, "italic")
            T(f, rank .. (nextAt and ("  \194\183  next rank at " .. nextAt) or ""), tx, cy + 74, w - tx - 12, 12, SOFT)
        elseif mine then
            T(f, "Mentee", tx, cy - 2, w - tx - 12, 24, { 0.98, 0.90, 0.68 }, "serifBold")
            T(f, "Your Mentor: " .. colored(mine.mentor), tx, cy + 32, w - tx - 12, 15, IVORY, "serif")
            T(f, M:CheckedCount(n) .. " of " .. #M:Checklist() .. " teach steps done.", tx, cy + 54, w - tx - 12, 13, GOLD, "italic")
        else
            local E1 = GuildOS.EKO
            local lead = E1 and E1.IsLeadershipName and E1:IsLeadershipName(n)
            T(f, lead and "Leadership" or "Member", tx, cy - 6, w - tx - 12, 30, { 0.98, 0.82, 0.48 }, "serifBold")
            T(f, lead and "Not a Mentor yet." or "No mentor yet.", tx, cy + 32, w - tx - 12, 16, IVORY, "serif")
            T(f, lead and "Apply below to take mentees yourself." or "Ask for a Mentor below, or apply to become one.", tx, cy + 54, w - tx - 12, 14, IVORY, "italic")
        end
        cy = cy + 96
        rule(f, cy)
        cy = cy + 10

        T(f, "Your Pairings", 18, cy, nil, artOn() and 22 or 18, { 0.98, 0.82, 0.48 }, "serifBold")
        cy = cy + 34
        local rows = {}
        for _, p in ipairs(list) do rows[#rows + 1] = { who = p.mentee, tag = "Mentee", pair = p } end
        if mine then rows[#rows + 1] = { who = mine.mentor, tag = "Mentor", pair = mine } end
        if #rows == 0 then
            T(f, "No pairings yet.", 18, cy, nil, 14, IVORY, "italic")
            cy = cy + 26
        end
        for _, r in ipairs(rows) do
            local nameFs = T(f, colored(r.who), 18, cy + 4, nil, 16, IVORY, "serifBold")
            T(f, "(" .. r.tag .. ")", 18 + math.min(150, math.max(60, #r.who * 9 + 10)), cy + 5, nil, 13, SOFT, "serif")
            local mm = M:Member(r.who)
            local on = mm and mm.online
            local dot = f:CreateTexture(nil, "ARTWORK"); dot:SetSize(12, 12); dot:SetTexture(MEDIA .. "mb_online")
            dot:SetPoint("TOPLEFT", w * 0.46, -(cy + 7))
            if not on then dot:SetDesaturated(true); dot:SetAlpha(0.6) end
            T(f, "Active", w * 0.46 + 16, cy + 5, 70, 14, on and GREEN or SOFT, "serif")
            -- Progress: levels, sessions, steps, and how long since the pair last did something.
            local pp = r.pair
            local lv0, st0 = M:LevelOf(pp.mentee), tonumber(pp.startLevel) or 0
            local nSes = #M:LogsOf(pp.mentee, pp.mentor)
            local steps, total = M:CheckedCount(pp.mentee), #M:Checklist()
            local quiet = math.floor((time() - M:LastActive(pp)) / 86400)
            local prog = string.format("+%d levels  \194\183  %d session%s  \194\183  %d/%d steps%s", (lv0 and lv0 > st0) and (lv0 - st0) or 0,
                nSes, nSes == 1 and "" or "s", steps, total, quiet >= 7 and ("  \194\183  |cffff7a5aquiet " .. quiet .. "d|r") or "")
            T(f, prog, 18, cy + 26, w - 180, 12, SOFT, "serif"):SetWordWrap(false)
            local bar = f:CreateTexture(nil, "ARTWORK"); bar:SetColorTexture(0.2, 0.18, 0.14, 0.9)
            bar:SetPoint("TOPLEFT", 18, -(cy + 44)); bar:SetSize(w - 200, 4)
            local fill = f:CreateTexture(nil, "OVERLAY"); fill:SetColorTexture(0.95, 0.78, 0.40, 0.95)
            fill:SetPoint("TOPLEFT", bar, "TOPLEFT"); fill:SetSize(math.max(1, (w - 200) * math.min(1, steps / math.max(1, total))), 4)
            local confirming = ui.confirm == r.pair.mentee
            btn(f, confirming and "Sure?" or "End", 62, -16, cy, function()
                if ui.confirm == r.pair.mentee then
                    ui.confirm = nil; M:EndPair(r.pair.mentee, false); ui.sel = nil
                else ui.confirm = r.pair.mentee end
                refresh()
            end, true)
            btn(f, "View", 62, -84, cy, function() ui.tab = "teach"; ui.sel = r.pair.mentee; refresh() end, true)
            cy = cy + 56
        end
        cy = cy + 8

        -- Ask for a Mentor (not paired as a mentee). Leadership does not ask: they are who Recruits ask.
        local E0 = GuildOS.EKO
        local leader = E0 and E0.IsLeadershipName and E0:IsLeadershipName(n)
        if leader and not mine and not M:MyRequest() then
            T(f, "Leadership doesn't need a Mentor: Recruits ask you. Approve Mentors on Requests, and nudge Recruits from the glance card.", 18, cy, w - 36, 12, SOFT, "italic")
            cy = cy + 36
        end
        if not mine and not (leader and not M:MyRequest()) then
            local req = M:MyRequest()
            if req then
                T(f, "You asked for a Mentor " .. ago(req.rev and math.floor(req.rev / 100) or nil) .. ". A Mentor will take you on and whisper you.", 18, cy, w - 36, 13, IVORY, "serif")
                cy = cy + 40
                local cb = btn(f, "Cancel request", 150, 0, cy, function() M:CancelRequest(); refresh() end)
                cb:ClearAllPoints(); cb:SetPoint("TOP", f, "TOP", 0, -cy)
                cy = cy + 36
            else
                local note
                -- What they want help with: chips, any number.
                T(f, "What would help?", 18, cy + 5, nil, 14, GOLD, "serif")
                local cx0, cyc = 162, cy
                for _, nd in ipairs(M.NEEDS) do
                    local on = ui.needs[nd.key] and true or false
                    local est = #nd.text * 8 + 40
                    if cx0 + est > w - 12 then cx0 = 18; cyc = cyc + 34 end
                    local _, bw = GuildOS.Chip(f, nd.text, on, cx0, cyc, function() ui.needs[nd.key] = not ui.needs[nd.key] or nil; refresh() end)
                    cx0 = cx0 + bw + 6
                end
                cy = cyc + 38
                local E = GuildOS.EKO
                local okP, rec = pcall(function() return E and E.PlayOf and E:PlayOf(me()) end)
                local pt = okP and rec and E.PlayText and select(2, pcall(E.PlayText, rec)) or nil
                local cls = classText(me())
                local ix = 18
                if artOn() then
                    local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(MEDIA .. "mni_info"); ic:SetSize(16, 16); ic:SetPoint("TOPLEFT", 18, -cy)
                    ix = 40
                end
                T(f, (cls and (cls .. "  \194\183  ") or "") .. ((type(pt) == "string" and pt ~= "") and pt or "Set your timezone and playtimes on My Toon so a Mentor can match them."),
                    ix, cy, w - ix - 18, 13, IVORY, "italic")
                cy = cy + 26
                local b = btn(f, "Ask for a Mentor", 230, 0, cy, function()
                    local nl = {}
                    for k in pairs(ui.needs) do nl[#nl + 1] = k end
                    local ok, why = M:Request(note:GetText(), table.concat(nl, ","))
                    if not ok then GuildOS:Print(why) else ui.drafts.req = "" end
                    note:ClearFocus(); refresh()
                end, false, "gold", 38)
                b:ClearAllPoints(); b:SetPoint("TOP", f, "TOP", 0, -cy)
                if artOn() then
                    local ic = b:CreateTexture(nil, "OVERLAY"); ic:SetTexture(MEDIA .. "mni_ask"); ic:SetSize(24, 24); ic:SetPoint("LEFT", 34, 0)
                    b:SetWidth(270)
                end
                cy = cy + 46
                note = box(f, math.min(270, w - 60), 0, cy, "Add a note (optional)", "req")
                note:ClearAllPoints(); note:SetPoint("TOP", f, "TOP", 0, -cy)
                cy = cy + 34
            end
        end

        -- 1.51.58: a Mentor's own "I teach" list, changed any time (a chip saves as it is clicked).
        if isMentor then
            cy = cy + 4; rule(f, cy); cy = cy + 12
            T(f, "What I teach", 18, cy, nil, artOn() and 22 or 16, artOn() and { 0.98, 0.82, 0.48 } or CREAM, "serifBold"); cy = cy + 34
            local mineApp = M:MyApplication()
            local have = {}
            for k in tostring(mineApp and mineApp.tags or ""):gmatch("[^,]+") do have[k] = true end
            local tx0, ty0 = 18, cy
            for _, tg in ipairs(M.TAGS) do
                local on = have[tg.key] and true or false
                local est = #tg.text * 8 + 40
                if tx0 + est > w - 12 then tx0 = 18; ty0 = ty0 + 34 end
                local _, bw = GuildOS.Chip(f, tg.text, on, tx0, ty0, function()
                    have[tg.key] = not have[tg.key] or nil
                    local tl = {}
                    for _, t2 in ipairs(M.TAGS) do if have[t2.key] then tl[#tl + 1] = t2.key end end
                    local ok, why = M:SetMyTags(table.concat(tl, ","))
                    if not ok and why then GuildOS:Print(why) end
                    refresh()
                end)
                tx0 = tx0 + bw + 6
            end
            cy = ty0 + 40
            T(f, "Mentees asking for these see you first in their matches.", 18, cy - 4, w - 36, 12, SOFT, "italic"); cy = cy + 22
        end

        -- Become a Mentor
        if not isMentor then
            local app = M:MyApplication()
            cy = cy + 4; rule(f, cy); cy = cy + 12
            T(f, "Become a Mentor", 18, cy, nil, artOn() and 22 or 16, artOn() and { 0.98, 0.82, 0.48 } or CREAM, "serifBold"); cy = cy + 34
            if app and app.st == "open" then
                T(f, "Your application is in (" .. ago(app.at) .. "). The Guild Master decides.", 18, cy, w - 36, 13, IVORY, "serif"); cy = cy + 28
            else
                if app and app.st == "declined" then
                    T(f, "Your last application was not approved. You can try again later.", 18, cy, w - 36, 13, RED, "serif"); cy = cy + 24
                end
                T(f, "Mentors help newer Outlaws learn the road. Tell the Guild Master why you would be a good one.", 18, cy, w - 36, 14, IVORY, "serif")
                cy = cy + 40
                T(f, "I can teach:", 18, cy + 5, nil, 14, GOLD, "serif")
                local tx0, ty0 = 118, cy
                for _, tg in ipairs(M.TAGS) do
                    local on = ui.tags[tg.key] and true or false
                    local est = #tg.text * 8 + 40
                    if tx0 + est > w - 12 then tx0 = 18; ty0 = ty0 + 34 end
                    local _, bw = GuildOS.Chip(f, tg.text, on, tx0, ty0, function() ui.tags[tg.key] = not ui.tags[tg.key] or nil; refresh() end)
                    tx0 = tx0 + bw + 6
                end
                cy = ty0 + 40
                local bw = 120
                local note = box(f, math.max(160, w - 36 - bw - 8), 18, cy, "Why you? Classes, time, experience", "app")
                btn(f, "Apply", bw, -18, cy, function()
                    local tl = {}
                    for k in pairs(ui.tags) do tl[#tl + 1] = k end
                    local ok, why = M:Apply(note:GetText(), table.concat(tl, ","))
                    if not ok then GuildOS:Print(why) else ui.drafts.app = "" end
                    note:ClearFocus(); refresh()
                end, true, "gold", artOn() and 32 or nil)
                cy = cy + 40
            end
        end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Applications and requests: rows of two lines
    ------------------------------------------------------------------
    local function whoLine(name, rec)
        local c = classText(name, rec)
        return colored(name) .. (c and ("|cffb8b2a4 \226\128\147 " .. c .. "|r") or "")
    end

    local function listRow(f, cy, w, name, rec, at, noteText, buttons, info, extra)
        local row = CreateFrame("Frame", nil, f, "BackdropTemplate")
        local rh = 54 + (info and 20 or 0) + (extra and 30 or 0)
        row:SetPoint("TOPLEFT", 14, -cy); row:SetPoint("TOPRIGHT", -14, -cy); row:SetHeight(rh)
        row:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        row:SetBackdropColor(0.02, 0.04, 0.08, 0.7); row:SetBackdropBorderColor(0.55, 0.42, 0.22, 0.55)
        local bw = 0
        for _, b in ipairs(buttons) do bw = bw + b.w + 6 end
        T(row, whoLine(name, rec), 10, 6, w - 28 - bw - 80, 16, IVORY, "serifBold"):SetWordWrap(false)
        T(row, ago(at), -(bw + 14), 8, 70, 12, SOFT, "serif", "RIGHT")
        local q = (noteText and noteText ~= "") and ("\226\128\156" .. noteText .. "\226\128\157") or "No note"
        T(row, q, 10, 30, w - 28 - bw - 16, 12, IVORY, "italic"):SetWordWrap(false)
        if info then T(row, info, 10, 50, w - 28 - bw - 16, 12, SOFT, "serif"):SetWordWrap(false) end
        if extra then extra(row, 50 + (info and 20 or 0)) end
        if noteText and noteText ~= "" then
            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(tostring(name), 1, 0.82, 0.2)
                GameTooltip:AddLine(noteText, 1, 1, 1, true); GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        local rx = -8
        for i = #buttons, 1, -1 do
            local b = buttons[i]
            local bt = btn(row, b.text, b.w, rx, 14, b.fn, true)
            if b.disabled then bt:Disable(); bt:SetAlpha(0.45) end
            rx = rx - b.w - 6
        end
        return cy + rh + 6
    end

    -- Officers: match any guild member with a Mentor, whether or not the member asked (M:Assign).
    local assignDlg
    local function setBtnText(b, t) if b.label and b.label.SetText then b.label:SetText(t) elseif b.SetText then b:SetText(t) end end
    local function openAssign(preMentor, preMentee)
        if not GuildOS:IsOfficer() then return end
        local function rosterNames()
            local out, seen = {}, {}
            for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
                local full = GetGuildRosterInfo(i)
                local sh = full and (full:match("^([^-]+)") or full)
                if sh and not seen[sh:lower()] then seen[sh:lower()] = true; out[#out + 1] = { name = sh, main = sh } end
            end
            return out
        end
        if not assignDlg then
            local d = CreateFrame("Frame", "OutlawOSAssignMentee", UIParent, "BackdropTemplate")
            d:SetSize(460, 262); d:SetPoint("CENTER", 0, 60)
            d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true); d:EnableMouse(true); d:SetMovable(true)
            d:RegisterForDrag("LeftButton"); d:SetScript("OnDragStart", d.StartMoving); d:SetScript("OnDragStop", d.StopMovingOrSizing)
            d:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            d:SetBackdropColor(0.03, 0.05, 0.09, 0.98); d:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
            tinsert(UISpecialFrames, "OutlawOSAssignMentee")
            T(d, "Assign a mentee", 18, 14, nil, 22, { 0.98, 0.82, 0.48 }, "serifBold")
            T(d, "Match any guild member with a Mentor. They do not need to have signed up. Both get a whisper.", 18, 46, 424, 12, SOFT, "italic")
            T(d, "Member", 18, 82, 80, 13, GOLD, "serif")
            local e = UI:CreateInput(d, 300, 26, { placeholder = "Type a name", max = 40 })
            e:SetPoint("TOPLEFT", 100, -78)
            if GuildOS.EKO and GuildOS.EKO.AttachNameSuggest then pcall(GuildOS.EKO.AttachNameSuggest, e, rosterNames) end
            d.edit = e
            d.who = T(d, "", 100, 110, 340, 12, SOFT, "serif"); d.who:SetWordWrap(false)
            T(d, "Mentor", 18, 146, 80, 13, GOLD, "serif")
            d.mentorBtn = UI:CreateButton(d, "", 300, 26)
            d.mentorBtn:SetPoint("TOPLEFT", 100, -142)
            d.msg = T(d, "", 18, 184, 424, 12, SOFT, "serif"); d.msg:SetWordWrap(true)
            d.go = UI:CreateButton(d, "Assign", 110, 28); d.go:SetPoint("BOTTOMRIGHT", -18, 16)
            local cancel = UI:CreateButton(d, "Cancel", 90, 28); cancel:SetPoint("RIGHT", d.go, "LEFT", -8, 0)
            cancel:SetScript("OnClick", function() d:Hide() end)
            assignDlg = d
        end
        local d = assignDlg
        d.mentors = M:Mentors()
        d.pick = 1
        for i, mt in ipairs(d.mentors) do if preMentor and mt.name:lower() == preMentor:lower() then d.pick = i end end
        local function mentorLabel()
            local mt = d.mentors[d.pick]
            if not mt then return "No approved Mentors yet" end
            return mt.name .. "  (" .. mt.mentees .. "/" .. M.MAX_MENTEES .. ")" .. (mt.online and "  online" or "  offline")
        end
        local function showWho()
            local txt = strtrim(d.edit:GetText() or "")
            if txt == "" then d.who:SetText(""); return end
            local m = M:Member(txt)
            if not m then d.who:SetText("|cffff7a5aNot on the guild roster|r"); return end
            local pr = M:ActivePairOf(m.name)
            d.who:SetText((classText(m.name) or "") .. "  Lv " .. tostring(m.level or "?") .. "  "
                .. (m.online and "|cff66dd66Online|r" or "|cff9a9a9aOffline|r")
                .. (pr and ("  |cffff7a5aalready has " .. tostring(pr.mentor) .. "|r") or ""))
        end
        d.edit:SetScript("OnTextChanged", function(_, userInput)
            d.msg:SetText(""); showWho()
            -- this handler replaces any hooked at build time, so ask the suggestions to update from here
            if d.edit.SuggestUpdate then d.edit.SuggestUpdate(userInput) end
        end)
        setBtnText(d.mentorBtn, mentorLabel())
        d.mentorBtn:SetScript("OnClick", function()
            if #d.mentors == 0 then return end
            d.pick = d.pick % #d.mentors + 1
            setBtnText(d.mentorBtn, mentorLabel())
        end)
        d.go:SetScript("OnClick", function()
            local mt = d.mentors[d.pick]
            local ok, res = M:Assign(d.edit:GetText(), mt and mt.name or "")
            if ok then
                GuildOS:Print("Matched " .. tostring(res) .. " with " .. mt.name .. ". Both were whispered.")
                d:Hide(); refresh()
            else
                d.msg:SetText("|cffff7a5a" .. tostring(res) .. "|r")
            end
        end)
        d.edit:SetText(preMentee or ""); d.msg:SetText(""); showWho()
        d:Show(); d:Raise()
        if not preMentee then d.edit:SetFocus() end
    end

    -- What the guild knows about someone: level, rank, days in guild, Notoriety, Discord, playtimes.
    local function aboutLine(name)
        local E = GuildOS.EKO
        local m = M:Member(name)
        name = (m and m.name) or name
        local bits = {}
        if m then
            if m.online then bits[#bits + 1] = "|cff66dd66Online|r"
            else
                local h = tonumber(m.hoursOff) or 0
                bits[#bits + 1] = "|cff9a9a9aOffline " .. (h < 1 and "<1h" or h < 48 and (h .. "h") or (math.floor(h / 24) .. "d")) .. "|r"
            end
            bits[#bits + 1] = "Lv " .. tostring(m.level or "?") .. "  " .. tostring(m.rank or "")
        else bits[#bits + 1] = "|cffff7a5aNot on the guild roster|r" end
        if E and E.JoinedAt then
            local ok, t = pcall(E.JoinedAt, E, name)
            if ok and t then bits[#bits + 1] = math.floor((time() - t) / 86400) .. " days in guild" end
        end
        if E and E.Notoriety then
            local ok, sc = pcall(E.Notoriety, E, name, m and tonumber(m.level) or 0)
            if ok and sc then bits[#bits + 1] = "Notoriety " .. sc end
        end
        if E and E.DiscordOf then
            local ok, on = pcall(E.DiscordOf, E, name)
            bits[#bits + 1] = (ok and on == true) and "|cff8fd07aDiscord \226\156\147|r" or "|cffcc8866no Discord|r"
        end
        if E and E.PlayOf and E.PlayText then
            local ok, rec = pcall(E.PlayOf, E, name)
            local ok2, txt = pcall(E.PlayText, ok and rec or nil)
            if ok and rec and ok2 and type(txt) == "string" and txt ~= "" then bits[#bits + 1] = txt end
        end
        return table.concat(bits, "  \194\183  ")
    end

    local function appsCard(x, y, w, cap)
        local list = M:OpenApplications()
        local gm = M:IsGM()
        if #list == 0 and not gm then return y end
        local f, cy = card(x, y, w, "Mentor Applications", "Review new applications from guildmates.")
        if #list == 0 then T(f, "No applications waiting.", 18, cy, nil, 13, SOFT, "italic"); cy = cy + 28 end
        for i, a in ipairs(list) do
            if cap and i > cap then
                T(f, "+" .. (#list - cap) .. " more in the Requests tab.", 18, cy, nil, 12, SOFT, "italic"); cy = cy + 22
                break
            end
            local full = "Applicant: " .. tostring(a.name) .. "\n" .. (a.tags and ("Can teach: " .. M.ListText(a.tags, M.TAG_TEXT) .. "\n") or "")
                .. "\nWhy they'd be a good Mentor:\n" .. ((a.note and a.note ~= "") and a.note or "(no message)")
            local btns = { { text = "Read", w = 64, fn = function()
                if GuildOS.ShowExportPopup then GuildOS:ShowExportPopup("Mentor application: " .. tostring(a.name), full) end
            end }, { text = "Whisper", w = 78, fn = function() whisper(a.name) end } }
            if gm then
                btns[#btns + 1] = { text = "Approve", w = 78, fn = function()
                    local ok, why = M:Decide(a.name, true)
                    if not ok then GuildOS:Print(why or "That did not go through.") end
                    refresh()
                end }
                btns[#btns + 1] = { text = "Decline", w = 78, fn = function() M:Decide(a.name, false); refresh() end }
            end
            local info = aboutLine(a.name)
            if a.tags then info = "|cfffacc6bTeaches:|r " .. M.ListText(a.tags, M.TAG_TEXT) .. "  \194\183  " .. info end
            cy = listRow(f, cy, w, a.name, a, a.at, a.note, btns, info)
        end
        if not gm then T(f, "Only the Guild Master decides.", 18, cy, nil, 12, SOFT, "italic"); cy = cy + 22 end
        return done(f, y, cy)
    end

    local function requestsCard(x, y, w, cap)
        local n = me()
        local list = M:OpenRequests()
        local f, cy = card(x, y, w, "Mentor Requests", "Members who want a mentor.")
        local canTake = M:IsMentor(n)
        if #list == 0 then T(f, "Nobody is waiting right now.", 18, cy, nil, 13, SOFT, "italic"); cy = cy + 28 end
        for i, r in ipairs(list) do
            if cap and i > cap then
                T(f, "+" .. (#list - cap) .. " more in the Requests tab.", 18, cy, nil, 12, SOFT, "italic"); cy = cy + 22
                break
            end
            local info = aboutLine(r.mentee)
            if r.needs then info = "|cfffacc6bWants:|r " .. M.ListText(r.needs, M.NEED_TEXT) .. "  \194\183  " .. info end
            local matches = M:Matches(r, 3)
            local extra = #matches > 0 and function(row, yy)
                T(row, "Best matches:", 10, yy + 4, nil, 12, GOLD, "serif")
                local mx = 110
                for _, mt in ipairs(matches) do
                    local label = mt.name .. (mt.online and " \194\183 online" or "") .. " (" .. mt.mentees .. "/" .. M.MAX_MENTEES .. ")"
                    local bw2 = math.max(120, #label * 7 + 20)
                    local b = btn(row, label, bw2, mx, yy, function()
                        -- A nudge to that Mentor: only a Mentor can take a mentee on.
                        if SendChatMessage then
                            pcall(SendChatMessage, string.format("%s is asking for a Mentor%s. You'd be a good match: the Mentorship tab > Requests > Take On.",
                                r.mentee, r.needs and (" (" .. M.ListText(r.needs, M.NEED_TEXT) .. ")") or ""), "WHISPER", nil, mt.name)
                        end
                        GuildOS:Print("Asked " .. mt.name .. " to take " .. r.mentee .. " on.")
                    end, false, nil, 24)
                    b:SetScript("OnEnter", function(self)
                        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(mt.name, 1, 0.82, 0.2)
                        GameTooltip:AddLine((classText(mt.name) or "") .. (mt.tags and ("  \194\183  " .. M.ListText(mt.tags, M.TAG_TEXT)) or ""), 1, 1, 1, true)
                        GameTooltip:AddLine("Click to whisper them a nudge to take " .. r.mentee .. " on.", 0.7, 0.7, 0.7, true); GameTooltip:Show()
                    end)
                    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    mx = mx + bw2 + 4
                end
            end or nil
            local rbtns = {
                { text = "Whisper", w = 78, fn = function() whisper(r.mentee) end },
                { text = "Take On", w = 84, disabled = not canTake, fn = function()
                    local ok, why = M:Accept(r.mentee)
                    if not ok then GuildOS:Print(why) end
                    refresh()
                end } }
            if GuildOS:IsOfficer() then rbtns[#rbtns + 1] = { text = "Assign", w = 70, fn = function() openAssign(nil, r.mentee) end } end
            cy = listRow(f, cy, w, r.mentee, r, r.rev and math.floor(r.rev / 100) or nil, r.note, rbtns, info, extra)
        end
        if not canTake and #list > 0 then T(f, "Only Mentors can take a mentee on.", 18, cy, nil, 12, SOFT, "italic"); cy = cy + 22 end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Recent activity
    ------------------------------------------------------------------
    local function activityCard(y, w, x0, minBottom)
        local f, cy = card(x0 or 8, y, w, "Recent Activity")
        btn(f, ui.allLogs and "Show Less" or "View All Logs", 128, -18, 8, function() ui.allLogs = not ui.allLogs; refresh() end, true)
        -- A filter by Mentor: click to step through them.
        local mlist = {}
        for _, mt in ipairs(M:Mentors()) do mlist[#mlist + 1] = mt.name end
        btn(f, "Mentor: " .. (ui.actBy or "All"), 170, -152, 8, function()
            local nxt
            if not ui.actBy then nxt = mlist[1] else
                for i, nm in ipairs(mlist) do if nm == ui.actBy then nxt = mlist[i + 1] end end
            end
            ui.actBy = nxt; refresh()
        end, true)
        local all = M:Activity(ui.allLogs and 200 or 60)
        local list = {}
        for _, a in ipairs(all) do
            if not ui.actBy or (a.mentor and M.key(a.mentor) == M.key(ui.actBy)) then list[#list + 1] = a end
            if #list >= (ui.allLogs and 40 or 6) then break end
        end
        local tw = w - 36
        local cx = { 12, 12 + tw * 0.22, 12 + tw * 0.42, 12 + tw * 0.60 }
        local hd = f:CreateTexture(nil, "ARTWORK")
        hd:SetPoint("TOPLEFT", 18, -cy); hd:SetSize(tw, 30)
        if artOn() then hd:Hide(); local hf = CreateFrame("Frame", nil, f); hf:SetPoint("TOPLEFT", 18, -cy); hf:SetSize(tw, 32); skin3(hf, "mn_thead", 32) else hd:SetColorTexture(0.12, 0.10, 0.06, 0.8) end
        local heads = { "Date", "Player", "Action", "Details" }
        for i, h in ipairs(heads) do T(f, h, 18 + cx[i], cy + 5, nil, artOn() and 18 or 15, { 0.98, 0.82, 0.48 }, "serifBold") end
        cy = cy + (artOn() and 36 or 32)
        if #list == 0 then
            T(f, "No mentoring activity yet.", 30, cy + 4, nil, 13, SOFT, "italic")
            cy = cy + 30
        end
        for i, a in ipairs(list) do
            if i % 2 == 0 then
                local bg = f:CreateTexture(nil, "BACKGROUND", nil, 3); bg:SetColorTexture(1, 1, 1, 0.04)
                bg:SetPoint("TOPLEFT", 18, -cy); bg:SetSize(tw, 26)
            end
            T(f, when(a.at), 18 + cx[1], cy + 4, cx[2] - cx[1] - 8, 13, IVORY, "serif"):SetWordWrap(false)
            T(f, colored(a.who), 18 + cx[2], cy + 4, cx[3] - cx[2] - 8, 13, IVORY, "serif"):SetWordWrap(false)
            T(f, a.action, 18 + cx[3], cy + 4, cx[4] - cx[3] - 8, 13, IVORY, "serif"):SetWordWrap(false)
            T(f, a.detail, 18 + cx[4], cy + 4, tw - cx[4] - 8, 13, IVORY, "serif"):SetWordWrap(false)
            cy = cy + 26
        end
        if minBottom then cy = math.max(cy, minBottom - y - 14) end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- The Outlaw look for the Teach List (the Teach List mockup, Dec 2026): the steps grouped by level, a coloured
    -- level badge beside each group and its Completed (with the day) or Pending; Mentorship Progress on parchment
    -- (steps done, Mentor points, Mentor rank, a word from the Mentor); Add a Custom Step for officers under it.
    -- In the mockup's pixels (1672 wide), scaled to the page; the art is Media/tch_*. Returns the y under it.
    ------------------------------------------------------------------
    local BADGES = { "navy", "green", "purple", "gold", "teal", "red" }
    local LV_CHOICES = { 1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60 }
    local function teachArt(y, w, p, canTick)
        local s = w / 1672
        local function Q(v) return math.floor(v * s + 0.5) end
        local function F(v) return math.max(10, math.floor(v * s + 0.5)) end
        local function TXa(parent, name, x, yy, ww, hh, l, r, t, b, layer, sub)
            local tx = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
            tx:SetTexture(MEDIA .. name); tx:SetPoint("TOPLEFT", x, -yy); tx:SetSize(ww, hh)
            if l then tx:SetTexCoord(l, r, t, b) end
            return tx
        end
        local function PTa(parent, text, x, yy, ww, size, col, kind, justify)
            local fs = T(parent, text, x, yy, ww, size, col, kind, justify)
            if justify == "RIGHT" then fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", x, -yy); fs:SetJustifyH("RIGHT") end
            if ww then fs:SetWordWrap(false) end
            return fs
        end
        local function hotA(parent, x, yy, ww, hh, onClick)
            local b = CreateFrame("Button", nil, parent)
            b:SetPoint("TOPLEFT", x, -yy); b:SetSize(ww, hh)
            if onClick then b:SetScript("OnClick", onClick) end
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.95, 0.8, 0.06)
            return b
        end

        local checks = p and M:Checks(p.mentee) or {}
        local LIST = M:Checklist()
        local groups, byLvl = {}, {}
        for _, c in ipairs(LIST) do
            local lv = c.lvl or 1
            if not byLvl[lv] then byLvl[lv] = { lvl = lv, items = {} }; groups[#groups + 1] = byLvl[lv] end
            table.insert(byLvl[lv].items, c)
        end
        local GY = 94   -- the first group's top, under the title
        local yy = GY
        for _, g in ipairs(groups) do g.y = yy; g.h = 15 + #g.items * 28; yy = yy + g.h + 4 end
        local groupsEnd = yy
        local mainH = math.max(groupsEnd + 6, 52 + 402 + 10) + 15

        local pg = CreateFrame("Frame", nil, child)
        pg:SetPoint("TOPLEFT", 8, -y); pg:SetSize(w, Q(mainH))
        -- The panel: its top (title and line), a plain middle, its foot.
        TXa(pg, "tch_top", Q(18), 0, Q(1635), Q(90), nil, nil, nil, nil, "BACKGROUND", 1)
        TXa(pg, "tch_mid", Q(18), Q(90), Q(1635), Q(mainH - 90 - 15) + 1, nil, nil, nil, nil, "BACKGROUND", 1)
        TXa(pg, "tch_bot", Q(18), Q(mainH - 15), Q(1635), Q(15), nil, nil, nil, nil, "BACKGROUND", 1)

        local DONE_C = { 0.55, 0.90, 0.40 }
        local doneN = 0
        for gi, g in ipairs(groups) do
            -- the group's box, in three slices so its ends keep their shape
            local cap = 10 / 105
            local bx, by, bw, bh = Q(174), Q(g.y), Q(1112), Q(g.h)
            local capH = Q(10)
            TXa(pg, "tch_group", bx, by, bw, capH, 0, 1, 0, cap, "BACKGROUND", 3)
            TXa(pg, "tch_group", bx, by + capH, bw, math.max(1, bh - 2 * capH), 0, 1, cap, 1 - cap, "BACKGROUND", 3)
            TXa(pg, "tch_group", bx, by + bh - capH, bw, capH, 0, 1, 1 - cap, 1, "BACKGROUND", 3)
            -- the badge
            local badgeH = math.min(47, math.max(38, g.h - 4))
            TXa(pg, "tch_badge_" .. BADGES[((gi - 1) % #BADGES) + 1], Q(42), Q(g.y + (g.h - badgeH) / 2), Q(113), Q(badgeH), nil, nil, nil, nil, "ARTWORK", 1)
            local lt = PTa(pg, "Lv " .. g.lvl .. "+", Q(42), Q(g.y + (g.h - 26) / 2), Q(113), F(25), CREAM, "serif", "CENTER")
            lt:SetShadowOffset(1, -1)
            -- the steps
            local allOn, last = true, 0
            for k, c in ipairs(g.items) do
                local ry = g.y + 8 + (k - 1) * 28
                local ck = checks[c.key]
                local on = ck and ck.on
                if on then doneN = doneN + 1; if (ck.at or 0) > last then last = ck.at end else allOn = false end
                TXa(pg, "tch_box", Q(193), Q(ry + 2), Q(22), Q(22))
                if on then TXa(pg, "tch_tick", Q(194), Q(ry - 1), Q(24), Q(24), nil, nil, nil, nil, "ARTWORK", 2) end
                local txt = c.text:gsub("A Bounty Board", "|cffe8c27aA Bounty Board|r"):gsub("the Calendar", "the |cff8fb4e8Calendar|r")
                PTa(pg, txt, Q(226), Q(ry + 2), Q(840), F(20), on and { 0.70, 0.90, 0.62 } or IVORY, "serif")
                local b = hotA(pg, Q(186), Q(ry), Q(890), Q(27), (canTick and p) and function() M:SetCheck(p.mentee, c.key, not on); refresh() end or nil)
                b:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:AddLine(c.title or (c.text:match("^[^:]+") or c.text), 1, 0.82, 0.3)
                    GameTooltip:AddLine(c.how or c.text, 1, 1, 1, true)
                    GameTooltip:AddLine("From level " .. (c.lvl or 1) .. "." .. (on and ck.at and ("  Ticked " .. date("%b %d, %H:%M", ck.at) .. (ck.by and (" by " .. ck.by) or "") .. ".") or ""), 0.75, 0.72, 0.62, true)
                    if c.custom then GameTooltip:AddLine("A step the officers added.", 0.6, 0.6, 0.6) end
                    if not (canTick and p) then GameTooltip:AddLine("Ticking opens once you have a Mentor or a mentee.", 0.6, 0.6, 0.6, true) end
                    GameTooltip:Show()
                end)
                b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                if c.custom and GuildOS:IsOfficer() then
                    local rm = hotA(pg, Q(1062), Q(ry + 1), Q(28), Q(25), function() M:SetExtra(tonumber(c.key:sub(2)), nil); C_Timer.After(0.3, refresh) end)
                    local xs = PTa(rm, "\195\151", 0, 0, Q(28), F(22), { 0.95, 0.55, 0.45 }, "serifBold", "CENTER")
                    xs:ClearAllPoints(); xs:SetPoint("CENTER")
                    rm:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Remove this custom step", 1, 1, 1); GameTooltip:Show() end)
                    rm:SetScript("OnLeave", function() GameTooltip:Hide() end)
                end
            end
            -- Completed (with the day the last step was ticked) or Pending
            local midY = g.y + g.h / 2
            if allOn and p then
                local twoLines = g.h >= 60
                local top0 = twoLines and (midY - 22) or (midY - 12)
                TXa(pg, "tch_tick", Q(1108), Q(top0), Q(26), Q(26), nil, nil, nil, nil, "ARTWORK", 2)
                PTa(pg, "Completed", Q(1142), Q(top0 + 1), Q(140), F(22), DONE_C, "serif")
                if twoLines then PTa(pg, date("%b %d, %H:%M", last), Q(1142), Q(top0 + 27), Q(140), F(18), IVORY, "serif") end
            else
                TXa(pg, "tch_box", Q(1112), Q(midY - 11), Q(22), Q(22))
                PTa(pg, "Pending", Q(1142), Q(midY - 12), Q(140), F(22), IVORY, "serif")
            end
        end

        -- Mentorship Progress, on parchment
        local PX, PY = 1300, 52
        TXa(pg, "tch_parch", Q(PX), Q(PY), Q(340), Q(402), nil, nil, nil, nil, "ARTWORK", 3)
        local INK = { 0.20, 0.12, 0.05 }
        local mentorName = p and p.mentor or (M:IsMentor(me()) and me()) or nil
        local pts = mentorName and M:MentorPoints(mentorName) or 0
        local rank = M:RankOf(pts)
        local function val(text, yAbs)
            local fs = PTa(pg, text, Q(PX + 150), Q(yAbs - 268), Q(156), F(24), INK, "serifBold", "RIGHT")
            fs:SetShadowOffset(0, 0)
            return fs
        end
        val(string.format("%d / %d", doneN, #LIST), 396)
        val(tostring(pts), 438)
        local rfs = val(rank, 484)
        if M.RANK_ICON and M.RANK_ICON[rank] then
            local ic = pg:CreateTexture(nil, "OVERLAY"); ic:SetTexture(M.RANK_ICON[rank])
            ic:SetSize(Q(34), Q(34))
            ic:SetPoint("RIGHT", rfs, "RIGHT", -math.ceil((rfs:GetStringWidth() or 60) + Q(6)), 0)
        end
        local q = T(pg, "\226\128\156A little guidance goes a long way!\226\128\157", Q(PX + 50), Q(572 - 268), Q(240), F(27), INK, "italic", "CENTER")
        q:SetWordWrap(true); q:SetShadowOffset(0, 0)
        local nm = T(pg, "\226\128\147 " .. (mentorName and (M:FullName(mentorName) or mentorName) or "Your Mentor"), Q(PX + 40), Q(650 - 268), Q(260), F(22), INK, "italic", "CENTER")
        nm:SetWordWrap(false); nm:SetShadowOffset(0, 0)

        local yOut = y + Q(mainH) + 6

        -- Add a Custom Step (officers)
        if GuildOS:IsOfficer() then
            local cp = CreateFrame("Frame", nil, child)
            cp:SetPoint("TOPLEFT", 8, -yOut); cp:SetSize(w, Q(133))
            TXa(cp, "tch_custom", Q(18), 0, Q(1635), Q(133), nil, nil, nil, nil, "BACKGROUND", 1)
            local ed = CreateFrame("EditBox", nil, cp)
            ed:SetAutoFocus(false); ed:SetMaxLetters(80)
            ed:SetPoint("TOPLEFT", Q(160), -Q(79)); ed:SetSize(Q(375), Q(34))
            if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(ed, F(20), "", "serif") end
            ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
            ed:SetText(ui.drafts.xtext or "")
            ed:SetScript("OnTextChanged", function(self) ui.drafts.xtext = self:GetText() end)
            ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            local lvl = tonumber(ui.drafts.xlvl) or 1
            PTa(cp, "Lv " .. lvl .. "+", Q(692), Q(85), Q(60), F(20), CREAM, "serif")
            hotA(cp, Q(684), Q(79), Q(96), Q(34), function() ui.lvlMenu = not ui.lvlMenu or nil; refresh() end)
            local function add()
                local ok, why = M:SetExtra(nil, ed:GetText(), lvl)
                if not ok and why then GuildOS:Print(why) else ui.drafts.xtext = ""; GuildOS:Print("Custom step added for every mentor pair.") end
                ed:ClearFocus(); C_Timer.After(0.3, refresh)
            end
            ed:SetScript("OnEnterPressed", add)
            local ab = hotA(cp, Q(792), Q(79), Q(120), Q(34), add)
            local ag = ab:CreateTexture(nil, "HIGHLIGHT"); ag:SetAllPoints(); ag:SetColorTexture(1, 0.85, 0.5, 0.12); ag:SetBlendMode("ADD")
            local ex = #M:Extras()
            PTa(cp, ex .. " of " .. M.EXTRA_MAX .. " used", Q(930), Q(86), Q(300), F(18), SOFT, "italic")
            if ui.lvlMenu then
                local rowH = Q(28)
                local menu = CreateFrame("Frame", nil, cp, "BackdropTemplate")
                menu:SetFrameLevel(cp:GetFrameLevel() + 20)
                menu:SetPoint("TOPLEFT", Q(684), -Q(115)); menu:SetSize(Q(96), rowH * #LV_CHOICES + Q(8))
                menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
                menu:SetBackdropColor(0.04, 0.03, 0.02, 0.97); menu:SetBackdropBorderColor(0.85, 0.66, 0.30, 0.9)
                for i, v in ipairs(LV_CHOICES) do
                    local r = hotA(menu, Q(4), Q(4) + (i - 1) * rowH, Q(88), rowH, function() ui.drafts.xlvl = tostring(v); ui.lvlMenu = nil; refresh() end)
                    PTa(r, "Lv " .. v .. "+", Q(8), Q(4), Q(80), F(18), v == lvl and { 0.98, 0.80, 0.40 } or CREAM, "serif")
                end
            end
            yOut = yOut + Q(133) + 6
        end
        return yOut
    end

    -- The Teach List in the Outlaw look: whose list (when there is more than one), the art panel, then the pair's
    -- sessions and ending in a card under it.
    local function teachPageArt(y, w)
        local n = me()
        local targets = {}
        for _, pp in ipairs(M:MenteesOf(n)) do targets[#targets + 1] = { p = pp, label = pp.mentee } end
        local mine = M:ActivePairOf(n)
        if mine then targets[#targets + 1] = { p = mine, label = mine.mentor .. " (your Mentor)" } end
        if #targets == 0 then return teachArt(y, w, nil, false) end
        local cur
        for _, t in ipairs(targets) do if t.p.mentee == ui.sel then cur = t end end
        if not cur then cur = targets[1]; ui.sel = cur.p.mentee end
        if #targets > 1 then
            local holder = CreateFrame("Frame", nil, child)
            holder:SetPoint("TOPLEFT", 8, -y); holder:SetSize(w, 34)
            local bx = 18
            for _, t in ipairs(targets) do
                local bw = math.max(96, #t.label * 8 + 26)
                btn(holder, t.label, bw, bx, 2, function() ui.sel = t.p.mentee; refresh() end, false, t == cur and "gold" or nil, 28)
                bx = bx + bw + 6
            end
            y = y + 40
        end
        local p = cur.p
        y = teachArt(y, w, p, true)
        local f, cy = card(8, y, w, "Sessions", "Log what you worked on together, and finish the mentorship when they are ready.")
        local asMentor = M.key(p.mentor) == M.key(n)
        local lv, start = M:LevelOf(p.mentee), tonumber(p.startLevel) or 0
        T(f, string.format("%s  \194\183  Level %s%s  \194\183  %d of %d steps", colored(p.mentee), lv or "?",
            (lv and lv > start) and (" (+" .. (lv - start) .. ")") or "", M:CheckedCount(p.mentee), #M:Checklist()), 18, cy, nil, 14, IVORY, "serifBold")
        if asMentor then btn(f, "Whisper", 84, -18, cy - 4, function() whisper(p.mentee) end, true)
        else btn(f, "Whisper", 84, -18, cy - 4, function() whisper(p.mentor) end, true) end
        cy = cy + 32
        if asMentor then
            T(f, "Log a Session", 18, cy, nil, 16, GOLD, "serifBold"); cy = cy + 30
            local bx2 = 18
            for _, k in ipairs(M.SESSION_KINDS) do
                local b = btn(f, k.text, 124, bx2, cy, function() ui.kind = k.key; refresh() end)
                if ui.kind == k.key then pcall(function() UI:SetButtonVariant(b, "primary") end) end
                bx2 = bx2 + 128
            end
            cy = cy + 36
            local nw = math.max(200, w - 36 - 116)
            local note = box(f, nw, 18, cy, "What you worked on (optional)", "log" .. p.mentee)
            btn(f, "Save Session", 104, -18, cy, function()
                local ok, why = M:LogSession(p.mentee, ui.kind, note:GetText())
                if not ok then GuildOS:Print(why) else ui.drafts["log" .. p.mentee] = "" end
                note:ClearFocus(); refresh()
            end, true, "gold")
            cy = cy + 40
        end
        T(f, "Recent Sessions", 18, cy, nil, 16, GOLD, "serifBold"); cy = cy + 30
        cy = sessions(f, p, cy, w, 6) + 10
        if asMentor then
            btn(f, "Graduate", 100, 18, cy, function() M:EndPair(p.mentee, true); ui.sel = nil; refresh() end, false, "gold")
            btn(f, "End Mentorship", 130, 124, cy, function() M:EndPair(p.mentee, false); ui.sel = nil; refresh() end)
            T(f, "Graduate when they are ready: it earns you " .. M.GRADUATE_PTS .. " points.", 268, cy + 5, w - 290, 12, SOFT, "italic")
        else
            btn(f, "End Mentorship", 130, 18, cy, function() M:EndPair(p.mentee, false); ui.sel = nil; refresh() end)
        end
        cy = cy + 36
        return done(f, y, cy + 8)
    end

    ------------------------------------------------------------------
    -- Teach list: the checklist, sessions and ending, for the chosen pair
    ------------------------------------------------------------------
    local function teachCard(y, w)
        if artOn() then
            local ok, r = pcall(teachPageArt, y, w)
            if ok then return r end
            GuildOS:Print("OutlawOS Teach List (art): " .. tostring(r))
        end
        local n = me()
        local f, cy = card(8, y, w, "Teach List", "Tick off what a mentee has learned. Either of the pair can tick.")
        local targets = {}
        for _, p in ipairs(M:MenteesOf(n)) do targets[#targets + 1] = { p = p, label = p.mentee } end
        local mine = M:ActivePairOf(n)
        if mine then targets[#targets + 1] = { p = mine, label = mine.mentor .. " (your Mentor)" } end
        local function officerEdit(cy2)
            if not GuildOS:IsOfficer() then return cy2 end
            cy2 = cy2 + 6; rule(f, cy2); cy2 = cy2 + 10
            T(f, "Officers: add a step", 18, cy2, nil, 15, GOLD, "serifBold"); cy2 = cy2 + 28
            local tbox = box(f, math.max(200, w - 36 - 70 - 110), 18, cy2, "What to teach (e.g. Our raid addons installed)", "xtext")
            local lbox = box(f, 60, w - 18 - 110 - 66, cy2, "Lv", "xlvl")
            btn(f, "Add", 100, -18, cy2, function()
                local ok, why = M:SetExtra(nil, tbox:GetText(), tonumber(lbox:GetText()) or 1)
                if not ok and why then GuildOS:Print(why) else ui.drafts.xtext = ""; ui.drafts.xlvl = "" end
                tbox:ClearFocus(); lbox:ClearFocus(); C_Timer.After(0.3, refresh)
            end, true, "gold")
            cy2 = cy2 + 36
            local ex = M:Extras()
            if #ex > 0 then
                for _, c in ipairs(ex) do
                    T(f, "Lv " .. c.lvl .. "+  " .. c.text, 18, cy2 + 4, w - 140, 12, IVORY, "serif"):SetWordWrap(false)
                    btn(f, "Remove", 80, -18, cy2, function() M:SetExtra(tonumber(c.key:sub(2)), nil); C_Timer.After(0.3, refresh) end, true, nil, 22)
                    cy2 = cy2 + 26
                end
            end
            return cy2
        end
        if #targets == 0 then
            T(f, "Once you have a Mentor or a mentee, their teach list is here. This is what a pair works through, by level (hover a step for what it means):",
                18, cy, w - 36, 13, SOFT, "italic")
            cy = cy + 40
            cy = checklist(f, nil, cy, w, false) + 8
            cy = officerEdit(cy)
            return done(f, y, cy + 8)
        end
        local cur
        for _, t in ipairs(targets) do if t.p.mentee == ui.sel then cur = t end end
        if not cur then cur = targets[1]; ui.sel = cur.p.mentee end
        local bx = 18
        for _, t in ipairs(targets) do
            local bw = math.max(96, #t.label * 8 + 26)
            local b = btn(f, t.label, bw, bx, cy, function() ui.sel = t.p.mentee; refresh() end)
            if t == cur then pcall(function() UI:SetButtonVariant(b, "primary") end) end
            bx = bx + bw + 6
        end
        cy = cy + 40
        local p = cur.p
        local asMentor = M.key(p.mentor) == M.key(n)
        local lv, start = M:LevelOf(p.mentee), tonumber(p.startLevel) or 0
        T(f, string.format("%s  \194\183  Level %s%s  \194\183  %d of %d steps", colored(p.mentee), lv or "?",
            (lv and lv > start) and (" (+" .. (lv - start) .. ")") or "", M:CheckedCount(p.mentee), #M:Checklist()), 18, cy, nil, 14, IVORY, "serifBold")
        if asMentor then btn(f, "Whisper", 84, -18, cy - 4, function() whisper(p.mentee) end, true)
        else btn(f, "Whisper", 84, -18, cy - 4, function() whisper(p.mentor) end, true) end
        cy = cy + 32
        cy = checklist(f, p, cy, w, true) + 12
        if asMentor then
            T(f, "Log a Session", 18, cy, nil, 16, GOLD, "serifBold"); cy = cy + 30
            local bx2 = 18
            for _, k in ipairs(M.SESSION_KINDS) do
                local b = btn(f, k.text, 124, bx2, cy, function() ui.kind = k.key; refresh() end)
                if ui.kind == k.key then pcall(function() UI:SetButtonVariant(b, "primary") end) end
                bx2 = bx2 + 128
            end
            cy = cy + 36
            local nw = math.max(200, w - 36 - 116)
            local note = box(f, nw, 18, cy, "What you worked on (optional)", "log" .. p.mentee)
            btn(f, "Save Session", 104, -18, cy, function()
                local ok, why = M:LogSession(p.mentee, ui.kind, note:GetText())
                if not ok then GuildOS:Print(why) else ui.drafts["log" .. p.mentee] = "" end
                note:ClearFocus(); refresh()
            end, true, "gold")
            cy = cy + 40
        end
        T(f, "Recent Sessions", 18, cy, nil, 16, GOLD, "serifBold"); cy = cy + 30
        cy = sessions(f, p, cy, w, 6) + 10
        if asMentor then
            btn(f, "Graduate", 100, 18, cy, function() M:EndPair(p.mentee, true); ui.sel = nil; refresh() end, false, "gold")
            btn(f, "End Mentorship", 130, 124, cy, function() M:EndPair(p.mentee, false); ui.sel = nil; refresh() end)
            T(f, "Graduate when they are ready: it earns you " .. M.GRADUATE_PTS .. " points.", 268, cy + 5, w - 290, 12, SOFT, "italic")
        else
            btn(f, "End Mentorship", 130, 18, cy, function() M:EndPair(p.mentee, false); ui.sel = nil; refresh() end)
        end
        cy = cy + 36
        -- A Mentor with more than one mentee: every step against every mentee, with the day it was ticked.
        local mine2 = M:MenteesOf(n)
        if #mine2 > 1 then
            rule(f, cy); cy = cy + 10
            T(f, "All Your Mentees", 18, cy, nil, 16, GOLD, "serifBold"); cy = cy + 30
            local LIST = M:Checklist()
            local nameW = math.floor((w - 36) * 0.40)
            local colW = math.floor(((w - 36) - nameW) / #mine2)
            for j, pp in ipairs(mine2) do T(f, colored(pp.mentee), 18 + nameW + (j - 1) * colW, cy, colW - 6, 13, IVORY, "serifBold"):SetWordWrap(false) end
            cy = cy + 22
            for _, c in ipairs(LIST) do
                T(f, c.text, 18, cy, nameW - 8, 12, IVORY, "serif"):SetWordWrap(false)
                for j, pp in ipairs(mine2) do
                    local ck = M:Checks(pp.mentee)[c.key]
                    T(f, (ck and ck.on) and ("|cff8fd07a\226\156\147 " .. date("%b %d", ck.at or 0) .. "|r") or "|cff6f6a60-|r", 18 + nameW + (j - 1) * colW, cy, colW - 6, 12, IVORY, "serif")
                end
                cy = cy + 20
            end
            cy = cy + 6
        end
        cy = officerEdit(cy)
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- The ladder
    ------------------------------------------------------------------
    -- How the points are earned: each way, what it is worth, and one worked example.
    local function earnCard(y, w)
        local f, cy = card(8, y, w, "How You Earn Mentor Points", "Points go to a Mentor for the new Outlaws they bring along. A linked alt's pairs count for its main.")
        btn(f, ui.how and "Hide details" or "How it works", 130, -18, 8, function() ui.how = not ui.how; refresh() end, true)
        local tiles = { { "+1", "a level they gain" }, { "+" .. M.SESSION_PTS, "a session logged" }, { "+" .. M.CHECK_PTS, "a teach step" }, { "+" .. M.GRADUATE_PTS, "a graduation" } }
        local tw4 = math.floor((w - 36 - 3 * 10) / 4)
        for i, tl in ipairs(tiles) do
            local tx = 18 + (i - 1) * (tw4 + 10)
            local bg = f:CreateTexture(nil, "BACKGROUND", nil, 3); bg:SetColorTexture(0.95, 0.80, 0.50, 0.08)
            bg:SetPoint("TOPLEFT", tx, -cy); bg:SetSize(tw4, 52)
            local a1 = T(f, tl[1], 0, cy + 4, tw4, 22, GOLD, "serifBold", "CENTER"); a1:ClearAllPoints(); a1:SetPoint("TOP", f, "TOPLEFT", tx + tw4 / 2, -(cy + 4))
            local a2 = T(f, tl[2], 0, cy + 32, tw4, 12, IVORY, "serif", "CENTER"); a2:ClearAllPoints(); a2:SetPoint("TOP", f, "TOPLEFT", tx + tw4 / 2, -(cy + 32))
        end
        cy = cy + 62
        if not ui.how then
            T(f, "Mentor points also count toward your Notoriety.", 18, cy, w - 36, 12, SOFT, "italic")
            return done(f, y, cy + 22)
        end
        local rows = {
            { "+1", "for every level your mentee gains while you are their Mentor (up to " .. M.LEVEL_CAP .. " levels a mentee)." },
            { "+" .. M.SESSION_PTS, "for a session you log with them on the pair's page. One a day counts, and the first " .. M.MAX_LOGS_PAIR .. " for each mentee." },
            { "+" .. M.CHECK_PTS, "for every Teach List item you tick off for your mentee (the guild tour, the Outlaw Code, professions, a first dungeon, raid basics...)." },
            { "+" .. M.GRADUATE_PTS, "when you Graduate a mentee: the pair is finished, and the trial is done." },
        }
        for _, r in ipairs(rows) do
            T(f, r[1], 18, cy, 44, 15, GOLD, "serifBold")
            T(f, r[2], 66, cy + 1, w - 90, 13, IVORY, "serif")
            cy = cy + 26
        end
        local ex = (10 * 1) + (5 * M.SESSION_PTS) + (6 * M.CHECK_PTS) + M.GRADUATE_PTS
        T(f, string.format("For example: a mentee who gains 10 levels, with 5 sessions logged and 6 teach items ticked, then graduates, earns you %d points.", ex),
            18, cy + 4, w - 36, 12, SOFT, "italic")
        cy = cy + 30
        T(f, "Mentor points also count toward your Notoriety. Start from Requests: take a mentee, then log your time on their page.", 18, cy, w - 36, 12, SOFT, "italic")
        cy = cy + 26
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- The Outlaw look for the Ladder (the Ladder mockup, Dec 2026): How You Earn Mentor Points, Mentor Ranks with
    -- your points and a bar to the next rank, and the Mentor Ladder (All time / This month / Graduates), top five.
    -- In the mockup's pixels (1672 wide), scaled to the page; the art is Media/ld_*.
    ------------------------------------------------------------------
    local RANK_LINE = {
        ["Guide"] = "Where every Mentor starts.", ["Trusted Guide"] = "A mentee or two brought along.",
        ["Master Guide"] = "A steady record of guiding new Outlaws.", ["Pathfinder"] = "Trials finished again and again.",
        ["Mentor Legend"] = "The guild's finest teachers.",
    }
    local function howText()
        local ex = (10 * 1) + (5 * M.SESSION_PTS) + (6 * M.CHECK_PTS) + M.GRADUATE_PTS
        return table.concat({
            "+1 for every level your mentee gains while you are their Mentor (up to " .. M.LEVEL_CAP .. " levels a mentee).",
            "+" .. M.SESSION_PTS .. " for a session you log with them on the Teach List. One a day counts, and the first " .. M.MAX_LOGS_PAIR .. " for each mentee.",
            "+" .. M.CHECK_PTS .. " for every Teach List step you tick for your mentee.",
            "+" .. M.GRADUATE_PTS .. " when you graduate a mentee.",
            "",
            string.format("For example: a mentee who gains 10 levels, with 5 sessions logged and 6 steps ticked, then graduates, earns you %d points.", ex),
            "",
            "A linked alt's mentees count for its main. Mentor points also count toward Notoriety. Start from Requests: take a mentee, then log your time on the Teach List.",
        }, "\n")
    end
    local function ladderArt(y, w)
        local s = w / 1672
        local function Q(v) return math.floor(v * s + 0.5) end
        local function F(v) return math.max(10, math.floor(v * s + 0.5)) end
        local function C(x, ww) return Q(x - ww / 2) end
        local function TXa(parent, name, x, yy, ww, hh, l, r, t, b)
            local tx = parent:CreateTexture(nil, "ARTWORK")
            tx:SetTexture(MEDIA .. name); tx:SetPoint("TOPLEFT", x, -yy); tx:SetSize(ww, hh)
            if l then tx:SetTexCoord(l, r, t, b) end
            return tx
        end
        local function hotA(parent, x, yy, ww, hh, onClick, tipTitle, tipText)
            local b = CreateFrame("Button", nil, parent)
            b:SetPoint("TOPLEFT", x, -yy); b:SetSize(ww, hh)
            if onClick then b:SetScript("OnClick", onClick) end
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.9, 0.6, 0.07)
            if tipTitle then
                b:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(tipTitle, 1, 0.82, 0.3)
                    if tipText then GameTooltip:AddLine(tipText, 1, 1, 1, true) end
                    GameTooltip:Show()
                end)
                b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            return b
        end
        local function PTa(parent, text, x, yy, ww, size, col, kind, justify)
            local fs = T(parent, text, x, yy, ww, size, col, kind, justify)
            if ww then fs:SetWordWrap(false) end
            return fs
        end
        local pg = CreateFrame("Frame", nil, child)
        pg:SetPoint("TOPLEFT", 8, -y); pg:SetSize(w, Q(624))
        local function BG(name, yy, hh) local t = TXa(pg, name, Q(18), Q(yy), Q(1639), Q(hh)); t:SetDrawLayer("BACKGROUND", 2) end
        BG("ld_earn", 0, 172); BG("ld_ranks", 175, 199); BG("ld_ladder", 378, 246)

        -- How it works
        local function how()
            local E = GuildOS.EKO
            if E and E.TextPopup then E:TextPopup("How Mentor points work", "Every way a Mentor earns points.", howText(), function() end) end
        end
        hotA(pg, Q(1488), Q(90), Q(149), Q(36), how, "How it works", "Every way a Mentor earns points, with an example.")
        hotA(pg, Q(1060), Q(120), Q(400), Q(24), how)

        -- Mentor Ranks: where you stand
        local mine = M:MentorPoints(UnitName("player") or "") or 0
        local curRank, nextAt = M:RankOf(mine)
        local GOLDT = { 0.98, 0.82, 0.42 }
        local CX = { 152, 416, 675, 924, 1183 }
        for i, step in ipairs(M.LADDER) do
            local cx = CX[i]
            if cx then
                if step[2] == curRank then
                    local glow = pg:CreateTexture(nil, "ARTWORK", nil, 2); glow:SetTexture(WHITE); glow:SetBlendMode("ADD")
                    glow:SetVertexColor(0.98, 0.75, 0.35, 0.10); glow:SetPoint("TOPLEFT", C(cx, 230), -Q(226)); glow:SetSize(Q(230), Q(140))
                end
                hotA(pg, C(cx, 230), Q(226), Q(230), Q(140), nil, step[2] .. "  \194\183  " .. step[1] .. " points", (RANK_LINE[step[2]] or "") .. (step[2] == curRank and "\nYour rank now." or ""))
            end
        end
        PTa(pg, "You have " .. mine .. " point" .. (mine == 1 and "" or "s") .. ":", C(1476, 310), Q(224), Q(310), F(23), GOLDT, "serifBold", "CENTER")
        PTa(pg, curRank .. ".", C(1476, 310), Q(250), Q(310), F(23), GOLDT, "serifBold", "CENTER")
        PTa(pg, nextAt and ((nextAt - mine) .. " more for the next rank.") or "The top rank. Well done!", C(1476, 310), Q(293), Q(310), F(19), CREAM, "serif", "CENTER")
        local prevAt = 0
        for _, step in ipairs(M.LADDER) do if step[2] == curRank then prevAt = step[1] end end
        local frac = nextAt and math.max(0, math.min(1, (mine - prevAt) / math.max(1, nextAt - prevAt))) or 1
        local fw = math.max(Q(14), math.floor(Q(290) * frac + 0.5))
        local fill = TXa(pg, "ld_fill", Q(1332), Q(323), fw, Q(13)); fill:SetDrawLayer("ARTWORK", 3)

        -- Mentor Ladder
        local board = M:Board()
        local view = ui.view or "all"
        if view == "month" then table.sort(board, function(a, b) if a.month ~= b.month then return a.month > b.month end return a.name < b.name end)
        elseif view == "grads" then table.sort(board, function(a, b) if (a.grads or 0) ~= (b.grads or 0) then return (a.grads or 0) > (b.grads or 0) end return a.points > b.points end) end
        local TABS = { { "all", "All time", 1130, 125 }, { "month", "This month", 1255, 123 }, { "grads", "Graduates", 1378, 122 } }
        for _, t in ipairs(TABS) do
            local on = view == t[1]
            if on then TXa(pg, "ld_tab_on", Q(t[3]), Q(390), Q(t[4]), Q(38)):SetDrawLayer("ARTWORK", 1) end
            PTa(pg, t[2], Q(t[3]), Q(399), Q(t[4]), F(20), on and { 0.18, 0.10, 0.04 } or CREAM, "serifBold", "CENTER"):SetShadowOffset(on and 0 or 1, on and 0 or -1)
            hotA(pg, Q(t[3]), Q(390), Q(t[4]), Q(38), function() ui.view = t[1]; refresh() end)
        end
        PTa(pg, view == "grads" and "Graduates" or "Mentees", C(1154, 140), Q(449), Q(140), F(20), { 0.98, 0.85, 0.55 }, "serifBold", "CENTER")
        if #board == 0 then
            PTa(pg, "No Mentors have points yet. Take a mentee from Requests to get on the ladder.", Q(60), Q(480), Q(1180), F(20), SOFT, "italic")
        end
        local meKey = M.key(UnitName("player") or "")
        for i = 1, math.min(5, #board) do
            local b = board[i]
            local ry = 474 + (i - 1) * 26.5
            local isMe = M.key(b.name) == meKey
            local col = isMe and { 1, 0.95, 0.80 } or IVORY
            PTa(pg, tostring(i), C(91, 40), Q(ry + 3), Q(40), F(20), col, "serif", "CENTER")
            PTa(pg, colored(b.name) .. (isMe and "  |cff8f8a7e(you)|r" or ""), Q(180), Q(ry + 3), Q(270), F(20), col, "serif")
            if M.RANK_ICON and M.RANK_ICON[b.rank] then
                local ic = pg:CreateTexture(nil, "OVERLAY"); ic:SetTexture(M.RANK_ICON[b.rank]); ic:SetSize(Q(24), Q(24)); ic:SetPoint("TOPLEFT", Q(463), -Q(ry + 1))
            end
            PTa(pg, b.rank, Q(499), Q(ry + 3), Q(210), F(20), b.rank == "Mentor Legend" and GOLDT or col, "serif")
            PTa(pg, tostring(b.points), C(787, 120), Q(ry + 3), Q(120), F(20), col, "serif", "CENTER")
            PTa(pg, tostring(b.month), C(973, 120), Q(ry + 3), Q(120), F(20), col, "serif", "CENTER")
            PTa(pg, tostring(view == "grads" and (b.grads or 0) or b.mentees), C(1154, 120), Q(ry + 3), Q(120), F(20), col, "serif", "CENTER")
        end
        -- Your place, when you are on the ladder but not in the top five
        for i, b in ipairs(board) do
            if i > 5 and M.key(b.name) == meKey then
                PTa(pg, string.format("You: #%d  \194\183  %d points  \194\183  %d this month", i, b.points, b.month), Q(60), Q(610), Q(800), F(16), SOFT, "italic")
            end
        end
        return y + Q(624) + 8
    end

    -- Every Mentor rank, in order: its points, where you stand and what is left to the next.
    local function ranksCard(y, w)
        local mine = M:MentorPoints(UnitName("player") or "") or 0
        local curRank, nextAt = M:RankOf(mine)
        local sub = nextAt and string.format("You have %d points: %s. %d more for the next rank.", mine, curRank, nextAt - mine)
            or string.format("You have %d points: %s, the top of the ladder.", mine, curRank)
        local f, cy = card(8, y, w, "Mentor Ranks", sub)
        if nextAt then
            local prevAt = 0
            for _, step in ipairs(M.LADDER) do if step[1] <= mine then prevAt = step[1] end end
            local bw3 = w - 36
            local bar = f:CreateTexture(nil, "ARTWORK"); bar:SetColorTexture(0.2, 0.18, 0.14, 0.9)
            bar:SetPoint("TOPLEFT", 18, -cy); bar:SetSize(bw3, 8)
            local fill = f:CreateTexture(nil, "OVERLAY"); fill:SetColorTexture(0.95, 0.78, 0.40, 0.95)
            fill:SetPoint("TOPLEFT", bar, "TOPLEFT"); fill:SetSize(math.max(1, bw3 * (mine - prevAt) / math.max(1, nextAt - prevAt)), 8)
            cy = cy + 18
        end
        local blurbs = { "Where every Mentor starts.", "A mentee or two brought along.", "A steady record of guiding new Outlaws.",
            "Trials finished again and again.", "The guild's finest teachers." }
        local tw = w - 36
        for i, step in ipairs(M.LADDER) do
            local isCur = step[2] == curRank
            local reached = mine >= step[1]
            if isCur then
                local bg = f:CreateTexture(nil, "BACKGROUND", nil, 3); bg:SetColorTexture(0.95, 0.80, 0.50, 0.12)
                bg:SetPoint("TOPLEFT", 18, -cy); bg:SetSize(tw, 28)
            end
            local col = reached and GOLD or SOFT
            local ic = M.RankIconText and M:RankIconText(step[2], 18) or ""
            T(f, (isCur and "> " or "") .. ic .. (ic ~= "" and " " or "") .. step[2], 24, cy + 5, tw * 0.28, 14, col, "serifBold"):SetWordWrap(false)
            T(f, step[1] .. " points", 24 + tw * 0.28, cy + 6, tw * 0.16, 13, reached and IVORY or SOFT, "serif"):SetWordWrap(false)
            T(f, blurbs[i] or "", 24 + tw * 0.46, cy + 6, tw * 0.54 - 10, 13, SOFT, "italic"):SetWordWrap(false)
            cy = cy + 30
        end
        cy = cy + 4
        return done(f, y, cy)
    end

    local function ladderCard(y, w)
        local board = M:Board()
        local f, cy = card(8, y, w, "Mentor Ladder", "Points: a level your mentee gains, a session, a teach step, a graduation.")
        local VIEWS = { { "all", "All time" }, { "month", "This month" }, { "grads", "Graduates" } }
        local vx = -18
        for i = #VIEWS, 1, -1 do
            local v = VIEWS[i]
            local b = btn(f, v[2], 110, vx, 8, function() ui.view = v[1]; refresh() end, true, ui.view == v[1] and "gold" or nil)
            vx = vx - 114
        end
        if ui.view == "month" then table.sort(board, function(a, b) if a.month ~= b.month then return a.month > b.month end return a.name < b.name end)
        elseif ui.view == "grads" then table.sort(board, function(a, b) if (a.grads or 0) ~= (b.grads or 0) then return (a.grads or 0) > (b.grads or 0) end return a.points > b.points end) end
        if #board == 0 then
            T(f, "No Mentors have points yet.", 18, cy, nil, 13, SOFT, "italic"); cy = cy + 28
        else
            local tw = w - 36
            local cx = { 0, 44, tw * 0.34, tw * 0.58, tw * 0.74, tw * 0.88 }
            local hd = f:CreateTexture(nil, "ARTWORK"); hd:SetPoint("TOPLEFT", 18, -cy); hd:SetSize(tw, 30)
            if artOn() then hd:SetTexture(MEDIA .. "cr_head") else hd:SetColorTexture(0.12, 0.10, 0.06, 0.8) end
            for i, h in ipairs({ "#", "Mentor", "Rank", "Points", "This month", ui.view == "grads" and "Graduates" or "Mentees" }) do
                T(f, h, 18 + cx[i] + 12, cy + 5, nil, 15, GOLD, "serifBold")
            end
            cy = cy + 32
            for i, b in ipairs(board) do
                if i > 15 then break end
                local isMe = M.key(b.name) == M.key(UnitName("player"))
                if i % 2 == 0 then
                    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 3); bg:SetColorTexture(1, 1, 1, 0.04)
                    bg:SetPoint("TOPLEFT", 18, -cy); bg:SetSize(tw, 26)
                end
                local vals = { tostring(i), colored(b.name), b.rank, tostring(b.points), tostring(b.month), tostring(ui.view == "grads" and (b.grads or 0) or b.mentees) }
                for k, v in ipairs(vals) do
                    T(f, v, 18 + cx[k] + 12, cy + 4, (cx[k + 1] or tw) - cx[k] - 16, 13, (k == 4) and GOLD or (isMe and CREAM or IVORY), "serif"):SetWordWrap(false)
                end
                cy = cy + 26
            end
        end
        local ranks = {}
        for _, step in ipairs(M.LADDER) do ranks[#ranks + 1] = step[2] .. " " .. step[1] end
        cy = cy + 8
        T(f, "Ranks: " .. table.concat(ranks, "  \194\183  ") .. ". Mentor points also count toward Notoriety.", 18, cy, w - 36, 12, SOFT, "italic")
        cy = cy + 24
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Overview, right: the guild's mentorship at a glance, then the Mentors
    ------------------------------------------------------------------
    function glanceCard(x, y, w)
        local g = M:Glance()
        local f, cy = card(x, y, w, "Mentorship at a Glance")
        local stats = { { g.pairs, "active pairs" }, { g.unmentored, "Recruits without a Mentor" }, { g.grads, "graduated this month" } }
        local sw = math.floor((w - 36) / 3)
        for i, st in ipairs(stats) do
            local a1 = T(f, tostring(st[1]), 0, cy, sw, artOn() and 30 or 24, { 0.98, 0.82, 0.48 }, "serifBold", "CENTER"); a1:ClearAllPoints(); a1:SetPoint("TOP", f, "TOPLEFT", 18 + (i - 0.5) * sw, -cy)
            local a2 = T(f, st[2], 0, cy + 40, sw - 8, artOn() and 16 or 12, IVORY, "serif", "CENTER"); a2:ClearAllPoints(); a2:SetPoint("TOP", f, "TOPLEFT", 18 + (i - 0.5) * sw, -(cy + 40))
        end
        cy = cy + (artOn() and 72 or 58)
        if g.requests + g.apps > 0 then
            local b = btn(f, string.format("%d asking for a Mentor  \194\183  %d application%s  >", g.requests, g.apps, g.apps == 1 and "" or "s"), w - 36, 18, cy,
                function() ui.tab = "requests"; refresh() end, false, artOn() and "bar1" or "gold", artOn() and 36 or 28)
            if artOn() then
                local lb = b.GetFontString and b:GetFontString() or b.label or b.text
                if lb then local ic = b:CreateTexture(nil, "OVERLAY"); ic:SetTexture(MEDIA .. "mni_people"); ic:SetSize(22, 22); ic:SetPoint("RIGHT", lb, "LEFT", -8, 0) end
            end
            cy = cy + (artOn() and 42 or 36)
        end
        -- Officers: nudge the Recruits who are online and have no Mentor, one whisper a click.
        if GuildOS:IsOfficer() and #g.unmentoredOnline > 0 then
            ui.nudged = ui.nudged or {}
            local left = {}
            for _, nm in ipairs(g.unmentoredOnline) do if not ui.nudged[nm] then left[#left + 1] = nm end end
            if #left > 0 then
                local wb = btn(f, string.format("Whisper the next one (%d online without a Mentor)", #left), w - 36, 18, cy, function()
                    local nm = left[1]
                    ui.nudged[nm] = true
                    if SendChatMessage then
                        pcall(SendChatMessage, "Hey! New to the guild? You can ask for a Mentor: the Mentorship tab > Ask for a Mentor in OutlawOS. They'll help you level, find groups and learn the ropes.", "WHISPER", nil, nm)
                    end
                    GuildOS:Print("Whispered " .. nm .. " about Mentorship.")
                    refresh()
                end, false, artOn() and "bar2" or nil, artOn() and 34 or 26)
                if artOn() then
                    local lb = wb.GetFontString and wb:GetFontString() or wb.label or wb.text
                    if lb then local ic = wb:CreateTexture(nil, "OVERLAY"); ic:SetTexture(MEDIA .. "mni_chat"); ic:SetSize(20, 20); ic:SetPoint("RIGHT", lb, "LEFT", -8, 0) end
                end
                cy = cy + (artOn() and 40 or 34)
            end
        end
        -- Officers: match any member with a Mentor by hand, signed up or not.
        if GuildOS:IsOfficer() then
            local ab = btn(f, "Assign a mentee (they don't need to sign up)", w - 36, 18, cy, function() openAssign() end,
                false, artOn() and "bar2" or nil, artOn() and 34 or 26)
            if artOn() then
                local lb = ab.GetFontString and ab:GetFontString() or ab.label or ab.text
                if lb then local ic = ab:CreateTexture(nil, "OVERLAY"); ic:SetTexture(MEDIA .. "mni_people"); ic:SetSize(20, 20); ic:SetPoint("RIGHT", lb, "LEFT", -8, 0) end
            end
            cy = cy + (artOn() and 40 or 34)
        end
        return done(f, y, cy)
    end

    function mentorsCard(x, y, w)
        local list = M:Mentors()
        local f, cy = card(x, y, w, "Our Mentors", #list > 0 and "Online first. Ask one directly, or ask for a Mentor and one will take you on." or nil)
        if #list == 0 then
            T(f, "No Mentors yet. Apply on the left to be the first.", 18, cy, w - 36, 13, SOFT, "italic")
            return done(f, y, cy + 26)
        end
        for i, mt in ipairs(list) do
            if i > 8 then T(f, "+" .. (#list - 8) .. " more on the Ladder.", 18, cy, nil, 12, SOFT, "italic"); cy = cy + 22 break end
            local dot = f:CreateTexture(nil, "ARTWORK"); dot:SetSize(10, 10); dot:SetTexture(MEDIA .. "mb_online"); dot:SetPoint("TOPLEFT", 18, -(cy + 6))
            if not mt.online then dot:SetDesaturated(true); dot:SetAlpha(0.5) end
            T(f, colored(mt.name), 34, cy + 2, 200, 15, IVORY, "serifBold"):SetWordWrap(false)
            local pts = M:MentorPoints(mt.name)
            local rk = M:RankOf(pts)
            local sub2 = (classText(mt.name) or "") .. "  \194\183  " .. (M.RankIconText and M:RankIconText(rk, 14) .. " " or "") .. rk .. "  \194\183  " .. mt.mentees .. "/" .. M.MAX_MENTEES
                .. (mt.tags and ("  \194\183  " .. M.ListText(mt.tags, M.TAG_TEXT)) or "")
            local isOff = GuildOS:IsOfficer()
            T(f, sub2, 242, cy + 4, w - 242 - (isOff and 180 or 100), 12, SOFT, "serif"):SetWordWrap(false)
            if isOff then btn(f, "Assign", 70, -94, cy, function() openAssign(mt.name) end, true, nil, 24) end
            btn(f, "Ask", 70, -18, cy, function()
                if SendChatMessage then
                    pcall(SendChatMessage, "Hi! Would you be my Mentor? I've asked on the Mentorship tab in OutlawOS.", "WHISPER", nil, mt.name)
                end
                if not M:MyRequest() and not M:ActivePairOf(me()) then M:Request("Asked " .. mt.name .. " directly") end
                refresh()
            end, true, nil, 24)
            cy = cy + 30
            -- who this Mentor has right now, so anyone can see who is paired with whom
            local ments = M:MenteesOf(mt.name)
            if #ments > 0 then
                local parts = {}
                for _, pr in ipairs(ments) do
                    local mm = M:Member(pr.mentee)
                    local nm = (mm and mm.name) or pr.mentee
                    parts[#parts + 1] = colored(nm) .. (mm and (mm.online and " |cff66dd66online|r" or " |cff9a9a9aoffline|r") or "")
                        .. (tonumber(pr.at) and ("  |cff8f8a80since " .. date("%b %d", pr.at) .. "|r") or "")
                end
                T(f, "|cffb9ab8eMentoring:|r  " .. table.concat(parts, "   \194\183   "), 34, cy - 2, w - 52, 12, SOFT, "serif"):SetWordWrap(true)
                cy = cy + 12 + 14 * math.max(0, math.ceil(#ments / 3) - 1) + 8
            end
        end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Pairings (Dec 2026 mockup): who is paired with whom. Four stat tiles, a filter row, the pairs grouped
    -- under each Mentor, and the selected pair's details on the right. Art: Media/mp_*.tga, mni_pairs.
    ------------------------------------------------------------------
    local function classIcon(parent, cls, size)
        local t = parent:CreateTexture(nil, "ARTWORK"); t:SetSize(size, size)
        local co = cls and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
        if co then t:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles"); t:SetTexCoord(co[1], co[2], co[3], co[4])
        else t:SetTexture(MEDIA .. "mni_people") end
        return t
    end
    local function onlineDot(parent, on, size)
        local d = parent:CreateTexture(nil, "OVERLAY"); d:SetSize(size or 10, size or 10); d:SetTexture(MEDIA .. "mb_online")
        if not on then d:SetDesaturated(true); d:SetAlpha(0.45) end
        return d
    end
    local function daysText(ts)
        local d = math.floor((time() - (tonumber(ts) or time())) / 86400)
        return d <= 0 and "today" or d == 1 and "1 day" or (d .. " days")
    end
    local function offText(m)
        if not m then return "|cff9a9a9anot on roster|r" end
        if m.online then return "|cff66dd66Online|r" end
        local h = tonumber(m.hoursOff) or 0
        return "|cff9a9a9aOffline " .. (h < 1 and "<1h" or h < 48 and (h .. "h") or (math.floor(h / 24) .. "d")) .. "|r"
    end
    local QUIET = 7 * 86400

    -- Every pair in one list, with what the page needs worked out once.
    local function allPairs()
        local d = M:DB()
        local out = {}
        if not d then return out end
        for _, p in pairs(d.pairs) do
            if p.mentee and p.mentor then
                local last = M:LastActive(p)
                out[#out + 1] = { p = p, last = last, quiet = p.st == "active" and (time() - (last or 0)) >= QUIET,
                    mentorKey = M:MainOf(M:FullName(p.mentor)) }
            end
        end
        return out
    end

    local function endMenu(anchor, p)
        local mine = M.short(me()):lower()
        local isMentor = M.short(p.mentor):lower() == mine
        StaticPopupDialogs["OUTLAWOS_PAIR_END"] = {
            text = "%s", button1 = "Yes", button2 = CANCEL or "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
            OnAccept = function(_, data) local ok, why = M:EndPair(data.mentee, data.grad); if not ok and why then GuildOS:Print(why) end; refresh() end,
        }
        local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:SetSize(170, isMentor and 64 or 36)
        menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
        menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        menu:SetBackdropColor(0.04, 0.06, 0.10, 0.98); menu:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
        local function item(label, yy, grad)
            local b = CreateFrame("Button", nil, menu); b:SetSize(162, 26); b:SetPoint("TOPLEFT", 4, -yy)
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.6, 0.12); hl:SetAllPoints()
            local fs = b:CreateFontString(nil, "OVERLAY"); GuildOS:ApplyFont(fs, 13); fs:SetPoint("LEFT", 8, 0); fs:SetText(label)
            fs:SetTextColor(1, 0.92, 0.75)
            b:SetScript("OnClick", function()
                menu:Hide()
                local q = grad and ("Graduate " .. M:FullName(p.mentee) .. "? It ends the pairing as finished and earns the graduation points.")
                    or ("End the pairing of " .. M:FullName(p.mentor) .. " and " .. M:FullName(p.mentee) .. "?")
                StaticPopup_Show("OUTLAWOS_PAIR_END", q, nil, { mentee = p.mentee, grad = grad })
            end)
        end
        if isMentor then item("Graduate", 4, true); item("End pairing", 34, false) else item("End pairing", 4, false) end
        menu:EnableMouse(true); menu:Show()
        menu:SetScript("OnUpdate", function(self) if not self:IsMouseOver(20, -20, -20, 20) and not anchor:IsMouseOver() then self:Hide() end end)
    end

    local function statTile(x, y, w, h, icon, label, value, amber, onClick)
        local f
        if artOn() then local ok, o = pcall(cardFrame, child, 16); if ok then f = o end end
        if not f then
            f = CreateFrame("Frame", nil, child, "BackdropTemplate")
            f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.06, 0.11, 0.9); f:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
        end
        f:SetPoint("TOPLEFT", x, -y); f:SetSize(w, h)
        local gl = f:CreateTexture(nil, "BORDER"); gl:SetTexture(MEDIA .. "mp_glow"); gl:SetPoint("LEFT", 4, 0); gl:SetSize(h * 2, h - 8)
        local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetTexture(MEDIA .. icon); ic:SetSize(h - 20, h - 20); ic:SetPoint("LEFT", 18, 0)
        local col = amber and { 1, 0.72, 0.30 } or { 0.98, 0.86, 0.58 }
        local tx = h + 8
        local l = T(f, label, tx, math.floor(h * 0.16), w - tx - 10, 15, col, "serifBold", "CENTER"); l:ClearAllPoints()
        l:SetPoint("TOP", f, "TOPLEFT", tx + (w - tx - 10) / 2, -math.floor(h * 0.16)); l:SetWordWrap(false)
        local v = T(f, tostring(value), 0, 0, nil, 24, amber and col or IVORY, "serifBold", "CENTER"); v:ClearAllPoints()
        v:SetPoint("TOP", l, "BOTTOM", 0, -4)
        if onClick then
            f:EnableMouse(true); f:SetScript("OnMouseUp", onClick)
            local hl = f:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.6, 0.05); hl:SetPoint("TOPLEFT", 6, -6); hl:SetPoint("BOTTOMRIGHT", -6, 6)
        end
        return f
    end

    local function progressBar(parent, x, y, w, done2, total)
        local h = 16
        local tr = CreateFrame("Frame", nil, parent); tr:SetPoint("TOPLEFT", x, -y); tr:SetSize(w, h)
        skin3(tr, "mp_bar", h, "BACKGROUND", 1)
        local frac = total > 0 and math.min(1, done2 / total) or 0
        if frac > 0 then
            local fl = tr:CreateTexture(nil, "ARTWORK"); fl:SetTexture(MEDIA .. "mp_fill")
            fl:SetPoint("TOPLEFT", 4, -4); fl:SetSize(math.max(2, (w - 8) * frac), h - 8)
        end
        local fs = tr:CreateFontString(nil, "OVERLAY"); GuildOS:ApplyFont(fs, 10); fs:SetPoint("CENTER", 0, 0)
        fs:SetText(done2 .. " / " .. total .. " steps"); fs:SetTextColor(1, 0.97, 0.88); fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 1)
        return tr
    end

    local function pairDetails(x, y, w, sel)
        local f, cy = card(x, y, w, "Pair Details")
        if not sel then
            local sc = f:CreateTexture(nil, "ARTWORK"); sc:SetTexture(MEDIA .. "mp_scroll"); sc:SetSize(96, 96); sc:SetPoint("TOP", 0, -cy)
            local m1 = T(f, "No pairing selected.", 0, 0, w - 36, 14, GOLD, "italic", "CENTER"); m1:ClearAllPoints(); m1:SetPoint("TOP", sc, "BOTTOM", 0, -6)
            local m2 = T(f, "Pick a row on the left to see the pair's steps and sessions.", 0, 0, w - 40, 12, SOFT, "serif", "CENTER")
            m2:ClearAllPoints(); m2:SetPoint("TOP", m1, "BOTTOM", 0, -6)
            return done(f, y, cy + 170)
        end
        local p = sel.p
        local mentor, mentee = M:Member(p.mentor), M:Member(p.mentee)
        local half = math.floor((w - 36) / 2)
        local function portrait(name, m, cx)
            local ring = f:CreateTexture(nil, "OVERLAY"); ring:SetTexture(MEDIA .. "mp_ring"); ring:SetSize(76, 76); ring:SetPoint("TOP", f, "TOPLEFT", cx, -cy)
            local ic = classIcon(f, m and m.class, 58); ic:SetPoint("CENTER", ring, "CENTER")
            local dot = onlineDot(f, m and m.online, 12); dot:SetPoint("TOPRIGHT", ring, "TOPRIGHT", -6, -6)
            local n = T(f, colored(name), 0, 0, half, 14, IVORY, "serifBold", "CENTER"); n:ClearAllPoints(); n:SetPoint("TOP", ring, "BOTTOM", 0, -4)
            n:SetWordWrap(true); n:SetWidth(half)
        end
        portrait(p.mentor, mentor, 18 + math.floor(half / 2))
        portrait(p.mentee, mentee, 18 + half + math.floor(half / 2))
        local rg = f:CreateTexture(nil, "ARTWORK"); rg:SetTexture(MEDIA .. "mp_rings"); rg:SetSize(64, 32); rg:SetPoint("TOP", f, "TOP", 0, -(cy + 22))
        cy = cy + 76 + 46
        local st = p.st == "graduated" and "|cffffd36aGraduated|r" or p.st == "ended" and "|cff9a9a9aEnded|r" or "|cff66dd66Active|r"
        T(f, st .. "  \194\183  paired " .. date("%b %d", p.at or time()) .. " (" .. daysText(p.at) .. ")" .. (p.by and ("  \194\183  by " .. M.short(p.by)) or ""),
            18, cy, w - 36, 12, SOFT, "serif"); cy = cy + 30
        local lv, start = M:LevelOf(p.mentee), tonumber(p.startLevel)
        if lv and start then T(f, "Level " .. start .. " \226\134\146 " .. lv .. (lv > start and ("  |cff66dd66(+" .. (lv - start) .. ")|r") or ""), 18, cy, w - 36, 12, IVORY, "serif"); cy = cy + 20 end
        local req = M:DB() and M:DB().reqs and M:DB().reqs[M.short(p.mentee):lower()]
        T(f, "Notes:", 18, cy, nil, 14, GOLD, "serifBold"); cy = cy + 20
        local nt = T(f, (req and req.note and req.note ~= "") and req.note or "No note.", 18, cy, w - 36, 12, IVORY, "italic"); cy = cy + math.max(16, nt:GetStringHeight() or 16) + 10
        T(f, "Milestones:", 18, cy, nil, 14, GOLD, "serifBold"); cy = cy + 22
        local checks = M:Checks(p.mentee)
        for _, c in ipairs(M:Checklist()) do
            local on = checks[c.key] and checks[c.key].on
            local sq = f:CreateTexture(nil, "ARTWORK"); sq:SetSize(14, 14); sq:SetPoint("TOPLEFT", 20, -(cy + 1))
            sq:SetTexture(MEDIA .. (on and "cmp_square_on" or "cmp_square"))
            T(f, c.title or c.text, 40, cy, w - 60, 12, on and GREEN or IVORY, "serif"):SetWordWrap(false)
            cy = cy + 18
        end
        cy = cy + 8
        T(f, "Last Sessions:", 18, cy, nil, 14, GOLD, "serifBold"); cy = cy + 22
        local logs = M:LogsOf(p.mentee, p.mentor)
        if #logs == 0 then T(f, "No sessions logged yet.", 20, cy, nil, 12, { 1, 0.72, 0.30 }, "italic"); cy = cy + 18 end
        for i = 1, math.min(4, #logs) do
            local l = logs[i]
            T(f, (M.KIND_TEXT[l.kind] or "Session") .. "  |cff8f8a80- " .. ago(l.at) .. "|r", 20, cy, w - 40, 12, IVORY, "serif"):SetWordWrap(false)
            cy = cy + 18
        end
        return done(f, y, cy + 4)
    end

    local function pairsPage(y, width)
        ui.pst = ui.pst or "active"
        local list = allPairs()
        -- stats
        local mentors = M:Mentors()
        local free, active, quiet, grads = 0, 0, 0, 0
        for _, mt in ipairs(mentors) do if (mt.mentees or 0) < M.MAX_MENTEES then free = free + 1 end end
        local monthStart = time({ year = tonumber(date("%Y")), month = tonumber(date("%m")), day = 1, hour = 0 })
        for _, r in ipairs(list) do
            if r.p.st == "active" then active = active + 1; if r.quiet then quiet = quiet + 1 end end
            if r.p.st == "graduated" and (tonumber(r.p.endedAt) or 0) >= monthStart then grads = grads + 1 end
        end
        local gap, th = 10, 78
        local tw = math.floor((width - gap * 3) / 4)
        statTile(8, y, tw, th, "mp_ic_pairs", "Active Pairs", active, false, function() ui.pst = "active"; ui.pquiet = false; ui.pfree = false; refresh() end)
        statTile(8 + (tw + gap), y, tw, th, "mp_ic_free", ui.pfree and "Free Slots (showing)" or "Mentors with a Free Slot", free, false,
            function() ui.pfree = not ui.pfree; ui.pst = "active"; ui.pquiet = false; ui.psel = nil; refresh() end)
        statTile(8 + (tw + gap) * 2, y, tw, th, "mp_ic_quiet", "Quiet for 7+ Days", quiet, quiet > 0, function() ui.pst = "active"; ui.pquiet = true; ui.pfree = false; refresh() end)
        statTile(8 + (tw + gap) * 3, y, tw, th, "mp_ic_grad", "Graduated this Month", grads, false, function() ui.pst = "graduated"; ui.pquiet = false; ui.pfree = false; refresh() end)
        y = y + th + 12

        -- filter
        local mentorNames, seenM = {}, {}
        local rows = {}
        local q = (ui.pq or ""):lower()
        for _, r in ipairs(list) do
            local keep = r.p.st == ui.pst
            if keep and ui.pquiet then keep = r.quiet end
            if keep and ui.pmentor then keep = r.mentorKey:lower() == ui.pmentor:lower() end
            if keep and q ~= "" then keep = M:FullName(r.p.mentee):lower():find(q, 1, true) or M:FullName(r.p.mentor):lower():find(q, 1, true) end
            if keep then rows[#rows + 1] = r end
            if not seenM[r.mentorKey:lower()] then seenM[r.mentorKey:lower()] = true; mentorNames[#mentorNames + 1] = r.mentorKey end
        end
        table.sort(mentorNames)

        local rw = math.max(300, math.floor(width * 0.24))
        local mw = width - rw - 12
        local f, cy = card(8, y, mw, nil)
        cy = 16
        local bx = 18
        for _, s in ipairs({ { "active", "Active" }, { "graduated", "Graduated" }, { "ended", "Ended" } }) do
            btn(f, s[2], 104, bx, cy, function() ui.pst = s[1]; ui.psel = nil; if s[1] ~= "active" then ui.pfree = false end; refresh() end, false, ui.pst == s[1] and "gold" or nil, 30)
            bx = bx + 108
        end
        bx = bx + 10
        local mb = btn(f, "Mentor: " .. (ui.pmentor or "All"), 190, bx, cy, function()
            local nextN
            if not ui.pmentor then nextN = mentorNames[1] else
                for i, n in ipairs(mentorNames) do if n:lower() == ui.pmentor:lower() then nextN = mentorNames[i + 1] end end
            end
            ui.pmentor = nextN; refresh()
        end, false, nil, 30)
        mb:SetScript("OnMouseUp", function(_, b) if b == "RightButton" then ui.pmentor = nil; refresh() end end)
        mb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        bx = bx + 200
        local tg = btn(f, "Needs a check-in", 170, bx, cy, function() ui.pquiet = not ui.pquiet; refresh() end, false, ui.pquiet and "gold" or nil, 30)
        bx = bx + 180
        local sw = math.max(140, mw - bx - 20)
        local sb = box(f, sw, bx, cy, "Search names...")
        sb:SetText(ui.pq or "")
        local function applySearch() local t2 = strtrim(sb:GetText() or ""); if t2 ~= (ui.pq or "") then ui.pq = t2; refresh() end end
        sb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); applySearch() end)
        sb:HookScript("OnEditFocusLost", function() C_Timer.After(0.25, applySearch) end)
        if GuildOS.EKO and GuildOS.EKO.AttachNameSuggest then
            pcall(GuildOS.EKO.AttachNameSuggest, sb, function()
                local out, seen = {}, {}
                for _, r in ipairs(list) do
                    for _, n in ipairs({ M:FullName(r.p.mentee), M:FullName(r.p.mentor) }) do
                        if not seen[n:lower()] then seen[n:lower()] = true; out[#out + 1] = { name = n, main = n } end
                    end
                end
                return out
            end)
        end
        cy = cy + 46

        -- columns: what fits
        local BTN_W = 312
        local nameW = math.max(150, math.floor(mw * 0.19))
        local stW, pairedW, progW = 110, 150, 160
        local free2 = mw - 18 - 44 - nameW - BTN_W - 20
        local showSt = free2 >= stW; if showSt then free2 = free2 - stW end
        local showPaired = free2 >= pairedW; if showPaired then free2 = free2 - pairedW end
        local showProg = free2 >= progW + 120; if showProg then free2 = free2 - progW end
        local lastW = free2 >= 120 and free2 or 0

        -- groups by Mentor
        local groups, order = {}, {}
        for _, r in ipairs(rows) do
            local k = r.mentorKey:lower()
            if not groups[k] then groups[k] = { name = r.mentorKey, list = {} }; order[#order + 1] = k end
            table.insert(groups[k].list, r)
        end
        local mentorInfo = {}
        for _, mt in ipairs(mentors) do mentorInfo[M:MainOf(mt.name):lower()] = mt end
        -- Free-slot view: every Mentor with room, those with no mentee yet included, and nobody who is full
        if ui.pfree then
            local keep = {}
            for k2, mt in pairs(mentorInfo) do
                if (mt.mentees or 0) < M.MAX_MENTEES and (not ui.pmentor or k2 == ui.pmentor:lower())
                    and (q == "" or mt.name:lower():find(q, 1, true)) then
                    keep[#keep + 1] = k2
                    if not groups[k2] then groups[k2] = { name = mt.name, list = {} } end
                end
            end
            order = keep
        end
        table.sort(order, function(a, b)
            local A, B = mentorInfo[a], mentorInfo[b]
            if (A and A.online) ~= (B and B.online) then return (A and A.online) and true or false end
            return a < b
        end)
        local selRec
        local total = #M:Checklist()
        if #order == 0 then
            local sc = f:CreateTexture(nil, "ARTWORK"); sc:SetTexture(MEDIA .. "mp_scroll"); sc:SetSize(110, 110); sc:SetPoint("TOP", 0, -(cy + 10))
            local msg = ui.pfree and "Every Mentor is full right now."
                or (ui.pst == "active" and not ui.pquiet and q == "" and not ui.pmentor) and "No pairings yet - ask a Mentor or assign one."
                or "No pairings match these filters."
            local m1 = T(f, msg, 0, 0, mw - 40, 16, GOLD, "italic", "CENTER"); m1:ClearAllPoints(); m1:SetPoint("TOP", sc, "BOTTOM", 0, -8)
            cy = cy + 170
        end
        local isOff = GuildOS:IsOfficer()
        local mine = M.short(me()):lower()
        for gi, k in ipairs(order) do
            local g = groups[k]
            local info = mentorInfo[k]
            local mm = M:Member(g.name)
            -- Mentor header
            local hb = f:CreateTexture(nil, "BACKGROUND", nil, 2); hb:SetTexture(WHITE); hb:SetVertexColor(0.98, 0.80, 0.42, 0.06)
            hb:SetPoint("TOPLEFT", 12, -(cy - 4)); hb:SetPoint("TOPRIGHT", -12, -(cy - 4)); hb:SetHeight(40)
            local pts = M:MentorPoints(g.name)
            local rk = M:RankOf(pts)
            local em = f:CreateTexture(nil, "ARTWORK"); em:SetSize(34, 34); em:SetPoint("TOPLEFT", 16, -(cy - 2))
            em:SetTexture((M.RANK_ICON and M.RANK_ICON[rk]) or (MEDIA .. "mentor_emblem"))
            local hn = T(f, colored(g.name), 58, cy + 4, nil, 19, IVORY, "serifBold")
            local hd = onlineDot(f, (info and info.online) or (mm and mm.online), 10); hd:SetPoint("LEFT", hn, "RIGHT", 8, 0)
            local cnt = info and info.mentees or #M:MenteesOf(g.name)
            local rt = T(f, "|cffffd36a" .. rk .. "|r     " .. cnt .. " / " .. M.MAX_MENTEES, 0, 0, nil, 14, IVORY, "serif")
            rt:ClearAllPoints(); rt:SetPoint("LEFT", hn, "RIGHT", 30, 0)
            if isOff and info then
                local ab = btn(f, "Assign", 80, 0, 0, function() openAssign(info.name) end, false, nil, 26)
                ab:ClearAllPoints(); ab:SetPoint("LEFT", rt, "RIGHT", 20, 0)
            end
            cy = cy + 44
            if #g.list == 0 then
                T(f, "No mentees yet." .. ((isOff and info) and "  Use Assign to give them one." or ""), 76, cy + 4, mw - 120, 13, SOFT, "italic")
                cy = cy + 30
            end
            for _, r in ipairs(g.list) do
                local p = r.p
                local m = M:Member(p.mentee)
                local isSel = ui.psel and ui.psel == M.short(p.mentee):lower()
                if isSel then selRec = r end
                local row = CreateFrame("Button", nil, f); row:SetPoint("TOPLEFT", 12, -(cy - 3)); row:SetPoint("TOPRIGHT", -12, -(cy - 3)); row:SetHeight(40)
                local rb = row:CreateTexture(nil, "BACKGROUND"); rb:SetAllPoints(); rb:SetTexture(WHITE)
                rb:SetVertexColor(0.98, 0.80, 0.42, isSel and 0.12 or 0.025)
                local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.6, 0.06); hl:SetAllPoints()
                row:SetScript("OnClick", function() ui.psel = M.short(p.mentee):lower(); refresh() end)
                local tree = f:CreateTexture(nil, "ARTWORK"); tree:SetTexture(WHITE); tree:SetVertexColor(0.72, 0.55, 0.25, 0.6)
                tree:SetSize(1, 40); tree:SetPoint("TOPLEFT", 32, -(cy - 3))
                local ci = classIcon(f, m and m.class, 24); ci:SetPoint("TOPLEFT", 44, -(cy + 4))
                local x = 76
                T(f, colored(p.mentee), x, cy + 1, nameW, 14, IVORY, "serifBold"):SetWordWrap(false)
                T(f, "Lv " .. tostring(m and m.level or "?") .. ((m and m.rank) and ("  \194\183  " .. m.rank) or ""), x, cy + 19, nameW, 11, SOFT, "serif"):SetWordWrap(false)
                x = x + nameW
                if showSt then
                    local dd = onlineDot(f, m and m.online, 10); dd:SetPoint("TOPLEFT", x, -(cy + 11))
                    T(f, offText(m), x + 16, cy + 8, stW - 16, 12, IVORY, "serif")
                    x = x + stW
                end
                if showPaired then
                    T(f, "Paired " .. date("%b %d", p.at or time()), x, cy + 1, pairedW, 12, IVORY, "serif")
                    T(f, p.st == "active" and daysText(p.at) or ((p.st == "graduated" and "graduated " or "ended ") .. date("%b %d", p.endedAt or time())), x, cy + 19, pairedW, 11, SOFT, "serif")
                    x = x + pairedW
                end
                if showProg then
                    progressBar(f, x, cy + 10, progW - 14, M:CheckedCount(p.mentee), total)
                    x = x + progW
                end
                if lastW > 0 then
                    local lg = M:LogsOf(p.mentee, p.mentor)[1]
                    if lg then
                        T(f, "Last: " .. (M.KIND_TEXT[lg.kind] or "Session"), x, cy + 1, lastW, 12, IVORY, "serif"):SetWordWrap(false)
                        T(f, ago(lg.at), x, cy + 19, lastW, 11, r.quiet and { 1, 0.72, 0.30 } or SOFT, "serif"):SetWordWrap(false)
                    else
                        T(f, "No session yet", x, cy + 8, lastW, 12, { 1, 0.72, 0.30 }, "italic")
                    end
                end
                if p.st == "graduated" then
                    local lr = f:CreateTexture(nil, "OVERLAY"); lr:SetTexture(MEDIA .. "mp_ic_grad"); lr:SetSize(36, 36); lr:SetPoint("TOPRIGHT", -(BTN_W + 4), -(cy))
                end
                -- buttons, right to left
                local rx = -18
                local canEnd = p.st == "active" and (isOff or M.short(p.mentor):lower() == mine or M.short(p.mentee):lower() == mine)
                if canEnd then
                    local eb = btn(f, "End / Graduate", 124, rx, cy + 5, nil, true, nil, 28)
                    eb:SetScript("OnClick", function(self) endMenu(self, p) end)
                elseif p.st ~= "active" then
                    btn(f, "View", 124, rx, cy + 5, function() ui.psel = M.short(p.mentee):lower(); refresh() end, true, nil, 28)
                end
                rx = rx - 128
                btn(f, "Whisper", 80, rx, cy + 5, function() whisper(M:FullName(p.mentee)) end, true, nil, 28)
                rx = rx - 84
                if p.st == "active" and M.short(p.mentor):lower() == mine then
                    btn(f, "Log session", 100, rx, cy + 5, function() ui.tab = "teach"; ui.sel = p.mentee; refresh() end, true, nil, 28)
                end
                cy = cy + 44
            end
            if gi < #order then rule(f, cy + 2, 16); cy = cy + 14 end
        end
        local mainBottom = done(f, y, cy + 4)

        if ui.psel and not selRec then ui.psel = nil end
        local ry = pairDetails(8 + mw + 12, y, rw, selRec)
        y = math.max(mainBottom, ry)
        if isOff then
            local ab = btn(child, "Assign a mentee (they don't need to sign up)", math.min(520, width - 40), 0, y + 4, function() openAssign() end, false, artOn() and "bar1" or "gold", artOn() and 40 or 30)
            ab:ClearAllPoints(); ab:SetPoint("TOP", child, "TOP", 0, -(y + 4))
            y = y + 54
        end
        return y
    end

    ------------------------------------------------------------------
    local function footer(y, width)
        local f
        if artOn() then
            local ok, o = pcall(GuildOS.Art.Ornate, child, 14)
            if ok then f = o end
        end
        if not f then f = CreateFrame("Frame", nil, child) end
        f:SetSize(math.min(460, width - 40), 38); f:SetPoint("TOP", child, "TOP", 0, -y)
        TC(f, "Free by choice, bound by bond.", 8, 420, 15, GOLD, "italic")
        return y + 50
    end

    refresh = function()
        if typingIn(panel) then return end
        for _, c in pairs({ child:GetChildren() }) do c:Hide(); c:SetParent(nil) end
        for _, r in pairs({ child:GetRegions() }) do r:Hide() end
        local width = math.max(600, (child:GetWidth() or 0) > 1 and child:GetWidth() or 1000) - 16
        local y = header(width)
        y = tabs(y, #M:OpenRequests() + #M:OpenApplications())
        if ui.tab == "requests" then
            y = appsCard(8, y, width, nil)
            y = requestsCard(8, y, width, nil)
        elseif ui.tab == "pairs" then
            local ok, r = pcall(pairsPage, y, width)
            if ok then y = r else GuildOS:Print("OutlawOS Pairings: " .. tostring(r)) end
        elseif ui.tab == "teach" then
            y = teachCard(y, width)
        elseif ui.tab == "ladder" then
            local ok, r = false, nil
            if artOn() then
                ok, r = pcall(ladderArt, y, width)
                if not ok then GuildOS:Print("OutlawOS Ladder (art): " .. tostring(r)) end
            end
            if ok then y = r else
                y = earnCard(y, width)
                y = ranksCard(y, width)
                y = ladderCard(y, width)
            end
        else
            local gap = 12
            local lw = math.floor((width - gap) * 0.385)
            local rw = width - gap - lw
            local ly = statusCard(8, y, lw)
            local ry = glanceCard(8 + lw + gap, y, rw)
            ry = mentorsCard(8 + lw + gap, ry, rw)
            ry = activityCard(ry, rw, 8 + lw + gap, ly)
            y = math.max(ly, ry)
        end
        child:SetHeight(y + 12)
    end

    M.onChange["tab"] = function() if panel:IsShown() then refresh() end end
    panel:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    return refresh
end
