----------------------------------------------------------------------
-- OutlawOS - What's coming (2.04.00)
-- A short list of what is planned or being built, shown with /outlawos roadmap. It ships with each version, so every member
-- sees the same list. Edit the table below when a release goes out. Members who want to weigh in can use /outlawos polls
-- or the guild bulletin; officers can turn a line into a poll.
----------------------------------------------------------------------
local R = {}
GuildOS.Roadmap = R

-- status: "done" (this version), "next" (being built), "planned" (on the list), "idea" (not decided)
R.UPDATED = "16 Dec 2026"
R.ITEMS = {
    { "done",    "Festival crates: a free crate for everyone each festival, and a Festival crate in the Shop while it runs." },
    { "done",    "Command menu (/oos) and shortcuts: /marks, /raffle, /lotw, /away, /holiday." },
    { "done",    "Crate page: pity bars, this week's Featured prize, hover to see what is left, a Shard shop." },
    { "next",    "Guild achievements with titles and small keepsakes." },
    { "next",    "Discord bot commands: your Marks, next event, who is online." },
    { "planned", "Weekly Discord digest of events, top raiders and crate luck." },
    { "planned", "Mobile app: festival crate countdown, stale-data warning and personal stats." },
    { "planned", "Birthday crates on a member's guild anniversary." },
    { "idea",    "Guild goals per festival with a reward for everyone." },
    { "idea",    "Costume contest voting in the Festivals tab." },
}

local MARK = { done = "|cff73d973[done]|r", ["next"] = "|cffFFD700[building]|r", planned = "|cff80b0ff[planned]|r", idea = "|cffb0b0b8[idea]|r" }

function R:Text()
    local out = { "What's coming in OutlawOS (updated " .. R.UPDATED .. ", version " .. tostring(GuildOS.VERSION or "?") .. ")", "" }
    for _, it in ipairs(R.ITEMS) do out[#out + 1] = (MARK[it[1]] or "") .. " " .. it[2] end
    out[#out + 1] = ""
    out[#out + 1] = "Got an idea? Tell an officer, post on the guild bulletin, or start a poll (/outlawos polls)."
    return table.concat(out, "\n")
end
function R:Show()
    GuildOS:ShowExportPopup("What's coming", (self:Text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
end
