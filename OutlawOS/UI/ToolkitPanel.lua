----------------------------------------------------------------------
-- OutlawOS - The Toolkit tab (officers)
-- Promotions, Inactive, Milestones, Location of the Week, Bounty history, Health, Chat Lookup. Modules/Toolkit.lua
-- answers; this draws it. One scroll area, repainted from pools (a repaint that created its rows would
-- leak them: the client never frees a frame).
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L
local WHITE = "Interface\\Buttons\\WHITE8x8"

local TAB_H, TAB_MIN_W, TAB_PAD = 28, 70, 20
local GAP = UI.GAP
local ROW_H, HEAD_H, HEAD_ABOVE = 26, 26, 20
local ROWS_MAX = 150

local SUBS = {
    { key = "promote",  label = L["Promotions"] },
    { key = "inactive", label = L["Inactive"] },
    { key = "dates",    label = L["Milestones"] },
    { key = "lotw",     label = L["Location of the Week"] },
    { key = "bounty",   label = L["Bounty history"] },
    { key = "health",   label = L["Health"] },
    { key = "motd",     label = L["MOTD / Info"] },   -- moved here from its own Inner Circle tab
    { key = "levels",   label = L["Notoriety"] },     -- shown on Inner Circle > People (opts.only = "levels")
    { key = "chat",     label = L["Chat Lookup"] },   -- shown on Inner Circle > Admin (opts.only = "chat"); officers, Co-GM and Guild Master only
    { key = "tests",    label = L["Tests"] },         -- officers only
}
local ALL_SUBS = SUBS

-- The pages one Toolkit shows: the whole Toolkit leaves out the two that live elsewhere now; a panel made
-- with opts.only shows just that one page, with no tab bar.
local function subsFor(only)
    local list = {}
    for _, t in ipairs(ALL_SUBS) do
        if only then
            if t.key == only then list[#list + 1] = t end
        elseif t.key ~= "levels" and t.key ~= "chat" then
            list[#list + 1] = t
        end
    end
    return list
end

local function TK() return GuildOS.Toolkit end

local function coloured(name, classFile)
    if not classFile then return name end
    return "|cff" .. GuildOS:GetClassColorHex(classFile) .. name .. "|r"
end

local function whisperTo(name)
    local target = GuildOS.WhisperTarget and GuildOS:WhisperTarget(name) or name
    if ChatFrame_SendTell then ChatFrame_SendTell(target) else ChatFrame_OpenChat("/w " .. target .. " ") end
end

local function copyText(title, text, height)
    GuildOS:ShowExportPopup(title, text, height)
end

local function oneLine(fs, width)
    fs:SetWidth(math.max(10, width))
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
end

----------------------------------------------------------------------
-- Confirm before a snapshot replaces the guild's data
----------------------------------------------------------------------
GuildOS.Dialogs = GuildOS.Dialogs or {}
GuildOS.Dialogs["OUTLAWOS_RESTORE_SNAPSHOT"] = {
    text = "Restore the snapshot from %s?\nThis replaces ALL of this guild's OutlawOS data and reloads. What is here now is kept as a snapshot first.",
    button1 = "Restore and reload", button2 = CANCEL,
    OnAccept = function(self, data)
        local ok, why = GuildOS.Backup:RestoreSnapshot(data.index)
        if not ok then GuildOS:Print("Restore failed: " .. tostring(why)) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

----------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------
function GuildOS:CreateToolkitPanel(parent, opts)
    local only = opts and opts.only
    local SUBS = subsFor(only)
    parent.activeSub = only or parent.activeSub or "promote"
    local motdHost, motdRefresh, motdWas
    local isDashUp = function() return false end

    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", 10, -8)
    bar:SetSize(400, TAB_H)
    UI:StyleSubTabBar(bar)
    local subTabs, subList = {}, {}

    local scroll, content = UI:CreateScrollFrame(parent, only and ("GuildOSToolkitScroll_" .. only) or "GuildOSToolkitScroll")
    if only then
        bar:Hide()
        scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -8)
    else
        scroll:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -UI.GAP)
    end
    scroll:SetPoint("BOTTOMRIGHT", -(10 + UI.GAP - UI.SCROLL_GUTTER), 8)
    UI:BindScrollChildWidth(scroll, content)

    ------------------------------------------------------------------
    -- Pools
    ------------------------------------------------------------------
    local pools = {}
    local function acquire(kind, make)
        local pool = pools[kind]
        if not pool then
            pool = { used = 0, items = {} }
            pools[kind] = pool
        end
        pool.used = pool.used + 1
        local item = pool.items[pool.used]
        if not item then
            item = make()
            pool.items[pool.used] = item
        end
        item:Show()
        return item
    end
    local function releaseAll()
        for _, pool in pairs(pools) do
            for _, item in ipairs(pool.items) do item:Hide() end
            pool.used = 0
        end
    end

    local y, width = 0, 400
    local paint

    local function head(text, extra)
        local strip = acquire("head", function()
            local s = CreateFrame("Frame", nil, content)
            s:SetHeight(18)
            s.title = UI:CreateSectionTitle(s, "", false)
            s.title:SetPoint("TOPLEFT", 0, 0)
            return s
        end)
        local first = y == 0
        if not first then y = y + HEAD_ABOVE end
        strip:ClearAllPoints()
        strip:SetPoint("TOPLEFT", 0, -y)
        strip:SetPoint("TOPRIGHT", 0, -y)
        strip.title.rule:SetShown(not first)
        strip.title:SetText(extra and (text .. "  |cff888888" .. extra .. "|r") or text)
        y = y + HEAD_H
        return strip
    end

    local function line(text, ink)
        local fs = acquire("line", function()
            local t = UI:CreateText(content, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(true)
            return t
        end)
        ink = ink or C.textSoft
        fs:SetTextColor(ink.r, ink.g, ink.b)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 0, -y)
        fs:SetWidth(math.max(10, width))
        fs:SetText(text)
        y = y + math.max(16, fs:GetStringHeight() or 16) + 6
    end

    -- A row of buttons across the top of a view: { { text, fn, selected, disabled, tip }, ... }.
    local function toolbar(items)
        local x = 0
        for _, it in ipairs(items) do
            local b = acquire("tbtn", function() return UI:CreateButton(content, "", 100, 22) end)
            b.label:SetText(it.text)
            b:SetWidth(math.max(70, math.ceil(b.label:GetStringWidth() or 60) + 22))
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -y)
            b:SetScript("OnClick", it.fn)
            UI:SetSelected(b, it.selected and true or false)
            if it.disabled then b:Disable() else b:Enable() end
            x = x + b:GetWidth() + 6
        end
        y = y + 22 + GAP
    end

    local emptyState
    local function empty(title, body, btnText, fn)
        emptyState = emptyState or UI:CreateEmptyState(content, 460)
        emptyState:ClearAllPoints()
        emptyState:SetPoint("TOPLEFT", 0, -y)
        emptyState:Show()
        y = y + emptyState:Set(title, body, btnText, fn) + GAP
    end

    ------------------------------------------------------------------
    -- A table: a header and rows. cols = { { title, w }, ... } (the last takes what is left, minus
    -- the buttons); each row: { cells = { text, ... }, buttons = { { text, fn, w, disabled }, ... } }.
    ------------------------------------------------------------------
    local function colX(cols)
        local xs, x = {}, 6
        for i, c in ipairs(cols) do
            xs[i] = x
            x = x + (c[2] or 80) + 6
        end
        return xs
    end

    local function tableHead(cols)
        local row = acquire("thead", function()
            local f = CreateFrame("Frame", nil, content)
            f.cells = {}
            f.rule = UI:CreateSeparator(f)
            f.rule:SetPoint("BOTTOMLEFT", 0, 0)
            f.rule:SetPoint("BOTTOMRIGHT", 0, 0)
            return f
        end)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row:SetHeight(20)
        local xs = colX(cols)
        for i, c in ipairs(cols) do
            local fs = row.cells[i]
            if not fs then
                fs = UI:CreateText(row, "", 10, C.label.r, C.label.g, C.label.b)
                row.cells[i] = fs
            end
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", xs[i], 0)
            oneLine(fs, c[2] or 80)
            fs:SetText(c[1])
            fs:Show()
        end
        for i = #cols + 1, #row.cells do row.cells[i]:Hide() end
        y = y + 22
    end

    local function tableRow(cols, cells, buttons, dim)
        local row = acquire("trow", function()
            local f = CreateFrame("Frame", nil, content)
            f.cells, f.btns = {}, {}
            f.rule = UI:CreateSeparator(f)
            f.rule:SetPoint("BOTTOMLEFT", 0, 0)
            f.rule:SetPoint("BOTTOMRIGHT", 0, 0)
            f.rule:SetAlpha(0.35)
            return f
        end)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row:SetHeight(ROW_H)
        local xs = colX(cols)
        local ink = dim and C.textSoft or C.text
        for i, c in ipairs(cols) do
            local fs = row.cells[i]
            if not fs then
                fs = UI:CreateText(row, "", 11)
                row.cells[i] = fs
            end
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", xs[i], 0)
            oneLine(fs, c[2] or 80)
            fs:SetTextColor(ink.r, ink.g, ink.b)
            fs:SetText(cells[i] or "")
            fs:Show()
        end
        for i = #cols + 1, #row.cells do row.cells[i]:Hide() end
        local x = -6
        for i = #(buttons or {}), 1, -1 do
            local def = buttons[i]
            local b = row.btns[i]
            if not b then
                b = UI:CreateButton(row, "", 64, 20)
                row.btns[i] = b
            end
            b.label:SetText(def.text)
            b:SetWidth(def.w or math.max(54, math.ceil(b.label:GetStringWidth() or 40) + 18))
            b:ClearAllPoints()
            b:SetPoint("RIGHT", row, "RIGHT", x, 0)
            b:SetScript("OnClick", def.fn)
            -- A tooltip for an icon-like button (#49); a pooled button keeps none it was not given.
            b.tip = def.tip
            b:SetScript("OnEnter", function(self)
                if not self.tip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(self.tip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            UI:SetSelected(b, def.selected and true or false)
            if def.disabled then b:Disable() else b:Enable() end
            b:Show()
            x = x - b:GetWidth() - 4
        end
        for i = #(buttons or {}) + 1, #row.btns do row.btns[i]:Hide() end
        y = y + ROW_H
    end

    ------------------------------------------------------------------
    -- Promotions (#8)
    ------------------------------------------------------------------
    local function paintPromote()
        local list = TK():PromotionQueue()
        line(L["Recruits who have been here long enough, gained levels and been seen lately, plus trials that reached their review. Promote opens the steps: Blizzard keeps rank changes to the game's own guild window."])
        toolbar({
            { text = L["Copy all names"], fn = function()
                copyText(L["Ready for promotion"], TK():NamesText(list, L["Promotions"]), 180)
            end, disabled = #list == 0 },
            { text = L["Copy wave post"], fn = function()
                local text = GuildOS.EKO and GuildOS.EKO.WaveText and GuildOS.EKO:WaveText()
                if text then copyText(L["Promotion wave"], text, 360) else GuildOS:Print(L["Promote someone first: the wave post lists who was promoted."]) end
            end },
            { text = L["Open guild window"], fn = function()
                if GuildOS.GuildManager and GuildOS.GuildManager.OpenNativeGuild then GuildOS.GuildManager:OpenNativeGuild() end
            end },
        })
        head(L["Ready for promotion"], tostring(#list))
        if #list == 0 then
            empty(L["Nobody is ready right now"], L["Recruits show up here once they meet the checklist (days, levels gained, seen lately), and so do trials that reached their review. Trials is where those are decided."],
                L["Open Trials"], function() UI:OpenWindow("recruitment", "trials") end)
            return
        end
        local cols = { { L["Name"], 130 }, { L["Rank"], 80 }, { L["Days"], 40 }, { L["Levels"], 70 }, { L["Clears"], 50 },
            { L["Why"], 170 }, { L["Sponsor"], 100 } }
        tableHead(cols)
        for i, e in ipairs(list) do
            if i > ROWS_MAX then break end
            tableRow(cols, {
                coloured(e.name, e.class), e.rank or "", tostring(e.days or 0),
                e.gained and string.format("+%d (%d)", e.gained, e.level or 0) or tostring(e.level or ""),
                tostring(e.clears or 0), table.concat(e.why, ", "), e.sponsor or L["Unclaimed"],
            }, {
                { text = L["Steps"], fn = function() copyText(L["Promotion steps"], TK():Steps(e), 280) end },
                { text = L["Whisper"], fn = function() whisperTo(e.name) end },
            })
        end
    end

    ------------------------------------------------------------------
    -- Inactive (#9)
    ------------------------------------------------------------------
    local function paintInactive()
        local T = TK():DB()
        local hideAway = T.hideAway and true or false
        local list, heldN = TK():Inactive(T.inactiveDays, hideAway)
        line(L["Members offline for a while, longest first, with their notes. A note that says away, vacation or the like is flagged, so you can leave those alone."])
        if (heldN or 0) > 0 then
            line(string.format("%d held back and not listed: on leave, an officer note in OutlawOS, a note that says they're away (school, deployed, LOA...), or an officer.", heldN))
        end
        toolbar({
            { text = string.format(L["Off %d+ days"], T.inactiveDays), fn = function()
                local steps, nextDays = TK().INACTIVE_STEPS, TK().INACTIVE_STEPS[1]
                for i, d in ipairs(steps) do
                    if d == T.inactiveDays then nextDays = steps[i % #steps + 1] end
                end
                T.inactiveDays = nextDays
                paint()
            end },
            { text = hideAway and L["Away notes: hidden"] or L["Away notes: shown"], selected = hideAway, fn = function()
                T.hideAway = not T.hideAway
                paint()
            end },
            { text = L["Copy names"], fn = function()
                copyText(L["Inactive members"], TK():NamesText(list, string.format(L["Off %d+ days"], T.inactiveDays)), 240)
            end, disabled = #list == 0 },
        })
        -- Leave requests (always approved): the members who asked for time away, with Acknowledge for the new ones.
        local reqs = GuildOS.Leave and GuildOS.Leave.List() or {}
        if #reqs > 0 then
            head(L["Leave requests"], tostring(#reqs))
            local lcols = { { L["Name"], 130 }, { L["Back on"], 90 }, { L["Status"], 80 }, { L["Note"], 330 } }
            tableHead(lcols)
            for _, r in ipairs(reqs) do
                tableRow(lcols, { r.name, date("%b %d", r.u), r.seen and L["seen"] or ("|cffFFB347" .. L["new"] .. "|r"),
                    r.n .. ((r.o or "") ~= "" and ("  |cffFFB347" .. L["For officers:"] .. "|r " .. r.o) or "") }, {
                    { text = r.seen and L["Whisper"] or L["Acknowledge"], fn = function()
                        if r.seen then whisperTo(r.name) else GuildOS.Leave.Acknowledge(r.name); paint() end
                    end },
                }, r.seen)
            end
        end
        head(L["Inactive members"], tostring(#list))
        if #list == 0 then
            empty(L["Nobody has been away that long"], L["Raise the number of days, or show the away notes again. The list reads the guild roster, so it is as fresh as the game's last roster update."])
            return
        end
        local cols = { { L["Name"], 130 }, { L["Rank"], 90 }, { L["Lv"], 30 }, { L["Last on"], 70 }, { L["Note"], 260 } }
        tableHead(cols)
        for i, m in ipairs(list) do
            if i > ROWS_MAX then break end
            local note = m.why ~= "" and m.why or ""
            if m.leave then note = "|cff66dd66" .. string.format(L["on leave until %s"], date("%b %d", m.leave.u)) .. "|r  " .. (m.leave.n or "")
            elseif m.away then note = "|cffFFB347" .. L["away"] .. "|r  " .. note end
            tableRow(cols, { coloured(m.name, m.class), m.rank or "", tostring(m.level), m.days .. "d", note }, {
                { text = L["Check in"], fn = function()
                    if SendChatMessage then SendChatMessage(TK():CheckInText(m.name), "WHISPER", nil, m.full or m.name) end
                    GuildOS:Print(string.format(L["Sent a check-in to %s."], m.name))
                end },
                { text = L["Whisper"], fn = function() whisperTo(m.name) end },
            }, m.away)
        end
        if #list > ROWS_MAX then line(string.format(L["... and %d more. Raise the days to narrow it."], #list - ROWS_MAX)) end
    end

    ------------------------------------------------------------------
    -- Milestones (#12)
    ------------------------------------------------------------------
    local function paintDates()
        local list = TK():Milestones(3, 7)
        local shout = TK():MilestoneText(list)
        line(L["Who reaches a month, three months, six months or a year in the guild: the last three days and the next week. The date is the join the roster log or their trial recorded."])
        toolbar({
            { text = L["Copy shoutout"], fn = function() copyText(L["Guild chat shoutout"], shout, 160) end, disabled = shout == nil },
            { text = L["Guild goals"], fn = function() if GuildOS.EKO then GuildOS.EKO:EditGoals() end end,
              tip = L["Set a target for Outlaws online and raffle entries. The AFK screen and the login banner show the progress."] },
        })
        head(L["Milestones"], tostring(#list))
        if #list == 0 then
            empty(L["No milestones this week"], L["A milestone shows here three days before and after it. Members whose join date the addon never saw are not counted."])
            return
        end
        local cols = { { L["Name"], 150 }, { L["Milestone"], 100 }, { L["When"], 110 }, { L["Online"], 60 } }
        tableHead(cols)
        for _, e in ipairs(list) do
            local when = e.delta == 0 and L["today"] or (e.delta > 0 and string.format(L["in %d days"], e.delta)
                or string.format(L["%d days ago"], -e.delta))
            tableRow(cols, { coloured(e.name, e.class), e.label, when, e.online and (GuildOS.Esc and GuildOS.Esc("66dd66") or "") .. L["yes"] .. "|r" or "" }, {
                { text = L["Whisper"], fn = function() whisperTo(e.name) end },
            }, e.delta > 0)
        end
    end

    ------------------------------------------------------------------
    -- Location of the Week (#28 to #32)
    ------------------------------------------------------------------
    local lotwBoard = "month"
    local BOARD_LABEL = { month = L["This month"], last = L["Last month"], all = L["All time"] }
    local function paintLotw()
        local T = TK()
        local entries, l = T:LotwEntries()
        local officer = GuildOS:IsOfficer()
        local E = GuildOS.EKO
        if not l then
            empty(L["No spots posted this week"], L["Post the week's three spots and prizes first. The checklist, the winners post, the mail list and the season board all read from it."],
                L["Post this week's spots"], function() if E and E.EditLotw then E:EditLotw() end end)
        end
        local post, chatLine = T:WinnersPost()
        toolbar({
            { text = L["Winners post (Discord)"], fn = function() copyText(L["Winners post"], post, 330) end, disabled = post == nil },
            { text = L["Winners line (chat)"], fn = function() copyText(L["Winners line"], chatLine, 170) end, disabled = chatLine == nil },
            { text = L["Edit spots"], fn = function() if E and E.EditLotw then E:EditLotw() end end, disabled = not officer },
        })

        if l then
            head(L["This week's entries"], tostring(#entries))
            line(L["Tick what you checked in each submission. An entry with a gap shows what is missing. Ticks are shared with the other officers."])
            if #entries == 0 then
                line(L["Nobody is listed as a finder yet."])
            else
                local cols = { { L["Finder"], 130 }, { L["Tier"], 60 }, { L["Place"], 40 }, { L["Prize"], 70 }, { L["Missing"], 190 } }
                tableHead(cols)
                for _, e in ipairs(entries) do
                    local missing = T:Missing(e)
                    local buttons = {}
                    for _, c in ipairs(T.CHECKS) do
                        local flag, name = c[1], c[2]
                        buttons[#buttons + 1] = { text = name:sub(1, 1), w = 24, selected = e[flag], disabled = not officer,
                            tip = (e[flag] and L["Checked: "] or L["Tick when checked: "]) .. name,
                            fn = function() T:SetFlag(e.key, flag, not e[flag]); paint() end }
                    end
                    buttons[#buttons + 1] = { text = e.mailed and L["Mailed"] or L["Mail"], w = 62, selected = e.mailed,
                        tip = L["Mark the prize as mailed, so it leaves the list of prizes still to mail."],
                        disabled = not officer or e.prize == "",
                        fn = function() T:SetFlag(e.key, "mailed", not e.mailed); paint() end }
                    tableRow(cols, { e.name, e.tier:sub(1, 1):upper() .. e.tier:sub(2), tostring(e.place), e.prize,
                        #missing == 0 and ("|cff66dd66" .. L["complete"] .. "|r") or ("|cffFFB347" .. table.concat(missing, ", ") .. "|r") }, buttons)
                end
                line(L["Each letter is a check (hover to see which); the right-most button marks the prize mailed."])
            end
        end

        local unmailed, owed = T:Unmailed()
        head(L["Still to mail"], string.format("%d  |  %s", #unmailed, T.MoneyText(owed)))
        if #unmailed == 0 then
            line(L["Nothing is waiting to be mailed."])
        else
            local cols = { { L["Week"], 80 }, { L["Finder"], 140 }, { L["Tier"], 60 }, { L["Prize"], 80 } }
            tableHead(cols)
            for i, e in ipairs(unmailed) do
                if i > ROWS_MAX then break end
                tableRow(cols, { date("%b %d", e.week), e.name, e.tier:sub(1, 1):upper() .. e.tier:sub(2), e.prize }, {
                    { text = L["Mailed"], disabled = not officer, fn = function() T:SetFlag(e.key, "mailed", true); paint() end },
                })
            end
        end

        head(L["Season board"], BOARD_LABEL[lotwBoard])
        toolbar({
            { text = BOARD_LABEL[lotwBoard], fn = function()
                lotwBoard = (lotwBoard == "month" and "last") or (lotwBoard == "last" and "all") or "month"
                paint()
            end },
        })
        local board = T:Leaderboard(lotwBoard)
        if #board == 0 then
            line(L["No finds in that period yet."])
        else
            local cols = { { "#", 30 }, { L["Finder"], 160 }, { L["Finds"], 60 }, { L["Points"], 60 }, { L["1st places"], 80 } }
            tableHead(cols)
            for i, r in ipairs(board) do
                if i > 15 then break end
                tableRow(cols, { tostring(i), r.name, tostring(r.finds), tostring(r.points), tostring(r.golds) }, nil, false)
            end
            line(L["Points: Easy 1, Medium 2, Hard 3 for each find. All time counts finds from before the history began."])
        end
    end

    ------------------------------------------------------------------
    -- Bounty history (#31)
    ------------------------------------------------------------------
    local function paintBounty()
        local list = TK():BountyHistory(12)
        line(L["Past weeks of Bounty Board dungeon clears, read from the journal: how many runs, how many Outlaws, who cleared the most."])
        head(L["Bounty Board weeks"], tostring(#list))
        if #list == 0 then
            empty(L["No board clears logged yet"], L["Each week with a Bounty Board clear appears here once the journal has it. The board's own text is kept from now on."])
            return
        end
        local cols = { { L["Week of"], 90 }, { L["Runs"], 50 }, { L["Outlaws"], 60 }, { L["Top clearer"], 140 }, { L["Board"], 260 } }
        tableHead(cols)
        for _, w in ipairs(list) do
            local board = w.board and w.board:gsub("\n", "  /  ") or "|cff888888-|r"
            tableRow(cols, { date("%b %d", w.week), tostring(w.runs), tostring(w.people),
                w.top and string.format("%s (%d)", w.top, w.topCount) or "", board }, nil)
        end
    end

    ------------------------------------------------------------------
    -- Health (#5, #6)
    ------------------------------------------------------------------
    local function paintHealth()
        local T = TK()
        local rep = T:SyncReport()
        local recent = math.max(rep.lastSend or 0, rep.lastRecv or 0)
        local age = recent > 0 and (GetServerTime() - recent) or nil
        local light, ink = L["No sync traffic yet this session"], C.textSoft
        if age and age < 1800 then light, ink = L["Sync is flowing"], C.ok
        elseif age and age < 6 * 3600 then light, ink = L["Sync was quiet for a while"], C.warn
        elseif age then light, ink = L["Sync has been silent for hours"], C.danger end
        head(L["Sync"])
        line(light .. "  |  " .. string.format(L["last received %s, last sent %s, older copies ignored: %d"],
            T.Ago(rep.lastRecv), T.Ago(rep.lastSend), rep.stale), ink)
        if #rep.domains == 0 then
            line(L["Nothing has gone through the officer sync since you logged in."])
        else
            local cols = { { L["Domain"], 110 }, { L["Sent"], 50 }, { L["Received"], 70 }, { L["Last in"], 80 }, { L["From"], 120 }, { L["Dropped"], 60 } }
            tableHead(cols)
            for i, d in ipairs(rep.domains) do
                if i > 25 then break end
                tableRow(cols, { d.dom, tostring(d.sent), tostring(d.recv), T.Ago(d.lastRecv), d.lastFrom and d.lastFrom:match("^[^-]+") or "",
                    tostring(d.dropped) })
            end
        end

        head(L["Versions"], string.format(L["you run %s"], rep.version))
        if #rep.people == 0 then
            line(L["Everyone the addon has seen runs your version."])
        else
            local behindNames = {}
            for _, p in ipairs(rep.people) do if p.behind then behindNames[#behindNames + 1] = p.name end end
            local reminder = T:UpdateReminder()
            toolbar({
                { text = L["Copy names of those behind"], fn = function()
                    copyText(L["Guildmates on an older OutlawOS"], table.concat(behindNames, ", ") .. "\n\n" .. reminder, 200)
                end, disabled = #behindNames == 0 },
            })
            local cols = { { L["Name"], 140 }, { L["Version"], 80 }, { L["Status"], 120 }, { L["Role"], 80 } }
            tableHead(cols)
            for i, p in ipairs(rep.people) do
                if i > 40 then break end
                tableRow(cols, { p.name, p.version, p.behind and ("|cffFFB347" .. L["behind"] .. "|r") or L["ahead"],
                    p.officer and L["officer"] or "" }, p.behind and {
                    { text = L["Whisper"], fn = function()
                        local target = GuildOS.WhisperTarget and GuildOS:WhisperTarget(p.name) or p.name
                        ChatFrame_OpenChat("/w " .. target .. " " .. reminder)
                    end },
                } or nil, not p.online)
            end
            line(L["Anyone behind misses the newest screens and syncs; officers are listed first."])
        end

        head(L["Snapshots"])
        line(L["The addon keeps a copy of your guild's data inside its own saved file: one a day while you play, plus one before any restore. An addon cannot write a file to your disk; for a copy you can keep, use Backup in Settings."])
        toolbar({
            { text = L["Take a snapshot now"], fn = function()
                local e, why = GuildOS.Backup:Snapshot("manual", true)
                if not e then GuildOS:Print(why == "big" and L["Too big to snapshot: use Backup in Settings."] or L["Could not take a snapshot."]) end
                paint()
            end },
            { text = L["Backup (copy text)"], fn = function() GuildOS.Backup:ShowExport() end },
        })
        local snaps = GuildOS.Backup:Snapshots()
        if #snaps == 0 then
            line(L["No snapshots yet. The first is taken about a minute after you log in."])
        else
            local cols = { { L["Taken"], 130 }, { L["Why"], 130 }, { L["Size"], 70 } }
            tableHead(cols)
            for i, e in ipairs(snaps) do
                tableRow(cols, { date("%b %d %H:%M", e.ts), e.reason or "", string.format("%d KB", math.floor((e.size or 0) / 1024 + 0.5)) }, {
                    { text = L["Restore"], fn = function()
                        GuildOS:ShowDialog("OUTLAWOS_RESTORE_SNAPSHOT", date("%b %d %H:%M", e.ts), nil, { index = i })
                    end },
                })
            end
        end
    end

    ------------------------------------------------------------------
    -- Chat Lookup: everything a member said in guild chat, and a card about them. Officers, Co-GM, GM.
    ------------------------------------------------------------------
    local CHAT_ROWS = 200
    local chatState = { query = "", selected = nil, filter = "" }
    local chatUI

    local function stamp(t)
        return (date("%b %d  %I:%M %p", t):gsub("  0(%d:)", "  %1"))
    end

    local function doSearch()
        local CL = GuildOS.ChatLookup
        chatState.query = chatUI and chatUI.name:GetText() or ""
        chatState.selected = nil
        local found = CL:Find(chatState.query)
        chatState.found = found
        if #found == 1 then chatState.selected = found[1] end
        paint()
    end

    local function openName(name)
        chatState.selected = name
        if chatUI then chatUI.name:SetText(name) end
        paint()
    end

    local function ensureChatUI()
        if chatUI then return chatUI end
        chatUI = {}
        chatUI.name = UI:CreateInput(content, 230, 24, { max = 40, placeholder = L["Type a player's name"] })
        chatUI.name:SetScript("OnEnterPressed", function(self) self:ClearFocus(); doSearch() end)
        -- predictive text: guild members as you type (alts stay as typed, they are searched under their own name)
        if GuildOS.EKO and GuildOS.EKO.AttachNameSuggest then
            pcall(GuildOS.EKO.AttachNameSuggest, chatUI.name, function()
                local out, seen = {}, {}
                for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
                    local full = GetGuildRosterInfo(i)
                    local sh = full and (full:match("^([^-]+)") or full)
                    if sh and not seen[sh:lower()] then seen[sh:lower()] = true; out[#out + 1] = { name = sh, main = sh } end
                end
                return out
            end)
        end
        chatUI.go = UI:CreateButton(content, "", 90, 24)
        chatUI.go.label:SetText(L["Look up"])
        chatUI.go:SetScript("OnClick", function() chatUI.name:ClearFocus(); doSearch() end)
        chatUI.words = UI:CreateInput(content, 200, 24, { max = 40, placeholder = L["Only lines containing..."] })
        chatUI.words:HookScript("OnTextChanged", function(self, user)
            if not user then return end
            chatState.filter = self:GetText() or ""
            paint()
        end)
        return chatUI
    end

    local function chatRow(whenText, text)
        local row = acquire("crow", function()
            local f = CreateFrame("Frame", nil, content)
            f.when = UI:CreateText(f, "", 10, C.label.r, C.label.g, C.label.b)
            f.when:SetPoint("TOPLEFT", 6, -5)
            f.when:SetWidth(120)
            f.when:SetJustifyH("LEFT")
            f.when:SetWordWrap(false)
            f.text = UI:CreateText(f, "", 11, C.text.r, C.text.g, C.text.b)
            f.text:SetPoint("TOPLEFT", 134, -4)
            f.text:SetJustifyH("LEFT")
            f.text:SetWordWrap(true)
            f.rule = UI:CreateSeparator(f)
            f.rule:SetPoint("BOTTOMLEFT", 0, 0)
            f.rule:SetPoint("BOTTOMRIGHT", 0, 0)
            f.rule:SetAlpha(0.3)
            return f
        end)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row.text:SetWidth(math.max(60, width - 146))
        row.when:SetText(whenText)
        row.text:SetText((tostring(text):gsub("|", "||")))
        local h = math.max(22, math.ceil(row.text:GetStringHeight() or 14) + 9)
        row:SetHeight(h)
        y = y + h
    end

    local function paintChat()
        local CL = GuildOS.ChatLookup
        if not (CL and CL:CanUse()) then
            line(L["Chat Lookup is for officers, the Co-Guild Master and the Guild Master."])
            return
        end
        local ui = ensureChatUI()
        line(L["Type a member's name to see everything they said in guild chat and when, with their rank, join date and strikes. Only officers, the Co-Guild Master and the Guild Master can see this. Your client keeps the log from the day it is installed, plus what Outlaw Messenger saved, so a line said while no officer was on is not here."])
        toolbar({
            { text = CL:IsBackfilling() and L["Fetching..."] or L["Fetch older chat"], fn = function()
                CL:Backfill(function(added, oldest, reason)
                    if reason == "locked" then GuildOS:Print(L["Chat is locked right now (combat or an encounter). Try again in a moment."])
                    elseif reason == "unavailable" then GuildOS:Print(L["The server's guild chat is not available here."])
                    else
                        GuildOS:Print(string.format(L["Chat Lookup: pulled %d older guild chat lines from the server, back to %s."],
                            added, oldest and date("%b %d", oldest) or "?"))
                    end
                    paint()
                end, false, function() paint() end)
                paint()
            end, disabled = CL:IsBackfilling(),
              tip = L["Asks the server for older guild chat and keeps it, so lines said while no officer was online are in the log."] },
        })
        line(CL:BackfillStatus())
        ui.name:ClearAllPoints(); ui.name:SetPoint("TOPLEFT", 0, -y); ui.name:Show()
        ui.go:ClearAllPoints(); ui.go:SetPoint("LEFT", ui.name, "RIGHT", 6, 0); ui.go:Show()
        local selected = chatState.selected
        if selected then
            ui.words:ClearAllPoints(); ui.words:SetPoint("LEFT", ui.go, "RIGHT", 12, 0); ui.words:Show()
        else
            ui.words:Hide()
        end
        y = y + 24 + GAP

        if not selected then
            local found = chatState.found
            if chatState.query ~= "" and found and #found == 0 then
                empty(L["Nobody by that name"], L["No one with that name has spoken in a chat this client logged, and nobody on the guild roster matches. Try less of the name."])
                return
            end
            local cols = { { L["Name"], 170 }, { L["Last said"], 120 }, { L["Lines"], 60 } }
            if found and #found > 1 then
                head(L["Which one?"], tostring(#found))
                tableHead(cols)
                for i, name in ipairs(found) do
                    if i > 20 then break end
                    local lines = CL:Lines(name)
                    tableRow(cols, { name, #lines > 0 and stamp(lines[#lines].t) or "", tostring(#lines) }, {
                        { text = L["Open"], fn = function() openName(name) end },
                    })
                end
                return
            end
            local recent = CL:Recent(12)
            head(L["Recently active"], tostring(#recent))
            if #recent == 0 then
                line(L["Nothing logged yet. Guild chat is written down here from now on, and Outlaw Messenger's guild history is read when it is installed."])
                return
            end
            tableHead(cols)
            for _, r in ipairs(recent) do
                tableRow(cols, { r.name, stamp(r.last), tostring(r.count) }, {
                    { text = L["Open"], fn = function() openName(r.name) end },
                })
            end
            return
        end

        -- A member: the card, then everything they said.
        local card, row = CL:Card(selected)
        local lines = CL:Lines(selected)
        toolbar({
            { text = L["Copy log"], fn = function()
                copyText(string.format(L["Guild chat from %s"], selected), CL:Text(selected, lines), 330)
            end, disabled = #lines == 0 },
            { text = L["Whisper"], fn = function() whisperTo(selected) end, disabled = not row },
            { text = chatState.timeline and L["Chat lines"] or L["Timeline"], fn = function()
                chatState.timeline = not chatState.timeline
                paint()
            end },
            { text = L["Add strike"], fn = function()
                -- The newest lines that match the word box (or the newest few) go in as evidence.
                local needle = (chatState.filter or ""):lower()
                local ev = {}
                for i = #lines, 1, -1 do
                    if needle == "" or lines[i].m:lower():find(needle, 1, true) then
                        ev[#ev + 1] = "[" .. stamp(lines[i].t) .. "] " .. lines[i].m
                        if #ev >= 3 then break end
                    end
                end
                local body = "1\nReason: \n" .. (#ev > 0 and ("Evidence:\n" .. table.concat(ev, "\n")) or "")
                GuildOS.EKO:TextPopup(string.format(L["Strike for %s"], selected),
                    L["First line: 1 = Verbal warning, 2 = Written warning, 3 = Removal. Then the reason. The chat lines below go on the strike as evidence; delete any you do not want."],
                    body, function(t)
                        local first, rest = tostring(t or ""):match("^%s*(%d)[^\n]*\n?(.*)$")
                        local level = GuildOS.EKO.STRIKE_LEVELS[tonumber(first or "")]
                        if not level then GuildOS:Print(L["Start the first line with 1, 2 or 3."]) return end
                        rest = (rest or ""):gsub("^Reason:%s*", ""):gsub("\n+", " | ")
                        GuildOS.EKO:AddStrike(selected, level, rest)
                        GuildOS:Print(string.format(L["Strike added for %s."], selected))
                        paint()
                    end)
            end, disabled = not (GuildOS.EKO and GuildOS.EKO.AddStrike) },
            { text = L["Back to the list"], fn = function()
                chatState.selected, chatState.found, chatState.query, chatState.filter, chatState.timeline = nil, nil, "", "", nil
                ui.name:SetText(""); ui.words:SetText("")
                paint()
            end },
        })
        head(selected, row and row.rank or nil)
        for _, text in ipairs(card) do line(text, C.text) end

        if chatState.timeline then
            local tl = CL:Timeline(selected)
            head(L["Timeline"], tostring(#tl))
            if #tl == 0 then line(L["Nothing on record for them yet."]) return end
            for i, x in ipairs(tl) do
                if i > CHAT_ROWS then break end
                chatRow(stamp(x.t), x.text)
            end
            return
        end

        local needle = (chatState.filter or ""):lower()
        local shown = {}
        for i = #lines, 1, -1 do   -- newest first
            if needle == "" or lines[i].m:lower():find(needle, 1, true) then shown[#shown + 1] = lines[i] end
        end
        head(L["Everything they said"], needle == "" and tostring(#lines) or string.format("%d of %d", #shown, #lines))
        if #lines == 0 then
            line(L["No guild chat from them in the log. Either they have not spoken since logging began, or no officer was online to see it."])
            return
        end
        if #shown == 0 then
            line(L["No line contains that."])
            return
        end
        for i, x in ipairs(shown) do
            if i > CHAT_ROWS then break end
            chatRow(stamp(x.t), x.m)
        end
        if #shown > CHAT_ROWS then
            line(string.format(L["Showing the newest %d. Type words above to narrow it, or Copy log for all of it."], CHAT_ROWS))
        end
    end

    ------------------------------------------------------------------
    -- Tests: every "show me how it looks" hook in one place. Nothing here is sent to raid or guild chat.
    ------------------------------------------------------------------
    local function testGroups()
        local groups = {}
        local ui = {
            title = L["Screens and alerts"],
            { L["AFK screen"], L["Shows the AFK screen with sample data."], function()
                if GuildOS.AFKScreen then GuildOS.AFKScreen:Show(true) end
            end },
            { L["AFK screen (night)"], L["The same screen in its night mode."], function()
                if GuildOS.AFKScreen then GuildOS.AFKScreen:Show(true, { night = true }) end
            end },
            { L["Raffle draw popup"], L["Plays the raffle draw reveal with sample winners."], function()
                if GuildOS.RaffleDraw then GuildOS.RaffleDraw:Test() end
            end },
            { L["Matriarch's entrance"], L["Plays the guild entrance on your screen."], function()
                if GuildOS.EKO then GuildOS.EKO:Entrance(true) end
            end },
            { L["Login banner"], L["Shows the login banner."], function()
                if GuildOS.EKO then GuildOS.EKO:ShowBanner() end
            end },
            { L["Mentions alert"], L["Shows the alert you get when someone says your name."], function()
                if GuildOS.Mentions then GuildOS.Mentions:TestAlert() end
            end },
        }
        groups[#groups + 1] = ui

        local raid = { title = L["Raid tools"] }
        if GuildOS.ConsumableChecker then
            raid[#raid + 1] = { L["Consumable Check"], L["Scans your current raid for missing consumables."], function()
                local results = GuildOS.ConsumableChecker:CheckRaid()
                if results then
                    GuildOS:Print(L["Consumable Check Test: "] .. GuildOS.ConsumableChecker:GetMissingCount(results) .. L[" players missing buffs."])
                    GuildOS:Print(L["Use |cffFFD700/guildos consreport|r to see details in raid chat."])
                else
                    GuildOS:Print(L["Consumable check returned no results (not in a raid?)."])
                end
            end }
        end
        local LM = GuildOS.LootMaster
        if LM then
            raid[#raid + 1] = { L["Roll Popup"], L["Shows the raider roll popup with a sample item."], function()
                LM.testMode = true
                LM:ShowRollPopup("|cffff8000|Hitem:32837::::::::70:::::|h[Warglaive of Azzinoth]|h|r", 15, 32837)
                GuildOS:Print(L["Test roll popup shown (15s timer). Try MS/OS/Pass buttons."])
            end }
            raid[#raid + 1] = { L["Wishlist Council"], L["Shows the ML council result frame with sample data."], function()
                LM.testMode = true
                local link = "|cffff8000|Hitem:32837::::::::70:::::|h[Warglaive of Azzinoth]|h|r"
                local fakeWinner = { name = GuildOS.Compat.PlayerName(), class = select(2, UnitClass("player")), wishlistType = "wishlist", order = 1 }
                local fakeCandidates = {
                    fakeWinner,
                    { name = "TestPlayer", class = "WARRIOR", wishlistType = "wishlist", order = 2 },
                    { name = "AnotherOne", class = "MAGE", wishlistType = "wishlist", order = 3 },
                }
                LM.activeLoot = { link = link, slot = nil, itemId = 32837 }
                LM:ShowCouncilResultFrame(fakeWinner, link, nil, fakeCandidates)
                GuildOS:Print(L["Test council frame shown. Award button won't work (no loot slot)."])
            end }
            raid[#raid + 1] = { L["Roll Tracker"], L["Shows the ML roll tracker with sample roll data."], function()
                LM.testMode = true
                LM.activeLoot = {
                    link = "|cffa335ee|Hitem:30110::::::::70:::::|h[Tsunami Talisman]|h|r",
                    slot = nil, itemId = 30110, startTime = GetServerTime(), endTime = GetServerTime() + 30,
                }
                LM.rolls = {
                    ["TestWarrior-Realm"] = { name = "TestWarrior", class = "WARRIOR", rollType = "MS", roll = 87, prioOrder = 1 },
                    ["TestMage-Realm"] = { name = "TestMage", class = "MAGE", rollType = "MS", roll = 54, wishlist = { order = 2 } },
                    ["TestPriest-Realm"] = { name = "TestPriest", class = "PRIEST", rollType = "OS", roll = 92 },
                    ["TestRogue-Realm"] = { name = "TestRogue", class = "ROGUE", rollType = "PASS", roll = 0 },
                }
                LM:ShowRollFrame()
                GuildOS:Print(L["Test roll tracker shown with sample rolls."])
            end }
            raid[#raid + 1] = { L["Loot Frame"], L["Opens the ML loot frame with sample items."], function()
                LM.testMode = true
                LM:ShowLootFrame({
                    { slot = 1, link = "|cffa335ee|Hitem:30110::::::::70:::::|h[Tsunami Talisman]|h|r",   name = "Tsunami Talisman",    quality = 4 },
                    { slot = 2, link = "|cffff8000|Hitem:32837::::::::70:::::|h[Warglaive of Azzinoth]|h|r", name = "Warglaive of Azzinoth", quality = 5 },
                    { slot = 3, link = "|cffa335ee|Hitem:30019::::::::70:::::|h[Ring of Endless Coils]|h|r", name = "Ring of Endless Coils", quality = 4 },
                })
                GuildOS:Print(L["Test loot frame shown with 3 sample items."])
            end }
        end
        raid[#raid + 1] = { L["Raid Status"], L["Shows current raid tracking status and session count."], function()
            local RT = GuildOS.RaidTracker
            if not RT then return GuildOS:Print(L["|cffFF4444Raid Tracker module is disabled.|r"]) end
            GuildOS:Print(string.format(L["Raid Tracker: %d sessions recorded. Currently %s."], RT:GetTotalSessions(),
                RT.trackingActive and "|cff00ff00" .. L["tracking"] .. "|r" or "|cffFF4444" .. L["not tracking"] .. "|r"))
            if RT.currentRaid then GuildOS:Print(L["Active raid: "] .. (RT.currentRaid.name or L["Unknown"])) end
        end }
        raid[#raid + 1] = { L["Attendance Export"], L["Opens the attendance export window."], function()
            local RT = GuildOS.RaidTracker
            if not RT then return GuildOS:Print(L["|cffFF4444Raid Tracker module is disabled.|r"]) end
            local json, err = RT:ExportForTMB()
            if json then
                GuildOS:ShowExportPopup(L["Attendance Export"], json)
            else
                GuildOS:Print(L["|cffFF4444Export failed:|r "] .. (err or L["No attendance data"]))
            end
        end }
        groups[#groups + 1] = raid

        local diag = { title = L["Checks"] }
        diag[#diag + 1] = { L["Self-test"], L["Runs OutlawOS's own checks and prints the result."], function()
            if GuildOS.SelfTest then GuildOS.SelfTest:Run() end
        end }
        diag[#diag + 1] = { L["Probe the client"], L["Reports what this game client supports."], function()
            if GuildOS.Probe then GuildOS.Probe:Run() end
        end }
        diag[#diag + 1] = { L["Style preview"], L["Shows the addon's colours and controls."], function()
            if GuildOS.Style then GuildOS.Style:ShowPreview() end
        end }
        if GuildOS.ChatLookup then
            diag[#diag + 1] = { L["Chat Lookup history"], L["Pulls older guild chat from the server and reports how far back it goes."], function()
                GuildOS.ChatLookup:Backfill(function(added, oldest)
                    GuildOS:Print(string.format(L["Chat Lookup: pulled %d older guild chat lines from the server, back to %s."],
                        added or 0, oldest and date("%b %d", oldest) or "?"))
                end, false)
            end }
        end
        groups[#groups + 1] = diag
        return groups
    end

    ------------------------------------------------------------------
    -- Notoriety: the guild's levels, the leaderboard (this week and overall) and the latest level-ups.
    ------------------------------------------------------------------
    local function fitLine(head, parts, tail)
        local line = head .. table.concat(parts, ", ") .. (tail or "")
        while #line > 255 and #parts > 1 do
            table.remove(parts)
            line = head .. table.concat(parts, ", ") .. " and more" .. (tail or "")
        end
        return line:sub(1, 255)
    end

    local function paintLevels()
        local E = GuildOS.EKO
        if not (E and E.NotorietyBoard) then
            empty(L["Notoriety is not available"], L["The EKO module did not start."])
            return
        end
        local rows = E:NotorietyBoard()
        local ups = E:LevelUps(7 * 86400)
        table.sort(rows, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.name < b.name end)
        line(L["Notoriety is the points members earn from dungeon runs, different dungeons, levels, Location of the Week finds, guild firsts and Bounty Hunter of the Month. Each level takes more points than the last; the titles run from Fresh Face to Kingpin."])
        toolbar({
            { text = L["Copy top 10"], fn = function()
                local parts = {}
                for i = 1, math.min(10, #rows) do parts[#parts + 1] = string.format("%d. %s (L%d)", i, rows[i].name, rows[i].level) end
                copyText(L["Notoriety top 10"], fitLine("Top Notoriety in the guild: ", parts, ". Keep climbing, Outlaws!"), 120)
            end, disabled = #rows == 0 },
            { text = L["Copy level-ups"], fn = function()
                local parts = {}
                for _, u in ipairs(ups) do parts[#parts + 1] = string.format("%s to level %d", u.name, u.level) end
                copyText(L["Notoriety level-ups"], fitLine("New Notoriety levels this week: ", parts, ". Nicely done!"), 120)
            end, disabled = #ups == 0 },
        })

        head(L["Latest level-ups"], tostring(#ups))
        if #ups == 0 then
            line(L["None yet this week. Level-ups are noticed about every ten minutes while someone has OutlawOS open."])
        else
            local ucols = { { L["Name"], 160 }, { L["New level"], 80 }, { L["Title"], 130 }, { L["When"], 110 } }
            tableHead(ucols)
            for i, u in ipairs(ups) do
                if i > 12 then break end
                tableRow(ucols, { u.name, tostring(u.level), u.title, date("%b %d %H:%M", u.ts) })
            end
        end

        local cols = { { L["#"], 30 }, { L["Name"], 160 }, { L["Level"], 60 }, { L["Title"], 130 }, { L["Score"], 60 } }
        local wk = {}
        for _, r in ipairs(rows) do if r.gain > 0 then wk[#wk + 1] = r end end
        table.sort(wk, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.name < b.name end)
        head(L["This week"], tostring(#wk))
        if #wk == 0 then
            line(L["Nobody has gained Notoriety since the week began."])
        else
            local wcols = { { L["#"], 30 }, { L["Name"], 160 }, { L["Gained"], 70 }, { L["Level"], 60 }, { L["Title"], 130 } }
            tableHead(wcols)
            for i = 1, math.min(10, #wk) do
                local r = wk[i]
                tableRow(wcols, { tostring(i), coloured(r.name, r.m.class), "+" .. r.gain, tostring(r.level), r.title })
            end
        end

        head(L["Overall"], tostring(#rows))
        tableHead(cols)
        for i = 1, math.min(25, #rows) do
            local r = rows[i]
            tableRow(cols, { tostring(i), coloured(r.name, r.m.class), tostring(r.level), r.title, tostring(r.score) })
        end
    end

    -- A quick look at whether this client's pieces are working, plus every built-in self-test, as a checklist.
    local testsState = {}
    local function liveChecks()
        local out = {}
        local function add(name, ok, why) out[#out + 1] = { name = name, ok = ok and true or false, msg = (not ok) and why or nil } end
        add(L["In the guild"], IsInGuild and IsInGuild(), L["This character is not in a guild."])
        add(L["Guild roster loaded"], (GetNumGuildMembers and GetNumGuildMembers() or 0) > 0, L["The roster has no members yet; open the guild window once."])
        add(L["Officer sync available"], GuildOS.SyncService ~= nil, L["The sync service did not start."])
        local CL = GuildOS.ChatLookup
        add(L["Chat Lookup logger running"], CL and CL:CanUse() and CL:DB() ~= nil, L["Your rank does not log chat, or the module did not start."])
        if CL and CL:CanUse() and CL:DB() then add(L["Chat Lookup history fetched"], CL:DB().lastBackfill ~= nil, L["No fetch yet: use Fetch older chat."]) end
        add(L["EKO data present"], GuildOS.EKO ~= nil and GuildOS.EKO:DB() ~= nil, L["The EKO module has no data store."])
        add(L["Raffle readable"], GuildOS.EKO and pcall(function() return GuildOS.EKO:Raffle() end), L["The raffle data could not be read."])
        add(L["Roster log recording"], GuildOS.db and GuildOS.db.rosterLog and #(GuildOS.db.rosterLog.events or {}) > 0, L["No joins or promotions recorded yet."])
        return out
    end

    local function paintChecklist()
        head(L["Checklist"])
        toolbar({
            { text = L["Run all checks"], fn = function()
                local res, pass, fail = {}, 0, 0
                for _, r in ipairs(liveChecks()) do res[#res + 1] = r end
                if GuildOS.SelfTest and GuildOS.SelfTest.Collect then
                    local cases = GuildOS.SelfTest:Collect()
                    for _, r in ipairs(cases) do res[#res + 1] = r end
                end
                for _, r in ipairs(res) do if r.ok then pass = pass + 1 else fail = fail + 1 end end
                testsState.results, testsState.pass, testsState.fail, testsState.at = res, pass, fail, GetServerTime()
                paint()
            end },
        })
        if not testsState.results then
            line(L["Press Run all checks to test this client: the guild, sync and chat pieces first, then every built-in self-test."])
            return
        end
        line(string.format(L["%d passed, %d failed (%s)"], testsState.pass, testsState.fail, date("%H:%M", testsState.at)),
            testsState.fail > 0 and C.danger or C.ok)
        -- Failures first, so the thing to fix is at the top.
        local shown = 0
        for _, r in ipairs(testsState.results) do
            if not r.ok then
                line("|cffFF4444[FAIL]|r " .. r.name .. (r.msg and (": " .. tostring(r.msg)) or ""))
            end
        end
        for _, r in ipairs(testsState.results) do
            if r.ok then
                shown = shown + 1
                if shown <= 40 then line("|cff66dd66[OK]|r " .. r.name, C.textSoft) end
            end
        end
        if shown > 40 then line(string.format(L["and %d more passed"], shown - 40), C.textSoft) end
    end

    local function paintTests()
        if not GuildOS:IsOfficer() then
            empty(L["Officers only"], L["The tests are for officers."])
            return
        end
        paintChecklist()
        line(L["Simulate features to preview how they work. No data is sent to raid or guild chat."])
        for _, g in ipairs(testGroups()) do
            head(g.title)
            for _, t in ipairs(g) do
                toolbar({ { text = t[1], fn = function() GuildOS:SafeCall(t[3]) end } })
                y = y - GAP + 2
                line(t[2])
            end
        end
    end

    -- MOTD / Info: the editor from UI/ManagementPanel.lua fills the page in place of the scroll.
    local function paintMotd()
        if not motdHost and GuildOS.BuildMotdSub then
            motdHost = CreateFrame("Frame", nil, parent)
            motdHost:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -UI.GAP)
            motdHost:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -(10 + UI.GAP), 10)
            local ok, res = pcall(GuildOS.BuildMotdSub, motdHost)
            if ok then motdRefresh = res else GuildOS:Print("OutlawOS MOTD: " .. tostring(res)) end
        end
        if motdRefresh then GuildOS:SafeCall(motdRefresh) end
    end

    local PAINTERS = { motd = paintMotd, promote = paintPromote, inactive = paintInactive, dates = paintDates, lotw = paintLotw,
        bounty = paintBounty, health = paintHealth, chat = paintChat, tests = paintTests, levels = paintLevels }

    -- The tabs in view: Chat Lookup only for the ranks that may use it.
    local function flowTabs()
        local list = {}
        local allowed = GuildOS.ChatLookup and GuildOS.ChatLookup:CanUse()
        for _, t in ipairs(SUBS) do
            local btn = subTabs[t.key]
            if btn then
                if (t.key == "chat" and not allowed) or (t.key == "tests" and not GuildOS:IsOfficer()) then btn:Hide() else btn:Show(); list[#list + 1] = btn end
            end
        end
        UI:FlowBar(bar, list, { gap = 4, rowGap = 4, rowH = TAB_H })
    end

    paint = function()
        if not parent:IsVisible() then return end
        releaseAll()
        if emptyState then emptyState:Hide() end
        if chatUI then chatUI.name:Hide(); chatUI.go:Hide(); chatUI.words:Hide() end
        local onMotd = parent.activeSub == "motd" and not isDashUp()
        if motdHost then motdHost:SetShown(onMotd) end
        if onMotd then
            scroll:Hide(); motdWas = true
        elseif motdWas then
            motdWas = false
            if not isDashUp() then scroll:Show() end
        end
        local w = scroll:GetWidth() or 0
        width = (w > 1 and w or 400) - UI.SCROLL_GUTTER
        content:SetWidth(width)
        flowTabs()
        y = 0
        local painter = PAINTERS[parent.activeSub] or paintPromote
        painter()
        content:SetHeight(math.max(1, y + 8))
    end

    local function selectSub(key)
        local known = false
        for _, t in ipairs(SUBS) do known = known or t.key == key end
        if key == "chat" and not (GuildOS.ChatLookup and GuildOS.ChatLookup:CanUse()) then known = false end
        if key == "tests" and not GuildOS:IsOfficer() then known = false end
        parent.activeSub = known and key or SUBS[1].key
        for k, btn in pairs(subTabs) do btn:SetActive(k == parent.activeSub) end
        scroll:SetVerticalScroll(0)
        GuildOS:SafeCall(paint)
    end
    parent.SelectSub = selectSub

    for _, t in ipairs(SUBS) do
        local btn = UI:CreateTab(bar, t.label, TAB_MIN_W, true)
        btn:SetWidth(math.max(TAB_MIN_W, math.ceil(btn.label:GetStringWidth()) + TAB_PAD))
        btn:SetScript("OnClick", function() selectSub(t.key) end)
        subTabs[t.key] = btn
        subList[#subList + 1] = btn
    end
    flowTabs()

    parent:SetScript("OnShow", function() selectSub(parent.activeSub or "promote") end)
    local since = 0
    parent:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 30 then return end
        since = 0
        GuildOS:SafeCall(paint)
    end)
    UI:MakeResponsive(parent, function(_, w)
        bar:SetWidth(math.max(TAB_MIN_W, w - 20))
        GuildOS:SafeCall(paint)
    end)
    ----------------------------------------------------------------
    -- The art version (OutlawOS look, the Toolkit mockup): a landing page of cards. The header banner, a row
    -- of buttons that open each report in full (with Back to Toolkit), and cards for Promotions, Inactive,
    -- Location of the Week judging, Bounty History, Health, Chat Lookup and Quick Access (View Full Toolkit,
    -- which also holds Tests). The full reports are the plain ones above, unchanged.
    ----------------------------------------------------------------
    if not only and GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.Art.Ornate then
        local okArt, artRes = pcall(function()
        local Art = GuildOS.Art
        local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.70, 0.66, 0.58 },
            CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 },
            YEL = { 0.98, 0.80, 0.30 }, RED = { 0.95, 0.32, 0.27 } }
        local dash = CreateFrame("Frame", nil, parent); dash:SetAllPoints()
        local function T(par, size, col, kind, justify)
            local fs = par:CreateFontString(nil, "OVERLAY")
            if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
            if col then fs:SetTextColor(col[1], col[2], col[3]) end
            fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
            fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
            return fs
        end
        local function abtn(par, label, w, h, gold, onClick)
            local b = CreateFrame("Button", nil, par); b:SetSize(w or 110, h or 30)
            b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(gold and "ld_btn_gold" or "ld_btn_dark")); b.face:SetAllPoints()
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
            b.label = T(b, 14, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
            function b:Fit(minW) self:SetWidth(math.max(minW or 60, math.ceil(self.label:GetStringWidth() or 40) + 28)) end
            function b:SetFace(g) self.face:SetTexture(Art.Tex(g and "ld_btn_gold" or "ld_btn_dark")) end
            if onClick then b:SetScript("OnClick", onClick) end
            b:Fit(w)
            return b
        end
        local function icon(par, path, size)
            local t = par:CreateTexture(nil, "ARTWORK"); t:SetTexture(path); t:SetSize(size or 32, size or 32); t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            return t
        end
        local function card(title, iconPath, sub)
            local c = Art.Ornate(dash, 22)
            c.ic = icon(c, iconPath, 32); c.ic:SetPoint("TOPLEFT", 16, -14)
            c.title = T(c, 18, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 58, -14); c.title:SetText(title)
            if sub then c.sub = T(c, 13, K.IVORY); c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3); c.sub:SetText(sub) end
            return c
        end
        local function rule(par)
            local r = par:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.85, 0.66, 0.30, 0.22); r:SetHeight(1)
            return r
        end
        -- A small table: cols = { label, fraction }; rows are clickable when `onPick` is set.
        local function grid(par, top, cols, rowH, nRows, onPick)
            local g = { cols = cols, rowH = rowH or 21, rows = {}, par = par, top = top }
            g.head = CreateFrame("Frame", nil, par); g.head:SetHeight(18)
            g.hl = {}
            for i, c in ipairs(cols) do g.hl[i] = T(g.head, 13, K.SOFT); g.hl[i]:SetText(c[1]) end
            g.rule = rule(par)
            for i = 1, nRows do
                local r = CreateFrame("Button", nil, par); r:SetHeight(g.rowH)
                r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
                r.sel = r:CreateTexture(nil, "BORDER"); r.sel:SetAllPoints(); r.sel:SetColorTexture(0.98, 0.80, 0.42, 0.12); r.sel:Hide()
                r.cells = {}
                for ci in ipairs(cols) do r.cells[ci] = T(r, 13, K.IVORY) end
                if onPick then r:SetScript("OnClick", function(self) onPick(self.data) end) end
                g.rows[i] = r
            end
            function g:Place(left, right)
                self.head:ClearAllPoints(); self.head:SetPoint("TOPLEFT", self.par, "TOPLEFT", left, -self.top); self.head:SetPoint("TOPRIGHT", self.par, "TOPRIGHT", -right, -self.top)
                self.rule:ClearAllPoints(); self.rule:SetPoint("TOPLEFT", self.head, "BOTTOMLEFT", 0, -2); self.rule:SetPoint("TOPRIGHT", self.head, "BOTTOMRIGHT", 0, -2)
                local w = math.max(100, self.head:GetWidth())
                for i, c in ipairs(self.cols) do
                    local x2 = self.cols[i + 1] and self.cols[i + 1][2] or 1
                    self.hl[i]:ClearAllPoints(); self.hl[i]:SetPoint("LEFT", self.head, "LEFT", c[2] * w, 0); self.hl[i]:SetWidth((x2 - c[2]) * w - 4)
                end
                for ri, r in ipairs(self.rows) do
                    r:ClearAllPoints(); r:SetPoint("TOPLEFT", self.head, "BOTTOMLEFT", 0, -5 - (ri - 1) * self.rowH); r:SetPoint("TOPRIGHT", self.head, "BOTTOMRIGHT", 0, -5 - (ri - 1) * self.rowH)
                    for i, c in ipairs(self.cols) do
                        local x2 = self.cols[i + 1] and self.cols[i + 1][2] or 1
                        r.cells[i]:ClearAllPoints(); r.cells[i]:SetPoint("LEFT", r, "LEFT", c[2] * w, 0)
                        r.cells[i]:SetWidth(r.span and i == 1 and w or ((x2 - c[2]) * w - 4))
                    end
                end
            end
            function g:Fill(data, selected)
                for i, r in ipairs(self.rows) do
                    local d = data[i]
                    r.data = d
                    if d then
                        r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0)
                        for ci = 1, #self.cols do
                            local col = d.colors and d.colors[ci] or K.IVORY
                            r.cells[ci]:SetText(d.texts[ci] or ""); r.cells[ci]:SetTextColor(col[1], col[2], col[3])
                        end
                        r.span = d.span
                        r.sel:SetShown(selected ~= nil and d.key == selected)
                        r:Show()
                    else r:Hide() end
                end
            end
            return g
        end

        ------------------------------------------------------------ header + report buttons
        local head = Art.Ornate(dash, 22)
        local hIc = icon(head, "Interface\\Icons\\INV_Misc_Wrench_01", 40); hIc:SetPoint("LEFT", 18, 0)
        local hT = T(head, 28, K.HEAD, "serifBold"); hT:SetPoint("LEFT", hIc, "RIGHT", 14, 0); hT:SetText(L["TOOLKIT"])
        local hS = T(head, 16, K.IVORY); hS:SetPoint("LEFT", hT, "RIGHT", 30, -1); hS:SetText(L["Reports, rosters and tools for the Inner Circle."])
        local back = abtn(parent, L["Back to Toolkit"], 150, 26, true)
        back:SetPoint("TOPRIGHT", -10, -8); back:Hide()
        local refreshDash
        local function openFull(key)
            dash:Hide(); bar:Show(); scroll:Show(); back:Show()
            selectSub(key or parent.activeSub or "promote")
        end
        isDashUp = function() return dash:IsShown() end
        local function showDash()
            if motdHost then motdHost:Hide() end
            bar:Hide(); scroll:Hide(); back:Hide(); dash:Show()
            if refreshDash then GuildOS:SafeCall(refreshDash) end
        end
        back:SetScript("OnClick", showDash)
        local tabBtns = {}
        for _, t in ipairs(SUBS) do
            if t.key ~= "tests" then
                local b = abtn(dash, t.label, 100, 34, false, function() openFull(t.key) end)
                b.key = t.key
                tabBtns[#tabBtns + 1] = b
            end
        end

        ------------------------------------------------------------ promotions
        local pick
        local promo = card(L["PROMOTIONS"], "Interface\\Icons\\Spell_ChargePositive", L["Recruits ready for their next rank."])
        promo.total = T(promo, 15, K.CREAM, "serifBold", "RIGHT")
        local waveB = abtn(promo, L["Copy Wave Post"], 140, 30, false, function()
            local text = GuildOS.EKO and GuildOS.EKO.WaveText and GuildOS.EKO:WaveText()
            if text then copyText(L["Promotion wave"], text, 360) else GuildOS:Print(L["Promote someone first: the wave post lists who was promoted."]) end
        end)
        local pG = grid(promo, 64, { { L["Name"], 0 }, { L["Rank"], 0.24 }, { L["Days"], 0.36 }, { L["Levels"], 0.44 }, { L["Clears"], 0.55 },
            { L["Why"], 0.64 }, { L["Sponsor"], 0.82 } }, 23, 5, function(d) if d then pick = d.e; refreshDash() end end)
        local pAll = abtn(promo, "", 120, 30, false, function() openFull("promote") end)
        local pNote = T(promo, 12, K.SOFT); pNote:SetWordWrap(true)
        pNote:SetText(L["Click a row, then Steps or Whisper. Rank changes are made in the Blizzard guild window."])
        local stepsB = abtn(promo, L["Steps"], 90, 30, true, function() if pick then copyText(L["Promotion steps"], TK():Steps(pick), 280) end end)
        local whispB = abtn(promo, L["Whisper"], 90, 30, true, function() if pick then whisperTo(pick.name) end end)

        ------------------------------------------------------------ inactive
        local inact = card(L["INACTIVE"], "Interface\\Icons\\INV_Misc_PocketWatch_01", L["Members offline the longest."])
        local daysB = abtn(inact, "", 130, 30, false, function()
            local T2 = TK():DB()
            local steps = TK().INACTIVE_STEPS or { 7, 14, 21, 30, 60, 90 }
            local nextDays = steps[1]
            for i, d in ipairs(steps) do if d == T2.inactiveDays then nextDays = steps[i % #steps + 1] end end
            T2.inactiveDays = nextDays
            refreshDash()
        end)
        local iG = grid(inact, 64, { { L["Name"], 0 }, { L["Rank"], 0.30 }, { L["Last Online"], 0.50 }, { L["Days"], 0.70 }, { L["Note"], 0.80 } }, 23, 5)
        local iAll = abtn(inact, "", 120, 30, false, function() openFull("inactive") end)
        local iWarn = icon(inact, "Interface\\DialogFrame\\UI-Dialog-Icon-AlertOther", 22)
        local iNote = T(inact, 12, K.SOFT); iNote:SetWordWrap(true)
        iNote:SetText(L["Anyone with a note of \"away\" or \"vacation\" is flagged so you don't contact them."])

        ------------------------------------------------------------ lotw judging
        local lotw = card(L["LOCATION OF THE WEEK JUDGING"], "Interface\\Icons\\INV_Misc_Map_01", L["Review submissions and manage prizes."])
        lotw.mail = T(lotw, 14, K.GOLD, nil, "RIGHT")
        local edB = abtn(lotw, L["Open Editor"], 110, 30, false, function() if GuildOS.EKO then GuildOS.EKO:EditLotw() end end)
        local lG = grid(lotw, 64, { { "#", 0 }, { L["Location"], 0.06 }, { L["Submitted By"], 0.40 }, { L["Status"], 0.72 } }, 21, 5)
        local lAll = abtn(lotw, "", 160, 28, false, function() openFull("lotw") end)
        local lChk = T(lotw, 13, K.CREAM, nil, "CENTER")
        local lChkB = abtn(lotw, L["View Checklist"], 120, 28, false, function() openFull("lotw") end)

        ------------------------------------------------------------ bounty history
        local bh = card(L["BOUNTY HISTORY"], "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", L["Past Bounty Board weeks."])
        local bhAll = abtn(bh, L["View All"], 100, 30, false, function() openFull("bounty") end)
        local bG = grid(bh, 64, { { L["Week"], 0 }, { L["Dungeons"], 0.30 }, { L["Runs"], 0.46 }, { L["Outlaws"], 0.58 }, { L["Top Clearer"], 0.72 } }, 26, 4)

        ------------------------------------------------------------ health / chat / quick access
        local health = card(L["HEALTH"], "Interface\\Icons\\Spell_Holy_Renew", L["Addon sync and backup status."])
        local hL = {}
        for i = 1, 4 do hL[i] = T(health, 12, K.IVORY) end
        local hDots = {}
        for i = 1, 4 do local d = health:CreateTexture(nil, "ARTWORK"); d:SetSize(9, 9); d:SetTexture("Interface\\Buttons\\WHITE8x8"); hDots[i] = d end
        local hB = abtn(health, L["View Version List"], 140, 30, false, function() openFull("health") end)
        local chat = card(L["CHAT LOOKUP"], "Interface\\Icons\\INV_Misc_Spyglass_03", L["Search a member's chat record."])
        local cBox = CreateFrame("EditBox", nil, chat); cBox:SetSize(220, 30); cBox:SetAutoFocus(false); cBox:SetTextInsets(10, 10, 0, 0)
        cBox:SetFontObject(ChatFontNormal or GameFontHighlight)
        local cbg = cBox:CreateTexture(nil, "BACKGROUND"); cbg:SetTexture(Art.Tex("tv_input")); cbg:SetAllPoints()
        cBox.hint = T(cBox, 13, K.SOFT); cBox.hint:SetPoint("LEFT", 10, 0); cBox.hint:SetText(L["Enter member name..."])
        cBox:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
        cBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local function chatSearch()
            local q = strtrim(cBox:GetText() or "")
            cBox:ClearFocus()
            -- Chat Lookup lives on Inner Circle > Admin now; it opens there and runs the search.
            if GuildOS.OpenChatLookup then GuildOS.OpenChatLookup(q) else openFull("chat") end
        end
        cBox:SetScript("OnEnterPressed", chatSearch)
        local cGo = abtn(chat, L["Search"], 90, 30, true, chatSearch)
        local cNo = T(chat, 13, K.SOFT)
        local qa = card(L["QUICK ACCESS"], "Interface\\Icons\\INV_Feather_05", L["Need something else?"])
        local qaB = abtn(qa, L["View Full Toolkit"], 150, 32, false, function() openFull(parent.activeSub or "promote") end)

        ------------------------------------------------------------ layout
        local function layoutDash()
            local W, H = dash:GetWidth(), dash:GetHeight()
            if not W or W < 300 or not H or H < 300 then return end
            local G = 10
            head:ClearAllPoints(); head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(58)
            local x = 8
            local per = math.floor((W - 16 - (#tabBtns - 1) * 6) / #tabBtns)
            for _, b in ipairs(tabBtns) do b:ClearAllPoints(); b:SetWidth(per); b:SetPoint("TOPLEFT", dash, "TOPLEFT", x, -66); x = x + per + 6 end
            local top = 66 + 34 + G
            local half = math.floor((W - G) / 2)
            local bottomH = 110
            local avail = H - top - bottomH - 2 * G
            local r1 = math.floor(avail * 0.54)
            local r2 = avail - r1
            promo:ClearAllPoints(); promo:SetPoint("TOPLEFT", 0, -top); promo:SetSize(half, r1)
            inact:ClearAllPoints(); inact:SetPoint("TOPRIGHT", 0, -top); inact:SetSize(W - G - half, r1)
            lotw:ClearAllPoints(); lotw:SetPoint("TOPLEFT", 0, -(top + r1 + G)); lotw:SetSize(half, r2)
            bh:ClearAllPoints(); bh:SetPoint("TOPRIGHT", 0, -(top + r1 + G)); bh:SetSize(W - G - half, r2)
            local third = math.floor((W - 2 * G) / 3)
            health:ClearAllPoints(); health:SetPoint("BOTTOMLEFT", 0, 0); health:SetSize(third, bottomH)
            chat:ClearAllPoints(); chat:SetPoint("BOTTOMLEFT", health, "BOTTOMRIGHT", G, 0); chat:SetSize(third, bottomH)
            qa:ClearAllPoints(); qa:SetPoint("BOTTOMRIGHT", 0, 0); qa:SetSize(W - 2 * (third + G), bottomH)
            -- promotions
            promo.total:ClearAllPoints(); promo.total:SetPoint("RIGHT", waveB, "LEFT", -16, 0)
            waveB:ClearAllPoints(); waveB:SetPoint("TOPRIGHT", -16, -14)
            pG:Place(18, 18)
            pAll:ClearAllPoints(); pAll:SetPoint("BOTTOMLEFT", 18, 14)
            whispB:ClearAllPoints(); whispB:SetPoint("BOTTOMRIGHT", -18, 14)
            stepsB:ClearAllPoints(); stepsB:SetPoint("RIGHT", whispB, "LEFT", -10, 0)
            pNote:ClearAllPoints(); pNote:SetPoint("LEFT", pAll, "RIGHT", 16, 0); pNote:SetPoint("RIGHT", stepsB, "LEFT", -12, 0)
            -- inactive
            daysB:ClearAllPoints(); daysB:SetPoint("TOPRIGHT", -16, -14)
            iG:Place(18, 18)
            iAll:ClearAllPoints(); iAll:SetPoint("BOTTOMLEFT", 18, 14)
            iWarn:ClearAllPoints(); iWarn:SetPoint("LEFT", iAll, "RIGHT", 16, 0)
            iNote:ClearAllPoints(); iNote:SetPoint("LEFT", iWarn, "RIGHT", 8, 0); iNote:SetPoint("RIGHT", inact, "RIGHT", -18, 0)
            -- lotw
            edB:ClearAllPoints(); edB:SetPoint("TOPRIGHT", -16, -14)
            lotw.mail:ClearAllPoints(); lotw.mail:SetPoint("RIGHT", edB, "LEFT", -14, 0)
            lG:Place(18, 18)
            lAll:ClearAllPoints(); lAll:SetPoint("BOTTOMLEFT", 18, 12)
            lChkB:ClearAllPoints(); lChkB:SetPoint("BOTTOMRIGHT", -18, 12)
            lChk:ClearAllPoints(); lChk:SetPoint("RIGHT", lChkB, "LEFT", -14, 0)
            -- bounty
            bhAll:ClearAllPoints(); bhAll:SetPoint("TOPRIGHT", -16, -14)
            bG:Place(18, 18)
            -- health
            for i = 1, 4 do
                local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
                hDots[i]:ClearAllPoints(); hDots[i]:SetPoint("TOPLEFT", health, "TOPLEFT", 20 + col * 150, -62 - row * 20)
                hL[i]:ClearAllPoints(); hL[i]:SetPoint("LEFT", hDots[i], "RIGHT", 6, 0); hL[i]:SetWidth(130)
            end
            hB:ClearAllPoints(); hB:SetPoint("BOTTOMRIGHT", -16, 14)
            -- chat
            cBox:ClearAllPoints(); cBox:SetPoint("BOTTOMLEFT", 18, 16); cBox:SetWidth(math.max(120, third - 36 - 100))
            cGo:ClearAllPoints(); cGo:SetPoint("LEFT", cBox, "RIGHT", 8, 0)
            cNo:ClearAllPoints(); cNo:SetPoint("BOTTOMLEFT", 18, 22)
            qaB:ClearAllPoints(); qaB:SetPoint("BOTTOMRIGHT", -18, 16)
        end
        dash:SetScript("OnSizeChanged", layoutDash)

        ------------------------------------------------------------ fill
        local function fmtWeek(ws)
            return date("%b %d", ws) .. " \226\128\147 " .. date("%b %d", ws + 6 * 86400)
        end
        refreshDash = function()
            if not dash:IsShown() then return end
            local tk = TK()
            if not tk then return end
            -- promotions
            local list = tk:PromotionQueue()
            promo.total:SetText(#list .. " total")
            if pick then
                local still = false
                for _, e in ipairs(list) do if e.name == pick.name then pick = e; still = true end end
                if not still then pick = nil end
            end
            pick = pick or list[1]
            local pd = {}
            for i = 1, math.min(5, #list) do
                local e = list[i]
                pd[i] = { key = e.name, e = e, texts = { coloured(e.name, e.class), e.rank or "", tostring(e.days or 0),
                    e.gained and string.format("+%d (%d)", e.gained, e.level or 0) or tostring(e.level or ""), tostring(e.clears or 0),
                    table.concat(e.why, ", "), e.sponsor or L["Unclaimed"] }, colors = { [7] = K.SOFT } }
            end
            if #pd == 0 then pd[1] = { texts = { L["Nobody is ready right now."] }, colors = { K.SOFT }, span = true } end
            pG:Fill(pd, pick and pick.name)
            pAll.label:SetText(string.format(L["View All (%d)"], #list) .. "  >"); pAll:Fit(110)
            stepsB:SetEnabled(pick ~= nil); whispB:SetEnabled(pick ~= nil)
            -- inactive
            local T2 = tk:DB()
            T2.inactiveDays = T2.inactiveDays or 14
            daysB.label:SetText(string.format(L["Show: %d+ days"], T2.inactiveDays)); daysB:Fit(120)
            local ia = tk:Inactive(T2.inactiveDays, false)
            local id = {}
            for i = 1, math.min(5, #ia) do
                local m = ia[i]
                local note = m.away and (m.leave and L["On leave"] or (m.why ~= "" and m.why or L["Away"])) or (m.why ~= "" and m.why or "\226\128\148")
                id[i] = { texts = { coloured(m.name, m.class), m.rank or "", date("%b %d", (GetServerTime and GetServerTime() or time()) - m.days * 86400),
                    tostring(m.days), note }, colors = { [5] = m.away and K.GREEN or K.SOFT } }
            end
            if #id == 0 then id[1] = { texts = { L["Nobody has been away that long."] }, colors = { K.SOFT }, span = true } end
            iG:Fill(id)
            iAll.label:SetText(string.format(L["View All (%d)"], #ia) .. "  >"); iAll:Fit(110)
            -- lotw judging
            local entries = tk:LotwEntries()
            local unmailed = tk:Unmailed()
            lotw.mail:SetText(string.format(L["Prizes to mail: %d"], #unmailed))
            local ld, missing = {}, 0
            local TIER = { easy = "Easy", medium = "Medium", hard = "Hard" }
            for i, e in ipairs(entries) do
                local miss = tk:Missing(e)
                if #miss > 0 then missing = missing + 1 end
                if i <= 5 then
                    local status, sc
                    if e.mailed then status, sc = "Mailed", K.GREEN
                    elseif #miss == 0 then status, sc = "Approved", K.GREEN
                    else status, sc = "Pending", K.YEL end
                    ld[i] = { texts = { tostring(i), (TIER[e.tier] or e.tier) .. "  \194\183  " .. (e.place == 1 and "1st" or e.place == 2 and "2nd" or e.place == 3 and "3rd" or (e.place .. "th")),
                        e.name, status }, colors = { K.SOFT, K.CREAM, K.IVORY, sc } }
                end
            end
            if #ld == 0 then ld[1] = { texts = { "", L["No finders listed yet this week."] }, colors = { K.SOFT, K.SOFT } } end
            lG:Fill(ld)
            lAll.label:SetText(string.format(L["View All Submissions (%d)"], #entries) .. "  >"); lAll:Fit(150)
            lChk:SetText(string.format(L["Checklist: %d missing  |  %d to mail"], missing, #unmailed))
            -- bounty history
            local hist = tk:BountyHistory(4)
            local bd = {}
            for i, rec in ipairs(hist) do
                local nd = 0
                for _ in pairs(rec.dungeons or {}) do nd = nd + 1 end
                bd[i] = { texts = { fmtWeek(rec.week), tostring(nd), tostring(rec.runs or 0), tostring(rec.people or 0), rec.top or "\226\128\148" },
                    colors = { K.CREAM, K.IVORY, K.IVORY, K.IVORY, K.GOLD } }
            end
            if #bd == 0 then bd[1] = { texts = { L["No board clears logged yet."] }, colors = { K.SOFT }, span = true } end
            bG:Fill(bd)
            -- health
            local rep = tk:SyncReport()
            local lastSync = math.max(rep.lastSend or 0, rep.lastRecv or 0)
            local nowT = GetServerTime and GetServerTime() or time()
            local good = lastSync > 0 and (nowT - lastSync) < 1800
            local behind = 0
            for _, p in ipairs(rep.people or {}) do if p.behind then behind = behind + 1 end end
            local snaps = GuildOS.Backup and GuildOS.Backup:Snapshots() or {}
            local lastSnap = snaps[1] and snaps[1].ts
            local noLeader = 0
            local E = GuildOS.EKO
            if E and E.PatchUsers and E.Roster then
                local seen = {}
                for _, u in ipairs(E:PatchUsers()) do seen[(u.name or ""):match("^([^-]+)") or u.name] = true end
                for nm in pairs(E:Roster()) do
                    if E:IsLeader(nm) and not seen[nm] then noLeader = noLeader + 1 end
                end
            end
            local H2 = {
                { good and K.GREEN or K.YEL, good and L["Sync: All good"] or L["Sync: quiet"] },
                { behind > 0 and K.RED or K.GREEN, string.format(L["Members behind: %d"], behind) },
                { lastSnap and K.GREEN or K.YEL, lastSnap and (L["Last backup: "] .. date("%b %d", lastSnap)) or L["No backup yet"] },
                { noLeader > 0 and K.RED or K.GREEN, string.format(L["Leaders not installed: %d"], noLeader) },
            }
            for i = 1, 4 do hDots[i]:SetVertexColor(H2[i][1][1], H2[i][1][2], H2[i][1][3]); hL[i]:SetText(H2[i][2]) end
            -- chat lookup access
            local canChat = GuildOS.ChatLookup and GuildOS.ChatLookup:CanUse()
            cBox:SetShown(canChat and true or false); cGo:SetShown(canChat and true or false)
            cNo:SetShown(not canChat); cNo:SetText(L["Officers, the Co-GM and the Guild Master only."])
            for _, b in ipairs(tabBtns) do b:SetShown(b.key ~= "chat" or canChat and true or false) end
            layoutDash()
        end

        -- The landing page is the dashboard; the full reports open from it.
        bar:Hide(); scroll:Hide()
        parent:HookScript("OnShow", function() if dash:IsShown() then bar:Hide(); scroll:Hide(); GuildOS:SafeCall(refreshDash) end end)
        parent.SelectSub = function(key) openFull(key) end
        return function()
            if dash:IsShown() then GuildOS:SafeCall(refreshDash) else selectSub(parent.activeSub or "promote") end
        end
        end)
        if okArt and artRes then return artRes end
        if not okArt then GuildOS:Print("OutlawOS Toolkit (art): " .. tostring(artRes)) end
    end
    -- A single-page panel (Chat Lookup on Admin) can be told to look someone up.
    if only == "chat" then
        parent.Search = function(q)
            selectSub("chat")
            if q and q ~= "" then
                local ui = ensureChatUI()
                if ui then ui.name:SetText(q); GuildOS:SafeCall(doSearch) end
            end
        end
    end
    -- Inner Circle calls this when the sub-tab is shown.
    return function() selectSub(parent.activeSub or SUBS[1].key) end
end
