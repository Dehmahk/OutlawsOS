----------------------------------------------------------------------
-- OutlawOS - Raffle draw popup
-- When an officer draws a place, every OutlawOS client that is online plays the same short scene:
-- the tickets tumble in a drum, one is pulled out, and the place, the winner, the prize and the
-- roll are shown. The winner is the game's own /roll from EKO:DrawRaffle; this only shows it.
-- /eko raffledraw turns it off for you, /eko raffledraw test plays a sample.
----------------------------------------------------------------------
local RD = {}
GuildOS.RaffleDraw = RD

local UI = GuildOS.UI
local C  = GuildOS.Colors
local WHITE = "Interface\\Buttons\\WHITE8x8"

local W, H = 700, 560
local DRUM_W, DRUM_H = 653, 198
local TUMBLE, PULL, HOLD = 3.4, 1.8, 11
local MAX_TICKETS = 34
local TICKET_W, TICKET_H = 120, 26
local MEDIA = "Interface\\AddOns\\OutlawOS\\Media\\"

local function now() return GetServerTime and GetServerTime() or time() end

local function playSound(kit, fallback)
    if not PlaySound then return end
    local id = (SOUNDKIT and SOUNDKIT[kit]) or fallback
    if id then pcall(PlaySound, id) end
end

-- The drum roll: the file is 4.2s and already turned down (-3 dB) so it is not loud. It starts a beat
-- after the draw opens so it ends about when the winning ticket lands.
local DRUMROLL = "Interface\\AddOns\\OutlawOS\\Media\\Sounds\\drumroll.mp3"
local function playDrumroll()
    local D = GuildOS.EKO and GuildOS.EKO.DB and GuildOS.EKO:DB()
    if D and (D.noSound or D.noRaffleSound) then return end
    if PlaySoundFile then pcall(PlaySoundFile, DRUMROLL, GuildOS:SoundChannel("SFX")) end
end

local function db()
    local E = GuildOS.EKO
    return E and E.DB and E:DB() or nil
end

local frame, queue, seen = nil, {}, {}
local deferred = {}   -- draws that arrived during combat or in an instance; shown when you are free again
local DEFER_MAX_AGE = 600
local playing = false

-- names: "Name:2,Other:1" -> { {name=, n=}, ... }
local function parseNames(s)
    local out = {}
    if type(s) ~= "string" then return out end
    for item in s:gmatch("[^,]+") do
        local nm, n = item:match("^(.-):(%d+)$")
        if not nm then nm, n = item, "1" end
        nm = strtrim(nm)
        if nm ~= "" then out[#out + 1] = { name = nm, n = tonumber(n) or 1 } end
    end
    return out
end

local function serif(fs, size)
    local Art = GuildOS.Art
    if Art and Art.SetSerif then Art.SetSerif(fs, size, "", "serifBold") end
end

local function label(parent, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    if GuildOS.Art and GuildOS.Art.SetSerif then serif(fs, size) elseif GuildOS.ApplyFont then GuildOS:ApplyFont(fs, size) end
    fs:SetTextColor(r, g, b)
    fs:SetJustifyH("CENTER"); fs:SetWordWrap(false)
    fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.95)
    return fs
end

local function build()
    local f = CreateFrame("Frame", "OutlawOSRaffleDrawFrame", UIParent)
    f:SetSize(W, H)
    f:SetPoint("TOP", UIParent, "TOP", 0, -70)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:Hide()

    -- The picture holds the frame, the title plate, the laurels, the flourishes and the coins; everything that
    -- changes with the draw (place, tickets, winner, prize, roll) is drawn over it.
    f.bgTex = f:CreateTexture(nil, "BACKGROUND")
    f.bgTex:SetTexture(MEDIA .. "rd_bg.tga")
    f.bgTex:SetAllPoints()

    f.place = label(f, 42, 0.98, 0.82, 0.42)
    f.place:SetPoint("CENTER", f, "TOPLEFT", 350, -64)

    local drum = CreateFrame("Frame", nil, f)
    drum:SetSize(DRUM_W, DRUM_H)
    drum:SetPoint("TOPLEFT", 24, -107)
    drum:SetClipsChildren(true)
    f.drum = drum

    -- A warm glow behind the ticket that is pulled out.
    f.glow = drum:CreateTexture(nil, "ARTWORK")
    f.glow:SetTexture(MEDIA .. "rd_glow.tga")
    f.glow:SetBlendMode("ADD")
    f.glow:SetSize(520, 260)
    f.glow:SetPoint("CENTER", drum, "CENTER", 0, 0)
    f.glow:SetAlpha(0)

    f.status = label(f, 19, 0.96, 0.90, 0.78)
    f.status:SetPoint("CENTER", f, "TOPLEFT", 350, -331)

    f.winner = label(f, 38, 0.99, 0.84, 0.40)
    f.winner:SetPoint("CENTER", f, "TOPLEFT", 350, -383)
    f.prize = label(f, 26, 0.62, 0.95, 0.30)
    f.prize:SetPoint("CENTER", f, "TOPLEFT", 350, -437)
    f.detail = label(f, 15, 0.93, 0.88, 0.76)
    f.detail:SetPoint("CENTER", f, "TOPLEFT", 350, -484)

    -- Close and the X sit over the buttons drawn in the picture.
    local function hit(w, h, x, y, onClick)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(w, h); b:SetPoint("TOPLEFT", x, -y)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.92, 0.6, 0.14); hl:SetAllPoints()
        b:SetScript("OnClick", onClick)
        return b
    end
    f.close = hit(106, 32, 577, 507, function() RD:Close() end)
    f.x = hit(26, 26, 664, 12, function() RD:Close() end)

    -- "Turn these off": a box that sets the same switch as /eko raffledraw.
    local box = CreateFrame("Button", nil, f)
    box:SetSize(18, 18); box:SetPoint("TOPLEFT", 20, -512)
    local edge = box:CreateTexture(nil, "BACKGROUND"); edge:SetColorTexture(0.78, 0.60, 0.25, 1); edge:SetAllPoints()
    local inner = box:CreateTexture(nil, "BORDER"); inner:SetColorTexture(0.06, 0.04, 0.02, 1)
    inner:SetPoint("TOPLEFT", 2, -2); inner:SetPoint("BOTTOMRIGHT", -2, 2)
    box.tick = label(box, 16, 0.99, 0.84, 0.40); box.tick:SetPoint("CENTER", 0, 1); box.tick:SetText("x")
    local function paintBox()
        local D = db()
        box.tick:SetShown(D and D.noRaffleDraw and true or false)
    end
    box:SetScript("OnClick", function()
        local D = db()
        if D then D.noRaffleDraw = (not D.noRaffleDraw) or nil end
        paintBox()
    end)
    f.box, f.paintBox = box, paintBox
    f.hint = label(f, 13, 0.93, 0.88, 0.76)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetPoint("LEFT", box, "RIGHT", 8, 0)
    f.hint:SetText("Turn these off: /eko raffledraw")

    f.tickets = {}
    tinsert(UISpecialFrames, "OutlawOSRaffleDrawFrame")
    return f
end

local function ticketFrame(f, i)
    local t = f.tickets[i]
    if t then return t end
    t = CreateFrame("Frame", nil, f.drum)
    t:SetSize(TICKET_W, TICKET_H)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetTexture(MEDIA .. "rd_ticket.tga")
    t.bg:SetAllPoints()
    t.fs = label(t, 11, 0.16, 0.08, 0.02)
    t.fs:SetShadowOffset(0, 0)
    t.fs:SetPoint("CENTER")
    f.tickets[i] = t
    return t
end

-- Offsets are in the ticket's own scaled units, so divide by its scale.
local function place(t, sc, x, y)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", t:GetParent(), "TOPLEFT", x / sc, y / sc)
end

local function stop(f)
    f:SetScript("OnUpdate", nil)
end

local function reveal(f, d)
    f.status:SetText("")
    f.winner:SetText(d.name or "?")
    serif(f.winner, #(d.name or "") > 18 and 30 or 38)
    f.prize:SetText(string.format("wins %s", d.prizeText or "?"))
    local bits = {}
    if d.roll and d.total then bits[#bits + 1] = string.format("Rolled %d of %d", d.roll, d.total) end
    if d.tickets then bits[#bits + 1] = string.format("%d ticket%s", d.tickets, d.tickets == 1 and "" or "s") end
    f.detail:SetText(table.concat(bits, "  |  "))
    local db_ = db()
    if not (db_ and db_.noSound) then playSound("LEVELUPSOUND", 888) end
end

function RD:Close()
    if not frame then return end
    stop(frame)
    frame:Hide()
    playing = false
    if #queue > 0 then
        local nxt = table.remove(queue, 1)
        C_Timer.After(0.8, function() RD:_Start(nxt) end)
    end
end

function RD:_Start(d)
    if playing then queue[#queue + 1] = d return end
    playing = true
    frame = frame or build()
    local f = frame
    stop(f)
    local placeText = string.format("%s PLACE", (d.word or ""):upper())
    f.place:SetText(placeText)
    serif(f.place, #placeText > 10 and 34 or 42)
    f.glow:SetAlpha(0)
    if f.paintBox then f.paintBox() end
    f.status:SetText("Drawing...")
    if C_Timer and C_Timer.After then
        C_Timer.After(1.0, function() if playing and frame and frame:IsShown() then playDrumroll() end end)
    end
    f.winner:SetText(""); f.prize:SetText(""); f.detail:SetText("")
    f:Show(); f:Raise()

    -- Tickets: the drum's entrants, the winner always among them, the biggest holders first.
    local list = parseNames(d.names)
    table.sort(list, function(a, b) return a.n > b.n end)
    local shown, hasWinner = {}, false
    for _, e in ipairs(list) do
        if #shown >= MAX_TICKETS - 1 and e.name ~= d.name then
            -- keep room for the winner
        elseif #shown < MAX_TICKETS then
            shown[#shown + 1] = e
            if e.name == d.name then hasWinner = true end
        end
    end
    if not hasWinner then shown[#shown + 1] = { name = d.name or "?", n = d.tickets or 1 } end
    local winIdx
    for i, e in ipairs(shown) do if e.name == d.name then winIdx = i break end end

    local state = {}
    for i = 1, math.max(#shown, #f.tickets) do
        local t = ticketFrame(f, i)
        local e = shown[i]
        if e then
            t:Show()
            t:SetAlpha(1)
            t:SetFrameLevel(f.drum:GetFrameLevel() + 1 + i)   -- one level each, so a ticket hides the names behind it
            t.bg:SetVertexColor(1, 1, 1)
            t.fs:SetTextColor(0.16, 0.08, 0.02)
            t.fs:SetWidth(0)
            t.fs:SetText(e.n > 1 and (e.name .. " x" .. e.n) or e.name)
            -- Width fits the whole name; more tickets = a bigger ticket (x8 is about 1.8x).
            local w = math.max(TICKET_W, math.ceil(t.fs:GetStringWidth()) + 14)
            local sc = math.min(1.8, 1 + 0.12 * (e.n - 1))
            t:SetSize(w, TICKET_H)
            t:SetScale(sc)
            local ang = math.random() * 6.2832
            local sp = 170 + math.random() * 140
            state[i] = {
                w = w, sc = sc, bw = w * sc, bh = TICKET_H * sc,
                vx = math.cos(ang) * sp, vy = math.sin(ang) * sp,
            }
            state[i].x = math.random(0, math.max(0, math.floor(DRUM_W - state[i].bw)))
            state[i].y = -math.random(0, math.max(0, math.floor(DRUM_H - state[i].bh)))
            place(t, sc, state[i].x, state[i].y)
        else
            t:Hide()
        end
    end

    local elapsed, phase, pulled = 0, 1, false
    local cx, cy
    local fromX, fromY
    f:SetScript("OnUpdate", function(self, dt)
        dt = math.min(dt, 0.05)
        elapsed = elapsed + dt
        if phase == 1 then
            for i = 1, #shown do
                local s, t = state[i], f.tickets[i]
                s.x = s.x + s.vx * dt
                s.y = s.y + s.vy * dt
                if s.x < 0 then s.x, s.vx = 0, math.abs(s.vx) elseif s.x > DRUM_W - s.bw then s.x, s.vx = DRUM_W - s.bw, -math.abs(s.vx) end
                if s.y > 0 then s.y, s.vy = 0, -math.abs(s.vy) elseif s.y < -(DRUM_H - s.bh) then s.y, s.vy = -(DRUM_H - s.bh), math.abs(s.vy) end
                place(t, s.sc, s.x, s.y)
            end
            if elapsed >= TUMBLE then
                phase, elapsed = 2, 0
                fromX, fromY = state[winIdx].x, state[winIdx].y
                local ws = state[winIdx]
                cx = (DRUM_W - ws.bw * (2.4 / ws.sc)) / 2
                cy = -(DRUM_H - ws.bh * (2.4 / ws.sc)) / 2
                f.status:SetText("And the ticket is...")
                f.tickets[winIdx]:SetFrameLevel(f.drum:GetFrameLevel() + MAX_TICKETS + 10)
                f.tickets[winIdx].bg:SetVertexColor(1, 0.93, 0.72)
            end
        elseif phase == 2 then
            local p = math.min(1, elapsed / PULL)
            local e = 1 - (1 - p) * (1 - p)
            for i = 1, #shown do
                if i ~= winIdx then f.tickets[i]:SetAlpha(1 - 0.78 * e) end
            end
            f.glow:SetAlpha(0.95 * e)
            local w = f.tickets[winIdx]
            local x = fromX + (cx - fromX) * e
            local y = fromY + (cy - fromY) * e
            local ws = state[winIdx]
            local sc = ws.sc + (2.4 - ws.sc) * e
            w:SetScale(sc)
            place(w, sc, x, y)
            if p >= 1 then phase, elapsed = 4, 0 end
        elseif phase == 4 then
            -- the ticket sits at the center for a beat before the name is shown
            if elapsed >= 0.7 then phase, elapsed = 3, 0; reveal(f, d) end
        else
            if elapsed >= HOLD then RD:Close() end
        end
    end)
end

-- The popup stays away in combat and in any instance (dungeon, raid, battleground, arena, scenario).
-- Flying, moving, standing, resting and so on all show it.
local function busy()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if IsInInstance then
        local inInst = IsInInstance()
        if inInst then return true end
    end
    return false
end
RD.IsBusy = busy

-- Play a draw on this client. A draw is played once, however it arrived.
function RD:Play(d)
    if type(d) ~= "table" or not d.name then return end
    local D = db()
    if D and D.noRaffleDraw then return end
    local id = d.id or (tostring(d.place) .. ":" .. tostring(d.at))
    if seen[id] then return end
    if busy() and not d.forceShow then
        for _, q in ipairs(deferred) do if q.id == id then return end end   -- a repeat copy of a draw already waiting
        deferred[#deferred + 1] = d
        return
    end
    seen[id] = true
    d.word = d.word or ""
    self:_Start(d)
end

-- Show the draws that waited out a fight or an instance, if they are still fresh and you are free now.
function RD:FlushDeferred()
    if #deferred == 0 or busy() or playing then return end
    local list = deferred
    deferred = {}
    local t = now()
    for _, d in ipairs(list) do
        if type(d.at) ~= "number" or (t - d.at) <= DEFER_MAX_AGE then
            self:Play(d)   -- _Start queues a draw behind one that is already showing
        end
    end
end

-- The drawer's client: play it here and tell everyone else who is online.
function RD:Announce(d)
    d.id = tostring(now()) .. ":" .. tostring(d.place)
    d.at = now()
    self:Play(d)
    if GuildOS.SyncService then
        GuildOS.SyncService:Publish("ekodraw", "play", d, { priority = "NORMAL" })
        -- A guild broadcast has no ack (an ack names one target), so a lost copy is never noticed. Send it
        -- once more 15 seconds later: anyone who already has the draw skips the repeat (same id).
        C_Timer.After(15, function()
            if GuildOS.SyncService then GuildOS.SyncService:Publish("ekodraw", "play", d, { priority = "NORMAL" }) end
        end)
    end
end

function RD:Test()
    local names = "Ryzen Moros:8,Exadus Arrowstorm:6,Healz Dawnbreaker:6,Dalas Nolanworth:4,Draven Ironbeard:4,Kara Scarhearth:3,Casper Strong:3,Russ Bb:2,Gin Thetamer:2,Toddy Todderson:1,Grumli Alebelly:1,Philip Flop:1,Snoop Booper:1,Mauwhe Wowie:1,Zorin Vii:1,Tallion Elvemyr:1"
    local d = { place = 1, word = "1st", name = "Healz Dawnbreaker", prizeText = "5g", roll = 37, total = 72, tickets = 6, names = names }
    d.id = "test:" .. tostring(GetTime and GetTime() or 0)
    seen[d.id] = nil
    local D = db()
    local was = D and D.noRaffleDraw
    if D then D.noRaffleDraw = nil end
    self:Play(d)
    if D then D.noRaffleDraw = was end
end

if GuildOS.SyncService then
    GuildOS.SyncService.GUILD_ONLY_DOMAINS.ekodraw = true
    GuildOS.SyncService:On("ekodraw", function(env, sender)
        local d = env and env.data
        if type(d) ~= "table" or type(d.name) ~= "string" then return end
        if not (GuildOS.IsOfficerByName and GuildOS:IsOfficerByName(sender)) then return end
        if type(d.at) == "number" and math.abs(now() - d.at) > 120 then return end   -- a late copy is not replayed
        if #d.name > 40 then return end
        if type(d.names) == "string" and #d.names > 1500 then d.names = d.names:sub(1, 1500) end
        RD:Play(d)
    end)
end

-- Combat starts, or you zone into an instance, while a draw is showing: it goes away.
local guard = CreateFrame("Frame")
guard:RegisterEvent("PLAYER_REGEN_DISABLED")
guard:RegisterEvent("PLAYER_ENTERING_WORLD")
guard:RegisterEvent("PLAYER_REGEN_ENABLED")
guard:SetScript("OnEvent", function()
    if busy() and frame and frame:IsShown() then
        wipe(queue)
        RD:Close()
    end
    if C_Timer and C_Timer.After then C_Timer.After(1.5, function() RD:FlushDeferred() end) else RD:FlushDeferred() end
end)
