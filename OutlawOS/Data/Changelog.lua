----------------------------------------------------------------------
-- Guild OS - What this release changed (EKO patch: the Now tab's update notice).
-- Each client sends its version and these notes in its check-in ("ekowho"), so a guildmate on an
-- older OutlawOS sees "OutlawOS x is out" on the Now tab and can read the changes. The notes go out on
-- every login, so keep them short (1500 characters at most, cut past that). Update them with each release.
----------------------------------------------------------------------
GuildOS.RELEASE_NOTES = {
    version = "1.52.9",
    text = [[
- My Toon: Event Collection. Keepsakes from guild events on shelves; shift-click to link one in chat, right-click to pin up to three.
- Member cards: a Showcase of the member's pinned keepsakes, and "View all" for their whole collection.
- Mentorship: new Pairings tab (who is paired with whom, progress, last session); Our Mentors lists each Mentor's mentees; officers can assign a mentee by hand.
- Raffle: Mentors keep their tickets.
- My Toon and member cards: the join date is the earliest across your alts.
- Movie Night: the vote has every submitted movie (up to 12) and scrolls. An officer's older copy can no longer wipe it.
- Keepsake tooltips show the keepsake's picture, in chat links too.
- Raid cores: added to one? A banner tells you who to message for the next steps.
- Raid core rosters catch up at login, and a Sync rosters button on each core sends and fetches the newest.
- Polls catch up: log in and you get every poll and vote you missed.
- Controllers: works with ConsolePort's cursor; new key bindings answer the loot roll popup (Key Bindings > AddOns > OutlawOS). OutlawOS no longer holds a controller's input.
- Name boxes suggest names as you type, typos included. Chat Lookup is the first button on People.
- Calendar: Event Templates is a clear picker: what each template sets, Use, and Delete with a confirmation and Undo.
- Fixes: no Reports error from guild chat in combat, no "action blocked" from the Recruitment badge, and reports tell you who received them.
]],
}
