----------------------------------------------------------------------
-- OutlawOS - The officer tour (#50)
-- A short walk through what an officer has: each step says what a screen is for and opens it.
-- /outlawos tour, or Settings > Data and support. Offered once, as one line in chat, to a new officer.
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

local STEPS = {
    { title = L["Ledger"], text = L["Every member, with their notes. Click a name for their card; Ctrl-click several rows to add a note to all of them, copy their names or whisper the first."],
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

-- What a regular member has: a shorter walk, offered once to anyone who is not an officer.
local MEMBER_STEPS = {
    { title = L["Now"], text = L["Your home page: guild chat, who is online, this week's Bounty Board and what is happening in the guild."], tab = "home" },
    { title = L["Gilded Feather"], text = L["The guild calendar, the journal of what the guild has done and the achievements. Sign up for events here."], tab = "guild" },
    { title = L["Raids"], text = L["Raid signups and your attendance."], tab = "raids" },
    { title = L["Spoils"], text = L["The loot lists and your wishlist, so officers can see what you are after."], tab = "loot" },
    { title = L["Crafts"], text = L["Who in the guild makes what. Find a crafter or post a request."], tab = "recipes" },
    { title = L["Group Up"], text = L["See who is forming a group, or list your own."], tab = "groups" },
    { title = L["Bounty Board and raffle"], text = L["Clear Bounty Board dungeons with 3 or more Outlaws for raffle entries. The draw is Sunday night and pops up on your screen. /eko goals shows the guild's targets."], tab = "guild" },
    { title = L["Settings"], text = L["Turn alerts on or off, set the AFK screen and pick what you want to see. /outlawos help lists every command."], tab = "settings" },
}


-- Leadership role tours. Each opens with what the role is for, then walks the screens that role works in.
local ROLE_TOURS = {
    ["Officer"] = {
        name = L["Officer tour"],
        steps = (function()
            local t = { { title = L["Welcome, Officer"], text = L["As an officer you keep the guild running: you keep the roster and ranks honest, run promotions and trials, look after inactive members, settle disputes and back up the other leaders. This tour shows the OutlawOS screens for that."], tab = "roster" } }
            for _, st in ipairs(STEPS) do t[#t + 1] = st end
            return t
        end)(),
    },
    ["Raid Leader"] = {
        name = L["Raid Leader tour"],
        steps = {
            { title = L["Welcome, Raid Leader"], text = L["As Raid Leader you run the guild's raids: you set the schedule, build the groups, keep attendance and make sure loot is handed out fairly. This tour shows the OutlawOS screens for that."], tab = "raids" },
            { title = L["Raid sessions"], text = L["Raids > Sessions lists the raids that are planned and the ones done. Members sign up here, and you see who is coming before you start. /outlawos raidsignup opens the signup window."], tab = "raids", sub = "sessions" },
            { title = L["Raiders and attendance"], text = L["Raids > Raiders is your roster of who raids with the guild, with class, role and gear. Attendance is kept for you, so you can see who shows up and who does not."], tab = "raids", sub = "raiders" },
            { title = L["Cores"], text = L["Raids > Cores holds the steady raid groups. Add and swap people here, and the change is shared with the other leaders."], tab = "raids", sub = "cores" },
            { title = L["Raid tools"], text = L["Raids > Raid tools has the checks to run before a pull: consumables, gear and who is missing what, plus the plan for the night."], tab = "raids", sub = "raidtools" },
            { title = L["Spoils: loot rules and history"], text = L["Spoils holds the loot rule, the wishlists and the history of who got what. Check it before you hand out loot so everyone is treated the same."], tab = "loot", sub = "rule" },
            { title = L["Keys and settings"], text = L["Ctrl+Right and Ctrl+Left move between tabs, and Escape closes popups. Settings has a search box and the alerts you want. /outlawos help lists every command."], tab = "settings" },
        },
    },
    ["Event Organizer"] = {
        name = L["Event Organizer tour"],
        steps = {
            { title = L["Welcome, Event Organizer"], text = L["As Event Organizer you plan the guild's events: movie nights, contests, game nights and community days, and you remind everyone when they are on. This tour shows the OutlawOS screens for that."], tab = "guild", sub = "calendar" },
            { title = L["The calendar"], text = L["Gilded Feather > Calendar is the guild's schedule. Add your events here so members can see them and sign up."], tab = "guild", sub = "calendar" },
            { title = L["Movies"], text = L["Movies is the Movie Night page: suggestions, votes and what is showing next."], tab = "guild", sub = "movies" },
            { title = L["Bulletin and Polls"], text = L["Bulletin is for announcements, and Polls lets the guild vote on what to run next, dates included."], tab = "guild", sub = "polls" },
            { title = L["Raffle and Wanted"], text = L["The Raffle and Wanted pages are the guild's prize draw and its bounty board. They are good for event rewards and for getting people to take part."], tab = "guild", sub = "raffle" },
            { title = L["Group Up"], text = L["Group Up shows who is forming a group, and lets you list one for an event."], tab = "groups" },
            { title = L["Keys and settings"], text = L["Ctrl+Right and Ctrl+Left move between tabs, and Escape closes popups. Settings has a search box and the alerts you want. /outlawos help lists every command."], tab = "settings" },
        },
    },
    ["Recruiter"] = {
        name = L["Recruiter tour"],
        steps = {
            { title = L["Welcome, Recruiter"], text = L["As Recruiter you bring new people in: you find players, invite them, and look after them through their trial until they are ready to be promoted. This tour shows the OutlawOS screens for that."], tab = "recruitment", sub = "recruiting" },
            { title = L["Recruiting"], text = L["Recruitment > Recruiting has the recruiting messages and invites. Right-click a name in chat to invite them to the guild."], tab = "recruitment", sub = "recruiting" },
            { title = L["Scanner"], text = L["Recruitment > Scanner looks for players who are not in a guild and lets you whisper them."], tab = "recruitment", sub = "scanner" },
            { title = L["Trials"], text = L["Recruitment > Trials lists recruits on trial and where each one stands: OutlawOS installed, in the Discord, enough levels gained and online recently. Keep nudging the ones who are missing a mark."], tab = "recruitment", sub = "trials" },
            { title = L["Ledger"], text = L["Every member, with their notes. Click a name for their card, and add a note when you whisper or call a recruit so the other recruiters know."], tab = "roster" },
            { title = L["Group Up"], text = L["Group Up shows who is forming a group. Joining a recruit's dungeon run is a good way to get to know them."], tab = "groups" },
            { title = L["Keys and settings"], text = L["Ctrl+Right and Ctrl+Left move between tabs, Ctrl+F searches the Ledger, and Escape closes popups. /outlawos help lists every command."], tab = "settings" },
        },
    },
}
GuildOS.ROLE_TOURS = ROLE_TOURS

-- The leadership role this player holds, or nil: an officer; a Raid Leader (the Raid Marshal rank, or the leaders
-- list); an Event Organizer or Recruiter (an officer's role mark or the leaders list; the Herald rank is both,
-- so it is not used on its own).
function GuildOS:MyLeaderRole()
    if self:IsOfficer() then return "Officer" end
    local me = (self.Compat and self.Compat.PlayerName and self.Compat.PlayerName()) or UnitName("player")
    if not me then return nil end
    local function has(role)
        local function marked(n)
            local short = (n:match("^([^%-]+)") or n)
            if self.AssignedRole and self:AssignedRole(short) == role then return true end
            for _, l in ipairs((self.EKO and self.EKO.LEADERS) or {}) do
                if l.role == role and l.name == short then return true end
            end
            return false
        end
        if marked(me) then return true end
        local ok, group = pcall(function()
            local key = self:KeyOfRosterName(me)
            return key and self:GetLinkedChars(key)
        end)
        if ok and type(group) == "table" then
            for _, k in ipairs(group) do if marked(k) then return true end end
        end
        return false
    end
    if has("Raid Leader") then return "Raid Leader" end
    local CM = self.CoreManager
    if CM and CM.IsRaidLeader and CM:IsRaidLeader() then return "Raid Leader" end
    if has("Recruiter") or (self.IsRecruiterPlayer and self:IsRecruiterPlayer(me)) then return "Recruiter" end
    if has("Event Organizer") then return "Event Organizer" end
    return nil
end

-- The tour window and its builder, declared before the first function that uses them.
local frame, build

function GuildOS:ShowRoleTour(role)
    local tour = ROLE_TOURS[role]
    if not tour then return false end
    frame = frame or build()
    frame.steps, frame.name = tour.steps, tour.name
    frame.index = 1
    frame:Render()
    frame:Show()
    if GuildOSDB then
        GuildOSDB.roleToursSeen = GuildOSDB.roleToursSeen or {}
        GuildOSDB.roleToursSeen[role] = true
        if role == "Officer" then GuildOSDB.officerTourSeen = true end
    end
    return true
end


build = function()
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
        local steps = self.steps or STEPS
        local step = steps[self.index]
        self.count:SetText(string.format("%s  %d / %d", self.name or L["Officer tour"], self.index, #steps))
        self.title:SetText(step.title)
        self.body:SetText(step.text)
        self.back:SetShown(self.index > 1)
        self.next.label:SetText(self.index < #steps and L["Next"] or L["Done"])
    end
    f.back:SetScript("OnClick", function() f.index = math.max(1, f.index - 1); f:Render() end)
    f.next:SetScript("OnClick", function()
        if f.index >= #(f.steps or STEPS) then f:Hide() else f.index = f.index + 1; f:Render() end
    end)
    f.show:SetScript("OnClick", function()
        local step = (f.steps or STEPS)[f.index]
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
    self:ShowRoleTour("Officer")
end

-- /outlawos tour: your own role's tour; /outlawos tour raid | events | recruiter | officer | member opens that one.
function GuildOS:ShowMyTour()
    local role = self:MyLeaderRole()
    if role then self:ShowRoleTour(role) else self:ShowMemberTour() end
end

function GuildOS:ShowMemberTour()
    frame = frame or build()
    frame.steps, frame.name = MEMBER_STEPS, L["Member tour"]
    frame.index = 1
    frame:Render()
    frame:Show()
    if GuildOSDB then GuildOSDB.memberTourSeen = true end
end

-- Once, a line in chat for an officer who has not seen it: no popup in the way of their first login.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(120, function()
        GuildOS:SafeCall(function()
            if type(GuildOSDB) ~= "table" or not GuildOS.isGuilded then return end
            local role = GuildOS:MyLeaderRole()
            GuildOSDB.roleToursSeen = GuildOSDB.roleToursSeen or {}
            if role then
                if GuildOSDB.roleToursSeen[role] or (role == "Officer" and GuildOSDB.officerTourSeen) then return end
                GuildOSDB.roleToursSeen[role] = true
                GuildOS:Print(string.format(L["New: a short tour of your role as %s. Type /outlawos tour to take it."], role))
            else
                if GuildOSDB.memberTourSeen then return end
                GuildOSDB.memberTourSeen = true
                GuildOS:Print(L["New: a short tour of what OutlawOS can do for you. Type /outlawos tour to take it."])
            end
        end)
    end)
end)
