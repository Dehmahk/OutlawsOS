----------------------------------------------------------------------
-- OutlawOS - Command hub (2.01.01)
-- Makes the slash commands easier without changing or removing any of them:
--   /oos, /oo           short for /outlawos. Bare /oos opens the command menu (bare /outlawos still opens the roster).
--   /outlawos menu      the same menu: every command with a line about it, click to run (officer ones only for officers).
--   /marks /raffle /lotw /away   one-word shortcuts for /outlawos marks|raffle|lotw and /timeaway.
--   /holiday            opens whichever festival is running.
--   typos               /outlawos mark -> marks; a near miss says "did you mean ...?" instead of opening the roster.
-- The old command handler is wrapped, never replaced: it still answers everything it did, and a word it knows is
-- passed straight through. Only a word it does NOT know is looked at here.
----------------------------------------------------------------------
local H = {}
GuildOS.CmdHub = H

-- Words we turn into the real verb when the old handler did not know them.
H.ALIASES = {
    m = "marks", mark = "marks", marx = "marks", shop = "marks", crate = "marks", crates = "marks",
    r = "raffle", rafle = "raffle",
    l = "lotw", location = "lotw",
    cfg = "settings", config = "settings", options = "settings", setting = "settings",
    new = "whatsnew", news = "whatsnew", version = "whatsnew",
    s = "style", themes = "style", theme = "style",
    h = "help", ["?"] = "help", cmds = "commands",
    festival = "event", festivals = "event",
    away = "away", leave = "away",
    q = "quiet", mute = "quiet",
}

-- Every verb the old handler answers, used only to suggest a spelling after it said "unknown".
H.VERBS = { "alliance", "ally", "analytics", "attune", "avail", "backup", "ban", "bank", "banlist", "board", "bosslog", "bulletin", "capsule",
    "cal", "calendar", "changelog", "cleanup", "commands", "companion", "cons", "craft", "cta", "debug", "digest",
    "discord", "dkp", "errors", "event", "export", "find", "gc", "guildmap", "help", "keepsakes", "lfg", "lm", "lotw",
    "map", "market", "marks", "mem", "memory", "mentions", "menu", "minimap", "myalts", "note", "offer", "open", "order",
    "perf", "points", "poll", "polls", "probe", "pug", "quiet", "raffle", "recruit", "reset", "restore", "roster",
    "scan", "scout", "search", "selftest", "senddiag", "settings", "signup", "size", "specs", "stats", "style", "sync",
    "tempban", "template", "loadtimes", "roadmap", "sub", "subs", "tour", "trial", "unban", "unsignup", "web", "whatsnew", "wish" }

-- The menu. { command, what it does, officer-only, needs-more-typing }
H.MENU = {
    { "Everyday", {
        { "/outlawos", "Open the guild roster" },
        { "/outlawos marks", "Marks: shop, crates, gifts, your profile, history" },
        { "/outlawos marks report", "Crate history, your last 7 days, the guild crate board" },
        { "/outlawos marks shards", "Shard shop: everything Shards can buy, with sort and filter" },
        { "/outlawos open roster", "Open a tab by name (roster, raids, loot, guild ...)", false, true },
        { "/outlawos find ", "Search members by name, class, level or note", false, true },
        { "/outlawos calendar", "Guild calendar and events" },
        { "/outlawos polls", "Guild polls" },
        { "/outlawos bulletin", "Guild bulletin board" },
        { "/outlawos bank", "Guild bank" },
        { "/outlawos map", "The live guild map" },
        { "/outlawos pug", "Check who you are grouped with" },
        { "/holiday", "Open the festival that is running" },
        { "/timeaway", "Tell the guild you will be away" },
        { "/outlawos whatsnew", "What changed in this version" },
        { "/outlawos roadmap", "What's coming in OutlawOS" },
        { "/outlawos sub", "List yourself as a raid substitute (sub off to stop, subs to see who)", false, true },
        { "/outlawos capsule", "A note to your future self, opened on its date" },
        { "/outlawos bosslog", "Your boss kills and wipes" },
    } },
    { "You", {
        { "/outlawos settings", "Open Settings" },
        { "/outlawos settings export", "Copy your settings to take to another character or PC" },
        { "/outlawos quiet", "Quiet mode: festival sounds and effects off or on" },
        { "/outlawos style", "List the interface styles, or switch" },
        { "/outlawos myalts", "Detect and link your own alts" },
        { "/outlawos avail", "List yourself as available for a group" },
        { "/outlawos mentions", "Name mention alerts" },
        { "/outlawos craft ", "Who can craft an item", false, true },
        { "/outlawos tour", "A short tour of your role" },
    } },
    { "Raid and loot", {
        { "/outlawos specs", "Scan group talent specs" },
        { "/outlawos points", "Points and DKP window" },
        { "/outlawos signup ", "Sign up for a raid core", false, true },
        { "/outlawos export attendance", "Export roster, attendance or loot" },
    } },
    { "Officers", {
        { "/outlawos marks grant ", "Grant Marks: /outlawos marks grant <name> <amount> ...", true, true },
        { "/outlawos marks vouchers", "Unpaid crate gold vouchers", true },
        { "/outlawos marks report circ", "Marks in circulation", true },
        { "/outlawos raffle mail", "Draft the prize mails for the latest raffle winners", true },
        { "/outlawos lotw queue", "Queue future weeks of Location of the Week", true },
        { "/outlawos cta ", "Call to Arms: rally the guild", true, true },
        { "/outlawos event", "Each festival's progress, and who is on an old version", true },
        { "/outlawos banlist", "Open the ban list", true },
        { "/outlawos scout", "Scan for unguilded recruits", true },
    } },
    { "Help", {
        { "/outlawos help", "The full command list in chat" },
        { "/outlawos sync", "Force a full data sync" },
        { "/outlawos errors", "Show recent errors" },
        { "/outlawos selftest", "Run the built-in self test" },
    } },
}

local function officer()
    local ok, v = pcall(function() return GuildOS:IsOfficer() end)
    return ok and v and true or false
end

----------------------------------------------------------------------
-- Words: aliases, unique prefixes, near misses
----------------------------------------------------------------------
local function dist(a, b)
    local la, lb = #a, #b
    if math.abs(la - lb) > 2 then return 9 end
    local prev = {}
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        local cur = { [0] = i }
        for j = 1, lb do
            local c = (a:sub(i, i) == b:sub(j, j)) and 0 or 1
            cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + c)
        end
        prev = cur
    end
    return prev[lb]
end

-- Returns the verb to run instead (and true when it is safe to just run it), or a suggestion only.
function H:Resolve(word)
    word = (word or ""):lower()
    if word == "" then return nil end
    local al = self.ALIASES[word]
    if al then return al, true end
    if #word >= 2 then
        local hit, n = nil, 0
        for _, v in ipairs(self.VERBS) do
            if v:sub(1, #word) == word then hit = v; n = n + 1 end
        end
        if n == 1 then return hit, true end
    end
    local best, bd, tie = nil, 9, false
    for _, v in ipairs(self.VERBS) do
        local d = dist(word, v)
        if d < bd then best, bd, tie = v, d, false elseif d == bd then tie = true end
    end
    local limit = (#word >= 5) and 2 or 1
    if best and bd <= limit and not tie then return best, false end
    return nil
end

----------------------------------------------------------------------
-- The wrapper around the old handler
----------------------------------------------------------------------
local orig

local function runOrig(msg)
    -- Run the old handler and learn whether it answered "Unknown command" (and kept it from opening the roster then).
    local unknown = false
    local oPrint, oToggle = GuildOS.Print, GuildOS.ToggleRoster
    GuildOS.Print = function(self, m, ...)
        if type(m) == "string" and m:find("Unknown command", 1, true) then unknown = true; return end
        return oPrint(self, m, ...)
    end
    GuildOS.ToggleRoster = function(...)   -- only the "unknown word" branch is kept from opening the roster
        if unknown then return end
        return oToggle(...)
    end
    local ok, err = pcall(orig, msg)
    GuildOS.Print, GuildOS.ToggleRoster = oPrint, oToggle
    if not ok then error(err, 0) end
    return unknown
end

function H:Handle(msg)
    msg = strtrim(msg or "")
    local word, rest = msg:match("^(%S+)%s*(.-)$")
    if word and word:lower() == "menu" then self:Show(); return end
    if not word then return orig(msg) end
    local unknown = runOrig(msg)
    if not unknown then return end
    local v, safe = self:Resolve(word)
    if v == "away" then
        local f = SlashCmdList and SlashCmdList["OUTLAWOSLEAVE"]
        if f then f(rest) return end
    elseif v and safe then
        return orig(v .. (rest ~= "" and (" " .. rest) or ""))
    elseif v then
        GuildOS:Print(string.format("Unknown command '%s'. Did you mean |cffFFD700/outlawos %s|r? Type |cffFFD700/oos|r for the menu.", word, v))
        return
    end
    GuildOS:Print(string.format("Unknown command '%s'. Type |cffFFD700/oos|r for the menu or |cffFFD700/outlawos help|r for the list.", word))
end

----------------------------------------------------------------------
-- /holiday
----------------------------------------------------------------------
function H:Holiday()
    local F = GuildOS.Festivals
    if not (F and F.Active) then GuildOS:Print("Festivals are not loaded."); return end
    local act = F:Active()
    if #act == 0 then
        local names = {}
        for _, d in ipairs(F.LIST or {}) do names[#names + 1] = d.label end
        GuildOS:Print("No festival is running right now. They are: " .. table.concat(names, ", ") .. ".")
        return
    end
    F:Open(act[1].id)
    if #act > 1 then
        local names = {}
        for _, d in ipairs(act) do names[#names + 1] = d.label end
        GuildOS:Print("Running now: " .. table.concat(names, ", ") .. ". They share the Festivals tab.")
    end
end

----------------------------------------------------------------------
-- The menu window
----------------------------------------------------------------------
local ROW_H, W = 24, 560

local function runEntry(e)
    local cmd = e[1]
    if e[4] then
        if ChatFrame_OpenChat then ChatFrame_OpenChat(cmd:find("%s$") and cmd or (cmd .. " ")) end
        return
    end
    local rest = cmd:match("^/outlawos%s*(.*)$")
    if rest then
        H:Handle(rest)
    else
        local slash, arg = cmd:match("^/(%S+)%s*(.*)$")
        if slash == "holiday" then H:Holiday()
        elseif slash == "timeaway" and SlashCmdList and SlashCmdList["OUTLAWOSLEAVE"] then SlashCmdList["OUTLAWOSLEAVE"](arg or "") end
    end
end

function H:Rows(filter)
    local out = {}
    local isOff = officer()
    filter = (filter or ""):lower()
    for _, sec in ipairs(self.MENU) do
        local rows = {}
        for _, e in ipairs(sec[2]) do
            if (not e[3]) or isOff then
                local hay = (e[1] .. " " .. e[2]):lower()
                if filter == "" or hay:find(filter, 1, true) then rows[#rows + 1] = e end
            end
        end
        if #rows > 0 then
            out[#out + 1] = { head = sec[1] }
            for _, e in ipairs(rows) do out[#out + 1] = { e = e } end
        end
    end
    return out
end

function H:Show()
    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "OutlawOSCommandMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        self.frame = f
        f:SetSize(W, 520)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 14, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
            f:SetBackdropColor(0.05, 0.04, 0.08, 0.96)
            f:SetBackdropBorderColor(0.85, 0.7, 0.3, 1)
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSCommandMenu") end

        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        t:SetPoint("TOPLEFT", 16, -14); t:SetText("OutlawOS commands")
        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 16, -36); hint:SetText("Click a line to run it. /oos opens this. Anything with ... waits for you to finish typing.")
        local x = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        x:SetPoint("TOPRIGHT", -2, -2)

        local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        box:SetSize(180, 20); box:SetPoint("TOPRIGHT", -36, -34); box:SetAutoFocus(false)
        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("RIGHT", box, "LEFT", -6, 0); lbl:SetText("Search")
        box:SetScript("OnTextChanged", function(self) H:Layout(self:GetText()) end)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        f.box = box

        local sf = CreateFrame("ScrollFrame", "OutlawOSCommandMenuScroll", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 12, -62); sf:SetPoint("BOTTOMRIGHT", -30, 12)
        local content = CreateFrame("Frame", nil, sf)
        content:SetSize(W - 50, 10)
        sf:SetScrollChild(content)
        f.content = content; f.sf = sf; f.pool = {}
    end
    f:Show()
    f.box:SetText("")
    self:Layout("")
end

function H:Layout(filter)
    local f = self.frame
    if not f then return end
    local rows = self:Rows(filter)
    local y = 0
    for i, r in ipairs(rows) do
        local b = f.pool[i]
        if not b then
            b = CreateFrame("Button", nil, f.content)
            b:SetHeight(ROW_H)
            b:SetPoint("LEFT", 0, 0); b:SetPoint("RIGHT", 0, 0)
            b.cmd = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            b.cmd:SetPoint("LEFT", 6, 0); b.cmd:SetWidth(210); b.cmd:SetJustifyH("LEFT")
            b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.desc:SetPoint("LEFT", 222, 0); b.desc:SetWidth(280); b.desc:SetJustifyH("LEFT")
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
            b:SetScript("OnClick", function(self)
                if self.entry then
                    local e = self.entry
                    f:Hide()
                    runEntry(e)
                end
            end)
            f.pool[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -y)
        b:SetPoint("TOPRIGHT", f.content, "TOPRIGHT", 0, -y)
        if r.head then
            b.entry = nil
            b.cmd:SetText("|cff00CCFF" .. r.head .. "|r"); b.desc:SetText("")
        else
            b.entry = r.e
            local shown = r.e[1]
            if r.e[4] then shown = shown:gsub("%s+$", "") .. " ..." end
            b.cmd:SetText("|cffFFD700" .. shown .. "|r"); b.desc:SetText(r.e[2])
        end
        b:Show()
        y = y + ROW_H
    end
    for i = #rows + 1, #f.pool do f.pool[i]:Hide() end
    f.content:SetHeight(math.max(y, 10))
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
orig = SlashCmdList and SlashCmdList["GUILDOS"]
if orig then
    SlashCmdList["GUILDOS"] = function(msg) H:Handle(msg) end
end

local function shortcut(key, words, fn)
    if not SlashCmdList then return end
    for i, w in ipairs(words) do _G["SLASH_" .. key .. i] = w end
    SlashCmdList[key] = fn
end

shortcut("OUTLAWOSHUB", { "/oos", "/oo" }, function(msg)
    msg = strtrim(msg or "")
    if msg == "" then H:Show() else H:Handle(msg) end
end)
shortcut("OUTLAWOSMARKS", { "/marks" }, function(msg) H:Handle(strtrim("marks " .. (msg or ""))) end)
shortcut("OUTLAWOSRAFFLE", { "/raffle" }, function(msg) H:Handle(strtrim("raffle " .. (msg or ""))) end)
shortcut("OUTLAWOSLOTW", { "/lotw" }, function(msg) H:Handle(strtrim("lotw " .. (msg or ""))) end)
shortcut("OUTLAWOSAWAY", { "/away" }, function(msg)
    local f = SlashCmdList["OUTLAWOSLEAVE"]
    if f then f(msg or "") else GuildOS:Print("Away is not loaded.") end
end)
shortcut("OUTLAWOSHOLIDAY", { "/holiday", "/festival" }, function() H:Holiday() end)
