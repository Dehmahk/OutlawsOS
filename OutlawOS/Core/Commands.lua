----------------------------------------------------------------------
-- Guild OS - Slash Commands
-- /outlawos and /outlawos dispatch table.
----------------------------------------------------------------------

-- Primary slash command: /outlawos and /outlawos
SLASH_GUILDOS1 = "/guildos"
SLASH_GUILDOS2 = "/gos"
-- A slash word works only under the key of the SlashCmdList entry that answers it, and the one entry here is
-- GUILDOS: /outlawos and /outlawsos were registered under keys with no handler, so they did nothing.
SLASH_GUILDOS3 = "/outlawos"
SLASH_GUILDOS4 = "/outlawsos"


local L = GuildOS.L

----------------------------------------------------------------------
-- /outlawos help listing
--
-- Lives in helpers so the command branch stays a single call. Colour
-- escapes are built here and never stored inside an L[] key, so a
-- translation can never break "|cff......" / "|r".
----------------------------------------------------------------------
local HELP_HEADER_COLOR = "|cff00CCFF"   -- section headers
local HELP_CMD_COLOR    = "|cffFFD700"   -- command verbs (addon gold)

local function helpHeader(text)
    GuildOS:Print(HELP_HEADER_COLOR .. text .. "|r")
end

local function helpLine(verb, desc)
    GuildOS:Print("  " .. HELP_CMD_COLOR .. verb .. "|r  " .. desc)
end

local function printHelp()
    GuildOS:Print(HELP_CMD_COLOR .. L["OutlawOS commands (/outlawos or /outlawos):"] .. "|r")

    helpHeader(L["General"])
    helpLine("/outlawos",             L["Open OutlawOS"])
    helpLine("/oos", "Short for /outlawos. On its own it opens the command menu (also /outlawos menu). Also /marks, /raffle, /lotw, /away, /holiday")
    helpLine("/outlawos open <feature>", L["Open a tab (roster, raids, loot, guild...)"])
    helpLine("/outlawos find <text>", L["Search members by name, class, level or note"])
    helpLine("/outlawos marks", "Open the Marks window: shop, gifts, profile, guild and history")
    helpLine("/outlawos marks shards", "Shard shop: everything Shards can buy, with sort and filter")
    helpLine("/outlawos marks check", "Officers: Marks totals, negative balances and a fingerprint to compare")
    helpLine("/outlawos template", "Officers: ready-made mail and chat drafts (welcome, inactive, trial, thanks)")
    helpLine("/outlawos capsule [write [months]]", "A note to your future self, opened on its date")
    helpLine("/outlawos sub [role] [note] | sub off | subs", "List yourself as a substitute for raids, or see who is")
    helpLine("/outlawos bosslog [days]", "Your boss kills and wipes (this computer only)")
    helpLine("/outlawos roadmap", "What's coming in OutlawOS")
    helpLine("/outlawos errors report", "One box to copy with everything needed to find a problem")
    helpLine("/outlawos loadtimes", "Which parts of OutlawOS were slowest to start")
    helpLine("/outlawos marks vouchers", "List unpaid crate gold vouchers (officers see everyone's)")
    helpLine("/outlawos raffle mail [all]", "Officers: draft the prize mails for the latest Sunday Raffle winners")
    helpLine("/outlawos lotw queue [list|clear N]", "Officers: queue future weeks of Location of the Week; it posts itself when the week starts")
    helpLine("/outlawos whatsnew", "What changed in this version")
    helpLine("/outlawos settings export|import|undo", "Copy your Settings page to another character or PC, or take an import back")
    helpLine("/outlawos marks report [history|week|board|circ]", "Crate history and pity, your last 7 days, the guild crate board, or (officers) Marks in circulation")
    helpLine("/outlawos marks crates on|off|test", "Show or hide the small panel when a guildmate opens a crate, or play a sample")
    helpLine("/outlawos marks sounds on|off", "Turn the sound other members' profile cards play on or off")
    helpLine("/outlawos marks grant|void <name> ...", "Officers: grant Marks, or void a ledger entry")
    helpLine("/outlawos keepsakes share|log|stats", "Share your collection, see the award history, or see your standing")
    helpLine("/outlawos analytics",   L["Guild analytics and activity stats"])
    helpLine("/outlawos map",         L["Open the live guild map"])
    helpLine("/outlawos style [name]", L["List the interface styles, or switch to one"])
    helpLine("/outlawos pug",         L["Check who you're grouped with"])
    helpLine("/outlawos calendar",    L["Guild calendar and events"])
    helpLine("/outlawos polls",       L["Guild polls"])
    helpLine("/outlawos bulletin",    L["Guild bulletin board"])
    helpLine("/outlawos bank [sort [all] | stop | sync | need]", L["Guild bank: open, organize the tab, ask for it, what it needs"])
    helpLine("/outlawos cta [type] [message]", L["Call to Arms: rally the guild (officers)"])
    helpLine("/outlawos ally",        L["Alliance status and allied guilds"])

    helpHeader(L["Raid and loot"])
    if GuildOS.LootMaster then helpLine("/outlawos lm", L["Master Loot helper status"]) end  -- not on retail (ADR-0026)
    if GuildOS.Points then helpLine("/outlawos points", L["Points and DKP window"]) end
    if GuildOS.TradeCouncil then   -- retail's loot council by trade (issue #185)
        helpLine("/outlawos offer [item]", L["Offer a tradeable item to the raid, or open the loot council"])
    end
    if GuildOS.ConsumableChecker then  -- Anniversary and retail, not Forever (ADR-0014, issue #187)
        helpLine("/outlawos cons",      L["Check raid consumables"])
    end
    helpLine("/outlawos specs",         L["Scan group talent specs"])
    helpLine("/outlawos export <what>", GuildOS.LootTracker and L["Export roster, attendance or loot"]
        or L["Export roster or attendance"])   -- the loot history is on retail too since issue #183
    if GuildOS.Companion then helpLine("/outlawos web [on|off]", L["Copy your guild into the web companion"]) end
    if GuildOS.CompanionImport then helpLine("/outlawos roster", L["Bring the raid roster in from the website"]) end

    helpHeader(L["Personal"])
    helpLine("/outlawos avail",         L["List yourself as available for a group"])
    helpLine("/outlawos signup <core>", L["Sign up for a raid core"])
    helpLine("/outlawos mentions",      L["Name mention alerts"])
    helpLine("/outlawos market",  L["Marketplace extras: meet, zone, stale, digest, cap, dnt"])
    helpLine("/outlawos discord Name Name",  L["Tick Discord (D) on those trials; 'discord off Name' clears it"])
    helpLine("/outlawos tour",          L["A short tour of your role (also: tour officer, raid, events, recruiter, member)"])
    helpLine("/outlawos myalts",        L["Detect and link your own alts"])
    if GuildOS.AttunementTracker then  -- TBC content (ADR-0014)
        helpLine("/outlawos attune",    L["Your attunement progress"])
    end
    helpLine("/outlawos craft <item>",  L["Who can craft an item"])
    helpLine("/outlawos order <item>",  L["Ask the guild's crafters to make an item"])

    helpHeader(L["Diagnostics"])
    helpLine("/outlawos sync",     L["Force a full data sync"])
    helpLine("/outlawos selftest", L["Run the built-in self test"])
    helpLine("/outlawos errors",   L["Show recent errors"])
    helpLine("/outlawos size 1024x768", "Size the window as a smaller screen shows it (full: fill yours)")
    helpLine("/outlawos perf mem", "How much saved data each store holds")
    helpLine("/outlawos perf [reset]", L["Where OutlawOS spends its time since login, or zero the counters"])
    helpLine("/outlawos senddiag [log]", "Copy send counts and what went out before a throttle warning; log shows the saved warnings")
    helpLine("/outlawos event", "Officers: each running festival's progress, and who is on an old OutlawOS")
    helpLine("/outlawos quiet", "Quiet mode: every festival song, effect, sound and splat off (again to turn it back on)")
    helpLine("/outlawos meshdiag", "Copy mesh send counts and the last 24 transport sends")
    helpLine("/outlawos probe",    L["Record this client's facts for support"])
    helpLine("/outlawos probe chat", L["Post two test lines in guild chat to see whether an addon may post on its own"])
    helpLine("/outlawos probe channel", L["Join a temporary channel to see whether an addon message may go through one"])
    helpLine("/outlawos style preview", L["Show the Forever style's pieces side by side"])
    helpLine("/outlawos debug",    L["Toggle debug output"])

    -- These verbs are refused inside their own modules for non-officers, so
    -- showing them to a member would only advertise commands that do nothing.
    if GuildOS:IsOfficer() then
        helpHeader(L["Officers"])
        helpLine("/outlawos ban <name>",            L["Ban a player from invites"])
        helpLine("/outlawos tempban <name> <days>", L["Ban a player for a number of days"])
        helpLine("/outlawos unban <name>",          L["Lift a ban"])
        helpLine("/outlawos banlist",               L["Open the ban list"])
        helpLine("/outlawos note <name> <text>",    L["Add an officer note"])
        if GuildOS.Wishlist then helpLine("/outlawos wish", L["Open the loot wishlist"]) end
        helpLine("/outlawos scout",                 L["Scan for unguilded recruits"])
        helpLine("/outlawos ally create <tag> <name>", L["Found an alliance with other guilds"])
        helpLine("/outlawos ally invite <officer>",    L["Invite a guild into the alliance"])
        helpLine("/outlawos ally leave",               L["Leave the alliance"])
    end
end

----------------------------------------------------------------------
-- What a command and a button share (#142): every /outlawos command has a way in
-- from the interface too, and both call the one function here, so the button
-- does exactly what the command does.
----------------------------------------------------------------------
function GuildOS:CollectMyDataNow()
    if not GuildOS.DataCollector then return end
    GuildOS.DataCollector:CollectMyData()
    GuildOS:Print(L["Data collected."])
end

function GuildOS:MergeRaidSessions()
    if not GuildOS.RaidTracker then return end
    GuildOS:Print(L["Merging duplicate raid sessions\226\128\166"])
    if GuildOS.RaidTracker:MergeDuplicateSessions() == 0 then
        GuildOS:Print(L["|cffAAAAAA[OutlawOS] No duplicates found.|r"])
    end
end

-- Start-up problems first: the ring below is capped and shared with runtime
-- errors, so it can already have lost them.
function GuildOS:ShowErrors()
    local startup = GuildOS:ListStartupProblems()
    local shown = {}
    if #startup > 0 then
        GuildOS:Print(string.format(L["%d start-up problem(s):"], #startup))
        for _, line in ipairs(startup) do
            shown[line] = true
            GuildOS:Print("|cffFF8800" .. line .. "|r")
        end
    end
    -- The ring also holds the start-up problems just listed; skip those.
    local ring, rest = (GuildOS.State and GuildOS.State.errors) or {}, {}
    for _, e in ipairs(ring) do
        if not shown[e.msg] then rest[#rest + 1] = e end
    end
    if #rest == 0 then
        if #startup == 0 then GuildOS:Print(L["No errors recorded this session."]) end
    else
        GuildOS:Print(string.format(L["%d recent error(s):"], #rest))
        for i = math.max(1, #rest - 9), #rest do
            GuildOS:Print("|cffFF4444" .. (rest[i].msg or "?") .. "|r")
        end
    end
end

-- Whether this client is the Master Looter, as one line.
function GuildOS:LootMasterStatus()
    if not GuildOS.LootMaster then return nil end
    return GuildOS.LootMaster:IsMasterLooter() and L["Loot Master mode active. Open loot to start."]
        or L["You are not the Master Looter."]
end

-- The string to paste into the web companion, in a popup; or why there is none.
function GuildOS:ShowWebString()
    local C = GuildOS.Companion
    if not C then return end
    if not C:IsEnabled() then
        GuildOS:Print(L["The web companion is off. Turn it on with /outlawos web on."])
        return
    end
    local text, countOrErr = C:Build()
    if text then
        GuildOS:ShowExportPopup(string.format(L["Web Companion (%d members)"], countOrErr), text)
    else
        GuildOS:Print(L["|cffFF4444Export failed:|r "] .. tostring(countOrErr))
    end
end

-- Every Guild OS record of this guild, gone, and the interface reloaded.
function GuildOS:EraseGuildData()
    if GuildOS.guildKey and GuildOSDB then GuildOSDB[GuildOS.guildKey] = nil end
    ReloadUI()
end

-- The verbs of what retail does not have (ADR-0026): no Master Loot, and no soft reserves (softres.it
-- runs Classic raids only). Each module is absent, so its verb says so rather than doing nothing or
-- raising. The site's verbs (web, companion, roster) are retail's too since issue #182, equity since
-- issue #183, and points, dkp and wish since issue #185.
local RETAIL_ABSENT = { "^lm$", "^lm%s", "^lootmaster$", "^softres" }

local function absentHere(msg)
    if not GuildOS.Client.isRetail then return false end
    for _, pat in ipairs(RETAIL_ABSENT) do
        if msg:match(pat) then return true end
    end
    return false
end

local function handleCommand(msg)
    msg = strtrim(msg or "")
    if GuildOS.Aux and GuildOS.Aux.Cx and GuildOS.Aux:Cx(msg) then return end
    if absentHere(msg) then
        GuildOS:Print(L["Not available on this client."])
        return
    end
    -- Deliberately the first branch: "help", "?" and "commands" are exact
    -- literals, so this can never swallow another verb, and sitting at the top
    -- means no present or future prefix pattern below can ever swallow them.
    if msg == "help" or msg == "?" or msg == "commands" then
        printHelp()
    elseif msg == "scan" then
        GuildOS:CollectMyDataNow()
    elseif msg == "selftest" then
        if GuildOS.SelfTest then GuildOS.SelfTest:Run() end
    elseif msg == "discord" or msg:find("^discord ") then
        -- /outlawos discord Name Name ...  ticks D (joined the Discord) on those trials; "off" clears it.
        local rest = strtrim(msg:sub(8))
        local on = true
        if rest:lower():find("^off%f[%s]") or rest:lower() == "off" then on = false; rest = strtrim(rest:sub(4))
        elseif rest:lower():find("^on%f[%s]") or rest:lower() == "on" then rest = strtrim(rest:sub(3)) end
        local names = {}
        for n in rest:gmatch("[^%s,;]+") do names[#names + 1] = (n:gsub("^@", "")) end
        if #names == 0 then
            GuildOS:Print(L["Usage: /outlawos discord [off] Name Name ... (ticks D, joined the Discord, on those trials)"])
        elseif not GuildOS:IsOfficer() or not GuildOS.TrialTracker then
            GuildOS:Print(L["Only officers can set the Discord tick."])
        else
            local done, same, missing = GuildOS.TrialTracker:SetDiscordMany(names, on)
            GuildOS:Print(string.format(L["Discord %s for %d: %s. Already so: %d. No trial found: %s."], on and "ticked" or "cleared",
                #done, #done > 0 and table.concat(done, ", ") or "-", #same, #missing > 0 and table.concat(missing, ", ") or "-"))
        end
    elseif msg == "market" or msg:find("^market ") then
        -- /outlawos market meet <place> | zone on|off | stale show|hide | digest | cap list | cap <rank> <posts> | dnt [add|remove name]
        if GuildOS.Market and GuildOS.Market.Plus then GuildOS.Market.Plus.Command(msg:sub(7)) end
    elseif msg == "tour" or msg:find("^tour ") then
        local which = msg:match("^tour%s+(%S+)")
        local map = { officer = "Officer", raid = "Raid Leader", raidleader = "Raid Leader", events = "Event Organizer",
            event = "Event Organizer", organizer = "Event Organizer", recruiter = "Recruiter", recruit = "Recruiter" }
        if which == "member" then GuildOS:ShowMemberTour()
        elseif which and map[which] then
            if not GuildOS:ShowRoleTour(map[which]) then GuildOS:ShowMemberTour() end
        else GuildOS:ShowMyTour() end
    elseif msg == "raidsignup" or msg == "raidsign" then
        if GuildOS.ShowRaidSignupFrame then GuildOS:ShowRaidSignupFrame() end
    elseif msg == "myalts" then
        if GuildOS.AltAutoDetect then GuildOS.AltAutoDetect:PromptNow() end
    elseif msg == "sync" then
        if GuildOS.CommSystem then
            GuildOS.CommSystem:FullSync()
        end
    elseif msg == "cleanup" then
        if not GuildOS:IsOfficer() then GuildOS:Print("Cleanup is for officers.") else GuildOS:CleanupDeparted() end
    elseif msg == "perf" then
        -- A copy-paste box (select all, Ctrl+C), since the chat output is too long to scroll back through.
        if GuildOS.EKO and GuildOS.EKO.TextPopup then
            local lines = GuildOS.Perf:Lines()
            for i, l in ipairs(lines) do lines[i] = (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
            GuildOS.EKO:TextPopup("OutlawOS performance", "Select all and copy, then paste it to me.", table.concat(lines, "\n"))
        else
            GuildOS.Perf:Print()
        end
    elseif msg == "marks" or msg:match("^marks ") then
        local M = GuildOS.Marks
        if not M then GuildOS:Print("Not loaded.") return end
        local sub, rest = msg:match("^marks%s+(%S+)%s*(.*)$")
        if not sub then
            if GuildOS.MarksPanel then GuildOS.MarksPanel:Toggle() end
        elseif sub == "check" then
            if not (GuildOS:IsOfficer() or M:IsGM()) then GuildOS:Print("That check is for officers.") return end
            for _, l in ipairs(M:IntegrityLines() or {}) do GuildOS:Print(l) end
        elseif sub == "shards" then
            if GuildOS.ShardShop then GuildOS.ShardShop:Show() end
        elseif sub == "balance" then
            local who = rest ~= "" and rest or M.me()
            local b = M:Breakdown(who)
            GuildOS:Print(string.format("Marks for %s: %d (Notoriety %d, mentors %d, claims %d, grants %d, gifts %d, boosts %d, spent %d).", M:Proper(b.fam), b.balance, b.notoriety, b.mentor, b.claims, b.granted, b.gifts, b.bonus, b.spent))
        elseif sub == "sounds" then
            local v = rest:lower():match("^(%S+)")
            GuildOS.db.settings = GuildOS.db.settings or {}
            if v == "on" then GuildOS.db.settings.marksSoundOff = nil elseif v == "off" then GuildOS.db.settings.marksSoundOff = true end
            GuildOS:Print("Profile sounds are " .. (GuildOS.db.settings.marksSoundOff and "off" or "on") .. ". /outlawos marks sounds on|off")
        elseif sub == "vouchers" then
            local officer = GuildOS:IsOfficer()
            local list = M:Vouchers(not officer)
            local n = 0
            for _, vo in ipairs(list) do
                if not vo.paid and n < 15 then n = n + 1; GuildOS:Print(M:Proper(vo.fam) .. ": " .. M:GoldText(vo.amt) .. " voucher from " .. date("%d %b", vo.at) .. " (unpaid)") end
            end
            if n == 0 then GuildOS:Print("No unpaid gold vouchers.") end
            if officer then GuildOS:Print("This week: " .. M:GoldText(M:VoucherWeek()) .. " of " .. M:GoldText(M.GOLD_CAP_WEEK) .. " won.") end
        elseif sub == "report" then
            local id = rest:lower():match("^(%S+)") or "history"
            if id == "circ" and not (GuildOS:IsOfficer() or M:IsGM()) then GuildOS:Print("That report is for officers.") return end
            if id == "all" then id = "boardall" end
            local P = GuildOS.MarksPanel
            if P and P.Report and P.Info then P:Report(id)
            else for _, l in ipairs(M:ReportLines(id)) do GuildOS:Print(l) end end
        elseif sub == "crates" then
            local v = rest:lower():match("^(%S+)")
            GuildOS.db.settings = GuildOS.db.settings or {}
            if v == "on" then GuildOS.db.settings.marksCratesOff = nil elseif v == "off" then GuildOS.db.settings.marksCratesOff = true
            elseif v == "test" and GuildOS.CrateOpen then GuildOS.CrateOpen:Test(2) return end
            GuildOS:Print("Guild crate openings are " .. (GuildOS.db.settings.marksCratesOff and "off" or "on") .. ". /outlawos marks crates on|off|test")
        elseif sub == "resetspin" then
            if not (IsGuildLeader and IsGuildLeader()) then GuildOS:Print("Only the Guild Master can use this.") return end
            GuildOS.db.marksSpinTest = true
            GuildOS:Print("Lucky Draw: you have one free TEST spin (nothing is paid, nothing is saved). Open Marks > Earn. Run this again for another.")
            if GuildOS.MarksPanel and GuildOS.MarksPanel.Paint then pcall(GuildOS.MarksPanel.Paint, GuildOS.MarksPanel) end
        elseif sub == "table" or sub == "practice" then
            if GuildOS.MarksTable and GuildOS.MarksTable.Practice then GuildOS.MarksTable:Practice(rest:match("%d")) else GuildOS:Print("The table needs a full WoW restart after this update.") end
        elseif sub == "sit" or sub == "invite" then
            -- The same as the right-click line, for when a menu leaves it out: /outlawos marks sit <name> (or your target).
            local who = rest:match("^%s*(.-)%s*$")
            if who == "" and UnitExists("target") and UnitIsPlayer("target") then who = UnitName("target") end
            if who == "" then GuildOS:Print("/outlawos marks sit <name>  (or target a guildmate first)") return end
            if GuildOS.MarksTable and GuildOS.MarksTable.Invite then GuildOS.MarksTable:Invite(who) else GuildOS:Print("The table needs a full WoW restart after this update.") end
        elseif sub == "testfund" then
            if not (IsGuildLeader and IsGuildLeader()) then GuildOS:Print("Only the Guild Master can use the test fund.") return end
            local v = rest:lower():match("^(%S+)")
            if v == "off" then GuildOS.db.marksTestFund = 0
            elseif tonumber(v) then GuildOS.db.marksTestFund = math.max(0, math.min(1000000, math.floor(tonumber(v)))) end
            M:Dirty()
            GuildOS:Print("Marks test fund: " .. (tonumber(GuildOS.db.marksTestFund) or 0) .. " (this computer only, never synced). /outlawos marks testfund <amount|off>")
            if GuildOS.MarksPanel and GuildOS.MarksPanel.Paint then pcall(GuildOS.MarksPanel.Paint, GuildOS.MarksPanel) end
        elseif sub == "report" then
            -- /outlawos marks report [days|all]: what people buy, for balancing (also in the Shop's Admin tab)
            local arg = rest:match("^%s*(%S*)")
            local days = (arg == "all") and nil or (tonumber(arg) or 30)
            local L = M:SalesLines(days)
            for _, l in ipairs(L) do GuildOS:Print(l == "" and " " or l) end
            pcall(M.SnapshotStats, M, true, days)
        elseif sub == "sendcrates" then
            -- Guildmaster: /outlawos marks sendcrates <all|name> [1-5|all]  (1 Plain .. 5 Kingpin; "all" sends one of each)
            local who, what = rest:match("^(.-)%s*(%S*)$")
            if what == "" or not (what == "all" or tonumber(what)) then who, what = rest:match("^%s*(.-)%s*$"), "all" end
            if who == "" then GuildOS:Print("/outlawos marks sendcrates <all|name> [1-5|all]   (or use the Admin tab in the Shop)") return end
            local tiers = (what == "all") and { 1, 2, 3, 4, 5 } or { tonumber(what) }
            local ok, r, n = M:SendCrates((who:lower() == "all") and "*" or who, tiers)
            GuildOS:Print(ok and ("Sent " .. n .. " crate" .. (n == 1 and "" or "s") .. " to " .. r .. ".") or tostring(r))
        elseif sub == "grant" then
            local name, amt, why = rest:match("^(%S+%s?%S*)%s+(%d+)%s*(.*)$")
            if not name then GuildOS:Print("/outlawos marks grant <name> <amount> [reason]") return end
            local ok, r = M:Grant(name, tonumber(amt), why)
            GuildOS:Print(ok and ("Granted " .. amt .. " Marks to " .. r .. ".") or tostring(r))
        elseif sub == "void" then
            local name, id = rest:match("^(.-)%s+(%d+)$")
            if not name then GuildOS:Print("/outlawos marks void <name> <entry number>") return end
            local ok, r = M:Void(name, id)
            GuildOS:Print(ok and ("Voided entry " .. id .. " for " .. r .. ".") or tostring(r))
        elseif sub == "history" then
            local lines = M:HistoryLines(rest ~= "" and rest or M.me())
            if #lines == 0 then GuildOS:Print("No Marks history yet.") end
            for i, l in ipairs(lines) do if i <= 15 then GuildOS:Print(l) end end
        else
            GuildOS:Print("/outlawos marks | balance [name] | history [name] | grant <name> <n> [why] | void <name> <entry>")
        end
    elseif msg == "keepsakes share" or msg == "keepsakes log" or msg == "keepsakes stats" then
        local K = GuildOS.Keepsakes
        if not K then GuildOS:Print("Not loaded.") return end
        if msg == "keepsakes share" then K:Share()
        elseif msg == "keepsakes log" then
            if K:MayAward() then K:ShowHistory() else GuildOS:Print("Only officers and Event Organizers can see the keepsake history.") end
        else
            local n, total, rare, setsDone, setsTotal = K:Stats(K.me())
            GuildOS:Print("Keepsakes: " .. n .. " of " .. total .. ", " .. rare .. " rare or better, " .. setsDone .. " of " .. setsTotal .. " full sets.")
            K:GuildRank(function(r) GuildOS:Print("You are in the top " .. r.top .. "% of " .. r.of .. " Outlaws.") end)
        end
    elseif msg == "perf roster" then
        local line = GuildOS:RosterProbe()
        GuildOS:Print(line or "No roster yet.")
    elseif msg == "perf mem" or msg == "mem" then
        local U = GuildOS.Upkeep
        if not U then GuildOS:Print("Not loaded.") return end
        GuildOS:Print("Measuring the saved data...")
        U:Scan(function()
            local lines = U:Lines()
            local waiting = GuildOS.FestivalsWaiting and GuildOS:FestivalsWaiting() or {}
            if #waiting > 0 then lines[#lines + 1] = "Festivals not started (out of season): " .. table.concat(waiting, ", ") end
            if GuildOS.EKO and GuildOS.EKO.TextPopup then
                GuildOS.EKO:TextPopup("OutlawOS saved data", "Select all and copy.", table.concat(lines, "\n"))
            else
                for _, l in ipairs(lines) do GuildOS:Print(l) end
            end
        end)
    elseif msg == "gc" or msg == "memory" then
        if GuildOS.GarbageCare then for _, l in ipairs(GuildOS.GarbageCare:Lines()) do GuildOS:Print(l) end end
    elseif msg == "event" or msg == "events" then
        if not GuildOS:IsOfficer() then GuildOS:Print("The event health view is for officers.") return end
        local F = GuildOS.Festivals
        local lines = F and F.HealthLines and F:HealthLines() or { "No festival module loaded." }
        if GuildOS.EKO and GuildOS.EKO.TextPopup then
            GuildOS.EKO:TextPopup("Festival health", "What this client holds. Select all and copy to share it.", table.concat(lines, "\n"))
        else
            for _, l in ipairs(lines) do GuildOS:Print(l) end
        end
    elseif msg == "quiet" then
        local A = GuildOS.Ambience
        if A and A.SetQuiet then
            A:SetQuiet(not A:QuietOn())
            GuildOS:Print(A:QuietOn() and "Quiet mode on: no festival music, effects, sounds or splats. /outlawos quiet turns it off."
                or "Quiet mode off: your festival settings are back as they were.")
        end
    elseif msg == "senddiag" or msg:match("^senddiag%s") then
        local d = _G.OutlawOSSendDiag
        if not d then
            GuildOS:Print("Send diagnostics are not loaded. Restart the game after installing.")
        else
            local arg = msg:match("^senddiag%s+(%a+)")
            local said = d.Command(arg)
            if arg == "log" then
                GuildOS.EKO:TextPopup("OutlawOS throttle log", "Select all and copy.", table.concat(d.LogLines(), "\n"))
            elseif said then
                GuildOS:Print(said)
            elseif GuildOS.EKO and GuildOS.EKO.TextPopup then
                GuildOS.EKO:TextPopup("OutlawOS send diagnostics", "Select all and copy.", table.concat(d.Lines(), "\n"))
            end
        end
    elseif msg == "meshdiag" then
        local mesh = _G.ChehulMesh
        if not (mesh and mesh.stats and GuildOS.EKO and GuildOS.EKO.TextPopup) then
            GuildOS:Print("Mesh diagnostics are not available.")
        else
            local st, lines = mesh.stats, {}
            table.insert(lines, "Mesh version: " .. tostring(mesh.version or "?"))
            table.insert(lines, "Queue: " .. tostring(mesh._realmQueueCount or 0) .. "/" .. tostring(mesh.REALM_QUEUE_MAX or "?"))
            table.insert(lines, "Totals: ok=" .. tostring(st.ok or 0) .. " fail=" .. tostring(st.fail or 0)
                .. " queued=" .. tostring(st.realmQueued or 0) .. " sent=" .. tostring(st.realmSent or 0)
                .. " dropped=" .. tostring(st.realmDropped or 0) .. " yell=" .. tostring(st.yell or 0)
                .. " whisper=" .. tostring(st.dirSent or 0))
            table.insert(lines, "By distribution:")
            for dist, count in pairs(st.sendByDist or {}) do table.insert(lines, "  " .. dist .. ": " .. tostring(count)) end
            table.insert(lines, "By prefix/distribution:")
            for key, count in pairs(st.sendByPrefix or {}) do table.insert(lines, "  " .. key .. ": " .. tostring(count)) end
            table.insert(lines, "Last 24 sends (time, prefix, distribution, bytes, result):")
            for _, t in ipairs(st.sendTrace or {}) do
                table.insert(lines, string.format("%.1f  %s  %s  %d  %s", t.at or 0, t.prefix or "?", t.dist or "?", t.bytes or 0, t.result or "?"))
            end
            GuildOS.EKO:TextPopup("OutlawOS mesh diagnostics", "Copy this report and send it to me.", table.concat(lines, "\n"))
        end
    elseif msg == "perf chat" then
        GuildOS.Perf:Print()
    elseif msg == "perf reset" then
        GuildOS.Perf:Reset()
        GuildOS:Print(L["Performance counters zeroed."])
    elseif msg == "points" or msg == "dkp" then
        if GuildOS.ShowPointsFrame then
            GuildOS:ShowPointsFrame()
        end
    elseif msg == "equity" or msg == "lootequity" then
        if GuildOS.LootEquity then
            GuildOS.LootEquity:PrintSummary(15)
        end
    elseif msg == "digest" then
        if GuildOS.Digest then
            GuildOS.Digest:Show()
        end
    elseif msg == "raffle mail" or msg == "raffle mail all" then
        if not GuildOS:IsOfficer() then GuildOS:Print("Only officers can do that.")
        elseif GuildOS.RaffleMail then GuildOS.RaffleMail:Show(msg == "raffle mail all")
        else GuildOS:Print("Needs a full WoW restart after this update.") end
    elseif msg == "lotw queue" or msg:match("^lotw queue ") then
        local Q = GuildOS.LotwQueue
        local sub, arg = msg:match("^lotw queue%s+(%S+)%s*(%S*)")
        if not Q then GuildOS:Print("Needs a full WoW restart after this update.")
        elseif not GuildOS:IsOfficer() then GuildOS:Print("Only officers can do that.")
        elseif sub == "list" then Q:Describe()
        elseif sub == "clear" then local ok, m = Q:Clear(arg); GuildOS:Print(tostring(m))
        else Q:ShowEditor() end
    elseif msg == "whatsnew" or msg == "changelog" then
        local n = GuildOS.RELEASE_NOTES
        if n and n.text and GuildOS.EKO and GuildOS.EKO.ShowGazettePopup then
            GuildOS.EKO:ShowGazettePopup(n.text, "OutlawOS " .. tostring(n.version or GuildOS.VERSION) .. " - what's new")
        else GuildOS:Print("No release notes are loaded.") end
    elseif msg == "settings" or msg:match("^settings%s") then
        local sub = msg:match("^settings%s+(%S+)")
        local SS = GuildOS.SettingsShare
        if not SS then GuildOS:Print("Needs a full WoW restart after this update.")
        elseif sub == "export" then SS:ShowExport()
        elseif sub == "import" then SS:ShowImport()
        elseif sub == "undo" then
            local ok, r = SS:Undo()
            GuildOS:Print(ok and "Settings put back. /reload to see them." or tostring(r))
        else GuildOS:Print("/outlawos settings export | import | undo  (copy your Settings page to another character or PC)") end
    elseif msg == "backup" then
        if GuildOS.Backup then GuildOS.Backup:ShowExport() end
    elseif msg == "restore" then
        if GuildOS.Backup then GuildOS.Backup:ShowRestore() end
    elseif msg == "bank" or msg:match("^bank%s") then
        -- /outlawos bank [sort [all] | stop | sync | need]: the guild bank (issue #380)
        if GuildOS.GuildBank then
            local a = {}
            for w in msg:gmatch("%S+") do a[#a + 1] = w end
            table.remove(a, 1)
            GuildOS.GuildBank:HandleCommand(a)
        end
    elseif msg == "bulletin" or msg == "board" then
        if GuildOS.Bulletin then GuildOS.Bulletin:Show() end
    elseif msg == "cta" or msg:match("^cta%s") then
        -- /outlawos cta: the panel. /outlawos cta <type> [message]: send it (issue #108).
        local rest = strtrim((msg:gsub("^cta%s*", "")))
        local kind = rest:match("^(%S+)")
        local CTA = GuildOS.CallToArms
        if not kind then
            GuildOS:Print(L["Usage: /outlawos cta [worldboss|pvp|defend|event|rally] [message]"])
        elseif CTA and CTA:Template(kind:lower()) then
            CTA:Send(kind:lower(), rest:match("^%S+%s+(.+)$"))
        else
            GuildOS:Print(L["Usage: /outlawos cta [worldboss|pvp|defend|event|rally] [message]"])
        end
    elseif msg == "ally" or msg:match("^ally%s") or msg == "alliance" or msg:match("^alliance%s") then
        -- Cross-guild federation. Officer-only verbs refuse inside the module,
        -- so this stays a thin router.
        if GuildOS.Alliance then
            GuildOS.Alliance:HandleCommand(msg:match("^%a+%s+(.*)$") or "")
        end
    elseif msg == "analytics" or msg == "stats" then
        if GuildOS.GuildAnalytics then GuildOS.GuildAnalytics:Show() end
    elseif msg == "polls" or msg == "poll" then
        if GuildOS.Polls then GuildOS.Polls:Show() end
    elseif msg == "calendar" or msg == "cal" or msg == "events" then
        if GuildOS.ShowCalendar then GuildOS:ShowCalendar() end
    elseif msg == "search" or msg:match("^find") then
        if GuildOS.Search then
            local q = strtrim((msg:gsub("^find%s*", "")))
            GuildOS.Search:Show(q ~= "search" and q or "")
        end
    elseif msg:match("^order") and GuildOS.ShowCraftOrderDialog then
        -- /outlawos order [item link or id] — a craft order (issue #389); no item opens the Orders tab.
        local arg = strtrim((msg:gsub("^order%s*", "")))
        local itemId = tonumber(arg:match("item:(%d+)")) or tonumber(arg:match("^(%d+)$"))
        if itemId then
            GuildOS:ShowCraftFor(itemId)
        else
            GuildOS.UI:OpenWindow("recipes", "mine")
        end
    elseif msg:match("^craft") then
        -- /outlawos craft <item link or id> — who can craft this, guild + realm.
        local arg = strtrim((msg:gsub("^craft%s*", "")))
        local itemId = tonumber(arg:match("item:(%d+)")) or tonumber(arg:match("^(%d+)$"))
        if not itemId then
            -- No item given: open the Craft Finder popup instead.
            if GuildOS.ShowCraftFinder then
                GuildOS:ShowCraftFinder()
            else
                GuildOS:Print(L["Usage: /outlawos craft [item link or id]"])
            end
        else
            local itemName = GuildOS.Compat.GetItemInfo(itemId) or ("item:" .. itemId)
            local seen = {}
            -- Guild crafters are already known locally (RecipeTracker sync).
            local guild = GuildOS.RecipeTracker and GuildOS.RecipeTracker:GetCraftersForItem(itemId)
            if guild and #guild > 0 then
                local names = {}
                for _, c in ipairs(guild) do
                    if not seen[c.playerName] then
                        seen[c.playerName] = true
                        names[#names + 1] = c.playerName
                    end
                end
                GuildOS:Print(string.format(L["Crafters for %s in guild: %s"], itemName, table.concat(names, ", ")))
            else
                GuildOS:Print(string.format(L["No guild crafter for %s - asking the realm..."], itemName))
            end
            -- Alliance: straight from the synced directory, offline crafters included.
            if GuildOS.Alliance and GuildOS.Alliance:Get() then
                for _, c in ipairs(GuildOS.Alliance:FindCrafters(itemId)) do
                    if not seen[c.name] then
                        seen[c.name] = true
                        GuildOS:Print("   " .. string.format(L["%s of %s can craft %s (%s)"],
                            c.name, c.guild, itemName, L[c.prof or "?"])
                            .. (c.online and "" or " " .. L["(offline)"]))
                    end
                end
            end
            -- Realm-wide: answers trickle in over the mesh (out-of-guild reach).
            if GuildOS.CraftNet then
                GuildOS.CraftNet:Query(itemId, function(short, label)
                    if seen[short] then return end
                    seen[short] = true
                    GuildOS:Print("   " .. string.format(L["%s can craft %s (%s)"], short, itemName, L[label or "?"]))
                end)
            end
        end
    elseif msg == "scout" or msg == "recruitscan" then
        -- Officer: /who-scan unguilded candidates, mass-whisper a template.
        if GuildOS.RecruitScanner then GuildOS.RecruitScanner:Show() end
    elseif msg == "beacon" or msg == "recruitbeacon" then
        -- Officer: compose/toggle the guild recruitment beacon.
        if GuildOS.ShowRecruitBeacon then GuildOS:ShowRecruitBeacon() end
    elseif msg == "lfg" or msg == "recruiting" then
        -- Anyone: browse guilds recruiting nearby. With no guild, on Forever and retail, that is the
        -- guild finder; otherwise the inbox of what was heard over the mesh.
        if IsInGuild() then
            if GuildOS.ShowRecruitInbox then GuildOS:ShowRecruitInbox() end
        else
            GuildOS:OpenGuildFinder()
        end
    elseif msg == "map" or msg == "guildmap" then
        -- Anyone: open the live guild map (world map pins + list overlay).
        if GuildOS.ToggleGuildMap then GuildOS:ToggleGuildMap() end
    elseif msg == "pug" then
        -- Anyone: classify the current party/raid against what GuildOS knows.
        if GuildOS.TogglePugInspector then GuildOS:TogglePugInspector() end
    elseif msg == "minimap" then
        if GuildOS.ToggleMinimapButton then
            local shown = GuildOS:ToggleMinimapButton()
            GuildOS:Print(shown and L["Minimap button shown."] or L["Minimap button hidden."])
        end
    elseif msg == "guildbutton" then
        -- Toggle whether the guild micro button / "J" opens Guild OS or Blizzard's
        -- guild UI. Lets people keep the modern guild UI and reach Guild OS elsewhere.
        local on = not GuildOS:IsGuildButtonHijacked()
        GuildOS:SetSetting("hijackGuildButton", on)
        GuildOS:Print(on and L["Guild button now opens OutlawOS."]
            or L["Guild button now opens the Blizzard guild UI. Open OutlawOS from the minimap button."])
    elseif msg == "debug" then
        GuildOS.Logger.debug = not GuildOS.Logger.debug
        GuildOS:Print(GuildOS.Logger.debug and L["Debug mode ON."] or L["Debug mode OFF."])
    elseif msg == "resscan" then
        -- Diagnostic: run the resistance scan (equipped + bags) and print the max
        -- wearable per school, so the tooltip-based read can be verified in-game.
        local r = GuildOS.Resistances and GuildOS.DataCollector and GuildOS.DataCollector:CollectResistances()
        if not GuildOS.Resistances then
            GuildOS:Print(L["Not available on this client."])   -- no resistance gear on retail (#184)
        elseif r then
            GuildOS:Print(string.format(
                "Resistances (max wearable) - Shadow %d | Nature %d | Frost %d | Fire %d | Arcane %d",
                r.shadow or 0, r.nature or 0, r.frost or 0, r.fire or 0, r.arcane or 0))
        else
            GuildOS:Print("Resistance scan unavailable.")
        end
    elseif msg == "errors report" or msg == "bugreport" then
        if GuildOS.Diagnostics then GuildOS.Diagnostics:Report() end
    elseif msg == "loadtimes" then
        if GuildOS.Diagnostics then GuildOS.Diagnostics:LoadTimes() end
    elseif msg == "errors" then
        GuildOS:ShowErrors()
    elseif msg == "roadmap" or msg == "coming" then
        if GuildOS.Roadmap then GuildOS.Roadmap:Show() end
    elseif msg == "template" or msg:match("^template%s") then
        if GuildOS.Templates then GuildOS.Templates:Command((msg:gsub("^template%s*", ""))) end
    elseif msg == "capsule" or msg:match("^capsule%s") then
        if GuildOS.TimeCapsule then GuildOS.TimeCapsule:Command((msg:gsub("^capsule%s*", ""))) end
    elseif msg == "bosslog" or msg:match("^bosslog%s") then
        if GuildOS.BossLog then GuildOS.BossLog:Show(tonumber(msg:match("^bosslog%s+(%d+)"))) end
    elseif msg == "sub" or msg:match("^sub%s") then
        if GuildOS.SubPool then GuildOS.SubPool:Set((msg:gsub("^sub%s*", ""))) end
    elseif msg == "subs" then
        if GuildOS.SubPool then GuildOS.SubPool:List() end
    elseif msg == "movieschedule" then
        -- 1.51.62: puts the winter Movie Night schedule in again (officers).
        local MN = GuildOS.EKO and GuildOS.EKO.Movie
        if not GuildOS:IsOfficer() then GuildOS:Print("Officers only.")
        elseif MN and MN.ApplySchedule2026 then MN.ApplySchedule2026(true) end
    elseif msg == "size" or msg:match("^size%s") then
        -- 1.51.57: the window at a given screen size (1024x768: the smallest the game draws at UI scale 1.0).
        local arg = strtrim((msg:gsub("^size%s*", ""))):lower()
        local w, h = arg:match("^(%d+)%s*[x%s]%s*(%d+)$")
        local ok, said
        if arg == "full" then ok, said = GuildOS.UI:SetWindowSize("full")
        elseif w then ok, said = GuildOS.UI:SetWindowSize(tonumber(w), tonumber(h))
        else
            GuildOS:Print(string.format("Your screen is %d x %d at your UI scale. Try /outlawos size 1024x768, 1280x720, or full.",
                math.floor(UIParent:GetWidth()), math.floor(UIParent:GetHeight())))
            return
        end
        GuildOS:Print(said or "")
    elseif msg == "style" or msg:match("^style%s") then
        -- The interface style (#122): list, switch, or show the Forever pieces side by side.
        local arg = strtrim((msg:gsub("^style%s*", ""))):lower()
        if arg == "" then
            GuildOS.Style:PrintList()
        elseif arg == "preview" then
            GuildOS.Style:ShowPreview()
        else
            GuildOS.Style:Apply(arg)
        end
    elseif msg == "probe" then
        -- Client facts for the WoW: Forever beta, into GuildOSDB.probe (ADR-0015).
        if GuildOS.Probe then GuildOS.Probe:Run() end
    elseif msg == "probe chat" then
        -- Whether chat from a timer gets through, measured (issue #75).
        if GuildOS.Probe then GuildOS.Probe:RunChat() end
    elseif msg == "probe channel" then
        -- Whether an addon message may go through a created channel, measured (specs/071-o-recrutamento).
        if GuildOS.Probe then GuildOS.Probe:RunChannel() end
    elseif msg == "reset" then
        GuildOS:EraseGuildData()
    elseif msg:match("^recruit") then
        local rest = msg:gsub("^recruit%s*", "")
        local args = {}
        for word in rest:gmatch("%S+") do
            table.insert(args, word)
        end
        if GuildOS.Recruitment then
            GuildOS.Recruitment:HandleCommand(args)
        end
    elseif msg == "consumables" or msg == "cons" then
        if GuildOS.ConsumableChecker then
            local results = GuildOS.ConsumableChecker:CheckRaid()
            if results then
                local missing = GuildOS.ConsumableChecker:GetMissingCount(results)
                GuildOS:Print(string.format(L["Consumable check done. %d players missing buffs."], missing))
                -- Retail: what the client could not read is said apart, never counted as missing (#187).
                local unknown = GuildOS.ConsumableChecker:GetUnknownCount(results)
                if unknown > 0 then
                    GuildOS:Print(string.format(L["%d could not be read (out of range, or hidden by the game)."], unknown))
                end
            end
        else
            GuildOS:Print(L["Not available on this client."])
        end
    elseif msg == "consreport" then
        if GuildOS.ConsumableChecker then
            GuildOS.ConsumableChecker:ReportToChat("RAID")
        else
            GuildOS:Print(L["Not available on this client."])
        end
    elseif msg:match("^trial") then
        -- The roster's key, so a guildmate on a connected realm is found as the roster menu finds
        -- them: the whole rest when it is somebody (two words on Forever), else the first word, as
        -- it always was (issue #177).
        local rest = strtrim((msg:gsub("^trial%s*", "")))
        local key = GuildOS:RosterKey(rest)
        local name = rest:match("^(%S+)")
        if not key and name then key = GuildOS:RosterKey(name) or GuildOS:GetPlayerKey(name) end
        if key and GuildOS.TrialTracker then
            GuildOS.TrialTracker:AddTrial(key)
        else
            GuildOS:Print(L["Usage: /outlawos trial <PlayerName>"])
        end
    elseif msg == "note" or msg:match("^note%s") then
        local rest = msg:gsub("^note%s*", "")
        -- A Forever name is two words, and the note lands on the key the roster gives (issue #49).
        local target, noteText = GuildOS:SplitNameAndText(rest)
        if target and noteText and GuildOS.OfficerNotes then
            local key = GuildOS:RosterKey(target)
            -- Somebody off the roster still gets the note (the PUG inspector reads them), but
            -- the officer is told: "Lethaniel" on Forever is nobody's sheet.
            if GuildOS.OfficerNotes:AddNote(key or GuildOS:GetPlayerKey(target), noteText) then
                GuildOS:Print(key and (L["Note added for "] .. target)
                    or string.format(L["Note added for %s, who matches no single guild member: check the full name."], target))
            end
        else
            GuildOS:Print(L["Usage: /outlawos note <PlayerName> <text>"])
        end
    elseif msg == "offer" or msg:match("^offer%s") then
        -- /outlawos offer [item link]: retail's loot council by trade (issue #185); the link keeps its case.
        local link = strtrim((msg:gsub("^offer%s*", "")))
        if not GuildOS.TradeCouncil then
            GuildOS:Print(L["Not available on this client."])
        elseif link == "" then
            GuildOS:ShowTradeCouncil()
        else
            GuildOS.TradeCouncil:Offer(link)
        end
    elseif msg == "lm undo" then
        -- /outlawos lm undo - take the last award back (issue #294), as the Master Loot window's button
        if GuildOS.LootMaster then
            local award, why = GuildOS.LootMaster:UndoLastAward()
            GuildOS:Print(award and string.format(L["|cffFFD700Undone:|r %s"], award.link) or why)
        end
    elseif msg == "lm" or msg == "lootmaster" then
        local status = GuildOS:LootMasterStatus()
        if status then GuildOS:Print(status) end
    elseif msg:match("^lm announce") then
        -- /outlawos lm announce - manually announce item from target tooltip
        GuildOS:Print(L["Open loot window as Master Looter to announce items."])
    elseif msg:match("^web") or msg:match("^companion") then
        -- /outlawos web [on|off] - the string you paste into the web companion.
        local C = GuildOS.Companion
        local arg = C and msg:match("^%S+%s+(%S+)")
        if C and (arg == "on" or arg == "off") then
            C:SetEnabled(arg == "on")
            GuildOS:Print(arg == "on" and L["Web companion enabled."] or L["Web companion disabled."])
        else
            GuildOS:ShowWebString()
        end
    elseif msg:match("^roster") then
        -- /outlawos roster [invite|groups|trim] — the roster the website planned.
        local I = GuildOS.CompanionImport
        local sub = I and msg:match("^roster%s+(%S+)")
        if not I then
            GuildOS:Print(L["|cffFF4444Export failed:|r "] .. "CompanionImport")
        elseif sub == "invite" then
            local n, skipped, err = I:InviteAll()
            if err then GuildOS:Print(err)
            else GuildOS:Print(string.format(L["Invited %d, already here %d."], n, skipped)) end
        elseif sub == "groups" then
            local moved, err = I:OrganizeGroups()
            if err then GuildOS:Print(err)
            else GuildOS:Print(string.format(L["Moved %d into their groups."], moved)) end
        elseif sub == "trim" then
            -- Out of the group whoever is not in the plan, after asking (issue #292).
            I:AskTrim()
        elseif sub == "plan" and GuildOS.RaidPlan then
            -- The night's notes, tasks and loot rules from the site (issue #296).
            GuildOS.RaidPlan:Show()
        else
            GuildOS:ShowImportPopup()
        end
    elseif msg == "exportatt" or msg == "exportattendance" then
        if GuildOS.RaidTracker then
            local json, err = GuildOS.RaidTracker:ExportForTMB()
            if json then
                GuildOS:ShowExportPopup(L["Attendance Export"], json)
            else
                GuildOS:Print(L["|cffFF4444Export failed:|r "] .. (err or L["unknown error"]))
            end
        end
    elseif msg:match("^export") then
        -- /outlawos export <roster|attendance|loot|readiness|standings|equity> [csv|tsv|discord]
        local rest = strtrim((msg:gsub("^export%s*", "")))
        local dataset, fmt = rest:match("^(%S*)%s*(%S*)$")
        dataset = (dataset and dataset ~= "") and dataset or "roster"
        fmt = (fmt and fmt ~= "") and fmt or "csv"
        local text, title = nil, nil
        if GuildOS.Exporter then
            text, title = GuildOS.Exporter:Build(dataset, fmt)
        end
        if text then
            GuildOS:ShowExportPopup(string.format("%s (%s)", title or L["Export"], fmt), text)
        elseif title == "absent" then
            GuildOS:Print(L["Not available on this client."])
        elseif GuildOS.Exporter then
            GuildOS:Print(string.format(L["Usage: /outlawos export <%s> [csv|tsv|discord]"], GuildOS.Exporter:Names()))
        end
    elseif msg:match("^wish") then
        if not GuildOS:IsOfficer() then
            GuildOS:Print(L["|cffFF4444Wishlist is currently available to officers only.|r"])
            return
        end
        local rest = strtrim((msg:gsub("^wish%s*", "")))
        if rest == "" or rest == "list" then
            -- Show wishlist frame
            GuildOS:ShowWishlistFrame()
        elseif rest:match("^remove%s+") then
            local link = rest:match("^remove%s+(.+)$")
            local itemId = link and tonumber(link:match("item:(%d+)"))
            if itemId and GuildOS.Wishlist then
                GuildOS.Wishlist:RemoveFromWishlist(itemId)
            else
                GuildOS:Print(L["Usage: /outlawos wish remove [itemlink]"])
            end
        else
            -- Treat remainder as an item link to add
            local itemId = tonumber(rest:match("item:(%d+)"))
            if itemId and GuildOS.Wishlist then
                GuildOS.Wishlist:AddToWishlist(itemId, rest, false)
            else
                GuildOS:Print(L["Usage: /outlawos wish [itemlink] | /outlawos wish remove [itemlink]"])
            end
        end
    elseif msg == "mergeraids" then
        GuildOS:MergeRaidSessions()
    elseif msg == "specs" then
        if GuildOS.SpecChecker then
            GuildOS.SpecChecker:ScanGroup()
        end
    elseif msg == "attune" or msg == "attunements" then
        -- Print attunement status for the logged-in character to chat.
        if GuildOS.AttunementTracker then
            local atts = GuildOS.AttunementTracker:ScanAttunements()
            GuildOS:Print(L["|cffFFD700Attunements:|r"])
            for _, att in ipairs(atts) do
                if not att.alwaysComplete then
                    local status
                    if att.complete then
                        status = L["|cff00FF00Done|r"]
                    elseif att.progress and att.progress > 0 then
                        status = format("|cffFFD700%d%%|r", math.floor(att.progress * 100))
                    else
                        status = L["|cffFF4444Not started|r"]
                    end
                    GuildOS:Print(format("  [%s] %s \226\128\148 %s", att.tier, att.name, status))
                end
            end
        else
            GuildOS:Print(L["Not available on this client."])
        end
    elseif msg == "attune debug" or msg == "attunements debug" then
        -- Debug mode: prints per-quest IsQuestFlaggedCompleted results.
        if GuildOS.AttunementTracker then
            GuildOS:Print("|cffFFD700Attunement debug (per quest):|r")
            for _, attDef in ipairs(GuildOS.AttunementTracker.ATTUNEMENTS) do
                if not attDef.alwaysComplete and attDef.finalQuestId then
                    GuildOS:Print(format("|cffAAAAAA--- %s (final=%d) ---|r", attDef.name, attDef.finalQuestId))
                    for _, q in ipairs(attDef.quests) do
                        if q.ids then
                            local anyDone = false
                            for _, qid in ipairs(q.ids) do
                                if GuildOS.AttunementTracker:IsQuestComplete(qid) then anyDone = true end
                            end
                            local col = anyDone and "|cff00FF00" or "|cffFF4444"
                            local ids = table.concat(q.ids, "/")
                            GuildOS:Print(format("  %s[%s] %s (Aldor|Scryers)|r", col, ids, q.name))
                        else
                            local done = GuildOS.AttunementTracker:IsQuestComplete(q.id)
                            local col = done and "|cff00FF00" or "|cffFF4444"
                            GuildOS:Print(format("  %s[%d] %s|r", col, q.id, q.name))
                        end
                    end
                    if attDef.keyItemId then
                        local count = GuildOS.Compat.GetItemCount(attDef.keyItemId) or 0
                        local col = count > 0 and "|cff00FF00" or "|cffFF4444"
                        GuildOS:Print(format("  %sKey item %d: %d in bags|r", col, attDef.keyItemId, count))
                    end
                end
            end
        else
            GuildOS:Print(L["Not available on this client."])
        end
    elseif msg == "attune dumpquests" and not GuildOS.AttunementTracker then
        GuildOS:Print(L["Not available on this client."])   -- TBC's attunement quests (issue #184)
    elseif msg == "attune dumpquests" then
        -- Dumps all completed quest IDs in the TBC attunement range.
        -- Covers T4/T5/T6 + some headroom for anniversary-specific hidden flags.
        GuildOS:Print("|cffFFD700Completed quests in range 9800-11500:|r")
        local found = 0
        for qid = 9800, 11500 do
            -- Compat, not the tracker: the tracker does not exist outside TBC Anniversary.
            if GuildOS.Compat.IsQuestComplete(qid) then
                -- Try to get the quest title (may be nil for hidden server-side quests)
                local title = nil
                if C_QuestLog and C_QuestLog.GetTitleForQuestID then
                    title = C_QuestLog.GetTitleForQuestID(qid)
                end
                if title and title ~= "" then
                    GuildOS:Print(format("  |cff00FF00[%d]|r %s", qid, title))
                else
                    GuildOS:Print(format("  |cff00FF00[%d]|r |cffAAAAAA(no title \226\128\148 hidden/anniversary quest)|r", qid))
                end
                found = found + 1
            end
        end
        if found == 0 then
            GuildOS:Print("|cffFF4444No completed quests found in that range.|r")
        else
            GuildOS:Print(format("|cffAAAAAA%d quests found. Run on main to compare IDs.|r", found))
        end
    elseif msg:match("^signup") then
        -- /outlawos signup <CoreName> [tank|healer|melee|ranged] [note]
        local rest     = strtrim((msg:gsub("^signup%s*", "")))
        local coreName = rest:match("^(%S+)")
        local note     = rest:match("^%S+%s+(.+)$") or ""
        -- A role word right after the core is the role (issue #94); one the class cannot play
        -- falls back to the class's own in BroadcastSignup.
        local word = note:match("^(%S+)")
        local role = word and GuildOS.CoreManager and GuildOS.CoreManager.ROLE_WORDS[word:lower()]
        if role then note = note:match("^%S+%s+(.+)$") or "" end
        if (not coreName or coreName == "") and GuildOS.ShowCoreSignupFrame then
            -- The window, as the Raids tab's button opens it: the way in at any width, and with the
            -- Raids tab switched off (#377).
            GuildOS:ShowCoreSignupFrame()
        elseif not coreName or coreName == "" then
            GuildOS:Print(L["Usage: /outlawos signup <CoreName> [tank|healer|melee|ranged] [note]"])
        elseif not GuildOS.CoreManager then
            GuildOS:Print(L["Core Manager not loaded."])
        elseif not GuildOS.CoreManager:Exists(coreName) then
            GuildOS:Print(string.format(L["Core \"%s\" not found."], coreName))
        else
            GuildOS.CoreManager:BroadcastSignup(coreName, note, role)
            GuildOS:Print(string.format(L["Sign-up sent for core: %s"], coreName))
        end
    elseif msg:match("^unsignup") then
        -- /outlawos unsignup <CoreName>  — withdraw your own application
        local coreName = strtrim((msg:gsub("^unsignup%s*", "")))
        if coreName == "" then
            GuildOS:Print(L["Usage: /outlawos unsignup <CoreName>"])
        elseif GuildOS.CoreManager then
            local playerKey = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
            GuildOS.CoreManager:DeclineSignup(playerKey, coreName)
            GuildOS:Print(string.format(L["Sign-up withdrawn from core: %s"], coreName))
        end
    elseif msg:match("^tempban%s") then
        -- /outlawos tempban <name> <days> [reason]  — officer-gated inside BanList:Add.
        local rest = strtrim((msg:gsub("^tempban%s+", "")))
        local name, days, reason = rest:match("^(%S+)%s+(%d+)%s*(.*)$")
        local numDays = days and tonumber(days)
        if name and numDays and numDays > 0 then
            if GuildOS.BanList and GuildOS.BanList:Add(name, reason, numDays * 86400) then
                GuildOS:Print(L["Temp-banned "] .. name .. " (" .. days .. L[" days)"])
            end
        else
            GuildOS:Print(L["Usage: /outlawos tempban <name> <days> [reason]"])
        end
    elseif msg:match("^ban%s") then
        -- /outlawos ban <name> [reason]  — officer-gated inside BanList:Add.
        local rest = strtrim((msg:gsub("^ban%s+", "")))
        local name, reason = rest:match("^(%S+)%s*(.*)$")
        if name then
            if GuildOS.BanList and GuildOS.BanList:Add(name, reason) then
                GuildOS:Print(L["Banned "] .. name)
            end
        else
            GuildOS:Print(L["Usage: /outlawos ban <name> [reason]"])
        end
    elseif msg:match("^unban%s") then
        -- /outlawos unban <name>  — officer-gated inside BanList:Remove.
        local name = strtrim((msg:gsub("^unban%s+", "")))
        if name ~= "" and GuildOS.BanList and GuildOS.BanList:Remove(name) then
            GuildOS:Print(L["Unbanned "] .. name)
        elseif name ~= "" and GuildOS.BanList and GuildOS:IsOfficer() then
            GuildOS:Print(string.format(L["No ban to lift for %s."], name))   -- nothing stood there (#184)
        end
    elseif msg == "banlist" then
        GuildOS.UI:OpenWindow("management", "ban")
    elseif msg == "mentions" or msg:match("^mentions%s") then
        if GuildOS.Mentions then
            local rest = strtrim((msg:gsub("^mentions%s*", "")))
            local a = {}
            for w in rest:gmatch("%S+") do a[#a + 1] = w end
            GuildOS.Mentions:HandleCommand(a)
        end
    elseif msg == "notecmd" or msg:match("^notecmd%s") then
        if GuildOS.NoteCommand then
            local rest = strtrim((msg:gsub("^notecmd%s*", "")))
            local a = {}; for w in rest:gmatch("%S+") do a[#a+1] = w end
            GuildOS.NoteCommand:HandleCommand(a)
        end
    elseif msg == "avail" or msg:match("^avail%s") then
        -- /outlawos avail [off | notify [on|off] | [tank|healer|dps|any] <text>]
        -- Anchored on "^avail%s" so it can never swallow a sibling verb.
        -- (/outlawos lfg is already the recruitment beacon inbox, hence "avail".)
        if GuildOS.LFGBoard then
            -- gsub returns (string, count); the extra parens drop the count so it
            -- cannot reach strtrim's optional "characters to trim" argument. The
            -- note here is free text, so "avail 10 man" must not lose its "1".
            local rest = strtrim((msg:gsub("^avail%s*", "")))
            local a = {}; for w in rest:gmatch("%S+") do a[#a+1] = w end
            GuildOS.LFGBoard:HandleCommand(a, rest)
        end
    elseif msg == "open" or msg:match("^open%s") then
        -- /outlawos open <feature> [sub] — one uniform way to open any feature
        -- tab. A dedicated verb rather than a bare-id fallback: several
        -- feature ids (roster, trials, dkp, alliance) are already verbs
        -- above, and "^trial" would even prefix-match "trials" and eat the
        -- "s" as a player name. "open" itself is not a prefix of, nor
        -- prefixed by, any other verb in this chain.
        local id  = msg:match("^open%s+(%S+)")
        local sub = msg:match("^open%s+%S+%s+(%S+)")
        local def = id and GuildOS.UI and GuildOS.UI.GetFeature and GuildOS.UI:GetFeature(id)
        if def and (def.tab or def.opens) then
            GuildOS.UI:OpenWindow(id, sub)
        else
            if id and GuildOS.Aux and GuildOS.Aux.Nx then GuildOS.Aux:Nx() end
            GuildOS:Print(L["Usage: /outlawos open <feature>. Try /outlawos open roster."])
        end
    else
        -- Unknown verb: point at the listing, then keep the historic
        -- behaviour of opening the roster. A bare /outlawos is the documented way
        -- to open the roster and is not a typo, so it stays silent.
        if msg ~= "" then
            GuildOS:Print(string.format(L["Unknown command. Type %s for the list."], "|cffFFD700/gos help|r"))
        end
        GuildOS:ToggleRoster()
    end
end

-- Dispatch: /outlawos and /outlawos (primary)
SlashCmdList["GUILDOS"] = handleCommand

