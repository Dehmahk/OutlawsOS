----------------------------------------------------------------------
-- OutlawOS - The officer tour (#50)
-- A short walk through what an officer has: each step says what a screen is for and opens it.
-- /outlawos tour, or Settings > Data and support. Offered once, as one line in chat, to a new officer.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

local STEPS = {
    { title = L["The Ledger"], text = L["Every member, with their notes. Click a name for their card; Ctrl-click several rows to add a note to all of them, copy their names or whisper the first."],
      tab = "roster" },
    { title = L["Toolkit: Promotions"], text = L["Who is ready for the next rank, with the steps to promote them. Blizzard keeps rank changes to the game's own guild window, so the steps are ready to follow."],
      tab = "management", sub = "tk:promote" },
    { title = L["Toolkit: Inactive and Milestones"], text = L["Who has been away for weeks (away notes flagged), and who just reached a month, three months or a year."],
      tab = "management", sub = "tk:inactive" },
    { title = L["Toolkit: Location of the Week"], text = L["Tick what you checked in each entry, copy the winners post, keep track of prizes still to mail and see the season board."],
      tab = "management", sub = "tk:lotw" },
    { title = L["Trials"], text = L["Recruits on trial, their sponsors and where each stands. Close stale ones from here."],
      tab = "recruitment", sub = "trials" },
    { title = L["Groups"], text = L["Who is forming a group, and Form a group to list yours. The Again button lists your last group in one click."],
      tab = "groups" },
    { title = L["Health and backups"], text = L["Toolkit > Health shows whether officer sync is flowing and who runs an older version. It also keeps daily snapshots of the guild's data you can restore."],
      tab = "management", sub = "tk:health" },
    { title = L["Keys and settings"], text = L["Ctrl+Right and Ctrl+Left move between tabs, Ctrl+F searches the Ledger, Escape closes popups. Settings has a search box and Compact mode."],
      tab = "settings" },
}

local frame

local function build()
    local f = UI:CreatePanel(UIParent, "GuildOSOfficerTour")
    f:SetSize(420, 220)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(60)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    UI:StylePopup(f, { shadowSize = 18, closeOnEscape = true })

    f.count = UI:CreateText(f, "", 9, C.textDim.r, C.textDim.g, C.textDim.b)
    f.count:SetPoint("TOPLEFT", 16, -14)
    f.title = UI:CreateTitle(f, "", 16)
    f.title:SetPoint("TOPLEFT", 16, -30)
    f.body = UI:CreateText(f, "", 12, C.text.r, C.text.g, C.text.b)
    f.body:SetPoint("TOPLEFT", 16, -62)
    f.body:SetWidth(388)
    f.body:SetJustifyH("LEFT")
    f.body:SetJustifyV("TOP")
    f.body:SetWordWrap(true)

    f.back = UI:CreateButton(f, L["Back"], 80, 24)
    f.back:SetPoint("BOTTOMLEFT", 16, 14)
    f.show = UI:SetButtonVariant(UI:CreateButton(f, L["Show me"], 100, 24), "primary")
    f.show:SetPoint("BOTTOM", 0, 14)
    f.next = UI:CreateButton(f, L["Next"], 80, 24)
    f.next:SetPoint("BOTTOMRIGHT", -16, 14)
    f.close = UI:CreateButton(f, L["Close"], 60, 20)
    f.close:SetPoint("TOPRIGHT", -10, -10)
    f.close:SetScript("OnClick", function() f:Hide() end)

    function f:Render()
        local step = STEPS[self.index]
        self.count:SetText(string.format(L["Officer tour  %d / %d"], self.index, #STEPS))
        self.title:SetText(step.title)
        self.body:SetText(step.text)
        self.back:SetShown(self.index > 1)
        self.next.label:SetText(self.index < #STEPS and L["Next"] or L["Done"])
    end
    f.back:SetScript("OnClick", function() f.index = math.max(1, f.index - 1); f:Render() end)
    f.next:SetScript("OnClick", function()
        if f.index >= #STEPS then f:Hide() else f.index = f.index + 1; f:Render() end
    end)
    f.show:SetScript("OnClick", function()
        local step = STEPS[f.index]
        UI:OpenWindow(step.tab, step.sub)
    end)
    f:Hide()
    return f
end

function GuildOS:ShowOfficerTour()
    if not self:IsOfficer() then
        self:Print(L["The officer tour is for officers."])
        return
    end
    frame = frame or build()
    frame.index = 1
    frame:Render()
    frame:Show()
    if GuildOSDB then GuildOSDB.officerTourSeen = true end
end

-- Once, a line in chat for an officer who has not seen it: no popup in the way of their first login.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(120, function()
        GuildOS:SafeCall(function()
            if type(GuildOSDB) ~= "table" or GuildOSDB.officerTourSeen then return end
            if not (GuildOS.isGuilded and GuildOS:IsOfficer()) then return end
            GuildOSDB.officerTourSeen = true
            GuildOS:Print(L["New: a short tour of what officers have. Type /outlawos tour to take it."])
        end)
    end)
end)
