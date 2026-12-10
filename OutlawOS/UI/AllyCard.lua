----------------------------------------------------------------------
-- OutlawOS - the player card (opened from the Members list, the chat, a guild peek)
-- Replaces GuildOS:ShowAllyCard from AlliancePanel.lua. If anything in here fails, the old card is used.
--   header   class icon, name, guild in its colour, role badges, online / last seen, Prev / Next / Pin / close
--   details  rank, item level, main, raid sign-up, cores
--   chips    professions (click one for the recipes the alliance has synced for it), attunements
--   actions  Whisper, Invite (greyed with the reason), Full sheet, Copy name, Mute, Ban
----------------------------------------------------------------------
local GuildOS = _G.GuildOS
local UI = GuildOS.UI
local L = GuildOS.L
local X = {}
GuildOS.AllyCardUI = X

local base = GuildOS.Colors or {}
local function col(r, g, b) return { r = r, g = g, b = b } end
local C = setmetatable({
    ok = col(0.37, 0.83, 0.37), warn = col(0.94, 0.75, 0.25), danger = col(1, 0.42, 0.29),
    gold = col(1, 0.82, 0.3), text = col(0.92, 0.92, 0.92), textSoft = col(0.75, 0.77, 0.8),
    textDim = col(0.58, 0.6, 0.64), popup = col(0.06, 0.07, 0.1), lineHi = col(0.35, 0.37, 0.45),
    label = col(0.8, 0.72, 0.5), well = col(0.1, 0.11, 0.15),
}, { __index = function(_, k) return base[k] end })
for _, k in ipairs({ "ok", "warn", "danger", "gold", "text", "textSoft", "textDim", "popup", "lineHi", "label", "well" }) do
    if type(base[k]) == "table" and base[k].r then rawset(C, k, base[k]) end
end

local WHITE = "Interface\\Buttons\\WHITE8x8"
local W = 330                 -- card width
local IW = W - 24             -- inside width

local function on(w, v)
    if v then
        if w.Enable then w:Enable() elseif w.SetEnabled then w:SetEnabled(true) end
    else
        if w.Disable then w:Disable() elseif w.SetEnabled then w:SetEnabled(false) end
    end
end
local function hex(c) return string.format("%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
local function colored(c, s) return "|cff" .. hex(c) .. s .. "|r" end
local function short(n) return (tostring(n or ""):match("^([^-]+)")) or "" end

local card, pinned, current, currentList
local chips, recipeFor = {}, nil

----------------------------------------------------------------------
-- Facts about the character, gathered from what the addon already holds
----------------------------------------------------------------------
local function directoryRow(name, guild)
    local AP = GuildOS.AlliancePlus
    local want = short(name):lower()
    local best
    for _, r in ipairs((AP and AP.Directory and AP.Directory()) or {}) do
        if r.name and r.name:lower() == want then
            if not guild or r.guild == guild then return r end
            best = best or r
        end
    end
    return best
end

-- Own guild: the game knows exactly when someone was last on.
local function ownSeen(name)
    local want = short(name):lower()
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if full and short(full):lower() == want then
            if online then return true, nil end
            if GetGuildRosterLastOnline then
                local y, mo, d, h = GetGuildRosterLastOnline(i)
                y, mo, d, h = y or 0, mo or 0, d or 0, h or 0
                if y > 0 then return false, y .. (y == 1 and " year" or " years") .. " ago" end
                if mo > 0 then return false, mo .. (mo == 1 and " month" or " months") .. " ago" end
                if d > 0 then return false, d .. (d == 1 and " day" or " days") .. " ago" end
                if h > 0 then return false, h .. (h == 1 and " hour" or " hours") .. " ago" end
                return false, "less than an hour ago"
            end
            return false, nil
        end
    end
    return nil, nil
end

local function badgesFor(name, guild, row, info)
    local out = {}
    local ally = GuildOS.Alliance
    local pact = ally and ally:Get()
    local rank = (row and row.rank) or (info and info.rank)
    if rank and rank:lower() == "guild master" then out[#out + 1] = colored(C.gold, "Guild master") end
    if pact and pact.source ~= "link" and ally.IsAmbassador and guild and ally.IsAmbassador(pact, guild, name) then
        out[#out + 1] = colored(C.ok, "Ambassador")
    end
    if row and row.leader and row.leader ~= "" and not (rank and rank:lower() == "guild master") then
        out[#out + 1] = colored(C.warn, tostring(row.leader))
    end
    local CM = GuildOS.CoreManager
    if info and info.own and CM and CM.IsRaidLeaderByName then
        local okc, rl = pcall(CM.IsRaidLeaderByName, CM, name)
        if okc and rl then out[#out + 1] = colored(C.warn, "Raid leader") end
    end
    return out
end

local function raidLines(name)
    local lines = {}
    local want = short(name):lower()
    local RS = GuildOS.RaidSignup
    if RS and RS.List then
        local okl, list = pcall(RS.List, RS)
        for _, e in ipairs(okl and list or {}) do
            if short(e.name):lower() == want or tostring(e.name):lower():find("^" .. want .. " ") then
                local CM = GuildOS.CoreManager
                local lab = CM and CM.ROLE_LABELS or {}
                local bits = { lab[e.role] or e.role }
                if e.role2 then bits[#bits + 1] = "or " .. (lab[e.role2] or e.role2) end
                local txt = "Signed up as " .. table.concat(bits, " ")
                if RS.DaysText and (e.days or 0) > 0 then txt = txt .. "  -  " .. RS:DaysText(e.days) end
                if RS.TimesText and (e.times or 0) > 0 then txt = txt .. ", " .. RS:TimesText(e.times) end
                if (e.ilvl or 0) > 0 then txt = txt .. "  -  ilvl " .. e.ilvl end
                if e.guild then txt = txt .. "  (" .. e.guild .. ")" end
                lines[#lines + 1] = txt
                if e.note and e.note ~= "" then lines[#lines + 1] = colored(C.textDim, "\"" .. e.note .. "\"") end
                break
            end
        end
    end
    local CM = GuildOS.CoreManager
    if CM and CM.GetSortedNames then
        local inCores = {}
        for _, core in ipairs(CM:GetSortedNames()) do
            for _, m in pairs(CM:GetMembers(core)) do
                if type(m) == "table" and m.name and short(m.name):lower() == want then
                    local lab = CM.ROLE_LABELS or {}
                    inCores[#inCores + 1] = core .. " (" .. tostring(lab[m.role] or m.role or "?") .. (m.status == "reserve" and ", reserve" or "") .. ")"
                    break
                end
            end
        end
        if #inCores > 0 then lines[#lines + 1] = "In core: " .. table.concat(inCores, ", ") end
    end
    return lines
end

----------------------------------------------------------------------
-- The frame
----------------------------------------------------------------------
local function savePos(f)
    local p, _, rp, x, y = f:GetPoint()
    if p and GuildOS.db then GuildOS.db.allyCardPos = { p = p, rp = rp, x = x, y = y } end
end

local function build()
    if card then return card end
    local f = CreateFrame("Frame", "GuildOSAllyCardV2", UIParent, "BackdropTemplate")
    f:SetSize(W, 220)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 1)
    f:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos(self) end)
    f:Hide()

    f.accent = f:CreateTexture(nil, "ARTWORK")
    f.accent:SetPoint("TOPLEFT"); f.accent:SetPoint("TOPRIGHT"); f.accent:SetHeight(2)
    f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(32, 32); f.icon:SetPoint("TOPLEFT", 12, -12)
    f.name = UI:CreateText(f, "", 15, 1, 1, 1); f.name:SetPoint("TOPLEFT", 52, -12); f.name:SetJustifyH("LEFT")
    f.guild = UI:CreateText(f, "", 11, 1, 1, 1); f.guild:SetPoint("TOPLEFT", 52, -30); f.guild:SetJustifyH("LEFT")
    f.sub = UI:CreateText(f, "", 11, C.silver and C.silver.r or 0.8, C.silver and C.silver.g or 0.8, C.silver and C.silver.b or 0.8)
    f.sub:SetPoint("TOPLEFT", 12, -54); f.sub:SetJustifyH("LEFT")
    f.status = UI:CreateText(f, "", 11, 1, 1, 1); f.status:SetPoint("TOPLEFT", 12, -70); f.status:SetJustifyH("LEFT")

    f.close = UI:CreateCloseButton(f); f.close:SetPoint("TOPRIGHT", -4, -4)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.pin = UI:CreateButton(f, "Pin", 38, 18); f.pin:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    f.next = UI:CreateButton(f, ">", 22, 18); f.next:SetPoint("RIGHT", f.pin, "LEFT", -6, 0)
    f.prev = UI:CreateButton(f, "<", 22, 18); f.prev:SetPoint("RIGHT", f.next, "LEFT", -2, 0)

    f.body = UI:CreateText(f, "", 11, C.text.r, C.text.g, C.text.b)
    f.body:SetJustifyH("LEFT"); f.body:SetJustifyV("TOP"); f.body:SetWordWrap(true)
    f.recipes = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.recipes:SetJustifyH("LEFT"); f.recipes:SetJustifyV("TOP"); f.recipes:SetWordWrap(true)
    f.att = UI:CreateText(f, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    f.att:SetJustifyH("LEFT"); f.att:SetJustifyV("TOP"); f.att:SetWordWrap(true)
    f.why = UI:CreateText(f, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    f.why:SetJustifyH("LEFT"); f.why:SetJustifyV("TOP"); f.why:SetWordWrap(true)

    f.whisper = UI:CreateButton(f, "Whisper", 96, 22)
    f.invite = UI:CreateButton(f, "Invite", 96, 22)
    f.sheet = UI:CreateButton(f, "Full sheet", 96, 22)
    f.copy = UI:CreateButton(f, "Copy name", 96, 22)
    f.mute = UI:CreateButton(f, "Mute", 96, 22)
    f.ban = UI:CreateButton(f, "Ban from channel", 96, 22)

    f.pin:SetScript("OnClick", function()
        pinned = not pinned
        f.pin.label:SetText(pinned and "Pinned" or "Pin")
        f.pin:SetWidth(pinned and 52 or 38)
    end)
    f.prev:SetScript("OnClick", function() X.Step(-1) end)
    f.next:SetScript("OnClick", function() X.Step(1) end)

    -- A click anywhere else closes a card that is not pinned.
    pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
    f:SetScript("OnEvent", function(self)
        if pinned or not self:IsShown() then return end
        if self:IsMouseOver() then return end
        if X.anchor and X.anchor.IsMouseOver and X.anchor:IsMouseOver() then return end
        if DropDownList1 and DropDownList1:IsShown() and DropDownList1:IsMouseOver() then return end
        self:Hide()
    end)

    tinsert(UISpecialFrames, "GuildOSAllyCardV2")
    card = f
    return f
end

local function chip(i)
    if chips[i] then return chips[i] end
    local b = CreateFrame("Button", nil, card, "BackdropTemplate")
    b:SetHeight(20)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b.fs = UI:CreateText(b, "", 11, C.text.r, C.text.g, C.text.b); b.fs:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        if self.tip and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(self.tip, 1, 1, 1, true); GameTooltip:Show() end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    chips[i] = b
    return b
end

-- The recipes the alliance has synced for one character's profession (allied guilds only).
local function recipesText(name, guild, prof)
    local AP = GuildOS.AlliancePlus
    if not (AP and AP.RecipesOf) then return nil end
    local list = AP.RecipesOf(name, guild, prof)
    if not list or #list == 0 then return nil end
    local names = {}
    for i = 1, math.min(#list, 14) do names[#names + 1] = list[i].name end
    return prof .. ": " .. table.concat(names, ", ") .. (#list > 14 and (", and " .. (#list - 14) .. " more") or "")
end

local function render(name, guild, anchor, list, keepPos)
    local f = build()
    local ally = GuildOS.Alliance
    local AP = GuildOS.AlliancePlus
    name = short(name)
    current, currentList, X.anchor = { name = name, guild = guild }, list, anchor
    if not keepPos then recipeFor = nil end

    local info = (ally and ally:SpeakerInfo(name)) or {}
    local row = directoryRow(name, guild or info.guild)
    guild = info.guild or (row and row.guild) or guild
    current.guild = guild
    local class = info.class or (row and row.class)
    local cr, cg, cb = GuildOS:GetClassColor(class)

    -- header
    f.accent:SetColorTexture(cr, cg, cb, 0.9)
    f.name:SetText(name); f.name:SetTextColor(cr, cg, cb)
    local gh = guild and ally and ally.GuildColorHex and ally.GuildColorHex(guild) or "bbbbbb"
    local badges = badgesFor(name, guild, row, info)
    f.guild:SetText("|cff" .. gh .. tostring(guild or "") .. "|r" .. (#badges > 0 and ("   " .. table.concat(badges, "  ")) or ""))
    local coords = CLASS_ICON_TCOORDS and class and CLASS_ICON_TCOORDS[class]
    if coords then
        f.icon:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
        f.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        f.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    local bits = {}
    local lvl = info.level or (row and row.level)
    if lvl and lvl > 0 then bits[#bits + 1] = tostring(lvl) end
    if class then bits[#bits + 1] = class end
    if info.spec then bits[#bits + 1] = info.spec end
    f.sub:SetText(table.concat(bits, "  \194\183  "))

    -- online / last seen (1)
    local online, seen
    if info.own then online, seen = ownSeen(name) end
    if online == nil then online = row and row.online or false end
    if online then
        f.status:SetText(colored(C.ok, "\226\151\143 Online now"))
    elseif info.own then
        f.status:SetText(colored(C.textDim, "\226\151\143 Offline" .. (seen and (", last seen " .. seen) or "")))
    else
        f.status:SetText(colored(C.textDim, "\226\151\143 Not seen online") .. colored(C.textDim, "  (only OutlawOS users show)"))
    end

    -- details
    local lines = {}
    local rank = (row and row.rank) or info.rank
    if rank and rank ~= "" then lines[#lines + 1] = colored(C.label, "Rank") .. "  " .. rank end
    local ilvl
    if info.own and GuildOS.db and GuildOS.db.members then
        local key = GuildOS:GetPlayerKey(name, GetRealmName())
        local m = GuildOS.db.members[key]
        if m and (tonumber(m.avgIlvl) or 0) > 0 then ilvl = tonumber(m.avgIlvl) end
    end
    if ilvl then lines[#lines + 1] = colored(C.label, "Item level") .. "  " .. math.floor(ilvl) end
    local mainName = info.main or (row and row.main)
    if mainName and mainName ~= "" then lines[#lines + 1] = "Alt of " .. mainName end
    for _, l in ipairs(raidLines(name)) do lines[#lines + 1] = l end
    local y = 90
    f.body:ClearAllPoints(); f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -y); f.body:SetWidth(IW)
    f.body:SetText(table.concat(lines, "\n"))
    y = y + (#lines > 0 and ((f.body:GetStringHeight() or 14) + 8) or 0)
    f.body:SetShown(#lines > 0)

    -- profession chips
    local profs = info.professions
    if (not profs or #profs == 0) and row and row.profs then
        profs = {}
        for _, p in ipairs(row.profs) do profs[#profs + 1] = { n = p } end
    end
    local ci, cx, cy = 0, 12, y
    local function addChip(text, onClick, active, tip)
        ci = ci + 1
        local b = chip(ci)
        b.fs:SetText(text)
        local w = math.ceil((b.fs:GetStringWidth() or 40)) + 16
        if cx + w > W - 12 then cx = 12; cy = cy + 24 end
        b:SetWidth(w)
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", f, "TOPLEFT", cx, -cy)
        local c = active and C.gold or C.lineHi
        b:SetBackdropColor(0.12, 0.13, 0.18, 1); b:SetBackdropBorderColor(c.r, c.g, c.b, 1)
        b.tip = tip
        b:SetScript("OnClick", onClick)
        b:Show()
        cx = cx + w + 4
    end
    local haveRecipes = false
    if profs and #profs > 0 then
        for _, p in ipairs(profs) do
            local label = L and L[p.n or "?"] or (p.n or "?")
            local txt = label .. (p.r and (" " .. p.r) or "")
            local can = (not info.own) and AP and AP.RecipesOf and (AP.RecipesOf(name, guild, p.n) or {})[1] ~= nil
            haveRecipes = haveRecipes or can
            addChip(txt, function()
                if not can then return end
                recipeFor = (recipeFor ~= p.n) and p.n or nil
                render(name, guild, anchor, list, true)
            end, recipeFor == p.n, can and "Click for the recipes the alliance has for this profession" or nil)
        end
        y = cy + 26
    end
    for i = ci + 1, #chips do chips[i]:Hide() end

    -- recipes of the chosen profession
    local rtxt = recipeFor and recipesText(name, guild, recipeFor) or nil
    f.recipes:ClearAllPoints(); f.recipes:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -y); f.recipes:SetWidth(IW)
    f.recipes:SetText(rtxt or ""); f.recipes:SetShown(rtxt ~= nil)
    if rtxt then y = y + (f.recipes:GetStringHeight() or 12) + 6 end

    -- attunements as a line of tags
    local att = info.attunements or (row and row.atts)
    local atxt
    if att and #att > 0 then atxt = colored(C.label, "Attunements") .. "  " .. table.concat(att, ", ") end
    if (not profs or #profs == 0) and not atxt and #lines == 0 then
        atxt = colored(C.textDim, "Nothing synced for this character yet.")
    end
    f.att:ClearAllPoints(); f.att:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -y); f.att:SetWidth(IW)
    f.att:SetText(atxt or ""); f.att:SetShown(atxt ~= nil)
    if atxt then y = y + (f.att:GetStringHeight() or 12) + 8 end

    -- actions
    local me = short(GuildOS.Compat.PlayerName() or ""):lower()
    local isMe = name:lower() == me
    f.whisper:ClearAllPoints(); f.whisper:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -y)
    f.invite:ClearAllPoints(); f.invite:SetPoint("LEFT", f.whisper, "RIGHT", 6, 0)
    f.sheet:ClearAllPoints(); f.sheet:SetPoint("LEFT", f.invite, "RIGHT", 6, 0)
    f.copy:ClearAllPoints(); f.copy:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(y + 26))
    f.mute:ClearAllPoints(); f.mute:SetPoint("LEFT", f.copy, "RIGHT", 6, 0)
    f.ban:ClearAllPoints(); f.ban:SetPoint("LEFT", f.mute, "RIGHT", 6, 0)
    y = y + 54

    f.whisper:SetScript("OnClick", function()
        if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. ((GuildOS.WhisperTarget and GuildOS:WhisperTarget(name)) or name) .. " ") end
    end)
    on(f.whisper, not isMe)

    -- Invite: say why it is greyed (8)
    local why
    if isMe then why = "That is you."
    elseif (UnitInParty and UnitInParty(name)) or (UnitInRaid and UnitInRaid(name)) then why = "Already in your group."
    elseif IsInGroup and IsInGroup() and UnitIsGroupLeader and not UnitIsGroupLeader("player") and not (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) then why = "Only the group leader can invite."
    elseif info.own and online == false then why = "Offline: invites only reach someone who is online." end
    on(f.invite, why == nil)
    f.invite:SetScript("OnClick", function()
        if GuildOS.Compat.InviteUnit then GuildOS.Compat.InviteUnit(name) end
    end)

    f.sheet:SetShown(info.own == true)
    f.sheet:SetScript("OnClick", function()
        local record = GuildOS:GetMemberRecord(name)
        if record and GuildOS.ShowMemberDetail then
            f:Hide(); GuildOS:ShowMemberDetail(record)
        else
            GuildOS:Print("Could not load that character's sheet.")
        end
    end)

    f.copy:SetScript("OnClick", function()
        local PX = GuildOS.AlliancePlusUI
        if PX and PX.copyBox then PX.copyBox(name) end
    end)

    local muted = AP and AP.IsMuted and AP.IsMuted(name)
    f.mute.label:SetText(muted and "Unmute" or "Mute")
    on(f.mute, (not isMe) and AP ~= nil)
    f.mute:SetScript("OnClick", function()
        if not AP then return end
        if AP.IsMuted(name) then AP.Unmute(name) else AP.Mute(name); GuildOS:Print(name .. " is muted in the alliance chat. Unmute from the card or Tools > Muted.") end
        render(name, guild, anchor, list, true)
    end)

    local chat = GuildOS.AllianceChat
    local canModerate = ally and ally:CanAdminister() and info.own ~= true and chat and chat.CanModerate and chat:CanModerate()
    f.ban:SetShown(canModerate and true or false)
    f.ban:SetScript("OnClick", function()
        GuildOS:ShowDialog("GUILDOS_ALLY_BAN",
            string.format("Ban %s from the alliance channel? They cannot rejoin until unbanned.", name), nil, { name = name })
    end)

    f.why:ClearAllPoints(); f.why:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -y); f.why:SetWidth(IW)
    f.why:SetText(why or ""); f.why:SetShown(why ~= nil)
    if why then y = y + 14 end

    -- Prev / Next (10)
    local idx
    if list then
        for i, it in ipairs(list) do if short(it.name):lower() == name:lower() then idx = i break end end
    end
    on(f.prev, idx ~= nil and idx > 1)
    on(f.next, idx ~= nil and idx < #list)
    f.prev:SetShown(list ~= nil and idx ~= nil); f.next:SetShown(list ~= nil and idx ~= nil)
    f.pin.label:SetText(pinned and "Pinned" or "Pin"); f.pin:SetWidth(pinned and 52 or 38)

    f:SetHeight(y + 12)

    -- Where it sits: where you last dragged it, else beside what you clicked (9)
    if not keepPos or not f:IsShown() then
        f:ClearAllPoints()
        local pos = GuildOS.db and GuildOS.db.allyCardPos
        if pos and pos.p then
            f:SetPoint(pos.p, UIParent, pos.rp or pos.p, pos.x or 0, pos.y or 0)
        elseif anchor then
            f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 12, 8)
        else
            f:SetPoint("CENTER")
        end
    end
    f:Show(); f:Raise()
end

-- Walk the list the card was opened from.
function X.Step(dir)
    if not (current and currentList) then return end
    for i, it in ipairs(currentList) do
        if short(it.name):lower() == current.name:lower() then
            local nxt = currentList[i + dir]
            if nxt then render(nxt.name, nxt.guild, X.anchor, currentList, true) end
            return
        end
    end
end

function X.Show(name, guild, anchor, list)
    render(name, guild, anchor, list, false)
end

-- Take over from the old card; if the new one ever fails, the old one is used.
local oldShow = GuildOS.ShowAllyCard
function GuildOS:ShowAllyCard(name, guild, anchor, list)
    local ok, err = pcall(X.Show, name, guild, anchor, list)
    if not ok then
        GuildOS:Print("Player card error: " .. tostring(err))
        if oldShow then return oldShow(self, name, guild, anchor) end
    end
end
