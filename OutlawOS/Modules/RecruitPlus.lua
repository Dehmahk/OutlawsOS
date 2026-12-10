----------------------------------------------------------------------
-- Guild OS - Recruitment Plus: the data side of the Recruitment tab's extra views (Pipeline, Activity,
-- Analytics, Templates, Alumni) and its quality-of-life helpers (counters, fit, history, sponsor
-- suggestion, trial reminders). Nothing here draws: UI/RecruitPlusPanel.lua does.
--
-- Everything is LOCAL to this officer's client (GuildOS.db.recruitPlus). The log is a record of what
-- this officer saw and did; it does not sync, so it cannot be used to forge another officer's actions.
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local RP = {}
GuildOS.RecruitPlus = RP

local DAY = 86400
local LOG_MAX = 400
local ALUMNI_MAX = 500

RP.STAGES = { "prospect", "applied", "contacted", "trial", "ready", "member" }
RP.STAGE_LABEL = {
    prospect = "Prospect", applied = "Applied", contacted = "Contacted",
    trial = "Trial", ready = "Ready", member = "Member",
}
-- Stages a person can be moved to by hand. The rest follow the trial itself.
RP.MANUAL = { prospect = true, applied = true, contacted = true }

local function now() return GetServerTime and GetServerTime() or time() end
local function shortOf(s) return type(s) == "string" and (s:match("^([^-]+)") or s) or "" end
local function me() return shortOf(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or "") end
local function TT() return GuildOS.TrialTracker end
local function JR() return GuildOS.JoinRequests end

function RP:DB()
    if not GuildOS.db then return { log = {}, pipeline = {}, alumni = {}, remind = {}, seen = {} } end
    local d = GuildOS.db.recruitPlus
    if type(d) ~= "table" then d = {}; GuildOS.db.recruitPlus = d end
    d.log = type(d.log) == "table" and d.log or {}
    d.pipeline = type(d.pipeline) == "table" and d.pipeline or {}
    d.alumni = type(d.alumni) == "table" and d.alumni or {}
    d.remind = type(d.remind) == "table" and d.remind or {}
    d.seen = type(d.seen) == "table" and d.seen or {}
    return d
end

local function changed()
    RP._countsAt = nil
    if GuildOS.PeopleDashRefresh then pcall(GuildOS.PeopleDashRefresh) end
    if RP.OnChanged then pcall(RP.OnChanged) end
end

----------------------------------------------------------------------
-- Activity log (7)
----------------------------------------------------------------------
RP.KINDS = {
    request = "Request", approved = "Approved", invited = "Invited", declined = "Declined", denied = "Denied",
    extended = "Extended", claimed = "Claimed", sponsor = "Sponsor", note = "Note", contacted = "Contacted",
    prospect = "Prospect", alumni = "Alumni", closed = "Closed",
}

function RP:Log(kind, name, text)
    local d = self:DB()
    d.log[#d.log + 1] = { t = now(), who = me(), kind = kind, name = shortOf(name), text = text and tostring(text):sub(1, 120) or nil }
    while #d.log > LOG_MAX do table.remove(d.log, 1) end
    changed()
end

----------------------------------------------------------------------
-- Alumni: declined, left or removed (10)
----------------------------------------------------------------------
function RP:AddAlumni(name, kind, reason)
    name = shortOf(name)
    if name == "" then return end
    local d = self:DB()
    local n = 0
    for _ in pairs(d.alumni) do n = n + 1 end
    if n >= ALUMNI_MAX and not d.alumni[name:lower()] then return end
    d.alumni[name:lower()] = { name = name, kind = kind or "declined", t = now(), by = me(), reason = reason and tostring(reason):sub(1, 80) or nil }
    changed()
end

function RP:AlumniOf(name)
    return self:DB().alumni[shortOf(name):lower()]
end

function RP:RemoveAlumni(name)
    self:DB().alumni[shortOf(name):lower()] = nil
    changed()
end

function RP:AlumniList()
    local out = {}
    for _, a in pairs(self:DB().alumni) do out[#out + 1] = a end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

----------------------------------------------------------------------
-- Prospects and the pipeline (6, 25)
----------------------------------------------------------------------
function RP:AddProspect(name, info)
    name = shortOf(name)
    if name == "" then return false end
    local d = self:DB()
    local key = name:lower()
    local p = d.pipeline[key]
    if not p then
        p = { name = name, stage = "prospect", t = now() }
        d.pipeline[key] = p
        self:Log("prospect", name, info and info.src or nil)
    end
    if type(info) == "table" then
        p.class = info.class or p.class
        p.level = info.level or p.level
        p.src = info.src or p.src
        p.note = info.note or p.note
        if info.stage and RP.MANUAL[info.stage] then p.stage = info.stage end
    end
    changed()
    return true
end

function RP:SetStage(name, stage)
    if not RP.MANUAL[stage] then return false end
    local d = self:DB()
    local key = shortOf(name):lower()
    local p = d.pipeline[key]
    if not p then p = { name = shortOf(name), t = now() }; d.pipeline[key] = p end
    p.stage = stage
    changed()
    return true
end

function RP:SetProspectNote(name, text)
    local p = self:DB().pipeline[shortOf(name):lower()]
    if p then p.note = text ~= "" and text:sub(1, 120) or nil; changed() end
end

function RP:RemoveProspect(name)
    self:DB().pipeline[shortOf(name):lower()] = nil
    changed()
end

function RP:MarkContacted(name)
    name = shortOf(name)
    if name == "" then return end
    local p = self:DB().pipeline[name:lower()]
    if p and p.stage == "prospect" then p.stage = "contacted" end
    self:Log("contacted", name, nil)
end

local function openRequests()
    local out, jr = {}, JR()
    if not jr then return out end
    local ok, list = pcall(jr.List, jr)
    if not ok or type(list) ~= "table" then return out end
    for _, r in ipairs(list) do if r.status == "open" then out[#out + 1] = r end end
    return out
end
RP.OpenRequests = openRequests

-- Every person the pipeline shows, with the stage the facts put them in. A trial's stage always follows
-- the trial; before that a person is where they were last put by hand, or "applied" when they asked.
function RP:PipelineRows()
    local d, tt = self:DB(), TT()
    local rows, byName = {}, {}
    local function add(name, row)
        local k = name:lower()
        local have = byName[k]
        if have then
            for f, v in pairs(row) do if have[f] == nil or f == "stage" then have[f] = v end end
            return have
        end
        row.name = name
        byName[k] = row
        rows[#rows + 1] = row
        return row
    end
    for _, p in pairs(d.pipeline) do
        add(p.name, { stage = p.stage or "prospect", class = p.class, level = p.level, note = p.note, src = p.src, at = p.t, manual = true })
    end
    for _, r in ipairs(openRequests()) do
        local k = shortOf(r.character):lower()
        local have = byName[k]
        local st = (have and (have.stage == "contacted") and "contacted") or "applied"
        local note = r.note and r.note ~= "" and r.note or nil
        add(shortOf(r.character), { stage = st, class = r.class, level = r.level, note = note, src = r.source == "site" and "site" or "game", at = r.at, request = r.id, manual = true })
    end
    if tt and GuildOS.db and GuildOS.db.trials then
        local t0 = now()
        for key, trial in pairs(GuildOS.db.trials) do
            if type(trial) == "table" then
                local short = shortOf(key)
                local st
                if tt:IsUnresolved(trial) and not tt:HasLeft(trial) then
                    st = tt:IsReady(trial, t0) and "ready" or "trial"
                elseif trial.status == tt.STATUS.APPROVED and (t0 - (tonumber(trial.resolvedDate) or 0)) < 14 * DAY then
                    st = "member"
                end
                if st then
                    local m = GuildOS.db.members and GuildOS.db.members[key]
                    add(short, { stage = st, class = m and m.class, level = m and m.level, trial = key, at = tonumber(trial.startDate), manual = false,
                        sponsor = trial.sponsor, ends = tt:EndOf(trial) })
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
        return a.name < b.name
    end)
    return rows
end

----------------------------------------------------------------------
-- Templates (9)
----------------------------------------------------------------------
RP.DEFAULT_TEMPLATES = {
    { name = "First whisper", text = "Hey {name}! I'm {me} from {guild}. We're a friendly, active guild with raids and a Discord. Interested in hearing more?" },
    { name = "Welcome", text = "Welcome to {guild}, {name}! Join our Discord {discord}, install OutlawOS, and say hi in guild chat. Ask me anything." },
    { name = "Trial check-in", text = "Hi {name}, {me} here. Quick check-in on your trial with {guild}: how is it going? Anything I can help with?" },
    { name = "Trial ending", text = "Hi {name}, your trial with {guild} is wrapping up soon. Please make sure you are on Discord ({discord}) and have OutlawOS installed." },
    { name = "Ask for main", text = "Hey {name}, is this your main or an alt? If it's an alt, who is your main? Thanks!" },
    { name = "Discord invite", text = "Here's our Discord, {name}: {discord}. Join and use /register so we can link you up." },
    { name = "Not a fit", text = "Hi {name}, thanks for applying to {guild}. We aren't able to take you right now, but you're welcome to reapply later. Good luck out there!" },
}

function RP:Templates()
    local d = self:DB()
    if type(d.templates) ~= "table" then
        d.templates = {}
        for i, t in ipairs(RP.DEFAULT_TEMPLATES) do d.templates[i] = { name = t.name, text = t.text } end
    end
    return d.templates
end

function RP:ResetTemplates()
    self:DB().templates = nil
    self:Templates()
    changed()
end

function RP:Discord()
    local rec = GuildOS.db and GuildOS.db.recruitment
    local link = rec and rec.discord
    if type(link) == "string" and link ~= "" then return link end
    return "discord.gg/AdD9kFnQWu"
end

-- {name} {class} {me} {guild} {discord}
function RP:Fill(text, name, class)
    text = tostring(text or "")
    local classText = class and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class) or "adventurer"
    local map = {
        name = shortOf(name) ~= "" and shortOf(name) or "friend",
        class = classText, me = me(), guild = (GetGuildInfo and GetGuildInfo("player")) or "our guild",
        discord = self:Discord(),
    }
    return (text:gsub("{(%a+)}", function(k) return map[k] end))
end

-- A whisper is cut at 255 characters.
function RP:Whisper(name, text, class)
    if not name or name == "" then return end
    local msg = self:Fill(text, name, class):sub(1, 254)
    if ChatFrame_OpenChat then
        local target = (GuildOS.WhisperTarget and GuildOS:WhisperTarget(name)) or name
        ChatFrame_OpenChat("/w " .. target .. " " .. msg)
    end
end

----------------------------------------------------------------------
-- History (12) and fit (11)
----------------------------------------------------------------------
function RP:HistoryOf(name)
    local out = {}
    name = shortOf(name)
    if name == "" then return out end
    local low = name:lower()
    local a = self:AlumniOf(name)
    if a then
        out[#out + 1] = string.format("%s %s%s", a.kind == "left" and "Left the guild" or (a.kind == "removed" and "Removed" or "Declined"),
            date("%b %d", a.t or 0), a.reason and (" (" .. a.reason .. ")") or "")
    end
    local jr = JR()
    if jr then
        local ok, list = pcall(jr.List, jr)
        if ok and type(list) == "table" then
            local n = 0
            for _, r in ipairs(list) do
                if shortOf(r.character):lower() == low and r.status ~= "open" and r.status ~= "removed" then n = n + 1 end
            end
            if n > 0 then out[#out + 1] = string.format("Asked before %dx", n) end
        end
    end
    if GuildOS.db and GuildOS.db.trials then
        for key, trial in pairs(GuildOS.db.trials) do
            if type(trial) == "table" and shortOf(key):lower() == low and TT() and not TT():IsUnresolved(trial) then
                out[#out + 1] = "Past trial: " .. tostring(trial.status)
                break
            end
        end
    end
    local links = GuildOS.db and GuildOS.db.altLinks
    if type(links) == "table" and GuildOS.AltRootOf then
        for key in pairs(links) do
            if shortOf(key):lower() == low then
                local root = GuildOS.AltRootOf(links, key)
                if root and shortOf(root):lower() ~= low then out[#out + 1] = "Alt of " .. shortOf(root) end
                break
            end
        end
    end
    local E = GuildOS.EKO
    if E and E.Roster then
        local ok, roster = pcall(E.Roster, E)
        if ok and type(roster) == "table" and roster[name] then out[#out + 1] = "Already in the guild" end
    end
    return out
end

local ROLE_LABEL = { tank = "Tank", healer = "Healer", mdps = "Melee DPS", rdps = "Ranged DPS" }

-- The first core with an open slot the person's class (and the role they asked for) can fill.
function RP:FitFor(class, role)
    local CM = GuildOS.CoreManager
    if not CM or not class or not CM.GetSortedNames then return nil end
    local can = CM.CLASS_ROLES and CM.CLASS_ROLES[class]
    if not can then return nil end
    local want = {}
    if role == "TANK" then want = { "tank" }
    elseif role == "HEALER" then want = { "healer" }
    elseif role == "DPS" then want = { "mdps", "rdps" }
    else want = { "tank", "healer", "mdps", "rdps" } end
    local best
    for _, core in ipairs(CM:GetSortedNames()) do
        local ok, open = pcall(CM.OpenSlots, CM, core)
        if ok and type(open) == "table" then
            for _, r in ipairs(want) do
                if can[r] and (open[r] or 0) > 0 then
                    best = best or { core = core, role = r, label = ROLE_LABEL[r] }
                end
            end
        end
    end
    return best
end

----------------------------------------------------------------------
-- Sponsor workload and suggestion (20)
----------------------------------------------------------------------
function RP:SponsorLoads()
    local tt = TT()
    local loads, ever = {}, {}
    if tt and GuildOS.db and GuildOS.db.trials then
        for _, trial in pairs(GuildOS.db.trials) do
            if type(trial) == "table" and trial.sponsor and not tt.IsAutoSponsor(trial.sponsor) then
                local s = shortOf(trial.sponsor)
                ever[s] = (ever[s] or 0) + 1
                if tt:IsUnresolved(trial) then loads[s] = (loads[s] or 0) + 1 end
            end
        end
    end
    local out = {}
    local E = GuildOS.EKO
    local roster = {}
    if E and E.Roster then local ok, r = pcall(E.Roster, E); if ok and type(r) == "table" then roster = r end end
    for s in pairs(ever) do
        local m = roster[s]
        out[#out + 1] = { name = s, open = loads[s] or 0, total = ever[s], online = m and m.online and true or false, inGuild = m ~= nil }
    end
    local mine = me()
    if mine ~= "" and not ever[mine] then out[#out + 1] = { name = mine, open = 0, total = 0, online = true, inGuild = true } end
    table.sort(out, function(a, b)
        if a.online ~= b.online then return a.online end
        if a.open ~= b.open then return a.open < b.open end
        return a.name < b.name
    end)
    return out
end

function RP:SuggestSponsor()
    local best
    for _, s in ipairs(self:SponsorLoads()) do
        if s.inGuild and (not best or (s.online and not best.online) or (s.online == best.online and s.open < best.open)) then best = s end
    end
    return best
end

----------------------------------------------------------------------
-- Counters and badge (21, 22)
----------------------------------------------------------------------
function RP:Counts()
    local t = GetTime and GetTime() or 0
    if self._counts and self._countsAt and t - self._countsAt < 4 then return self._counts end
    local c = { requests = #openRequests(), ready = 0, ending = 0, unclaimed = 0, prospects = 0, stale = 0 }
    local tt = TT()
    if tt and GuildOS.db and GuildOS.db.trials then
        local n = now()
        for _, trial in pairs(GuildOS.db.trials) do
            if type(trial) == "table" and tt:IsUnresolved(trial) and not tt:HasLeft(trial) then
                if tt:IsReady(trial, n) then c.ready = c.ready + 1
                else
                    local left = (tt:EndOf(trial) - n) / DAY
                    if left <= 2 then c.ending = c.ending + 1 end
                end
            end
        end
    end
    if GuildOS.TrialClaims and GuildOS.TrialClaims.Count then
        local ok, n = pcall(GuildOS.TrialClaims.Count, GuildOS.TrialClaims)
        c.unclaimed = ok and tonumber(n) or 0
    end
    for _ in pairs(self:DB().pipeline) do c.prospects = c.prospects + 1 end
    c.badge = c.requests + c.ready
    self._counts, self._countsAt = c, t
    return c
end

-- A gold count on the Recruitment tab while something waits: requests to answer and trials ready.
function RP:PaintBadge()
    local UI = GuildOS.UI
    -- Only a window that is already open or built: a timer must never build it (in combat the game blocks that).
    local win = GuildOS.RosterFrame
    if not (win and win.tabs) then return end
    local n = (GuildOS.CanRecruit and GuildOS:CanRecruit()) and self:Counts().badge or 0
    for _, tab in ipairs(win.tabs) do
        if tab.key == "recruitment" then
            local b = tab.rpBadge
            if not b then
                b = CreateFrame("Frame", nil, tab)
                b:SetSize(20, 16); b:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 2, 6); b:SetFrameLevel(tab:GetFrameLevel() + 5)
                b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.85, 0.30, 0.18, 0.95)
                b.t = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); b.t:SetPoint("CENTER"); b.t:SetTextColor(1, 1, 1)
                tab.rpBadge = b
            end
            b:SetShown(n > 0)
            if n > 0 then
                b.t:SetText(n > 99 and "99+" or tostring(n))
                b:SetWidth(math.max(18, (b.t:GetStringWidth() or 10) + 10))
            end
        end
    end
end

----------------------------------------------------------------------
-- Sponsor reminders (16): halfway through, and the last day. Once each.
----------------------------------------------------------------------
function RP:CheckReminders()
    local tt = TT()
    if not tt or not GuildOS.db or not GuildOS.db.trials then return end
    local mine, d, n = me():lower(), self:DB(), now()
    for key, trial in pairs(GuildOS.db.trials) do
        if type(trial) == "table" and tt:IsUnresolved(trial) and not tt:HasLeft(trial)
            and trial.sponsor and shortOf(trial.sponsor):lower() == mine then
            local start, ends = tonumber(trial.startDate) or n, tt:EndOf(trial)
            local total = math.max(1, ends - start)
            local short = shortOf(key)
            local stamp = tostring(start)
            if n >= ends - DAY and not d.remind[key .. ":last:" .. stamp] then
                d.remind[key .. ":last:" .. stamp] = true
                GuildOS:Print(string.format("|cffFFD700Trial reminder:|r %s's trial ends within a day. Check in and decide.", short))
            elseif n >= start + total / 2 and n < ends - DAY and not d.remind[key .. ":half:" .. stamp] then
                d.remind[key .. ":half:" .. stamp] = true
                GuildOS:Print(string.format("|cffFFD700Trial reminder:|r %s is halfway through their trial. A quick check-in goes a long way.", short))
            end
        end
    end
end

----------------------------------------------------------------------
-- Analytics (8)
----------------------------------------------------------------------
function RP:Analytics()
    local tt = TT()
    local n = now()
    local weeks = {}
    for i = 1, 8 do weeks[i] = { started = 0, approved = 0, declined = 0, requests = 0 } end
    local function wk(t)
        if not t or t <= 0 then return nil end
        local i = math.floor((n - t) / (7 * DAY)) + 1
        return (i >= 1 and i <= 8) and i or nil
    end
    local resolved, approved, lenSum, lenN = 0, 0, 0, 0
    local sponsors = {}
    if tt and GuildOS.db and GuildOS.db.trials then
        for _, trial in pairs(GuildOS.db.trials) do
            if type(trial) == "table" then
                local i = wk(tonumber(trial.startDate))
                if i then weeks[i].started = weeks[i].started + 1 end
                local decided = trial.status == tt.STATUS.APPROVED or trial.status == tt.STATUS.DENIED or trial.status == tt.STATUS.CLOSED
                if decided then
                    resolved = resolved + 1
                    local okay = trial.status == tt.STATUS.APPROVED
                    if okay then approved = approved + 1 end
                    local rd = tonumber(trial.resolvedDate)
                    if rd and tonumber(trial.startDate) then
                        lenSum, lenN = lenSum + (rd - trial.startDate) / DAY, lenN + 1
                        local j = wk(rd)
                        if j then
                            if okay then weeks[j].approved = weeks[j].approved + 1 else weeks[j].declined = weeks[j].declined + 1 end
                        end
                    end
                    local sp = trial.sponsor and not tt.IsAutoSponsor(trial.sponsor) and shortOf(trial.sponsor) or nil
                    if sp then
                        local s = sponsors[sp] or { name = sp, trials = 0, approved = 0 }
                        s.trials, s.approved = s.trials + 1, s.approved + (okay and 1 or 0)
                        sponsors[sp] = s
                    end
                end
            end
        end
    end
    local waitSum, waitN, srcs = 0, 0, {}
    local jr = JR()
    if jr then
        local ok, list = pcall(jr.List, jr)
        if ok and type(list) == "table" then
            for _, r in ipairs(list) do
                local i = wk(r.at)
                if i then weeks[i].requests = weeks[i].requests + 1 end
                if r.decidedAt and r.at then waitSum, waitN = waitSum + (r.decidedAt - r.at) / 3600, waitN + 1 end
                local src = r.source == "site" and "Website" or "In game"
                local s = srcs[src] or { name = src, total = 0, invited = 0 }
                s.total = s.total + 1
                if r.status == "invited" then s.invited = s.invited + 1 end
                srcs[src] = s
            end
        end
    end
    local sp = {}
    for _, s in pairs(sponsors) do sp[#sp + 1] = s end
    table.sort(sp, function(a, b) if a.approved ~= b.approved then return a.approved > b.approved end return a.name < b.name end)
    local sr = {}
    for _, s in pairs(srcs) do sr[#sr + 1] = s end
    table.sort(sr, function(a, b) return a.total > b.total end)
    return {
        weeks = weeks, resolved = resolved, approved = approved,
        conversion = resolved > 0 and (approved / resolved) or nil,
        avgLen = lenN > 0 and (lenSum / lenN) or nil,
        avgWaitHours = waitN > 0 and (waitSum / waitN) or nil,
        sponsors = sp, sources = sr,
    }
end

----------------------------------------------------------------------
-- Hooks: wrap the existing actions so the log, alumni and pipeline learn from them
----------------------------------------------------------------------
local function wrap(obj, name, before, after)
    local orig = obj and obj[name]
    if type(orig) ~= "function" or obj["_rp_" .. name] then return end
    obj["_rp_" .. name] = orig
    obj[name] = function(...)
        local ctx
        if before then local ok, c = pcall(before, ...); if ok then ctx = c end end
        local r1, r2, r3 = orig(...)
        if after then pcall(after, ctx, r1, r2, r3, ...) end
        return r1, r2, r3
    end
end

local function requestById(id)
    local jr = JR()
    if not jr then return nil end
    local ok, list = pcall(jr.List, jr)
    if not ok then return nil end
    for _, r in ipairs(list or {}) do if r.id == id then return r end end
end

function RP:Hook()
    if self._hooked then return end
    self._hooked = true
    local jr, tt, cl, sc = JR(), TT(), GuildOS.TrialClaims, GuildOS.RecruitScanner

    if jr then
        -- Decide: the one place a request is closed. Declines also go to the alumni list.
        wrap(jr, "Decide", function(_, id)
            local r = requestById(id)
            return r and { name = r.character, was = r.status } or nil
        end, function(ctx, ok, _, _, _, id, status, reason)
            if not ctx or not ok or ctx.was ~= "open" then return end
            if status == "declined" then
                local why = reason and jr.REASONS and jr.REASONS[reason] or nil
                RP:Log("declined", ctx.name, why)
                RP:AddAlumni(ctx.name, "declined", why)
            elseif status == "invited" then
                RP:Log("invited", ctx.name, nil)
                local p = RP:DB().pipeline[shortOf(ctx.name):lower()]
                if p then p.stage = "applied" end
            end
        end)
        -- Approve: a heads-up when the name was declined or left before.
        wrap(jr, "Approve", function(_, id)
            local r = requestById(id)
            local a = r and RP:AlumniOf(r.character)
            if a then
                GuildOS:Print(string.format("|cffFF6600Heads up:|r %s was %s on %s%s.", shortOf(r.character),
                    a.kind == "left" and "a member who left" or a.kind, date("%b %d", a.t or 0), a.reason and (" (" .. a.reason .. ")") or ""))
            end
        end, nil)
        -- New requests, once each.
        jr:Listen(function()
            local d = RP:DB()
            for _, r in ipairs(openRequests()) do
                if not d.seen[r.id] then
                    d.seen[r.id] = now()
                    if now() - (r.at or 0) < DAY then RP:Log("request", r.character, r.class and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[r.class]) or r.class) or nil) end
                end
            end
            if RP.PaintBadge then RP:PaintBadge() end
        end)
    end

    if tt then
        wrap(tt, "UpdateStatus", nil, function(_, ok, _, _, _, key, status, reason)
            if not ok then return end
            local nm = shortOf(key)
            if status == tt.STATUS.APPROVED then RP:Log("approved", nm, reason)
            elseif status == tt.STATUS.DENIED then RP:Log("denied", nm, reason); RP:AddAlumni(nm, "declined", reason or "trial")
            elseif status == tt.STATUS.CLOSED then RP:Log("closed", nm, reason) end
        end)
        wrap(tt, "UpdateMany", nil, function(_, count, _, _, _, keys, status, reason)
            if type(count) ~= "number" or count <= 0 or type(keys) ~= "table" then return end
            for _, key in ipairs(keys) do
                local nm = shortOf(key)
                if status == tt.STATUS.APPROVED then RP:Log("approved", nm, reason)
                elseif status == tt.STATUS.DENIED then RP:Log("denied", nm, reason); RP:AddAlumni(nm, "declined", reason or "trial")
                elseif status == tt.STATUS.CLOSED then RP:Log("closed", nm, reason) end
            end
        end)
        wrap(tt, "Extend", nil, function(_, ok, _, _, _, key, days)
            if ok then RP:Log("extended", shortOf(key), "+" .. tostring(days or 7) .. " days") end
        end)
        wrap(tt, "SetSponsor", nil, function(_, ok, _, _, _, key, who)
            if ok then RP:Log("sponsor", shortOf(key), "sponsor: " .. tostring(who)) end
        end)
        wrap(tt, "AddTrialNote", nil, function(_, _, _, _, _, _, key, text)
            RP:Log("note", shortOf(key), text)
        end)
        wrap(tt, "OnLeave", nil, function(_, _, _, _, _, _, name)
            if name and tt:IsTrial(name) then RP:AddAlumni(name, "left", "left during trial") end
        end)
    end

    if cl then
        wrap(cl, "Send", nil, function(_, _, _, _, _, _, name)
            if type(name) == "string" then RP:Log("claimed", name, nil) end
        end)
    end

    if sc and sc.WhisperSelected then
        wrap(sc, "WhisperSelected", nil, function(_, _, _, _, _, _, names)
            if type(names) == "table" then for _, nm in ipairs(names) do RP:MarkContacted(nm) end end
        end)
    end

    -- Reminders at login and every half hour.
    if C_Timer and C_Timer.After then
        C_Timer.After(25, function() RP:CheckReminders(); RP:PaintBadge() end)
        if C_Timer.NewTicker then
            C_Timer.NewTicker(1800, function() RP:CheckReminders() end)
            C_Timer.NewTicker(60, function() RP:PaintBadge() end)
        end
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    C_Timer.After(4, function() GuildOS:SafeCall(RP.Hook, RP) end)
end)
