# Contributing to OutlawOS

OutlawOS is the Eastern Kingdoms Outlaws edition of GuildOS. The source is published so it can be read. Changes are made only by people Victoria has invited, with her written permission (see the notice at the top of the [README](README.md) and [`OutlawOS/LICENSE.txt`](OutlawOS/LICENSE.txt)).

**Not invited?** You can still help. Open an issue with the bug report form. If you know the fix, paste it as a diff in the "suggested fix" box. You do not need a branch, a fork or a pull request.

## For invited developers

### Ground rules

- **No forks and no public copies.** Work in a branch of this repository (you get Write access when you are invited) or send a patch.
- **Branches, not `main`.** Name branches `fix/short-name` or `feature/short-name`. `main` only changes by an approved pull request.
- **Victoria merges and releases.** Do not bump the version, edit the release notes (`Data/Changelog.lua`, `CHANGELOG.md`), change the release switches in `Core/Config.lua`, or upload anything to CurseForge.
- **Your contribution is yours to give.** By sending a change you confirm it is your own work and you let Victoria use it in OutlawOS under the same terms as the rest of the Outlaw code.
- **Credit** goes in the changelog and in the pull request. Commits in this repository are made by the maintainer, so please do not rely on a `Co-authored-by` line.
- **No secrets, no `.env`, no tokens, no AI assistant credit lines.** The check below fails on them. The bot (OutlawBot) is not in this repository and is not part of this work.

### Sending a change

**With a branch:** create the branch, commit, push, open a pull request. The pull request form lists what to confirm.

**With a patch:** from a clone of the repository, commit your change on a local branch and run

```
git format-patch main --stdout > my-fix.patch
```

then attach `my-fix.patch` to the Discord dev channel or to an issue. It can be applied with `git am`, which keeps your name on the commit.

### Checks

Run this before you send anything (needs Python 3 and either `luac` for Lua 5.1 or the `lupa` Python package):

```
python tools/release_check.py OutlawOS --dev
```

It compiles every Lua file as Lua 5.1, and looks for tokens, `.env` files and credit lines. The same check runs on every pull request. `python tools/dead_code.py OutlawOS` lists functions that nothing calls, which is useful before a tidy-up. It never deletes anything.

There is no automated in-game test. Say in the pull request what you tried in game and on which client (WoW Forever or Retail), or say "not tried in game".

### Things that have gone wrong before

- **Sync and send logic.** Do not change send cadence, retry, batching, payload or sync behaviour on a hunch. The game throttles addon messages, and a change that looks harmless can start dropping them. Bring a profile (`/outlawos perf`) or a log (`/outlawos senddiag log`).
- **Two functions with one name.** A later `function GuildOS:Name` silently replaces an earlier one with the same name. In 1.53.33 a new roster cache was named `RosterKey`, an older function further down had the same name, and the cache never ran for three releases. Search for the name before you add a function.
- **New files and art.** A new `.lua` file in the `.toc`, or a new texture, needs a full game restart, not `/reload`.
- **Frames start shown.** `CreateFrame` returns a visible frame. Hide it at creation if it should wait.
- **Fonts.** The game fonts lack some glyphs (for example ▾ ● ○ ▼). Use plain text. FontStrings truncate instead of wrapping unless you set a width.
- **Tooltips.** Call `ClearLines` first, then `AddLine`.
- **Lua 5.1 only.** No `goto`, no integer division, no `table.unpack` (use `unpack`).

See [`ARCHITECTURE.md`](ARCHITECTURE.md) for where things live.
