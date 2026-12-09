----------------------------------------------------------------------
-- My Toon, Notoriety tab (OutlawOS): your level and progress, how every point was earned, the ladder of
-- levels and titles, and the top ten. Only reads; the numbers come from the EKO module.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local MySpecs = GuildOS.MySpecs
if not MySpecs then return end

local UI = GuildOS.UI
local L = GuildOS.L
local C = GuildOS.Colors
local WHITE = "Interface\\Buttons\\WHITE8x8"

local function Me() return UnitName("player") end
-- My whole name as the guild roster, the journal and the trackers have it ("Fallen Toius"). On WoW: Forever
-- UnitName("player") gives only the first name, so every guild lookup by name has to use this one.
local function MeFull()
  local n = (GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player") or ""
  return (n:match("^([^-]+)") or n)
end
local function eko() return GuildOS.EKO end

-- What each kind of point is worth, in the order they are shown: label, how it is worth, count, points.
local function breakdown(E, name, level)
  local score, s = E:Notoriety(name, level)
  local runs, kinds, firsts = s.clears or 0, s.nDungeons or 0, s.firsts or 0
  local finds = E:LotwFinds(name) or 0
  local hunter = E:WasHunter(name) or 0
  local lvlPts = math.floor((level or 0) / 2)
  local wins = E.RaffleWins and E:RaffleWins(name) or 0
  local recruits = E.RecruitCount and E:RecruitCount(name) or 0
  local movies = E.MovieNights and E:MovieNights(name) or 0
  local adj, streak = s.adj or 0, s.streak or 0
  local MS = GuildOS.Mentorship
  local mentorPts = MS and MS.NotorietyPoints and MS:NotorietyPoints(name) or 0
  local mentees = 0
  if MS and MS.DB then
    local d = MS:DB()
    local mk = MS.key(MS:MainOf(name))
    for _, p in pairs(d and d.pairs or {}) do
      if p.mentor and MS.key(MS:MainOf(p.mentor)) == mk then mentees = mentees + 1 end
    end
  end
  local tips = {
    { "Dungeon runs", { "3 points for every dungeon clear OutlawOS logged for you. An alt's clears count for its main.",
        "Clears after Dec 6 can be worth more or less: see Run bonuses and limits." } },
    { "Different dungeons", { "3 points for each different dungeon you have cleared at least once. Clearing the same one again does not add to this line; it counts as a run." } },
    { "Your level", { "1 point for every 2 character levels. Level 60 is 30 points." } },
    { "Location of the Week finds", { "5 points each time you find one of the Location of the Week spots (easy, medium or hard).", "The officers record the finders each week." } },
    { "Guild firsts", { "10 points for each guild first you hold: the first Outlaw to reach a level or the first of a class to max level." } },
    { "Bounty Hunter of the Month", { "15 points for each month you were crowned Bounty Hunter of the Month. The officers pick the winner." } },
    { "Run bonuses and limits", { "Only clears after Dec 6. Each clear starts at 3, then:",
        "+1 when all 5 in the group are Outlaws.", "+1 when the dungeon is on this week's Bounty Board.",
        "+1 when you are level 40 or higher and ran with someone under level 20.",
        "The same dungeon again in a week: 1 less the second time, 2 less after that.",
        "No more than 20 run points a day.",
        "This line is the total of those changes (it can be below zero). The number in the middle is how many runs got the mentor bonus." } },
    { "Weekly streak", { "+2 for every week in a row with at least one clear, up to 12 points. Missing a week starts the streak over; the points you earned stay.",
        "The number in the middle is your current run of weeks." } },
    { "Raffle wins", { "5 points for each Bounty Board raffle you win (one a week). Wins are counted from when OutlawOS sees the draw." } },
    { "Recruits who made it", { "5 points for each trial you sponsored that was approved after Dec 6." } },
    { "Movie nights", { "2 points for each guild movie night you attended." } },
    { "Mentoring", { "Points a Mentor earns on Gilded Feather > Mentorship: 1 for each level a mentee gains, 2 for each session logged (3 a day at most for one mentee), 1 for each checklist item ticked, and 10 when a mentee graduates.",
        "The number in the middle is how many mentees you have had." } },
  }
  return score, s, tips, {
    { "Dungeon runs",                 "3 each",          runs,    runs * 3 },
    { "Different dungeons",           "3 each",          kinds,   kinds * 3 },
    { "Your level",                   "1 per 2 levels",  level,   lvlPts },
    { "Location of the Week finds",   "5 each",          finds,   finds * 5 },
    { "Guild firsts",                 "10 each",         firsts,  firsts * 10 },
    { "Bounty Hunter of the Month",   "15 each",         hunter,  hunter * 15 },
    { "Run bonuses and limits",       "party, board, mentor", (s.mentored or 0), adj },
    { "Weekly streak",                "+2 a week",       s.streakWeeks or 0, streak },
    { "Raffle wins",                  "5 each",          wins,    wins * 5 },
    { "Recruits who made it",         "5 each",          recruits, recruits * 5 },
    { "Movie nights",                 "2 each",          movies,  movies * 2 },
    { "Mentoring",                    "levels, sessions", mentees, mentorPts },
  }
end

-- The outlaw look for the same page (reference mockup): header with the crest, a level card, the earn table, the
-- ladder, rewards, and the top three. Reads the same numbers as the plain page below; BuildNotoriety falls back to
-- the plain page when the art is off or anything here fails.
local function commas(n)
  local s = tostring(math.floor(tonumber(n) or 0))
  while true do
    local k
    s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    if k == 0 then break end
  end
  return s
end

local EARN_ICON = {
  { "lead_swords" }, { "tv_ic_house" }, { "rp_arrow" }, { "tv_ic_pin" }, { "icon_trophy" }, { "bounty_hunter" },
  { nil, "Interface\\Icons\\INV_Misc_Dice_02" }, { "mv_star" }, { "icon_raffle" }, { "icon_members" }, { "mv_reel" }, { "lead_hands" },
}

local function buildArt(view, ctx)
  local Art = GuildOS.Art
  local CREAM, GOLD, IVORY, SOFT = { 0.98, 0.94, 0.85 }, { 0.98, 0.82, 0.45 }, { 0.93, 0.90, 0.83 }, { 0.70, 0.67, 0.60 }
  local root = CreateFrame("Frame", nil, view); root:SetAllPoints()
  view.artRoot = root
  view.ownHeader = true
  view.popW, view.popH = 1060, 940

  local function T(p, size, col, kind, justify)
    local f = p:CreateFontString(nil, "OVERLAY")
    if kind then Art.SetSerif(f, size, "", kind) else Art.RefFont(f, size) end
    local c = col or IVORY
    f:SetTextColor(c[1], c[2], c[3]); f:SetJustifyH(justify or "LEFT"); f:SetWordWrap(false)
    f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.9)
    return f
  end
  local function edgeBox(frame, a)
    local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
      local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
      if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
    end
  end
  local function rule(p, x1, x2, y, a)
    local r = p:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.85, 0.66, 0.30, a or 0.4); r:SetHeight(1)
    r:SetPoint("TOPLEFT", x1, y); r:SetPoint("TOPRIGHT", x2, y)
  end
  local function icon(p, name, size, x, y, raw)
    local t = p:CreateTexture(nil, "ARTWORK")
    if raw then t:SetTexture(raw); t:SetTexCoord(0.07, 0.93, 0.07, 0.93) else t:SetTexture(Art.Tex(name)) end
    t:SetSize(size, size); t:SetPoint("TOPLEFT", x, y)
    return t
  end
  local function card(x, y, w, h, title, tex)
    local f = Art.Ornate(root, 22)
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", root, "TOPLEFT", x, y); f:SetSize(w, h)
    f:SetFrameLevel(root:GetFrameLevel() + 1)
    if title then
      icon(f, tex, 30, 16, -9)
      local t = T(f, 22, GOLD, "serifBold"); t:SetPoint("TOPLEFT", 54, -12); t:SetText(title)
    end
    return f
  end
  local function tip(f, title, lines)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
      if not self.tipTitle then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.tipTitle, 1, 0.82, 0)
      for _, ln in ipairs(self.tipLines or {}) do GameTooltip:AddLine(ln, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  -- Header --------------------------------------------------------------------
  local ring = root:CreateTexture(nil, "ARTWORK"); ring:SetTexture(Art.Tex("lead_laurel")); ring:SetSize(96, 96); ring:SetPoint("TOPLEFT", 16, -4)
  local swords = root:CreateTexture(nil, "ARTWORK", nil, 1); swords:SetTexture(Art.Tex("lead_swords")); swords:SetSize(50, 50); swords:SetPoint("CENTER", ring, "CENTER", 0, -4)
  local crown = root:CreateTexture(nil, "ARTWORK", nil, 2); crown:SetTexture(Art.Tex("lead_crown")); crown:SetSize(38, 38); crown:SetPoint("BOTTOM", ring, "TOP", 0, -26)
  local title = T(root, 38, GOLD, "serifBold"); title:SetPoint("TOPLEFT", 128, -8); title:SetText(L["Notoriety"])
  local sub = T(root, 17, CREAM, "serif"); sub:SetPoint("TOPLEFT", 128, -54); sub:SetWidth(760); sub:SetWordWrap(true); sub:SetJustifyV("TOP")
  sub:SetText(L["Earn points for what you do in the guild, level up, and earn titles. Your points are shared with the whole guild."])

  local LX, LW, RX, RW = 10, 590, 608, 414

  -- Level card ------------------------------------------------------------------
  local hero = card(LX, -100, LW, 144)
  local heroLevel = T(hero, 44, GOLD, "serif"); heroLevel:SetPoint("TOPLEFT", 22, -10)
  local heroTitle = T(hero, 22, CREAM); heroTitle:SetPoint("TOPLEFT", 22, -62); heroTitle:SetWidth(380)
  local heroPoints = T(hero, 28, CREAM, "serif", "RIGHT"); heroPoints:SetPoint("TOPRIGHT", -24, -16)
  local heroRank = T(hero, 18, CREAM, nil, "RIGHT"); heroRank:SetPoint("TOPRIGHT", -24, -54)
  local barBox = CreateFrame("Frame", nil, hero); barBox:SetPoint("TOPLEFT", 22, -92); barBox:SetPoint("TOPRIGHT", -22, -92); barBox:SetHeight(20)
  edgeBox(barBox)
  local barFill = barBox:CreateTexture(nil, "ARTWORK"); barFill:SetTexture(Art.Tex("tv_bar")); barFill:SetPoint("TOPLEFT", 1, -1); barFill:SetPoint("BOTTOMLEFT", 1, 1); barFill:SetWidth(1)
  local heroNext = T(hero, 17, CREAM); heroNext:SetPoint("TOPLEFT", 22, -118); heroNext:SetWidth(540)

  -- How you earn it ---------------------------------------------------------------
  local EH = 460
  local earn = card(LX, -252, LW, EH, L["How you earn it"], "mv_star")
  local COL = { icon = 20, label = 54, worth = 300, count = 432 }
  local hy = -56
  for key, str in pairs({ label = "What", worth = "Worth", count = "You have", pts = "Points" }) do
    local h = T(earn, 18, GOLD, "serifBold", key == "pts" and "RIGHT" or "LEFT")
    if key == "pts" then h:SetPoint("TOPRIGHT", -28, hy) else h:SetPoint("TOPLEFT", COL[key], hy) end
    h:SetText(L[str])
  end
  rule(earn, 16, -16, hy - 24, 0.35)
  local earnRows = {}
  for i = 1, 12 do
    local y = hy - 32 - (i - 1) * 23
    local row = {}
    local ic = EARN_ICON[i]
    row.icon = icon(earn, ic[1], 22, COL.icon, y + 2, ic[2])
    row.label = T(earn, 16, IVORY); row.label:SetPoint("TOPLEFT", COL.label, y); row.label:SetWidth(240)
    row.worth = T(earn, 16, IVORY); row.worth:SetPoint("TOPLEFT", COL.worth, y); row.worth:SetWidth(125)
    row.count = T(earn, 16, IVORY); row.count:SetPoint("TOPLEFT", COL.count, y); row.count:SetWidth(70)
    row.pts = T(earn, 16, IVORY, nil, "RIGHT"); row.pts:SetPoint("TOPRIGHT", -28, y); row.pts:SetWidth(60)
    row.hit = CreateFrame("Frame", nil, earn)
    row.hit:SetPoint("TOPLEFT", 14, y + 4); row.hit:SetPoint("TOPRIGHT", -14, y + 4); row.hit:SetHeight(22)
    tip(row.hit)
    earnRows[i] = row
  end
  local totalY = hy - 32 - 12 * 23 - 2
  rule(earn, 16, -16, totalY + 2, 0.6)
  local totalLabel = T(earn, 20, GOLD, "serifBold"); totalLabel:SetPoint("TOPLEFT", 20, totalY - 6); totalLabel:SetText(L["Total"])
  local totalPts = T(earn, 20, GOLD, "serifBold", "RIGHT"); totalPts:SetPoint("TOPRIGHT", -28, totalY - 6)
  icon(earn, "rp_info", 20, 18, totalY - 40)
  local note = T(earn, 14, SOFT); note:SetPoint("TOPLEFT", 44, totalY - 38); note:SetWidth(520); note:SetWordWrap(true); note:SetJustifyV("TOP")
  local sealIc = icon(earn, "mv_star", 20, 18, totalY - 78)
  local seals = T(earn, 15, IVORY); seals:SetPoint("TOPLEFT", 44, totalY - 78); seals:SetWidth(520); seals:SetWordWrap(true); seals:SetJustifyV("TOP")

  -- The ladder ----------------------------------------------------------------------
  local lad = card(RX, -100, RW, 408, L["The Ladder"], "lead_helm")
  local ladHint = T(lad, 14, IVORY); ladHint:SetPoint("TOPLEFT", 18, -48); ladHint:SetWidth(RW - 36); ladHint:SetWordWrap(true); ladHint:SetJustifyV("TOP")
  ladHint:SetText(L["Every level is a step up the ladder. A new title every 3 levels, up to level 30."])
  -- Every level, in a list that scrolls (mouse wheel or the bar), opening on your own level.
  local LAD_N, LAD_ROW = 30, 28
  local ladScroll = CreateFrame("ScrollFrame", nil, lad)
  ladScroll:SetPoint("TOPLEFT", 6, -82); ladScroll:SetPoint("BOTTOMRIGHT", -26, 14)
  local ladBody = CreateFrame("Frame", nil, ladScroll); ladBody:SetSize(RW - 36, LAD_N * LAD_ROW + 8)
  ladScroll:SetScrollChild(ladBody)
  ladScroll:EnableMouseWheel(true)
  local ladBar = CreateFrame("Slider", nil, lad); ladBar:SetOrientation("VERTICAL")
  ladBar:SetPoint("TOPRIGHT", -10, -86); ladBar:SetPoint("BOTTOMRIGHT", -10, 18); ladBar:SetWidth(10)
  local ladTrack = ladBar:CreateTexture(nil, "BACKGROUND"); ladTrack:SetAllPoints(); ladTrack:SetColorTexture(0.05, 0.05, 0.05, 0.7)
  ladBar:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
  local ladThumb = ladBar:GetThumbTexture(); ladThumb:SetSize(10, 36); ladThumb:SetVertexColor(0.85, 0.66, 0.30, 0.9)
  local function ladRange() return math.max(0, ladBody:GetHeight() - ladScroll:GetHeight()) end
  ladBar:SetScript("OnValueChanged", function(self, v) ladScroll:SetVerticalScroll(v) end)
  ladScroll:SetScript("OnMouseWheel", function(_, d)
    local v = math.max(0, math.min(ladRange(), ladScroll:GetVerticalScroll() - d * LAD_ROW * 2))
    ladBar:SetMinMaxValues(0, ladRange()); ladBar:SetValue(v)
  end)
  ladScroll:SetScript("OnSizeChanged", function() ladBar:SetMinMaxValues(0, ladRange()) end)
  local ladder = {}
  for i = 1, LAD_N do
    local y = -(i - 1) * LAD_ROW - 3
    local row = {}
    row.bg = ladBody:CreateTexture(nil, "BACKGROUND", nil, 2); row.bg:SetColorTexture(0.85, 0.62, 0.22, 0.45)
    row.bg:SetPoint("TOPLEFT", 4, y + 4); row.bg:SetPoint("TOPRIGHT", -4, y + 4); row.bg:SetHeight(26); row.bg:Hide()
    row.lvl = T(ladBody, 16, IVORY); row.lvl:SetPoint("TOPLEFT", 12, y); row.lvl:SetWidth(84)
    row.need = T(ladBody, 16, IVORY); row.need:SetPoint("TOPLEFT", 100, y); row.need:SetWidth(90)
    row.title = T(ladBody, 16, IVORY); row.title:SetPoint("TOPLEFT", 196, y); row.title:SetWidth(120)
    row.you = T(ladBody, 16, GOLD, "serifBold", "RIGHT"); row.you:SetPoint("TOPRIGHT", -8, y); row.you:SetWidth(100)
    ladder[i] = row
  end
  local ladMore = T(lad, 14, IVORY); ladMore:SetPoint("BOTTOMLEFT", 18, 0); ladMore:Hide()

  -- Rewards and perks -----------------------------------------------------------------
  local perk = card(RX, -516, RW, 196, L["Rewards and Perks"], "lead_crown")
  local perkHint = T(perk, 14, IVORY); perkHint:SetPoint("TOPLEFT", 18, -48); perkHint:SetWidth(RW - 36); perkHint:SetWordWrap(true); perkHint:SetJustifyV("TOP")
  local chip = CreateFrame("Frame", nil, perk); chip:SetPoint("TOPLEFT", 18, -102); chip:SetSize(200, 34); edgeBox(chip, 0.8)
  local chipText = T(chip, 18, CREAM, nil, "CENTER"); chipText:SetPoint("CENTER")
  local roleBox = CreateFrame("Frame", nil, perk); roleBox:SetPoint("TOPLEFT", 18, -144); roleBox:SetSize(280, 28); edgeBox(roleBox, 0.8)
  local roleText = T(roleBox, 16, CREAM); roleText:SetPoint("LEFT", 10, 0)
  icon(perk, "rp_info", 18, 18, -176)
  local perkNote = T(perk, 14, IVORY); perkNote:SetPoint("TOPLEFT", 42, -176); perkNote:SetText(L["Discord roles are given by the officers."])

  -- Most Wanted ---------------------------------------------------------------------------
  local top = card(LX, -720, 1012, 150, L["Most Wanted"], "wt_trophy")
  local TC = { n = 24, name = 70, level = 380, title = 470, all = 630, month = 760, week = 890 }
  for key, str in pairs({ n = "#", name = "Name", level = "Level", title = "Title", all = "All time", month = "This month", week = "This week" }) do
    local h = T(top, 15, GOLD, "serifBold")
    h:SetPoint("TOPLEFT", TC[key], -44); h:SetText(L[str])
  end
  rule(top, 16, -16, -64, 0.3)
  local topRows = {}
  for i = 1, 3 do
    local y = -70 - (i - 1) * 24
    local row = {}
    row.bg = top:CreateTexture(nil, "BACKGROUND", nil, 2); row.bg:SetColorTexture(0.85, 0.62, 0.22, 0.35)
    row.bg:SetPoint("TOPLEFT", 14, y + 4); row.bg:SetPoint("TOPRIGHT", -14, y + 4); row.bg:SetHeight(22); row.bg:Hide()
    row.n = T(top, 16, IVORY); row.n:SetPoint("TOPLEFT", TC.n, y)
    row.name = T(top, 16, IVORY); row.name:SetPoint("TOPLEFT", TC.name, y); row.name:SetWidth(300)
    row.level = T(top, 16, IVORY); row.level:SetPoint("TOPLEFT", TC.level, y)
    row.title = T(top, 16, IVORY); row.title:SetPoint("TOPLEFT", TC.title, y); row.title:SetWidth(150)
    row.all = T(top, 16, IVORY); row.all:SetPoint("TOPLEFT", TC.all, y)
    row.month = T(top, 16, IVORY); row.month:SetPoint("TOPLEFT", TC.month, y)
    row.week = T(top, 16, IVORY); row.week:SetPoint("TOPLEFT", TC.week, y)
    topRows[i] = row
  end
  local myPlace = T(top, 16, IVORY, nil, "RIGHT"); myPlace:SetPoint("TOPRIGHT", -24, -16)

  -- The footer motto ---------------------------------------------------------------------------
  local foot = CreateFrame("Frame", nil, root); foot:SetSize(420, 38); foot:SetPoint("TOP", root, "TOP", 0, -876); edgeBox(foot, 0.9)
  icon(foot, "rp_info", 24, 10, -7)
  local motto = T(foot, 17, CREAM, nil, "CENTER"); motto:SetPoint("CENTER"); motto:SetText(L["Free by choice, bound by bond."])
  icon(foot, "mv_star", 22, 388, -8)

  -- Fill it -------------------------------------------------------------------------------------
  local ladOpenedAt
  local function refresh()
    local E = eko()
    if not (E and E.Notoriety and E.NotorietyLevel) then
      heroLevel:SetText(L["Notoriety is not available"]); heroTitle:SetText("")
      return
    end
    local me, level = MeFull(), UnitLevel("player") or 0
    local score, s, tips, rows = breakdown(E, me, level)
    local lvl, cur, nxt, frac = E:NotorietyLevel(score)
    local label = E:LevelLabel(score)
    local ttl = label:gsub("^Level %d+ ", "")
    local _, classFile = UnitClass("player")
    local flavor = E.Flavor and E:Flavor(classFile)
    heroLevel:SetText("Level " .. lvl)
    heroTitle:SetText(ttl .. (flavor and ("  ·  " .. flavor) or ""))
    heroPoints:SetText(("%d points"):format(score))
    barFill:SetWidth(math.max(1, ((barBox:GetWidth() or 500) - 2) * math.max(0, math.min(1, frac or 0))))
    if nxt then
      local nextTitle = E:LevelLabel(nxt):gsub("^Level %d+ ", "")
      heroNext:SetText(("%d more points to Level %d (%s)."):format(nxt - score, lvl + 1, nextTitle))
    else
      heroNext:SetText("You are at the top of the ladder. Nothing above " .. ttl .. ".")
    end
    local hint = E.NextGoalHint and E:NextGoalHint(me, level)
    note:SetText("Runs are the dungeon clears OutlawOS logged; an alt's runs count for its main." .. (hint and (" Next: " .. hint .. ".") or ""))

    for i, r in ipairs(rows) do
      local e = earnRows[i]
      e.label:SetText(L[r[1]] or r[1]); e.worth:SetText(r[2]); e.count:SetText(tostring(r[3] or 0))
      local tp = tips[i]
      e.hit.tipTitle = tp and tp[1] or r[1]
      e.hit.tipLines = tp and tp[2] or {}
      if i == 1 and tp then e.hit.tipLines = { tp[2][1], tp[2][2], ("You have %d run%s counted."):format(r[3] or 0, (r[3] or 0) == 1 and "" or "s") } end
      e.pts:SetText(r[4] > 0 and ("+" .. r[4]) or (r[4] < 0 and tostring(r[4]) or "0"))
      local c = r[4] > 0 and GOLD or IVORY
      e.pts:SetTextColor(c[1], c[2], c[3])
    end
    totalPts:SetText(tostring(score))
    local owned = E:Seals(me, level)
    seals:SetText(#owned > 0 and ("Seals earned: " .. table.concat(owned, ", ")) or "No seals yet. Your first dungeon run earns First Blood.")

    -- The ladder: every level, past ones dimmed, yours highlighted; it opens on your level.
    local steps = E.NOTORIETY_STEPS or {}
    local lastTitle
    for i, row in ipairs(ladder) do
      local n = i
      local need = steps[n]
      if need then
        local t = E:LevelLabel(need):gsub("^Level %d+ ", "")
        row.lvl:SetText("Level " .. n); row.need:SetText(commas(need) .. " pts")
        local icon = (t ~= lastTitle and GuildOS.ChatTweaks and GuildOS.ChatTweaks.TitleIcon) and GuildOS.ChatTweaks:TitleIcon(t, 16) or ""
        row.title:SetText(t ~= lastTitle and ((icon ~= "" and (icon .. " ") or "") .. t) or ""); lastTitle = t
        local here = n == lvl
        local ink = here and CREAM or (n < lvl and SOFT or IVORY)
        row.lvl:SetTextColor(ink[1], ink[2], ink[3]); row.need:SetTextColor(ink[1], ink[2], ink[3]); row.title:SetTextColor(ink[1], ink[2], ink[3])
        row.you:SetText(here and "you are here" or ""); row.bg:SetShown(here)
      else
        row.lvl:SetText(""); row.need:SetText(""); row.title:SetText(""); row.you:SetText(""); row.bg:Hide()
      end
    end
    ladBar:SetMinMaxValues(0, ladRange())
    if ladOpenedAt ~= lvl and (ladScroll:GetHeight() or 0) > 1 then
      ladOpenedAt = lvl
      ladBar:SetValue(math.max(0, math.min(ladRange(), (lvl - 4) * LAD_ROW)))
    end

    -- Rewards: the tag you wear, or the first one you will wear.
    local chatFrom = E.CHAT_TITLE_FROM or 12
    local fromName
    for _, t in ipairs(E.NOTORIETY_TITLES or {}) do if t[1] == chatFrom then fromName = t[2] end end
    perkHint:SetText(("Every title comes with a Discord role. From %s (level %d) also shows as a colored tag in guild chat messages."):format(fromName or "Most Wanted", chatFrom))
    local tagLevel = math.max(lvl, chatFrom)
    local tagName = lvl >= chatFrom and E:TitleOf(lvl) or fromName
    local ok, hex, star = pcall(function() return E:TitleStyle(tagLevel) end)
    if not ok or type(hex) ~= "string" then hex, star = "d9a441", "" end
    local CT = GuildOS.ChatTweaks
    local tagIcon = CT and CT.TitleIcon and CT:TitleIcon(tagName or "Most Wanted", 22) or ""
    chipText:SetText((tagIcon ~= "" and (tagIcon .. " ") or "") .. "|cff" .. hex .. (star or "") .. "<" .. (tagName or "Most Wanted") .. ">|r")
    chip:SetWidth(math.max(160, (chipText:GetStringWidth() or 120) + 40))
    roleText:SetText("Discord role: " .. (E:TitleOf(lvl) or ttl))
    roleBox:SetWidth(math.max(200, (roleText:GetStringWidth() or 160) + 24))

    -- Most Wanted: the top three, with all three scores.
    local board = E:NotorietyBoard()
    table.sort(board, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.name < b.name end)
    local place
    for i, e in ipairs(board) do if e.name == me then place = i break end end
    for i, row in ipairs(topRows) do
      local e = board[i]
      if e then
        local hex2 = e.m and e.m.class and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(e.m.class)
        if type(hex2) ~= "string" or #hex2 ~= 6 then hex2 = "ffffff" end
        local tk, th = pcall(function() return (E:TitleStyle(e.level)) end)
        if not tk or type(th) ~= "string" then th = "4fd6b8" end
        row.n:SetText(tostring(i)); row.name:SetText("|cff" .. hex2 .. e.name .. "|r")
        row.level:SetText(tostring(e.level)); row.title:SetText("|cff" .. th .. (e.title or "") .. "|r")
        row.all:SetText(commas(e.score)); row.month:SetText(commas(e.monthGain or 0)); row.week:SetText(commas(e.gain or 0))
        row.bg:SetShown(e.name == me)
      else
        row.n:SetText(""); row.name:SetText(""); row.level:SetText(""); row.title:SetText("")
        row.all:SetText(""); row.month:SetText(""); row.week:SetText(""); row.bg:Hide()
      end
    end
    myPlace:SetText(place and ("You are #%d of %d."):format(place, #board) or "")
    heroRank:SetText(place and ("#%d of %d members"):format(place, #board) or "")
  end

  table.insert(ctx.refreshers, refresh)
  view:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
  GuildOS:SafeCall(refresh)
  return refresh
end

function MySpecs.BuildNotoriety(view, ctx)
  local Art = GuildOS.Art
  if Art and Art.Active and Art.Active() and Art.SetSerif and Art.RefFont and Art.Ornate and Art.Tex then
    local ok, res = pcall(buildArt, view, ctx)
    if ok then return res end
    if view.artRoot then view.artRoot:Hide() end
    view.ownHeader, view.popW, view.popH = nil, nil, nil
    view.artError = res
  end
  local scroll, content = UI:CreateScrollFrame(view, "OutlawOSMyToonNotoriety")
  scroll:SetPoint("TOPLEFT", 10, -6)
  scroll:SetPoint("BOTTOMRIGHT", -26, 8)
  UI:BindScrollChildWidth(scroll, content)
  content:SetHeight(1240)

  local function text(parent, str, size, r, g, b)
    local t = UI:CreateText(parent, str or "", size or 11, r or C.text.r, g or C.text.g, b or C.text.b)
    t:SetJustifyH("LEFT")
    return t
  end

  local function heading(parent, str, x, y)
    local h = text(parent, str, 12, C.gold.r, C.gold.g, C.gold.b)
    h:SetPoint("TOPLEFT", x, y)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.45)
    rule:SetPoint("TOPLEFT", x, y - 18)
    rule:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y - 18)
    rule:SetHeight(1)
    return h
  end

  -- The two columns ---------------------------------------------------------
  local left = CreateFrame("Frame", nil, content)
  left:SetPoint("TOPLEFT", 0, 0)
  left:SetPoint("TOPRIGHT", content, "TOP", -12, 0)
  left:SetHeight(900)
  local right = CreateFrame("Frame", nil, content)
  right:SetPoint("TOPLEFT", content, "TOP", 12, 0)
  right:SetPoint("TOPRIGHT", 0, 0)
  right:SetHeight(900)

  -- The hero: level, title, points, and the bar to the next level --------------
  local hero = CreateFrame("Frame", nil, left, "BackdropTemplate")
  hero:SetPoint("TOPLEFT", 0, 0)
  hero:SetPoint("TOPRIGHT", 0, 0)
  hero:SetHeight(128)
  hero:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  hero:SetBackdropColor(C.well.r, C.well.g, C.well.b, 0.95)
  hero:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
  local accent = hero:CreateTexture(nil, "ARTWORK")
  accent:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.9)
  accent:SetPoint("TOPLEFT", 1, -1)
  accent:SetPoint("TOPRIGHT", -1, -1)
  accent:SetHeight(3)
  local heroLevel = text(hero, "", 28, C.gold.r, C.gold.g, C.gold.b)
  heroLevel:SetPoint("TOPLEFT", 16, -16)
  local heroTitle = text(hero, "", 15, C.text.r, C.text.g, C.text.b)
  heroTitle:SetPoint("TOPLEFT", 16, -52)
  local heroPoints = text(hero, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  heroPoints:SetPoint("TOPRIGHT", -16, -22)
  heroPoints:SetJustifyH("RIGHT")
  local heroRank = text(hero, "", 11, C.label.r, C.label.g, C.label.b)
  heroRank:SetPoint("TOPRIGHT", -16, -40)
  heroRank:SetJustifyH("RIGHT")
  local bar = UI:CreateProgressBar(hero, 100, 12)
  bar:SetPoint("BOTTOMLEFT", 16, 30)
  bar:SetPoint("BOTTOMRIGHT", -16, 30)
  local heroNext = text(hero, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  heroNext:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -6)

  -- How you earn it --------------------------------------------------------
  local earnTop = -148
  heading(left, "HOW YOU EARN IT", 0, earnTop)
  local COL = { label = 0, worth = 200, count = 330, pts = 398 }   -- pts ends well inside the left column (it was clipped at 450)
  local hdrY = earnTop - 26
  for key, str in pairs({ worth = "worth", count = "you have", pts = "points" }) do
    local h = text(left, str, 10, C.labelDim.r, C.labelDim.g, C.labelDim.b)
    if key == "pts" then h:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, hdrY); h:SetJustifyH("RIGHT")
    else h:SetPoint("TOPLEFT", COL[key], hdrY) end
  end
  local earnRows = {}
  for i = 1, 12 do
    local y = hdrY - 18 - (i - 1) * 24
    local row = {}
    row.label = text(left, "", 11)
    row.label:SetPoint("TOPLEFT", COL.label, y)
    row.worth = text(left, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    row.worth:SetPoint("TOPLEFT", COL.worth, y)
    row.count = text(left, "", 11)
    row.count:SetPoint("TOPLEFT", COL.count, y)
    row.pts = text(left, "", 11, C.gold.r, C.gold.g, C.gold.b)
    row.pts:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, y); row.pts:SetJustifyH("RIGHT")
    -- Hover a row for what it is worth and how it adds up (the text is set when the tab refreshes).
    row.hit = CreateFrame("Frame", nil, left)
    row.hit:SetPoint("TOPLEFT", -4, y + 4)
    row.hit:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, y + 4)
    row.hit:SetHeight(22)
    row.hit:EnableMouse(true)
    row.hit:SetScript("OnEnter", function(self)
      if not self.tipTitle then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.tipTitle, 1, 0.82, 0)
      for _, ln in ipairs(self.tipLines or {}) do GameTooltip:AddLine(ln, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    row.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    earnRows[i] = row
  end
  local totalY = hdrY - 18 - 12 * 24 - 4
  local totalRule = left:CreateTexture(nil, "ARTWORK")
  totalRule:SetColorTexture(C.lineHi.r, C.lineHi.g, C.lineHi.b, 0.8)
  totalRule:SetPoint("TOPLEFT", 0, totalY + 2)
  totalRule:SetPoint("TOPRIGHT", 0, totalY + 2)
  totalRule:SetHeight(1)
  local totalLabel = text(left, "Total", 11, C.text.r, C.text.g, C.text.b)
  totalLabel:SetPoint("TOPLEFT", COL.label, totalY - 6)
  local totalPts = text(left, "", 12, C.gold.r, C.gold.g, C.gold.b)
  totalPts:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, totalY - 6); totalPts:SetJustifyH("RIGHT")
  local note = text(left, "Runs are the dungeon clears OutlawOS logged. The Bounty Hunter of the Month is picked by the officers each month.",
    10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  note:SetPoint("TOPLEFT", 0, totalY - 30)
  note:SetPoint("RIGHT", left, "RIGHT", 0, 0)
  note:SetWordWrap(true)
  local seals = text(left, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  seals:SetPoint("TOPLEFT", 0, totalY - 62)
  seals:SetPoint("RIGHT", left, "RIGHT", 0, 0)
  seals:SetWordWrap(true)

  -- The top ten ---------------------------------------------------------------
  local topY = totalY - 108
  heading(left, "MOST WANTED", 0, topY)
  local mode = "all"
  local modeBtns = {}
  local refresh
  for i, def in ipairs({ { "week", "This week" }, { "month", "This month" }, { "all", "All time" } }) do
    local b = CreateFrame("Button", nil, left)
    b:SetSize(72, 16)
    b:SetPoint("TOPRIGHT", left, "TOPRIGHT", -(i - 1) * 76, topY + 1)
    b.text = text(b, def[2], 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    b.text:SetPoint("RIGHT", 0, 0)
    b:SetScript("OnClick", function()
      mode = def[1]
      for k, o in pairs(modeBtns) do
        local on = (k == mode)
        o.text:SetTextColor(on and C.gold.r or C.textSoft.r, on and C.gold.g or C.textSoft.g, on and C.gold.b or C.textSoft.b)
      end
      if refresh then GuildOS:SafeCall(refresh) end
    end)
    modeBtns[def[1]] = b
  end
  modeBtns.all.text:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
  local topRows = {}
  for i = 1, 10 do
    local y = topY - 28 - (i - 1) * 22
    local row = {}
    row.bg = left:CreateTexture(nil, "BACKGROUND")
    row.bg:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.12)
    row.bg:SetPoint("TOPLEFT", -4, y + 3)
    row.bg:SetPoint("TOPRIGHT", 4, y + 3)
    row.bg:SetHeight(20)
    row.bg:Hide()
    row.n = text(left, "", 11, C.labelDim.r, C.labelDim.g, C.labelDim.b)
    row.n:SetPoint("TOPLEFT", 0, y)
    row.name = text(left, "", 11)
    row.name:SetPoint("TOPLEFT", 28, y)
    row.pts = text(left, "", 11, C.gold.r, C.gold.g, C.gold.b)
    row.pts:SetPoint("TOPLEFT", 250, y)
    row.title = text(left, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    row.title:SetPoint("TOPLEFT", 310, y)
    topRows[i] = row
  end
  local myPlace = text(left, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  myPlace:SetPoint("TOPLEFT", 0, topY - 28 - 10 * 22 - 4)

  -- The ladder ----------------------------------------------------------------
  heading(right, "THE LADDER", 0, 0)
  local ladderHint = text(right, "Every level is a step up the ladder. A new title every 3 levels, up to level 30: 3, 6, 9, 12, 15 and 18, then Kingpin at 21 and Kingpin II to IV at 24, 27 and 30.",
    10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  ladderHint:SetPoint("TOPLEFT", 0, -26)
  ladderHint:SetPoint("RIGHT", right, "RIGHT", 0, 0)
  ladderHint:SetWordWrap(true)
  local ladder = {}
  for i = 1, 30 do
    local y = -54 - (i - 1) * 24
    local row = {}
    row.bg = right:CreateTexture(nil, "BACKGROUND")
    row.bg:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.18)
    row.bg:SetPoint("TOPLEFT", -4, y + 3)
    row.bg:SetPoint("TOPRIGHT", 4, y + 3)
    row.bg:SetHeight(21)
    row.bg:Hide()
    row.lvl = text(right, "", 11)
    row.lvl:SetPoint("TOPLEFT", 4, y)
    row.need = text(right, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    row.need:SetPoint("TOPLEFT", 70, y)
    row.title = text(right, "", 11)
    row.title:SetPoint("TOPLEFT", 160, y)
    row.you = text(right, "", 11, C.gold.r, C.gold.g, C.gold.b)
    row.you:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, y)
    row.you:SetJustifyH("RIGHT")
    ladder[i] = row
  end

  -- Rewards and perks ------------------------------------------------------------
  local perks = CreateFrame("Frame", nil, content)
  perks:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -880)
  perks:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -880)
  perks:SetHeight(340)
  heading(perks, "REWARDS AND PERKS", 0, 0)
  local perkHint = text(perks, "Every title comes with a Discord role. From Most Wanted (level 12) it also shows as a colored tag at the start of your guild chat messages; turn that on in Settings > Chat and alerts > Notoriety title.",
    10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  perkHint:SetPoint("TOPLEFT", 0, -26)
  perkHint:SetPoint("RIGHT", perks, "RIGHT", 0, 0)
  perkHint:SetWordWrap(true)
  local perkRows = {}
  for i = 1, 11 do
    local y = -56 - (i - 1) * 24
    local row = {}
    row.bg = perks:CreateTexture(nil, "BACKGROUND")
    row.bg:SetColorTexture(C.gold.r, C.gold.g, C.gold.b, 0.18)
    row.bg:SetPoint("TOPLEFT", -4, y + 3)
    row.bg:SetPoint("TOPRIGHT", 4, y + 3)
    row.bg:SetHeight(21)
    row.bg:Hide()
    row.lvl = text(perks, "", 11)
    row.lvl:SetPoint("TOPLEFT", 4, y)
    row.tag = text(perks, "", 11)
    row.tag:SetPoint("TOPLEFT", 80, y)
    row.role = text(perks, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    row.role:SetPoint("TOPLEFT", 270, y)
    row.pts = text(perks, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    row.pts:SetPoint("TOPRIGHT", perks, "TOPRIGHT", -8, y)
    row.pts:SetJustifyH("RIGHT")
    row.hit = CreateFrame("Frame", nil, perks)
    row.hit:SetPoint("TOPLEFT", -4, y + 3)
    row.hit:SetPoint("TOPRIGHT", 4, y + 3)
    row.hit:SetHeight(21)
    row.hit:EnableMouse(true)
    row.hit:SetScript("OnEnter", function(self)
      if not self.tipTitle then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.tipTitle, 1, 0.82, 0)
      for _, ln in ipairs(self.tipLines or {}) do GameTooltip:AddLine(ln, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    row.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    perkRows[i] = row
  end
  local perkNote = text(perks, "Discord roles are given by the officers: ask in Discord once you reach a level. Stars mean Kingpin: one for Kingpin, up to four for Kingpin IV.",
    10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
  perkNote:SetPoint("TOPLEFT", 0, -56 - 11 * 24 - 8)
  perkNote:SetPoint("RIGHT", perks, "RIGHT", 0, 0)
  perkNote:SetWordWrap(true)

  -- Fill it ---------------------------------------------------------------
  refresh = function()
    local E = eko()
    if not (E and E.Notoriety and E.NotorietyLevel) then
      heroLevel:SetText("Notoriety is not available")
      heroTitle:SetText("")
      return
    end
    local me, level = MeFull(), UnitLevel("player") or 0
    local score, s, tips, rows = breakdown(E, me, level)
    local lvl, cur, nxt, frac = E:NotorietyLevel(score)
    local label = E:LevelLabel(score)
    local title = label:gsub("^Level %d+ ", "")

    local _, classFile = UnitClass("player")
    local flavor = E.Flavor and E:Flavor(classFile)
    heroLevel:SetText("Level " .. lvl)
    heroTitle:SetText(title .. (flavor and ("  ·  " .. flavor) or ""))
    if E.NextGoalHint then
      note:SetText("Runs are the dungeon clears OutlawOS logged; an alt's runs count for its main. Next: " .. E:NextGoalHint(me, level) .. ".")
    end
    heroPoints:SetText(("|cffffffff%d|r points"):format(score))
    bar:SetProgress(frac)
    if nxt then
      local nextTitle = E:LevelLabel(nxt):gsub("^Level %d+ ", "")
      heroNext:SetText(("%d more points to Level %d (%s)."):format(nxt - score, lvl + 1, nextTitle))
    else
      heroNext:SetText("You are at the top of the ladder. Nothing above " .. title .. ".")
    end

    for i, r in ipairs(rows) do
      local e = earnRows[i]
      e.label:SetText(r[1])
      e.worth:SetText(r[2])
      e.count:SetText(tostring(r[3] or 0))
      local tp = tips[i]
      e.hit.tipTitle = tp and tp[1] or r[1]
      e.hit.tipLines = tp and tp[2] or {}
      if i == 1 then e.hit.tipLines = { tp[2][1], tp[2][2], ("You have %d run%s counted."):format(r[3] or 0, (r[3] or 0) == 1 and "" or "s") } end
      e.pts:SetText(r[4] > 0 and ("+" .. r[4]) or (r[4] < 0 and tostring(r[4]) or "0"))
    end
    totalPts:SetText(tostring(score))
    local owned = E:Seals(me, level)
    seals:SetText(#owned > 0 and ("Seals earned: |cffffffff" .. table.concat(owned, ", ") .. "|r") or "No seals yet. Your first dungeon run earns First Blood.")

    -- ladder
    local steps = E.NOTORIETY_STEPS or {}
    local lastTitle
    for i, row in ipairs(ladder) do
      local need = steps[i]
      if need then
        local lab = E:LevelLabel(need)
        local t = lab:gsub("^Level %d+ ", "")
        row.lvl:SetText("Level " .. i)
        row.need:SetText(need .. " pts")
        row.title:SetText(t ~= lastTitle and t or "")
        lastTitle = t
        local done, here = i < lvl, i == lvl
        local ink = here and C.gold or (done and C.textSoft or C.labelDim)
        row.lvl:SetTextColor(ink.r, ink.g, ink.b)
        row.title:SetTextColor(ink.r, ink.g, ink.b)
        row.you:SetText(here and "you are here" or "")
        row.bg:SetShown(here)
      else
        row.lvl:SetText(""); row.need:SetText(""); row.title:SetText(""); row.you:SetText(""); row.bg:Hide()
      end
    end

    -- rewards and perks: one row per title, lowest first
    if E.NOTORIETY_TITLES and E.TitleStyle then
      local titles = {}
      for _, t in ipairs(E.NOTORIETY_TITLES) do table.insert(titles, 1, t) end
      for i, row in ipairs(perkRows) do
        local t = titles[i]
        if t then
          local hex, star = E:TitleStyle(t[1])
          local done, here = t[1] <= lvl, E:TitleOf(lvl) == t[2]
          local ink = here and C.gold or (done and C.textSoft or C.labelDim)
          row.lvl:SetText("Level " .. t[1]); row.lvl:SetTextColor(ink.r, ink.g, ink.b)
          local chatFrom = E.CHAT_TITLE_FROM or 12
          local CT = GuildOS.ChatTweaks
          local tIcon = CT and CT.TitleIcon and CT:TitleIcon(t[2], 16) or ""
          row.tag:SetText(t[1] >= chatFrom and ((tIcon ~= "" and (tIcon .. " ") or "") .. "|cff" .. hex .. star .. "<" .. t[2] .. ">|r") or "|cff777777no chat tag yet|r")
          row.role:SetText("Discord role: " .. t[2])
          row.pts:SetText(here and "you are here" or (done and "earned" or (((E.NOTORIETY_STEPS or {})[t[1]] or 0) .. " pts")))
          row.bg:SetShown(here)
          row.hit.tipTitle = t[2] .. "  (level " .. t[1] .. ")"
          row.hit.tipLines = {
            t[1] >= chatFrom and ("Chat tag: <" .. t[2] .. "> in color #" .. hex .. (star ~= "" and (", with " .. math.floor(#star / 3) .. " star" .. (math.floor(#star / 3) == 1 and "" or "s")) or "") .. ", at the start of your guild chat messages.")
              or ("No chat tag until Most Wanted (level " .. chatFrom .. ")."),
            "Discord role: " .. t[2] .. ", given by the officers.",
            t[1] == 1 and "Everyone starts here." or ("Reached at " .. ((E.NOTORIETY_STEPS or {})[t[1]] or 0) .. " points."),
          }
        else
          row.lvl:SetText(""); row.tag:SetText(""); row.role:SetText(""); row.pts:SetText(""); row.bg:Hide(); row.hit.tipTitle = nil
        end
      end
    end

    -- the top ten
    local board = E:NotorietyBoard()
    local function val(e) if mode == "month" then return e.monthGain or 0 elseif mode == "week" then return e.gain or 0 end return e.score end
    table.sort(board, function(a, b) local x, y = val(a), val(b); if x ~= y then return x > y end return a.name < b.name end)
    local place
    for i, e in ipairs(board) do if e.name == me then place = i break end end
    for i, row in ipairs(topRows) do
      local e = board[i]
      if e then
        local hex = e.m and e.m.class and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(e.m.class)
        if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
        row.n:SetText(i .. ".")
        row.name:SetText("|cff" .. hex .. e.name .. "|r")
        row.pts:SetText(mode == "all" and tostring(e.score) or ("+" .. val(e)))
        row.title:SetText(("Level %d %s"):format(e.level, e.title))
        row.bg:SetShown(e.name == me)
      else
        row.n:SetText(""); row.name:SetText(""); row.pts:SetText(""); row.title:SetText(""); row.bg:Hide()
      end
    end
    heroRank:SetText(place and ("#%d of %d members"):format(place, #board) or "")
    myPlace:SetText(place and place > 10 and ("You are #%d of %d."):format(place, #board) or "")
  end

  table.insert(ctx.refreshers, refresh)
  view:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
  GuildOS:SafeCall(refresh)
  return refresh
end
