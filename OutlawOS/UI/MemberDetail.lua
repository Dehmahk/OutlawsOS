----------------------------------------------------------------------
-- Guild OS - Member Detail Panel
-- Shows full gear inspection, professions, and attunement details
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

local DETAIL_WIDTH = 460
local DETAIL_HEIGHT = 620

-- Static stat list — defined once at module level to avoid per-call allocation.
local STATS_LIST = {
    { label = L["HP"],  key = "health",    color = "green" },
    { label = L["MP"],  key = "mana",      color = "blue"  },
    { label = L["STR"], key = "strength"  },
    { label = L["AGI"], key = "agility"   },
    { label = L["STA"], key = "stamina"   },
    { label = L["INT"], key = "intellect" },
    { label = L["SPI"], key = "spirit"    },
}
-- Retail's sheet (issue #184): the spec's primary stat, named by which one it is, stamina and the
-- four ratings in percent. No spirit, and no mana bar for most specs.
local PRIMARY_LABEL = { strength = L["STR"], agility = L["AGI"], intellect = L["INT"] }
if GuildOS.Client.isRetail then
    STATS_LIST = {
        { label = L["HP"],      key = "health", color = "green" },
        { primary = true },
        { label = L["STA"],     key = "stamina" },
        { label = L["Crit"],    key = "crit",        pct = true },
        { label = L["Haste"],   key = "haste",       pct = true },
        { label = L["Mastery"], key = "mastery",     pct = true },
        { label = L["Vers"],    key = "versatility", pct = true },
    }
end

-- The stat cells a member's sheet draws, as { label, text, color }: the primary entry becomes the
-- stat the member sent (left out when they sent none), a rating reads in percent. A value the client
-- hid, or one from a guildmate's broadcast that is not a number, shows as "—": it is not a 0 (issue #170),
-- and it does not stop the sheet (issue #184).
function GuildOS:MemberStatCells(stats)
    local out = {}
    if type(stats) ~= "table" then return out end
    for _, s in ipairs(STATS_LIST) do
        local label, key = s.label, s.key
        if s.primary then label, key = PRIMARY_LABEL[stats.primary], stats.primary end
        if label then
            local v = tonumber(stats[key])
            out[#out + 1] = { label = label, text = v and (s.pct and string.format("%.1f%%", v) or tostring(v)) or "—", color = s.color }
        end
    end
    return out
end

----------------------------------------------------------------------
-- Widget pool for PopulateDetail.
-- WoW FontStrings and Textures are never garbage-collected once created.
-- Without pooling, every member view permanently allocates ~200 new
-- FontStrings and ~25 Textures as children of the scroll child.
-- The pool caps growth at the high-water mark of the most complex
-- member ever shown, then reuses those objects for subsequent views.
----------------------------------------------------------------------
local function _pFS(parent)
    local p = parent._p
    p.fsCur = p.fsCur + 1
    local fs = p.fs[p.fsCur]
    if not fs then
        fs = parent:CreateFontString(nil, "OVERLAY")
        p.fs[p.fsCur] = fs
    end
    return fs
end

local function _pBG(parent)
    local p = parent._p
    p.bgCur = p.bgCur + 1
    local tx = p.bg[p.bgCur]
    if not tx then
        tx = parent:CreateTexture(nil, "BACKGROUND")
        p.bg[p.bgCur] = tx
    end
    return tx
end

----------------------------------------------------------------------
-- Create an invisible tooltip hover zone over a region
-- anchor: FontString or Frame to overlay
-- link: itemLink string OR itemId number
-- w, h: optional size override (defaults to anchor size)
----------------------------------------------------------------------
local equipExpanded = false   -- the full equipment list, or the grid of icons (suggestion 12)
local IMPORTANT_EMPTY = { [11] = true, [12] = true, [13] = true, [14] = true, [16] = true }   -- rings, trinkets, main hand

local function CreateItemTooltipZone(parent, anchor, link, w, h)
    if not link then return end
    local zone = CreateFrame("Frame", nil, parent)
    zone:SetAllPoints(anchor)
    if w and h then
        zone:SetSize(w, h)
    end
    zone:EnableMouse(true)
    zone:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if type(link) == "number" then
            GameTooltip:SetHyperlink("item:" .. link)
        else
            GameTooltip:SetHyperlink(link)
        end
        GameTooltip:Show()
    end)
    zone:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    zone:Show()
    return zone
end

----------------------------------------------------------------------
-- Show member detail panel
----------------------------------------------------------------------
function GuildOS:ShowMemberDetail(memberData)
    if not memberData then return end

    local frame = self.DetailFrame
    if not frame then
        frame = CreateDetailFrame()
        self.DetailFrame = frame
    end

    PopulateDetail(frame, memberData)
    frame:Show()
end

----------------------------------------------------------------------
-- Create the detail frame
----------------------------------------------------------------------
function CreateDetailFrame()
    local frame = UI:CreatePanel(UIParent, "GuildOSDetailFrame")
    frame:SetSize(DETAIL_WIDTH, DETAIL_HEIGHT)
    frame:SetPoint("CENTER", 250, 0)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(20)
    frame:Hide()
    UI:StylePopup(frame, { noSheen = true, shadowSize = 18 })

    -- Outer glow border
    local outerBorder = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    outerBorder:SetPoint("TOPLEFT", -2, 2)
    outerBorder:SetPoint("BOTTOMRIGHT", 2, -2)
    outerBorder:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = GuildOS.UI:Edge(outerBorder),
    })
    outerBorder:SetBackdropBorderColor(C.accent.r, C.accent.g, C.accent.b, 0.3)
    outerBorder:SetFrameLevel(19)

    -- Top glow
    local topGlow = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    topGlow:SetTexture("Interface\\Buttons\\WHITE8x8")
    topGlow:SetPoint("TOPLEFT", 1, -1)
    topGlow:SetPoint("TOPRIGHT", -1, -1)
    topGlow:SetHeight(80)
    topGlow:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(C.accent.r, C.accent.g, C.accent.b, 0.06))

    ----------------------------------------------------------------
    -- Title Bar
    ----------------------------------------------------------------
    local titleBar = CreateFrame("Frame", nil, frame)
    titleBar:SetPoint("TOPLEFT")
    titleBar:SetPoint("TOPRIGHT")
    -- +14 over the original 50 so an "alt of X" line can sit under the
    -- name/info subtitle when the member is a linked alt.
    titleBar:SetHeight(64)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() frame:StartMoving() end)
    titleBar:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

    local titleBg = titleBar:CreateTexture(nil, "ARTWORK")
    titleBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    titleBg:SetAllPoints()
    titleBg:SetVertexColor(C.headerBg.r, C.headerBg.g, C.headerBg.b, C.headerBg.a)

    -- Class icon (big)
    local classIconFrame = CreateFrame("Frame", nil, titleBar, "BackdropTemplate")
    classIconFrame:SetSize(38, 38)
    classIconFrame:SetPoint("LEFT", 10, 0)
    classIconFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = GuildOS.UI:Edge(classIconFrame),
    })
    classIconFrame:SetBackdropColor(0, 0, 0, 0.8)
    classIconFrame:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.8)

    local classIcon = classIconFrame:CreateTexture(nil, "ARTWORK")
    classIcon:SetPoint("TOPLEFT", 2, -2)
    classIcon:SetPoint("BOTTOMRIGHT", -2, 2)
    classIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.classIcon = classIcon
    frame.classIconFrame = classIconFrame

    -- Name
    local nameText = UI:CreateTitle(titleBar, "", 18)
    nameText:SetPoint("LEFT", classIconFrame, "RIGHT", 10, 6)
    frame.nameText = nameText

    -- Subtitle (level, race, class)
    local infoText = UI:CreateText(titleBar, "", 11, C.silver.r, C.silver.g, C.silver.b)
    infoText:SetPoint("LEFT", classIconFrame, "RIGHT", 10, -10)
    frame.infoText = infoText

    -- Alt-of indicator (only shown when the member is a linked alt)
    local altTagText = UI:CreateText(titleBar, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    altTagText:SetPoint("LEFT", classIconFrame, "RIGHT", 10, -24)
    frame.altTagText = altTagText

    -- Close button
    local closeBtn = UI:TitleBarButton(titleBar, "close")
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -12)
    closeBtn:SetScript("OnClick", function() frame:Hide() end)

    -- Title line
    local titleLine = UI:CreateAccentLine(frame, 2)
    titleLine:SetPoint("TOPLEFT", 0, -64)
    titleLine:SetPoint("TOPRIGHT", 0, -64)

    ----------------------------------------------------------------
    -- Content scroll
    ----------------------------------------------------------------
    local content = CreateFrame("ScrollFrame", "GuildOSDetailScroll", frame, "UIPanelScrollFrameTemplate")
    content:SetPoint("TOPLEFT", 5, -69)
    content:SetPoint("BOTTOMRIGHT", -10, 5)
    UI:SkinScrollBar(content, "GuildOSDetailScroll")

    local child = CreateFrame("Frame", "GuildOSDetailScrollChild", content)
    child:SetWidth(DETAIL_WIDTH - 35)
    child:SetHeight(1) -- will grow
    content:SetScrollChild(child)
    frame.content = child

    table.insert(UISpecialFrames, "GuildOSDetailFrame")

    return frame
end

----------------------------------------------------------------------
-- Populate detail with member data
----------------------------------------------------------------------
function PopulateDetail(frame, data)
    local child = frame.content
    -- Initialise or reset the FontString/Texture pool. Pooled objects are
    -- hidden and their cursors reset so the current populate reuses them
    -- in order rather than accumulating fresh C-level objects each call.
    if not child._p then
        child._p = { fs = {}, bg = {}, fsCur = 0, bgCur = 0 }
    end
    local p = child._p
    for _, fs in ipairs(p.fs) do
        fs:Hide(); fs:ClearAllPoints(); fs:SetText(""); fs:SetWidth(0); fs:SetWordWrap(false)
    end
    for _, tx in ipairs(p.bg) do tx:Hide(); tx:ClearAllPoints() end
    p.fsCur, p.bgCur = 0, 0
    -- Hide non-pooled child frames (Buttons, EditBoxes, plain Frames created
    -- by interactive sections such as alt-links and trial notes).
    local children = { child:GetChildren() }
    for _, c in ipairs(children) do c:Hide() end

    -- The scroll position is kept from the member before, so checking several people does not lose
    -- the place; it is clamped to this card's length at the end.
    local scrollKeep = child:GetParent():GetVerticalScroll() or 0

    -- Class icon
    local classCoords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[data.class]
    if classCoords then
        frame.classIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
        frame.classIcon:SetTexCoord(unpack(classCoords))
    end

    -- Class color for border
    local cr, cg, cb = GuildOS:GetClassColor(data.class)
    frame.classIconFrame:SetBackdropBorderColor(cr, cg, cb, 0.9)

    -- Name
    -- A founding member's scroll and since when (WoW: Forever, issue #209).
    local founder = GuildOS.Founding and data.key and GuildOS.Founding:Founders()[data.key]
    frame.nameText:SetText(founder and (data.name .. " " .. GuildOS.Founding.BADGE) or data.name)
    frame.nameText:SetTextColor(cr, cg, cb)

    -- Info line
    -- Defence in depth: string.format on a nil takes the WHOLE panel down, and
    -- these two fields come from the live roster rather than the synced member
    -- data, so any caller holding only a db.members entry would crash here.
    -- GuildOS:GetMemberRecord builds the correct merged record; this is the net
    -- under it, not a substitute for it.
    local raceStr = (data.race and data.race ~= "") and data.race or L["Unknown"]
    local infoLine = string.format(L["Level %d %s %s  |  %s"],
        data.level or 0, raceStr, data.classDisplay or data.class or "?", data.rank or "?")
    -- Cross-addon presence: append which sibling Chehul addons this player is
    -- currently broadcasting on the mesh (e.g. "· PartyLens"). Empty if none.
    if GuildOS.Mesh then
        infoLine = infoLine .. GuildOS.Mesh:PresenceSuffix(data.name)
    end
    frame.infoText:SetText(infoLine)

    -- Alt-of indicator: nil unless this member is linked to a main.
    local memberKey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
    frame.altTagText:SetText((GuildOS.GetAltTag and GuildOS:GetAltTag(memberKey)) or "")

    local yOff = -5
    local contentWidth = DETAIL_WIDTH - 35

    -- The founding line sits in the body, not the header, so a long date and source note never run
    -- past the window's edge.
    if founder then
        local how = ({ firstSeen = L["first seen here"], claim = L["their own claim"] })[founder.src]
        local foundLine = _pFS(child)
        GuildOS:ApplyFont(foundLine, 10)
        foundLine:SetPoint("TOPLEFT", 15, yOff - 2)
        foundLine:SetWidth(contentWidth - 30)
        foundLine:SetJustifyH("LEFT")
        foundLine:SetWordWrap(true)
        foundLine:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
        foundLine:SetText(string.format(L["Founding member · joined %s"], date("!%Y-%m-%d", founder.joinedAt))
            .. (how and ("  (" .. how .. ")") or ""))
        foundLine:Show()
        yOff = yOff - (foundLine:GetStringHeight() + 8)
    end

    ----------------------------------------------------------------
    -- Section: the Outlaw record (#10): join date, clears, finds, notoriety, promotion readiness
    ----------------------------------------------------------------
    if GuildOS.Toolkit then
        local okR, recLines = pcall(GuildOS.Toolkit.Record, GuildOS.Toolkit, data.name, data.level)
        if okR and recLines and #recLines > 0 then
            yOff = yOff - 6
            yOff = CreateSectionHeader(child, L["OUTLAW RECORD"], yOff, contentWidth)
            for _, text in ipairs(recLines) do
                local fs = _pFS(child)
                GuildOS:ApplyFont(fs, 10)
                fs:SetPoint("TOPLEFT", 15, yOff - 2)
                fs:SetWidth(contentWidth - 30)
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(true)
                fs:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
                fs:SetText(text)
                fs:Show()
                yOff = yOff - (fs:GetStringHeight() + 4)
            end
            yOff = yOff - 4
        end
    end

    ----------------------------------------------------------------
    -- Section: Trial Status (officer only)
    ----------------------------------------------------------------
    ----------------------------------------------------------------
    -- Section: Trial Status (officer only)
    ----------------------------------------------------------------
    if GuildOS.TrialTracker and GuildOS:IsOfficer() then
        local playerKey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
        local trial = GuildOS.TrialTracker:GetTrial(playerKey)
        if trial then
            yOff = yOff - 10
            local daysRem = GuildOS.TrialTracker:GetDaysRemaining(playerKey)
            local daysSince = GuildOS.TrialTracker:GetDaysSinceStart(playerKey)
            -- The state worked out from the start and the guild's length, not the word stored (#249).
            local state = GuildOS.TrialTracker:GetState(playerKey)
            local stateText = ({ trial = L["TRIAL"], review = L["READY TO REVIEW"], left = L["LEFT THE GUILD"],
                approved = L["APPROVED"], denied = L["DENIED"] })[state] or tostring(trial.status or "?"):upper()
            local trialStr = L["TRIAL STATUS  --  "] .. stateText
            if daysRem and state == "trial" then trialStr = trialStr .. "  (" .. daysRem .. L[" days left)"] end
            yOff = CreateSectionHeader(child, trialStr, yOff, contentWidth)

            local infoStr = _pFS(child)
            GuildOS:ApplyFont(infoStr, 10)
            infoStr:SetPoint("TOPLEFT", 15, yOff - 5)
            infoStr:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
            -- A trial started with nobody vouching for the newcomer names the addon as sponsor: say so.
            local sponsor = (trial.sponsor == nil or trial.sponsor == "" or trial.sponsor == GuildOS.TrialTracker.AUTO_SPONSOR)
                and L["No sponsor yet"] or trial.sponsor
            infoStr:SetText(L["Sponsor: "] .. sponsor .. L["  |  Day "] .. (daysSince or 0))
            infoStr:Show()
            yOff = yOff - 20

            -- Progress tracking
            local progress = GuildOS.TrialTracker:GetProgress(playerKey)
            if progress then
                -- iLvl progress
                local ilvlColor = progress.ilvlDelta > 0 and C.green or (progress.ilvlDelta < 0 and C.red or C.silver)
                local ilvlSign = progress.ilvlDelta > 0 and "+" or ""
                local ilvlStr = format(L["Item level %d at start, %d now (%s%d)"], progress.startIlvl, progress.currentIlvl, ilvlSign, progress.ilvlDelta)
                local ilvlText = _pFS(child)
                GuildOS:ApplyFont(ilvlText, 10)
                ilvlText:SetPoint("TOPLEFT", 15, yOff - 3)
                ilvlText:SetTextColor(ilvlColor.r, ilvlColor.g, ilvlColor.b)
                ilvlText:SetText(ilvlStr)
                ilvlText:Show()

                -- Attunement progress, where the game has attunements (TBC, ADR-0014; issue #184)
                if GuildOS.AttunementTracker then
                    local attColor = progress.attDelta > 0 and C.green or C.silver
                    local attStr = format(L["Attunements: %d/%d >> %d/%d  (+%d)"], progress.startAttDone, progress.attTotal, progress.currentAttDone, progress.attTotal, progress.attDelta)
                    local attText = _pFS(child)
                    GuildOS:ApplyFont(attText, 10)
                    attText:SetPoint("TOPLEFT", contentWidth / 2, yOff - 3)
                    attText:SetTextColor(attColor.r, attColor.g, attColor.b)
                    attText:SetText(attStr)
                    attText:Show()
                end
                yOff = yOff - 16
            end

        end
    end

    ----------------------------------------------------------------
    -- Section: Spec
    ----------------------------------------------------------------
    local playerKey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
    local specLabel = GuildOS.SpecChecker and GuildOS.SpecChecker:GetSpecLabel(playerKey)

    yOff = CreateSectionHeader(child, L["TALENT SPEC"], yOff, contentWidth)
    yOff = yOff - 5

    if specLabel then
        local spec = GuildOS.db.members and GuildOS.db.members[playerKey] and GuildOS.db.members[playerKey].spec

        -- Talent distribution bar (one segment per tree; clickable to view tree)
        if spec and spec.points and spec.names then
            local barFrame = CreateFrame("Button", nil, child)
            barFrame:SetPoint("TOPLEFT", 10, yOff)
            barFrame:SetSize(contentWidth - 20, 20)
            barFrame:RegisterForClicks("LeftButtonUp")
            if spec.talents then
                barFrame:SetScript("OnClick", function()
                    local freshSpec = GuildOS.db.members[playerKey]
                        and GuildOS.db.members[playerKey].spec
                    GuildOS:ShowTalentViewer(freshSpec or spec, data.name, data.class)
                end)
                barFrame:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(L["Click to view talent tree"], 1, 1, 0.6)
                    GameTooltip:Show()
                end)
                barFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            barFrame:Show()

            local total = 0
            for _, pts in ipairs(spec.points) do total = total + pts end
            if total == 0 then total = 1 end

            -- Three colour shades for the three trees
            local treeColors = {
                { r = cr,      g = cg,      b = cb      },
                { r = cr*0.65, g = cg*0.65, b = cb*0.65 },
                { r = cr*0.40, g = cg*0.40, b = cb*0.40 },
            }

            local BAR_W = contentWidth - 20
            local xPos = 0
            local nonZero = 0
            for _, pts in ipairs(spec.points) do if pts > 0 then nonZero = nonZero + 1 end end

            local drawn = 0
            for i, pts in ipairs(spec.points) do
                if pts > 0 then
                    drawn = drawn + 1
                    -- Last drawn segment gets the remainder to absorb rounding drift.
                    local segW
                    if drawn == nonZero then
                        segW = BAR_W - xPos
                    else
                        segW = math.floor((pts / total) * BAR_W + 0.5)
                    end

                    -- Segment fill
                    local seg = barFrame:CreateTexture(nil, "OVERLAY")
                    seg:SetTexture("Interface\\Buttons\\WHITE8x8")
                    seg:SetPoint("TOPLEFT", xPos, 0)
                    seg:SetSize(segW, 18)
                    local tc = treeColors[i] or treeColors[1]
                    seg:SetVertexColor(tc.r, tc.g, tc.b, 0.85)
                    seg:Show()

                    -- Label clipped to segment width; text adapts to available space
                    local segLabel = barFrame:CreateFontString(nil, "OVERLAY")
                    GuildOS:ApplyFont(segLabel, 9)
                    segLabel:SetPoint("TOPLEFT", xPos + 4, -1)
                    segLabel:SetSize(segW - 8, 18)
                    segLabel:SetJustifyH("CENTER")
                    segLabel:SetJustifyV("MIDDLE")
                    segLabel:SetWordWrap(false)
                    segLabel:SetTextColor(1, 1, 1, 0.95)
                    if segW >= 55 then
                        segLabel:SetText(pts .. "  " .. (spec.names[i] or ""))
                    elseif segW >= 22 then
                        segLabel:SetText(tostring(pts))
                    else
                        segLabel:SetText("")
                    end
                    segLabel:Show()

                    -- 1-px divider before each segment except the first
                    if xPos > 0 then
                        local div = barFrame:CreateTexture(nil, "OVERLAY")
                        div:SetTexture("Interface\\Buttons\\WHITE8x8")
                        div:SetPoint("TOPLEFT", xPos, 0)
                        div:SetHeight(18)
                        GuildOS.UI:Hairline(div, "Width")
                        div:SetVertexColor(0, 0, 0, 0.7)
                        div:Show()
                    end

                    xPos = xPos + segW
                end
            end
            yOff = yOff - 24
        end

        -- Text label: e.g.  "41 / 5 / 15  (Protection)"
        local specText = _pFS(child)
        GuildOS:ApplyFont(specText, 13)
        specText:SetPoint("TOPLEFT", 10, yOff)
        specText:SetTextColor(cr, cg, cb)
        specText:SetText(specLabel)
        specText:Show()
        yOff = yOff - 22

        if spec and spec.scannedAt and spec.scannedAt > 0 then
            local age = GetServerTime() - spec.scannedAt
            local ageStr
            if age < 3600 then
                ageStr = math.floor(age / 60) .. L["m ago"]
            elseif age < 86400 then
                ageStr = math.floor(age / 3600) .. L["h ago"]
            else
                ageStr = math.floor(age / 86400) .. L["d ago"]
            end
            local scanText = _pFS(child)
            GuildOS:ApplyFont(scanText, 9)
            scanText:SetPoint("TOPLEFT", 10, yOff)
            scanText:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.6)
            scanText:SetText(L["Last scanned: "] .. ageStr)
            scanText:Show()
            yOff = yOff - 18
        end
    else
        local noSpec = _pFS(child)
        GuildOS:ApplyFont(noSpec, 11)
        noSpec:SetPoint("TOPLEFT", 15, yOff)
        noSpec:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.5)
        noSpec:SetText(L["No spec data. Use /outlawos specs to scan the group."])
        noSpec:Show()
        yOff = yOff - 25
    end

    yOff = yOff - 8

    ----------------------------------------------------------------
    -- Section: Stats
    ----------------------------------------------------------------
    if data.stats then
        yOff = CreateSectionHeader(child, L["CHARACTER STATS"], yOff, contentWidth)
        yOff = yOff - 5

        local statsGrid = CreateFrame("Frame", nil, child)
        statsGrid:SetPoint("TOPLEFT", 10, yOff)
        statsGrid:SetSize(contentWidth - 20, 40)
        statsGrid:Show()

        local colWidth = (contentWidth - 20) / 4
        for i, stat in ipairs(GuildOS:MemberStatCells(data.stats)) do
            local col = ((i - 1) % 4)
            local row = math.floor((i - 1) / 4)
            local sc = stat.color and C[stat.color] or C.white

            local label = _pFS(child)
            GuildOS:ApplyFont(label, 9)
            label:SetPoint("TOPLEFT", statsGrid, "TOPLEFT", col * colWidth, -(row * 20))
            label:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.7)
            label:SetText(stat.label)
            label:Show()

            local value = _pFS(child)
            GuildOS:ApplyFont(value, 11)
            value:SetPoint("LEFT", label, "RIGHT", 4, 0)
            value:SetTextColor(sc.r, sc.g, sc.b)
            value:SetText(stat.text)
            value:Show()
        end

        yOff = yOff - 50
    end

    ----------------------------------------------------------------
    -- Section: Mythic+ and the Great Vault (retail, issue #187): what the member's own client sent.
    -- A guildmate without Guild OS sent nothing, and has no section.
    ----------------------------------------------------------------
    local MP = GuildOS.MythicPlus
    if MP and (type(data.mplus) == "table" or type(data.vault) == "table") then
        local function cell(label, text, x, y, color)
            local l = _pFS(child)
            GuildOS:ApplyFont(l, 9)
            l:SetPoint("TOPLEFT", x, y)
            l:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.7)
            l:SetText(label)
            l:Show()
            local v = _pFS(child)
            GuildOS:ApplyFont(v, 11)
            v:SetPoint("LEFT", l, "RIGHT", 4, 0)
            color = color or C.white
            v:SetTextColor(color.r, color.g, color.b)
            v:SetText(text)
            v:Show()
        end

        yOff = CreateSectionHeader(child, L["MYTHIC+"], yOff, contentWidth)
        yOff = yOff - 5
        local rating = MP:Rating(data.mplus)
        local r, g, b = GuildOS.Compat.RatingColor(rating)
        cell(L["Rating"], rating and tostring(rating) or "\226\128\148", 10, yOff, r and { r = r, g = g, b = b } or C.gold)
        cell(L["Keystone"], MP:KeystoneText(data.mplus) or L["none"], 10 + (contentWidth - 20) / 3, yOff)
        yOff = yOff - 26

        yOff = CreateSectionHeader(child, L["GREAT VAULT"], yOff, contentWidth)
        yOff = yOff - 5
        local cells, why = MP:VaultCells(data.vault, GuildOS.Compat.WeekStart())
        if cells then
            for i, c in ipairs(cells) do
                cell(c.label, c.text, 10 + (i - 1) * (contentWidth - 20) / 3, yOff)
            end
        else
            local none = _pFS(child)
            GuildOS:ApplyFont(none, 11)
            none:SetPoint("TOPLEFT", 15, yOff)
            none:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.5)
            none:SetText(why == "old" and L["Not updated since the weekly reset."] or L["No vault data yet."])
            none:Show()
        end
        yOff = yOff - 26
    end

    ----------------------------------------------------------------
    -- Section: Equipment
    ----------------------------------------------------------------
     yOff = CreateSectionHeader(child, L["EQUIPMENT"] .. (data.avgIlvl and data.avgIlvl > 0 and (L["  -  Avg iLvl: "] .. data.avgIlvl) or ""), yOff, contentWidth)
    yOff = yOff - 5

    if data.gear then
        if equipExpanded then
            for _, slotInfo in ipairs(GuildOS.SlotIDs) do
                local item = data.gear[slotInfo.id]
                yOff = CreateGearRow(child, slotInfo.id, item, yOff, contentWidth)
            end
        else
            yOff = CreateGearGrid(child, data.gear, yOff, contentWidth)
        end
        local toggle = UI:CreateButton(child, equipExpanded and L["Hide the full list"] or L["Show the full list"], 150, 20)
        UI:SetButtonVariant(toggle, "ghost")
        toggle:SetPoint("TOPLEFT", 15, yOff - 4)
        toggle:SetScript("OnClick", function()
            equipExpanded = not equipExpanded
            PopulateDetail(frame, data)
        end)
        yOff = yOff - 26
    else
        local noData = _pFS(child)
        GuildOS:ApplyFont(noData, 11)
        noData:SetPoint("TOPLEFT", 15, yOff)
        noData:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.5)
        noData:SetText(L["No gear data available. Player needs OutlawOS addon."])
        noData:Show()
        yOff = yOff - 25
    end

    ----------------------------------------------------------------
    -- Section: Professions
    ----------------------------------------------------------------
    yOff = yOff - 10
    yOff = CreateSectionHeader(child, L["PROFESSIONS"], yOff, contentWidth)
    yOff = yOff - 5

    if data.professions and #data.professions > 0 then
        for _, prof in ipairs(data.professions) do
            yOff = CreateProfessionRow(child, prof, yOff, contentWidth)
        end
    else
        local noData = _pFS(child)
        GuildOS:ApplyFont(noData, 11)
        noData:SetPoint("TOPLEFT", 15, yOff)
        noData:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.5)
        noData:SetText(L["No profession data available."])
        noData:Show()
        yOff = yOff - 25
    end

    ----------------------------------------------------------------
    -- Section: Attunements (account-wide propagation from linked chars).
    -- TBC content: only on TBC Anniversary (ADR-0014).
    ----------------------------------------------------------------
    if GuildOS.Client.isAnniversary then
        yOff = yOff - 10
        yOff = CreateSectionHeader(child, L["RAID ATTUNEMENTS"], yOff, contentWidth)
        yOff = yOff - 5

        local attsToShow
        if GuildOS.AttunementTracker then
            attsToShow = GuildOS.AttunementTracker:GetEffectiveAttunements(playerKey)
        else
            attsToShow = data.attunements
        end

        if attsToShow and #attsToShow > 0 then
            for _, att in ipairs(attsToShow) do
                yOff = CreateAttunementRow(child, att, yOff, contentWidth)
            end
        else
            local noData = _pFS(child)
            GuildOS:ApplyFont(noData, 11)
            noData:SetPoint("TOPLEFT", 15, yOff)
            noData:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.5)
            noData:SetText(L["No attunement data available."])
            noData:Show()
            yOff = yOff - 25
        end
    end

    ----------------------------------------------------------------
    -- Section: Wishlist (nativa)
    ----------------------------------------------------------------
    -- By the whole key on retail, where a list is filed under it (issue #185).
    local wishData = GuildOS.Wishlist and GuildOS.Wishlist:ListFor(playerKey, data.name)
    if wishData and wishData.wishlist and #wishData.wishlist > 0 then
        yOff = yOff - 10
        local wishHeader = L["WISHLIST  --  "] .. #wishData.wishlist .. L[" item(s)"]
        yOff = CreateSectionHeader(child, wishHeader, yOff, contentWidth)
        yOff = yOff - 5

        for _, item in ipairs(wishData.wishlist) do
            local qColor = C.white
            if GuildOS.Wishlist and GuildOS.QualityColors then
                local q = GuildOS.Wishlist:GetItemQuality(item.itemId)
                qColor = GuildOS.QualityColors[q] or C.white
            end
            local localName = GuildOS.Wishlist and GuildOS.Wishlist:GetItemName(item.itemId) or (L["Item #"] .. (item.itemId or "?"))
            local osStr = item.isOffspec and " |cffAAAAAA(OS)|r" or ""
            local itemStr = _pFS(child)
            GuildOS:ApplyFont(itemStr, 10)
            itemStr:SetPoint("TOPLEFT", 20, yOff)
            itemStr:SetWidth(contentWidth - 30)
            itemStr:SetJustifyH("LEFT")
            itemStr:SetWordWrap(false)
            itemStr:SetTextColor(qColor.r, qColor.g, qColor.b)
            itemStr:SetText(string.format("#%d %s%s", item.order or 0, localName, osStr))
            itemStr:Show()
            CreateItemTooltipZone(child, itemStr, item.itemId)
            yOff = yOff - 15
        end
    end

    ----------------------------------------------------------------
    -- Section: Raid Attendance
    ----------------------------------------------------------------
    if GuildOS.RaidTracker then
        yOff = yOff - 10
        playerKey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
        -- The core with the most nights that count, as the roster's figure (#134); with none anywhere
        -- (not even nights with no core), the one with the most raids.
        local playerGroup  = GuildOS.RaidTracker:GetPlayerGroup(playerKey, "raids25")
        if playerGroup == "" and (GuildOS.RaidTracker:GetAttendance(playerKey, "").raids25 or 0) == 0 then
            playerGroup = GuildOS.RaidTracker:GetPlayerGroup(playerKey)
        end
        local att          = GuildOS.RaidTracker:GetAttendance(playerKey, playerGroup)
        local pct          = GuildOS.RaidTracker:GetAttendance25ManPercent(playerKey, playerGroup)
        local total25      = GuildOS.RaidTracker:GetTotal25ManSessions(playerGroup)
        local raids25      = att.raids25 or 0
        local groupSuffix  = playerGroup ~= "" and ("  [" .. playerGroup .. "]") or ""
        local attStr = total25 == 0
            and (L["RAID ATTENDANCE%s  --  no 25-man raids tracked yet"]):format(groupSuffix)
            or string.format(GuildOS.RaidTracker:ProgLabel(L["RAID ATTENDANCE%s  --  %d%%  (%d/%d raids, 25-man)"]),
                groupSuffix, pct, raids25, total25)
        yOff = CreateSectionHeader(child, attStr, yOff, contentWidth)

        if att.lastRaid > 0 then
            local lastStr = _pFS(child)
            GuildOS:ApplyFont(lastStr, 10)
            lastStr:SetPoint("TOPLEFT", 15, yOff - 5)
            lastStr:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
            lastStr:SetText(L["Last raid: "] .. GuildOS:DateText(att.lastRaid, "/%Y"))
            lastStr:Show()
            yOff = yOff - 20
        end
    end

    ----------------------------------------------------------------
    -- Section: Loot History
    ----------------------------------------------------------------
    if GuildOS.LootTracker then
        yOff = yOff - 10
        playerKey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
        local lootCount = GuildOS.LootTracker:GetLootCount(playerKey)
        local lootHeader = L["LOOT HISTORY  --  "] .. lootCount .. L[" items"]
        yOff = CreateSectionHeader(child, lootHeader, yOff, contentWidth)

        local recentLoot = GuildOS.LootTracker:GetPlayerLoot(playerKey, 5)
        for _, entry in ipairs(recentLoot) do
            local qColor = GuildOS.QualityColors[entry.quality] or GuildOS.QualityColors[1]
            local itemStr = _pFS(child)
            GuildOS:ApplyFont(itemStr, 10)
            itemStr:SetPoint("TOPLEFT", 15, yOff - 5)
            itemStr:SetWidth(contentWidth - 30)
            itemStr:SetJustifyH("LEFT")
            itemStr:SetWordWrap(false)
            -- Resolve item name via GetItemInfo for correct client locale.
            -- GetItemInfo accepts itemLink directly, so no need to parse the ID.
            local localItemName = GuildOS.Compat.GetItemInfo(entry.itemLink or entry.itemId or 0)
            local displayName = localItemName or entry.itemName or "?"
            local dateStr = entry.timestamp and (" |cffAAAAAA" .. GuildOS:DateText(entry.timestamp) .. "|r") or ""
            local raidStr = entry.raid and entry.raid ~= "" and (" |cff888888(" .. entry.raid .. ")|r") or ""
            itemStr:SetText(string.format("|cff%02x%02x%02x%s|r%s%s",
                qColor.r * 255, qColor.g * 255, qColor.b * 255,
                displayName, raidStr, dateStr))
            itemStr:Show()
            if entry.itemLink then
                CreateItemTooltipZone(child, itemStr, entry.itemLink)
            end
            yOff = yOff - 15
        end
        if lootCount == 0 then
            yOff = yOff - 5
        end
    end

    ----------------------------------------------------------------
    -- Section: Officer Notes (officer only)
    ----------------------------------------------------------------
    if GuildOS:IsOfficer() then
        local okey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
        local trial = GuildOS.TrialTracker and GuildOS.TrialTracker:GetTrial(okey)
        local notes = GuildOS.OfficerNotes and GuildOS.OfficerNotes:GetNotes(okey) or {}
        local trialNotes = (trial and trial.notes) or {}
        if trial or GuildOS.OfficerNotes then
            yOff = yOff - 10
            yOff = CreateSectionHeader(child, L["OFFICER NOTES  --  "] .. (#notes + #trialNotes) .. L[" notes"], yOff, contentWidth)
            yOff = yOff - 5

            if GuildOS.OfficerNotes then
                local tags = GuildOS.OfficerNotes:GetAllTags(okey)
                if next(tags) then
                    local tagParts = {}
                    for k, v in pairs(tags) do
                        table.insert(tagParts, k .. ": " .. tostring(v))
                    end
                    local tagStr = _pFS(child)
                    GuildOS:ApplyFont(tagStr, 9)
                    tagStr:SetPoint("TOPLEFT", 15, yOff - 5)
                    tagStr:SetTextColor(C.accent.r, C.accent.g, C.accent.b)
                    tagStr:SetText(table.concat(tagParts, "  |  "))
                    tagStr:Show()
                    yOff = yOff - 16
                end
            end

            -- The trial's comments, all of them, then the officers' notes, the last three
            for _, note in ipairs(trialNotes) do
                local noteFS = _pFS(child)
                GuildOS:ApplyFont(noteFS, 9)
                noteFS:SetPoint("TOPLEFT", 20, yOff - 2)
                noteFS:SetWidth(contentWidth - 40)
                noteFS:SetJustifyH("LEFT")
                noteFS:SetWordWrap(true)
                local dateStr = note.timestamp and GuildOS:DateText(note.timestamp, " %H:%M") or ""
                noteFS:SetText(format("|cffAAAAAA[%s %s]|r %s", note.author or "?", dateStr, note.text or ""))
                noteFS:Show()
                yOff = yOff - (noteFS:GetStringHeight() + 4)
            end
            for i = 1, math.min(3, #notes) do
                local note = notes[i]
                local noteStr = _pFS(child)
                GuildOS:ApplyFont(noteStr, 9)
                noteStr:SetPoint("TOPLEFT", 15, yOff - 3)
                noteStr:SetWidth(contentWidth - 30)
                noteStr:SetJustifyH("LEFT")
                noteStr:SetWordWrap(true)
                local dateStr = note.timestamp and GuildOS:DateText(note.timestamp) or ""
                noteStr:SetText("|cffAAAAAA[" .. (note.author or "?") .. " " .. dateStr .. "]|r " .. (note.text or ""))
                noteStr:Show()
                yOff = yOff - (noteStr:GetStringHeight() + 4)
            end

            -- One box: a trial comment while there is a trial, else an officer note
            local function saveComment(text)
                if trial then
                    GuildOS.TrialTracker:AddTrialNote(okey, text)
                elseif GuildOS.OfficerNotes then
                    GuildOS.OfficerNotes:AddNote(okey, text)
                end
            end
            local addNoteBox = CreateFrame("EditBox", nil, child, "BackdropTemplate")
            addNoteBox:SetSize(contentWidth - 100, 22)
            addNoteBox:SetPoint("TOPLEFT", 15, yOff - 8)
            addNoteBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(addNoteBox) })
            addNoteBox:SetBackdropColor(GuildOS.Colors.well.r, GuildOS.Colors.well.g, GuildOS.Colors.well.b, 1)
            addNoteBox:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.4)
            GuildOS:ApplyFont(addNoteBox, 10)
            addNoteBox:SetTextColor(C.white.r, C.white.g, C.white.b)
            addNoteBox:SetTextInsets(6, 6, 2, 2)
            addNoteBox:SetAutoFocus(false)
            addNoteBox:SetMaxLetters(200)
            addNoteBox:Show()

            local placeholder = addNoteBox:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(placeholder, 10)
            placeholder:SetPoint("LEFT", 6, 0)
            placeholder:SetTextColor(0.35, 0.35, 0.35)
            placeholder:SetText(L["Add officer comment..."])
            addNoteBox:SetScript("OnTextChanged", function(self)
                if self:GetText() ~= "" then placeholder:Hide() else placeholder:Show() end
            end)
            addNoteBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

            local addBtn = UI:CreateButton(child, L["Add"], 60, 22)
            addBtn:SetPoint("LEFT", addNoteBox, "RIGHT", 6, 0)
            addNoteBox:SetWidth(contentWidth - 12 - 15 - 6 - addBtn:GetWidth())
            addBtn:SetScript("OnClick", function()
                local text = addNoteBox:GetText()
                if text and strtrim(text) ~= "" then
                    saveComment(strtrim(text))
                    addNoteBox:SetText("")
                    addNoteBox:ClearFocus()
                    PopulateDetail(frame, data)
                end
            end)
            addNoteBox:SetScript("OnEnterPressed", function(self)
                local text = self:GetText()
                if text and strtrim(text) ~= "" then
                    saveComment(strtrim(text))
                    self:SetText("")
                    self:ClearFocus()
                    PopulateDetail(frame, data)
                end
            end)

            yOff = yOff - 36
        end
    end

    ----------------------------------------------------------------
    -- Section: Linked Characters (officers manage anyone; members manage
    -- their own alts on the current character via self-claim)
    ----------------------------------------------------------------
    local myKey = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    local isSelfManage = (playerKey == myKey)
    if (GuildOS:IsOfficer() or isSelfManage) and GuildOS.Toolkit then
        local okA, alts = pcall(GuildOS.Toolkit.AltOverview, GuildOS.Toolkit, playerKey)
        if okA and alts then
            yOff = yOff - 10
            yOff = CreateSectionHeader(child, L["ALL CHARACTERS"] .. "  --  " .. #alts, yOff, contentWidth)
            yOff = yOff - 3
            for _, a in ipairs(alts) do
                local fs = _pFS(child)
                GuildOS:ApplyFont(fs, 10)
                fs:SetPoint("TOPLEFT", 15, yOff - 2)
                fs:SetWidth(contentWidth - 30)
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(true)
                local hex = GuildOS:GetClassColorHex(a.class or "")
                fs:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
                fs:SetText(string.format("|cff%s%s|r  %d%s%s", hex, a.name, a.level or 0,
                    a.online and "  |cff66dd66on|r" or (a.here and "" or "  |cff888888not in guild|r"),
                    a.profs ~= "" and ("  |  " .. a.profs) or ""))
                fs:Show()
                yOff = yOff - (fs:GetStringHeight() + 4)
            end
        end
    end
    if GuildOS:IsOfficer() or isSelfManage then
        yOff = yOff - 10
        local linkedKeys = GuildOS:GetLinkedChars(playerKey)
        local altLinks = (GuildOS.db and GuildOS.db.altLinks) or {}

        -- Header shows how many chars are linked
        local linkCount = #linkedKeys - 1  -- exclude self
        local hdrSuffix = linkCount > 0 and ("  --  " .. linkCount .. L[" linked"]) or L["  --  none"]
        yOff = CreateSectionHeader(child, L["LINKED CHARACTERS"] .. hdrSuffix, yOff, contentWidth)
        yOff = yOff - 5

        -- The officer's note is about attunements: none where the game has none (issue #184).
        local noteText = not GuildOS:IsOfficer()
            and L["Add your own alts (any account). An officer's client applies them guild-wide."]
            or (GuildOS.AttunementTracker and L["Linked chars share attunements account-wide."])
        if noteText then
            local noteLabel = _pFS(child)
            GuildOS:ApplyFont(noteLabel, 9)
            noteLabel:SetPoint("TOPLEFT", 12, yOff)
            noteLabel:SetWidth(contentWidth - 24)
            noteLabel:SetJustifyH("LEFT")
            noteLabel:SetWordWrap(true)
            noteLabel:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.7)
            noteLabel:SetText(noteText)
            noteLabel:Show()
            yOff = yOff - noteLabel:GetStringHeight() - 6
        end

        -- /outlawos myalts: on your own sheet, find your characters in the guild and offer to link them (#142).
        if isSelfManage and GuildOS.AltAutoDetect then
            local detectBtn = UI:CreateButton(child, L["Detect my alts"], 140, 20)
            detectBtn:SetPoint("TOPLEFT", 12, yOff)
            detectBtn:SetScript("OnClick", function() GuildOS.AltAutoDetect:PromptNow() end)
            yOff = yOff - 26
        end

        -- Each row's buttons end here, right-aligned; a button's RIGHT is anchored to its
        -- row label's LEFT (x = 12) so it also sits on the label's vertical centre.
        local rightX = contentWidth - 12

        -- The viewed character is excluded from the list below, so without this
        -- row you could not promote your CURRENT character to main (you would
        -- have to log an alt). Show it here with a "Set as main" when it is an
        -- alt. Labelled "(you)" when it is your own character; for an officer
        -- viewing someone else it is just their name and the officer path applies.
        if #linkedKeys > 1 then
            local selfIsMain = (altLinks[playerKey] == nil)
            local selfName = playerKey:match("^([^-]+)") or playerKey
            local selfLabel = _pFS(child)
            GuildOS:ApplyFont(selfLabel, 10)
            selfLabel:SetPoint("TOPLEFT", 12, yOff)
            selfLabel:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
            selfLabel:SetText(selfName
                .. (isSelfManage and ("  " .. L["(you)"]) or "")
                .. (selfIsMain and ("  " .. L["(main)"]) or ""))
            selfLabel:Show()
            if not selfIsMain then
                local setSelfMain = UI:CreateButton(child, L["Set as main"], 90, 18)
                setSelfMain:SetPoint("RIGHT", selfLabel, "LEFT", rightX - 12, 0)
                selfLabel:SetWidth(rightX - 12 - 8 - setSelfMain:GetWidth())
                selfLabel:SetJustifyH("LEFT")
                setSelfMain:SetScript("OnClick", function()
                    if GuildOS:IsOfficer() then GuildOS:SetMain(playerKey)
                    else GuildOS.AltAutoDetect:SetOwnMain(playerKey) end
                    PopulateDetail(frame, data)
                end)
            end
            yOff = yOff - 22
        end

        -- List currently linked chars (excluding self)
        for _, lk in ipairs(linkedKeys) do
            if lk ~= playerKey then
                local lkName = lk:match("^([^-]+)") or lk
                local lkIsMain = (altLinks[lk] == nil)
                local lkLabel = _pFS(child)
                GuildOS:ApplyFont(lkLabel, 10)
                lkLabel:SetPoint("TOPLEFT", 12, yOff)
                lkLabel:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
                lkLabel:SetText(lkName .. (lkIsMain and ("  " .. L["(main)"]) or ""))
                lkLabel:Show()

                -- Unlink button (placed below: rightmost, or left of "Set as main")
                local unlinkBtn = UI:CreateButton(child, L["Unlink"], 80, 18)
                local capturedKey = lk
                unlinkBtn:SetScript("OnClick", function()
                    -- If lk is the main, unlink playerKey from it; else unlink lk.
                    -- Officers apply directly; members route through the self-claim.
                    local function doUnlink(k)
                        if GuildOS:IsOfficer() then GuildOS:UnlinkAlt(k)
                        else GuildOS.AltAutoDetect:UnlinkOwnAlt(k) end
                    end
                    if lkIsMain then doUnlink(playerKey) else doUnlink(capturedKey) end
                    PopulateDetail(frame, data)
                end)

                -- "Set as main" on every listed char that is NOT the current
                -- main. Officers apply directly; members route through the
                -- self-claim (SetOwnMain is sender-bound, same as Unlink).
                local buttonsWidth = unlinkBtn:GetWidth()
                if not lkIsMain then
                    local setMainBtn = UI:CreateButton(child, L["Set as main"], 90, 18)
                    setMainBtn:SetPoint("RIGHT", lkLabel, "LEFT", rightX - 12, 0)
                    unlinkBtn:SetPoint("RIGHT", setMainBtn, "LEFT", -6, 0)
                    buttonsWidth = buttonsWidth + 6 + setMainBtn:GetWidth()
                    setMainBtn:SetScript("OnClick", function()
                        if GuildOS:IsOfficer() then GuildOS:SetMain(capturedKey)
                        else GuildOS.AltAutoDetect:SetOwnMain(capturedKey) end
                        PopulateDetail(frame, data)
                    end)
                else
                    unlinkBtn:SetPoint("RIGHT", lkLabel, "LEFT", rightX - 12, 0)
                end
                -- A long name is cut short of the buttons instead of running under them.
                lkLabel:SetWidth(rightX - 12 - 8 - buttonsWidth)
                lkLabel:SetJustifyH("LEFT")
                yOff = yOff - 22
            end
        end

        -- Input to add a new link
        local addLinkBox = CreateFrame("EditBox", nil, child, "BackdropTemplate")
        addLinkBox:SetSize(contentWidth - 110, 22)
        addLinkBox:SetPoint("TOPLEFT", 12, yOff - 6)
        addLinkBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(addLinkBox) })
        addLinkBox:SetBackdropColor(GuildOS.Colors.well.r, GuildOS.Colors.well.g, GuildOS.Colors.well.b, 1)
        addLinkBox:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.4)
        GuildOS:ApplyFont(addLinkBox, 10)
        addLinkBox:SetTextColor(C.white.r, C.white.g, C.white.b)
        addLinkBox:SetTextInsets(6, 6, 2, 2)
        addLinkBox:SetAutoFocus(false)
        addLinkBox:SetMaxLetters(60)
        addLinkBox:Show()

        local addLinkPlaceholder = addLinkBox:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(addLinkPlaceholder, 10)
        addLinkPlaceholder:SetPoint("LEFT", 6, 0)
        addLinkPlaceholder:SetTextColor(0.35, 0.35, 0.35)
        addLinkPlaceholder:SetText(L["Name of an alt to link to this member"])
        addLinkBox:SetScript("OnTextChanged", function(self)
            if self:GetText() ~= "" then addLinkPlaceholder:Hide() else addLinkPlaceholder:Show() end
        end)
        addLinkBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

        local addLinkBtn = UI:CreateButton(child, L["Link alt"], 90, 22)
        addLinkBtn:SetPoint("LEFT", addLinkBox, "RIGHT", 6, 0)
        addLinkBox:SetWidth(rightX - 12 - 6 - addLinkBtn:GetWidth())

        local doLink = function()
            local altName = strtrim(addLinkBox:GetText())
            if altName == "" then return end
            local realm = data.realm or GetRealmName()
            local altKey = GuildOS:GetPlayerKey(altName, realm)
            -- The alt joins the group's main. The viewed character may itself be an alt, and an
            -- alt cannot take alts (LinkAlt refuses), so link to its main instead.
            -- Officers apply directly; members route through the self-claim
            -- (applied locally + broadcast for an officer to replay).
            local mainKey = (GuildOS.db and GuildOS.db.altLinks or {})[playerKey] or playerKey
            local applied
            if GuildOS:IsOfficer() then
                applied = GuildOS:LinkAlt(altKey, mainKey)
            else
                GuildOS.AltAutoDetect:LinkOwnAlts(mainKey, { altKey })
                applied = true
            end
            if applied then
                addLinkBox:SetText("")
                addLinkBox:ClearFocus()
                PopulateDetail(frame, data)
            end
        end
        addLinkBtn:SetScript("OnClick", doLink)
        addLinkBox:SetScript("OnEnterPressed", doLink)

        yOff = yOff - 34
    end

    -- Update scroll child height and refresh the scroll range so the
    -- scrollbar clamps correctly when content is shorter than the frame.
    child:SetHeight(math.abs(yOff) + 20)
    child:GetParent():UpdateScrollChildRect()
    child:GetParent():SetVerticalScroll(math.min(scrollKeep, child:GetParent():GetVerticalScrollRange() or 0))
end

----------------------------------------------------------------------
-- Create a section header
----------------------------------------------------------------------
function CreateSectionHeader(parent, text, yOff, width)
    local bg = _pBG(parent)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetPoint("TOPLEFT", 0, yOff)
    bg:SetSize(width, 22)
    bg:SetVertexColor(C.headerBg.r, C.headerBg.g, C.headerBg.b, 0.6)
    bg:Show()

    local label = _pFS(parent)
    GuildOS:ApplyFont(label, 10)
    label:SetPoint("LEFT", bg, "LEFT", 10, 0)
    label:SetTextColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
    label:SetText(text)
    label:Show()

    local line = _pBG(parent)
    line:SetTexture("Interface\\Buttons\\WHITE8x8")
    line:SetPoint("TOPLEFT", 0, yOff - 22)
    -- A pooled texture (_pBG) comes back as a band or a row later: size it, never register it (#369).
    line:SetSize(width, GuildOS.UI:Px(line))
    line:SetVertexColor(C.accent.r, C.accent.g, C.accent.b, 0.4)
    line:Show()

    return yOff - 26
end

----------------------------------------------------------------------
-- Create a gear slot row (with enchant & gem display)
----------------------------------------------------------------------

-- The item's icon from its ID. The client knows an ID's icon without the item being cached, so the
-- placeholder only shows for an item the client cannot place at all.
local function itemIconFor(item)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if item.id and instant then
        local icon = select(5, instant(item.id))
        if icon then return icon end
    end
    return select(10, GuildOS.Compat.GetItemInfo(item.link or item.id or 0))
end

-- The equipment as a grid of icons: each item on hover, a red mark where its enchant is missing, and an
-- empty important slot in gold. Two rows of ten; returns the offset under it.
function CreateGearGrid(parent, gear, yOff, width)
    local CELL, STEP, PER_ROW = 34, 40, 10
    local col, row = 0, 0
    for _, slotInfo in ipairs(GuildOS.SlotIDs) do
        local slotId = slotInfo.id
        local item = gear[slotId]
        local x = 15 + col * STEP
        local y = yOff - 4 - row * STEP
        local bg = _pBG(parent)
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetPoint("TOPLEFT", x, y)
        bg:SetSize(CELL, CELL)
        if item and item.name and item.name ~= "" then
            bg:SetVertexColor(0.12, 0.12, 0.15, 1)
            local itemIcon = itemIconFor(item)
            local icon = (itemIcon and itemIcon ~= "") and itemIcon or "Interface\\Icons\\INV_Misc_QuestionMark"
            local iconFrame = UI:CreateIcon(parent, CELL - 6, icon)
            iconFrame:SetPoint("TOPLEFT", x + 3, y - 3)
            iconFrame:Show()
            UI:SetIconQuality(iconFrame, item.quality)
            CreateItemTooltipZone(parent, iconFrame, item.link or item.id)
            if GuildOS.GearAudit and GuildOS.GearAudit:NeedsEnchant(slotId, item) then
                local mark = _pFS(parent)
                GuildOS:ApplyFont(mark, 9)
                mark:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -2, 1)
                mark:SetTextColor(C.red.r, C.red.g, C.red.b)
                mark:SetText("!")
                mark:Show()
            end
        elseif IMPORTANT_EMPTY[slotId] then
            bg:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.35)
        else
            bg:SetVertexColor(0.1, 0.1, 0.12, 1)
        end
        bg:Show()
        col = col + 1
        if col >= PER_ROW then
            col = 0
            row = row + 1
        end
    end
    local rowsUsed = row + (col > 0 and 1 or 0)
    return yOff - 4 - rowsUsed * STEP - 4
end

function CreateGearRow(parent, slotId, item, yOff, width)
    local ROW_H = 26
    local subRowH = 14
    local slotName = GuildOS.SlotNames[slotId] or L["Slot "] .. slotId
    local hasExtra = false

    -- Slot label
    local slotLabel = _pFS(parent)
    GuildOS:ApplyFont(slotLabel, 9)
    slotLabel:SetPoint("TOPLEFT", 10, yOff - 4)
    slotLabel:SetWidth(65)
    slotLabel:SetJustifyH("RIGHT")
    slotLabel:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 0.6)
    slotLabel:SetText(slotName)
    slotLabel:Show()

    if item and item.name and item.name ~= "" then
        -- Resolve localized item name and icon from client cache
        local localName = GuildOS.Compat.GetItemInfo(item.id or 0)
        local itemIcon = itemIconFor(item)
        local displayName = (localName and localName ~= "") and localName or item.name
        local icon = (itemIcon and itemIcon ~= "") and itemIcon or ""

        -- Item icon
        if icon ~= "" then
            local iconFrame = UI:CreateIcon(parent, 18, icon)
            iconFrame:SetPoint("TOPLEFT", 80, yOff - 1)
            iconFrame:Show()
            UI:SetIconQuality(iconFrame, item.quality)
        end

        -- Item name (colored by quality)
        local qColor = GuildOS.QualityColors[item.quality] or GuildOS.QualityColors[1]
        local nameText = _pFS(parent)
        GuildOS:ApplyFont(nameText, 10)
        nameText:SetPoint("TOPLEFT", 106, yOff - 5)
        nameText:SetJustifyH("LEFT")
        nameText:SetWordWrap(false)
        nameText:SetWidth(width - 250)   -- room for the enchant on the same line
        nameText:SetTextColor(qColor.r, qColor.g, qColor.b)
        nameText:SetText(displayName)
        nameText:Show()

        -- Tooltip hover zone over gear row
        CreateItemTooltipZone(parent, nameText, item.link or item.id)

        -- Gem icons — inline after item name on the same row
        local gemAnchor = nameText
        if item.gems and #item.gems > 0 then
            for _, gem in ipairs(item.gems) do
                local _, _, _, _, _, _, _, _, _, gemIcon = GuildOS.Compat.GetItemInfo(gem.id or 0)
                if gemIcon and gemIcon ~= "" then
                    local gemFrame = UI:CreateIcon(parent, 12, gemIcon)
                    gemFrame:SetPoint("LEFT", gemAnchor, "RIGHT", 4, 0)
                    gemFrame:Show()
                    gemAnchor = gemFrame

                    -- Gem tooltip on hover
                    if gem.id then
                        gemFrame:EnableMouse(true)
                        gemFrame:SetScript("OnEnter", function(self)
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            GameTooltip:SetHyperlink("item:" .. gem.id)
                            GameTooltip:Show()
                        end)
                        gemFrame:SetScript("OnLeave", function()
                            GameTooltip:Hide()
                        end)
                    end
                end
            end
        end

        -- Item level
        local ilvlText = _pFS(parent)
        GuildOS:ApplyFont(ilvlText, 10)
        ilvlText:SetPoint("TOPRIGHT", -10, yOff - 5)
        ilvlText:SetText(GuildOS:FormatItemLevel(item.ilvl))
        ilvlText:Show()

        -- Enchant line — resolve name from DataCollector cache, same as local player
        local enchantY = yOff - ROW_H
        local enchantName = item.enchantId and item.enchantId > 0
            and GuildOS.DataCollector and GuildOS.DataCollector:GetEnchantName(item.enchantId)
        if enchantName then
            local enchText = _pFS(parent)
            GuildOS:ApplyFont(enchText, 9)
            enchText:SetPoint("TOPRIGHT", -40, yOff - 6)
            enchText:SetTextColor(0.0, 0.8, 0.0)
            enchText:SetText(enchantName)
            enchText:Show()
        elseif item.enchantId and item.enchantId > 0 then
            local enchText = _pFS(parent)
            GuildOS:ApplyFont(enchText, 9)
            enchText:SetPoint("TOPRIGHT", -40, yOff - 6)
            enchText:SetTextColor(0.0, 0.8, 0.0)
            enchText:SetText(L["Enchanted"])
            enchText:Show()
        elseif GuildOS.GearAudit and GuildOS.GearAudit:NeedsEnchant(slotId, item) then   -- ADR-0026, #177
            local warnText = _pFS(parent)
            GuildOS:ApplyFont(warnText, 9)
            warnText:SetPoint("TOPRIGHT", -40, yOff - 6)
            warnText:SetTextColor(C.red.r, C.red.g, C.red.b, 0.7)
            warnText:SetText(L["Not enchanted"])
            warnText:Show()
        end
    else
        -- Empty slot
        local emptyText = _pFS(parent)
        GuildOS:ApplyFont(emptyText, 10)
        emptyText:SetPoint("TOPLEFT", 82, yOff - 5)
        if IMPORTANT_EMPTY[slotId] then
            emptyText:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
        else
            emptyText:SetTextColor(0.3, 0.3, 0.3)
        end
        emptyText:SetText(L["- Empty -"])
        emptyText:Show()
    end

    local totalH = ROW_H + (hasExtra and subRowH or 0)

    -- Separator
    local sep = _pBG(parent)
    sep:SetTexture("Interface\\Buttons\\WHITE8x8")
    sep:SetPoint("TOPLEFT", 10, yOff - totalH)
    sep:SetSize(width - 20, GuildOS.UI:Px(sep))   -- pooled, like the line above: not registered
    sep:SetVertexColor(C.separator.r, C.separator.g, C.separator.b, 0.2)
    sep:Show()

    return yOff - totalH
end

----------------------------------------------------------------------
-- Create a profession row
----------------------------------------------------------------------
function CreateProfessionRow(parent, prof, yOff, width)
    local ROW_H = 30

    -- Profession name
    local nameColor = prof.isPrimary and C.gold or C.silver
    local nameText = _pFS(parent)
    GuildOS:ApplyFont(nameText, 11)
    nameText:SetPoint("TOPLEFT", 15, yOff - 3)
    nameText:SetTextColor(nameColor.r, nameColor.g, nameColor.b)
    nameText:SetText(L[prof.name])
    nameText:Show()

    -- Skill level text
    local skillText = _pFS(parent)
    GuildOS:ApplyFont(skillText, 10)
    skillText:SetPoint("TOPRIGHT", -10, yOff - 4)
    skillText:SetTextColor(C.white.r, C.white.g, C.white.b)
    -- A profession known from the guild roster only has no rank (issue #31).
    skillText:SetText(prof.rank and string.format("%d / %d", prof.rank, prof.maxRank or 0) or "")
    skillText:Show()

    -- Progress bar
    local progressBar = UI:CreateProgressBar(parent, width - 30, 6)
    progressBar:SetPoint("TOPLEFT", 15, yOff - 18)
    progressBar:SetProgress((prof.rank and (prof.maxRank or 0) > 0) and (prof.rank / prof.maxRank) or 0)
    progressBar:Show()

    return yOff - ROW_H
end

----------------------------------------------------------------------
-- Create an attunement row
----------------------------------------------------------------------
function CreateAttunementRow(parent, att, yOff, width)
    local ROW_H = 34

    -- Background with subtle color coding
    local rowBg = _pBG(parent)
    rowBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    rowBg:SetPoint("TOPLEFT", 5, yOff)
    rowBg:SetSize(width - 10, ROW_H - 2)
    if att.complete then
        rowBg:SetVertexColor(C.green.r * 0.1, C.green.g * 0.1, C.green.b * 0.1, 0.3)
    else
        rowBg:SetVertexColor(0.050, 0.050, 0.066, 0.3)
    end
    rowBg:Show()

    -- Tier badge
    local tierBadge = _pFS(parent)
    GuildOS:ApplyFont(tierBadge, 8)
    tierBadge:SetPoint("TOPLEFT", 10, yOff - 4)
    tierBadge:SetTextColor(C.accentDim.r, C.accentDim.g, C.accentDim.b)
    tierBadge:SetText("[" .. att.tier .. "]")
    tierBadge:Show()

    -- Raid name
    local nameText = _pFS(parent)
    GuildOS:ApplyFont(nameText, 11)
    nameText:SetPoint("LEFT", tierBadge, "RIGHT", 5, 0)
    nameText:Show()

    -- Status
    local statusText = _pFS(parent)
    GuildOS:ApplyFont(statusText, 10)
    statusText:SetPoint("TOPRIGHT", -10, yOff - 4)
    statusText:Show()

    if att.complete then
        nameText:SetTextColor(C.green.r, C.green.g, C.green.b)
        nameText:SetText(att.name)
        statusText:SetTextColor(C.green.r, C.green.g, C.green.b)
        if att.accountWide and att.sourceChar then
            local srcName = att.sourceChar:match("^([^-]+)") or att.sourceChar
            statusText:SetText(L["ATTUNED"] .. " |cff888888(" .. L["account: "] .. srcName .. ")|r")
        else
            statusText:SetText(L["ATTUNED"])
        end
    elseif att.progress and att.progress > 0 then
        nameText:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
        nameText:SetText(att.name)
        statusText:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
        statusText:SetText(string.format("%d/%d", att.questsDone or 0, att.questsTotal or 0))
    else
        nameText:SetTextColor(C.red.r, C.red.g, C.red.b, 0.7)
        nameText:SetText(att.name)
        statusText:SetTextColor(C.red.r, C.red.g, C.red.b, 0.7)
        statusText:SetText(L["NOT STARTED"])
    end

    -- Progress bar (only for in-progress attunements, not completed ones)
    if not att.complete and att.questsTotal and att.questsTotal > 0 then
        local progressBar = UI:CreateProgressBar(parent, width - 30, 5)
        progressBar:SetPoint("TOPLEFT", 10, yOff - 20)
        progressBar:SetProgress(att.progress or 0)
        progressBar:Show()
    end

    return yOff - ROW_H
end

----------------------------------------------------------------------
-- Talent Tree Viewer
-- A compact floating panel showing a member's talents tab by tab.
----------------------------------------------------------------------
local TV_SLOT_SIZE = 38   -- icon cell size (includes border/gap)
local TV_ICON_SIZE = 34   -- inner texture size
local TV_COLS      = 4
local TV_ROWS      = 9    -- max tier rows in TBC talent trees
local TV_W         = TV_COLS * TV_SLOT_SIZE + 22          -- 174
local TV_H         = 36 + 30 + 4 + TV_ROWS * TV_SLOT_SIZE + 10  -- 422

local function CreateTalentViewerFrame()
    local f = UI:CreatePanel(UIParent, "GuildOSTalentViewer")
    f:SetSize(TV_W, TV_H)
    f:SetPoint("CENTER", 350, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(30)
    f:Hide()
    UI:StylePopup(f, { noSheen = true, shadowSize = 16 })

    ----------------------------------------------------------------
    -- Title bar (draggable)
    ----------------------------------------------------------------
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetPoint("TOPLEFT")
    titleBar:SetPoint("TOPRIGHT")
    titleBar:SetHeight(36)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
    titleBar:SetScript("OnDragStop",  function() f:StopMovingOrSizing() end)

    local titleBg = titleBar:CreateTexture(nil, "ARTWORK")
    titleBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    titleBg:SetAllPoints()
    titleBg:SetVertexColor(C.headerBg.r, C.headerBg.g, C.headerBg.b, C.headerBg.a)

    local titleText = titleBar:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(titleText, 10)
    titleText:SetPoint("LEFT", 8, 0)
    titleText:SetPoint("RIGHT", -26, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    titleText:SetWordWrap(false)
    f.titleText = titleText

    local closeBtn = UI:CreateCloseButton(titleBar)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local titleLine = f:CreateTexture(nil, "OVERLAY")
    titleLine:SetTexture("Interface\\Buttons\\WHITE8x8")
    titleLine:SetPoint("TOPLEFT",  0, -36)
    titleLine:SetPoint("TOPRIGHT", 0, -36)
    GuildOS.UI:Hairline(titleLine, "Height")
    titleLine:SetVertexColor(C.accent.r, C.accent.g, C.accent.b, 0.8)

    ----------------------------------------------------------------
    -- Tree tab buttons (3 trees per class)
    ----------------------------------------------------------------
    local tabW = math.floor((TV_W - 8) / 3)
    local tabs = {}
    for i = 1, 3 do
        local tab = CreateFrame("Button", nil, f, "BackdropTemplate")
        tab:SetSize(tabW - 2, 28)  -- two lines of 10px text: name, then points
        tab:SetPoint("TOPLEFT", 4 + (i - 1) * tabW, -38)
        tab:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = GuildOS.UI:Edge(tab),
        })
        tab:SetBackdropColor(C.row2.r, C.row2.g, C.row2.b, 1)
        tab:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.5)

        local lbl = tab:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(lbl, 7)
        lbl:SetAllPoints()
        lbl:SetJustifyH("CENTER")
        lbl:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
        tab.label = lbl

        local capturedI = i
        tab:SetScript("OnClick", function()
            f.currentTab = capturedI
            f:RefreshGrid()
        end)
        tabs[i] = tab
    end
    f.tabs = tabs

    ----------------------------------------------------------------
    -- Icon slots — pre-created grid; repositioned on refresh
    ----------------------------------------------------------------
    local gridX = 11
    local gridY = -70  -- below title bar + tabs + gap
    local slots = {}
    for row = 1, TV_ROWS do
        slots[row] = {}
        for col = 1, TV_COLS do
            local slot = CreateFrame("Button", nil, f, "BackdropTemplate")
            slot:SetSize(TV_ICON_SIZE, TV_ICON_SIZE)
            slot:SetPoint(
                "TOPLEFT",
                gridX + (col - 1) * TV_SLOT_SIZE,
                gridY - (row - 1) * TV_SLOT_SIZE)
            slot:SetBackdrop({
                bgFile   = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = GuildOS.UI:Edge(slot),
            })
            slot:SetBackdropColor(0, 0, 0, 0.7)
            slot:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.4)

            local icon = slot:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT",     2, -2)
            icon:SetPoint("BOTTOMRIGHT", -2, 2)
            slot.icon = icon

            local rankText = slot:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(rankText, 7)
            rankText:SetPoint("BOTTOMRIGHT", -1, 2)
            slot.rankText = rankText

            -- The rank sits over icon art with no outline: a dark chip behind it
            -- keeps "5/5" readable. Shown only while there is a rank to read.
            local rankBg = slot:CreateTexture(nil, "ARTWORK", nil, 7)
            rankBg:SetTexture("Interface\\Buttons\\WHITE8x8")
            rankBg:SetPoint("TOPLEFT", rankText, "TOPLEFT", -1, 1)
            rankBg:SetPoint("BOTTOMRIGHT", rankText, "BOTTOMRIGHT", 1, -1)
            rankBg:SetVertexColor(C.well.r, C.well.g, C.well.b, 0.85)  -- dark enough over bright icon art
            rankBg:Hide()
            slot.rankBg = rankBg

            local dimOverlay = slot:CreateTexture(nil, "OVERLAY")
            dimOverlay:SetTexture("Interface\\Buttons\\WHITE8x8")
            dimOverlay:SetAllPoints()
            dimOverlay:SetVertexColor(0, 0, 0, 0.55)
            slot.dimOverlay = dimOverlay

            slot:SetScript("OnEnter", function(self)
                if not self.talentData then return end
                local td = self.talentData
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(td.name, 1, 1, 1)
                if td.currentRank > 0 then
                    GameTooltip:AddLine(
                        format(L["Rank %d / %d"], td.currentRank, td.maxRank),
                        0.9, 0.8, 0.1)
                else
                    GameTooltip:AddLine(
                        format(L["Not learned  (0/%d)"], td.maxRank),
                        0.5, 0.5, 0.5)
                end
                GameTooltip:Show()
            end)
            slot:SetScript("OnLeave", function() GameTooltip:Hide() end)

            slot:Hide()
            slots[row][col] = slot
        end
    end
    f.slots = slots

    ----------------------------------------------------------------
    -- RefreshGrid: fill the grid from the current tab's talent data
    ----------------------------------------------------------------
    function f:RefreshGrid()
        local tab  = self.currentTab or 1
        local spec = self.spec
        if not spec then return end

        -- Tab button styles
        local cr, cg, cb = GuildOS:GetClassColor(self.classToken)
        for i, tabBtn in ipairs(self.tabs) do
            local pts  = (spec.points and spec.points[i]) or 0
            local name = (spec.names  and spec.names[i])  or (L["Tree "] .. i)
            name = GuildOS:Utf8Head(name, 8)
            tabBtn.label:SetText(name .. "\n" .. pts)
            if i == tab then
                tabBtn:SetBackdropColor(cr * 0.35, cg * 0.35, cb * 0.35, 1)
                tabBtn.label:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
            else
                tabBtn:SetBackdropColor(C.row2.r, C.row2.g, C.row2.b, 1)
                tabBtn.label:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
            end
        end

        -- Clear all slots
        for row = 1, TV_ROWS do
            for col = 1, TV_COLS do
                local slot = self.slots[row][col]
                slot.talentData = nil
                slot.icon:SetTexture("")
                slot.rankText:SetText("")
                slot.rankBg:Hide()
                slot.dimOverlay:Show()
                slot:Hide()
            end
        end

        -- Populate talents for the active tab
        local tabTalents = spec.talents and spec.talents[tab]
        if not tabTalents then return end

        for _, td in ipairs(tabTalents) do
            local row = tonumber(td.tier)   or 0
            local col = tonumber(td.column) or 0
            if row >= 1 and row <= TV_ROWS and col >= 1 and col <= TV_COLS then
                local slot = self.slots[row][col]
                slot.talentData = td
                slot.icon:SetTexture(
                    (td.icon and td.icon ~= "") and td.icon
                    or "Interface\\Icons\\INV_Misc_QuestionMark")
                if td.currentRank > 0 then
                    slot.icon:SetDesaturated(false)
                    slot.icon:SetAlpha(1.0)
                    slot.dimOverlay:Hide()
                    slot:SetBackdropBorderColor(cr * 0.8, cg * 0.8, cb * 0.8, 0.9)
                    if td.currentRank >= td.maxRank then
                        slot.rankText:SetTextColor(0.2, 1.0, 0.2)
                    else
                        slot.rankText:SetTextColor(1.0, 0.85, 0.0)
                    end
                    slot.rankText:SetText(td.currentRank .. "/" .. td.maxRank)
                    slot.rankBg:Show()
                else
                    slot.icon:SetDesaturated(true)
                    slot.icon:SetAlpha(0.4)
                    slot.dimOverlay:Show()
                    slot:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.3)
                    slot.rankText:SetTextColor(0.35, 0.35, 0.35)
                    slot.rankText:SetText("0/" .. td.maxRank)
                    slot.rankBg:Show()
                end
                slot:Show()
            end
        end
    end

    table.insert(UISpecialFrames, "GuildOSTalentViewer")
    return f
end

----------------------------------------------------------------------
-- GuildOS:ShowTalentViewer(spec, playerName, classToken)
-- Opens the talent tree viewer for the given spec record.
----------------------------------------------------------------------
function GuildOS:ShowTalentViewer(spec, playerName, classToken)
    if not spec or not spec.talents then
        GuildOS:Print(L["|cffFF4444No talent data available for this player.|r"])
        return
    end

    if not self.TalentViewerFrame then
        self.TalentViewerFrame = CreateTalentViewerFrame()
    end
    local f = self.TalentViewerFrame
    f.spec       = spec
    f.classToken = classToken

    local shortName = (playerName or "?"):match("^([^-]+)") or playerName
    local specName  = spec.tree or L["Unknown"]
    f.titleText:SetText(shortName .. "  —  " .. specName)

    f.currentTab = spec.treeIndex or 1
    f:RefreshGrid()
    f:Show()
    f:Raise()
end

----------------------------------------------------------------------
-- The art version (OutlawOS look): one wide card. The header with the portrait, the chips and the officer
-- buttons; the Outlaw record, the trial and the officer notes on the left; the gear around the class
-- crest, spec and stats, professions and attunements, and the raid numbers on the right; the alts along the
-- bottom. "View Full Gear List" and "View" open the full card above (ShowMemberDetailClassic).
----------------------------------------------------------------------
local classicShow = GuildOS.ShowMemberDetail
GuildOS.ShowMemberDetailClassic = classicShow

local MD = {}
GuildOS.MemberDetailModel = MD   -- /eko model reads why a card has no model
local function artOn() return GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.SetSerif and true or false end

local function buildArtDetail()
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 }, RED = { 1, 0.42, 0.29 } }
    local W, Hh = 1120, 1000
    local f = CreateFrame("Frame", "OutlawOSMemberCard", UIParent)
    f:SetSize(W, Hh); f:SetPoint("CENTER", 0, 0); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true); f:SetClampedToScreen(true)
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.04, 0.07, 0.98); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
    local fr = Art.Ornate(f, 30); fr:SetAllPoints(); fr:SetFrameLevel(f:GetFrameLevel())
    table.insert(UISpecialFrames, "OutlawOSMemberCard")
    f:Hide()

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function btn(par, w, h, face, label, size, icon)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, size or 16, K.CREAM, nil, "CENTER")
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(h - 14, h - 14); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.icon:SetPoint("LEFT", 12, 0); b.label:SetPoint("LEFT", b.icon, "RIGHT", 8, 0); b.label:SetJustifyH("LEFT")
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label or "")
        return b
    end
    local function card(title, icon)
        local c = Art.Ornate(f, 22)
        if icon then
            c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetTexture(icon); c.ic:SetSize(30, 30); c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); c.ic:SetPoint("TOPLEFT", 16, -12)
        end
        c.title = T(c, 21, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", icon and 54 or 18, -16); c.title:SetText(title)
        c.rule = c:CreateTexture(nil, "ARTWORK"); c.rule:SetColorTexture(0.75, 0.58, 0.32, 0.35); c.rule:SetHeight(1)
        c.rule:SetPoint("TOPLEFT", 14, -48); c.rule:SetPoint("TOPRIGHT", -14, -48)
        return c
    end
    local function iconBox(par, size)
        local b = CreateFrame("Frame", nil, par); b:SetSize(size, size)
        b.edge = b:CreateTexture(nil, "BACKGROUND"); b.edge:SetAllPoints(); b.edge:SetColorTexture(0.75, 0.58, 0.32, 0.8)
        b.t = b:CreateTexture(nil, "ARTWORK"); b.t:SetPoint("TOPLEFT", 2, -2); b.t:SetPoint("BOTTOMRIGHT", -2, 2); b.t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if self.link then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink, GameTooltip, type(self.link) == "number" and ("item:" .. self.link) or self.link); GameTooltip:Show()
            elseif self.tipText then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(self.tipText, 1, 1, 1, true); GameTooltip:Show() end
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    local function stat(par, icon, label)
        local s = CreateFrame("Frame", nil, par); s:SetSize(230, 52)
        s.ic = s:CreateTexture(nil, "ARTWORK"); s.ic:SetTexture(icon); s.ic:SetSize(40, 40); s.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); s.ic:SetPoint("LEFT", 0, 0)
        s.l = T(s, 17, K.HEAD); s.l:SetPoint("TOPLEFT", s.ic, "TOPRIGHT", 12, 2); s.l:SetText(label)
        s.v = T(s, 16, K.CREAM); s.v:SetPoint("TOPLEFT", s.l, "BOTTOMLEFT", 0, -3); s.v:SetWordWrap(true); s.v:SetWidth(170); s.v:SetJustifyV("TOP")
        return s
    end

    ------------------------------------------------------------ header
    f.portrait = iconBox(f, 112); f.portrait:SetPoint("TOPLEFT", 26, -24)
    f.name = T(f, 38, K.HEAD, "serifBold"); f.name:SetPoint("TOPLEFT", f.portrait, "TOPRIGHT", 22, -2)
    f.sub = T(f, 20, K.GOLD); f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -6)
    f.where = T(f, 16, K.CREAM); f.where:SetPoint("BOTTOMLEFT", f.name, "BOTTOMRIGHT", 24, 6)
    -- Marks styles (UI/MarksFX.lua): frame, banner, name colour and glow, title
    if GuildOS.MarksFX then
        local okfx, set = pcall(GuildOS.MarksFX.New, f, f.portrait, 112, 112, { fs = function(size, col) return T(f, size, col) end })
        if okfx then f.fx = set end
    end
    f.chips = {}
    for i = 1, 6 do
        local c = CreateFrame("Frame", nil, f); c:SetSize(200, 42)
        c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetSize(30, 30); c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); c.ic:SetPoint("LEFT", 0, 0)
        c.a = T(c, 16, K.HEAD); c.a:SetPoint("TOPLEFT", c.ic, "TOPRIGHT", 8, 0)
        c.b = T(c, 13, K.IVORY); c.b:SetPoint("TOPLEFT", c.a, "BOTTOMLEFT", 0, -2)
        if i > 1 then c.sep = f:CreateTexture(nil, "ARTWORK"); c.sep:SetColorTexture(0.75, 0.58, 0.32, 0.4); c.sep:SetSize(1, 36); c.sep:SetPoint("RIGHT", c, "LEFT", -10, 0) end
        f.chips[i] = c
    end
    f.close = btn(f, 40, 40, "ld_btn_dark", "\195\151", 22); f.close:SetPoint("TOPRIGHT", -14, -14)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.actions = {
        btn(f, 124, 36, "ld_btn_dark", L["Whisper"], 15, "Interface\\Icons\\INV_Letter_15"),
        btn(f, 124, 36, "ld_btn_dark", L["Invite"], 15, "Interface\\Icons\\INV_Misc_GroupNeedMore"),
        btn(f, 124, 36, "ld_btn_dark", L["Promote"], 15, "Interface\\Icons\\INV_Crown_01"),
        btn(f, 124, 36, "ld_btn_dark", L["Note"], 15, "Interface\\Icons\\INV_Feather_05"),
    }
    f.actions[2]:SetPoint("TOPRIGHT", -20, -64); f.actions[1]:SetPoint("RIGHT", f.actions[2], "LEFT", -8, 0)
    f.actions[4]:SetPoint("TOPLEFT", f.actions[2], "BOTTOMLEFT", 0, -8); f.actions[3]:SetPoint("RIGHT", f.actions[4], "LEFT", -8, 0)

    ------------------------------------------------------------ cards
    f.rec = card(L["Outlaw Record"], "Interface\\Icons\\INV_Misc_Note_02")
    f.recStats = {
        stat(f.rec, "Interface\\Icons\\INV_Misc_PocketWatch_01", L["Joined"]), stat(f.rec, "Interface\\Icons\\INV_Misc_Book_09", L["Levels Gained"]),
        stat(f.rec, "Interface\\Icons\\INV_Sword_04", L["Dungeon Clears"]), stat(f.rec, "Interface\\Icons\\INV_Misc_Coin_02", L["Bounty Clears"]),
        stat(f.rec, "Interface\\Icons\\INV_Misc_Spyglass_02", L["LotW Finds"]), stat(f.rec, "Interface\\Icons\\INV_Misc_Eye_01", L["Last Seen"]),
    }
    -- Showcase: the keepsakes this member pinned (Modules/Keepsakes.lua), on pedestals in a card of its own.
    -- MD.layout puts it under the Outlaw Record, or beside the alts when a trial takes that room.
    local KMED = "Interface\\AddOns\\OutlawOS\\Media\\"
    f.showC = card("Showcase", KMED .. "ks_chest")
    f.show = f.showC
    f.show.slots = {}
    for i = 1, ((GuildOS.Keepsakes and GuildOS.Keepsakes.ROW_PINS) or 3) do
        local b = CreateFrame("Button", nil, f.showC)
        b.base = b:CreateTexture(nil, "BACKGROUND"); b.base:SetTexture(KMED .. "ks_base"); b.base:SetPoint("BOTTOMLEFT"); b.base:SetPoint("BOTTOMRIGHT")
        b.glow = b:CreateTexture(nil, "BORDER"); b.glow:SetTexture(KMED .. "ks_glow"); b.glow:SetBlendMode("ADD")
        b.t = b:CreateTexture(nil, "ARTWORK")
        b.edge = b:CreateTexture(nil, "OVERLAY"); b.edge:SetTexture(KMED .. "ks_frame")
        b.empty = b:CreateTexture(nil, "ARTWORK"); b.empty:SetTexture(KMED .. "ks_pedestal"); b.empty:SetAllPoints(); b.empty:SetDesaturated(true); b.empty:SetAlpha(0.35)
        b:SetScript("OnEnter", function(self)
            local KS = GuildOS.Keepsakes
            if not (KS and self.id) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:ClearLines()
            KS:FillTooltip(GameTooltip, self.id, self.rec, self.owner)
            GameTooltip:AddLine("Shift-click to link in chat", 0.25, 1, 0.25)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) local KS = GuildOS.Keepsakes; if KS and self.id and IsShiftKeyDown() then KS:InsertLink(self.id, self.rec) end end)
        f.show.slots[i] = b
    end
    -- "Size" a pedestal: s is its width; the keepsake sits on the base
    function f.show.SizeSlot(b, s)
        b:SetSize(s, math.floor(s * 1.05))
        b.base:SetHeight(math.floor(s * 0.28))
        local ic = math.floor(s * 0.56)
        b.t:ClearAllPoints(); b.t:SetSize(ic, ic); b.t:SetPoint("BOTTOM", 0, math.floor(s * 0.24))
        b.edge:ClearAllPoints(); b.edge:SetPoint("TOPLEFT", b.t, "TOPLEFT", -4, 4); b.edge:SetPoint("BOTTOMRIGHT", b.t, "BOTTOMRIGHT", 4, -4)
        b.glow:ClearAllPoints(); b.glow:SetSize(ic * 1.8, ic * 1.8); b.glow:SetPoint("CENTER", b.t, "CENTER")
    end
    f.show.none = T(f.showC, 14, K.SOFT, "italic", "CENTER")
    f.show.label = T(f.showC, 14, K.GOLD, "italic"); f.show.label:SetPoint("TOPRIGHT", -18, -20)
    -- the count opens the member's whole Keepsakes Collection
    f.show.open = CreateFrame("Button", nil, f.showC); f.show.open:SetAllPoints(f.show.label)
    f.show.open:SetScript("OnClick", function() local KS = GuildOS.Keepsakes; if KS and KS.OpenFor and f.show.who then KS:OpenFor(f.show.who) end end)
    f.show.open:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Keepsakes Collection", 1, 0.82, 0.2)
        GameTooltip:AddLine("Click to see every keepsake this Outlaw has.", 1, 1, 1, true); GameTooltip:Show()
    end)
    f.show.open:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.trial = card(L["Trial Status"], "Interface\\Icons\\INV_Misc_Note_06")
    f.banner = CreateFrame("Frame", nil, f.trial); f.banner:SetSize(300, 54)
    f.bannerBg = f.banner:CreateTexture(nil, "BACKGROUND"); f.bannerBg:SetAllPoints()
    f.bannerT = T(f.banner, 30, K.CREAM, "serifBold", "CENTER"); f.bannerT:SetPoint("CENTER")
    f.bannerSub = T(f.trial, 18, K.HEAD, nil, "CENTER")
    f.trialDay = T(f.trial, 18, K.CREAM, nil, "CENTER")
    f.barBg = f.trial:CreateTexture(nil, "BORDER"); f.barBg:SetColorTexture(0.02, 0.05, 0.08, 1); f.barBg:SetHeight(16)
    f.barFill = f.trial:CreateTexture(nil, "ARTWORK"); f.barFill:SetColorTexture(0.22, 0.60, 0.25, 1); f.barFill:SetHeight(12)
    f.trialIlvl = T(f.trial, 17, K.CREAM, nil, "CENTER")
    f.notes = card(L["Officer Notes"], "Interface\\Icons\\INV_Feather_05")
    f.notesT = T(f.notes, 16, K.CREAM); f.notesT:SetWordWrap(true); f.notesT:SetJustifyV("TOP"); f.notesT:SetSpacing(5)

    f.gear = card(L["Gear"], "Interface\\Icons\\INV_Helmet_08")
    f.ilvl = T(f.gear, 20, K.CREAM); f.ilvl:SetPoint("TOPRIGHT", -20, -16)
    f.figure = f.gear:CreateTexture(nil, "ARTWORK"); f.figure:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\emblem"); f.figure:SetAlpha(0.9)
    f.figClass = f.gear:CreateTexture(nil, "ARTWORK", nil, 2); f.figClass:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
    f.slots = {}
    for i = 1, 19 do f.slots[i] = iconBox(f.gear, 44) end
    -- The character's model, behind the slot icons: live for you and for anyone you are targeting, otherwise
    -- dressed in the gear we have saved for them. Hidden (and the emblem kept) when none of that works.
    do
        local ok, m = pcall(CreateFrame, "DressUpModel", nil, f.gear)
        if not ok or not m then ok, m = pcall(CreateFrame, "PlayerModel", nil, f.gear) end
        if ok and m then
            m:SetFrameLevel(f.gear:GetFrameLevel())   -- under the slot icons, which are one level above the card
            m:EnableMouse(true)
            m.facing = 0.35
            m:SetScript("OnMouseDown", function(self) self.spinFrom = GetCursorPosition(); self.spinStart = self.facing end)
            m:SetScript("OnMouseUp", function(self) self.spinFrom = nil end)
            m:SetScript("OnUpdate", function(self)
                if self.spinFrom then
                    self.facing = (self.spinStart or 0) + (GetCursorPosition() - self.spinFrom) / 80
                    pcall(self.SetFacing, self, self.facing)
                end
            end)
            m.cam = 1.7   -- camera distance: the whole figure in the frame; the mouse wheel changes it
            m.fit = function(self)
                pcall(self.SetPortraitZoom, self, 0)
                pcall(self.SetCamDistanceScale, self, self.cam)
                pcall(self.SetPosition, self, 0, 0, 0)
                pcall(self.SetFacing, self, self.facing or 0.35)
            end
            m:EnableMouseWheel(true)
            m:SetScript("OnMouseWheel", function(self, delta)
                self.cam = math.max(0.8, math.min(3, (self.cam or 1.7) - delta * 0.15))
                self:fit()
            end)
            m:Hide()
            f.model = m
        end
    end
    f.fullGear = btn(f.gear, 240, 38, "ld_btn_dark", L["View Full Gear List"], 16)
    f.spec = card(L["Spec & Stats"], "Interface\\Icons\\Ability_Marksmanship")
    f.specName = T(f.spec, 22, K.CREAM, "serifBold"); f.specPts = T(f.spec, 22, K.CREAM, "serifBold", "RIGHT")
    f.specBg = f.spec:CreateTexture(nil, "BORDER"); f.specBg:SetColorTexture(0.02, 0.05, 0.08, 1); f.specBg:SetHeight(14)
    f.specFill = {}
    for i = 1, 3 do f.specFill[i] = f.spec:CreateTexture(nil, "ARTWORK"); f.specFill[i]:SetHeight(10) end
    f.specHit = CreateFrame("Button", nil, f.spec)
    f.stats = {}
    local STAT_IC = { HP = "Interface\\Icons\\INV_Potion_54", MP = "Interface\\Icons\\INV_Potion_76", STR = "Interface\\Icons\\Spell_Nature_Strength",
        AGI = "Interface\\Icons\\Ability_Rogue_Sprint", STA = "Interface\\Icons\\Spell_Holy_WordFortitude", INT = "Interface\\Icons\\Spell_Holy_MagicalSentry",
        SPI = "Interface\\Icons\\Spell_Holy_DivineSpirit" }
    for i = 1, 8 do
        local s = CreateFrame("Frame", nil, f.spec); s:SetSize(120, 40)
        s.ic = s:CreateTexture(nil, "ARTWORK"); s.ic:SetSize(32, 32); s.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); s.ic:SetPoint("LEFT")
        s.l = T(s, 15, K.HEAD); s.l:SetPoint("TOPLEFT", s.ic, "TOPRIGHT", 8, 2)
        s.v = T(s, 16, K.CREAM); s.v:SetPoint("TOPLEFT", s.l, "BOTTOMLEFT", 0, -1)
        f.stats[i] = s
    end
    f.prof = card(L["Professions & Attunements"], "Interface\\Icons\\Trade_BlackSmithing")
    f.profRows, f.attIcons = {}, {}
    for i = 1, 3 do
        local r = CreateFrame("Frame", nil, f.prof); r:SetSize(200, 40)
        r.ic = iconBox(r, 36); r.ic:SetPoint("LEFT")
        r.n = T(r, 15, K.CREAM); r.n:SetPoint("TOPLEFT", r.ic, "TOPRIGHT", 8, 0)
        r.v = T(r, 14, K.IVORY); r.v:SetPoint("TOPLEFT", r.n, "BOTTOMLEFT", 0, -2)
        f.profRows[i] = r
    end
    f.attL = T(f.prof, 15, K.HEAD)
    for i = 1, 6 do f.attIcons[i] = iconBox(f.prof, 36) end
    f.profNone = T(f.prof, 15, K.SOFT)
    f.raid = card(L["Raid"], "Interface\\Icons\\INV_Misc_Head_Dragon_01")
    f.raidView = btn(f.raid, 90, 32, "ld_btn_dark", L["View"] .. "  \226\128\186", 15); f.raidView:SetPoint("TOPRIGHT", -16, -12)
    f.coreBtn = btn(f.raid, 150, 32, "ld_btn_dark", "Add to core", 15); f.coreBtn:SetPoint("RIGHT", f.raidView, "LEFT", -8, 0)
    f.raidStats = { stat(f.raid, "Interface\\Icons\\INV_Misc_GroupLooking", L["Attendance"]),
        stat(f.raid, "Interface\\Icons\\INV_Misc_Note_01", L["Wishlist"]), stat(f.raid, "Interface\\Icons\\INV_Box_02", L["Loot Won"]),
        stat(f.raid, "Interface\\Icons\\INV_Banner_02", L["Core"]) }
    -- four stats share the card, so they are a little smaller than the others
    for _, st in ipairs(f.raidStats) do
        st.ic:SetSize(30, 30)
        st.l:ClearAllPoints(); st.l:SetPoint("TOPLEFT", st.ic, "TOPRIGHT", 8, 2)
        Art.RefFont(st.l, 14); Art.RefFont(st.v, 14)
    end
    f.alts = card(L["Alts & Linked Characters"], "Interface\\Icons\\INV_Misc_Ribbon_01")
    f.altIcons = {}
    for i = 1, 12 do
        local b = iconBox(f.alts, 64)
        b.lv = T(b, 13, K.CREAM, nil, "RIGHT"); b.lv:SetPoint("BOTTOMRIGHT", -3, 3)
        b:SetScript("OnMouseUp", function(self)
            if self.altName then
                local rec = GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(self.altName)
                if rec then GuildOS:ShowMemberDetail(rec) end
            end
        end)
        f.altIcons[i] = b
    end
    f.altNone = T(f.alts, 15, K.SOFT)
    f.altManage = btn(f.alts, 90, 30, "ld_btn_dark", L["Manage"], 14); f.altManage:SetPoint("TOPRIGHT", -16, -12)
    f.altLink = btn(f.alts, 110, 30, "ld_btn_dark", "+  " .. L["Link Alt"], 14); f.altLink:SetPoint("RIGHT", f.altManage, "LEFT", -8, 0)

    ------------------------------------------------------------ layout (fixed: the card is one size)
    local PAD, G = 20, 12
    local top = 166
    local colW = math.floor((W - 2 * PAD - G) * 0.49)
    local rW = W - 2 * PAD - G - colW
    local altH = 118
    local bodyH = Hh - top - altH - G - 22   -- the left column's, above the alts
    local rightH = Hh - top - 20               -- the right column runs to the bottom
    function MD.layout(hasTrial, isOfficer)
        local y = top
        local recH = 268
        f.rec:ClearAllPoints(); f.rec:SetPoint("TOPLEFT", PAD, -y); f.rec:SetSize(colW, recH)
        for i, s in ipairs(f.recStats) do
            local c, r = (i - 1) % 2, math.floor((i - 1) / 2)
            s:ClearAllPoints(); s:SetPoint("TOPLEFT", f.rec, "TOPLEFT", 22 + c * math.floor((colW - 30) / 2), -62 - r * 68)
            s:SetWidth(math.floor((colW - 40) / 2)); s.v:SetWidth(math.floor((colW - 40) / 2) - 52)
        end
        y = y + recH + G
        f.trial:SetShown(hasTrial)
        if hasTrial then
            local tH = 230
            f.trial:ClearAllPoints(); f.trial:SetPoint("TOPLEFT", PAD, -y); f.trial:SetSize(colW, tH)
            f.banner:ClearAllPoints(); f.banner:SetPoint("TOP", f.trial, "TOP", 0, -58)
            f.bannerSub:ClearAllPoints(); f.bannerSub:SetPoint("TOP", f.banner, "BOTTOM", 0, -4)
            f.trialDay:ClearAllPoints(); f.trialDay:SetPoint("TOP", f.trial, "TOP", 0, -150)
            f.barBg:ClearAllPoints(); f.barBg:SetPoint("TOPLEFT", 26, -178); f.barBg:SetPoint("TOPRIGHT", -26, -178)
            f.trialIlvl:ClearAllPoints(); f.trialIlvl:SetPoint("TOP", f.trial, "TOP", 0, -202)
            y = y + tH + G
        end
        -- Showcase: a full card under the record when there is room, else beside the alts
        local split = hasTrial
        local function pedestals(cw, ch, ps)
            local n = #f.show.slots
            ps = math.min(ps, math.floor((cw - (n + 1) * 6) / n))
            local gap = math.floor((cw - n * ps) / (n + 1))
            for i, sl in ipairs(f.show.slots) do
                f.show.SizeSlot(sl, ps)
                sl:ClearAllPoints(); sl:SetPoint("BOTTOMLEFT", f.showC, "BOTTOMLEFT", gap + (i - 1) * (ps + gap), 14)
            end
            f.show.none:ClearAllPoints(); f.show.none:SetPoint("BOTTOM", f.showC, "BOTTOM", 0, 14 + math.floor(ps * 0.45)); f.show.none:SetWidth(cw - 40)
        end
        if not split then
            local sH = 172
            f.showC:ClearAllPoints(); f.showC:SetPoint("TOPLEFT", PAD, -y); f.showC:SetSize(colW, sH)
            pedestals(colW, sH, 100)
            y = y + sH + G
        end
        f.notes:SetShown(isOfficer)
        f.notes:ClearAllPoints(); f.notes:SetPoint("TOPLEFT", PAD, -y); f.notes:SetSize(colW, math.max(110, top + bodyH - y))
        f.notesT:ClearAllPoints(); f.notesT:SetPoint("TOPLEFT", 22, -62); f.notesT:SetWidth(colW - 44)
        -- right column
        local rx = PAD + colW + G
        local gH, sH, pH = 330, 214, 104
        local rH = rightH - gH - sH - pH - 3 * G
        f.gear:ClearAllPoints(); f.gear:SetPoint("TOPLEFT", rx, -top); f.gear:SetSize(rW, gH)
        for i = 1, 8 do f.slots[i]:ClearAllPoints(); f.slots[i]:SetPoint("TOPLEFT", f.gear, "TOPLEFT", 20, -58 - (i - 1) * 32); f.slots[i]:SetSize(30, 30) end
        for i = 9, 16 do f.slots[i]:ClearAllPoints(); f.slots[i]:SetPoint("TOPRIGHT", f.gear, "TOPRIGHT", -20, -58 - (i - 9) * 32); f.slots[i]:SetSize(30, 30) end
        for i = 17, 19 do f.slots[i]:ClearAllPoints(); f.slots[i]:SetPoint("BOTTOM", f.gear, "BOTTOM", (i - 18) * 50, 16); f.slots[i]:SetSize(42, 42) end
        f.figure:ClearAllPoints(); f.figure:SetPoint("CENTER", f.gear, "CENTER", 0, 26); f.figure:SetSize(170, 170)
        f.figClass:ClearAllPoints(); f.figClass:SetPoint("CENTER", f.figure, "CENTER", 0, -6); f.figClass:SetSize(70, 70)
        if f.model then
            f.model:ClearAllPoints()
            f.model:SetPoint("TOPLEFT", f.gear, "TOPLEFT", 54, -40)
            f.model:SetPoint("BOTTOMRIGHT", f.gear, "BOTTOMRIGHT", -54, 62)
        end
        f.fullGear:Hide()   -- the button is gone: the weapon icons sit where it was
        f.spec:ClearAllPoints(); f.spec:SetPoint("TOPLEFT", f.gear, "BOTTOMLEFT", 0, -G); f.spec:SetSize(rW, sH)
        f.specName:ClearAllPoints(); f.specName:SetPoint("TOPLEFT", 22, -60)
        f.specPts:ClearAllPoints(); f.specPts:SetPoint("TOPRIGHT", -22, -60)
        f.specBg:ClearAllPoints(); f.specBg:SetPoint("TOPLEFT", 22, -92); f.specBg:SetPoint("TOPRIGHT", -22, -92)
        f.specHit:ClearAllPoints(); f.specHit:SetPoint("TOPLEFT", f.specName, "TOPLEFT", 0, 4); f.specHit:SetPoint("BOTTOMRIGHT", f.specBg, "BOTTOMRIGHT", 0, -2)
        local sw = math.floor((rW - 40) / 4)
        for i, s in ipairs(f.stats) do
            local c, r = (i - 1) % 4, math.floor((i - 1) / 4)
            s:ClearAllPoints(); s:SetPoint("TOPLEFT", f.spec, "TOPLEFT", 22 + c * sw, -116 - r * 46)
        end
        f.prof:ClearAllPoints(); f.prof:SetPoint("TOPLEFT", f.spec, "BOTTOMLEFT", 0, -G); f.prof:SetSize(rW, pH)
        for i, r in ipairs(f.profRows) do r:ClearAllPoints(); r:SetPoint("TOPLEFT", f.prof, "TOPLEFT", 20 + (i - 1) * 170, -56) end
        f.raid:ClearAllPoints(); f.raid:SetPoint("TOPLEFT", f.prof, "BOTTOMLEFT", 0, -G); f.raid:SetSize(rW, math.max(96, rH))
        local tw = math.floor((rW - 40) / 4)
        for i, s in ipairs(f.raidStats) do s:ClearAllPoints(); s:SetPoint("TOPLEFT", f.raid, "TOPLEFT", 20 + (i - 1) * tw, -56); s.v:SetWidth(tw - 44) end
        local altW = split and math.floor((colW - G) / 2) or colW
        f.alts:ClearAllPoints(); f.alts:SetPoint("BOTTOMLEFT", PAD, 18); f.alts:SetSize(altW, altH)
        -- side by side the two cards are narrow: short titles and buttons, so nothing runs into anything
        f.alts.title:SetText(split and "Alts" or L["Alts & Linked Characters"])
        f.altLink:SetWidth(split and 34 or 110); f.altLink.label:SetText(split and "+" or ("+  " .. L["Link Alt"]))
        f.altManage:SetWidth(split and 78 or 90)
        f.show.compact = split
        if split then
            local sw2 = colW - altW - G
            f.showC:ClearAllPoints(); f.showC:SetPoint("BOTTOMLEFT", PAD + altW + G, 18); f.showC:SetSize(sw2, altH)
            pedestals(sw2, altH, 50)
        end
        for i, b in ipairs(f.altIcons) do
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", f.alts, "TOPLEFT", 20 + (i - 1) * 62, -54); b:SetSize(52, 52)
            b:SetShown(b:IsShown() and 20 + i * 62 <= altW)
        end
        f.altNone:ClearAllPoints(); f.altNone:SetPoint("TOPLEFT", 22, -64)
    end
    MD.f = f
    return f
end

local SLOT_ORDER = { 1, 2, 3, 15, 5, 4, 19, 9,   10, 6, 7, 8, 11, 12, 13, 14,   16, 17, 18 }
local SLOT_EMPTY = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [15] = "Chest", [5] = "Chest", [4] = "Shirt", [19] = "Tabard", [9] = "Wrists",
    [10] = "Hands", [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket",
    [16] = "MainHand", [17] = "SecondaryHand", [18] = "Ranged" }

-- The model file ID of each classic race, male then female, for clients whose model frame cannot take a race
-- (SetModel here wants a file ID, not a path).
-- The player-race display of each (male, female), which carries the skin, face and hair the bare model file lacks.
local CLASSIC_DISPLAY = {
    Human = { 49, 50 }, Orc = { 51, 52 }, Dwarf = { 53, 54 }, NightElf = { 55, 56 }, Scourge = { 57, 58 },
    Tauren = { 59, 60 }, Gnome = { 1563, 1564 }, Troll = { 1478, 1479 }, BloodElf = { 15476, 15475 }, Draenei = { 16125, 16126 },
}
-- Another race's model loaded by file draws white (it may be the transmog mannequin skin); set false to keep
-- the emblem for other races instead.
local BARE_MODELS = false
local CLASSIC_MODEL = {
    Human = { 1011653, 1000764 }, Orc = { 917116, 949470 }, Dwarf = { 878772, 950080 }, NightElf = { 974343, 997378 },
    Scourge = { 959310, 997939 }, Tauren = { 968705, 986648 }, Gnome = { 900914, 940356 }, Troll = { 1022938, 1018060 },
    BloodElf = { 1100258, 1100087 }, Draenei = { 1005887, 1022598 },
}

-- Another race on a model SCENE (an actor in a scene), which may skin what the plain model frame leaves white.
-- Returns true when the actor took the model; otherwise false and why.
-- Tried and left off: the scene draws another race white too (no skin loads on this client). Set true to see it.
local SCENE_MODELS = false
local function showSceneModel(f, token, sex, gear)
    local steps = {}
    local ok, err = pcall(function()
        if not f.scene then
            local sc = CreateFrame("ModelScene", nil, f.gear)
            sc:SetFrameLevel(f.gear:GetFrameLevel())
            sc:SetAllPoints(f.model)
            sc.dist, sc.yaw = 5.5, 0
            sc:EnableMouse(true)
            sc:SetScript("OnMouseDown", function(self) self.spinFrom = GetCursorPosition(); self.spinStart = self.yaw end)
            sc:SetScript("OnMouseUp", function(self) self.spinFrom = nil end)
            sc:SetScript("OnUpdate", function(self)
                if self.spinFrom and self.actor then
                    self.yaw = (self.spinStart or 0) + (GetCursorPosition() - self.spinFrom) / 80
                    pcall(self.actor.SetYaw, self.actor, self.yaw)
                end
            end)
            sc:EnableMouseWheel(true)
            sc:SetScript("OnMouseWheel", function(self, delta)
                self.dist = math.max(2.5, math.min(10, self.dist - delta * 0.5))
                if self.place then self:place() end
            end)
            sc.place = function(self)
                pcall(self.SetCameraPosition, self, self.dist, 0, 1.0)
                pcall(self.SetCameraOrientationByYawPitchRoll, self, math.pi, 0, 0)
            end
            f.scene = sc
        end
        local sc = f.scene
        sc:SetAllPoints(f.model)
        sc:Show()
        pcall(sc.SetCameraFieldOfView, sc, 0.7)
        pcall(sc.SetCameraNearClip, sc, 0.1)
        pcall(sc.SetCameraFarClip, sc, 100)
        pcall(sc.SetLightVisible, sc, true)
        pcall(sc.SetLightAmbientColor, sc, 0.9, 0.9, 0.9)
        pcall(sc.SetLightDiffuseColor, sc, 1, 1, 1)
        pcall(sc.SetLightDirection, sc, -1, 0, -0.5)
        sc:place()
        local actor = sc.actor or sc:CreateActor()
        sc.actor = actor
        actor:Show()
        pcall(actor.SetYaw, actor, sc.yaw or 0)
        if actor.ClearModel then actor:ClearModel() end
        local display = CLASSIC_DISPLAY[token][sex == 3 and 2 or 1]
        local loaded = false
        if actor.SetModelByCreatureDisplayID then
            loaded = pcall(actor.SetModelByCreatureDisplayID, actor, display, true)
            steps[#steps + 1] = "display " .. display .. (loaded and " ok" or " failed")
        end
        if not loaded and actor.SetModelByFileID then
            loaded = pcall(actor.SetModelByFileID, actor, CLASSIC_MODEL[token][sex == 3 and 2 or 1])
            steps[#steps + 1] = "file id " .. (loaded and "ok" or "failed")
        end
        if not loaded then error("the actor would not load a model") end
        if actor.SetUseTransmogSkin then pcall(actor.SetUseTransmogSkin, actor, false) end
        if actor.Undress then actor:Undress() end
        for _, sid in ipairs(SLOT_ORDER) do
            local it = gear[sid]
            if it and (it.link or it.id) then
                local want = it.link or ("item:" .. tostring(it.id))
                pcall(actor.TryOn, actor, want)
            end
        end
    end)
    if not ok then return false, tostring(err) .. " [" .. table.concat(steps, ", ") .. "]" end
    return true, table.concat(steps, ", ")
end

local function populateArt(data)
    local f = MD.f or buildArtDetail()
    local Art = GuildOS.Art
    local key = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
    MD.data = data
    local officer = GuildOS:IsOfficer()
    -- Laid out first: the bars below are sized from the cards' widths.
    MD.layout(officer and GuildOS.TrialTracker and GuildOS.TrialTracker:GetTrial(key) and true or false, officer)
    local cr, cg, cb = GuildOS:GetClassColor(data.class)
    local CLS = (data.class or ""):upper()
    local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[CLS]
    f.portrait.t:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
    if tc then f.portrait.t:SetTexCoord(tc[1], tc[2], tc[3], tc[4]); f.figClass:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
    f.portrait.edge:SetColorTexture(cr, cg, cb, 0.9)
    f.name:SetText(data.name or "?")
    if f.fx then pcall(GuildOS.MarksFX.Paint, f.fx, data.name, f.name, { 0.98, 0.86, 0.58 }) end
    if GuildOS.Marks and GuildOS.Marks.PlayProfileSound then pcall(GuildOS.Marks.PlayProfileSound, GuildOS.Marks, data.name) end
    f.sub:SetText(string.format(L["Level %d %s %s"], data.level or 0, (data.race and data.race ~= "") and data.race or "", data.classDisplay or data.class or "")
        .. "   |   " .. (data.rank or ""))
    do   -- roster tag and the line under the name, if the member bought them
        local MK0 = GuildOS.Marks
        local okx, fxx = pcall(function() return MK0 and MK0.FlairOf and MK0:FlairOf(data.name) end)
        if okx and type(fxx) == "table" and (fxx.tag or fxx.line) then
            f.sub:SetText(f.sub:GetText() .. "   |cffe6c065" .. (fxx.tag and ("[" .. fxx.tag .. "]") or "") .. "|r  |cffd9cdb0" .. (fxx.line or "") .. "|r")
        end
    end
    local rec = GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(data.name, data.realm) or data
    local online = rec and (rec.isOnline or rec.online)
    f.where:SetText((online and "|cff5fd35f" .. L["Online"] .. "|r" or "|cff6a6a6a" .. L["Offline"] .. "|r") .. ((rec and rec.zone and rec.zone ~= "") and ("  \226\128\162  " .. rec.zone) or ""))
    do   -- a cheer from the last day and the collector badge, after the zone
      local MK = GuildOS.Marks
      if MK and MK.CheersFor then
        local okc, extra = pcall(function()
          local t = {}
          local c = MK:CheersFor(data.name)[1]
          if c then t[#t + 1] = "|cffffd070" .. c.from .. ":|r " .. c.text end
          local bn = MK:Badge(data.name)
          if bn then t[#t + 1] = "|cffc9a24d" .. bn .. "|r" end
          return table.concat(t, "  \226\128\162  ")
        end)
        if okc and extra and extra ~= "" then f.where:SetText((f.where:GetText() or "") .. "  \226\128\162  " .. extra) end
      end
    end
    do   -- 2.05.00 toon flair (UI/ToonFlair.lua)
        local TF = GuildOS.ToonFlair
        if TF then
            local okT, eT = pcall(TF.Apply, TF, { host = f, bg = f, portrait = f.portrait, name = f.name, nameText = data.name, line = f.sub,
                status = f.where, statusPoint = { f.where, "TOPLEFT", "BOTTOMLEFT", 0, -4 }, zone = (online and rec and rec.zone) or nil,
                mascotAnchor = { f, "BOTTOMLEFT", "BOTTOMLEFT", 430, 175 }, mascotSize = 96, posterPoint = { f, "TOPRIGHT", 6, -18 }, posterW = 300, posterTall = true,
                replaceStatus = f.where, bioInset = 300, me = data.name, enter = true })
            if not okT and not f.tfWarned then f.tfWarned = true; GuildOS:Print("Member card flair: " .. tostring(eT)) end
        end
    end
    -- a title worn after the name pushes the status line along, and keeps it clear of the buttons
    do
        local tt = f.fx and f.fx.title
        f.where:ClearAllPoints()
        if tt and tt:IsShown() then
            f.where:SetPoint("BOTTOMLEFT", tt, "BOTTOMRIGHT", 18, 0)
            local room = (f:GetWidth() or 1100) - 300 - 180 - (f.name:GetStringWidth() or 0) - (tt:GetStringWidth() or 0) - 18
            f.where:SetWidth(math.max(90, room)); f.where:SetWordWrap(false)
        else
            f.where:SetPoint("BOTTOMLEFT", f.name, "BOTTOMRIGHT", 24, 6)
            f.where:SetWidth(0)
        end
    end
    -- chips: notoriety, trial, sponsor
    local E = GuildOS.EKO
    local score, label = 0, nil
    if E and E.Notoriety then local ok, s = pcall(E.Notoriety, E, data.name, data.level or 0); if ok then score = s or 0 end end
    if E and E.LevelLabel then local ok, l = pcall(E.LevelLabel, E, score); if ok then label = l end end
    local TT = GuildOS.TrialTracker
    local trial = TT and officer and TT:GetTrial(key)
    local chipsUsed = 0
    local function chip(icon, a, b)
        chipsUsed = chipsUsed + 1
        local c = f.chips[chipsUsed]
        c.ic:SetTexture(icon); c.a:SetText(a); c.b:SetText(b or "")
        c:SetWidth(math.max(c.a:GetStringWidth() or 0, c.b:GetStringWidth() or 0) + 36)
        c:Show(); if c.sep then c.sep:Show() end
    end
    chip("Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", string.format(L["Notoriety %d"], score), label or "")
    -- the core team(s) this character, or a linked alt, is on
    do
        local CM = GuildOS.CoreManager
        local mine = { [key] = true }
        for _, k in ipairs(GuildOS.GetLinkedChars and GuildOS:GetLinkedChars(key) or {}) do mine[k] = true end
        local names = {}
        if CM and CM.GetSortedNames then
            for _, cname in ipairs(CM:GetSortedNames()) do
                local okc, members = pcall(CM.GetMembers, CM, cname)
                if okc and type(members) == "table" then
                    for k, m in pairs(members) do
                        if mine[k] and (type(m) ~= "table" or m.status ~= "bench") then names[#names + 1] = cname; break end
                    end
                end
            end
        end
        if #names > 0 then chip("Interface\\Icons\\INV_Banner_02", "Core", table.concat(names, ", ")) end
    end
    local days = TT and TT.GetDays and TT:GetDays() or 14
    if trial then
        local state = TT:GetState(key)
        local since = (TT:GetDaysSinceStart(key) or 0) + 1
        local rem = TT:GetDaysRemaining(key)
        chip("Interface\\Icons\\INV_Misc_PocketWatch_02", state == "trial" and string.format(L["Trial: Day %d of %d"], math.min(since, days), days) or L["Trial"],
            state == "trial" and rem and string.format(L["%d days left"], rem) or (({ review = L["Ready to review"], approved = L["Approved"], denied = L["Denied"], left = L["Left the guild"] })[state] or ""))
        local sponsor = (trial.sponsor == nil or trial.sponsor == "" or trial.sponsor == TT.AUTO_SPONSOR) and L["No sponsor yet"] or trial.sponsor
        chip("Interface\\Icons\\INV_Shield_06", L["Sponsor:"] .. " " .. sponsor, "")
    end
    -- Discord: the synced "joined the Discord" mark (this character's, else their main's)
    if E and E.DiscordOf then
        local okd, on = pcall(E.DiscordOf, E, data.name, trial)
        if okd and on == nil and E.MainOf then
            local okm, main = pcall(E.MainOf, E, data.name)
            if okm and main and main ~= data.name then okd, on = pcall(E.DiscordOf, E, main, nil) end
        end
        if okd then
            local txt = on == true and "|cff5fd35fJoined|r" or (on == false and "|cffd35f5fNot joined|r" or "|cff9a9a9aNot marked yet|r")
            chip("Interface\\Icons\\INV_Letter_15", "Discord", txt)
        end
    end
    -- Time zone and usual playtimes, as the member set them on My Toon (this character's, else their main's)
    if E and E.PlayOf and chipsUsed < #f.chips then
        local okp, rec = pcall(E.PlayOf, E, data.name)
        if okp and not rec and E.MainOf then
            local okm, main = pcall(E.MainOf, E, data.name)
            if okm and main and main ~= data.name then okp, rec = pcall(E.PlayOf, E, main) end
        end
        if okp and type(rec) == "table" then
            local tz = E.TimezoneName and E.TimezoneName(rec.tz)
            local txt = E.PlayText and E.PlayText(rec) or ""
            if tz or txt ~= "" then
                chip("Interface\\Icons\\INV_Misc_PocketWatch_01", tz and (tz .. " time") or "Playtimes",
                    txt ~= "" and txt or "Playtimes not set")
            end
        end
    end
    for i = chipsUsed + 1, #f.chips do f.chips[i]:Hide() end
    local x, row = 0, 0
    local limit = math.max(420, (f:GetWidth() or 1114) - 160 - 280)
    for i = 1, chipsUsed do
        local c = f.chips[i]
        if x > 0 and x + c:GetWidth() > limit then x, row = 0, row + 1 end
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", f.portrait, "TOPRIGHT", 22 + x, -66 - row * 36)
        x = x + c:GetWidth() + 12
        if c.sep then if x - c:GetWidth() - 12 == 0 then c.sep:Hide() else c.sep:Show() end end
    end
    -- actions
    f.actions[1]:SetScript("OnClick", function() ChatFrame_OpenChat("/w " .. (GuildOS.WhisperTarget and GuildOS:WhisperTarget(data.name) or data.name) .. " ") end)
    f.actions[2]:SetScript("OnClick", function() pcall(GuildOS.Compat.InviteUnit, data.name) end)
    f.actions[3]:SetScript("OnClick", function()
        GuildOS:ShowDialog("OUTLAWOS_MD_PROMOTE", string.format(L["Promote %s one rank?"], data.name), nil, data.name)
    end)
    f.actions[4]:SetScript("OnClick", function()
        local Plus = GuildOS.Market and GuildOS.Market.Plus
        if Plus and Plus.Prompt then
            Plus.Prompt(L["Officer note"], string.format(L["A note on %s. Officers only."], data.name), "", function(text)
                if text and strtrim(text) ~= "" then
                    if trial and TT.AddTrialNote then TT:AddTrialNote(key, text) elseif GuildOS.OfficerNotes then GuildOS.OfficerNotes:AddNote(key, text) end
                    populateArt(data)
                end
            end, 200)
        end
    end)
    for i = 2, 4 do f.actions[i]:SetShown(officer) end
    f.actions[1]:ClearAllPoints()
    if not officer then f.actions[1]:SetPoint("TOPRIGHT", -20, -64)
    else f.actions[1]:SetPoint("RIGHT", f.actions[2], "LEFT", -8, 0) end
    -- record
    local function short(n) return n and (n:match("^([^-]+)") or n) end
    local nm = short(data.name)
    local joined = E and E.JoinedAt and E:JoinedAt(nm)
    local function daysAgo(t) local d = math.floor((((GetServerTime and GetServerTime()) or time()) - t) / 86400 + 0.5)
        return d <= 0 and L["today"] or d == 1 and L["1 day ago"] or string.format(L["%d days ago"], d) end
    -- when the oldest date belongs to an alt, say whose it is
    local via
    if joined and E and E.OwnJoinedAt then
        local own = E.OwnJoinedAt(nm)
        if not own or own > joined then
            local okK, k0 = pcall(GuildOS.GetPlayerKey, GuildOS, nm)
            local okL, fam = pcall(GuildOS.GetLinkedChars, GuildOS, okK and k0 or nm)
            if okL and type(fam) == "table" then
                for _, k in ipairs(fam) do
                    local n2 = short(k)
                    if n2 and n2:lower() ~= nm:lower() and E.OwnJoinedAt(n2) == joined then via = n2 break end
                end
            end
        end
    end
    do   -- the member's Showcase
        local KS = GuildOS.Keepsakes
        local okS, list = false, nil
        if KS and KS.ShowcaseOf then okS, list = pcall(KS.ShowcaseOf, KS, nm) end
        list = okS and type(list) == "table" and list or {}
        local okN, have, total = false, 0, 0
        if KS and KS.Count then okN, have, total = pcall(KS.Count, KS, nm) end
        f.show:SetShown(KS ~= nil)
        f.show.who = nm
        f.show.label:SetText(f.show.compact and ("|cffffd36a" .. (okN and have or 0) .. "/" .. ((okN and total) or 13) .. "|r")
            or ((okN and have or 0) .. " / " .. ((okN and total) or 13) .. "  \194\183  |cffffd36aView all|r"))
        local isMe = KS and KS.me and nm:lower() == (KS.me() or ""):lower()
        f.show.none:SetText(#list > 0 and "" or (isMe and "Nothing pinned yet. Right-click a keepsake in My Toon > Keepsakes Collection to pin it."
            or ((okN and (have or 0) > 0) and "Nothing pinned yet." or "No keepsakes yet.")))
        for i, b in ipairs(f.show.slots) do
            local it = list[i]
            if it then
                local c = KS.BY_ID[it.id]
                local r = KS.RARITY[KS:RarityOf(it.id, it.rec)] or KS.RARITY.common
                b.t:SetTexture(GuildOS.Keepsakes.IconTex(c)); b.edge:SetVertexColor(r[1], r[2], r[3], 0.95)
                do   -- a Showcase frame bought with Marks recolours the edge
                    local MK = GuildOS.Marks
                    local okF, fxm = pcall(function() return MK and MK.FlairOf and MK:FlairOf(nm) end)
                    local fr = okF and fxm and fxm.frame and MK.FRAME_BY[fxm.frame]
                    if fr then b.edge:SetVertexColor(fr[3][1], fr[3][2], fr[3][3], 1) end
                end
                do
                    local MK2 = GuildOS.Marks
                    local okg, pgc = pcall(function() return MK2 and MK2.OptRGB and MK2:OptRGB(nm, "pg") end)
                    if okg and pgc then b.glow:SetVertexColor(pgc[1], pgc[2], pgc[3], 0.7) else b.glow:SetVertexColor(r[1], r[2], r[3], 0.45) end
                end
                b.id, b.rec, b.owner = it.id, it.rec, nm
                b.t:Show(); b.edge:Show(); b.glow:Show(); b.base:Show(); b.empty:Hide()
            else
                b.id = nil
                b.t:Hide(); b.edge:Hide(); b.glow:Hide(); b.base:Hide(); b.empty:SetShown(#list > 0)
            end
            b:Show()
        end
        -- Showcase upgrades bought with Marks: backdrop, lighting, stand and caption, pedestal skins
        do
            local MEDP = "Interface\\AddOns\\OutlawOS\\Media\\"
            local FX = GuildOS.MarksFX
            local MK3 = GuildOS.Marks
            if FX and MK3 then
                local okf3, fx3 = pcall(MK3.FlairOf, MK3, nm)
                fx3 = (okf3 and type(fx3) == "table") and fx3 or {}
                local cardW = f.showC:GetWidth() or 400
                pcall(FX.ShowBack, f.showC, nm, 10, 44, 10, 8)
                pcall(FX.ShelfLight, f.showC, nm, 10, 44, 10, 8)
                local extra = (fx3.st and 36 or 0) + (fx3.cp and 18 or 0)
                for i, b in ipairs(f.show.slots) do
                    local s0 = b:GetWidth() or 70
                    f.show.SizeSlot(b, s0)
                    local pt, rel, rp, x0, y0 = b:GetPoint(1)
                    if extra > 0 then
                        local s1 = math.max(44, s0 - extra)
                        f.show.SizeSlot(b, s1)
                        if pt then b:ClearAllPoints(); b:SetPoint(pt, rel, rp, (x0 or 0) + (s0 - s1) / 2, 14 + extra) end
                    end
                    local sw = b:GetWidth() or s0
                    b.base:ClearAllPoints(); b.base:SetTexture(MEDP .. "ks_base")
                    b.base:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0); b.base:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
                    b.base:SetHeight(math.floor(sw * 0.28))
                    local list3 = list[i]
                    local skinId = fx3.ps and MK3.OPT_BY and MK3.OPT_BY["ps:" .. fx3.ps] and fx3.ps
                    if list3 and skinId then
                        local bw = math.floor(sw * 0.82)
                        b.base:ClearAllPoints(); b.base:SetTexture(MEDP .. "mk_ps_" .. skinId .. ".tga"); b.base:SetPoint("BOTTOM", b, "BOTTOM", 0, 0); b.base:SetSize(bw, bw)
                        b.t:ClearAllPoints(); b.t:SetPoint("BOTTOM", b.base, "BOTTOM", 0, math.floor(bw * 0.60))
                    end
                end
                if extra > 0 then pcall(FX.Stand, f.showC, nm, have or 0, total or 0, 18, 10, cardW - 36)
                elseif f.showC.fxStand then f.showC.fxStand:Hide(); f.showC.fxStandFS:Hide(); f.showC.fxCap:Hide() end
            end
        end
    end
    f.recStats[1].v:SetText(joined and (date("%b %d, %Y", joined) .. "\n|cffb9ab8e(" .. daysAgo(joined) .. (via and (", alt " .. (via:match("^(%S+)") or via)) or "") .. ")|r") or "\226\128\148")
    local first = E and E.FirstLevel and data.level and E:FirstLevel(nm, data.level)
    f.recStats[2].v:SetText(first and (tostring(math.max(0, (data.level or 0) - first)) .. "\n|cffb9ab8e(" .. first .. " \226\134\146 " .. (data.level or 0) .. ")|r") or "\226\128\148")
    local st
    if E and E.Notoriety then local ok, _, s2 = pcall(E.Notoriety, E, nm, data.level or 0); if ok then st = s2 end end
    local clears = (st and st.clears) or (E and E.DungeonClears and E:DungeonClears(nm)) or 0
    f.recStats[3].v:SetText(tostring(clears))
    f.recStats[4].v:SetText(string.format(L["%d this week"], (E and E.BountyDoneBy and E:BountyDoneBy(nm)) or 0))
    f.recStats[5].v:SetText(tostring((E and E.LotwFinds and E:LotwFinds(nm)) or 0))
    local lo = GuildOS.db and GuildOS.db.ekoLastOnline and GuildOS.db.ekoLastOnline[nm]
    if online then f.recStats[6].v:SetText(L["Online now"] .. ((rec and rec.zone) and ("\n|cffb9ab8e" .. rec.zone .. "|r") or ""))
    elseif lo and lo.zoneAt then f.recStats[6].v:SetText(GuildOS:TimeAgo(lo.zoneAt) .. ((lo.zone and lo.zone ~= "") and ("\n|cffb9ab8e" .. lo.zone .. "|r") or ""))
    else f.recStats[6].v:SetText("\226\128\148") end
    -- trial
    local hasTrial = trial and true or false
    if hasTrial then
        local state = TT:GetState(key)
        local colors = { trial = { 0.70, 0.55, 0.15 }, review = { 0.80, 0.45, 0.10 }, approved = { 0.15, 0.50, 0.18 }, denied = { 0.55, 0.12, 0.10 }, left = { 0.30, 0.30, 0.32 } }
        local c = colors[state] or colors.trial
        f.bannerBg:SetColorTexture(c[1], c[2], c[3], 0.85)
        f.bannerT:SetText(({ trial = L["ON TRIAL"], review = L["READY TO REVIEW"], approved = L["APPROVED"], denied = L["DENIED"], left = L["LEFT THE GUILD"] })[state] or "?")
        f.banner:SetWidth(math.max(260, (f.bannerT:GetStringWidth() or 200) + 80))
        f.bannerSub:SetText(({ trial = L["Trial in progress"], review = L["Decide in Recruitment > Trials"], approved = L["Trial completed"], denied = L["Trial ended"], left = L["They left during the trial"] })[state] or "")
        local since = math.min((TT:GetDaysSinceStart(key) or 0) + 1, days)
        local rem = TT:GetDaysRemaining(key)
        f.trialDay:SetText(string.format(L["Day %d of %d"], since, days) .. (rem and ("  \226\128\162  " .. string.format(L["%d days left"], rem)) or ""))
        local w = (f.trial:GetWidth() or 500) - 56
        f.barFill:ClearAllPoints(); f.barFill:SetPoint("LEFT", f.barBg, "LEFT", 2, 0); f.barFill:SetWidth(math.max(2, w * math.min(1, since / math.max(1, days))))
        local pr = TT:GetProgress(key)
        f.trialIlvl:SetText(pr and string.format(L["Item Level: %d \226\134\146 %d (%s%d)"], pr.startIlvl, pr.currentIlvl, pr.ilvlDelta >= 0 and "+" or "", pr.ilvlDelta) or "")
    end
    -- notes
    if officer then
        local lines = {}
        for _, n in ipairs((trial and trial.notes) or {}) do lines[#lines + 1] = { n.timestamp or 0, n.author, n.text } end
        for _, n in ipairs(GuildOS.OfficerNotes and GuildOS.OfficerNotes:GetNotes(key) or {}) do lines[#lines + 1] = { n.timestamp or 0, n.author, n.text } end
        table.sort(lines, function(a, b) return a[1] > b[1] end)
        local out = {}
        for i = 1, math.min(4, #lines) do
            local l = lines[i]
            out[#out + 1] = (l[3] or "") .. "\n|cffb9ab8e\226\128\148 " .. (l[2] or "?") .. (l[1] > 0 and (", " .. GuildOS:DateText(l[1])) or "") .. "|r"
        end
        f.notesT:SetText(#out > 0 and table.concat(out, "\n\n") or "|cffb9ab8e" .. L["No notes yet. Note adds one; only officers see them."] .. "|r")
    end
    -- gear
    f.ilvl:SetText(L["Avg Item Level:"] .. " |cffe6c271" .. ((data.avgIlvl and data.avgIlvl > 0) and data.avgIlvl or "\226\128\148") .. "|r")
    local gear = data.gear or {}
    for i, sid in ipairs(SLOT_ORDER) do
        local b = f.slots[i]
        local item = gear[sid]
        if item and item.name and item.name ~= "" then
            local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
            local icon = item.id and instant and select(5, instant(item.id)) or select(10, GuildOS.Compat.GetItemInfo(item.link or item.id or 0))
            b.t:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark"); b.t:SetDesaturated(false); b.t:SetAlpha(1)
            local q = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality or 1]
            if q then b.edge:SetColorTexture(q.r, q.g, q.b, 0.95) else b.edge:SetColorTexture(0.75, 0.58, 0.32, 0.8) end
            b.link = item.link or item.id; b.tipText = nil
        else
            b.t:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (SLOT_EMPTY[sid] or "Chest")); b.t:SetAlpha(0.6)
            b.edge:SetColorTexture(0.35, 0.30, 0.22, 0.8)
            b.link = nil; b.tipText = L["Empty"]
        end
    end
    f.fullGear:SetScript("OnClick", function()
        equipExpanded = true; classicShow(GuildOS, data)
        local c = GuildOS.DetailFrame
        if c then c:SetFrameStrata("FULLSCREEN_DIALOG"); c:SetFrameLevel(400); c:Show(); c:Raise() end
    end)
    -- the model: you, someone you are targeting, or a model dressed in their saved gear
    do
        local shown = false
        local usedScene = false
        local m = f.model
        if f.scene then f.scene:Hide() end
        if m then
            m:Hide()
            local function lower(x) return tostring(x or ""):lower() end
            local mine = lower(data.name) == lower(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player"))
            local tgt = not mine and UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")
                and lower(UnitName("target")) == lower(data.name)
            if mine or tgt then
                shown = pcall(function() m:SetUnit(mine and "player" or "target") end)
            else
                -- Saved gear on a model of their race. The race is theirs only where this client can draw it.
                local rec2 = (GuildOS.db and GuildOS.db.members and GuildOS.db.members[key]) or data
                local token, sex = rec2.raceToken or data.raceToken, rec2.sex or data.sex
                if token == "" then token = nil end
                local _, myToken, myRaceId = UnitRace("player")
                local mySex = UnitSex("player")
                -- The race id for their token: this client's own list of races, else the classic ones.
                local rid
                if token == myToken then rid = myRaceId end
                if not rid and token and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
                    for i = 1, 120 do
                        local ok, info = pcall(C_CreatureInfo.GetRaceInfo, i)
                        if ok and type(info) == "table" and info.clientFileString == token then rid = i break end
                    end
                end
                if not rid and token then
                    rid = ({ Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8,
                        BloodElf = 10, Draenei = 11 })[token]
                end
                local sameAsMe = token and token == myToken and sex and sex == mySex
                local linkCount = 0
                for _, it in pairs(gear) do if it and (it.link or it.id) then linkCount = linkCount + 1 end end
                local why
                if linkCount == 0 then why = "no saved gear for them"
                elseif not token then why = "their race is not saved (they need a newer OutlawOS)"
                elseif not sex then why = "their sex is not saved (they need a newer OutlawOS)"
                elseif not sameAsMe and not rid then why = "no race id for " .. tostring(token)
                elseif not sameAsMe and not m.SetCustomRace and not (BARE_MODELS and m.SetModel and CLASSIC_MODEL[token]) then
                    why = "this client cannot skin " .. tostring(token) .. " on a model, so the emblem stays" end
                if not why then
                    local ok, err = pcall(function()
                        if sameAsMe then
                            m:SetUnit("player")
                        elseif m.SetCustomRace then
                            m:SetUnit("player")
                            m:SetCustomRace(rid, sex == 3 and 1 or 0)
                        else
                            -- another race: load that race's model file by its ID, and check the client took it, so a
                            -- card never shows the wrong person
                            local want = CLASSIC_MODEL[token][sex == 3 and 2 or 1]
                            if m.ClearModel then m:ClearModel() end
                            -- the race's display first (skin, face, hair); the bare model file if that does not load
                            local shownOk = false
                            if m.SetDisplayInfo and CLASSIC_DISPLAY[token] then
                                pcall(m.SetDisplayInfo, m, CLASSIC_DISPLAY[token][sex == 3 and 2 or 1])
                                shownOk = (m.GetModelFileID and m:GetModelFileID()) == want
                            end
                            if not shownOk then
                                if m.ClearModel then m:ClearModel() end
                                m:SetModel(want)
                            end
                            -- the white body may be the plain transmog mannequin skin: ask for the real one
                            if m.SetUseTransmogSkin then pcall(m.SetUseTransmogSkin, m, false) end
                            local got = m.GetModelFileID and m:GetModelFileID()
                            if got ~= want then error("the model did not change (wanted " .. tostring(want) .. ", got " .. tostring(got) .. ")") end
                        end
                        m:Undress()
                        for _, sid in ipairs(SLOT_ORDER) do
                            local it = gear[sid]
                            if it and (it.link or it.id) then
                                local want = it.link or ("item:" .. tostring(it.id))
                                pcall(m.TryOn, m, want)
                            end
                        end
                    end)
                    shown = ok
                    if not ok then why = "the model call failed: " .. tostring(err) end
                end
                -- not drawn above: try the model scene, which may skin another race
                local sceneNote = ""
                if SCENE_MODELS and not shown and not sameAsMe and token and sex and CLASSIC_DISPLAY[token] and CLASSIC_MODEL[token] and linkCount > 0 then
                    local sok, snote = showSceneModel(f, token, sex, gear)
                    if sok then shown, usedScene, why = true, true, nil elseif f.scene then f.scene:Hide() end
                    sceneNote = "  scene: " .. (sok and "shown " or "failed ") .. tostring(snote)
                end
                MD.modelWhy = string.format("%s: race=%s sex=%s raceId=%s gear=%d  ->  %s%s", tostring(data.name), tostring(token), tostring(sex), tostring(rid), linkCount, why or "shown", sceneNote)
            end
            if shown and not usedScene then
                m:Show()
                m:fit()
                -- the frame is sized after it first shows: set the camera again a moment later
                if GuildOS.Compat and GuildOS.Compat.After then GuildOS.Compat.After(0.2, function() if m:IsShown() then m:fit() end end) end
            end
        end
        f.figure:SetShown(not shown); f.figClass:SetShown(not shown)
    end
    -- spec and stats
    local spec = GuildOS.db.members and GuildOS.db.members[key] and GuildOS.db.members[key].spec
    if spec and spec.points then
        local best, bi, total = -1, 1, 0
        for i, p in ipairs(spec.points) do total = total + p; if p > best then best, bi = p, i end end
        f.specName:SetText((spec.names and spec.names[bi]) or "")
        f.specPts:SetText(table.concat(spec.points, " / "))
        local w = (f.spec:GetWidth() or 500) - 48
        local xx = 2
        local shades = { 1, 0.65, 0.4 }
        for i = 1, 3 do
            local p = spec.points[i] or 0
            local fill = f.specFill[i]
            local fw = total > 0 and (w * p / total) or 0
            fill:SetColorTexture(0.25 * shades[i] + 0.1, 0.62 * shades[i], 0.25 * shades[i], 1)
            fill:SetShown(fw >= 1)
            fill:ClearAllPoints(); fill:SetPoint("LEFT", f.specBg, "LEFT", xx, 0); fill:SetWidth(math.max(1, fw))
            xx = xx + fw
        end
        f.specHit:SetScript("OnClick", spec.talents and function() GuildOS:ShowTalentViewer(spec, data.name, data.class) end or nil)
    else
        f.specName:SetText(L["No spec scanned yet"]); f.specPts:SetText("")
        for i = 1, 3 do f.specFill[i]:Hide() end
        f.specHit:SetScript("OnClick", nil)
    end
    local cells = GuildOS:MemberStatCells(data.stats)
    for i, s in ipairs(f.stats) do
        local c = cells[i]
        s:SetShown(c ~= nil)
        if c then
            s.ic:SetTexture(({ HP = "Interface\\Icons\\INV_Potion_54", MP = "Interface\\Icons\\INV_Potion_76", STR = "Interface\\Icons\\Spell_Nature_Strength",
                AGI = "Interface\\Icons\\Ability_Rogue_Sprint", STA = "Interface\\Icons\\Spell_Holy_WordFortitude", INT = "Interface\\Icons\\Spell_Holy_MagicalSentry",
                SPI = "Interface\\Icons\\Spell_Holy_DivineSpirit" })[c.label] or "Interface\\Icons\\INV_Misc_QuestionMark")
            s.l:SetText(c.label); s.v:SetText(c.text)
        end
    end
    -- professions and attunements
    local PROF_IC = { Alchemy = "Trade_Alchemy", Blacksmithing = "Trade_BlackSmithing", Enchanting = "Trade_Engraving", Engineering = "Trade_Engineering",
        Herbalism = "Trade_Herbalism", Leatherworking = "Trade_LeatherWorking", Mining = "Trade_Mining", Skinning = "INV_Misc_Pelt_Wolf_01",
        Tailoring = "Trade_Tailoring", Cooking = "INV_Misc_Food_15", ["First Aid"] = "Spell_Holy_SealOfSacrifice", Fishing = "Trade_Fishing", Jewelcrafting = "INV_Misc_Gem_01" }
    local profs = data.professions or {}
    for i, r in ipairs(f.profRows) do
        local p = profs[i]
        r:SetShown(p ~= nil)
        if p then
            r.ic.t:SetTexture("Interface\\Icons\\" .. (PROF_IC[p.name] or "INV_Misc_QuestionMark")); r.ic.tipText = L[p.name] or p.name
            r.n:SetText(L[p.name] or p.name); r.v:SetText(p.rank and (p.rank .. (p.maxRank and ("/" .. p.maxRank) or "")) or "")
        end
    end
    local atts = {}
    if GuildOS.AttunementTracker then
        local ok, a = pcall(GuildOS.AttunementTracker.GetEffectiveAttunements, GuildOS.AttunementTracker, key)
        atts = (ok and type(a) == "table" and a) or data.attunements or {}
    end
    local done = {}
    for _, a in ipairs(atts) do if a.complete or a.done or a.status == "complete" then done[#done + 1] = a end end
    f.attL:ClearAllPoints(); f.attL:SetPoint("TOPLEFT", f.prof, "TOPLEFT", math.max(20 + #profs * 170, 360), -52)
    f.attL:SetText(#atts > 0 and L["Attunements"] or "")
    for i, b in ipairs(f.attIcons) do
        local a = done[i]
        b:SetShown(a ~= nil)
        if a then
            b.t:SetTexture(a.icon or "Interface\\Icons\\INV_Misc_Key_10"); b.tipText = a.name or L["Attunement"]
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", f.attL, "BOTTOMLEFT", (i - 1) * 42, -4)
        end
    end
    f.profNone:ClearAllPoints(); f.profNone:SetPoint("TOPLEFT", 22, -62)
    f.profNone:SetText((#profs == 0 and #atts == 0) and L["No professions or attunements shared yet."] or "")
    -- raid
    local RT, pct = GuildOS.RaidTracker, nil
    if RT and RT.GetAttendance then
        local okA, att = pcall(RT.GetAttendance, RT, key)
        if okA and att and (att.raids or 0) > 0 then local okP, p = pcall(RT.GetAttendancePercent, RT, key); pct = okP and p or nil end
    end
    f.raidStats[1].v:SetText(pct and (pct .. "%") or "\226\128\148")
    local wish = GuildOS.Wishlist and GuildOS.Wishlist.ListFor and GuildOS.Wishlist:ListFor(key, data.name)
    local wn = wish and wish.wishlist and #wish.wishlist or 0
    f.raidStats[2].v:SetText(string.format(L["%d items"], wn))
    local ln = GuildOS.LootTracker and GuildOS.LootTracker:GetLootCount(key) or 0
    f.raidStats[3].v:SetText(string.format(L["%d items"], ln or 0))
    -- the core team(s): this character, or any character linked to it, on a core
    do
        local CM = GuildOS.CoreManager
        local mine = { [key] = true }
        for _, k in ipairs(GuildOS.GetLinkedChars and GuildOS:GetLinkedChars(key) or {}) do mine[k] = true end
        local cores = {}
        if CM and CM.GetSortedNames then
            for _, cname in ipairs(CM:GetSortedNames()) do
                local ok, members = pcall(CM.GetMembers, CM, cname)
                if ok and type(members) == "table" then
                    for k, m in pairs(members) do
                        if mine[k] and (type(m) ~= "table" or m.status ~= "bench") then cores[#cores + 1] = cname; break end
                    end
                end
            end
        end
        f.raidStats[4].v:SetText(#cores > 0 and table.concat(cores, ", ") or "\226\128\148")

        -- Add to a core, or change it, from the card (raid leaders and officers). Changing takes them off the
        -- cores they are on now and puts them on the chosen one; the roster goes out to the other officers.
        local can = CM and CM.IsRaidLeader and CM:IsRaidLeader()
        f.coreBtn:SetShown(can and true or false)
        if can then
            if f.coreBtn.label then f.coreBtn.label:SetText(#cores > 0 and "Change core" or "Add to core") end
            f.coreBtn:SetScript("OnClick", function(self)
                local names = CM:GetSortedNames()
                if #names == 0 then GuildOS:Print("There are no cores yet. Raid leaders add them under Raids > Cores."); return end
                local p = MD.corePick
                if not p then
                    p = CreateFrame("Frame", "GuildOSMemberCorePick", UIParent, "BackdropTemplate")
                    p:SetFrameStrata("TOOLTIP")
                    p:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                    p:SetBackdropColor(0.04, 0.06, 0.11, 0.98); p:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
                    p:EnableMouse(true)
                    p.title = p:CreateFontString(nil, "OVERLAY"); GuildOS:ApplyFont(p.title, 13); p.title:SetPoint("TOPLEFT", 12, -10)
                    p.title:SetTextColor(0.96, 0.88, 0.7)
                    p.btns = {}
                    tinsert(UISpecialFrames, "GuildOSMemberCorePick")
                    MD.corePick = p
                end
                p.title:SetText(#cores > 0 and "Change to which core?" or "Add to which core?")
                local cols = #names > 6 and 2 or 1
                local rows = math.ceil(#names / cols)
                p:SetSize(24 + cols * 206 + (cols - 1) * 8, 44 + rows * 30 + 34)
                p:SetClampedToScreen(true)
                p:ClearAllPoints()
                local bottom = self:GetBottom() or 0
                if bottom - 4 - p:GetHeight() * (p:GetEffectiveScale() / UIParent:GetEffectiveScale()) < 0 then
                    p:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", 0, 4)
                else
                    p:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -4)
                end
                local function pickCore(core)
                    local role = "rdps"
                    local rr = GuildOS.RaiderRoster and GuildOS.RaiderRoster:EffectiveRoles(key) or {}
                    if rr.TANK then role = "tank" elseif rr.HEALER then role = "healer" elseif rr.DPS then
                        local MELEE = { WARRIOR = true, ROGUE = true, PALADIN = true, DRUID = true, SHAMAN = true }
                        role = MELEE[data.class or ""] and "mdps" or "rdps"
                    end
                    local ok, why = CM:AddToRoster(key, { name = data.name, class = data.class or "WARRIOR", role = role, note = "From the member card" }, core)
                    if not ok then GuildOS:Print("Could not add " .. data.name .. " to " .. core .. (why and (": " .. tostring(why)) or ".")); return end
                    for _, old in ipairs(cores) do
                        if old ~= core then
                            CM:RemoveMember(key, old)
                            if CM.BroadcastRoster then CM:BroadcastRoster(old) end
                        end
                    end
                    GuildOS:Print(data.name .. " is on " .. core .. " now. Check the roster under Raids > Cores.")
                    if MD.data and MD.f and MD.f:IsShown() then populateArt(MD.data) end
                end
                -- The Outlaw look (the Add to which core? mockup): pick a core, then Add to core.
                if GuildOS.ShowCorePickerArt and GuildOS.Art and GuildOS.Art.Active() then
                    local ok = pcall(GuildOS.ShowCorePickerArt, GuildOS, {
                        title = #cores > 0 and "Change to which core?" or "Add to which core?",
                        names = names, current = cores[1], okText = #cores > 0 and "Change core" or "Add to core",
                        note = #cores > 0 and ("Moves " .. data.name .. " to the selected core. They come off " .. table.concat(cores, ", ") .. ".")
                            or ("Adds " .. data.name .. " to the selected core, in the role they raid as."),
                        onPick = pickCore,
                    })
                    if ok then if MD.corePick then MD.corePick:Hide() end return end
                end
                for i, core in ipairs(names) do
                    local b = p.btns[i]
                    if not b then b = UI:CreateButton(p, "", 206, 24); p.btns[i] = b end
                    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 12 + math.floor((i - 1) / rows) * 214, -34 - ((i - 1) % rows) * 30)
                    if b.label then b.label:SetText(core) end
                    b:SetScript("OnClick", function() p:Hide(); pickCore(core) end)
                    b:Show()
                end
                for i = #names + 1, #p.btns do p.btns[i]:Hide() end
                if not p.cancel then
                    p.cancel = UI:CreateButton(p, "Cancel", 100, 22)
                    p.cancel:SetScript("OnClick", function() p:Hide() end)
                end
                p.cancel:ClearAllPoints(); p.cancel:SetPoint("BOTTOMRIGHT", -12, 8)
                p:Show(); p:Raise()
            end)
        end
    end
    -- the classic card is made in a lower strata than this one, so it is raised above it when it opens
    local function openClassic(expanded)
        equipExpanded = expanded
        classicShow(GuildOS, data)
        local c = GuildOS.DetailFrame
        if c then c:SetFrameStrata("FULLSCREEN_DIALOG"); c:SetFrameLevel(400); c:Show(); c:Raise() end
    end
    -- View opens the core they are on (Raids > Cores) above everything; with no core, their classic card.
    f.raidView:SetScript("OnClick", function()
        local CM2 = GuildOS.CoreManager
        local mineK = { [key] = true }
        for _, k in ipairs(GuildOS.GetLinkedChars and GuildOS:GetLinkedChars(key) or {}) do mineK[k] = true end
        local found
        if CM2 and CM2.GetSortedNames and GuildOS.OpenRaidPopup then
            for _, cname in ipairs(CM2:GetSortedNames()) do
                local ok, members = pcall(CM2.GetMembers, CM2, cname)
                if ok and type(members) == "table" then
                    for k, m in pairs(members) do
                        if mineK[k] and (type(m) ~= "table" or m.status ~= "bench") then found = cname; break end
                    end
                end
                if found then break end
            end
        end
        if found then
            if GuildOS.SelectCoreInPanel then GuildOS.SelectCoreInPanel(found) end
            local pop = GuildOS.OpenRaidPopup("cores")
            if pop then if GuildOS.coresPanelRefresh then pcall(GuildOS.coresPanelRefresh) end; return end
        end
        openClassic(false)
    end)
    -- alts
    local keys = GuildOS.GetLinkedChars and GuildOS:GetLinkedChars(key) or {}
    local alts = {}
    for _, k in ipairs(keys) do if k ~= key then alts[#alts + 1] = k end end
    for i, b in ipairs(f.altIcons) do
        local k = alts[i]
        b:SetShown(k ~= nil)
        if k then
            local m = GuildOS.db.members and GuildOS.db.members[k] or {}
            local an = k:match("^([^-]+)") or k
            local atc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[(m.class or ""):upper()]
            b.t:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
            if atc then b.t:SetTexCoord(atc[1], atc[2], atc[3], atc[4]) else b.t:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); b.t:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            local ar, ag, ab = GuildOS:GetClassColor(m.class)
            b.edge:SetColorTexture(ar or 0.75, ag or 0.58, ab or 0.32, 0.9)
            b.lv:SetText(m.level and tostring(m.level) or "")
            b.altName = an; b.tipText = an .. (m.level and ("  " .. m.level) or "") .. "\n" .. L["Click to open their card."]
        end
    end
    f.altNone:SetText(#alts == 0 and L["No linked characters."] or "")
    -- Linking: an officer for anyone, a member for their own characters (as the full card does).
    local myKey = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    local mine = (key == myKey)
    for _, k in ipairs(keys) do if k == myKey then mine = true end end
    local canLink = officer or mine
    f.altLink:SetShown(canLink); f.altManage:SetShown(canLink)
    if not f.altLink.tipSet then
        f.altLink.tipSet = true
        f.altLink:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Link Alt"], 1, 0.82, 0.2); GameTooltip:Show() end)
        f.altLink:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    f.altLink:SetScript("OnClick", function()
        local Plus = GuildOS.Market and GuildOS.Market.Plus
        if not (Plus and Plus.Prompt) then return end
        Plus.Prompt(L["Link an alt"], string.format(L["The name of a character to link to %s."], data.name), "", function(altName)
            altName = strtrim(altName or "")
            if altName == "" then return end
            local altKey = GuildOS:GetPlayerKey(altName, data.realm or GetRealmName())
            -- The alt joins the group's main: an alt cannot take alts, so link to its main instead.
            local mainKey = (GuildOS.db and GuildOS.db.altLinks or {})[key] or key
            if officer then
                if not GuildOS:LinkAlt(altKey, mainKey) then GuildOS:Print(string.format(L["Could not link %s."], altName)) end
            elseif GuildOS.AltAutoDetect then
                GuildOS.AltAutoDetect:LinkOwnAlts(mainKey, { altKey })
            end
            populateArt(data)
        end, 40, { names = function()
            -- guild members to predict from: mains only (anyone already linked as an alt is left out), and not this character
            local out, roster = {}, (GuildOS.EKO and GuildOS.EKO.Roster and GuildOS.EKO:Roster()) or {}
            local links = (GuildOS.db and GuildOS.db.altLinks) or {}
            local self = (data.name or ""):lower()
            for nm, m in pairs(roster) do
                local altKey = m.full and GuildOS:KeyOfRosterName(m.full)
                if nm:lower() ~= self and not (altKey and links[altKey]) then out[#out + 1] = nm end
            end
            return out
        end })
    end)
    f.altManage:SetScript("OnClick", function() GuildOS:ShowAltManager(data) end)
    if f.altManage.tipSet == nil then
        f.altManage.tipSet = true
        f.altManage:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(L["Set the main, unlink, or link alts for this character, in front of this card."], 1, 1, 1, true); GameTooltip:Show() end)
        f.altManage:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    MD.layout(hasTrial, officer)
    -- the card is tall: shrink it to fit a smaller screen
    local sh = UIParent:GetHeight() or 1080
    f:SetScale(math.min(1, (sh * 0.96) / 1000))
    f:Show(); f:Raise()
end

----------------------------------------------------------------------
-- Alts & Linked Characters on its own: the Manage button on the member card opens this, in front of the card.
-- It holds the linked characters (Set as main, Unlink), the link box and, on your own sheet, Detect my alts.
-- The same actions as the full card's Linked Characters section, with the same rules for who may take them.
----------------------------------------------------------------------
local AM = {}

function AM.btn(par, label, w, h, face, size)
    local Art = GuildOS.Art
    local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
    b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12)
    hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
    b.label = b:CreateFontString(nil, "OVERLAY")
    Art.SetSerif(b.label, size or 14, "", "serifBold")
    b.label:SetTextColor(0.98, 0.94, 0.85); b.label:SetShadowOffset(1, -1); b.label:SetShadowColor(0, 0, 0, 0.9)
    b.label:SetPoint("CENTER"); b.label:SetText(label)
    return b
end

local function afterChange()
    AM.refresh()
    if MD.f and MD.f:IsShown() and MD.data then populateArt(MD.data) end
end

function AM.row(f, i)
    local Art = GuildOS.Art
    local r = CreateFrame("Frame", nil, f); r:SetSize(f:GetWidth() - 48, 30)
    r.name = r:CreateFontString(nil, "OVERLAY")
    Art.SetSerif(r.name, 18, "", "serif"); r.name:SetTextColor(0.98, 0.94, 0.85)
    r.name:SetJustifyH("LEFT"); r.name:SetWidth(f:GetWidth() - 48 - 230)
    r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.unlink = AM.btn(r, L["Unlink"], 84, 26, "ld_btn_dark", 13)
    r.unlink:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.setMain = AM.btn(r, L["Set as main"], 120, 26, "ld_btn_dark", 13)
    r.setMain:SetPoint("RIGHT", r.unlink, "LEFT", -8, 0)
    r.unlink:SetScript("OnClick", function() AM.unlink(r.key) end)
    r.setMain:SetScript("OnClick", function() AM.setMain(r.key) end)
    return r
end

function AM.setMain(k)
    if GuildOS:IsOfficer() then GuildOS:SetMain(k)
    elseif GuildOS.AltAutoDetect then GuildOS.AltAutoDetect:SetOwnMain(k) end
    afterChange()
end

function AM.unlink(k)
    if GuildOS:IsOfficer() then GuildOS:UnlinkAlt(k)
    elseif GuildOS.AltAutoDetect then GuildOS.AltAutoDetect:UnlinkOwnAlt(k) end
    afterChange()
end

function AM.link()
    local f = AM.f
    if not (f and f.key) then return end
    local name = strtrim(f.linkBox:GetText() or "")
    if name == "" then return end
    local altKey = GuildOS:GetPlayerKey(name, f.data.realm or GetRealmName())
    local mainKey = GuildOS.AltRootOf((GuildOS.db and GuildOS.db.altLinks) or {}, f.key)
    local applied
    if GuildOS:IsOfficer() then
        applied = GuildOS:LinkAlt(altKey, mainKey)
        if not applied then GuildOS:Print(string.format(L["Could not link %s."], name)) end
    elseif GuildOS.AltAutoDetect then
        GuildOS.AltAutoDetect:LinkOwnAlts(mainKey, { altKey })
        applied = true
    end
    if applied then f.linkBox:SetText(""); f.linkBox:ClearFocus(); afterChange() end
end

function AM.build()
    local Art = GuildOS.Art
    local GOLD, HEAD = { 0.95, 0.78, 0.40 }, { 0.96, 0.84, 0.58 }
    local W = 580
    local f = CreateFrame("Frame", "OutlawOSAltManager", UIParent)
    f:SetSize(W, 380); f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true); f:SetClampedToScreen(true)
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
    solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
    Art.Panel(f)

    local em = f:CreateTexture(nil, "OVERLAY", nil, 5); em:SetTexture(Art.Tex("rp_emblem")); em:SetSize(92, 92); em:SetPoint("TOPLEFT", -12, 14)
    local brand = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(brand, 26, "", "serifBold")
    brand:SetTextColor(GOLD[1], GOLD[2], GOLD[3]); brand:SetShadowOffset(1, -1); brand:SetShadowColor(0, 0, 0, 0.9)
    brand:SetPoint("TOPLEFT", 100, -22); brand:SetText("OutlawOS")
    local bar = f:CreateTexture(nil, "ARTWORK"); bar:SetColorTexture(0.85, 0.66, 0.30, 0.9); bar:SetSize(2, 24)
    bar:SetPoint("LEFT", brand, "RIGHT", 14, 0)
    local sub = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(sub, 22, "", "serif")
    sub:SetTextColor(HEAD[1], HEAD[2], HEAD[3]); sub:SetShadowOffset(1, -1); sub:SetShadowColor(0, 0, 0, 0.9)
    sub:SetPoint("LEFT", bar, "RIGHT", 14, 0); sub:SetText(L["Alts & Linked Characters"])
    local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 100, -60); rule:SetPoint("TOPRIGHT", -16, -60)
    f.who = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(f.who, 15, "", "italic")
    f.who:SetTextColor(GOLD[1], GOLD[2], GOLD[3]); f.who:SetPoint("TOPLEFT", 26, -70)

    local x = CreateFrame("Button", nil, f); x:SetSize(34, 34); x:SetPoint("TOPRIGHT", -10, -10)
    local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
    local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
    x:SetScript("OnClick", function() f:Hide() end)

    f.rows = {}
    f.empty = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(f.empty, 14, "", "italic")
    f.empty:SetTextColor(0.80, 0.74, 0.62); f.empty:SetText(L["No alts linked yet. Link one below."])

    f.linkLbl = f:CreateFontString(nil, "OVERLAY"); Art.SetSerif(f.linkLbl, 16, "", "caps")
    f.linkLbl:SetTextColor(GOLD[1], GOLD[2], GOLD[3]); f.linkLbl:SetText(L["LINK AN ALT"])
    f.linkRule = f:CreateTexture(nil, "ARTWORK"); f.linkRule:SetColorTexture(0.85, 0.66, 0.30, 0.5); f.linkRule:SetHeight(1)
    f.linkRule:SetPoint("LEFT", f.linkLbl, "RIGHT", 12, 0); f.linkRule:SetPoint("RIGHT", f, "RIGHT", -24, 0)

    local box = CreateFrame("EditBox", nil, f)
    box:SetSize(W - 48 - 136, 32)
    local boxBg = box:CreateTexture(nil, "BACKGROUND"); boxBg:SetAllPoints(); boxBg:SetColorTexture(0.01, 0.015, 0.025, 0.95)
    local boxEdge = box:CreateTexture(nil, "BORDER"); boxEdge:SetColorTexture(0.85, 0.66, 0.30, 0.7)
    boxEdge:SetPoint("BOTTOMLEFT"); boxEdge:SetPoint("BOTTOMRIGHT"); boxEdge:SetHeight(1)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local t = box:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.45); t:SetPoint(e[1]); t:SetPoint(e[2])
        if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
    end
    Art.SetSerif(box, 15, "", "serif"); box:SetTextColor(0.98, 0.94, 0.85)
    box:SetTextInsets(8, 8, 0, 0); box:SetAutoFocus(false); box:SetMaxLetters(60)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function() AM.link() end)
    local ph = box:CreateFontString(nil, "OVERLAY"); Art.SetSerif(ph, 14, "", "italic")
    ph:SetTextColor(0.5, 0.45, 0.38); ph:SetPoint("LEFT", 8, 0); ph:SetText(L["Name of an alt to link to this member"])
    box:HookScript("OnTextChanged", function(self) ph:SetShown((self:GetText() or "") == "") end)
    f.linkBox = box

    f.linkBtn = AM.btn(f, "+  " .. L["Link alt"], 124, 34, "ld_btn_gold", 16)
    f.linkBtn.label:SetTextColor(0.12, 0.08, 0.03); f.linkBtn.label:SetShadowOffset(0, 0)
    f.linkBtn:SetScript("OnClick", function() AM.link() end)

    f.detect = AM.btn(f, "     " .. L["Detect my alts"], 180, 32, "ld_btn_dark", 15)
    local glass = f.detect:CreateTexture(nil, "ARTWORK"); glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    glass:SetVertexColor(0.98, 0.82, 0.45); glass:SetSize(18, 18); glass:SetPoint("LEFT", 14, -1)
    f.detect:SetScript("OnClick", function() if GuildOS.AltAutoDetect then GuildOS.AltAutoDetect:PromptNow() end end)

    table.insert(UISpecialFrames, "OutlawOSAltManager")
    f:Hide()
    return f
end

function AM.refresh()
    local f = AM.f
    if not (f and f.key) then return end
    local key = f.key
    local altLinks = (GuildOS.db and GuildOS.db.altLinks) or {}
    local mainKey = GuildOS.AltRootOf(altLinks, key)
    local list = GuildOS:GetLinkedChars(key)
    local myKey = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    f.who:SetText(string.format(L["Linked characters of %s"], f.data.name or key))

    for i, k in ipairs(list) do
        local r = f.rows[i]
        if not r then r = AM.row(f, i); f.rows[i] = r end
        r.key = k
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -(96 + (i - 1) * 34))
        r:Show()
        local nm = k:match("^([^-]+)") or k
        local isMain = (k == mainKey)
        local tagCol = isMain and "|cffe9bf63" or "|cffb0a890"
        local extra = (k == key) and ("   |cff9a9080" .. L["this card"] .. "|r") or ""
        r.name:SetText(nm .. "   " .. tagCol .. (isMain and L["main"] or L["alt"]) .. "|r" .. extra)
        r.setMain:SetShown(not isMain)
        r.unlink:SetShown(not isMain)
    end
    for i = #list + 1, #f.rows do f.rows[i]:Hide() end

    local n = #list
    local y = 96 + math.max(n, 1) * 34 + 8
    f.empty:ClearAllPoints(); f.empty:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -y)
    f.empty:SetShown(n <= 1)
    if n <= 1 then y = y + 26 end
    y = y + 10
    f.linkLbl:ClearAllPoints(); f.linkLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -y)
    y = y + 22
    f.linkBox:ClearAllPoints(); f.linkBox:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -y)
    f.linkBtn:ClearAllPoints(); f.linkBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -y + 1)
    y = y + 46
    local isSelf = (key == myKey)
    f.detect:SetShown(isSelf and GuildOS.AltAutoDetect ~= nil)
    if isSelf and GuildOS.AltAutoDetect then
        f.detect:ClearAllPoints(); f.detect:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -y)
        y = y + 40
    end
    f:SetHeight(y + 20)
end

function GuildOS:ShowAltManager(data)
    if not (data and data.name) then return end
    if not AM.f then AM.f = AM.build() end
    local f = AM.f
    local key = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
    local myKey = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    local mine = (key == myKey)
    for _, k in ipairs(GuildOS:GetLinkedChars(key)) do if k == myKey then mine = true end end
    if not (GuildOS:IsOfficer() or mine) then return end
    f.key, f.data = key, data
    f.linkBox:SetText("")
    AM.refresh()
    f:SetFrameLevel(200)
    f:Show(); f:Raise()
end

----------------------------------------------------------------------
-- The Outlaw core picker (the Add to which core? mockup): the crossed-swords crest (Media/core_crest), the
-- cores as framed buttons in two columns, a note, and Add to core / Cancel. Clicking a core selects it (gold);
-- Add to core sends it to opts.onPick. Used by the member card and the raid sign-up.
----------------------------------------------------------------------
function GuildOS:ShowCorePickerArt(opts)
    local Art = GuildOS.Art
    local CREAM, GOLD, INK = { 0.98, 0.94, 0.85 }, { 0.98, 0.82, 0.45 }, { 0.12, 0.08, 0.03 }
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(fs, size, "", kind or "serif")
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT")
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function btn(par, w, h, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex("ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, size, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER")
        function b:Gold(on)
            self.face:SetTexture(Art.Tex(on and "ld_btn_gold" or "ld_btn_dark"))
            local c = on and INK or CREAM
            self.label:SetTextColor(c[1], c[2], c[3]); self.label:SetShadowOffset(on and 0 or 1, on and 0 or -1)
        end
        return b
    end
    local f = MD.coreArt
    if not f then
        f = CreateFrame("Frame", "OutlawOSCorePicker", UIParent)
        f:SetSize(620, 560); f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        tinsert(UISpecialFrames, "OutlawOSCorePicker")
        local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8); solid:SetColorTexture(0.03, 0.05, 0.08, 1)
        solid:SetPoint("TOPLEFT", 6, -6); solid:SetPoint("BOTTOMRIGHT", -6, 6)
        Art.Panel(f)
        local crest = f:CreateTexture(nil, "OVERLAY", nil, 5); crest:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\core_crest")
        crest:SetSize(104, 104); crest:SetPoint("TOPLEFT", 14, -8)
        f.title = T(f, 34, GOLD, "serifBold"); f.title:SetPoint("TOPLEFT", 132, -40)
        local rule = f:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.55); rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", 120, -102); rule:SetPoint("TOPRIGHT", -24, -102)
        local x = CreateFrame("Button", nil, f); x:SetSize(36, 36); x:SetPoint("TOPRIGHT", -14, -14)
        local xt = x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture(Art.Tex("rp_close"))
        local xh = x:CreateTexture(nil, "HIGHLIGHT"); xh:SetAllPoints(); xh:SetTexture(Art.Tex("rp_close")); xh:SetBlendMode("ADD"); xh:SetAlpha(0.35)
        x:SetScript("OnClick", function() f:Hide() end)
        f.rule2 = f:CreateTexture(nil, "ARTWORK"); f.rule2:SetColorTexture(0.85, 0.66, 0.30, 0.55); f.rule2:SetHeight(1)
        f.gem = f:CreateTexture(nil, "OVERLAY"); f.gem:SetTexture(Art.Tex("bullet_gold")); f.gem:SetSize(14, 14)
        f.note = T(f, 17, CREAM, "italic", "CENTER"); f.note:SetWidth(540); f.note:SetWordWrap(true)
        f.ok = btn(f, 256, 50, 22); f.ok:Gold(true)
        f.cancel = btn(f, 220, 50, 22); f.cancel.label:SetText(L["Cancel"])
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        f.ok:SetScript("OnClick", function()
            if not f.sel then return end
            local core, fn = f.sel, f.onPick
            f:Hide()
            if fn then GuildOS:SafeCall(fn, core) end
        end)
        f.btns = {}
        MD.coreArt = f
    end
    local names = opts.names or {}
    f.title:SetText(opts.title or "Add to which core?")
    f.ok.label:SetText(opts.okText or "Add to core")
    f.note:SetText(opts.note or "")
    f.onPick, f.sel = opts.onPick, nil
    local cols = #names > 3 and 2 or 1
    local rows = math.ceil(#names / cols)
    local bw, bh, gap = cols == 2 and 270 or 400, 50, 12
    local x0 = (620 - (cols * bw + (cols - 1) * 16)) / 2
    local function paint()
        for _, b in ipairs(f.btns) do b:Gold(b.core ~= nil and b.core == f.sel) end
        f.ok:SetEnabled(f.sel ~= nil); f.ok:SetAlpha(f.sel and 1 or 0.5)
    end
    for i, core in ipairs(names) do
        local b = f.btns[i]
        if not b then b = btn(f, bw, bh, 21); f.btns[i] = b end
        b:SetSize(bw, bh)
        b.core = core; b.label:SetText(core)
        if core == opts.current then b.label:SetText(core .. "  (now)") end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x0 + math.floor((i - 1) / rows) * (bw + 16), -122 - ((i - 1) % rows) * (bh + gap))
        b:SetScript("OnClick", function() f.sel = core; paint() end)
        b:SetScript("OnDoubleClick", function() f.sel = core; paint(); f.ok:Click() end)
        b:Show()
    end
    for i = #names + 1, #f.btns do f.btns[i]:Hide(); f.btns[i].core = nil end
    local y = 122 + rows * (bh + gap) + 14
    f.rule2:ClearAllPoints(); f.rule2:SetPoint("TOPLEFT", 40, -y); f.rule2:SetPoint("TOPRIGHT", -40, -y)
    f.gem:ClearAllPoints(); f.gem:SetPoint("CENTER", f.rule2, "CENTER")
    f.note:ClearAllPoints(); f.note:SetPoint("TOP", f, "TOP", 0, -(y + 22))
    local nh = math.max(20, math.ceil(f.note:GetStringHeight() or 20))
    y = y + 22 + nh + 24
    f.ok:ClearAllPoints(); f.ok:SetPoint("TOPLEFT", 50, -y)
    f.cancel:ClearAllPoints(); f.cancel:SetPoint("TOPRIGHT", -50, -y)
    f:SetHeight(y + 50 + 30)
    paint()
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true); f:SetFrameLevel(300)
    f:Show(); f:Raise()
    return f
end

MD.populate = populateArt

GuildOS.Dialogs = GuildOS.Dialogs or {}
GuildOS.Dialogs["OUTLAWOS_MD_PROMOTE"] = {
    text = "%s", button1 = L["Promote"], button2 = L["Cancel"],
    OnAccept = function(_, name)
        if type(name) == "string" and GuildPromote then GuildPromote(name) end
        C_Timer.After(1, function() if MD.data and MD.f and MD.f:IsShown() then populateArt(MD.data) end end)
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

function GuildOS:ShowMemberDetail(memberData)
    if not memberData then return end
    if artOn() then
        local ok, err = pcall(populateArt, memberData)
        if ok then return end
        GuildOS:Print("Member card: " .. tostring(err))
    end
    return classicShow(self, memberData)
end

----------------------------------------------------------------------
-- Right-click a guildmate's name (chat, a unit frame, the friends list) > "OutlawOS: Member details" opens their
-- member card. Added through the client's own menu API (Menu.ModifyMenu), which is the supported way to add a line
-- to those menus without tainting them, so a client without it simply has no extra line. The line only appears
-- for someone on this guild's roster.
----------------------------------------------------------------------
do
    local MENU_TAGS = {
        "MENU_UNIT_PLAYER", "MENU_UNIT_FRIEND", "MENU_UNIT_FRIEND_OFFLINE", "MENU_UNIT_GUILD", "MENU_UNIT_GUILD_OFFLINE",
        "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID", "MENU_UNIT_OTHERPLAYER", "MENU_UNIT_TARGET",
        "MENU_UNIT_FOCUS", "MENU_UNIT_COMMUNITIES_GUILD_MEMBER", "MENU_UNIT_COMMUNITIES_MEMBER", "MENU_UNIT_CHAT_ROSTER",
        "MENU_UNIT_BN_FRIEND", "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_SELF",
    }

    local function openCard(name, server)
        local rec = GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(name, server ~= "" and server or nil)
        if not rec then
            GuildOS:Print(tostring(name) .. " is not on the guild roster, so there is no card to show.")
            return
        end
        GuildOS:ShowMemberDetail(rec)
        if GuildOS.DetailFrame then GuildOS.DetailFrame:SetFrameStrata("FULLSCREEN_DIALOG"); GuildOS.DetailFrame:Raise() end
    end

    local function addLine(_, rootDescription, contextData)
        local ok = pcall(function()
            local name = contextData and (contextData.name or (contextData.unit and UnitName(contextData.unit)))
            if type(name) ~= "string" or name == "" then return end
            local server = contextData.server
            if not (GuildOS.GetMemberRecord and GuildOS:GetMemberRecord(name, server ~= "" and server or nil)) then return end
            rootDescription:CreateDivider()
            rootDescription:CreateButton("OutlawOS: Member details", function() openCard(name, server) end)
            -- Report a guildmate to the officers (Modules/Reports.lua). Not on yourself.
            local me = UnitName and UnitName("player")
            if GuildOS.Reports and GuildOS.Reports.OpenDialog and (name:match("^([^%-]+)") or name) ~= me then
                rootDescription:CreateButton("OutlawOS: Report member", function() GuildOS.Reports:OpenDialog(name) end)
            end
        end)
        return ok
    end

    if Menu and Menu.ModifyMenu then
        for _, tag in ipairs(MENU_TAGS) do pcall(Menu.ModifyMenu, tag, addLine) end
    end
end
