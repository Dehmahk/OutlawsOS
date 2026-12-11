----------------------------------------------------------------------
-- Guild OS - What this release changed (EKO patch: the Now tab's update notice).
-- Each client sends its version and these notes in its check-in ("ekowho"), so a guildmate on an
-- older OutlawOS sees "OutlawOS x is out" on the Now tab and can read the changes. The notes go out on
-- every login, so keep them short (1500 characters at most, cut past that). Update them with each release.
----------------------------------------------------------------------
GuildOS.RELEASE_NOTES = {
    version = "1.52.16",
    text = [[
- Raid leader ranks are now one guild-wide list, so a leader's roster and Sync rosters reach everyone. Tick ranks in Cores > Config.
- Winter Veil: the Guild Master can preview Draw, Wrapping and Opening; globes open until Jan 1; screens tidied.
- Leaving the guild takes someone off raid cores and sign-ups; leaders' addons do it, and catch up at login.
- Crafts: the recipe card lists every online crafter, with View all for the full list.
- No "Looking to join?" for members whose guild was still loading, or for a member's guildless alts.
- My Toon: Event Collection, 33 keepsakes; officers and Event Organizers hand out the event ones. Shift-click to link, right-click to pin three.
- Member cards: a Showcase of pinned keepsakes. The join date is the earliest across your alts.
- Mentorship: Pairings tab; Our Mentors lists each Mentor's mentees; officers can assign a mentee by hand. Mentors keep their raffle tickets.
- Movie Night: the vote has every submitted movie; Submissions has genre tabs and live counts.
- Raid cores: a banner tells you who to message when you're added. Rosters catch up at login, with a Sync rosters button.
- Polls catch up: log in and you get every poll and vote you missed.
- Controllers: works with ConsolePort; new key bindings answer the loot roll popup.
- Name boxes suggest names as you type. Calendar: Event Templates is a clear picker.
- Fixes: tooltip errors, the Founding Badge date, no Reports error in combat, no "action blocked" from the Recruitment badge.
]],
}
