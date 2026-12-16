----------------------------------------------------------------------
-- OutlawOS - Keepsakes Collection: keepsakes earned from guild events (1.51.66)
--
-- A keepsake is earned two ways:
--   auto     worked out from what the guild already records: an opened Winter Veil globe, a wrapped globe, a raffle
--            win, a Bounty Hunter crown, a Location of the Week find, the founding, a first dungeon clear, a
--            graduated mentee, a promotion out of Recruit and 30 days in the guild. Nothing is sent for these:
--            every client reads the same records, so a member's collection is the same on every screen.
--   awarded  an officer gives one by hand (watch parties, feasts, contests), in the shared record "keepsakes":
--            { [name lower] = { [id] = { at, by, note } } }. It syncs like the other shared records.
-- A whole alt family shares one collection (the main and every linked alt).
--
-- Links: shift-click a keepsake to put "[Keepsake: Name]" in chat. Plain text, so it is safe to send; any OutlawOS
-- that shows the line turns it into a coloured link that shows the keepsake when clicked.
-- Showcase: up to three keepsakes pinned per character (right-click a keepsake), kept in this guild's saved data.
----------------------------------------------------------------------
local K = {}
GuildOS.Keepsakes = K

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local DAY = 86400

K.RARITY = {
    common    = { 1.00, 1.00, 1.00, "ffffff", "Common" },
    uncommon  = { 0.12, 1.00, 0.00, "1eff00", "Uncommon" },
    rare      = { 0.00, 0.44, 0.87, "0070dd", "Rare" },
    epic      = { 0.64, 0.21, 0.93, "a335ee", "Epic" },
    legendary = { 1.00, 0.50, 0.00, "ff8000", "Legendary" },
}
-- The picture for a keepsake: most are our own art in Media, the Shop ones use a game icon (c.tex).
function K.IconTex(c, fallback) return c and (c.tex or (c.icon and (MEDIA .. c.icon))) or (MEDIA .. (fallback or "ks_base")) end
K.MAX_PINS = 10  -- Showcase pedestals: 5 on the first shelf, 5 more on a bought second shelf (older clients show the first five)
K.ROW_PINS = 5
K.RARITY_ORDER = { common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }
K.CATS = { { "all", "All" }, { "general", "General" }, { "seasonal", "Seasonal" }, { "contests", "Contests" }, { "raffle", "Raffle" }, { "milestones", "Milestones" }, { "secrets", "Secrets" }, { "shop", "Shop" } }

-- The catalog. `src` is the short label under the name; `how` shows on a locked one.
K.CATALOG = {
    { id = "globe", name = "Winter Veil Snow Globe", cat = "seasonal", rarity = "epic", icon = "ks_globe", src = "Winter Veil",
      flavor = "A tiny Outlaws tavern, forever snowed in.", how = "Open your globe at the Winter Veil Secret Santa (Dec 25)." },
    { id = "gift", name = "Secret Santa Gift Ribbon", cat = "seasonal", rarity = "uncommon", icon = "ks_gift", src = "Winter Veil",
      flavor = "Tied with care for someone else's Winter Veil.", how = "Wrap a snow globe for your Secret Santa match." },
    -- Winter Veil, more (Modules/WinterVeil.lua and UI/WinterVeilPanel.lua). Icons borrowed from other festivals until art is made.
    { id = "wvmitten", name = "Snowball Champion's Mitten", cat = "seasonal", rarity = "uncommon", icon = "ks_cloak", src = "Winter Veil",
      flavor = "Wet, frozen and very proud.", how = "Throw 25 snowballs at guildmates during Winter Veil (/snowball)." },
    { id = "wvshield", name = "Snow Fort Shield", cat = "seasonal", rarity = "uncommon", icon = "ks_badge", src = "Winter Veil",
      flavor = "Dented by fifteen very good throws.", how = "Get hit by 15 snowballs during Winter Veil." },
    { id = "wvgreat", name = "Greatfather Winter's Mitten", cat = "seasonal", rarity = "epic", icon = "ks_laurel", src = "Winter Veil",
      flavor = "The whole guild threw. The mittens remember.", how = "Throw a snowball while the guild reaches 500 snowballs thrown." },
    { id = "wvcard", name = "Thank-You Card", cat = "seasonal", rarity = "uncommon", icon = "ks_nyscroll", src = "Winter Veil",
      flavor = "Signed with a smudge of cocoa.", how = "Send a thank-you to your Secret Santa." },
    { id = "wvpenned", name = "Perfectly Penned Note", cat = "seasonal", rarity = "rare", icon = "ks_quill", src = "Winter Veil",
      flavor = "Forty letters or more, and not one wasted.", how = "Wrap a globe with a note of 40 or more characters." },
    { id = "wvearly", name = "Early Elf Bell", cat = "seasonal", rarity = "uncommon", icon = "ks_mslantern", src = "Winter Veil",
      flavor = "Rang before the workshop opened.", how = "Wrap your globe within 3 days of the draw." },
    { id = "wvlate", name = "Last-Minute Elf Cap", cat = "seasonal", rarity = "uncommon", icon = "ks_flameshard", src = "Winter Veil",
      flavor = "Wrapped with minutes to spare. Barely.", how = "Wrap your globe on the final day of wrapping." },
    { id = "wvbell", name = "Tinsel's Jingle Bell", cat = "seasonal", rarity = "rare", icon = "ks_ramshoe", src = "Winter Veil",
      flavor = "Tinsel gave you one, in case someone falls behind.", how = "Volunteer to give one more globe if someone falls behind." },
    { id = "wvcoal", name = "Chimney Keeper's Lump of Coal", cat = "seasonal", rarity = "rare", icon = "ks_firecracker", src = "Winter Veil",
      flavor = "Kept the fire lit. Mostly kept it clean.", how = "Wrap your globe and help the Chimney reach 100%." },
    { id = "wvshelf", name = "Globe Collector's Shelf", cat = "seasonal", rarity = "epic", icon = "ks_case", src = "Winter Veil",
      flavor = "Three globes, three Winter Veils, one very full shelf.", how = "Have 3 opened globes in your Collection across years." },
    { id = "wvfrost", name = "Legendary Frostfire Globe", cat = "seasonal", rarity = "legendary", icon = "ks_globe", src = "Winter Veil",
      flavor = "The snow inside glows. Nobody can explain it.", how = "Open a Legendary snow globe." },
    { id = "coin", name = "Raffle Winner's Coin", cat = "raffle", rarity = "rare", icon = "ks_coin", src = "Raffle",
      flavor = "Struck with the Outlaws' feather. Lucky, and it knows it.", how = "Win a place in the Sunday raffle." },
    { id = "crown", name = "Bounty Hunter of the Month Crown", cat = "contests", rarity = "legendary", icon = "ks_crown", src = "Bounty",
      flavor = "Heavy is the head that clears the board.", how = "Be crowned Bounty Hunter of the Month." },
    { id = "spyglass", name = "Location of the Week Explorer's Spyglass", cat = "contests", rarity = "rare", icon = "ks_spyglass", src = "Exploration",
      flavor = "For the eyes that found what the riddle hid.", how = "Find a Location of the Week spot." },
    { id = "ticket", give = true, name = "Game Awards Watch Party Ticket", cat = "seasonal", rarity = "rare", icon = "ks_ticket", src = "Event",
      flavor = "Admit one Outlaw. Snacks not included.", how = "Join a guild watch party. An officer hands these out." },
    { id = "lantern", give = true, name = "Hallow's End Lantern", cat = "seasonal", rarity = "rare", icon = "ks_lantern", src = "Hallow's End",
      flavor = "Still flickers when nobody is looking.", how = "Join the guild's Hallow's End event. An officer hands these out." },
    { id = "badge", name = "Founding Outlaw Badge", cat = "general", rarity = "legendary", icon = "ks_badge", src = "Guild",
      flavor = "There at the start, when the feather was first raised.", how = "Be one of the guild's founders." },
    { id = "banner", name = "First Dungeon Clear Banner", cat = "milestones", rarity = "uncommon", icon = "ks_banner", src = "Dungeon",
      flavor = "The first of many. Probably.", how = "Clear a dungeon with OutlawOS running." },
    { id = "laurel", name = "Mentor's Laurel", cat = "milestones", rarity = "epic", icon = "ks_laurel", src = "Mentorship",
      flavor = "For teaching an Outlaw the road.", how = "Graduate a mentee as their Mentor." },
    { id = "cloak", name = "Rookie's Cloak", cat = "milestones", rarity = "uncommon", icon = "ks_cloak", src = "New Blood",
      flavor = "Worn the day the trial ended and the Outlaw began.", how = "Finish your trial and be promoted out of Recruit." },
    { id = "mug", give = true, name = "Guild Feast Mug", cat = "seasonal", rarity = "uncommon", icon = "ks_mug", src = "Feast",
      flavor = "Never quite empty. Never quite clean.", how = "Come to a guild feast. An officer hands these out." },
    { id = "seal", name = "The Outlaw Code Seal", cat = "milestones", rarity = "rare", icon = "ks_seal", src = "Lore",
      flavor = "Pressed in red wax: free by choice, bound by bond.", how = "Spend 30 days in the guild." },    -- 1.52.11: twenty more. `give = true` means an officer hands it out by hand (OutlawOS can't see the event).
    { id = "cornucopia", name = "Pilgrim's Bounty Cornucopia", cat = "seasonal", rarity = "uncommon", icon = "ks_cornucopia", src = "Pilgrim's Bounty", give = true,
      flavor = "Overflowing, as a guild table should be.", how = "Come to the guild's Pilgrim's Bounty feast. An officer hands these out." },
    { id = "firecracker", name = "Lunar Festival Firecracker", cat = "seasonal", rarity = "uncommon", icon = "ks_firecracker", src = "Lunar Festival", give = true,
      flavor = "Lit for the elders. Stand back.", how = "Finish all four Lunar New Year goals (Feb 6 to 20), or join the guild's Lunar Festival night." },
    -- Lunar New Year 2027 (Modules/LunarNewYear.lua)
    { id = "hongbao", name = "Red Envelope", cat = "seasonal", rarity = "uncommon", icon = "ks_hongbao", src = "Lunar New Year",
      flavor = "Lucky coins inside. Luckier friends outside.", how = "Send a red envelope to a guildmate during Lunar New Year." },
    { id = "skylantern", name = "Sky Lantern", cat = "seasonal", rarity = "rare", icon = "ks_skylantern", src = "Lunar New Year",
      flavor = "It carried one wish up with all the others.", how = "Write a lantern wish during Lunar New Year." },
    { id = "passport", name = "Elder's Passport", cat = "seasonal", rarity = "rare", icon = "ks_passport", src = "Lunar New Year",
      flavor = "Eight elders, eight stamps, a lot of walking.", how = "Speak to 8 Lunar Festival elders during Lunar New Year." },
    { id = "jadeseal", name = "Jade Elder Seal", cat = "seasonal", rarity = "epic", icon = "ks_jadeseal", src = "Lunar New Year",
      flavor = "The elders only hand this to the truly well-traveled.", how = "Speak to 20 Lunar Festival elders during Lunar New Year." },
    { id = "prosperity", name = "Prosperity Coin", cat = "seasonal", rarity = "rare", icon = "ks_prosperity", src = "Lunar New Year",
      flavor = "The guild filled the pot. You helped.", how = "Send a red envelope, and help the Lucky Coin pot reach 1,000 coins." },
    { id = "goldgoat", name = "Golden Goat", cat = "seasonal", rarity = "epic", icon = "ks_goldgoat", src = "Lunar New Year",
      flavor = "Stubborn, lucky, and always climbing.", how = "Draw your zodiac fortune on 7 days of Lunar New Year." },
    { id = "locket", name = "Love Is in the Air Locket", cat = "seasonal", rarity = "rare", icon = "ks_locket", src = "Love Is in the Air", give = true,
      flavor = "One rose petal, kept all year.", how = "Send a Secret Admirer valentine (Feb 1 to 13), or join the guild's Love Is in the Air event." },
    -- Outlaws' New Year 2027 (Modules/NewYear.lua)
    { id = "nytoast", name = "Midnight Toast", cat = "seasonal", rarity = "uncommon", icon = "ks_nytoast", src = "Outlaws' New Year",
      flavor = "Raised high as the year turned over.", how = "Raise a toast at one of the four midnights on New Year's Eve." },
    { id = "nyscroll", name = "Resolution Scroll", cat = "seasonal", rarity = "uncommon", icon = "ks_nyscroll", src = "Outlaws' New Year",
      flavor = "Signed, sealed, and pinned to the tavern wall.", how = "Write a New Year's resolution (Dec 27 to Jan 3)." },
    { id = "nymedal", name = "Year of the Outlaw Medallion", cat = "seasonal", rarity = "epic", icon = "ks_nymedal", src = "Outlaws' New Year",
      flavor = "Eight days, eight deeds, one very shiny medal.", how = "Finish all 8 Outlaws' New Year daily challenges (Dec 27 to Jan 3)." },
    { id = "nyfirst", name = "First Toast of 2027", cat = "seasonal", rarity = "legendary", icon = "ks_nyfirst", src = "Outlaws' New Year",
      flavor = "The first glass raised in the new year. Bragging rights included.", how = "Be the first Outlaw to toast after Eastern midnight on New Year's Eve." },
    { id = "nyword", name = "Kept My Word", cat = "seasonal", rarity = "rare", icon = "ks_nyword", src = "Outlaws' New Year", give = true,
      flavor = "A promise made in December, kept.", how = "Reach your New Year's resolution. An officer hands these out." },
    -- Outlaws' Egg Hunt 2027 (Modules/EggHunt.lua)
    { id = "eggpainted", name = "Painted Egg", cat = "seasonal", rarity = "uncommon", icon = "ks_eggpainted", src = "Outlaws' Egg Hunt",
      flavor = "Painted by hand, given with a grin.", how = "Give a painted egg to a guildmate during the Egg Hunt (Mar 20 to 29)." },
    { id = "egggolden", name = "Golden Egg", cat = "seasonal", rarity = "rare", icon = "ks_egggolden", src = "Outlaws' Egg Hunt",
      flavor = "Found where the riddle said it would be. Mostly.", how = "Find a golden egg from an Egg Hunt riddle." },
    { id = "eggbloom", name = "Spring Bloom", cat = "seasonal", rarity = "rare", icon = "ks_eggbloom", src = "Outlaws' Egg Hunt",
      flavor = "Seven days of water and a little patience.", how = "Water your Spring Garden plant on 7 days of the Egg Hunt." },
    { id = "eggears", name = "Bunny Ears Night", cat = "seasonal", rarity = "rare", icon = "ks_eggears", src = "Outlaws' Egg Hunt", give = true,
      flavor = "Ears up for the guild photo.", how = "Be in the Bunny Ears Night guild photo on Easter Sunday. An officer hands these out." },
    { id = "eggbasket", name = "Egg Hunter's Basket", cat = "seasonal", rarity = "epic", icon = "ks_eggbasket", src = "Outlaws' Egg Hunt",
      flavor = "Heavier than it looks, and it looks heavy.", how = "Find 7 of the 10 Egg Hunt golden eggs." },
    { id = "egghare", name = "Golden Hare", cat = "seasonal", rarity = "legendary", icon = "ks_egghare", src = "Outlaws' Egg Hunt",
      flavor = "Ten riddles, ten eggs, one very fast rabbit.", how = "Find all 10 Egg Hunt golden eggs." },
    -- Outlaws' Children's Week 2027 (Modules/ChildrensWeek.lua)
    { id = "cwdrawing", name = "Orphan's Drawing", cat = "seasonal", rarity = "uncommon", icon = "ks_cwdrawing", src = "Children's Week",
      flavor = "Signed in crayon. Framed forever.", how = "Grant a Children's Week wish (May 3 to 10)." },
    { id = "cwsoldier", name = "Toy Soldier", cat = "seasonal", rarity = "uncommon", icon = "ks_cwsoldier", src = "Children's Week",
      flavor = "Stands guard over the toy chest.", how = "Give a toy to a guildmate during Children's Week." },
    { id = "cwkite", name = "Paper Kite", cat = "seasonal", rarity = "rare", icon = "ks_cwkite", src = "Children's Week",
      flavor = "It flew higher than the story said it would.", how = "Read every chapter of the Children's Week story." },
    { id = "cwbracelet", name = "Friendship Bracelet", cat = "seasonal", rarity = "rare", icon = "ks_cwbracelet", src = "Children's Week",
      flavor = "Woven by a Recruit, a little crooked, never coming off.", how = "Log 3 mentor runs with Recruits during Children's Week." },
    { id = "cwstar", name = "Wishing Star", cat = "seasonal", rarity = "epic", icon = "ks_cwstar", src = "Children's Week",
      flavor = "Six wishes granted, and it still has a twinkle left.", how = "Grant 6 of the 8 Children's Week wishes." },
    { id = "cwpages", name = "Pip's Lost Pages", cat = "seasonal", rarity = "epic", icon = "ks_cwpages", src = "Children's Week",
      flavor = "Eight pages, a little muddy, all back where they belong.", how = "Find all 8 of Pip's lost pages during Children's Week." },
    { id = "cwauthor", name = "Golden Storybook", cat = "seasonal", rarity = "epic", icon = "ks_cwauthor", src = "Children's Week",
      flavor = "Read aloud at Story Night. The orphans asked for it twice.", how = "Win the Children's Week Story Contest." },
    { id = "cwstorybook", name = "Bedtime Storybook", cat = "seasonal", rarity = "rare", icon = "ks_cwstorybook", src = "Children's Week", give = true,
      flavor = "Dog-eared at the good parts.", how = "Come to the guild's Children's Week Story Night. An officer hands these out." },
    { id = "cwhero", name = "Hero to the Little Ones", cat = "seasonal", rarity = "legendary", icon = "ks_cwhero", src = "Children's Week",
      flavor = "Every wish, every toy, every lesson. They'll remember you.", how = "Grant all 8 wishes, give 3 toys and log 3 mentor runs in Children's Week." },
    -- Outlaws' Midsummer Fire Festival 2027 (Modules/Midsummer.lua)
    { id = "msflowercrown", name = "Flower Crown", cat = "seasonal", rarity = "rare", icon = "ks_msflowercrown", src = "Midsummer", give = true,
      flavor = "Woven at the bonfire, a little singed at the edges.", how = "Come to the guild's Midsummer Bonfire Night. An officer hands these out." },
    { id = "mstorch", name = "Juggler's Torch", cat = "seasonal", rarity = "uncommon", icon = "ks_mstorch", src = "Midsummer",
      flavor = "Only dropped it twice. Well, three times.", how = "Do the Torch Tossing daily on 3 days of the Midsummer Fire Festival." },
    { id = "mslantern", name = "Ember Lantern", cat = "seasonal", rarity = "rare", icon = "ks_mslantern", src = "Midsummer",
      flavor = "Lit from three friends' flames.", how = "Share the flame with 3 guildmates during the Midsummer Fire Festival." },
    { id = "msbadge", name = "Fire Keeper's Badge", cat = "seasonal", rarity = "epic", icon = "ks_msbadge", src = "Midsummer",
      flavor = "Smells faintly of smoke and adventure.", how = "Light 8 bonfires on the Midsummer Bonfire Tour." },
    { id = "msheart", name = "Heart of the Flame", cat = "seasonal", rarity = "legendary", icon = "ks_msheart", src = "Midsummer",
      flavor = "Twelve fires, one heart, still burning.", how = "Light all 12 bonfires on the Midsummer Bonfire Tour." },
    { id = "flameshard", name = "Midsummer Flame Shard", cat = "seasonal", rarity = "uncommon", icon = "ks_flameshard", src = "Midsummer", give = true,
      flavor = "Still warm from the bonfire.", how = "Light a bonfire on the Midsummer Bonfire Tour, or join the guild's Midsummer bonfire night." },
    { id = "ramshoe", name = "Brewfest Ram Horseshoe", cat = "seasonal", rarity = "epic", icon = "ks_ramshoe", src = "Brewfest", give = true,
      flavor = "Won on a ram, lost on the way home.", how = "Join three Brewfest events in one season. An officer hands these out." },
    { id = "goldspyglass", name = "Golden Spyglass", cat = "contests", rarity = "legendary", icon = "ks_goldspyglass", src = "Exploration",
      flavor = "Three finds, and the riddles stopped hiding.", how = "Find three Location of the Week spots." },
    { id = "fishtrophy", name = "Fishing Derby Trophy Fish", cat = "contests", rarity = "epic", icon = "ks_fishtrophy", src = "Fishing Derby", give = true,
      flavor = "It was this big. The trophy says so.", how = "Land the biggest catch in a guild fishing contest. An officer hands these out." },
    { id = "sash", name = "Transmog Runway Sash", cat = "contests", rarity = "rare", icon = "ks_sash", src = "Transmog", give = true,
      flavor = "Dressed to the nines, and it shows.", how = "Win or place in a guild transmog contest. An officer hands these out." },
    { id = "quill", name = "Trivia Quill", cat = "contests", rarity = "uncommon", icon = "ks_quill", src = "Trivia", give = true,
      flavor = "Answered before the question finished.", how = "Win a guild trivia night. An officer hands these out." },
    { id = "monocle", name = "Movie Critic's Monocle", cat = "contests", rarity = "uncommon", icon = "ks_monocle", src = "Movie Night",
      flavor = "Seen it all, rated it all.", how = "Rate five Movie Night films in the 1 to 5 polls." },
    -- Movie Night attendance: the "did you watch it with us" poll after each film (option 1, at least half)
    { id = "mnpop", name = "Opening Night Popcorn", cat = "milestones", rarity = "common", icon = "ks_mnpop", src = "Movie Night",
      flavor = "Buttered, salted, and mostly on the floor.", how = "Watch a Movie Night film with the guild (say so in the poll after it)." },
    { id = "mnreel", name = "Front Row Film Reel", cat = "milestones", rarity = "uncommon", icon = "ks_mnreel", src = "Movie Night",
      flavor = "Five nights, same seat.", how = "Watch 5 Movie Night films with the guild." },
    { id = "mngold", name = "Golden Film Reel", cat = "milestones", rarity = "rare", icon = "ks_mngold", src = "Movie Night",
      flavor = "Ten films in, and still asking for the sequel.", how = "Watch 10 Movie Night films with the guild." },
    { id = "mnstar", name = "Silver Screen Star", cat = "milestones", rarity = "epic", icon = "ks_mnstar", src = "Movie Night",
      flavor = "Twenty nights. The usher knows your name.", how = "Watch 20 Movie Night films with the guild." },
    { id = "horseshoe", name = "Lucky Horseshoe", cat = "raffle", rarity = "uncommon", icon = "ks_horseshoe", src = "Raffle",
      flavor = "Hung the right way up, for once.", how = "Be in the weekly raffle five times." },
    { id = "dice", name = "Gambler's Dice", cat = "raffle", rarity = "rare", icon = "ks_dice", src = "Raffle",
      flavor = "They never roll the same twice.", how = "Be in the weekly raffle fifteen times." },
    { id = "stub", name = "Golden Ticket Stub", cat = "raffle", rarity = "legendary", icon = "ks_stub", src = "Raffle",
      flavor = "Twice the luck, twice the bragging.", how = "Win the weekly raffle twice." },
    { id = "purse", name = "Generous Purse", cat = "raffle", rarity = "epic", icon = "ks_purse", src = "Raffle", give = true,
      flavor = "Lighter now, and all the richer for it.", how = "Give a prize to the raffle. An officer hands these out." },
    { id = "clover", name = "Near Miss Clover", cat = "raffle", rarity = "uncommon", icon = "ks_clover", src = "Raffle",
      flavor = "One leaf short of a win. Next week, maybe.", how = "Be in ten raffles without winning one." },
    { id = "medal", name = "Veteran's Medal", cat = "general", rarity = "epic", icon = "ks_medal", src = "Guild",
      flavor = "Ninety days of the Outlaws' road.", how = "Spend 90 days in the guild." },
    { id = "yearbanner", name = "Outlaw for a Year Banner", cat = "general", rarity = "legendary", icon = "ks_yearbanner", src = "Guild",
      flavor = "A whole year under the feather.", how = "Spend a year in the guild." },
    { id = "ann100", name = "Hundred Days Laurel", cat = "general", rarity = "rare", icon = "ks_laurel", src = "Guild",
      flavor = "A hundred sunrises over Outlaw country.", how = "Spend 100 days in the guild." },
    { id = "ann180", name = "Half-Year Sash", cat = "general", rarity = "epic", icon = "ks_sash", src = "Guild",
      flavor = "Half a year of mischief, and still welcome.", how = "Spend 180 days in the guild." },
    { id = "ann2y", name = "Two Years Crown", cat = "general", rarity = "legendary", icon = "ks_crown", src = "Guild",
      flavor = "Two winters, two summers, one stubborn Outlaw.", how = "Spend two years in the guild." },
    { id = "compass", name = "Mentee's Compass", cat = "milestones", rarity = "rare", icon = "ks_compass", src = "Mentorship",
      flavor = "Pointed true until you could find your own way.", how = "Finish a mentorship as the mentee." },
    { id = "map", name = "Dungeon Crawler's Map", cat = "milestones", rarity = "rare", icon = "ks_map", src = "Dungeon",
      flavor = "Every corridor marked, most of them twice.", how = "Clear ten dungeons with OutlawOS running." },
    { id = "pin", name = "Raid Core Pin", cat = "milestones", rarity = "epic", icon = "ks_pin", src = "Raids", give = true,
      flavor = "Worn over the heart, on the first kill.", how = "Take a first boss kill with a raid core. An officer hands these out." },
}
-- Which festival a seasonal keepsake belongs to (several share a label or spell it two ways), and the year's order for sorting.
K.FESTS = { "Winter Veil", "Outlaws' New Year", "Love Is in the Air", "Lunar New Year", "Outlaws' Egg Hunt", "Children's Week",
    "Midsummer", "Brewfest", "Hallow's End", "Pilgrim's Bounty", "Guild events", "Secrets" }
local FEST_OF = { ["Lunar Festival"] = "Lunar New Year", Event = "Guild events", Feast = "Guild events", Secret = "Secrets" }
function K.festOf(c) return FEST_OF[c.src] or c.src end
K.FEST_RANK = {}
for i, n in ipairs(K.FESTS) do K.FEST_RANK[n] = i end
K.BY_ID, K.BY_NAME = {}, {}
for i, c in ipairs(K.CATALOG) do c.order = i; K.BY_ID[c.id] = c; K.BY_NAME[c.name:lower()] = c end

----------------------------------------------------------------------
-- Names and families
----------------------------------------------------------------------
local function short(n) return type(n) == "string" and (n:match("^([^-]+)") or n) or nil end
local function low(n) local s = short(n); return s and s:lower() or nil end
local function me() return short(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player")) end
local function E() return GuildOS.EKO end
local function now() return (GetServerTime and GetServerTime()) or time() end
K.short, K.me = short, me

-- { main, keys = { full keys }, shorts = { [lower] = true } } for a character's whole alt family.
function K:Family(name)
    name = short(name) or me()
    local fam = { keys = {}, shorts = {} }
    local okK, key = pcall(GuildOS.GetPlayerKey, GuildOS, name)
    local keys = { okK and key or name }
    local okL, list = pcall(GuildOS.GetLinkedChars, GuildOS, okK and key or name)
    if okL and type(list) == "table" then keys = list end
    for _, k in ipairs(keys) do fam.keys[#fam.keys + 1] = k; fam.shorts[low(k)] = true end
    fam.shorts[name:lower()] = true
    local e = E()
    local okM, main = false, nil
    if e and e.MainOf then okM, main = pcall(e.MainOf, e, name) end
    fam.main = (okM and type(main) == "string" and main ~= "") and main or short(keys[1]) or name
    fam.shorts[fam.main:lower()] = true
    return fam
end

----------------------------------------------------------------------
-- What a family has earned: { [id] = { at, from, note, rarity, label, how } }
----------------------------------------------------------------------
local function take(out, id, at, extra)
    local cur = out[id]
    if cur and cur.at and at and cur.at <= at then return end
    if cur and not at then return end
    local rec = extra or {}
    rec.at = at
    out[id] = rec
end

local AUTO = {}
AUTO[#AUTO + 1] = function(fam, out)   -- Winter Veil: an opened globe, and a wrapped one
    local WV = GuildOS.WinterVeil
    if not WV or not WV.Store then return end
    local okS, s = pcall(WV.Store, WV)
    if not okS or type(s) ~= "table" then return end
    for k in pairs(fam.shorts) do
        local o = s.opens and s.opens[k]
        if o then
            local okR, g = pcall(WV.Received, WV, k)
            g = okR and g or {}
            local rar = (g.rarity == "common" and "rare") or g.rarity or "epic"
            take(out, "globe", tonumber(o.at), { from = g.from, note = g.note, rarity = rar, label = "Winter Veil Snow Globe (" .. tostring(WV.YEAR) .. ")" })
        end
        local w = s.wraps and s.wraps[k]
        if w and (tonumber(w.at) or 0) <= (WV.WRAP_UNTIL or math.huge) then take(out, "gift", tonumber(w.at)) end
    end
    -- the rest of Winter Veil: snowballs, thanks, wrapping habits, the Chimney, the Collection
    do
        local stamps = s.kept
        if not stamps then stamps = {}; s.kept = stamps end
        local function got(k, id, at)
            local key = k .. "|" .. id
            local when = tonumber(at) or stamps[key]
            if not when then when = now(); stamps[key] = when end
            take(out, id, when)
        end
        for k in pairs(fam.shorts) do
            local st = s.snowers and s.snowers[k]
            local thrown, hit = st and tonumber(st.t) or 0, st and tonumber(st.h) or 0
            if thrown >= 25 then got(k, "wvmitten") end
            if hit >= 15 then got(k, "wvshield") end
            if thrown >= 1 and (tonumber(s.snow) or 0) >= 500 then got(k, "wvgreat") end
            local th = s.thanks and s.thanks[k]
            if th then got(k, "wvcard", th.at) end
            local w = s.wraps and s.wraps[k]
            local wrapped = w and (tonumber(w.at) or 0) <= (WV.WRAP_UNTIL or math.huge)
            if wrapped then
                local drawAt = s.draw and tonumber(s.draw.at)
                if drawAt and w.at <= drawAt + 3 * DAY then got(k, "wvearly", w.at) end
                if w.at >= (WV.WRAP_UNTIL or 0) - DAY then got(k, "wvlate", w.at) end
                local okC, ch = pcall(WV.Chimney, WV)
                if okC and ch and ch.full and now() >= (WV.WRAP_UNTIL or math.huge) then got(k, "wvcoal", WV.WRAP_UNTIL) end
            end
            local ent = s.entrants and s.entrants[k]
            if ent and ent.v then got(k, "wvbell", ent.at) end
            local o = s.opens and s.opens[k]
            if o then
                local okR, g = pcall(WV.Received, WV, k)
                if okR and g and g.rarity == "legendary" then got(k, "wvfrost", o.at) end
            end
        end
        -- only this character can read the note it wrapped
        if fam.shorts[(me() or ""):lower()] then
            local okW, mw = pcall(WV.MyWrap, WV)
            if okW and mw and (tonumber(mw.at) or 0) <= (WV.WRAP_UNTIL or math.huge) then
                local n = select(2, tostring(mw.note or ""):gsub("[^\128-\191]", ""))
                if n >= (WV.CAPRICE or 40) then got((me() or ""):lower(), "wvpenned", mw.at) end
            end
        end
    end
    -- this account's own opened globes (any year), when the event's year has moved on
    if fam.shorts[(me() or ""):lower()] and WV.Collection then
        local okC, col = pcall(WV.Collection, WV)
        if okC and type(col) == "table" and #col >= 3 then take(out, "wvshelf", tonumber(col[1] and col[1].at)) end
        for _, c in ipairs(okC and col or {}) do
            if type(c) == "table" and c.char and fam.shorts[low(c.char)] then
                take(out, "globe", tonumber(c.at), { from = c.from, note = c.note, rarity = (c.rarity == "common" and "rare") or c.rarity or "epic",
                    label = "Winter Veil Snow Globe (" .. tostring(c.year or "") .. ")" })
            end
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- Lunar New Year: envelopes, a wish, the passport, fortunes, and all four
    local LN = GuildOS.LunarNewYear
    if not LN or not LN.Goals then return end
    for k in pairs(fam.shorts) do
        local okG, g = pcall(LN.Goals, LN, k)
        if okG and type(g) == "table" then
            if g.env then take(out, "hongbao", g.env) end
            if g.wish then take(out, "skylantern", g.wish) end
            if g.e8 then take(out, "passport", g.e8) end
            if g.e20 then take(out, "jadeseal", g.e20) end
            if g.f7 then take(out, "goldgoat", g.f7) end
            local okP, pa = pcall(LN.ProsperityAt, LN, k)
            if okP and pa then take(out, "prosperity", pa) end
            if g.all then take(out, "firecracker", g.all, { label = "Lunar Festival Firecracker (" .. tostring(LN.YEAR) .. ")" }) end
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- Love Is in the Air: a valentine sent
    local LV = GuildOS.LoveIsInTheAir
    if not LV or not LV.FirstSent then return end
    for k in pairs(fam.shorts) do
        local okF, at = pcall(LV.FirstSent, LV, k)
        if okF and at then take(out, "locket", at, { label = "Love Is in the Air Locket (" .. tostring(LV.YEAR) .. ")" }) end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- Outlaws' New Year: a toast, a resolution, all 8 days, the first toast
    local NY = GuildOS.NewYear
    if not NY or not NY.DaysDone then return end
    local s = NY:Store()
    local firstK, firstAt = NY:FirstToaster()
    for k in pairs(fam.shorts) do
        local first
        for _, at in pairs(s.toasts[k] or {}) do if not first or at < first then first = at end end
        if first then take(out, "nytoast", first, { label = "Midnight Toast (" .. tostring(NY.YEAR) .. ")" }) end
        if s.res[k] then take(out, "nyscroll", s.res[k].at, { note = s.res[k].t }) end
        local okD, days = pcall(NY.DaysDone, NY, k)
        if okD and type(days) == "table" then
            local n, last = 0, 0
            for _, at in pairs(days) do n = n + 1; if at > last then last = at end end
            if n >= NY.DAYS then take(out, "nymedal", last) end
        end
        if firstK == k then take(out, "nyfirst", firstAt) end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- Outlaws' Egg Hunt: an egg given, golden eggs found, the garden in bloom
    local EH = GuildOS.EggHunt
    if not EH or not EH.FindAt then return end
    for k in pairs(fam.shorts) do
        local sent = EH:FirstSent(k)
        if sent then take(out, "eggpainted", sent, { label = "Painted Egg (" .. tostring(EH.YEAR) .. ")" }) end
        local f1 = EH:FindAt(k, 1)
        if f1 then take(out, "egggolden", f1) end
        local f7 = EH:FindAt(k, 7)
        if f7 then take(out, "eggbasket", f7) end
        local f10 = EH:FindAt(k, EH.DAYS)
        if f10 then take(out, "egghare", f10) end
        local b = EH:BloomAt(k)
        if b then take(out, "eggbloom", b) end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- Children's Week and Midsummer (FestKit)
    local CW, MS = GuildOS.ChildrensWeek, GuildOS.Midsummer
    for k in pairs(fam.shorts) do
        if CW and CW.FindAt then
            local a = CW:FindAt(k, 1); if a then take(out, "cwdrawing", a) end
            a = CW:FirstGift("toy", k); if a then take(out, "cwsoldier", a) end
            a = CW:TickAt("story", k, #CW.STORY); if a then take(out, "cwkite", a) end
            a = CW:GiftAt("mentor", k, 3); if a then take(out, "cwbracelet", a) end
            a = CW:FindAt(k, 6); if a then take(out, "cwstar", a) end
            a = CW:Hero(k); if a then take(out, "cwhero", a) end
            if CW.hunts and CW.hunts.page then a = CW:FindAt(k, CW.hunts.page.n, "page"); if a then take(out, "cwpages", a) end end
            if CW.ContestWinner and CW:ContestWinner() == k then take(out, "cwauthor", CW.VOTE_UNTIL) end
        end
        if MS and MS.FindAt then
            local a = MS:FindAt(k, 1); if a then take(out, "flameshard", a) end
            a = MS:TickAt("toss", k, 3); if a then take(out, "mstorch", a) end
            a = MS:GiftAt("flame", k, 3); if a then take(out, "mslantern", a) end
            a = MS:FindAt(k, 8); if a then take(out, "msbadge", a) end
            a = MS:FindAt(k, MS.spots.n); if a then take(out, "msheart", a) end
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- raffle wins
    local e = E(); local db = e and e.DB and e:DB()
    local w = db and db.raffleWins
    if type(w) ~= "table" then return end
    for n, weeks in pairs(w) do
        if fam.shorts[low(n)] and type(weeks) == "table" then
            local first
            for wk in pairs(weeks) do local t = tonumber(wk); if t and t > 1e9 and (not first or t < first) then first = t end end
            take(out, "coin", first)
            if not out.coin then out.coin = {} end
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- Bounty Hunter of the Month
    local e = E(); if not (e and e.Hunter) then return end
    local okH, h = pcall(e.Hunter, e)
    if not okH or type(h) ~= "table" then return end
    local list = {}
    for _, r in ipairs(h.history or {}) do list[#list + 1] = r end
    if h.name then list[#list + 1] = { name = h.name, month = h.month } end
    for _, r in ipairs(list) do
        if type(r) == "table" and r.name and fam.shorts[low(r.name)] then
            local y, m = tostring(r.month or ""):match("^(%d+)%-(%d+)")
            local at = y and time({ year = tonumber(y), month = tonumber(m), day = 1, hour = 12 }) or nil
            take(out, "crown", at)
            if not out.crown then out.crown = {} end
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- Location of the Week
    local e = E(); if not (e and e.LotwFinds) then return end
    for n in pairs(fam.shorts) do
        local proper = (GuildOS.Mentorship and GuildOS.Mentorship.FullName and GuildOS.Mentorship:FullName(n)) or n
        local ok, c = pcall(e.LotwFinds, e, proper)
        if ok and (tonumber(c) or 0) > 0 then if not out.spyglass then out.spyglass = {} end end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- the founding
    local F = GuildOS.Founding
    if not (F and F.Founders) then return end
    local ok, fs = pcall(F.Founders, F)
    if not ok or type(fs) ~= "table" then return end
    -- Earned the day the member joined, never before the founding. The Guild Master raised the feather, so theirs
    -- is the founding day. A first sighting is only "seen by": the guild log's join date is better when it has one.
    local f = F.Get and F:Get()
    local founded = f and tonumber(f.foundedAt)
    local E = GuildOS.EKO
    for k, v in pairs(fs) do
        local sk = low(k)
        if fam.shorts[sk] then
            local at = type(v) == "table" and tonumber(v.joinedAt) or nil
            if E and E.JoinedAt then
                local okJ, t = pcall(E.JoinedAt, E, tostring(k):match("^([^-]+)") or tostring(k))
                t = okJ and tonumber(t)
                if t and t > 0 and (not at or t < at) then at = t end
            end
            -- the founding day is a UTC day: noon of it reads as that same date in every guildmate's time zone
            if founded and (type(v) == "table" and v.gm or (at and at < founded + 12 * 3600)) then at = founded + 12 * 3600 end
            take(out, "badge", at)
            if not out.badge then out.badge = {} end
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- a first dungeon clear, from the journal
    local j = GuildOS.db and GuildOS.db.journal
    for _, e in pairs((j and j.entries) or {}) do
        if type(e) == "table" and e.type == "dungeon.clear" and fam.shorts[low(e.subjectKey)] then
            local d = type(e.data) == "table" and e.data or {}
            take(out, "banner", tonumber(e.at), { note = d.dungeonName and ("First clear: " .. d.dungeonName) or nil })
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- a graduated mentee
    local M = GuildOS.Mentorship
    local d = M and M.DB and M:DB()
    for _, p in pairs((d and d.pairs) or {}) do
        if type(p) == "table" and p.st == "graduated" and p.mentor and fam.shorts[low(p.mentor)] then
            take(out, "laurel", tonumber(p.endedAt), { note = p.mentee and ("Graduated " .. short(p.mentee)) or nil })
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- out of Recruit
    local ev = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    for _, e in pairs(ev or {}) do
        if type(e) == "table" and e.action == "promote" and fam.shorts[low(e.target)] then
            local dt = tostring(e.detail or "")
            if dt ~= "" and not dt:find("Recruit") and not dt:find("Alter Ego") then take(out, "cloak", tonumber(e.timestamp)) end
        end
    end
    if not out.cloak then
        local e = E(); local roster = e and e.Roster and e:Roster()
        local m = roster and roster[fam.main]
        if m and m.rank and m.rank ~= "" and not tostring(m.rank):find("Recruit") then out.cloak = {} end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- 30 days, 90 days and a year in the guild
    local joined
    if fam.shorts[(me() or ""):lower()] and GuildOS.MyEarliestJoin then
        local ok, t = pcall(GuildOS.MyEarliestJoin, GuildOS); joined = ok and t or nil
    end
    local e = E()
    if not joined and e and e.JoinedAt then local ok, t = pcall(e.JoinedAt, e, fam.main); joined = ok and t or nil end
    if not joined then return end
    for _, r in ipairs({ { "seal", 30 }, { "medal", 90 }, { "ann100", 100 }, { "ann180", 180 }, { "yearbanner", 365 }, { "ann2y", 730 } }) do
        if now() - joined >= r[2] * DAY then take(out, r[1], joined + r[2] * DAY) end
    end
end

-- Raffle weeks: the weeks a member was in the raffle (written down from this week's tickets as they are seen, and
-- every week they won), and the weeks they won. Sorted oldest first.
local RW_EPOCH = 1793750400
local function rwIdx(ts) return math.floor(((tonumber(ts) or 0) - RW_EPOCH) / 604800) end
local function raffleWeeks(fam)
    local e = E(); local db = e and e.DB and e:DB()
    local entered, won = {}, {}
    if not db then return {}, {} end
    -- this client's own notes, and the shared record the officers keep (the same on every screen)
    for n, weeks in pairs(db.raffleEntered or {}) do
        if fam.shorts[low(n)] and type(weeks) == "table" then for wk in pairs(weeks) do local t = tonumber(wk); if t and t > 1e9 then entered[rwIdx(t)] = true end end end
    end
    for n, weeks in pairs(db.raffleWins or {}) do
        if fam.shorts[low(n)] and type(weeks) == "table" then
            for wk in pairs(weeks) do local t = tonumber(wk); if t and t > 1e9 then won[rwIdx(t)] = true; entered[rwIdx(t)] = true end end
        end
    end
    local sh = e and e.RaffleWeeksData and e:RaffleWeeksData() or {}
    for part, into in pairs({ e = entered, x = won }) do
        for n, str in pairs(type(sh[part]) == "table" and sh[part] or {}) do
            if fam.shorts[low(n)] then
                for k in tostring(str):gmatch("%-?%d+") do into[tonumber(k)] = true; entered[tonumber(k)] = true end
            end
        end
    end
    local function sorted(t)
        local l = {}
        for idx in pairs(t) do l[#l + 1] = RW_EPOCH + idx * 604800 end
        table.sort(l)
        return l
    end
    return sorted(entered), sorted(won)
end
AUTO[#AUTO + 1] = function(fam, out)   -- how many raffles: in them five, in them fifteen, two wins, ten without a win
    local entered, won = raffleWeeks(fam)
    local function at(list, n) local t = tonumber(list[n]); return t and t > 1e9 and t or nil end
    if #entered >= 5 then take(out, "horseshoe", at(entered, 5)); if not out.horseshoe then out.horseshoe = {} end end
    if #entered >= 15 then take(out, "dice", at(entered, 15)); if not out.dice then out.dice = {} end end
    if #won >= 2 then take(out, "stub", at(won, 2)); if not out.stub then out.stub = {} end end
    if #entered >= 10 and #won == 0 then take(out, "clover", at(entered, 10)); if not out.clover then out.clover = {} end end
end
AUTO[#AUTO + 1] = function(fam, out)   -- three Locations of the Week found
    local e = E(); if not (e and e.LotwFinds) then return end
    local best = 0
    for n in pairs(fam.shorts) do
        local proper = (GuildOS.Mentorship and GuildOS.Mentorship.FullName and GuildOS.Mentorship:FullName(n)) or n
        local ok, c = pcall(e.LotwFinds, e, proper)
        if ok and (tonumber(c) or 0) > best then best = tonumber(c) end
    end
    if best >= 3 then out.goldspyglass = {} end
end
AUTO[#AUTO + 1] = function(fam, out)   -- finished a mentorship as the mentee
    local M = GuildOS.Mentorship
    local d = M and M.DB and M:DB()
    for _, p in pairs((d and d.pairs) or {}) do
        if type(p) == "table" and p.st == "graduated" and p.mentee and fam.shorts[low(p.mentee)] then
            take(out, "compass", tonumber(p.endedAt), { note = p.mentor and ("Mentor: " .. short(p.mentor)) or nil })
        end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- ten dungeon clears from the journal
    local j = GuildOS.db and GuildOS.db.journal
    local times = {}
    for _, e in pairs((j and j.entries) or {}) do
        if type(e) == "table" and e.type == "dungeon.clear" and fam.shorts[low(e.subjectKey)] then times[#times + 1] = tonumber(e.at) or 0 end
    end
    if #times >= 10 then
        table.sort(times)
        take(out, "map", times[10] > 0 and times[10] or nil)
        if not out.map then out.map = {} end
    end
end
AUTO[#AUTO + 1] = function(fam, out)   -- five Movie Night films rated (the rating polls, kept as they are seen)
    local e = E()
    local MN, P = e and e.Movie, GuildOS.Polls
    local db = e and e.DB and e:DB()
    if not (MN and MN.Get and P and P.GetList and db) then return end
    db.keepsakeRated = db.keepsakeRated or {}
    local list = P:GetList() or {}
    for _, h in ipairs(MN.Get().history or {}) do
        local p = h.rate and list[h.rate]
        if p and type(p.votes) == "table" then
            for key in pairs(p.votes) do
                local n = low(key)
                if n then db.keepsakeRated[n] = db.keepsakeRated[n] or {}; db.keepsakeRated[n][h.rate] = tonumber(h.at) or true end
            end
        end
    end
    local seen, times = {}, {}
    for n in pairs(fam.shorts) do
        for id, at in pairs(db.keepsakeRated[n] or {}) do
            if not seen[id] then seen[id] = true; times[#times + 1] = type(at) == "number" and at or 0 end
        end
    end
    if #times >= 5 then
        table.sort(times)
        take(out, "monocle", times[5] > 0 and times[5] or nil)
        if not out.monocle then out.monocle = {} end
    end
end

AUTO[#AUTO + 1] = function(fam, out)   -- Movie Night attendance: 1, 5, 10 and 20 films (the "seen" polls, kept as they are seen)
    local e = E()
    local MN = e and e.Movie
    local db = e and e.DB and e:DB()
    if not (MN and MN.Get and MN.Attended and db) then return end
    db.keepsakeSeen = db.keepsakeSeen or {}
    for _, h in ipairs(MN.Get().history or {}) do
        if h.seen then
            local _, set = MN.Attended(h)
            for n in pairs(set or {}) do
                db.keepsakeSeen[n] = db.keepsakeSeen[n] or {}
                db.keepsakeSeen[n][h.seen] = db.keepsakeSeen[n][h.seen] or tonumber(h.at) or true
            end
        end
    end
    local seen, times = {}, {}
    for n in pairs(fam.shorts) do
        for id, at in pairs(db.keepsakeSeen[n] or {}) do
            if not seen[id] then seen[id] = true; times[#times + 1] = type(at) == "number" and at or 0 end
        end
    end
    table.sort(times)
    for _, tier in ipairs({ { 1, "mnpop" }, { 5, "mnreel" }, { 10, "mngold" }, { 20, "mnstar" } }) do
        if #times >= tier[1] then
            local at = times[tier[1]]
            take(out, tier[2], at > 0 and at or nil)
            if not out[tier[2]] then out[tier[2]] = {} end
        end
    end
end

AUTO[#AUTO + 1] = function(fam, out)   -- secrets found by poking around: kept per character, and shared by each finder's own client
    local e = E()
    local db = e and e.DB and e:DB()
    local eggs = db and db.eggs
    if type(eggs) ~= "table" then return end
    for n in pairs(fam.shorts) do
        local t = eggs[n]
        if type(t) == "table" then
            for id, at in pairs(t) do
                if K.BY_ID[id] and K.BY_ID[id].egg and type(at) == "number" then take(out, id, at > 0 and at or nil) end
            end
        end
    end
end

-- Extra catalog entries and derivations that ship packed (see Core/Hush.lua).
K.take, K.low = take, low
function K:Extend(list, auto)
    for _, c in ipairs(list or {}) do
        c.order = #K.CATALOG + 1
        K.CATALOG[#K.CATALOG + 1] = c
        K.BY_ID[c.id] = c
        if c.name ~= "???" then K.BY_NAME[c.name:lower()] = c end
    end
    if auto then AUTO[#AUTO + 1] = auto end
    if K.Forget then K:Forget() end
end

-- Earn a secret keepsake (once per character). Returns true the first time.
function K:EggEarn(id)
    local c = K.BY_ID[id]
    local e = E()
    local db = e and e.DB and e:DB()
    local who = me() and me():lower()
    if not (c and c.egg and db and who) then return false end
    if self:Owned(who)[id] then return false end
    db.eggs = type(db.eggs) == "table" and db.eggs or {}
    db.eggs[who] = type(db.eggs[who]) == "table" and db.eggs[who] or {}
    if db.eggs[who][id] then return false end
    db.eggs[who][id] = now()
    self:Forget()
    local S = GuildOS.SyncService
    if S then pcall(S.Publish, S, "keepsake", "egg", { id = id, at = db.eggs[who][id] }, { priority = "NORMAL" }) end
    GuildOS:Print("You found a secret keepsake: [Keepsake: " .. c.name .. "]! See My Toon > Keepsakes Collection in OutlawOS.")
    local KU = GuildOS.KeepsakeUnlock
    if KU then pcall(KU.Mark, KU, id); pcall(KU.Show, KU, id) end
    return true
end
-- Say which secrets I have (a few seconds after login, and to anyone who asks)
function K:PublishEggs()
    local e = E()
    local db = e and e.DB and e:DB()
    local mine = db and type(db.eggs) == "table" and me() and db.eggs[me():lower()]
    local S = GuildOS.SyncService
    if not (S and type(mine) == "table" and next(mine)) then return end
    local list = {}
    for id, at in pairs(mine) do if K.BY_ID[id] and K.BY_ID[id].egg then list[id] = at end end
    pcall(S.Publish, S, "keepsake", "eggs", { list = list }, { priority = "BULK" })
end

function K:Awards()
    local e = E()
    local rec = e and e.GetShared and e:GetShared("keepsakes")
    return type(rec) == "table" and rec or {}
end

local memo, memoAt = {}, 0
function K:Owned(name)
    name = short(name) or me()
    local t = GetTime and GetTime() or 0
    if t - memoAt > 3 then memo, memoAt = {}, t end
    if memo[name:lower()] then return memo[name:lower()] end
    local fam = self:Family(name)
    local out = {}
    for _, fn in ipairs(AUTO) do pcall(fn, fam, out) end
    for n, list in pairs(self:Awards()) do
        if fam.shorts[tostring(n):lower()] and type(list) == "table" then
            for id, a in pairs(list) do
                if K.BY_ID[id] and type(a) == "table" then
                    take(out, id, tonumber(a.at), { from = a.by, note = a.note, awarded = true })
                    if not out[id] then out[id] = { from = a.by, note = a.note, awarded = true } end
                end
            end
        end
    end
    -- an Event Organizer's own awards that the officers have not written yet
    for key, ids in pairs(self:Pending()) do
        if fam.shorts[tostring(key):lower()] and type(ids) == "table" then
            for id, p in pairs(ids) do
                if K.BY_ID[id] and not out[id] and type(p) == "table" then out[id] = { from = p.by, note = p.note, awarded = true, at = tonumber(p.at) } end
            end
        end
    end
    memo[name:lower()] = out
    return out
end
function K:Forget() memo = {} end

function K:Count(name)
    local n = 0
    for id in pairs(self:Owned(name)) do if K.BY_ID[id] then n = n + 1 end end
    return n, #K.CATALOG
end

function K:Label(id, rec)
    local c = K.BY_ID[id]
    return (rec and rec.label) or (c and c.name) or id
end
function K:RarityOf(id, rec) return (rec and rec.rarity) or (K.BY_ID[id] and K.BY_ID[id].rarity) or "common" end

----------------------------------------------------------------------
-- Officers award and take back
----------------------------------------------------------------------
-- Event Organizers hand out Event Keepsakes too (the ones marked `give`), though they can't write the shared record:
-- they send it to the officers, whose clients write it. EKO.LEADERS, a role an officer assigned, or a Herald who is
-- neither a Recruiter nor a Mentor.
function K:IsOrganizer(name)
    local who = short(name)
    if not who then return false end
    for _, l in ipairs((GuildOS.EKO and GuildOS.EKO.LEADERS) or {}) do
        if type(l) == "table" and l.name == who and l.role == "Event Organizer" then return true end
    end
    local assigned = GuildOS.AssignedRole and GuildOS:AssignedRole(who)
    if assigned == "Event Organizer" then return true end
    if assigned == "Mentor" then return false end
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, rank = GetGuildRosterInfo(i)
        if full and short(full) == who then
            if type(rank) == "string" and rank:lower() == "herald" then
                return not (GuildOS.IsRecruiterPlayer and GuildOS:IsRecruiterPlayer(who))
            end
            return false
        end
    end
    return false
end
function K:MayAward() return GuildOS:IsOfficer() or self:IsOrganizer(me()) end

-- Writes an award into the shared record (an officer's client). Returns false, why.
function K:_Write(proper, id, note, by)
    local data = {}
    for k, v in pairs(self:Awards()) do
        if type(v) == "table" then local copy = {}; for a, b in pairs(v) do copy[a] = b end; data[k] = copy end
    end
    local key = proper:lower()
    data[key] = data[key] or {}
    if data[key][id] then return false, proper .. " already has that one from an officer." end
    data[key][id] = { at = now(), by = by, note = (note and note ~= "") and note or nil }
    if not E():SetShared("keepsakes", data) then return false, "Could not save." end
    self:Forget()
    return true
end

function K:Award(name, id, note)
    if not self:MayAward() then return false, "Only officers and Event Organizers can hand out keepsakes." end
    local c = K.BY_ID[id]
    if not c then return false, "Pick a keepsake." end
    local M = GuildOS.Mentorship
    local m = M and M.Member and M:Member(name)
    if not m then return false, "Not on the guild roster." end
    local proper = m.name
    note = note and strtrim(tostring(note):gsub("[|%c]", "")):sub(1, 80) or nil
    local officer = GuildOS:IsOfficer()
    -- never hand out one they already have, from any source (earned, derived, or awarded before)
    if self:Owned(proper)[id] then return false, proper .. " already has that one." end
    if not officer then
        -- An Event Organizer: an Event Keepsake only, sent to the officers to write.
        if not c.give then return false, "Event Organizers hand out the event keepsakes only; this one comes by itself." end
        GuildOS.db.keepsakePending = GuildOS.db.keepsakePending or {}
        local d = GuildOS.db.keepsakePending
        local key = proper:lower()
        d[key] = d[key] or {}
        if d[key][id] then return false, proper .. " already has that one on its way." end
        if self:Owned(proper)[id] then return false, proper .. " already has that one." end
        d[key][id] = { at = now(), by = me(), note = (note and note ~= "") and note or nil, name = proper }
        self:PublishAward(proper, id, note)
        self:Forget()
        self:WatchPending()
    else
        local ok, why = self:_Write(proper, id, note, me())
        if not ok then return false, why end
    end
    pcall(SendChatMessage, "You earned an Outlaws keepsake: [Keepsake: " .. c.name .. "]! See My Toon > Keepsakes Collection in OutlawOS.", "WHISPER", nil, proper)
    -- tell their client now so the unlock pop-up appears for them straight away
    local S = GuildOS.SyncService
    if S then S:Publish("keepsake", "gift", { name = proper, id = id }, { priority = "ALERT", now = true }) end
    return true, proper
end

function K:PublishAward(proper, id, note)
    local S = GuildOS.SyncService
    if S then S:Publish("keepsake", "award", { name = proper, id = id, note = note }, { priority = "NORMAL" }) end
end

-- An Event Organizer's awards the officers have not written yet: shown on their own screen meanwhile, sent again every
-- five minutes (an officer may be offline) for up to a week, and dropped once the shared record has them.
function K:Pending() return (GuildOS.db and GuildOS.db.keepsakePending) or {} end
function K:WatchPending()
    if self.pendWatch or not C_Timer or not C_Timer.NewTicker then return end
    self.pendWatch = C_Timer.NewTicker(300, function()
        pcall(function()
            local d = self:Pending()
            local any = false
            for key, ids in pairs(d) do
                for id, p in pairs(ids) do
                    local have = self:Awards()[key]
                    if (have and have[id]) or now() - (tonumber(p.at) or 0) > 7 * DAY then ids[id] = nil
                    else any = true; self:PublishAward(p.name or key, id, p.note) end
                end
                if next(ids) == nil then d[key] = nil end
            end
            if not any and self.pendWatch then self.pendWatch:Cancel(); self.pendWatch = nil end
        end)
    end)
end

function K:TakeBack(name, id)
    if not GuildOS:IsOfficer() then return false, "Only officers can do that." end
    local data, found = {}, false
    for k, v in pairs(self:Awards()) do
        if type(v) == "table" then
            local copy = {}
            for a, b in pairs(v) do if not (k == tostring(name):lower() and a == id) then copy[a] = b else found = true end end
            data[k] = copy
        end
    end
    if not found then return false, "That one was not handed out by an officer." end
    E():SetShared("keepsakes", data)
    self:Forget()
    return true
end

----------------------------------------------------------------------
-- Showcase pins (five per character)
----------------------------------------------------------------------
function K:Pins()
    local db = GuildOS.db
    if not db then return {} end
    db.keepsakePins = db.keepsakePins or {}
    local k = (me() or "?"):lower()
    db.keepsakePins[k] = db.keepsakePins[k] or {}
    return db.keepsakePins[k]
end
function K:TogglePin(id)
    local pins = self:Pins()
    local on = true
    for i, p in ipairs(pins) do if p == id then table.remove(pins, i); on = false break end end
    if on then
        if #pins >= K.MAX_PINS then table.remove(pins, 1) end
        pins[#pins + 1] = id
    end
    self:PublishPinsSoon()
    return on
end

-- Everyone's Showcase, as their clients sent it: { [name lower] = { pins = { id, ... }, at } }. Kept in the saved
-- data, so a member's pins stay known between sessions. Only keepsakes the member really has are ever shown.
function K:SeenPins()
    local db = GuildOS.db
    if not db then return {} end
    db.keepsakePinsOf = db.keepsakePinsOf or {}
    return db.keepsakePinsOf
end
-- A member's Showcase: { { id, rec }, ... } up to three, earned ones only. Their character's own pins first,
-- then any character of their alt family that sent pins.
function K:ShowcaseOf(name)
    name = short(name)
    if not name then return {} end
    local list
    if name:lower() == (me() or ""):lower() then list = self:Pins()
    else
        local seen = self:SeenPins()
        local rec = seen[name:lower()]
        if not rec then
            for n in pairs(self:Family(name).shorts) do if seen[n] then rec = seen[n] break end end
        end
        list = rec and rec.pins or {}
    end
    local owned, out = self:Owned(name), {}
    for _, id in ipairs(list) do
        if K.BY_ID[id] and owned[id] and #out < ((GuildOS.Marks and GuildOS.Marks.PinLimit and GuildOS.Marks:PinLimit(name)) or K.MAX_PINS) then out[#out + 1] = { id = id, rec = owned[id] } end
    end
    return out
end

local SYNC = "keepsake"
function K:PublishPins()
    local S = GuildOS.SyncService
    if not S then return end
    local pins = {}
    for _, id in ipairs(self:Pins()) do if K.BY_ID[id] then pins[#pins + 1] = id end end
    self.lastPub = GetTime and GetTime() or 0
    S:Publish(SYNC, "pins", { pins = pins }, { priority = "BULK" })
end
function K:PublishPinsSoon()
    if self.pubPending then return end
    self.pubPending = true
    C_Timer.After(3, function() self.pubPending = nil; pcall(self.PublishPins, self) end)
end
function K:OnSync(env, sender)
    local who = low(sender)
    if not who or who == (me() or ""):lower() then return end
    if env.act == "egg" or env.act == "eggs" then
        local e = E()
        local db = e and e.DB and e:DB()
        local d = env.data
        if not (db and type(d) == "table") then return end
        db.eggs = type(db.eggs) == "table" and db.eggs or {}
        db.eggs[who] = type(db.eggs[who]) == "table" and db.eggs[who] or {}
        local list = env.act == "egg" and { [d.id] = d.at } or d.list
        if type(list) ~= "table" then return end
        local lim, cnt = now() + DAY, 0
        for id, at in pairs(list) do
            cnt = cnt + 1
            if cnt > 20 then break end
            at = tonumber(at)
            if type(id) == "string" and K.BY_ID[id] and K.BY_ID[id].egg and at and at > 0 and at <= lim and not db.eggs[who][id] then
                db.eggs[who][id] = at
            end
        end
        self:Forget()
        return
    end
    if env.act == "gift" or env.act == "award" then
        -- Someone handed me a keepsake: show the unlock pop-up now instead of waiting for the next check.
        local d = env.data
        if type(d) == "table" and type(d.id) == "string" and type(d.name) == "string"
           and short(d.name) and short(d.name):lower() == (me() or ""):lower() then
            local c = K.BY_ID[d.id]
            local fromOfficer = GuildOS.IsOfficerByName and GuildOS:IsOfficerByName(sender)
            if c and (fromOfficer or (c.give and self:IsOrganizer(sender))) then
                local KU = GuildOS.KeepsakeUnlock
                if KU then KU:Announce(d.id) end
                self:Forget()
            end
        end
        if env.act == "gift" then return end
    end
    if env.act == "pull" then
        if not self.eggPubAt or (GetTime() - self.eggPubAt) > 120 then
            self.eggPubAt = GetTime()
            C_Timer.After(3 + math.random() * 20, function() pcall(self.PublishEggs, self) end)
        end
        -- answer only with something to show, and not twice in a minute
        if #self:Pins() == 0 then return end
        if (GetTime() - (self.lastPub or -999)) < 60 then return end
        C_Timer.After(2 + math.random() * 10, function()
            if (GetTime() - (self.lastPub or -999)) >= 60 then pcall(self.PublishPins, self) end
        end)
        return
    end
    if env.act == "award" then
        -- An Event Organizer's award: an officer's client writes it, after a short random wait so one officer does.
        local d = env.data
        if type(d) ~= "table" or type(d.name) ~= "string" or type(d.id) ~= "string" then return end
        if not GuildOS:IsOfficer() then return end
        local c = K.BY_ID[d.id]
        if not (c and c.give) then return end
        if GuildOS:IsOfficerByName(sender) then return end   -- officers write their own
        if not self:IsOrganizer(sender) then return end
        local note = type(d.note) == "string" and strtrim(d.note:gsub("[|%c]", "")):sub(1, 80) or nil
        C_Timer.After(1 + math.random() * 4, function()
            pcall(function()
                local M = GuildOS.Mentorship
                local m = M and M.Member and M:Member(d.name)
                if not m then return end
                local have = self:Awards()[m.name:lower()]
                if have and have[d.id] then return end
                self:_Write(m.name, d.id, note, short(sender))
            end)
        end)
        return
    end
    if env.act ~= "pins" or type(env.data) ~= "table" or type(env.data.pins) ~= "table" then return end
    local pins = {}
    for _, id in ipairs(env.data.pins) do
        if type(id) == "string" and K.BY_ID[id] and #pins < K.MAX_PINS then pins[#pins + 1] = id end
    end
    self:SeenPins()[who] = { pins = pins, at = now() }
    if K.onPins then pcall(K.onPins, who) end
end

----------------------------------------------------------------------
-- Chat links
----------------------------------------------------------------------
function K:LinkText(id, rec)
    return "[Keepsake: " .. self:Label(id, rec) .. "]"
end

-- Puts the link in the open chat box, or opens one with it.
function K:InsertLink(id, rec)
    local text = self:LinkText(id, rec)
    local inserted = false
    if ChatFrameUtil and ChatFrameUtil.InsertLink then inserted = ChatFrameUtil.InsertLink(text) and true or false
    elseif ChatEdit_InsertLink then inserted = ChatEdit_InsertLink(text) and true or false end
    if not inserted and ChatFrame_OpenChat then ChatFrame_OpenChat(text) end
    K.lastLink = { id = id, rec = rec }
    if K.onLink then pcall(K.onLink) end
end

local function idOfLabel(label)
    local c = K.BY_NAME[label:lower()]
    if c then return c.id end
    local base = label:match("^(.-)%s*%(%d+%)$")
    c = base and K.BY_NAME[base:lower()]
    return c and c.id or nil
end

local function linkify(msg, author)
    if type(msg) ~= "string" or not msg:find("[Keepsake:", 1, true) then return nil end
    local changed = false
    local out = msg:gsub("%[Keepsake: ([^%]|]+)%]", function(label)
        local id = idOfLabel(label)
        if not id then return nil end
        changed = true
        local hex = K.RARITY[K.BY_ID[id].rarity][4]
        return "|cff" .. hex .. "|Haddon:outlawos:ks:" .. id .. ":" .. (short(author) or "") .. "|h[" .. label .. "]|h|r"
    end)
    return changed and out or nil
end
K._linkify = linkify

local function filter(_, _, msg, author, ...)
    if GuildOS.Compat and GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(msg, author) then return false end
    local ok, new = pcall(linkify, msg, author)
    if ok and new then return false, new, author, ... end
    return false
end

-- A keepsake's tooltip on GameTooltip (already owned and cleared by the caller).
-- The keepsake's picture, framed in its rarity colour, beside the tooltip (gone when the tooltip clears or hides).
local function tipIcon(tt)
    local f = tt.OutlawOSKeepsakeIcon
    if not f then
        f = CreateFrame("Frame", nil, tt)
        f:SetSize(60, 60)
        f:SetPoint("TOPRIGHT", tt, "TOPLEFT", -3, 0)
        f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(0, 0, 0, 0.85)
        f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetPoint("TOPLEFT", 3, -3); f.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        f.edge = f:CreateTexture(nil, "OVERLAY"); f.edge:SetTexture(MEDIA .. "ks_frame"); f.edge:SetAllPoints()
        local function hide() f:Hide() end
        tt:HookScript("OnHide", hide)
        if tt:HasScript("OnTooltipCleared") then tt:HookScript("OnTooltipCleared", hide) end
        tt.OutlawOSKeepsakeIcon = f
    end
    return f
end

function K:FillTooltip(tt, id, rec, owner)
    local c = K.BY_ID[id]
    if not c then return end
    do
        local f = tipIcon(tt)
        local r0 = K.RARITY[self:RarityOf(id, rec)] or K.RARITY.common
        local locked = rec == nil   -- not earned (by this Outlaw, for a link from chat)
        f.icon:SetTexture(locked and (MEDIA .. "ks_lock") or K.IconTex(c))
        if locked then f.edge:SetVertexColor(0.4, 0.4, 0.4, 1) end
        if not locked then f.edge:SetVertexColor(r0[1], r0[2], r0[3], 1) end
        f:Show()
    end
    local r = K.RARITY[self:RarityOf(id, rec)] or K.RARITY.common
    tt:AddLine(self:Label(id, rec), r[1], r[2], r[3])
    tt:AddLine("Event Keepsake  \194\183  " .. r[5], 1, 1, 1)
    if c.egg and not rec then
        tt:AddLine("Locked", 0.9, 0.35, 0.3)
        tt:AddLine("A secret. Keep looking.", 0.7, 0.7, 0.7, true)
        if owner then tt:AddLine("Linked by " .. owner, 0.6, 0.8, 1) end
        return
    end
    tt:AddLine(c.flavor, 1, 0.82, 0.3, true)
    if rec then
        local bits = {}
        if rec.at then bits[#bits + 1] = "Earned: " .. date("%b %d, %Y", rec.at) end
        if rec.from then bits[#bits + 1] = "From: " .. tostring(rec.from) end
        if #bits > 0 then tt:AddLine(table.concat(bits, "  \194\183  "), 0.8, 0.8, 0.8) end
        if rec.note and rec.note ~= "" then tt:AddLine("\"" .. rec.note .. "\"", 0.9, 0.85, 0.7, true) end
        local mine = false
        if c.egg and owner and UnitName then
            local okM, mm = pcall(function() return self:Owned(UnitName("player"))[id] end)
            mine = okM and mm and true or false
        end
        if c.how and c.how ~= "" and not (c.egg and owner and not mine) then tt:AddLine("How it was earned: " .. c.how, 0.7, 0.85, 0.7, true) end
    else
        tt:AddLine("Locked", 0.9, 0.35, 0.3)
        tt:AddLine("How to earn: " .. c.how, 0.7, 0.7, 0.7, true)
    end
    if owner then tt:AddLine((rec and "Shown by " or "Linked by ") .. owner, 0.6, 0.8, 1) end
end

local lastClick, lastAt = nil, 0
local function onLinkClick(link)
    if type(link) ~= "string" then return end
    local t = GetTime and GetTime() or 0
    if link == lastClick and t - lastAt < 0.2 then return end   -- both hooks fired for one click
    lastClick, lastAt = link, t
    local id, who = link:match("^addon:outlawos:ks:([%w_]+):?(.*)$")
    if not id or not K.BY_ID[id] then return end
    if ItemRefTooltip and ItemRefTooltip:IsShown() then ItemRefTooltip:Hide() end
    local rec = (who and who ~= "") and K:Owned(who)[id] or nil
    GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
    GameTooltip:ClearLines()
    K:FillTooltip(GameTooltip, id, rec, (who and who ~= "") and who or nil)
    GameTooltip:Show()
end

function K:Initialize()
    if self._init then return end
    self._init = true
    if ChatFrame_AddMessageEventFilter then
        for _, ev in ipairs({ "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
            "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER",
            "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL" }) do
            pcall(ChatFrame_AddMessageEventFilter, ev, filter)
        end
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        pcall(EventRegistry.RegisterCallback, EventRegistry, "SetItemRef", function(_, link) onLinkClick(link) end, K)
    end
    if hooksecurefunc and SetItemRef then pcall(hooksecurefunc, "SetItemRef", function(link) onLinkClick(link) end) end
    local S = GuildOS.SyncService
    if S and S.On then
        if S.GUILD_ONLY_DOMAINS then S.GUILD_ONLY_DOMAINS[SYNC] = true end
        S:On(SYNC, function(env, sender) pcall(K.OnSync, K, env, sender) end)
        -- say what I have pinned, and ask who else has a Showcase
        C_Timer.After(25 + math.random() * 20, function()
            if #K:Pins() > 0 then pcall(K.PublishPins, K) end
            pcall(K.PublishEggs, K)
            pcall(S.Publish, S, SYNC, "pull", {}, { priority = "BULK" })
        end)
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function() pcall(K.Initialize, K) end)
