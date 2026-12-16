----------------------------------------------------------------------
-- OutlawOS - Leave requests
-- A member asks for time away (My Toon > On leave): a return date and an optional note. Requests are always
-- approved, so there is no waiting: the member is On leave straight away, and the inactive lists (Toolkit,
-- Inner Circle, the digest) leave them out until the date has passed. Officers see the requests in Toolkit >
-- Inactive and tick Acknowledge once they have read one (kept on their own client).
-- The request rides the member's own data sync (like their chosen roles), so nobody has to be online for it.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local L = GuildOS.L

local Leave = {}
GuildOS.Leave = Leave

local DAY = 86400
local MAX_DAYS = 180
local function Now() return GetServerTime and GetServerTime() or time() end

-- Only a table with a finite end date in the future, a short note and a request time passes.
local function clean(v)
    if type(v) ~= "table" then return nil end
    local u, at = GuildOS.Finite and GuildOS.Finite(v.u), GuildOS.Finite and GuildOS.Finite(v.at)
    if not u or u <= Now() or u > Now() + MAX_DAYS * DAY then return nil end
    local note = type(v.n) == "string" and v.n:sub(1, 80) or ""
    local off = type(v.o) == "string" and v.o:sub(1, 80) or ""
    return { u = u, n = note, o = off, at = at or 0 }
end

-- The durations a member can pick: label and days.
Leave.CHOICES = { { "1 week", 7 }, { "2 weeks", 14 }, { "1 month", 30 }, { "2 months", 60 }, { "3 months", 90 } }

function Leave.Mine()
    return clean(GuildOS.db and GuildOS.db.profile and GuildOS.db.profile.leave)
end

local function publish()
    local key = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName(), GetRealmName())
    GuildOS.db.members = GuildOS.db.members or {}
    GuildOS.db.members[key] = GuildOS.db.members[key] or {}
    GuildOS.db.members[key].leave = GuildOS.db.profile.leave or false
    if GuildOS.CommSystem and GuildOS.CommSystem.BroadcastMyData then GuildOS.CommSystem:BroadcastMyData(true) end
end

-- A custom length typed by the member: a number of days ("10"), or a return date ("12/28" or "12/28/2026").
-- Returns the days from now, or nil and why.
function Leave.ParseCustom(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, "empty" end
    local d = tonumber(text:match("^(%d+)%s*d?a?y?s?$"))
    if d then
        if d < 1 or d > MAX_DAYS then return nil, "range" end
        return d
    end
    local m, day, y = text:match("^(%d%d?)[/%-](%d%d?)[/%-]?(%d*)$")
    if m then
        m, day = tonumber(m), tonumber(day)
        if m < 1 or m > 12 or day < 1 or day > 31 then return nil, "date" end
        local now = Now()
        local year = tonumber(y ~= "" and y or nil) or tonumber(date("%Y", now))
        if year and year < 100 then year = year + 2000 end
        local t = time({ year = year, month = m, day = day, hour = 23, min = 59 })
        if not t then return nil, "date" end
        if t <= now and y == "" then t = time({ year = year + 1, month = m, day = day, hour = 23, min = 59 }) end
        local days = math.ceil((t - now) / DAY)
        if days < 1 or days > MAX_DAYS then return nil, "range" end
        return days
    end
    return nil, "format"
end

local function profile()
    GuildOS.db.profile = GuildOS.db.profile or {}
    return GuildOS.db.profile
end

-- Past and current requests of mine, newest last: { at, u, n, ended }.
function Leave.History()
    return profile().leaveHistory or {}
end

local function remember(entry)
    local h = profile().leaveHistory or {}
    h[#h + 1] = entry
    while #h > 10 do table.remove(h, 1) end
    profile().leaveHistory = h
end

local function endHistory(now)
    local h = profile().leaveHistory
    local last = h and h[#h]
    if last and not last.ended then last.ended = now end
end

-- The short tag in my public guild note ("[Leave 12/15]"), when I chose to keep it there.
local TAG = "%[Leave %d+/%d+%]"
local function myRosterIndex()
    local me = GuildOS.Compat.PlayerName()
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name = GetGuildRosterInfo(i)
        if name and (name:match("^([^%-]+)") or name) == me then return i end
    end
end
function Leave.SyncGuildNote()
    if not (CanEditPublicNote and CanEditPublicNote() and GuildRosterSetPublicNote) then return false end
    local i = myRosterIndex()
    if not i then return false end
    local note = select(7, GetGuildRosterInfo(i)) or ""
    local base = note:gsub("%s*" .. TAG, "")
    local v = Leave.Mine()
    local want = base
    if v and profile().leaveNoteTag then
        local tag = " [Leave " .. date("%m/%d", v.u):gsub("^0", ""):gsub("/0", "/") .. "]"
        want = base:sub(1, 31 - #tag) .. tag
    end
    if want ~= note then GuildRosterSetPublicNote(i, want) end
    return true
end

-- days from now, an optional note, and an optional message for the officers.
function Leave.Request(days, note, officerNote)
    days = math.max(1, math.min(MAX_DAYS, tonumber(days) or 14))
    local now = Now()
    endHistory(now)
    local v = { u = now + days * DAY, n = (note or ""):sub(1, 80), o = (officerNote or ""):sub(1, 80), at = now }
    profile().leave = v
    remember({ at = now, u = v.u, n = v.n })
    publish()
    pcall(Leave.SyncGuildNote)
    return v
end

function Leave.Cancel()
    endHistory(Now())
    profile().leave = nil
    publish()
    pcall(Leave.SyncGuildNote)
end

-- Text for the officers' Discord channel, to copy.
function Leave.DiscordText()
    local v = Leave.Mine()
    if not v then return nil end
    local me = GuildOS.Compat.PlayerName()
    return string.format("%s is away until %s%s", me, date("%b %d", v.u), v.n ~= "" and (" (" .. v.n .. ")") or "")
end

-- The leave a character has (or one of the same player's linked characters), or nil.
function Leave.Of(name)
    if type(name) ~= "string" or not GuildOS.db or not GuildOS.db.members then return nil end
    local function find(n)
        local short = (n:match("^([^%-]+)") or n):lower()
        for key, m in pairs(GuildOS.db.members) do
            if type(m) == "table" and m.leave and ((key:match("^([^%-]+)") or key):lower() == short) then
                local v = clean(m.leave)
                if v then return v end
            end
        end
        -- A report an officer relayed, for a member this client has no record of.
        for key, r in pairs(GuildOS.db.leaveRelayed or {}) do
            if type(key) == "string" and (key:match("^([^%-]+)") or key):lower() == short
                and not (GuildOS.db.members[key] and GuildOS.db.members[key].leave ~= nil) then
                local v = clean(r)
                if v then return v end
            end
        end
    end
    local v = find(name)
    if v then return v end
    local ok, group = pcall(function()
        local key = GuildOS:KeyOfRosterName(name)
        return key and GuildOS:GetLinkedChars(key)
    end)
    if ok and type(group) == "table" then
        for _, k in ipairs(group) do
            v = find(k)
            if v then return v end
        end
    end
    return nil
end

-- Everyone with a current request: { { name, u, n, at, seen } }, soonest return first.
function Leave.List()
    local out, seen = {}, {}
    for key, m in pairs((GuildOS.db and GuildOS.db.members) or {}) do
        if type(m) == "table" and m.leave then
            local v = clean(m.leave)
            local short = key:match("^([^%-]+)") or key
            if v and not seen[short:lower()] then
                seen[short:lower()] = true
                local ack = GuildOS.db.leaveAck and GuildOS.db.leaveAck[short:lower()]
                out[#out + 1] = { name = short, u = v.u, n = v.n, o = v.o, at = v.at, seen = ack ~= nil and ack >= v.at }
            end
        end
    end
    for key, r in pairs((GuildOS.db and GuildOS.db.leaveRelayed) or {}) do
        local m = GuildOS.db.members and GuildOS.db.members[key]
        local v = type(key) == "string" and not (type(m) == "table" and m.leave ~= nil) and clean(r)
        if v then
            local short = key:match("^([^%-]+)") or key
            if not seen[short:lower()] then
                seen[short:lower()] = true
                local ack = GuildOS.db.leaveAck and GuildOS.db.leaveAck[short:lower()]
                out[#out + 1] = { name = short, u = v.u, n = v.n, o = v.o, at = v.at, seen = ack ~= nil and ack >= v.at }
            end
        end
    end
    table.sort(out, function(a, b) if a.seen ~= b.seen then return not a.seen end return a.u < b.u end)
    return out
end

----------------------------------------------------------------------
-- Officers hand each other the reports they hold. A member's request goes out once, over GUILD, to
-- whoever is online; an officer who was offline then would wait for the member to come back online. So
-- an officer answering a sync request also sends the current reports it holds, and an officer receiving
-- them files any it has not heard of. A member's own word wins: a cancelled request is never revived,
-- and a newer request replaces an older one.
----------------------------------------------------------------------
local RELAY_MAX = 80

function Leave.Relay()
    if not (GuildOS.SyncService and GuildOS:IsOfficer()) then return false end
    local list = {}
    for key, m in pairs((GuildOS.db and GuildOS.db.members) or {}) do
        if type(m) == "table" and m.leave and type(key) == "string" and #list < RELAY_MAX then
            local v = clean(m.leave)
            if v then list[#list + 1] = { k = key, u = v.u, n = v.n, o = v.o, at = v.at } end
        end
    end
    for key, r in pairs((GuildOS.db and GuildOS.db.leaveRelayed) or {}) do
        local m = GuildOS.db.members and GuildOS.db.members[key]
        local v = type(key) == "string" and not (type(m) == "table" and m.leave ~= nil) and clean(r)
        if v and #list < RELAY_MAX then list[#list + 1] = { k = key, u = v.u, n = v.n, o = v.o, at = v.at } end
    end
    if #list == 0 then return false end
    GuildOS.SyncService:Publish("leaverelay", "sync", { l = list })
    return true
end

-- A relayed batch from an officer (SyncService has checked the sender is one, over GUILD).
function Leave.OnRelay(env, sender)
    if not GuildOS:IsOfficer() then return end
    local d = env and env.data
    if type(d) ~= "table" or type(d.l) ~= "table" then return end
    local me = GuildOS.Compat.PlayerName()
    local got = 0
    for i = 1, math.min(#d.l, RELAY_MAX) do
        local e = d.l[i]
        if type(e) == "table" and type(e.k) == "string" and e.k ~= "" and #e.k <= 64 then
            local v = clean({ u = e.u, n = e.n, o = e.o, at = e.at })
            local short = (e.k:match("^([^%-]+)") or e.k)
            if v and short ~= me then
                local m = GuildOS.db.members and GuildOS.db.members[e.k]
                if type(m) == "table" then
                    -- A record we hold keeps its own word: false is the member's cancel, a leave with a later
                    -- request time is newer. Only a member we have no word from yet takes the relay.
                    if m.leave == nil or (type(m.leave) == "table" and (tonumber(m.leave.at) or 0) < v.at) then
                        m.leave = v
                        got = got + 1
                    end
                else
                    -- A member this client has no record of: kept apart, so no half-empty record appears.
                    GuildOS.db.leaveRelayed = GuildOS.db.leaveRelayed or {}
                    local held = GuildOS.db.leaveRelayed[e.k]
                    if not (held and (tonumber(held.at) or 0) >= v.at) then
                        GuildOS.db.leaveRelayed[e.k] = v
                        got = got + 1
                    end
                end
            end
        end
    end
    if got > 0 and GuildOS.Leave.Refresh then pcall(GuildOS.Leave.Refresh) end
end

if GuildOS.SyncService then
    GuildOS.SyncService:On("leaverelay", function(env, sender) Leave.OnRelay(env, sender) end)
end

function Leave.Acknowledge(name)
    GuildOS.db.leaveAck = GuildOS.db.leaveAck or {}
    local v = Leave.Of(name)
    GuildOS.db.leaveAck[name:lower()] = v and v.at or Now()
end

function Leave.UnseenCount()
    local n = 0
    for _, e in ipairs(Leave.List()) do if not e.seen then n = n + 1 end end
    return n
end

----------------------------------------------------------------------
-- A small popup with two buttons: the reminder that a leave ends soon, and the check on login.
----------------------------------------------------------------------
local prompt
local function showPrompt(title, body, yesText, onYes, noText, onNo)
    local UI, C = GuildOS.UI, GuildOS.Colors
    if not prompt then
        local f = UI:CreatePanel(UIParent, "OutlawOSLeavePrompt")
        f:SetSize(400, 150)
        f:SetPoint("CENTER", 0, 160)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        UI:StylePopup(f, { shadowSize = 18, closeOnEscape = true })
        f.title = UI:CreateTitle(f, "", 15)
        f.title:SetPoint("TOPLEFT", 16, -16)
        f.body = UI:CreateText(f, "", 12, C.text.r, C.text.g, C.text.b)
        f.body:SetPoint("TOPLEFT", 16, -46)
        f.body:SetWidth(368)
        f.body:SetJustifyH("LEFT")
        f.body:SetJustifyV("TOP")
        f.body:SetWordWrap(true)
        f.yes = UI:SetButtonVariant(UI:CreateButton(f, "", 150, 26), "primary")
        f.yes:SetPoint("BOTTOMLEFT", 16, 14)
        f.no = UI:CreateButton(f, "", 150, 26)
        f.no:SetPoint("BOTTOMRIGHT", -16, 14)
        prompt = f
    end
    prompt.title:SetText(title)
    prompt.body:SetText(body)
    prompt.yes.label:SetText(yesText)
    prompt.no.label:SetText(noText)
    prompt.yes:SetScript("OnClick", function() prompt:Hide(); if onYes then onYes() end end)
    prompt.no:SetScript("OnClick", function() prompt:Hide(); if onNo then onNo() end end)
    prompt:Show()
end

local function openTab()
    if GuildOS.MySpecs and GuildOS.MySpecs.Show then
        GuildOS.MySpecs.Show()
        if GuildOS.MySpecs.ShowView then GuildOS.MySpecs.ShowView("leave") end
    end
end

-- Once per leave and session: "your leave ends soon" (within a day), or on login "still away?".
local asked = {}
function Leave.Remind(onLogin)
    local v = Leave.Mine()
    if not v or asked[v.at] then return end
    local left = v.u - Now()
    if left <= DAY then
        asked[v.at] = true
        showPrompt(L["Your leave ends soon"],
            string.format(L["Your leave ends on %s. Back already, or need more time?"], date("%b %d", v.u)),
            L["I'm back"], function() Leave.Cancel(); GuildOS:Print(L["Welcome back. Your leave is over."]) end,
            L["Extend"], openTab)
    elseif onLogin then
        asked[v.at] = true
        showPrompt(L["Still on leave?"],
            string.format(L["You are on leave until %s. Are you back?"], date("%b %d", v.u)),
            L["I'm back"], function() Leave.Cancel(); GuildOS:Print(L["Welcome back. Your leave is over."]) end,
            L["Still away"])
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(25, function()
        GuildOS:SafeCall(function()
            if not (GuildOS.db and GuildOS.isGuilded) then return end
            pcall(Leave.SyncGuildNote)   -- drops the tag once a leave has run out
            Leave.Remind(true)
        end)
    end)
    C_Timer.NewTicker(3600, function() GuildOS:SafeCall(Leave.Remind, false) end)
end)

----------------------------------------------------------------------
-- My Toon, "On leave" view
----------------------------------------------------------------------
local REASONS = { "Vacation", "Work", "School", "Moving", "Family", "Break" }

----------------------------------------------------------------------
-- The outlaw look for the same window (reference mockup): header with the clock medal, a card each for the
-- status, how long, the note, the officer message and the past leaves. Same logic as the plain view below;
-- MySpecs_BuildLeave falls back to the plain view when the art is off or anything here fails.
----------------------------------------------------------------------
local function buildArt(view)
    local Art = GuildOS.Art
    local CREAM, GOLD, SOFT, GREEN = { 0.98, 0.94, 0.85 }, { 0.98, 0.82, 0.45 }, { 0.70, 0.67, 0.60 }, { 0.45, 0.86, 0.45 }
    local root = CreateFrame("Frame", nil, view); root:SetAllPoints()
    view.artRoot = root
    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        Art.SetSerif(fs, size, "", kind or "serif")
        fs:SetTextColor(col[1], col[2], col[3]); fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    local function edgeBox(frame, a)
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.02, 0.03, a or 0.92)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
            local t = frame:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.85, 0.66, 0.30, 0.8); t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
    end
    local function btn(par, label, w, h, face, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.12); hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
        b.label = T(b, size or 17, CREAM, "serifBold", "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label)
        function b:Gold(on) self.face:SetTexture(Art.Tex(on and "ld_btn_gold" or "ld_btn_dark")) end
        return b
    end
    local function field(par, x, y, w, h, max, placeholder)
        local box = CreateFrame("Frame", nil, par); box:SetPoint("TOPLEFT", x, y); box:SetSize(w, h); edgeBox(box)
        local ed = CreateFrame("EditBox", nil, box); ed:SetAutoFocus(false); ed:SetMaxLetters(max)
        ed:SetPoint("TOPLEFT", 10, 0); ed:SetPoint("BOTTOMRIGHT", -10, 0)
        Art.SetSerif(ed, 18, "", "serif"); ed:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
        ed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:EnableMouse(true); box:SetScript("OnMouseDown", function() ed:SetFocus() end)
        if placeholder then
            local ph = T(box, 16, SOFT, "italic"); ph:SetPoint("LEFT", 10, 0); ph:SetText(placeholder)
            local function sync() ph:SetShown((ed:GetText() or "") == "") end
            ed:HookScript("OnTextChanged", sync); ed:HookScript("OnEditFocusGained", function() ph:Hide() end)
            ed:HookScript("OnEditFocusLost", sync); ed.syncPlaceholder = sync
        end
        return ed, box
    end
    -- One framed card: gold title with a small picture.
    local function card(y, h, title, icon, tex)
        local c = CreateFrame("Frame", nil, root); c:SetPoint("TOPLEFT", 14, y); c:SetSize(944, h); edgeBox(c, 0.55)
        local ic = c:CreateTexture(nil, "ARTWORK")
        if tex then ic:SetTexture(Art.Tex(tex)) else ic:SetTexture(icon); ic:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
        ic:SetSize(26, 26); ic:SetPoint("TOPLEFT", 14, -8)
        if title then
            local t = T(c, 20, GOLD, "serifBold"); t:SetPoint("TOPLEFT", 48, -10); t:SetText(title)
        end
        return c
    end

    local pick = 14

    -- Header.
    local ring = root:CreateTexture(nil, "ARTWORK"); ring:SetTexture(Art.Tex("medal_events")); ring:SetSize(72, 72); ring:SetPoint("TOPLEFT", 18, -8)
    local clock = root:CreateTexture(nil, "OVERLAY"); clock:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_02")
    clock:SetTexCoord(0.08, 0.92, 0.08, 0.92); clock:SetSize(34, 34); clock:SetPoint("CENTER", ring)
    local title = T(root, 34, GOLD, "serifBold"); title:SetPoint("TOPLEFT", 108, -12); title:SetText(L["Time Away"])
    local sub = T(root, 16, CREAM, "italic"); sub:SetPoint("TOPLEFT", 108, -54); sub:SetWidth(820); sub:SetWordWrap(true); sub:SetJustifyV("TOP")
    sub:SetText(L["Request time away from the guild. You will not be listed as inactive until you are back, and your alts are covered too."])
    local rule = root:CreateTexture(nil, "ARTWORK"); rule:SetColorTexture(0.85, 0.66, 0.30, 0.45); rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 14, -94); rule:SetPoint("TOPRIGHT", -14, -94)

    -- Status.
    local sc = card(-102, 58, nil, nil, "ev_tick")
    local status = T(sc, 20, GREEN, "serifBold"); status:SetPoint("TOPLEFT", 48, -8); status:SetWidth(600)
    local covers = T(sc, 15, SOFT, "italic"); covers:SetPoint("TOPLEFT", 48, -33); covers:SetWidth(600)
    local cancel = btn(sc, L["Cancel my leave"], 160, 34, "ld_btn_dark", 16); cancel:SetPoint("TOPRIGHT", -190, -12)
    local copy = btn(sc, L["Copy Discord post"], 170, 34, "ld_btn_dark", 16); copy:SetPoint("TOPRIGHT", -12, -12)

    -- How long.
    local hc = card(-168, 122, L["How long?"], nil, "ev_header_cal")
    local btns, bx = {}, 16
    for i, ch in ipairs(Leave.CHOICES) do
        local b = btn(hc, L[ch[1]], 118, 38, "ld_btn_dark", 17); b:SetPoint("TOPLEFT", bx, -44)
        btns[i] = b; bx = bx + 126
    end
    local cl = T(hc, 18, CREAM, "serif"); cl:SetPoint("TOPLEFT", 664, -54); cl:SetText(L["Custom:"])
    local custom = field(hc, 738, -44, 70, 38, 12)
    local cl2 = T(hc, 16, SOFT, "italic"); cl2:SetPoint("TOPLEFT", 818, -55); cl2:SetText(L["days or M/D"])
    view.custom = custom
    local calIc = hc:CreateTexture(nil, "ARTWORK"); calIc:SetTexture(Art.Tex("ev_header_cal")); calIc:SetSize(22, 22); calIc:SetPoint("TOPLEFT", 18, -90)
    local preview = T(hc, 18, GREEN, "serifBold"); preview:SetPoint("TOPLEFT", 48, -91); preview:SetWidth(860)

    -- Note, with reason chips.
    local nc = card(-298, 84, L["Note (optional)"], "Interface\\Icons\\INV_Inscription_Pigment06")
    do -- the pencil picture, in place of the scribe pigment
        local ic = nc:CreateTexture(nil, "OVERLAY"); ic:SetTexture(Art.Tex("wt_ic_edit")); ic:SetSize(26, 26); ic:SetPoint("TOPLEFT", 14, -8)
    end
    local note = field(nc, 636, -40, 292, 34, 80, L["Why, if you want to say"])
    local chips, cx = {}, 16
    for i, r in ipairs(REASONS) do
        local b = btn(nc, L[r], 96, 34, "ld_btn_dark", 16); b:SetPoint("TOPLEFT", cx, -40)
        b:SetScript("OnClick", function() note:SetText(r); if note.syncPlaceholder then note.syncPlaceholder() end; view.Paint() end)
        chips[i] = b; cx = cx + 102
    end

    -- Officers only.
    local oc = card(-390, 140, L["Message for the officers (optional)"], "Interface\\Icons\\INV_Letter_15")
    local off = field(oc, 16, -42, 912, 38, 80, L["Only shown to officers, e.g. how to reach you"])
    local cb = CreateFrame("Button", nil, oc); cb:SetSize(28, 28); cb:SetPoint("TOPLEFT", 16, -94)
    local cbFrame = cb:CreateTexture(nil, "BACKGROUND"); cbFrame:SetAllPoints(); cbFrame:SetTexture(Art.Tex("ev_check"))
    local cbTick = cb:CreateTexture(nil, "ARTWORK"); cbTick:SetTexture(Art.Tex("ev_tick")); cbTick:SetSize(26, 26); cbTick:SetPoint("CENTER")
    local cbText = T(oc, 16, CREAM, "serif"); cbText:SetPoint("TOPLEFT", 54, -92); cbText:SetWidth(640); cbText:SetWordWrap(true); cbText:SetJustifyV("TOP")
    local function setTag(on)
        profile().leaveNoteTag = on and true or false
        if not pcall(Leave.SyncGuildNote) or (on and not (CanEditPublicNote and CanEditPublicNote())) then
            GuildOS:Print(L["Your rank cannot edit its guild note, so nothing was written."])
        end
        view.Paint()
    end
    cb:SetScript("OnClick", function() setTag(not profile().leaveNoteTag) end)
    local send = btn(oc, L["Request leave"], 220, 46, "ld_btn_gold", 20); send:SetPoint("BOTTOMRIGHT", -14, 12)

    -- Past leaves.
    local pc = card(-538, 118, L["Your past leaves"], "Interface\\Icons\\INV_Scroll_03")
    local all = btn(pc, L["View all"], 120, 32, "ld_btn_dark", 16); all:SetPoint("TOPRIGHT", -14, -8)
    local hist = {}
    for i = 1, 3 do
        local a = T(pc, 17, CREAM, "serif"); a:SetPoint("TOPLEFT", 18, -44 - (i - 1) * 22); a:SetWidth(260)
        local b = T(pc, 17, SOFT, "serif"); b:SetPoint("TOPLEFT", 290, -44 - (i - 1) * 22); b:SetWidth(620)
        hist[i] = { a, b }
    end

    local function chosenDays()
        local typed = custom:GetText() or ""
        if typed ~= "" then return Leave.ParseCustom(typed) end
        return pick
    end
    local function histLine(e)
        return date("%b %d", e.at) .. " - " .. date("%b %d", e.ended and math.min(e.ended, e.u) or e.u),
            ((e.n or "") ~= "" and e.n or "") .. (e.ended and e.ended < e.u and "  (ended early)" or "")
    end

    function view.Paint()
        local v = Leave.Mine()
        if v then
            status:SetText(string.format(L["On leave until %s"], date("%b %d, %Y", v.u)) .. ((v.n or "") ~= "" and ("  |cffb8b09c" .. v.n .. "|r") or ""))
        else
            status:SetText(L["You are not on leave."])
        end
        local names = {}
        pcall(function()
            local key = GuildOS:KeyOfRosterName(GuildOS.Compat.PlayerName())
            for _, k in ipairs(GuildOS:GetLinkedChars(key) or {}) do names[#names + 1] = k:match("^([^%-]+)") or k end
        end)
        covers:SetText(#names > 1 and (L["Covers all your characters: "] .. table.concat(names, ", ")) or L["Covers this character and any alts linked to it."])
        cancel:SetShown(v ~= nil); copy:SetShown(v ~= nil)
        send.label:SetText(v and L["Change my leave"] or L["Request leave"])
        local typed = (custom:GetText() or "") ~= ""
        for j, bb in ipairs(btns) do bb:Gold((not typed) and Leave.CHOICES[j][2] == pick) end
        local nt = note:GetText() or ""
        for j, bb in ipairs(chips) do bb:Gold(nt == REASONS[j]) end
        local days = chosenDays()
        if days then
            preview:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
            preview:SetText(string.format(L["Back on %s"], date("%a %b %d", Now() + days * DAY)))
        else
            preview:SetTextColor(1, 0.6, 0.4)
            preview:SetText(L["Type a number of days (10) or a return date (12/28)."])
        end
        cbTick:SetShown(profile().leaveNoteTag and true or false)
        local tagDate = date("%m/%d", v and v.u or (Now() + (days or pick) * DAY))
        cbText:SetText(string.format(L["Also put [Leave %s] in my public guild note (needs a rank that can edit it)"], tagDate))
        local h = Leave.History()
        for i = 1, 3 do
            local e = h[#h - i + 1]
            if e then hist[i][1]:SetText((histLine(e))); hist[i][2]:SetText(select(2, histLine(e)))
            else hist[i][1]:SetText(i == 1 and L["None yet."] or ""); hist[i][2]:SetText("") end
        end
        all:SetShown(#h > 3)
    end

    for j, ch in ipairs(Leave.CHOICES) do
        btns[j]:SetScript("OnClick", function() pick = ch[2]; custom:SetText(""); view.Paint() end)
    end
    custom:HookScript("OnTextChanged", function() view.Paint() end)
    note:HookScript("OnTextChanged", function() view.Paint() end)
    send:SetScript("OnClick", function()
        local days, why = chosenDays()
        if not days then
            GuildOS:Print(why == "range" and L["Pick between 1 and 180 days."] or L["Type a number of days (10) or a return date (12/28)."])
            return
        end
        Leave.Request(days, note:GetText() or "", off:GetText() or "")
        GuildOS:Print(L["Your leave is requested. The officers can see it."])
        view.Paint()
    end)
    cancel:SetScript("OnClick", function() Leave.Cancel(); GuildOS:Print(L["Your leave is cancelled."]); view.Paint() end)
    copy:SetScript("OnClick", function()
        local t = Leave.DiscordText()
        if t then GuildOS:ShowExportPopup(L["Discord post"], t, 140) end
    end)
    all:SetScript("OnClick", function()
        local h, lines = Leave.History(), {}
        for i = #h, 1, -1 do
            local a, b = histLine(h[i])
            lines[#lines + 1] = a .. (b ~= "" and ("   " .. b) or "")
        end
        GuildOS:ShowExportPopup(L["Your past leaves"], table.concat(lines, "\n"), 200)
    end)
    view.ownHeader = true
    view:HookScript("OnShow", view.Paint)
    view.Paint()
end

function GuildOS.MySpecs_BuildLeave(view)
    local Art = GuildOS.Art
    if Art and Art.Active and Art.Active() and Art.SetSerif and Art.Tex then
        local ok, err = pcall(buildArt, view)
        if ok then return end
        if view.artRoot then view.artRoot:Hide() end
        view.ownHeader = nil
        view.artError = err
    end
    local UI, C = GuildOS.UI, GuildOS.Colors
    local pick = 14

    local function text(str, size, r, g, b, x, y)
        local t = UI:CreateText(view, str, size, r or C.text.r, g or C.text.g, b or C.text.b)
        t:SetPoint("TOPLEFT", x, y)
        t:SetJustifyH("LEFT")
        return t
    end

    text(L["Request time away"], 12, C.gold.r, C.gold.g, C.gold.b, 10, -10)
    local intro = text(L["Going to be away for a while? Pick when you expect to be back and the officers will see it. Requests are always approved, and you will not be listed as inactive until the date has passed."],
        11, C.textSoft.r, C.textSoft.g, C.textSoft.b, 10, -32)
    intro:SetPoint("RIGHT", view, "RIGHT", -20, 0)
    intro:SetWordWrap(true)

    local status = text("", 12, C.text.r, C.text.g, C.text.b, 10, -70)
    local covers = text("", 10, C.textDim.r, C.textDim.g, C.textDim.b, 10, -90)

    -- How long: the buttons, or a custom length.
    local btns, x = {}, 10
    for i, ch in ipairs(Leave.CHOICES) do
        local b = UI:CreateButton(view, L[ch[1]], 96, 24)
        b:SetPoint("TOPLEFT", x, -114)
        b:SetScript("OnClick", function() pick = ch[2]; view.custom:SetText(""); view.Paint() end)
        btns[i] = b
        x = x + 102
    end
    local custom = UI:CreateInput(view, 190, 24, { max = 12, placeholder = L["Custom: days or M/D"] })
    custom:SetPoint("TOPLEFT", x + 4, -114)
    view.custom = custom
    local preview = text("", 11, C.ok and C.ok.r or 0.4, C.ok and C.ok.g or 0.85, C.ok and C.ok.b or 0.4, 10, -144)

    -- Note, with reason presets.
    text(L["Note (optional)"], 11, nil, nil, nil, 10, -170)
    local box = UI:CreateInput(view, 380, 22, { max = 80, placeholder = L["Why, if you want to say"] })
    box:SetPoint("TOPLEFT", 10, -188)
    local rx = 10
    for _, r in ipairs(REASONS) do
        local b = UI:CreateButton(view, L[r], 62, 20)
        b:SetPoint("TOPLEFT", rx, -216)
        b:SetScript("OnClick", function() box:SetText(r) end)
        rx = rx + 66
    end

    -- A line for the officers only.
    text(L["Message for the officers (optional)"], 11, nil, nil, nil, 10, -246)
    local offBox = UI:CreateInput(view, 380, 22, { max = 80, placeholder = L["Only shown to officers, e.g. how to reach you"] })
    offBox:SetPoint("TOPLEFT", 10, -264)

    -- The guild note tag.
    local tagCheck = UI:CreateCheckbox(view, "", 20)
    tagCheck:SetPoint("TOPLEFT", 8, -296)
    text(L["Also put [Leave 12/15] in my public guild note (needs a rank that can edit it)"], 11, nil, nil, nil, 34, -299)
    tagCheck.checkbox.onChanged = function(_, checked)
        profile().leaveNoteTag = checked and true or false
        if not pcall(Leave.SyncGuildNote) or (checked and not (CanEditPublicNote and CanEditPublicNote())) then
            GuildOS:Print(L["Your rank cannot edit its guild note, so nothing was written."])
        end
    end

    local send = UI:SetButtonVariant(UI:CreateButton(view, L["Request leave"], 130, 26), "primary")
    send:SetPoint("TOPLEFT", 10, -330)
    local cancel = UI:CreateButton(view, L["Cancel my leave"], 130, 26)
    cancel:SetPoint("LEFT", send, "RIGHT", 8, 0)
    local copy = UI:CreateButton(view, L["Copy Discord post"], 140, 26)
    copy:SetPoint("LEFT", cancel, "RIGHT", 8, 0)

    -- History, newest first.
    text(L["Your past leaves"], 12, C.gold.r, C.gold.g, C.gold.b, 10, -378)
    local hist = {}
    for i = 1, 5 do hist[i] = text("", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b, 10, -398 - (i - 1) * 16) end
    text(L["Officers: type \"leave\" in the Ledger search to list members on leave."], 10, C.textDim.r, C.textDim.g, C.textDim.b, 10, -490)

    local function chosenDays()
        local typed = custom:GetText() or ""
        if typed ~= "" then return Leave.ParseCustom(typed) end
        return pick
    end

    function view.Paint()
        local v = Leave.Mine()
        if v then
            status:SetText("|cff66dd66" .. string.format(L["On leave until %s"], date("%b %d, %Y", v.u)) .. "|r"
                .. (v.n ~= "" and ("  |cff999999" .. v.n .. "|r") or ""))
        else
            status:SetText("|cff999999" .. L["You are not on leave."] .. "|r")
        end
        -- Which characters it covers: this one and its linked alts.
        local names = {}
        pcall(function()
            local key = GuildOS:KeyOfRosterName(GuildOS.Compat.PlayerName())
            for _, k in ipairs(GuildOS:GetLinkedChars(key) or {}) do names[#names + 1] = k:match("^([^%-]+)") or k end
        end)
        covers:SetText(#names > 1 and (L["Covers all your characters: "] .. table.concat(names, ", ")) or L["Covers this character and any alts linked to it."])
        cancel:SetShown(v ~= nil)
        copy:SetShown(v ~= nil)
        send.label:SetText(v and L["Change my leave"] or L["Request leave"])
        local typed = (custom:GetText() or "") ~= ""
        for j, bb in ipairs(btns) do UI:SetSelected(bb, (not typed) and Leave.CHOICES[j][2] == pick) end
        local days = chosenDays()
        if days then preview:SetText(string.format(L["Back on %s"], date("%a %b %d", Now() + days * DAY)))
        else preview:SetText("|cffff9966" .. L["Type a number of days (10) or a return date (12/28)."] .. "|r") end
        tagCheck.checkbox:SetChecked(profile().leaveNoteTag and true or false)
        local h = Leave.History()
        for i = 1, 5 do
            local e = h[#h - i + 1]
            hist[i]:SetText(e and (date("%b %d", e.at) .. " to " .. date("%b %d", e.ended and math.min(e.ended, e.u) or e.u)
                .. ((e.n or "") ~= "" and ("  " .. e.n) or "") .. (e.ended and e.ended < e.u and "  (ended early)" or "")) or (i == 1 and L["None yet."] or ""))
        end
    end

    pcall(custom.HookScript, custom, "OnTextChanged", function() view.Paint() end)
    send:SetScript("OnClick", function()
        local days, why = chosenDays()
        if not days then
            GuildOS:Print(why == "range" and L["Pick between 1 and 180 days."] or L["Type a number of days (10) or a return date (12/28)."])
            return
        end
        Leave.Request(days, box:GetText() or "", offBox:GetText() or "")
        GuildOS:Print(L["Your leave is requested. The officers can see it."])
        view.Paint()
    end)
    cancel:SetScript("OnClick", function() Leave.Cancel(); GuildOS:Print(L["Your leave is cancelled."]); view.Paint() end)
    copy:SetScript("OnClick", function()
        local t = Leave.DiscordText()
        if t then GuildOS:ShowExportPopup(L["Discord post"], t, 140) end
    end)
    view:HookScript("OnShow", view.Paint)
    view.Paint()
end

-- /timeaway alone opens the tab. With a length it sets the leave straight away, so a line copied from the
-- Outlaws app does the same as the tab: "/timeaway 14 Visiting family" (days) or "/timeaway 12/28 Vacation"
-- (the return date), the note optional. "/timeaway back" ends it.
Leave.BACK_WORDS = { back = true, off = true, cancel = true, ["end"] = true }

function Leave.Slash(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "" then return openTab() end
    if Leave.BACK_WORDS[msg:lower()] then
        if Leave.Mine() then
            Leave.Cancel()
            GuildOS:Print(L["Welcome back. Your leave is over."])
        else
            GuildOS:Print(L["You are not on leave."])
        end
        return
    end
    local length, note = msg:match("^(%S+)%s*(.*)$")
    local days = Leave.ParseCustom(length)
    if not days then
        GuildOS:Print(L["Type /timeaway with the days or the date you are back, and a note if you like: /timeaway 14 Visiting family"])
        return
    end
    local v = Leave.Request(days, note)
    GuildOS:Print(string.format(L["You are on leave until %s."], date("%b %d", v.u)))
end

-- Not "/leave": that is the game's own command for leaving a chat channel.
SLASH_OUTLAWOSLEAVE1 = "/timeaway"
SlashCmdList.OUTLAWOSLEAVE = function(msg) GuildOS:SafeCall(Leave.Slash, msg) end
