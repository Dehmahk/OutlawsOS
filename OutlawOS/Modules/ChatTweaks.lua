----------------------------------------------------------------------
-- Guild OS - Chat Tweaks
-- Optional guild/officer chat annotations (class icon + level + alt tag),
-- added as a safe MESSAGE PREFIX (never modifies the author/name link).
-- Off by default. Cache refreshed on GUILD_ROSTER_UPDATE, never per line.
----------------------------------------------------------------------
local ChatTweaks = {}
GuildOS.ChatTweaks = ChatTweaks

ChatTweaks.DEFAULTS = {
    enabled   = true,
    guild     = true,
    officer   = true,
    classIcon = true,
    level     = true,
    altTag    = true,
    altShort  = false,   -- "[Floyd]" / "[M]" instead of "(alt of Floyd)" (#269)
    title     = false,   -- the Notoriety title, as <Kingpin>, after the level
    rank      = true,    -- a symbol for the guild ranks listed in RANK_ICON, and for the EKO roles in ROLE_ICON
}

-- The symbol of each guild rank, by the rank's name in the guild (English names). Guild Master has
-- its own medallion (Media/rank_gm.tga); GM Alt and Co-Guild Master get the crown; Officer has its own medallion (Media/rank_officer.tga); Raid Marshal has its own medallion (Media/rank_raidmarshal.tga);
-- Veteran Outlaw has its own medallion (Media/rank_vo.tga). Other ranks (Herald, Alter Ego, Outlaw, Recruit, and any rank not listed) get none.
ChatTweaks.RANK_ICON = {
    ["Guild Master"]      = "Interface\\AddOns\\OutlawOS\\Media\\rank_gm.tga",
    ["GM Alt"]            = "Interface\\AddOns\\OutlawOS\\Media\\rank_gmalt.tga",
    ["Co-Guild Master"]   = "Interface\\AddOns\\OutlawOS\\Media\\rank_cogm.tga",
    ["Officer"]           = "Interface\\AddOns\\OutlawOS\\Media\\rank_officer.tga",
    ["Raid Marshal"]      = "Interface\\AddOns\\OutlawOS\\Media\\rank_raidmarshal.tga",
    ["Veteran Outlaw"]    = "Interface\\AddOns\\OutlawOS\\Media\\rank_vo.tga",
}

-- The symbol of each EKO role, by the role's name in EKO.LEADERS. Recruiter has its own medallion
-- (Media/rank_recruiter.tga); Event Organizer has its own (Media/rank_eventorganizer.tga). Other roles get none.
ChatTweaks.ROLE_ICON = {
    ["Recruiter"]         = "Interface\\AddOns\\OutlawOS\\Media\\rank_recruiter.tga",
    ["Event Organizer"]   = "Interface\\AddOns\\OutlawOS\\Media\\rank_eventorganizer.tga",
    ["Mentor"]            = "Interface\\AddOns\\OutlawOS\\Media\\rank_mentor.tga",
}

-- The symbol beside each Notoriety title shown in guild chat (Most Wanted, level 12, and up).
local NOT_DIR = "Interface\\AddOns\\OutlawOS\\Media\\"
ChatTweaks.TITLE_ICON = {
    ["Most Wanted"]   = NOT_DIR .. "not_mostwanted.tga",
    ["Public Enemy"]  = NOT_DIR .. "not_publicenemy.tga",
    ["Outlaw Legend"] = NOT_DIR .. "not_outlawlegend.tga",
    ["Kingpin"]       = NOT_DIR .. "not_kingpin1.tga",
    ["Kingpin II"]    = NOT_DIR .. "not_kingpin2.tga",
    ["Kingpin III"]   = NOT_DIR .. "not_kingpin3.tga",
    ["Kingpin IV"]    = NOT_DIR .. "not_kingpin4.tga",
}

-- The inline icon for a Notoriety title ("" when it has none), for any screen that shows the title.
function ChatTweaks:TitleIcon(title, size)
    local tex = title and self.TITLE_ICON[title]
    if not tex then return "" end
    size = size or self.DEFAULT_ICON_SIZE
    return string.format("|T%s:%d:%d:0:0|t", tex, size, size)
end
-- The texture of a guild rank's or an EKO role's symbol (nil when it has none), for any screen.
function ChatTweaks:SymbolTexture(name)
    return name and (self.RANK_ICON[name] or self.ROLE_ICON[name]) or nil
end

local CLASS_TEX = "Interface\\WorldStateFrame\\Icons-Classes"

function ChatTweaks:Initialize()
    GuildOS.db.chatTweaks = GuildOS.db.chatTweaks or {}
    for k, v in pairs(self.DEFAULTS) do
        if GuildOS.db.chatTweaks[k] == nil then GuildOS.db.chatTweaks[k] = v end
    end
    -- One-time switch-on (1.37.15): annotations were off by default until 1.37.13, so settings
    -- saved before then stayed off. Turn them on once; after that the player's own choice stands.
    if not GuildOS.db.chatTweaks.defaultOnMigrated then
        GuildOS.db.chatTweaks.enabled = true
        GuildOS.db.chatTweaks.defaultOnMigrated = true
    end
    self._cache = {}

    local f = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(f, "GUILD_ROSTER_UPDATE")
    -- A pass over the whole roster: at most one every ROSTER_GAP seconds (issue #324).
    f:SetScript("OnEvent", function()
        GuildOS:Coalesce("chatTweaks", GuildOS.ROSTER_GAP, ChatTweaks.TimedRefresh)
    end)

    self:_RegisterFilters()
    self:_RegisterTests()
end

function ChatTweaks.TimedRefresh()
    local t = GuildOS.Perf:Start()
    ChatTweaks:_RefreshCache()
    GuildOS.Perf:Stop("roster chat cache", t)
end

function ChatTweaks:_RefreshCache()
    -- 1.53.12: each member's record is updated in place (and the ones who left dropped), instead of a new table
    -- per member on every pass: a 600-member roster made about 0.8 MB of garbage per pass.
    local cache = self._cache or {}
    local pass = (self._pass or 0) + 1
    self._pass = pass
    local roles = self._leaderRoles or {}
    wipe(roles)
    for _, l in ipairs((GuildOS.EKO and GuildOS.EKO.LEADERS) or {}) do roles[l.name] = l.role end
    self._leaderRoles = roles
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local name, rankName, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        if name then
            -- Split the roster name once; most entries already carry a realm suffix.
            local short, fullKey = GuildOS:RosterChatParts(name)
            local role = roles[short]
            -- A role the officers gave from the roster menu (Assign Event Organizer / Assign Recruiter) counts too.
            local assigned = GuildOS.AssignedRole and GuildOS:AssignedRole(short)
            if not role and (assigned == "Event Organizer" or assigned == "Recruiter") then role = assigned end
            if type(rankName) == "string" and rankName:lower() == "herald" then
                -- a Herald marked Mentor is always a Mentor; else a Recruiter or an Event Organizer
                if assigned == "Mentor" or not role then role = GuildOS:ShownRank(short, rankName) end
            end
            -- A Mentor (the Guild Master approved them) wears the book badge whatever their rank or other role.
            -- Reuse the role lookup above; AssignedRole resolves the EKO DB path each time.
            local mentor = assigned == "Mentor"
            -- 1.51.56: a Mentor wears their Mentor rank's own symbol (lantern to guiding star), not the one book.
            local mentorTex = (mentor or role == "Mentor") and GuildOS.Mentorship and GuildOS.Mentorship.RankTexture
                and GuildOS.Mentorship:RankTexture(short) or nil
            local e = cache[short]
            if not e then e = {}; cache[short] = e end
            e.classFile, e.level, e.rankName, e.role, e.mentor, e.mentorTex = classFile, level, rankName, role, mentor, mentorTex
            e.fullKey = fullKey
            e.pass = pass
        end
    end
    for k, e in pairs(cache) do
        if e.pass ~= pass then cache[k] = nil end
    end
    self._cache = cache
end

----------------------------------------------------------------------
-- Pure prefix building (unit-tested)
----------------------------------------------------------------------
-- Personal display choices (Settings > Chat and alerts). Icons were a fixed 18 pixels, taller than the chat font,
-- so a line with one stood taller than its neighbours; the default is now 12 and the size can be chosen.
ChatTweaks.ICON_SIZES = { 10, 12, 14, 18 }
ChatTweaks.DEFAULT_ICON_SIZE = 12
-- The alt and main name text: gray unless chosen otherwise.
ChatTweaks.ALT_COLORS = {
    { "Gray", "888888" }, { "White", "FFFFFF" }, { "Gold", "FFD700" }, { "Cyan", "40D0FF" },
    { "Green", "66DD66" }, { "Pink", "FF77C8" }, { "Orange", "FF9933" }, { "Red", "FF5555" },
}

function ChatTweaks:_IconSize(cfg)
    local n = tonumber(cfg and cfg.iconSize)
    if not n then return self.DEFAULT_ICON_SIZE end
    return math.max(8, math.min(18, math.floor(n)))
end

function ChatTweaks:_AltColor(cfg)
    local hex = cfg and cfg.altColor
    if type(hex) == "string" and hex:match("^%x%x%x%x%x%x$") then return hex end
    return "888888"
end

function ChatTweaks:_ClassIcon(classFile, size)
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
    if not c then return "" end
    size = size or self.DEFAULT_ICON_SIZE
    return string.format("|T%s:%d:%d:0:0:256:256:%d:%d:%d:%d|t",
        CLASS_TEX, size, size, c[1] * 256, c[2] * 256, c[3] * 256, c[4] * 256)
end

function ChatTweaks:_RankIcon(rankName, size)
    local tex = rankName and self.RANK_ICON[rankName]
    if not tex then return "" end
    size = size or self.DEFAULT_ICON_SIZE
    return string.format("|T%s:%d:%d:0:0|t", tex, size, size)
end

function ChatTweaks:_RoleIcon(role, size)
    local tex = role and self.ROLE_ICON[role]
    if not tex then return "" end
    size = size or self.DEFAULT_ICON_SIZE
    return string.format("|T%s:%d:%d:0:0|t", tex, size, size)
end

function ChatTweaks:_BuildPrefix(info, cfg)
    if not info then return "" end
    local parts = {}
    local size = self:_IconSize(cfg)
    -- Rank symbols are always on; there is no setting to turn them off.
    if info.rankName then
        local sym = self:_RankIcon(info.rankName, size)
        if sym ~= "" then parts[#parts + 1] = sym end
    end
    if info.role and not (info.role == "Mentor" and info.mentorTex) then
        local sym = self:_RoleIcon(info.role, size)
        if sym ~= "" then parts[#parts + 1] = sym end
    end
    if info.mentorTex then
        parts[#parts + 1] = string.format("|T%s:%d:%d:0:0|t", info.mentorTex, size, size)
    elseif info.mentor and info.role ~= "Mentor" then
        local sym = self:_RoleIcon("Mentor", size)
        if sym ~= "" then parts[#parts + 1] = sym end
    end
    -- Bounty Hunter of the Month: skull with a gold coin, only for this month's winner.
    if info.hunter then
        parts[#parts + 1] = string.format("|TInterface\\AddOns\\OutlawOS\\Media\\bounty_hunter.tga:%d:%d:0:0|t", size, size)
    end
    if cfg.classIcon and info.classFile then
        local ic = self:_ClassIcon(info.classFile, size)
        if ic ~= "" then parts[#parts + 1] = ic end
    end
    if cfg.level and info.level and info.level > 0 then
        parts[#parts + 1] = "[" .. info.level .. "]"
    end
    if cfg.title and info.title then
        local hex, star = "aaaaaa", ""
        local E = GuildOS.EKO
        if E and E.TitleStyle and info.notLevel then hex, star = E:TitleStyle(info.notLevel) end
        local tIcon = self.TITLE_ICON[info.title]
        local iconText = tIcon and string.format("|T%s:%d:%d:0:0|t", tIcon, size, size) or ""
        parts[#parts + 1] = iconText .. "|cff" .. hex .. star .. "<" .. info.title .. ">|r"
    end
    local color = self:_AltColor(cfg)
    if cfg.altTag and cfg.altShort then
        if info.shortTag then parts[#parts + 1] = "|cff" .. color .. info.shortTag .. "|r" end
    elseif cfg.altTag and info.altTag then
        parts[#parts + 1] = "|cff" .. color .. "(" .. info.altTag .. ")|r"
    end
    return table.concat(parts, " ")
end

----------------------------------------------------------------------
-- Chat filters (message-prefix only; returns false = keep line, modified)
----------------------------------------------------------------------
local RANK_ONLY = { rank = true }

-- A member's Notoriety title and level for the chat tag, worked out at most once a minute per name.
ChatTweaks._titleMemo = {}
function ChatTweaks:_NotorietyTitle(name, level)
    local now = GetTime and GetTime() or 0
    local hit = self._titleMemo[name]
    if hit and now - hit.at < 60 then return hit.title, hit.lvl end
    local E = GuildOS.EKO
    local title, lvl
    if E and E.Notoriety and E.NotorietyLevel and E.TitleOf then
        -- An alt shows its main's title: the runs count for the main.
        local main = E.MainOf and E:MainOf(name) or name
        local mm = main ~= name and E.Roster and E:Roster()[main]
        local ok, score = pcall(E.Notoriety, E, main, mm and mm.level or level)
        if ok and score then
            lvl = E:NotorietyLevel(score)
            title = E:TitleOf(lvl)
            -- Titles show in chat from Most Wanted (level 12) up.
            if lvl < (E.CHAT_TITLE_FROM or 12) then title = nil end
        end
    end
    self._titleMemo[name] = { at = now, title = title, lvl = lvl }
    return title, lvl
end

function ChatTweaks:_MakeFilter(key)
    return function(_, _, msg, author, ...)
        local cfg = GuildOS.db.chatTweaks
        if not cfg then return false end
        -- Rank symbols show no matter what: when the tweaks are off (or this channel is off),
        -- the line still gets its rank symbol and nothing else.
        if not cfg.enabled or cfg[key] == false then
            RANK_ONLY.iconSize = cfg.iconSize   -- the icon keeps the size chosen
            cfg = RANK_ONLY
        end
        local short = author and (author:match("^([^-]+)") or author)
        local cached = short and ChatTweaks._cache[short]
        if not cached then return false end
        local info = {
            classFile = cached.classFile,
            level     = cached.level,
            rankName  = cached.rankName,
            role      = cached.role,
            mentor    = cached.mentor,
            hunter    = (GuildOS.EKO and GuildOS.EKO.IsHunterNow and GuildOS.EKO:IsHunterNow(short)) or false,
            altTag    = (GuildOS.GetAltTag and cached.fullKey) and GuildOS:GetAltTag(cached.fullKey) or nil,
            shortTag  = (cfg.altShort and GuildOS.AltRoster and cached.fullKey) and GuildOS.AltRoster:ShortTag(cached.fullKey) or nil,
        }
        if cfg.title and short then
            local t, lvl = ChatTweaks:_NotorietyTitle(short, cached.level)
            info.title, info.notLevel = t, lvl
        end
        local prefix = ChatTweaks:_BuildPrefix(info, cfg)
        if prefix == "" then return false end
        return false, prefix .. " " .. msg, author, ...
    end
end

function ChatTweaks:_RegisterFilters()
    if not ChatFrame_AddMessageEventFilter then return end
    ChatFrame_AddMessageEventFilter("CHAT_MSG_GUILD", self:_MakeFilter("guild"))
    ChatFrame_AddMessageEventFilter("CHAT_MSG_OFFICER", self:_MakeFilter("officer"))
end

----------------------------------------------------------------------
-- Self-tests
----------------------------------------------------------------------
function ChatTweaks:_RegisterTests()
    if not GuildOS.SelfTest then return end
    local S = GuildOS.SelfTest
    local cfg = { classIcon = true, level = true, altTag = true }
    S:Register("chattweaks.level", function()
        local p = ChatTweaks:_BuildPrefix({ level = 70 }, cfg)
        if not p:find("[70]", 1, true) then return false, p end
        return true
    end)
    S:Register("chattweaks.alttag", function()
        local p = ChatTweaks:_BuildPrefix({ altTag = "alt of Main" }, cfg)
        if not p:find("alt of Main", 1, true) then return false, p end
        return true
    end)
    S:Register("chattweaks.rank", function()
        local rcfg = { rank = true }
        local p = ChatTweaks:_BuildPrefix({ rankName = "Guild Master" }, rcfg)
        if p == "" or not p:find("rank_gm.tga", 1, true) then return false, p end
        if ChatTweaks:_BuildPrefix({ rankName = "Recruit" }, rcfg) ~= "" then return false, "Recruit has a symbol" end
        return true
    end)
    S:Register("chattweaks.role", function()
        local p = ChatTweaks:_BuildPrefix({ rankName = "Herald", role = "Recruiter" }, { rank = true })
        if not p:find("rank_recruiter.tga", 1, true) or p:find("MainTankIcon", 1, true) then return false, p end
        if ChatTweaks:_BuildPrefix({ rankName = "Herald" }, { rank = true }) ~= "" then return false, "Herald has a symbol" end
        if ChatTweaks:_BuildPrefix({ role = "Officer" }, { rank = true }) ~= "" then return false, "Officer role has a symbol" end
        if not ChatTweaks:_BuildPrefix({ role = "Event Organizer" }, { rank = true }):find("rank_eventorganizer.tga", 1, true) then return false, "Event Organizer has no symbol" end
        return true
    end)
    S:Register("chattweaks.off", function()
        local p = ChatTweaks:_BuildPrefix({ level = 70 }, { level = false })
        if p ~= "" then return false, "toggles off => empty" end
        return true
    end)
    S:Register("chattweaks.nil_info", function()
        if ChatTweaks:_BuildPrefix(nil, cfg) ~= "" then return false end
        return true
    end)
end
