----------------------------------------------------------------------
-- OutlawOS - Raids > Applications (EKO patch)
-- For officers and raid leaders: the raid sign-ups one by one, with everything the member put in, the raid
-- attendance on record, and a status and note for the review. Lives in the Raids tab's sub-tab bar.
----------------------------------------------------------------------
local C = GuildOS.Colors
local WHITE8 = "Interface\\Buttons\\WHITE8x8"
local ROW_H = 34
local LIST_W = 400

local STATUS_COLOR = {
    new      = function() return C.gold.r, C.gold.g, C.gold.b end,
    accepted = function() return C.ok.r, C.ok.g, C.ok.b end,
    waitlist = function() return 0.38, 0.58, 0.92 end,
    declined = function() return C.warn.r, C.warn.g, C.warn.b end,
}

local function ago(ts)
    local d = math.max(0, (GetServerTime and GetServerTime() or time()) - (ts or 0))
    if d < 3600 then return "just now" end
    if d < 86400 then return string.format("%dh ago", math.floor(d / 3600)) end
    return string.format("%dd ago", math.floor(d / 86400))
end

function GuildOS:CreateRaidApplicationsPanel(panel)
    local RS = GuildOS.RaidSignup
    local UI = GuildOS.UI
    if not RS then return end
    local CM = GuildOS.CoreManager
    local st = { sel = nil, filter = "all", search = "" }

    local function label(parent, text, x, y, size)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(fs, size or 10)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
        fs:SetJustifyH("LEFT")
        fs:SetText(text)
        return fs
    end

    ------------------------------------------------------------------
    -- Left: the list
    ------------------------------------------------------------------
    local left = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    left:SetPoint("TOPLEFT", 8, -8)
    left:SetPoint("BOTTOMLEFT", 8, 8)
    left:SetWidth(LIST_W)
    left:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    left:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.6)
    left:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.6)

    local head = label(left, "RAID APPLICATIONS", 10, -10, 11)
    head:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    local count = label(left, "", 10, -28)

    local filterBtns = {}
    local fx = 10
    for _, key in ipairs({ "all", "new", "accepted", "waitlist", "declined" }) do
        local text = key == "all" and "All" or RS.STATUS_LABEL[key]
        local b = RS.toggle(left, text, key == "accepted" and 70 or 62, function()
            st.filter = key
            panel.Refresh()
        end)
        b:SetPoint("TOPLEFT", fx, -46)
        filterBtns[key] = b
        fx = fx + (key == "accepted" and 74 or 66)
    end

    label(left, "Search", 10, -76)
    local search = RS.edit(left, LIST_W - 70, 24)
    search:SetPoint("TOPLEFT", 58, -72)
    search:SetScript("OnTextChanged", function(self)
        st.search = (self:GetText() or ""):lower()
        panel.Refresh()
    end)

    local scroll = CreateFrame("ScrollFrame", "GuildOSRaidAppsScroll", left, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -102)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    UI:SkinScrollBar(scroll, "GuildOSRaidAppsScroll")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(LIST_W - 36)
    content:SetHeight(1)
    scroll:SetScrollChild(content)
    UI:BindScrollChildWidth(scroll, content, 4)
    local rows = {}

    local function row(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, content)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.dot = r:CreateTexture(nil, "OVERLAY")
        r.dot:SetSize(6, 6)
        r.dot:SetPoint("TOPLEFT", 4, -9)
        r.dot:SetColorTexture(0.35, 0.87, 0.4, 1)
        r.name = r:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(r.name, 11)
        r.name:SetPoint("TOPLEFT", 14, -4)
        r.name:SetWidth(200)
        r.name:SetJustifyH("LEFT")
        r.sub = r:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(r.sub, 9)
        r.sub:SetPoint("TOPLEFT", 14, -19)
        r.sub:SetWidth(250)
        r.sub:SetJustifyH("LEFT")
        r.sub:SetWordWrap(false)
        r.sub:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        r.status = r:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(r.status, 10)
        r.status:SetPoint("TOPRIGHT", -6, -4)
        r.status:SetJustifyH("RIGHT")
        r.when = r:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(r.when, 9)
        r.when:SetPoint("TOPRIGHT", -6, -19)
        r.when:SetJustifyH("RIGHT")
        r.when:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        r:SetScript("OnClick", function(self) st.sel = self.entryName; panel.Refresh() end)
        rows[i] = r
        return r
    end

    ------------------------------------------------------------------
    -- Right: the application
    ------------------------------------------------------------------
    local right = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT", -8, 8)
    right:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    right:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.6)
    right:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.6)

    local empty = right:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(empty, 12)
    empty:SetPoint("CENTER")
    empty:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)

    local d = CreateFrame("Frame", nil, right)
    d:SetAllPoints()

    d.name = d:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(d.name, 16)
    d.name:SetPoint("TOPLEFT", 16, -14)
    d.sub = label(d, "", 16, -38, 11)
    d.sub:SetTextColor(C.text.r, C.text.g, C.text.b)
    d.online = label(d, "", 16, -56)

    d.cardBtn = UI:CreateButton(d, "Member card", 110, 24)
    d.cardBtn:SetPoint("TOPRIGHT", -16, -14)
    d.cardBtn:SetScript("OnClick", function()
        local rec = st.sel and GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(st.sel)
        if rec and GuildOS.ShowMemberDetail then GuildOS:ShowMemberDetail(rec)
        else GuildOS:Print((st.sel or "?") .. " is not on the guild roster, so there is no card to show.") end
    end)
    d.whisperBtn = UI:CreateButton(d, "Whisper", 90, 24)
    d.whisperBtn:SetPoint("RIGHT", d.cardBtn, "LEFT", -8, 0)
    d.whisperBtn:SetScript("OnClick", function()
        if st.sel and ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. st.sel .. " ") end
    end)

    local sep1 = UI:CreateSeparator(d)
    sep1:SetPoint("TOPLEFT", 8, -76)
    sep1:SetPoint("TOPRIGHT", -8, -76)

    -- What they put in the sign-up
    local h1 = label(d, "WHAT THEY SIGNED UP FOR", 16, -86)
    h1:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    label(d, "Role", 16, -108); d.role = label(d, "", 130, -108, 11); d.role:SetTextColor(C.text.r, C.text.g, C.text.b)
    label(d, "Can also play", 16, -128); d.role2 = label(d, "", 130, -128, 11); d.role2:SetTextColor(C.text.r, C.text.g, C.text.b)
    label(d, "Class and spec", 16, -148); d.spec = label(d, "", 130, -148, 11); d.spec:SetTextColor(C.text.r, C.text.g, C.text.b)
    label(d, "Item level", 16, -168); d.ilvl = label(d, "", 130, -168, 11); d.ilvl:SetTextColor(C.text.r, C.text.g, C.text.b)
    label(d, "Signed up", 16, -188); d.when = label(d, "", 130, -188, 11); d.when:SetTextColor(C.text.r, C.text.g, C.text.b)

    label(d, "Days", 16, -214)
    d.dayChips = {}
    for i, name in ipairs(RS.DAYS) do
        local b = RS.toggle(d, name, 48, function() end)
        b:SetPoint("TOPLEFT", 130 + (i - 1) * 54, -211)
        b:EnableMouse(false)
        d.dayChips[i] = b
    end
    label(d, "Times (ET)", 16, -240)
    d.timeChips = {}
    for i, name in ipairs(RS.TIMES) do
        local b = RS.toggle(d, name, 100, function() end)
        b:SetPoint("TOPLEFT", 130 + (i - 1) * 106, -237)
        b:EnableMouse(false)
        d.timeChips[i] = b
    end
    label(d, "Their note", 16, -268)
    d.note = label(d, "", 130, -268, 11)
    d.note:SetWidth(520)
    d.note:SetWordWrap(true)
    d.note:SetTextColor(C.text.r, C.text.g, C.text.b)

    local sep2 = UI:CreateSeparator(d)
    sep2:SetPoint("TOPLEFT", 8, -312)
    sep2:SetPoint("TOPRIGHT", -8, -312)

    -- What the raid records say
    local h2 = label(d, "RAID RECORD", 16, -322)
    h2:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    d.att = label(d, "", 16, -342, 11); d.att:SetTextColor(C.text.r, C.text.g, C.text.b)
    d.att:SetWidth(620); d.att:SetWordWrap(true)
    d.cores = label(d, "", 16, -380, 11); d.cores:SetTextColor(C.text.r, C.text.g, C.text.b)
    d.cores:SetWidth(620)

    local sep3 = UI:CreateSeparator(d)
    sep3:SetPoint("TOPLEFT", 8, -410)
    sep3:SetPoint("TOPRIGHT", -8, -410)

    -- The review
    local h3 = label(d, "YOUR REVIEW", 16, -420)
    h3:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    d.statusBtns = {}
    local sx = 16
    for _, key in ipairs(RS.STATUSES) do
        local b = RS.toggle(d, RS.STATUS_LABEL[key], 90, function()
            if not st.sel then return end
            RS:SetReview(st.sel, key, d.noteBox:GetText())
        end)
        b:SetPoint("TOPLEFT", sx, -440)
        d.statusBtns[key] = b
        sx = sx + 96
    end
    label(d, "Note", 16, -472)
    d.noteBox = RS.edit(d, 520, 120)
    d.noteBox:SetPoint("TOPLEFT", 60, -468)
    d.saveNote = UI:CreateButton(d, "Save note", 90, 22)
    d.saveNote:SetPoint("LEFT", d.noteBox, "RIGHT", 8, 0)
    d.saveNote:SetScript("OnClick", function()
        if st.sel then RS:SetReview(st.sel, RS:StatusOf(st.sel), d.noteBox:GetText()) end
    end)
    d.reviewedBy = label(d, "", 16, -498)
    d.addBtn = UI:CreateButton(d, "Add to a core", 130, 26)
    d.addBtn:SetPoint("TOPLEFT", 16, -522)
    if UI.SetButtonVariant then UI:SetButtonVariant(d.addBtn, "primary") end
    d.addBtn:SetScript("OnClick", function()
        if not st.sel then return end
        RS:ChooseCore(d.addBtn, { st.sel }, function(n, core)
            d.msg:SetText(n > 0 and string.format("Put %s on %s. Review it under Raids > Cores.", st.sel, core) or "That did not go through.")
            d.msg:SetTextColor(C.ok.r, C.ok.g, C.ok.b)
            panel.Refresh()
        end, function(msg) d.msg:SetText(msg); d.msg:SetTextColor(C.warn.r, C.warn.g, C.warn.b) end)
    end)
    d.msg = label(d, "", 156, -529)

    ------------------------------------------------------------------
    -- Refresh
    ------------------------------------------------------------------
    function panel.Refresh()
        local all = RS:List()
        -- Counts per status for the filter buttons
        local counts = { all = #all, new = 0, accepted = 0, waitlist = 0, declined = 0 }
        for _, e in ipairs(all) do counts[RS:StatusOf(e.name)] = counts[RS:StatusOf(e.name)] + 1 end
        for key, b in pairs(filterBtns) do
            b:SetOn(st.filter == key)
            b.lbl:SetText((key == "all" and "All" or RS.STATUS_LABEL[key]) .. " " .. counts[key])
        end
        count:SetText(string.format("%d sign-ups, %d still to review", #all, counts.new))

        local online = RS:OnlineSet()
        local list = {}
        for _, e in ipairs(all) do
            local status = RS:StatusOf(e.name)
            if (st.filter == "all" or st.filter == status) and (st.search == "" or e.name:lower():find(st.search, 1, true)) then
                list[#list + 1] = e
            end
        end
        -- New ones first, then the most recent sign-ups
        local order = { new = 1, waitlist = 2, accepted = 3, declined = 4 }
        table.sort(list, function(a, b)
            local sa, sb = order[RS:StatusOf(a.name)], order[RS:StatusOf(b.name)]
            if sa ~= sb then return sa < sb end
            if a.rev ~= b.rev then return a.rev > b.rev end
            return a.name < b.name
        end)
        if st.sel then
            local found = false
            for _, e in ipairs(all) do if e.name == st.sel then found = true end end
            if not found then st.sel = nil end
        end
        if not st.sel and list[1] then st.sel = list[1].name end

        for i, e in ipairs(list) do
            local r = row(i)
            r.entryName = e.name
            local cr, cg, cb = 0.8, 0.8, 0.8
            if e.class and GuildOS.GetClassColor then cr, cg, cb = GuildOS:GetClassColor(e.class) end
            r.name:SetText(e.name); r.name:SetTextColor(cr, cg, cb)
            local cname = e.class and (e.class:sub(1, 1) .. e.class:sub(2):lower()) or "?"
            local role = CM and CM.ROLE_LABELS[e.role] or e.role
            if e.role2 and CM then role = role .. " +" .. (CM.ROLE_LABELS[e.role2] or "") end
            r.sub:SetText(string.format("%s%s  -  %s  -  %s", cname, e.spec ~= "" and (" " .. e.spec) or "", role, RS:DaysText(e.days)))
            local status = RS:StatusOf(e.name)
            local sr, sg, sb = STATUS_COLOR[status]()
            r.status:SetText(RS.STATUS_LABEL[status]); r.status:SetTextColor(sr, sg, sb)
            local rv = RS:Review(e.name)
            r.when:SetText((rv and rv.rev < e.rev and "updated " or "") .. ago(e.rev))
            r.dot:SetShown(online[e.name] and true or false)
            r.bg:SetColorTexture(1, 1, 1, st.sel == e.name and 0.14 or (i % 2 == 0 and 0.03 or 0))
            r:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #list * ROW_H))

        -- The application on the right
        local e
        for _, x in ipairs(all) do if x.name == st.sel then e = x end end
        if not e then
            d:Hide()
            empty:SetText(#all == 0 and "Nobody has signed up for raids yet." or "No sign-ups match this filter.")
            empty:Show()
            return
        end
        empty:Hide(); d:Show()
        local cr, cg, cb = 0.8, 0.8, 0.8
        if e.class and GuildOS.GetClassColor then cr, cg, cb = GuildOS:GetClassColor(e.class) end
        d.name:SetText(e.name); d.name:SetTextColor(cr, cg, cb)
        local cname = e.class and (e.class:sub(1, 1) .. e.class:sub(2):lower()) or "?"
        d.sub:SetText(string.format("Level %d %s%s", e.level or 0, cname, e.spec ~= "" and (" - " .. e.spec) or ""))
        d.online:SetText(online[e.name] and "Online now" or "Offline")
        if online[e.name] then d.online:SetTextColor(C.ok.r, C.ok.g, C.ok.b) else d.online:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b) end
        local rc = CM and CM.ROLE_COLORS and CM.ROLE_COLORS[e.role]
        d.role:SetText(CM and CM.ROLE_LABELS[e.role] or e.role)
        if rc then d.role:SetTextColor(rc.r, rc.g, rc.b) end
        d.role2:SetText(e.role2 and CM and CM.ROLE_LABELS[e.role2] or "None given")
        d.spec:SetText(cname .. (e.spec ~= "" and (" " .. e.spec) or " (no spec given)"))
        d.ilvl:SetText(e.ilvl > 0 and tostring(e.ilvl) or "Not known")
        d.when:SetText(string.format("%s (%s)", date("%b %d, %Y", e.rev), ago(e.rev)))
        for i, b in ipairs(d.dayChips) do b:SetOn(RS:HasBit(e.days, i)) end
        for i, b in ipairs(d.timeChips) do b:SetOn(RS:HasBit(e.times, i)) end
        d.note:SetText(e.note ~= "" and e.note or "No note")

        -- Raid record
        local a = RS:Attendance(e.name, RS:LastRaid())
        if a then
            local lines = { string.format("Attendance %d%% over %d raids.", a.pct or 0, a.raids or 0) }
            if (a.missed or 0) > 0 then lines[#lines + 1] = string.format("Missed the last %d in a row.", a.missed) end
            if a.last and a.last > 0 then lines[#lines + 1] = "Last raid " .. date("%b %d", a.last) .. "." end
            if a.inLast ~= nil then lines[#lines + 1] = a.inLast and "Was in the latest guild raid." or "Was not in the latest guild raid." end
            d.att:SetText(table.concat(lines, " "))
        else
            d.att:SetText("No raid on record yet.")
        end
        local key = RS.KeyOf(e.name)
        local on = {}
        if CM and key then
            for _, core in ipairs(CM:GetSortedNames()) do
                local m = CM:GetMembers(core)
                if m and m[key] then on[#on + 1] = core end
            end
        end
        d.cores:SetText(#on > 0 and ("On core: " .. table.concat(on, ", ")) or "Not on a core yet.")

        -- Review
        local status = RS:StatusOf(e.name)
        for k, b in pairs(d.statusBtns) do b:SetOn(status == k) end
        local rv = RS:Review(e.name)
        if not d.noteBox:HasFocus() then d.noteBox:SetText(rv and rv.note or "") end
        if rv then
            d.reviewedBy:SetText(string.format("Reviewed by %s, %s.%s", rv.by ~= "" and rv.by or "an officer", ago(rv.rev),
                rv.rev < e.rev and "  Their sign-up changed after this, so look again." or ""))
        else
            d.reviewedBy:SetText("Not reviewed yet.")
        end
        d.msg:SetText("")
    end

    panel:SetScript("OnShow", function() panel.Refresh() end)
    RS.panelRefresh = function() if panel:IsShown() then panel.Refresh() end end
    panel.Refresh()
end
