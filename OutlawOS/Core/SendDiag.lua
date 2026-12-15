-- Send diagnostics (diagnostics only). Watches the game's send functions with hooksecurefunc and never
-- sends, delays, drops or changes anything. No message text (other than the game's own throttle warning),
-- recipient or channel number is kept. Loaded before the libraries. Session only: nothing is saved.
local D = { on = true }
_G.OutlawOSSendDiag = D

local RING, MAXKEYS, MAXSNAP, SHOWN = 120, 200, 3, 40
local ring, head, total, started = {}, 0, 0, 0
local counts, nkeys, snaps, warnings = {}, 0, {}, 0
local win = { chat = { at = 0, n = 0, peak = 0 }, addon = { at = 0, n = 0, peak = 0 } }
local lastAt, lastDist, lastBytes, lastKind

local function now() return GetTime and GetTime() or 0 end

local function clear()
    for i = 1, RING do ring[i] = { at = 0, kind = "", dist = "", prefix = "", bytes = 0, who = "", q = false } end
    head, total, counts, nkeys, snaps, warnings = 0, 0, {}, 0, {}, 0
    for _, w in pairs(win) do w.at, w.n, w.peak = 0, 0, 0 end
    started = now()
end
clear()

local function plain(v)
    if issecretvalue and issecretvalue(v) then return "secret" end
    return v == nil and "?" or tostring(v)
end

local function bump(key)
    if not counts[key] then
        if nkeys >= MAXKEYS then key = "(other)" end
        if not counts[key] then counts[key], nkeys = 0, nkeys + 1 end
    end
    counts[key] = counts[key] + 1
end

-- First Lua file on the stack that is not part of the transport. A send that ChatThrottleLib
-- queued is made later from its own frame, so it can only be named as queued.
local function caller()
    local stack = debugstack and debugstack(2, 12, 0) or ""
    local queued
    for path, line in stack:gmatch('([^\n%[%]":]+%.lua)["%]]*:(%d+)') do
        path = path:gsub("\\", "/")
        path = path:match("AddOns/(.+)$") or path
        if path:find("ChatThrottleLib") then queued = true
        elseif not (path:find("SendDiag") or path:find("AceComm") or path:find("Core/Compat")
            or path:find("Blizzard_")) then
            return path .. ":" .. line
        end
    end
    return queued and "ChatThrottleLib (queued)" or "transport or unknown"
end

local function record(kind, dist, prefix, text)
    local t = now()
    local bytes = 0
    if not (issecretvalue and issecretvalue(text)) and type(text) == "string" then bytes = #text end
    head = head % RING + 1
    total = total + 1
    local e = ring[head]
    local ctl = _G.ChatThrottleLib
    e.at, e.kind, e.dist, e.prefix, e.bytes, e.who = t, kind, dist, prefix, bytes, caller()
    e.q = ctl and ctl.bQueueing and true or false
    bump(kind .. " " .. dist .. " " .. prefix .. " | " .. e.who:gsub(":%d+$", ""))
    local w = win[kind]
    if t - w.at >= 10 then w.at, w.n = t, 0 end
    w.n = w.n + 1
    if w.n > w.peak then w.peak = w.n end
    return t, bytes
end

local function onChat(isGlobal, text, chatType)
    if not D.on then return end
    local dist = plain(chatType or "SAY")
    -- On clients where the old global wraps C_ChatInfo, one send reaches both hooks.
    if isGlobal and lastKind == "chat" and lastAt == now() and lastDist == dist then
        local same = not (issecretvalue and issecretvalue(text)) and type(text) == "string" and #text == lastBytes
        if same then lastKind = nil return end
    end
    local t, bytes = record("chat", dist, "-", text)
    if not isGlobal then lastKind, lastAt, lastDist, lastBytes = "chat", t, dist, bytes end
end

local function onAddon(isGlobal, prefix, text, chatType)
    if not D.on then return end
    local dist = plain(chatType or "PARTY")
    if isGlobal and lastKind == "addon" and lastAt == now() and lastDist == dist then
        local same = not (issecretvalue and issecretvalue(text)) and type(text) == "string" and #text == lastBytes
        if same then lastKind = nil return end
    end
    local t, bytes = record("addon", dist, plain(prefix), text)
    if not isGlobal then lastKind, lastAt, lastDist, lastBytes = "addon", t, dist, bytes end
end

local function hook(tbl, name, fn)
    local target = tbl or _G
    if not (hooksecurefunc and type(target[name]) == "function") then return end
    local function safe(...) pcall(fn, ...) end
    if tbl then hooksecurefunc(tbl, name, safe) else hooksecurefunc(name, safe) end
end

if C_ChatInfo then
    hook(C_ChatInfo, "SendChatMessage", function(...) onChat(false, ...) end)
    hook(C_ChatInfo, "SendAddonMessage", function(...) onAddon(false, ...) end)
    hook(C_ChatInfo, "SendAddonMessageLogged", function(...) onAddon(false, ...) end)
end
hook(nil, "SendChatMessage", function(...) onChat(true, ...) end)
hook(nil, "SendAddonMessage", function(...) onAddon(true, ...) end)

-- Refusals the game reported back to Compat (ChatThrottleLib's own silent retries are not included).
function D.Result(prefix, dist, result, didSend)
    if not D.on or didSend or result == 0 or result == nil or result == true then return end
    bump("refused " .. plain(dist) .. " " .. plain(prefix) .. " result=" .. plain(result))
end

local function recent(lines, limit)
    local t = now()
    local n = math.min(total, RING, limit)
    for i = n - 1, 0, -1 do
        local e = ring[(head - 1 - i) % RING + 1]
        lines[#lines + 1] = string.format("  -%.1fs %s %s %s %db %s%s", t - e.at, e.kind, e.dist, e.prefix,
            e.bytes, e.who, e.q and " [ctl queueing]" or "")
    end
end

-- What asked for a send in the last minute (sync type, festival act, mesh queue): a ring of 60, names only.
local ASKED = 60
local asked, askedHead = {}, 0
local function note(what)
    askedHead = askedHead % ASKED + 1
    asked[askedHead] = { at = now(), what = what }
end
D.Note = note

-- How full the send queues are right now: ChatThrottleLib's rings, and what OutlawOS holds for a retry.
local function queueState()
    local out = {}
    local ctl = _G.ChatThrottleLib
    if ctl then
        local n, per = 0, {}
        pcall(function()
            for name, prio in pairs(ctl.Prio or {}) do
                local ring = prio.Ring and prio.Ring.pos
                local c = 0
                if ring then
                    local pipe = ring
                    repeat c = c + #pipe; pipe = pipe.next until not pipe or pipe == ring
                end
                per[#per + 1] = name .. " " .. c
                n = n + c
            end
        end)
        table.sort(per)
        out[#out + 1] = string.format("  ChatThrottleLib: %d queued (%s)%s%s", n, table.concat(per, ", "),
            ctl.bQueueing and ", queueing" or "", ctl.avail and string.format(", %.0f bytes free", ctl.avail) or "")
    end
    local comp = _G.GuildOS and _G.GuildOS.Compat
    if comp and type(comp._held) == "table" then out[#out + 1] = "  held for lockdown or retry: " .. #comp._held end
    return out
end

local function askedLines(window)
    local t, tally, order = now(), {}, {}
    for i = 1, ASKED do
        local e = asked[i]
        if e and t - e.at <= window then
            if not tally[e.what] then tally[e.what] = 0; order[#order + 1] = e.what end
            tally[e.what] = tally[e.what] + 1
        end
    end
    table.sort(order, function(a, b) if tally[a] ~= tally[b] then return tally[a] > tally[b] end return a < b end)
    local out = {}
    for i = 1, math.min(#order, 8) do out[#out + 1] = string.format("  %dx %s", tally[order[i]], order[i]) end
    return out
end

-- The last few warnings are kept in the saved data (names and counts only), so the report survives a /reload.
local LOG_KEEP, pendingLog = 8, {}
local function flushLog()
    local db = _G.GuildOS and _G.GuildOS.db
    if not (db and #pendingLog > 0) then return db end
    db.throttleLog = db.throttleLog or {}
    for _, e in ipairs(pendingLog) do db.throttleLog[#db.throttleLog + 1] = e end
    pendingLog = {}
    while #db.throttleLog > LOG_KEEP do table.remove(db.throttleLog, 1) end
    return db
end

-- Freezes what was sent just before a warning. Repeats within 30 s only count.
function D.Snapshot(text)
    warnings = warnings + 1
    local t = now()
    local last = snaps[#snaps]
    if last and t - last.at < 30 then return end
    local in10, in60 = 0, 0
    for i = 1, math.min(total, RING) do
        local age = t - ring[i].at
        if age <= 10 then in10 = in10 + 1 end
        if age <= 60 then in60 = in60 + 1 end
    end
    local lines = { string.format("Warning at %s, %.0fs after load: %s", date and date("%H:%M:%S") or "?",
        t - started, text), string.format("  sends observed: %d in 10s, %d in 60s (ring holds %d)", in10, in60, RING) }
    lines[#lines + 1] = "  queues at the warning:"
    for _, l in ipairs(queueState()) do lines[#lines + 1] = l end
    local why = askedLines(30)
    lines[#lines + 1] = "  asked for in the last 30s (what the sends were for):"
    if #why == 0 then lines[#lines + 1] = "  (nothing recorded)" end
    for _, l in ipairs(why) do lines[#lines + 1] = l end
    recent(lines, SHOWN)
    snaps[#snaps + 1] = { at = t, lines = lines }
    if #snaps > MAXSNAP then table.remove(snaps, 1) end
    -- A short copy for the saved log: the header, the queues and what was asked, not the send list.
    local short = {}
    for i = 1, #lines do
        if lines[i]:find("^  %-") then break end
        short[#short + 1] = lines[i]
    end
    pendingLog[#pendingLog + 1] = { at = time and time() or 0, lines = short }
    flushLog()
end

-- Warnings saved from earlier sessions, newest last.
function D.LogLines()
    local db = flushLog()
    local log = db and db.throttleLog
    if not log or #log == 0 then return { "No throttle warnings are saved yet." } end
    local out = { string.format("Throttle warnings saved (last %d):", #log) }
    for i = 1, #log do
        out[#out + 1] = "-- " .. (date and date("%Y-%m-%d %H:%M:%S", log[i].at) or tostring(log[i].at))
        for _, l in ipairs(log[i].lines) do out[#out + 1] = l end
    end
    return out
end

local function isWarning(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return false end
    if ERR_CHAT_THROTTLED and text == ERR_CHAT_THROTTLED then return true end
    local low = text:lower()
    return low:find("number of messages that can be sent", 1, true) ~= nil or low:find("throttl", 1, true) ~= nil
end

-- What asked for a send: the sync message type, and the mesh's realm queue.
local attached
function D.Attach()
    if attached then return end
    attached = true
    local comm = _G.GuildOS and _G.GuildOS.CommSystem
    if comm then
        hook(comm, "SendMessage", function(_, msgType)
            if D.on then bump("asked: sync type " .. plain(msgType)); note("sync type " .. plain(msgType)) end
        end)
    end
    local sync = _G.GuildOS and _G.GuildOS.SyncService
    if sync then
        hook(sync, "Publish", function(_, domain, act)
            if D.on then note("publish " .. plain(domain) .. "/" .. plain(act)) end
        end)
    end
    if _G.ChehulMesh then
        hook(_G.ChehulMesh, "Realm", function(_, prefix)
            if D.on then bump("asked: mesh realm queue " .. plain(prefix)); note("mesh " .. plain(prefix)) end
        end)
    end
end

if CreateFrame then
    local f = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_LOGIN", "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE" }) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function(_, event, a, b)
        if event == "PLAYER_LOGIN" then pcall(D.Attach) return end
        if not D.on then return end
        local text = a
        if event ~= "CHAT_MSG_SYSTEM" then text = b end
        pcall(function() if isWarning(text) then D.Snapshot(text) end end)
    end)
end

function D.Lines()
    local lines = { string.format("Send diagnostics: %s, %.0fs since load/reset, %d sends observed (all addons)",
        D.on and "on" or "off", now() - started, total),
        string.format("Peak sends in a 10s window: chat %d, addon %d", win.chat.peak, win.addon.peak),
        "Throttle warnings seen: " .. warnings }
    local nowAsked = askedLines(60)
    if #nowAsked > 0 then
        lines[#lines + 1] = "Asked for in the last minute:"
        for _, l in ipairs(nowAsked) do lines[#lines + 1] = l end
    end
    for _, l in ipairs(queueState()) do lines[#lines + 1] = l end
    for _, s in ipairs(snaps) do
        for _, l in ipairs(s.lines) do lines[#lines + 1] = l end
    end
    local keys = {}
    for k in pairs(counts) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if counts[a] ~= counts[b] then return counts[a] > counts[b] end
        return a < b
    end)
    lines[#lines + 1] = "Counts:"
    for _, k in ipairs(keys) do lines[#lines + 1] = "  " .. counts[k] .. "  " .. k end
    lines[#lines + 1] = "Latest sends:"
    recent(lines, SHOWN)
    return lines
end

-- /outlawos senddiag [mark | reset | on | off]. Returns a chat line, or nil to show the report.
function D.Command(arg)
    if arg == "on" then D.on = true return "Send diagnostics on." end
    if arg == "off" then D.on = false return "Send diagnostics off." end
    if arg == "reset" then clear() asked, askedHead = {}, 0 return "Send diagnostics cleared." end
    if arg == "mark" then D.Snapshot("(marked by hand)") return "Marked. /outlawos senddiag shows the report." end
end
