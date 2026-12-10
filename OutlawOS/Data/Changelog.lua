----------------------------------------------------------------------
-- Guild OS - What this release changed (EKO patch: the Now tab's update notice).
-- Each client sends its version and these notes in its check-in ("ekowho"), so a guildmate on an
-- older OutlawOS sees "OutlawOS x is out" on the Now tab and can read the changes. The notes go out on
-- every login, so keep them short (1500 characters at most, cut past that). Update them with each release.
----------------------------------------------------------------------
GuildOS.RELEASE_NOTES = {
    version = "1.51.65",
    text = [[
- Movie Night: the dated schedule (Comedy Dec 11-12, Christmas Dec 24-26 with a different movie each night, then Horror, Sci-Fi & Fantasy, Anime, Action, Mystery, Musical). Click "I was there" on Recently Watched if you watched at least half.
- Winter Veil: new snow globe art for every scene, and its tab sits between Now and Ledger.
- Scarlet Monastery only counts on the Bounty Board when all 4 wings are cleared.
- Tip Line tips and Classifieds ads can be up to 600 characters. New looks for the Tip Line, Classifieds, Short Story, Team, Teach List and Mentorship Ladder.
- Raid sign-ups from people who left the guild drop off the list on their own.
- Alliance raids: your own guild's alliance sign-ups show on the alliance raid page, so you can add yourself to a core.
- Join the Team: Mentors is open. Apply takes you to the Mentorship tab.
- Member cards show the keepsakes that member pinned to their Showcase (hover for details, shift-click to link).
- My Toon: Event Collection. Keepsakes from guild events on display shelves, with a Showcase (right-click to pin up to three) and chat links (shift-click). Officers can award keepsakes for events OutlawOS cannot see.
- Mentorship: new Pairings tab. Every pair grouped by Mentor, with online status, days paired, Teach List progress and the last session; filters for Active, Graduated, Ended, by Mentor and "Needs a check-in"; name search; and a Pair Details panel.
- Mentorship > Our Mentors: each Mentor lists their current mentees (online or offline, and since when).
- Chat Lookup: the name box suggests guild members as you type.
- Inner Circle > People: Chat Lookup is the first button in the bar (officers, Co-GM and Guild Master).
- Raffle: Mentors are no longer treated as leadership, so they keep their tickets and prize chance.
- Member card: the Joined tile names the alt whose date it is.
- My Toon join date now shows the earliest date across your alts.
- Name boxes suggest as you type, with typo tolerance, and show above dialogs.
- Fixes: guild chat hidden in combat no longer raises a Reports error; the Recruitment badge timer no longer triggers an "action blocked" message; the main window and AFK screen no longer capture input on a controller.
- Mentorship: officers can assign a mentee by hand (Overview bar, Assign on each Mentor and on each request), with or without a sign-up. Applications and requests now show Online or Offline.
- Member reports now say who they were sent to, and print "Report received" when an officer confirms having it, so a report that did not land is visible.
- Alliance cores now look and work like guild cores: role meters, open slots, ready bar, coverage, sortable member table with bulk actions, Invite online, Whisper roster, Requests, Rule and Config tabs, Suggested by day and time, and Add by name with suggestions.
- Manage Cores: filter the suggested raiders by the days and time of day they signed up for.
- Members on leave, with an officer note, or with an away note are skipped by inactivity cleanup.
- The guild calendar can show up in Discord through OutlawBot.
]],
}
