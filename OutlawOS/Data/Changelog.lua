----------------------------------------------------------------------
-- Guild OS - What this release changed (EKO patch: the Now tab's update notice).
-- Each client sends its version and these notes in its check-in ("ekowho"), so a guildmate on an
-- older OutlawOS sees "OutlawOS x is out" on the Now tab and can read the changes. The notes go out on
-- every login, so keep them short (1500 characters at most, cut past that). Update them with each release.
----------------------------------------------------------------------
GuildOS.RELEASE_NOTES = {
    version = "1.53.36",
    text = [[- Keepsakes: 14 new General keepsakes (raids, dungeons, polls, calendar, alts, Discord, mentoring, collection size), full-set and anniversary keepsakes, progress on locked ones, five Showcase pins, share-to-chat, award history, and a General tab.
- Roster: the heavy roster checks no longer freeze the game for about a second at a time.
- Winter Veil: the wrapped-globe tracker counts the right circle; snowballs reworked.
- Festival greeting: no more empty box before the first toast.
- A "since you were away" line at login; festivals only run in season; quieter timers in combat and instances.
- New: /outlawos keepsakes share, /outlawos perf mem, /outlawos senddiag log.]],
}
