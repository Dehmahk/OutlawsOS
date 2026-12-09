----------------------------------------------------------------------
-- OutlawOS - Member reports: the dialog a member fills in, and the officers' page (Inner Circle > Admin > Reports)
-- The records and rules are in Modules/Reports.lua.
----------------------------------------------------------------------
local R = GuildOS.Reports
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"

local CREAM = { 0.96, 0.92, 0.82 }
local GOLD  = { 0.95, 0.80, 0.50 }
local IVORY = { 0.93, 0.90, 0.83 }
local SOFT  = { 0.66, 0.63, 0.57 }
local GREEN = { 0.45, 0.85, 0.45 }
local RED   = { 1.00, 0.45, 0.40 }
local ORANGE = { 1.00, 0.70, 0.28 }

local function artOn() return GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and true or false end

local function fs(parent, s, size, col, kind, justify)
    local f = parent:CreateFontString(nil, "OVERLAY")
    if artOn() then GuildOS.Art.SetSerif(f, (size or 13) + (kind and 2 or 1), "", kind or "serif")
    else GuildOS:ApplyFont(f, size or 13) end
    local c = col or IVORY
    f:SetTextColor(c[1], c[2], c[3]); f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.9)
    f:SetJustifyH(justify or "LEFT"); f:SetJustifyV("TOP")
    f:SetText(s or "")
    return f
end

local function classHex(name)
    local E = GuildOS.EKO
    local roster = E and E.Roster and E:Roster() or nil
    local m = roster and roster[R.short(name)]
    local hex = m and m.class and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(m.class)
    if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
    return hex
end
local function colored(name) return "|cff" .. classHex(name) .. tostring(name) .. "|r" end

local function ago(ts)
    if not ts or ts == 0 then return "" end
    local ok, s = pcall(function() return GuildOS:TimeAgo(ts) end)
    return ok and s or ""
end

----------------------------------------------------------------------
-- The report dialog
----------------------------------------------------------------------
local dlg

local function buildDialog()
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", "OutlawOSReportDialog", UIParent, "BackdropTemplate")
    f:SetSize(480, 440); f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true); f:EnableMouse(true); f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if artOn() and GuildOS.Art.Ornate then
        local o = GuildOS.Art.Ornate(f, 24)
        o:SetAllPoints(); o:SetFrameLevel(f:GetFrameLevel())
    else
        f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.06, 0.11, 0.97); f:SetBackdropBorderColor(0.72, 0.55, 0.25, 1)
    end
    f.title = fs(f, "Report member", 20, GOLD, "serifBold"); f.title:SetPoint("TOPLEFT", 24, -20)
    f.who = fs(f, "", 15, IVORY, nil); f.who:SetPoint("TOPLEFT", 24, -52)
    f.hint = fs(f, "Tell the officers what happened. They read every report.", 12, SOFT); f.hint:SetPoint("TOPLEFT", 24, -76)
    f.hint:SetWidth(430); f.hint:SetWordWrap(true)

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)

    f.rows = {}
    for i, c in ipairs(R.CATEGORIES) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(210, 24); b:SetPoint("TOPLEFT", 24 + ((i - 1) % 2) * 220, -108 - math.floor((i - 1) / 2) * 28)
        b.sq = b:CreateTexture(nil, "ARTWORK"); b.sq:SetSize(18, 18); b.sq:SetPoint("LEFT", 0, 0)
        b.sq:SetTexture(MEDIA .. "cmp_square")
        b.lb = fs(b, c.text, 13, IVORY); b.lb:SetPoint("LEFT", 26, 0); b.lb:SetWordWrap(false)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.06); hl:SetAllPoints()
        b:SetScript("OnClick", function() f.cat = c.key; f:Paint() end)
        b.key = c.key
        f.rows[i] = b
    end

    f.noteLbl = fs(f, "What happened (optional)", 13, GOLD, "serifBold"); f.noteLbl:SetPoint("TOPLEFT", 24, -214)
    f.note = UI:CreateTextArea(f, 432, 78, { max = R.NOTE_MAX, placeholder = "A short description, in your own words" })
    f.note:SetPoint("TOPLEFT", 24, -238)
    f.ctx = fs(f, "", 12, SOFT); f.ctx:SetPoint("TOPLEFT", 24, -326); f.ctx:SetWidth(432); f.ctx:SetWordWrap(true)
    f.msg = fs(f, "", 13, RED); f.msg:SetPoint("TOPLEFT", 24, -366); f.msg:SetWidth(432); f.msg:SetWordWrap(true)

    f.send = UI:CreateButton(f, "Send report", 130, 28)
    f.send:SetPoint("BOTTOMRIGHT", -24, 18)
    f.cancel = UI:CreateButton(f, "Cancel", 100, 28)
    f.cancel:SetPoint("RIGHT", f.send, "LEFT", -10, 0)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.send:SetScript("OnClick", function()
        if not f.cat then f.msg:SetTextColor(RED[1], RED[2], RED[3]); f.msg:SetText("Pick what happened first."); return end
        local ok, why = R:Submit(f.target, f.cat, f.note.edit:GetText())
        if ok then
            GuildOS:Print(why)
            f:Hide()
        else
            f.msg:SetTextColor(RED[1], RED[2], RED[3]); f.msg:SetText(why or "That did not go through.")
        end
    end)

    function f:Paint()
        for _, b in ipairs(self.rows) do
            local on = self.cat == b.key
            b.sq:SetTexture(MEDIA .. (on and "cmp_square_on" or "cmp_square"))
            local c = on and GOLD or IVORY
            b.lb:SetTextColor(c[1], c[2], c[3])
        end
    end

    f:SetScript("OnHide", function(self) self.note.edit:ClearFocus() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSReportDialog") end
    f:Hide()
    return f
end

function R:OpenDialog(name)
    name = R.short(name)
    if not name or name == "" then return end
    if not dlg then
        local ok, res = pcall(buildDialog)
        if not ok then GuildOS:Print("OutlawOS report window: " .. tostring(res)); return end
        dlg = res
    end
    dlg.target, dlg.cat = name, nil
    dlg.who:SetText("Reporting: " .. colored(name))
    dlg.note.edit:SetText("")
    dlg.msg:SetText("")
    local n = R:HasContextFor(name)
    if n > 0 then
        dlg.ctx:SetText(string.format("Your report includes the last lines of guild chat, %d of them from %s, so the officers can see what was said.", n, name))
    else
        dlg.ctx:SetText("No recent guild chat from " .. name .. " is attached. If it happened somewhere else, say where in your note.")
    end
    local why = R:WhyNot(name)
    if why then dlg.msg:SetTextColor(RED[1], RED[2], RED[3]); dlg.msg:SetText(why) end
    dlg:Paint()
    dlg:Show(); dlg:Raise()
end

----------------------------------------------------------------------
-- The officers' page
----------------------------------------------------------------------
local FILTERS = { { "active", "Open" }, { "new", "New" }, { "open", "Reviewing" }, { "actioned", "Actioned" }, { "dismissed", "Dismissed" }, { "all", "All" } }
local STATUS_COL = { new = ORANGE, open = GOLD, actioned = GREEN, dismissed = SOFT }

function R:BuildSub(panel)
    local UI = GuildOS.UI
    local scroll, child = UI:CreateScrollFrame(panel, "GuildOSReportsScroll")
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    if UI.BindScrollChildWidth then UI:BindScrollChildWidth(scroll, child) end
    local st = { filter = "active", expand = {} }
    local refresh

    local function typingIn()
        local fo = GetCurrentKeyboardFocus and GetCurrentKeyboardFocus()
        if not fo or not fo.IsObjectType or not fo:IsObjectType("EditBox") then return false end
        local p = fo
        while p do if p == panel then return true end; p = p.GetParent and p:GetParent() or nil end
        return false
    end

    refresh = function()
        if typingIn() then return end
        for _, c in pairs({ child:GetChildren() }) do c:Hide(); c:SetParent(nil) end
        local width = math.max(560, (child:GetWidth() or 0) > 1 and child:GetWidth() or 900) - 16
        local y = 8
        local head = CreateFrame("Frame", nil, child)
        head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(90)
        local t = fs(head, "MEMBER REPORTS", 22, { 0.96, 0.88, 0.70 }, "serifBold"); t:SetPoint("TOPLEFT", 12, -y)
        local sub = fs(head, "What members reported from the right-click menu. Only officers see these.", 12, SOFT)
        sub:SetPoint("TOPLEFT", 14, -(y + 32)); sub:SetWidth(width - 20); sub:SetWordWrap(true)
        local nNew = R:NewCount()
        local bx = 12
        for _, fl in ipairs(FILTERS) do
            local label = fl[2]
            if fl[1] == "new" and nNew > 0 then label = label .. " (" .. nNew .. ")" end
            local b = UI:CreateButton(head, label, 96, 22)
            b:SetPoint("TOPLEFT", bx, -(y + 56))
            b:SetScript("OnClick", function() st.filter = fl[1]; refresh() end)
            if st.filter == fl[1] then pcall(function() UI:SetButtonVariant(b, "primary") end) end
            bx = bx + 100
        end
        y = y + 90

        local list = R:List(st.filter)
        if #list == 0 then
            local e = fs(child, st.filter == "active" and "Nothing waiting. When a member reports someone, it appears here." or "No reports here.", 13, SOFT)
            e:SetPoint("TOPLEFT", 14, -y)
            y = y + 30
        end
        for i, r in ipairs(list) do
            if i > 60 then break end
            local open = st.expand[r.id]
            local card = CreateFrame("Frame", nil, child, "BackdropTemplate")
            card:SetPoint("TOPLEFT", 8, -y); card:SetPoint("TOPRIGHT", -8, -y)
            card:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            card:SetBackdropColor(0.04, 0.06, 0.11, 0.88)
            local sc = STATUS_COL[r.status] or SOFT
            card:SetBackdropBorderColor(r.status == "new" and 0.95 or 0.72, r.status == "new" and 0.65 or 0.55, r.status == "new" and 0.25 or 0.25, 0.9)
            local cy = 10
            local about = R:CountAbout(r.target)
            local ttl = fs(card, colored(r.target) .. "  |cffaaaaaa<-|r  " .. R.CAT_TEXT[r.cat], 15, IVORY, "serifBold")
            ttl:SetPoint("TOPLEFT", 14, -cy)
            local stt = fs(card, R.STATUS[r.status] or r.status, 13, sc, "serifBold", "RIGHT"); stt:SetPoint("TOPRIGHT", -14, -cy)
            cy = cy + 26
            local by = fs(card, string.format("Reported by %s %s%s", colored(r.reporter), ago(r.at),
                about > 1 and string.format("   |cffffb347%d reports about %s in all|r", about, r.target) or ""), 12, SOFT)
            by:SetPoint("TOPLEFT", 14, -cy); by:SetWidth(width - 40); by:SetWordWrap(false)
            cy = cy + 22
            if r.note and r.note ~= "" then
                local n = fs(card, "\"" .. r.note .. "\"", 13, IVORY)
                n:SetPoint("TOPLEFT", 14, -cy); n:SetWidth(width - 40); n:SetWordWrap(true)
                cy = cy + math.max(18, math.ceil((n:GetStringHeight() or 16))) + 6
            end
            if r.by and r.status ~= "new" then
                local d = fs(card, string.format("%s by %s %s%s", R.STATUS[r.status] or "", r.by, ago(r.decidedAt),
                    (r.onote and r.onote ~= "") and ("  \226\128\148  " .. r.onote) or ""), 12, SOFT)
                d:SetPoint("TOPLEFT", 14, -cy); d:SetWidth(width - 40); d:SetWordWrap(false)
                cy = cy + 20
            end
            if open then
                cy = cy + 4
                if #(r.lines or {}) == 0 then
                    local e = fs(card, "No guild chat was attached.", 12, SOFT); e:SetPoint("TOPLEFT", 14, -cy); cy = cy + 20
                end
                for _, l in ipairs(r.lines or {}) do
                    local mine = R.short(l.a):lower() == R.short(r.target):lower()
                    local line = fs(card, string.format("|cff888888%s|r  %s: %s", date("%H:%M", l.t or r.at), mine and ("|cffff7777" .. l.a .. "|r") or colored(l.a), l.m), 12, mine and CREAM or SOFT)
                    line:SetPoint("TOPLEFT", 22, -cy); line:SetWidth(width - 60); line:SetWordWrap(true)
                    cy = cy + math.max(16, math.ceil(line:GetStringHeight() or 14)) + 2
                end
                cy = cy + 6
            end
            -- Buttons
            local x = 14
            local function btn(label, w, fn, danger)
                local b = UI:CreateButton(card, label, w, 22)
                b:SetPoint("TOPLEFT", x, -cy)
                b:SetScript("OnClick", fn)
                if danger then pcall(function() UI:SetButtonVariant(b, "danger") end) end
                x = x + w + 6
                return b
            end
            btn(open and "Hide chat" or "Show chat", 96, function() st.expand[r.id] = not open or nil; refresh() end)
            btn("Whisper " .. r.target, 140, function()
                if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. r.target .. " ") end
            end)
            if r.status == "new" then btn("Reviewing", 90, function() R:SetStatus(r.id, "open"); refresh() end) end
            if r.status == "new" or r.status == "open" then
                btn("Actioned", 80, function() R:SetStatus(r.id, "actioned"); refresh() end)
                btn("Dismiss", 80, function() R:SetStatus(r.id, "dismissed"); refresh() end)
            else
                btn("Reopen", 80, function() R:SetStatus(r.id, "open"); refresh() end)
            end
            btn("Open card", 90, function()
                local rec = GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(r.target)
                if rec then GuildOS:ShowMemberDetail(rec) else GuildOS:Print(r.target .. " is not on the guild roster.") end
            end)
            if r.status == "actioned" or r.status == "dismissed" then
                local b = UI:CreateButton(card, "Delete", 70, 22)
                b:SetPoint("TOPRIGHT", -14, -cy)
                pcall(function() UI:SetButtonVariant(b, "danger") end)
                b:SetScript("OnClick", function() R:Delete(r.id); refresh() end)
            end
            cy = cy + 32
            card:SetHeight(cy)
            y = y + cy + 8
        end
        child:SetHeight(y + 16)
    end

    R.onChange["panel"] = function() if panel:IsShown() then refresh() end end
    panel:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    return refresh
end
