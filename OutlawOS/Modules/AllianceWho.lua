----------------------------------------------------------------------
-- Guild OS - Who is online in the allied guilds, by /who (1.51.48)
--
-- The game gives an addon the roster of its own guild only. For an allied guild the full roster comes
-- from one of its members running OutlawOS (AllianceSync); when none of them is online, nothing came,
-- and the Alliance page showed nobody online. A /who for the guild's name (g-"Name") lists who of it is
-- online now, with level, class and zone, whether they run OutlawOS or not.
--
-- The game lets an addon send a /who only inside a key press or a click, so a scan runs when the player
-- opens the Alliance page, presses Sync, right-clicks a guild's tile or types /outlawos ally who. One
-- guild per click (the stalest first), at most one every 6 seconds, and never while the recruit scanner
-- has a /who out. Results are kept in db.allianceWho[guild] = { at, rows = { { n, l, c, z } } } and count
-- as "online" for FRESH seconds.
----------------------------------------------------------------------
local AW = {}
GuildOS.AllianceWho = AW

AW.FRESH = 600      -- seconds a scan counts as who is online
AW.GAP = 6          -- seconds between two of our /who
AW.WAIT = 6         -- seconds before a scan with no answer is given up

local function now() return (GetServerTime and GetServerTime()) or time() end
local function short(n) return type(n) == "string" and (n:match("^([^-]+)") or n) or "" end

function AW:Store()
    GuildOS.db.allianceWho = GuildOS.db.allianceWho or {}
    return GuildOS.db.allianceWho
end

-- The allied guilds (not ours, not blocked), stalest scan first.
function AW:Guilds()
    local ally = GuildOS.Alliance
    local pact = ally and ally:Get()
    if not pact then return {} end
    local mine, store, out = ally:MyGuildName(), self:Store(), {}
    for g in pairs(pact.guilds or {}) do
        if g ~= mine and not ally:IsBlocked(g) then out[#out + 1] = g end
    end
    table.sort(out, function(a, b)
        local ta, tb = (store[a] and store[a].at) or 0, (store[b] and store[b].at) or 0
        if ta ~= tb then return ta < tb end
        return a < b
    end)
    return out
end

-- Sends the /who for `guild`. Must run inside a click or key press. False (and why) when it cannot now.
function AW:Scan(guild, quiet)
    if not guild or guild == "" then return false, "no guild" end
    local t = GetTime and GetTime() or 0
    if self._pending then return false, "a scan is already out" end
    if self._lastAt and t - self._lastAt < self.GAP then return false, "too soon after the last one" end
    local rs = GuildOS.RecruitScanner
    if rs and rs._scanBusy then return false, "the recruit scanner is using /who" end
    if not self._frame then
        self._frame = CreateFrame("Frame")
        self._frame:SetScript("OnEvent", function() GuildOS:SafeCall(function() AW:_OnResult() end) end)
    end
    GuildOS.Compat.RegisterEvent(self._frame, "WHO_LIST_UPDATE")
    self._pending, self._quiet, self._lastAt = guild, quiet, t
    GuildOS.Compat.SetWhoToUI(true)
    local ok = pcall(GuildOS.Compat.SendWho, 'g-"' .. guild .. '"')
    if not ok then self:_Finish(); return false, "the game refused the /who" end
    local token = t
    GuildOS.Compat.After(self.WAIT, function()
        if AW._pending and AW._lastAt == token then
            if not AW._quiet then GuildOS:Print("Who's online in " .. tostring(AW._pending) .. ": the game sent no answer to the /who.") end
            AW:_Finish()
        end
    end)
    return true
end

-- The stalest allied guild, when its last scan is older than `minAge` seconds (0: always).
function AW:ScanNext(minAge, quiet)
    local list = self:Guilds()
    local g = list[1]
    if not g then return false, "no allied guild" end
    local rec = self:Store()[g]
    if minAge and rec and now() - (rec.at or 0) < minAge then return false, "fresh enough" end
    return self:Scan(g, quiet)
end

function AW:_Finish()
    if self._frame then self._frame:UnregisterEvent("WHO_LIST_UPDATE") end
    GuildOS.Compat.SetWhoToUI(false)
    self._pending = nil
end

function AW:_OnResult()
    local guild = self._pending
    if not guild then return end
    local rows, want = {}, guild:lower()
    local n = (C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetNumWhoResults()) or 0
    for i = 1, n do
        local w = C_FriendList.GetWhoInfo(i)
        if w and w.fullName and type(w.fullGuildName) == "string" and w.fullGuildName:lower() == want then
            rows[#rows + 1] = { n = short(w.fullName), l = tonumber(w.level) or 0, c = w.filename, z = w.area }
        end
    end
    local quiet = self._quiet
    self:_Finish()
    self:Store()[guild] = { at = now(), rows = rows, capped = n >= 49 or nil }
    local sync = GuildOS.AllianceSync
    if sync then sync._indexDirty = true end
    if not quiet then
        GuildOS:Print(string.format("|cff6fdc6fWho's online in %s:|r %d%s%s", guild, #rows, n >= 49 and "+ (the game caps a /who at 50)" or "",
            #rows > 0 and (": " .. self:NameList(rows, 12)) or ""))
    end
    if GuildOS.AllianceUIRefresh then GuildOS:SafeCall(GuildOS.AllianceUIRefresh) end
end

function AW:NameList(rows, max)
    local out = {}
    for i, r in ipairs(rows) do
        if i > max then out[#out + 1] = "+" .. (#rows - max) .. " more"; break end
        out[#out + 1] = r.n
    end
    return table.concat(out, ", ")
end

-- The guild's online rows from a fresh scan, or nil.
function AW:Online(guild)
    local rec = guild and self:Store()[guild]
    if not rec or now() - (rec.at or 0) > self.FRESH then return nil end
    return rec.rows or {}
end

function AW:Count(guild)
    local rows = self:Online(guild)
    return rows and #rows or 0
end

-- Is this character online, by a fresh scan of any allied guild?
function AW:IsOnline(name)
    local s = short(name):lower()
    if s == "" then return false end
    for _, rec in pairs(GuildOS.db and GuildOS.db.allianceWho or {}) do
        if now() - (rec.at or 0) <= self.FRESH then
            for _, r in ipairs(rec.rows or {}) do
                if r.n and r.n:lower() == s then return true end
            end
        end
    end
    return false
end

-- When the guild was last scanned, or nil.
function AW:ScannedAt(guild)
    local rec = guild and self:Store()[guild]
    return rec and rec.at or nil
end

-- Opening the Alliance page (a click) scans the stalest guild when its scan is older than two minutes:
-- UI/AlliancePanel.lua calls AW:OnPageShown from the page's OnShow.
-- 1.51.59: no longer scans. The page also opens from the tab menu, a link or a slash command, where the game does
-- not count it as the player's click and blocks the /who (ADDON_ACTION_BLOCKED, which pcall cannot catch). The
-- /who goes out from the Sync link, a guild tile's right-click and /outlawos ally who: each is the player's own click
-- or typed command.
function AW:OnPageShown() end
