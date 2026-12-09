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
    local st = { sel = nil, filter = "all", search = "", role = nil, sort = "level" }
    -- a Raiders row asks for its application: each open panel takes the request when it is on screen
    GuildOS.appsRefreshers = GuildOS.appsRefreshers or {}
    table.insert(GuildOS.appsRefreshers, function() if panel:IsVisible() then panel.Refresh() end end)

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

    -- Role filter row: Tank, Healer, Melee, Ranged (a role's primary role; click again to clear).
    local roleBtns = {}
    local rx = 10
    for _, key in ipairs({ "tank", "healer", "mdps", "rdps" }) do
        local text = (CM and CM.ROLE_LABELS and CM.ROLE_LABELS[key]) or key
        local b = RS.toggle(left, text, 88, function()
            if st.role == key then st.role = nil else st.role = key end
            panel.Refresh()
        end)
        b:SetPoint("TOPLEFT", rx, -74)
        roleBtns[key] = b
        rx = rx + 92
    end

    -- Sort row: Level (highest first, one list), Role (Tank, Healer, Melee, Ranged) or Class, each highest level first.
    label(left, "Sort", 10, -106)
    local sortBtns = {}
    local sx = 58
    for _, def in ipairs({ { "level", "Level" }, { "role", "Role" }, { "class", "Class" }, { "new", "Newest" } }) do
        local b = RS.toggle(left, def[2], 70, function()
            st.sort = def[1]
            panel.Refresh()
        end)
        b:SetPoint("TOPLEFT", sx, -102)
        sortBtns[def[1]] = b
        sx = sx + 74
    end

    label(left, "Search", 10, -134)
    local search = RS.edit(left, LIST_W - 70, 24)
    search:SetPoint("TOPLEFT", 58, -130)
    search:SetScript("OnTextChanged", function(self)
        st.search = (self:GetText() or ""):lower()
        panel.Refresh()
    end)

    local scroll = CreateFrame("ScrollFrame", "GuildOSRaidAppsScroll", left, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -160)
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
        r:SetScript("OnClick", function(self)
            if self.entryName then st.sel = self.entryName; panel.Refresh() end
        end)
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
        -- Sign-ups carry the class and level the character had when it signed up. A character in the guild is
        -- shown as the roster has it now (a copy; the stored sign-up is not changed). If the class differs,
        -- the spec typed on the sign-up belonged to the other class, so it is left out.
        local live = {}
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local full, _, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
            if full then live[full:match("^([^-]+)") or full] = { class = classFile, level = level } end
        end
        local all = {}
        for _, e in ipairs(RS:List()) do
            local lv = live[e.name]
            if lv and lv.class then
                local c = {}
                for k, v in pairs(e) do c[k] = v end
                if e.class and e.class ~= lv.class then c.spec = ""; c.classChanged = e.class end
                c.class = lv.class
                if (lv.level or 0) > 0 then c.level = lv.level end
                e = c
            end
            all[#all + 1] = e
        end
        -- Counts per status for the filter buttons
        local counts = { all = #all, new = 0, accepted = 0, waitlist = 0, declined = 0 }
        for _, e in ipairs(all) do counts[RS:StatusOf(e.name)] = counts[RS:StatusOf(e.name)] + 1 end
        for key, b in pairs(filterBtns) do
            b:SetOn(st.filter == key)
            b.lbl:SetText((key == "all" and "All" or RS.STATUS_LABEL[key]) .. " " .. counts[key])
        end
        local seenPeople, people = {}, 0
        for _, e in ipairs(all) do
            local k = (e.class or "?") .. "|" .. (e.name:match("^(%S+)") or e.name):lower()
            if not seenPeople[k] then seenPeople[k] = true; people = people + 1 end
        end
        count:SetText(string.format("%d characters from %d people, %d still to review", #all, people, counts.new))
        for key, b in pairs(roleBtns) do b:SetOn(st.role == key) end
        for key, b in pairs(sortBtns) do b:SetOn(st.sort == key) end

        local online = RS:OnlineSet()
        local list = {}
        for _, e in ipairs(all) do
            local status = RS:StatusOf(e.name)
            if (st.filter == "all" or st.filter == status) and (st.role == nil or e.role == st.role)
                and (st.search == "" or e.name:lower():find(st.search, 1, true)) then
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
        -- Level, Role and Class list the highest level first (item level, then newest, break ties).
        if st.sort ~= "new" then
            table.sort(list, function(a, b)
                if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
                if (a.ilvl or 0) ~= (b.ilvl or 0) then return (a.ilvl or 0) > (b.ilvl or 0) end
                if a.rev ~= b.rev then return a.rev > b.rev end
                return a.name < b.name
            end)
        end
        if GuildOS.pendingApplicant and panel:IsVisible() then
            st.sel = GuildOS.pendingApplicant
            GuildOS.pendingApplicant = nil
        end
        if st.sel then
            local found = false
            for _, e in ipairs(all) do if e.name == st.sel then found = true end end
            if not found then st.sel = nil end
        end
        if not st.sel and list[1] then st.sel = list[1].name end

        -- Grouped by role. Likely alts of one person (same class, same first word in the name, such as
        -- "Kinnix" and "Kinnix Kx") sit under one row: the shortest name, with the others indented below.
        local ROLE_ORDER = { "tank", "healer", "mdps", "rdps" }
        -- Groups: Level is one list with no headers; Role and Class (and Newest, by role) get a header each.
        local byRole, roleKeys = {}, {}
        local groupOf = function(e) return e.role or "other" end
        if st.sort == "level" then groupOf = function() return "all" end
        elseif st.sort == "class" then groupOf = function(e) return e.class or "other" end end
        for _, e in ipairs(list) do
            local k = groupOf(e)
            byRole[k] = byRole[k] or {}
            byRole[k][#byRole[k] + 1] = e
        end
        if st.sort == "level" then
            if byRole.all then roleKeys[1] = "all" end
        elseif st.sort == "class" then
            for k in pairs(byRole) do roleKeys[#roleKeys + 1] = k end
            table.sort(roleKeys)
        else
            for _, k in ipairs(ROLE_ORDER) do if byRole[k] then roleKeys[#roleKeys + 1] = k end end
            if byRole.other then roleKeys[#roleKeys + 1] = "other" end
        end

        local function altKey(e)
            local first = (e.name:match("^(%S+)") or e.name):lower()
            return (e.class or "?") .. "|" .. first
        end
        local items = {}
        for _, k in ipairs(roleKeys) do
            local clusters, index = {}, {}
            for _, e in ipairs(byRole[k]) do
                local key = altKey(e)
                if not index[key] then
                    index[key] = { members = {} }
                    clusters[#clusters + 1] = index[key]
                end
                local m = index[key].members
                m[#m + 1] = e
            end
            local label = (CM and CM.ROLE_LABELS and CM.ROLE_LABELS[k]) or k
            if st.sort == "class" and k ~= "other" then label = k:sub(1, 1) .. k:sub(2):lower() end
            if k ~= "all" then
                items[#items + 1] = { header = true, text = string.format("%s  -  %d player%s", label, #clusters, #clusters == 1 and "" or "s") }
            end
            for _, c in ipairs(clusters) do
                local base, baseIdx = c.members[1], 1
                for i, e in ipairs(c.members) do
                    if #e.name < #base.name then base, baseIdx = e, i end
                end
                items[#items + 1] = { entry = base, alts = #c.members - 1 }
                for i, e in ipairs(c.members) do
                    if i ~= baseIdx then items[#items + 1] = { entry = e, child = true } end
                end
            end
        end

        local y, n = 0, 0
        for _, it in ipairs(items) do
            n = n + 1
            local r = row(n)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetPoint("TOPRIGHT", 0, -y)
            if it.header then
                r.isHeader = true
                r.entryName = nil
                r:SetHeight(22)
                r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 6, -5)
                r.name:SetText(it.text); r.name:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
                r.sub:SetText(""); r.status:SetText(""); r.when:SetText("")
                r.dot:Hide()
                r.bg:SetColorTexture(1, 1, 1, 0.05)
                y = y + 22
            else
                local e = it.entry
                r.isHeader = false
                r.entryName = e.name
                r:SetHeight(ROW_H)
                local indent = it.child and 30 or 14
                r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", indent, -4)
                r.sub:ClearAllPoints(); r.sub:SetPoint("TOPLEFT", indent, -19)
                local cr, cg, cb = 0.8, 0.8, 0.8
                if e.class and GuildOS.GetClassColor then cr, cg, cb = GuildOS:GetClassColor(e.class) end
                r.name:SetText(e.name); r.name:SetTextColor(cr, cg, cb)
                local cname = e.class and (e.class:sub(1, 1) .. e.class:sub(2):lower()) or "?"
                local role = CM and CM.ROLE_LABELS[e.role] or e.role
                if e.role2 and CM then role = role .. " +" .. (CM.ROLE_LABELS[e.role2] or "") end
                local subText = string.format("%d  -  %s%s  -  %s  -  %s", e.level or 0, cname, e.spec ~= "" and (" " .. e.spec) or "", role, RS:DaysText(e.days))
                if it.alts and it.alts > 0 then
                    subText = subText .. "  -  " .. it.alts .. (it.alts == 1 and " alt" or " alts")
                end
                r.sub:SetText(subText)
                local status = RS:StatusOf(e.name)
                local sr, sg, sb = STATUS_COLOR[status]()
                r.status:SetText(RS.STATUS_LABEL[status]); r.status:SetTextColor(sr, sg, sb)
                local rv = RS:Review(e.name)
                r.when:SetText((rv and rv.rev < e.rev and "updated " or "") .. ago(e.rev))
                r.dot:SetShown(online[e.name] and true or false)
                r.bg:SetColorTexture(1, 1, 1, st.sel == e.name and 0.14 or (n % 2 == 0 and 0.03 or 0))
                y = y + ROW_H
            end
            r:Show()
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, y))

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
