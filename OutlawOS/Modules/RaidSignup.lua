----------------------------------------------------------------------
-- OutlawOS - Raid sign-up (EKO patch)
-- One guild-wide "Sign up for raids" screen, for the weeks before the cores have leaders. A member picks
-- a role, the days and times they can make, and a note; everyone sees the list and which days suit most
-- people. Each member's own client sends their entry on the "raidsign" sync domain, and the entry is
-- filed under the name of whoever sent it, so nobody can sign another player up.
----------------------------------------------------------------------
local RS = {}
GuildOS.RaidSignup = RS

local C = GuildOS.Colors
local WHITE8 = "Interface\\Buttons\\WHITE8x8"

RS.DAYS  = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
RS.TIMES = { "Morning", "Afternoon", "Evening", "Late night" }   -- bits 1, 2, 4, 8 (server time of the guild: Eastern)
RS.ROLE_ORDER = { "tank", "healer", "mdps", "rdps" }
local PRUNE_AFTER = 45 * 86400

local function now() return GetServerTime and GetServerTime() or time() end
local function short(n) return (tostring(n or ""):match("^([^-]+)")) or "" end

local function store()
    local db = GuildOS.db
    if not db then return nil end
    db.raidSignup = db.raidSignup or {}
    return db.raidSignup
end

local function bitList(mask, names)
    local out = {}
    for i = 1, #names do
        if math.floor((mask or 0) / 2 ^ (i - 1)) % 2 == 1 then out[#out + 1] = names[i] end
    end
    return out
end
function RS:HasBit(mask, i) return math.floor((mask or 0) / 2 ^ (i - 1)) % 2 == 1 end
function RS:DaysText(mask)
    local n = #bitList(mask, RS.DAYS)
    if n == 7 then return "Any day" end
    if n == 0 then return "-" end
    return table.concat(bitList(mask, RS.DAYS), " ")
end
function RS:TimesText(mask)
    local n = #bitList(mask, RS.TIMES)
    if n == 4 then return "Any time" end
    if n == 0 then return "-" end
    local short4 = { "AM", "Afternoon", "Evening", "Late" }
    return table.concat(bitList(mask, short4), "/")
end

-- A clean entry from whatever came over the wire, or nil.
local function clean(e, name)
    if type(e) ~= "table" or type(name) ~= "string" or name == "" then return nil end
    local rev = tonumber(e.rev)
    if not rev or rev <= 0 or rev > now() + 3600 then return nil end
    local out = { name = name, rev = rev }
    if e.removed then out.removed = true; return out end
    out.role = (e.role == "tank" or e.role == "healer" or e.role == "mdps" or e.role == "rdps") and e.role or "rdps"
    out.class = type(e.class) == "string" and e.class:sub(1, 16):upper() or nil
    out.spec = type(e.spec) == "string" and e.spec:gsub("[|%c]", ""):sub(1, 20) or ""
    out.note = type(e.note) == "string" and e.note:gsub("[|%c]", ""):sub(1, 60) or ""
    out.days = math.max(0, math.min(127, math.floor(tonumber(e.days) or 0)))
    out.times = math.max(0, math.min(15, math.floor(tonumber(e.times) or 0)))
    out.ilvl = math.max(0, math.min(999, math.floor(tonumber(e.ilvl) or 0)))
    out.level = math.max(0, math.min(100, math.floor(tonumber(e.level) or 0)))
    return out
end

local function changed()
    if RS.frame and RS.frame:IsShown() and RS.Refresh then GuildOS:SafeCall(function() RS:Refresh() end) end
    if GuildOS.DashboardRefresh then GuildOS:SafeCall(GuildOS.DashboardRefresh) end
end

local function put(e)
    local s = store()
    if not s or not e then return false end
    local cur = s[e.name]
    if cur and (cur.rev or 0) >= e.rev then return false end
    s[e.name] = e
    return true
end

function RS:Mine()
    local s = store()
    local e = s and s[short(UnitName("player"))]
    if e and not e.removed then return e end
    return nil
end

-- Everyone who is signed up, name order.
function RS:List()
    local s, out = store(), {}
    for _, e in pairs(s or {}) do
        if not e.removed then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Day counts, role counts and the total.
function RS:Summary()
    local days, roles, total = {}, { tank = 0, healer = 0, mdps = 0, rdps = 0 }, 0
    for i = 1, 7 do days[i] = 0 end
    for _, e in ipairs(self:List()) do
        total = total + 1
        roles[e.role] = (roles[e.role] or 0) + 1
        for i = 1, 7 do if self:HasBit(e.days, i) then days[i] = days[i] + 1 end end
    end
    return days, roles, total
end

-- The days that suit the most people, best first ("Sat 14, Fri 12, Sun 11").
function RS:BestDays(n)
    local days = self:Summary()
    local order = {}
    for i = 1, 7 do if days[i] > 0 then order[#order + 1] = i end end
    table.sort(order, function(a, b) if days[a] ~= days[b] then return days[a] > days[b] end return a < b end)
    local out = {}
    for i = 1, math.min(n or 3, #order) do out[#out + 1] = string.format("%s %d", RS.DAYS[order[i]], days[order[i]]) end
    return table.concat(out, ", ")
end

-- This character's own details, to fill the form: class, level, equipped item level, a spec name if known.
function RS:Me()
    local _, cls = UnitClass("player")
    local ilvl = 0
    if GetAverageItemLevel then
        local ok, _, eq = pcall(GetAverageItemLevel)
        if ok and tonumber(eq) then ilvl = math.floor(tonumber(eq)) end
    end
    local spec = ""
    pcall(function()
        local key = GuildOS:GetPlayerKey(UnitName("player"), GetRealmName())
        local lbl = GuildOS.SpecChecker and GuildOS.SpecChecker:GetSpecLabel(key)
        if type(lbl) == "string" and not lbl:find("|", 1, true) then spec = lbl:sub(1, 20) end
    end)
    return cls, UnitLevel("player") or 0, ilvl, spec
end

local function publish(action, data, prio)
    if GuildOS.SyncService then GuildOS.SyncService:Publish("raidsign", action, data, { priority = prio or "NORMAL" }) end
end

-- Save this character's sign-up and send it to the guild.
function RS:Save(f)
    local cls, level, ilvl = self:Me()
    local e = clean({
        rev = now(), role = f.role, class = cls, spec = f.specBox and f.specBox:GetText() or "",
        note = f.noteBox and f.noteBox:GetText() or "", days = f.days or 0, times = f.times or 0,
        ilvl = ilvl, level = level,
    }, short(UnitName("player")))
    if not e then return false end
    put(e)
    publish("set", { e = e })
    changed()
    return true
end

function RS:Remove()
    local name = short(UnitName("player"))
    local e = { name = name, rev = now(), removed = true }
    put(e)
    publish("set", { e = e })
    changed()
end

-- One line per signed-up character, to paste into Discord.
function RS:CopyText()
    local lines = { "Raid sign-ups (" .. #self:List() .. ")" }
    local CM = GuildOS.CoreManager
    for _, e in ipairs(self:List()) do
        local role = CM and CM.ROLE_LABELS and CM.ROLE_LABELS[e.role] or e.role
        local cls = e.class and ((e.class:sub(1, 1) .. e.class:sub(2):lower())) or "?"
        lines[#lines + 1] = string.format("%s - %s%s - %s - %s - %s%s%s", e.name, cls,
            (e.spec ~= "" and (" " .. e.spec) or ""), role, self:DaysText(e.days), self:TimesText(e.times),
            e.ilvl > 0 and (" - ilvl " .. e.ilvl) or "", e.note ~= "" and (" - " .. e.note) or "")
    end
    local best = self:BestDays(3)
    if best ~= "" then lines[#lines + 1] = "Best days: " .. best end
    return table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- Sync
----------------------------------------------------------------------
local askedAt = {}
local function isResponder(name)
    local CM = GuildOS.CoreManager
    return GuildOS:IsOfficerByName(name) or (CM and CM.IsRaidLeaderByName and CM:IsRaidLeaderByName(name)) or false
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.raidsign = true
    GuildOS.SyncService:On("raidsign", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" then return end
        local who = short(sender)
        if who == "" then return end
        local act = env.act
        if act == "set" then
            -- Filed under the sender's own name, whatever the entry says.
            local e = clean(d.e, who)
            if e and put(e) then changed() end
        elseif act == "ans" then
            if not isResponder(sender) or type(d.list) ~= "table" then return end
            local any = false
            for i = 1, math.min(#d.list, 12) do
                local row = d.list[i]
                if type(row) == "table" then
                    local e = clean(row, type(row.name) == "string" and row.name:sub(1, 24) or nil)
                    if e and short(e.name) == e.name and put(e) then any = true end
                end
            end
            if any then changed() end
        elseif act == "ask" then
            if not isResponder(UnitName("player")) then return end
            local me = short(UnitName("player"))
            if who == me then return end
            local t = GetTime and GetTime() or 0
            if askedAt[who] and t - askedAt[who] < 60 then return end
            askedAt[who] = t
            local since = tonumber(d.since) or 0
            C_Timer.After(1 + math.random() * 7, function()
                GuildOS:SafeCall(function()
                    local s, newer = store(), {}
                    for _, e in pairs(s or {}) do
                        if (e.rev or 0) > since then newer[#newer + 1] = e end
                    end
                    table.sort(newer, function(a, b) return a.rev < b.rev end)
                    local batch, n = {}, 0
                    local function flush()
                        if #batch == 0 then return end
                        local out = batch
                        n = n + 1
                        C_Timer.After((n - 1) * 1.5, function() publish("ans", { list = out }, "BULK") end)
                        batch = {}
                    end
                    for i = 1, math.min(#newer, 120) do
                        batch[#batch + 1] = newer[i]
                        if #batch >= 8 then flush() end
                    end
                    flush()
                end)
            end)
        end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(30, function()
        GuildOS:SafeCall(function()
            local s = store()
            if not s or not IsInGuild() then return end
            local newest = 0
            local cut = now() - PRUNE_AFTER
            for k, e in pairs(s) do
                if (e.rev or 0) < cut then s[k] = nil elseif e.rev > newest then newest = e.rev end
            end
            publish("ask", { since = newest }, "NORMAL")
        end)
    end)
    -- Send this character's own entry again, so the ones who were offline when it was made get it.
    C_Timer.After(75 + math.random() * 40, function()
        GuildOS:SafeCall(function()
            local mine = RS:Mine()
            if mine then publish("set", { e = mine }, "BULK") end
        end)
    end)
end)

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local FRAME_W, FRAME_H = 600, 660
local ROW_H = 20

local function toggle(parent, label, w, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    b.lbl = b:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(b.lbl, 10)
    b.lbl:SetPoint("CENTER")
    b.lbl:SetText(label)
    b:SetSize(w, 20)
    b:SetScript("OnClick", onClick)
    function b:SetOn(on)
        if on then
            self:SetBackdropColor(C.gold.r * 0.45, C.gold.g * 0.4, C.gold.b * 0.15, 1)
            self:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 1)
            self.lbl:SetTextColor(1, 1, 1)
        else
            self:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
            self:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
            self.lbl:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        end
    end
    b:SetOn(false)
    return b
end

local function edit(parent, w, maxLetters)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
    box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
    box:SetBackdropBorderColor(C.lineHi.r, C.lineHi.g, C.lineHi.b, 1)
    box:SetSize(w, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters)
    box:SetTextInsets(6, 6, 0, 0)
    GuildOS:ApplyFont(box, 11)
    box:SetTextColor(C.text.r, C.text.g, C.text.b)
    box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    return box
end

local function build()
    local UI = GuildOS.UI
    local f = CreateFrame("Frame", "GuildOSRaidSignupFrame", UIParent, "BackdropTemplate")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
    UI:StylePopup(f)
    f:Hide()
    table.insert(UISpecialFrames, "GuildOSRaidSignupFrame")

    local title = UI:CreateTitle(f, "Sign up for raids", 14)
    title:SetPoint("TOPLEFT", 12, -9)
    local line = UI:CreateSeparator(f)
    line:SetPoint("TOPLEFT", 2, -30)
    line:SetPoint("TOPRIGHT", -2, -30)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -6, -5)
    close:SetScript("OnClick", function() f:Hide() end)

    local function label(text, x, y)
        local fs = f:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(fs, 10)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
        fs:SetText(text)
        return fs
    end

    f.intro = label("One list for the whole guild until the raid cores have leaders. Tell us when you can raid.", 12, -40)
    f.intro:SetWidth(FRAME_W - 24); f.intro:SetJustifyH("LEFT")

    -- Who you are on this character.
    f.me = label("", 12, -60)

    -- Role
    label("Role", 12, -86)
    f.roleBtns = {}
    local CM = GuildOS.CoreManager
    local _, cls = UnitClass("player")
    local roles = CM and CM:RolesFor(cls) or { "mdps" }
    if #roles == 0 then roles = { "mdps" } end
    local x = 90
    for _, role in ipairs(roles) do
        local b = toggle(f, CM and CM.ROLE_LABELS[role] or role, 80, function()
            f.role = role
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", x, -83)
        f.roleBtns[role] = b
        x = x + 86
    end

    -- Spec and gear
    label("Spec", 12, -114)
    f.specBox = edit(f, 170, 20)
    f.specBox:SetPoint("TOPLEFT", 90, -110)
    f.gear = label("", 280, -114)

    -- Days
    label("Days", 12, -144)
    f.dayBtns = {}
    for i, d in ipairs(RS.DAYS) do
        local b = toggle(f, d, 56, function()
            f.days = RS:HasBit(f.days or 0, i) and (f.days - 2 ^ (i - 1)) or ((f.days or 0) + 2 ^ (i - 1))
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", 90 + (i - 1) * 62, -141)
        f.dayBtns[i] = b
    end
    local allDays = toggle(f, "Every day", 80, function()
        f.days = (f.days == 127) and 0 or 127
        RS:Refresh()
    end)
    allDays:SetPoint("TOPLEFT", 90, -166)
    f.allDays = allDays

    -- Times
    label("Time (ET)", 12, -196)
    f.timeBtns = {}
    local tx = 90
    for i, t in ipairs(RS.TIMES) do
        local b = toggle(f, t, 100, function()
            f.times = RS:HasBit(f.times or 0, i) and (f.times - 2 ^ (i - 1)) or ((f.times or 0) + 2 ^ (i - 1))
            RS:Refresh()
        end)
        b:SetPoint("TOPLEFT", tx, -193)
        f.timeBtns[i] = b
        tx = tx + 106
    end
    f.timeHint = label("Morning is before noon, afternoon noon to 5, evening 5 to 10, late night after 10.", 90, -218)
    f.timeHint:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)

    -- Notes
    label("Notes", 12, -246)
    f.noteBox = edit(f, FRAME_W - 110, 60)
    f.noteBox:SetPoint("TOPLEFT", 90, -242)

    -- Save
    f.save = UI:CreateButton(f, "Save my sign-up", 140, 26)
    f.save:SetPoint("TOPLEFT", 90, -274)
    if UI.SetButtonVariant then UI:SetButtonVariant(f.save, "primary") end
    f.save:SetScript("OnClick", function()
        if (f.days or 0) == 0 or (f.times or 0) == 0 then
            f.status:SetText("Pick at least one day and one time first.")
            f.status:SetTextColor(C.warn and C.warn.r or 1, C.warn and C.warn.g or 0.6, C.warn and C.warn.b or 0.3)
            return
        end
        if RS:Save(f) then
            f.status:SetText("Saved. The guild can see it now.")
            f.status:SetTextColor(C.ok.r, C.ok.g, C.ok.b)
        end
    end)
    f.remove = UI:CreateButton(f, "Remove me", 100, 26)
    f.remove:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
    f.remove:SetScript("OnClick", function()
        RS:Remove()
        f.status:SetText("You are off the list.")
        f.status:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
    end)
    f.status = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(f.status, 10)
    f.status:SetPoint("LEFT", f.remove, "RIGHT", 10, 0)
    f.status:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)

    -- Summary
    local sep = UI:CreateSeparator(f)
    sep:SetPoint("TOPLEFT", 2, -312)
    sep:SetPoint("TOPRIGHT", -2, -312)
    f.sumTitle = label("WHO IS SIGNED UP", 12, -320)
    f.sumTitle:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
    f.sum1 = label("", 12, -338)
    f.sum2 = label("", 12, -354)
    f.sum1:SetTextColor(C.text.r, C.text.g, C.text.b)
    f.sum2:SetTextColor(C.text.r, C.text.g, C.text.b)

    -- Column heads
    local heads = { { "NAME", 12 }, { "CLASS / SPEC", 112 }, { "ROLE", 252 }, { "DAYS", 312 }, { "TIME", 462 }, { "ILVL", 548 } }
    for _, h in ipairs(heads) do
        local fs = label(h[1], h[2], -376)
        fs:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
    end

    local scroll = CreateFrame("ScrollFrame", "GuildOSRaidSignupScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -392)
    scroll:SetPoint("BOTTOMRIGHT", -26, 44)
    UI:SkinScrollBar(scroll, "GuildOSRaidSignupScroll")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(FRAME_W - 40)
    content:SetHeight(1)
    scroll:SetScrollChild(content)
    UI:BindScrollChildWidth(scroll, content, 4)
    f.content = content
    f.rows = {}

    f.copy = UI:CreateButton(f, "Copy list", 100, 24)
    f.copy:SetPoint("BOTTOMLEFT", 12, 12)
    f.copy:SetScript("OnClick", function()
        if GuildOS.EKO and GuildOS.EKO.TextPopup then
            GuildOS.EKO:TextPopup("Raid sign-ups", "Select all and copy to paste into Discord.", RS:CopyText())
        end
    end)
    f.count = f:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(f.count, 10)
    f.count:SetPoint("BOTTOMRIGHT", -14, 18)
    f.count:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
    return f
end

local function row(f, i)
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, f.content)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
    r:EnableMouse(true)
    local function cell(x, w, just)
        local fs = r:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(fs, 10)
        fs:SetPoint("LEFT", x, 0)
        fs:SetWidth(w)
        fs:SetJustifyH(just or "LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    r.name, r.cls, r.role = cell(4, 98), cell(104, 140), cell(244, 56)
    r.days, r.times, r.ilvl = cell(304, 146), cell(454, 84), cell(540, 32, "RIGHT")
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
    r:SetScript("OnEnter", function(s)
        local e = s.entry
        if not e then return end
        GameTooltip:SetOwner(s, "ANCHOR_CURSOR")
        GameTooltip:AddLine(e.name, 1, 1, 1)
        GameTooltip:AddLine(string.format("Level %d  |  Signed up %s", e.level or 0, date("%b %d", e.rev)), 0.7, 0.7, 0.7)
        if e.note ~= "" then GameTooltip:AddLine(e.note, 1, 0.9, 0.6, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.rows[i] = r
    return r
end

function RS:Refresh()
    local f = self.frame
    if not f then return end
    -- The form
    for role, b in pairs(f.roleBtns) do b:SetOn(f.role == role) end
    for i, b in ipairs(f.dayBtns) do b:SetOn(self:HasBit(f.days or 0, i)) end
    for i, b in ipairs(f.timeBtns) do b:SetOn(self:HasBit(f.times or 0, i)) end
    f.allDays:SetOn((f.days or 0) == 127)
    local cls, level, ilvl = self:Me()
    local cname = cls and (cls:sub(1, 1) .. cls:sub(2):lower()) or "?"
    f.me:SetText(string.format("%s, level %d %s", UnitName("player") or "", level or 0, cname))
    f.gear:SetText(ilvl > 0 and string.format("Item level %d (filled in from your gear)", ilvl) or "")
    f.remove:SetEnabled(self:Mine() ~= nil)

    -- The summary
    local days, roles, total = self:Summary()
    local CM = GuildOS.CoreManager
    local bits = {}
    for _, r in ipairs(self.ROLE_ORDER) do
        bits[#bits + 1] = string.format("%s %d", CM and CM.ROLE_LABELS[r] or r, roles[r] or 0)
    end
    f.sum1:SetText(string.format("%d signed up  -  %s", total, table.concat(bits, "   ")))
    local best = self:BestDays(3)
    local perDay = {}
    for i = 1, 7 do perDay[#perDay + 1] = string.format("%s %d", self.DAYS[i], days[i]) end
    f.sum2:SetText((best ~= "" and ("Best days: " .. best .. "   |   ") or "") .. table.concat(perDay, "  "))

    -- The list
    local list = self:List()
    for i, e in ipairs(list) do
        local r = row(f, i)
        r.entry = e
        local cr, cg, cb = 0.8, 0.8, 0.8
        if e.class and GuildOS.GetClassColor then cr, cg, cb = GuildOS:GetClassColor(e.class) end
        r.name:SetText(e.name); r.name:SetTextColor(cr, cg, cb)
        r.cls:SetText(((e.class and (e.class:sub(1, 1) .. e.class:sub(2):lower())) or "?") .. (e.spec ~= "" and (" " .. e.spec) or ""))
        r.cls:SetTextColor(C.text.r, C.text.g, C.text.b)
        local rc = CM and CM.ROLE_COLORS and CM.ROLE_COLORS[e.role]
        r.role:SetText(CM and CM.ROLE_LABELS[e.role] or e.role)
        if rc then r.role:SetTextColor(rc.r, rc.g, rc.b) end
        r.days:SetText(self:DaysText(e.days)); r.days:SetTextColor(C.text.r, C.text.g, C.text.b)
        r.times:SetText(self:TimesText(e.times)); r.times:SetTextColor(C.text.r, C.text.g, C.text.b)
        r.ilvl:SetText(e.ilvl > 0 and tostring(e.ilvl) or "-"); r.ilvl:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        r:Show()
    end
    for i = #list + 1, #f.rows do f.rows[i]:Hide(); f.rows[i].entry = nil end
    f.content:SetHeight(math.max(1, #list * ROW_H))
    f.count:SetText(#list == 0 and "Nobody has signed up yet." or "")
end

function GuildOS:ShowRaidSignupFrame()
    local f = RS.frame
    if not f then f = build(); RS.frame = f end
    -- Fill the form from this character's own entry, or sensible starting values.
    local mine = RS:Mine()
    local cls, _, _, spec = RS:Me()
    local CM = GuildOS.CoreManager
    if mine then
        f.role, f.days, f.times = mine.role, mine.days, mine.times
        f.specBox:SetText(mine.spec or ""); f.noteBox:SetText(mine.note or "")
    else
        local roles = CM and CM:RolesFor(cls) or {}
        f.role = (CM and CM:DefaultRole(cls)) or roles[1] or "mdps"
        if not (CM and CM.CLASS_ROLES[cls] and CM.CLASS_ROLES[cls][f.role]) then f.role = roles[1] or f.role end
        f.days, f.times = 0, 0
        f.specBox:SetText(spec or ""); f.noteBox:SetText("")
    end
    f.status:SetText("")
    RS:Refresh()
    f:Show(); f:Raise()
end
