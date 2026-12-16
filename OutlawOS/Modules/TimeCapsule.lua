----------------------------------------------------------------------
-- OutlawOS - Time capsule (2.04.00)
-- Write a note to your future self. It is kept on your own computer (nothing is sent to the guild) and opens by itself the
-- first time you log in after the date you picked.
--   /outlawos capsule             what you have sealed (dates only)
--   /outlawos capsule write [months]    write one (1 to 36 months, default 12)
--   /outlawos capsule open        read the ones that are ready again
----------------------------------------------------------------------
local TC = {}
GuildOS.TimeCapsule = TC
TC.MAX_CHARS, TC.MAX_KEEP = 1500, 12
local MONTH = 30 * 86400
local function now() return (GetServerTime and GetServerTime()) or time() end

function TC:Store()
    local db = GuildOS.db
    if not db then return nil end
    db.capsules = db.capsules or {}
    return db.capsules
end

function TC:Write(text, months)
    local st = self:Store()
    if not st then return false, "OutlawOS is still loading." end
    text = strtrim(text or "")
    if text == "" then return false, "Write something first." end
    if #text > TC.MAX_CHARS then return false, "That is too long (" .. TC.MAX_CHARS .. " characters at most)." end
    months = math.max(1, math.min(36, math.floor(tonumber(months) or 12)))
    if #st >= TC.MAX_KEEP then return false, "You have " .. TC.MAX_KEEP .. " capsules sealed already. Open some first." end
    st[#st + 1] = { text = text, at = now(), reveal = now() + months * MONTH, by = (UnitName and UnitName("player")) or "?" }
    return true, "Sealed. It opens on " .. date("%d %b %Y", st[#st].reveal) .. " (the next time you log in after that)."
end

function TC:Ready()
    local out, t = {}, now()
    for i, c in ipairs(self:Store() or {}) do
        if c.reveal and c.reveal <= t then out[#out + 1] = i end
    end
    return out
end

function TC:Open(all)
    local st = self:Store() or {}
    local lines = {}
    for _, i in ipairs(self:Ready()) do
        local c = st[i]
        if all or not c.seen then
            lines[#lines + 1] = "Written " .. date("%d %b %Y", c.at) .. " by " .. tostring(c.by) .. ":\n" .. c.text
            c.seen = true
        end
    end
    if #lines == 0 then GuildOS:Print("No capsule is ready to open."); return false end
    GuildOS:ShowExportPopup("Your time capsule", table.concat(lines, "\n\n----------\n\n"))
    return true
end

function TC:List()
    local st = self:Store() or {}
    if #st == 0 then GuildOS:Print("No capsules sealed. /outlawos capsule write [months] to write one."); return end
    for i, c in ipairs(st) do
        local ready = c.reveal and c.reveal <= now()
        GuildOS:Print(string.format("  %d. written %s, %s", i, date("%d %b %Y", c.at),
            ready and "|cff73d973ready|r (/outlawos capsule open)" or ("opens " .. date("%d %b %Y", c.reveal))))
    end
end

function TC:Write_UI(months)
    if not GuildOS.TextEditor then return end
    GuildOS.TextEditor:Open{ title = "Time capsule", max = TC.MAX_CHARS, button = "Seal it",
        hint = "A note to your future self. Only you can read it, on your own computer. It opens on its date, " .. (months or 12) .. " months from now.",
        onSave = function(_, text) local ok, msg = TC:Write(text, months); if ok then GuildOS:Print(msg) end return ok, msg end }
end

function TC:Command(rest)
    rest = strtrim(rest or "")
    local sub, arg = rest:match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    if sub == "write" or sub == "new" then self:Write_UI(tonumber(arg))
    elseif sub == "open" then self:Open(true)
    else self:List() end
end

-- On login, a minute after the game settles: open anything that is ready and has not been read.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(75, function()
            local ok = pcall(function()
                for _, i in ipairs(TC:Ready()) do
                    if not TC:Store()[i].seen then TC:Open(false); return end
                end
            end)
        end)
    end
end)
