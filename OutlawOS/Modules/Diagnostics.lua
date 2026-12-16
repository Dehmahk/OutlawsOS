----------------------------------------------------------------------
-- OutlawOS - Bug report and load times (2.04.00)
--   /outlawos errors report    one copy box with everything an officer or I need to find a problem
--   /outlawos loadtimes        which parts of OutlawOS were slowest to start
----------------------------------------------------------------------
local D = {}
GuildOS.Diagnostics = D
D.ring = {}
local RING = 20

-- Keep the last few chat lines OutlawOS printed, so a report shows what you saw.
local origPrint = GuildOS.Print
if type(origPrint) == "function" then
    GuildOS.Print = function(self, msg, ...)
        local s = tostring(msg or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        D.ring[#D.ring + 1] = s
        if #D.ring > RING then table.remove(D.ring, 1) end
        return origPrint(self, msg, ...)
    end
end

local function strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

function D:Startup()
    local out = {}
    local st = GuildOS.State and GuildOS.State.perf
    if st and st.rows then
        for label, row in pairs(st.rows) do
            local name = label:match("^start (.+)$")
            if name and (row.ms or 0) > 0 then out[#out + 1] = { name = name, ms = row.ms } end
        end
    end
    table.sort(out, function(a, b) if a.ms ~= b.ms then return a.ms > b.ms end return a.name < b.name end)
    return out
end

function D:LoadTimes()
    local list = self:Startup()
    if #list == 0 then GuildOS:Print("No start-up times were recorded this session."); return end
    local total = 0
    for _, e in ipairs(list) do total = total + e.ms end
    GuildOS:Print(string.format("OutlawOS took about %.0f ms to start. Slowest parts:", total))
    for i = 1, math.min(8, #list) do
        GuildOS:Print(string.format("  %2d. %-24s %.1f ms (%d%%)", i, list[i].name, list[i].ms, math.floor(list[i].ms * 100 / math.max(1, total) + 0.5)))
    end
end

function D:Report()
    local lines = {}
    local function add(s) lines[#lines + 1] = s end
    local ver, build, toc = GuildOS.VERSION or "?", "?", "?"
    if GetBuildInfo then local v, b, _, t = GetBuildInfo(); build = tostring(v) .. " (" .. tostring(b) .. ")"; toc = tostring(t) end
    add("OutlawOS bug report")
    add("Version: " .. tostring(ver))
    add("Game: " .. build .. ", interface " .. toc .. ", locale " .. tostring(GetLocale and GetLocale() or "?"))
    add("Player: " .. tostring(UnitName and UnitName("player") or "?") .. ", guild: " .. tostring(GetGuildInfo and GetGuildInfo("player") or "none"))
    add("Officer: " .. tostring(GuildOS.IsOfficer and GuildOS:IsOfficer() or false))
    add("")
    local startup = GuildOS.ListStartupProblems and GuildOS:ListStartupProblems() or {}
    add("Start-up problems: " .. #startup)
    for _, l in ipairs(startup) do add("  " .. strip(l)) end
    local ring = (GuildOS.State and GuildOS.State.errors) or {}
    add("Recent errors: " .. #ring)
    for i = math.max(1, #ring - 9), #ring do add("  " .. strip(ring[i].msg)) end
    add("")
    add("Slowest start-up parts:")
    local s = self:Startup()
    for i = 1, math.min(5, #s) do add(string.format("  %s %.1f ms", s[i].name, s[i].ms)) end
    add("")
    add("Last things OutlawOS said in chat:")
    for _, l in ipairs(self.ring) do add("  " .. l) end
    GuildOS:ShowExportPopup("OutlawOS bug report", table.concat(lines, "\n"))
end
