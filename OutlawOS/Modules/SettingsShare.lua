----------------------------------------------------------------------
-- OutlawOS - Share your settings between characters and computers (2.01.00)
-- Backup/Restore (Modules/Backup.lua) replaces ALL of a guild's data. This copies only the settings page: the
-- switches and numbers in Settings, as a short text string to paste on another account or PC. Nothing else is
-- touched, and what is already set is kept first so it can be undone with /outlawos settings undo.
----------------------------------------------------------------------
local SS = {}
GuildOS.SettingsShare = SS
local L = GuildOS.L or setmetatable({}, { __index = function(_, k) return k end })

local LibSerialize = LibStub("GuildOS-LibSerialize")
local LibDeflate = LibStub("LibDeflate")
local PREFIX = "OOSSET1:"
SS.MAX_BYTES = 20000
-- Never copied: set by onboarding or tied to this character or this guild's sync.
local SKIP = { onboarded = true, minimap = true }

-- Plain values only: booleans, numbers, strings, and small tables of them.
local function plain(v, depth)
    local t = type(v)
    if t == "boolean" or t == "number" then return v end
    if t == "string" then return #v <= 200 and v or nil end
    if t == "table" and (depth or 0) < 3 then
        local out, n = {}, 0
        for k, x in pairs(v) do
            if (type(k) == "string" or type(k) == "number") and n < 60 then
                local c = plain(x, (depth or 0) + 1)
                if c ~= nil then out[k] = c; n = n + 1 end
            end
        end
        return out
    end
    return nil
end

function SS:Export()
    local s = GuildOS.db and GuildOS.db.settings
    if type(s) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(s) do
        if type(k) == "string" and not SKIP[k] then
            local c = plain(v)
            if c ~= nil then out[k] = c end
        end
    end
    local ok, ser = pcall(function() return LibSerialize:Serialize(out) end)
    if not ok or type(ser) ~= "string" then return nil end
    return PREFIX .. LibDeflate:EncodeForPrint(LibDeflate:CompressDeflate(ser))
end

function SS:Decode(text)
    text = strtrim(text or "")
    local payload = text:match("^" .. PREFIX .. "(.+)$")
    if not payload then return nil, "That is not an OutlawOS settings string." end
    if #payload > self.MAX_BYTES * 2 then return nil, "That string is too long to be settings." end
    local compressed = LibDeflate:DecodeForPrint(payload)
    local ser = compressed and LibDeflate:DecompressDeflate(compressed)
    if not ser or #ser > self.MAX_BYTES then return nil, "The string could not be read (is it complete?)." end
    local ok, data = LibSerialize:Deserialize(ser)
    if not ok or type(data) ~= "table" then return nil, "The string could not be read (is it complete?)." end
    return data
end

-- Apply: only keys that are plain values, and for a key already set, only the same kind of value.
function SS:Import(text)
    local data, err = self:Decode(text)
    if not data then return false, err end
    local s = GuildOS.db.settings
    local before = plain(s) or {}
    local n = 0
    for k, v in pairs(data) do
        if type(k) == "string" and not SKIP[k] then
            local c = plain(v)
            if c ~= nil and (s[k] == nil or type(s[k]) == type(c)) then s[k] = c; n = n + 1 end
        end
    end
    GuildOS.db.settingsUndo = before   -- one step back
    return true, n
end

function SS:Undo()
    local u = GuildOS.db and GuildOS.db.settingsUndo
    if type(u) ~= "table" then return false, "Nothing to undo." end
    for k, v in pairs(u) do GuildOS.db.settings[k] = v end
    GuildOS.db.settingsUndo = nil
    return true
end

function SS:ShowExport()
    local str = self:Export()
    if not str then GuildOS:Print("|cffFF4444Could not copy the settings.|r") return end
    if GuildOS.ShowExportPopup then GuildOS:ShowExportPopup("OutlawOS Settings", str)
    else GuildOS:Print(str) end
end

function SS:ShowImport()
    local UI, C = GuildOS.UI, GuildOS.Colors
    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "OutlawOSSettingsImport", UIParent, "BackdropTemplate")
        f:SetSize(460, 260); f:SetPoint("CENTER")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(f) })
        f:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        UI:StylePopup(f, { closeOnEscape = true })
        f:SetFrameStrata("DIALOG"); f:SetMovable(true); f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(s) s:StartMoving() end)
        f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
        local title = UI:CreateTitle(f, "Paste settings", 15); title:SetPoint("TOPLEFT", 16, -14)
        local close = UI:CreateCloseButton(f); close:SetPoint("TOPRIGHT", -8, -8); close:SetScript("OnClick", function() f:Hide() end)
        local note = UI:CreateText(f, "Paste a settings string from /outlawos settings export. Only your Settings page changes, and you can undo it.", 10, C.silver.r, C.silver.g, C.silver.b)
        note:SetPoint("TOPLEFT", 16, -40); note:SetPoint("TOPRIGHT", -16, -40); note:SetJustifyH("LEFT")
        local box = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        box:SetPoint("TOPLEFT", 16, -76); box:SetPoint("BOTTOMRIGHT", -16, 52)
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(box) })
        box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
        box:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.5)
        box:SetMultiLine(true); GuildOS:ApplyFont(box, 10)
        box:SetTextColor(C.text.r, C.text.g, C.text.b); box:SetTextInsets(6, 6, 6, 6); box:SetAutoFocus(false)
        box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
        f.box = box
        local go = UI:CreateButton(f, "Apply settings", 160, 26); go:SetPoint("BOTTOM", 0, 14)
        go:SetScript("OnClick", function()
            local ok, r = SS:Import(box:GetText())
            if ok then
                GuildOS:Print("Settings applied (" .. r .. " set). /reload to see every change. /outlawos settings undo takes it back.")
                f:Hide()
            else GuildOS:Print("|cffFF4444" .. tostring(r) .. "|r") end
        end)
        self.frame = f
    end
    f.box:SetText(""); f:Show()
end
