----------------------------------------------------------------------
-- OutlawOS - Marks reports (2.01.00)
-- Read-only summaries worked out from the shared ledger: a member's crate history and pity, the guild's crate
-- board, a member's week, and (for officers) how many Marks are out there. Nothing here writes to the ledger.
-- Shown from the Reports button in the Shop window, /outlawos marks report [history|board|week|circ], and the
-- Admin page. Each function returns lines of text; every one is wrapped so a bad record can never break the Shop.
----------------------------------------------------------------------
local M = GuildOS.Marks
if not M then return end

local DAY = 86400
local function now() return (GetServerTime and GetServerTime()) or time() end
local function pcalled(fn, ...)
    local ok, r = pcall(fn, ...)
    if ok and type(r) == "table" then return r end
    return { "|cffff8888This report could not be worked out: " .. tostring(r) .. "|r" }
end

local RANK_NAME = { "common", "uncommon", "rare", "epic", "legendary" }
local RANK_COL = { "|cff9d9d9d", "|cff1eff00", "|cff0070dd", "|cffa335ee", "|cffff8000" }
local function rankOf(prize) return (M.RARITY_RANK and M.RARITY_RANK[M:PrizeRarity(prize)]) or 1 end
local function coloured(prize)
    local r = rankOf(prize)
    return (RANK_COL[r] or "") .. M:PrizeName(prize) .. "|r"
end
local function proper(f) return (M.Proper and M:Proper(f)) or tostring(f) end
local function crateName(t) return (M.CRATES[t] and M.CRATES[t].name) or ("Crate " .. tostring(t)) end
local function famOf(name) return M:Fam(name or M:MyFam() or "") end

-- A member's last crates, with their pity counts and totals.
function M:CrateHistoryLines(name, limit)
    return pcalled(function()
        local f = famOf(name)
        local a = f and self:Calc().fam[f]
        if not a then return { "No crate history yet." } end
        local out, list = {}, a.crates or {}
        local tally, voucher = { 0, 0, 0, 0, 0 }, 0
        for _, c in ipairs(list) do
            local r = rankOf(c.prize)
            tally[r] = tally[r] + 1
            voucher = voucher + (c.gold or 0)
        end
        out[#out + 1] = "|cffffd070" .. proper(f) .. "|r: " .. #list .. " crate" .. (#list == 1 and "" or "s") .. " opened"
        if #list > 0 then
            out[#out + 1] = "Common " .. tally[1] .. "   Uncommon " .. tally[2] .. "   Rare " .. tally[3] .. "   Epic " .. tally[4] .. "   Legendary " .. tally[5]
            if voucher > 0 then out[#out + 1] = "Gold vouchers won: " .. self:GoldText(voucher) end
        end
        local parts = {}
        for t = 1, #self.CRATES do
            local need = self:PityNeed(t)
            local have = math.min(need, (a.pityT and a.pityT[t]) or 0)
            parts[#parts + 1] = crateName(t):gsub(" crate", "") .. " " .. have .. "/" .. need
        end
        out[#out + 1] = "Pity (at the full count the next crate of that kind is Rare or better): " .. table.concat(parts, ",  ")
        out[#out + 1] = " "
        local n = 0
        for i = #list, 1, -1 do
            local c = list[i]
            n = n + 1
            if n > (limit or 25) then break end
            out[#out + 1] = date("%d %b %H:%M", c.at) .. "   " .. crateName(c.tier) .. "   " .. coloured(c.prize)
                .. (c.gold and ("   + " .. self:GoldText(c.gold) .. " voucher") or "") .. (c.from and ("   (gift from " .. proper(c.from) .. ")") or "")
        end
        if #list > (limit or 25) then out[#out + 1] = "|cff9fb0c8...and " .. (#list - (limit or 25)) .. " older.|r" end
        return out
    end)
end

-- The guild's crate board over `days` (nil = everything the ledger still holds).
function M:CrateBoardLines(days)
    return pcalled(function()
        local since = days and (now() - days * DAY) or 0
        local rows, totalCrates, totalEpic, totalLeg = {}, 0, 0, 0
        for f, a in pairs(self:Calc().fam) do
            local r = { f = f, n = 0, epic = 0, leg = 0, gold = 0 }
            for _, c in ipairs(a.crates or {}) do
                if c.at >= since then
                    local rk = rankOf(c.prize)
                    r.n = r.n + 1
                    if rk >= 4 then r.epic = r.epic + 1 end
                    if rk >= 5 then r.leg = r.leg + 1 end
                    r.gold = r.gold + (c.gold or 0)
                end
            end
            if r.n > 0 then rows[#rows + 1] = r; totalCrates = totalCrates + r.n; totalEpic = totalEpic + r.epic; totalLeg = totalLeg + r.leg end
        end
        local out = { "|cffffd070Crate board|r  -  " .. (days and ("last " .. days .. " days") or "all time") }
        if #rows == 0 then out[#out + 1] = "No crates opened in that time."; return out end
        out[#out + 1] = totalCrates .. " crates opened by " .. #rows .. (#rows == 1 and " member" or " members") .. ".  Epic or better: " .. totalEpic .. ".  Legendary: " .. totalLeg .. "."
        local function top(title, key, minN, fmt)
            local list = {}
            for _, r in ipairs(rows) do
                local v = key(r)
                if v and v > 0 and r.n >= (minN or 1) then list[#list + 1] = { r = r, v = v } end
            end
            table.sort(list, function(x, y) if x.v ~= y.v then return x.v > y.v end return x.r.f < y.r.f end)
            out[#out + 1] = " "
            out[#out + 1] = "|cffffd070" .. title .. "|r"
            if #list == 0 then out[#out + 1] = "   nobody yet"; return end
            for i = 1, math.min(5, #list) do out[#out + 1] = "   " .. i .. ". " .. proper(list[i].r.f) .. "  -  " .. fmt(list[i]) end
        end
        top("Most crates opened", function(r) return r.n end, 1, function(x) return x.v end)
        top("Most Legendary finds", function(r) return r.leg end, 1, function(x) return x.v end)
        top("Luckiest (Epic or better per crate, at least 5 crates)", function(r) return r.epic / r.n end, 5,
            function(x) return string.format("%d%%  (%d of %d)", math.floor(x.v * 100 + 0.5), x.r.epic, x.r.n) end)
        top("Biggest gold vouchers won", function(r) return r.gold end, 1, function(x) return M:GoldText(x.v) end)
        return out
    end)
end

-- A member's last seven days: what came in, what went out, crates, and where they stand this month.
function M:WeekSummaryLines(name)
    return pcalled(function()
        local f = famOf(name)
        local since = now() - 7 * DAY
        local rows = self:HistoryRows(name or f)
        local gain, spend, n, crates = 0, 0, 0, 0
        local top, topAmt = nil, 0
        for _, r in ipairs(rows or {}) do
            if r.at and r.at >= since and not r.void then
                local d = tonumber(r.delta) or 0
                n = n + 1
                if d > 0 then gain = gain + d; if d > topAmt then top, topAmt = r.text, d end else spend = spend - d end
                if tostring(r.text or ""):lower():find("crate") and d < 0 then crates = crates + 1 end
            end
        end
        local a = f and self:Calc().fam[f]
        local out = { "|cffffd070" .. proper(f or "You") .. "|r  -  the last 7 days" }
        out[#out + 1] = "Marks in: +" .. gain .. "     Marks out: -" .. spend .. "     Entries: " .. n
        out[#out + 1] = "Balance now: " .. tostring(self:Balance(name or f))
        if top then out[#out + 1] = "Best day-to-day gain: " .. tostring(top) .. " (+" .. topAmt .. ")" end
        local opened = 0
        for _, c in ipairs((a and a.crates) or {}) do if c.at >= since then opened = opened + 1 end end
        out[#out + 1] = "Crates opened: " .. opened
        local rank, g = self:LadderRank()
        if rank then out[#out + 1] = "Season ladder: #" .. rank .. " this month (+" .. g .. " Notoriety)" end
        return out
    end)
end

-- Officers: how many Marks are held, who holds them, and how fast they are spent.
function M:CirculationLines()
    return pcalled(function()
        local total, holders, list, spent7, spent30, earnedAll = 0, 0, {}, 0, 0, 0
        local t = now()
        for f, a in pairs(self:Calc().fam) do
            local b = self:Balance(f) or 0
            if b > 0 then total = total + b; holders = holders + 1; list[#list + 1] = { f = f, b = b } end
            for _, e in ipairs(a.history or {}) do
                if e.at and (e.amt or 0) > 0 and (e.k == "buy" or e.k == "cdrop" and false) then
                    if t - e.at <= 7 * DAY then spent7 = spent7 + e.amt end
                    if t - e.at <= 30 * DAY then spent30 = spent30 + e.amt end
                end
            end
            earnedAll = earnedAll + ((self.Earned and self:Earned(f)) or 0)
        end
        table.sort(list, function(x, y) if x.b ~= y.b then return x.b > y.b end return x.f < y.f end)
        local out = { "|cffffd070Marks in circulation|r" }
        out[#out + 1] = "Held now: " .. total .. " Marks across " .. holders .. " members (average " .. (holders > 0 and math.floor(total / holders + 0.5) or 0) .. ")"
        if #list > 0 then out[#out + 1] = "Median holder: " .. list[math.ceil(#list / 2)].b end
        out[#out + 1] = "Spent in the Shop: " .. spent7 .. " in the last 7 days, " .. spent30 .. " in the last 30"
        out[#out + 1] = "Earned from Notoriety and mentoring, all time: " .. earnedAll
        out[#out + 1] = " "
        out[#out + 1] = "|cffffd070Biggest balances|r"
        for i = 1, math.min(8, #list) do out[#out + 1] = "   " .. i .. ". " .. proper(list[i].f) .. "  -  " .. list[i].b end
        if #list > 0 and total > 0 then
            local topShare = 0
            for i = 1, math.min(5, #list) do topShare = topShare + list[i].b end
            out[#out + 1] = " "
            out[#out + 1] = "The top 5 hold " .. math.floor(topShare * 100 / total + 0.5) .. "% of all Marks."
        end
        return out
    end)
end

-- Officer integrity check (2.04.00): totals plus a short fingerprint officers can compare by eye.
function M:IntegrityLines()
    return pcalled(function()
        local fams, held, neg, shards, crates = {}, 0, 0, 0, 0
        for f, a in pairs(self:Calc().fam) do
            local b = self:Balance(f) or 0
            local sh = a.shards or 0
            fams[#fams + 1] = f .. ":" .. b .. ":" .. sh .. ":" .. (a.crates and #a.crates or 0)
            if b < 0 or sh < 0 then neg = neg + 1 end
            held = held + math.max(0, b); shards = shards + math.max(0, sh)
            crates = crates + (a.crates and #a.crates or 0)
        end
        table.sort(fams)
        local h = 5381
        local str = table.concat(fams, "|")
        for i = 1, #str do h = (h * 33 + str:byte(i)) % 4294967296 end
        return { "|cffffd070Marks check|r",
            "Members with a record: " .. #fams,
            "Marks held: " .. held .. "   Shards held: " .. shards .. "   Crates opened: " .. crates,
            "Negative balances: " .. neg .. (neg > 0 and "  (look into these)" or "  (none)"),
            "Fingerprint: " .. string.format("%08X", h) .. "  (two officers who see the same data get the same code)" }
    end)
end

-- One entry point for the Reports button and the slash command.
M.REPORTS = {
    { id = "history", label = "My crate history and pity" },
    { id = "week", label = "My last 7 days" },
    { id = "board", label = "Guild crate board (30 days)" },
    { id = "boardall", label = "Guild crate board (all time)" },
}
function M:ReportLines(id, name)
    if id == "history" then return self:CrateHistoryLines(name)
    elseif id == "week" then return self:WeekSummaryLines(name)
    elseif id == "board" then return self:CrateBoardLines(30)
    elseif id == "boardall" then return self:CrateBoardLines(nil)
    elseif id == "circ" then return self:CirculationLines() end
    return { "Unknown report." }
end
