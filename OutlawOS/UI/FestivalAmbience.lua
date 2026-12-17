----------------------------------------------------------------------
-- OutlawOS - festival ambience: what makes each festival feel like one
--
-- One engine for every festival tab:
--   * music: a playlist that plays track after track while the tab is open, through the game's Music channel
--     (the zone's music comes back when the tab closes), or at main volume when game music is off
--   * effects: something drifting over the tab (snow, lanterns, hearts, petals, embers, fireworks, confetti)
--   * bursts and sounds for big moments (a shaken globe, a wrapped gift, opening day)
--   * while a festival runs: a seasonal edge on the OutlawOS window, a countdown in the title bar, a once-a-day
--     greeting, and the Gazette dressed in the festival's theme
-- Each player turns the music and the effects off with the buttons on a festival tab or in OutlawOS Settings.
----------------------------------------------------------------------
local A = {}
GuildOS.Ambience = A

local M = "Interface\\AddOns\\OutlawOS\\Media\\"
local FX = M .. "Fest\\"
local VEIL = M .. "Veil\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Each festival: what drifts, the music (files in Media\Fest or Media\Veil, length in seconds), the window's
-- edge colour, its emblem, the greeting, the Gazette theme and the label on its effects button.
A.PRESETS = {
    winterveil = { label = "Winter Veil", fxLabel = "Snow", fx = { { kind = "snow", n = 190 } },
        tracks = { { VEIL .. "wv_music1.mp3", 77.5 }, { VEIL .. "wv_music2.mp3", 111.4 }, { VEIL .. "wv_music3.mp3", 105.0 },
            { VEIL .. "wv_music4.mp3", 133.4 }, { VEIL .. "wv_music5.mp3", 64.1 } },
        edge = { 0.82, 0.92, 1.00 }, emblem = "navicon_veil", gazette = "winterveil", window = "icicles",
        greet = "Merry Winter Veil, %s!" },
    newyear = { label = "New Year", fxLabel = "Fireworks", fx = { { kind = "fireworks" }, { kind = "glitter", n = 45 } },
        tracks = { { FX .. "ny_music1.mp3", 85.0 }, { FX .. "ny_music2.mp3", 43.4 } },
        edge = { 1.00, 0.84, 0.45 }, emblem = "navicon_newyear", gazette = "newyear", greet = "Happy New Year, %s!" },
    lunar = { label = "Lunar New Year", fxLabel = "Lanterns", fx = { { kind = "lanterns", n = 24 }, { kind = "embers", n = 28, col = { 1.0, 0.55, 0.20 } } },
        tracks = { { FX .. "lny_music1.mp3", 112.7 }, { FX .. "lny_music2.mp3", 103.9 }, { FX .. "lny_music3.mp3", 170.7 } },
        edge = { 1.00, 0.42, 0.30 }, emblem = "navicon_lunar", gazette = "lunar", greet = "Happy Lunar New Year, %s!" },
    love = { label = "Love Is in the Air", fxLabel = "Hearts", fx = { { kind = "hearts", n = 30 }, { kind = "petals", n = 46, col = { 1.0, 0.55, 0.65 } } },
        tracks = { { FX .. "love_music1.mp3", 97.2 }, { FX .. "love_music2.mp3", 94.2 }, { FX .. "love_music3.mp3", 118.5 } },
        edge = { 1.00, 0.60, 0.75 }, emblem = "navicon_love", gazette = "love", greet = "Love is in the air, %s!" },
    egghunt = { label = "Egg Hunt", fxLabel = "Petals", fx = { { kind = "petals", n = 56, pastel = true }, { kind = "butterflies", n = 9 } },
        tracks = { { FX .. "egg_music1.mp3", 128.8 }, { FX .. "egg_music2.mp3", 146.1 }, { FX .. "egg_music3.mp3", 141.1 } },
        edge = { 0.75, 0.95, 0.60 }, emblem = "navicon_egg", gazette = "egg", greet = "Happy hunting, %s! The eggs are out." },
    childrensweek = { label = "Children's Week", fxLabel = "Confetti", fx = { { kind = "confetti", n = 90 } }, tracks = {},
        edge = { 0.60, 0.85, 1.00 }, emblem = "navicon_cw", greet = "Happy Children's Week, %s!" },
    midsummer = { label = "Midsummer", fxLabel = "Embers", fx = { { kind = "embers", n = 90, col = { 1.0, 0.55, 0.15 } }, { kind = "fireflies", n = 26 } }, tracks = {},
        edge = { 1.00, 0.65, 0.30 }, emblem = "navicon_ms", gazette = "midsummer", greet = "Happy Midsummer, %s! Keep the fires burning." },
}

----------------------------------------------------------------------
-- The player's choices (the old Winter Veil switches still count)
----------------------------------------------------------------------
local function S() return GuildOS.db and GuildOS.db.settings end
-- Quiet mode: one switch that turns every festival effect, sound, splat and song off (for raiders).
function A:QuietOn() local s = S() return (s and s.festQuiet) and true or false end
function A:MusicOn() local s = S() return not self:QuietOn() and not (s and (s.festMusicOff or s.veilMusicOff)) end
-- What drifts over a tab (snow, lanterns, fireworks...) and the window's seasonal edge.
function A:FxOn() local s = S() return not self:QuietOn() and not (s and (s.festFxOff or s.veilSnowOff)) end
-- Sounds and screen splats each have their own switch. Never set, they follow the effects switch as they
-- always did, so someone who turned effects off before still hears and sees none of them.
function A:SoundsOn()
    local s = S()
    if self:QuietOn() then return false end
    if s and s.festSfxOff ~= nil then return not s.festSfxOff end
    return not (s and (s.festFxOff or s.veilSnowOff))
end
function A:SplatsOn()
    local s = S()
    if self:QuietOn() then return false end
    if s and s.festSplatOff ~= nil then return not s.festSplatOff end
    return not (s and (s.festFxOff or s.veilSnowOff))
end
function A:SetSounds(on) local s = S(); if s then s.festSfxOff = not on end end
function A:SetSplats(on) local s = S(); if s then s.festSplatOff = not on end end
function A:SetQuiet(on)
    local s = S()
    if not s then return end
    s.festQuiet = on and true or nil
    -- what is drifting or playing now stops or comes back with it
    for _, att in pairs(self.attached or {}) do
        att.layer:SetShown(self:FxOn() and att.panel:IsVisible() or false)
        if not self:FxOn() then self:StopCrackle(att) end
    end
    if on then self:StopMusic() elseif self.owner and self.owner.panel and self.owner.panel:IsVisible() and self:MusicOn() then self:StartMusic(self.owner) end
    if self.UpdateWindowMusic then pcall(self.UpdateWindowMusic, self) end
    if self.UpdateWindow then pcall(self.UpdateWindow, self) end
    self:UpdateButtons()
end
A.buttons = {}
function A:UpdateButtons()
    for _, b in ipairs(self.buttons) do
        if b.kind == "music" then b.label:SetText(self:MusicOn() and "Music: On" or "Music: Off")
        else b.label:SetText((b.fxLabel or "Effects") .. (self:FxOn() and ": On" or ": Off")) end
    end
end
function A:SetMusic(on)
    local s = S()
    if s then s.festMusicOff = (not on) or nil; s.veilMusicOff = nil end
    -- (the window's own song has its own switch: this one leaves it playing)
    if not on then
        if self.owner ~= self.windowAtt then self:StopMusic(); self:UpdateWindowMusic() end
    elseif self.owner and self.owner.panel and self.owner.panel:IsVisible() then self:StartMusic(self.owner) end
    self:UpdateButtons()
end
function A:SetFx(on)
    local s = S()
    if s then s.festFxOff = (not on) or nil; s.veilSnowOff = nil end
    for _, att in pairs(self.attached or {}) do
        att.layer:SetShown(on and att.panel:IsVisible() or false)
        if not on then self:StopCrackle(att) elseif att.panel:IsVisible() then self:StartCrackle(att) end
    end
    self:UpdateWindow()
    self:UpdateButtons()
end

----------------------------------------------------------------------
-- Music
----------------------------------------------------------------------
function A:GameMusicOn()
    if not GetCVar then return true end
    if GetCVar("Sound_EnableAllSound") == "0" or GetCVar("Sound_EnableMusic") == "0" then return false end
    return (tonumber(GetCVar("Sound_MusicVolume") or "1") or 1) > 0
end
function A:StopMusic()
    if self.mode == "music" and StopMusic then
        StopMusic()
        -- the card's own tune must not go quiet with it
        local TF = GuildOS.ToonFlair
        if TF and TF.ResumeMusic and C_Timer and C_Timer.After then C_Timer.After(0.4, function() pcall(TF.ResumeMusic) end) end
    end
    if self.handle and StopSound then StopSound(self.handle) end
    self.handle, self.mode, self.playing = nil, nil, false
end
function A:PlayTrack(att, i)
    local tr = att.preset.tracks[i]
    if not tr then return end
    if self.handle and StopSound then StopSound(self.handle); self.handle = nil end
    att.trackIdx, self.trackLeft = i, tr[2]
    if self:GameMusicOn() and PlayMusic then
        PlayMusic(tr[1]); self.mode = "music"
    elseif PlaySoundFile then
        local _, h = PlaySoundFile(tr[1], GuildOS:SoundChannel("Master"))
        self.handle, self.mode = h, "sfx"
        if not self.toldMuted then
            self.toldMuted = true
            GuildOS:Print("Game music is off, so festival music plays at your main volume. The Music button on the tab turns it off.")
        end
    end
    self.playing = true
end
-- The next song: a shuffled round of the festival's songs, so every one plays before any plays again, and
-- never the same one twice in a row. Kept between sessions, so each time the tab opens it is a different song.
function A:NextIndex(att)
    local n = #att.preset.tracks
    if n <= 1 then return 1 end
    local s = S() or {}
    s.festBag, s.festLast = s.festBag or {}, s.festLast or {}
    local bag = s.festBag[att.id]
    if type(bag) ~= "table" or #bag == 0 then
        bag = {}
        for i = 1, n do bag[i] = i end
        for i = n, 2, -1 do local j = math.random(i); bag[i], bag[j] = bag[j], bag[i] end
        if bag[n] == s.festLast[att.id] then bag[n], bag[1] = bag[1], bag[n] end   -- the last played is not first again
        s.festBag[att.id] = bag
    end
    local i = table.remove(bag)
    if not att.preset.tracks[i] then i = 1 end
    s.festLast[att.id] = i
    return i
end
function A:StartMusic(att)
    if not self:MusicOn() or #att.preset.tracks == 0 then return end
    self.owner = att
    self:PlayTrack(att, self:NextIndex(att))
end
-- the playlist's clock: when a track ends, the next one starts
local clock = CreateFrame("Frame")
clock:SetScript("OnUpdate", function(_, e)
    if not A.playing or not A.trackLeft or not A.owner then return end
    A.trackLeft = A.trackLeft - e
    if A.trackLeft <= 0 then
        A:PlayTrack(A.owner, A:NextIndex(A.owner))
    end
end)

----------------------------------------------------------------------
-- The window's own song: while the Now tab wears its festival dress (UI/NowFestive.lua), a Christmas song loops
-- whenever the OutlawOS window is open, on every tab. A festival tab with its own playlist (Winter Veil) takes
-- over while it's open and hands back when it closes. Everyone can turn it off for themselves: Settings
-- ("OutlawOS music"), the note button in the window's header, or /oosmusic. It has its own switch, apart from
-- "Festival music" (the festival tabs' playlists).
----------------------------------------------------------------------
A.windowAtt = { id = "window", preset = { tracks = { { FX .. "xmas_window.mp3", 111.4 } } } }
function A:WindowMusicOn() local s = S() return not self:QuietOn() and not (s and s.windowMusicOff) end
function A:WindowSong()
    local nf = GuildOS.NowFestive
    return nf and nf:Mode() == "xmas" and self.windowAtt or nil
end
function A:SetWindowMusic(on)
    local s = S(); if not s then return end
    s.windowMusicOff = not on or nil
    self:UpdateWindowMusic()
    self:UpdateMusicButton()
end
function A:UpdateWindowMusic()
    local win = _G.GuildOSWindow
    local att = self:WindowSong()
    -- a festival tab playing its own songs keeps the music while it's open
    local tab = self.owner and self.owner ~= self.windowAtt and self.owner.panel and self.owner.panel:IsVisible() and self.playing
    if tab then return end
    local want = att and self:WindowMusicOn() and win and win:IsShown()
    if want then
        if not (self.owner == att and self.playing) then self.owner = att; self:PlayTrack(att, 1) end
    elseif self.owner == self.windowAtt then
        if self.playing then self:StopMusic() end
        self.owner = nil
    end
end
-- The AFK screen's music: during Winter Veil it plays the festival songs (the same shuffle as the tab) a little
-- quieter than usual, and puts everything back when you return. Follows the Christmas music switch (/oosmusic).
-- The game's music volume is only lowered while the screen is up; the old value is kept in the settings so a
-- crash cannot leave it low.
local AFK_VOL = 0.65
function A:RestoreAfkVolume()
    local s = S()
    if s and s.afkMusicVol and SetCVar then SetCVar("Sound_MusicVolume", tostring(s.afkMusicVol)) end
    if s then s.afkMusicVol = nil end
end
function A:AfkMusic(on, winter)
    if not on then
        self:RestoreAfkVolume()
        if self.afkAtt and self.owner == self.afkAtt then self:StopMusic(); self.owner = nil end
        self.afkAtt = nil
        pcall(self.UpdateWindowMusic, self)
        return
    end
    if not (winter and self:WindowMusicOn()) then return end
    local s = S()
    if not self.playing then
        local att = { id = "winterveil", preset = A.PRESETS.winterveil }
        self.afkAtt = att; self.owner = att
        self:PlayTrack(att, self:NextIndex(att))
    end
    if self.mode == "music" and GetCVar and SetCVar and s and not s.afkMusicVol then
        local v = tonumber(GetCVar("Sound_MusicVolume") or "1") or 1
        s.afkMusicVol = v
        SetCVar("Sound_MusicVolume", tostring(math.floor(v * AFK_VOL * 100 + 0.5) / 100))
    end
end
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:SetScript("OnEvent", function()
        local f = GuildOS.AFKScreen and GuildOS.AFKScreen.frame
        if not (f and f:IsShown()) then A:RestoreAfkVolume() end
    end)
end

-- The note button in the header, beside the festival countdown: on/off for just you.
function A:UpdateMusicButton()
    local b = self.musicBtn
    if not b then return end
    local show = self:WindowSong() ~= nil and self.chipAfter ~= nil
    b:SetShown(show and true or false)
    if not show then return end
    b.icon:SetTexture(FX .. (self:WindowMusicOn() and "music_on" or "music_off"))
    b:ClearAllPoints()
    if self.chip and self.chip:IsShown() then b:SetPoint("LEFT", self.chip, "RIGHT", 10, 0)
    else b:SetPoint("LEFT", self.chipAfter, "RIGHT", 26, 0) end
end
function A:MusicButton(bar)
    if self.musicBtn or not bar then return end
    local b = CreateFrame("Button", nil, bar)
    b:SetSize(24, 24)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
    b:SetScript("OnClick", function() A:SetWindowMusic(not A:WindowMusicOn()) end)
    b:SetScript("OnEnter", function(self_)
        GameTooltip:SetOwner(self_, "ANCHOR_BOTTOM")
        GameTooltip:SetText(A:WindowMusicOn() and "Christmas music: on" or "Christmas music: off", 1, 0.82, 0.3)
        GameTooltip:AddLine("Click to turn it " .. (A:WindowMusicOn() and "off" or "on") .. " for just you. Also in Settings, or /oosmusic.", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.musicBtn = b
end

----------------------------------------------------------------------
-- Sounds for moments (Media\Fest), on the effects channel and under the effects switch
----------------------------------------------------------------------
function A:Sfx(name)
    if not self:SoundsOn() or not PlaySoundFile then return end
    pcall(PlaySoundFile, FX .. name .. ".ogg", GuildOS:SoundChannel("SFX"))
end
function A:StartCrackle(att)
    if not att.preset.crackle or not self:FxOn() or att.crackleOn then return end
    att.crackleOn, att.crackleLeft = true, 0
end
function A:StopCrackle(att)
    att.crackleOn = false
    if att.crackleH and StopSound then StopSound(att.crackleH) end
    att.crackleH = nil
end

----------------------------------------------------------------------
-- What drifts over a tab
----------------------------------------------------------------------
local PASTEL = { { 1, 0.78, 0.86 }, { 1, 1, 0.82 }, { 0.82, 0.92, 1 }, { 0.86, 1, 0.84 }, { 0.92, 0.84, 1 } }
local CONFETTI = { { 1, 0.35, 0.35 }, { 1, 0.80, 0.25 }, { 0.40, 0.80, 1 }, { 0.50, 0.95, 0.45 }, { 0.90, 0.50, 1 } }
local FIRE = { { 1, 0.45, 0.35 }, { 1, 0.85, 0.35 }, { 0.55, 0.80, 1 }, { 0.80, 0.55, 1 }, { 0.55, 1, 0.65 }, { 1, 1, 1 } }
local function rnd(a, b) return a + math.random() * (b - a) end

-- Sets a particle up for its kind; `top`: start at the edge it comes in from rather than anywhere.
local function spawn(p, w, h, top)
    local k, t = p.kind, p.tex
    p.rot, p.spin, p.clock = math.random() * 6.28, 0, math.random() * 6.28
    p.x = math.random() * w
    t:SetBlendMode("BLEND"); t:SetVertexColor(1, 1, 1); t:SetTexCoord(0, 1, 0, 1)
    if k == "snow" then
        local big = math.random() < 0.18
        p.size = big and math.random(16, 26) or math.random(4, 11)
        p.vy, p.sway, p.freq = (big and 28 or 18) + math.random() * (big and 30 or 40), rnd(8, 30), rnd(0.4, 1.3)
        t:SetTexture(VEIL .. (big and "snow_flake" or "snow_dot")); p.alpha = big and 0.9 or rnd(0.65, 1)
        p.spin = big and rnd(-0.6, 0.6) or 0
    elseif k == "petals" then
        p.size = math.random(9, 16); p.vy, p.sway, p.freq = rnd(22, 48), rnd(18, 40), rnd(0.5, 1.2)
        t:SetTexture(FX .. "fx_petal"); p.alpha = rnd(0.75, 1); p.spin = rnd(-1.6, 1.6)
        local c = p.pastel and PASTEL[math.random(#PASTEL)] or p.col or { 1, 0.7, 0.8 }
        local v = rnd(0.85, 1); t:SetVertexColor(c[1] * v, c[2] * v, c[3] * v)
    elseif k == "hearts" then
        p.size = math.random(12, 26); p.vy, p.sway, p.freq = rnd(16, 34), rnd(12, 28), rnd(0.3, 0.8)
        t:SetTexture(FX .. "fx_heart"); p.alpha = rnd(0.7, 0.95); p.spin = rnd(-0.3, 0.3)
        local v = rnd(0.8, 1.05); t:SetVertexColor(math.min(1, v), 0.55 * v + rnd(0, 0.2), 0.70 * v)
    elseif k == "confetti" then
        p.size = math.random(5, 9); p.vy, p.sway, p.freq = rnd(40, 80), rnd(10, 26), rnd(1.5, 3.5)
        t:SetTexture(WHITE); p.alpha = 0.95; p.spin = rnd(-3, 3)
        local c = CONFETTI[math.random(#CONFETTI)]; t:SetVertexColor(c[1], c[2], c[3])
    elseif k == "glitter" then
        p.size = math.random(3, 6); p.vy, p.sway, p.freq = rnd(14, 30), rnd(4, 12), rnd(0.5, 1.5)
        t:SetTexture(VEIL .. "snow_dot"); t:SetBlendMode("ADD"); t:SetVertexColor(1, 0.85, 0.45); p.alpha = rnd(0.5, 1)
    elseif k == "lanterns" then
        p.size = math.random(24, 42); p.vy, p.sway, p.freq = -rnd(10, 22), rnd(6, 14), rnd(0.2, 0.5)
        t:SetTexture(FX .. "fx_lantern"); p.alpha = rnd(0.8, 1)
    elseif k == "embers" then
        p.size = math.random(3, 7); p.vy, p.sway, p.freq = -rnd(30, 75), rnd(6, 18), rnd(0.8, 2.2)
        t:SetTexture(VEIL .. "snow_dot"); t:SetBlendMode("ADD")
        local c = p.col or { 1, 0.55, 0.2 }; t:SetVertexColor(c[1], c[2] * rnd(0.8, 1.2), c[3]); p.alpha = rnd(0.6, 1)
    elseif k == "fireflies" then
        p.size = math.random(6, 10); p.vx, p.vy = rnd(-14, 14), rnd(-10, 10); p.sway, p.freq = 0, rnd(0.8, 2)
        t:SetTexture(VEIL .. "snow_dot"); t:SetBlendMode("ADD"); t:SetVertexColor(0.85, 1, 0.45); p.alpha = 1
    elseif k == "butterflies" then
        p.size = math.random(16, 24); p.vx, p.vy = rnd(-30, 30), rnd(-14, 14); p.sway, p.freq = 0, rnd(7, 11)
        t:SetTexture(FX .. "fx_butterfly")
        local c = PASTEL[math.random(#PASTEL)]; t:SetVertexColor(c[1], c[2], c[3]); p.alpha = 0.95
    end
    if top then
        if (p.vy or 0) < 0 then p.y = h + 30 else p.y = -30 end
    else p.y = math.random() * h end
    t:SetSize(p.size, p.size)
    t:SetAlpha(p.alpha)
end

-- The fireworks: a burst now and then, sparks flying out and falling.
local function burst(L, w, h)
    local x, y = rnd(0.12, 0.88) * w, rnd(0.10, 0.45) * h
    local c = FIRE[math.random(#FIRE)]
    local n = 0
    for _, s in ipairs(L.sparks) do
        if not s.live then
            local ang = math.random() * 6.283
            local v = rnd(60, 170)
            s.live, s.age, s.life = true, 0, rnd(1.2, 2.0)
            s.x, s.y, s.vx, s.vy = x, y, math.cos(ang) * v, math.sin(ang) * v
            s.tex:SetVertexColor(c[1], c[2], c[3]); s.tex:SetSize(math.random(3, 6), math.random(3, 6)); s.tex:Show()
            n = n + 1
            if n >= 36 then break end
        end
    end
end

function A:NewLayer(parent, preset)
    local L = CreateFrame("Frame", nil, parent)
    L:SetAllPoints(parent)
    L:SetFrameStrata(parent:GetFrameStrata())
    L:SetFrameLevel(parent:GetFrameLevel() + 40)
    L:EnableMouse(false)
    if L.SetClipsChildren then L:SetClipsChildren(true) end
    L.parts, L.sparks = {}, {}
    for _, spec in ipairs(preset.fx or {}) do
        if spec.kind == "fireworks" then
            for i = 1, 150 do
                local t = L:CreateTexture(nil, "OVERLAY"); t:SetTexture(VEIL .. "snow_dot"); t:SetBlendMode("ADD"); t:Hide()
                L.sparks[i] = { tex = t }
            end
            L.fwNext = 0.8
        else
            for _ = 1, spec.n or 60 do
                local t = L:CreateTexture(nil, "OVERLAY")
                L.parts[#L.parts + 1] = { tex = t, kind = spec.kind, col = spec.col, pastel = spec.pastel }
            end
        end
    end
    local inited, clockT = false, 0
    L:SetScript("OnShow", function() inited = false end)
    -- 30 updates a second is plenty for drifting things, and none at all in combat (1.53.00)
    local acc = 0
    L:SetScript("OnUpdate", function(self, e)
        acc = acc + e
        if acc < 1 / 30 or (InCombatLockdown and InCombatLockdown()) then return end
        e, acc = acc, 0
        local w, h = self:GetWidth() or 0, self:GetHeight() or 0
        if w < 10 or h < 10 then return end
        local pt = GuildOS.Perf and GuildOS.Perf:Start()
        self:Step(e, w, h)
        if pt then GuildOS.Perf:Stop("festival effects", pt) end
    end)
    function L:Step(e, w, h)
        if e > 0.1 then e = 0.1 end
        if not inited then for _, p in ipairs(self.parts) do spawn(p, w, h, false) end; inited = true end
        clockT = clockT + e
        for _, p in ipairs(self.parts) do
            local k = p.kind
            if k == "fireflies" or k == "butterflies" then
                -- wander: a gentle turn now and then, kept inside the tab
                p.vx = p.vx + rnd(-20, 20) * e; p.vy = p.vy + rnd(-20, 20) * e
                local cap = k == "butterflies" and 40 or 18
                p.vx = math.max(-cap, math.min(cap, p.vx)); p.vy = math.max(-cap, math.min(cap, p.vy))
                p.x = p.x + p.vx * e; p.y = p.y + p.vy * e
                if p.x < 0 or p.x > w then p.vx = -p.vx; p.x = math.max(0, math.min(w, p.x)) end
                if p.y < 0 or p.y > h then p.vy = -p.vy; p.y = math.max(0, math.min(h, p.y)) end
                if k == "fireflies" then p.tex:SetAlpha(0.25 + 0.75 * (0.5 + 0.5 * math.sin(clockT * p.freq * 2 + p.rot)))
                else p.tex:SetWidth(p.size * (0.35 + 0.65 * math.abs(math.sin(clockT * p.freq + p.rot)))) end
                p.tex:ClearAllPoints(); p.tex:SetPoint("CENTER", self, "TOPLEFT", p.x, -p.y)
            else
                p.y = p.y + p.vy * e
                if (p.vy > 0 and p.y > h + 30) or (p.vy < 0 and p.y < -40) then spawn(p, w, h, true) end
                local x = p.x + math.sin(clockT * p.freq + p.clock) * p.sway
                p.tex:ClearAllPoints(); p.tex:SetPoint("CENTER", self, "TOPLEFT", x, -p.y)
                if p.spin ~= 0 and p.tex.SetRotation then p.rot = p.rot + p.spin * e; p.tex:SetRotation(p.rot) end
                if k == "embers" then
                    -- embers flicker and fade as they rise
                    p.tex:SetAlpha(p.alpha * math.min(1, p.y / (h * 0.6)) * (0.6 + 0.4 * math.sin(clockT * 9 + p.clock)))
                elseif k == "confetti" then
                    p.tex:SetWidth(p.size * (0.3 + 0.7 * math.abs(math.sin(clockT * p.freq + p.clock))))
                elseif k == "glitter" then
                    p.tex:SetAlpha(p.alpha * (0.3 + 0.7 * math.abs(math.sin(clockT * 3 + p.clock))))
                elseif k == "lanterns" then
                    p.tex:SetAlpha(p.alpha * (0.85 + 0.15 * math.sin(clockT * 2 + p.clock)))
                end
            end
        end
        if self.fwNext then
            self.fwNext = self.fwNext - e
            if self.fwNext <= 0 then burst(self, w, h); self.fwNext = rnd(1.2, 3.2) end
            for _, s in ipairs(self.sparks) do
                if s.live then
                    s.age = s.age + e
                    if s.age >= s.life then s.live = false; s.tex:Hide()
                    else
                        s.vy = s.vy + 70 * e; s.vx = s.vx * (1 - 0.9 * e); s.vy = s.vy * (1 - 0.5 * e)
                        s.x, s.y = s.x + s.vx * e, s.y + s.vy * e
                        s.tex:ClearAllPoints(); s.tex:SetPoint("CENTER", self, "TOPLEFT", s.x, -s.y)
                        s.tex:SetAlpha(1 - s.age / s.life)
                    end
                end
            end
        end
    end
    return L
end

----------------------------------------------------------------------
-- Bursts for moments: snow puffing out of a shaken globe, confetti for a wrapped gift, sparkles
----------------------------------------------------------------------
-- parent: the frame the coordinates are in (from its top left); kind: "snow", "confetti" or "sparkle".
function A:Burst(parent, x, y, kind, n)
    if not self:FxOn() or not parent then return end
    local B = parent.__ambBurst
    if not B then
        B = CreateFrame("Frame", nil, parent)
        B:SetAllPoints(parent); B:SetFrameLevel(parent:GetFrameLevel() + 45); B:EnableMouse(false)
        B.pool = {}
        for i = 1, 120 do B.pool[i] = { tex = B:CreateTexture(nil, "OVERLAY") }; B.pool[i].tex:Hide() end
        B:SetScript("OnUpdate", function(self, e)
            if e > 0.1 then e = 0.1 end
            local any = false
            for _, p in ipairs(self.pool) do
                if p.live then
                    any = true
                    p.age = p.age + e
                    if p.age >= p.life then p.live = false; p.tex:Hide()
                    else
                        p.vy = p.vy + p.grav * e; p.vx = p.vx * (1 - p.drag * e)
                        p.x, p.y = p.x + p.vx * e, p.y + p.vy * e
                        p.tex:ClearAllPoints(); p.tex:SetPoint("CENTER", self, "TOPLEFT", p.x, -p.y)
                        if p.spin ~= 0 and p.tex.SetRotation then p.rot = p.rot + p.spin * e; p.tex:SetRotation(p.rot) end
                        p.tex:SetAlpha(math.min(1, (1 - p.age / p.life) * 1.6))
                    end
                end
            end
            if not any then self:Hide() end
        end)
        parent.__ambBurst = B
    end
    B:Show()
    local made = 0
    for _, p in ipairs(B.pool) do
        if not p.live then
            local t = p.tex
            local ang = math.random() * 6.283
            p.live, p.age, p.x, p.y, p.rot, p.spin = true, 0, x + rnd(-10, 10), y + rnd(-10, 10), math.random() * 6.28, 0
            t:SetBlendMode("BLEND"); t:SetVertexColor(1, 1, 1)
            if kind == "confetti" then
                local v = rnd(120, 300)
                p.vx, p.vy, p.grav, p.drag, p.life = math.cos(ang) * v * 0.7, -math.abs(math.sin(ang)) * v - 80, 260, 1.4, rnd(1.4, 2.2)
                t:SetTexture(WHITE); local c = CONFETTI[math.random(#CONFETTI)]; t:SetVertexColor(c[1], c[2], c[3])
                t:SetSize(math.random(5, 8), math.random(8, 12)); p.spin = rnd(-6, 6)
            elseif kind == "sparkle" then
                local v = rnd(60, 220)
                p.vx, p.vy, p.grav, p.drag, p.life = math.cos(ang) * v, math.sin(ang) * v, 90, 1.2, rnd(0.8, 1.4)
                t:SetTexture(VEIL .. "snow_dot"); t:SetBlendMode("ADD"); t:SetVertexColor(1, 0.85, 0.45)
                local s = math.random(5, 10); t:SetSize(s, s)
            else   -- snow
                local v = rnd(50, 160)
                p.vx, p.vy, p.grav, p.drag, p.life = math.cos(ang) * v, math.sin(ang) * v - 40, 70, 1.6, rnd(1.2, 2.0)
                t:SetTexture(VEIL .. "snow_dot"); local s = math.random(4, 9); t:SetSize(s, s)
            end
            t:Show()
            made = made + 1
            if made >= (n or 30) then break end
        end
    end
end

----------------------------------------------------------------------
-- A festival tab: its drifting layer, its buttons, its music
----------------------------------------------------------------------
A.attached = {}
-- opts: buttonParent and buttonX/buttonY (from its top left) to place the buttons; default: the tab's top right.
function A:Attach(id, panel, opts)
    local preset = self.PRESETS[id]
    if not preset or not panel or self.attached[panel] then return end
    opts = opts or {}
    local att = { id = id, panel = panel, preset = preset }
    self.attached[panel] = att
    att.layer = self:NewLayer(panel, preset)
    att.layer:SetShown(self:FxOn() and panel:IsVisible() or false)
    -- the buttons
    local UI = GuildOS.UI
    if UI and UI.CreateButton then
        local par = opts.buttonParent or panel
        local bx, by = opts.buttonX, opts.buttonY
        local list = {}
        if #preset.tracks > 0 then list[#list + 1] = { kind = "music" } end
        list[#list + 1] = { kind = "fx" }
        for i, it in ipairs(list) do
            local b = UI:CreateButton(par, "", 110, 24)
            b.kind, b.fxLabel = it.kind, preset.fxLabel
            if bx then b:SetPoint("TOPLEFT", par, "TOPLEFT", bx + (i - 1) * 116, by)
            else b:SetPoint("TOPRIGHT", par, "TOPRIGHT", -10 - (#list - i) * 116, -8) end
            b:SetFrameLevel(par:GetFrameLevel() + 50)
            b:SetScript("OnClick", function(self_)
                if self_.kind == "music" then A:SetMusic(not A:MusicOn()) else A:SetFx(not A:FxOn()) end
            end)
            self.buttons[#self.buttons + 1] = b
        end
        self:UpdateButtons()
    end
    -- the fire's crackle (Winter Veil's chimney), looped while the tab is open
    local cr = CreateFrame("Frame", nil, panel)
    cr:SetScript("OnUpdate", function(_, e)
        if not att.crackleOn then return end
        att.crackleLeft = (att.crackleLeft or 0) - e
        if att.crackleLeft <= 0 and PlaySoundFile then
            local _, h = PlaySoundFile(FX .. "wv_crackle.ogg", "SFX")
            att.crackleH, att.crackleLeft = h, 7.6
        end
    end)
    panel:HookScript("OnShow", function()
        if A:FxOn() then att.layer:Show(); A:StartCrackle(att) end
        A:StartMusic(att)
    end)
    panel:HookScript("OnHide", function()
        att.layer:Hide()
        A:StopCrackle(att)
        if A.owner == att and A.playing then A:StopMusic() end
        A:UpdateWindowMusic()
    end)
    if panel:IsVisible() then
        if self:FxOn() then self:StartCrackle(att) end
        self:StartMusic(att)
    end
    return att
end

-- Every festival panel gets its ambience when it is built (Winter Veil places its own buttons).
local PANELS = { lunar = "LunarNewYearPanel", love = "LoveIsInTheAirPanel", newyear = "NewYearPanel", egghunt = "EggHuntPanel",
    childrensweek = "ChildrensWeekPanel", midsummer = "MidsummerPanel" }
for id, name in pairs(PANELS) do
    local P = GuildOS[name]
    if P and P.Build and not P.__ambWrapped then
        local orig = P.Build
        P.Build = function(self, panel, ...)
            local r = orig(self, panel, ...)
            pcall(A.Attach, A, id, panel)
            return r
        end
        P.__ambWrapped = true
    end
end

----------------------------------------------------------------------
-- While a festival runs: the window's seasonal edge, the countdown, the greeting, the Gazette's theme
----------------------------------------------------------------------
function A:Running()
    local F = GuildOS.Festivals
    local list = F and F.Active and F:Active() or {}
    for _, d in ipairs(list) do if self.PRESETS[d.id] then return d.id, self.PRESETS[d.id] end end
end
function A:GazetteTheme()
    local _, p = self:Running()
    return p and p.gazette or nil
end

-- What comes next in the festival, and how long until it does.
local function span(sec)
    sec = math.max(0, math.floor(sec))
    local d, hr, m = math.floor(sec / 86400), math.floor(sec / 3600) % 24, math.floor(sec / 60) % 60
    if d > 0 then return d .. "d " .. hr .. "h" end
    if hr > 0 then return hr .. "h " .. m .. "m" end
    return m .. "m"
end
function A:Countdown()
    local id, p = self:Running()
    if not id then return nil end
    local now = (GetServerTime and GetServerTime()) or time()
    local steps = {}
    if id == "winterveil" then
        local WV = GuildOS.WinterVeil
        if WV then steps = { { WV.JOIN_UNTIL, "the draw" }, { WV.WRAP_UNTIL, "wrapping closes" }, { WV.OPEN_AT, "Opening Day" }, { WV.SHOW_UNTIL, "the end" } } end
    elseif id == "newyear" then
        local NY = GuildOS.NewYear
        if NY then
            steps = {}
            if NY.MIDNIGHTS and NY.MIDNIGHTS[1] then steps[1] = { NY.MIDNIGHTS[1].at, "midnight" } end
            steps[#steps + 1] = { NY.SHOW_UNTIL, "the end" }
        end
    else
        local mods = { lunar = "LunarNewYear", love = "LoveIsInTheAir", egghunt = "EggHunt", childrensweek = "ChildrensWeek", midsummer = "Midsummer" }
        local m = GuildOS[mods[id] or ""]
        if m and m.SHOW_UNTIL then steps = { { m.SHOW_UNTIL, "the end" } } end
    end
    for _, s in ipairs(steps) do
        if s[1] and now < s[1] then return p.label .. ": " .. s[2] .. " in " .. span(s[1] - now), id, p end
    end
    return nil
end

-- The chip in the title bar, right of the guild's status line (called by the window's layout).
function A:TitleChip(bar, after, before)
    if not bar then return end
    local chip = self.chip
    if not chip then
        chip = CreateFrame("Frame", nil, bar)
        chip:SetSize(10, 26)
        chip.icon = chip:CreateTexture(nil, "ARTWORK"); chip.icon:SetSize(20, 20); chip.icon:SetPoint("LEFT", 0, 0)
        chip.text = chip:CreateFontString(nil, "OVERLAY")
        if GuildOS.Art and GuildOS.Art.SetSerif then GuildOS.Art.SetSerif(chip.text, 15, "", "serif") else chip.text:SetFont(STANDARD_TEXT_FONT, 13, "") end
        chip.text:SetPoint("LEFT", chip.icon, "RIGHT", 6, 0); chip.text:SetTextColor(1, 0.86, 0.55)
        chip:EnableMouse(true)
        chip:SetScript("OnMouseUp", function() local id = A:Running(); if id and GuildOS.Festivals then GuildOS.Festivals:Open(id) end end)
        chip:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(self.text:GetText() or "", 1, 0.82, 0.3)
            GameTooltip:AddLine("Click to open the festival.", 0.8, 0.8, 0.8); GameTooltip:Show()
        end)
        chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.chip = chip
    end
    self.chipAfter, self.chipBefore = after or self.chipAfter, before or self.chipBefore
    self:MusicButton(bar)
    local txt, _, p = self:Countdown()
    if not txt or not self.chipAfter then chip:Hide(); self:UpdateMusicButton() return end
    chip.text:SetText(txt)
    chip.icon:SetTexture(M .. p.emblem)
    local w = 26 + math.ceil(chip.text:GetStringWidth() or 100)
    chip:SetWidth(w)
    chip:ClearAllPoints(); chip:SetPoint("LEFT", self.chipAfter, "RIGHT", 26, 0)
    chip:Show()
    -- only where it fits before the buttons on the right
    local r1 = self.chipAfter.GetRight and self.chipAfter:GetRight()
    local l2 = self.chipBefore and self.chipBefore.GetLeft and self.chipBefore:GetLeft()
    if r1 and l2 and (l2 - r1) < w + 60 then chip:Hide() end
    self:UpdateMusicButton()
end

-- The window's seasonal edge: a frosty (or warm) glow along the borders, the festival's emblem in each corner.
-- Winter Veil's window dressing: icicles hanging under the header (tiled, never stretched) and a light frost in
-- the two bottom corners. Hidden while the window is folded to its one-line bar.
local ICE_W, ICE_H = 256, 32        -- one tile of Media\Veil\veil_icicles (512x64) at half size
function A:_Icicles(win, show)
    local ice = self.ice
    if not show then if ice then ice:Hide() end return end
    local content = win.content
    if not content then return end
    if not ice then
        ice = CreateFrame("Frame", nil, win)
        ice:SetFrameLevel(win:GetFrameLevel() + 60); ice:EnableMouse(false)
        ice.strip = CreateFrame("Frame", nil, ice)
        ice.strip:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 6); ice.strip:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 6)
        ice.strip:SetHeight(ICE_H)
        ice.tiles = {}
        local function lay()
            local w = ice.strip:GetWidth() or 0
            local n = math.ceil(w / ICE_W)
            for i = 1, math.max(n, #ice.tiles) do
                local t = ice.tiles[i]
                if i <= n then
                    if not t then
                        t = ice.strip:CreateTexture(nil, "OVERLAY"); t:SetTexture(VEIL .. "veil_icicles")
                        ice.tiles[i] = t
                    end
                    local tw = math.min(ICE_W, w - (i - 1) * ICE_W)
                    t:ClearAllPoints(); t:SetPoint("TOPLEFT", ice.strip, "TOPLEFT", (i - 1) * ICE_W, 0)
                    t:SetSize(tw, ICE_H); t:SetTexCoord(0, tw / ICE_W, 0, 1); t:Show()
                elseif t then t:Hide() end
            end
        end
        ice.strip:SetScript("OnSizeChanged", lay)
        ice.lay = lay
        ice.frost = {}
        for i, pt in ipairs({ "BOTTOMLEFT", "BOTTOMRIGHT" }) do
            local f = ice:CreateTexture(nil, "OVERLAY"); f:SetTexture(VEIL .. "veil_frost"); f:SetSize(120, 120)
            f:SetPoint(pt, content, pt, 0, 0); f:SetAlpha(0.75)
            if i == 2 then f:SetTexCoord(1, 0, 0, 1) end          -- mirrored for the right-hand corner
            ice.frost[i] = f
        end
        self.ice = ice
        -- fold and unfold: the bar has no room for icicles
        win:HookScript("OnSizeChanged", function() C_Timer.After(0, function() pcall(A.UpdateWindow, A) end) end)
    end
    ice:Show(); ice.lay()
end

-- Light snow on the Now tab while Winter Veil runs. The Guild Master turns it on or off for the whole guild
-- (guildcfg "nowsnow", newest stamp wins; she sends it again a minute after her login for anyone who missed
-- it), and anyone can turn it off for just themselves. Off with the festival effects too.
local NOW_SNOW = { fx = { { kind = "snow", n = 45 } } }
function A:NowSnowGuildOn() local s = S() return not (s and s.nowSnowGuildOff) end
function A:NowSnowMineOn() local s = S() return not (s and s.nowSnowOff) end
function A:NowSnowOn()
    return self:Running() == "winterveil" and self:NowSnowGuildOn() and self:NowSnowMineOn() and self:FxOn()
end
function A:SetNowSnowMine(on)
    local s = S(); if not s then return end
    s.nowSnowOff = not on or nil
    self:UpdateNowSnow()
end
function A:PublishNowSnow()
    local s = S()
    if not (s and s.nowSnowGuildAt and GuildOS.SyncService and IsGuildLeader and IsGuildLeader()) then return end
    GuildOS.SyncService:Publish("guildcfg", "nowsnow", { on = self:NowSnowGuildOn() }, { rev = s.nowSnowGuildAt })
end
function A:SetNowSnowGuild(on)
    local s = S(); if not s then return end
    if not (IsGuildLeader and IsGuildLeader()) then return end
    s.nowSnowGuildOff = not on or nil
    s.nowSnowGuildAt = math.max((GetServerTime and GetServerTime()) or time(), (s.nowSnowGuildAt or 0) + 1)
    self:PublishNowSnow()
    self:UpdateNowSnow()
end
-- (no `max` in it: a client before this reads an unknown guildcfg action as the officer threshold and ignores it)
function A:OnNowSnowSync(env)
    local s = S()
    local d = type(env) == "table" and env.data
    local at = tonumber(type(env) == "table" and env.rev)
    if not (s and type(d) == "table" and at and at > 0 and at < math.huge) then return end
    at = math.min(at, ((GetServerTime and GetServerTime()) or time()) + 300)
    if s.nowSnowGuildAt and at <= s.nowSnowGuildAt then return end
    s.nowSnowGuildOff = not d.on or nil
    s.nowSnowGuildAt = at
    self:UpdateNowSnow()
end
function A:UpdateNowSnow()
    local win = _G.GuildOSWindow
    local home = win and win.tabPanels and win.tabPanels.home
    local on = self:NowSnowOn()
    if not home then return end
    if not self.nowLayer then
        if not on then return end
        self.nowLayer = self:NewLayer(home, NOW_SNOW)
        self.nowLayer:SetAlpha(0.7)
    end
    self.nowLayer:SetShown(on and true or false)
end

function A:UpdateWindow()
    local win = _G.GuildOSWindow
    if not win then return end
    pcall(self.UpdateNowSnow, self)
    if GuildOS.NowFestive then pcall(GuildOS.NowFestive.Update, GuildOS.NowFestive) end
    if not self.winMusicHooked then
        self.winMusicHooked = true
        win:HookScript("OnShow", function() pcall(A.UpdateWindowMusic, A) end)
        win:HookScript("OnHide", function() pcall(A.UpdateWindowMusic, A) end)
    end
    pcall(self.UpdateWindowMusic, self)
    pcall(self.UpdateMusicButton, self)
    local id, p = self:Running()
    local o = self.edge
    local folded = win.band == "bar" or (win.content and not win.content:IsShown())
    if not id or not self:FxOn() or folded then
        if o then o:Hide() end
        self:_Icicles(win, false)
        return
    end
    if p.window == "icicles" then
        if o then o:Hide() end
        -- on the Now tab in its festival dress, the garland hangs there instead
        local nf = GuildOS.NowFestive
        self:_Icicles(win, not (nf and nf:Active() and nf:OnNowTab()))
        return
    end
    self:_Icicles(win, false)
    if not o then
        o = CreateFrame("Frame", nil, win)
        o:SetAllPoints(win); o:SetFrameLevel(win:GetFrameLevel() + 60); o:EnableMouse(false)
        o.sides = {}
        local function side(point, rot, horiz)
            local t = o:CreateTexture(nil, "OVERLAY")
            t:SetTexture(FX .. "fx_edge"); t:SetBlendMode("ADD")
            o.sides[#o.sides + 1] = t
            return t
        end
        local top = side(); top:SetPoint("TOPLEFT", 6, -2); top:SetPoint("TOPRIGHT", -6, -2); top:SetHeight(26)
        local bot = side(); bot:SetPoint("BOTTOMLEFT", 6, 2); bot:SetPoint("BOTTOMRIGHT", -6, 2); bot:SetHeight(26); bot:SetTexCoord(0, 1, 1, 0)
        local lft = side(); lft:SetPoint("TOPLEFT", 2, -6); lft:SetPoint("BOTTOMLEFT", 2, 6); lft:SetWidth(22)
        lft:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)     -- turned on its side: the fade runs inward from the left
        local rgt = side(); rgt:SetPoint("TOPRIGHT", -2, -6); rgt:SetPoint("BOTTOMRIGHT", -2, 6); rgt:SetWidth(22)
        rgt:SetTexCoord(1, 1, 0, 1, 1, 0, 0, 0)
        o.corners = {}
        for i, pt in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
            local c = o:CreateTexture(nil, "OVERLAY", nil, 2); c:SetSize(30, 30)
            local dx = (pt:find("LEFT") and 8) or -8
            local dy = (pt:find("TOP") and -8) or 8
            if i > 2 then c:SetPoint(pt, dx, dy) end   -- the top corners sit under the crest and the close button: bottom only
            o.corners[i] = c
        end
        self.edge = o
    end
    for _, t in ipairs(o.sides) do t:SetVertexColor(p.edge[1], p.edge[2], p.edge[3]); t:SetAlpha(0.55) end
    for i, c in ipairs(o.corners) do c:SetTexture(M .. p.emblem); c:SetAlpha(0.9); c:SetShown(i > 2) end
    o:Show()
end

-- A message at the top of the screen: an icon, a title and a line, with a sound. Shown one at a time: a second
-- waits for the first to fade. Click to run onClick (or open the running festival).
A.toastQ = {}
function A:Toast(icon, title, line, sfx, onClick)
    local f = self.toast
    if not f then
        f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        f:Hide()
        f:SetSize(500, 78); f:SetPoint("TOP", UIParent, "TOP", 0, -120); f:SetFrameStrata("DIALOG")
        f:Hide()   -- a new frame starts shown; without this the first toast of a session showed an empty box for 8 s
        f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.06, 0.11, 0.95); f:SetBackdropBorderColor(0.85, 0.66, 0.30, 1)
        f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(48, 48); f.icon:SetPoint("LEFT", 14, 0)
        f.t1 = f:CreateFontString(nil, "OVERLAY"); f.t2 = f:CreateFontString(nil, "OVERLAY")
        local Art = GuildOS.Art
        if Art and Art.SetSerif then Art.SetSerif(f.t1, 20, "", "serifBold"); Art.SetSerif(f.t2, 14, "", "italic")
        else f.t1:SetFont(STANDARD_TEXT_FONT, 16, ""); f.t2:SetFont(STANDARD_TEXT_FONT, 12, "") end
        f.t1:SetPoint("TOPLEFT", 74, -14); f.t2:SetPoint("TOPLEFT", 74, -42)
        f.t1:SetWidth(410); f.t2:SetWidth(410); f.t1:SetJustifyH("LEFT"); f.t2:SetJustifyH("LEFT")
        f.t1:SetTextColor(1, 0.82, 0.4); f.t2:SetTextColor(0.93, 0.90, 0.83)
        f:EnableMouse(true)
        f:SetScript("OnMouseUp", function(self)
            self:Hide()
            if self.onClick then pcall(self.onClick) else local i2 = A:Running(); if i2 and GuildOS.Festivals then GuildOS.Festivals:Open(i2) end end
        end)
        f:SetScript("OnHide", function() A:_NextToast() end)
        f:SetScript("OnUpdate", function(self, e)
            self.age = (self.age or 0) + e
            local a = self.age < 0.4 and self.age / 0.4 or (self.age > 7 and math.max(0, 1 - (self.age - 7) / 0.8) or 1)
            self:SetAlpha(a)
            if self.age > 7.8 then self:Hide() end
        end)
        self.toast = f
    end
    table.insert(self.toastQ, { icon = icon, title = title, line = line, sfx = sfx, onClick = onClick })
    if not f:IsShown() then self:_NextToast() end
end
function A:_NextToast()
    local f, t = self.toast, table.remove(self.toastQ, 1)
    if not (f and t) then return end
    f.icon:SetTexture(t.icon)
    f.t1:SetText(t.title or ""); f.t2:SetText(t.line or "")
    f.onClick = t.onClick
    f.age = 0; f:SetAlpha(0); f:Show()
    if t.sfx then self:Sfx(t.sfx) end
end

-- Once a day while a festival runs: a greeting with a chime.
function A:Greet(force)
    local id, p = self:Running()
    if not id then return end
    local s = S()
    local today = date("%Y-%m-%d")
    if not force and s then
        s.festGreet = s.festGreet or {}
        if s.festGreet[id] == today then return end
        s.festGreet[id] = today
    end
    local me = (UnitName and UnitName("player")) or "Outlaw"
    self:Toast(M .. p.emblem, string.format(p.greet or "Happy %s!", me), (self:Countdown() or (p.label .. " is on!")) .. "   (click to open)", "wv_chime")
    for _, fn in ipairs(self.afterGreet or {}) do pcall(fn) end
end
-- Things to say once the greeting has had its turn (the festivals add theirs: Winter Veil's clues and reminders).
A.afterGreet = {}
function A:AfterGreet(fn) self.afterGreet[#self.afterGreet + 1] = fn end

-- Kept up to date: on login, and every 30 seconds with the festival tabs.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(20, function() pcall(A.UpdateWindow, A) end)
        C_Timer.After(60, function() pcall(A.PublishNowSnow, A) end)
        -- The greeting waits for the login Digest to be closed, so it doesn't land under or over it.
        local waited, clearFor = 0, 0
        local function digestOpen()
            for _, n in ipairs({ "GuildOSDigestFrame", "GuildOSDigestArtFrame" }) do
                local f = _G[n]
                if f and f.IsShown and f:IsShown() then return true end
            end
            return false
        end
        local function tryGreet()
            waited = waited + 3
            if digestOpen() then clearFor = 0 else clearFor = clearFor + 3 end
            if clearFor >= 3 or waited >= 600 then
                local s_ = S(); local id = A:Running()
                local greeted = id and s_ and s_.festGreet and s_.festGreet[id] == date("%Y-%m-%d")
                pcall(A.Greet, A)
                if greeted then for _, fn in ipairs(A.afterGreet or {}) do pcall(fn) end end
                return
            end
            C_Timer.After(3, tryGreet)
        end
        C_Timer.After(30, tryGreet)
    end
    if C_Timer and C_Timer.NewTicker then
        GuildOS.Compat.NewIdleTicker(30, function() pcall(A.UpdateWindow, A); pcall(A.TitleChip, A) end)
    end
end)

-- /oosmusic: the window's Christmas song on or off for just you.
SLASH_OUTLAWOSWINMUSIC1 = "/oosmusic"
SlashCmdList.OUTLAWOSWINMUSIC = function()
    A:SetWindowMusic(not A:WindowMusicOn())
    GuildOS:Print("OutlawOS Christmas music is now " .. (A:WindowMusicOn() and "on" or "off") .. " (for just you). /oosmusic switches it again.")
end

-- /festmusic (and /wvmusic): what the festival music is doing, with a five-second test of the playing festival's first track.
SLASH_OUTLAWOSFESTMUSIC1, SLASH_OUTLAWOSFESTMUSIC2 = "/festmusic", "/wvmusic"
SlashCmdList.OUTLAWOSFESTMUSIC = function()
    local cv = function(k) return GetCVar and tostring(GetCVar(k)) or "?" end
    GuildOS:Print(string.format("Festival music: %s, playing: %s (%s). Game sound %s, music %s, music volume %s.",
        A:MusicOn() and "on" or "off", tostring(A.playing), tostring(A.mode or "-"),
        cv("Sound_EnableAllSound") == "0" and "off" or "on", cv("Sound_EnableMusic") == "0" and "off" or "on", cv("Sound_MusicVolume")))
    local id = A:Running() or "winterveil"
    local tr = A.PRESETS[id] and A.PRESETS[id].tracks[1] or A.PRESETS.winterveil.tracks[1]
    if PlaySoundFile and tr then
        local ok, h = PlaySoundFile(tr[1], GuildOS:SoundChannel("Master"))
        GuildOS:Print(ok and "Test: the music file was found. You should hear 5 seconds of it now." or
            "Test: the game can't find the music files. Quit the game fully and start it again: a /reload doesn't pick up new files.")
        if ok and h and StopSound and C_Timer then C_Timer.After(5, function() StopSound(h) end) end
    end
end
