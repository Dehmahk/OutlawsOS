----------------------------------------------------------------------
-- OutlawOS - Message templates (2.04.00)
-- Ready-made mail and chat drafts for officers. The guild keeps a few; officers can change them or add their own, and the officers
-- share the changes. A draft opens in a copy box with {name}, {first}, {me}, {guild} and {date} filled in.
--   /outlawos template                 list
--   /outlawos template show <name> [player]    open it filled in for that player
--   /outlawos template edit <name>     change or add one (officers)
--   /outlawos template del <name>      go back to the built-in one, or remove yours (officers)
----------------------------------------------------------------------
local T = {}
GuildOS.Templates = T
local KIND = "tmpl"
T.MAX_TEXT, T.MAX_NAMES = 900, 14

T.DEFAULTS = {
    welcome = "Hi {first}, welcome to {guild}! We are glad to have you. Join us in guild chat any time, ask if you need a hand with a dungeon or a profession, and check the Discord for the raid calendar. - {me}",
    inactive = "Hi {first}, it is {me} from {guild}. We have not seen you online in a while and wanted to check you are alright. Come say hello when you can, your spot is still here.",
    trial = "Hi {first}, {me} from {guild}. Just checking in on how your trial is going. Is there anything we can help with, or anything you would like to see more of? Let us know.",
    thanks = "Thank you for coming to raid with us, {first}. It was a great night and we are glad you were there. - {me}, {guild}",
    event = "Hi {first}! {guild} is running an event soon. Check the calendar in OutlawOS or the Discord for the time, and bring a friend. - {me}",
}
T.ORDER = { "welcome", "inactive", "trial", "thanks", "event" }

local function EKO() return GuildOS.EKO end

function T:Custom()
    local E = EKO()
    local d = E and E.GetShared and E:GetShared(KIND)
    return type(d) == "table" and d or {}
end
function T:Names()
    local seen, out = {}, {}
    for _, k in ipairs(T.ORDER) do seen[k] = true; out[#out + 1] = k end
    local extra = {}
    for k, v in pairs(self:Custom()) do if not seen[k] and type(v) == "string" and v ~= "" then extra[#extra + 1] = k end end
    table.sort(extra)
    for _, k in ipairs(extra) do out[#out + 1] = k end
    return out
end
function T:Get(name)
    name = tostring(name or ""):lower()
    local c = self:Custom()[name]
    if type(c) == "string" and c ~= "" then return c, true end
    return T.DEFAULTS[name], false
end
function T:Fill(text, who)
    who = strtrim(tostring(who or ""))
    local nm = who:match("^([^-]+)") or who
    local first = nm ~= "" and (nm:sub(1, 1):upper() .. nm:sub(2)) or "friend"
    local me = (UnitName and UnitName("player")) or "an officer"
    local guild = (GetGuildInfo and GetGuildInfo("player")) or "the guild"
    local map = { name = nm ~= "" and nm or "friend", first = first, me = me, guild = guild, date = date("%d %b %Y") }
    return (text:gsub("{(%a+)}", function(k) return map[k] end))
end
function T:Set(name, text)
    if not GuildOS:IsOfficer() then return false, "Only officers can change templates." end
    name = tostring(name or ""):lower():gsub("[^%w]", "")
    if name == "" or #name > 16 then return false, "Give it a short name (letters and numbers, 16 at most)." end
    text = strtrim(text or "")
    if text == "" then return false, "Paste the text first." end
    if #text > T.MAX_TEXT then return false, "That is too long (" .. T.MAX_TEXT .. " characters at most)." end
    local E = EKO()
    if not (E and E.SetShared) then return false, "OutlawOS is still loading." end
    local map, n = {}, 0
    for k, v in pairs(self:Custom()) do map[k] = v; n = n + 1 end
    if not map[name] and n >= T.MAX_NAMES then return false, "That is the most templates the officers can share (" .. T.MAX_NAMES .. ")." end
    map[name] = text
    E:SetShared(KIND, map, "NORMAL")
    return true, "Saved template '" .. name .. "'."
end
function T:Del(name)
    if not GuildOS:IsOfficer() then return false, "Only officers can change templates." end
    name = tostring(name or ""):lower()
    local E = EKO()
    local map, had = {}, false
    for k, v in pairs(self:Custom()) do if k == name then had = true else map[k] = v end end
    if not had then return false, "Nothing of yours is saved under that name." end
    E:SetShared(KIND, map, "NORMAL")
    return true, T.DEFAULTS[name] and ("Template '" .. name .. "' is back to the built-in text.") or ("Removed template '" .. name .. "'.")
end
function T:Show(name, who)
    local text = self:Get(name)
    if not text then GuildOS:Print("No template called '" .. tostring(name) .. "'. /outlawos template lists them."); return end
    GuildOS:ShowExportPopup("Template: " .. name .. ((who and who ~= "") and (" for " .. who) or ""), self:Fill(text, who))
end
function T:Edit(name)
    if not GuildOS:IsOfficer() then GuildOS:Print("Only officers can change templates."); return end
    local cur = name and self:Get(name) or ""
    if not GuildOS.TextEditor then return end
    GuildOS.TextEditor:Open{ title = "Template", name = "Name:", nameText = name or "", text = cur or "", max = T.MAX_TEXT,
        hint = "Use {first}, {name}, {me}, {guild} and {date}. Officers share what you save.", button = "Save template",
        onSave = function(nm, text) local ok, msg = T:Set(nm, text); if ok then GuildOS:Print(msg) end return ok, msg end }
end
function T:List()
    GuildOS:Print("Templates (/outlawos template show <name> [player]):")
    local custom = self:Custom()
    for _, k in ipairs(self:Names()) do
        GuildOS:Print("  |cffFFD700" .. k .. "|r" .. (custom[k] and "  (edited by officers)" or ""))
    end
end
function T:Command(rest)
    rest = strtrim(rest or "")
    local sub, arg = rest:match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    if sub == "" or sub == "list" then self:List()
    elseif sub == "show" then
        local name, who = arg:match("^(%S+)%s*(.-)$")
        if not name then self:List() else self:Show(name:lower(), who) end
    elseif sub == "edit" or sub == "new" then self:Edit(arg ~= "" and arg:lower() or nil)
    elseif sub == "del" or sub == "delete" or sub == "reset" then
        local ok, msg = self:Del(arg); GuildOS:Print(tostring(msg))
    else self:List() end
end
