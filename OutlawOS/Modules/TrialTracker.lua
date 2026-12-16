----------------------------------------------------------------------
-- Guild OS - Trial Member Tracker
-- Tracks trial/recruit members: start date, evaluation notes, status
-- Progress snapshots for iLvl and attunement tracking
--
-- The length of a trial is the guild's (issue #249): whole days, set by an officer in the Trials
-- panel and kept on every client the way the officer threshold is (guildcfg, newest stamp wins).
-- A trial's end is never read from the record: it is its start plus the guild's length, worked out
-- every time, so a change of length moves every running trial, up or down, and an officer still on a
-- version before it, who keeps sending whole trials with the end they had, cannot undo that.
----------------------------------------------------------------------
local TrialTracker = {}
GuildOS.TrialTracker = TrialTracker
local L = GuildOS.L

-- Trial status values
TrialTracker.STATUS = {
    TRIAL    = "trial",
    APPROVED = "approved",
    DENIED   = "denied",
    -- Written only by clients before #249, when their own end passed. Read as a trial nobody has
    -- decided yet: whether it is still running is worked out like any other's.
    EXPIRED  = "expired",
    -- Closed by an officer without a decision (stale trials swept away); never touches a rank.
    CLOSED   = "closed",
}

local DAY = 86400
TrialTracker.DEFAULT_DAYS = 30   -- a guild that never chose a length
TrialTracker.MIN_DAYS = 1
TrialTracker.MAX_DAYS = 90
local STAMP_FUTURE_SLACK = 300   -- seconds a stamp may run ahead of this client's clock, as the officer threshold's
-- Seconds after a login or /reload before the roster is compared: the guild's settings and the other
-- officers' trials arrive a few seconds after login (CommSystem's request answers), and a catch-up run
-- before them reads a switch or a trial list the guild has already changed.
TrialTracker.SETTLE_SECONDS = 60

-- Who a trial started for a newcomer names as its sponsor: no officer vouched for them, and the same
-- name on every client lets two officers' copies of one join meet as one (Merge).
TrialTracker.AUTO_SPONSOR = "Guild OS"

-- No officer vouched for the trial: the placeholder, or nothing at all.
function TrialTracker.IsAutoSponsor(sponsor)
    return sponsor == nil or sponsor == "" or sponsor == TrialTracker.AUTO_SPONSOR
end

-- Session state (Rule 6): `settled`, whether this login's settle window is over (nil until Arm's timer fires).
local function session()
    GuildOS.State.trials = GuildOS.State.trials or {}
    return GuildOS.State.trials
end

-- An open Trials panel's refresh, set by the panel (UI/FeaturePanels.lua); nil while none was built.
-- Trial changes arrive in bursts (a sync of small batches, a bulk decision), and each redraw reads every trial,
-- so the redraws are merged: the first change draws at once, the rest within the next second draw once.
local REFRESH_GAP = 1.0
function TrialTracker:RefreshUI()
    local nowT = GetTime and GetTime() or 0
    if self._refreshWait then self._refreshDirty = true return end
    if self._refreshAt and nowT - self._refreshAt < REFRESH_GAP and C_Timer and C_Timer.After then
        self._refreshWait, self._refreshDirty = true, true
        C_Timer.After(REFRESH_GAP, function()
            self._refreshWait = nil
            if self._refreshDirty then
                self._refreshDirty = nil
                self:RefreshUI()
            end
        end)
        return
    end
    self._refreshAt = nowT
    if self.uiRefresh then GuildOS:SafeCall(self.uiRefresh) end
    if GuildOS.PeopleDashRefresh then GuildOS:SafeCall(GuildOS.PeopleDashRefresh) end
end

-- A decided or closed trial only ever needs its first and last progress snapshot (GetProgress reads those
-- two); the daily ones in between were 1,900 tables on this guild and went out with every trial broadcast.
-- Trials still running keep all of theirs. Returns how many were dropped.
function TrialTracker:PruneSnapshots(trial)
    if type(trial) ~= "table" or type(trial.snapshots) ~= "table" or self:IsUnresolved(trial) then return 0 end
    local snaps = trial.snapshots
    local n = #snaps
    if n <= 2 then return 0 end
    trial.snapshots = { snaps[1], snaps[n] }
    return n - 2
end

function TrialTracker:PruneAllSnapshots()
    local trials = GuildOS.db and GuildOS.db.trials
    if type(trials) ~= "table" then return 0 end
    local dropped = 0
    for _, trial in pairs(trials) do dropped = dropped + self:PruneSnapshots(trial) end
    return dropped
end

function TrialTracker:Initialize()
    if not GuildOS.db.trials then
        GuildOS.db.trials = {}  -- [playerKey] = { startDate, endDate, status, notes, sponsor, snapshots }
    end
    -- Migrate old trials missing snapshots
    for _, trial in pairs(GuildOS.db.trials) do
        if type(trial) == "table" and not trial.snapshots then trial.snapshots = {} end
    end
    local dropped = self:PruneAllSnapshots()
    if dropped > 0 then GuildOS:Print(string.format("Trimmed %d old trial snapshots from finished trials.", dropped)) end
end

----------------------------------------------------------------------
-- The guild's settings: the length and the switch for new members
----------------------------------------------------------------------
-- A trial length in whole days, or nil when `v` is not one: 1 to 90, a number or digits typed in a
-- box. Anything else is refused as it is, never clamped or read for what it might have meant.
function TrialTracker.ValidDays(v)
    if type(v) == "string" then
        if not v:match("^%s*%d+%s*$") then return nil end
        v = tonumber(v)
    end
    if type(v) ~= "number" or v ~= v or v ~= math.floor(v) then return nil end   -- v ~= v: NaN
    if v < TrialTracker.MIN_DAYS or v > TrialTracker.MAX_DAYS then return nil end
    return v
end

local function settings() return GuildOS.db and GuildOS.db.settings end

-- The guild's trial length in days: the officers' choice, 30 until one is made.
function TrialTracker:GetDays()
    local s = settings()
    return (s and self.ValidDays(s.trialDays)) or self.DEFAULT_DAYS
end

-- Whether every new member starts as a trial. Off until an officer turns it on.
function TrialTracker:IsAutoOn()
    local s = settings()
    return s ~= nil and s.trialAuto == true
end

-- A stamp that only moves forward, past the one held: a clock a second behind, or two clicks in one
-- second, would otherwise stamp a change the rest of the guild turns away as old.
local function stamp(s, field)
    s[field] = math.max(GetServerTime(), (s[field] or 0) + 1)
end

-- An officer sets the guild's length; what is not 1 to 90 whole days is refused. Whether it was taken,
-- and when not why: "officer" (this client is not one) or "range" (no length of days).
function TrialTracker:SetDays(v)
    if not GuildOS:IsOfficer() then return false, "officer" end
    local days = self.ValidDays(v)
    if not days then return false, "range" end
    local s = settings()
    s.trialDays = days
    stamp(s, "trialDaysAt")
    self:PublishConfig()
    return true
end

-- An officer turns the switch for new members on or off. Turning it on only takes the roster as it is:
-- nobody already in the guild becomes a trial. Whether it was taken.
function TrialTracker:SetAuto(on)
    if not GuildOS:IsOfficer() then return false end
    on = on and true or false
    local s = settings()
    local was = s.trialAuto == true
    s.trialAuto = on
    stamp(s, "trialAutoAt")
    if on and not was then self:ResetBaseline() end
    self:PublishConfig()
    return true
end

-- To the guild: when it changes, and again on the officers' regular sync and their answer to a request,
-- for a client that missed it. Only a setting somebody made: a guild that never chose sends nothing.
-- Neither payload has `max`: a client before #249 reads an unknown guildcfg action as the officer
-- threshold, and one with no `max` it ignores.
function TrialTracker:PublishConfig()
    local s = settings()
    if not (s and GuildOS.SyncService and GuildOS:IsOfficer()) then return end
    if s.trialDaysAt then
        GuildOS.SyncService:Publish("guildcfg", "trialdays", { days = self:GetDays() }, { rev = s.trialDaysAt })
    end
    if s.trialAutoAt then
        GuildOS.SyncService:Publish("guildcfg", "trialauto", { on = self:IsAutoOn() }, { rev = s.trialAutoAt })
    end
end

-- A stamp off the network, held to five minutes past this client's clock, or nil when it is no time.
-- `at > 0` also turns away NaN, which compares false to everything.
local function stampOf(env)
    local at = tonumber(env.rev)
    if not (at and at > 0 and at < math.huge) then return nil end
    return math.min(at, GetServerTime() + STAMP_FUTURE_SLACK)
end

-- From an officer (SyncService checked the officer and GUILD): the newest stamp wins. Two in the same
-- second settle on the shorter length and on the switch off, the same on every client whatever the order.
function TrialTracker:OnConfigSync(env)
    local data = type(env) == "table" and env.data
    local s = settings()
    if type(data) ~= "table" or not s then return end
    local at = stampOf(env)
    if not at then return end
    if env.act == "trialdays" then
        local days = type(data.days) == "number" and self.ValidDays(data.days)
        if not days then return end
        local held = s.trialDaysAt
        if held and (at < held or (at == held and days >= self:GetDays())) then return end
        s.trialDays, s.trialDaysAt = days, at
    elseif env.act == "trialauto" then
        if type(data.on) ~= "boolean" then return end
        local held = s.trialAutoAt
        if held and (at < held or (at == held and (data.on or not self:IsAutoOn()))) then return end
        local was = self:IsAutoOn()
        s.trialAuto, s.trialAutoAt = data.on, at
        if data.on and not was then self:ResetBaseline() end
    else
        return
    end
    self:RefreshUI()
end

----------------------------------------------------------------------
-- A trial's state, worked out
----------------------------------------------------------------------
-- A trial nobody has approved or denied: running, ready to review, or of somebody who left.
function TrialTracker:IsUnresolved(trial)
    return type(trial) == "table" and (trial.status == self.STATUS.TRIAL or trial.status == self.STATUS.EXPIRED)
end

-- Whether the trial's member was missing from the last whole roster an officer's client read: `leftAt`,
-- a field and not a status, so a client before #249 carries it untouched. Cleared when they are back.
function TrialTracker:HasLeft(trial)
    return type(trial) == "table" and trial.leftAt ~= nil
end

-- When a trial ends: its start plus the guild's length. The record's own endDate is never read.
function TrialTracker:EndOf(trial)
    return (tonumber(trial.startDate) or 0) + (self:GetDays() + (tonumber(trial.extraDays) or 0)) * DAY
end

-- Whether a trial waits for a decision: nobody made one, its end has passed, and its member is still here.
function TrialTracker:IsReady(trial, now)
    return self:IsUnresolved(trial) and not self:HasLeft(trial) and (now or GetServerTime()) >= self:EndOf(trial)
end

-- "trial" while it runs, "review" once it is ready to review, "left" when its member left the guild
-- with nobody having decided, "approved" or "denied" once decided, the record's own word for anything
-- else; nil when the player has no trial.
function TrialTracker:GetState(playerKey)
    local trial = GuildOS.db.trials[playerKey]
    if type(trial) ~= "table" then return nil end
    if self:IsUnresolved(trial) then
        if self:HasLeft(trial) then return "left" end
        return self:IsReady(trial) and "review" or "trial"
    end
    return trial.status
end

-- How many trials wait for a decision, nobody's who left counted.
function TrialTracker:CountReady()
    local now, n = GetServerTime(), 0
    for _, trial in pairs(GuildOS.db.trials or {}) do
        if self:IsReady(trial, now) then n = n + 1 end
    end
    return n
end

----------------------------------------------------------------------
-- Adding and deciding
----------------------------------------------------------------------
-- A new trial for `playerKey`, starting now, without telling the other officers yet. Over an older
-- trial (approved or denied, and back in the guild) it keeps that one's notes: what officers wrote stays.
local function newTrial(self, playerKey, sponsor)
    local now = GetServerTime()
    local old = GuildOS.db.trials[playerKey]
    GuildOS.db.trials[playerKey] = {
        startDate = now,
        -- Never read here (EndOf works it out): kept for clients before #249, which read it.
        endDate = now + self:GetDays() * DAY,
        status = self.STATUS.TRIAL,
        notes = type(old) == "table" and type(old.notes) == "table" and old.notes or {},
        sponsor = sponsor,
        snapshots = {},
    }

    -- Take initial snapshot
    self:TakeSnapshot(playerKey)

    GuildOS:Print(playerKey .. L[" marked as trial by "] .. sponsor)
end

function TrialTracker:AddTrial(playerKey, sponsor)
    if not GuildOS:IsOfficer() then return false end
    newTrial(self, playerKey, sponsor or GuildOS.Compat.PlayerName())
    self:BroadcastTrials()
    return true
end

----------------------------------------------------------------------
-- Who invited them, and the history an officer can undo
----------------------------------------------------------------------
local function shortOf(key) return type(key) == "string" and (key:match("^([^-]+)") or key) or "" end

local function normShort(name)
    local RL = GuildOS.RosterLog
    if RL and RL._NormShort then return RL:_NormShort(name) end
    return name
end

-- Who invited this member, from the guild's join log (RosterLog fills a join's author when the
-- inviter runs this addon, and officers share the log). Nil when nobody is recorded.
function TrialTracker:InviterOf(playerKey)
    local ev = GuildOS.db and GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    if type(ev) ~= "table" then return nil end
    local want = normShort(shortOf(playerKey))
    for i = #ev, 1, -1 do
        local e = ev[i]
        if e.action == "join" and e.target == want and type(e.author) == "string" and e.author ~= "" then
            return e.author
        end
    end
    return nil
end

-- Fills the sponsor of every undecided trial that still names nobody, from the join log, in one pass.
-- `quiet` skips the broadcast (the caller broadcasts). Returns how many it filled. At most once a minute.
function TrialTracker:ResolveSponsors(quiet)
    if not GuildOS:IsOfficer() or type(GuildOS.db.trials) ~= "table" then return 0 end
    local st = session()
    local t = GetServerTime()
    if st.sponsorsAt and t - st.sponsorsAt < 60 then return 0 end
    st.sponsorsAt = t
    local ev = GuildOS.db.rosterLog and GuildOS.db.rosterLog.events
    if type(ev) ~= "table" then return 0 end
    local by = {}
    for _, e in ipairs(ev) do
        if e.action == "join" and type(e.author) == "string" and e.author ~= "" then by[e.target] = e.author end
    end
    local n = 0
    for key, trial in pairs(GuildOS.db.trials) do
        if type(trial) == "table" and self:IsUnresolved(trial) and self.IsAutoSponsor(trial.sponsor) then
            local who = by[normShort(shortOf(key))]
            if who then trial.sponsor, n = who, n + 1 end
        end
    end
    if n > 0 and not quiet then self:BroadcastTrials() end
    return n
end

local FIELDS = { "status", "resolvedDate", "resolvedBy", "resolveReason", "extraDays", "sponsor" }
local HISTORY_MAX = 40

local function snapshotOf(trial)
    local s = {}
    for _, f in ipairs(FIELDS) do s[f] = trial[f] end
    return s
end

local function history()
    local db = GuildOS.db
    if type(db.trialHistory) ~= "table" then db.trialHistory = {} end
    return db.trialHistory
end

-- One undoable action: `items` = { { key, prev } }, what the trials were before it.
local function remember(kind, reason, items)
    local h = history()
    h[#h + 1] = { kind = kind, reason = reason, items = items, at = GetServerTime(),
        by = GuildOS.Compat.PlayerName() }
    while #h > HISTORY_MAX do table.remove(h, 1) end
end

-- The audit log (Management > Action log) carries every trial decision, with its reason.
local function audit(key, text)
    local RL = GuildOS.RosterLog
    if RL and RL.Record then
        GuildOS:SafeCall(RL.Record, RL, "trial", shortOf(key), GuildOS.Compat.PlayerName(), text)
    end
end

local function cleanReason(reason)
    if type(reason) ~= "string" then return nil end
    reason = strtrim(reason)
    if reason == "" then return nil end
    return reason:sub(1, 80)
end

-- The status of one trial, without the broadcast: returns the undo item, or nil.
local function applyStatus(self, key, newStatus, reason)
    local trial = GuildOS.db.trials[key]
    if type(trial) ~= "table" then return nil end
    local prev = snapshotOf(trial)
    trial.status = newStatus
    trial.resolveReason = reason
    trial.revertedAt = nil
    if newStatus == self.STATUS.APPROVED or newStatus == self.STATUS.DENIED or newStatus == self.STATUS.CLOSED then
        trial.resolvedDate = GetServerTime()
        trial.resolvedBy = GuildOS.Compat.PlayerName()
    end
    audit(key, string.format("%s%s", newStatus, reason and (": " .. reason) or ""))
    return { key = key, prev = prev }
end

function TrialTracker:UpdateStatus(playerKey, newStatus, reason)
    if not GuildOS:IsOfficer() then return end
    reason = cleanReason(reason)
    local item = applyStatus(self, playerKey, newStatus, reason)
    if not item then return end
    remember(newStatus, reason, { item })
    self:BroadcastTrials()
    return true
end

-- Several trials in one action (bulk promote or decline, close stale): one undo, one broadcast.
function TrialTracker:UpdateMany(keys, newStatus, reason)
    if not GuildOS:IsOfficer() or type(keys) ~= "table" then return 0 end
    reason = cleanReason(reason)
    local items = {}
    for _, key in ipairs(keys) do
        local item = self:IsTrial(key) and applyStatus(self, key, newStatus, reason)
        if item then items[#items + 1] = item end
    end
    if #items == 0 then return 0 end
    remember(newStatus, reason, items)
    self:BroadcastTrials()
    return #items
end

-- More days for a trial that is close: its own, on top of the guild's length.
function TrialTracker:Extend(playerKey, days, reason)
    if not GuildOS:IsOfficer() then return false end
    local trial = GuildOS.db.trials[playerKey]
    if not self:IsUnresolved(trial) then return false end
    days = tonumber(days) or 7
    days = math.max(1, math.min(30, math.floor(days)))
    reason = cleanReason(reason)
    local prev = snapshotOf(trial)
    trial.extraDays = (tonumber(trial.extraDays) or 0) + days
    trial.revertedAt = nil
    table.insert(trial.notes, {
        text = string.format("Extended %d days%s", days, reason and (": " .. reason) or ""),
        author = GuildOS.Compat.PlayerName(), timestamp = GetServerTime(),
    })
    audit(playerKey, string.format("extended %d days%s", days, reason and (": " .. reason) or ""))
    remember("extended", reason, { { key = playerKey, prev = prev, note = true } })
    self:BroadcastTrials()
    return true
end

-- An officer claims a trial as theirs (or names who recruited the member).
function TrialTracker:SetSponsor(playerKey, name)
    if not GuildOS:IsOfficer() then return false end
    local trial = GuildOS.db.trials[playerKey]
    if type(trial) ~= "table" then return false end
    name = cleanReason(name)
    if not name then return false end
    local who = name:sub(1, 24)
    -- The join log is what recruiter counts read. A join already credited to someone else is not credited
    -- twice: refuse, and say who has it.
    local RL = GuildOS.RosterLog
    local credited = self:InviterOf(playerKey)
    if credited and RL and credited ~= RL:_NormShort(who) then return false, credited end
    local prev = snapshotOf(trial)
    trial.sponsor = who
    if not credited and RL and RL.CreditJoin then RL:CreditJoin(shortOf(playerKey), who, tonumber(trial.startDate)) end
    audit(playerKey, "sponsor: " .. trial.sponsor)
    remember("sponsor", nil, { { key = playerKey, prev = prev } })
    self:BroadcastTrials()
    return true
end

-- The Discord tick an officer sets by hand: the addon cannot see who joined the Discord.
function TrialTracker:SetDiscord(playerKey, on)
    if not GuildOS:IsOfficer() then return false end
    local trial = GuildOS.db.trials[playerKey]
    if type(trial) ~= "table" then return false end
    trial.discord = { on = on and true or false, at = GetServerTime() }
    self:BroadcastTrials()
    -- The synced Discord mark too, so My Toon and Ready for Outlaw read the same.
    if GuildOS.EKO and GuildOS.EKO.SetDiscordMark then
        GuildOS:SafeCall(function() GuildOS.EKO:SetDiscordMark(shortOf(playerKey), on, true) end)
    end
    return true
end

-- Sets the Discord tick for many names at once (/outlawos discord). Names match a current trial by character
-- name, case-blind, realm ignored. Returns the names set, the ones already as asked, and the ones with no trial.
function TrialTracker:SetDiscordMany(names, on)
    if not GuildOS:IsOfficer() then return nil end
    local byName = {}
    for key, trial in pairs(GuildOS.db.trials or {}) do
        if type(trial) == "table" and (trial.status == self.STATUS.TRIAL or trial.status == self.STATUS.EXPIRED) then
            byName[shortOf(key):lower()] = key
        end
    end
    local done, same, missing, now = {}, {}, {}, GetServerTime()
    for _, n in ipairs(names) do
        local key = byName[(n:match("^([^-]+)") or n):lower()]
        if not key then
            missing[#missing + 1] = n
        elseif self:HasDiscord(GuildOS.db.trials[key]) == (on and true or false) then
            same[#same + 1] = shortOf(key)
        else
            GuildOS.db.trials[key].discord = { on = on and true or false, at = now }
            done[#done + 1] = shortOf(key)
            if GuildOS.EKO and GuildOS.EKO.SetDiscordMark then
                GuildOS:SafeCall(function() GuildOS.EKO:SetDiscordMark(shortOf(key), on, true) end)
            end
        end
    end
    if #done > 0 then self:BroadcastTrials() end
    return done, same, missing
end

function TrialTracker:HasDiscord(trial)
    return type(trial) == "table" and type(trial.discord) == "table" and trial.discord.on == true
end

-- Whether the last action can be taken back, and what it was.
function TrialTracker:LastAction()
    local h = GuildOS.db and GuildOS.db.trialHistory
    return type(h) == "table" and h[#h] or nil
end

-- Takes the last action back: every trial it touched returns to what it was. Returns the action.
function TrialTracker:Undo()
    if not GuildOS:IsOfficer() then return nil end
    local h = history()
    local act = table.remove(h)
    if not act then return nil end
    local now = GetServerTime()
    for _, item in ipairs(act.items or {}) do
        local trial = GuildOS.db.trials[item.key]
        if type(trial) == "table" then
            for _, f in ipairs(FIELDS) do trial[f] = item.prev[f] end
            trial.revertedAt = now   -- newer than the decision, so the other officers' copies take it back too
            if item.note and type(trial.notes) == "table" then trial.notes[#trial.notes] = nil end
            audit(item.key, "undid " .. tostring(act.kind))
        end
    end
    self:BroadcastTrials()
    return act
end

-- Undecided trials of members still here that have waited `overdueDays` or more past their end.
function TrialTracker:StaleList(overdueDays)
    local now, out = GetServerTime(), {}
    overdueDays = tonumber(overdueDays) or 0
    for key, trial in pairs(GuildOS.db.trials or {}) do
        if self:IsReady(trial, now) and now >= self:EndOf(trial) + overdueDays * DAY then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

-- Closes them all without a decision, in one action. Returns how many.
function TrialTracker:CloseStale(overdueDays, reason)
    return self:UpdateMany(self:StaleList(overdueDays), self.STATUS.CLOSED, reason or "stale")
end

function TrialTracker:AddTrialNote(playerKey, text)
    if not GuildOS:IsOfficer() then return end
    local trial = GuildOS.db.trials[playerKey]
    if not trial then return end
    if type(trial.notes) ~= "table" then trial.notes = {} end

    table.insert(trial.notes, {
        text = text,
        author = GuildOS.Compat.PlayerName(),
        timestamp = GetServerTime(),
    })
    self:BroadcastTrials()
end

function TrialTracker:GetTrial(playerKey)
    return GuildOS.db.trials[playerKey]
end

local function byStart(a, b)
    local sa, sb = tonumber(a.data.startDate) or 0, tonumber(b.data.startDate) or 0
    if sa ~= sb then return sa > sb end
    return a.key < b.key
end

-- Every trial: the ones ready to review first, then the running ones, then the decided, each the newest first.
function TrialTracker:GetAllTrials()
    local now, result = GetServerTime(), {}
    for key, trial in pairs(GuildOS.db.trials) do
        if type(trial) == "table" then
            -- Somebody who left sits with the decided: nothing there waits on the officers.
            local group = 3
            if self:IsUnresolved(trial) and not self:HasLeft(trial) then group = self:IsReady(trial, now) and 1 or 2 end
            table.insert(result, { key = key, data = trial, group = group })
        end
    end
    table.sort(result, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        return byStart(a, b)
    end)
    return result
end

-- The trials nobody has decided yet, running and ready to review, of members still here, the newest first.
function TrialTracker:GetActiveTrials()
    local result = {}
    for key, trial in pairs(GuildOS.db.trials) do
        if self:IsUnresolved(trial) and not self:HasLeft(trial) then
            table.insert(result, { key = key, data = trial })
        end
    end
    table.sort(result, byStart)
    return result
end

-- Whether the player is on a trial nobody has decided yet (running, ready to review, or left meanwhile).
function TrialTracker:IsTrial(playerKey)
    return self:IsUnresolved(GuildOS.db.trials[playerKey])
end

-- Whole days left, rounded down, of a trial nobody has decided: 0 once it is ready to review. Nil for a
-- decided trial and for one whose member left.
function TrialTracker:GetDaysRemaining(playerKey)
    local trial = GuildOS.db.trials[playerKey]
    if not self:IsUnresolved(trial) or self:HasLeft(trial) then return nil end
    local remaining = self:EndOf(trial) - GetServerTime()
    return math.max(0, math.floor(remaining / DAY))
end

function TrialTracker:GetDaysSinceStart(playerKey)
    local trial = GuildOS.db.trials[playerKey]
    if not trial then return nil end
    return math.floor((GetServerTime() - (tonumber(trial.startDate) or 0)) / DAY)
end

-- At an officer's login: one line when trials wait for a decision. Nothing is written: a trial is ready
-- to review because of its start and the guild's length, worked out each time (issue #249).
function TrialTracker:CheckReady()
    if not GuildOS:IsOfficer() then return end
    local n = self:CountReady()
    if n > 0 then
        GuildOS:Print(string.format(L["|cffFF6600%d trial(s) ready to review.|r Approve or deny them in %s > %s."], n,
            L["Recruitment"], L["Trials"]))
    end
end

function TrialTracker:RemoveTrial(playerKey)
    GuildOS.db.trials[playerKey] = nil
    self:BroadcastTrials()
end

----------------------------------------------------------------------
-- New members (issue #249): with the guild's switch on, an officer's client starts a trial for
-- whoever is on the roster and was not on the one it last saw whole, whether they joined a moment ago
-- (the join line only asks for a fresh roster) or while nobody's addon watched. ScanRoster is the only
-- path that starts one, so every key comes from the roster.
----------------------------------------------------------------------
-- Whether a newcomer becomes a trial here: the switch is on, this is an officer's client with the
-- tracker on and in the guild whose database it holds, the newcomer is somebody else, not on an
-- officer rank, and has no trial at all. Not a decided one either: an officer who never saw the join
-- would otherwise reopen an approval, and somebody who comes back after a decision is the officers'
-- to put on trial again, by hand (Mark as Trial).
function TrialTracker:MayAutoTrial(playerKey, onOfficerRank)
    if not (self:IsAutoOn() and GuildOS:IsOfficer() and GuildOS:IsFeatureEnabled("trialTracker")) then return false end
    if type(playerKey) ~= "string" or playerKey == "" or onOfficerRank then return false end
    if not GuildOS:IsOnGuildDB() then return false end
    if playerKey == GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName()) then return false end
    -- Known to this addon for longer than a trial lasts: they did not just join, so no trial starts
    -- for them (a roster that was read late, or a baseline lost, must not put the whole guild on trial).
    local seen = GuildOS.GetFirstSeen and GuildOS:GetFirstSeen(playerKey)
    if seen and GetServerTime() - seen > self:GetDays() * DAY then return false end
    return GuildOS.db.trials[playerKey] == nil
end

-- Somebody joined (RosterLog read the game's line): with the switch on, an officer's client asks for a
-- fresh roster, and ScanRoster starts the trial from it. The line's name is never made into a key: on
-- WoW: Forever it need not be the roster's spelling ("Chehul-Costa" against "Chehul Costa"), and two
-- strings for one person would be two trials. Keys come from the roster alone. Whether it asked.
function TrialTracker:OnJoin(name)
    if type(name) ~= "string" or name == "" then return false end
    if not (self:IsAutoOn() and GuildOS:IsOfficer() and GuildOS:IsFeatureEnabled("trialTracker")) then return false end
    GuildOS.Compat.GuildRoster()   -- the game throttles it; a later GUILD_ROSTER_UPDATE is as good
    return true
end

-- At every login and /reload (Core's MODULE_START): the roster is not compared for SETTLE_SECONDS, so
-- the guild's switch and the other officers' trials have arrived, and then it is, once, by itself,
-- whether a roster event comes or not.
function TrialTracker:Arm()
    local st = session()
    st.settled = nil
    GuildOS.Compat.After(self.SETTLE_SECONDS, function()
        st.settled = true
        GuildOS:SafeCall(self.ScanRoster, self)
    end)
end

-- Forget the roster seen, so the next whole one is only taken, never compared: when the switch turns on.
-- The baseline is an officer's client's: on any other (an alt on the account, which shares this
-- database) the switch going on leaves `db.trialBaselinePending`, and the next officer's look honours
-- it as a look that only takes the roster, so nobody who joined before the switch becomes a trial.
function TrialTracker:ResetBaseline()
    local db = GuildOS.db
    if not db then return end
    if not GuildOS:IsOfficer() then
        db.trialBaselinePending = true
        return
    end
    db.trialBaseline, db.trialBaselinePending = nil, nil
    self:ScanRoster()
end

-- Somebody left or was removed (RosterLog read the game's line): out of the roster seen, so coming
-- back is joining again. The only way a key leaves it, so a short roster takes nobody out; who leaves
-- while no officer's addon sees it stays in, and is not a newcomer if they come back.
function TrialTracker:OnLeave(name)
    local db = GuildOS.db
    if type(name) ~= "string" or name == "" or not db or type(db.trialBaseline) ~= "table" then return false end
    if not GuildOS:IsOfficer() then return false end
    db.trialBaseline[GuildOS:KeyOfRosterName(name)] = nil
    return true
end

-- Every undecided trial is marked by whether its member is on this whole roster: `leftAt` when missing,
-- cleared when back. Whether anything changed.
local function markLeft(self, present, now)
    local changed = false
    for key, trial in pairs(GuildOS.db.trials or {}) do
        if self:IsUnresolved(trial) then
            if present[key] then
                if trial.leftAt ~= nil then trial.leftAt, changed = nil, true end
            elseif trial.leftAt == nil then
                trial.leftAt, changed = now, true
            end
        end
    end
    return changed
end

-- On every roster update, on an officer's client only: the whole roster against the roster seen
-- (`db.trialBaseline`, keys only, kept between sessions, the account's for this guild). Whoever is new
-- to it is a newcomer, and the first look (a fresh install, the switch just turned on, a character
-- whose last look was not an officer's) only takes the roster. A non-officer client neither reads nor
-- writes it: an alt on the same account would otherwise take the officer's newcomers in. Each
-- character's last look is remembered (`db.trialScannedAsOfficer`, by character, since the account
-- shares the database): while demoted, or outside a narrowed threshold, a character's look forgets it,
-- so its first look as an officer again does not read a month of members as new. The baseline only
-- grows (OnLeave takes a key out), so a roster that comes short never reads the rest of the guild as
-- new. Nothing moves in a login's settle window (Arm), while the roster is not whole (a row missing
-- would read as gone) or while the client does not know its own rank yet. ponytail: a full pass on
-- every GUILD_ROSTER_UPDATE, like DropDeparted's.
function TrialTracker:ScanRoster()
    local db = GuildOS.db
    if not session().settled then return end
    if not (db and IsInGuild() and GuildOS:IsOnGuildDB()) then return end
    if select(3, GetGuildInfo("player")) == nil then return end
    local me = GuildOS:GetPlayerKey(GuildOS.Compat.PlayerName())
    local asOfficer = db.trialScannedAsOfficer
    if not GuildOS:IsOfficer() then
        if type(asOfficer) == "table" and asOfficer[me] then asOfficer[me] = nil end
        return
    end
    if type(asOfficer) ~= "table" then asOfficer = {}; db.trialScannedAsOfficer = asOfficer end
    local wasOfficer = asOfficer[me] == true
    local n = GetNumGuildMembers() or 0
    if n == 0 then return end
    local maxRank = GuildOS:GetSetting("officerMaxRank") or 1
    local perf = GuildOS.Perf
    local pt = perf and perf:Start()
    local base, present, newcomers, newcomerOfficers, shared = db.trialBaseline, {}, {}, {}, false
    -- Build the current set and newcomer list in one pass. Avoid a temporary `rows` array
    -- plus one short-lived row table per guild member on every roster refresh.
    for i = 1, n do
        local full, _, rankIndex = GetGuildRosterInfo(i)
        if not full then return end
        local key = GuildOS:RosterKeyCached(full)
        present[key] = true
        if type(base) == "table" then
            if base[key] then
                shared = true
            else
                newcomers[#newcomers + 1] = key
                newcomerOfficers[key] = rankIndex ~= nil and rankIndex <= maxRank
            end
        end
    end
    if perf then perf:Stop("roster scan loop", pt); pt = perf:Start() end
    asOfficer[me] = true
    -- The first look, the first since this character was not an officer, or the first since the switch
    -- went on where only a non-officer heard it (ResetBaseline's pending mark): only the roster is taken.
    if type(base) ~= "table" or not wasOfficer or db.trialBaselinePending then
        db.trialBaselinePending = nil
        if type(base) == "table" then
            for _, key in ipairs(newcomers) do base[key] = true end
        else
            db.trialBaseline = present
        end
        if markLeft(self, present, GetServerTime()) then self:BroadcastTrials() end
        return
    end
    for _, key in ipairs(newcomers) do base[key] = true end
    -- A roster that shares nobody with the one seen is no guild of newcomers: the keys changed under it.
    if not shared then return end
    local changed = markLeft(self, present, GetServerTime())
    for _, key in ipairs(newcomers) do
        if self:MayAutoTrial(key, newcomerOfficers[key]) then
            newTrial(self, key, self:InviterOf(key) or self.AUTO_SPONSOR)
            changed = true
        end
    end
    if self:ResolveSponsors(true) > 0 then changed = true end
    if perf then perf:Stop("roster scan rest", pt) end
    if changed then self:BroadcastTrials() end
end

----------------------------------------------------------------------
-- Progress Snapshots
-- Records iLvl and attunement completion at a point in time
----------------------------------------------------------------------
function TrialTracker:TakeSnapshot(playerKey)
    local trial = GuildOS.db.trials[playerKey]
    if not trial then return end
    if not trial.snapshots then trial.snapshots = {} end

    local memberData = GuildOS.db.members[playerKey]
    if not memberData then return end

    local attDone, attTotal = 0, 0
    if memberData.attunements then
        for _, att in ipairs(memberData.attunements) do
            attTotal = attTotal + 1
            if att.complete then
                attDone = attDone + 1
            end
        end
    end

    local profData = {}
    if memberData.professions then
        for _, prof in ipairs(memberData.professions) do
            table.insert(profData, { name = prof.name, rank = prof.rank, maxRank = prof.maxRank })
        end
    end

    table.insert(trial.snapshots, {
        timestamp   = GetServerTime(),
        avgIlvl     = memberData.avgIlvl or 0,
        attDone     = attDone,
        attTotal    = attTotal,
        professions = profData,
        level       = memberData.level or 0,
    })
end

function TrialTracker:GetProgress(playerKey)
    local trial = GuildOS.db.trials[playerKey]
    if not trial or not trial.snapshots or #trial.snapshots == 0 then
        return nil
    end

    local first = trial.snapshots[1]
    local last = trial.snapshots[#trial.snapshots]
    local memberData = GuildOS.db.members[playerKey]

    -- Current live values
    local curIlvl = memberData and memberData.avgIlvl or last.avgIlvl
    local curAttDone, curAttTotal = 0, 0
    if memberData and memberData.attunements then
        for _, att in ipairs(memberData.attunements) do
            curAttTotal = curAttTotal + 1
            if att.complete then curAttDone = curAttDone + 1 end
        end
    else
        curAttDone = last.attDone
        curAttTotal = last.attTotal
    end

    return {
        startIlvl    = first.avgIlvl,
        currentIlvl  = curIlvl,
        ilvlDelta    = curIlvl - first.avgIlvl,
        startAttDone = first.attDone,
        currentAttDone = curAttDone,
        attTotal     = curAttTotal,
        attDelta     = curAttDone - first.attDone,
        startLevel   = first.level,
        currentLevel = memberData and memberData.level or last.level,
        snapCount    = #trial.snapshots,
    }
end

-- Auto-snapshot the trials nobody has decided yet (call periodically, e.g. on data sync)
-- A member-data broadcast can arrive many times per minute. Only that member's trial can
-- have changed, so do not walk the entire trial table for every received broadcast.
local function updateOneSnapshot(self, key, trial, now)
    if self:IsUnresolved(trial) then
        if not trial.snapshots then trial.snapshots = {} end
        local lastSnap = trial.snapshots[#trial.snapshots]
        -- Take at most one snapshot per day (86400s)
        if not lastSnap or (now - lastSnap.timestamp) > 86400 then
            self:TakeSnapshot(key)
        end
    end
end

function TrialTracker:UpdateSnapshots(playerKey)
    if not GuildOS:IsOfficer() then return end
    local trials = GuildOS.db and GuildOS.db.trials
    if type(trials) ~= "table" then return end
    -- StoreReceivedData supplies the member whose data just arrived. Most broadcasts are
    -- from non-trial members, so return before even reading the clock in that common case.
    if type(playerKey) == "string" then
        local trial = trials[playerKey]
        if not self:IsUnresolved(trial) then return end
        updateOneSnapshot(self, playerKey, trial, GetServerTime())
        return
    end

    -- Keep the no-argument full scan for compatibility with any other caller or maintenance path.
    local now = GetServerTime()
    for key, trial in pairs(trials) do
        updateOneSnapshot(self, key, trial, now)
    end
end

----------------------------------------------------------------------
-- Trial Sync — broadcast and receive trial data between officers
----------------------------------------------------------------------
-- windowSecs (the periodic timer): only trials touched in that long, since everything older went out at login and on
-- every change. Without it the whole open set (about 90 KB) went to the guild every few minutes from every officer.
-- What a trial says about itself, in one short string: when it matches what was last sent (or received), a
-- change elsewhere has nothing new to tell the guild about this trial, so it stays out of the batch.
-- Reused signature parts: sigOf is called for every trial in every incoming TR batch.
-- Reusing this small array avoids allocating one temporary table per trial.
local sigParts = {}
local function sigOf(t)
    local notes = type(t.notes) == "table" and t.notes or nil
    local n = notes and #notes or 0
    local last = n > 0 and notes[n]
    local d = type(t.discord) == "table" and t.discord or nil
    sigParts[1] = tostring(t.status)
    sigParts[2] = tostring(t.resolvedDate)
    sigParts[3] = tostring(t.resolvedBy)
    sigParts[4] = tostring(t.sponsor)
    sigParts[5] = tostring(t.extraDays)
    sigParts[6] = tostring(t.revertedAt)
    sigParts[7] = tostring(t.leftAt)
    sigParts[8] = tostring(t.startDate)
    sigParts[9] = d and (tostring(d.on) .. tostring(d.at)) or ""
    sigParts[10] = tostring(n)
    sigParts[11] = type(last) == "table" and tostring(last.timestamp) or ""
    sigParts[12] = tostring(type(t.snapshots) == "table" and #t.snapshots or 0)
    return table.concat(sigParts, "|", 1, 12)
end
TrialTracker.SigOf = sigOf

-- Compare the fields used by sigOf without building a second concatenated signature.
-- Keep tostring semantics so numeric/string representations remain equivalent exactly
-- as they were in the original signature comparison.
local function sameSig(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    if tostring(a.status) ~= tostring(b.status)
        or tostring(a.resolvedDate) ~= tostring(b.resolvedDate)
        or tostring(a.resolvedBy) ~= tostring(b.resolvedBy)
        or tostring(a.sponsor) ~= tostring(b.sponsor)
        or tostring(a.extraDays) ~= tostring(b.extraDays)
        or tostring(a.revertedAt) ~= tostring(b.revertedAt)
        or tostring(a.leftAt) ~= tostring(b.leftAt)
        or tostring(a.startDate) ~= tostring(b.startDate) then
        return false
    end

    local ad, bd = type(a.discord) == "table" and a.discord or nil,
                   type(b.discord) == "table" and b.discord or nil
    local ads = ad and (tostring(ad.on) .. tostring(ad.at)) or ""
    local bds = bd and (tostring(bd.on) .. tostring(bd.at)) or ""
    if ads ~= bds then return false end

    local an = type(a.notes) == "table" and #a.notes or 0
    local bn = type(b.notes) == "table" and #b.notes or 0
    if an ~= bn then return false end
    local al = an > 0 and a.notes[an] or nil
    local bl = bn > 0 and b.notes[bn] or nil
    if (type(al) == "table" and tostring(al.timestamp) or "")
        ~= (type(bl) == "table" and tostring(bl.timestamp) or "") then
        return false
    end

    local as = type(a.snapshots) == "table" and #a.snapshots or 0
    local bs = type(b.snapshots) == "table" and #b.snapshots or 0
    return as == bs
end

-- What this client has already sent for each trial, kept between sessions as a short hash. Before, the list was empty
-- at every login, so every officer re-sent all of its trials (a perf report: 1,697 records in 86 batches, 1.2 s of work
-- and 50 MB of garbage in the first minutes). Now a login sends only what changed since the last session; an officer who
-- needs the whole list still gets it through the guild sync request (the full dump) or the Sync button.
local function sh(sg)
    local h = 5381
    for i = 1, #sg do h = (h * 33 + sg:byte(i)) % 4294967291 end
    return h
end
local sentSig = setmetatable({}, {
    __index = function(_, k) local d = GuildOS.db and GuildOS.db.trialSentH; return d and d[k] end,
    __newindex = function(_, k, v)
        if not GuildOS.db then return end
        local d = GuildOS.db.trialSentH
        if not d then d = {}; GuildOS.db.trialSentH = d end
        d[k] = v ~= nil and sh(v) or nil
    end,
})
local inSeenSig, inSeenAt = {}, {}   -- the last signature merged in for each trial, and when

function TrialTracker:BroadcastTrials(windowSecs, everything)
    -- `everything` (login, the manual sync): send every open trial whatever was sent before.
    -- everything == "now" is the Sync button: it always sends the lot. Any other full dump is held to one per 15 minutes.
    if everything then self.bcastEverything = (everything == "now" or self.bcastEverything == "now") and "now" or true end
    -- Login and every change ask for a broadcast within seconds of each other; one send covers them all.
    -- A full request that arrives while a windowed one waits makes it a full one.
    if not windowSecs then self.bcastFull = true end
    if self.bcastPending then return end
    self.bcastPending = true
    self.bcastWindow = windowSecs
    C_Timer.After(3, function()
        self.bcastPending = false
        local w = (not self.bcastFull) and self.bcastWindow or nil
        local all = self.bcastEverything
        self.bcastFull, self.bcastWindow, self.bcastEverything = nil, nil, nil
        GuildOS:SafeCall(self.BroadcastTrialsNow, self, w, all)
    end)
end

function TrialTracker:BroadcastTrialsNow(windowSecs, everything)
    if not GuildOS:IsOfficer() then return end
    if not GuildOS.CommSystem then return end
    if not IsInGuild() then return end

    local trials = GuildOS.db.trials
    if not trials or not next(trials) then return end

    -- A full dump of every open trial goes out at most once every 15 minutes, unless the Sync button asked for it.
    -- In between, only trials that changed are sent (the same rule as every other pass), so a pile of
    -- "send me everything" requests no longer makes every officer repeat the whole list.
    if everything then
        local t0 = GetServerTime()
        if everything ~= "now" and self.lastFullDump and (t0 - self.lastFullDump) < 15 * 60 then
            everything = nil
            if GuildOS.Perf then GuildOS.Perf:Count("trial sync full held back") end
        else
            self.lastFullDump = t0
        end
    end

    -- Only trials that can still change hands: unresolved trials whose member is still here,
    -- and anything touched in the last 30 days.
    local now = GetServerTime()
    local cutoff = now - 30 * DAY

    -- Build the outgoing batches directly. The previous implementation first built `recent`,
    -- then `sigs`, then copied those entries into `batches`. Keeping only the batches avoids
    -- two full temporary maps on every sync pass.
    -- Diagnostics distinguish the periodic two-day repair pass from full/change-triggered passes.
    local perfLabel = windowSecs and "windowed" or "full"
    local perf = GuildOS.Perf
    local scanLabel = "trial sync " .. perfLabel .. " scan"
    local recordsLabel = "trial sync " .. perfLabel .. " records"
    local batchesLabel = "trial sync " .. perfLabel .. " batches"
    local perfStart = perf and perf:Start()
    local LibSerialize = LibStub("GuildOS-LibSerialize")
    local batches, cur, n = {}, {}, 0
    for key, t in pairs(trials) do
        if type(t) == "table" then
            local at = tonumber(t.startDate) or 0
            local last = type(t.notes) == "table" and t.notes[#t.notes]
            if type(last) == "table" and (tonumber(last.timestamp) or 0) > at then at = tonumber(last.timestamp) end
            if (tonumber(t.resolvedDate) or 0) > at then at = tonumber(t.resolvedDate) end
            if (tonumber(t.revertedAt) or 0) > at then at = tonumber(t.revertedAt) end

            local eligible
            if windowSecs then
                eligible = at >= now - windowSecs
            else
                eligible = (self:IsUnresolved(t) and not self:HasLeft(t)) or at >= cutoff
            end

            if eligible then
                local sg = sigOf(t)
                if windowSecs or everything or sentSig[key] ~= sh(sg) then
                    sentSig[key] = sg
                    if perf then perf:Count(recordsLabel) end
                    cur[key] = t
                    n = n + 1
                    if n >= 20 then
                        batches[#batches + 1] = cur
                        cur, n = {}, 0
                    end
                end
            end
        end
    end
    if n > 0 then batches[#batches + 1] = cur end
    local kept = GuildOS.db.trialSentH
    if kept then for k in pairs(kept) do if not trials[k] then kept[k] = nil end end end   -- forget deleted trials
    if perf then
        perf:Stop(scanLabel, perfStart)
        for _ = 1, #batches do perf:Count(batchesLabel) end
    end
    if #batches == 0 then return end

    -- Serialize small batches a few frames apart to avoid one long freeze.
    for i, batch in ipairs(batches) do
        C_Timer.After((i - 1) * 0.25, function()
            if not IsInGuild() then return end
            local perf = GuildOS.Perf
            local serializeStart = perf and perf:Start()
            local serialized = LibSerialize:Serialize(batch)
            if perf then perf:Stop("trial sync out serialize", serializeStart, #serialized) end
            GuildOS.CommSystem:SendMessage("TR", serialized)
        end)
    end
end

-- Reached only through CommSystem:OnMessageReceived, which has checked the sender is an officer
-- and the channel GUILD (issue #78). Any other caller must check the same.
function TrialTracker:HandleIncoming(data)
    if not GuildOS:IsOfficer() then return end

    local LibSerialize = LibStub("GuildOS-LibSerialize")
    local perf = GuildOS.Perf
    local deserializeStart = perf and perf:Start(true)
    local ok, incomingTrials = LibSerialize:Deserialize(data)
    if perf then perf:Stop("trial sync in deserialize", deserializeStart, #data, true) end
    if not ok or type(incomingTrials) ~= "table" then return end

    if not GuildOS.db.trials then GuildOS.db.trials = {} end

    local mergeStart = perf and perf:Start(true)
    for incomingKey, incoming in pairs(incomingTrials) do
      local playerKey = GuildOS:LocalMemberKey(incomingKey)   -- the sender's key, as this client's (#97)
      if not (GuildOS.WasClearedDeparted and GuildOS:WasClearedDeparted(playerKey)) then   -- cleared here, still gone
        local existing = GuildOS.db.trials[playerKey]
        -- The same copy of this trial (same signature) merged in the last ten minutes is not merged again: officers
        -- re-send open trials in a different byte order, so the whole-batch check above misses them, and each
        -- repeat cost a merge for nothing. A changed trial has another signature and goes straight through.
        local rep = false
        if type(incoming) == "table" and type(playerKey) == "string" then
            local sg0 = sigOf(incoming)
            local nowT = GetTime()
            if inSeenSig[playerKey] == sg0 and nowT - (inSeenAt[playerKey] or 0) < 600 then
                rep = true
                if perf then perf:Count("trial sync repeat trial skipped") end
            else
                inSeenSig[playerKey], inSeenAt[playerKey] = sg0, nowT
            end
        end
        if rep then
            -- nothing new
        elseif sameSig(existing, incoming) then
            -- Identical copy: avoid constructing signatures for both tables and skip the merge.
            -- One signature is still retained to suppress echoing this sender's batch.
            sentSig[playerKey] = sigOf(incoming)
        else
            local sigIn = type(incoming) == "table" and sigOf(incoming) or nil
            GuildOS.db.trials[playerKey] = existing and self:Merge(existing, incoming) or incoming
            self:PruneSnapshots(GuildOS.db.trials[playerKey])
            -- What the sender sent is not sent back; a merge that holds more than they do still goes out next time.
            local mine = GuildOS.db.trials[playerKey]
            if sigIn and type(mine) == "table" and sigOf(mine) == sigIn then sentSig[playerKey] = sigIn end
        end
      end
    end
    if perf then perf:Stop("trial sync in merge", mergeStart, nil, true) end

    -- Refresh UI if open. A sync arrives as many batches; the redraws wait half a second and happen once
    -- (each one read every trial, 500 ms on a big guild, per batch).
    if not self.inRedrawWait then
        self.inRedrawWait = true
        C_Timer.After(0.5, function()
            self.inRedrawWait = nil
            GuildOS:SafeCall(GuildOS.RefreshRosterUI, GuildOS)
            self:RefreshUI()
        end)
    end
end

-- The trial to keep when two copies of one meet. Both undecided ("trial" or "expired"): the earlier
-- start, with both copies' notes and the longer snapshots, so a second officer whose catch-up started
-- the same person's trial later neither restarts it nor drops what was written (#249). An approved or
-- denied copy against one started automatically (sponsor AUTO_SPONSOR): the decision, whatever the
-- dates, with both copies' notes, so an officer whose client never saw the decision cannot reopen it.
-- Otherwise, a decided copy on either side: the more recent activity (start, last note or resolution)
-- wins, and a tie merges their notes. On receipt and in the stored-key migration (#97).
function TrialTracker:Merge(existing, incoming)
    local eu, iu = self:IsUnresolved(existing), self:IsUnresolved(incoming)
    if eu and iu then
        local keep, other = existing, incoming
        if (tonumber(incoming.startDate) or 0) < (tonumber(existing.startDate) or 0) then keep, other = incoming, existing end
        self:MergeNotes(keep, other)
        -- Whoever named a sponsor, an extension, or a Discord tick keeps it, whichever copy started first.
        if self.IsAutoSponsor(keep.sponsor) and not self.IsAutoSponsor(other.sponsor) then keep.sponsor = other.sponsor end
        keep.extraDays = math.max(tonumber(keep.extraDays) or 0, tonumber(other.extraDays) or 0)
        if keep.extraDays == 0 then keep.extraDays = nil end
        local kd, od = keep.discord, other.discord
        if type(od) == "table" and (type(kd) ~= "table" or (tonumber(od.at) or 0) > (tonumber(kd.at) or 0)) then keep.discord = od end
        if (tonumber(other.revertedAt) or 0) > (tonumber(keep.revertedAt) or 0) then keep.revertedAt = other.revertedAt end
        if type(other.snapshots) == "table" and (type(keep.snapshots) ~= "table" or #other.snapshots > #keep.snapshots) then
            keep.snapshots = other.snapshots
        end
        return keep
    end
    local open, done = (eu and existing) or (iu and incoming), (eu and incoming) or (iu and existing)
    local function decided(t) return t.status == self.STATUS.APPROVED or t.status == self.STATUS.DENIED or t.status == self.STATUS.CLOSED end
    if open and decided(done) and open.sponsor == self.AUTO_SPONSOR
        and (tonumber(open.revertedAt) or 0) <= (tonumber(done.resolvedDate) or 0) then
        self:MergeNotes(done, open)
        return done
    end
    local function latest(t)
        local at = tonumber(t.startDate) or 0
        local last = type(t.notes) == "table" and t.notes[#t.notes]
        if type(last) == "table" and (tonumber(last.timestamp) or 0) > at then at = tonumber(last.timestamp) end
        if (tonumber(t.resolvedDate) or 0) > at then at = tonumber(t.resolvedDate) end
        if (tonumber(t.revertedAt) or 0) > at then at = tonumber(t.revertedAt) end
        return at
    end
    local it, et = latest(incoming), latest(existing)
    if it > et then return incoming end
    if it == et then
        self:MergeNotes(existing, incoming)
        -- Keep more snapshots
        if incoming.snapshots and existing.snapshots and #incoming.snapshots > #existing.snapshots then
            existing.snapshots = incoming.snapshots
        end
    end
    return existing
end

-- Reused scratch set: MergeNotes is synchronous and never yields, so one module-local
-- table can safely serve every merge without allocating a new set for each incoming trial.
local mergeNoteSeen = {}
local function noteSortTime(n)
    return type(n) == "table" and tonumber(n.timestamp) or 0
end

-- Merge notes from incoming into existing, avoiding duplicates
function TrialTracker:MergeNotes(existing, incoming)
    local incomingNotes = type(incoming.notes) == "table" and incoming.notes or nil
    if not incomingNotes or #incomingNotes == 0 then return end
    if type(existing.notes) ~= "table" then existing.notes = {} end

    wipe(mergeNoteSeen)
    for _, note in ipairs(existing.notes) do
        if type(note) == "table" then
            mergeNoteSeen[(note.author or "") .. ":" .. (note.timestamp or 0)] = true
        end
    end

    local existingNotes = existing.notes
    for _, note in ipairs(incomingNotes) do
        if type(note) == "table" then
            local sig = (note.author or "") .. ":" .. (note.timestamp or 0)
            if not mergeNoteSeen[sig] then
                existingNotes[#existingNotes + 1] = note
                mergeNoteSeen[sig] = true
            end
        end
    end

    -- Most synchronized copies already have notes in chronological order. Avoid the
    -- O(n log n) sort in that common case; keep the original sort for equal or
    -- out-of-order timestamps so ordering behavior is unchanged.
    local ordered = true
    local previous = noteSortTime(existingNotes[1])
    for i = 2, #existingNotes do
        local current = noteSortTime(existingNotes[i])
        if previous >= current then
            ordered = false
            break
        end
        previous = current
    end
    if not ordered then
        table.sort(existingNotes, function(a, b) return noteSortTime(a) < noteSortTime(b) end)
    end
end

----------------------------------------------------------------------
-- 1.51.46: /declineinactive [days] [confirm]
-- Declines every open trial whose member has been offline `days` days or more (default 10), with the reason
-- "inactive <days> days during trial". Without "confirm" it only lists who it would decline. One undo
-- (the Trials page's Undo last) brings them all back. Officers only.
----------------------------------------------------------------------
function TrialTracker:InactiveList(days)
    days = math.max(1, math.floor(tonumber(days) or 10))
    local EKO = GuildOS.EKO
    local roster = EKO and EKO.Roster and EKO:Roster() or {}
    if next(roster) == nil then return nil, "the guild roster has not loaded yet; open the guild panel, wait a moment and try again" end
    local out = {}
    for key, trial in pairs(GuildOS.db.trials or {}) do
        if self:IsUnresolved(trial) and not self:HasLeft(trial) then
            local m = roster[shortOf(key)]
            -- Offline with a real last-online reading: GetGuildRosterLastOnline gives nothing for someone online.
            if m and not m.online and (tonumber(m.hoursOff) or 0) >= days * 24 and not GuildOS:CleanupHold(m.name or shortOf(key), key) then
                out[#out + 1] = { key = key, name = m.name or shortOf(key), days = math.floor(m.hoursOff / 24) }
            end
        end
    end
    table.sort(out, function(a, b) return a.days > b.days end)
    return out
end

SLASH_OUTLAWOSDECLINEINACTIVE1 = "/declineinactive"
SlashCmdList.OUTLAWOSDECLINEINACTIVE = function(msg)
    msg = (msg or ""):lower()
    if not GuildOS:IsOfficer() then GuildOS:Print("Only officers can decline trials.") return end
    local days = tonumber(msg:match("(%d+)")) or 10
    local confirm = msg:find("confirm", 1, true) ~= nil
    local list, why = TrialTracker:InactiveList(days)
    if not list then GuildOS:Print("Declining inactive trials: " .. why .. ".") return end
    if #list == 0 then
        GuildOS:Print(string.format("No open trial has been offline %d days or more.", days))
        return
    end
    local names = {}
    for _, e in ipairs(list) do names[#names + 1] = e.name .. " (" .. e.days .. "d)" end
    if not confirm then
        GuildOS:Print(string.format("%d open trial(s) offline %d days or more: %s", #list, days, table.concat(names, ", ")))
        GuildOS:Print(string.format("Type /declineinactive %d confirm to decline them all with the reason \"inactive %d days during trial\".", days, days))
        return
    end
    local keys = {}
    for _, e in ipairs(list) do keys[#keys + 1] = e.key end
    local n = TrialTracker:UpdateMany(keys, TrialTracker.STATUS.DENIED, string.format("inactive %d days during trial", days))
    GuildOS:Print(string.format("Declined %d trial(s): %s. \"Undo last\" on the Trials page brings them back.", n, table.concat(names, ", ")))
    if TrialTracker.RefreshUI then GuildOS:SafeCall(function() TrialTracker:RefreshUI() end) end
    if GuildOS.PeopleDashRefresh then GuildOS:SafeCall(GuildOS.PeopleDashRefresh) end
end
