----------------------------------------------------------------------
-- Guild OS - Feature entries
-- The list every surface renders from: the window's tabs, the minimap
-- menu, the slash commands and the Settings toggles. Adding a feature
-- means adding one entry here.
--
--   tab = false  -> a background module with a Settings toggle only
--   tab = false, opens = { tab, sub } -> another tab's sub-tab, with its own Settings toggle
----------------------------------------------------------------------
local UI = GuildOS.UI
local L  = GuildOS.L

-- Tabs, in window order ----------------------------------------------
-- `retail = false`: not on retail (ADR-0026), which has no Master Loot: the loot master (issue #185).
UI:RegisterFeature({
    id = "home", label = L["Now"], order = 5, core = true,
    build = function(c, win) GuildOS:CreateNowPanel(c, win) end,
})

UI:RegisterFeature({
    id = "roster", label = "Ledger",  -- EKO patch (lore)
    order = 10, core = true,
    build = function(c, win) GuildOS:CreateRosterPanel(c, win) end,
})

UI:RegisterFeature({
    id = "raids", label = L["Raids"], order = 45,
    subs = { "sessions", "raiders", "cores", "audit", "raidtools", "spoils", "rule", "accounts", "lists", "history" },
    build = function(c, win) GuildOS:CreateRaidHubPanel(c, win) end,
})

-- One Loot window for every member (issue #346): the rule, the accounts, the lists and the history.
-- On retail too since issue #183: the history and the equity of personal loot, no soft reserves.
-- Spoils is a sub-tab of Raids now (Dec 2026): /outlawos open loot [rule|accounts|lists|history] opens it there, and
-- its switch stays in Settings.
UI:RegisterFeature({
    id = "loot", label = "Spoils", order = 90, tab = false, opens = { "raids", "spoils" },  -- EKO patch (lore)
})

-- The DKP and the guild's wishlists are the Loot window's Accounts and Lists (issue #346): their
-- switches stay in Settings, and /outlawos open dkp or wishlist opens the sub-tab.
UI:RegisterFeature({
    id = "dkp", label = L["DKP"], order = 35, tab = false, opens = { "loot", "accounts" },   -- retail too since #185
    condition = function() return GuildOS:LootSystemShowsDKP() end,
})

UI:RegisterFeature({
    id = "wishlist", label = L["Wishlist"], order = 38, tab = false, opens = { "loot", "lists" },   -- retail too since #185
    condition = function() return GuildOS:IsOfficer() and GuildOS:LootSystemShowsWishlist() end,
})

-- The Shop (Dec 2026): Marks, the spendable side of Notoriety. Keepsakes, Showcase slots, flair, gifts, bounties.
UI:RegisterFeature({
    id = "shop", label = "Shop", order = 8,   -- right of Winter Veil, left of Ledger
    build = function(c, win) GuildOS.MarksPanel:BuildTab(c) end,
})

-- The Crafts tab (issue #389): the guild's professions and its craft orders in one place. The
-- catalog is the Professions panel on WoW: Forever and retail (issue #33: the whole catalog, who
-- covers it and who does not) and the recipe search on Anniversary; the order queue sits beside it.
UI:RegisterFeature({
    id = "recipes", label = L["Crafts"], order = 60,
    build = function(c, win) return GuildOS:CreateCraftsTab(c, win) end,
})

-- Journal and Achievements are its last two sub-tabs on WoW: Forever (issue #367), each where its
-- feature is present and switched on.
UI:RegisterFeature({
    id = "guild", label = "Gilded Feather",  -- EKO patch (lore)
    order = 20,
    subs = { "achievements", "activity", "bulletin", "polls", "chat", "journal" },
    build = function(c, win) GuildOS:CreateGuildHub(c, win) end,
})

-- The guild bank (issue #380): what it holds, seen from anywhere, each tab, its ledger, what it
-- needs and what members asked for. Only where the client has a guild bank (WoW: Forever's servers may not).
UI:RegisterFeature({
    id = "bank", label = L["Bank"], order = 70,
    subs = { "inventory", "tabs", "ledger", "needs", "requests", "cleanup" },
    condition = function() return GuildOS.GuildBank ~= nil and GuildOS.GuildBank:Available() end,
    build = function(c, win) GuildOS:CreateGuildBankPanel(c, win) end,
})

-- The guild's own group finder (issue #341): what is being formed, who is looking, and the game's
-- activities as tiles. /outlawos avail opens it.
UI:RegisterFeature({
    id = "groups", label = "Group Up", order = 40,  -- EKO patch (lore)
    subs = { "active", "dungeon", "raid", "other" },
    build = function(c, win) GuildOS:CreateGroupsPanel(c, win) end,
})

-- The marketplace: what members offer and what they look for, and one click to say "I want it" or
-- "I have it". Crafted items are ordered in the Crafts tab. Ported from Christian's GuildOS_Unbroken
-- (used with his agreement).
UI:RegisterFeature({
    id = "market", label = L["Marketplace"], order = 50,
    subs = { "offer", "seek" },
    build = function(c, win) GuildOS:CreateMarketPanel(c, win) end,
})

-- WoW: Forever only (issue #211): the guild's journal, where the module exists. The Guild tab's
-- Journal sub-tab since issue #367: its switch stays in Settings, and /outlawos open journal opens it.
UI:RegisterFeature({
    id = "journal", label = L["Journal"], order = 55, tab = false, opens = { "guild", "journal" },
    tbc = false, retail = false, restart = true,
})

-- WoW: Forever only (issue #216): what the guild earned, as guildos.me says it. The Guild tab's
-- Achievements sub-tab since issue #367.
UI:RegisterFeature({
    id = "achievements", label = L["Achievements"], order = 56, tab = false, opens = { "guild", "achievements" },
    tbc = false, retail = false,
})

UI:RegisterFeature({
    id = "alliance", label = L["Alliance"], order = 100,
    condition = function()
        return (GuildOS.Alliance and GuildOS.Alliance:Get() ~= nil) or GuildOS:IsOfficer()
            or GuildOS:NarrowMode() == "readonly"
    end,
    build = function(c, win)
        GuildOS:CreateAlliancePanel(c, win)
        GuildOS:LockForViewing(c)   -- read-only for a guild outside the pact (no-op otherwise)
    end,
})

-- An officer's view has sub-tabs; Trials only for officers, while its feature is on (issue #367).
-- Officers and Recruiters (Herald) only: members do not see this tab (1.37.12).
UI:RegisterFeature({
    id = "recruitment", label = L["Recruitment"], order = 110,
    subs = { "recruiting", "scanner", "trials" },
    condition = function() return GuildOS:CanRecruit() end,
    build = function(c, win) GuildOS:CreateRecruitmentPanel(c, win) end,
})

-- The Recruitment tab's Trials sub-tab since issue #367: its switch stays in Settings, and
-- /outlawos open trials opens it.
UI:RegisterFeature({
    id = "trials", label = L["Trials"], order = 80, tab = false, opens = { "recruitment", "trials" },
    officerOnly = true,
})

UI:RegisterFeature({
    id = "management", label = "Inner Circle",  -- EKO patch (lore)
    order = 120, officerOnly = true,
    build = function(c, win) GuildOS:CreateManagementPanel(c, win) end,
})

-- The officers' Toolkit is a sub-tab of Inner Circle (UI/ManagementPanel.lua): its switch stays in Settings, and
-- /outlawos open toolkit opens it.
UI:RegisterFeature({
    id = "toolkit", label = "Toolkit", order = 92, tab = false, opens = { "management", "tk:promote" },
    officerOnly = true,
})

-- The Calendar tab (between Gilded Feather and My Toon): the guild's events, the raid sign-ups and the
-- calendar's own views. It was Gilded Feather's Calendar sub-tab.
UI:RegisterFeature({
    id = "calendar", label = L["Calendar"], order = 20.5,
    build = function(c, win) GuildOS:CreateCalendarSub(c) end,
})

-- The Web page is a sub-tab of Settings now (UI/SettingsPanel.lua). Its switch stays in Settings, and
-- /outlawos open web opens it. Not officerOnly: publishing is each player's own choice.
UI:RegisterFeature({
    id = "web", label = L["Web"], order = 130, tab = false, opens = { "settings", "web" },
})

-- 1.51.30: Mentorship left Gilded Feather for a tab of its own, beside My Toon; the Newsroom (the Gazette's
-- team) sits beside Gilded Feather and the Calendar.
UI:RegisterFeature({
    id = "mentorship", label = "Mentorship", order = 31,
    condition = function() return GuildOS.Mentorship ~= nil end,
    build = function(c) return GuildOS.Mentorship:BuildTab(c) end,
})

UI:RegisterFeature({
    id = "newsroom", label = "Newsroom", order = 21,
    condition = function() return GuildOS.Newsroom ~= nil end,
    build = function(c) return GuildOS.Newsroom:BuildTab(c) end,
})

-- Festivals (UI/Festivals.lua): a festival running alone has its own tab; two or more at once share the
-- Festivals tab, a sub-tab each.
local function ownTab(id) return GuildOS.Festivals and GuildOS.Festivals:IsRunning(id) and not GuildOS.Festivals:Shared() end
UI:RegisterFeature({
    id = "festivals", label = "Festivals", order = 6,
    condition = function() return GuildOS.Festivals ~= nil and GuildOS.Festivals:Shared() end,
    build = function(c) return GuildOS.FestivalsPanel:Build(c) end,
})
-- Love Is in the Air (2027): Feb 1 to Feb 14.
UI:RegisterFeature({
    id = "love", label = "Love Is in the Air", order = 6,
    condition = function() return ownTab("love") end,
    build = function(c) return GuildOS.LoveIsInTheAirPanel:Build(c) end,
})
-- Outlaws' New Year: Dec 27, 2026 to Jan 3, 2027 (results until Jan 10).
UI:RegisterFeature({
    id = "newyear", label = "New Year", order = 6,
    condition = function() return ownTab("newyear") end,
    build = function(c) return GuildOS.NewYearPanel:Build(c) end,
})
-- Outlaws' Egg Hunt (Noblegarden 2027): Mar 20 to Mar 29 (results until Apr 5).
UI:RegisterFeature({
    id = "egghunt", label = "Egg Hunt", order = 6,
    condition = function() return ownTab("egghunt") end,
    build = function(c) return GuildOS.EggHuntPanel:Build(c) end,
})
-- Outlaws' Children's Week (2027): May 3 to May 10.
UI:RegisterFeature({
    id = "childrensweek", label = "Children's Week", order = 6,
    condition = function() return ownTab("childrensweek") end,
    build = function(c) return GuildOS.ChildrensWeekPanel:Build(c) end,
})
-- Outlaws' Midsummer Fire Festival (2027): Jun 21 to Jul 5.
UI:RegisterFeature({
    id = "midsummer", label = "Midsummer", order = 6,
    condition = function() return ownTab("midsummer") end,
    build = function(c) return GuildOS.MidsummerPanel:Build(c) end,
})
-- Lunar New Year (2027): Feb 6 to Feb 20.
UI:RegisterFeature({
    id = "lunar", label = "Lunar New Year", order = 6,
    condition = function() return ownTab("lunar") end,
    build = function(c) return GuildOS.LunarNewYearPanel:Build(c) end,
})
-- Winter Veil Secret Santa (1.51.55): from Dec 1 to mid-January.
UI:RegisterFeature({
    id = "winterveil", label = "Winter Veil", order = 7,
    condition = function() return ownTab("winterveil") end,
    build = function(c) return GuildOS.WinterVeilPanel:Build(c) end,
})

UI:RegisterFeature({
    id = "settings", label = L["Settings"], order = 140, core = true,
    build = function(c, win) GuildOS:CreateSettingsPanel(c, win) end,
})

-- Background modules: a Settings toggle and nothing else ------------
-- `tbc`: TBC content, listed only on TBC Anniversary (ADR-0014). `retail`: false when not on retail.
-- `forever`: false when not on WoW: Forever (issue #187).
local function background(id, label, desc, officerOnly, tbc, retail, forever)
    UI:RegisterFeature({
        id = id, label = label, desc = desc,
        tab = false, officerOnly = officerOnly, tbc = tbc, retail = retail, forever = forever,
        module = id,
    })
end

background("raidTracker",       L["Raid Tracker"],       L["Track raid attendance, penalties, and sessions"], true)
background("lootTracker",       L["Loot Tracker"],       L["Record loot drops from boss kills"])  -- personal loot on retail (#183)
background("lootMaster",        L["Loot Master"],        L["Master Loot with wishlist auto-council"], nil, nil, false)
-- Anniversary's and retail's (Midnight's flask, food and rune; issue #187); WoW: Forever has none.
background("consumableChecker", L["Consumable Checker"], L["Scan raid for missing flasks/food/elixirs"], nil, nil, nil, false)
background("raidHUD",           L["Raid CD Tracker"],    L["Floating tracker for raid cooldowns and consumable check"], nil, true)
background("trialTracker",      L["Trial Tracker"],      L["Track trial member progress (officer)"], true)
background("officerNotes",      L["Officer Notes"],      L["Private notes on guild members (officer)"], true)
background("commSystem",        L["Comm System"],        L["Sync member data between addon users"])
-- WoW: Forever only: on by default since issue #289 (was off until tested, #232).
background("founding",          L["Founding"],           L["The guild's founding and its founding members"], nil, false, false)
