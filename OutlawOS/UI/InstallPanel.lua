----------------------------------------------------------------------
-- Guild OS - Inner Circle > People > Install OutlawOS
-- Every guildmate who is not on OutlawOS, with a Whisper button. Online members come first; a switch shows the
-- offline ones too. "Not on OutlawOS" means no OutlawOS check-in in the last EKO.PATCH_RECENT_DAYS days (the same
-- rule the Install check uses). A member the guild's addon sync shows on GuildOS is marked "On GuildOS".
----------------------------------------------------------------------
local I = {}
GuildOS.InstallCheck = I

local WHITE = "Interface\\Buttons\\WHITE8x8"
local IVORY = { 0.93, 0.90, 0.83 }
local SOFT  = { 0.66, 0.63, 0.57 }
local GREEN = { 0.45, 0.85, 0.45 }
local GOLD  = { 0.95, 0.80, 0.50 }
local CREAM = { 0.98, 0.94, 0.85 }

local function artOn() return GuildOS.Art and GuildOS.Art.Active and GuildOS.Art.Active() and true or false end

local function fs(parent, s, size, col, kind, justify)
    local f = parent:CreateFontString(nil, "OVERLAY")
    if artOn() then GuildOS.Art.SetSerif(f, (size or 13) + (kind and 2 or 1), "", kind or "serif")
    else GuildOS:ApplyFont(f, size or 13) end
    local c = col or IVORY
    f:SetTextColor(c[1], c[2], c[3]); f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.9)
    f:SetJustifyH(justify or "LEFT"); f:SetJustifyV("TOP")
    f:SetText(s or "")
    return f
end

local function classColored(m, name)
    local hex = (GuildOS.GetClassColorHex and m and m.class) and GuildOS:GetClassColorHex(m.class) or "ffffff"
    if type(hex) ~= "string" or #hex ~= 6 then hex = "ffffff" end
    return "|cff" .. hex .. (name or "?") .. "|r"
end

-- The members who are not on OutlawOS, online first. Each: { name, full, m, online, guildos, rank }.
function I:Missing(includeOffline)
    local E = GuildOS.EKO
    local out = {}
    if not E or not E.Roster then return out end
    local me = (UnitName("player") or ""):match("^([^%-]+)") or ""
    for name, m in pairs(E:Roster()) do
        local onOutlaw = E.OutlawVersionFor and E:OutlawVersionFor(name) ~= nil
        if not onOutlaw and name ~= me and (includeOffline or m.online) then
            local mem = E.MemberRecord and E:MemberRecord(name, m.full)
            out[#out + 1] = { name = name, full = m.full or name, m = m, online = m.online and true or false,
                guildos = (mem and mem.addonVersion) and true or false, rank = m.rank or "" }
        end
    end
    table.sort(out, function(a, b)
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    return out
end

function I:BuildSub(panel)
    local UI = GuildOS.UI
    local scroll, child = UI:CreateScrollFrame(panel, "GuildOSInstallScroll")
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    if UI.BindScrollChildWidth then UI:BindScrollChildWidth(scroll, child) end
    local st = { offline = false }
    local refresh

    local function typingIn()
        local fo = GetCurrentKeyboardFocus and GetCurrentKeyboardFocus()
        if not fo or not fo.IsObjectType or not fo:IsObjectType("EditBox") then return false end
        local p = fo
        while p do if p == panel then return true end; p = p.GetParent and p:GetParent() or nil end
        return false
    end

    local function button(parent, label, w, x, y, onClick, rightAnchor)
        local b = UI:CreateButton(parent, label, w, 24)
        b:SetPoint(rightAnchor and "TOPRIGHT" or "TOPLEFT", x, -y)
        b:SetScript("OnClick", onClick)
        if artOn() then pcall(GuildOS.Art.Face, b, "ld_btn_dark", 14, { 0.96, 0.92, 0.82 }) end
        return b
    end

    refresh = function()
        if typingIn() then return end
        for _, c in pairs({ child:GetChildren() }) do c:Hide(); c:SetParent(nil) end
        local width = math.max(560, (child:GetWidth() or 0) > 1 and child:GetWidth() or 900) - 16
        local y = 8

        local head = CreateFrame("Frame", nil, child)
        head:SetPoint("TOPLEFT", 0, 0); head:SetPoint("TOPRIGHT", 0, 0); head:SetHeight(78)
        local t = fs(head, "INSTALL OUTLAWOS", 22, { 0.96, 0.88, 0.70 }, "serifBold"); t:SetPoint("TOPLEFT", 12, -y)
        local list = I:Missing(st.offline)
        local onl = 0
        for _, r in ipairs(list) do if r.online then onl = onl + 1 end end
        local sub = fs(head, string.format("Guildmates not on OutlawOS: %d shown, %d online now. Whisper them the install link.", #list, onl), 12, SOFT)
        sub:SetPoint("TOPLEFT", 14, -(y + 32)); sub:SetWidth(width - 20); sub:SetWordWrap(true)
        button(head, st.offline and "Online only" or "Show offline too", 170, -12, 40, function()
            st.offline = not st.offline; refresh()
        end, true)
        y = y + 72

        local card = CreateFrame("Frame", nil, child, "BackdropTemplate")
        card:SetPoint("TOPLEFT", 8, -y); card:SetPoint("TOPRIGHT", -8, -y)
        card:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        card:SetBackdropColor(0.04, 0.06, 0.11, 0.88); card:SetBackdropBorderColor(0.72, 0.55, 0.25, 0.9)
        local cy = 10

        if #list == 0 then
            fs(card, st.offline and "Everyone in the guild is on OutlawOS." or "Nobody online is missing OutlawOS. Show offline too to see the rest.", 13, SOFT, nil):SetPoint("TOPLEFT", 14, -cy)
            cy = cy + 30
        end
        for i, r in ipairs(list) do
            local row = CreateFrame("Frame", nil, card)
            row:SetPoint("TOPLEFT", 10, -cy); row:SetPoint("TOPRIGHT", -10, -cy); row:SetHeight(32)
            if i % 2 == 0 then local bg = row:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(1, 1, 1, 0.04); bg:SetAllPoints() end
            local nm = fs(row, classColored(r.m, r.name), 14, IVORY, "serifBold"); nm:SetPoint("TOPLEFT", 6, -8); nm:SetWidth(200); nm:SetWordWrap(false)
            local rk = fs(row, r.rank ~= "" and r.rank or "-", 12, SOFT); rk:SetPoint("TOPLEFT", 220, -10); rk:SetWidth(160); rk:SetWordWrap(false)
            local st2 = fs(row, r.online and "online" or "offline", 12, r.online and GREEN or SOFT); st2:SetPoint("TOPLEFT", 390, -10)
            local ad = fs(row, r.guildos and "On GuildOS" or "No addon", 12, r.guildos and GOLD or SOFT); ad:SetPoint("TOPLEFT", 470, -10)
            button(row, "Whisper", 100, -6, 4, function()
                if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. r.full .. " ") end
            end, true)
            cy = cy + 34
        end
        card:SetHeight(cy + 8)
        y = y + cy + 8 + 12
        child:SetHeight(y + 16)
    end

    panel:HookScript("OnShow", function() GuildOS:SafeCall(refresh) end)
    return refresh
end
