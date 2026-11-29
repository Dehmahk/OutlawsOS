-- Claim for Recruiters: a recruiter who is not an officer cannot open the Trials panel, but they can claim
-- the recruits they brought in. Officers publish the list of open trials with no sponsor (shared kind
-- "unclaimed"); a recruiter's Claim sends a request on the "claimreq" domain; any officer's client checks the
-- sender is a recruiter and records them as the sponsor, which credits the join in the guild's join log.
-- Claim is all a recruiter gets: promote, decline and extend stay with the officers.
local GuildOS = _G.GuildOS
local UI = GuildOS.UI
local Claims = {}
GuildOS.TrialClaims = Claims

local MAX_LISTED = 400

local function shortOf(s) return type(s) == "string" and (s:match("^([^-]+)") or s) or "" end
local function TT() return GuildOS.TrialTracker end

-- Officer side: the names of open trials nobody has claimed.
function Claims:UnclaimedNames()
    local tt, out = TT(), {}
    local trials = GuildOS.db and GuildOS.db.trials
    if not tt or type(trials) ~= "table" then return out end
    for key, trial in pairs(trials) do
        if type(trial) == "table" and tt:IsUnresolved(trial) and not tt:HasLeft(trial) and tt.IsAutoSponsor(trial.sponsor) then
            out[#out + 1] = shortOf(key)
        end
    end
    table.sort(out)
    while #out > MAX_LISTED do table.remove(out) end
    return out
end

-- Officer side: share that list, at most once in 20 seconds.
function Claims:Publish()
    if not GuildOS:IsOfficer() or not (GuildOS.EKO and GuildOS.EKO.SetShared) then return end
    local now = GetTime and GetTime() or 0
    if self._pubAt and now - self._pubAt < 20 then
        if not self._pubPending then
            self._pubPending = true
            GuildOS.Compat.After(21, function() self._pubPending = nil; self:Publish() end)
        end
        return
    end
    self._pubAt = now
    GuildOS.EKO:SetShared("unclaimed", self:UnclaimedNames(), "BULK")
end

-- What a recruiter sees: the officers' list, minus what they have just claimed.
function Claims:Listed()
    if GuildOS:IsOfficer() then
        -- Officers read their own trials; no shared list needed.
        self.sent = self.sent or {}
        local out = {}
        for _, n in ipairs(self:UnclaimedNames()) do
            if not self.sent[n] then out[#out + 1] = n end
        end
        return out
    end
    local db = GuildOS.EKO and GuildOS.EKO.DB and GuildOS.EKO:DB()
    local rec = db and db.shared and db.shared.unclaimed
    local list = rec and rec.data
    if type(list) ~= "table" then return {} end
    self.sent = self.sent or {}
    local out = {}
    for _, n in ipairs(list) do
        if type(n) == "string" and not self.sent[n] then out[#out + 1] = n end
    end
    return out
end

function Claims:Send(name)
    if type(name) ~= "string" then return end
    self.sent = self.sent or {}
    if GuildOS:IsOfficer() then
        -- An officer records it here: the claimer becomes the sponsor and the join is credited.
        local tt, trials = TT(), GuildOS.db and GuildOS.db.trials
        if not tt or type(trials) ~= "table" then return end
        local want, me = shortOf(name):lower(), shortOf(UnitName("player"))
        for key, trial in pairs(trials) do
            if shortOf(key):lower() == want and tt:IsUnresolved(trial) and tt.IsAutoSponsor(trial.sponsor) then
                if tt:SetSponsor(key, me) then
                    self.sent[name] = true
                    GuildOS:Print("You claimed " .. shortOf(key) .. ". It counts toward your recruits.")
                    self:Publish()
                end
                return
            end
        end
        return
    end
    if not GuildOS.SyncService then return end
    self.sent[name] = true
    GuildOS.SyncService:Publish("claimreq", "claim", { name = name }, { priority = "NORMAL" })
    GuildOS:Print("Claim sent for " .. name .. ". An officer's game records it, so it can take a moment.")
end

-- Officer side: apply a recruiter's claim. The sender has to be a recruiter (or an officer); a recruit
-- already credited to someone is left alone, and the officer's own checks in SetSponsor decide.
if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.claimreq = true
    GuildOS.SyncService:On("claimreq", function(env, sender)
        if not GuildOS:IsOfficer() then return end
        local d = type(env) == "table" and env.data
        if type(d) ~= "table" or env.act ~= "claim" or type(d.name) ~= "string" then return end
        if not (GuildOS:CanRecruitByName(sender) or GuildOS:IsOfficerByName(sender)) then return end
        local want = shortOf(d.name):lower()
        local tt = TT()
        local trials = GuildOS.db and GuildOS.db.trials
        if not tt or type(trials) ~= "table" then return end
        for key, trial in pairs(trials) do
            if shortOf(key):lower() == want and tt:IsUnresolved(trial) and tt.IsAutoSponsor(trial.sponsor) then
                -- SetSponsor wants an officer: this client is one. The sponsor is the recruiter who asked.
                local ok = tt:SetSponsor(key, shortOf(sender))
                if ok then GuildOS:Print(shortOf(sender) .. " claimed " .. shortOf(key) .. ".") end
                break
            end
        end
        Claims:Publish()
    end)
end

-- Officers keep the shared list current: after any change to the trials, and a little after login.
do
    local tt = GuildOS.TrialTracker
    if tt and tt.BroadcastTrials and not tt._claimsHooked then
        tt._claimsHooked = true
        local orig = tt.BroadcastTrials
        tt.BroadcastTrials = function(self, ...)
            local r = orig(self, ...)
            GuildOS:SafeCall(Claims.Publish, Claims)
            return r
        end
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function()
        C_Timer.After(45, function() GuildOS:SafeCall(Claims.Publish, Claims) end)
    end)
end

-- The recruiter's panel: one row per unclaimed recruit, with Claim.
function Claims:Count()
    local ok, list = pcall(self.Listed, self)
    return ok and #list or 0
end

function GuildOS:CreateClaimPanel(parent)
    local C = UI.COLORS or {}
    local GAP = UI.GAP or 8
    local title = UI:CreateText(parent, "Unclaimed recruits", 13, 1, 1, 1)
    title:SetPoint("TOPLEFT", 10, -GAP)
    local info = UI:CreateText(parent, "", 10, 0.7, 0.7, 0.7)
    info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    info:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
    info:SetJustifyH("LEFT")
    local scroll, content = UI:CreateScrollFrame(parent, "OutlawOSClaimScroll")
    scroll:SetPoint("TOPLEFT", 0, -64)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    content:SetSize(1, 1)
    local rows = {}
    local function refresh()
        local list = Claims:Listed()
        info:SetText(#list > 0
            and string.format("%d open recruit(s) with no sponsor. Click Claim on the ones you invited and it counts toward your recruits.", #list)
            or "Nothing to claim right now.")
        if GuildOS.RosterFrameClaimTab then GuildOS.RosterFrameClaimTab() end
        for _, r in ipairs(rows) do r:Hide() end
        local y = 0
        for i, name in ipairs(list) do
            local r = rows[i]
            if not r then
                r = CreateFrame("Frame", nil, content)
                r:SetHeight(26)
                r.name = UI:CreateText(r, "", 11, 1, 1, 1)
                r.name:SetPoint("LEFT", 10, 0)
                r.btn = UI:CreateButton(r, "Claim", 70, 20)
                r.btn:SetPoint("LEFT", 260, 0)
                r.btn:SetScript("OnClick", function()
                    if r.who then Claims:Send(r.who); GuildOS.Compat.After(0.1, refresh) end
                end)
                rows[i] = r
            end
            r.who = name
            r.name:SetText(name)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y)
            r:Show()
            y = y + 28
        end
        content:SetHeight(math.max(1, y))
        content:SetWidth(math.max(1, (parent:GetWidth() or 600) - 30))
    end
    parent:SetScript("OnShow", refresh)
    return refresh
end
