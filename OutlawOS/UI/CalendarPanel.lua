----------------------------------------------------------------------
-- Guild OS - Calendar sub-panel (month grid)
-- Embedded as the first sub-tab of the Guild hub. Month view with event
-- markers; click a day to RSVP to its events. Officers get a "New Event"
-- button plus per-event Edit / Delete, all driven through a shared editor
-- popup (title, date, time, size, description).
-- Backed by GuildOS.Calendar (synced "event" domain).
-- Time basis: the client's date()/time() used consistently (assumes the guild
-- shares one timezone, which is the normal case).
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local function CAL() return GuildOS.Calendar end

local WEEKDAYS = { L["Sun"], L["Mon"], L["Tue"], L["Wed"], L["Thu"], L["Fri"], L["Sat"] }
local ROLES    = { "TANK", "HEALER", "DPS" }
local SIZES    = GuildOS.Client.raidSizes   -- the game's: 10/25/40 on TBC, 10/20/40 on Forever (#92)
local DEFAULT_SIZE = GuildOS.Client.defaultRaidSize

local COLS, ROWS = 7, 6
local CELL_H  = 44
-- The Guild tab's grid (#371): flush with the sub-tab bar's left edge, the first line GAP under the
-- sub-panel's top, the grid ending GAP short of its right edge.
local GAP     = UI.GAP
local NAV_Y   = -GAP
local WD_Y    = NAV_Y - 22 - GAP   -- under the 22px month buttons
local GRID_Y  = WD_Y - 16
local GRID_X  = 0

-- Secondary bits of a line drawn in one string (a size, "(repeats)", a guild): the token's colour,
-- so a palette the style re-points carries them too (#371).
local function tint(text, c) return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, text) end

-- Times are shown in the player's own clock. When the realm's clock differs, the realm time sits
-- beside it ("20:00 (server 17:00)") so a guild spread over time zones reads one event the same way (#27).
local function serverOffsetMinutes()
    if not GetGameTime then return 0 end
    local sh, sm = GetGameTime()
    local lt = date("*t", GetServerTime())
    local diff = (sh * 60 + sm) - (lt.hour * 60 + lt.min)
    if diff > 720 then diff = diff - 1440 elseif diff < -720 then diff = diff + 1440 end
    return math.floor(diff / 30 + 0.5) * 30
end

local function timeWithServer(ts)
    local mine = date("%H:%M", ts)
    local off = serverOffsetMinutes()
    if off == 0 then return mine end
    local t = date("*t", ts)
    local mins = (t.hour * 60 + t.min + off) % 1440
    return string.format("%s (%s %02d:%02d)", mine, L["server"], math.floor(mins / 60), mins % 60)
end

-- Date helpers (noon avoids DST edge issues).
local function noon(y, m, d) return time({ year = y, month = m, day = d, hour = 12 }) end
local function daysInMonth(y, m) return date("*t", noon(y, m + 1, 0)).day end
local function firstWeekday(y, m) return date("*t", noon(y, m, 1)).wday end   -- 1=Sun..7=Sat
local function dayKey(y, m, d) return y * 10000 + m * 100 + d end
local function keyOfTs(ts) local t = date("*t", ts); return dayKey(t.year, t.month, t.day) end
-- An event with a length that reaches past its first day shows on every day it covers. The first day holds the
-- event itself; each later day holds a stand-in that reads as the event and says it continues.
local function bucketEvent(byDay, e)
    local days = CAL().DaysCovered(e)
    if #days == 0 then
        local k = keyOfTs(e.when)
        byDay[k] = byDay[k] or {}; byDay[k][#byDay[k] + 1] = e
        return
    end
    for i, d in ipairs(days) do
        local k = dayKey(d.year, d.month, d.day)
        byDay[k] = byDay[k] or {}
        byDay[k][#byDay[k] + 1] = (i == 1) and e or setmetatable({ _cont = true }, { __index = e })
    end
end
local function roleLabel(r)
    if r == "TANK" then return L["Tank"] end
    if r == "HEALER" then return L["Healer"] end
    return L["DPS"]
end

-- Per-category accent colour for grid markers, header tags, and picker pills.
-- Tokens mirror Calendar.KINDS; unknown/legacy kinds fall back to RAID.
local KIND_COLOR = {
    RAID    = { r = 0.86, g = 0.34, b = 0.34 },
    DUNGEON = { r = 0.92, g = 0.66, b = 0.30 },
    PVP     = { r = 0.74, g = 0.48, b = 0.92 },
    FARM    = { r = 0.46, g = 0.78, b = 0.48 },
    SOCIAL  = { r = 0.40, g = 0.68, b = 0.92 },
    OTHER   = { r = 0.70, g = 0.72, b = 0.78 },
}
local function kindColor(k) return KIND_COLOR[k] or KIND_COLOR.RAID end
local function kindLabel(k) return (CAL() and CAL().KindLabel and CAL():KindLabel(k)) or k end

----------------------------------------------------------------------
-- Event editor popup (shared by create + edit).
-- A single lazily-built dialog. :Open(dayKey, event) fills it: pass an
-- event to edit it, or just a dayKey to create a new one on that day.
----------------------------------------------------------------------
local function parseDate(s)
    local y, m, d = tostring(s or ""):match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or not m or not d or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    return y, m, d
end

local function parseTime(s)
    local hh, mm = tostring(s or ""):match("^(%d%d?):(%d%d)$")
    hh, mm = tonumber(hh), tonumber(mm)
    if not hh or not mm or hh > 23 or mm > 59 then return nil end
    return hh, mm
end

-- The colours an event may take (its Color), in the order the editor's swatches show them.
local PALETTE = {
    { key = "RED",    r = 0.86, g = 0.34, b = 0.34 },
    { key = "ORANGE", r = 0.92, g = 0.56, b = 0.22 },
    { key = "GOLD",   r = 0.95, g = 0.85, b = 0.40 },
    { key = "GREEN",  r = 0.46, g = 0.78, b = 0.48 },
    { key = "BLUE",   r = 0.40, g = 0.68, b = 0.92 },
    { key = "PURPLE", r = 0.74, g = 0.48, b = 0.92 },
}
local PALETTE_BY_KEY = {}
for _, p in ipairs(PALETTE) do PALETTE_BY_KEY[p.key] = p end

-- The colour an event is drawn in: its own pick, else its kind's.
local function eventColor(e)
    return (e.color and PALETTE_BY_KEY[e.color]) or kindColor(e.kind)
end

local editor   -- lazily-built singleton
-- Set while the Alliance Events tab opens a new event, so its share box starts ticked.
local allyEditorDefault = false

-- The cycle buttons' rows. An event's value that is not one of them (one set from another client)
-- joins the row as "Custom", so it reads true and survives a save.
local CLOSE_OPTIONS = {   -- sign-ups close this many seconds before the start; nil stays open
    { lead = nil,   label = L["Stay open"] },
    { lead = 3600,  label = L["Close 1 hr before"] },
    { lead = 86400, label = L["Close 1 day before"] },
    { lead = 0,     label = L["Close at start"] },
}
local REMIND_OPTIONS = {  -- the reminder a member gets when signed up, seconds before the start
    { lead = nil,   label = L["No reminder"] },
    { lead = 900,   label = L["15 min before"] },
    { lead = 3600,  label = L["1 hour before"] },
    { lead = 86400, label = L["1 day before"] },
}
local function optionsWith(opts, value)
    local list, idx = {}, nil
    for i, o in ipairs(opts) do
        list[i] = o
        if o.lead == value then idx = i end
    end
    if not idx then
        list[#list + 1] = { lead = value, label = L["Custom"] }
        idx = #list
    end
    return list, idx
end

-- The Outlaw look for the event editor (the New Event mockup): a 960x640 window with the emblem and
-- "OutlawOS | New Event", two framed columns, dark gold-edged fields, gold-lit choices, role tiles with
-- +/- steppers, a parchment preview and the gold Create. Only the look and the places change: every
-- widget is the plain editor's own, so saving, templates and the rest work as they always did.
local evHooked
local function artifyEditor(f, R)
    local Art = GuildOS.Art
    local CREAM, GOLD, HEAD, TAN = { 0.98, 0.94, 0.85 }, { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }, { 0.92, 0.84, 0.68 }
    local INK, EDGE = { 0.22, 0.14, 0.06 }, { 0.80, 0.62, 0.30 }
    f:SetSize(960, 640)
    f.__evArt = true
    pcall(function() f:SetBackdropColor(0, 0, 0, 0); f:SetBackdropBorderColor(0, 0, 0, 0) end)
    local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
    solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
    Art.Panel(f)

    local function at(w, x, y, wd, h)
        if not w then return end
        w:ClearAllPoints(); w:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        if wd then w:SetWidth(wd) end
        if h then w:SetHeight(h) end
    end
    local function shade(fs, col)
        fs:SetTextColor(col[1], col[2], col[3])
        if col ~= INK then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) else fs:SetShadowOffset(0, 0) end
    end
    local function lab(fs, x, y)
        if not fs then return end
        Art.SetSerif(fs, 15, "", "serif"); shade(fs, TAN); at(fs, x, y)
    end
    -- Four gold lines round a region, on `host`.
    local function edges(host, ref, col, a, layer, sub)
        local out = {}
        for i, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = host:CreateTexture(nil, layer or "BORDER", nil, sub or 0); t:SetColorTexture(col[1], col[2], col[3], a)
            t:SetPoint(e[1], ref, e[1]); t:SetPoint(e[2], ref, e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
            out[i] = t
        end
        return out
    end
    -- A dark field with a gold edge, painted on the widget itself so it dims with it.
    local function well(w, fixedH)
        pcall(function() w:SetBackdropColor(0, 0, 0, 0); w:SetBackdropBorderColor(0, 0, 0, 0) end)
        for _, r in ipairs({ w:GetRegions() }) do
            if r.GetObjectType and r:GetObjectType() == "Texture" then r:Hide() end
        end
        local bg = w:CreateTexture(nil, "BACKGROUND", nil, 2); bg:SetColorTexture(0.010, 0.014, 0.022, 0.97)
        bg:SetPoint("TOPLEFT"); bg:SetPoint("TOPRIGHT")
        if fixedH then bg:SetHeight(fixedH) else bg:SetPoint("BOTTOMLEFT"); bg:SetPoint("BOTTOMRIGHT") end
        local top = w:CreateTexture(nil, "BACKGROUND", nil, 3); top:SetColorTexture(0, 0, 0, 0.55)
        top:SetPoint("TOPLEFT", bg, "TOPLEFT", 1, -1); top:SetPoint("TOPRIGHT", bg, "TOPRIGHT", -1, -1); top:SetHeight(3)
        local ed = edges(w, bg, EDGE, 0.85, "BACKGROUND", 4)
        local function lit(on)
            for _, t in ipairs(ed) do
                if on then t:SetColorTexture(1, 0.86, 0.48, 1) else t:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.85) end
            end
        end
        if w.HookScript and w.HasFocus then
            w:HookScript("OnEditFocusGained", function(self) pcall(function() self:SetBackdropBorderColor(0, 0, 0, 0) end); lit(true) end)
            w:HookScript("OnEditFocusLost", function(self) pcall(function() self:SetBackdropBorderColor(0, 0, 0, 0) end); lit(false) end)
            Art.SetSerif(w, 16, "", "serif"); w:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
            w:SetTextInsets(10, 8, fixedH and 8 or 0, fixedH and 4 or 0)
        end
        return bg
    end
    local function field(box, x, y, wd, h, fixedH, center)
        if not box then return end
        at(box, x, y, wd, h)
        well(box, fixedH)
        if center then box:SetJustifyH("CENTER"); box:SetTextInsets(2, 2, 0, 0) end
        if box.__lbl then lab(box.__lbl, x, y + 21) end
    end

    -- Buttons: dark faces, the chosen one gold. One hook for every editor button.
    if not evHooked then
        evHooked = true
        hooksecurefunc(UI, "SetSelected", function(_, b, on)
            if b and b.__evFace then
                Art.Face(b, on and b.__evFace[2] or b.__evFace[1], b.__evSize)
                if b.label then Art.SetSerif(b.label, b.__evSize, "", b.__evKind or "serif") end
            end
        end)
        pcall(hooksecurefunc, UI, "_ButtonState", function(_, b, state)
            if b and b.__evFace and b.label then
                local dim = state == "disabled"
                b.label:SetTextColor(dim and 0.5 or 0.98, dim and 0.47 or 0.94, dim and 0.42 or 0.85)
                if b.artFace then b.artFace:SetAlpha(dim and 0.45 or 1) end
            end
        end)
    end
    local function face(b, size, off, on, kind)
        if not b then return end
        b.__evFace = { off or "ld_btn_dark", on or "ld_btn_gold" }
        b.__evSize, b.__evKind = size or 15, kind
        Art.Face(b, b.__evFace[1], b.__evSize)
        if b.label then Art.SetSerif(b.label, b.__evSize, "", kind or "serif") end
    end

    -- Two framed columns, drawn on the window under every widget.
    local function column(x1, y1, x2, y2)
        local bg = f:CreateTexture(nil, "BORDER", nil, 1); bg:SetColorTexture(0.015, 0.022, 0.036, 0.72)
        bg:SetPoint("TOPLEFT", f, "TOPLEFT", x1, y1); bg:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", x2, y2)
        edges(f, bg, EDGE, 0.80, "BORDER", 2)
        local inner = f:CreateTexture(nil, "BORDER", nil, 1); inner:SetPoint("TOPLEFT", bg, "TOPLEFT", 4, -4); inner:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -4, 4); inner:SetColorTexture(0, 0, 0, 0)
        edges(f, inner, EDGE, 0.30, "BORDER", 2)
        for _, c in ipairs({ { "tv_fr_tl", "TOPLEFT", -3, 3 }, { "tv_fr_tr", "TOPRIGHT", 3, 3 }, { "tv_fr_bl", "BOTTOMLEFT", -3, -3 }, { "tv_fr_br", "BOTTOMRIGHT", 3, -3 } }) do
            local t = f:CreateTexture(nil, "ARTWORK", nil, 2); t:SetTexture(Art.Tex(c[1])); t:SetSize(30, 30)
            t:SetPoint(c[2], bg, c[2], c[3], c[4])
        end
    end
    column(24, -62, 522, -544)
    column(530, -62, 938, -544)

    -- Header: the emblem, "OutlawOS | New Event", the round close.
    local em = f:CreateTexture(nil, "OVERLAY", nil, 5); em:SetTexture(Art.Tex("rp_emblem")); em:SetSize(104, 104); em:SetPoint("TOPLEFT", -12, 14)
    local brand = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(brand, 30, "", "serifBold"); shade(brand, GOLD)
    brand:SetPoint("TOPLEFT", 120, -16); brand:SetText("OutlawOS")
    local bar = f:CreateTexture(nil, "ARTWORK"); bar:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.9); bar:SetSize(2, 28); bar:SetPoint("LEFT", brand, "RIGHT", 14, 0)
    R.titleFS:ClearAllPoints(); R.titleFS:SetPoint("LEFT", bar, "RIGHT", 14, 0)
    Art.SetSerif(R.titleFS, 28, "", "serif"); shade(R.titleFS, HEAD)
    if R.close then R.close:Hide() end
    local x = CreateFrame("Button", nil, f); x:SetSize(44, 44); x:SetPoint("TOPRIGHT", -12, -8)
    local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
    local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
    x:SetScript("OnClick", function() f:Hide() end)

    ------------------------------------------------------------------ left column
    field(R.dateBox, 116, -98, 146, 31)
    field(R.timeBox, 279, -98, 110, 31)
    lab(R.sizeLbl, 407, -77)
    -- Size: a field showing the size, with an up/down spinner beside it. A click on the field still cycles.
    local sb = R.sizeBtn
    at(sb, 407, -98, 50, 31)
    well(sb)
    if sb.label then
        Art.SetSerif(sb.label, 16, "", "serif"); shade(sb.label, CREAM)
        sb.label:ClearAllPoints(); sb.label:SetPoint("LEFT", 10, 0)
    end
    local function stepSize(dir)
        local sizes = CAL().SizesFor(f.kind, SIZES)
        local idx = 1
        for i, v in ipairs(sizes) do if v == sb.sizeVal then idx = i break end end
        sb.sizeVal = sizes[((idx - 1 + dir) % #sizes) + 1]
        if sb.label then sb.label:SetText(CAL().SizeText(sb.sizeVal)) end
        if R.preview then R.preview() end
    end
    local spin = CreateFrame("Frame", nil, f); spin:SetSize(20, 31); spin:SetPoint("LEFT", sb, "RIGHT", 2, 0)
    local st = spin:CreateTexture(nil, "ARTWORK"); st:SetAllPoints(); st:SetTexture(Art.Tex("ev_spin"))
    for i, dir in ipairs({ 1, -1 }) do
        local h = CreateFrame("Button", nil, spin); h:SetSize(20, 15); h:SetPoint(i == 1 and "TOP" or "BOTTOM")
        local hl = h:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.6, 0.15); hl:SetPoint("TOPLEFT", 3, -2); hl:SetPoint("BOTTOMRIGHT", -3, 2)
        h:SetScript("OnClick", function() stepSize(dir) end)
    end

    lab(R.kindLbl, 46, -137)
    local PILLS = { { 46, 73 }, { 127, 87 }, { 222, 52 }, { 282, 65 }, { 354, 72 }, { 434, 70 } }
    for i, p in ipairs(R.kindPills or {}) do
        local pos = PILLS[i] or { 46 + (i - 1) * 78, 72 }
        face(p, 15)
        if p.fullText and p.label then p.label:SetText(p.fullText) end
        at(p, pos[1], -161, pos[2], 31)
    end

    field(R.titleBox, 46, -228, 458, 30)
    -- The title makes room for the dungeon picker when there is one: the plain widths, mapped to these.
    hooksecurefunc(R.titleBox, "SetWidth", function(self, w)
        if self.__evW then return end
        self.__evW = true
        self:SetWidth((w and w < 300) and 346 or 458)
        self.__evW = nil
    end)
    R.titleBox:SetWidth(R.titleBox:GetWidth())
    if R.dungeonBtn then face(R.dungeonBtn, 13); at(R.dungeonBtn, 400, -228, 104, 30) end
    field(R.locBox, 46, -294, 458, 31)
    field(R.descBox, 46, -360, 458, 39, 39)
    field(R.leadBox, 46, -440, 227, 28)
    field(R.coBox, 291, -440, 213, 28)

    lab(R.colorLbl, 46, -476)
    for i, s in ipairs(R.swatches or {}) do
        at(s, 46 + (i - 1) * 34, -498, 27, 27)
        local rim = s:CreateTexture(nil, "BACKGROUND", nil, -2); rim:SetColorTexture(0, 0, 0, 0.8)
        rim:SetPoint("TOPLEFT", -2, 2); rim:SetPoint("BOTTOMRIGHT", 2, -2)
    end

    ------------------------------------------------------------------ right column
    lab(R.quickLbl, 549, -76)
    for i, b in ipairs(R.quickBtns or {}) do face(b, 16); at(b, 548 + (i - 1) * 74, -97, 64, 32) end

    local function dropdown(b, icon)
        face(b, 16, "ld_btn_dark", "ld_btn_dark")
        local c = b:CreateTexture(nil, "OVERLAY", nil, 7); c:SetTexture(Art.Tex("ev_caret")); c:SetSize(16, 16); c:SetPoint("RIGHT", -10, -1)
        if icon then
            local ic = b:CreateTexture(nil, "OVERLAY", nil, 7); ic:SetTexture(Art.Tex(icon)); ic:SetSize(24, 24); ic:SetPoint("LEFT", 10, 0)
        end
        if b.label then b.label:ClearAllPoints(); b.label:SetPoint("CENTER", icon and 4 or -8, 0) end
    end
    lab(R.repLbl, 549, -140)
    at(R.repBtn, 549, -161, 362, 30); dropdown(R.repBtn, "ev_repeat")

    local function check(cbf, x, y)
        if not cbf then return end
        at(cbf, x, y, 340, 24)
        local cb = cbf.checkbox
        if cb then
            cb:SetSize(22, 22); cb:ClearAllPoints(); cb:SetPoint("LEFT", 0, 0)
            for _, r in ipairs({ cb:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "Texture" and r ~= cb.checkMark then r:SetAlpha(0) end
            end
            local box = cb:CreateTexture(nil, "ARTWORK", nil, 1); box:SetTexture(Art.Tex("ev_check")); box:SetPoint("TOPLEFT", -2, 2); box:SetPoint("BOTTOMRIGHT", 2, -2)
            if cb.checkMark then
                cb.checkMark:SetTexture(Art.Tex("ev_tick")); cb.checkMark:SetVertexColor(1, 1, 1, 1)
                cb.checkMark:SetSize(22, 22); cb.checkMark:ClearAllPoints(); cb.checkMark:SetPoint("CENTER", 1, 1)
                cb.checkMark:SetDrawLayer("OVERLAY", 3)
            end
        end
        if cbf.label then
            Art.SetSerif(cbf.label, 16, "", "serif"); shade(cbf.label, CREAM)
            cbf.label:ClearAllPoints(); cbf.label:SetPoint("LEFT", cb or cbf, cb and "RIGHT" or "LEFT", 12, 0)
        end
    end
    if R.discordCb then
        check(R.discordCb, 352, -268); R.discordCb:SetWidth(150)
        if R.discordCb.label then Art.SetSerif(R.discordCb.label, 14, "", "serif") end
    end
    check(R.laterCb, 549, -164)
    check(R.shareCb, 549, -200)
    check(R.onlyCb, 573, -224)
    if R.shareHint then
        Art.SetSerif(R.shareHint, 12, "", "italic"); shade(R.shareHint, { 0.80, 0.74, 0.62 })
        at(R.shareHint, 583, -248, 340)
    end

    field(R.levelBox, 548, -289, 66, 30, nil, true)
    -- The role spots: the role's tile, the count, and a +/- stepper. Blank is open; the stepper counts up from it.
    local function role(box, x, icon)
        if not box then return end
        field(box, x + 32, -289, 32, 30, nil, true)
        if box.__lbl then lab(box.__lbl, x + 2, -268) end
        local tile = box:CreateTexture(nil, "ARTWORK", nil, 1); tile:SetTexture(Art.Tex("cmp_square_on")); tile:SetSize(30, 30)
        tile:SetPoint("RIGHT", box, "LEFT", -2, 0)
        local ic = box:CreateTexture(nil, "ARTWORK", nil, 3); ic:SetTexture(Art.Tex(icon)); ic:SetSize(22, 22); ic:SetPoint("CENTER", tile, "CENTER")
        local pm = CreateFrame("Frame", nil, box); pm:SetSize(18, 30); pm:SetPoint("LEFT", box, "RIGHT", 2, 0)
        local pt = pm:CreateTexture(nil, "ARTWORK"); pt:SetAllPoints(); pt:SetTexture(Art.Tex("ev_pm"))
        for i, dir in ipairs({ 1, -1 }) do
            local h = CreateFrame("Button", nil, pm); h:SetSize(18, 15); h:SetPoint(i == 1 and "TOP" or "BOTTOM")
            local hl = h:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.6, 0.15); hl:SetPoint("TOPLEFT", 2, -2); hl:SetPoint("BOTTOMRIGHT", -2, 2)
            h:SetScript("OnClick", function()
                if box.IsEnabled and not box:IsEnabled() then return end
                local n = math.max(0, math.min(40, (tonumber(box:GetText()) or 0) + dir))
                box:SetText(n > 0 and tostring(n) or "")
                box:ClearFocus()
            end)
        end
    end
    role(R.tankBox, 633, "ev_tank")
    role(R.healBox, 729, "ev_heal")
    role(R.dpsBox, 825, "tv_ic_swords")

    check(R.noRoleCb, 549, -331)

    lab(R.closeLbl, 549, -363)
    at(R.closeBtn, 549, -383, 175, 28); dropdown(R.closeBtn)
    lab(R.remindLbl, 742, -363)
    at(R.remindBtn, 742, -383, 172, 28); dropdown(R.remindBtn)

    -- Length: under Lead and Co-host, where the (hidden) colour row used to be.
    if R.lenBtn then
        lab(R.lenLbl, 46, -476)
        at(R.lenBtn, 46, -498, 458, 28); dropdown(R.lenBtn)
    end

    -- The preview: a parchment note with the event's colour down its left edge.
    local card = R.card
    at(card, 542, -415, 378, 92)
    pcall(function() card:SetBackdropColor(0, 0, 0, 0); card:SetBackdropBorderColor(0, 0, 0, 0) end)
    local parch = card:CreateTexture(nil, "BACKGROUND", nil, 1); parch:SetTexture(Art.Tex("parchment_clean"))
    parch:SetPoint("TOPLEFT", -6, 6); parch:SetPoint("BOTTOMRIGHT", 6, -6)
    if R.cardBar then
        R.cardBar:ClearAllPoints(); R.cardBar:SetPoint("TOPLEFT", 8, -8); R.cardBar:SetPoint("BOTTOMLEFT", 8, 8); R.cardBar:SetWidth(5)
    end
    local LINES = { { 14, "serif", -8 }, { 16, "serifBold", -24 }, { 14, "serif", -42 }, { 13, "italic", -58 }, { 13, "serif", -73 } }
    for i, fs in ipairs(R.cardLines or {}) do
        local spec = LINES[i]
        Art.SetSerif(fs, spec[1], "", spec[2]); shade(fs, INK)
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", card, "TOPLEFT", 24, spec[3]); fs:SetWidth(342)
    end

    -- Overlaps: the red warning mark beside it, only while there is one.
    local cf = R.conflictFS
    Art.SetSerif(cf, 15, "", "serif"); shade(cf, { 0.98, 0.36, 0.30 })
    at(cf, 578, -520, 340)
    local warn = f:CreateTexture(nil, "OVERLAY"); warn:SetTexture(Art.Tex("ev_warn")); warn:SetSize(20, 20); warn:SetPoint("RIGHT", cf, "LEFT", -6, 0)
    warn:SetPoint("TOP", cf, "TOP", 0, 3)
    local function syncWarn() warn:SetShown((cf:GetText() or "") ~= "") end
    hooksecurefunc(cf, "SetText", syncWarn); syncWarn()

    ------------------------------------------------------------------ footer
    local info = f:CreateTexture(nil, "OVERLAY"); info:SetTexture(Art.Tex("rp_info")); info:SetSize(22, 22); info:SetPoint("TOPLEFT", 114, -549)
    if R.gameOnly then
        Art.RefFont(R.gameOnly, 13); shade(R.gameOnly, { 0.90, 0.86, 0.76 })
        at(R.gameOnly, 144, -554, 780)
    end
    face(R.saveBtn, 22, "ld_btn_gold", "ld_btn_gold", "serifBold"); at(R.saveBtn, 101, -576, 194, 38)
    face(R.cancelBtn, 18); at(R.cancelBtn, 312, -576, 161, 38)
    face(R.loadBtn, 18); at(R.loadBtn, 492, -576, 176, 38)
    face(R.tplBtn, 18); at(R.tplBtn, 685, -576, 180, 38)
end

local function buildEditor()
    local f = CreateFrame("Frame", "GuildOSEventEditor", UIParent, "BackdropTemplate")
    f:SetSize(652, 470)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(f) })
    f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
    f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
    UI:StylePopup(f)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",  function(self) self:StopMovingOrSizing() end)
    tinsert(UISpecialFrames, "GuildOSEventEditor")

    local titleFS = UI:CreateTitle(f, "", 14)
    titleFS:SetPoint("TOPLEFT", 14, -12)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() f:Hide() end)

    -- A labelled field (single- or multi-line): the shared field under a form label (#371).
    local function fieldBox(x, y, w, labelText, multiline, maxLetters, h)
        local lbl = UI:CreateText(f, labelText, 11)
        lbl:SetPoint("TOPLEFT", x, y)
        local box = UI:CreateInput(f, w, h or (multiline and 84 or 22), { multiline = multiline, max = maxLetters })
        box:SetPoint("TOPLEFT", x, y - 14)
        box.__lbl = lbl
        return box
    end

    -- The preview card's refresh: the fields call it as they change; it is defined below.
    local refreshPreview

    ------------------------------------------------------------------
    -- Left column: when, what, where, who, and its colour.
    ------------------------------------------------------------------
    local dateBox = fieldBox(14,  -42, 118, L["Date (YYYY-MM-DD)"], false, 10)
    local timeBox = fieldBox(140, -42, 66,  L["Time (HH:MM)"],      false, 5)
    local sizeLbl = UI:CreateText(f, L["Size"], 11)
    sizeLbl:SetPoint("TOPLEFT", 216, -42)
    local sizeBtn = UI:CreateButton(f, tostring(DEFAULT_SIZE), 44, 22)
    sizeBtn:SetPoint("TOPLEFT", 216, -56)
    sizeBtn.sizeVal = DEFAULT_SIZE
    -- Clicking the size opens the list of sizes this kind of event offers (a dungeon is five, issue #283).
    local sizeMenu
    local function hideSizeMenu() if sizeMenu then sizeMenu:Hide() end end
    sizeBtn:SetScript("OnClick", function()
        if sizeMenu and sizeMenu:IsShown() then sizeMenu:Hide() return end
        local sizes = CAL().SizesFor(f.kind, SIZES)
        if not sizeMenu then
            sizeMenu = CreateFrame("Frame", nil, f, "BackdropTemplate")
            sizeMenu:SetFrameStrata("FULLSCREEN_DIALOG")
            sizeMenu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            sizeMenu:SetBackdropColor(0.02, 0.03, 0.06, 0.98)
            sizeMenu:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
            sizeMenu.items = {}
            f:HookScript("OnHide", hideSizeMenu)
        end
        for _, b in ipairs(sizeMenu.items) do b:Hide() end
        for i, v in ipairs(sizes) do
            local b = sizeMenu.items[i]
            if not b then
                b = UI:CreateButton(sizeMenu, "", 54, 24); sizeMenu.items[i] = b
                b:SetFrameLevel(sizeMenu:GetFrameLevel() + 2)
            end
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 26)
            b.label:SetText(CAL().SizeText(v))
            UI:SetSelected(b, v == sizeBtn.sizeVal)
            b:SetScript("OnClick", function()
                sizeBtn.sizeVal = v
                sizeBtn.label:SetText(CAL().SizeText(v))
                sizeMenu:Hide()
                refreshPreview()
            end)
            b:Show()
        end
        sizeMenu:SetSize(62, 8 + #sizes * 26)
        sizeMenu:ClearAllPoints(); sizeMenu:SetPoint("TOPLEFT", sizeBtn, "BOTTOMLEFT", 0, -2)
        sizeMenu:SetFrameLevel(f:GetFrameLevel() + 30)
        sizeMenu:Show()
    end)

    -- Category picker: one button per kind, the chosen one marked as every selection is (#371).
    -- f.kind holds the current selection.
    local kindLbl = UI:CreateText(f, L["Type"], 11)
    kindLbl:SetPoint("TOPLEFT", 14, -84)
    local kindPills = {}
    local refreshDungeon   -- the dungeon picker beside the title (#308), built with the title below
    local function refreshKinds()
        for _, p in ipairs(kindPills) do
            -- A kind this rank may not create (#308) stays in its place, dimmed and not clickable.
            if CAL():MayCreateKind(p.kind) then p:Enable() else p:Disable() end
            UI:SetSelected(p, p.kind == f.kind)
        end
        if refreshDungeon then refreshDungeon() end
    end
    do
        local kinds = (CAL() and CAL().KINDS) or { "RAID", "DUNGEON", "PVP", "FARM", "SOCIAL", "OTHER" }
        for i, k in ipairs(kinds) do
            -- Six fixed 52px places: a long translation is shortened to fit rather than pushing the row past the edge.
            local p = UI:CreateButton(f, "", 52, 20)
            GuildOS:ApplyFont(p.label, 11, "button")
            p:SetPoint("TOPLEFT", 14 + (i - 1) * 55, -98)
            -- Shortened by hand: UI:SetChipText would add a removable chip's "x" to a kind.
            local text = kindLabel(k)
            local chars = select(2, text:gsub("[^\128-\191]", ""))   -- UTF-8 characters, not bytes
            p.label:SetText(text)
            while p.label:GetStringWidth() > 44 and chars > 2 do
                chars = chars - 1
                p.label:SetText(GuildOS:Utf8Head(text, chars) .. "..")
            end
            p:SetWidth(52)   -- back from the growth the label asked for
            p.fs = p.label   -- the pill's label, under the name it always had
            p.kind = k
            p.fullText = text
            p:SetScript("OnClick", function()
                f.kind = k; refreshKinds()
                -- A size the new kind does not offer moves to one it does: a dungeon's five, or back to the raid default.
                local sizes = CAL().SizesFor(k, SIZES)
                local fits = false
                for _, v in ipairs(sizes) do if v == sizeBtn.sizeVal then fits = true end end
                if not fits then
                    sizeBtn.sizeVal = (k == "DUNGEON") and sizes[1] or DEFAULT_SIZE
                    sizeBtn.label:SetText(CAL().SizeText(sizeBtn.sizeVal))
                end
                refreshPreview()
            end)
            kindPills[#kindPills + 1] = p
        end
    end
    refreshKinds()

    local titleBox = fieldBox(14, -128, 332, L["Title"], false, 60)

    -- A Dungeon event picks its dungeon from the game's list (#308), the one guildos.me offers, or
    -- "Other" and types it: the pick is the title. The list opens beside the editor.
    local dungeonBtn = UI:CreateButton(f, L["Pick a dungeon"], 104, 22)
    dungeonBtn:SetPoint("TOPLEFT", 242, -142)
    local dungeonList
    local function hideDungeonList() if dungeonList then dungeonList:Hide() end end
    local function pickDungeon(name)
        if name then
            titleBox:SetText(name)
        else
            -- Other: a name the list put there gives way to the one typed.
            for _, n in ipairs(CAL():DungeonChoices()) do
                if strtrim(titleBox:GetText() or "") == n then titleBox:SetText("") end
            end
            titleBox:SetFocus()
        end
        hideDungeonList()
    end
    local function buildDungeonList()
        local list = CreateFrame("Frame", nil, f, "BackdropTemplate")
        list:SetFrameStrata("DIALOG")
        list:SetFrameLevel(f:GetFrameLevel() + 10)
        list:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
        list:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(list) })
        list:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        list:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        local choices = CAL():DungeonChoices()
        for i, name in ipairs(choices) do
            local b = UI:CreateButton(list, name, 196, 20)
            b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 22)
            b:SetScript("OnClick", function() pickDungeon(name) end)
        end
        local other = UI:CreateButton(list, L["Other (type a name)"], 196, 20)
        other:SetPoint("TOPLEFT", 6, -6 - #choices * 22)
        other:SetScript("OnClick", function() pickDungeon(nil) end)
        list:SetSize(208, 12 + (#choices + 1) * 22)
        list:Hide()
        return list
    end
    dungeonBtn:SetScript("OnClick", function()
        dungeonList = dungeonList or buildDungeonList()
        dungeonList:SetShown(not dungeonList:IsShown())
    end)
    -- Only for a dungeon, and only where the game has a list (WoW: Forever); the title makes room.
    refreshDungeon = function()
        local show = f.kind == "DUNGEON" and #CAL():DungeonChoices() > 0
        dungeonBtn:SetShown(show)
        titleBox:SetWidth(show and 222 or 332)
        if not show then hideDungeonList() end
    end

    local locBox  = fieldBox(14, -172, 332, L["Location"], false, 48)
    local descBox = fieldBox(14, -216, 332, L["Description (optional)"], true, 500, 56)
    local leadBox = fieldBox(14,  -296, 162, L["Lead"],    false, 32)
    local coBox   = fieldBox(184, -296, 162, L["Co-host"], false, 32)
    -- Names as you type, from the guild roster (the same list the festival name boxes use); you can pick yourself.
    if GuildOS.Festivals and GuildOS.Festivals.AttachNameSuggest then
        for _, b in ipairs({ leadBox, coBox }) do
            pcall(GuildOS.Festivals.AttachNameSuggest, b, { includeMe = true, strata = "FULLSCREEN_DIALOG" })
        end
    end

    -- Held in Discord: the Location field becomes the channel. Stored in the location text as "Discord: <channel>",
    -- so every client reads and shows it, with no new field to sync.
    local DISCORD = "Discord: "
    local discordCb = UI:CreateCheckbox(f, "In Discord", 18)
    discordCb:SetPoint("TOPLEFT", 230, -170)
    local function applyDiscord()
        local on = discordCb.checkbox:GetChecked() and true or false
        if locBox.__lbl then locBox.__lbl:SetText(on and "Discord channel (e.g. #movie-night)" or L["Location"]) end
    end
    discordCb.checkbox:HookScript("OnClick", function() applyDiscord(); if refreshPreview then refreshPreview() end end)

    -- Colour: a default that follows the kind, or one of six. The chosen swatch is outlined in gold.
    -- (Removed: an event's colour is its kind's. The label and swatches stay built, hidden, so the layout code finds them.)
    -- Length: how long the event lasts, from the shared list (No set length, 30 minutes ... All week). A
    -- hidden dropdown sits on the button and owns the list, so the button keeps whatever look the layout gives it.
    local lenLbl = UI:CreateText(f, L["Length"], 11)
    lenLbl:SetPoint("TOPLEFT", 14, -344)
    local lenBtn = UI:CreateButton(f, "", 332, 22)
    lenBtn:SetPoint("TOPLEFT", 14, -358)
    local lenDD = UI:CreateDropdown(f, 332, 22)
    lenDD:SetAllPoints(lenBtn); lenDD:SetAlpha(0); lenDD:EnableMouse(false)
    lenDD.listWidth = 200
    local function lenOptions(custom)
        local opts = { { value = 0, text = L["No set length"] } }
        local seen = {}
        for _, d in ipairs(CAL().LENGTHS) do opts[#opts + 1] = { value = d, text = CAL().LengthText(d) }; seen[d] = true end
        if custom and not seen[custom] then opts[#opts + 1] = { value = custom, text = CAL().LengthText(custom) } end
        return opts
    end
    local function setLength(d, picked)
        d = tonumber(d)
        if d and d <= 0 then d = nil end
        f.dur = d
        lenDD:SetOptions(lenOptions(d)); lenDD:SetValue(d or 0)
        lenBtn.label:SetText((d and CAL().LengthText(d)) or L["No set length"])
        -- A whole day or longer starts at midnight, so the event reads as the day itself.
        if picked and d and d >= 86400 then timeBox:SetText("00:00") end
        if refreshPreview then refreshPreview() end
    end
    lenDD.onSelect = function(_, v) setLength(v, true) end
    lenBtn:SetScript("OnClick", function()
        lenDD:SetOptions(lenOptions(f.dur)); lenDD:SetValue(f.dur or 0)
        if UI:DropdownOpenFor() == lenDD then lenDD:Close() else lenDD:Open() end
    end)
    lenBtn:HookScript("OnHide", function() lenDD:Close() end)
    f.SetLength = setLength
    setLength(nil)

    local colorLbl = UI:CreateText(f, L["Color"], 11)
    colorLbl:SetPoint("TOPLEFT", 14, -344)
    colorLbl:Hide(); colorLbl.Show = function() end
    local SWATCHES = {
        { key = nil, r = 0.45, g = 0.46, b = 0.50 },   -- follows the kind
        { key = "RED",    r = 0.86, g = 0.34, b = 0.34 },
        { key = "ORANGE", r = 0.92, g = 0.56, b = 0.22 },
        { key = "GOLD",   r = 0.95, g = 0.85, b = 0.40 },
        { key = "GREEN",  r = 0.46, g = 0.78, b = 0.48 },
        { key = "BLUE",   r = 0.40, g = 0.68, b = 0.92 },
        { key = "PURPLE", r = 0.74, g = 0.48, b = 0.92 },
    }
    local swatches = {}
    local function refreshSwatches()
        for _, s in ipairs(swatches) do
            local on = (s.key or false) == (f.colorKey or false)
            local edge = on and C.gold or C.line
            s:SetBackdropBorderColor(edge.r, edge.g, edge.b, 1)
        end
    end
    for i, sw in ipairs(SWATCHES) do
        local s = CreateFrame("Button", nil, f, "BackdropTemplate")
        s:SetSize(18, 18)
        s:SetPoint("TOPLEFT", 14 + (i - 1) * 24, -358)
        s:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(s) })
        s:SetBackdropColor(sw.r, sw.g, sw.b, 1)
        s.key = sw.key
        s:SetScript("OnClick", function()
            f.colorKey = s.key
            refreshSwatches(); refreshPreview()
        end)
        swatches[i] = s
        s:Hide(); s.Show = function() end
    end

    ------------------------------------------------------------------
    -- Right column: when it repeats, who may come, and what it asks of them.
    ------------------------------------------------------------------
    -- Quick times (UI only): the usual start hours, one click each; the one the time box holds is lit.
    local QUICK = { "18:00", "19:00", "20:00", "21:00", "22:00" }
    local quickLbl = UI:CreateText(f, L["Quick times"], 11)
    quickLbl:SetPoint("TOPLEFT", 368, -42)
    local quickBtns = {}
    for i, t in ipairs(QUICK) do
        local b = UI:CreateButton(f, t, 50, 22)
        b:SetPoint("TOPLEFT", 368 + (i - 1) * 54, -56)
        b.time = t
        b:SetScript("OnClick", function() timeBox:SetText(t) end)
        quickBtns[i] = b
    end
    local function refreshQuick()
        local now = strtrim(timeBox:GetText() or "")
        for _, b in ipairs(quickBtns) do UI:SetSelected(b, b.time == now) end
    end

    -- Repeating (#267). A new event cycles through the repeats its date allows; an event of a series
    -- offers to change every later date instead.
    local repLbl = UI:CreateText(f, L["Repeat"], 11)
    repLbl:SetPoint("TOPLEFT", 368, -88)
    local repBtn = UI:CreateButton(f, "", 270, 22)
    repBtn:SetPoint("TOPLEFT", 368, -102)
    local laterCb = UI:CreateCheckbox(f, L["Change every later date in this series"], 18)
    laterCb:SetPoint("TOPLEFT", 368, -102)
    local REPEATS = (CAL() and CAL().REPEATS) or { "none" }
    f.rep = "none"
    local function repDate()
        local y, m, d = parseDate(dateBox:GetText())
        return y and noon(y, m, d) or nil
    end
    local function repLabel(rep)
        local ts = repDate()
        local r = (ts and CAL() and CAL().RepeatOf) and CAL().RepeatOf(rep, ts) or { wday = 1, nth = 1, day = 1 }
        if rep == "weekly" then return string.format(L["Every week on %s"], WEEKDAYS[r.wday]) end
        if rep == "biweekly" then return string.format(L["Every 2 weeks on %s"], WEEKDAYS[r.wday]) end
        if rep == "daily" then return L["Every day"] end
        if rep == "everyother" then return L["Every other day"] end
        if rep == "monthnth" then return string.format(L["Every month, %s"], WEEKDAYS[r.wday] .. " #" .. r.nth) end
        if rep == "monthday" then return string.format(L["Every month on day %d"], r.day) end
        if rep == "yearly" then return string.format(L["Every year on %s"], ts and (GuildOS:LocalDate("%d %b", ts):gsub("^0", "")) or "") end
        return L["Does not repeat"]
    end
    local function refreshRep() repBtn.label:SetText(repLabel(f.rep)) end
    repBtn:SetScript("OnClick", function()
        local idx = 1
        for i, v in ipairs(REPEATS) do if v == f.rep then idx = i break end end
        f.rep = REPEATS[(idx % #REPEATS) + 1]
        refreshRep()
        refreshPreview()
    end)
    dateBox:HookScript("OnTextChanged", refreshRep)

    -- Alliance sharing. The whole block only exists while this guild is in a pact: with no alliance
    -- there is nothing to share with, and an unexplained checkbox is worse than no checkbox.
    local shareCb = UI:CreateCheckbox(f, L["Share with the alliance"], 18)
    shareCb:SetPoint("TOPLEFT", 368, -132)
    -- Where it is posted: the guild only (neither box), the guild and the alliance (the first box), or the
    -- alliance only (both boxes: the guild's own calendar does not show it).
    local onlyCb = UI:CreateCheckbox(f, L["Only the alliance (not the guild)"], 18)
    onlyCb:SetPoint("TOPLEFT", 388, -150)
    local shareHint = UI:CreateText(f, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
    shareHint:SetPoint("TOPLEFT", 388, -168)
    shareHint:SetWidth(250)
    shareHint:SetJustifyH("LEFT")
    shareHint:SetWordWrap(true)
    local function refreshShare()
        local inAlliance = GuildOS.Alliance and GuildOS.Alliance:Get() ~= nil
        local shared = shareCb.checkbox:GetChecked() and true or false
        onlyCb:SetShown(inAlliance and shared)
        if not shared then onlyCb.checkbox:SetChecked(false) end
        local only = shared and onlyCb.checkbox:GetChecked() and true or false
        shareHint:SetText(only and L["Alliance only; your guild does not see it."]
            or shared and L["Guild and alliance. Allies can request a slot."]
            or L["Guild only."])
    end
    shareCb.checkbox.onChanged = refreshShare
    onlyCb.checkbox.onChanged = refreshShare

    -- Minimum level, and the spots each role has (blank: open).
    local levelBox = fieldBox(368, -172, 64, L["Min level"], false, 2)
    local tankBox  = fieldBox(446, -172, 52, L["Tank"],     false, 2)
    local healBox  = fieldBox(506, -172, 56, L["Healer"],   false, 2)
    local dpsBox   = fieldBox(576, -172, 50, L["DPS"],      false, 2)

    -- Some events need no role (a meet-up, a giveaway). Checked, members just answer Going, Tentative or
    -- Absent, no role is asked or shown, and the spots by role are cleared.
    local noRoleCb = UI:CreateCheckbox(f, L["No role needed (members just sign up)"], 18)
    noRoleCb:SetPoint("TOPLEFT", 368, -212)
    local function applyNoRole()
        local off = noRoleCb.checkbox:GetChecked() and true or false
        for _, b in ipairs({ tankBox, healBox, dpsBox }) do
            if off then b:SetText("") end
            if b.SetEnabled then b:SetEnabled(not off) end
            b:SetAlpha(off and 0.4 or 1)
        end
    end
    noRoleCb.checkbox:HookScript("OnClick", function() applyNoRole(); if refreshPreview then refreshPreview() end end)

    -- Sign-ups close and the reminder: each a cycle button over its options.
    local closeLbl = UI:CreateText(f, L["Sign-ups"], 11)
    closeLbl:SetPoint("TOPLEFT", 368, -238)
    local closeBtn = UI:CreateButton(f, "", 130, 22)
    closeBtn:SetPoint("TOPLEFT", 368, -252)
    local remindLbl = UI:CreateText(f, L["Reminder"], 11)
    remindLbl:SetPoint("TOPLEFT", 508, -238)
    local remindBtn = UI:CreateButton(f, "", 130, 22)
    remindBtn:SetPoint("TOPLEFT", 508, -252)
    f.closeOpts, f.closeIdx = CLOSE_OPTIONS, 1
    f.remindOpts, f.remindIdx = REMIND_OPTIONS, 1
    local function refreshCycles()
        closeBtn.label:SetText(f.closeOpts[f.closeIdx].label)
        remindBtn.label:SetText(f.remindOpts[f.remindIdx].label)
    end
    closeBtn:SetScript("OnClick", function()
        f.closeIdx = (f.closeIdx % #f.closeOpts) + 1
        refreshCycles(); refreshPreview()
    end)
    remindBtn:SetScript("OnClick", function()
        f.remindIdx = (f.remindIdx % #f.remindOpts) + 1
        refreshCycles(); refreshPreview()
    end)

    -- The preview card (UI only): what the event will read as, kept up as the form changes.
    local card = CreateFrame("Frame", nil, f, "BackdropTemplate")
    card:SetPoint("TOPLEFT", 368, -286)
    card:SetSize(270, 82)
    card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(card) })
    card:SetBackdropColor(GuildOS.Colors.popup.r, GuildOS.Colors.popup.g, GuildOS.Colors.popup.b, 1)
    card:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
    local cardBar = card:CreateTexture(nil, "ARTWORK")
    cardBar:SetTexture("Interface\\Buttons\\WHITE8x8")
    cardBar:SetPoint("TOPLEFT", 0, 0)
    cardBar:SetPoint("BOTTOMLEFT", 0, 0)
    cardBar:SetWidth(3)
    local function cardLine(y, size, dim)
        local fs = dim and UI:CreateText(card, "", size, C.textDim.r, C.textDim.g, C.textDim.b)
            or UI:CreateText(card, "", size)
        fs:SetPoint("TOPLEFT", 12, y)
        fs:SetWidth(246)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    local cardHead  = cardLine(-8, 9, true)
    cardHead:SetText(L["Preview"])
    local cardTitle = cardLine(-22, 12)
    local cardMeta  = cardLine(-40, 10, true)
    local cardExtra = cardLine(-54, 10, true)
    local cardZone  = cardLine(-68, 9, true)

    -- Overlaps with the guild's own events, named before the event is made (it is still made).
    local conflictFS = UI:CreateText(f, "", 10, C.danger.r, C.danger.g, C.danger.b)
    conflictFS:SetPoint("TOPLEFT", 368, -376)
    conflictFS:SetWidth(270)
    conflictFS:SetJustifyH("LEFT")
    conflictFS:SetWordWrap(true)

    -- The clock the times are read on: the member's own offset from UTC.
    local function zoneText()
        local now = time()
        local off = now - time(date("!*t", now))
        local sign = off < 0 and "-" or "+"
        off = math.abs(off)
        return string.format(L["Your clock: UTC%s%02d:%02d"], sign, math.floor(off / 3600), math.floor((off % 3600) / 60))
    end

    ------------------------------------------------------------------
    -- Reading and writing the extra fields.
    ------------------------------------------------------------------
    local function extraForm()
        return {
            level = tonumber(levelBox:GetText()),
            location = (function()
                local t = strtrim(locBox:GetText() or "")
                if discordCb.checkbox:GetChecked() then return t ~= "" and (DISCORD .. t) or "Discord" end
                return t
            end)(),
            lead = leadBox:GetText(),
            coHost = coBox:GetText(),
            slots = { TANK = tonumber(tankBox:GetText()), HEALER = tonumber(healBox:GetText()), DPS = tonumber(dpsBox:GetText()) },
            noRole = noRoleCb.checkbox:GetChecked() and true or nil,
            color = nil,   -- the kind sets it
            closeLead = f.closeOpts[f.closeIdx].lead,
            remind = f.remindOpts[f.remindIdx].lead,
            dur = f.dur,
        }
    end

    local function setExtraForm(x)
        levelBox:SetText(x.level and tostring(x.level) or "")
        do
            local loc = x.location or ""
            local ch = loc:match("^Discord: (.*)$")
            discordCb.checkbox:SetChecked((ch or loc == "Discord") and true or false)
            locBox:SetText(ch or (loc == "Discord" and "" or loc))
            applyDiscord()
        end
        leadBox:SetText(x.lead or "")
        coBox:SetText(x.coHost or "")
        local s = x.slots or {}
        tankBox:SetText(s.TANK and tostring(s.TANK) or "")
        healBox:SetText(s.HEALER and tostring(s.HEALER) or "")
        dpsBox:SetText(s.DPS and tostring(s.DPS) or "")
        noRoleCb.checkbox:SetChecked(x.noRole and true or false)
        applyNoRole()
        f.colorKey = nil   -- an older custom colour gives way to the kind's
        f.closeOpts, f.closeIdx = optionsWith(CLOSE_OPTIONS, x.closeLead)
        f.remindOpts, f.remindIdx = optionsWith(REMIND_OPTIONS, x.remind)
        setLength(x.dur)
        refreshSwatches(); refreshCycles()
    end

    function refreshPreview()
        local title = strtrim(titleBox:GetText() or "")
        cardTitle:SetText(title ~= "" and title or tint(L["Untitled event"], f.__evArt and { r = 0.46, g = 0.36, b = 0.24 } or C.textDim))
        local p = (f.colorKey and PALETTE_BY_KEY[f.colorKey]) or KIND_COLOR[f.kind] or KIND_COLOR.RAID
        cardBar:SetVertexColor(p.r, p.g, p.b, 1)

        local y, m, d = parseDate(dateBox:GetText())
        local hh, mm = parseTime(timeBox:GetText())
        local ts = (y and hh) and time({ year = y, month = m, day = d, hour = hh, min = mm }) or nil
        local meta = {}
        meta[#meta + 1] = ts and (GuildOS:LocalDate("%a %d %b", ts) .. string.format(" %02d:%02d", hh, mm)) or L["Enter a date and time"]
        local lenTxt = ts and f.dur and CAL().LengthFact({ when = ts, dur = f.dur })
        if lenTxt then meta[#meta + 1] = lenTxt end
        meta[#meta + 1] = kindLabel(f.kind)
        meta[#meta + 1] = CAL().SizeText(sizeBtn.sizeVal, true)
        if f.rep and f.rep ~= "none" and not f.editId then meta[#meta + 1] = repLabel(f.rep) end
        cardMeta:SetText(table.concat(meta, " - "))

        local bits = {}
        local loc = strtrim(locBox:GetText() or "")
        if discordCb.checkbox:GetChecked() then loc = loc ~= "" and (DISCORD .. loc) or "Discord" end
        if loc ~= "" then bits[#bits + 1] = loc end
        local lead = strtrim(leadBox:GetText() or "")
        if lead ~= "" then bits[#bits + 1] = L["Lead: "] .. lead end
        local co = strtrim(coBox:GetText() or "")
        if co ~= "" then bits[#bits + 1] = L["Co-host: "] .. co end
        local lvl = tonumber(levelBox:GetText())
        if lvl then bits[#bits + 1] = string.format(L["Level %d+"], lvl) end
        cardExtra:SetText(table.concat(bits, "  -  "))
        cardZone:SetText(zoneText())

        local clash = ts and CAL():ConflictsFor(ts, f.editId) or {}
        if #clash > 0 then
            local parts = {}
            for i, o in ipairs(clash) do
                if i <= 3 then parts[#parts + 1] = (o.title or "?") .. " " .. date("%H:%M", o.when) end
            end
            conflictFS:SetText(L["Overlaps: "] .. table.concat(parts, ", "))
        else
            conflictFS:SetText("")
        end
    end

    titleBox:HookScript("OnTextChanged", function() refreshPreview() end)
    dateBox:HookScript("OnTextChanged", function() refreshPreview() end)
    timeBox:HookScript("OnTextChanged", function() refreshPreview(); refreshQuick() end)
    for _, b in ipairs({ locBox, descBox, leadBox, coBox, levelBox, tankBox, healBox, dpsBox }) do
        b:HookScript("OnTextChanged", function() refreshPreview() end)
    end

    ------------------------------------------------------------------
    -- Footer: the save and close buttons, the templates, and the note on where the event lives.
    ------------------------------------------------------------------
    local saveBtn = UI:CreateButton(f, L["Create"], 110, 24)
    saveBtn:SetPoint("BOTTOMLEFT", 14, 14)
    local cancelBtn = UI:CreateButton(f, L["Cancel"], 80, 24)
    cancelBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
    local loadBtn = UI:CreateButton(f, L["Load template"], 130, 24)
    loadBtn:SetPoint("LEFT", cancelBtn, "RIGHT", 8, 0)
    local tplBtn = UI:CreateButton(f, L["Save as template"], 150, 24)
    tplBtn:SetPoint("LEFT", loadBtn, "RIGHT", 8, 0)
    cancelBtn:SetScript("OnClick", function() f:Hide() end)

    -- An event made here never becomes a raid on the site or a Discord post (spec 075 in guildos-web):
    -- said where it is made, since "the bot didn't post my dungeon" is the question it answers.
    local gameOnly = UI:CreateText(f, L["Events made here stay in the game. For signups on Discord, create the raid on guildos.me or with /raid create."], 9, C.textDim.r, C.textDim.g, C.textDim.b)
    gameOnly:SetPoint("BOTTOMLEFT", saveBtn, "TOPLEFT", 0, 6)
    gameOnly:SetWidth(624)
    gameOnly:SetJustifyH("LEFT")
    gameOnly:SetWordWrap(true)

    -- Templates: the list opens above its button. Picking a name fills the form (not the date);
    -- the x removes it.
    local tplList
    local function hideTplList() if tplList then tplList:Hide() end end
    local function loadTemplate(name)
        local t = CAL():Templates()[name]
        if not t then return end
        titleBox:SetText(name)
        descBox:SetText(t.note or "")
        f.kind = t.kind or f.kind
        refreshKinds()
        if t.size then
            sizeBtn.sizeVal = t.size
            sizeBtn.label:SetText(CAL().SizeText(t.size))
        end
        setExtraForm(t.extra or {})
        refreshPreview()
    end
    loadBtn:SetScript("OnClick", function()
        if tplList and tplList:IsShown() then tplList:Hide(); return end
        local names = {}
        for n in pairs(CAL():Templates()) do names[#names + 1] = n end
        table.sort(names)
        if #names == 0 then
            GuildOS:Print(L["No templates yet. Fill in an event and use Save as template."])
            return
        end
        hideTplList()
        tplList = CreateFrame("Frame", nil, f, "BackdropTemplate")
        tplList:SetFrameStrata("DIALOG")
        tplList:SetFrameLevel(f:GetFrameLevel() + 10)
        tplList:SetPoint("BOTTOMLEFT", loadBtn, "TOPLEFT", 0, 4)
        tplList:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(tplList) })
        tplList:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        tplList:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        for i, name in ipairs(names) do
            local b = UI:CreateButton(tplList, name, 180, 20)
            b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 22)
            b:SetScript("OnClick", function() loadTemplate(name); tplList:Hide() end)
            local x = UI:CreateButton(tplList, "x", 22, 20)
            x:SetPoint("LEFT", b, "RIGHT", 4, 0)
            x:SetScript("OnClick", function()
                CAL():DeleteTemplate(name)
                tplList:Hide()
                GuildOS:Print(string.format(L["Deleted template \"%s\"."], name))
            end)
        end
        tplList:SetSize(214, 12 + #names * 22)
        tplList:Show()
    end)
    tplBtn:SetScript("OnClick", function()
        local name = strtrim(titleBox:GetText() or "")
        if name == "" then
            GuildOS:Print(L["Give the event a title to save it as a template."])
            return
        end
        if CAL():SaveTemplate(name, { kind = f.kind, size = sizeBtn.sizeVal, note = descBox:GetText() or "", extra = extraForm() }) then
            GuildOS:Print(string.format(L["Saved template \"%s\"."], name))
        end
    end)

    ------------------------------------------------------------------
    -- Save: create, edit, or make a series from the form.
    ------------------------------------------------------------------
    local function commit()
        local y, m, d = parseDate(dateBox:GetText())
        if not y then GuildOS:Print(L["Enter a date as YYYY-MM-DD."]); return end
        local hh, mm = parseTime(timeBox:GetText())
        if not hh then GuildOS:Print(L["Enter a time as HH:MM."]); return end
        local title = strtrim(titleBox:GetText() or "")
        if title == "" then GuildOS:Print(L["An event needs a title and a date/time."]); return end
        local when = time({ year = y, month = m, day = d, hour = hh, min = mm })
        local inAlliance = GuildOS.Alliance and GuildOS.Alliance:Get() ~= nil
        -- false (not nil) when unchecked, so an event can be taken back to the guild only; "only" is the
        -- alliance-only choice.
        local share
        if inAlliance then
            local shared = shareCb.checkbox:GetChecked() and true or false
            share = shared and (onlyCb.checkbox:GetChecked() and "only" or true) or false
        end
        local x = extraForm()
        if f.editId and f.inSeries and laterCb.checkbox:GetChecked() then
            CAL():UpdateSeries(f.editId, title, when, sizeBtn.sizeVal, descBox:GetText() or "", f.kind, share, x)
        elseif f.editId then
            CAL():Update(f.editId, title, when, sizeBtn.sizeVal, descBox:GetText() or "", f.kind, share, x)
        elseif f.rep ~= "none" then
            CAL():CreateSeries(title, when, sizeBtn.sizeVal, descBox:GetText() or "", f.kind, share or false, f.rep, x)
        else
            CAL():Create(title, when, sizeBtn.sizeVal, descBox:GetText() or "", f.kind, share or false, x)
        end
        f:Hide()
    end
    saveBtn:SetScript("OnClick", commit)
    f.Commit = commit
    dateBox:SetScript("OnEnterPressed", commit)
    timeBox:SetScript("OnEnterPressed", commit)
    titleBox:SetScript("OnEnterPressed", commit)

    -- Opens the editor. An event edits it; `asCopy` makes a new event from it (a duplicate, whose date
    -- the form still shows, to be changed before it is made).
    function f:Open(dk, event, asCopy)
        local editing = event and not asCopy or false
        f.editId = editing and event.id or nil
        titleFS:SetText(editing and L["Edit Event"] or L["New Event"])
        saveBtn.label:SetText(editing and L["Save"] or L["Create"])
        -- A new event starts on a kind this rank creates (#308): a raid, else the first one open.
        local first = CAL():MayCreateKind("RAID") and "RAID" or CAL():CreatableKinds()[1] or "RAID"
        f.kind = (event and event.kind and KIND_COLOR[event.kind]) and event.kind or first
        hideDungeonList(); hideTplList()
        refreshKinds()
        local y, m, d, hh, mm, size, title, note
        if event then
            local t = date("*t", event.when)
            y, m, d, hh, mm = t.year, t.month, t.day, t.hour, t.min
            size, title, note = event.size or DEFAULT_SIZE, event.title or "", event.note or ""
        else
            y = math.floor(dk / 10000); m = math.floor((dk % 10000) / 100); d = dk % 100
            hh, mm, size, title, note = 20, 0, CAL().SizesFor(f.kind, { DEFAULT_SIZE })[1], "", ""
            -- A template from the Alliance page (1.51.26): its title, note and kind.
            local pf = GuildOS._allyEventPrefill
            GuildOS._allyEventPrefill = nil
            if type(pf) == "table" then
                if pf.kind and KIND_COLOR[pf.kind] then f.kind = pf.kind; size = CAL().SizesFor(f.kind, { DEFAULT_SIZE })[1] end
                title, note = pf.title or title, pf.note or note
            end
        end
        local inAlliance = GuildOS.Alliance and GuildOS.Alliance:Get() ~= nil
        shareCb:SetShown(inAlliance)
        shareHint:SetShown(inAlliance)
        onlyCb:SetShown(inAlliance)
        -- New: pick a repeat. An event of a series: change only it, or every later date too.
        f.inSeries = editing and type(event.series) == "table" or false
        f.rep = "none"
        repLbl:SetShown(not editing)
        repBtn:SetShown(not editing)
        laterCb:SetShown(f.inSeries)
        laterCb.checkbox:SetChecked(false)
        shareCb.checkbox:SetChecked(((event and event.shareAlliance) or (not event and allyEditorDefault)) and true or false)
        onlyCb.checkbox:SetChecked((event and event.allianceOnly) and true or false)
        refreshShare()

        dateBox:SetText(string.format("%04d-%02d-%02d", y, m, d))
        refreshRep()
        timeBox:SetText(string.format("%02d:%02d", hh, mm))
        sizeBtn.sizeVal = size; sizeBtn.label:SetText(CAL().SizeText(size))
        titleBox:SetText(title)
        descBox:SetText(note)
        setExtraForm(event and CAL().ExtraOf(event) or {})
        refreshQuick()
        refreshPreview()
        f:Show(); f:Raise()
        titleBox:SetFocus()
    end

    -- The Outlaw look (the New Event mockup): the same widgets, laid out and skinned. The plain layout stays
    -- if anything in it fails.
    if GuildOS.Art and GuildOS.Art.Active() then
        local ok, err = pcall(artifyEditor, f, {
            close = close, titleFS = titleFS,
            dateBox = dateBox, timeBox = timeBox, sizeLbl = sizeLbl, sizeBtn = sizeBtn,
            kindLbl = kindLbl, kindPills = kindPills, titleBox = titleBox, dungeonBtn = dungeonBtn,
            locBox = locBox, discordCb = discordCb, descBox = descBox, leadBox = leadBox, coBox = coBox,
            colorLbl = colorLbl, swatches = swatches,
            quickLbl = quickLbl, quickBtns = quickBtns, repLbl = repLbl, repBtn = repBtn, laterCb = laterCb,
            shareCb = shareCb, onlyCb = onlyCb, shareHint = shareHint, levelBox = levelBox,
            tankBox = tankBox, healBox = healBox, dpsBox = dpsBox, noRoleCb = noRoleCb,
            closeLbl = closeLbl, closeBtn = closeBtn, remindLbl = remindLbl, remindBtn = remindBtn,
            lenLbl = lenLbl, lenBtn = lenBtn,
            card = card, cardBar = cardBar, cardLines = { cardHead, cardTitle, cardMeta, cardExtra, cardZone },
            conflictFS = conflictFS, gameOnly = gameOnly,
            saveBtn = saveBtn, cancelBtn = cancelBtn, loadBtn = loadBtn, tplBtn = tplBtn,
            preview = refreshPreview,
        })
        if not ok and GuildOS.Debug then GuildOS:Debug("event editor art: " .. tostring(err)) end
    end

    f.LoadTemplate = loadTemplate
    return f
end

-- The label of a reminder setting, as the editor names it.
local function remindText(sec)
    for _, o in ipairs(REMIND_OPTIONS) do if o.lead == sec then return o.label end end
    return L["Custom"]
end

local function openEditor(dk, event, asCopy)
    if not editor then editor = buildEditor() end
    editor:Open(dk, event, asCopy)
end

-- The alliance Events tab's Create: this same calendar editor for a new event today, with the share box
-- already ticked, so the event goes to the alliance.
function GuildOS.OpenAllianceEventEditor()
    local t = date("*t", GetServerTime())
    allyEditorDefault = true
    local ok, err = pcall(openEditor, t.year * 10000 + t.month * 100 + t.day, nil)
    allyEditorDefault = false
    if not ok then error(err, 0) end
end


-- Delete confirmation (standard Blizzard popup; avoids accidental loss).
GuildOS.Dialogs["GUILDOS_CALENDAR_DELETE"] = {
    text = L["Remove \"%s\" from the calendar? This cannot be undone."],
    button1 = YES, button2 = NO,
    OnAccept = function(self, data)
        local id = data
        if id == nil and self then id = self.data end   -- older clients pass via dialog.data
        if id then CAL():Delete(id) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
    preferredIndex = 3,
}
local function confirmDelete(e)
    local dlg = GuildOS:ShowDialog("GUILDOS_CALENDAR_DELETE", e.title or "?", nil, e.id)
    if dlg then dlg.data = e.id end   -- some clients pass data via dialog.data
end

-- Ending a series from one date on (#267): the earlier dates stay.
GuildOS.Dialogs["GUILDOS_CALENDAR_END_SERIES"] = {
    text = L["End \"%s\" from this date on? Earlier dates stay."],
    button1 = YES, button2 = NO,
    OnAccept = function(self, data)
        local id = data
        if id == nil and self then id = self.data end
        if id then CAL():EndSeries(id) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
    preferredIndex = 3,
}
local function confirmEndSeries(e)
    local dlg = GuildOS:ShowDialog("GUILDOS_CALENDAR_END_SERIES", e.title or "?", nil, e.id)
    if dlg then dlg.data = e.id end
end

----------------------------------------------------------------------
-- Build the calendar into a Guild-hub sub-panel; return its refresh fn.
----------------------------------------------------------------------
----------------------------------------------------------------------
-- The art version (OutlawOS look): the month in a framed grid with each event's time and title in its
-- colour, the bottom bar (templates, allied guilds' events, the colour key), and the chosen day beside it
-- as framed cards. Times are the viewer's own clock, 12- or 24-hour as their game clock is set, with the
-- realm's beside them when it differs. The editor, the sign-ups and the rules are the plain calendar's.
----------------------------------------------------------------------
local function use24() return GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1" end
local function clock(h, m)
    if use24() then return string.format("%02d:%02d", h, m) end
    local hh = h % 12
    if hh == 0 then hh = 12 end
    return string.format("%d:%02d %s", hh, m, h >= 12 and "PM" or "AM")
end
local function clockTs(ts) local t = date("*t", ts); return clock(t.hour, t.min) end
local function clockWithServer(ts)
    local mine = clockTs(ts)
    local off = serverOffsetMinutes()
    if off == 0 then return mine end
    local t = date("*t", ts)
    local mins = (t.hour * 60 + t.min + off) % 1440
    return string.format("%s (%s %s)", mine, L["server"], clock(math.floor(mins / 60), mins % 60))
end
local function hexOf(c) return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end

function GuildOS:CreateCalendarSubArt(panel)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, DOT = "  \194\183  ", LABEL = "|cffb9ab8e" }
    local f = CreateFrame("Frame", nil, panel); f:SetAllPoints(panel)
    local W, H = { cells = {}, cards = {} }, {}
    local S = {}
    GuildOS.db.calendarView = GuildOS.db.calendarView or {}
    local prefs = GuildOS.db.calendarView
    local function showAlly() return prefs.showAlly ~= false end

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
        b.label = H.T(b, size or 15, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 24)) end
        return b
    end
    function H.dot(p, size)
        local d = p:CreateTexture(nil, "ARTWORK"); d:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); d:SetSize(size or 10, size or 10)
        return d
    end
    function H.dotColor(d, c) d:SetVertexColor(math.min(1, c.r * 1.15), math.min(1, c.g * 1.15), math.min(1, c.b * 1.15)) end
    function H.tip(fr, title, body)
        fr:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        fr:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    function H.longDate(ts)
        local t = date("*t", ts)
        return GuildOS:LocalDate("%B", ts) .. " " .. t.day .. ", " .. t.year
    end

    ------------------------------------------------------------------ the month bar
    W.prev = H.btn(f, 42, 34, "ld_btn_dark", "", 15); W.prev:SetPoint("TOPLEFT", 12, -8)
    local pi = W.prev:CreateTexture(nil, "ARTWORK"); pi:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up"); pi:SetSize(30, 30); pi:SetPoint("CENTER")
    W.month = H.T(f, 28, K.CREAM, "serifBold"); W.month:SetPoint("LEFT", W.prev, "RIGHT", 18, 0)
    W.next = H.btn(f, 42, 34, "ld_btn_dark", "", 15); W.next:SetPoint("LEFT", W.month, "RIGHT", 18, 0)
    local ni = W.next:CreateTexture(nil, "ARTWORK"); ni:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up"); ni:SetSize(30, 30); ni:SetPoint("CENTER")
    W.today = H.btn(f, 96, 34, "ld_btn_dark", L["Today"], 16); W.today:SetPoint("LEFT", W.next, "RIGHT", 18, 0)

    ------------------------------------------------------------------ the grid
    W.grid = Art.Ornate(f, 26)
    W.grid:SetPoint("TOPLEFT", 12, -50); W.grid:SetPoint("BOTTOMLEFT", 12, 60)
    local band = W.grid:CreateTexture(nil, "ARTWORK"); band:SetTexture(Art.Tex("cr_head"))
    band:SetPoint("TOPLEFT", 6, -6); band:SetPoint("TOPRIGHT", -6, -6); band:SetHeight(30)
    W.wd = {}
    for i = 1, 7 do W.wd[i] = H.T(W.grid, 17, K.HEAD, "serifBold", "CENTER"); W.wd[i]:SetText(WEEKDAYS[i]) end
    W.cellsArea = CreateFrame("Frame", nil, W.grid); W.cellsArea:SetPoint("TOPLEFT", 8, -38); W.cellsArea:SetPoint("BOTTOMRIGHT", -8, 8)

    function H.cell(idx)
        if W.cells[idx] then return W.cells[idx] end
        local c = CreateFrame("Button", nil, W.cellsArea)
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints()
        local function edge(p1, p2, horiz)
            local t = c:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.75, 0.58, 0.32, 0.28)
            t:SetPoint(p1); t:SetPoint(p2)
            if horiz then t:SetHeight(1) else t:SetWidth(1) end
        end
        edge("BOTTOMLEFT", "BOTTOMRIGHT", true); edge("TOPRIGHT", "BOTTOMRIGHT", false)
        c.sel = {}
        for k, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = c:CreateTexture(nil, "OVERLAY"); t:SetColorTexture(0.98, 0.80, 0.42, 1)
            t:SetPoint(pts[1]); t:SetPoint(pts[2])
            if pts[3] then t:SetHeight(2) else t:SetWidth(2) end
            c.sel[k] = t
        end
        local hl = c:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.9, 0.7, 0.05); hl:SetAllPoints()
        c.num = H.T(c, 20, K.CREAM, "serif"); c.num:SetPoint("TOPLEFT", 10, -6)
        c.lines = {}
        for k = 1, 8 do
            local d = H.dot(c, 9)
            local fs = H.T(c, 14, K.IVORY); fs:SetPoint("LEFT", d, "RIGHT", 4, 0); fs:SetPoint("RIGHT", c, "RIGHT", -4, 0)
            c.lines[k] = { dot = d, fs = fs }
        end
        c:SetScript("OnClick", function(self)
            if self.dkey then
                S.sel = self.dkey; f.Render()
                if GuildOS.Aux then pcall(GuildOS.Aux.Dx, GuildOS.Aux, self.dkey) end
            end
        end)
        W.cells[idx] = c
        return c
    end

    ------------------------------------------------------------------ the bottom bar
    W.bar = CreateFrame("Frame", nil, f); W.bar:SetPoint("TOPLEFT", W.grid, "BOTTOMLEFT", 0, -10); W.bar:SetPoint("TOPRIGHT", W.grid, "BOTTOMRIGHT", 0, -10)
    W.bar:SetHeight(36)
    W.tplB = H.btn(W.bar, 160, 34, "ld_btn_dark", L["Event Templates"], 16); W.tplB:SetPoint("LEFT", 0, 0); W.tplB:Fit(150)
    H.tip(W.tplB, L["Event Templates"], "Start a new event on the chosen day from a saved template. Templates are yours alone: other officers keep their own.")
    W.allyB = CreateFrame("Button", nil, W.bar); W.allyB:SetSize(210, 24); W.allyB:SetPoint("LEFT", W.tplB, "RIGHT", 18, 0)
    W.allyBox = W.allyB:CreateTexture(nil, "ARTWORK"); W.allyBox:SetTexture("Interface\\Buttons\\UI-CheckBox-Up"); W.allyBox:SetSize(26, 26); W.allyBox:SetPoint("LEFT")
    W.allyTick = W.allyB:CreateTexture(nil, "OVERLAY"); W.allyTick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); W.allyTick:SetSize(26, 26); W.allyTick:SetPoint("LEFT")
    W.allyLbl = H.T(W.allyB, 15, K.IVORY); W.allyLbl:SetPoint("LEFT", 30, 0); W.allyLbl:SetText(L["Show Alliance Events"])
    W.allyB:SetScript("OnClick", function() prefs.showAlly = not showAlly(); f.Render() end)
    H.tip(W.allyB, L["Show Alliance Events"], L["The events the other guilds of your alliance share, on the grid and in the day's list, with a button to ask for a spot."])
    W.legend = {}
    local lx
    for i, k in ipairs(CAL().KINDS or {}) do
        local d = H.dot(W.bar, 11); H.dotColor(d, kindColor(k))
        local fs = H.T(W.bar, 15, K.IVORY); fs:SetText(kindLabel(k))
        if lx then d:SetPoint("LEFT", lx, "RIGHT", 14, 0) else d:SetPoint("LEFT", W.allyB, "RIGHT", 10, 0) end
        fs:SetPoint("LEFT", d, "RIGHT", 4, 0)
        lx = fs
        W.legend[i] = { d, fs }
    end

    ------------------------------------------------------------------ the day
    W.day = Art.Ornate(f, 26)
    W.day:SetPoint("TOPRIGHT", -12, -8); W.day:SetPoint("BOTTOMRIGHT", -12, 10)
    W.day:SetPoint("LEFT", W.grid, "RIGHT", 12, 0)
    W.dayTitle = H.T(W.day, 28, K.CREAM, "serifBold"); W.dayTitle:SetPoint("TOPLEFT", 20, -18)
    W.newB = H.btn(W.day, 140, 36, "ld_btn_gold", L["New Event"], 17); W.newB:SetPoint("TOPRIGHT", -16, -14)
    -- 1.51.53: Sync: sends this client's own events again and asks the guild for theirs.
    W.syncB = H.btn(f, 96, 34, "ld_btn_dark", "Sync", 16); W.syncB:SetPoint("LEFT", W.today, "RIGHT", 10, 0)
    W.syncB:SetScript("OnClick", function() local c = CAL(); if c and c.SyncNow then c:SyncNow() end end)
    H.tip(W.syncB, "Sync calendar", "Asks the guild for every upcoming event and sends the ones you made again. Use it when an event someone made is not showing. Results come in about 10 seconds.")
    W.newB:SetScript("OnClick", function() if S.sel then openEditor(S.sel, nil) end end)
    W.holder = CreateFrame("Frame", nil, W.day); W.holder:SetPoint("TOPLEFT", 12, -62); W.holder:SetPoint("BOTTOMRIGHT", -8, 12)
    local scroll, child = UI:CreateScrollFrame(W.holder, "GuildOSCalendarArtScroll")
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    UI:BindScrollChildWidth(scroll, child)
    W.scroll, W.child = scroll, child
    W.none = H.T(child, 16, K.SOFT); W.none:SetPoint("TOPLEFT", 10, -10); W.none:SetPoint("TOPRIGHT", -10, -10); W.none:SetWordWrap(true)

    -- a card: one event of the day, made once and taken again on every draw
    function H.card(i)
        if W.cards[i] then return W.cards[i] end
        local c = Art.Ornate(child, 16)
        c.dot = H.dot(c, 12); c.dot:SetPoint("TOPLEFT", 16, -19)
        c.head = H.T(c, 16, K.CREAM); c.head:SetPoint("TOPLEFT", 36, -15); c.head:SetWordWrap(true)
        c.dot2 = H.dot(c, 10)
        c.comp = H.T(c, 15, K.IVORY); c.comp:SetPoint("LEFT", c.dot2, "RIGHT", 6, 0)
        c.facts = H.T(c, 15, K.IVORY); c.facts:SetWordWrap(true); c.facts:SetJustifyV("TOP")
        c.note = H.T(c, 15, K.SOFT); c.note:SetWordWrap(true); c.note:SetJustifyV("TOP")
        c.list = H.T(c, 14, K.IVORY); c.list:SetWordWrap(true); c.list:SetJustifyV("TOP")
        c.manage = {}
        for k, lab in ipairs({ L["Delete"], L["Edit"], L["Copy"], L["End series"] }) do
            local b = H.btn(c, 60, 24, "ld_btn_dark", lab, 13); b:Fit(50)
            if k == 1 then b:SetPoint("TOPRIGHT", -12, -12) else b:SetPoint("RIGHT", c.manage[k - 1], "LEFT", -4, 0) end
            c.manage[k] = b
        end
        -- 1.51.54: post this event's reminder in guild chat (its creator, Event Organizers, officers).
        c.postB = H.btn(c, 150, 24, "ld_btn_dark", "Post to guild chat", 13); c.postB:Fit(140)
        c.role = H.btn(c, 84, 28, "ld_btn_dark", "", 15)
        c.role.label:ClearAllPoints(); c.role.label:SetPoint("CENTER", -7, 0)
        local ar = c.role:CreateTexture(nil, "ARTWORK"); ar:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); ar:SetSize(12, 12); ar:SetPoint("RIGHT", -8, -3)
        c.ans = {}
        for k, lab in ipairs({ L["Going"], L["Tentative"], L["Absent"] }) do
            local b = H.btn(c, 90, 28, "ld_btn_dark", lab, 15); b:Fit(80)
            c.ans[k] = b
        end
        c.gameB = H.btn(c, 220, 26, "ld_btn_dark", "", 14)
        c.reqB = H.btn(c, 150, 28, "ld_btn_gold", L["Request a spot"], 15); c.reqB:Fit(140)
        c.pendHead = H.T(c, 15, K.GOLD, "caps")
        c.pend = {}
        W.cards[i] = c
        return c
    end
    function H.pendRow(c, j)
        if c.pend[j] then return c.pend[j] end
        local r = {}
        r.fs = H.T(c, 14, K.IVORY)
        r.no = H.btn(c, 80, 22, "ld_btn_dark", L["Decline"], 13)
        r.yes = H.btn(c, 80, 22, "ld_btn_gold", L["Approve"], 13)
        c.pend[j] = r
        return r
    end

    -- the names of who answered one way, in class colour; the first few and a count
    function H.names(list, max)
        local out = {}
        for k = 1, math.min(#list, max) do out[k] = list[k] end
        local more = #list - #out
        return table.concat(out, ", ") .. (more > 0 and ("  |cffd9a84f+" .. string.format(L["%d more"], more) .. "|r") or "")
    end
    function H.colored(name, class)
        local cr, cg, cb = GuildOS:GetClassColor(class)
        return string.format("|cff%02x%02x%02x%s|r", (cr or 1) * 255, (cg or 1) * 255, (cb or 1) * 255, name or "?")
    end

    -- one event on its card; returns the card's height. `ally` marks an allied guild's event.
    function H.paintCard(c, e, width, ctx)
        local ec = eventColor(e)
        H.dotColor(c.dot, ec)
        for _, b in ipairs(c.manage) do b:Hide() end
        for _, b in ipairs(c.ans) do b:Hide() end
        c.role:Hide(); c.gameB:Hide(); c.reqB:Hide(); c.pendHead:Hide(); c.postB:Hide()
        for _, r in ipairs(c.pend) do r.fs:Hide(); r.no:Hide(); r.yes:Hide() end
        c.facts:SetText(""); c.note:SetText(""); c.list:SetText("")
        local inner = width - 48
        local ally = e.guild ~= nil

        -- the head: time · kind · title (size), and the marks
        local inSeries = type(e.series) == "table"
        local guildTag = ""
        if ally and GuildOS.Alliance and GuildOS.Alliance.GuildColorHex then
            guildTag = "  |cff" .. (GuildOS.Alliance.GuildColorHex(e.guild) or "ffffff") .. "<" .. e.guild .. ">|r"
        end
        c.head:SetText((e._cont and L["Continues"] or clockWithServer(e.when)) .. K.DOT .. hexOf(ec) .. kindLabel(e.kind) .. "|r" .. K.DOT
            .. hexOf(ec) .. (e.title or "") .. (e.size == 0 and "" or (" (" .. (e.size or DEFAULT_SIZE) .. ")")) .. "|r"
            .. (inSeries and ("  |cff9a9a9a" .. L["(repeats)"] .. "|r") or "")
            .. (e.allianceOnly and "  |cff9a9a9a[A only]|r" or e.shareAlliance and "  |cff9a9a9a[A]|r" or "") .. guildTag)
        -- the officer's buttons on the right, the head wrapping before them
        local btnW = 0
        if not ally and CAL():MayManage(e) then
            local ev = e
            c.manage[1]:SetScript("OnClick", function() confirmDelete(ev) end)
            c.manage[2]:SetScript("OnClick", function() openEditor(nil, ev) end)
            c.manage[3]:SetScript("OnClick", function() openEditor(nil, ev, true) end)
            c.manage[4]:SetScript("OnClick", function() confirmEndSeries(ev) end)
            for k = 1, inSeries and 4 or 3 do c.manage[k]:Show(); btnW = btnW + c.manage[k]:GetWidth() + 4 end
        end
        if not ally and CAL().MayPostReminder and CAL():MayPostReminder(e) and (tonumber(e.when) or 0) > GetServerTime() - 3600 then
            local ev = e
            c.postB:ClearAllPoints()
            if btnW > 0 then
                c.postB:SetPoint("TOPRIGHT", -12, -40)
            else
                c.postB:SetPoint("TOPRIGHT", -12, -12); btnW = c.postB:GetWidth() + 4
            end
            c.postB:SetScript("OnClick", function()
                if CAL():PostReminder(ev) then GuildOS:Print("Posted the reminder for " .. tostring(ev.title or "the event") .. " in guild chat.") end
            end)
            c.postB:Show()
        end
        c.head:SetWidth(math.max(120, width - 36 - 14 - btnW - 8))
        local y = 15 + math.max(22, (c.head:GetStringHeight() or 18) + 6)

        -- how full it is
        c.dot2:ClearAllPoints(); c.dot2:SetPoint("TOPLEFT", 17, -(y + 4))
        c.dot2:SetVertexColor(0.75, 0.70, 0.60)
        local size = tonumber(e.size) or DEFAULT_SIZE
        local function filled(n) return size == 0 and tostring(n) or string.format("%d / %d", n, size) end
        if ally then
            c.comp:SetText(filled(tonumber(e.yes) or 0) .. "  |cff9a9a9a(" .. string.format(L["%d going"], tonumber(e.yes) or 0) .. ")|r")
        else
            local comp = CAL():GetComposition(e)
            local roles = e.noRole and "" or ("  |cff9a9a9a\194\183  " .. string.format(L["Tanks %d, Heals %d, DPS %d"], comp.roles.TANK or 0,
                comp.roles.HEALER or 0, comp.roles.DPS or 0) .. "|r")
            c.comp:SetText(filled(comp.yes) .. "  |cffb9ab8e(" .. string.format(L["%d going, %d tentative"], comp.yes, comp.tentative) .. ")|r" .. roles)
            ctx.comp = comp
        end
        y = y + 24

        -- what it asks of its people
        local facts = {}
        local function fact(label, value) facts[#facts + 1] = K.LABEL .. label .. "|r " .. value end
        do local lf = CAL().LengthFact(e); if lf then fact(L["Lasts:"], lf) end end
        if e.location and e.location ~= "" then fact(L["Location:"], e.location) end
        if e.lead and e.lead ~= "" then fact(L["Lead:"], e.lead) end
        if e.coHost and e.coHost ~= "" then fact(L["Co-host:"], e.coHost) end
        if e.level then fact(L["Minimum level:"], tostring(e.level)) end
        if e.slots and not e.noRole and ctx.comp then
            local spots = {}
            for _, r in ipairs({ "TANK", "HEALER", "DPS" }) do
                if e.slots[r] then spots[#spots + 1] = roleLabel(r) .. " " .. (ctx.comp.roles[r] or 0) .. "/" .. e.slots[r] end
            end
            if #spots > 0 then fact(L["Spots:"], table.concat(spots, ", ")) end
        end
        if e.closeLead then
            local closeAt = (e.when or 0) - e.closeLead
            if GetServerTime() >= closeAt then fact(L["Sign-ups:"], L["closed"])
            else fact(L["Sign-ups close:"], GuildOS:LocalDate("%b ", closeAt) .. date("*t", closeAt).day .. ", " .. clockTs(closeAt)) end
        end
        if e.remind then fact(L["Reminder:"], remindText(e.remind)) end
        if #facts > 0 then
            c.facts:ClearAllPoints(); c.facts:SetPoint("TOPLEFT", 18, -y); c.facts:SetWidth(inner)
            c.facts:SetText(table.concat(facts, "\n")); c.facts:SetSpacing(3)
            y = y + (c.facts:GetStringHeight() or 16) + 8
        end
        if e.note and e.note ~= "" then
            c.note:ClearAllPoints(); c.note:SetPoint("TOPLEFT", 18, -y); c.note:SetWidth(inner)
            c.note:SetText(e.note)
            y = y + (c.note:GetStringHeight() or 16) + 10
        end

        local listText
        if ally then
            -- an allied guild's: ask it for a spot, as the role picked
            ctx.roles[e.id] = ctx.roles[e.id] or "DPS"
            c.role.label:SetText(roleLabel(ctx.roles[e.id])); c.role:Fit(84)
            c.role:ClearAllPoints(); c.role:SetPoint("TOPLEFT", 16, -y); c.role:Show()
            c.role:SetScript("OnClick", function()
                local nx = { TANK = "HEALER", HEALER = "DPS", DPS = "TANK" }
                ctx.roles[e.id] = nx[ctx.roles[e.id]] or "DPS"; f.Render()
            end)
            c.reqB:ClearAllPoints(); c.reqB:SetPoint("LEFT", c.role, "RIGHT", 8, 0); c.reqB:Show()
            c.reqB:SetScript("OnClick", function()
                local ok, err = CAL():RequestAllianceSlot(e.id, e.guild, ctx.roles[e.id] or "DPS", "")
                GuildOS:Print(ok and string.format(L["Slot requested from %s."], e.guild) or tostring(err))
            end)
            y = y + 36
            if type(e.names) == "table" and #e.names > 0 then listText = K.LABEL .. L["Going:"] .. "|r " .. H.names(e.names, 8) end
        elseif CAL():IsWebEvent(e) then
            local where = L["Sign up in Discord or on the website."]
            if (tonumber(e.signupsAt) or 0) > 0 then
                where = where .. " " .. string.format(L["(as of %s)"], GuildOS:LocalDate("%a ", e.signupsAt) .. clockTs(e.signupsAt))
            end
            local lines = { "|cff9a9a9a" .. where .. "|r" }
            if ctx.gameOn then
                local view = ctx.GC:ViewFor(e, ctx.gameEvents, ctx.inbox)
                if view.text then lines[#lines + 1] = "|cff9a9a9a" .. view.text .. "|r" end
                if view.action then
                    local evId, action = e.id, view.action
                    c.gameB.label:SetText(view.label); c.gameB:Fit(180)
                    c.gameB:SetScript("OnClick", function() ctx.GC:Act(evId, action) end)
                    c.gameB:ClearAllPoints(); c.gameB:SetPoint("TOPRIGHT", -14, -y); c.gameB:Show()
                end
            end
            local answers = CAL():WebSignups(e)
            for _, r in pairs(e.rsvps or {}) do
                if r.ally and r.status == "yes" then
                    answers[#answers + 1] = { name = GuildOS:SanitizeUserText(r.name or "?", 48), class = r.class, status = "yes" }
                end
            end
            for _, ln in ipairs({ { "yes", L["Going:"] }, { "pending", L["Awaiting approval:"] }, { "tentative", L["Tentative:"] },
                { "wait", L["Standby:"] }, { "no", L["Absent:"] } }) do
                local names = {}
                for _, s in ipairs(answers) do if s.status == ln[1] then names[#names + 1] = H.colored(s.name, s.class) end end
                if #names > 0 then lines[#lines + 1] = K.LABEL .. ln[2] .. "|r " .. H.names(names, 10) end
            end
            listText = table.concat(lines, "\n")
        else
            local mine = CAL():MyRsvp(e)
            local id = e.id
            ctx.roles[id] = ctx.roles[id] or (mine and mine.role) or "DPS"
            local prevB
            if not e.noRole then
                c.role.label:SetText(roleLabel(ctx.roles[id])); c.role:Fit(84)
                c.role:ClearAllPoints(); c.role:SetPoint("TOPLEFT", 16, -y); c.role:Show()
                c.role:SetScript("OnClick", function()
                    local i = 1
                    for j, v in ipairs(ROLES) do if v == ctx.roles[id] then i = j break end end
                    ctx.roles[id] = ROLES[(i % #ROLES) + 1]; f.Render()
                end)
                prevB = c.role
            end
            for k, st in ipairs({ "yes", "tentative", "no" }) do
                local b = c.ans[k]
                b:ClearAllPoints()
                if prevB then b:SetPoint("LEFT", prevB, "RIGHT", prevB == c.role and 12 or 6, 0) else b:SetPoint("TOPLEFT", 16, -y) end
                b:SetFace((mine and mine.status == st) and "ld_btn_gold" or "ld_btn_dark")
                b:SetScript("OnClick", function() CAL():Rsvp(id, st, (not e.noRole) and ctx.roles[id] or nil) end)
                b:Show()
                prevB = b
            end
            y = y + 38
            local going, standby = {}, {}
            for _, r in pairs(e.rsvps or {}) do
                if r.status == "yes" then going[#going + 1] = H.colored(r.name, r.class)
                elseif r.status == "wait" then standby[#standby + 1] = H.colored(r.name, r.class) end
            end
            local lines = {}
            if #going > 0 then lines[#lines + 1] = K.LABEL .. L["Going:"] .. "|r " .. H.names(going, 8) end
            if #standby > 0 then lines[#lines + 1] = K.LABEL .. L["Standby:"] .. "|r " .. H.names(standby, 8) end
            if #lines > 0 then listText = table.concat(lines, "\n") end
        end
        if listText then
            c.list:ClearAllPoints(); c.list:SetPoint("TOPLEFT", 18, -y); c.list:SetWidth(inner - (c.gameB:IsShown() and 200 or 0))
            c.list:SetText(listText); c.list:SetSpacing(3)
            y = y + (c.list:GetStringHeight() or 16) + 8
        end

        -- allied requests waiting for an officer
        local pending = (not ally and GuildOS:IsOfficer() and CAL().AlliancePending) and CAL():AlliancePending(e) or {}
        if #pending > 0 then
            c.pendHead:ClearAllPoints(); c.pendHead:SetPoint("TOPLEFT", 18, -y)
            c.pendHead:SetText(string.format(L["Alliance requests (%d)"], #pending)); c.pendHead:Show()
            y = y + 24
            for j, p in ipairs(pending) do
                if j > 6 then break end
                local r = H.pendRow(c, j)
                r.no:ClearAllPoints(); r.no:SetPoint("TOPRIGHT", -14, -y)
                r.yes:ClearAllPoints(); r.yes:SetPoint("RIGHT", r.no, "LEFT", -6, 0)
                local evId, pKey = e.id, p.key
                r.no:SetScript("OnClick", function() CAL():DeclineAlliance(evId, pKey) end)
                r.yes:SetScript("OnClick", function() CAL():ApproveAlliance(evId, pKey) end)
                r.fs:ClearAllPoints(); r.fs:SetPoint("TOPLEFT", 18, -(y + 4)); r.fs:SetPoint("RIGHT", r.yes, "LEFT", -8, 0)
                r.fs:SetText(H.colored(p.name, p.class) .. "  " .. (p.level and tostring(p.level) or "") .. "  " .. roleLabel(p.role)
                    .. "  |cff9a9a9a" .. (p.guild or "?") .. "|r" .. ((p.note and p.note ~= "") and ("  |cffb9ab8e\"" .. p.note .. "\"|r") or ""))
                r.fs:Show(); r.no:Show(); r.yes:Show()
                y = y + 26
            end
        end
        return y + 10
    end

    ------------------------------------------------------------------ the draw
    function H.collect()
        local byDay = {}
        local function put(e) bucketEvent(byDay, e) end
        for _, e in pairs(CAL():GetEvents()) do if not e.canceled and e.when and CAL():VisibleToGuild(e) then put(e) end end
        if showAlly() and CAL().AllianceEvents then
            for _, e in ipairs(CAL():AllianceEvents()) do if e.when then put(e) end end
        end
        for _, list in pairs(byDay) do table.sort(list, function(a, b) return (a.when or 0) < (b.when or 0) end) end
        return byDay
    end

    function H.paintGrid(byDay)
        local gw = W.cellsArea:GetWidth() or 0
        local gh = W.cellsArea:GetHeight() or 0
        if gw < 50 then return end
        local y, m = S.y, S.m
        local dim = daysInMonth(y, m)
        local lead = firstWeekday(y, m) - 1
        local rows = math.ceil((lead + dim) / 7)
        local cw, ch = gw / 7, gh / rows
        for i = 1, 7 do W.wd[i]:ClearAllPoints(); W.wd[i]:SetPoint("CENTER", W.grid, "TOPLEFT", 8 + (i - 0.5) * cw, -21) end
        local todayKey = keyOfTs(GetServerTime())
        local prevDim = daysInMonth(m == 1 and y - 1 or y, m == 1 and 12 or m - 1)
        for idx = 1, 42 do
            if idx > rows * 7 then
                if W.cells[idx] then W.cells[idx]:Hide() end
            else
                local c = H.cell(idx)
                local col, row = (idx - 1) % 7, math.floor((idx - 1) / 7)
                c:ClearAllPoints(); c:SetPoint("TOPLEFT", math.floor(col * cw), -math.floor(row * ch))
                c:SetSize(math.floor((col + 1) * cw) - math.floor(col * cw), math.floor((row + 1) * ch) - math.floor(row * ch))
                c:Show()
                local d = idx - lead
                for _, ln in ipairs(c.lines) do ln.dot:Hide(); ln.fs:SetText("") end
                for _, t in ipairs(c.sel) do t:Hide() end
                if d < 1 or d > dim then
                    c.dkey = nil
                    c.num:SetText(d < 1 and (prevDim + d) or (d - dim))
                    c.num:SetTextColor(0.45, 0.42, 0.38)
                    c.bg:SetColorTexture(0, 0, 0, 0.25)
                else
                    local k = dayKey(y, m, d)
                    c.dkey = k
                    c.num:SetText(d)
                    local col2 = (k == todayKey) and K.GOLD or K.CREAM
                    c.num:SetTextColor(col2[1], col2[2], col2[3])
                    local selected = k == S.sel
                    if selected then
                        c.bg:SetColorTexture(0.10, 0.22, 0.38, 0.85)
                        for _, t in ipairs(c.sel) do t:Show() end
                    else
                        c.bg:SetColorTexture(0.05, 0.04, 0.03, 0.35)
                    end
                    local evs = byDay[k] or {}
                    local cap = math.max(1, math.floor((c:GetHeight() - 34) / 18))
                    local li = 0
                    local function put(color, text)
                        li = li + 1
                        local ln = c.lines[li]
                        if not ln then return end
                        ln.dot:ClearAllPoints(); ln.dot:SetPoint("TOPLEFT", 12, -(36 + (li - 1) * 18))
                        ln.dot:Show(); H.dotColor(ln.dot, color)
                        ln.fs:SetText(text); ln.fs:SetTextColor(color.r * 1.15, color.g * 1.15, color.b * 1.15)
                    end
                    for n, e in ipairs(evs) do
                        local left = cap - li
                        local restAfter = #evs - n
                        local need = (restAfter > 0) and 3 or 2
                        if left >= need or (left >= 2 and restAfter == 0) then
                            local ec = eventColor(e)
                            put(ec, e._cont and L["Continues"] or clockTs(e.when)); put(ec, (e.guild and "[A] " or "") .. (e.title or ""))
                        elseif left >= 1 then
                            put({ r = 0.6, g = 0.58, b = 0.52 }, string.format(L["+%d more"], #evs - n + 1))
                            break
                        else break end
                    end
                end
            end
        end
    end

    function H.paintDay(byDay)
        local sel = S.sel
        local canCreate = GuildOS:MayCreateEvents() and #CAL():CreatableKinds() > 0
        W.newB:SetShown(canCreate and sel ~= nil)
        if sel then
            local yy, mm, dd = math.floor(sel / 10000), math.floor((sel % 10000) / 100), sel % 100
            W.dayTitle:SetText(H.longDate(noon(yy, mm, dd)))
        else W.dayTitle:SetText(L["Select a day"]) end
        local evs = (sel and byDay[sel]) or {}
        local ctx = { roles = S.roles }
        local GC = GuildOS.GameCalendar
        ctx.GC = GC
        ctx.gameOn = GC ~= nil and GuildOS.Compat.CalendarAvailable()
        if ctx.gameOn then
            GuildOS.Compat.CalendarRequest()
            local now = GetServerTime()
            ctx.gameEvents = GuildOS.Compat.CalendarGuildEvents(now - GC.GRACE - 86400, now + (GC.WINDOW_DAYS + 1) * 86400)
            ctx.inbox = GuildOS.CompanionImport and GuildOS.CompanionImport:InboxInfo()
        end
        local width = (child:GetWidth() or 500) - 4
        local y = 0
        for i, e in ipairs(evs) do
            local c = H.card(i)
            ctx.comp = nil
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", 0, -y); c:SetWidth(width)
            local ok, h = pcall(H.paintCard, c, e, width, ctx)
            if not ok then c.head:SetText("|cffff5555" .. tostring(h) .. "|r"); h = 60 end
            c:SetHeight(h); c:Show()
            y = y + h + 10
        end
        for i = #evs + 1, #W.cards do W.cards[i]:Hide() end
        W.none:SetShown(#evs == 0)
        W.none:SetText(canCreate and L["No events. Use New Event to add one."] or L["No events this day."])
        child:SetHeight(math.max(1, y))
    end

    function f.Render()
        if not f:IsVisible() then return end
        local Wd = f:GetWidth() or 1200
        W.grid:SetWidth(math.floor((Wd - 36) * 0.57))
        W.month:SetText(GuildOS:LocalDate("%B", noon(S.y, S.m, 1)) .. "   " .. S.y)
        W.allyTick:SetShown(showAlly())
        local inPact = GuildOS.Alliance and GuildOS.Alliance:Get() ~= nil
        W.allyB:SetShown(inPact and true or false)
        if W.legend[1] then
            W.legend[1][1]:ClearAllPoints()
            if inPact then W.legend[1][1]:SetPoint("LEFT", W.allyB, "RIGHT", 10, 0) else W.legend[1][1]:SetPoint("LEFT", W.tplB, "RIGHT", 22, 0) end
        end
        local byDay = H.collect()
        local ok, err = pcall(H.paintGrid, byDay)
        if not ok then W.month:SetText("|cffff5555" .. tostring(err) .. "|r") end
        ok, err = pcall(H.paintDay, byDay)
        if not ok then W.none:SetText("|cffff5555" .. tostring(err) .. "|r"); W.none:Show() end
    end

    S.roles = {}
    local t = date("*t", GetServerTime())
    S.y, S.m, S.sel = t.year, t.month, dayKey(t.year, t.month, t.day)
    W.prev:SetScript("OnClick", function() S.m = S.m - 1; if S.m < 1 then S.m = 12; S.y = S.y - 1 end; f.Render() end)
    W.next:SetScript("OnClick", function() S.m = S.m + 1; if S.m > 12 then S.m = 1; S.y = S.y + 1 end; f.Render() end)
    W.today:SetScript("OnClick", function()
        local n = date("*t", GetServerTime())
        S.y, S.m, S.sel = n.year, n.month, dayKey(n.year, n.month, n.day)
        f.Render()
    end)
    -- templates: a picker window. Each template shows what it fills in; Use starts a new event on the chosen day
    -- from it; Delete asks first and can be undone until the window closes. Templates are this account's own.
    local function tplPicker(anchor)
        local P = W.tplPick
        if not P then
            P = CreateFrame("Frame", "OutlawOSTemplatePicker", UIParent, "BackdropTemplate")
            P:SetFrameStrata("DIALOG"); P:SetToplevel(true); P:EnableMouse(true); P:SetClampedToScreen(true)
            P:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            P:SetBackdropColor(0.03, 0.05, 0.09, 0.98); P:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
            tinsert(UISpecialFrames, "OutlawOSTemplatePicker")
            P.title = H.T(P, 20, K.CREAM, "serifBold"); P.title:SetPoint("TOPLEFT", 16, -12); P.title:SetText(L["Event Templates"])
            P.sub = H.T(P, 12, { 0.70, 0.66, 0.58 }, "italic"); P.sub:SetPoint("TOPLEFT", 16, -38); P.sub:SetWidth(440); P.sub:SetWordWrap(true)
            P.close = H.btn(P, 28, 26, "ld_btn_dark", "X", 14); P.close:SetPoint("TOPRIGHT", -8, -8)
            P.close:SetScript("OnClick", function() P:Hide() end)
            P.foot = H.T(P, 11, { 0.62, 0.58, 0.50 }, "italic"); P.foot:SetWidth(440); P.foot:SetWordWrap(true)
            P.undo = H.btn(P, 90, 24, "ld_btn_gold", "Undo", 13)
            P.rows = {}
            P:SetScript("OnHide", function() P.lastDeleted = nil end)
            W.tplPick = P
        end
        local all = CAL():Templates()
        local names = {}
        for n in pairs(all) do names[#names + 1] = n end
        table.sort(names)
        P.sub:SetText("Click Use to start a new event" .. (S.sel and " on the selected day" or "") .. " with a template's details filled in. Hover one to see everything it sets.")
        for _, r in ipairs(P.rows) do r:Hide() end
        local y = 70
        local function kindText(t)
            local k = t.kind and (CAL().KindLabel and CAL():KindLabel(t.kind) or t.kind) or "Event"
            local bits = { k }
            local x = type(t.extra) == "table" and t.extra or {}
            if x.location and x.location ~= "" then bits[#bits + 1] = x.location end
            if tonumber(x.remind) then bits[#bits + 1] = "reminder " .. math.floor(tonumber(x.remind) / 60) .. " min before" end
            if tonumber(t.size) then bits[#bits + 1] = (tonumber(t.size) == 0) and "no size limit" or (t.size .. " players") end
            return table.concat(bits, "  \194\183  ")
        end
        for i, n in ipairs(names) do
            local t = all[n]
            local r = P.rows[i]
            if not r then
                r = CreateFrame("Button", nil, P); r:SetHeight(48)
                r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 0.9, 0.6, 0.04)
                local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.9, 0.6, 0.07)
                r.name = H.T(r, 16, K.CREAM, "serifBold"); r.name:SetPoint("TOPLEFT", 10, -6); r.name:SetWidth(270)
                r.info = H.T(r, 11, { 0.70, 0.66, 0.58 }); r.info:SetPoint("TOPLEFT", 10, -27); r.info:SetWidth(270)
                r.use = H.btn(r, 70, 28, "ld_btn_gold", "Use", 14); r.use:SetPoint("RIGHT", -88, 0)
                r.del = H.btn(r, 74, 28, "ld_btn_dark", "Delete", 13); r.del:SetPoint("RIGHT", -8, 0)
                P.rows[i] = r
            end
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 12, -y); r:SetPoint("TOPRIGHT", -12, -y)
            r.name:SetText(n); r.info:SetText(kindText(t))
            local function use()
                P:Hide()
                openEditor(S.sel or keyOfTs(GetServerTime()), nil)
                if editor and editor.LoadTemplate then editor.LoadTemplate(n) end
            end
            r:SetScript("OnClick", use); r.use:SetScript("OnClick", use)
            r:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(n, 1, 0.82, 0.2)
                GameTooltip:AddLine(kindText(t), 1, 1, 1, true)
                if t.note and t.note ~= "" then GameTooltip:AddLine(t.note, 0.85, 0.85, 0.85, true) end
                GameTooltip:AddLine("Click to start an event from it.", 0.25, 1, 0.25); GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            r.del:SetScript("OnClick", function()
                StaticPopupDialogs["OUTLAWOS_TPL_DELETE"] = {
                    text = "Delete the template \"%s\"?\n\nThis removes only your copy. Other officers keep theirs.",
                    button1 = "Delete", button2 = CANCEL or "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
                    OnAccept = function(_, data)
                        local cur = CAL():Templates()[data]
                        if cur then P.lastDeleted = { name = data, t = cur } end
                        CAL():DeleteTemplate(data)
                        GuildOS:Print(string.format(L["Deleted template \"%s\"."], data))
                        if P:IsShown() then tplPicker(anchor) end
                    end,
                }
                StaticPopup_Show("OUTLAWOS_TPL_DELETE", n, nil, n)
            end)
            r:Show()
            y = y + 52
        end
        if #names == 0 then
            P.foot:ClearAllPoints(); P.foot:SetPoint("TOPLEFT", 16, -y)
            P.foot:SetText("No templates yet. Fill in an event, then click Save as template in the event window.")
            y = y + 30
        else
            P.foot:ClearAllPoints(); P.foot:SetPoint("TOPLEFT", 16, -(y + 4))
            P.foot:SetText("To add one: fill in an event, then click Save as template in the event window.")
            y = y + 30
        end
        if P.lastDeleted then
            P.undo:ClearAllPoints(); P.undo:SetPoint("TOPRIGHT", -14, -(y - 2)); P.undo:Show()
            P.undo.label:SetText("Undo delete")
            P.undo:Fit(110)
            P.undo:SetScript("OnClick", function()
                local ld = P.lastDeleted
                if ld then CAL():Templates()[ld.name] = ld.t; GuildOS:Print("Template \"" .. ld.name .. "\" is back.") end
                P.lastDeleted = nil
                tplPicker(anchor)
            end)
            y = y + 30
        else
            P.undo:Hide()
        end
        P:SetSize(480, y + 10)
        P:ClearAllPoints(); P:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
        P:Show(); P:Raise()
    end
    W.tplB:SetScript("OnClick", function(self)
        if W.tplPick and W.tplPick:IsShown() then W.tplPick:Hide() return end
        tplPicker(self)
    end)

    panel.ApplyFilter = function(when)
        local d = date("*t", when)
        S.y, S.m, S.sel = d.year, d.month, dayKey(d.year, d.month, d.day)
        f.Render()
    end
    f:SetScript("OnSizeChanged", function() f.Render() end)
    f:SetScript("OnShow", function()
        f.Render(); C_Timer.After(0.05, f.Render)
        if GuildOS.Aux then pcall(GuildOS.Aux.Sx, GuildOS.Aux, f) end
    end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(f, function() f.Render() end) end
    if GuildOS.Calendar then
        GuildOS.Calendar.uiRefresh = function() if panel:IsShown() then f.Render() end end
    end
    C_Timer.After(0.05, f.Render)
    return f.Render
end

function GuildOS:CreateCalendarSub(panel)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then
        return GuildOS:CreateCalendarSubArt(panel)
    end
    local f = CreateFrame("Frame", nil, panel)
    f:SetAllPoints(panel)

    -- Month navigation. The month is the screen's first section title; it is as wide as its name, so
    -- the ">" sits right after it rather than a fixed 170px away (#371).
    local prevBtn = UI:CreateButton(f, "<", 26, 22)
    prevBtn:SetPoint("TOPLEFT", GRID_X, NAV_Y)
    local monthLabel = UI:CreateSectionTitle(f, "", true)
    monthLabel:SetPoint("LEFT", prevBtn, "RIGHT", GAP, 0)
    local nextBtn = UI:CreateButton(f, ">", 26, 22)
    nextBtn:SetPoint("LEFT", monthLabel, "RIGHT", GAP, 0)
    local todayBtn = UI:CreateButton(f, L["Today"], 60, 22)
    todayBtn:SetPoint("LEFT", nextBtn, "RIGHT", 12, 0)
    local syncBtn = UI:CreateButton(f, "Sync", 60, 22)
    syncBtn:SetPoint("LEFT", todayBtn, "RIGHT", 6, 0)
    syncBtn:SetScript("OnClick", function() if GuildOS.Calendar then GuildOS.Calendar:SyncNow() end end)

    -- Weekday headers: the grid's column labels (repositioned in Render to match the grid width)
    f.wdFS = {}
    for i = 1, COLS do
        f.wdFS[i] = UI:CreateHeaderText(f, WEEKDAYS[i])
    end

    -- Day cells
    f.cells = {}
    for idx = 1, COLS * ROWS do
        local cell = CreateFrame("Button", nil, f, "BackdropTemplate")
        cell:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(cell) })
        cell.dayFS = cell:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(cell.dayFS, 12)
        cell.dayFS:SetPoint("TOPLEFT", 4, -3)
        cell.evtFS = cell:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(cell.evtFS, 10)
        cell.evtFS:SetPoint("BOTTOMLEFT", 3, 3)
        cell.evtFS:SetPoint("BOTTOMRIGHT", -3, 3)
        cell.evtFS:SetJustifyH("LEFT"); cell.evtFS:SetWordWrap(false)
        cell.evt2FS = cell:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(cell.evt2FS, 10)
        cell.evt2FS:SetPoint("BOTTOMLEFT", 3, 17)
        cell.evt2FS:SetPoint("BOTTOMRIGHT", -3, 17)
        cell.evt2FS:SetJustifyH("LEFT"); cell.evt2FS:SetWordWrap(false)
        -- A bar down the left edge in the colour of the day's first event (polish: the grid reads at a glance).
        cell.accent = cell:CreateTexture(nil, "OVERLAY")
        cell.accent:SetWidth(3)
        cell.accent:SetPoint("TOPLEFT", 0, 0)
        cell.accent:SetPoint("BOTTOMLEFT", 0, 0)
        cell.accent:Hide()
        cell:SetScript("OnClick", function(self2)
            if self2.dkey then f.selectedKey = self2.dkey; f.Render() end
        end)
        f.cells[idx] = cell
    end

    -- Detail area (below the grid): the selected day is a section of its own, its rule 12px over it,
    -- with room for that rule under the grid (#371).
    local DET_Y = GRID_Y - ROWS * CELL_H - 20
    local detailLabel = UI:CreateSectionTitle(f, "")
    detailLabel:SetPoint("TOPLEFT", GRID_X, DET_Y)

    -- Officer "New Event" button, beside the day it adds to: opens the editor popup for the selected day.
    local newBtn = UI:CreateButton(f, L["New Event"], 100, 20)
    newBtn:SetPoint("LEFT", detailLabel, "RIGHT", 12, 0)
    newBtn:SetScript("OnClick", function()
        if f.selectedKey then openEditor(f.selectedKey, nil) end
    end)
    f.newBtn = newBtn

    -- Event list holder (scrollable), fills the rest of the panel
    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", detailLabel, "BOTTOMLEFT", 0, -12)
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    f.holder = holder
    local holderBg = holder:CreateTexture(nil, "BACKGROUND")
    holderBg:SetAllPoints()
    holderBg:SetColorTexture(C.well.r, C.well.g, C.well.b, 0.35)
    local scrollFrame, scrollChild = UI:CreateScrollFrame(holder, "GuildOSCalendarScroll")
    scrollFrame:SetPoint("TOPLEFT", 0, -5)   -- 5px of air at the top, so the first event's title is not clipped
    scrollFrame:SetPoint("BOTTOMRIGHT", 0, 0)   -- fills the rest of the holder; at 0x0 the viewport would clip all content
    -- The child keeps the list's width, less the bar's gutter; the rows hang from both its top corners.
    UI:BindScrollChildWidth(scrollFrame, scrollChild)
    f.child = scrollChild

    ------------------------------------------------------------------
    -- Render (grid sizes to the current panel width)
    ------------------------------------------------------------------
    function f.Render()
        local W = f:GetWidth()
        if not W or W < 120 then W = 1000 end
        -- Wide enough, the day list sits beside the grid in a column of its own, and the grid takes the
        -- panel's height; narrow, the list goes under the grid as before.
        local H = f:GetHeight() or 0
        local side = W >= 780
        local gridW = side and math.floor(W * 0.6) or W
        local rightW = W - gridW - GAP * 2
        local cellW = math.floor((gridW - GRID_X - GAP) / COLS)
        local cellH = CELL_H
        if side and H > 300 then
            cellH = math.max(CELL_H, math.min(64, math.floor((H + GRID_Y - GAP) / ROWS)))
        end
        f.detailW = side and rightW or W

        monthLabel:SetText(GuildOS:LocalDate(L["%b %Y"], noon(f.viewYear, f.viewMonth, 1)))

        for i = 1, COLS do
            f.wdFS[i]:ClearAllPoints()
            f.wdFS[i]:SetPoint("TOPLEFT", GRID_X + (i - 1) * cellW + 4, WD_Y)
        end

        -- Bucket events by day.
        local byDay = {}
        for _, e in pairs(CAL():GetEvents()) do
            if not e.canceled and CAL():VisibleToGuild(e) then bucketEvent(byDay, e) end
        end

        local dim = daysInMonth(f.viewYear, f.viewMonth)
        local lead = firstWeekday(f.viewYear, f.viewMonth) - 1
        local todayKey = keyOfTs(GetServerTime())

        for idx = 1, COLS * ROWS do
            local col = (idx - 1) % COLS
            local row = math.floor((idx - 1) / COLS)
            local cell = f.cells[idx]
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", GRID_X + col * cellW, GRID_Y - row * cellH)
            cell:SetSize(cellW - 2, cellH - 2)

            local dayNum = idx - lead
            -- Flat cells with a 1px line; the selected day and today take a 1px gold border and no
            -- gold fill, the selected one on the selected-row surface (#371).
            if dayNum < 1 or dayNum > dim then
                cell.dayFS:SetText(""); cell.evtFS:SetText(""); cell.evt2FS:SetText(""); cell.dkey = nil; cell.accent:Hide()
                cell:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0)
                cell:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 0.4)
            else
                local k = dayKey(f.viewYear, f.viewMonth, dayNum)
                cell.dkey = k
                cell.dayFS:SetText(dayNum)
                local dc = (k == todayKey) and C.gold or C.text
                cell.dayFS:SetTextColor(dc.r, dc.g, dc.b)
                local evs = byDay[k]
                if evs then
                    table.sort(evs, function(a, b) return a.when < b.when end)
                    local function line(e) return (e._cont and "" or date("%H:%M ", e.when)) .. (e.title or "") end
                    local kc = eventColor(evs[1])
                    if #evs == 1 then
                        cell.evt2FS:SetText("")
                        cell.evtFS:SetText(line(evs[1]))
                        cell.evtFS:SetTextColor(kc.r, kc.g, kc.b)
                    else
                        -- Two lines, the first on top; a third event is counted, not listed.
                        cell.evt2FS:SetText(line(evs[1]))
                        cell.evt2FS:SetTextColor(kc.r, kc.g, kc.b)
                        if #evs > 2 then
                            cell.evtFS:SetText("+" .. (#evs - 1) .. " more")
                            cell.evtFS:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
                        else
                            local k2 = eventColor(evs[2])
                            cell.evtFS:SetText(line(evs[2]))
                            cell.evtFS:SetTextColor(k2.r, k2.g, k2.b)
                        end
                    end
                    cell.accent:SetColorTexture(kc.r, kc.g, kc.b, 1)
                    cell.accent:Show()
                else
                    cell.evt2FS:SetText(""); cell.evtFS:SetText("")
                    cell.accent:Hide()
                end
                local fill = (k == f.selectedKey) and C.popup or C.well
                local edge = (k == f.selectedKey or k == todayKey) and C.gold or C.line
                cell:SetBackdropColor(fill.r, fill.g, fill.b, 1)
                cell:SetBackdropBorderColor(edge.r, edge.g, edge.b, 1)
            end
        end

        -- The day list: beside the grid as a panel, or under the grid as a quiet well.
        detailLabel:ClearAllPoints()
        if side then
            detailLabel:SetPoint("TOPLEFT", GRID_X + gridW + GAP * 2, NAV_Y)
            holderBg:SetColorTexture(C.popup.r, C.popup.g, C.popup.b, 0.9)
        else
            detailLabel:SetPoint("TOPLEFT", GRID_X, GRID_Y - ROWS * cellH - 20)
            holderBg:SetColorTexture(C.well.r, C.well.g, C.well.b, 0.35)
        end
        f.RenderDetail(byDay)
    end

    ------------------------------------------------------------------
    -- Detail for the selected day
    ------------------------------------------------------------------
    function f.RenderDetail(byDay)
        local isOfficer = GuildOS:IsOfficer()
        -- The guild's ranks (issue #283), and a kind left open to this one (#308).
        local canCreate = GuildOS:MayCreateEvents() and #CAL():CreatableKinds() > 0
        local sel = f.selectedKey
        if sel then
            local y = math.floor(sel / 10000); local m = math.floor((sel % 10000) / 100); local d = sel % 100
            detailLabel:SetText(GuildOS:LocalDate(L["%A, %d %b %Y"], noon(y, m, d)))
        else
            detailLabel:SetText(L["Select a day"])
        end
        f.newBtn:SetShown(canCreate and sel ~= nil)

        local child = f.child
        for _, c in pairs({ child:GetChildren() }) do c:Hide() end
        for _, r in pairs({ child:GetRegions() }) do r:Hide() end

        -- A line that wraps hangs from both of the list's top corners, never from a width read while
        -- the tab may be hidden (#371).
        local function across(fs, y)
            fs:SetPoint("TOPLEFT", 0, -y)
            fs:SetPoint("TOPRIGHT", 0, -y)
            fs:SetJustifyH("LEFT")
        end
        local soft = C.textSoft

        local evs = (sel and byDay and byDay[sel]) or {}
        local yy = 0
        -- The game's own calendar (guildos-web specs/075, #263), read once for the day's raids from the
        -- site: its guild events over the inbox's window, and the inbox. WoW: Forever only.
        local GC = GuildOS.GameCalendar
        local gameOn = GC ~= nil and GuildOS.Compat.CalendarAvailable()
        local gameEvents, inbox   -- gameEvents stays nil until the game has read its calendar
        if gameOn then
            GuildOS.Compat.CalendarRequest()
            local now = GetServerTime()
            gameEvents = GuildOS.Compat.CalendarGuildEvents(now - GC.GRACE - 86400, now + (GC.WINDOW_DAYS + 1) * 86400)
            inbox = GuildOS.CompanionImport and GuildOS.CompanionImport:InboxInfo()
        end
        -- Per-day render is wrapped so a single malformed event can't blank the
        -- whole list; any failure is surfaced inline instead.
        local okAll, errAll = pcall(function()
        for _, e in ipairs(evs) do
            local comp = CAL():GetComposition(e)
            local mine = CAL():MyRsvp(e)

            -- The kind keeps its colour: it is the same one the grid marks the day with.
            local tag = tint("[" .. kindLabel(e.kind) .. "]", eventColor(e)) .. " "
            -- Shared events carry a mark so an officer can see what is exposed
            -- without opening each one. Marking the SHARED ones (not the
            -- private ones) because exposure is the state that wants attention.
            -- An [A] rather than a globe glyph: the skin fonts have no symbol
            -- coverage and unicode marks render as a box in these fonts. In the
            -- text colour, not gold: gold is the selection's (#371).
            local shareMark = e.allianceOnly and "  [A only]" or e.shareAlliance and "  [A]" or ""
            local inSeries = type(e.series) == "table"
            local repMark = inSeries and ("  " .. tint(L["(repeats)"], soft)) or ""
            if yy > 0 then
                -- A rule in the event's colour between two events, so each reads as its own block.
                local ec = eventColor(e)
                local rule = child:CreateTexture(nil, "ARTWORK")
                rule:SetColorTexture(ec.r, ec.g, ec.b, 0.45)
                rule:SetHeight(1)
                rule:SetPoint("TOPLEFT", 0, -(yy + 2))
                rule:SetPoint("TOPRIGHT", 0, -(yy + 2))
                yy = yy + 10
            end
            local head = UI:CreateText(child, tint((e._cont and L["Continues"] or timeWithServer(e.when)) .. " ", C.gold) .. tag .. (e.title or "") .. "  "
                .. tint(e.size == 0 and "" or ("(" .. (e.size or DEFAULT_SIZE) .. ")"), soft) .. shareMark .. repMark,
                12, C.text.r, C.text.g, C.text.b)
            head:SetPoint("TOPLEFT", 0, -yy)
            head:SetJustifyH("LEFT")   -- was centred in its box, so the title sat in from the left edge
            -- Room for the action buttons at the right: a long title wraps before it reaches them.
            head:SetWidth(math.max(160, (f.detailW or 600) - 270))
            head:SetWordWrap(true)
            if CAL():MayManage(e) then
                local ev = e
                local delBtn = UI:CreateButton(child, L["Delete"], 58, 18)
                delBtn:SetPoint("TOPRIGHT", 0, -yy)
                delBtn:SetScript("OnClick", function() confirmDelete(ev) end)
                local editBtn = UI:CreateButton(child, L["Edit"], 48, 18)
                editBtn:SetPoint("RIGHT", delBtn, "LEFT", -6, 0)
                editBtn:SetScript("OnClick", function() openEditor(nil, ev) end)
                local copyBtn = UI:CreateButton(child, L["Copy"], 48, 18)
                copyBtn:SetPoint("RIGHT", editBtn, "LEFT", -6, 0)
                copyBtn:SetScript("OnClick", function() openEditor(nil, ev, true) end)
                if inSeries then
                    -- This date and every later one of the series go (#267).
                    local endBtn = UI:CreateButton(child, L["End series"], 80, 18)
                    endBtn:SetPoint("RIGHT", copyBtn, "LEFT", -6, 0)
                    endBtn:SetScript("OnClick", function() confirmEndSeries(ev) end)
                end
            end
            yy = yy + math.max(20, (head:GetStringHeight() or 14) + 6)

            local compFS = UI:CreateText(child, e.noRole
                and string.format(L["%d going, %d tentative"], comp.yes, comp.tentative)
                or string.format(L["Tanks %d, Heals %d, DPS %d  (%d going, %d tentative)"],
                    comp.roles.TANK, comp.roles.HEALER, comp.roles.DPS, comp.yes, comp.tentative),
                11, soft.r, soft.g, soft.b)
            compFS:SetPoint("TOPLEFT", 0, -yy)
            yy = yy + 18

            -- What the event asks of its people: where, who leads, the level, the spots, the sign-ups and
            -- the reminder. Each line is shown only when the event sets it.
            local facts = {}
            do local lf = CAL().LengthFact(e); if lf then facts[#facts + 1] = L["Lasts: "] .. lf end end
            if e.location and e.location ~= "" then facts[#facts + 1] = L["Where: "] .. e.location end
            local who = {}
            if e.lead and e.lead ~= "" then who[#who + 1] = L["Lead: "] .. e.lead end
            if e.coHost and e.coHost ~= "" then who[#who + 1] = L["Co-host: "] .. e.coHost end
            if #who > 0 then facts[#facts + 1] = table.concat(who, "  -  ") end
            if e.level then facts[#facts + 1] = string.format(L["Level %d+"], e.level) end
            if e.slots and not e.noRole then
                local spots = {}
                for _, r in ipairs({ "TANK", "HEALER", "DPS" }) do
                    if e.slots[r] then spots[#spots + 1] = roleLabel(r) .. " " .. (comp.roles[r] or 0) .. "/" .. e.slots[r] end
                end
                if #spots > 0 then facts[#facts + 1] = L["Spots: "] .. table.concat(spots, ", ") end
            end
            if e.closeLead then
                local closeAt = (e.when or 0) - e.closeLead
                if GetServerTime() >= closeAt then
                    facts[#facts + 1] = L["Sign-ups are closed."]
                else
                    facts[#facts + 1] = string.format(L["Sign-ups close %s."], GuildOS:LocalDate("%a %d %b %H:%M", closeAt))
                end
            end
            if e.remind then facts[#facts + 1] = L["Reminder: "] .. remindText(e.remind) end
            for _, line in ipairs(facts) do
                local factFS = UI:CreateText(child, line, 11, soft.r, soft.g, soft.b)
                factFS:SetPoint("TOPLEFT", 0, -yy)
                factFS:SetWidth(math.max(160, (f.detailW or 600) - 28))
                factFS:SetJustifyH("LEFT")
                factFS:SetWordWrap(true)
                if factFS.SetMaxLines then factFS:SetMaxLines(0) end
                yy = yy + math.max(14, (factFS:GetStringHeight() or 12) + 4)
            end

            if e.note and e.note ~= "" then
                -- The whole description, wrapped to the list's width: it used to stop at the first line
                -- with "...". The width is set outright so the height read below is the wrapped one.
                local noteFS = UI:CreateText(child, e.note, 11, soft.r, soft.g, soft.b)
                noteFS:SetPoint("TOPLEFT", 0, -yy)
                noteFS:SetWidth(math.max(160, (f.detailW or 600) - 28))
                noteFS:SetJustifyH("LEFT")
                noteFS:SetWordWrap(true)
                if noteFS.SetMaxLines then noteFS:SetMaxLines(0) end
                yy = yy + math.max(14, (noteFS:GetStringHeight() or 12) + 6)
            end

            if CAL():IsWebEvent(e) then
                -- Planned on the site, so signing up happens there: the game shows the site's
                -- answers and no buttons of its own. A second list here was a second answer to
                -- the same question, empty, and it never reached the site (#146).
                -- With when the list is from: a member who was offline when it was sent keeps the
                -- last one they got.
                local where = L["Sign up in Discord or on the website."]
                if (tonumber(e.signupsAt) or 0) > 0 then
                    where = where .. " " .. string.format(L["(as of %s)"], GuildOS:LocalDate("%a %H:%M", e.signupsAt))
                end
                local whereFS = UI:CreateText(child, where, 11, soft.r, soft.g, soft.b)
                whereFS:SetPoint("TOPLEFT", 0, -yy)
                yy = yy + 16
                -- Whether it is in the game's own calendar, and for an officer the click that changes it.
                if gameOn then
                    local view = GC:ViewFor(e, gameEvents, inbox)
                    if view.text then
                        local stateFS = UI:CreateText(child, view.text, 11, soft.r, soft.g, soft.b)
                        stateFS:SetPoint("TOPLEFT", 0, -yy)
                        if view.action then
                            local evId, action = e.id, view.action
                            local gameBtn = UI:CreateButton(child, view.label, 200, 18)
                            gameBtn:SetPoint("TOPRIGHT", 0, -yy)
                            gameBtn:SetScript("OnClick", function() GC:Act(evId, action) end)
                        end
                        yy = yy + 20
                    end
                end
                -- An allied seat is approved in the game, and goes with the ones coming.
                local answers = CAL():WebSignups(e)
                for _, r in pairs(e.rsvps or {}) do
                    if r.ally and r.status == "yes" then
                        answers[#answers + 1] = { name = GuildOS:SanitizeUserText(r.name or "?", 48), class = r.class, status = "yes" }
                    end
                end
                for _, line in ipairs({
                    { "yes", L["Going: "] }, { "pending", L["Awaiting approval: "] },
                    { "tentative", L["Tentative: "] }, { "wait", L["Standby: "] }, { "no", L["Absent: "] },
                }) do
                    local names = {}
                    for _, s in ipairs(answers) do
                        if s.status == line[1] then
                            local cr, cg, cb = GuildOS:GetClassColor(s.class)
                            names[#names + 1] = string.format("|cff%02x%02x%02x%s|r", cr * 255, cg * 255, cb * 255, s.name)
                        end
                    end
                    if #names > 0 then
                        local fs = UI:CreateText(child, line[2] .. table.concat(names, ", "), 11, soft.r, soft.g, soft.b)
                        across(fs, yy)
                        yy = yy + math.max(14, (fs:GetStringHeight() or 12) + 4)
                    end
                end
            else
                local id = e.id
                local roleBtn = UI:CreateButton(child, roleLabel((mine and mine.role) or "DPS"), e.noRole and 1 or 66, 18)
                roleBtn:SetPoint("TOPLEFT", 0, -yy)
                roleBtn.role = (mine and mine.role) or "DPS"
                if e.noRole then roleBtn:Hide(); roleBtn:SetWidth(1) end   -- no role to pick: it only anchors the answer buttons
                roleBtn:SetScript("OnClick", function()
                    local i = 1
                    for j, v in ipairs(ROLES) do if v == roleBtn.role then i = j break end end
                    roleBtn.role = ROLES[(i % #ROLES) + 1]
                    roleBtn.label:SetText(roleLabel(roleBtn.role))
                end)
                -- Chained, so a label that grew its button pushes the next one (issue #28). My answer
                -- is the selected one of the three, marked as every selection is (#371).
                local function rsvpBtn(text, status, anchor, xoff)
                    local b = UI:CreateButton(child, text, 64, 18)
                    b:SetPoint("LEFT", anchor, "RIGHT", (anchor == roleBtn and e.noRole) and 0 or xoff, 0)
                    UI:SetSelected(b, mine and mine.status == status)
                    b:SetScript("OnClick", function() CAL():Rsvp(id, status, (not e.noRole) and roleBtn.role or nil) end)
                    return b
                end
                local goingBtn = rsvpBtn(L["Going"],     "yes",       roleBtn,  8)
                local tentBtn  = rsvpBtn(L["Tentative"], "tentative", goingBtn, 4)
                rsvpBtn(L["Absent"],    "no",        tentBtn,  4)
                yy = yy + 24

                local going = {}
                for _, r in pairs(e.rsvps or {}) do
                    if r.status == "yes" then
                        local cr, cg, cb = GuildOS:GetClassColor(r.class)
                        going[#going + 1] = string.format("|cff%02x%02x%02x%s|r", cr * 255, cg * 255, cb * 255, r.name or "?")
                    end
                end
                if #going > 0 then
                    local goFS = UI:CreateText(child, L["Going: "] .. table.concat(going, ", "), 11, soft.r, soft.g, soft.b)
                    across(goFS, yy)
                    yy = yy + math.max(14, (goFS:GetStringHeight() or 12) + 4)
                end
                local standby = {}
                for _, r in pairs(e.rsvps or {}) do
                    if r.status == "wait" then standby[#standby + 1] = r.name or "?" end
                end
                if #standby > 0 then
                    local sbFS = UI:CreateText(child, L["Standby: "] .. table.concat(standby, ", "), 11, soft.r, soft.g, soft.b)
                    across(sbFS, yy)
                    yy = yy + math.max(14, (sbFS:GetStringHeight() or 12) + 4)
                end
            end

            -- Cross-guild signup queue. Officers only: the request already
            -- reached only ambassadors, and seating is an officer action.
            local pending = isOfficer and CAL().AlliancePending and CAL():AlliancePending(e) or {}
            if #pending > 0 then
                -- The queue's own column label, not gold (#371).
                local hdr = UI:CreateHeaderText(child, string.format(L["ALLIANCE PENDING (%d)"], #pending))
                hdr:SetPoint("TOPLEFT", 0, -yy)
                yy = yy + 16
                for _, p in ipairs(pending) do
                    local cr, cg, cb = GuildOS:GetClassColor(p.class)
                    local line = string.format("|cff%02x%02x%02x%s|r  %s  %s  %s",
                        cr * 255, cg * 255, cb * 255, p.name or "?",
                        p.level and tostring(p.level) or "", roleLabel(p.role), tint(p.guild or "?", soft))
                    if p.note and p.note ~= "" then
                        line = line .. "  " .. tint("\"" .. p.note .. "\"", C.label)
                    end
                    local evId, pKey = e.id, p.key
                    local noBtn = UI:CreateButton(child, L["Decline"], 62, 18)
                    noBtn:SetPoint("TOPRIGHT", 0, -yy + 2)
                    noBtn:SetScript("OnClick", function() CAL():DeclineAlliance(evId, pKey) end)
                    local yesBtn = UI:CreateButton(child, L["Approve"], 62, 18)
                    yesBtn:SetPoint("RIGHT", noBtn, "LEFT", -6, 0)
                    yesBtn:SetScript("OnClick", function() CAL():ApproveAlliance(evId, pKey) end)

                    -- One line, stopping short of its two buttons.
                    local fs = UI:CreateText(child, line, 11, C.text.r, C.text.g, C.text.b)
                    fs:SetPoint("TOPLEFT", 0, -yy)
                    fs:SetPoint("TOPRIGHT", yesBtn, "TOPLEFT", -GAP, -2)
                    fs:SetJustifyH("LEFT")
                    fs:SetWordWrap(false)

                    yy = yy + 20
                end
            end

            yy = yy + 12
        end
        end)
        if not okAll then
            local errFS = UI:CreateText(child, tostring(errAll), 11, C.danger.r, C.danger.g, C.danger.b)
            across(errFS, yy)
            yy = yy + math.max(40, (errFS:GetStringHeight() or 20) + 10)
        end

        if sel and #evs == 0 then
            local none = UI:CreateText(child, canCreate and L["No events. Use New Event to add one."] or L["No events this day."],
                12, soft.r, soft.g, soft.b)
            none:SetPoint("TOPLEFT", 0, 0)
        end
        child:SetHeight(math.max(1, yy))
    end

    prevBtn:SetScript("OnClick", function()
        f.viewMonth = f.viewMonth - 1
        if f.viewMonth < 1 then f.viewMonth = 12; f.viewYear = f.viewYear - 1 end
        f.Render()
    end)
    nextBtn:SetScript("OnClick", function()
        f.viewMonth = f.viewMonth + 1
        if f.viewMonth > 12 then f.viewMonth = 1; f.viewYear = f.viewYear + 1 end
        f.Render()
    end)
    todayBtn:SetScript("OnClick", function()
        local t = date("*t", GetServerTime())
        f.viewYear, f.viewMonth, f.selectedKey = t.year, t.month, dayKey(t.year, t.month, t.day)
        f.Render()
    end)

    -- Initial view = current month, today selected.
    local t = date("*t", GetServerTime())
    f.viewYear, f.viewMonth, f.selectedKey = t.year, t.month, dayKey(t.year, t.month, t.day)

    -- A deep link (the Now tab's raid) opens on that day, its events listed.
    panel.ApplyFilter = function(when)
        local d = date("*t", when)
        f.viewYear, f.viewMonth, f.selectedKey = d.year, d.month, dayKey(d.year, d.month, d.day)
        f.Render()
    end

    -- The grid and the day list re-lay out when the window changes size.
    f:SetScript("OnSizeChanged", function(_, w, h)
        if f._sizeW and math.abs(w - f._sizeW) < 4 and math.abs(h - f._sizeH) < 4 then return end
        f._sizeW, f._sizeH = w, h
        if f:IsVisible() and f.Render then f.Render() end
    end)

    -- Live-refresh while visible as synced events/RSVPs arrive.
    if GuildOS.Calendar then
        GuildOS.Calendar.uiRefresh = function() if panel:IsShown() then f.Render() end end
    end

    return f.Render
end

----------------------------------------------------------------------
-- Entry point (command): open the roster on the Guild hub's Calendar sub-tab.
----------------------------------------------------------------------
function GuildOS:ShowCalendar()
    GuildOS.UI:OpenWindow("calendar")
end
