----------------------------------------------------------------------
-- Guild OS - What this release changed (EKO patch: the Now tab's update notice).
-- Each client sends its version and these notes in its check-in ("ekowho"), so a guildmate on an
-- older OutlawOS sees "OutlawOS x is out" on the Now tab and can read the changes. The notes go out on
-- every login, so keep them short (1500 characters at most, cut past that). Update them with each release.
----------------------------------------------------------------------
GuildOS.RELEASE_NOTES = {
    version = "1.51.67",
    text = [[
- My Toon: Event Collection. Keepsakes from guild events on display shelves, with a Showcase (right-click to pin up to three) and chat links (shift-click). Officers can award keepsakes for events OutlawOS cannot see.
- Member cards have a Showcase: the three keepsakes that member pinned, on pedestals.
- Member cards: "n / 13 keepsakes · View" opens that Outlaw's whole Event Collection.
- Member cards show the keepsakes that member pinned to their Showcase (hover for details, shift-click to link).
- Mentorship: new Pairings tab. Every pair grouped by Mentor, with online status, days paired, Teach List progress and the last session; filters for Active, Graduated, Ended, by Mentor and "Needs a check-in"; name search; and a Pair Details panel.
- Pairings: the "Mentors with a Free Slot" tile shows every Mentor with room, including those with no mentee yet, each with Assign.
- Mentorship > Our Mentors: each Mentor lists their current mentees (online or offline, and since when).
- Raffle: Mentors are no longer treated as leadership, so they keep their tickets and prize chance.
- My Toon join date now shows the earliest date across your alts.
- Member card: the Joined tile names the alt whose date it is.
- Inner Circle > People: Chat Lookup is the first button in the bar (officers, Co-GM and Guild Master).
- Chat Lookup: the name box suggests guild members as you type.
- Name boxes suggest as you type, with typo tolerance, and show above dialogs.
- Mentorship: a Mentor approved under a lower-case name now shows with their real name, class colour and online status.
- Controllers: OutlawOS windows work with the ConsolePort cursor, and the loot roll popup's answers can be bound to keys or controller buttons (Key Bindings > AddOns > OutlawOS).
- Officers: /eko pads counts who plays OutlawOS on a controller (ConsolePort or the game's gamepad mode), from the usual check-ins.
- Movie Night: the vote has every submitted movie of the genre (up to 12, was 6) and scrolls past five. Saving submissions while nobody has voted yet restarts the vote with the new list.
- Fixes: guild chat hidden in combat no longer raises a Reports error; the Recruitment badge timer no longer triggers an "action blocked" message; the main window and AFK screen no longer capture input on a controller.
]],
}
