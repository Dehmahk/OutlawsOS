# OutlawsOS

> ## READ-ONLY SOURCE. NO MODIFICATIONS ALLOWED.
>
> The OutlawOS source code is published here **so it can be read, and nothing more**. You may install it **unmodified** to play World of Warcraft. You may **not** modify it, publish a changed copy (including a fork), redistribute it or republish it without **written permission from Victoria**. Permission can be given or withdrawn at any time.
>
> Only the original GuildOS code, by danielcosta42, keeps its MIT License. Everything made for Eastern Kingdoms Outlaws (the Outlaw features, text, artwork and the OutlawOS name) is **all rights reserved**. See [`OutlawOS/LICENSE.txt`](OutlawOS/LICENSE.txt).

**OutlawOS** is the Eastern Kingdoms Outlaws edition of GuildOS, a guild manager addon for **World of Warcraft: Forever** and Retail. It runs the whole guild from inside the game: roster, raids, loot, recruitment, mentorship, professions, alliances, events and more.

- **Current version:** 1.52.16 (see [`OutlawOS/CHANGELOG.md`](OutlawOS/CHANGELOG.md))
- **Game versions:** TOC interface 20506, 16001 and 120105
- **Slash commands:** `/outlawos`, `/outlawsos`, `/gos`, `/guildos`

It's a fork of [GuildOS](https://github.com/danielcosta42/GuildOS) by Chehul (danielcosta42). The original GuildOS code stays under the MIT License, with its copyright notice kept in [`OutlawOS/LICENSE.txt`](OutlawOS/LICENSE.txt). The Outlaw changes and additions are not MIT: they are all rights reserved, as the notice at the top says.

---

## Install

1. Download this repo (green **Code** button > **Download ZIP**) or clone it.
2. Copy the **`OutlawOS`** folder into your AddOns folder:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns\`
   - Retail: `World of Warcraft\_retail_\Interface\AddOns\`
3. The final path should look like `...\AddOns\OutlawOS\OutlawOS.toc`. If it is nested one level deeper (for example `OutlawOS\OutlawOS\OutlawOS.toc`), move the inner folder up.
4. **Fully restart WoW.** `/reload` is not enough on first install or after an update that adds a saved variable.
5. Type `/gos` in game to open the addon.

If you have an older copy installed under the name `GuildOS`, delete that folder first so the two don't clash.

### Updating
Replace the whole `OutlawOS` folder with the new one and `/reload`. Your settings and guild data live in `WTF\Account\<ACCOUNT>\SavedVariables\` and are not touched. The changelog says when a full restart is needed.

---

## What it does

### Roster and members
- Guild roster with sortable columns, online status, class, spec, item level, professions and notes
- Member cards with officer notes, leave, alt links and history
- Alt detection and an alt roster
- Trial tracking and join requests
- Inactivity lists and cleanup suggestions that skip people on leave, with officer notes, or marked away in notes
- Roster log, backup, export and import

### Raids
- Raid sign-ups by day and role, with an applications panel
- Attendance tracking and the Raider roster
- Raid planner, raid tools and a raid HUD
- **Cores**: build raid teams with role meters for the format (10, 20 or 40), open slots, a Ready bar, Bloodlust, battle res and raid-buff coverage, starters and reserves, and per-core loot rules
- Dungeon log, including Scarlet Monastery counted only when all four wings are done

### Loot
- Loot council, loot master, loot rules, loot tracker and loot equity
- Soft reserve and wishlist systems
- Trade council

### Alliances
- Link allied guilds, share rosters and chat across the alliance
- **Alliance cores** with the same screen as guild cores: Roster, Requests, Rule and Config tabs
- Anyone in the alliance can request a spot; officers and raid leaders accept or decline
- Add by name with suggestions from every allied guild, plus suggestions filtered by day and time
- Alliance raid sign-ups and an alliance-wide who list

### Recruitment
- Recruitment tracker, scanner, beacon and guild finder
- Recruit info with copyable answers to commonly asked questions
- Engagement tracking for prospects

### Community
- **Mentorship** with mentor points, ranks and a ladder, plus a teach list for new members
- **The Gazette**: newsroom, tip line, short story of the week and classifieds
- **Movie Night** with polls, rotation by genre and date, multi-night runs, "I was there" and ratings
- **Winter Veil** seasonal events, snow globes, sign-ups and a draw
- Guild polls, announcements, bulletin board, achievements, milestones and points

### Professions and economy
- Profession directory and sync, recipe tracker and craft finder
- Craft orders
- Guild bank panel, bank planning and cleanup
- Market and item prices

### Calendar
- Guild calendar with event kinds: Raid, Dungeon, PvP, Farm, Social and Other
- The **Raids** tab and the Next Raid banner only show **Raid** events. Set social events such as game nights to *Social*.
- Reminders and a game-calendar bridge
- An **`OutlawOSExport`** saved variable with events from a day ago to 60 days ahead, for outside tools

### Tools for officers
- Toolkit, audit panel, reports and a weekly digest
- Guild analytics
- Officer tour and onboarding for new officers
- Self test and settings panel

---

## Slash commands

| Command | What it does |
|---|---|
| `/gos`, `/guildos`, `/outlawos`, `/outlawsos` | Open the main window |
| `/eko` | Open the Eastern Kingdoms Outlaws hub |
| `/a <message>` | Send a message to the alliance chat |
| `/timeaway` | Set or clear your leave. `/timeaway 14 Visiting family` or `/timeaway 12/28 Vacation` sets it straight away, `/timeaway back` ends it |
| `/gspec`, `/mychar` | Specs and character info |
| `/declineinactive` | Decline join requests from inactive characters |
| `/veil` | Winter Veil sign-ups and draw (officers also get `/veil draw` and `/veil pull`) |

The in-game settings panel lists the rest.

---

## Discord: OutlawBot

The calendar can be mirrored to Discord by **OutlawBot**, a separate bot that reads the `OutlawOSExport` saved variable and creates, updates and removes Discord scheduled events: https://github.com/Dehmahk/Outlaw-Discord-Bot

WoW only writes saved variables on `/reload` or logout, so the bot sees calendar changes after one of those (within about a minute).

---

## Repo layout

```
OutlawOS/
  OutlawOS.toc        addon manifest
  Core/               startup, database, utilities
  Modules/            feature logic (roster, raids, loot, alliances, ...)
  UI/                 windows, panels and widgets
  Data/               static data and the in-game changelog
  Locales/            translations
  Libs/               bundled libraries
  Media/              textures, fonts and sounds
  CHANGELOG.md        release notes
  LICENSE.txt
  THIRD_PARTY_NOTICES.txt
README.md
```

---

## Troubleshooting

- **Nothing shows up in the AddOns list:** check the path in step 3 of Install.
- **New art or tabs are missing after an update:** fully close and reopen WoW instead of `/reload`.
- **Lua errors after an update:** make sure no old `GuildOS` folder is still in AddOns, then restart WoW.
- **Alliance info looks out of date:** other guilds' online status, attendance, spec and item level are only shared when their officers run a recent OutlawOS. Ask them to update.
- **Discord events are not updating:** `/reload` in game, then wait about a minute. Check that OutlawBot is running.

---

## Contributing and feedback

Bug reports and suggestions are welcome as GitHub issues. Please include your OutlawOS version (shown at the top of `/gos`), what you expected, what happened, and any Lua error text.

---

## License

MIT. See [`OutlawOS/LICENSE.txt`](OutlawOS/LICENSE.txt). Bundled libraries keep their own license terms, listed in [`OutlawOS/THIRD_PARTY_NOTICES.txt`](OutlawOS/THIRD_PARTY_NOTICES.txt).

---

## Development help

Invited developers, see [`CONTRIBUTING.md`](CONTRIBUTING.md) for how to send a fix and [`ARCHITECTURE.md`](ARCHITECTURE.md) for how the addon is laid out. The read-only notice above still applies to everyone else.
