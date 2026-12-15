# How OutlawOS is laid out

Everything lives under `OutlawOS/`. The addon is one global table, `GuildOS`, and each module hangs off it (`GuildOS.SyncService`, `GuildOS.Keepsakes`, and so on). There is no build step: the `.toc` lists the files and the game loads them in that order.

## Load order (`OutlawOS.toc`)

1. `Libs/` (bundled libraries)
2. `Core/`: `Config` (version, release switches), `Compat` (differences between WoW Forever and Retail), `Utils`, `Data`, `Core` (events and module start-up), `Commands`, `Style`, `Hush`, `Probe`, `SendDiag`
3. `Data/`: static tables (dungeons, professions, drop ids) and `Changelog.lua` (the in-game release notes sent in every check-in)
4. `Modules/`: one file per feature (sync, comms, roster log, trials, raids, loot, festivals, keepsakes and many more)
5. `UI/`: windows and panels. `UI/EKO.lua` is the largest file (over 12,000 lines) and holds the guild-specific Outlaw features.

## Start-up and modules

`Core/Core.lua` has a `MODULE_START` list. Each entry names a module and is started once the saved data is ready, with each start timed. Festival modules (Winter Veil, Lunar New Year and so on) are marked `season = true` and only start when their season is near, so out-of-season festivals use no timers.

## Saved data

The saved variable is `GuildOSDB` (file `OutlawOS.lua` in the account's SavedVariables). The per-guild store is `GuildOS.db`, kept under the guild and realm name. Most stores are capped (journal 1,000 entries, for example) so the file stays small.

## Talking to other players

- **`Modules/SyncService.lua`** is the front door. `Publish(domain, act, data, opts)` sends; `On(domain, function(env, sender) ... end)` receives. `opts.priority` sets the queue, and `opts.now = true` uses the fast lane for time-critical messages. Some domains (festivals, keepsakes) are guild-only.
- **`Modules/CommSystem.lua`** does the packing, chunking (a message over 250 bytes is split), and drops a repeat before unpacking it. Sends go through ChatThrottleLib so the game's rate limit is respected.
- **`Core/SendDiag.lua`** counts what is sent and keeps the sends that led up to a throttle warning (`/outlawos senddiag`, `/outlawos senddiag log`).

## Measuring

`GuildOS.Perf` times named sections (`Start`, `Stop`) and counts events (`Count`). `/outlawos perf` prints them, the garbage each made, and which festivals are asleep. `/outlawos perf mem` shows the size of the saved data, and `/outlawos perf roster` times a roster walk.

## Keepsakes

- `Modules/Keepsakes.lua`: the catalog (`K.CATALOG`), which are earned from what the addon already knows (`AUTO` functions), which an officer awards (a shared record), Showcase pins, chat links.
- `Modules/KeepsakePlus.lua`: full-set keepsakes, festival-year tiers, progress counters, share text, standings, award history and the General keepsakes. Everything here is worked out locally; nothing new is sent.
- `UI/KeepsakesPanel.lua` and `UI/KeepsakeUnlock.lua`: the collection page and the unlock pop-ups.

## Festivals

Each festival is a module (`WinterVeil`, `LunarNewYear`, `LoveIsInTheAir`, `EggHunt`, and others), plus `UI/FestivalAmbience.lua` for the toasts, greetings and background effects. Winter Veil keeps a store per year (`db.veil[year]`), and the earliest draw wins.

## Compatibility

`Core/Compat.lua` hides the differences between clients (roster calls, realm names, timers). It also has `Compat.Busy()` (in combat or in an instance) and `Compat.NewIdleTicker`, which pauses cosmetic timers while busy. Use those for anything that is not needed in a fight.

## Tests

There is no test suite in the repository. The maintainer checks changes with a headless Lua 5.1 harness that stubs the game's functions, then in game. `tools/release_check.py --dev` is the automated check, and it is what CI runs.
