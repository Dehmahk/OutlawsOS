----------------------------------------------------------------------
-- Guild OS - What this release changed (EKO patch: the Now tab's update notice).
-- Each client sends its version and these notes in its check-in ("ekowho"), so a guildmate on an
-- older OutlawOS sees "OutlawOS x is out" on the Now tab and can read the changes. The notes go out on
-- every login, so keep them short (1500 characters at most, cut past that). Update them with each release.
----------------------------------------------------------------------
GuildOS.RELEASE_NOTES = {
    version = "1.52.15",
    text = [[
- My Toon: Event Collection. Keepsakes from guild events on shelves; shift-click to link one in chat, right-click to pin up to three.
- Member cards: a Showcase of the member's pinned keepsakes, and "View all" for their whole collection.
- Mentorship: new Pairings tab (who is paired with whom, progress, last session); Our Mentors lists each Mentor's mentees; officers can assign a mentee by hand.
- Raffle: Mentors keep their tickets.
- My Toon and member cards: the join date is the earliest across your alts.
- Movie Night: the vote has every submitted movie and scrolls; Submissions has genre tabs and live vote counts.
- Event Collection: 20 new keepsakes (33 in all): seasons, contests, raffle and milestones. Some come by themselves; officers and Event Organizers hand out the rest.
- Raid cores: added to one? A banner tells you who to message for the next steps.
- Raid core rosters catch up at login, and a Sync rosters button on each core sends and fetches the newest.
- Polls catch up: log in and you get every poll and vote you missed.
- Controllers: works with ConsolePort's cursor; new key bindings answer the loot roll popup (Key Bindings > AddOns > OutlawOS). OutlawOS no longer holds a controller's input.
- Name boxes suggest names as you type. Chat Lookup is first on People.
- Calendar: Event Templates is a clear picker with Delete and Undo.
- Fixes: tooltip errors, the Founding Badge date, no Reports error in combat, no "action blocked" from the Recruitment badge.
]],
}
