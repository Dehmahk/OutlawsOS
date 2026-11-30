# Changelog

## 1.42.31

### Raid sign-up: Applications tab
- New Raids > Applications tab for officers and raid leaders. The list on the left holds every raid sign-up with their role, days, status and when they signed up, online dot included. Filter by All, New, Accepted, Waitlist or Declined, or search by name. New ones come first.
- Pick one to see everything they put in: role, second role, class and spec, item level, the days and times they can raid (lit up), their note and when they signed up. Under it, the raid record (attendance %, raids, missed in a row, last raid, in the latest guild raid) and which cores they are already on.
- Review each one: set New, Accepted, Waitlist or Declined and add a short note. Reviews are shared between officers and raid leaders only, and other members' clients drop them. If someone changes their sign-up after you reviewed it, the list says "updated" and the review says to look again.
- Buttons for Member card, Whisper and Add to a core on each application.

## 1.42.30

### Raid sign-up
- Right-click a name in the sign-up list to open their member card. It opens in front of the sign-up window. Hovering a row now says so.

## 1.42.29

### Raid sign-up
- The TIME column was cut off ("Afternoon/..."). It now reads AM/PM/Eve/Late in a wider column. Copy list still spells the times out.
- Your own character always shows the online dot.

## 1.42.28

### Raid sign-up
- A second role: "Can also play" lets you name a role you could cover. It shows next to your role in the list (for example "Tank +Heal"), and the role filter counts it.
- Sort and filter: click a column heading to sort (click again to reverse). Filter by role and by day.
- A green dot beside the names of members who are online now.
- Raid attendance, from the same records as the Raids tab: the ATT column shows each person's share of guild raids they were in. Hover for raids attended, how many of the latest raids they missed in a row, the date of their last raid, and whether they were in the most recent guild raid.
- For officers and raid leaders: click names in the list to pick them, or Select shown for everyone listed, then Add selected to core to put them on a core's roster (with the role they signed up for). Review the roster under Raids > Cores.
- Officer notes: officers get a + (N once there is a note) at the end of each row for a private note about that sign-up. Notes are shared between officers only, as strikes are.
- Reminders: once a week, a chat line for anyone who has not signed up (or whose sign-up is over three weeks old) with the command to open the screen. The AFK screen's Guild news lists how many have signed up and the best days.

## 1.42.27

### Raid sign-up
- The Core sign-ups button is hidden from the Sign up for raids banner for now, so members only see the one raid sign-up screen. The Raids tab's Core Sign-up button is now Raid Sign-up and opens the same screen. The Core sign-ups window itself is untouched (`/outlawos signup` still opens it), and a switch in UI/Dashboard.lua (SHOW_CORE_BUTTON) puts the button back.

## 1.42.26

### Raid sign-up
- New one-screen "Sign up for raids" for the whole guild, for the weeks before the cores have leaders. Each member picks their role (the ones their class can play), spec, the days and times of day (Eastern) they can raid, and a short note. Item level is filled in from the character's gear.
- Everyone in the guild sees the full list, with a summary of how many tanks, healers, melee and ranged have signed up and which days suit the most people. Copy list gives a block to paste into Discord. Hover a row for the note.
- The Sign up for raids banner on the Now tab opens it, and shows how many are signed up and the best days. The old Core sign-ups window stays, as a second button on the banner. `/outlawos raidsignup` opens the screen too.
- Entries sync over the guild channel from each member's own client and are filed under the sender's name, so nobody can sign someone else up. A member's own entry is sent again at login, and officers and raid leaders hand the list to anyone who logs in without it. Entries older than 45 days drop off.

## 1.42.25

### AFK screen
- The night and long-AFK dim mode was too dark to read. It now fades to about 72% instead of 45%. `/eko afkscreen dim` still turns the dimming off completely.

## 1.42.24

### Last seen zone
- The addon now remembers the last zone each guild member was seen in. It is written only while they are online, so after they log off it still holds the last place they were. It starts recording from this update on; nothing from before exists.
- The member card shows "Last seen in <zone> (3h ago)", and the roster tooltip shows the same line for offline members.

## 1.42.23

### Notoriety levels
- Notoriety is now a leveling system with 20 numbered levels. Points are earned exactly as before, so everyone keeps the progress they already have. The five titles keep their old thresholds: Fresh Face (levels 1-2), Known Outlaw (3-5, from 12 points), Wanted (6-8, from 35), Notorious (9-11, from 70) and Most Wanted (12 and up, from 120).
- The member card and roster tooltip show the level next to the score, for example "Level 7 Wanted".
- The AFK screen has a Your Notoriety bar with your level and the way to the next one, the login banner shows your level, and the AFK news lists level-ups from the last two days.
- New Toolkit > Notoriety tab: the latest level-ups, this week's top gainers, and the overall top 25. Copy top 10 and Copy level-ups give an in-game line (255 or less) to post in guild chat.
- Level-ups are noticed about every ten minutes by each client from the same synced records. The first check after updating only records where everyone is, so there is no flood of announcements.

## 1.42.22

### Raffle
- Leadership (Guild Master, GM Alt, Co-GM, Officers, Raid Marshals) is skipped automatically in the draw. Their entries still count toward how many Outlaws entered, and the draw tells the officer how many were skipped.
- Each winner row has a Redraw button for officers. It rolls that place again; the old winner, everyone else already placed and leadership stay out. Redrawn places are marked, so the Winners list matches what really happened.
- New Copy rules button writes the raffle rules from the live prizes and thresholds, so the sheet and Discord copy never go out of date. The How it works box now mentions the leadership rule.

### Chat Lookup
- Add strike button on a member's card. The first line picks the level (1, 2 or 3), then the reason, and the newest chat lines matching the word box (or the latest three) are filled in as evidence.
- New Timeline view per member: joined, rank changes, strikes, milestones, raffle wins and first and latest chat on record, newest first.

### Guild goals, anniversaries and recruiting
- Officers set goals for Outlaws online and raffle entries (Toolkit > Milestones > Guild goals, or /eko goals). The AFK screen shows progress bars and the login banner shows the numbers. Nothing shows until a goal is set.
- The AFK screen's news now lists guild anniversaries (one month, three, six, a year) on the day.
- Recruitment tab: Copy Discord + OutlawOS message gives one in-game line (255 or less) to paste or whisper to a recruit.

### Updates, checks and tours
- Toolkit > Health: a Whisper button on each guildmate who is behind (the message is filled in), and Copy names of those behind. Officers also get one chat line a day with how many are behind.
- Toolkit > Tests has a new Checklist at the top: Run all checks tests the guild, sync, chat logging and raffle pieces and every built-in self-test, with failures listed first.
- A short member tour for everyone who is not an officer, offered once in chat. /outlawos tour opens it (officers still get theirs; /outlawos tour member shows the member one).

## 1.42.21

### Tests (Inner Circle > Toolkit)
- The Test functions section moved out of Settings into a new Toolkit > Tests tab (officers only). Settings keeps a short note with an Open Tests button.
- It now holds all of our tests: AFK screen (day and night), raffle draw popup, Matriarch's entrance, login banner, Mentions alert, the raid tools (Consumable Check, Roll Popup, Wishlist Council, Roll Tracker, Loot Frame, Raid Status, Attendance Export), and the checks (Self-test, Probe the client, Style preview, Chat Lookup history fetch). Each has a one-line description.

## 1.42.20

### Chat Lookup
- New Fetch older chat button asks the server for guild chat from before your client was logging, in batches of 100 until it has no more, and keeps every line with its original time. A line says how far back the server went. Lines already in the log are not added twice.
- An officer's, Co-GM's or GM's client also does this by itself about a minute and a half after login, at most once every 6 hours, and tells you in chat how many lines it pulled. So what was said while no officer was online is picked up the next time one logs in, as far back as the server still holds it.

## 1.42.19

### Chat Lookup (Inner Circle > Toolkit)
- New Chat Lookup tab for the Guild Master, GM Alt, Co-Guild Master and Officers (other ranks do not see the tab). Type a member's name and see everything they said in guild chat, newest first, with the date and time of each line. A partial name lists the matches to pick from, and with no name it shows who spoke most recently.
- A card about the member: rank, level and class, online or last on, join date, strikes with their reason, date and who gave them, Outlaw Messenger staff notes, guild and officer notes, and this week's Bounty Board clears.
- Filter the lines by a word, copy the whole log as text for #staff-reports, or whisper them from the same page.
- Guild chat is written down as it arrives on those ranks' clients only, kept 120 days (400 lines per person). It also reads the guild channel history Outlaw Messenger saved and the chat the server still holds. A line said while no eligible officer was online is not in any log.

## 1.42.18

### AFK screen
- The fade in and out is slower (0.8 seconds).

## 1.42.17

### AFK screen
- You are no longer listed among the guild leaders online.

## 1.42.16

### AFK screen
- Bounty Board: a bar shows your clears against the top Outlaw's. Raffle: a bar fills toward the Sunday 8:30 PM ET draw and shows the time left.
- Mentions and whispers: the Guild Chat header shows how many times your name came up and how many whispers you got while away. Click it to read them, click again to go back to the chat.
- The online line now names the guild leaders (guild master, officers, recruiters) who are online.
- Guild news shows level milestones (every ten levels and the level cap), guild achievements, finished attunements, joins and promotions. A wave of four or more promotions to the same rank becomes one line, and a repeat of the same promotion shows once.
- A new "Next guild event" box shows the next event from the Calendar tab with a countdown.
- A tip line at the bottom rotates every few seconds: how entries work, prize amounts, draw times and the next event.
- The screen fades in and out instead of snapping.
- Dim mode: between 11 PM and 6 AM, and after 30 minutes away, the screen dims and shifts a few pixels each minute so it does not burn in. /eko afkscreen dim turns it off or on, /eko afkscreen test night previews it.
- Taller layout, scaled to fit shorter screens.

## 1.42.15

### AFK screen
- The guild news shows each promotion or join once instead of repeating the same line.

## 1.42.14

### AFK screen
- The guild news panel is wider again so long names like "Moltencore Flameheart promoted to Outlaw" fit without being cut off.

## 1.42.13

### AFK screen
- The background is now fully solid, so chat, nameplates, the quest tracker and popups no longer show through behind it. The guild news panel is a little wider so "promoted to Outlaw" lines are not cut off.

## 1.42.12

### AFK screen
- Print Screen takes its screenshot without closing the AFK screen.

## 1.42.11

### AFK screen
- The Bounty Board and raffle lines no longer print over each other when one wraps. The guild news shows how long ago each item was on the right instead of cutting the line off, and the dark backdrop is a little darker so the chat behind it does not show through.

## 1.42.10

### AFK screen
- The guild chat on the AFK screen is now the real, live guild chat feed: the history you missed, the channel tabs, and a box to type a reply and send it, without leaving the screen. Replying can clear your AFK, so the screen stays up for a while after you send. Click outside the panels, press a key or move to leave.

## 1.42.9

### AFK screen
- New OutlawOS AFK screen. When you go AFK it covers the screen with the guild banner, a clock and how long you have been away, the Bounty Board (time left, your clears), the Sunday raffle (draw time, your entries and chance, winners once drawn), the guild chat you are missing, and guild news (joins and promotions). Click, press a key or move to come back.
- /eko afkscreen turns it off or on for you. /eko afkscreen test shows it without going AFK.

## 1.42.8

### Raffle
- The drum roll is louder: it is now turned down 3 dB from the original instead of 9 dB.

## 1.42.7

### Recruit Scanner
- Whisper selected is clearer when more than 10 are selected. The question says how many go out in this batch ("Whisper 10 of the 12 selected players? The other 2 stay selected for the next batch."), and the batch's players are un-selected once it is sent, so the button then reads "Whisper selected (2)" instead of the old 12. Batches go in list order, top first.
- The question now opens beside the Whisper button instead of at the top right of the screen.

## 1.42.6

### Raffle
- The draw popup opens higher on the screen, near the top, so it stays clear of the action bars and the middle of the view.

## 1.42.5

### Raffle
- The draw popup now plays a drum roll while the tickets tumble, at a lower volume. It follows your sound effects volume and is muted by the OutlawOS sounds-off setting.

## 1.42.4

### Raffle
- The draw popup no longer shows in combat or inside an instance (dungeon, raid, battleground, arena). It still shows while flying, moving or standing around. If a draw is showing when combat starts or you zone into an instance, it closes.

## 1.42.3

### Raffle tab
- New "How the raffle works" box for everyone: how entries are earned, how the single weighted roll works, which places are open at today's entrant count, and your own entries and chance.

## 1.42.2

### Raffle
- New default prizes: 7g, 5g, 3g, then 2g x2, 1g x2, and 50s x3. A prize list an officer edited by hand is left alone.

## 1.42.1

### Raffle tab
- The officer buttons moved to their own row and are easier to read. The gold button says which place it draws and the prize ("Draw 1st place (5g)"). The others are Edit entries, Edit prizes and Announce winners. Reset winners is red and needs a second click. Hover any button for what it does.

## 1.42.0

### Raffle
- The draw popup tickets now fit the whole name, and bigger holders get bigger tickets (x8 is about 1.8x). The winning ticket lights up and flies to the center, then the name shows.

## 1.41.99

### Raffle
- New: the raffle draw plays as a popup on every screen with OutlawOS online. The tickets tumble in a drum, one is pulled out, and it shows the place, the winner, the prize, and the roll. The winner is still the game's own /roll.
- Turn it off for yourself with /eko raffledraw. /eko raffledraw test plays a sample.

## 1.41.98

### Recruit Scanner
- Anyone who left the guild or was kicked is now skipped by the Scanner for good. It used to skip them for 30 days only. The names are kept even after the audit log forgets the event, and people who left earlier are caught from the log as they come up.

## 1.41.97

### Now tab
- The "Sign up for raids" banner now shows every core. A long list wraps onto a second line instead of being cut off.

## 1.41.96

### Now tab
- New "Sign up for raids" banner across the top of the Now tab. It lists the guild's cores, shows whether you are on one or have a request sent, and has a button that opens Core Sign-ups.

## 1.41.95

### Core sign-ups
- The Core Sign-ups window now opens in front of the OutlawOS window. It used to open behind it.

## 1.41.94

### Core sign-ups
- Fix: on a narrow Core Sign-ups window the Note box covered the Ranged count (R:0/3). The role counts sit a little closer and the note box is a little narrower, so all four counts show.

## 1.41.93

### Raffle
- Fix: the raffle did not update when an officer saved verified clears. It counted only the clears the game's journal had logged, while Save verified clears (and the Clears tab paste) fed the Bounty Board's claims alone. The raffle entries and bounty points now count both. A clear that is in both is counted once.
- If a raffle list was pasted this week, saving verified clears now says the raffle is still showing that list.

## 1.41.92

### Core sign-ups
- Officers and raid leaders both receive and store sign-up requests now. Before, only officers did, so a raid leader never saw the requests for their core.
- A raid leader's roster edits, loot rule changes and new-core announcements are accepted by everyone, and a raid leader announces cores when someone logs in, as officers do.

## 1.41.91

### Core sign-ups
- Fix: a core an officer made in game never reached the members, so their Core Sign-ups window said "No cores configured yet" with nothing to sign up for. A new core is now announced to the guild, and officers announce them again when someone logs in. Only the core's name goes out, so nobody's roster is touched.
- The empty Core Sign-ups window now says who sets cores up (raid leaders, under Raids > Cores).

## 1.41.90

### Banned players
- A player on the Banned Players list no longer shows in the Scanner: not in the results (even ones found before the ban), and not in the reply inbox.
- Outlaw Messenger (needs its matching update) shows a red BANNED tag with the reason on their thread, and prints a warning when they whisper you.

## 1.41.89

### Recruitment popup
- Fix: the Post button was missing, with "Join a channel to post the recruitment message" showing, even when you were in General. The ad is saved as "General" but the game names the channel "General - Stormwind City" (your zone), so it looked unjoined. It now matches the zone name, in the popup and when posting.

## 1.41.88

### Recruitment popup
- Fix: on some clients the "OutlawOS Recruitment" popup showed only its Post and Not now buttons, with the channel line and the message blank. The two lines are now drawn above the popup's skin, and re-fonted if the first font did not take.

## 1.41.87

### My Toon
- On a wide window the right-hand cards no longer run under the scroll bar.
- The text blocks on the left sit right under the buttons, so an empty block leaves no gap before the officer list.

## 1.41.86

### Matriarch's banner
- The arrival banner, fanfare and kneel no longer show while you are inside a dungeon or a raid. Everywhere else it works as before.

## 1.41.85

### Bounty Board and Location of the Week
- Catching up at login: 25 seconds after you log in, OutlawOS asks the guild for the Bounty Board, Location of the Week, raffle list and verified clears. An officer who holds a newer copy answers within a few seconds, and you keep whichever is newest. Before, you waited for an officer to log in or push.

## 1.41.84

### Bounty Board (officers)
- New "Push to everyone" button on the Wanted tab and "Push board and spots" in Quick Tools (also /eko push). It sends the Bounty Board, Location of the Week, raffle list and verified clears to everyone with OutlawOS again, with a fresh stamp so older copies are replaced.
- Saving the board or the Location of the Week now sends at normal priority instead of the slow background queue, so members get it sooner.

## 1.41.83

### Bounty Board
- Fix: an officer in another time zone saw "No bounties posted this week yet", no Location of the Week and a different raffle. The week was matched to the exact second the poster's computer made it. It now counts as this week for any computer inside that 7-day window. Applies to the board, Location of the Week, the raffle list, verified clears and the Gazette.

## 1.41.82

### My Toon
- Cleaner layout: each section is now its own dark card under four headers (Readiness, Standing, This week, Guild). On a wide window the cards run in two columns.
- Status markers are readable words (OK, !!, NO) instead of empty boxes.
- Empty sections (no raid lockouts, no alts, no board) hide themselves. An alt on another account says "other account".
- Bounty tiles show the tier as a small tag with the dungeon name under the skull. Compact moved up next to the details row.
- Left side: the repeated "have set a spec" lines are gone, the gap is closed, and the long "no online main" lists became a count with the names one click away. Spec history says "first set" for the first entry.

## 1.41.81

### My Toon
- New right-hand column with 20 additions: talent split, spec-change banner with a one-click "Use it", spec confirm age and history, gear check (item level, missing enchants, empty sockets), consumables, raid lockouts, your rank and what comes next, a Recruit promotion checklist, guild renown with a progress bar, six Bounty Board tiles that light up when you clear them, Bounty Points and raffle entries with your odds, Location of the Week, your alts with a Whisper button, online tank/healer/damage counts with name lists, a "members who set a spec" bar, an officer "Nudge guild chat" button, and a Compact switch that folds it all into one line.
- Lower text blocks on the left now stop short of the new column.

## 1.41.80

### My Toon
- Every button on the page now uses the game's own button art, so Save no longer sits dark next to flat outlines.
- The chosen spec glows gold. Buttons are all 26 high with even 8-pixel gaps, and the rows are a little taller.

## 1.41.79

### Settings
- New "Matriarch's arrival banner" checkbox under Notices. Off stops the banner, the fanfare and the kneel when the Guild Master logs in. It was only a command before (/eko banner).

## 1.41.78

### Marketplace
- New /eko marketdebug prints what the Marketplace list looks like to the game (sizes, rows, text), to track down the black box where the posts should be.

## 1.41.77

### Raids: Cores
- Fixed the overlapping text in the core list. The second line now says "Game only" (not "Game only, not on the site") and stays on one line under the core's name.

## 1.41.76

### Title bar
- The next event's name is no longer cut off. "Weekly Bounty Board" and "Location of the Week" show in full (names over 28 characters still shorten).

## 1.41.75

### Recruiting
- New "Unclaimed recruits" tab next to Join requests, for officers and recruiters. It lists open trials nobody has claimed, with a Claim button on each, and the tab shows the count, like "Unclaimed recruits (7)".
- Officers' Claim is recorded straight away; recruiters' still goes through an online officer. Either way it credits the join to the claimer.
- Replaces the recruiter-only Claim tab.

## 1.41.74

### Recruiting
- New-zone prompt: when a recruiter or officer enters a new zone, a small popup asks "Recruit here?" with a Post to General button. One click sends the recruitment message to General (raid icon codes left out, as General shows them as text).
- Never in combat, instances, while dead or in a vehicle. At most one every 3 minutes, and not twice for the same zone in a row.
- Turn it off in Settings (New-zone recruiting prompt) or with /eko zoneprompt.

## 1.41.73

### Bounty Board: verified clears
- Name picker: typing in a name box lists matching Outlaws under it. Pick one and an alt turns into its main, since credit goes to mains. Leaving a box also swaps an alt's name for its main.
- Full party ticks itself when all 5 names are filled in (and unticks below 5). You can still change it by hand.
- Names are coloured as you type: gold for leadership (no credit), red for a name that is not in the guild.
- On the posters, leadership names in the CLAIMED line carry a * and a note that leadership gets no credit.
- Undo last edit button next to Save verified clears: takes back the last Add clear or Remove, up to 20 steps.

## 1.41.72

### Fixes
- The paste box in Verified clears (and every other text popup of the same kind) no longer spills over the window when the text is long. It now scrolls inside its box, with a scroll bar, and follows the cursor.

## 1.41.71

### Matriarch's entrance
- When the kneel ends, "Rise, Outlaws." appears in your chat window. The kneel ends when the character moves or about 5 seconds after it starts. If they are still kneeling by then, they stand. A fight starting also ends it.

## 1.41.70

### Matriarch's entrance
- The banner now rotates through seven lines ("The Gilded Feather falls quiet. The Matriarch is here.", "Raise a glass, Outlaws. The Matriarch is home." and so on). The Guild Master's client picks one and sends it with the news, so every member sees the same line. A client without this update shows the original line.

## 1.41.69

### Ledger
- In the left filter, Recruiter and Event Organizer now sit below Officer and Raid Marshal, in rank order, instead of between Guild Master and Officer.

### Matriarch's entrance
- If a member is moving when the Guild Master logs in, they kneel as soon as they stop (checked twice a second for 30 seconds). A fight, a mount, an instance, death or a vehicle in the meantime cancels it.

## 1.41.68

### Matriarch's entrance
- The kneel now comes 0.7 seconds after the banner (was 1.2) and no longer waits for you to stand still. It is still skipped in combat, on a mount, in flight, in an instance, when dead or in a vehicle.

## 1.41.67

### Matriarch's entrance
- When the Guild Master logs in, the banner now comes with a fanfare, and everyone else's character kneels. The kneel is skipped in combat, on a mount, in flight, in an instance, while moving, when dead or in a vehicle.
- Each member can turn it off: Settings > Notices > "Matriarch's entrance: sound and kneel", or /eko entrance. /eko entrance test tries it. The banner itself is unchanged and has its own switch (/eko banner).

## 1.41.66

### Ledger
- The Herald rank in the left filter is split by role: Recruiter and Event Organizer, each with its own count, and "Herald (no role)" for any Herald with neither mark. Clicking one filters the Ledger to those members. The role comes from the officer's mark, then the leaders list.

## 1.41.65

### Trials
- A Claim button on every open trial row with no sponsor, next to Promote, Extend and Decline. One click makes you the sponsor and credits the join to you.
- Fixed the Promote, Extend and Decline buttons touching each other, and the Unclaimed filter label running to its edge: the buttons are wider and spaced out.

## 1.41.64

### Recruiters
- Recruiters who are not officers get a Claim tab in Recruitment: a list of open recruits with no sponsor, each with a Claim button. Claim is all they get; Promote, Decline, Extend and the rest of the Trials panel stay with officers.
- A claim is sent to the officers' game, which checks the sender is a recruiter and records them as the sponsor, so the join is credited to them in the join log. A recruit already credited to someone is left alone.
- Officers' games share the unclaimed list automatically, so the tab fills in once an officer is online. A claim is only recorded while an officer is online.

## 1.41.63

### Trials
- The Unclaimed filter now shows only open trials (Ready to Review and In Progress). Decided, closed and left members no longer appear in it.

## 1.41.62

### Trials
- Claim and Set sponsor now credit the recruit to that player in the guild's join log, which is what the recruiter counts read, and share it with the other officers. Before, they only changed the name shown on the trial.
- A member already credited to someone is never credited twice: Claim or Set sponsor then says who has them and changes nothing. Undo last still reverts the sponsor name, not the join-log credit.

## 1.41.61

### Trials
- New Unclaimed filter next to Checklist met: shows only trials with no sponsor, so an officer can Claim them or Set sponsor. The filter buttons are a little narrower to make room.

## 1.41.60

### Inner Circle
- The leadership trials table shows Recruiter or Event Organizer in the Rank column instead of Herald. A leader whose rank doesn't match their role is still flagged with a yellow !.

## 1.41.59

### Recruitment
- Recruiting access now comes only from the Recruiter mark (or the leaders list), and covers every character linked to that player. The Herald rank no longer grants access by itself, since it is also the Event Organizer rank. Officers are unchanged.

## 1.41.58

### Ledger
- Recruiters online no longer counts the Herald rank by itself (Herald is also the Event Organizer rank). Only characters marked Recruiter count, and their linked alts.

## 1.41.57

### Ledger
- Recruiters online counts the player, not the character. A recruiter on an alt (Wizzly Crusher playing Wizzly Snipes) now counts, through the alt link to the main, and so does anyone marked Recruiter by an officer or at the Herald rank. A player with two characters online counts once.

## 1.41.56

### Recruiter mark now gives access
- Marking a member "Assign Recruiter" (right-click in the Ledger, officers only) gives them the whole Recruiting section, the scanner and the whisper tools, with or without the Herald rank. The mark was only a note on one PC before and nothing read it.
- The mark is shared between officers and sent to every member's client; only an officer's mark is accepted, so nobody can mark themselves. The Herald rank still works as before. Event Organizer is a label and grants no access.

## 1.41.55

### Fixes
- /outlawos (and /outlawsos) did nothing: the words were registered but no command answered them, so only /gos and /guildos worked. They now run every command, so /outlawos tour, /outlawos help and the rest all work.

## 1.41.54

### Toolkit moved into Inner Circle
- Toolkit is now a tab of Inner Circle (after Outlaw Desk) instead of a tab of its own. Its pages (Promotions, Inactive, Milestones, Location of the Week, Bounty history, Health) are unchanged. /outlawos open toolkit and the officer tour open it there.

## 1.41.53

### The rest of the 50-suggestion list
- Member card: an OUTLAW RECORD section (in the guild since, level then and now, dungeon clears, Bounty clears, Location of the Week finds, notoriety, ready for promotion) and an ALL CHARACTERS section listing a player's main and alts with level, class and professions.
- The Ledger: Ctrl-click rows to select several members, then Copy names, Whisper first, Add a note to all, or Clear. Column headers explain themselves on hover.
- Calendar: when the realm's clock differs from yours, the event time shows the server time beside it.
- Groups: an Again button lists the last group you formed (spots, timing, note) in one click.
- Guild bank: once a day an officer is told which needed items the bank is short of; /outlawos bank need lists them with the alert.
- Keyboard: Ctrl+Right / Ctrl+Left move between tabs, Ctrl+F jumps to the Ledger search; other keys pass through to the game.
- Settings: a search box finds a setting by its words and opens its page. Compact mode (Interface) shrinks the window to 85% and puts back your scale when turned off.
- Officer tour: /outlawos tour (or Settings > Data and support > Officer tour) walks through the officer screens, each step opens the screen. Officers are told once in chat that it exists.
- Toolkit: tooltips on the Location of the Week check buttons.

## 1.41.52

### New Toolkit tab (officers)
- Promotions: recruits who meet the checklist plus trials at their review, with Steps (rank-change walkthrough to copy), Whisper, Copy names and the wave post.
- Inactive: members off for 7/14/21/30/60/90+ days with their notes, away notes flagged or hidden, a one-click check-in whisper.
- Milestones: who hits 30 days, 3, 6 or 12 months in the guild; a daily officer reminder and a guild chat shoutout to copy.
- Location of the Week: per-entry checklist (screenshot, location, difficulty) shared between officers, winners post for Discord and a chat line, a list of prizes still to mail with Mailed buttons, and a season board (this month, last month, all time).
- Bounty history: past weeks of Bounty Board clears (runs, Outlaws, top clearer, the board's text).
- Health: a sync light with per-domain traffic, who runs an older version, and automatic snapshots of the guild's data (one a day, kept four, plus one before any restore) with a Restore button. Copying a backup text is still in Settings: an addon cannot write files.
- Empty screens explain themselves and offer the next step. Popups made with the shared style now close with Escape where the screen is meant to (export, restore, dialogs).

## 1.41.51

### Groups: the Form a group popup
- Timing is two rows with their own labels: STARTS, then STAYS LISTED FOR.
- The level line is green inside the range, amber in the few levels of slack, red outside. The activity can be changed from a list on the form. With groups already forming for it, a View them button shows those groups instead.
- Spots: the label reads STILL NEEDED and the line says what you hold ("You: Healer, 4 of 5 spots open"). Presets under the steppers: Standard, All DPS, Need healer, Need tank. A group with no healer or no tank asks "Fine for a quick run?" before you publish.
- Note: quick phrases under the box (Chill run, Voice optional, Quick run, Know the fights); the last note you used for an activity comes back next time.
- The line above Publish is the guild chat message as it will be said, and says so when chat posting is off. When the guild line is on cooldown the form says this post will only list, and for how long.
- The Invite whoever asks hint now says what it does: asking in the addon only invites roles you still need, whispering "inv" invites anyone.
- Publish says what it does ("Publish for 30m, starts now"). The close button is bigger and Escape closes the form. The two checkboxes show a check mark where the client has one.

## 1.41.50

### Groups
- Cards: the level range reads "Lv 55-60" and is green when you are inside it, amber a few levels off and red past that. "for you" now says which seat ("for you: Healer"). The first seat is the leader's, in their class colour and icon; hover any seat for who it is or which role is open. The leader's level shows after their name.
- The empty gap above "ask for a spot as" is gone: with no note from the leader the line says which seat you can fill, or the dungeon's levels. The Join button for the role you would take is marked, and roles you do not play are greyed.
- A group for you that has just appeared keeps a gold outline for 45 seconds.
- Layout: cards are cut to a sensible width and fill the row, up to six across, instead of stretching in thirds. The empty bar beside I PLAY now shows a "Search groups..." hint. A Sound: On/Off button next to it switches the group chime.
- The figures are shortcuts: "groups forming" clears every filter, "looking" jumps to the players, "for you" shows only your groups (click again for all).
- Sort button beside "Groups being formed": Best match, Soonest, Fewest missing, Newest. With an alliance, the scope button also sits on the top line.
- Small text (the "ask for a spot as" line and the time on each card) is brighter.

## 1.41.49

### Groups
- The "Groups being formed" popup shows the dungeon's level range after its name, for example "Krol'dok Stronghold (Lvl 24-32)", so you can tell at a glance whether it is one for you. It was only in the hover text before.

## 1.41.48

### Trials
- Sponsor: a trial that started on its own now names whoever invited the member, read from the guild's join log, instead of "Guild OS". When nobody is recorded it reads "Unclaimed", and an officer can click Claim (themselves) or Set sponsor (anyone) on the row. A named sponsor survives when two officers' copies of a trial merge.
- Stale trials: a new member only becomes a trial if the addon first saw them within the trial length, so a late roster read or a lost baseline no longer puts the whole guild on trial. Close stale (with a days-overdue box) closes every trial that has waited that long past its end, after showing the count. Closed is its own status and changes nobody's rank.
- The list: search by name; sort by days left, levels gained, last online, joined, activity or name; filter by Ready, In progress, Checklist met, class and level band. Column headers stay put, and the top line reads "Showing 32 of 450 trials". Rows are grouped (Ready to review, In progress, Decided/closed/left; decided is collapsed) and show 50 at a time with a Show more button.
- Columns: Level (with the gain, or "offline" / "no data" instead of blank), Last on (red after 3 days), Joined (days), Sponsor, Due (days left, or +Nd overdue), a four-mark checklist (A OutlawOS, D Discord, L levels, O online; hover for what each means; D is ticked by an officer by hand), and an Activity count (dungeon clears, Bounty Board clears, Location of the Week). A row that meets the whole checklist is shaded green.
- Buttons read Promote, Extend and Decline with hover text. Decline and Extend ask for an optional reason; every decision, with its reason, is written to the audit log (new Trial action filter). Extend gives 7 more days.
- Bulk: tick rows (or Select ready), then Promote selected, Decline selected or Nudge selected. Nudge whispers what is still missing, in one message under 255 characters.
- Undo last takes back the last action, one trial or a whole bulk or stale sweep, and the officers' copies follow. Open a row to see its comments, add one, and set the sponsor.

## 1.41.47

### Alts
- Linking a character that already has alts of its own now moves them with it. Dewey Daggers was an alt of Joanna Tresserhorn; when Joanna was linked under Leviticus Tresserhorn, Dewey stayed pointing at Joanna and was missing from Leviticus until it was linked again by hand. All three now end up under the main.
- Linking a new alt to an alt of a group puts it under that group's main instead of refusing.
- Links that were already left that way are mended when an officer logs in, and shared with the guild. The linked characters list reads through such a chain either way.

## 1.41.46

### Bank
- The repeated deposits are stopped where they start. The game's money log was read as the same line 11 to 44 times over; a read now keeps at most two equal money lines, so a bad read is no longer stored or shared with the guild, and lists from a guildmate on an older version get the same treatment. Item lines can repeat more (a member can deposit eight of one item in an hour), so they keep up to eight.
- When a read like that happens, a sample of the game's raw rows is saved, so the cause can be looked at.

## 1.41.45

### Bank
- Top contributors and the ledger no longer count the same line dozens of times. Some deposits were stored 20 to 44 times over, which put hundreds of gold on a bank that held 44. Any more than two identical lines at the same time are dropped, once on load and after each merge.

## 1.41.44

### Bank
- Top contributors has a 30 days / All time switch. All time covers every line the bank ledger still holds (it keeps the latest 2,000).
- Each contributor's totals sit under their name, so a long name no longer runs into them.

## 1.41.43

### Fixes
- Audit Log: typing in the Person or Search box, or flipping the filters a few dozen times, ended in a "stack overflow" error. The list built a fresh set of rows on every refresh and never reused them; it now keeps one set of rows and refills it.

## 1.41.42

### Leadership
- Inner Circle no longer lists leaders who have left the guild: Gigglebyte Fizzlebang and Skadi Miniheals are removed, and anyone else who leaves drops off on their own (a note under the list says how many are hidden).

## 1.41.41

### Roster
- The Avg attendance card is hidden until Dec 9 2026, when raids start.

## 1.41.40

### Roster
- The Avg activity card is hidden while the guild's average is under 60%, and comes back on its own once it passes that. The other cards spread out to fill the row meanwhile.

## 1.41.39

### Group finder
- "Ride Out" is now "Group Up": the tab, the Tavern button and its heading.

## 1.41.38

### Recruit scanner
- The 7-day "already whispered" list is now looked up fresh each time instead of kept from startup, so it is always the one that gets saved.
- Any whisper that carries the recruit template now starts the 7 days, whichever window or addon sent it. Before, only the scanner's own whisper buttons did, so a prospect pitched another way could be pitched again.

## 1.41.37

### Links
- The Links window pointed the GitHub, CurseForge and Wago lines at the original GuildOS project, so people following them got GuildOS, not OutlawOS. It now lists the app site and OutlawOS's own GitHub page, in a window sized to fit.
- The addon's own info (X-Website, CurseForge and Wago ids) no longer names the GuildOS project, so addon managers cannot swap OutlawOS for it.

## 1.41.36

### Loot table
- The loot table window had no background, so the game world showed through it. It now has the same solid background as the other popups.

## 1.41.35

### Loot table
- "Enter answer" no longer sits on top of your own MS and OS buttons. Your roll buttons moved to the item's line, top right, and the window can no longer be made narrower than the row of buttons needs.

## 1.41.34

### Companion
- The bridge folder (GuildOS) also keeps saving the data as SavedVariables\\GuildOS.lua, the file the Guild OS companion app reads. Since the rename the data was only saved as OutlawOS.lua, so the companion saw "the addon has written nothing yet" and Sync now did nothing. The data is the same, written to both files, so saving takes a little longer on /reload and logout.

## 1.41.33

### Companion
- The Guild OS companion app writes its Inbox.lua into Interface\AddOns\GuildOS, and reported "no Guild OS addon folder" once the old GuildOS addon was deleted. A small bridge folder (GuildOS, with only an Inbox.lua) now ships next to OutlawOS in the zip. Copy it into Interface\AddOns so the companion has somewhere to write. OutlawOS no longer warns about the old GuildOS folder when this bridge is the one there.

## 1.41.32

### Blank realm message
- The "game reported a blank realm name" line in red is now shown to officers only, in plain text, and says nothing needs fixing unless data looks missing. Other members no longer see it. The fallback to the guild's normal save is unchanged.

## 1.41.31

### Minimap button
- The tooltip says "OutlawOS" and the version (it said "Guild OS by Chehul").
- OutlawOS now shows up in minimap-button bags and bar addons that use Broker (ElvUI, Titan Panel, Bazooka and similar), with left-click to open and right-click for the menu.
- One time per account, a chat line says where the button is and that `/outlawos minimap` brings it back if it is hidden.

## 1.41.30

### Calendar
- An event's full description now shows, wrapped, instead of stopping after the first line with "...". The Where, Lead and other detail lines wrap the same way.

## 1.41.29

### Fixes
- Footer: "/outlawos help" no longer runs into "Blizzard". The links are measured after the font is applied.
- Calendar: the selected day's event titles line up with the left edge (they were centred), and the first event's title is no longer cut off at the top.

## 1.41.28

### Memory
- English no longer loads its 1,600-line string list, which only mapped every string to itself. Saves about 150 KB for every player. The list stays in the folder as `Locales/enUS.keys.lua` for translators.

## 1.41.27

### One command name
- Every message, help line and tip now says `/outlawos`, in all languages. `/gos` and `/guildos` still work behind the scenes, so old macros keep running.
- The top bar says "OutlawOS" when you are not in a guild (it used to say "Guild OS"), and so do the mesh and network-alert labels.
- The support probe's "saved" messages no longer show the internal data-file name.

## 1.41.26

### Now tab: Next Event card
- The card fills its space. It keeps the event's title, date and kind, and adds:
  - a large countdown (gold in the last 3 hours);
  - who hosts it, and where to meet;
  - your answer in words ("You: going · DPS", or "You have not answered yet");
  - a bar per role against the spots the event asks for (the plain counts when it names none);
  - who is going, in class colours with their role, and who is tentative;
  - the organizer's notes;
  - the next three events under "Later". Click one to open it in the calendar;
  - a coloured edge bar by the event's colour or kind.
- Along the foot, next to Going / Tentative / Absent: Discord (the invite), Copy location (when the event names one), and for officers Remind (N), which posts a short reminder in guild chat (at most once every 30 minutes per event). N is how many online members have not answered.
- Each block shows only if it fits, so a short card keeps the essentials and a tall one shows more. Events planned on the website keep their "Sign up in Discord or on the website" line.

## 1.41.25

### Top bar
- The Wind & Blade emblem sits before the OutlawOS wordmark on every style (the leather theme keeps its own larger one).
- A thin gold rule under the top bar, and the bottom bar's rule is the same gold.
- The guild line shows how many officers are online (Guild Master, Co-Guild Master, Officer, Raid Marshal). Hover it for the guild's renown, the achievements closest to earned, and the names of the officers online.
- A "next event" chip shows the next calendar event and when ("Fish Camp · 1d3h"). Click it to open the calendar on that day.
- A gold dot and a count show when something needs you (join requests, trials, RSVPs). Click it for the Now tab; hover it for the first few.
- The sync time is green when fresh, grey, then amber as it ages, and red when stale or never synced.
- A Discord button opens the copy box with the Outlaw invite.
- A bell quiets the group notices and their sound for an hour; click it again to turn them back on.
- As the window narrows, the new buttons drop out first, lowest priority first, so nothing runs under the close button.

## 1.41.24

### Bottom bar
- The window's bottom bar now matches the Outlaws: the left link is the Outlaw Discord (click it for a copy box with the invite), the help link says /outlawos help, the version reads "OutlawOS v...", and the rule, links and version are brass instead of grey-blue.

## 1.41.23

### Now tab
- The top of the Now tab says "Next event" instead of "Next raid", since it shows the next calendar event whatever it is (Fish Camp is not a raid). With nothing planned it says "No event scheduled."

## 1.41.22

### Now tab
- The Outlaw Gazette card showed only three lines and a "..." even with plenty of empty room below. It now measures the room the card really has, refits when the window is resized, and when a long line (like the list of promotions) does not fit it cuts that line where it stops fitting, so the lines after it still show.

## 1.41.21

### Alliance style
- The Alliance style now has the gold trim its description promises: window borders, dividers, pop-up borders and hover edges are antique gold on the royal blue. Before, they were blue-grey and only the title, active tab and primary buttons were gold.

## 1.41.20

### Styles
- The Parchment style is gone from the style picker, the welcome screen and /gos style. If you had it selected, OutlawOS goes back to the default style on your next reload, with no message.

## 1.41.19

### Parchment theme
- Coloured text made for dark windows (lime green, pale yellow, white, orange) is brought down to a darker shade on Parchment, so the item level column, "Now", "Solved", the Bounty Board counts and the rest read on cream. The dark themes are unchanged.
- Hover tooltips stay dark on every theme, and now use light text on Parchment (before, the lines were dark brown on a dark tooltip and could not be read).

## 1.41.18

### Parchment theme
- The pop-up windows (Welcome back, Recruitment, join requests, the calendar, settings pop-ups, search and about forty others) had a fixed near-black background, so on Parchment their dark text could not be read. They now take their colours from the theme, and look the same as before on the dark themes.
- Class colours are darkened on Parchment, so priests, rogues, hunters and mages can be read on cream.
- Level numbers and "Now" in the Ledger no longer use white and bright green on cream. They follow the theme.
- Gold text (the Bounty Board tiers, guild bank goal, About links, group notice, market prices) uses a deep amber on Parchment instead of pale yellow.

## 1.41.17

### Wanted (Gilded Feather)
- Verified clears typed in by hand have no limit now. "+ Add clear" is always there, however many clears a dungeon has.
- Saving verified clears sends them to the guild at normal speed (it used to go in the slow lane), and says so in chat with the count. Every member's Bounty Board, on the Desk and on the home page, repaints as soon as the clears arrive instead of at the next time it is opened. Officers who are offline get them when they next log in, as before.

## 1.41.16

### Groups notice
- The Ask button checks that you can actually ask. If you're in a group, leading one, too low or too high for the activity, already asked, or the group has ended, the button is greyed and says why. It re-checks every second while the notice is up.
- Click the role icon on the Ask button to ask as another open role of yours (a healer main can ask as DPS without opening the tab).
- Right-click the X for a small menu: mute that activity for a day, go quiet for 30 minutes, or put the card back in its default spot.
- A soft sound plays with a new group or a spot request. Turn it off in Settings (Groups).
- Hover the notice for the details: level range, the leader's level, open roles, how long ago it was listed, and the leader's note.
- When groups are waiting, the best fit comes up first (in your level range, one of your roles, room for more than one of you). Groups that have ended are skipped, and the waiting ones are dropped once you're in a group yourself.
- The notice remembers where you drag it, even through the slide-in.

## 1.41.15

### Groups
- The "Ask as ..." button on the group notice now carries your role's icon, so it is clear which role you are asking as. Whisper stays the quieter button.
- Several groups at once no longer stack or replace each other. The first stays up, and the card says "+2 more groups >". Click it to move to the next group; the one you leave goes to the back of the line. When a notice ends, the next one comes in.
- A request for a spot in your group, or a warning that your listing is ending, still goes first. The X on the notice, or opening the tab from it, clears the waiting ones.
- The notice is a little wider (330px) to fit the new line.

## 1.41.14

### Groups
- The "Groups being formed" notice is redesigned. Nothing is cut off any more: the leader's name (in their class colour) and the activity (in gold) sit on the first line, and the open roles show as role icons with counts on the second. Without role art you get the words instead.
- A row of pips shows how full the group is, gold for places taken. Groups bigger than ten show a count like 3/25.
- A gold bar runs down the left edge, and a thin gold bar along the bottom runs out as the notice's time does.
- The notice slides in, and fades out before it goes.

## 1.41.13

### Web tab
- The names kept off the site and the "what goes on the site" switches are now shared between officers. Change them on one officer's PC and every officer's roster follows, so another officer's publish can no longer put a hidden name back. The newest change wins, and only an officer's change is taken.

### Companion
- OutlawOS ships an empty placeholder Inbox.lua that never overwrites the real one. While the companion app still writes to the old GuildOS folder, a small GuildOS bridge addon there loads that Inbox.lua for OutlawOS.

### Alliance
- A slot request that gets no answer used to vanish silently. If nothing comes back within three minutes you now get a message saying so. An answer (yes or no) clears it.

## 1.41.12

Release that rolls up 1.41.06 to 1.41.11 (below). No other changes.

## 1.41.11

### Sync at login
- When a member logs in, the guild already answered their request with member data, trials, raid data and more. It now also answers with the leaders' shared records (the About page, bounty board, Gazette, strikes and other officer settings, sent only by someone allowed to send them), each member's check-in, the list of who has OutlawOS, and the daily activity counts. Answers stay limited to one every two minutes per client, so a busy login hour does not flood the guild channel.

## 1.41.10

### The Ledger
- A member's tooltip showed the OutlawOS version up to three times (one in red, one grey for officers, one from the check-in). It now shows one line, from the member's check-in, and only falls back to the older sources when there is no check-in. "Not installed" is said once.

## 1.41.09

### Interface styles
- Three new options in Settings, Interface style: GuildOS (the original flat dark look, without the Outlaw leather, brass emblem and western fonts), Alliance (deep royal blue with silver and gold trim) and Parchment (light cream and tan with dark brown text). Pick one, press Apply and reload. OutlawOS (leather and brass) stays the default.
- Parchment is a light theme, so some class colours (yellow, white) are hard to read on it.
- The first-run screen still offers only OutlawOS and WoW: Forever.

## 1.41.08

### Audit Log and The Office
- The filter and sort buttons on the Audit Log showed no text, so you could not tell which filter was on. They now show their names, and a filter that is switched on is marked in gold. The period button in The Office had the same blank caption and is fixed too.

## 1.41.07

### The Ledger
- "Avg activity" now reads the same for everyone. A client only knew about the days it was running (and only counted a member on the last day they were seen), so a newly installed client read far lower than an older one. Clients now share each day's login count (at login and on Check) and keep the highest, so the number catches up within a login or two.

## 1.41.06

### The Ledger
- The counter cards now wrap onto more rows when the window gets small instead of dropping off or squeezing. Every card stays visible with its text readable, the card band grows taller as needed, and the member list below moves down and shows fewer rows. At full width it is still one row.

## 1.41.05

### The Ledger
- The counter cards across the top no longer squish together when the window is resized. The cards with longer captions (Officer+ online, Recruiters online, Avg attendance, With OutlawOS) need more room before they show, and a caption or number that is still too long is cut at the card's edge instead of running into the next card.

## 1.41.04

### With OutlawOS count
- The Roster's "With OutlawOS" number no longer depends on which check-ins your game happened to be online for. Each client now shares the list of guildmates it has heard from in the last 14 days (at login and when someone presses Check), and every client merges it, so the count converges. A newly installed client fills up within a minute or two of other players being online.

## 1.41.03

### Audit Log
- Filter by action (promoted, demoted, removed, joined, left, MOTD, info), date range (24 hours, 7, 30 or 90 days), person (the one it was done to or who did it) and free text. A counter shows how many of the entries match, and Reset clears every filter.
- Sort by clicking a column heading (When, Action, Person, Done by) or with the sort button: newest, oldest, person A-Z, action A-Z, done by A-Z. Your choices stay while the window is open.

### The Office (Inner Circle, guild master / GM Alt / Co-GM only)
- A new tab that only those ranks see.
- Overview: members and who is online, joins, leaves and kicks, trials ready, members ready to promote, guild bank and this week's bounty clears.
- Recruiter tracker: joined, stayed 7 days or more, promoted to Outlaw, still in the guild, pitches sent and join percentage, credited to whoever sent the invite.
- Officer tracker: recruits, strikes issued, kicks, events run, raids led, when they were last on and their weekly goal.
- Periods: all time, this week, this month, last 7 days, last 30 days.
- Weekly goals per person (recruits and events) with progress.
- Guild settings: officer line, trial length, automatic trials. A leadership-round button posts a one-line summary to officer chat. Copy for Discord opens a window with the text ready to copy.
- Danger zone: clear the audit log, goals or pitch counts, each with a confirmation.
- Numbers only cover what this PC and the other officers' addons saw. Pitches are counted for whispers sent from this PC.

## 1.41.02 (since 1.40.01 and 1.41.00)

### Web tab
- A second column on the Web tab (under the first on a narrow window).
- Publish tools: why the game and the site counts differ, a preview of who joined, left or changed rank since the last write, the companion's last word with a stale warning (officers also get a chat line at login), a copy-site-link box, a schedule that offers to publish every 1, 2, 4, 12 or 24 hours (ask, or auto when you are solo and out of combat), a history of the last writes, and a "Published" line after the reload.
- Choose what this client sends: loot history, raid nights and attendance, journal, join requests, points and loot lists. Names can be kept off the roster this client sends.
- Raid tools: load an upcoming raid from the guild calendar, see the class mix, what the raid lacks (tank, healer, buff classes), who is online and in your group, invite the maybes and standby after the confirmed raiders, post the roster to guild chat, save plans and load them again, and a raid-day checklist.
- Every button on the tab shows a hover hint, and a greyed-out one says what turns it on.

### Chat
- Rank symbols in guild and officer chat always show, even if the chat icons and tags are off. The "Rank symbol" option is gone.

## 1.41.00 (since 1.40.01)

### Renamed to OutlawOS
- The addon folder is now OutlawOS, with OutlawOS.toc, and the game's addon list, key bindings, buttons and messages say OutlawOS.
- Update steps: close the game, delete Interface\AddOns\GuildOS, put the new OutlawOS folder in Interface\AddOns, and copy WTF\Account\<your account>\SavedVariables\GuildOS.lua to OutlawOS.lua in the same folder so your settings and guild data come across. Do this before you log in.
- The game saves an addon's data under the addon's folder name, which is why the copy is needed. Nothing else about your data changed.
- If the old GuildOS folder is still there next to OutlawOS, a red line in chat says so at login.
- Under the hood the addon, its saved data name and the guild sync keep their old internal names, so members still on 1.40 keep syncing with the guild.

## 1.40.01 (since 1.40.00)

### Eastern Kingdoms Outlaws
- Groups: the group line and the LFG line name the dungeon's level range, for example "Krol'dok Stronghold levels 40-45".
- Recruit scanner: the found count turns red when nothing matches.

## 1.40.00 (since 1.39.27)

### Eastern Kingdoms Outlaws
- Login: when the Guild Master logs in, every OutlawOS screen online shows "The Matriarch has arrived." Only the Guild Master's login sends it.

## 1.39.27 (since 1.39.26)

### Eastern Kingdoms Outlaws
- Inner Circle: the Ranks tab is removed. Promote and demote stay on the roster and in Ready for Outlaw.

## 1.39.26 (since 1.39.25)

### Eastern Kingdoms Outlaws
- Version bump only. No code changes since 1.39.25.

## 1.39.25 (since 1.39.24)

### Eastern Kingdoms Outlaws
- Announcements: a post shows in a box on everyone's screen for about six seconds, with a Close button. Post it from the Outlaw Desk.
- Quick Tools: a tab on the Inner Circle for officers and Raid Leaders. Location of the Week, Bounty Hunter, Bounty Board, raffle, Gazette and announcement buttons, grouped by category.

## 1.39.24 (since 1.39.23)

### Eastern Kingdoms Outlaws
- Announcements: a Post button on a movable box at the top of the Ledger. Each new post shows for about six seconds, then fades. Anyone except the EKO recruiters can post.

## 1.39.23 (since 1.39.22)

### Eastern Kingdoms Outlaws
- The My Char tab is now My Toon.
- My Toon: each character re-sends its own main and offspec on the answer to a sync request, so people who log in later catch up.

## 1.39.22 (since 1.39.21)

### Eastern Kingdoms Outlaws
- Settings: a sync button, shown only to the owner, that has every client refresh who is online and send its member data. Each client answers at a random moment within 45 seconds, and a second press within a minute is ignored.

## 1.39.21 (since 1.39.20)

### Eastern Kingdoms Outlaws
- Alt links: a stale officer copy can't remove a link here, and an unlink sticks. Each link keeps the time it last changed; the newer change wins. Officers on the new version send the times; older clients still get the plain list.
- Link alt: when you view an alt, the button adds the new alt to that alt's main. It used to do nothing, because an alt cannot take alts.

## 1.39.20 (since 1.39.19)

### Eastern Kingdoms Outlaws
- Alliance: the Apply screen says who may apply. A guild master or Co-Guild Master of any guild other than the Outlaws can apply for their guild; everyone else sees why, greyed out.

## 1.39.19 (since 1.39.18)

### Eastern Kingdoms Outlaws
- Join requests: the form shows the guild's fit (nights, pace, language, looking for, loot) and asks three short questions: when you play, main or alt, and what you want from a guild. A review shows what the officers will see before you send.
- Join requests: Withdraw takes a request back. Ask again sends it once more, at most once every five minutes, the same gap as the automatic repeat.
- Join requests: an officer can decline with a reason and a date to ask again. The player sees both, and the decline menu lists the reasons.
- Join requests: an answer that came while you were away is shown once at login.
- Join requests: officers see how long each request has waited, and a gold line when one expires within three days.

## 1.39.18 (since 1.39.17)

### Eastern Kingdoms Outlaws
- Guildless start: a Guild Master line sits above the recruiters and officers, with an Online status. Your own line shows when you qualify.

## 1.39.17 (since 1.39.16)

### Eastern Kingdoms Outlaws
- Recruit scanner: the candidate list no longer fails with "stack overflow" after many clicks. Rows are reused instead of rebuilt.

## 1.39.16 (since 1.39.15)

### Eastern Kingdoms Outlaws
- Guildless start: an Online now section lists the Outlaws' recruiters and officers who are online, each with Whisper.
- Recruiters and officers send a short online ping on the realm bus every few minutes, and guildless characters hear it.
- Settings: an owner preview of the guildless screen. Nothing is saved or sent.

## 1.39.15 (since 1.39.14)

### Eastern Kingdoms Outlaws
- Guildless start: the choices are Apply to the Outlaws (a join request) and Apply to Alliance. The guild search is gone from that screen.

## 1.39.14 (since 1.39.13)

### Eastern Kingdoms Outlaws
- Alliance applications: their own Applications tab under Alliance, for ambassadors. Join requests no longer list them.

## 1.39.13 (since 1.39.12)

### Eastern Kingdoms Outlaws
- Join requests: the card list draws again. 1.39.12 left it empty.

## 1.39.12 (since 1.39.11)

### Eastern Kingdoms Outlaws
- Join requests: each request is a card. Alliance applications are gold and labelled, so they stand apart from join requests.

## 1.39.11 (since 1.39.10)

### Eastern Kingdoms Outlaws
- Marketplace: a post that cannot be drawn shows its error on its own line, instead of a blank bar.

## 1.39.10 (since 1.39.9)

### Eastern Kingdoms Outlaws
- Join requests: a Remove button on every row, separate from Decline. Remove takes the request off every officer's list, open or closed, and the player is not told. Decline still answers the player.
- Join requests: Remove is shared over the guild channel, so the other officers' lists match.

## 1.39.9 (since 1.39.8)

### Eastern Kingdoms Outlaws
- Looking for a group: a card per player, grouped by activity. A gold outline marks players who fit your group.

## 1.39.8 (since 1.39.7)

### Eastern Kingdoms Outlaws
- Recruiting tab: changes you save (message, interval, Discord, channels, on or off) stay after a relog.

## 1.39.7 (since 1.39.6)

### Eastern Kingdoms Outlaws
- Roster tooltip: shows the OutlawOS version a member last checked in with, or that OutlawOS is not installed.

## 1.39.6 (since 1.39.5)

### Eastern Kingdoms Outlaws
- Wanted page: a verified clears section for each bounty board. Officers type up to five names per clear, tick full party, and save. The paste box stays.

## 1.39.5 (since 1.39.4)

### Eastern Kingdoms Outlaws
- Bounty Board: a "Set verified clears" button beside "Set bounties" for officers.

## 1.39.4 (since 1.39.3)

### Eastern Kingdoms Outlaws
- Verified clears: a paste whose tab characters were lost (rows with spaces) is read too, so Wanted posters update.

## 1.39.3 (since 1.39.2)

### Eastern Kingdoms Outlaws
- Wanted posters: a "Verified clears" button on the Wanted header lets officers paste this week's clears from the Bounty Board sheet's Clears tab. A clear with three or more Outlaws marks its poster and counts for its claims, even when no OutlawOS client logged it. Bounty points and raffle entries are unchanged.

## 1.39.2 (since 1.39.1)

### Roster
- The rank list scrolls instead of overlapping the class filters in a short window.

## 1.39.1 (since 1.39.0)

### Guild Hub
- About the Outlaws: text no longer overlaps when the window is resized.

## 1.39.0 (since 1.38.0)

### Alliance
- Events tab: ambassadors post shared events with the calendar editor, and allied guilds request slots. Approvals and cancels are for ambassadors only.

## 1.38.0 (since 1.37.14)

Addon title is now "OutlawOS" in the addon list.

### Eastern Kingdoms Outlaws
- Ledger anniversaries: the panel lists the last 7 days by milestone (2, 3 and 4 weeks, then months) and a "Coming up" list for the next 14 days.
- Bounty Board clears are counted from this week's dungeon clears logged by members with OutlawOS. The Bounty Board status and your bounty points on the Dashboard use the same count.
- Raffle entries are counted from this week's clears, one per clear. Officers can still paste a list to override the count for that week.

### Guild chat
- Timestamps on the name line, a line-length cap, a 2-minute split for a speaker's run, and day dividers.
- Text size setting, a gold wash on your own lines, and a roster tooltip on the class icon.
- 240-byte counter, focus kept after Send, and Up/Down to recall sent lines.
- A "To <channel>" line and inline lock state.
- Click, right-click or Ctrl-click a name to whisper, filter to a player, or invite. Right-click a card to copy.
- Latest button, unread counts on channel tabs, a new-lines line, and a search box.
- Gold mention highlights and an alerts switch per channel.

### Marketplace
- Posting: the item field takes about a third of the form. The price reads back as you type and warns when it isn't a price.
- Mine turns amber five posts before the cap and red at it. Refusals show under the form.
- The item stays in the form after posting. The price of your own post can be changed in place.
- Each tab has its own empty state. Filters and searches with no results offer Clear search or Show all.
- Tab labels show live counts. Old posts are dimmed and tagged. Duplicate items are one row with a count.
- Prices sit in their own column. Quantities show as x3. Sub-tab, filter and sort are remembered across reloads.
- Popup button is "Mute this item". The Muted filter shows a count.
- Fix: the quantity box shows 1 when the tab opens, so it no longer looks empty.

### Polls
- Bars behind options, a leading tag once closed, closed and closes-on status, and author class colour.
- Posted date, rules between polls, and a question counter. Who-voted tooltips.
- Results stay hidden until close. Auto-close after 3, 7 or 14 days. Reopen, and delete with confirm.
- Confirm before closing. Post to guild chat or bulletin, with confirm.
- Open/Closed/All filter, summary line, and a six-option warning.

### Bulletin
- Each notice has a rule above it. The newest unpinned notice is tagged Latest.
- Officers can pin, edit, and post notices that expire after a week or a month. They can send a notice to guild chat after confirmation.
- Delete asks for confirmation. A search box filters by text or author.
- Officers see the count against the 20-notice cap. "Updated" shows when the board last changed.
- Empty boards say what to do, for officers and members.

### Achievements
- Nearest: cards are only as tall as needed. Percentage beside the count. A sort button puts the closest to done first.
- Earned: rows grouped under month headings. A search box. Newest tier shows who earned it, with a "New" mark for 7 days.
- Long groups show four parts then "+N more". Sections fold when their title is clicked.
- Header hint line, "Synced" shows the site's upload time, and "Last earned" names the newest achievement.
- Fix: a long name in the who-column no longer wraps onto a second line.

### Raids
- Sessions and Raiders have search boxes. Raiders columns sort by name, role, gear, ilvl and spec.
- Cores ask for confirmation before delete. Readiness counts are coloured by status.
- Diagnostics are behind a Show/Hide toggle. Raid Tools shows an "Updated HH:MM" stamp.

### Guild rules
- Wide windows split into two columns. Sections fold with Hide/Show. A jump row scrolls to a section.
- Attendance penalties sit on one line under one Save. Reset attendance to defaults.
- Ticking an officer rank asks for confirmation. Each rank shows how many members hold it.
- Calendar and officer changes are stamped with who changed them on this client.
- Readiness item level is checked from 1 to 1000. Copy rules and Paste rules move the rules as one line of text.

### Chat and alerts
- Live preview of an annotated guild line and a sample mention line.
- Mentions split into "who sets an alert off" and "what happens".
- Watch-word chips are sorted with hit counts. Add your linked alts. Copy and paste watch-words as text.
- Three-letter watch-words warn but are still added.
- Temporary mute (30 minutes or 1 hour) and Unmute. Test alert button. Repeat-alert cooldown of 5 s, 30 s or 2 min.

### Interface
- Two columns: appearance on the left, in-game options and reset on the right.
- Language picker: English, Portuguese, Spanish, German, French, Russian, Korean, Chinese (Simplified and Traditional), and Italian. Applies after a reload.
- Option to hide the footer. Guild bank options grey out unless a guild bank is open.
- Reset interface settings, behind a confirm dialog. The language is kept.
- Fix: the page scrolls correctly after a jump (for example, to Readiness).

### Roster and leaders
- Right-click menu: Assign Recruiter and Assign Event Organizer. These record the role only; rank changes stay in the native guild panel.
- Leader panel shows each leader's CurseForge version, with NOT INSTALLED or UPDATE OutlawOS when out of date.
- Auto-invite removed: the recruiting whisper handling, /gos autoinvite, its settings and help text. Groups/LFG whisper invites are kept.
- Chat tweaks are on by default, with a one-time switch-on for existing installs.
