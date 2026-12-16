----------------------------------------------------------------------
-- OutlawOS - Ban list watch for your group (2.04.00)
-- When someone on the guild ban list is in your party or raid, you get one private line in chat (officers see the reason).
-- Once per person every 10 minutes. Turn it off in Settings ("Warn me when a banned player is in my group").
----------------------------------------------------------------------
local GW = {}
GuildOS.GroupWatch = GW
GW.seen = {}
local COOLDOWN = 600

local function stOff()
    local st = GuildOS.db and GuildOS.db.settings
    return st and st.banGroupOff
end

function GW:Scan()
    if stOff() then return end
    local BL = GuildOS.BanList
    if not (BL and BL.IsBanned and IsInGroup and IsInGroup()) then return end
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local raid = IsInRaid and IsInRaid()
    local t = (GetTime and GetTime()) or 0
    for i = 1, n do
        local unit = raid and ("raid" .. i) or ("party" .. i)
        if (raid or i < n) and UnitExists and UnitExists(unit) then
            local ok, key = pcall(function()
                local name, realm = GuildOS.Compat.UnitIdentity(unit)
                return name and GuildOS:GetPlayerKey(name, realm)
            end)
            if ok and key and BL:IsBanned(key) then
                local last = GW.seen[key]
                if not last or t - last > COOLDOWN then
                    GW.seen[key] = t
                    local e = BL:Get(key)
                    local who = key:match("^([^-]+)") or key
                    if GuildOS:IsOfficer() and e then
                        GuildOS:Print("|cffFF4444Ban list:|r " .. who .. " is in your group. Reason: " .. tostring(e.reason or "?") .. " (banned by " .. tostring(e.author or "?") .. ").")
                    else
                        GuildOS:Print("|cffFF4444Heads up:|r " .. who .. " is on the guild's ban list. Ask an officer before you group up.")
                    end
                end
            end
        end
    end
end

local ev = CreateFrame("Frame")
local pending = false
local function schedule()
    if pending or not (C_Timer and C_Timer.After) then return end
    pending = true
    C_Timer.After(2.5, function() pending = false; pcall(GW.Scan, GW) end)
end
if GuildOS.Compat and GuildOS.Compat.RegisterEvent then
    GuildOS.Compat.RegisterEvent(ev, "GROUP_ROSTER_UPDATE")
else
    ev:RegisterEvent("GROUP_ROSTER_UPDATE")
end
ev:SetScript("OnEvent", function() schedule() end)
