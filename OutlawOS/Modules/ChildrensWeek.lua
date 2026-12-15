----------------------------------------------------------------------
-- OutlawOS - Outlaws' Children's Week (May 3 to May 10, 2027), on FestKit (Modules/FestKit.lua)
--
--   Wish List         eight wishes, one a day: take your orphan to the spot (an officer records it with /cweek spot N).
--   Toy Drive         give up to 5 toys to guildmates (one each). Every toy fills the Guild Toy Chest (50, 100, 150).
--   Mentor a Recruit  log a run with a Recruit (up to 3, a different Recruit each time).
--   Storytime         "The Little Outlaw", one chapter a day, and the guild steers it: each chapter ends with a
--                     choice, the guild votes, and the next chapter follows the winner. Each chapter also drops one
--                     of Pip's lost pages somewhere in the world (an officer records them with /cweek page N).
--                     The Story Contest: Outlaws write a short story for the orphans (until May 7), the guild votes
--                     (May 8 to Story Night), and the winner is read aloud at Story Night (Sun May 9, 9 PM Eastern),
--                     with the last chapter. Officers hand out the Bedtime Storybook to everyone who comes.
-- Raffle 5g / 3g / 1g (a 4th place of 1g when the Toy Chest reaches 150): one entry per wish granted, one for
-- giving 3 toys, one for 3 mentor runs, one for reading every chapter, one for a contest story, one for 4 lost
-- pages, one for all 8, one for voting on 5 of the story's choices.
----------------------------------------------------------------------
local K = GuildOS.FestKit
local CW

CW = K.New({
    id = "childrensweek", domain = "childweek", dbKey = "childweek", cmd = "cweek", cmd2 = "childrensweek",
    label = "Outlaws' Children's Week", dates = "May 3 to May 10", YEAR = 2027,
    -- On the server's clock (Central summer time, 5 hours behind UTC).
    SHOW_FROM  = 1809320400,   -- Mon May 3 2027 00:00 server
    CLOSE_AT   = 1810011600,   -- Tue May 11 00:00 server (the end of Mon May 10)
    SHOW_UNTIL = 1810616400,   -- Tue May 18 00:00 server: the tab goes
    DAYS = 8,
    PRIZES = { 500, 300, 100 },
    TIERS = { 50, 100, 150 },
    spots = { n = 8, record = "cwspots", noun = "Wish", day = function(i) return i end,
        doneText = "You already granted this wish!", missText = "Not quite the spot. Your orphan looks around, puzzled." },
    gifts = {
        toy = { max = 5, noteMax = 60, designs = { "bear", "horse", "top", "ball", "boat", "doll" },
            selfText = "Keep this one for a guildmate!", fullText = "You've given all 5 toys. What a generous Outlaw!",
            dupText = function(n) return "You already gave " .. n .. " a toy." end },
        mentor = { max = 3, noteMax = 60, selfText = "Mentor someone else!", fullText = "You've logged all 3 mentor runs. Thank you!",
            dupText = function(n) return "You already logged a run with " .. n .. ". Pick another Recruit!" end,
            check = function(F, name)
                if F.demo then return true end
                local EKO = GuildOS.EKO
                local ro = EKO and EKO.Roster and EKO:Roster()
                local m = ro and ro[name]
                if m and type(m.rank) == "string" and m.rank:lower() ~= "recruit" then return false, name .. " isn't a Recruit. Mentor runs are with Recruits." end
                return true
            end },
    },
    ticks = { story = { n = 8, day = function(i) return math.min(i, 7) end, openAt = function(i) return CW:ChapterOpenAt(i) end } },
    hunts = {
        page = { n = 8, record = "cwpages", noun = "Page", cmd = "page", day = function(i) return math.min(i, 7) end,
            doneText = "You already found this page!", missText = "No page here. Read the chapter again for the clue." },
    },
})
GuildOS.ChildrensWeek = CW

CW.TOY_NAME = { bear = "Teddy Bear", horse = "Rocking Horse", top = "Spinning Top", ball = "Bouncy Ball", boat = "Toy Boat", doll = "Rag Doll" }
CW.WISHES = {
    { art = "ships",     text = "I want to see the big ships in Booty Bay!",                   where = "Stranglethorn Vale" },
    { art = "dragon",    text = "Can we see where the big black dragon lives? From far away!", where = "Dustwallow Marsh" },
    { art = "mountain",  text = "I want to stand by the mountain that's on fire inside!",       where = "Burning Steppes" },
    { art = "forge",     text = "Show me the Great Forge where the dwarves make swords!",       where = "Ironforge" },
    { art = "waterfall", text = "I heard there's a waterfall in the forest. Can we go?",       where = "Elwynn Forest" },
    { art = "castle",    text = "I want to see where the king lives!",                          where = "Stormwind City" },
    { art = "campfire",  text = "Can we have a campfire under the stars, like real adventurers?", where = "Westfall" },
    { art = "moon",      text = "Take me where the druids sleep under the moon!",               where = "Moonglade" },
}

-- Storytime: "The Little Outlaw". Chapters 1 to 7 open a day apart; chapter 8 opens at Story Night, after it is
-- read aloud. Each of chapters 1 to 7 ends with a choice the guild votes on until the next chapter opens, and the
-- next chapter is the version (a or b) the guild picked. A tie goes to a.
CW.SUBMIT_UNTIL = 1809752400   -- Sat May 8 00:00 server: contest stories close (the end of Fri May 7)
CW.NIGHT_AT     = 1809910800   -- Sun May 9, 8 PM server (9 PM Eastern): Story Night
CW.VOTE_UNTIL   = CW.NIGHT_AT  -- the contest vote closes as Story Night starts
CW.NIGHT_PLACE  = "the Stormwind Orphanage, in the Cathedral District"
CW.TITLE_MAX, CW.STORY_MAX = 40, 600

CW.STORY = {
    { title = "The Lost Lantern",
      text = "Once upon a time, a little girl named Pip lived in the orphanage behind the Gilded Feather. Every night she lit a small lantern in her window and scribbled wishes in a battered notebook. One night the wind blew the lantern out, and a tall woman in a feathered hat relit it. \"Every lantern deserves to burn,\" she said. She winked, tucked a gold feather behind Pip's ear, and walked off into the dark toward the tavern.",
      choice = { q = "Should Pip follow the stranger tonight, or wait for morning?", a = "Follow her now", b = "Wait for morning" } },
    { a = { title = "The Ledger", text = "Pip slipped out the window in her nightgown and crept after the feathered hat. The back door of the Gilded Feather was open a crack, and inside dozens of Outlaws were singing loud and off-key. A barkeep caught her by the collar, then saw the gold feather and laughed. \"She only gives those to friends.\" He thumped a thick book on the bar. \"That's the Ledger. Sign it and you're one of us.\" Pip couldn't write her name well yet. She drew a little lantern instead." },
      b = { title = "The Ledger", text = "Pip barely slept. At sunrise she marched to the Gilded Feather with the gold feather in her hair. The barkeep raised an eyebrow, then smiled. \"She only gives those to friends.\" He thumped a thick book on the bar, filled with hundreds of names, each in a different hand. \"That's the Ledger. Free by choice, bound by bond. Sign it and you're one of us.\" Pip couldn't write her name well yet. She drew a little lantern instead." },
      choice = { q = "Pip wants to help the Outlaws. What should she ask for?", a = "A real bounty", b = "A job at the tavern" } },
    { a = { title = "The Bounty Board", text = "\"I want a bounty,\" Pip announced, hands on hips. The whole tavern roared. A dwarf lifted her onto his shoulders so she could see the board. \"Pick one, then.\" Pip pointed at the scariest notice: the Deadmines. The Outlaws were gone two whole days, and when they came back, muddy and grinning, they gave Pip a tiny pirate hat. \"Your share of the loot, boss.\" The dwarf winked. \"If you want to ride with us someday, you'll need some lessons.\"" },
      b = { title = "The Bounty Board", text = "Pip swept floors, carried mugs and listened. Every evening the Outlaws crowded around a board covered in notices. \"Deadmines, three Outlaws needed!\" someone shouted. A dwarf saw her on tiptoe and lifted her onto his shoulders. \"One day that'll be your name up there.\" When the bounty hunters came home, they left Pip the shiniest coin from the haul. The dwarf winked. \"If you want to ride with us someday, you'll need some lessons.\"" },
      choice = { q = "Who should give Pip her first lesson?", a = "The night elf hunter", b = "The gnome tinker" } },
    { a = { title = "The First Lesson", text = "The night elf hunter taught Pip to walk through Elwynn without snapping a single twig, and to read a trail like a book. Pip practiced until she could sneak up on the barkeep, who dropped a full tray. Later, a paladin taught her the most important lesson of all: being brave doesn't mean you're not scared. \"It means you go anyway, and you bring your friends.\" Pip wrote that one down. That night, the sky over the forest turned black." },
      b = { title = "The First Lesson", text = "The gnome tinker taught Pip how to fix a broken toy with a bent spoon, a bit of string and a lot of patience. By the end of the week every toy in the orphanage worked again, and one of them could fly. Later, a paladin taught her the most important lesson of all: being brave doesn't mean you're not scared. \"It means you go anyway, and you bring your friends.\" Pip wrote that one down. That night, the sky over the forest turned black." },
      choice = { q = "A storm is coming! What should Pip do first?", a = "Wake the little ones", b = "Run for the Outlaws" } },
    { a = { title = "The Storm", text = "Pip woke the little ones and led them down to the cellar with her lantern, telling stories so they wouldn't hear the thunder. Then she ran through the rain to the Gilded Feather. She didn't have to ask. Within minutes a dozen Outlaws were on the orphanage roof with hammers and tarps, singing loudly over the storm. By morning the roof was fixed, and the orphans agreed the Outlaws deserved a very big thank-you." },
      b = { title = "The Storm", text = "Pip ran through the rain in her nightgown and burst into the Gilded Feather. She didn't have to ask. Within minutes a dozen Outlaws were racing back with hammers and tarps. While they patched the roof, singing loudly over the thunder, Pip gathered the frightened little ones and told them the story of the gold feather. By morning the roof was fixed, and the orphans agreed the Outlaws deserved a very big thank-you." },
      choice = { q = "How should the orphans thank the Outlaws?", a = "A riddle hunt", b = "A surprise feast" } },
    { a = { title = "The Riddle", text = "The orphans hid a riddle for the Outlaws to solve. \"Where the river sings and the old oak stands,\" it began. The Outlaws searched all day, grumbling and laughing, until at last they found it: a jar of cookies and a note that said \"Thank you for the roof.\" The toughest rogue in the guild cried a little. He'll deny it. That evening, the woman in the feathered hat came looking for Pip." },
      b = { title = "The Feast", text = "The orphans cooked a feast. The bread was burnt, the stew was mostly turnips, and the pie had a spoon baked into it. The Outlaws ate every single bite and asked for seconds. The toughest rogue in the guild cried a little and blamed the onions. There were no onions. That evening, the woman in the feathered hat came looking for Pip." },
      choice = { q = "The woman in the feathered hat sits down beside Pip. What should Pip say?", a = "Tell her my dream", b = "Ask about her past" } },
    { a = { title = "The Promise", text = "\"I want to be an Outlaw when I grow up,\" Pip blurted out, then looked at her shoes. The woman in the feathered hat, the Matriarch of the Outlaws, laughed softly. \"You've been busy. The Outlaws talk about you.\" She opened the Ledger to page forty-two. There, between two signatures, was a little lantern. \"You already are one, Pip. You signed it yourself.\" Years passed, and Pip grew up." },
      b = { title = "The Promise", text = "\"Where did you come from?\" Pip asked. The Matriarch of the Outlaws was quiet for a while. \"An island in the sky called Zephras. They sent me away, and I thought I'd never have a home again. Then I found these fools.\" She smiled at the singing tavern. \"Some families you're born into. The best ones you find.\" She opened the Ledger to page forty-two and pointed at a little lantern. \"You found yours.\" Years passed, and Pip grew up." },
      choice = { q = "Years pass. Who does Pip grow up to be?", a = "The guild's storyteller", b = "A famous bounty hunter" } },
    { a = { title = "The Little Outlaw", text = "Pip became the guild's storyteller. Every week she sat by the fire at the Gilded Feather with a crowd of orphans at her feet, telling tales of storms and riddles and gold feathers. One night a new orphan arrived, shy and scared and far from home. That night she found a small lantern glowing in her window, and a note in careful handwriting: \"Every lantern deserves to burn. Welcome home. Love, Pip.\" And that's how the Outlaws keep their promise, one little light at a time. The End." },
      b = { title = "The Little Outlaw", text = "Pip became the most famous bounty hunter in the Eastern Kingdoms, and her name went up on the board more times than anyone could count. But every time she came home, her first stop was the orphanage. One night a new orphan arrived, shy and scared and far from home. That night she found a small lantern glowing in her window, and a note in careful handwriting: \"Every lantern deserves to burn. Welcome home. Love, Pip.\" And that's how the Outlaws keep their promise, one little light at a time. The End." } },
}

-- Pip's lost pages: each chapter drops one. An officer stands on each spot and records it with /cweek page N.
CW.PAGES = {
    { where = "Stormwind City",     clue = "under Pip's old window at the Stormwind Orphanage, in the Cathedral District" },
    { where = "Elwynn Forest",      clue = "by the fireplace at the inn in Goldshire, where tavern folk swap stories" },
    { where = "Westfall",           clue = "in Moonbrook, near the old mine where the Deadmines bounty began" },
    { where = "Dun Morogh",         clue = "in Kharanos, where gnomes keep workbenches full of broken toys" },
    { where = "Redridge Mountains", clue = "in Lakeshire. The storm blew it all the way across the lake!" },
    { where = "Loch Modan",         clue = "in Thelsamar, where the river sings and the old trees stand" },
    { where = "Elwynn Forest",      clue = "at Northshire Abbey, where every adventure begins" },
    { where = "Stormwind City",     clue = "on the steps of the Cathedral of Light" },
}

function CW:ChapterOpenAt(i) if i <= 7 then return self:DayStart(i) end return self.NIGHT_AT end
function CW:ChapterOpen(i) return self:Closed() or self:Now() >= self:ChapterOpenAt(i) end

------------------------------------------------------------------ story data (contest stories, votes, choices)
local SKEW = 180
local function ext(self)
    local s = self:Store()
    s.stories, s.votes, s.choices, s.hidden = s.stories or {}, s.votes or {}, s.choices or {}, s.hidden or {}
    return s
end
local function okKey(k) return type(k) == "string" and k ~= "" and #k <= 48 end
local function takeStory(self, k, st)
    if not okKey(k) or type(st) ~= "table" then return false end
    local at = self.Num(st.at)
    if not at or at < self.SHOW_FROM - SKEW or at >= self.SUBMIT_UNTIL + SKEW then return false end
    local ok1, t = self.Clean(st.t, self.TITLE_MAX)
    local ok2, b = self.Clean(st.b, self.STORY_MAX)
    if not ok1 or not ok2 or t == "" or b == "" then return false end
    local s = ext(self)
    local cur = s.stories[k]
    if cur and cur.at >= at then return false end
    s.stories[k] = { t = t, b = b, at = at }
    return true
end
local function takeVote(self, k, v)
    if not okKey(k) or type(v) ~= "table" or not okKey(v.to) or v.to == k then return false end
    local at = self.Num(v.at)
    if not at or at < self.SUBMIT_UNTIL - SKEW or at >= self.VOTE_UNTIL + SKEW then return false end
    local s = ext(self)
    local cur = s.votes[k]
    if cur and cur.at >= at then return false end
    s.votes[k] = { to = v.to, at = at }
    return true
end
local function takeChoice(self, k, i, c, at)
    i, at = self.Num(i), self.Num(at)
    if not okKey(k) or not i or i ~= math.floor(i) or i < 1 or i > 7 or (c ~= "a" and c ~= "b") or not at then return false end
    if at < self:ChapterOpenAt(i) - SKEW or at >= self:ChapterOpenAt(i + 1) + SKEW then return false end
    local s = ext(self)
    s.choices[k] = s.choices[k] or {}
    local cur = s.choices[k][i]
    if cur and cur.at >= at then return false end
    s.choices[k][i] = { c = c, at = at }
    return true
end
local function takeHide(self, k, h)
    if not okKey(k) or type(h) ~= "table" or type(h.by) ~= "string" then return false end
    if not self.demo and not GuildOS:IsOfficerByName(h.by) then return false end
    local at = self.Num(h.at)
    if not at then return false end
    local s = ext(self)
    local cur = s.hidden[k]
    if cur and cur.at >= at then return false end
    s.hidden[k] = { by = self.Clip(h.by, 48), at = at, off = h.off and true or nil }
    return true
end

local function closedMsg(self) return self:Closed() and (self.label .. " is over.") or (self.label .. " hasn't started yet.") end
local function stamp(self) local k = self.KeyOf(self.Me()); self._take.name(k, self.Me(), self.MyClass()); return k end

function CW:IsHidden(k) local h = ext(self).hidden[k]; return h ~= nil and not h.off end
function CW:SubmitOpen() local t = self:Now(); return t >= self.SHOW_FROM and t < self.SUBMIT_UNTIL end
function CW:VoteOpen() local t = self:Now(); return t >= self.SUBMIT_UNTIL and t < self.VOTE_UNTIL end
function CW:MyStory() return ext(self).stories[self.KeyOf(self.Me())] end
function CW:SubmitStory(title, body)
    if not self:SubmitOpen() then return false, self:Now() < self.SHOW_FROM and closedMsg(self) or "Story submissions closed on May 7." end
    local ok1, t = self.Clean(title, self.TITLE_MAX)
    if not ok1 then return false, t end
    local ok2, b = self.Clean(body, self.STORY_MAX)
    if not ok2 then return false, b end
    if t == "" then return false, "Give your story a title." end
    if #b < 40 then return false, "Write a little more. A story needs a beginning, a middle and an end!" end
    local k = stamp(self)
    local cur = ext(self).stories[k]
    local st = { t = t, b = b, at = math.max(self:Now(), cur and cur.at + 1 or 0) }
    if not takeStory(self, k, st) then return false, "That couldn't be saved." end
    self:Publish("story", { k = k, s = st, fn = self.Me(), fc = self.MyClass() })
    self.Changed()
    return true
end
function CW:Stories()
    local out = {}
    for k, st in pairs(ext(self).stories) do
        local name, cls = self:NameOf(k)
        out[#out + 1] = { k = k, name = name, cls = cls, t = st.t, b = st.b, at = st.at, hidden = self:IsHidden(k), leader = self:IsLeaderKey(k) }
    end
    table.sort(out, function(a, b) return a.at < b.at end)
    return out
end
function CW:MyVote() local v = ext(self).votes[self.KeyOf(self.Me())]; return v and v.to end
function CW:CastVote(k)
    if not self:VoteOpen() then return false, self:Now() < self.SUBMIT_UNTIL and "Voting opens May 8, once the stories are in." or "Voting is closed." end
    local me = self.KeyOf(self.Me())
    if k == me then return false, "No voting for your own story!" end
    if not ext(self).stories[k] or self:IsHidden(k) then return false, "That story isn't in the contest." end
    if self:MyVote() == k then return false, "You already voted for this one." end
    stamp(self)
    local cur = ext(self).votes[me]
    local v = { to = k, at = math.max(self:Now(), cur and cur.at + 1 or 0) }
    if not takeVote(self, me, v) then return false, "That couldn't be saved." end
    self:Publish("vote", { k = me, v = v, fn = self.Me(), fc = self.MyClass() })
    self.Changed()
    return true
end
function CW:Tally()
    local s, n, voters = ext(self), {}, 0
    for voter, v in pairs(s.votes) do
        if s.stories[v.to] and not self:IsHidden(v.to) and voter ~= v.to then n[v.to] = (n[v.to] or 0) + 1; voters = voters + 1 end
    end
    return n, voters
end
-- After the vote: the story with the most votes, among those that can win (not hidden, not a leader's). A tie goes to
-- the story sent in first. nil before the vote closes or with no votes.
function CW:ContestWinner()
    if self:Now() < self.VOTE_UNTIL then return nil end
    local n = self:Tally()
    local best
    for _, st in ipairs(self:Stories()) do
        local v = n[st.k] or 0
        if v > 0 and not st.hidden and not st.leader and (not best or v > best.v) then best = { k = st.k, v = v, st = st } end
    end
    return best and best.k, best and best.v, best and best.st
end
function CW:Hide(name, off)
    if not (GuildOS:IsOfficer() or self.demo) then return false, "Only officers can do that." end
    local full = self:Guildmate(name)
    if not full then return false, "That name isn't in the guild." end
    local k = self.KeyOf(full)
    if not ext(self).stories[k] then return false, full .. " hasn't sent a story." end
    local cur = ext(self).hidden[k]
    local h = { by = self.Me(), at = math.max(self:Now(), cur and cur.at + 1 or 0), off = off and true or nil }
    if not takeHide(self, k, h) then return false, "That couldn't be saved." end
    self:Publish("hide", { k = k, h = h })
    self.Changed()
    return true, full
end

function CW:MyChoice(i) local c = ext(self).choices[self.KeyOf(self.Me())]; return c and c[i] and c[i].c end
function CW:ChoiceOpen(i) local t = self:Now(); return i >= 1 and i <= 7 and t >= self:ChapterOpenAt(i) and t < self:ChapterOpenAt(i + 1) and not self:Closed() end
function CW:Choose(i, c)
    if not self:Open() then return false, closedMsg(self) end
    if not self:ChoiceOpen(i) then return false, "The vote on this choice is closed." end
    if self:MyChoice(i) == c then return false, "That's already your pick." end
    local k = stamp(self)
    local cur = ext(self).choices[k] and ext(self).choices[k][i]
    local t = math.max(self:Now(), cur and cur.at + 1 or 0)
    if not takeChoice(self, k, i, c, t) then return false, "That couldn't be saved." end
    self:Publish("choice", { k = k, i = i, c = c, at = t, fn = self.Me(), fc = self.MyClass() })
    self.Changed()
    return true
end
function CW:ChoiceTally(i)
    local a, b = 0, 0
    for _, list in pairs(ext(self).choices) do
        local c = list[i]
        if c then if c.c == "a" then a = a + 1 elseif c.c == "b" then b = b + 1 end end
    end
    return a, b
end
-- The guild's pick for choice i, once its vote has closed (a on a tie, or with no votes).
function CW:ChoiceWinner(i)
    if self:Now() < self:ChapterOpenAt(i + 1) and not self:Closed() then return nil end
    local a, b = self:ChoiceTally(i)
    return b > a and "b" or "a"
end
function CW:ChoiceCount(k)
    local n = 0
    for _ in pairs(ext(self).choices[k or self.KeyOf(self.Me())] or {}) do n = n + 1 end
    return n
end
-- The chapter as the guild steered it: its title and text, and the branch (a or b, nil for chapter 1).
function CW:Chapter(i)
    local ch = self.STORY[i]
    if not ch then return nil end
    if ch.text then return ch.title, ch.text, nil end
    local w = self:ChoiceWinner(i - 1) or "a"
    return ch[w].title, ch[w].text, w
end

-- the wire (FestKit passes these on)
function CW:onAct(act, d, sender, sk)
    if act == "hide" then
        if GuildOS:IsOfficerByName(sender) and type(d.h) == "table" then
            return takeHide(self, d.k, { by = K.short(sender), at = d.h.at, off = d.h.off })
        end
        return false
    end
    if d.k ~= sk then return false end
    if d.fn or not self:Store().names[sk] then self._take.name(sk, d.fn or sender:match("^([^-]+)") or sender, d.fc) end
    if act == "story" then return takeStory(self, sk, d.s)
    elseif act == "vote" then return takeVote(self, sk, d.v)
    elseif act == "choice" then return takeChoice(self, sk, d.i, d.c, d.at) end
    return false
end
function CW:extSnapshot() local s = ext(self); return { st = s.stories, vo = s.votes, ch = s.choices, hi = s.hidden } end
function CW:extTakeSnapshot(x)
    local any = false
    for k, st in pairs(type(x.st) == "table" and x.st or {}) do any = takeStory(self, k, st) or any end
    for k, v in pairs(type(x.vo) == "table" and x.vo or {}) do any = takeVote(self, k, v) or any end
    for k, list in pairs(type(x.ch) == "table" and x.ch or {}) do
        if type(list) == "table" then for i, c in pairs(list) do if type(c) == "table" then any = takeChoice(self, k, i, c.c, c.at) or any end end end
    end
    for k, h in pairs(type(x.hi) == "table" and x.hi or {}) do any = takeHide(self, k, h) or any end
    return any
end
function CW:extMine(k)
    local s = ext(self)
    if not (s.stories[k] or s.votes[k] or s.choices[k]) then return nil end
    return { st = s.stories[k], vo = s.votes[k], ch = s.choices[k] }
end
function CW:extTakeMine(k, x)
    if type(x) ~= "table" then return false end
    local any = false
    if x.st then any = takeStory(self, k, x.st) or any end
    if x.vo then any = takeVote(self, k, x.vo) or any end
    if type(x.ch) == "table" then for i, c in pairs(x.ch) do if type(c) == "table" then any = takeChoice(self, k, i, c.c, c.at) or any end end end
    return any
end
function CW:extEveryone(set)
    local s = ext(self)
    for k in pairs(s.stories) do set[k] = true end
    for k in pairs(s.choices) do set[k] = true end
end
function CW:extHasData() local s = ext(self); return next(s.stories) ~= nil or next(s.choices) ~= nil or next(s.votes) ~= nil end

CW.slashExtra = {
    hidestory = function(F, arg) local ok, why = F:Hide(arg); GuildOS:Print(ok and (why .. "'s story is hidden from the contest.") or why) end,
    unhidestory = function(F, arg) local ok, why = F:Hide(arg, true); GuildOS:Print(ok and (why .. "'s story is back in the contest.") or why) end,
}

function CW:entries(k)
    local n = self:FoundCount(k)
    if self:GiftCount("toy", k) >= 3 then n = n + 1 end
    if self:GiftCount("mentor", k) >= 3 then n = n + 1 end
    if self:TickCount("story", k) >= #self.STORY then n = n + 1 end
    if ext(self).stories[k] and not self:IsHidden(k) then n = n + 1 end
    local pages = self:FoundCount(k, "page")
    if pages >= 4 then n = n + 1 end
    if pages >= self.hunts.page.n then n = n + 1 end
    if self:ChoiceCount(k) >= 5 then n = n + 1 end
    return n
end
function CW:score(k)
    local story = (ext(self).stories[k] and not self:IsHidden(k)) and 3 or 0
    return self:FoundCount(k) * 3 + self:GiftCount("toy", k) * 2 + self:GiftCount("mentor", k) * 3 + self:TickCount("story", k)
        + self:FoundCount(k, "page") * 2 + self:ChoiceCount(k) + story
end
function CW:guildCount()
    local n = 0
    for _, list in pairs(self:Store().gifts.toy or {}) do for _ in pairs(list) do n = n + 1 end end
    return n
end
function CW:Hero(k)   -- the legendary: every wish, 3 toys and 3 mentor runs
    if self:FoundCount(k) < self.spots.n or self:GiftCount("toy", k) < 3 or self:GiftCount("mentor", k) < 3 then return nil end
    return math.max(self:FindAt(k, self.spots.n) or 0, self:GiftAt("toy", k, 3) or 0, self:GiftAt("mentor", k, 3) or 0)
end
function CW:loginHint()
    local d = self:Day()
    if d and not self:Found()[d] then return "|cffffd200Outlaws' Children's Week:|r Day " .. d .. "'s wish is waiting! /cweek" end
    if d and self:ChoiceOpen(d) and not self:MyChoice(d) then return "|cffffd200Outlaws' Children's Week:|r Pip needs you! Vote on today's story choice. /cweek" end
    if self:VoteOpen() and not self:MyVote() then return "|cffffd200Outlaws' Children's Week:|r The Story Contest vote is open! /cweek" end
end
CW.previewOrder = { "start", "mid", "vote", "night", "last", "closed" }
CW.previews = { start = CW.SHOW_FROM + 3600 * 14, mid = CW.SHOW_FROM + 86400 * 3 + 3600 * 15,
    vote = CW.SUBMIT_UNTIL + 3600 * 15, night = CW.NIGHT_AT + 600,
    last = CW.SHOW_FROM + 86400 * 7 + 3600 * 15, closed = CW.CLOSE_AT + 3600 * 12 }
local DEMO_STORIES = {
    { t = "The Brave Little Murloc", b = "Once there was a murloc who was scared of water. Every other murloc laughed. One day a baby fell in the lake, and the little murloc jumped in anyway, because being brave means you go anyway. He saved the baby and learned to swim. Mrglglgl! The End." },
    { t = "Grumble the Gnoll", b = "Grumble the gnoll wanted a friend, but everyone ran away because of his teeth. An orphan named Tilly gave him a cookie. Grumble smiled so big that his teeth showed, and Tilly smiled back. Now they guard the toy chest together." },
    { t = "The Kite That Flew Too High", b = "Benny's kite flew so high it got stuck on a gryphon. The gryphon flew him all the way to Ironforge and back, and Benny was home in time for supper. Nobody believed him, but the gryphon still visits every Tuesday." },
    { t = "Sir Squeaks", b = "Sir Squeaks was the smallest knight in Stormwind, because he was a mouse. When a cat came to the orphanage, Sir Squeaks did not run. He rang the bell and woke the whole street. The cat was very embarrassed. The mouse got a medal." },
}
function CW:demoSeed(d, k, n, i, mk, today)
    d.gifts.toy = d.gifts.toy or {}; d.gifts.mentor = d.gifts.mentor or {}; d.ticks.story = d.ticks.story or {}
    d.stories, d.votes, d.choices, d.hidden = d.stories or {}, d.votes or {}, d.choices or {}, d.hidden or {}
    local designs = self.gifts.toy.designs
    if i <= 5 then d.gifts.toy[k] = { [mk] = { d = designs[(i % #designs) + 1], n = "For the little ones!", at = self.SHOW_FROM + i * 7000, fn = n, fc = "MAGE" } } end
    if i % 3 == 0 then d.gifts.mentor[k] = { ["newbie" .. i] = { n = "Ran Deadmines together", at = self.SHOW_FROM + i * 9000, fn = n, tn = "Newbie" } } end
    d.ticks.story[k] = {}
    for s = 1, today do if (i + s) % 2 == 0 then d.ticks.story[k][s] = self:DayStart(s) + 3600 end end
    if DEMO_STORIES[i] then d.stories[k] = { t = DEMO_STORIES[i].t, b = DEMO_STORIES[i].b, at = self.SHOW_FROM + 86400 + i * 5000 } end
    local LN = GuildOS.LunarNewYear
    local names = LN and LN.DEMO_NAMES or {}
    local t = self:Now()
    if t >= self.SUBMIT_UNTIL and i > 1 then
        local to = names[((i * 7) % 4) + 1]
        to = to and to:lower()
        if to and to ~= k then d.votes[k] = { to = to, at = self.SUBMIT_UNTIL + i * 600 } end
    end
    d.choices[k] = {}
    for c = 1, 7 do
        if t >= self:ChapterOpenAt(c) + 3600 and (i + c) % 4 ~= 0 then
            d.choices[k][c] = { c = ((i * c) % 3 == 0) and "b" or "a", at = self:ChapterOpenAt(c) + 1800 + i * 60 }
        end
    end
end
