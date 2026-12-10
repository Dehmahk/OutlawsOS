----------------------------------------------------------------------
-- OutlawOS - Controllers (1.51.66)
--
-- OutlawOS never takes a controller's input for itself (see UI/Window.lua and UI/AFKScreen.lua). What it adds:
--   ConsolePort   when ConsolePort is loaded, every OutlawOS window is added to its interface cursor, so a
--                 controller player can move between OutlawOS buttons the way they do in the rest of the game.
--                 Windows are made as they are first opened, so the scan runs every few seconds, out of combat.
--   Key bindings  Key Bindings > AddOns > OutlawOS: open or close OutlawOS (as before), and the loot roll popup's
--                 first answer, second answer and Pass. Any key or controller button can be bound to them, in
--                 WoW's own Key Bindings or a controller addon's, so a roll mid-fight is one press.
--   Forever's own Gamepad UI has a virtual cursor that already clicks any addon button; nothing is needed for it.
----------------------------------------------------------------------
local G = {}
GuildOS.Gamepad = G

BINDING_NAME_GUILDOS_ROLL1 = "Loot roll: first answer (Main Spec)"
BINDING_NAME_GUILDOS_ROLL2 = "Loot roll: second answer (Off Spec)"
BINDING_NAME_GUILDOS_ROLLPASS = "Loot roll: Pass"

-- Frames the cursor must never be sent to: full-screen or display-only.
G.SKIP = {
    OutlawOSAFKFrame = true, ChehulNetAlertBanner = true, GuildOSRaidHUD = true, GuildOSGuildBankBar = true,
    GuildOSGuildBankSellBar = true, GuildOSObserverFrame = true,
}
G.added = {}

local function consolePort()
    local CP = _G.ConsolePort
    return (type(CP) == "table" and type(CP.AddInterfaceCursorFrame) == "function") and CP or nil
end

function G:Scan()
    local CP = consolePort()
    if not CP or (InCombatLockdown and InCombatLockdown()) then return end
    for _, f in ipairs({ UIParent:GetChildren() }) do
        local n = f.GetName and f:GetName()
        if n and not self.added[n] and not self.SKIP[n] and (n:find("^GuildOS") or n:find("^OutlawOS"))
            and f.IsMouseEnabled and f:IsMouseEnabled() then
            local ok = pcall(CP.AddInterfaceCursorFrame, CP, f)
            self.added[n] = ok and true or "failed"
        end
    end
end

-- The bound keys, as the player would read them ("PAD1", "Shift-F"...)
local function keyOf(action)
    local k = GetBindingKey and GetBindingKey(action)
    return k and (GetBindingText and GetBindingText(k, "KEY_") or k) or nil
end

function G:RollHint(popup)
    local a, b, p = keyOf("GUILDOS_ROLL1"), keyOf("GUILDOS_ROLL2"), keyOf("GUILDOS_ROLLPASS")
    if not (a or b or p) then return nil end
    local parts = {}
    if a then parts[#parts + 1] = a .. ": first answer" end
    if b then parts[#parts + 1] = b .. ": second" end
    if p then parts[#parts + 1] = p .. ": Pass" end
    return "Keys: " .. table.concat(parts, "   ")
end

-- A binding pressed: the open roll popup's answer `i` ("pass" for Pass). Nothing happens with no popup open.
function G:Roll(i)
    local f = _G.GuildOSRollPopup
    if not (f and f:IsShown()) then return end
    local b = (i == "pass") and f.passBtn or (f.answerBtns and f.answerBtns[i])
    if b and b:IsShown() and b:IsEnabled() then b:Click() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(5, function() pcall(G.Scan, G) end)
    if C_Timer.NewTicker then C_Timer.NewTicker(3, function() if consolePort() then pcall(G.Scan, G) end end) end
end)
