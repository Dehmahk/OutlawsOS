----------------------------------------------------------------------
-- OutlawOS - Sunday Raffle prize mail drafts (2.01.00)
-- For each winner of the latest draw whose prize is not marked paid: a mail subject and a short in-game letter in the
-- guild's voice, first names only, with the prize in it. Shown in a copy box (select all, copy, paste into the mail).
--   /outlawos raffle mail          all unpaid winners        /outlawos raffle mail all   every winner
----------------------------------------------------------------------
local RM = {}
GuildOS.RaffleMail = RM

local PLACE = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th" }

local function prizeText(g)
    g = tonumber(g) or 0
    if g <= 0 then return "a small prize" end
    if g >= 1 then
        local whole = math.floor(g)
        local s = math.floor((g - whole) * 100 + 0.5)
        return whole .. "g" .. (s > 0 and (" " .. s .. "s") or "")
    end
    return math.floor(g * 100 + 0.5) .. "s"
end

-- A few openings, so a row of mails does not read the same. Each stays well under the 500-character mail limit.
local TEMPLATES = {
    function(first, place, prize)
        return "Sunday Raffle: you won!",
            "Dear " .. first .. ",\n\nThe cards fell your way this Sunday. You took " .. place .. " place in the Outlaw Raffle, and the guild's coffers owe you " .. prize .. ". It is in this mail.\n\nSpend it somewhere dodgy.\n\n- The Eastern Kingdoms Outlaws"
    end,
    function(first, place, prize)
        return "Your raffle winnings",
            "Hey " .. first .. ",\n\nThe lantern light caught your name: " .. place .. " place in this week's raffle. Here is " .. prize .. ", with the guild's compliments.\n\nSee you on the next bounty!\n\n- The Eastern Kingdoms Outlaws"
    end,
    function(first, place, prize)
        return "A Sunday Raffle win",
            first .. ",\n\nOne of the lucky few this week: " .. place .. " place, worth " .. prize .. ". Every Outlaw clear earns an entry, so keep clearing the board.\n\nLuck stays with the bold.\n\n- The Eastern Kingdoms Outlaws"
    end,
}

local function first(name)
    return (tostring(name or ""):match("^([^%s%-]+)")) or "friend"
end

-- list of { place, name, first, prize, subject, body, paid }
function RM:Drafts(includePaid)
    local E = GuildOS.EKO
    local r = E and E.Raffle and E:Raffle()
    local list = (r and r.last and r.last.winners) or {}
    local paid = (r and r.last and r.last.paid) or {}
    local out = {}
    for i, w in ipairs(list) do
        local isPaid = paid[tostring(i)] and true or false
        if type(w) == "table" and w.name and (includePaid or not isPaid) and (tonumber(w.prize) or 0) > 0 then
            local fn = TEMPLATES[((i - 1) % #TEMPLATES) + 1]
            local subject, body = fn(first(w.name), PLACE[i] or (i .. "th"), prizeText(w.prize))
            out[#out + 1] = { place = i, name = w.name, first = first(w.name), prize = prizeText(w.prize), subject = subject, body = body, paid = isPaid }
        end
    end
    return out
end

function RM:Show(includePaid)
    local drafts = self:Drafts(includePaid)
    if #drafts == 0 then
        GuildOS:Print(includePaid and "No raffle winners to write to yet." or "No unpaid raffle winners. Use '/outlawos raffle mail all' to include paid ones.")
        return
    end
    local parts = {}
    for _, d in ipairs(drafts) do
        parts[#parts + 1] = "=== " .. d.place .. ": " .. d.name .. " - " .. d.prize .. (d.paid and " (marked paid)" or "") .. " ===\nTo: " .. d.name ..
            "\nSubject: " .. d.subject .. "\n\n" .. d.body
    end
    local text = table.concat(parts, "\n\n")
    if GuildOS.ShowExportPopup then GuildOS:ShowExportPopup("Raffle prize mail", text)
    else for _, l in ipairs({ strsplit("\n", text) }) do GuildOS:Print(l) end end
end
