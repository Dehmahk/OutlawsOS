----------------------------------------------------------------------
-- OutlawOS - Keepsake unlock pop-up
-- A plaque slides down from the top of the screen when you earn a keepsake: the frame glows in the keepsake's
-- rarity colour, its icon sits in the round socket, and a burst of light plays. Click it to close it early.
-- OutlawOS watches your collection (every minute) and shows one for each keepsake that is new to you; the first
-- time it runs it only notes what you already have, so nothing old pops up. /eko ksnew [keepsake id or rarity]
-- previews it.
----------------------------------------------------------------------
local KU = {}
GuildOS.KeepsakeUnlock = KU

local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"
local FRAME = { common = "ks_pop_silver", uncommon = "ks_pop_silver", rare = "ks_pop_blue", epic = "ks_pop_purple", legendary = "ks_pop_orange" }
local W, H = 640, 240
local S = W / 1024                      -- the artwork is 1024 wide
local HOLD, SLIDE, FADE = 7, 0.5, 0.7
local function P(x, y) return x * S, -y * S end

KU.queue = {}

local function build()
    local f = CreateFrame("Frame", "OutlawOSKeepsakeUnlock", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("TOOLTIP"); f:SetFrameLevel(200)
    f:SetPoint("TOP", UIParent, "TOP", 0, -24)
    f:EnableMouse(true)
    f:Hide()
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints(f)
    f.bg:SetTexCoord(0, 1, 0, 0.75)            -- 1024x384 of art inside a 1024x512 file
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(142 * S, 142 * S)
    f.icon:SetPoint("CENTER", f, "TOPLEFT", P(280, 210))
    if f.CreateMaskTexture then
        local ok, mask = pcall(f.CreateMaskTexture, f)
        if ok and mask then
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(f.icon)
            pcall(f.icon.AddMaskTexture, f.icon, mask)
        end
    end
    local Art = GuildOS.Art
    local function fs(size, kind, r, g, b)
        local t = f:CreateFontString(nil, "OVERLAY")
        if Art and Art.SetSerif then Art.SetSerif(t, size, "", kind or "serif") else t:SetFont(STANDARD_TEXT_FONT, size, "") end
        t:SetTextColor(r, g, b); t:SetShadowOffset(1, -1); t:SetShadowColor(0, 0, 0, 1)
        return t
    end
    f.head = fs(13, "serifBold", 0.92, 0.82, 0.55)
    f.head:SetPoint("CENTER", f, "TOPLEFT", P(530, 140)); f.head:SetText("KEEPSAKE UNLOCKED")
    f.name = fs(22, "serifBold", 1, 0.95, 0.8)
    f.name:SetPoint("CENTER", f, "TOPLEFT", P(620, 195)); f.name:SetWidth(262); f.name:SetWordWrap(false)
    f.flavor = fs(11, "italic", 0.78, 0.84, 0.92)
    f.flavor:SetPoint("CENTER", f, "TOPLEFT", P(620, 270)); f.flavor:SetWidth(252); f.flavor:SetJustifyH("CENTER")
    f.rar = fs(11, "serifBold", 1, 1, 1)
    f.rar:SetPoint("CENTER", f, "TOPLEFT", P(742, 318)); f.rar:SetWidth(70)
    f.spark = f:CreateTexture(nil, "OVERLAY")
    f.spark:SetTexture(MEDIA .. "ks_pop_spark"); f.spark:SetBlendMode("ADD")
    f.spark:SetPoint("CENTER", f.icon, "CENTER", 0, 0)
    f:SetScript("OnMouseDown", function(self) if self.t and self.t < SLIDE + HOLD then self.t = SLIDE + HOLD end end)
    f:SetScript("OnUpdate", function(self, dt)
        self.t = (self.t or 0) + dt
        local t = self.t
        local a, y = 1, 0
        if t < SLIDE then
            local k = t / SLIDE
            a = k; y = (1 - k) * (1 - k) * 70
        elseif t > SLIDE + HOLD then
            a = 1 - (t - SLIDE - HOLD) / FADE
            if a <= 0 then self:Hide(); KU:Next(); return end
        end
        self:SetAlpha(math.max(0, math.min(1, a)))
        self:ClearAllPoints(); self:SetPoint("TOP", UIParent, "TOP", 0, -24 + y)
        -- the burst: grows and fades over the first 1.3 seconds after it lands
        local b = (t - 0.25) / 1.3
        if b > 0 and b < 1 then
            local sz = (70 + b * 190) * S * 2
            self.spark:SetSize(sz, sz); self.spark:SetAlpha(1 - b); self.spark:Show()
        else self.spark:Hide() end
    end)
    KU.frame = f
    return f
end

function KU:Next()
    if self.frame and self.frame:IsShown() then return end
    -- Wait for a crate spin to finish; look again in a moment.
    local CO = GuildOS.CrateOpen
    if CO and CO.Spinning and CO.Spinning() then
        if #self.queue > 0 and not self._waiting and C_Timer and C_Timer.After then
            self._waiting = true
            C_Timer.After(0.5, function() self._waiting = nil; self:Next() end)
        end
        return
    end
    local id = table.remove(self.queue, 1)
    if not id then return end
    local K = GuildOS.Keepsakes
    local c = K and K.BY_ID and K.BY_ID[id]
    if not c then return self:Next() end
    local f = self.frame or build()
    local r = c.rarity or "common"
    local rc = K.RARITY[r] or K.RARITY.common
    f.bg:SetTexture(MEDIA .. (FRAME[r] or FRAME.common))
    f.icon:SetTexture(GuildOS.Keepsakes.IconTex(c))
    f.name:SetFont(f.name:GetFont(), 22, "")
    f.name:SetText(c.name)
    local size = 22
    while size > 13 and (f.name:GetStringWidth() or 0) > 262 do size = size - 1; local fnt = f.name:GetFont(); f.name:SetFont(fnt, size, ""); f.name:SetText(c.name) end
    f.flavor:SetText(c.flavor or "")
    f.rar:SetText(rc[5]); f.rar:SetTextColor(rc[1], rc[2], rc[3])
    f.t = 0
    f:SetAlpha(0)
    f:Show()
    if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.LEVELUP or 888) end
end

-- Show one (queued behind any already showing)
function KU:Show(id)
    for _, q in ipairs(self.queue) do if q == id then return end end
    self.queue[#self.queue + 1] = id
    self:Next()
end

----------------------------------------------------------------------
-- Which keepsakes are new to this player
----------------------------------------------------------------------
local function db()
    local e = GuildOS.EKO
    return e and e.DB and e:DB()
end
local function who()
    local K = GuildOS.Keepsakes
    local n = K and K.me and K.me()
    return n and n:lower()
end
function KU:Mark(id)
    local d, w = db(), who()
    if not (d and w) then return end
    d.ksNotified = type(d.ksNotified) == "table" and d.ksNotified or {}
    d.ksNotified[w] = type(d.ksNotified[w]) == "table" and d.ksNotified[w] or {}
    d.ksNotified[w][id] = true
end
-- A keepsake was just handed to me: pop it now, once (the periodic check then finds it already noted).
function KU:Announce(id)
    local d, w = db(), who()
    if not (d and w) then return end
    local seen = type(d.ksNotified) == "table" and d.ksNotified[w]
    if type(seen) ~= "table" then
        -- the first check has not run yet: start the record so older keepsakes stay quiet
        local K = GuildOS.Keepsakes
        local okO, owned = pcall(K.Owned, K, w)
        seen = {}
        if okO and type(owned) == "table" then for oid in pairs(owned) do seen[oid] = true end end
        seen[id] = nil
        d.ksNotified = type(d.ksNotified) == "table" and d.ksNotified or {}
        d.ksNotified[w] = seen
    end
    if seen[id] then return end
    seen[id] = true
    self:Show(id)
end
function KU:Check()
    local K = GuildOS.Keepsakes
    local d, w = db(), who()
    if not (K and d and w and K.Owned) then return end
    local ok, owned = pcall(K.Owned, K, w)
    if not ok or type(owned) ~= "table" then return end
    d.ksNotified = type(d.ksNotified) == "table" and d.ksNotified or {}
    local seen = d.ksNotified[w]
    if type(seen) ~= "table" then
        -- first run: note what is already owned, show nothing old
        seen = {}
        for id in pairs(owned) do seen[id] = true end
        d.ksNotified[w] = seen
        return
    end
    local n, names = 0, {}
    for id in pairs(owned) do
        if not seen[id] and K.BY_ID[id] then
            seen[id] = true
            n = n + 1
            if #names < 3 then names[#names + 1] = K.BY_ID[id].name end
            if n <= 6 then self:Show(id) end
        end
    end
    -- the first check after login also says it in the "since you were away" line
    if not self._said then
        self._said = true
        if n > 0 and GuildOS.CatchUp then
            GuildOS:CatchUp("You earned " .. n .. " new keepsake" .. (n == 1 and "" or "s") .. ": " .. table.concat(names, ", ") .. (n > #names and (" and " .. (n - #names) .. " more") or ""))
        end
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    if not C_Timer then return end
    C_Timer.After(45, function()
        pcall(KU.Check, KU)
        if C_Timer.NewTicker then GuildOS.Compat.NewIdleTicker(60, function() pcall(KU.Check, KU) end) end
    end)
end)
