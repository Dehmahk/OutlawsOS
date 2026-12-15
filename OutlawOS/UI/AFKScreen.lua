----------------------------------------------------------------------
-- OutlawOS - AFK screen
-- When you go AFK this covers the screen with the guild's banner, a clock and how long you have been
-- away, this week's Bounty Board and raffle, the guild chat you are missing and the latest guild news
-- (promotions, joins, level milestones and guild achievements). Click, press a key or move to come back.
-- Also: your mentions and whispers while away, Bounty Board and raffle bars, the next guild event, the
-- guild leaders online, a rotating tip, a fade in and out, and a dimmer mode for late nights and long AFKs.
-- /eko afkscreen turns it off or on, /eko afkscreen test shows it without going AFK,
-- /eko afkscreen test night previews the dim mode, /eko afkscreen dim turns the dimming off or on.
----------------------------------------------------------------------
local AFK = {}
GuildOS.AFKScreen = AFK
AFK.Z1 = function() return false end
AFK.Z2, AFK.Z3, AFK.Z4, AFK.Z5, AFK.Z6 = function() end, function() end, function() end, function() end, function() end

local UI = GuildOS.UI
local C  = GuildOS.Colors
local WHITE = "Interface\\Buttons\\WHITE8x8"
local EMBLEM = "Interface\\AddOns\\OutlawOS\\Media\\emblem.tga"

local CHAT_KEEP  = 40   -- guild chat lines remembered
local CHAT_SHOWN = 14   -- lines on the screen
local NEWS_SHOWN = 16
local PANEL_H = 380
local BODY_W, BODY_H = 1272, 740
local INBOX_KEEP = 50
local INBOX_ROWS = 7
local DIM_ALPHA = 0.72
local DIM_AFTER = 1800   -- seconds AFK before the screen dims on its own
local FADE_TIME = 0.8   -- seconds to fade in and out

local function now() return GetServerTime and GetServerTime() or time() end
local function short(name) if type(name) ~= "string" then return nil end return name:match("^([^-]+)") or name end

local function db()
    local E = GuildOS.EKO
    return E and E.DB and E:DB() or nil
end

----------------------------------------------------------------------
-- Eastern time, without a time zone library (the Bounty Board and raffle run on ET)
----------------------------------------------------------------------
local function daysFromCivil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

local function dow(days) return (days + 4) % 7 end   -- 0 = Sunday

local function etOffset(t)
    local y = date("!*t", t).year
    local d1 = dow(daysFromCivil(y, 3, 1))
    local second = 1 + (7 - d1) % 7 + 7
    local startUTC = daysFromCivil(y, 3, second) * 86400 + 7 * 3600     -- 2 AM EST
    local n1 = dow(daysFromCivil(y, 11, 1))
    local firstNov = 1 + (7 - n1) % 7
    local endUTC = daysFromCivil(y, 11, firstNov) * 86400 + 6 * 3600    -- 2 AM EDT
    if t >= startUTC and t < endUTC then return -4 * 3600 end
    return -5 * 3600
end

-- Sunday 8 PM ET of this week (the Bounty Board closes) as a server time, and whether it already passed.
local function boardClose(t)
    local off = etOffset(t)
    local et = t + off
    local td = date("!*t", et)
    local midnight = et - (td.hour * 3600 + td.min * 60 + td.sec)
    local toSun = (1 - td.wday) % 7
    local closeShifted = midnight + toSun * 86400 + 20 * 3600
    return closeShifted - off
end

local function dur(sec)
    sec = math.max(0, math.floor(sec))
    if sec >= 86400 then return string.format("%dd %dh", math.floor(sec / 86400), math.floor((sec % 86400) / 3600)) end
    if sec >= 3600 then return string.format("%dh %dm", math.floor(sec / 3600), math.floor((sec % 3600) / 60)) end
    if sec >= 60 then return string.format("%dm %ds", math.floor(sec / 60), sec % 60) end
    return string.format("%ds", sec)
end

local function gold(p)
    p = tonumber(p) or 0
    if p >= 1 then return string.format("%gg", p) end
    return string.format("%ds", math.floor(p * 100 + 0.5))
end

----------------------------------------------------------------------
-- What the screen remembers: guild chat, mentions, whispers, achievements and level milestones
-- (kept while you play, shown while you are away)
----------------------------------------------------------------------
local chat = {}
local inbox = {}        -- mentions and whispers: { t, kind = "mention" | "whisper", who, msg }
local achieves = {}     -- guild achievements: { ts, text }
local levelUps = {}     -- level milestones seen on the roster: { ts, name, level }

local function clean(text)
    text = tostring(text or "")
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    text = text:gsub("|r", "")
    text = text:gsub("|T.-|t", "")
    return text
end

local function secret(...)
    return GuildOS.Compat and GuildOS.Compat.IsSecret and GuildOS.Compat.IsSecret(...)
end

local chatEv = CreateFrame("Frame")
chatEv:RegisterEvent("CHAT_MSG_GUILD")
chatEv:SetScript("OnEvent", function(_, _, msg, author)
    local ok = pcall(function()
        if secret(msg, author) then return end
        if type(msg) ~= "string" or msg == "" then return end
        chat[#chat + 1] = { t = now(), who = short(author) or "?", msg = msg }
        while #chat > CHAT_KEEP do table.remove(chat, 1) end
    end)
    if ok and AFK.frame and AFK.frame:IsShown() then AFK:RefreshChat() end
end)

local function addInbox(kind, who, msg)
    inbox[#inbox + 1] = { t = now(), kind = kind, who = who or "?", msg = clean(msg) }
    while #inbox > INBOX_KEEP do table.remove(inbox, 1) end
    if AFK.frame and AFK.frame:IsShown() then AFK:RefreshInbox() end
end

-- Your name in guild or officer chat, a whisper to you, or a guild achievement.
local inboxEv = CreateFrame("Frame")
for _, name in ipairs({ "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_GUILD_ACHIEVEMENT" }) do
    pcall(inboxEv.RegisterEvent, inboxEv, name)
end
inboxEv:SetScript("OnEvent", function(_, event, msg, author)
    pcall(function()
        if secret(msg, author) then return end
        if type(msg) ~= "string" or msg == "" then return end
        local me = UnitName("player") or ""
        if event == "CHAT_MSG_GUILD_ACHIEVEMENT" then
            achieves[#achieves + 1] = { ts = now(), text = clean(msg) }
            while #achieves > 30 do table.remove(achieves, 1) end
        elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
            addInbox("whisper", clean(short(author) or "?"), msg)
        else
            if short(author) == short(me) then return end
            local first = me:match("^%S+")
            if not first or #first < 3 then return end
            local pat = "%f[%a]" .. first:lower():gsub("%p", "%%%0") .. "%f[%A]"
            if msg:lower():find(pat) then
                addInbox("mention", short(author) or "?", msg)
            end
        end
    end)
end)

-- Level milestones: the roster is read when it updates; a guildmate who crossed a multiple of ten, or the
-- level cap, since the last read gets a line in the news. The first read only learns who is what level.
local lastLevel, seeded, lastScan = {}, false, 0
local function scanRoster()
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    local cap = GuildOS.Client and GuildOS.Client.maxLevel or 60
    for i = 1, total do
        local nm, _, _, level = GetGuildRosterInfo(i)
        local key = short(nm)
        level = tonumber(level)
        if key and level then
            local old = lastLevel[key]
            if seeded and old and level > old
                and (math.floor(level / 10) > math.floor(old / 10) or (level >= cap and old < cap)) then
                levelUps[#levelUps + 1] = { ts = now(), name = key, level = level }
                while #levelUps > 30 do table.remove(levelUps, 1) end
            end
            lastLevel[key] = level
        end
    end
    seeded = true
end
local rosterEv = CreateFrame("Frame")
rosterEv:RegisterEvent("GUILD_ROSTER_UPDATE")
rosterEv:SetScript("OnEvent", function()
    if GetTime() - lastScan < 15 then return end
    lastScan = GetTime()
    pcall(scanRoster)
end)

----------------------------------------------------------------------
-- The screen
----------------------------------------------------------------------
local function panel(parent, title, w, h)
    local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    p:SetSize(w, h)
    p:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    p:SetBackdropColor(0.08, 0.06, 0.04, 0.82)
    p:SetBackdropBorderColor(C.gold.r * 0.6, C.gold.g * 0.6, C.gold.b * 0.6, 1)
    local t = UI:CreateText(p, title, 12, C.gold.r, C.gold.g, C.gold.b)
    t:SetPoint("TOPLEFT", 12, -10)
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetTexture(WHITE)
    line:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.35)
    line:SetPoint("TOPLEFT", 12, -28)
    line:SetPoint("TOPRIGHT", -12, -28)
    line:SetHeight(1)
    p.title, p.line = t, line
    return p
end

local function lines(p, count, firstY, step, size)
    local out = {}
    for i = 1, count do
        local fs = UI:CreateText(p, "", size or 12, C.text.r, C.text.g, C.text.b)
        fs:SetPoint("TOPLEFT", 12, -(firstY + (i - 1) * step))
        fs:SetPoint("RIGHT", p, "RIGHT", -12, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        out[i] = fs
    end
    return out
end

-- A thin progress bar with its words inside.
local function makeBar(parent, w, h)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints(b)
    b.bg:SetColorTexture(0.2, 0.15, 0.08, 0.9)
    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.fill:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.fill:SetColorTexture(C.gold.r * 0.85, C.gold.g * 0.7, C.gold.b * 0.3, 0.8)
    b.text = UI:CreateText(b, "", 10, 1, 1, 1)
    b.text:SetPoint("CENTER", 0, 0)
    b.w = w
    function b:Set(frac, label)
        frac = math.max(0, math.min(1, frac or 0))
        if frac <= 0.005 then self.fill:Hide() else self.fill:Show(); self.fill:SetWidth(math.max(1, self.w * frac)) end
        self.text:SetText(label or "")
    end
    return b
end

local function plural(n, word) return string.format("%d %s%s", n, word, n == 1 and "" or "s") end

-- The Outlaw look (the AFK screen mockup): a night castle behind everything, the emblem with its glow, the guild
-- name, clock and date in the serif; each panel in the ornate frame with an icon on its title; This Week with
-- an icon per section; the Guild News on parchment with an icon per line; and the tip between two gold rules.
local NEWS_ICONS = {
    { "raid sign", "Interface\\Icons\\INV_Sword_27" }, { "notoriety", "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
    { "joined", "Interface\\Icons\\INV_Misc_GroupNeedMore" }, { "promoted", "Interface\\Icons\\INV_Crown_01" },
    { "celebrates", "Interface\\Icons\\INV_Misc_Gift_01" }, { "attunement", "Interface\\Icons\\INV_Misc_Key_03" },
    { "level", "Interface\\Icons\\Spell_Holy_SurgeOfLight" }, { "achievement", "Interface\\Icons\\INV_Misc_Ribbon_01" },
}
local function newsIcon(text)
    local plain = (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    for _, e in ipairs(NEWS_ICONS) do if plain:find(e[1], 1, true) then return e[2] end end
    return "Interface\\Icons\\INV_Scroll_03"
end
-- On parchment the gold and orange names would wash out: they are inked darker.
local function inkNews(text)
    return ((text or ""):gsub("|cffe0b450", "|cff7a2e08"):gsub("|cffff9a3c", "|cff8a1e00"):gsub("|cff9a8a6a", "|cff6a5434"))
end

local function artify(f, body, left, mid, right, em)
    local Art = GuildOS.Art
    local CREAM, IVORY, HEAD, GOLDT = { 0.98, 0.94, 0.85 }, { 0.93, 0.90, 0.83 }, { 0.98, 0.86, 0.58 }, { 0.95, 0.78, 0.40 }
    local INK, INK2 = { 0.22, 0.14, 0.06 }, { 0.36, 0.24, 0.11 }
    -- The night castle, cut to the screen's shape so it is never stretched.
    f.bg:SetTexture(Art.Tex("afk_backdrop")); f.bg:SetVertexColor(1, 1, 1, 1)
    local function cover()
        local w, h = f:GetWidth() or 1920, f:GetHeight() or 1080
        if w < 10 or h < 10 then return end
        local a = w / h
        if a < 2 then local u = a / 2; f.bg:SetTexCoord(0.5 - u / 2, 0.5 + u / 2, 0, 1)
        else local v = 2 / a; f.bg:SetTexCoord(0, 1, 0.5 - v / 2, 0.5 + v / 2) end
    end
    f:HookScript("OnSizeChanged", cover); f:HookScript("OnShow", cover); cover()
    -- Header
    em:SetSize(128, 128)
    local glow = body:CreateTexture(nil, "BACKGROUND"); glow:SetTexture(Art.Tex("mb_glow")); glow:SetSize(520, 200)
    glow:SetPoint("CENTER", em, "CENTER", 0, -6); glow:SetAlpha(0.55); glow:SetBlendMode("ADD")
    Art.SetSerif(f.guild, 40, "", "serifBold"); f.guild:SetTextColor(0.96, 0.86, 0.62); f.guild:SetShadowOffset(2, -2); f.guild:SetShadowColor(0, 0, 0, 1)
    Art.SetSerif(f.me, 20, "", "serif"); f.me:SetTextColor(GOLDT[1], GOLDT[2], GOLDT[3])
    for side = -1, 1, 2 do
        local r = body:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.85, 0.66, 0.30, 0.6); r:SetSize(110, 1)
        if side < 0 then r:SetPoint("RIGHT", f.me, "LEFT", -16, 0) else r:SetPoint("LEFT", f.me, "RIGHT", 16, 0) end
        local d = body:CreateTexture(nil, "ARTWORK"); d:SetColorTexture(0.90, 0.72, 0.35, 0.9); d:SetSize(5, 5)
        if side < 0 then d:SetPoint("CENTER", r, "LEFT", 0, 0) else d:SetPoint("CENTER", r, "RIGHT", 0, 0) end
    end
    Art.SetSerif(f.clock, 76, "", "serifBold"); f.clock:SetTextColor(CREAM[1], CREAM[2], CREAM[3]); f.clock:SetShadowOffset(2, -2); f.clock:SetShadowColor(0, 0, 0, 1)
    Art.SetSerif(f.away, 21, "", "serif"); f.away:SetTextColor(IVORY[1], IVORY[2], IVORY[3])
    Art.SetSerif(f.online, 18, "", "serif"); f.online:SetTextColor(IVORY[1], IVORY[2], IVORY[3])
    f.online:ClearAllPoints(); f.online:SetPoint("BOTTOM", mid, "TOP", 14, 14)
    local oic = body:CreateTexture(nil, "ARTWORK"); oic:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore"); oic:SetSize(22, 22)
    oic:SetTexCoord(0.08, 0.92, 0.08, 0.92); oic:SetPoint("RIGHT", f.online, "LEFT", -8, 0)
    -- Panels: the ornate frame behind each, its title in the serif with an icon.
    local ICON = { [left] = "Interface\\Icons\\Ability_DualWield", [mid] = "Interface\\Icons\\INV_Letter_15", [right] = "Interface\\Icons\\INV_Scroll_03" }
    for _, p in ipairs({ left, mid, right }) do
        p:SetBackdropColor(0, 0, 0, 0); p:SetBackdropBorderColor(0, 0, 0, 0)
        local o = Art.Ornate(body, 24); o:SetAllPoints(p); o:SetFrameLevel(math.max(0, p:GetFrameLevel() - 1))
        local ic = p:CreateTexture(nil, "ARTWORK"); ic:SetTexture(ICON[p]); ic:SetSize(28, 28); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); ic:SetPoint("TOPLEFT", 16, -11)
        Art.SetSerif(p.title, 22, "", "serifBold"); p.title:SetTextColor(HEAD[1], HEAD[2], HEAD[3])
        p.title:ClearAllPoints(); p.title:SetPoint("LEFT", ic, "RIGHT", 10, 0)
        p.line:ClearAllPoints(); p.line:SetPoint("TOPLEFT", 14, -46); p.line:SetPoint("TOPRIGHT", -14, -46)
    end
    -- This Week: an icon for each section, titles in the serif, the text beside the icons.
    f.leftTop, f.leftX = 56, 70
    local SECT = { [f.boardTitle] = { "Interface\\Icons\\Ability_DualWield", "Bounty Board" },
        [f.raffleTitle] = { "Interface\\Icons\\INV_Box_02", "Sunday Raffle" },
        [f.eventTitle] = { "Interface\\Icons\\INV_Misc_Film_01", "Next Guild Event" },
        [f.notTitle] = { "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", "Your Notoriety" },
        [f.goalsTitle] = { "Interface\\Icons\\INV_BannerPVP_02", "Guild Goals" } }
    f.titleText = { notoriety = "Your Notoriety", goals = "Guild Goals" }
    for _, it in ipairs(f.leftItems) do
        if it.kind == "title" then
            local d = SECT[it.fs]
            Art.SetSerif(it.fs, 18, "", "serifBold"); it.fs:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
            if d then
                it.fs:SetText(d[2])
                local ic = left:CreateTexture(nil, "ARTWORK"); ic:SetTexture(d[1]); ic:SetSize(42, 42); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                it.icon = ic
            end
        elseif it.fs then
            Art.RefFont(it.fs, 14); it.fs:SetTextColor(IVORY[1], IVORY[2], IVORY[3])
        elseif it.bar then
            local b = it.bar
            b:SetHeight(12)
            b.bg:SetColorTexture(0.02, 0.03, 0.05, 1)
            b.fill:SetColorTexture(0.86, 0.62, 0.20, 1)
            Art.RefFont(b.text, 11)
        end
    end
    -- Guild news on parchment, inked, with an icon per line.
    local parch = right:CreateTexture(nil, "BACKGROUND", nil, 2); parch:SetTexture(Art.Tex("parchment_clean"))
    parch:SetPoint("TOPLEFT", 10, -52); parch:SetPoint("BOTTOMRIGHT", -10, 10)
    f.newsMax = 12
    f.newsIcon = {}
    for i = 1, #f.news do
        local y = 60 + (i - 1) * 37
        local ic = right:CreateTexture(nil, "ARTWORK"); ic:SetSize(22, 22); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        ic:SetPoint("TOPLEFT", 22, -(y + 4)); f.newsIcon[i] = ic
        f.news[i]:ClearAllPoints(); f.news[i]:SetPoint("TOPLEFT", 54, -(y + 7)); f.news[i]:SetPoint("RIGHT", right, "RIGHT", -104, 0)
        Art.RefFont(f.news[i], 15); f.news[i]:SetTextColor(INK[1], INK[2], INK[3]); f.news[i]:SetShadowOffset(0, 0)
        f.newsAge[i]:ClearAllPoints(); f.newsAge[i]:SetPoint("TOPRIGHT", right, "TOPRIGHT", -24, -(y + 8))
        Art.RefFont(f.newsAge[i], 14); f.newsAge[i]:SetTextColor(INK2[1], INK2[2], INK2[3]); f.newsAge[i]:SetShadowOffset(0, 0)
        if i > f.newsMax then f.news[i]:Hide(); f.newsAge[i]:Hide(); ic:Hide() end
        if i <= f.newsMax and i > 1 then
            local sep = right:CreateTexture(nil, "ARTWORK"); sep:SetColorTexture(0.35, 0.22, 0.08, 0.25); sep:SetHeight(1)
            sep:SetPoint("TOPLEFT", 18, -(y - 1)); sep:SetPoint("TOPRIGHT", -18, -(y - 1))
        end
    end
    f.artPanels = { left, mid, right }
    f.emblemRegion = em
    -- The mentions badge and the tip.
    Art.RefFont(f.badge.text, 14)
    Art.SetSerif(f.tip, 19, "", "serif"); f.tip:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
    f.tip:ClearAllPoints(); f.tip:SetPoint("BOTTOM", body, "BOTTOM", 16, 30)
    local tic = body:CreateTexture(nil, "ARTWORK"); tic:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"); tic:SetSize(30, 30)
    tic:SetPoint("RIGHT", f.tip, "LEFT", -10, 0)
    Art.SetSerif(f.hint, 15, "", "italic"); f.hint:SetTextColor(GOLDT[1], GOLDT[2], GOLDT[3])
    for side = -1, 1, 2 do
        local r = body:CreateTexture(nil, "ARTWORK"); r:SetColorTexture(0.85, 0.66, 0.30, 0.45); r:SetHeight(1)
        if side < 0 then r:SetPoint("LEFT", body, "BOTTOMLEFT", 20, 44); r:SetPoint("RIGHT", tic, "LEFT", -20, 0)
        else r:SetPoint("RIGHT", body, "BOTTOMRIGHT", -20, 44); r:SetPoint("LEFT", f.tip, "RIGHT", 20, 0) end
    end
end

----------------------------------------------------------------------
-- Winter Veil: the snowy castle, frosted panels, and snow that falls and piles up the longer you are away
----------------------------------------------------------------------
local VEILM = "Interface\\AddOns\\OutlawOS\\Media\\Veil\\"
local ICE_TW, ICE_TH = 192, 24        -- one tile of veil_icicles (512x64), scaled down
local DRIFT_TW, DRIFT_TH = 512, 32    -- one tile of snow_drift (1024x64) at half size
local FLAKES = 70
local SNOWMAN_AT, SCARF_AT, PATIENT_AT = 600, 1200, 1380   -- seconds away: the snowman, his scarf, the Patient Watcher keepsake (the game logs you out after 30 idle minutes, 5 of them before AFK starts)
local PILE_MIN, PILE_MAX, PILE_FULL = 12, 84, 1200   -- the pile grows to about a quarter of the screen height (PILE_MAX is the floor for tiny screens)   -- pile height in pixels; seconds away until it is full

local function winterOn(opts)
    if opts and opts.winter then return true end
    local A = GuildOS.Ambience
    if not (A and A.Running) then return false end
    local ok, id = pcall(A.Running, A)
    return ok and id == "winterveil"
end

local function tiles(parent, tex, tw, th, w, layer, sub)
    local out = {}
    for i = 1, math.max(1, math.ceil(w / tw)) do
        local t = parent:CreateTexture(nil, layer, nil, sub or 0)
        t:SetTexture(tex); t:SetSize(math.min(tw, w - (i - 1) * tw), th)
        t:SetTexCoord(0, math.min(tw, w - (i - 1) * tw) / tw, 0, 1)
        out[i] = t
    end
    return out
end

local function buildWinterDecor(f)
    local W = { panels = {} }
    for _, p in ipairs(f.artPanels or {}) do
        local d = CreateFrame("Frame", nil, p)
        d:SetAllPoints(p); d:SetFrameLevel(p:GetFrameLevel() + 6); d:EnableMouse(false)
        local w = math.max(100, p:GetWidth() or 430)
        local tint = d:CreateTexture(nil, "BACKGROUND"); tint:SetAllPoints(d); tint:SetColorTexture(0.55, 0.75, 1, 0.05)
        for i, t in ipairs(tiles(d, VEILM .. "veil_icicles", ICE_TW, ICE_TH, w, "OVERLAY", 1)) do
            t:SetPoint("TOPLEFT", d, "TOPLEFT", (i - 1) * ICE_TW, -2)
        end
        for i, t in ipairs(tiles(d, VEILM .. "snow_drift", DRIFT_TW, DRIFT_TH, w, "OVERLAY", 2)) do
            t:SetPoint("TOPLEFT", d, "TOPLEFT", (i - 1) * DRIFT_TW, 17)
        end
        for i, pt in ipairs({ "BOTTOMLEFT", "BOTTOMRIGHT" }) do
            local fr = d:CreateTexture(nil, "OVERLAY", nil, 1); fr:SetTexture(VEILM .. "veil_frost"); fr:SetSize(110, 110)
            fr:SetPoint(pt, d, pt, 0, 0); fr:SetAlpha(0.7)
            if i == 2 then fr:SetTexCoord(1, 0, 0, 1) end
        end
        W.panels[#W.panels + 1] = d
    end
    -- the snowfall and the pile, over everything but never in the way of the mouse
    local sf = CreateFrame("Frame", nil, f)
    sf:SetAllPoints(f); sf:SetFrameLevel(f:GetFrameLevel() + 300); sf:EnableMouse(false)
    local sw = 2200   -- wide enough for any screen; extra tiles are off-screen
    local back = tiles(sf, VEILM .. "snow_drift", DRIFT_TW, DRIFT_TH, sw, "ARTWORK", 0)
    for _, t in ipairs(back) do t:SetVertexColor(0.62, 0.72, 0.9); t:SetAlpha(0.85) end
    local base = sf:CreateTexture(nil, "ARTWORK", nil, 1); base:SetColorTexture(0.72, 0.8, 0.94, 1)
    base:SetPoint("BOTTOMLEFT", sf, "BOTTOMLEFT", 0, 0); base:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 0, 0); base:SetHeight(1)
    local front = tiles(sf, VEILM .. "snow_drift", DRIFT_TW, DRIFT_TH, sw, "ARTWORK", 2)
    W.sf, W.back, W.base, W.front, W.flakes = sf, back, base, front, {}
    -- the snowman: rises from the pile after 10 minutes away, a scarf at 20
    local BALL = "Interface\\AddOns\\OutlawOS\\Media\\egg_ball"
    local sm = CreateFrame("Frame", nil, sf); sm:SetSize(60, 110); sm:Hide(); sm:EnableMouse(false)
    local function ball(sz, y) local t = sm:CreateTexture(nil, "ARTWORK", nil, 0); t:SetTexture(BALL); t:SetSize(sz, sz); t:SetPoint("BOTTOM", sm, "BOTTOM", 0, y) end
    local function dot(w2, h2, x, y, r, g, b)
        local t = sm:CreateTexture(nil, "ARTWORK", nil, 1); t:SetColorTexture(r, g, b, 1); t:SetSize(w2, h2); t:SetPoint("CENTER", sm, "BOTTOM", x, y)
        return t
    end
    ball(50, 0); ball(38, 36); ball(28, 66)
    dot(3, 3, -5, 83, 0.05, 0.05, 0.08); dot(3, 3, 5, 83, 0.05, 0.05, 0.08)
    dot(11, 3, 9, 78, 0.95, 0.45, 0.1)
    for i = 1, 3 do dot(3, 3, 0, 36 + 8 + i * 8, 0.1, 0.1, 0.14) end
    W.scarf = { dot(32, 7, 0, 64, 0.8, 0.12, 0.14), dot(7, 18, 10, 56, 0.8, 0.12, 0.14) }
    for _, t in ipairs(W.scarf) do t:Hide() end
    W.sm = sm
    -- digging in the pile: a hole and the little thing that pops out (a pool, reused)
    W.digs = {}
    for i = 1, 8 do
        local hole = sf:CreateTexture(nil, "ARTWORK", nil, 3); hole:SetTexture(VEILM .. "snow_dot"); hole:SetVertexColor(0.16, 0.22, 0.4); hole:Hide()
        local item = sf:CreateTexture(nil, "OVERLAY", nil, 4); item:SetTexCoord(0.08, 0.92, 0.08, 0.92); item:Hide()
        W.digs[i] = { hole = hole, item = item }
    end
    W.digSpark = sf:CreateTexture(nil, "OVERLAY", nil, 5); W.digSpark:SetTexture("Interface\\AddOns\\OutlawOS\\Media\\ks_pop_spark"); W.digSpark:SetBlendMode("ADD"); W.digSpark:Hide()
    for i = 1, FLAKES do
        local t = sf:CreateTexture(nil, "OVERLAY", nil, 3)
        local big = math.random() < 0.2
        t:SetTexture(VEILM .. (big and "snow_flake" or "snow_dot"))
        local sz = big and math.random(14, 22) or math.random(4, 10)
        t:SetSize(sz, sz); t:SetAlpha(big and 0.8 or 0.55 + math.random() * 0.4)
        W.flakes[i] = { t = t, sz = sz, a = big and 0.8 or 0.55, tex = VEILM .. (big and "snow_flake" or "snow_dot"), x = 0, y = 0, vy = (big and 26 or 18) + math.random() * (big and 28 or 36),
            sway = 8 + math.random() * 22, freq = 0.4 + math.random() * 0.9, ph = math.random() * 6.28, big = big }
    end
    return W
end

-- Lay the pile at a height (pixels).
local function setPile(W, h)
    W.pileH = h
    W.base:SetHeight(math.max(0.01, h - 28))
    for i, t in ipairs(W.front) do t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", W.sf, "BOTTOMLEFT", (i - 1) * DRIFT_TW, h - 30) end
    for i, t in ipairs(W.back) do t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", W.sf, "BOTTOMLEFT", (i - 1) * DRIFT_TW - 230, h - 18) end
    W.sm:ClearAllPoints(); W.sm:SetPoint("BOTTOM", W.sf, "BOTTOMLEFT", 150, h - 24)
end

local DIG_ITEMS = { "INV_Misc_Coin_01", "INV_Misc_Coin_02", "INV_Misc_Gem_Pearl_01", "INV_Misc_Key_03", "INV_Misc_Note_01", "INV_Misc_Rune_01" }
local function startDig(W, x, treasure)
    local d
    for _, c in ipairs(W.digs) do if not c.t then d = c; break end end
    if not d then d = W.digs[1] end
    d.t, d.x, d.big = 0, x, treasure
    local surface = (W.pileH or 0) - 12
    d.y0 = surface
    d.hole:ClearAllPoints(); d.hole:SetPoint("CENTER", W.sf, "BOTTOMLEFT", x, surface)
    d.hole:SetSize(treasure and 90 or 46, treasure and 34 or 18); d.hole:SetAlpha(0.9); d.hole:Show()
    d.item:SetTexture("Interface\\Icons\\" .. (treasure and "INV_Misc_Bag_10" or DIG_ITEMS[math.random(#DIG_ITEMS)]))
    d.item:SetSize(treasure and 46 or 22, treasure and 46 or 22); d.item:Show()
    d.vx = (math.random() - 0.5) * 60
end
local function stepDigs(W, dt)
    for _, d in ipairs(W.digs) do
        if d.t then
            d.t = d.t + dt
            local u = d.t / 1.1
            if u < 1 then
                local h = (d.big and 110 or 62) * 4 * u * (1 - u)
                d.item:ClearAllPoints(); d.item:SetPoint("CENTER", W.sf, "BOTTOMLEFT", d.x + d.vx * u, d.y0 + 8 + h)
                d.item:SetAlpha(1)
            elseif d.t < 1.1 + (d.big and 3 or 0.7) then
                d.item:SetAlpha(d.big and 1 or math.max(0, 1 - (d.t - 1.1) / 0.7))
            else d.item:Hide() end
            local fade = d.big and 7 or 4
            if d.t > fade then d.hole:Hide(); d.item:Hide(); d.t = nil
            elseif d.t > fade - 1 then d.hole:SetAlpha(0.9 * (fade - d.t)) end
            if d.big and d.t and d.t < 1.4 then
                local k = d.t / 1.4
                W.digSpark:ClearAllPoints(); W.digSpark:SetPoint("CENTER", W.sf, "BOTTOMLEFT", d.x, d.y0 + 30)
                W.digSpark:SetSize(60 + k * 220, 60 + k * 220); W.digSpark:SetAlpha(1 - k); W.digSpark:Show()
            elseif d.big then W.digSpark:Hide() end
        end
    end
end

local function respawn(W, p, w, h, anywhere, pGold)
    p.x = math.random() * w
    -- one flake in a thousand is gold, bigger, and can be caught with a click
    p.gold = (pGold and math.random() < pGold) or nil
    if p.gold then
        p.t:SetTexture(VEILM .. "snow_flake"); p.t:SetSize(30, 30); p.t:SetVertexColor(1, 0.82, 0.25); p.t:SetAlpha(1)
    else
        p.t:SetTexture(p.tex); p.t:SetSize(p.sz, p.sz); p.t:SetVertexColor(1, 1, 1); p.t:SetAlpha(p.a)
    end
    p.y = anywhere and ((W.pileH or 0) + math.random() * (h - (W.pileH or 0))) or (h + 10 + math.random() * 60)
end

-- Winter look on or off; called every time the screen opens.
function AFK:ApplySeason(f, opts)
    if not f.art then return end
    local winter = winterOn(opts)
    local Art = GuildOS.Art
    f.bg:SetTexture(Art.Tex(winter and "afk_backdrop_winter" or "afk_backdrop"))
    if winter then f.guild:SetTextColor(0.88, 0.94, 1) else f.guild:SetTextColor(0.96, 0.86, 0.62) end
    if winter and not f.winter then
        local ok, W = pcall(buildWinterDecor, f)
        if ok then f.winter = W elseif GuildOS.Debug then GuildOS:Debug("AFK winter: " .. tostring(W)) end
    end
    local W = f.winter
    f.winterOn = winter and W and true or nil
    if not W then return end
    for _, d in ipairs(W.panels) do d:SetShown(winter) end
    local fx = true
    local A = GuildOS.Ambience
    if A and A.FxOn then local ok, v = pcall(A.FxOn, A); fx = not ok or v end
    W.snowing = winter and fx
    W.sf:SetShown(W.snowing and true or false)
    if W.snowing then
        W.t0 = GetTime() - ((opts and opts.awayMin or 0) * 60)
        local w, h = f:GetWidth() or 1920, f:GetHeight() or 1080
        if w < 10 then w, h = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080 end
        setPile(W, PILE_MIN)
        for _, p in ipairs(W.flakes) do respawn(W, p, w, h, true) end
        W.elapsed = 0
        W.patient, W.smT = nil, nil
        f.hint:SetAlpha(1)
        W.sm:Hide()
        for _, p in ipairs(W.flakes) do p.gold = nil end
    end
end

-- One frame of snowfall; the pile follows how long you have been away.
AFK.zr, AFK.zd = respawn, startDig
function AFK:SnowStep(f, dt)
    local W = f.winter
    if not (W and W.snowing) then return end
    local w, h = f:GetWidth() or 1920, f:GetHeight() or 1080
    W.elapsed = (W.elapsed or 0) + dt
    local away = GetTime() - (W.t0 or GetTime())
    local pmax = math.max(PILE_MAX, math.floor(h * 0.265))
    local ph = PILE_MIN + (pmax - PILE_MIN) * math.sqrt(math.min(1, math.max(0, away) / PILE_FULL))   -- fast at first, so it is seen growing
    if math.abs(ph - (W.pileH or 0)) >= 0.5 then
        setPile(W, ph)
        f.hint:SetAlpha(ph > 52 and 0 or 1)   -- the bottom line is buried once the snow reaches it
    end
    local top = (W.pileH or 0) - 6
    local pGold = f.test and 0.025 or 0.001
    stepDigs(W, dt)
    -- the snowman
    local sm = W.sm
    if away >= SNOWMAN_AT then
        if not sm:IsShown() then sm:Show(); W.smT = 0 end
        W.smT = (W.smT or 0) + dt
        sm:SetScale(math.min(1, 0.08 + W.smT / 6))
        local sc = away >= SCARF_AT
        for _, t in ipairs(W.scarf) do t:SetShown(sc) end
        if away >= PATIENT_AT and not W.patient then
            W.patient = true
            AFK:Z5(f)
        end
    elseif sm:IsShown() then sm:Hide() end
    for _, p in ipairs(W.flakes) do
        p.y = p.y - p.vy * dt
        if p.y <= top then respawn(W, p, w, h, false, pGold) end
        p.t:SetPoint("BOTTOMLEFT", W.sf, "BOTTOMLEFT", p.x + math.sin(W.elapsed * p.freq + p.ph) * p.sway, p.y)
    end
end

local function build()
    local f = CreateFrame("Frame", "OutlawOSAFKFrame", UIParent, "BackdropTemplate")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetAllPoints(UIParent)
    -- On a controller this full-screen frame must not hold the pad's input: the screen closes when the
    -- character moves or stops being AFK, as for everyone.
    local onPad = C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled()
    f:EnableMouse(not onPad)
    f:EnableKeyboard(not onPad)
    f:SetFrameLevel(100)
    -- Fully solid: anything less lets chat, nameplates and popups show through and print over the screen.
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.02, 0.015, 0.01, 1)
    f.bg = bg
    f:Hide()

    local body = CreateFrame("Frame", nil, f)
    local ART = (GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif) and true or false
    f.art = ART
    f.bodyW, f.bodyH = ART and 1520 or BODY_W, ART and 990 or BODY_H
    local LW, MW, RW, PH = 360, 520, 360, PANEL_H
    if ART then LW, MW, RW, PH = 430, 620, 430, 510 end
    body:SetSize(f.bodyW, f.bodyH)
    body:SetPoint("CENTER", 0, 0)
    f.body = body

    -- Header: emblem, guild name, clock
    local em = body:CreateTexture(nil, "ARTWORK")
    em:SetSize(110, 110)
    em:SetPoint("TOP", 0, 0)
    em:SetTexture(EMBLEM)
    f.guild = UI:CreateText(body, "EASTERN KINGDOMS OUTLAWS", 26, C.gold.r, C.gold.g, C.gold.b)
    f.guild:SetPoint("TOP", em, "BOTTOM", 0, -4)
    f.me = UI:CreateText(body, "", 14, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.me:SetPoint("TOP", f.guild, "BOTTOM", 0, -4)
    f.clock = UI:CreateText(body, "", 54, C.text.r, C.text.g, C.text.b)
    f.clock:SetPoint("TOP", f.me, "BOTTOM", 0, -10)
    f.away = UI:CreateText(body, "", 15, C.gold.r, C.gold.g, C.gold.b)
    f.away:SetPoint("TOP", f.clock, "BOTTOM", 0, -2)

    -- Panels
    local left = panel(body, "THIS WEEK", LW, PH)
    left:SetPoint("BOTTOMLEFT", 0, ART and 80 or 46)
    local mid = panel(body, "GUILD CHAT", MW, PH)
    mid:SetPoint("BOTTOM", 0, ART and 80 or 46)
    local right = panel(body, "GUILD NEWS", RW, PH)
    right:SetPoint("BOTTOMRIGHT", 0, ART and 80 or 46)

    -- Left: Bounty Board and raffle. The lines flow one under the other, so a line that wraps pushes the
    -- next one down instead of printing over it.
    local function flowText(size, r, g, b2)
        local fs = UI:CreateText(left, "", size, r, g, b2)
        fs:SetWidth(ART and (LW - 96) or 336)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        return fs
    end
    f.leftItems = {}
    local function addText(kind, size, r, g, b2)
        local fs = flowText(size, r, g, b2)
        f.leftItems[#f.leftItems + 1] = { fs = fs, kind = kind }
        return fs
    end
    local function addBar()
        local it = { bar = makeBar(left, ART and (LW - 100) or 336, ART and 12 or 14), kind = "bar", on = false }
        f.leftItems[#f.leftItems + 1] = it
        return it
    end
    local soft, norm = C.textSoft, C.text
    f.boardTitle = addText("title", 11, soft.r, soft.g, soft.b)
    f.board = {}
    f.board[1] = addText("line", 12, norm.r, norm.g, norm.b)
    f.clearsBar = addBar()
    f.board[2] = addText("line", 12, norm.r, norm.g, norm.b)
    f.raffleTitle = addText("title", 11, soft.r, soft.g, soft.b)
    f.raffle = {}
    f.raffle[1] = addText("line", 12, norm.r, norm.g, norm.b)
    f.drawBar = addBar()
    for i = 2, 7 do f.raffle[i] = addText("line", 12, norm.r, norm.g, norm.b) end
    f.eventTitle = addText("title", 11, soft.r, soft.g, soft.b)
    f.event = {}
    for i = 1, 2 do f.event[i] = addText("line", 12, norm.r, norm.g, norm.b) end
    f.boardTitle:SetText("BOUNTY BOARD")
    f.raffleTitle:SetText("SUNDAY RAFFLE")
    f.eventTitle:SetText("NEXT GUILD EVENT")
    -- Your Notoriety level and the way to the next one.
    f.notTitle = addText("title", 11, soft.r, soft.g, soft.b)
    f.notTitle:SetText("YOUR NOTORIETY")
    f.notBar = addBar()
    -- Guild goals: only shown when officers have set some.
    f.goalsTitle = addText("title", 11, soft.r, soft.g, soft.b)
    f.goalsTitle:SetText("GUILD GOALS")
    f.goalBars = { addBar(), addBar() }
    left:EnableMouse(true)
    right:EnableMouse(true)

    -- The guild chat is the real feed (the Now tab's), with its history and a box to answer in.
    mid:EnableMouse(true)   -- a click on the panel is not a click to leave
    local holder = CreateFrame("Frame", nil, mid)
    holder:SetPoint("TOPLEFT", 10, ART and -52 or -36)
    holder:SetPoint("BOTTOMRIGHT", -10, 8)
    local okFeed, feedRefresh = false, nil
    if GuildOS.CreateGuildChatFeed then
        okFeed, feedRefresh = pcall(GuildOS.CreateGuildChatFeed, GuildOS, holder)
    end
    if okFeed and type(feedRefresh) == "function" then
        f.chatRefresh = feedRefresh
    else
        f.chat = lines(mid, CHAT_SHOWN, 40, 20, 12)   -- the plain read-only lines
    end
    -- Mentions and whispers while you are away: a badge in the chat header opens the list over the feed.
    local badge = CreateFrame("Button", nil, mid)
    badge:SetSize(300, 18)
    badge:SetPoint("TOPRIGHT", mid, "TOPRIGHT", -16, ART and -16 or -8)
    badge:SetFrameLevel(mid:GetFrameLevel() + 80)
    badge.text = UI:CreateText(badge, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    badge.text:SetPoint("RIGHT", badge, "RIGHT", 0, 0)
    badge.text:SetJustifyH("RIGHT")
    badge:SetScript("OnClick", function() AFK:ToggleInbox() end)
    f.badge = badge
    local ov = CreateFrame("Frame", nil, mid, "BackdropTemplate")
    ov:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    ov:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
    ov:SetFrameLevel(holder:GetFrameLevel() + 60)
    ov:SetBackdrop({ bgFile = WHITE })
    ov:SetBackdropColor(0.06, 0.045, 0.03, 1)
    ov:EnableMouse(true)
    ov:Hide()
    ov.rows = {}
    for i = 1, INBOX_ROWS do
        local y = 8 + (i - 1) * 46
        local head = UI:CreateText(ov, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        head:SetPoint("TOPLEFT", 10, -y)
        head:SetPoint("RIGHT", ov, "RIGHT", -10, 0)
        head:SetJustifyH("LEFT"); head:SetWordWrap(false)
        local body2 = UI:CreateText(ov, "", 12, C.text.r, C.text.g, C.text.b)
        body2:SetPoint("TOPLEFT", 10, -(y + 17))
        body2:SetPoint("RIGHT", ov, "RIGHT", -10, 0)
        body2:SetJustifyH("LEFT"); body2:SetWordWrap(false)
        ov.rows[i] = { head = head, body = body2 }
    end
    ov.empty = UI:CreateText(ov, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    ov.empty:SetPoint("TOPLEFT", 10, -12)
    f.inboxView = ov

    f.news = lines(right, NEWS_SHOWN, 40, 20, 12)
    f.newsAge = {}
    for i = 1, NEWS_SHOWN do
        f.news[i]:ClearAllPoints()
        f.news[i]:SetPoint("TOPLEFT", 12, -(40 + (i - 1) * 20))
        f.news[i]:SetPoint("RIGHT", right, "RIGHT", -44, 0)
        local ag = UI:CreateText(right, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        ag:SetPoint("TOPRIGHT", right, "TOPRIGHT", -12, -(41 + (i - 1) * 20))
        ag:SetJustifyH("RIGHT")
        f.newsAge[i] = ag
    end
    f.online = UI:CreateText(body, "", 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.online:SetPoint("BOTTOM", mid, "TOP", 0, 8)

    f.tip = UI:CreateText(body, "", 12, C.text.r, C.text.g, C.text.b)
    f.tip:SetPoint("BOTTOM", 0, 22)
    f.hint = UI:CreateText(body, "Type in the chat box to reply. Click outside the panels, press a key or move to come back  -  /eko afkscreen turns this off", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.hint:SetPoint("BOTTOM", 0, 0)

    if ART then
        local okA, errA = pcall(artify, f, body, left, mid, right, em)
        if not okA and GuildOS.Print then GuildOS:Print("OutlawOS AFK screen (art): " .. tostring(errA)) end
    end

    f:SetScript("OnMouseDown", function(self_)
        if self_.art and AFK:Z1(self_) then return end
        AFK:Dismiss()
    end)
    f:SetScript("OnKeyDown", function(self, key)
        -- Every key still reaches the game, so Print Screen takes its screenshot; it just does not close the screen.
        if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(true) end
        if key == "PRINTSCREEN" then return end
        AFK:Dismiss()
    end)
    f:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        self:SetAlpha(1)
        self.fade, self.closing = nil, nil
        do local A = GuildOS.Ambience; if A and A.AfkMusic then pcall(A.AfkMusic, A, false) end end
        if self.inboxView then self.inboxView:Hide() end
        AFK.inboxOpen = nil
    end)
    return f
end

----------------------------------------------------------------------
-- Filling it in
----------------------------------------------------------------------
function AFK:RefreshChat()
    local f = self.frame
    if not f then return end
    if f.chatRefresh then
        local ok = pcall(f.chatRefresh)
        if ok then return end
    end
    if not f.chat then return end
    local first = math.max(1, #chat - CHAT_SHOWN + 1)
    local i = 1
    for n = first, #chat do
        local e = chat[n]
        local fs = f.chat[i]
        if fs then
            fs:SetText(string.format("|cff9a8a6a%s|r |cffe0b450%s|r: %s", date("%I:%M", e.t):gsub("^0", ""), e.who, (e.msg:gsub("|", "||"))))
        end
        i = i + 1
    end
    if #chat == 0 and f.chat[1] then
        f.chat[1]:SetText("|cff9a8a6aNo guild chat yet. New messages show up here while you are away.|r")
        i = 2
    end
    for k = i, #f.chat do f.chat[k]:SetText("") end
end

local function age(sec)
    sec = math.max(0, math.floor(sec))
    if sec < 60 then return "now" end
    if sec < 3600 then return string.format("%dm", math.floor(sec / 60)) end
    if sec < 86400 then return string.format("%dh", math.floor(sec / 3600)) end
    return string.format("%dd", math.floor(sec / 86400))
end

-- The news: promotions and joins (a wave of promotions becomes one line), level milestones, guild
-- achievements and the milestones the guild's synced data reports, newest first.
function AFK:RefreshNews()
    local f = self.frame
    if not f then return end
    local items, seen = {}, {}
    local function push(ts, text) items[#items + 1] = { ts = ts or now(), text = text } end
    local cap = GuildOS.Client and GuildOS.Client.maxLevel or 60

    -- How many have signed up for raids, and the days that suit most of them.
    local RSg = GuildOS.RaidSignup
    if RSg then
        local okr, _, _, total = pcall(function() return RSg:Summary() end)
        if okr and (total or 0) > 0 then
            local best = RSg:BestDays(2)
            push(now(), string.format("|cffe0b450Raid sign-ups|r: %d signed up%s", total, best ~= "" and (", best days " .. best) or ""))
        end
    end

    local RL = GuildOS.RosterLog
    local ok, events = pcall(function() return RL and RL:_Recent(nil, 80) or {} end)
    local promos = {}
    if ok and events then
        for i = #events, 1, -1 do
            local e = events[i]
            if type(e) == "table" and e.target then
                local key = tostring(e.action) .. "|" .. tostring(e.target) .. "|" .. tostring(e.detail)
                if not seen[key] then   -- the roster log can record the same promotion twice
                    seen[key] = true
                    if e.action == "promote" then
                        promos[#promos + 1] = { ts = e.timestamp or now(), who = e.target, rank = e.detail and tostring(e.detail) or "" }
                    elseif e.action == "join" then
                        push(e.timestamp, string.format("|cffe0b450%s|r joined the guild", e.target))
                    end
                end
            end
        end
    end
    -- Promotions within an hour of each other, to the same rank: four or more are one line.
    table.sort(promos, function(a, b) return a.ts > b.ts end)
    local function flush(g)
        if not g then return end
        local to = g.rank ~= "" and (" to " .. g.rank) or ""
        if #g.list >= 4 then
            push(g.ts, string.format("|cffe0b450%d members|r promoted%s", #g.list, to))
        else
            for _, p in ipairs(g.list) do push(p.ts, string.format("|cffe0b450%s|r promoted%s", p.who, to)) end
        end
    end
    local cur
    for _, p in ipairs(promos) do
        if cur and cur.rank == p.rank and cur.ts - p.ts <= 3600 then
            cur.list[#cur.list + 1] = p
        else
            flush(cur)
            cur = { rank = p.rank, ts = p.ts, list = { p } }
        end
    end
    flush(cur)

    -- Level milestones (what this session saw on the roster, and the guild's synced dings and attunements).
    local lvlSeen = {}
    local function levelLine(ts, name, level)
        local key = tostring(name) .. "|" .. tostring(level)
        if lvlSeen[key] then return end
        lvlSeen[key] = true
        if level >= cap then
            push(ts, string.format("|cffff9a3c%s|r reached level %d, the level cap", name, level))
        else
            push(ts, string.format("|cffe0b450%s|r reached level %d", name, level))
        end
    end
    for _, l in ipairs(levelUps) do levelLine(l.ts, l.name, l.level) end
    -- Notoriety level-ups in the last two days.
    do
        local okL, ups = pcall(function() return GuildOS.EKO and GuildOS.EKO:LevelUps(2 * 86400) or {} end)
        if okL and ups then
            for i, u in ipairs(ups) do
                if i > 6 then break end
                push(u.ts, string.format("|cffe0b450%s|r reached Notoriety level %d (%s)", u.name, u.level, u.title))
            end
        end
    end
    -- Guild anniversaries today (a month, three months, six months, a year), read at most every 10 minutes.
    if not self.annAt or now() - self.annAt > 600 then
        self.annAt = now()
        self.ann = {}
        local okA, list = pcall(function() return GuildOS.Toolkit and GuildOS.Toolkit:Milestones(0, 0) or {} end)
        if okA and list then
            for _, m in ipairs(list) do if m.delta == 0 then self.ann[#self.ann + 1] = m end end
        end
    end
    for _, m in ipairs(self.ann or {}) do
        push(self.annAt, string.format("|cffe0b450%s|r celebrates %s in the guild today", short(m.name) or m.name, tostring(m.label):lower()))
    end
    local M = GuildOS.db and GuildOS.db.milestones and GuildOS.db.milestones.events
    if type(M) == "table" then
        for _, m in ipairs(M) do
            if type(m) == "table" and m.name then
                if m.type == "ding" then
                    levelLine(m.ts, short(m.name) or m.name, tonumber(m.detail) or cap)
                elseif m.type == "attune" then
                    push(m.ts, string.format("|cffe0b450%s|r finished an attunement", short(m.name) or m.name))
                end
            end
        end
    end
    for _, a in ipairs(achieves) do push(a.ts, a.text) end

    table.sort(items, function(a, b) return a.ts > b.ts end)
    for i = 1, #f.news do
        local it = (not f.newsMax or i <= f.newsMax) and items[i] or nil
        local ic = f.newsIcon and f.newsIcon[i]
        if it then
            local a = age(now() - it.ts)
            f.news[i]:SetText(f.art and inkNews(it.text) or it.text)
            f.newsAge[i]:SetText((f.art and a ~= "now") and (a .. " ago") or a)
            if ic then ic:SetTexture(newsIcon(it.text)); ic:Show() end
        elseif i == 1 then
            f.news[i]:SetText(f.art and "|cff6a5434Nothing new yet.|r" or "|cff9a8a6aNothing new yet.|r")
            f.newsAge[i]:SetText("")
            if ic then ic:Hide() end
        else
            f.news[i]:SetText("")
            f.newsAge[i]:SetText("")
            if ic then ic:Hide() end
        end
    end
end

-- Mentions and whispers since you went away (a test shows a couple of samples when there are none).
function AFK:InboxItems()
    local f = self.frame
    local since = self.sinceT or now()
    local list = {}
    for i = #inbox, 1, -1 do
        if inbox[i].t >= since then list[#list + 1] = inbox[i] end
    end
    if #list == 0 and f and f.test then
        local t = now()
        list = {
            { t = t - 40,  kind = "whisper", who = "Test Outlaw", msg = "hey, got a minute? need a hand with a dungeon" },
            { t = t - 130, kind = "mention", who = "Test Outlaw", msg = "does " .. (UnitName("player") or "you"):match("^%S+") .. " have the Bounty Board keys?" },
        }
    end
    return list
end

function AFK:RefreshInbox()
    local f = self.frame
    if not f or not f.badge then return end
    local list = self:InboxItems()
    local nM, nW = 0, 0
    for _, it in ipairs(list) do
        if it.kind == "whisper" then nW = nW + 1 else nM = nM + 1 end
    end
    if self.inboxOpen then
        f.badge.text:SetText("|cffe0b450Back to chat|r")
    elseif nM + nW == 0 then
        f.badge.text:SetText("|cff9a8a6aNo mentions or whispers|r")
    else
        local parts = {}
        if nM > 0 then parts[#parts + 1] = "|cffe0b450" .. plural(nM, "mention") .. "|r" end
        if nW > 0 then parts[#parts + 1] = "|cffff80c0" .. plural(nW, "whisper") .. "|r" end
        f.badge.text:SetText(table.concat(parts, "  ") .. "  |cff9a8a6a(click to read)|r")
    end
    local ov = f.inboxView
    if not ov or not ov:IsShown() then return end
    if #list == 0 then
        ov.empty:SetText("No one has mentioned you or whispered you since you went away.")
    else
        ov.empty:SetText("")
    end
    for i = 1, INBOX_ROWS do
        local row, it = ov.rows[i], list[i]
        if it then
            local col = it.kind == "whisper" and "ff80c0" or "e0b450"
            local label = it.kind == "whisper" and "whispered you" or "mentioned you"
            row.head:SetText(string.format("|cff9a8a6a%s|r  |cff%s%s|r  |cff9a8a6a%s|r",
                (date("%I:%M", it.t):gsub("^0", "")), col, it.who, label))
            row.body:SetText((tostring(it.msg):sub(1, 140):gsub("|", "||")))
        else
            row.head:SetText("")
            row.body:SetText("")
        end
    end
end

function AFK:ToggleInbox()
    local f = self.frame
    if not f then return end
    self.inboxOpen = not self.inboxOpen or nil
    if self.inboxOpen then f.inboxView:Show() else f.inboxView:Hide() end
    self:RefreshInbox()
end

-- Who is on: the online count, and the guild leaders (guild master, officers, recruiters) among them.
function AFK:RefreshOnline()
    local f = self.frame
    if not f then return end
    local okO, tot, on = pcall(GetNumGuildMembers)
    if not (okO and on) then f.online:SetText(""); return end
    local OL = GuildOS.OnlineLeaders
    local meFirst = (UnitName("player") or ""):match("^%S+")   -- the roster carries the surname, UnitName may not
    local names = {}
    if OL and OL.KindOf and tot then
        for i = 1, tot do
            local nm, rank, _, _, _, _, _, _, isOn = GetGuildRosterInfo(i)
            if isOn and nm and OL.KindOf(rank) and (short(nm) or ""):match("^%S+") ~= meFirst then names[#names + 1] = short(nm) end
        end
    end
    local text = string.format("%d Outlaws online", on)
    if #names > 0 then
        table.sort(names)
        local shown = {}
        for i = 1, math.min(5, #names) do shown[i] = names[i] end
        text = text .. "  -  Leaders online: |cffe0b450" .. table.concat(shown, "|r, |cffe0b450") .. "|r"
        if #names > 5 then text = text .. string.format(" +%d more", #names - 5) end
    else
        text = text .. "  -  no officers online right now"
    end
    if f.art then text = text:gsub("  %-  ", "   \194\183   ") end
    f.online:SetText(text)
end

local function tips()
    local out = {
        "Every Bounty Board clear with 3 or more Outlaws is one raffle entry. Five Outlaws in the run earn double points.",
        "The Bounty Board closes Sunday at 8 PM ET and the raffle is drawn at 8:30 PM ET.",
        "Promotion waves go out every 2 to 3 days.",
        "Press Print Screen to take a screenshot without leaving this screen.",
    }
    local E = GuildOS.EKO
    local okR, raf = pcall(function() return E and E:Raffle() end)
    local prizes = (okR and raf and type(raf.prizes) == "table" and raf.prizes) or (E and E.RAFFLE_PRIZES)
    if type(prizes) == "table" and prizes[1] then
        out[#out + 1] = string.format("Raffle prizes: 1st %s, 2nd %s, 3rd %s, and more places as more Outlaws enter.",
            gold(prizes[1]), gold(prizes[2] or 0), gold(prizes[3] or 0))
    end
    local okC, ev = pcall(function() return GuildOS.Calendar and GuildOS.Calendar:NextEvent() end)
    if okC and ev and ev.title then
        out[#out + 1] = string.format("Next guild event: %s. Open the Calendar tab to sign up.", ev.title)
    end
    return out
end

function AFK:RefreshWeek()
    local f = self.frame
    if not f then return end
    local E = GuildOS.EKO
    local t = now()
    local me = short((GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName()) or UnitName("player") or "")

    -- Bounty Board
    local close = boardClose(t)
    if t < close then
        f.board[1]:SetText(string.format("Closes in |cffe0b450%s|r (Sunday 8 PM ET)", dur(close - t)))
    else
        f.board[1]:SetText("Closed for this week. New bounties go up Monday.")
    end
    local okT, all = pcall(function() return E and E.WeekTickets and E:WeekTickets() or {} end)
    local mine = okT and all and all[me]
    local topN = 0
    if okT and all then for _, v in pairs(all) do if (v.n or 0) > topN then topN = v.n end end end
    if mine and (mine.n or 0) > 0 then
        f.board[2]:SetText(string.format("Your clears: |cffe0b450%d|r  -  points: |cffe0b450%d|r", mine.n, mine.pts or 0))
        f.clearsBar.on = true
        f.clearsBar.bar:Set(mine.n / math.max(topN, mine.n), string.format("Your clears %d  (top Outlaw %d)", mine.n, topN))
    else
        f.board[2]:SetText("No clears from you yet this week. Do a Bounty Board dungeon with 3+ Outlaws.")
        f.clearsBar.on = false
    end

    -- Raffle
    local r = {}
    local drawAt = close + 30 * 60
    local okR, raf = pcall(function() return E and E:Raffle() end)
    local entries, total = {}, 0
    if okR and raf then
        local okP, e, tt = pcall(function() return E:ParseRaffle(raf.text) end)
        if okP and e then entries, total = e, tt or 0 end
    end
    f.drawBar.on = false
    if okR and raf and raf.winners and #raf.winners > 0 then
        r[#r + 1] = "Drawn! Winners:"
        local words = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th" }
        for i = 1, math.min(3, #raf.winners) do
            local w = raf.winners[i]
            r[#r + 1] = string.format("|cffe0b450%s|r %s  %s", words[i] or (i .. "th"), w.name or "?", gold(w.prize))
        end
        if #raf.winners > 3 then r[#r + 1] = string.format("and %d more", #raf.winners - 3) end
    else
        if t < drawAt then
            r[#r + 1] = "Drawn Sunday 8:30 PM ET"
            local span = 6 * 86400 + 20 * 3600 + 30 * 60   -- Monday 00:00 ET to the draw
            f.drawBar.on = true
            f.drawBar.bar:Set(1 - (drawAt - t) / span, "Draw in " .. dur(drawAt - t))
        else
            r[#r + 1] = "Waiting for the draw."
        end
    end
    local myEntry
    for _, e in ipairs(entries) do if short(e.name) == me then myEntry = e break end end
    if myEntry and total > 0 then
        r[#r + 1] = string.format("Your entries: |cffe0b450%d|r of %d (%.1f%% chance)", myEntry.n, total, myEntry.n / total * 100)
    elseif total > 0 then
        r[#r + 1] = "You have no entries. Clear a Bounty Board dungeon to get one."
    end
    if total > 0 then r[#r + 1] = string.format("%d entries from %d Outlaws", total, #entries) end
    for i = 1, #f.raffle do f.raffle[i]:SetText(r[i] or "") end

    AFK:Z6(f, mine, myEntry, close)

    -- Next guild event
    local okE, ev = pcall(function() return GuildOS.Calendar and GuildOS.Calendar:NextEvent() end)
    if okE and ev and ev.when then
        f.event[1]:SetText(string.format("|cffe0b450%s|r", tostring(ev.title or "Guild event")))
        if ev.when > t then
            f.event[2]:SetText(string.format("%s  -  in %s", (date("%a %b %d, %I:%M %p", ev.when):gsub(" 0(%d:)", " %1")), dur(ev.when - t)))
        else
            f.event[2]:SetText("Under way now")
        end
    else
        f.event[1]:SetText("|cff9a8a6aNothing scheduled yet. Officers post events on the Calendar tab.|r")
        f.event[2]:SetText("")
    end

    -- Notoriety
    local okN = pcall(function()
        local sc = E:Notoriety(me, UnitLevel("player") or 0)
        local lvl, _, nxt, frac = E:NotorietyLevel(sc)
        f.notBar.on = true
        f.notTitle:SetText(f.titleText and f.titleText.notoriety or "YOUR NOTORIETY")
        f.notBar.bar:Set(frac, string.format("%s  -  %d%s", E:LevelLabel(sc), sc, nxt and (" / " .. nxt) or " (top level)"))
    end)
    if not okN then f.notBar.on = false; f.notTitle:SetText("") end

    -- Guild goals
    local okG, prog = pcall(function() return E and E.GoalProgress and E:GoalProgress() or {} end)
    prog = (okG and prog) or {}
    f.goalsTitle:SetText(#prog > 0 and (f.titleText and f.titleText.goals or "GUILD GOALS") or "")
    for i, it in ipairs(f.goalBars) do
        local g = prog[i]
        if g then
            it.on = true
            it.bar:Set(g.cur / math.max(1, g.target), string.format("%s  %d / %d", g.label, g.cur, g.target))
        else
            it.on = false
        end
    end

    -- Lay the left column out: each visible item under the last, with a little room between sections.
    local top = f.leftTop or 40
    local y = top
    for _, it in ipairs(f.leftItems) do
        local obj = it.bar and it.bar or it.fs
        local vis
        if it.bar then vis = it.on else local txt = obj:GetText(); vis = txt and txt ~= "" end
        if vis then
            if it.kind == "title" and y > top + 1 then y = y + (f.art and 12 or 10) end
            if it.bar and f.art then y = y + 4 end
            obj:ClearAllPoints()
            obj:SetPoint("TOPLEFT", f.leftX or 12, -y)
            obj:Show()
            if it.icon then it.icon:ClearAllPoints(); it.icon:SetPoint("TOPLEFT", 16, -y + 2); it.icon:Show() end
            if it.bar and f.art then y = y + 4 end
            local h = it.bar and it.bar:GetHeight() or math.ceil(obj:GetStringHeight() or 14)
            y = y + h + (it.kind == "title" and 6 or 4)
        else
            obj:Hide()
            if it.icon then it.icon:Hide() end
        end
    end
end

local function isNight()
    local h = tonumber(date("%H")) or 12
    return h >= 23 or h < 6
end

local DRIFT = { { 0, 0 }, { 6, -4 }, { -6, 4 }, { 4, 6 }, { -4, -6 } }

local function tick(f)
    local t = time()
    f.clock:SetText((date("%I:%M %p", t):gsub("^0", "")))
    local away = GetTime() - (AFK.since or GetTime())
    if f.art then
        f.away:SetText(string.format("%s   \194\183   |cffe9bf63AFK for %s|r", date("%A, %B %d", t), dur(away)))
    else
        f.away:SetText(string.format("%s  -  AFK for %s", date("%A, %B %d", t), dur(away)))
    end
    -- Dim late at night and after a long AFK, and nudge the picture a few pixels every minute so it does not burn in.
    local D = db()
    if f.art then AFK:Z3(f) end
    local dim = not (D and D.noAFKDim) and (f.nightPreview or isNight() or away > DIM_AFTER)
    f.dimTarget = dim and DIM_ALPHA or 1
    local step = dim and (math.floor(away / 60) % #DRIFT) + 1 or 1
    if f.driftStep ~= step then
        f.driftStep = step
        f.body:ClearAllPoints()
        f.body:SetPoint("CENTER", DRIFT[step][1], DRIFT[step][2])
    end
end

----------------------------------------------------------------------
-- Show / hide
----------------------------------------------------------------------
function AFK:Show(test, opts)
    local D = db()
    if D and D.noAFKScreen and not test then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local f = self.frame or build()
    self.frame = f
    if f:IsShown() then
        if f.closing then f.closing = nil; f.fade = 1 end   -- you went AFK again while it was closing
        return
    end
    f.test = test and true or nil
    f.nightPreview = (test and opts and opts.night) and true or nil
    f.zp = nil
    f.zq = nil
    self.since = GetTime()
    self.sinceT = now()
    self.inboxOpen = nil
    f.inboxView:Hide()
    -- Answering in the chat box can clear AFK; the screen stays up for a while after you send.
    if not self.hooked and GuildOS.GuildChat and hooksecurefunc then
        self.hooked = true
        pcall(hooksecurefunc, GuildOS.GuildChat, "Send", function() AFK.chatUntil = GetTime() + 900 end)
    end
    -- No roster request here: asking the server for the roster makes the client announce every guildmate who changed
    -- status ("has come online" / "has gone offline") in chat. The screen reads the roster the game already keeps.
    local w, h = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
    f.body:SetScale(math.min(1, (w - 40) / (f.bodyW or BODY_W), (h - 30) / (f.bodyH or BODY_H)))
    f.body:SetAlpha(1)
    f.driftStep = nil
    f.me:SetText(string.format(f.art and "%s   \194\183   %s" or "%s  -  %s", UnitName("player") or "", GetGuildInfo and (select(2, GetGuildInfo("player")) or "") or ""))
    self:RefreshChat(); self:RefreshNews(); self:RefreshWeek(); self:RefreshOnline(); self:RefreshInbox()
    local tipList, tipAt = tips(), 1
    f.tip:SetText("|cffe0b450TIP:|r  " .. (tipList[1] or ""))
    tick(f)
    if f.nightPreview then f.body:SetAlpha(DIM_ALPHA) end
    self:ApplySeason(f, opts)
    f.embN, f.eggDay, f.testFlakes, f.digN = 0, date("%d"), nil, 0
    if f.eggF then f.eggF:Hide() end
    AFK:Z2(f, opts and opts.x)
    do local A = GuildOS.Ambience; if A and A.AfkMusic then pcall(A.AfkMusic, A, true, f.winterOn) end end
    local acc, slow, tipT = 0, 0, 0
    f:SetScript("OnUpdate", function(self_, dt)
        if self_.winterOn then AFK:SnowStep(self_, dt) end
        if self_.eggF then AFK:Z4(self_, dt) end
        -- Fade in and out.
        if self_.fade then
            local a = self_:GetAlpha() + self_.fade * dt / FADE_TIME
            if self_.fade < 0 and a <= 0 then
                self_.fade, self_.closing = nil, nil
                self_:Hide()
                return
            end
            if self_.fade > 0 and a >= 1 then a = 1; self_.fade = nil end
            self_:SetAlpha(math.max(0, math.min(1, a)))
        end
        -- Ease the dimming.
        local cur, tgt = self_.body:GetAlpha(), self_.dimTarget or 1
        if math.abs(cur - tgt) > 0.01 then self_.body:SetAlpha(cur + (tgt - cur) * math.min(1, dt * 2)) end
        acc = acc + dt; slow = slow + dt; tipT = tipT + dt
        if acc >= 1 then acc = 0; tick(self_); AFK:RefreshWeek(); AFK:RefreshInbox() end
        if slow >= 20 then slow = 0; AFK:RefreshNews(); AFK:RefreshOnline() end
        if tipT >= 9 then
            tipT = 0
            tipList = tips()
            tipAt = tipAt % math.max(1, #tipList) + 1
            self_.tip:SetText("|cffe0b450TIP:|r  " .. (tipList[tipAt] or ""))
            AFK:Z2(self_)
        end
    end)
    f:SetAlpha(0)
    f.fade, f.closing = 1, nil
    f:Show()
    f:Raise()
end

-- Close it (fading out, unless `instant`).
function AFK:Hide(instant)
    local f = self.frame
    if not f or not f:IsShown() then return end
    if instant then
        f.fade, f.closing = nil, nil
        f:SetAlpha(1)
        f:Hide()
        return
    end
    if f.closing then return end
    f.closing, f.fade = true, -1
end

-- You came back: close it and, if the game still has you marked AFK, clear that too.
function AFK:Dismiss()
    local f = self.frame
    if not f or f.closing then return end
    local test = f.test
    self:Hide()
    if not test and AFK.PlayerIsAFK() and SendChatMessage then
        pcall(SendChatMessage, "", "AFK")
    end
end

-- Whether the player is AFK. In a battleground the game hands addons a "secret" true or false for this:
-- testing it is an error, so a secret answer counts as "not AFK" and the screen stays off.
function AFK.PlayerIsAFK()
    if not UnitIsAFK then return false end
    local v = UnitIsAFK("player")
    if issecretvalue and issecretvalue(v) then return false end
    return v and true or false
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_FLAGS_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_STARTED_MOVING")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_FLAGS_CHANGED" then
        if unit ~= "player" then return end
        if AFK.PlayerIsAFK() then
            AFK:Show()
        elseif AFK.frame and AFK.frame:IsShown() and not AFK.frame.test
            and GetTime() >= (AFK.chatUntil or 0) then
            AFK:Hide()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if AFK.frame and AFK.frame:IsShown() and not AFK.frame.test then AFK:Hide(true) end
    elseif event == "PLAYER_STARTED_MOVING" then
        if AFK.frame and AFK.frame:IsShown() and not AFK.frame.test then AFK:Hide() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if AFK.frame and AFK.frame:IsShown() then AFK:Hide(true) end
    end
end)
