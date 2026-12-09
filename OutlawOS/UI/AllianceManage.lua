----------------------------------------------------------------------
-- OutlawOS - Alliance > Manage
-- Two columns of cards once the guild is in an alliance:
--   left : the guilds (with Remove), invites and what became of them, recent changes
--   right: ambassadors, the self-join code, ignored guilds, the channel, the danger zone
-- A banner on top says which mode the guild is in. With no alliance (or for a non-officer) the old
-- screen (join / ask / found) is shown instead; AlliancePanel hands it in as `fallback`.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local UI = GuildOS.UI
local X = {}
GuildOS.AllianceManageUI = X

local base = GuildOS.Colors or {}
local function col(r, g, b) return { r = r, g = g, b = b } end
local C = setmetatable({
    ok = col(0.37, 0.83, 0.37), warn = col(0.94, 0.75, 0.25), danger = col(1, 0.42, 0.29),
    gold = col(1, 0.82, 0.3), text = col(0.92, 0.92, 0.92), textSoft = col(0.75, 0.77, 0.8),
    textDim = col(0.58, 0.6, 0.64), well = col(0.06, 0.07, 0.1), line = col(0.2, 0.22, 0.28),
}, { __index = function(_, k) return base[k] end })
for _, k in ipairs({ "ok", "warn", "danger", "gold", "text", "textSoft", "textDim", "well", "line" }) do
    if type(base[k]) == "table" and base[k].r then rawset(C, k, base[k]) end
end

local WHITE = "Interface\\Buttons\\WHITE8x8"
local function ALLY() return GuildOS.Alliance end
local function LINK() return GuildOS.AllianceLink end

-- Enable or disable a button or a box with the calls every client has.
local function on(w, v)
    if v then
        if w.Enable then w:Enable() elseif w.SetEnabled then w:SetEnabled(true) end
    else
        if w.Disable then w:Disable() elseif w.SetEnabled then w:SetEnabled(false) end
    end
end
local function ago(t) return (t and GuildOS.TimeAgo) and GuildOS:TimeAgo(t) or (t and date("%m-%d %H:%M", t)) or "never" end
local function hex(c) return string.format("%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
local function colored(c, s) return "|cff" .. hex(c) .. s .. "|r" end
local function short(n) return (tostring(n or ""):match("^([^-]+)")) or "" end

local function copyBox(text)
    local PX = GuildOS.AlliancePlusUI
    if PX and PX.copyBox then PX.copyBox(text) end
end

local function registerDialogs()
    if not GuildOS.Dialogs or GuildOS.Dialogs["GUILDOS_ALLY_RUN"] then return end
    GuildOS.Dialogs["GUILDOS_ALLY_RUN"] = {
        text = "%s", button1 = "Yes", button2 = "Cancel",
        OnAccept = function(self) local d = self and self.data; if d and d.run then d.run() end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

-- A line of text with a fixed width, so its height is known the moment it is set.
local function wrapped(parent, size, color)
    local fs = UI:CreateText(parent, "", size or 11, color.r, color.g, color.b)
    fs:SetJustifyH("LEFT"); fs:SetJustifyV("TOP"); fs:SetWordWrap(true)
    return fs
end
local function setWrapped(fs, text, w, x, y, parent)
    fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    fs:SetWidth(math.max(80, w)); fs:SetText(text or "")
    local h = (text and text ~= "") and (fs:GetStringHeight() or 14) or 0
    fs:SetShown(text ~= nil and text ~= "")
    return h
end

local function mkCard(parent, title, red)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.55)
    local e = red and C.danger or C.line
    f:SetBackdropBorderColor(e.r, e.g, e.b, red and 0.8 or 1)
    f.title = UI:CreateText(f, title or "", 13, red and C.danger.r or 1, red and C.danger.g or 0.9, red and C.danger.b or 0.6)
    f.title:SetPoint("TOPLEFT", 12, -10)
    return f
end

local function rowBg(r) r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints() end
local function stripe(r, i) r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.045 or 0.02) end

function X.Build(panel, fallback)
    registerDialogs()

    ------------------------------------------------------------------
    -- With no alliance: the old screen (join, ask, found). It lives in its own frame.
    ------------------------------------------------------------------
    local old = CreateFrame("Frame", nil, panel)
    old:SetAllPoints()
    local oldRefresh = fallback and fallback(old) or nil
    local nf = CreateFrame("Frame", nil, panel)
    nf:SetAllPoints()

    ------------------------------------------------------------------
    -- Banner and result line
    ------------------------------------------------------------------
    local banner = mkCard(nf, "", false)
    banner:SetPoint("TOPLEFT", 0, 0); banner:SetPoint("TOPRIGHT", 0, 0); banner:SetHeight(64)
    local modeFS = UI:CreateText(banner, "", 13, 1, 0.9, 0.6); modeFS:SetPoint("TOPLEFT", 12, -9)
    local modeTxt = wrapped(banner, 11, C.textSoft)
    local resultFS = wrapped(nf, 11, C.textDim)
    resultFS:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 2, -5); resultFS:SetPoint("TOPRIGHT", nf, "TOPRIGHT", -4, 0)
    resultFS:SetHeight(16); resultFS:SetWordWrap(false)
    local COLTOP = 90

    local function say(ok, okMsg, err)
        local msg = ok and okMsg or err
        if not msg or msg == "" then return end
        resultFS:SetText((ok and colored(C.ok, "\226\156\147 ") or colored(C.danger, "\226\128\162 ")) .. msg)
        GuildOS:Print(msg)
    end

    ------------------------------------------------------------------
    -- Two scrolling columns
    ------------------------------------------------------------------
    local function column(anchor)
        local sc, content = UI:CreateScrollFrame(nf, nil)
        if anchor == "L" then
            sc:SetPoint("TOPLEFT", nf, "TOPLEFT", 0, -COLTOP); sc:SetPoint("BOTTOMRIGHT", nf, "BOTTOM", -7, 0)
        else
            sc:SetPoint("TOPLEFT", nf, "TOP", 7, -COLTOP); sc:SetPoint("BOTTOMRIGHT", nf, "BOTTOMRIGHT", 0, 0)
        end
        if UI.BindScrollChildWidth then UI:BindScrollChildWidth(sc, content) else content:SetWidth(400) end
        content:SetHeight(800)
        return sc, content
    end
    local scL, L = column("L")
    local scR, R = column("R")
    local function colW()
        local w = (panel:GetWidth() or 0)
        if w < 200 then w = 900 end
        return math.floor((w - 14) / 2) - 22      -- minus the scrollbar
    end

    ------------------------------------------------------------------
    -- Names that complete as you type: one popup for every box on the screen.
    ------------------------------------------------------------------
    local sugg = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    sugg:SetFrameStrata("TOOLTIP"); sugg:SetToplevel(true)
    sugg:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    sugg:SetBackdropColor(0.04, 0.05, 0.08, 0.98); sugg:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
    sugg:Hide()
    local sBtns, sList, sBox, sPick = {}, {}, nil, nil
    local function hideSugg() sugg:Hide(); sBox = nil end
    local function pickSugg(it)
        local box, fn = sBox, sPick
        hideSugg()
        if box then box:SetText(it.text) end
        if fn then fn(it) end
    end
    local function showSugg(box, provider, onPick)
        local q = (box:GetText() or ""):lower()
        if #q < 1 then hideSugg(); return end
        sList = {}
        local ok, items = pcall(provider)
        for _, it in ipairs(ok and items or {}) do
            local low = it.text:lower()
            if low ~= q and low:find(q, 1, true) then sList[#sList + 1] = it end
            if #sList >= 6 then break end
        end
        if #sList == 0 then hideSugg(); return end
        sBox, sPick = box, onPick
        sugg:ClearAllPoints(); sugg:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -1)
        sugg:SetWidth(math.max(260, box:GetWidth() or 260))
        for i, it in ipairs(sList) do
            local b = sBtns[i]
            if not b then
                b = CreateFrame("Button", nil, sugg); b:SetHeight(22)
                b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22); b:SetPoint("RIGHT", sugg, "RIGHT", -4, 0)
                b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.9, 0.5, 0.15)
                b.fs = UI:CreateText(b, "", 12, 1, 1, 1); b.fs:SetPoint("LEFT", 6, 0); b.fs:SetJustifyH("LEFT")
                b.sub = UI:CreateText(b, "", 10, 0.6, 0.62, 0.66); b.sub:SetPoint("RIGHT", -6, 0); b.sub:SetJustifyH("RIGHT")
                b:SetScript("OnClick", function(self) pickSugg(self.it) end)
                sBtns[i] = b
            end
            b.it = it; b.fs:SetText(it.text); b.sub:SetText(it.sub or ""); b:Show()
        end
        for i = #sList + 1, #sBtns do sBtns[i]:Hide() end
        sugg:SetHeight(8 + #sList * 22); sugg:Show(); sugg:Raise()
    end
    -- `act` runs on Enter when nothing is being completed; `changed` after typing.
    local function attach(box, provider, act, onPick, changed)
        box:HookScript("OnTextChanged", function(self, user)
            if user then showSugg(self, provider, onPick) end
            if changed then changed(user) end
        end)
        box:HookScript("OnEditFocusLost", function()
            C_Timer.After(0.15, function() if sBox == box and not box:HasFocus() then hideSugg() end end)
        end)
        box:SetScript("OnTabPressed", function(self) if sBox == self and sList[1] then pickSugg(sList[1]) end end)
        box:SetScript("OnEnterPressed", function(self)
            if sBox == self and sList[1] then pickSugg(sList[1]) else hideSugg(); if act then act() end end
        end)
        box:SetScript("OnEscapePressed", function(self) hideSugg(); self:ClearFocus() end)
    end
    panel:HookScript("OnHide", hideSugg)

    -- Characters the addon knows (own guild and allied), for the Invite and Add boxes.
    local function directory(ownOnly, otherOnly)
        local AP = GuildOS.AlliancePlus
        local rows = (AP and AP.Directory and AP.Directory()) or {}
        local mine = ALLY() and ALLY():MyGuildName()
        local out = {}
        for _, r in ipairs(rows) do
            if r.name and ((ownOnly and r.guild == mine) or (otherOnly and r.guild ~= mine) or (not ownOnly and not otherOnly)) then
                out[#out + 1] = { text = r.name, sub = (r.guild ~= mine and r.guild) or r.rank, row = r }
            end
        end
        table.sort(out, function(a, b) return a.text:lower() < b.text:lower() end)
        return out
    end
    local function findChar(name)
        local AP = GuildOS.AlliancePlus
        local want = short(name):lower()
        if want == "" then return nil end
        for _, r in ipairs((AP and AP.Directory and AP.Directory()) or {}) do
            if r.name and r.name:lower() == want then return r end
        end
    end

    ------------------------------------------------------------------
    -- LEFT 1: the guilds
    ------------------------------------------------------------------
    local cG = mkCard(L, "")
    local gRows = {}
    local gNote = wrapped(cG, 10, C.textDim)
    local function gRow(i)
        if gRows[i] then return gRows[i] end
        local r = CreateFrame("Frame", nil, cG); r:SetHeight(38); rowBg(r)
        r.name = UI:CreateText(r, "", 12, C.text.r, C.text.g, C.text.b); r.name:SetPoint("TOPLEFT", 8, -4); r.name:SetJustifyH("LEFT")
        r.info = UI:CreateText(r, "", 10, C.textDim.r, C.textDim.g, C.textDim.b); r.info:SetPoint("TOPLEFT", 8, -21); r.info:SetPoint("TOPRIGHT", -90, -21); r.info:SetJustifyH("LEFT"); r.info:SetWordWrap(false)
        r.rm = UI:CreateButton(r, "Remove", 74, 22); r.rm:SetPoint("RIGHT", -6, 0)
        if UI.SetButtonVariant then UI:SetButtonVariant(r.rm, "danger") end
        gRows[i] = r
        return r
    end

    ------------------------------------------------------------------
    -- LEFT 2: invite a guild, and what became of the invites
    ------------------------------------------------------------------
    local cI = mkCard(L, "Invite a guild")
    local iNote = wrapped(cI, 11, C.textSoft)
    local iBox = UI:CreateInput(cI, 240, 24, { placeholder = "Officer's character name", max = 40 })
    iBox:SetHeight(26)
    local iBtn = UI:CreateButton(cI, "Invite", 90, 26)
    local iPrev = wrapped(cI, 10, C.textDim)
    local iRows = {}
    local iWhy = wrapped(cI, 10, C.textDim)
    local function iRow(i)
        if iRows[i] then return iRows[i] end
        local r = CreateFrame("Frame", nil, cI); r:SetHeight(26); rowBg(r)
        r.fs = UI:CreateText(r, "", 11, C.text.r, C.text.g, C.text.b); r.fs:SetPoint("LEFT", 8, 0); r.fs:SetJustifyH("LEFT"); r.fs:SetWordWrap(false)
        r.cancel = UI:CreateButton(r, "Clear", 56, 20); r.cancel:SetPoint("RIGHT", -4, 0)
        r.again = UI:CreateButton(r, "Resend", 64, 20); r.again:SetPoint("RIGHT", r.cancel, "LEFT", -4, 0)
        r.fs:SetPoint("RIGHT", r.again, "LEFT", -6, 0)
        iRows[i] = r
        return r
    end

    ------------------------------------------------------------------
    -- LEFT 3: recent changes
    ------------------------------------------------------------------
    local cH = mkCard(L, "Recent changes")
    local hRows = {}
    local hNone = wrapped(cH, 11, C.textDim)
    local function hRow(i)
        if hRows[i] then return hRows[i] end
        local r = CreateFrame("Frame", nil, cH); r:SetHeight(22); rowBg(r)
        r.fs = UI:CreateText(r, "", 11, C.text.r, C.text.g, C.text.b); r.fs:SetPoint("LEFT", 8, 0); r.fs:SetPoint("RIGHT", -6, 0)
        r.fs:SetJustifyH("LEFT"); r.fs:SetWordWrap(false)
        hRows[i] = r
        return r
    end

    ------------------------------------------------------------------
    -- RIGHT 1: ambassadors
    ------------------------------------------------------------------
    local cA = mkCard(R, "Ambassadors of this guild")
    local aNote = wrapped(cA, 11, C.textSoft)
    local aRows = {}
    local aWarn = wrapped(cA, 11, C.warn)
    local aBox = UI:CreateInput(cA, 240, 24, { placeholder = "Add: a member of this guild", max = 40 }); aBox:SetHeight(26)
    local aBtn = UI:CreateButton(cA, "Add", 90, 26)
    local aClaim = UI:CreateButton(cA, "Claim ambassador", 170, 26)
    local aWhy = wrapped(cA, 10, C.textDim)
    local function aRow(i)
        if aRows[i] then return aRows[i] end
        local r = CreateFrame("Frame", nil, cA); r:SetHeight(26); rowBg(r)
        r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(8, 8); r.dot:SetPoint("LEFT", 8, 0)
        r.fs = UI:CreateText(r, "", 12, C.text.r, C.text.g, C.text.b); r.fs:SetPoint("LEFT", 24, 0); r.fs:SetJustifyH("LEFT"); r.fs:SetWordWrap(false)
        r.rm = UI:CreateButton(r, "Remove", 74, 20); r.rm:SetPoint("RIGHT", -4, 0)
        r.fs:SetPoint("RIGHT", r.rm, "LEFT", -6, 0)
        aRows[i] = r
        return r
    end

    ------------------------------------------------------------------
    -- RIGHT 2: the self-join code
    ------------------------------------------------------------------
    local cJ = mkCard(R, "Self-join code")
    local jNote = wrapped(cJ, 10, C.textDim)
    local jFS = UI:CreateText(cJ, "", 14, C.text.r, C.text.g, C.text.b)
    local jShow = UI:CreateButton(cJ, "Show", 64, 24)
    local jCopy = UI:CreateButton(cJ, "Copy", 64, 24)
    local reveal = false

    ------------------------------------------------------------------
    -- RIGHT 3: ignored guilds
    ------------------------------------------------------------------
    local cB = mkCard(R, "Ignored guilds (only you)")
    local bBox = UI:CreateInput(cB, 240, 24, { placeholder = "Guild name", max = 40 }); bBox:SetHeight(26)
    local bBtn = UI:CreateButton(cB, "Ignore", 90, 26)
    local bNote = wrapped(cB, 10, C.textDim)
    local bRows = {}
    local function bRow(i)
        if bRows[i] then return bRows[i] end
        local r = CreateFrame("Frame", nil, cB); r:SetHeight(24); rowBg(r)
        r.fs = UI:CreateText(r, "", 11, C.text.r, C.text.g, C.text.b); r.fs:SetPoint("LEFT", 8, 0); r.fs:SetJustifyH("LEFT")
        r.un = UI:CreateButton(r, "Unblock", 70, 20); r.un:SetPoint("RIGHT", -4, 0)
        r.fs:SetPoint("RIGHT", r.un, "LEFT", -6, 0)
        bRows[i] = r
        return r
    end

    ------------------------------------------------------------------
    -- RIGHT 4: the channel
    ------------------------------------------------------------------
    local cC = mkCard(R, "Alliance chat")
    local cNote = wrapped(cC, 10, C.textDim)
    local cBtn = UI:CreateButton(cC, "Alliance chat: on", 160, 26)
    local cMod = UI:CreateButton(cC, "Give ambassadors channel moderation", 260, 26)
    local cWhy = wrapped(cC, 10, C.textDim)

    ------------------------------------------------------------------
    -- RIGHT 5: danger zone
    ------------------------------------------------------------------
    local cD = mkCard(R, "Danger zone", true)
    local dNote = wrapped(cD, 10, C.textDim)
    local dCode = UI:CreateButton(cD, "New self-join code", 170, 26)
    local dLeave = UI:CreateButton(cD, "Leave the alliance", 170, 26)
    local dWhy = wrapped(cD, 10, C.textDim)
    if UI.SetButtonVariant then UI:SetButtonVariant(dCode, "danger"); UI:SetButtonVariant(dLeave, "danger") end

    ------------------------------------------------------------------
    -- Actions
    ------------------------------------------------------------------
    local refresh

    local function doInvite()
        local target = strtrim(iBox:GetText() or "")
        if target == "" then say(false, nil, "Type the character name of an officer of that guild first.") return end
        local ok, err = ALLY():Invite(target)
        say(ok, "Invite sent to " .. short(target) .. ". Waiting for an answer.", err)
        if ok then iBox:SetText("") end
        refresh()
    end
    iBtn:SetScript("OnClick", doInvite)
    attach(iBox, function() return directory(false, true) end, doInvite, nil, function() refresh() end)

    local function doAddAmb()
        local who = strtrim(aBox:GetText() or "")
        local ok, err = ALLY():AddAmbassador(who)
        say(ok, short(who) .. " is now an ambassador.", err)
        if ok then aBox:SetText("") end
        refresh()
    end
    aBtn:SetScript("OnClick", doAddAmb)
    attach(aBox, function() return directory(true, false) end, doAddAmb)
    aClaim:SetScript("OnClick", function()
        local ok, err = ALLY():ClaimAmbassador()
        say(ok, "You are now an ambassador of this guild.", err)
        refresh()
    end)

    local function guildNames()
        local out, seen = {}, {}
        local function add(g, sub) if g and g ~= "" and not seen[g] then seen[g] = true; out[#out + 1] = { text = g, sub = sub } end end
        local link = LINK()
        if link and link.KnownGuilds then for _, g in ipairs(link:KnownGuilds()) do add(g) end end
        return out
    end
    local function doBlock()
        local g = strtrim(bBox:GetText() or "")
        if g == "" then say(false, nil, "Type the guild name first.") return end
        local ok, err = ALLY():Block(g)
        say(ok, g .. " is ignored on this computer.", err)
        if ok then bBox:SetText("") end
        refresh()
    end
    bBtn:SetScript("OnClick", doBlock)
    attach(bBox, guildNames, doBlock)

    jShow:SetScript("OnClick", function() reveal = not reveal; refresh() end)
    jCopy:SetScript("OnClick", function() local t = ALLY():JoinToken(); if t then copyBox(t) end end)

    cBtn:SetScript("OnClick", function()
        local chat = GuildOS.AllianceChat
        if not chat then return end
        chat:SetEnabled(not chat:Prefs().chat)
        refresh()
    end)
    cMod:SetScript("OnClick", function()
        local n = GuildOS.AllianceChat and GuildOS.AllianceChat:PromoteAmbassadors() or 0
        if n > 0 then say(true, string.format("Asked the server to promote %d ambassador(s).", n))
        else say(false, nil, "Only the channel owner can do that.") end
    end)

    dCode:SetScript("OnClick", function()
        GuildOS:ShowDialog("GUILDOS_ALLY_RUN",
            "Make a new self-join code?\n\nThe old code stops working at once. Any guild that was about to use it has to be given the new one.",
            nil, { run = function()
                local ok, res = ALLY():RegenerateCode()
                say(ok, "New self-join code: " .. tostring(res), res)
                refresh()
            end })
    end)
    dLeave:SetScript("OnClick", function()
        local pact = ALLY():Get()
        GuildOS:ShowDialog("GUILDOS_ALLY_LEAVE",
            "Leave " .. tostring(pact and (pact.name or pact.tag) or "the alliance") .. "?\n\nYour guild stops sharing and receiving: the alliance chat, the calendar, the raids and the members lists all go away here. The other guilds are told. You can be invited again.",
            nil, { after = function() refresh() end })
    end)

    ------------------------------------------------------------------
    -- Drawing
    ------------------------------------------------------------------
    local function stack(content, list)
        local y = 0
        for _, c in ipairs(list) do
            if c:IsShown() then
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y); c:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
                y = y + c:GetHeight() + 10
            end
        end
        content:SetHeight(math.max(50, y))
    end

    -- Guilds (5, 6)
    local function paintGuilds(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local n = #sum.guilds
        cG.title:SetText("Guilds in the alliance  (" .. n .. ")")
        local canRemove = (not link) and isOwner and canAdmin
        for i, g in ipairs(sum.guilds) do
            local r = gRow(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", cG, "TOPLEFT", 12, -34 - (i - 1) * 40); r:SetPoint("RIGHT", cG, "RIGHT", -12, 0)
            stripe(r, i)
            local tags = {}
            if g.isOwner and not link then tags[#tags + 1] = colored(C.gold, "founder") end
            if g.isMine then tags[#tags + 1] = colored(C.ok, "this guild") end
            r.name:SetText(g.name .. (#tags > 0 and ("   " .. table.concat(tags, "  ")) or ""))
            local bits = { g.members .. " members", g.seen .. " online" }
            if not link then
                local amb = {}
                for k = 1, math.min(2, #g.ambassadors) do amb[#amb + 1] = g.ambassadors[k] end
                if #amb > 0 then bits[#bits + 1] = "ambassadors: " .. table.concat(amb, ", ") .. (#g.ambassadors > 2 and (" +" .. (#g.ambassadors - 2)) or "") end
            end
            bits[#bits + 1] = g.isMine and "live" or ("synced " .. (g.ts and ago(g.ts) or "never"))
            r.info:SetText(table.concat(bits, "   -   "))
            local showRm = canRemove and not g.isMine
            r.rm:SetShown(showRm)
            r.rm:SetScript("OnClick", function()
                GuildOS:ShowDialog("GUILDOS_ALLY_REMOVE",
                    "Remove " .. g.name .. " from the alliance?\n\nThey stop getting this alliance's data and chat, and the other guilds are told. They can be invited again.",
                    nil, { guild = g.name, after = function() refresh() end })
            end)
            r:Show()
        end
        for i = n + 1, #gRows do gRows[i]:Hide() end
        local gNoteText
        if link then gNoteText = "Guilds are added and removed in Setup (the alliance code)."
        elseif not isOwner then gNoteText = "Only the founding guild (" .. tostring(pact.owner) .. ") can remove another guild."
        elseif not canAdmin then gNoteText = "Only an ambassador can remove a guild." end
        local gh = setWrapped(gNote, gNoteText, IW, 12, 38 + n * 40, cG)
        cG:SetHeight(44 + n * 40 + gh + 4)

    end

    -- Invites (4, 7, 10, 12, 20)
    local function paintInvites(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local y
        local invs = (not link) and ally:Invites() or {}
        y = 34
        if link then
            iBox:Hide(); iBtn:Hide(); iPrev:Hide()
            y = y + setWrapped(iNote, "In code mode a guild joins by applying (Alliance > Applications) or by being sent the alliance code (Setup > Send to other guilds). There are no invites.", IW, 12, y, cI) + 8
            for _, r in ipairs(iRows) do r:Hide() end
            iWhy:Hide()
        else
            iBox:Show(); iBtn:Show()
            y = y + setWrapped(iNote, "Type the name of any officer of that guild. They get a prompt and must accept.", IW, 12, y, cI) + 6
            iBox:ClearAllPoints(); iBox:SetPoint("TOPLEFT", cI, "TOPLEFT", 12, -y)
            iBtn:ClearAllPoints(); iBtn:SetPoint("LEFT", iBox, "RIGHT", 8, 0)
            on(iBox, canAdmin); on(iBtn, canAdmin and strtrim(iBox:GetText() or "") ~= "")
            y = y + 32
            local typed = strtrim(iBox:GetText() or "")
            local prev
            if typed ~= "" then
                local r = findChar(typed)
                if r then
                    if r.guild == mine then prev = colored(C.warn, "That is a member of your own guild.")
                    elseif ally:IsMemberGuild(r.guild) then prev = colored(C.warn, r.name .. " is in " .. r.guild .. ", which is already in the alliance.")
                    else prev = r.name .. ": " .. tostring(r.guild) .. (r.rank and (", " .. r.rank) or "") .. (r.online and ", online" or ", offline") end
                else
                    prev = "Not seen in the alliance directory yet. The invite still works if they are online, an officer and run OutlawOS."
                end
            end
            y = y + setWrapped(iPrev, prev, IW, 12, y - 2, cI)
            if prev then y = y + 4 end
            for i, v in ipairs(invs) do
                if i > 6 then break end
                local r = iRow(i)
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", cI, "TOPLEFT", 12, -y); r:SetPoint("RIGHT", cI, "RIGHT", -12, 0)
                stripe(r, i)
                local st = v.state == "joined" and colored(C.ok, "Joined: " .. tostring(v.guild))
                    or (v.state == "noanswer" and colored(C.warn, "No answer. They must be online, an officer, and run OutlawOS.") or colored(C.textSoft, "Waiting for an answer"))
                r.fs:SetText(v.name .. "   -   " .. st .. "   " .. colored(C.textDim, ago(v.at)))
                r.again:SetShown(v.state ~= "joined"); on(r.again, canAdmin)
                r.again:SetScript("OnClick", function()
                    local ok, err = ally:Invite(v.name)
                    say(ok, "Invite sent again to " .. v.name .. ".", err); refresh()
                end)
                r.cancel.label:SetText(v.state == "joined" and "Clear" or "Cancel")
                r.cancel:SetScript("OnClick", function() ally:CancelInvite(v.name); refresh() end)
                r:Show(); y = y + 28
            end
            for i = math.min(#invs, 6) + 1, #iRows do iRows[i]:Hide() end
            y = y + 2
            local why = (not canAdmin) and "Only an alliance ambassador can invite." or nil
            local wh = setWrapped(iWhy, why, IW, 12, y, cI)
            y = y + wh
        end
        cI:SetHeight(y + 12)

    end

    -- Recent changes (9)
    local function paintRecent(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local y
        local log = ally:ChangeLog()
        local shown = math.min(#log, 8)
        for i = 1, shown do
            local e = log[i]
            local r = hRow(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", cH, "TOPLEFT", 12, -34 - (i - 1) * 24); r:SetPoint("RIGHT", cH, "RIGHT", -12, 0)
            stripe(r, i)
            r.fs:SetText(colored(C.textDim, date("%b %d %H:%M", e.at or 0)) .. "   " .. tostring(e.text) .. "   " .. colored(C.textDim, "by " .. tostring(e.who or "?")))
            r:Show()
        end
        for i = shown + 1, #hRows do hRows[i]:Hide() end
        local hh = setWrapped(hNone, shown == 0 and "Nothing yet. Invites, removals, blocks, ambassadors and code changes made here are listed." or nil, IW, 12, 36, cH)
        cH:SetHeight(shown == 0 and (46 + hh) or (40 + shown * 24))

    end

    -- Ambassadors (13, 14, 15, 20)
    local function paintAmbassadors(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local y
        local list = (entry and entry.ambassadors) or {}
        local vacancy = (not link) and ally._CanClaimAmbassador(list, ally:_GuildRosterShortSet())
        local meShort = short(GuildOS.Compat.PlayerName() or ""):lower()
        y = 34
        if link then
            y = y + setWrapped(aNote, "There are no ambassadors in code mode. Every officer of this guild can speak for it: approve applications, save the code, post.", IW, 12, y, cA) + 6
            for _, r in ipairs(aRows) do r:Hide() end
            aWarn:Hide(); aBox:Hide(); aBtn:Hide(); aClaim:Hide(); aWhy:Hide()
        else
            y = y + setWrapped(aNote, "Ambassadors speak for the guild: they invite, approve applications and post.", IW, 12, y, cA) + 6
            local onlineN = 0
            if not vacancy then
                for i, amb in ipairs(list) do
                    local r = aRow(i)
                    r:ClearAllPoints(); r:SetPoint("TOPLEFT", cA, "TOPLEFT", 12, -y); r:SetPoint("RIGHT", cA, "RIGHT", -12, 0)
                    stripe(r, i)
                    local isMe = amb:lower() == meShort
                    local online = ally:IsOnlineNow(amb, mine)
                    if online then onlineN = onlineN + 1 end
                    local d = online and C.ok or C.textDim
                    r.dot:SetColorTexture(d.r, d.g, d.b, 1)
                    local rank = ally:RankOf(amb, mine)
                    r.fs:SetText(amb .. (isMe and ("  " .. colored(C.gold, "(you)")) or "") .. (rank and ("   " .. colored(C.textDim, rank)) or "")
                        .. "   " .. (online and colored(C.ok, "online") or colored(C.textDim, "offline")))
                    local can = canAdmin and #list > 1 and not isMe
                    r.rm:SetShown(true); on(r.rm, can)
                    r.rm:SetScript("OnClick", function()
                        local ok, err = ally:RemoveAmbassador(amb)
                        say(ok, amb .. " is no longer an ambassador.", err); refresh()
                    end)
                    r:Show(); y = y + 28
                end
                for i = #list + 1, #aRows do aRows[i]:Hide() end
            else
                for _, r in ipairs(aRows) do r:Hide() end
            end
            local warn
            if vacancy then warn = "No ambassador of this guild is on the roster any more. Without one this guild cannot invite, approve applications or post."
            elseif onlineN == 0 then warn = "No ambassador is online right now: invites and applications wait until one is."
            elseif #list == 1 then warn = "Only one ambassador. Add a second, so the guild is not stuck when they are away." end
            if warn then y = y + 4 end
            y = y + setWrapped(aWarn, warn, IW, 12, y, cA)
            if warn then y = y + 6 end
            if vacancy then
                aBox:Hide(); aBtn:Hide()
                aClaim:Show(); aClaim:ClearAllPoints(); aClaim:SetPoint("TOPLEFT", cA, "TOPLEFT", 12, -y); on(aClaim, officer)
                y = y + 32
            else
                aClaim:Hide()
                aBox:Show(); aBtn:Show()
                aBox:ClearAllPoints(); aBox:SetPoint("TOPLEFT", cA, "TOPLEFT", 12, -y)
                aBtn:ClearAllPoints(); aBtn:SetPoint("LEFT", aBox, "RIGHT", 8, 0)
                on(aBox, canAdmin); on(aBtn, canAdmin and strtrim(aBox:GetText() or "") ~= "")
                y = y + 32
            end
            local why
            if not canAdmin then why = "Only an ambassador can add or remove ambassadors."
            elseif #list == 1 then why = "The last ambassador cannot be removed: the guild would lose its say." end
            y = y + setWrapped(aWhy, why, IW, 12, y, cA)
        end
        cA:SetHeight(y + 12)

    end

    -- Self-join code (2, 18)
    local function paintSelf(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local y
        local showCode = (not link) and canAdmin
        cJ:SetShown(showCode)
        if showCode then
            local token = ally:JoinToken() or ""
            local jh = setWrapped(jNote, "A guild that types this in \"Join an alliance\" joins WITHOUT anyone approving it. This is not the alliance code in Setup. Treat it like a key.", IW, 12, 34, cJ)
            jFS:ClearAllPoints(); jFS:SetPoint("TOPLEFT", cJ, "TOPLEFT", 12, -(40 + jh))
            jFS:SetText(token == "" and "none" or (reveal and token or string.rep("\226\128\162", math.min(#token, 14))))
            jShow:ClearAllPoints(); jShow:SetPoint("TOPLEFT", cJ, "TOPLEFT", 190, -(36 + jh))
            jCopy:ClearAllPoints(); jCopy:SetPoint("LEFT", jShow, "RIGHT", 4, 0)
            jShow.label:SetText(reveal and "Hide" or "Show")
            on(jShow, token ~= ""); on(jCopy, token ~= "")
            cJ:SetHeight(76 + jh)
        end

    end

    -- Ignored guilds (8, 11)
    local function paintIgnored(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local y
        y = 34
        bBox:ClearAllPoints(); bBox:SetPoint("TOPLEFT", cB, "TOPLEFT", 12, -y)
        bBtn:ClearAllPoints(); bBtn:SetPoint("LEFT", bBox, "RIGHT", 8, 0)
        on(bBtn, strtrim(bBox:GetText() or "") ~= "")
        y = y + 32
        y = y + setWrapped(bNote, "Only affects you. The alliance is untouched and nobody is told. Their data is dropped from this computer.", IW, 12, y, cB) + 6
        for i, g in ipairs(sum.blocked) do
            local r = bRow(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", cB, "TOPLEFT", 12, -y); r:SetPoint("RIGHT", cB, "RIGHT", -12, 0)
            stripe(r, i)
            r.fs:SetText(g)
            r.un:SetScript("OnClick", function()
                local ok, err = ally:Unblock(g); say(ok, g .. " is no longer ignored.", err); refresh()
            end)
            r:Show(); y = y + 26
        end
        for i = #sum.blocked + 1, #bRows do bRows[i]:Hide() end
        cB:SetHeight(y + 12)

    end

    -- Channel (3)
    local function paintChannel(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local y
        local chat = GuildOS.AllianceChat
        local isOn = chat and chat:Prefs().chat
        cBtn.label:SetText(isOn and "Alliance chat: on" or "Alliance chat: off")
        y = 34
        y = y + setWrapped(cNote, link
            and "The channel is hidden and has a password that only the guilds in the code know. Still, anyone in an allied guild can read it."
            or "A custom channel is public: anyone who guesses the name can join. Keep secrets out of it.", IW, 12, y, cC) + 6
        cBtn:ClearAllPoints(); cBtn:SetPoint("TOPLEFT", cC, "TOPLEFT", 12, -y)
        cMod:ClearAllPoints(); cMod:SetPoint("LEFT", cBtn, "RIGHT", 8, 0)
        cMod:SetShown(not link)
        y = y + 32
        local cw = (not link and not isOwner) and "Channel moderation can only be handed over by the founding guild's channel owner." or nil
        y = y + setWrapped(cWhy, cw, IW, 12, y, cC)
        cC:SetHeight(y + 12)

    end

    -- Danger zone (16, 17, 20)
    local function paintDanger(c)
        local ally, pact, mine, link, canAdmin, isOwner, sum, entry, IW, officer = c.ally, c.pact, c.mine, c.link, c.canAdmin, c.isOwner, c.sum, c.entry, c.IW, c.officer
        local y
        y = 34
        y = y + setWrapped(dNote, link
            and "To leave the alliance, turn the alliance code off in Setup."
            or "These cannot be undone. Each one asks first and says what happens.", IW, 12, y, cD) + 6
        dCode:SetShown(not link); dLeave:SetShown(not link)
        if not link then
            dCode:ClearAllPoints(); dCode:SetPoint("TOPLEFT", cD, "TOPLEFT", 12, -y)
            dLeave:ClearAllPoints(); dLeave:SetPoint("LEFT", dCode, "RIGHT", 8, 0)
            local mayCode = isOwner and canAdmin
            on(dCode, mayCode); on(dLeave, canAdmin)
            y = y + 32
            local why = (not canAdmin) and "Only an ambassador can do these." or ((not isOwner) and "Only the founding guild can make a new self-join code." or nil)
            y = y + setWrapped(dWhy, why, IW, 12, y, cD)
        else
            dWhy:Hide()
        end
        cD:SetHeight(y + 12)

    end

    function refresh()
        local ally = ALLY()
        local pact = ally and ally:Get()
        local officer = GuildOS:IsOfficer()
        if not pact or not officer then
            old:Show(); nf:Hide(); hideSugg()
            if oldRefresh then GuildOS:SafeCall(oldRefresh) end
            return
        end
        old:Hide(); nf:Show()

        local W = colW()
        local IW = W - 24                       -- width inside a card
        local mine = ally:MyGuildName() or ""
        local link = ally.InLink()
        local canAdmin = ally:CanAdminister()
        local isOwner = pact.owner == mine
        local sum = ally:Summary() or { guilds = {}, blocked = {} }
        local entry = ally:_MyEntry()

        local c = { ally = ally, pact = pact, mine = mine, link = link, canAdmin = canAdmin, isOwner = isOwner,
            sum = sum, entry = entry, IW = IW, officer = officer }
        -- banner (1: the mode)
        local n = #sum.guilds
        local who = link and "Every officer speaks for this guild." or (canAdmin and "You are an ambassador." or "You are an officer, not an ambassador: you can look, but not change the alliance.")
        if link then
            modeFS:SetText(colored(C.ok, "Code mode") .. "  -  " .. tostring(pact.name or pact.tag) .. ", " .. n .. " guild" .. (n == 1 and "" or "s"))
            modeTxt:SetText("Members are in the alliance chat automatically. Guilds, the key and who may save it are set in Setup. Invites, ambassadors and the self-join code are not used. " .. who)
        else
            modeFS:SetText(colored(C.warn, "Invite mode") .. "  -  " .. tostring(pact.name or pact.tag) .. " [" .. tostring(pact.tag) .. "], " .. n .. " guild" .. (n == 1 and "" or "s"))
            modeTxt:SetText("Guilds join by invitation or the self-join code, and ambassadors speak for them. Saving an alliance code in Setup would switch this guild to code mode. " .. who)
        end
        modeTxt:ClearAllPoints(); modeTxt:SetPoint("TOPLEFT", banner, "TOPLEFT", 12, -28); modeTxt:SetWidth(math.max(200, (panel:GetWidth() or 900) - 36))
        banner:SetHeight(34 + (modeTxt:GetStringHeight() or 14))
        resultFS:ClearAllPoints(); resultFS:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 2, -5); resultFS:SetPoint("TOPRIGHT", nf, "TOPRIGHT", -4, 0)
        local top = banner:GetHeight() + 28
        scL:ClearAllPoints(); scL:SetPoint("TOPLEFT", nf, "TOPLEFT", 0, -top); scL:SetPoint("BOTTOMRIGHT", nf, "BOTTOM", -7, 0)
        scR:ClearAllPoints(); scR:SetPoint("TOPLEFT", nf, "TOP", 7, -top); scR:SetPoint("BOTTOMRIGHT", nf, "BOTTOMRIGHT", 0, 0)
        paintGuilds(c)
        paintInvites(c)
        paintRecent(c)
        paintAmbassadors(c)
        paintSelf(c)
        paintIgnored(c)
        paintChannel(c)
        paintDanger(c)
        stack(L, { cG, cI, cH })
        stack(R, { cA, cJ, cB, cC, cD })
    end

    -- Re-lay when the panel is resized, and keep the lists fresh while it is open.
    local pending = false
    panel:HookScript("OnSizeChanged", function()
        if pending then return end
        pending = true
        C_Timer.After(0.05, function() pending = false; if panel:IsVisible() then refresh() end end)
    end)
    panel:HookScript("OnShow", function() C_Timer.After(0, function() if panel:IsVisible() then refresh() end end) end)
    local since = 0
    panel:HookScript("OnUpdate", function(_, el)
        since = since + el
        if since < 5 then return end
        since = 0
        if panel:IsVisible() and not (iBox:HasFocus() or aBox:HasFocus() or bBox:HasFocus()) then refresh() end
    end)
    return refresh
end
