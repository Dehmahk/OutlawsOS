----------------------------------------------------------------------
-- Guild OS - Recruit Scanner
-- Active recruiting: /who-scan unguilded candidates, mass-whisper a
-- template, capture replies. Officer-gated, OFF by default, fail-safe.
----------------------------------------------------------------------
local RecruitScanner = {}
GuildOS.RecruitScanner = RecruitScanner
local L = GuildOS.L

-- Who was whispered, and until when. Looked up live, never kept: the table lives in the guild's
-- database, and a copy taken at startup would stop being the saved one if the database changed after.
local function cdTable()
    local rs = GuildOS.db and GuildOS.db.recruitScanner
    if not rs then return {} end
    rs.contacted = rs.contacted or {}
    return rs.contacted
end

RecruitScanner.DEFAULTS = {
    template    = "Hi [player], we're recruiting — whisper me if interested!",
    minLevel    = 0,
    maxLevel    = GuildOS.Client.maxLevel,
    classes     = {},     -- set { WARRIOR=true }; empty = any
    batchMax    = 10,
    cooldownSec = 1800,
}

function RecruitScanner:Initialize()
    GuildOS.db.recruitScanner = GuildOS.db.recruitScanner or {}
    for k, v in pairs(self.DEFAULTS) do
        if GuildOS.db.recruitScanner[k] == nil then
            GuildOS.db.recruitScanner[k] = (type(v) == "table") and GuildOS:DeepCopy(v) or v
        end
    end
    GuildOS.db.recruitScanner.inbox = GuildOS.db.recruitScanner.inbox or {}
    self:_ExpireInbox()     -- replies from weeks ago are not applicants waiting (issue #311)
    self._results = {}
    -- EKO patch: remember who was whispered across reloads/logins, and skip them for 7 days.
    GuildOS.db.recruitScanner.cooldownSec = 7 * 24 * 3600
    GuildOS.db.recruitScanner.contacted = GuildOS.db.recruitScanner.contacted or {}
    local nowTs = GetServerTime()
    for k, untilTs in pairs(GuildOS.db.recruitScanner.contacted) do
        if type(untilTs) ~= "number" or untilTs <= nowTs then GuildOS.db.recruitScanner.contacted[k] = nil end
    end
    self:_HookWhispers()
    self._RegisterEvents = self._RegisterEvents or function() end
    self:_RegisterEvents()      -- real body in Task 2 (until then, a stub below)
    self:_RegisterTests()
end

----------------------------------------------------------------------
-- Pure logic (unit-tested)
----------------------------------------------------------------------
function RecruitScanner:_ExpandTemplate(tmpl, cand)
    tmpl = tmpl or ""
    cand = cand or {}
    local out = tmpl
    out = out:gsub("%[player%]", cand.name or "")
    out = out:gsub("%[class%]", cand.class or "")
    out = out:gsub("%[level%]", tostring(cand.level or ""))
    return out
end

-- Who a candidate is to the scanner: the name it is selected, shown and whispered by. On retail
-- /who names a connected realm's player with their realm, and two namesakes differ only by it, so
-- it is the whole name /who gave; elsewhere the name alone, as before (issue #184).
function RecruitScanner:Addr(cand)
    return GuildOS.Client.isRetail and cand.full or cand.name
end

-- The key a contacted player's cooldown and reply are remembered under: the whole key on retail
-- (a name without a realm is this realm's), the name alone elsewhere (issue #184).
local function contactKey(name)
    if GuildOS.Client.isRetail then return GuildOS:KeyOfRosterName(name) end
    return name:match("^([^-]+)") or name
end

function RecruitScanner:_CandidateOK(cand, filters, isBannedFn)
    if not cand or not cand.name then return false end
    if cand.guilded then return false end                       -- unguilded only
    filters = filters or {}
    if (filters.minLevel or 0) > 0 and (cand.level or 0) < filters.minLevel then return false end
    if filters.maxLevel and (cand.level or 0) > filters.maxLevel then return false end
    if filters.classes and next(filters.classes) ~= nil and not filters.classes[cand.class] then return false end
    if isBannedFn and isBannedFn(cand.full or cand.name) then return false end   -- /who's realm too (#184)
    if RecruitScanner:_EkoRecentlyLeft(cand.name) then return false end   -- EKO patch
    -- EKO patch: hide anyone whispered in the last 7 days from the results.
    local ekoCd = cdTable()[contactKey(cand.name)]
    if ekoCd and ekoCd > GetServerTime() then return false end
    return true
end

-- Somebody who left the guild or was kicked is never offered by the Scanner again. The name is kept in
-- recruitScanner.leftGuild (the audit log is pruned with age), and the log is read too, so people who
-- left before this was kept are caught as soon as they come up.
function RecruitScanner:NoteLeft(name, ts)
    if type(name) ~= "string" or name == "" then return end
    local rs = GuildOS.db and GuildOS.db.recruitScanner
    if not rs then return end
    rs.leftGuild = rs.leftGuild or {}
    local short = (name:match("^([^-]+)") or name):lower()
    if not rs.leftGuild[short] then rs.leftGuild[short] = tonumber(ts) or GetServerTime() end
end

function RecruitScanner:_EkoRecentlyLeft(name)
    if not name then return false end
    local rs = GuildOS.db and GuildOS.db.recruitScanner
    local short = (name:match("^([^-]+)") or name):lower()
    if rs and rs.leftGuild and rs.leftGuild[short] then return true end
    local rl = GuildOS.db and GuildOS.db.rosterLog
    local store = rl and rl.events
    if not store then return false end
    for i = #store, 1, -1 do
        local e = store[i]
        if (e.action == "leave" or e.action == "kick")
            and e.target and ((e.target:match("^([^-]+)") or e.target):lower() == short) then
            self:NoteLeft(e.target, e.timestamp)
            return true
        end
    end
    return false
end

----------------------------------------------------------------------
-- /who scan (fail-safe)
----------------------------------------------------------------------
function RecruitScanner:Scan(onDone)
    if not GuildOS:CanRecruit() then return end
    if self._scanBusy then return end
    self._scanBusy = true
    self._results = {}
    self._hiddenCount = 0
    self._whisperQueue = nil    -- a new scan drops a Forever batch left half sent (issue #61)
    local cfg = GuildOS.db.recruitScanner
    if not self._whoFrame then
        self._whoFrame = CreateFrame("Frame")
        self._whoFrame:SetScript("OnEvent", function() RecruitScanner:_OnWhoResult() end)
    end
    GuildOS.Compat.RegisterEvent(self._whoFrame, "WHO_LIST_UPDATE")
    self._onScanDone = onDone
    GuildOS.Compat.SetWhoToUI(true)
    -- level-range query; Blizzard caps results (~50). classes filtered post-hoc.
    -- Capped at the game's top: a Forever client saved 70 here before it knew its cap (issue #53).
    local cap = GuildOS.Client.maxLevel
    local q = string.format("%d-%d", (cfg.minLevel or 1) > 0 and cfg.minLevel or 1, math.min(cfg.maxLevel or cap, cap))
    GuildOS.Compat.SendWho(q)
    GuildOS.Compat.After(6, function()
        if RecruitScanner._scanBusy then RecruitScanner:_FinishScan() end
    end)
end

function RecruitScanner:_OnWhoResult()
    local cfg = GuildOS.db.recruitScanner
    local isBanned = function(n) return GuildOS.BanList and GuildOS.BanList:IsBanned(n) end
    local out, total = {}, 0
    if C_FriendList and C_FriendList.GetNumWhoResults then
        local n = C_FriendList.GetNumWhoResults() or 0
        for i = 1, n do
            local w = C_FriendList.GetWhoInfo(i)
            if w and w.fullName then
                total = total + 1
                local short = w.fullName:match("^([^-]+)") or w.fullName
                local cand = {
                    name = short, full = w.fullName, level = w.level, class = w.filename,
                    zone = w.area, guilded = (w.fullGuildName ~= nil and w.fullGuildName ~= ""),
                }
                if self:_CandidateOK(cand, cfg, isBanned) then out[#out + 1] = cand end
            end
        end
    end
    self._results = out
    self._hiddenCount = total - #out   -- EKO patch: shown next to "found" so the filters are visible
    self:_FinishScan()
end

function RecruitScanner:_FinishScan()
    if self._whoFrame then self._whoFrame:UnregisterEvent("WHO_LIST_UPDATE") end
    GuildOS.Compat.SetWhoToUI(false)
    self._scanBusy = nil
    if self._onScanDone then GuildOS:SafeCall(self._onScanDone) end
end

-- A banned player never shows in the results, even one found before the ban was added: the list is
-- cleaned when it is read, and the hidden count grows by what was dropped.
local function bannedNow(name)
    local b = GuildOS.BanList
    return name and b and b:IsBanned(name) or false
end

function RecruitScanner:GetResults()
    local res = self._results or {}
    for i = #res, 1, -1 do
        local c = res[i]
        if bannedNow(c.full or c.name) or self:_EkoRecentlyLeft(c.name) then
            table.remove(res, i)
            self._hiddenCount = (self._hiddenCount or 0) + 1
            if self._selected then self._selected[self:Addr(c)] = nil end
        end
    end
    return res
end

----------------------------------------------------------------------
-- Mass-whisper (throttled, cooldown, batch-capped)
----------------------------------------------------------------------
function RecruitScanner:WhisperSelected(names)
    if not GuildOS:CanRecruit() then return end
    local cfg = GuildOS.db.recruitScanner
    local now = GetServerTime()
    local plan = {}
    for _, name in ipairs(names or {}) do
        if #plan >= (cfg.batchMax or 10) then break end
        -- Taken up by this batch (sent or skipped): no longer selected, so what is left selected is
        -- exactly what the next batch will whisper.
        if self._selected then self._selected[name] = nil end
        local cd = cdTable()[contactKey(name)]
        -- Banned again at the click: a ban may have arrived since the scan, and on retail a name
        -- without a realm is this realm's player, whoever the scan listed (issue #184).
        local banned = GuildOS.BanList and GuildOS.BanList:IsBanned(name)
        if not (cd and cd > now) and not banned then
            local cand
            for _, r in ipairs(self._results) do if self:Addr(r) == name then cand = r; break end end
            plan[#plan + 1] = { name = name, msg = self:_ExpandTemplate(cfg.template, cand or { name = name }) }
        end
    end
    -- EKO patch: say how many were skipped because they were already whispered.
    local ekoSkipped = math.min(#(names or {}), cfg.batchMax or 10) - #plan
    if ekoSkipped > 0 then
        GuildOS:Print(string.format("|cffFFD700EKO:|r skipped %d already whispered in the last 7 days.", ekoSkipped))
    end
    if #plan == 0 then return end
    if GuildOS.Compat.NeedsClick() then
        -- WoW: Forever drops a whisper sent from a timer (issue #61): the first goes out in
        -- this click, the rest one per click on "Whisper next".
        self._whisperQueue = plan
        self:WhisperNext()
        if #plan > 0 then
            GuildOS:Print(string.format(GuildOS.L["%d more: click Whisper next to send each one."], #plan))
        end
        return
    end
    for i, w in ipairs(plan) do
        cdTable()[contactKey(w.name)] = now + (cfg.cooldownSec or 1800)
        GuildOS.Compat.After(i * 1.5, function()    -- throttle: 1.5s between whispers
            SendChatMessage(w.msg, "WHISPER", nil, w.name)
            if GuildOS.Office then GuildOS.Office:CountPitch() end   -- The Office: pitches this client sent
        end)
    end
    GuildOS:Print(string.format(GuildOS.L["Whispering %d candidate(s)…"], #plan))
end

-- Any whisper that carries the recruit template starts the cooldown, whichever window or addon sent
-- it (the scanner, a quick reply, a macro). Before this only the scanner's own buttons did, so a
-- prospect pitched another way could be pitched again the same day.
function RecruitScanner:_HookWhispers()
    if self._whisperHooked or type(hooksecurefunc) ~= "function" then return end
    self._whisperHooked = true
    hooksecurefunc("SendChatMessage", function(msg, chatType, _, target)
        if chatType ~= "WHISPER" or type(msg) ~= "string" or type(target) ~= "string" or target == "" then return end
        local ok, err = pcall(function()
            local cfg = GuildOS.db and GuildOS.db.recruitScanner
            local tmpl = cfg and cfg.template
            if type(tmpl) ~= "string" or tmpl == "" then return end
            local sent = RecruitScanner:_ExpandTemplate(tmpl, { name = target })
            if msg:sub(1, 60) ~= sent:sub(1, 60) then return end
            local key = contactKey(target)
            local untilTs = GetServerTime() + (cfg.cooldownSec or 1800)
            local t = cdTable()
            if (t[key] or 0) < untilTs then t[key] = untilTs end
        end)
    end)
end

-- Whispers waiting for a click (WoW: Forever).
function RecruitScanner:PendingWhispers()
    return self._whisperQueue and #self._whisperQueue or 0
end

-- The click: send the next whisper waiting. Returns how many are left.
function RecruitScanner:WhisperNext()
    local q = self._whisperQueue
    local w = q and table.remove(q, 1)
    if w then
        SendChatMessage(w.msg, "WHISPER", nil, w.name)
        if GuildOS.Office then GuildOS.Office:CountPitch() end   -- The Office
        cdTable()[contactKey(w.name)] = GetServerTime() + ((GuildOS.db.recruitScanner or {}).cooldownSec or 1800)
    end
    return self:PendingWhispers()
end

----------------------------------------------------------------------
-- Reply inbox
----------------------------------------------------------------------
function RecruitScanner:_RegisterEvents()
    local f = CreateFrame("Frame")
    GuildOS.Compat.RegisterEvent(f, "CHAT_MSG_WHISPER")
    f:SetScript("OnEvent", function(_, _, msg, author)
        if GuildOS.Compat.IsSecret(msg, author) then return end  -- chat in lockdown: nothing readable
        local short = author and (author:match("^([^-]+)") or author)
        if short and cdTable()[contactKey(author)] then
            local inbox = GuildOS.db.recruitScanner.inbox
            table.insert(inbox, 1, { name = short, msg = msg, ts = GetServerTime() })
            while #inbox > 200 do table.remove(inbox) end
        end
    end)
end

-- A reply stays in the inbox two weeks: kept forever, the Now tab's "applicants waiting" counted
-- every whisper ever received and never went away (issue #311).
RecruitScanner.INBOX_KEEP_SEC = 14 * 86400

function RecruitScanner:_ExpireInbox()
    local cfg = GuildOS.db and GuildOS.db.recruitScanner
    local inbox = cfg and cfg.inbox
    if type(inbox) ~= "table" then return end
    local cutoff = GetServerTime() - self.INBOX_KEEP_SEC
    for i = #inbox, 1, -1 do
        local e = inbox[i]
        if type(e) ~= "table" or (tonumber(e.ts) or 0) < cutoff then table.remove(inbox, i) end
    end
end

function RecruitScanner:GetInbox()
    self:_ExpireInbox()
    local inbox = (GuildOS.db.recruitScanner and GuildOS.db.recruitScanner.inbox) or {}
    for i = #inbox, 1, -1 do   -- a banned player's reply is not an applicant waiting
        if type(inbox[i]) == "table" and bannedNow(inbox[i].name) then table.remove(inbox, i) end
    end
    return inbox
end

-- Opening the inbox view reads it: only replies newer than this count as waiting (issue #311).
function RecruitScanner:MarkInboxRead()
    local cfg = GuildOS.db and GuildOS.db.recruitScanner
    if cfg then cfg.inboxReadAt = GetServerTime() end
end

-- The inbox view's Clear button (issue #311).
function RecruitScanner:ClearInbox()
    local cfg = GuildOS.db and GuildOS.db.recruitScanner
    if not cfg then return end
    cfg.inbox = {}
    cfg.inboxReadAt = GetServerTime()
end

----------------------------------------------------------------------
-- Whisper-selected confirmation (standard Blizzard popup; avoids an
-- accidental mass-whisper). Registered once at file load — same pattern
-- as UI/CalendarPanel.lua's GUILDOS_CALENDAR_DELETE.
----------------------------------------------------------------------
if not GuildOS.Dialogs["GUILDOS_SCOUT_WHISPER_CONFIRM"] then
    GuildOS.Dialogs["GUILDOS_SCOUT_WHISPER_CONFIRM"] = {
        text = L["Whisper %d players?"],
        button1 = YES, button2 = NO,
        OnAccept = function(dlg, data, data2)
            local names = data or (dlg and dlg.data)
            if names then RecruitScanner:WhisperSelected(names) end
            -- Repaint the panel that asked, so a Forever batch shows "Whisper next" (issue #61).
            local refresh = data2 or (dlg and dlg.data2)
            if type(refresh) == "function" then GuildOS:SafeCall(refresh) end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

----------------------------------------------------------------------
-- UI (embeddable content + a self-contained popup wrapper — mirrors
-- Modules/Bulletin.lua:Show()). BuildInto() builds every scanner widget
-- as a child of whatever container it's given (the popup body, or a
-- Recruitment-tab sub-panel); Show() just supplies the popup chrome.
--
-- Layout (full-width; see docs/superpowers approved mock):
--   row 1  filters bar: min/max level, class cycle, Scan · "N found" (right)
--   ------ separator
--   row 2  view toggle: Results/Inbox tabs · Select all + "N selected" (right)
--   row 3  column header (Results view only) + separator
--   row 4  THE HERO: full-width, full-height scrolling list
--   ------ footer (pinned to the container bottom)
--          template label/hint, full-width template box, Whisper button
----------------------------------------------------------------------
local ROW_HEIGHT = 20

----------------------------------------------------------------------
-- Build all scanner controls (filters, Scan button, Results/Inbox tabs,
-- results list, template box, Whisper button) as children of `container`.
-- Safe to call more than once overall (e.g. popup body + an embedded
-- sub-tab), but a second call on the SAME container is a no-op, guarded
-- by container._scannerBuilt.
----------------------------------------------------------------------
-- The art version of the Scanner (OutlawOS look, the Scanner mockup): a header card; a filter card (Min and
-- Max Level with steppers, Class, a big Scan, and Found / Hidden); Results and Inbox tabs with Select all; the
-- results table (a tick box, class icons, sortable Player / Lvl / Class / Zone) or the inbox (who replied, what,
-- when, and Reply); the Message Template on parchment with the token buttons and its length; and Whisper
-- Selected and Whisper Next. Every action is the classic one's (Scan, the confirm, the Forever click-per-whisper).
function RecruitScanner:BuildArtInto(f)
    local Art = GuildOS.Art
    local UI = GuildOS.UI
    local K = { IVORY = { 0.93, 0.90, 0.83 }, SOFT = { 0.66, 0.63, 0.57 }, CREAM = { 0.98, 0.94, 0.85 },
        HEAD = { 0.98, 0.86, 0.58 }, GOLD = { 0.98, 0.80, 0.42 }, RED = { 0.95, 0.40, 0.35 }, DIM = { 0.50, 0.47, 0.42 },
        INK = { 0.20, 0.13, 0.06 }, INK2 = { 0.32, 0.21, 0.09 } }
    local refresh
    local cfg = GuildOS.db.recruitScanner
    cfg.classes = cfg.classes or {}
    self._selected = self._selected or {}
    self._view = self._view or "results"
    self._sort = self._sort or { col = nil, dir = 1 }
    local root = CreateFrame("Frame", nil, f); root:SetAllPoints()

    local function T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        if col ~= K.INK and col ~= K.INK2 then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9) end
        return fs
    end
    local function abtn(par, label, w, h, face, iconPath, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face or "ld_btn_dark")); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = T(b, size or 15, K.CREAM, size and size >= 18 and "serifBold" or nil, "CENTER")
        if iconPath then
            local ih = math.min(32, h - 14)
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(iconPath); b.icon:SetSize(ih, ih)
            b.label:SetPoint("CENTER", (ih + 10) / 2, 0); b.icon:SetPoint("RIGHT", b.label, "LEFT", -12, 0)
        else b.label:SetPoint("CENTER") end
        b.label:SetText(label or "")
        function b:SetFace(f2) self.face:SetTexture(Art.Tex(f2)) end
        b:SetScript("OnDisable", function(self) self.label:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3]); self.face:SetAlpha(0.45); if self.icon then self.icon:SetDesaturated(true) end end)
        b:SetScript("OnEnable", function(self) self.label:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]); self.face:SetAlpha(1); if self.icon then self.icon:SetDesaturated(false) end end)
        return b
    end
    local function well(box, a)
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.02, 0.018, 0.015, a or 0.85); bg:SetAllPoints()
        local function edge(p1, p2, w, h)
            local e = box:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.85, 0.66, 0.30, 0.45); e:SetPoint(p1); e:SetPoint(p2)
            if w then e:SetWidth(w) else e:SetHeight(h) end
        end
        edge("TOPLEFT", "TOPRIGHT", nil, 1); edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1); edge("TOPLEFT", "BOTTOMLEFT", 1); edge("TOPRIGHT", "BOTTOMRIGHT", 1)
    end
    local function tickBox(par)
        local cb = CreateFrame("CheckButton", nil, par); cb:SetSize(22, 22)
        cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up"); cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD"); cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
        return cb
    end
    local function classIcon(tex, classFile)
        local tc = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
        if tc then tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"); tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4]); tex:Show()
        else tex:Hide() end
    end

    ------------------------------------------------------------ header
    local head = Art.Ornate(root, 22)
    head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(70)
    local hIc = head:CreateTexture(nil, "ARTWORK"); hIc:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03"); hIc:SetSize(50, 50)
    hIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); hIc:SetPoint("LEFT", 14, 0)
    local hT = T(head, 22, K.HEAD, "serifBold"); hT:SetPoint("TOPLEFT", 78, -12); hT:SetText(L["SCANNER"])
    local hS = T(head, 15, K.IVORY, "italic"); hS:SetPoint("TOPLEFT", hT, "BOTTOMLEFT", 0, -6)
    hS:SetText(L["Find players with no guild and send them a recruiting message."])

    if not GuildOS:CanRecruit() then
        local n = T(root, 16, K.SOFT); n:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 16, -20)
        n:SetText(L["The Scanner is for officers and recruiters."])
        return function() end
    end

    ------------------------------------------------------------ filters
    local fc = Art.Ornate(root, 22)
    fc:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8); fc:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -8); fc:SetHeight(76)
    local cap = GuildOS.Client.maxLevel
    local function levelBox(label, x, get, set)
        local lb = T(fc, 18, K.IVORY); lb:SetPoint("LEFT", fc, "LEFT", x, 0); lb:SetText(label)
        local e = CreateFrame("EditBox", nil, fc); e:SetSize(52, 36); e:SetPoint("LEFT", lb, "RIGHT", 14, 0)
        e:SetAutoFocus(false); e:SetNumeric(true); e:SetMaxLetters(2); e:SetJustifyH("CENTER")
        GuildOS:ApplyFont(e, 17); e:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]); well(e)
        local function commit(v) set(math.max(0, math.min(cap, tonumber(v) or 0))); e:SetText(tostring(get())) end
        e:SetScript("OnEnterPressed", function(self) commit(self:GetText()); self:ClearFocus() end)
        e:SetScript("OnEditFocusLost", function(self) commit(self:GetText()) end)
        e:SetScript("OnEscapePressed", function(self) self:SetText(tostring(get())); self:ClearFocus() end)
        local function step(tex, dy, delta)
            local b = CreateFrame("Button", nil, fc); b:SetSize(22, 16); b:SetPoint("LEFT", e, "RIGHT", 4, dy)
            b:SetNormalTexture(tex .. "-Up"); b:SetPushedTexture(tex .. "-Down"); b:SetHighlightTexture(tex .. "-Highlight", "ADD")
            b:SetScript("OnClick", function() commit((get() or 0) + delta) end)
            return b
        end
        local up = step("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton", 9, 1)
        step("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton", -9, -1)
        e:SetText(tostring(get()))
        return e, up
    end
    local minBox, minUp = levelBox(L["Min Level"], 20, function() return cfg.minLevel or 0 end, function(v) cfg.minLevel = v end)
    local maxLbl
    local maxBox = levelBox(L["Max Level"], 230, function() return math.min(cfg.maxLevel or cap, cap) end, function(v) cfg.maxLevel = v end)
    local clL = T(fc, 18, K.IVORY); clL:SetPoint("LEFT", fc, "LEFT", 450, 0); clL:SetText(L["Class:"])
    local classB = abtn(fc, "", 170, 38); classB:SetPoint("LEFT", clL, "RIGHT", 12, 0)
    classB.label:ClearAllPoints(); classB.label:SetPoint("LEFT", 14, 0)
    local clArrow = T(classB, 13, K.CREAM, nil, "RIGHT"); clArrow:SetPoint("RIGHT", -12, 0); clArrow:SetText("v")
    local function paintClass()
        local cur = next(cfg.classes)
        classB.label:SetText(cur and (LOCALIZED_CLASS_NAMES_MALE[cur] or cur) or L["Any"])
    end
    -- A real dropdown: Any plus every class, in the shared list. The list belongs to a hidden
    -- dropdown sitting on the button, so the ornate face stays as it is.
    local classDD = GuildOS.UI:CreateDropdown(fc, 170, 38)
    classDD:SetAllPoints(classB); classDD:SetAlpha(0); classDD:EnableMouse(false)
    classDD.listWidth = 190
    local classOpts = { { value = "", text = L["Any"] } }
    for _, c in ipairs((GuildOS.Recruitment and GuildOS.Recruitment.CLASSES) or {}) do
        classOpts[#classOpts + 1] = { value = c, text = LOCALIZED_CLASS_NAMES_MALE[c] or c }
    end
    classDD:SetOptions(classOpts)
    classDD.onSelect = function(self, v)
        cfg.classes = (v and v ~= "") and { [v] = true } or {}
        paintClass()
    end
    classB:SetScript("OnClick", function()
        classDD:SetValue(next(cfg.classes) or "")
        if classDD:IsShown() and GuildOS.UI:DropdownOpenFor() == classDD then classDD:Close() else classDD:Open() end
    end)
    classB:HookScript("OnHide", function() classDD:Close() end)
    classB:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Class"], 1, 0.82, 0.2); GameTooltip:AddLine(L["Pick a class. The scan keeps only that class, or everyone on Any."], 1, 1, 1, true); GameTooltip:Show() end)
    classB:SetScript("OnLeave", function() GameTooltip:Hide() end)
    paintClass()
    local scanB = abtn(fc, L["Scan"], 220, 52, "ld_btn_gold", "Interface\\Icons\\INV_Misc_Spyglass_03", 20)
    scanB:SetPoint("LEFT", classB, "RIGHT", 28, 0)
    local found = T(fc, 18, K.CREAM); found:SetPoint("TOPLEFT", scanB, "TOPRIGHT", 40, 0)
    local hidden = T(fc, 18, K.CREAM); hidden:SetPoint("TOPLEFT", found, "BOTTOMLEFT", 0, -8)
    local hidTip = CreateFrame("Frame", nil, fc); hidTip:SetPoint("TOPLEFT", found, "TOPLEFT"); hidTip:SetSize(200, 50)
    hidTip:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Hidden"], 1, 0.82, 0.2); GameTooltip:AddLine(L["Left out of the results: players in a guild, on the Ban List, who left the Outlaws, or whispered in the last 7 days."], 1, 1, 1, true); GameTooltip:Show() end)
    hidTip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    scanB:SetScript("OnClick", function()
        minBox:ClearFocus(); maxBox:ClearFocus()
        RecruitScanner:Scan(function() RecruitScanner._selected = {}; GuildOS:SafeCall(refresh) end)
        GuildOS:SafeCall(refresh)
    end)

    ------------------------------------------------------------ bottom: template + whisper
    local bot = CreateFrame("Frame", nil, root); bot:SetHeight(210)
    bot:SetPoint("BOTTOMLEFT", 0, 0); bot:SetPoint("BOTTOMRIGHT", 0, 0)
    local tp = Art.Ornate(bot, 22)
    local tpBg = tp:CreateTexture(nil, "BACKGROUND", nil, 1); tpBg:SetTexture(Art.Tex("parchment_clean")); tpBg:SetPoint("TOPLEFT", 5, -5); tpBg:SetPoint("BOTTOMRIGHT", -5, 5)
    local tpIc = tp:CreateTexture(nil, "ARTWORK"); tpIc:SetTexture("Interface\\Icons\\INV_Feather_05"); tpIc:SetSize(70, 70); tpIc:SetTexCoord(0.08, 0.92, 0.08, 0.92); tpIc:SetPoint("LEFT", 20, 6)
    local tpT = T(tp, 20, K.INK, "serifBold"); tpT:SetPoint("TOPLEFT", 112, -16); tpT:SetText(L["MESSAGE TEMPLATE"])
    local tpCount = T(tp, 15, K.INK2, "serifBold", "RIGHT"); tpCount:SetPoint("TOPRIGHT", -22, -18)
    local tbox = CreateFrame("Frame", nil, tp); tbox:SetPoint("TOPLEFT", 110, -46); tbox:SetPoint("BOTTOMRIGHT", -20, 54)
    local tbg = tbox:CreateTexture(nil, "BACKGROUND"); tbg:SetAllPoints(); tbg:SetColorTexture(0.35, 0.24, 0.10, 0.10)
    local tmpl = CreateFrame("EditBox", nil, tbox); tmpl:SetPoint("TOPLEFT", 6, -4); tmpl:SetPoint("BOTTOMRIGHT", -6, 4)
    tmpl:SetMultiLine(true); tmpl:SetAutoFocus(false); tmpl:SetMaxLetters(255)
    GuildOS:ApplyFont(tmpl, 15); tmpl:SetTextColor(K.INK[1], K.INK[2], K.INK[3]); if tmpl.SetSpacing then tmpl:SetSpacing(3) end
    tmpl:SetText(cfg.template or "")
    tbox:EnableMouse(true); tbox:SetScript("OnMouseDown", function() tmpl:SetFocus() end)
    local function commitT() cfg.template = (tmpl:GetText() or ""):gsub("[\r\n]+", " ") ; tmpl:ClearFocus() end
    tmpl:SetScript("OnEnterPressed", commitT)
    tmpl:SetScript("OnEditFocusLost", function() cfg.template = (tmpl:GetText() or ""):gsub("[\r\n]+", " ") end)
    tmpl:SetScript("OnEscapePressed", function(self) self:SetText(cfg.template or ""); self:ClearFocus() end)
    local function paintCount()
        local sample = RecruitScanner._sampleCand or { name = L["Player"], class = "WARRIOR", level = 12 }
        local n = #RecruitScanner:_ExpandTemplate(tmpl:GetText() or "", sample)
        tpCount:SetText(n .. "/255")
        if n > 255 then tpCount:SetTextColor(0.75, 0.12, 0.08) else tpCount:SetTextColor(K.INK2[1], K.INK2[2], K.INK2[3]) end
    end
    tmpl:HookScript("OnTextChanged", paintCount)
    local cTip = CreateFrame("Frame", nil, tp); cTip:SetAllPoints(tpCount)
    cTip:SetScript("OnEnter", function(self)
        local sample = RecruitScanner._sampleCand or { name = L["Player"], class = "WARRIOR", level = 12 }
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["As it goes out"], 1, 0.82, 0.2)
        GameTooltip:AddLine(RecruitScanner:_ExpandTemplate(tmpl:GetText() or "", sample), 1, 1, 1, true)
        GameTooltip:AddLine(L["Whispers stop at 255 characters, names filled in."], 0.8, 0.8, 0.8, true); GameTooltip:Show()
    end)
    cTip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local prev
    for _, tok in ipairs({ "[player]", "[class]", "[level]" }) do
        local b = abtn(tp, tok, 100, 36)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 10, 0) else b:SetPoint("BOTTOMLEFT", 110, 12) end
        b:SetScript("OnClick", function() tmpl:SetFocus(); tmpl:Insert(tok) end)
        prev = b
    end
    local wc = Art.Ornate(bot, 22)
    local wSel = abtn(wc, "", 340, 56, "ld_btn_gold", "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up", 20)
    local wNext = abtn(wc, L["Whisper Next"], 340, 46, "ld_btn_dark", "Interface\\Buttons\\UI-RefreshButton", 18)
    local wNote = T(wc, 14, K.GOLD, "italic", "CENTER"); wNote:SetText(L["Whispered players are skipped for 7 days."])
    wSel:SetPoint("TOP", 0, -18); wNext:SetPoint("TOP", wSel, "BOTTOM", 0, -12); wNote:SetPoint("TOP", wNext, "BOTTOM", 0, -12)
    wNext:SetScript("OnClick", function()
        if RecruitScanner:PendingWhispers() > 0 then RecruitScanner:WhisperNext() end
        GuildOS:SafeCall(refresh)
    end)
    wNext:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Whisper Next"], 1, 0.82, 0.2); GameTooltip:AddLine(L["WoW: Forever sends one addon whisper per click, so the rest of a batch goes out here, one each click."], 1, 1, 1, true); GameTooltip:Show() end)
    wNext:SetScript("OnLeave", function() GameTooltip:Hide() end)
    wNext:SetMotionScriptsWhileDisabled(true)

    ------------------------------------------------------------ tabs + table
    local tabs = CreateFrame("Frame", nil, root); tabs:SetHeight(46)
    tabs:SetPoint("TOPLEFT", fc, "BOTTOMLEFT", 0, -6); tabs:SetPoint("TOPRIGHT", fc, "BOTTOMRIGHT", 0, -6)
    local resB = abtn(tabs, "", 160, 42, nil, nil, 18); resB:SetPoint("LEFT", 12, 0)
    local inbB = abtn(tabs, "", 160, 42, nil, nil, 18); inbB:SetPoint("LEFT", resB, "RIGHT", 12, 0)
    local clearB = abtn(tabs, L["Clear"], 90, 32); clearB:SetPoint("LEFT", inbB, "RIGHT", 14, 0)
    local selCount = T(tabs, 16, K.GOLD, nil, "RIGHT"); selCount:SetPoint("RIGHT", -14, 0)
    local allCb = tickBox(tabs)
    local allL = T(tabs, 16, K.IVORY); allL:SetText(L["Select all"])
    allL:SetPoint("RIGHT", selCount, "LEFT", -22, 0); allCb:SetPoint("RIGHT", allL, "LEFT", -6, 0)
    resB:SetScript("OnClick", function() RecruitScanner._view = "results"; GuildOS:SafeCall(refresh) end)
    inbB:SetScript("OnClick", function() RecruitScanner._view = "inbox"; GuildOS:SafeCall(refresh) end)
    clearB:SetScript("OnClick", function() RecruitScanner:ClearInbox(); GuildOS:SafeCall(refresh) end)

    local tc = Art.Ornate(root, 22)
    tc:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4); tc:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", 0, -4)
    tc:SetPoint("BOTTOM", bot, "TOP", 0, 8)
    local hdr = CreateFrame("Frame", nil, tc); hdr:SetHeight(34); hdr:SetPoint("TOPLEFT", 12, -8); hdr:SetPoint("TOPRIGHT", -26, -8)
    local hbg = hdr:CreateTexture(nil, "BACKGROUND"); hbg:SetAllPoints(); hbg:SetColorTexture(0, 0, 0, 0.35)
    local hcb = tickBox(hdr); hcb:SetPoint("LEFT", 18, 0)
    local COLS = { { "name", L["Player"], 0.05 }, { "level", L["Lvl"], 0.38 }, { "class", L["Class"], 0.47 }, { "zone", L["Zone"], 0.67 } }
    local hBtns = {}
    for i, c in ipairs(COLS) do
        local b = CreateFrame("Button", nil, hdr); b:SetHeight(30)
        b.t = T(b, 17, K.HEAD, "serifBold"); b.t:SetPoint("LEFT")
        b:SetScript("OnClick", function()
            local s = RecruitScanner._sort
            if s.col == c[1] then s.dir = -s.dir else s.col, s.dir = c[1], 1 end
            GuildOS:SafeCall(refresh)
        end)
        hBtns[i] = b
    end
    local ihdr = {}
    for i, s in ipairs({ { L["Player"], 0.05 }, { L["Reply"], 0.27 }, { L["When"], 0.84 } }) do ihdr[i] = T(hdr, 17, K.HEAD, "serifBold"); ihdr[i].x = s[2]; ihdr[i]:SetText(s[1]) end
    local sf = CreateFrame("ScrollFrame", nil, tc); sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2); sf:SetPoint("BOTTOMRIGHT", -26, 10)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(100, 10); sf:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, tc); bar:SetWidth(8); bar:SetPoint("TOPRIGHT", -12, -44); bar:SetPoint("BOTTOMRIGHT", -12, 12)
    bar:SetOrientation("VERTICAL"); bar:SetMinMaxValues(0, 0); bar:SetValue(0)
    do local b2 = bar:CreateTexture(nil, "BACKGROUND"); b2:SetAllPoints(); b2:SetColorTexture(0, 0, 0, 0.4)
       local th = bar:CreateTexture(nil, "ARTWORK"); th:SetColorTexture(0.85, 0.66, 0.30, 0.7); th:SetSize(8, 40); bar:SetThumbTexture(th) end
    bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    local function setScroll(v)
        local max = math.max(0, child:GetHeight() - sf:GetHeight())
        v = math.min(max, math.max(0, v or 0)); bar:SetMinMaxValues(0, max); bar:SetValue(v); sf:SetVerticalScroll(v); bar:SetShown(max > 0)
    end
    sf:EnableMouseWheel(true); sf:SetScript("OnMouseWheel", function(self, d) setScroll(self:GetVerticalScroll() - d * 108) end)
    local empty = T(child, 16, K.SOFT); empty:SetPoint("TOPLEFT", 16, -14); empty:SetWordWrap(true)
    local ROW = 36
    local rows, irows = {}, {}
    local function getRow(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, child); r:SetHeight(ROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        local rh = r:CreateTexture(nil, "HIGHLIGHT"); rh:SetAllPoints(); rh:SetColorTexture(1, 0.95, 0.8, 0.05)
        r.cb = tickBox(r); r.cb:SetPoint("LEFT", 18, 0)
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(22, 22)
        r.name = T(r, 17, K.IVORY); r.lvl = T(r, 17, K.IVORY)
        r.cic = r:CreateTexture(nil, "ARTWORK"); r.cic:SetSize(22, 22)
        r.cls = T(r, 17, K.IVORY); r.zone = T(r, 17, K.IVORY)
        local function toggle()
            local key = r.key; if not key then return end
            if RecruitScanner._selected[key] then RecruitScanner._selected[key] = nil else RecruitScanner._selected[key] = true end
            GuildOS:SafeCall(refresh)
        end
        r.cb:SetScript("OnClick", toggle); r:SetScript("OnClick", toggle)
        rows[i] = r
        return r
    end
    local function getIRow(i)
        local r = irows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, child); r:SetHeight(ROW + 8)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.name = T(r, 16, K.GOLD); r.msg = T(r, 15, K.IVORY); r.msg:SetWordWrap(true); r.msg:SetHeight(ROW)
        r.ts = T(r, 14, K.SOFT)
        r.reply = abtn(r, L["Reply"], 80, 28)
        r.reply:SetScript("OnClick", function() if r.who and ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. r.who .. " ") end end)
        irows[i] = r
        return r
    end
    allCb:SetScript("OnClick", function(self)
        local on = self:GetChecked()
        for _, c in ipairs(RecruitScanner:GetResults()) do
            local k = RecruitScanner:Addr(c)
            RecruitScanner._selected[k] = on and true or nil
        end
        GuildOS:SafeCall(refresh)
    end)
    hcb:SetScript("OnClick", function(self) allCb:SetChecked(self:GetChecked()); allCb:GetScript("OnClick")(allCb) end)

    wSel:SetScript("OnClick", function()
        local names, listed = {}, {}
        for _, cand in ipairs(RecruitScanner:GetResults()) do
            local key = RecruitScanner:Addr(cand)
            if RecruitScanner._selected[key] then names[#names + 1] = key; listed[key] = true end
        end
        for name in pairs(RecruitScanner._selected) do if not listed[name] then names[#names + 1] = name end end
        if #names == 0 then return end
        local batch = math.min(#names, cfg.batchMax or 10)
        local dlg = GuildOS:ShowDialog("GUILDOS_SCOUT_WHISPER_CONFIRM", batch, nil, names)
        if dlg then
            dlg.data, dlg.data2 = names, refresh
            if #names > batch and dlg.text then
                dlg.text:SetText(string.format(L["Whisper %d of the %d selected players? The other %d stay selected for the next batch."], batch, #names, #names - batch))
            end
        end
    end)

    local function sorted(list)
        local copy = {}
        for i, c in ipairs(list) do copy[i] = c end
        local key, dir = RecruitScanner._sort.col, RecruitScanner._sort.dir or 1
        if not key then return copy end
        local function val(c)
            if key == "level" then return c.level or 0 end
            if key == "class" then return (LOCALIZED_CLASS_NAMES_MALE[c.class] or c.class or ""):lower() end
            if key == "zone" then return (c.zone or ""):lower() end
            return (c.name or ""):lower()
        end
        table.sort(copy, function(a, b)
            local va, vb = val(a), val(b)
            if va ~= vb then if dir > 0 then return va < vb else return va > vb end end
            return (a.name or "") < (b.name or "")
        end)
        return copy
    end

    local function layout()
        local W = root:GetWidth() or 0
        if W < 600 then return end
        local wcW = math.floor(W * 0.27)
        tp:ClearAllPoints(); tp:SetPoint("TOPLEFT", bot, "TOPLEFT"); tp:SetPoint("BOTTOMRIGHT", bot, "BOTTOMRIGHT", -(wcW + 8), 0)
        wc:ClearAllPoints(); wc:SetPoint("TOPRIGHT", bot, "TOPRIGHT"); wc:SetPoint("BOTTOMRIGHT", bot, "BOTTOMRIGHT"); wc:SetWidth(wcW)
        wSel:SetWidth(wcW - 36); wNext:SetWidth(wcW - 36)
    end

    refresh = function()
        if not root:IsVisible() and not f:IsShown() then return end
        layout()
        local busy = RecruitScanner._scanBusy
        scanB:SetEnabled(not busy); scanB.label:SetText(busy and L["Scanning..."] or L["Scan"])
        local results = sorted(RecruitScanner:GetResults())
        RecruitScanner._sampleCand = results[1]
        found:SetText(string.format(L["Found: %d"], #results))
        hidden:SetText(string.format(L["Hidden: %d"], RecruitScanner._hiddenCount or 0))
        local inbox = RecruitScanner:GetInbox()
        local isRes = RecruitScanner._view ~= "inbox"
        resB.label:SetText(string.format(L["Results (%d)"], #results)); resB:SetFace(isRes and "ld_btn_gold" or "ld_btn_dark")
        inbB.label:SetText(string.format(L["Inbox (%d)"], #inbox)); inbB:SetFace(isRes and "ld_btn_dark" or "ld_btn_gold")
        clearB:SetShown(not isRes and #inbox > 0)
        if not isRes and root:IsVisible() then RecruitScanner:MarkInboxRead() end
        local nSel = 0
        for _ in pairs(RecruitScanner._selected) do nSel = nSel + 1 end
        selCount:SetText(string.format(L["%d selected"], nSel))
        allCb:SetShown(isRes); allL:SetShown(isRes); selCount:SetShown(isRes); hcb:SetShown(isRes)
        local pend = RecruitScanner:PendingWhispers()
        wSel.label:SetText(string.format(L["Whisper Selected (%d)"], nSel)); wSel:SetEnabled(nSel > 0 and pend == 0)
        wNext.label:SetText(pend > 0 and string.format(L["Whisper Next (%d)"], pend) or L["Whisper Next"]); wNext:SetEnabled(pend > 0)
        paintCount()

        child:SetWidth(math.max(300, sf:GetWidth() or 300))
        local w = child:GetWidth()
        for i, c in ipairs(COLS) do
            local b = hBtns[i]
            b:ClearAllPoints(); b:SetPoint("LEFT", hdr, "LEFT", c[3] * w + (i == 1 and 38 or 0), 0)
            local on = RecruitScanner._sort.col == c[1]
            b.t:SetText(c[2] .. (on and (RecruitScanner._sort.dir > 0 and "  ^" or "  v") or "  -")); b:SetWidth((b.t:GetStringWidth() or 50) + 4)
            b:SetShown(isRes)
        end
        for i, fs in ipairs(ihdr) do fs:ClearAllPoints(); fs:SetPoint("LEFT", hdr, "LEFT", fs.x * w + (i == 1 and 10 or 0), 0); fs:SetShown(not isRes) end

        local n = 0
        if isRes then
            local all = #results > 0
            for i, c in ipairs(results) do
                local r = getRow(i); n = i
                local key = RecruitScanner:Addr(c)
                r.key = key
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW); r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
                r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0)
                local on = RecruitScanner._selected[key] and true or false
                if not on then all = false end
                r.cb:SetChecked(on)
                classIcon(r.ic, c.class); r.ic:ClearAllPoints(); r.ic:SetPoint("LEFT", r, "LEFT", COLS[1][3] * w + 38, 0)
                r.name:ClearAllPoints(); r.name:SetPoint("LEFT", r.ic, "RIGHT", 12, 0); r.name:SetWidth((COLS[2][3] - COLS[1][3]) * w - 80); r.name:SetText(c.name or "?")
                r.lvl:ClearAllPoints(); r.lvl:SetPoint("LEFT", r, "LEFT", COLS[2][3] * w, 0); r.lvl:SetText(tostring(c.level or "?"))
                classIcon(r.cic, c.class); r.cic:ClearAllPoints(); r.cic:SetPoint("LEFT", r, "LEFT", COLS[3][3] * w, 0)
                r.cls:ClearAllPoints(); r.cls:SetPoint("LEFT", r.cic, "RIGHT", 10, 0); r.cls:SetWidth((COLS[4][3] - COLS[3][3]) * w - 40)
                r.cls:SetText(LOCALIZED_CLASS_NAMES_MALE[c.class] or c.class or "")
                local cc = RAID_CLASS_COLORS and c.class and RAID_CLASS_COLORS[c.class]
                if cc then r.cls:SetTextColor(cc.r, cc.g, cc.b) else r.cls:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]) end
                r.zone:ClearAllPoints(); r.zone:SetPoint("LEFT", r, "LEFT", COLS[4][3] * w, 0); r.zone:SetWidth((1 - COLS[4][3]) * w - 10); r.zone:SetText(c.zone or "")
                r:Show()
            end
            for i = #results + 1, #rows do rows[i]:Hide(); rows[i].key = nil end
            for _, r in ipairs(irows) do r:Hide() end
            allCb:SetChecked(all); hcb:SetChecked(all)
            empty:SetShown(#results == 0); empty:SetWidth(w - 30)
            empty:SetText(busy and L["Scanning..."] or L["No candidates yet. Set a level range and click Scan. The game returns about 50 players per scan, so a narrower range finds more."])
            child:SetHeight(math.max(10, #results * ROW + 4))
        else
            local now = GetServerTime()
            for i, e in ipairs(inbox) do
                local r = getIRow(i); n = i
                r.who = e.name
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW + 8)); r:SetPoint("TOPRIGHT", 0, -(i - 1) * (ROW + 8))
                r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0)
                r.name:ClearAllPoints(); r.name:SetPoint("LEFT", r, "LEFT", 0.05 * w + 10, 0); r.name:SetWidth(0.22 * w - 14); r.name:SetText(e.name or "?")
                r.msg:ClearAllPoints(); r.msg:SetPoint("LEFT", r, "LEFT", 0.27 * w, 0); r.msg:SetWidth(0.55 * w); r.msg:SetText(e.msg or "")
                local a = math.max(0, now - (e.ts or now))
                r.ts:ClearAllPoints(); r.ts:SetPoint("LEFT", r, "LEFT", 0.84 * w, 0)
                r.ts:SetText(a < 3600 and (math.max(1, math.floor(a / 60)) .. "m ago") or a < 172800 and (math.floor(a / 3600) .. "h ago") or (math.floor(a / 86400) .. "d ago"))
                r.reply:ClearAllPoints(); r.reply:SetPoint("RIGHT", r, "RIGHT", -6, 0)
                r:Show()
            end
            for i = #inbox + 1, #irows do irows[i]:Hide() end
            for _, r in ipairs(rows) do r:Hide() end
            empty:SetShown(#inbox == 0); empty:SetWidth(w - 30)
            empty:SetText(L["No replies yet. When someone you whispered writes back, it shows here for two weeks."])
            child:SetHeight(math.max(10, #inbox * (ROW + 8) + 4))
        end
        setScroll(sf:GetVerticalScroll())
    end
    root:SetScript("OnSizeChanged", function() if root:IsVisible() then GuildOS:SafeCall(refresh) end end)
    root:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    return refresh
end

function RecruitScanner:BuildInto(container)
    if not container then return end
    if container._scannerBuilt then return container._scannerRefresh end
    container._scannerBuilt = true
    -- The Outlaw look (the Scanner mockup); the classic layout below is the fallback.
    if GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and GuildOS.Art.Ornate and GuildOS.Art.SetSerif then
        local ok, res = pcall(self.BuildArtInto, self, container)
        if ok and res then container._scannerRefresh = res; return res end
        if not ok then GuildOS:Print("OutlawOS Scanner (art): " .. tostring(res)) end
        -- A half-built art page is hidden under the classic one.
        for _, ch in ipairs({ container:GetChildren() }) do ch:Hide() end
    end

    local UI = GuildOS.UI
    local C = GuildOS.Colors
    -- UI.GAP (#371), read the way Layout.lua reads UI.SCROLL_GUTTER: a stubbed UI in the tools
    -- answers something else for it.
    local GAP = type(UI.GAP) == "number" and UI.GAP or 8
    local f = container
    -- Forward-declared: the button handlers below close over this LOCAL
    -- (not a shared self.uiRefresh) so each container's controls always
    -- repaint that same container — never a different popup/embed built
    -- later, which would otherwise steal a single shared refresh slot.
    local refresh

    -- Officer gate is checked once at build time (mirrors Bulletin.lua's
    -- officer-only post box): non-officers get a static notice and no
    -- controls are ever created for them.
    f.isOfficer = GuildOS:CanRecruit()   -- EKO patch: Recruiters (Herald) scan and whisper too
    if not f.isOfficer then
        local notice = UI:CreateText(f, L["Officers only."], 12, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        notice:SetPoint("TOPLEFT", 0, -GAP)
    else
        self._selected = self._selected or {}
        self._view = self._view or "results"
        local cfg = GuildOS.db.recruitScanner
        cfg.classes = cfg.classes or {}

        ------------------------------------------------------------
        -- Every row starts flush with the container's left edge (the Recruitment sub-tab bar's), the
        -- first UI.GAP under its top, and stops UI.GAP short of its right (#371): they sat 12px in.
        ------------------------------------------------------------
        local ROW1_Y = -GAP
        local BTN_H = 24

        ------------------------------------------------------------
        -- Row 1: filters bar. Min level / Max level / Class / Scan, and the count the scan found right
        -- after it. The level fields are the shared field (#371): they had the gold Blizzard border.
        ------------------------------------------------------------
        local minLbl = UI:CreateText(f, L["Min level"], 11, C.text.r, C.text.g, C.text.b)
        minLbl:SetPoint("LEFT", f, "TOPLEFT", 0, ROW1_Y - BTN_H / 2)
        local minBox = UI:CreateInput(f, 36, 22, { numeric = true, max = 2 })
        minBox:SetPoint("LEFT", minLbl, "RIGHT", 6, 0)
        minBox:SetText(tostring(cfg.minLevel or 0))
        local function commitMin(s)
            cfg.minLevel = math.max(0, math.min(GuildOS.Client.maxLevel, tonumber(s:GetText()) or 0))
            s:SetText(tostring(cfg.minLevel))
            s:ClearFocus()
        end
        minBox:SetScript("OnEnterPressed", commitMin)
        minBox:HookScript("OnEditFocusLost", commitMin)

        local maxLbl = UI:CreateText(f, L["Max level"], 11, C.text.r, C.text.g, C.text.b)
        maxLbl:SetPoint("LEFT", minBox, "RIGHT", 14, 0)
        local maxBox = UI:CreateInput(f, 36, 22, { numeric = true, max = 2 })
        maxBox:SetPoint("LEFT", maxLbl, "RIGHT", 6, 0)
        local cap = GuildOS.Client.maxLevel
        maxBox:SetText(tostring(math.min(cfg.maxLevel or cap, cap)))
        local function commitMax(s)
            cfg.maxLevel = math.max(0, math.min(cap, tonumber(s:GetText()) or cap))
            s:SetText(tostring(cfg.maxLevel))
            s:ClearFocus()
        end
        maxBox:SetScript("OnEnterPressed", commitMax)
        maxBox:HookScript("OnEditFocusLost", commitMax)

        -- Class dropdown: Any plus every class, from the order already defined for
        -- the recruitment beacon instead of duplicating the list here.
        local classLbl = UI:CreateText(f, L["Class:"], 11, C.text.r, C.text.g, C.text.b)
        classLbl:SetPoint("LEFT", maxBox, "RIGHT", 14, 0)
        local classBtn = UI:CreateDropdown(f, 132, BTN_H)
        classBtn:SetPoint("LEFT", classLbl, "RIGHT", 6, 0)
        classBtn.listWidth = 160
        local classOpts = { { value = "", text = L["Any"] } }
        for _, cls in ipairs((GuildOS.Recruitment and GuildOS.Recruitment.CLASSES) or {}) do
            classOpts[#classOpts + 1] = { value = cls, text = LOCALIZED_CLASS_NAMES_MALE[cls] or cls }
        end
        classBtn:SetOptions(classOpts)
        classBtn:SetValue(next(cfg.classes) or "")
        classBtn.onSelect = function(self, v)
            cfg.classes = (v and v ~= "") and { [v] = true } or {}
        end
        f.classBtn = classBtn

        local scanBtn = UI:CreateButton(f, L["Scan"], 90, BTN_H)
        scanBtn:SetPoint("LEFT", classBtn, "RIGHT", 14, 0)
        scanBtn:SetScript("OnClick", function()
            RecruitScanner:Scan(function()
                self._selected = {}
                GuildOS:SafeCall(refresh)
            end)
            GuildOS:SafeCall(refresh) -- immediate busy-state repaint
        end)
        f.scanBtn = scanBtn

        local foundText = UI:CreateText(f, string.format(L["%d found"], 0), 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        foundText:SetPoint("LEFT", scanBtn, "RIGHT", 12, 0)
        f.foundText = foundText

        ------------------------------------------------------------
        -- Separator under the filters bar.
        ------------------------------------------------------------
        local SEP1_Y = ROW1_Y - BTN_H - GAP
        local sep1 = UI:CreateSeparator(f)
        sep1:SetPoint("TOPLEFT", 0, SEP1_Y)
        sep1:SetPoint("TOPRIGHT", -GAP, SEP1_Y)

        ------------------------------------------------------------
        -- Row 2: view toggle. Results / Inbox tabs (left) and a
        -- Select-all checkbox + "N selected" count (right).
        ------------------------------------------------------------
        local TAB_Y, TAB_H = SEP1_Y - GAP, 28
        local resultsTab = UI:CreateTab(f, L["Results"], 90)
        resultsTab:SetPoint("TOPLEFT", 0, TAB_Y)
        resultsTab:SetScript("OnClick", function()
            self._view = "results"
            GuildOS:SafeCall(refresh)
        end)
        local inboxTab = UI:CreateTab(f, L["Inbox"], 90)
        inboxTab:SetPoint("LEFT", resultsTab, "RIGHT", 4, 0)
        inboxTab:SetScript("OnClick", function()
            self._view = "inbox"
            GuildOS:SafeCall(refresh)
        end)
        f.tabs = { results = resultsTab, inbox = inboxTab }

        -- Inbox view only: empties it, so old replies stop reading as applicants (issue #311).
        local clearBtn = UI:CreateButton(f, L["Clear"], 70, 20)
        clearBtn:SetPoint("LEFT", inboxTab, "RIGHT", 12, 0)
        clearBtn:SetScript("OnClick", function()
            RecruitScanner:ClearInbox()
            GuildOS:SafeCall(refresh)
        end)
        f.clearBtn = clearBtn

        local selectedText = UI:CreateText(f, string.format(L["%d selected"], 0), 11,
            C.textSoft.r, C.textSoft.g, C.textSoft.b)
        selectedText:SetPoint("RIGHT", f, "TOPRIGHT", -GAP, TAB_Y - TAB_H / 2)
        f.selectedText = selectedText

        local selectAllCb = UI:CreateCheckbox(f, L["Select all"], 16)
        -- CreateCheckbox pads its frame out to size+200 (room for long
        -- labels elsewhere in the app); shrink it to its visible content
        -- so it can be anchored snugly against selectedText instead of
        -- floating 200px past the label, per the ScrollFrame-gotcha-style
        -- lesson of not trusting a helper's default frame bounds.
        selectAllCb:SetWidth(16 + 6 + (selectAllCb.label:GetStringWidth() or 50) + 4)
        selectAllCb:SetPoint("RIGHT", selectedText, "LEFT", -14, 0)
        selectAllCb.checkbox.onChanged = function(_, checked)
            local results = RecruitScanner:GetResults()
            for _, cand in ipairs(results) do
                local who = RecruitScanner:Addr(cand)
                if checked then self._selected[who] = true else self._selected[who] = nil end
            end
            GuildOS:SafeCall(refresh)
        end
        f.selectAllCb = selectAllCb

        ------------------------------------------------------------
        -- Row 3: column header (Results view only). The shared header (#371): no band, its 1px rule
        -- under it, the column labels the table's. Its x offsets are the rows' below, the scroll
        -- child being flush with the holder, so headers line up with the data.
        ------------------------------------------------------------
        -- The tabs can be taller than TAB_H (the Outlaw art draws them bigger): the header goes under them.
        local HEADER_Y = TAB_Y - math.max(TAB_H, math.ceil(resultsTab:GetHeight() or TAB_H)) - 6
        local colHeader = UI:CreateTableHeader(f)
        colHeader:SetPoint("TOPLEFT", 0, HEADER_Y)
        colHeader:SetPoint("TOPRIGHT", -GAP, HEADER_Y)
        -- EKO patch: click a column to sort by it; click again to reverse. The arrow says which way.
        self._sort = self._sort or { col = nil, dir = 1 }
        f.headerFS = {}
        local SORT_COLS = {
            { key = "name",  label = L["PLAYER"], x = 30,  w = 200 },
            { key = "level", label = L["LVL"],    x = 240, w = 40 },
            { key = "class", label = L["CLASS"],  x = 290, w = 110 },
            { key = "zone",  label = L["ZONE"],   x = 410, w = 300 },
        }
        for _, col in ipairs(SORT_COLS) do
            local fs = UI:CreateHeaderText(colHeader, col.label)
            fs:SetPoint("LEFT", col.x, 0)
            f.headerFS[col.key] = fs
            local hit = CreateFrame("Button", nil, colHeader)
            hit:SetPoint("LEFT", col.x - 4, 0)
            hit:SetSize(col.w, 20)
            hit:SetScript("OnClick", function()
                if self._sort.col == col.key then self._sort.dir = -self._sort.dir
                else self._sort.col, self._sort.dir = col.key, 1 end
                GuildOS:SafeCall(refresh)
            end)
        end
        f.colHeader = { colHeader }

        ------------------------------------------------------------
        -- Row 4 (THE HERO): scroll list. Hung just below the column header and just above the
        -- footer, so it fills the middle and grows with the window.
        -- ScrollFrame gotcha: CreateScrollFrame does NOT anchor the
        -- scroll frame itself: SetAllPoints() here, or content is
        -- clipped to 0x0. The child keeps the frame's width less the bar's gutter (#371).
        ------------------------------------------------------------
        local FOOTER_H = 118   -- EKO patch: room for the preview line above the template label
        local holder = CreateFrame("Frame", nil, f)
        holder:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -2)
        holder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -GAP, FOOTER_H)
        local scroll, child = UI:CreateScrollFrame(holder, "GuildOSRecruitScannerScroll")
        scroll:SetAllPoints()
        UI:BindScrollChildWidth(scroll, child)
        f.child = child
        f.holder = holder

        ------------------------------------------------------------
        -- Footer: fixed at the container bottom. The template's label, the
        -- full-width template box (the shared field, in its font, #371), and under it the tokens
        -- it takes and the Whisper-selected button.
        ------------------------------------------------------------
        local whisperBtn = UI:CreateButton(f, string.format(L["Whisper selected (%d)"], 0), 190, 28)
        whisperBtn:SetPoint("BOTTOMRIGHT", -GAP, GAP)
        whisperBtn:SetScript("OnClick", function()
            -- WoW: Forever: the last batch's whispers go out one per click (issue #61).
            if RecruitScanner:PendingWhispers() > 0 then
                RecruitScanner:WhisperNext()
                GuildOS:SafeCall(refresh)
                return
            end
            -- In the order the list shows them, so the first batch is the top of the list.
            local names, listed = {}, {}
            for _, cand in ipairs(RecruitScanner:GetResults()) do
                local key = RecruitScanner:Addr(cand)
                if self._selected[key] then names[#names + 1] = key; listed[key] = true end
            end
            for name in pairs(self._selected) do if not listed[name] then names[#names + 1] = name end end
            if #names == 0 then return end
            local batch = math.min(#names, cfg.batchMax or 10)
            local dlg = GuildOS:ShowDialog("GUILDOS_SCOUT_WHISPER_CONFIRM", batch, nil, names)
            if dlg then
                dlg.data, dlg.data2 = names, refresh
                if #names > batch and dlg.text then
                    dlg.text:SetText(string.format(L["Whisper %d of the %d selected players? The other %d stay selected for the next batch."], batch, #names, #names - batch))
                end
                -- Beside the Whisper button that was clicked, not up at the top of the screen.
                dlg:ClearAllPoints()
                dlg:SetPoint("BOTTOMRIGHT", whisperBtn, "BOTTOMLEFT", -12, 0)
            end
        end)
        f.whisperBtn = whisperBtn

        local tmplBox = UI:CreateInput(f, 200, 22, { max = 255 })
        tmplBox:SetPoint("BOTTOMLEFT", 0, 44)
        tmplBox:SetPoint("BOTTOMRIGHT", -GAP, 44)
        tmplBox:SetText(cfg.template or "")
        local function commitTemplate(s)
            cfg.template = s:GetText()
            s:ClearFocus()
        end
        tmplBox:SetScript("OnEnterPressed", commitTemplate)
        tmplBox:HookScript("OnEditFocusLost", commitTemplate)

        local tmplLbl = UI:CreateText(f, L["Message template"], 11, C.text.r, C.text.g, C.text.b)
        tmplLbl:SetPoint("BOTTOMLEFT", tmplBox, "TOPLEFT", 0, 6)
        -- The tokens under the box they fill, left-aligned (#371): they trailed its label after a dot.
        local hint = UI:CreateText(f, L["Tokens: [player] [class] [level]"], 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        hint:SetPoint("TOPLEFT", tmplBox, "BOTTOMLEFT", 0, -6)

        -- EKO patch: token buttons insert at the cursor, so nobody has to type the brackets.
        local prevTok = hint
        for _, tok in ipairs({ "[player]", "[class]", "[level]" }) do
            local b = UI:CreateButton(f, tok, 72, 20)
            b:SetPoint("LEFT", prevTok, "RIGHT", prevTok == hint and 14 or 6, 0)
            b:SetScript("OnClick", function()
                tmplBox:SetFocus()
                tmplBox:Insert(tok)
            end)
            prevTok = b
        end

        -- EKO patch: the message as it would go out, filled in for one player, with its length against
        -- the whisper limit (255). Painted again as the text changes and on each refresh.
        local preview = UI:CreateText(f, "", 10, C.text.r, C.text.g, C.text.b)
        preview:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", GAP, FOOTER_H - 16)
        preview:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -GAP, FOOTER_H - 16)
        preview:SetJustifyH("LEFT")
        preview:SetWordWrap(false)
        f.preview = preview
        f.paintPreview = function()
            local sample = self._sampleCand or { name = L["Player"], class = "WARRIOR", level = 12 }
            local text = self:_ExpandTemplate(tmplBox:GetText() or "", sample)
            local n = #text
            if n > 255 then
                preview:SetTextColor(C.danger.r, C.danger.g, C.danger.b, 1)
                preview:SetText(string.format(L["Too long for a whisper: %d/255"], n) .. "  " .. text)
            else
                preview:SetTextColor(C.silver.r, C.silver.g, C.silver.b, 1)
                preview:SetText(string.format("%d/255  ", n) .. text)
            end
        end
        tmplBox:HookScript("OnTextChanged", function() f.paintPreview() end)
    end

    -- EKO patch: a sorted copy of the results, by the column clicked (never the scan's own order).
    local function sortedResults(list)
        local copy = {}
        for i, c in ipairs(list) do copy[i] = c end
        local key, dir = self._sort and self._sort.col, self._sort and self._sort.dir or 1
        if not key then return copy end
        local function val(c)
            if key == "level" then return c.level or 0 end
            if key == "class" then return (LOCALIZED_CLASS_NAMES_MALE[c.class] or c.class or ""):lower() end
            if key == "zone" then return (c.zone or ""):lower() end
            return (c.name or ""):lower()
        end
        table.sort(copy, function(a, b)
            local va, vb = val(a), val(b)
            if va ~= vb then
                if dir > 0 then return va < vb else return va > vb end
            end
            return (a.name or "") < (b.name or "")
        end)
        return copy
    end

    -- Row widgets are pooled: built the first time a row is needed, then reused by every
    -- refresh. A WoW frame can't be freed, so building new ones on each refresh piled up
    -- regions under the scroll child until child:GetRegions() overflowed the Lua stack.
    local resultRows, inboxRows = {}, {}
    local statics = {}
    local function staticText(key, text, size, color)
        if not statics[key] then
            statics[key] = UI:CreateText(f.child, text, size, color.r, color.g, color.b)
        end
        return statics[key]
    end
    local function setRowShown(row, shown)
        for _, w in ipairs(row.widgets) do
            if shown then w:Show() else w:Hide() end
        end
    end
    local function resultRow(i)
        local row = resultRows[i]
        if row then return row end
        local child = f.child
        row = {}
        row.sel = UI:CreateCheckbox(child, "", 16)
        row.nameFS = UI:CreateText(child, "", 11, C.text.r, C.text.g, C.text.b)
        row.nameFS:SetWidth(200)
        row.nameFS:SetJustifyH("LEFT")
        row.lvlFS = UI:CreateText(child, "", 11, C.textDim.r, C.textDim.g, C.textDim.b)
        row.lvlFS:SetWidth(40)
        row.classFS = UI:CreateText(child, "", 11, C.textDim.r, C.textDim.g, C.textDim.b)
        row.classFS:SetWidth(110)
        row.classFS:SetJustifyH("LEFT")
        row.zoneFS = UI:CreateText(child, "", 10, C.silver.r, C.silver.g, C.silver.b)
        row.zoneFS:SetWidth(300)
        row.zoneFS:SetJustifyH("LEFT")
        row.widgets = { row.sel, row.nameFS, row.lvlFS, row.classFS, row.zoneFS }
        resultRows[i] = row
        return row
    end
    local function inboxRow(i)
        local row = inboxRows[i]
        if row then return row end
        local child = f.child
        row = {}
        row.nameFS = UI:CreateText(child, "", 11, C.text.r, C.text.g, C.text.b)
        row.nameFS:SetWidth(88)
        row.nameFS:SetJustifyH("LEFT")
        row.msgFS = UI:CreateText(child, "", 10, C.text.r, C.text.g, C.text.b)
        row.msgFS:SetJustifyH("LEFT")
        row.msgFS:SetWordWrap(false)
        row.tsFS = UI:CreateText(child, "", 9, C.silver.r, C.silver.g, C.silver.b)
        row.widgets = { row.nameFS, row.msgFS, row.tsFS }
        inboxRows[i] = row
        return row
    end

    refresh = function()
        if not f:IsShown() or not f.isOfficer then return end

        if RecruitScanner._scanBusy then
            f.scanBtn:Disable()
            f.scanBtn.label:SetText(L["Scanning…"])
        else
            f.scanBtn:Enable()
            f.scanBtn.label:SetText(L["Scan"])
        end
        for view, tab in pairs(f.tabs) do tab:SetActive(view == self._view) end

        local results = sortedResults(RecruitScanner:GetResults())
        self._sampleCand = results[1]
        local hidden = RecruitScanner._hiddenCount or 0
        if hidden > 0 then
            f.foundText:SetText(string.format(L["%d found"], #results) .. "  ·  "
                .. string.format(L["%d hidden by filters"], hidden))
        else
            f.foundText:SetText(string.format(L["%d found"], #results))
        end
        if #results == 0 then
            f.foundText:SetTextColor(C.danger.r, C.danger.g, C.danger.b)
        else
            f.foundText:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        end
        -- EKO patch: the sort arrow sits on the column it sorts by.
        local ARROW = { [1] = " " .. L["asc"], [-1] = " " .. L["desc"] }
        local names = { name = L["PLAYER"], level = L["LVL"], class = L["CLASS"], zone = L["ZONE"] }
        for key, fs in pairs(f.headerFS or {}) do
            local arrow = (self._sort.col == key) and ARROW[self._sort.dir] or ""
            fs:SetText(names[key] .. arrow)
        end
        f.paintPreview()

        local selCount = 0
        for _ in pairs(self._selected) do selCount = selCount + 1 end
        f.selectedText:SetText(string.format(L["%d selected"], selCount))
        local pendingW = RecruitScanner:PendingWhispers()
        f.whisperBtn.label:SetText(pendingW > 0 and string.format(L["Whisper next (%d)"], pendingW)
                                   or string.format(L["Whisper selected (%d)"], selCount))

        local isResults = (self._view == "results")
        for _, hdr in ipairs(f.colHeader) do hdr:SetShown(isResults) end
        f.clearBtn:SetShown(not isResults)
        -- Seeing the inbox is reading it: the Now tab stops counting these replies (issue #311).
        -- Only on screen: the view is shared by both containers, and building the hidden one
        -- would otherwise mark replies read that nobody saw.
        if not isResults and f:IsVisible() then RecruitScanner:MarkInboxRead() end

        if isResults then
            local allSelected = #results > 0
            for _, cand in ipairs(results) do
                if not self._selected[RecruitScanner:Addr(cand)] then allSelected = false; break end
            end
            f.selectAllCb.checkbox:SetChecked(allSelected)
            f.selectAllCb.checkbox:Enable()
        else
            f.selectAllCb.checkbox:SetChecked(false)
            f.selectAllCb.checkbox:Disable()
        end

        -- Paint from the pooled widgets: hide what the last paint showed, then reuse them.
        -- Nothing is built here, so refreshes never pile up regions under the scroll child.
        local child = f.child
        for _, row in ipairs(resultRows) do setRowShown(row, false) end
        for _, row in ipairs(inboxRows) do setRowShown(row, false) end
        for _, fs in pairs(statics) do fs:Hide() end

        local y = 0
        if isResults then
            for i, cand in ipairs(results) do
                local row = resultRow(i)
                local who = RecruitScanner:Addr(cand)   -- realm and all on retail (#184)
                row.sel:ClearAllPoints()
                row.sel:SetPoint("TOPLEFT", 4, -y)
                row.sel.checkbox:SetChecked(self._selected[who] and true or false)
                row.sel.checkbox.onChanged = function(_, checked)
                    if checked then self._selected[who] = true
                    else self._selected[who] = nil end
                    GuildOS:SafeCall(refresh) -- live-updates "N selected" + Whisper count
                end

                -- Every column below anchors TOPLEFT with the SAME explicit
                -- -y offset against the SAME parent (child). Chaining
                -- "LEFT"/"RIGHT" anchors across sibling frames of different
                -- heights would make WoW resolve conflicting vertical centers
                -- (e.g. a row element vs. the whole scroll child) — explicit
                -- -y on every column sidesteps that entirely. Offsets mirror
                -- the column header row above (HDR + this offset).
                row.nameFS:ClearAllPoints()
                row.nameFS:SetPoint("TOPLEFT", 30, -y)
                row.nameFS:SetText(who or "?")
                row.lvlFS:ClearAllPoints()
                row.lvlFS:SetPoint("TOPLEFT", 240, -y)
                row.lvlFS:SetText(tostring(cand.level or "?"))

                local classLabel = LOCALIZED_CLASS_NAMES_MALE[cand.class] or cand.class or "?"
                local cc = RAID_CLASS_COLORS[cand.class]
                row.classFS:ClearAllPoints()
                row.classFS:SetPoint("TOPLEFT", 290, -y)
                row.classFS:SetText(classLabel)
                row.classFS:SetTextColor(cc and cc.r or C.textDim.r, cc and cc.g or C.textDim.g, cc and cc.b or C.textDim.b)

                row.zoneFS:ClearAllPoints()
                row.zoneFS:SetPoint("TOPLEFT", 410, -y)
                row.zoneFS:SetText(cand.zone or "")

                setRowShown(row, true)
                y = y + ROW_HEIGHT
            end
            if #results == 0 then
                local empty = staticText("emptyResults", L["No candidates."], 11, C.silver)
                empty:ClearAllPoints()
                empty:SetPoint("TOPLEFT", 4, -4)
                empty:Show()
                y = 20
            end
        else -- inbox
            local inbox = RecruitScanner:GetInbox()
            -- EKO patch: say what this list is, how long it keeps replies, and what Clear does.
            local days = math.floor((RecruitScanner.INBOX_KEEP_SEC or 14 * 86400) / 86400)
            local intro = staticText("intro", "", 10, C.textSoft)
            intro:SetText(string.format(L["Replies to your whispers, kept for %d days. Clear empties this list."], days))
            intro:ClearAllPoints()
            intro:SetPoint("TOPLEFT", 4, -y)
            intro:SetPoint("TOPRIGHT", child, "TOPRIGHT", -4, -y)
            intro:SetJustifyH("LEFT")
            intro:Show()
            y = y + math.max(14, intro:GetStringHeight() or 14) + 10
            for i, entry in ipairs(inbox) do
                local row = inboxRow(i)
                -- A name in the text colour: gold is the selection's (#371).
                row.nameFS:ClearAllPoints()
                row.nameFS:SetPoint("TOPLEFT", 4, -y)
                row.nameFS:SetText(entry.name or "?")
                row.msgFS:ClearAllPoints()
                row.msgFS:SetPoint("TOPLEFT", 98, -y)
                row.msgFS:SetPoint("TOPRIGHT", child, "TOPRIGHT", -54, -y)
                row.msgFS:SetText(entry.msg or "")
                row.tsFS:ClearAllPoints()
                row.tsFS:SetPoint("TOPRIGHT", child, "TOPRIGHT", -4, -y)
                row.tsFS:SetText(date("%a %H:%M", entry.ts or 0))

                setRowShown(row, true)
                local rowH = math.max(row.nameFS:GetStringHeight() or 14, row.msgFS:GetStringHeight() or 14)
                y = y + rowH + 6
            end
            if #inbox == 0 then
                local empty = staticText("emptyInbox", L["No replies yet."], 11, C.silver)
                empty:ClearAllPoints()
                empty:SetPoint("TOPLEFT", 4, -y)
                empty:Show()
                y = y + 20
            end
        end
        child:SetHeight(math.max(1, y))
    end

    container._scannerRefresh = refresh
    f:SetScript("OnShow", refresh)
    refresh()
    return refresh
end

----------------------------------------------------------------------
-- Popup wrapper: chrome only (backdrop/title/close/drag). Content is
-- built by BuildInto() so the same widgets can be embedded elsewhere
-- (see UI/RosterFrame.lua's Recruitment > Scanner sub-tab).
----------------------------------------------------------------------
function RecruitScanner:Show()
    local UI = GuildOS.UI
    local C = GuildOS.Colors

    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "GuildOSRecruitScannerFrame", UIParent, "BackdropTemplate")
        -- Wider/taller than the old popup: the new layout's filters bar
        -- (min/max level + class cycle + Scan + right-aligned "N found")
        -- needs the room, and the fixed-height header+footer chrome
        -- (~218px combined) needs a taller body to leave the scroll list
        -- a usable height.
        f:SetSize(760, 520)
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

        local title = UI:CreateTitle(f, L["Recruit Scanner"], 15)
        title:SetPoint("TOPLEFT", 16, -14)
        local close = UI:CreateCloseButton(f)
        close:SetPoint("TOPRIGHT", -8, -8)
        close:SetScript("OnClick", function() f:Hide() end)

        -- BuildInto() lays its rows flush with the container's left edge, UI.GAP under its top
        -- and UI.GAP short of its right and bottom (#371), which is right for the RosterFrame
        -- sub-tab it was designed for but would run straight into this popup's edges and under
        -- its title if handed `f` directly. Give it its own body frame below the title/close row,
        -- inset like the title, the same idiom as RosterFrame's bar+sub-panel split.
        local body = CreateFrame("Frame", nil, f)
        body:SetPoint("TOPLEFT", 16, -36)
        body:SetPoint("BOTTOMRIGHT", -8, 8)
        self.frame = f
        self.body = body
    end

    local refresh = self:BuildInto(self.body)
    f:Show()
    GuildOS:SafeCall(refresh)
end

----------------------------------------------------------------------
-- Self-tests
----------------------------------------------------------------------
function RecruitScanner:_RegisterTests()
    if not GuildOS.SelfTest then return end
    local S = GuildOS.SelfTest
    S:Register("scanner.template", function()
        local s = RecruitScanner:_ExpandTemplate("Hi [player] ([level] [class])",
            { name = "Bob", level = 68, class = "MAGE" })
        if s ~= "Hi Bob (68 MAGE)" then return false, s end
        return true
    end)
    S:Register("scanner.candidate_ok", function()
        local f = { minLevel = 60, maxLevel = 70, classes = { MAGE = true } }
        local ok = RecruitScanner:_CandidateOK({ name = "Bob", level = 68, class = "MAGE", guilded = false }, f)
        if not ok then return false, "should pass" end
        return true
    end)
    S:Register("scanner.reject_guilded", function()
        if RecruitScanner:_CandidateOK({ name = "Bob", level = 68, class = "MAGE", guilded = true }, {}) then
            return false, "guilded must be rejected"
        end
        return true
    end)
    S:Register("scanner.reject_banned", function()
        local banned = function(n) return n == "Bob" end
        if RecruitScanner:_CandidateOK({ name = "Bob", level = 68, guilded = false }, {}, banned) then
            return false, "banned must be rejected"
        end
        return true
    end)
end
