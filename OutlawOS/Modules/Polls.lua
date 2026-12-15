----------------------------------------------------------------------
-- Guild OS - Polls / Voting
-- Officers create a poll; members vote. Polls are broadcast via
-- SyncService (domain "poll"): "create"/"close" are officer actions,
-- "vote" is a member action recorded per voter on every client.
--
-- Catching up (1.52.1). Those messages reach only the clients online when they are sent, so a member who was
-- offline missed the poll, or other members' votes, and the officer who closes a vote could miss votes too. Now:
--   pull   any member, at login: "send me what I missed"
--   state  an officer answers with every open (or lately closed) poll and its votes, and the deleted ids
--   mine   any member, at login and when asked: their own votes on open polls, so a vote cast while no
--          officer was online still reaches them
-- Every vote carries the time it was cast; the newest vote per voter wins. Deleted polls are remembered
-- (db.polls.gone) so a client that missed the delete never brings one back. A vote for a poll not heard of
-- yet waits (db.polls.pending) until the poll arrives.
----------------------------------------------------------------------
local Polls = {}
GuildOS.Polls = Polls
local L = GuildOS.L
local keyOf   -- defined below; the catch-up functions use it

function Polls:Initialize()
    GuildOS.db.polls = GuildOS.db.polls or { list = {} }
    GuildOS.db.polls.list = GuildOS.db.polls.list or {}
    GuildOS.db.polls.gone = GuildOS.db.polls.gone or {}
    GuildOS.db.polls.pending = GuildOS.db.polls.pending or {}
    local S = GuildOS.SyncService
    if S then
        -- members may ask, and send their own votes; "state" stays an officer's
        if S.MEMBER_ACTIONS and S.MEMBER_ACTIONS.poll then
            S.MEMBER_ACTIONS.poll.pull = true
            S.MEMBER_ACTIONS.poll.mine = true
        end
        S:On("poll", function(env, sender) Polls:OnSync(env, sender) end)
    end
    -- forget tombstones and parked votes after 30 days
    local cut = GetServerTime() - 30 * 86400
    for id, at in pairs(GuildOS.db.polls.gone) do if (tonumber(at) or 0) < cut then GuildOS.db.polls.gone[id] = nil end end
    for id, v in pairs(GuildOS.db.polls.pending) do if type(v) ~= "table" or (tonumber(v._at) or 0) < cut then GuildOS.db.polls.pending[id] = nil end end
    -- catch up a little after login, once the guild roster and comms are ready
    C_Timer.After(20 + math.random() * 20, function() GuildOS:SafeCall(function() Polls:CatchUp() end) end)
end

-- Ask for what was missed, and send my own votes on open polls.
function Polls:CatchUp()
    if not (GuildOS.SyncService and IsInGuild and IsInGuild()) then return end
    self._pulledAt = GetServerTime()
    GuildOS.SyncService:Publish("poll", "pull", {}, { priority = "BULK" })
    self:SendMine()
end

-- Ask now, no more than once in 45 seconds. The Movies tab uses it when the movie record names a vote this client
-- doesn't hold yet (just logged in or updated, before the login catch-up above has run).
function Polls:PullNow()
    if not (GuildOS.SyncService and IsInGuild and IsInGuild()) then return false end
    local now = GetServerTime()
    if now - (self._pulledAt or 0) < 45 then return false end
    self._pulledAt = now
    GuildOS.SyncService:Publish("poll", "pull", {}, { priority = "NORMAL" })
    return true
end

function Polls:SendMine()
    local me = keyOf(GuildOS.Compat.PlayerName())
    local out, n = {}, 0
    for id, p in pairs(self:GetList()) do
        local opt = p.votes and p.votes[me]
        if opt and not self:IsClosed(p) then
            out[id] = { opt, (p.vat and p.vat[me]) or p.ts or 0 }
            n = n + 1
        end
    end
    if n > 0 then GuildOS.SyncService:Publish("poll", "mine", { v = out }, { priority = "BULK" }) end
end

-- What an officer hands to a member who asks: open polls and those closed in the last 14 days, with votes.
function Polls:StateData()
    local polls, cut = {}, GetServerTime() - 14 * 86400
    for id, p in pairs(self:GetList()) do
        if not self:IsClosed(p) or (tonumber(p.ts) or 0) >= cut then polls[id] = p end
    end
    return { polls = polls, gone = GuildOS.db.polls.gone }
end

-- One voter's vote, kept only when newer than the one held.
function Polls:ApplyVote(p, voter, opt, at)
    opt, at = tonumber(opt), tonumber(at) or 0
    if not (p and voter and opt) or self:IsClosed(p) then return false end
    if opt < 1 or opt > #(p.options or {}) then return false end
    p.votes = p.votes or {}; p.vat = p.vat or {}
    local held = p.vat[voter]
    if p.votes[voter] ~= nil and held and at <= held then return false end
    if p.votes[voter] ~= nil and not held and at == 0 then return false end
    p.votes[voter] = opt; p.vat[voter] = at
    return true
end

-- Votes that came before their poll: applied once the poll is here.
function Polls:ApplyPending(id)
    local pend = GuildOS.db.polls.pending[id]
    local p = self:GetList()[id]
    if not (pend and p) then return end
    for voter, v in pairs(pend) do
        if voter ~= "_at" and type(v) == "table" then self:ApplyVote(p, voter, v[1], v[2]) end
    end
    GuildOS.db.polls.pending[id] = nil
end

local function park(id, voter, opt, at)
    local pend = GuildOS.db.polls.pending
    pend[id] = pend[id] or { _at = GetServerTime() }
    pend[id][voter] = { opt, at }
end

function Polls:GetList() return GuildOS.db.polls.list end

local function newId()
    return string.format("%X%04X", GetServerTime(), math.random(0, 0xFFFF))
end

keyOf = function(name)
    local short = (name or ""):match("^([^-]+)") or name
    -- Retail: the sender's own realm, or two connected-realm namesakes are one person (ADR-0026).
    local realm = GuildOS.Client.isRetail and (name or ""):match("^[^-]+%-(.+)$") or GetRealmName()
    return GuildOS:GetPlayerKey(short, realm)
end

-- Sorted polls: open first, then newest.
function Polls:GetSorted()
    local list = {}
    for _, p in pairs(self:GetList()) do list[#list + 1] = p end
    table.sort(list, function(a, b)
        local ca, cb = self:IsClosed(a), self:IsClosed(b)
        if ca ~= cb then return not ca end
        return (a.ts or 0) > (b.ts or 0)
    end)
    return list
end

-- Closed: closed by an officer, or past the day it was set to close (#10). Every client works it out
-- from the same stored day, so no one needs a message to close a poll on time.
function Polls:IsClosed(p)
    if not p then return true end
    if p.closed then return true end
    local at = tonumber(p.closesAt)
    return at ~= nil and GetServerTime() >= at
end

----------------------------------------------------------------------
-- Mutations
----------------------------------------------------------------------
-- `opts`: hideResults (the tallies stay hidden until it closes, #9), days (it closes that many days on, #10).
function Polls:Create(question, options, opts)
    if not GuildOS:IsOfficer() then
        GuildOS:Print(L["|cffFF4444Officers only.|r"])
        return
    end
    question = strtrim(question or "")
    if question == "" or type(options) ~= "table" or #options < 2 then
        GuildOS:Print(L["A poll needs a question and at least 2 options."])
        return
    end
    opts = opts or {}
    local now = GetServerTime()
    local p = {
        id = newId(), question = question, options = options, votes = {},
        author = GuildOS.Compat.PlayerName(), ts = now, closed = false,
        hideResults = opts.hideResults and true or nil,
        closesAt = (tonumber(opts.days) and opts.days > 0) and (now + opts.days * 86400) or nil,
    }
    self:GetList()[p.id] = p
    if GuildOS.SyncService then
        local rev = GuildOS.SyncService:NextRevision("poll", p.id)
        GuildOS.SyncService:Publish("poll", "create", { poll = {
            id = p.id, question = p.question, options = p.options, author = p.author, ts = p.ts,
            hideResults = p.hideResults, closesAt = p.closesAt,
        } }, { rev = rev })
    end
    self:Refresh()
end

function Polls:Vote(id, opt)
    local p = self:GetList()[id]
    if not p or self:IsClosed(p) then return end
    p.votes = p.votes or {}; p.vat = p.vat or {}
    local me, at = keyOf(GuildOS.Compat.PlayerName()), GetServerTime()
    p.votes[me] = opt; p.vat[me] = at
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("poll", "vote", { id = id, opt = opt, at = at })
    end
    self:Refresh()
end

function Polls:Close(id)
    if not GuildOS:IsOfficer() then return end
    local p = self:GetList()[id]
    if not p then return end
    p.closed = true
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("poll", "close", { id = id })
    end
    self:Refresh()
end

-- Opens a closed poll again (#12): it stays open until closed by hand, and its set close day is dropped.
function Polls:Reopen(id)
    if not GuildOS:IsOfficer() then return end
    local p = self:GetList()[id]
    if not p then return end
    p.closed = false
    p.closesAt = nil
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("poll", "reopen", { id = id })
    end
    self:Refresh()
end

-- Removes a poll and its votes everywhere (#11).
function Polls:Delete(id)
    if not GuildOS:IsOfficer() then return end
    if not self:GetList()[id] then return end
    self:GetList()[id] = nil
    GuildOS.db.polls.gone[id] = GetServerTime()
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("poll", "delete", { id = id })
    end
    self:Refresh()
end

----------------------------------------------------------------------
-- Sync
----------------------------------------------------------------------
function Polls:OnSync(env, sender)
    local d = env.data
    if env.act == "create" and d and d.poll then
        local p = d.poll
        if p.id and GuildOS.db.polls.gone[p.id] then return end
        if GuildOS.SyncService:ShouldApply("poll", p.id, env.rev) then
            local existing = self:GetList()[p.id]
            p.votes = (existing and existing.votes) or {}
            self:GetList()[p.id] = p
            GuildOS.SyncService:SetRevision("poll", p.id, env.rev)
            self:ApplyPending(p.id)
            self:Refresh()
        end
    elseif env.act == "close" and d and d.id then
        local p = self:GetList()[d.id]
        if p then p.closed = true; self:Refresh() end
    elseif env.act == "reopen" and d and d.id then
        local p = self:GetList()[d.id]
        if p then p.closed = false; p.closesAt = nil; self:Refresh() end
    elseif env.act == "delete" and d and d.id then
        GuildOS.db.polls.gone[d.id] = GetServerTime()
        if self:GetList()[d.id] then self:GetList()[d.id] = nil; self:Refresh() end
    elseif env.act == "vote" and d and d.id and d.opt then
        local p = self:GetList()[d.id]
        local at = tonumber(d.at) or GetServerTime()
        if p then
            if self:ApplyVote(p, keyOf(sender), d.opt, at) then self:Refresh() end
        elseif not GuildOS.db.polls.gone[d.id] then
            park(d.id, keyOf(sender), d.opt, at)
        end
    elseif env.act == "mine" and d and type(d.v) == "table" then
        local voter, changed = keyOf(sender), false
        for id, v in pairs(d.v) do
            if type(v) == "table" then
                local p = self:GetList()[id]
                if p then changed = self:ApplyVote(p, voter, v[1], v[2]) or changed
                elseif not GuildOS.db.polls.gone[id] then park(id, voter, v[1], v[2]) end
            end
        end
        if changed then self:Refresh() end
    elseif env.act == "pull" then
        -- an officer answers, once: the first answer heard in the wait stops the others
        if GuildOS:IsOfficer() and not GuildOS.TEST_BUILD then
            local asked = GetServerTime()
            C_Timer.After(2 + math.random() * 8, function()
                if (self._stateHeardAt or 0) >= asked then return end
                GuildOS.SyncService:Publish("poll", "state", self:StateData(), { priority = "BULK" })
                self._stateHeardAt = GetServerTime()
            end)
        end
        -- and anyone with votes on open polls sends them, a little later, no more than once in ten minutes
        if (GetServerTime() - (self._mineAt or 0)) > 600 then
            self._mineAt = GetServerTime()
            C_Timer.After(5 + math.random() * 20, function() GuildOS:SafeCall(function() self:SendMine() end) end)
        end
    elseif env.act == "state" and d then
        self._stateHeardAt = GetServerTime()
        local changed = false
        for id, at in pairs(type(d.gone) == "table" and d.gone or {}) do
            if not GuildOS.db.polls.gone[id] then GuildOS.db.polls.gone[id] = tonumber(at) or GetServerTime() end
            if self:GetList()[id] then self:GetList()[id] = nil; changed = true end
        end
        for id, inc in pairs(type(d.polls) == "table" and d.polls or {}) do
            if type(inc) == "table" and type(inc.options) == "table" and not GuildOS.db.polls.gone[id] then
                local p = self:GetList()[id]
                if not p then
                    p = { id = id, question = inc.question, options = inc.options, author = inc.author, ts = inc.ts,
                        hideResults = inc.hideResults, closesAt = inc.closesAt, votes = {}, vat = {} }
                    self:GetList()[id] = p
                    changed = true
                end
                if inc.closed and not p.closed then p.closed = true; changed = true end
                local wasClosed = p.closed
                p.closed = false   -- merge the votes first: a vote cast before the close still counts
                for voter, opt in pairs(type(inc.votes) == "table" and inc.votes or {}) do
                    local at = type(inc.vat) == "table" and inc.vat[voter] or 0
                    if self:ApplyVote(p, voter, opt, at) then changed = true end
                end
                p.closed = wasClosed
                self:ApplyPending(id)
            end
        end
        if changed then self:Refresh() end
    end
end

function Polls:Refresh()
    if self.uiRefresh then GuildOS:SafeCall(self.uiRefresh) end
end

----------------------------------------------------------------------
-- UI
----------------------------------------------------------------------
function Polls:Show()
    local UI = GuildOS.UI
    local C = GuildOS.Colors

    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "GuildOSPollsFrame", UIParent, "BackdropTemplate")
        f:SetSize(480, 440)
        f:SetPoint("CENTER")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(f) })
        f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        UI:StylePopup(f)
        f:SetFrameStrata("HIGH")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(s) s:StartMoving() end)
        f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)

        local title = UI:CreateTitle(f, L["Guild Polls"], 15)
        title:SetPoint("TOPLEFT", 16, -14)
        local close = UI:CreateCloseButton(f)
        close:SetPoint("TOPRIGHT", -8, -8)
        close:SetScript("OnClick", function() f:Hide() end)

        local listTop = -44
        if GuildOS:IsOfficer() then
            -- The shared fields (#371): the question's hint inside it while empty, the options box
            -- three lines tall with its hint right under it.
            local qBox = UI:CreateInput(f, 330, 24, { max = 150, placeholder = L["Question..."] })
            qBox:SetPoint("TOPLEFT", 16, -42)

            local oArea = UI:CreateTextArea(f, 0, 56)   -- a multi-line EditBox alone shrinks to one line
            oArea:SetPoint("TOPLEFT", qBox, "BOTTOMLEFT", 0, -8)
            oArea:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -74)
            local oBox = oArea.edit
            local oHint = UI:CreateText(f, L["One option per line (2-6)"], 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            oHint:SetPoint("TOPLEFT", oArea, "BOTTOMLEFT", 0, -4)

            local createBtn = UI:CreateButton(f, L["Create Poll"], 110, 24)
            createBtn:SetPoint("LEFT", qBox, "RIGHT", 8, 0)
            createBtn:SetScript("OnClick", function()
                local opts = {}
                for line in (oBox:GetText() .. "\n"):gmatch("([^\n]*)\n") do
                    local t = strtrim(line)
                    if t ~= "" and #opts < 6 then opts[#opts + 1] = t end
                end
                GuildOS.Polls:Create(qBox:GetText(), opts)
                qBox:SetText(""); oBox:SetText(""); qBox:ClearFocus(); oBox:ClearFocus()
            end)
            listTop = -156
        end

        local holder = CreateFrame("Frame", nil, f)
        holder:SetPoint("TOPLEFT", 16, listTop)
        holder:SetPoint("BOTTOMRIGHT", -12, 14)
        local scroll, child = UI:CreateScrollFrame(holder, "GuildOSPollsScroll")
        scroll:SetAllPoints()
        -- The rows hang from both of the child's top corners; it keeps the list's width (#371).
        UI:BindScrollChildWidth(scroll, child)
        f.child = child
        f.holder = holder
        self.frame = f
    end

    local function refresh()
        if not f:IsShown() then return end
        local child = f.child
        for _, c in pairs({ child:GetChildren() }) do c:Hide() end
        for _, r in pairs({ child:GetRegions() }) do r:Hide() end

        local polls = GuildOS.Polls:GetSorted()
        local isOfficer = GuildOS:IsOfficer()
        local myKey = keyOf(GuildOS.Compat.PlayerName())
        local y = 0
        for _, p in ipairs(polls) do
            -- Question: the text colour, a closed one the soft one (#371).
            local qc = p.closed and C.textSoft or C.text
            local closable = isOfficer and not p.closed
            local q = UI:CreateText(child, (p.closed and "[" .. L["closed"] .. "] " or "") .. p.question, 12, qc.r, qc.g, qc.b)
            q:SetPoint("TOPLEFT", 0, -y)
            q:SetPoint("TOPRIGHT", closable and -64 or 0, -y)
            q:SetJustifyH("LEFT")
            if closable then
                local closeBtn = UI:CreateButton(child, L["Close"], 56, 18)
                closeBtn:SetPoint("TOPRIGHT", 0, -y)
                local id = p.id
                closeBtn:SetScript("OnClick", function() GuildOS.Polls:Close(id) end)
            end
            y = y + math.max(18, (q:GetStringHeight() or 14) + 4)

            -- Tally
            local total = 0
            local counts = {}
            for _, opt in pairs(p.votes or {}) do
                counts[opt] = (counts[opt] or 0) + 1
                total = total + 1
            end
            local myVote = p.votes and p.votes[myKey]

            for idx, optText in ipairs(p.options or {}) do
                local n = counts[idx] or 0
                local pct = total > 0 and math.floor(n / total * 100 + 0.5) or 0
                local label = string.format("%s  (%d · %d%%)", optText, n, pct)
                local btn = UI:CreateButton(child, label, 1, 20)
                btn:SetPoint("TOPLEFT", 0, -y)
                btn:SetPoint("TOPRIGHT", 0, -y)
                -- My vote is the selected option, as every selection is marked (#371).
                UI:SetSelected(btn, myVote == idx)
                btn.label:SetJustifyH("LEFT")
                btn.label:ClearAllPoints()
                btn.label:SetPoint("LEFT", 8, 0)
                if not p.closed then
                    local id, oi = p.id, idx
                    btn:SetScript("OnClick", function() GuildOS.Polls:Vote(id, oi) end)
                end
                y = y + 22
            end

            local meta = UI:CreateText(child, string.format(L["%d vote(s) · by %s"], total, p.author or "?"),
                11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            meta:SetPoint("TOPLEFT", 0, -y)
            y = y + 22
        end
        if #polls == 0 then
            local empty = UI:CreateText(child, L["No polls yet."], 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
            empty:SetPoint("TOPLEFT", 0, 0)
        end
        child:SetHeight(math.max(1, y))
    end

    self.uiRefresh = refresh
    f:SetScript("OnShow", refresh)
    f:Show()
    refresh()
end
