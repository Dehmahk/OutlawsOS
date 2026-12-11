----------------------------------------------------------------------
-- OutlawOS - Raid core welcome
--
-- When a raid leader adds this character (or an alt of it) to a raid core, or accepts its sign-up, a banner
-- comes down at the top of the screen: which core, and who to message for the next steps (the core's leader
-- when the site named one, else the raid leader who last sent the roster). It shows as soon as the roster
-- reaches this client, at login when it was added while offline, and again each login until dismissed.
-- Catching up: at login each client says it is here ("core.ask") with how new each roster it holds is. A raid
-- leader or officer online sends the guild any roster it holds newer, for a core the asker is on (and, when the
-- asker leads raids too, for every core), so a player added while offline gets the banner at their next login
-- and raid leaders' copies of the rosters agree. One sender a core: a newer roster heard in the wait stops it.
-- The first time this build runs it notes the cores this character is already on, so nobody gets a banner
-- for a core they have been on for weeks.
----------------------------------------------------------------------
local W = {}
GuildOS.CoreWelcome = W

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local function short(n) return type(n) == "string" and (n:match("^([^-]+)") or n) or nil end

local function store()
    local db = GuildOS.db
    if not db then return nil end
    db.coreWelcome = db.coreWelcome or { seen = {}, by = {} }
    db.coreWelcome.seen = db.coreWelcome.seen or {}
    db.coreWelcome.by = db.coreWelcome.by or {}
    return db.coreWelcome
end

-- This character's keys: itself and every linked alt.
local function myKeys()
    local me = GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player")
    local ok, key = pcall(GuildOS.GetPlayerKey, GuildOS, short(me))
    local keys = { [ok and key or me] = true }
    local okL, fam = pcall(GuildOS.GetLinkedChars, GuildOS, ok and key or me)
    if okL and type(fam) == "table" then for _, k in ipairs(fam) do keys[k] = true end end
    return keys
end

-- { core, key } for each core this character is on: a member, or a guest who stays.
local function memberships()
    local out = {}
    local cores = GuildOS.db and GuildOS.db.cores
    if type(cores) ~= "table" then return out end
    local keys = myKeys()
    for name, core in pairs(cores) do
        if type(core) == "table" then
            for k in pairs(keys) do
                local g = type(core.guests) == "table" and core.guests[k]
                if (type(core.members) == "table" and core.members[k]) or (type(g) == "table" and g.stay) then
                    out[#out + 1] = { core = name, key = k }
                end
            end
        end
    end
    return out
end

local function seenKey(m) return m.core .. "|" .. m.key end

function W:Contact(coreName)
    local core = GuildOS.db.cores and GuildOS.db.cores[coreName]
    local lead = type(core) == "table" and type(core.leader) == "string" and core.leader ~= "" and core.leader or nil
    local s = store()
    return short(lead or (s and s.by[coreName]))
end

function W:Check()
    local s = store()
    if not s then return end
    local list = memberships()
    if not s.init then
        -- first run: what is already true is not news
        for _, m in ipairs(list) do s.seen[seenKey(m)] = true end
        s.init = true
        return
    end
    for _, m in ipairs(list) do
        if not s.seen[seenKey(m)] then self:Show(m); return end
    end
    if self.banner and self.banner:IsShown() and self.banner.m then
        -- taken off the core while the banner was up
        local still = false
        for _, m in ipairs(list) do if seenKey(m) == seenKey(self.banner.m) then still = true end end
        if not still then self.banner:Hide() end
    end
end

function W:Dismiss(m)
    local s = store()
    if s and m then s.seen[seenKey(m)] = true end
    if self.banner then self.banner:Hide() end
    C_Timer.After(1, function() GuildOS:SafeCall(function() W:Check() end) end)   -- the next core, if several
end

function W:Show(m)
    if InCombatLockdown and InCombatLockdown() then
        if not self.waitCombat then
            self.waitCombat = true
            local f = CreateFrame("Frame"); f:RegisterEvent("PLAYER_REGEN_ENABLED")
            f:SetScript("OnEvent", function(fr) fr:UnregisterAllEvents(); W.waitCombat = nil; GuildOS:SafeCall(function() W:Check() end) end)
        end
        return
    end
    local b = self.banner
    if not b then
        b = CreateFrame("Frame", "OutlawOSCoreWelcome", UIParent, "BackdropTemplate")
        b:SetSize(560, 128); b:SetPoint("TOP", 0, -110)
        b:SetFrameStrata("HIGH"); b:SetToplevel(true); b:EnableMouse(true); b:SetMovable(true); b:SetClampedToScreen(true)
        b:RegisterForDrag("LeftButton"); b:SetScript("OnDragStart", b.StartMoving); b:SetScript("OnDragStop", b.StopMovingOrSizing)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        b:SetBackdropColor(0.03, 0.05, 0.09, 0.96); b:SetBackdropBorderColor(0.85, 0.66, 0.30, 1)
        local glow = b:CreateTexture(nil, "BORDER"); glow:SetTexture(MEDIA .. "ks_glow"); glow:SetVertexColor(1, 0.75, 0.35, 0.5)
        glow:SetSize(150, 150); glow:SetPoint("CENTER", b, "LEFT", 54, 0)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture("Interface\\Icons\\Achievement_Dungeon_GloryoftheRaider")
        b.icon:SetSize(64, 64); b.icon:SetPoint("LEFT", 22, 0); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.title = b:CreateFontString(nil, "OVERLAY"); GuildOS:ApplyFont(b.title, 18); b.title:SetTextColor(1, 0.84, 0.42)
        b.title:SetPoint("TOPLEFT", 102, -16); b.title:SetPoint("RIGHT", -16, 0); b.title:SetJustifyH("LEFT")
        b.body = b:CreateFontString(nil, "OVERLAY"); GuildOS:ApplyFont(b.body, 13); b.body:SetTextColor(0.93, 0.90, 0.83)
        b.body:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -6); b.body:SetPoint("RIGHT", -16, 0); b.body:SetJustifyH("LEFT"); b.body:SetWordWrap(true)
        local UI = GuildOS.UI
        b.whisper = UI:CreateButton(b, "Whisper", 150, 26); b.whisper:SetPoint("BOTTOMLEFT", 102, 12)
        if UI.SetButtonVariant then UI:SetButtonVariant(b.whisper, "primary") end
        b.raids = UI:CreateButton(b, "Open Raids", 110, 26); b.raids:SetPoint("LEFT", b.whisper, "RIGHT", 8, 0)
        b.ok = UI:CreateButton(b, "Got it", 90, 26); b.ok:SetPoint("BOTTOMRIGHT", -14, 12)
        self.banner = b
    end
    b.m = m
    local who = self:Contact(m.core)
    local alt = short(m.key)
    local me = short(GuildOS.Compat and GuildOS.Compat.PlayerName and GuildOS.Compat.PlayerName() or UnitName("player"))
    b.title:SetText("You're on the " .. m.core .. " raid core!")
    b.body:SetText((alt and me and alt:lower() ~= me:lower() and (alt .. " was added. ") or "Welcome aboard. ")
        .. (who and ("Message |cffffd36a" .. who .. "|r, the raid leader, for the next steps: when the core raids, your role and what to bring.")
            or "Message a raid leader or an officer for the next steps: when the core raids, your role and what to bring."))
    local function setLabel(btn, t) if btn.label and btn.label.SetText then btn.label:SetText(t) elseif btn.SetText then btn:SetText(t) end end
    setLabel(b.whisper, who and ("Whisper " .. who) or "Whisper an officer")
    b.whisper:SetScript("OnClick", function()
        if who then
            if ChatFrame_SendTell then ChatFrame_SendTell(who) elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. who .. " ") end
        elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/o ") end
        W:Dismiss(m)
    end)
    b.raids:SetScript("OnClick", function()
        if GuildOS.ShowRaidSignupFrame then pcall(GuildOS.ShowRaidSignupFrame, GuildOS)
        elseif GuildOS.ToggleRoster then pcall(GuildOS.ToggleRoster, GuildOS) end
    end)
    b.ok:SetScript("OnClick", function() W:Dismiss(m) end)
    if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then pcall(PlaySound, SOUNDKIT.READY_CHECK) end
    b:Show()
    GuildOS:Print("You were added to the " .. m.core .. " raid core." .. (who and (" Message " .. who .. " for the next steps.") or " Message a raid leader for the next steps."))
end

-- Remember who sent each core's roster, so the banner can name a raid leader to message.
local function wrapSync()
    local S = GuildOS.SyncService
    local h = S and S.handlers and S.handlers["core.roster"]
    if not h or W.wrapped then return end
    W.wrapped = true
    S.handlers["core.roster"] = function(env, sender)
        local r = h(env, sender)
        local d = env and env.data
        if type(d) == "table" and type(d.coreName) == "string" and (env.act == "update" or env.act == "guests")
            and GuildOS.CoreManager and GuildOS.CoreManager.IsRaidLeaderByName and GuildOS.CoreManager:IsRaidLeaderByName(sender) then
            local s = store(); if s then s.by[d.coreName] = short(sender) end
            W.heardAt[d.coreName] = math.max(W.heardAt[d.coreName] or -1, tonumber(d.at) or 0)
            C_Timer.After(2, function() GuildOS:SafeCall(function() W:Check() end) end)
        end
        return r
    end
end

-- At login: ask. A raid leader's client: answer for the cores the asker is on.
local ASK = "core.ask"
W.heardAt = {}   -- the newest roster time heard for each core, from anyone
function W:Ask()
    local S = GuildOS.SyncService
    if not (S and IsInGuild and IsInGuild()) then return end
    local have, CM = {}, GuildOS.CoreManager
    for name in pairs(GuildOS.db.cores or {}) do have[name] = CM and CM.RosterAt and CM:RosterAt(name) or 0 end
    S:Publish(ASK, "here", { have = have }, { priority = "BULK" })
end
function W:OnAsk(sender, data)
    local CM = GuildOS.CoreManager
    if not (CM and CM.IsRaidLeader and CM:IsRaidLeader()) then return end
    local cores = GuildOS.db.cores
    if type(cores) ~= "table" then return end
    local who = short(sender)
    local ok, key = pcall(GuildOS.GetPlayerKey, GuildOS, who)
    local keys = { [ok and key or who] = true }
    local okL, fam = pcall(GuildOS.GetLinkedChars, GuildOS, ok and key or who)
    if okL and type(fam) == "table" then for _, k in ipairs(fam) do keys[k] = true end end
    local have = type(data) == "table" and type(data.have) == "table" and data.have or {}
    local askerLeads = CM.IsRaidLeaderByName and CM:IsRaidLeaderByName(sender)
    for name, core in pairs(cores) do
        local on = askerLeads and true or false
        for k in pairs(keys) do
            local g = type(core.guests) == "table" and core.guests[k]
            if (type(core.members) == "table" and core.members[k]) or (type(g) == "table" and g.stay) then on = true end
        end
        local mine = CM.RosterAt and CM:RosterAt(name) or 0
        if on and mine > (tonumber(have[name]) or 0) then
            C_Timer.After(2 + math.random() * 8, function()
                -- someone sent a roster this new or newer in the wait: nothing to add
                if (W.heardAt[name] or -1) >= mine then return end
                W.heardAt[name] = mine
                GuildOS:SafeCall(function() CM:BroadcastRoster(name) end)
            end)
        end
    end
end

-- The Sync rosters button: a raid leader sends every roster held here, then anyone asks for newer ones.
-- Once every 20 seconds at most, so a busy button can't flood the guild channel.
local lastForce = 0
function W:ForceSync()
    local S, CM = GuildOS.SyncService, GuildOS.CoreManager
    if not (S and CM and IsInGuild and IsInGuild()) then return false, "Can't sync: not in a guild." end
    local t = GetTime and GetTime() or 0
    if t - lastForce < 20 then
        return false, string.format("Synced a moment ago. Try again in %d seconds.", math.ceil(20 - (t - lastForce)))
    end
    lastForce = t
    local sent = 0
    if CM.IsRaidLeader and CM:IsRaidLeader() then
        local names = {}
        for name in pairs(GuildOS.db.cores or {}) do names[#names + 1] = name end
        table.sort(names)
        for i, name in ipairs(names) do
            local at = CM.RosterAt and CM:RosterAt(name) or 0
            if at > 0 then
                sent = sent + 1
                W.heardAt[name] = math.max(W.heardAt[name] or 0, at)
                C_Timer.After((i - 1) * 0.6, function() GuildOS:SafeCall(function() CM:BroadcastRoster(name) end) end)
            end
        end
    end
    C_Timer.After(1, function() GuildOS:SafeCall(function() W:Ask() end) end)
    if sent > 0 then
        return true, string.format("Sent %d roster%s, asked for newer ones. About 15 seconds.", sent, sent == 1 and "" or "s")
    end
    return true, "Asked the leaders for newer rosters. About 15 seconds."
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(1, wrapSync)
    local S = GuildOS.SyncService
    if S then
        S.GUILD_ONLY_DOMAINS[ASK] = true
        S:On(ASK, function(env, sender) if env and env.act == "here" then W:OnAsk(sender, env.data) end end)
        C_Timer.After(25 + math.random() * 15, function() GuildOS:SafeCall(function() W:Ask() end) end)
    end
    C_Timer.After(15, function() GuildOS:SafeCall(function() W:Check() end) end)
    -- The Guild Master's list of raid leader ranks becomes the shared one, once, so every client counts the same leaders.
    C_Timer.After(50, function() GuildOS:SafeCall(function()
        local CM, E = GuildOS.CoreManager, GuildOS.EKO
        if not (CM and E and E.GetShared and GuildOS.Compat and GuildOS.Compat.IsGuildLeader and GuildOS.Compat.IsGuildLeader()) then return end
        if E:GetShared("raidranks") == nil and next(CM:GetRaidLeaderRanks()) ~= nil then CM:ShareLeaderRanks() end
    end) end)
    if C_Timer.NewTicker then C_Timer.NewTicker(60, function() GuildOS:SafeCall(function() W:Check() end) end) end
end)
