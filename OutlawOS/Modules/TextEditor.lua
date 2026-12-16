----------------------------------------------------------------------
-- OutlawOS - A small paste-and-save window (2.04.00)
-- GuildOS.TextEditor:Open{ title, hint, name = "Label" (optional name box), nameText, text, max, button, onSave = function(name, text) }
-- onSave returns true to close the window, or false and a message to keep it open. Used by the templates, the time capsule and others.
----------------------------------------------------------------------
local TE = {}
GuildOS.TextEditor = TE

function TE:Open(o)
    local UI, C = GuildOS.UI, GuildOS.Colors
    if not (UI and C) then GuildOS:Print("The window is not ready yet. Try again in a moment."); return end
    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "OutlawOSTextEditor", UIParent, "BackdropTemplate")
        f:SetSize(540, 400); f:SetPoint("CENTER")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(f) })
        f:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        UI:StylePopup(f, { closeOnEscape = true })
        f:SetFrameStrata("DIALOG"); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(s) s:StartMoving() end)
        f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
        f.title = UI:CreateTitle(f, "", 15); f.title:SetPoint("TOPLEFT", 16, -14)
        local close = UI:CreateCloseButton(f); close:SetPoint("TOPRIGHT", -8, -8); close:SetScript("OnClick", function() f:Hide() end)
        f.hint = UI:CreateText(f, "", 11, C.dim and C.dim.r or 0.7, C.dim and C.dim.g or 0.7, C.dim and C.dim.b or 0.7)
        f.hint:SetPoint("TOPLEFT", 16, -40); f.hint:SetPoint("TOPRIGHT", -16, -40); f.hint:SetJustifyH("LEFT")
        f.nameLbl = UI:CreateText(f, "", 11, C.text.r, C.text.g, C.text.b); f.nameLbl:SetPoint("TOPLEFT", 16, -86)
        f.nameBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        f.nameBox:SetSize(200, 20); f.nameBox:SetPoint("LEFT", f.nameLbl, "RIGHT", 12, 0); f.nameBox:SetAutoFocus(false)
        local box = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        box:SetPoint("TOPLEFT", 16, -112); box:SetPoint("BOTTOMRIGHT", -16, 52)
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(box) })
        box:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)
        box:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.5)
        box:SetMultiLine(true); GuildOS:ApplyFont(box, 10)
        box:SetTextColor(C.text.r, C.text.g, C.text.b); box:SetTextInsets(6, 6, 6, 6); box:SetAutoFocus(false)
        box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
        f.box = box
        f.go = UI:CreateButton(f, "Save", 160, 26); f.go:SetPoint("BOTTOM", 0, 14)
        f.go:SetScript("OnClick", function()
            local cb = f.onSave
            if not cb then return end
            local ok, msg = cb(f.nameBox:IsShown() and strtrim(f.nameBox:GetText() or "") or nil, box:GetText() or "")
            if ok then f:Hide() elseif msg then GuildOS:Print("|cffFF4444" .. tostring(msg) .. "|r") end
        end)
        self.frame = f
    end
    f.title:SetText(o.title or "Edit")
    f.hint:SetText(o.hint or "")
    f.box:SetMaxLetters(o.max or 2000)
    if o.name then f.nameLbl:SetText(o.name); f.nameLbl:Show(); f.nameBox:Show(); f.nameBox:SetText(o.nameText or "")
    else f.nameLbl:Hide(); f.nameBox:Hide() end
    f.box:SetText(o.text or "")
    f.go:SetText(o.button or "Save")
    f.onSave = o.onSave
    f:Show()
end
