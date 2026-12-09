----------------------------------------------------------------------
-- OutlawOS - Alliance > Setup (the alliance code)
-- Four steps on the left: 1 name it and keep the key, 2 list the guilds, 3 check, save and share the code,
-- and on the right 4 check that the guilds really took it, the channel, and the earlier codes.
-- The rules (checking a code, the key, the history, who has been heard) are in Modules/AllianceLink.lua; the
-- offer of a code to another guild is Alliance:ShareCode in Modules/Alliance.lua.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local UI = GuildOS.UI
local base = GuildOS.Colors or {}
local function col(r, g, b) return { r = r, g = g, b = b } end
-- The theme's colours, with plain fallbacks so a missing key can never break the screen.
local C = setmetatable({
    ok = col(0.37, 0.83, 0.37), warn = col(0.94, 0.75, 0.25), danger = col(1, 0.42, 0.29),
    gold = col(1, 0.82, 0.3), text = col(0.92, 0.92, 0.92), textSoft = col(0.75, 0.77, 0.8),
    textDim = col(0.58, 0.6, 0.64), well = col(0.06, 0.07, 0.1), line = col(0.2, 0.22, 0.28),
}, { __index = function(_, k) return base[k] end })
for k in pairs({ ok = 1, warn = 1, danger = 1, gold = 1, text = 1, textSoft = 1, textDim = 1, well = 1, line = 1 }) do
    if type(base[k]) == "table" and base[k].r then rawset(C, k, base[k]) end
end
local X = {}
GuildOS.AllianceSetupUI = X

local function LINK() return GuildOS.AllianceLink end
-- Enable or disable a button or a box: Enable/Disable are the calls every client has (SetEnabled is not on every box).
local function on(w, v)
    if v then
        if w.Enable then w:Enable() elseif w.SetEnabled then w:SetEnabled(true) end
    else
        if w.Disable then w:Disable() elseif w.SetEnabled then w:SetEnabled(false) end
    end
end
local function ALLY() return GuildOS.Alliance end
local function ago(t)
    if not t then return "never" end
    return GuildOS.TimeAgo and GuildOS:TimeAgo(t) or date("%m-%d %H:%M", t)
end
local BAD = C.danger
local WHITE = "Interface\\Buttons\\WHITE8x8"
local LW = 580

local function copyBox(text)
    local PX = GuildOS.AlliancePlusUI
    if PX and PX.copyBox then PX.copyBox(text) end
end

local function registerDialogs()
    if not GuildOS.Dialogs or GuildOS.Dialogs["GUILDOS_LINK_SAVE"] then return end
    local function run(self)
        local d = self and self.data
        if d and d.run then d.run() end
    end
    for _, key in ipairs({ "GUILDOS_LINK_SAVE", "GUILDOS_LINK_OFF", "GUILDOS_LINK_ROTATE" }) do
        GuildOS.Dialogs[key] = {
            text = "%s", button1 = "Yes", button2 = "Cancel", OnAccept = run,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end
    GuildOS.Dialogs["GUILDOS_LINK_SAVE"].button1 = "Save"
    GuildOS.Dialogs["GUILDOS_LINK_OFF"].button1 = "Turn off"
    GuildOS.Dialogs["GUILDOS_LINK_ROTATE"].button1 = "Change the key"
end

local function card(parent, title)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.55)
    f:SetBackdropBorderColor(C.line.r, C.line.g, C.line.b, 1)
    f.title = UI:CreateText(f, title or "", 13, 1, 0.9, 0.6)
    f.title:SetPoint("TOPLEFT", 12, -10)
    return f
end

local function txt(parent, text, size, col, x, y, w)
    col = col or C.text
    local fs = UI:CreateText(parent, text or "", size or 11, col.r, col.g, col.b)
    fs:SetPoint("TOPLEFT", x or 0, y or 0)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH("LEFT"); fs:SetJustifyV("TOP"); fs:SetWordWrap(true)
    return fs
end

function X.Build(panel)
    registerDialogs()
    local S = { tag = "", key = "", guilds = {}, reveal = false, dirty = false, stamp = nil }

    ------------------------------------------------------------------
    -- Left: the steps, in a scroll so a long guild list never runs off the screen
    ------------------------------------------------------------------
    local scroll, content = UI:CreateScrollFrame(panel, "OutlawOSAllianceSetupScroll")
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMLEFT", 0, 0); scroll:SetWidth(LW + 24)
    content:SetSize(LW, 900)

    local banner = card(content, "")
    banner:SetPoint("TOPLEFT", 0, 0); banner:SetSize(LW, 74)
    local modeFS = UI:CreateText(banner, "", 13, 1, 0.9, 0.6); modeFS:SetPoint("TOPLEFT", 12, -10)
    local modeTxt = txt(banner, "", 11, C.textSoft, 12, -30, LW - 24)

    -- Step 1
    local c1 = card(content, "")
    txt(c1, "Tag (letters, digits)", 11, C.textDim, 12, -34)
    local tagBox = UI:CreateInput(c1, 110, 24, { max = 12 })
    tagBox:SetPoint("TOPLEFT", 12, -50); tagBox:SetHeight(26)
    txt(c1, "Key (the shared secret)", 11, C.textDim, 170, -34)
    local keyFS = UI:CreateText(c1, "", 13, C.text.r, C.text.g, C.text.b); keyFS:SetPoint("TOPLEFT", 170, -54)
    local bShow = UI:CreateButton(c1, "Show", 60, 24); bShow:SetPoint("TOPLEFT", 320, -50)
    local bCopyKey = UI:CreateButton(c1, "Copy", 60, 24); bCopyKey:SetPoint("LEFT", bShow, "RIGHT", 4, 0)
    local bNewKey = UI:CreateButton(c1, "New key", 80, 24); bNewKey:SetPoint("LEFT", bCopyKey, "RIGHT", 4, 0)

    -- Step 2
    local c2 = card(content, "")
    local gRows = {}
    local addBox = UI:CreateInput(c2, 300, 24, { placeholder = "Add a guild: start typing its name", max = 40 })
    addBox:SetHeight(26)
    local addBtn = UI:CreateButton(c2, "Add", 70, 26); addBtn:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
    local addNote = txt(c2, "", 10, C.textDim, 0, 0, LW - 24)

    -- Step 3
    local c3 = card(content, "")
    local lineBox = UI:CreateInput(c3, LW - 24, 24, {})
    lineBox:SetPoint("TOPLEFT", 12, -34); lineBox:SetHeight(26)
    local meter = UI:CreateText(c3, "", 10, C.textDim.r, C.textDim.g, C.textDim.b); meter:SetPoint("TOPRIGHT", -12, -12)
    local msgs = txt(c3, "", 11, C.text, 12, -66, LW - 24)
    local diffFS = txt(c3, "", 11, C.textSoft, 12, -112, LW - 24)
    local bSave = UI:CreateButton(c3, "Save for the guild", 170, 28); bSave:SetPoint("TOPLEFT", 12, -150)
    if UI.SetButtonVariant then UI:SetButtonVariant(bSave, "primary") end
    local bCopy = UI:CreateButton(c3, "Copy the code", 130, 28); bCopy:SetPoint("LEFT", bSave, "RIGHT", 6, 0)
    local bShare = UI:CreateButton(c3, "Send to other guilds", 170, 28); bShare:SetPoint("LEFT", bCopy, "RIGHT", 6, 0)
    local bOff = UI:CreateButton(c3, "Turn off for the guild", 170, 26); bOff:SetPoint("TOPLEFT", 12, -186)
    txt(c3, "Who may save the code:", 11, C.textDim, 200, -192)
    local bOfficers = UI:CreateButton(c3, "Officers", 80, 24); bOfficers:SetPoint("TOPLEFT", 345, -187)
    local bMaster = UI:CreateButton(c3, "Guild master only", 130, 24); bMaster:SetPoint("LEFT", bOfficers, "RIGHT", 4, 0)
    local reason = txt(c3, "", 10, C.textDim, 12, -218, LW - 24)

    ------------------------------------------------------------------
    -- Right: step 4, the check, and the earlier codes
    ------------------------------------------------------------------
    local right = CreateFrame("Frame", nil, panel)
    right:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 14, 0); right:SetPoint("BOTTOMRIGHT", 0, 0)
    local c4 = card(right, "")
    c4:SetPoint("TOPLEFT", 0, 0); c4:SetPoint("TOPRIGHT", 0, 0)
    local bCheck = UI:CreateButton(c4, "Check the link", 130, 26); bCheck:SetPoint("TOPRIGHT", -12, -8)
    local chan = txt(c4, "", 11, C.text, 12, -40)
    chan:SetPoint("TOPRIGHT", c4, "TOPRIGHT", -100, -40)
    local bRejoin = UI:CreateButton(c4, "Rejoin", 80, 22); bRejoin:SetPoint("TOPRIGHT", -12, -38)
    local rRows = {}
    local rFoot = txt(c4, "", 10, C.textDim, 12, 0)
    
    local c5 = card(right, "")
    local hRows = {}
    local noneFS

    ------------------------------------------------------------------
    -- State
    ------------------------------------------------------------------
    local function mine() return ALLY() and ALLY():MyGuildName() or "" end

    local function loadActive()
        local link = LINK()
        local cfg = link and link:Config()
        S.guilds = {}
        if cfg then
            S.tag, S.key = cfg.tag, cfg.key
            for _, g in ipairs(cfg.order) do S.guilds[#S.guilds + 1] = g end
        else
            local legacy = GuildOS.db and GuildOS.db.alliance
            S.tag = (legacy and legacy.tag) or ""
            S.key = ""
            local names = {}
            for g in pairs((legacy and legacy.guilds) or {}) do names[#names + 1] = g end
            table.sort(names)
            S.guilds = names
            local m = mine()
            local has = false
            for _, g in ipairs(S.guilds) do if g == m then has = true end end
            if m ~= "" and not has then table.insert(S.guilds, 1, m) end
            if S.tag ~= "" or #S.guilds > 1 then S.key = link and link.NewKey() or "" end
        end
        tagBox:SetText(S.tag)
        S.dirty = false
        S.stamp = cfg and cfg.line or "none"
    end

    local function validate()
        return LINK().Validate(S.tag, S.key, S.guilds, mine())
    end

    local function can()
        local ok, why = LINK():CanSave()
        return ok, why
    end

    ------------------------------------------------------------------
    -- Actions
    ------------------------------------------------------------------
    local refresh
    local function say(msg) if msg then GuildOS:Print(msg) end end

    tagBox:SetScript("OnTextChanged", function(self, user)
        if user then S.tag = self:GetText() or ""; S.dirty = true; refresh() end
    end)
    bShow:SetScript("OnClick", function() S.reveal = not S.reveal; refresh() end)
    bCopyKey:SetScript("OnClick", function() if S.key ~= "" then copyBox(S.key) end end)
    bNewKey:SetScript("OnClick", function()
        local link = LINK()
        if link:Config() then
            GuildOS:ShowDialog("GUILDOS_LINK_ROTATE",
                "Change the key?\n\nEvery other guild must be given the new code right after (Send to other guilds). Anyone who is not given it stops hearing the alliance chat and stops syncing.",
                nil, { run = function()
                    local ok, err = link:RotateKey()
                    if not ok then say(err) return end
                    local reached, missed = ALLY():ShareCode()
                    say(string.format("New key saved. The code went to %d guild%s.", reached, reached == 1 and "" or "s"))
                    if #missed > 0 then say("Nobody was online to receive it in: " .. table.concat(missed, ", ") .. ". Send it again later.") end
                    S.stamp = nil; refresh()
                end })
        else
            S.key = link.NewKey(); S.dirty = true; refresh()
        end
    end)

    local function removeGuild(name)
        for i, g in ipairs(S.guilds) do if g == name then table.remove(S.guilds, i) break end end
        S.dirty = true; refresh()
    end
    local function addGuild(name)
        name = strtrim(name or "")
        if name == "" then return end
        for _, g in ipairs(S.guilds) do if g == name then addNote:SetText(name .. " is already in the list."); return end end
        S.guilds[#S.guilds + 1] = name
        S.dirty = true
        addBox:SetText("")
        local link = LINK()
        addNote:SetText(link:GuildSeen(name) and "" or "Nobody has seen a guild called " .. name .. " yet. Check the spelling: it must match the game's guild name exactly.")
        refresh()
    end

    -- Auto-complete: names the addon has already met, as you type.
    local sugg = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    sugg:SetFrameStrata("TOOLTIP"); sugg:SetToplevel(true)
    sugg:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    sugg:SetBackdropColor(0.04, 0.05, 0.08, 0.98); sugg:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
    sugg:SetWidth(300); sugg:Hide()
    local sBtns, sList = {}, {}
    local function showSugg()
        local text = (addBox:GetText() or ""):lower()
        if #text < 1 then sugg:Hide(); return end
        local inList = {}
        for _, g in ipairs(S.guilds) do inList[g] = true end
        sList = {}
        for _, g in ipairs(LINK():KnownGuilds()) do
            if not inList[g] and g:lower():find(text, 1, true) then sList[#sList + 1] = g end
            if #sList >= 6 then break end
        end
        if #sList == 0 then sugg:Hide(); return end
        sugg:ClearAllPoints(); sugg:SetPoint("TOPLEFT", addBox, "BOTTOMLEFT", 0, -1)
        for i, g in ipairs(sList) do
            local b = sBtns[i]
            if not b then
                b = CreateFrame("Button", nil, sugg); b:SetHeight(22)
                b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22); b:SetPoint("RIGHT", sugg, "RIGHT", -4, 0)
                b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.9, 0.5, 0.15)
                b.fs = UI:CreateText(b, "", 12, 1, 1, 1); b.fs:SetPoint("LEFT", 6, 0); b.fs:SetJustifyH("LEFT")
                b:SetScript("OnClick", function(self) sugg:Hide(); addGuild(self.g) end)
                sBtns[i] = b
            end
            b.g = g; b.fs:SetText(g); b:Show()
        end
        for i = #sList + 1, #sBtns do sBtns[i]:Hide() end
        sugg:SetHeight(8 + #sList * 22); sugg:Show(); sugg:Raise()
    end
    addBox:HookScript("OnTextChanged", function(_, user) if user then showSugg() end end)
    addBox:HookScript("OnEditFocusLost", function() C_Timer.After(0.15, function() if not addBox:HasFocus() then sugg:Hide() end end) end)
    addBox:SetScript("OnTabPressed", function() if sugg:IsShown() and sList[1] then addBox:SetText(sList[1]); sugg:Hide() end end)
    addBox:SetScript("OnEnterPressed", function()
        if sugg:IsShown() and sList[1] and (addBox:GetText() or ""):lower() ~= sList[1]:lower() then sugg:Hide(); addGuild(sList[1])
        else sugg:Hide(); addGuild(addBox:GetText()) end
    end)
    addBtn:SetScript("OnClick", function() sugg:Hide(); addGuild(addBox:GetText()) end)
    panel:HookScript("OnHide", function() sugg:Hide() end)

    bCopy:SetScript("OnClick", function()
        local v = validate()
        if v.line then copyBox(v.line) end
    end)

    bSave:SetScript("OnClick", function()
        local link = LINK()
        local v = validate()
        if not v.ok then say(v.errors[1]) return end
        local cfg = link:Config()
        local d = link.Diff(cfg and cfg.order or nil, v.names)
        local lines = { "Save this alliance code for the guild?" }
        if #d.added > 0 then lines[#lines + 1] = "Adds: " .. table.concat(d.added, ", ") end
        if #d.removed > 0 then lines[#lines + 1] = "Removes: " .. table.concat(d.removed, ", ") end
        if cfg and cfg.key ~= S.key then lines[#lines + 1] = "The key changes: other guilds must be given the new code." end
        lines[#lines + 1] = "Everyone in this guild gets it now. Other guilds need the same line (Send to other guilds)."
        GuildOS:ShowDialog("GUILDOS_LINK_SAVE", table.concat(lines, "\n"), nil, { run = function()
            local ok, err = link:SetCode(v.line)
            if not ok then say(err) return end
            say("Saved. The guild gets it now.")
            S.stamp = nil; refresh()
        end })
    end)

    bShare:SetScript("OnClick", function()
        local reached, missed = ALLY():ShareCode()
        if reached == 0 and #missed == 0 then say("There are no other guilds in the code yet.") return end
        say(string.format("The code went to %d guild%s.", reached, reached == 1 and "" or "s"))
        if #missed > 0 then say("Nobody from these guilds was online to receive it: " .. table.concat(missed, ", ") .. ".") end
    end)

    bOff:SetScript("OnClick", function()
        GuildOS:ShowDialog("GUILDOS_LINK_OFF",
            "Turn the alliance code off for this guild?\n\nThe alliance chat, the hidden channel and the sync with other guilds stop for everyone in this guild. Other guilds keep theirs. What was already synced stays.",
            nil, { run = function()
                local ok, err = LINK():SetCode(nil)
                if not ok then say(err) end
                S.stamp = nil; refresh()
            end })
    end)

    bOfficers:SetScript("OnClick", function() local ok, err = LINK():SetSaveMode("officer"); if not ok then say(err) end refresh() end)
    bMaster:SetScript("OnClick", function() local ok, err = LINK():SetSaveMode("gm"); if not ok then say(err) end refresh() end)

    bRejoin:SetScript("OnClick", function()
        local ok = LINK():Rejoin()
        say(ok and "Joined the alliance channel." or "Could not join the channel yet. Try again in a few seconds.")
        refresh()
    end)
    bCheck:SetScript("OnClick", function()
        local link = LINK()
        link:Ask()
        local sync = GuildOS.AllianceSync
        if sync and sync.ProbeStaleGuilds then pcall(sync.ProbeStaleGuilds, sync, true) end
        say("Asked every guild. The list updates as they answer: a guild you have never heard from is not reaching you yet.")
        C_Timer.After(4, function() if panel:IsVisible() then refresh() end end)
        refresh()
    end)

    ------------------------------------------------------------------
    -- Drawing
    ------------------------------------------------------------------
    local function rowOfGuild(i)
        if gRows[i] then return gRows[i] end
        local r = CreateFrame("Frame", nil, c2); r:SetHeight(24)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.fs = UI:CreateText(r, "", 12, C.text.r, C.text.g, C.text.b); r.fs:SetPoint("LEFT", 8, 0)
        r.flag = UI:CreateText(r, "", 10, 1, 0.8, 0.4); r.flag:SetPoint("LEFT", 330, 0)
        r.x = UI:CreateButton(r, "Remove", 70, 20); r.x:SetPoint("RIGHT", -4, 0)
        gRows[i] = r
        return r
    end
    local function rowOfReport(i)
        if rRows[i] then return rRows[i] end
        local r = CreateFrame("Frame", nil, c4); r:SetHeight(26)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(8, 8); r.dot:SetPoint("LEFT", 8, 0)
        r.name = UI:CreateText(r, "", 12, C.text.r, C.text.g, C.text.b); r.name:SetPoint("LEFT", 24, 0); r.name:SetWidth(230); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
        r.state = UI:CreateText(r, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b); r.state:SetPoint("LEFT", 260, 0); r.state:SetPoint("RIGHT", r, "RIGHT", -6, 0); r.state:SetJustifyH("LEFT"); r.state:SetWordWrap(false)
        rRows[i] = r
        return r
    end
    local function rowOfHist(i)
        if hRows[i] then return hRows[i] end
        local r = CreateFrame("Frame", nil, c5); r:SetHeight(26)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.fs = UI:CreateText(r, "", 11, C.text.r, C.text.g, C.text.b); r.fs:SetPoint("LEFT", 8, 0); r.fs:SetJustifyH("LEFT"); r.fs:SetWordWrap(false)
        r.copy = UI:CreateButton(r, "Copy", 56, 20); r.copy:SetPoint("RIGHT", -4, 0)
        r.restore = UI:CreateButton(r, "Restore", 70, 20); r.restore:SetPoint("RIGHT", r.copy, "LEFT", -4, 0)
        r.fs:SetPoint("RIGHT", r.restore, "LEFT", -6, 0)
        hRows[i] = r
        return r
    end

    local function dot(tex, state)
        local c = state == "ok" and C.ok or (state == "mine" and C.gold or (state == "stale" and C.warn or BAD))
        tex:SetColorTexture(c.r, c.g, c.b, 1)
    end

    function refresh()
        local link = LINK()
        if not link or not ALLY() then return end
        local cfg = link:Config()
        local stamp = cfg and cfg.line or "none"
        if S.stamp ~= stamp and not S.dirty then loadActive() end
        if S.stamp == nil then loadActive() end
        local m = mine()
        local canSave, whyNot = can()
        local active = cfg and m ~= "" and cfg.guilds[m] and true or false
        local legacy = (not cfg) and GuildOS.db and GuildOS.db.alliance

        -- banner (suggestion 10: say which mode this guild is in)
        if active then
            modeFS:SetText("|cff5fd35fCode mode|r  -  " .. (cfg.tag or "") .. ", " .. #cfg.order .. " guilds")
            modeTxt:SetText("Every member of this guild is in the alliance chat automatically. Invites, ambassadors and pop-up approvals are not used: this guild's officers speak for it.")
        elseif legacy and legacy.tag then
            modeFS:SetText("|cffd9a64aInvite mode|r  -  " .. tostring(legacy.name or legacy.tag))
            modeTxt:SetText("This guild is in the alliance by invitation, through its ambassadors. Saving a code here switches this guild to code mode and turns invites and ambassadors off.")
        elseif cfg then
            modeFS:SetText("|cffff6a4aThe code does not name this guild|r")
            modeTxt:SetText("The saved code lists other guilds. Add " .. m .. " below, or turn it off.")
        else
            modeFS:SetText("No alliance yet")
            modeTxt:SetText("Name it, add the guilds, save the code, then send it to the other guilds. Each guild's officers save it once.")
        end

        -- step 1
        local v = validate()
        keyFS:SetText(S.key ~= "" and LINK().MaskKey(S.key, S.reveal) or "|cff888888none yet|r")
        bShow.label:SetText(S.reveal and "Hide" or "Show")
        bNewKey.label:SetText(cfg and "Change key" or "New key")
        bNewKey:SetWidth(cfg and 100 or 80)
        local step1 = (v.tag or "") ~= "" and #S.key >= 4
        c1.title:SetText((step1 and "|cff5fd35f\226\156\147|r" or "|cff888888\226\151\139|r") .. "  1   Name it")

        -- step 2
        local n = #S.guilds
        local step2 = n >= 2 and v.names and (function() for _, g in ipairs(v.names) do if g == m then return true end end end)()
        c2.title:SetText((step2 and "|cff5fd35f\226\156\147|r" or "|cff888888\226\151\139|r") .. "  2   Guilds in the alliance  (" .. n .. ")")
        local known = {}
        for _, g in ipairs(link:KnownGuilds()) do known[g] = g end
        for i, g in ipairs(S.guilds) do
            local r = rowOfGuild(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 12, -34 - (i - 1) * 26); r:SetPoint("RIGHT", c2, "RIGHT", -12, 0)
            r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.02)
            r.fs:SetText(g)
            local flag = ""
            if g == m then flag = "|cffd9b44athis guild|r"
            elseif not link:GuildSeen(g) then
                flag = "|cffd9a64anever seen|r"
                for kn in pairs(known) do
                    if kn ~= g and kn:lower() == g:lower() then flag = "|cffff6a4adid you mean \"" .. kn .. "\"?|r" end
                end
            end
            r.flag:SetText(flag)
            r.x:SetShown(g ~= m); on(r.x, canSave)
            r.x:SetScript("OnClick", function() removeGuild(g) end)
            r:Show()
        end
        for i = n + 1, #gRows do gRows[i]:Hide() end
        addBox:ClearAllPoints(); addBox:SetPoint("TOPLEFT", 12, -38 - n * 26)
        addNote:ClearAllPoints(); addNote:SetPoint("TOPLEFT", 12, -70 - n * 26)
        c2:SetHeight(104 + n * 26 + (addNote:GetText() ~= "" and 14 or 0))
        on(addBox, canSave); on(addBtn, canSave)

        -- step 3: the line, what is wrong with it, what it changes
        local activeLine = cfg and cfg.line or nil
        local saved = activeLine and v.line == activeLine
        c3.title:SetText((saved and "|cff5fd35f\226\156\147|r" or "|cff888888\226\151\139|r") .. "  3   Check, save and share")
        if not lineBox:HasFocus() then lineBox:SetText(v.line or "") end
        meter:SetText(v.len and (v.len .. " / " .. link.MAX_LINE .. " characters") or "")
        local out = {}
        for _, e in ipairs(v.errors) do out[#out + 1] = "|cffff6a4a\226\128\162 " .. e .. "|r" end
        for _, w in ipairs(v.warnings) do out[#out + 1] = "|cffd9a64a\226\128\162 " .. w .. "|r" end
        if #out == 0 then out[1] = "|cff5fd35f\226\156\147 The code is valid.|r" end
        while #out > 4 do table.remove(out) end
        msgs:SetText(table.concat(out, "\n"))
        local d = link.Diff(cfg and cfg.order or nil, v.names)
        local dl = {}
        if saved then dl[1] = "This is what the guild has saved."
        else
            if #d.added > 0 then dl[#dl + 1] = "Will add: " .. table.concat(d.added, ", ") end
            if #d.removed > 0 then dl[#dl + 1] = "Will remove: " .. table.concat(d.removed, ", ") end
            if cfg and cfg.key ~= S.key then dl[#dl + 1] = "The key changes." end
            if #dl == 0 then dl[1] = active and "Nothing changed yet." or "Not saved yet." end
        end
        diffFS:SetText(table.concat(dl, "   "))
        on(bSave, canSave and v.ok and not saved)
        on(bCopy, v.line ~= nil)
        on(bShare, active and canSave)
        on(bOff, cfg ~= nil and canSave)
        local gm = link.IAmGuildMaster()
        local mode = link:SaveMode()
        on(bOfficers, gm); on(bMaster, gm)
        if UI.SetButtonVariant then
            UI:SetButtonVariant(bOfficers, mode == "officer" and "primary" or "ghost")
            UI:SetButtonVariant(bMaster, mode == "gm" and "primary" or "ghost")
        end
        reason:SetText(canSave and (gm and "" or (mode == "gm" and "" or "Any officer can save the code. The guild master can change that."))
            or (whyNot or ""))
        local h3 = 232
        c3:SetHeight(h3)

        -- stack the three cards
        local y = 74 + 10
        c1:ClearAllPoints(); c1:SetPoint("TOPLEFT", 0, -y); c1:SetSize(LW, 92); y = y + 92 + 10
        c2:ClearAllPoints(); c2:SetPoint("TOPLEFT", 0, -y); c2:SetWidth(LW); y = y + c2:GetHeight() + 10
        c3:ClearAllPoints(); c3:SetPoint("TOPLEFT", 0, -y); c3:SetWidth(LW); y = y + h3 + 10
        content:SetHeight(y)
        for _, w in ipairs({ tagBox, bNewKey }) do on(w, canSave) end
        on(tagBox, canSave)

        -- step 4: the check
        local report = link:Report()
        local allOk = #report > 0
        for _, r in ipairs(report) do if r.state ~= "ok" and r.state ~= "mine" then allOk = false end end
        c4.title:SetText(((active and allOk) and "|cff5fd35f\226\156\147|r" or "|cff888888\226\151\139|r") .. "  4   Check the link")
        local cs = link:ChannelState()
        if cs.name then
            chan:SetText("Channel " .. cs.name .. ":  " .. (cs.joined and "|cff5fd35fjoined|r" or "|cffff6a4anot joined|r")
                .. "   -   " .. cs.people .. " " .. (cs.people == 1 and "person" or "people") .. " from other guilds heard in the last hour")
        else
            chan:SetText("No alliance channel: this guild has no code yet.")
        end
        bRejoin:SetShown(cs.name ~= nil and not cs.joined)
        on(bCheck, active)
        local ry = 66
        for i, row in ipairs(report) do
            local r = rowOfReport(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 12, -ry); r:SetPoint("RIGHT", c4, "RIGHT", -12, 0)
            r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.02)
            dot(r.dot, row.state)
            r.name:SetText(row.name .. (row.mine and "  (this guild)" or ""))
            local st
            if row.mine then st = "Your guild"
            elseif row.state == "ok" then st = "|cff5fd35fHas the code|r  -  last heard " .. ago(row.last)
            elseif row.state == "stale" then st = "|cffd9a64aQuiet|r  -  last heard " .. ago(row.last)
            else st = "|cffff6a4aNever heard|r  -  not reaching you yet" end
            if not row.mine then
                local bits = {}
                if row.chatAt then bits[#bits + 1] = "chat " .. ago(row.chatAt) end
                if row.syncAt then bits[#bits + 1] = "sync " .. ago(row.syncAt) end
                if row.online > 0 then bits[#bits + 1] = row.online .. " online" end
                if #bits > 0 then st = st .. "  (" .. table.concat(bits, ", ") .. ")" end
            end
            r.state:SetText(st)
            r:Show(); ry = ry + 28
        end
        for i = #report + 1, #rRows do rRows[i]:Hide() end
        local foot = {}
        local strangers = link:Strangers()
        if strangers > 0 then foot[#foot + 1] = strangers .. " guild" .. (strangers == 1 and "" or "s") .. " spoke on the channel with a code this alliance code does not name: a guild with a different line, or a different name spelling." end
        if #report == 0 then foot[#foot + 1] = "Save a code to see the guilds here." end
        rFoot:ClearAllPoints(); rFoot:SetPoint("TOPLEFT", 12, -ry - 4); rFoot:SetPoint("TOPRIGHT", c4, "TOPRIGHT", -12, -ry - 4)
        rFoot:SetText(table.concat(foot, "\n"))
        local fh = #foot > 0 and (rFoot:GetStringHeight() + 6) or 0
        c4:SetHeight(ry + 12 + fh)

        -- history
        local hist = link:History()
        c5:ClearAllPoints(); c5:SetPoint("TOPLEFT", c4, "BOTTOMLEFT", 0, -10); c5:SetPoint("TOPRIGHT", c4, "BOTTOMRIGHT", 0, -10)
        c5.title:SetText("Earlier codes")
        for i, hrow in ipairs(hist) do
            local r = rowOfHist(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 12, -34 - (i - 1) * 28); r:SetPoint("RIGHT", c5, "RIGHT", -12, 0)
            r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.02)
            local pc = link.Parse(hrow.line)
            local who = type(hrow.by) == "string" and (hrow.by:match("^([^-]+)") or hrow.by) or "?"
            r.fs:SetText(date("%b %d %H:%M", hrow.at or 0) .. "  -  " .. (pc and (pc.tag .. ", " .. #pc.order .. " guilds") or "?") .. "  -  saved by " .. who)
            r.copy:SetScript("OnClick", function() copyBox(hrow.line) end)
            on(r.restore, canSave)
            r.restore:SetScript("OnClick", function()
                GuildOS:ShowDialog("GUILDOS_LINK_SAVE", "Put this earlier code back for the guild?\n\nIt is saved as the newest one and every member gets it now.", nil, { run = function()
                    local ok, err = link:Restore(i)
                    if not ok then say(err) return end
                    say("Restored. The guild gets it now.")
                    S.stamp = nil; refresh()
                end })
            end)
            r:Show()
        end
        for i = #hist + 1, #hRows do hRows[i]:Hide() end
        if #hist == 0 then
            c5:SetHeight(64)
            if not noneFS then noneFS = txt(c5, "Nothing yet. Every code this guild saves is kept here, five at most.", 11, C.textDim, 12, -34) end
            noneFS:Show()
        else
            if noneFS then noneFS:Hide() end
            c5:SetHeight(44 + #hist * 28)
        end
    end

    lineBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    lineBox:SetScript("OnEditFocusLost", function() refresh() end)
    -- A code pasted into the line box is read back into the steps.
    lineBox:HookScript("OnTextChanged", function(self, user)
        if not user then return end
        local cfg = LINK().Parse(self:GetText() or "")
        if cfg then
            S.tag, S.key = cfg.tag, cfg.key
            S.guilds = {}
            for _, g in ipairs(cfg.order) do S.guilds[#S.guilds + 1] = g end
            tagBox:SetText(S.tag)
            S.dirty = true
        end
    end)

    panel:SetScript("OnShow", function() refresh() end)
    local since = 0
    panel:SetScript("OnUpdate", function(_, el)
        since = since + el
        if since >= 5 then since = 0; if panel:IsVisible() and not addBox:HasFocus() and not tagBox:HasFocus() and not lineBox:HasFocus() then refresh() end end
    end)
    return refresh
end
