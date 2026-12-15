----------------------------------------------------------------------
-- OutlawOS - the Newsroom tab
-- A header (title, Reporter of the Month, counts) over six sub-tabs:
--   The Gazette: this week's issue (or the automatic one), reactions, back issues, and anything waiting for
--                you (an interview to answer, a quote to allow).
--   Story Desk:  templates, story starters, a new story, and every story by status with what you may do.
--   Tip Line:    send a tip (about someone, anonymous if you like); the team turns tips into stories.
--   Classifieds: WTS / WTB / LF crafter / LF group ads, a week each, printed in the next issue.
--   This Week's Issue: sections and order, Discord posts, preview, publish, the schedule and the ping line.
--   Team:        who writes, their beats and stats, Reporter of the Month; officers manage the team.
-- Records and rules: Modules/Newsroom.lua.
----------------------------------------------------------------------
local N = GuildOS.Newsroom
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"

local CREAM = { 0.96, 0.92, 0.82 }
local GOLD  = { 0.95, 0.80, 0.50 }
local IVORY = { 0.93, 0.90, 0.83 }
local SOFT  = { 0.66, 0.63, 0.57 }
local RED   = { 1.00, 0.50, 0.40 }

local function artOn() return GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and true or false end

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

local function ago(ts)
    if not ts then return "" end
    local ok, s = pcall(function() return GuildOS:TimeAgo(ts) end)
    return ok and s or ""
end

local function classHex(name)
    local E = GuildOS.EKO
    local roster = E and E.Roster and E:Roster() or {}
    local m = roster[N.short(name) or ""]
    if not m then for rn, mm in pairs(roster) do if N.SameName(rn, name) then m = mm break end end end
    local hex = m and m.class and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(m.class)
    if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
    return hex
end
local function colored(name) return "|cff" .. classHex(name) .. tostring(name) .. "|r" end

local function frameInput(e)
    if not artOn() then return e end
    pcall(function()
        if e.SetBackdropColor then e:SetBackdropColor(0, 0, 0, 0); e:SetBackdropBorderColor(0, 0, 0, 0) end
        local bg = e:CreateTexture(nil, "BACKGROUND", nil, 2)
        bg:SetTexture(MEDIA .. "tv_input"); bg:SetAllPoints()
        GuildOS.Art.SetSerif(e, 15, "", "serif")
        if e.SetTextInsets then e:SetTextInsets(10, 8, 0, 0) end
        if e.placeholder then GuildOS.Art.SetSerif(e.placeholder, 15, "", "italic"); e.placeholder:ClearAllPoints(); e.placeholder:SetPoint("LEFT", 10, 0) end
    end)
    return e
end

local function writeBox(title, prompt, text, onSave)
    local E = GuildOS.EKO
    if E and E.TextPopup then return E:TextPopup(title, prompt, text or "", onSave) end
    GuildOS:Print("The writing box is not available here.")
end

-- The Gazette's ** headings as gold, its _(...)_ bylines grey.
-- Discord's markup is for Discord: its :emoji: codes go, and *italics* lose their stars.
local function render(text)
    local t = tostring(text or "")
    t = t:gsub(":[%w_]+:%s?", "")
    t = t:gsub("%*%*(.-)%*%*", "|cfffacc6b%1|r")
    t = t:gsub("%*([^%*\n]+)%*", "|cffd8cfb8%1|r")
    t = t:gsub("_%((.-)%)_", "|cff8f8a7e(%1)|r")
    t = t:gsub("\n\n\n+", "\n\n")
    return t
end

function N:BuildTab(panel)
    local UI = GuildOS.UI
    local scroll, child = UI:CreateScrollFrame(panel, "OutlawOSNewsroomScroll")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    if UI.BindScrollChildWidth then UI:BindScrollChildWidth(scroll, child) end

    local ui = N._ui or { tab = "gazette", beat = "dng", tipBeat = nil, drafts = {}, adKind = "wts" }
    N._ui = ui
    if N._pendingTip then ui.tab = "tips"; ui.about = N._pendingTip; ui.drafts.tip = N._pendingTip .. ": "; N._pendingTip = nil end
    local refresh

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

    local function btn(parent, label, w, x, y, onClick, rightAnchor, style, h)
        local b = UI:CreateButton(parent, label, w, h or 26)
        b:SetPoint(rightAnchor and "TOPRIGHT" or "TOPLEFT", x, -y)
        b:SetScript("OnClick", onClick)
        if artOn() then
            if style == "gold" then pcall(GuildOS.Art.Face, b, "ld_btn_gold", 15, { 0.14, 0.08, 0.02 })
            else pcall(GuildOS.Art.Face, b, "ld_btn_dark", 14, { 0.96, 0.92, 0.82 }) end
        elseif style == "gold" then pcall(function() UI:SetButtonVariant(b, "primary") end) end
        return b
    end

    local function chip(parent, text, on, x, y, fn)
        if GuildOS.Chip then return GuildOS.Chip(parent, text, on, x, y, fn) end
        local b = btn(parent, (on and "[x] " or "") .. text, #text * 8 + 30, x, y, fn, false, on and "gold" or nil, 24)
        return b, #text * 8 + 30
    end

    -- A row of chips that wraps; returns the y under it.
    local function chips(parent, list, x0, y, maxW, isOn, onClick)
        local x = x0
        for _, it in ipairs(list) do
            local est = #it.text * 8 + 40
            if x + est > maxW and x > x0 then x = x0; y = y + 30 end
            local cb, w = chip(parent, it.text, isOn(it.key), x, y, function() onClick(it.key) end)
            if it.tip and type(cb) == "table" and cb.HookScript then
                cb:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(it.text, 1, 0.82, 0.3); GameTooltip:AddLine(it.tip, 1, 1, 1, true); GameTooltip:Show() end)
                cb:HookScript("OnLeave", function() GameTooltip:Hide() end)
            end
            x = x + w + 6
        end
        return y + 30
    end

    local function box(parent, w, x, y, placeholder, k, max)
        local e = UI:CreateInput(parent, w, 26, { placeholder = placeholder, max = max or 80 })
        e:SetPoint("TOPLEFT", x, -y)
        frameInput(e)
        if k then
            e:SetText(ui.drafts[k] or "")
            e:HookScript("OnTextChanged", function(self) ui.drafts[k] = self:GetText() end)
        end
        return e
    end

    local function rule(f, y)
        local r = f:CreateTexture(nil, "ARTWORK")
        r:SetTexture(WHITE); r:SetVertexColor(0.72, 0.55, 0.25, artOn() and 0.5 or 0.35)
        r:SetPoint("TOPLEFT", 16, -y); r:SetPoint("TOPRIGHT", -16, -y); r:SetHeight(1)
    end

    local function card(x, y, w, title, sub)
        local f
        if artOn() then
            local ok, o = pcall(GuildOS.Art.Ornate, child, 22)
            if ok and o then f = o end
        end
        if not f then
            f = CreateFrame("Frame", nil, child, "BackdropTemplate")
            f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.06, 0.11, 0.88)
            f:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
        end
        f:SetPoint("TOPLEFT", x, -y); f:SetWidth(w)
        T(f, title, 18, 12, nil, 18, GOLD, "serifBold")
        local cy = 44
        if sub then T(f, sub, 18, 38, w - 36, 12, IVORY, "italic"); cy = 62 end
        return f, cy
    end
    local function done(f, y, cy) f:SetHeight(cy + 14); return y + cy + 14 end

    local me = function() return UnitName("player") or "" end
    -- The block screens (UI/NewsBlocksPanel.lua) draw with these same helpers.
    local H = { T = T, btn = btn, chip = chip, chips = chips, box = box, rule = rule, card = card, done = done,
        colored = colored, ago = ago, ui = ui, child = child, refresh = function() if refresh then refresh() end end }
    local BU = N.BlocksUI
    if BU then BU.lastH = H end   -- the block forms draw their live preview with these helpers
    local function layoutLabel()
        local n = (N.Blocks and N.Blocks:IsBoss()) and #N.Blocks:Waiting() or 0
        return "Issue Builder" .. (n > 0 and (" (" .. n .. ")") or "")
    end

    ------------------------------------------------------------------
    -- Header
    ------------------------------------------------------------------
    local function header(width)
        local head = CreateFrame("Frame", nil, child)
        head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(110)
        local emb = head:CreateTexture(nil, "ARTWORK")
        emb:SetSize(90, 90); emb:SetPoint("TOPLEFT", 18, -8)
        emb:SetTexture(MEDIA .. (artOn() and "gazette_medal" or "navicon_news"))
        T(head, "The Newsroom", 124, 14, nil, 34, { 0.98, 0.90, 0.68 }, "serifBold")
        T(head, "All the news that's fit to whisper.", 126, 64, nil, 18, GOLD, "italic")
        local role = N:RoleOf(me())
        local mine = role or (N:IsEditor() and "Officer (Editor rights)") or "Reader"
        T(head, "You: " .. mine .. (N:IsTeam() and "  \194\183  |cfffacc6bPress Pass|r" or ""), -24, 18, nil, 15, IVORY, "serif", "RIGHT")
        local rotm, picked = N:ReporterOfMonth()
        T(head, "Reporter of the Month: " .. (rotm and ("|cfffacc6b" .. rotm .. "|r" .. (picked and " (officers' pick)" or "")) or "|cff8f8a7enot yet|r"),
            -24, 44, nil, 13, IVORY, "serif", "RIGHT")
        if N:IsTeam() then
            T(head, string.format("%d in review  \194\183  %d open tip%s  \194\183  %d approved for this issue", #N:Stories("review"), #N:Tips("open"),
                #N:Tips("open") == 1 and "" or "s", #N:IssueStories()), -24, 68, nil, 12, SOFT, "serif", "RIGHT")
        end
        return 116
    end

    local function tabs(y)
        local list = { { "gazette", "The Gazette" } }
        if N:IsTeam() then list[#list + 1] = { "desk", "Story Desk" } end
        list[#list + 1] = { "tips", "Tip Line" .. ((N:IsTeam() and #N:Tips("open") > 0) and (" (" .. #N:Tips("open") .. ")") or "") }
        list[#list + 1] = { "ads", "Classifieds" }
        do
            local n = 0
            if N:IsEditor() and not N:WinnerShort() then for _, r in ipairs(N:Shorts()) do if r.st == "entry" then n = n + 1 end end end
            list[#list + 1] = { "short", "Short Story" .. (n > 0 and (" (" .. n .. ")") or "") }
        end
        if N:IsTeam() then list[#list + 1] = { "issue", "This Week's Issue" } end
        if N:IsTeam() and BU then list[#list + 1] = { "layout", layoutLabel() } end
        list[#list + 1] = { "team", "Team" }
        if N:CanReviewApps() then
            local n = #N:Applications("open")
            list[#list + 1] = { "apps", "Applications" .. (n > 0 and (" (" .. n .. ")") or "") }
        end
        local valid = false
        for _, t in ipairs(list) do if t[1] == ui.tab then valid = true end end
        if not valid then ui.tab = "gazette" end
        local x = 14
        for _, t in ipairs(list) do
            local on = ui.tab == t[1]
            local w = #list > 7 and 140 or 158
            local b = CreateFrame("Button", nil, child)
            b:SetSize(w, 36); b:SetPoint("TOPLEFT", x, -y)
            if artOn() then
                local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints()
                bg:SetTexture(MEDIA .. (on and "cr_tab_on" or "cr_tab_off"))
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.95, 0.8, 0.07)
                hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
                local lb = b:CreateFontString(nil, "OVERLAY"); GuildOS.Art.SetSerif(lb, 15, "", on and "serifBold" or "serif")
                lb:SetPoint("CENTER", 0, 1); lb:SetText(t[2])
                local c = on and { 1, 0.92, 0.70 } or { 0.80, 0.76, 0.66 }
                lb:SetTextColor(c[1], c[2], c[3]); lb:SetShadowOffset(1, -1); lb:SetShadowColor(0, 0, 0, 0.9)
            else
                local pb = UI:CreateButton(b, t[2], w, 28); pb:SetPoint("CENTER"); pb:EnableMouse(false)
                if on then pcall(function() UI:SetButtonVariant(pb, "primary") end) end
            end
            b:SetScript("OnClick", function() ui.tab = t[1]; refresh() end)
            x = x + w + 4
        end
        return y + 44
    end

    ------------------------------------------------------------------
    -- The Gazette (everyone)
    ------------------------------------------------------------------
    -- An interview or a quote waiting for this member.
    local function waitingCard(y, w)
        local mineIv, mineQ = {}, {}
        for _, iv in ipairs(N:Interviews()) do if iv.st == "open" and N.SameName(iv.to, me()) then mineIv[#mineIv + 1] = iv end end
        for _, q in ipairs(N:Quotes()) do if q.st == "ask" and N.SameName(q.who, me()) then mineQ[#mineQ + 1] = q end end
        if #mineIv + #mineQ == 0 then return y end
        local f, cy = card(8, y, w, "Waiting for You", "The Gazette team asked you something.")
        for _, iv in ipairs(mineIv) do
            local qs = {}
            for q in tostring(iv.qs or ""):gmatch("[^\n]+") do qs[#qs + 1] = q end
            T(f, colored(iv.by) .. " would like to interview you (" .. #qs .. " question" .. (#qs == 1 and "" or "s") .. ").", 18, cy + 4, w - 260, 14, IVORY, "serif")
            btn(f, "Answer", 100, -118, cy, function()
                local answers, i = {}, 0
                local function nextQ()
                    i = i + 1
                    if i > #qs then N:AnswerInterview(iv.id, answers); GuildOS:Print("Thanks! Your answers went to " .. tostring(iv.by) .. "."); refresh() return end
                    writeBox("Interview " .. i .. " of " .. #qs, qs[i], "", function(t) answers[i] = t or ""; C_Timer.After(0.1, nextQ) end)
                end
                nextQ()
            end, true, "gold")
            btn(f, "No thanks", 92, -18, cy, function() N:AnswerInterview(iv.id, nil, true); refresh() end, true)
            cy = cy + 34
        end
        for _, q in ipairs(mineQ) do
            T(f, colored(q.by) .. " would like to print: |cffece3cf\226\128\156" .. q.text .. "\226\128\157|r", 18, cy + 4, w - 220, 13, IVORY, "serif"):SetWordWrap(false)
            btn(f, "Yes", 70, -100, cy, function() N:AnswerQuote(q.id, true); refresh() end, true, "gold")
            btn(f, "No", 70, -18, cy, function() N:AnswerQuote(q.id, false); refresh() end, true)
            cy = cy + 34
        end
        return done(f, y, cy)
    end

    local function reactRow(f, s, x, cy)
        local counts, _, mine = N:Reactions(s.id)
        local rx = x
        for _, r in ipairs(N.REACTS) do
            local label = r.text .. ((counts[r.key] or 0) > 0 and (" " .. counts[r.key]) or "")
            local _, cw = chip(f, label, mine == r.key, rx, cy, function() N:React(s.id, r.key); refresh() end)
            rx = rx + cw + 4
        end
        return rx
    end

    -- A person's card: left-click opens it, right-click whispers, shift-click sends a Gazette tip about them.
    local function openMember(name)
        local E = GuildOS.EKO
        local m = E and E.Roster and E:Roster()[name]
        local k = m and m.full and ((GuildOS.KeyOfRosterName and GuildOS:KeyOfRosterName(m.full)) or m.full)
        local data = k and GuildOS.db and GuildOS.db.members and GuildOS.db.members[k]
        if data and GuildOS.ShowMemberDetail then GuildOS:ShowMemberDetail(data) else GuildOS:Print(name .. " is not in the Ledger.") end
    end

    local function plain(t) return (tostring(t or ""):gsub(":[%w_]+:%s?", ""):gsub("%*%*", ""):gsub("%*", ""):gsub("^%s+", "")) end

    local function sectionHead(f, text, x, cy, w)
        T(f, text, x, cy, nil, 15, GOLD, "serifBold")
        local r = f:CreateTexture(nil, "ARTWORK")
        r:SetTexture(WHITE); r:SetVertexColor(0.72, 0.55, 0.25, 0.45)
        r:SetPoint("TOPLEFT", x, -(cy + 22)); r:SetSize(w, 1)
        return cy + 28
    end

    -- Names that wrap, each clickable; the first few, then "and N more".
    local function nameFlow(f, x0, cy, w, items, key, limit, canTip)
        ui.open = ui.open or {}
        local open = ui.open[key]
        local x, n = x0, #items
        local show = (open or n <= limit) and n or limit
        local LH = 20
        for i = 1, show do
            local it = items[i]
            local nm = (it:match("^(.-)%s*[%(%+]") or it):gsub("^%d+%.%s*", "")
            local rest = it:match("^.-%s*([%(%+].*)$")
            rest = rest and (" " .. rest) or ""
            local fs = T(f, colored(nm) .. "|cff8f8a7e" .. rest .. "|r" .. (i < show and ", " or ""), x, cy, nil, 13, IVORY, "serif")
            local wd = (fs:GetStringWidth() or 60) + 2
            if x + wd > x0 + w and x > x0 then x = x0; cy = cy + LH; fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", x, -cy) end
            local b = CreateFrame("Button", nil, f)
            b:SetPoint("TOPLEFT", x, -cy); b:SetSize(math.max(20, wd - 8), 16)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(_, btn)
                if btn == "RightButton" then if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. nm .. " ") end
                elseif IsShiftKeyDown() and canTip ~= false then N:TipAbout(nm)
                else openMember(nm) end
            end)
            b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(nm, 1, 0.82, 0.2); GameTooltip:AddLine("Click: open card  \194\183  Right-click: whisper  \194\183  Shift-click: send a tip about them", 0.85, 0.85, 0.85, true); GameTooltip:Show() end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            x = x + wd
        end
        if n > limit then
            local label = open and "  show less" or ("  and " .. (n - limit) .. " more\226\128\166")
            local fs = T(f, "|cfffacc6b" .. label .. "|r", x, cy, nil, 13, GOLD, "serif")
            local wd = (fs:GetStringWidth() or 80) + 4
            if x + wd > x0 + w and x > x0 then x = x0; cy = cy + LH; fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", x, -cy) end
            local b = CreateFrame("Button", nil, f)
            b:SetPoint("TOPLEFT", x, -cy); b:SetSize(wd, 16)
            b:SetScript("OnClick", function() ui.open[key] = not open or nil; refresh() end)
        end
        return cy + LH + 2
    end

    -- The automatic issue, laid out in sections from what OutlawOS wrote for the week.
    local function autoIssue(f, x0, cy, w, text, weekKey)
        local E = GuildOS.EKO
        local mv = (E and E.WeekMoves) and E:WeekMoves() or { joins = {}, leaves = {}, promos = {} }
        local lines, ledger, colors, road, closing, story = {}, nil, nil, {}, nil, nil
        for raw in (tostring(text) .. "\n"):gmatch("([^\n]*)\n") do
            local t = plain(raw)
            if t ~= "" and not raw:find(":scroll:") and not t:find("^Week of") then lines[#lines + 1] = { raw = raw, t = t } end
        end
        for _, l in ipairs(lines) do
            local label, rest = l.t:match("^(.-):%s+(.*)$")
            if l.t:find("signed the Ledger") then ledger = l.t
            elseif l.t:find("^Earned their colors") then colors = { label = l.t:match("^(Earned their colors[^:]*):") or "Earned their colors", rest = rest }
            elseif l.t:find("^New bounties") then closing = l.t
            else
                local items
                if label and rest and not rest:find(" \194\183 ") and not rest:find("^%d+$") and #label < 40 and not l.t:find("dungeon runs") then
                    items = {}
                    for it in (rest .. ","):gmatch("%s*([^,]+),") do items[#items + 1] = it end
                end
                road[#road + 1] = { t = l.t, label = label, items = items }
                if label == "Top Notoriety climbers" and items and items[1] and not story then
                    story = { name = items[1]:match("^(.-)%s*%(") or items[1], what = (items[1]:match("%((.-)%)") or "") }
                end
            end
        end
        if not story then
            for _, r in ipairs(road) do
                if r.label == "Top levelers" and r.items and r.items[1] then story = { name = r.items[1]:match("^(.-)%s*%(") or r.items[1], what = (r.items[1]:match("%((.-)%)") or "") .. " levels", lvl = true } break end
            end
        end
        local function react(sec)
            local rid = "auto:" .. weekKey .. ":" .. sec
            local counts, _, mine = N:Reactions(rid)
            local rx = x0
            for _, r in ipairs(N.REACTS) do
                local label = r.text .. ((counts[r.key] or 0) > 0 and (" " .. counts[r.key]) or "")
                local _, cw = chip(f, label, mine == r.key, rx, cy, function() N:React(rid, r.key); refresh() end)
                rx = rx + cw + 4
            end
            cy = cy + 32
        end
        -- Story of the Week
        if story then
            cy = sectionHead(f, "Story of the Week", x0, cy, w)
            local fs = T(f, "|cfffacc6b" .. story.name .. "|r " .. (story.lvl and ("rose fastest: " .. story.what .. " this week.")
                or ("leads the Notoriety race this week: " .. story.what .. ".")), x0, cy, w, 15, CREAM, "serifBold")
            cy = cy + 30
            react("story")
        end
        -- In the Ledger
        cy = sectionHead(f, "In the Ledger", x0, cy, w)
        if ledger then T(f, ledger, x0, cy, w, 13, IVORY, "serif"); cy = cy + 22 end
        if #mv.joins > 0 then
            T(f, "New Outlaws:", x0, cy, nil, 13, GOLD, "serif"); cy = cy + 20
            cy = nameFlow(f, x0 + 12, cy, w - 12, mv.joins, "joins", 8)
        end
        if GuildOS:IsOfficer() and #mv.leaves > 0 then
            T(f, "Departures (officers only):", x0, cy, nil, 13, GOLD, "serif"); cy = cy + 20
            cy = nameFlow(f, x0 + 12, cy, w - 12, mv.leaves, "leaves", 6, false)
        end
        cy = cy + 6
        if colors then
            cy = sectionHead(f, colors.label, x0, cy, w)
            local items = {}
            for it in (colors.rest .. ","):gmatch("%s*([^,]+),") do items[#items + 1] = it end
            cy = nameFlow(f, x0, cy, w, items, "colors", 6)
            cy = cy + 6
        end
        -- On the Road
        if #road > 0 then
            cy = sectionHead(f, "On the Road", x0, cy, w)
            for _, r in ipairs(road) do
                if r.items and #r.items > 0 then
                    local fs = T(f, r.label .. ":", x0, cy, nil, 13, GOLD, "serif")
                    local lw = (fs:GetStringWidth() or 100) + 8
                    cy = nameFlow(f, x0 + lw, cy, w - lw, r.items, "r_" .. r.label, 6) 
                else
                    T(f, r.t, x0, cy, w, 13, IVORY, "serif"); cy = cy + 22
                end
            end
            cy = cy + 6
            react("road")
        end
        if closing then T(f, closing, x0, cy, w, 13, SOFT, "italic"); cy = cy + 26 end
        return cy
    end

    local function gazetteCard(y, w)
        local d = N:DB()
        local week = N.WeekKey()
        local showWeek = ui.backWeek or week
        local iss = d and d.issues[showWeek]
        local f, cy
        if iss then
            f, cy = card(8, y, w, showWeek == week and "This Week's Gazette" or ("Back issue: week of " .. (date("%B %d", tonumber(showWeek) or 0):gsub(" 0", " "))),
                string.format("Published %s by %s  \194\183  %d Outlaw%s read it", ago(iss.at), tostring(iss.by), N:ReadCount(showWeek), N:ReadCount(showWeek) == 1 and "" or "s"))
            if showWeek == week then N:MarkRead(week) end
        else
            f, cy = card(8, y, w, "This Week's Gazette", "The team's issue is not out yet: here is what OutlawOS wrote for the week so far.")
        end
        local side = w >= 1100
        local mw = side and (w - 36 - 300) or (w - 36)
        -- Masthead
        local issueNo = 0
        for _, i2 in ipairs(N:Issues()) do if tonumber(i2.week) and tonumber(i2.week) <= tonumber(showWeek) then issueNo = issueNo + 1 end end
        if not iss then issueNo = issueNo + 1 end
        T(f, "THE OUTLAW GAZETTE", 18, cy, mw, 28, CREAM, "serifBold", "CENTER"); cy = cy + 36
        T(f, "Week of " .. (date("%B %d", tonumber(showWeek) or 0):gsub(" 0", " ")) .. "   \194\183   Issue No. " .. issueNo .. "   \194\183   Free by choice, bound by bond",
            18, cy, mw, 12, SOFT, "italic", "CENTER"); cy = cy + 22
        for k = 0, 1 do
            local r = f:CreateTexture(nil, "ARTWORK")
            r:SetTexture(WHITE); r:SetVertexColor(0.72, 0.55, 0.25, 0.6)
            r:SetPoint("TOPLEFT", 18, -(cy + k * 3)); r:SetSize(mw, 1)
        end
        cy = cy + 14
        local top = cy
        local text = iss and iss.text or (GuildOS.EKO and GuildOS.EKO.Gazette and select(2, pcall(GuildOS.EKO.Gazette, GuildOS.EKO))) or ""
        if iss then
            local fs = T(f, render(text), 18, cy, mw, 13, IVORY, "serif")
            cy = cy + math.max(30, math.ceil(fs:GetStringHeight() or 100)) + 12
        else
            cy = autoIssue(f, 18, cy, mw, text, week) + 6
        end
        -- The stories of a published issue, each with its reactions.
        if iss then
            local any = false
            for id in tostring(iss.ids or ""):gmatch("[^,]+") do
                local s = d.stories[id]
                if s then
                    if not any then rule(f, cy); cy = cy + 10; T(f, "React to the stories", 18, cy, nil, 15, GOLD, "serifBold"); cy = cy + 26; any = true end
                    T(f, s.title, 18, cy + 4, mw * 0.42, 13, CREAM, "serifBold"):SetWordWrap(false)
                    reactRow(f, s, math.floor(mw * 0.44), cy)
                    cy = cy + 30
                end
            end
        end
        -- The sidebar
        if side then
            local sx, sy = 18 + mw + 20, top
            local v = f:CreateTexture(nil, "ARTWORK")
            v:SetTexture(WHITE); v:SetVertexColor(0.72, 0.55, 0.25, 0.35)
            v:SetPoint("TOPLEFT", sx - 10, -top); v:SetSize(1, math.max(120, cy - top - 10))
            local sw = 280
            sy = sectionHead(f, "Reporter of the Month", sx, sy, sw)
            local rotm = N:ReporterOfMonth()
            T(f, rotm and colored(rotm) or "|cff8f8a7enot named yet|r", sx, sy, sw, 13, IVORY, "serif"); sy = sy + 28
            sy = sectionHead(f, "Next issue", sx, sy, sw)
            local at = N:NextScheduled()
            T(f, at and (date("%A", at) .. ", " .. date("%I:%M %p", at):gsub("^0", "")) or "Whenever the Editor publishes.", sx, sy, sw, 13, IVORY, "serif"); sy = sy + 28
            sy = sectionHead(f, "Got news?", sx, sy, sw)
            T(f, "A funny wipe, a big ding, a great crafter. The team reads every tip.", sx, sy, sw, 12, SOFT, "italic"); sy = sy + 36
            btn(f, "Send a tip", 120, sx, sy, function() ui.tab = "tips"; refresh() end, false, "gold", 26); sy = sy + 40
            sy = sectionHead(f, "Classifieds", sx, sy, sw)
            local ads, shown = N:Ads(), 0
            for _, a in ipairs(ads) do
                if shown < 3 then
                    shown = shown + 1
                    local fs = T(f, "|cfffacc6b[" .. (N.AD_TEXT[a.kind] or "AD") .. "]|r " .. a.text, sx, sy, sw, 12, IVORY, "serif")
                    sy = sy + math.max(18, math.ceil(fs:GetStringHeight() or 16)) + 4
                end
            end
            if shown == 0 then T(f, "No ads this week.", sx, sy, sw, 12, SOFT, "italic"); sy = sy + 22 end
            btn(f, "All classifieds", 130, sx, sy, function() ui.tab = "ads"; refresh() end, false, nil, 24); sy = sy + 34
            if sy > cy then cy = sy end
        end
        return done(f, y, cy)
    end

    local function backCard(y, w)
        local list = N:Issues()
        if #list == 0 then return y end
        local f, cy = card(8, y, w, "Back Issues")
        local x = 18
        local week = N.WeekKey()
        local items = {}
        for i, iss in ipairs(list) do
            if i > 10 then break end
            items[#items + 1] = { key = iss.week, text = (iss.week == week and "This week" or (date("%b %d", tonumber(iss.week) or 0):gsub(" 0", " "))) }
        end
        cy = chips(f, items, 18, cy, w - 18, function(k) return (ui.backWeek or week) == k end, function(k) ui.backWeek = (k ~= week) and k or nil; refresh() end)
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Story Desk (team)
    ------------------------------------------------------------------
    ------------------------------------------------------------------
    -- Story Desk look: painted cards, gold icons, the stories as a table
    ------------------------------------------------------------------
    local function ico(parent, path, x, y, s, layer)
        local t = parent:CreateTexture(nil, layer or "ARTWORK")
        t:SetTexture(path); t:SetSize(s, s); t:SetPoint("TOPLEFT", x, -y)
        return t
    end
    local function art(name) return MEDIA .. name end
    -- A painted card with a big emblem, its title and a line under it; returns the frame and where its body starts.
    local function artCard(y, w, title, sub, emblem)
        local f = CreateFrame("Frame", nil, child, "BackdropTemplate")
        f:SetPoint("TOPLEFT", 8, -y); f:SetWidth(w)
        if BU and BU.Nine then BU.Nine(f, art("gzc_card"), 0.2, 30)
        else
            f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.06, 0.11, 0.9); f:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
        end
        ico(f, art(emblem or "gzk_column"), 18, 14, 46)
        T(f, title, 74, 16, nil, 22, GOLD, "serifBold")
        T(f, sub, 76, 48, w - 100, 13, IVORY, "italic")
        local dv = f:CreateTexture(nil, "ARTWORK")
        dv:SetTexture(art("gzc_divider")); dv:SetPoint("TOPLEFT", 18, -72); dv:SetPoint("TOPRIGHT", -18, -72); dv:SetHeight(10)
        return f, 92
    end
    -- A button with an icon on its left.
    local function iconBtn(parent, text, iconPath, x, y, fn, gold, h, rightAnchor)
        local wd = #text * 8 + 62
        local b = btn(parent, text, wd, x, y, fn, rightAnchor, gold and "gold" or nil, h or 28)
        if b and b.CreateTexture and iconPath then
            local t = b:CreateTexture(nil, "OVERLAY")
            t:SetTexture(iconPath); t:SetSize(18, 18); t:SetPoint("LEFT", b, "LEFT", 10, 0)
            if iconPath:find("Interface\\Icons\\", 1, true) then t:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        end
        return b, wd
    end
    N.TEMPLATE_ICON = { raid = art("gzk_recap"), spot = art("gzk_highlights"), bounty = art("gzk_bounty"), craft = "Interface\\Icons\\Trade_BlackSmithing" }
    N.BEAT_ICON = { dng = art("gzk_recap"), raid = art("gzk_scoreboard"), new = art("gzk_highlights"), econ = art("gzk_coin"),
        world = art("gzk_classifieds"), col = art("gzk_announce"), letter = art("gzk_letters") }
    local STAGE_ICON = { idea = art("gzk_puzzle"), draft = art("gzk_column"), review = art("gzk_letters"), approved = art("gzk_highlights"), published = art("gzk_news") }
    -- The table's columns, from the card's width.
    local function deskCols(w)
        return { head = 52, beat = math.floor(w * 0.40), stage = math.floor(w * 0.52), due = math.floor(w * 0.64), author = math.floor(w * 0.71),
            headW = math.floor(w * 0.40) - 60, beatW = math.floor(w * 0.12) - 8, authorW = math.floor(w * 0.13) }
    end

    local function storyRow(f, s, cy, w)
        local mineS = N.SameName(s.author, me())
        local editor = N:IsEditor()
        local buttons = {}
        local function add(text, fn, gold) buttons[#buttons + 1] = { text = text, fn = fn, gold = gold } end
        local function write()
            writeBox("Write: " .. s.title, "The story (" .. N.BODY_MAX .. " characters at most). Keep it friendly: no real-life details or drama.", s.body, function(t)
                local ok, why = N:SaveStory({ id = s.id, body = t, st = (s.st == "idea") and "draft" or s.st })
                if not ok and why then GuildOS:Print(why) end
                refresh()
            end)
        end
        if (mineS or editor) and s.st ~= "published" then add("Write", write) end
        if s.st == "idea" and not mineS then add("Claim", function() N:SaveStory({ id = s.id, author = me(), st = "draft" }); refresh() end) end
        if (s.st == "idea" or s.st == "draft") and (mineS or editor) then
            add("Due", function()
                local opts = { 1, 2, 3, 5, 7 }
                local cur = s.due and math.floor((s.due - time()) / 86400 + 0.5) or 0
                local nextD
                for _, o in ipairs(opts) do if o > cur then nextD = o break end end
                N:SaveStory({ id = s.id, due = nextD and (time() + nextD * 86400) or false }); refresh()
            end)
            add("Interview", function()
                writeBox("Interview for: " .. s.title, "First line: who to ask. Then up to " .. N.Q_MAX .. " questions, one per line.", "", function(t)
                    local lines = {}
                    for l in tostring(t or ""):gmatch("[^\n]+") do lines[#lines + 1] = l end
                    local who = table.remove(lines, 1)
                    local ok, why = N:AskInterview(who and who:match("^%s*(.-)%s*$"), s.id, lines)
                    if not ok and why then GuildOS:Print(why) elseif ok then GuildOS:Print("Interview sent to " .. tostring(who) .. ".") end
                    refresh()
                end)
            end)
            add("Quote", function() ui.quoteFor = (ui.quoteFor ~= s.id) and s.id or nil; refresh() end)
            add("Submit", function() N:SetStatus(s.id, "review"); refresh() end, true)
        end
        if s.st == "review" and editor then
            add("Approve", function() N:SetStatus(s.id, "approved"); refresh() end, true)
            add("Send back", function()
                writeBox("Send back: " .. s.title, "A note for the writer: what to change.", "", function(t)
                    N:SetStatus(s.id, "draft", (t and t ~= "") and t or "See the Editor."); refresh()
                end)
            end)
        end
        if s.st == "approved" and editor then add("Unapprove", function() N:SetStatus(s.id, "review"); refresh() end) end
        if (mineS or editor) and s.st ~= "published" then
            add(ui.confirm == s.id and "Sure?" or "Remove", function()
                if ui.confirm == s.id then ui.confirm = nil; N:SetStatus(s.id, "gone") else ui.confirm = s.id end
                refresh()
            end)
        end
        -- the row: a line of the table, its other actions under "Move..."
        local C = deskCols(w)
        local extra = (s.note and s.st == "draft") and 20 or 0
        local open = ui.rowOpen == s.id
        local row = CreateFrame("Frame", nil, f, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 14, -cy); row:SetPoint("TOPRIGHT", -14, -cy); row:SetHeight(40 + extra + (open and 38 or 0))
        row:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        row:SetBackdropColor(0.02, 0.04, 0.08, 0.6); row:SetBackdropBorderColor(0.55, 0.42, 0.22, 0.35)
        ico(row, art("gzk_news"), 12, 9, 22)
        T(row, s.title, C.head - 14, 11, C.headW, 15, CREAM, "serif"):SetWordWrap(false)
        T(row, N.BEAT_TEXT[s.beat] or "News", C.beat - 14, 12, C.beatW, 13, IVORY, "serif"):SetWordWrap(false)
        -- the stage, as a pill
        local pill = CreateFrame("Frame", nil, row)
        pill:SetPoint("TOPLEFT", C.stage - 14, -6); pill:SetSize(140, 28)
        if BU and BU.Nine then BU.Nine(pill, art("gzc_inset"), 0.06, 8, "BORDER") end
        ico(pill, STAGE_ICON[s.st] or art("gzk_column"), 12, 6, 16)
        T(pill, N.STATUS_TEXT[s.st] or s.st, 34, 7, 100, 13, s.st == "review" and GOLD or CREAM, "serif")
        local dueTxt = "-"
        if s.due and s.st ~= "published" and s.st ~= "approved" then
            dueTxt = s.due < time() and "|cffff7a5aLATE|r" or (date("%b %d", s.due):gsub(" 0", " "))
        end
        T(row, dueTxt, C.due - 14, 12, C.author - C.due - 6, 13, IVORY, "serif")
        T(row, colored(s.author or "?"), C.author - 14, 12, C.authorW, 13, IVORY, "serif"):SetWordWrap(false)
        -- Edit (write) and Move... (everything else)
        local writeB, rest
        for _, b in ipairs(buttons) do if b.text == "Write" then writeB = b else rest = rest or {}; rest[#rest + 1] = b end end
        local rx = -8
        if rest then
            btn(row, open and "Close" or "Move...", 86, rx, 7, function() ui.rowOpen = (ui.rowOpen ~= s.id) and s.id or nil; refresh() end, true, nil, 26)
            rx = rx - 90
        end
        if writeB then btn(row, "Edit", 72, rx, 7, writeB.fn, true, nil, 26) end
        if extra > 0 then T(row, "|cffffb070Editor:|r " .. s.note, C.head - 14, 34, w - C.head - 40, 12, IVORY, "italic"):SetWordWrap(false) end
        if open and rest then
            local ax = C.head - 14
            T(row, "Move or do:", ax, 44 + extra, nil, 12, GOLDL or GOLD, "italic")
            ax = ax + 80
            for _, b in ipairs(rest) do
                local wd = math.max(70, #b.text * 8 + 20)
                btn(row, b.text, wd, ax, 40 + extra, b.fn, false, b.gold and "gold" or nil, 26)
                ax = ax + wd + 6
            end
        end
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(s.title, 1, 0.82, 0.2, true)
            local meta = colored(s.author or "?") .. "  \194\183  " .. ago(math.floor((s.rev or 0) / 100)) .. ((s.body or "") ~= "" and ("  \194\183  " .. #s.body .. " characters") or "  \194\183  not written yet")
                .. (s.tipFrom and ("  \194\183  tip from " .. s.tipFrom) or "")
            GameTooltip:AddLine(meta, 0.7, 0.7, 0.7, true)
            GameTooltip:AddLine((s.body or "") ~= "" and s.body or "Not written yet.", 1, 1, 1, true); GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cy = cy + 44 + extra + (open and 38 or 0)
        -- Interviews and quotes for this story: answers and allowed quotes go into it with one click.
        for _, iv in ipairs(N:Interviews()) do
            if iv.story == s.id and iv.st ~= "gone" then
                local st = iv.st == "answered" and "|cff8fd07aanswered|r" or (iv.st == "declined" and "|cffcc8866declined|r" or "waiting")
                T(f, "Interview with " .. colored(iv.to) .. ": " .. st, 30, cy + 4, w - 220, 12, SOFT, "serif")
                if iv.st == "answered" and (mineS or editor) then
                    btn(f, "Add to story", 120, -18, cy, function()
                        local qs, as = {}, {}
                        for q in tostring(iv.qs or ""):gmatch("[^\n]+") do qs[#qs + 1] = q end
                        for a in (tostring(iv.ans or "") .. "\n"):gmatch("(.-)\n") do as[#as + 1] = a end
                        local qa = {}
                        for i, q in ipairs(qs) do qa[#qa + 1] = "Q: " .. q .. "\nA: " .. (as[i] or "") end
                        N:SaveStory({ id = s.id, body = ((s.body or "") ~= "" and (s.body .. "\n\n") or "") .. table.concat(qa, "\n") })
                        refresh()
                    end, true, nil, 22)
                end
                cy = cy + 24
            end
        end
        for _, q in ipairs(N:Quotes()) do
            if q.story == s.id then
                local st = q.st == "yes" and "|cff8fd07aOK to print|r" or (q.st == "no" and "|cffcc8866said no|r" or "asked")
                T(f, "Quote from " .. colored(q.who) .. " (" .. st .. "): \226\128\156" .. q.text .. "\226\128\157", 30, cy + 4, w - 220, 12, SOFT, "serif"):SetWordWrap(false)
                if q.st == "yes" and (mineS or editor) then
                    btn(f, "Add to story", 120, -18, cy, function()
                        N:SaveStory({ id = s.id, body = ((s.body or "") ~= "" and (s.body .. "\n") or "") .. "\"" .. q.text .. "\" - " .. q.who })
                        refresh()
                    end, true, nil, 22)
                end
                cy = cy + 24
            end
        end
        -- The quote picker: recent guild chat lines.
        if ui.quoteFor == s.id then
            local GC = GuildOS.GuildChat
            local okE, list = pcall(function() return GC and GC:Entries() end)
            list = okE and list or {}
            T(f, "Pick a line from guild chat. The speaker is asked before it can be printed.", 30, cy + 2, w - 60, 12, GOLD, "italic"); cy = cy + 22
            local shown = 0
            for i = #list, 1, -1 do
                local e = list[i]
                local who, msg = e and (e.n or e.name or e.author), e and (e.m or e.text or e.msg)
                if who and msg and shown < 12 then
                    shown = shown + 1
                    T(f, colored(N.short(who)) .. ": " .. tostring(msg), 30, cy + 4, w - 180, 12, IVORY, "serif"):SetWordWrap(false)
                    btn(f, "Ask", 70, -18, cy, function() N:AskQuote(N.short(who), tostring(msg), s.id); ui.quoteFor = nil; refresh() end, true, nil, 22)
                    cy = cy + 24
                end
            end
            if shown == 0 then T(f, "No guild chat seen yet this session.", 30, cy, nil, 12, SOFT, "italic"); cy = cy + 22 end
        end
        return cy
    end

    local function templatesCard(y, w)
        local f, cy = artCard(y, w, "Start a Story", "Pick a template, or start from guild data below to get rolling.", "gzk_column")
        T(f, "Templates:", 20, cy + 6, nil, 14, GOLD, "serifBold")
        local x = 180
        for _, tp in ipairs(N.TEMPLATES) do
            local _, bw = iconBtn(f, (tp.text:gsub("(%a)(%w*)", function(a2, b2) return a2:upper() .. b2 end)), N.TEMPLATE_ICON[tp.key], x, cy, function()
                local ok, rec = N:SaveStory({ title = tp.title .. "...", body = tp.body, beat = tp.beat, st = "draft" })
                if not ok then GuildOS:Print(rec) return end
                writeBox("Headline", "The headline for your " .. tp.text:lower() .. ".", tp.title, function(t)
                    if t and t ~= "" then N:SaveStory({ id = rec.id, title = t }) end
                    refresh()
                end)
                refresh()
            end, false, 30)
            x = x + bw + 8
        end
        cy = cy + 42
        local list = N:Starters()
        if #list > 0 then
            for i, st in ipairs(list) do
                if i > 8 then break end
                local covers = N:CoverOf(st.beat)
                T(f, st.head .. ":", 20, cy + 6, 220, 13, GOLD, "serif"):SetWordWrap(false)
                T(f, st.text .. (#covers > 0 and ("  |cff8f8a7e(" .. table.concat(covers, ", ") .. "'s beat)|r") or ""), 250, cy + 6, w - 250 - 150, 13, IVORY, "serif"):SetWordWrap(false)
                btn(f, "Start story", 120, -20, cy + 2, function()
                    local ok, why = N:SaveStory({ title = st.head, body = st.text, st = "draft", beat = st.beat })
                    if not ok and why then GuildOS:Print(why) end
                    refresh()
                end, true, nil, 26)
                cy = cy + 30
            end
        end
        local dv = f:CreateTexture(nil, "ARTWORK")
        dv:SetTexture(art("gzc_divider")); dv:SetPoint("TOPLEFT", 18, -(cy + 4)); dv:SetPoint("TOPRIGHT", -18, -(cy + 4)); dv:SetHeight(10)
        cy = cy + 20
        T(f, "Or your own:", 20, cy + 6, nil, 14, GOLD, "serifBold")
        local tb = box(f, w - 180 - 280, 150, cy + 2, "Headline", "title", N.TITLE_MAX)
        btn(f, "Save as idea", 124, -144, cy, function()
            local ok, why = N:SaveStory({ title = tb:GetText(), beat = ui.beat, st = "idea" })
            if not ok then GuildOS:Print(why) else ui.drafts.title = "" end
            tb:ClearFocus(); refresh()
        end, true, nil, 32)
        btn(f, "Write it", 116, -20, cy, function()
            local ok, rec = N:SaveStory({ title = tb:GetText(), beat = ui.beat, st = "draft" })
            if not ok then GuildOS:Print(rec) return end
            ui.drafts.title = ""; tb:ClearFocus()
            writeBox("Write: " .. rec.title, "The story (" .. N.BODY_MAX .. " characters at most).", "", function(t) N:SaveStory({ id = rec.id, body = t }); refresh() end)
            refresh()
        end, true, "gold", 32)
        cy = cy + 42
        T(f, "Beat:", 20, cy + 6, nil, 14, GOLD, "serifBold")
        local bx = 150
        for _, bt in ipairs(N.BEATS) do
            local wd = #bt.text * 8 + 62
            if bx + wd > w - 20 and bx > 150 then bx = 150; cy = cy + 34 end
            iconBtn(f, bt.text, N.BEAT_ICON[bt.key], bx, cy, function() ui.beat = bt.key; refresh() end, ui.beat == bt.key, 28)
            bx = bx + wd + 6
        end
        cy = cy + 44
        f:SetHeight(cy)
        return y + cy + 10
    end

    local function deskCard(y, w)
        local f, cy = artCard(y, w, "The Story Desk", "Track stories, move them through review, and get them in the paper.", "gzk_column")
        local C = deskCols(w)
        -- the table's header
        local hd = CreateFrame("Frame", nil, f)
        hd:SetPoint("TOPLEFT", 14, -cy); hd:SetPoint("TOPRIGHT", -14, -cy); hd:SetHeight(30)
        if BU and BU.Nine then BU.Nine(hd, art("gzc_inset"), 0.06, 8, "BORDER") end
        for _, c in ipairs({ { "Headline", C.head - 14 }, { "Beat", C.beat - 14 }, { "Stage", C.stage + 40 }, { "Due", C.due - 14 }, { "Author", C.author - 14 } }) do
            T(hd, c[1], c[2], 7, nil, 14, GOLD, "serifBold")
        end
        T(hd, "Actions", -40, 7, nil, 14, GOLD, "serifBold", "RIGHT")
        cy = cy + 36
        local any = false
        for _, st in ipairs({ "review", "draft", "idea", "approved" }) do
            for _, s in ipairs(N:Stories(st)) do any = true; cy = storyRow(f, s, cy, w) end
        end
        if not any then T(f, "No stories yet. Start one above, or from a tip.", 20, cy + 4, w - 40, 14, SOFT, "italic"); cy = cy + 30 end
        cy = cy + 10
        f:SetHeight(cy)
        return y + cy + 10
    end

    ------------------------------------------------------------------
    -- Tip Line
    ------------------------------------------------------------------
    local function tipCard(y, w)
        local f, cy = card(8, y, w, "Send a Tip", "A funny wipe, a big ding, a great crafter, a shoutout. The Gazette team reads every tip.")
        if ui.about then
            T(f, "About: " .. colored(ui.about) .. "  |cff8f8a7e(right-click someone in the Ledger to tip about them)|r", 18, cy, w - 36, 12, IVORY, "serif")
            cy = cy + 22
        end
        local tb = box(f, w - 36 - 120, 18, cy, "Your tip (" .. N.TIP_MAX .. " characters)", "tip", N.TIP_MAX)
        btn(f, "Send", 110, -18, cy, function()
            local ok, why = N:SendTip(tb:GetText(), ui.tipBeat, ui.anon, ui.about)
            if not ok then GuildOS:Print(why) else ui.drafts.tip = ""; ui.about = nil; GuildOS:Print("Tip sent to the Newsroom. Thank you!") end
            tb:ClearFocus(); refresh()
        end, true, "gold")
        cy = cy + 34
        T(f, "Beat:", 18, cy + 4, nil, 13, GOLD, "serif")
        local list = { { key = "any", text = "Any" } }
        for _, b in ipairs(N.BEATS) do list[#list + 1] = b end
        cy = chips(f, list, 70, cy, w - 18, function(k) return (ui.tipBeat or "any") == k end, function(k) ui.tipBeat = (k ~= "any") and k or nil; refresh() end)
        local _, aw = chip(f, "Send anonymously", ui.anon and true or false, 18, cy, function() ui.anon = not ui.anon or nil; refresh() end)
        T(f, "The team sees \"Anonymous\"; officers can still see who sent it.", 18 + aw + 10, cy + 5, w - aw - 60, 12, SOFT, "italic")
        cy = cy + 32
        T(f, "A tip that makes it into the Gazette earns you +1 Notoriety and a \"tipped by\" credit.", 18, cy, w - 36, 12, SOFT, "italic")
        cy = cy + 22
        return done(f, y, cy)
    end

    local function tipsList(y, w)
        local team = N:IsTeam()
        local f, cy = card(8, y, w, team and "Tips" or "Your Tips", team and "Make a tip a story (it lands on the Story Desk as an idea, with credit) or dismiss it." or nil)
        local shown = 0
        for _, t in ipairs(N:Tips()) do
            if (team or N.SameName(t.from, me())) and shown < 30 then
                shown = shown + 1
                local col = t.st == "open" and IVORY or SOFT
                local covers = t.beat and N:CoverOf(t.beat) or {}
                T(f, colored(N:TipFrom(t)) .. "  |cff8f8a7e" .. ago(t.at) .. (t.beat and ("  \194\183  " .. N.BEAT_TEXT[t.beat]) or "")
                    .. (#covers > 0 and (" (" .. table.concat(covers, ", ") .. ")") or "") .. (t.about and ("  \194\183  about " .. t.about) or "")
                    .. (t.st ~= "open" and ("  \194\183  " .. (t.st == "used" and "made a story" or "dismissed")) or "") .. "|r", 18, cy, w - 260, 12, SOFT, "serif"):SetWordWrap(false)
                -- The whole tip, wrapped: a tip can run to 600 characters.
                local body = T(f, "\226\128\156" .. t.text .. "\226\128\157", 18, cy + 18, w - 260, 13, col, "italic")
                body:SetWordWrap(true)
                local bodyH = math.ceil(body:GetStringHeight() or 16)
                if team and t.st == "open" then
                    btn(f, "Make story", 110, -110, cy + 4, function()
                        local ok, why = N:SaveStory({ title = t.text:sub(1, N.TITLE_MAX), body = t.text, beat = t.beat or "world", st = "idea",
                            tipFrom = (not t.anon) and t.from or nil })
                        if ok then N:SetTip(t.id, "used") elseif why then GuildOS:Print(why) end
                        refresh()
                    end, true, "gold", 24)
                    btn(f, "Dismiss", 88, -18, cy + 4, function() N:SetTip(t.id, "dismissed"); refresh() end, true, nil, 24)
                end
                cy = cy + math.max(44, 18 + bodyH + 10)
            end
        end
        if shown == 0 then T(f, team and "No tips yet." or "You have not sent a tip yet.", 18, cy, nil, 13, SOFT, "italic"); cy = cy + 26 end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Classifieds
    ------------------------------------------------------------------
    local function adsCard(y, w)
        local f, cy = card(8, y, w, "Classifieds", "Buying, selling, or looking for a crafter or a group? An ad runs " .. N.AD_DAYS .. " days and goes in the next Gazette.")
        T(f, "Kind:", 18, cy + 4, nil, 13, GOLD, "serif")
        cy = chips(f, N.AD_KINDS, 70, cy, w - 18, function(k) return ui.adKind == k end, function(k) ui.adKind = k; refresh() end)
        local tb = box(f, w - 36 - 120, 18, cy, "Your ad (" .. N.AD_MAX .. " characters)", "ad", N.AD_MAX)
        btn(f, "Post", 110, -18, cy, function()
            local ok, why = N:PostAd(ui.adKind, tb:GetText())
            if not ok then GuildOS:Print(why) else ui.drafts.ad = "" end
            tb:ClearFocus(); refresh()
        end, true, "gold")
        cy = cy + 40
        btn(f, "Open the Marketplace", 190, 18, cy, function() if UI.OpenWindow then UI:OpenWindow("market") end end)
        btn(f, "Open Crafts", 130, 214, cy, function() if UI.OpenWindow then UI:OpenWindow("recipes") end end)
        cy = cy + 36
        rule(f, cy); cy = cy + 10
        local list = N:Ads()
        if #list == 0 then T(f, "No ads this week.", 18, cy, nil, 13, SOFT, "italic"); cy = cy + 26 end
        for _, a in ipairs(list) do
            T(f, "|cfffacc6b[" .. (N.AD_TEXT[a.kind] or "AD") .. "]|r " .. a.text, 18, cy + 4, w - 300, 13, IVORY, "serif"):SetWordWrap(false)
            T(f, colored(a.from) .. "  |cff8f8a7e" .. ago(a.at) .. "|r", -200, cy + 5, 180, 12, SOFT, "serif", "RIGHT")
            if N.SameName(a.from, me()) or N:IsEditor() then
                btn(f, "Remove", 80, -18, cy, function() N:RemoveAd(a.id); refresh() end, true, nil, 24)
            else
                btn(f, "Whisper", 80, -18, cy, function() if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. a.from .. " ") end end, true, nil, 24)
            end
            cy = cy + 30
        end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- This week's issue (team)
    ------------------------------------------------------------------
    local function issueCard(y, w)
        local editor = N:IsEditor()
        local list = N:IssueStories()
        local f, cy = card(8, y, w, "This Week's Issue", "The approved stories by section (Lead, Features, Briefs), then the classifieds and the week in numbers.")
        if #list == 0 then T(f, "No approved stories yet. The Editor approves them on the Story Desk.", 18, cy, w - 36, 13, SOFT, "italic"); cy = cy + 28 end
        local lastSec
        for _, s in ipairs(list) do
            local sec = s.sec or "feature"
            if sec ~= lastSec then T(f, (N.SEC_TEXT[sec] or "Features"):upper(), 18, cy, nil, 13, GOLD, "serifBold"); cy = cy + 22; lastSec = sec end
            T(f, s.title, 18, cy + 4, w - 520, 15, CREAM, "serifBold"):SetWordWrap(false)
            T(f, (N.BEAT_TEXT[s.beat] or "") .. ", by " .. tostring(s.author), 18, cy + 26, w - 520, 12, SOFT, "serif"):SetWordWrap(false)
            if editor then
                local sx = w - 470
                for _, sc in ipairs(N.SECTIONS) do
                    local _, cw = chip(f, sc.text, sec == sc.key, sx, cy + 6, function() N:SaveStory({ id = s.id, sec = sc.key, slot = 99 }); refresh() end)
                    sx = sx + cw + 4
                end
                btn(f, "Up", 46, -118, cy + 6, function() N:Move(s.id, -1); refresh() end, true, nil, 24)
                btn(f, "Down", 56, -58, cy + 6, function() N:Move(s.id, 1); refresh() end, true, nil, 24)
                btn(f, "Out", 36, -18, cy + 6, function() N:SetStatus(s.id, "review"); refresh() end, true, nil, 24)
            end
            cy = cy + 50
        end
        cy = cy + 6
        btn(f, "Copy for Discord", 170, 18, cy, function()
            local parts = N:DiscordParts()
            local out = {}
            for i, p in ipairs(parts) do out[#out + 1] = (#parts > 1 and ("===== Post " .. i .. " of " .. #parts .. " (copy one at a time) =====\n") or "") .. p end
            GuildOS:ShowExportPopup("The Outlaw Gazette for Discord" .. (#parts > 1 and (" (" .. #parts .. " posts)") or ""), table.concat(out, "\n\n"), 320)
        end, false, "gold")
        btn(f, ui.preview and "Hide preview" or "Preview", 120, 194, cy, function() ui.preview = not ui.preview; refresh() end)
        if editor then
            local pb = btn(f, "Publish to the Gazette", 210, -18, cy, function()
                local ok, why = N:PublishIssue()
                if not ok then GuildOS:Print(why) else GuildOS:Print("The issue is out: everyone with OutlawOS can read it.") end
                refresh()
            end, true, "gold")
            if not N:CanPublish() then pb:SetAlpha(0.5) end
        end
        cy = cy + 40
        if ui.preview then
            rule(f, cy); cy = cy + 10
            local fs = T(f, render(N:IssueText(false)), 18, cy, w - 36, 13, IVORY, "serif")
            cy = cy + math.max(40, math.ceil(fs:GetStringHeight() or 200)) + 10
        end
        -- Officers: the schedule and the Discord ping line.
        if GuildOS:IsOfficer() then
            rule(f, cy); cy = cy + 10
            local sch = N:Schedule()
            T(f, "Publish on a schedule", 18, cy, nil, 15, GOLD, "serifBold")
            local nextAt = N:NextScheduled()
            T(f, sch and ("Every " .. N.DAYS[sch.dow + 1] .. " at " .. ((sch.hour % 12 == 0) and 12 or (sch.hour % 12)) .. (sch.hour >= 12 and " PM" or " AM")
                .. (nextAt and ("  \194\183  next " .. date("%a %b %d", nextAt)) or "") .. ". A Guild Master or Co-GM must be online then.") or "Off: publish by hand.",
                220, cy + 2, w - 240, 12, SOFT, "italic")
            cy = cy + 28
            local days = {}
            for i, dn in ipairs(N.DAYS) do days[i] = { key = i - 1, text = dn:sub(1, 3) } end
            cy = chips(f, days, 18, cy, w - 18, function(k) return sch and sch.dow == k end, function(k)
                N:SetSchedule((sch and sch.dow == k) and nil or k, sch and sch.hour or 21); C_Timer.After(0.3, refresh)
            end)
            if sch then
                local hours = { 12, 15, 18, 19, 20, 21, 22 }
                local items = {}
                for _, h in ipairs(hours) do items[#items + 1] = { key = h, text = ((h % 12 == 0) and 12 or (h % 12)) .. (h >= 12 and " PM" or " AM") } end
                cy = chips(f, items, 18, cy, w - 18, function(k) return sch.hour == k end, function(k) N:SetSchedule(sch.dow, k); C_Timer.After(0.3, refresh) end)
            end
            T(f, "Discord ping line (put at the top of the Discord post, e.g. @Gazette):", 18, cy + 4, nil, 13, GOLD, "serif"); cy = cy + 26
            local E = GuildOS.EKO
            local cur = E and E.GetShared and E:GetShared("newsping")
            if ui.drafts.ping == nil then ui.drafts.ping = type(cur) == "string" and cur or "" end
            local pbx = box(f, w - 36 - 120, 18, cy, "e.g. <@&role id> or @everyone", "ping", 80)
            btn(f, "Save", 110, -18, cy, function()
                if E and E.SetShared then E:SetShared("newsping", pbx:GetText() ~= "" and pbx:GetText() or nil) end
                pbx:ClearFocus(); refresh()
            end, true)
            cy = cy + 36
        end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Applications (Editor and Guild Master)
    ------------------------------------------------------------------
    local function appsCard(y, w)
        local f, cy = card(8, y, w, "Applications", "People who applied to join the Gazette team. Only the Editor and the Guild Master see this.")
        local list = N:Applications()
        local canGive = GuildOS:IsOfficer()
        if #list == 0 then T(f, "No applications yet. Members apply from the Team tab.", 18, cy, nil, 13, SOFT, "italic"); cy = cy + 28 end
        local STT = { open = "|cfffacc6bNew|r", accepted = "|cff7fd28aAccepted|r", declined = "|cff8f8a7eDeclined|r", withdrawn = "|cff8f8a7eWithdrawn|r", recommended = "|cff7fd28aRecommended, waiting for an officer|r" }
        local declBox = box(f, w - 36, 18, cy, "Optional note shown to the applicant if you decline (" .. N.APP_NOTE_MAX .. " characters)", "declnote", N.APP_NOTE_MAX)
        cy = cy + 36
        for i, a in ipairs(list) do
            if i > 25 then break end
            local trial = (a.st == "accepted" and a.dat) and ("  |cff8f8a7e(trial ends " .. date("%b %d", a.dat + N.TRIAL_DAYS * 86400) .. ")|r") or ""
            T(f, colored(a.from) .. "  |cff8f8a7e" .. ago(a.at) .. "  \194\183  for " .. a.role .. (a.beats ~= "" and ("  \194\183  " .. N.ListBeats(a.beats)) or "") .. "|r  " .. (STT[a.st] or "") .. trial,
                18, cy, w - 330, 12, SOFT, "serif"):SetWordWrap(false)
            T(f, "\226\128\156" .. a.text .. "\226\128\157", 18, cy + 18, w - 330, 13, a.st == "open" and IVORY or SOFT, "italic"):SetWordWrap(false)
            local rx = -18
            if a.st == "open" or a.st == "recommended" then
                btn(f, "Decline", 80, rx, cy + 4, function() N:DecideApp(a.id, "declined", declBox:GetText()); ui.drafts.declnote = ""; refresh() end, true, nil, 24)
                rx = rx - 90
                if a.st == "open" or canGive then
                    btn(f, canGive and "Accept" or "Recommend", 100, rx, cy + 4, function()
                        local ok, res = N:DecideApp(a.id, "accepted")
                        if ok and res == "recommended" then GuildOS:Print("Recommended. An officer adds them to the team.") elseif ok then GuildOS:Print(a.from .. " is on the Gazette team.") elseif res then GuildOS:Print(res) end
                        refresh()
                    end, true, "gold", 24)
                    rx = rx - 110
                end
            end
            btn(f, "Whisper", 80, rx, cy + 4, function() if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. a.from .. " ") end end, true, nil, 24)
            if a.link and a.link ~= "" then
                T(f, "|cff8f8a7eSample:|r " .. a.link, 18, cy + 36, w - 330, 12, SOFT, "serif"):SetWordWrap(false)
                cy = cy + 18
            end
            if a.st == "declined" and a.note and a.note ~= "" then
                T(f, "|cff8f8a7eNote sent:|r " .. a.note, 18, cy + 36, w - 330, 12, SOFT, "italic"):SetWordWrap(false)
                cy = cy + 18
            end
            cy = cy + 44
        end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- Short Story of the Week
    ------------------------------------------------------------------
    local function winnerCard(y, w)
        local week = ui.backWeek or N.WeekKey()
        local win = N:WinnerShort(week)
        if not win then return y end
        local f, cy = card(8, y, w, "Short Story of the Week", "Theme: " .. (N:ThemeFor(week)))
        T(f, win.title, 18, cy, w - 36, 18, CREAM, "serifBold"); cy = cy + 28
        T(f, "by " .. colored(win.from), 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22
        local fs = T(f, win.body, 18, cy, w - 36, 13, IVORY, "serif")
        cy = cy + math.max(24, math.ceil(fs:GetStringHeight() or 60)) + 12
        local rid = "auto:" .. week .. ":short"
        local counts, _, mine = N:Reactions(rid)
        local rx = 18
        for _, r in ipairs(N.REACTS) do
            local label = r.text .. ((counts[r.key] or 0) > 0 and (" " .. counts[r.key]) or "")
            local _, cw = chip(f, label, mine == r.key, rx, cy, function() N:React(rid, r.key); refresh() end)
            rx = rx + cw + 4
        end
        cy = cy + 34
        return done(f, y, cy)
    end

    local function shortCard(y, w)
        local week = N.WeekKey()
        local theme, custom = N:ThemeFor(week)
        local f, cy = card(8, y, w, "Short Story of the Week", "A new theme every week. Anyone may enter; the Editor picks a winner, who is printed in the Gazette and earns +3 Notoriety and a raffle entry.")
        T(f, "This week's theme:", 18, cy + 2, nil, 14, GOLD, "serifBold")
        T(f, "\226\128\156" .. theme .. "\226\128\157", 170, cy, w - 200, 18, CREAM, "serifBold")
        cy = cy + 30
        if N:IsEditor() then
            local tb = box(f, 340, 18, cy, custom and "Change the theme" or "Set your own theme (or keep the suggestion)", "theme", 80)
            btn(f, "Set theme", 110, 370, cy, function()
                local ok, why = N:SetTheme(tb:GetText())
                if not ok and why then GuildOS:Print(why) else ui.drafts.theme = "" end
                tb:ClearFocus(); C_Timer.After(0.2, refresh)
            end, false, "gold")
            cy = cy + 34
            T(f, "The theme shown is " .. (custom and "yours." or "a suggestion until you set one.") .. " It changes each week.", 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22
        end
        rule(f, cy); cy = cy + 12
        local mine = N:MyShort()
        local won = N:WinnerShort()
        T(f, "Your entry", 18, cy, nil, 15, GOLD, "serifBold"); cy = cy + 26
        if mine and mine.st ~= "entry" then
            T(f, "\226\128\156" .. mine.title .. "\226\128\157  \194\183  " .. (mine.st == "chosen" and "|cff7fd28aYou won this week!|r" or "|cff8f8a7enot picked this week. Try again next week!|r"), 18, cy, w - 36, 13, IVORY, "serif"); cy = cy + 28
        elseif won then
            T(f, "This week's winner is chosen. A new theme starts next week.", 18, cy, w - 36, 13, SOFT, "italic"); cy = cy + 28
        else
            if mine then T(f, "Sent: \226\128\156" .. mine.title .. "\226\128\157 (" .. #mine.body .. " characters). You can change it until the Editor reviews it.", 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22 end
            local tb = box(f, 360, 18, cy, "Title (" .. N.SHORT_TITLE .. " characters)", "stTitle", N.SHORT_TITLE)
            if mine and (ui.drafts.stTitle or "") == "" then tb:SetText(mine.title) end
            btn(f, mine and "Edit and resend" or "Write and submit", 170, 390, cy, function()
                local title = tb:GetText()
                writeBox("Short story: " .. (title ~= "" and title or "untitled"), "On the theme \226\128\156" .. theme .. "\226\128\157. Up to " .. N.SHORT_MAX .. " characters. Keep it friendly: no real-life details or drama.",
                    mine and mine.body or "", function(t)
                        local ok, why = N:SubmitShort(title, t)
                        if not ok and why then GuildOS:Print(why) else GuildOS:Print("Your short story was " .. tostring(why) .. ". Good luck!"); ui.drafts.stTitle = "" end
                        refresh()
                    end)
            end, false, "gold")
            cy = cy + 36
        end
        return done(f, y, cy)
    end

    local function reviewCard(y, w, week)
        local f, cy = card(8, y, w, "Entries", "Only the Editor and officers see entries until one is picked. Read them, then pick a winner or decline.")
        local list = N:Shorts(week)
        if #list == 0 then T(f, "No entries yet this week.", 18, cy, nil, 13, SOFT, "italic"); cy = cy + 28 end
        for _, r in ipairs(list) do
            local st = r.st == "chosen" and "|cff7fd28aWINNER|r" or (r.st == "declined" and "|cff8f8a7edeclined|r" or "|cfffacc6bnew|r")
            T(f, colored(r.from) .. "  |cff8f8a7e" .. ago(r.at) .. "  \194\183  " .. #r.body .. " characters|r  " .. st, 18, cy, w - 400, 12, SOFT, "serif"):SetWordWrap(false)
            T(f, "\226\128\156" .. r.title .. "\226\128\157", 18, cy + 18, w - 400, 14, r.st == "entry" and CREAM or SOFT, "serifBold"):SetWordWrap(false)
            local rx = -18
            if r.st ~= "declined" then btn(f, "Decline", 80, rx, cy + 6, function() N:ReviewShort(r.id, "declined"); refresh() end, true, nil, 24); rx = rx - 90 end
            if r.st ~= "chosen" then btn(f, "Pick winner", 110, rx, cy + 6, function() N:ReviewShort(r.id, "chosen"); refresh() end, true, "gold", 24); rx = rx - 120 end
            btn(f, "Read", 70, rx, cy + 6, function()
                if GuildOS.ShowExportPopup then GuildOS:ShowExportPopup(r.title .. " (by " .. tostring(r.from) .. ")", r.body) end
            end, true, nil, 24)
            cy = cy + 48
        end
        return done(f, y, cy)
    end

    ------------------------------------------------------------------
    -- The Gazette front page (1.51.36): a newspaper laid out on the mockup's art (Media/gz_*.tga),
    -- placed in the mockup's own coordinates scaled to the panel's width.
    ------------------------------------------------------------------
    local INK, INK_SOFT = { 0.20, 0.11, 0.04 }, { 0.36, 0.22, 0.10 }
    local GOLDL = { 0.96, 0.78, 0.40 }
    local function TX(parent, name, x, y, w, h, l, r, t, b)
        local tx = parent:CreateTexture(nil, "ARTWORK")
        tx:SetTexture(MEDIA .. name)
        tx:SetPoint("TOPLEFT", x, -y); tx:SetSize(w, h)
        if l then tx:SetTexCoord(l, r, t, b) end
        return tx
    end
    -- A texture in three slices, so its ends keep their shape when it stretches.
    local function three(parent, name, x, y, w, h, capL, capR, texW)
        local cl, cr = capL / texW, capR / texW
        local lw, rw = math.floor(h * capL / 64), math.floor(h * capR / 64)
        TX(parent, name, x, y, lw, h, 0, cl, 0, 1)
        TX(parent, name, x + lw, y, math.max(1, w - lw - rw), h, cl, 1 - cr, 0, 1)
        TX(parent, name, x + w - rw, y, rw, h, 1 - cr, 1, 0, 1)
    end
    local function PT(parent, text, x, y, w, size, col, kind, justify, shadow)
        local fs = T(parent, text, x, y, w, size, col, kind, justify)
        -- Right-aligned text at a positive x is placed from the left, in a box of width w (the mockup pages).
        if justify == "RIGHT" and x >= 0 then fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", x, -y) end
        if not shadow then fs:SetShadowOffset(0, 0) end
        return fs
    end
    local function hot(parent, x, y, w, h, onClick, tip)
        local b = CreateFrame("Button", nil, parent)
        b:SetPoint("TOPLEFT", x, -y); b:SetSize(w, h)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", onClick)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.9, 0.6, 0.08)
        if tip then
            b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(tip, 1, 1, 1, true); GameTooltip:Show() end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end
    local function nameHot(parent, name, x, y, w, h)
        return hot(parent, x, y, w, h, function(_, mb)
            if mb == "RightButton" then if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. name .. " ") end
            elseif IsShiftKeyDown() then N:TipAbout(name)
            else openMember(name) end
        end, name .. "\nClick: open card  \194\183  Right-click: whisper  \194\183  Shift-click: a tip about them")
    end

    ------------------------------------------------------------------
    -- The Outlaw look for the Tip Line (the Tip Line mockup, Dec 2026): the goblin reporter with his speech bubble,
    -- the Send a Tip panel (About, a Beat drop-down, Send anonymously, a box for up to 600 characters with its count,
    -- the big Send button) and Recent Tips as a table (When, From, Beat, About, Status, Actions). Laid out in the
    -- mockup's own pixels (1672 wide) and scaled to the page; the art is cut from the mockup (Media/tl_*).
    ------------------------------------------------------------------
    local function tipsArt(top, W)
        local s = W / 1672
        local function Q(v) return math.floor(v * s + 0.5) end
        local function F(v) return math.max(10, math.floor(v * s + 0.5)) end
        local team = N:IsTeam()
        local mine = {}
        for _, t in ipairs(N:Tips()) do
            if team or N.SameName(t.from, me()) then mine[#mine + 1] = t end
        end
        local nRows = math.max(1, math.min(#mine, ui.allTips and 30 or 5))
        local TY = 447
        local total = TY + 101 + nRows * 35.5 + 31

        local pg = CreateFrame("Frame", nil, child)
        pg:SetPoint("TOPLEFT", 8, -top); pg:SetSize(W, Q(total))

        -- The goblin and his bubble; the panel sits over his right edge as in the mockup.
        local gob = TX(pg, "tl_goblin", 0, 0, Q(488), Q(440), 0, 1, 0, 462 / 512)
        gob:SetDrawLayer("BACKGROUND", 1)

        -- Beside the bubble: what the Tip Line is, and its numbers.
        do
            local nOpen, nUsed = 0, 0
            for _, t in ipairs(mine) do
                if t.st == "open" then nOpen = nOpen + 1 elseif t.st == "used" then nUsed = nUsed + 1 end
            end
            PT(pg, "The Tip Line", Q(530), Q(16), Q(1100), F(40), { 0.98, 0.80, 0.40 }, "serifBold", nil, true)
            PT(pg, "Scoops, shoutouts and stories for The Outlaw Gazette. The team reads every tip.", Q(532), Q(70), Q(1100), F(20), IVORY, "italic", nil, true)
            local line = team and string.format("%d waiting  \194\183  %d made into stories  \194\183  %d tips in all", nOpen, nUsed, #mine)
                or string.format("You've sent %d tip%s  \194\183  %d made it into the Gazette", #mine, #mine == 1 and "" or "s", nUsed)
            PT(pg, line, Q(532), Q(102), Q(1100), F(18), SOFT, "serif", nil, true)
        end

        ---------------- Send a Tip ----------------
        local PXo, PYo = 345, 144
        local function PX(v) return Q(PXo + v) end
        local function PY(v) return Q(PYo + v) end
        local panelTx = TX(pg, "tl_send", PX(0), PY(0), Q(1310), Q(296))
        panelTx:SetDrawLayer("BACKGROUND", 3)

        -- About
        if ui.about then
            PT(pg, "About: " .. colored(ui.about), PX(122), PY(68), Q(520), F(19), CREAM, "serif", nil, true):SetWordWrap(false)
            local clr = hot(pg, PX(640), PY(64), Q(40), Q(26), function() ui.about = nil; refresh() end, "Clear: a tip about nobody in particular")
            local xs = PT(clr, "\195\151", 0, 0, Q(40), F(22), GOLD, "serifBold", "CENTER", true)
            xs:ClearAllPoints(); xs:SetPoint("CENTER")
        else
            PT(pg, "Optional \226\128\147 right-click a name in the Ledger to tip about them", PX(122), PY(68), Q(560), F(19), SOFT, "italic", nil, true):SetWordWrap(false)
            hot(pg, PX(107), PY(61), Q(578), Q(32), function() end,
                "A tip about someone: right-click their name in the Ledger (or Shift-click it in the Gazette) and choose to send a tip about them.")
        end

        -- Beat: a drop-down
        local beatText = (ui.tipBeat and N.BEAT_TEXT[ui.tipBeat]) or "Any"
        local bt = PT(pg, beatText, PX(105), PY(115), Q(163), F(19), CREAM, "serif", "CENTER", true)
        bt:SetWordWrap(false)
        hot(pg, PX(105), PY(108), Q(193), Q(31), function() ui.beatMenu = not ui.beatMenu or nil; refresh() end,
            "Which part of the Gazette it is for. The reporter who covers that beat sees it first.")

        -- Send anonymously
        if ui.anon then TX(pg, "tl_check", PX(329), PY(113), Q(22), Q(22)) end
        hot(pg, PX(325), PY(108), Q(200), Q(31), function() ui.anon = not ui.anon or nil; refresh() end,
            "The team sees \"Anonymous\". Officers can still see who sent it. An anonymous tip earns no Notoriety credit.")

        -- The tip
        local ed = CreateFrame("EditBox", nil, pg)
        ed:SetMultiLine(true); ed:SetAutoFocus(false); ed:SetMaxLetters(N.TIP_MAX)
        ed:SetPoint("TOPLEFT", PX(38), -PY(162)); ed:SetSize(Q(975), Q(70))
        if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(ed, F(19), "", "serif") end
        ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
        ed:SetText(ui.drafts.tip or "")
        local ph = PT(pg, "Tell us what happened... (up to " .. N.TIP_MAX .. " characters)", PX(38), PY(162), Q(900), F(19), SOFT, "italic", nil, true)
        local cnt = PT(pg, "", PX(700), PY(229), Q(312), F(19), IVORY, "serif", "RIGHT", true)
        local function upd()
            local t = ed:GetText() or ""
            ph:SetShown(t == "")
            cnt:SetText(string.format("%d / %d", #t, N.TIP_MAX))
        end
        ed:SetScript("OnTextChanged", function(self) ui.drafts.tip = self:GetText(); upd() end)
        ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        upd()
        local focus = CreateFrame("Button", nil, pg)
        focus:SetPoint("TOPLEFT", PX(24), -PY(153)); focus:SetSize(Q(1004), Q(100))
        focus:SetFrameLevel(math.max(0, ed:GetFrameLevel() - 1))
        focus:SetScript("OnClick", function() ed:SetFocus() end)

        -- Send
        local sendB = hot(pg, PX(1050), PY(113), Q(235), Q(87), function()
            local ok, why = N:SendTip(ed:GetText(), ui.tipBeat, ui.anon, ui.about)
            if not ok then GuildOS:Print(why) else ui.drafts.tip = ""; ui.about = nil; GuildOS:Print("Tip sent to the Newsroom. Thank you!") end
            ed:ClearFocus(); refresh()
        end)
        local glow = sendB:CreateTexture(nil, "HIGHLIGHT"); glow:SetAllPoints(); glow:SetTexture(WHITE); glow:SetBlendMode("ADD"); glow:SetVertexColor(1, 0.85, 0.5, 0.18)

        -- The Beat drop-down's list, over everything under it.
        if ui.beatMenu then
            local list = { { key = nil, text = "Any" } }
            for _, b in ipairs(N.BEATS) do list[#list + 1] = b end
            local rowH = Q(30)
            local menu = CreateFrame("Frame", nil, pg, "BackdropTemplate")
            menu:SetFrameLevel(pg:GetFrameLevel() + 20)
            menu:SetPoint("TOPLEFT", PX(105), -PY(141)); menu:SetSize(Q(230), rowH * #list + Q(8))
            menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            menu:SetBackdropColor(0.04, 0.03, 0.02, 0.97); menu:SetBackdropBorderColor(0.85, 0.66, 0.30, 0.9)
            for i, b in ipairs(list) do
                local on = (ui.tipBeat == b.key)
                local r = hot(menu, Q(4), Q(4) + (i - 1) * rowH, Q(222), rowH, function() ui.tipBeat = b.key; ui.beatMenu = nil; refresh() end)
                PT(r, b.text, Q(10), Q(5), Q(200), F(18), on and { 0.98, 0.80, 0.40 } or CREAM, on and "serifBold" or "serif", nil, true)
            end
        end

        ---------------- Recent Tips ----------------
        TX(pg, "tl_tips_top", Q(15), Q(TY), Q(1642), Q(101)):SetDrawLayer("BACKGROUND", 2)
        hot(pg, Q(1489), Q(TY + 17), Q(141), Q(33), function() ui.allTips = not ui.allTips or nil; refresh() end,
            ui.allTips and "Showing every tip (up to 30). Click to show the 5 newest." or "Show every tip (up to 30), not just the 5 newest.")
        local STATUS = {
            open = { "tl_pill_wait", 116, 29, 0, 1 },
            used = { "tl_pill_made", 143, 30, 0, 1 },
            dismissed = { "tl_pill_dism", 119, 29, 0, 1 },
        }
        local function short40(t)
            t = tostring(t or ""):gsub("%s+", " ")
            if #t > 34 then t = t:sub(1, 32):gsub("%s+%S*$", "") .. "\226\128\166" end
            return t
        end
        for i = 1, nRows do
            local ry = TY + 101 + (i - 1) * 35.5
            local odd = (i % 2) == 1
            TX(pg, "tl_tips_rows", Q(15), Q(ry), Q(1642), Q(35.5) + 1, 0, 1, odd and 0 or 0.5, odd and 0.5 or 1):SetDrawLayer("BACKGROUND", 2)
            local t = mine[i]
            if not t then
                PT(pg, team and "No tips yet. When members send them, they land here." or "You have not sent a tip yet. Write one above!",
                    Q(52), Q(ry + 7), Q(1200), F(19), SOFT, "italic", nil, true)
            else
                local col = t.st == "open" and IVORY or SOFT
                local function cell(txt, x, w, c) PT(pg, txt, Q(x), Q(ry + 7), Q(w), F(19), c or col, "serif", nil, true):SetWordWrap(false) end
                cell(date("%b %d, %H:%M", t.at or 0), 52, 185)
                cell(colored(N:TipFrom(t)), 244, 250)
                cell(t.beat and N.BEAT_TEXT[t.beat] or "Any", 504, 225)
                cell(t.about and colored(t.about) or short40(t.text), 737, 370)
                local st = STATUS[t.st] or STATUS.open
                TX(pg, st[1], Q(1120), Q(ry + 3), Q(st[2]), Q(st[3]))
                -- The whole tip on hover, over the row's text.
                local rowHot = CreateFrame("Frame", nil, pg)
                rowHot:SetPoint("TOPLEFT", Q(45), -Q(ry)); rowHot:SetSize(Q(1060), Q(35))
                rowHot:EnableMouse(true)
                rowHot:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:AddLine(N:TipFrom(t) .. (t.about and ("  \194\183  about " .. t.about) or ""), 1, 0.82, 0.4)
                    GameTooltip:AddLine(t.text, 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                rowHot:SetScript("OnLeave", function() GameTooltip:Hide() end)
                local function artBtn(tex, x, w, h, onClick, tipText)
                    local b = hot(pg, Q(x), Q(ry + 1), Q(w), Q(h), onClick, tipText)
                    local bg = b:CreateTexture(nil, "ARTWORK"); bg:SetAllPoints(); bg:SetTexture(MEDIA .. tex)
                    return b
                end
                if team and t.st == "open" then
                    artBtn("tl_btn_make", 1377, 119, 34, function()
                        local ok, why = N:SaveStory({ title = t.text:sub(1, N.TITLE_MAX), body = t.text, beat = t.beat or "world", st = "idea",
                            tipFrom = (not t.anon) and t.from or nil })
                        if ok then N:SetTip(t.id, "used") elseif why then GuildOS:Print(why) end
                        refresh()
                    end, "Make it a story idea on the Story Desk, with the tip as its first draft" .. ((not t.anon) and " and the tipper's credit." or "."))
                    artBtn("tl_btn_dism", 1502, 108, 34, function() N:SetTip(t.id, "dismissed"); refresh() end, "Not this time.")
                else
                    artBtn("tl_btn_view", 1450, 87, 30, function()
                        local E = GuildOS.EKO
                        if E and E.TextPopup then
                            E:TextPopup("Tip from " .. N:TipFrom(t), date("%b %d, %H:%M", t.at or 0) .. (t.about and ("  \194\183  about " .. t.about) or ""), t.text, function() end)
                        end
                    end, "Read the whole tip.")
                end
            end
        end
        TX(pg, "tl_tips_bot", Q(15), Q(TY + 101 + nRows * 35.5), Q(1642), Q(31)):SetDrawLayer("BACKGROUND", 2)
        return top + Q(total) + 8
    end

    ------------------------------------------------------------------
    -- The Outlaw look for Classifieds (the Classifieds mockup, Dec 2026): Post a Classified Ad (Kind chips with
    -- their icons, Your Ad with its count, Post, and the Marketplace and Crafts buttons) over Current Classifieds as
    -- a table (Kind, Ad, Posted by, Posted, Whisper / Remove). In the mockup's pixels (1672 wide), scaled to the page.
    ------------------------------------------------------------------
    local KIND_ICON = { wts = "cl_ic_wts", wtb = "cl_ic_wtb", lfc = "cl_ic_lfc", lfg = "cl_ic_lfg" }
    local KIND_TAG = { wts = { "cl_tag_wts", 91, 27 }, wtb = { "cl_tag_wtb", 91, 28 }, lfc = { "cl_tag_lfc", 129, 29 }, lfg = { "cl_tag_lfg", 129, 28 } }
    local function adsArt(top, W)
        local s = W / 1672
        local function Q(v) return math.floor(v * s + 0.5) end
        local function F(v) return math.max(10, math.floor(v * s + 0.5)) end
        local Y0 = 356   -- the mockup's y of the panel's top
        local function YY(v) return Q(v - Y0) end
        local list = N:Ads()
        local nRows = math.max(1, math.min(#list, 30))
        local TY = 229
        local total = TY + 92 + nRows * 37.5 + 18

        local pg = CreateFrame("Frame", nil, child)
        pg:SetPoint("TOPLEFT", 8, -top); pg:SetSize(W, Q(total))

        ---------------- Post a Classified Ad ----------------
        TX(pg, "cl_post", Q(24), 0, Q(1628), Q(224)):SetDrawLayer("BACKGROUND", 2)
        local DARK, LIGHT = { 0.18, 0.11, 0.05 }, { 0.95, 0.86, 0.66 }
        local CH = { { "wts", 102, 218, "WTS" }, { "wtb", 223, 335, "WTB" }, { "lfc", 340, 476, "LF crafter" }, { "lfg", 481, 614, "LF group" } }
        for _, c in ipairs(CH) do
            local on = (ui.adKind or "wts") == c[1]
            local x0, x1 = c[2], c[3]
            TX(pg, on and "cl_chip_on" or "cl_chip_off", Q(x0), YY(425), Q(x1 - x0), Q(35)):SetDrawLayer("BACKGROUND", 4)
            local ic = TX(pg, KIND_ICON[c[1]], Q(x0 + 12), YY(431), Q(23), Q(23))
            local col = on and DARK or LIGHT
            ic:SetVertexColor(col[1], col[2], col[3])
            local lbl = PT(pg, c[4], Q(x0 + 40), YY(433), Q(x1 - x0 - 44), F(18), col, "serifBold", nil, not on)
            lbl:SetWordWrap(false)
            hot(pg, Q(x0), YY(425), Q(x1 - x0), Q(35), function() ui.adKind = c[1]; refresh() end)
        end

        PT(pg, "(max " .. N.AD_MAX .. " characters)", Q(720), YY(386), Q(300), F(19), CREAM, "italic", nil, true)
        local cnt = PT(pg, "", Q(1150), YY(386), Q(306), F(18), SOFT, "serif", "RIGHT", true)
        local ed = CreateFrame("EditBox", nil, pg)
        ed:SetAutoFocus(false); ed:SetMaxLetters(N.AD_MAX)
        ed:SetPoint("TOPLEFT", Q(656), -YY(420)); ed:SetSize(Q(790), Q(46))
        if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(ed, F(20), "", "serif") end
        ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
        ed:SetText(ui.drafts.ad or "")
        local ph = PT(pg, "Enter your ad here...", Q(656), YY(432), Q(700), F(20), SOFT, "italic", nil, true)
        local function upd()
            local t = ed:GetText() or ""
            ph:SetShown(t == "")
            cnt:SetText(string.format("%d / %d", #t, N.AD_MAX))
        end
        local function post()
            local ok, why = N:PostAd(ui.adKind or "wts", ed:GetText())
            if not ok then GuildOS:Print(why) else ui.drafts.ad = ""; GuildOS:Print("Ad posted. It runs " .. N.AD_DAYS .. " days and goes in the next Gazette.") end
            ed:ClearFocus(); refresh()
        end
        ed:SetScript("OnTextChanged", function(self) ui.drafts.ad = self:GetText(); upd() end)
        ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        ed:SetScript("OnEnterPressed", post)
        upd()
        local pb = hot(pg, Q(1475), YY(420), Q(150), Q(46), post)
        local pgl = pb:CreateTexture(nil, "HIGHLIGHT"); pgl:SetAllPoints(); pgl:SetTexture(WHITE); pgl:SetBlendMode("ADD"); pgl:SetVertexColor(1, 0.85, 0.5, 0.15)
        hot(pg, Q(40), YY(527), Q(288), Q(41), function() if GuildOS.UI.OpenWindow then GuildOS.UI:OpenWindow("market") end end, "The Marketplace: the guild's full listings and requests.")
        hot(pg, Q(344), YY(527), Q(242), Q(41), function() if GuildOS.UI.OpenWindow then GuildOS.UI:OpenWindow("recipes") end end, "Crafts: who in the guild can make what.")

        ---------------- Current Classifieds ----------------
        TX(pg, "cl_list_top", Q(24), Q(TY), Q(1628), Q(92)):SetDrawLayer("BACKGROUND", 2)
        PT(pg, string.format("%d active ad%s", #list, #list == 1 and "" or "s"), Q(1458), Q(TY + 12), Q(175), F(22), { 0.98, 0.80, 0.40 }, "serif", nil, true):SetWordWrap(false)
        for i = 1, nRows do
            local ry = TY + 92 + (i - 1) * 37.5
            local odd = (i % 2) == 1
            TX(pg, "cl_list_rows", Q(24), Q(ry), Q(1628), Q(37.5) + 1, 0, 1, odd and 0 or 0.5, odd and 0.5 or 1):SetDrawLayer("BACKGROUND", 2)
            local a = list[i]
            if not a then
                PT(pg, "No ads this week. Post the first one above!", Q(57), Q(ry + 8), Q(1200), F(20), SOFT, "italic", nil, true)
            else
                local tag = KIND_TAG[a.kind] or KIND_TAG.wts
                TX(pg, tag[1], Q(55), Q(ry + 5), Q(tag[2]), Q(tag[3]))
                local function cell(txt, x, w, c) PT(pg, txt, Q(x), Q(ry + 8), Q(w), F(21), c or IVORY, "serif", nil, true):SetWordWrap(false) end
                local adShort = a.text:gsub("%s+", " ")
                if #adShort > 62 then adShort = adShort:sub(1, 60):gsub("%s+%S*$", "") .. "\226\128\166" end
                cell(adShort, 213, 670)
                cell(colored(a.from), 899, 260)
                cell(ago(a.at), 1172, 210)
                local rowHot = CreateFrame("Frame", nil, pg)
                rowHot:SetPoint("TOPLEFT", Q(45), -Q(ry)); rowHot:SetSize(Q(1340), Q(37))
                rowHot:EnableMouse(true)
                rowHot:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:AddLine("[" .. (N.AD_TEXT[a.kind] or "AD") .. "] " .. tostring(a.from) .. "  \194\183  " .. ago(a.at), 1, 0.82, 0.4)
                    GameTooltip:AddLine(a.text, 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                rowHot:SetScript("OnLeave", function() GameTooltip:Hide() end)
                local mineAd = N.SameName(a.from, me())
                local function artBtn(tex, x, w, onClick, tipText)
                    local b = hot(pg, Q(x), Q(ry + 4), Q(w), Q(30), onClick, tipText)
                    local bg = b:CreateTexture(nil, "ARTWORK"); bg:SetAllPoints(); bg:SetTexture(MEDIA .. tex)
                end
                if not mineAd then
                    artBtn("cl_btn_whisper", 1398, 98, function() if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. a.from .. " ") end end, "Whisper " .. tostring(a.from))
                end
                if mineAd or N:IsEditor() then
                    artBtn("cl_btn_remove", 1520, 97, function() N:RemoveAd(a.id); refresh() end, mineAd and "Take your ad down." or "Take this ad down (editor).")
                end
            end
        end
        TX(pg, "cl_list_bot", Q(24), Q(TY + 92 + nRows * 37.5), Q(1628), Q(18)):SetDrawLayer("BACKGROUND", 2)
        return top + Q(total) + 8
    end

    ------------------------------------------------------------------
    -- The Outlaw look for Short Story of the Week (the mockup, Dec 2026): This Week's Theme on parchment with its
    -- line, Set a Custom Theme for officers (others see how it works), Your Entry with a title and the story itself
    -- typed right there with their counts, and Entries as a table (#, Title, Author, Submitted, Status, Pick Winner /
    -- Decline). Members see their own entry in it; the Editor and officers see them all.
    ------------------------------------------------------------------
    local function shortArt(top, W)
        local s = W / 1672
        local function Q(v) return math.floor(v * s + 0.5) end
        local function F(v) return math.max(10, math.floor(v * s + 0.5)) end
        local function C(x, w) return Q(x - w / 2) end
        local week = N.WeekKey()
        local theme, custom, trec = N:ThemeFor(week)
        local editor = N:IsEditor()
        local mine = N:MyShort()
        local won = N:WinnerShort()
        local list = {}
        if editor then list = N:Shorts(week) elseif mine then list = { mine } end
        local nRows = math.max(1, math.min(#list, 20))
        local EY = 389
        local total = EY + 100 + nRows * 36 + 13
        local pg = CreateFrame("Frame", nil, child)
        pg:SetPoint("TOPLEFT", 8, -top); pg:SetSize(W, Q(total))
        local INKC = { 0.20, 0.11, 0.04 }

        ---------------- This Week's Theme ----------------
        TX(pg, editor and "ss_theme" or "ss_theme_plain", Q(18), 0, Q(1635), Q(152)):SetDrawLayer("BACKGROUND", 2)
        PT(pg, "\226\128\156" .. theme .. "\226\128\157", Q(40), Q(44), Q(640), F(31), INKC, "serifBold", "CENTER"):SetWordWrap(false)
        local bl = PT(pg, N:ThemeBlurb(theme), Q(50), Q(86), Q(620), F(21), INKC, "italic", "CENTER")
        bl:SetWordWrap(true)
        if editor then
            local ed = CreateFrame("EditBox", nil, pg)
            ed:SetAutoFocus(false); ed:SetMaxLetters(80)
            ed:SetPoint("TOPLEFT", Q(737), -Q(66)); ed:SetSize(Q(520), Q(30))
            if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(ed, F(21), "", "serifBold") end
            ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
            ed:SetText(ui.drafts.theme and ui.drafts.theme ~= "" and ui.drafts.theme or theme)
            ed:SetScript("OnTextChanged", function(self, user) if user then ui.drafts.theme = self:GetText() end end)
            ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            local function setT()
                local ok, why = N:SetTheme(ed:GetText())
                if not ok and why then GuildOS:Print(why) else ui.drafts.theme = nil; GuildOS:Print("This week's theme is set.") end
                ed:ClearFocus(); C_Timer.After(0.2, refresh)
            end
            ed:SetScript("OnEnterPressed", setT)
            hot(pg, Q(1278), Q(62), Q(149), Q(38), setT, custom and ("Set by " .. tostring(trec and trec.by or "an officer") .. ". Type a new one to change it.") or "The theme shown is a suggestion until an officer sets one. It changes each week.")
        else
            PT(pg, "How it works", Q(722), Q(26), Q(600), F(23), INKC, "serifBold")
            PT(pg, "Anyone may enter: write your story below. The Editor picks one winner each week.", Q(722), Q(62), Q(700), F(19), INKC, "italic"):SetWordWrap(true)
            PT(pg, "The winner is printed in the Gazette and earns +3 Notoriety and a raffle entry.", Q(722), Q(100), Q(700), F(19), INKC, "italic"):SetWordWrap(true)
        end

        ---------------- Your Entry ----------------
        local YE = 157
        TX(pg, "ss_entry", Q(18), Q(YE), Q(1635), Q(225)):SetDrawLayer("BACKGROUND", 2)
        local locked = (mine and mine.st ~= "entry") or (won and not (mine and mine.st == "chosen") and true) or false
        local tEd, bEd
        if locked then
            local msg
            if mine and mine.st == "chosen" then msg = "|cff7fd28aYour story \226\128\156" .. mine.title .. "\226\128\157 won this week!|r It goes in the Gazette."
            elseif mine and mine.st == "declined" then msg = "Your story \226\128\156" .. mine.title .. "\226\128\157 was not picked this week. Try again next week!"
            else msg = "This week's winner is chosen. A new theme starts next week." end
            PT(pg, msg, Q(48), Q(290), Q(1330), F(21), IVORY, "italic", nil, true):SetWordWrap(true)
            if mine then PT(pg, mine.title, Q(158), Q(235), Q(1120), F(19), CREAM, "serif", nil, true):SetWordWrap(false) end
        else
            if mine and (ui.drafts.stTitle or "") == "" and (ui.drafts.stBody or "") == "" then ui.drafts.stTitle, ui.drafts.stBody = mine.title, mine.body end
            tEd = CreateFrame("EditBox", nil, pg)
            tEd:SetAutoFocus(false); tEd:SetMaxLetters(N.SHORT_TITLE)
            tEd:SetPoint("TOPLEFT", Q(160), -Q(234)); tEd:SetSize(Q(1115), Q(26))
            if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(tEd, F(19), "", "serif") end
            tEd:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); tEd:SetText(ui.drafts.stTitle or "")
            local tph = PT(pg, "Enter your story title (up to " .. N.SHORT_TITLE .. " characters)...", Q(160), Q(237), Q(900), F(19), SOFT, "italic", nil, true)
            local tcnt = PT(pg, "", Q(1300), Q(233), Q(110), F(22), IVORY, "serif", "RIGHT", true)
            bEd = CreateFrame("EditBox", nil, pg)
            bEd:SetMultiLine(true); bEd:SetAutoFocus(false); bEd:SetMaxLetters(N.SHORT_MAX)
            bEd:SetPoint("TOPLEFT", Q(48), -Q(282)); bEd:SetSize(Q(1345), Q(56))
            if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(bEd, F(19), "", "serif") end
            bEd:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); bEd:SetText(ui.drafts.stBody or "")
            local bph = PT(pg, "Write your story here... (up to " .. N.SHORT_MAX .. " characters)", Q(48), Q(284), Q(900), F(21), SOFT, "italic", nil, true)
            local bcnt = PT(pg, "", Q(1290), Q(340), Q(102), F(21), IVORY, "serif", "RIGHT", true)
            local function upd()
                local t1, t2 = tEd:GetText() or "", bEd:GetText() or ""
                tph:SetShown(t1 == ""); bph:SetShown(t2 == "")
                tcnt:SetText(#t1 .. " / " .. N.SHORT_TITLE); bcnt:SetText(#t2 .. " / " .. N.SHORT_MAX)
            end
            tEd:SetScript("OnTextChanged", function(self) ui.drafts.stTitle = self:GetText(); upd() end)
            bEd:SetScript("OnTextChanged", function(self) ui.drafts.stBody = self:GetText(); upd() end)
            tEd:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            bEd:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            tEd:SetScript("OnTabPressed", function() bEd:SetFocus() end)
            upd()
            local focus = CreateFrame("Button", nil, pg)
            focus:SetPoint("TOPLEFT", Q(36), -Q(273)); focus:SetSize(Q(1371), Q(91))
            focus:SetFrameLevel(math.max(0, bEd:GetFrameLevel() - 1))
            focus:SetScript("OnClick", function() bEd:SetFocus() end)
        end
        local sb = hot(pg, Q(1428), Q(258), Q(210), Q(54), function()
            if locked then GuildOS:Print("Entries are closed for this week.") return end
            local ok, why = N:SubmitShort(tEd:GetText(), bEd:GetText())
            if not ok and why then GuildOS:Print(why) else GuildOS:Print("Your short story was " .. tostring(why) .. ". Good luck!") end
            tEd:ClearFocus(); bEd:ClearFocus(); refresh()
        end, mine and mine.st == "entry" and "You've sent one. Sending again updates it, until the Editor reviews it." or nil)
        local sg = sb:CreateTexture(nil, "HIGHLIGHT"); sg:SetAllPoints(); sg:SetTexture(WHITE); sg:SetBlendMode("ADD"); sg:SetVertexColor(1, 0.85, 0.5, 0.15)
        PT(pg, "One entry per person per week. You can rewrite your entry before it's reviewed.", Q(1450), Q(318), Q(195), F(14), IVORY, "italic", nil, true):SetWordWrap(true)

        ---------------- Entries ----------------
        TX(pg, "ss_list_top", Q(18), Q(EY), Q(1635), Q(100)):SetDrawLayer("BACKGROUND", 2)
        for i = 1, nRows do
            local ry = EY + 100 + (i - 1) * 36
            local odd = (i % 2) == 1
            TX(pg, "ss_list_rows", Q(18), Q(ry), Q(1635), Q(36) + 1, 0, 1, odd and 0 or 0.5, odd and 0.5 or 1):SetDrawLayer("BACKGROUND", 2)
            local r = list[i]
            if not r then
                PT(pg, editor and "No entries yet this week." or "Your entry shows here once you send it. Only the Editor and officers see the others.", Q(117), Q(ry + 8), Q(1300), F(20), SOFT, "italic", nil, true)
            else
                local col = r.st == "declined" and SOFT or IVORY
                PT(pg, tostring(i), C(62, 40), Q(ry + 8), Q(40), F(20), col, "serif", "CENTER", true)
                local tt = PT(pg, r.title, Q(117), Q(ry + 8), Q(330), F(21), col, "serifBold", nil, true); tt:SetWordWrap(false)
                PT(pg, colored(r.from), C(546, 240), Q(ry + 8), Q(240), F(21), col, "serif", "CENTER", true):SetWordWrap(false)
                PT(pg, date("%b %d, %H:%M", r.at or 0), C(815, 200), Q(ry + 8), Q(200), F(20), col, "serif", "CENTER", true)
                local pill = TX(pg, "ss_pill", Q(992), Q(ry + 5), Q(135), Q(27))
                local pt, pc = "Pending Review", { 0.96, 0.88, 0.66 }
                if r.st == "chosen" then pt, pc = "Winner", { 0.55, 0.92, 0.45 } elseif r.st == "declined" then pt, pc = "Declined", { 0.95, 0.55, 0.45 } end
                PT(pg, pt, Q(992), Q(ry + 10), Q(135), F(16), pc, "serifBold", "CENTER", true)
                local rowHot = hot(pg, Q(40), Q(ry), Q(1160), Q(35), function()
                    if GuildOS.ShowExportPopup then GuildOS:ShowExportPopup(r.title .. " (by " .. tostring(r.from) .. ")", r.body) end
                end)
                rowHot:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:AddLine("\226\128\156" .. r.title .. "\226\128\157 by " .. tostring(r.from), 1, 0.82, 0.4)
                    GameTooltip:AddLine(r.body, 1, 1, 1, true)
                    GameTooltip:AddLine("Click to read it in full.", 0.6, 0.6, 0.6)
                    GameTooltip:Show()
                end)
                rowHot:SetScript("OnLeave", function() GameTooltip:Hide() end)
                if editor then
                    local function artBtn(tex, x, w, onClick, tipText)
                        local b = hot(pg, Q(x), Q(ry + 4), Q(w), Q(28), onClick, tipText)
                        local bg = b:CreateTexture(nil, "ARTWORK"); bg:SetAllPoints(); bg:SetTexture(MEDIA .. tex)
                    end
                    if r.st ~= "chosen" then artBtn("ss_btn_pick", 1275, 150, function() N:ReviewShort(r.id, "chosen"); refresh() end, "Make it this week's winner: printed in the Gazette, +3 Notoriety and a raffle entry for " .. tostring(r.from) .. ".") end
                    if r.st ~= "declined" then artBtn("ss_btn_decline", 1433, 148, function() N:ReviewShort(r.id, "declined"); refresh() end, "Not this week.") end
                end
            end
        end
        TX(pg, "ss_list_bot", Q(18), Q(EY + 100 + nRows * 36), Q(1635), Q(13)):SetDrawLayer("BACKGROUND", 2)
        return top + Q(total) + 8
    end

    ------------------------------------------------------------------
    -- The Outlaw look for Team (the Team mockup, Dec 2026): The Gazette Team as a table (Name, Role with the Press
    -- Pass, Stories Filed, Stories Published, Reactions, Beats, Make Editor / Make Reporter / Remove) with Reporter
    -- of the Month on its badge; Your Beats (up to 3); Officers Only (add a Reporter or Editor, pick Reporter of the
    -- Month); Rewards and The Rules. Members not on the team get the application under it.
    ------------------------------------------------------------------
    local teamCard   -- set further down; the Team page uses it for the application
    local function teamArt(top, W)
        local s = W / 1672
        local function Q(v) return math.floor(v * s + 0.5) end
        local function F(v) return math.max(10, math.floor(v * s + 0.5)) end
        local function C(x, w) return Q(x - w / 2) end
        local officer = GuildOS:IsOfficer()
        local team = N:Team()
        local rows = {}
        for k, role in pairs(team) do rows[#rows + 1] = { name = k, role = role } end
        table.sort(rows, function(a, b) if a.role ~= b.role then return a.role == "Editor" end return a.name < b.name end)
        local E = GuildOS.EKO
        local roster = E and E.Roster and E:Roster() or {}
        local n = math.max(3, #rows)
        local botY = 130 + n * 42
        local YB = math.max(330, botY + 61 + 14)
        local total = YB + 182
        local pg = CreateFrame("Frame", nil, child)
        pg:SetPoint("TOPLEFT", 8, -top); pg:SetSize(W, Q(total))
        local function L(tx) tx:SetDrawLayer("BACKGROUND", 2) return tx end

        ---------------- The Gazette Team ----------------
        L(TX(pg, "tm_top", Q(20), 0, Q(1369), Q(130)))
        for i = 1, n do
            local odd = (i % 2) == 1
            L(TX(pg, "tm_rows", Q(20), Q(130 + (i - 1) * 42), Q(1369), Q(42) + 1, 0, 1, odd and 0 or 0.5, odd and 0.5 or 1))
        end
        L(TX(pg, "tm_bot", Q(20), Q(botY), Q(1369), Q(61)))
        local rotm, picked = N:ReporterOfMonth()
        PT(pg, rotm and colored(rotm) or "Not named yet", Q(1199), Q(32), Q(125), F(20), { 0.98, 0.80, 0.40 }, "serifBold", nil, true):SetWordWrap(false)
        hot(pg, Q(955), Q(18), Q(417), Q(50), function() end, rotm and (picked and "Picked by the officers for this month." or "Most stories published this month (reactions break a tie).")
            or "Named when a story is published this month, or when an officer picks one.")
        if #rows == 0 then
            PT(pg, "No team yet. " .. (officer and "Add the Editor and Reporters below." or "An officer names the Editor and Reporters."), Q(42), Q(142), Q(1000), F(20), SOFT, "italic", nil, true)
        end
        for i, r in ipairs(rows) do
            local ry = 130 + (i - 1) * 42
            local disp = r.name
            for rn in pairs(roster) do if N.SameName(rn, r.name) then disp = rn end end
            local st = N:StatsOf(disp)
            nameHot(pg, disp, Q(36), Q(ry + 4), Q(205), Q(34))
            PT(pg, colored(disp), Q(42), Q(ry + 11), Q(200), F(21), IVORY, "serif", nil, true):SetWordWrap(false)
            TX(pg, "tm_press", Q(255), Q(ry + 6), Q(26), Q(28))
            PT(pg, r.role, Q(291), Q(ry + 11), Q(150), F(r.role:len() > 10 and 17 or 21), r.role == "Editor" and { 0.98, 0.85, 0.55 } or IVORY, "serif", nil, true):SetWordWrap(false)
            PT(pg, tostring(st.filed), C(466, 100), Q(ry + 11), Q(100), F(21), IVORY, "serif", "CENTER", true)
            PT(pg, tostring(st.published), C(628, 100), Q(ry + 11), Q(100), F(21), IVORY, "serif", "CENTER", true)
            PT(pg, tostring(st.reacts), C(781, 100), Q(ry + 11), Q(100), F(21), IVORY, "serif", "CENTER", true)
            local beats = N:BeatsOf(disp)
            PT(pg, beats ~= "" and N.ListBeats(beats) or "|cff8f8a7eno beats yet|r", Q(866), Q(ry + 12), Q(240), F(19), IVORY, "serif", nil, true):SetWordWrap(false)
            if officer then
                local function artBtn(tex, x, w, onClick, tipText)
                    local b = hot(pg, Q(x), Q(ry + 5), Q(w), Q(32), onClick, tipText)
                    local bg = b:CreateTexture(nil, "ARTWORK"); bg:SetAllPoints(); bg:SetTexture(MEDIA .. tex)
                end
                if r.role == "Editor" then
                    artBtn("tm_btn_rep", 1115, 136, function() N:SetRole(disp, "Reporter"); C_Timer.After(0.3, refresh) end, "Make " .. disp .. " a Reporter.")
                else
                    artBtn("tm_btn_ed", 1115, 136, function() N:SetRole(disp, "Editor"); C_Timer.After(0.3, refresh) end, "Make " .. disp .. " an Editor: approves, lays out and publishes the issue.")
                end
                artBtn("tm_btn_rm", 1261, 94, function() N:SetRole(disp, nil); C_Timer.After(0.3, refresh) end, "Take " .. disp .. " off the team.")
            end
        end
        PT(pg, string.format("Total: %d Member%s", #rows, #rows == 1 and "" or "s"), Q(38), Q(botY + 18), Q(400), F(21), { 0.96, 0.88, 0.68 }, "serif", nil, true)

        ---------------- Your Beats ----------------
        L(TX(pg, "tm_beats", Q(1395), 0, Q(258), Q(317)))
        local mineB = {}
        for k in N:BeatsOf(me()):gmatch("[^,]+") do mineB[k] = true end
        local onTeam = N:IsTeam()
        local count = 0
        for _ in pairs(mineB) do count = count + 1 end
        for k, b in ipairs(N.TEAM_BEATS or N.BEATS) do
            local cy = ({ 111, 142, 173, 204, 234, 264 })[k] or (111 + (k - 1) * 31)
            local on = mineB[b.key] and true or false
            TX(pg, on and "tm_box_on" or "tm_box_off", Q(1408), Q(cy - 11), Q(22), Q(22))
            PT(pg, b.text, Q(1437), Q(cy - 11), Q(205), F(19), on and { 0.98, 0.86, 0.55 } or IVORY, "serif", nil, true):SetWordWrap(false)
            hot(pg, Q(1402), Q(cy - 14), Q(245), Q(28), function()
                if not onTeam then GuildOS:Print("Join the Gazette team to pick beats.") return end
                if not on and count >= 3 then GuildOS:Print("Pick up to 3 beats. Untick one first.") return end
                mineB[b.key] = not on or nil
                local l = {}
                for _, bb in ipairs(N.TEAM_BEATS or N.BEATS) do if mineB[bb.key] then l[#l + 1] = bb.key end end
                N:SetBeats(table.concat(l, ",")); refresh()
            end, onTeam and "Tips and story starters for your beats come to you first." or "For Gazette team members.")
        end

        ---------------- Officers Only, or the member's box ----------------
        if officer then
            L(TX(pg, "tm_off", Q(20), Q(YB), Q(1066), Q(182)))
            local ed = CreateFrame("EditBox", nil, pg)
            ed:SetAutoFocus(false); ed:SetMaxLetters(40)
            ed:SetPoint("TOPLEFT", Q(50), -Q(YB + 93)); ed:SetSize(Q(335), Q(32))
            if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(ed, F(20), "", "serif") end
            ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
            ed:SetText(ui.drafts.member or "")
            local ph = PT(pg, "Enter character name...", Q(52), Q(YB + 98), Q(320), F(20), SOFT, "italic", nil, true)
            ph:SetShown((ui.drafts.member or "") == "")
            ed:SetScript("OnTextChanged", function(self) ui.drafts.member = self:GetText(); ph:SetShown(self:GetText() == "") end)
            ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            local function add(role)
                local ok, why = N:SetRole(ed:GetText(), role)
                if not ok and why then GuildOS:Print(why) else ui.drafts.member = ""; GuildOS:Print(ed:GetText() .. " joins the Gazette team as " .. role .. ".") end
                ed:ClearFocus(); C_Timer.After(0.3, refresh)
            end
            hot(pg, Q(413), Q(YB + 86), Q(194), Q(34), function() add("Reporter") end, "Add them as a Reporter: writes stories and turns tips into stories.")
            hot(pg, Q(413), Q(YB + 128), Q(194), Q(33), function() add("Editor") end, "Add them as an Editor: approves, lays out and publishes the issue.")
            PT(pg, rotm and picked and rotm or "Select a member...", Q(688), Q(YB + 96), Q(200), F(20), rotm and picked and CREAM or SOFT, rotm and picked and "serif" or "italic", nil, true):SetWordWrap(false)
            hot(pg, Q(675), Q(YB + 86), Q(263), Q(37), function() ui.rotmMenu = not ui.rotmMenu or nil; refresh() end, "Pick this month's Reporter of the Month. Until you do, it goes to whoever had the most stories published.")
            hot(pg, Q(950), Q(YB + 86), Q(105), Q(35), function()
                N:PickReporterOfMonth(""); GuildOS:Print("Reporter of the Month pick cleared."); C_Timer.After(0.3, refresh)
            end, "Clear the pick: it goes back to the most stories published.")
            if ui.rotmMenu then
                local rowH = Q(30)
                local menu = CreateFrame("Frame", nil, pg, "BackdropTemplate")
                menu:SetFrameLevel(pg:GetFrameLevel() + 20)
                menu:SetPoint("TOPLEFT", Q(675), -Q(YB + 124)); menu:SetSize(Q(263), rowH * math.max(1, #rows) + Q(8))
                menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
                menu:SetBackdropColor(0.04, 0.03, 0.02, 0.97); menu:SetBackdropBorderColor(0.85, 0.66, 0.30, 0.9)
                if #rows == 0 then PT(menu, "Add Reporters first.", Q(10), Q(9), Q(240), F(18), SOFT, "italic", nil, true) end
                for i, r in ipairs(rows) do
                    local rr = hot(menu, Q(4), Q(4) + (i - 1) * rowH, Q(255), rowH, function()
                        N:PickReporterOfMonth(r.name); ui.rotmMenu = nil
                        GuildOS:Print("Reporter of the Month: " .. r.name); C_Timer.After(0.3, refresh)
                    end)
                    PT(rr, colored(r.name) .. "  |cff8f8a7e" .. r.role .. "|r", Q(10), Q(5), Q(240), F(18), CREAM, "serif", nil, true)
                end
            end
        else
            L(TX(pg, "tm_plain", Q(20), Q(YB), Q(1066), Q(182)))
            if onTeam then
                local role = team[(me() or ""):lower()] or "Reporter"
                for k, v in pairs(team) do if N.SameName(k, me()) then role = v end end
                PT(pg, "Your Press Pass", Q(42), Q(YB + 12), Q(600), F(25), { 0.98, 0.82, 0.48 }, "serifBold", nil, true)
                PT(pg, "You're on the team as " .. role .. ". Write on the Story Desk, turn tips into stories, and pick up to 3 beats on the right: tips and starters for them come to you first.",
                    Q(42), Q(YB + 60), Q(1000), F(20), IVORY, "italic", nil, true):SetWordWrap(true)
            else
                PT(pg, "Join the Gazette Team", Q(42), Q(YB + 12), Q(600), F(25), { 0.98, 0.82, 0.48 }, "serifBold", nil, true)
                local ap = N:MyApplication()
                local line = (ap and ap.st == "open") and "Your application is in. The Editor and Guild Master will be in touch."
                    or "Love writing? Report on dungeons, raids, new members and more. Apply just below: only the Editor and the Guild Master read applications."
                PT(pg, line, Q(42), Q(YB + 60), Q(1000), F(20), IVORY, "italic", nil, true):SetWordWrap(true)
            end
        end

        ---------------- Rewards and The Rules ----------------
        L(TX(pg, "tm_rewards", Q(1094), Q(YB), Q(295), Q(182)))
        L(TX(pg, "tm_rules", Q(1394), Q(YB), Q(259), Q(182)))
        PT(pg, "Ask before you quote someone.", Q(1432), Q(YB + 110), Q(215), F(16), IVORY, "italic", nil, true):SetWordWrap(false)
        local yy = top + Q(total) + 8
        yy = teamCard(yy, W, true)
        if BU then
            local okR, ry = pcall(BU.RolesCard, H, yy, W)
            if okR and ry then yy = ry else GuildOS:Print("OutlawOS Gazette roles: " .. tostring(ry)) end
        end
        return yy
    end

    local function gazettePage(W)
        local E = GuildOS.EKO
        local d = N:DB()
        local week = N.WeekKey()
        local view = ui.tab
        if (view == "desk" or view == "issue" or view == "layout") and not N:IsTeam() then view = "gazette" end
        if view == "apps" and not N:CanReviewApps() then view = "gazette" end
        ui.tab = view
        local S = W / 1404
        local function X(v) return math.floor((v - 248) * S + 0.5) end
        local function Z(v) return math.floor(v * S + 0.5) end
        local fz = function(v) return math.max(11, math.floor(v * math.min(S, 1.2) * 0.5 + 0.5)) end

        local page = CreateFrame("Frame", nil, child)
        page:SetPoint("TOPLEFT", 8, 0); page:SetSize(W, Z(260))

        -- Banner and its three buttons.
        local banner = TX(page, "gz_banner", 0, 0, W, Z(205))
        do   -- the issue's theme tints the masthead
            local th = N.Blocks and N.Blocks:Theme()
            if th and th.tint then banner:SetVertexColor(th.tint[1], th.tint[2], th.tint[3]) end
        end
        local tabsDef = { { "gazette", "Newsroom", "gzi_newsroom", 255, 448 }, { "short", "Short Story of the Week", "gzi_trophy", 452, 718 }, { "back", "Back Issues", "gzi_book", 722, 916 } }
        for _, t in ipairs(tabsDef) do
            local on = view == t[1]
            local bx, bw, by, bh = X(t[4]), Z(t[5] - t[4]), Z(270 - 115), Z(49)
            three(page, on and "gz_tab_gold" or "gz_btn_off", bx, by, bw, bh, 22, 18, 256)
            TX(page, t[3], bx + Z(16), by + Z(8), Z(32), Z(32))
            PT(page, t[2], bx + Z(56), by + Z(13), bw - Z(62), fz(32), on and { 0.16, 0.08, 0.02 } or { 0.98, 0.90, 0.70 }, "serifBold", nil, not on):SetWordWrap(false)
            hot(page, bx, by, bw, bh, function() ui.tab = t[1]; refresh() end)
        end
        -- The rest of the Newsroom, as a strip under the banner.
        do
            local list = { { "tips", "Tip Line" .. ((N:IsTeam() and #N:Tips("open") > 0) and (" (" .. #N:Tips("open") .. ")") or "") }, { "ads", "Classifieds" } }
            if N:IsTeam() then list[#list + 1] = { "desk", "Story Desk" }; list[#list + 1] = { "issue", "This Week's Issue" } end
            if N:IsTeam() and BU then list[#list + 1] = { "layout", layoutLabel() } end
            list[#list + 1] = { "team", "Team" }
            if N:CanReviewApps() then
                local n = #N:Applications("open")
                list[#list + 1] = { "apps", "Applications" .. (n > 0 and (" (" .. n .. ")") or "") }
            end
            local sx, sy, sh = Z(8), Z(212), Z(38)
            local bwid = math.min(Z(190), math.floor((W - Z(16)) / #list) - Z(4))
            for i, t in ipairs(list) do
                local on = view == t[1]
                local bx = sx + (i - 1) * (bwid + Z(4))
                three(page, on and "gz_tab_gold" or "gz_btn_off", bx, sy, bwid, sh, 22, 18, 256)
                PT(page, t[2], bx, sy + Z(9), bwid, fz(28), on and { 0.16, 0.08, 0.02 } or { 0.98, 0.90, 0.70 }, "serifBold", "CENTER", not on):SetWordWrap(false)
                hot(page, bx, sy, bwid, sh, function() ui.tab = t[1]; refresh() end)
            end
        end

        local top = Z(262)
        local y = top

        -- Every other page sits under the banner.
        if view ~= "gazette" then
            local Wc = W - 16
            local yy = top
            if view == "short" then
                local ok, r = pcall(shortArt, top, Wc)
                if ok then yy = winnerCard(r, Wc) else
                    GuildOS:Print("OutlawOS Short Story (art): " .. tostring(r))
                    yy = shortCard(top, Wc); yy = winnerCard(yy, Wc)
                    if N:IsEditor() then yy = reviewCard(yy, Wc, week) end
                end
            elseif view == "back" then
                yy = backCard(top, Wc)
                local wk = ui.backWeek
                local iss = wk and d and d.issues[wk]
                if iss then
                    local f, cy = card(8, yy, Wc, "Week of " .. (date("%B %d", tonumber(wk) or 0):gsub(" 0", " ")),
                        string.format("Published %s by %s  \194\183  %d read it", ago(iss.at), tostring(iss.by), N:ReadCount(wk)))
                    local fs = T(f, render(iss.text), 18, cy, Wc - 36, 13, IVORY, "serif")
                    cy = cy + math.ceil(fs:GetStringHeight() or 100) + 12
                    yy = done(f, yy, cy)
                else
                    local f, cy = card(8, yy, Wc, "Back Issues", #N:Issues() == 0 and "No issue has been published yet. The first one lands here." or "Pick a week above to read it.")
                    yy = done(f, yy, cy)
                end
            elseif view == "desk" then yy = templatesCard(top, Wc); yy = deskCard(yy, Wc)
            elseif view == "tips" then
                local ok, r = pcall(tipsArt, top, Wc)
                if ok then yy = r else
                    GuildOS:Print("OutlawOS Tip Line (art): " .. tostring(r))
                    yy = tipCard(top, Wc); yy = tipsList(yy, Wc)
                end
            elseif view == "ads" then
                local ok, r = pcall(adsArt, top, Wc)
                if ok then yy = r else
                    GuildOS:Print("OutlawOS Classifieds (art): " .. tostring(r))
                    yy = adsCard(top, Wc)
                end
            elseif view == "issue" then yy = issueCard(top, Wc)
            elseif view == "layout" and BU then
                local ok, r = pcall(BU.Desk, H, top, Wc)
                if ok then yy = r else GuildOS:Print("OutlawOS Issue Builder: " .. tostring(r)) end
            elseif view == "team" then
                local ok, r = pcall(teamArt, top, Wc)
                if ok then yy = r else
                    GuildOS:Print("OutlawOS Team (art): " .. tostring(r))
                    yy = teamCard(top, Wc)
                end
            elseif view == "apps" then yy = appsCard(top, Wc) end
            return yy
        end

        -- The data.
        local function safe(fn, ...) if not fn then return nil end local ok, a, b = pcall(fn, E, ...) if ok then return a, b end end
        local ws = E and E.WeekStart and E:WeekStart() or 0
        local mv = safe(E and E.WeekMoves) or { joins = {}, leaves = {}, promos = {} }
        local levelers, runners = safe(E and E.Leaderboards)
        levelers, runners = levelers or {}, runners or {}
        local runs = safe(E and E.Runs, ws) or {}
        local climbers = safe(E and E.NotorietyClimbers, "week", 3) or {}
        local hunter = safe(E and E.Hunter)
        local lotwName
        local lotw = safe(E and E.Lotw)
        if lotw and E.ParseLotw then
            local ok, p = pcall(E.ParseLotw, E, lotw.text)
            if ok and p then
                local nf = 0
                for _, k in ipairs({ "easy", "medium", "hard" }) do if p[k] then nf = nf + #p[k].finders end end
                lotwName = p.theme or (nf > 0 and (nf .. (nf == 1 and " finder" or " finders"))) or nil
            end
        end
        local iss = d and d.issues[week]
        if iss then N:MarkRead(week) end

        -- The live edition's blocks (UI/NewsBlocksPanel.lua), above the week's page.
        if BU then
            local okB, ny = pcall(BU.Front, H, top, W - 16)
            if okB and ny then top = ny else GuildOS:Print("OutlawOS Gazette blocks: " .. tostring(ny)) end
        end
        -- This Week in the Guild: the week's numbers in one slim strip under the issue (this week's issue only).
        local fullH = 0
        if not ui.frontWeek or tostring(ui.frontWeek) == tostring(week) then
            local SW = W - 16
            local sf = CreateFrame("Frame", nil, page, "BackdropTemplate")
            sf:SetPoint("TOPLEFT", 0, -top); sf:SetWidth(SW)
            if BU and BU.Nine then BU.Nine(sf, MEDIA .. "gzc_card", 0.2, 30)
            else
                sf:SetBackdrop({ bgFile = MEDIA .. "gz_dark", edgeFile = WHITE, edgeSize = 1, tile = true, tileSize = 128 })
                sf:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
            end
            TX(sf, "gzk_scoreboard", 16, 12, 26, 26)
            T(sf, "THIS WEEK IN THE GUILD", 50, 17, nil, 14, GOLD, "serifBold")
            local rotm = N:ReporterOfMonth()
            local nextAt = N:NextScheduled() or (ws + 7 * 86400)
            local tiles = {
                { "New Members", tostring(#mv.joins) },
                { "Promotions", tostring(#mv.promos) },
                { "Dungeon Runs", tostring(#runs) },
                { "Top Runner", runners[1] and (colored(runners[1].name) .. " |cffb8a888(" .. runners[1].n .. ")|r"), runners[1] and runners[1].name },
                { "Top Leveler", levelers[1] and (colored(levelers[1].name) .. " |cffb8a888(+" .. levelers[1].n .. ")|r"), levelers[1] and levelers[1].name },
                { "Notoriety Climber", climbers[1] and (colored(climbers[1].name) .. " |cffb8a888(+" .. climbers[1].n .. ")|r"), climbers[1] and climbers[1].name },
                { "Bounty Hunter", hunter and hunter.name and colored(hunter.name), hunter and hunter.name },
                { "Location of the Week", lotwName and tostring(lotwName) },
                { "Reporter of the Month", rotm and colored(rotm), rotm },
                { "Next Issue", (date("%a, %b %d", nextAt):gsub(" 0", " ")) },
            }
            local cols = SW >= 1100 and 5 or (SW >= 760 and 4 or 3)
            local tw = math.floor((SW - 28) / cols)
            local ty = 52
            for i, t in ipairs(tiles) do
                local c = (i - 1) % cols
                if c == 0 and i > 1 then ty = ty + 50 end
                local tx = 14 + c * tw
                T(sf, t[1], tx, ty, tw - 10, 12, GOLDL, "serif")
                T(sf, t[2] or "|cff8f8a7enot yet|r", tx, ty + 18, tw - 10, 14, CREAM, "serifBold"):SetWordWrap(false)
                if t[3] then nameHot(sf, t[3], tx, ty + 14, tw - 10, 22) end
            end
            ty = ty + 58
            btn(sf, "Send a tip", 120, -18, 14, function() ui.tab = "tips"; refresh() end, true, "gold", 26)
            btn(sf, "Classifieds", 120, -144, 14, function() ui.tab = "ads"; refresh() end, true, nil, 26)
            sf:SetHeight(ty)
            fullH = ty
        end

        local endY = top + fullH + Z(10)
        page:SetHeight(endY)
        return endY
    end

    ------------------------------------------------------------------
    -- Team
    ------------------------------------------------------------------
    teamCard = function(y, w, applyOnly)
        local preview = applyOnly and ui.appPreview
        if applyOnly and (GuildOS:IsOfficer() or N:IsTeam()) and not preview then return y end
        local f, cy = card(8, y, w, applyOnly and (preview and "Apply to Join  |cffff7a5a(preview: what a member sees)|r" or "Apply to Join") or "The Gazette Team", applyOnly and "Love writing? Tell the Editor and Guild Master what you'd like to cover." or "The Editor approves and lays out the issue; Reporters write. Each carries a Press Pass (a newspaper mark after their name in the Ledger).")
        local team = N:Team()
        local rows = {}
        for k, role in pairs(team) do rows[#rows + 1] = { name = k, role = role } end
        table.sort(rows, function(a, b) if a.role ~= b.role then return a.role == "Editor" end return a.name < b.name end)
        local E = GuildOS.EKO
        local roster = E and E.Roster and E:Roster() or {}
        if #rows == 0 and not applyOnly then T(f, "No team yet. An officer names the Editor and Reporters below.", 18, cy, w - 36, 13, SOFT, "italic"); cy = cy + 26 end
        for _, r in ipairs(applyOnly and {} or rows) do
            local disp = r.name
            for rn in pairs(roster) do if N.SameName(rn, r.name) then disp = rn end end
            local st = N:StatsOf(disp)
            T(f, colored(disp), 18, cy + 2, 210, 16, IVORY, "serifBold"):SetWordWrap(false)
            T(f, r.role, 236, cy + 4, 90, 13, r.role == "Editor" and GOLD or SOFT, "serif")
            T(f, string.format("%d filed  \194\183  %d published  \194\183  %s  \194\183  %d reactions", st.filed, st.published,
                st.late > 0 and ("|cffff7a5a" .. st.late .. " late|r") or "0 late", st.reacts), 330, cy + 4, w - 600, 12, IVORY, "serif"):SetWordWrap(false)
            local beats = N:BeatsOf(disp)
            T(f, beats ~= "" and ("Beats: " .. N.ListBeats(beats)) or "|cff8f8a7eno beats claimed|r", 18, cy + 24, w - 300, 12, SOFT, "serif"):SetWordWrap(false)
            if GuildOS:IsOfficer() then
                btn(f, "Remove", 80, -18, cy, function() N:SetRole(disp, nil); C_Timer.After(0.3, refresh) end, true, nil, 24)
                btn(f, r.role == "Editor" and "Make Reporter" or "Make Editor", 120, -102, cy, function()
                    N:SetRole(disp, r.role == "Editor" and "Reporter" or "Editor"); C_Timer.After(0.3, refresh)
                end, true, nil, 24)
            end
            cy = cy + 46
        end
        -- My beats (team members).
        if N:IsTeam() and not applyOnly then
            rule(f, cy); cy = cy + 10
            btn(f, "Story Desk", 110, -140, cy - 2, function() ui.tab = "desk"; refresh() end, true, "gold", 24)
            btn(f, "Issue Builder", 130, -24, cy - 2, function() ui.tab = "layout"; refresh() end, true, nil, 24)
            T(f, "Your beats", 18, cy, nil, 15, GOLD, "serifBold")
            T(f, "Tips and starters for your beats come to you first.", 120, cy + 2, w - 140, 12, SOFT, "italic")
            cy = cy + 28
            local mine = {}
            for k in N:BeatsOf(me()):gmatch("[^,]+") do mine[k] = true end
            cy = chips(f, N.TEAM_BEATS or N.BEATS, 18, cy, w - 18, function(k) return mine[k] end, function(k)
                mine[k] = not mine[k] or nil
                local l = {}
                for _, b in ipairs(N.TEAM_BEATS or N.BEATS) do if mine[b.key] then l[#l + 1] = b.key end end
                N:SetBeats(table.concat(l, ",")); refresh()
            end)
        end
        if GuildOS:IsOfficer() and not applyOnly then
            rule(f, cy); cy = cy + 10
            T(f, "Officers", 18, cy, nil, 15, GOLD, "serifBold"); cy = cy + 28
            local nb = box(f, 260, 18, cy, "Character name", "member", 40)
            btn(f, "Add Reporter", 130, 290, cy, function()
                local ok, why = N:SetRole(nb:GetText(), "Reporter")
                if not ok and why then GuildOS:Print(why) else ui.drafts.member = "" end
                nb:ClearFocus(); C_Timer.After(0.3, refresh)
            end, false, "gold")
            btn(f, "Add Editor", 120, 426, cy, function()
                local ok, why = N:SetRole(nb:GetText(), "Editor")
                if not ok and why then GuildOS:Print(why) else ui.drafts.member = "" end
                nb:ClearFocus(); C_Timer.After(0.3, refresh)
            end)
            btn(f, "Reporter of the Month", 200, 552, cy, function()
                local ok, why = N:PickReporterOfMonth(nb:GetText())
                if not ok and why then GuildOS:Print(why) else GuildOS:Print(nb:GetText() ~= "" and ("Reporter of the Month: " .. nb:GetText()) or "Reporter of the Month pick cleared.") end
                nb:ClearFocus(); C_Timer.After(0.3, refresh)
            end)
            cy = cy + 32
            T(f, "Type a name, then Add Reporter, Add Editor, or Reporter of the Month (empty clears the pick).", 18, cy, w - 36, 12, SOFT, "italic")
            cy = cy + 24
        elseif not N:IsTeam() or preview then
            if not applyOnly then
                rule(f, cy); cy = cy + 10
                T(f, "Apply to join the Gazette team", 18, cy, nil, 15, GOLD, "serifBold"); cy = cy + 26
            end
            local mine
            if preview then mine = BU and BU.PreviewApp() else mine = N:MyApplication() end
            local wait = (not preview) and N:ApplyWaitDays() or 0
            if mine and mine.st == "accepted" and preview then
                T(f, "Your application was accepted. Welcome to the Gazette team! You now carry a Press Pass, and the Story Desk and Issue Builder tabs open for you. You start with a " .. N.TRIAL_DAYS .. "-day trial.", 18, cy, w - 36, 13, IVORY, "serif"); cy = cy + 40
                T(f, "First step: pitch your first story to the Editor.", 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 24
                btn(f, "Open Story Desk", 140, 18, cy, function() GuildOS:Print("Preview only: members who are accepted open the Story Desk from here.") end, false, "gold", 26)
                btn(f, "Open Issue Builder", 160, 168, cy, function() GuildOS:Print("Preview only: members who are accepted open the Issue Builder from here.") end, false, nil, 26)
                cy = cy + 40
            elseif mine and (mine.st == "open" or mine.st == "recommended") then
                if mine.st == "recommended" then
                    T(f, "The Editor recommended you. An officer will add you to the team shortly.", 18, cy, w - 36, 13, IVORY, "serif"); cy = cy + 30
                else
                    T(f, "Your application is in. The Editor and Guild Master will be in touch.", 18, cy, w - 36, 13, IVORY, "serif"); cy = cy + 24
                    local sum = "You applied for " .. (mine.role or "Reporter") .. ((mine.beats and mine.beats ~= "") and (", beats: " .. N.ListBeats(mine.beats)) or "") .. ", sent " .. (mine.at and ago(mine.at) or "just now") .. "."
                    T(f, sum, 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 24
                    if mine.link and mine.link ~= "" then T(f, "Sample: " .. mine.link, 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22 end
                    btn(f, "Withdraw", 110, 18, cy, function()
                        if preview then GuildOS:Print("Preview only: nothing was sent."); return end
                        local ok, why = N:WithdrawApp()
                        if ok then GuildOS:Print("Application withdrawn.") elseif why then GuildOS:Print(why) end
                        refresh()
                    end, false, nil, 24)
                    cy = cy + 34
                end
            elseif wait > 0 then
                T(f, "Your last application wasn't accepted this time.", 18, cy, w - 36, 13, IVORY, "serif"); cy = cy + 24
                if mine.note and mine.note ~= "" then T(f, "Note from the Editor: " .. mine.note, 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 24 end
                T(f, "You can apply again in " .. wait .. " day" .. (wait == 1 and "" or "s") .. ". Thanks for offering!", 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 26
            else
                if mine and mine.st == "declined" then
                    T(f, "Your last application wasn't accepted this time. You're welcome to apply again.", 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22
                    if mine.note and mine.note ~= "" then T(f, "Note from the Editor: " .. mine.note, 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22 end
                end
                T(f, "What to expect: a Reporter files about one piece a week, and every new teammate starts with a " .. N.TRIAL_DAYS .. "-day trial.", 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22
                T(f, "Applying for:", 18, cy + 4, nil, 13, GOLD, "serif")
                local roleChips = {}
                for _, r in ipairs(N.ROLES or { { key = "Reporter", text = "Reporter" }, { key = "Editor", text = "Editor" } }) do roleChips[#roleChips + 1] = { key = r.key, text = r.text, tip = r.desc } end
                cy = chips(f, roleChips, 110, cy, w - 18,
                    function(k) return (ui.appRole or "Reporter") == k end, function(k) ui.appRole = k; refresh() end)
                do
                    local rd
                    for _, r in ipairs(N.ROLES or {}) do if r.key == (ui.appRole or "Reporter") then rd = r.desc end end
                    if rd then T(f, rd, 110, cy, w - 130, 12, SOFT, "italic"); cy = cy + 22 end
                end
                T(f, "Beats you'd like:", 18, cy + 4, nil, 13, GOLD, "serif")
                ui.appBeats = ui.appBeats or {}
                cy = chips(f, N.TEAM_BEATS or N.BEATS, 140, cy, w - 18, function(k) return ui.appBeats[k] end, function(k)
                    ui.appBeats[k] = not ui.appBeats[k] or nil; refresh()
                end)
                local tb = box(f, w - 36 - 120, 18, cy, "Why you'd be good at it (" .. N.APP_MAX .. " characters)", "app", N.APP_MAX)
                local lb = box(f, w - 36 - 120, 18, cy + 34, "A link to something you've written (optional)", "applink", N.APP_NOTE_MAX)
                btn(f, "Apply", 110, -18, cy, function()
                    if preview then
                        GuildOS:Print("Preview only: nothing was sent. This is what a member sees next.")
                        ui.appPreview = "sent"; tb:ClearFocus(); lb:ClearFocus(); refresh(); return
                    end
                    local l = {}
                    for _, b in ipairs(N.BEATS) do if ui.appBeats[b.key] then l[#l + 1] = b.key end end
                    local ok, why = N:Apply(ui.appRole or "Reporter", table.concat(l, ","), tb:GetText(), lb:GetText())
                    if not ok then GuildOS:Print(why) else
                        ui.drafts.app = ""; ui.drafts.applink = ""; ui.appBeats = nil
                        GuildOS:Print("Application sent to the Gazette team. Thanks for applying!")
                    end
                    tb:ClearFocus(); lb:ClearFocus(); refresh()
                end, true, "gold")
                cy = cy + 74
                T(f, "Only the Editor and the Guild Master can read applications.", 18, cy, w - 36, 12, SOFT, "italic"); cy = cy + 22
            end
        end
        if applyOnly then return done(f, y, cy) end
        rule(f, cy); cy = cy + 10
        T(f, "Rewards: +3 Notoriety and a raffle entry for each published story, +5 more for the lead, +2 for the issue's best-liked story, +1 for a printed tip.",
            18, cy, w - 36, 12, SOFT, "italic")
        cy = cy + 22
        T(f, "The rules: nothing about anyone's real life, no drama, and ask before you quote someone. The Editor can pull any story.", 18, cy, w - 36, 12, SOFT, "italic")
        cy = cy + 24
        return done(f, y, cy)
    end

    refresh = function()
        if typingIn(panel) then return end
        for _, c in pairs({ child:GetChildren() }) do c:Hide(); c:SetParent(nil) end
        for _, r in pairs({ child:GetRegions() }) do r:Hide() end
        local width = math.max(600, (child:GetWidth() or 0) > 1 and child:GetWidth() or 1000) - 16
        local y
        if artOn() then
            y = gazettePage(width)
            child:SetHeight(y + 12)
            if N.UpdateBadge then GuildOS:SafeCall(N.UpdateBadge, N) end
            return
        end
        y = header(width)
        y = tabs(y)
        if ui.tab == "desk" then
            y = templatesCard(y, width)
            y = deskCard(y, width)
        elseif ui.tab == "tips" then
            y = tipCard(y, width)
            y = tipsList(y, width)
        elseif ui.tab == "ads" then
            y = adsCard(y, width)
        elseif ui.tab == "issue" then
            y = issueCard(y, width)
        elseif ui.tab == "layout" and BU then
            y = BU.Desk(H, y, width)
        elseif ui.tab == "team" then
            y = teamCard(y, width)
            if BU then y = BU.RolesCard(H, y, width) end
            if ui.appPreview then y = teamCard(y, width, true) end
        elseif ui.tab == "short" then
            y = shortCard(y, width)
            y = winnerCard(y, width)
            if N:IsEditor() then y = reviewCard(y, width, N.WeekKey()) end
        elseif ui.tab == "apps" then
            y = appsCard(y, width)
        else
            y = waitingCard(y, width)
            if BU then
                local okB, ny = pcall(BU.Front, H, y, width - 8)
                if okB and ny then y = ny end
            end
            y = gazetteCard(y, width)
            y = winnerCard(y, width)
            y = backCard(y, width)
        end
        child:SetHeight(y + 12)
        if N.UpdateBadge then GuildOS:SafeCall(N.UpdateBadge, N) end
    end
    N._refresh = refresh

    N.onChange.tab = function() if panel:IsShown() then GuildOS:SafeCall(refresh) end end
    panel:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    return refresh
end

function N.ListBeats(s)
    local out = {}
    for k in tostring(s or ""):gmatch("[^,]+") do if N.BEAT_TEXT[k] then out[#out + 1] = N.BEAT_TEXT[k] end end
    return table.concat(out, ", ")
end
