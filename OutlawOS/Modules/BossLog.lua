----------------------------------------------------------------------
-- OutlawOS - Boss kill log (2.04.00)
-- Your own record of boss kills and wipes, on your computer only (nothing is sent).
--   /outlawos bosslog [days]     summary, default 30 days
----------------------------------------------------------------------
local B = {}
GuildOS.BossLog = B
B.CAP = 500
local function now() return (GetServerTime and GetServerTime()) or time() end

function B:Store()
    if not GuildOS.db then return nil end
    GuildOS.db.bossLog = GuildOS.db.bossLog or {}
    return GuildOS.db.bossLog
end

function B:Add(name, id, kill, size)
    local st = self:Store()
    if not st or not name or name == "" then return end
    local t = now()
    local last = st[#st]
    if last and last.name == name and last.kill == kill and t - last.at < 10 then return end
    local zone = (GetRealZoneText and GetRealZoneText()) or ""
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 1
    st[#st + 1] = { at = t, name = name, id = id, kill = kill and true or false, size = size, zone = zone, n = n }
    while #st > B.CAP do table.remove(st, 1) end
end

function B:Summary(days)
    days = math.max(1, math.min(365, tonumber(days) or 30))
    local st, cut = self:Store() or {}, now() - days * 86400
    local per, order = {}, {}
    for _, e in ipairs(st) do
        if e.at >= cut then
            local r = per[e.name]
            if not r then r = { name = e.name, kills = 0, wipes = 0, last = 0, zone = e.zone }; per[e.name] = r; order[#order + 1] = r end
            if e.kill then r.kills = r.kills + 1 else r.wipes = r.wipes + 1 end
            if e.at > r.last then r.last = e.at end
        end
    end
    table.sort(order, function(a, b) if a.last ~= b.last then return a.last > b.last end return a.name < b.name end)
    local lines = { "Boss log, last " .. days .. " days", "" }
    local k, w = 0, 0
    for _, r in ipairs(order) do
        k = k + r.kills; w = w + r.wipes
        lines[#lines + 1] = string.format("%s: %d kill%s, %d wipe%s  (last %s%s)", r.name, r.kills, r.kills == 1 and "" or "s", r.wipes, r.wipes == 1 and "" or "s",
            date("%d %b", r.last), (r.zone and r.zone ~= "") and (", " .. r.zone) or "")
    end
    if #order == 0 then lines[#lines + 1] = "Nothing recorded yet. Kills and wipes are logged as you fight bosses." end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Total: " .. k .. " kills, " .. w .. " wipes. Kept on this computer only."
    return lines
end

function B:Show(days)
    GuildOS:ShowExportPopup("Boss log", table.concat(self:Summary(days), "\n"))
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ENCOUNTER_END")
ev:RegisterEvent("BOSS_KILL")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
    pcall(function()
        if event == "ENCOUNTER_END" then B:Add(a2, a1, a5 == 1, a4)
        else B:Add(a2, a1, true) end
    end)
end)
