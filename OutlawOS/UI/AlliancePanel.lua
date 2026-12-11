----------------------------------------------------------------------
-- Guild OS - Alliance panel
-- The Alliance tab: who is federated with us, how fresh their data is, and the
-- officer controls for the pact. Two sub-tabs: Overview and Manage.
--
-- Rule 10: no business logic here. Everything is rendered from
-- Alliance:Summary() / Alliance:CanAdminister(); actions call module methods.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C  = GuildOS.Colors
local L  = GuildOS.L

local ROW_H = 22
local TAB_H = 28        -- UI:CreateTab's fixed height
local TAB_MIN_W = 80    -- narrowest a sub-tab may be drawn
local TAB_PAD = 20      -- label padding inside a sub-tab

-- Wrapped hint texts whose width has to follow the panel rather than the
-- fixed 460px they used to assume. Collected per CreateAlliancePanel call
-- (the builder runs once per container), so the expanded-mode tab and the
-- floating window never fight over one shared list.
local flexHints = nil
local function addFlexHint(fs)
    if flexHints then flexHints[#flexHints + 1] = fs end
end

local function ALLY() return GuildOS.Alliance end

-- Explicit Show/Hide instead of SetShown: everywhere else in this codebase
-- SetShown is only ever called on Frames, and these groups mix in FontStrings
-- and Textures. Show/Hide is defined on every region, so this cannot surprise.
local function setShown(widget, cond)
    if cond then widget:Show() else widget:Hide() end
end

local function clear(child)
    for _, c in pairs({ child:GetChildren() }) do c:Hide() end
    for _, r in pairs({ child:GetRegions() }) do r:Hide() end
end

-- The shared field (#371). Its own Escape, focus and hint handlers are hooks, so callers may set
-- OnEnterPressed but hook anything else.
local function makeInput(parent, width, opts)
    return UI:CreateInput(parent, width, 24, opts)
end

-- A colour token as the hex an inline |c code takes: secondary text inside a line keeps the palette
-- instead of a hard-coded grey (#371).
local function hex(c)
    return string.format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

-- Room over a later section title for the rule UI:CreateSectionTitle draws 12px above it, and the
-- height a title takes with the gap under it (#371).
local SECTION_ABOVE, TITLE_H = 20, 24

-- A scroll frame filling `holder` and reaching UI.SCROLL_GUTTER past its right edge: the child stops
-- that gutter short (BindScrollChildWidth), so the content ends where the screen's other lines do and
-- the bar sits in the margin, not over the content (#371).
local function fillScroll(scroll, content)
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", UI.SCROLL_GUTTER, 0)
    UI:BindScrollChildWidth(scroll, content)
end

-- Sizes for the redesigned Overview: one allied guild's card, one upcoming event row.
local CARD_H = 78
local EVENT_H = 26

-- A flat coloured square, used for status dots.
local function square(parent, size, r, g, b)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetColorTexture(r, g, b, 1)
    return t
end

-- A 3px strip down the left edge of a card or row, in that guild's own colour.
local function guildStrip(parent, guildName)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMLEFT", 0, 0)
    t:SetWidth(3)
    t:SetColorTexture(GuildOS.Alliance.GuildColor(guildName))
    return t
end

-- "1 guild, 4 members" rather than "1 guilds, 4 members".
local function guildCountText(n, members)
    if n == 1 then return string.format(L["%d guild, %d members"], n, members) end
    return string.format(L["%d guilds, %d members"], n, members)
end

-- Leaders of each allied guild, from the roster held for it, and whether one of them is on the mesh.
local function collectLeaderGuilds(ally)
    local out = {}
    local pact = ally and ally:Get()
    local sync, net = GuildOS.AllianceSync, _G.ChehulNet
    if not (pact and sync and sync._BuildRoster) then return out end
    local mine, now = ally:MyGuildName(), time()
    local peers = (net and net.Peers and net:Peers()) or {}
    local ttl = (net and net.PEER_TTL) or 600
    local own = ally:OwnRoster()
    for guildName in pairs(pact.guilds) do
        if not ally:IsBlocked(guildName) then
            local rows
            if guildName == mine then
                rows = sync._BuildRoster(GuildOS.db.members, sync.ROSTER_CAP, GuildOS.db.altLinks)
            else
                local entry = sync:Remote(guildName, "roster")
                rows = entry and type(entry.data) == "table" and entry.data or {}
            end
            local leaders = {}
            for _, r in ipairs(rows) do
                if r.ld and r.n then
                    local short = r.n:match("^([^-]+)") or r.n
                    local online
                    if guildName == mine then
                        -- Our own guild: the game says who is online, mesh or no mesh.
                        online = own.onlineNames[short] == true
                    else
                        local pe = peers[short]
                        -- 1.51.50: also anyone heard on the alliance channel in the last 15 minutes: a /who stops
                        -- at 50, so in a big guild it misses leaders.
                        local link = GuildOS.AllianceLink
                        local heard = link and link.HeardAt and link:HeardAt(short)
                        online = (pe ~= nil and (now - (pe.ts or 0)) <= ttl)
                            or (GuildOS.AllianceWho and GuildOS.AllianceWho:IsOnline(short))
                            or (heard ~= nil and (((GetServerTime and GetServerTime()) or now) - heard) <= 900) or false
                    end
                    leaders[#leaders + 1] = { name = short, role = r.ld, online = online }
                end
            end
            if #leaders > 0 then
                table.sort(leaders, function(a, b)
                    if a.online ~= b.online then return a.online end
                    return a.name < b.name
                end)
                out[#out + 1] = { guild = guildName, leaders = leaders, mine = guildName == mine }
            end
        end
    end
    table.sort(out, function(a, b) return a.guild < b.guild end)
    return out
end

----------------------------------------------------------------------
-- Overview: the header band, the allied guild table, the blocked list.
----------------------------------------------------------------------
local function BuildOverview(panel)
    local empty = UI:CreateText(panel, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:SetPoint("TOPLEFT", 0, 0)
    empty:SetPoint("RIGHT", 0, 0)
    empty:SetJustifyH("LEFT")
    empty:SetWordWrap(true)

    -- The alliance is the screen's first section (#371): the shared title, no gold and no gold rule.
    local title = UI:CreateSectionTitle(panel, "", true)
    title:SetPoint("TOPLEFT", 0, 0)

    local status = UI:CreateText(panel, "", 11, C.label.r, C.label.g, C.label.b)
    status:SetPoint("TOPLEFT", 0, -22)

    local holder = CreateFrame("Frame", nil, panel)
    holder:SetPoint("TOPLEFT", 0, -36 - UI.GAP)
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    -- CreateScrollFrame does NOT anchor the scroll frame; without this the
    -- content is clipped to 0x0 and renders as nothing, with no error.
    local scroll, content = UI:CreateScrollFrame(holder, "GuildOSAllianceOverviewScroll")
    fillScroll(scroll, content)

    -- A later section's title inside the list, with the room its rule needs above it.
    local function sectionTitle(text, y)
        y = y + SECTION_ABOVE
        local fs = UI:CreateSectionTitle(content, text)
        fs:SetPoint("TOPLEFT", 0, -y)
        return y + TITLE_H
    end

    local function refresh()
        local ally = ALLY()
        local summary = ally and ally:Summary()

        clear(content)

        if not summary then
            title:Hide()
            status:Hide()
            empty:Show()
            empty:SetText(GuildOS:IsOfficer()
                and L["This guild is not in an alliance yet. Use the Manage tab to join or found one."]
                or L["This guild is not in an alliance yet."])
            return
        end

        empty:Hide()
        title:Show()
        status:Show()

        -- The name takes the width it needs; the tag and the size follow it as secondary text (#371).
        title:SetText(string.format("%s  |cff%s[%s]  %s|r",
            summary.name, hex(C.label), summary.tag,
            guildCountText(#summary.guilds, summary.members)))

        local bridgeText = summary.bridge or L["nobody online"]
        if summary.amBridge then
            bridgeText = bridgeText .. " " .. L["(you)"]
        end
        local chanText = summary.connected and L["connected"] or L["not connected"]
        status:SetText(string.format("%s  \194\183  %s %s",
            string.format(L["Bridge: %s"], bridgeText),
            summary.channel or "?", chanText))

        local y = 0
        local cal = GuildOS.Calendar
        local events = (cal and cal.AllianceEvents and cal:AllianceEvents()) or {}
        -- Our own shared events join the alliance's: one list, soonest first.
        for _, ev in ipairs((cal and cal.OwnAllianceEvents and cal:OwnAllianceEvents()) or {}) do
            events[#events + 1] = ev
        end
        table.sort(events, function(a, b) return (a.when or 0) < (b.when or 0) end)
        local leaderGuilds = collectLeaderGuilds(ally)

        -- The next event each allied guild has published, and how many of its leaders are on the mesh.
        local nextByGuild, leadersOn = {}, {}
        for _, ev in ipairs(events) do
            if ev.guild and not nextByGuild[ev.guild] then nextByGuild[ev.guild] = ev end
        end
        for _, lg in ipairs(leaderGuilds) do
            local on = 0
            for _, l in ipairs(lg.leaders) do
                if l.online then on = on + 1 end
            end
            leadersOn[lg.guild] = { on = on, total = #lg.leaders }
        end

        ------------------------------------------------------------------
        -- Schedule conflicts. Only rendered when there is something to say,
        -- so a healthy week costs no vertical space at all.
        ------------------------------------------------------------------
        local conflicts = (cal and cal.AllianceConflicts and cal:AllianceConflicts()) or {}
        if #conflicts > 0 then
            y = sectionTitle(string.format(L["SCHEDULE CONFLICTS (%d)"], #conflicts), y)

            for i = 1, math.min(#conflicts, 6) do
                local c = conflicts[i]
                local mins = math.floor((c.gap or 0) / 60)
                local gapText = mins >= 60
                    and string.format(L["%dh%02d apart"], math.floor(mins / 60), mins % 60)
                    or string.format(L["%dmin apart"], mins)
                local head = UI:CreateText(content, string.format(
                    "%s  %s  |cff%sx|r  %s  |cff%s%s  %s|r",
                    GuildOS:LocalDate("%a %H:%M", c.mine.when), c.mine.title or "?",
                    hex(C.label), c.theirs.title or "?", hex(C.label), c.theirs.guild or "?", gapText),
                    11, C.text.r, C.text.g, C.text.b)
                -- Held by both sides of the list, not sized from its width (#371).
                head:SetPoint("TOPLEFT", 0, -y)
                head:SetPoint("RIGHT", content, "RIGHT", 0, 0)
                head:SetJustifyH("LEFT")
                head:SetWordWrap(false)
                y = y + 15

                local detail
                if c.sharedCount > 0 then
                    detail = string.format(L["%d signed up for both: %s"],
                        c.sharedCount, table.concat(c.shared, ", "))
                else
                    detail = L["nobody in common"]
                end
                local sub = UI:CreateText(content, detail, 10,
                    c.sharedCount > 0 and C.red.r or C.textDim.r,
                    c.sharedCount > 0 and C.red.g or C.textDim.g,
                    c.sharedCount > 0 and C.red.b or C.textDim.b)
                sub:SetPoint("TOPLEFT", 8, -y)
                sub:SetPoint("RIGHT", content, "RIGHT", 0, 0)
                sub:SetJustifyH("LEFT")
                sub:SetWordWrap(false)
                y = y + 17
            end
            y = y + UI.GAP
        end

        ------------------------------------------------------------------
        -- One card per allied guild: identity, freshness, who vouches for it, and what it has
        -- coming up. The table below keeps the exact numbers.
        ------------------------------------------------------------------
        y = sectionTitle(L["ALLIED GUILDS"], y)
        for _, g in ipairs(summary.guilds) do
            local gr, gg, gb = ally.GuildColor(g.name)
            local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
            card:SetHeight(CARD_H)
            card:SetPoint("TOPLEFT", 0, -y)
            card:SetPoint("TOPRIGHT", 0, -y)
            card:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(card),
            })
            card:SetBackdropColor(C.panel.r, C.panel.g, C.panel.b, 1)
            card:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
            guildStrip(card, g.name)

            -- Line 1: the name in the guild's colour, and how many of its members the mesh can see.
            local label = g.name
            if g.isOwner then label = label .. "  " .. L["(owner)"] end
            if g.isMine then label = label .. "  " .. L["(you)"] end
            local nameFs = UI:CreateText(card, label, 13, gr, gg, gb)
            nameFs:SetPoint("TOPLEFT", 14, -10)

            local seenFs = UI:CreateText(card, string.format(g.live and L["%d/%d online"] or L["%d/%d seen"], g.seen, g.members), 11,
                C.textDim.r, C.textDim.g, C.textDim.b)
            seenFs:SetPoint("TOPRIGHT", -10, -12)
            local live = g.seen > 0
            local dot = square(card, 7,
                live and C.online.r or C.offline.r,
                live and C.online.g or C.offline.g,
                live and C.online.b or C.offline.b)
            dot:SetPoint("RIGHT", seenFs, "LEFT", -6, 0)

            -- Line 2: the ambassadors who vouch for it, and when its data last arrived.
            local amb = table.concat(g.ambassadors, ", ")
            local ambFs = UI:CreateText(card, string.format(L["Ambassadors: %s"], amb ~= "" and amb or "-"),
                11, C.textDim.r, C.textDim.g, C.textDim.b)
            ambFs:SetPoint("TOPLEFT", 14, -32)
            ambFs:SetPoint("RIGHT", card, "RIGHT", -150, 0)
            ambFs:SetJustifyH("LEFT")
            ambFs:SetWordWrap(false)

            local ageFs = UI:CreateText(card, g.live and L["live"] or (g.ts and GuildOS:TimeAgo(g.ts) or L["never"]), 11,
                C.textDim.r, C.textDim.g, C.textDim.b)
            ageFs:SetPoint("TOPRIGHT", -10, -32)

            -- Line 3: the next event this guild has published, and how many of its leaders are online.
            local nx = nextByGuild[g.name]
            local nextText = L["No events scheduled"]
            if nx then
                nextText = string.format(L["Next: %s"],
                    string.format("%s  %s", GuildOS:LocalDate("%a %H:%M", nx.when), nx.title or "?"))
            end
            local nextFs = UI:CreateText(card, nextText, 11, C.text.r, C.text.g, C.text.b)
            nextFs:SetPoint("TOPLEFT", 14, -54)
            nextFs:SetPoint("RIGHT", card, "RIGHT", -150, 0)
            nextFs:SetJustifyH("LEFT")
            nextFs:SetWordWrap(false)

            local lo = leadersOn[g.name]
            if lo then
                local leadFs = UI:CreateText(card, string.format(L["%d of %d leaders online"], lo.on, lo.total),
                    11, C.label.r, C.label.g, C.label.b)
                leadFs:SetPoint("TOPRIGHT", -10, -54)
            end

            y = y + CARD_H + 6
        end
        y = y + UI.GAP

        ------------------------------------------------------------------
        -- Allied guilds: the table keeps the exact numbers under the cards (#371).
        ------------------------------------------------------------------
        local COLS = {
            { label = L["GUILD"],       x = 0 },
            { label = L["SEEN"],        x = 200 },
            { label = L["AMBASSADORS"], x = 274 },
            { label = L["LAST SYNC"],   x = 478 },
        }
        local header = UI:CreateTableHeader(content)
        header:SetPoint("TOPLEFT", 0, -y)
        header:SetPoint("TOPRIGHT", 0, -y)
        for _, col in ipairs(COLS) do
            local fs = UI:CreateHeaderText(header, col.label, 10)
            fs:SetPoint("LEFT", col.x, 0)
            fs:SetJustifyH("LEFT")
        end
        y = y + 22

        for i, g in ipairs(summary.guilds) do
            local row = CreateFrame("Frame", nil, content)
            row:SetHeight(ROW_H)
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", 0, -y)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            local rc = (i % 2 == 0) and C.row2 or C.row1
            bg:SetColorTexture(rc.r, rc.g, rc.b, rc.a or 1)

            -- Filled marker when the mesh can see somebody from that guild,
            -- hollow when it cannot. Data never vanishes; it just ages.
            local live = g.seen > 0
            local mark = UI:CreateText(row, live and "*" or "o", 12,
                live and C.online.r or C.offline.r,
                live and C.online.g or C.offline.g,
                live and C.online.b or C.offline.b)
            mark:SetPoint("LEFT", 0, 0)

            -- The owner and you badges live on the card above; here the name stays on one line.
            local nameFs = UI:CreateText(row, g.name, 11, C.text.r, C.text.g, C.text.b)
            nameFs:SetPoint("LEFT", 12, 0)
            nameFs:SetWidth(184)
            nameFs:SetJustifyH("LEFT")
            nameFs:SetWordWrap(false)

            local seenFs = UI:CreateText(row, string.format("%d/%d", g.seen, g.members), 11,
                C.textDim.r, C.textDim.g, C.textDim.b)
            seenFs:SetPoint("LEFT", 200, 0)

            local amb = table.concat(g.ambassadors, ", ")
            local ambFs = UI:CreateText(row, amb, 11, C.textDim.r, C.textDim.g, C.textDim.b)
            ambFs:SetPoint("LEFT", 274, 0)
            ambFs:SetWidth(200)
            ambFs:SetJustifyH("LEFT")
            ambFs:SetWordWrap(false)

            local age = g.live and L["live"] or (g.ts and GuildOS:TimeAgo(g.ts) or L["never"])
            local ageFs = UI:CreateText(row, age, 11, C.textDim.r, C.textDim.g, C.textDim.b)
            ageFs:SetPoint("LEFT", 478, 0)

            row:EnableMouse(true)
            row:SetScript("OnEnter", function()
                bg:SetColorTexture(C.rowHover.r, C.rowHover.g, C.rowHover.b, 1)
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                GameTooltip:AddLine(g.name)
                GameTooltip:AddLine(string.format(
                    L["Seen: %d of %d known members are visible on the presence mesh."],
                    g.seen, g.members), 0.8, 0.8, 0.8, true)
                GameTooltip:AddLine(L["Only players running OutlawOS are counted, so this is a floor, not the real online count."],
                    0.6, 0.6, 0.6, true)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function()
                bg:SetColorTexture(rc.r, rc.g, rc.b, rc.a or 1)
                GameTooltip:Hide()
            end)

            y = y + ROW_H
        end

        ------------------------------------------------------------------
        -- Leaders: each guild's leaders, with a dot for whether one is on OutlawOS right now.
        -- The presence mesh sees Guild OS clients only, so a leader without the addon reads not seen.
        ------------------------------------------------------------------
        if #leaderGuilds > 0 then
            y = y + UI.GAP
            y = sectionTitle(L["LEADERS ONLINE"], y)
            for _, g in ipairs(leaderGuilds) do
                local gr, gg, gb = ally.GuildColor(g.guild)
                local head = UI:CreateText(content,
                    g.guild .. (g.mine and ("  " .. L["(you)"]) or ""), 11, gr, gg, gb)
                head:SetPoint("TOPLEFT", 0, -y)
                y = y + 18
                for _, l in ipairs(g.leaders) do
                    local row = CreateFrame("Frame", nil, content)
                    row:SetHeight(16)
                    row:SetPoint("TOPLEFT", 12, -y)
                    row:SetPoint("TOPRIGHT", 0, -y)

                    local dot = square(row, 7,
                        l.online and C.online.r or C.offline.r,
                        l.online and C.online.g or C.offline.g,
                        l.online and C.online.b or C.offline.b)
                    dot:SetPoint("LEFT", 0, 0)

                    local nameFs = UI:CreateText(row, l.name, 11, C.text.r, C.text.g, C.text.b)
                    nameFs:SetPoint("LEFT", 14, 0)
                    nameFs:SetWidth(150)
                    nameFs:SetJustifyH("LEFT")

                    local roleFs = UI:CreateText(row, l.role, 11, C.textDim.r, C.textDim.g, C.textDim.b)
                    roleFs:SetPoint("LEFT", 170, 0)

                    local stateText = l.online and L["online"] or L["not seen"]
                    local stateFs
                    if l.online then
                        stateFs = UI:CreateText(row, stateText, 11, C.text.r, C.text.g, C.text.b)
                    else
                        stateFs = UI:CreateText(row, stateText, 11, C.textDim.r, C.textDim.g, C.textDim.b)
                    end
                    stateFs:SetPoint("LEFT", 300, 0)

                    y = y + 16
                end
                y = y + 8
            end
        end

        ------------------------------------------------------------------
        -- Upcoming events published by allied guilds, each in its guild's colour, with a slot request.
        ------------------------------------------------------------------
        if #events > 0 then
            y = y + UI.GAP
            y = sectionTitle(L["UPCOMING ALLIANCE EVENTS"], y)

            for i = 1, math.min(#events, 8) do
                local ev = events[i]
                local size = tonumber(ev.size) or GuildOS.Client.defaultRaidSize   -- from another guild
                local full = size > 0 and (ev.yes or 0) >= size
                local when = GuildOS:LocalDate("%a %H:%M", ev.when)

                local row = CreateFrame("Frame", nil, content)
                row:SetHeight(EVENT_H)
                row:SetPoint("TOPLEFT", 0, -y)
                row:SetPoint("TOPRIGHT", 0, -y)

                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints()
                bg:SetColorTexture(C.well.r, C.well.g, C.well.b, 1)
                guildStrip(row, ev.guild)

                local fs = UI:CreateText(row, string.format("%s  %s  |cff%s%s|r  %d/%d",
                    when, ev.title or "?", ally.GuildColorHex(ev.guild), ev.guild or "?", ev.yes or 0, size),
                    11, C.text.r, C.text.g, C.text.b)
                fs:SetPoint("LEFT", 12, 0)
                fs:SetPoint("RIGHT", row, "RIGHT", -190, 0)
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(false)

                if ev.own then
                    local yoursFs = UI:CreateText(row, L["Yours"], 10, C.textDim.r, C.textDim.g, C.textDim.b)
                    yoursFs:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                elseif full then
                    local fullFs = UI:CreateText(row, L["full"], 10, C.textDim.r, C.textDim.g, C.textDim.b)
                    fullFs:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                else
                    local askBtn = UI:CreateButton(row, L["Request slot"], 100, 18)
                    askBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                    local roleBtn = UI:CreateButton(row, L["DPS"], 56, 18)
                    roleBtn.role = "DPS"
                    roleBtn:SetPoint("RIGHT", askBtn, "LEFT", -6, 0)
                    roleBtn:SetScript("OnClick", function()
                        local order = { TANK = "HEALER", HEALER = "DPS", DPS = "TANK" }
                        roleBtn.role = order[roleBtn.role] or "DPS"
                        roleBtn.label:SetText(({ TANK = L["Tank"], HEALER = L["Healer"], DPS = L["DPS"] })[roleBtn.role])
                    end)
                    askBtn:SetScript("OnClick", function()
                        local ok, err = GuildOS.Calendar:RequestAllianceSlot(
                            ev.id, ev.guild, roleBtn.role, "")
                        if ok then
                            GuildOS:Print(string.format(L["Slot requested from %s."], ev.guild))
                        elseif err then
                            GuildOS:Print(err)
                        end
                    end)
                end
                y = y + EVENT_H + 4
            end
        end

        if #summary.blocked > 0 then
            y = y + UI.GAP
            local fs = UI:CreateText(content,
                string.format(L["Blocked: %s"], table.concat(summary.blocked, ", ")),
                11, C.red.r, C.red.g, C.red.b)
            fs:SetPoint("TOPLEFT", 0, -y)
            y = y + ROW_H
        end

        content:SetHeight(math.max(y, 1))
    end

    return refresh
end

----------------------------------------------------------------------
-- Ally card: everything the alliance already knows about one character.
-- One reusable frame, re-anchored per click. Reads Alliance:SpeakerInfo, which
-- normalises allied and own-guild data into a single shape.
----------------------------------------------------------------------
local allyCard

local function ensureAllyCard()
    if allyCard then return allyCard end

    local f = CreateFrame("Frame", "GuildOSAllyCard", UIParent, "BackdropTemplate")
    f:SetSize(260, 200)
    -- Above the OutlawOS window, which is itself a dialog: a card opened from it must never sit behind it.
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(f),
    })
    -- A floating card is elevation 4: popup surface, lineHi border.
    f:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 1)
    f:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    f.accent = f:CreateTexture(nil, "ARTWORK")
    f.accent:SetPoint("TOPLEFT")
    f.accent:SetPoint("TOPRIGHT")
    f.accent:SetHeight(2)

    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(30, 30)
    f.icon:SetPoint("TOPLEFT", 12, -12)

    f.name = UI:CreateText(f, "", 14, C.text.r, C.text.g, C.text.b)
    f.name:SetPoint("TOPLEFT", 50, -12)
    f.guild = UI:CreateText(f, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    f.guild:SetPoint("TOPLEFT", 50, -28)
    f.sub = UI:CreateText(f, "", 11, C.silver.r, C.silver.g, C.silver.b)
    f.sub:SetPoint("TOPLEFT", 12, -50)

    f.close = UI:CreateCloseButton(f)
    f.close:SetPoint("TOPRIGHT", -4, -4)
    f.close:SetScript("OnClick", function() f:Hide() end)

    f.body = UI:CreateText(f, "", 11, C.text.r, C.text.g, C.text.b)
    f.body:SetPoint("TOPLEFT", 12, -70)
    f.body:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    f.body:SetJustifyH("LEFT")
    f.body:SetWordWrap(true)

    f.whisper = UI:CreateButton(f, L["Whisper"], 76, 22)
    f.whisper:SetPoint("BOTTOMLEFT", 12, 10)
    f.invite = UI:CreateButton(f, L["Invite"], 76, 22)
    f.invite:SetPoint("LEFT", f.whisper, "RIGHT", 6, 0)
    f.sheet = UI:CreateButton(f, L["Full sheet"], 82, 22)
    f.sheet:SetPoint("LEFT", f.invite, "RIGHT", 6, 0)

    -- Ban only. Kick was pointless here: the join watchdog puts the player
    -- back inside 20 seconds, so it promised something it could not deliver.
    -- A ban is refused by the server on rejoin, which is what actually holds.
    f.ban = UI:CreateButton(f, L["Ban from channel"], 118, 22)
    f.ban:SetPoint("BOTTOMLEFT", 12, 38)

    tinsert(UISpecialFrames, "GuildOSAllyCard")   -- ESC closes it
    allyCard = f
    return f
end

function GuildOS:ShowAllyCard(name, guild, anchor)
    local f = ensureAllyCard()
    local ally = GuildOS.Alliance
    local info = (ally and ally:SpeakerInfo(name)) or {}
    local cr, cg, cb = GuildOS:GetClassColor(info.class)

    f.accent:SetColorTexture(cr, cg, cb, 0.9)
    f.name:SetText(name or "?")
    f.name:SetTextColor(cr, cg, cb)
    f.guild:SetText(info.guild or guild or "")

    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[info.class]
    if coords then
        f.icon:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
        f.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        f.icon:Show()
    else
        f.icon:Hide()
    end

    local bits = {}
    if info.level then bits[#bits + 1] = tostring(info.level) end
    if info.class then bits[#bits + 1] = info.class end
    if info.spec then bits[#bits + 1] = info.spec end
    f.sub:SetText(table.concat(bits, "  \194\183  "))

    local lines = {}
    if info.main then
        lines[#lines + 1] = string.format(L["Alt of %s"], info.main)
    end
    if info.professions and #info.professions > 0 then
        local profs = {}
        for _, p in ipairs(info.professions) do
            profs[#profs + 1] = string.format("%s %d", L[p.n or "?"], p.r or 0)
        end
        -- A block's name in `label`, not a gold of its own (#371).
        lines[#lines + 1] = "|cff" .. hex(C.label) .. L["Professions"] .. "|r\n  " .. table.concat(profs, "\n  ")
    end
    if info.attunements and #info.attunements > 0 then
        lines[#lines + 1] = "|cff" .. hex(C.label) .. L["Attunements"] .. "|r\n  " ..
            table.concat(info.attunements, ", ")
    end
    if #lines == 0 then
        -- Be explicit rather than showing an empty card: for an ally we only
        -- ever know what their guild published.
        lines[#lines + 1] = "|cff" .. hex(C.textSoft) .. L["Nothing synced for this character yet."] .. "|r"
    end
    f.body:SetText(table.concat(lines, "\n\n"))

    f.whisper:SetScript("OnClick", function() ChatFrame_SendTell(name) end)
    f.invite:SetScript("OnClick", function() GuildOS.Compat.InviteUnit(name) end)

    -- The full member sheet only exists for our OWN guild: an ally's gear and
    -- history are simply not data we hold.
    setShown(f.sheet, info.own == true)
    if info.own then
        f.sheet:SetScript("OnClick", function()
            -- MemberDetail needs the merged roster view, not the raw synced
            -- entry: rank and classDisplay only exist on the live roster.
            local record = GuildOS:GetMemberRecord(name)
            if record and GuildOS.ShowMemberDetail then
                f:Hide()
                GuildOS:ShowMemberDetail(record)
            else
                GuildOS:Print(L["Could not load that character's sheet."])
            end
        end)
    end

    -- Moderating your own guildmates through a channel kick is the wrong tool:
    -- that is a guild matter, not an alliance one.
    local chat = GuildOS.AllianceChat
    local canModerate = ally and ally:CanAdminister() and info.own ~= true
        and chat and chat:CanModerate()
    setShown(f.ban, canModerate)
    if canModerate then
        f.ban:SetScript("OnClick", function()
            GuildOS:ShowDialog("GUILDOS_ALLY_BAN",
                string.format(L["Ban %s from the alliance channel? They cannot rejoin until unbanned."], name),
                nil, { name = name })
        end)
    end

    local extra = canModerate and 30 or 0
    f:SetHeight(math.max(150, 96 + (f.body:GetStringHeight() or 0) + 44 + extra))
    f:ClearAllPoints()
    if anchor then
        f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 12, 8)
    else
        f:SetPoint("CENTER")
    end
    f:Show()
    f:Raise()
end

----------------------------------------------------------------------
-- Chat: the alliance feed. Conversation and alliance events on one timeline,
-- which is the one thing a default chat tab cannot do.
----------------------------------------------------------------------
-- Copy: WoW gives an addon no clipboard to write to, so a line goes into a box with its text selected,
-- and Ctrl+C takes it from there.
local COPY_BOX
local function showCopyBox(text)
    if not COPY_BOX then
        local f = CreateFrame("Frame", "GuildOSAllyCopyBox", UIParent, "BackdropTemplate")
        f:SetSize(440, 96)
        f:SetPoint("CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
        f:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(f),
        })
        f:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 1)
        f:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
        f:EnableMouse(true)

        local hint = UI:CreateText(f, L["Press Ctrl+C to copy, then Esc."], 11,
            C.textSoft.r, C.textSoft.g, C.textSoft.b)
        hint:SetPoint("TOPLEFT", 12, -10)

        local edit = makeInput(f, 416)
        edit:SetPoint("TOPLEFT", 12, -32)
        edit:HookScript("OnEscapePressed", function() f:Hide() end)

        local close = UI:CreateButton(f, L["Close"], 80, 22)
        close:SetPoint("BOTTOMRIGHT", -12, 10)
        close:SetScript("OnClick", function() f:Hide() end)

        f.edit = edit
        COPY_BOX = f
    end
    COPY_BOX.edit:SetText(text or "")
    COPY_BOX:Show(); COPY_BOX:Raise()
    COPY_BOX.edit:SetFocus()
    COPY_BOX.edit:HighlightText()
end

-- The chat page is drawn from the alliance chat mockup: a three-part strip for each control (a left cap, a
-- middle that stretches, a right cap; Media/al_*.tga), so a button takes any width.
local AL_MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local AL = {
    al_btn    = { w = 38, h = 41, cl = 16, cm = 6, cr = 16 },
    al_search = { w = 66, h = 43, cl = 42, cm = 6, cr = 18 },
    al_input  = { w = 42, h = 58, cl = 18, cm = 6, cr = 18 },
    al_pin    = { w = 84, h = 47, cl = 60, cm = 6, cr = 18 },
    al_rbtn   = { w = 35, h = 39, cl = 14, cm = 7, cr = 14 },
    al_send   = { w = 38, h = 59, cl = 16, cm = 6, cr = 16 },
}
local AL_GOLD = { 0.98, 0.82, 0.42 }

-- Draws strip `name` on `frame` at height `h`; its caps keep their shape, the middle fills the rest. With
-- `tall`, the frame may grow past `h` (the pinned notice): the caps stay `h` tall at the top.
local function alSkin(frame, name, h, tall)
    local a = AL[name]
    local f = h / a.h
    local path = AL_MEDIA .. name .. ".tga"
    local cw, rw = a.cl * f, a.cr * f
    local mid = frame:CreateTexture(nil, "BACKGROUND")
    mid:SetTexture(path)
    mid:SetTexCoord(a.cl / a.w, (a.cl + a.cm) / a.w, 0, 1)
    mid:SetPoint("TOPLEFT", frame, "TOPLEFT", cw, 0)
    mid:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -rw, 0)
    local left = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    left:SetTexture(path)
    left:SetTexCoord(0, a.cl / a.w, 0, 1)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    left:SetSize(cw, h)
    local right = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    right:SetTexture(path)
    right:SetTexCoord((a.cl + a.cm) / a.w, 1, 0, 1)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    right:SetSize(rw, h)
    local parts = { mid, left, right }
    if tall then
        -- under a tall notice's caps: the middle's art, so the corners are not left open
        for _, side in ipairs({ "LEFT", "RIGHT" }) do
            local fill = frame:CreateTexture(nil, "BACKGROUND")
            fill:SetTexture(path)
            fill:SetTexCoord(a.cl / a.w, (a.cl + a.cm) / a.w, 0, 1)
            if side == "LEFT" then
                fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -h)
                fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", cw, 0)
            else
                fill:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -h)
                fill:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", -rw, 0)
            end
            parts[#parts + 1] = fill
        end
    end
    function parts.tint(r, g, b)
        for _, p in ipairs(parts) do p:SetVertexColor(r, g, b) end
    end
    return parts
end

-- A mockup button: gold type on the dark strip (or dark type on the gold Send), lit under the mouse.
-- `opts`: size (font), caret (the little chevron), dark (dark type, for Send).
local function alButton(parent, text, w, h, atlas, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.parts = alSkin(b, atlas or "al_btn", h)
    local col = opts.dark and { 0.16, 0.09, 0.02 } or AL_GOLD
    b.col = col
    b.label = UI:CreateText(b, text or "", opts.size or 12, col[1], col[2], col[3])
    b.label:SetPoint("CENTER", opts.caret and -7 or 0, 0)
    b.label:SetShadowOffset(opts.dark and 0 or 1, opts.dark and 0 or -1)
    if opts.caret then
        b.caret = b:CreateTexture(nil, "OVERLAY")
        b.caret:SetTexture(AL_MEDIA .. "al_caret.tga")
        b.caret:SetSize(14, 9.5)
        b.caret:SetPoint("RIGHT", -9, 0)
    end
    b:SetScript("OnEnter", function(self)
        self.parts.tint(1, 0.9, 0.7)
        if not self.col[4] then self.label:SetTextColor(1, 0.95, 0.72) end
    end)
    b:SetScript("OnLeave", function(self)
        self.parts.tint(1, 1, 1)
        self.label:SetTextColor(self.col[1], self.col[2], self.col[3])
    end)
    b:SetScript("OnMouseDown", function(self) self.parts.tint(0.72, 0.72, 0.72) end)
    b:SetScript("OnMouseUp", function(self) self.parts.tint(1, 0.9, 0.7) end)
    return b
end

-- A field drawn from a strip: the box's own backdrop goes clear, its focus border too.
local function alField(box, atlas, h, leftPad, size)
    box:SetBackdropColor(0, 0, 0, 0)
    box:SetBackdropBorderColor(0, 0, 0, 0)
    box.parts = alSkin(box, atlas, h)
    box:HookScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(0, 0, 0, 0); self.parts.tint(1, 0.92, 0.72) end)
    box:HookScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(0, 0, 0, 0); self.parts.tint(1, 1, 1) end)
    box:SetTextInsets(leftPad, 10, 0, 0)
    GuildOS:ApplyFont(box, size or 14)
    if box.placeholder then
        box.placeholder:ClearAllPoints()
        box.placeholder:SetPoint("LEFT", leftPad, 0)
    end
end

-- What the Members, Raids, Tools and Calendar screens (UI/AlliancePlusPanel.lua) draw with: the same strips
-- as the chat. A button here takes any width, can be lit (SetOn: the gold strip) and answers SetText,
-- Enable and Disable like the shared button does.
GuildOS.AllianceArt = {
    Media = AL_MEDIA, Skin = alSkin, Field = alField,
    Button = function(parent, text, w, h, opts)
        opts = opts or {}
        local b = alButton(parent, text, w, h, "al_btn", { size = opts.size or 14, caret = opts.caret })
        b.base = b.parts
        b.gold = alSkin(b, "al_send", h)
        for _, p in ipairs(b.gold) do p:Hide() end
        local function dim(self)
            local c = self.col
            if self:IsEnabled() then
                self:SetAlpha(1)
                self.label:SetTextColor(c[1], c[2], c[3])
            else
                self:SetAlpha(0.5)
                self.label:SetTextColor(0.7, 0.66, 0.58)
            end
        end
        function b:SetOn(on)
            on = on and true or false
            if on == self.lit then return end
            self.lit = on
            for _, p in ipairs(self.base) do p:SetShown(not on) end
            for _, p in ipairs(self.gold) do p:SetShown(on) end
            self.parts = on and self.gold or self.base
            self.col = on and { 0.16, 0.09, 0.02, true } or AL_GOLD
            self.label:SetShadowOffset(on and 0 or 1, on and 0 or -1)
            dim(self)
        end
        function b:SetText(t) self.label:SetText(t or "") end
        function b:GetText() return self.label:GetText() end
        b:HookScript("OnDisable", dim)
        b:HookScript("OnEnable", dim)
        return b
    end,
}

local function BuildChat(panel)
    local CHAT = function() return GuildOS.AllianceChat end
    local BTN_H, ROW2_H, IN_H = 34, 38, 42   -- the toggles' row (with the title), the search row, the message row
    local STATUS_Y = BTN_H + 4               -- the status line sits under the title
    local ROW2_Y = STATUS_Y + 18 + UI.GAP    -- the search row
    local PIN_Y = ROW2_Y + ROW2_H + UI.GAP   -- the pinned notice, when there is one, sits here
    local TAG_W, TIME_X, BODY_X = 76, 84, 146   -- a line's columns: guild, time, then the speaker and the words
    local PIN_TEXT_X = 52
    local MSG_SIZE = 15                      -- the words of a message

    -- Session state, not saved: the guild the feed is narrowed to, and the lines this session sent
    -- (Up recalls them). A new line of ours, or a jump, brings the feed back to its newest line.
    local filterGuild
    local history, historyAt = {}, nil
    local forceBottom = true
    -- State for the extras (quote, unread marker, new-line count). One table: the feed's closures hold a
    -- limited number of upvalues.
    local Q = {}

    -- Declared before anything that calls it: the buttons below close over it, and a later
    -- declaration would leave those closures pointing at a nil global.
    local refresh

    -- The status and the toggles share the screen's first line, flush with its edges (#371).
    -- The screen's title, then the channel's status under it.
    local titleFS = panel:CreateFontString(nil, "OVERLAY")
    local Art_ = GuildOS.Art
    if Art_ and Art_.SetSerif then Art_.SetSerif(titleFS, 24, "", "serifBold") else GuildOS:ApplyFont(titleFS, 22) end
    titleFS:SetTextColor(0.98, 0.86, 0.58)
    titleFS:SetShadowOffset(1, -1)
    titleFS:SetShadowColor(0, 0, 0, 0.9)
    titleFS:SetPoint("TOPLEFT", 2, -3)
    titleFS:SetText("Alliance Chat")
    local statusDot = panel:CreateTexture(nil, "ARTWORK")
    statusDot:SetSize(12, 12)
    statusDot:SetPoint("LEFT", panel, "TOPLEFT", 2, -(STATUS_Y + 9))
    statusDot:SetTexture(AL_MEDIA .. "status_ok.tga")
    local status = UI:CreateText(panel, "", 14, 0.45, 0.82, 0.16)
    status:SetPoint("LEFT", statusDot, "RIGHT", 7, 0)

    local BTN_FS = 13
    local sysBtn = alButton(panel, L["Events"], 118, BTN_H, "al_btn", { caret = true, size = BTN_FS })
    sysBtn:SetPoint("TOPRIGHT", 0, 0)
    local hideBtn = alButton(panel, L["Default chat"], 164, BTN_H, "al_btn", { caret = true, size = BTN_FS })
    hideBtn:SetPoint("RIGHT", sysBtn, "LEFT", -8, 0)
    local clearBtn = alButton(panel, L["Clear"], 64, BTN_H, "al_btn", { size = BTN_FS })
    clearBtn:SetPoint("RIGHT", hideBtn, "LEFT", -8, 0)
    -- The allied guilds' /g in our guild chat (issue #344).
    local gchatBtn = alButton(panel, L["Allied /g"], 140, BTN_H, "al_btn", { caret = true, size = BTN_FS })
    gchatBtn:SetPoint("RIGHT", clearBtn, "LEFT", -8, 0)
    -- Quiet hours: the alliance channel stays out of the default chat frame while it is on.
    local quietBtn = alButton(panel, "Quiet: off", 140, BTN_H, "al_btn", { caret = true, size = BTN_FS })
    quietBtn:SetPoint("RIGHT", gchatBtn, "LEFT", -8, 0)
    quietBtn:SetScript("OnClick", function()
        if GuildOS.AlliancePlus then GuildOS.AlliancePlus.CycleQuiet() end
        refresh()
    end)
    quietBtn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Quiet hours")
        GameTooltip:AddLine("While on, alliance chat stays out of your chat window. The feed here still logs it. Click to change the hours.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    quietBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)

    -- Second row: the search box, and the guild the feed is narrowed to.
    local SEARCH_W = 440
    local search = makeInput(panel, SEARCH_W, { placeholder = L["Search the chat"] })
    search:SetPoint("TOPLEFT", 0, -ROW2_Y)
    search:SetHeight(ROW2_H)
    search:SetWidth(SEARCH_W)
    local filterBtn = alButton(panel, L["All guilds"], 190, ROW2_H, "al_btn", { caret = true, size = BTN_FS })
    filterBtn:SetPoint("LEFT", search, "RIGHT", UI.GAP, 0)
    alField(search, "al_search", ROW2_H, 36)

    -- The pinned notice: one line an ambassador keeps at the top of the feed.
    local pinCard = CreateFrame("Frame", nil, panel)
    pinCard:SetPoint("TOPLEFT", 0, -PIN_Y)
    pinCard:SetPoint("TOPRIGHT", 0, -PIN_Y)
    pinCard:SetHeight(36)
    pinCard:EnableMouse(true)
    alSkin(pinCard, "al_pin", 36, true)
    local pinBody = UI:CreateText(pinCard, "", 15, 1, 0.78, 0.22)
    pinBody:SetPoint("TOPLEFT", PIN_TEXT_X, -9)
    pinBody:SetJustifyH("LEFT")
    pinBody:SetWordWrap(true)
    -- Who pinned it and when, on the line under the notice.
    local pinWho = UI:CreateText(pinCard, "", 12, 0.78, 0.66, 0.42)
    pinWho:SetPoint("TOPLEFT", pinBody, "BOTTOMLEFT", 0, -4)
    pinWho:SetJustifyH("LEFT")
    pinWho:SetWordWrap(false)
    local pinUnpin = alButton(pinCard, L["Unpin"], 58, 24, "al_rbtn", { size = 11 })
    pinUnpin:SetPoint("TOPRIGHT", -24, -6)
    pinUnpin:SetScript("OnClick", function()
        local ok, err = ALLY():UnpinMessage()
        if not ok and err then GuildOS:Print(err) end
        refresh()
    end)
    -- Who pinned it, and when, is on hover.
    pinCard:SetScript("OnEnter", function(self)
        if self.who then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.who, 1, 0.82, 0.4)
            GameTooltip:Show()
        end
    end)
    pinCard:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pinCard:Hide()

    local holder = CreateFrame("Frame", nil, panel)
    holder:SetPoint("TOPLEFT", 0, -PIN_Y)
    holder:SetPoint("BOTTOMRIGHT", 0, IN_H + UI.GAP)
    local scroll, content = UI:CreateScrollFrame(holder, "GuildOSAllianceChatScroll")
    fillScroll(scroll, content)

    -- The message row: the arrow brings back the last line you sent, then the field, then Send.
    local upBtn = CreateFrame("Button", nil, panel)
    upBtn:SetSize(IN_H, IN_H)
    upBtn:SetPoint("BOTTOMLEFT", 0, 0)
    local upTex = upBtn:CreateTexture(nil, "BACKGROUND")
    upTex:SetAllPoints()
    upTex:SetTexture(AL_MEDIA .. "al_up.tga")
    upBtn:SetScript("OnEnter", function(self)
        upTex:SetVertexColor(1, 0.9, 0.7)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Bring back your last message"], 1, 0.82, 0.4)
        GameTooltip:Show()
    end)
    upBtn:SetScript("OnLeave", function() upTex:SetVertexColor(1, 1, 1); GameTooltip:Hide() end)
    local input = makeInput(panel, 100)
    input:SetHeight(IN_H)
    input:SetPoint("BOTTOMLEFT", IN_H + UI.GAP, 0)
    input:SetPoint("BOTTOMRIGHT", -(96 + UI.GAP), 0)
    alField(input, "al_input", IN_H, 16)
    input.placeholder = input.placeholder
    local sendBtn = alButton(panel, L["Send"], 96, IN_H, "al_send", { size = 16, dark = true })
    sendBtn:SetPoint("BOTTOMRIGHT", 0, 0)

    -- Reply quotes the line it answers: a strip above the field says what is being answered.
    do
        local bar = CreateFrame("Frame", nil, panel)
        bar:SetHeight(28)
        bar:SetPoint("BOTTOMLEFT", 0, IN_H + 3)
        bar:SetPoint("BOTTOMRIGHT", 0, IN_H + 3)
        bar:Hide()
        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 0.85, 0.5, 0.07)
        local arrow = bar:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture(AL_MEDIA .. "al_up.tga")
        arrow:SetSize(20, 20)
        arrow:SetPoint("LEFT", 6, 0)
        local txt = UI:CreateText(bar, "", 13, 0.85, 0.8, 0.7)
        txt:SetPoint("LEFT", 32, 0)
        txt:SetPoint("RIGHT", bar, "RIGHT", -30, 0)
        txt:SetJustifyH("LEFT")
        txt:SetWordWrap(false)
        local x = CreateFrame("Button", nil, bar)
        x:SetSize(22, 22)
        x:SetPoint("RIGHT", -4, 0)
        x.fs = x:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(x.fs, 14)
        x.fs:SetPoint("CENTER")
        x.fs:SetText("\195\151")
        x:SetScript("OnClick", function() Q.clearQuote() end)
        Q.bar, Q.barText = bar, txt
        function Q.setQuote(name, text, guild)
            Q.quote = { name = name, text = text }
            local tag = guild and GuildOS.AllianceChat and GuildOS.AllianceChat.ShortTag
                and string.format("|cff%s[%s]|r ", "9ec8ff", GuildOS.AllianceChat.ShortTag(guild)) or ""
            local snip = (text or ""):gsub("[\r\n]+", " ")
            if #snip > 70 then snip = snip:sub(1, 68) .. ".." end
            txt:SetText("Replying to: " .. tag .. "|cffffd060" .. tostring(name) .. "|r  \226\128\148  " .. snip:gsub("|", "||"))
            bar:Show()
            refresh()
        end
        function Q.clearQuote()
            Q.quote = nil
            bar:Hide()
            refresh()
        end
        -- The text that goes out: the quote in a short, plain form, then your line.
        function Q.quoted(text)
            local q = Q.quote
            local snip = tostring(q.text or "")
            snip = snip:gsub('^>> .-: ".-" %- ', ""):gsub("[\r\n]+", " "):gsub('"', "'")
            if #snip > 38 then snip = snip:sub(1, 36) .. ".." end
            return string.format('>> %s: "%s" - %s', q.name, snip, text)
        end
    end

    -- Typing @ lists allied players to mention; Tab or a click completes the name.
    do
        local box = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        box:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 0.98)
        box:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
        box:SetFrameStrata("DIALOG")
        box:SetPoint("BOTTOMLEFT", input, "TOPLEFT", 0, 4)
        box:SetSize(260, 10)
        box:Hide()
        box.btns, Q.acNames = {}, {}
        local function complete(name)
            local text = input:GetText() or ""
            local cur = input:GetCursorPosition()
            local before, after = text:sub(1, cur), text:sub(cur + 1)
            before = before:gsub("@[^%s]*$", "@" .. name .. " ")
            input:SetText(before .. after)
            input:SetCursorPosition(#before)
            box:Hide()
        end
        local function update(self)
            local text = self:GetText() or ""
            local before = text:sub(1, self:GetCursorPosition())
            local prefix = before:match("@([^%s]*)$")
            if not prefix then box:Hide() return end
            local p = prefix:lower()
            local names, seen = {}, {}
            local function add(n)
                if n and n ~= "" and not seen[n:lower()] and n:lower():sub(1, #p) == p and #names < 6 then
                    seen[n:lower()] = true
                    names[#names + 1] = n
                end
            end
            local chat = CHAT()
            local log = chat and chat:Log() or {}
            for i = #log, math.max(1, #log - 80), -1 do if log[i] and not log[i].sys then add(log[i].n) end end
            local plus = GuildOS.AlliancePlus
            if plus then
                for _, r in ipairs(plus.Directory()) do if r.online then add(r.name) end end
            end
            if #names == 0 then box:Hide() return end
            Q.acNames = names
            for i, n in ipairs(names) do
                local b = box.btns[i]
                if not b then
                    b = CreateFrame("Button", nil, box)
                    b:SetHeight(20)
                    b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
                    b:SetPoint("RIGHT", box, "RIGHT", -4, 0)
                    b.fs = UI:CreateText(b, "", 13, 1, 1, 1)
                    b.fs:SetPoint("LEFT", 4, 0)
                    b:SetScript("OnClick", function(btn) complete(btn.name) end)
                    b:SetScript("OnEnter", function(btn) btn.fs:SetTextColor(1, 0.85, 0.45) end)
                    b:SetScript("OnLeave", function(btn) btn.fs:SetTextColor(1, 1, 1) end)
                    box.btns[i] = b
                end
                b.name = n
                b.fs:SetText(n)
                b:Show()
            end
            for i = #names + 1, #box.btns do box.btns[i]:Hide() end
            box:SetHeight(8 + #names * 20)
            box:Show()
        end
        input:HookScript("OnTextChanged", function(self, user) if user then update(self) end end)
        input:HookScript("OnTabPressed", function() if box:IsShown() and Q.acNames[1] then complete(Q.acNames[1]) end end)
        input:HookScript("OnEscapePressed", function() box:Hide() end)
        input:HookScript("OnEditFocusLost", function() C_Timer.After(0.15, function() box:Hide() end) end)
    end

    -- Shown only when the feed is scrolled up, away from its newest line.
    local jump = alButton(panel, L["Latest"], 112, 26, "al_btn")
    jump:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -14, 8)
    jump:Hide()

    local function atBottom()
        return scroll:GetVerticalScroll() >= scroll:GetVerticalScrollRange() - 4
    end
    -- "Latest (3)": how many lines arrived while the feed was scrolled up.
    function Q.paintJump()
        local fresh = (Q.lastCount or 0) - (Q.bottomCount or 0)
        jump.label:SetText(fresh > 0 and string.format("Latest (%d)", fresh) or L["Latest"])
        setShown(jump, not atBottom())
    end
    scroll:HookScript("OnVerticalScroll", function()
        if atBottom() then Q.bottomCount = Q.lastCount end
        Q.paintJump()
    end)
    jump:SetScript("OnClick", function()
        forceBottom = true
        refresh()
    end)

    local empty = UI:CreateText(content, L["Nothing here yet. Say hello."], 11,
        C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:Hide()

    -- Blocks are POOLED. Refresh runs on every incoming message and WoW never
    -- frees a frame, so building widgets per refresh leaked for the whole
    -- session. Created on demand, parked when the log shrinks.
    -- A block is one speaker's run of lines, as the mockup draws it: the guild in its colour, the time, then
    -- the speaker's name in their class colour and the words; Reply, Copy, Hide and Pin to the right, and a
    -- hairline under it.
    local blocks = {}
    local function getBlock(i)
        if blocks[i] then return blocks[i] end

        local card = CreateFrame("Frame", nil, content)
        -- A line that names you wears the warning tint.
        local tint = card:CreateTexture(nil, "BACKGROUND")
        tint:SetAllPoints()
        tint:SetColorTexture(0, 0, 0, 0)
        local sep = card:CreateTexture(nil, "ARTWORK")
        sep:SetPoint("BOTTOMLEFT", 0, 0)
        sep:SetPoint("BOTTOMRIGHT", 0, 0)
        sep:SetHeight(1)
        sep:SetColorTexture(0.55, 0.38, 0.12, 0.32)

        -- A day's divider: a rule each side of its label.
        local divL = card:CreateTexture(nil, "ARTWORK")
        divL:SetHeight(1)
        divL:Hide()
        local divR = card:CreateTexture(nil, "ARTWORK")
        divR:SetHeight(1)
        divR:Hide()

        local tagFS = UI:CreateText(card, "", MSG_SIZE, C.text.r, C.text.g, C.text.b)
        tagFS:SetPoint("TOPLEFT", 4, -12)
        tagFS:SetWidth(TAG_W)
        tagFS:SetJustifyH("LEFT")
        tagFS:SetWordWrap(false)
        -- The short tag's full guild name is on hover; a click opens the guild's numbers.
        local tagHit = CreateFrame("Button", nil, card)
        tagHit:SetPoint("TOPLEFT", 4, -10)
        tagHit:SetSize(TAG_W, 20)
        tagHit:SetScript("OnEnter", function(self)
            if not self.guild then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.guild)
            GameTooltip:AddLine("Click for this guild's numbers.", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        tagHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tagHit:SetScript("OnClick", function(self)
            local X = GuildOS.AlliancePlusUI
            if X and self.guild then X.GuildPeek(self, self.guild) end
        end)

        local timeFS = UI:CreateText(card, "", 14, C.textDim.r, C.textDim.g, C.textDim.b)
        timeFS:SetPoint("TOPLEFT", TIME_X, -13)

        local bodyFS = UI:CreateText(card, "", MSG_SIZE, C.text.r, C.text.g, C.text.b)
        bodyFS:SetPoint("TOPLEFT", BODY_X, -12)
        bodyFS:SetJustifyH("LEFT")
        bodyFS:SetWordWrap(true)

        -- The speaker's name, measured, so the click that opens their card covers just the name.
        local measure = UI:CreateText(card, "", MSG_SIZE, 1, 1, 1)
        measure:SetAlpha(0)

        -- What this block holds right now, read by its buttons at click time.
        local st = {}
        local reply = alButton(card, L["Reply"], 64, 28, "al_rbtn", { size = 13 })
        reply:SetScript("OnClick", function()
            if st.name then
                if Q.setQuote then Q.setQuote(st.name, st.text, st.guild) else input:SetText(st.name .. ": ") end
                input:SetFocus()
            end
        end)
        local copy = alButton(card, L["Copy"], 60, 28, "al_rbtn", { size = 13 })
        copy:SetScript("OnClick", function()
            if st.text then showCopyBox(st.text) end
        end)
        -- Hides the whole block's text, which is what the ambassador clicked on: a run of lines from one
        -- speaker reads as one message and pulling half of it would look like a glitch.
        local hide = alButton(card, L["Hide"], 54, 28, "al_rbtn", { size = 13 })
        hide:SetScript("OnClick", function()
            local ok, err = GuildOS.AllianceChat:HideMessage(st.name, st.text)
            if not ok and err then GuildOS:Print(err) end
            refresh()
        end)
        hide:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L["Hide from the alliance feed"])
            GameTooltip:AddLine(L["The message was already delivered; this only clears it from the OutlawOS feed."],
                0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        hide:HookScript("OnLeave", function() GameTooltip:Hide() end)
        -- Pin is on every line; only an ambassador can use it, and the tooltip says so.
        local pinBtn = alButton(card, L["Pin"], 52, 28, "al_rbtn", { size = 13 })
        pinBtn:SetScript("OnClick", function()
            if st.text and st.canPin then
                local ok, err = ALLY():PinMessage(st.name .. ": " .. st.text)
                if not ok and err then GuildOS:Print(err) end
                refresh()
            end
        end)
        pinBtn:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Pin this message")
            GameTooltip:AddLine("Only alliance ambassadors can pin messages.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        pinBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)

        -- Only the name opens the card: clicking the message text itself would fire every time somebody
        -- tries to select text.
        local hit = CreateFrame("Button", nil, card)
        hit:SetHeight(20)
        hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        hit:SetScript("OnClick", function(self, btn)
            if not self.name then return end
            local X = GuildOS.AlliancePlusUI
            if btn == "RightButton" and X then
                X.NameMenu(self, self.name, self.guild)
            elseif GuildOS.ShowAllyCard then
                GuildOS:ShowAllyCard(self.name, self.guild, self)
            end
        end)

        blocks[i] = {
            card = card, tint = tint, sep = sep, divL = divL, divR = divR, tagFS = tagFS, tagHit = tagHit, timeFS = timeFS, bodyFS = bodyFS,
            measure = measure, hit = hit, hide = hide, reply = reply, copy = copy, pinBtn = pinBtn, st = st,
        }
        return blocks[i]
    end

    local function doSend()
        local chat = CHAT()
        if not chat then return end
        -- Enter and click are hardware events, which is what makes a channel
        -- send legal here at all (see Modules/RecruitmentSystem.lua).
        local text = input:GetText() or ""
        local shown = text
        if Q.quote and text ~= "" and Q.quoted then text = Q.quoted(text) end
        local sent, why = chat:Send(text)
        if sent then
            if Q.quote and Q.clearQuote then Q.clearQuote() end
            if shown ~= "" then
                table.insert(history, 1, shown)
                while #history > 20 do table.remove(history) end
            end
            historyAt = nil
            input:SetText("")
            forceBottom = true
        elseif text ~= "" then
            -- Said in the feed itself, where the player is looking, as well as in the chat window.
            why = why or L["Not connected to the alliance channel."]
            GuildOS:Print(why)
            chat:Push({ t = GetServerTime(), m = why, sys = "warn" })
        end
        refresh()
    end
    sendBtn:SetScript("OnClick", doSend)
    input:SetScript("OnEnterPressed", doSend)
    upBtn:SetScript("OnClick", function()
        if #history > 0 then
            historyAt = math.min((historyAt or 0) + 1, #history)
            input:SetText(history[historyAt])
            input:SetFocus()
        end
    end)

    -- Up recalls the lines this session sent, newest first; Down walks back toward an empty box.
    input:HookScript("OnArrowPressed", function(self, key)
        if key == "UP" and #history > 0 then
            historyAt = math.min((historyAt or 0) + 1, #history)
            self:SetText(history[historyAt])
        elseif key == "DOWN" and historyAt then
            historyAt = historyAt - 1
            if historyAt < 1 then
                historyAt = nil
                self:SetText("")
            else
                self:SetText(history[historyAt])
            end
        end
    end)

    clearBtn:SetScript("OnClick", function()
        if CHAT() then CHAT():Clear() end
        refresh()
    end)
    sysBtn:SetScript("OnClick", function()
        local p = CHAT() and CHAT():Prefs()
        if p then p.system = not p.system end
        refresh()
    end)
    hideBtn:SetScript("OnClick", function()
        local p = CHAT() and CHAT():Prefs()
        if p then p.hideDefault = not p.hideDefault end
        refresh()
    end)
    gchatBtn:SetScript("OnClick", function()
        local p = CHAT() and CHAT():Prefs()
        if p then p.guildBridge = not p.guildBridge end
        refresh()
    end)

    -- The guild filter steps through the pact's guilds in name order, then back to all of them.
    filterBtn:SetScript("OnClick", function()
        local list = {}
        local pact = ALLY():Get()
        if pact then
            for name in pairs(pact.guilds) do list[#list + 1] = name end
            table.sort(list)
        end
        local nextGuild
        if filterGuild == nil then
            nextGuild = list[1]
        else
            for i, name in ipairs(list) do
                if name == filterGuild then
                    nextGuild = list[i + 1]
                    break
                end
            end
        end
        filterGuild = nextGuild
        forceBottom = true
        refresh()
    end)

    search:HookScript("OnTextChanged", function() refresh() end)

    local function short_(n) return ((n or ""):match("^([^%-]+)") or ""):lower() end
    local refreshImpl = function()
        local chat = CHAT()
        if not chat then return end
        chat:MarkRead()
        -- The child's width is kept by BindScrollChildWidth (fillScroll), gutter included (#371).
        -- No clear() here: the rows are pooled, so this refresh shows exactly
        -- the ones it needs and parks the rest at the end.

        local ally = ALLY()
        local pact = ally and ally:Get()
        local AC = GuildOS.AllianceChat
        -- Whether the feed was already at its newest line before this refresh changes its height.
        local wasBottom = atBottom()

        local prefs = chat:Prefs()
        sysBtn.label:SetText(prefs.system and L["Events: on"] or L["Events: off"])
        hideBtn.label:SetText(prefs.hideDefault and L["Default chat: hidden"] or L["Default chat: shown"])
        gchatBtn.label:SetText(prefs.guildBridge and L["Allied /g: shown"] or L["Allied /g: hidden"])
        local plus = GuildOS.AlliancePlus
        quietBtn.label:SetText("Quiet: " .. (plus and plus.QuietLabel():lower() or "off"))
        -- Each button is as wide as its text needs (a larger font, or a longer word in another language,
        -- would run over the next button); the row is anchored right to left, so the rest move with it.
        local function fit(b, minW, pad)
            local w = b.label and b.label.GetStringWidth and b.label:GetStringWidth() or 0
            if w and w > 0 then b:SetWidth(math.max(minW, math.ceil(w) + pad)) end
        end
        fit(sysBtn, 118, 44); fit(hideBtn, 164, 44); fit(clearBtn, 64, 24)
        fit(gchatBtn, 140, 44); fit(quietBtn, 140, 44)
        local connected = chat:IsConnected()
        status:SetText(connected
            and string.format(L["%s connected"], chat:ChannelName() or "?")
            or (chat:Prefs().chat and L["connecting..."] or L["not connected"]))
        if connected then
            status:SetTextColor(0.45, 0.82, 0.16)
            statusDot:SetTexture(AL_MEDIA .. "status_ok.tga")
        elseif chat:Prefs().chat then
            status:SetTextColor(0.95, 0.75, 0.25)
            statusDot:SetTexture(AL_MEDIA .. "status_warn.tga")
        else
            status:SetTextColor(0.85, 0.40, 0.32)
            statusDot:SetTexture(AL_MEDIA .. "status_error.tga")
        end

        -- The filter button names the guild it narrows to. A guild that has left the pact drops out of it.
        if filterGuild and not (pact and pact.guilds[filterGuild]) then filterGuild = nil end
        filterBtn.label:SetText(filterGuild and string.format(L["Guild: %s"], filterGuild) or L["All guilds"])

        -- The pinned notice holds its place above the feed; with none, the feed takes the room.
        local pinned = ally and ally:Pin()
        local canAdmin = ally and ally:CanAdminister()
        local holderTop = PIN_Y
        if pact and pinned and pinned.text then
            local who = string.format(L["Pinned by %s"], pinned.by or "?")
            if pinned.guild and pinned.guild ~= "" then who = who .. "  \194\183  " .. pinned.guild end
            if (pinned.ts or 0) > 0 then
                who = who .. "  \194\183  " .. GuildOS:LocalDate("%a %b %d, %H:%M", pinned.ts)
            end
            pinCard.who = who
            pinWho:SetText(who)
            pinBody:SetWidth(math.max(panel:GetWidth() - PIN_TEXT_X - (canAdmin and 110 or 30), 200))
            pinBody:SetText(pinned.text)
            setShown(pinUnpin, canAdmin)
            local ph = math.max(36, (pinBody:GetStringHeight() or 15) + 14 + 4 + 14 + 8)
            pinCard:SetHeight(ph)
            pinCard:Show()
            holderTop = PIN_Y + ph + UI.GAP
        else
            pinCard:Hide()
        end
        holder:ClearAllPoints()
        holder:SetPoint("TOPLEFT", 0, -holderTop)
        holder:SetPoint("BOTTOMRIGHT", 0, IN_H + UI.GAP + ((Q.bar and Q.bar:IsShown()) and 32 or 0))

        -- The feed: each line is kept or dropped by the guild filter and the search box, then grouped
        -- by speaker. A line that opens a new day is preceded by the day's name.
        local query = strtrim(search:GetText() or ""):lower()
        local rawLog = chat:Log()
        local hidden = chat:HiddenSet()
        local log = {}
        for _, e in ipairs(rawLog) do
            -- A line of your own is never hidden: a hide matches speaker and text, so an earlier "test" hidden
            -- by an ambassador would otherwise swallow every later "test" you send.
            local mine = e.n and GuildOS.Compat.PlayerName and short_(e.n) == short_(GuildOS.Compat.PlayerName())
            local muted = plus and not e.sys and not mine and plus.IsMuted(e.n, e.g)
            if not muted and (e.sys or mine or not hidden[AC.HiddenKey(e.n, e.m)]) and AC.PassesFilter(e, filterGuild, query) then
                log[#log + 1] = e
            end
        end
        local groups = AC.GroupLog(log, AC.GROUP_WINDOW)
        local rows, lastDay, newShown = {}, nil, false
        for _, g in ipairs(groups) do
            if g.t and g.t > 0 then
                local day = GuildOS:LocalDate("%Y-%m-%d", g.t)
                if day ~= lastDay then
                    rows[#rows + 1] = { divider = GuildOS:LocalDate("%A, %b %d", g.t) }
                    lastDay = day
                end
            end
            if Q.readMark and not newShown and not g.sys and (g.t or 0) > Q.readMark and Q.readMark > 0 then
                rows[#rows + 1] = { divider = "New messages", new = true }
                newShown = true
            end
            rows[#rows + 1] = { group = g }
        end
        Q.lastCount = #log
        if Q.bottomCount == nil then Q.bottomCount = Q.lastCount end

        local canHide = ally and ally:CanAdminister()
        local myGuild = ally and ally:MyGuildName()
        local me = (GuildOS.Compat.PlayerName() or ""):match("^([^-]+)") or ""
        -- The wrap width of a message; the rows hang by both sides of the list (#371).
        local width = math.max(content:GetWidth(), 200)
        local y = 0

        local function hexrgb(r, g, b) return string.format("%02x%02x%02x", r * 255, g * 255, b * 255) end

        for i, row in ipairs(rows) do
            local b = getBlock(i)
            b.tint:SetColorTexture(0, 0, 0, 0)

            -- Which parts of the block this row uses.
            local function parts(tag, time, buttons, sep)
                setShown(b.tagFS, tag)
                if not tag then b.tagHit:Hide() end
                setShown(b.timeFS, time)
                setShown(b.sep, sep)
                b.divL:Hide(); b.divR:Hide()
                if not buttons then
                    b.hit:Hide(); b.hide:Hide(); b.reply:Hide(); b.copy:Hide(); b.pinBtn:Hide()
                    b.st.name, b.st.text = nil, nil
                end
            end

            if row.divider then
                parts(false, false, false, false)
                b.bodyFS:ClearAllPoints()
                b.bodyFS:SetPoint("TOPLEFT", 0, -8)
                b.bodyFS:SetJustifyH("CENTER")
                b.bodyFS:SetWidth(width)
                local dc = row.new and C.warn or C.label
                b.bodyFS:SetText(string.format("|cff%s%s|r", hex(dc), row.divider))
                b.measure:SetText(row.divider)
                local half = math.max((width - (b.measure:GetStringWidth() or 60)) / 2 - 16, 8)
                for _, ln in ipairs({ b.divL, b.divR }) do
                    ln:ClearAllPoints()
                    ln:SetColorTexture(dc.r, dc.g, dc.b, row.new and 0.55 or 0.35)
                    ln:SetWidth(half)
                end
                b.divL:SetPoint("TOPLEFT", b.card, "TOPLEFT", 0, -17)
                b.divR:SetPoint("TOPRIGHT", b.card, "TOPRIGHT", 0, -17)
                b.divL:Show(); b.divR:Show()
                local h = 32
                b.card:ClearAllPoints()
                b.card:SetPoint("TOPLEFT", 0, -y)
                b.card:SetPoint("TOPRIGHT", 0, -y)
                b.card:SetHeight(h)
                b.card:Show()
                y = y + h
            else
                local g = row.group
                local stamp = ""
                if g.t and g.t > 0 then stamp = GuildOS:LocalDate("%H:%M", g.t) end

                if g.sys then
                    -- Events stand apart: no speaker, a line in `label`, or `warn` for a warning (#371).
                    local col = hex((g.sys == "warn") and C.warn or C.label)
                    parts(false, true, false, true)
                    b.timeFS:SetText(stamp)
                    b.bodyFS:ClearAllPoints()
                    b.bodyFS:SetPoint("TOPLEFT", BODY_X, -12)
                    b.bodyFS:SetJustifyH("LEFT")
                    b.bodyFS:SetWidth(math.max(width - BODY_X - 12, 120))
                    b.bodyFS:SetText(string.format("|cff%s%s|r", col, g.lines[1] or ""))
                    local h = math.max(36, (b.bodyFS:GetStringHeight() or 15) + 22)
                    b.card:ClearAllPoints()
                    b.card:SetPoint("TOPLEFT", 0, -y)
                    b.card:SetPoint("TOPRIGHT", 0, -y)
                    b.card:SetHeight(h)
                    b.card:Show()
                    y = y + h
                else
                    local text = table.concat(g.lines, "\n")
                    local info = ally and ally:SpeakerInfo(g.name)
                    local cr, cg, cb = GuildOS:GetClassColor(info and info.class)
                    local mention = AC.MentionsMe(text, me)
                    if mention then b.tint:SetColorTexture(C.warn.r, C.warn.g, C.warn.b, 0.14) end
                    parts(true, true, true, true)

                    -- The guild, in the colour it has everywhere in this panel.
                    local gr, gg, gb = GuildOS.Alliance.GuildColor(g.guild)
                    b.tagFS:SetText(string.format("[%s]", AC.ShortTag(g.guild or "?")))
                    b.tagFS:SetTextColor(gr, gg, gb)
                    b.tagHit.guild = g.guild
                    b.tagHit:Show()
                    b.timeFS:SetText(stamp)

                    -- The buttons, right to left; Hide and Pin are the ambassador's.
                    local x = -8
                    local order = { { b.pinBtn, true }, { b.hide, canHide }, { b.copy, true }, { b.reply, true } }
                    b.st.canPin = canHide and true or false
                    b.pinBtn:SetAlpha(canHide and 1 or 0.45)
                    for _, ent in ipairs(order) do
                        local btn, on = ent[1], ent[2]
                        if on then
                            btn:ClearAllPoints()
                            btn:SetPoint("TOPRIGHT", b.card, "TOPRIGHT", x, -8)
                            btn:Show()
                            x = x - btn:GetWidth() - 6
                        else
                            btn:Hide()
                        end
                    end
                    local reserve = -x + 6

                    b.bodyFS:ClearAllPoints()
                    b.bodyFS:SetPoint("TOPLEFT", BODY_X, -12)
                    b.bodyFS:SetJustifyH("LEFT")
                    b.bodyFS:SetWidth(math.max(width - BODY_X - reserve - 10, 120))
                    -- The speaker's guild rank, dimmed, after the name.
                    local rankName = AC.RankName and AC.RankName(g.name)
                    local rankTxt = rankName and string.format(" |cff6fb4ff[%s]|r", rankName) or ""
                    -- Each line on its own: an emote reads as an action, a reply shows what it answers.
                    local shownLines = {}
                    local emoteOnly = true
                    for li, ln in ipairs(g.lines) do
                        local act = plus and plus.EmoteIn(ln)
                        local qn, qt, rest = ln:match('^>> (.-): "(.-)" %- (.*)$')
                        if act then
                            shownLines[#shownLines + 1] = string.format("|cffd9a6ff* %s %s|r", g.name or "?", AC.Highlight(act, query))
                        elseif qn then
                            emoteOnly = false
                            shownLines[#shownLines + 1] = string.format("|cff%s> %s: %s|r\n%s", hex(C.textDim), qn, qt, AC.Highlight(rest, query))
                        else
                            emoteOnly = false
                            shownLines[#shownLines + 1] = AC.Highlight(ln, query)
                        end
                    end
                    if emoteOnly then
                        b.bodyFS:SetText(table.concat(shownLines, "\n") .. rankTxt:gsub("^ ", "  "))
                    else
                        b.bodyFS:SetText(string.format("|cff%s%s|r%s|cff%s:|r  %s", hexrgb(cr, cg, cb), g.name or "?", rankTxt, hexrgb(cr, cg, cb), table.concat(shownLines, "\n")))
                    end

                    b.measure:SetText(g.name or "?")
                    b.hit:ClearAllPoints()
                    b.hit:SetPoint("TOPLEFT", b.card, "TOPLEFT", BODY_X - 2, -10)
                    b.hit:SetWidth((b.measure:GetStringWidth() or 40) + 6)
                    b.hit.name = g.name
                    b.hit.guild = g.guild
                    b.hit:Show()

                    b.st.name, b.st.text, b.st.guild = g.name, text, g.guild

                    local h = math.max(50, (b.bodyFS:GetStringHeight() or 15) + 26)
                    b.card:ClearAllPoints()
                    b.card:SetPoint("TOPLEFT", 0, -y)
                    b.card:SetPoint("TOPRIGHT", 0, -y)
                    b.card:SetHeight(h)
                    b.card:Show()
                    y = y + h
                end
            end
        end

        -- Park every pooled block the feed no longer needs.
        for i = #rows + 1, #blocks do
            blocks[i].card:Hide()
        end

        if #log == 0 then
            empty:SetText((query ~= "" or filterGuild) and L["No lines match."] or L["Nothing here yet. Say hello."])
            empty:SetPoint("TOPLEFT", 0, 0)
            empty:Show()
            y = 20
        else
            empty:Hide()
        end
        content:SetHeight(math.max(y, 1))

        -- Stick to the newest line only if the feed was already there, or this refresh is ours.
        local stick = forceBottom or wasBottom
        forceBottom = false
        -- Deferred one frame: the scroll range is recomputed after the content
        -- height lands, so scrolling to the bottom in this frame would clamp
        -- against the OLD range and leave the newest line off screen.
        local target = math.max(0, y - holder:GetHeight())
        GuildOS.Compat.After(0, function()
            if not panel:IsVisible() then return end
            if stick then scroll:SetVerticalScroll(target) end
            if atBottom() then Q.bottomCount = Q.lastCount end
            Q.paintJump()
        end)
    end

    -- A drawing that fails says so once, in the chat window: the feed's refreshes run inside a pcall,
    -- which would otherwise keep a Lua error from ever being seen.
    local warned
    refresh = function()
        local ok, err = pcall(refreshImpl)
        if not ok and not warned then
            warned = true
            GuildOS:Print("Alliance feed error: " .. tostring(err))
        end
    end

    if GuildOS.AllianceChat then
        GuildOS.AllianceChat:OnRefresh(function()
            if panel:IsVisible() then refresh() end
        end)
    end

    -- The "New messages" line marks where you left off: the time the chat was last open.
    panel:HookScript("OnShow", function()
        local pl = GuildOS.AlliancePlus
        Q.readMark = pl and pl.SeenAt() or nil
        Q.bottomCount = nil
    end)
    panel:HookScript("OnHide", function()
        local pl = GuildOS.AlliancePlus
        if pl then pl.MarkChatSeen() end
        Q.readMark = nil
    end)

    return refresh
end

----------------------------------------------------------------------
-- Events: the alliance's upcoming events, the Calendar's, soonest first. An ambassador creates one with the
-- Calendar's own editor, shared to the alliance, and only ambassadors approve or cancel them. Anyone in the
-- alliance can ask for a slot in another guild's event.
----------------------------------------------------------------------
local PEND_H, PEND_MAX = 22, 6
local EVENT_ROLE_NEXT = { TANK = "HEALER", HEALER = "DPS", DPS = "TANK" }

local function eventRoleName(role)
    return ({ TANK = L["Tank"], HEALER = L["Healer"], DPS = L["DPS"] })[role] or L["DPS"]
end

local function BuildEvents(panel)
    local count = UI:CreateText(panel, "", 11, C.label.r, C.label.g, C.label.b)
    count:SetPoint("TOPRIGHT", 0, -3)
    local title = UI:CreateSectionTitle(panel, "", true)
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetPoint("RIGHT", count, "LEFT", -UI.GAP, 0)
    title:SetWordWrap(false)

    local FORM_Y = 18 + UI.GAP
    local createBtn = UI:CreateButton(panel, L["Create event"], 130, 26)
    createBtn:SetPoint("TOPRIGHT", 0, -FORM_Y)
    createBtn:SetScript("OnClick", function() GuildOS.OpenAllianceEventEditor() end)

    local hint = UI:CreateText(panel, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    hint:SetPoint("TOPLEFT", 0, -(FORM_Y + 6))

    -- What happened to the last action. Errors used to go to the chat frame only, where a refused action
    -- looked like nothing had happened.
    local status = UI:CreateText(panel, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    status:SetPoint("TOPRIGHT", 0, -(FORM_Y + 26 + UI.GAP))
    status:SetJustifyH("RIGHT")
    local function feedback(ok, msg)
        if not msg or msg == "" then return end
        status:SetText(msg)
        local col = ok and C.online or C.red
        status:SetTextColor(col.r, col.g, col.b)
    end

    local holder = CreateFrame("Frame", nil, panel)
    holder:SetPoint("TOPLEFT", 0, -(FORM_Y + 26 + UI.GAP + 16 + UI.GAP))
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    local scroll, content = UI:CreateScrollFrame(holder, "GuildOSAllianceEventsScroll")
    fillScroll(scroll, content)

    local empty = UI:CreateText(content, L["No upcoming events."], 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:SetPoint("TOPLEFT", 0, 0)
    empty:Hide()

    -- The role each event's request button asks for, kept across refreshes.
    local roles = {}

    local refresh

    -- Cards are pooled, and so are the rows of pending requests inside them: WoW never frees a frame.
    local cards = {}
    local function pendRow(card, j)
        if card.pend[j] then return card.pend[j] end
        local row = {}
        row.frame = CreateFrame("Frame", nil, card.card)
        row.frame:SetHeight(PEND_H)
        row.name = UI:CreateText(row.frame, "", 11, C.text.r, C.text.g, C.text.b)
        row.name:SetPoint("LEFT", 14, 0)
        row.role = UI:CreateText(row.frame, "", 10, C.label.r, C.label.g, C.label.b)
        row.role:SetPoint("LEFT", 170, 0)
        row.no = UI:CreateButton(row.frame, L["Decline"], 84, 18)
        row.no:SetPoint("RIGHT", row.frame, "RIGHT", -6, 0)
        row.yes = UI:CreateButton(row.frame, L["Approve"], 84, 18)
        row.yes:SetPoint("RIGHT", row.no, "LEFT", -6, 0)
        row.yes:SetScript("OnClick", function(self)
            local ok, err = GuildOS.Calendar:ApproveAlliance(self.eventId, self.key)
            feedback(ok, ok and L["Request approved."] or err)
            refresh()
        end)
        row.no:SetScript("OnClick", function(self)
            local ok, err = GuildOS.Calendar:DeclineAlliance(self.eventId, self.key, "declined")
            feedback(ok, ok and L["Request declined."] or err)
            refresh()
        end)
        card.pend[j] = row
        return row
    end

    local function getCard(i)
        if cards[i] then return cards[i] end
        local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
        card:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(card),
        })
        card:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.3)

        local rail = card:CreateTexture(nil, "ARTWORK")
        rail:SetPoint("TOPLEFT", 0, 0)
        rail:SetPoint("BOTTOMLEFT", 0, 0)
        rail:SetWidth(3)

        local who = UI:CreateText(card, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
        who:SetPoint("TOPLEFT", 14, -8)
        who:SetJustifyH("LEFT")

        local when = UI:CreateText(card, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
        when:SetPoint("TOPRIGHT", -10, -9)

        local ttl = UI:CreateText(card, "", 13, C.text.r, C.text.g, C.text.b)
        ttl:SetPoint("TOPLEFT", 14, -24)
        ttl:SetJustifyH("LEFT")
        ttl:SetWordWrap(false)

        local spots = UI:CreateText(card, "", 11, C.text.r, C.text.g, C.text.b)
        spots:SetPoint("TOPRIGHT", -10, -24)

        local note = UI:CreateText(card, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        note:SetPoint("TOPLEFT", 14, -44)
        note:SetJustifyH("LEFT")
        note:SetWordWrap(true)

        local role = UI:CreateButton(card, "", 70, 22)
        role:SetScript("OnClick", function(self)
            local nextRole = EVENT_ROLE_NEXT[roles[self.eventId] or "DPS"] or "DPS"
            roles[self.eventId] = nextRole
            self.label:SetText(eventRoleName(nextRole))
        end)

        local ask = UI:CreateButton(card, L["Request slot"], 110, 22)
        ask:SetScript("OnClick", function(self)
            local ok, err = GuildOS.Calendar:RequestAllianceSlot(self.eventId, self.guild, roles[self.eventId] or "DPS", "")
            feedback(ok, ok and string.format(L["Slot requested from %s."], self.guild) or err)
            refresh()
        end)

        local state = UI:CreateText(card, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)

        local cancel = UI:CreateButton(card, L["Cancel event"], 100, 22)
        cancel:SetScript("OnClick", function(self)
            GuildOS.Calendar:Cancel(self.eventId)
            feedback(true, L["Event cancelled."])
            refresh()
        end)

        cards[i] = {
            card = card, rail = rail, who = who, when = when, ttl = ttl, spots = spots,
            note = note, role = role, ask = ask, state = state, cancel = cancel, pend = {},
        }
        return cards[i]
    end

    refresh = function()
        local ally = GuildOS.Alliance
        local cal = GuildOS.Calendar
        local canAnswer = (cal and cal:IsAllianceAmbassador()) and true or false
        local summary = ally and ally:Summary()

        local events = {}
        for _, ev in ipairs((cal and cal:AllianceEvents()) or {}) do events[#events + 1] = ev end
        for _, ev in ipairs((cal and cal:OwnAllianceEvents()) or {}) do events[#events + 1] = ev end
        table.sort(events, function(a, b) return (a.when or 0) < (b.when or 0) end)

        title:SetText((summary and summary.name) or "")
        count:SetText(string.format(L["%d upcoming"], #events))
        setShown(createBtn, canAnswer)
        hint:SetText(canAnswer and L["Ambassadors create events. Every guild in the alliance sees them."]
            or L["Only alliance ambassadors can create events. Request a slot on any event below."])

        local width = math.max(content:GetWidth(), 200)
        local y = 0
        for i, ev in ipairs(events) do
            local c = getCard(i)
            local r, g, b = ally.GuildColor(ev.guild)
            local own = ev.own and true or false
            local full = (tonumber(ev.size) or 0) > 0 and (ev.yes or 0) >= ev.size
            local pending = ev.pending or {}
            local hosting = own and canAnswer

            c.card:SetBackdropColor(C.bg2.r, C.bg2.g, C.bg2.b, 0.5)
            c.rail:SetColorTexture(r, g, b, 0.95)

            local kindText = (cal and cal:KindLabel(ev.kind)) or ev.kind
            local eyebrow = string.format("|cff%s%s|r  \194\183  |cff%s%s|r",
                ally.GuildColorHex(ev.guild), (ev.guild or "?"):upper(), hex(C.label), kindText)
            if hosting and #pending > 0 then
                eyebrow = eyebrow .. string.format("  \194\183  |cff%s%s|r", hex(C.gold), string.format(L["Requests (%d)"], #pending))
            end
            c.who:SetText(eyebrow)
            c.when:SetText(GuildOS:LocalDate("%a %b %d %H:%M", ev.when))
            c.ttl:SetText(ev.title or "")
            c.spots:SetText((tonumber(ev.size) == 0) and string.format(L["%d going"], ev.yes or 0) or string.format(L["%d/%d spots"], ev.yes or 0, ev.size or 0))

            local y0 = 44
            if ev.note and ev.note ~= "" then
                c.note:Show()
                c.note:SetWidth(width - 40)
                c.note:SetText(ev.note)
                y0 = y0 + (c.note:GetStringHeight() or 12) + 6
            else
                c.note:Hide()
            end

            -- The action row: a request for another guild's event, a status, and for the host's ambassador a cancel.
            local showAsk = not own and not full
            c.role.eventId = ev.id
            c.role.label:SetText(eventRoleName(roles[ev.id] or "DPS"))
            c.role:ClearAllPoints()
            c.role:SetPoint("TOPLEFT", c.card, "TOPLEFT", 14, -y0)
            c.ask.eventId, c.ask.guild = ev.id, ev.guild
            c.ask:ClearAllPoints()
            c.ask:SetPoint("LEFT", c.role, "RIGHT", 6, 0)
            setShown(c.role, showAsk)
            setShown(c.ask, showAsk)

            local stateText = ""
            if own then
                stateText = L["Yours"]
            elseif full then
                stateText = L["Full"]
            end
            c.state:SetText(stateText)
            c.state:ClearAllPoints()
            c.state:SetPoint("TOPLEFT", c.card, "TOPLEFT", 14, -(y0 + 5))
            setShown(c.state, not showAsk and stateText ~= "")

            c.cancel.eventId = ev.id
            c.cancel:ClearAllPoints()
            c.cancel:SetPoint("TOPRIGHT", c.card, "TOPRIGHT", -10, -y0)
            setShown(c.cancel, hosting)

            -- The host's ambassador sees the requests waiting, one row each, with Approve and Decline.
            local py = y0 + 26
            local shownPend = 0
            if hosting then
                for j, s in ipairs(pending) do
                    if j > PEND_MAX then break end
                    local row = pendRow(c, j)
                    row.frame:ClearAllPoints()
                    row.frame:SetPoint("TOPLEFT", c.card, "TOPLEFT", 0, -py)
                    row.frame:SetPoint("TOPRIGHT", c.card, "TOPRIGHT", 0, -py)
                    row.frame:Show()
                    row.name:SetText(s.name or "?")
                    row.role:SetText(eventRoleName(s.role))
                    row.yes.eventId, row.yes.key = ev.id, s.key
                    row.no.eventId, row.no.key = ev.id, s.key
                    py = py + PEND_H
                    shownPend = j
                end
            end
            for j = shownPend + 1, #c.pend do c.pend[j].frame:Hide() end

            local h = py + 8
            c.card:ClearAllPoints()
            c.card:SetPoint("TOPLEFT", 0, -y)
            c.card:SetPoint("TOPRIGHT", 0, -y)
            c.card:SetHeight(h)
            c.card:Show()
            y = y + h + UI.GAP
        end

        for i = #events + 1, #cards do cards[i].card:Hide() end

        if #events == 0 then
            empty:Show()
            y = 24
        else
            empty:Hide()
        end
        content:SetHeight(math.max(y, 1))
    end

    return refresh
end

----------------------------------------------------------------------
-- Bulletin: notices posted by any ambassador in the alliance.
----------------------------------------------------------------------
local function BuildBulletin(panel)
    ------------------------------------------------------------------
    -- Identity band. This board is the face of the alliance, so it opens
    -- with who the alliance IS: its name, as the screen's first section
    -- title, and its size. The name is held across the line up to the
    -- size, so a long one is never cut short by a width of its own, and it
    -- is the shared title in `text`, not gold caps (#371). The colour chips
    -- that stood under it went: unlabelled, they named nobody; each
    -- notice still carries its guild's colour.
    ------------------------------------------------------------------
    local count = UI:CreateText(panel, "", 11, C.label.r, C.label.g, C.label.b)
    count:SetPoint("TOPRIGHT", 0, -3)
    local title = UI:CreateSectionTitle(panel, "", true)
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetPoint("RIGHT", count, "LEFT", -UI.GAP, 0)
    title:SetWordWrap(false)

    local box = makeInput(panel, 100, { placeholder = L["Write a notice for the alliance"] })
    box:SetPoint("TOPLEFT", 0, -(18 + UI.GAP))
    box:SetPoint("RIGHT", panel, "RIGHT", -(88 + UI.GAP), 0)
    box:SetHeight(26)

    local postBtn = UI:CreateButton(panel, L["Post"], 88, 26)
    postBtn:SetPoint("TOPRIGHT", 0, -(18 + UI.GAP))

    local hint = UI:CreateText(panel, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    hint:SetPoint("TOPLEFT", 0, -(18 + UI.GAP + 26 + 4))

    local holder = CreateFrame("Frame", nil, panel)
    holder:SetPoint("TOPLEFT", 0, -(18 + UI.GAP + 26 + 4 + 14 + UI.GAP))
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    local scroll, content = UI:CreateScrollFrame(holder, "GuildOSAllianceBoardScroll")
    fillScroll(scroll, content)

    local empty = UI:CreateText(content, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    empty:Hide()

    local refresh

    -- Notice cards, pooled: WoW never frees a frame.
    local cards = {}
    local function getCard(i)
        if cards[i] then return cards[i] end
        local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
        card:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(card),
        })
        card:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.3)

        local rail = card:CreateTexture(nil, "ARTWORK")
        rail:SetPoint("TOPLEFT", 0, 0)
        rail:SetPoint("BOTTOMLEFT", 0, 0)
        rail:SetWidth(3)

        -- Eyebrow: who said it, institutionally. Small and uppercase in the
        -- guild colour, so it reads as a stamp rather than as body text.
        local who = UI:CreateText(card, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
        who:SetPoint("TOPLEFT", 14, -8)
        who:SetJustifyH("LEFT")

        local when = UI:CreateText(card, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
        when:SetPoint("TOPRIGHT", -26, -9)

        -- The notice is the biggest thing on the card. It is the only part
        -- anyone opened this tab to read.
        local body = UI:CreateText(card, "", 13, C.text.r, C.text.g, C.text.b)
        body:SetPoint("TOPLEFT", 14, -24)
        body:SetJustifyH("LEFT")
        body:SetWordWrap(true)

        local del = CreateFrame("Button", nil, card)
        del:SetSize(18, 18)
        del:SetPoint("TOPRIGHT", -5, -5)
        del.fs = del:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(del.fs, 13)
        del.fs:SetPoint("CENTER")
        del.fs:SetText("\195\151")
        del.fs:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b)
        del:SetScript("OnEnter", function() del.fs:SetTextColor(C.red.r, C.red.g, C.red.b) end)
        del:SetScript("OnLeave", function() del.fs:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b) end)
        del:SetScript("OnClick", function(self)
            local ok, err = ALLY():RemoveBoardPost(self.postId)
            if not ok and err then GuildOS:Print(err) end
            refresh()
        end)

        -- Who has read it: only the posting guild's ambassadors see this.
        local seenFS = UI:CreateText(card, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
        seenFS:SetPoint("BOTTOMRIGHT", -10, 6)
        cards[i] = { card = card, rail = rail, who = who, when = when, body = body, del = del, seenFS = seenFS }
        return cards[i]
    end

    postBtn:SetScript("OnClick", function()
        local ok, err = ALLY():PostBoard(box:GetText())
        if ok then
            box:SetText("")
        elseif err then
            GuildOS:Print(err)
        end
        refresh()
    end)
    box:SetScript("OnEnterPressed", function() postBtn:Click() end)

    refresh = function()
        local ally = ALLY()
        local Ally = GuildOS.Alliance

        local summary = ally and ally:Summary()
        title:SetText((summary and summary.name) or "")
        count:SetText(summary
            and guildCountText(#summary.guilds, summary.members) or "")

        local canPost = ally and ally:CanAdminister()
        setShown(box, canPost)
        setShown(postBtn, canPost)
        hint:SetText(canPost and L["Ambassadors can post. Everyone in the alliance sees it."]
            or L["Only alliance ambassadors can post here."])

        local posts = (ally and ally.BoardPosts and ally:BoardPosts()) or {}
        local mine = ally and ally:MyGuildName()
        -- The wrap width of a notice; the cards hang by both sides of the list (#371).
        local width = math.max(content:GetWidth(), 200)
        local y = 0

        for i, p in ipairs(posts) do
            local c = getCard(i)
            local r, g, b = Ally.GuildColor(p.guild)

            c.card:SetBackdropColor(C.bg2.r, C.bg2.g, C.bg2.b, 0.5)
            c.rail:SetColorTexture(r, g, b, 0.95)

            -- Who wrote it and in what role: the guild, then the poster, then their rank.
            local eyebrow = string.format("|cff%s%s|r  \194\183  |cff%s%s|r",
                Ally.GuildColorHex(p.guild), (p.guild or "?"):upper(), hex(C.text), p.by or "?")
            if p.role and p.role ~= "" then
                eyebrow = eyebrow .. string.format("  \194\183  |cff%s%s|r", hex(C.label), p.role)
            end
            c.who:SetText(eyebrow)
            -- When it was written, to the minute, and how long ago that was.
            if p.ts and p.ts > 0 then
                c.when:SetText(GuildOS:LocalDate("%a %H:%M", p.ts) .. "  \194\183  " .. GuildOS:TimeAgo(p.ts))
            else
                c.when:SetText("")
            end

            c.body:SetWidth(width - 40)
            c.body:SetText(p.text or "")

            -- Only your own guild's notices can be pulled, and only by an
            -- ambassador: the same independence rule as the rest of the pact.
            c.del.postId = p.id
            setShown(c.del, canPost and p.guild == mine)

            local showSeen = false
            local plus = GuildOS.AlliancePlus
            if plus and canPost and p.guild == mine and p.id then
                local total, by = plus.SeenCount(p.id)
                local parts = {}
                for gname, n in pairs(by) do parts[#parts + 1] = { GuildOS.AllianceChat.ShortTag(gname), n } end
                table.sort(parts, function(a, b) return a[2] > b[2] end)
                for k, v in ipairs(parts) do parts[k] = v[1] .. " " .. v[2] end
                c.seenFS:SetText(total > 0
                    and string.format("Seen by %d  (%s)", total, table.concat(parts, ", "))
                    or "Not seen by anyone yet")
                showSeen = true
            end
            setShown(c.seenFS, showSeen)

            local h = math.max(46, (c.body:GetStringHeight() or 12) + 34 + (showSeen and 14 or 0))
            c.card:ClearAllPoints()
            c.card:SetPoint("TOPLEFT", 0, -y)
            c.card:SetPoint("TOPRIGHT", 0, -y)
            c.card:SetHeight(h)
            c.card:Show()
            y = y + h + UI.GAP
        end

        for i = #posts + 1, #cards do cards[i].card:Hide() end
        if panel:IsVisible() and GuildOS.AlliancePlus then pcall(GuildOS.AlliancePlus.NoteBulletinViewed) end

        if #posts == 0 then
            -- An empty board is an invitation, not a status report.
            empty:SetText(canPost and L["Nothing here yet. Welcome the allied guilds."]
                or L["Nothing here yet."])
            empty:SetPoint("TOPLEFT", 0, 0)
            empty:Show()
            y = 24
        else
            empty:Hide()
        end
        content:SetHeight(math.max(y, 1))
    end

    return refresh
end

----------------------------------------------------------------------
-- Manage: found, invite, block, remove, leave, and the channel toggle.
----------------------------------------------------------------------
local function BuildManage(panel)
    local notOfficer = UI:CreateText(panel, L["Only officers can manage the alliance."],
        12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    notOfficer:SetPoint("TOPLEFT", 0, 0)

    -- A scrolling body: with the section titles' spacing (#371) an ambassador's view runs past a
    -- 620px window, and the window clips what does not fit. The layouts below set its height.
    local bodyScroll, body = UI:CreateScrollFrame(panel, nil)
    bodyScroll:SetPoint("TOPLEFT", 0, 0)
    bodyScroll:SetPoint("BOTTOMRIGHT", 0, 0)
    UI:BindScrollChildWidth(bodyScroll, body)

    -- Each block opens with the shared section title (#371): the first of a view has no rule, every
    -- later one a 1px rule above it, which is a region of `body`, shown and hidden with its title.
    local function sectionTitle(text, first)
        return UI:CreateSectionTitle(body, text, first)
    end

    ------------------------------------------------------------------
    -- No pact yet. JOINING comes first and is one field: almost every guild
    -- joins, exactly one founds.
    ------------------------------------------------------------------
    local joinHdr = sectionTitle(L["Join an alliance"], true)
    local joinBox = makeInput(body, 100)
    local joinBtn = UI:CreateButton(body, L["Join"], 90, 24)
    local joinHint = UI:CreateText(body, L["Paste the invite an ambassador gave you."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)

    -- Fallback, shown ONLY after a join failed to find anybody. The mesh
    -- normally supplies the contact, so asking up front would be friction
    -- charged to everyone to cover a minority case. A warning, so `warn`.
    local joinWarn = UI:CreateText(body, "", 10, C.warn.r, C.warn.g, C.warn.b)
    addFlexHint(joinWarn)
    joinWarn:SetJustifyH("LEFT")
    joinWarn:SetWordWrap(true)
    local contactBox = makeInput(body, 200)
    local contactBtn = UI:CreateButton(body, L["Try with this name"], 140, 24)
    contactBtn:SetPoint("LEFT", contactBox, "RIGHT", 8, 0)

    -- /outlawos ally request: no invite in hand, ask an officer of a guild already in the alliance (#142).
    local reqHdr = sectionTitle(L["Ask to join an alliance"])
    local reqTagBox = makeInput(body, 110)
    local reqWhoBox = makeInput(body, 200)
    reqWhoBox:SetPoint("LEFT", reqTagBox, "RIGHT", 8, 0)
    local reqBtn = UI:CreateButton(body, L["Send request"], 120, 24)
    reqBtn:SetPoint("LEFT", reqWhoBox, "RIGHT", 8, 0)
    local reqHint = UI:CreateText(body, L["Alliance tag and an officer of a guild already in it. They approve the request."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)

    -- The rule over this title is the line that used to stand alone between joining and founding.
    local foundHdr = sectionTitle(L["Found an alliance"])
    local tagBox = makeInput(body, 110)
    local nameBox = makeInput(body, 240)
    nameBox:SetPoint("LEFT", tagBox, "RIGHT", 8, 0)
    local foundBtn = UI:CreateButton(body, L["Create"], 90, 24)
    foundBtn:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    local foundHint = UI:CreateText(body, L["Tag (letters and numbers) and a display name."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)

    -- Invite / block, shown once a pact exists.
    local inviteHdr = sectionTitle(L["Invite a guild"], true)
    inviteHdr:SetPoint("TOPLEFT", 0, 0)
    local inviteBox = makeInput(body, 200)
    inviteBox:SetPoint("TOPLEFT", 0, -TITLE_H)
    local inviteBtn = UI:CreateButton(body, L["Invite"], 90, 24)
    inviteBtn:SetPoint("LEFT", inviteBox, "RIGHT", UI.GAP, 0)
    local inviteHint = UI:CreateText(body,
        L["Name any officer of that guild. They get a prompt and must accept."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)
    inviteHint:SetPoint("TOPLEFT", 0, -(TITLE_H + 24 + 6))

    ------------------------------------------------------------------
    -- Ambassadors. Rows are POOLED (created once, shown/hidden), because
    -- WoW never frees a frame: rebuilding them per refresh would leak.
    ------------------------------------------------------------------
    local ambHdr = sectionTitle(L["Ambassadors of this guild"])
    local ambRows = {}
    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, body)
        row:SetSize(360, 20)
        row.name = UI:CreateText(row, "", 11, C.text.r, C.text.g, C.text.b)
        row.name:SetPoint("LEFT", 0, 0)
        row.name:SetWidth(250)
        row.name:SetJustifyH("LEFT")
        row.del = UI:CreateButton(row, L["Remove"], 80, 18)
        row.del:SetPoint("LEFT", 264, 0)
        row:Hide()
        ambRows[i] = row
    end
    local ambBox = makeInput(body, 200)
    local ambAddBtn = UI:CreateButton(body, L["Add"], 90, 24)
    ambAddBtn:SetPoint("LEFT", ambBox, "RIGHT", 8, 0)
    local ambHint = UI:CreateText(body,
        L["Ambassadors speak for the guild: they invite, approve slots and post."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)
    -- Vacancy state: shown instead of the list when the guild lost them all.
    local ambWarn = UI:CreateText(body, "", 11, C.red.r, C.red.g, C.red.b)
    addFlexHint(ambWarn)
    ambWarn:SetJustifyH("LEFT")
    ambWarn:SetWordWrap(true)
    local ambClaimBtn = UI:CreateButton(body, L["Claim ambassador"], 170, 24)

    -- Join code. Shown ONLY to ambassadors: it is stored on every member's
    -- client (they all have to validate it) so this is a deterrent against
    -- casual sharing rather than real secrecy, and the hint says as much.
    local codeHdr = sectionTitle(L["Join code"])
    local codeBox = makeInput(body, 140)
    codeBox:SetAutoFocus(false)
    codeBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    local codeNewBtn = UI:CreateButton(body, L["New code"], 100, 24)
    codeNewBtn:SetPoint("LEFT", codeBox, "RIGHT", 8, 0)
    local codeHint = UI:CreateText(body,
        L["A guild with this code joins without anyone having to approve. Anyone in the alliance can be the contact."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)
    addFlexHint(codeHint)
    codeHint:SetJustifyH("LEFT")
    codeHint:SetWordWrap(true)

    local blockHdr = sectionTitle(L["Ignore a guild locally"])
    local blockBox = makeInput(body, 200)
    local blockBtn = UI:CreateButton(body, L["Block"], 90, 24)
    blockBtn:SetPoint("LEFT", blockBox, "RIGHT", 8, 0)
    local unblockBtn = UI:CreateButton(body, L["Unblock"], 90, 24)
    unblockBtn:SetPoint("LEFT", blockBtn, "RIGHT", 6, 0)
    local blockHint = UI:CreateText(body,
        L["Only affects you. The pact is untouched and nobody is told."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)

    local removeHdr = sectionTitle(L["Remove a guild from the pact"])
    local removeBox = makeInput(body, 200)
    local removeBtn = UI:CreateButton(body, L["Remove"], 90, 24)
    removeBtn:SetPoint("LEFT", removeBox, "RIGHT", 8, 0)
    local removeHint = UI:CreateText(body, L["Only the founding guild can do this."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)

    -- The channel and leaving have no title of their own: a rule closes the block above them.
    local chatRule = UI:CreateSeparator(body)
    local chatBtn = UI:CreateButton(body, L["Alliance chat"], 150, 24)
    local chatHint = UI:CreateText(body,
        L["A custom channel is public: anyone who guesses the name can join. Keep secrets out of it."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)
    addFlexHint(chatHint)
    chatHint:SetJustifyH("LEFT")
    chatHint:SetWordWrap(true)

    -- Channel ownership goes to whoever joined first, which is usually not an
    -- ambassador, so the people who need to moderate cannot. This hands it over
    -- in one action. Only the owner can, so it hides for everyone else.
    local modBtn = UI:CreateButton(body, L["Give ambassadors channel moderation"], 250, 24)
    modBtn:SetScript("OnClick", function()
        local n = GuildOS.AllianceChat and GuildOS.AllianceChat:PromoteAmbassadors() or 0
        if n > 0 then
            GuildOS:Print(string.format(L["Asked the server to promote %d ambassador(s)."], n))
        else
            GuildOS:Print(L["Only the channel owner can do that."])
        end
    end)

    local leaveBtn = UI:CreateButton(body, L["Leave the alliance"], 170, 24)

    -- A later section title's rule is its own region: it goes in the group with its title.
    local foundGroup  = { joinHdr, joinBox, joinBtn, joinHint,
                          foundHdr, foundHdr.rule, tagBox, nameBox, foundBtn, foundHint,
                          reqHdr, reqHdr.rule, reqTagBox, reqWhoBox, reqBtn, reqHint }
    -- Set by a join that could not find anybody on the mesh.
    local needContact = false
    local memberGroup = { inviteHdr, inviteBox, inviteBtn, inviteHint, ambHdr, ambHdr.rule,
                          blockHdr, blockHdr.rule, blockBox, blockBtn, unblockBtn, blockHint,
                          removeHdr, removeHdr.rule, removeBox, removeBtn, removeHint,
                          chatRule, chatBtn, chatHint, modBtn, leaveBtn,
                          codeHdr, codeHdr.rule, codeBox, codeNewBtn, codeHint }

    local function say(ok, err)
        if not ok and err then GuildOS:Print(err) end
    end

    local refresh   -- forward declaration so handlers can re-render

    -- The no-pact side also runs on an offset, because the contact fallback
    -- appears and disappears between renders.
    -- Flush with the screen's left edge, a title's field TITLE_H under it, and SECTION_ABOVE over every
    -- later title for its rule (#371). HINT_H: a one-line hint and the gap under it.
    local HINT_H = 14
    local function layoutJoin()
        local y = 0
        joinHdr:SetPoint("TOPLEFT", 0, -y);   y = y + TITLE_H
        joinBox:SetPoint("TOPLEFT", 0, -y)
        joinBox:SetPoint("RIGHT", body, "RIGHT", -(90 + UI.GAP), 0)
        joinBtn:SetPoint("TOPRIGHT", 0, -y);  y = y + 30
        joinHint:SetPoint("TOPLEFT", 0, -y);  y = y + HINT_H
        if needContact then
            y = y + UI.GAP
            joinWarn:SetPoint("TOPLEFT", 0, -y);   y = y + 30
            contactBox:SetPoint("TOPLEFT", 0, -y); y = y + 24
        end
        y = y + SECTION_ABOVE
        reqHdr:SetPoint("TOPLEFT", 0, -y);     y = y + TITLE_H
        reqTagBox:SetPoint("TOPLEFT", 0, -y);  y = y + 30
        reqHint:SetPoint("TOPLEFT", 0, -y);    y = y + HINT_H + SECTION_ABOVE
        foundHdr:SetPoint("TOPLEFT", 0, -y);   y = y + TITLE_H
        tagBox:SetPoint("TOPLEFT", 0, -y);     y = y + 30
        foundHint:SetPoint("TOPLEFT", 0, -y);  y = y + HINT_H
        body:SetHeight(y + UI.GAP)
    end

    -- Everything under the invite block is laid out with a running offset,
    -- because the ambassador list grows and shrinks. Fixed offsets would either
    -- overlap or leave a hole.
    local function layout(ambCount, vacancy, showCode)
        local y = TITLE_H + 30 + HINT_H + SECTION_ABOVE
        ambHdr:SetPoint("TOPLEFT", 0, -y)
        y = y + TITLE_H
        for i, row in ipairs(ambRows) do
            if i <= ambCount then
                row:SetPoint("TOPLEFT", 0, -y)
                y = y + 20
            end
        end
        if vacancy then
            ambWarn:SetPoint("TOPLEFT", 0, -y)
            y = y + 32
            ambClaimBtn:SetPoint("TOPLEFT", 0, -y)
            y = y + 24
        else
            ambBox:SetPoint("TOPLEFT", 0, -(y + 4))
            y = y + 34
            ambHint:SetPoint("TOPLEFT", 0, -y)
            y = y + HINT_H
        end

        -- The join code is for ambassadors only: hidden, it leaves no hole.
        if showCode then
            y = y + SECTION_ABOVE
            codeHdr:SetPoint("TOPLEFT", 0, -y);     y = y + TITLE_H
            codeBox:SetPoint("TOPLEFT", 0, -y);     y = y + 28
            codeHint:SetPoint("TOPLEFT", 0, -y);    y = y + 26
        end
        y = y + SECTION_ABOVE
        blockHdr:SetPoint("TOPLEFT", 0, -y);    y = y + TITLE_H
        blockBox:SetPoint("TOPLEFT", 0, -y);    y = y + 28
        blockHint:SetPoint("TOPLEFT", 0, -y);   y = y + HINT_H + SECTION_ABOVE
        removeHdr:SetPoint("TOPLEFT", 0, -y);   y = y + TITLE_H
        removeBox:SetPoint("TOPLEFT", 0, -y);   y = y + 28
        removeHint:SetPoint("TOPLEFT", 0, -y);  y = y + HINT_H + SECTION_ABOVE
        chatRule:SetPoint("TOPLEFT", 0, -(y - 12))
        chatRule:SetPoint("TOPRIGHT", 0, -(y - 12))
        chatBtn:SetPoint("TOPLEFT", 0, -y);     y = y + 28
        chatHint:SetPoint("TOPLEFT", 0, -y);    y = y + 30
        modBtn:SetPoint("TOPLEFT", 0, -y);      y = y + 30
        leaveBtn:SetPoint("TOPLEFT", 0, -y);    y = y + 24
        body:SetHeight(y + UI.GAP)
    end

    ambAddBtn:SetScript("OnClick", function()
        local who = ambBox:GetText()
        local ok, err = ALLY():AddAmbassador(who)
        say(ok, err)
        if ok then
            GuildOS:Print(string.format(L["%s is now an ambassador."], who))
            ambBox:SetText("")
        end
        refresh()
    end)

    codeNewBtn:SetScript("OnClick", function()
        local ok, res = ALLY():RegenerateCode()
        if ok then
            GuildOS:Print(string.format(L["New join code: %s"], res))
        elseif res then
            GuildOS:Print(res)
        end
        refresh()
    end)

    ambClaimBtn:SetScript("OnClick", function()
        local ok, err = ALLY():ClaimAmbassador()
        say(ok, err)
        if ok then GuildOS:Print(L["You are now an ambassador of this guild."]) end
        refresh()
    end)

    local function tryJoin(contact)
        local ok, err, marker = ALLY():JoinWithToken(joinBox:GetText(), contact)
        if ok then
            GuildOS:Print(L["Join sent. If somebody from that alliance is online you are in."])
            joinBox:SetText("")
            contactBox:SetText("")
            needContact = false
        else
            needContact = (marker == "needContact")
            if needContact then
                joinWarn:SetText(L["Nobody from that alliance is visible right now. Name anyone in it and try again."])
            end
            if err then GuildOS:Print(err) end
        end
        refresh()
    end

    joinBtn:SetScript("OnClick", function() tryJoin(nil) end)
    joinBox:SetScript("OnEnterPressed", function() joinBtn:Click() end)
    contactBtn:SetScript("OnClick", function() tryJoin(contactBox:GetText()) end)
    reqBtn:SetScript("OnClick", function()
        local who = strtrim(reqWhoBox:GetText() or "")
        local ok, err = ALLY():RequestJoin(reqTagBox:GetText(), who)
        say(ok, err)
        if ok then GuildOS:Print(string.format(L["Join request sent to %s."], who)) end
    end)
    contactBox:SetScript("OnEnterPressed", function() contactBtn:Click() end)

    foundBtn:SetScript("OnClick", function()
        local ok, err = ALLY():Create(tagBox:GetText(), nameBox:GetText())
        say(ok, err)
        if ok then
            tagBox:SetText("")
            nameBox:SetText("")
            if GuildOS.AllianceChat then GuildOS.AllianceChat:Join() end
        end
        refresh()
    end)

    inviteBtn:SetScript("OnClick", function()
        local target = inviteBox:GetText()
        local ok, err = ALLY():Invite(target)
        say(ok, err)
        if ok then
            GuildOS:Print(string.format(L["Invite sent to %s."], target))
            inviteBox:SetText("")
        end
        refresh()
    end)

    blockBtn:SetScript("OnClick", function()
        say(ALLY():Block(blockBox:GetText()))
        blockBox:SetText("")
        refresh()
    end)

    unblockBtn:SetScript("OnClick", function()
        say(ALLY():Unblock(blockBox:GetText()))
        blockBox:SetText("")
        refresh()
    end)

    removeBtn:SetScript("OnClick", function()
        local guild = removeBox:GetText()
        GuildOS:ShowDialog("GUILDOS_ALLY_REMOVE",
            string.format(L["Remove %s from the alliance?"], guild), nil,
            { guild = guild, after = function() removeBox:SetText(""); refresh() end })
    end)

    chatBtn:SetScript("OnClick", function()
        local chat = GuildOS.AllianceChat
        if not chat then return end
        chat:SetEnabled(not chat:Prefs().chat)
        refresh()
    end)

    leaveBtn:SetScript("OnClick", function()
        GuildOS:ShowDialog("GUILDOS_ALLY_LEAVE",
            L["Leave the alliance? Your guild stops sharing and stops receiving."], nil,
            { after = function() refresh() end })
    end)

    refresh = function()
        local ally = ALLY()
        local isOfficer = GuildOS:IsOfficer()
        setShown(notOfficer, not isOfficer)
        setShown(body, isOfficer)
        if not isOfficer then return end

        local hasPact = ally and ally:Get() ~= nil
        for _, w in ipairs(foundGroup) do setShown(w, not hasPact) end
        for _, w in ipairs(memberGroup) do setShown(w, hasPact) end
        if not hasPact then
            for _, row in ipairs(ambRows) do row:Hide() end
            ambBox:Hide(); ambAddBtn:Hide(); ambHint:Hide()
            ambWarn:Hide(); ambClaimBtn:Hide()
            setShown(joinWarn, needContact)
            setShown(contactBox, needContact)
            setShown(contactBtn, needContact)
            layoutJoin()
            return
        end
        joinWarn:Hide(); contactBox:Hide(); contactBtn:Hide()

        ------------------------------------------------------------------
        -- Ambassadors
        ------------------------------------------------------------------
        local entry = ally:_MyEntry()
        local list = (entry and entry.ambassadors) or {}
        local me = (Ambiguate and Ambiguate(GuildOS.Compat.PlayerName() or "", "short")) or GuildOS.Compat.PlayerName()
        local vacancy = GuildOS.Alliance._CanClaimAmbassador(list, ally:_GuildRosterShortSet())
        local canEdit = ally:CanAdminister()

        for i, row in ipairs(ambRows) do
            local amb = list[i]
            if amb and not vacancy then
                local label = amb
                if amb:lower() == tostring(me):lower() then
                    label = label .. "  " .. L["(you)"]
                end
                row.name:SetText(label)
                -- Never offer to remove the last one: that would lock the guild
                -- out of its own pact, and the module refuses it anyway.
                setShown(row.del, canEdit and #list > 1)
                row.del:SetScript("OnClick", function()
                    local ok, err = ALLY():RemoveAmbassador(amb)
                    say(ok, err)
                    if ok then
                        GuildOS:Print(string.format(L["%s is no longer an ambassador."], amb))
                    end
                    refresh()
                end)
                row:Show()
            else
                row:Hide()
            end
        end

        setShown(ambWarn, vacancy)
        setShown(ambClaimBtn, vacancy)
        setShown(ambBox, not vacancy and canEdit)
        setShown(ambAddBtn, not vacancy and canEdit)
        setShown(ambHint, not vacancy)
        if vacancy then
            ambWarn:SetText(L["No ambassador of this guild is on the roster any more. Without one this guild cannot invite, approve slots or post."])
        end
        -- Ambassadors only. A plain officer manages the pact but does not
        -- get the code to hand around.
        local isAmb = ally:CanAdminister()
        layout(vacancy and 0 or #list, vacancy, isAmb)
        if not vacancy then
            ambAddBtn:SetPoint("LEFT", ambBox, "RIGHT", 8, 0)
        end

        -- Enable/Disable rather than SetEnabled: both exist on Button and
        -- EditBox in this client, these two are the ones guaranteed to.
        local isOwner = ally:Get().owner == ally:MyGuildName()
        if isOwner then
            removeBtn:Enable()
            removeBox:Enable()
        else
            removeBtn:Disable()
            removeBox:Disable()
        end

        for _, w in ipairs({ codeHdr, codeHdr.rule, codeBox, codeNewBtn, codeHint }) do
            setShown(w, isAmb)
        end
        if isAmb then
            codeBox:SetText(ally:JoinToken() or "")
            if ally:Get().owner == ally:MyGuildName() then
                codeNewBtn:Enable()
            else
                codeNewBtn:Disable()
            end
        end

        local chat = GuildOS.AllianceChat
        local on = chat and chat:Prefs().chat
        -- UI:CreateButton has no SetText; the label is a child FontString.
        chatBtn.label:SetText(on and L["Alliance chat: on"] or L["Alliance chat: off"])
    end

    return refresh
end

----------------------------------------------------------------------
-- Setup: the alliance code, the GreenWall way (issue #348). One code, the same
-- in every guild; an officer saves it and the guild hands it to every member.
----------------------------------------------------------------------
local function BuildSetup(panel)
    local LINK = function() return GuildOS.AllianceLink end

    -- The screen's first section title, then form labels in `text` over their fields (#371).
    local hdr = UI:CreateSectionTitle(panel, L["Alliance code"], true)
    hdr:SetPoint("TOPLEFT", 0, 0)
    local status = UI:CreateText(panel, "", 11, C.text.r, C.text.g, C.text.b)
    status:SetPoint("TOPLEFT", 0, -TITLE_H)
    status:SetJustifyH("LEFT")

    local tagLbl = UI:CreateText(panel, L["Tag (letters and numbers)"], 11)
    tagLbl:SetPoint("TOPLEFT", 0, -50)
    local tagBox = makeInput(panel, 110)
    tagBox:SetPoint("TOPLEFT", 0, -68)
    local guildsLbl = UI:CreateText(panel, L["Guilds, separated by ;"], 11)
    guildsLbl:SetPoint("TOPLEFT", 0, -100)
    local guildsBox = makeInput(panel, 420)
    guildsBox:SetPoint("TOPLEFT", 0, -118)
    local genBtn = UI:CreateButton(panel, L["Generate"], 110, 24)
    genBtn:SetPoint("LEFT", guildsBox, "RIGHT", UI.GAP, 0)

    local lineBox = makeInput(panel, 540)
    lineBox:SetPoint("TOPLEFT", 0, -(118 + 24 + UI.GAP + 4))
    lineBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    local writeBtn = UI:CreateButton(panel, L["Save for the guild"], 170, 24)
    writeBtn:SetPoint("TOPLEFT", lineBox, "BOTTOMLEFT", 0, -UI.GAP)
    local removeBtn = UI:CreateButton(panel, L["Turn off for the guild"], 170, 24)
    removeBtn:SetPoint("LEFT", writeBtn, "RIGHT", UI.GAP, 0)

    local hint = UI:CreateText(panel, L["Paste this same code in Alliance > Setup in every guild of the alliance and save. OutlawOS hands it to every member of the guild: no ambassadors, nobody in particular has to be online."],
        10, C.textDim.r, C.textDim.g, C.textDim.b)
    hint:SetPoint("TOPLEFT", writeBtn, "BOTTOMLEFT", 0, -UI.GAP)
    hint:SetWidth(540)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    addFlexHint(hint)

    local refresh
    local function say(ok, err)
        if not ok and err then GuildOS:Print(err) end
    end

    genBtn:SetScript("OnClick", function()
        local link = LINK()
        if not link then return end
        local names = {}
        for name in (guildsBox:GetText() .. ";"):gmatch("([^;]*);") do
            name = strtrim(name)
            if name ~= "" then names[#names + 1] = name end
        end
        local mine = ALLY() and ALLY():MyGuildName()
        local has = false
        for _, n in ipairs(names) do if n == mine then has = true end end
        if mine and not has then table.insert(names, 1, mine) end
        local tag = GuildOS.Alliance.NormalizeTag(tagBox:GetText())
        if tag == "" or #names < 2 then
            GuildOS:Print(L["Name at least two guilds, this one included."])
            return
        end
        -- The same tag keeps its key, so the guilds already set need nothing new but the list.
        local cfg = link:Config()
        local key = (cfg and cfg.tag == tag) and cfg.key or link.NewKey()
        lineBox:SetText(link.Build(tag, key, names))
        lineBox:HighlightText()
    end)
    writeBtn:SetScript("OnClick", function()
        local link = LINK()
        if not link then return end
        local ok, err = link:SetCode(strtrim(lineBox:GetText() or ""))
        say(ok, err)
        if ok then GuildOS:Print(L["Saved. The guild gets it now."]) end
        refresh()
    end)
    removeBtn:SetScript("OnClick", function()
        local link = LINK()
        if not link then return end
        say(link:SetCode(nil))
        refresh()
    end)

    refresh = function()
        local link = LINK()
        if not link then return end
        local cfg = link:Config()
        local mine = ALLY() and ALLY():MyGuildName()
        if cfg and mine and cfg.guilds[mine] then
            status:SetText(string.format(L["Active: %s, %d guilds."], cfg.tag, #cfg.order))
        elseif cfg then
            status:SetText(L["The code does not name this guild."])
        else
            status:SetText(L["No alliance set up for this guild."])
        end
        local officer = GuildOS:IsOfficer()
        for _, w in ipairs({ tagLbl, tagBox, guildsLbl, guildsBox, genBtn, lineBox, writeBtn, removeBtn, hint }) do
            setShown(w, officer)
        end
        if not officer then return end
        if not lineBox:HasFocus() then
            local line = link:Suggest()
            local parsed = line and link.Parse(line)
            lineBox:SetText(line or "")
            if parsed and tagBox:GetText() == "" then
                tagBox:SetText(parsed.tag)
                guildsBox:SetText(table.concat(parsed.order, "; "))
            end
        end
        if link:Config() then removeBtn:Enable() else removeBtn:Disable() end
    end
    return refresh
end

----------------------------------------------------------------------
-- Confirmations
----------------------------------------------------------------------
local function registerPopups()
    if GuildOS.Dialogs["GUILDOS_ALLY_REMOVE"] then return end

    GuildOS.Dialogs["GUILDOS_ALLY_REMOVE"] = {
        text = "%s", button1 = L["Remove"], button2 = L["Cancel"],
        OnAccept = function(self)
            local d = self and self.data
            if not d then return end
            local ok, err = GuildOS.Alliance:RemoveGuild(d.guild)
            if not ok and err then GuildOS:Print(err) end
            if d.after then d.after() end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }

    GuildOS.Dialogs["GUILDOS_ALLY_BAN"] = {
        text = "%s", button1 = L["Ban"], button2 = L["Cancel"],
        OnAccept = function(self)
            local d = self and self.data
            if d and d.name and GuildOS.AllianceChat:Ban(d.name) then
                GuildOS:Print(string.format(L["Asked the server to ban %s from the channel."], d.name))
            end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }

    GuildOS.Dialogs["GUILDOS_ALLY_LEAVE"] = {
        text = "%s", button1 = L["Leave"], button2 = L["Cancel"],
        OnAccept = function(self)
            local ok, err = GuildOS.Alliance:Leave()
            if not ok and err then GuildOS:Print(err) end
            local d = self and self.data
            if d and d.after then d.after() end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

----------------------------------------------------------------------
-- Entry point, called from UI/RosterFrame.lua
----------------------------------------------------------------------
-- Bulletin first: it is the alliance's front page, the thing an allied leader
-- should land on. Bulletin and Chat need a pact to mean anything, so they hide
-- until there is one, and the panel opens on whichever tab is first VISIBLE.
local SUBTABS = {
    { key = "bulletin", label = L["Bulletin"], needsPact = true },
    { key = "chat",     label = L["Chat"],     needsPact = true },
    { key = "events",   label = L["Events"],   needsPact = true },
    -- The alliance applications: for ambassadors only, the ones who can accept or decline them.
    { key = "applications", label = L["Applications"], needsAmbassador = true },
    { key = "members",  label = "Members",     needsPact = true, plus = true },
    { key = "calendar", label = "Calendar",    needsPact = true, plus = true },
    { key = "raids",    label = "Raids",       needsPact = true, plus = true },
    { key = "tools",    label = "Tools",       needsPact = true, plus = true },
    { key = "overview", label = L["Overview"] },
    { key = "setup",    label = L["Setup"] },
    { key = "manage",   label = L["Manage"] },
}

function GuildOS:CreateAlliancePanel(parent, _mainFrame)
    registerPopups()
    parent.subPanels = {}
    parent.activeSub = nil

    -- Left-anchored: UI:FlowBar reads GetWidth, and a frame pinned on both
    -- sides reports a stale width in the frame its container was resized.
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", 10, -8)
    bar:SetSize(400, 28)
    UI:StyleSubTabBar(bar)

    local btns = {}
    local function selectSub(key)
        parent.activeSub = key
        for k, info in pairs(parent.subPanels) do info.panel:SetShown(k == key) end
        for k, btn in pairs(btns) do btn:SetActive(k == key) end
        local info = parent.subPanels[key]
        if info and info.refresh then GuildOS:SafeCall(info.refresh) end
    end
    parent.SelectSub = selectSub

    for _, t in ipairs(SUBTABS) do
        local btn = UI:CreateTab(bar, t.label, TAB_MIN_W, true)
        btn:SetWidth(math.max(TAB_MIN_W, math.ceil(btn.label:GetStringWidth()) + TAB_PAD))
        btn:SetScript("OnClick", function() selectSub(t.key) end)
        btns[t.key] = btn
    end

    -- Flow the VISIBLE tabs only, so hiding Chat and Bulletin without a
    -- pact leaves no gap in the bar. UI:FlowBar wraps to a second row when
    -- the window is too narrow, and its returned height is what pushes the
    -- sub-panels down.
    local function isAmbassador()
        local A = GuildOS.Alliance
        return (A and A.IsMyAmbassador and A:IsMyAmbassador()) and true or false
    end

    local hasPactNow = false
    local function layoutTabs(hasPact)
        hasPactNow = hasPact
        local visible, first = {}, nil
        for _, t in ipairs(SUBTABS) do
            local btn = btns[t.key]
            local show = (hasPact or not t.needsPact) and (not t.needsAmbassador or isAmbassador())
                and (not t.plus or parent.subPanels[t.key] ~= nil)
            setShown(btn, show)
            if show then
                visible[#visible + 1] = btn
                first = first or t.key
            end
        end
        UI:FlowBar(bar, visible, { gap = 4, rowGap = 4, rowH = TAB_H })
        return first
    end

    -- Anchored to the bar, not a fixed offset, so a wrapped two-row tab
    -- bar pushes the content down instead of hiding behind it. Flush with the
    -- bar's left edge, UI.GAP under it, ending UI.GAP short of its right edge
    -- (the bar spans the parent less 10px a side), as every screen does (#371).
    local function makeSubPanel()
        local p = CreateFrame("Frame", nil, parent)
        p:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -UI.GAP)
        p:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -(10 + UI.GAP), 10)
        p:Hide()
        return p
    end

    local builders = {
        chat = BuildChat, overview = BuildOverview, events = BuildEvents,
        bulletin = BuildBulletin,
        manage = function(p)
            local MU = GuildOS.AllianceManageUI
            if MU and MU.Build then
                local ok, r = pcall(MU.Build, p, BuildManage)
                if ok then return r end
                GuildOS:Print("Manage screen error: " .. tostring(r))
            end
            return BuildManage(p)
        end,
        setup = function(p)
            local SU = GuildOS.AllianceSetupUI
            if SU and SU.Build then
                local ok, r = pcall(SU.Build, p)
                if ok then return r end
                GuildOS:Print("Setup screen error: " .. tostring(r))
            end
            return BuildSetup(p)
        end,
        applications = function(p) return GuildOS:CreateAllianceApplicationsPanel(p) end,
    }
    local PX = GuildOS.AlliancePlusUI
    if PX then
        PX.copyBox = showCopyBox
        builders.members, builders.calendar, builders.tools = PX.BuildMembers, PX.BuildCalendar, PX.BuildTools
        builders.raids = PX.BuildRaids
    end
    flexHints = {}
    for _, t in ipairs(SUBTABS) do
        if builders[t.key] then
            local p = makeSubPanel()
            parent.subPanels[t.key] = { panel = p, refresh = builders[t.key](p) }
        end
    end
    -- Take this instance's list and close the collector, so a second
    -- container starts a fresh one.
    local myHints = flexHints
    flexHints = nil

    -- Unread count on the Chat tab, so a message that lands while you are on
    -- another tab is not silently missed.
    local function paintUnread()
        local chat = GuildOS.AllianceChat
        local n = (chat and chat.unread) or 0
        local btn = btns["chat"]
        if not btn then return end
        btn.label:SetText(n > 0 and string.format("%s (%d)", L["Chat"], n) or L["Chat"])
    end
    -- The Applications tab says how many are open, "Applications (2)", and follows each change.
    local function paintApplications()
        local btn = btns["applications"]
        if not (btn and GuildOS.JoinRequests) then return end
        local ok, n = pcall(GuildOS.JoinRequests.OpenCount, GuildOS.JoinRequests, "alliance")
        n = ok and n or 0
        local A2 = GuildOS.Alliance
        if A2 and A2.JoinReqCount and A2.IsMyAmbassador and A2:IsMyAmbassador() then
            local ok2, g = pcall(A2.JoinReqCount, A2)
            if ok2 then n = n + g end
        end
        btn.label:SetText(n > 0 and string.format(L["Applications (%d)"], n) or L["Applications"])
    end
    if GuildOS.JoinRequests and GuildOS.JoinRequests.Listen then GuildOS.JoinRequests:Listen(paintApplications) end
    if GuildOS.Alliance and GuildOS.Alliance.ListenJoinReqs then GuildOS.Alliance:ListenJoinReqs(paintApplications) end
    paintApplications()

    if GuildOS.AllianceChat then
        GuildOS.AllianceChat:OnRefresh(function()
            if parent:IsVisible() then paintUnread() end
        end)
    end

    parent:SetScript("OnShow", function()
        local hasPact = GuildOS.Alliance and GuildOS.Alliance:Get() ~= nil
        local first = layoutTabs(hasPact)
        local want = parent.activeSub
        -- Falling out of a pact must not strand the panel on a hidden tab, and
        -- the landing tab is simply the first visible one, so reordering
        -- SUBTABS is the only thing anyone has to change.
        if not want or not btns[want] or not btns[want]:IsShown() then
            want = first or "overview"
        end
        selectSub(want)
        paintUnread()
        paintApplications()
    end)

    ----------------------------------------------------------------
    -- Layout: the tab bar rewraps and the wrapped hint texts follow the
    -- panel instead of the fixed 460px they used to assume.
    ----------------------------------------------------------------
    UI:MakeResponsive(parent, function(_, w, _)
        bar:SetWidth(math.max(TAB_MIN_W, w - 20))
        layoutTabs(hasPactNow)
        local hintW = math.max(220, w - 90)
        for _, fs in ipairs(myHints) do fs:SetWidth(hintW) end
    end)
    ----------------------------------------------------------------
    -- The art version (OutlawOS look): a rail with the pact's name and three views. Alliance is one page
    -- of cards built here (the overview numbers and ambassadors, the latest bulletin and its post box,
    -- the allied guilds, the upcoming events, the applications); Chat is the chat feed as it is; Manage
    -- holds Manage and Setup. "View all" opens the full Bulletin and Events lists in the same area.
    ----------------------------------------------------------------
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then
        local okArt, errArt = pcall(function()
        local Art = GuildOS.Art
        local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
            CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 }, RED = { 1, 0.42, 0.29 },
            INK = { 0.20, 0.13, 0.06 } }
        local EMBLEM = "Interface\\AddOns\\OutlawOS\\Media\\emblem"
        local A, H = { tiles = {}, evRows = {}, apRows = {} }, {}
        bar:Hide()
        local function T(par, size, col, kind, justify)
            local fs = par:CreateFontString(nil, "OVERLAY")
            if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
            if col then fs:SetTextColor(col[1], col[2], col[3]) end
            fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
            fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
            return fs
        end
        local function tip(f, text)
            f:HookScript("OnEnter", function(self)
                local t = type(text) == "function" and text() or text
                if not t or t == "" then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(t, 1, 1, 1, true); GameTooltip:Show()
            end)
            f:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        local function btn(par, w, h, face, label, size, icon)
            local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
            b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
            b.label = T(b, size or 16, K.CREAM, nil, "CENTER")
            if icon then
                b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(h - 14, h - 14); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b.icon:SetPoint("LEFT", 12, 0); b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0); b.label:SetJustifyH("LEFT")
            else b.label:SetPoint("CENTER") end
            b.label:SetText(label or "")
            function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
            function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 30 + (self.icon and (h - 4) or 0))) end
            return b
        end
        local function card(par, title, icon)
            local c = Art.Ornate(par, 22)
            if icon then
                c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetTexture(icon); c.ic:SetSize(30, 30); c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                c.ic:SetPoint("TOPLEFT", 18, -14)
            end
            c.title = T(c, 22, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", icon and 58 or 20, -18); c.title:SetText(title)
            return c
        end
        local function link(c, label, fn)
            local b = CreateFrame("Button", nil, c); b:SetSize(100, 24)
            b.label = T(b, 16, K.CREAM, nil, "RIGHT"); b.label:SetPoint("RIGHT"); b.label:SetText(label .. "  \226\128\186")
            b:SetWidth((b.label:GetStringWidth() or 80) + 4); b:SetScript("OnClick", fn); b:SetPoint("TOPRIGHT", -20, -18)
            return b
        end
        local function ALLYx() return GuildOS.Alliance end
        local function short(t) local d = date("*t", t)
            local mil = GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1"
            local h = d.hour % 12; if h == 0 then h = 12 end
            return date("%a, %b ", t) .. d.day, mil and string.format("%02d:%02d", d.hour, d.min) or string.format("%d:%02d %s", h, d.min, d.hour >= 12 and "PM" or "AM")
        end

        ------------------------------------------------------------ the rail
        A.rail = Art.Ornate(parent, 24)
        A.rail:SetPoint("TOPLEFT", 10, -8); A.rail:SetPoint("BOTTOMLEFT", 10, 10); A.rail:SetWidth(250)
        A.rIc = A.rail:CreateTexture(nil, "ARTWORK"); A.rIc:SetTexture("Interface\\Icons\\INV_BannerPVP_02"); A.rIc:SetSize(34, 34)
        A.rIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); A.rIc:SetPoint("TOPLEFT", 18, -16)
        A.rHead = T(A.rail, 22, K.HEAD, "serifBold"); A.rHead:SetPoint("LEFT", A.rIc, "RIGHT", 10, 0); A.rHead:SetText(L["ALLIANCE"])
        A.rName = T(A.rail, 20, K.CREAM, "serifBold", "CENTER"); A.rName:SetPoint("TOP", A.rail, "TOP", 0, -66); A.rName:SetWidth(226); A.rName:SetWordWrap(true)
        A.rCount = T(A.rail, 15, K.SOFT, nil, "CENTER"); A.rCount:SetPoint("TOP", A.rName, "BOTTOM", 0, -6)
        A.rTag = T(A.rail, 15, K.IVORY, "serif", "CENTER"); A.rTag:SetPoint("TOP", A.rCount, "BOTTOM", 0, -10)
        A.rRule = A.rail:CreateTexture(nil, "ARTWORK"); A.rRule:SetColorTexture(0.75, 0.58, 0.32, 0.4); A.rRule:SetSize(150, 1)
        A.rRule:SetPoint("TOP", A.rTag, "BOTTOM", 0, -12)
        -- Health: a few lines at the foot of the rail that say whether the alliance is working.
        A.health = T(A.rail, 13, K.IVORY, nil, "LEFT"); A.health:SetWordWrap(true); A.health:SetSpacing(4)
        A.health:SetPoint("BOTTOMLEFT", A.rail, "BOTTOMLEFT", 22, 20); A.health:SetWidth(210); A.health:SetJustifyV("BOTTOM")
        function H.paintHealth()
            local plus = GuildOS.AlliancePlus
            local list = plus and plus.Health and plus.Health() or {}
            local col = { ok = "5fd35f", warn = "f0c040", bad = "ff6a4a" }
            local out = {}
            for _, h in ipairs(list) do out[#out + 1] = string.format("|cff%s\226\151\143|r  %s", col[h[1]] or "ffffff", h[2]) end
            A.health:SetText(table.concat(out, "\n"))
        end
        A.area = CreateFrame("Frame", nil, parent)
        A.area:SetPoint("TOPLEFT", A.rail, "TOPRIGHT", 14, 0); A.area:SetPoint("BOTTOMRIGHT", -12, 10)
        A.home = CreateFrame("Frame", nil, A.area); A.home:SetAllPoints()
        A.mgr = CreateFrame("Frame", nil, A.area); A.mgr:SetAllPoints()
        A.full = CreateFrame("Frame", nil, A.area); A.full:SetAllPoints()
        local function host(key, into, top)
            local info = parent.subPanels[key]
            if not info then return end
            info.panel:SetParent(into); info.panel:ClearAllPoints()
            info.panel:SetPoint("TOPLEFT", into, "TOPLEFT", 10, -(top or 10)); info.panel:SetPoint("BOTTOMRIGHT", into, "BOTTOMRIGHT", -10, 10)
        end
        host("chat", A.area, 10)
        host("manage", A.mgr, 64); host("setup", A.mgr, 64)
        host("bulletin", A.full, 64); host("events", A.full, 64); host("overview", A.full, 64); host("applications", A.full, 64)
        host("members", A.full, 64); host("calendar", A.full, 64); host("tools", A.full, 64); host("raids", A.full, 64)
        A.back = btn(A.full, 120, 38, "ld_btn_dark", "\226\128\185  " .. L["Back"], 16); A.back:Fit(100); A.back:SetPoint("TOPLEFT", 10, -10)
        A.fullT = T(A.full, 24, K.HEAD, "serifBold"); A.fullT:SetPoint("LEFT", A.back, "RIGHT", 16, 0)
        local function showSub(key)
            for k, info in pairs(parent.subPanels) do info.panel:SetShown(k == key) end
            local info = parent.subPanels[key]
            if info and info.refresh then GuildOS:SafeCall(info.refresh) end
        end
        local VIEWS = { { "home", L["Alliance"], "Interface\\Icons\\Achievement_PVP_A_A" },
            { "chat", L["Chat"], "Interface\\Icons\\INV_Letter_15" } }
        -- Members, Calendar and Tools open in the full-width area, like the Bulletin does.
        local PLUSVIEW = {}
        if parent.subPanels.members then
            VIEWS[#VIEWS + 1] = { "members", "Members", "Interface\\Icons\\INV_Misc_GroupLooking" }
            VIEWS[#VIEWS + 1] = { "calendar", "Calendar", "Interface\\Icons\\INV_Misc_Note_01" }
            if parent.subPanels.raids then VIEWS[#VIEWS + 1] = { "raids", "Raids", "Interface\\Icons\\INV_Sword_27" } end
            VIEWS[#VIEWS + 1] = { "tools", "Tools", "Interface\\Icons\\INV_Misc_Spyglass_03" }
            PLUSVIEW = { members = "Alliance Members", calendar = "Alliance Calendar", tools = "Alliance Tools", raids = "Alliance Raids" }
        end
        VIEWS[#VIEWS + 1] = { "manage", L["Manage"], "Interface\\Icons\\INV_Misc_Gear_01" }
        A.viewBtns = {}
        function H.setView(key, sub)
            local hasPact = ALLYx() and ALLYx():Get() ~= nil
            if key == "chat" and not hasPact then key = "home" end
            A.view = key
            A.home:SetShown(key == "home"); A.mgr:SetShown(key == "manage"); A.full:SetShown(key == "full" or PLUSVIEW[key] ~= nil)
            A.back:SetShown(key == "full")
            if PLUSVIEW[key] and not hasPact then key = "home"; A.view = key; A.home:Show(); A.full:Hide() end
            for k, b in pairs(A.viewBtns) do b:SetFace((k == key or (key == "full" and k == "home")) and "ld_btn_gold" or "ld_btn_dark") end
            if key == "chat" then showSub("chat")
            elseif key == "manage" then A.mgrKey = sub or A.mgrKey or "manage"; H.paintMgr(); showSub(A.mgrKey)
            elseif key == "full" then
                A.fullT:SetText(({ bulletin = L["Alliance Bulletin"], events = L["Alliance Events"], overview = L["Alliance Overview"], applications = L["Applications"] })[sub] or "")
                showSub(sub)
            elseif PLUSVIEW[key] then
                A.fullT:ClearAllPoints(); A.fullT:SetPoint("TOPLEFT", 12, -14)
                A.fullT:SetText(PLUSVIEW[key]); showSub(key)
            else showSub(nil); H.Draw() end
            if key ~= "full" and not PLUSVIEW[key] then A.fullT:ClearAllPoints(); A.fullT:SetPoint("LEFT", A.back, "RIGHT", 16, 0) end
            if H.paintHealth then H.paintHealth() end
        end
        for i, v in ipairs(VIEWS) do
            local b = btn(A.rail, 226, 52, "ld_btn_dark", v[2], 20, v[3])
            b:SetPoint("TOPLEFT", 12, -186 - (i - 1) * 58)
            b:SetScript("OnClick", function() H.setView(v[1]) end)
            A.viewBtns[v[1]] = b
        end
        A.unread = T(A.viewBtns.chat, 14, K.GOLD, nil, "RIGHT"); A.unread:SetPoint("RIGHT", -16, 0)

        -- The alliance's Discord, always on the rail (a permanent invite). The game cannot open a web page, so the
        -- click opens the copy box with the link in it.
        local ALLIANCE_DISCORD = "https://discord.gg/3RkgfXEWEB"
        A.discord = btn(A.rail, 226, 52, "ld_btn_dark", L["Alliance Discord"], 20, "Interface\\Icons\\INV_Misc_Note_06")
        A.discord:SetPoint("TOPLEFT", 12, -186 - #VIEWS * 58)
        A.discord:SetScript("OnClick", function() showCopyBox(ALLIANCE_DISCORD) end)
        tip(A.discord, L["Click, then press Ctrl+C to copy the alliance Discord invite. Paste it into your browser."])

        -- Manage: two chips, Manage (the ambassadors' way) and Setup (the alliance code).
        A.mgrChips = {}
        for i, c in ipairs({ { "manage", L["Manage"] }, { "setup", L["Setup (alliance code)"] } }) do
            local b = btn(A.mgr, 160, 42, "ld_btn_dark", c[2], 18); b:Fit(140)
            b:SetPoint("TOPLEFT", 10 + (i - 1) * 230, -10)
            b:SetScript("OnClick", function() A.mgrKey = c[1]; H.paintMgr(); showSub(c[1]) end)
            A.mgrChips[c[1]] = b
        end
        A.mgrChips.setup:ClearAllPoints(); A.mgrChips.setup:SetPoint("LEFT", A.mgrChips.manage, "RIGHT", 12, 0)
        function H.paintMgr() for k, b in pairs(A.mgrChips) do b:SetFace(k == A.mgrKey and "ld_btn_gold" or "ld_btn_dark") end end
        A.back:SetScript("OnClick", function() H.setView("home") end)

        ------------------------------------------------------------ Overview card
        A.ov = card(A.home, L["ALLIANCE OVERVIEW"], "Interface\\Icons\\Achievement_PVP_A_A")
        A.stat = {}
        local STATS = { { L["Guilds"], "Interface\\Icons\\INV_Misc_GroupNeedMore" }, { L["Members"], "Interface\\Icons\\INV_Misc_GroupLooking" },
            { L["Online"], nil }, { L["Leaders Online"], "Interface\\Icons\\INV_Crown_01" } }
        for i, s in ipairs(STATS) do
            local st = { n = T(A.ov, 30, K.CREAM, "serifBold"), l = T(A.ov, 16, K.IVORY, nil, "CENTER") }
            st.l:SetText(s[1])
            st.ic = A.ov:CreateTexture(nil, "ARTWORK"); st.ic:SetSize(32, 32)
            if s[2] then st.ic:SetTexture(s[2]); st.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            else st.ic:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); st.ic:SetVertexColor(0.25, 0.75, 0.25); st.ic:SetSize(24, 24) end
            if i > 1 then st.sep = A.ov:CreateTexture(nil, "ARTWORK"); st.sep:SetColorTexture(0.75, 0.58, 0.32, 0.35); st.sep:SetSize(1, 60) end
            A.stat[i] = st
        end
        A.ambSep = A.ov:CreateTexture(nil, "ARTWORK"); A.ambSep:SetColorTexture(0.75, 0.58, 0.32, 0.35); A.ambSep:SetWidth(1)
        A.ambT = T(A.ov, 18, K.CREAM, "serifBold"); A.ambT:SetText(L["Your Ambassadors"])
        A.ambList = T(A.ov, 16, K.IVORY); A.ambList:SetWordWrap(true); A.ambList:SetJustifyV("TOP"); A.ambList:SetSpacing(6)
        A.crest = A.ov:CreateTexture(nil, "ARTWORK"); A.crest:SetTexture(EMBLEM); A.crest:SetSize(120, 120)

        ------------------------------------------------------------ Bulletin card
        A.bu = card(A.home, L["ALLIANCE BULLETIN"], "Interface\\Icons\\INV_Scroll_03")
        link(A.bu, L["View All"], function() H.setView("full", "bulletin") end)
        A.note = CreateFrame("Frame", nil, A.bu)
        A.noteBg = A.note:CreateTexture(nil, "BACKGROUND"); A.noteBg:SetTexture(Art.Tex("parchment_clean")); A.noteBg:SetAllPoints()
        A.noteQuill = A.note:CreateTexture(nil, "ARTWORK"); A.noteQuill:SetTexture("Interface\\Icons\\INV_Feather_05"); A.noteQuill:SetSize(54, 54)
        A.noteQuill:SetTexCoord(0.08, 0.92, 0.08, 0.92); A.noteQuill:SetPoint("LEFT", 22, 0); A.noteQuill:SetAlpha(0.85)
        A.noteText = A.note:CreateFontString(nil, "OVERLAY"); Art.SetSerif(A.noteText, 17, "", "serifBold"); A.noteText:SetTextColor(K.INK[1], K.INK[2], K.INK[3])
        A.noteText:SetPoint("TOPLEFT", 96, -22); A.noteText:SetPoint("RIGHT", -24, 0); A.noteText:SetJustifyH("CENTER"); A.noteText:SetWordWrap(true); A.noteText:SetSpacing(3)
        A.noteBy = A.note:CreateFontString(nil, "OVERLAY"); Art.SetSerif(A.noteBy, 15, "", "serif"); A.noteBy:SetTextColor(0.35, 0.22, 0.10)
        A.noteBy:SetPoint("BOTTOMRIGHT", -26, 16); A.noteBy:SetJustifyH("RIGHT")
        A.postBox = CreateFrame("Frame", nil, A.bu)
        do
            local bg = A.postBox:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.01, 0.03, 0.06, 0.9); bg:SetAllPoints()
            local ln = A.postBox:CreateTexture(nil, "BACKGROUND", nil, -1); ln:SetColorTexture(0.75, 0.58, 0.32, 0.4); ln:SetPoint("TOPLEFT", -1, 1); ln:SetPoint("BOTTOMRIGHT", 1, -1)
        end
        A.post = CreateFrame("EditBox", nil, A.postBox); A.post:SetMultiLine(true); A.post:SetAutoFocus(false); A.post:SetMaxLetters(240)
        A.post:SetPoint("TOPLEFT", 12, -10); A.post:SetPoint("BOTTOMRIGHT", -12, 10); Art.RefFont(A.post, 16); A.post:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        A.post:SetScript("OnEscapePressed", A.post.ClearFocus)
        A.postHint = T(A.postBox, 16, K.SOFT); A.postHint:SetPoint("TOPLEFT", 13, -11); A.postHint:SetText(L["Post a message for all allied guilds..."])
        A.post:SetScript("OnTextChanged", function(self) A.postHint:SetShown((self:GetText() or "") == "") end)
        A.postBox:EnableMouse(true); A.postBox:SetScript("OnMouseDown", function() A.post:SetFocus() end)
        A.postB = btn(A.bu, 150, 38, "ld_btn_gold", L["Post Notice"], 17); A.postB:Fit(140)
        A.postB:SetScript("OnClick", function()
            local ok, err = ALLYx():PostBoard((A.post:GetText() or ""):gsub("[\r\n]+", " "))
            if ok then A.post:SetText(""); A.post:ClearFocus() elseif err then GuildOS:Print(err) end
            H.Draw()
        end)
        A.postNo = T(A.bu, 15, K.SOFT); A.postNo:SetText(L["Only alliance ambassadors can post here."])

        ------------------------------------------------------------ Allied guilds card
        A.ag = card(A.home, L["ALLIED GUILDS"], "Interface\\Icons\\INV_Misc_GroupNeedMore")
        -- Sync: asks the other guilds' ambassadors for their roster now (the same as /outlawos alliance sync).
        A.syncB = link(A.ag, "Sync", function()
            local at = GetTime and GetTime() or 0
            if A.syncAt and at - A.syncAt < 20 then
                GuildOS:Print("Just asked. Give them a moment to answer.")
                return
            end
            A.syncAt = at
            local sync = GuildOS.AllianceSync
            if sync and sync.SyncNow then sync:SyncNow() end
            if GuildOS.AllianceWho then GuildOS.AllianceWho:ScanNext(0) end
            if C_Timer then
                C_Timer.After(6, function() if H.Draw then H.Draw() end end)
                C_Timer.After(21, function() if H.Draw then H.Draw() end end)
            end
        end)

        ------------------------------------------------------------ Events card
        A.ev = card(A.home, L["UPCOMING ALLIANCE EVENTS"], "Interface\\Icons\\INV_Misc_Note_01")
        local evAll = link(A.ev, L["View All"], function() H.setView("full", "events") end)
        if parent.subPanels.calendar then
            local calLink = link(A.ev, "Week view", function() H.setView("calendar") end)
            calLink:ClearAllPoints(); calLink:SetPoint("RIGHT", evAll, "LEFT", -24, 0)
        end
        A.evWarn = CreateFrame("Frame", nil, A.ev); A.evWarn:SetSize(170, 24)
        A.evWarn.t = T(A.evWarn, 15, K.RED); A.evWarn.t:SetPoint("LEFT")
        A.evWarn:EnableMouse(true); A.evWarn:SetScript("OnMouseDown", function() H.setView("full", "overview") end)
        tip(A.evWarn, L["Two allied guilds have events close together. Click to see them on the Overview."])
        A.evNone = T(A.ev, 16, K.SOFT); A.evNone:SetWordWrap(true)
        A.create = btn(A.ev, 220, 42, "ld_btn_gold", "+  " .. L["Create Event"], 19); A.create:Fit(200)
        A.create:SetScript("OnClick", function() if GuildOS.OpenAllianceEventEditor then GuildOS.OpenAllianceEventEditor() end end)

        ------------------------------------------------------------ Applications card (ambassadors) / Leaders online (everyone else)
        A.ap = card(A.home, L["APPLICATIONS"], "Interface\\Icons\\INV_Scroll_05")
        A.apBadge = CreateFrame("Frame", nil, A.ap); A.apBadge:SetSize(32, 32); A.apBadge:SetPoint("TOPRIGHT", -18, -14)
        do
            local d = A.apBadge:CreateTexture(nil, "ARTWORK"); d:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); d:SetAllPoints(); d:SetVertexColor(0.70, 0.12, 0.10)
            A.apBadge.t = T(A.apBadge, 17, K.CREAM, "serifBold", "CENTER"); A.apBadge.t:SetPoint("CENTER", 0, 1)
        end
        A.apSub = T(A.ap, 15, K.IVORY); A.apSub:SetWordWrap(true)
        A.apMore = link(A.ap, L["View All"], function() H.setView("full", "applications") end)
        A.apMore:ClearAllPoints(); A.apMore:SetPoint("BOTTOMRIGHT", -20, 14)
        A.ld = T(A.ap, 16, K.IVORY); A.ld:SetWordWrap(true); A.ld:SetJustifyV("TOP"); A.ld:SetSpacing(6)

        ------------------------------------------------------------ paint
        function H.paint()
            local ally = ALLYx()
            local s = ally and ally:Summary()
            A.rName:SetText(s and s.name or L["No alliance yet"])
            A.rCount:SetText(s and string.format(L["%d Guild%s  \226\128\162  %d Members"], #s.guilds, #s.guilds == 1 and "" or "s", s.members or 0) or "")
            A.rTag:SetText(s and s.tag and ("[" .. s.tag .. "]") or "")
            local cn = GuildOS.AllianceChat and GuildOS.AllianceChat.unread or 0
            A.unread:SetText(cn > 0 and ("(" .. cn .. ")") or "")
            A.viewBtns.chat:SetShown(s ~= nil)
            for _, k in ipairs({ "members", "calendar", "tools" }) do if A.viewBtns[k] then A.viewBtns[k]:SetShown(s ~= nil) end end
            H.paintHealth()
            A.viewBtns.manage:SetShown(GuildOS:IsOfficer())
            for _, c in ipairs({ A.bu, A.ag, A.ev, A.ap }) do c:SetShown(s ~= nil) end
            if not s then
                A.stat[1].n:SetText("0"); for i = 2, 4 do A.stat[i].n:SetText("\226\128\148") end
                A.ambT:SetText(GuildOS:IsOfficer() and L["Not in an alliance yet. Open Manage to found one or join one."] or L["This guild is not in an alliance yet."])
                A.ambList:SetText("")
                return
            end
            A.ambT:SetText(L["Your Ambassadors"])
            -- numbers
            local online = 0
            local mineAmb = {}
            for _, g in ipairs(s.guilds) do
                online = online + (tonumber(g.seen) or 0)
                if g.isMine then mineAmb = g.ambassadors or {} end
            end
            local lon, ltot, ldLines, ldRows = 0, 0, {}, {}
            A.ldRows = ldRows
            local okL, lgs = pcall(collectLeaderGuilds, ally)
            for _, lg in ipairs(okL and lgs or {}) do
                for _, l in ipairs(lg.leaders) do
                    ltot = ltot + 1
                    if l.online then
                        lon = lon + 1
                        ldLines[#ldLines + 1] = "|cff5fd35f\226\151\143|r  " .. l.name .. "  |cffb9ab8e" .. (l.role or "") .. " \194\183 " .. (lg.guild or "") .. "|r"
                        ldRows[#ldRows + 1] = { name = l.name, guild = lg.guild, text = ldLines[#ldLines] }
                    end
                end
            end
            local vals = { #s.guilds, s.members or 0, online, lon }
            for i, st in ipairs(A.stat) do st.n:SetText(tostring(vals[i])) end
            local amb = {}
            for i, n in ipairs(mineAmb) do if i <= 5 then amb[#amb + 1] = "|TInterface\\Icons\\INV_Misc_Token_ArgentDawn3:16|t  " .. n end end
            local inLink = ally.InLink and ally.InLink()
            A.ambList:SetText(#amb > 0 and table.concat(amb, "\n") or "|cffb9ab8e" .. (inLink and L["Under the alliance code your guild's officers speak for it."] or L["None yet. Officers add them in Manage."]) .. "|r")
            -- bulletin
            local posts = (ally.BoardPosts and ally:BoardPosts()) or {}
            local p = posts[1]
            if p then
                A.noteText:SetText(p.text or "")
                A.noteBy:SetText("\226\128\148 " .. (p.by or "?") .. ", " .. (p.guild or "") .. (p.ts and ("  \194\183  " .. GuildOS:TimeAgo(p.ts)) or ""))
            else
                A.noteText:SetText(L["Nothing posted yet. The first notice goes here for every allied guild to read."])
                A.noteBy:SetText("")
            end
            local canPost = ally:CanAdminister() and true or false
            A.postBox:SetShown(canPost); A.postB:SetShown(canPost); A.postNo:SetShown(not canPost)
            -- guild tiles
            for i = 1, 8 do
                local t = A.tiles[i]
                if not t then
                    t = CreateFrame("Frame", nil, A.ag)
                    t.bg = t:CreateTexture(nil, "BACKGROUND"); t.bg:SetAllPoints(); t.bg:SetColorTexture(0.02, 0.05, 0.09, 0.85)
                    t.ln = t:CreateTexture(nil, "BACKGROUND", nil, -1); t.ln:SetColorTexture(0.75, 0.58, 0.32, 0.30); t.ln:SetPoint("TOPLEFT", -1, 1); t.ln:SetPoint("BOTTOMRIGHT", 1, -1)
                    t.ic = t:CreateTexture(nil, "ARTWORK"); t.ic:SetSize(60, 60); t.ic:SetPoint("TOP", 0, -8)
                    t.n = T(t, 16, K.CREAM, "serifBold", "CENTER"); t.n:SetPoint("TOP", t.ic, "BOTTOM", 0, -4); t.n:SetWordWrap(true)
                    t.m = T(t, 13, K.SOFT, nil, "CENTER"); t.m:SetPoint("TOP", t.n, "BOTTOM", 0, -2)
                    t.s = T(t, 13, K.SOFT, nil, "CENTER"); t.s:SetPoint("TOP", t.m, "BOTTOM", 0, -1); t.s:SetWidth(166); t.s:SetWordWrap(false)
                    t:EnableMouse(true)
                    tip(t, function() return t.tipText end)
                    t:SetScript("OnMouseUp", function(self)
                        local X2 = GuildOS.AlliancePlusUI
                        if X2 and self.gname then X2.GuildPeek(self, self.gname) end
                    end)
                    A.tiles[i] = t
                end
                local g = s.guilds[i]
                if g then
                    t.ic:SetTexture(g.isMine and EMBLEM or "Interface\\Icons\\INV_BannerPVP_02"); t.ic:SetDesaturated(false); t.ic:SetAlpha(1)
                    if g.isMine then t.ic:SetTexCoord(0, 1, 0, 1) else t.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
                    t.gname = g.name
                    t.n:SetText(g.name); t.n:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3])
                    local plus = GuildOS.AlliancePlus
                    local gst = plus and plus.GuildStats and plus.GuildStats(g.name)
                    t.m:SetText(string.format(L["%d members  \194\183  %d on"], g.members or 0, g.seen or 0))
                    t.s:SetText(((gst and gst.n > 0) and string.format("avg lvl %d  \194\183  ", gst.avg) or "") .. "Sync: " .. (g.isMine and L["you"] or g.live and L["live"] or (g.ts and GuildOS:TimeAgo(g.ts) or L["never"])))
                    t.tipText = g.name .. (g.isOwner and ("  " .. L["(founder)"]) or "") .. "\n" .. L["Ambassadors:"] .. " " .. (#(g.ambassadors or {}) > 0 and table.concat(g.ambassadors, ", ") or "-")
                        .. "\nClick for this guild's numbers."
                else
                    t.gname = nil
                    t.ic:SetTexture("Interface\\Icons\\INV_BannerPVP_02"); t.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); t.ic:SetDesaturated(true); t.ic:SetAlpha(0.35)
                    t.n:SetText(L["Open Seat"]); t.n:SetTextColor(K.SOFT[1], K.SOFT[2], K.SOFT[3])
                    t.m:SetText(GuildOS:IsOfficer() and L["Invite a guild in Manage"] or ""); t.s:SetText("")
                    t.tipText = L["An alliance can hold up to 12 guilds."]
                end
            end
            -- events
            local cal = GuildOS.Calendar
            local events = {}
            for _, e in ipairs((cal and cal.AllianceEvents and cal:AllianceEvents()) or {}) do events[#events + 1] = e end
            for _, e in ipairs((cal and cal.OwnAllianceEvents and cal:OwnAllianceEvents()) or {}) do events[#events + 1] = e end
            table.sort(events, function(a, b) return (a.when or 0) < (b.when or 0) end)
            A.events = events
            local conf = (cal and cal.AllianceConflicts and cal:AllianceConflicts()) or {}
            A.evWarn:SetShown(#conf > 0); A.evWarn.t:SetText(#conf > 0 and ("\226\154\160 " .. string.format(L["%d conflict%s"], #conf, #conf == 1 and "" or "s")) or "")
            A.evNone:SetText(L["No alliance events yet."] .. ((cal and cal.IsAllianceAmbassador and cal:IsAllianceAmbassador()) and (" " .. L["Create one below."]) or ""))
            A.create:SetShown(cal and cal.IsAllianceAmbassador and cal:IsAllianceAmbassador() and true or false)
            -- applications (ambassadors) or leaders online
            local JR = GuildOS.JoinRequests
            local amb = ally.IsMyAmbassador and ally:IsMyAmbassador()
            A.apOpen = {}
            -- Guild join requests (saved, so a missed pop-up cannot lose one) come first.
            if amb and ally.JoinReqs then
                for _, g in ipairs(ally:JoinReqs()) do
                    A.apOpen[#A.apOpen + 1] = { guildReq = true, id = g.id, guild = g.guild, sender = g.sender, at = g.at }
                end
            end
            if amb and JR then
                for _, r in ipairs(JR:List("alliance")) do if r.status == "open" then A.apOpen[#A.apOpen + 1] = r end end
            end
            A.isAmb = (amb and (JR or ally.JoinReqs)) and true or false
            A.ap.title:SetText(A.isAmb and L["APPLICATIONS"] or L["LEADERS ONLINE"])
            A.apBadge:SetShown(A.isAmb and #A.apOpen > 0); A.apBadge.t:SetText(tostring(#A.apOpen))
            A.apSub:SetText(A.isAmb and (#A.apOpen > 0 and L["New guild requests are waiting for review."] or L["No guild is asking to join right now."]) or "")
            A.apMore:SetShown(A.isAmb and #A.apOpen > 2)
            -- Each leader is a row you can click: whisper, invite, card.
            A.ld:SetText((not A.isAmb) and (#ldLines == 0 and "|cffb9ab8e" .. L["No leaders online right now."] .. "|r") or "")
            A.ldShown = (not A.isAmb) and #ldRows > 0
            for i = 1, math.max(#ldRows, #(A.ldBtns or {})) do
                A.ldBtns = A.ldBtns or {}
                local row = A.ldBtns[i]
                local d = A.ldShown and i <= 8 and ldRows[i]
                if d and not row then
                    row = CreateFrame("Button", nil, A.ap)
                    row:SetHeight(24); row:SetPoint("TOPLEFT", 20, -60 - (i - 1) * 28); row:SetPoint("RIGHT", A.ap, "RIGHT", -20, 0)
                    row.fs = T(row, 16, K.IVORY); row.fs:SetPoint("LEFT")
                    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                    row:SetScript("OnClick", function(self, btn2)
                        local X2 = GuildOS.AlliancePlusUI
                        if X2 and self.nm then X2.NameMenu(self, self.nm, self.gd) end
                    end)
                    tip(row, "Click for whisper, invite and more.")
                    A.ldBtns[i] = row
                end
                if row then
                    row:SetShown(d and true or false)
                    if d then row.nm, row.gd = d.name, d.guild; row.fs:SetText(d.text) end
                end
            end
        end

        function H.layout()
            local W = A.home:GetWidth() or 1500
            local Ht = A.home:GetHeight() or 900
            local G = 14
            -- overview across the top
            local ovH = 150
            A.ov:ClearAllPoints(); A.ov:SetPoint("TOPLEFT", 0, 0); A.ov:SetSize(W, ovH)
            local statW = math.floor(W * 0.56)
            local each = math.floor((statW - 20) / 4)
            for i, st in ipairs(A.stat) do
                local cx = 20 + (i - 1) * each + each / 2
                st.n:ClearAllPoints(); st.n:SetPoint("TOPLEFT", A.ov, "TOPLEFT", cx - 4, -62)
                st.ic:ClearAllPoints(); st.ic:SetPoint("RIGHT", st.n, "LEFT", -10, 0)
                st.l:ClearAllPoints(); st.l:SetPoint("TOP", A.ov, "TOPLEFT", cx, -104)
                if st.sep then st.sep:ClearAllPoints(); st.sep:SetPoint("TOPLEFT", A.ov, "TOPLEFT", 20 + (i - 1) * each, -60) end
            end
            A.ambSep:ClearAllPoints(); A.ambSep:SetPoint("TOP", A.ov, "TOPLEFT", statW + 10, -20); A.ambSep:SetPoint("BOTTOM", A.ov, "BOTTOMLEFT", statW + 10, 20)
            A.ambT:ClearAllPoints(); A.ambT:SetPoint("TOPLEFT", statW + 30, -20); A.ambT:SetWidth(W - statW - 200); A.ambT:SetWordWrap(true)
            A.ambList:ClearAllPoints(); A.ambList:SetPoint("TOPLEFT", A.ambT, "BOTTOMLEFT", 0, -10); A.ambList:SetWidth(W - statW - 200)
            A.crest:ClearAllPoints(); A.crest:SetPoint("RIGHT", A.ov, "RIGHT", -24, 0)
            -- middle row: bulletin | guilds
            local midH = math.floor((Ht - ovH - 2 * G) * 0.54)
            local lW = math.floor((W - G) * 0.53)
            local rW = W - lW - G
            A.bu:ClearAllPoints(); A.bu:SetPoint("TOPLEFT", A.ov, "BOTTOMLEFT", 0, -G); A.bu:SetSize(lW, midH)
            A.ag:ClearAllPoints(); A.ag:SetPoint("TOPLEFT", A.bu, "TOPRIGHT", G, 0); A.ag:SetSize(rW, midH)
            local postH = 120
            A.note:ClearAllPoints(); A.note:SetPoint("TOPLEFT", 16, -58); A.note:SetPoint("TOPRIGHT", -16, -58); A.note:SetHeight(math.max(90, midH - 58 - postH - 22))
            A.postBox:ClearAllPoints(); A.postBox:SetPoint("BOTTOMLEFT", 18, 64); A.postBox:SetPoint("BOTTOMRIGHT", -18, 64); A.postBox:SetHeight(56)
            A.postB:ClearAllPoints(); A.postB:SetPoint("BOTTOMRIGHT", -18, 16)
            A.postNo:ClearAllPoints(); A.postNo:SetPoint("BOTTOMLEFT", 20, 24)
            local cols, rows = 4, 2
            local tw = math.floor((rW - 36 - (cols - 1) * 8) / cols)
            local th = math.floor((midH - 70 - (rows - 1) * 8) / rows)
            for i, t in ipairs(A.tiles) do
                local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
                t:ClearAllPoints(); t:SetPoint("TOPLEFT", A.ag, "TOPLEFT", 18 + c * (tw + 8), -60 - r * (th + 8)); t:SetSize(tw, th)
                local sz = math.max(30, math.min(60, th - 66))
                t.ic:SetSize(sz, sz); t.n:SetWidth(tw - 10)
            end
            -- bottom row: events | applications
            local botH = Ht - ovH - midH - 2 * G
            local eW = math.floor((W - G) * 0.62)
            A.ev:ClearAllPoints(); A.ev:SetPoint("TOPLEFT", A.bu, "BOTTOMLEFT", 0, -G); A.ev:SetSize(eW, botH)
            A.ap:ClearAllPoints(); A.ap:SetPoint("TOPLEFT", A.ev, "TOPRIGHT", G, 0); A.ap:SetSize(W - eW - G, botH)
            A.evWarn:ClearAllPoints(); A.evWarn:SetPoint("LEFT", A.ev.title, "RIGHT", 18, 0)
            A.create:ClearAllPoints(); A.create:SetPoint("BOTTOM", A.ev, "BOTTOM", 0, 16)
            local maxRows = math.max(1, math.floor((botH - 60 - (A.create:IsShown() and 64 or 16)) / 48))
            local events = A.events or {}
            A.evNone:ClearAllPoints(); A.evNone:SetPoint("TOPLEFT", 20, -66); A.evNone:SetWidth(eW - 40)
            A.evNone:SetShown(#events == 0)
            for i = 1, math.max(maxRows, #A.evRows) do
                local e = i <= maxRows and events[i]
                local r = A.evRows[i]
                if e and not r then
                    r = CreateFrame("Frame", nil, A.ev); r:SetHeight(44)
                    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 0.95, 0.85, 0.03)
                    r.d = T(r, 16, K.CREAM); r.d:SetPoint("LEFT", 10, 0)
                    r.tm = T(r, 15, K.IVORY); r.tm:SetPoint("LEFT", 120, 0)
                    r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(24, 24); r.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.ic:SetPoint("LEFT", 210, 0)
                    r.t = T(r, 16, K.CREAM); r.t:SetPoint("LEFT", r.ic, "RIGHT", 10, 0)
                    r.n = T(r, 16, K.CREAM, nil, "RIGHT")
                    r.b = btn(r, 140, 34, "ld_btn_dark", L["Request Slot"], 15); r.b:Fit(120); r.b:SetPoint("RIGHT", -6, 0)
                    r.st = T(r, 15, K.SOFT, nil, "RIGHT"); r.st:SetPoint("RIGHT", -16, 0)
                    A.evRows[i] = r
                end
                if r then
                    r:SetShown(e and true or false)
                    if e then
                        r:ClearAllPoints(); r:SetPoint("TOPLEFT", A.ev, "TOPLEFT", 16, -58 - (i - 1) * 48); r:SetPoint("RIGHT", A.ev, "RIGHT", -16, 0)
                        local d, tm = short(e.when or 0)
                        r.d:SetText(d); r.tm:SetText(tm)
                        local k = tostring(e.kind or ""):upper()
                        r.ic:SetTexture(k == "RAID" and "Interface\\Icons\\INV_Misc_Head_Dragon_01" or k == "PVP" and "Interface\\Icons\\Ability_DualWield"
                            or k == "DUNGEON" and "Interface\\Icons\\INV_Misc_Key_14" or "Interface\\Icons\\INV_Misc_Note_01")
                        r.t:SetText((e.title or "?") .. "  |cffb9ab8e" .. (e.guild or "") .. "|r"); r.t:SetWidth(math.max(80, (eW - 32) - 210 - 34 - 240))
                        local size = tonumber(e.size) or GuildOS.Client.defaultRaidSize or 40
                        r.n:ClearAllPoints(); r.n:SetPoint("RIGHT", r, "RIGHT", -160, 0); r.n:SetText(size == 0 and tostring(e.yes or 0) or ((e.yes or 0) .. " / " .. size))
                        local full = size > 0 and (e.yes or 0) >= size
                        local plus = GuildOS.AlliancePlus
                        local req = plus and plus.Requested(e) and not e.own
                        r.b:SetShown(not e.own and not full and not req); r.st:SetShown(e.own or full or req and true or false)
                        r.st:SetText(e.own and L["Yours"] or req and "Requested \226\156\147" or L["Full"])
                        r.b:SetScript("OnClick", function()
                            local roles = GuildOS.GetMyRoles and GuildOS:GetMyRoles() or {}
                            local role = roles.TANK and "TANK" or roles.HEALER and "HEALER" or "DPS"
                            local ok, err = GuildOS.Calendar:RequestAllianceSlot(e.id, e.guild, role, "")
                            if ok then GuildOS:Print(string.format(L["Slot requested from %s."], e.guild or "?")) elseif err then GuildOS:Print(err) end
                            H.Draw()
                        end)
                    end
                end
            end
            -- applications rows
            local aW = W - eW - G
            A.apSub:ClearAllPoints(); A.apSub:SetPoint("TOPLEFT", 20, -60); A.apSub:SetWidth(aW - 40)
            A.ld:ClearAllPoints(); A.ld:SetPoint("TOPLEFT", 20, -60); A.ld:SetWidth(aW - 40)
            local list = A.isAmb and A.apOpen or {}
            local maxA = math.max(1, math.floor((botH - 100) / 74))
            for i = 1, math.max(maxA, #A.apRows) do
                local r0 = i <= maxA and list[i]
                local row = A.apRows[i]
                if r0 and not row then
                    row = CreateFrame("Frame", nil, A.ap); row:SetHeight(66)
                    row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(); row.bg:SetColorTexture(1, 0.95, 0.85, 0.04)
                    row.ic = row:CreateTexture(nil, "ARTWORK"); row.ic:SetSize(44, 44); row.ic:SetPoint("LEFT", 8, 0)
                    row.ic:SetTexture("Interface\\Icons\\INV_BannerPVP_02"); row.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    row.n = T(row, 17, K.CREAM, "serifBold"); row.n:SetPoint("TOPLEFT", row.ic, "TOPRIGHT", 12, -2)
                    row.s = T(row, 14, K.SOFT); row.s:SetPoint("BOTTOMLEFT", row.ic, "BOTTOMRIGHT", 12, 2)
                    row.no = btn(row, 110, 34, "ld_btn_dark", "|cffff6a4a\195\151|r  " .. L["Decline"], 15); row.no:Fit(100); row.no:SetPoint("RIGHT", -8, 0)
                    row.yes = btn(row, 110, 34, "ld_btn_dark", "|cff5fd35f\226\156\147|r  " .. L["Accept"], 15); row.yes:Fit(100); row.yes:SetPoint("RIGHT", row.no, "LEFT", -8, 0)
                    A.apRows[i] = row
                end
                if row then
                    row:SetShown(r0 and true or false)
                    if r0 then
                        row:ClearAllPoints(); row:SetPoint("TOPLEFT", A.ap, "TOPLEFT", 16, -92 - (i - 1) * 74); row:SetPoint("RIGHT", A.ap, "RIGHT", -16, 0)
                        if r0.guildReq then
                            row.n:SetText(r0.guild or "?"); row.n:SetWidth(aW - 330)
                            row.s:SetText(L["Requested by:"] .. " " .. ((r0.sender or "?"):match("^[^-]+") or "?") .. "  \194\183  " .. GuildOS:TimeAgo(r0.at or 0))
                            row.yes:SetScript("OnClick", function() GuildOS.Alliance:AcceptJoinReq(r0.id); H.Draw() end)
                            row.no:SetScript("OnClick", function() GuildOS.Alliance:DeclineJoinReq(r0.id); H.Draw() end)
                        else
                        local gname = type(r0.note) == "string" and r0.note:match("^Guild:%s*(.+)$") or r0.character or "?"
                        row.n:SetText(gname); row.n:SetWidth(aW - 330)
                        row.s:SetText(L["Requested by:"] .. " " .. (r0.character or "?") .. "  \194\183  " .. GuildOS:TimeAgo(r0.at or 0))
                        row.yes:SetScript("OnClick", function() GuildOS.JoinRequests:Approve(r0.id); H.Draw() end)
                        row.no:SetScript("OnClick", function() GuildOS.JoinRequests:Decide(r0.id, "declined"); H.Draw() end)
                        end
                    end
                end
            end
        end

        ------------------------------------------------------------ 1.51.26: the Alliance page, improved
        -- Guild emblems: each guild picks one, shared with the alliance through AllianceSync ("emblem").
        local EMBLEMS = { "Interface\\Icons\\INV_BannerPVP_02", "Interface\\Icons\\INV_Misc_Head_Dragon_01", "Interface\\Icons\\Ability_Rogue_Ambush",
            "Interface\\Icons\\INV_Sword_27", "Interface\\Icons\\INV_Shield_06", "Interface\\Icons\\Spell_Holy_SealOfMight",
            "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", "Interface\\Icons\\Ability_Hunter_Pet_Wolf", "Interface\\Icons\\INV_Crown_01",
            "Interface\\Icons\\Spell_Frost_FrostShock", "Interface\\Icons\\Spell_Fire_Fire", "Interface\\Icons\\INV_Misc_Fish_02" }
        local X = {}
        A.x = X
        if GuildOS.AllianceSync and GuildOS.AllianceSync.Register then
            GuildOS.AllianceSync:Register("emblem", { priority = "NORMAL", build = function()
                local lk = GuildOS.AllianceLink
                return { i = (lk and lk.Emblem and lk:Emblem()) or 0 }
            end })
        end
        local function emblemOf(g)
            if g.isMine then
                local lk = GuildOS.AllianceLink
                local i = lk and lk.Emblem and lk:Emblem()
                return (i and EMBLEMS[i]) or nil
            end
            local sync = GuildOS.AllianceSync
            local e = sync and sync:Remote(g.name, "emblem")
            local i = e and type(e.data) == "table" and tonumber(e.data.i)
            return (i and EMBLEMS[i]) or nil
        end
        local function tagOf(name)
            local AC = GuildOS.AllianceChat
            return (AC and AC.ShortTag and AC.ShortTag(name)) or tostring(name or "?")
        end
        local function ageColor(ts)
            if not ts then return "ff6a4a" end
            local age = (GetServerTime and GetServerTime() or time()) - ts
            return age < 3600 and "5fd35f" or (age < 86400 and "f0c040" or "ff6a4a")
        end

        -- 3: share our /g with the alliance (officers), on the rail above the health lines
        X.gshare = btn(A.rail, 226, 34, "ld_btn_dark", "", 15)
        X.gshare:SetPoint("BOTTOMLEFT", A.health, "TOPLEFT", -10, 10)
        X.gshare:SetScript("OnClick", function()
            local lk = GuildOS.AllianceLink
            if not (lk and lk.SetGuildChatShare) then return end
            local ok, err = lk:SetGuildChatShare(not lk:SharesGuildChat())
            if not ok and err then GuildOS:Print(err) end
            H.Draw()
        end)
        tip(X.gshare, "Whether our guild chat (/g) is sent to the allied guilds. When on, every allied player with OutlawOS receives EKO's /g lines (they choose whether to show them). Off keeps /g inside the guild. A guild choice: officers set it, and it reaches every member.")

        -- 7: the four figures open what they count
        X.statHits = {}
        for i = 1, 4 do
            local b = CreateFrame("Button", nil, A.ov)
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.95, 0.8, 0.06)
            b:SetScript("OnClick", function() if i > 1 then H.setView("members") end end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                for k, ln in ipairs(X.statTips and X.statTips[i] or {}) do
                    if k == 1 then GameTooltip:SetText(ln, 1, 0.82, 0.2) else GameTooltip:AddLine(ln, 1, 1, 1) end
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            X.statHits[i] = b
        end
        -- 6: the ambassadors, by name, each a row with whisper and invite
        X.ambRows = {}
        for i = 1, 6 do
            local r = CreateFrame("Button", nil, A.ov); r:SetHeight(20)
            r.fs = T(r, 15, K.IVORY); r.fs:SetPoint("LEFT"); r.fs:SetWordWrap(false)
            r:SetScript("OnClick", function(self) local X2 = GuildOS.AlliancePlusUI; if X2 and self.nm then X2.NameMenu(self, self.nm, self.gd) end end)
            tip(r, "Click for whisper, invite and more.")
            X.ambRows[i] = r
        end
        -- 9, 10, 11: the bulletin: older notices, the guild's tag, and a way to clear a notice
        X.noteMore = A.note:CreateFontString(nil, "OVERLAY"); Art.SetSerif(X.noteMore, 14, "", "serif"); X.noteMore:SetTextColor(0.30, 0.19, 0.09)
        X.noteMore:SetJustifyH("LEFT"); X.noteMore:SetWordWrap(true); X.noteMore:SetSpacing(3)
        X.noteX = CreateFrame("Button", nil, A.note); X.noteX:SetSize(24, 24); X.noteX:SetPoint("TOPRIGHT", -14, -12)
        X.noteXt = X.noteX:CreateFontString(nil, "OVERLAY"); Art.SetSerif(X.noteXt, 20, "", "serifBold"); X.noteXt:SetPoint("CENTER"); X.noteXt:SetText("\195\151")
        X.noteXt:SetTextColor(0.45, 0.18, 0.08)
        X.noteX:SetScript("OnClick", function()
            local p = X.topPost
            if not p then return end
            local ally = ALLYx()
            if p.guild == (ally and ally:MyGuildName()) and ally:CanAdminister() then
                local ok, err = ally:RemoveBoardPost(p.id)
                if not ok and err then GuildOS:Print(err) end
            else
                GuildOS.db.allyBoardHidden = GuildOS.db.allyBoardHidden or {}
                GuildOS.db.allyBoardHidden[p.id] = true
                GuildOS:Print("Notice hidden on your screen. Only " .. (p.guild or "its guild") .. " can take it down for everyone.")
            end
            H.Draw()
        end)
        X.noteX:SetScript("OnEnter", function(self)
            local p = X.topPost
            local ally = ALLYx()
            local own = p and ally and p.guild == ally:MyGuildName() and ally:CanAdminister()
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(own and "Take down this notice" or "Hide this notice", 1, 0.82, 0.2)
            GameTooltip:AddLine(own and "Removes it for every allied guild." or "Hides it on your screen only: each guild takes down its own notices.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        X.noteX:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- 8, 19: under the guild tiles, the latest alliance chat and the week's alliance activity
        X.feed = CreateFrame("Frame", nil, A.ag)
        X.feedH = T(X.feed, 16, K.CREAM, "serifBold"); X.feedH:SetPoint("TOPLEFT", 0, 0); X.feedH:SetText("Latest in Alliance Chat")
        X.feedL = T(X.feed, 14, K.IVORY); X.feedL:SetPoint("TOPLEFT", X.feedH, "BOTTOMLEFT", 0, -6); X.feedL:SetWordWrap(true); X.feedL:SetJustifyV("TOP"); X.feedL:SetSpacing(4)
        X.feedOpen = btn(X.feed, 120, 28, "ld_btn_dark", "Open Chat  \226\128\186", 14); X.feedOpen:SetPoint("TOPRIGHT", 0, 2)
        X.feedOpen:SetScript("OnClick", function() H.setView("chat") end)
        X.act = T(X.feed, 14, K.SOFT); X.act:SetWordWrap(true)
        -- 15, 16: events: the week at a glance, templates next to Create Event
        X.week = T(A.ev, 14, K.SOFT)
        X.tpl = {}
        local TPL = {
            { "Dungeon Night", { kind = "DUNGEON", title = "Alliance Dungeon Night", note = "Mixed groups from every allied guild. Bring a friend from the other guild!" } },
            { "LotW Hunt", { kind = "SOCIAL", title = "Alliance Location of the Week Hunt", note = "Hunt this week's riddles together. Meet up, split into teams, share hints." } },
            { "Alliance Raid", { kind = "RAID", title = "Alliance Raid", note = "A raid with seats for every allied guild. Sign up through your guild's calendar." } },
        }
        for i, tp in ipairs(TPL) do
            local b = btn(A.ev, 160, 36, "ld_btn_dark", tp[1], 15); b:Fit(140)
            b:SetScript("OnClick", function()
                GuildOS._allyEventPrefill = tp[2]
                if GuildOS.OpenAllianceEventEditor then GuildOS.OpenAllianceEventEditor() end
            end)
            tip(b, "Starts a new alliance event with this title and note filled in.")
            X.tpl[i] = b
        end
        -- 18: an empty Applications card asks for more guilds
        X.grow = T(A.ap, 15, K.IVORY); X.grow:SetWordWrap(true)
        X.growAd = btn(A.ap, 220, 36, "ld_btn_gold", "Copy recruitment ad", 15); X.growAd:Fit(200)
        X.growAd:SetScript("OnClick", function()
            local s = ALLYx() and ALLYx():Summary()
            local mine = ALLYx() and ALLYx():MyGuildName() or "Our guild"
            local total = s and s.members or 0
            showCopyBox(string.format("%s is looking for guilds to join the %s. We're %d+ strong and want allies to share raids, events and our Marketplace, so nobody gets left out. Download OutlawOS and hit Apply to Alliance!",
                mine, (s and s.name) or "alliance", math.floor(total / 100) * 100))
        end)
        tip(X.growAd, "A ready-made /2 or Discord ad inviting other guilds to apply. Click, then Ctrl+C to copy.")
        -- 20: counts on the rail buttons
        X.railN = {}
        for _, k in ipairs({ "calendar", "members", "manage" }) do
            if A.viewBtns[k] then X.railN[k] = T(A.viewBtns[k], 14, K.GOLD, nil, "RIGHT"); X.railN[k]:SetPoint("RIGHT", -16, 0) end
        end

        local basePaint, baseLayout = H.paint, H.layout
        H.paint = function()
            basePaint()
            local ally = ALLYx()
            local s = ally and ally:Summary()
            local lk = GuildOS.AllianceLink
            local isOff = GuildOS:IsOfficer()
            X.gshare:SetShown(s ~= nil and isOff and lk ~= nil and lk.Active and lk:Active())
            if lk and lk.SharesGuildChat then
                local on = lk:SharesGuildChat()
                X.gshare.label:SetText("Share our /g: " .. (on and "|cff5fd35fOn|r" or "|cffb9ab8eOff|r"))
                X.gshare:SetFace(on and "ld_btn_gold" or "ld_btn_dark")
            end
            if not s then
                for _, r in ipairs(X.ambRows) do r:Hide() end
                X.feed:Hide(); return
            end
            local mine = ally:MyGuildName()
            -- 7: what each figure counts
            local gl, ol = { "Guilds" }, { "Online now" }
            for _, g in ipairs(s.guilds) do
                gl[#gl + 1] = g.name .. ": " .. (g.members or 0) .. " members"
                ol[#ol + 1] = g.name .. ": " .. (g.seen or 0) .. " online"
            end
            local ll = { "Leaders online" }
            for _, r in ipairs(A.ldRows or {}) do ll[#ll + 1] = r.name .. " (" .. (r.guild or "") .. ")" end
            if #ll == 1 then ll[2] = "Nobody right now." end
            X.statTips = { gl, { "Members", "Every member of every allied guild, from the last roster each guild shared. Click for the member list." }, ol, ll }
            -- 6: ambassadors by name (under the alliance code, each guild's leaders)
            local okL, lgs = pcall(collectLeaderGuilds, ally)
            local rows = {}
            for _, lg in ipairs(okL and lgs or {}) do
                for _, l in ipairs(lg.leaders or {}) do
                    rows[#rows + 1] = { name = l.name, guild = lg.guild, role = l.role, online = l.online, mine = lg.guild == mine }
                end
            end
            table.sort(rows, function(p, q)
                if p.online ~= q.online then return p.online and true or false end
                if p.mine ~= q.mine then return p.mine and true or false end
                return p.name < q.name
            end)
            A.ambT:SetText("Ambassadors")
            A.ambList:SetText(#rows == 0 and A.ambList:GetText() or "")
            for i, r in ipairs(X.ambRows) do
                local d = rows[i]
                r:SetShown(d ~= nil)
                if d then
                    r.nm, r.gd = d.name, d.guild
                    r.fs:SetText((d.online and "|cff5fd35f\226\151\143|r  " or "|cff6a6a6a\226\151\143|r  ") .. d.name .. "  |cffb9ab8e" .. (d.role or "") .. " \194\183 " .. tagOf(d.guild) .. "|r")
                end
            end
            -- 9, 10, 11: the bulletin, hidden notices left out, newest big, two more under it
            local hidden = GuildOS.db.allyBoardHidden or {}
            local posts = {}
            for _, p in ipairs((ally.BoardPosts and ally:BoardPosts()) or {}) do if not hidden[p.id] then posts[#posts + 1] = p end end
            local p = posts[1]
            X.topPost = p
            X.noteX:SetShown(p ~= nil)
            if p then
                A.noteText:SetText("|cff7a2e10[" .. tagOf(p.guild) .. "]|r  " .. (p.text or ""))
                A.noteBy:SetText("\226\128\148 " .. (p.by or "?") .. (p.role and (", " .. p.role) or "") .. ", " .. (p.guild or "") .. (p.ts and ("  \194\183  " .. GuildOS:TimeAgo(p.ts)) or ""))
            else
                A.noteText:SetText(L["Nothing posted yet. The first notice goes here for every allied guild to read."])
                A.noteBy:SetText("")
            end
            local more = {}
            for i = 2, math.min(3, #posts) do
                local q = posts[i]
                more[#more + 1] = "[" .. tagOf(q.guild) .. "] " .. (q.text or ""):sub(1, 90) .. "  \226\128\148 " .. (q.by or "?") .. (q.ts and (", " .. GuildOS:TimeAgo(q.ts)) or "")
            end
            X.noteMore:SetText(table.concat(more, "\n"))
            -- 1, 4, 12, 13, 14: the guild tiles
            local isOfficer = isOff
            local seatShown = false
            for i, t in ipairs(A.tiles) do
                local g = s.guilds[i]
                if g then
                    local em = emblemOf(g)
                    if em then t.ic:SetTexture(em); t.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
                    t.m:SetText(g.isMine and string.format(L["%d members  \194\183  %d on"], g.members or 0, g.seen or 0)
                        or string.format("%d synced  \194\183  %d on", g.members or 0, g.seen or 0))
                    local plus = GuildOS.AlliancePlus
                    local gst = plus and plus.GuildStats and plus.GuildStats(g.name)
                    local syncTxt = g.isMine and L["you"] or g.live and L["live"] or (g.ts and GuildOS:TimeAgo(g.ts) or L["never"])
                    t.s:SetText(((gst and gst.n > 0) and string.format("avg lvl %d  \194\183  ", gst.avg) or "")
                        .. "Sync: " .. ((g.isMine or g.live) and syncTxt or ("|cff" .. ageColor(g.ts) .. syncTxt .. "|r")))
                    local leaders = {}
                    for _, lg in ipairs(okL and lgs or {}) do
                        if lg.guild == g.name then
                            for _, l in ipairs(lg.leaders or {}) do leaders[#leaders + 1] = (l.online and "|cff5fd35f" or "") .. l.name .. (l.online and "|r" or "") end
                        end
                    end
                    t.tipText = g.name .. (g.isOwner and ("  " .. L["(founder)"]) or "")
                        .. "\nLeaders: " .. (#leaders > 0 and table.concat(leaders, ", ") or "-")
                        .. (g.isMine and "" or ("\nMembers: " .. (g.members or 0) .. " from their last roster sync" .. (g.ts and (" (" .. GuildOS:TimeAgo(g.ts) .. ")") or "")
                            .. ". If that looks low, right-click to ask for a fresh roster."))
                        .. "\n\nClick for this guild's numbers." .. (g.isMine and isOfficer and "\nShift-click to change your guild's emblem." or "")
                    t:SetScript("OnMouseUp", function(self, button)
                        if button == "RightButton" and not g.isMine then
                            local sync = GuildOS.AllianceSync
                            if sync and sync.SyncNow then sync:SyncNow(g.name) end
                            if GuildOS.AllianceWho then GuildOS.AllianceWho:Scan(g.name) end
                            if C_Timer then C_Timer.After(21, function() if H.Draw then H.Draw() end end) end
                        elseif button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown() and g.isMine and isOfficer then
                            local lk = GuildOS.AllianceLink
                            local cur = (lk and lk.Emblem and lk:Emblem()) or 0
                            if lk and lk.SetEmblem then lk:SetEmblem((cur % #EMBLEMS) + 1) end
                            if GuildOS.AllianceSync and GuildOS.AllianceSync.RefreshLocal then GuildOS.AllianceSync:RefreshLocal("emblem") end
                            H.Draw()
                        else
                            local X2 = GuildOS.AlliancePlusUI
                            if X2 and self.gname then X2.GuildPeek(self, self.gname) end
                        end
                    end)
                    t:Show()
                else
                    -- One "invite" tile for officers instead of a wall of empty seats.
                    local show = isOfficer and not seatShown
                    seatShown = seatShown or show
                    t:SetShown(show)
                    if show then
                        t.n:SetText("+  Invite a guild"); t.m:SetText("Open Manage"); t.s:SetText(string.format("%d of 12 seats used", #s.guilds))
                        t.tipText = "An alliance can hold up to 12 guilds. Click to open Manage and invite one."
                        t:SetScript("OnMouseUp", function() H.setView("manage", "manage") end)
                    end
                end
            end
            -- 8: the latest alliance chat
            local AC = GuildOS.AllianceChat
            local log = (AC and AC.Log and AC:Log()) or {}
            local lines = {}
            for i = #log, 1, -1 do
                local e = log[i]
                if type(e) == "table" and not e.sys and e.m then
                    lines[#lines + 1] = "|cffb9ab8e" .. GuildOS:TimeAgo(e.t or 0) .. "|r  [" .. tagOf(e.g) .. "] " .. (e.n or "?") .. ": " .. tostring(e.m):sub(1, 80)
                    if #lines >= 3 then break end
                end
            end
            X.feedL:SetText(#lines > 0 and table.concat(lines, "\n") or "|cffb9ab8eNo alliance chat yet. Say hello to the other guilds!|r")
            -- 19: the alliance's week
            local wk = (GuildOS.EKO and GuildOS.EKO.WeekStart and GuildOS.EKO:WeekStart()) or ((GetServerTime and GetServerTime() or time()) - 7 * 86400)
            local per, nChat = {}, 0
            for _, e in ipairs(log) do
                if type(e) == "table" and not e.sys and (e.t or 0) >= wk then nChat = nChat + 1; per[e.g or "?"] = (per[e.g or "?"] or 0) + 1 end
            end
            local parts = {}
            for g, n in pairs(per) do parts[#parts + 1] = tagOf(g) .. " " .. n end
            table.sort(parts)
            local cross = 0
            local E = GuildOS.EKO
            if E and E.Runs and AC and AC.Who then
                local okR, runs = pcall(E.Runs, E, wk)
                for _, r in ipairs(okR and runs or {}) do
                    for _, w in ipairs(r.who or {}) do
                        local gw = AC.Who(w)
                        if gw and gw ~= mine then cross = cross + 1 break end
                    end
                end
            end
            local nEv = 0
            for _, e in ipairs(A.events or {}) do if (e.when or 0) >= wk and (e.when or 0) < wk + 7 * 86400 then nEv = nEv + 1 end end
            X.act:SetText(("|cffece3cfThis week:|r %d alliance chat line%s%s  \194\183  %d cross-guild run%s  \194\183  %d joint event%s"):format(
                nChat, nChat == 1 and "" or "s", #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "", cross, cross == 1 and "" or "s", nEv, nEv == 1 and "" or "s"))
            -- 16: the next seven days
            local days = {}
            local t0 = GetServerTime and GetServerTime() or time()
            for d = 0, 6 do
                local dt = t0 + d * 86400
                local key = date("%Y%m%d", dt)
                local n = 0
                for _, e in ipairs(A.events or {}) do if date("%Y%m%d", e.when or 0) == key then n = n + 1 end end
                days[#days + 1] = (n > 0 and "|cfffacc6b" or "") .. date("%a ", dt) .. tonumber(date("%d", dt)) .. (n > 0 and (" (" .. n .. ")|r") or "")
            end
            X.week:SetText(table.concat(days, "   "))
            -- 18: grow the pact when nobody is applying
            local growing = A.isAmb and #(A.apOpen or {}) == 0
            X.grow:SetShown(growing); X.growAd:SetShown(growing)
            if growing then
                X.grow:SetText("|cffece3cfGrow the Pact|r\nMore guilds means fuller raids, busier events and a bigger Marketplace. Post the ad in /2 or your Discord, and guilds can apply right from OutlawOS.")
            end
            -- 20: counts on the rail
            local soon = 0
            for _, e in ipairs(A.events or {}) do if (e.when or 0) >= t0 and (e.when or 0) < t0 + 7 * 86400 then soon = soon + 1 end end
            local alliedOn = 0
            for _, g in ipairs(s.guilds) do if not g.isMine then alliedOn = alliedOn + (g.seen or 0) end end
            if X.railN.calendar then X.railN.calendar:SetText(soon > 0 and ("(" .. soon .. ")") or "") end
            if X.railN.members then X.railN.members:SetText(alliedOn > 0 and ("(" .. alliedOn .. " on)") or "") end
            if X.railN.manage then X.railN.manage:SetText((A.isAmb and #(A.apOpen or {}) > 0) and ("(" .. #A.apOpen .. ")") or "") end
        end
        H.layout = function()
            baseLayout()
            local s = ALLYx() and ALLYx():Summary()
            if not s then return end
            local W = A.home:GetWidth() or 1500
            -- 7: the figures' hit areas
            local statW = math.floor(W * 0.56)
            local each = math.floor((statW - 20) / 4)
            for i, b in ipairs(X.statHits) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", A.ov, "TOPLEFT", 20 + (i - 1) * each, -54); b:SetSize(each - 4, 76) end
            -- 6: ambassador rows, two columns under the heading
            local aw = W - statW - 200
            local colW = math.floor(aw / 2)
            for i, r in ipairs(X.ambRows) do
                local c, rr = (i - 1) % 2, math.floor((i - 1) / 2)
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", A.ambT, "BOTTOMLEFT", c * colW, -10 - rr * 24); r:SetWidth(colW - 10); r.fs:SetWidth(colW - 10)
            end
            -- 10: older notices along the parchment's foot
            X.noteMore:ClearAllPoints(); X.noteMore:SetPoint("BOTTOMLEFT", A.note, "BOTTOMLEFT", 96, 40); X.noteMore:SetPoint("RIGHT", A.note, "RIGHT", -30, 0)
            -- 12: tiles in one row when they fit; the room under them holds chat and the week
            local shown = {}
            for _, t in ipairs(A.tiles) do if t:IsShown() then shown[#shown + 1] = t end end
            local agW, agH = A.ag:GetWidth() or 700, A.ag:GetHeight() or 360
            if #shown <= 4 then
                local cols = 4
                local tw = math.floor((agW - 36 - (cols - 1) * 8) / cols)
                local th = math.min(150, math.floor((agH - 70 - 8) / 2))
                for i, t in ipairs(shown) do
                    t:ClearAllPoints(); t:SetPoint("TOPLEFT", A.ag, "TOPLEFT", 18 + (i - 1) * (tw + 8), -60); t:SetSize(tw, th)
                end
                X.feed:Show()
                X.feed:ClearAllPoints(); X.feed:SetPoint("TOPLEFT", A.ag, "TOPLEFT", 20, -60 - th - 16); X.feed:SetPoint("BOTTOMRIGHT", A.ag, "BOTTOMRIGHT", -20, 14)
                X.feedL:SetWidth(agW - 40)
                X.act:ClearAllPoints(); X.act:SetPoint("BOTTOMLEFT", X.feed, "BOTTOMLEFT", 0, 0); X.act:SetWidth(agW - 40)
            else
                X.feed:Hide()
            end
            -- 15, 16: events: the week strip, rows below it; Create Event and the templates beside the empty note
            X.week:ClearAllPoints(); X.week:SetPoint("TOPLEFT", A.ev, "TOPLEFT", 20, -52)
            local evLimit = (A.ev:GetHeight() or 400) - (A.create:IsShown() and 64 or 16)
            for _, r in ipairs(A.evRows or {}) do
                if r:IsShown() then
                    local _, _, _, _, y = r:GetPoint(1)
                    if y then
                        r:ClearAllPoints(); r:SetPoint("TOPLEFT", A.ev, "TOPLEFT", 16, y - 20); r:SetPoint("RIGHT", A.ev, "RIGHT", -16, 0)
                        if -(y - 20) + 44 > evLimit then r:Hide() end
                    end
                end
            end
            -- 17: who is coming, by guild
            local AC = GuildOS.AllianceChat
            for i, r in ipairs(A.evRows or {}) do
                local e = (A.events or {})[i]
                if r:IsShown() and e and type(e.names) == "table" and #e.names > 0 and AC and AC.Who then
                    local per, order = {}, {}
                    for _, n in ipairs(e.names) do
                        local g = AC.Who(n) or e.guild or "?"
                        if not per[g] then per[g] = 0; order[#order + 1] = g end
                        per[g] = per[g] + 1
                    end
                    local parts = {}
                    for _, g in ipairs(order) do parts[#parts + 1] = tagOf(g) .. " " .. per[g] end
                    r.t:SetText((e.title or "?") .. "  |cffb9ab8e" .. (e.guild or "") .. "  \194\183  " .. table.concat(parts, " \194\183 ") .. "|r")
                end
            end
            local empty = #(A.events or {}) == 0
            A.evNone:ClearAllPoints(); A.evNone:SetPoint("TOPLEFT", 20, -84)
            if empty and A.create:IsShown() then
                A.create:ClearAllPoints(); A.create:SetPoint("TOPLEFT", A.evNone, "BOTTOMLEFT", 0, -16)
                local prev = A.create
                for _, b in ipairs(X.tpl) do b:Show(); b:ClearAllPoints(); b:SetPoint("LEFT", prev, "RIGHT", 10, 0); prev = b end
            else
                for _, b in ipairs(X.tpl) do b:Hide() end
            end
            -- 18: the grow block
            local aW = A.ap:GetWidth() or 500
            X.grow:ClearAllPoints(); X.grow:SetPoint("TOPLEFT", A.apSub, "BOTTOMLEFT", 0, -18); X.grow:SetWidth(aW - 40)
            X.growAd:ClearAllPoints(); X.growAd:SetPoint("TOPLEFT", X.grow, "BOTTOMLEFT", 0, -14)
        end

        function H.Draw()
            if not A.home:IsVisible() then return end
            for _, fn in ipairs({ H.paint, H.layout }) do
                local ok, err = pcall(fn)
                if not ok and not H.warned then H.warned = true; GuildOS:Print("Alliance: " .. tostring(err)) end
            end
        end
        A.home:SetScript("OnShow", function()
            H.Draw(); C_Timer.After(0.05, H.Draw)
        end)
        GuildOS.AllianceUIRefresh = function() if H.Draw then H.Draw() end end
        A.home:SetScript("OnSizeChanged", function() H.Draw() end)
        local since = 0
        A.home:SetScript("OnUpdate", function(_, el) since = since + el; if since >= 4 then since = 0; H.Draw() end end)
        if Art.OnFontsRedrawn then Art.OnFontsRedrawn(A.home, function() H.Draw() end) end
        if GuildOS.JoinRequests and GuildOS.JoinRequests.Listen then GuildOS.JoinRequests:Listen(function() if A.home:IsVisible() then H.Draw() end end) end
        if GuildOS.Alliance and GuildOS.Alliance.ListenJoinReqs then GuildOS.Alliance:ListenJoinReqs(function() if A.home:IsVisible() then H.Draw() end end) end

        -- Deep links to an old sub-tab still land in the right place.
        parent.SelectSub = function(key)
            if key == "chat" then H.setView("chat")
            elseif key == "manage" or key == "setup" then H.setView("manage", key)
            elseif key == "bulletin" or key == "events" or key == "overview" or key == "applications" then H.setView("full", key)
            elseif key == "members" or key == "calendar" or key == "tools" or key == "raids" then H.setView(key)
            else H.setView("home") end
        end
        parent:SetScript("OnShow", function()
            H.paint()
            H.setView(A.view or "home", A.view == "manage" and A.mgrKey or nil)
        end)
        H.setView("home")
        end)
        if not okArt then GuildOS:Print("Alliance art could not start: " .. tostring(errArt)) end
    end
end
